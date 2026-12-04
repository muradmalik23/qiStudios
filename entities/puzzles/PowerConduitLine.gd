class_name PowerConduitLine
extends Node3D
## Systemic 3D Architectural Power Conduit & Boolean Logic Gate Entity.
## Evaluates upstream puzzle inputs across AND, OR, XOR, NAND, and LATCH_ONCE
## boolean gates, renders a beveled dark-metal conduit rail with an inner HDR
## indicator trace (Muted Crimson unpowered · Purdue Gold powered), and
## dispatches power state to downstream puzzle targets with cycle safety.

signal conduit_power_changed(conduit_id: StringName, is_powered: bool)

const GROUP_POWER_CONDUITS: StringName = &"power_conduits"

const GATE_AND: StringName = &"AND"
const GATE_OR: StringName = &"OR"
const GATE_XOR: StringName = &"XOR"
const GATE_NAND: StringName = &"NAND"
const GATE_LATCH_ONCE: StringName = &"LATCH_ONCE"

const MAX_EVAL_DEPTH: int = 8
const MIN_WAYPOINT_SEPARATION_M: float = 0.001
const VERTICAL_CLIMB_DOT_THRESHOLD: float = 0.92
const AUTO_ROUTE_Y_STEP_THRESHOLD_M: float = 0.08

const COLOR_UNPOWERED: Color = Color(0.58, 0.10, 0.14, 1.0)
const ENERGY_UNPOWERED: float = 0.85
const COLOR_POWERED: Color = Color(1.0, 0.74, 0.14, 1.0)
const ENERGY_POWERED: float = 3.8

const INPUT_SIGNAL_NAMES: Array[StringName] = [
	&"pad_state_changed",
	&"receiver_state_changed",
	&"conduit_state_changed",
	&"conduit_power_changed",
	&"state_changed",
]

static var _global_eval_depth: int = 0

@export var conduit_id: StringName = &"CONDUIT_01"

@export var logic_gate: StringName = &"AND":
	set(value):
		if logic_gate == value:
			return
		logic_gate = value
		if _normalize_gate_name(logic_gate) != GATE_LATCH_ONCE:
			_latched = false
		if _initialized:
			evaluate_logic()

@export var invert_output: bool = false:
	set(value):
		if invert_output == value:
			return
		invert_output = value
		if _initialized:
			evaluate_logic()

@export var input_nodes: Array[NodePath] = []:
	set(value):
		input_nodes = value
		if _initialized:
			_rebind_input_signals()
			if waypoints.size() < 2 and auto_route_if_empty:
				rebuild_trace_mesh()
			evaluate_logic()

@export var target_nodes: Array[NodePath] = []:
	set(value):
		target_nodes = value
		_initialized_target_ids.clear()
		if _initialized:
			if waypoints.size() < 2 and auto_route_if_empty:
				rebuild_trace_mesh()
			_dispatch_to_targets()

@export var waypoints: PackedVector3Array = PackedVector3Array():
	set(value):
		waypoints = value
		if _initialized:
			rebuild_trace_mesh()

@export var trace_width: float = 0.10:
	set(value):
		var safe_val: float = clampf(value, 0.02, 1.0) if is_finite(value) else 0.10
		if is_equal_approx(trace_width, safe_val):
			return
		trace_width = safe_val
		if _initialized:
			rebuild_trace_mesh()

@export var surface_offset: float = 0.014:
	set(value):
		var safe_val: float = clampf(value, 0.002, 0.25) if is_finite(value) else 0.014
		if is_equal_approx(surface_offset, safe_val):
			return
		surface_offset = safe_val
		if _initialized:
			rebuild_trace_mesh()

@export var auto_route_if_empty: bool = true:
	set(value):
		if auto_route_if_empty == value:
			return
		auto_route_if_empty = value
		if _initialized:
			rebuild_trace_mesh()

var _initialized: bool = false
var _has_evaluated_once: bool = false
var _is_powered: bool = false
var _latched: bool = false
var _eval_depth: int = 0
var _has_valid_mesh: bool = false

var _direct_inputs: Array[Node] = []
var _direct_targets: Array[Node] = []
var _connected_inputs: Array[Dictionary] = []
var _connected_input_ids: Array[int] = []
var _initialized_target_ids: Array[int] = []

