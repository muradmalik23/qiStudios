class_name PedestrianCrowdManager
extends Node3D
## GPU-Instanced Purdue Student Crowd Manager (Milestone M4A-2).
## Renders a bounded pool of sculpted procedural Purdue students via a single
## 5-surface MultiMeshInstance3D (5 draw calls total for 80 students) with
## zero-allocation Packed*Array SoA simulation buffers.
## Students stroll along verified non-grass campus plazas, malls, and raised
## sidewalks during calm states, sprint radially outward on gunshots, EMPs,
## or 2-star+ Academic Probation Heat, and shift ~30% into curfew-detained
## kneeling postures at 4-5 stars.

# ==============================================================================
# 1. Constants & Agent State Enum
# ==============================================================================
enum AgentState {
	WALK = 0,
	IDLE = 1,
	FLEE = 2,
	DETAINED = 3,
}

const DEFAULT_CROWD_COUNT: int = 80
const HARD_MAX_CROWD: int = 128
const CAMPUS_CLAMP_XZ: float = 392.0

const WALK_SPEED_MIN: float = 1.25
const WALK_SPEED_MAX: float = 1.55
const FLEE_SPEED_MIN: float = 5.4
const FLEE_SPEED_MAX: float = 6.4

const FOUNTAIN_CENTER := Vector2(35.0, -175.0)
const FOUNTAIN_EXCLUSION_R: float = 24.8
const BELL_TOWER_EXCLUSION_R: float = 12.0
const RECENT_SHOT_WINDOW_SEC: float = 8.0

# Purdue campus hoodie / jacket tint palette (multiplied with Surface 0 vertex AO).
const PURDUE_JACKET_COLORS: Array[Color] = [
	Color(0.81, 0.72, 0.57, 1.0),  # Old Gold (#CFB991)
	Color(0.15, 0.17, 0.22, 1.0),  # Obsidian (#1E222B)
	Color(0.27, 0.30, 0.36, 1.0),  # Charcoal (#3B414D)
	Color(0.20, 0.34, 0.45, 1.0),  # Slate Blue (#2C4D66)
	Color(0.50, 0.19, 0.17, 1.0),  # Brick Maroon (#782924)
	Color(0.84, 0.81, 0.75, 1.0),  # Cream (#DBD4C5)
]

# 12 synchronized landmark exclusion rects matching PropBuilder.gd.
const LANDMARK_EXCLUSIONS: Array[Rect2] = [
	Rect2(-287.0, -91.0, 80.0, 60.0),   # Lawson CS
	Rect2(183.0, -175.0, 69.0, 72.0),   # MSEE / Knoy / BIDC
	Rect2(85.0, 213.0, 156.0, 52.0),    # PMU / Stewart
	Rect2(-312.0, 300.0, 74.0, 48.0),   # Birck Nanotech
	Rect2(-330.0, 265.0, 20.0, 40.0),   # State St Checkpoint
	Rect2(122.0, -180.0, 46.0, 40.0),   # BHEE
	Rect2(-128.0, 120.0, 46.0, 50.0),   # MATH
	Rect2(-162.0, -78.0, 59.0, 46.0),   # Elliott Hall
	Rect2(-239.0, -312.0, 46.0, 52.0),  # Armory
	Rect2(357.0, 268.0, 16.0, 34.0),    # Wabash Barricade
	Rect2(72.0, 14.0, 66.0, 82.0),      # WALC
	Rect2(-60.0, -152.0, 70.0, 38.0),   # Hovde Hall
]

const MEMORIAL_MALL_GRASS := Rect2(-80.0, 55.0, 125.0, 130.0)

static var _math_geo_script: Script = null
static var _cached_student_mesh: ArrayMesh = null

# ==============================================================================
# 2. Public State Properties (Zero Method-Name Collisions)
# ==============================================================================
var panic_active: bool = false
var flee_active: bool = false
var crowd_state: StringName = &"calm"

# ==============================================================================
# 3. SoA Simulation Buffers & Scene Nodes
# ==============================================================================
var _mmi: MultiMeshInstance3D = null
var _crowd_count: int = DEFAULT_CROWD_COUNT
var _zones: Array[Dictionary] = []

var _positions := PackedVector3Array()
var _velocities := PackedVector3Array()
var _targets := PackedVector3Array()
var _yaws := PackedFloat32Array()
var _walk_speeds := PackedFloat32Array()
var _flee_speeds := PackedFloat32Array()
var _phases := PackedFloat32Array()
var _heights := PackedFloat32Array()
var _state_timers := PackedFloat32Array()
var _states := PackedInt32Array()
var _zone_ids := PackedInt32Array()
var _seed_angles := PackedFloat32Array()
var _ground_ys := PackedFloat32Array()
var _jacket_colors := PackedColorArray()
var _mm_buffer := PackedFloat32Array()

var _sim_clock_sec: float = 0.0
var _panic_timer: float = 0.0
var _current_heat_stars: int = 0
var _last_threat_origin: Vector3 = Vector3.ZERO
var _last_shot_time_sec: float = -100.0
var _initialized: bool = false
var _signals_connected: bool = false


# ==============================================================================
# 4. Lifecycle & EventBus Wiring
# ==============================================================================

func _enter_tree() -> void:
	if _initialized:
		_connect_event_bus()


func _ready() -> void:
	_ensure_initialized()
	_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return


func _physics_process(delta: float) -> void:
	step_simulation(delta)


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_build_walkable_zones()
	_ensure_multimesh_node()
	spawn_crowds()


func _connect_event_bus() -> void:
	if _signals_connected or not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	if bus.has_signal(&"weapon_fired") and not bus.is_connected(&"weapon_fired", _on_weapon_fired):
		bus.connect(&"weapon_fired", _on_weapon_fired)
	if bus.has_signal(&"emp_detonated") and not bus.is_connected(&"emp_detonated", _on_emp_detonated):
		bus.connect(&"emp_detonated", _on_emp_detonated)
	if bus.has_signal(&"heat_level_changed") and not bus.is_connected(&"heat_level_changed", _on_heat_level_changed):
		bus.connect(&"heat_level_changed", _on_heat_level_changed)
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and "heat_stars" in gs:
		var init_stars: int = int(gs.get("heat_stars"))
		if init_stars > 0:
			_on_heat_level_changed(init_stars, 0.0)
		elif _current_heat_stars > 0:
			_current_heat_stars = 0
			if panic_active:
				calm_crowds()
	_signals_connected = true


func _disconnect_event_bus() -> void:
	if not _signals_connected:
		return
	var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
	if bus != null:
		if bus.has_signal(&"weapon_fired") and bus.is_connected(&"weapon_fired", _on_weapon_fired):
			bus.disconnect(&"weapon_fired", _on_weapon_fired)
		if bus.has_signal(&"emp_detonated") and bus.is_connected(&"emp_detonated", _on_emp_detonated):
			bus.disconnect(&"emp_detonated", _on_emp_detonated)
		if bus.has_signal(&"heat_level_changed") and bus.is_connected(&"heat_level_changed", _on_heat_level_changed):
			bus.disconnect(&"heat_level_changed", _on_heat_level_changed)
	_signals_connected = false


