extends Node3D
## TrafficAudio (audio team) — positional sound for Life's ambient traffic and crowd. Local presentation only.
##
## Life's TrafficManager moves cars, buses, carts and delivery bots without any engine audio; its only
## sound is the panic horn/screech. This node fills the gap without touching Life's code:
##   * polls TrafficManager.get_traffic_snapshot() at 8 Hz and gives the nearest MAX_VOICES moving vehicles
##     a looping AudioStreamPlayer3D (bus Vehicles). Engine loops are seamless AudioStreamWAV (LOOP_FORWARD),
##     baked once in the background: petrol (sedan/hatchback/suv/pickup), diesel (bus), electric (cart),
##     servo (delivery_bot), scooter (crowd agents riding scooters). 3 seeded variants each, picked per
##     vehicle id; pitch and volume follow speed.
##   * edge-triggers one-shots from snapshot state changes via AudioDirector.play_sfx: bus_stop enter ->
##     bus_kneel_hiss + bus_door_open, leave -> bus_door_close, hard braking -> vehicle_brake_screech (rare),
##     hazards on -> vehicle_hazard_tick, rare far horn.
##   * plays a looping civilian murmur bed (bus Ambient, 3 variants) whose level follows the number of
##     pedestrians near the listener (PedestrianCrowdManager), brighter/louder while the crowd panics, plus
##     short positional panic grunts (5 variants).
## Mounted by gameplay/mounts/audio_mount.gd as a child of the match world. Respects is_cinematic_paused().
## Life can also hand sources over explicitly: set_sources(traffic_manager, crowd_manager).

const MAX_VOICES := 8
const MAX_SCOOTER_VOICES := 2
const HEAR_RADIUS := 48.0
const POLL_SEC := 0.125
const RESCAN_SEC := 2.0
const RATE := 16000
const LOOP_SEC := 1.5
const XFADE_SEC := 0.25
const MURMUR_SEC := 3.0
const MURMUR_RATE := 11025
const VARIANTS := 3
const GRUNT_VARIANTS := 5
const CROWD_RADIUS := 22.0
const CROWD_FULL := 14.0
const GRUNT_RADIUS := 18.0
const SILENT_DB := -60.0

const VEHICLE_BUS := &"Vehicles"
const AMBIENT_BUS := &"Ambient"
const GRUNT_BUS := &"SFX_World"

## Engine voice profiles. f0 = firing / motor fundamental (Hz), harm = harmonic amplitudes,
## am = lumpiness depth at am_ratio*f0, noise/noise_lp = road + intake rumble, clatter = diesel tick,
## whine/whine_f = motor whine, base_db = level at reference speed, pitch = [idle, top], ref_speed m/s.
const ENGINE_PROFILES: Dictionary = {
	&"petrol": {"f0": 42.0, "harm": [1.0, 0.55, 0.35, 0.22, 0.12, 0.06], "am": 0.25, "am_ratio": 0.5,
		"noise": 0.35, "noise_lp": 0.08, "clatter": 0.0, "whine": 0.0, "whine_f": 0.0,
		"base_db": -9.0, "pitch": Vector2(0.85, 1.7), "ref_speed": 14.0},
	&"diesel": {"f0": 30.0, "harm": [1.0, 0.3, 0.6, 0.2, 0.35, 0.1], "am": 0.35, "am_ratio": 0.5,
		"noise": 0.3, "noise_lp": 0.06, "clatter": 0.5, "whine": 0.0, "whine_f": 0.0,
		"base_db": -5.0, "pitch": Vector2(0.9, 1.35), "ref_speed": 11.0},
	&"electric": {"f0": 60.0, "harm": [0.25, 0.1], "am": 0.05, "am_ratio": 1.0,
		"noise": 0.25, "noise_lp": 0.2, "clatter": 0.0, "whine": 0.6, "whine_f": 520.0,
		"base_db": -14.0, "pitch": Vector2(0.7, 1.5), "ref_speed": 7.0},
	&"servo": {"f0": 90.0, "harm": [0.4, 0.0, 0.2], "am": 0.15, "am_ratio": 0.25,
		"noise": 0.1, "noise_lp": 0.3, "clatter": 0.0, "whine": 0.45, "whine_f": 1100.0,
		"base_db": -16.0, "pitch": Vector2(0.8, 1.3), "ref_speed": 3.0},
	&"scooter": {"f0": 50.0, "harm": [0.15], "am": 0.05, "am_ratio": 1.0,
		"noise": 0.2, "noise_lp": 0.25, "clatter": 0.0, "whine": 0.7, "whine_f": 760.0,
		"base_db": -13.0, "pitch": Vector2(0.75, 1.6), "ref_speed": 6.0},
}
const KIND_PROFILE: Dictionary = {
	&"sedan": &"petrol", &"hatchback": &"petrol", &"suv": &"petrol", &"pickup": &"petrol",
	&"bus": &"diesel", &"cart": &"electric", &"delivery_bot": &"servo", &"scooter": &"scooter",
}
const CROWD_MOUNT_SCOOTER := 2

