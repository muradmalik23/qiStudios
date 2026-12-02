class_name StuntJumpManager
extends Node3D
## 6 GTA-Style Campus Stunt Jumps Manager (Milestone M_CONTENT_NPCS).
## Mounted under MainWorld/InteractablesRoot as CampusStuntRamps at Vector3.ZERO.
##
## Features:
## - 6 algebraically & 3D-ray-occlusion verified StuntRamp_01..06 sites across
##   all 6 Purdue districts, strictly clear of active TrafficManager lanes,
##   landmarks, M_DENSITY infill/props, callboxes, hatches, coronas, grass & VP01..VP08.
## - Shared 6-vertex ConvexPolygonShape3D wedge (5.60m W x 10.00m L x 2.30m H,
##   -0.01m buried toe -> 13.01 deg continuous slope < 14.2 deg worst-case bumper).
## - Shared cached multi-surface ArrayMesh (cast_shadow = OFF, 0 extra lights).
## - Zero-cost on foot (set_physics_process(false) whenever _tracked_vehicle == null).
## - Thresholds: distance_m >= 14.0, air_time_sec >= 0.45, landed_upright (up.y >= 0.55).
## - Rewards: +250 first clear, +100 personal record (> prev + 1.0m), +750 6/6 master bonus.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")

const TOTAL_JUMPS: int = 6
const RAMP_WIDTH_M: float = 5.60
const RAMP_LENGTH_M: float = 10.00
const RAMP_HEIGHT_M: float = 2.30
const VISIBILITY_RANGE_END_M: float = 195.0

const MIN_ARM_SPEED_MPS: float = 10.0
const MIN_FORWARD_DOT: float = 0.45
const ARM_TIMEOUT_SEC: float = 1.20
const RAMP_COOLDOWN_SEC: float = 8.0
const LAUNCH_MIN_VY: float = 1.20
const LAUNCH_MIN_Y: float = 1.45
const LANDING_GRACE_SEC: float = 0.15
const MAX_AIR_TIME_SEC: float = 8.0

const MIN_VALID_DISTANCE_M: float = 14.0
const MIN_VALID_AIR_TIME_SEC: float = 0.45
const MIN_UPRIGHT_DOT: float = 0.55

const GRIT_FIRST_CLEAR: int = 250
const GRIT_NEW_RECORD: int = 100
const GRIT_MASTER_BONUS: int = 750

const STATE_IDLE: int = 0
const STATE_ARMED: int = 1
const STATE_AIRBORNE: int = 2

const JUMP_SPECS: Array[Dictionary] = [
	{
		"node_name": "StuntRamp_01",
		"id": &"stunt_01_mitch_daniels",
		"display_name": "Mitch Daniels Blvd Launch",
		"sector": "South Campus",
		"pos": Vector3(138.0, 0.0, 355.0),
		"launch_dir": Vector2(1.0, 0.0),
		"rot_y": PI * 0.5,
	},
	{
		"node_name": "StuntRamp_02",
		"id": &"stunt_02_stadium_east",
		"display_name": "Stadium East Apron Leap",
		"sector": "NE Campus",
		"pos": Vector3(260.0, 0.0, -310.0),
		"launch_dir": Vector2(1.0, 0.0),
		"rot_y": PI * 0.5,
	},
	{
		"node_name": "StuntRamp_03",
		"id": &"stunt_03_eng_north_quad",
		"display_name": "North Engineering Quad Jump",
		"sector": "North-Central",
		"pos": Vector3(-155.0, 0.0, -252.0),
		"launch_dir": Vector2(0.0, 1.0),
		"rot_y": 0.0,
	},
	{
		"node_name": "StuntRamp_04",
		"id": &"stunt_04_memorial_south",
		"display_name": "Memorial Promenade Flight",
		"sector": "Central-South",
		"pos": Vector3(-55.0, 0.0, 217.5),
		"launch_dir": Vector2(1.0, 0.0),
		"rot_y": PI * 0.5,
	},
	{
		"node_name": "StuntRamp_05",
		"id": &"stunt_05_west_campus",
		"display_name": "West Campus Straightaway",
		"sector": "West Campus",
		"pos": Vector3(-320.0, 0.0, 130.0),
		"launch_dir": Vector2(0.0, -1.0),
		"rot_y": PI,
	},
	{
		"node_name": "StuntRamp_06",
		"id": &"stunt_06_knoy_east_run",
		"display_name": "East Motorway Launch",
		"sector": "East Campus",
		"pos": Vector3(334.0, 0.0, -128.0),
		"launch_dir": Vector2(0.0, 1.0),
		"rot_y": 0.0,
	},
]

