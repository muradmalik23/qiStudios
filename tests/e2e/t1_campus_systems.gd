extends "res://tests/e2e/E2ETestBase.gd"

# Tier 1 Feature Coverage Suite — Campus Systems (F07–F12, 32 Tests)
# Strictly opaque-box: ZERO compile-time preload() outside tests/, ZERO class_name,
# ZERO bare autoload references, ZERO Variant ':=' inference.

const LAYER_WORLD_STATIC: int = 0x01
const LAYER_INTERACT_HACK: int = 0x80

const JUNCTION_4B_COORD: Vector3 = Vector3(0.0, -12.0, 185.0)
const BELL_TOWER_COORD: Vector3 = Vector3(0.0, 0.0, 0.0)
const FOUNTAIN_COORD: Vector3 = Vector3(35.0, 0.0, -175.0)
const MEMORIAL_MALL_COORD: Vector3 = Vector3(-20.0, 0.0, 120.0)

const CANONICAL_HATCH_SPECS: Array[Dictionary] = [
	{"id": "HATCH_BHEE", "pos": Vector3(135.0, 0.0, -145.0)},
	{"id": "HATCH_STEW", "pos": Vector3(80.0, 0.0, 205.0)},
	{"id": "HATCH_KNOY", "pos": Vector3(215.0, 0.0, -135.0)},
	{"id": "HATCH_WALC", "pos": Vector3(95.0, 0.0, 70.0)},
	{"id": "HATCH_LWSN", "pos": Vector3(-225.0, 0.0, -40.0)},
	{"id": "HATCH_ANVIL", "pos": Vector3(-45.0, -12.0, 45.0)},
]

const CANONICAL_COUPLER_COORDS: Array[Vector3] = [
	Vector3(28.0, 0.0, 28.0),
	Vector3(-28.0, 0.0, 28.0),
	Vector3(28.0, 0.0, -28.0),
	Vector3(-28.0, 0.0, -28.0),
]

const CANONICAL_CALLBOX_COORDS: Array[Vector3] = [
	Vector3(175.0, 0.0, -145.0),
	Vector3(45.0, 0.0, 95.0),
	Vector3(75.0, 0.0, -115.0),
	Vector3(-175.0, 0.0, -35.0),
	Vector3(185.0, 0.0, 210.0),
	Vector3(-180.0, 0.0, -250.0),
	Vector3(-25.0, 0.0, -100.0),
	Vector3(245.0, 0.0, -175.0),
	Vector3(140.0, 0.0, 55.0),
	Vector3(-95.0, 0.0, 115.0),
	Vector3(-125.0, 0.0, -90.0),
	Vector3(-295.0, 0.0, -25.0),
	Vector3(-260.0, 0.0, 270.0),
	Vector3(5.0, 0.0, 270.0),
	Vector3(320.0, 0.0, 270.0),
	Vector3(55.0, 0.0, -320.0),
]


func get_suite_name() -> String:
	return "Tier1_CampusSystems"


func get_tier() -> int:
	return 1


func register_tests() -> void:
	# F07 — -12m Underground Steam Tunnel Network (5 tests)
	add_test("T1_F07_01_steam_tunnels_minus_12m_geometry_collider", "F07", _t1_f07_01_steam_tunnels_minus_12m_geometry_collider)
	add_test("T1_F07_02_junction_4b_safehouse_canonical_coord", "F07", _t1_f07_02_junction_4b_safehouse_canonical_coord)
	add_test("T1_F07_03_six_canonical_steam_tunnel_hatches", "F07", _t1_f07_03_six_canonical_steam_tunnel_hatches)
	add_test("T1_F07_04_steam_tunnels_rf_blocking_panopticon", "F07", _t1_f07_04_steam_tunnels_rf_blocking_panopticon)
	add_test("T1_F07_05_steam_tunnels_2_5x_heat_decay", "F07", _t1_f07_05_steam_tunnels_2_5x_heat_decay)

	# F08 — Bell Tower Panopticon Gaze & Curse Protocol (6 tests)
	add_test("T1_F08_01_panopticon_cone_180m_and_sweep", "F08", _t1_f08_01_panopticon_cone_180m_and_sweep)
	add_test("T1_F08_02_panopticon_optical_lock_2_2s_signal", "F08", _t1_f08_02_panopticon_optical_lock_2_2s_signal)
	add_test("T1_F08_03_panopticon_sweep_doubles_at_3_stars", "F08", _t1_f08_03_panopticon_sweep_doubles_at_3_stars)
	add_test("T1_F08_04_curse_protocol_under_arches_5_star_knockback", "F08", _t1_f08_04_curse_protocol_under_arches_5_star_knockback)
	add_test("T1_F08_05_four_resonance_couplers_at_pm28", "F08", _t1_f08_05_four_resonance_couplers_at_pm28)
	add_test("T1_F08_06_destroying_4_couplers_stuns_eye_45s", "F08", _t1_f08_06_destroying_4_couplers_stuns_eye_45s)

	# F09 — Engineering Fountain -196C LN2 Cryo-Basin (5 tests)
	add_test("T1_F09_01_fountain_38m_basin_and_55m_cryo_fog", "F09", _t1_f09_01_fountain_38m_basin_and_55m_cryo_fog)
	add_test("T1_F09_02_cryo_fog_blinds_optical_lock", "F09", _t1_f09_02_cryo_fog_blinds_optical_lock)
	add_test("T1_F09_03_three_cryo_regulator_pylons", "F09", _t1_f09_03_three_cryo_regulator_pylons)
	add_test("T1_F09_04_ln2_valve_applies_brittle_frozen_3x", "F09", _t1_f09_04_ln2_valve_applies_brittle_frozen_3x)
	add_test("T1_F09_05_fountain_valve_refills_cryo_cells", "F09", _t1_f09_05_fountain_valve_refills_cryo_cells)

	# F10 — Dynamic Weather, Time Cycle, Traffic & Crowds (5 tests)
	add_test("T1_F10_01_weather_controller_rain_wetness_signal", "F10", _t1_f10_01_weather_controller_rain_wetness_signal)
	add_test("T1_F10_02_weather_fog_density_canonical_range", "F10", _t1_f10_02_weather_fog_density_canonical_range)
	add_test("T1_F10_03_traffic_manager_spawns_moves_vehicles", "F10", _t1_f10_03_traffic_manager_spawns_moves_vehicles)
	add_test("T1_F10_04_pedestrian_crowd_multimesh_gpu", "F10", _t1_f10_04_pedestrian_crowd_multimesh_gpu)
	add_test("T1_F10_05_crowd_reacts_to_combat_heat", "F10", _t1_f10_05_crowd_reacts_to_combat_heat)

	# F11 — 16 Blue-Light Emergency Callboxes (5 tests)
	add_test("T1_F11_01_sixteen_canonical_callbox_positions", "F11", _t1_f11_01_sixteen_canonical_callbox_positions)
	add_test("T1_F11_02_blue_light_callbox_scene_structure", "F11", _t1_f11_02_blue_light_callbox_scene_structure)
	add_test("T1_F11_03_main_world_mounts_16_callboxes", "F11", _t1_f11_03_main_world_mounts_16_callboxes)
	add_test("T1_F11_04_callbox_2_5s_channel_wipes_3_stars", "F11", _t1_f11_04_callbox_2_5s_channel_wipes_3_stars)
	add_test("T1_F11_05_callbox_90s_cooldown", "F11", _t1_f11_05_callbox_90s_cooldown)

	# F12 — 5-Star "Academic Probation" Wanted System (6 tests)
	add_test("T1_F12_01_campus_director_baseline_zero_heat", "F12", _t1_f12_01_campus_director_baseline_zero_heat)
	add_test("T1_F12_02_five_star_tier_thresholds_and_signal", "F12", _t1_f12_02_five_star_tier_thresholds_and_signal)
	add_test("T1_F12_03_heat_crime_increments", "F12", _t1_f12_03_heat_crime_increments)
	add_test("T1_F12_04_memorial_mall_grass_violation_plus_80", "F12", _t1_f12_04_memorial_mall_grass_violation_plus_80)
	add_test("T1_F12_05_stealth_short_circuit_kill_zero_heat", "F12", _t1_f12_05_stealth_short_circuit_kill_zero_heat)
	add_test("T1_F12_06_escalating_pursuit_composition", "F12", _t1_f12_06_escalating_pursuit_composition)


# =============================================================================
# Shared Opaque-Box Helpers (Zero Compile-Time Coupling, Strict Typing)
# =============================================================================

func _disconnect_capture(cap: Dictionary) -> void:
	var disc: Variant = cap.get("disconnect", null)
	if disc is Callable and (disc as Callable).is_valid():
		(disc as Callable).call()


func _add_sandbox_floor(sandbox: Node3D, y_top: float = 0.0) -> StaticBody3D:
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.name = "TestFloor"
	floor_body.collision_layer = LAYER_WORLD_STATIC
	floor_body.collision_mask = 0x00
	floor_body.position = Vector3(0.0, y_top - 0.5, 0.0)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	col.shape = box
	floor_body.add_child(col)
	sandbox.add_child(floor_body)
	return floor_body


func _has_property(obj: Object, prop_name: StringName) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var target: String = String(prop_name)
	for prop: Dictionary in obj.get_property_list():
		if str(prop.get("name", "")) == target:
			return true
	return false


func _get_first_prop(obj: Object, candidates: Array[StringName], out_info: Dictionary) -> Variant:
	out_info["found"] = false
	out_info["name"] = &""
	if obj == null or not is_instance_valid(obj):
		return null
	for prop_name: StringName in candidates:
		if _has_property(obj, prop_name):
			out_info["found"] = true
			out_info["name"] = prop_name
			return obj.get(prop_name)
	return null


func _set_first_prop(obj: Object, candidates: Array[StringName], val: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop_name: StringName in candidates:
		if _has_property(obj, prop_name):
			obj.set(prop_name, val)
			return true
	return false


func _get_matching_method_dicts(obj: Object, method_name: StringName) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if obj == null or not is_instance_valid(obj):
		return out
	var target: String = String(method_name)
	if obj is Script:
		var scr: Script = obj as Script
		for sm: Dictionary in scr.get_script_method_list():
			if str(sm.get("name", "")) == target:
				if (int(sm.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
					out.append(sm)
		if not out.is_empty():
			return out
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target:
			out.append(m)
	return out


func _arg_matches_param(arg_val: Variant, param_info: Dictionary) -> bool:
	var expected_type: int = int(param_info.get("type", TYPE_NIL))
	if expected_type == TYPE_NIL:
		return true
	var actual_type: int = typeof(arg_val)
	if actual_type == TYPE_NIL:
		return expected_type == TYPE_OBJECT
	if actual_type == expected_type:
		if expected_type != TYPE_OBJECT:
			return true
		var expected_class: String = str(param_info.get("class_name", "")).strip_edges()
		if expected_class.is_empty() or expected_class == "Object":
			return true
		if arg_val is Object and is_instance_valid(arg_val):
			var arg_obj: Object = arg_val as Object
			if arg_obj.is_class(expected_class):
				return true
			if ClassDB.class_exists(expected_class):
				return false
			var cur_scr: Variant = arg_obj.get_script()
			while cur_scr is Script:
				var scr_obj: Script = cur_scr as Script
				if String(scr_obj.get_global_name()) == expected_class:
					return true
				if scr_obj.resource_path.get_file().get_basename() == expected_class:
					return true
				cur_scr = scr_obj.get_base_script()
		return false
	if (actual_type == TYPE_INT or actual_type == TYPE_FLOAT) and (expected_type == TYPE_INT or expected_type == TYPE_FLOAT):
		return true
	if (actual_type == TYPE_STRING or actual_type == TYPE_STRING_NAME) and (expected_type == TYPE_STRING or expected_type == TYPE_STRING_NAME):
		return true
	return false


func _method_accepts_args(obj: Object, method_name: StringName, args: Array) -> bool:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method_name):
		return false
	var arg_count: int = args.size()
	var methods: Array[Dictionary] = _get_matching_method_dicts(obj, method_name)
	for m: Dictionary in methods:
		var args_raw: Variant = m.get("args", [])
		var defs_raw: Variant = m.get("default_args", [])
		var flags: int = int(m.get("flags", 0))
		var is_vararg: bool = (flags & METHOD_FLAG_VARARG) != 0
		var param_list: Array = (args_raw as Array) if args_raw is Array else []
		var max_args: int = param_list.size()
		var def_count: int = (defs_raw as Array).size() if defs_raw is Array else 0
		var min_args: int = maxi(0, max_args - def_count)
		if arg_count < min_args:
			continue
		if not is_vararg and arg_count > max_args:
			continue
		var types_ok: bool = true
		var check_count: int = mini(arg_count, max_args)
		for i: int in range(check_count):
			var p_entry: Variant = param_list[i]
			if p_entry is Dictionary:
				if not _arg_matches_param(args[i], p_entry as Dictionary):
					types_ok = false
					break
		if types_ok:
			return true
	return false


func _method_accepts_arg_count(obj: Object, method_name: StringName, arg_count: int) -> bool:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method_name):
		return false
	var methods: Array[Dictionary] = _get_matching_method_dicts(obj, method_name)
	for m: Dictionary in methods:
		var args_raw: Variant = m.get("args", [])
		var defs_raw: Variant = m.get("default_args", [])
		var flags: int = int(m.get("flags", 0))
		var is_vararg: bool = (flags & METHOD_FLAG_VARARG) != 0
		var max_args: int = (args_raw as Array).size() if args_raw is Array else 0
		var def_count: int = (defs_raw as Array).size() if defs_raw is Array else 0
		var min_args: int = maxi(0, max_args - def_count)
		if arg_count >= min_args and (is_vararg or arg_count <= max_args):
			return true
	return false


func _call_first_matching_method(obj: Object, candidates: Array[StringName], args: Array, out_info: Dictionary) -> Variant:
	out_info["called"] = false
	out_info["method"] = &""
	if obj == null or not is_instance_valid(obj):
		return null
	for m: StringName in candidates:
		if _method_accepts_args(obj, m, args):
			out_info["called"] = true
			out_info["method"] = m
			return safe_call(obj, m, args)
	return null


func _is_transform_finite(t: Transform3D) -> bool:
	return (
		t.origin.is_finite()
		and t.basis.x.is_finite()
		and t.basis.y.is_finite()
		and t.basis.z.is_finite()
	)


func _angle_diff_deg(a_deg: float, b_deg: float) -> float:
	var diff: float = fmod(b_deg - a_deg + 540.0, 360.0) - 180.0
	return diff


func _raycast_3d(sandbox: Node3D, from_pos: Vector3, to_pos: Vector3, mask: int) -> Dictionary:
	var world_3d: World3D = sandbox.get_world_3d()
	if world_3d == null or world_3d.direct_space_state == null:
		return {}
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pos, to_pos, mask)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	return world_3d.direct_space_state.intersect_ray(query)


func _collect_nodes_recursive(root: Node, out_nodes: Array[Node]) -> void:
	if root == null or not is_instance_valid(root):
		return
	out_nodes.append(root)
	for child: Node in root.get_children():
		_collect_nodes_recursive(child, out_nodes)


func _compute_subtree_world_aabb(root: Node) -> Dictionary:
	var nodes: Array[Node] = []
	_collect_nodes_recursive(root, nodes)
	var has_any: bool = false
	var merged: AABB = AABB()
	for n: Node in nodes:
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var local_aabb: AABB = mi.mesh.get_aabb()
				var world_aabb: AABB = mi.global_transform * local_aabb
				if not has_any:
					merged = world_aabb
					has_any = true
				else:
					merged = merged.merge(world_aabb)
	return {"valid": has_any, "aabb": merged}


func _collect_meshes_in_y_band(root: Node, min_y: float, max_y: float) -> Array[MeshInstance3D]:
	var matched: Array[MeshInstance3D] = []
	var nodes: Array[Node] = []
	_collect_nodes_recursive(root, nodes)
	for n: Node in nodes:
		if n is MeshInstance3D:
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var world_aabb: AABB = mi.global_transform * mi.mesh.get_aabb()
				var y_lo: float = world_aabb.position.y
				var y_hi: float = world_aabb.end.y
				if y_hi >= min_y and y_lo <= max_y:
					matched.append(mi)
	return matched


func _instantiate_script_node(script_path: String, parent: Node) -> Node:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var obj: Variant = scr.call(&"new")
	if obj == null or not (obj is Node):
		return null
	var node: Node = obj as Node
	if parent != null and is_instance_valid(parent):
		parent.add_child(node)
	else:
		get_test_sandbox().add_child(node)
	return node


func _build_from_procgen_script(script_path: String, build_methods: Array[StringName]) -> Node:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	var sandbox: Node3D = get_test_sandbox()
	# Try static build methods on Script first
	for m: StringName in build_methods:
		if scr.has_method(m):
			var built_static: Variant = null
			if _method_accepts_args(scr, m, []):
				built_static = safe_call(scr, m, [])
			elif _method_accepts_args(scr, m, [sandbox]):
				built_static = safe_call(scr, m, [sandbox])
			if built_static is Node:
				var static_node: Node = built_static as Node
				if static_node.get_parent() == null:
					sandbox.add_child(static_node)
				return static_node
	if not scr.can_instantiate():
		return null
	var inst: Variant = scr.call(&"new")
	if inst == null or not (inst is Object):
		return null
	var obj: Object = inst as Object
	if obj is Node:
		sandbox.add_child(obj as Node)
	for m: StringName in build_methods:
		if _method_accepts_args(obj, m, []):
			var built0: Variant = safe_call(obj, m, [])
			if built0 is Node:
				var node0: Node = built0 as Node
				if node0.get_parent() == null:
					sandbox.add_child(node0)
				return node0
			if obj is Node:
				return obj as Node
		elif _method_accepts_args(obj, m, [sandbox]):
			var built1: Variant = safe_call(obj, m, [sandbox])
			if built1 is Node:
				var node1: Node = built1 as Node
				if node1.get_parent() == null:
					sandbox.add_child(node1)
				return node1
			if obj is Node:
				return obj as Node
	if obj is Node:
		return obj as Node
	return null


