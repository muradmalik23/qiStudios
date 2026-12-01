extends "res://tests/e2e/E2ETestBase.gd"

# Tier 1 Feature Coverage Suite — Engine & World (F01 through F06, 35 tests).
# Opaque-box, spec-driven happy-path verification with zero compile-time coupling
# to implementation scripts outside res://tests/.

const _VALID_PRESETS: Array[StringName] = [&"RTX_ULTRA", &"HIGH", &"LAPTOP"]

const _AUTOLOAD_ORDER: Array[String] = [
	"EventBus",
	"GameState",
	"GraphicsPresetManager",
	"AssetRegistry",
	"AudioSynthesizer",
	"CampusDirector",
	"MissionManager",
	"SaveManager",
	"ProfessorWittAdvisor",
]

const _EVENTBUS_SIGNALS: Dictionary = {
	# 19 docs/03 §3.3 core signals
	"player_health_changed": 3,
	"player_damaged": 3,
	"weapon_fired": 4,
	"cyber_ram_changed": 2,
	"hack_mode_toggled": 1,
	"hack_executed": 2,
	"emp_detonated": 2,
	"vehicle_entered": 2,
	"vehicle_exited": 2,
	"vehicle_telemetry_updated": 4,
	"heat_level_changed": 2,
	"panopticon_lock_changed": 2,
	"enemy_eliminated": 3,
	"mission_started": 3,
	"mission_objective_updated": 4,
	"mission_completed": 2,
	"aurelius_broadcast": 4,
	"graphics_preset_changed": 1,
	"weather_state_changed": 2,
	# 12 R3/R4 zero-coupling signals
	"advisor_message": 5,
	"advisor_dismissed": 0,
	"weapon_switched": 3,
	"quickhack_selected": 2,
	"vehicle_camera_mode_changed": 1,
	"grit_tokens_changed": 2,
	"audio_log_collected": 3,
	"radio_station_changed": 2,
	"boss_health_changed": 6,
	"ending_triggered": 1,
	"garage_opened": 1,
	"interaction_prompt_changed": 3,
}

const _ALL_SHADERS: Array[String] = [
	"res://shaders/purdue_brick.gdshader",
	"res://shaders/indiana_limestone.gdshader",
	"res://shaders/wet_asphalt.gdshader",
	"res://shaders/cyber_corruption.gdshader",
	"res://shaders/hologram_ui.gdshader",
	"res://shaders/volumetric_beam.gdshader",
	"res://shaders/tactical_visor_postfx.gdshader",
]


func get_suite_name() -> String:
	return "Tier1_EngineWorld"


func get_tier() -> int:
	return 1


func register_tests() -> void:
	# F01: Godot 4.6 Vulkan Forward+ & Jolt 120 Hz Stack (6 tests)
	add_test("T1_F01_01_project_forward_plus_jolt_120hz", "F01", _t1_f01_01_project_forward_plus_jolt_120hz)
	add_test("T1_F01_02_physics_layers_bitmasks_and_masks", "F01", _t1_f01_02_physics_layers_bitmasks_and_masks)
	add_test("T1_F01_03_input_map_canonical_actions", "F01", _t1_f01_03_input_map_canonical_actions)
	add_test("T1_F01_04_shader_globals_registered", "F01", _t1_f01_04_shader_globals_registered)
	add_test("T1_F01_05_nine_autoloads_order_and_eventbus", "F01", _t1_f01_05_nine_autoloads_order_and_eventbus)
	add_test("T1_F01_06_six_audio_buses_routing", "F01", _t1_f01_06_six_audio_buses_routing)

	# F02: Runtime Graphics Preset Switcher (5 tests)
	add_test("T1_F02_01_graphics_manager_valid_default", "F02", _t1_f02_01_graphics_manager_valid_default)
	add_test("T1_F02_02_gpu_adapter_auto_detect", "F02", _t1_f02_02_gpu_adapter_auto_detect)
	add_test("T1_F02_03_switch_rtx_ultra_env_and_signal", "F02", _t1_f02_03_switch_rtx_ultra_env_and_signal)
	add_test("T1_F02_04_switch_high_env_and_signal", "F02", _t1_f02_04_switch_high_env_and_signal)
	add_test("T1_F02_05_switch_laptop_env_and_signal", "F02", _t1_f02_05_switch_laptop_env_and_signal)

	# F03: Hybrid Procedural + .glb Asset Registry (5 tests)
	add_test("T1_F03_01_asset_registry_contract_and_readme", "F03", _t1_f03_01_asset_registry_contract_and_readme)
	add_test("T1_F03_02_procedural_fallback_arraymesh", "F03", _t1_f03_02_procedural_fallback_arraymesh)
	add_test("T1_F03_03_mesh_caching_across_calls", "F03", _t1_f03_03_mesh_caching_across_calls)
	add_test("T1_F03_04_socket_marker3d_preservation", "F03", _t1_f03_04_socket_marker3d_preservation)
	add_test("T1_F03_05_vertex_color_channels_encoded", "F03", _t1_f03_05_vertex_color_channels_encoded)

	# F04: 7 Custom .gdshader PBR & Post-FX Shaders + MaterialLibrary (6 tests)
	add_test("T1_F04_01_all_seven_shaders_compile", "F04", _t1_f04_01_all_seven_shaders_compile)
	add_test("T1_F04_02_arch_pbr_shaders_uniforms", "F04", _t1_f04_02_arch_pbr_shaders_uniforms)
	add_test("T1_F04_03_cyber_corruption_shader_uniforms", "F04", _t1_f04_03_cyber_corruption_shader_uniforms)
	add_test("T1_F04_04_hologram_and_volumetric_beam_reverse_z", "F04", _t1_f04_04_hologram_and_volumetric_beam_reverse_z)
	add_test("T1_F04_05_tactical_visor_postfx_canvas_shader", "F04", _t1_f04_05_tactical_visor_postfx_canvas_shader)
	add_test("T1_F04_06_material_library_caches_materials", "F04", _t1_f04_06_material_library_caches_materials)

	# F05: 800m x 800m Purdue West Lafayette Campus (6 tests)
	add_test("T1_F05_01_campus_800x800_metric_bounds", "F05", _t1_f05_01_campus_800x800_metric_bounds)
	add_test("T1_F05_02_nine_road_and_mall_corridors", "F05", _t1_f05_02_nine_road_and_mall_corridors)
	add_test("T1_F05_03_sidewalks_curbs_and_street_props", "F05", _t1_f05_03_sidewalks_curbs_and_street_props)
	add_test("T1_F05_04_jolt_world_static_road_collisions", "F05", _t1_f05_04_jolt_world_static_road_collisions)
	add_test("T1_F05_05_diagonal_northwestern_ave_surface", "F05", _t1_f05_05_diagonal_northwestern_ave_surface)
	add_test("T1_F05_06_arch_primitives_builders", "F05", _t1_f05_06_arch_primitives_builders)

	# F06: 8 Major Procedural Landmarks + Secondary Structures (7 tests)
	add_test("T1_F06_01_bell_tower_49m_and_plaza", "F06", _t1_f06_01_bell_tower_49m_and_plaza)
	add_test("T1_F06_02_walc_portico_and_accessible_interior", "F06", _t1_f06_02_walc_portico_and_accessible_interior)
	add_test("T1_F06_03_engineering_fountain_38m_basin", "F06", _t1_f06_03_engineering_fountain_38m_basin)
	add_test("T1_F06_04_hovde_hall_ionic_colonnade", "F06", _t1_f06_04_hovde_hall_ionic_colonnade)
	add_test("T1_F06_05_lawson_cs_and_msee_knoy_bidc", "F06", _t1_f06_05_lawson_cs_and_msee_knoy_bidc)
	add_test("T1_F06_06_pmu_stewart_spire_and_birck_checkpoint", "F06", _t1_f06_06_pmu_stewart_spire_and_birck_checkpoint)
	add_test("T1_F06_07_secondary_campus_structures", "F06", _t1_f06_07_secondary_campus_structures)


# =============================================================================
# Shared Opaque-Box Helpers (Zero Compile-Time Coupling, Zero Variant :=)
# =============================================================================

func _ew_disconnect_capture(cap: Dictionary) -> void:
	var disc: Variant = cap.get("disconnect", null)
	if disc is Callable and (disc as Callable).is_valid():
		(disc as Callable).call()


func _ew_find_first_method(obj: Object, candidates: Array[StringName]) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	for method_name: StringName in candidates:
		if obj.has_method(method_name):
			return method_name
	return &""