## One-shot ids (all registered in SoundRegistry).
const SFX_DOOR_OPEN := &"bus_door_open"
const SFX_DOOR_CLOSE := &"bus_door_close"
const SFX_KNEEL := &"bus_kneel_hiss"
const SFX_BRAKE := &"vehicle_brake_screech"
const SFX_HAZARD := &"vehicle_hazard_tick"
const SFX_HORN_FAR := &"traffic_horn_far"

## Shared bake: {"engine": {profile: [AudioStreamWAV x VARIANTS]}, "murmur": [..], "grunt": [..]}.
## Released when the last instance leaves the tree so the streams are not reported as leaked.
static var _bank: Dictionary = {}
static var _instances_in_tree: int = 0

var _director: Node = null
var _traffic: Object = null
var _crowd: Object = null
var _explicit_sources: bool = false
var _listener_override: Variant = null
var _rng := RandomNumberGenerator.new()
var _poll_accum: float = 0.0
var _rescan_accum: float = RESCAN_SEC
var _rescans: int = 0
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_owner: Array = []       # per voice: vehicle key (String) or ""
var _voice_vel: Array[Vector3] = []
var _prev: Dictionary = {}         # vehicle key -> {state, braking, hazards}
var _murmur: AudioStreamPlayer = null
var _murmur_gain: float = 0.0
var _murmur_target: float = 0.0
var _panic: bool = false
var _grunts: Array[AudioStreamPlayer3D] = []
var _next_grunt_ms: int = 0
var _last_brake_ms: int = -100000
var _last_horn_ms: int = -100000
var _paused: bool = false
var _bake_task: int = -1
var _bake_mutex := Mutex.new()
var _bake_out: Dictionary = {}
var _events: Array = []
var _crowd_near: int = 0


func _init() -> void:
	_rng.seed = 0x7AFF1C
	_build_players()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_director = get_tree().root.get_node_or_null(^"AudioDirector") if is_inside_tree() else null
	_build_players()
	if _bank.is_empty():
		_kick_bake()


func _enter_tree() -> void:
	_instances_in_tree += 1


func _exit_tree() -> void:
	_finish_bake(true)
	for p in _voices:
		if is_instance_valid(p):
			p.stop()
			p.stream = null
	for g in _grunts:
		if is_instance_valid(g):
			g.stop()
			g.stream = null
	if _murmur != null and is_instance_valid(_murmur):
		_murmur.stop()
		_murmur.stream = null
	_instances_in_tree = maxi(0, _instances_in_tree - 1)
	if _instances_in_tree == 0:
		clear_cache()


static func clear_cache() -> void:
	_bank = {}


# ============================================================================================ public API

## Hand the sources over explicitly (Life or tests). Either may be null.
func set_sources(traffic_manager: Object, crowd_manager: Object = null) -> void:
	_traffic = traffic_manager
	_crowd = crowd_manager
	_explicit_sources = true


