extends Node
## RaidResponder (host). Created by WaveDirector as its child and ticked from WaveDirector.host_tick.
## Listens to RestStopSystem raid_started / capture_wave_requested / raid_ended / stop_state_changed and runs
## the waves through WaveDirector.spawn_squad. Callable directly (begin_capture_wave / begin_raid) for tests.
## No class_name; preload this file.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")

signal wave_started(kind: StringName, stop_id: StringName, tag: StringName)
signal wave_finished(kind: StringName, stop_id: StringName, tag: StringName, spawned: int)

const RAID_DURATION: float = 45.0
const RAID_FRONT_LOAD: float = 0.4
const RAID_PULSE_SEC: float = 6.0
const RAID_SPEND_UNTIL: float = 36.0
const CAPTURE_REF_DURATION: float = 75.0
const CAPTURE_RAMP1: float = 25.0
const CAPTURE_RAMP2: float = 55.0
const CAPTURE_SHARES: Array = [0.25, 0.35, 0.40]
const CAPTURE_PULSE_SEC: float = 4.0
const CAPTURE_END_MARGIN: float = 5.0
const RING_MIN: float = 30.0
const RING_MAX: float = 60.0
const CONNECT_RETRY_SEC: float = 2.0
## Mirror of WaveDirector.POINTS (kept local to avoid a cyclic preload).
const POINTS: Dictionary = {
	&"scooter": 1, &"delivery_bot": 2, &"spotlight_drone": 3, &"groundskeeper": 4, &"ta_bot": 5,
	&"sniper": 5, &"boiler_hound": 6, &"sentry": 6, &"hotbox_mortar": 8, &"detour_dozer": 10,
}

## Count-based capture composition per pressure phase.
const CAPTURE_MIX: Array = [
	{&"delivery_bot": 0.6, &"scooter": 0.4},
	{&"delivery_bot": 0.45, &"scooter": 0.25, &"spotlight_drone": 0.15, &"groundskeeper": 0.15},
	{&"delivery_bot": 0.35, &"boiler_hound": 0.2, &"scooter": 0.2, &"spotlight_drone": 0.15, &"ta_bot": 0.1},
]
## Point-based raid mix.
const RAID_MIX: Dictionary = {&"delivery_bot": 0.35, &"scooter": 0.25, &"boiler_hound": 0.15, &"spotlight_drone": 0.15, &"groundskeeper": 0.10}

var wave_director: Node = null
var world: Node3D = null
var match_node: Node = null
var rng := RandomNumberGenerator.new()

var _waves: Dictionary = {}      # tag -> wave dict
var history: Array = []          # finished waves [{kind, stop_id, tag, spawned, target, ...}]
var _rs: Node = null
var _connect_t: float = 999.0


func _init() -> void:
	rng.seed = 0xBA1D


func setup(world_: Node3D, match_node_: Node, wave_director_: Node) -> void:
	world = world_
	match_node = match_node_
	wave_director = wave_director_
	_try_connect()


# ---------------------------------------------------------------- RestStops wiring
func _try_connect() -> void:
	if _rs != null and is_instance_valid(_rs):
		return
	var rs: Node = null
	if wave_director != null and wave_director.has_method(&"get_rest_system"):
		rs = wave_director.call(&"get_rest_system")
	if rs == null:
		return
	_rs = rs
	_conn(rs, &"raid_started", _on_raid_started)
	_conn(rs, &"capture_wave_requested", _on_capture_wave_requested)
	_conn(rs, &"raid_ended", _on_raid_ended)
	_conn(rs, &"stop_state_changed", _on_stop_state_changed)


func _conn(obj: Object, sig: StringName, c: Callable) -> void:
	if obj == null or not is_instance_valid(obj) or not obj.has_signal(sig):
		return
	if obj.is_connected(sig, c):
		return
	obj.connect(sig, c)


func is_connected_to_rest_stops() -> bool:
	return _rs != null and is_instance_valid(_rs)


func _on_raid_started(stop_id: StringName, pos: Vector3, budget: int) -> void:
	begin_raid(stop_id, pos, budget)


func _on_capture_wave_requested(stop_id: StringName, pos: Vector3, duration: float, budget: int) -> void:
	begin_capture_wave(stop_id, pos, duration, budget)


func _on_raid_ended(stop_id: StringName, _defended: bool) -> void:
	end_wave(stop_id, &"raid", true)


func _on_stop_state_changed(stop_id: StringName, state: StringName) -> void:
	match state:
		&"open":
			end_wave(stop_id, &"capture", true)
		&"occupied":
			end_wave(stop_id, &"capture", true)
			end_wave(stop_id, &"raid", true)
		&"raided":
			pass
		_:
			pass