func _ew_find_first_static_method(scr: Script, candidates: Array[StringName]) -> StringName:
	if scr == null or not is_instance_valid(scr):
		return &""
	var static_names: Dictionary = {}
	for m: Dictionary in scr.get_script_method_list():
		if (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
			static_names[StringName(str(m.get("name", "")))] = true
	for method_name: StringName in candidates:
		if static_names.has(method_name):
			return method_name
	return &""


func _ew_get_method_info(target: Object, method_name: StringName) -> Dictionary:
	if target == null or not is_instance_valid(target):
		return {}
	if target is Script:
		var scr: Script = target as Script
		for m: Dictionary in scr.get_script_method_list():
			if StringName(str(m.get("name", ""))) == method_name:
				return m
	for m: Dictionary in target.get_method_list():
		if StringName(str(m.get("name", ""))) == method_name:
			return m
	return {}


func _ew_method_arg_counts(info: Dictionary) -> Vector2i:
	var args_raw: Variant = info.get("args", [])
	var defs_raw: Variant = info.get("default_args", [])
	var total_args: int = (args_raw as Array).size() if args_raw is Array else 0
	var default_args: int = (defs_raw as Array).size() if defs_raw is Array else 0
	var required_args: int = maxi(0, total_args - default_args)
	return Vector2i(required_args, total_args)


func _ew_key_event_matches(ev: InputEvent, target_key: Key) -> bool:
	if ev is InputEventKey:
		var kev: InputEventKey = ev as InputEventKey
		return kev.keycode == target_key or kev.physical_keycode == target_key
	return false


func _ew_action_has_key(action_name: StringName, target_key: Key) -> bool:
	if not InputMap.has_action(action_name):
		return false
	var events: Array[InputEvent] = InputMap.action_get_events(action_name)
	for ev: InputEvent in events:
		if _ew_key_event_matches(ev, target_key):
			return true
	return false


func _ew_lookup_int_const(consts: Dictionary, candidate_keys: Array[String]) -> Dictionary:
	for k: String in candidate_keys:
		if consts.has(k):
			return {"found": true, "key": k, "value": int(consts[k])}
	return {"found": false, "key": "", "value": -1}


func _ew_preset_variant_to_name(mgr: Node, raw: Variant) -> StringName:
	if raw == null:
		return &""
	var t: int = typeof(raw)
	if t == TYPE_INT:
		var iv: int = int(raw)
		if mgr != null and is_instance_valid(mgr) and mgr.has_method(&"get_preset_name"):
			var gpn_counts: Vector2i = _ew_method_arg_counts(_ew_get_method_info(mgr, &"get_preset_name"))
			if gpn_counts.y >= 1:
				var mapped: Variant = mgr.call(&"get_preset_name", iv)
				if typeof(mapped) == TYPE_STRING_NAME or typeof(mapped) == TYPE_STRING:
					var ms: String = str(mapped).strip_edges()
					if not ms.is_empty():
						return StringName(ms)
		if iv == 0:
			return &"RTX_ULTRA"
		if iv == 1:
			return &"HIGH"
		if iv == 2:
			return &"LAPTOP"
		return &""
	if t == TYPE_STRING_NAME or t == TYPE_STRING:
		var s: String = str(raw).strip_edges()
		if not s.is_empty():
			return StringName(s)
	return &""


func _ew_preset_name_to_int(mgr: Node, preset_id: StringName) -> int:
	if mgr != null and is_instance_valid(mgr) and mgr.has_method(&"preset_from_name"):
		var pfn_counts: Vector2i = _ew_method_arg_counts(_ew_get_method_info(mgr, &"preset_from_name"))
		if pfn_counts.x <= 1 and pfn_counts.y >= 1:
			var resolved: Variant = mgr.call(&"preset_from_name", preset_id)
			if typeof(resolved) == TYPE_INT and int(resolved) >= 0:
				return int(resolved)
	if preset_id == &"RTX_ULTRA":
		return 0
	if preset_id == &"HIGH":
		return 1
	if preset_id == &"LAPTOP":
		return 2
	return -1


func _ew_coerce_preset_arg(mgr: Node, info: Dictionary, arg_idx: int, preset_id: StringName) -> Variant:
	var args_raw: Variant = info.get("args", [])
	if args_raw is Array and (args_raw as Array).size() > arg_idx:
		var arg_meta_var: Variant = (args_raw as Array)[arg_idx]
		if arg_meta_var is Dictionary:
			var arg_type: int = int((arg_meta_var as Dictionary).get("type", TYPE_NIL))
			if arg_type == TYPE_INT:
				return _ew_preset_name_to_int(mgr, preset_id)
			if arg_type == TYPE_STRING:
				return String(preset_id)
	return preset_id


func _ew_unregister_asset(reg: Node, asset_id: StringName) -> void:
	if reg == null or not is_instance_valid(reg) or asset_id == &"":
		return
	var unreg_candidates: Array[StringName] = [
		&"unregister_mesh",
		&"unregister_visual",
		&"unregister_asset",
		&"evict_asset",
		&"remove_cached",
	]
	for unreg_m: StringName in unreg_candidates:
		if reg.has_method(unreg_m):
			var counts: Vector2i = _ew_method_arg_counts(_ew_get_method_info(reg, unreg_m))
			if counts.x <= 1 and counts.y >= 1:
				reg.call(unreg_m, asset_id)


func _ew_load_material_library() -> Object:
	var ml_res: Resource = load_res("res://materials/MaterialLibrary.gd")
	if ml_res is Script and (ml_res as Script).can_instantiate():
		var raw_ml: Variant = (ml_res as Script).call(&"new")
		if raw_ml is Object:
			var ml_obj: Object = raw_ml as Object
			if ml_obj is Node and not (ml_obj as Node).is_inside_tree():
				get_test_sandbox().add_child(ml_obj as Node)
			return ml_obj
	return null


func _ew_get_active_preset(mgr: Node) -> StringName:
	if mgr == null or not is_instance_valid(mgr):
		return &""
	var getter_candidates: Array[StringName] = [
		&"get_preset_name",
		&"get_current_preset",
		&"get_active_preset",
		&"get_preset",
	]
	for getter: StringName in getter_candidates:
		if mgr.has_method(getter):
			var g_counts: Vector2i = _ew_method_arg_counts(_ew_get_method_info(mgr, getter))
			if g_counts.x == 0:
				var raw: Variant = safe_call(mgr, getter, [], null)
				var resolved: StringName = _ew_preset_variant_to_name(mgr, raw)
				if resolved != &"":
					return resolved
	for prop_name: StringName in [&"current_preset_name", &"active_preset_name", &"current_preset", &"active_preset", &"preset"]:
		var prop_val: Variant = mgr.get(prop_name)
		var resolved_prop: StringName = _ew_preset_variant_to_name(mgr, prop_val)
		if resolved_prop != &"":
			return resolved_prop
	return &""


func _ew_apply_preset_on_world_env(mgr: Node, preset_id: StringName, we: WorldEnvironment) -> bool:
	var bind_candidates: Array[StringName] = [
		&"register_world_environment",
		&"bind_world_environment",
		&"set_world_environment",
	]
	var bind_method: StringName = _ew_find_first_method(mgr, bind_candidates)
	if bind_method != &"":
		var bind_info: Dictionary = _ew_get_method_info(mgr, bind_method)
		var bind_args_raw: Variant = bind_info.get("args", [])
		var first_cls: String = ""
		if bind_args_raw is Array and (bind_args_raw as Array).size() > 0:
			var first_arg: Variant = (bind_args_raw as Array)[0]
			if first_arg is Dictionary:
				first_cls = str((first_arg as Dictionary).get("class_name", ""))
		if first_cls == "Environment":
			mgr.call(bind_method, we.environment)
		else:
			mgr.call(bind_method, we)

	var switch_candidates: Array[StringName] = [
		&"apply_preset_by_name",
		&"apply_preset",
		&"set_preset",
		&"switch_preset",
	]
	var switch_method: StringName = _ew_find_first_method(mgr, switch_candidates)
	if switch_method == &"":
		return false

	var sw_info: Dictionary = _ew_get_method_info(mgr, switch_method)
	var sw_counts: Vector2i = _ew_method_arg_counts(sw_info)
	var preset_arg: Variant = _ew_coerce_preset_arg(mgr, sw_info, 0, preset_id)
	if typeof(preset_arg) == TYPE_INT and int(preset_arg) < 0:
		return false
	if sw_counts.x >= 2:
		var sw_args_raw: Variant = sw_info.get("args", [])
		var second_cls: String = ""
		if sw_args_raw is Array and (sw_args_raw as Array).size() >= 2:
			var second_arg: Variant = (sw_args_raw as Array)[1]
			if second_arg is Dictionary:
				second_cls = str((second_arg as Dictionary).get("class_name", ""))
		if second_cls == "Environment":
			mgr.call(switch_method, preset_arg, we.environment)
		else:
			mgr.call(switch_method, preset_arg, we)
	else:
		var sw_ret: Variant = mgr.call(switch_method, preset_arg)
		if typeof(sw_ret) == TYPE_BOOL and not bool(sw_ret):
			return false

	var env_apply_candidates: Array[StringName] = [
		&"apply_to_environment",
		&"configure_environment",
		&"apply_preset_to_environment",
	]
	var env_method: StringName = _ew_find_first_method(mgr, env_apply_candidates)
	if env_method != &"":
		var em_info: Dictionary = _ew_get_method_info(mgr, env_method)
		var em_counts: Vector2i = _ew_method_arg_counts(em_info)
		var em_args_raw: Variant = em_info.get("args", [])
		var arg0_cls: String = ""
		var arg0_name: String = ""
		if em_args_raw is Array and (em_args_raw as Array).size() > 0:
			var a0: Variant = (em_args_raw as Array)[0]
			if a0 is Dictionary:
				arg0_cls = str((a0 as Dictionary).get("class_name", ""))
				arg0_name = str((a0 as Dictionary).get("name", "")).to_lower()
		var target_obj: Object = null
		if arg0_cls == "WorldEnvironment" or arg0_name.contains("world_env"):
			target_obj = we
		else:
			target_obj = we.environment
		if em_counts.x == 1:
			mgr.call(env_method, target_obj)
		elif em_counts.x == 2:
			if arg0_cls == "StringName" or arg0_cls == "String" or arg0_name.contains("preset"):
				var env_preset_arg0: Variant = _ew_coerce_preset_arg(mgr, em_info, 0, preset_id)
				mgr.call(env_method, env_preset_arg0, we.environment)
			else:
				var env_preset_arg1: Variant = _ew_coerce_preset_arg(mgr, em_info, 1, preset_id)
				mgr.call(env_method, target_obj, env_preset_arg1)

	return true


func _ew_restore_preset(mgr: Node, original_preset: StringName, orig_gs_preset: Variant = null) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var unbound: bool = false
	var unbind_candidates: Array[StringName] = [
		&"unregister_world_environment",
		&"clear_world_environment",
	]
	var unbind_m: StringName = _ew_find_first_method(mgr, unbind_candidates)
	if unbind_m != &"":
		var ub_counts: Vector2i = _ew_method_arg_counts(_ew_get_method_info(mgr, unbind_m))
		if ub_counts.x == 0:
			mgr.call(unbind_m)
			unbound = true
	if not unbound:
		var bind_candidates: Array[StringName] = [
			&"register_world_environment",
			&"bind_world_environment",
			&"set_world_environment",
		]
		var bind_m: StringName = _ew_find_first_method(mgr, bind_candidates)
		if bind_m != &"":
			var bm_counts: Vector2i = _ew_method_arg_counts(_ew_get_method_info(mgr, bind_m))
			if bm_counts.x <= 1 and bm_counts.y >= 1:
				mgr.call(bind_m, null)
				unbound = true
	if mgr.get(&"world_environment") != null:
		mgr.set(&"world_environment", null)

	if original_preset != &"":
		var switch_candidates: Array[StringName] = [
			&"apply_preset_by_name",
			&"apply_preset",
			&"set_preset",
			&"switch_preset",
		]
		var sw: StringName = _ew_find_first_method(mgr, switch_candidates)
		if sw != &"":
			var sw_info: Dictionary = _ew_get_method_info(mgr, sw)
			var sw_counts: Vector2i = _ew_method_arg_counts(sw_info)
			if sw_counts.x <= 1 and sw_counts.y >= 1:
				var preset_arg: Variant = _ew_coerce_preset_arg(mgr, sw_info, 0, original_preset)
				if typeof(preset_arg) != TYPE_INT or int(preset_arg) >= 0:
					mgr.call(sw, preset_arg)

	if orig_gs_preset != null:
		var gs: Node = get_autoload(&"GameState")
		if gs != null and is_instance_valid(gs):
			gs.set(&"graphics_preset", orig_gs_preset)


func _ew_build_surface_box_visual(include_sockets: bool = false) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "ProceduralFallbackVisual"
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var p0: Vector3 = Vector3(-0.5, 0.0, -0.5)
	var p1: Vector3 = Vector3(0.5, 0.0, -0.5)
	var p2: Vector3 = Vector3(0.5, 0.0, 0.5)
	var p3: Vector3 = Vector3(-0.5, 0.0, 0.5)
	var p4: Vector3 = Vector3(-0.5, 1.0, -0.5)
	var p5: Vector3 = Vector3(0.5, 1.0, -0.5)
	var p6: Vector3 = Vector3(0.5, 1.0, 0.5)
	var p7: Vector3 = Vector3(-0.5, 1.0, 0.5)

	var quads: Array = [
		[p4, p5, p6, p7, Vector3.UP],
		[p3, p2, p1, p0, Vector3.DOWN],
		[p0, p1, p5, p4, Vector3.FORWARD],
		[p2, p3, p7, p6, Vector3.BACK],
		[p3, p0, p4, p7, Vector3.LEFT],
		[p1, p2, p6, p5, Vector3.RIGHT],
	]
	for q_var: Variant in quads:
		var q: Array = q_var as Array
		var v0: Vector3 = q[0] as Vector3
		var v1: Vector3 = q[1] as Vector3
		var v2: Vector3 = q[2] as Vector3
		var v3: Vector3 = q[3] as Vector3
		var nrm: Vector3 = q[4] as Vector3
		var c: Color = Color(0.88, 0.25, 0.15, 0.0)
		st.set_normal(nrm)
		st.set_color(c)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(v0)
		st.set_normal(nrm)
		st.set_color(c)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(v1)
		st.set_normal(nrm)
		st.set_color(c)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(v2)
		st.set_normal(nrm)
		st.set_color(c)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(v0)
		st.set_normal(nrm)
		st.set_color(c)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(v2)
		st.set_normal(nrm)
		st.set_color(c)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(v3)

	var mesh: ArrayMesh = st.commit()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "BodyMesh"
	mi.mesh = mesh
	root.add_child(mi)

	if include_sockets:
		var sock_muzzle: Marker3D = Marker3D.new()
		sock_muzzle.name = "Socket_Muzzle"
		sock_muzzle.position = Vector3(0.0, 0.45, -0.80)
		root.add_child(sock_muzzle)

		var sock_cockpit: Marker3D = Marker3D.new()
		sock_cockpit.name = "Socket_CockpitCam"
		sock_cockpit.position = Vector3(0.0, 1.25, 0.20)
		root.add_child(sock_cockpit)

	return root


func _ew_collect_mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root == null or not is_instance_valid(root):
		return out
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				out.append(mi)
		for child: Node in cur.get_children():
			stack.append(child)
	return out


func _ew_compute_mesh_world_aabb(root: Node) -> Dictionary:
	var meshes: Array[MeshInstance3D] = _ew_collect_mesh_instances(root)
	if meshes.is_empty():
		return {"valid": false, "aabb": AABB(), "mesh_count": 0}

	var initialized: bool = false
	var merged: AABB = AABB()
	for mi: MeshInstance3D in meshes:
		var local_box: AABB = mi.get_aabb()
		var xf: Transform3D = mi.global_transform if mi.is_inside_tree() else mi.transform
		for ci: int in range(8):
			var corner: Vector3 = xf * local_box.get_endpoint(ci)
			if not corner.is_finite():
				continue
			if not initialized:
				merged = AABB(corner, Vector3.ZERO)
				initialized = true
			else:
				merged = merged.expand(corner)

	return {"valid": initialized, "aabb": merged, "mesh_count": meshes.size()}


func _ew_has_world_static_collider(root: Node) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			var co: CollisionObject3D = cur as CollisionObject3D
			if (co.collision_layer & 0x01) != 0 and has_collision_shape(co):
				return true
		for child: Node in cur.get_children():
			stack.append(child)
	return false


func _ew_invoke_builder_target(target: Object, method_name: StringName, sandbox: Node3D, explicit_args: Array = []) -> Variant:
	var info: Dictionary = _ew_get_method_info(target, method_name)
	var counts: Vector2i = _ew_method_arg_counts(info)
	if not explicit_args.is_empty() and explicit_args.size() >= counts.x and explicit_args.size() <= counts.y:
		return target.callv(method_name, explicit_args)
	if counts.x == 0:
		return target.call(method_name)
	if counts.x == 1:
		var args_raw: Variant = info.get("args", [])
		var arg_cls: String = ""
		var arg_name: String = ""
		var arg_type: int = TYPE_NIL
		if args_raw is Array and (args_raw as Array).size() > 0:
			var a0: Variant = (args_raw as Array)[0]
			if a0 is Dictionary:
				arg_cls = str((a0 as Dictionary).get("class_name", ""))
				arg_name = str((a0 as Dictionary).get("name", "")).to_lower()
				arg_type = int((a0 as Dictionary).get("type", TYPE_NIL))
		if arg_cls == "Node" or arg_cls == "Node3D" or arg_name.contains("parent") or arg_name.contains("root"):
			return target.call(method_name, sandbox)
		if arg_type == TYPE_VECTOR3:
			return target.call(method_name, Vector3.ZERO)
		if arg_name.contains("mat"):
			var ml_obj: Object = _ew_load_material_library()
			return target.call(method_name, ml_obj)
	return null


func _ew_build_procgen_node(script_path: String, method_candidates: Array[StringName], sandbox: Node3D, explicit_args: Array = []) -> Node:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script

	# 1. Try static builder methods directly on the Script
	var static_m: StringName = _ew_find_first_static_method(scr, method_candidates)
	if static_m != &"":
		var ret: Variant = _ew_invoke_builder_target(scr, static_m, sandbox, explicit_args)
		var mounted: Node = _ew_mount_builder_result(ret, sandbox, script_path.get_file().get_basename())
		if mounted != null:
			return mounted

	# 2. Try instantiating the script and calling instance builder methods or _ready()
	if not scr.can_instantiate():
		return null
	var inst: Variant = scr.call(&"new")
	if inst == null or not (inst is Object):
		return null
	var inst_obj: Object = inst as Object

	var inst_m: StringName = _ew_find_first_method(inst_obj, method_candidates)
	if inst_m != &"":
		if inst_obj is Node and not (inst_obj as Node).is_inside_tree():
			sandbox.add_child(inst_obj as Node)
		var ret2: Variant = _ew_invoke_builder_target(inst_obj, inst_m, sandbox, explicit_args)
		var mounted2: Node = _ew_mount_builder_result(ret2, sandbox, script_path.get_file().get_basename())
		if mounted2 != null:
			if inst_obj is Node and inst_obj != mounted2 and not (inst_obj as Node).is_inside_tree():
				(inst_obj as Node).free()
			return mounted2
		if inst_obj is Node and has_mesh_geometry(inst_obj as Node):
			return inst_obj as Node

	# 3. Node subclass that builds geometry in _ready()
	if inst_obj is Node:
		var inst_node: Node = inst_obj as Node
		if not inst_node.is_inside_tree():
			sandbox.add_child(inst_node)
		if has_mesh_geometry(inst_node) or has_collision_shape(inst_node):
			return inst_node

	return null


func _ew_mount_builder_result(ret: Variant, sandbox: Node3D, fallback_name: String) -> Node:
	if ret == null:
		return null
	if ret is Node:
		var n: Node = ret as Node
		if not n.is_inside_tree():
			sandbox.add_child(n)
		return n
	if ret is Mesh:
		var wrapper: Node3D = Node3D.new()
		wrapper.name = fallback_name
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = ret as Mesh
		wrapper.add_child(mi)
		sandbox.add_child(wrapper)
		return wrapper
	return null


func _ew_build_campus_root(sandbox: Node3D) -> Node:
	var campus_methods: Array[StringName] = [
		&"build_campus",
		&"build_layout",
		&"generate_campus",
		&"generate",
		&"build",
	]
	var campus_node: Node = _ew_build_procgen_node("res://procgen/CampusLayoutGenerator.gd", campus_methods, sandbox)
	if campus_node != null and has_mesh_geometry(campus_node):
		return campus_node
	var world_node: Node = instantiate_scene("res://world/MainWorld.tscn", sandbox)
	if world_node != null and has_mesh_geometry(world_node):
		return world_node
	return campus_node


func _ew_raycast(sandbox: Node3D, from_pos: Vector3, to_pos: Vector3, mask: int, hit_from_inside: bool = false) -> Dictionary:
	var w3d: World3D = sandbox.get_world_3d()
	if w3d == null:
		return {}
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space_state == null:
		return {}
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pos, to_pos, mask)
	query.hit_from_inside = hit_from_inside
	return space_state.intersect_ray(query)


func _ew_extract_script_vec3_hint(script_path: String, expected_pos: Vector3, tol: float) -> Dictionary:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return {"found": false, "pos": Vector3.ZERO}
	var cmap: Dictionary = (res as Script).get_script_constant_map()
	for k: Variant in cmap.keys():
		var val: Variant = cmap[k]
		if val is Vector3:
			var v: Vector3 = val as Vector3
			if Vector2(v.x, v.z).distance_to(Vector2(expected_pos.x, expected_pos.z)) <= tol:
				return {"found": true, "pos": Vector3(v.x, 0.0, v.z)}
		elif val is Dictionary:
			var d: Dictionary = val as Dictionary
			for dv: Variant in d.values():
				if dv is Vector3:
					var vd: Vector3 = dv as Vector3
					if Vector2(vd.x, vd.z).distance_to(Vector2(expected_pos.x, expected_pos.z)) <= tol:
						return {"found": true, "pos": Vector3(vd.x, 0.0, vd.z)}
				elif dv is Dictionary:
					var sub: Dictionary = dv as Dictionary
					for sv: Variant in sub.values():
						if sv is Vector3:
							var vs: Vector3 = sv as Vector3
							if Vector2(vs.x, vs.z).distance_to(Vector2(expected_pos.x, expected_pos.z)) <= tol:
								return {"found": true, "pos": Vector3(vs.x, 0.0, vs.z)}
	return {"found": false, "pos": Vector3.ZERO}


