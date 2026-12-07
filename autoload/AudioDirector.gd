extends Node
## AudioDirector: the single sound facade (Audio CORE). See audio/AUDIO_TEAM_CONTRACT.md.
##
## Children, created in _ready() in this order (siblings are loaded with load() and guarded,
## so a missing or broken sibling file degrades gracefully instead of breaking the autoload):
##   BusController -> SoundRegistry (RefCounted) -> SfxPlayer -> BarkLibrary -> VoiceManager
##   -> MusicDirector -> EventRouter -> AudioDebugOverlay (hidden; F10 / --audio_debug).
## Nothing plays in _ready(). Menu music starts (deferred) only when music is enabled and the
## current scene looks like a front-end scene.
##
## Clock: every module reads now_ms(). Tests drive a debug clock with set_debug_clock_ms()
## and advance_debug_clock(), which also runs one synchronous update tick.

const ShuffleBagScript := preload("res://audio/director/ShuffleBag.gd")
const SoundRegistryScript := preload("res://audio/director/SoundRegistry.gd")
const SfxPlayerScript := preload("res://audio/director/SfxPlayer.gd")

const BUS_CONTROLLER_PATH := "res://audio/director/BusController.gd"
const BARK_LIBRARY_PATH := "res://audio/director/BarkLibrary.gd"
const VOICE_MANAGER_PATH := "res://audio/director/VoiceManager.gd"
const MUSIC_DIRECTOR_PATH := "res://audio/music/MusicDirector.gd"
const EVENT_ROUTER_PATH := "res://audio/director/EventRouter.gd"
const DEBUG_OVERLAY_PATH := "res://audio/director/AudioDebugOverlay.gd"
const BARKS_DIR := "res://data/audio/barks"

const MUSIC_STATES: Array[StringName] = [&"off", &"menu", &"explore", &"combat", &"boss", &"rest_stop"]
const STINGERS: Array[StringName] = [
	&"wave_clear", &"sector_won", &"sector_lost", &"boss_down", &"player_down", &"level_up", &"victory", &"defeat",
	&"hail_purdue_real",
]
const HAIL_PURDUE_ID := &"hail_purdue_real"
const FRONTEND_SCENE_HINTS: Array[String] = ["frontend", "front_end", "title", "main_menu", "mainmenu", "menu", "lobby"]
## Fallback combat hysteresis (only used when MusicDirector is missing).
const COMBAT_EXIT_MS := 10000
const SUBTITLE_FALLBACK_GAP_MS := 1500
## Hot ids prewarmed first (besides the current loadout's weapons and every ui_/footstep id).
const PREWARM_HOT_IDS: Array[StringName] = [
	&"enemy_death", &"enemy_hit_hull", &"enemy_hit_shield", &"shield_break", &"weakpoint_crit",
	&"explosion_small", &"wpn_generic_reload", &"wpn_generic_equip", &"wpn_generic_empty",
	&"pickup_bb", &"pickup_ammo", &"pickup_health", &"revive_tick", &"player_downed_sting",
]
## Match-load prewarm: every combat-critical patch (16 weapons x all events, robots/bosses, boss cues,
## announcer/objective stingers, sfx_player_*, UI) goes to the FRONT of the bake queue as soon as a
## match starts loading (also under Dummy), so no first play in combat hits the silent placeholder.
## Critical = every registered id except these world/vehicle/cinematic ones.
const CRITICAL_EXCLUDE_PREFIXES: Array[String] = [
	"vehicle_", "sfx_vehicle_", "bus_", "traffic_", "citybus_", "cine_", "train_bell", "train_chuff",
	"sfx_siren", "sfx_cowcatcher", "sfx_scooter", "sfx_hack_can", "amb_", "ambient",
]
const CRITICAL_EXCLUDE_TOKENS: Array[String] = ["carillon"]
## Vehicle/traffic one-shots: critical too, but queued AFTER every combat id (weapons, robots, bosses,
## stingers, UI). Explicit list first (most audible: explosions, impacts, horns, brakes, bus doors), then
## every other registered id with these prefixes. cine_/amb_/carillon stay excluded.
const VEHICLE_CRITICAL_IDS: Array[StringName] = [
	&"explosion_large", &"vehicle_explode", &"sfx_vehicle_explode", &"vehicle_disabled", &"sfx_vehicle_disabled",
	&"vehicle_impact", &"sfx_vehicle_impact", &"sfx_cowcatcher_ram", &"vehicle_horn", &"sfx_vehicle_horn",
	&"traffic_horn_far", &"vehicle_train_horn", &"sfx_train_horn", &"vehicle_brake_screech",
	&"traffic_brake_screech", &"vehicle_skid", &"bus_door_open", &"bus_door_close", &"bus_kneel_hiss",
	&"vehicle_enter", &"vehicle_exit", &"sfx_siren_toggle", &"sfx_scooter_hop", &"sfx_hack_can_hijack",
	&"delivery_bot_chirp", &"vehicle_hazard_tick", &"citybus_depart",
]
const VEHICLE_CRITICAL_PREFIXES: Array[String] = [
	"vehicle_", "sfx_vehicle_", "bus_", "traffic_", "citybus_", "sfx_siren", "sfx_cowcatcher", "sfx_scooter",
	"sfx_hack_can",
]
const MATCH_LOAD_STATES: Array[StringName] = [&"lobby", &"intro", &"sector", &"boss", &"extract"]
const MATCH_COMBAT_STATES: Array[StringName] = [&"sector", &"boss"]
const MATCH_PREWARM_INFLIGHT_MAX := 4
const CINE_INFLIGHT_MAX := 2        # bake cap while a cutscene / the intro plays ...
const CINE_RESERVED_CORES := 4      # ... = min(CINE_INFLIGHT_MAX, max(1, cores - CINE_RESERVED_CORES))
const BAKE_LOW_PRIORITY_THREADS_DEFAULT := true    # dedicated Thread.PRIORITY_LOW bakers (measured: lower frame spikes than the pool)

signal subtitle(speaker: StringName, text: String, duration_sec: float, category: StringName)
signal sound_played(id: StringName, variant: int, bus: StringName)
signal voice_started(line_id: StringName, category: StringName, text: String, duration_sec: float)
signal music_state_changed(state: StringName)

## Module references (public so siblings can discover them, e.g. VoiceManager looks up bark_library).
var bus_controller: Node = null
var registry: RefCounted = null
var sfx: Node = null
var bark_library: Node = null
var voice: Node = null
var music: Node = null
var router: Node = null
var overlay: Node = null

