extends Node
## BOILER DOWN MusicDirector: the music state machine (off/menu/explore/combat/boss/rest_stop), bar-quantized
## crossfades between two generator "decks", combat hysteresis, intensity -> layer gains, enable/disable, and
## stingers.
##
## Audio path: each deck = MusicDeck (procedural score renderer) -> AudioStreamGenerator -> AudioStreamPlayer
## on the "Music" bus (falls back to "Music_Synthwave", then "Master").
## Rendering is OFF the main thread (MusicRenderThread.gd): a render thread owns every MusicDeck and the
## MusicSynth, keeps a ~250 ms ring of 1024-frame chunks per deck, and the main thread only moves finished
## chunks into the generators (push_buffer) - it never synthesizes. State changes, layer gains and deck
## lifetimes reach the thread through a command queue. A deck's player starts once its ring holds
## START_FRAMES (pending / prewarmed decks are pre-filled, so bar-line crossfades start on time) and its bar
## clock starts at that moment, from bar infos published by the renderer.
## Logic (state, bar clock, fades) runs on a logical clock - director.now_ms() when present, else an injected
## debug clock, else Time.get_ticks_msec() - so it behaves identically under --audio-driver Dummy.
## When music is disabled / off, all players and generators are freed, the render thread is joined, caches
## dropped and _process disabled.
## No class_name (project rule).

const StyleBank := preload("res://audio/music/StyleBank.gd")
const Composer := preload("res://audio/music/ProceduralComposer.gd")
const Synth := preload("res://audio/music/MusicSynth.gd")
const Deck := preload("res://audio/music/MusicDeck.gd")
const Stingers := preload("res://audio/music/Stingers.gd")
const HailPurdue := preload("res://audio/music/HailPurdueArrangement.gd")
const RenderThread := preload("res://audio/music/MusicRenderThread.gd")
const HAIL_DUCK_DB := -18.0

signal state_changed(state: StringName)

const SR := Synth.SR
const XFADE_SEC := 1.75
const OFF_FADE_SEC := 1.0
const FADE_IN_SEC := 0.6
const COMBAT_HOLD_MS := 10000
const COMBAT_ENTER_STRENGTH := 0.15
const SLICE := 1024
const GEN_BUFFER_SEC := 0.5
const PUMP_BUDGET_USEC := 3000          # inline fallback only (no render thread)
const START_FRAMES := 8192              # ring frames needed before a deck's player starts (256 ms)
const LOW_QUEUE_FRAMES := 3200          # generator queue below this (100 ms) while the deck should play = underrun
const STINGER_DUCK_DB := -5.0
const STINGER_DB := -2.0
const INTENSITY_TAU := 1.5
const VALID_STATES := [&"off", &"menu", &"explore", &"combat", &"boss", &"rest_stop"]
## Which stingers to pre-synthesize while a state plays (so play_stinger has no synthesis hitch).
const LIKELY_STINGERS := {
	&"menu": [&"victory", &"defeat"],
	&"explore": [&"sector_won", &"level_up", &"player_down"],
	&"combat": [&"wave_clear", &"sector_won", &"player_down"],
	&"boss": [&"boss_down", &"player_down"],
	&"rest_stop": [&"level_up"],
}