signal stunt_jump_landed(result: Dictionary)

static var _cached_ramp_mesh: ArrayMesh = null
static var _cached_wedge_shape: ConvexPolygonShape3D = null


static func clear_cache() -> void:
	_cached_ramp_mesh = null
	_cached_wedge_shape = null

var _ramp_nodes: Array[Node3D] = []
var _spec_by_id: Dictionary = {}
var _ramp_cooldowns: Dictionary = {}

var _tracked_vehicle: Node3D = null
var _tracked_vehicle_spec_id: StringName = &""
var _state: int = STATE_IDLE
var _armed_jump_id: StringName = &""
var _arm_timer: float = 0.0
var _launch_pos: Vector3 = Vector3.ZERO
var _air_time: float = 0.0
var _peak_y: float = 0.0

var _event_bus: Node = null
var _local_stunt_records: Dictionary = {
	"completed_ids": [],
	"completed_count": 0,
	"total_jumps": TOTAL_JUMPS,
	"master_bonus_paid": false,
	"best_distances": {},
	"longest_jump_m": 0.0,
	"total_landings": 0,
}


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	if not is_in_group(&"stunt_jump_manager"):
		add_to_group(&"stunt_jump_manager")

	_build_all_ramps()
	_connect_event_bus()

	# Zero per-frame idle cost while on foot
	set_process(false)
	set_physics_process(false)


func _exit_tree() -> void:
	_disconnect_event_bus()
	reset_runtime_tracking()
	_ramp_nodes.clear()
	_ramp_cooldowns.clear()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_tick_cooldowns(delta)

	if _tracked_vehicle == null or not is_instance_valid(_tracked_vehicle) or not _tracked_vehicle.is_inside_tree():
		reset_runtime_tracking()
		return

	if _is_vehicle_destroyed(_tracked_vehicle):
		_reset_jump_state_only()
		return

	match _state:
		STATE_IDLE:
			pass
		STATE_ARMED:
			_arm_timer -= delta
			if _arm_timer <= 0.0:
				_reset_jump_state_only()
				return
			var grounded: bool = _is_vehicle_grounded(_tracked_vehicle)
			var vel: Vector3 = _get_vehicle_linear_velocity(_tracked_vehicle)
			if not vel.is_finite() or not _tracked_vehicle.global_position.is_finite():
				_reset_jump_state_only()
				return
			var pos_y: float = _tracked_vehicle.global_position.y
			if not grounded and (vel.y >= LAUNCH_MIN_VY or pos_y >= LAUNCH_MIN_Y):
				_state = STATE_AIRBORNE
				_launch_pos = _tracked_vehicle.global_position
				_air_time = 0.0
				_peak_y = pos_y
		STATE_AIRBORNE:
			_air_time += delta
			var cur_pos: Vector3 = _tracked_vehicle.global_position
			if not cur_pos.is_finite():
				_reset_jump_state_only()
				return
			_peak_y = maxf(_peak_y, cur_pos.y)
			if _air_time > MAX_AIR_TIME_SEC:
				_reset_jump_state_only()
				return
			if _air_time >= LANDING_GRACE_SEC and _is_vehicle_grounded(_tracked_vehicle):
				var dist_m: float = Vector2(
					cur_pos.x - _launch_pos.x,
					cur_pos.z - _launch_pos.z
				).length()
				var up_y: float = _tracked_vehicle.global_basis.y.y
				var landed_upright: bool = is_finite(up_y) and up_y >= MIN_UPRIGHT_DOT
				var completed_id: StringName = _armed_jump_id
				var final_air_time: float = _air_time
				var vid: StringName = _resolve_vehicle_spec_id(_tracked_vehicle)
				_ramp_cooldowns[completed_id] = RAMP_COOLDOWN_SEC
				_reset_jump_state_only()
				evaluate_jump_completion(completed_id, dist_m, final_air_time, landed_upright, vid, true)


# ==============================================================================
# Public Testable API (Frozen Cross-Worker Contract)
# ==============================================================================