func _ew_verify_landmark_canonical_coord(
	built_node: Node,
	script_path: String,
	tokens: Array[String],
	expected_pos: Vector3,
	tolerance_m: float,
	label: String
) -> void:
	var info: Dictionary = _ew_compute_mesh_world_aabb(built_node)
	var center: Vector3 = Vector3.ZERO
	if bool(info.get("valid", false)):
		var aabb: AABB = info["aabb"] as AABB
		center = aabb.get_center()
	elif built_node is Node3D:
		center = (built_node as Node3D).global_position

	var center_xz: Vector3 = Vector3(center.x, 0.0, center.z)
	var expected_xz: Vector3 = Vector3(expected_pos.x, 0.0, expected_pos.z)
	if center_xz.distance_to(expected_xz) <= tolerance_m:
		assert_vec3_approx(center_xz, expected_xz, tolerance_m, "%s world placement matches canonical coord" % label)
		return

	# If builder emits local-origin geometry (0,0,0), verify canonical world coordinate in builder constants or MainWorld.tscn
	var hint: Dictionary = _ew_extract_script_vec3_hint(script_path, expected_pos, tolerance_m)
	if bool(hint.get("found", false)):
		var hint_pos: Vector3 = hint["pos"] as Vector3
		assert_vec3_approx(hint_pos, expected_xz, tolerance_m, "%s canonical coord exposed by %s" % [label, script_path])
		return

	var world_sandbox_node: Node = instantiate_scene("res://world/MainWorld.tscn", get_test_sandbox())
	if world_sandbox_node != null:
		for tok: String in tokens:
			var found: Array[Node] = find_nodes_by_class_or_name(world_sandbox_node, tok)
			for cand: Node in found:
				var cinfo: Dictionary = _ew_compute_mesh_world_aabb(cand)
				if bool(cinfo.get("valid", false)):
					var caabb: AABB = cinfo["aabb"] as AABB
					var cc: Vector3 = Vector3(caabb.get_center().x, 0.0, caabb.get_center().z)
					if cc.distance_to(expected_xz) <= tolerance_m:
						assert_vec3_approx(cc, expected_xz, tolerance_m, "%s MainWorld placement matches canonical coord" % label)
						return
				elif cand is Node3D:
					var np: Vector3 = (cand as Node3D).global_position
					var np_xz: Vector3 = Vector3(np.x, 0.0, np.z)
					if np_xz.distance_to(expected_xz) <= tolerance_m:
						assert_vec3_approx(np_xz, expected_xz, tolerance_m, "%s MainWorld node placement matches canonical coord" % label)
						return

	fail("%s was not positioned near canonical coordinate %s (builder center=%s, tol=%.1fm)" % [
		label, str(expected_pos), str(center_xz), tolerance_m,
	])


func _ew_find_or_build_landmark_from_builders(
	lm_script_path: String,
	method_candidates: Array[StringName],
	tokens: Array[String],
	expected_pos: Vector3,
	sandbox: Node3D
) -> Node:
	var direct: Node = _ew_build_procgen_node(lm_script_path, method_candidates, sandbox)
	if direct != null and has_mesh_geometry(direct):
		return direct

	# Try aggregate builder on LandmarkBuilders.gd
	var all_methods: Array[StringName] = [&"build_all_landmarks", &"build_all", &"build_landmarks", &"build"]
	var aggregate: Node = _ew_build_procgen_node(lm_script_path, all_methods, sandbox)
	if aggregate != null:
		var matched: Node = _ew_find_best_landmark_node(aggregate, tokens, expected_pos)
		if matched != null:
			return matched

	# Try MainWorld.tscn if present
	var world_node: Node = instantiate_scene("res://world/MainWorld.tscn", sandbox)
	if world_node != null:
		var world_match: Node = _ew_find_best_landmark_node(world_node, tokens, expected_pos)
		if world_match != null:
			return world_match

	return null


func _ew_find_best_landmark_node(root: Node, tokens: Array[String], expected_pos: Vector3) -> Node:
	for tok: String in tokens:
		var candidates: Array[Node] = find_nodes_by_class_or_name(root, tok)
		for cand: Node in candidates:
			if has_mesh_geometry(cand) or has_collision_shape(cand):
				return cand
	# Proximity fallback among direct/nested Node3D landmark containers
	var best_node: Node = null
	var best_dist: float = 45.0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur != root and cur is Node3D and has_mesh_geometry(cur):
			var p: Vector3 = (cur as Node3D).global_position
			var d: float = Vector2(p.x, p.z).distance_to(Vector2(expected_pos.x, expected_pos.z))
			if d < best_dist:
				best_dist = d
				best_node = cur
		for ch: Node in cur.get_children():
			stack.append(ch)
	return best_node


# =============================================================================
# F01: Godot 4.6 Vulkan Forward+ & Jolt 120 Hz Stack (6 Tests)
# =============================================================================

