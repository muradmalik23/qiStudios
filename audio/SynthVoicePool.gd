class_name SynthVoicePool
extends Node
## Fixed-capacity polyphonic voice pool for 2D and 3D procedural SFX playback.
## Manages AudioStreamPlayer (2D) and AudioStreamPlayer3D (3D) children across
## SFX_World, Vehicles, and Voice_Aurelius buses with priority/volume/age stealing.
## Under Godot's headless Dummy driver (when allow_dummy_driver_playback == false),
## native .play() is skipped to prevent ObjectDB exit leaks while logical expiry
## timestamps maintain accurate active-voice and voice-stealing telemetry.

const MAX_VOICES: int = 32
const DEFAULT_POOL_2D: int = 8
const DEFAULT_POOL_3D: int = 24
const DEFAULT_MAX_DISTANCE: float = 140.0
const DEFAULT_UNIT_SIZE: float = 8.0
const DEFAULT_BUS: StringName = &"SFX_World"

## Set true only if native Dummy-driver AudioStreamPlayer.play() is explicitly desired.
var allow_dummy_driver_playback: bool = false

var _pool_2d: Array[Dictionary] = []
var _pool_3d: Array[Dictionary] = []
var _next_serial: int = 0
var _steal_count: int = 0
var _initialized: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _initialized:
		initialize(DEFAULT_POOL_2D, DEFAULT_POOL_3D)


func _exit_tree() -> void:
	stop_all()
	for entry: Dictionary in _pool_2d:
		var p2d := entry.get("player") as AudioStreamPlayer
		if p2d != null:
			p2d.stop()
			p2d.stream = null
	for entry: Dictionary in _pool_3d:
		var p3d := entry.get("player") as AudioStreamPlayer3D
		if p3d != null:
			p3d.stop()
			p3d.stream = null


func initialize(pool_2d: int = DEFAULT_POOL_2D, pool_3d: int = DEFAULT_POOL_3D) -> void:
	if _initialized:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cap_2d: int = clampi(pool_2d, 1, MAX_VOICES - 1)
	var cap_3d: int = clampi(pool_3d, 1, MAX_VOICES - cap_2d)
	_pool_2d.clear()
	_pool_3d.clear()

	for i: int in range(cap_2d):
		var player := AudioStreamPlayer.new()
		player.name = "Voice2D_%02d" % i
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.bus = _resolve_valid_bus(DEFAULT_BUS)
		add_child(player)
		_pool_2d.append({
			"player": player,
			"serial": 0,
			"priority": 0,
			"volume_db": 0.0,
			"logical_active_until_ms": 0,
		})

	for j: int in range(cap_3d):
		var player3d := AudioStreamPlayer3D.new()
		player3d.name = "Voice3D_%02d" % j
		player3d.process_mode = Node.PROCESS_MODE_PAUSABLE
		player3d.bus = _resolve_valid_bus(DEFAULT_BUS)
		player3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player3d.unit_size = DEFAULT_UNIT_SIZE
		player3d.max_distance = DEFAULT_MAX_DISTANCE
		player3d.max_db = 3.0
		add_child(player3d)
		_pool_3d.append({
			"player": player3d,
			"serial": 0,
			"priority": 0,
			"volume_db": 0.0,
			"logical_active_until_ms": 0,
		})

	_initialized = true


func play_2d(
	stream: AudioStream,
	bus_name: StringName = DEFAULT_BUS,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	priority: int = 0
) -> AudioStreamPlayer:
	if stream == null:
		return null
	if not _initialized:
		initialize(DEFAULT_POOL_2D, DEFAULT_POOL_3D)
	if _pool_2d.is_empty():
		return null

	var safe_vol: float = _sanitize_volume_db(volume_db)
	var safe_pitch: float = _sanitize_pitch_scale(pitch_scale)
	var now_ms: int = Time.get_ticks_msec()
	var entry: Dictionary = _acquire_slot(_pool_2d, priority, now_ms)
	if entry.is_empty():
		return null
	var player := entry["player"] as AudioStreamPlayer
	if player == null:
		return null

	player.bus = _resolve_valid_bus(bus_name)
	player.stream = stream
	player.volume_db = safe_vol
	player.pitch_scale = safe_pitch

	_next_serial += 1
	entry["serial"] = _next_serial
	entry["priority"] = priority
	entry["volume_db"] = safe_vol
	entry["logical_active_until_ms"] = now_ms + _estimate_stream_duration_ms(stream, safe_pitch)

	if _should_call_native_play() and player.is_inside_tree():
		player.play()
	return player