var _director = null
var _debug_clock_ms: int = -1
var _driven_externally := false
var _enabled := true
var _requested: StringName = &"off"      # last state set by the game
var _target: StringName = &"off"         # logical state we are in / heading to
var _sounding: StringName = &"off"       # logical state of the deck currently fading in / playing
var _auto_combat := false                # combat entered from activity (exits after COMBAT_HOLD_MS)
var _last_activity_ms: int = -1000000
var _pending: StringName = &""           # transition waiting for the next bar line
var _pending_desc: Dictionary = {}       # pre-built (primed, ring pre-filled) deck for _pending
var _force_next := false
var _intensity_target := 0.5
var _intensity := 0.5
var _activity_boost := 0.0
var _seed_base: int = 1912
var _entries: Dictionary = {}
var _boss_theme: StringName = &"boss"
var _rt = null                           # MusicRenderThread (null while idle)
var _next_id: int = 1
var _styles: Dictionary = {}
var _decks: Array = []                   # records, see _new_record()
var _stingers: Array = []
var _hail: Node = null
var _stinger_ready: Dictionary = {}      # "id:root" -> deck descriptor (built + primed on the render thread)
var _duck := 1.0
var _last_ms: int = -1
var _bus_name: StringName = &"Master"
var _cpu_ema := 0.0
## Render-path diagnostics (debug_info).
var _underruns: int = 0                  # pump ticks where a playing deck's generator queue fell below 100 ms
var _gen_skips: int = 0                  # mixer-side starvation events (AudioStreamGeneratorPlayback.get_skips)
var _main_usec_max: int = 0
var _main_usec_total: int = 0
var _main_ticks: int = 0
var _capture = null                      # debug: id -> {"state", "chunks"} of every chunk pushed
## Debug / tests: render on the main thread (the pre-thread behaviour) instead of on the render thread.
var force_inline := false
## Exit-crash guard. AudioStreamGeneratorPlayback keeps a RAW pointer to its AudioStreamGenerator and
## dereferences it on the audio thread (sampling rate) while the playback fades out after stop(). If the
## generator is freed in that window (player freed / stream = null), the audio thread reads freed memory:
## the 0xC0000005 seen at quit. So a stopped deck's generator is parked here until the mixer has let go.
var _graveyard: Array = []               # [{"gen": AudioStreamGenerator, "until": ticks_msec}]
var _shut_down := false
const GRAVE_MS := 500
const SHUTDOWN_DRAIN_MS := 120


# =====================================================================================  lifecycle
func _ready() -> void:
	_bus_name = _find_bus()
	set_process(false)


func setup(director) -> void:
	_director = director


func _enter_tree() -> void:
	_shut_down = false


func _exit_tree() -> void:
	shutdown()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		shutdown()
		for c in state_changed.get_connections():
			state_changed.disconnect(c["callable"])


## Orderly teardown (idempotent; called from _exit_tree / PREDELETE, and by AudioDirector._exit_tree).
## Stops every generator player, joins the music render thread, cancels / joins the Hail Purdue render
## thread, then blocks briefly so the audio thread finishes the stop fade-outs while the generators are
## still alive, and only then drops them.
func shutdown() -> void:
	if _shut_down:
		return
	_shut_down = true
	set_process(false)
	var had_audio := not _decks.is_empty() or not _stingers.is_empty() or not _graveyard.is_empty()
	for r in _decks:
		_free_record(r)
	for r in _stingers:
		_free_record(r)
	_decks.clear()
	_stingers.clear()
	_drop_rt()   # joins the render thread (bounded by one render slice)
	if _hail != null and is_instance_valid(_hail):
		(_hail as AudioStreamPlayer).stop()
		had_audio = true
	_hail = null
	HailPurdue.cancel_and_join()
	_stinger_ready.clear()
	_pending = &""
	_pending_desc = {}
	Composer.clear_cache()
	if had_audio:
		OS.delay_msec(SHUTDOWN_DRAIN_MS)   # >= several mix periods: playbacks leave the mixer first
	_graveyard.clear()


func _find_bus() -> StringName:
	for n in [&"Music", &"Music_Synthwave"]:
		if AudioServer.get_bus_index(n) >= 0:
			return n
	return &"Master"


func _process(_delta: float) -> void:
	if not _driven_externally:
		_tick(_now_ms())


## Drive the director from outside (AudioDirector._process). Once called, the internal _process stops ticking.
func update(now_ms: int = -1) -> void:
	_driven_externally = true
	_tick(now_ms if now_ms >= 0 else _now_ms())


func _now_ms() -> int:
	if _debug_clock_ms >= 0:
		return _debug_clock_ms
	if _director != null and is_instance_valid(_director) and _director.has_method("now_ms"):
		return int(_director.now_ms())
	return Time.get_ticks_msec()