var _housing_mesh: MeshInstance3D = null
var _glow_mesh: MeshInstance3D = null
var _trace_mat: StandardMaterial3D = null


func _enter_tree() -> void:
	if not is_in_group(GROUP_POWER_CONDUITS):
		add_to_group(GROUP_POWER_CONDUITS)
	if _initialized:
		_rebind_input_signals()
		if waypoints.size() < 2 and auto_route_if_empty:
			rebuild_trace_mesh()
		evaluate_logic()


func _ready() -> void:
	if not is_in_group(GROUP_POWER_CONDUITS):
		add_to_group(GROUP_POWER_CONDUITS)

	_ensure_visual_nodes()
	_initialized = true
	_rebind_input_signals()
	rebuild_trace_mesh()
	evaluate_logic()


func _exit_tree() -> void:
	_disconnect_all_input_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_all_input_signals()
		_direct_inputs.clear()
		_direct_targets.clear()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	_sync_late_bound_nodes()
	evaluate_logic()


# ==============================================================================
# Public API
# ==============================================================================

func add_input_node(node: Node) -> void:
	if node == null or not is_instance_valid(node) or node == self:
		return
	_prune_dead_direct_nodes()
	if not _direct_inputs.has(node):
		_direct_inputs.append(node)

	_connect_signals_for_node(node)
	if waypoints.size() < 2 and auto_route_if_empty:
		rebuild_trace_mesh()
	if _initialized or _has_evaluated_once:
		evaluate_logic()


func add_target_node(node: Node) -> void:
	if node == null or not is_instance_valid(node) or node == self:
		return
	_prune_dead_direct_nodes()
	if not _direct_targets.has(node):
		_direct_targets.append(node)

	if waypoints.size() < 2 and auto_route_if_empty:
		rebuild_trace_mesh()

	if _initialized or _has_evaluated_once:
		var tid: int = node.get_instance_id()
		if not _initialized_target_ids.has(tid):
			_initialized_target_ids.append(tid)
		_dispatch_to_single_target(node)


func set_waypoints(pts: PackedVector3Array) -> void:
	waypoints = pts
	if not _initialized:
		rebuild_trace_mesh()


func is_powered() -> bool:
	return _is_powered


func is_active() -> bool:
	return _is_powered


func get_input_states() -> Array[bool]:
	var resolved: Array[Node] = _resolve_input_nodes()
	var states: Array[bool] = []
	for node: Node in resolved:
		states.append(_read_single_input_state(node))
	return states


func get_input_count() -> int:
	return _resolve_input_nodes().size()


func reset_latch() -> void:
	_latched = false
	evaluate_logic()


func evaluate_logic() -> bool:
	_eval_depth += 1
	_global_eval_depth += 1
	if _eval_depth > MAX_EVAL_DEPTH or _global_eval_depth > MAX_EVAL_DEPTH:
		_eval_depth = maxi(_eval_depth - 1, 0)
		_global_eval_depth = maxi(_global_eval_depth - 1, 0)
		return _is_powered

	_ensure_visual_nodes()

	var states: Array[bool] = get_input_states()
	var n_count: int = states.size()
	var active_count: int = 0
	for s: bool in states:
		if s:
			active_count += 1

	var gate_key: StringName = _normalize_gate_name(logic_gate)
	var raw_result: bool = false

	if gate_key == GATE_AND:
		raw_result = (n_count > 0) and (active_count == n_count)
	elif gate_key == GATE_OR:
		raw_result = (n_count > 0) and (active_count > 0)
	elif gate_key == GATE_XOR:
		raw_result = (n_count > 0) and ((active_count % 2) == 1)
	elif gate_key == GATE_NAND:
		raw_result = (n_count > 0) and (active_count < n_count)
	elif gate_key == GATE_LATCH_ONCE:
		if n_count > 0 and active_count == n_count:
			_latched = true
		raw_result = _latched
	else:
		raw_result = (n_count > 0) and (active_count == n_count)

	var final_powered: bool = (not raw_result) if invert_output else raw_result
	var power_changed: bool = (final_powered != _is_powered)
	var first_eval: bool = not _has_evaluated_once
	_has_evaluated_once = true

	if power_changed:
		_is_powered = final_powered
		_apply_trace_material_state()
		_dispatch_to_targets()
		conduit_power_changed.emit(conduit_id, _is_powered)
	elif first_eval:
		_apply_trace_material_state()
		_dispatch_to_targets()

	_eval_depth = maxi(_eval_depth - 1, 0)
	_global_eval_depth = maxi(_global_eval_depth - 1, 0)
	return _is_powered