# ==============================================================================
# 5. Public API
# ==============================================================================

func spawn_crowds() -> void:
	if not _initialized:
		_ensure_initialized()
		return
	_ensure_multimesh_node()
	var n: int = clampi(_crowd_count, 0, HARD_MAX_CROWD)
	_crowd_count = n
	_resize_soa(n)

	panic_active = false
	flee_active = false
	crowd_state = &"calm"
	_panic_timer = 0.0

	var mm: MultiMesh = _mmi.multimesh
	mm.instance_count = n
	if n == 0:
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = 18692026

	var zone_assignments: PackedInt32Array = _build_zone_assignments(n)
	for i: int in range(n):
		var z_id: int = zone_assignments[i]
		_zone_ids[i] = z_id
		var spawn_pt: Vector3 = _sample_point_in_zone(z_id, i, rng)
		var target_pt: Vector3 = _sample_target_in_zone(z_id, spawn_pt, rng)
		var to_t: Vector3 = target_pt - spawn_pt
		to_t.y = 0.0
		var walk_spd: float = rng.randf_range(WALK_SPEED_MIN, WALK_SPEED_MAX)
		var flee_spd: float = rng.randf_range(FLEE_SPEED_MIN, FLEE_SPEED_MAX)
		var dir: Vector3 = to_t.normalized() if to_t.length_squared() > 1e-4 else Vector3(cos(float(i)), 0.0, sin(float(i)))

		_positions[i] = spawn_pt
		_targets[i] = target_pt
		_velocities[i] = dir * walk_spd
		_yaws[i] = atan2(-dir.x, -dir.z)
		_walk_speeds[i] = walk_spd
		_flee_speeds[i] = flee_spd
		_phases[i] = rng.randf_range(0.0, TAU)
		_heights[i] = rng.randf_range(0.94, 1.07)
		_state_timers[i] = 0.0
		_states[i] = AgentState.WALK
		_seed_angles[i] = fposmod(float(i) * 2.3999632 + 0.31, TAU)
		_ground_ys[i] = spawn_pt.y

		var jacket_col: Color = PURDUE_JACKET_COLORS[i % PURDUE_JACKET_COLORS.size()]
		_jacket_colors[i] = jacket_col
		mm.set_instance_color(i, jacket_col)

	_update_multimesh_transforms()


func get_crowd_count() -> int:
	return _crowd_count


func set_crowd_count(count: int) -> void:
	var clamped: int = clampi(count, 0, HARD_MAX_CROWD)
	if clamped == _crowd_count and _initialized:
		return
	_crowd_count = clamped
	if _initialized:
		spawn_crowds()


func get_panic_state() -> StringName:
	return crowd_state


func get_crowd_state() -> StringName:
	return crowd_state


func is_fleeing() -> bool:
	return flee_active


func is_panicking() -> bool:
	return panic_active


func is_panic_active() -> bool:
	return panic_active


func is_crowd_panicking() -> bool:
	return panic_active


func get_detained_count() -> int:
	var total: int = 0
	for i: int in range(_crowd_count):
		if _states[i] == AgentState.DETAINED:
			total += 1
	return total


func get_pedestrian_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	out.resize(_crowd_count)
	for i: int in range(_crowd_count):
		out[i] = _positions[i]
	return out


func get_crowd_positions() -> Array[Vector3]:
	return get_pedestrian_positions()


func trigger_panic(origin: Vector3, radius: float = 40.0) -> void:
	if not _initialized:
		_ensure_initialized()
	if _crowd_count <= 0:
		return
	if not origin.is_finite() or not is_finite(radius) or radius <= 0.0:
		return

	_last_threat_origin = origin
	_last_shot_time_sec = _sim_clock_sec
	_panic_timer = maxf(_panic_timer, 12.0)
	panic_active = true
	flee_active = true
	crowd_state = &"panic_detained" if _current_heat_stars >= 4 else &"fleeing"

	var r_sq: float = radius * radius
	var campus_wide: bool = radius >= 600.0
	for i: int in range(_crowd_count):
		var pos: Vector3 = _positions[i]
		var dx: float = pos.x - origin.x
		var dz: float = pos.z - origin.z
		var dist_sq: float = dx * dx + dz * dz
		if campus_wide or dist_sq <= r_sq:
			if _current_heat_stars >= 4 and (i % 10) < 3:
				_states[i] = AgentState.DETAINED
				_velocities[i] = Vector3.ZERO
				_state_timers[i] = 16.0
			else:
				var flee_dir: Vector3 = _compute_safe_flee_dir(i, pos, origin)
				_states[i] = AgentState.FLEE
				_velocities[i] = flee_dir * _flee_speeds[i]
				_yaws[i] = atan2(-flee_dir.x, -flee_dir.z)
				_state_timers[i] = 12.0


func calm_crowds() -> void:
	if not _initialized:
		_ensure_initialized()
	panic_active = false
	flee_active = false
	crowd_state = &"calm"
	_panic_timer = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4201 + int(_sim_clock_sec * 10.0)
	for i: int in range(_crowd_count):
		_states[i] = AgentState.WALK
		_state_timers[i] = 0.0
		var z_id: int = _zone_ids[i]
		var cur_p: Vector3 = _positions[i]
		var next_t: Vector3 = (
			_nearest_grass_exit(cur_p, _ground_ys[i])
			if MEMORIAL_MALL_GRASS.has_point(Vector2(cur_p.x, cur_p.z))
			else _sample_target_in_zone(z_id, cur_p, rng)
		)
		_targets[i] = next_t
		var dir: Vector3 = next_t - _positions[i]
		dir.y = 0.0
		dir = dir.normalized() if dir.length_squared() > 1e-4 else Vector3(cos(_seed_angles[i]), 0.0, sin(_seed_angles[i]))
		_velocities[i] = dir * _walk_speeds[i]
		_yaws[i] = atan2(-dir.x, -dir.z)
	_update_multimesh_transforms()


