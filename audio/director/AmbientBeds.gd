extends Node
## BUS: procedural campus ambience on the Ambient bus (AUDIO_TEAM_CONTRACT "AmbientBeds.gd").
##
## Runtime cost is tiny: up to 5 looping AudioStreamWAV players (native mixing) + a 10 Hz gain update.
## All synthesis happens ONCE per process, on a WorkerThreadPool group task (or synchronously via
## bake_now()), and the streams are cached in a static var shared by every instance.
##
## Layers (each >= 20 s, seamless: equal-power crossfade of the render tail into the head, and every
## modulation LFO / pass-by envelope is periodic over the loop length):
##   wind    16 kHz stereo  gust-modulated lowpassed noise + faint resonant "howl"
##   traffic 11 kHz stereo  distant road rumble + panned car pass-bys (periodic Gaussian bumps)
##   crowd   16 kHz stereo  distant babble: pulse+noise excitation through 2 formant filters, phrases/syllables
##   birds   22 kHz stereo  sparse distant chirp phrases (4 species patterns)
##   rain    22 kHz stereo  hiss + surface rumble + individual droplet pings (only plays when raining)
## One-shot events go through director.play_sfx so SfxPlayer cooldowns apply:
##   birds (amb_bird_chirp if the registry/patches know it, else a locally baked chirp with our own spacing),
##   distant train horn every 3-6 min, bell tower tolls when the in-game hour changes.
##
## API: setup(director), start(), stop(), set_intensity(x), set_zone(zone), is_running(),
##      set_seed(n), set_hour(h) (manual clock; -1 = auto), set_time_source(node), set_weather(id, wetness),
##      bake_now(), is_baked(), tick(now_ms), update_gains(dt), get_layer_targets(), get_layer_gains(),
##      get_event_log(), get_debug_info().

const LOOP_SEC := 24.0
const XFADE_SEC := 2.0
const BAKE_SEED := 0x5EEDB011
const AMBIENT_BUS := &"Ambient"
const INV31 := 2.0 / 2147483647.0
const GAIN_TICK_SEC := 0.1
const SMOOTH_TAU_SEC := 1.4
const FADE_IN_SEC := 3.0
const FADE_OUT_SEC := 1.5
const SILENT_LIN := 0.0006

const LAYER_ORDER: Array[StringName] = [&"wind", &"traffic", &"crowd", &"birds", &"rain"]
## rate, base level (dB, applied on the player), loudness target for the bake (RMS dBFS, or peak for birds).
const LAYERS := {
	&"wind": {"rate": 16000, "base_db": -11.0, "rms_db": -20.0},
	&"traffic": {"rate": 11025, "base_db": -18.0, "rms_db": -20.0},
	&"crowd": {"rate": 16000, "base_db": -22.0, "rms_db": -22.0},
	&"birds": {"rate": 22050, "base_db": -15.0, "peak": 0.7},
	&"rain": {"rate": 22050, "base_db": -9.0, "rms_db": -20.0},
}

## Per-zone multipliers. oneshot_db attenuates one-shots (muffled indoors).
const ZONES := {
	&"campus": {"wind": 1.0, "traffic": 1.0, "crowd": 1.0, "birds": 1.0, "rain": 1.0, "oneshot_db": 0.0, "bird_events": true, "train": true, "bell": true},
	&"quad": {"wind": 0.9, "traffic": 0.6, "crowd": 1.25, "birds": 1.2, "rain": 1.0, "oneshot_db": 0.0, "bird_events": true, "train": true, "bell": true},
	&"street": {"wind": 1.0, "traffic": 1.6, "crowd": 0.8, "birds": 0.6, "rain": 1.0, "oneshot_db": 0.0, "bird_events": true, "train": true, "bell": true},
	&"interior": {"wind": 0.15, "traffic": 0.25, "crowd": 0.6, "birds": 0.08, "rain": 0.35, "oneshot_db": -9.0, "bird_events": false, "train": true, "bell": true},
	&"dining": {"wind": 0.12, "traffic": 0.2, "crowd": 1.4, "birds": 0.05, "rain": 0.3, "oneshot_db": -9.0, "bird_events": false, "train": true, "bell": true},
	&"tunnel": {"wind": 0.05, "traffic": 0.12, "crowd": 0.0, "birds": 0.0, "rain": 0.0, "oneshot_db": -18.0, "bird_events": false, "train": true, "bell": false},
	&"boss_arena": {"wind": 0.8, "traffic": 0.3, "crowd": 0.0, "birds": 0.25, "rain": 1.0, "oneshot_db": -4.0, "bird_events": false, "train": false, "bell": true},
}
const ZONE_ALIASES := {
	&"": &"campus", &"outdoor": &"campus", &"outside": &"campus", &"default": &"campus",
	&"road": &"street", &"traffic": &"street",
	&"indoor": &"interior", &"building": &"interior", &"inside": &"interior",
	&"rest_stop": &"dining", &"reststop": &"dining", &"dining_hall": &"dining", &"shop": &"dining",
	&"steam_tunnel": &"tunnel", &"underground": &"tunnel", &"sewer": &"tunnel",
	&"boss": &"boss_arena", &"arena": &"boss_arena",
}

const BIRD_SFX_IDS: Array[StringName] = [&"amb_bird_chirp", &"amb_birds", &"bird_chirp"]
const TRAIN_SFX_IDS: Array[StringName] = [&"train_horn"]
const BELL_SFX_IDS: Array[StringName] = [&"bell_toll", &"sfx_carillon_bell"]
const TRAIN_MIN_MS := 180000
const TRAIN_MAX_MS := 360000
const BIRD_MIN_MS := 9000
const BIRD_MAX_MS := 32000
const BELL_STRIKE_GAP_MS := 2800
const BELL_MAX_STRIKES := 3
const BELL_MIN_INTERVAL_MS := 30000