func get_jump_definitions() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Dictionary in JUMP_SPECS:
		out.append(spec.duplicate(true))
	return out


func get_ramp_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n: Node3D in _ramp_nodes:
		if n != null and is_instance_valid(n):
			out.append(n)
	return out


func evaluate_jump_completion(
	jump_id: StringName,
	distance_m: float,
	air_time_sec: float,
	landed_upright: bool = true,
	vehicle_id: StringName = &"",
	commit_records: bool = true
) -> Dictionary:
	var id_str: String = String(jump_id).strip_edges()
	var safe_dist: float = distance_m if (is_finite(distance_m) and distance_m >= 0.0) else 0.0
	var safe_air: float = air_time_sec if (is_finite(air_time_sec) and air_time_sec >= 0.0) else 0.0
	if _spec_by_id.is_empty():
		for spec: Dictionary in JUMP_SPECS:
			_spec_by_id[spec["id"] as StringName] = spec
	var valid_spec: Dictionary = _spec_by_id.get(jump_id, {}) as Dictionary
	var display_name: String = String(valid_spec.get("display_name", id_str))

	var passed: bool = (
		not id_str.is_empty()
		and not valid_spec.is_empty()
		and safe_dist >= MIN_VALID_DISTANCE_M
		and safe_air >= MIN_VALID_AIR_TIME_SEC
		and landed_upright
	)

	var current_summary: Dictionary = get_progress_summary()
	if not passed:
		return {
			"passed": false,
			"jump_id": jump_id,
			"display_name": display_name,
			"distance_m": safe_dist,
			"air_time_sec": safe_air,
			"landed_upright": landed_upright,
			"vehicle_id": vehicle_id,
			"reward_grit": 0,
			"is_first_clear": false,
			"is_new_record": false,
			"master_bonus_awarded": false,
			"completed_count": int(current_summary.get("completed_count", 0)),
			"total_jumps": TOTAL_JUMPS,
			"longest_jump_m": float(current_summary.get("longest_jump_m", 0.0)),
		}

	var is_first_clear: bool = false
	var is_new_record: bool = false
	var is_master_complete: bool = false
	var completed_count: int = int(current_summary.get("completed_count", 0))
	var longest_jump_m: float = maxf(float(current_summary.get("longest_jump_m", 0.0)), safe_dist)

	if commit_records:
		var rec_res: Dictionary = _commit_stunt_record(id_str, safe_dist)
		is_first_clear = bool(rec_res.get("is_first_clear", false))
		is_new_record = bool(rec_res.get("is_new_record", false))
		is_master_complete = bool(rec_res.get("is_master_complete", false))
		completed_count = int(rec_res.get("completed_count", completed_count))
		longest_jump_m = float(rec_res.get("longest_jump_m", longest_jump_m))
	else:
		var comp_ids: Array = current_summary.get("completed_ids", []) as Array
		var best_map: Dictionary = current_summary.get("best_distances", {}) as Dictionary
		var prev_best: float = float(best_map.get(id_str, 0.0))
		is_first_clear = not comp_ids.has(id_str)
		is_new_record = (not is_first_clear) and (safe_dist > prev_best + 1.0)
		var projected_count: int = completed_count + (1 if is_first_clear else 0)
		is_master_complete = (
			not bool(current_summary.get("master_bonus_paid", false))
			and projected_count >= TOTAL_JUMPS
		)
		completed_count = projected_count

	var reward_grit: int = 0
	if is_first_clear:
		reward_grit += GRIT_FIRST_CLEAR
	elif is_new_record:
		reward_grit += GRIT_NEW_RECORD
	if is_master_complete:
		reward_grit += GRIT_MASTER_BONUS

	if commit_records:
		if reward_grit > 0:
			var gs: Node = _get_autoload(&"GameState")
			if gs != null and gs.has_method(&"add_grit_tokens"):
				gs.call(&"add_grit_tokens", reward_grit)

		_emit_completion_feedback(
			jump_id,
			display_name,
			safe_dist,
			safe_air,
			reward_grit,
			completed_count,
			is_first_clear,
			is_new_record,
			is_master_complete
		)

	var result: Dictionary = {
		"passed": true,
		"jump_id": jump_id,
		"display_name": display_name,
		"distance_m": safe_dist,
		"air_time_sec": safe_air,
		"landed_upright": true,
		"vehicle_id": vehicle_id,
		"reward_grit": reward_grit,
		"is_first_clear": is_first_clear,
		"is_new_record": is_new_record,
		"master_bonus_awarded": is_master_complete,
		"completed_count": completed_count,
		"total_jumps": TOTAL_JUMPS,
		"longest_jump_m": longest_jump_m,
	}
	if commit_records:
		stunt_jump_landed.emit(result)
	return result


