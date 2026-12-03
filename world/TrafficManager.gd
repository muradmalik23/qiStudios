class_name TrafficManager
extends Node3D
## Autonomous Purdue Campus Spline Traffic Manager (Milestone M4A-2).
## Drives a bounded pool of sculpted procedural campus vehicles (Silver Loop Bus,
## Campus EV Fastback, PUPD Patrol Cruiser, Campus Utility Van) along MathGeo
## arc-length cubic Bezier loops covering all 7 drivable West Lafayette arterials
## while reporting all 9 canonical corridors from CampusLayoutGenerator.
## Implements 6-intersection 2-phase signals, perpendicular yielding with
## anti-deadlock protection, same-lane headway braking with brake-light feedback,
## EMP stall/recovery, and Heat 3-star+ pull-over / PUPD strobe escalation.

# ==============================================================================
# 1. Tunables & Bounds Constants
# ==============================================================================
const DEFAULT_MAX_VEHICLES: int = 32
const HARD_MAX_VEHICLES: int = 32
const STARSHIP_FLEET_COUNT: int = 10
const CAMPUS_CLAMP_XZ: float = 392.0

const FOLLOW_DETECT_DIST: float = 20.0
const FOLLOW_STOP_DIST: float = 7.8
const INTERSECTION_STOP_MIN: float = 8.0
const INTERSECTION_STOP_MAX: float = 15.5
const INTERSECTION_CORRIDOR_HALF_W: float = 8.0
const INTERSECTION_BOX_RADIUS: float = 6.5
const MAX_INTERSECTION_WAIT_SEC: float = 18.0

const SIGNAL_GREEN_SEC: float = 12.0
const SIGNAL_YELLOW_SEC: float = 2.0
const SIGNAL_CYCLE_SEC: float = 28.0

const ACCEL_RATE: float = 6.5
const DECEL_RATE: float = 15.0
const BRAKE_HOLD_MIN_SEC: float = 0.28
const PULL_OVER_LATERAL_M: float = 1.1

const _Y_ROADS: float = 0.015
const _Y_NW_AVE: float = 0.022
const _Y_MALLS: float = 0.020

# Private inline wet-asphalt vehicle light reflection sheen shader
# (0 extra lights, 0 depth-buffer reads, SPIR-V safe smoothstep e0 < e1, ALPHA <= 0.16 / 0.12).
const _ROAD_SHEEN_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

global uniform float global_rain_wetness;
uniform vec3 sheen_color : source_color = vec3(1.00, 0.82, 0.52);
uniform float sheen_energy : hint_range(0.1, 2.0) = 0.85;
uniform float peak_alpha : hint_range(0.01, 0.16) = 0.16;
uniform float lamp_sep : hint_range(0.10, 0.45) = 0.22;
uniform float beam_spread : hint_range(0.05, 0.40) = 0.16;
uniform float flip_z : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float t = clamp(mix(1.0 - UV.y, UV.y, flip_z), 0.0, 1.0);
	float u = UV.x - 0.5;

	float sep = lamp_sep + t * 0.06;
	float sigma = max(0.075 + t * beam_spread, 1e-4);
	float dl = (u + sep) / sigma;
	float dr = (u - sep) / sigma;
	float twin_l = exp(-0.5 * dl * dl);
	float twin_r = exp(-0.5 * dr * dr);
	float center_sigma = max(sep + sigma * 0.85, 1e-4);
	float dc = u / center_sigma;
	float center_fill = exp(-0.5 * dc * dc) * 0.32;
	float lateral = clamp(max(twin_l, twin_r) + center_fill, 0.0, 1.25);

	float edge_x = 1.0 - smoothstep(0.32, 0.49, abs(u));
	float near_fade = smoothstep(0.0, 0.10, t);
	float far_fade = (1.0 - smoothstep(0.55, 0.99, t)) * exp(-t * 1.40);
	float longitudinal = near_fade * far_fade;

	float nl = length(NORMAL);
	vec3 n_dir = nl > 1e-5 ? (NORMAL / nl) : vec3(0.0, 1.0, 0.0);
	float vl = length(VIEW);
	vec3 v_dir = vl > 1e-5 ? (VIEW / vl) : vec3(0.0, 0.0, 1.0);
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float graze_boost = mix(1.36, 0.68, ndotv);

	float view_d = max(-VERTEX.z, 0.0);
	float dist_fade = 1.0 - smoothstep(160.0, 215.0, view_d);
	float rain_mod = mix(0.45, 1.00, clamp(global_rain_wetness, 0.0, 1.0));

	ALBEDO = max(sheen_color, vec3(0.0)) * clamp(sheen_energy, 0.0, 2.0);
	ALPHA = clamp(lateral * edge_x * longitudinal * graze_boost * dist_fade * rain_mod * peak_alpha, 0.0, peak_alpha);
}
"""

# Private inline directional headlamp/taillight damp-air mist aureole shader
# (cull_back directional: front visible ONLY on oncoming cars, rear ONLY on receding cars;
#  0 extra lights, 0 depth-buffer reads, SPIR-V safe smoothstep e0 < e1, ALPHA <= 0.22 / 0.18).
const _LIGHT_AUREOLE_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

global uniform float global_rain_wetness;
uniform vec3 aureole_color : source_color = vec3(1.00, 0.84, 0.56);
uniform float aureole_energy : hint_range(0.1, 2.0) = 0.95;
uniform float peak_alpha : hint_range(0.01, 0.22) = 0.22;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r2 = dot(p, p);
	float r = sqrt(r2);

	float core = exp(-r2 * 10.5) * 0.65;
	float halo = exp(-r2 * 2.6) * 0.45;
	float border = 1.0 - smoothstep(0.55, 0.98, r);

	float nl = length(NORMAL);
	vec3 n_dir = nl > 1e-5 ? (NORMAL / nl) : vec3(0.0, 0.0, 1.0);
	float vl = length(VIEW);
	vec3 v_dir = vl > 1e-5 ? (VIEW / vl) : vec3(0.0, 0.0, 1.0);
	float facing = smoothstep(0.08, 0.45, clamp(dot(n_dir, v_dir), 0.0, 1.0));

	float view_d = max(-VERTEX.z, 0.0);
	float dist_fade = smoothstep(14.0, 32.0, view_d) * (1.0 - smoothstep(175.0, 225.0, view_d));
	float rain_mod = mix(0.65, 1.00, clamp(global_rain_wetness, 0.0, 1.0));

	ALBEDO = max(aureole_color, vec3(0.0)) * clamp(aureole_energy, 0.0, 2.0);
	ALPHA = clamp((core + halo) * border * facing * dist_fade * rain_mod * peak_alpha, 0.0, peak_alpha);
}
"""

# Static caches shared across instances (zero orphan resources, zero .glb loads).
static var _math_geo_script: Script = null
static var _mesh_cache: Dictionary = {}
static var _material_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}


static func clear_cache() -> void:
	_mesh_cache.clear()
	_material_cache.clear()
	_shader_cache.clear()
	_math_geo_script = null


static func _math_geo() -> Script:
	if _math_geo_script == null and ResourceLoader.exists("res://core/MathGeo.gd"):
		var res: Resource = ResourceLoader.load("res://core/MathGeo.gd")
		if res is Script:
			_math_geo_script = res as Script
	return _math_geo_script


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
	arrays[Mesh.ARRAY_INDEX] = indices
	var sidx: int = mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(sidx, material)
	return mesh

# ==============================================================================
# 2. Vehicle Simulation Record
# ==============================================================================
class TrafficAgent extends RefCounted:
	var root: Node3D = null
	var taillight_mesh: MeshInstance3D = null
	var siren_mesh: MeshInstance3D = null
	var archetype: StringName = &"campus_sedan"
	var is_pupd: bool = false
	var route_idx: int = 0
	var dist: float = 0.0
	var cruise_speed: float = 12.0
	var speed: float = 12.0
	var lateral_offset: float = 0.0
	var wait_timer: float = 0.0
	var ix_override_timer: float = 0.0
	var yield_ix_idx: int = -1
	var brake_hold_timer: float = 0.0
	var emp_timer: float = 0.0
	var scatter_timer: float = 0.0
	var is_braking: bool = false
	var position: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.FORWARD

class StarshipAgent extends RefCounted:
	var route_idx: int = 0
	var dist: float = 0.0
	var speed: float = 2.4
	var emp_timer: float = 0.0
	var position: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.FORWARD

# ==============================================================================
# 3. Runtime State
# ==============================================================================
var _corridors: Dictionary = {}
var _routes: Array[Dictionary] = []
var _intersections: Array[Dictionary] = []
var _agents: Array[TrafficAgent] = []
var _starship_routes: Array[Dictionary] = []
var _starship_agents: Array[StarshipAgent] = []
var _starship_mmi: MultiMeshInstance3D = null

var _enabled: bool = true
var _max_vehicles: int = DEFAULT_MAX_VEHICLES
var _signal_clock: float = 0.0
var _siren_clock: float = 0.0
var _current_heat_stars: int = 0
var _initialized: bool = false
var _signals_connected: bool = false


# ==============================================================================
# 4. Lifecycle & EventBus Wiring
# ==============================================================================

func _enter_tree() -> void:
	if _initialized:
		_connect_event_bus()
		if _agents.is_empty() and _enabled and _max_vehicles > 0:
			spawn_traffic()


func _ready() -> void:
	_ensure_initialized()
	_connect_event_bus()


func _exit_tree() -> void:
	_disconnect_event_bus()
	_clear_agents(true)
	clear_cache()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_siren_clock += dt
	_update_siren_visuals()


func _physics_process(delta: float) -> void:
	step_simulation(delta)


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_load_corridors()
	_build_intersections()
	_build_routes()
	spawn_traffic()


func _connect_event_bus() -> void:
	if _signals_connected or not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	if bus.has_signal(&"heat_level_changed") and not bus.is_connected(&"heat_level_changed", _on_heat_level_changed):
		bus.connect(&"heat_level_changed", _on_heat_level_changed)
	if bus.has_signal(&"weapon_fired") and not bus.is_connected(&"weapon_fired", _on_weapon_fired):
		bus.connect(&"weapon_fired", _on_weapon_fired)
	if bus.has_signal(&"emp_detonated") and not bus.is_connected(&"emp_detonated", _on_emp_detonated):
		bus.connect(&"emp_detonated", _on_emp_detonated)
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and "heat_stars" in gs:
		_current_heat_stars = int(gs.get("heat_stars"))
	_signals_connected = true


func _disconnect_event_bus() -> void:
	if not _signals_connected:
		return
	var bus: Node = get_node_or_null("/root/EventBus") if is_inside_tree() else null
	if bus != null:
		if bus.has_signal(&"heat_level_changed") and bus.is_connected(&"heat_level_changed", _on_heat_level_changed):
			bus.disconnect(&"heat_level_changed", _on_heat_level_changed)
		if bus.has_signal(&"weapon_fired") and bus.is_connected(&"weapon_fired", _on_weapon_fired):
			bus.disconnect(&"weapon_fired", _on_weapon_fired)
		if bus.has_signal(&"emp_detonated") and bus.is_connected(&"emp_detonated", _on_emp_detonated):
			bus.disconnect(&"emp_detonated", _on_emp_detonated)
	_signals_connected = false


# ==============================================================================
# 5. Public API
# ==============================================================================

func spawn_traffic() -> void:
	if not _initialized:
		_ensure_initialized()
		return
	_clear_agents(not is_inside_tree())
	if _max_vehicles <= 0 or _routes.is_empty():
		return

	var presets: Array[Dictionary] = _get_spawn_presets()
	var count: int = mini(_max_vehicles, HARD_MAX_VEHICLES)
	for i: int in range(count):
		var preset: Dictionary
		if i < presets.size():
			preset = presets[i]
		else:
			var r_idx: int = i % _routes.size()
			var r_len: float = float(_routes[r_idx]["total_len"])
			var arch_list: Array[StringName] = [
				&"campus_sedan_obsidian",
				&"campus_sedan_gold",
				&"campus_sedan_slate",
				&"campus_van",
				&"pupd_cruiser",
				&"silver_loop_bus",
			]
			preset = {
				"route": r_idx,
				"frac": fposmod(0.17 + float(i) * 0.23, 0.94),
				"archetype": arch_list[i % arch_list.size()],
				"speed": 11.5 + float(i % 4) * 1.0,
				"exact_dist": -1.0,
				"fallback_len": r_len,
			}
		_spawn_agent_from_preset(i, preset)
	_spawn_starship_fleet()


func get_starship_count() -> int:
	if not _enabled:
		return 0
	return _starship_agents.size()


func get_active_vehicles() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not _enabled:
		return out
	for ag: TrafficAgent in _agents:
		if ag.root != null and is_instance_valid(ag.root):
			out.append(ag.root)
	return out


func get_vehicles() -> Array[Node3D]:
	return get_active_vehicles()