var _module_status: Dictionary = {}
var _debug_clock_ms: int = -1
var _seed: int = -1
var _music_requested: bool = false
var _music_state: StringName = &"off"          # last state reported through music_state_changed
var _fallback_state: StringName = &"off"       # logical state when MusicDirector is missing
var _fallback_base_state: StringName = &"off"
var _music_enabled: bool = true
var _music_intensity: float = 0.0
var _setting_music_enabled: bool = false       # re-entrancy guard for Settings persistence
var _last_combat_ms: int = -1000000
var _last_subtitle_fallback_ms: int = -1000000
var _counters: Dictionary = {
	"sfx_requests": 0, "sfx_played": 0, "ui_requests": 0, "weapon_requests": 0,
	"voice_requests": 0, "voice_accepted": 0, "barks_requested": 0, "barks_spoken": 0,
	"announces_requested": 0, "announces_spoken": 0, "music_state_requests": 0,
	"music_state_changes": 0, "stingers": 0, "combat_activity": 0, "subtitle_fallbacks": 0,
}
var _stingers_played: Dictionary = {}
var _prewarm_active: bool = false
var _prewarm_hot: Array[StringName] = []      # hot patch ids (resolved), checked for "hot done"
var _prewarm_report: Dictionary = {}
var _prewarm_last_completed: int = -1
var _match_prewarm: Dictionary = {}          # match-load prewarm report (empty = not started)
var _match_prewarm_active: bool = false
var _critical_ids: Array[StringName] = []
var _critical_patches: Array[StringName] = []
var _mp_last_completed: int = -1
var _mp_last_frame_us: int = 0
var _bake_full_inflight: int = 2    # wanted concurrent bakes outside cutscenes (SoundRegistry.MAX_INFLIGHT_BAKES)
var _cine_active: bool = false
var _cine_intro: bool = false
var _cine_bus: bool = false
var _cine_poll_frame: int = 0
var _cine_started_ms: int = 0
var _cine_total_ms: int = 0
var _proc_max_us: int = 0      # worst AudioDirector._process cost (main thread), for attribution
var _proc_over_2ms: int = 0
var _proc_parts: Dictionary = {}   # part -> worst main-thread usec (sfx/voice/music/prewarm/pump)


func _part_max(part: StringName, us: int) -> void:
	if us > int(_proc_parts.get(part, 0)):
		_proc_parts[part] = us
var _voice_streams: Node = null
var _boot_ms: int = 0
var _ready_done: bool = false
var _trace: bool = false   # --audio_trace: print settings/music-state milestones (boot checks)


# ------------------------------------------------------------------ lifecycle

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_boot_ms = Time.get_ticks_msec()
	_trace = _cmdline_has("--audio_trace")

	bus_controller = _load_module(&"BusController", BUS_CONTROLLER_PATH)
	if bus_controller != null:
		_call(bus_controller, &"setup", [self])
		_call(bus_controller, &"apply_from_settings", [])

	registry = SoundRegistryScript.new()
	registry.call(&"setup", self)
	_module_status[&"SoundRegistry"] = "ok"

	sfx = SfxPlayerScript.new()
	sfx.name = "SfxPlayer"
	add_child(sfx)
	sfx.call(&"setup", self, registry)
	sfx.connect(&"played", _on_sfx_played)
	_module_status[&"SfxPlayer"] = "ok"

	bark_library = _load_module(&"BarkLibrary", BARK_LIBRARY_PATH)
	if bark_library != null:
		_call(bark_library, &"setup", [self])
		_call(bark_library, &"load_dir", [BARKS_DIR])

	voice = _load_module(&"VoiceManager", VOICE_MANAGER_PATH)
	if voice != null:
		_call(voice, &"setup", [self])
		if bark_library != null:
			_call(voice, &"set_library", [bark_library])

	music = _load_module(&"MusicDirector", MUSIC_DIRECTOR_PATH)
	if music != null:
		_call(music, &"setup", [self])
		# Settings (an earlier autoload) decide music on/off before any scene can request a state, so a
		# user with music disabled never hears a frame of menu music while _post_ready is still pending.
		_music_enabled = _read_music_enabled_setting()
		_call(music, &"set_enabled", [_music_enabled])
		if _trace:
			print("[AudioDirector] music enabled from settings in _ready: %s t=%d ms" % [_music_enabled, Time.get_ticks_msec() - _boot_ms])
		for sig: StringName in [&"state_changed", &"music_state_changed"]:
			if music.has_signal(sig):
				music.connect(sig, _on_music_signal)
				break

	router = _load_module(&"EventRouter", EVENT_ROUTER_PATH)
	if router != null:
		_call(router, &"setup", [self])

	overlay = _load_module(&"AudioDebugOverlay", DEBUG_OVERLAY_PATH)
	if overlay != null:
		_call(overlay, &"setup", [self])
		_call(overlay, &"set_overlay_visible", [_cmdline_has("--audio_debug")])

	_ready_done = true
	_post_ready.call_deferred()


func _post_ready() -> void:
	# Settings first; nothing has played yet.
	if bus_controller != null:
		_call(bus_controller, &"apply_from_settings", [])
	var on: bool = _read_music_enabled_setting()
	_music_enabled = on
	if _trace:
		print("[AudioDirector] settings applied: music_enabled=%s music_state=%s t=%d ms" % [on, get_music_state(), Time.get_ticks_msec() - _boot_ms])
	if music != null:
		_call(music, &"set_enabled", [on])
	await get_tree().process_frame
	if not is_inside_tree():
		return
	if not _music_requested and _music_enabled and _is_frontend_scene():
		_apply_music_state(&"menu", false)
	# Play path: non-blocking on EVERY driver (Dummy/headless/servers too): a first play of an uncached
	# patch plays a silent placeholder (or the built-in tick) and queues an urgent async bake; it never
	# bakes on the main thread. --audio_sync_bake is the only (explicit, test-only) way to force sync bakes.
	# Boot stream prewarm on the WorkerThreadPool (hot ids first) only with a real audio device (or
	# --audio_async_bake): under Dummy the CPU belongs to servers/tests until a match loads
	# (start_match_prewarm runs under Dummy too). Tests can call start_prewarm(true).
	var force_sync: bool = _cmdline_has("--audio_sync_bake")
	if registry != null:
		registry.set(&"nonblocking", not force_sync)
	var want_prewarm: bool = not _is_dummy_driver() or _cmdline_has("--audio_async_bake")
	if want_prewarm and not force_sync and registry != null:
		start_prewarm(false)
	_connect_prewarm_hooks()


func _process(_delta: float) -> void:
	var pt0: int = Time.get_ticks_usec()
	_tick(now_ms())
	_poll_cinematic()
	var pm0: int = Time.get_ticks_usec()
	if _match_prewarm_active:
		_pump_match_prewarm()
	var pm1: int = Time.get_ticks_usec()
	if _prewarm_active:
		_pump_prewarm()
	elif registry != null:
		registry.call(&"pump_bakes")   # urgent first-play / match-load bakes; returns at once when idle
	_part_max(&"match_prewarm", pm1 - pm0)
	_part_max(&"pump", Time.get_ticks_usec() - pm1)
	var pdt: int = Time.get_ticks_usec() - pt0
	if pdt > _proc_max_us:
		_proc_max_us = pdt
	if pdt > 2000:
		_proc_over_2ms += 1


