extends Node
## SFX playback for AudioDirector (Audio CORE). No class_name.
##
## play(id, pos, opts) checks, in this order:
##   0. spatial cull: a 3D sound with priority < CRITICAL_PRIORITY farther than its
##      max_distance from the listener (active Camera3D) is dropped;
##   1. min_retrigger_ms: a second play of the same id within the window at the same place
##      (both 2D, or 3D within RETRIGGER_RADIUS_M) is coalesced. This is the double-trigger
##      net. Two players shooting the same gun at different places are NOT coalesced;
##   2. per-id cooldown_ms (position independent);
##   3. category_cooldown_ms;
##   4. max_instances: steal the oldest instance of the same id if its priority <= the new
##      one, otherwise reject;
##   5. global logical pool (POOL_2D / POOL_3D): steal the lowest-priority (then oldest)
##      instance if its priority <= the new one, otherwise reject.
## Then it picks a variant from a per-id ShuffleBag, applies pitch/volume jitter and
## plays through a private SynthVoicePool.
##
## Logical state (instances, cooldowns, stats) uses the director clock and duration
## estimates only, so it behaves the same under --audio-driver Dummy and with a debug clock.

const ShuffleBag := preload("res://audio/director/ShuffleBag.gd")
const SynthVoicePoolScript := preload("res://audio/SynthVoicePool.gd")

signal played(id: StringName, variant: int, bus: StringName)

const POOL_2D: int = 10
const POOL_3D: int = 22
const CRITICAL_PRIORITY: int = 80
const RETRIGGER_RADIUS_M: float = 3.0
const RECENT_CAP: int = 20
const PLAYS_WINDOW_MS: int = 60000
const DEFAULT_MAX_DISTANCE: float = 140.0
## Local player's own gunfire: opts.local / opts.is_local, opts.shooter (or a Node pos) that is the
## local player, a 2D (null-position) shot, or a shot within LOCAL_SHOT_RADIUS_M of the listener.
const LOCAL_WEAPON_PRIORITY: int = 85
const LOCAL_SHOT_RADIUS_M: float = 2.0
## Remote weapon shots at max_distance get this fraction less of the rate budget.
const REMOTE_DISTANCE_BUDGET_CUT: float = 0.5
const BUS_PARENTS: Dictionary = {
	&"SFX_World": &"SFX", &"Weapons": &"SFX", &"Vehicles": &"SFX",
	&"Voice_PA": &"Voice", &"Voice_Barks": &"Voice", &"Voice_Advisor": &"Voice", &"Voice_Aurelius": &"Voice",
	&"Music_Synthwave": &"Music",
	&"SFX": &"Master", &"Voice": &"Master", &"Music": &"Master", &"UI": &"Master", &"Ambient": &"Master",
}
const STAT_KEYS: Array[String] = [
	"requests", "played", "coalesced", "cooldown", "category_cooldown", "instance_reject",
	"instance_steal", "pool_reject", "pool_steal", "culled", "no_stream", "native_null", "rate_limited", "local_shots",
]

var culling_enabled: bool = true
## Tests can set a Vector3 here to replace the Camera3D listener position (null = camera).
var listener_override: Variant = null
## Global start-rate governor: at most this many SFX starts per rolling second (0 = off).
## Above rate_soft_fraction of it, sounds below rate_soft_priority (footsteps, debris, ambience) are dropped first.
var max_starts_per_sec: int = 40
var rate_soft_fraction: float = 0.75
var rate_soft_priority: int = 50
## Non-critical sounds (priority < CRITICAL_PRIORITY) may only use this fraction of the budget,
## so stingers/UI/boss cues always find room.
var rate_noncritical_fraction: float = 0.9
## Per-id share: one id (e.g. a beam weapon retriggered at 20 Hz) may start at most this many times
## per rolling second (non-critical only; 0 = off).
var max_starts_per_id_per_sec: int = 12
var _rate_times: Array[int] = []
var _rate_by_id: Dictionary = {}

var _director: Object = null
var _registry: Object = null
var _pool: Node = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _instances: Array[Dictionary] = []
var _serial: int = 0
var _last_ms_by_id: Dictionary = {}
var _recent_by_id: Dictionary = {}
var _last_ms_by_cat: Dictionary = {}
var _bags: Dictionary = {}
var _recent: Array[Dictionary] = []
var _play_times: Array[int] = []
var _stats_id: Dictionary = {}
var _stats_cat: Dictionary = {}
var _totals: Dictionary = {}


func _init() -> void:
	_rng.randomize()
	_reset_totals()