## Shared bake cache: {seed:int -> {layer:StringName -> {stream, norm_db}}, "birds_fx" -> Array}
static var _cache: Dictionary = {}
## Live instances in the tree; the cache is released when the last one leaves (process exit), so cached
## AudioStreamWAVs are not reported as leaked. Keep one instance alive (audio_mount parks it under the director).
static var _instances_in_tree: int = 0

var _director: Object = null
var _rng := RandomNumberGenerator.new()
var _running: bool = false
var _stopping: bool = false
var _fade: float = 0.0          # master fade 0..1 (start/stop)
var _intensity: float = 1.0
var _zone: StringName = &"campus"
var _weather_id: StringName = &""
var _rain_amt: float = 0.0
var _storm: float = 0.0
var _fog: float = 0.0
var _manual_hour: float = -1.0
var _time_source: Object = null
var _time_source_scan_ms: int = -100000
var _last_hour_int: int = -1
var _last_chime_ms: int = -10000000
var _next_train_ms: int = 0
var _next_bird_ms: int = 0
var _last_tick_ms: int = -1
var _pending: Array = []        # [{t:int, kind:StringName, n:int}]
var _events: Array = []         # [{id, t, local:bool, kind}]
var _sound_ok: Dictionary = {}  # id -> bool
var _players: Dictionary = {}   # layer -> AudioStreamPlayer
var _gains: Dictionary = {}     # layer -> current linear
var _targets: Dictionary = {}
var _layer_data: Dictionary = {}  # layer -> {stream, norm_db}
var _bird_fx: Array = []
var _bird_fx_last: int = -1
var _bird_player: AudioStreamPlayer = null
var _gain_accum: float = 0.0
var _bake_task: int = -1
var _bake_mutex := Mutex.new()
var _bake_out: Dictionary = {}
var _bake_ms: float = 0.0
var _eb_connected: bool = false


func setup(director: Object) -> void:
	_director = director


func _init() -> void:
	_rng.seed = 0xA4B1E7
	for l in LAYER_ORDER:
		_gains[l] = 0.0
		_targets[l] = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _enter_tree() -> void:
	_instances_in_tree += 1


func _exit_tree() -> void:
	_finish_bake_task(true)
	_disconnect_bus()
	# Hard-stop and detach streams so the AudioServer drops its playback refs (otherwise
	# beds that are still playing at shutdown leak their AudioStreamWAV/Playback objects).
	for p in _players.values():
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	_layer_data.clear()
	if _bird_player != null and is_instance_valid(_bird_player):
		_bird_player.stop()
		_bird_player.stream = null
	_bird_fx = []
	_running = false
	_stopping = false
	_instances_in_tree = maxi(0, _instances_in_tree - 1)
	if _instances_in_tree == 0:
		clear_cache()


static func clear_cache() -> void:
	_cache = {}


# ============================================================================================ public API

func start() -> void:
	if _running and not _stopping:
		return
	_stopping = false
	if not _running:
		_running = true
		_fade = 0.0
		var now := _now()
		_last_tick_ms = now
		_next_train_ms = now + _rng.randi_range(90000, 240000)
		_next_bird_ms = now + _rng.randi_range(4000, 15000)
		_last_hour_int = -1
		_pending.clear()
	_connect_bus()
	_read_initial_weather()
	_ensure_players()
	if not is_baked():
		_kick_bake()
	_attach_streams()


func stop() -> void:
	if not _running:
		return
	_stopping = true
	_pending.clear()


func is_running() -> bool:
	return _running and not _stopping


func set_intensity(x: float) -> void:
	_intensity = clampf(x if is_finite(x) else 1.0, 0.0, 1.0)


func get_intensity() -> float:
	return _intensity


func set_zone(zone: StringName) -> void:
	var z := StringName(String(zone).to_lower())
	if ZONE_ALIASES.has(z):
		z = ZONE_ALIASES[z]
	if not ZONES.has(z):
		push_warning("AmbientBeds: unknown zone '%s', using campus" % zone)
		z = &"campus"
	_zone = z


func get_zone() -> StringName:
	return _zone


func set_seed(n: int) -> void:
	_rng.seed = n


func set_hour(h: float) -> void:
	_manual_hour = fposmod(h, 24.0) if h >= 0.0 else -1.0


func set_time_source(node: Object) -> void:
	_time_source = node


func set_weather(weather_id: Variant, wetness: float = 0.0) -> void:
	_on_weather(StringName(str(weather_id)), wetness)


func is_baked() -> bool:
	return _cache.has(BAKE_SEED)


## Synchronous bake (tests / loading screens). Returns elapsed ms (0 if cached).
func bake_now() -> float:
	if is_baked():
		_attach_streams()
		return 0.0
	_finish_bake_task(true)
	if is_baked():
		_attach_streams()
		return _bake_ms
	var t0 := Time.get_ticks_usec()
	var out := {}
	for i in LAYER_ORDER.size():
		out[LAYER_ORDER[i]] = _bake_layer(LAYER_ORDER[i], BAKE_SEED + i * 7919)
	out[&"birds_fx"] = _bake_bird_fx(BAKE_SEED + 104729)
	_cache[BAKE_SEED] = out
	_bake_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_attach_streams()
	return _bake_ms


func get_layer_stream(layer: StringName) -> AudioStreamWAV:
	if not is_baked():
		return null
	var d: Dictionary = _cache[BAKE_SEED].get(layer, {})
	return d.get("stream", null)


func get_layer_targets() -> Dictionary:
	return _compute_targets()


func get_layer_gains() -> Dictionary:
	return _gains.duplicate()


func get_event_log() -> Array:
	return _events.duplicate()


func get_debug_info() -> Dictionary:
	var playing := {}
	for l in _players.keys():
		playing[l] = (_players[l] as AudioStreamPlayer).playing
	return {"running": is_running(), "baked": is_baked(), "bake_ms": _bake_ms, "zone": _zone, "weather": _weather_id,
		"rain": _rain_amt, "hour": _get_hour(), "intensity": _intensity, "fade": _fade, "gains": _gains.duplicate(),
		"targets": _compute_targets(), "playing": playing, "next_train_ms": _next_train_ms, "next_bird_ms": _next_bird_ms}