func play_3d(
	stream: AudioStream,
	world_pos: Vector3,
	bus_name: StringName = DEFAULT_BUS,
	volume_db: float = 0.0,
	pitch_scale: float = 1.0,
	priority: int = 0,
	max_distance: float = DEFAULT_MAX_DISTANCE
) -> AudioStreamPlayer3D:
	if stream == null:
		return null
	if not _initialized:
		initialize(DEFAULT_POOL_2D, DEFAULT_POOL_3D)
	if _pool_3d.is_empty():
		return null

	var safe_pos: Vector3 = _sanitize_vec3(world_pos)
	var safe_vol: float = _sanitize_volume_db(volume_db)
	var safe_pitch: float = _sanitize_pitch_scale(pitch_scale)
	var safe_dist: float = DEFAULT_MAX_DISTANCE
	if is_finite(max_distance) and max_distance > 0.0:
		safe_dist = clampf(max_distance, 1.0, 2000.0)

	var now_ms: int = Time.get_ticks_msec()
	var entry: Dictionary = _acquire_slot(_pool_3d, priority, now_ms)
	if entry.is_empty():
		return null
	var player := entry["player"] as AudioStreamPlayer3D
	if player == null:
		return null

	player.bus = _resolve_valid_bus(bus_name)
	player.stream = stream
	player.volume_db = safe_vol
	player.pitch_scale = safe_pitch
	player.max_distance = safe_dist
	if player.is_inside_tree():
		player.global_position = safe_pos
	else:
		player.position = safe_pos

	_next_serial += 1
	entry["serial"] = _next_serial
	entry["priority"] = priority
	entry["volume_db"] = safe_vol
	entry["logical_active_until_ms"] = now_ms + _estimate_stream_duration_ms(stream, safe_pitch)

	if _should_call_native_play() and player.is_inside_tree():
		player.play()
	return player


func stop_all() -> void:
	for entry: Dictionary in _pool_2d:
		var p2d := entry.get("player") as AudioStreamPlayer
		if p2d != null and p2d.playing:
			p2d.stop()
		entry["logical_active_until_ms"] = 0
	for entry: Dictionary in _pool_3d:
		var p3d := entry.get("player") as AudioStreamPlayer3D
		if p3d != null and p3d.playing:
			p3d.stop()
		entry["logical_active_until_ms"] = 0


func get_active_voice_count() -> int:
	return get_active_2d_count() + get_active_3d_count()


func get_active_2d_count() -> int:
	var now_ms: int = Time.get_ticks_msec()
	var active: int = 0
	for entry: Dictionary in _pool_2d:
		if _is_entry_active(entry, now_ms):
			active += 1
	return active


func get_active_3d_count() -> int:
	var now_ms: int = Time.get_ticks_msec()
	var active: int = 0
	for entry: Dictionary in _pool_3d:
		if _is_entry_active(entry, now_ms):
			active += 1
	return active


func get_pool_capacity() -> int:
	return _pool_2d.size() + _pool_3d.size()


func get_pool_2d_capacity() -> int:
	return _pool_2d.size()


func get_pool_3d_capacity() -> int:
	return _pool_3d.size()


func get_steal_count() -> int:
	return _steal_count


func reset_stats() -> void:
	_steal_count = 0


func _should_call_native_play() -> bool:
	return allow_dummy_driver_playback or AudioServer.get_driver_name() != "Dummy"