func get_active_vehicle_count() -> int:
	if not _enabled:
		return 0
	var count: int = 0
	for ag: TrafficAgent in _agents:
		if ag.root != null and is_instance_valid(ag.root):
			count += 1
	return count


func get_traffic_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not _enabled:
		return out
	for ag: TrafficAgent in _agents:
		if ag.root != null and is_instance_valid(ag.root) and ag.position.is_finite():
			out.append(ag.position)
	return out


func set_traffic_enabled(enabled: bool) -> void:
	_enabled = enabled
	if enabled and _initialized and _agents.is_empty() and _max_vehicles > 0 and is_inside_tree():
		spawn_traffic()
		return
	for ag: TrafficAgent in _agents:
		if ag.root != null and is_instance_valid(ag.root):
			ag.root.visible = enabled
	if _starship_mmi != null and is_instance_valid(_starship_mmi):
		_starship_mmi.visible = enabled


func is_traffic_enabled() -> bool:
	return _enabled


func get_corridor_count() -> int:
	if _corridors.is_empty():
		_load_corridors()
	return _corridors.size()


func get_corridors() -> Dictionary:
	if _corridors.is_empty():
		_load_corridors()
	return _corridors.duplicate(true)


func set_max_vehicles(cap: int) -> void:
	var clamped: int = clampi(cap, 0, HARD_MAX_VEHICLES)
	_max_vehicles = clamped
	if not _initialized:
		return
	if clamped == 0:
		_clear_agents(not is_inside_tree())
		return
	if _agents.size() > clamped:
		while _agents.size() > clamped:
			var removed: TrafficAgent = _agents.pop_back()
			if removed != null and removed.root != null and is_instance_valid(removed.root):
				if is_inside_tree():
					removed.root.queue_free()
				else:
					removed.root.free()
	elif _agents.size() < clamped:
		var presets: Array[Dictionary] = _get_spawn_presets()
		var start_idx: int = _agents.size()
		for i: int in range(start_idx, clamped):
			var preset: Dictionary
			if i < presets.size():
				preset = presets[i]
			else:
				var r_idx: int = i % _routes.size()
				preset = {
					"route": r_idx,
					"frac": fposmod(0.19 + float(i) * 0.27, 0.94),
					"archetype": &"campus_sedan_slate" if (i % 2 == 0) else &"campus_van",
					"speed": 11.8 + float(i % 3) * 0.9,
					"exact_dist": -1.0,
				}
			_spawn_agent_from_preset(i, preset)
		if _starship_mmi == null or not is_instance_valid(_starship_mmi):
			_spawn_starship_fleet()


func get_max_vehicles() -> int:
	return _max_vehicles


func get_intersection_states() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: int in range(_intersections.size()):
		out.append(_compute_intersection_phase(i))
	return out


func step_simulation(delta: float) -> void:
	if not _initialized:
		_ensure_initialized()
	if not _enabled:
		return
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_signal_clock += dt

	var n_agents: int = _agents.size()
	if n_agents == 0:
		return

	# Snapshot current intersection occupancy per axis for perpendicular box yielding.
	var ix_ew_occupied: PackedInt32Array = PackedInt32Array()
	var ix_ns_occupied: PackedInt32Array = PackedInt32Array()
	ix_ew_occupied.resize(_intersections.size())
	ix_ns_occupied.resize(_intersections.size())
	for ix_i: int in range(_intersections.size()):
		ix_ew_occupied[ix_i] = 0
		ix_ns_occupied[ix_i] = 0
		var ix_pos: Vector3 = _intersections[ix_i]["position"] as Vector3
		var box_r2: float = INTERSECTION_BOX_RADIUS * INTERSECTION_BOX_RADIUS
		for ag: TrafficAgent in _agents:
			var dx: float = ag.position.x - ix_pos.x
			var dz: float = ag.position.z - ix_pos.z
			if dx * dx + dz * dz < box_r2:
				if ag.route_idx == 0 and ix_i <= 3:
					ix_ew_occupied[ix_i] += 1
					ix_ns_occupied[ix_i] += 1
				elif absf(ag.forward.x) >= absf(ag.forward.z):
					ix_ew_occupied[ix_i] += 1
				else:
					ix_ns_occupied[ix_i] += 1

	for i: int in range(n_agents):
		var ag: TrafficAgent = _agents[i]
		if ag.root == null or not is_instance_valid(ag.root):
			continue
		var route: Dictionary = _routes[ag.route_idx]
		var total_len: float = float(route["total_len"])
		if total_len <= 1.0:
			continue

		if ag.emp_timer > 0.0:
			ag.emp_timer = maxf(0.0, ag.emp_timer - dt)
		if ag.scatter_timer > 0.0:
			ag.scatter_timer = maxf(0.0, ag.scatter_timer - dt)
		if ag.ix_override_timer > 0.0:
			ag.ix_override_timer = maxf(0.0, ag.ix_override_timer - dt)
		if ag.brake_hold_timer > 0.0:
			ag.brake_hold_timer = maxf(0.0, ag.brake_hold_timer - dt)

		var target_speed: float = ag.cruise_speed
		var target_lat: float = 0.0

		# Heat / gunshot response.
		if ag.is_pupd:
			if _current_heat_stars >= 2:
				target_speed *= 1.30
		else:
			if ag.scatter_timer > 0.0:
				target_speed *= 1.35
			elif _current_heat_stars >= 3:
				target_speed *= 0.60
				target_lat = PULL_OVER_LATERAL_M

		# EMP stall overrides drive speed cleanly.
		if ag.emp_timer > 0.0:
			target_speed = 0.0

		# Same-lane front-cone headway braking.
		var min_front_dist: float = FOLLOW_DETECT_DIST + 1.0
		for j: int in range(n_agents):
			if i == j:
				continue
			var other: TrafficAgent = _agents[j]
			var to_other: Vector3 = other.position - ag.position
			to_other.y = 0.0
			var dist_sq: float = to_other.length_squared()
			if dist_sq < 1e-4 or dist_sq > FOLLOW_DETECT_DIST * FOLLOW_DETECT_DIST:
				continue
			var dist_m: float = sqrt(dist_sq)
			var dir_other: Vector3 = to_other / dist_m
			var align: float = dir_other.dot(ag.forward)
			if align < 0.72:
				continue
			var same_heading: float = ag.forward.dot(other.forward)
			if same_heading < 0.45:
				continue
			var right_vec: Vector3 = Vector3(-ag.forward.z, 0.0, ag.forward.x)
			var lat_sep: float = absf(to_other.dot(right_vec))
			if lat_sep < 2.2 and dist_m < min_front_dist:
				min_front_dist = dist_m

		if min_front_dist <= FOLLOW_STOP_DIST:
			target_speed = 0.0
		elif min_front_dist < FOLLOW_DETECT_DIST:
			var frac: float = (min_front_dist - FOLLOW_STOP_DIST) / (FOLLOW_DETECT_DIST - FOLLOW_STOP_DIST)
			target_speed = minf(target_speed, ag.cruise_speed * clampf(frac, 0.0, 1.0))

		# Intersection signal & perpendicular box yielding (signed corridor projection,
		# kinematic stopping distance, yellow-light point-of-no-return, and latched wait/override).
		var must_yield_ix: bool = false
		var matched_ix: int = -1
		var matched_ix_is_green: bool = false
		if target_speed > 0.0 and ag.ix_override_timer <= 0.0:
			var is_ew: bool = absf(ag.forward.x) >= absf(ag.forward.z)
			var stop_dist: float = (ag.speed * ag.speed) / (2.0 * DECEL_RATE)
			var dyn_stop_max: float = maxf(INTERSECTION_STOP_MAX, INTERSECTION_STOP_MIN + stop_dist + ag.speed * dt + 1.5)
			var crossing_ixs: PackedInt32Array = route.get("crossing_ixs", PackedInt32Array())
			for ix_i: int in crossing_ixs:
				var ix_pos: Vector3 = _intersections[ix_i]["position"] as Vector3
				var tx: float = ix_pos.x - ag.position.x
				var tz: float = ix_pos.z - ag.position.z
				var along: float = tx * ag.forward.x + tz * ag.forward.z
				if along < INTERSECTION_STOP_MIN:
					continue
				var perp: float = absf(tx * (-ag.forward.z) + tz * ag.forward.x)
				if perp > INTERSECTION_CORRIDOR_HALF_W:
					continue
				var already_yielding: bool = (ag.yield_ix_idx == ix_i)
				if not already_yielding and along > dyn_stop_max:
					continue
				if already_yielding and along > maxf(dyn_stop_max, 45.0):
					continue
				var phase: Dictionary = _compute_intersection_phase(ix_i)
				var my_signal: String = str(phase["ew_state"]) if is_ew else str(phase["ns_state"])
				var perp_occ: int = ix_ns_occupied[ix_i] if is_ew else ix_ew_occupied[ix_i]
				var should_stop: bool = false
				if perp_occ > 0 or my_signal == "red":
					should_stop = true
				elif my_signal == "yellow":
					if already_yielding:
						should_stop = true
					else:
						var can_stop_cleanly: bool = (along >= INTERSECTION_STOP_MIN + stop_dist + ag.speed * dt + 0.25)
						if can_stop_cleanly:
							should_stop = true
						else:
							var t_cyc: float = float(phase["time_in_cycle"])
							var yellow_rem: float = (SIGNAL_GREEN_SEC + SIGNAL_YELLOW_SEC - t_cyc) if is_ew else (SIGNAL_CYCLE_SEC - t_cyc)
							var dist_to_box: float = maxf(0.0, along - INTERSECTION_BOX_RADIUS)
							var yellow_margin: float = maxf(0.05, dt * 2.0)
							if ag.speed < 1.0 or (dist_to_box / ag.speed) >= maxf(0.0, yellow_rem - yellow_margin):
								should_stop = true
				elif ag.route_idx == 0 and ix_i <= 3:
					# Unprotected left-turn yield: Route 0 CCW left-turners yield on green to
					# oncoming straight-through traffic entering the same intersection box.
					var can_yield_left: bool = already_yielding or (along >= INTERSECTION_STOP_MIN + stop_dist + ag.speed * dt + 0.25)
					if can_yield_left:
						for other: TrafficAgent in _agents:
							if other == ag or other.route_idx == 0 or other.emp_timer > 0.0:
								continue
							var other_cx: PackedInt32Array = _routes[other.route_idx].get("crossing_ixs", PackedInt32Array())
							if not other_cx.has(ix_i):
								continue
							if ag.forward.dot(other.forward) >= -0.5:
								continue
							var otx: float = ix_pos.x - other.position.x
							var otz: float = ix_pos.z - other.position.z
							var o_along: float = otx * other.forward.x + otz * other.forward.z
							if o_along <= -INTERSECTION_BOX_RADIUS:
								continue
							var o_perp: float = absf(otx * (-other.forward.z) + otz * other.forward.x)
							if o_perp > INTERSECTION_CORRIDOR_HALF_W:
								continue
							var yield_range: float = maxf(24.0, other.speed * 2.0 + INTERSECTION_BOX_RADIUS)
							if o_along <= yield_range:
								should_stop = true
								break
				if should_stop:
					must_yield_ix = true
					matched_ix = ix_i
					matched_ix_is_green = (my_signal == "green")
					break

		if must_yield_ix:
			ag.yield_ix_idx = matched_ix
			if matched_ix_is_green:
				ag.wait_timer += dt
			if ag.wait_timer >= MAX_INTERSECTION_WAIT_SEC and matched_ix_is_green:
				ag.ix_override_timer = 3.5
				ag.wait_timer = 0.0
				ag.yield_ix_idx = -1
			else:
				target_speed = 0.0
		else:
			ag.yield_ix_idx = -1
			ag.wait_timer = maxf(0.0, ag.wait_timer - dt * 2.0)

		# Integrate speed & lateral pull-over smoothly.
		var raw_braking: bool = (target_speed + 0.35) < ag.speed or (target_speed <= 0.05 and ag.emp_timer <= 0.0)
		if raw_braking and not ag.is_braking:
			ag.brake_hold_timer = BRAKE_HOLD_MIN_SEC
		var braking_now: bool = raw_braking or (ag.brake_hold_timer > 0.0 and ag.emp_timer <= 0.0)
		if target_speed > ag.speed:
			ag.speed = minf(target_speed, ag.speed + ACCEL_RATE * dt)
		else:
			ag.speed = maxf(target_speed, ag.speed - DECEL_RATE * dt)
		ag.lateral_offset = move_toward(ag.lateral_offset, target_lat, 1.8 * dt)

		ag.dist = fposmod(ag.dist + ag.speed * dt, total_len)
		_apply_agent_transform(ag, route)

		if ag.is_braking != braking_now:
			ag.is_braking = braking_now
			_update_agent_taillight(ag)

	_step_starship_fleet(dt)