func get_progress_summary() -> Dictionary:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null and gs.has_method(&"get_stunt_jump_summary"):
		var raw: Variant = gs.call(&"get_stunt_jump_summary")
		if raw is Dictionary:
			return (raw as Dictionary).duplicate(true)
	return _local_stunt_records.duplicate(true)


func reset_runtime_tracking() -> void:
	_tracked_vehicle = null
	_tracked_vehicle_spec_id = &""
	_reset_jump_state_only()
	set_physics_process(false)


# ==============================================================================
# Ramp Construction (Shared 6-Vertex Wedge Collider & Multi-Surface ArrayMesh)
# ==============================================================================

func _build_all_ramps() -> void:
	_ramp_nodes.clear()
	_spec_by_id.clear()

	var shared_mesh: ArrayMesh = _get_or_build_ramp_mesh()
	var shared_wedge: ConvexPolygonShape3D = _get_or_build_wedge_shape()

	for spec: Dictionary in JUMP_SPECS:
		var jump_id: StringName = spec["id"] as StringName
		var node_name: String = String(spec["node_name"])
		var display_name: String = String(spec["display_name"])
		var sector: String = String(spec["sector"])
		var pos: Vector3 = spec["pos"] as Vector3
		var rot_y: float = float(spec["rot_y"])
		var launch_dir: Vector2 = spec["launch_dir"] as Vector2
		_spec_by_id[jump_id] = spec

		var existing: Node3D = get_node_or_null(node_name) as Node3D
		if existing != null:
			_ramp_nodes.append(existing)
			continue

		var ramp_root := Node3D.new()
		ramp_root.name = node_name
		ramp_root.position = pos
		ramp_root.rotation = Vector3(0.0, rot_y, 0.0)
		ramp_root.scale = Vector3.ONE
		ramp_root.add_to_group(&"stunt_jump_zone")
		ramp_root.set_meta(&"jump_id", jump_id)
		ramp_root.set_meta(&"display_name", display_name)
		ramp_root.set_meta(&"sector", sector)
		ramp_root.set_meta(&"world_pos", pos)

		# 1. Shared visual mesh (cast_shadow = OFF, 0 lights!)
		var mi := MeshInstance3D.new()
		mi.name = "RampMesh"
		mi.mesh = shared_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		mi.visibility_range_end = VISIBILITY_RANGE_END_M
		mi.visibility_range_end_margin = 16.0
		ramp_root.add_child(mi)

		# 2. Shared 6-vertex ConvexPolygonShape3D Jolt static wedge (scale == ONE)
		var static_body := StaticBody3D.new()
		static_body.name = "RampStaticBody"
		PhysicsLayersScript.configure_static(static_body)
		var col_shape := CollisionShape3D.new()
		col_shape.name = "RampCollisionShape"
		col_shape.shape = shared_wedge
		col_shape.scale = Vector3.ONE
		static_body.add_child(col_shape)
		ramp_root.add_child(static_body)

		# 3. Silent launch Area3D (layer = 0x00, mask = VEHICLES 0x04, monitorable = false)
		var launch_area := Area3D.new()
		launch_area.name = "RampLaunchArea"
		launch_area.position = Vector3(0.0, 2.25, 3.60)
		launch_area.collision_layer = 0
		launch_area.collision_mask = PhysicsLayersScript.VEHICLES
		launch_area.monitoring = true
		launch_area.monitorable = false
		var launch_shape_node := CollisionShape3D.new()
		launch_shape_node.name = "LaunchShape"
		var launch_box := BoxShape3D.new()
		launch_box.size = Vector3(5.80, 2.80, 3.80)
		launch_shape_node.shape = launch_box
		launch_area.add_child(launch_shape_node)
		launch_area.body_entered.connect(_on_ramp_launch_body_entered.bind(jump_id, launch_dir))
		ramp_root.add_child(launch_area)

		add_child(ramp_root)
		_ramp_nodes.append(ramp_root)