func _boot_main_world_only(out_meta: Dictionary) -> Node:
	var no_methods: Array[StringName] = []
	return _boot_world_or_builder("", no_methods, out_meta)


func _boot_world_or_builder(builder_path: String, build_methods: Array[StringName], out_meta: Dictionary) -> Node:
	out_meta["from_main_world"] = false
	var sandbox: Node3D = get_test_sandbox()
	var world: Node = instantiate_scene("res://world/MainWorld.tscn", sandbox)
	if world != null:
		out_meta["from_main_world"] = true
		return world
	if not builder_path.is_empty():
		return _build_from_procgen_script(builder_path, build_methods)
	return null


# --- Global / Autoload State Snapshot & Restore Helpers ---

func _has_shader_global(param_name: StringName) -> bool:
	var pname: String = String(param_name)
	var list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	if list.has(pname):
		return true
	return ProjectSettings.has_setting("shader_globals/" + pname)


func _get_rain_wetness_global() -> Dictionary:
	var list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	var in_rs: bool = list.has("global_rain_wetness")
	var in_ps: bool = ProjectSettings.has_setting("shader_globals/global_rain_wetness")
	if not in_rs and not in_ps:
		return {"registered": false, "value": 0.0, "headless_null": false}
	if in_rs:
		var raw: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
		if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT:
			return {"registered": true, "value": float(raw), "headless_null": false}
	var fallback_val: float = 0.65
	var found_fallback: bool = false
	var gs: Node = get_autoload(&"GameState")
	if gs != null and is_instance_valid(gs) and _has_property(gs, &"rain_wetness"):
		var gs_raw: Variant = gs.get(&"rain_wetness")
		if typeof(gs_raw) == TYPE_FLOAT or typeof(gs_raw) == TYPE_INT:
			fallback_val = float(gs_raw)
			found_fallback = true
	if not found_fallback and in_ps:
		var ps_raw: Variant = ProjectSettings.get_setting("shader_globals/global_rain_wetness", null)
		if ps_raw is Dictionary:
			var ps_val: Variant = (ps_raw as Dictionary).get("value", 0.65)
			if typeof(ps_val) == TYPE_FLOAT or typeof(ps_val) == TYPE_INT:
				fallback_val = float(ps_val)
	return {"registered": true, "value": fallback_val, "headless_null": true}


func _set_rain_wetness_global(val: float) -> void:
	var list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	if list.has("global_rain_wetness"):
		RenderingServer.global_shader_parameter_set(&"global_rain_wetness", val)


func _read_heat_score(director: Node) -> Dictionary:
	if director == null or not is_instance_valid(director):
		return {"found": false, "value": 0.0}
	var info: Dictionary = {}
	var m_candidates: Array[StringName] = [&"get_heat_score", &"get_heat"]
	var res_m: Variant = _call_first_matching_method(director, m_candidates, [], info)
	if bool(info.get("called", false)):
		return {"found": true, "value": float(res_m)}
	var p_candidates: Array[StringName] = [&"heat_score", &"current_heat", &"heat"]
	var res_p: Variant = _get_first_prop(director, p_candidates, info)
	if bool(info.get("found", false)):
		return {"found": true, "value": float(res_p)}
	return {"found": false, "value": 0.0}


func _read_heat_stars(director: Node) -> Dictionary:
	if director == null or not is_instance_valid(director):
		return {"found": false, "value": 0}
	var info: Dictionary = {}
	var m_candidates: Array[StringName] = [
		&"get_heat_stars",
		&"get_stars",
		&"get_wanted_level",
		&"get_star_level",
		&"get_heat_level",
	]
	var res_m: Variant = _call_first_matching_method(director, m_candidates, [], info)
	if bool(info.get("called", false)):
		return {"found": true, "value": int(res_m)}
	var p_candidates: Array[StringName] = [
		&"heat_stars",
		&"stars",
		&"wanted_level",
		&"star_level",
		&"heat_level",
	]
	var res_p: Variant = _get_first_prop(director, p_candidates, info)
	if bool(info.get("found", false)):
		return {"found": true, "value": int(res_p)}
	return {"found": false, "value": 0}


func _write_heat_score(director: Node, score: float) -> bool:
	if director == null or not is_instance_valid(director):
		return false
	var clamped_score: float = clampf(score, 0.0, 1000.0)
	var info: Dictionary = {}
	if is_equal_approx(clamped_score, 0.0):
		var reset_methods: Array[StringName] = [&"reset_heat", &"clear_heat"]
		_call_first_matching_method(director, reset_methods, [], info)
		if bool(info.get("called", false)):
			return true
	var set_methods: Array[StringName] = [&"set_heat_score", &"set_heat"]
	_call_first_matching_method(director, set_methods, [clamped_score], info)
	if bool(info.get("called", false)):
		return true
	var p_candidates: Array[StringName] = [&"heat_score", &"current_heat", &"heat"]
	if _set_first_prop(director, p_candidates, clamped_score):
		return true
	var add_methods: Array[StringName] = [&"add_heat", &"add_heat_score"]
	var cur_read: Dictionary = _read_heat_score(director)
	if bool(cur_read.get("found", false)):
		var cur_val: float = float(cur_read.get("value", 0.0))
		var delta: float = clamped_score - cur_val
		if is_equal_approx(delta, 0.0):
			return true
		if delta > 0.0:
			_call_first_matching_method(director, add_methods, [delta], info)
			if bool(info.get("called", false)):
				var verify_add: Dictionary = _read_heat_score(director)
				if absf(float(verify_add.get("value", -999.0)) - clamped_score) <= 1.0:
					return true
	var gs: Node = get_autoload(&"GameState")
	if gs != null and is_instance_valid(gs):
		var gs_set_methods: Array[StringName] = [&"set_heat_score", &"set_heat"]
		_call_first_matching_method(gs, gs_set_methods, [clamped_score], info)
		if bool(info.get("called", false)):
			var verify_gs: Dictionary = _read_heat_score(director)
			if not bool(verify_gs.get("found", false)) or absf(float(verify_gs.get("value", -999.0)) - clamped_score) <= 1.0:
				return true
	var reset_methods2: Array[StringName] = [&"reset_heat", &"clear_heat"]
	_call_first_matching_method(director, reset_methods2, [], info)
	if bool(info.get("called", false)):
		if clamped_score > 0.0:
			_call_first_matching_method(director, add_methods, [clamped_score], info)
			return bool(info.get("called", false))
		return true
	return false


func _snapshot_global_state() -> Dictionary:
	var snap: Dictionary = {
		"has_heat": false,
		"heat_score": 0.0,
		"has_rain": false,
		"rain_wetness": 0.65,
		"has_gs_dict": false,
		"gs_dict": {},
		"gs_props": {},
	}
	var director: Node = get_autoload(&"CampusDirector")
	if director != null:
		var h: Dictionary = _read_heat_score(director)
		snap["has_heat"] = bool(h.get("found", false))
		snap["heat_score"] = float(h.get("value", 0.0))
	var rain: Dictionary = _get_rain_wetness_global()
	snap["has_rain"] = bool(rain.get("registered", false))
	snap["rain_wetness"] = float(rain.get("value", 0.65))
	var gs: Node = get_autoload(&"GameState")
	if gs != null and is_instance_valid(gs):
		var info: Dictionary = {}
		var to_dict_m: Array[StringName] = [&"to_dict"]
		var d_raw: Variant = _call_first_matching_method(gs, to_dict_m, [], info)
		if bool(info.get("called", false)) and d_raw is Dictionary:
			snap["has_gs_dict"] = true
			snap["gs_dict"] = (d_raw as Dictionary).duplicate(true)
		else:
			var saved_props: Dictionary = {}
			var prop_names: Array[StringName] = [
				&"ending_choice",
				&"active_ending",
				&"ending_id",
				&"completed_ending",
				&"is_in_steam_tunnels",
				&"is_in_cryo_fog",
				&"rain_wetness",
				&"weather_state",
				&"current_weather",
				&"panopticon_lock_progress",
			]
			for pn: StringName in prop_names:
				if _has_property(gs, pn):
					saved_props[pn] = gs.get(pn)
			snap["gs_props"] = saved_props
	return snap


func _restore_global_state(snap: Dictionary) -> void:
	var gs: Node = get_autoload(&"GameState")
	if gs != null and is_instance_valid(gs):
		if bool(snap.get("has_gs_dict", false)):
			var info_gs: Dictionary = {}
			var from_dict_m: Array[StringName] = [&"from_dict"]
			var gs_d: Variant = snap.get("gs_dict", {})
			if gs_d is Dictionary:
				_call_first_matching_method(gs, from_dict_m, [(gs_d as Dictionary).duplicate(true)], info_gs)
		else:
			var saved_props_raw: Variant = snap.get("gs_props", {})
			if saved_props_raw is Dictionary:
				var saved_props: Dictionary = saved_props_raw as Dictionary
				for pn_var: Variant in saved_props.keys():
					var pn: StringName = StringName(str(pn_var))
					if _has_property(gs, pn):
						gs.set(pn, saved_props[pn_var])
	var director: Node = get_autoload(&"CampusDirector")
	if director != null and is_instance_valid(director) and bool(snap.get("has_heat", false)):
		var tunnel_methods: Array[StringName] = [&"set_in_steam_tunnels", &"set_player_in_steam_tunnels"]
		var info: Dictionary = {}
		_call_first_matching_method(director, tunnel_methods, [false], info)
		var los_methods: Array[StringName] = [&"set_player_in_los", &"set_panopticon_los"]
		_call_first_matching_method(director, los_methods, [false], info)
		var target_heat: float = float(snap.get("heat_score", 0.0))
		var cur_h: Dictionary = _read_heat_score(director)
		if not bool(cur_h.get("found", false)) or not is_equal_approx(float(cur_h.get("value", -1.0)), target_heat):
			_write_heat_score(director, target_heat)
	if bool(snap.get("has_rain", false)):
		_set_rain_wetness_global(float(snap.get("rain_wetness", 0.65)))


func _get_panopticon_controller(world_root: Node) -> Node:
	if world_root != null and is_instance_valid(world_root):
		var found: Array[Node] = find_nodes_by_class_or_name(world_root, "PanopticonEyeController")
		if not found.is_empty():
			return found[0]
		var alt: Array[Node] = find_nodes_by_class_or_name(world_root, "PanopticonEye")
		if not alt.is_empty():
			return alt[0]
	return _instantiate_script_node("res://world/PanopticonEyeController.gd", get_test_sandbox())


func _step_node_dt(node: Node, total_sec: float, step_dt: float = 0.1) -> void:
	if node == null or not is_instance_valid(node):
		return
	var steps: int = maxi(1, int(ceil(total_sec / step_dt)))
	var info: Dictionary = {}
	var step_methods: Array[StringName] = [
		&"step_simulation",
		&"simulate_step",
		&"tick",
		&"update_tracking",
		&"process_heat_decay",
		&"step_heat_decay",
		&"advance_time",
		&"_physics_process",
		&"_process",
	]
	for _i: int in range(steps):
		_call_first_matching_method(node, step_methods, [step_dt], info)


func _read_panopticon_lock_state(eye: Node) -> Dictionary:
	var result: Dictionary = {
		"found_tracking": false,
		"is_tracking": false,
		"found_progress": false,
		"lock_progress": 0.0,
	}
	if eye == null or not is_instance_valid(eye):
		return result
	var info: Dictionary = {}
	var tr_methods: Array[StringName] = [&"is_tracking_player", &"get_is_tracking_player", &"is_locking"]
	var tr_m: Variant = _call_first_matching_method(eye, tr_methods, [], info)
	if bool(info.get("called", false)):
		result["found_tracking"] = true
		result["is_tracking"] = bool(tr_m)
	else:
		var tr_props: Array[StringName] = [&"is_tracking_player", &"tracking_player", &"is_locking"]
		var tr_p: Variant = _get_first_prop(eye, tr_props, info)
		if bool(info.get("found", false)):
			result["found_tracking"] = true
			result["is_tracking"] = bool(tr_p)

	var lp_methods: Array[StringName] = [&"get_lock_progress", &"get_optical_lock_progress"]
	var lp_m: Variant = _call_first_matching_method(eye, lp_methods, [], info)
	if bool(info.get("called", false)):
		result["found_progress"] = true
		result["lock_progress"] = float(lp_m)
	else:
		var lp_props: Array[StringName] = [&"lock_progress", &"optical_lock_progress", &"lock_gauge"]
		var lp_p: Variant = _get_first_prop(eye, lp_props, info)
		if bool(info.get("found", false)):
			result["found_progress"] = true
			result["lock_progress"] = float(lp_p)
	return result


func _read_panopticon_yaw_deg(eye: Node) -> float:
	if eye == null or not is_instance_valid(eye):
		return 0.0
	var info: Dictionary = {}
	var yaw_methods: Array[StringName] = [&"get_sweep_angle_deg", &"get_yaw_deg", &"get_current_yaw_deg"]
	var ym: Variant = _call_first_matching_method(eye, yaw_methods, [], info)
	if bool(info.get("called", false)):
		return float(ym)
	var yaw_props: Array[StringName] = [&"sweep_angle_deg", &"current_yaw_deg", &"yaw_deg"]
	var yp: Variant = _get_first_prop(eye, yaw_props, info)
	if bool(info.get("found", false)):
		return float(yp)
	var yaw_rad_props: Array[StringName] = [&"sweep_angle", &"current_yaw", &"yaw"]
	var yrp: Variant = _get_first_prop(eye, yaw_rad_props, info)
	if bool(info.get("found", false)):
		return rad_to_deg(float(yrp))
	var pivots: Array[Node] = find_nodes_by_class_or_name(eye, "Pivot")
	for p: Node in pivots:
		if p is Node3D:
			return (p as Node3D).rotation_degrees.y
	var beams: Array[Node] = find_nodes_by_class_or_name(eye, "SpotLight3D")
	for b: Node in beams:
		if b is Node3D:
			return (b as Node3D).global_rotation_degrees.y
	if eye is Node3D:
		return (eye as Node3D).global_rotation_degrees.y
	return 0.0


func _get_panopticon_beam_horiz_dir(eye: Node) -> Vector3:
	var spotlights: Array[Node] = find_nodes_by_class_or_name(eye, "SpotLight3D")
	for s: Node in spotlights:
		if s is Node3D:
			var fwd: Vector3 = -(s as Node3D).global_transform.basis.z
			var horiz: Vector3 = Vector3(fwd.x, 0.0, fwd.z)
			if horiz.length() > 0.01:
				return horiz.normalized()
	var yaw_rad: float = deg_to_rad(_read_panopticon_yaw_deg(eye))
	return Vector3(sin(yaw_rad), 0.0, cos(yaw_rad)).normalized()


func _bind_panopticon_target(eye: Node, target: Node3D) -> void:
	if eye == null or target == null:
		return
	if not target.is_in_group(&"player"):
		target.add_to_group(&"player")
	var info: Dictionary = {}
	var bind_methods: Array[StringName] = [&"set_target", &"set_player", &"set_tracked_target"]
	_call_first_matching_method(eye, bind_methods, [target], info)
	var bind_props: Array[StringName] = [&"target_player", &"player_node", &"target", &"player"]
	_set_first_prop(eye, bind_props, target)


func _aim_panopticon_at(eye: Node, world_pos: Vector3) -> void:
	if eye == null or not is_instance_valid(eye):
		return
	var info: Dictionary = {}
	var aim_methods: Array[StringName] = [&"aim_at", &"look_at_target", &"force_aim_at", &"point_at"]
	_call_first_matching_method(eye, aim_methods, [world_pos], info)
	if bool(info.get("called", false)):
		return
	var dir: Vector3 = Vector3(world_pos.x, 0.0, world_pos.z)
	if dir.length() > 0.01:
		var yaw_deg: float = rad_to_deg(atan2(dir.x, dir.z))
		var angle_methods: Array[StringName] = [&"set_sweep_angle_deg", &"set_yaw_deg"]
		_call_first_matching_method(eye, angle_methods, [yaw_deg], info)
		if not bool(info.get("called", false)):
			var angle_props: Array[StringName] = [&"sweep_angle_deg", &"current_yaw_deg", &"yaw_deg"]
			_set_first_prop(eye, angle_props, yaw_deg)


func _trigger_callbox_channel(callbox: Node, actor: Node = null) -> bool:
	if callbox == null or not is_instance_valid(callbox):
		return false
	var info: Dictionary = {}
	var start_methods: Array[StringName] = [
		&"begin_channel",
		&"start_channel",
		&"start_hack",
		&"start_interact",
	]
	if actor != null:
		_call_first_matching_method(callbox, start_methods, [actor], info)
	if not bool(info.get("called", false)):
		_call_first_matching_method(callbox, start_methods, [], info)
	if bool(info.get("called", false)):
		var adv_methods: Array[StringName] = [&"advance_channel", &"update_channel", &"tick_channel", &"_physics_process", &"_process"]
		for _i: int in range(28):
			_call_first_matching_method(callbox, adv_methods, [0.1], info)
		return true

	var direct_methods: Array[StringName] = [
		&"complete_channel",
		&"complete_hack",
		&"activate_heat_wipe",
		&"trigger_wipe",
		&"interact",
		&"activate",
		&"use",
	]
	if actor != null:
		_call_first_matching_method(callbox, direct_methods, [actor], info)
	if not bool(info.get("called", false)):
		_call_first_matching_method(callbox, direct_methods, [], info)
	if bool(info.get("called", false)):
		# If interact() initiated a 2.5s hold timer rather than immediate completion, advance it 2.8s.
		var prog_info: Dictionary = {}
		var prog_props: Array[StringName] = [&"is_channeling", &"channeling", &"channel_active"]
		var channeling_val: Variant = _get_first_prop(callbox, prog_props, prog_info)
		if bool(prog_info.get("found", false)) and bool(channeling_val):
			var step_m: Array[StringName] = [&"advance_channel", &"update_channel", &"_physics_process", &"_process"]
			for _j: int in range(28):
				_call_first_matching_method(callbox, step_m, [0.1], info)
		return true
	return false