## Test hook: -1 restores the director / real clock.
func set_debug_clock_ms(ms: int) -> void:
	_debug_clock_ms = ms


func set_seed(n: int) -> void:
	_seed_base = n
	_entries.clear()


# =====================================================================================  public API
func set_state(state: StringName, force: bool = false) -> void:
	if not VALID_STATES.has(state):
		push_warning("MusicDirector: unknown state %s" % state)
		return
	if state == &"combat":
		_auto_combat = false   # explicit combat is sticky until the game changes state
	elif state != &"explore" and state != &"rest_stop":
		_auto_combat = false
	_requested = state
	if force:
		_force_next = true
	_wake()
	_evaluate(_now_ms())


## The logical state the music is in or heading to (bar-quantized transitions resolve later; see debug_info).
## Reports &"off" while disabled.
func get_state() -> StringName:
	return _target if _enabled else &"off"


func set_intensity(x: float) -> void:
	_intensity_target = clampf(x, 0.0, 1.0)


func get_intensity() -> float:
	return _intensity


func set_enabled(on: bool) -> void:
	if on == _enabled:
		return
	_enabled = on
	if not on:
		_auto_combat = false
		if _hail_active():
			_hail.call(&"fade_out", OFF_FADE_SEC)
	_wake()
	_evaluate(_now_ms())


func is_enabled() -> bool:
	return _enabled


## Boss flavour: any id containing "carillon" selects the corrupted-carillon score; anything else the
## standard boss score. Takes effect the next time boss music starts (or now, quantized, if it is playing).
func set_boss_theme(id) -> void:
	var t: StringName = &"boss_carillon" if String(id).to_lower().contains("carillon") else &"boss"
	if t == &"boss_carillon":
		HailPurdue.prewarm()   # render the finale cue in the background during the Carillon fight
	if t == _boss_theme:
		return
	_boss_theme = t
	if _target == &"boss" and _enabled:
		_sounding = &""   # forces a re-evaluation that crossfades into the new boss variant
		_evaluate(_now_ms())


func notify_combat_activity(strength: float = 1.0) -> void:
	var now := _now_ms()
	_activity_boost = maxf(_activity_boost, clampf(strength, 0.0, 1.0) * 0.35)
	if strength < COMBAT_ENTER_STRENGTH:
		return
	_last_activity_ms = now
	if _enabled and (_requested == &"explore" or _requested == &"rest_stop"):
		if not _auto_combat:
			_auto_combat = true
			_wake()
			_evaluate(now)


func play_stinger(id: StringName) -> bool:
	if id == HailPurdue.ID:
		return _play_hail_purdue()
	if not _enabled or _shut_down or not Stingers.has_stinger(id):
		return false
	var root := _current_key_root()
	var desc: Dictionary = _take_stinger_deck(id, root)
	if desc.is_empty():
		return false
	var rec := _new_record(desc, &"stinger", _now_ms())
	rec["stinger"] = true
	rec["gain"] = 1.0
	rec["target"] = 1.0
	# provisional; re-armed when the player actually starts (see _start_player)
	rec["end_ms"] = int(rec["t0"]) + _stinger_life_ms(rec) + 2000
	_stingers.append(rec)
	_wake()
	return true


## Carillon-finale "Hail Purdue" cue (HailPurdueArrangement.gd). Skipped silently when music is off.
func _play_hail_purdue() -> bool:
	if not _enabled or _shut_down:
		return false
	if _hail_active():
		return true
	_hail = HailPurdue.create_player(_bus_name)
	add_child(_hail)
	_wake()
	return true


func _hail_active() -> bool:
	return _hail != null and is_instance_valid(_hail) and not _hail.is_queued_for_deletion() and bool(_hail.call(&"is_cue_active"))