# ---------------------------------------------------------------- public API
static func capture_tag(stop_id: StringName) -> StringName:
	return StringName("capture_%s" % stop_id)


static func raid_tag(stop_id: StringName) -> StringName:
	return StringName("raid_%s" % stop_id)


func players() -> int:
	if wave_director != null and wave_director.has_method(&"players_effective"):
		return clampi(int(wave_director.call(&"players_effective")), 1, 5)
	return 1


static func capture_total_for(players_: int) -> int:
	return int(Scaling.get_value(&"capture_wave", players_))


## Capture-defend wave: Scaling capture_wave total enemies over `duration`, ramps at 25 s and 55 s
## (scaled when duration != 75 s). `budget` from RestStops is recorded but the count comes from Scaling.
func begin_capture_wave(stop_id: StringName, pos: Vector3, duration: float, budget: int = 0) -> void:
	var tag := capture_tag(stop_id)
	if _waves.has(tag):
		return
	duration = maxf(10.0, duration)
	var k := duration / CAPTURE_REF_DURATION
	var w := {
		kind = &"capture", stop_id = stop_id, tag = tag, pos = pos, duration = duration, t = 0.0,
		target = capture_total_for(players()), spawned = 0, budget = budget, pulse_t = 0.0,
		ramp1 = CAPTURE_RAMP1 * k, ramp2 = CAPTURE_RAMP2 * k, spend_until = maxf(duration - CAPTURE_END_MARGIN, duration * 0.8),
		capped = 0,
	}
	_waves[tag] = w
	wave_started.emit(&"capture", stop_id, tag)
	_capture_pulse(w)


## Hunger raid: a 45 s wave worth `budget` points that targets the stop.
func begin_raid(stop_id: StringName, pos: Vector3, budget: int) -> void:
	var tag := raid_tag(stop_id)
	if _waves.has(tag):
		return
	if budget <= 0:
		budget = int(round(20.0 * Scaling.get_value(&"spawn_budget", players())))
	var w := {
		kind = &"raid", stop_id = stop_id, tag = tag, pos = pos, duration = RAID_DURATION, t = 0.0,
		target = budget, spent = 0, spawned = 0, pulse_t = 0.0, capped = 0,
	}
	_waves[tag] = w
	wave_started.emit(&"raid", stop_id, tag)
	_raid_pulse(w)


## Stops a wave; despawns its leftovers when `despawn`.
func end_wave(stop_id: StringName, kind: StringName, despawn: bool = true) -> void:
	var tag := capture_tag(stop_id) if kind == &"capture" else raid_tag(stop_id)
	if _waves.has(tag):
		_finish(_waves[tag])
	if despawn and wave_director != null and wave_director.has_method(&"despawn_tag"):
		wave_director.call(&"despawn_tag", tag)


func cancel_all(despawn: bool = true) -> void:
	for tag: StringName in _waves.keys():
		_finish(_waves[tag])
		if despawn and wave_director != null:
			wave_director.call(&"despawn_tag", tag)


func get_active() -> Array:
	var out: Array = []
	for w: Dictionary in _waves.values():
		out.append({kind = w.kind, stop_id = w.stop_id, tag = w.tag, t = w.t, spawned = w.spawned, target = w.target})
	return out


func get_wave(tag: StringName) -> Dictionary:
	if _waves.has(tag):
		return _waves[tag]
	for h: Dictionary in history:
		if h.tag == tag:
			return h
	return {}


func host_tick(delta: float) -> void:
	_connect_t += delta
	if _connect_t >= CONNECT_RETRY_SEC:
		_connect_t = 0.0
		_try_connect()
	for tag: StringName in _waves.keys():
		var w: Dictionary = _waves[tag]
		w.t = float(w.t) + delta
		w.pulse_t = float(w.pulse_t) + delta
		if w.kind == &"capture":
			if float(w.pulse_t) >= CAPTURE_PULSE_SEC:
				w.pulse_t = 0.0
				_capture_pulse(w)
		else:
			if float(w.pulse_t) >= RAID_PULSE_SEC:
				w.pulse_t = 0.0
				_raid_pulse(w)
		if float(w.t) >= float(w.duration):
			_finish(w)


# ---------------------------------------------------------------- internals
func _finish(w: Dictionary) -> void:
	if not _waves.has(w.tag):
		return
	_waves.erase(w.tag)
	history.append(w)
	if history.size() > 64:
		history.pop_front()
	wave_finished.emit(w.kind, w.stop_id, w.tag, int(w.spawned))