## Tests / cinematics: listen from a fixed point instead of the active camera. null clears.
func set_listener_override(pos: Variant) -> void:
	_listener_override = pos


func is_baked() -> bool:
	return not _bank.is_empty()


## Blocks until the background bake is done (tests, loading screens). Returns true when baked.
func bake_now() -> bool:
	if _bank.is_empty() and _bake_task < 0:
		_kick_bake()
	_finish_bake(true)
	return is_baked()


func get_engine_stream(profile: StringName, variant: int = 0) -> AudioStreamWAV:
	var eng: Dictionary = _bank.get("engine", {})
	var arr: Array = eng.get(profile, [])
	if arr.is_empty():
		return null
	return arr[posmod(variant, arr.size())]


func get_murmur_streams() -> Array:
	return _bank.get("murmur", [])


func get_grunt_streams() -> Array:
	return _bank.get("grunt", [])


func get_event_log() -> Array:
	return _events


func get_debug_info() -> Dictionary:
	var assigned := {}
	for i in _voices.size():
		if String(_voice_owner[i]) != "":
			assigned[_voice_owner[i]] = {"playing": _voices[i].playing, "pitch": _voices[i].pitch_scale,
				"volume_db": _voices[i].volume_db, "pos": _voices[i].position}
	return {"baked": is_baked(), "voices": assigned, "traffic": _traffic != null, "crowd": _crowd != null,
		"crowd_near": _crowd_near, "murmur_target": _murmur_target, "murmur_gain": _murmur_gain,
		"panic": _panic, "paused": _paused}


## One synchronous update (tests call this directly; _process calls it at 8 Hz).
func poll_now() -> void:
	if not _explicit_sources and (_traffic == null or not is_instance_valid(_traffic)):
		_find_sources()
	var lp := _listener_pos()
	_paused = _is_paused()
	var cands: Array = []
	if not _paused:
		_collect_traffic(lp, cands)
		_collect_scooters(lp, cands)
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.d) < float(b.d))
	if cands.size() > MAX_VOICES:
		cands.resize(MAX_VOICES)
	_assign_voices(cands)
	_update_crowd(lp)


# ============================================================================================ runtime

func _process(delta: float) -> void:
	_finish_bake(false)
	_rescan_accum += delta
	_poll_accum += delta
	if _poll_accum >= POLL_SEC:
		_poll_accum = 0.0
		poll_now()
	# dead-reckon between polls so loops glide with the cars
	for i in _voices.size():
		if String(_voice_owner[i]) != "":
			_voices[i].position += _voice_vel[i] * delta
	_update_murmur(delta)
	_maybe_grunt()


func _build_players() -> void:
	if not _voices.is_empty():
		return
	var vbus := _bus_or_fallback(VEHICLE_BUS)
	for i in MAX_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.name = "EngineVoice%d" % i
		p.bus = vbus
		p.unit_size = 7.0
		p.max_distance = HEAR_RADIUS + 6.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 1.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		p.top_level = true  # position is world space
		add_child(p)
		_voices.append(p)
		_voice_owner.append("")
		_voice_vel.append(Vector3.ZERO)
	var gbus := _bus_or_fallback(GRUNT_BUS)
	for i in 2:
		var g := AudioStreamPlayer3D.new()
		g.name = "CrowdGrunt%d" % i
		g.bus = gbus
		g.unit_size = 5.0
		g.max_distance = GRUNT_RADIUS + 8.0
		g.top_level = true
		add_child(g)
		_grunts.append(g)
	_murmur = AudioStreamPlayer.new()
	_murmur.name = "CrowdMurmur"
	_murmur.bus = _bus_or_fallback(AMBIENT_BUS)
	_murmur.volume_db = -80.0
	add_child(_murmur)


func _bus_or_fallback(bus: StringName) -> StringName:
	if AudioServer.get_bus_index(bus) >= 0:
		return bus
	if AudioServer.get_bus_index(&"SFX") >= 0:
		return &"SFX"
	return &"Master"