func setup(director: Object, registry: Object) -> void:
	_director = director
	_registry = registry
	if _pool == null:
		_pool = SynthVoicePoolScript.new()
		_pool.name = "SfxVoicePool"
		_pool.call(&"initialize", POOL_2D, POOL_3D)
		add_child(_pool)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _now() -> int:
	if _director != null and is_instance_valid(_director) and _director.has_method(&"now_ms"):
		return int(_director.call(&"now_ms"))
	return Time.get_ticks_msec()


# ------------------------------------------------------------------ public API

func play(id: StringName, pos: Variant = null, opts: Dictionary = {}) -> bool:
	if _registry == null:
		return false
	var now: int = _now()
	var def: Dictionary = _registry.call(&"get_def", id)
	var sid: StringName = def.get("id", id)
	var cat: StringName = def.get("category", &"misc")
	var st: Dictionary = _stat(sid)
	st["requests"] += 1
	_totals["requests"] += 1
	var prio: int = int(opts.get("priority", def.get("priority", 30)))

	# Position: Vector3 -> 3D, Node3D -> 3D following the node, anything else -> 2D.
	var p3: Variant = null
	var follow: Node3D = null
	if bool(def.get("spatial", false)) and not bool(opts.get("force_2d", false)):
		if pos is Node3D:
			var n3: Node3D = pos
			if is_instance_valid(n3) and n3.is_inside_tree():
				follow = n3
				p3 = n3.global_position
		elif pos is Vector3:
			p3 = pos
	var max_dist: float = float(opts.get("max_distance", def.get("max_distance", DEFAULT_MAX_DISTANCE)))
	if max_dist <= 0.0:
		max_dist = DEFAULT_MAX_DISTANCE

	# Local player's own gunfire (review P1-5): never rate-limited, priority >= LOCAL_WEAPON_PRIORITY.
	var is_weapon: bool = bool(opts.get("weapon", false)) or String(cat).contains("weapon")
	var local_shot: bool = is_weapon and _is_local_shot(pos, p3, opts)
	var remote_frac: float = 0.0   # 0 = at the listener .. 1 = at max_distance (remote weapon shots only)
	if local_shot:
		prio = maxi(prio, LOCAL_WEAPON_PRIORITY)
		_totals["local_shots"] = int(_totals.get("local_shots", 0)) + 1
	elif is_weapon and p3 != null:
		var lpr: Variant = _listener_pos()
		if lpr != null:
			remote_frac = clampf((lpr as Vector3).distance_to(p3) / maxf(1.0, max_dist), 0.0, 1.0)

	# 0. Spatial cull.
	if p3 != null and culling_enabled and prio < CRITICAL_PRIORITY:
		var lp: Variant = _listener_pos()
		if lp != null and (lp as Vector3).distance_to(p3) > max_dist:
			return _reject(st, "culled")

	# 1. Min retrigger (double-trigger net).
	var mr: int = int(def.get("min_retrigger_ms", 0))
	if mr > 0 and _recent_by_id.has(sid):
		var lst: Array = _recent_by_id[sid]
		var keep: Array = []
		for e: Dictionary in lst:
			var age: int = now - int(e["ms"])
			if age >= 0 and age < mr:
				keep.append(e)
		_recent_by_id[sid] = keep
		for e2: Dictionary in keep:
			if _same_place(e2["pos"], p3):
				return _reject(st, "coalesced")

	# 2. Per-id cooldown.
	var cd: int = int(def.get("cooldown_ms", 0))
	if cd > 0 and _last_ms_by_id.has(sid):
		var dt: int = now - int(_last_ms_by_id[sid])
		if dt >= 0 and dt < cd:
			return _reject(st, "cooldown")

	# 3. Category cooldown.
	var ccd: int = int(def.get("category_cooldown_ms", 0))
	if ccd > 0 and _last_ms_by_cat.has(cat):
		var dtc: int = now - int(_last_ms_by_cat[cat])
		if dtc >= 0 and dtc < ccd:
			return _reject(st, "category_cooldown")

	# 3b. Global start-rate governor (5 players firing must not exceed ~40 starts/s).
	# Local shots are exempt (still counted). Remote weapon shots see a budget shrunk by distance
	# (up to -50% at max_distance), so when over budget the farthest remote shots drop first.
	if max_starts_per_sec > 0 and not local_shot and not bool(opts.get("ignore_rate_limit", false)):
		while not _rate_times.is_empty() and (now - _rate_times[0] >= 1000 or now < _rate_times[0]):
			_rate_times.pop_front()
		var n_recent: int = _rate_times.size()
		var dist_scale: float = 1.0 - REMOTE_DISTANCE_BUDGET_CUT * remote_frac
		var limit: int = max_starts_per_sec
		if prio < CRITICAL_PRIORITY:
			limit = int(float(max_starts_per_sec) * rate_noncritical_fraction * dist_scale)
		if n_recent >= limit:
			return _reject(st, "rate_limited")
		if max_starts_per_id_per_sec > 0 and prio < CRITICAL_PRIORITY and _rate_by_id.has(sid):
			var idl: Array = _rate_by_id[sid]
			while not idl.is_empty() and (now - int(idl[0]) >= 1000 or now < int(idl[0])):
				idl.pop_front()
			if idl.size() >= maxi(1, int(float(max_starts_per_id_per_sec) * dist_scale)):
				return _reject(st, "rate_limited")
		if prio < rate_soft_priority and n_recent >= int(float(max_starts_per_sec) * rate_soft_fraction):
			return _reject(st, "rate_limited")

	var streams: Array = _registry.call(&"ensure_streams", def)
	if streams.is_empty():
		return _reject(st, "no_stream")

	_prune(now)

	# 4. Max instances per id.
	var mi: int = int(def.get("max_instances", 0))
	if mi > 0:
		var same: Array[Dictionary] = []
		for inst: Dictionary in _instances:
			if inst["id"] == sid:
				same.append(inst)
		if same.size() >= mi:
			var oldest: Dictionary = same[0]
			for inst2: Dictionary in same:
				if int(inst2["start_ms"]) < int(oldest["start_ms"]) or (int(inst2["start_ms"]) == int(oldest["start_ms"]) and int(inst2["serial"]) < int(oldest["serial"])):
					oldest = inst2
			if int(oldest["priority"]) <= prio:
				_kill_instance(oldest)
				st["instance_steal"] += 1
				_totals["instance_steal"] += 1
			else:
				return _reject(st, "instance_reject")

	# 5. Global logical pool.
	var is3d: bool = p3 != null
	var cap: int = POOL_3D if is3d else POOL_2D
	var dim: Array[Dictionary] = []
	for inst3: Dictionary in _instances:
		if bool(inst3["spatial"]) == is3d:
			dim.append(inst3)
	if dim.size() >= cap:
		var victim: Dictionary = dim[0]
		for c: Dictionary in dim:
			var cp: int = int(c["priority"])
			var vp: int = int(victim["priority"])
			if cp < vp or (cp == vp and int(c["serial"]) < int(victim["serial"])):
				victim = c
		if int(victim["priority"]) <= prio:
			_kill_instance(victim)
			st["pool_steal"] += 1
			_totals["pool_steal"] += 1
		else:
			return _reject(st, "pool_reject")

	# Variant from a per-id shuffle bag.
	var bag: Variant = _bags.get(sid)
	if bag == null or int(bag.call(&"get_size")) != streams.size():
		bag = ShuffleBag.new(streams.size(), -1, _rng)
		_bags[sid] = bag
	var variant: int = int(bag.call(&"next"))
	variant = clampi(variant, 0, streams.size() - 1)
	var stream: AudioStream = streams[variant]

	# Jitter.
	var pj: float = float(def.get("pitch_jitter", 0.0))
	var vj: float = float(def.get("vol_jitter_db", 0.0))
	var pitch: float = float(def.get("pitch", 1.0)) * float(def.get("_patch_pitch", 1.0)) * float(opts.get("pitch", 1.0))
	if pj > 0.0:
		pitch *= 1.0 + _rng.randf_range(-pj, pj)
	pitch = clampf(pitch, 0.25, 4.0)
	var vol: float = float(def.get("volume_db", 0.0)) + float(def.get("_patch_volume_db", 0.0)) + float(opts.get("volume_db", 0.0))
	if vj > 0.0:
		vol += _rng.randf_range(-vj, vj)
	vol = clampf(vol, -80.0, 12.0)

	var bus: StringName = resolve_bus(StringName(opts.get("bus", def.get("bus", &"SFX"))))

	var len_sec: float = stream.get_length()
	if bool(def.get("_placeholder", false)) or not is_finite(len_sec) or len_sec <= 0.01:
		# Placeholder (bake pending) or unknown length: use the registry's natural-duration estimate.
		len_sec = float(def.get("_duration_ms", 250)) / 1000.0
	var dur_ms: int = int(round(clampf(len_sec / pitch, 0.05, 12.0) * 1000.0))

	var player: Node = null
	if _pool != null:
		if is3d:
			player = _pool.call(&"play_3d", stream, p3, bus, vol, pitch, prio, max_dist)
		else:
			player = _pool.call(&"play_2d", stream, bus, vol, pitch, prio)
	_serial += 1
	if player != null:
		player.set_meta(&"sfx_serial", _serial)
	else:
		st["native_null"] += 1
		_totals["native_null"] += 1

	_instances.append({
		"serial": _serial, "id": sid, "variant": variant, "start_ms": now, "end_ms": now + dur_ms,
		"priority": prio, "bus": bus, "spatial": is3d, "pos": p3, "follow": follow,
		"player": player, "category": cat,
	})
	_last_ms_by_id[sid] = now
	_last_ms_by_cat[cat] = now
	if mr > 0:
		var rl: Array = _recent_by_id.get(sid, [])
		rl.append({"ms": now, "pos": p3})
		_recent_by_id[sid] = rl
	st["played"] += 1
	_totals["played"] += 1
	_stats_cat[cat] = int(_stats_cat.get(cat, 0)) + 1
	_recent.append({"id": sid, "variant": variant, "ms": now, "bus": bus, "spatial": is3d, "priority": prio})
	if _recent.size() > RECENT_CAP:
		_recent.pop_front()
	_play_times.append(now)
	_rate_times.append(now)
	var idl2: Array = _rate_by_id.get(sid, [])
	idl2.append(now)
	_rate_by_id[sid] = idl2
	played.emit(sid, variant, bus)
	return true