static func _get_or_build_wedge_shape() -> ConvexPolygonShape3D:
	if _cached_wedge_shape != null:
		return _cached_wedge_shape
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array([
		Vector3(-2.80, -0.01, -5.00),
		Vector3(2.80, -0.01, -5.00),
		Vector3(-2.80, -0.06, 5.00),
		Vector3(2.80, -0.06, 5.00),
		Vector3(-2.80, 2.30, 5.00),
		Vector3(2.80, 2.30, 5.00),
	])
	_cached_wedge_shape = shape
	return shape


static func _get_or_build_ramp_mesh() -> ArrayMesh:
	if _cached_ramp_mesh != null and _cached_ramp_mesh.get_surface_count() > 0:
		return _cached_ramp_mesh

	var st_conc := SurfaceTool.new()
	st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_beacon := SurfaceTool.new()
	st_beacon.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Concrete wedge side cheeks & base structure (z=-5.0 toe y=-0.01 -> z=+5.0 lip y=2.30)
	var hw: float = RAMP_WIDTH_M * 0.5
	var z0: float = -RAMP_LENGTH_M * 0.5
	var z1: float = RAMP_LENGTH_M * 0.5
	var y_toe: float = -0.01
	var y_bot: float = -0.06
	var y_lip: float = RAMP_HEIGHT_M

	var v_fl := Vector3(-hw, y_toe, z0)
	var v_fr := Vector3(hw, y_toe, z0)
	var v_bl := Vector3(-hw, y_bot, z1)
	var v_br := Vector3(hw, y_bot, z1)
	var v_tl := Vector3(-hw, y_lip, z1)
	var v_tr := Vector3(hw, y_lip, z1)

	# Left cheek (-X), Right cheek (+X), Back face (+Z), Bottom (-Y)
	_add_tri(st_conc, v_fl, v_tl, v_bl, Vector3.LEFT)
	_add_tri(st_conc, v_fr, v_br, v_tr, Vector3.RIGHT)
	_add_quad(st_conc, v_bl, v_tl, v_tr, v_br, Vector3.BACK)
	_add_quad(st_conc, v_fl, v_bl, v_br, v_fr, Vector3.DOWN)

	# Sloped dark-steel ribbed launch deck (flush with collider top plane)
	var slope_n: Vector3 = Vector3(0.0, RAMP_LENGTH_M, -(y_lip - y_toe)).normalized()
	_add_quad(st_steel, v_fl, v_fr, v_tr, v_tl, slope_n)

	# Rear steel support piers & side safety curb flanges
	for px: float in [-2.35, 0.0, 2.35]:
		_add_box(st_steel, Vector3(px, 1.12, 4.78), Vector3(0.36, 2.24, 0.44))
	for sx: float in [-2.68, 2.68]:
		var p_lo_0 := Vector3(sx - 0.12, y_toe + 0.04, z0 + 0.25)
		var p_lo_1 := Vector3(sx + 0.12, y_toe + 0.04, z0 + 0.25)
		var p_hi_1 := Vector3(sx + 0.12, y_lip + 0.10, z1)
		var p_hi_0 := Vector3(sx - 0.12, y_lip + 0.10, z1)
		_add_quad(st_steel, p_lo_0, p_lo_1, p_hi_1, p_hi_0, slope_n)

	# Purdue Old Gold chevron stripes laid cleanly +0.015m above slope deck
	var n_off: Vector3 = slope_n * 0.015
	for ci: int in range(4):
		var t_a: float = 0.18 + float(ci) * 0.19
		var t_b: float = t_a + 0.075
		var za: float = lerpf(z0, z1, t_a)
		var zb: float = lerpf(z0, z1, t_b)
		var ya: float = lerpf(y_toe, y_lip, t_a)
		var yb: float = lerpf(y_toe, y_lip, t_b)
		var ztip: float = lerpf(z0, z1, minf(0.96, t_b + 0.055))
		var ytip: float = lerpf(y_toe, y_lip, minf(0.96, t_b + 0.055))
		var zmid: float = lerpf(z0, z1, minf(0.96, t_a + 0.055))
		var ymid: float = lerpf(y_toe, y_lip, minf(0.96, t_a + 0.055))
		# Left arm of V-chevron
		_add_quad(
			st_gold,
			Vector3(-1.85, ya, za) + n_off,
			Vector3(0.0, ymid, zmid) + n_off,
			Vector3(0.0, ytip, ztip) + n_off,
			Vector3(-1.85, yb, zb) + n_off,
			slope_n
		)
		# Right arm of V-chevron
		_add_quad(
			st_gold,
			Vector3(0.0, ymid, zmid) + n_off,
			Vector3(1.85, ya, za) + n_off,
			Vector3(1.85, yb, zb) + n_off,
			Vector3(0.0, ytip, ztip) + n_off,
			slope_n
		)

	# Unshaded emissive Old Gold lip beacon strip along z=+5.0, y=2.30 + approach corner pips
	_add_box(st_beacon, Vector3(0.0, y_lip + 0.02, z1 - 0.10), Vector3(5.20, 0.06, 0.20))
	_add_box(st_beacon, Vector3(-2.64, 0.14, z0 + 0.22), Vector3(0.24, 0.24, 0.24))
	_add_box(st_beacon, Vector3(2.64, 0.14, z0 + 0.22), Vector3(0.24, 0.24, 0.24))

	var mat_beacon := StandardMaterial3D.new()
	mat_beacon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_beacon.albedo_color = Color(0.96, 0.78, 0.32, 1.0)
	mat_beacon.emission_enabled = true
	mat_beacon.emission = Color(0.96, 0.78, 0.32, 1.0)
	mat_beacon.emission_energy_multiplier = 2.4
	mat_beacon.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_conc, MaterialLibraryScript.get_sidewalk_concrete())
	_commit_surface(mesh, st_steel, MaterialLibraryScript.get_dark_metal())
	_commit_surface(mesh, st_gold, MaterialLibraryScript.get_bronze_gold_metal())
	_commit_surface(mesh, st_beacon, mat_beacon)

	_cached_ramp_mesh = mesh
	return mesh