# ==============================================================================
# 3D Beveled Indicator Trace Mesh Builder
# ==============================================================================

func rebuild_trace_mesh() -> void:
	_ensure_visual_nodes()
	_apply_trace_material_state()

	var pts: PackedVector3Array = _resolve_route_points()
	if pts.size() < 2:
		_housing_mesh.mesh = null
		_glow_mesh.mesh = null
		_has_valid_mesh = false
		return

	var safe_width: float = clampf(trace_width if is_finite(trace_width) else 0.10, 0.02, 1.0)
	var safe_offset: float = clampf(surface_offset if is_finite(surface_offset) else 0.014, 0.002, 0.25)

	# Strictly ordered surface-normal layer offsets to prevent floor, wall, or rail Z-fighting.
	var base_lift: float = minf(0.0015, safe_offset * 0.15)
	var housing_h: float = maxf(safe_offset - base_lift, 0.0015)
	var hub_lift: float = base_lift * 0.80
	var hub_h: float = housing_h + (base_lift - hub_lift) + minf(0.0005, safe_offset * 0.08)

	var glow_gap: float = minf(0.0010, safe_offset * 0.16)
	var glow_base: float = base_lift + housing_h + glow_gap
	var glow_h: float = clampf(safe_offset * 0.32, 0.0025, 0.016)
	var glow_hub_base: float = glow_base + 0.0003
	var glow_hub_h: float = glow_h + 0.0003

	var glow_bot_w: float = safe_width * 0.56
	var glow_top_w: float = safe_width * 0.46
	var housing_top_w: float = safe_width * 0.80

	var seg_count: int = pts.size() - 1
	var seg_dirs: Array[Vector3] = []
	var seg_lens: PackedFloat32Array = PackedFloat32Array()
	seg_dirs.resize(seg_count)
	seg_lens.resize(seg_count)

	for s: int in range(seg_count):
		var delta_v: Vector3 = pts[s + 1] - pts[s]
		var seg_len: float = delta_v.length()
		seg_lens[s] = seg_len
		seg_dirs[s] = (delta_v / seg_len) if seg_len >= MIN_WAYPOINT_SEPARATION_M else Vector3.BACK

	var seg_normals: Array[Vector3] = _compute_segment_normals(seg_dirs)

	var vc_bot: Color = ArchPrimitives.encode_vcolor(0.78, 0.14, 0.0, 0.0)
	var vc_top: Color = ArchPrimitives.encode_vcolor(1.0, 0.04, 0.0, 0.0)
	var vc_glow: Color = ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	var st_housing: SurfaceTool = ArchPrimitives.begin_surface()
	var st_trim: SurfaceTool = ArchPrimitives.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitives.begin_surface()

	# 1. Straight beveled conduit segments + proud inner emissive trace strips.
	for s: int in range(seg_count):
		var seg_len: float = seg_lens[s]
		if seg_len < MIN_WAYPOINT_SEPARATION_M:
			continue
		var p_a: Vector3 = pts[s]
		var p_b: Vector3 = pts[s + 1]
		var mid: Vector3 = 0.5 * (p_a + p_b)
		var dir_v: Vector3 = seg_dirs[s]
		var norm_v: Vector3 = seg_normals[s]
		var side_v: Vector3 = norm_v.cross(dir_v).normalized()
		var seg_basis: Basis = Basis(side_v, norm_v, dir_v)

		ArchPrimitives.add_tapered_prism(
			st_housing,
			mid + norm_v * base_lift,
			Vector2(safe_width, seg_len),
			Vector2(housing_top_w, seg_len),
			housing_h,
			vc_bot,
			vc_top,
			2.0,
			seg_basis
		)

		ArchPrimitives.add_tapered_prism(
			st_glow,
			mid + norm_v * glow_base,
			Vector2(glow_bot_w, seg_len),
			Vector2(glow_top_w, seg_len),
			glow_h,
			vc_glow,
			vc_glow,
			2.0,
			seg_basis
		)

	# 2. Octagonal miter hubs at every waypoint vertex + 3D plane-transition elbows + terminal collars.
	var pt_count: int = pts.size()
	for i: int in range(pt_count):
		var pt: Vector3 = pts[i]
		if i == 0 or i == pt_count - 1:
			var end_idx: int = 0 if i == 0 else (seg_count - 1)
			var n_end: Vector3 = seg_normals[end_idx]
			var d_end: Vector3 = seg_dirs[end_idx]
			var end_basis: Basis = _build_normal_basis(n_end, d_end)

			ArchPrimitives.add_cylinder(
				st_housing,
				pt + n_end * hub_lift,
				safe_width * 0.56,
				safe_width * 0.45,
				hub_h,
				8,
				true,
				true,
				vc_bot,
				vc_top,
				end_basis
			)
			ArchPrimitives.add_cylinder(
				st_trim,
				pt + n_end * (hub_lift * 0.75),
				safe_width * 0.64,
				safe_width * 0.58,
				housing_h * 0.68,
				8,
				true,
				true,
				vc_bot,
				vc_top,
				end_basis
			)
			ArchPrimitives.add_cylinder(
				st_glow,
				pt + n_end * glow_hub_base,
				safe_width * 0.315,
				safe_width * 0.255,
				glow_hub_h,
				8,
				true,
				true,
				vc_glow,
				vc_glow,
				end_basis
			)
		else:
			var n0: Vector3 = seg_normals[i - 1]
			var n1: Vector3 = seg_normals[i]
			var d0: Vector3 = seg_dirs[i - 1]
			var d1: Vector3 = seg_dirs[i]

			if n0.dot(n1) >= VERTICAL_CLIMB_DOT_THRESHOLD:
				var n_avg: Vector3 = (n0 + n1).normalized()
				var corner_basis: Basis = _build_normal_basis(n_avg, d1)
				ArchPrimitives.add_cylinder(
					st_housing,
					pt + n_avg * hub_lift,
					safe_width * 0.56,
					safe_width * 0.45,
					hub_h,
					8,
					true,
					true,
					vc_bot,
					vc_top,
					corner_basis
				)
				ArchPrimitives.add_cylinder(
					st_glow,
					pt + n_avg * glow_hub_base,
					safe_width * 0.315,
					safe_width * 0.255,
					glow_hub_h,
					8,
					true,
					true,
					vc_glow,
					vc_glow,
					corner_basis
				)
			else:
				# 3D surface-normal transition (e.g. horizontal floor to vertical wall climb).
				var basis_0: Basis = _build_normal_basis(n0, d0)
				var basis_1: Basis = _build_normal_basis(n1, d1)

				ArchPrimitives.add_cylinder(
					st_housing,
					pt + n0 * hub_lift,
					safe_width * 0.56,
					safe_width * 0.45,
					hub_h,
					8,
					true,
					true,
					vc_bot,
					vc_top,
					basis_0
				)
				ArchPrimitives.add_cylinder(
					st_housing,
					pt + n1 * hub_lift,
					safe_width * 0.56,
					safe_width * 0.45,
					hub_h,
					8,
					true,
					true,
					vc_bot,
					vc_top,
					basis_1
				)

				var elbow_center_h: Vector3 = pt + (n0 + n1) * (0.50 * (base_lift + housing_h))
				var n_bisect_raw: Vector3 = n0 + n1
				var n_bisect: Vector3 = (
					n_bisect_raw.normalized()
					if n_bisect_raw.length_squared() > 1e-4
					else n0
				)
				var elbow_basis: Basis = _build_normal_basis(n_bisect, d1)
				var elbow_thick: float = maxf(housing_h * 1.15, safe_offset)
				ArchPrimitives.add_box(
					st_housing,
					elbow_center_h,
					Vector3(safe_width * 0.92, elbow_thick, safe_width * 0.92),
					vc_bot,
					vc_top,
					2.0,
					elbow_basis
				)

				ArchPrimitives.add_cylinder(
					st_glow,
					pt + n0 * glow_hub_base,
					safe_width * 0.315,
					safe_width * 0.255,
					glow_hub_h,
					8,
					true,
					true,
					vc_glow,
					vc_glow,
					basis_0
				)
				ArchPrimitives.add_cylinder(
					st_glow,
					pt + n1 * glow_hub_base,
					safe_width * 0.315,
					safe_width * 0.255,
					glow_hub_h,
					8,
					true,
					true,
					vc_glow,
					vc_glow,
					basis_1
				)

				# Bridge the 3D corner centerline from n0 glow plane to n1 glow plane.
				var g_p0: Vector3 = pt + n0 * (glow_base + 0.45 * glow_h)
				var g_p1: Vector3 = pt + n1 * (glow_base + 0.45 * glow_h)
				var g_delta: Vector3 = g_p1 - g_p0
				var g_len: float = g_delta.length()
				if g_len > 0.0005:
					var g_dir: Vector3 = g_delta / g_len
					var g_norm_proj: Vector3 = n_bisect - g_dir * n_bisect.dot(g_dir)
					var g_norm: Vector3 = (
						g_norm_proj.normalized()
						if g_norm_proj.length_squared() > 1e-5
						else _fallback_perp(g_dir)
					)
					var g_side: Vector3 = g_norm.cross(g_dir).normalized()
					var g_basis: Basis = Basis(g_side, g_norm, g_dir)
					ArchPrimitives.add_box(
						st_glow,
						0.5 * (g_p0 + g_p1),
						Vector3(glow_bot_w, glow_h * 1.15, g_len + glow_h),
						vc_glow,
						vc_glow,
						2.0,
						g_basis
					)

	var dark_metal_mat: StandardMaterial3D = MaterialLibrary.get_dark_metal()
	var bronze_mat: StandardMaterial3D = MaterialLibrary.get_bronze_gold_metal()

	var housing_arr: ArrayMesh = ArchPrimitives.commit_surface(
		st_housing,
		dark_metal_mat,
		null,
		false
	)
	housing_arr = ArchPrimitives.commit_surface(
		st_trim,
		bronze_mat,
		housing_arr,
		false
	)
	var glow_arr: ArrayMesh = ArchPrimitives.commit_surface(
		st_glow,
		_trace_mat,
		null,
		false
	)

	_housing_mesh.mesh = housing_arr if housing_arr.get_surface_count() > 0 else null
	_glow_mesh.mesh = glow_arr if glow_arr.get_surface_count() > 0 else null
	_glow_mesh.material_override = _trace_mat
	_has_valid_mesh = (_housing_mesh.mesh != null and _glow_mesh.mesh != null)