func debug_info() -> Dictionary:
	var act = _active_record()
	var info: Dictionary = {}
	var bar := -1
	var bars_in_state := 0
	var ring_ms := 0.0
	if act != null:
		info = _rec_info(act, int(act["bar"]), true)
		bar = int(act["bar"])
		bars_in_state = bar - int(act["start_bar"])
		if _rt != null:
			ring_ms = 1000.0 * float(_rt.ring_frames(int(act["id"]))) / SR
	var xf := false
	for r in _decks:
		if absf(float(r["gain"]) - float(r["target"])) > 0.001:
			xf = true
	var playing := false
	for r in _decks:
		if float(r["target"]) > 0.0:
			playing = true
	var st: Dictionary = _rt.stats() if _rt != null else {}
	var frames: int = int(st.get("frames", 0))
	return {
		"state": _sounding if act != null else &"off",
		"target_state": get_state(),
		"requested_state": _requested,
		"pending": _pending,
		"auto_combat": _auto_combat,
		"boss_variant": _boss_theme,
		"section": info.get("section", &""),
		"key": info.get("key", ""),
		"bpm": info.get("bpm", 0.0),
		"piece": info.get("piece", -1),
		"silent": bool(info.get("silent", false)),
		"bar": bar,
		"bars_in_state": bars_in_state,
		"enabled": _enabled,
		"hail_purdue": _hail_active(),
		"playing": playing,
		"crossfading": xf,
		"decks": _decks.size(),
		"stingers_active": _stingers.size(),
		"intensity": _intensity,
		"rtf": (float(st.get("usec", 0)) / 1000000.0) / maxf(0.001, float(frames) / SR),
		"frames_rendered": frames,
		"cpu_pct": _cpu_ema * 100.0,
		"cache_bytes": int(st.get("cache_bytes", 0)),
		# render-thread path
		"threaded": bool(st.get("threaded", false)),
		"underruns": _underruns,
		"gen_skips": _gen_skips,
		"ring_ms": ring_ms,
		"render_slice_max_usec": int(st.get("slice_max_usec", 0)),
		"ring_busy_skips": int(st.get("busy_skips", 0)),
		"main_usec_max": _main_usec_max,
		"main_usec_avg": float(_main_usec_total) / maxf(1.0, float(_main_ticks)),
	}


## Resets the render-path counters reported by debug_info (underruns, gen_skips, main_usec_*).
func debug_reset_perf() -> void:
	_underruns = 0
	_gen_skips = 0
	_main_usec_max = 0
	_main_usec_total = 0
	_main_ticks = 0


## Debug: record every chunk pushed into a generator (the exact ring output) per deck.
func debug_capture(on: bool) -> void:
	_capture = {} if on else null


## {id: {"state", "deck_state", "chunks": Array[PackedVector2Array]}} captured since debug_capture(true).
func debug_take_capture() -> Dictionary:
	var c: Dictionary = _capture if _capture != null else {}
	if _capture != null:
		_capture = {}
	return c


## Resource snapshot for tests / the debug overlay.
func debug_resources() -> Dictionary:
	var players := 0
	var generators := 0
	for c in get_children():
		if c is AudioStreamPlayer:
			players += 1
			if (c as AudioStreamPlayer).stream is AudioStreamGenerator:
				generators += 1
	var st: Dictionary = _rt.stats() if _rt != null else {}
	return {"players": players, "generators": generators, "decks": _decks.size(), "stingers": _stingers.size(),
		"synth": _rt != null, "cache_bytes": int(st.get("cache_bytes", 0)),
		"processing": is_processing(), "render_thread": _rt != null and _rt.is_running()}


# =====================================================================================  state logic
func _wake() -> void:
	if is_inside_tree() and not is_processing():
		set_process(true)


func _desired() -> StringName:
	if not _enabled:
		return &"off"
	if _auto_combat and (_requested == &"explore" or _requested == &"rest_stop"):
		return &"combat"
	return _requested


func _deck_state_for(logical: StringName) -> StringName:
	return _boss_theme if logical == &"boss" else logical