func _exit_tree() -> void:
	if music != null and is_instance_valid(music) and music.has_method(&"shutdown"):
		music.call(&"shutdown")
	stop_voice_streams()
	if registry != null and registry.has_method(&"wait_all_bakes"):
		registry.call(&"wait_all_bakes", true)
	# Join the background Hail Purdue render (prewarmed by the Carillon boss theme) so no worker thread outlives quit.
	var hp: GDScript = load("res://audio/music/HailPurdueArrangement.gd")
	if hp != null and bool(hp.call(&"is_rendering")):
		hp.call(&"get_stream_blocking")


func _tick(now: int) -> void:
	var t0: int = Time.get_ticks_usec()
	if sfx != null:
		sfx.call(&"update", now)
	var t1: int = Time.get_ticks_usec()
	if voice != null and voice.has_method(&"update"):
		voice.call(&"update", now)
	var t2: int = Time.get_ticks_usec()
	if music != null and music.has_method(&"update"):
		music.call(&"update", now)
	elif _fallback_state == &"combat" and now - _last_combat_ms >= COMBAT_EXIT_MS:
		_fallback_state = _fallback_base_state
	var t3: int = Time.get_ticks_usec()
	_part_max(&"sfx", t1 - t0)
	_part_max(&"voice", t2 - t1)
	_part_max(&"music", t3 - t2)
	_poll_music_state()


# ------------------------------------------------------------------ clock / seed

func now_ms() -> int:
	if _debug_clock_ms >= 0:
		return _debug_clock_ms
	return Time.get_ticks_msec()


## ms >= 0 freezes the clock at that value; -1 restores the real clock.
func set_debug_clock_ms(ms: int) -> void:
	_debug_clock_ms = ms if ms >= 0 else -1


func is_debug_clock() -> bool:
	return _debug_clock_ms >= 0


## Advances the debug clock (starting it at the real time if it was off) and runs one tick.
func advance_debug_clock(delta_ms: int) -> int:
	if _debug_clock_ms < 0:
		_debug_clock_ms = Time.get_ticks_msec()
	_debug_clock_ms += maxi(delta_ms, 0)
	_tick(_debug_clock_ms)
	return _debug_clock_ms


## Runs one synchronous update at the current clock (tests).
func debug_tick() -> void:
	_tick(now_ms())


func set_seed(n: int) -> void:
	_seed = n
	if sfx != null:
		sfx.call(&"set_seed", n)
	var k: int = 1
	for m: Variant in [bark_library, voice, music, router]:
		if m != null and is_instance_valid(m) and (m as Object).has_method(&"set_seed"):
			(m as Object).call(&"set_seed", n * 7919 + k * 104729)
		k += 1


func get_seed() -> int:
	return _seed


# ------------------------------------------------------------------ SFX

## pos: Vector3 (3D), Node3D (3D, follows the node) or null (2D).
## opts: volume_db, pitch, priority, bus, max_distance, force_2d.
func play_sfx(id: StringName, pos: Variant = null, opts: Dictionary = {}) -> bool:
	_counters["sfx_requests"] += 1
	if id == HAIL_PURDUE_ID:
		return _play_hail_purdue_cue()
	if sfx == null or id == &"":
		return false
	return bool(sfx.call(&"play", id, pos, opts))


func play_ui(id: StringName) -> bool:
	_counters["ui_requests"] += 1
	return play_sfx(id, null, {"force_2d": true, "bus": &"UI"})


## event: fire|alt_fire|charge|reload|equip|empty|impact (aliases accepted, see SoundRegistry).
## opts (extension): local / is_local (bool), shooter (Node) -> the local player's own shots get
## priority >= 85 and bypass the SFX rate cap (SfxPlayer also infers "local" from the listener distance).
func play_weapon(weapon_id: StringName, event: StringName = &"fire", pos: Variant = null, opts: Dictionary = {}) -> bool:
	_counters["weapon_requests"] += 1
	if registry == null:
		return false
	var sid: StringName = registry.call(&"resolve_weapon", weapon_id, event)
	var o: Dictionary = opts.duplicate()
	o["weapon"] = true
	return play_sfx(sid, pos, o)


## Alias used by the resolver/ID-mapping layer.
func play_sfx_id(id: StringName, pos: Variant = null, opts: Dictionary = {}) -> bool:
	return play_sfx(id, pos, opts)


func stop_sfx(id: StringName) -> int:
	if sfx == null:
		return 0
	return int(sfx.call(&"stop_id", id))


func stop_all_sfx() -> void:
	if sfx != null:
		sfx.call(&"stop_all")


# ------------------------------------------------------------------ compat aliases (other teams' call sites)
## gameplay/match/objectives/*.gd probe play_3d / play_at / play_sfx_3d. anchor: Node3D (follows) or Vector3.
func play_3d(id: StringName, anchor: Variant = null, opts: Dictionary = {}) -> bool:
	return play_sfx(id, _anchor_pos(anchor), opts)


func play_at(id: StringName, pos: Variant = null, opts: Dictionary = {}) -> bool:
	return play_sfx(id, _anchor_pos(pos), opts)


func play_sfx_3d(id: StringName, pos: Variant = null, opts: Dictionary = {}) -> bool:
	return play_sfx(id, _anchor_pos(pos), opts)


func _anchor_pos(anchor: Variant) -> Variant:
	if anchor is Node3D:
		return anchor if is_instance_valid(anchor) else null
	if anchor is Vector3:
		return anchor
	return null


## gameplay/reststops/ClerkNPC.gd: true when the bark pool exists.
func has_pool(pool_id: StringName) -> bool:
	if bark_library != null and bark_library.has_method(&"has_pool"):
		return bool(bark_library.call(&"has_pool", pool_id))
	return false


## gameplay/mounts/audio_mount.gd: the shared AmbientBeds instance (null until a match world mounts it).
func get_ambient_beds() -> Node:
	var b: Node = get_node_or_null(^"AmbientBeds")
	return b if b != null and is_instance_valid(b) else null


## world/CutsceneDirector.gd: plays a pre-rendered voice stream on `bus` from `from_sec`.
## Returns the player (freed when it finishes). stop_voice_streams() stops them all.
func play_voice_stream(stream: AudioStream, bus: StringName = &"Voice", from_sec: float = 0.0) -> Node:
	if stream == null:
		return null
	if _voice_streams == null or not is_instance_valid(_voice_streams):
		_voice_streams = Node.new()
		_voice_streams.name = "VoiceStreams"
		add_child(_voice_streams)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus if AudioServer.get_bus_index(bus) >= 0 else &"Master"
	_voice_streams.add_child(p)
	p.finished.connect(p.queue_free)
	p.play(maxf(from_sec, 0.0))
	_counters["voice_streams"] = int(_counters.get("voice_streams", 0)) + 1
	return p


func stop_voice_streams() -> void:
	if _voice_streams == null or not is_instance_valid(_voice_streams):
		return
	for c: Node in _voice_streams.get_children():
		if c is AudioStreamPlayer:
			(c as AudioStreamPlayer).stop()
		c.queue_free()


# ------------------------------------------------------------------ async stream prewarm