# ==============================================================================
# Internal Helpers: Nodes, Materials, Signals, Routing & Geometry
# ==============================================================================

func _ensure_visual_nodes() -> void:
	if _trace_mat == null:
		_trace_mat = StandardMaterial3D.new()
		_trace_mat.vertex_color_use_as_albedo = false
		_trace_mat.metallic = 0.20
		_trace_mat.roughness = 0.28
		_trace_mat.emission_enabled = true
		_trace_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		_apply_trace_material_state()

	if _housing_mesh == null or not is_instance_valid(_housing_mesh):
		var existing_housing: Node = get_node_or_null("ConduitHousingMesh")
		if is_instance_valid(existing_housing) and existing_housing is MeshInstance3D:
			_housing_mesh = existing_housing as MeshInstance3D
		else:
			_housing_mesh = MeshInstance3D.new()
			_housing_mesh.name = "ConduitHousingMesh"
			_housing_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_housing_mesh)

	if _glow_mesh == null or not is_instance_valid(_glow_mesh):
		var existing_glow: Node = get_node_or_null("ConduitGlowTraceMesh")
		if is_instance_valid(existing_glow) and existing_glow is MeshInstance3D:
			_glow_mesh = existing_glow as MeshInstance3D
		else:
			_glow_mesh = MeshInstance3D.new()
			_glow_mesh.name = "ConduitGlowTraceMesh"
			_glow_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_glow_mesh.material_override = _trace_mat
			add_child(_glow_mesh)


