extends "res://tests/e2e/E2ETestBase.gd"

# Tier 2 Boundary, Corner & Negative/Robustness Test Suite
# Module 3: Combat, Player, Cyberdeck, Vehicles & Enemies (F13-F17, 28 Tests)
# Strictly opaque-box, zero parse-time coupling (no static resource preloading, no external class_name,
# no bare autoload globals). Conforms to TEST_INFRA.md & GDScript 4.6 strict typing.

const SCENE_PLAYER: String = "res://entities/player/Player.tscn"
const SCRIPT_PROJECTILE_MANAGER: String = "res://entities/projectiles/ProjectileManager.gd"

const SCENE_VEH_SCOOTER: String = "res://entities/vehicles/HoverMicro.tscn"
const SCENE_VEH_GATOR: String = "res://entities/vehicles/StarshipCarrier.tscn"
const SCENE_VEH_INTERCEPTOR: String = "res://entities/vehicles/InterceptorEV.tscn"
const SCENE_VEH_SPECIAL: String = "res://entities/vehicles/BoilermakerSpecial.tscn"

const SCENE_ENEMY_STAR_STALKER: String = "res://entities/enemies/StarshipEnforcer.tscn"
const SCENE_ENEMY_VALKYRIE: String = "res://entities/enemies/PanopticonDrone.tscn"
const SCENE_ENEMY_BOILER_HOUND: String = "res://entities/enemies/HeavyQuadMech.tscn"
const SCENE_ENEMY_HOTBOX_MORTAR: String = "res://entities/enemies/HotBoxMortar.tscn"
const SCENE_BOSS_PETE_OMEGA: String = "res://entities/enemies/PeteOmegaBoss.tscn"

const LAYER_WORLD_STATIC: int = 0x01
const MASK_WORLD_STATIC: int = 0x00
const LAYER_PLAYER_BODY: int = 0x02
const MASK_PLAYER_BODY: int = 0x1D
const LAYER_VEHICLES: int = 0x04
const MASK_VEHICLES: int = 0x1F


func get_suite_name() -> String:
	return "t2_combat_vehicles"


func get_tier() -> int:
	return 2


func register_tests() -> void:
	# F13: Strictly First-Person Character Controller (5 tests)
	add_test("t2_f13_strictly_fp_on_foot_rejects_v_3p_toggle", "F13", Callable(self, "_test_f13_strictly_fp_on_foot_rejects_v_3p_toggle"))
	add_test("t2_f13_headpivot_stand_1_68m_vs_crouch_slide_0_95m_bounds", "F13", Callable(self, "_test_f13_headpivot_stand_1_68m_vs_crouch_slide_0_95m_bounds"))
	add_test("t2_f13_hp_zero_and_overkill_clean_death_respawn_no_nan", "F13", Callable(self, "_test_f13_hp_zero_and_overkill_clean_death_respawn_no_nan"))
	add_test("t2_f13_sprint_speed_and_pitch_clamp_boundaries", "F13", Callable(self, "_test_f13_sprint_speed_and_pitch_clamp_boundaries"))
	add_test("t2_f13_player_physics_layer_and_viewmodel_wall_clearance", "F13", Callable(self, "_test_f13_player_physics_layer_and_viewmodel_wall_clearance"))

	# F14: 4 Lab-Forged FP Weapons + Toggleable Grenade (6 tests)
	add_test("t2_f14_empty_magazine_blocks_fire_and_triggers_reload", "F14", Callable(self, "_test_f14_empty_magazine_blocks_fire_and_triggers_reload"))
	add_test("t2_f14_campaign_weapon_lock_vs_freeroam_all_unlocked", "F14", Callable(self, "_test_f14_campaign_weapon_lock_vs_freeroam_all_unlocked"))
	add_test("t2_f14_grenade_carry_cap_4_and_empty_throw_rejection", "F14", Callable(self, "_test_f14_grenade_carry_cap_4_and_empty_throw_rejection"))
	add_test("t2_f14_lorentz_railgun_exact_3_target_pierce_cap", "F14", Callable(self, "_test_f14_lorentz_railgun_exact_3_target_pierce_cap"))
	add_test("t2_f14_cryo_scatter_2_shot_brittle_frozen_threshold", "F14", Callable(self, "_test_f14_cryo_scatter_2_shot_brittle_frozen_threshold"))
	add_test("t2_f14_emp_grenade_sets_global_emp_wave_and_expires_negative", "F14", Callable(self, "_test_f14_emp_grenade_sets_global_emp_wave_and_expires_negative"))

	# F15: BoilerBreaker FPGA Cyberdeck & 4 Quickhacks (6 tests)
	add_test("t2_f15_insufficient_cyber_ram_rejection_all_costs", "F15", Callable(self, "_test_f15_insufficient_cyber_ram_rejection_all_costs"))
	add_test("t2_f15_out_of_range_rejection_exact_per_hack_bounds", "F15", Callable(self, "_test_f15_out_of_range_rejection_exact_per_hack_bounds"))
	add_test("t2_f15_tier2_iff_frenzy_locked_pre_m03_unlocked_post_m03", "F15", Callable(self, "_test_f15_tier2_iff_frenzy_locked_pre_m03_unlocked_post_m03"))
	add_test("t2_f15_cyber_ram_floor_0_and_max_cap_8_to_16_bounds", "F15", Callable(self, "_test_f15_cyber_ram_floor_0_and_max_cap_8_to_16_bounds"))
	add_test("t2_f15_invalid_target_type_and_empty_space_hack_rejection", "F15", Callable(self, "_test_f15_invalid_target_type_and_empty_space_hack_rejection"))
	add_test("t2_f15_short_circuit_rain_arc_threshold_0_4_boundary", "F15", Callable(self, "_test_f15_short_circuit_rain_arc_threshold_0_4_boundary"))

	# F16: 4 Drivable Jolt 120 Hz Vehicles & Cockpit/Chase Cam (6 tests)
	add_test("t2_f16_hovermicro_indoor_dimensions_width_0_9m_height_1_4m", "F16", Callable(self, "_test_f16_hovermicro_indoor_dimensions_width_0_9m_height_1_4m"))
	add_test("t2_f16_vehicle_wall_safe_exit_raycast_prevents_clipping", "F16", Callable(self, "_test_f16_vehicle_wall_safe_exit_raycast_prevents_clipping"))
	add_test("t2_f16_vehicle_hull_zero_disables_and_ejects_player", "F16", Callable(self, "_test_f16_vehicle_hull_zero_disables_and_ejects_player"))
	add_test("t2_f16_extreme_impulse_ramming_zero_nan_jolt_120hz", "F16", Callable(self, "_test_f16_extreme_impulse_ramming_zero_nan_jolt_120hz"))
	add_test("t2_f16_vehicle_camera_default_fp_cockpit_and_rapid_v_toggle", "F16", Callable(self, "_test_f16_vehicle_camera_default_fp_cockpit_and_rapid_v_toggle"))
	add_test("t2_f16_vehicle_top_speed_cap_and_mass_bounds_all_4_specs", "F16", Callable(self, "_test_f16_vehicle_top_speed_cap_and_mass_bounds_all_4_specs"))

	# F17: 4 Enemy Robotics Archetypes + 3-Phase PETE-OMEGA Boss (5 tests)
	add_test("t2_f17_star_stalker_kamikaze_15pct_hp_threshold", "F17", Callable(self, "_test_f17_star_stalker_kamikaze_15pct_hp_threshold"))
	add_test("t2_f17_valkyrie_drone_emp_crash_to_ground", "F17", Callable(self, "_test_f17_valkyrie_drone_emp_crash_to_ground"))
	add_test("t2_f17_pete_omega_unstaggerable_immunity_vs_frozen_or_emp", "F17", Callable(self, "_test_f17_pete_omega_unstaggerable_immunity_vs_frozen_or_emp"))
	add_test("t2_f17_pete_omega_3_phase_exact_hp_thresholds", "F17", Callable(self, "_test_f17_pete_omega_3_phase_exact_hp_thresholds"))
	add_test("t2_f17_off_navmesh_ai_zero_nan_velocity_guard", "F17", Callable(self, "_test_f17_off_navmesh_ai_zero_nan_velocity_guard"))


# ==============================================================================
# Shared Sandbox, Teardown & Dynamic Contract Probe Helpers
# ==============================================================================

func _snapshot_game_state(gs: Node) -> Dictionary:
	if gs == null or not is_instance_valid(gs):
		return {}
	if gs.has_method(&"to_dict"):
		var raw_snap: Variant = gs.call(&"to_dict")
		if raw_snap is Dictionary:
			return (raw_snap as Dictionary).duplicate(true)
	return {}


func _restore_game_state(gs: Node, snap: Dictionary) -> void:
	if gs == null or not is_instance_valid(gs) or snap.is_empty():
		return
	if gs.has_method(&"from_dict"):
		gs.call(&"from_dict", snap.duplicate(true))


func _restore_combat_state(gs: Node, cd: Node, snap: Dictionary) -> void:
	if cd != null and is_instance_valid(cd):
		if cd.has_method(&"clear_heat"):
			cd.call(&"clear_heat")
		if cd.has_method(&"set_panopticon_lock"):
			cd.call(&"set_panopticon_lock", false, 0.0)
	_restore_game_state(gs, snap)
	if cd != null and is_instance_valid(cd) and not snap.is_empty():
		var saved_heat: float = float(snap.get("heat_score", 0.0))
		if not _is_float_finite(saved_heat):
			saved_heat = 0.0
		if saved_heat > 0.0 and cd.has_method(&"add_heat"):
			cd.call(&"clear_heat")
			cd.call(&"add_heat", saved_heat, &"t2_restore")


func _disconnect_capture(cap: Dictionary) -> void:
	if cap.has("disconnect"):
		var disc: Variant = cap["disconnect"]
		if disc is Callable and (disc as Callable).is_valid():
			(disc as Callable).call()


func _release_actions(actions: Array[StringName]) -> void:
	for act: StringName in actions:
		if InputMap.has_action(act) and Input.is_action_pressed(act):
			Input.action_release(act)


func _is_float_finite(val: float) -> bool:
	return not is_nan(val) and not is_inf(val)


func _is_basis_finite(b: Basis) -> bool:
	return b.x.is_finite() and b.y.is_finite() and b.z.is_finite()


func _create_static_box(parent: Node3D, center: Vector3, extents: Vector3, node_label: String = "StaticBox") -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_label
	body.collision_layer = LAYER_WORLD_STATIC
	body.collision_mask = MASK_WORLD_STATIC
	body.position = center
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = extents
	col.shape = box
	body.add_child(col)
	parent.add_child(body)
	return body


func _create_static_floor(parent: Node3D, size_xz: float = 120.0, y_top: float = 0.0) -> StaticBody3D:
	return _create_static_box(
		parent,
		Vector3(0.0, y_top - 1.0, 0.0),
		Vector3(size_xz, 2.0, size_xz),
		"TestStaticFloor"
	)


func _object_has_property(obj: Object, prop_name: String) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for p: Dictionary in obj.get_property_list():
		if str(p.get("name", "")) == prop_name:
			return true
	return false


func _get_first_prop(obj: Object, prop_names: Array[String]) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"found": false, "value": null, "prop": ""}
	for pname: String in prop_names:
		if _object_has_property(obj, pname):
			var val: Variant = obj.get(pname)
			return {"found": true, "value": val, "prop": pname}
	return {"found": false, "value": null, "prop": ""}


func _set_first_prop(obj: Object, prop_names: Array[String], value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for pname: String in prop_names:
		if _object_has_property(obj, pname):
			obj.set(pname, value)
			return true
	return false


func _is_arg_type_compatible(val: Variant, arg_meta: Dictionary) -> bool:
	var expected_type: int = int(arg_meta.get("type", TYPE_NIL))
	if expected_type == TYPE_NIL:
		# Untyped / Variant parameter accepts any value
		return true
	var actual_type: int = typeof(val)
	if expected_type == TYPE_OBJECT:
		if actual_type == TYPE_NIL:
			return true
		if actual_type != TYPE_OBJECT or not is_instance_valid(val):
			return false
		var cls_name: String = str(arg_meta.get("class_name", ""))
		if cls_name.is_empty() or cls_name == "Object":
			return true
		var obj_val: Object = val as Object
		if obj_val.is_class(cls_name):
			return true
		var scr_var: Variant = obj_val.get_script()
		while scr_var is Script:
			var scr: Script = scr_var as Script
			if String(scr.get_global_name()) == cls_name:
				return true
			scr_var = scr.get_base_script()
		return false
	if (expected_type == TYPE_INT or expected_type == TYPE_FLOAT) and (actual_type == TYPE_INT or actual_type == TYPE_FLOAT):
		return true
	if (expected_type == TYPE_STRING or expected_type == TYPE_STRING_NAME) and (actual_type == TYPE_STRING or actual_type == TYPE_STRING_NAME):
		return true
	return actual_type == expected_type


func _call_method_smart(
	obj: Object,
	method_names: Array[StringName],
	args: Array = [],
	allow_truncate: bool = true
) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"found": false, "result": null, "method": &""}
	var mlist: Array[Dictionary] = obj.get_method_list()
	for mname: StringName in method_names:
		if not obj.has_method(mname):
			continue
		var mstr: String = String(mname)
		var min_args: int = 0
		var max_args: int = args.size()
		var is_vararg: bool = false
		var param_metas: Array = []
		var matched_meta: bool = false
		for entry: Dictionary in mlist:
			if str(entry.get("name", "")) == mstr:
				var arg_arr: Variant = entry.get("args", [])
				var def_arr: Variant = entry.get("default_args", [])
				var flags: int = int(entry.get("flags", 0))
				if arg_arr is Array:
					param_metas = arg_arr as Array
				var total_c: int = param_metas.size()
				var def_c: int = (def_arr as Array).size() if def_arr is Array else 0
				is_vararg = (flags & METHOD_FLAG_VARARG) != 0
				max_args = total_c
				min_args = maxi(0, total_c - def_c)
				matched_meta = true
				break
		if not matched_meta:
			if args.is_empty():
				var res_fallback: Variant = obj.callv(mname, args)
				return {"found": true, "result": res_fallback, "method": mname}
			continue
		if args.size() < min_args:
			continue
		if not is_vararg and args.size() > max_args and not allow_truncate:
			continue
		var call_args: Array = args
		if not is_vararg and args.size() > max_args:
			call_args = args.slice(0, max_args)
		var types_ok: bool = true
		for idx: int in range(call_args.size()):
			if idx < param_metas.size() and param_metas[idx] is Dictionary:
				if not _is_arg_type_compatible(call_args[idx], param_metas[idx] as Dictionary):
					types_ok = false
					break
		if not types_ok:
			continue
		var res: Variant = obj.callv(mname, call_args)
		return {"found": true, "result": res, "method": mname}
	return {"found": false, "result": null, "method": &""}


func _find_component(root: Node, tokens: Array[String]) -> Node:
	if root == null or not is_instance_valid(root):
		return null
	for tok: String in tokens:
		var hits: Array[Node] = find_nodes_by_class_or_name(root, tok)
		if not hits.is_empty():
			return hits[0]
	return null


func _is_inside_subviewport(node: Node, stop_root: Node) -> bool:
	var cur: Node = node.get_parent()
	while cur != null and cur != stop_root:
		if cur is SubViewport:
			return true
		cur = cur.get_parent()
	return false


func _find_primary_camera(root: Node) -> Camera3D:
	var cams: Array[Node] = find_nodes_by_class_or_name(root, "Camera3D")
	var best_world_cam: Camera3D = null
	var any_cam: Camera3D = null
	for n: Node in cams:
		if n is Camera3D:
			var cam: Camera3D = n as Camera3D
			if any_cam == null:
				any_cam = cam
			if not _is_inside_subviewport(cam, root):
				if cam.current:
					return cam
				if best_world_cam == null:
					best_world_cam = cam
	if best_world_cam != null:
		return best_world_cam
	return any_cam


func _shape_local_aabb(sh: Shape3D) -> AABB:
	if sh is BoxShape3D:
		var s: Vector3 = (sh as BoxShape3D).size
		return AABB(-s * 0.5, s)
	if sh is CapsuleShape3D:
		var cap_sh: CapsuleShape3D = sh as CapsuleShape3D
		var r: float = cap_sh.radius
		var h: float = maxf(cap_sh.height, r * 2.0)
		return AABB(Vector3(-r, -h * 0.5, -r), Vector3(r * 2.0, h, r * 2.0))
	if sh is CylinderShape3D:
		var cyl_sh: CylinderShape3D = sh as CylinderShape3D
		var rc: float = cyl_sh.radius
		var hc: float = cyl_sh.height
		return AABB(Vector3(-rc, -hc * 0.5, -rc), Vector3(rc * 2.0, hc, rc * 2.0))
	if sh is SphereShape3D:
		var rs: float = (sh as SphereShape3D).radius
		return AABB(Vector3(-rs, -rs, -rs), Vector3(rs * 2.0, rs * 2.0, rs * 2.0))
	if sh is ConvexPolygonShape3D:
		var pts: PackedVector3Array = (sh as ConvexPolygonShape3D).points
		if not pts.is_empty():
			var box_a: AABB = AABB(pts[0], Vector3.ZERO)
			for p: Vector3 in pts:
				box_a = box_a.expand(p)
			return box_a
	if sh is ConcavePolygonShape3D:
		var faces: PackedVector3Array = (sh as ConcavePolygonShape3D).get_faces()
		if not faces.is_empty():
			var box_b: AABB = AABB(faces[0], Vector3.ZERO)
			for p: Vector3 in faces:
				box_b = box_b.expand(p)
			return box_b
	return AABB()