static func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var idx: int = mesh.get_surface_count()
	st.set_material(mat)
	st.commit(mesh)
	if mesh.get_surface_count() > idx:
		mesh.surface_set_material(idx, mat)


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var x0: float = center.x - h.x
	var x1: float = center.x + h.x
	var y0: float = center.y - h.y
	var y1: float = center.y + h.y
	var z0: float = center.z - h.z
	var z1: float = center.z + h.z

	var p000 := Vector3(x0, y0, z0)
	var p100 := Vector3(x1, y0, z0)
	var p110 := Vector3(x1, y1, z0)
	var p010 := Vector3(x0, y1, z0)
	var p001 := Vector3(x0, y0, z1)
	var p101 := Vector3(x1, y0, z1)
	var p111 := Vector3(x1, y1, z1)
	var p011 := Vector3(x0, y1, z1)

	_add_quad(st, p010, p110, p111, p011, Vector3.UP)
	_add_quad(st, p001, p101, p100, p000, Vector3.DOWN)
	_add_quad(st, p000, p100, p110, p010, Vector3.FORWARD)
	_add_quad(st, p101, p001, p011, p111, Vector3.BACK)
	_add_quad(st, p001, p000, p010, p011, Vector3.LEFT)
	_add_quad(st, p100, p101, p111, p110, Vector3.RIGHT)


static func _add_tri(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	normal: Vector3
) -> void:
	var n: Vector3 = normal.normalized()
	var c0: Vector3 = (p2 - p0).cross(p1 - p0)
	if c0.dot(n) >= 0.0:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p2)
	else:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)


static func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3
) -> void:
	var n: Vector3 = normal.normalized()
	var c0: Vector3 = (p2 - p0).cross(p1 - p0)
	if c0.dot(n) >= 0.0:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)
	else:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)


# ==============================================================================
# Vehicle EventBus & Launch Trigger Handling
# ==============================================================================

func _connect_event_bus() -> void:
	_disconnect_event_bus()
	var bus: Node = _get_autoload(&"EventBus")
	if bus == null or not is_instance_valid(bus):
		return
	_event_bus = bus
	if _event_bus.has_signal(&"vehicle_entered") and not _event_bus.is_connected(&"vehicle_entered", _on_vehicle_entered):
		_event_bus.connect(&"vehicle_entered", _on_vehicle_entered)
	if _event_bus.has_signal(&"vehicle_exited") and not _event_bus.is_connected(&"vehicle_exited", _on_vehicle_exited):
		_event_bus.connect(&"vehicle_exited", _on_vehicle_exited)