# ==============================================================================
# 6. EventBus Handlers
# ==============================================================================

func _on_heat_level_changed(stars: int, _heat_score: float) -> void:
	_current_heat_stars = clampi(stars, 0, 5)
	_update_siren_visuals()


func _on_weapon_fired(_weapon_id: StringName, muzzle_pos: Vector3, _mag: int, _res: int) -> void:
	if not muzzle_pos.is_finite():
		return
	for ag: TrafficAgent in _agents:
		if ag.is_pupd or ag.emp_timer > 0.0:
			continue
		if ag.position.distance_squared_to(muzzle_pos) <= 42.0 * 42.0:
			ag.scatter_timer = 4.0


func _on_emp_detonated(world_pos: Vector3, radius: float) -> void:
	if not world_pos.is_finite() or not is_finite(radius) or radius <= 0.0:
		return
	var r: float = maxf(radius, 18.0)
	var r2: float = r * r
	for ag: TrafficAgent in _agents:
		if ag.position.distance_squared_to(world_pos) <= r2:
			ag.emp_timer = maxf(ag.emp_timer, 4.5)
	for bot: StarshipAgent in _starship_agents:
		if bot.position.distance_squared_to(world_pos) <= r2:
			bot.emp_timer = maxf(bot.emp_timer, 4.5)


# ==============================================================================
# 7. Corridor Loading, Intersections & MathGeo Cubic-Bezier Route Compilation
# ==============================================================================

func _load_corridors() -> void:
	_corridors.clear()
	if ResourceLoader.exists("res://procgen/CampusLayoutGenerator.gd"):
		var script_res: Resource = ResourceLoader.load("res://procgen/CampusLayoutGenerator.gd")
		if script_res is Script and (script_res as Script).has_method(&"get_road_splines"):
			var loaded: Variant = (script_res as Script).call(&"get_road_splines")
			if loaded is Dictionary and (loaded as Dictionary).size() >= 9:
				_corridors = (loaded as Dictionary).duplicate(true)
				return

	# Canonical embedded fallback matching CampusLayoutGenerator.get_road_splines().
	var defs: Array[Dictionary] = [
		{"id": &"state_street", "display_name": "State Street", "start": Vector3(-390.0, _Y_ROADS, 285.0), "end": Vector3(390.0, _Y_ROADS, 285.0), "width": 18.0, "lanes": 4, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_ROADS},
		{"id": &"stadium_ave", "display_name": "Stadium Avenue", "start": Vector3(-390.0, _Y_ROADS, -340.0), "end": Vector3(340.0, _Y_ROADS, -340.0), "width": 16.0, "lanes": 4, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_ROADS},
		{"id": &"northwestern_ave", "display_name": "Northwestern Avenue", "start": Vector3(160.0, _Y_NW_AVE, -390.0), "end": Vector3(360.0, _Y_NW_AVE, 120.0), "width": 16.0, "lanes": 4, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_NW_AVE},
		{"id": &"grant_street", "display_name": "N. Grant Street", "start": Vector3(265.0, _Y_ROADS, -260.0), "end": Vector3(265.0, _Y_ROADS, 380.0), "width": 13.0, "lanes": 2, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_ROADS},
		{"id": &"university_street", "display_name": "N. University Street", "start": Vector3(-185.0, _Y_ROADS, -340.0), "end": Vector3(-185.0, _Y_ROADS, 285.0), "width": 14.0, "lanes": 3, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_ROADS},
		{"id": &"mitch_daniels_blvd", "display_name": "Mitch Daniels Boulevard", "start": Vector3(-380.0, _Y_ROADS, 355.0), "end": Vector3(120.0, _Y_ROADS, 355.0), "width": 12.0, "lanes": 2, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_ROADS},
		{"id": &"third_street", "display_name": "Third Street Starship Strip", "start": Vector3(-360.0, _Y_ROADS, -25.0), "end": Vector3(-192.0, _Y_ROADS, -25.0), "width": 11.0, "lanes": 2, "drivable": true, "is_pedestrian_mall": false, "elevation_y": _Y_ROADS},
		{"id": &"centennial_mall", "display_name": "Centennial Mall", "start": Vector3(65.0, _Y_MALLS, -110.0), "end": Vector3(65.0, _Y_MALLS, 180.0), "width": 12.0, "lanes": 0, "drivable": false, "is_pedestrian_mall": true, "elevation_y": _Y_MALLS},
		{"id": &"hello_walk", "display_name": "Hello Walk", "start": Vector3(-80.0, _Y_MALLS, 50.0), "end": Vector3(75.5, _Y_MALLS, 50.0), "width": 10.0, "lanes": 0, "drivable": false, "is_pedestrian_mall": true, "elevation_y": _Y_MALLS},
	]
	for d: Dictionary in defs:
		var cid: StringName = d["id"] as StringName
		_corridors[cid] = d


func _build_intersections() -> void:
	_intersections = [
		{"id": &"state_university", "position": Vector3(-185.0, _Y_ROADS, 285.0), "offset": 0.0},
		{"id": &"state_grant", "position": Vector3(265.0, _Y_ROADS, 285.0), "offset": 0.0},
		{"id": &"stadium_university", "position": Vector3(-185.0, _Y_ROADS, -340.0), "offset": 3.5},
		{"id": &"stadium_northwestern", "position": Vector3(179.60784, _Y_ROADS, -340.0), "offset": 4.0},
		{"id": &"grant_northwestern", "position": Vector3(265.0, _Y_ROADS, -122.25), "offset": 7.0},
		{"id": &"third_university", "position": Vector3(-185.0, _Y_ROADS, -25.0), "offset": 2.0},
	]


func _compute_intersection_phase(ix_idx: int) -> Dictionary:
	var ix: Dictionary = _intersections[ix_idx]
	var t: float = fposmod(_signal_clock + float(ix["offset"]), SIGNAL_CYCLE_SEC)
	var ew_state: String = "red"
	var ns_state: String = "red"
	if t < SIGNAL_GREEN_SEC:
		ew_state = "green"
	elif t < SIGNAL_GREEN_SEC + SIGNAL_YELLOW_SEC:
		ew_state = "yellow"
	elif t < SIGNAL_GREEN_SEC * 2.0 + SIGNAL_YELLOW_SEC:
		ns_state = "green"
	else:
		ns_state = "yellow"
	return {
		"id": ix["id"],
		"position": ix["position"],
		"ew_state": ew_state,
		"ns_state": ns_state,
		"time_in_cycle": t,
	}


func _build_routes() -> void:
	_routes.clear()
	var yr: float = _Y_ROADS
	var ynw: float = _Y_NW_AVE

	# Northwestern Avenue unit vector & right normal (SE-bound).
	var nw_start := Vector3(160.0, ynw, -390.0)
	var nw_end := Vector3(360.0, ynw, 120.0)
	var nw_dir: Vector3 = (nw_end - nw_start).normalized()
	var nw_right: Vector3 = nw_dir.cross(Vector3.UP).normalized()

	# Route 0: Grand Campus Perimeter CCW (State EB -> Grant NB -> NW Ave NW -> Stadium WB -> Univ SB).
	var nw_perim_south: Vector3 = nw_start + nw_dir * 268.0 - nw_right * 3.4
	var nw_perim_north: Vector3 = nw_start + nw_dir * 62.0 - nw_right * 3.4
	_routes.append(_compile_closed_bezier_route(&"state_street", [
		_seg_line(Vector3(-168.0, yr, 289.4), Vector3(248.0, yr, 289.4), 28),
		_seg_fillet(Vector3(248.0, yr, 289.4), Vector3(1.0, 0.0, 0.0), Vector3(268.0, yr, 268.0), Vector3(0.0, 0.0, -1.0), 10),
		_seg_line(Vector3(268.0, yr, 268.0), Vector3(268.0, yr, -102.0), 24),
		_seg_fillet(Vector3(268.0, yr, -102.0), Vector3(0.0, 0.0, -1.0), nw_perim_south, -nw_dir, 10),
		_seg_line(nw_perim_south, nw_perim_north, 18),
		_seg_fillet(nw_perim_north, -nw_dir, Vector3(156.0, yr, -343.5), Vector3(-1.0, 0.0, 0.0), 10),
		_seg_line(Vector3(156.0, yr, -343.5), Vector3(-166.0, yr, -343.5), 22),
		_seg_fillet(Vector3(-166.0, yr, -343.5), Vector3(-1.0, 0.0, 0.0), Vector3(-188.4, yr, -322.0), Vector3(0.0, 0.0, 1.0), 10),
		_seg_line(Vector3(-188.4, yr, -322.0), Vector3(-188.4, yr, 268.0), 36),
		_seg_fillet(Vector3(-188.4, yr, 268.0), Vector3(0.0, 0.0, 1.0), Vector3(-168.0, yr, 289.4), Vector3(1.0, 0.0, 0.0), 10),
	]))

	# Route 1: Grand Campus Perimeter CW (State WB -> Univ NB -> Stadium EB -> NW Ave SE -> Grant SB).
	var nw_cw_north: Vector3 = nw_start + nw_dir * 74.0 + nw_right * 3.4
	var nw_cw_south: Vector3 = nw_start + nw_dir * 270.0 + nw_right * 3.4
	_routes.append(_compile_closed_bezier_route(&"stadium_ave", [
		_seg_line(Vector3(246.0, yr, 278.6), Vector3(-166.0, yr, 278.6), 28),
		_seg_fillet(Vector3(-166.0, yr, 278.6), Vector3(-1.0, 0.0, 0.0), Vector3(-181.6, yr, 262.0), Vector3(0.0, 0.0, -1.0), 10),
		_seg_line(Vector3(-181.6, yr, 262.0), Vector3(-181.6, yr, -320.0), 36),
		_seg_fillet(Vector3(-181.6, yr, -320.0), Vector3(0.0, 0.0, -1.0), Vector3(-164.0, yr, -336.5), Vector3(1.0, 0.0, 0.0), 10),
		_seg_line(Vector3(-164.0, yr, -336.5), Vector3(156.0, yr, -336.5), 22),
		_seg_fillet(Vector3(156.0, yr, -336.5), Vector3(1.0, 0.0, 0.0), nw_cw_north, nw_dir, 10),
		_seg_line(nw_cw_north, nw_cw_south, 18),
		_seg_fillet(nw_cw_south, nw_dir, Vector3(262.0, yr, -100.0), Vector3(0.0, 0.0, 1.0), 10),
		_seg_line(Vector3(262.0, yr, -100.0), Vector3(262.0, yr, 262.0), 24),
		_seg_fillet(Vector3(262.0, yr, 262.0), Vector3(0.0, 0.0, 1.0), Vector3(246.0, yr, 278.6), Vector3(-1.0, 0.0, 0.0), 10),
	]))

	# Route 2: State Street Express (U-turns strictly west of Wabash Barricade X <= 333, clears VP02 Z=278.6/289.4).
	_routes.append(_compile_arterial_loop_x(&"state_street", -354.0, 326.0, 289.4, 278.6, yr, 9.0, 36))

	# Route 3: Stadium Avenue Loop.
	_routes.append(_compile_arterial_loop_x(&"stadium_ave", -358.0, 312.0, -336.5, -343.5, yr, 8.0, 34))

	# Route 4: Northwestern Avenue Diagonal Loop.
	var nw_se_0: Vector3 = nw_start + nw_dir * 34.0 + nw_right * 3.4
	var nw_se_1: Vector3 = nw_start + nw_dir * 510.0 + nw_right * 3.4
	var nw_nw_0: Vector3 = nw_start + nw_dir * 510.0 - nw_right * 3.4
	var nw_nw_1: Vector3 = nw_start + nw_dir * 34.0 - nw_right * 3.4
	_routes.append(_compile_closed_bezier_route(&"northwestern_ave", [
		_seg_line(nw_se_0, nw_se_1, 28),
		{"p0": nw_se_1, "p1": nw_se_1 + nw_dir * 9.0, "p2": nw_nw_0 + nw_dir * 9.0, "p3": nw_nw_0, "samples": 12},
		_seg_line(nw_nw_0, nw_nw_1, 28),
		{"p0": nw_nw_1, "p1": nw_nw_1 - nw_dir * 9.0, "p2": nw_se_0 - nw_dir * 9.0, "p3": nw_se_0, "samples": 12},
	]))

	# Route 5: N. Grant Street Loop.
	_routes.append(_compile_arterial_loop_z(&"grant_street", -236.0, 356.0, 262.0, 268.0, yr, 8.0, 32))

	# Route 6: Mitch Daniels Boulevard Loop.
	_routes.append(_compile_arterial_loop_x(&"mitch_daniels_blvd", -354.0, 96.0, 357.8, 352.2, yr, 7.5, 26))

	# Route 7: Third Street Starship Strip Loop.
	_routes.append(_compile_arterial_loop_x(&"third_street", -338.0, -198.0, -22.5, -27.5, yr, 6.5, 16))

	# Route 8: University Street Campus Express Shuttle Loop (N-S Lawson / Elliott / Armory / West Residence).
	_routes.append(_compile_arterial_loop_z(&"university_street", -316.0, 260.0, -188.4, -181.6, yr, 7.5, 34))

	# Route 9: Inner-Campus Centennial Mall Service Shuttle Loop (stays cleanly between archways Z in [-100, +168],
	#          centered inside 5.64m mid archway opening X in [62.2, 67.8]).
	_routes.append(_compile_arterial_loop_z(&"centennial_mall", -100.0, 168.0, 63.8, 66.2, _Y_MALLS, 4.2, 22))

	for r_i: int in range(_routes.size()):
		_routes[r_i]["crossing_ixs"] = _compute_route_crossing_intersections(_routes[r_i])

	_build_starship_routes()