func _evaluate(now: int) -> void:
	if _shut_down:
		return
	var want := _desired()
	if want != _target:
		_target = want
		state_changed.emit(want)
	if want == &"off":
		_pending = &""
		_drop_pending()
		_force_next = false
		for r in _decks:
			_fade(r, 0.0, OFF_FADE_SEC)
		for r in _stingers:
			if not _enabled:
				_fade(r, 0.0, OFF_FADE_SEC)
		_sounding = &"off"
		return
	var deck_state := _deck_state_for(want)
	var act = _active_record()
	if act != null and act["deck_state"] == deck_state and _sounding == want:
		_pending = &""
		_drop_pending()
		_force_next = false
		return
	if act == null or _force_next or _in_silence(act):
		_force_next = false
		_start_deck(want, now)
		return
	if _pending != want:
		_drop_pending()
		_pending = want
		_pending_desc = _make_deck(deck_state)   # built, primed and ring-filled on the render thread


func _in_silence(rec: Dictionary) -> bool:
	if not bool(rec["started"]):
		return false
	return bool(_rec_info(rec, int(rec["bar"])).get("silent", false))


## Composer info of a record's bar, as published by the render thread. fallback: ask the composer directly
## (debug paths only; the tick never needs it because a started deck's bars are always published ahead).
func _rec_info(rec: Dictionary, bar: int, fallback: bool = false) -> Dictionary:
	var inf: Dictionary = _rt.bar_info(int(rec["id"]), bar) if _rt != null else {}
	if inf.is_empty() and fallback and not bool(rec["custom"]):
		inf = Composer.bar_info(rec["deck_state"], bar, int(rec["seed"]))
	return inf


func _bar_sec(rec: Dictionary, bar: int) -> float:
	var inf: Dictionary = _rec_info(rec, bar)
	if inf.is_empty():
		if bool(rec["custom"]):
			return 1.0
		inf = Composer.bar_info(rec["deck_state"], bar, int(rec["seed"]))
	return float(inf.get("bar_sec", 2.0))


func _ensure_rt():
	if _rt == null:
		_rt = RenderThread.new()
		if not force_inline:
			_rt.start()
	return _rt


func _drop_rt() -> void:
	if _rt != null:
		_rt.stop()
	_rt = null


func _style_of(deck_state: StringName) -> Dictionary:
	var base: StringName = &"boss" if deck_state == &"boss_carillon" else deck_state
	if not _styles.has(base):
		_styles[base] = StyleBank.get_style(base)
	return _styles[base]


func _gains_for(deck_state: StringName, x: float) -> PackedFloat32Array:
	return Deck.layer_gains_for(_style_of(deck_state), x)


## Queues a composer deck on the render thread; returns its descriptor.
func _make_deck(deck_state: StringName) -> Dictionary:
	var n: int = int(_entries.get(deck_state, 0)) + 1
	_entries[deck_state] = n
	var sd: int = (_seed_base * 7919 + StyleBank.STATES.find(deck_state) * 104729 + n * 15485863 + (31 if deck_state == &"boss_carillon" else 0)) & 0x7FFFFFFF
	var id := _next_id
	_next_id += 1
	_ensure_rt().make_deck(id, deck_state, sd, [], _gains_for(deck_state, _intensity), false)
	return {"id": id, "state": deck_state, "seed": sd, "custom": false, "len": 0}


func _drop_pending() -> void:
	if not _pending_desc.is_empty() and _rt != null:
		_rt.remove(int(_pending_desc["id"]))
	_pending_desc = {}


func _start_deck(logical: StringName, now: int) -> void:
	var deck_state := _deck_state_for(logical)
	var desc: Dictionary
	if not _pending_desc.is_empty() and _pending_desc["state"] == deck_state:
		desc = _pending_desc
		_pending_desc = {}
	else:
		_drop_pending()
		desc = _make_deck(deck_state)
	_pending = &""
	var had_active := _active_record() != null
	for r in _decks:
		_fade(r, 0.0, XFADE_SEC)
	var rec := _new_record(desc, logical, now)
	rec["gain"] = 0.0
	_fade(rec, 1.0, XFADE_SEC if had_active else FADE_IN_SEC)
	_send_gains(rec, true)
	rec["prewarm"] = true   # stingers are prewarmed once this deck's key is known (_tick)
	_decks.append(rec)
	_sounding = logical