func _read_enemy_vitals(enemy: Node) -> Dictionary:
	var out: Dictionary = {"found_hp": false, "hp": 0.0, "found_shield": false, "shield": 0.0}
	if enemy == null or not is_instance_valid(enemy):
		return out
	var info: Dictionary = {}
	var hp_m: Array[StringName] = [&"get_hp", &"get_health", &"get_current_hp"]
	var hp_val: Variant = _call_first_matching_method(enemy, hp_m, [], info)
	if bool(info.get("called", false)):
		out["found_hp"] = true
		out["hp"] = float(hp_val)
	else:
		var hp_p: Array[StringName] = [&"hp", &"current_hp", &"health", &"current_health"]
		var hp_pv: Variant = _get_first_prop(enemy, hp_p, info)
		if bool(info.get("found", false)):
			out["found_hp"] = true
			out["hp"] = float(hp_pv)

	var sh_m: Array[StringName] = [&"get_shield", &"get_current_shield"]
	var sh_val: Variant = _call_first_matching_method(enemy, sh_m, [], info)
	if bool(info.get("called", false)):
		out["found_shield"] = true
		out["shield"] = float(sh_val)
	else:
		var sh_p: Array[StringName] = [&"shield", &"current_shield", &"shields"]
		var sh_pv: Variant = _get_first_prop(enemy, sh_p, info)
		if bool(info.get("found", false)):
			out["found_shield"] = true
			out["shield"] = float(sh_pv)
	return out


func _is_enemy_brittle_frozen(enemy: Node) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var info: Dictionary = {}
	var m_candidates: Array[StringName] = [&"is_brittle_frozen", &"is_frozen", &"has_status"]
	for m: StringName in m_candidates:
		if m == &"has_status":
			if _method_accepts_args(enemy, m, [&"BRITTLE_FROZEN"]):
				if bool(safe_call(enemy, m, [&"BRITTLE_FROZEN"], false)):
					return true
		elif _method_accepts_args(enemy, m, []):
			if bool(safe_call(enemy, m, [], false)):
				return true
	var p_bools: Array[StringName] = [&"is_brittle_frozen", &"brittle_frozen", &"is_frozen", &"frozen"]
	var pb: Variant = _get_first_prop(enemy, p_bools, info)
	if bool(info.get("found", false)) and bool(pb):
		return true
	var p_timers: Array[StringName] = [&"brittle_frozen_timer", &"frozen_timer", &"freeze_timer"]
	var pt: Variant = _get_first_prop(enemy, p_timers, info)
	if bool(info.get("found", false)) and float(pt) > 0.0:
		return true
	var p_status: Array[StringName] = [&"status", &"status_effect", &"cryo_state"]
	var ps: Variant = _get_first_prop(enemy, p_status, info)
	if bool(info.get("found", false)) and str(ps).to_upper().contains("FROZEN"):
		return true
	return false


func _apply_kinetic_damage(enemy: Node, amount: float) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var m_candidates: Array[StringName] = [&"take_damage", &"apply_damage", &"damage", &"receive_damage"]
	for m: StringName in m_candidates:
		if _method_accepts_args(enemy, m, [amount]):
			safe_call(enemy, m, [amount])
			return true
		if _method_accepts_args(enemy, m, [amount, false]):
			safe_call(enemy, m, [amount, false])
			return true
		if _method_accepts_args(enemy, m, [amount, false, &"kinetic"]):
			safe_call(enemy, m, [amount, false, &"kinetic"])
			return true
	return false


func _composition_contains_any_token(comp: Variant, tokens: Array[String]) -> bool:
	var serialized: String = var_to_str(comp).to_lower()
	for tok: String in tokens:
		if serialized.contains(tok.to_lower()):
			return true
	return false


# =============================================================================
# F07 — -12m Underground Steam Tunnel Network (5 Tests)
# =============================================================================

func _t1_f07_01_steam_tunnels_minus_12m_geometry_collider() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [
		&"build_campus",
		&"build_steam_tunnels",
		&"generate_steam_tunnels",
		&"generate_campus",
		&"build",
	]
	var world_root: Node = _boot_world_or_builder("res://procgen/CampusLayoutGenerator.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or CampusLayoutGenerator.gd must build Steam Tunnels"):
		return

	await step_frames(2)
	await step_physics(2)

	var tunnel_meshes: Array[MeshInstance3D] = _collect_meshes_in_y_band(world_root, -14.5, -7.5)
	assert_ge(float(tunnel_meshes.size()), 1.0, "Steam Tunnel network must contain vaulted MeshInstance3D geometry around Y = -12.0m")

	var hit: Dictionary = _raycast_3d(
		get_test_sandbox(),
		Vector3(0.0, -9.0, 185.0),
		Vector3(0.0, -15.0, 185.0),
		LAYER_WORLD_STATIC
	)
	if not assert_false(hit.is_empty(), "Downward WORLD_STATIC ray at Junction 4B (0, -9.. -15, +185) must hit -12m tunnel floor"):
		return

	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO) as Vector3
	assert_in_range(hit_pos.y, -12.6, -11.4, "Steam Tunnel floor collider must sit at Y ~= -12.0m")
	var collider: Variant = hit.get("collider", null)
	if assert_not_null(collider, "Steam Tunnel raycast hit must return a valid Jolt collider"):
		if collider is CollisionObject3D:
			var layer_bits: int = (collider as CollisionObject3D).collision_layer
			assert_ne(layer_bits & LAYER_WORLD_STATIC, 0, "Steam Tunnel floor collider must be on WORLD_STATIC layer (0x01)")


func _t1_f07_02_junction_4b_safehouse_canonical_coord() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [
		&"build_campus",
		&"build_steam_tunnels",
		&"generate_steam_tunnels",
		&"generate_campus",
		&"build",
	]
	var world_root: Node = _boot_world_or_builder("res://procgen/CampusLayoutGenerator.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or CampusLayoutGenerator.gd required for Junction 4B check"):
		return

	await step_frames(2)
	await step_physics(2)

	var found_node: Node3D = null
	var tokens: Array[String] = ["Junction4B", "Junction_4B", "Safehouse", "Junction"]
	for tok: String in tokens:
		var matches: Array[Node] = find_nodes_by_class_or_name(world_root, tok)
		for m: Node in matches:
			if m is Node3D:
				found_node = m as Node3D
				break
		if found_node != null:
			break

	if not assert_not_null(found_node, "Junction 4B Safehouse Node3D/marker must exist in subterranean world"):
		return

	assert_vec3_approx(found_node.global_position, JUNCTION_4B_COORD, 5.0, "Junction 4B Safehouse must be located at canonical (0, -12, +185)")

	var floor_hit: Dictionary = _raycast_3d(
		get_test_sandbox(),
		Vector3(0.0, -10.5, 185.0),
		Vector3(0.0, -13.5, 185.0),
		LAYER_WORLD_STATIC
	)
	if not assert_false(floor_hit.is_empty(), "Junction 4B Safehouse must have walkable floor collider at (0, -12, +185)"):
		return
	var floor_y: float = (floor_hit.get("position", Vector3.ZERO) as Vector3).y
	assert_in_range(floor_y, -12.6, -11.4, "Junction 4B floor elevation must be ~= -12.0m")

	var ceil_hit: Dictionary = _raycast_3d(
		get_test_sandbox(),
		Vector3(0.0, floor_y + 0.2, 185.0),
		Vector3(0.0, floor_y + 2.7, 185.0),
		LAYER_WORLD_STATIC
	)
	var clearance: float = 2.7 if ceil_hit.is_empty() else ((ceil_hit.get("position", Vector3.ZERO) as Vector3).y - floor_y)
	assert_ge(clearance, 2.5, "Junction 4B ceiling clearance must be >= 2.5m (spec vaulted height 3.4m)")


func _t1_f07_03_six_canonical_steam_tunnel_hatches() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [
		&"build_campus",
		&"build_steam_tunnels",
		&"generate_steam_tunnels",
		&"generate_campus",
		&"build",
	]
	var world_root: Node = _boot_world_or_builder("res://procgen/CampusLayoutGenerator.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or CampusLayoutGenerator.gd required to verify 6 Steam Tunnel hatches"):
		return

	await step_frames(2)

	var all_nodes: Array[Node] = []
	_collect_nodes_recursive(world_root, all_nodes)
	var hatch_nodes: Array[Node3D] = []
	for n: Node in all_nodes:
		if not (n is Node3D):
			continue
		var lname: String = n.name.to_lower()
		var is_hatch: bool = lname.contains("hatch")
		if not is_hatch:
			var info: Dictionary = {}
			var id_props: Array[StringName] = [&"hatch_id", &"door_id", &"interactable_id", &"id"]
			var id_val: Variant = _get_first_prop(n, id_props, info)
			if bool(info.get("found", false)) and str(id_val).to_upper().begins_with("HATCH_"):
				is_hatch = true
		if is_hatch:
			hatch_nodes.append(n as Node3D)

	var matched_count: int = 0
	for spec: Dictionary in CANONICAL_HATCH_SPECS:
		var hatch_id: String = str(spec["id"])
		var expected_pos: Vector3 = spec["pos"] as Vector3
		var best_node: Node3D = null
		var best_dist: float = 1e9
		for hn: Node3D in hatch_nodes:
			var d: float = hn.global_position.distance_to(expected_pos)
			var name_match: bool = hn.name.to_upper().contains(hatch_id)
			var info: Dictionary = {}
			var id_props: Array[StringName] = [&"hatch_id", &"door_id", &"id"]
			var id_val: Variant = _get_first_prop(hn, id_props, info)
			if bool(info.get("found", false)) and str(id_val).to_upper() == hatch_id:
				name_match = true
			if name_match and d < best_dist:
				best_dist = d
				best_node = hn
			elif best_node == null and d <= 4.0 and d < best_dist:
				best_dist = d
				best_node = hn
		if assert_not_null(best_node, "Steam Tunnel hatch '%s' must exist near %s" % [hatch_id, str(expected_pos)]):
			if assert_vec3_approx(best_node.global_position, expected_pos, 4.0, "Hatch '%s' must match canonical coordinates" % hatch_id):
				var has_physical: bool = (
					has_mesh_geometry(best_node)
					or has_collision_shape(best_node)
					or not find_nodes_by_class_or_name(best_node, "Area3D").is_empty()
				)
				assert_true(has_physical, "Hatch '%s' must have physical mesh, collider, or Area3D interactable" % hatch_id)
				matched_count += 1

	assert_eq(matched_count, 6, "All 6 canonical Steam Tunnel hatches (HATCH_BHEE..HATCH_ANVIL) must be present")