func _compute_route_crossing_intersections(route: Dictionary) -> PackedInt32Array:
	var crossing := PackedInt32Array()
	var total_len: float = float(route["total_len"])
	var box_r2: float = INTERSECTION_BOX_RADIUS * INTERSECTION_BOX_RADIUS
	var n_steps: int = maxi(16, int(ceil(total_len * 2.0)))
	var step_m: float = total_len / float(n_steps)
	for ix_i: int in range(_intersections.size()):
		var ix_pos: Vector3 = _intersections[ix_i]["position"] as Vector3
		var crosses: bool = false
		for k: int in range(n_steps):
			var sample: Dictionary = _sample_route(route, float(k) * step_m)
			var pt: Vector3 = sample["pos"] as Vector3
			var dx: float = pt.x - ix_pos.x
			var dz: float = pt.z - ix_pos.z
			if dx * dx + dz * dz < box_r2:
				crosses = true
				break
		if crosses:
			crossing.append(ix_i)
	return crossing


func _seg_line(a: Vector3, b: Vector3, samples: int) -> Dictionary:
	return {
		"p0": a,
		"p1": a.lerp(b, 0.333333),
		"p2": a.lerp(b, 0.666667),
		"p3": b,
		"samples": samples,
	}


func _seg_fillet(a: Vector3, t_in: Vector3, b: Vector3, t_out: Vector3, samples: int) -> Dictionary:
	var chord: float = a.distance_to(b)
	var handle: float = clampf(chord * 0.42, 4.0, 14.0)
	return {
		"p0": a,
		"p1": a + t_in.normalized() * handle,
		"p2": b - t_out.normalized() * handle,
		"p3": b,
		"samples": samples,
	}


func _compile_arterial_loop_x(
	corridor_id: StringName,
	x_min: float,
	x_max: float,
	z_eb: float,
	z_wb: float,
	y_elev: float,
	turn_ext: float,
	line_samples: int
) -> Dictionary:
	var eb_start := Vector3(x_min, y_elev, z_eb)
	var eb_end := Vector3(x_max, y_elev, z_eb)
	var wb_start := Vector3(x_max, y_elev, z_wb)
	var wb_end := Vector3(x_min, y_elev, z_wb)
	return _compile_closed_bezier_route(corridor_id, [
		_seg_line(eb_start, eb_end, line_samples),
		{"p0": eb_end, "p1": eb_end + Vector3(turn_ext, 0.0, 0.0), "p2": wb_start + Vector3(turn_ext, 0.0, 0.0), "p3": wb_start, "samples": 12},
		_seg_line(wb_start, wb_end, line_samples),
		{"p0": wb_end, "p1": wb_end + Vector3(-turn_ext, 0.0, 0.0), "p2": eb_start + Vector3(-turn_ext, 0.0, 0.0), "p3": eb_start, "samples": 12},
	])


func _compile_arterial_loop_z(
	corridor_id: StringName,
	z_min: float,
	z_max: float,
	x_sb: float,
	x_nb: float,
	y_elev: float,
	turn_ext: float,
	line_samples: int
) -> Dictionary:
	var sb_start := Vector3(x_sb, y_elev, z_min)
	var sb_end := Vector3(x_sb, y_elev, z_max)
	var nb_start := Vector3(x_nb, y_elev, z_max)
	var nb_end := Vector3(x_nb, y_elev, z_min)
	return _compile_closed_bezier_route(corridor_id, [
		_seg_line(sb_start, sb_end, line_samples),
		{"p0": sb_end, "p1": sb_end + Vector3(0.0, 0.0, turn_ext), "p2": nb_start + Vector3(0.0, 0.0, turn_ext), "p3": nb_start, "samples": 12},
		_seg_line(nb_start, nb_end, line_samples),
		{"p0": nb_end, "p1": nb_end + Vector3(0.0, 0.0, -turn_ext), "p2": sb_start + Vector3(0.0, 0.0, -turn_ext), "p3": sb_start, "samples": 12},
	])


func _compile_closed_bezier_route(corridor_id: StringName, segments: Array[Dictionary]) -> Dictionary:
	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var cum_dist := PackedFloat32Array()
	var running_dist: float = 0.0

	var mg: Script = _math_geo()
	for seg_idx: int in range(segments.size()):
		var seg: Dictionary = segments[seg_idx]
		var p0: Vector3 = seg["p0"] as Vector3
		var p1: Vector3 = seg["p1"] as Vector3
		var p2: Vector3 = seg["p2"] as Vector3
		var p3: Vector3 = seg["p3"] as Vector3
		var seg_samples: int = maxi(2, int(seg["samples"]))
		var seg_pts := PackedVector3Array()
		var seg_tans := PackedVector3Array()
		if mg != null:
			var res: Dictionary = mg.call(
				&"sample_cubic_bezier_by_arc_length",
				p0,
				p1,
				p2,
				p3,
				seg_samples,
				96
			) as Dictionary
			seg_pts = res["points"]
			seg_tans = res["tangents"]
		else:
			for k_fb: int in range(seg_samples):
				var t_fb: float = float(k_fb) / float(seg_samples - 1)
				var u_fb: float = 1.0 - t_fb
				var pt_fb: Vector3 = (u_fb * u_fb * u_fb) * p0 + (3.0 * u_fb * u_fb * t_fb) * p1 + (3.0 * u_fb * t_fb * t_fb) * p2 + (t_fb * t_fb * t_fb) * p3
				var d_fb: Vector3 = (3.0 * u_fb * u_fb) * (p1 - p0) + (6.0 * u_fb * t_fb) * (p2 - p1) + (3.0 * t_fb * t_fb) * (p3 - p2)
				seg_pts.append(pt_fb)
				seg_tans.append(d_fb)
		var start_k: int = 0 if seg_idx == 0 else 1
		for k: int in range(start_k, seg_pts.size()):
			var pt: Vector3 = seg_pts[k]
			var tan_v: Vector3 = seg_tans[k]
			tan_v.y = 0.0
			tan_v = tan_v.normalized() if tan_v.length_squared() > 1e-6 else Vector3.FORWARD
			if points.size() > 0:
				running_dist += points[points.size() - 1].distance_to(pt)
			points.append(pt)
			tangents.append(tan_v)
			cum_dist.append(running_dist)

	# Ensure closed seam continuity.
	if points.size() >= 2:
		var closing: float = points[points.size() - 1].distance_to(points[0])
		if closing > 0.05:
			running_dist += closing
			points.append(points[0])
			tangents.append(tangents[0])
			cum_dist.append(running_dist)

	return {
		"corridor_id": corridor_id,
		"points": points,
		"tangents": tangents,
		"cum_dist": cum_dist,
		"total_len": maxf(running_dist, 1.0),
	}


func _sample_route(route: Dictionary, dist_m: float) -> Dictionary:
	var points: PackedVector3Array = route["points"]
	var tangents: PackedVector3Array = route["tangents"]
	var cum_dist: PackedFloat32Array = route["cum_dist"]
	var total_len: float = float(route["total_len"])
	var count: int = points.size()
	if count < 2:
		return {"pos": Vector3.ZERO, "tangent": Vector3.FORWARD}

	var d: float = fposmod(dist_m, total_len)
	var lo: int = 0
	var hi: int = count - 1
	while lo + 1 < hi:
		var mid: int = (lo + hi) >> 1
		if cum_dist[mid] <= d:
			lo = mid
		else:
			hi = mid

	var seg_len: float = cum_dist[hi] - cum_dist[lo]
	var alpha: float = clampf((d - cum_dist[lo]) / seg_len, 0.0, 1.0) if seg_len > 1e-5 else 0.0
	var pos: Vector3 = points[lo].lerp(points[hi], alpha)
	var tan_v: Vector3 = tangents[lo].lerp(tangents[hi], alpha)
	tan_v.y = 0.0
	tan_v = tan_v.normalized() if tan_v.length_squared() > 1e-6 else tangents[lo]
	return {"pos": pos, "tangent": tan_v}


# ==============================================================================
# 8. Agent Spawning & Transform Application
# ==============================================================================

func _get_spawn_presets() -> Array[Dictionary]:
	# Vehicle 0 is strictly locked mid-block on State St Eastbound (X = -90, Z = 289.4,
	# dist = 78.0m along Route 0) with green ahead and 12.5 m/s cruise speed (t3_23 lock).
	# State Street bidirectional cruisers ([0], [4], [7], [8], [14], [15], [16]) are spaced
	# >= 37m apart and >= 78m clear of VP02 hero Interceptor EV (-27.5, 282.8) & MainWorld EV (-304, 289).
	return [
		{"route": 0, "exact_dist": 78.0, "frac": 0.035, "archetype": &"silver_loop_bus", "speed": 12.5},
		{"route": 0, "exact_dist": -1.0, "frac": 0.28, "archetype": &"campus_sedan_obsidian", "speed": 13.5},
		{"route": 0, "exact_dist": -1.0, "frac": 0.54, "archetype": &"pupd_cruiser", "speed": 14.0},
		{"route": 0, "exact_dist": -1.0, "frac": 0.80, "archetype": &"campus_sedan_gold", "speed": 12.8},
		{"route": 1, "exact_dist": 158.0, "frac": 0.06, "archetype": &"campus_sedan_slate", "speed": 12.4},
		{"route": 1, "exact_dist": -1.0, "frac": 0.34, "archetype": &"campus_van", "speed": 11.4},
		{"route": 1, "exact_dist": -1.0, "frac": 0.68, "archetype": &"pupd_cruiser", "speed": 13.8},
		{"route": 2, "exact_dist": -1.0, "frac": 0.16, "archetype": &"campus_sedan_gold", "speed": 13.2},
		{"route": 2, "exact_dist": -1.0, "frac": 0.56, "archetype": &"silver_loop_bus", "speed": 11.5},
		{"route": 3, "exact_dist": -1.0, "frac": 0.22, "archetype": &"campus_sedan_obsidian", "speed": 13.5},
		{"route": 4, "exact_dist": -1.0, "frac": 0.18, "archetype": &"campus_van", "speed": 12.2},
		{"route": 5, "exact_dist": -1.0, "frac": 0.26, "archetype": &"pupd_cruiser", "speed": 13.4},
		{"route": 6, "exact_dist": -1.0, "frac": 0.25, "archetype": &"campus_sedan_slate", "speed": 12.4},
		{"route": 7, "exact_dist": -1.0, "frac": 0.24, "archetype": &"campus_van", "speed": 10.6},
		{"route": 0, "exact_dist": 248.0, "frac": 0.12, "archetype": &"campus_sedan_obsidian", "speed": 13.0},
		{"route": 1, "exact_dist": 76.0, "frac": 0.038, "archetype": &"campus_sedan_gold", "speed": 12.8},
		{"route": 2, "exact_dist": 528.0, "frac": 0.375, "archetype": &"campus_sedan_slate", "speed": 12.6},
		{"route": 3, "exact_dist": -1.0, "frac": 0.68, "archetype": &"campus_sedan_slate", "speed": 13.0},
		{"route": 4, "exact_dist": -1.0, "frac": 0.66, "archetype": &"campus_sedan_obsidian", "speed": 12.8},
		{"route": 5, "exact_dist": -1.0, "frac": 0.72, "archetype": &"campus_van", "speed": 11.8},
		# Expanded lively campus traffic & inner-campus service/shuttle fleet (vehicles 20..31 -> 32 road + 10 Starship = 42!)
		{"route": 0, "exact_dist": -1.0, "frac": 0.41, "archetype": &"campus_sedan_slate", "speed": 13.2},
		{"route": 0, "exact_dist": -1.0, "frac": 0.67, "archetype": &"campus_van", "speed": 11.6},
		{"route": 1, "exact_dist": -1.0, "frac": 0.21, "archetype": &"silver_loop_bus", "speed": 11.8},
		{"route": 1, "exact_dist": -1.0, "frac": 0.52, "archetype": &"campus_sedan_obsidian", "speed": 13.1},
		{"route": 2, "exact_dist": -1.0, "frac": 0.78, "archetype": &"campus_sedan_obsidian", "speed": 13.0},
		{"route": 3, "exact_dist": -1.0, "frac": 0.46, "archetype": &"pupd_cruiser", "speed": 13.8},
		{"route": 4, "exact_dist": -1.0, "frac": 0.42, "archetype": &"campus_sedan_gold", "speed": 12.6},
		{"route": 5, "exact_dist": -1.0, "frac": 0.50, "archetype": &"campus_sedan_slate", "speed": 12.4},
		{"route": 6, "exact_dist": -1.0, "frac": 0.72, "archetype": &"campus_sedan_gold", "speed": 12.2},
		{"route": 8, "exact_dist": -1.0, "frac": 0.16, "archetype": &"silver_loop_bus", "speed": 11.5},
		{"route": 8, "exact_dist": -1.0, "frac": 0.64, "archetype": &"campus_van", "speed": 12.0},
		{"route": 9, "exact_dist": -1.0, "frac": 0.20, "archetype": &"campus_van", "speed": 7.5},
	]