func update(now: int = -1) -> void:
	if now < 0:
		now = _now()
	_prune(now)
	for inst: Dictionary in _instances:
		var f: Variant = inst["follow"]
		if f == null:
			continue
		if not is_instance_valid(f) or not (f as Node3D).is_inside_tree():
			inst["follow"] = null
			continue
		var p: Variant = inst["player"]
		if p != null and is_instance_valid(p) and p is Node3D and (p as Node).get_meta(&"sfx_serial", -1) == inst["serial"]:
			(p as Node3D).global_position = (f as Node3D).global_position
			inst["pos"] = (f as Node3D).global_position


func stop_id(id: StringName) -> int:
	var sid: StringName = id
	if _registry != null:
		sid = (_registry.call(&"get_def", id) as Dictionary).get("id", id)
	var victims: Array[Dictionary] = []
	for inst: Dictionary in _instances:
		if inst["id"] == sid:
			victims.append(inst)
	for v: Dictionary in victims:
		_kill_instance(v)
	return victims.size()


func stop_all() -> void:
	for inst: Dictionary in _instances.duplicate():
		_kill_instance(inst)
	_instances.clear()


func active_snapshot() -> Array:
	var now: int = _now()
	_prune(now)
	var out: Array = []
	for inst: Dictionary in _instances:
		out.append({
			"id": inst["id"], "variant": inst["variant"], "age_ms": now - int(inst["start_ms"]),
			"remaining_ms": int(inst["end_ms"]) - now, "bus": inst["bus"], "priority": inst["priority"],
			"spatial": inst["spatial"], "category": inst["category"],
		})
	return out