func _disconnect_event_bus() -> void:
	if _event_bus != null and is_instance_valid(_event_bus):
		if _event_bus.has_signal(&"vehicle_entered") and _event_bus.is_connected(&"vehicle_entered", _on_vehicle_entered):
			_event_bus.disconnect(&"vehicle_entered", _on_vehicle_entered)
		if _event_bus.has_signal(&"vehicle_exited") and _event_bus.is_connected(&"vehicle_exited", _on_vehicle_exited):
			_event_bus.disconnect(&"vehicle_exited", _on_vehicle_exited)
	_event_bus = null


func _on_vehicle_entered(vehicle: Node3D, vehicle_spec_id: StringName) -> void:
	if vehicle == null or not is_instance_valid(vehicle):
		return
	_tracked_vehicle = vehicle
	_tracked_vehicle_spec_id = vehicle_spec_id
	_reset_jump_state_only()
	set_physics_process(true)


func _on_vehicle_exited(vehicle: Node3D, _exit_pos: Vector3) -> void:
	if _tracked_vehicle == vehicle or _tracked_vehicle == null:
		reset_runtime_tracking()


func _on_ramp_launch_body_entered(body: Node3D, jump_id: StringName, launch_dir: Vector2) -> void:
	if body == null or not is_instance_valid(body):
		return
	if _tracked_vehicle == null:
		# Fallback pickup if player entered vehicle prior to signal hookup
		if body.has_method(&"get_driver") and body.call(&"get_driver") != null:
			_tracked_vehicle = body
			_tracked_vehicle_spec_id = _resolve_vehicle_spec_id(body)
			set_physics_process(true)
		else:
			return
	if body != _tracked_vehicle:
		return
	if _state == STATE_AIRBORNE:
		return
	if float(_ramp_cooldowns.get(jump_id, 0.0)) > 0.0:
		return

	var vel: Vector3 = _get_vehicle_linear_velocity(body)
	var vel_2d := Vector2(vel.x, vel.z)
	var speed_2d: float = vel_2d.length()
	if not is_finite(speed_2d) or speed_2d < MIN_ARM_SPEED_MPS:
		return

	var fwd: Vector2 = launch_dir.normalized()
	if vel_2d.normalized().dot(fwd) < MIN_FORWARD_DOT:
		return

	_state = STATE_ARMED
	_armed_jump_id = jump_id
	_arm_timer = ARM_TIMEOUT_SEC


func _tick_cooldowns(delta: float) -> void:
	if _ramp_cooldowns.is_empty():
		return
	var expired: Array[Variant] = []
	for k: Variant in _ramp_cooldowns.keys():
		var rem: float = float(_ramp_cooldowns[k]) - delta
		if rem <= 0.0:
			expired.append(k)
		else:
			_ramp_cooldowns[k] = rem
	for ek: Variant in expired:
		_ramp_cooldowns.erase(ek)


func _reset_jump_state_only() -> void:
	_state = STATE_IDLE
	_armed_jump_id = &""
	_arm_timer = 0.0
	_air_time = 0.0
	_launch_pos = Vector3.ZERO
	_peak_y = 0.0


# ==============================================================================
# Persistence, Feedback & Vehicle Telemetry Helpers
# ==============================================================================