func _spawn_agent_from_preset(index: int, preset: Dictionary) -> void:
	var r_idx: int = clampi(int(preset.get("route", 0)), 0, _routes.size() - 1)
	var route: Dictionary = _routes[r_idx]
	var total_len: float = float(route["total_len"])
	var exact_d: float = float(preset.get("exact_dist", -1.0))
	var start_dist: float = exact_d if exact_d >= 0.0 else (clampf(float(preset.get("frac", 0.0)), 0.0, 0.99) * total_len)
	var arch: StringName = preset.get("archetype", &"campus_sedan_obsidian") as StringName
	var cruise: float = float(preset.get("speed", 12.0))

	var ag := TrafficAgent.new()
	ag.archetype = arch
	ag.is_pupd = (arch == &"pupd_cruiser")
	ag.route_idx = r_idx
	ag.dist = fposmod(start_dist, total_len)
	ag.cruise_speed = cruise
	ag.speed = cruise

	var node := Node3D.new()
	node.name = "TrafficVehicle_%02d_%s" % [index, String(arch)]
	node.visible = _enabled
	node.set_meta(&"is_autonomous_traffic", true)
	node.set_meta(&"traffic_archetype", arch)
	node.add_to_group(&"autonomous_traffic")

	var body_mi := MeshInstance3D.new()
	body_mi.name = "ChassisMesh"
	body_mi.mesh = _get_or_build_vehicle_mesh(arch)
	body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	body_mi.visibility_range_end = 255.0
	body_mi.visibility_range_end_margin = 15.0
	node.add_child(body_mi)

	var tail_mi := MeshInstance3D.new()
	tail_mi.name = "TailLightMesh"
	tail_mi.mesh = _get_or_build_taillight_mesh(arch)
	tail_mi.material_override = _get_material(&"taillight_cruise")
	tail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	tail_mi.visibility_range_end = 255.0
	tail_mi.visibility_range_end_margin = 15.0
	node.add_child(tail_mi)
	ag.taillight_mesh = tail_mi

	var sheen_mi := MeshInstance3D.new()
	sheen_mi.name = "RoadLightSheenMesh"
	sheen_mi.mesh = _get_or_build_road_sheen_mesh(arch)
	sheen_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheen_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	sheen_mi.visibility_range_end = 215.0
	sheen_mi.visibility_range_end_margin = 15.0
	node.add_child(sheen_mi)

	var aureole_mi := MeshInstance3D.new()
	aureole_mi.name = "LightAureoleMesh"
	aureole_mi.mesh = _get_or_build_light_aureole_mesh(arch)
	aureole_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aureole_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	aureole_mi.visibility_range_end = 225.0
	aureole_mi.visibility_range_end_margin = 15.0
	node.add_child(aureole_mi)

	var shadow_mi := MeshInstance3D.new()
	shadow_mi.name = "UnderbodyShadowMesh"
	shadow_mi.mesh = _get_or_build_underbody_shadow_mesh(arch)
	shadow_mi.position = Vector3(0.0, 0.012, 0.0)
	shadow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	shadow_mi.visibility_range_end = 95.0
	shadow_mi.visibility_range_end_margin = 12.0
	node.add_child(shadow_mi)

	if ag.is_pupd:
		var siren_mi := MeshInstance3D.new()
		siren_mi.name = "SirenBarMesh"
		siren_mi.mesh = _get_or_build_siren_mesh()
		siren_mi.material_override = _get_material(&"siren_idle")
		siren_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		siren_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		siren_mi.visibility_range_end = 255.0
		siren_mi.visibility_range_end_margin = 15.0
		node.add_child(siren_mi)
		ag.siren_mesh = siren_mi

	add_child(node)
	ag.root = node
	_apply_agent_transform(ag, route)
	_agents.append(ag)