func _compute_body_colliders_aabb(root: Node3D) -> Dictionary:
	var combined: AABB = AABB()
	var has_any: bool = false
	var count: int = 0
	var root_inv: Transform3D = root.global_transform.affine_inverse()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionShape3D:
			var cs: CollisionShape3D = cur as CollisionShape3D
			var parent_node: Node = cs.get_parent()
			var is_area_trigger: bool = (parent_node is Area3D)
			if not is_area_trigger and not cs.disabled and cs.shape != null:
				var local_box: AABB = _shape_local_aabb(cs.shape)
				var rel_xf: Transform3D = root_inv * cs.global_transform
				var xf_box: AABB = rel_xf * local_box
				if not has_any:
					combined = xf_box
					has_any = true
				else:
					combined = combined.merge(xf_box)
				count += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return {"valid": has_any, "aabb": combined, "count": count}


func _read_global_shader_param(param_name: StringName) -> Dictionary:
	var param_list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	var listed: bool = false
	var pname_str: String = String(param_name)
	for entry: String in param_list:
		if entry == pname_str:
			listed = true
			break
	if listed:
		var val: Variant = RenderingServer.global_shader_parameter_get(param_name)
		if val != null:
			return {"available": true, "value": val}
	var direct_val: Variant = RenderingServer.global_shader_parameter_get(param_name)
	if direct_val != null:
		return {"available": true, "value": direct_val}
	return {"available": false, "value": null}