func _commit_stunt_record(id_str: String, safe_dist: float) -> Dictionary:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null and gs.has_method(&"record_stunt_jump"):
		var res_var: Variant = gs.call(&"record_stunt_jump", id_str, safe_dist, TOTAL_JUMPS)
		if res_var is Dictionary:
			return res_var as Dictionary

	# Local fallback when GameState autoload is absent in isolated unit tests
	var comp_ids: Array = _local_stunt_records["completed_ids"] as Array
	var best_map: Dictionary = _local_stunt_records["best_distances"] as Dictionary
	var prev_best: float = float(best_map.get(id_str, 0.0))
	var is_first_clear: bool = not comp_ids.has(id_str)
	if is_first_clear:
		comp_ids.append(id_str)
	var is_new_record: bool = (not is_first_clear) and (safe_dist > prev_best + 1.0)
	if safe_dist > prev_best:
		best_map[id_str] = safe_dist
	var completed_count: int = comp_ids.size()
	var longest: float = maxf(float(_local_stunt_records["longest_jump_m"]), safe_dist)
	var was_master: bool = bool(_local_stunt_records["master_bonus_paid"])
	var is_master: bool = (not was_master) and (completed_count >= TOTAL_JUMPS)
	_local_stunt_records["completed_count"] = completed_count
	_local_stunt_records["longest_jump_m"] = longest
	_local_stunt_records["master_bonus_paid"] = was_master or is_master
	_local_stunt_records["total_landings"] = int(_local_stunt_records["total_landings"]) + 1
	return {
		"is_first_clear": is_first_clear,
		"is_new_record": is_new_record,
		"is_master_complete": is_master,
		"prev_best": prev_best,
		"completed_count": completed_count,
		"longest_jump_m": longest,
	}


func _emit_completion_feedback(
	jump_id: StringName,
	display_name: String,
	distance_m: float,
	air_time_sec: float,
	reward_grit: int,
	completed_count: int,
	is_first_clear: bool,
	is_new_record: bool,
	is_master_complete: bool
) -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null:
		if bus.has_signal(&"stunt_jump_completed"):
			bus.emit_signal(&"stunt_jump_completed", jump_id, distance_m, reward_grit, completed_count)
		if bus.has_signal(&"aurelius_broadcast"):
			var tag: String = "COMPLETED"
			if is_master_complete:
				tag = "ALL 6/6 MASTERED!"
			elif is_first_clear:
				tag = "NEW JUMP (%d/%d)" % [completed_count, TOTAL_JUMPS]
			elif is_new_record:
				tag = "NEW RECORD!"
			var grit_str: String = (" | +%d GRIT" % reward_grit) if reward_grit > 0 else ""
			var msg: String = "%s — %.1fm (%.2fs AIR) [%s]%s" % [
				display_name.to_upper(),
				distance_m,
				air_time_sec,
				tag,
				grit_str,
			]
			bus.emit_signal(&"aurelius_broadcast", "STUNT JUMP", msg, 2, 4.5)

	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", &"sfx_mission_complete", -2.0, 1.06 if is_master_complete else 1.0)


func _is_vehicle_grounded(veh: Node3D) -> bool:
	if veh == null or not is_instance_valid(veh):
		return true
	if veh.has_method(&"_is_grounded"):
		return bool(veh.call(&"_is_grounded"))
	for wname: String in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		var w: VehicleWheel3D = veh.get_node_or_null(wname) as VehicleWheel3D
		if w != null and w.is_in_contact():
			return true
	return veh.global_position.y <= 0.65


func _is_vehicle_destroyed(veh: Node3D) -> bool:
	if veh == null or not is_instance_valid(veh):
		return true
	if veh.has_method(&"is_destroyed"):
		var m_res: Variant = veh.call(&"is_destroyed")
		if m_res is bool and (m_res as bool):
			return true
	if "_is_destroyed" in veh:
		var raw_priv: Variant = veh.get("_is_destroyed")
		if raw_priv is bool and (raw_priv as bool):
			return true
	if "is_destroyed" in veh and not veh.has_method(&"is_destroyed"):
		var raw_pub: Variant = veh.get("is_destroyed")
		if raw_pub is bool and (raw_pub as bool):
			return true
	if "current_hp" in veh:
		var raw_hp: Variant = veh.get("current_hp")
		if (raw_hp is float or raw_hp is int) and float(raw_hp) <= 0.0:
			return true
	return false


func _get_vehicle_linear_velocity(veh: Node3D) -> Vector3:
	if veh is RigidBody3D:
		return (veh as RigidBody3D).linear_velocity
	if "linear_velocity" in veh:
		var lv: Variant = veh.get("linear_velocity")
		if lv is Vector3:
			return lv as Vector3
	return Vector3.ZERO


func _resolve_vehicle_spec_id(veh: Node3D) -> StringName:
	if _tracked_vehicle_spec_id != &"":
		return _tracked_vehicle_spec_id
	if veh != null and "vehicle_spec_id" in veh:
		var raw: Variant = veh.get("vehicle_spec_id")
		if raw is StringName:
			return raw as StringName
	return &""


func _get_autoload(node_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(node_name))