# ============================================================================================ runtime

func _process(delta: float) -> void:
	if not _running:
		return
	if _bake_task >= 0:
		_finish_bake_task(false)
	tick(_now())
	_gain_accum += delta
	if _gain_accum >= GAIN_TICK_SEC:
		update_gains(_gain_accum)
		_gain_accum = 0.0


## Event scheduler (one-shots + hourly bell). Driven by _process; tests call it with a fake clock.
func tick(now: int) -> void:
	if not _running or _stopping:
		return
	if _last_tick_ms >= 0 and now < _last_tick_ms - 1000:
		# Clock went backwards (debug clock reset): rebase the schedule instead of firing everything or nothing.
		_next_train_ms = now + _rng.randi_range(90000, 180000)
		_next_bird_ms = now + _rng.randi_range(BIRD_MIN_MS, BIRD_MAX_MS)
		_last_chime_ms = -10000000
		_pending.clear()
	_last_tick_ms = now
	_update_hour(now)
	var i := 0
	while i < _pending.size():
		var p: Dictionary = _pending[i]
		if now >= int(p.t):
			_pending.remove_at(i)
			_fire_bell_strike(now, int(p.n))
		else:
			i += 1
	if now >= _next_train_ms:
		_next_train_ms = now + _rng.randi_range(TRAIN_MIN_MS, TRAIN_MAX_MS)
		if bool(_zone_cfg().train):
			_play_oneshot(TRAIN_SFX_IDS, &"train", now, -15.0, _rng.randf_range(0.93, 1.0))
	if now >= _next_bird_ms:
		var bf := _bird_factor()
		# Fewer birds => longer gaps; zero birds => just re-check later.
		var gap := _rng.randi_range(BIRD_MIN_MS, BIRD_MAX_MS)
		_next_bird_ms = now + int(gap / clampf(bf, 0.35, 1.0))
		if bf > 0.15 and bool(_zone_cfg().bird_events) and _rng.randf() < bf:
			_fire_bird(now)


func update_gains(dt: float) -> void:
	if not _running:
		return
	if _stopping:
		_fade = maxf(0.0, _fade - dt / FADE_OUT_SEC)
	else:
		_fade = minf(1.0, _fade + dt / FADE_IN_SEC)
	var tg := _compute_targets()
	_targets = tg
	var k := 1.0 - exp(-dt / SMOOTH_TAU_SEC)
	for l in LAYER_ORDER:
		var target: float = float(tg[l]) * _fade
		var cur: float = float(_gains[l])
		cur += (target - cur) * k
		if _stopping and _fade <= 0.0:
			cur = 0.0
		_gains[l] = cur
		var p: AudioStreamPlayer = _players.get(l, null)
		if p == null:
			continue
		var data: Dictionary = _layer_data.get(l, {})
		if data.is_empty():
			continue
		if cur > SILENT_LIN or target > SILENT_LIN:
			p.volume_db = float(LAYERS[l].base_db) + float(data.norm_db) + linear_to_db(maxf(cur, 0.00001))
			if not p.playing:
				var len_s: float = (data.stream as AudioStreamWAV).get_length()
				p.play(_rng.randf_range(0.0, maxf(0.0, len_s - 0.5)))
		elif p.playing:
			p.stop()  # zero CPU for silent layers (rain in dry weather, birds at night, tunnels)
	if _stopping and _fade <= 0.0:
		for l in LAYER_ORDER:
			var p2: AudioStreamPlayer = _players.get(l, null)
			if p2 != null and p2.playing:
				p2.stop()
		_running = false
		_stopping = false
		_disconnect_bus()



func _compute_targets() -> Dictionary:
	var z := _zone_cfg()
	var h := _hour_or_default()
	var day := _smooth(5.0, 7.0, h) * (1.0 - _smooth(19.5, 21.5, h))
	var rush := exp(-pow((h - 8.0) / 1.2, 2.0)) + exp(-pow((h - 17.0) / 1.5, 2.0))
	var t := {}
	t[&"wind"] = float(z.wind) * clampf(1.0 + 0.9 * _storm + 0.25 * _rain_amt - 0.55 * _fog, 0.2, 2.0)
	t[&"traffic"] = float(z.traffic) * lerpf(0.4, 1.0, day) * (1.0 + 0.3 * rush) * (1.0 + 0.2 * _rain_amt)
	t[&"crowd"] = float(z.crowd) * lerpf(0.2, 1.0, day) * (1.0 - 0.6 * _rain_amt)
	t[&"birds"] = float(z.birds) * _bird_factor()
	t[&"rain"] = float(z.rain) * _rain_amt
	for l in LAYER_ORDER:
		t[l] = clampf(float(t[l]) * _intensity, 0.0, 2.0)
	return t


func _bird_factor() -> float:
	var h := _hour_or_default()
	var day := _smooth(5.0, 7.0, h) * (1.0 - _smooth(19.0, 20.5, h))
	var dawn := exp(-pow((h - 6.3) / 1.0, 2.0))
	return clampf(0.7 * day + 0.8 * dawn, 0.0, 1.0) * clampf(1.0 - 0.9 * _rain_amt - _storm, 0.0, 1.0) * (1.0 - 0.6 * _fog)


func _zone_cfg() -> Dictionary:
	return ZONES.get(_zone, ZONES[&"campus"])