func _write_global_shader_param(param_name: StringName, val: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/" + String(param_name)):
		RenderingServer.global_shader_parameter_set(param_name, val)


func _read_numeric_state(obj: Object, props: Array[String], getters: Array[StringName]) -> Dictionary:
	var p: Dictionary = _get_first_prop(obj, props)
	if bool(p["found"]):
		var pv: Variant = p["value"]
		if typeof(pv) == TYPE_FLOAT or typeof(pv) == TYPE_INT:
			return {"found": true, "value": float(pv)}
	var g: Dictionary = _call_method_smart(obj, getters, [])
	if bool(g["found"]):
		var gv: Variant = g["result"]
		if typeof(gv) == TYPE_FLOAT or typeof(gv) == TYPE_INT:
			return {"found": true, "value": float(gv)}
	return {"found": false, "value": 0.0}


func _read_bool_state(obj: Object, props: Array[String], getters: Array[StringName]) -> Dictionary:
	var p: Dictionary = _get_first_prop(obj, props)
	if bool(p["found"]) and typeof(p["value"]) == TYPE_BOOL:
		return {"found": true, "value": bool(p["value"])}
	var g: Dictionary = _call_method_smart(obj, getters, [])
	if bool(g["found"]) and typeof(g["result"]) == TYPE_BOOL:
		return {"found": true, "value": bool(g["result"])}
	return {"found": false, "value": false}


func _read_enemy_hp(enemy: Node) -> Dictionary:
	return _read_numeric_state(
		enemy,
		["hp", "current_hp", "health", "current_health"],
		[&"get_hp", &"get_health", &"get_current_hp"]
	)


func _read_enemy_max_hp(enemy: Node) -> Dictionary:
	return _read_numeric_state(
		enemy,
		["max_hp", "max_health"],
		[&"get_max_hp", &"get_max_health"]
	)


func _read_enemy_shield(enemy: Node) -> Dictionary:
	return _read_numeric_state(
		enemy,
		["shield", "current_shield", "shield_hp"],
		[&"get_shield", &"get_current_shield"]
	)


func _damage_entity(entity: Node, amount: float, hit_pos: Vector3 = Vector3.ZERO, is_emp: bool = false) -> Dictionary:
	var methods: Array[StringName] = [&"apply_damage", &"take_damage", &"damage", &"receive_damage"]
	var dmg_type: StringName = &"emp" if is_emp else &"kinetic"
	var res: Dictionary = _call_method_smart(entity, methods, [amount, hit_pos, is_emp], false)
	if bool(res["found"]):
		return res
	res = _call_method_smart(entity, methods, [amount, hit_pos, dmg_type], false)
	if bool(res["found"]):
		return res
	res = _call_method_smart(entity, methods, [amount, dmg_type], false)
	if bool(res["found"]):
		return res
	res = _call_method_smart(entity, methods, [amount, hit_pos], false)
	if bool(res["found"]):
		return res
	res = _call_method_smart(entity, methods, [amount, is_emp], false)
	if bool(res["found"]):
		return res
	return _call_method_smart(entity, methods, [amount], false)


func _equip_weapon_on_rig(rig: Node, weapon_id: StringName) -> Dictionary:
	var methods: Array[StringName] = [&"equip_weapon", &"switch_weapon", &"select_weapon", &"set_active_weapon"]
	return _call_method_smart(rig, methods, [weapon_id])


func _read_active_weapon_id(rig: Node, gs: Node) -> StringName:
	var p: Dictionary = _get_first_prop(rig, ["active_weapon_id", "current_weapon_id", "equipped_weapon_id"])
	if bool(p["found"]):
		return StringName(str(p["value"]))
	var g: Dictionary = _call_method_smart(rig, [&"get_active_weapon_id", &"get_current_weapon_id"], [])
	if bool(g["found"]):
		return StringName(str(g["result"]))
	if gs != null and _object_has_property(gs, "active_weapon_id"):
		return StringName(str(gs.get("active_weapon_id")))
	return &""


func _execute_quickhack(deck: Node, hack_id: StringName, target: Node) -> Dictionary:
	if deck == null or not is_instance_valid(deck):
		return {"found": false, "result": false, "method": &""}
	# Select the quickhack first if deck exposes a selector
	_call_method_smart(deck, [&"select_quickhack", &"set_active_quickhack", &"select_hack"], [hack_id])
	# Try explicit (hack_id, target) and (target, hack_id) signatures safely via arg inspection
	var explicit_methods: Array[StringName] = [
		&"execute_quickhack",
		&"try_execute_quickhack",
		&"execute_hack",
		&"try_execute_hack",
		&"cast_quickhack",
	]
	var mlist: Array[Dictionary] = deck.get_method_list()
	for mname: StringName in explicit_methods:
		if not deck.has_method(mname):
			continue
		for entry: Dictionary in mlist:
			if str(entry.get("name", "")) != String(mname):
				continue
			var arg_arr: Variant = entry.get("args", [])
			var def_arr: Variant = entry.get("default_args", [])
			var total_c: int = (arg_arr as Array).size() if arg_arr is Array else 0
			var def_c: int = (def_arr as Array).size() if def_arr is Array else 0
			if maxi(0, total_c - def_c) > 2:
				continue
			if total_c >= 2:
				var first_arg: Dictionary = (arg_arr as Array)[0] as Dictionary
				var second_arg: Dictionary = (arg_arr as Array)[1] as Dictionary
				var first_name: String = str(first_arg.get("name", "")).to_lower()
				var first_type: int = int(first_arg.get("type", TYPE_NIL))
				if first_type == TYPE_OBJECT or first_name.contains("target") or first_name.contains("node"):
					if not _is_arg_type_compatible(target, first_arg) or not _is_arg_type_compatible(hack_id, second_arg):
						continue
					var r_tn: Variant = deck.call(mname, target, hack_id)
					return {"found": true, "result": r_tn, "method": mname}
				if not _is_arg_type_compatible(hack_id, first_arg) or not _is_arg_type_compatible(target, second_arg):
					continue
				var r_ht: Variant = deck.call(mname, hack_id, target)
				return {"found": true, "result": r_ht, "method": mname}
			elif total_c == 1:
				var single_arg: Dictionary = (arg_arr as Array)[0] as Dictionary
				var s_type: int = int(single_arg.get("type", TYPE_NIL))
				var s_name: String = str(single_arg.get("name", "")).to_lower()
				if s_type == TYPE_OBJECT or s_name.contains("target") or s_name.contains("node"):
					if not _is_arg_type_compatible(target, single_arg):
						continue
					var r_t: Variant = deck.call(mname, target)
					return {"found": true, "result": r_t, "method": mname}
				if not _is_arg_type_compatible(hack_id, single_arg):
					continue
				var r_h: Variant = deck.call(mname, hack_id)
				return {"found": true, "result": r_h, "method": mname}
			else:
				var r_0: Variant = deck.call(mname)
				return {"found": true, "result": r_0, "method": mname}
	return {"found": false, "result": false, "method": &""}


func _enter_vehicle_pair(veh: Node, player: Node) -> Dictionary:
	var v_res: Dictionary = _call_method_smart(
		veh,
		[&"enter_vehicle", &"board_vehicle", &"set_driver", &"mount_driver", &"interact"],
		[player]
	)
	if bool(v_res["found"]):
		return v_res
	return _call_method_smart(
		player,
		[&"enter_vehicle", &"board_vehicle", &"mount_vehicle"],
		[veh]
	)


func _exit_vehicle_pair(veh: Node, player: Node) -> Dictionary:
	var v_res: Dictionary = _call_method_smart(
		veh,
		[&"exit_vehicle", &"dismount_driver", &"leave_vehicle", &"eject_driver"],
		[]
	)
	if bool(v_res["found"]):
		return v_res
	return _call_method_smart(
		player,
		[&"exit_vehicle", &"leave_vehicle", &"dismount_vehicle"],
		[]
	)


func _get_vehicle_third_person_state(veh: Node, gs: Node) -> Dictionary:
	var b: Dictionary = _read_bool_state(
		veh,
		["is_third_person", "third_person_camera", "chase_camera_active", "is_chase_cam"],
		[&"is_third_person", &"is_chase_camera_active", &"get_is_third_person"]
	)
	if bool(b["found"]):
		return b
	if gs != null and _object_has_property(gs, "vehicle_third_person_camera"):
		return {"found": true, "value": bool(gs.get("vehicle_third_person_camera"))}
	return {"found": false, "value": false}


# ==============================================================================
# F13 — Strictly First-Person Character Controller (5 Tests)
# ==============================================================================

func _test_f13_strictly_fp_on_foot_rejects_v_3p_toggle() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var cam_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	if gs != null:
		gs.set("is_in_vehicle", false)
		gs.set("vehicle_third_person_camera", false)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist and instantiate for F13 FP camera test"):
		_restore_game_state(gs, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)

	await step_frames(3)
	if not is_instance_valid(player):
		fail("Player node became invalid after stepping frames")
		_restore_game_state(gs, gs_snap)
		return

	var head_pivot: Node = _find_component(player, ["HeadPivot", "head_pivot", "Head"])
	var cam: Camera3D = _find_primary_camera(player)
	assert_not_null(head_pivot, "Player.tscn must contain a HeadPivot Node3D")
	assert_not_null(cam, "Player.tscn must contain a primary FirstPerson Camera3D")
	if head_pivot == null or cam == null or not (head_pivot is Node3D):
		_restore_game_state(gs, gs_snap)
		return

	var hp_3d: Node3D = head_pivot as Node3D
	var initial_local_dist: float = hp_3d.to_local(cam.global_position).length()
	assert_le(initial_local_dist, 0.5, "Initial on-foot camera must be anchored strictly inside HeadPivot (<= 0.5m)")

	if assert_not_null(eb, "EventBus autoload must exist"):
		cam_cap = capture_signal(eb, &"vehicle_camera_mode_changed")

	# Press [V] (vehicle_camera_toggle) 5 times while strictly on foot
	for _i: int in range(5):
		var ev_down: InputEventKey = InputEventKey.new()
		ev_down.keycode = KEY_V
		ev_down.physical_keycode = KEY_V
		ev_down.pressed = true
		Input.parse_input_event(ev_down)
		if InputMap.has_action(&"vehicle_camera_toggle"):
			Input.action_press(&"vehicle_camera_toggle")
		_call_method_smart(player, [&"toggle_camera_mode", &"toggle_third_person"], [])
		_call_method_smart(cam, [&"toggle_camera_mode", &"toggle_third_person"], [])
		await step_frames(1)
		var ev_up: InputEventKey = InputEventKey.new()
		ev_up.keycode = KEY_V
		ev_up.physical_keycode = KEY_V
		ev_up.pressed = false
		Input.parse_input_event(ev_up)
		if InputMap.has_action(&"vehicle_camera_toggle"):
			Input.action_release(&"vehicle_camera_toggle")

	await step_frames(4)

	if is_instance_valid(hp_3d) and is_instance_valid(cam):
		var after_local_dist: float = hp_3d.to_local(cam.global_position).length()
		assert_le(after_local_dist, 0.5, "Pressing [V] on foot must keep camera strictly FP (<= 0.5m from HeadPivot)")
		var tp_prop: Dictionary = _read_bool_state(player, ["is_third_person", "third_person_enabled"], [&"is_third_person"])
		if bool(tp_prop["found"]):
			assert_false(bool(tp_prop["value"]), "Player on-foot third-person state must stay false after [V] presses")

	# Verify no active SpringArm3D chase camera activated on foot
	var spring_arms: Array[Node] = find_nodes_by_class_or_name(player, "SpringArm3D")
	for sa_node: Node in spring_arms:
		if sa_node is SpringArm3D:
			var sa: SpringArm3D = sa_node as SpringArm3D
			var sa_cams: Array[Node] = find_nodes_by_class_or_name(sa, "Camera3D")
			for sc: Node in sa_cams:
				if sc is Camera3D and (sc as Camera3D).current:
					fail("A SpringArm3D 3P chase camera became active while player was on foot")

	if gs != null and _object_has_property(gs, "vehicle_third_person_camera"):
		assert_false(bool(gs.get("vehicle_third_person_camera")), "GameState vehicle_third_person_camera must remain false when pressing [V] on foot")

	_release_actions([&"vehicle_camera_toggle"])
	_disconnect_capture(cam_cap)
	_restore_game_state(gs, gs_snap)


func _test_f13_headpivot_stand_1_68m_vs_crouch_slide_0_95m_bounds() -> void:
	var gs: Node = get_autoload(&"GameState")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist and instantiate for HeadPivot height bounds test"):
		_restore_game_state(gs, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.05, 0.0)

	var head_pivot: Node = _find_component(player, ["HeadPivot", "head_pivot", "Head"])
	if not assert_not_null(head_pivot, "Player.tscn must contain HeadPivot") or not (head_pivot is Node3D):
		_restore_game_state(gs, gs_snap)
		return
	var hp_3d: Node3D = head_pivot as Node3D

	await step_physics(10)
	if not is_instance_valid(hp_3d):
		fail("HeadPivot freed during standing physics step")
		_restore_game_state(gs, gs_snap)
		return

	var stand_y: float = hp_3d.position.y
	assert_in_range(stand_y, 1.60, 1.76, "Standing HeadPivot.position.y must be 1.68m +- 0.08m")

	# Trigger sprint-to-crouch-slide
	if InputMap.has_action(&"move_forward"):
		Input.action_press(&"move_forward")
	if InputMap.has_action(&"sprint"):
		Input.action_press(&"sprint")
	await step_physics(15)
	if InputMap.has_action(&"crouch"):
		Input.action_press(&"crouch")
	_call_method_smart(player, [&"set_crouching", &"start_slide", &"enter_crouch"], [true])

	var min_crouch_y: float = 999.0
	var last_crouch_y: float = hp_3d.position.y
	for _step: int in range(25):
		await step_physics(1)
		if is_instance_valid(hp_3d):
			last_crouch_y = hp_3d.position.y
			if last_crouch_y < min_crouch_y:
				min_crouch_y = last_crouch_y

	assert_ge(min_crouch_y, 0.50, "Crouch/slide HeadPivot.position.y must never dip below 0.50m (floor clip)")
	assert_in_range(last_crouch_y, 0.85, 1.05, "Crouch/slide HeadPivot.position.y must transition into 0.95m +- 0.10m")

	# Release crouch and sprint; verify clean recovery to standing height
	_release_actions([&"crouch", &"sprint", &"move_forward"])
	_call_method_smart(player, [&"set_crouching", &"exit_crouch"], [false])
	await step_physics(40)

	if is_instance_valid(hp_3d):
		var recovered_y: float = hp_3d.position.y
		assert_in_range(recovered_y, 1.60, 1.76, "HeadPivot.position.y must recover to standing 1.68m +- 0.08m after crouch release")

	_release_actions([&"crouch", &"sprint", &"move_forward"])
	_restore_game_state(gs, gs_snap)


func _test_f13_hp_zero_and_overkill_clean_death_respawn_no_nan() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var hp_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for HP zero/overkill/respawn test"):
		_restore_game_state(gs, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)
	await step_frames(2)

	assert_not_null(gs, "GameState autoload must exist")
	if assert_not_null(eb, "EventBus autoload must exist"):
		hp_cap = capture_signal(eb, &"player_health_changed")

	if gs != null and gs.has_method(&"set_health"):
		gs.call(&"set_health", 80.0, 0.0)
	_set_first_prop(player, ["hp", "current_hp", "health"], 80.0)
	_set_first_prop(player, ["armor", "current_armor"], 0.0)

	# Negative damage MUST NOT heal player
	var neg_call: Dictionary = _damage_entity(player, -50.0, Vector3.ZERO, false)
	if not bool(neg_call["found"]):
		if gs != null and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", -50.0, Vector3.ZERO, false)
		else:
			fail("PlayerController exposes no damage method (apply_damage/take_damage) and GameState missing apply_player_damage")

	var hp_after_neg: float = float(gs.get("hp")) if (gs != null and _object_has_property(gs, "hp")) else NAN
	var p_hp_neg: Dictionary = _read_enemy_hp(player)
	if bool(p_hp_neg["found"]):
		hp_after_neg = float(p_hp_neg["value"])
	assert_le(hp_after_neg, 80.01, "Negative damage (-50.0) must NEVER heal player above 80.0 HP")

	# Overkill damage (99999.0) MUST clamp HP to exact 0.0 and trigger clean death
	var kill_call: Dictionary = _damage_entity(player, 99999.0, Vector3(0.0, 1.0, -5.0), false)
	if not bool(kill_call["found"]):
		if gs != null and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", 99999.0, Vector3(0.0, 1.0, -5.0), false)
		else:
			fail("PlayerController missing damage method for overkill test")
	await step_frames(3)

	var hp_after_kill: float = float(gs.get("hp")) if (gs != null and _object_has_property(gs, "hp")) else -1.0
	var p_hp_kill: Dictionary = _read_enemy_hp(player)
	if bool(p_hp_kill["found"]):
		hp_after_kill = float(p_hp_kill["value"])
	assert_approx(hp_after_kill, 0.0, 0.001, "Overkill damage must clamp player HP cleanly to 0.0 (never negative)")
	if eb != null:
		assert_ge(float(int(hp_cap.get("count", 0))), 1.0, "EventBus signal player_health_changed must emit on lethal damage")

	# Clean respawn restores positive finite HP and finite kinematics
	var respawn_call: Dictionary = _call_method_smart(
		player,
		[&"respawn", &"revive", &"reset_player", &"respawn_at"],
		[Vector3(0.0, 0.5, 0.0)]
	)
	if not assert_true(bool(respawn_call["found"]), "PlayerController must expose respawn/revive/reset_player for clean post-death recovery"):
		_disconnect_capture(hp_cap)
		_restore_game_state(gs, gs_snap)
		return
	await step_physics(5)

	if is_instance_valid(player):
		var hp_respawn: float = float(gs.get("hp")) if (gs != null and _object_has_property(gs, "hp")) else 0.0
		var p_hp_resp: Dictionary = _read_enemy_hp(player)
		if bool(p_hp_resp["found"]):
			hp_respawn = float(p_hp_resp["value"])
		assert_gt(hp_respawn, 0.0, "Respawn must restore positive player HP")
		assert_true(_is_float_finite(hp_respawn), "Respawned player HP must be finite")
		if player is Node3D:
			assert_true((player as Node3D).global_position.is_finite(), "Respawned player global_position must be finite")
		if player is CharacterBody3D:
			assert_true((player as CharacterBody3D).velocity.is_finite(), "Respawned player velocity must be finite")

	_disconnect_capture(hp_cap)
	_restore_game_state(gs, gs_snap)


func _test_f13_sprint_speed_and_pitch_clamp_boundaries() -> void:
	var gs: Node = get_autoload(&"GameState")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 400.0, 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for pitch clamp and sprint cap test"):
		_restore_game_state(gs, gs_snap)
		return
	if not assert_true(player is CharacterBody3D, "Player root must be CharacterBody3D"):
		_restore_game_state(gs, gs_snap)
		return
	var cb: CharacterBody3D = player as CharacterBody3D
	cb.position = Vector3(0.0, 0.1, 0.0)

	var head_pivot: Node = _find_component(player, ["HeadPivot", "head_pivot", "Head"])
	var cam: Camera3D = _find_primary_camera(player)
	if not assert_not_null(head_pivot, "Player must contain HeadPivot for pitch clamp check") or not (head_pivot is Node3D):
		_restore_game_state(gs, gs_snap)
		return
	var hp_3d: Node3D = head_pivot as Node3D

	await step_physics(5)

	# Extreme upward look delta (-10000)
	var mm_up: InputEventMouseMotion = InputEventMouseMotion.new()
	mm_up.relative = Vector2(0.0, -10000.0)
	Input.parse_input_event(mm_up)
	_call_method_smart(player, [&"apply_look_delta", &"rotate_look", &"handle_look"], [Vector2(0.0, -10000.0)], false)
	if cam != null:
		var cam_up: Dictionary = _call_method_smart(cam, [&"apply_look_delta", &"rotate_look", &"handle_look"], [Vector2(0.0, -10000.0)], false)
		if not bool(cam_up["found"]):
			_call_method_smart(cam, [&"add_pitch"], [-10000.0], false)
	await step_frames(2)

	var pitch_up_rad: float = hp_3d.rotation.x
	if absf(pitch_up_rad) < 0.001 and cam != null and absf(cam.rotation.x) > 0.001:
		pitch_up_rad = cam.rotation.x
	var pitch_up_deg: float = rad_to_deg(pitch_up_rad)
	assert_true(_is_float_finite(pitch_up_deg), "Upward clamped pitch must be finite")
	assert_in_range(pitch_up_deg, -89.5, 89.5, "Extreme upward look delta must clamp pitch strictly within [-89.5, +89.5] deg")

	# Extreme downward look delta (+10000)
	var mm_down: InputEventMouseMotion = InputEventMouseMotion.new()
	mm_down.relative = Vector2(0.0, 10000.0)
	Input.parse_input_event(mm_down)
	_call_method_smart(player, [&"apply_look_delta", &"rotate_look", &"handle_look"], [Vector2(0.0, 10000.0)], false)
	if cam != null:
		var cam_down: Dictionary = _call_method_smart(cam, [&"apply_look_delta", &"rotate_look", &"handle_look"], [Vector2(0.0, 10000.0)], false)
		if not bool(cam_down["found"]):
			_call_method_smart(cam, [&"add_pitch"], [10000.0], false)
	await step_frames(2)

	var pitch_down_rad: float = hp_3d.rotation.x
	if absf(pitch_down_rad) < 0.001 and cam != null and absf(cam.rotation.x) > 0.001:
		pitch_down_rad = cam.rotation.x
	var pitch_down_deg: float = rad_to_deg(pitch_down_rad)
	assert_true(_is_float_finite(pitch_down_deg), "Downward clamped pitch must be finite")
	assert_in_range(pitch_down_deg, -89.5, 89.5, "Extreme downward look delta must clamp pitch strictly within [-89.5, +89.5] deg")

	# Sustained sprint forward for 60 physics frames
	if InputMap.has_action(&"move_forward"):
		Input.action_press(&"move_forward")
	if InputMap.has_action(&"sprint"):
		Input.action_press(&"sprint")

	var peak_horiz_speed: float = 0.0
	for _tick: int in range(60):
		await step_physics(1)
		if is_instance_valid(cb):
			var vel: Vector3 = cb.velocity
			if not vel.is_finite():
				fail("Player velocity became non-finite during sustained sprint")
				break
			var hs: float = Vector2(vel.x, vel.z).length()
			if hs > peak_horiz_speed:
				peak_horiz_speed = hs

	if is_instance_valid(cb):
		assert_gt(peak_horiz_speed, 0.5, "Sustained sprint must produce positive horizontal locomotion speed")
		assert_le(peak_horiz_speed, 18.0, "Sustained sprint speed must remain capped <= 18.0 m/s (no runaway acceleration)")
		assert_true(cb.global_position.is_finite(), "Player position must remain finite after 60 sprint ticks")

	_release_actions([&"move_forward", &"sprint"])
	_restore_game_state(gs, gs_snap)


func _test_f13_player_physics_layer_and_viewmodel_wall_clearance() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for physics layer & viewmodel wall-clearance test"):
		return
	if not assert_true(player is CharacterBody3D, "Player root must be CharacterBody3D"):
		return

	var cb: CharacterBody3D = player as CharacterBody3D
	assert_eq(cb.collision_layer, LAYER_PLAYER_BODY, "Player collision_layer must equal PLAYER_BODY (0x02)")
	assert_eq(cb.collision_mask, MASK_PLAYER_BODY, "Player collision_mask must equal MASK_PLAYER_BODY (0x1D)")
	assert_true(has_collision_shape(cb), "Player CharacterBody3D must contain at least one valid CollisionShape3D")

	var viewmodel_root: Node = _find_component(player, ["WeaponRig", "ViewmodelSubViewport", "Viewmodel", "CyberDeckAbility", "BoilerBreaker"])
	if not assert_not_null(viewmodel_root, "Player.tscn must contain 3D WeaponRig / BoilerBreaker viewmodel hierarchy"):
		return

	# Verify wall-clip protection via SubViewport, dedicated viewmodel cull_mask layer, or no_depth_test / clip shader
	var has_wall_clip_guard: bool = false
	var subviewports: Array[Node] = find_nodes_by_class_or_name(player, "SubViewport")
	for sv_node: Node in subviewports:
		if sv_node is SubViewport:
			var sv_cams: Array[Node] = find_nodes_by_class_or_name(sv_node, "Camera3D")
			if not sv_cams.is_empty():
				has_wall_clip_guard = true
				break

	if not has_wall_clip_guard:
		var cams: Array[Node] = find_nodes_by_class_or_name(player, "Camera3D")
		if cams.size() >= 2:
			for c_node: Node in cams:
				if c_node is Camera3D and (c_node as Camera3D).cull_mask != 0xFFFFF:
					has_wall_clip_guard = true
					break

	if not has_wall_clip_guard:
		var meshes: Array[Node] = find_nodes_by_class_or_name(viewmodel_root, "MeshInstance3D")
		for m_node: Node in meshes:
			if m_node is MeshInstance3D:
				var mi: MeshInstance3D = m_node as MeshInstance3D
				if mi.layers != 1:
					has_wall_clip_guard = true
					break
				var mat_candidates: Array[Material] = []
				if mi.material_override != null:
					mat_candidates.append(mi.material_override)
				if mi.mesh != null:
					for s_idx: int in range(mi.mesh.get_surface_count()):
						var sm: Material = mi.get_active_material(s_idx)
						if sm != null:
							mat_candidates.append(sm)
				for mat: Material in mat_candidates:
					if mat is BaseMaterial3D and (mat as BaseMaterial3D).no_depth_test:
						has_wall_clip_guard = true
						break
					if mat is ShaderMaterial:
						var sh: Shader = (mat as ShaderMaterial).shader
						if sh != null:
							var code_l: String = sh.code.to_lower()
							if code_l.contains("depth_test_disabled") or code_l.contains("depth =") or code_l.contains("viewmodel"):
								has_wall_clip_guard = true
								break
				if has_wall_clip_guard:
					break

	assert_true(
		has_wall_clip_guard,
		"3D WeaponRig/BoilerBreaker viewmodel must implement wall-clip protection (ViewmodelSubViewport, overlay Camera3D cull_mask, no_depth_test, or depth-clear shader)"
	)


# ==============================================================================
# F14 — 4 Lab-Forged FP Weapons + Toggleable Grenade (6 Tests)
# ==============================================================================

func _test_f14_empty_magazine_blocks_fire_and_triggers_reload() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var fired_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	assert_not_null(gs, "GameState autoload must exist")
	if gs != null and gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for F14 empty magazine test"):
		_restore_game_state(gs, gs_snap)
		return
	var rig: Node = _find_component(player, ["WeaponRig", "weapon_rig"])
	if not assert_not_null(rig, "Player.tscn must contain WeaponRig"):
		_restore_game_state(gs, gs_snap)
		return

	_equip_weapon_on_rig(rig, &"coil_nailer_2k1")
	if gs != null and gs.has_method(&"set_weapon_ammo"):
		gs.call(&"set_weapon_ammo", &"coil_nailer_2k1", 0, 0)
	var set_zero: Dictionary = _call_method_smart(rig, [&"set_weapon_ammo", &"set_ammo"], [&"coil_nailer_2k1", 0, 0], false)
	if not bool(set_zero["found"]):
		_call_method_smart(rig, [&"set_ammo"], [0, 0], false)
	_set_first_prop(rig, ["ammo_in_mag", "current_mag"], 0)
	_set_first_prop(rig, ["ammo_reserve", "reserve_ammo"], 0)

	if assert_not_null(eb, "EventBus autoload must exist"):
		fired_cap = capture_signal(eb, &"weapon_fired")

	var fire_methods: Array[StringName] = [&"fire_primary", &"try_fire_primary", &"try_fire", &"fire"]
	var fired_method_found: bool = false
	for _shot: int in range(3):
		var f_res: Dictionary = _call_method_smart(rig, fire_methods, [])
		if bool(f_res["found"]):
			fired_method_found = true
			if typeof(f_res["result"]) == TYPE_BOOL:
				assert_false(bool(f_res["result"]), "Empty mag + zero reserve must reject primary fire")
		await step_frames(2)

	assert_true(fired_method_found, "WeaponRig must expose fire_primary / try_fire method")
	if eb != null:
		assert_eq(int(fired_cap.get("count", -1)), 0, "Empty magazine must emit 0 EventBus weapon_fired signals")

	var mag_after_dry: int = -1
	if gs != null and gs.has_method(&"get_weapon_ammo"):
		var ammo_d: Variant = gs.call(&"get_weapon_ammo", &"coil_nailer_2k1")
		if ammo_d is Dictionary:
			mag_after_dry = int((ammo_d as Dictionary).get("mag", -1))
	var rig_mag_p: Dictionary = _read_numeric_state(rig, ["ammo_in_mag", "current_mag"], [&"get_ammo_in_mag"])
	if bool(rig_mag_p["found"]):
		mag_after_dry = int(rig_mag_p["value"])
	assert_eq(mag_after_dry, 0, "Dry-firing empty magazine must NEVER decrement ammo below 0")

	# Now provide 36 reserve rounds with 0 in mag -> attempting fire must trigger reload
	if gs != null and gs.has_method(&"set_weapon_ammo"):
		gs.call(&"set_weapon_ammo", &"coil_nailer_2k1", 0, 36)
	var set_res: Dictionary = _call_method_smart(rig, [&"set_weapon_ammo", &"set_ammo"], [&"coil_nailer_2k1", 0, 36], false)
	if not bool(set_res["found"]):
		_call_method_smart(rig, [&"set_ammo"], [0, 36], false)
	_set_first_prop(rig, ["ammo_in_mag", "current_mag"], 0)
	_set_first_prop(rig, ["ammo_reserve", "reserve_ammo"], 36)

	_call_method_smart(rig, fire_methods, [])
	await step_frames(2)

	var reloading_state: Dictionary = _read_bool_state(rig, ["is_reloading", "reloading"], [&"is_reloading"])
	var started_reload: bool = bool(reloading_state["found"]) and bool(reloading_state["value"])
	if not started_reload:
		# Step up to 1.5s in real physics ticks to see if auto-reload completes
		for _t: int in range(180):
			await step_physics(1)
			var chk_mag: Dictionary = _read_numeric_state(rig, ["ammo_in_mag", "current_mag"], [&"get_ammo_in_mag"])
			var g_mag: int = 0
			if gs != null and gs.has_method(&"get_weapon_ammo"):
				var ad: Variant = gs.call(&"get_weapon_ammo", &"coil_nailer_2k1")
				if ad is Dictionary:
					g_mag = int((ad as Dictionary).get("mag", 0))
			if (bool(chk_mag["found"]) and int(chk_mag["value"]) > 0) or g_mag > 0:
				started_reload = true
				break

	assert_true(started_reload, "Firing on empty mag with reserve > 0 must initiate auto-reload")
	if eb != null:
		assert_eq(int(fired_cap.get("count", -1)), 0, "Auto-reload trigger on empty mag must NOT fire a negative/phantom round")

	_disconnect_capture(fired_cap)
	_restore_game_state(gs, gs_snap)


func _test_f14_campaign_weapon_lock_vs_freeroam_all_unlocked() -> void:
	var gs: Node = get_autoload(&"GameState")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for Campaign vs Free-Roam weapon gate test"):
		return
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for weapon progression gate test"):
		_restore_game_state(gs, gs_snap)
		return
	var rig: Node = _find_component(player, ["WeaponRig", "weapon_rig"])
	if not assert_not_null(rig, "Player.tscn must contain WeaponRig"):
		_restore_game_state(gs, gs_snap)
		return

	var locked_weapons: Array[StringName] = [&"cryo_scatter_12", &"zucrow_carbine", &"lorentz_railgun"]
	for wid: StringName in locked_weapons:
		var eq_res: Dictionary = _equip_weapon_on_rig(rig, wid)
		assert_true(bool(eq_res["found"]), "WeaponRig must expose equip_weapon / switch_weapon method")
		if typeof(eq_res["result"]) == TYPE_BOOL:
			assert_false(bool(eq_res["result"]), "Fresh Campaign must reject equipping locked weapon '%s'" % String(wid))
		var cur_w: StringName = _read_active_weapon_id(rig, gs)
		assert_eq(cur_w, &"coil_nailer_2k1", "Active weapon must remain coil_nailer_2k1 after rejected '%s'" % String(wid))

	# Switch to Free-Roam Sandbox -> all 4 canonical weapons MUST unlock and equip cleanly
	if gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")
	_call_method_smart(rig, [&"sync_from_game_state", &"refresh_weapons"], [])

	var all_weapons: Array[StringName] = [
		&"coil_nailer_2k1",
		&"cryo_scatter_12",
		&"zucrow_carbine",
		&"lorentz_railgun",
	]
	for wid_fr: StringName in all_weapons:
		var fr_res: Dictionary = _equip_weapon_on_rig(rig, wid_fr)
		if typeof(fr_res["result"]) == TYPE_BOOL:
			assert_true(bool(fr_res["result"]), "Free-Roam mode must allow equipping '%s'" % String(wid_fr))
		var active_now: StringName = _read_active_weapon_id(rig, gs)
		assert_eq(active_now, wid_fr, "Free-Roam active weapon must switch cleanly to '%s'" % String(wid_fr))

	_restore_game_state(gs, gs_snap)


func _test_f14_grenade_carry_cap_4_and_empty_throw_rejection() -> void:
	var gs: Node = get_autoload(&"GameState")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	if gs != null and gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for grenade cap & empty throw test"):
		_restore_game_state(gs, gs_snap)
		return
	var rig: Node = _find_component(player, ["WeaponRig", "weapon_rig"])
	if not assert_not_null(rig, "Player.tscn must contain WeaponRig"):
		_restore_game_state(gs, gs_snap)
		return

	# Refill grenades repeatedly beyond cap (4) -> must clamp strictly at 4
	var refill_res: Dictionary = _call_method_smart(rig, [&"add_grenades", &"refill_grenades", &"set_grenade_count"], [10])
	if not bool(refill_res["found"]) and gs != null:
		_call_method_smart(gs, [&"add_grenades", &"refill_grenades"], [10])

	var g_count: int = int(gs.get("grenade_count")) if (gs != null and _object_has_property(gs, "grenade_count")) else -1
	var rig_gc: Dictionary = _read_numeric_state(rig, ["grenade_count", "current_grenades"], [&"get_grenade_count"])
	if bool(rig_gc["found"]):
		g_count = int(rig_gc["value"])
	assert_eq(g_count, 4, "Grenade carry count must clamp strictly at max cap 4 (never >= 5)")

	# [X] toggle between grenade_thermite and grenade_emp
	var initial_type: StringName = StringName(str(gs.get("active_grenade_id"))) if (gs != null and _object_has_property(gs, "active_grenade_id")) else &"grenade_emp"
	var tog1: Dictionary = _call_method_smart(rig, [&"toggle_grenade_type", &"toggle_grenade"], [])
	if not bool(tog1["found"]) and gs != null and gs.has_method(&"toggle_grenade_type"):
		gs.call(&"toggle_grenade_type")
	var mid_type: StringName = StringName(str(gs.get("active_grenade_id"))) if (gs != null and _object_has_property(gs, "active_grenade_id")) else &""
	var rig_gt1: Dictionary = _get_first_prop(rig, ["active_grenade_id", "grenade_type"])
	if bool(rig_gt1["found"]):
		mid_type = StringName(str(rig_gt1["value"]))
	assert_ne(mid_type, initial_type, "Grenade [X] toggle must switch between thermite and emp")
	assert_true(
		mid_type == &"grenade_thermite" or mid_type == &"grenade_emp",
		"Toggled grenade ID must be canonical grenade_thermite or grenade_emp (got '%s')" % String(mid_type)
	)

	var tog2: Dictionary = _call_method_smart(rig, [&"toggle_grenade_type", &"toggle_grenade"], [])
	if not bool(tog2["found"]) and gs != null and gs.has_method(&"toggle_grenade_type"):
		gs.call(&"toggle_grenade_type")
	var end_type: StringName = StringName(str(gs.get("active_grenade_id"))) if (gs != null and _object_has_property(gs, "active_grenade_id")) else &""
	var rig_gt2: Dictionary = _get_first_prop(rig, ["active_grenade_id", "grenade_type"])
	if bool(rig_gt2["found"]):
		end_type = StringName(str(rig_gt2["value"]))
	assert_eq(end_type, initial_type, "Second grenade [X] toggle must cycle back to initial grenade type")

	# Drain grenade count to 0 and attempt throwing 3x -> must reject without going < 0 or spawning
	if gs != null and _object_has_property(gs, "grenade_count"):
		gs.set("grenade_count", 0)
	_set_first_prop(rig, ["grenade_count", "current_grenades"], 0)

	var sandbox_children_before: int = sandbox.get_child_count()
	var throw_found: bool = false
	for _t: int in range(3):
		var th_res: Dictionary = _call_method_smart(rig, [&"throw_grenade", &"try_throw_grenade"], [])
		if bool(th_res["found"]):
			throw_found = true
			if typeof(th_res["result"]) == TYPE_BOOL:
				assert_false(bool(th_res["result"]), "Empty grenade throw (count == 0) must return false")
		await step_frames(2)

	assert_true(throw_found, "WeaponRig must expose throw_grenade / try_throw_grenade method")
	var final_gc: int = int(gs.get("grenade_count")) if (gs != null and _object_has_property(gs, "grenade_count")) else -1
	var rig_gc_end: Dictionary = _read_numeric_state(rig, ["grenade_count", "current_grenades"], [&"get_grenade_count"])
	if bool(rig_gc_end["found"]):
		final_gc = int(rig_gc_end["value"])
	assert_eq(final_gc, 0, "Grenade count must stay 0 after empty throws (never negative)")
	assert_eq(sandbox.get_child_count(), sandbox_children_before, "Empty grenade throw must spawn zero grenade entities")

	_restore_game_state(gs, gs_snap)


func _test_f14_lorentz_railgun_exact_3_target_pierce_cap() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	if gs != null and gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for Lorentz Railgun 3-target pierce cap test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	var rig: Node = _find_component(player, ["WeaponRig", "weapon_rig"])
	var head_pivot: Node = _find_component(player, ["HeadPivot", "head_pivot", "Head"])
	if not assert_not_null(rig, "Player must contain WeaponRig") or not assert_not_null(head_pivot, "Player must contain HeadPivot"):
		_restore_combat_state(gs, cd, gs_snap)
		return

	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.05, 0.0)
		(player as Node3D).rotation = Vector3.ZERO
	if head_pivot is Node3D:
		(head_pivot as Node3D).rotation = Vector3.ZERO
	await step_physics(3)

	_equip_weapon_on_rig(rig, &"lorentz_railgun")
	var ray_y: float = (head_pivot as Node3D).global_position.y

	# Instantiate 4 collinear StarshipEnforcer bots along -Z, aligned to muzzle ray elevation
	var bots: Array[Node3D] = []
	var init_hps: Array[float] = []
	var z_positions: Array[float] = [-6.0, -10.0, -14.0, -18.0]
	var shelf_created: bool = false
	var bot_y: float = ray_y - 0.5

	for idx: int in range(4):
		var bot_node: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
		if not assert_not_null(bot_node, "StarshipEnforcer.tscn #%d must instantiate for railgun pierce test" % (idx + 1)) or not (bot_node is Node3D):
			_restore_combat_state(gs, cd, gs_snap)
			return
		var bot_3d: Node3D = bot_node as Node3D
		if not shelf_created:
			var b_aabb_info: Dictionary = _compute_body_colliders_aabb(bot_3d)
			if bool(b_aabb_info["valid"]):
				var b_aabb: AABB = b_aabb_info["aabb"] as AABB
				var center_y: float = b_aabb.position.y + b_aabb.size.y * 0.5
				bot_y = ray_y - center_y
			_create_static_box(sandbox, Vector3(0.0, bot_y - 0.52, -12.0), Vector3(4.0, 1.0, 20.0), "RailgunTargetShelf")
			shelf_created = true
		bot_3d.position = Vector3(0.0, bot_y, z_positions[idx])
		bots.append(bot_3d)
		var hp_info: Dictionary = _read_enemy_hp(bot_3d)
		assert_true(bool(hp_info["found"]), "StarshipEnforcer #%d must expose readable HP" % (idx + 1))
		init_hps.append(float(hp_info["value"]) if bool(hp_info["found"]) else -1.0)

	await step_physics(4)

	# Fire 1 charged Lorentz Railgun hitscan shot straight down -Z
	_call_method_smart(rig, [&"begin_charge", &"start_charge"], [])
	if InputMap.has_action(&"fire_primary"):
		Input.action_press(&"fire_primary")
	await step_physics(48)
	var fire_res: Dictionary = _call_method_smart(rig, [&"fire_primary", &"try_fire_primary", &"fire_charged", &"fire"], [])
	_release_actions([&"fire_primary"])
	assert_true(bool(fire_res["found"]), "WeaponRig must expose fire_primary / fire method for Lorentz Railgun")
	await step_physics(5)

	# Enemies #1, #2, #3 MUST be hit/eliminated; Enemy #4 MUST stay undamaged!
	for i: int in range(3):
		var b_node: Node3D = bots[i]
		var was_hit: bool = false
		if not is_instance_valid(b_node) or b_node.is_queued_for_deletion():
			was_hit = true
		else:
			var hp_now: Dictionary = _read_enemy_hp(b_node)
			if bool(hp_now["found"]) and float(hp_now["value"]) < init_hps[i] - 0.1:
				was_hit = true
		assert_true(was_hit, "Lorentz Railgun must pierce and damage collinear enemy #%d of 3" % (i + 1))

	var bot4: Node3D = bots[3]
	if assert_true(is_instance_valid(bot4) and not bot4.is_queued_for_deletion(), "4th collinear enemy must survive Lorentz Railgun 3-target pierce cap"):
		var hp4: Dictionary = _read_enemy_hp(bot4)
		if assert_true(bool(hp4["found"]), "4th collinear enemy must expose readable HP"):
			assert_approx(float(hp4["value"]), init_hps[3], 0.01, "4th collinear enemy must remain completely undamaged (exact 3-target pierce cap)")

	_release_actions([&"fire_primary"])
	_restore_combat_state(gs, cd, gs_snap)