func _t1_f01_01_project_forward_plus_jolt_120hz() -> void:
	if not assert_file_exists("res://project.godot", "project.godot must exist at project root"):
		return
	var proj_text: String = read_text_file("res://project.godot")
	assert_gt(float(proj_text.length()), 100.0, "project.godot must be non-empty")

	var app_name: String = str(ProjectSettings.get_setting("application/config/name", ""))
	assert_true(app_name.contains("Protocol: Boilermaker"), "application/config/name must identify Protocol: Boilermaker (got '%s')" % app_name)

	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	assert_eq(main_scene, "res://ui/TitleScreen.tscn", "Main scene must be res://ui/TitleScreen.tscn")

	var features_raw: Variant = ProjectSettings.get_setting("application/config/features", PackedStringArray())
	assert_has(features_raw, "4.6", "application/config/features must contain '4.6'")
	assert_has(features_raw, "Forward Plus", "application/config/features must contain 'Forward Plus'")

	var render_method: String = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", ""))
	assert_eq(render_method, "forward_plus", "Renderer must be Vulkan forward_plus")

	var phys_engine: String = str(ProjectSettings.get_setting("physics/3d/physics_engine", ""))
	assert_eq(phys_engine, "Jolt Physics", "3D physics engine must be 'Jolt Physics'")

	var tps: int = int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 0))
	assert_eq(tps, 120, "physics_ticks_per_second must be 120 Hz")

	var max_steps: int = int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 0))
	assert_eq(max_steps, 8, "max_physics_steps_per_frame must be 8")

	var dir_shadow: int = int(ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size", 0))
	assert_eq(dir_shadow, 8192, "Directional shadow atlas size must be 8192")

	var pos_shadow: int = int(ProjectSettings.get_setting("rendering/lights_and_shadows/positional_shadow/atlas_size", 0))
	assert_eq(pos_shadow, 8192, "Positional shadow atlas size must be 8192")

	var fog_size: int = int(ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_size", 0))
	assert_eq(fog_size, 128, "Volumetric fog volume_size must be 128")

	var fog_depth: int = int(ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_depth", 0))
	assert_eq(fog_depth, 128, "Volumetric fog volume_depth must be 128")


func _t1_f01_02_physics_layers_bitmasks_and_masks() -> void:
	var pl_res: Resource = load_res("res://core/PhysicsLayers.gd")
	if not assert_not_null(pl_res, "res://core/PhysicsLayers.gd must load"):
		return
	var pl_script: Script = pl_res as Script
	if not assert_not_null(pl_script, "res://core/PhysicsLayers.gd must be a Script"):
		return

	var consts: Dictionary = pl_script.get_script_constant_map()
	var expected_layers: Dictionary = {
		"WORLD_STATIC": 0x01,
		"PLAYER_BODY": 0x02,
		"VEHICLES": 0x04,
		"ENEMIES_NPCS": 0x08,
		"DYNAMIC_PROPS": 0x10,
		"PROJ_PLAYER": 0x20,
		"PROJ_ENEMY": 0x40,
		"INTERACT_HACK": 0x80,
	}
	for cname: String in expected_layers.keys():
		if assert_has(consts, cname, "PhysicsLayers.gd must define constant %s" % cname):
			assert_eq(int(consts[cname]), int(expected_layers[cname]), "PhysicsLayers.%s bitmask mismatch" % cname)

	var expected_masks: Array = [
		["PLAYER_BODY mask", ["MASK_PLAYER_BODY", "PLAYER_BODY_MASK", "MASK_PLAYER", "PLAYER_MASK"], 0x1D],
		["VEHICLES mask", ["MASK_VEHICLES", "VEHICLES_MASK", "MASK_VEHICLE", "VEHICLE_MASK"], 0x1F],
		["ENEMIES_NPCS mask", ["MASK_ENEMIES_NPCS", "ENEMIES_NPCS_MASK", "MASK_ENEMIES", "ENEMY_MASK"], 0x1F],
		["DYNAMIC_PROPS mask", ["MASK_DYNAMIC_PROPS", "DYNAMIC_PROPS_MASK", "MASK_PROPS"], 0x1F],
		["PROJ_PLAYER mask", ["MASK_PROJ_PLAYER", "PROJ_PLAYER_MASK", "PLAYER_PROJ_MASK"], 0x9D],
		["PROJ_ENEMY mask", ["MASK_PROJ_ENEMY", "PROJ_ENEMY_MASK", "ENEMY_PROJ_MASK"], 0x17],
		["INTERACT_HACK mask", ["MASK_INTERACT_HACK", "INTERACT_HACK_MASK", "INTERACT_MASK"], 0x06],
		["Cyber-Deck query mask", ["MASK_CYBERDECK_QUERY", "CYBERDECK_QUERY_MASK", "MASK_CYBER_DECK_QUERY", "CYBER_DECK_QUERY_MASK", "MASK_CYBERDECK", "MASK_HACK_QUERY"], 0x8C],
		["LOS occlusion query mask", ["MASK_LOS_OCCLUSION", "LOS_OCCLUSION_MASK", "MASK_LOS_QUERY", "LOS_QUERY_MASK", "MASK_LOS"], 0x07],
	]
	for entry_var: Variant in expected_masks:
		var entry: Array = entry_var as Array
		var label: String = str(entry[0])
		var keys_typed: Array[String] = []
		for k_var: Variant in (entry[1] as Array):
			keys_typed.append(str(k_var))
		var expected_val: int = int(entry[2])
		var lookup: Dictionary = _ew_lookup_int_const(consts, keys_typed)
		if assert_true(bool(lookup["found"]), "PhysicsLayers.gd must define %s (tried %s)" % [label, str(keys_typed)]):
			assert_eq(int(lookup["value"]), expected_val, "PhysicsLayers %s (%s) must equal 0x%X" % [label, str(lookup["key"]), expected_val])

	var layer_names: Array[String] = [
		"WORLD_STATIC",
		"PLAYER_BODY",
		"VEHICLES",
		"ENEMIES_NPCS",
		"DYNAMIC_PROPS",
		"PROJ_PLAYER",
		"PROJ_ENEMY",
		"INTERACT_HACK",
	]
	for i: int in range(layer_names.size()):
		var setting_key: String = "layer_names/3d_physics/layer_%d" % (i + 1)
		var actual_name: String = str(ProjectSettings.get_setting(setting_key, ""))
		assert_eq(actual_name, layer_names[i], "project.godot %s must equal '%s'" % [setting_key, layer_names[i]])

	# Verify core/Schemas.gd exposes canonical data schema classes
	var schemas_res: Resource = load_res("res://core/Schemas.gd")
	if assert_not_null(schemas_res, "res://core/Schemas.gd must load") and schemas_res is Script:
		var sc_consts: Dictionary = (schemas_res as Script).get_script_constant_map()
		for spec_name: String in ["BuildingSpec", "VehicleSpec", "WeaponSpec", "MissionStepSpec", "AdvisorCueSpec"]:
			assert_has(sc_consts, spec_name, "core/Schemas.gd must expose %s" % spec_name)


func _t1_f01_03_input_map_canonical_actions() -> void:
	var ib_res: Resource = load_res("res://core/InputBootstrap.gd")
	if not assert_not_null(ib_res, "res://core/InputBootstrap.gd must load"):
		return
	var ib_script: Script = ib_res as Script
	if assert_not_null(ib_script, "res://core/InputBootstrap.gd must be a Script"):
		var boot_candidates: Array[StringName] = [
			&"ensure_actions",
			&"ensure_input_map",
			&"bootstrap",
			&"setup_input_map",
			&"register_actions",
			&"init",
		]
		var static_boot: StringName = _ew_find_first_static_method(ib_script, boot_candidates)
		if static_boot != &"":
			ib_script.call(static_boot)
		elif ib_script.can_instantiate():
			var ib_inst: Variant = ib_script.call(&"new")
			if ib_inst is Object:
				var inst_boot: StringName = _ew_find_first_method(ib_inst as Object, boot_candidates)
				if inst_boot != &"":
					(ib_inst as Object).call(inst_boot)
				if ib_inst is Node:
					(ib_inst as Node).free()

	var required_actions: Array[StringName] = [
		&"move_forward",
		&"move_back",
		&"move_left",
		&"move_right",
		&"jump",
		&"sprint",
		&"crouch",
		&"lean_left",
		&"lean_right",
		&"fire_primary",
		&"fire_secondary",
		&"reload",
		&"weapon_1",
		&"weapon_2",
		&"weapon_3",
		&"weapon_4",
		&"throw_grenade",
		&"toggle_grenade",
		&"hack_visor",
		&"hack_execute",
		&"hack_cycle",
		&"interact",
		&"vehicle_enter_exit",
		&"vehicle_camera_toggle",
		&"vehicle_horn",
		&"map_toggle",
		&"radio_toggle",
		&"advisor_consult",
		&"pause_menu",
		&"graphics_menu",
	]
	for act: StringName in required_actions:
		if assert_true(InputMap.has_action(act), "InputMap must define canonical action '%s'" % String(act)):
			var evs: Array[InputEvent] = InputMap.action_get_events(act)
			assert_gt(float(evs.size()), 0.0, "InputMap action '%s' must have at least 1 event binding" % String(act))

	# Verify canonical key assignments & zero Q/E lean conflicts
	assert_true(_ew_action_has_key(&"hack_execute", KEY_Q), "hack_execute must be bound to KEY_Q")
	assert_true(_ew_action_has_key(&"interact", KEY_E), "interact must be bound to KEY_E")
	assert_true(_ew_action_has_key(&"toggle_grenade", KEY_X), "toggle_grenade must be bound to KEY_X")
	assert_true(_ew_action_has_key(&"vehicle_camera_toggle", KEY_V), "vehicle_camera_toggle must be bound to KEY_V")
	assert_true(_ew_action_has_key(&"advisor_consult", KEY_K), "advisor_consult must be bound to KEY_K")

	assert_false(_ew_action_has_key(&"lean_left", KEY_Q), "lean_left MUST NOT claim KEY_Q (reserved for hack_execute)")
	assert_false(_ew_action_has_key(&"lean_left", KEY_E), "lean_left MUST NOT claim KEY_E (reserved for interact)")
	assert_false(_ew_action_has_key(&"lean_right", KEY_Q), "lean_right MUST NOT claim KEY_Q (reserved for hack_execute)")
	assert_false(_ew_action_has_key(&"lean_right", KEY_E), "lean_right MUST NOT claim KEY_E (reserved for interact)")


func _t1_f01_04_shader_globals_registered() -> void:
	var proj_text: String = read_text_file("res://project.godot")
	assert_true(proj_text.contains("[shader_globals]"), "project.godot must declare [shader_globals] section")

	var rs_globals: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	var required_names: Array[String] = [
		"global_rain_wetness",
		"global_corruption_pulse",
		"global_panopticon_origin",
		"global_emp_wave",
	]
	for gname: String in required_names:
		assert_has(rs_globals, gname, "RenderingServer global_shader_parameter_get_list() must contain '%s'" % gname)

	# 1. global_rain_wetness (float, 0.65)
	var rain_cfg: Variant = ProjectSettings.get_setting("shader_globals/global_rain_wetness", null)
	if assert_true(rain_cfg is Dictionary, "ProjectSettings shader_globals/global_rain_wetness must be a Dictionary"):
		var d: Dictionary = rain_cfg as Dictionary
		assert_eq(str(d.get("type", "")), "float", "global_rain_wetness type must be 'float'")
		assert_approx(float(d.get("value", -1.0)), 0.65, 0.01, "global_rain_wetness default must be 0.65")

	# 2. global_corruption_pulse (float, 0.0)
	var corr_cfg: Variant = ProjectSettings.get_setting("shader_globals/global_corruption_pulse", null)
	if assert_true(corr_cfg is Dictionary, "ProjectSettings shader_globals/global_corruption_pulse must be a Dictionary"):
		var d2: Dictionary = corr_cfg as Dictionary
		assert_eq(str(d2.get("type", "")), "float", "global_corruption_pulse type must be 'float'")
		assert_approx(float(d2.get("value", -1.0)), 0.0, 0.01, "global_corruption_pulse default must be 0.0")

	# 3. global_panopticon_origin (vec3, Vector3(0, 52, 0))
	var pano_cfg: Variant = ProjectSettings.get_setting("shader_globals/global_panopticon_origin", null)
	if assert_true(pano_cfg is Dictionary, "ProjectSettings shader_globals/global_panopticon_origin must be a Dictionary"):
		var d3: Dictionary = pano_cfg as Dictionary
		assert_eq(str(d3.get("type", "")), "vec3", "global_panopticon_origin type must be 'vec3'")
		var pval: Variant = d3.get("value", null)
		if assert_true(pval is Vector3, "global_panopticon_origin value must be Vector3"):
			assert_vec3_approx(pval as Vector3, Vector3(0.0, 52.0, 0.0), 0.05, "global_panopticon_origin default must be (0, 52, 0)")

	# 4. global_emp_wave (vec4, Vector4(0, 0, 0, -1))
	var emp_cfg: Variant = ProjectSettings.get_setting("shader_globals/global_emp_wave", null)
	if assert_true(emp_cfg is Dictionary, "ProjectSettings shader_globals/global_emp_wave must be a Dictionary"):
		var d4: Dictionary = emp_cfg as Dictionary
		assert_eq(str(d4.get("type", "")), "vec4", "global_emp_wave type must be 'vec4'")
		var eval: Variant = d4.get("value", null)
		if assert_true(eval is Vector4, "global_emp_wave value must be Vector4"):
			var v4: Vector4 = eval as Vector4
			assert_vec3_approx(Vector3(v4.x, v4.y, v4.z), Vector3.ZERO, 0.05, "global_emp_wave xyz default must be (0, 0, 0)")
			assert_approx(v4.w, -1.0, 0.05, "global_emp_wave w default must be -1.0 (inactive)")


func _t1_f01_05_nine_autoloads_order_and_eventbus() -> void:
	var proj_text: String = read_text_file("res://project.godot")
	var auto_section_idx: int = proj_text.find("[autoload]")
	assert_ge(float(auto_section_idx), 0.0, "project.godot must contain [autoload] section")

	var prev_pos: int = auto_section_idx
	var prev_tree_idx: int = -1
	for name_str: String in _AUTOLOAD_ORDER:
		var entry_pattern: String = "%s=\"*res://autoload/%s.gd\"" % [name_str, name_str]
		var entry_pos: int = proj_text.find(entry_pattern, auto_section_idx)
		if entry_pos < 0:
			entry_pos = proj_text.find("%s=" % name_str, auto_section_idx)
		assert_gt(float(entry_pos), float(prev_pos), "Autoload '%s' must appear in canonical order inside [autoload]" % name_str)
		if entry_pos > prev_pos:
			prev_pos = entry_pos

		var node: Node = get_autoload(StringName(name_str))
		if assert_not_null(node, "Autoload '%s' must be active in /root" % name_str):
			var idx: int = node.get_index()
			assert_gt(float(idx), float(prev_tree_idx), "Autoload '%s' SceneTree init order must follow previous autoload" % name_str)
			prev_tree_idx = idx

	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(bus, "EventBus autoload must be loaded"):
		return

	var sig_arg_counts: Dictionary = {}
	for sig_dict: Dictionary in bus.get_signal_list():
		var sname: String = str(sig_dict.get("name", ""))
		var sargs: Variant = sig_dict.get("args", [])
		sig_arg_counts[sname] = (sargs as Array).size() if sargs is Array else 0

	for sig_name: String in _EVENTBUS_SIGNALS.keys():
		var expected_argc: int = int(_EVENTBUS_SIGNALS[sig_name])
		if assert_true(bus.has_signal(StringName(sig_name)), "EventBus must define frozen signal '%s'" % sig_name):
			assert_eq(int(sig_arg_counts.get(sig_name, -1)), expected_argc, "EventBus signal '%s' parameter count mismatch" % sig_name)


func _t1_f01_06_six_audio_buses_routing() -> void:
	assert_file_exists("res://default_bus_layout.tres", "default_bus_layout.tres must exist")

	var expected_buses: Array[String] = [
		"Master",
		"SFX_World",
		"Vehicles",
		"Music_Synthwave",
		"Voice_Aurelius",
		"Voice_Advisor",
	]
	for bname: String in expected_buses:
		var idx: int = AudioServer.get_bus_index(bname)
		assert_ge(float(idx), 0.0, "Audio bus '%s' must be registered in AudioServer" % bname)
		if idx >= 0 and bname != "Master":
			var send_target: String = str(AudioServer.get_bus_send(idx))
			assert_eq(send_target, "Master", "Audio bus '%s' must route to 'Master'" % bname)

	# Master must include Compressor and Limiter
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0:
		var has_comp: bool = false
		var has_lim: bool = false
		for i: int in range(AudioServer.get_bus_effect_count(master_idx)):
			var fx: AudioEffect = AudioServer.get_bus_effect(master_idx, i)
			if fx is AudioEffectCompressor:
				has_comp = true
			elif fx is AudioEffectLimiter:
				has_lim = true
		assert_true(has_comp, "Master bus must have an AudioEffectCompressor")
		assert_true(has_lim, "Master bus must have an AudioEffectLimiter")

	# Voice_Aurelius must have PA robotic effect(s)
	var aur_idx: int = AudioServer.get_bus_index("Voice_Aurelius")
	if aur_idx >= 0:
		var has_pa_fx: bool = false
		for i: int in range(AudioServer.get_bus_effect_count(aur_idx)):
			var fx: AudioEffect = AudioServer.get_bus_effect(aur_idx, i)
			if fx is AudioEffectChorus or fx is AudioEffectDelay or fx is AudioEffectBandPassFilter:
				has_pa_fx = true
		assert_true(has_pa_fx, "Voice_Aurelius bus must have PA robotic effect (Chorus/Delay/BandPass)")

	# Voice_Advisor MUST be clean (no robotic chorus, bandpass, or distortion)
	var adv_idx: int = AudioServer.get_bus_index("Voice_Advisor")
	if adv_idx >= 0:
		var has_forbidden_fx: bool = false
		for i: int in range(AudioServer.get_bus_effect_count(adv_idx)):
			var fx: AudioEffect = AudioServer.get_bus_effect(adv_idx, i)
			if fx is AudioEffectChorus or fx is AudioEffectBandPassFilter or fx is AudioEffectDistortion:
				has_forbidden_fx = true
		assert_false(has_forbidden_fx, "Voice_Advisor bus must NOT contain robotic Chorus, BandPassFilter, or Distortion")


# =============================================================================
# F02: Runtime Graphics Preset Switcher (5 Tests)
# =============================================================================

func _ew_call_adapter_detector(mgr: Node, method_name: StringName, arg_type: int, adapter_str: String) -> StringName:
	var arg_val: Variant = adapter_str
	if arg_type == TYPE_STRING_NAME:
		arg_val = StringName(adapter_str)
	return _ew_preset_variant_to_name(mgr, mgr.call(method_name, arg_val))


func _t1_f02_01_graphics_manager_valid_default() -> void:
	var mgr: Node = get_autoload(&"GraphicsPresetManager")
	if not assert_not_null(mgr, "GraphicsPresetManager autoload must be active"):
		return
	var active: StringName = _ew_get_active_preset(mgr)
	assert_has(_VALID_PRESETS, active, "GraphicsPresetManager default active preset '%s' must be one of RTX_ULTRA/HIGH/LAPTOP" % String(active))

	var switch_m: StringName = _ew_find_first_method(mgr, [&"apply_preset_by_name", &"apply_preset", &"set_preset", &"switch_preset"])
	assert_ne(switch_m, &"", "GraphicsPresetManager must expose apply_preset_by_name/apply_preset/set_preset/switch_preset")


func _t1_f02_02_gpu_adapter_auto_detect() -> void:
	var mgr: Node = get_autoload(&"GraphicsPresetManager")
	if not assert_not_null(mgr, "GraphicsPresetManager autoload must be active"):
		return

	var detect_candidates: Array[StringName] = [
		&"detect_preset_for_adapter",
		&"recommend_preset_for_gpu",
		&"detect_preset_for_gpu",
		&"choose_preset_for_adapter",
		&"classify_gpu_adapter",
		&"classify_adapter",
		&"auto_detect_preset",
		&"detect_recommended_preset",
	]
	var param_method: StringName = &""
	var param_arg_type: int = TYPE_NIL
	var zero_arg_method: StringName = &""
	for cand: StringName in detect_candidates:
		if mgr.has_method(cand):
			var info: Dictionary = _ew_get_method_info(mgr, cand)
			var counts: Vector2i = _ew_method_arg_counts(info)
			if counts.y >= 1:
				var args_raw: Variant = info.get("args", [])
				var a0_type: int = TYPE_NIL
				if args_raw is Array and (args_raw as Array).size() > 0 and (args_raw as Array)[0] is Dictionary:
					a0_type = int(((args_raw as Array)[0] as Dictionary).get("type", TYPE_NIL))
				if a0_type == TYPE_NIL or a0_type == TYPE_STRING or a0_type == TYPE_STRING_NAME:
					param_method = cand
					param_arg_type = a0_type
					break
			if counts.x == 0 and zero_arg_method == &"":
				zero_arg_method = cand

	var orig_adapter: Variant = mgr.get(&"detected_adapter_name")
	if param_method != &"":
		var p_ultra: StringName = _ew_call_adapter_detector(mgr, param_method, param_arg_type, "NVIDIA GeForce RTX 3070 Ti")
		assert_eq(p_ultra, &"RTX_ULTRA", "RTX 3070 Ti must auto-detect to RTX_ULTRA")

		var p_high: StringName = _ew_call_adapter_detector(mgr, param_method, param_arg_type, "NVIDIA GeForce GTX 1660")
		assert_eq(p_high, &"HIGH", "Mid-range desktop GPU (GTX 1660) must auto-detect to HIGH")

		var p_rtx3060: StringName = _ew_call_adapter_detector(mgr, param_method, param_arg_type, "NVIDIA GeForce RTX 3060")
		assert_has(_VALID_PRESETS, p_rtx3060, "RTX 3060 must map to a valid canonical preset")

		var p_laptop: StringName = _ew_call_adapter_detector(mgr, param_method, param_arg_type, "Intel(R) Arc(TM) 140V GPU")
		assert_eq(p_laptop, &"LAPTOP", "Intel Arc 140V iGPU must auto-detect to LAPTOP")

		var p_headless: StringName = _ew_call_adapter_detector(mgr, param_method, param_arg_type, "")
		assert_has(_VALID_PRESETS, p_headless, "Empty/headless Dummy adapter must safely map to a valid canonical preset")
	elif zero_arg_method != &"":
		var p_auto: StringName = _ew_preset_variant_to_name(mgr, mgr.call(zero_arg_method))
		assert_has(_VALID_PRESETS, p_auto, "%s() must return a valid canonical preset in headless mode (got '%s')" % [String(zero_arg_method), String(p_auto)])
		fail("GraphicsPresetManager exposes only 0-arg %s(); missing adapter-string GPU classifier (detect_preset_for_adapter / recommend_preset_for_gpu / detect_recommended_preset(adapter))" % String(zero_arg_method))
	else:
		fail("GraphicsPresetManager must expose GPU adapter auto-detection method (e.g., detect_preset_for_adapter / detect_recommended_preset / auto_detect_preset)")

	if orig_adapter is String:
		mgr.set(&"detected_adapter_name", orig_adapter)


func _t1_f02_03_switch_rtx_ultra_env_and_signal() -> void:
	var mgr: Node = get_autoload(&"GraphicsPresetManager")
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(mgr, "GraphicsPresetManager required") or not assert_not_null(bus, "EventBus required"):
		return
	if not assert_true(bus.has_signal(&"graphics_preset_changed"), "EventBus must define graphics_preset_changed"):
		return

	var orig_preset: StringName = _ew_get_active_preset(mgr)
	var gs: Node = get_autoload(&"GameState")
	var orig_gs_preset: Variant = gs.get(&"graphics_preset") if gs != null else null
	var sandbox: Node3D = get_test_sandbox()
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	we.environment = env
	sandbox.add_child(we)

	# Ensure transition from a distinct preset so signal must fire
	if orig_preset == &"RTX_ULTRA":
		_ew_apply_preset_on_world_env(mgr, &"LAPTOP", we)
		await step_frames(1)

	var cap: Dictionary = capture_signal(bus, &"graphics_preset_changed")
	var switched: bool = _ew_apply_preset_on_world_env(mgr, &"RTX_ULTRA", we)
	await step_frames(1)

	var sig_count: int = int(cap.get("count", 0))
	var last_args_raw: Variant = cap.get("last_args", [])
	_ew_disconnect_capture(cap)

	assert_true(switched, "GraphicsPresetManager must support switching to RTX_ULTRA")
	assert_ge(float(sig_count), 1.0, "Switching to RTX_ULTRA must emit EventBus.graphics_preset_changed")
	if last_args_raw is Array and (last_args_raw as Array).size() >= 1:
		assert_eq(StringName(str((last_args_raw as Array)[0])), &"RTX_ULTRA", "graphics_preset_changed arg must be RTX_ULTRA")

	assert_eq(_ew_get_active_preset(mgr), &"RTX_ULTRA", "Active preset must report RTX_ULTRA")
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "RTX_ULTRA must use AgX tonemapper")
	assert_true(env.sdfgi_enabled, "RTX_ULTRA must enable SDFGI")
	assert_eq(env.sdfgi_cascades, 6, "RTX_ULTRA must configure 6 SDFGI cascades")
	assert_true(env.volumetric_fog_enabled, "RTX_ULTRA must enable volumetric fog")
	assert_true(env.ssr_enabled, "RTX_ULTRA must enable Hi-Z Temporal SSR")
	assert_true(env.ssao_enabled, "RTX_ULTRA must enable SSAO")
	assert_true(env.ssil_enabled, "RTX_ULTRA must enable SSIL")
	assert_true(env.glow_enabled, "RTX_ULTRA must enable HDR glow")

	_ew_restore_preset(mgr, orig_preset, orig_gs_preset)


func _t1_f02_04_switch_high_env_and_signal() -> void:
	var mgr: Node = get_autoload(&"GraphicsPresetManager")
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(mgr, "GraphicsPresetManager required") or not assert_not_null(bus, "EventBus required"):
		return
	if not assert_true(bus.has_signal(&"graphics_preset_changed"), "EventBus must define graphics_preset_changed"):
		return

	var orig_preset: StringName = _ew_get_active_preset(mgr)
	var gs: Node = get_autoload(&"GameState")
	var orig_gs_preset: Variant = gs.get(&"graphics_preset") if gs != null else null
	var sandbox: Node3D = get_test_sandbox()
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	we.environment = env
	sandbox.add_child(we)

	if orig_preset == &"HIGH":
		_ew_apply_preset_on_world_env(mgr, &"LAPTOP", we)
		await step_frames(1)

	var cap: Dictionary = capture_signal(bus, &"graphics_preset_changed")
	var switched: bool = _ew_apply_preset_on_world_env(mgr, &"HIGH", we)
	await step_frames(1)

	var sig_count: int = int(cap.get("count", 0))
	var last_args_raw: Variant = cap.get("last_args", [])
	_ew_disconnect_capture(cap)

	assert_true(switched, "GraphicsPresetManager must support switching to HIGH")
	assert_ge(float(sig_count), 1.0, "Switching to HIGH must emit EventBus.graphics_preset_changed")
	if last_args_raw is Array and (last_args_raw as Array).size() >= 1:
		assert_eq(StringName(str((last_args_raw as Array)[0])), &"HIGH", "graphics_preset_changed arg must be HIGH")

	assert_eq(_ew_get_active_preset(mgr), &"HIGH", "Active preset must report HIGH")
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "HIGH must use AgX tonemapper")
	assert_true(env.sdfgi_enabled, "HIGH must enable SDFGI")
	assert_eq(env.sdfgi_cascades, 4, "HIGH must configure 4 SDFGI cascades")
	assert_true(env.volumetric_fog_enabled, "HIGH must enable volumetric fog")
	assert_true(env.ssr_enabled, "HIGH must enable SSR")
	assert_true(env.ssao_enabled, "HIGH must enable SSAO")
	assert_false(env.ssil_enabled, "HIGH must disable SSIL")

	_ew_restore_preset(mgr, orig_preset, orig_gs_preset)


func _t1_f02_05_switch_laptop_env_and_signal() -> void:
	var mgr: Node = get_autoload(&"GraphicsPresetManager")
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(mgr, "GraphicsPresetManager required") or not assert_not_null(bus, "EventBus required"):
		return
	if not assert_true(bus.has_signal(&"graphics_preset_changed"), "EventBus must define graphics_preset_changed"):
		return

	var orig_preset: StringName = _ew_get_active_preset(mgr)
	var gs: Node = get_autoload(&"GameState")
	var orig_gs_preset: Variant = gs.get(&"graphics_preset") if gs != null else null
	var sandbox: Node3D = get_test_sandbox()
	var we: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	we.environment = env
	sandbox.add_child(we)

	if orig_preset == &"LAPTOP":
		_ew_apply_preset_on_world_env(mgr, &"HIGH", we)
		await step_frames(1)

	var cap: Dictionary = capture_signal(bus, &"graphics_preset_changed")
	var switched: bool = _ew_apply_preset_on_world_env(mgr, &"LAPTOP", we)
	await step_frames(1)

	var sig_count: int = int(cap.get("count", 0))
	var last_args_raw: Variant = cap.get("last_args", [])
	_ew_disconnect_capture(cap)

	assert_true(switched, "GraphicsPresetManager must support switching to LAPTOP")
	assert_ge(float(sig_count), 1.0, "Switching to LAPTOP must emit EventBus.graphics_preset_changed")
	if last_args_raw is Array and (last_args_raw as Array).size() >= 1:
		assert_eq(StringName(str((last_args_raw as Array)[0])), &"LAPTOP", "graphics_preset_changed arg must be LAPTOP")

	assert_eq(_ew_get_active_preset(mgr), &"LAPTOP", "Active preset must report LAPTOP")
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "LAPTOP must keep AgX tonemapper")
	assert_false(env.sdfgi_enabled, "LAPTOP must disable SDFGI")
	assert_false(env.volumetric_fog_enabled, "LAPTOP must disable Froxel volumetric fog")
	assert_false(env.ssr_enabled, "LAPTOP must disable SSR")
	assert_true(env.fog_enabled, "LAPTOP must enable analytical aerial fog fallback")
	assert_true(env.ssao_enabled, "LAPTOP must enable fast SSAO")
	assert_false(env.ssil_enabled, "LAPTOP must disable SSIL")

	_ew_restore_preset(mgr, orig_preset, orig_gs_preset)