static func _smooth(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------------------------------- one-shots

func _fire_bird(now: int) -> void:
	for id in BIRD_SFX_IDS:
		if _sound_available(id):
			_play_oneshot([id], &"bird", now, -12.0, _rng.randf_range(0.92, 1.1))
			return
	# No registry sound for birds yet: play one of our own baked phrases (our scheduler is the cooldown).
	if _bird_fx.is_empty() and is_baked():
		_bird_fx = _cache[BAKE_SEED].get(&"birds_fx", [])
	if _bird_fx.is_empty():
		return
	if _bird_player == null:
		_bird_player = AudioStreamPlayer.new()
		_bird_player.name = "BirdOneShot"
		_bird_player.bus = _bus_name()
		_bird_player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_bird_player)
	var idx := _rng.randi_range(0, _bird_fx.size() - 1)
	if idx == _bird_fx_last and _bird_fx.size() > 1:
		idx = (idx + 1 + _rng.randi_range(0, _bird_fx.size() - 2)) % _bird_fx.size()
	_bird_fx_last = idx
	_bird_player.stream = _bird_fx[idx]
	_bird_player.pitch_scale = _rng.randf_range(0.94, 1.08)
	_bird_player.volume_db = -14.0 + float(_zone_cfg().oneshot_db) + linear_to_db(maxf(_intensity * maxf(_fade, 0.05), 0.0001))
	_bird_player.play()
	_log_event(&"amb_bird_chirp_local", now, true, &"bird")


func _update_hour(now: int) -> void:
	var h := _get_hour()
	if h < 0.0:
		return
	var hi := int(floor(h)) % 24
	if _last_hour_int < 0:
		_last_hour_int = hi
		return
	if hi == _last_hour_int:
		return
	_last_hour_int = hi
	if not bool(_zone_cfg().bell):
		return
	if now - _last_chime_ms < BELL_MIN_INTERVAL_MS:
		return  # accelerated debug clocks: don't machine-gun the bell tower
	_last_chime_ms = now
	var strikes: int = mini(((hi + 11) % 12) + 1, BELL_MAX_STRIKES)
	_fire_bell_strike(now, 0)
	for s in range(1, strikes):
		_pending.append({"t": now + s * BELL_STRIKE_GAP_MS, "kind": &"bell", "n": s})


func _fire_bell_strike(now: int, n: int) -> void:
	_play_oneshot(BELL_SFX_IDS, &"bell", now, -9.0 - 1.5 * n, 1.0)


func _play_oneshot(ids: Array, kind: StringName, now: int, vol_db: float, pitch: float) -> void:
	var id: StringName = ids[0]
	for cand in ids:
		if _sound_available(cand):
			id = cand
			break
	var d := _get_director()
	if d == null or not d.has_method(&"play_sfx"):
		return
	var opts := {"volume_db": vol_db + float(_zone_cfg().oneshot_db) + linear_to_db(maxf(_intensity, 0.0001)),
		"pitch": pitch, "bus": _bus_name(), "priority": 5}
	var r: Variant = d.call(&"play_sfx", id, null, opts)
	var ok := true if r == null else bool(r)
	if ok:
		_log_event(id, now, false, kind)


func _log_event(id: StringName, now: int, local: bool, kind: StringName) -> void:
	_events.append({"id": id, "t": now, "local": local, "kind": kind})
	if _events.size() > 256:
		_events.remove_at(0)


## True if the director/registry/patch table knows this id (cached).
func _sound_available(id: StringName) -> bool:
	if _sound_ok.has(id):
		return _sound_ok[id]
	var ok := false
	var d := _get_director()
	if d != null and d.has_method(&"has_sound"):
		ok = bool(d.call(&"has_sound", id))
	else:
		var path := "res://audio/SFXPatches.gd"
		if ResourceLoader.exists(path):
			var scr: Script = load(path)
			if scr != null and scr.can_instantiate():
				var names := {}
				for m in scr.get_script_method_list():
					names[m.name] = true
				if names.has("has_patch"):
					ok = bool(scr.call(&"has_patch", id))
				elif names.has("resolve_patch_id") or names.has("get_patch_stream"):
					ok = id == &"train_horn" or id == &"sfx_carillon_bell"
	_sound_ok[id] = ok
	return ok


# ---------------------------------------------------------------------------------------- environment

func _connect_bus() -> void:
	if _eb_connected or not is_inside_tree():
		return
	var eb := get_node_or_null(^"/root/EventBus")
	if eb != null and eb.has_signal(&"weather_state_changed") and not eb.is_connected(&"weather_state_changed", _on_weather):
		eb.connect(&"weather_state_changed", _on_weather)
	_eb_connected = true


func _disconnect_bus() -> void:
	if not _eb_connected or not is_inside_tree():
		_eb_connected = false
		return
	var eb := get_node_or_null(^"/root/EventBus")
	if eb != null and eb.has_signal(&"weather_state_changed") and eb.is_connected(&"weather_state_changed", _on_weather):
		eb.disconnect(&"weather_state_changed", _on_weather)
	_eb_connected = false


func _read_initial_weather() -> void:
	if _weather_id != &"" or not is_inside_tree():
		return
	var gs := get_node_or_null(^"/root/GameState")
	if gs != null and "weather_state" in gs:
		var wet := 0.0
		if "rain_wetness" in gs:
			wet = float(gs.get("rain_wetness"))
		_on_weather(StringName(str(gs.get("weather_state"))), wet)


func _on_weather(weather_id: StringName, wetness: float) -> void:
	_weather_id = weather_id
	var s := String(weather_id).to_lower()
	_rain_amt = 0.0
	_storm = 0.0
	_fog = 0.0
	if s.contains("storm") or s.contains("thunder") or s.contains("heavy"):
		_rain_amt = 1.0
		_storm = 1.0
	elif s.contains("rain") or s.contains("drizzle") or s.contains("shower"):
		_rain_amt = 0.6
	elif s.contains("fog"):
		_fog = 1.0
	if _rain_amt > 0.0 and is_finite(wetness):
		_rain_amt *= lerpf(0.75, 1.0, clampf(wetness, 0.0, 1.0))


func _get_hour() -> float:
	if _manual_hour >= 0.0:
		return _manual_hour
	if _time_source == null or not is_instance_valid(_time_source):
		_time_source = null
		var now := _now()
		if now - _time_source_scan_ms > 20000 and is_inside_tree():
			_time_source_scan_ms = now
			_time_source = _find_time_source()
	if _time_source != null and _time_source.has_method(&"get_time_of_day"):
		var h: Variant = _time_source.call(&"get_time_of_day")
		if typeof(h) == TYPE_FLOAT or typeof(h) == TYPE_INT:
			return fposmod(float(h), 24.0)
	return -1.0