## Queues every sound for a WorkerThreadPool bake, hot ids first (current loadout weapons, UI,
## enemy death/hit, footsteps, every weapon's fire, then the rest). force=true also runs under Dummy.
func start_prewarm(force: bool = false) -> bool:
	if registry == null or not registry.has_method(&"request_prewarm_ids"):
		return false
	if _is_dummy_driver() and not force:
		return false
	var hot: Array[StringName] = []
	var loadout: Array[StringName] = _current_loadout_weapons()
	for w: StringName in loadout:
		for ev: StringName in [&"fire", &"reload", &"equip"]:
			hot.append(StringName(str(registry.call(&"resolve_weapon", w, ev))))
	var all: Array[StringName] = registry.call(&"all_ids")
	for id: StringName in all:
		var s: String = String(id)
		if s.begins_with("ui_") or s.contains("footstep"):
			hot.append(id)
	for id2: StringName in PREWARM_HOT_IDS:
		hot.append(id2)
	for v: Variant in SoundRegistryScript.ENEMY_DEATH_MAP.values():
		hot.append(StringName(str(v)))
	for w2: StringName in SoundRegistryScript.GDD_WEAPON_IDS:
		hot.append(StringName(str(registry.call(&"resolve_weapon", w2, &"fire"))))
	_prewarm_hot.clear()
	for id3: StringName in hot:
		var pc: Array = registry.call(&"patch_for", id3)
		if not _prewarm_hot.has(pc[0]) and pc[0] != SoundRegistryScript.FALLBACK_PATCH:
			_prewarm_hot.append(pc[0])
	var n_hot: int = int(registry.call(&"request_prewarm_ids", hot, false))
	var n_rest: int = int(registry.call(&"request_prewarm_ids", all, false))
	_prewarm_active = true
	_prewarm_last_completed = -1
	_prewarm_report = {
		"started_ms": Time.get_ticks_msec(), "hot_patches": _prewarm_hot.size(), "queued_hot": n_hot,
		"queued_rest": n_rest, "hot_done_ms": -1, "all_done_ms": -1, "loadout": loadout,
	}
	_pump_prewarm()
	return true


func _pump_prewarm() -> void:
	var pending: int = int(registry.call(&"pump_bakes"))
	var completed: int = int((registry.get(&"bake_stats") as Dictionary).get("completed", 0))
	if completed == _prewarm_last_completed and pending > 0:
		return
	_prewarm_last_completed = completed
	var t: int = Time.get_ticks_msec() - int(_prewarm_report.get("started_ms", 0))
	if int(_prewarm_report.get("hot_done_ms", -1)) < 0:
		var all_hot: bool = true
		for p: StringName in _prewarm_hot:
			if not bool(registry.call(&"is_patch_baked", p)):
				all_hot = false
				break
		if all_hot:
			_prewarm_report["hot_done_ms"] = t
	if pending == 0:
		_prewarm_report["all_done_ms"] = t
		_prewarm_active = false


func is_prewarm_active() -> bool:
	return _prewarm_active


func get_prewarm_report() -> Dictionary:
	var r: Dictionary = _prewarm_report.duplicate(true)
	r["active"] = _prewarm_active
	if registry != null and registry.has_method(&"get_bake_report"):
		r["registry"] = registry.call(&"get_bake_report")
	return r


## Weapons in the local player's loadout, when some autoload exposes it (else []).
func _current_loadout_weapons() -> Array[StringName]:
	var out: Array[StringName] = []
	for path: String in ["/root/Match", "/root/GameState", "/root/Net", "/root/Loadout"]:
		var n: Node = get_node_or_null(NodePath(path))
		if n == null:
			continue
		for m: StringName in [&"get_local_loadout", &"get_loadout"]:
			if n.has_method(m):
				var v: Variant = n.call(m)
				if v is Dictionary:
					v = (v as Dictionary).values()
				if v is Array:
					for w: Variant in v:
						if (w is String or w is StringName) and str(w) != "":
							out.append(StringName(str(w)))
				if not out.is_empty():
					return out
	return out


func _connect_prewarm_hooks() -> void:
	if registry != null and "low_priority_threads" in registry:
		var low: bool = BAKE_LOW_PRIORITY_THREADS_DEFAULT
		if _cmdline_has("--audio_bake_backend=lowthread"):
			low = true
		elif _cmdline_has("--audio_bake_backend=pool"):
			low = false
		registry.set(&"low_priority_threads", low)
	if not music_state_changed.is_connected(_on_music_state_prewarm):
		music_state_changed.connect(_on_music_state_prewarm)
	var tree: SceneTree = get_tree()
	if tree != null and tree.has_signal(&"scene_changed") and not tree.is_connected(&"scene_changed", _on_scene_changed_prewarm):
		tree.connect(&"scene_changed", _on_scene_changed_prewarm)
	var bus: Node = get_node_or_null(^"/root/EventBus")
	if bus == null:
		return
	if bus.has_signal(&"weapon_changed") and not bus.is_connected(&"weapon_changed", _on_weapon_changed_prewarm):
		bus.connect(&"weapon_changed", _on_weapon_changed_prewarm)
	if bus.has_signal(&"match_state_changed") and not bus.is_connected(&"match_state_changed", _on_match_state_prewarm):
		bus.connect(&"match_state_changed", _on_match_state_prewarm)
	for sig: StringName in [&"local_player_ready", &"player_spawned"]:
		if bus.has_signal(sig) and not bus.is_connected(sig, _on_player_ready_prewarm):
			bus.connect(sig, _on_player_ready_prewarm)
	for sig2: StringName in [&"cinematic_started", &"cutscene_started"]:
		if bus.has_signal(sig2) and not bus.is_connected(sig2, _on_bus_cine_started):
			bus.connect(sig2, _on_bus_cine_started)
	for sig3: StringName in [&"cinematic_finished", &"cutscene_finished", &"cinematic_ended", &"cutscene_ended"]:
		if bus.has_signal(sig3) and not bus.is_connected(sig3, _on_bus_cine_finished):
			bus.connect(sig3, _on_bus_cine_finished)


func _on_match_state_prewarm(state: Variant = null) -> void:
	var s := StringName(str(state))
	_cine_intro = s == &"intro"
	_poll_cinematic(true)
	if MATCH_LOAD_STATES.has(s):
		start_match_prewarm("match_state:" + String(s))
	if MATCH_COMBAT_STATES.has(s):
		ensure_critical_urgent("match_state:" + String(s))


func _on_player_ready_prewarm(_a: Variant = null, _b: Variant = null) -> void:
	start_match_prewarm("player_ready")


func _on_scene_changed_prewarm() -> void:
	var tree: SceneTree = get_tree()
	if tree == null or tree.current_scene == null or _is_frontend_scene():
		return
	if tree.current_scene.scene_file_path.is_empty():
		return
	start_match_prewarm("scene:" + tree.current_scene.scene_file_path.get_file())


func _on_music_state_prewarm(state: StringName) -> void:
	if state == &"combat" or state == &"boss":
		ensure_critical_urgent("music:" + String(state))