func _is_entry_active(entry: Dictionary, now_ms: int) -> bool:
	var player: Node = entry.get("player") as Node
	if player == null:
		return false
	if _should_call_native_play() and player.is_inside_tree():
		if player is AudioStreamPlayer:
			return (player as AudioStreamPlayer).playing
		if player is AudioStreamPlayer3D:
			return (player as AudioStreamPlayer3D).playing
	return now_ms < int(entry.get("logical_active_until_ms", 0))


func _acquire_slot(pool: Array[Dictionary], requested_priority: int, now_ms: int) -> Dictionary:
	for entry: Dictionary in pool:
		if not _is_entry_active(entry, now_ms):
			return entry

	# All voices busy: steal lowest priority -> quietest volume_db -> oldest serial.
	var victim: Dictionary = pool[0]
	var victim_prio: int = int(victim["priority"])
	var victim_vol: float = float(victim["volume_db"])
	var victim_serial: int = int(victim["serial"])

	for i: int in range(1, pool.size()):
		var cand: Dictionary = pool[i]
		var c_prio: int = int(cand["priority"])
		var c_vol: float = float(cand["volume_db"])
		var c_serial: int = int(cand["serial"])
		var is_better_victim: bool = false
		if c_prio < victim_prio:
			is_better_victim = true
		elif c_prio == victim_prio:
			if c_vol < victim_vol - 0.001:
				is_better_victim = true
			elif absf(c_vol - victim_vol) <= 0.001 and c_serial < victim_serial:
				is_better_victim = true
		if is_better_victim:
			victim = cand
			victim_prio = c_prio
			victim_vol = c_vol
			victim_serial = c_serial

	# Strict priority protection: never evict a higher-priority active voice.
	if requested_priority < victim_prio:
		return {}

	var vp: Node = victim.get("player") as Node
	if vp is AudioStreamPlayer and (vp as AudioStreamPlayer).playing:
		(vp as AudioStreamPlayer).stop()
	elif vp is AudioStreamPlayer3D and (vp as AudioStreamPlayer3D).playing:
		(vp as AudioStreamPlayer3D).stop()
	victim["logical_active_until_ms"] = 0
	_steal_count += 1
	return victim


## Legacy bus names -> BOILER DOWN buses (compat buses may still exist; the new ones are preferred).
const LEGACY_BUS_MAP: Dictionary = {
	&"Music_Synthwave": &"Music",
	&"Voice_Aurelius": &"Voice_PA",
}


func _resolve_valid_bus(bus_name: StringName) -> StringName:
	if LEGACY_BUS_MAP.has(bus_name):
		var preferred: StringName = LEGACY_BUS_MAP[bus_name]
		if AudioServer.get_bus_index(preferred) >= 0:
			return preferred
	if bus_name != &"" and AudioServer.get_bus_index(bus_name) >= 0:
		return bus_name
	if AudioServer.get_bus_index(DEFAULT_BUS) >= 0:
		return DEFAULT_BUS
	return &"Master"


func _estimate_stream_duration_ms(stream: AudioStream, pitch_scale: float) -> int:
	var length_sec: float = stream.get_length()
	if not is_finite(length_sec) or length_sec <= 0.01:
		length_sec = 0.25
	var effective_sec: float = clampf(length_sec / maxf(pitch_scale, 0.25), 0.06, 12.0)
	return int(round(effective_sec * 1000.0))


func _sanitize_volume_db(value: float) -> float:
	if not is_finite(value):
		return 0.0
	return clampf(value, -80.0, 24.0)


func _sanitize_pitch_scale(value: float) -> float:
	if not is_finite(value) or value <= 0.0:
		return 1.0
	return clampf(value, 0.25, 4.0)


func _sanitize_vec3(v: Vector3) -> Vector3:
	return Vector3(
		v.x if is_finite(v.x) else 0.0,
		v.y if is_finite(v.y) else 0.0,
		v.z if is_finite(v.z) else 0.0
	)