# =============================================================================
# F03: Hybrid Procedural + .glb Asset Registry (5 Tests)
# =============================================================================

func _t1_f03_01_asset_registry_contract_and_readme() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload must be active"):
		return
	assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry must expose instantiate_visual(asset_id, fallback_builder)")

	var readme_path: String = "res://assets/models/README_ASSET_CONVENTIONS.md"
	if assert_file_exists(readme_path, "README_ASSET_CONVENTIONS.md must exist in res://assets/models/"):
		var text: String = read_text_file(readme_path)
		assert_gt(float(text.length()), 40.0, "README_ASSET_CONVENTIONS.md must be non-empty")
		assert_true(text.contains("Socket_"), "README_ASSET_CONVENTIONS.md must document Socket_* naming convention")
		assert_true(text.to_lower().contains(".glb"), "README_ASSET_CONVENTIONS.md must document .glb drop-in override pipeline")


func _t1_f03_02_procedural_fallback_arraymesh() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload required"):
		return
	if not assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry missing instantiate_visual"):
		return

	var asset_id: StringName = &"t1_test_fallback_box_f03"
	_ew_unregister_asset(reg, asset_id)

	var fallback_cb: Callable = func() -> Node3D:
		return _ew_build_surface_box_visual(false)

	var out_var: Variant = reg.call(&"instantiate_visual", asset_id, fallback_cb)
	if not assert_true(out_var is Node3D, "instantiate_visual must return a Node3D on procedural fallback"):
		_ew_unregister_asset(reg, asset_id)
		return
	var vis: Node3D = out_var as Node3D
	if not vis.is_inside_tree():
		get_test_sandbox().add_child(vis)

	assert_true(has_mesh_geometry(vis), "Procedural fallback Node3D must contain valid MeshInstance3D geometry")
	var meshes: Array[MeshInstance3D] = _ew_collect_mesh_instances(vis)
	assert_gt(float(meshes.size()), 0.0, "Procedural fallback must contain >= 1 MeshInstance3D")
	if not meshes.is_empty():
		assert_true(meshes[0].mesh is ArrayMesh, "Procedural fallback mesh must be an ArrayMesh")
		assert_gt(float(meshes[0].mesh.get_surface_count()), 0.0, "ArrayMesh must have >= 1 surface")

	_ew_unregister_asset(reg, asset_id)


func _t1_f03_03_mesh_caching_across_calls() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload required"):
		return
	if not assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry missing instantiate_visual"):
		return

	var tracker: Dictionary = {"calls": 0}
	var fallback_cb: Callable = func() -> Node3D:
		tracker["calls"] = int(tracker["calls"]) + 1
		return _ew_build_surface_box_visual(false)

	var asset_id: StringName = &"t1_cached_asset_f03_probe"
	_ew_unregister_asset(reg, asset_id)

	var out_a_var: Variant = reg.call(&"instantiate_visual", asset_id, fallback_cb)
	var out_b_var: Variant = reg.call(&"instantiate_visual", asset_id, fallback_cb)

	var sandbox: Node3D = get_test_sandbox()
	if out_a_var is Node3D and not (out_a_var as Node3D).is_inside_tree():
		sandbox.add_child(out_a_var as Node3D)
	if out_b_var is Node3D and not (out_b_var as Node3D).is_inside_tree():
		sandbox.add_child(out_b_var as Node3D)

	if not assert_true(out_a_var is Node3D, "First instantiate_visual call must return Node3D"):
		_ew_unregister_asset(reg, asset_id)
		return
	if not assert_true(out_b_var is Node3D, "Second instantiate_visual call must return Node3D"):
		_ew_unregister_asset(reg, asset_id)
		return

	var node_a: Node3D = out_a_var as Node3D
	var node_b: Node3D = out_b_var as Node3D

	assert_ne(node_a, node_b, "Repeated instantiate_visual calls must return distinct Node3D instances")
	assert_true(has_mesh_geometry(node_a), "First instantiated visual must have geometry")
	assert_true(has_mesh_geometry(node_b), "Second instantiated visual must have geometry")

	var meshes_a: Array[MeshInstance3D] = _ew_collect_mesh_instances(node_a)
	var meshes_b: Array[MeshInstance3D] = _ew_collect_mesh_instances(node_b)
	var shares_mesh_resource: bool = (
		not meshes_a.is_empty()
		and not meshes_b.is_empty()
		and meshes_a[0].mesh == meshes_b[0].mesh
	)
	var built_once: bool = int(tracker["calls"]) == 1
	var cache_reported: bool = false
	var has_cache_m: StringName = _ew_find_first_method(reg, [&"has_cached", &"is_cached", &"has_cached_asset"])
	if has_cache_m != &"":
		cache_reported = bool(reg.call(has_cache_m, asset_id))
	if not cache_reported:
		var size_m: StringName = _ew_find_first_method(reg, [&"get_cache_size", &"get_cached_count"])
		if size_m != &"":
			cache_reported = int(reg.call(size_m)) > 0

	assert_true(
		shares_mesh_resource or built_once or cache_reported,
		"AssetRegistry must cache procedural visuals across calls (fallback calls=%d, shared_mesh=%s, cache_reported=%s)" % [
			int(tracker["calls"]),
			str(shares_mesh_resource),
			str(cache_reported),
		]
	)

	_ew_unregister_asset(reg, asset_id)


func _t1_f03_04_socket_marker3d_preservation() -> void:
	var reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(reg, "AssetRegistry autoload required"):
		return
	if not assert_true(reg.has_method(&"instantiate_visual"), "AssetRegistry missing instantiate_visual"):
		return

	var tracker: Dictionary = {"calls": 0}
	var fallback_cb: Callable = func() -> Node3D:
		tracker["calls"] = int(tracker["calls"]) + 1
		return _ew_build_surface_box_visual(true)

	var asset_id: StringName = &"t1_socket_preserve_probe_f03"
	_ew_unregister_asset(reg, asset_id)

	var first_var: Variant = reg.call(&"instantiate_visual", asset_id, fallback_cb)
	var second_var: Variant = reg.call(&"instantiate_visual", asset_id, fallback_cb)

	var sandbox: Node3D = get_test_sandbox()
	if first_var is Node3D and not (first_var as Node3D).is_inside_tree():
		sandbox.add_child(first_var as Node3D)
	if second_var is Node3D and not (second_var as Node3D).is_inside_tree():
		sandbox.add_child(second_var as Node3D)

	if not assert_true(first_var is Node3D, "First socket visual must be Node3D"):
		_ew_unregister_asset(reg, asset_id)
		return
	if not assert_true(second_var is Node3D, "Second (cached) socket visual must be Node3D"):
		_ew_unregister_asset(reg, asset_id)
		return

	var n1: Node3D = first_var as Node3D
	var n2: Node3D = second_var as Node3D

	assert_ne(n1, n2, "Repeated instantiate_visual calls with sockets must return distinct Node3D instances")

	var meshes_1: Array[MeshInstance3D] = _ew_collect_mesh_instances(n1)
	var meshes_2: Array[MeshInstance3D] = _ew_collect_mesh_instances(n2)
	var shares_mesh_resource: bool = (
		not meshes_1.is_empty()
		and not meshes_2.is_empty()
		and meshes_1[0].mesh == meshes_2[0].mesh
	)
	var built_once: bool = int(tracker["calls"]) == 1
	assert_true(
		built_once or shares_mesh_resource,
		"Socket preservation must survive actual caching/duplication rather than uncached pass-through rebuild (fallback calls=%d, shared_mesh=%s)" % [
			int(tracker["calls"]),
			str(shares_mesh_resource),
		]
	)

	var sockets: Array[Node] = find_nodes_by_class_or_name(n2, "Socket_")
	assert_ge(float(sockets.size()), 2.0, "Instantiated visual must preserve >= 2 Socket_* Marker3D children")

	var found_muzzle: Marker3D = null
	var found_cockpit: Marker3D = null
	for s: Node in sockets:
		if s is Marker3D:
			var m3d: Marker3D = s as Marker3D
			assert_true(m3d.transform.origin.is_finite(), "Socket '%s' transform.origin must be finite" % m3d.name)
			if m3d.name == "Socket_Muzzle":
				found_muzzle = m3d
			elif m3d.name == "Socket_CockpitCam":
				found_cockpit = m3d

	if assert_not_null(found_muzzle, "Socket_Muzzle Marker3D must be preserved after caching"):
		assert_vec3_approx(found_muzzle.position, Vector3(0.0, 0.45, -0.80), 0.01, "Socket_Muzzle local offset must match")
	if assert_not_null(found_cockpit, "Socket_CockpitCam Marker3D must be preserved after caching"):
		assert_vec3_approx(found_cockpit.position, Vector3(0.0, 1.25, 0.20), 0.01, "Socket_CockpitCam local offset must match")

	if reg.has_method(&"get_socket"):
		var gs_muzzle_var: Variant = reg.call(&"get_socket", n2, &"Socket_Muzzle")
		if assert_true(gs_muzzle_var is Marker3D, "AssetRegistry.get_socket(n2, &'Socket_Muzzle') must return Marker3D"):
			var gs_muzzle: Marker3D = gs_muzzle_var as Marker3D
			assert_vec3_approx(gs_muzzle.position, Vector3(0.0, 0.45, -0.80), 0.01, "AssetRegistry.get_socket Socket_Muzzle offset must match")
		var gs_cockpit_var: Variant = reg.call(&"get_socket", n2, &"Socket_CockpitCam")
		if assert_true(gs_cockpit_var is Marker3D, "AssetRegistry.get_socket(n2, &'Socket_CockpitCam') must return Marker3D"):
			var gs_cockpit: Marker3D = gs_cockpit_var as Marker3D
			assert_vec3_approx(gs_cockpit.position, Vector3(0.0, 1.25, 0.20), 0.01, "AssetRegistry.get_socket Socket_CockpitCam offset must match")

	_ew_unregister_asset(reg, asset_id)


func _t1_f03_05_vertex_color_channels_encoded() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var candidate_builders: Array = [
		["res://procgen/BellTowerBuilder.gd", [&"build_bell_tower", &"build", &"generate"], []],
		["res://procgen/WalcBuilder.gd", [&"build_walc", &"build", &"generate"], []],
		["res://procgen/HovdeHallBuilder.gd", [&"build_hovde_hall", &"build", &"generate"], []],
		["res://procgen/VehicleMeshBuilder.gd", [&"build_vehicle", &"build_boilermaker_special", &"build_interceptor", &"build_hover_micro", &"build"], [&"veh_boilermaker_special"]],
		["res://procgen/RobotMeshBuilder.gd", [&"build_star_stalker", &"build_pete_omega", &"build_robot"], []],
		["res://procgen/ArchPrimitives.gd", [&"build_column", &"build_fluted_column", &"create_fluted_column", &"build_arch"], []],
	]

	var built_node: Node = null
	var built_source: String = ""
	for entry_var: Variant in candidate_builders:
		var entry: Array = entry_var as Array
		var path: String = str(entry[0])
		var methods: Array[StringName] = []
		for m_var: Variant in (entry[1] as Array):
			methods.append(StringName(str(m_var)))
		var explicit_args: Array = (entry[2] as Array) if entry.size() >= 3 and entry[2] is Array else []
		var cand: Node = _ew_build_procgen_node(path, methods, sandbox, explicit_args)
		if cand != null and has_mesh_geometry(cand):
			built_node = cand
			built_source = path
			break

	if not assert_not_null(built_node, "At least one real procgen builder (BellTower/Walc/Hovde/VehicleMesh/RobotMesh/ArchPrimitives) must produce an ArrayMesh"):
		return

	var meshes: Array[MeshInstance3D] = _ew_collect_mesh_instances(built_node)
	assert_gt(float(meshes.size()), 0.0, "%s must produce >= 1 MeshInstance3D" % built_source)

	var found_valid_color_array: bool = false
	var any_exposed_ao: bool = false
	var invalid_channel_found: bool = false
	var inspected_verts: int = 0

	for mi: MeshInstance3D in meshes:
		if not (mi.mesh is ArrayMesh):
			continue
		var am: ArrayMesh = mi.mesh as ArrayMesh
		for surf_idx: int in range(am.get_surface_count()):
			var arrays: Array = am.surface_get_arrays(surf_idx)
			if arrays.size() <= Mesh.ARRAY_COLOR:
				continue
			var col_var: Variant = arrays[Mesh.ARRAY_COLOR]
			if col_var is PackedColorArray and (col_var as PackedColorArray).size() > 0:
				found_valid_color_array = true
				var colors: PackedColorArray = col_var as PackedColorArray
				var step: int = maxi(1, int(floor(float(colors.size()) / 64.0)))
				var idx: int = 0
				while idx < colors.size():
					var c: Color = colors[idx]
					inspected_verts += 1
					if (
						is_nan(c.r) or is_nan(c.g) or is_nan(c.b) or is_nan(c.a)
						or c.r < 0.0 or c.r > 1.0
						or c.g < 0.0 or c.g > 1.0
						or c.b < 0.0 or c.b > 1.0
						or c.a < 0.0 or c.a > 1.0
					):
						invalid_channel_found = true
					if c.r > 0.0:
						any_exposed_ao = true
					idx += step

	assert_true(found_valid_color_array, "Procedural ArrayMesh from %s must populate Mesh.ARRAY_COLOR (R=AO, G=Weather, B=Corruption, A=SubID)" % built_source)
	assert_gt(float(inspected_verts), 0.0, "Must inspect >= 1 vertex color sample")
	assert_false(invalid_channel_found, "All encoded vertex color RGBA channels must be finite and within [0.0, 1.0]")
	assert_true(any_exposed_ao, "Baked geometric AO channel (COLOR.r) must be > 0.0 on exposed vertices")