func _new_record(desc: Dictionary, logical: StringName, now: int) -> Dictionary:
	var player := AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SR
	gen.buffer_length = GEN_BUFFER_SEC
	player.stream = gen
	player.bus = _bus_name
	player.volume_db = -80.0
	add_child(player)
	return {
		"id": int(desc["id"]), "deck_state": desc["state"], "seed": int(desc["seed"]), "custom": bool(desc["custom"]),
		"len": int(desc["len"]), "player": player, "gen": gen, "pb": null, "started": false, "cap": 0, "skips": 0,
		"state": logical, "gain": 0.0, "target": 1.0, "rate": 1.0, "t0": now, "bar": 0, "start_bar": 0,
		"bar_end_ms": 1.0e18, "stinger": false, "end_ms": 0, "gains_sent": PackedFloat32Array(), "prewarm": false,
	}


func _stinger_life_ms(rec: Dictionary) -> int:
	return int(1000.0 * float(rec["len"]) / SR) + int(GEN_BUFFER_SEC * 1000.0) + 200


func _send_gains(rec: Dictionary, force: bool = false) -> void:
	if bool(rec["custom"]) or _rt == null:
		return
	var g := _gains_for(rec["deck_state"], _intensity)
	var last: PackedFloat32Array = rec["gains_sent"]
	var changed := force or last.size() != g.size()
	if not changed:
		for i in range(g.size()):
			if absf(g[i] - last[i]) > 0.002:
				changed = true
				break
	if changed:
		rec["gains_sent"] = g
		_rt.set_gains(int(rec["id"]), g)


func _fade(rec: Dictionary, target: float, sec: float) -> void:
	rec["target"] = target
	rec["rate"] = 1.0 / maxf(0.01, sec)


func _active_record() -> Variant:
	for i in range(_decks.size() - 1, -1, -1):
		if float(_decks[i]["target"]) > 0.0:
			return _decks[i]
	return null


func _current_key_root() -> int:
	var act = _active_record()
	if act == null:
		return 52
	return int(_rec_info(act, int(act["bar"])).get("key_root", 52))