func _find_sources() -> void:
	if _rescan_accum < RESCAN_SEC:
		return
	if not is_inside_tree():
		return
	_rescan_accum = 0.0
	_rescans += 1
	var root: Node = get_parent() if get_parent() != null else get_tree().root
	if _traffic == null or not is_instance_valid(_traffic):
		_traffic = null
		var t: Node = root.get_node_or_null(^"NPCs/TrafficManager")
		if t == null:
			t = get_tree().get_first_node_in_group(&"traffic_manager")
		if t == null and (_rescans <= 5 or _rescans % 5 == 0):
			t = root.find_child("TrafficManager", true, false)
		if t != null and t.has_method(&"get_traffic_snapshot"):
			_traffic = t
	if _crowd == null or not is_instance_valid(_crowd):
		_crowd = null
		var c: Node = get_tree().get_first_node_in_group(&"pedestrian_crowd_manager")
		if c == null:
			c = root.get_node_or_null(^"NPCs/PedestrianCrowdManager")
		if c != null:
			_crowd = c


func _listener_pos() -> Vector3:
	if _listener_override is Vector3:
		return _listener_override
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null and cam.is_inside_tree():
			return cam.position
	return Vector3.ZERO


func _is_paused() -> bool:
	if _traffic != null and is_instance_valid(_traffic) and _traffic.has_method(&"is_cinematic_paused"):
		if bool(_traffic.call(&"is_cinematic_paused")):
			return true
	if is_inside_tree() and get_tree().get_node_count_in_group(&"cinematic_playing") > 0:
		return true
	return false


func _collect_traffic(lp: Vector3, out: Array) -> void:
	if _traffic == null or not is_instance_valid(_traffic) or not _traffic.has_method(&"get_traffic_snapshot"):
		return
	var snap: Variant = _traffic.call(&"get_traffic_snapshot")
	if not (snap is Array):
		return
	var seen := {}
	for e: Variant in snap:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var key := "v%s" % str(d.get("id", ""))
		var pos: Vector3 = d.get("pos", Vector3.ZERO)
		var dist := pos.distance_to(lp)
		var state := StringName(str(d.get("state", "cruise")))
		var braking := bool(d.get("braking", false))
		var hazards := bool(d.get("hazards", false))
		var speed := absf(float(d.get("speed", 0.0)))
		var kind := StringName(str(d.get("kind", "sedan")))
		seen[key] = true
		if dist <= HEAR_RADIUS:
			_edge_events(key, kind, pos, state, braking, hazards, speed)
		_prev[key] = {"state": state, "braking": braking, "hazards": hazards}
		if dist > HEAR_RADIUS or state == &"abandoned":
			continue
		var dir: Vector3 = d.get("dir", Vector3.ZERO)
		out.append({"key": key, "profile": KIND_PROFILE.get(kind, &"petrol"), "pos": pos, "d": dist,
			"speed": speed, "vel": dir.normalized() * float(d.get("speed", 0.0)) if dir.length() > 0.001 else Vector3.ZERO,
			"idle": state == &"bus_stop"})
	# forget vehicles that despawned
	for k: Variant in _prev.keys():
		if not seen.has(k):
			_prev.erase(k)


func _collect_scooters(lp: Vector3, out: Array) -> void:
	if _crowd == null or not is_instance_valid(_crowd) or not _crowd.has_method(&"get_agent_snapshot"):
		return
	var snap: Variant = _crowd.call(&"get_agent_snapshot")
	if not (snap is Array):
		return
	var found: Array = []
	for e: Variant in snap:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		if int(d.get("mount", 0)) != CROWD_MOUNT_SCOOTER:
			continue
		var pos: Vector3 = d.get("pos", Vector3.ZERO)
		var dist := pos.distance_to(lp)
		if dist > HEAR_RADIUS * 0.6:
			continue
		var st := str(d.get("state", ""))
		var spd := 7.0 if st.contains("flee") or st.contains("panic") else 4.5
		found.append({"key": "s%s" % str(d.get("index", found.size())), "profile": &"scooter", "pos": pos,
			"d": dist, "speed": spd, "vel": Vector3.ZERO, "idle": false})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.d) < float(b.d))
	for i in mini(found.size(), MAX_SCOOTER_VOICES):
		out.append(found[i])