func _t1_f07_04_steam_tunnels_rf_blocking_panopticon() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload must exist"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)
	var meta: Dictionary = {}
	var world_root: Node = _boot_main_world_only(meta)
	var eye: Node = _get_panopticon_controller(world_root)
	if not assert_not_null(eye, "PanopticonEyeController must load or exist in MainWorld"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	var rf_candidates: Array[StringName] = [
		&"is_in_steam_tunnels",
		&"is_position_in_steam_tunnels",
		&"is_underground",
		&"is_subterranean",
		&"is_rf_blocked",
	]
	var probe_j4b: Vector3 = Vector3(0.0, -11.0, 185.0)
	var probe_under_plaza: Vector3 = Vector3(0.0, -11.0, 15.0)
	var probe_surface: Vector3 = Vector3(0.0, 1.0, 40.0)

	var rf_info: Dictionary = {}
	var rf_host: Node = director
	var res_j4b: Variant = _call_first_matching_method(director, rf_candidates, [probe_j4b], rf_info)
	if not bool(rf_info.get("called", false)):
		rf_host = eye
		res_j4b = _call_first_matching_method(eye, rf_candidates, [probe_j4b], rf_info)

	if assert_true(bool(rf_info.get("called", false)), "CampusDirector or PanopticonEyeController must expose subterranean RF-blocking check (e.g. is_in_steam_tunnels(pos))"):
		var rf_method: StringName = rf_info.get("method", &"") as StringName
		assert_true(bool(res_j4b), "Junction 4B (0, -11, +185) must be detected inside RF-blocking Steam Tunnels")
		var res_plaza: Variant = safe_call(rf_host, rf_method, [probe_under_plaza], false)
		assert_true(bool(res_plaza), "Subterranean tunnel under Bell Tower plaza (0, -11, +15) must be RF-blocked")
		var res_surf: Variant = safe_call(rf_host, rf_method, [probe_surface], true)
		assert_false(bool(res_surf), "Surface position (0, 1, +40) must NOT be treated as inside Steam Tunnels")

	var target: Node3D = Node3D.new()
	target.name = "SubterraneanTarget"
	target.position = probe_under_plaza
	get_test_sandbox().add_child(target)
	_bind_panopticon_target(eye, target)
	_aim_panopticon_at(eye, probe_under_plaza)

	_step_node_dt(eye, 2.6, 0.1)
	await step_physics(4)

	var lock_state: Dictionary = _read_panopticon_lock_state(eye)
	if assert_true(
		bool(lock_state.get("found_tracking", false)) or bool(lock_state.get("found_progress", false)),
		"PanopticonEyeController must expose tracking/lock_progress state"
	):
		assert_false(bool(lock_state.get("is_tracking", true)), "Panopticon must NOT track player inside -12m Steam Tunnels")
		assert_approx(float(lock_state.get("lock_progress", 1.0)), 0.0, 0.01, "Panopticon optical lock must remain 0.0 underground")

	_restore_global_state(snap)


func _t1_f07_05_steam_tunnels_2_5x_heat_decay() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload must exist"):
		_restore_global_state(snap)
		return

	if not assert_true(_write_heat_score(director, 120.0), "CampusDirector must support setting heat_score to 120.0 (1 star)"):
		_restore_global_state(snap)
		return

	var pos_methods: Array[StringName] = [&"set_player_position", &"update_player_position", &"set_player_world_position"]
	var los_methods: Array[StringName] = [&"set_player_in_los", &"set_panopticon_los"]
	var tun_methods: Array[StringName] = [&"set_in_steam_tunnels", &"set_player_in_steam_tunnels"]
	var info: Dictionary = {}

	var gs: Node = get_autoload(&"GameState")
	# Phase 1: Surface out-of-LOS decay over 3.0s
	if gs != null and _has_property(gs, &"is_in_steam_tunnels"):
		gs.set(&"is_in_steam_tunnels", false)
	_call_first_matching_method(director, pos_methods, [Vector3(200.0, 1.0, 200.0)], info)
	_call_first_matching_method(director, los_methods, [false], info)
	_call_first_matching_method(director, tun_methods, [false], info)
	_step_node_dt(director, 3.0, 0.1)

	var surf_read: Dictionary = _read_heat_score(director)
	if not assert_true(bool(surf_read.get("found", false)), "CampusDirector must expose readable heat_score"):
		_restore_global_state(snap)
		return
	var heat_after_surface: float = float(surf_read.get("value", 120.0))
	var delta_surface: float = 120.0 - heat_after_surface
	assert_gt(delta_surface, 0.5, "Surface out-of-LOS Heat at 1 star (120.0) must decay over 3.0s")

	# Phase 2: Underground Steam Tunnels (Y = -12m) out-of-LOS decay over identical 3.0s
	_write_heat_score(director, 120.0)
	if gs != null and _has_property(gs, &"is_in_steam_tunnels"):
		gs.set(&"is_in_steam_tunnels", true)
	_call_first_matching_method(director, pos_methods, [Vector3(0.0, -11.0, 185.0)], info)
	_call_first_matching_method(director, los_methods, [false], info)
	_call_first_matching_method(director, tun_methods, [true], info)
	_step_node_dt(director, 3.0, 0.1)

	var tunnel_read: Dictionary = _read_heat_score(director)
	var heat_after_tunnel: float = float(tunnel_read.get("value", 120.0))
	var delta_tunnel: float = 120.0 - heat_after_tunnel

	assert_lt(heat_after_tunnel, heat_after_surface, "Heat remaining after 3.0s in Steam Tunnels must be lower than on surface")
	if delta_surface > 0.0:
		assert_gt(delta_tunnel, delta_surface * 1.9, "Steam Tunnel Heat decay must be ~2.5x faster than surface decay (expected > 1.9x)")

	_restore_global_state(snap)


# =============================================================================
# F08 — Bell Tower Panopticon Gaze & Curse Protocol (6 Tests)
# =============================================================================

func _t1_f08_01_panopticon_cone_180m_and_sweep() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if director != null:
		_write_heat_score(director, 0.0)

	var eye: Node = _instantiate_script_node("res://world/PanopticonEyeController.gd", get_test_sandbox())
	if eye == null:
		var meta: Dictionary = {}
		var world_root: Node = _boot_main_world_only(meta)
		eye = _get_panopticon_controller(world_root)
	if not assert_not_null(eye, "res://world/PanopticonEyeController.gd must load and instantiate cleanly"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	# 1. Verify 180m cone range
	var info: Dictionary = {}
	var range_val: float = -1.0
	var r_methods: Array[StringName] = [&"get_cone_range", &"get_beam_range", &"get_sweep_range"]
	var rm: Variant = _call_first_matching_method(eye, r_methods, [], info)
	if bool(info.get("called", false)):
		range_val = float(rm)
	else:
		var r_props: Array[StringName] = [&"cone_range", &"beam_range", &"sweep_range", &"cone_length", &"max_range"]
		var rp: Variant = _get_first_prop(eye, r_props, info)
		if bool(info.get("found", false)):
			range_val = float(rp)
	if range_val <= 0.0:
		var spots: Array[Node] = find_nodes_by_class_or_name(eye, "SpotLight3D")
		for s: Node in spots:
			if s is SpotLight3D:
				range_val = (s as SpotLight3D).spot_range
				break
	assert_approx(range_val, 180.0, 15.0, "Panopticon LIDAR cone range must be ~= 180.0m")

	# 2. Verify volumetric_beam shader presence on beam mesh
	var has_volumetric_shader: bool = false
	var meshes: Array[Node] = find_nodes_by_class_or_name(eye, "MeshInstance3D")
	for m_node: Node in meshes:
		if not (m_node is MeshInstance3D):
			continue
		var mi: MeshInstance3D = m_node as MeshInstance3D
		var mats: Array[Material] = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi.mesh != null:
			for surf_idx: int in range(mi.mesh.get_surface_count()):
				var sm: Material = mi.get_active_material(surf_idx)
				if sm != null:
					mats.append(sm)
		for mat: Material in mats:
			if mat is ShaderMaterial:
				var sh: Shader = (mat as ShaderMaterial).shader
				if sh != null and sh.resource_path.to_lower().contains("volumetric_beam"):
					has_volumetric_shader = true
					break
		if has_volumetric_shader:
			break
	assert_true(has_volumetric_shader, "Panopticon cone mesh must bind volumetric_beam.gdshader")

	# 3. Verify base sweep speed (~18 deg/s) and continuous yaw advancement
	var rate_val: float = -1.0
	var rate_methods: Array[StringName] = [&"get_base_sweep_speed_deg", &"get_current_sweep_speed_deg", &"get_sweep_speed_deg"]
	var rtm: Variant = _call_first_matching_method(eye, rate_methods, [], info)
	if bool(info.get("called", false)):
		rate_val = float(rtm)
	else:
		var rate_props: Array[StringName] = [&"base_sweep_speed_deg", &"sweep_speed_deg", &"sweep_rate_deg"]
		var rtp: Variant = _get_first_prop(eye, rate_props, info)
		if bool(info.get("found", false)):
			rate_val = float(rtp)

	var yaw_start: float = _read_panopticon_yaw_deg(eye)
	_step_node_dt(eye, 1.0, 0.1)
	await step_frames(2)
	var yaw_end: float = _read_panopticon_yaw_deg(eye)
	var yaw_delta: float = absf(_angle_diff_deg(yaw_start, yaw_end))

	assert_gt(yaw_delta, 1.0, "Panopticon cone yaw must continuously sweep across frames")
	var measured_rate: float = rate_val if rate_val > 0.0 else yaw_delta
	assert_approx(measured_rate, 18.0, 3.5, "Panopticon base sweep speed at 0 stars must be ~= 18.0 deg/s")

	_restore_global_state(snap)


func _t1_f08_02_panopticon_optical_lock_2_2s_signal() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return
	if not assert_true(bus.has_signal(&"panopticon_lock_changed"), "EventBus must define panopticon_lock_changed signal"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 0.0)

	var eye: Node = _instantiate_script_node("res://world/PanopticonEyeController.gd", sandbox)
	if not assert_not_null(eye, "PanopticonEyeController.gd must instantiate for Optical Lock test"):
		_restore_global_state(snap)
		return

	await step_frames(2)
	await step_physics(2)

	var target: Node3D = Node3D.new()
	target.name = "ExposedPlayerProbe"
	target.position = Vector3(0.0, 1.0, 40.0)
	sandbox.add_child(target)
	_bind_panopticon_target(eye, target)

	var cap: Dictionary = capture_signal(bus, &"panopticon_lock_changed")
	var step_methods: Array[StringName] = [&"step_simulation", &"update_tracking", &"_physics_process", &"_process"]
	var step_info: Dictionary = {}

	# Simulate 2.6s of unobstructed loitering inside the Panopticon beam cone (2.2s fills lock + 0.4s adds +90/s Heat)
	for _i: int in range(26):
		var beam_dir: Vector3 = _get_panopticon_beam_horiz_dir(eye)
		target.global_position = Vector3(beam_dir.x * 40.0, 1.0, beam_dir.z * 40.0)
		_aim_panopticon_at(eye, target.global_position)
		_call_first_matching_method(eye, step_methods, [0.1], step_info)

	await step_frames(2)
	var emit_count: int = int(cap.get("count", 0))
	var captured_args: Array = (cap.get("args", []) as Array).duplicate()
	_disconnect_capture(cap)

	assert_ge(float(emit_count), 1.0, "EventBus.panopticon_lock_changed must emit during unobstructed beam exposure")

	var saw_tracking: bool = false
	var max_progress: float = 0.0
	for call_args: Variant in captured_args:
		if call_args is Array:
			var arr: Array = call_args as Array
			if arr.size() >= 2:
				if bool(arr[0]):
					saw_tracking = true
				var p: float = float(arr[1])
				if p > max_progress:
					max_progress = p

	var lock_state: Dictionary = _read_panopticon_lock_state(eye)
	if bool(lock_state.get("is_tracking", false)):
		saw_tracking = true
	var ctrl_prog: float = float(lock_state.get("lock_progress", 0.0))
	if ctrl_prog > max_progress:
		max_progress = ctrl_prog

	assert_true(saw_tracking, "Panopticon must report is_tracking_player == true while target is unobstructed in cone")
	assert_ge(max_progress, 0.99, "Optical Lock gauge must reach >= 0.99 after 2.2s+ unobstructed exposure")

	var heat_read: Dictionary = _read_heat_score(director)
	assert_gt(float(heat_read.get("value", 0.0)), 0.0, "Full Optical Lock must escalate CampusDirector heat_score (+90/s)")

	_restore_global_state(snap)


func _t1_f08_03_panopticon_sweep_doubles_at_3_stars() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	var eye: Node = _instantiate_script_node("res://world/PanopticonEyeController.gd", get_test_sandbox())
	if not assert_not_null(eye, "PanopticonEyeController.gd must instantiate"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	# Measure angular sweep speed at 0 stars (heat = 0)
	_write_heat_score(director, 0.0)
	if bus != null and bus.has_signal(&"heat_level_changed"):
		bus.emit_signal(&"heat_level_changed", 0, 0.0)
	await step_frames(2)

	var y0_start: float = _read_panopticon_yaw_deg(eye)
	_step_node_dt(eye, 1.0, 0.1)
	var y0_end: float = _read_panopticon_yaw_deg(eye)
	var w0: float = absf(_angle_diff_deg(y0_start, y0_end))

	# Measure angular sweep speed at 3 stars (heat = 450 >= 380)
	_write_heat_score(director, 450.0)
	if bus != null and bus.has_signal(&"heat_level_changed"):
		bus.emit_signal(&"heat_level_changed", 3, 450.0)
	await step_frames(2)

	var y3_start: float = _read_panopticon_yaw_deg(eye)
	_step_node_dt(eye, 1.0, 0.1)
	var y3_end: float = _read_panopticon_yaw_deg(eye)
	var w3: float = absf(_angle_diff_deg(y3_start, y3_end))

	assert_gt(w0, 5.0, "Panopticon must rotate at 0 stars (~18 deg/s)")
	assert_gt(w3, w0 * 1.8, "Panopticon sweep speed at 3 stars (450 Heat) must double (~18 -> 36 deg/s)")
	assert_approx(w3, 36.0, 6.0, "Panopticon sweep speed at 3 stars must be ~= 36.0 deg/s")

	_restore_global_state(snap)


func _t1_f08_04_curse_protocol_under_arches_5_star_knockback() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)
	var sandbox: Node3D = get_test_sandbox()
	var meta: Dictionary = {}
	var world_root: Node = _boot_main_world_only(meta)
	if world_root == null:
		_add_sandbox_floor(sandbox, 0.0)

	var eye: Node = _get_panopticon_controller(world_root)
	if not assert_not_null(eye, "PanopticonEyeController must exist for Curse Protocol test"):
		_restore_global_state(snap)
		return

	var player: Node3D = null
	if world_root != null:
		var players: Array[Node] = find_nodes_by_class_or_name(world_root, "Player")
		for p: Node in players:
			if p is CharacterBody3D:
				player = p as Node3D
				break
	if player == null:
		var spawned_p: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
		if spawned_p is Node3D:
			player = spawned_p as Node3D
	if not assert_not_null(player, "Player.tscn must instantiate to verify Bell Tower Curse Protocol knockback"):
		_restore_global_state(snap)
		return

	await step_frames(2)
	await step_physics(2)

	var start_pos: Vector3 = Vector3(0.0, 0.5, 0.0)
	player.global_position = start_pos
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	_bind_panopticon_target(eye, player)

	var cap: Dictionary = capture_signal(bus, &"heat_level_changed")
	await step_physics(6)
	_step_node_dt(eye, 0.3, 0.1)

	# If Curse Protocol is also invokable directly via controller/director check method, run check if not yet triggered
	var h_mid: Dictionary = _read_heat_score(director)
	if float(h_mid.get("value", 0.0)) < 999.0:
		var curse_info: Dictionary = {}
		var curse_methods: Array[StringName] = [&"check_curse_protocol", &"trigger_curse_protocol", &"evaluate_curse_zone"]
		var director_node_methods: Array[StringName] = [&"check_curse_protocol", &"evaluate_curse_zone"]
		_call_first_matching_method(eye, curse_methods, [player], curse_info)
		if not bool(curse_info.get("called", false)):
			_call_first_matching_method(eye, curse_methods, [start_pos], curse_info)
		if not bool(curse_info.get("called", false)):
			_call_first_matching_method(director, director_node_methods, [player], curse_info)
		if not bool(curse_info.get("called", false)):
			_call_first_matching_method(director, curse_methods, [start_pos], curse_info)
	await step_physics(6)

	var emit_count: int = int(cap.get("count", 0))
	_disconnect_capture(cap)

	var heat_read: Dictionary = _read_heat_score(director)
	var star_read: Dictionary = _read_heat_stars(director)
	assert_ge(float(emit_count), 1.0, "Curse Protocol under Bell Tower arches must emit EventBus.heat_level_changed")
	assert_eq(int(star_read.get("value", 0)), 5, "Curse Protocol must instantly trigger 5 stars (EXPULSION PURGE)")
	assert_approx(float(heat_read.get("value", 0.0)), 1000.0, 1.0, "Curse Protocol must instantly set heat_score to 1000.0")

	var vel_mag: float = 0.0
	if player is CharacterBody3D:
		vel_mag = (player as CharacterBody3D).velocity.length()
	var horiz_disp: float = Vector2(player.global_position.x - start_pos.x, player.global_position.z - start_pos.z).length()
	var knockback_metric: float = maxf(vel_mag, horiz_disp)
	assert_gt(knockback_metric, 0.25, "Curse Protocol 132 dB sonic pulse must apply non-zero outward knockback to Player")

	_restore_global_state(snap)


func _t1_f08_05_four_resonance_couplers_at_pm28() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [&"build_bell_tower", &"build", &"generate", &"build_plaza"]
	var world_root: Node = _boot_world_or_builder("res://procgen/BellTowerBuilder.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or BellTowerBuilder.gd required to verify 4 Ceramic Resonance Couplers"):
		return

	await step_frames(2)

	var all_nodes: Array[Node] = []
	_collect_nodes_recursive(world_root, all_nodes)
	var coupler_candidates: Array[Node3D] = []
	for n: Node in all_nodes:
		if not (n is Node3D):
			continue
		var ln: String = n.name.to_lower()
		if ln.contains("coupler") or ln.contains("resonance") or ln.contains("relay"):
			coupler_candidates.append(n as Node3D)

	var matched: int = 0
	for expected_pos: Vector3 in CANONICAL_COUPLER_COORDS:
		var best: Node3D = null
		var best_dist: float = 1e9
		for c: Node3D in coupler_candidates:
			var d: float = Vector2(c.global_position.x - expected_pos.x, c.global_position.z - expected_pos.z).length()
			if d < best_dist:
				best_dist = d
				best = c
		if assert_not_null(best, "Ceramic Resonance Coupler must exist near %s" % str(expected_pos)):
			if assert_le(best_dist, 3.0, "Resonance Coupler near %s must be within 3.0m (dist=%.2f)" % [str(expected_pos), best_dist]):
				assert_true(has_mesh_geometry(best), "Resonance Coupler at %s must have MeshInstance3D geometry" % str(expected_pos))
				assert_true(has_collision_shape(best), "Resonance Coupler at %s must have damageable CollisionShape3D" % str(expected_pos))
				matched += 1

	assert_eq(matched, 4, "All 4 Ceramic Resonance Couplers at (+-28, 0, +-28) must exist with meshes and colliders")


func _t1_f08_06_destroying_4_couplers_stuns_eye_45s() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if director != null:
		_write_heat_score(director, 0.0)

	var meta: Dictionary = {}
	var world_root: Node = _boot_main_world_only(meta)
	var eye: Node = _get_panopticon_controller(world_root)
	if not assert_not_null(eye, "PanopticonEyeController must exist to test 4-coupler stun"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	# Locate and destroy all 4 couplers in world (or notify controller via coupler destruction API)
	var destroyed_count: int = 0
	if world_root != null:
		var all_nodes: Array[Node] = []
		_collect_nodes_recursive(world_root, all_nodes)
		var matched_couplers: Array[Node3D] = []
		for expected_pos: Vector3 in CANONICAL_COUPLER_COORDS:
			for n: Node in all_nodes:
				if not (n is Node3D):
					continue
				var ln: String = n.name.to_lower()
				if not (ln.contains("coupler") or ln.contains("resonance") or ln.contains("relay")):
					continue
				var n3d: Node3D = n as Node3D
				var d: float = Vector2(n3d.global_position.x - expected_pos.x, n3d.global_position.z - expected_pos.z).length()
				if d <= 3.0 and not matched_couplers.has(n3d):
					matched_couplers.append(n3d)
					break
		var destroy_methods: Array[StringName] = [&"destroy", &"shatter", &"disable"]
		for coupler: Node3D in matched_couplers:
			var d_info: Dictionary = {}
			_call_first_matching_method(coupler, destroy_methods, [], d_info)
			if bool(d_info.get("called", false)) or _apply_kinetic_damage(coupler, 9999.0):
				destroyed_count += 1

	await step_frames(2)

	if destroyed_count < 4:
		var ctrl_info: Dictionary = {}
		var ctrl_methods: Array[StringName] = [
			&"on_coupler_destroyed",
			&"register_coupler_destroyed",
			&"destroy_coupler",
			&"notify_coupler_destroyed",
		]
		for idx: int in range(destroyed_count, 4):
			_call_first_matching_method(eye, ctrl_methods, [idx], ctrl_info)
			if not bool(ctrl_info.get("called", false)):
				_call_first_matching_method(eye, ctrl_methods, [], ctrl_info)
			if bool(ctrl_info.get("called", false)):
				destroyed_count += 1

	if not assert_eq(destroyed_count, 4, "Must be able to destroy/disable all 4 Resonance Couplers"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	# Verify stunned state and ~45s Free-Roam stun timer
	var stun_info: Dictionary = {}
	var is_stunned: bool = false
	var stun_m: Array[StringName] = [&"is_stunned", &"is_eye_stunned", &"get_is_stunned"]
	var sm_val: Variant = _call_first_matching_method(eye, stun_m, [], stun_info)
	if bool(stun_info.get("called", false)):
		is_stunned = bool(sm_val)
	else:
		var stun_p: Array[StringName] = [&"is_stunned", &"stunned"]
		var sp_val: Variant = _get_first_prop(eye, stun_p, stun_info)
		if bool(stun_info.get("found", false)):
			is_stunned = bool(sp_val)
	assert_true(is_stunned, "Destroying all 4 Resonance Couplers must stun the Panopticon Eye")

	var timer_val: float = -1.0
	var tm_methods: Array[StringName] = [&"get_stun_timer", &"get_stun_remaining", &"get_stun_time_remaining"]
	var tmv: Variant = _call_first_matching_method(eye, tm_methods, [], stun_info)
	if bool(stun_info.get("called", false)):
		timer_val = float(tmv)
	else:
		var tm_props: Array[StringName] = [&"stun_timer", &"stun_time_remaining", &"stun_remaining"]
		var tpv: Variant = _get_first_prop(eye, tm_props, stun_info)
		if bool(stun_info.get("found", false)):
			timer_val = float(tpv)
	assert_in_range(timer_val, 40.0, 46.0, "Panopticon Eye Free-Roam stun duration must be ~= 45.0s")

	# Verify optical lock cannot accumulate while stunned
	var target: Node3D = Node3D.new()
	target.name = "StunCheckProbe"
	target.position = Vector3(0.0, 1.0, 40.0)
	get_test_sandbox().add_child(target)
	_bind_panopticon_target(eye, target)
	_aim_panopticon_at(eye, target.global_position)
	_step_node_dt(eye, 1.5, 0.1)

	var lock_state: Dictionary = _read_panopticon_lock_state(eye)
	assert_false(bool(lock_state.get("is_tracking", true)), "Stunned Panopticon Eye must NOT track player")
	assert_approx(float(lock_state.get("lock_progress", 1.0)), 0.0, 0.01, "Stunned Panopticon Eye must accumulate 0.0 lock progress")

	_restore_global_state(snap)


# =============================================================================
# F09 — Engineering Fountain -196C LN2 Cryo-Basin (5 Tests)
# =============================================================================

func _locate_fountain_root(world_root: Node, from_main_world: bool) -> Node3D:
	if world_root == null or not is_instance_valid(world_root):
		return null
	if not from_main_world and world_root is Node3D:
		return world_root as Node3D
	var tokens: Array[String] = ["EngineeringFountain", "Fountain", "CryoBasin"]
	for tok: String in tokens:
		var matches: Array[Node] = find_nodes_by_class_or_name(world_root, tok)
		for m: Node in matches:
			if m is Node3D:
				return m as Node3D
	return null


func _t1_f09_01_fountain_38m_basin_and_55m_cryo_fog() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [&"build_fountain", &"build_engineering_fountain", &"build", &"generate"]
	var world_root: Node = _boot_world_or_builder("res://procgen/EngineeringFountainBuilder.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or EngineeringFountainBuilder.gd must exist"):
		return

	await step_frames(2)

	var from_world: bool = bool(meta.get("from_main_world", false))
	var fountain: Node3D = _locate_fountain_root(world_root, from_world)
	if not assert_not_null(fountain, "Engineering Fountain subtree must exist"):
		return

	if from_world:
		assert_vec3_approx(fountain.global_position, FOUNTAIN_COORD, 10.0, "Engineering Fountain must be placed at canonical (+35, 0, -175)")

	var aabb_info: Dictionary = _compute_subtree_world_aabb(fountain)
	if assert_true(bool(aabb_info.get("valid", false)), "Engineering Fountain must contain valid 3D mesh geometry"):
		var aabb: AABB = aabb_info.get("aabb", AABB()) as AABB
		var horiz_span: float = maxf(aabb.size.x, aabb.size.z)
		assert_ge(horiz_span, 32.0, "Engineering Fountain basin span must be >= 32.0m (canonical 38m diameter)")
		assert_ge(aabb.size.y, 10.0, "Engineering Fountain 4-arch sculpture height must be >= 10.0m (canonical 12m)")

	# Locate 55m Cryo-Fog volume, Area3D, or radius property
	var fog_radius: float = -1.0
	var search_roots: Array[Node] = [fountain]
	if world_root != fountain:
		search_roots.append(world_root)
	for root_n: Node in search_roots:
		var fog_vols: Array[Node] = find_nodes_by_class_or_name(root_n, "FogVolume")
		for fv_node: Node in fog_vols:
			if fv_node is FogVolume:
				var fv: FogVolume = fv_node as FogVolume
				var dist_ok: bool = (not from_world) or (Vector2(fv.global_position.x - FOUNTAIN_COORD.x, fv.global_position.z - FOUNTAIN_COORD.z).length() <= 15.0)
				if dist_ok:
					var cand_r: float = maxf(fv.size.x, fv.size.z) * 0.5
					if cand_r > fog_radius:
						fog_radius = cand_r
		var areas: Array[Node] = find_nodes_by_class_or_name(root_n, "Area3D")
		for a_node: Node in areas:
			if not (a_node is Area3D):
				continue
			var aname: String = a_node.name.to_lower()
			if not (aname.contains("cryo") or aname.contains("fog") or aname.contains("fountain")):
				continue
			var shapes: Array[Node] = find_nodes_by_class_or_name(a_node, "CollisionShape3D")
			for s_node: Node in shapes:
				if s_node is CollisionShape3D and (s_node as CollisionShape3D).shape != null:
					var sh: Shape3D = (s_node as CollisionShape3D).shape
					if sh is SphereShape3D:
						fog_radius = maxf(fog_radius, (sh as SphereShape3D).radius)
					elif sh is CylinderShape3D:
						fog_radius = maxf(fog_radius, (sh as CylinderShape3D).radius)
					elif sh is BoxShape3D:
						var bs: Vector3 = (sh as BoxShape3D).size
						fog_radius = maxf(fog_radius, maxf(bs.x, bs.z) * 0.5)

	if fog_radius <= 0.0:
		var r_info: Dictionary = {}
		var r_props: Array[StringName] = [&"cryo_fog_radius", &"fog_radius", &"CRYO_FOG_RADIUS"]
		var rv: Variant = _get_first_prop(fountain, r_props, r_info)
		if bool(r_info.get("found", false)):
			fog_radius = float(rv)
		else:
			var director: Node = get_autoload(&"CampusDirector")
			if director != null:
				rv = _get_first_prop(director, r_props, r_info)
				if bool(r_info.get("found", false)):
					fog_radius = float(rv)

	assert_approx(fog_radius, 55.0, 8.0, "Engineering Fountain Cryo-Fog stealth volume must cover ~= 55.0m radius")


func _t1_f09_02_cryo_fog_blinds_optical_lock() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)
	var meta: Dictionary = {}
	var world_root: Node = _boot_main_world_only(meta)
	var eye: Node = _get_panopticon_controller(world_root)
	if not assert_not_null(eye, "PanopticonEyeController must exist for Cryo-Fog optical blindness check"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	var inside_fog_pos: Vector3 = Vector3(35.0, 1.0, -160.0) # 15m from fountain center (< 55m), 164m from Bell Tower (< 180m)
	var outside_fog_pos: Vector3 = Vector3(0.0, 1.0, 40.0)

	var fog_methods: Array[StringName] = [
		&"is_in_cryo_fog",
		&"is_position_in_cryo_fog",
		&"is_in_stealth_fog",
		&"is_obscured_by_cryo_fog",
	]
	var f_info: Dictionary = {}
	var host: Node = director
	var in_fog: Variant = _call_first_matching_method(director, fog_methods, [inside_fog_pos], f_info)
	if not bool(f_info.get("called", false)):
		host = eye
		in_fog = _call_first_matching_method(eye, fog_methods, [inside_fog_pos], f_info)
	if not bool(f_info.get("called", false)) and world_root != null:
		host = world_root
		in_fog = _call_first_matching_method(world_root, fog_methods, [inside_fog_pos], f_info)

	if assert_true(bool(f_info.get("called", false)), "CampusDirector/PanopticonEyeController/MainWorld must expose Cryo-Fog check (e.g. is_in_cryo_fog(pos))"):
		var fm: StringName = f_info.get("method", &"") as StringName
		assert_true(bool(in_fog), "Position (+35, 1, -160) within 55m of Engineering Fountain must report inside Cryo-Fog")
		var out_fog: Variant = safe_call(host, fm, [outside_fog_pos], true)
		assert_false(bool(out_fog), "Position (0, 1, +40) outside Engineering Mall must NOT report inside Cryo-Fog")

	var target: Node3D = Node3D.new()
	target.name = "CryoFogStealthTarget"
	target.position = inside_fog_pos
	get_test_sandbox().add_child(target)
	_bind_panopticon_target(eye, target)
	_aim_panopticon_at(eye, inside_fog_pos)

	_step_node_dt(eye, 2.5, 0.1)
	await step_physics(4)

	var lock_state: Dictionary = _read_panopticon_lock_state(eye)
	assert_false(bool(lock_state.get("is_tracking", true)), "55m Cryo-Fog must blind Panopticon Eye optical tracking")
	assert_approx(float(lock_state.get("lock_progress", 1.0)), 0.0, 0.01, "Optical lock progress must stay 0.0 inside Cryo-Fog")

	_restore_global_state(snap)


func _t1_f09_03_three_cryo_regulator_pylons() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [&"build_fountain", &"build_engineering_fountain", &"build", &"generate"]
	var world_root: Node = _boot_world_or_builder("res://procgen/EngineeringFountainBuilder.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or EngineeringFountainBuilder.gd required for Cryo-Regulator Pylons check"):
		return

	await step_frames(2)

	var from_world: bool = bool(meta.get("from_main_world", false))
	var fountain: Node3D = _locate_fountain_root(world_root, from_world)
	if not assert_not_null(fountain, "Engineering Fountain subtree must exist"):
		return

	var center: Vector3 = FOUNTAIN_COORD if from_world else fountain.global_position
	var all_nodes: Array[Node] = []
	_collect_nodes_recursive(fountain, all_nodes)
	if world_root != fountain:
		_collect_nodes_recursive(world_root, all_nodes)

	var pylons: Array[Node3D] = []
	for n: Node in all_nodes:
		if not (n is Node3D):
			continue
		var ln: String = n.name.to_lower()
		if not (ln.contains("pylon") or ln.contains("regulator")):
			continue
		if ln.contains("coupler") or ln.contains("resonance"):
			continue
		var n3d: Node3D = n as Node3D
		var radial: float = Vector2(n3d.global_position.x - center.x, n3d.global_position.z - center.z).length()
		if radial >= 14.0 and radial <= 28.0 and not pylons.has(n3d):
			pylons.append(n3d)

	if not assert_ge(float(pylons.size()), 3.0, "Engineering Fountain must have >= 3 Cryo-Regulator Pylons around rim (r in [14m, 28m])"):
		return

	var valid_geom_count: int = 0
	for p: Node3D in pylons:
		if has_mesh_geometry(p) and has_collision_shape(p):
			valid_geom_count += 1
	assert_ge(float(valid_geom_count), 3.0, "All 3 Cryo-Regulator Pylons must have both MeshInstance3D geometry and CollisionShape3D")

	# Confirm pylons are spaced around N / SW / SE rim rather than stacked
	var distinct_rim_pylons: Array[Vector3] = []
	for p: Node3D in pylons:
		var too_close: bool = false
		for existing: Vector3 in distinct_rim_pylons:
			if existing.distance_to(p.global_position) < 10.0:
				too_close = true
				break
		if not too_close:
			distinct_rim_pylons.append(p.global_position)
	assert_ge(float(distinct_rim_pylons.size()), 3.0, "3 Cryo-Regulator Pylons must be distributed around the fountain rim (>= 10m apart)")


func _locate_ln2_valve(world_root: Node) -> Node3D:
	if world_root == null or not is_instance_valid(world_root):
		return null
	var tokens: Array[String] = ["LN2Valve", "GeyserValve", "CryoValve", "IntakeValve", "Valve"]
	for tok: String in tokens:
		var matches: Array[Node] = find_nodes_by_class_or_name(world_root, tok)
		for m: Node in matches:
			if m is Node3D:
				return m as Node3D
	return null


func _t1_f09_04_ln2_valve_applies_brittle_frozen_3x() -> void:
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [&"build_fountain", &"build_engineering_fountain", &"build", &"generate"]
	var world_root: Node = _boot_world_or_builder("res://procgen/EngineeringFountainBuilder.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or EngineeringFountainBuilder.gd required for LN2 Geyser Valve test"):
		return

	await step_frames(2)

	var valve: Node3D = _locate_ln2_valve(world_root)
	if not assert_not_null(valve, "Engineering Fountain must expose at least one interactive LN2 Geyser Valve"):
		return

	var sandbox: Node3D = get_test_sandbox()
	var enemy_node: Node = instantiate_scene("res://entities/enemies/HeavyQuadMech.tscn", sandbox)
	var base_dmg: float = 50.0
	if enemy_node == null:
		enemy_node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
		base_dmg = 20.0
	if not assert_not_null(enemy_node, "HeavyQuadMech.tscn or StarshipEnforcer.tscn must instantiate for BRITTLE_FROZEN shatter check"):
		return

	await step_frames(2)
	if enemy_node is Node3D:
		(enemy_node as Node3D).global_position = valve.global_position + Vector3(1.5, 0.2, 0.0)
	await step_physics(3)

	# Strip shield to 0 if present so 3.0x shatter damage registers cleanly on HP
	var sh_props: Array[StringName] = [&"shield", &"current_shield", &"shields"]
	_set_first_prop(enemy_node, sh_props, 0.0)

	var vitals_before: Dictionary = _read_enemy_vitals(enemy_node)
	if not assert_true(bool(vitals_before.get("found_hp", false)), "Enemy must expose readable HP"):
		return
	var pool_before: float = float(vitals_before.get("hp", 0.0)) + float(vitals_before.get("shield", 0.0))

	var valve_methods: Array[StringName] = [&"interact", &"activate", &"trigger_geyser", &"trigger_valve", &"use"]
	var v_info: Dictionary = {}
	_call_first_matching_method(valve, valve_methods, [], v_info)
	if not bool(v_info.get("called", false)):
		_call_first_matching_method(valve, valve_methods, [enemy_node], v_info)
	if not assert_true(bool(v_info.get("called", false)), "LN2 Geyser Valve must expose an interaction method (interact/activate/trigger_geyser)"):
		return

	await step_physics(6)
	assert_true(_is_enemy_brittle_frozen(enemy_node), "Triggering LN2 Geyser Valve must apply BRITTLE_FROZEN status to nearby enemy")

	if not assert_true(_apply_kinetic_damage(enemy_node, base_dmg), "Enemy must expose take_damage/apply_damage for kinetic shatter test"):
		return
	await step_frames(2)

	var vitals_after: Dictionary = _read_enemy_vitals(enemy_node)
	var pool_after: float = float(vitals_after.get("hp", 0.0)) + float(vitals_after.get("shield", 0.0))
	var actual_loss: float = pool_before - pool_after
	var expected_shatter: float = base_dmg * 3.0
	assert_approx(actual_loss, expected_shatter, expected_shatter * 0.12, "BRITTLE_FROZEN must grant 3.0x kinetic/railgun shatter multiplier (%.1f -> %.1f)" % [base_dmg, expected_shatter])


func _read_cryo_ammo(player: Node, weapon_rig: Node, gs: Node) -> Dictionary:
	var targets: Array[Node] = []
	if weapon_rig != null:
		targets.append(weapon_rig)
	if player != null:
		targets.append(player)
	if gs != null:
		targets.append(gs)

	for t: Node in targets:
		var info: Dictionary = {}
		var m_id: Array[StringName] = [&"get_reserve_ammo", &"get_weapon_reserve", &"get_ammo_reserve"]
		var r1: Variant = _call_first_matching_method(t, m_id, [&"cryo_scatter_12"], info)
		if bool(info.get("called", false)):
			return {"found": true, "host": t, "kind": "method_id", "value": int(r1)}
		var m_wa: Array[StringName] = [&"get_weapon_ammo"]
		var r_wa: Variant = _call_first_matching_method(t, m_wa, [&"cryo_scatter_12"], info)
		if bool(info.get("called", false)) and r_wa is Dictionary:
			var wa_dict: Dictionary = r_wa as Dictionary
			if wa_dict.has("reserve"):
				return {
					"found": true,
					"host": t,
					"kind": "weapon_ammo_method",
					"mag": int(wa_dict.get("mag", 0)),
					"value": int(wa_dict.get("reserve", 0)),
				}
		var m_cryo: Array[StringName] = [&"get_cryo_cells", &"get_cryo_ammo"]
		var r2: Variant = _call_first_matching_method(t, m_cryo, [], info)
		if bool(info.get("called", false)):
			return {"found": true, "host": t, "kind": "method_cryo", "value": int(r2)}
		var p_cryo: Array[StringName] = [&"cryo_cells", &"cryo_ammo", &"cryo_reserve"]
		var r3: Variant = _get_first_prop(t, p_cryo, info)
		if bool(info.get("found", false)):
			return {"found": true, "host": t, "kind": "prop", "prop": info.get("name", &""), "value": int(r3)}
		var p_dict: Array[StringName] = [&"ammo_reserve", &"weapon_reserves", &"weapon_ammo_reserve", &"weapon_ammo"]
		var rd: Variant = _get_first_prop(t, p_dict, info)
		if bool(info.get("found", false)) and rd is Dictionary:
			var d: Dictionary = rd as Dictionary
			var prop_hit: StringName = info.get("name", &"") as StringName
			if d.has(&"cryo_scatter_12"):
				var entry_sn: Variant = d[&"cryo_scatter_12"]
				if entry_sn is Dictionary:
					var ed_sn: Dictionary = entry_sn as Dictionary
					return {
						"found": true,
						"host": t,
						"kind": "weapon_ammo_dict_sn",
						"prop": prop_hit,
						"mag": int(ed_sn.get("mag", 0)),
						"value": int(ed_sn.get("reserve", 0)),
					}
				return {"found": true, "host": t, "kind": "dict_sn", "prop": prop_hit, "value": int(entry_sn)}
			if d.has("cryo_scatter_12"):
				var entry_str: Variant = d["cryo_scatter_12"]
				if entry_str is Dictionary:
					var ed_str: Dictionary = entry_str as Dictionary
					return {
						"found": true,
						"host": t,
						"kind": "weapon_ammo_dict_str",
						"prop": prop_hit,
						"mag": int(ed_str.get("mag", 0)),
						"value": int(ed_str.get("reserve", 0)),
					}
				return {"found": true, "host": t, "kind": "dict_str", "prop": prop_hit, "value": int(entry_str)}
	return {"found": false, "value": 0}


func _write_cryo_ammo(read_info: Dictionary, new_val: int) -> bool:
	if not bool(read_info.get("found", false)):
		return false
	var host: Node = read_info.get("host", null) as Node
	if host == null or not is_instance_valid(host):
		return false
	var kind: String = str(read_info.get("kind", ""))
	var info: Dictionary = {}
	if kind == "method_id":
		var setters: Array[StringName] = [&"set_reserve_ammo", &"set_weapon_reserve", &"set_ammo_reserve"]
		_call_first_matching_method(host, setters, [&"cryo_scatter_12", new_val], info)
		return bool(info.get("called", false))
	if kind == "weapon_ammo_method":
		var mag_val: int = int(read_info.get("mag", 0))
		var setters_wa: Array[StringName] = [&"set_weapon_ammo"]
		_call_first_matching_method(host, setters_wa, [&"cryo_scatter_12", mag_val, new_val], info)
		return bool(info.get("called", false))
	if kind == "method_cryo":
		var setters2: Array[StringName] = [&"set_cryo_cells", &"set_cryo_ammo"]
		_call_first_matching_method(host, setters2, [new_val], info)
		return bool(info.get("called", false))
	if kind == "prop":
		var prop_n: StringName = read_info.get("prop", &"") as StringName
		host.set(prop_n, new_val)
		return true
	if kind == "dict_sn" or kind == "dict_str":
		var dict_prop: StringName = read_info.get("prop", &"") as StringName
		var raw: Variant = host.get(dict_prop)
		if raw is Dictionary:
			var d: Dictionary = raw as Dictionary
			if kind == "dict_sn":
				d[&"cryo_scatter_12"] = new_val
			else:
				d["cryo_scatter_12"] = new_val
			return true
	if kind == "weapon_ammo_dict_sn" or kind == "weapon_ammo_dict_str":
		var dict_prop2: StringName = read_info.get("prop", &"") as StringName
		var raw2: Variant = host.get(dict_prop2)
		if raw2 is Dictionary:
			var d2: Dictionary = raw2 as Dictionary
			var entry_raw: Variant = null
			if kind == "weapon_ammo_dict_sn":
				entry_raw = d2.get(&"cryo_scatter_12", null)
			else:
				entry_raw = d2.get("cryo_scatter_12", null)
			if entry_raw is Dictionary:
				(entry_raw as Dictionary)["reserve"] = new_val
				return true
	return false


func _t1_f09_05_fountain_valve_refills_cryo_cells() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	var meta: Dictionary = {}
	var build_methods: Array[StringName] = [&"build_fountain", &"build_engineering_fountain", &"build", &"generate"]
	var world_root: Node = _boot_world_or_builder("res://procgen/EngineeringFountainBuilder.gd", build_methods, meta)
	if not assert_not_null(world_root, "MainWorld.tscn or EngineeringFountainBuilder.gd required for Cryo-Cell refill test"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	var valve: Node3D = _locate_ln2_valve(world_root)
	if not assert_not_null(valve, "Engineering Fountain intake/LN2 valve must exist"):
		_restore_global_state(snap)
		return

	var player: Node = null
	var players: Array[Node] = find_nodes_by_class_or_name(world_root, "Player")
	for p: Node in players:
		if p is CharacterBody3D:
			player = p
			break
	if player == null:
		player = instantiate_scene("res://entities/player/Player.tscn", get_test_sandbox())
	if not assert_not_null(player, "Player.tscn must instantiate to verify Cryo-Cell refill"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	var weapon_rig: Node = null
	var rigs: Array[Node] = find_nodes_by_class_or_name(player, "WeaponRig")
	if not rigs.is_empty():
		weapon_rig = rigs[0]

	var ammo_orig: Dictionary = _read_cryo_ammo(player, weapon_rig, gs)
	if not assert_true(bool(ammo_orig.get("found", false)), "Player/WeaponRig/GameState must expose readable cryo_scatter_12 reserve or Cryo-Cells"):
		_restore_global_state(snap)
		return

	var orig_val: int = int(ammo_orig.get("value", 0))
	var depleted_val: int = 1
	if not assert_true(_write_cryo_ammo(ammo_orig, depleted_val), "Must be able to deplete Cryo-Cells before testing valve refill"):
		_restore_global_state(snap)
		return

	if player is Node3D:
		(player as Node3D).global_position = valve.global_position + Vector3(0.8, 0.0, 0.0)
	await step_physics(2)

	var valve_methods: Array[StringName] = [&"interact", &"refill_cryo_cells", &"activate", &"use"]
	var v_info: Dictionary = {}
	_call_first_matching_method(valve, valve_methods, [player], v_info)
	if not bool(v_info.get("called", false)):
		_call_first_matching_method(valve, valve_methods, [], v_info)
	if not assert_true(bool(v_info.get("called", false)), "Fountain intake valve must expose interact/refill_cryo_cells/activate"):
		_write_cryo_ammo(ammo_orig, orig_val)
		_restore_global_state(snap)
		return

	await step_frames(2)
	var ammo_after: Dictionary = _read_cryo_ammo(player, weapon_rig, gs)
	var after_val: int = int(ammo_after.get("value", 0))
	assert_gt(float(after_val), float(depleted_val), "Activating Engineering Fountain intake valve must refill Cryo-Cells / cryo_scatter_12 reserve")
	if orig_val > depleted_val:
		assert_ge(float(after_val), float(orig_val), "Fountain intake valve should restore Cryo-Cells to at least initial full capacity")

	_write_cryo_ammo(ammo_orig, orig_val)
	_restore_global_state(snap)


# =============================================================================
# F10 — Dynamic Weather, Time Cycle, Traffic & Crowds (5 Tests)
# =============================================================================

func _bind_weather_environment(weather_ctrl: Node, world_env: WorldEnvironment) -> void:
	if weather_ctrl == null or world_env == null:
		return
	var info: Dictionary = {}
	var bind_m: Array[StringName] = [&"set_world_environment", &"bind_environment", &"set_environment"]
	_call_first_matching_method(weather_ctrl, bind_m, [world_env], info)
	if not bool(info.get("called", false)):
		_call_first_matching_method(weather_ctrl, bind_m, [world_env.environment], info)
	var env_props: Array[StringName] = [&"world_environment", &"environment_node"]
	_set_first_prop(weather_ctrl, env_props, world_env)


func _set_weather_state(weather_ctrl: Node, state_ids: Array[StringName]) -> bool:
	if weather_ctrl == null or not is_instance_valid(weather_ctrl):
		return false
	var setters: Array[StringName] = [
		&"set_weather",
		&"set_weather_state",
		&"set_weather_preset",
		&"apply_weather",
		&"transition_weather",
	]
	var info: Dictionary = {}
	var any_called: bool = false
	for sid: StringName in state_ids:
		var r1: Variant = _call_first_matching_method(weather_ctrl, setters, [sid], info)
		if bool(info.get("called", false)):
			any_called = true
			if typeof(r1) != TYPE_BOOL or bool(r1):
				return true
		var r2: Variant = _call_first_matching_method(weather_ctrl, setters, [String(sid)], info)
		if bool(info.get("called", false)):
			any_called = true
			if typeof(r2) != TYPE_BOOL or bool(r2):
				return true
	return any_called


func _t1_f10_01_weather_controller_rain_wetness_signal() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(bus, "EventBus autoload required"):
		_restore_global_state(snap)
		return
	if not assert_true(bus.has_signal(&"weather_state_changed"), "EventBus must define weather_state_changed signal"):
		_restore_global_state(snap)
		return

	var sandbox: Node3D = get_test_sandbox()
	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.02
	world_env.environment = env
	sandbox.add_child(world_env)

	var weather_ctrl: Node = _instantiate_script_node("res://world/WeatherTimeController.gd", sandbox)
	if not assert_not_null(weather_ctrl, "res://world/WeatherTimeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return

	_bind_weather_environment(weather_ctrl, world_env)
	await step_frames(2)

	# Set initial low wetness so transition to storm clearly updates shader global and runtime state
	_set_rain_wetness_global(0.1)
	var gs: Node = get_autoload(&"GameState")
	if gs != null and _has_property(gs, &"rain_wetness"):
		gs.set(&"rain_wetness", 0.1)

	var cap: Dictionary = capture_signal(bus, &"weather_state_changed")
	var storm_ids: Array[StringName] = [&"wabash_storm", &"light_rain", &"storm", &"heavy_rain", &"rain_storm", &"rain"]
	var switched: bool = _set_weather_state(weather_ctrl, storm_ids)
	if not switched:
		var info: Dictionary = {}
		var rain_m: Array[StringName] = [&"set_rain_intensity", &"set_wetness"]
		_call_first_matching_method(weather_ctrl, rain_m, [0.9], info)
		switched = bool(info.get("called", false))

	if not assert_true(switched, "WeatherTimeController must expose a weather switching API (set_weather/set_weather_state)"):
		_disconnect_capture(cap)
		_restore_global_state(snap)
		return

	_step_node_dt(weather_ctrl, 2.0, 0.2)
	await step_frames(3)

	var emit_count: int = int(cap.get("count", 0))
	var captured_args: Array = (cap.get("args", []) as Array).duplicate()
	_disconnect_capture(cap)

	assert_ge(float(emit_count), 1.0, "WeatherTimeController must emit EventBus.weather_state_changed when switching weather")

	var rain_after: Dictionary = _get_rain_wetness_global()
	if assert_true(bool(rain_after.get("registered", false)), "global_rain_wetness shader global must be registered"):
		if not bool(rain_after.get("headless_null", false)):
			var wetness: float = float(rain_after.get("value", 0.0))
			assert_gt(wetness, 0.5, "Storm/rain weather must elevate global_rain_wetness > 0.5")
			assert_in_range(wetness, 0.0, 1.0, "global_rain_wetness must remain normalized in [0.0, 1.0]")
		else:
			# Under --headless (Dummy renderer), RenderingServer.global_shader_parameter_get returns null;
			# verify registration above AND strictly validate elevated wetness from live runtime sources.
			var observed_found: bool = false
			var max_observed: float = -1.0
			for call_args: Variant in captured_args:
				if call_args is Array:
					var arr: Array = call_args as Array
					if arr.size() >= 2 and (typeof(arr[1]) == TYPE_FLOAT or typeof(arr[1]) == TYPE_INT):
						var sig_w: float = float(arr[1])
						assert_in_range(sig_w, 0.0, 1.0, "weather_state_changed rain_wetness arg 1 must be normalized in [0.0, 1.0]")
						if not observed_found or sig_w > max_observed:
							max_observed = sig_w
							observed_found = true
			if gs != null and _has_property(gs, &"rain_wetness"):
				var gs_raw: Variant = gs.get(&"rain_wetness")
				if typeof(gs_raw) == TYPE_FLOAT or typeof(gs_raw) == TYPE_INT:
					var gs_w: float = float(gs_raw)
					assert_in_range(gs_w, 0.0, 1.0, "GameState.rain_wetness must remain normalized in [0.0, 1.0]")
					if not observed_found or gs_w > max_observed:
						max_observed = gs_w
						observed_found = true
			var wc_info: Dictionary = {}
			var wc_getters: Array[StringName] = [&"get_rain_wetness", &"get_wetness", &"get_current_wetness", &"get_rain_intensity"]
			var wc_m: Variant = _call_first_matching_method(weather_ctrl, wc_getters, [], wc_info)
			if bool(wc_info.get("called", false)) and (typeof(wc_m) == TYPE_FLOAT or typeof(wc_m) == TYPE_INT):
				var wc_w: float = float(wc_m)
				assert_in_range(wc_w, 0.0, 1.0, "WeatherTimeController rain_wetness must remain normalized in [0.0, 1.0]")
				if not observed_found or wc_w > max_observed:
					max_observed = wc_w
					observed_found = true
			else:
				var wc_props: Array[StringName] = [&"rain_wetness", &"current_wetness", &"wetness", &"current_rain_wetness", &"rain_intensity"]
				var wc_p: Variant = _get_first_prop(weather_ctrl, wc_props, wc_info)
				if bool(wc_info.get("found", false)) and (typeof(wc_p) == TYPE_FLOAT or typeof(wc_p) == TYPE_INT):
					var wc_pw: float = float(wc_p)
					assert_in_range(wc_pw, 0.0, 1.0, "WeatherTimeController rain_wetness property must remain normalized in [0.0, 1.0]")
					if not observed_found or wc_pw > max_observed:
						max_observed = wc_pw
						observed_found = true
			if assert_true(observed_found, "Headless RenderingServer returned null; rain_wetness must be observable via weather_state_changed arg 1, GameState.rain_wetness, or WeatherTimeController"):
				assert_gt(max_observed, 0.5, "Storm/rain weather must elevate rain_wetness > 0.5")

	_restore_global_state(snap)


func _t1_f10_02_weather_fog_density_canonical_range() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var sandbox: Node3D = get_test_sandbox()
	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.02
	env.fog_enabled = true
	env.fog_density = 0.01
	world_env.environment = env
	sandbox.add_child(world_env)

	var weather_ctrl: Node = _instantiate_script_node("res://world/WeatherTimeController.gd", sandbox)
	if not assert_not_null(weather_ctrl, "res://world/WeatherTimeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return

	_bind_weather_environment(weather_ctrl, world_env)
	await step_frames(2)

	var clear_ids: Array[StringName] = [&"clear_night", &"clear", &"dusk", &"drizzle"]
	var storm_ids: Array[StringName] = [&"wabash_storm", &"light_rain", &"storm", &"heavy_rain", &"rain_storm", &"rain"]
	if not assert_true(_set_weather_state(weather_ctrl, clear_ids), "WeatherTimeController must accept clear/night weather state"):
		_restore_global_state(snap)
		return

	_step_node_dt(weather_ctrl, 2.0, 0.2)
	await step_frames(3)
	var clear_density: float = env.volumetric_fog_density if env.volumetric_fog_enabled else env.fog_density
	assert_false(is_nan(clear_density) or is_inf(clear_density), "Clear-night fog density must be finite")
	if env.volumetric_fog_enabled:
		assert_in_range(clear_density, 0.014, 0.040, "Volumetric fog density in clear night must stay within canonical [0.016, 0.038] band")
	else:
		assert_in_range(clear_density, 0.004, 0.050, "Fallback fog density in clear night must stay within [0.004, 0.050]")

	if not assert_true(_set_weather_state(weather_ctrl, storm_ids), "WeatherTimeController must accept storm/rain weather state"):
		_restore_global_state(snap)
		return

	_step_node_dt(weather_ctrl, 2.0, 0.2)
	await step_frames(3)
	var storm_density: float = env.volumetric_fog_density if env.volumetric_fog_enabled else env.fog_density
	assert_false(is_nan(storm_density) or is_inf(storm_density), "Storm fog density must be finite")
	if env.volumetric_fog_enabled:
		assert_in_range(storm_density, 0.016, 0.038, "Volumetric fog density during storm must be in canonical [0.016, 0.038]")
	else:
		assert_in_range(storm_density, 0.004, 0.050, "Fallback fog density during storm must be in [0.004, 0.050]")
	assert_ge(storm_density, clear_density - 0.002, "Storm fog density should be >= clear-night fog density")

	_restore_global_state(snap)


func _collect_traffic_nodes(traffic_mgr: Node) -> Array[Node3D]:
	var results: Array[Node3D] = []
	if traffic_mgr == null or not is_instance_valid(traffic_mgr):
		return results
	var info: Dictionary = {}
	var getters: Array[StringName] = [&"get_active_vehicles", &"get_vehicles", &"get_traffic_vehicles"]
	var raw: Variant = _call_first_matching_method(traffic_mgr, getters, [], info)
	if bool(info.get("called", false)) and raw is Array:
		for item: Variant in (raw as Array):
			if item is Node3D:
				results.append(item as Node3D)
			elif item is Dictionary:
				var node_v: Variant = (item as Dictionary).get("node", null)
				if node_v is Node3D:
					results.append(node_v as Node3D)
	if not results.is_empty():
		return results
	var follows: Array[Node] = find_nodes_by_class_or_name(traffic_mgr, "PathFollow3D")
	for f: Node in follows:
		if f is Node3D:
			results.append(f as Node3D)
	if not results.is_empty():
		return results
	for child: Node in traffic_mgr.get_children():
		if child is Node3D and not (child is Path3D):
			results.append(child as Node3D)
	return results


func _t1_f10_03_traffic_manager_spawns_moves_vehicles() -> void:
	var traffic_mgr: Node = _instantiate_script_node("res://world/TrafficManager.gd", get_test_sandbox())
	if traffic_mgr != null:
		await step_frames(2)
	var vehicles: Array[Node3D] = _collect_traffic_nodes(traffic_mgr)
	if vehicles.is_empty() and traffic_mgr != null:
		var info: Dictionary = {}
		var spawn_m: Array[StringName] = [&"spawn_traffic", &"initialize", &"setup", &"build_traffic"]
		_call_first_matching_method(traffic_mgr, spawn_m, [], info)
		await step_frames(2)
		vehicles = _collect_traffic_nodes(traffic_mgr)
	if vehicles.is_empty():
		var meta: Dictionary = {}
		var world_root: Node = _boot_main_world_only(meta)
		if world_root != null:
			await step_frames(2)
			var mgrs: Array[Node] = find_nodes_by_class_or_name(world_root, "TrafficManager")
			if not mgrs.is_empty():
				traffic_mgr = mgrs[0]
				vehicles = _collect_traffic_nodes(traffic_mgr)

	if not assert_not_null(traffic_mgr, "res://world/TrafficManager.gd must load or mount in MainWorld"):
		return
	if not assert_ge(float(vehicles.size()), 1.0, "TrafficManager must spawn >= 1 spline-following campus vehicle"):
		return

	var initial_positions: Array[Vector3] = []
	for v: Node3D in vehicles:
		initial_positions.append(v.global_position)

	await step_physics(20)
	await step_frames(5)

	var max_disp: float = 0.0
	var all_finite: bool = true
	for idx: int in range(vehicles.size()):
		var v_now: Node3D = vehicles[idx]
		if not is_instance_valid(v_now):
			continue
		if not v_now.global_position.is_finite():
			all_finite = false
		else:
			var disp: float = v_now.global_position.distance_to(initial_positions[idx])
			if disp > max_disp:
				max_disp = disp

	assert_true(all_finite, "All TrafficManager vehicle positions must remain finite (zero NaN/Inf)")
	assert_gt(max_disp, 0.05, "TrafficManager spline vehicles must move continuously over physics ticks")


func _locate_crowd_manager_and_multimesh() -> Dictionary:
	var crowd_mgr: Node = _instantiate_script_node("res://world/PedestrianCrowdManager.gd", get_test_sandbox())
	if crowd_mgr != null:
		await step_frames(2)
		var mms: Array[Node] = find_nodes_by_class_or_name(crowd_mgr, "MultiMeshInstance3D")
		if mms.is_empty():
			var info: Dictionary = {}
			var init_m: Array[StringName] = [&"spawn_crowds", &"initialize", &"build_crowd", &"setup"]
			_call_first_matching_method(crowd_mgr, init_m, [], info)
			await step_frames(2)
			mms = find_nodes_by_class_or_name(crowd_mgr, "MultiMeshInstance3D")
		if not mms.is_empty():
			return {"manager": crowd_mgr, "multimesh_node": mms[0] as MultiMeshInstance3D}

	var meta: Dictionary = {}
	var world_root: Node = _boot_main_world_only(meta)
	if world_root != null:
		await step_frames(2)
		var mgrs: Array[Node] = find_nodes_by_class_or_name(world_root, "PedestrianCrowdManager")
		if not mgrs.is_empty():
			crowd_mgr = mgrs[0]
			var wmms: Array[Node] = find_nodes_by_class_or_name(crowd_mgr, "MultiMeshInstance3D")
			if not wmms.is_empty():
				return {"manager": crowd_mgr, "multimesh_node": wmms[0] as MultiMeshInstance3D}
	return {"manager": crowd_mgr, "multimesh_node": null}


func _read_multimesh_instance_transform(mm: MultiMesh, idx: int) -> Transform3D:
	var xf: Transform3D = mm.get_instance_transform(idx)
	if xf != Transform3D.IDENTITY:
		return xf
	var is_headless_dummy: bool = (
		DisplayServer.get_name() == "headless"
		or RenderingServer.get_video_adapter_name().is_empty()
	)
	if not is_headless_dummy:
		return xf
	var buf: PackedFloat32Array = mm.buffer
	var stride: int = (
		(12 if mm.transform_format == MultiMesh.TRANSFORM_3D else 8)
		+ (4 if mm.use_colors else 0)
		+ (4 if mm.use_custom_data else 0)
	)
	var o: int = idx * stride
	if stride >= 12 and o >= 0 and o + 11 < buf.size():
		var b: Basis = Basis(
			Vector3(buf[o + 0], buf[o + 4], buf[o + 8]),
			Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
			Vector3(buf[o + 2], buf[o + 6], buf[o + 10])
		)
		var orig: Vector3 = Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
		return Transform3D(b, orig)
	return xf


func _t1_f10_04_pedestrian_crowd_multimesh_gpu() -> void:
	var found: Dictionary = await _locate_crowd_manager_and_multimesh()
	var crowd_mgr: Node = found.get("manager", null) as Node
	var mmi: MultiMeshInstance3D = found.get("multimesh_node", null) as MultiMeshInstance3D
	if not assert_not_null(crowd_mgr, "res://world/PedestrianCrowdManager.gd must load or mount in MainWorld"):
		return
	if not assert_not_null(mmi, "PedestrianCrowdManager must contain a GPU-instanced MultiMeshInstance3D"):
		return
	if not assert_not_null(mmi.multimesh, "MultiMeshInstance3D.multimesh must be assigned"):
		return
	if not assert_not_null(mmi.multimesh.mesh, "Crowd MultiMesh.mesh must be non-null"):
		return

	var mm: MultiMesh = mmi.multimesh
	assert_gt(float(mm.mesh.get_surface_count()), 0.0, "Crowd MultiMesh mesh must have >= 1 surface")
	assert_gt(float(mm.instance_count), 0.0, "Crowd MultiMesh must populate > 0 pedestrian instances")

	var sample_count: int = mini(mm.instance_count, 32)
	var all_finite: bool = true
	var non_zero_origin_count: int = 0
	for i: int in range(sample_count):
		var xf: Transform3D = _read_multimesh_instance_transform(mm, i)
		if not _is_transform_finite(xf):
			all_finite = false
		elif xf.origin.length() > 0.001:
			non_zero_origin_count += 1

	assert_true(all_finite, "All sampled PedestrianCrowdManager MultiMesh instance transforms must be finite")
	assert_gt(float(non_zero_origin_count), 0.0, "Crowd instances must be placed across campus (not collapsed at Vector3.ZERO)")


func _t1_f10_05_crowd_reacts_to_combat_heat() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	var found: Dictionary = await _locate_crowd_manager_and_multimesh()
	var crowd_mgr: Node = found.get("manager", null) as Node
	var mmi: MultiMeshInstance3D = found.get("multimesh_node", null) as MultiMeshInstance3D

	if not assert_not_null(crowd_mgr, "PedestrianCrowdManager must load or mount in MainWorld"):
		_restore_global_state(snap)
		return
	if not assert_not_null(mmi, "PedestrianCrowdManager must expose MultiMeshInstance3D") or not assert_not_null(mmi.multimesh, "MultiMesh must be assigned"):
		_restore_global_state(snap)
		return

	var mm: MultiMesh = mmi.multimesh
	if not assert_gt(float(mm.instance_count), 0.0, "Crowd MultiMesh must have > 0 instances"):
		_restore_global_state(snap)
		return

	var sample_count: int = mini(mm.instance_count, 32)
	var initial_origins: Array[Vector3] = []
	for i: int in range(sample_count):
		initial_origins.append(_read_multimesh_instance_transform(mm, i).origin)

	# Broadcast combat / Heat alert
	if bus != null:
		if bus.has_signal(&"heat_level_changed"):
			bus.emit_signal(&"heat_level_changed", 2, 240.0)
		if bus.has_signal(&"weapon_fired"):
			bus.emit_signal(&"weapon_fired", &"coil_nailer_2k1", initial_origins[0], 17, 72)

	var alert_info: Dictionary = {}
	var alert_methods: Array[StringName] = [&"trigger_panic", &"alert_crowd", &"on_combat_alert"]
	_call_first_matching_method(crowd_mgr, alert_methods, [initial_origins[0]], alert_info)

	await step_frames(20)
	await step_physics(5)

	var all_finite: bool = true
	var max_moved: float = 0.0
	for i: int in range(sample_count):
		var xf_after: Transform3D = _read_multimesh_instance_transform(mm, i)
		if not _is_transform_finite(xf_after):
			all_finite = false
		else:
			var d: float = xf_after.origin.distance_to(initial_origins[i])
			if d > max_moved:
				max_moved = d

	assert_true(all_finite, "Crowd MultiMesh transforms must remain finite under combat/Heat alert")
	assert_gt(max_moved, 0.01, "PedestrianCrowdManager instances must update/flee in response to combat/Heat alert")

	if bus != null and bus.has_signal(&"heat_level_changed"):
		bus.emit_signal(&"heat_level_changed", 0, 0.0)
	_restore_global_state(snap)


# =============================================================================
# F11 — 16 Blue-Light Emergency Callboxes (5 Tests)
# =============================================================================

func _t1_f11_01_sixteen_canonical_callbox_positions() -> void:
	var res: Resource = load_res("res://procgen/CampusLayoutGenerator.gd")
	if not assert_not_null(res, "res://procgen/CampusLayoutGenerator.gd must load"):
		return
	var scr: Script = res as Script
	if not assert_not_null(scr, "CampusLayoutGenerator.gd must be a valid Script"):
		return

	var cmap: Dictionary = scr.get_script_constant_map()
	if not assert_has(cmap, "CALLBOX_POSITIONS", "CampusLayoutGenerator.gd must export canonical CALLBOX_POSITIONS constant"):
		return

	var raw_positions: Variant = cmap["CALLBOX_POSITIONS"]
	var parsed: Array[Vector3] = []
	if raw_positions is PackedVector3Array:
		for v: Vector3 in (raw_positions as PackedVector3Array):
			parsed.append(v)
	elif raw_positions is Array:
		for item: Variant in (raw_positions as Array):
			if item is Vector3:
				parsed.append(item as Vector3)

	if not assert_eq(parsed.size(), 16, "CampusLayoutGenerator.CALLBOX_POSITIONS must contain exactly 16 canonical coordinates"):
		return

	# Verify exact 1-to-1 match against all 16 canonical coordinates
	var used_indices: Array[int] = []
	for expected_idx: int in range(CANONICAL_CALLBOX_COORDS.size()):
		var expected_pos: Vector3 = CANONICAL_CALLBOX_COORDS[expected_idx]
		var best_idx: int = -1
		var best_dist: float = 1e9
		for i: int in range(parsed.size()):
			if used_indices.has(i):
				continue
			var d: float = parsed[i].distance_to(expected_pos)
			if d < best_dist:
				best_dist = d
				best_idx = i
		if assert_true(best_idx >= 0, "Missing canonical Blue-Light Callbox coordinate #%d: %s" % [expected_idx + 1, str(expected_pos)]):
			used_indices.append(best_idx)
			assert_vec3_approx(
				parsed[best_idx],
				expected_pos,
				0.5,
				"Canonical Callbox #%d coordinate mismatch (expected %s)" % [expected_idx + 1, str(expected_pos)]
			)


func _t1_f11_02_blue_light_callbox_scene_structure() -> void:
	var callbox: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn", get_test_sandbox())
	if not assert_not_null(callbox, "res://entities/interactables/BlueLightCallbox.tscn must load and instantiate"):
		return

	await step_frames(2)

	assert_true(has_mesh_geometry(callbox), "BlueLightCallbox.tscn must contain visible MeshInstance3D geometry")
	assert_true(has_collision_shape(callbox), "BlueLightCallbox.tscn must contain a Jolt CollisionShape3D")

	var has_interact_layer: bool = false
	var areas: Array[Node] = find_nodes_by_class_or_name(callbox, "Area3D")
	for a: Node in areas:
		if a is Area3D and ((a as Area3D).collision_layer & LAYER_INTERACT_HACK) != 0:
			has_interact_layer = true
			break
	if not has_interact_layer and callbox is CollisionObject3D:
		if ((callbox as CollisionObject3D).collision_layer & LAYER_INTERACT_HACK) != 0:
			has_interact_layer = true
	assert_true(has_interact_layer, "BlueLightCallbox.tscn must have an Area3D/collider on INTERACT_HACK layer (0x80)")


func _t1_f11_03_main_world_mounts_16_callboxes() -> void:
	var world: Node = instantiate_scene("res://world/MainWorld.tscn", get_test_sandbox())
	if not assert_not_null(world, "res://world/MainWorld.tscn must boot to verify 16 mounted Blue-Light Callboxes"):
		return

	await step_frames(2)

	var callboxes: Array[Node3D] = []
	var seen_ids: Dictionary = {}
	var by_script: Array[Node] = find_nodes_by_class_or_name(world, "BlueLightCallbox")
	for n: Node in by_script:
		if n is Node3D and not seen_ids.has(n.get_instance_id()):
			seen_ids[n.get_instance_id()] = true
			callboxes.append(n as Node3D)
	var by_name: Array[Node] = find_nodes_by_class_or_name(world, "Callbox")
	for n: Node in by_name:
		if n is Node3D and not seen_ids.has(n.get_instance_id()):
			var parent_n: Node = n.get_parent()
			if parent_n != null and seen_ids.has(parent_n.get_instance_id()):
				continue
			seen_ids[n.get_instance_id()] = true
			callboxes.append(n as Node3D)

	if not assert_ge(float(callboxes.size()), 16.0, "MainWorld.tscn must mount >= 16 BlueLightCallbox instances"):
		return

	var matched_positions: int = 0
	for expected_pos: Vector3 in CANONICAL_CALLBOX_COORDS:
		var found_near: bool = false
		for cb: Node3D in callboxes:
			if Vector2(cb.global_position.x - expected_pos.x, cb.global_position.z - expected_pos.z).length() <= 2.5:
				found_near = true
				break
		if assert_true(found_near, "MainWorld must mount a Blue-Light Callbox within 2.5m of canonical %s" % str(expected_pos)):
			matched_positions += 1

	assert_eq(matched_positions, 16, "All 16 canonical Blue-Light Callbox locations must be mounted in MainWorld.tscn")


func _t1_f11_04_callbox_2_5s_channel_wipes_3_stars() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	var sandbox: Node3D = get_test_sandbox()
	var callbox_a: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn", sandbox)
	if not assert_not_null(callbox_a, "BlueLightCallbox.tscn must instantiate for 3-star wipe test"):
		_restore_global_state(snap)
		return

	await step_frames(2)

	# Case 1: 3 stars (450 Heat) -> 0 stars after 2.5s channel
	if not assert_true(_write_heat_score(director, 450.0), "CampusDirector must set heat_score to 450.0 (3 stars)"):
		_restore_global_state(snap)
		return
	var stars_before_a: Dictionary = _read_heat_stars(director)
	assert_eq(int(stars_before_a.get("value", 0)), 3, "Starting heat 450.0 must equal 3 stars before callbox channel")

	var cap: Dictionary = capture_signal(bus, &"heat_level_changed")
	var triggered_a: bool = _trigger_callbox_channel(callbox_a)
	await step_frames(2)
	var emit_count: int = int(cap.get("count", 0))
	_disconnect_capture(cap)

	if not assert_true(triggered_a, "BlueLightCallbox must support 2.5s [E] channel activation"):
		_restore_global_state(snap)
		return

	assert_ge(float(emit_count), 1.0, "BlueLightCallbox heat wipe must emit EventBus.heat_level_changed")
	var stars_after_a: Dictionary = _read_heat_stars(director)
	var heat_after_a: Dictionary = _read_heat_score(director)
	assert_eq(int(stars_after_a.get("value", 3)), 0, "BlueLightCallbox -3 star wipe must clear 3 stars down to 0 stars")
	assert_lt(float(heat_after_a.get("value", 450.0)), 50.0, "Cleared heat_score from 3 stars must be < 50.0")

	# Case 2: 5 stars (1000 Heat) -> <= 2 stars on a fresh callbox (breaks 5-star lock)
	var callbox_b: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn", sandbox)
	if not assert_not_null(callbox_b, "Fresh BlueLightCallbox.tscn must instantiate for 5-star break test"):
		_restore_global_state(snap)
		return
	await step_frames(2)

	_write_heat_score(director, 1000.0)
	var stars_before_b: Dictionary = _read_heat_stars(director)
	assert_eq(int(stars_before_b.get("value", 0)), 5, "Starting heat 1000.0 must equal 5 stars before second callbox channel")

	_trigger_callbox_channel(callbox_b)
	await step_frames(2)

	var stars_after_b: Dictionary = _read_heat_stars(director)
	assert_le(float(int(stars_after_b.get("value", 5))), 2.0, "BlueLightCallbox -3 star wipe must break 5-star lock down to <= 2 stars")

	_restore_global_state(snap)


func _t1_f11_05_callbox_90s_cooldown() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	var callbox: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn", get_test_sandbox())
	if not assert_not_null(callbox, "BlueLightCallbox.tscn must instantiate for 90s cooldown test"):
		_restore_global_state(snap)
		return

	await step_frames(2)
	_write_heat_score(director, 300.0)
	if not assert_true(_trigger_callbox_channel(callbox), "First callbox channel must execute cleanly"):
		_restore_global_state(snap)
		return
	await step_frames(2)

	assert_eq(int(_read_heat_stars(director).get("value", 2)), 0, "First activation must wipe 2 stars to 0")

	# Verify 90s cooldown state
	var info: Dictionary = {}
	var cd_remaining: float = -1.0
	var cd_methods: Array[StringName] = [&"get_cooldown_remaining", &"get_cooldown_timer"]
	var cdm: Variant = _call_first_matching_method(callbox, cd_methods, [], info)
	if bool(info.get("called", false)):
		cd_remaining = float(cdm)
	else:
		var cd_props: Array[StringName] = [&"cooldown_remaining", &"cooldown_timer", &"remaining_cooldown"]
		var cdp: Variant = _get_first_prop(callbox, cd_props, info)
		if bool(info.get("found", false)):
			cd_remaining = float(cdp)
	assert_in_range(cd_remaining, 85.0, 90.5, "BlueLightCallbox must enforce canonical 90.0s cooldown immediately after use")

	var on_cd: bool = false
	var on_cd_m: Array[StringName] = [&"is_on_cooldown"]
	var ocm: Variant = _call_first_matching_method(callbox, on_cd_m, [], info)
	if bool(info.get("called", false)):
		on_cd = bool(ocm)
	else:
		var on_cd_p: Array[StringName] = [&"is_on_cooldown", &"on_cooldown"]
		var ocp: Variant = _get_first_prop(callbox, on_cd_p, info)
		if bool(info.get("found", false)):
			on_cd = bool(ocp)
		elif cd_remaining > 0.0:
			on_cd = true
	assert_true(on_cd, "BlueLightCallbox must report on-cooldown state after activation")

	# Raise Heat back to 2 stars (250.0) and verify immediate re-use is rejected
	_write_heat_score(director, 250.0)
	_trigger_callbox_channel(callbox)
	await step_frames(2)

	var heat_after_retry: float = float(_read_heat_score(director).get("value", 0.0))
	var stars_after_retry: int = int(_read_heat_stars(director).get("value", 0))
	assert_ge(heat_after_retry, 240.0, "Callbox on 90s cooldown must reject immediate re-hack and preserve Heat")
	assert_eq(stars_after_retry, 2, "Heat stars must remain at 2 when callbox is on cooldown")

	_restore_global_state(snap)


# =============================================================================
# F12 — 5-Star "Academic Probation" Wanted System (6 Tests)
# =============================================================================

func _t1_f12_01_campus_director_baseline_zero_heat() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload must be registered and live"):
		_restore_global_state(snap)
		return

	if not assert_true(_write_heat_score(director, 0.0), "CampusDirector must support resetting heat_score to 0.0"):
		_restore_global_state(snap)
		return

	var h_read: Dictionary = _read_heat_score(director)
	var s_read: Dictionary = _read_heat_stars(director)
	assert_true(bool(h_read.get("found", false)), "CampusDirector must expose readable heat_score")
	assert_true(bool(s_read.get("found", false)), "CampusDirector must expose readable heat star tier")
	assert_approx(float(h_read.get("value", -1.0)), 0.0, 0.01, "Baseline heat_score after reset must be 0.0")
	assert_eq(int(s_read.get("value", -1)), 0, "Baseline Academic Probation star level must be 0")

	_restore_global_state(snap)


func _read_heat_designation(director: Node, stars: int) -> String:
	if director == null or not is_instance_valid(director):
		return ""
	var info: Dictionary = {}
	var m_with_arg: Array[StringName] = [
		&"get_heat_tier_title",
		&"get_heat_designation",
		&"get_heat_title",
		&"get_tier_name",
		&"get_star_title",
		&"get_probation_title",
	]
	var r1: Variant = _call_first_matching_method(director, m_with_arg, [stars], info)
	if bool(info.get("called", false)):
		return str(r1)
	var r0: Variant = _call_first_matching_method(director, m_with_arg, [], info)
	if bool(info.get("called", false)):
		return str(r0)
	var scr_var: Variant = director.get_script()
	if scr_var is Script:
		var cmap: Dictionary = (scr_var as Script).get_script_constant_map()
		var const_keys: Array[String] = ["HEAT_TIER_TITLES", "HEAT_TITLES", "HEAT_DESIGNATIONS", "TIER_NAMES", "STAR_TITLES"]
		for ck: String in const_keys:
			if cmap.has(ck):
				var tbl: Variant = cmap[ck]
				if tbl is Dictionary and (tbl as Dictionary).has(stars):
					return str((tbl as Dictionary)[stars])
				if tbl is Array and stars >= 0 and stars < (tbl as Array).size():
					return str((tbl as Array)[stars])
	return ""


func _t1_f12_02_five_star_tier_thresholds_and_signal() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return
	if not assert_true(bus.has_signal(&"heat_level_changed"), "EventBus must define heat_level_changed(stars, heat_score)"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)
	var cap: Dictionary = capture_signal(bus, &"heat_level_changed")

	var midpoints: Array[Dictionary] = [
		{"score": 100.0, "stars": 1, "title": "TARDY WARNING"},
		{"score": 250.0, "stars": 2, "title": "ACADEMIC PROBATION"},
		{"score": 480.0, "stars": 3, "title": "HONOR CODE VIOLATION"},
		{"score": 720.0, "stars": 4, "title": "DEAN'S HOLD"},
		{"score": 920.0, "stars": 5, "title": "EXPULSION PURGE"},
	]

	for entry: Dictionary in midpoints:
		var score: float = float(entry["score"])
		var expected_stars: int = int(entry["stars"])
		var expected_title: String = str(entry["title"])
		_write_heat_score(director, score)
		var actual_stars: int = int(_read_heat_stars(director).get("value", -1))
		var actual_score: float = float(_read_heat_score(director).get("value", -1.0))
		assert_eq(actual_stars, expected_stars, "heat_score %.0f must map to %d stars" % [score, expected_stars])
		assert_approx(actual_score, score, 0.5, "heat_score must reflect %.0f" % score)
		var title: String = _read_heat_designation(director, expected_stars)
		assert_true(
			title.to_upper().contains(expected_title),
			"Tier %d designation must match '%s' (got '%s')" % [expected_stars, expected_title, title]
		)

	var mid_emit_count: int = int(cap.get("count", 0))
	_disconnect_capture(cap)
	assert_ge(float(mid_emit_count), 5.0, "EventBus.heat_level_changed must emit on each of the 5 star tier transitions")

	# Verify exact boundary edges: 50, 180, 380, 620, 880
	var boundaries: Array[Dictionary] = [
		{"score": 49.0, "stars": 0},
		{"score": 50.0, "stars": 1},
		{"score": 179.0, "stars": 1},
		{"score": 180.0, "stars": 2},
		{"score": 379.0, "stars": 2},
		{"score": 380.0, "stars": 3},
		{"score": 619.0, "stars": 3},
		{"score": 620.0, "stars": 4},
		{"score": 879.0, "stars": 4},
		{"score": 880.0, "stars": 5},
		{"score": 1000.0, "stars": 5},
	]
	for b: Dictionary in boundaries:
		var b_score: float = float(b["score"])
		var b_stars: int = int(b["stars"])
		_write_heat_score(director, b_score)
		assert_eq(int(_read_heat_stars(director).get("value", -1)), b_stars, "Boundary heat_score %.0f must map exactly to %d stars" % [b_score, b_stars])

	_restore_global_state(snap)


func _report_crime(director: Node, direct_methods: Array[StringName], crime_ids: Array[StringName]) -> bool:
	if director == null or not is_instance_valid(director):
		return false
	var info: Dictionary = {}
	var surface_pos: Vector3 = Vector3(0.0, 1.0, 40.0)
	var before_h: float = float(_read_heat_score(director).get("value", 0.0))
	var r_d0: Variant = _call_first_matching_method(director, direct_methods, [], info)
	if bool(info.get("called", false)):
		if typeof(r_d0) != TYPE_BOOL or bool(r_d0):
			return true
	var r_d1: Variant = _call_first_matching_method(director, direct_methods, [surface_pos], info)
	if bool(info.get("called", false)):
		if typeof(r_d1) != TYPE_BOOL or bool(r_d1):
			return true
	var generic_methods: Array[StringName] = [&"report_crime", &"register_crime", &"add_crime_heat", &"on_crime_committed"]
	var any_called: bool = false
	for cid: StringName in crime_ids:
		var r1: Variant = _call_first_matching_method(director, generic_methods, [cid], info)
		if bool(info.get("called", false)):
			any_called = true
			var after1: float = float(_read_heat_score(director).get("value", before_h))
			if (typeof(r1) == TYPE_BOOL and bool(r1)) or after1 > before_h + 0.01:
				return true
		var r2: Variant = _call_first_matching_method(director, generic_methods, [cid, surface_pos], info)
		if bool(info.get("called", false)):
			any_called = true
			var after2: float = float(_read_heat_score(director).get("value", before_h))
			if (typeof(r2) == TYPE_BOOL and bool(r2)) or after2 > before_h + 0.01:
				return true
		var r3: Variant = _call_first_matching_method(director, generic_methods, [String(cid)], info)
		if bool(info.get("called", false)):
			any_called = true
			var after3: float = float(_read_heat_score(director).get("value", before_h))
			if (typeof(r3) == TYPE_BOOL and bool(r3)) or after3 > before_h + 0.01:
				return true
		var r4: Variant = _call_first_matching_method(director, generic_methods, [String(cid), surface_pos], info)
		if bool(info.get("called", false)):
			any_called = true
			var after4: float = float(_read_heat_score(director).get("value", before_h))
			if (typeof(r4) == TYPE_BOOL and bool(r4)) or after4 > before_h + 0.01:
				return true
	return any_called


func _t1_f12_03_heat_crime_increments() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)

	# 1. Unsuppressed weapon discharge near camera (+18)
	var shot_methods: Array[StringName] = [&"report_unsuppressed_shot", &"on_unsuppressed_shot", &"report_weapon_discharge"]
	var shot_ids: Array[StringName] = [&"unsuppressed_shot", &"weapon_discharge", &"shot"]
	if not assert_true(_report_crime(director, shot_methods, shot_ids), "CampusDirector must support reporting unsuppressed weapon discharge crime"):
		_restore_global_state(snap)
		return
	assert_approx(float(_read_heat_score(director).get("value", -1.0)), 18.0, 1.0, "Unsuppressed shot must add +18 Heat (0 -> 18)")

	# 2. Destroying Star-Stalker / Spotter Drone (+35 -> 53, 1 star)
	var kill_methods: Array[StringName] = [&"report_bot_kill", &"report_enemy_destroyed", &"on_enemy_killed"]
	var kill_ids: Array[StringName] = [&"bot_kill", &"enemy_destroyed", &"kill"]
	if not assert_true(_report_crime(director, kill_methods, kill_ids), "CampusDirector must support reporting loud bot destruction crime"):
		_restore_global_state(snap)
		return
	assert_approx(float(_read_heat_score(director).get("value", -1.0)), 53.0, 1.0, "Loud bot kill must add +35 Heat (18 -> 53)")
	assert_eq(int(_read_heat_stars(director).get("value", -1)), 1, "53.0 Heat must escalate to 1 star (TARDY WARNING)")

	# 3. Hijacking Autonomous PUPD Cruiser / Bus (+65 -> 118, 1 star)
	var hijack_methods: Array[StringName] = [&"report_vehicle_hijack", &"report_hijack", &"on_vehicle_hijacked"]
	var hijack_ids: Array[StringName] = [&"vehicle_hijack", &"hijack"]
	if not assert_true(_report_crime(director, hijack_methods, hijack_ids), "CampusDirector must support reporting vehicle hijack crime"):
		_restore_global_state(snap)
		return
	assert_approx(float(_read_heat_score(director).get("value", -1.0)), 118.0, 1.0, "Vehicle hijack must add +65 Heat (53 -> 118)")
	assert_eq(int(_read_heat_stars(director).get("value", -1)), 1, "118.0 Heat must remain 1 star (50..179)")

	_restore_global_state(snap)


func _t1_f12_04_memorial_mall_grass_violation_plus_80() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var bus: Node = get_autoload(&"EventBus")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return
	if not assert_true(bus.has_signal(&"aurelius_broadcast"), "EventBus must define aurelius_broadcast signal"):
		_restore_global_state(snap)
		return

	_write_heat_score(director, 0.0)
	var cap_heat: Dictionary = capture_signal(bus, &"heat_level_changed")
	var cap_pa: Dictionary = capture_signal(bus, &"aurelius_broadcast")

	var grass_triggered: bool = false
	var info: Dictionary = {}
	var pos_grass_methods: Array[StringName] = [
		&"report_grass_violation",
		&"check_memorial_mall_violation",
		&"check_grass_violation",
		&"report_memorial_mall_grass_violation",
		&"trigger_grass_violation",
	]
	_call_first_matching_method(director, pos_grass_methods, [MEMORIAL_MALL_COORD, true], info)
	if bool(info.get("called", false)):
		grass_triggered = true
	else:
		_call_first_matching_method(director, pos_grass_methods, [MEMORIAL_MALL_COORD], info)
		if bool(info.get("called", false)):
			grass_triggered = true
		else:
			var grass_zero: Array[StringName] = [
				&"report_grass_violation",
				&"report_memorial_mall_grass_violation",
				&"trigger_grass_violation",
				&"on_memorial_mall_grass_violation",
			]
			var grass_ids: Array[StringName] = [&"memorial_mall_grass", &"grass_violation", &"memorial_mall"]
			grass_triggered = _report_crime(director, grass_zero, grass_ids)

	await step_frames(2)
	var heat_emits: int = int(cap_heat.get("count", 0))
	var pa_emits: int = int(cap_pa.get("count", 0))
	var pa_args: Array = (cap_pa.get("args", []) as Array).duplicate()
	_disconnect_capture(cap_heat)
	_disconnect_capture(cap_pa)

	if not assert_true(grass_triggered, "CampusDirector must support triggering Memorial Mall grass violation at (-20, 0, +120)"):
		_restore_global_state(snap)
		return

	var heat_after: float = float(_read_heat_score(director).get("value", 0.0))
	var stars_after: int = int(_read_heat_stars(director).get("value", 0))
	assert_ge(heat_after, 80.0, "Driving across Memorial Mall grass must add +80 Heat")
	assert_ge(float(stars_after), 1.0, "+80 Heat from Memorial Mall grass must reach >= 1 star")
	assert_ge(float(heat_emits), 1.0, "Memorial Mall grass violation must emit EventBus.heat_level_changed")
	assert_ge(float(pa_emits), 1.0, "Memorial Mall grass violation must broadcast AURELIUS Groundskeeping Violation PA (VO_PA_AUR_12)")

	var saw_non_empty_pa: bool = false
	for call_args: Variant in pa_args:
		if call_args is Array and (call_args as Array).size() >= 2:
			var line_txt: String = str((call_args as Array)[1]).strip_edges()
			if not line_txt.is_empty():
				saw_non_empty_pa = true
				break
	assert_true(saw_non_empty_pa, "AURELIUS Groundskeeping Violation PA broadcast must carry non-empty line_text")

	_restore_global_state(snap)


func _t1_f12_05_stealth_short_circuit_kill_zero_heat() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	# Anti-stub contrast: confirm loud bot kill DOES raise Heat (+35), then reset to 0.0
	_write_heat_score(director, 0.0)
	var loud_methods: Array[StringName] = [&"report_bot_kill", &"report_enemy_destroyed", &"on_enemy_killed"]
	var loud_ids: Array[StringName] = [&"bot_kill", &"enemy_destroyed", &"kill"]
	if not assert_true(_report_crime(director, loud_methods, loud_ids), "CampusDirector must support bot kill reporting"):
		_restore_global_state(snap)
		return
	if not assert_ge(float(_read_heat_score(director).get("value", 0.0)), 30.0, "Loud bot kill must add +35 Heat (proving director is not a no-op stub)"):
		_restore_global_state(snap)
		return

	# Reset to 0.0 and report stealth Short-Circuit bot elimination (< 1.5s)
	_write_heat_score(director, 0.0)
	var stealth_called: bool = false
	var info: Dictionary = {}
	var stealth_m2: Array[StringName] = [&"report_bot_kill", &"report_enemy_destroyed", &"report_stealth_kill"]
	_call_first_matching_method(director, stealth_m2, [true, 0.8], info)
	if bool(info.get("called", false)):
		stealth_called = true
	if not stealth_called:
		var stealth_m3: Array[StringName] = [&"report_enemy_eliminated", &"on_enemy_eliminated"]
		_call_first_matching_method(director, stealth_m3, [&"enemy_star_stalker", true, 0.8], info)
		if bool(info.get("called", false)):
			stealth_called = true
	if not stealth_called:
		var stealth_m_hack: Array[StringName] = [&"report_stealth_kill"]
		_call_first_matching_method(director, stealth_m_hack, [&"hack_short_circuit", 0.8], info)
		if bool(info.get("called", false)):
			stealth_called = true
	if not stealth_called:
		_call_first_matching_method(director, stealth_m2, [true], info)
		if bool(info.get("called", false)):
			stealth_called = true
	if not stealth_called:
		var stealth_zero: Array[StringName] = [&"report_stealth_short_circuit_kill"]
		var stealth_ids: Array[StringName] = [&"stealth_short_circuit_kill", &"stealth_bot_kill", &"stealth_kill"]
		stealth_called = _report_crime(director, stealth_zero, stealth_ids)

	if not assert_true(stealth_called, "CampusDirector must support stealth Short-Circuit elimination reporting (< 1.5s)"):
		_restore_global_state(snap)
		return

	assert_approx(float(_read_heat_score(director).get("value", -1.0)), 0.0, 0.01, "Stealth Short-Circuit kill (< 1.5s) must add 0 Heat")
	assert_eq(int(_read_heat_stars(director).get("value", -1)), 0, "Stealth Short-Circuit kill must keep stars at 0")

	_restore_global_state(snap)


func _query_pursuit_composition(director: Node, stars: int) -> Dictionary:
	if director == null or not is_instance_valid(director):
		return {"found": false, "data": null}
	var info: Dictionary = {}
	var q_methods: Array[StringName] = [
		&"get_pursuit_composition",
		&"get_response_units",
		&"get_spawn_composition",
		&"get_wave_units_for_stars",
		&"get_tier_composition",
	]
	var r: Variant = _call_first_matching_method(director, q_methods, [stars], info)
	if bool(info.get("called", false)):
		return {"found": true, "data": r}
	var scr_var: Variant = director.get_script()
	if scr_var is Script:
		var cmap: Dictionary = (scr_var as Script).get_script_constant_map()
		var c_names: Array[String] = ["PURSUIT_COMPOSITIONS", "PURSUIT_TIERS", "RESPONSE_COMPOSITIONS", "HEAT_COMPOSITIONS"]
		for cn: String in c_names:
			if cmap.has(cn):
				var tbl: Variant = cmap[cn]
				if tbl is Dictionary and (tbl as Dictionary).has(stars):
					return {"found": true, "data": (tbl as Dictionary)[stars]}
	return {"found": false, "data": null}


func _t1_f12_06_escalating_pursuit_composition() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(director, "CampusDirector autoload required"):
		_restore_global_state(snap)
		return

	var c1: Dictionary = _query_pursuit_composition(director, 1)
	var c3: Dictionary = _query_pursuit_composition(director, 3)
	var c4: Dictionary = _query_pursuit_composition(director, 4)
	var c5: Dictionary = _query_pursuit_composition(director, 5)

	if not assert_true(
		bool(c1.get("found", false))
		and bool(c3.get("found", false))
		and bool(c4.get("found", false))
		and bool(c5.get("found", false)),
		"CampusDirector must expose tier pursuit compositions for 1..5 stars (get_pursuit_composition(stars))"
	):
		_restore_global_state(snap)
		return

	var t1: Array[String] = ["enemy_star_stalker", "star_stalker", "StarshipEnforcer"]
	assert_true(
		_composition_contains_any_token(c1.get("data", null), t1),
		"1-star TARDY WARNING pursuit composition must include MK-IV Star-Stalkers (enemy_star_stalker)"
	)

	var t3_mortar: Array[String] = ["enemy_hotbox_mortar", "hotbox_mortar", "HotBoxMortar"]
	var t3_drone: Array[String] = ["enemy_valkyrie_drone", "valkyrie_drone", "PanopticonDrone"]
	assert_true(
		_composition_contains_any_token(c3.get("data", null), t3_mortar),
		"3-star HONOR CODE VIOLATION pursuit composition must include MK-VI Hot-Box Mortar Bots (enemy_hotbox_mortar)"
	)
	assert_true(
		_composition_contains_any_token(c3.get("data", null), t3_drone),
		"3-star HONOR CODE VIOLATION pursuit composition must include Valkyrie Rotor Drones (enemy_valkyrie_drone)"
	)

	var t4_loco: Array[String] = ["veh_boilermaker_special", "locomotive_vii", "BoilermakerSpecial"]
	var t4_hound: Array[String] = ["enemy_boiler_hound", "boiler_hound", "HeavyQuadMech"]
	assert_true(
		_composition_contains_any_token(c4.get("data", null), t4_loco),
		"4-star DEAN'S HOLD pursuit composition must include LOCOMOTIVE-VII (veh_boilermaker_special)"
	)
	assert_true(
		_composition_contains_any_token(c4.get("data", null), t4_hound),
		"4-star DEAN'S HOLD pursuit composition must include Boiler-Hound Quad-Mechs (enemy_boiler_hound)"
	)

	var t5_boss: Array[String] = ["boss_pete_omega", "pete_omega", "PeteOmegaBoss"]
	assert_true(
		_composition_contains_any_token(c5.get("data", null), t5_boss),
		"5-star EXPULSION PURGE pursuit composition must deploy PETE-OMEGA (boss_pete_omega)"
	)

	_restore_global_state(snap)