func _hour_or_default() -> float:
	var h := _get_hour()
	return h if h >= 0.0 else 14.0


## Bounded breadth-first search for a WeatherTimeController-like node (get_time_of_day). Max 3000 nodes.
func _find_time_source() -> Object:
	var tree := get_tree()
	if tree == null:
		return null
	var start: Node = tree.current_scene if tree.current_scene != null else tree.root
	var queue: Array[Node] = [start]
	var visited := 0
	while not queue.is_empty() and visited < 3000:
		var n: Node = queue.pop_front()
		visited += 1
		if n != self and n.has_method(&"get_time_of_day"):
			return n
		for c in n.get_children():
			queue.append(c)
	return null


# ---------------------------------------------------------------------------------------- plumbing

func _now() -> int:
	var d := _get_director()
	if d != null and d.has_method(&"now_ms"):
		return int(d.call(&"now_ms"))
	return Time.get_ticks_msec()


func _get_director() -> Object:
	if _director != null and is_instance_valid(_director):
		return _director
	if is_inside_tree():
		var d := get_node_or_null(^"/root/AudioDirector")
		if d != null:
			_director = d
			return d
	return null


func _bus_name() -> StringName:
	return AMBIENT_BUS if AudioServer.get_bus_index(AMBIENT_BUS) >= 0 else &"Master"


func _ensure_players() -> void:
	for l in LAYER_ORDER:
		if _players.has(l) and is_instance_valid(_players[l]):
			continue
		var p := AudioStreamPlayer.new()
		p.name = "Bed_%s" % l
		p.bus = _bus_name()
		p.volume_db = -80.0
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		_players[l] = p


func _attach_streams() -> void:
	if not is_baked():
		return
	var c: Dictionary = _cache[BAKE_SEED]
	for l in LAYER_ORDER:
		_layer_data[l] = c[l]
		var p: AudioStreamPlayer = _players.get(l, null)
		if p != null and p.stream != c[l].stream:
			p.stream = c[l].stream
	_bird_fx = c.get(&"birds_fx", [])


func _kick_bake() -> void:
	if _bake_task >= 0 or is_baked():
		return
	_bake_out = {}
	var t0 := Time.get_ticks_usec()
	_bake_out["t0"] = t0
	_bake_task = WorkerThreadPool.add_group_task(_bake_task_item, LAYER_ORDER.size() + 1, -1, false, "AmbientBeds bake")


func _bake_task_item(i: int) -> void:
	var key: StringName
	var val: Variant
	if i < LAYER_ORDER.size():
		key = LAYER_ORDER[i]
		val = _bake_layer(key, BAKE_SEED + i * 7919)
	else:
		key = &"birds_fx"
		val = _bake_bird_fx(BAKE_SEED + 104729)
	_bake_mutex.lock()
	_bake_out[key] = val
	_bake_mutex.unlock()


func _finish_bake_task(block: bool) -> void:
	if _bake_task < 0:
		return
	if not block and not WorkerThreadPool.is_group_task_completed(_bake_task):
		return
	WorkerThreadPool.wait_for_group_task_completion(_bake_task)
	_bake_task = -1
	_bake_mutex.lock()
	var out := _bake_out.duplicate()
	_bake_mutex.unlock()
	var t0: int = int(out.get("t0", Time.get_ticks_usec()))
	out.erase("t0")
	var complete := out.has(&"birds_fx")
	for l in LAYER_ORDER:
		complete = complete and out.has(l)
	if complete and not is_baked():
		_cache[BAKE_SEED] = out
		_bake_ms = (Time.get_ticks_usec() - t0) / 1000.0
	_attach_streams()


# ============================================================================================ synthesis
# All static, thread-safe (no scene access). Buffers are interleaved stereo float.

static func _bake_layer(layer: StringName, seed: int) -> Dictionary:
	var cfg: Dictionary = LAYERS[layer]
	var rate: int = int(cfg.rate)
	var n_loop := int(LOOP_SEC * rate)
	var n_x := int(XFADE_SEC * rate)
	var n_total := n_loop + n_x
	var buf: PackedFloat32Array
	match layer:
		&"wind": buf = _synth_wind(rate, n_loop, n_total, seed)
		&"traffic": buf = _synth_traffic(rate, n_loop, n_total, seed)
		&"crowd": buf = _synth_crowd(rate, n_loop, n_total, seed)
		&"birds": buf = _synth_birds(rate, n_loop, n_total, seed)
		_: buf = _synth_rain(rate, n_loop, n_total, seed)
	var looped := _make_seamless(buf, 2, n_loop, n_x)
	var norm_db := _normalize(looped, float(cfg.get("rms_db", -20.0)), float(cfg.get("peak", 0.0)))
	var stream := _to_wav(looped, rate, true, true, n_loop)
	return {"stream": stream, "norm_db": norm_db}


## Equal-power crossfade of the render tail [n_loop, n_loop+n_x) into the head; result is n_loop frames
## whose last frame flows continuously into frame 0.
static func _make_seamless(buf: PackedFloat32Array, ch: int, n_loop: int, n_x: int) -> PackedFloat32Array:
	var out := buf.slice(0, n_loop * ch)
	var inv := 1.0 / float(n_x)
	for i in n_x:
		var x := float(i) * inv
		var gin := sin(x * PI * 0.5)
		var gout := cos(x * PI * 0.5)
		var a := i * ch
		var b := (n_loop + i) * ch
		for c in ch:
			out[a + c] = buf[a + c] * gin + buf[b + c] * gout
	return out