## Combat-critical sound ids, most urgent first: UI, the local loadout (all events), all 16 GDD weapons
## (all events), the hot list, enemy deaths, then every other registered id except world/vehicle/cine.
func get_critical_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	if registry == null:
		return out
	var seen: Dictionary = {}
	var all: Array[StringName] = registry.call(&"all_ids")
	var ordered: Array = []
	for id: StringName in all:
		if String(id).begins_with("ui_"):
			ordered.append(id)
	for w: StringName in _current_loadout_weapons():
		for ev: StringName in SoundRegistryScript.WEAPON_EVENTS:
			ordered.append(registry.call(&"resolve_weapon", w, ev))
	for w2: StringName in SoundRegistryScript.GDD_WEAPON_IDS:
		for ev2: StringName in SoundRegistryScript.WEAPON_EVENTS:
			ordered.append(registry.call(&"resolve_weapon", w2, ev2))
	ordered.append_array(PREWARM_HOT_IDS)
	ordered.append_array(SoundRegistryScript.ENEMY_DEATH_MAP.values())
	for id2: StringName in all:
		if _is_critical_id_name(String(id2)):
			ordered.append(id2)
	# Lowest priority: vehicle/traffic one-shots (first vehicle explosion must not be silent or hitch).
	ordered.append_array(VEHICLE_CRITICAL_IDS)
	for id3: StringName in all:
		for vp: String in VEHICLE_CRITICAL_PREFIXES:
			if String(id3).begins_with(vp):
				ordered.append(id3)
				break
	for v: Variant in ordered:
		var sid := StringName(str(v))
		if sid == &"" or seen.has(sid) or not bool(registry.call(&"has_id", sid)):
			continue
		seen[sid] = true
		out.append(sid)
	return out


func _is_critical_id_name(s: String) -> bool:
	for p: String in CRITICAL_EXCLUDE_PREFIXES:
		if s.begins_with(p):
			return false
	for t: String in CRITICAL_EXCLUDE_TOKENS:
		if s.contains(t):
			return false
	return not SoundRegistryScript.MUSIC_CUE_IDS.has(StringName(s))


## Match load: queue every combat-critical patch at the front of the async bake queue (WorkerThreadPool,
## up to MATCH_PREWARM_INFLIGHT_MAX at once) and turn on the non-blocking play path. Runs under Dummy too
## (not on a dedicated server). Never waits: match load continues and the bakes overlap the intro.
## Once per session unless force (the patch cache outlives matches).
func start_match_prewarm(reason: String = "", force: bool = false) -> bool:
	if registry == null or not registry.has_method(&"request_prewarm_front"):
		return false
	if not force and (not _match_prewarm.is_empty() or _is_dedicated_server()):
		return false
	var t0: int = Time.get_ticks_usec()
	if not _cmdline_has("--audio_sync_bake"):
		registry.set(&"nonblocking", true)
	_critical_ids = get_critical_ids()
	_critical_patches.clear()
	for id: StringName in _critical_ids:
		var pc: Array = registry.call(&"patch_for", id)
		var p: StringName = pc[0]
		if p != SoundRegistryScript.FALLBACK_PATCH and not _critical_patches.has(p):
			_critical_patches.append(p)
	var already: int = 0
	for p2: StringName in _critical_patches:
		if bool(registry.call(&"is_patch_baked", p2)):
			already += 1
	var front: int = int(registry.call(&"request_prewarm_front", _critical_ids))
	var inflight: int = clampi(OS.get_processor_count() / 4, SoundRegistryScript.MAX_INFLIGHT_BAKES, MATCH_PREWARM_INFLIGHT_MAX)
	for a: String in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--audio_bake_threads="):
			inflight = clampi(int(a.get_slice("=", 1)), 1, 8)
	_bake_full_inflight = inflight
	_poll_cinematic(true)
	_apply_bake_cap()
	_match_prewarm = {
		"reason": reason, "started_ms": Time.get_ticks_msec(), "critical_ids": _critical_ids.size(),
		"critical_patches": _critical_patches.size(), "already_baked": already, "queued_front": front,
		"inflight": inflight, "done_ms": -1, "frames": 0, "frame_max_us": 0, "frames_over_16ms": 0,
		"frames_over_33ms": 0, "combat_requeues": 0, "unbaked_at_combat": -1, "start_cost_us": 0,
	}
	_match_prewarm_active = true
	_mp_last_completed = -1
	_mp_last_frame_us = 0
	registry.call(&"pump_bakes")
	_match_prewarm["start_cost_us"] = Time.get_ticks_usec() - t0
	if _trace:
		print("[AudioDirector] match prewarm start (%s): %d critical patches, %d already baked, %d queued, inflight %d, cost %d us t=%d ms"
			% [reason, _critical_patches.size(), already, front, inflight, int(_match_prewarm["start_cost_us"]), Time.get_ticks_msec() - _boot_ms])
	return true


## Combat started: any critical patch that is still unbaked jumps to the front of the queue.
## Starts the match prewarm first if nothing triggered it. Returns the number re-queued.
func ensure_critical_urgent(reason: String = "") -> int:
	if registry == null or not registry.has_method(&"request_prewarm_front"):
		return 0
	if _match_prewarm.is_empty():
		start_match_prewarm(reason)
		if _match_prewarm.is_empty():
			return 0
	var missing: Array = []
	for id: StringName in _critical_ids:
		if not bool(registry.call(&"is_id_baked", id)):
			missing.append(id)
	if int(_match_prewarm.get("unbaked_at_combat", -1)) < 0:
		_match_prewarm["unbaked_at_combat"] = _count_unbaked_critical()
		_match_prewarm["first_combat_reason"] = reason
		_match_prewarm["first_combat_ms"] = Time.get_ticks_msec() - int(_match_prewarm.get("started_ms", 0))
	if missing.is_empty():
		return 0
	var n: int = int(registry.call(&"request_prewarm_front", missing))
	_match_prewarm["combat_requeues"] = int(_match_prewarm.get("combat_requeues", 0)) + 1
	if not _match_prewarm_active:
		_match_prewarm_active = true
	registry.call(&"pump_bakes")
	if _trace:
		print("[AudioDirector] combat start (%s): %d critical ids unbaked, %d patches moved to the queue front" % [reason, missing.size(), n])
	return n


func _count_unbaked_critical() -> int:
	var n: int = 0
	for p: StringName in _critical_patches:
		if not bool(registry.call(&"is_patch_baked", p)):
			n += 1
	return n