func active_counts() -> Dictionary:
	_prune(_now())
	var out: Dictionary = {}
	for inst: Dictionary in _instances:
		out[inst["id"]] = int(out.get(inst["id"], 0)) + 1
	return out


func active_count(id: StringName = &"") -> int:
	_prune(_now())
	if id == &"":
		return _instances.size()
	var sid: StringName = id
	if _registry != null:
		sid = (_registry.call(&"get_def", id) as Dictionary).get("id", id)
	var n: int = 0
	for inst: Dictionary in _instances:
		if inst["id"] == sid:
			n += 1
	return n


func recent() -> Array:
	return _recent.duplicate(true)


func plays_last_minute(now: int = -1) -> int:
	if now < 0:
		now = _now()
	while not _play_times.is_empty() and (now - _play_times[0] >= PLAYS_WINDOW_MS or now < _play_times[0]):
		_play_times.pop_front()
	return _play_times.size()


func stats() -> Dictionary:
	var now: int = _now()
	var per_id: Dictionary = {}
	for k: Variant in _stats_id.keys():
		per_id[k] = (_stats_id[k] as Dictionary).duplicate()
	var pool_info: Dictionary = {}
	if _pool != null:
		pool_info = {
			"capacity_2d": POOL_2D, "capacity_3d": POOL_3D,
			"native_active": int(_pool.call(&"get_active_voice_count")),
			"native_steals": int(_pool.call(&"get_steal_count")),
		}
	return {
		"totals": _totals.duplicate(),
		"per_id": per_id,
		"per_category": _stats_cat.duplicate(),
		"plays_last_minute": plays_last_minute(now),
		"active": active_count(),
		"pool": pool_info,
	}