# =============================================================================
# F04: 7 Custom .gdshader PBR & Post-FX Shaders + MaterialLibrary (6 Tests)
# =============================================================================

func _t1_f04_01_all_seven_shaders_compile() -> void:
	var empty_uniforms: Array[String] = []
	for shader_path: String in _ALL_SHADERS:
		if not assert_file_exists(shader_path, "Canonical shader must exist: %s" % shader_path):
			continue
		var compiled: bool = verify_shader_compiles(shader_path, empty_uniforms)
		assert_true(compiled, "Shader must compile cleanly: %s (%s)" % [shader_path, get_last_helper_error()])
		var sh_res: Resource = load_res(shader_path)
		if assert_true(sh_res is Shader, "%s must load as Shader resource" % shader_path):
			var sh: Shader = sh_res as Shader
			assert_gt(float(sh.code.strip_edges().length()), 30.0, "%s Shader.code must be non-empty" % shader_path)


func _t1_f04_02_arch_pbr_shaders_uniforms() -> void:
	# 1. purdue_brick.gdshader
	var brick_path: String = "res://shaders/purdue_brick.gdshader"
	var u_brick: Array[String] = [
		"brick_color_a",
		"brick_color_b",
		"clinker_color",
		"mortar_color",
		"brick_size",
		"mortar_thickness",
		"bevel_width",
		"normal_strength",
		"soot_intensity",
	]
	assert_true(
		verify_shader_compiles(brick_path, u_brick),
		"purdue_brick.gdshader must compile with all 9 canonical uniforms (%s)" % get_last_helper_error()
	)
	var brick_code: String = read_text_file(brick_path)
	assert_true(brick_code.contains("shader_type spatial"), "purdue_brick must be shader_type spatial")
	assert_true(brick_code.contains("global uniform float global_rain_wetness"), "purdue_brick must declare global uniform float global_rain_wetness")
	assert_true(brick_code.contains("MODEL_MATRIX"), "purdue_brick must project world-space coords via MODEL_MATRIX")

	# 2. indiana_limestone.gdshader
	var stone_path: String = "res://shaders/indiana_limestone.gdshader"
	var u_stone: Array[String] = [
		"limestone_light",
		"limestone_warm",
		"grime_color",
		"block_size",
		"joint_width",
		"bump_scale",
	]
	assert_true(
		verify_shader_compiles(stone_path, u_stone),
		"indiana_limestone.gdshader must compile with all 6 canonical uniforms (%s)" % get_last_helper_error()
	)
	var stone_code: String = read_text_file(stone_path)
	assert_true(stone_code.contains("shader_type spatial"), "indiana_limestone must be shader_type spatial")
	assert_true(stone_code.contains("global uniform float global_rain_wetness"), "indiana_limestone must declare global uniform float global_rain_wetness")
	assert_true(stone_code.contains("MODEL_MATRIX"), "indiana_limestone must project world-space coords via MODEL_MATRIX")

	# 3. wet_asphalt.gdshader
	var asphalt_path: String = "res://shaders/wet_asphalt.gdshader"
	var u_asphalt: Array[String] = [
		"asphalt_base",
		"yellow_paint",
		"white_paint",
		"puddle_coverage",
		"enable_lane_markings",
		"road_lanes",
	]
	assert_true(
		verify_shader_compiles(asphalt_path, u_asphalt),
		"wet_asphalt.gdshader must compile with all 6 canonical uniforms (%s)" % get_last_helper_error()
	)
	var asphalt_code: String = read_text_file(asphalt_path)
	assert_true(asphalt_code.contains("shader_type spatial"), "wet_asphalt must be shader_type spatial")
	assert_true(asphalt_code.contains("global uniform float global_rain_wetness"), "wet_asphalt must declare global uniform float global_rain_wetness")
	assert_true(asphalt_code.contains("MODEL_MATRIX"), "wet_asphalt must project world-space coords via MODEL_MATRIX")


func _t1_f04_03_cyber_corruption_shader_uniforms() -> void:
	var cyber_path: String = "res://shaders/cyber_corruption.gdshader"
	var u_cyber: Array[String] = [
		"chassis_albedo",
		"gold_emission",
		"crimson_emission",
		"corruption_level",
		"emission_energy",
		"vertex_pulse_amp",
		"circuit_scale",
	]
	assert_true(
		verify_shader_compiles(cyber_path, u_cyber),
		"cyber_corruption.gdshader must compile with all 7 canonical uniforms (%s)" % get_last_helper_error()
	)
	var code: String = read_text_file(cyber_path)
	assert_true(code.contains("shader_type spatial"), "cyber_corruption must be shader_type spatial")
	assert_true(code.contains("global uniform float global_corruption_pulse"), "cyber_corruption must declare global_corruption_pulse")
	assert_true(code.contains("global uniform vec4 global_emp_wave"), "cyber_corruption must declare global_emp_wave")
	assert_true(code.contains("EMISSION"), "cyber_corruption must output HDR EMISSION")


func _t1_f04_04_hologram_and_volumetric_beam_reverse_z() -> void:
	# 1. hologram_ui.gdshader
	var holo_path: String = "res://shaders/hologram_ui.gdshader"
	var u_holo: Array[String] = [
		"holo_primary",
		"holo_secondary",
		"fresnel_power",
		"scanline_density",
		"glitch_rate",
		"contact_glow_width",
		"hdr_boost",
	]
	assert_true(
		verify_shader_compiles(holo_path, u_holo),
		"hologram_ui.gdshader must compile with all 7 canonical material uniforms (%s)" % get_last_helper_error()
	)
	var holo_code: String = read_text_file(holo_path)
	assert_true(holo_code.contains("shader_type spatial"), "hologram_ui must be shader_type spatial")
	assert_true(holo_code.contains("hint_depth_texture"), "hologram_ui must sample hint_depth_texture")
	assert_true(holo_code.contains("INV_PROJECTION_MATRIX"), "hologram_ui must reconstruct view depth via INV_PROJECTION_MATRIX")
	assert_true(holo_code.contains("SCREEN_UV * 2.0 - 1.0"), "hologram_ui must use Reverse-Z NDC XY mapping SCREEN_UV * 2.0 - 1.0")
	assert_false(holo_code.contains("raw_depth * 2.0 - 1.0"), "hologram_ui must NOT apply OpenGL raw_depth * 2.0 - 1.0 under Vulkan Reverse-Z")

	# 2. volumetric_beam.gdshader
	var beam_path: String = "res://shaders/volumetric_beam.gdshader"
	var u_beam: Array[String] = [
		"beam_color",
		"beam_energy",
		"edge_softness",
		"near_camera_fade",
		"soft_depth_fade",
	]
	assert_true(
		verify_shader_compiles(beam_path, u_beam),
		"volumetric_beam.gdshader must compile with all 5 canonical material uniforms (%s)" % get_last_helper_error()
	)
	var beam_code: String = read_text_file(beam_path)
	assert_true(beam_code.contains("shader_type spatial"), "volumetric_beam must be shader_type spatial")
	assert_true(beam_code.contains("hint_depth_texture"), "volumetric_beam must sample hint_depth_texture")
	assert_true(beam_code.contains("INV_PROJECTION_MATRIX"), "volumetric_beam must reconstruct view depth via INV_PROJECTION_MATRIX")
	assert_true(beam_code.contains("SCREEN_UV * 2.0 - 1.0"), "volumetric_beam must use Reverse-Z NDC XY mapping SCREEN_UV * 2.0 - 1.0")
	assert_false(beam_code.contains("raw_depth * 2.0 - 1.0"), "volumetric_beam must NOT apply OpenGL raw_depth * 2.0 - 1.0 under Vulkan Reverse-Z")


func _t1_f04_05_tactical_visor_postfx_canvas_shader() -> void:
	var visor_path: String = "res://shaders/tactical_visor_postfx.gdshader"
	var u_visor: Array[String] = [
		"damage_trauma",
		"hack_mode_blend",
		"emp_screen_uv",
		"emp_progress",
		"hack_tint_gold",
		"hack_tint_cyan",
	]
	if not assert_true(
		verify_shader_compiles(visor_path, u_visor),
		"tactical_visor_postfx.gdshader must compile with all 6 canonical material uniforms (%s)" % get_last_helper_error()
	):
		return

	var code: String = read_text_file(visor_path)
	assert_true(code.contains("shader_type canvas_item"), "tactical_visor_postfx must be shader_type canvas_item")
	assert_true(code.contains("hint_screen_texture"), "tactical_visor_postfx must declare hint_screen_texture sampler")

	var sh_res: Resource = load_res(visor_path)
	if not assert_true(sh_res is Shader, "tactical_visor_postfx must load as Shader"):
		return

	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = sh_res as Shader
	var rect: ColorRect = ColorRect.new()
	rect.material = mat
	get_test_sandbox().add_child(rect)

	mat.set_shader_parameter(&"damage_trauma", 0.42)
	mat.set_shader_parameter(&"hack_mode_blend", 0.85)
	mat.set_shader_parameter(&"emp_progress", 0.35)
	mat.set_shader_parameter(&"emp_screen_uv", Vector2(0.4, 0.6))

	assert_approx(float(mat.get_shader_parameter(&"damage_trauma")), 0.42, 0.005, "damage_trauma shader parameter readback")
	assert_approx(float(mat.get_shader_parameter(&"hack_mode_blend")), 0.85, 0.005, "hack_mode_blend shader parameter readback")
	assert_approx(float(mat.get_shader_parameter(&"emp_progress")), 0.35, 0.005, "emp_progress shader parameter readback")
	var uv_out: Variant = mat.get_shader_parameter(&"emp_screen_uv")
	if assert_true(uv_out is Vector2, "emp_screen_uv readback must be Vector2"):
		var uv2: Vector2 = uv_out as Vector2
		assert_approx(uv2.x, 0.4, 0.005, "emp_screen_uv.x readback")
		assert_approx(uv2.y, 0.6, 0.005, "emp_screen_uv.y readback")


func _t1_f04_06_material_library_caches_materials() -> void:
	var ml_res: Resource = load_res("res://materials/MaterialLibrary.gd")
	if not assert_not_null(ml_res, "res://materials/MaterialLibrary.gd must load"):
		return
	var ml_script: Script = ml_res as Script
	if not assert_not_null(ml_script, "MaterialLibrary.gd must be a Script"):
		return

	var ml_inst: Object = null
	if ml_script.can_instantiate():
		var raw_inst: Variant = ml_script.call(&"new")
		if raw_inst is Object:
			ml_inst = raw_inst as Object
			if ml_inst is Node:
				get_test_sandbox().add_child(ml_inst as Node)

	var shader_specs: Array = [
		["purdue_brick", ["purdue_brick", "brick"], [&"get_purdue_brick", &"get_brick_material", &"get_brick", &"purdue_brick"]],
		["indiana_limestone", ["indiana_limestone", "limestone"], [&"get_indiana_limestone", &"get_limestone_material", &"get_limestone", &"indiana_limestone"]],
		["wet_asphalt", ["wet_asphalt", "asphalt"], [&"get_wet_asphalt", &"get_wet_asphalt_material", &"get_asphalt_material", &"get_asphalt", &"wet_asphalt"]],
		["cyber_corruption", ["cyber_corruption", "corruption"], [&"get_cyber_corruption", &"get_cyber_corruption_material", &"get_corruption_material", &"cyber_corruption"]],
		["hologram_ui", ["hologram_ui", "hologram"], [&"get_hologram_ui", &"get_hologram_material", &"get_hologram", &"hologram_ui"]],
		["volumetric_beam", ["volumetric_beam", "beam"], [&"get_volumetric_beam", &"get_volumetric_beam_material", &"get_beam_material", &"volumetric_beam"]],
		["tactical_visor_postfx", ["tactical_visor_postfx", "tactical_visor", "visor"], [&"get_tactical_visor_postfx", &"get_tactical_visor_material", &"get_visor_material", &"tactical_visor_postfx"]],
	]

	var generic_getters: Array[StringName] = [
		&"get_material",
		&"get_shader_material",
		&"get_cached_material",
		&"get_or_create",
	]

	for spec_var: Variant in shader_specs:
		var spec: Array = spec_var as Array
		var key_name: String = str(spec[0])
		var aliases: Array = spec[1] as Array
		var dedicated: Array[StringName] = []
		for m_var: Variant in (spec[2] as Array):
			dedicated.append(StringName(str(m_var)))

		var mat_a: Variant = _ew_fetch_material_from_lib(ml_script, ml_inst, dedicated, generic_getters, aliases)
		var mat_b: Variant = _ew_fetch_material_from_lib(ml_script, ml_inst, dedicated, generic_getters, aliases)

		if not assert_true(mat_a is ShaderMaterial, "MaterialLibrary must return a ShaderMaterial for '%s'" % key_name):
			continue
		var sm_a: ShaderMaterial = mat_a as ShaderMaterial
		if assert_not_null(sm_a.shader, "ShaderMaterial for '%s' must have a non-null Shader" % key_name):
			assert_true(
				sm_a.shader.resource_path.ends_with(key_name + ".gdshader"),
				"MaterialLibrary '%s' must bind %s.gdshader (got '%s')" % [key_name, key_name, sm_a.shader.resource_path]
			)
		assert_eq(mat_a, mat_b, "MaterialLibrary must cache and reuse the same ShaderMaterial instance for '%s'" % key_name)


func _ew_fetch_material_from_lib(
	ml_script: Script,
	ml_inst: Object,
	dedicated: Array[StringName],
	generic_getters: Array[StringName],
	aliases: Array
) -> Variant:
	var static_dm: StringName = _ew_find_first_static_method(ml_script, dedicated)
	if static_dm != &"":
		var counts_sd: Vector2i = _ew_method_arg_counts(_ew_get_method_info(ml_script, static_dm))
		if counts_sd.x == 0:
			var res_sd: Variant = ml_script.call(static_dm)
			if res_sd is ShaderMaterial:
				return res_sd

	var static_gm: StringName = _ew_find_first_static_method(ml_script, generic_getters)
	if static_gm != &"":
		for alias_var: Variant in aliases:
			var alias_sn: StringName = StringName(str(alias_var))
			var res_sg: Variant = ml_script.call(static_gm, alias_sn)
			if res_sg is ShaderMaterial:
				return res_sg

	if ml_inst != null:
		var inst_dm: StringName = _ew_find_first_method(ml_inst, dedicated)
		if inst_dm != &"":
			var counts_id: Vector2i = _ew_method_arg_counts(_ew_get_method_info(ml_inst, inst_dm))
			if counts_id.x == 0:
				var res_id: Variant = ml_inst.call(inst_dm)
				if res_id is ShaderMaterial:
					return res_id

		var inst_gm: StringName = _ew_find_first_method(ml_inst, generic_getters)
		if inst_gm != &"":
			for alias_var2: Variant in aliases:
				var alias_sn2: StringName = StringName(str(alias_var2))
				var res_ig: Variant = ml_inst.call(inst_gm, alias_sn2)
				if res_ig is ShaderMaterial:
					return res_ig
	return null