func _edge_events(key: String, kind: StringName, pos: Vector3, state: StringName, braking: bool, hazards: bool, speed: float) -> void:
	if not _prev.has(key):
		return
	var pr: Dictionary = _prev[key]
	var now := Time.get_ticks_msec()
	if state == &"bus_stop" and pr.state != &"bus_stop":
		_sfx(SFX_KNEEL, pos)
		_sfx(SFX_DOOR_OPEN, pos)
	elif pr.state == &"bus_stop" and state != &"bus_stop":
		_sfx(SFX_DOOR_CLOSE, pos)
	if braking and not bool(pr.braking) and speed > 6.0 and now - _last_brake_ms > 2500 and _rng.randf() < 0.3:
		_last_brake_ms = now
		_sfx(SFX_BRAKE, pos, -6.0)
	if hazards and not bool(pr.hazards):
		_sfx(SFX_HAZARD, pos)
	if state == &"react" and pr.state == &"cruise" and kind != &"delivery_bot" and kind != &"cart" \
			and now - _last_horn_ms > 6000 and _rng.randf() < 0.2:
		_last_horn_ms = now
		_sfx(SFX_HORN_FAR, pos)


func _sfx(id: StringName, pos: Vector3, vol_db: float = 0.0) -> void:
	_events.append({"id": id, "pos": pos, "t": Time.get_ticks_msec()})
	if _events.size() > 64:
		_events.pop_front()
	if _director == null or not is_instance_valid(_director) or not _director.has_method(&"play_sfx"):
		return
	var reg: Variant = _director.get("registry")
	if reg is Object and (reg as Object).has_method(&"has_id") and not bool((reg as Object).call(&"has_id", id)):
		return
	var opts := {"bus": VEHICLE_BUS}
	if vol_db != 0.0:
		opts["volume_db"] = vol_db
	_director.call(&"play_sfx", id, pos, opts)


func _assign_voices(cands: Array) -> void:
	var want := {}
	for c: Dictionary in cands:
		want[c.key] = c
	# release voices whose vehicle left the set
	for i in _voices.size():
		var owner := String(_voice_owner[i])
		if owner != "" and not want.has(owner):
			_voices[i].stop()
			_voice_owner[i] = ""
			_voice_vel[i] = Vector3.ZERO
	if not is_baked():
		return
	for c: Dictionary in cands:
		var idx := _voice_owner.find(c.key)
		if idx < 0:
			idx = _voice_owner.find("")
			if idx < 0:
				continue
			_voice_owner[idx] = c.key
			var variant := posmod(hash(String(c.key)), VARIANTS)
			var st := get_engine_stream(c.profile, variant)
			_voices[idx].stream = st
			_voices[idx].position = c.pos
			if st != null:
				_voices[idx].play(_rng.randf_range(0.0, maxf(0.0, st.get_length() - 0.05)))
		var p: Dictionary = ENGINE_PROFILES.get(c.profile, ENGINE_PROFILES[&"petrol"])
		var x := clampf(float(c.speed) / float(p.ref_speed), 0.0, 1.0)
		var range_v: Vector2 = p.pitch
		var v := _voices[idx]
		v.position = c.pos
		_voice_vel[idx] = c.vel
		v.pitch_scale = range_v.x if bool(c.idle) else lerpf(range_v.x, range_v.y, x)
		v.volume_db = float(p.base_db) + linear_to_db(lerpf(0.45, 1.0, x))
		if not v.playing and v.stream != null:
			v.play()