func _pump_match_prewarm() -> void:
	var now_us: int = Time.get_ticks_usec()
	if _mp_last_frame_us > 0:
		var fd: int = now_us - _mp_last_frame_us
		_match_prewarm["frames"] = int(_match_prewarm["frames"]) + 1
		if fd > int(_match_prewarm["frame_max_us"]):
			_match_prewarm["frame_max_us"] = fd
		if fd > 16667:
			_match_prewarm["frames_over_16ms"] = int(_match_prewarm["frames_over_16ms"]) + 1
		if fd > 33334:
			_match_prewarm["frames_over_33ms"] = int(_match_prewarm["frames_over_33ms"]) + 1
	_mp_last_frame_us = now_us
	var completed: int = int((registry.get(&"bake_stats") as Dictionary).get("completed", 0))
	if completed == _mp_last_completed:
		return
	_mp_last_completed = completed
	if _count_unbaked_critical() > 0:
		return
	_match_prewarm_active = false
	if int(_match_prewarm.get("done_ms", -1)) < 0:
		_match_prewarm["done_ms"] = Time.get_ticks_msec() - int(_match_prewarm.get("started_ms", 0))
	registry.set(&"max_inflight", SoundRegistryScript.MAX_INFLIGHT_BAKES)
	_bake_full_inflight = SoundRegistryScript.MAX_INFLIGHT_BAKES
	_apply_bake_cap()
	if _trace:
		print("[AudioDirector] match prewarm done: %d critical patches in %d ms, worst frame %.1f ms" % [_critical_patches.size(), int(_match_prewarm["done_ms"]), float(_match_prewarm["frame_max_us"]) / 1000.0])


# ------------------------------------------------------------------ cutscene back-off
## While a cutscene or the match intro plays, bakes are capped to min(2, max(1, cores - 4)) concurrent
## tasks; the full count returns in lobby/menus and once the intro ends. Sources (whichever exist):
## CutsceneDirector's "cinematic_playing" group / is_playing(), EventBus cinematic/cutscene signals,
## and EventBus.match_state_changed == intro.
func cine_bake_cap() -> int:
	return mini(CINE_INFLIGHT_MAX, maxi(1, OS.get_processor_count() - CINE_RESERVED_CORES))


func is_cinematic_backoff() -> bool:
	return _cine_active


func _apply_bake_cap() -> void:
	if registry == null:
		return
	var n: int = _bake_full_inflight
	if _cine_active:
		n = mini(n, cine_bake_cap())
	registry.set(&"max_inflight", maxi(1, n))


func _poll_cinematic(force: bool = false) -> void:
	_cine_poll_frame += 1
	if not force and _cine_poll_frame % 4 != 0:
		return
	var on: bool = _cine_intro or _cine_bus
	if not on:
		var tree: SceneTree = get_tree()
		if tree != null and tree.has_group(&"cinematic_playing"):
			for n: Node in tree.get_nodes_in_group(&"cinematic_playing"):
				if not n.has_method(&"is_playing") or bool(n.call(&"is_playing")):
					on = true
					break
	if on == _cine_active:
		return
	_cine_active = on
	if on:
		_cine_started_ms = Time.get_ticks_msec()
	elif _cine_started_ms > 0:
		_cine_total_ms += Time.get_ticks_msec() - _cine_started_ms
		_cine_started_ms = 0
	_apply_bake_cap()
	if _trace:
		print("[AudioDirector] cinematic back-off %s: bake inflight %d" % ["ON" if on else "off", int(registry.get(&"max_inflight")) if registry != null else -1])


func _on_bus_cine_started(_a: Variant = null, _b: Variant = null) -> void:
	_cine_bus = true
	_poll_cinematic(true)


func _on_bus_cine_finished(_a: Variant = null, _b: Variant = null) -> void:
	_cine_bus = false
	_poll_cinematic(true)


func get_match_prewarm_report() -> Dictionary:
	var r: Dictionary = _match_prewarm.duplicate(true)
	r["active"] = _match_prewarm_active
	r["cine_backoff"] = _cine_active
	r["director_process_max_us"] = _proc_max_us
	r["director_process_over_2ms"] = _proc_over_2ms
	r["director_process_parts_max_us"] = _proc_parts.duplicate()
	r["cine_cap"] = cine_bake_cap()
	r["cine_total_ms"] = _cine_total_ms + (Time.get_ticks_msec() - _cine_started_ms if _cine_active and _cine_started_ms > 0 else 0)
	r["max_inflight_now"] = int(registry.get(&"max_inflight")) if registry != null else -1
	r["low_priority_threads"] = bool(registry.get(&"low_priority_threads")) if registry != null else false
	if not _match_prewarm.is_empty() and registry != null:
		r["unbaked_now"] = _count_unbaked_critical()
	return r


func get_critical_patches() -> Array[StringName]:
	return _critical_patches.duplicate()


func _is_dedicated_server() -> bool:
	return OS.has_feature("dedicated_server") or _cmdline_has("--dedicated") or _cmdline_has("--dedicated_server")


## A newly equipped weapon jumps the bake queue (only while async baking is on).
func _on_weapon_changed_prewarm(_peer: Variant = null, _slot: Variant = null, weapon_id: Variant = null) -> void:
	if registry == null or not bool(registry.get(&"nonblocking")) or weapon_id == null:
		return
	var ids: Array = []
	for ev: StringName in [&"fire", &"reload", &"equip"]:
		ids.append(registry.call(&"resolve_weapon", StringName(str(weapon_id)), ev))
	registry.call(&"request_prewarm_ids", ids, true)
	_prewarm_active = true


# ------------------------------------------------------------------ voice

## opts (extension): speaker, voice, pos, max_distance, channel, emit_event (forwarded to VoiceManager).
func play_voice(line_id: StringName, category: StringName, priority: int, ttl: float = 4.0, text: String = "", opts: Dictionary = {}) -> bool:
	_counters["voice_requests"] += 1
	var ok: bool = false
	if voice != null and voice.has_method(&"play_voice"):
		ok = bool(voice.call(&"play_voice", line_id, category, priority, ttl, text, opts))
	elif not text.is_empty():
		# No VoiceManager: subtitle-only fallback, rate limited so it never floods the HUD.
		var now: int = now_ms()
		if priority >= 80 or now - _last_subtitle_fallback_ms >= SUBTITLE_FALLBACK_GAP_MS:
			_last_subtitle_fallback_ms = now
			var dur: float = clampf(0.9 + float(text.length()) / 15.0, 1.2, 7.0)
			var spk: StringName = StringName(str(opts.get("speaker", category)))
			_counters["subtitle_fallbacks"] += 1
			subtitle.emit(spk, text, dur, category)
			voice_started.emit(line_id, category, text, dur)
			ok = true
	if ok:
		_counters["voice_accepted"] += 1
	return ok


## Returns the spoken text, or "" if suppressed.
func bark(pool_id: StringName, speaker: StringName, pos: Variant = null, tags: Dictionary = {}) -> String:
	_counters["barks_requested"] += 1
	var text: String = ""
	if voice != null and voice.has_method(&"bark"):
		text = str(voice.call(&"bark", pool_id, speaker, pos, tags))
	elif bark_library != null and bark_library.has_method(&"pick"):
		var res: Dictionary = bark_library.call(&"pick", pool_id, speaker, tags)
		if not res.is_empty() and play_voice(StringName(str(res.get("line_id", ""))), StringName(str(res.get("category", "idle"))),
				int(res.get("priority", 20)), 2.5, str(res.get("text", "")), {"speaker": speaker, "pos": pos}):
			text = str(res.get("text", ""))
	if not text.is_empty():
		_counters["barks_spoken"] += 1
	return text