# =============================================================================
# F05: 800m x 800m Purdue West Lafayette Campus (6 Tests)
# =============================================================================

func _t1_f05_01_campus_800x800_metric_bounds() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var campus: Node = _ew_build_campus_root(sandbox)
	if not assert_not_null(campus, "CampusLayoutGenerator.gd (or MainWorld.tscn) must build campus geometry"):
		return
	assert_true(has_mesh_geometry(campus), "Built campus must contain non-empty meshes")

	var info: Dictionary = _ew_compute_mesh_world_aabb(campus)
	if not assert_true(bool(info.get("valid", false)), "Campus must yield a valid merged world AABB"):
		return

	var aabb: AABB = info["aabb"] as AABB
	assert_le(aabb.position.x, -340.0, "Campus west boundary must reach <= -340m (target -400m)")
	assert_ge(aabb.end.x, 340.0, "Campus east boundary must reach >= +340m (target +400m)")
	assert_le(aabb.position.z, -340.0, "Campus north boundary must reach <= -340m (target -400m)")
	assert_ge(aabb.end.z, 340.0, "Campus south boundary must reach >= +340m (target +400m)")
	assert_in_range(aabb.size.x, 700.0, 920.0, "Campus east-west width must span ~800m")
	assert_in_range(aabb.size.z, 700.0, 920.0, "Campus north-south depth must span ~800m")


func _t1_f05_02_nine_road_and_mall_corridors() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var campus: Node = _ew_build_campus_root(sandbox)
	if not assert_not_null(campus, "CampusLayoutGenerator.gd (or MainWorld.tscn) must build campus"):
		return
	assert_true(has_mesh_geometry(campus), "Campus must contain non-empty corridor meshes")

	await step_physics(2)

	var corridors: Array = [
		["State Street (Z=+285)", Vector3(0.0, 0.0, 285.0)],
		["Stadium Avenue (Z=-340)", Vector3(0.0, 0.0, -340.0)],
		["Northwestern Avenue diagonal", Vector3(260.0, 0.0, -135.0)],
		["N. Grant Street (X=+265)", Vector3(265.0, 0.0, 0.0)],
		["N. University Street (X=-185)", Vector3(-185.0, 0.0, 0.0)],
		["Mitch Daniels Blvd (Z=+355)", Vector3(-120.0, 0.0, 355.0)],
		["Centennial Mall & Hello Walk", Vector3(65.0, 0.0, 20.0)],
		["Engineering Mall", Vector3(35.0, 0.0, -130.0)],
		["Memorial Mall", Vector3(-20.0, 0.0, 120.0)],
	]

	var covered_count: int = 0
	for corr_var: Variant in corridors:
		var corr: Array = corr_var as Array
		var cname: String = str(corr[0])
		var pt: Vector3 = corr[1] as Vector3
		var hit: Dictionary = _ew_raycast(sandbox, pt + Vector3(0.0, 10.0, 0.0), pt + Vector3(0.0, -5.0, 0.0), 0x01)
		if not hit.is_empty():
			var hpos: Vector3 = hit["position"] as Vector3
			if assert_in_range(hpos.y, -1.0, 1.5, "%s ground/road surface must sit near Y=0" % cname):
				covered_count += 1
		else:
			fail("Corridor '%s' at %s has no Jolt WORLD_STATIC surface hit" % [cname, str(pt)])

	assert_eq(covered_count, 9, "All 9 canonical road/mall corridors must have valid walkable/drivable surfaces")


func _t1_f05_03_sidewalks_curbs_and_street_props() -> void:
	var sandbox: Node3D = get_test_sandbox()

	# 1. Verify PropBuilder.gd generates representative campus street furniture
	var pb_res: Resource = load_res("res://procgen/PropBuilder.gd")
	if not assert_not_null(pb_res, "res://procgen/PropBuilder.gd must load"):
		return
	var pb_script: Script = pb_res as Script
	if not assert_not_null(pb_script, "PropBuilder.gd must be a Script"):
		return

	var prop_groups: Array = [
		["gold streetlamp", [&"build_street_lamp", &"build_gold_lamp", &"build_lamp", &"create_lamp", &"make_street_lamp"]],
		["bike rack", [&"build_bike_rack", &"create_bike_rack", &"make_bike_rack"]],
		["barricade/barrier", [&"build_barricade", &"build_barrier", &"build_bollard", &"create_barricade"]],
		["campus tree", [&"build_tree", &"create_tree", &"make_tree"]],
	]

	var props_built: int = 0
	for grp_var: Variant in prop_groups:
		var grp: Array = grp_var as Array
		var plabel: String = str(grp[0])
		var methods: Array[StringName] = []
		for m_var: Variant in (grp[1] as Array):
			methods.append(StringName(str(m_var)))
		var prop_node: Node = _ew_build_procgen_node("res://procgen/PropBuilder.gd", methods, sandbox)
		if prop_node != null and has_mesh_geometry(prop_node):
			props_built += 1
		else:
			# Try generic build_prop(id) if dedicated verb isn't exposed (static or instance)
			var key_token: StringName = StringName(plabel.replace(" ", "_").split("/")[0])
			var gen_static: StringName = _ew_find_first_static_method(pb_script, [&"build_prop", &"create_prop"])
			var ret: Variant = null
			if gen_static != &"":
				ret = pb_script.call(gen_static, key_token)
			elif pb_script.can_instantiate():
				var pb_inst: Variant = pb_script.call(&"new")
				if pb_inst is Object:
					var gen_inst: StringName = _ew_find_first_method(pb_inst as Object, [&"build_prop", &"create_prop"])
					if gen_inst != &"":
						ret = (pb_inst as Object).call(gen_inst, key_token)
					if pb_inst is Node and not (pb_inst as Node).is_inside_tree():
						(pb_inst as Node).free()
			var mounted: Node = _ew_mount_builder_result(ret, sandbox, String(key_token))
			if mounted != null and has_mesh_geometry(mounted):
				props_built += 1

	assert_ge(float(props_built), 3.0, "PropBuilder.gd must generate >= 3 valid street furniture prop meshes (lamp/bike rack/barricade/tree)")

	# 2. Verify campus includes sidewalk/curb geometry
	var campus: Node = _ew_build_campus_root(sandbox)
	if assert_not_null(campus, "Campus must build to verify sidewalks/curbs"):
		var sidewalk_nodes: Array[Node] = find_nodes_by_class_or_name(campus, "sidewalk")
		var curb_nodes: Array[Node] = find_nodes_by_class_or_name(campus, "curb")
		var meshes: Array[MeshInstance3D] = _ew_collect_mesh_instances(campus)
		assert_true(
			not sidewalk_nodes.is_empty() or not curb_nodes.is_empty() or meshes.size() >= 4,
			"Campus layout must include sidewalk/curb mesh geometry"
		)


func _t1_f05_04_jolt_world_static_road_collisions() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var campus: Node = _ew_build_campus_root(sandbox)
	if not assert_not_null(campus, "Campus must build for Jolt WORLD_STATIC collision test"):
		return
	assert_true(has_collision_shape(campus), "Campus must include Jolt CollisionShape3D bodies")

	await step_physics(2)

	var probes: Array = [
		["State Street", Vector3(0.0, 8.0, 285.0)],
		["Stadium Avenue", Vector3(0.0, 8.0, -340.0)],
		["N. Grant Street", Vector3(265.0, 8.0, 0.0)],
		["N. University Street", Vector3(-185.0, 8.0, 0.0)],
		["Bell Tower Plaza", Vector3(0.0, 8.0, 25.0)],
	]

	for p_var: Variant in probes:
		var p: Array = p_var as Array
		var label: String = str(p[0])
		var origin: Vector3 = p[1] as Vector3
		var target: Vector3 = Vector3(origin.x, -4.0, origin.z)
		var hit: Dictionary = _ew_raycast(sandbox, origin, target, 0x01)
		if assert_false(hit.is_empty(), "%s must produce a Jolt WORLD_STATIC raycast hit" % label):
			var hpos: Vector3 = hit["position"] as Vector3
			assert_in_range(hpos.y, -0.5, 0.5, "%s surface height must be near Y=0.0 (got %.3f)" % [label, hpos.y])
			var collider_var: Variant = hit.get("collider", null)
			if assert_true(collider_var is CollisionObject3D, "%s collider must be CollisionObject3D" % label):
				var co: CollisionObject3D = collider_var as CollisionObject3D
				assert_ne(co.collision_layer & 0x01, 0, "%s collider must include WORLD_STATIC bit 0x01" % label)


func _t1_f05_05_diagonal_northwestern_ave_surface() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var campus: Node = _ew_build_campus_root(sandbox)
	if not assert_not_null(campus, "Campus must build for Northwestern Ave diagonal test"):
		return

	await step_physics(2)

	var diag_points: Array[Vector3] = [
		Vector3(200.0, 8.0, -288.0),
		Vector3(260.0, 8.0, -135.0),
		Vector3(320.0, 8.0, 18.0),
	]
	for pt: Vector3 in diag_points:
		var hit: Dictionary = _ew_raycast(sandbox, pt, Vector3(pt.x, -4.0, pt.z), 0x01)
		if assert_false(hit.is_empty(), "Northwestern Ave diagonal must hit WORLD_STATIC at %s" % str(pt)):
			var hpos: Vector3 = hit["position"] as Vector3
			assert_in_range(hpos.y, -0.5, 0.5, "Northwestern Ave diagonal surface must sit near Y=0.0 at %s" % str(pt))

	# Verify wet_asphalt.gdshader is bound to at least one campus road mesh surface
	var uses_wet_asphalt: bool = false
	var meshes: Array[MeshInstance3D] = _ew_collect_mesh_instances(campus)
	for mi: MeshInstance3D in meshes:
		if mi.material_override is ShaderMaterial:
			var sm_ov: ShaderMaterial = mi.material_override as ShaderMaterial
			if sm_ov.shader != null and sm_ov.shader.resource_path.ends_with("wet_asphalt.gdshader"):
				uses_wet_asphalt = true
				break
		if mi.mesh != null:
			for s_idx: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(s_idx)
				if mat is ShaderMaterial:
					var sm: ShaderMaterial = mat as ShaderMaterial
					if sm.shader != null and sm.shader.resource_path.ends_with("wet_asphalt.gdshader"):
						uses_wet_asphalt = true
						break
		if uses_wet_asphalt:
			break
	assert_true(uses_wet_asphalt, "Campus road mesh(es) must use res://shaders/wet_asphalt.gdshader")