func step_simulation(delta: float) -> void:
	if not _initialized:
		_ensure_initialized()
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_sim_clock_sec += dt

	if _crowd_count == 0:
		return

	if panic_active and _current_heat_stars <= 0:
		_panic_timer -= dt
		if _panic_timer <= 0.0:
			calm_crowds()
			return

	var any_fleeing: bool = false
	var any_detained: bool = false

	for i: int in range(_crowd_count):
		var st: int = _states[i]
		var pos: Vector3 = _positions[i]
		if not pos.is_finite():
			pos = Vector3(65.0, 0.020, 10.0)

		if st == AgentState.DETAINED:
			any_detained = true
			_velocities[i] = Vector3.ZERO
			_phases[i] = fposmod(_phases[i] + dt * 2.4, TAU)
			continue

		if st == AgentState.FLEE:
			any_fleeing = true
			var flee_dir: Vector3 = _compute_safe_flee_dir(i, pos, _last_threat_origin)
			var spd: float = _flee_speeds[i]
			var step_vec: Vector3 = flee_dir * (spd * dt)
			var next_pos: Vector3 = _resolve_move_with_obstacles(pos, step_vec, false, _velocities[i])
			# Transition smoothly onto plaza/ground level when sprinting off raised sidewalks.
			var target_y: float = _resolve_ground_y(next_pos, _ground_ys[i], true)
			next_pos.y = move_toward(pos.y, target_y, 2.5 * dt)
			var actual_delta: Vector3 = next_pos - pos
			actual_delta.y = 0.0
			if actual_delta.length_squared() > 1e-8:
				var move_dir: Vector3 = actual_delta.normalized()
				_velocities[i] = move_dir * spd
				_yaws[i] = atan2(-move_dir.x, -move_dir.z)
			else:
				_velocities[i] = flee_dir * spd
				_yaws[i] = atan2(-flee_dir.x, -flee_dir.z)
			_positions[i] = next_pos
			_phases[i] = fposmod(_phases[i] + dt * (spd * 2.15), TAU)
			continue

		# AgentState.WALK (calm campus stroll within assigned walkway zone).
		var target: Vector3 = _targets[i]
		var to_t: Vector3 = target - pos
		to_t.y = 0.0
		var dist_sq: float = to_t.length_squared()
		if dist_sq < 1.0:
			target = _pick_next_deterministic_target(_zone_ids[i], i, pos)
			_targets[i] = target
			to_t = target - pos
			to_t.y = 0.0
			dist_sq = to_t.length_squared()

		var walk_dir: Vector3 = to_t.normalized() if dist_sq > 1e-4 else Vector3(cos(_seed_angles[i]), 0.0, sin(_seed_angles[i]))
		var walk_spd: float = _walk_speeds[i]
		var step_len: float = walk_spd * dt
		var step_walk: Vector3 = walk_dir * step_len
		var next_walk: Vector3 = _resolve_move_with_obstacles(pos, step_walk, true, _velocities[i])
		var actual_walk := Vector2(next_walk.x - pos.x, next_walk.z - pos.z)
		var forward_prog: float = actual_walk.x * walk_dir.x + actual_walk.y * walk_dir.z
		if actual_walk.length_squared() < 0.04 * step_len * step_len or forward_prog < 0.05 * step_len:
			_targets[i] = _compute_obstacle_detour_target(pos, walk_dir, _ground_ys[i], i)
		elif actual_walk.length_squared() > 1e-8:
			walk_dir = Vector3(actual_walk.x, 0.0, actual_walk.y).normalized()
		next_walk.y = _ground_ys[i]
		_positions[i] = next_walk
		_velocities[i] = walk_dir * walk_spd
		_yaws[i] = atan2(-walk_dir.x, -walk_dir.z)
		_phases[i] = fposmod(_phases[i] + dt * (walk_spd * 3.1), TAU)

	if any_detained:
		panic_active = true
		flee_active = true
		crowd_state = &"panic_detained"
	elif any_fleeing:
		panic_active = true
		flee_active = true
		crowd_state = &"fleeing"
	elif _current_heat_stars <= 0:
		panic_active = false
		flee_active = false
		crowd_state = &"calm"

	_update_multimesh_transforms()


# ==============================================================================
# 6. EventBus Signal Handlers
# ==============================================================================

func _on_weapon_fired(_weapon_id: StringName, muzzle_pos: Vector3, _mag: int, _res: int) -> void:
	if not muzzle_pos.is_finite():
		return
	trigger_panic(muzzle_pos, 65.0)


func _on_emp_detonated(world_pos: Vector3, radius: float) -> void:
	if not world_pos.is_finite() or not is_finite(radius) or radius <= 0.0:
		return
	trigger_panic(world_pos, maxf(radius * 2.0, 55.0))


func _on_heat_level_changed(stars: int, heat_score: float) -> void:
	_current_heat_stars = clampi(stars, 0, 5)
	if _current_heat_stars <= 0:
		# Only calm crowds when Heat actually reaches clear (0.0), not on residual 0-star decay ticks.
		if is_finite(heat_score) and heat_score <= 0.001:
			calm_crowds()
		return
	if _crowd_count <= 0:
		panic_active = false
		flee_active = false
		crowd_state = &"calm"
		_panic_timer = 0.0
		return

	var threat: Vector3 = _resolve_heat_threat_origin()
	_last_threat_origin = threat
	panic_active = true
	flee_active = true

	if _current_heat_stars == 1:
		crowd_state = &"fleeing"
		_panic_timer = 12.0
		# Localized panic around threat origin (radius 90m, or campus-wide if sparse).
		var affected: int = 0
		for i: int in range(_crowd_count):
			if _positions[i].distance_squared_to(threat) <= 90.0 * 90.0:
				var fdir: Vector3 = _compute_safe_flee_dir(i, _positions[i], threat)
				_states[i] = AgentState.FLEE
				_velocities[i] = fdir * _flee_speeds[i]
				_yaws[i] = atan2(-fdir.x, -fdir.z)
				affected += 1
		if affected == 0:
			for i: int in range(_crowd_count):
				var fdir: Vector3 = _compute_safe_flee_dir(i, _positions[i], threat)
				_states[i] = AgentState.FLEE
				_velocities[i] = fdir * _flee_speeds[i]
				_yaws[i] = atan2(-fdir.x, -fdir.z)
	elif _current_heat_stars < 4:
		# Campus-wide flee radially outward from threat / centroid.
		crowd_state = &"fleeing"
		_panic_timer = 15.0
		for i: int in range(_crowd_count):
			var fdir: Vector3 = _compute_safe_flee_dir(i, _positions[i], threat)
			_states[i] = AgentState.FLEE
			_velocities[i] = fdir * _flee_speeds[i]
			_yaws[i] = atan2(-fdir.x, -fdir.z)
	else:
		# 4-5 Star Curfew Lockdown: ~30% detained kneeling, ~70% sprinting outward.
		crowd_state = &"panic_detained"
		_panic_timer = 20.0
		for i: int in range(_crowd_count):
			if (i % 10) < 3:
				_states[i] = AgentState.DETAINED
				_velocities[i] = Vector3.ZERO
			else:
				var fdir: Vector3 = _compute_safe_flee_dir(i, _positions[i], threat)
				_states[i] = AgentState.FLEE
				_velocities[i] = fdir * _flee_speeds[i]
				_yaws[i] = atan2(-fdir.x, -fdir.z)

	_update_multimesh_transforms()