func _apply_trace_material_state() -> void:
	if _trace_mat == null:
		return
	_trace_mat.vertex_color_use_as_albedo = false
	_trace_mat.emission_enabled = true
	_trace_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	if _is_powered:
		_trace_mat.albedo_color = COLOR_POWERED
		_trace_mat.emission = COLOR_POWERED
		_trace_mat.emission_energy_multiplier = ENERGY_POWERED
	else:
		_trace_mat.albedo_color = COLOR_UNPOWERED
		_trace_mat.emission = COLOR_UNPOWERED
		_trace_mat.emission_energy_multiplier = ENERGY_UNPOWERED


func _normalize_gate_name(raw_gate: StringName) -> StringName:
	if (
		raw_gate == GATE_AND
		or raw_gate == GATE_OR
		or raw_gate == GATE_XOR
		or raw_gate == GATE_NAND
		or raw_gate == GATE_LATCH_ONCE
	):
		return raw_gate
	var upper: String = String(raw_gate).strip_edges().to_upper()
	match upper:
		"OR":
			return GATE_OR
		"XOR":
			return GATE_XOR
		"NAND":
			return GATE_NAND
		"LATCH_ONCE":
			return GATE_LATCH_ONCE
		_:
			return GATE_AND


func _prune_dead_direct_nodes() -> void:
	var idx_in: int = _direct_inputs.size() - 1
	while idx_in >= 0:
		var cand_in: Node = _direct_inputs[idx_in]
		if cand_in == null or not is_instance_valid(cand_in) or cand_in == self:
			_direct_inputs.remove_at(idx_in)
		idx_in -= 1

	var idx_tg: int = _direct_targets.size() - 1
	while idx_tg >= 0:
		var cand_tg: Node = _direct_targets[idx_tg]
		if cand_tg == null or not is_instance_valid(cand_tg) or cand_tg == self:
			_direct_targets.remove_at(idx_tg)
		idx_tg -= 1