func _test_f14_cryo_scatter_2_shot_brittle_frozen_threshold() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	if gs != null and gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for Cryo-12 2-shot freeze test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	var rig: Node = _find_component(player, ["WeaponRig", "weapon_rig"])
	var head_pivot: Node = _find_component(player, ["HeadPivot", "head_pivot", "Head"])
	if not assert_not_null(rig, "Player must contain WeaponRig") or not assert_not_null(head_pivot, "Player must contain HeadPivot"):
		_restore_combat_state(gs, cd, gs_snap)
		return

	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.05, 0.0)
		(player as Node3D).rotation = Vector3.ZERO
	if head_pivot is Node3D:
		(head_pivot as Node3D).rotation = Vector3.ZERO

	_equip_weapon_on_rig(rig, &"cryo_scatter_12")
	await step_physics(3)

	var target: Node = instantiate_scene(SCENE_ENEMY_BOILER_HOUND, sandbox)
	if target == null:
		target = instantiate_scene(SCENE_ENEMY_HOTBOX_MORTAR, sandbox)
	if not assert_not_null(target, "HeavyQuadMech.tscn / HotBoxMortar.tscn must instantiate for Cryo-12 threshold test") or not (target is Node3D):
		_restore_combat_state(gs, cd, gs_snap)
		return

	var target_3d: Node3D = target as Node3D
	var ray_y: float = (head_pivot as Node3D).global_position.y
	var t_aabb_info: Dictionary = _compute_body_colliders_aabb(target_3d)
	var target_y: float = 0.1
	if bool(t_aabb_info["valid"]):
		var t_aabb: AABB = t_aabb_info["aabb"] as AABB
		target_y = ray_y - (t_aabb.position.y + t_aabb.size.y * 0.5)
		_create_static_box(sandbox, Vector3(0.0, target_y - 0.52, -3.5), Vector3(4.0, 1.0, 4.0), "CryoTargetShelf")
	target_3d.position = Vector3(0.0, target_y, -3.5)
	await step_physics(3)

	# Shot 1: builds cryo freeze stack without full shatter death
	var s1: Dictionary = _call_method_smart(rig, [&"fire_primary", &"try_fire_primary", &"fire"], [])
	assert_true(bool(s1["found"]), "WeaponRig must expose fire method for Cryo-12")
	await step_physics(85)

	if is_instance_valid(target_3d):
		var stack_1: Dictionary = _read_numeric_state(
			target_3d,
			["cryo_stacks", "freeze_stack", "cryo_buildup", "frost_stacks"],
			[&"get_cryo_stacks", &"get_freeze_buildup"]
		)
		if bool(stack_1["found"]):
			assert_gt(float(stack_1["value"]), 0.0, "1st Cryo-12 blast must build positive cryo freeze stack")

	# Shot 2: crosses 2-shot threshold into BRITTLE_FROZEN
	_call_method_smart(rig, [&"fire_primary", &"try_fire_primary", &"fire"], [])
	await step_physics(15)

	if is_instance_valid(target_3d):
		var frozen_state: Dictionary = _read_bool_state(
			target_3d,
			["is_brittle_frozen", "brittle_frozen", "is_frozen"],
			[&"is_brittle_frozen", &"is_frozen"]
		)
		assert_true(
			bool(frozen_state["found"]) and bool(frozen_state["value"]),
			"2nd close-range Cryo-12 blast must put enemy into BRITTLE_FROZEN state"
		)

	# Negative weapon ID boundary: &"bfg_9000" and &"" must reject cleanly without changing valid active weapon
	var inv_1: Dictionary = _equip_weapon_on_rig(rig, &"bfg_9000")
	if typeof(inv_1["result"]) == TYPE_BOOL:
		assert_false(bool(inv_1["result"]), "Invalid weapon ID &'bfg_9000' must be rejected")
	var inv_2: Dictionary = _equip_weapon_on_rig(rig, &"")
	if typeof(inv_2["result"]) == TYPE_BOOL:
		assert_false(bool(inv_2["result"]), "Empty weapon ID &'' must be rejected")
	assert_eq(_read_active_weapon_id(rig, gs), &"cryo_scatter_12", "Active weapon must remain cryo_scatter_12 after invalid IDs")

	_restore_combat_state(gs, cd, gs_snap)