# ==============================================================================
# 7. Walkable Zones, Obstacle Avoidance & Kinematics Helpers
# ==============================================================================

func _build_walkable_zones() -> void:
	# Strictly off roads, off buildings, off Fountain (r >= 25m), off Bell Tower (r >= 15m),
	# and strictly outside Memorial Mall grass [-80, 45] x [55, 185].
	_zones = [
		{"name": &"bell_tower_ring", "type": "ring", "cx": 0.0, "cz": 0.0, "r_min": 18.0, "r_max": 38.0, "y": 0.025, "weight": 8},
		{"name": &"hello_walk", "type": "rect", "x0": -72.0, "x1": 54.0, "z0": 46.8, "z1": 53.2, "y": 0.020, "weight": 8},
		{"name": &"centennial_north", "type": "rect", "x0": 60.5, "x1": 69.5, "z0": -98.0, "z1": -18.0, "y": 0.020, "weight": 2},
		{"name": &"centennial_south", "type": "rect", "x0": 60.5, "x1": 69.5, "z0": 110.0, "z1": 172.0, "y": 0.020, "weight": 2},
		{"name": &"centennial_mid", "type": "rect", "x0": 60.5, "x1": 69.5, "z0": -10.0, "z1": 102.0, "y": 0.020, "weight": 8},
		{"name": &"mem_mall_west", "type": "rect", "x0": -81.6, "x1": -80.4, "z0": 58.0, "z1": 182.0, "y": 0.020, "weight": 6},
		{"name": &"mem_mall_east", "type": "rect", "x0": 45.8, "x1": 48.2, "z0": 58.0, "z1": 182.0, "y": 0.020, "weight": 6},
		{"name": &"mem_mall_south", "type": "rect", "x0": -78.0, "x1": 44.0, "z0": 185.8, "z1": 188.2, "y": 0.020, "weight": 6},
		{"name": &"eng_mall_north", "type": "rect", "x0": -6.0, "x1": 81.0, "z0": -236.0, "z1": -204.0, "y": 0.020, "weight": 8},
		{"name": &"eng_mall_south", "type": "rect", "x0": 14.0, "x1": 81.0, "z0": -145.0, "z1": -114.0, "y": 0.020, "weight": 8},
		{"name": &"pmu_north_plaza", "type": "rect", "x0": 88.0, "x1": 226.0, "z0": 192.0, "z1": 208.0, "y": 0.000, "weight": 8},
		{"name": &"state_st_sidewalks", "type": "sidewalk_x", "x0": -166.0, "x1": 246.0, "za": 274.4, "zb": 295.6, "y": 0.120, "weight": 6},
		{"name": &"univ_st_sidewalk", "type": "rect", "x0": -177.2, "x1": -175.6, "z0": -240.0, "z1": 260.0, "y": 0.120, "weight": 4},
	]