# =====================================================================================  tick
func _tick(now: int) -> void:
	if _shut_down:
		return
	_purge_graveyard()
	if _rt == null and _decks.is_empty() and _stingers.is_empty() and _target == &"off" and _desired() == &"off":
		if is_processing():
			set_process(false)
		return   # fully idle: nothing allocated, nothing to do
	var t_start := Time.get_ticks_usec()
	if _last_ms < 0:
		_last_ms = now
	var dt: float = clampf(float(now - _last_ms) / 1000.0, 0.0, 2.0)
	_last_ms = now
	# combat hysteresis
	if _auto_combat and now - _last_activity_ms >= COMBAT_HOLD_MS:
		_auto_combat = false
	if _desired() != _target or (_target != &"off" and _sounding != _target and _pending == &""):
		_evaluate(now)
	# bar clocks (from the moment each deck's audio started) + quantized transitions
	var act = _active_record()
	var crossed := false
	for r in _decks:
		if not bool(r["started"]):
			continue
		var guard := 0
		while float(now) >= float(r["bar_end_ms"]) and guard < 64:
			r["bar"] = int(r["bar"]) + 1
			r["bar_end_ms"] = float(r["bar_end_ms"]) + _bar_sec(r, int(r["bar"])) * 1000.0
			guard += 1
			if r == act:
				crossed = true
	if _pending != &"" and act != null and (crossed or _in_silence(act)):
		_start_deck(_pending, now)
		act = _active_record()
	# intensity
	_activity_boost = maxf(0.0, _activity_boost - dt * 0.05)
	var eff: float = clampf(_intensity_target + _activity_boost, 0.0, 1.0)
	_intensity += (eff - _intensity) * (1.0 - exp(-dt / INTENSITY_TAU))
	if act != null:
		_send_gains(act)
	# stinger duck
	var duck_target: float = db_to_linear(STINGER_DUCK_DB) if not _stingers.is_empty() else 1.0
	if _hail_active():
		duck_target = minf(duck_target, db_to_linear(HAIL_DUCK_DB))
	_duck += (duck_target - _duck) * (1.0 - exp(-dt / 0.15))
	# fades + cleanup
	var i := 0
	while i < _decks.size():
		var r: Dictionary = _decks[i]
		_step_fade(r, dt)
		(r["player"] as AudioStreamPlayer).volume_db = linear_to_db(maxf(float(r["gain"]) * _duck, 0.00001))
		if float(r["target"]) <= 0.0 and float(r["gain"]) <= 0.0001:
			_free_record(r)
			_decks.remove_at(i)
			continue
		i += 1
	i = 0
	while i < _stingers.size():
		var s: Dictionary = _stingers[i]
		_step_fade(s, dt)
		(s["player"] as AudioStreamPlayer).volume_db = STINGER_DB + linear_to_db(maxf(float(s["gain"]), 0.00001))
		if now >= int(s["end_ms"]) or (float(s["target"]) <= 0.0 and float(s["gain"]) <= 0.0001):
			_free_record(s)
			_stingers.remove_at(i)
			continue
		i += 1
	# audio: no render thread -> render inline (fallback), then move finished chunks into the generators
	if _rt != null and not _rt.threaded:
		_rt.run_inline(PUMP_BUDGET_USEC)
	_pump(now)
	# stingers for the newest deck, once it plays (its key is published by then)
	if not _decks.is_empty():
		var nr: Dictionary = _decks[_decks.size() - 1]
		if bool(nr["prewarm"]) and bool(nr["started"]):
			nr["prewarm"] = false
			_prewarm_stingers(nr["state"], int(_rec_info(nr, 0).get("key_root", 52)))
	# idle -> release everything, zero CPU
	if _decks.is_empty() and _stingers.is_empty() and _target == &"off":
		_release_all()
	var used: int = Time.get_ticks_usec() - t_start
	_main_usec_max = maxi(_main_usec_max, used)
	_main_usec_total += used
	_main_ticks += 1
	if dt > 0.0:
		_cpu_ema += (float(used) / (dt * 1000000.0) - _cpu_ema) * 0.05


func _step_fade(r: Dictionary, dt: float) -> void:
	var g: float = r["gain"]
	var tg: float = r["target"]
	var step: float = float(r["rate"]) * dt
	if g < tg:
		g = minf(tg, g + step)
	elif g > tg:
		g = maxf(tg, g - step)
	r["gain"] = g


## Starts a deck's player once its ring holds START_FRAMES (or the whole stinger), and starts its bar clock
## at that moment so the logical bar lines match what is heard.
func _start_player(r: Dictionary, now: int) -> bool:
	var p: AudioStreamPlayer = r["player"]
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return false
	var id: int = int(r["id"])
	if _rt.peek(id) < START_FRAMES and not _rt.last_done:
		return false
	if not p.playing:
		p.play()
	var pb = p.get_stream_playback()
	if not (pb is AudioStreamGeneratorPlayback):
		return false
	r["pb"] = pb
	r["started"] = true
	r["cap"] = (pb as AudioStreamGeneratorPlayback).get_frames_available()
	r["skips"] = (pb as AudioStreamGeneratorPlayback).get_skips()
	r["bar_end_ms"] = float(now) + _bar_sec(r, int(r["bar"])) * 1000.0
	if bool(r["stinger"]):
		r["end_ms"] = now + _stinger_life_ms(r)
	return true