func _apply_agent_transform(ag: TrafficAgent, route: Dictionary) -> void:
	var sample: Dictionary = _sample_route(route, ag.dist)
	var base_pos: Vector3 = sample["pos"] as Vector3
	var tan_v: Vector3 = sample["tangent"] as Vector3
	var mg: Script = _math_geo()
	var basis_frame: Basis
	if mg != null:
		basis_frame = mg.call(&"compute_up_stabilized_frame", tan_v, Vector3.UP) as Basis
	else:
		var fwd_fb: Vector3 = tan_v.normalized() if tan_v.length_squared() > 1e-6 else Vector3.FORWARD
		var right_fb: Vector3 = fwd_fb.cross(Vector3.UP)
		right_fb = right_fb.normalized() if right_fb.length_squared() > 1e-6 else Vector3.RIGHT
		var up_fb: Vector3 = right_fb.cross(fwd_fb).normalized()
		basis_frame = Basis(right_fb, up_fb, -fwd_fb)
	var final_pos: Vector3 = base_pos + basis_frame.x * ag.lateral_offset
	final_pos.x = clampf(final_pos.x, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
	final_pos.z = clampf(final_pos.z, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
	if not final_pos.is_finite() or not basis_frame.is_finite():
		return
	ag.position = final_pos
	ag.forward = -basis_frame.z
	if ag.root != null and is_instance_valid(ag.root):
		ag.root.transform = Transform3D(basis_frame, final_pos)


func _update_agent_taillight(ag: TrafficAgent) -> void:
	if ag.taillight_mesh == null or not is_instance_valid(ag.taillight_mesh):
		return
	var mat_key: StringName = &"taillight_brake" if ag.is_braking else &"taillight_cruise"
	ag.taillight_mesh.material_override = _get_material(mat_key)


func _update_siren_visuals() -> void:
	var active: bool = _current_heat_stars >= 2
	var phase_red: bool = (int(floor(_siren_clock * 6.5)) % 2) == 0
	var mat: Material = _get_material(&"siren_idle")
	if active:
		mat = _get_material(&"siren_red" if phase_red else &"siren_blue")
	for ag: TrafficAgent in _agents:
		if ag.siren_mesh != null and is_instance_valid(ag.siren_mesh):
			ag.siren_mesh.material_override = mat


func _clear_agents(immediate_free: bool) -> void:
	for ag: TrafficAgent in _agents:
		if ag != null and ag.root != null and is_instance_valid(ag.root):
			if immediate_free or not is_inside_tree():
				ag.root.free()
			else:
				ag.root.queue_free()
	_agents.clear()
	_starship_agents.clear()
	if _starship_mmi != null and is_instance_valid(_starship_mmi):
		if immediate_free or not is_inside_tree():
			_starship_mmi.free()
		else:
			_starship_mmi.queue_free()
	_starship_mmi = null


# ==============================================================================
# 8B. Autonomous Inner-Campus Purdue Starship Delivery Fleet (10 GPU-Instanced Bots)
# ==============================================================================

func _build_starship_routes() -> void:
	_starship_routes.clear()
	var ym: float = _Y_MALLS
	# Loop 0: Centennial Mall Pedestrian Delivery Loop (X=61.4 / 68.6, Z in [-96, +168])
	_starship_routes.append(_compile_arterial_loop_z(&"centennial_mall", -96.0, 168.0, 61.4, 68.6, ym, 3.2, 18))
	# Loop 1: Engineering Mall East & BHEE Courtyard Loop (clear of Witt r=8m & Fountain r=25m)
	_starship_routes.append(_compile_closed_bezier_route(&"centennial_mall", [
		_seg_line(Vector3(73.0, ym, -134.0), Vector3(132.0, ym, -134.0), 10),
		_seg_fillet(Vector3(132.0, ym, -134.0), Vector3(1.0, 0.0, 0.0), Vector3(154.0, ym, -118.0), Vector3(0.0, 0.0, 1.0), 6),
		_seg_line(Vector3(154.0, ym, -118.0), Vector3(154.0, ym, -90.0), 8),
		_seg_fillet(Vector3(154.0, ym, -90.0), Vector3(0.0, 0.0, 1.0), Vector3(134.0, ym, -78.0), Vector3(-1.0, 0.0, 0.0), 6),
		_seg_line(Vector3(134.0, ym, -78.0), Vector3(84.0, ym, -78.0), 10),
		_seg_fillet(Vector3(84.0, ym, -78.0), Vector3(-1.0, 0.0, 0.0), Vector3(73.0, ym, -94.0), Vector3(0.0, 0.0, -1.0), 6),
		_seg_line(Vector3(73.0, ym, -94.0), Vector3(73.0, ym, -134.0), 8),
	]))
	# Loop 2: Hello Walk & Memorial Mall East Border Loop (right beside Bell Tower South & Free-Roam Spawn!)
	_starship_routes.append(_compile_arterial_loop_x(&"hello_walk", -72.0, 52.0, 52.2, 47.8, ym, 2.8, 16))
	# Loop 3: Third Street Starship Strip Loop (outer curb edges along Third St)
	_starship_routes.append(_compile_arterial_loop_x(&"third_street", -345.0, -202.0, -20.8, -29.2, _Y_ROADS, 3.2, 16))


func _spawn_starship_fleet() -> void:
	_starship_agents.clear()
	if _starship_mmi != null and is_instance_valid(_starship_mmi):
		if is_inside_tree():
			_starship_mmi.queue_free()
		else:
			_starship_mmi.free()
		_starship_mmi = null
	if _starship_routes.is_empty():
		return
	var presets: Array[Dictionary] = [
		{"route": 0, "frac": 0.08, "speed": 2.65},
		{"route": 0, "frac": 0.42, "speed": 2.45},
		{"route": 0, "frac": 0.76, "speed": 2.55},
		{"route": 1, "frac": 0.12, "speed": 2.35},
		{"route": 1, "frac": 0.46, "speed": 2.50},
		{"route": 1, "frac": 0.80, "speed": 2.40},
		{"route": 2, "frac": 0.18, "speed": 2.30},
		{"route": 2, "frac": 0.68, "speed": 2.45},
		{"route": 3, "frac": 0.22, "speed": 2.55},
		{"route": 3, "frac": 0.72, "speed": 2.45},
	]
	for p: Dictionary in presets:
		var r_idx: int = clampi(int(p["route"]), 0, _starship_routes.size() - 1)
		var total_len: float = float(_starship_routes[r_idx]["total_len"])
		var bot := StarshipAgent.new()
		bot.route_idx = r_idx
		bot.dist = clampf(float(p["frac"]), 0.0, 0.99) * total_len
		bot.speed = float(p["speed"])
		_starship_agents.append(bot)

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "StarshipDeliveryFleetMMI"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = 0.0
	mmi.visible = _enabled

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _get_or_build_starship_mesh()
	mm.instance_count = _starship_agents.size()
	mmi.multimesh = mm
	add_child(mmi)
	_starship_mmi = mmi
	_step_starship_fleet(0.0)


func _step_starship_fleet(dt: float) -> void:
	if _starship_agents.is_empty() or _starship_mmi == null or not is_instance_valid(_starship_mmi):
		return
	var mm: MultiMesh = _starship_mmi.multimesh
	if mm == null:
		return
	var mg: Script = _math_geo()
	for i: int in range(_starship_agents.size()):
		var bot: StarshipAgent = _starship_agents[i]
		var route: Dictionary = _starship_routes[bot.route_idx]
		var total_len: float = float(route["total_len"])
		if dt > 0.0:
			if bot.emp_timer > 0.0:
				bot.emp_timer = maxf(0.0, bot.emp_timer - dt)
			else:
				bot.dist = fposmod(bot.dist + bot.speed * dt, total_len)
		var sample: Dictionary = _sample_route(route, bot.dist)
		var pos: Vector3 = sample["pos"] as Vector3
		var tan_v: Vector3 = sample["tangent"] as Vector3
		pos.x = clampf(pos.x, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
		pos.z = clampf(pos.z, -CAMPUS_CLAMP_XZ, CAMPUS_CLAMP_XZ)
		var b: Basis
		if mg != null:
			b = mg.call(&"compute_up_stabilized_frame", tan_v, Vector3.UP) as Basis
		else:
			var fwd_fb: Vector3 = tan_v.normalized() if tan_v.length_squared() > 1e-6 else Vector3.FORWARD
			var right_fb: Vector3 = fwd_fb.cross(Vector3.UP).normalized()
			b = Basis(right_fb, Vector3.UP, -fwd_fb)
		if pos.is_finite() and b.is_finite():
			bot.position = pos
			bot.forward = -b.z
			mm.set_instance_transform(i, Transform3D(b, pos))


func _get_or_build_starship_mesh() -> ArrayMesh:
	var cache_key: StringName = &"traffic_starship_bot"
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh

	var b_body: Dictionary = _new_buf()
	var b_trim: Dictionary = _new_buf()
	var b_flag: Dictionary = _new_buf()
	var b_led: Dictionary = _new_buf()

	# White insulated delivery cooler hull (0.56W x 0.42H x 0.72L, grounded above 6 tires)
	_add_chamfer_prism(b_body, -0.28, 0.28, 0.16, 0.56, -0.36, 0.36, 0.06)
	# Dark lower chassis, 6 compact rubber wheels, sensor bumper & tall flag pole
	_add_box(b_trim, Vector3(-0.24, 0.08, -0.32), Vector3(0.24, 0.18, 0.32))
	for wz: float in [-0.24, 0.0, 0.24]:
		_add_wheel_x(b_trim, Vector3(-0.29, 0.085, wz), 0.085, 0.055, 8)
		_add_wheel_x(b_trim, Vector3(0.29, 0.085, wz), 0.085, 0.055, 8)
	_add_cylinder_y(b_trim, Vector3(0.18, 0.54, 0.26), 0.012, 0.72, 6)
	# High-visibility safety orange pennant flag at Y=1.12..1.26m
	_add_box(b_flag, Vector3(0.17, 1.10, 0.27), Vector3(0.20, 1.25, 0.46))
	# Warm front LED safety bar & rear crimson status bar
	_add_box(b_led, Vector3(-0.20, 0.44, -0.37), Vector3(0.20, 0.49, -0.355))

	var body_mat := _material_cache.get(&"starship_body", null) as StandardMaterial3D
	if body_mat == null:
		body_mat = StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.88, 0.90, 0.92, 1.0)
		body_mat.roughness = 0.28
		body_mat.metallic = 0.08
		body_mat.clearcoat_enabled = true
		body_mat.clearcoat = 0.65
		body_mat.clearcoat_roughness = 0.14
		_material_cache[&"starship_body"] = body_mat

	var trim_mat := _material_cache.get(&"starship_trim", null) as StandardMaterial3D
	if trim_mat == null:
		trim_mat = StandardMaterial3D.new()
		trim_mat.albedo_color = Color(0.10, 0.11, 0.13, 1.0)
		trim_mat.roughness = 0.58
		trim_mat.metallic = 0.20
		_material_cache[&"starship_trim"] = trim_mat

	var flag_mat := _material_cache.get(&"starship_flag", null) as StandardMaterial3D
	if flag_mat == null:
		flag_mat = StandardMaterial3D.new()
		flag_mat.albedo_color = Color(0.98, 0.44, 0.08, 1.0)
		flag_mat.emission_enabled = true
		flag_mat.emission = Color(1.0, 0.46, 0.10, 1.0)
		flag_mat.emission_energy_multiplier = 0.85
		flag_mat.roughness = 0.45
		_material_cache[&"starship_flag"] = flag_mat

	var led_mat := _material_cache.get(&"starship_led", null) as StandardMaterial3D
	if led_mat == null:
		led_mat = StandardMaterial3D.new()
		led_mat.albedo_color = Color(1.0, 0.84, 0.48, 1.0)
		led_mat.emission_enabled = true
		led_mat.emission = Color(1.0, 0.84, 0.48, 1.0)
		led_mat.emission_energy_multiplier = 2.0
		_material_cache[&"starship_led"] = led_mat

	var mesh := ArrayMesh.new()
	mesh = _commit_mesh(b_body, mesh, body_mat)
	mesh = _commit_mesh(b_trim, mesh, trim_mat)
	mesh = _commit_mesh(b_flag, mesh, flag_mat)
	mesh = _commit_mesh(b_led, mesh, led_mat)
	_mesh_cache[cache_key] = mesh
	return mesh


# ==============================================================================
# 9. Sculpted Procedural Campus Fleet Mesh & Material Builders (-Z Forward, CW)
# ==============================================================================

func _get_or_build_vehicle_mesh(archetype: StringName) -> ArrayMesh:
	var cache_key: StringName = StringName("traffic_" + String(archetype))
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh

	var builder := func() -> ArrayMesh:
		return _build_vehicle_archetype_mesh(archetype)

	if is_inside_tree():
		var reg: Node = get_node_or_null("/root/AssetRegistry")
		if reg != null and reg.has_method(&"get_mesh"):
			var reg_mesh: Variant = reg.call(&"get_mesh", cache_key, builder)
			if reg_mesh is ArrayMesh:
				_mesh_cache[cache_key] = reg_mesh
				return reg_mesh as ArrayMesh

	var built: ArrayMesh = builder.call()
	_mesh_cache[cache_key] = built
	return built


func _get_archetype_light_spec(archetype: StringName) -> Dictionary:
	match archetype:
		&"silver_loop_bus":
			return {
				"z_front": -4.15,
				"z_rear": 4.12,
				"head_x": 0.82,
				"head_y": 0.77,
				"tail_x": 0.64,
				"tail_y": 0.96,
				"sheen_front_w": 3.8,
				"sheen_front_len": 12.5,
				"sheen_rear_w": 3.1,
				"sheen_rear_len": 6.0,
				"shadow_size": Vector2(2.70, 8.70),
			}
		&"pupd_cruiser":
			return {
				"z_front": -2.45,
				"z_rear": 2.34,
				"head_x": 0.67,
				"head_y": 0.70,
				"tail_x": 0.525,
				"tail_y": 0.78,
				"sheen_front_w": 3.2,
				"sheen_front_len": 11.5,
				"sheen_rear_w": 2.6,
				"sheen_rear_len": 5.6,
				"shadow_size": Vector2(2.35, 5.15),
			}
		&"campus_van":
			return {
				"z_front": -2.49,
				"z_rear": 2.48,
				"head_x": 0.67,
				"head_y": 0.745,
				"tail_x": 0.525,
				"tail_y": 0.92,
				"sheen_front_w": 3.2,
				"sheen_front_len": 11.5,
				"sheen_rear_w": 2.6,
				"sheen_rear_len": 5.6,
				"shadow_size": Vector2(2.35, 5.35),
			}
		_:
			return {
				"z_front": -2.26,
				"z_rear": 2.25,
				"head_x": 0.63,
				"head_y": 0.65,
				"tail_x": 0.49,
				"tail_y": 0.76,
				"sheen_front_w": 3.2,
				"sheen_front_len": 11.5,
				"sheen_rear_w": 2.6,
				"sheen_rear_len": 5.6,
				"shadow_size": Vector2(2.25, 4.90),
			}


func _get_or_build_taillight_mesh(archetype: StringName) -> ArrayMesh:
	var cache_key: StringName = StringName("traffic_tail_" + String(archetype))
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var z_rear: float = 2.24
	var y_tail: float = 0.76
	var half_w: float = 0.78
	var bar_h: float = 0.16
	match archetype:
		&"silver_loop_bus":
			z_rear = 4.10
			y_tail = 0.96
			half_w = 1.02
			bar_h = 0.20
		&"pupd_cruiser":
			z_rear = 2.34
			y_tail = 0.78
			half_w = 0.84
			bar_h = 0.16
		&"campus_van":
			z_rear = 2.45
			y_tail = 0.92
			half_w = 0.84
			bar_h = 0.21
		_:
			pass
	var buf: Dictionary = _new_buf()
	_add_box(buf, Vector3(-half_w, y_tail - bar_h * 0.5, z_rear - 0.04), Vector3(-half_w * 0.25, y_tail + bar_h * 0.5, z_rear + 0.02))
	_add_box(buf, Vector3(half_w * 0.25, y_tail - bar_h * 0.5, z_rear - 0.04), Vector3(half_w, y_tail + bar_h * 0.5, z_rear + 0.02))
	var mesh: ArrayMesh = _commit_mesh(buf, null, _get_material(&"taillight_cruise"))
	_mesh_cache[cache_key] = mesh
	return mesh


func _get_or_build_road_sheen_mesh(archetype: StringName) -> ArrayMesh:
	var cache_key: StringName = StringName("traffic_sheen_" + String(archetype))
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var spec: Dictionary = _get_archetype_light_spec(archetype)
	var z_front: float = float(spec["z_front"])
	var z_rear: float = float(spec["z_rear"])
	var fw: float = float(spec["sheen_front_w"]) * 0.5
	var flen: float = float(spec["sheen_front_len"])
	var rw: float = float(spec["sheen_rear_w"]) * 0.5
	var rlen: float = float(spec["sheen_rear_len"])
	var y_sheen: float = 0.028

	# S0: Forward headlight wet-asphalt reflection quad (2 tris, +Y outward CW, UV.y = 1 near bumper -> 0 far ahead).
	var fwd_buf: Dictionary = _new_buf()
	var fz0: float = z_front - flen
	var fz1: float = z_front - 0.35
	_add_quad(
		fwd_buf,
		Vector3(-fw, y_sheen, fz0),
		Vector3(fw, y_sheen, fz0),
		Vector3(fw, y_sheen, fz1),
		Vector3(-fw, y_sheen, fz1),
		Vector3.UP
	)

	# S1: Rear taillight wet-asphalt reflection quad (2 tris, +Y outward CW, UV.y = 0 near bumper -> 1 far behind).
	var rear_buf: Dictionary = _new_buf()
	var rz0: float = z_rear + 0.25
	var rz1: float = z_rear + rlen
	_add_quad(
		rear_buf,
		Vector3(-rw, y_sheen, rz0),
		Vector3(rw, y_sheen, rz0),
		Vector3(rw, y_sheen, rz1),
		Vector3(-rw, y_sheen, rz1),
		Vector3.UP
	)

	var is_xenon: bool = (archetype == &"pupd_cruiser")
	var mesh := ArrayMesh.new()
	mesh = _commit_mesh(fwd_buf, mesh, _get_road_sheen_material(false, is_xenon))
	mesh = _commit_mesh(rear_buf, mesh, _get_road_sheen_material(true, false))
	_mesh_cache[cache_key] = mesh
	return mesh


func _get_or_build_light_aureole_mesh(archetype: StringName) -> ArrayMesh:
	var cache_key: StringName = StringName("traffic_aureole_" + String(archetype))
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var spec: Dictionary = _get_archetype_light_spec(archetype)
	var z_front: float = float(spec["z_front"]) - 0.07
	var z_rear: float = float(spec["z_rear"]) + 0.07
	var hx_pos: float = float(spec["head_x"])
	var hy_pos: float = float(spec["head_y"])
	var tx_pos: float = float(spec["tail_x"])
	var ty_pos: float = float(spec["tail_y"])

	# S0: Twin front headlamp mist aureoles (0.68 x 0.48 m) facing -Z (CW, cull_back -> oncoming ONLY).
	var fwd_buf: Dictionary = _new_buf()
	var fhw: float = 0.34
	var fhh: float = 0.24
	for sign_x: float in [-1.0, 1.0]:
		var cx: float = sign_x * hx_pos
		_add_quad(
			fwd_buf,
			Vector3(cx - fhw, hy_pos - fhh, z_front),
			Vector3(cx + fhw, hy_pos - fhh, z_front),
			Vector3(cx + fhw, hy_pos + fhh, z_front),
			Vector3(cx - fhw, hy_pos + fhh, z_front),
			Vector3.FORWARD
		)

	# S1: Twin rear taillight mist aureoles (0.68 x 0.38 m) facing +Z (CW, cull_back -> receding ONLY).
	var rear_buf: Dictionary = _new_buf()
	var rhw: float = 0.34
	var rhh: float = 0.19
	for sign_x: float in [-1.0, 1.0]:
		var cx: float = sign_x * tx_pos
		_add_quad(
			rear_buf,
			Vector3(cx + rhw, ty_pos - rhh, z_rear),
			Vector3(cx - rhw, ty_pos - rhh, z_rear),
			Vector3(cx - rhw, ty_pos + rhh, z_rear),
			Vector3(cx + rhw, ty_pos + rhh, z_rear),
			Vector3.BACK
		)

	var is_xenon: bool = (archetype == &"pupd_cruiser")
	var mesh := ArrayMesh.new()
	mesh = _commit_mesh(fwd_buf, mesh, _get_light_aureole_material(false, is_xenon))
	mesh = _commit_mesh(rear_buf, mesh, _get_light_aureole_material(true, false))
	_mesh_cache[cache_key] = mesh
	return mesh


func _get_or_build_underbody_shadow_mesh(archetype: StringName) -> PlaneMesh:
	var cache_key: StringName = StringName("traffic_shadow_" + String(archetype))
	if _mesh_cache.has(cache_key) and _mesh_cache[cache_key] is PlaneMesh:
		return _mesh_cache[cache_key] as PlaneMesh
	var spec: Dictionary = _get_archetype_light_spec(archetype)
	var plane := PlaneMesh.new()
	plane.size = spec["shadow_size"] as Vector2
	plane.material = _get_underbody_shadow_material()
	_mesh_cache[cache_key] = plane
	return plane


func _get_or_build_siren_mesh() -> ArrayMesh:
	var cache_key: StringName = &"traffic_pupd_siren"
	if _mesh_cache.has(cache_key):
		return _mesh_cache[cache_key] as ArrayMesh
	var buf: Dictionary = _new_buf()
	_add_chamfer_prism(buf, -0.58, 0.58, 1.46, 1.56, -0.35, 0.12, 0.04)
	var mesh: ArrayMesh = _commit_mesh(buf, null, _get_material(&"siren_idle"))
	_mesh_cache[cache_key] = mesh
	return mesh


func _build_vehicle_archetype_mesh(archetype: StringName) -> ArrayMesh:
	var body_buf: Dictionary = _new_buf()
	var glass_buf: Dictionary = _new_buf()
	var trim_buf: Dictionary = _new_buf()
	var accent_buf: Dictionary = _new_buf()
	var wheel_buf: Dictionary = _new_buf()
	var head_buf: Dictionary = _new_buf()

	var body_mat_key: StringName = &"body_obsidian"
	var accent_mat_key: StringName = &"accent_gold"

	match archetype:
		&"silver_loop_bus":
			body_mat_key = &"body_silver"
			# Main lower & mid transit coach hull (8.2m L x 2.34m W x 2.70m H).
			_add_chamfer_prism(body_buf, -1.16, 1.16, 0.42, 1.24, -4.08, 4.08, 0.09)
			_add_chamfer_prism(body_buf, -1.13, 1.13, 1.24, 2.58, -3.96, 4.02, 0.11)
			# Roof HVAC pod + autonomous transit LIDAR sensor puck.
			_add_chamfer_prism(trim_buf, -0.78, 0.78, 2.58, 2.74, -2.10, 1.85, 0.06)
			_add_cylinder_y(trim_buf, Vector3(0.0, 2.74, -3.15), 0.22, 0.12, 10)
			# Bumpers & lower skirt trim.
			_add_chamfer_prism(trim_buf, -1.18, 1.18, 0.30, 0.50, -4.14, -3.86, 0.05)
			_add_chamfer_prism(trim_buf, -1.18, 1.18, 0.30, 0.50, 3.86, 4.12, 0.05)
			# Panoramic windshield & side transit windows.
			_add_box(glass_buf, Vector3(-1.04, 1.32, -4.04), Vector3(1.04, 2.32, -3.92))
			_add_box(glass_buf, Vector3(-1.15, 1.36, -3.35), Vector3(-1.11, 2.26, 3.45))
			_add_box(glass_buf, Vector3(1.11, 1.36, -3.35), Vector3(1.15, 2.26, 3.45))
			_add_box(glass_buf, Vector3(-0.96, 1.44, 3.98), Vector3(0.96, 2.20, 4.05))
			# Iconic Old Gold Silver Loop transit beltline stripe + destination header.
			_add_box(accent_buf, Vector3(-1.18, 1.12, -3.92), Vector3(1.18, 1.30, 3.96))
			_add_box(head_buf, Vector3(-0.78, 2.34, -4.02), Vector3(0.78, 2.50, -3.94))
			# Dual warm 3200K transit bus headlights (+4 cm vertical thickness for 110-260m readability).
			_add_box(head_buf, Vector3(-1.02, 0.66, -4.12), Vector3(-0.62, 0.88, -4.04))
			_add_box(head_buf, Vector3(0.62, 0.66, -4.12), Vector3(1.02, 0.88, -4.04))
			# 4 heavy transit wheels (r = 0.48m, touching Y = 0.0).
			_add_wheel_set(wheel_buf, 1.06, -2.55, 2.55, 0.48, 0.28)

		&"pupd_cruiser":
			body_mat_key = &"body_obsidian"
			accent_mat_key = &"body_white"
			# Lower cruiser chassis (4.68m L x 1.96m W x 1.46m H).
			_add_chamfer_prism(body_buf, -0.96, 0.96, 0.30, 0.86, -2.32, 2.32, 0.08)
			# Sloped hood & trunk.
			_add_tapered_cabin(body_buf, -0.92, 0.92, -0.84, 0.84, 0.84, 0.96, -2.26, -0.82, -2.18, -0.80)
			# Crisp white interceptor doors & roof cap.
			_add_box(accent_buf, Vector3(-0.98, 0.44, -0.86), Vector3(0.98, 0.88, 0.92))
			_add_tapered_cabin(accent_buf, -0.84, 0.84, -0.72, 0.72, 0.88, 1.44, -0.88, 1.18, -0.42, 0.72)
			# Raked windshield + side windows + rear glass.
			_add_tapered_cabin(glass_buf, -0.85, 0.85, -0.73, 0.73, 0.92, 1.38, -0.92, 1.12, -0.44, 0.68)
			# Heavy steel PUPD front pit-bumper & rear diffuser.
			_add_box(trim_buf, Vector3(-0.74, 0.30, -2.44), Vector3(0.74, 0.78, -2.30))
			_add_box(trim_buf, Vector3(-0.98, 0.24, -2.34), Vector3(0.98, 0.42, -2.18))
			_add_box(trim_buf, Vector3(-0.96, 0.24, 2.18), Vector3(0.96, 0.44, 2.34))
			# Crisp xenon PUPD LED headlights (+4 cm vertical thickness).
			_add_box(head_buf, Vector3(-0.88, 0.62, -2.35), Vector3(-0.46, 0.78, -2.27))
			_add_box(head_buf, Vector3(0.46, 0.62, -2.35), Vector3(0.88, 0.78, -2.27))
			_add_wheel_set(wheel_buf, 0.88, -1.44, 1.44, 0.35, 0.24)

		&"campus_van":
			body_mat_key = &"body_slate"
			# Facilities utility van (4.90m L x 1.94m W x 2.02m H).
			_add_chamfer_prism(body_buf, -0.96, 0.96, 0.34, 1.06, -2.42, 2.44, 0.08)
			_add_tapered_cabin(body_buf, -0.93, 0.93, -0.86, 0.86, 1.04, 1.96, -1.78, 2.42, -1.42, 2.36)
			# Windshield & cab door glass.
			_add_tapered_cabin(glass_buf, -0.88, 0.88, -0.80, 0.80, 1.10, 1.84, -1.82, -0.58, -1.44, -0.60)
			# Roof utility rack + Purdue gold facilities stripe.
			_add_box(trim_buf, Vector3(-0.80, 1.96, -0.85), Vector3(-0.72, 2.08, 2.15))
			_add_box(trim_buf, Vector3(0.72, 1.96, -0.85), Vector3(0.80, 2.08, 2.15))
			_add_box(trim_buf, Vector3(-0.78, 1.98, 0.10), Vector3(0.78, 2.05, 0.20))
			_add_box(trim_buf, Vector3(-0.78, 1.98, 1.45), Vector3(0.78, 2.05, 1.55))
			_add_box(trim_buf, Vector3(-0.98, 0.28, -2.48), Vector3(0.98, 0.48, -2.32))
			_add_box(trim_buf, Vector3(-0.98, 0.28, 2.34), Vector3(0.98, 0.48, 2.48))
			_add_box(accent_buf, Vector3(-0.98, 0.88, -1.65), Vector3(0.98, 1.04, 2.38))
			# Warm 3200K headlights (+3 cm vertical thickness) + roof beacon.
			_add_box(head_buf, Vector3(-0.86, 0.65, -2.45), Vector3(-0.48, 0.84, -2.38))
			_add_box(head_buf, Vector3(0.48, 0.65, -2.45), Vector3(0.86, 0.84, -2.38))
			_add_cylinder_y(head_buf, Vector3(0.0, 1.98, -1.05), 0.11, 0.11, 8)
			_add_wheel_set(wheel_buf, 0.88, -1.52, 1.50, 0.37, 0.24)

		_:
			# Sleek Purdue Campus EV Fastback (4.45m L x 1.86m W x 1.38m H) in 3 liveries.
			if archetype == &"campus_sedan_gold":
				body_mat_key = &"body_gold"
			elif archetype == &"campus_sedan_slate":
				body_mat_key = &"body_slate"
			else:
				body_mat_key = &"body_obsidian"
			_add_chamfer_prism(body_buf, -0.92, 0.92, 0.28, 0.80, -2.22, 2.22, 0.08)
			# Sculpted hood slope.
			_add_tapered_cabin(body_buf, -0.88, 0.88, -0.82, 0.82, 0.78, 0.90, -2.16, -0.78, -2.06, -0.74)
			# Aerodynamic fastback greenhouse.
			_add_tapered_cabin(body_buf, -0.82, 0.82, -0.68, 0.68, 0.82, 1.38, -0.84, 1.48, -0.34, 0.66)
			_add_tapered_cabin(glass_buf, -0.83, 0.83, -0.69, 0.69, 0.86, 1.32, -0.88, 1.40, -0.36, 0.62)
			# Front splitter, side rockers, rear diffuser.
			_add_box(trim_buf, Vector3(-0.94, 0.22, -2.26), Vector3(0.94, 0.36, -2.05))
			_add_box(trim_buf, Vector3(-0.94, 0.22, 2.06), Vector3(0.94, 0.38, 2.25))
			_add_box(accent_buf, Vector3(-0.94, 0.42, -1.12), Vector3(0.94, 0.48, 1.12))
			# Warm 3200K EV headlamp blades (0.14m tall for crisp 2-3 px readability at 110-260m).
			_add_box(head_buf, Vector3(-0.84, 0.58, -2.25), Vector3(-0.42, 0.72, -2.17))
			_add_box(head_buf, Vector3(0.42, 0.58, -2.25), Vector3(0.84, 0.72, -2.17))
			_add_wheel_set(wheel_buf, 0.84, -1.38, 1.38, 0.33, 0.22)

	var head_mat_key: StringName = &"headlight_xenon" if archetype == &"pupd_cruiser" else &"headlight_warm"
	var mesh := ArrayMesh.new()
	mesh = _commit_mesh(body_buf, mesh, _get_material(body_mat_key))
	mesh = _commit_mesh(glass_buf, mesh, _get_material(&"glass_tinted"))
	mesh = _commit_mesh(trim_buf, mesh, _get_material(&"trim_dark"))
	mesh = _commit_mesh(accent_buf, mesh, _get_material(accent_mat_key))
	mesh = _commit_mesh(wheel_buf, mesh, _get_material(&"tire_rubber"))
	mesh = _commit_mesh(head_buf, mesh, _get_material(head_mat_key))
	return mesh


func _get_material(key: StringName) -> StandardMaterial3D:
	if _material_cache.has(key) and _material_cache[key] is StandardMaterial3D:
		return _material_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	match key:
		&"body_obsidian":
			mat.albedo_color = Color(0.08, 0.09, 0.12)
			mat.metallic = 0.65
			mat.roughness = 0.24
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.85
			mat.clearcoat_roughness = 0.12
		&"body_gold":
			mat.albedo_color = Color(0.76, 0.64, 0.38)
			mat.metallic = 0.75
			mat.roughness = 0.26
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.80
			mat.clearcoat_roughness = 0.14
		&"body_slate":
			mat.albedo_color = Color(0.18, 0.25, 0.34)
			mat.metallic = 0.55
			mat.roughness = 0.28
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.75
			mat.clearcoat_roughness = 0.16
		&"body_silver":
			mat.albedo_color = Color(0.68, 0.71, 0.75)
			mat.metallic = 0.72
			mat.roughness = 0.28
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.70
		&"body_white":
			mat.albedo_color = Color(0.90, 0.91, 0.93)
			mat.metallic = 0.25
			mat.roughness = 0.26
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.80
		&"accent_gold":
			mat.albedo_color = Color(0.84, 0.69, 0.34)
			mat.metallic = 0.82
			mat.roughness = 0.26
		&"glass_tinted":
			mat.albedo_color = Color(0.04, 0.06, 0.09)
			mat.metallic = 0.15
			mat.roughness = 0.08
			mat.clearcoat_enabled = true
			mat.clearcoat = 1.0
			mat.clearcoat_roughness = 0.05
		&"trim_dark":
			mat.albedo_color = Color(0.11, 0.12, 0.14)
			mat.metallic = 0.35
			mat.roughness = 0.65
		&"tire_rubber":
			mat.albedo_color = Color(0.07, 0.07, 0.08)
			mat.metallic = 0.05
			mat.roughness = 0.88
		&"headlight_warm":
			mat.albedo_color = Color(1.0, 0.92, 0.76)
			mat.emission_enabled = true
			mat.emission = Color(1.00, 0.84, 0.56)
			mat.emission_energy_multiplier = 4.2
			mat.roughness = 0.15
		&"headlight_xenon":
			mat.albedo_color = Color(0.95, 0.97, 1.00)
			mat.emission_enabled = true
			mat.emission = Color(0.94, 0.96, 1.00)
			mat.emission_energy_multiplier = 4.4
			mat.roughness = 0.15
		&"taillight_cruise":
			mat.albedo_color = Color(0.88, 0.08, 0.05)
			mat.emission_enabled = true
			mat.emission = Color(1.00, 0.09, 0.05)
			mat.emission_energy_multiplier = 3.6
		&"taillight_brake":
			mat.albedo_color = Color(1.00, 0.12, 0.06)
			mat.emission_enabled = true
			mat.emission = Color(1.00, 0.12, 0.06)
			mat.emission_energy_multiplier = 6.0
		&"siren_idle":
			mat.albedo_color = Color(0.16, 0.22, 0.30)
			mat.emission_enabled = true
			mat.emission = Color(0.18, 0.45, 0.95)
			mat.emission_energy_multiplier = 1.2
		&"siren_red":
			mat.albedo_color = Color(1.0, 0.12, 0.12)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.10, 0.12)
			mat.emission_energy_multiplier = 7.5
		&"siren_blue":
			mat.albedo_color = Color(0.12, 0.45, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.10, 0.48, 1.0)
			mat.emission_energy_multiplier = 7.5
		_:
			mat.albedo_color = Color(0.5, 0.5, 0.5)
	_material_cache[key] = mat
	return mat


func _get_inline_shader(key: StringName, code: String) -> Shader:
	if _shader_cache.has(key) and _shader_cache[key] is Shader:
		return _shader_cache[key] as Shader
	var sh := Shader.new()
	sh.code = code
	_shader_cache[key] = sh
	return sh


func _get_road_sheen_material(is_rear: bool, is_xenon: bool) -> ShaderMaterial:
	var key: StringName = &"sheen_rear" if is_rear else (&"sheen_fwd_xenon" if is_xenon else &"sheen_fwd_warm")
	if _material_cache.has(key) and _material_cache[key] is ShaderMaterial:
		return _material_cache[key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = _get_inline_shader(&"road_sheen", _ROAD_SHEEN_SHADER_CODE)
	if is_rear:
		mat.set_shader_parameter(&"sheen_color", Color(1.00, 0.10, 0.06))
		mat.set_shader_parameter(&"sheen_energy", 0.95)
		mat.set_shader_parameter(&"peak_alpha", 0.12)
		mat.set_shader_parameter(&"lamp_sep", 0.21)
		mat.set_shader_parameter(&"beam_spread", 0.14)
		mat.set_shader_parameter(&"flip_z", 1.0)
	elif is_xenon:
		mat.set_shader_parameter(&"sheen_color", Color(0.92, 0.95, 1.00))
		mat.set_shader_parameter(&"sheen_energy", 0.85)
		mat.set_shader_parameter(&"peak_alpha", 0.16)
		mat.set_shader_parameter(&"lamp_sep", 0.22)
		mat.set_shader_parameter(&"beam_spread", 0.16)
		mat.set_shader_parameter(&"flip_z", 0.0)
	else:
		mat.set_shader_parameter(&"sheen_color", Color(1.00, 0.82, 0.52))
		mat.set_shader_parameter(&"sheen_energy", 0.85)
		mat.set_shader_parameter(&"peak_alpha", 0.16)
		mat.set_shader_parameter(&"lamp_sep", 0.22)
		mat.set_shader_parameter(&"beam_spread", 0.16)
		mat.set_shader_parameter(&"flip_z", 0.0)
	_material_cache[key] = mat
	return mat


func _get_light_aureole_material(is_rear: bool, is_xenon: bool) -> ShaderMaterial:
	var key: StringName = &"aureole_rear" if is_rear else (&"aureole_fwd_xenon" if is_xenon else &"aureole_fwd_warm")
	if _material_cache.has(key) and _material_cache[key] is ShaderMaterial:
		return _material_cache[key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = _get_inline_shader(&"light_aureole", _LIGHT_AUREOLE_SHADER_CODE)
	if is_rear:
		mat.set_shader_parameter(&"aureole_color", Color(1.00, 0.09, 0.05))
		mat.set_shader_parameter(&"aureole_energy", 1.05)
		mat.set_shader_parameter(&"peak_alpha", 0.18)
	elif is_xenon:
		mat.set_shader_parameter(&"aureole_color", Color(0.94, 0.96, 1.00))
		mat.set_shader_parameter(&"aureole_energy", 0.95)
		mat.set_shader_parameter(&"peak_alpha", 0.22)
	else:
		mat.set_shader_parameter(&"aureole_color", Color(1.00, 0.84, 0.56))
		mat.set_shader_parameter(&"aureole_energy", 0.95)
		mat.set_shader_parameter(&"peak_alpha", 0.22)
	_material_cache[key] = mat
	return mat


func _get_underbody_shadow_material() -> Material:
	var key: StringName = &"underbody_shadow"
	if _material_cache.has(key) and _material_cache[key] is Material:
		return _material_cache[key] as Material
	var shadow_mat: Material = null
	if ResourceLoader.exists("res://materials/MaterialLibrary.gd"):
		var res: Resource = ResourceLoader.load("res://materials/MaterialLibrary.gd")
		if res is Script and (res as Script).has_method(&"get_contact_ao_shadow"):
			var sv: Variant = (res as Script).call(&"get_contact_ao_shadow")
			if sv is Material:
				shadow_mat = sv as Material
	if shadow_mat == null:
		var fallback := StandardMaterial3D.new()
		fallback.vertex_color_use_as_albedo = false
		fallback.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback.albedo_color = Color(0.04, 0.05, 0.07, 0.42)
		fallback.disable_fog = true
		fallback.cull_mode = BaseMaterial3D.CULL_BACK
		shadow_mat = fallback
	_material_cache[key] = shadow_mat
	return shadow_mat


# ==============================================================================
# 10. Verified Outward CW Procedural Geometry Primitives
# ==============================================================================

func _new_buf() -> Dictionary:
	return {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"indices": PackedInt32Array(),
	}


func _add_quad(
	buf: Dictionary,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	out_hint: Vector3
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
	idxs.append(base)
	idxs.append(base + 1)
	idxs.append(base + 2)
	idxs.append(base)
	idxs.append(base + 2)
	idxs.append(base + 3)
	buf["vertices"] = verts
	buf["normals"] = norms
	buf["uvs"] = uvs
	buf["indices"] = idxs


func _add_tri(
	buf: Dictionary,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	out_hint: Vector3
) -> void:
	var p0: Vector3 = a
	var p1: Vector3 = b
	var p2: Vector3 = c
	var n: Vector3 = (p2 - p0).cross(p1 - p0)
	if n.dot(out_hint) < 0.0:
		p1 = c
		p2 = b
		n = (p2 - p0).cross(p1 - p0)
	var normal: Vector3 = n.normalized() if n.length_squared() > 1e-10 else out_hint.normalized()
	var verts: PackedVector3Array = buf["vertices"]
	var norms: PackedVector3Array = buf["normals"]
	var uvs: PackedVector2Array = buf["uvs"]
	var idxs: PackedInt32Array = buf["indices"]
	var base: int = verts.size()
	verts.append(p0)
	verts.append(p1)
	verts.append(p2)
	norms.append(normal)
	norms.append(normal)
	norms.append(normal)
	uvs.append(Vector2(0.5, 0.5))
	uvs.append(Vector2(1.0, 0.5))
	uvs.append(Vector2(0.5, 1.0))
	idxs.append(base)
	idxs.append(base + 1)
	idxs.append(base + 2)
	buf["vertices"] = verts
	buf["normals"] = norms
	buf["uvs"] = uvs
	buf["indices"] = idxs


func _add_box(buf: Dictionary, bmin: Vector3, bmax: Vector3) -> void:
	_add_tapered_cabin(buf, bmin.x, bmax.x, bmin.x, bmax.x, bmin.y, bmax.y, bmin.z, bmax.z, bmin.z, bmax.z)


func _add_chamfer_prism(
	buf: Dictionary,
	x0: float,
	x1: float,
	y0: float,
	y1: float,
	z0: float,
	z1: float,
	ch: float
) -> void:
	var c: float = minf(ch, minf((x1 - x0) * 0.25, minf((y1 - y0) * 0.3, (z1 - z0) * 0.25)))
	var ym0: float = y0 + c
	var ym1: float = y1 - c
	# Bottom bevel -> mid body -> top bevel.
	_add_tapered_cabin(buf, x0 + c, x1 - c, x0, x1, y0, ym0, z0 + c, z1 - c, z0, z1)
	_add_tapered_cabin(buf, x0, x1, x0, x1, ym0, ym1, z0, z1, z0, z1)
	_add_tapered_cabin(buf, x0, x1, x0 + c, x1 - c, ym1, y1, z0, z1, z0 + c, z1 - c)


func _add_tapered_cabin(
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
	tz1: float
) -> void:
	var b00 := Vector3(bx0, y0, bz0)
	var b10 := Vector3(bx1, y0, bz0)
	var b11 := Vector3(bx1, y0, bz1)
	var b01 := Vector3(bx0, y0, bz1)
	var t00 := Vector3(tx0, y1, tz0)
	var t10 := Vector3(tx1, y1, tz0)
	var t11 := Vector3(tx1, y1, tz1)
	var t01 := Vector3(tx0, y1, tz1)
	# Top (+Y) & Bottom (-Y).
	_add_quad(buf, t00, t10, t11, t01, Vector3.UP)
	_add_quad(buf, b01, b11, b10, b00, Vector3.DOWN)
	# Front (-Z) & Rear (+Z).
	_add_quad(buf, b00, b10, t10, t00, Vector3.FORWARD)
	_add_quad(buf, b11, b01, t01, t11, Vector3.BACK)
	# Left (-X) & Right (+X).
	_add_quad(buf, b01, b00, t00, t01, Vector3.LEFT)
	_add_quad(buf, b10, b11, t11, t10, Vector3.RIGHT)


func _add_wheel_set(
	buf: Dictionary,
	half_track_x: float,
	front_z: float,
	rear_z: float,
	radius: float,
	width: float
) -> void:
	_add_wheel_x(buf, Vector3(-half_track_x, radius, front_z), radius, width, 12)
	_add_wheel_x(buf, Vector3(half_track_x, radius, front_z), radius, width, 12)
	_add_wheel_x(buf, Vector3(-half_track_x, radius, rear_z), radius, width, 12)
	_add_wheel_x(buf, Vector3(half_track_x, radius, rear_z), radius, width, 12)


func _add_wheel_x(buf: Dictionary, center: Vector3, radius: float, width: float, sides: int) -> void:
	var hw: float = width * 0.5
	var x_l: float = center.x - hw
	var x_r: float = center.x + hw
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var p_l0 := Vector3(x_l, center.y + s0 * radius, center.z + c0 * radius)
		var p_l1 := Vector3(x_l, center.y + s1 * radius, center.z + c1 * radius)
		var p_r0 := Vector3(x_r, center.y + s0 * radius, center.z + c0 * radius)
		var p_r1 := Vector3(x_r, center.y + s1 * radius, center.z + c1 * radius)
		var mid_rad := Vector3(0.0, (s0 + s1) * 0.5, (c0 + c1) * 0.5)
		_add_quad(buf, p_l0, p_r0, p_r1, p_l1, mid_rad)
		# Hub caps.
		var cl := Vector3(x_l, center.y, center.z)
		var cr := Vector3(x_r, center.y, center.z)
		_add_tri(buf, cl, p_l1, p_l0, Vector3.LEFT)
		_add_tri(buf, cr, p_r0, p_r1, Vector3.RIGHT)


func _add_cylinder_y(buf: Dictionary, base_center: Vector3, radius: float, height: float, sides: int) -> void:
	var y0: float = base_center.y
	var y1: float = base_center.y + height
	var top_c := Vector3(base_center.x, y1, base_center.z)
	for i: int in range(sides):
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var p00 := Vector3(base_center.x + cos(a0) * radius, y0, base_center.z + sin(a0) * radius)
		var p10 := Vector3(base_center.x + cos(a1) * radius, y0, base_center.z + sin(a1) * radius)
		var p01 := Vector3(p00.x, y1, p00.z)
		var p11 := Vector3(p10.x, y1, p10.z)
		var out_dir := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		_add_quad(buf, p00, p10, p11, p01, out_dir)
		_add_tri(buf, top_c, p01, p11, Vector3.UP)