func _update_crowd(lp: Vector3) -> void:
	_crowd_near = 0
	_panic = false
	if _paused or _crowd == null or not is_instance_valid(_crowd):
		_murmur_target = 0.0
		return
	if _crowd.has_method(&"get_crowd_positions"):
		var ps: Variant = _crowd.call(&"get_crowd_positions")
		if ps is Array:
			var r2 := CROWD_RADIUS * CROWD_RADIUS
			for q: Variant in ps:
				if q is Vector3 and (q as Vector3).distance_squared_to(lp) <= r2:
					_crowd_near += 1
	if _crowd.has_method(&"is_panicking"):
		_panic = bool(_crowd.call(&"is_panicking"))
	var dens := clampf(float(_crowd_near) / CROWD_FULL, 0.0, 1.0)
	_murmur_target = sqrt(dens) * (1.0 if _panic else 0.7)


func _update_murmur(delta: float) -> void:
	if _murmur == null:
		return
	var k := 1.0 - exp(-delta / 0.8)
	_murmur_gain += (_murmur_target - _murmur_gain) * k
	var streams := get_murmur_streams()
	if _murmur_gain < 0.003 or streams.is_empty():
		if _murmur.playing and _murmur_target <= 0.0:
			_murmur.stop()
		return
	if _murmur.stream == null:
		_murmur.stream = streams[_rng.randi_range(0, streams.size() - 1)]
	_murmur.pitch_scale = lerpf(_murmur.pitch_scale, 1.12 if _panic else 1.0, k)
	_murmur.volume_db = -14.0 + (3.0 if _panic else 0.0) + linear_to_db(maxf(_murmur_gain, 0.0001))
	if not _murmur.playing:
		_murmur.play(_rng.randf_range(0.0, MURMUR_SEC - 0.1))


func _maybe_grunt() -> void:
	if not _panic or _paused or _crowd == null or not is_instance_valid(_crowd):
		return
	var now := Time.get_ticks_msec()
	if now < _next_grunt_ms:
		return
	_next_grunt_ms = now + _rng.randi_range(900, 2200)
	var gs := get_grunt_streams()
	if gs.is_empty() or not _crowd.has_method(&"get_crowd_positions"):
		return
	var lp := _listener_pos()
	var near: Array[Vector3] = []
	var ps: Variant = _crowd.call(&"get_crowd_positions")
	if ps is Array:
		for q: Variant in ps:
			if q is Vector3 and (q as Vector3).distance_to(lp) <= GRUNT_RADIUS:
				near.append(q)
	if near.is_empty():
		return
	for g in _grunts:
		if not g.playing:
			g.stream = gs[_rng.randi_range(0, gs.size() - 1)]
			g.position = near[_rng.randi_range(0, near.size() - 1)] + Vector3(0, 1.6, 0)
			g.pitch_scale = _rng.randf_range(0.85, 1.25)
			g.volume_db = _rng.randf_range(-12.0, -7.0)
			g.play()
			_events.append({"id": &"civ_grunt", "pos": g.position, "t": now})
			return


# ============================================================================================ bake

func _kick_bake() -> void:
	if _bake_task >= 0:
		return
	_bake_task = WorkerThreadPool.add_task(_bake_job, false, "TrafficAudio bake")


func _bake_job() -> void:
	var out := bake_bank()
	_bake_mutex.lock()
	_bake_out = out
	_bake_mutex.unlock()


func _finish_bake(block: bool) -> void:
	if _bake_task < 0:
		return
	if not block and not WorkerThreadPool.is_task_completed(_bake_task):
		return
	WorkerThreadPool.wait_for_task_completion(_bake_task)
	_bake_task = -1
	_bake_mutex.lock()
	var out := _bake_out
	_bake_out = {}
	_bake_mutex.unlock()
	if _bank.is_empty() and not out.is_empty():
		_bank = out