## Announcer pool via bark library + PA voice + EventBus.announcer_line (VoiceManager emits it).
## EventRouter is the single announcer owner: calls that did not come from the router
## (opts.from_router) are coalesced with the router's event keys and dropped when the same event
## was already voiced inside its window (review P1-1).
func announce(pool_id: StringName, tags: Dictionary = {}, opts: Dictionary = {}) -> String:
	_counters["announces_requested"] += 1
	if not bool(opts.get("from_router", false)) and router != null and is_instance_valid(router) \
			and router.has_method(&"filter_external_announce"):
		if not bool(router.call(&"filter_external_announce", pool_id)):
			_counters["announces_deduped"] = int(_counters.get("announces_deduped", 0)) + 1
			return ""
	var text: String = ""
	if voice != null and voice.has_method(&"announce"):
		text = str(voice.call(&"announce", pool_id, tags, 8.0, opts))
	elif bark_library != null and bark_library.has_method(&"pick"):
		var res: Dictionary = bark_library.call(&"pick", pool_id, &"announcer", tags)
		if not res.is_empty():
			var lid: StringName = StringName(str(res.get("line_id", "")))
			text = str(res.get("text", ""))
			if play_voice(lid, &"announcer", maxi(80, int(res.get("priority", 80))), 8.0, text, {"speaker": &"announcer"}):
				var bus: Node = get_node_or_null(^"/root/EventBus")
				if bus != null and bus.has_signal(&"announcer_line"):
					_own_fallback_lines[lid] = now_ms() + 5000
					bus.emit_signal(&"announcer_line", lid, text)
			else:
				text = ""
	if not text.is_empty():
		_counters["announces_spoken"] += 1
	return text


var _own_fallback_lines: Dictionary = {}


## True when line_id was emitted on EventBus.announcer_line by us (so the router must not re-voice it).
func is_own_announcer_line(line_id: StringName) -> bool:
	if voice != null and voice.has_method(&"is_own_emission"):
		if bool(voice.call(&"is_own_emission", line_id)):
			return true
	if _own_fallback_lines.has(line_id):
		return now_ms() <= int(_own_fallback_lines[line_id])
	return false


func get_voice_manager() -> Node:
	return voice


func set_voice_chatter(mode: String) -> void:
	if voice != null and voice.has_method(&"set_chatter"):
		voice.call(&"set_chatter", StringName(mode))


# ------------------------------------------------------------------ music

## Gameplay-facing aliases (resolver request): mapped onto MUSIC_STATES. victory/defeat also fire
## their stinger (skipped if the router already played it in the last STINGER_ALIAS_DEDUP_MS).
const MUSIC_STATE_ALIASES := {&"calm": &"explore", &"breather": &"explore", &"extract": &"combat", &"victory": &"menu", &"defeat": &"menu"}
const STINGER_ALIAS_DEDUP_MS := 3000
var _stinger_last_ms: Dictionary = {}   # stinger id -> now_ms() of the last play
var _boss_theme_req: StringName = &""


func set_music_state(state: StringName, force: bool = false) -> void:
	_counters["music_state_requests"] += 1
	if MUSIC_STATE_ALIASES.has(state):
		if state == &"victory" or state == &"defeat":
			var last: int = int(_stinger_last_ms.get(state, -1000000))
			if now_ms() - last >= STINGER_ALIAS_DEDUP_MS or now_ms() < last:
				play_stinger(state)
		state = MUSIC_STATE_ALIASES.get(state, state)
	if not MUSIC_STATES.has(state):
		push_warning("AudioDirector: unknown music state '%s'" % state)
		return
	_music_requested = true
	_apply_music_state(state, force)


func _apply_music_state(state: StringName, force: bool) -> void:
	if music != null and music.has_method(&"set_state"):
		music.call(&"set_state", state, force)
	else:
		_fallback_base_state = state
		_fallback_state = state
		if state == &"explore" and now_ms() - _last_combat_ms < COMBAT_EXIT_MS and _last_combat_ms > 0:
			_fallback_state = &"combat"
	_poll_music_state()


func get_music_state() -> StringName:
	if music != null and music.has_method(&"get_state"):
		return StringName(str(music.call(&"get_state")))
	return _fallback_state


func set_music_intensity(x: float) -> void:
	_music_intensity = clampf(x, 0.0, 1.0)
	if music != null and music.has_method(&"set_intensity"):
		music.call(&"set_intensity", _music_intensity)


## Also persists through Settings (audio.music_enabled) when present.
func set_music_enabled(on: bool) -> void:
	if on == _music_enabled and is_music_enabled() == on:
		return
	_music_enabled = on
	if music != null and music.has_method(&"set_enabled"):
		music.call(&"set_enabled", on)
	if _setting_music_enabled:
		return
	var settings: Node = get_node_or_null(^"/root/Settings")
	if settings != null and settings.has_method(&"get_value") and settings.has_method(&"set_value"):
		var cur: Variant = settings.call(&"get_value", "audio", "music_enabled", true)
		if cur == null or bool(cur) != on:
			_setting_music_enabled = true
			settings.call(&"set_value", "audio", "music_enabled", on)
			_setting_music_enabled = false


func is_music_enabled() -> bool:
	if music != null and music.has_method(&"is_enabled"):
		return bool(music.call(&"is_enabled"))
	return _music_enabled


func play_stinger(id: StringName) -> void:
	if id == HAIL_PURDUE_ID:
		_play_hail_purdue_cue()
		return
	if not STINGERS.has(id):
		push_warning("AudioDirector: unknown stinger '%s'" % id)
	_counters["stingers"] += 1
	_stingers_played[id] = int(_stingers_played.get(id, 0)) + 1
	_stinger_last_ms[id] = now_ms()
	if music != null and music.has_method(&"play_stinger"):
		music.call(&"play_stinger", id)


## Boss score variant (MusicDirector: any id containing "carillon" -> corrupted-carillon theme).
## EventRouter calls this with the boss id BEFORE switching to boss music, and with &"" on death.
func set_boss_theme(theme: StringName) -> void:
	_boss_theme_req = theme
	_counters["boss_theme_requests"] = int(_counters.get("boss_theme_requests", 0)) + 1
	if music != null and music.has_method(&"set_boss_theme"):
		music.call(&"set_boss_theme", theme)


func get_boss_theme_request() -> StringName:
	return _boss_theme_req


## The Carillon-finale "Hail Purdue" cue (HailPurdueArrangement.gd) on the Music bus. Respects music_enabled:
## when music is off the cue is skipped silently and this returns false.
func _play_hail_purdue_cue() -> bool:
	if not is_music_enabled() or music == null or not music.has_method(&"play_stinger"):
		return false
	_counters["stingers"] += 1
	_stingers_played[HAIL_PURDUE_ID] = int(_stingers_played.get(HAIL_PURDUE_ID, 0)) + 1
	_stinger_last_ms[HAIL_PURDUE_ID] = now_ms()
	return bool(music.call(&"play_stinger", HAIL_PURDUE_ID))