## Main-thread audio work: copy finished ring chunks into each generator. No rendering, never blocks.
func _pump(now: int) -> void:
	if _rt == null:
		return
	var all: Array = _decks + _stingers
	for r in all:
		if not bool(r["started"]) and not _start_player(r, now):
			continue
		var pb: AudioStreamGeneratorPlayback = r["pb"]
		var id: int = int(r["id"])
		var avail: int = pb.get_frames_available()
		var cap_arr = null
		if _capture != null:
			if not _capture.has(id):
				_capture[id] = {"state": r["state"], "deck_state": r["deck_state"], "chunks": []}
			cap_arr = _capture[id]["chunks"]
		var n: int = _rt.pop_into(id, pb, avail, cap_arr)
		if _rt.last_busy:
			continue   # render thread held the ring lock this instant: push nothing, never wait
		var done: bool = _rt.last_done
		var queued: int = int(r["cap"]) - (avail - n)
		if queued < LOW_QUEUE_FRAMES and not done and float(r["target"]) > 0.0:
			_underruns += 1
		var sk: int = pb.get_skips()
		if sk > int(r["skips"]):
			if not done:
				_gen_skips += sk - int(r["skips"])
			r["skips"] = sk


func _free_record(r: Dictionary) -> void:
	var p: AudioStreamPlayer = r["player"]
	var gen = r.get("gen", null)
	if is_instance_valid(p):
		if gen == null:
			gen = p.stream
		p.stop()
		p.stream = null
		if p.get_parent() == self:
			remove_child(p)
		p.queue_free()
	# keep the generator alive until the mixer has finished the stop fade-out (see _graveyard)
	if gen != null:
		_graveyard.append({"gen": gen, "until": Time.get_ticks_msec() + GRAVE_MS})
	if _rt != null:
		_rt.remove(int(r["id"]))
	r["gen"] = null
	r["pb"] = null


func _purge_graveyard() -> void:
	if _graveyard.is_empty():
		return
	var t := Time.get_ticks_msec()
	var i := 0
	while i < _graveyard.size():
		if t >= int(_graveyard[i]["until"]):
			_graveyard.remove_at(i)
		else:
			i += 1


func _release_all() -> void:
	for r in _decks:
		_free_record(r)
	for r in _stingers:
		_free_record(r)
	_decks.clear()
	_stingers.clear()
	_stinger_ready.clear()
	_pending = &""
	_pending_desc = {}
	_drop_rt()   # joins the render thread; frees decks + synth
	Composer.clear_cache()
	_last_ms = -1
	set_process(false)


# =====================================================================================  stingers
func _stinger_key(id: StringName, root: int) -> String:
	return "%s:%d" % [id, int(Stingers.FIXED_KEY.get(id, root))]


## Builds the stinger timeline here (cheap) and queues it on the render thread (whole timeline primed).
func _build_stinger_deck(id: StringName, root: int) -> Dictionary:
	var d: Dictionary = Stingers.build(id, root)
	if d.is_empty():
		return {}
	var bars: Array = d["bars"]
	var length := 0
	for r in bars:
		length += int(round(float(r["info"]["bar_sec"]) * SR))
	var rid := _next_id
	_next_id += 1
	_ensure_rt().make_deck(rid, &"menu", 1, bars, PackedFloat32Array(), true)
	return {"id": rid, "state": &"menu", "seed": 1, "custom": true, "len": length}


func _take_stinger_deck(id: StringName, root: int) -> Dictionary:
	var k := _stinger_key(id, root)
	if _stinger_ready.has(k):
		var desc: Dictionary = _stinger_ready[k]
		_stinger_ready.erase(k)
		return desc
	return _build_stinger_deck(id, root)


## Pre-builds the likely stingers for this state in the current key on the render thread (notes synthesized
## and the first 250 ms rendered), so a later play_stinger() only has to push frames.
func _prewarm_stingers(logical: StringName, root: int) -> void:
	var ids: Array = LIKELY_STINGERS.get(logical, [])
	if ids.is_empty():
		return
	for id in ids:
		var k := _stinger_key(id, root)
		if _stinger_ready.has(k):
			continue
		var desc := _build_stinger_deck(id, root)
		if desc.is_empty():
			continue
		_stinger_ready[k] = desc
	while _stinger_ready.size() > 8:
		var k0: String = _stinger_ready.keys()[0]
		if _rt != null:
			_rt.remove(int(_stinger_ready[k0]["id"]))
		_stinger_ready.erase(k0)