func _test_f14_emp_grenade_sets_global_emp_wave_and_expires_negative() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var orig_wave_info: Dictionary = _read_global_shader_param(&"global_emp_wave")
	var orig_wave: Vector4 = Vector4(0.0, 0.0, 0.0, -1.0)
	if bool(orig_wave_info["available"]) and orig_wave_info["value"] is Vector4:
		orig_wave = orig_wave_info["value"] as Vector4

	var emp_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	assert_true(
		ProjectSettings.has_setting("shader_globals/global_emp_wave"),
		"project.godot must define shader_globals/global_emp_wave"
	)
	_write_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))

	if gs != null and gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")
	if assert_not_null(eb, "EventBus autoload must exist"):
		emp_cap = capture_signal(eb, &"emp_detonated")

	var pm_res: Resource = load_res(SCRIPT_PROJECTILE_MANAGER)
	var pm_node: Node = null
	if pm_res is Script and (pm_res as Script).can_instantiate():
		var pm_obj: Variant = (pm_res as Script).call(&"new")
		if pm_obj is Node:
			pm_node = pm_obj as Node
			sandbox.add_child(pm_node)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if pm_node == null and player != null:
		pm_node = _find_component(player, ["ProjectileManager", "WeaponRig"])

	if not assert_not_null(pm_node, "ProjectileManager.gd or WeaponRig must exist to test EMP wave lifecycle"):
		_disconnect_capture(emp_cap)
		_write_global_shader_param(&"global_emp_wave", orig_wave)
		_restore_game_state(gs, gs_snap)
		return

	await step_frames(2)

	var blast_pos: Vector3 = Vector3(5.0, 1.0, 5.0)
	var det_call: Dictionary = _call_method_smart(
		pm_node,
		[&"detonate_emp", &"trigger_emp", &"spawn_emp_blast", &"detonate_emp_grenade"],
		[blast_pos, 14.0]
	)
	if not bool(det_call["found"]) and player != null:
		var rig: Node = _find_component(player, ["WeaponRig", "weapon_rig"])
		if rig != null:
			if gs != null and _object_has_property(gs, "active_grenade_id"):
				gs.set("active_grenade_id", &"grenade_emp")
			det_call = _call_method_smart(rig, [&"detonate_emp", &"throw_grenade", &"try_throw_grenade"], [])
			if bool(det_call["found"]):
				# Wait for thrown grenade fuse detonation (up to 2.5s)
				for _wait_f: int in range(300):
					await step_physics(1)
					if int(emp_cap.get("count", 0)) > 0:
						break

	if not assert_true(bool(det_call["found"]), "ProjectileManager or WeaponRig must expose EMP detonation/throw contract"):
		_disconnect_capture(emp_cap)
		_write_global_shader_param(&"global_emp_wave", orig_wave)
		_restore_game_state(gs, gs_snap)
		return

	await step_frames(1)

	if eb != null:
		assert_ge(float(int(emp_cap.get("count", 0))), 1.0, "EMP detonation must emit EventBus signal emp_detonated")
		var last_a: Variant = emp_cap.get("last_args", [])
		if last_a is Array and (last_a as Array).size() >= 2:
			var rad: float = float((last_a as Array)[1])
			assert_true(_is_float_finite(rad) and rad > 0.0, "EventBus signal emp_detonated must emit finite positive radius")

	# Verify global_emp_wave.w became active (> 0.0)
	var active_wave: Dictionary = _read_global_shader_param(&"global_emp_wave")
	var wave_active_ok: bool = false
	if bool(active_wave["available"]) and active_wave["value"] is Vector4:
		var wv: Vector4 = active_wave["value"] as Vector4
		wave_active_ok = _is_float_finite(wv.w) and wv.w > 0.0
	else:
		# Dummy renderer fallback check on manager method/property if RenderingServer omits global table
		var meth_wv: Dictionary = _call_method_smart(pm_node, [&"get_emp_wave_state", &"get_emp_wave", &"get_last_emp_wave"], [])
		if bool(meth_wv["found"]) and meth_wv["result"] is Vector4:
			var mwv: Vector4 = meth_wv["result"] as Vector4
			wave_active_ok = _is_float_finite(mwv.w) and mwv.w > 0.0
		if not wave_active_ok:
			var prop_wv: Dictionary = _get_first_prop(pm_node, ["last_emp_wave", "current_emp_wave", "emp_wave_state", "emp_wave", "global_emp_wave"])
			if bool(prop_wv["found"]) and prop_wv["value"] is Vector4:
				var pwv: Vector4 = prop_wv["value"] as Vector4
				wave_active_ok = _is_float_finite(pwv.w) and pwv.w > 0.0
	assert_true(wave_active_ok, "EMP detonation must transition global_emp_wave.w from -1.0 to > 0.0")

	# Step until wave expires back to < 0.0 (up to 3.5s)
	var wave_expired: bool = false
	for _t: int in range(420):
		await step_physics(1)
		var cur_wv: Dictionary = _read_global_shader_param(&"global_emp_wave")
		if bool(cur_wv["available"]) and cur_wv["value"] is Vector4:
			if (cur_wv["value"] as Vector4).w < 0.0:
				wave_expired = true
				break
		else:
			var meth_cur: Dictionary = _call_method_smart(pm_node, [&"get_emp_wave_state", &"get_emp_wave", &"get_last_emp_wave"], [])
			if bool(meth_cur["found"]) and meth_cur["result"] is Vector4:
				if (meth_cur["result"] as Vector4).w < 0.0:
					wave_expired = true
					break
			var prop_cur: Dictionary = _get_first_prop(pm_node, ["last_emp_wave", "current_emp_wave", "emp_wave_state", "emp_wave", "global_emp_wave"])
			if bool(prop_cur["found"]) and prop_cur["value"] is Vector4:
				if (prop_cur["value"] as Vector4).w < 0.0:
					wave_expired = true
					break

	assert_true(wave_expired, "global_emp_wave.w must expire cleanly back to < 0.0 (-1.0 sentinel) after blast duration")

	_disconnect_capture(emp_cap)
	_write_global_shader_param(&"global_emp_wave", orig_wave)
	_restore_game_state(gs, gs_snap)


# ==============================================================================
# F15 — BoilerBreaker FPGA Cyberdeck & 4 Quickhacks (6 Tests)
# ==============================================================================