## Measures RMS/peak. Returns the dB gain the player must apply to hit the target; only rewrites samples
## (in place) when needed to stay clear of 16-bit clipping or quantization.
static func _normalize(buf: PackedFloat32Array, rms_db: float, peak_target: float, force_bake: bool = false) -> float:
	var n := buf.size()
	var ss := 0.0
	var pk := 0.0
	for i in n:
		var v := buf[i]
		ss += v * v
		var av := absf(v)
		if av > pk:
			pk = av
	if n == 0 or pk <= 0.0:
		return 0.0
	var rms := sqrt(ss / n)
	var want := peak_target / pk if peak_target > 0.0 else db_to_linear(rms_db) / maxf(rms, 1e-9)
	var bake_scale := 1.0
	if force_bake:
		bake_scale = want
	elif pk > 0.97 or pk < 0.25:
		bake_scale = 0.9 / pk
	if bake_scale != 1.0:
		for i in n:
			buf[i] *= bake_scale
	return linear_to_db(want / bake_scale)


static func _to_wav(buf: PackedFloat32Array, rate: int, stereo: bool, loop: bool, n_frames: int) -> AudioStreamWAV:
	var ch := 2 if stereo else 1
	var s := AudioStreamWAV.new()
	var bytes := PackedByteArray()
	bytes.resize(n_frames * ch * 2)
	var n := n_frames * ch
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32767.0))
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = stereo
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = n_frames
	else:
		s.loop_mode = AudioStreamWAV.LOOP_DISABLED
	return s


static func _periodic_env(rng: RandomNumberGenerator, ks: Array) -> Array:
	var ph := []
	for i in ks.size():
		ph.append(rng.randf() * TAU)
	return ph