func _build_zone_assignments(n: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(n)
	var cursor: int = 0
	for z_i: int in range(_zones.size()):
		var w: int = int(_zones[z_i]["weight"])
		for _k: int in range(w):
			if cursor >= n:
				return out
			out[cursor] = z_i
			cursor += 1
	while cursor < n:
		out[cursor] = cursor % _zones.size()
		cursor += 1
	return out


func _sample_point_in_zone(zone_idx: int, agent_idx: int, rng: RandomNumberGenerator) -> Vector3:
	var z: Dictionary = _zones[clampi(zone_idx, 0, _zones.size() - 1)]
	var ztype: String = str(z["type"])
	var y: float = float(z["y"])
	for _attempt: int in range(16):
		var pt: Vector3
		if ztype == "ring":
			var ang: float = (TAU * float(agent_idx % 8) / 8.0) + rng.randf_range(-0.18, 0.18)
			var rad: float = rng.randf_range(float(z["r_min"]), float(z["r_max"]))
			pt = Vector3(float(z["cx"]) + cos(ang) * rad, y, float(z["cz"]) + sin(ang) * rad)
		elif ztype == "sidewalk_x":
			var x: float = rng.randf_range(float(z["x0"]), float(z["x1"]))
			var zv: float = float(z["za"]) if (agent_idx % 2 == 0) else float(z["zb"])
			pt = Vector3(x, y, zv)
		else:
			var x: float = rng.randf_range(float(z["x0"]), float(z["x1"]))
			var zv: float = rng.randf_range(float(z["z0"]), float(z["z1"]))
			pt = Vector3(x, y, zv)
		if not _is_point_blocked(pt, true):
			return pt
	return Vector3(65.0, 0.020, 20.0 + float(agent_idx % 10) * 3.0)


func _sample_target_in_zone(zone_idx: int, current_pos: Vector3, rng: RandomNumberGenerator) -> Vector3:
	var z: Dictionary = _zones[clampi(zone_idx, 0, _zones.size() - 1)]
	var ztype: String = str(z["type"])
	var y: float = float(z["y"])
	for _attempt: int in range(10):
		var pt: Vector3
		if ztype == "ring":
			var cur_ang: float = atan2(current_pos.z - float(z["cz"]), current_pos.x - float(z["cx"]))
			var next_ang: float = cur_ang + rng.randf_range(0.55, 1.35)
			var rad: float = rng.randf_range(float(z["r_min"]), float(z["r_max"]))
			pt = Vector3(float(z["cx"]) + cos(next_ang) * rad, y, float(z["cz"]) + sin(next_ang) * rad)
		elif ztype == "sidewalk_x":
			var x: float = rng.randf_range(float(z["x0"]), float(z["x1"]))
			var za: float = float(z["za"])
			var zb: float = float(z["zb"])
			var sidewalk_z: float = za if absf(current_pos.z - za) <= absf(current_pos.z - zb) else zb
			pt = Vector3(x, y, sidewalk_z)
		else:
			var x: float = rng.randf_range(float(z["x0"]), float(z["x1"]))
			var zv: float = rng.randf_range(float(z["z0"]), float(z["z1"]))
			pt = Vector3(x, y, zv)
		if pt.distance_squared_to(current_pos) >= 25.0 and not _is_point_blocked(pt, true):
			return pt
	return current_pos + Vector3(8.0, 0.0, 0.0)


func _pick_next_deterministic_target(zone_idx: int, agent_idx: int, current_pos: Vector3) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001 + agent_idx * 97 + int(_sim_clock_sec * 13.0)
	return _sample_target_in_zone(zone_idx, current_pos, rng)


func _is_point_blocked(pt: Vector3, forbid_grass: bool) -> bool:
	var p2 := Vector2(pt.x, pt.z)
	if absf(pt.x) > CAMPUS_CLAMP_XZ or absf(pt.z) > CAMPUS_CLAMP_XZ:
		return true
	if p2.distance_squared_to(FOUNTAIN_CENTER) < FOUNTAIN_EXCLUSION_R * FOUNTAIN_EXCLUSION_R:
		return true
	if p2.length_squared() < BELL_TOWER_EXCLUSION_R * BELL_TOWER_EXCLUSION_R:
		return true
	if forbid_grass and MEMORIAL_MALL_GRASS.has_point(p2):
		return true
	for rect: Rect2 in LANDMARK_EXCLUSIONS:
		if rect.has_point(p2):
			return true
	return false


func _resolve_move_with_obstacles(
	pos: Vector3,
	delta_xz: Vector3,
	forbid_grass: bool,
	prefer_dir: Vector3 = Vector3.ZERO
) -> Vector3:
	var enforce_grass: bool = forbid_grass and not MEMORIAL_MALL_GRASS.has_point(Vector2(pos.x, pos.z))
	var cand := Vector3(
		clampf(pos.x + delta_xz.x, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ),
		pos.y,
		clampf(pos.z + delta_xz.z, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
	)
	if not _is_point_blocked(cand, enforce_grass):
		return cand

	var step_len: float = sqrt(delta_xz.x * delta_xz.x + delta_xz.z * delta_xz.z)
	if step_len <= 1e-6:
		return pos

	# 1. Exact circle-rim tangent glide for Engineering Fountain & Bell Tower.
	# Eliminates stateless +-90 deg ping-pong oscillation in both WALK and FLEE.
	var cand2 := Vector2(cand.x, cand.z)
	var hit_circle: bool = false
	var circle_center := Vector2.ZERO
	if cand2.distance_squared_to(FOUNTAIN_CENTER) < FOUNTAIN_EXCLUSION_R * FOUNTAIN_EXCLUSION_R:
		hit_circle = true
		circle_center = FOUNTAIN_CENTER
	elif cand2.length_squared() < BELL_TOWER_EXCLUSION_R * BELL_TOWER_EXCLUSION_R:
		hit_circle = true
		circle_center = Vector2.ZERO
	if hit_circle:
		var rad := Vector2(pos.x - circle_center.x, pos.z - circle_center.y)
		if rad.length_squared() > 1e-6:
			var n: Vector2 = rad.normalized()
			var t1 := Vector2(-n.y, n.x)
			var d_dot: float = delta_xz.x * t1.x + delta_xz.z * t1.y
			var sgn: float = 1.0
			if absf(d_dot) > 0.05 * step_len:
				sgn = 1.0 if d_dot > 0.0 else -1.0
			else:
				var p_dot: float = prefer_dir.x * t1.x + prefer_dir.z * t1.y
				if absf(p_dot) > 1e-4:
					sgn = 1.0 if p_dot > 0.0 else -1.0
			for side_mult: float in [sgn, -sgn]:
				var tdir: Vector2 = (t1 * side_mult + n * 0.01).normalized()
				var tan_c := Vector3(
					clampf(pos.x + tdir.x * step_len, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ),
					pos.y,
					clampf(pos.z + tdir.y * step_len, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
				)
				if not _is_point_blocked(tan_c, enforce_grass):
					return tan_c

	# 2. Axis-aligned wall/grass slide when projection keeps meaningful speed (>= 20% step_len)
	# and does not immediately reverse an active corner-escape heading.
	var pref_len: float = sqrt(prefer_dir.x * prefer_dir.x + prefer_dir.z * prefer_dir.z)
	var min_slide: float = 0.20 * step_len
	var cand_x := Vector3(cand.x, pos.y, pos.z)
	var cand_z := Vector3(pos.x, pos.y, cand.z)
	var rev_x: bool = pref_len > 1e-4 and prefer_dir.x * delta_xz.x < -0.25 * pref_len * absf(delta_xz.x)
	var rev_z: bool = pref_len > 1e-4 and prefer_dir.z * delta_xz.z < -0.25 * pref_len * absf(delta_xz.z)
	var ok_x: bool = not rev_x and absf(cand_x.x - pos.x) >= min_slide and not _is_point_blocked(cand_x, enforce_grass)
	var ok_z: bool = not rev_z and absf(cand_z.z - pos.z) >= min_slide and not _is_point_blocked(cand_z, enforce_grass)
	if ok_x and ok_z:
		return cand_x if absf(cand_x.x - pos.x) >= absf(cand_z.z - pos.z) else cand_z
	if ok_x:
		return cand_x
	if ok_z:
		return cand_z

	# 3. Full-speed cardinal slide along flat walls / concave corners with heading continuity.
	if absf(delta_xz.z) >= absf(delta_xz.x):
		var sx: float = 1.0
		if pref_len > 1e-4 and absf(prefer_dir.x) > 0.25 * pref_len:
			sx = 1.0 if prefer_dir.x > 0.0 else -1.0
		elif absf(delta_xz.x) > 1e-5:
			sx = 1.0 if delta_xz.x > 0.0 else -1.0
		for sign_x: float in [sx, -sx]:
			var slide_x := Vector3(clampf(pos.x + sign_x * step_len, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ), pos.y, pos.z)
			if absf(slide_x.x - pos.x) > 1e-6 and not _is_point_blocked(slide_x, enforce_grass):
				return slide_x
	else:
		var sz: float = 1.0
		if pref_len > 1e-4 and absf(prefer_dir.z) > 0.25 * pref_len:
			sz = 1.0 if prefer_dir.z > 0.0 else -1.0
		elif absf(delta_xz.z) > 1e-5:
			sz = 1.0 if delta_xz.z > 0.0 else -1.0
		for sign_z: float in [sz, -sz]:
			var slide_z := Vector3(pos.x, pos.y, clampf(pos.z + sign_z * step_len, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ))
			if absf(slide_z.z - pos.z) > 1e-6 and not _is_point_blocked(slide_z, enforce_grass):
				return slide_z

	# 4. Heading-continuous +-90 deg tangent fallback (tight corners / dual-axis blocks).
	var tan_a := Vector3(
		clampf(pos.x - delta_xz.z, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ),
		pos.y,
		clampf(pos.z + delta_xz.x, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
	)
	var tan_b := Vector3(
		clampf(pos.x + delta_xz.z, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ),
		pos.y,
		clampf(pos.z - delta_xz.x, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
	)
	var pref_a: float = prefer_dir.x * (-delta_xz.z) + prefer_dir.z * delta_xz.x
	var first_tan: Vector3 = tan_b if pref_a < -1e-4 else tan_a
	var second_tan: Vector3 = tan_a if pref_a < -1e-4 else tan_b
	if not _is_point_blocked(first_tan, enforce_grass):
		return first_tan
	if not _is_point_blocked(second_tan, enforce_grass):
		return second_tan
	return pos


func _nearest_grass_exit(pos: Vector3, ground_y: float) -> Vector3:
	var x_min: float = MEMORIAL_MALL_GRASS.position.x
	var x_max: float = x_min + MEMORIAL_MALL_GRASS.size.x
	var z_min: float = MEMORIAL_MALL_GRASS.position.y
	var z_max: float = z_min + MEMORIAL_MALL_GRASS.size.y
	var d_west: float = pos.x - x_min
	var d_east: float = x_max - pos.x
	var d_north: float = pos.z - z_min
	var d_south: float = z_max - pos.z
	var best: float = d_west
	var exit_pt := Vector3(x_min - 1.2, ground_y, pos.z)
	if d_east < best:
		best = d_east
		exit_pt = Vector3(x_max + 1.5, ground_y, pos.z)
	if d_north < best:
		best = d_north
		exit_pt = Vector3(pos.x, ground_y, z_min - 2.0)
	if d_south < best:
		exit_pt = Vector3(pos.x, ground_y, z_max + 1.5)
	return exit_pt


func _compute_obstacle_detour_target(pos: Vector3, walk_dir: Vector3, ground_y: float, agent_idx: int) -> Vector3:
	if MEMORIAL_MALL_GRASS.has_point(Vector2(pos.x, pos.z)):
		return _nearest_grass_exit(pos, ground_y)
	var side: float = 1.0 if (agent_idx % 2 == 0) else -1.0
	var z_pref: float = (1.0 if walk_dir.z >= 0.0 else -1.0) if absf(walk_dir.z) > 1e-3 else side
	var x_pref: float = (1.0 if walk_dir.x >= 0.0 else -1.0) if absf(walk_dir.x) > 1e-3 else side
	for k: int in range(7):
		var tdir: Vector3
		if k == 0:
			tdir = Vector3(-walk_dir.z * side, 0.0, walk_dir.x * side)
		elif k == 1:
			tdir = Vector3(walk_dir.z * side, 0.0, -walk_dir.x * side)
		elif k == 2:
			tdir = Vector3(-walk_dir.x, 0.0, -walk_dir.z)
		elif k == 3:
			tdir = Vector3(0.0, 0.0, z_pref)
		elif k == 4:
			tdir = Vector3(0.0, 0.0, -z_pref)
		elif k == 5:
			tdir = Vector3(x_pref, 0.0, 0.0)
		else:
			tdir = Vector3(-x_pref, 0.0, 0.0)
		for dist: float in [24.0, 12.0, 6.0]:
			var cand := Vector3(
				clampf(pos.x + tdir.x * dist, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ),
				ground_y,
				clampf(pos.z + tdir.z * dist, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
			)
			if cand.distance_squared_to(pos) < 4.0:
				continue
			var clear: bool = true
			for frac_d: float in [0.5, 2.0, dist * 0.5, dist]:
				var probe := Vector3(
					clampf(pos.x + tdir.x * frac_d, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ),
					ground_y,
					clampf(pos.z + tdir.z * frac_d, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
				)
				if _is_point_blocked(probe, true):
					clear = false
					break
			if clear:
				return cand
	return _pick_next_deterministic_target(_zone_ids[agent_idx], agent_idx, pos)


func _resolve_ground_y(pos: Vector3, home_y: float, is_fleeing_agent: bool) -> float:
	if not is_fleeing_agent:
		return home_y
	if absf(pos.z - 274.4) < 1.5 or absf(pos.z - 295.6) < 1.5 or absf(pos.x + 176.4) < 1.5:
		return 0.120
	return 0.020


func _compute_crowd_centroid() -> Vector3:
	if _crowd_count == 0:
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for i: int in range(_crowd_count):
		sum += _positions[i]
	return sum / float(_crowd_count)


func _resolve_heat_threat_origin() -> Vector3:
	if (_sim_clock_sec - _last_shot_time_sec) <= RECENT_SHOT_WINDOW_SEC and _last_threat_origin.is_finite():
		return _last_threat_origin
	return _compute_crowd_centroid()


func _compute_safe_flee_dir(agent_idx: int, pos: Vector3, origin: Vector3) -> Vector3:
	var away := Vector3(pos.x - origin.x, 0.0, pos.z - origin.z)
	if away.length_squared() < 1e-4:
		var ang: float = _seed_angles[agent_idx]
		return Vector3(cos(ang), 0.0, sin(ang))
	return away.normalized()


func _resize_soa(n: int) -> void:
	_positions.resize(n)
	_velocities.resize(n)
	_targets.resize(n)
	_yaws.resize(n)
	_walk_speeds.resize(n)
	_flee_speeds.resize(n)
	_phases.resize(n)
	_heights.resize(n)
	_state_timers.resize(n)
	_states.resize(n)
	_zone_ids.resize(n)
	_seed_angles.resize(n)
	_ground_ys.resize(n)
	_jacket_colors.resize(n)
	_mm_buffer.resize(n * 16)


# ==============================================================================
# 8. MultiMesh Transform Commit & 5-Surface Sculpted Student Humanoid Rig
# ==============================================================================

func _ensure_multimesh_node() -> void:
	if _mmi != null and is_instance_valid(_mmi):
		return
	var existing: Node = get_node_or_null("StudentCrowdMultiMesh")
	if existing is MultiMeshInstance3D:
		_mmi = existing as MultiMeshInstance3D
	else:
		_mmi = MultiMeshInstance3D.new()
		_mmi.name = "StudentCrowdMultiMesh"
		_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(_mmi)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _get_or_build_student_mesh()
	mm.instance_count = clampi(_crowd_count, 0, HARD_MAX_CROWD)
	_mmi.multimesh = mm


func _update_multimesh_transforms() -> void:
	if _mmi == null or not is_instance_valid(_mmi) or _mmi.multimesh == null:
		return
	var mm: MultiMesh = _mmi.multimesh
	var count: int = mini(_crowd_count, mm.instance_count)
	if _mm_buffer.size() != count * 16:
		_mm_buffer.resize(count * 16)
	for i: int in range(count):
		var pos: Vector3 = _positions[i]
		var yaw: float = _yaws[i]
		var phase: float = _phases[i]
		var h: float = _heights[i]
		var st: int = _states[i]

		var y_bob: float = 0.0
		var pitch: float = 0.0
		var roll: float = 0.0
		var scale_v := Vector3(1.0, h, 1.0)

		if st == AgentState.FLEE:
			y_bob = absf(sin(phase)) * 0.090
			pitch = -0.20
			roll = sin(phase) * 0.095
		elif st == AgentState.DETAINED:
			y_bob = 0.0
			pitch = 0.18 + sin(phase) * 0.025
			roll = sin(phase * 1.3) * 0.020
			scale_v = Vector3(1.06, h * 0.64, 1.06)
		else:
			y_bob = absf(sin(phase)) * 0.045
			pitch = -0.04
			roll = sin(phase) * 0.045

		var b: Basis = Basis.from_euler(Vector3(pitch, yaw, roll))
		b = b.scaled(scale_v)
		var orig := Vector3(pos.x, pos.y + y_bob, pos.z)
		var xf := Transform3D(b, orig)
		if xf.is_finite():
			mm.set_instance_transform(i, xf)
			var base_f: int = i * 16
			_mm_buffer[base_f + 0] = b.x.x
			_mm_buffer[base_f + 1] = b.y.x
			_mm_buffer[base_f + 2] = b.z.x
			_mm_buffer[base_f + 3] = orig.x
			_mm_buffer[base_f + 4] = b.x.y
			_mm_buffer[base_f + 5] = b.y.y
			_mm_buffer[base_f + 6] = b.z.y
			_mm_buffer[base_f + 7] = orig.y
			_mm_buffer[base_f + 8] = b.x.z
			_mm_buffer[base_f + 9] = b.y.z
			_mm_buffer[base_f + 10] = b.z.z
			_mm_buffer[base_f + 11] = orig.z
			var col: Color = _jacket_colors[i]
			_mm_buffer[base_f + 12] = col.r
			_mm_buffer[base_f + 13] = col.g
			_mm_buffer[base_f + 14] = col.b
			_mm_buffer[base_f + 15] = col.a
	if count > 0:
		mm.buffer = _mm_buffer


static func _math_geo() -> Script:
	if _math_geo_script == null and ResourceLoader.exists("res://core/MathGeo.gd"):
		var res: Resource = ResourceLoader.load("res://core/MathGeo.gd")
		if res is Script:
			_math_geo_script = res as Script
	return _math_geo_script


func _get_or_build_student_mesh() -> ArrayMesh:
	if _cached_student_mesh != null:
		return _cached_student_mesh

	var builder := func() -> ArrayMesh:
		return _build_student_humanoid_mesh()

	if is_inside_tree():
		var reg: Node = get_node_or_null("/root/AssetRegistry")
		if reg != null and reg.has_method(&"get_mesh"):
			var reg_mesh: Variant = reg.call(&"get_mesh", &"pedestrian_student_rig", builder)
			if reg_mesh is ArrayMesh:
				_cached_student_mesh = reg_mesh as ArrayMesh
				return _cached_student_mesh

	_cached_student_mesh = builder.call()
	return _cached_student_mesh


func _build_student_humanoid_mesh() -> ArrayMesh:
	# 1.72m tall Purdue student facing -Z forward with soles resting at Y = 0.0.
	# Surface 0: Hoodie/Jacket (vertex_color_use_as_albedo = true -> per-instance Purdue tint!)
	# Surface 1: Trousers & Sneakers (vertex_color_use_as_albedo = false)
	# Surface 2: Head, Neck & Hands (vertex_color_use_as_albedo = false)
	# Surface 3: Hair Cap & Campus Backpack (vertex_color_use_as_albedo = false)
	# Surface 4: Old Gold Reflective Piping & Trim (vertex_color_use_as_albedo = false)
	var hoodie_buf: Dictionary = _new_buf()
	var pants_buf: Dictionary = _new_buf()
	var skin_buf: Dictionary = _new_buf()
	var pack_buf: Dictionary = _new_buf()
	var trim_buf: Dictionary = _new_buf()

	# Surface 0: Tapered hoodie torso, beveled shoulder yoke, hood collar, sleeves.
	_add_tapered_part(hoodie_buf, -0.17, 0.17, -0.21, 0.21, 0.80, 1.36, -0.11, 0.12, -0.12, 0.13, Color(0.92, 0.92, 0.92, 1.0))
	_add_tapered_part(hoodie_buf, -0.22, 0.22, -0.15, 0.15, 1.34, 1.41, -0.11, 0.13, -0.09, 0.11, Color(0.98, 0.98, 0.98, 1.0))
	# Relaxed folded hood on back of collar (+Z).
	_add_box_col(hoodie_buf, Vector3(-0.11, 1.34, 0.08), Vector3(0.11, 1.45, 0.19), Color(0.84, 0.84, 0.84, 1.0))
	# Left & right sleeves (natural mid-stride slight angle).
	_add_tapered_part(hoodie_buf, -0.27, -0.19, -0.25, -0.17, 0.86, 1.35, -0.07, 0.05, -0.06, 0.06, Color(0.88, 0.88, 0.88, 1.0))
	_add_tapered_part(hoodie_buf, 0.19, 0.27, 0.17, 0.25, 0.86, 1.35, -0.05, 0.07, -0.06, 0.06, Color(0.88, 0.88, 0.88, 1.0))

	# Surface 1: Trousers & Sneakers (soles touching Y = 0.0, toes pointing -Z).
	_add_tapered_part(pants_buf, -0.16, -0.02, -0.17, -0.01, 0.09, 0.82, -0.09, 0.07, -0.09, 0.10, Color.WHITE)
	_add_tapered_part(pants_buf, 0.02, 0.16, 0.01, 0.17, 0.09, 0.82, -0.07, 0.09, -0.09, 0.10, Color.WHITE)
	_add_box_col(pants_buf, Vector3(-0.16, 0.00, -0.17), Vector3(-0.02, 0.09, 0.08), Color.WHITE)
	_add_box_col(pants_buf, Vector3(0.02, 0.00, -0.15), Vector3(0.16, 0.09, 0.10), Color.WHITE)

	# Surface 2: Neck, octagonal sculpted head, and hands.
	_add_tapered_part(skin_buf, -0.055, 0.055, -0.050, 0.050, 1.38, 1.46, -0.055, 0.055, -0.050, 0.050, Color.WHITE)
	_add_tapered_part(skin_buf, -0.088, 0.088, -0.098, 0.098, 1.45, 1.56, -0.105, 0.095, -0.108, 0.102, Color.WHITE)
	_add_tapered_part(skin_buf, -0.098, 0.098, -0.082, 0.082, 1.56, 1.68, -0.108, 0.102, -0.092, 0.095, Color.WHITE)
	_add_box_col(skin_buf, Vector3(-0.26, 0.78, -0.06), Vector3(-0.19, 0.87, 0.03), Color.WHITE)
	_add_box_col(skin_buf, Vector3(0.19, 0.78, -0.03), Vector3(0.26, 0.87, 0.06), Color.WHITE)

	# Surface 3: Hair cap & sculpted Purdue engineering backpack (+Z).
	_add_tapered_part(pack_buf, -0.102, 0.102, -0.084, 0.084, 1.59, 1.72, -0.096, 0.112, -0.075, 0.095, Color.WHITE)
	_add_tapered_part(pack_buf, -0.15, 0.15, -0.13, 0.13, 0.88, 1.34, 0.12, 0.28, 0.12, 0.24, Color.WHITE)
	_add_box_col(pack_buf, Vector3(-0.16, 0.92, -0.13), Vector3(-0.11, 1.36, -0.10), Color.WHITE)
	_add_box_col(pack_buf, Vector3(0.11, 0.92, -0.13), Vector3(0.16, 1.36, -0.10), Color.WHITE)

	# Surface 4: Old Gold reflective backpack strip & sneaker trim.
	_add_box_col(trim_buf, Vector3(-0.13, 1.06, 0.26), Vector3(0.13, 1.13, 0.295), Color.WHITE)
	_add_box_col(trim_buf, Vector3(-0.165, 0.02, -0.175), Vector3(-0.015, 0.045, 0.085), Color.WHITE)
	_add_box_col(trim_buf, Vector3(0.015, 0.02, -0.155), Vector3(0.165, 0.045, 0.105), Color.WHITE)

	var mat_hoodie := StandardMaterial3D.new()
	mat_hoodie.vertex_color_use_as_albedo = true
	mat_hoodie.albedo_color = Color.WHITE
	mat_hoodie.roughness = 0.82
	mat_hoodie.metallic = 0.04

	var mat_pants := StandardMaterial3D.new()
	mat_pants.vertex_color_use_as_albedo = false
	mat_pants.albedo_color = Color(0.11, 0.13, 0.16, 1.0)
	mat_pants.roughness = 0.86

	var mat_skin := StandardMaterial3D.new()
	mat_skin.vertex_color_use_as_albedo = false
	mat_skin.albedo_color = Color(0.60, 0.50, 0.43, 1.0)
	mat_skin.roughness = 0.78

	var mat_pack := StandardMaterial3D.new()
	mat_pack.vertex_color_use_as_albedo = false
	mat_pack.albedo_color = Color(0.09, 0.10, 0.13, 1.0)
	mat_pack.roughness = 0.76

	var mat_trim := StandardMaterial3D.new()
	mat_trim.vertex_color_use_as_albedo = false
	mat_trim.albedo_color = Color(0.83, 0.69, 0.22, 1.0)
	mat_trim.metallic = 0.40
	mat_trim.roughness = 0.30

	var mesh := ArrayMesh.new()
	mesh = _commit_mesh(hoodie_buf, mesh, mat_hoodie)
	mesh = _commit_mesh(pants_buf, mesh, mat_pants)
	mesh = _commit_mesh(skin_buf, mesh, mat_skin)
	mesh = _commit_mesh(pack_buf, mesh, mat_pack)
	mesh = _commit_mesh(trim_buf, mesh, mat_trim)
	return mesh


static func _commit_mesh(buffers: Dictionary, existing: ArrayMesh, material: Material) -> ArrayMesh:
	var mg: Script = _math_geo()
	if mg != null:
		var built: Variant = mg.call(&"build_array_mesh", buffers, existing, material)
		if built is ArrayMesh:
			return built as ArrayMesh
	var mesh: ArrayMesh = existing if existing != null else ArrayMesh.new()
	var verts: PackedVector3Array = buffers.get("vertices", PackedVector3Array())
	var indices: PackedInt32Array = buffers.get("indices", PackedInt32Array())
	if verts.is_empty() or indices.size() < 3:
		return mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = buffers.get("normals", PackedVector3Array())
	arrays[Mesh.ARRAY_TEX_UV] = buffers.get("uvs", PackedVector2Array())
	arrays[Mesh.ARRAY_COLOR] = buffers.get("colors", PackedColorArray())
	arrays[Mesh.ARRAY_INDEX] = indices
	var sidx: int = mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(sidx, material)
	return mesh


func _new_buf() -> Dictionary:
	return {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"colors": PackedColorArray(),
		"indices": PackedInt32Array(),
	}


func _add_quad_col(
	buf: Dictionary,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	out_hint: Vector3,
	col: Color
) -> void:
	# Enforce Godot 4 CW outward winding: outward = (c - a).cross(b - a).
	var p0: Vector3 = a
	var p1: Vector3 = b
	var p2: Vector3 = c
	var p3: Vector3 = d
	var n: Vector3 = (p2 - p0).cross(p1 - p0)
	if n.dot(out_hint) < 0.0:
		p1 = d
		p3 = b
		n = (p2 - p0).cross(p1 - p0)
	var normal: Vector3 = n.normalized() if n.length_squared() > 1e-10 else out_hint.normalized()

	var verts: PackedVector3Array = buf["vertices"]
	var norms: PackedVector3Array = buf["normals"]
	var uvs: PackedVector2Array = buf["uvs"]
	var cols: PackedColorArray = buf["colors"]
	var idxs: PackedInt32Array = buf["indices"]
	var base: int = verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	verts.append(p3)
	norms.append(normal)
	norms.append(normal)
	norms.append(normal)
	norms.append(normal)
	uvs.append(Vector2(0.0, 0.0))
	uvs.append(Vector2(1.0, 0.0))
	uvs.append(Vector2(1.0, 1.0))
	uvs.append(Vector2(0.0, 1.0))
	cols.append(col)
	cols.append(col)
	cols.append(col)
	cols.append(col)
	idxs.append(base)
	idxs.append(base + 1)
	idxs.append(base + 2)
	idxs.append(base)
	idxs.append(base + 2)
	idxs.append(base + 3)
	buf["vertices"] = verts
	buf["normals"] = norms
	buf["uvs"] = uvs
	buf["colors"] = cols
	buf["indices"] = idxs


func _add_box_col(buf: Dictionary, bmin: Vector3, bmax: Vector3, col: Color) -> void:
	_add_tapered_part(buf, bmin.x, bmax.x, bmin.x, bmax.x, bmin.y, bmax.y, bmin.z, bmax.z, bmin.z, bmax.z, col)


func _add_tapered_part(
	buf: Dictionary,
	bx0: float,
	bx1: float,
	tx0: float,
	tx1: float,
	y0: float,
	y1: float,
	bz0: float,
	bz1: float,
	tz0: float,
	tz1: float,
	col: Color
) -> void:
	var b00 := Vector3(bx0, y0, bz0)
	var b10 := Vector3(bx1, y0, bz0)
	var b11 := Vector3(bx1, y0, bz1)
	var b01 := Vector3(bx0, y0, bz1)
	var t00 := Vector3(tx0, y1, tz0)
	var t10 := Vector3(tx1, y1, tz0)
	var t11 := Vector3(tx1, y1, tz1)
	var t01 := Vector3(tx0, y1, tz1)
	_add_quad_col(buf, t00, t10, t11, t01, Vector3.UP, col)
	_add_quad_col(buf, b01, b11, b10, b00, Vector3.DOWN, col)
	_add_quad_col(buf, b00, b10, t10, t00, Vector3.FORWARD, col)
	_add_quad_col(buf, b11, b01, t01, t11, Vector3.BACK, col)
	_add_quad_col(buf, b01, b00, t00, t01, Vector3.LEFT, col)
	_add_quad_col(buf, b10, b11, t11, t10, Vector3.RIGHT, col)