## Cumulative fraction of the capture wave that should be out by time t.
func _capture_fraction(w: Dictionary, t: float) -> float:
	var r1: float = w.ramp1
	var r2: float = w.ramp2
	var e: float = w.spend_until
	var s0: float = CAPTURE_SHARES[0]
	var s1: float = CAPTURE_SHARES[1]
	var s2: float = CAPTURE_SHARES[2]
	# each phase releases a lump at its start (half of its share) and the rest linearly
	if t < r1:
		return s0 * (0.5 + 0.5 * t / maxf(r1, 0.01))
	if t < r2:
		return s0 + s1 * (0.5 + 0.5 * (t - r1) / maxf(r2 - r1, 0.01))
	if t < e:
		return s0 + s1 + s2 * (0.5 + 0.5 * (t - r2) / maxf(e - r2, 0.01))
	return 1.0


func _capture_phase(w: Dictionary, t: float) -> int:
	if t < float(w.ramp1):
		return 0
	if t < float(w.ramp2):
		return 1
	return 2


func _capture_pulse(w: Dictionary) -> void:
	var t: float = w.t
	var want := mini(int(w.target), int(ceil(float(w.target) * _capture_fraction(w, t) - 0.001))) - int(w.spawned)
	if want <= 0:
		return
	var mix: Dictionary = CAPTURE_MIX[_capture_phase(w, t)].duplicate()
	if players() < 3:
		mix.erase(&"ta_bot")
	var comp := {}
	for _i in want:
		var ty := _pick(mix)
		comp[ty] = int(comp.get(ty, 0)) + 1
	var got := _spawn(w, comp)
	w.spawned = int(w.spawned) + got
	if got < want:
		w.capped = int(w.capped) + (want - got)


func _raid_pulse(w: Dictionary) -> void:
	var t: float = w.t
	var target: int = w.target
	var frac: float
	if t <= 0.001:
		frac = RAID_FRONT_LOAD
	else:
		frac = RAID_FRONT_LOAD + (1.0 - RAID_FRONT_LOAD) * clampf(t / RAID_SPEND_UNTIL, 0.0, 1.0)
	var pts := int(round(float(target) * frac)) - int(w.spent)
	if pts <= 0:
		return
	var comp := {}
	var left := pts
	var guard := 64
	while left > 0 and guard > 0:
		guard -= 1
		var mix := {}
		for ty: StringName in RAID_MIX.keys():
			if _points(ty) <= left:
				mix[ty] = RAID_MIX[ty]
		if mix.is_empty():
			break
		var ty2 := _pick(mix)
		comp[ty2] = int(comp.get(ty2, 0)) + 1
		left -= _points(ty2)
	var nodes := _spawn_nodes(w, comp)
	var spent := _last_queued(&"last_queued_points")
	for n: Node in nodes:
		spent += int(n.get_meta(&"wd_points", 1)) if n.has_meta(&"wd_points") else 1
	w.spawned = int(w.spawned) + nodes.size() + _last_queued(&"last_queued_count")
	w.spent = int(w.spent) + spent
	if spent < pts - left:
		w.capped = int(w.capped) + 1


func _points(ty: StringName) -> int:
	return int(POINTS.get(ty, 2))


func _spawn(w: Dictionary, comp: Dictionary) -> int:
	var nodes := _spawn_nodes(w, comp)
	return nodes.size() + _last_queued(&"last_queued_count")


## Members WaveDirector queued (spread over frames) in the last spawn_squad call; they are not in
## its return value. Failed queued members are refunded via _on_member so the next pulse retries.
func _last_queued(prop: StringName) -> int:
	if wave_director == null or not is_instance_valid(wave_director):
		return 0
	var v: Variant = wave_director.get(prop)
	return int(v) if v is int else 0


func _on_member(node: Variant, _type: StringName, pts: int, w: Dictionary) -> void:
	if node != null:
		return
	w.spawned = maxi(0, int(w.get("spawned", 0)) - 1)
	if w.has("spent"):
		w.spent = maxi(0, int(w.spent) - pts)


func _spawn_nodes(w: Dictionary, comp: Dictionary) -> Array:
	if comp.is_empty() or wave_director == null or not wave_director.has_method(&"spawn_squad"):
		return []
	var r: Variant = wave_director.call(&"spawn_squad", comp, w.pos, {
		min_dist = RING_MIN, max_dist = RING_MAX, tag = w.tag, target_pos = w.pos,
		on_result = _on_member.bind(w),
	})
	return r if r is Array else []


func _pick(mix: Dictionary) -> StringName:
	var total := 0.0
	for k: StringName in mix.keys():
		total += float(mix[k])
	var r := rng.randf() * total
	for k: StringName in mix.keys():
		r -= float(mix[k])
		if r <= 0.0:
			return k
	return mix.keys()[mix.size() - 1]