static func _synth_wind(rate: int, n_loop: int, n_total: int, seed: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n_total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ks: Array = [1, 2, 3, 5, 7, 11]
	var amps: Array = [1.0, 0.7, 0.5, 0.35, 0.25, 0.15]
	var ph_l := _periodic_env(rng, ks)
	var ph_r: Array = []
	for p in ph_l:
		ph_r.append(float(p) + rng.randf_range(0.25, 0.9))
	var amp_sum := 0.0
	for a in amps:
		amp_sum += float(a)
	var s_l: int = rng.randi() & 0x7fffffff
	var s_r: int = rng.randi() & 0x7fffffff
	var l1l := 0.0
	var l2l := 0.0
	var l1r := 0.0
	var l2r := 0.0
	var lo_l := 0.0
	var bd_l := 0.0
	var lo_r := 0.0
	var bd_r := 0.0
	var w_loop := TAU / float(n_loop)
	var block := 32
	var b := 0
	while b < n_total:
		var el := 0.0
		var er := 0.0
		for k in ks.size():
			var ang := w_loop * float(ks[k]) * float(b)
			el += float(amps[k]) * sin(ang + float(ph_l[k]))
			er += float(amps[k]) * sin(ang + float(ph_r[k]))
		var gl := clampf(0.5 + 0.8 * el / amp_sum, 0.0, 1.0)
		var gr := clampf(0.5 + 0.8 * er / amp_sum, 0.0, 1.0)
		gl = gl * gl * (3.0 - 2.0 * gl)
		gr = gr * gr * (3.0 - 2.0 * gr)
		var al := 0.025 + 0.16 * gl
		var ar := 0.025 + 0.16 * gr
		var ampl := (0.3 + 0.7 * gl) * 3.0
		var ampr := (0.3 + 0.7 * gr) * 3.0
		var fl := 2.0 * sin(PI * (260.0 + 540.0 * gl) / rate)
		var fr := 2.0 * sin(PI * (300.0 + 560.0 * gr) / rate)
		var hwl := 0.07 * gl * gl
		var hwr := 0.07 * gr * gr
		var e := mini(b + block, n_total)
		for i in range(b, e):
			s_l = (s_l * 1103515245 + 12345) & 0x7fffffff
			s_r = (s_r * 1103515245 + 12345) & 0x7fffffff
			var wl := float(s_l) * INV31 - 1.0
			var wr := float(s_r) * INV31 - 1.0
			l1l += al * (wl - l1l)
			l2l += al * (l1l - l2l)
			l1r += ar * (wr - l1r)
			l2r += ar * (l1r - l2r)
			lo_l += fl * bd_l
			bd_l += fl * (wl - lo_l - 0.12 * bd_l)
			lo_r += fr * bd_r
			bd_r += fr * (wr - lo_r - 0.12 * bd_r)
			out[i * 2] = l2l * ampl + bd_l * hwl
			out[i * 2 + 1] = l2r * ampr + bd_r * hwr
		b = e
	return out


static func _synth_traffic(rate: int, n_loop: int, n_total: int, seed: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n_total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var m := rng.randi_range(7, 10)
	var cs := PackedFloat32Array()
	var ws := PackedFloat32Array()
	var am := PackedFloat32Array()
	var dirs := PackedFloat32Array()
	for j in m:
		cs.append(rng.randf() * n_loop)
		ws.append(rng.randf_range(1.6, 4.2) * rate)
		am.append(rng.randf_range(0.35, 1.0))
		dirs.append(1.0 if rng.randf() < 0.5 else -1.0)
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var s_l: int = rng.randi() & 0x7fffffff
	var s_r: int = rng.randi() & 0x7fffffff
	var s_p: int = rng.randi() & 0x7fffffff
	var bl1 := 0.0
	var bl2 := 0.0
	var br1 := 0.0
	var br2 := 0.0
	var p1 := 0.0
	var p2 := 0.0
	var half := n_loop * 0.5
	var w_loop := TAU / float(n_loop)
	var block := 32
	var b := 0
	while b < n_total:
		var env := 0.0
		var pan := 0.0
		for j in m:
			var d := fposmod(float(b) - cs[j] + half, float(n_loop)) - half
			var x := d / ws[j]
			var g := am[j] * exp(-x * x)
			env += g
			pan += g * clampf(x * 0.7, -1.0, 1.0) * dirs[j]
		pan = clampf(pan / maxf(env, 0.0001), -1.0, 1.0)
		env = minf(env, 1.4)
		var base_env := 0.8 + 0.12 * sin(w_loop * b + ph1) + 0.08 * sin(w_loop * 3.0 * b + ph2)
		var ap := 0.04 + 0.22 * minf(env, 1.0)
		var gl := sqrt(0.5 * (1.0 - pan)) * env * 2.2
		var gr := sqrt(0.5 * (1.0 + pan)) * env * 2.2
		var bg := 7.0 * base_env
		var e := mini(b + block, n_total)
		for i in range(b, e):
			s_l = (s_l * 1103515245 + 12345) & 0x7fffffff
			s_r = (s_r * 1103515245 + 12345) & 0x7fffffff
			s_p = (s_p * 1103515245 + 12345) & 0x7fffffff
			bl1 += 0.03 * ((float(s_l) * INV31 - 1.0) - bl1)
			bl2 += 0.03 * (bl1 - bl2)
			br1 += 0.03 * ((float(s_r) * INV31 - 1.0) - br1)
			br2 += 0.03 * (br1 - br2)
			p1 += ap * ((float(s_p) * INV31 - 1.0) - p1)
			p2 += ap * (p1 - p2)
			out[i * 2] = bl2 * bg + p2 * gl
			out[i * 2 + 1] = br2 * bg + p2 * gr
		b = e
	return out


static func _synth_crowd(rate: int, n_loop: int, n_total: int, seed: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n_total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# Continuous distant wash (bandpassed noise, slow periodic swell).
	var s_l: int = rng.randi() & 0x7fffffff
	var s_r: int = rng.randi() & 0x7fffffff
	var lo_l := 0.0
	var bd_l := 0.0
	var lo_r := 0.0
	var bd_r := 0.0
	var fw := 2.0 * sin(PI * 650.0 / rate)
	var w_loop := TAU / float(n_loop)
	var ph := rng.randf() * TAU
	for i in n_total:
		var sw := 0.11 * (0.75 + 0.25 * sin(w_loop * 2.0 * i + ph))
		s_l = (s_l * 1103515245 + 12345) & 0x7fffffff
		s_r = (s_r * 1103515245 + 12345) & 0x7fffffff
		lo_l += fw * bd_l
		bd_l += fw * ((float(s_l) * INV31 - 1.0) - lo_l - 0.8 * bd_l)
		lo_r += fw * bd_r
		bd_r += fw * ((float(s_r) * INV31 - 1.0) - lo_r - 0.8 * bd_r)
		out[i * 2] = bd_l * sw
		out[i * 2 + 1] = bd_r * sw
	# Talkers: phrases of syllables, pulse+noise excitation through two formant band-passes.
	var s_n: int = rng.randi() & 0x7fffffff
	var talkers := 5
	for tk in talkers:
		var pan := rng.randf_range(-0.85, 0.85)
		var gl := sqrt(0.5 * (1.0 - pan))
		var gr := sqrt(0.5 * (1.0 + pan))
		var f0_base := rng.randf_range(95.0, 215.0)
		var tgain := rng.randf_range(0.25, 0.6)
		var t := int(rng.randf_range(0.0, 4.0) * rate)
		var phase := 0.0
		var a_lo := 0.0
		var a_bd := 0.0
		var b_lo := 0.0
		var b_bd := 0.0
		while t < n_total:
			var phrase_end := t + int(rng.randf_range(1.4, 4.2) * rate)
			var inton := rng.randf_range(-0.1, 0.12)
			while t < phrase_end and t < n_total:
				var syl := int(rng.randf_range(0.11, 0.3) * rate)
				var f1 := 2.0 * sin(PI * rng.randf_range(320.0, 850.0) / rate)
				var f2 := 2.0 * sin(PI * rng.randf_range(950.0, 2300.0) / rate)
				var f0 := f0_base * (1.0 + inton + rng.randf_range(-0.06, 0.06))
				var dph := f0 / rate
				var amp := tgain * rng.randf_range(0.55, 1.0)
				var inv := 1.0 / float(syl)
				for j in syl:
					var idx := t + j
					if idx >= n_total:
						break
					var x := float(j) * inv
					var env := 4.0 * x * (1.0 - x)
					env *= env
					phase += dph
					if phase >= 1.0:
						phase -= 1.0
					s_n = (s_n * 1103515245 + 12345) & 0x7fffffff
					var exc := (2.0 * phase - 1.0) * 0.7 + (float(s_n) * INV31 - 1.0) * 0.3
					a_lo += f1 * a_bd
					a_bd += f1 * (exc - a_lo - 0.3 * a_bd)
					b_lo += f2 * b_bd
					b_bd += f2 * (exc - b_lo - 0.35 * b_bd)
					var v := (a_bd + 0.45 * b_bd) * env * amp
					out[idx * 2] += v * gl
					out[idx * 2 + 1] += v * gr
				t += syl + int(rng.randf_range(0.0, 0.07) * rate)
				inton -= 0.02
			t += int(rng.randf_range(0.8, 4.5) * rate)
	# Distance: gentle lowpass on the whole bed.
	var zl := 0.0
	var zr := 0.0
	for i in n_total:
		zl += 0.38 * (out[i * 2] - zl)
		zr += 0.38 * (out[i * 2 + 1] - zr)
		out[i * 2] = zl
		out[i * 2 + 1] = zr
	return out


## Adds one chirp into an interleaved buffer (ch 1 or 2). f glides f_a -> f_b with optional trill.
static func _add_chirp(buf: PackedFloat32Array, ch: int, rate: int, start: int, dur_s: float, f_a: float, f_b: float,
		trill_hz: float, trill_depth: float, amp: float, pan: float) -> void:
	var n := int(dur_s * rate)
	var frames := buf.size() / ch
	var gl := sqrt(0.5 * (1.0 - pan))
	var gr := sqrt(0.5 * (1.0 + pan))
	var phase := 0.0
	var inv := 1.0 / float(maxi(n, 1))
	for j in n:
		var idx := start + j
		if idx >= frames:
			break
		if idx < 0:
			continue
		var x := float(j) * inv
		var f := lerpf(f_a, f_b, x * x * (3.0 - 2.0 * x))
		if trill_hz > 0.0:
			f *= 1.0 + trill_depth * sin(TAU * trill_hz * float(j) / rate)
		phase += f / rate
		var env := sin(PI * x)
		env = env * env * (1.0 - 0.3 * x)
		var v := (sin(TAU * phase) + 0.18 * sin(2.0 * TAU * phase)) * env * amp
		if ch == 2:
			buf[idx * 2] += v * gl
			buf[idx * 2 + 1] += v * gr
		else:
			buf[idx] += v


## One bird phrase starting at frame t. Returns the frame after the phrase.
static func _add_bird_phrase(buf: PackedFloat32Array, ch: int, rate: int, rng: RandomNumberGenerator, t: int,
		species: int, amp: float, pan: float) -> int:
	match species:
		0:  # warbler: 3-6 gliding notes
			var notes := rng.randi_range(3, 6)
			for k in notes:
				var d := rng.randf_range(0.09, 0.2)
				var fa := rng.randf_range(2100.0, 3600.0)
				_add_chirp(buf, ch, rate, t, d, fa, fa * rng.randf_range(0.8, 1.25), 0.0, 0.0, amp * rng.randf_range(0.7, 1.0), pan)
				t += int((d + rng.randf_range(0.04, 0.11)) * rate)
		1:  # two-note "fee-bee" whistle
			var base := rng.randf_range(3500.0, 4100.0)
			_add_chirp(buf, ch, rate, t, 0.32, base, base * 0.98, 0.0, 0.0, amp, pan)
			t += int(0.42 * rate)
			_add_chirp(buf, ch, rate, t, 0.36, base * 0.86, base * 0.84, 6.0, 0.01, amp * 0.9, pan)
			t += int(0.4 * rate)
		2:  # sparrow-like chips
			var chips := rng.randi_range(4, 9)
			var f := rng.randf_range(4200.0, 5800.0)
			for k in chips:
				_add_chirp(buf, ch, rate, t, rng.randf_range(0.025, 0.045), f * 1.05, f * 0.9, 0.0, 0.0, amp * 0.7, pan)
				t += int(rng.randf_range(0.055, 0.09) * rate)
		_:  # cardinal-like down-slurs with trill
			var reps := rng.randi_range(3, 5)
			for k in reps:
				_add_chirp(buf, ch, rate, t, 0.22, rng.randf_range(3800.0, 4300.0), rng.randf_range(1700.0, 2100.0), 38.0, 0.015, amp, pan)
				t += int(rng.randf_range(0.28, 0.36) * rate)
	return t


static func _synth_birds(rate: int, _n_loop: int, n_total: int, seed: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n_total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	# 3-4 individual birds at fixed positions, each calling with its own species and rhythm.
	var birds := rng.randi_range(3, 4)
	for bi in birds:
		var species := bi % 4
		var pan := rng.randf_range(-0.9, 0.9)
		var amp := rng.randf_range(0.25, 0.75)
		var t := int(rng.randf_range(0.0, 6.0) * rate)
		while t < n_total - rate:
			t = _add_bird_phrase(out, 2, rate, rng, t, species, amp * rng.randf_range(0.8, 1.0), pan)
			t += int(rng.randf_range(3.0, 9.0) * rate)
	return out


static func _synth_rain(rate: int, n_loop: int, n_total: int, seed: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n_total * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var s_l: int = rng.randi() & 0x7fffffff
	var s_r: int = rng.randi() & 0x7fffffff
	var hl := 0.0
	var hr := 0.0
	var ll := 0.0
	var lr := 0.0
	var rl := 0.0
	var rr := 0.0
	var w_loop := TAU / float(n_loop)
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var block := 64
	var b := 0
	while b < n_total:
		var sw := 0.85 + 0.1 * sin(w_loop * 2.0 * b + ph1) + 0.05 * sin(w_loop * 5.0 * b + ph2)
		var e := mini(b + block, n_total)
		for i in range(b, e):
			s_l = (s_l * 1103515245 + 12345) & 0x7fffffff
			s_r = (s_r * 1103515245 + 12345) & 0x7fffffff
			var wl := float(s_l) * INV31 - 1.0
			var wr := float(s_r) * INV31 - 1.0
			hl += 0.07 * (wl - hl)        # running lowpass (for highpass = w - hl)
			hr += 0.07 * (wr - hr)
			ll += 0.82 * ((wl - hl) - ll)  # top-end rolloff ~6 kHz
			lr += 0.82 * ((wr - hr) - lr)
			rl += 0.018 * (wl - rl)        # surface rumble
			rr += 0.018 * (wr - rr)
			out[i * 2] = (ll * 0.33 + rl * 1.6) * sw
			out[i * 2 + 1] = (lr * 0.33 + rr * 1.6) * sw
		b = e
	# Droplets: short decaying pings, ~45/s per side, power-law amplitudes.
	var drops := int(45.0 * float(n_total) / rate) * 2
	for k in drops:
		var c := k & 1
		var at := rng.randi_range(0, n_total - 1)
		var f := rng.randf_range(1400.0, 5200.0)
		var dec := rng.randf_range(0.0025, 0.009)
		var a := pow(rng.randf(), 3.0) * 0.45
		var n := int(dec * 5.0 * rate)
		var w := TAU * f / rate
		var kdec := exp(-1.0 / (dec * rate))
		var g := a
		for j in n:
			var idx := at + j
			if idx >= n_total:
				break
			out[idx * 2 + c] += sin(w * j) * g
			g *= kdec
	return out


static func _bake_bird_fx(seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var rate := 22050
	var res: Array = []
	for v in 5:
		var n := int(1.8 * rate)
		var buf := PackedFloat32Array()
		buf.resize(n)
		var end := _add_bird_phrase(buf, 1, rate, rng, int(0.02 * rate), v % 4, 0.8, 0.0)
		end = mini(end + int(0.15 * rate), n)
		_normalize(buf, -20.0, 0.8, true)  # consistent 0.8 peak across variants; level set by caller
		res.append(_to_wav(buf, rate, false, false, end))
	return res