func set_seed(n: int) -> void:
	_rng.seed = n
	_bags.clear()


func reset_runtime() -> void:
	## Stops everything and forgets cooldown/retrigger history (stats are kept).
	stop_all()
	_last_ms_by_id.clear()
	_recent_by_id.clear()
	_last_ms_by_cat.clear()
	_bags.clear()
	_recent.clear()
	_play_times.clear()
	_rate_times.clear()
	_rate_by_id.clear()


func reset_stats() -> void:
	_stats_id.clear()
	_stats_cat.clear()
	_reset_totals()
	if _pool != null:
		_pool.call(&"reset_stats")


func resolve_bus(bus_name: StringName) -> StringName:
	var b: StringName = bus_name
	var guard: int = 0
	while b != &"" and guard < 6:
		if AudioServer.get_bus_index(b) >= 0:
			return b
		b = BUS_PARENTS.get(b, &"")
		guard += 1
	return &"Master"


# ------------------------------------------------------------------ internals

func _reset_totals() -> void:
	_totals = {}
	for k: String in STAT_KEYS:
		_totals[k] = 0


func _stat(sid: StringName) -> Dictionary:
	var st: Variant = _stats_id.get(sid)
	if st == null:
		var d: Dictionary = {}
		for k: String in STAT_KEYS:
			d[k] = 0
		_stats_id[sid] = d
		return d
	return st


func _reject(st: Dictionary, reason: String) -> bool:
	st[reason] += 1
	_totals[reason] += 1
	return false


## True when a weapon sound is the local player's own shot (see LOCAL_WEAPON_PRIORITY).
func _is_local_shot(pos: Variant, p3: Variant, opts: Dictionary) -> bool:
	if opts.has("local"):
		return bool(opts["local"])
	if opts.has("is_local"):
		return bool(opts["is_local"])
	var shooter: Variant = opts.get("shooter", pos if pos is Node else null)
	if shooter is Node and is_instance_valid(shooter):
		var n: Node = shooter
		for _i: int in 5:
			if n == null:
				break
			if n.is_in_group(&"local_player"):
				return true
			if (n.is_in_group(&"players") or n.is_in_group(&"player")) and n.is_inside_tree() \
					and n.get_tree().get_multiplayer().has_multiplayer_peer():
				return n.is_multiplayer_authority()
			n = n.get_parent()
	if pos == null:
		return true   # 2D weapon sound = first-person / own gun
	var wp: Variant = p3
	if wp == null:
		if pos is Vector3:
			wp = pos
		elif pos is Node3D and is_instance_valid(pos) and (pos as Node3D).is_inside_tree():
			wp = (pos as Node3D).global_position
	if wp == null:
		return false
	var lp: Variant = _listener_pos()
	return lp != null and (lp as Vector3).distance_to(wp as Vector3) <= LOCAL_SHOT_RADIUS_M


func _same_place(a: Variant, b: Variant) -> bool:
	if a == null and b == null:
		return true
	if a == null or b == null:
		return false
	return (a as Vector3).distance_to(b as Vector3) <= RETRIGGER_RADIUS_M


func _listener_pos() -> Variant:
	if listener_override is Vector3:
		return listener_override
	if not is_inside_tree():
		return null
	var vp: Viewport = get_viewport()
	if vp == null:
		return null
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null or not cam.is_inside_tree():
		return null
	return cam.global_position


func _prune(now: int) -> void:
	if _instances.is_empty():
		return
	var keep: Array[Dictionary] = []
	for inst: Dictionary in _instances:
		var ended: bool = int(inst["end_ms"]) <= now
		# Debug clock moved backwards by more than a second: treat as stale.
		var stale: bool = now < int(inst["start_ms"]) - 1000
		if not ended and not stale:
			keep.append(inst)
	_instances = keep


func _kill_instance(inst: Dictionary) -> void:
	var p: Variant = inst.get("player")
	if p != null and is_instance_valid(p) and (p as Node).get_meta(&"sfx_serial", -1) == inst["serial"]:
		if p is AudioStreamPlayer:
			(p as AudioStreamPlayer).stop()
		elif p is AudioStreamPlayer3D:
			(p as AudioStreamPlayer3D).stop()
	_instances.erase(inst)