func notify_combat_activity(strength: float = 1.0) -> void:
	_counters["combat_activity"] += 1
	_last_combat_ms = now_ms()
	if music != null and music.has_method(&"notify_combat_activity"):
		music.call(&"notify_combat_activity", strength)
	elif _fallback_state == &"explore" and _music_enabled:
		_fallback_state = &"combat"
		_poll_music_state()


func _on_music_signal(_a: Variant = null, _b: Variant = null) -> void:
	_poll_music_state()


func _poll_music_state() -> void:
	var s: StringName = get_music_state()
	if s != _music_state:
		_music_state = s
		_counters["music_state_changes"] += 1
		music_state_changed.emit(s)
		if _trace:
			var cs: Node = get_tree().current_scene if is_inside_tree() else null
			print("[AudioDirector] music_state -> %s t=%d ms scene=%s" % [s, Time.get_ticks_msec() - _boot_ms, cs.scene_file_path if cs != null else "<none>"])


# ------------------------------------------------------------------ debug / stats

func get_debug_snapshot() -> Dictionary:
	var now: int = now_ms()
	var voices: Dictionary = {"current": {}, "queue": []}
	if voice != null:
		if voice.has_method(&"current"):
			voices["current"] = voice.call(&"current")
		if voice.has_method(&"queue_snapshot"):
			voices["queue"] = voice.call(&"queue_snapshot")
	var music_info: Dictionary = {
		"state": get_music_state(), "section": &"", "bar": -1, "enabled": is_music_enabled(),
		"intensity": _music_intensity, "module": music != null,
	}
	if music != null and music.has_method(&"debug_info"):
		var di: Variant = music.call(&"debug_info")
		if di is Dictionary:
			for k: Variant in (di as Dictionary).keys():
				music_info[k] = di[k]
	var recent: Array = []
	if sfx != null:
		for r: Dictionary in (sfx.call(&"recent") as Array):
			var e: Dictionary = r.duplicate()
			e["age_ms"] = now - int(r.get("ms", now))
			recent.append(e)
	return {
		"now_ms": now,
		"debug_clock": is_debug_clock(),
		"seed": _seed,
		"active_sfx": sfx.call(&"active_snapshot") if sfx != null else [],
		"active_counts": sfx.call(&"active_counts") if sfx != null else {},
		"voices": voices,
		"music": music_info,
		"recent": recent,
		"plays_per_minute": plays_per_minute(),
		"counters": _counters.duplicate(),
		"sfx_totals": (sfx.call(&"stats") as Dictionary).get("totals", {}) if sfx != null else {},
		"modules": _module_status.duplicate(),
		"last_combat_ms": _last_combat_ms,
	}


func get_stats() -> Dictionary:
	var sfx_stats: Dictionary = sfx.call(&"stats") if sfx != null else {}
	var out: Dictionary = {
		"per_id": sfx_stats.get("per_id", {}),
		"per_category": sfx_stats.get("per_category", {}),
		"plays_per_minute": plays_per_minute(),
		"counters": _counters.duplicate(),
		"stingers": _stingers_played.duplicate(),
		"sfx": sfx_stats,
		"modules": _module_status.duplicate(),
	}
	for pair: Array in [["voice", voice], ["barks", bark_library], ["music", music], ["router", router]]:
		var m: Variant = pair[1]
		if m != null and is_instance_valid(m) and (m as Object).has_method(&"stats"):
			out[pair[0]] = (m as Object).call(&"stats")
		else:
			out[pair[0]] = {}
	if music != null and music.has_method(&"debug_info"):
		out["music_info"] = music.call(&"debug_info")
	return out


func plays_per_minute() -> int:
	if sfx == null:
		return 0
	return int(sfx.call(&"plays_last_minute"))


func reset_stats() -> void:
	for k: Variant in _counters.keys():
		_counters[k] = 0
	_stingers_played.clear()
	if sfx != null:
		sfx.call(&"reset_stats")


func set_debug_overlay_visible(on: bool) -> void:
	if overlay != null:
		_call(overlay, &"set_overlay_visible", [on])


func toggle_debug_overlay() -> void:
	if overlay != null:
		_call(overlay, &"toggle", [])


func get_registry() -> RefCounted:
	return registry


func get_sfx_player() -> Node:
	return sfx


func get_module(module_name: StringName) -> Object:
	match module_name:
		&"BusController": return bus_controller
		&"SoundRegistry": return registry
		&"SfxPlayer": return sfx
		&"BarkLibrary": return bark_library
		&"VoiceManager": return voice
		&"MusicDirector": return music
		&"EventRouter": return router
		&"AudioDebugOverlay": return overlay
	return null


func get_module_status() -> Dictionary:
	return _module_status.duplicate()


# ------------------------------------------------------------------ internals

func _on_sfx_played(id: StringName, variant: int, bus: StringName) -> void:
	_counters["sfx_played"] += 1
	sound_played.emit(id, variant, bus)


func _load_module(module_name: StringName, path: String) -> Node:
	if not ResourceLoader.exists(path):
		_module_status[module_name] = "missing"
		return null
	var scr: Variant = load(path)
	if not (scr is Script) or not (scr as Script).can_instantiate():
		_module_status[module_name] = "failed"
		push_warning("AudioDirector: module %s at %s failed to load" % [module_name, path])
		return null
	var inst: Variant = (scr as Script).new()
	if not (inst is Node):
		_module_status[module_name] = "failed"
		if inst is Object and not (inst is RefCounted):
			(inst as Object).free()
		push_warning("AudioDirector: module %s is not a Node" % module_name)
		return null
	var n: Node = inst
	n.name = String(module_name)
	add_child(n)
	_module_status[module_name] = "ok"
	return n


func _call(obj: Object, method: StringName, args: Array) -> Variant:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method):
		return null
	return obj.callv(method, args)


func _read_music_enabled_setting() -> bool:
	if bus_controller != null and bus_controller.has_method(&"get_setting"):
		var v: Variant = bus_controller.call(&"get_setting", &"music_enabled", true)
		return v == null or bool(v)
	var settings: Node = get_node_or_null(^"/root/Settings")
	if settings != null and settings.has_method(&"get_value"):
		var v2: Variant = settings.call(&"get_value", "audio", "music_enabled", true)
		return v2 == null or bool(v2)
	return true


func _is_frontend_scene() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	var scene: Node = tree.current_scene
	if scene == null:
		return false
	var path: String = scene.scene_file_path.to_lower()
	if path.is_empty():
		path = String(scene.name).to_lower()
	for hint: String in FRONTEND_SCENE_HINTS:
		if path.contains(hint):
			return true
	return false


func _is_dummy_driver() -> bool:
	return AudioServer.get_driver_name().to_lower().contains("dummy") or DisplayServer.get_name() == "headless"


func _cmdline_has(arg: String) -> bool:
	return OS.get_cmdline_args().has(arg) or OS.get_cmdline_user_args().has(arg)