static func bake_bank() -> Dictionary:
	var eng := {}
	for prof: StringName in ENGINE_PROFILES.keys():
		var arr: Array = []
		for v in VARIANTS:
			arr.append(bake_engine(prof, v))
		eng[prof] = arr
	var mur: Array = []
	for v in VARIANTS:
		mur.append(bake_murmur(v))
	var gr: Array = []
	for v in GRUNT_VARIANTS:
		gr.append(bake_grunt(v))
	return {"engine": eng, "murmur": mur, "grunt": gr}


static func bake_engine(profile: StringName, variant: int) -> AudioStreamWAV:
	var p: Dictionary = ENGINE_PROFILES.get(profile, ENGINE_PROFILES[&"petrol"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(profile)) ^ (variant * 7919 + 17)
	var n := int(LOOP_SEC * RATE)
	var fade := int(XFADE_SEC * RATE)
	var total := n + fade
	var f0: float = _q(float(p.f0) * (1.0 + float(variant - 1) * 0.06))
	var harm: Array = p.harm
	var ph: Array[float] = []
	for h in harm.size():
		ph.append(rng.randf() * TAU)
	var am_f := _q(f0 * float(p.am_ratio))
	var whine_f := _q(float(p.whine_f) * (1.0 + float(variant - 1) * 0.04))
	var wob_f := _q(3.0 + variant)
	var raw := PackedFloat32Array()
	raw.resize(total)
	var lp1 := 0.0
	var lp2 := 0.0
	var nl: float = p.noise_lp
	for i in total:
		var t := float(i) / RATE
		var s := 0.0
		for h in harm.size():
			var a: float = harm[h]
			if a != 0.0:
				s += a * sin(TAU * f0 * float(h + 1) * t + ph[h])
		s *= 1.0 + float(p.am) * sin(TAU * am_f * t)
		var white := rng.randf_range(-1.0, 1.0)
		lp1 += (white - lp1) * nl
		lp2 += (lp1 - lp2) * nl
		s += float(p.noise) * lp2 * 3.0
		if float(p.clatter) > 0.0:
			s += float(p.clatter) * pow(maxf(0.0, sin(TAU * f0 * t)), 12.0) * white
		if float(p.whine) > 0.0:
			var wp := TAU * whine_f * t + 0.4 * sin(TAU * wob_f * t)
			s += float(p.whine) * (sin(wp) + 0.25 * sin(2.0 * wp))
		raw[i] = s
	return to_wav(make_seamless(raw, n, fade), RATE, true)


static func bake_murmur(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xC0FFEE + variant * 104729
	var fs := MURMUR_RATE
	var n := int(MURMUR_SEC * fs)
	var fade := int(0.4 * fs)
	var total := n + fade
	var raw := PackedFloat32Array()
	raw.resize(total)
	const VOWELS: Array = [[730.0, 1090.0], [530.0, 1840.0], [270.0, 2290.0], [570.0, 840.0], [300.0, 870.0], [660.0, 1720.0]]
	for talker in 4:
		var f0 := rng.randf_range(100.0, 240.0)
		var phase := 0.0
		var t_next := int(rng.randf_range(0.0, 0.3) * fs)
		var seg_end := 0
		var voiced := false
		var c1 := _bp(500.0, 6.0, fs)
		var c2 := _bp(1500.0, 8.0, fs)
		var s1 := [0.0, 0.0, 0.0, 0.0]
		var s2 := [0.0, 0.0, 0.0, 0.0]
		var amp := 0.0
		var pan_gain := rng.randf_range(0.6, 1.0)
		for i in total:
			if i >= t_next:
				voiced = not voiced
				var dur := rng.randf_range(0.1, 0.28) if voiced else rng.randf_range(0.04, 0.35)
				seg_end = i + int(dur * fs)
				t_next = seg_end
				if voiced:
					var vw: Array = VOWELS[rng.randi_range(0, VOWELS.size() - 1)]
					c1 = _bp(float(vw[0]) * rng.randf_range(0.9, 1.15), 6.0, fs)
					c2 = _bp(float(vw[1]) * rng.randf_range(0.9, 1.15), 8.0, fs)
					f0 *= rng.randf_range(0.94, 1.06)
					f0 = clampf(f0, 95.0, 260.0)
			var target := 1.0 if voiced else 0.0
			amp += (target - amp) * 0.004
			phase = fmod(phase + f0 / fs, 1.0)
			var x := (2.0 * phase - 1.0) * amp + rng.randf_range(-0.05, 0.05) * amp
			var y1 := _bq(c1, s1, x)
			var y2 := _bq(c2, s2, x)
			raw[i] += (y1 + 0.6 * y2) * pan_gain
	# soften: a gentle low-pass as distance cue
	var lp := 0.0
	for i in total:
		lp += (raw[i] - lp) * 0.35
		raw[i] = lp
	return to_wav(make_seamless(raw, n, fade), fs, true)


static func bake_grunt(variant: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x6A11 + variant * 31337
	var fs := RATE
	var dur := rng.randf_range(0.22, 0.4)
	var n := int(dur * fs)
	var raw := PackedFloat32Array()
	raw.resize(n)
	var f_start := rng.randf_range(150.0, 280.0)
	var f_end := f_start * rng.randf_range(0.6, 0.8)
	var vw: Array = [[700.0, 1150.0], [560.0, 1000.0], [620.0, 1700.0], [480.0, 900.0], [750.0, 1300.0]][variant % 5]
	var c1 := _bp(float(vw[0]), 5.0, fs)
	var c2 := _bp(float(vw[1]), 7.0, fs)
	var s1 := [0.0, 0.0, 0.0, 0.0]
	var s2 := [0.0, 0.0, 0.0, 0.0]
	var phase := 0.0
	for i in n:
		var u := float(i) / n
		var env := minf(1.0, u * 18.0) * pow(1.0 - u, 1.6)
		var f := lerpf(f_start, f_end, u)
		phase = fmod(phase + f / fs, 1.0)
		var x := (2.0 * phase - 1.0) * 0.8 + rng.randf_range(-0.3, 0.3)
		raw[i] = (_bq(c1, s1, x) + 0.7 * _bq(c2, s2, x)) * env
	return to_wav(raw, fs, false)


## Quantize a frequency to a whole number of cycles per loop so periodic parts wrap cleanly.
static func _q(f: float) -> float:
	return maxf(1.0, roundf(f * LOOP_SEC)) / LOOP_SEC


## RBJ band-pass (0 dB peak) coefficients [b0, b2, a1, a2] normalized by a0.
static func _bp(freq: float, q: float, fs: int) -> Array:
	var w0 := TAU * clampf(freq, 20.0, fs * 0.45) / fs
	var alpha := sin(w0) / (2.0 * q)
	var a0 := 1.0 + alpha
	return [alpha / a0, -alpha / a0, -2.0 * cos(w0) / a0, (1.0 - alpha) / a0]


## Biquad step. st = [x1, x2, y1, y2] (mutated).
static func _bq(c: Array, st: Array, x: float) -> float:
	var y: float = float(c[0]) * x + float(c[1]) * float(st[1]) - float(c[2]) * float(st[2]) - float(c[3]) * float(st[3])
	st[1] = st[0]
	st[0] = x
	st[3] = st[2]
	st[2] = y
	return y


## raw holds n + fade samples; the tail is crossfaded into the head so sample n-1 -> 0 is continuous.
static func make_seamless(raw: PackedFloat32Array, n: int, fade: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = raw[i]
	for i in mini(fade, raw.size() - n):
		var w := float(i) / float(fade)
		out[i] = raw[i] * w + raw[n + i] * (1.0 - w)
	return out


static func to_wav(buf: PackedFloat32Array, fs: int, loop: bool) -> AudioStreamWAV:
	var peak := 0.0
	for s in buf:
		peak = maxf(peak, absf(s))
	var g := 0.8 / peak if peak > 0.00001 else 1.0
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i] * g, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w