func _t1_f05_06_arch_primitives_builders() -> void:
	var ap_res: Resource = load_res("res://procgen/ArchPrimitives.gd")
	if not assert_not_null(ap_res, "res://procgen/ArchPrimitives.gd must load"):
		return
	var ap_script: Script = ap_res as Script
	if not assert_not_null(ap_script, "ArchPrimitives.gd must be a Script"):
		return

	var ap_inst: Object = null
	if ap_script.can_instantiate():
		var raw_inst: Variant = ap_script.call(&"new")
		if raw_inst is Object:
			ap_inst = raw_inst as Object
			if ap_inst is Node:
				get_test_sandbox().add_child(ap_inst as Node)

	var primitive_groups: Array = [
		["fluted column", [&"build_fluted_column", &"build_column", &"create_fluted_column", &"create_column", &"add_fluted_column", &"add_column"]],
		["voussoir arch", [&"build_voussoir_arch", &"build_arch", &"create_arch", &"add_voussoir_arch", &"add_arch"]],
		["corbeled cornice", [&"build_cornice", &"build_corbeled_cornice", &"create_cornice", &"add_cornice"]],
	]

	var valid_primitives: int = 0
	for grp_var: Variant in primitive_groups:
		var grp: Array = grp_var as Array
		var label: String = str(grp[0])
		var candidates: Array[StringName] = []
		for m_var: Variant in (grp[1] as Array):
			candidates.append(StringName(str(m_var)))

		var mesh: ArrayMesh = _ew_invoke_arch_primitive(ap_script, ap_inst, candidates)
		if assert_not_null(mesh, "ArchPrimitives.gd must build valid ArrayMesh for %s" % label):
			assert_gt(float(mesh.get_surface_count()), 0.0, "ArchPrimitives %s mesh must have >= 1 surface" % label)
			if mesh.get_surface_count() > 0:
				var arrays: Array = mesh.surface_get_arrays(0)
				var has_normals: bool = (
					arrays.size() > Mesh.ARRAY_NORMAL
					and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array
					and (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() > 0
				)
				assert_true(has_normals, "ArchPrimitives %s mesh must include non-empty ARRAY_NORMAL" % label)
				if has_normals:
					valid_primitives += 1

	assert_eq(valid_primitives, 3, "All 3 ArchPrimitives families (column, arch, cornice) must generate valid meshes with normals")


func _ew_invoke_arch_primitive(ap_script: Script, ap_inst: Object, candidates: Array[StringName]) -> ArrayMesh:
	var targets: Array[Object] = [ap_script]
	if ap_inst != null:
		targets.append(ap_inst)

	for target: Object in targets:
		var mname: StringName = (
			_ew_find_first_static_method(target as Script, candidates)
			if target is Script
			else _ew_find_first_method(target, candidates)
		)
		if mname == &"":
			continue
		var info: Dictionary = _ew_get_method_info(target, mname)
		var counts: Vector2i = _ew_method_arg_counts(info)
		var args_raw: Variant = info.get("args", [])
		var args_meta: Array = args_raw as Array if args_raw is Array else []

		var call_args: Array = []
		var used_st: SurfaceTool = null
		for i: int in range(counts.x):
			var am: Dictionary = args_meta[i] as Dictionary if i < args_meta.size() and args_meta[i] is Dictionary else {}
			var acls: String = str(am.get("class_name", ""))
			var aname: String = str(am.get("name", "")).to_lower()
			var atype: int = int(am.get("type", TYPE_NIL))
			if acls == "SurfaceTool" or aname == "st" or aname.contains("surface_tool"):
				used_st = SurfaceTool.new()
				used_st.begin(Mesh.PRIMITIVE_TRIANGLES)
				call_args.append(used_st)
			elif atype == TYPE_VECTOR3:
				call_args.append(Vector3.ZERO if aname.contains("pos") or aname.contains("origin") or aname.contains("center") else Vector3(4.0, 4.0, 1.0))
			elif atype == TYPE_VECTOR2:
				call_args.append(Vector2(2.0, 4.0))
			elif atype == TYPE_FLOAT:
				call_args.append(0.5 if aname.contains("radius") or aname.contains("thick") or aname.contains("depth") else 4.0)
			elif atype == TYPE_INT:
				call_args.append(12)
			elif atype == TYPE_COLOR:
				call_args.append(Color(0.85, 0.2, 0.1, 0.0))
			elif atype == TYPE_BOOL:
				call_args.append(true)
			else:
				call_args.append(null)

		var ret: Variant = target.callv(mname, call_args)
		if ret is ArrayMesh:
			return ret as ArrayMesh
		if ret is Node:
			var ret_node: Node = ret as Node
			if not ret_node.is_inside_tree():
				get_test_sandbox().add_child(ret_node)
			var mis: Array[MeshInstance3D] = _ew_collect_mesh_instances(ret_node)
			if not mis.is_empty() and mis[0].mesh is ArrayMesh:
				return mis[0].mesh as ArrayMesh
		if used_st != null:
			used_st.generate_normals()
			var committed: ArrayMesh = used_st.commit()
			if committed != null and committed.get_surface_count() > 0:
				return committed

	return null


# =============================================================================
# F06: 8 Major Procedural Landmarks + Secondary Structures (7 Tests)
# =============================================================================

func _t1_f06_01_bell_tower_49m_and_plaza() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var methods: Array[StringName] = [&"build_bell_tower", &"build", &"generate"]
	var bt: Node = _ew_build_procgen_node("res://procgen/BellTowerBuilder.gd", methods, sandbox)
	if not assert_not_null(bt, "res://procgen/BellTowerBuilder.gd must build Purdue Bell Tower"):
		return

	assert_true(has_mesh_geometry(bt), "Purdue Bell Tower must contain non-empty meshes")
	assert_true(has_collision_shape(bt), "Purdue Bell Tower must contain Jolt collision shapes")
	assert_true(_ew_has_world_static_collider(bt), "Purdue Bell Tower colliders must include WORLD_STATIC layer 0x01")

	var info: Dictionary = _ew_compute_mesh_world_aabb(bt)
	if assert_true(bool(info.get("valid", false)), "Purdue Bell Tower must yield valid world AABB"):
		var aabb: AABB = info["aabb"] as AABB
		var center_xz: Vector3 = Vector3(aabb.get_center().x, 0.0, aabb.get_center().z)
		assert_vec3_approx(center_xz, Vector3.ZERO, 15.0, "Bell Tower must be centered at campus origin (0, 0, 0)")
		assert_ge(aabb.end.y, 45.0, "Bell Tower must rise to >= 45m (canonical 49m spire / 52m Panopticon Eye)")
		assert_le(aabb.end.y, 75.0, "Bell Tower height must stay within realistic metric scale (<= 75m)")


func _t1_f06_02_walc_portico_and_accessible_interior() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var methods: Array[StringName] = [&"build_walc", &"build", &"generate"]
	var walc: Node = _ew_build_procgen_node("res://procgen/WalcBuilder.gd", methods, sandbox)
	if not assert_not_null(walc, "res://procgen/WalcBuilder.gd must build WALC"):
		return

	assert_true(has_mesh_geometry(walc), "WALC must contain non-empty architectural meshes")
	assert_true(has_collision_shape(walc), "WALC must contain Jolt collision shapes")

	var walc_tokens: Array[String] = ["walc", "wilmeth"]
	_ew_verify_landmark_canonical_coord(
		walc,
		"res://procgen/WalcBuilder.gd",
		walc_tokens,
		Vector3(105.0, 0.0, 55.0),
		25.0,
		"WALC"
	)

	var info: Dictionary = _ew_compute_mesh_world_aabb(walc)
	var probe_center: Vector3 = Vector3(105.0, 0.0, 55.0)
	if bool(info.get("valid", false)):
		var aabb: AABB = info["aabb"] as AABB
		assert_ge(aabb.size.y, 16.0, "WALC height must be >= 16m (canonical 22m)")
		probe_center = Vector3(aabb.get_center().x, 0.0, aabb.get_center().z)

	await step_physics(2)

	# Verify accessible interior: horizontal eye-height ray inside rotunda MUST NOT hit solid sealed box
	var eye_from: Vector3 = probe_center + Vector3(-2.5, 1.68, 0.0)
	var eye_to: Vector3 = probe_center + Vector3(2.5, 1.68, 0.0)
	var eye_hit: Dictionary = _ew_raycast(sandbox, eye_from, eye_to, 0x01, true)
	assert_true(eye_hit.is_empty(), "WALC Rotunda interior at eye height (Y=1.68m) must be open and walkable, not sealed solid")

	# Verify walkable floor inside WALC Rotunda near Y=0..1
	var floor_hit: Dictionary = _ew_raycast(
		sandbox,
		probe_center + Vector3(0.0, 2.5, 0.0),
		probe_center + Vector3(0.0, -3.0, 0.0),
		0x01,
		false
	)
	if assert_false(floor_hit.is_empty(), "WALC Rotunda interior must have a walkable Jolt WORLD_STATIC floor"):
		var fpos: Vector3 = floor_hit["position"] as Vector3
		assert_in_range(fpos.y, -0.5, 1.5, "WALC interior floor height must be near Y=0..1 (got %.2f)" % fpos.y)


func _t1_f06_03_engineering_fountain_38m_basin() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var methods: Array[StringName] = [&"build_engineering_fountain", &"build_fountain", &"build", &"generate"]
	var fountain: Node = _ew_build_procgen_node("res://procgen/EngineeringFountainBuilder.gd", methods, sandbox)
	if not assert_not_null(fountain, "res://procgen/EngineeringFountainBuilder.gd must build Engineering Fountain"):
		return

	assert_true(has_mesh_geometry(fountain), "Engineering Fountain must contain non-empty meshes")
	assert_true(has_collision_shape(fountain), "Engineering Fountain must contain Jolt collision shapes")

	var info: Dictionary = _ew_compute_mesh_world_aabb(fountain)
	if assert_true(bool(info.get("valid", false)), "Engineering Fountain must produce valid world AABB"):
		var aabb: AABB = info["aabb"] as AABB
		var horiz_span: float = maxf(aabb.size.x, aabb.size.z)
		assert_ge(horiz_span, 32.0, "Engineering Fountain basin span must be >= 32m (canonical 38m)")
		assert_ge(aabb.size.y, 10.0, "Engineering Fountain central arch sculpture height must be >= 10m (canonical 12m)")

	var f_tokens: Array[String] = ["fountain", "engineering_fountain", "cryo_fountain"]
	_ew_verify_landmark_canonical_coord(
		fountain,
		"res://procgen/EngineeringFountainBuilder.gd",
		f_tokens,
		Vector3(35.0, 0.0, -175.0),
		20.0,
		"Engineering Fountain"
	)


func _t1_f06_04_hovde_hall_ionic_colonnade() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var methods: Array[StringName] = [&"build_hovde_hall", &"build_hovde", &"build", &"generate"]
	var hovde: Node = _ew_build_procgen_node("res://procgen/HovdeHallBuilder.gd", methods, sandbox)
	if not assert_not_null(hovde, "res://procgen/HovdeHallBuilder.gd must build Hovde Hall"):
		return

	assert_true(has_mesh_geometry(hovde), "Hovde Hall must contain non-empty meshes")
	assert_true(has_collision_shape(hovde), "Hovde Hall must contain Jolt collision shapes")

	var info: Dictionary = _ew_compute_mesh_world_aabb(hovde)
	if assert_true(bool(info.get("valid", false)), "Hovde Hall must produce valid world AABB"):
		var aabb: AABB = info["aabb"] as AABB
		assert_ge(aabb.size.y, 16.0, "Hovde Hall height must be >= 16m (canonical 20m)")
		var major_span: float = maxf(aabb.size.x, aabb.size.z)
		assert_ge(major_span, 40.0, "Hovde Hall footprint major axis must be >= 40m (canonical 64m x 28m)")

	var h_tokens: Array[String] = ["hovde"]
	_ew_verify_landmark_canonical_coord(
		hovde,
		"res://procgen/HovdeHallBuilder.gd",
		h_tokens,
		Vector3(-25.0, 0.0, -135.0),
		25.0,
		"Hovde Hall"
	)


func _t1_f06_05_lawson_cs_and_msee_knoy_bidc() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var lm_path: String = "res://procgen/LandmarkBuilders.gd"
	if not assert_file_exists(lm_path, "res://procgen/LandmarkBuilders.gd must exist"):
		return

	# 1. Lawson CS (LWSN) at (-245, 0, -45)
	var lawson_methods: Array[StringName] = [&"build_lawson_cs", &"build_lawson", &"build_lwsn"]
	var lawson_tokens: Array[String] = ["lawson", "lwsn"]
	var lawson: Node = _ew_find_or_build_landmark_from_builders(
		lm_path,
		lawson_methods,
		lawson_tokens,
		Vector3(-245.0, 0.0, -45.0),
		sandbox
	)
	if assert_not_null(lawson, "Lawson CS (LWSN) must be built by LandmarkBuilders.gd / MainWorld"):
		assert_true(has_mesh_geometry(lawson), "Lawson CS must have non-empty meshes")
		assert_true(has_collision_shape(lawson), "Lawson CS must have Jolt collision shapes")
		_ew_verify_landmark_canonical_coord(lawson, lm_path, lawson_tokens, Vector3(-245.0, 0.0, -45.0), 30.0, "Lawson CS")

	# 2. MSEE / Knoy / BIDC at (+225, 0, -140)
	var knoy_methods: Array[StringName] = [&"build_msee_knoy_bidc", &"build_msee_knoy", &"build_knoy_msee", &"build_knoy", &"build_msee"]
	var knoy_tokens: Array[String] = ["knoy", "msee", "bidc"]
	var knoy: Node = _ew_find_or_build_landmark_from_builders(
		lm_path,
		knoy_methods,
		knoy_tokens,
		Vector3(225.0, 0.0, -140.0),
		sandbox
	)
	if assert_not_null(knoy, "MSEE / Knoy / BIDC must be built by LandmarkBuilders.gd / MainWorld"):
		assert_true(has_mesh_geometry(knoy), "MSEE / Knoy / BIDC must have non-empty meshes")
		assert_true(has_collision_shape(knoy), "MSEE / Knoy / BIDC must have Jolt collision shapes")
		_ew_verify_landmark_canonical_coord(knoy, lm_path, knoy_tokens, Vector3(225.0, 0.0, -140.0), 35.0, "MSEE/Knoy/BIDC")


func _t1_f06_06_pmu_stewart_spire_and_birck_checkpoint() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var lm_path: String = "res://procgen/LandmarkBuilders.gd"
	if not assert_file_exists(lm_path, "res://procgen/LandmarkBuilders.gd must exist"):
		return

	# 1. PMU & Stewart Center at (+160, 0, +230) with Gothic Spire Y >= 26m (canonical 32m)
	var pmu_methods: Array[StringName] = [&"build_pmu_stewart", &"build_pmu", &"build_pmu_and_stewart", &"build_memorial_union"]
	var pmu_tokens: Array[String] = ["pmu", "memorial_union", "stewart", "stew"]
	var pmu: Node = _ew_find_or_build_landmark_from_builders(
		lm_path,
		pmu_methods,
		pmu_tokens,
		Vector3(160.0, 0.0, 230.0),
		sandbox
	)
	if assert_not_null(pmu, "PMU & Stewart Center must be built by LandmarkBuilders.gd / MainWorld"):
		assert_true(has_mesh_geometry(pmu), "PMU & Stewart Center must have non-empty meshes")
		assert_true(has_collision_shape(pmu), "PMU & Stewart Center must have Jolt collision shapes")
		var pmu_info: Dictionary = _ew_compute_mesh_world_aabb(pmu)
		if assert_true(bool(pmu_info.get("valid", false)), "PMU & Stewart Center must yield valid world AABB"):
			var pmu_aabb: AABB = pmu_info["aabb"] as AABB
			assert_ge(pmu_aabb.end.y, 26.0, "PMU Gothic Spire must reach >= 26m (canonical Y=32m)")
		_ew_verify_landmark_canonical_coord(pmu, lm_path, pmu_tokens, Vector3(160.0, 0.0, 230.0), 65.0, "PMU/Stewart")

	# 2. Birck Nanotech (-275, 0, +335) & State St West Checkpoint (-320, 0, +285)
	var birck_methods: Array[StringName] = [&"build_birck_and_checkpoint", &"build_birck_nanotech", &"build_birck", &"build_birck_checkpoint"]
	var birck_tokens: Array[String] = ["birck", "nanotech"]
	var birck: Node = _ew_find_or_build_landmark_from_builders(
		lm_path,
		birck_methods,
		birck_tokens,
		Vector3(-275.0, 0.0, 335.0),
		sandbox
	)
	if assert_not_null(birck, "Birck Nanotech must be built by LandmarkBuilders.gd / MainWorld"):
		assert_true(has_mesh_geometry(birck), "Birck Nanotech must have non-empty meshes")
		assert_true(has_collision_shape(birck), "Birck Nanotech must have Jolt collision shapes")
		_ew_verify_landmark_canonical_coord(birck, lm_path, birck_tokens, Vector3(-275.0, 0.0, 335.0), 45.0, "Birck Nanotech")

	var ckpt_methods: Array[StringName] = [&"build_state_st_checkpoint", &"build_checkpoint", &"build_quarantine_checkpoint", &"build_birck_and_checkpoint"]
	var ckpt_tokens: Array[String] = ["checkpoint", "quarantine", "state_st_w"]
	var ckpt: Node = _ew_find_or_build_landmark_from_builders(
		lm_path,
		ckpt_methods,
		ckpt_tokens,
		Vector3(-320.0, 0.0, 285.0),
		sandbox
	)
	if assert_not_null(ckpt, "State St West Quarantine Checkpoint must be built by LandmarkBuilders.gd / MainWorld"):
		assert_true(has_mesh_geometry(ckpt), "State St Checkpoint must have non-empty meshes")
		assert_true(has_collision_shape(ckpt), "State St Checkpoint must have Jolt collision shapes")
		_ew_verify_landmark_canonical_coord(ckpt, lm_path, ckpt_tokens, Vector3(-320.0, 0.0, 285.0), 55.0, "State St West Checkpoint")


func _t1_f06_07_secondary_campus_structures() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var lm_path: String = "res://procgen/LandmarkBuilders.gd"
	if not assert_file_exists(lm_path, "res://procgen/LandmarkBuilders.gd must exist"):
		return

	var secondary_specs: Array = [
		["BHEE 007B", [&"build_bhee", &"build_ee_building"], ["bhee", "ee_building", "electrical"], Vector3(145.0, 0.0, -155.0)],
		["MATH Building", [&"build_math", &"build_math_building"], ["math"], Vector3(-105.0, 0.0, 145.0)],
		["Elliott Hall", [&"build_elliott", &"build_elliott_hall"], ["elliott"], Vector3(-135.0, 0.0, -55.0)],
		["Armory / Reamer Garage", [&"build_armory", &"build_reamer_garage"], ["armory", "reamer"], Vector3(-190.0, 0.0, -285.0)],
		["Wabash / Chauncey Barricade", [&"build_wabash_barricade", &"build_chauncey_barricade", &"build_east_barricade", &"build_barricade"], ["barricade", "wabash", "chauncey"], Vector3(365.0, 0.0, 285.0)],
	]

	var verified_count: int = 0
	for spec_var: Variant in secondary_specs:
		var spec: Array = spec_var as Array
		var label: String = str(spec[0])
		var methods: Array[StringName] = []
		for m_var: Variant in (spec[1] as Array):
			methods.append(StringName(str(m_var)))
		var tokens: Array[String] = []
		for t_var: Variant in (spec[2] as Array):
			tokens.append(str(t_var))
		var coord: Vector3 = spec[3] as Vector3

		var node: Node = _ew_find_or_build_landmark_from_builders(lm_path, methods, tokens, coord, sandbox)
		if assert_not_null(node, "Secondary structure '%s' must exist in LandmarkBuilders.gd / MainWorld" % label):
			var ok_mesh: bool = assert_true(has_mesh_geometry(node), "%s must have non-empty meshes" % label)
			var ok_col: bool = assert_true(has_collision_shape(node), "%s must have Jolt collision shapes" % label)
			if ok_mesh and ok_col:
				verified_count += 1

	assert_eq(verified_count, 5, "All 5 secondary campus structures (BHEE, MATH, Elliott, Armory, Wabash Barricade) must have meshes & collisions")