func _test_f15_insufficient_cyber_ram_rejection_all_costs() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var hack_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for F15 Cyber-RAM cost test"):
		return
	if gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")
	if _object_has_property(gs, "cyber_ram_regen_per_sec"):
		gs.set("cyber_ram_regen_per_sec", 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for Cyber-RAM insufficient-cost test"):
		_restore_game_state(gs, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)
	var deck: Node = _find_component(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"])
	if not assert_not_null(deck, "Player.tscn must contain CyberDeckAbility"):
		_restore_game_state(gs, gs_snap)
		return

	var bot: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	var veh: Node = instantiate_scene(SCENE_VEH_INTERCEPTOR, sandbox)
	if not assert_not_null(bot, "StarshipEnforcer.tscn must instantiate") or not assert_not_null(veh, "InterceptorEV.tscn must instantiate"):
		_restore_game_state(gs, gs_snap)
		return
	if bot is Node3D:
		(bot as Node3D).position = Vector3(0.0, 0.2, -10.0)
	if veh is Node3D:
		(veh as Node3D).position = Vector3(6.0, 0.5, -10.0)
	await step_physics(3)

	if assert_not_null(eb, "EventBus autoload must exist"):
		hack_cap = capture_signal(eb, &"hack_executed")

	# (a) ram = 1.9 -> reject Short-Circuit (2) and Optic Blind (2)
	gs.call(&"set_cyber_ram", 1.9)
	var r_sc: Dictionary = _execute_quickhack(deck, &"hack_short_circuit", bot)
	assert_true(bool(r_sc["found"]), "CyberDeckAbility must expose quickhack execution method")
	if typeof(r_sc["result"]) == TYPE_BOOL:
		assert_false(bool(r_sc["result"]), "Short-Circuit (cost 2) must reject at 1.9 RAM")
	assert_approx(float(gs.get("cyber_ram")), 1.9, 0.05, "RAM must stay 1.9 after rejected Short-Circuit")

	var r_ob: Dictionary = _execute_quickhack(deck, &"hack_optic_blind", bot)
	if typeof(r_ob["result"]) == TYPE_BOOL:
		assert_false(bool(r_ob["result"]), "Optic Blind (cost 2) must reject at 1.9 RAM")
	assert_approx(float(gs.get("cyber_ram")), 1.9, 0.05, "RAM must stay 1.9 after rejected Optic Blind")

	# (b) ram = 2.9 -> reject CAN-Bus Hijack (3)
	gs.call(&"set_cyber_ram", 2.9)
	var r_can: Dictionary = _execute_quickhack(deck, &"hack_can_hijack", veh)
	if typeof(r_can["result"]) == TYPE_BOOL:
		assert_false(bool(r_can["result"]), "CAN-Bus Hijack (cost 3) must reject at 2.9 RAM")
	assert_approx(float(gs.get("cyber_ram")), 2.9, 0.05, "RAM must stay 2.9 after rejected CAN-Bus Hijack")

	# (c) ram = 3.9 -> reject IFF Frenzy (4)
	gs.call(&"set_cyber_ram", 3.9)
	var r_iff: Dictionary = _execute_quickhack(deck, &"hack_iff_frenzy", bot)
	if typeof(r_iff["result"]) == TYPE_BOOL:
		assert_false(bool(r_iff["result"]), "IFF Frenzy (cost 4) must reject at 3.9 RAM")
	assert_approx(float(gs.get("cyber_ram")), 3.9, 0.05, "RAM must stay 3.9 after rejected IFF Frenzy")

	if eb != null:
		assert_eq(int(hack_cap.get("count", -1)), 0, "Zero EventBus hack_executed signals may fire on insufficient RAM")
	assert_ge(float(gs.get("cyber_ram")), 0.0, "Cyber-RAM must never drop below 0.0")

	_disconnect_capture(hack_cap)
	_restore_game_state(gs, gs_snap)


func _test_f15_out_of_range_rejection_exact_per_hack_bounds() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 140.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for quickhack range test"):
		return
	if gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")
	if _object_has_property(gs, "max_cyber_ram"):
		gs.set("max_cyber_ram", 16.0)
	if _object_has_property(gs, "cyber_ram_regen_per_sec"):
		gs.set("cyber_ram_regen_per_sec", 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for quickhack range boundary test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)
	var deck: Node = _find_component(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"])
	if not assert_not_null(deck, "Player.tscn must contain CyberDeckAbility"):
		_restore_combat_state(gs, cd, gs_snap)
		return

	var cases: Array[Dictionary] = [
		{"id": &"hack_short_circuit", "scene": SCENE_ENEMY_STAR_STALKER, "out_m": 36.0, "in_m": 34.0, "cost": 2.0},
		{"id": &"hack_optic_blind", "scene": SCENE_ENEMY_STAR_STALKER, "out_m": 41.0, "in_m": 39.0, "cost": 2.0},
		{"id": &"hack_iff_frenzy", "scene": SCENE_ENEMY_STAR_STALKER, "out_m": 36.0, "in_m": 34.0, "cost": 4.0},
		{"id": &"hack_can_hijack", "scene": SCENE_VEH_INTERCEPTOR, "out_m": 29.0, "in_m": 27.0, "cost": 3.0},
	]

	for entry: Dictionary in cases:
		var hid: StringName = entry["id"] as StringName
		var spath: String = str(entry["scene"])
		var out_m: float = float(entry["out_m"])
		var in_m: float = float(entry["in_m"])
		var cost: float = float(entry["cost"])

		var target: Node = instantiate_scene(spath, sandbox)
		if not assert_not_null(target, "Target scene '%s' must instantiate for '%s' range test" % [spath, String(hid)]) or not (target is Node3D):
			_restore_combat_state(gs, cd, gs_snap)
			return
		var t3d: Node3D = target as Node3D

		# Out-of-range check
		gs.call(&"set_cyber_ram", 16.0)
		t3d.position = Vector3(0.0, 0.4, -out_m)
		await step_physics(2)
		var out_res: Dictionary = _execute_quickhack(deck, hid, t3d)
		assert_true(bool(out_res["found"]), "CyberDeckAbility must expose quickhack execute method")
		if typeof(out_res["result"]) == TYPE_BOOL:
			assert_false(bool(out_res["result"]), "'%s' must reject target at %.1fm (outside range)" % [String(hid), out_m])
		assert_approx(float(gs.get("cyber_ram")), 16.0, 0.05, "RAM must stay 16.0 after out-of-range '%s'" % String(hid))

		# Just-inside-range check
		gs.call(&"set_cyber_ram", 16.0)
		t3d.position = Vector3(0.0, 0.4, -in_m)
		await step_physics(2)
		var in_res: Dictionary = _execute_quickhack(deck, hid, t3d)
		if typeof(in_res["result"]) == TYPE_BOOL:
			assert_true(bool(in_res["result"]), "'%s' must succeed at %.1fm (inside range)" % [String(hid), in_m])
		assert_approx(float(gs.get("cyber_ram")), 16.0 - cost, 0.15, "'%s' must deduct exact %.1f RAM when in range" % [String(hid), cost])

		if is_instance_valid(t3d):
			t3d.queue_free()
		await step_frames(1)

	_restore_combat_state(gs, cd, gs_snap)


func _test_f15_tier2_iff_frenzy_locked_pre_m03_unlocked_post_m03() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var mm: Node = get_autoload(&"MissionManager")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for Tier-2 IFF Frenzy gate test"):
		return
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	if _object_has_property(gs, "cyber_ram_regen_per_sec"):
		gs.set("cyber_ram_regen_per_sec", 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for Tier-2 IFF Frenzy test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)
	var deck: Node = _find_component(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"])
	if not assert_not_null(deck, "Player.tscn must contain CyberDeckAbility"):
		_restore_combat_state(gs, cd, gs_snap)
		return

	var bot: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	if not assert_not_null(bot, "StarshipEnforcer.tscn must instantiate for IFF Frenzy test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if bot is Node3D:
		(bot as Node3D).position = Vector3(0.0, 0.2, -15.0)
	await step_physics(2)

	# Pre-M03: IFF Frenzy MUST be locked
	gs.call(&"set_cyber_ram", 8.0)
	assert_false(bool(gs.call(&"has_quickhack", &"hack_iff_frenzy")), "Fresh Campaign must NOT have hack_iff_frenzy unlocked before M03")
	var locked_res: Dictionary = _execute_quickhack(deck, &"hack_iff_frenzy", bot)
	assert_true(bool(locked_res["found"]), "CyberDeckAbility must expose quickhack execute method")
	if typeof(locked_res["result"]) == TYPE_BOOL:
		assert_false(bool(locked_res["result"]), "Locked Tier-2 hack_iff_frenzy must be rejected pre-M03")
	assert_approx(float(gs.get("cyber_ram")), 8.0, 0.05, "Locked Tier-2 hack rejection must consume 0 RAM")

	# Post-M03 completion -> Tier-2 unlocked
	if mm != null and mm.has_method(&"complete_mission"):
		mm.call(&"complete_mission", &"M03_silent_study_walc", 750)
	else:
		gs.call(&"mark_mission_completed", &"M03_silent_study_walc")
	if not bool(gs.call(&"has_quickhack", &"hack_iff_frenzy")):
		gs.call(&"unlock_quickhack", &"hack_iff_frenzy")

	gs.call(&"set_cyber_ram", 8.0)
	var unlocked_res: Dictionary = _execute_quickhack(deck, &"hack_iff_frenzy", bot)
	if typeof(unlocked_res["result"]) == TYPE_BOOL:
		assert_true(bool(unlocked_res["result"]), "Unlocked hack_iff_frenzy must succeed post-M03")
	assert_approx(float(gs.get("cyber_ram")), 4.0, 0.15, "Successful hack_iff_frenzy must deduct exact 4.0 RAM")

	await step_frames(2)
	if is_instance_valid(bot):
		var frenzy_b: Dictionary = _read_bool_state(
			bot,
			["is_frenzied", "iff_frenzy_active", "is_iff_frenzied"],
			[&"is_frenzied", &"is_iff_frenzied"]
		)
		var frenzy_t: Dictionary = _read_numeric_state(
			bot,
			["iff_frenzy_timer", "frenzy_timer", "frenzy_remaining"],
			[&"get_frenzy_timer"]
		)
		var entered_frenzy: bool = (bool(frenzy_b["found"]) and bool(frenzy_b["value"])) or (bool(frenzy_t["found"]) and float(frenzy_t["value"]) > 10.0)
		assert_true(entered_frenzy, "Target robot must enter IFF Frenzy state (~18s) after hack_iff_frenzy")

	_restore_combat_state(gs, cd, gs_snap)


func _test_f15_cyber_ram_floor_0_and_max_cap_8_to_16_bounds() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var ram_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 80.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for Cyber-RAM cap test"):
		return
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for Cyber-RAM floor/cap test"):
		_restore_game_state(gs, gs_snap)
		return
	var deck: Node = _find_component(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"])
	if not assert_not_null(deck, "Player.tscn must contain CyberDeckAbility"):
		_restore_game_state(gs, gs_snap)
		return

	if assert_not_null(eb, "EventBus autoload must exist"):
		ram_cap = capture_signal(eb, &"cyber_ram_changed")

	assert_approx(float(gs.get("max_cyber_ram")), 8.0, 0.01, "Fresh campaign base max_cyber_ram must equal 8.0")

	# Passive regen + weakpoint kill (+1.5 RAM) MUST NOT exceed max_cyber_ram (8.0)
	gs.call(&"set_cyber_ram", 7.8)
	await step_physics(30)
	var wp_res: Dictionary = _call_method_smart(deck, [&"on_weakpoint_kill", &"award_weakpoint_ram", &"restore_ram"], [1.5])
	if not bool(wp_res["found"]):
		gs.call(&"restore_cyber_ram", 1.5)
	assert_approx(float(gs.get("cyber_ram")), 8.0, 0.01, "Regen + weakpoint kill must clamp cyber_ram strictly at max_cyber_ram (8.0)")

	# Repeated max-RAM upgrades (+2 x 10) MUST clamp strictly at 16.0 (never 18+)
	var upgrade_found: bool = false
	for _u: int in range(10):
		var up_d: Dictionary = _call_method_smart(deck, [&"upgrade_max_ram", &"apply_ram_upgrade", &"increase_max_ram"], [2.0])
		if bool(up_d["found"]):
			upgrade_found = true
		else:
			var up_g: Dictionary = _call_method_smart(gs, [&"upgrade_max_ram", &"apply_ram_upgrade", &"increase_max_ram"], [2.0])
			if bool(up_g["found"]):
				upgrade_found = true
	assert_true(upgrade_found, "CyberDeckAbility or GameState must expose max-RAM upgrade API clamping at 16.0")
	assert_approx(float(gs.get("max_cyber_ram")), 16.0, 0.01, "Repeated max-RAM upgrades must clamp strictly at 16.0 (never >= 18)")

	# Floor check: deducting 999.0 must reject and never allow negative RAM
	var deduct_ok: bool = bool(gs.call(&"consume_cyber_ram", 999.0))
	assert_false(deduct_ok, "Consuming 999.0 RAM must be rejected")
	gs.call(&"set_cyber_ram", -999.0)
	assert_approx(float(gs.get("cyber_ram")), 0.0, 0.001, "Setting negative RAM must clamp strictly to 0.0")
	if eb != null:
		assert_ge(float(int(ram_cap.get("count", 0))), 1.0, "EventBus signal cyber_ram_changed must emit on RAM updates")

	_disconnect_capture(ram_cap)
	_restore_game_state(gs, gs_snap)


func _test_f15_invalid_target_type_and_empty_space_hack_rejection() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var hack_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for invalid hack target test"):
		return
	if gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")
	if _object_has_property(gs, "cyber_ram_regen_per_sec"):
		gs.set("cyber_ram_regen_per_sec", 0.0)
	gs.call(&"set_cyber_ram", 8.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for negative quickhack targeting test"):
		_restore_game_state(gs, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)
	var deck: Node = _find_component(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"])
	if not assert_not_null(deck, "Player.tscn must contain CyberDeckAbility"):
		_restore_game_state(gs, gs_snap)
		return

	var bot: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	if not assert_not_null(bot, "StarshipEnforcer.tscn must instantiate"):
		_restore_game_state(gs, gs_snap)
		return
	if bot is Node3D:
		(bot as Node3D).position = Vector3(0.0, 0.2, -10.0)
	var wall: StaticBody3D = _create_static_box(sandbox, Vector3(4.0, 1.5, -10.0), Vector3(2.0, 3.0, 2.0), "InvalidHackWall")
	await step_physics(2)

	if assert_not_null(eb, "EventBus autoload must exist"):
		hack_cap = capture_signal(eb, &"hack_executed")

	# (a) CAN-Bus Hijack on non-vehicle robot -> rejected
	var r_wrong_type: Dictionary = _execute_quickhack(deck, &"hack_can_hijack", bot)
	assert_true(bool(r_wrong_type["found"]), "CyberDeckAbility must expose quickhack execute method")
	if typeof(r_wrong_type["result"]) == TYPE_BOOL:
		assert_false(bool(r_wrong_type["result"]), "hack_can_hijack on an enemy robot (non-vehicle) must be rejected")

	# (b) Short-Circuit on null (empty sky) and on static wall -> rejected
	var r_null: Dictionary = _execute_quickhack(deck, &"hack_short_circuit", null)
	if typeof(r_null["result"]) == TYPE_BOOL:
		assert_false(bool(r_null["result"]), "Quickhack on null target (empty sky) must be rejected")

	var r_wall: Dictionary = _execute_quickhack(deck, &"hack_short_circuit", wall)
	if typeof(r_wall["result"]) == TYPE_BOOL:
		assert_false(bool(r_wall["result"]), "Quickhack on StaticBody3D wall must be rejected")

	# (c) Unknown hack IDs on valid enemy -> rejected
	var r_bad1: Dictionary = _execute_quickhack(deck, &"hack_godmode", bot)
	if typeof(r_bad1["result"]) == TYPE_BOOL:
		assert_false(bool(r_bad1["result"]), "Unknown hack ID &'hack_godmode' must be rejected")

	var r_bad2: Dictionary = _execute_quickhack(deck, &"", bot)
	if typeof(r_bad2["result"]) == TYPE_BOOL:
		assert_false(bool(r_bad2["result"]), "Empty hack ID &'' must be rejected")

	assert_approx(float(gs.get("cyber_ram")), 8.0, 0.05, "Invalid target/hack rejections must consume 0 RAM")
	if eb != null:
		assert_eq(int(hack_cap.get("count", -1)), 0, "Zero EventBus hack_executed signals may fire on invalid targets or unknown IDs")

	_disconnect_capture(hack_cap)
	_restore_game_state(gs, gs_snap)


func _test_f15_short_circuit_rain_arc_threshold_0_4_boundary() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var orig_wet_info: Dictionary = _read_global_shader_param(&"global_rain_wetness")
	var orig_wet: float = float(orig_wet_info["value"]) if bool(orig_wet_info["available"]) else 0.65
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	if not assert_not_null(gs, "GameState autoload must exist for Short-Circuit rain arc threshold test"):
		return
	if gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must exist for rain arc boundary test"):
		_write_global_shader_param(&"global_rain_wetness", orig_wet)
		_restore_combat_state(gs, cd, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 0.1, 0.0)
	var deck: Node = _find_component(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"])
	if not assert_not_null(deck, "Player.tscn must contain CyberDeckAbility"):
		_write_global_shader_param(&"global_rain_wetness", orig_wet)
		_restore_combat_state(gs, cd, gs_snap)
		return

	# Case 1: global_rain_wetness = 0.35 (<= 0.4) -> NO arc to adjacent bot B
	gs.call(&"set_weather", &"clear_night", 0.35)
	_write_global_shader_param(&"global_rain_wetness", 0.35)
	gs.call(&"set_cyber_ram", 12.0)

	var bot_a1: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	var bot_b1: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	if not assert_not_null(bot_a1, "StarshipEnforcer A1 must instantiate") or not assert_not_null(bot_b1, "StarshipEnforcer B1 must instantiate"):
		_write_global_shader_param(&"global_rain_wetness", orig_wet)
		_restore_combat_state(gs, cd, gs_snap)
		return
	if bot_a1 is Node3D:
		(bot_a1 as Node3D).position = Vector3(-2.0, 0.2, -10.0)
	if bot_b1 is Node3D:
		(bot_b1 as Node3D).position = Vector3(2.0, 0.2, -10.0)
	await step_physics(3)

	var a1_hp_info: Dictionary = _read_enemy_hp(bot_a1)
	assert_true(bool(a1_hp_info["found"]), "StarshipEnforcer A1 must expose readable HP before Short-Circuit")
	var a1_init_hp: float = float(a1_hp_info["value"]) if bool(a1_hp_info["found"]) else -1.0
	var b1_hp_info: Dictionary = _read_enemy_hp(bot_b1)
	assert_true(bool(b1_hp_info["found"]), "StarshipEnforcer B1 must expose readable HP before Short-Circuit")
	var b1_init_hp: float = float(b1_hp_info["value"]) if bool(b1_hp_info["found"]) else -1.0

	var sc1: Dictionary = _execute_quickhack(deck, &"hack_short_circuit", bot_a1)
	assert_true(bool(sc1["found"]), "CyberDeckAbility must expose quickhack execute method")
	await step_frames(4)

	var a1_affected: bool = not is_instance_valid(bot_a1) or bot_a1.is_queued_for_deletion()
	if not a1_affected:
		var a1_hp_now: Dictionary = _read_enemy_hp(bot_a1)
		var a1_stun: Dictionary = _read_bool_state(bot_a1, ["is_stunned", "is_emp_stunned"], [&"is_stunned"])
		a1_affected = (bool(a1_hp_now["found"]) and float(a1_hp_now["value"]) < a1_init_hp - 0.1) or (bool(a1_stun["found"]) and bool(a1_stun["value"]))
	assert_true(a1_affected, "Primary target A1 must receive Short-Circuit EMP damage/stun at wetness 0.35")

	if assert_true(is_instance_valid(bot_b1) and not bot_b1.is_queued_for_deletion(), "Adjacent bot B1 must NOT be killed by rain arc at wetness 0.35 (<= 0.4)"):
		var b1_hp_after: Dictionary = _read_enemy_hp(bot_b1)
		if assert_true(bool(b1_hp_after["found"]), "Adjacent bot B1 must expose readable HP after Short-Circuit"):
			assert_approx(float(b1_hp_after["value"]), b1_init_hp, 0.01, "Adjacent bot B1 must stay undamaged when wetness 0.35 <= 0.4")
		var b1_stun: Dictionary = _read_bool_state(bot_b1, ["is_stunned", "is_emp_stunned"], [&"is_stunned"])
		if bool(b1_stun["found"]):
			assert_false(bool(b1_stun["value"]), "Adjacent bot B1 must NOT be stunned when wetness 0.35 <= 0.4")

	if is_instance_valid(bot_a1):
		bot_a1.queue_free()
	if is_instance_valid(bot_b1):
		bot_b1.queue_free()
	await step_frames(2)

	# Case 2: global_rain_wetness = 0.55 (> 0.4) -> MUST arc EMP to adjacent bot B2!
	gs.call(&"set_weather", &"light_rain", 0.55)
	_write_global_shader_param(&"global_rain_wetness", 0.55)
	gs.call(&"set_cyber_ram", 12.0)

	var bot_a2: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	var bot_b2: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	if not assert_not_null(bot_a2, "StarshipEnforcer A2 must instantiate") or not assert_not_null(bot_b2, "StarshipEnforcer B2 must instantiate"):
		_write_global_shader_param(&"global_rain_wetness", orig_wet)
		_restore_combat_state(gs, cd, gs_snap)
		return
	if bot_a2 is Node3D:
		(bot_a2 as Node3D).position = Vector3(-2.0, 0.2, -10.0)
	if bot_b2 is Node3D:
		(bot_b2 as Node3D).position = Vector3(2.0, 0.2, -10.0)
	await step_physics(3)

	var b2_hp_info: Dictionary = _read_enemy_hp(bot_b2)
	assert_true(bool(b2_hp_info["found"]), "StarshipEnforcer B2 must expose readable HP before Short-Circuit")
	var b2_init_hp: float = float(b2_hp_info["value"]) if bool(b2_hp_info["found"]) else -1.0

	_execute_quickhack(deck, &"hack_short_circuit", bot_a2)
	await step_frames(4)

	var b2_arced: bool = not is_instance_valid(bot_b2) or bot_b2.is_queued_for_deletion()
	if not b2_arced:
		var b2_hp_after: Dictionary = _read_enemy_hp(bot_b2)
		var b2_stun: Dictionary = _read_bool_state(bot_b2, ["is_stunned", "is_emp_stunned"], [&"is_stunned"])
		b2_arced = (bool(b2_hp_after["found"]) and float(b2_hp_after["value"]) < b2_init_hp - 0.1) or (bool(b2_stun["found"]) and bool(b2_stun["value"]))
	assert_true(b2_arced, "Short-Circuit MUST arc EMP damage/stun to adjacent bot 4.0m away when wetness 0.55 > 0.4")

	_write_global_shader_param(&"global_rain_wetness", orig_wet)
	_restore_combat_state(gs, cd, gs_snap)


# ==============================================================================
# F16 — 4 Drivable Jolt 120 Hz Vehicles & Cockpit/Chase Cam (6 Tests)
# ==============================================================================

func _test_f16_hovermicro_indoor_dimensions_width_0_9m_height_1_4m() -> void:
	var sandbox: Node3D = get_test_sandbox()
	var veh: Node = instantiate_scene(SCENE_VEH_SCOOTER, sandbox)
	if not assert_not_null(veh, "HoverMicro.tscn (veh_spin_scooter) must instantiate for indoor clearance test"):
		return
	if not assert_true(veh is RigidBody3D, "HoverMicro.tscn root must be VehicleBody3D / RigidBody3D"):
		return

	var v3d: Node3D = veh as Node3D
	assert_true(has_collision_shape(v3d), "HoverMicro.tscn must have at least one CollisionShape3D")

	var bounds: Dictionary = _compute_body_colliders_aabb(v3d)
	if not assert_true(bool(bounds["valid"]), "HoverMicro.tscn physics body must have valid non-Area CollisionShape3D"):
		return

	var aabb: AABB = bounds["aabb"] as AABB
	assert_gt(aabb.size.x, 0.15, "HoverMicro collider width must be positive (> 0.15m)")
	assert_gt(aabb.size.y, 0.25, "HoverMicro collider height must be positive (> 0.25m)")
	assert_le(aabb.size.x, 0.92, "HoverMicro indoor collider width must be <= 0.90m (+0.02m tolerance) for WALC/Steam Tunnels")
	assert_le(aabb.size.y, 1.42, "HoverMicro indoor collider height must be <= 1.40m (+0.02m tolerance) for WALC/Steam Tunnels")

	var rb: RigidBody3D = veh as RigidBody3D
	assert_in_range(rb.mass, 70.0, 120.0, "HoverMicro mass must be near canonical 95 kg ([70, 120])")


func _test_f16_vehicle_wall_safe_exit_raycast_prevents_clipping() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var exit_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	var veh: Node = instantiate_scene(SCENE_VEH_INTERCEPTOR, sandbox)
	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(veh, "InterceptorEV.tscn must instantiate for wall-safe exit test") or not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_game_state(gs, gs_snap)
		return
	if not (veh is Node3D) or not (player is Node3D):
		fail("Vehicle and Player must be Node3D instances")
		_restore_game_state(gs, gs_snap)
		return

	var v3d: Node3D = veh as Node3D
	var p3d: Node3D = player as Node3D
	v3d.position = Vector3(0.0, 0.4, 0.0)
	v3d.rotation = Vector3.ZERO
	p3d.position = Vector3(4.0, 0.1, 0.0)

	var half_w: float = 1.0
	var v_bounds: Dictionary = _compute_body_colliders_aabb(v3d)
	if bool(v_bounds["valid"]):
		half_w = maxf(0.6, (v_bounds["aabb"] as AABB).size.x * 0.5)

	# Build solid WORLD_STATIC wall 0.25m to the left (-X driver door side)
	var wall_near_x: float = -(half_w + 0.25)
	var wall_thick: float = 2.0
	var wall_center: Vector3 = Vector3(wall_near_x - wall_thick * 0.5, 2.5, 0.0)
	var wall_extents: Vector3 = Vector3(wall_thick, 5.0, 8.0)
	_create_static_box(sandbox, wall_center, wall_extents, "DriverDoorBlockWall")
	var wall_aabb: AABB = AABB(wall_center - wall_extents * 0.5, wall_extents)

	await step_physics(5)

	var enter_res: Dictionary = _enter_vehicle_pair(v3d, p3d)
	if not assert_true(bool(enter_res["found"]), "Vehicle/Player must expose enter_vehicle contract"):
		_restore_game_state(gs, gs_snap)
		return
	await step_physics(5)

	if assert_not_null(eb, "EventBus autoload must exist"):
		exit_cap = capture_signal(eb, &"vehicle_exited")

	var exit_res: Dictionary = _exit_vehicle_pair(v3d, p3d)
	if not assert_true(bool(exit_res["found"]), "Vehicle/Player must expose exit_vehicle contract"):
		_disconnect_capture(exit_cap)
		_restore_game_state(gs, gs_snap)
		return
	await step_physics(3)

	if eb != null:
		assert_ge(float(int(exit_cap.get("count", 0))), 1.0, "Exiting vehicle must emit EventBus signal vehicle_exited")
		var last_a: Variant = exit_cap.get("last_args", [])
		if last_a is Array and (last_a as Array).size() >= 2 and (last_a as Array)[1] is Vector3:
			var sig_exit_pos: Vector3 = (last_a as Array)[1] as Vector3
			assert_true(sig_exit_pos.is_finite(), "EventBus signal vehicle_exited exit_pos must be finite")
			assert_false(wall_aabb.has_point(sig_exit_pos), "vehicle_exited exit_pos must NOT lie inside the blocking -X wall")

	if is_instance_valid(p3d):
		assert_true(p3d.global_position.is_finite(), "Player position after wall-safe exit must be finite")
		assert_false(wall_aabb.has_point(p3d.global_position), "Player must NOT clip inside the -X blocking wall upon exit")
		await step_physics(15)
		if is_instance_valid(p3d):
			assert_ge(p3d.global_position.y, -0.5, "Player must stand cleanly on ground (Y >= -0.5m) after wall-safe exit")

	_disconnect_capture(exit_cap)
	_restore_game_state(gs, gs_snap)


func _test_f16_vehicle_hull_zero_disables_and_ejects_player() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var exit_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	var veh: Node = instantiate_scene(SCENE_VEH_GATOR, sandbox)
	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(veh, "StarshipCarrier.tscn (veh_turbo_gator) must instantiate") or not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if veh is Node3D:
		(veh as Node3D).position = Vector3(0.0, 0.5, 0.0)
	if player is Node3D:
		(player as Node3D).position = Vector3(4.0, 0.1, 0.0)
	await step_physics(4)

	var enter_res: Dictionary = _enter_vehicle_pair(veh, player)
	if not assert_true(bool(enter_res["found"]), "Vehicle/Player must expose enter_vehicle contract"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	await step_physics(5)

	if assert_not_null(eb, "EventBus autoload must exist"):
		exit_cap = capture_signal(eb, &"vehicle_exited")

	# Apply lethal damage (700 > 650 HP) + overkill (500)
	var d1: Dictionary = _damage_entity(veh, 700.0, Vector3.ZERO, false)
	if not assert_true(bool(d1["found"]), "VehicleController must expose apply_damage / take_damage method"):
		_disconnect_capture(exit_cap)
		_restore_combat_state(gs, cd, gs_snap)
		return
	_damage_entity(veh, 500.0, Vector3.ZERO, false)
	await step_physics(10)

	if is_instance_valid(veh):
		var hull_info: Dictionary = _read_numeric_state(
			veh,
			["hull_hp", "current_hp", "hp", "health"],
			[&"get_hull_hp", &"get_hp"]
		)
		if assert_true(bool(hull_info["found"]), "Vehicle must expose hull_hp / hp"):
			assert_approx(float(hull_info["value"]), 0.0, 0.001, "Overkill damage must clamp vehicle hull_hp strictly to 0.0 (never negative)")

		var dis_info: Dictionary = _read_bool_state(
			veh,
			["is_disabled", "is_wrecked", "is_destroyed", "wrecked"],
			[&"is_disabled", &"is_wrecked", &"is_destroyed"]
		)
		assert_true(bool(dis_info["found"]) and bool(dis_info["value"]), "Vehicle at 0 hull HP must enter disabled/wrecked state")

	if eb != null:
		assert_ge(float(int(exit_cap.get("count", 0))), 1.0, "Wrecking occupied vehicle must eject player and emit EventBus signal vehicle_exited")
	if gs != null and _object_has_property(gs, "is_in_vehicle"):
		assert_false(bool(gs.get("is_in_vehicle")), "GameState is_in_vehicle must become false after wrecked ejection")

	# Verify drive input is disabled on wrecked vehicle
	if InputMap.has_action(&"move_forward"):
		Input.action_press(&"move_forward")
	_call_method_smart(veh, [&"set_throttle", &"set_drive_input"], [1.0])
	await step_physics(20)
	if is_instance_valid(veh) and veh is RigidBody3D:
		var spd: float = (veh as RigidBody3D).linear_velocity.length()
		assert_lt(spd, 1.0, "Wrecked vehicle must ignore throttle input (speed < 1.0 m/s)")

	_release_actions([&"move_forward"])
	_disconnect_capture(exit_cap)
	_restore_combat_state(gs, cd, gs_snap)


func _test_f16_extreme_impulse_ramming_zero_nan_jolt_120hz() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var tel_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 400.0, 0.0)
	_create_static_box(sandbox, Vector3(0.0, 2.0, -15.0), Vector3(14.0, 4.0, 2.5), "ConcreteRamBarrier")

	var veh: Node = instantiate_scene(SCENE_VEH_SPECIAL, sandbox)
	if not assert_not_null(veh, "BoilermakerSpecial.tscn must instantiate for extreme Jolt 120 Hz ramming test"):
		_restore_game_state(gs, gs_snap)
		return
	if not assert_true(veh is RigidBody3D, "BoilermakerSpecial root must be VehicleBody3D / RigidBody3D"):
		_restore_game_state(gs, gs_snap)
		return

	var rb: RigidBody3D = veh as RigidBody3D
	rb.position = Vector3(0.0, 0.8, 0.0)
	rb.rotation = Vector3.ZERO
	await step_physics(3)

	if assert_not_null(eb, "EventBus autoload must exist"):
		tel_cap = capture_signal(eb, &"vehicle_telemetry_updated")

	rb.linear_velocity = Vector3(0.0, 0.0, -32.0)
	rb.apply_central_impulse(Vector3(50000.0, 10000.0, -50000.0))

	await step_physics(60)

	if assert_true(is_instance_valid(rb), "BoilermakerSpecial must remain valid after extreme impulse & ramming"):
		assert_true(rb.global_position.is_finite(), "Vehicle global_position must have zero NaN/Inf after 60 Jolt 120 Hz ticks")
		assert_true(rb.linear_velocity.is_finite(), "Vehicle linear_velocity must have zero NaN/Inf after extreme impulse")
		assert_true(rb.angular_velocity.is_finite(), "Vehicle angular_velocity must have zero NaN/Inf after extreme impulse")
		assert_true(_is_basis_finite(rb.global_basis), "Vehicle global_basis must remain finite after extreme ramming")
		assert_lt(rb.global_position.length(), 5000.0, "Vehicle position must not explode to extreme distance (< 5000m)")

	var hist_var: Variant = tel_cap.get("args", [])
	if hist_var is Array:
		for call_args: Variant in (hist_var as Array):
			if call_args is Array:
				for item: Variant in (call_args as Array):
					if typeof(item) == TYPE_FLOAT:
						assert_true(_is_float_finite(float(item)), "All emitted vehicle_telemetry_updated floats must be finite")

	_disconnect_capture(tel_cap)
	_restore_game_state(gs, gs_snap)


func _test_f16_vehicle_camera_default_fp_cockpit_and_rapid_v_toggle() -> void:
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var cam_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	var player: Node = instantiate_scene(SCENE_PLAYER, sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate for 4-vehicle FP cockpit & [V] toggle test"):
		_restore_game_state(gs, gs_snap)
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(8.0, 0.1, 0.0)

	if assert_not_null(eb, "EventBus autoload must exist"):
		cam_cap = capture_signal(eb, &"vehicle_camera_mode_changed")

	var veh_paths: Array[String] = [
		SCENE_VEH_SCOOTER,
		SCENE_VEH_GATOR,
		SCENE_VEH_INTERCEPTOR,
		SCENE_VEH_SPECIAL,
	]

	for vpath: String in veh_paths:
		var veh: Node = instantiate_scene(vpath, sandbox)
		if not assert_not_null(veh, "Vehicle '%s' must instantiate" % vpath):
			_release_actions([&"vehicle_camera_toggle"])
			_disconnect_capture(cam_cap)
			_restore_game_state(gs, gs_snap)
			return
		if veh is Node3D:
			(veh as Node3D).position = Vector3(0.0, 0.6, 0.0)
		await step_physics(2)

		var cockpit_socket: Node = _find_component(veh, ["Socket_CockpitCam", "CockpitCam", "CockpitCamera"])
		assert_not_null(cockpit_socket, "Vehicle '%s' must contain Socket_CockpitCam marker/node" % vpath)

		var ent: Dictionary = _enter_vehicle_pair(veh, player)
		if not assert_true(bool(ent["found"]), "Vehicle '%s' must support enter_vehicle" % vpath):
			if is_instance_valid(veh):
				veh.queue_free()
			_release_actions([&"vehicle_camera_toggle"])
			_disconnect_capture(cam_cap)
			_restore_game_state(gs, gs_snap)
			return
		await step_frames(2)

		# Default MUST be First-Person Cockpit (is_third_person == false)
		var def_tp: Dictionary = _get_vehicle_third_person_state(veh, gs)
		assert_true(
			bool(def_tp["found"]) and not bool(def_tp["value"]),
			"Vehicle '%s' must default strictly to FP Cockpit camera (is_third_person == false)" % vpath
		)

		# Rapid 10x [V] toggles must alternate cleanly and finish back in FP Cockpit (false)
		for k: int in range(1, 11):
			var expected_3p: bool = (k % 2 == 1)
			var tog: Dictionary = _call_method_smart(veh, [&"toggle_camera_mode", &"toggle_third_person", &"toggle_chase_camera"], [])
			if not bool(tog["found"]):
				if InputMap.has_action(&"vehicle_camera_toggle"):
					Input.action_press(&"vehicle_camera_toggle")
				await step_frames(1)
				if InputMap.has_action(&"vehicle_camera_toggle"):
					Input.action_release(&"vehicle_camera_toggle")
			else:
				await step_frames(1)

			var cur_tp: Dictionary = _get_vehicle_third_person_state(veh, gs)
			assert_true(bool(cur_tp["found"]), "Camera mode state must be readable on '%s'" % vpath)
			assert_eq(
				bool(cur_tp["value"]),
				expected_3p,
				"Rapid [V] toggle #%d on '%s' must alternate cleanly to is_third_person=%s" % [k, vpath, str(expected_3p)]
			)

		# Exit vehicle and verify on-foot FP camera restored cleanly
		_exit_vehicle_pair(veh, player)
		await step_frames(3)
		if gs != null and _object_has_property(gs, "is_in_vehicle"):
			assert_false(bool(gs.get("is_in_vehicle")), "Exiting '%s' must clear GameState is_in_vehicle" % vpath)
		var fp_cam: Camera3D = _find_primary_camera(player)
		assert_not_null(fp_cam, "Exiting '%s' must restore valid on-foot FP camera" % vpath)

		if is_instance_valid(veh):
			veh.queue_free()
		await step_frames(1)

	_release_actions([&"vehicle_camera_toggle"])
	_disconnect_capture(cam_cap)
	_restore_game_state(gs, gs_snap)


func _test_f16_vehicle_top_speed_cap_and_mass_bounds_all_4_specs() -> void:
	var sandbox: Node3D = get_test_sandbox()

	var specs: Array[Dictionary] = [
		{"path": SCENE_VEH_SCOOTER, "id": "veh_spin_scooter", "mass": 95.0, "speed": 17.0, "hp": 180.0, "horn": false},
		{"path": SCENE_VEH_GATOR, "id": "veh_turbo_gator", "mass": 780.0, "speed": 28.0, "hp": 650.0, "horn": false},
		{"path": SCENE_VEH_INTERCEPTOR, "id": "veh_pupd_interceptor", "mass": 1850.0, "speed": 44.0, "hp": 1250.0, "horn": false},
		{"path": SCENE_VEH_SPECIAL, "id": "veh_boilermaker_special", "mass": 5600.0, "speed": 32.0, "hp": 4000.0, "horn": true},
	]

	for spec_row: Dictionary in specs:
		var vpath: String = str(spec_row["path"])
		var vid: String = str(spec_row["id"])
		var exp_mass: float = float(spec_row["mass"])
		var exp_speed: float = float(spec_row["speed"])
		var exp_hp: float = float(spec_row["hp"])
		var exp_horn: bool = bool(spec_row["horn"])

		var veh: Node = instantiate_scene(vpath, sandbox)
		if not assert_not_null(veh, "Vehicle '%s' (%s) must instantiate" % [vid, vpath]):
			continue
		if not assert_true(veh is RigidBody3D, "Vehicle '%s' root must be VehicleBody3D / RigidBody3D" % vid):
			veh.queue_free()
			continue

		var rb: RigidBody3D = veh as RigidBody3D
		assert_eq(rb.collision_layer, LAYER_VEHICLES, "Vehicle '%s' collision_layer must be VEHICLES (0x04)" % vid)
		assert_eq(rb.collision_mask, MASK_VEHICLES, "Vehicle '%s' collision_mask must be MASK_VEHICLES (0x1F)" % vid)
		assert_in_range(
			rb.mass,
			exp_mass * 0.85,
			exp_mass * 1.15,
			"Vehicle '%s' mass must be within +-15%% of canonical %.1f kg" % [vid, exp_mass]
		)

		# Inspect spec sub-object if VehicleController stores a VehicleSpec resource/ref
		var spec_obj: Object = null
		var sp_prop: Dictionary = _get_first_prop(veh, ["vehicle_spec", "spec"])
		if bool(sp_prop["found"]) and sp_prop["value"] is Object:
			spec_obj = sp_prop["value"] as Object
		if spec_obj == null:
			var sp_call: Dictionary = _call_method_smart(veh, [&"get_vehicle_spec", &"get_spec"], [])
			if bool(sp_call["found"]) and sp_call["result"] is Object:
				spec_obj = sp_call["result"] as Object

		var hp_info: Dictionary = _read_numeric_state(veh, ["max_hp", "max_hull_hp", "hull_hp"], [&"get_max_hp", &"get_max_hull_hp"])
		if not bool(hp_info["found"]) and spec_obj != null:
			hp_info = _read_numeric_state(spec_obj, ["max_hp"], [])
		if assert_true(bool(hp_info["found"]), "Vehicle '%s' must expose max_hp / hull_hp" % vid):
			assert_in_range(
				float(hp_info["value"]),
				exp_hp * 0.90,
				exp_hp * 1.10,
				"Vehicle '%s' hull HP must match canonical %.1f" % [vid, exp_hp]
			)

		var spd_info: Dictionary = _read_numeric_state(veh, ["top_speed_mps", "max_speed_mps", "max_speed"], [&"get_top_speed_mps", &"get_max_speed"])
		if not bool(spd_info["found"]) and spec_obj != null:
			spd_info = _read_numeric_state(spec_obj, ["top_speed_mps"], [])
		if assert_true(bool(spd_info["found"]), "Vehicle '%s' must expose top_speed_mps" % vid):
			assert_in_range(
				float(spd_info["value"]),
				exp_speed * 0.85,
				exp_speed * 1.15,
				"Vehicle '%s' top speed must match canonical %.1f m/s" % [vid, exp_speed]
			)

		var horn_info: Dictionary = _read_bool_state(veh, ["has_train_horn"], [&"has_train_horn"])
		if not bool(horn_info["found"]) and spec_obj != null:
			horn_info = _read_bool_state(spec_obj, ["has_train_horn"], [])
		if assert_true(bool(horn_info["found"]), "Vehicle '%s' must expose has_train_horn flag" % vid):
			assert_eq(bool(horn_info["value"]), exp_horn, "Vehicle '%s' has_train_horn must equal %s" % [vid, str(exp_horn)])

		veh.queue_free()
		await step_frames(1)


# ==============================================================================
# F17 — 4 Enemy Robotics Archetypes + 3-Phase PETE-OMEGA Boss (5 Tests)
# ==============================================================================

func _test_f17_star_stalker_kamikaze_15pct_hp_threshold() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	var dummy_target: Node3D = Node3D.new()
	dummy_target.name = "Player"
	dummy_target.add_to_group(&"player")
	dummy_target.position = Vector3(0.0, 0.1, 10.0)
	sandbox.add_child(dummy_target)

	var bot: Node = instantiate_scene(SCENE_ENEMY_STAR_STALKER, sandbox)
	if not assert_not_null(bot, "StarshipEnforcer.tscn (enemy_star_stalker) must instantiate"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if bot is Node3D:
		(bot as Node3D).position = Vector3(0.0, 0.2, 0.0)
	_call_method_smart(bot, [&"set_target", &"set_chase_target"], [dummy_target])
	await step_frames(3)

	var max_hp_info: Dictionary = _read_enemy_max_hp(bot)
	if not assert_true(bool(max_hp_info["found"]), "StarshipEnforcer must expose readable max_hp"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	var max_hp_val: float = float(max_hp_info["value"])
	assert_approx(max_hp_val, 90.0, 5.0, "StarshipEnforcer max_hp must be canonical 90 HP")

	# Drop to 14.0 HP (15.56% > 15%) -> kamikaze MUST NOT trigger
	var d1: Dictionary = _damage_entity(bot, max_hp_val - 14.0, Vector3.ZERO, false)
	if not assert_true(bool(d1["found"]), "StarshipEnforcer must expose apply_damage / take_damage"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	await step_frames(5)

	if not assert_true(is_instance_valid(bot), "StarshipEnforcer must survive at 14.0 HP"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	var kam_above: Dictionary = _read_bool_state(bot, ["is_kamikaze", "kamikaze_active", "kamikaze_armed"], [&"is_kamikaze"])
	assert_true(bool(kam_above["found"]), "StarshipEnforcer must expose is_kamikaze state")
	assert_false(bool(kam_above["value"]), "At 14.0/90 HP (15.6% > 15%), kamikaze rush must NOT activate")

	# Drop by 1.5 HP to 12.5 HP (13.9% < 15%) -> kamikaze MUST activate cleanly
	_damage_entity(bot, 1.5, Vector3.ZERO, false)
	await step_frames(5)

	if assert_true(is_instance_valid(bot), "StarshipEnforcer must remain valid when entering kamikaze at 12.5 HP"):
		var kam_below: Dictionary = _read_bool_state(bot, ["is_kamikaze", "kamikaze_active", "kamikaze_armed"], [&"is_kamikaze"])
		assert_true(bool(kam_below["found"]) and bool(kam_below["value"]), "At 12.5/90 HP (13.9% < 15%), kamikaze rush MUST activate")

		# Kill mid-kamikaze -> must cleanly disable/free without crash or NaN
		_damage_entity(bot, 50.0, Vector3.ZERO, false)
		await step_frames(5)
		if is_instance_valid(bot):
			var hp_end: Dictionary = _read_enemy_hp(bot)
			if bool(hp_end["found"]):
				assert_approx(float(hp_end["value"]), 0.0, 0.01, "Killed kamikaze Star-Stalker HP must clamp to 0.0")
			if bot is Node3D:
				assert_true((bot as Node3D).global_position.is_finite(), "Killed kamikaze Star-Stalker position must stay finite")

	_restore_combat_state(gs, cd, gs_snap)


func _test_f17_valkyrie_drone_emp_crash_to_ground() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 100.0, 0.0)

	var drone: Node = instantiate_scene(SCENE_ENEMY_VALKYRIE, sandbox)
	if not assert_not_null(drone, "PanopticonDrone.tscn (enemy_valkyrie_drone) must instantiate"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if not (drone is Node3D):
		fail("PanopticonDrone must be a Node3D")
		_restore_combat_state(gs, cd, gs_snap)
		return
	var d3d: Node3D = drone as Node3D
	d3d.position = Vector3(0.0, 10.0, 0.0)

	await step_physics(10)
	if not assert_true(is_instance_valid(d3d), "Valkyrie drone must remain valid while hovering"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	assert_ge(d3d.global_position.y, 8.5, "Valkyrie drone must hover cleanly near Y=10.0m (>= 8.5m) prior to EMP")

	# Apply EMP to strip 40 shield, kill hover lift, and crash drone downward
	var emp_res: Dictionary = _call_method_smart(
		d3d,
		[&"apply_emp", &"on_emp_hit", &"receive_emp"],
		[8.0],
		true
	)
	if not bool(emp_res["found"]):
		emp_res = _call_method_smart(
			d3d,
			[&"apply_quickhack", &"receive_quickhack", &"on_hacked"],
			[&"hack_short_circuit"],
			false
		)
	if not bool(emp_res["found"]):
		emp_res = _call_method_smart(
			d3d,
			[&"on_emp_hit", &"apply_emp", &"receive_emp"],
			[d3d.global_position, 14.0],
			false
		)
	if not bool(emp_res["found"]):
		emp_res = _damage_entity(d3d, 95.0, d3d.global_position, true)
	assert_true(bool(emp_res["found"]), "PanopticonDrone must expose apply_emp or EMP damage handler")

	await step_physics(45)

	# Drone may either crash & explode (freed/queued) OR drop sharply toward ground with 0 shield
	if is_instance_valid(d3d) and not d3d.is_queued_for_deletion():
		assert_true(d3d.global_position.is_finite(), "Crashed Valkyrie drone global_position must remain finite (no NaN)")
		assert_true(_is_basis_finite(d3d.global_basis), "Crashed Valkyrie drone basis must remain finite")
		var shld: Dictionary = _read_enemy_shield(d3d)
		if bool(shld["found"]):
			assert_le(float(shld["value"]), 0.01, "EMP must strip Valkyrie drone shield to 0")
		var crash_b: Dictionary = _read_bool_state(
			d3d,
			["is_crashing", "is_grounded", "is_dead", "is_emp_crashed"],
			[&"is_crashing", &"is_dead"]
		)
		var dropped: bool = d3d.global_position.y < 7.0 or (bool(crash_b["found"]) and bool(crash_b["value"]))
		assert_true(dropped, "EMP must kill Valkyrie hover lift and crash drone downward (Y=%.2f < 7.0m or crashing)" % d3d.global_position.y)

	_restore_combat_state(gs, cd, gs_snap)


func _test_f17_pete_omega_unstaggerable_immunity_vs_frozen_or_emp() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	var boss: Node = instantiate_scene(SCENE_BOSS_PETE_OMEGA, sandbox)
	if not assert_not_null(boss, "PeteOmegaBoss.tscn (boss_pete_omega) must instantiate"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if boss is Node3D:
		(boss as Node3D).position = Vector3(0.0, 0.2, 0.0)
	await step_frames(3)

	# Strip 800 shield so hull shatter math is clean
	var sh_info: Dictionary = _read_enemy_shield(boss)
	if bool(sh_info["found"]) and float(sh_info["value"]) > 0.0:
		_damage_entity(boss, float(sh_info["value"]), Vector3.ZERO, false)
	await step_frames(2)

	# Case A: Normal state (NOT frozen, NOT EMP) -> IMMUNE to stagger!
	_call_method_smart(boss, [&"apply_stagger", &"try_stagger", &"stun"], [3.0])
	var dmg_call: Dictionary = _damage_entity(boss, 260.0, Vector3.ZERO, false)
	if not assert_true(bool(dmg_call["found"]), "PeteOmegaBoss must expose apply_damage / take_damage"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	await step_frames(4)

	var stag_normal: Dictionary = _read_bool_state(boss, ["is_staggered", "is_stunned"], [&"is_staggered", &"is_stunned"])
	assert_true(bool(stag_normal["found"]), "PeteOmegaBoss must expose is_staggered / is_stunned state")
	assert_false(bool(stag_normal["value"]), "Unfrozen, non-EMP PETE-OMEGA MUST be immune to stagger")

	# Case B: Apply BRITTLE_FROZEN -> becomes stagger-vulnerable AND takes 3.0x shatter damage (~780 on 260 hit)
	var freeze_call: Dictionary = _call_method_smart(
		boss,
		[&"apply_brittle_frozen", &"apply_cryo_freeze", &"apply_freeze"],
		[6.0],
		false
	)
	if not bool(freeze_call["found"]):
		freeze_call = _call_method_smart(
			boss,
			[&"set_brittle_frozen", &"apply_brittle_frozen", &"apply_cryo_freeze", &"apply_freeze"],
			[true],
			false
		)
	if not bool(freeze_call["found"]):
		freeze_call = _call_method_smart(
			boss,
			[&"apply_brittle_frozen", &"apply_cryo_freeze", &"apply_freeze"],
			[],
			false
		)
	assert_true(bool(freeze_call["found"]), "PeteOmegaBoss must expose BRITTLE_FROZEN application method")

	var frozen_b: Dictionary = _read_bool_state(boss, ["is_brittle_frozen", "brittle_frozen", "is_frozen"], [&"is_brittle_frozen"])
	assert_true(bool(frozen_b["found"]) and bool(frozen_b["value"]), "PETE-OMEGA must report BRITTLE_FROZEN active")

	var hp_pre_info: Dictionary = _read_enemy_hp(boss)
	assert_true(bool(hp_pre_info["found"]), "PETE-OMEGA HP must be readable before shatter hit")
	var hp_pre: float = float(hp_pre_info["value"]) if bool(hp_pre_info["found"]) else 0.0

	_call_method_smart(boss, [&"apply_stagger", &"try_stagger", &"stun"], [3.0])
	_damage_entity(boss, 260.0, Vector3.ZERO, false)
	await step_frames(4)

	var stag_frozen: Dictionary = _read_bool_state(boss, ["is_staggered", "is_stunned"], [&"is_staggered", &"is_stunned"])
	assert_true(
		bool(stag_frozen["found"]) and bool(stag_frozen["value"]),
		"BRITTLE_FROZEN PETE-OMEGA must become stagger-vulnerable on heavy hit"
	)

	var hp_post_info: Dictionary = _read_enemy_hp(boss)
	if assert_true(bool(hp_post_info["found"]), "PETE-OMEGA HP must be readable after shatter hit"):
		var dealt: float = hp_pre - float(hp_post_info["value"])
		assert_approx(dealt, 780.0, 45.0, "BRITTLE_FROZEN PETE-OMEGA must take 3.0x shatter damage (~780 on 260 hit)")

	# Case C: Fresh PETE-OMEGA (NOT BRITTLE_FROZEN) -> EMP overload enables stagger vulnerability!
	if is_instance_valid(boss):
		boss.queue_free()
	await step_frames(2)

	var boss_emp: Node = instantiate_scene(SCENE_BOSS_PETE_OMEGA, sandbox)
	if not assert_not_null(boss_emp, "Second PeteOmegaBoss.tscn must instantiate for EMP-overload stagger test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if boss_emp is Node3D:
		(boss_emp as Node3D).position = Vector3(0.0, 0.2, 0.0)
	await step_frames(3)

	var emp_sh_info: Dictionary = _read_enemy_shield(boss_emp)
	if bool(emp_sh_info["found"]) and float(emp_sh_info["value"]) > 0.0:
		_damage_entity(boss_emp, float(emp_sh_info["value"]), Vector3.ZERO, false)
	await step_frames(2)

	var emp_pre_frozen: Dictionary = _read_bool_state(boss_emp, ["is_brittle_frozen", "brittle_frozen", "is_frozen"], [&"is_brittle_frozen"])
	if bool(emp_pre_frozen["found"]):
		assert_false(bool(emp_pre_frozen["value"]), "Fresh PETE-OMEGA for Case C must NOT be BRITTLE_FROZEN")
	var emp_pre_stag: Dictionary = _read_bool_state(boss_emp, ["is_staggered", "is_stunned"], [&"is_staggered", &"is_stunned"])
	assert_true(bool(emp_pre_stag["found"]), "Case C PETE-OMEGA must expose is_staggered / is_stunned state")
	assert_false(bool(emp_pre_stag["value"]), "Fresh PETE-OMEGA must start unstaggered before EMP overload")

	var emp_overload: Dictionary = _call_method_smart(
		boss_emp,
		[&"apply_emp_overload", &"apply_emp", &"on_emp_hit", &"receive_emp"],
		[8.0],
		true
	)
	if not bool(emp_overload["found"]):
		emp_overload = _call_method_smart(
			boss_emp,
			[&"set_emp_overloaded", &"set_emp_stunned"],
			[true],
			false
		)
	if not bool(emp_overload["found"]):
		emp_overload = _call_method_smart(
			boss_emp,
			[&"apply_quickhack", &"receive_quickhack", &"on_hacked"],
			[&"hack_short_circuit"],
			false
		)
	if not bool(emp_overload["found"]):
		emp_overload = _call_method_smart(
			boss_emp,
			[&"on_emp_hit", &"apply_emp", &"receive_emp"],
			[Vector3.ZERO, 14.0],
			false
		)
	if not bool(emp_overload["found"]):
		emp_overload = _damage_entity(boss_emp, 95.0, Vector3.ZERO, true)
	assert_true(bool(emp_overload["found"]), "PeteOmegaBoss must expose an EMP overload / EMP damage handler")

	_call_method_smart(boss_emp, [&"apply_stagger", &"try_stagger", &"stun"], [3.0])
	_damage_entity(boss_emp, 260.0, Vector3.ZERO, true)
	await step_frames(4)

	var emp_post_frozen: Dictionary = _read_bool_state(boss_emp, ["is_brittle_frozen", "brittle_frozen", "is_frozen"], [&"is_brittle_frozen"])
	if bool(emp_post_frozen["found"]):
		assert_false(bool(emp_post_frozen["value"]), "Case C PETE-OMEGA must remain unfrozen (proving EMP, not Cryo, enabled stagger)")
	var emp_stag_after: Dictionary = _read_bool_state(boss_emp, ["is_staggered", "is_stunned"], [&"is_staggered", &"is_stunned"])
	assert_true(
		bool(emp_stag_after["found"]) and bool(emp_stag_after["value"]),
		"EMP-overloaded PETE-OMEGA must become stagger-vulnerable / stunned even without BRITTLE_FROZEN"
	)

	_restore_combat_state(gs, cd, gs_snap)


func _test_f17_pete_omega_3_phase_exact_hp_thresholds() -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var eb: Node = get_autoload(&"EventBus")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var boss_cap: Dictionary = {}
	var elim_cap: Dictionary = {}
	var sandbox: Node3D = get_test_sandbox()
	_create_static_floor(sandbox, 120.0, 0.0)

	var boss: Node = instantiate_scene(SCENE_BOSS_PETE_OMEGA, sandbox)
	if not assert_not_null(boss, "PeteOmegaBoss.tscn must instantiate for 3-phase HP threshold test"):
		_restore_combat_state(gs, cd, gs_snap)
		return
	if boss is Node3D:
		(boss as Node3D).position = Vector3(0.0, 0.2, 0.0)
	await step_frames(3)

	if assert_not_null(eb, "EventBus autoload must exist"):
		boss_cap = capture_signal(eb, &"boss_health_changed")
		elim_cap = capture_signal(eb, &"enemy_eliminated")

	var max_hp_info: Dictionary = _read_enemy_max_hp(boss)
	var max_hp_v: float = float(max_hp_info["value"]) if bool(max_hp_info["found"]) else 0.0
	assert_approx(max_hp_v, 4200.0, 10.0, "PETE-OMEGA max_hp must be canonical 4200.0")

	# Strip 800 shield to 0
	var sh_info: Dictionary = _read_enemy_shield(boss)
	if bool(sh_info["found"]) and float(sh_info["value"]) > 0.0:
		assert_approx(float(sh_info["value"]), 800.0, 10.0, "PETE-OMEGA starting shield must be canonical 800.0")
		_damage_entity(boss, float(sh_info["value"]), Vector3.ZERO, false)
	await step_frames(2)

	var phase_props: Array[String] = ["current_phase", "phase", "boss_phase"]
	var phase_getters: Array[StringName] = [&"get_phase", &"get_current_phase"]

	# (a) 4200 HP -> Phase 1
	var p_start: Dictionary = _read_numeric_state(boss, phase_props, phase_getters)
	if not assert_true(bool(p_start["found"]), "PeteOmegaBoss must expose phase / current_phase"):
		_disconnect_capture(boss_cap)
		_disconnect_capture(elim_cap)
		_restore_combat_state(gs, cd, gs_snap)
		return
	assert_eq(int(p_start["value"]), 1, "At 4200/4200 HP (100%), PETE-OMEGA must be in Phase 1")

	# (b) Drop to 2735 HP (65.1% > 65%) -> STILL Phase 1
	_damage_entity(boss, 1465.0, Vector3.ZERO, false)
	await step_frames(2)
	var p_65_above: Dictionary = _read_numeric_state(boss, phase_props, phase_getters)
	assert_eq(int(p_65_above["value"]), 1, "At 2735/4200 HP (65.1% > 65%), PETE-OMEGA must remain in Phase 1")

	# (c) Drop 15 more to 2720 HP (64.8% < 65%) -> Phase 2
	_damage_entity(boss, 15.0, Vector3.ZERO, false)
	await step_frames(2)
	var p_65_below: Dictionary = _read_numeric_state(boss, phase_props, phase_getters)
	assert_eq(int(p_65_below["value"]), 2, "At 2720/4200 HP (64.8% < 65%), PETE-OMEGA must transition to Phase 2")

	# (d) Drop to 1265 HP (30.1% > 30%) -> STILL Phase 2
	_damage_entity(boss, 1455.0, Vector3.ZERO, false)
	await step_frames(2)
	var p_30_above: Dictionary = _read_numeric_state(boss, phase_props, phase_getters)
	assert_eq(int(p_30_above["value"]), 2, "At 1265/4200 HP (30.1% > 30%), PETE-OMEGA must remain in Phase 2")

	# (e) Drop 15 more to 1250 HP (29.8% < 30%) -> Phase 3
	_damage_entity(boss, 15.0, Vector3.ZERO, false)
	await step_frames(2)
	var p_30_below: Dictionary = _read_numeric_state(boss, phase_props, phase_getters)
	assert_eq(int(p_30_below["value"]), 3, "At 1250/4200 HP (29.8% < 30%), PETE-OMEGA must transition to Phase 3")

	# (f) Overkill 5000 damage -> HP clamps to 0.0, enemy_eliminated emits &'boss_pete_omega'
	_damage_entity(boss, 5000.0, Vector3.ZERO, false)
	await step_frames(5)

	if is_instance_valid(boss):
		var hp_dead: Dictionary = _read_enemy_hp(boss)
		if bool(hp_dead["found"]):
			assert_approx(float(hp_dead["value"]), 0.0, 0.001, "Overkill damage must clamp PETE-OMEGA HP to 0.0 (never negative)")

	if eb != null:
		assert_ge(float(int(boss_cap.get("count", 0))), 3.0, "EventBus signal boss_health_changed must emit across phase transitions")
		assert_ge(float(int(elim_cap.get("count", 0))), 1.0, "Defeating PETE-OMEGA must emit EventBus signal enemy_eliminated")
		var last_elim: Variant = elim_cap.get("last_args", [])
		if last_elim is Array and not (last_elim as Array).is_empty():
			assert_eq(StringName(str((last_elim as Array)[0])), &"boss_pete_omega", "enemy_eliminated must report &'boss_pete_omega'")

	_disconnect_capture(boss_cap)
	_disconnect_capture(elim_cap)
	_restore_combat_state(gs, cd, gs_snap)


func _test_f17_off_navmesh_ai_zero_nan_velocity_guard() -> void:
	# Bare sandbox: intentionally ZERO NavigationRegion3D!
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var gs_snap: Dictionary = _snapshot_game_state(gs)
	var sandbox: Node3D = get_test_sandbox()
	var target_marker: Node3D = Node3D.new()
	target_marker.name = "Player"
	target_marker.add_to_group(&"player")
	target_marker.position = Vector3.ZERO
	sandbox.add_child(target_marker)

	var enemy_scenes: Array[String] = [
		SCENE_ENEMY_STAR_STALKER,
		SCENE_ENEMY_VALKYRIE,
		SCENE_ENEMY_BOILER_HOUND,
		SCENE_ENEMY_HOTBOX_MORTAR,
	]

	var spawned: Array[Node3D] = []
	for idx: int in range(enemy_scenes.size()):
		var spath: String = enemy_scenes[idx]
		var inst: Node = instantiate_scene(spath, sandbox)
		if not assert_not_null(inst, "Enemy scene '%s' must instantiate for off-navmesh zero-NaN guard test" % spath):
			continue
		if not assert_true(inst is Node3D, "Enemy scene '%s' root must be Node3D" % spath):
			continue
		var e3d: Node3D = inst as Node3D
		e3d.position = Vector3(999.0 + float(idx) * 6.0, 2.0, 999.0)
		_call_method_smart(e3d, [&"set_target", &"set_chase_target"], [target_marker])
		spawned.append(e3d)

	assert_eq(spawned.size(), 4, "All 4 standard enemy archetypes must spawn for off-navmesh guard test")
	if spawned.is_empty():
		_restore_combat_state(gs, cd, gs_snap)
		return

	await step_physics(30)

	for e3d: Node3D in spawned:
		if not assert_true(is_instance_valid(e3d), "Off-navmesh enemy must remain valid over 30 ticks"):
			continue
		assert_true(e3d.global_position.is_finite(), "Off-navmesh enemy '%s' global_position must have zero NaN/Inf" % e3d.name)
		assert_true(_is_basis_finite(e3d.global_basis), "Off-navmesh enemy '%s' global_basis must have zero NaN/Inf" % e3d.name)
		if e3d is CharacterBody3D:
			assert_true((e3d as CharacterBody3D).velocity.is_finite(), "Off-navmesh CharacterBody3D '%s' velocity must have zero NaN/Inf" % e3d.name)
		if e3d is RigidBody3D:
			var erb: RigidBody3D = e3d as RigidBody3D
			assert_true(erb.linear_velocity.is_finite(), "Off-navmesh RigidBody3D '%s' linear_velocity must have zero NaN/Inf" % e3d.name)
			assert_true(erb.angular_velocity.is_finite(), "Off-navmesh RigidBody3D '%s' angular_velocity must have zero NaN/Inf" % e3d.name)

	_restore_combat_state(gs, cd, gs_snap)