func _resolve_input_nodes() -> Array[Node]:
	_prune_dead_direct_nodes()
	var resolved: Array[Node] = []
	var in_tree: bool = is_inside_tree()

	if in_tree:
		for np: NodePath in input_nodes:
			if np.is_empty():
				continue
			var n: Node = get_node_or_null(np)
			if n != null and is_instance_valid(n) and n != self and not resolved.has(n):
				resolved.append(n)

	for dn: Node in _direct_inputs:
		if dn != null and is_instance_valid(dn) and dn != self and not resolved.has(dn):
			resolved.append(dn)

	return resolved


func _resolve_target_nodes() -> Array[Node]:
	_prune_dead_direct_nodes()
	var resolved: Array[Node] = []
	var in_tree: bool = is_inside_tree()

	if in_tree:
		for np: NodePath in target_nodes:
			if np.is_empty():
				continue
			var t: Node = get_node_or_null(np)
			if t != null and is_instance_valid(t) and t != self and not resolved.has(t):
				resolved.append(t)

	for dt: Node in _direct_targets:
		if dt != null and is_instance_valid(dt) and dt != self and not resolved.has(dt):
			resolved.append(dt)

	return resolved


func _read_single_input_state(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or node == self:
		return false
	if node.has_method(&"is_powered"):
		return bool(node.call(&"is_powered"))
	if node.has_method(&"is_active"):
		return bool(node.call(&"is_active"))
	if node.has_method(&"is_charged"):
		return bool(node.call(&"is_charged"))
	return false


func _dispatch_to_targets() -> void:
	var targets: Array[Node] = _resolve_target_nodes()
	for target: Node in targets:
		var tid: int = target.get_instance_id()
		if not _initialized_target_ids.has(tid):
			_initialized_target_ids.append(tid)
		_dispatch_to_single_target(target)


func _dispatch_to_single_target(target: Node) -> void:
	if target == null or not is_instance_valid(target) or target == self:
		return
	if target.has_method(&"set_powered"):
		target.call(&"set_powered", _is_powered)
	elif _is_powered and target.has_method(&"unlock"):
		target.call(&"unlock")
	elif not _is_powered and target.has_method(&"lock"):
		target.call(&"lock")


func _rebind_input_signals() -> void:
	_disconnect_all_input_signals()
	var inputs: Array[Node] = _resolve_input_nodes()
	for node: Node in inputs:
		_connect_signals_for_node(node)


func _connect_signals_for_node(node: Node) -> void:
	if node == null or not is_instance_valid(node) or node == self:
		return
	var nid: int = node.get_instance_id()
	if not _connected_input_ids.has(nid):
		_connected_input_ids.append(nid)

	var cb: Callable = Callable(self, &"_on_input_signal")
	for sig_name: StringName in INPUT_SIGNAL_NAMES:
		if node.has_signal(sig_name) and not node.is_connected(sig_name, cb):
			node.connect(sig_name, cb)
			_connected_inputs.append({
				"node": node,
				"signal": sig_name,
			})


func _disconnect_all_input_signals() -> void:
	var cb: Callable = Callable(self, &"_on_input_signal")
	for entry: Dictionary in _connected_inputs:
		var node_var: Variant = entry.get("node", null)
		var sig_var: Variant = entry.get("signal", &"")
		if is_instance_valid(node_var) and node_var is Node:
			var n: Node = node_var as Node
			var sig_name: StringName = StringName(str(sig_var))
			if not sig_name.is_empty() and n.has_signal(sig_name) and n.is_connected(sig_name, cb):
				n.disconnect(sig_name, cb)
	_connected_inputs.clear()
	_connected_input_ids.clear()


func _sync_late_bound_nodes() -> void:
	var need_mesh_rebuild: bool = false

	var inputs: Array[Node] = _resolve_input_nodes()
	for inp: Node in inputs:
		var iid: int = inp.get_instance_id()
		if not _connected_input_ids.has(iid):
			_connect_signals_for_node(inp)
			if waypoints.size() < 2 and auto_route_if_empty and not _has_valid_mesh:
				need_mesh_rebuild = true

	var targets: Array[Node] = _resolve_target_nodes()
	for tgt: Node in targets:
		var tid: int = tgt.get_instance_id()
		if not _initialized_target_ids.has(tid):
			_initialized_target_ids.append(tid)
			_dispatch_to_single_target(tgt)
			if waypoints.size() < 2 and auto_route_if_empty and not _has_valid_mesh:
				need_mesh_rebuild = true

	if need_mesh_rebuild:
		rebuild_trace_mesh()


func _on_input_signal(
	_a: Variant = null,
	_b: Variant = null,
	_c: Variant = null,
	_d: Variant = null
) -> void:
	evaluate_logic()


func _resolve_route_points() -> PackedVector3Array:
	if waypoints.size() >= 2:
		return _sanitize_polyline(waypoints)

	if not auto_route_if_empty:
		return PackedVector3Array()

	var start_n3d: Node3D = _find_first_node3d(_resolve_input_nodes())
	var end_n3d: Node3D = _find_first_node3d(_resolve_target_nodes())
	if start_n3d == null or end_n3d == null:
		return PackedVector3Array()

	var p0: Vector3 = _node_to_local_pos(start_n3d)
	var p1: Vector3 = _node_to_local_pos(end_n3d)
	if not p0.is_finite() or not p1.is_finite():
		return PackedVector3Array()

	var raw_route: PackedVector3Array = PackedVector3Array()
	if absf(p1.y - p0.y) > AUTO_ROUTE_Y_STEP_THRESHOLD_M:
		var floor_y: float = minf(p0.y, p1.y)
		raw_route.append(p0)
		raw_route.append(Vector3(p0.x, floor_y, p0.z))
		raw_route.append(Vector3(p1.x, floor_y, p0.z))
		raw_route.append(Vector3(p1.x, floor_y, p1.z))
		raw_route.append(p1)
	else:
		var mid_y: float = 0.5 * (p0.y + p1.y)
		raw_route.append(p0)
		raw_route.append(Vector3(p1.x, mid_y, p0.z))
		raw_route.append(p1)

	return _sanitize_polyline(raw_route)


func _sanitize_polyline(raw_pts: PackedVector3Array) -> PackedVector3Array:
	var clean: PackedVector3Array = PackedVector3Array()
	for pt: Vector3 in raw_pts:
		if not pt.is_finite():
			continue
		if clean.is_empty() or clean[clean.size() - 1].distance_to(pt) >= MIN_WAYPOINT_SEPARATION_M:
			clean.append(pt)
	return clean


func _find_first_node3d(nodes: Array[Node]) -> Node3D:
	for n: Node in nodes:
		if is_instance_valid(n) and n is Node3D:
			return n as Node3D
	return null


func _node_to_local_pos(target_3d: Node3D) -> Vector3:
	if target_3d == null or not is_instance_valid(target_3d):
		return Vector3.ZERO
	if is_inside_tree() and target_3d.is_inside_tree():
		var gpos: Vector3 = target_3d.global_position
		if gpos.is_finite():
			return to_local(gpos)
	var lpos: Vector3 = target_3d.position
	var self_pos: Vector3 = position if position.is_finite() else Vector3.ZERO
	return (lpos - self_pos) if lpos.is_finite() else Vector3.ZERO


func _compute_segment_normals(seg_dirs: Array[Vector3]) -> Array[Vector3]:
	var seg_count: int = seg_dirs.size()
	var normals: Array[Vector3] = []
	normals.resize(seg_count)

	for s: int in range(seg_count):
		var dir_v: Vector3 = seg_dirs[s]
		if absf(dir_v.y) < VERTICAL_CLIMB_DOT_THRESHOLD:
			var right_v: Vector3 = dir_v.cross(Vector3.UP)
			if right_v.length_squared() > 1e-6:
				right_v = right_v.normalized()
				normals[s] = right_v.cross(dir_v).normalized()
			else:
				normals[s] = Vector3.UP
		else:
			var wall_out: Vector3 = _find_vertical_wall_outward(seg_dirs, s)
			var ortho_n: Vector3 = wall_out - dir_v * wall_out.dot(dir_v)
			if ortho_n.length_squared() <= 1e-6:
				ortho_n = Vector3.BACK - dir_v * Vector3.BACK.dot(dir_v)
			if ortho_n.length_squared() <= 1e-6:
				ortho_n = Vector3.RIGHT - dir_v * Vector3.RIGHT.dot(dir_v)
			normals[s] = ortho_n.normalized()

	return normals


func _find_vertical_wall_outward(seg_dirs: Array[Vector3], vert_idx: int) -> Vector3:
	var prev_i: int = vert_idx - 1
	while prev_i >= 0:
		var d_in: Vector3 = seg_dirs[prev_i]
		var horiz_in: Vector3 = Vector3(d_in.x, 0.0, d_in.z)
		if horiz_in.length_squared() > 0.0025:
			return (-horiz_in).normalized()
		prev_i -= 1

	var next_i: int = vert_idx + 1
	var count: int = seg_dirs.size()
	while next_i < count:
		var d_out: Vector3 = seg_dirs[next_i]
		var horiz_out: Vector3 = Vector3(d_out.x, 0.0, d_out.z)
		if horiz_out.length_squared() > 0.0025:
			return horiz_out.normalized()
		next_i += 1

	return Vector3.BACK


func _build_normal_basis(normal_v: Vector3, hint_tangent: Vector3) -> Basis:
	var ny: Vector3 = normal_v.normalized() if normal_v.length_squared() > 1e-6 else Vector3.UP
	var proj_t: Vector3 = hint_tangent - ny * hint_tangent.dot(ny)
	if proj_t.length_squared() <= 1e-6:
		proj_t = _fallback_perp(ny)
	var nz: Vector3 = proj_t.normalized()
	var nx: Vector3 = ny.cross(nz).normalized()
	return Basis(nx, ny, nz)


func _fallback_perp(axis: Vector3) -> Vector3:
	var ref: Vector3 = Vector3.BACK if absf(axis.dot(Vector3.BACK)) < 0.9 else Vector3.RIGHT
	var perp: Vector3 = ref - axis * ref.dot(axis)
	if perp.length_squared() <= 1e-6:
		return Vector3.UP
	return perp.normalized()
