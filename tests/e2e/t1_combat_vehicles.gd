extends "res://tests/e2e/E2ETestBase.gd"

# Tier 1 Feature Coverage E2E Suite -- Combat & Vehicles (F13-F17)
# 28 opaque-box happy-path tests strictly derived from:
#   - ORIGINAL_REQUEST.md (R2, AC)
#   - PROJECT.md (Interface Contracts Sec. 1-4)
#   - TEST_INFRA.md (Frozen E2ETestBase.gd contract)
#   - tier1_spec_matrix.md (Suite 3: F13=6, F14=6, F15=5, F16=6, F17=5)
#   - workspace_contract_analysis.md (Godot 4.6 parse-safety & headless rules)
#
# Parse-safety guarantees:
#   - ZERO compile-time preloads outside tests/
#   - ZERO class_name declarations or external implementation static types
#   - ZERO bare autoload identifiers (always get_autoload(&"..."))
#   - ZERO untyped walrus inference on Variant-returning expressions


func get_suite_name() -> String:
	return "Tier1_CombatVehicles"


func get_tier() -> int:
	return 1


func register_tests() -> void:
	# F13: Strictly First-Person Character Controller (6 tests)
	add_test("T1_F13_01_player_characterbody3d_and_headpivot", "F13", _t1_f13_01_player_characterbody3d_and_headpivot)
	add_test("T1_F13_02_strictly_fp_on_foot_no_3p_toggle", "F13", _t1_f13_02_strictly_fp_on_foot_no_3p_toggle)
	add_test("T1_F13_03_walk_sprint_and_crouch_slide_height", "F13", _t1_f13_03_walk_sprint_and_crouch_slide_height)
	add_test("T1_F13_04_mantle_and_tactical_lean", "F13", _t1_f13_04_mantle_and_tactical_lean)
	add_test("T1_F13_05_depth_cleared_3d_viewmodels", "F13", _t1_f13_05_depth_cleared_3d_viewmodels)
	add_test("T1_F13_06_player_health_damage_signals", "F13", _t1_f13_06_player_health_damage_signals)

	# F14: 4 Lab-Forged FP Weapons + Toggleable Grenade (6 tests)
	add_test("T1_F14_01_four_canonical_weapons_specs", "F14", _t1_f14_01_four_canonical_weapons_specs)
	add_test("T1_F14_02_weapon_slot_switch_1_to_4_signal", "F14", _t1_f14_02_weapon_slot_switch_1_to_4_signal)
	add_test("T1_F14_03_coil_nailer_fire_arc_pin_projectile", "F14", _t1_f14_03_coil_nailer_fire_arc_pin_projectile)
	add_test("T1_F14_04_cryo_scatter_freeze_and_zucrow_shield", "F14", _t1_f14_04_cryo_scatter_freeze_and_zucrow_shield)
	add_test("T1_F14_05_lorentz_railgun_pierce_hitscan_reload", "F14", _t1_f14_05_lorentz_railgun_pierce_hitscan_reload)
	add_test("T1_F14_06_wthr_grenade_toggle_emp_shader_wave", "F14", _t1_f14_06_wthr_grenade_toggle_emp_shader_wave)

	# F15: BoilerBreaker FPGA Cyberdeck & 4 Quickhacks (5 tests)
	add_test("T1_F15_01_boilerbreaker_visor_toggle_signal", "F15", _t1_f15_01_boilerbreaker_visor_toggle_signal)
	add_test("T1_F15_02_cyber_ram_pool_and_regen", "F15", _t1_f15_02_cyber_ram_pool_and_regen)
	add_test("T1_F15_03_hack_short_circuit_emp_and_rain_arc", "F15", _t1_f15_03_hack_short_circuit_emp_and_rain_arc)
	add_test("T1_F15_04_hack_optic_blind_and_iff_frenzy", "F15", _t1_f15_04_hack_optic_blind_and_iff_frenzy)
	add_test("T1_F15_05_hack_can_hijack_vehicle_unlock", "F15", _t1_f15_05_hack_can_hijack_vehicle_unlock)

	# F16: 4 Drivable Jolt 120 Hz Vehicles & Cockpit/Chase Cam (6 tests)
	add_test("T1_F16_01_four_vehicles_instantiate_jolt_specs", "F16", _t1_f16_01_four_vehicles_instantiate_jolt_specs)
	add_test("T1_F16_02_vehicle_enter_default_fp_cockpit", "F16", _t1_f16_02_vehicle_enter_default_fp_cockpit)
	add_test("T1_F16_03_vehicle_v_toggle_3p_chase_and_exit", "F16", _t1_f16_03_vehicle_v_toggle_3p_chase_and_exit)
	add_test("T1_F16_04_jolt_120hz_driving_30_ticks_telemetry", "F16", _t1_f16_04_jolt_120hz_driving_30_ticks_telemetry)
	add_test("T1_F16_05_boilermaker_special_140db_horn_stuns_drones", "F16", _t1_f16_05_boilermaker_special_140db_horn_stuns_drones)
	add_test("T1_F16_06_spin_scooter_compact_and_handbrake_boost", "F16", _t1_f16_06_spin_scooter_compact_and_handbrake_boost)

	# F17: 4 Enemy Robotics Archetypes + 3-Phase PETE-OMEGA Boss (5 tests)
	add_test("T1_F17_01_four_enemy_archetypes_stats", "F17", _t1_f17_01_four_enemy_archetypes_stats)
	add_test("T1_F17_02_enemy_weakpoint_crit_and_death_signal", "F17", _t1_f17_02_enemy_weakpoint_crit_and_death_signal)
	add_test("T1_F17_03_enemy_emp_crash_and_kamikaze", "F17", _t1_f17_03_enemy_emp_crash_and_kamikaze)
	add_test("T1_F17_04_pete_omega_stats_height_brittle_frozen", "F17", _t1_f17_04_pete_omega_stats_height_brittle_frozen)
	add_test("T1_F17_05_pete_omega_three_phases_signal", "F17", _t1_f17_05_pete_omega_three_phases_signal)


# =============================================================================
# Shared Parse-Safe Helpers (Zero Compile-Time Coupling)
# =============================================================================

func _disconnect_capture(cap: Dictionary) -> void:
	var disc: Variant = cap.get("disconnect", null)
	if disc is Callable and (disc as Callable).is_valid():
		(disc as Callable).call()


func _release_actions(actions: Array[StringName]) -> void:
	for act: StringName in actions:
		if InputMap.has_action(act):
			Input.action_release(act)


func _press_action(action_name: StringName) -> bool:
	if not InputMap.has_action(action_name):
		return false
	Input.action_press(action_name)
	return true


func _add_sandbox_floor(sandbox: Node3D, size_xz: float = 200.0, top_y: float = 0.0) -> StaticBody3D:
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.name = "TestFloor"
	floor_body.collision_layer = 0x01
	floor_body.collision_mask = 0x00
	floor_body.position = Vector3(0.0, top_y - 0.5, 0.0)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(size_xz, 1.0, size_xz)
	col.shape = box
	floor_body.add_child(col)
	sandbox.add_child(floor_body)
	return floor_body


func _add_sandbox_static_box(sandbox: Node3D, box_name: String, center_pos: Vector3, box_size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = box_name
	body.collision_layer = 0x01
	body.collision_mask = 0x00
	body.position = center_pos
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = box_size
	col.shape = box
	body.add_child(col)
	sandbox.add_child(body)
	return body


func _is_vec3_finite(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _find_first_method(obj: Object, candidates: Array[StringName]) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	for method_name: StringName in candidates:
		if obj.has_method(method_name):
			return method_name
	return &""


func _get_method_info(obj: Object, method_name: StringName) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {}
	if obj is Script:
		var scr_methods: Array[Dictionary] = (obj as Script).get_script_method_list()
		for sinfo: Dictionary in scr_methods:
			if StringName(str(sinfo.get("name", ""))) == method_name:
				return sinfo
	var mlist: Array[Dictionary] = obj.get_method_list()
	for info: Dictionary in mlist:
		if StringName(str(info.get("name", ""))) == method_name:
			return info
	return {}


func _method_accepts_zero_args(obj: Object, method_name: StringName) -> bool:
	var info: Dictionary = _get_method_info(obj, method_name)
	if info.is_empty():
		return false
	var args_var: Variant = info.get("args", [])
	var defs_var: Variant = info.get("default_args", [])
	var arg_cnt: int = (args_var as Array).size() if args_var is Array else 0
	var def_cnt: int = (defs_var as Array).size() if defs_var is Array else 0
	return (arg_cnt - def_cnt) <= 0


func _call_zero_arg_method_or_action(obj: Object, candidates: Array[StringName], fallback_action: StringName) -> bool:
	if obj != null and is_instance_valid(obj):
		for m: StringName in candidates:
			if obj.has_method(m) and _method_accepts_zero_args(obj, m):
				safe_call(obj, m, [], null)
				return true
	if fallback_action != &"":
		return _press_action(fallback_action)
	return false


func _has_property(obj: Object, prop_name: StringName) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var target: String = String(prop_name)
	var plist: Array[Dictionary] = obj.get_property_list()
	for prop: Dictionary in plist:
		if str(prop.get("name", "")) == target:
			return true
	return false


func _read_first_property(obj: Object, candidates: Array[StringName], default_val: Variant = null) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return default_val
	for prop_name: StringName in candidates:
		if _has_property(obj, prop_name):
			return obj.get(prop_name)
	return default_val


func _write_first_property(obj: Object, candidates: Array[StringName], value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop_name: StringName in candidates:
		if _has_property(obj, prop_name):
			obj.set(prop_name, value)
			return true
	return false


func _read_float_metric(obj: Object, methods: Array[StringName], props: Array[StringName], default_val: float = -1.0) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"found": false, "value": default_val}
	var m: StringName = _find_first_method(obj, methods)
	if m != &"":
		var res: Variant = safe_call(obj, m, [], null)
		if res != null and (typeof(res) == TYPE_INT or typeof(res) == TYPE_FLOAT):
			return {"found": true, "value": float(res)}
	for p: StringName in props:
		if _has_property(obj, p):
			var val: Variant = obj.get(p)
			if val != null and (typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT):
				return {"found": true, "value": float(val)}
	return {"found": false, "value": default_val}


func _read_bool_metric(obj: Object, methods: Array[StringName], props: Array[StringName]) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"found": false, "value": false}
	var m: StringName = _find_first_method(obj, methods)
	if m != &"":
		var res: Variant = safe_call(obj, m, [], null)
		if typeof(res) == TYPE_BOOL:
			return {"found": true, "value": bool(res)}
	for p: StringName in props:
		if _has_property(obj, p):
			var val: Variant = obj.get(p)
			if typeof(val) == TYPE_BOOL:
				return {"found": true, "value": bool(val)}
	return {"found": false, "value": false}


func _read_stringname_metric(obj: Object, methods: Array[StringName], props: Array[StringName]) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	var m: StringName = _find_first_method(obj, methods)
	if m != &"":
		var res: Variant = safe_call(obj, m, [], null)
		if typeof(res) == TYPE_STRING_NAME or typeof(res) == TYPE_STRING:
			return StringName(str(res))
	for p: StringName in props:
		if _has_property(obj, p):
			var val: Variant = obj.get(p)
			if typeof(val) == TYPE_STRING_NAME or typeof(val) == TYPE_STRING:
				return StringName(str(val))
	return &""


func _get_spec_field(spec: Variant, keys: Array[StringName], default_val: Variant = null) -> Variant:
	if spec == null:
		return default_val
	if spec is Dictionary:
		var d: Dictionary = spec as Dictionary
		for k: StringName in keys:
			if d.has(k):
				return d[k]
			var ks: String = String(k)
			if d.has(ks):
				return d[ks]
	elif spec is Object and is_instance_valid(spec):
		var obj: Object = spec as Object
		for k: StringName in keys:
			if _has_property(obj, k):
				return obj.get(k)
	return default_val


func _find_head_pivot(player: Node) -> Node3D:
	var matches: Array[Node] = find_nodes_by_class_or_name(player, "HeadPivot")
	for n: Node in matches:
		if n is Node3D:
			return n as Node3D
	var alt: Array[Node] = find_nodes_by_class_or_name(player, "Head")
	for n2: Node in alt:
		if n2 is Node3D and n2 != player:
			return n2 as Node3D
	return null


func _find_camera3d(root: Node) -> Camera3D:
	if root == null or not is_instance_valid(root):
		return null
	var cams: Array[Node] = find_nodes_by_class_or_name(root, "Camera3D")
	for n: Node in cams:
		if n is Camera3D:
			return n as Camera3D
	return null


func _find_weapon_rig(player: Node) -> Node:
	if player == null or not is_instance_valid(player):
		return null
	var matches: Array[Node] = find_nodes_by_class_or_name(player, "WeaponRig")
	if not matches.is_empty():
		return matches[0]
	var method_probe: Array[StringName] = [&"equip_weapon", &"switch_weapon", &"select_weapon", &"fire_primary", &"get_weapon_spec"]
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _find_first_method(cur, method_probe) != &"":
			return cur
		for child: Node in cur.get_children():
			stack.append(child)
	return null


func _find_cyberdeck(player: Node) -> Node:
	if player == null or not is_instance_valid(player):
		return null
	var tokens: Array[String] = ["CyberDeckAbility", "CyberDeck", "BoilerBreaker"]
	for tok: String in tokens:
		var matches: Array[Node] = find_nodes_by_class_or_name(player, tok)
		if not matches.is_empty():
			return matches[0]
	var method_probe: Array[StringName] = [&"toggle_hack_mode", &"execute_hack", &"execute_quickhack", &"select_quickhack"]
	var stack: Array[Node] = [player]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if _find_first_method(cur, method_probe) != &"":
			return cur
		for child: Node in cur.get_children():
			stack.append(child)
	return null


func _compute_world_mesh_aabb(root: Node) -> Dictionary:
	var result: Dictionary = {"valid": false, "aabb": AABB(), "count": 0}
	if root == null or not is_instance_valid(root):
		return result
	var merged: AABB = AABB()
	var has_any: bool = false
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var local_aabb: AABB = mi.get_aabb()
				if local_aabb.size.length_squared() > 0.0:
					var world_aabb: AABB = mi.global_transform * local_aabb
					if not has_any:
						merged = world_aabb
						has_any = true
					else:
						merged = merged.merge(world_aabb)
					count += 1
		for child: Node in cur.get_children():
			stack.append(child)
	result["valid"] = has_any
	result["aabb"] = merged
	result["count"] = count
	return result


func _has_global_shader_param(param_name: StringName) -> bool:
	var list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	var target: String = String(param_name)
	for entry: String in list:
		if entry == target:
			return true
	return false


func _get_global_shader_param(param_name: StringName, fallback: Variant) -> Variant:
	if not _has_global_shader_param(param_name):
		return fallback
	var val: Variant = RenderingServer.global_shader_parameter_get(param_name)
	if val == null:
		return fallback
	return val


func _set_global_shader_param(param_name: StringName, value: Variant) -> bool:
	if not _has_global_shader_param(param_name):
		return false
	RenderingServer.global_shader_parameter_set(param_name, value)
	return true


func _snapshot_gamestate(gs: Node) -> Dictionary:
	var snap: Dictionary = {"has_dict": false, "dict": {}, "props": {}}
	if gs == null or not is_instance_valid(gs):
		return snap
	if gs.has_method(&"to_dict"):
		var raw: Variant = safe_call(gs, &"to_dict", [], null)
		if raw is Dictionary:
			snap["has_dict"] = true
			snap["dict"] = (raw as Dictionary).duplicate(true)
	var keys: Array[StringName] = [
		&"cyber_ram", &"max_cyber_ram", &"hp", &"health", &"player_health", &"armor", &"player_armor",
		&"grit_tokens", &"unlocked_weapons", &"unlocked_quickhacks", &"active_weapon_id",
		&"current_weapon_id", &"grenade_count", &"grenade_type", &"active_grenade_id",
		&"rain_wetness", &"vehicle_third_person_camera",
	]
	var prop_snap: Dictionary = {}
	for k: StringName in keys:
		if _has_property(gs, k):
			var v: Variant = gs.get(k)
			if v is Array:
				prop_snap[k] = (v as Array).duplicate(true)
			elif v is Dictionary:
				prop_snap[k] = (v as Dictionary).duplicate(true)
			else:
				prop_snap[k] = v
	snap["props"] = prop_snap
	return snap


func _restore_gamestate(gs: Node, snap: Dictionary) -> void:
	if gs == null or not is_instance_valid(gs):
		return
	var d: Variant = snap.get("dict", null)
	if bool(snap.get("has_dict", false)) and gs.has_method(&"from_dict") and d is Dictionary:
		safe_call(gs, &"from_dict", [(d as Dictionary).duplicate(true)], null)
	else:
		var prop_snap_var: Variant = snap.get("props", {})
		if prop_snap_var is Dictionary:
			var prop_snap: Dictionary = prop_snap_var as Dictionary
			for k_var: Variant in prop_snap.keys():
				var k: StringName = StringName(str(k_var))
				if _has_property(gs, k):
					var v: Variant = prop_snap[k_var]
					if v is Array:
						gs.set(k, (v as Array).duplicate(true))
					elif v is Dictionary:
						gs.set(k, (v as Dictionary).duplicate(true))
					else:
						gs.set(k, v)


func _unlock_all_weapons(gs: Node, rig: Node) -> void:
	var weapon_ids: Array[StringName] = [
		&"coil_nailer_2k1",
		&"cryo_scatter_12",
		&"zucrow_carbine",
		&"lorentz_railgun",
	]
	var unlock_methods: Array[StringName] = [&"unlock_weapon", &"add_weapon", &"grant_weapon"]
	for wid: StringName in weapon_ids:
		var gs_m: StringName = _find_first_method(gs, unlock_methods)
		if gs_m != &"":
			safe_call(gs, gs_m, [wid], null)
		var rig_m: StringName = _find_first_method(rig, unlock_methods)
		if rig_m != &"":
			safe_call(rig, rig_m, [wid], null)
	if gs != null and _has_property(gs, &"unlocked_weapons"):
		var raw_w: Variant = gs.get(&"unlocked_weapons")
		if raw_w is Array:
			var arr_w: Array = raw_w as Array
			for wid: StringName in weapon_ids:
				if not arr_w.has(wid) and not arr_w.has(String(wid)):
					arr_w.append(wid)
		elif raw_w is Dictionary:
			var dict_w: Dictionary = raw_w as Dictionary
			for wid: StringName in weapon_ids:
				dict_w[wid] = true


func _unlock_all_quickhacks(gs: Node, deck: Node) -> void:
	var hack_ids: Array[StringName] = [
		&"hack_short_circuit",
		&"hack_optic_blind",
		&"hack_iff_frenzy",
		&"hack_can_hijack",
	]
	var unlock_methods: Array[StringName] = [&"unlock_quickhack", &"unlock_hack", &"grant_quickhack"]
	for hid: StringName in hack_ids:
		var gs_m: StringName = _find_first_method(gs, unlock_methods)
		if gs_m != &"":
			safe_call(gs, gs_m, [hid], null)
		var deck_m: StringName = _find_first_method(deck, unlock_methods)
		if deck_m != &"":
			safe_call(deck, deck_m, [hid], null)
	if gs != null and _has_property(gs, &"unlocked_quickhacks"):
		var raw_h: Variant = gs.get(&"unlocked_quickhacks")
		if raw_h is Array:
			var arr_h: Array = raw_h as Array
			for hid: StringName in hack_ids:
				if not arr_h.has(hid) and not arr_h.has(String(hid)):
					arr_h.append(hid)
		elif raw_h is Dictionary:
			var dict_h: Dictionary = raw_h as Dictionary
			for hid: StringName in hack_ids:
				dict_h[hid] = true


func _invoke_damage(target: Node, amount: float, is_weakpoint: bool = false, is_emp: bool = false, source_pos: Vector3 = Vector3.ZERO, dmg_type: StringName = &"kinetic") -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var candidates: Array[StringName] = [&"take_damage", &"apply_damage", &"damage", &"receive_damage", &"hit"]
	var method_name: StringName = _find_first_method(target, candidates)
	if method_name == &"":
		return false
	var info: Dictionary = _get_method_info(target, method_name)
	var args_spec_var: Variant = info.get("args", [])
	var call_args: Array = []
	if args_spec_var is Array:
		var args_spec: Array = args_spec_var as Array
		for i: int in range(args_spec.size()):
			var arg_dict: Dictionary = args_spec[i] as Dictionary
			var aname: String = str(arg_dict.get("name", "")).to_lower()
			var atype: int = int(arg_dict.get("type", TYPE_NIL))
			if i == 0:
				call_args.append(amount)
			elif atype == TYPE_OBJECT:
				call_args.append(null)
			elif atype == TYPE_VECTOR3 or (atype == TYPE_NIL and (aname.contains("source") or aname.contains("pos") or aname.contains("origin") or aname.contains("dir"))):
				call_args.append(source_pos)
			elif atype == TYPE_BOOL:
				if aname.contains("emp"):
					call_args.append(is_emp)
				elif aname.contains("weak") or aname.contains("crit") or aname.contains("head"):
					call_args.append(is_weakpoint)
				elif aname.contains("cryo") or aname.contains("freeze"):
					call_args.append(dmg_type == &"cryo")
				else:
					call_args.append(is_weakpoint if not is_emp else is_emp)
			elif atype == TYPE_STRING_NAME:
				call_args.append(&"emp" if is_emp else dmg_type)
			elif atype == TYPE_STRING:
				call_args.append("emp" if is_emp else String(dmg_type))
			elif atype == TYPE_FLOAT:
				if aname.contains("mult") or aname.contains("crit"):
					call_args.append(2.0 if is_weakpoint else 1.0)
				else:
					call_args.append(0.0)
			elif atype == TYPE_INT:
				call_args.append(0)
			elif atype == TYPE_DICTIONARY:
				call_args.append({
					"is_weakpoint": is_weakpoint,
					"is_emp": is_emp,
					"source": source_pos,
					"damage_type": dmg_type,
				})
			else:
				if aname.contains("emp"):
					call_args.append(is_emp)
				elif aname.contains("weak") or aname.contains("crit"):
					call_args.append(is_weakpoint)
				elif aname.contains("type"):
					call_args.append(&"emp" if is_emp else dmg_type)
				else:
					call_args.append(null)
	else:
		call_args.append(amount)
	target.callv(method_name, call_args)
	return true


func _read_entity_hp(entity: Node) -> Dictionary:
	var hp_methods: Array[StringName] = [&"get_hp", &"get_health", &"get_current_hp", &"get_current_health"]
	var hp_props: Array[StringName] = [&"hp", &"current_hp", &"health", &"current_health"]
	return _read_float_metric(entity, hp_methods, hp_props, -1.0)


func _read_entity_max_hp(entity: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_max_hp", &"get_max_health"]
	var props: Array[StringName] = [&"max_hp", &"max_health"]
	var res: Dictionary = _read_float_metric(entity, methods, props, -1.0)
	if not bool(res["found"]):
		res = _read_entity_hp(entity)
	return res


func _read_entity_shield(entity: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_shield", &"get_current_shield", &"get_shields"]
	var props: Array[StringName] = [&"shield", &"current_shield", &"shields", &"shield_hp"]
	return _read_float_metric(entity, methods, props, -1.0)


func _read_entity_max_shield(entity: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_max_shield", &"get_max_shields"]
	var props: Array[StringName] = [&"max_shield", &"max_shields", &"max_shield_hp"]
	var res: Dictionary = _read_float_metric(entity, methods, props, -1.0)
	if not bool(res["found"]):
		res = _read_entity_shield(entity)
	return res


func _is_entity_dead(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity) or entity.is_queued_for_deletion():
		return true
	var dead_m: Array[StringName] = [&"is_dead", &"is_eliminated", &"is_defeated"]
	var dead_p: Array[StringName] = [&"is_dead", &"dead", &"eliminated", &"defeated"]
	var dead_res: Dictionary = _read_bool_metric(entity, dead_m, dead_p)
	if bool(dead_res["found"]) and bool(dead_res["value"]):
		return true
	var alive_m: Array[StringName] = [&"is_alive"]
	var alive_p: Array[StringName] = [&"is_alive", &"alive"]
	var alive_res: Dictionary = _read_bool_metric(entity, alive_m, alive_p)
	if bool(alive_res["found"]) and not bool(alive_res["value"]):
		return true
	var hp_res: Dictionary = _read_entity_hp(entity)
	if bool(hp_res["found"]) and float(hp_res["value"]) <= 0.0:
		return true
	return false


func _is_brittle_frozen(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var m_list: Array[StringName] = [&"is_brittle_frozen", &"is_frozen", &"has_brittle_frozen"]
	var p_list: Array[StringName] = [&"brittle_frozen", &"is_brittle_frozen", &"is_frozen", &"frozen"]
	var bres: Dictionary = _read_bool_metric(entity, m_list, p_list)
	if bool(bres["found"]) and bool(bres["value"]):
		return true
	if entity.has_method(&"has_status"):
		var hs1: Variant = safe_call(entity, &"has_status", [&"BRITTLE_FROZEN"], false)
		if typeof(hs1) == TYPE_BOOL and bool(hs1):
			return true
		var hs2: Variant = safe_call(entity, &"has_status", [&"brittle_frozen"], false)
		if typeof(hs2) == TYPE_BOOL and bool(hs2):
			return true
	var timer_res: Dictionary = _read_float_metric(entity, [&"get_freeze_timer", &"get_brittle_timer"], [&"freeze_timer", &"brittle_timer", &"brittle_frozen_timer"], 0.0)
	if bool(timer_res["found"]) and float(timer_res["value"]) > 0.0:
		return true
	if _has_property(entity, &"status_effects"):
		var se: Variant = entity.get(&"status_effects")
		if se is Dictionary:
			var sed: Dictionary = se as Dictionary
			if sed.has(&"BRITTLE_FROZEN") or sed.has("BRITTLE_FROZEN") or sed.has(&"brittle_frozen"):
				return true
		elif se is Array:
			var sea: Array = se as Array
			if sea.has(&"BRITTLE_FROZEN") or sea.has("BRITTLE_FROZEN") or sea.has(&"brittle_frozen"):
				return true
	return false


func _is_entity_stunned_or_emp(entity: Node) -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var m_list: Array[StringName] = [&"is_stunned", &"is_emp_stunned", &"is_crashing", &"is_disrupted"]
	var p_list: Array[StringName] = [&"is_stunned", &"stunned", &"is_emp_stunned", &"emp_stunned", &"is_crashing", &"crashing", &"is_disrupted"]
	var bres: Dictionary = _read_bool_metric(entity, m_list, p_list)
	if bool(bres["found"]) and bool(bres["value"]):
		return true
	var tres: Dictionary = _read_float_metric(entity, [&"get_stun_timer", &"get_emp_timer"], [&"stun_timer", &"emp_stun_timer", &"emp_timer", &"disrupt_timer"], 0.0)
	if bool(tres["found"]) and float(tres["value"]) > 0.0:
		return true
	var state_sn: StringName = _read_stringname_metric(entity, [&"get_state_name", &"get_ai_state"], [&"state_name", &"ai_state_name", &"state"])
	var state_low: String = String(state_sn).to_lower()
	if state_low.contains("stun") or state_low.contains("emp") or state_low.contains("crash") or state_low.contains("disrupt"):
		return true
	return false


func _read_active_weapon_id(player: Node, rig: Node) -> StringName:
	var methods: Array[StringName] = [&"get_active_weapon_id", &"get_current_weapon_id", &"get_equipped_weapon_id", &"get_weapon_id"]
	var props: Array[StringName] = [&"active_weapon_id", &"current_weapon_id", &"equipped_weapon_id", &"weapon_id"]
	var wid: StringName = _read_stringname_metric(rig, methods, props)
	if wid == &"":
		wid = _read_stringname_metric(player, methods, props)
	return wid


func _read_weapon_mag(player: Node, rig: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_ammo_in_mag", &"get_current_mag", &"get_mag_ammo", &"get_ammo"]
	var props: Array[StringName] = [&"ammo_in_mag", &"current_ammo", &"mag_ammo", &"current_mag"]
	var res: Dictionary = _read_float_metric(rig, methods, props, -1.0)
	if not bool(res["found"]):
		res = _read_float_metric(player, methods, props, -1.0)
	if not bool(res["found"]):
		for host: Node in [rig, player]:
			if host == null or not is_instance_valid(host):
				continue
			if host.has_method(&"get_ammo_state") and _method_accepts_zero_args(host, &"get_ammo_state"):
				var st_var: Variant = safe_call(host, &"get_ammo_state", [], null)
				if st_var is Dictionary:
					var st: Dictionary = st_var as Dictionary
					for k: String in ["mag", "ammo_in_mag", "current_mag"]:
						if st.has(k):
							var mv: Variant = st[k]
							if typeof(mv) == TYPE_INT or typeof(mv) == TYPE_FLOAT:
								return {"found": true, "value": float(mv)}
	return res


func _equip_weapon_by_id_or_slot(player: Node, rig: Node, weapon_id: StringName, slot_1_based: int) -> bool:
	var by_id_methods: Array[StringName] = [&"equip_weapon", &"switch_weapon", &"select_weapon", &"set_weapon"]
	for target_obj: Node in [rig, player]:
		if target_obj == null:
			continue
		var m: StringName = _find_first_method(target_obj, by_id_methods)
		if m != &"":
			var info: Dictionary = _get_method_info(target_obj, m)
			var args_spec_var: Variant = info.get("args", [])
			if args_spec_var is Array and (args_spec_var as Array).size() >= 1:
				var first_arg: Dictionary = (args_spec_var as Array)[0] as Dictionary
				var atype: int = int(first_arg.get("type", TYPE_NIL))
				if atype == TYPE_INT:
					safe_call(target_obj, m, [slot_1_based - 1], null)
				else:
					safe_call(target_obj, m, [weapon_id], null)
				return true
	var slot_methods: Array[StringName] = [&"equip_slot", &"switch_slot", &"select_slot", &"switch_to_slot"]
	for target_obj2: Node in [rig, player]:
		if target_obj2 == null:
			continue
		var sm: StringName = _find_first_method(target_obj2, slot_methods)
		if sm != &"":
			safe_call(target_obj2, sm, [slot_1_based - 1], null)
			if _read_active_weapon_id(player, rig) != weapon_id:
				safe_call(target_obj2, sm, [slot_1_based], null)
			return true
	var slot_action: StringName = StringName("weapon_%d" % slot_1_based)
	if InputMap.has_action(slot_action):
		Input.action_press(slot_action)
		return true
	return false


func _read_cyber_ram(deck: Node, gs: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_cyber_ram", &"get_ram", &"get_current_ram"]
	var props: Array[StringName] = [&"cyber_ram", &"current_ram", &"ram"]
	var res: Dictionary = _read_float_metric(deck, methods, props, -1.0)
	if not bool(res["found"]):
		res = _read_float_metric(gs, methods, props, -1.0)
	return res


func _read_max_cyber_ram(deck: Node, gs: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_max_cyber_ram", &"get_max_ram"]
	var props: Array[StringName] = [&"max_cyber_ram", &"max_ram"]
	var res: Dictionary = _read_float_metric(deck, methods, props, -1.0)
	if not bool(res["found"]):
		res = _read_float_metric(gs, methods, props, -1.0)
	return res


func _set_cyber_ram(deck: Node, gs: Node, current_val: float, max_val: float) -> bool:
	var ok: bool = false
	var max_methods: Array[StringName] = [&"set_max_cyber_ram", &"set_max_ram"]
	var cur_methods: Array[StringName] = [&"set_cyber_ram", &"set_ram"]
	var max_props: Array[StringName] = [&"max_cyber_ram", &"max_ram"]
	var cur_props: Array[StringName] = [&"cyber_ram", &"current_ram", &"ram"]
	for obj: Node in [gs, deck]:
		if obj == null or not is_instance_valid(obj):
			continue
		var mm: StringName = _find_first_method(obj, max_methods)
		if mm != &"":
			safe_call(obj, mm, [max_val], null)
			ok = true
		elif _write_first_property(obj, max_props, max_val):
			ok = true
		var cm: StringName = _find_first_method(obj, cur_methods)
		if cm != &"":
			safe_call(obj, cm, [current_val], null)
			ok = true
		elif _write_first_property(obj, cur_props, current_val):
			ok = true
	return ok


func _execute_quickhack_on_target(player: Node, deck: Node, hack_id: StringName, target: Node3D) -> bool:
	var exec_methods: Array[StringName] = [
		&"execute_quickhack",
		&"execute_hack",
		&"cast_quickhack",
		&"perform_quickhack",
		&"apply_quickhack",
		&"use_quickhack",
	]
	for host: Node in [deck, player]:
		if host == null or not is_instance_valid(host):
			continue
		var m: StringName = _find_first_method(host, exec_methods)
		if m != &"":
			var info: Dictionary = _get_method_info(host, m)
			var args_spec_var: Variant = info.get("args", [])
			if args_spec_var is Array:
				var args_spec: Array = args_spec_var as Array
				if args_spec.size() >= 2:
					var a0: Dictionary = args_spec[0] as Dictionary
					var a0_type: int = int(a0.get("type", TYPE_NIL))
					var a0_name: String = str(a0.get("name", "")).to_lower()
					if a0_type == TYPE_OBJECT:
						var call_obj: Array = [target, hack_id]
						if args_spec.size() == 3:
							call_obj.append(true)
						host.callv(m, call_obj)
					elif a0_type == TYPE_STRING_NAME or a0_type == TYPE_STRING or (a0_type == TYPE_NIL and (a0_name.contains("hack") or a0_name == "id" or a0_name.ends_with("_id"))):
						var call_a: Array = [hack_id, target]
						if args_spec.size() == 3:
							call_a.append(true)
						host.callv(m, call_a)
					else:
						var call_b: Array = [target, hack_id]
						if args_spec.size() == 3:
							call_b.append(true)
						host.callv(m, call_b)
					return true
				elif args_spec.size() == 1:
					var sel_m: StringName = _find_first_method(host, [&"select_quickhack", &"set_selected_quickhack", &"set_active_quickhack"])
					if sel_m != &"":
						safe_call(host, sel_m, [hack_id], null)
					var single_a: Dictionary = args_spec[0] as Dictionary
					var stype: int = int(single_a.get("type", TYPE_NIL))
					var sname: String = str(single_a.get("name", "")).to_lower()
					if stype == TYPE_OBJECT:
						host.call(m, target)
					elif stype == TYPE_STRING_NAME or stype == TYPE_STRING or (stype == TYPE_NIL and (sname.contains("hack") or sname == "id" or sname.ends_with("_id"))):
						host.call(m, hack_id)
					else:
						host.call(m, target)
					return true
				else:
					var sel_m0: StringName = _find_first_method(host, [&"select_quickhack", &"set_selected_quickhack", &"set_active_quickhack"])
					if sel_m0 != &"":
						safe_call(host, sel_m0, [hack_id], null)
					host.call(m)
					return true
	# Opaque-box fallback: select quickhack + press canonical [Q] hack_execute action
	for host2: Node in [deck, player]:
		if host2 == null or not is_instance_valid(host2):
			continue
		var sel_fb: StringName = _find_first_method(host2, [&"select_quickhack", &"set_selected_quickhack", &"set_active_quickhack"])
		if sel_fb != &"":
			safe_call(host2, sel_fb, [hack_id], null)
	if InputMap.has_action(&"hack_execute"):
		Input.action_press(&"hack_execute")
		return true
	return false


func _enter_vehicle_helper(player: Node, vehicle: Node) -> bool:
	var p_methods: Array[StringName] = [&"enter_vehicle", &"board_vehicle", &"mount_vehicle"]
	var pm: StringName = _find_first_method(player, p_methods)
	if pm != &"":
		var pinfo: Dictionary = _get_method_info(player, pm)
		var pargs: Variant = pinfo.get("args", [])
		if pargs is Array and (pargs as Array).size() >= 1:
			player.call(pm, vehicle)
		else:
			player.call(pm)
		return true
	var v_methods: Array[StringName] = [&"enter_vehicle", &"mount_driver", &"set_driver", &"enter", &"board"]
	var vm: StringName = _find_first_method(vehicle, v_methods)
	if vm != &"":
		var vinfo: Dictionary = _get_method_info(vehicle, vm)
		var vargs: Variant = vinfo.get("args", [])
		if vargs is Array and (vargs as Array).size() >= 1:
			vehicle.call(vm, player)
		else:
			vehicle.call(vm)
		return true
	return false


func _exit_vehicle_helper(player: Node, vehicle: Node) -> bool:
	var p_methods: Array[StringName] = [&"exit_vehicle", &"leave_vehicle", &"dismount_vehicle"]
	var pm: StringName = _find_first_method(player, p_methods)
	if pm != &"":
		player.call(pm)
		return true
	var v_methods: Array[StringName] = [&"exit_vehicle", &"dismount_driver", &"remove_driver", &"exit"]
	var vm: StringName = _find_first_method(vehicle, v_methods)
	if vm != &"":
		vehicle.call(vm)
		return true
	return false


func _read_vehicle_third_person(player: Node, vehicle: Node) -> Dictionary:
	var methods: Array[StringName] = [&"is_third_person", &"is_third_person_camera", &"is_chase_camera", &"is_chase_cam"]
	var props: Array[StringName] = [&"is_third_person", &"third_person", &"use_third_person", &"chase_camera_active", &"is_chase_cam", &"vehicle_third_person_camera"]
	var vres: Dictionary = _read_bool_metric(vehicle, methods, props)
	if bool(vres["found"]):
		return vres
	var pres: Dictionary = _read_bool_metric(player, methods, props)
	if bool(pres["found"]):
		return pres
	var cam: Camera3D = _find_camera3d(player)
	if cam != null:
		var cres: Dictionary = _read_bool_metric(cam, methods, props)
		if bool(cres["found"]):
			return cres
	var gs: Node = get_autoload(&"GameState")
	if gs != null and is_instance_valid(gs) and _has_property(gs, &"vehicle_third_person_camera"):
		var raw_tp: Variant = gs.get(&"vehicle_third_person_camera")
		if typeof(raw_tp) == TYPE_BOOL:
			return {"found": true, "value": bool(raw_tp)}
	return {"found": false, "value": false}


func _toggle_vehicle_camera_helper(player: Node, vehicle: Node) -> bool:
	var methods: Array[StringName] = [&"toggle_camera_mode", &"toggle_vehicle_camera", &"toggle_chase_camera", &"toggle_camera"]
	for host: Node in [vehicle, player, _find_camera3d(player)]:
		if host == null or not is_instance_valid(host):
			continue
		var m: StringName = _find_first_method(host, methods)
		if m != &"":
			host.call(m)
			return true
	return _press_action(&"vehicle_camera_toggle")


func _aim_player_at_point(player: Node3D, head_pivot: Node3D, target_world: Vector3) -> void:
	if player == null or head_pivot == null:
		return
	var origin: Vector3 = head_pivot.global_position
	var to_target: Vector3 = target_world - origin
	if to_target.length_squared() < 0.0001:
		return
	var horiz: Vector3 = Vector3(to_target.x, 0.0, to_target.z)
	if horiz.length_squared() > 0.0001:
		var yaw: float = atan2(-horiz.x, -horiz.z)
		player.rotation.y = yaw
	var horiz_len: float = horiz.length()
	var pitch: float = atan2(to_target.y, maxf(horiz_len, 0.0001))
	head_pivot.rotation.x = clampf(pitch, -1.4, 1.4)


func _signal_emissions_contain_value(cap: Dictionary, arg_index: int, expected: Variant) -> bool:
	var args_list_var: Variant = cap.get("args", [])
	if not (args_list_var is Array):
		return false
	var args_list: Array = args_list_var as Array
	for emission_var: Variant in args_list:
		if emission_var is Array:
			var emission: Array = emission_var as Array
			if emission.size() > arg_index:
				var actual: Variant = emission[arg_index]
				if typeof(actual) == TYPE_STRING_NAME or typeof(actual) == TYPE_STRING:
					if String(actual) == String(expected):
						return true
				elif actual == expected:
					return true
	return false


# =============================================================================
# F13: Strictly First-Person Character Controller (6 Tests)
# =============================================================================

func _t1_f13_01_player_characterbody3d_and_headpivot() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "res://entities/player/Player.tscn must instantiate"):
		return
	await step_frames(2)

	assert_true(player is CharacterBody3D, "Player.tscn root must be a CharacterBody3D")
	if player is CharacterBody3D:
		var body: CharacterBody3D = player as CharacterBody3D
		assert_eq(body.collision_layer, 0x02, "Player collision_layer must be PLAYER_BODY (0x02)")
		assert_eq(body.collision_mask, 0x1D, "Player collision_mask must be 0x1D")

	assert_true(has_collision_shape(player), "Player.tscn must have a valid CollisionShape3D")

	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(head_pivot, "Player.tscn must contain a HeadPivot Node3D"):
		return
	assert_approx(head_pivot.position.y, 1.68, 0.15, "Standing HeadPivot.position.y must be ~1.68m")

	var cam: Camera3D = _find_camera3d(head_pivot)
	assert_not_null(cam, "HeadPivot must contain a FirstPersonCamera3D / Camera3D child")

	var fp_cam_script: Resource = load_res("res://entities/player/FirstPersonCamera3D.gd")
	assert_not_null(fp_cam_script, "res://entities/player/FirstPersonCamera3D.gd must exist and load")


func _t1_f13_02_strictly_fp_on_foot_no_3p_toggle() -> void:
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(bus, "EventBus autoload required"):
		return
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		return
	await step_frames(2)

	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(head_pivot, "Player must contain HeadPivot"):
		return
	var cam: Camera3D = _find_camera3d(head_pivot)
	if not assert_not_null(cam, "HeadPivot must contain Camera3D"):
		return

	var has_cam_sig: bool = assert_true(bus.has_signal(&"vehicle_camera_mode_changed"), "EventBus must define vehicle_camera_mode_changed")
	var cap: Dictionary = capture_signal(bus, &"vehicle_camera_mode_changed") if has_cam_sig else {}

	# Attempt [V] toggle while strictly on foot — must NOT switch to 3P chase cam
	_press_action(&"vehicle_camera_toggle")
	await step_frames(3)
	_release_actions([&"vehicle_camera_toggle"])

	# Also verify any direct toggle method refuses to enter 3P on foot
	var toggle_m: StringName = _find_first_method(player, [&"toggle_camera_mode", &"toggle_vehicle_camera"])
	if toggle_m != &"":
		safe_call(player, toggle_m, [], null)
	await step_frames(2)

	var switched_to_3p: bool = _signal_emissions_contain_value(cap, 0, true)
	var cam_sig_count: int = int(cap.get("count", 0))
	_disconnect_capture(cap)

	assert_false(switched_to_3p, "On-foot [V] MUST NOT emit vehicle_camera_mode_changed(true)")
	assert_eq(cam_sig_count, 0, "On-foot player MUST NOT emit vehicle_camera_mode_changed")

	var cam_local_z: float = absf(cam.position.z)
	assert_le(cam_local_z, 0.35, "On-foot Camera3D local Z offset must remain <= 0.35m (strictly FP)")
	assert_le(cam.position.length(), 0.5, "On-foot Camera3D must remain tightly anchored at HeadPivot")

	var tp_state: Dictionary = _read_vehicle_third_person(player, null)
	if bool(tp_state["found"]):
		assert_false(bool(tp_state["value"]), "On-foot player must never report is_third_person == true")


func _t1_f13_03_walk_sprint_and_crouch_slide_height() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 300.0, 0.0)

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate"):
		return
	if not assert_true(player_node is CharacterBody3D, "Player must be CharacterBody3D"):
		return
	var player: CharacterBody3D = player_node as CharacterBody3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	await step_physics(8)

	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(head_pivot, "Player must have HeadPivot"):
		return
	var stand_y: float = head_pivot.position.y
	assert_in_range(stand_y, 1.45, 1.90, "Standing HeadPivot.y must start near 1.68m")

	# Phase 1: Walk forward for 15 physics ticks
	var walk_start: Vector3 = player.global_position
	assert_true(_press_action(&"move_forward"), "InputMap must have move_forward action")
	await step_physics(15)
	var walk_end: Vector3 = player.global_position
	_release_actions([&"move_forward"])
	var walk_disp: float = Vector2(walk_end.x - walk_start.x, walk_end.z - walk_start.z).length()

	# Let velocity settle briefly
	await step_physics(10)

	# Phase 2: Sprint forward for 15 physics ticks
	var sprint_start: Vector3 = player.global_position
	_press_action(&"move_forward")
	assert_true(_press_action(&"sprint"), "InputMap must have sprint action")
	await step_physics(15)
	var sprint_end: Vector3 = player.global_position
	var sprint_disp: float = Vector2(sprint_end.x - sprint_start.x, sprint_end.z - sprint_start.z).length()

	# Phase 3: Crouch-slide from sprint for 15 physics ticks, sampling lowest HeadPivot.y
	assert_true(_press_action(&"crouch"), "InputMap must have crouch action")
	var min_head_y: float = head_pivot.position.y
	for _tick: int in range(15):
		await step_physics(1)
		if head_pivot.position.y < min_head_y:
			min_head_y = head_pivot.position.y

	_release_actions([&"move_forward", &"sprint", &"crouch"])

	assert_true(_is_vec3_finite(player.global_position), "Player position must remain finite after walk/sprint/slide")
	assert_true(_is_vec3_finite(player.velocity), "Player velocity must remain finite after walk/sprint/slide")
	assert_gt(walk_disp, 0.2, "Walking forward 15 physics ticks must produce > 0.2m horizontal displacement")
	assert_gt(sprint_disp, walk_disp, "Sprint displacement must exceed normal walk displacement")
	assert_in_range(min_head_y, 0.75, 1.15, "Crouch-slide HeadPivot.y must drop to ~0.95m (in [0.75, 1.15])")


func _t1_f13_04_mantle_and_tactical_lean() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate"):
		return
	if not assert_true(player_node is CharacterBody3D, "Player must be CharacterBody3D"):
		return
	var player: CharacterBody3D = player_node as CharacterBody3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	player.rotation = Vector3.ZERO
	await step_physics(8)

	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(head_pivot, "Player must have HeadPivot"):
		return
	var cam: Camera3D = _find_camera3d(head_pivot)
	if not assert_not_null(cam, "Player must have Camera3D under HeadPivot"):
		return

	var base_x: float = head_pivot.position.x + cam.position.x
	var base_roll: float = head_pivot.rotation.z + cam.rotation.z

	# Tactical lean left
	assert_true(_press_action(&"lean_left"), "InputMap must have lean_left action")
	await step_physics(15)
	var left_dx: float = absf((head_pivot.position.x + cam.position.x) - base_x)
	var left_droll: float = absf((head_pivot.rotation.z + cam.rotation.z) - base_roll)
	_release_actions([&"lean_left"])

	# Tactical lean right
	assert_true(_press_action(&"lean_right"), "InputMap must have lean_right action")
	await step_physics(20)
	var right_dx: float = absf((head_pivot.position.x + cam.position.x) - base_x)
	var right_droll: float = absf((head_pivot.rotation.z + cam.rotation.z) - base_roll)
	_release_actions([&"lean_right"])

	# Return to neutral center
	await step_physics(30)
	var return_dx: float = absf((head_pivot.position.x + cam.position.x) - base_x)
	var return_droll: float = absf((head_pivot.rotation.z + cam.rotation.z) - base_roll)

	assert_gt(maxf(left_dx, left_droll), 0.02, "lean_left must shift camera/HeadPivot laterally or roll")
	assert_gt(maxf(right_dx, right_droll), 0.02, "lean_right must shift camera/HeadPivot laterally or roll")
	assert_le(return_dx, 0.12, "Releasing lean must return lateral camera offset cleanly toward 0")
	assert_le(return_droll, 0.12, "Releasing lean must return camera roll cleanly toward 0")

	# Mantle test: place waist-high 1.1m static ledge 0.9m directly ahead (-Z) with zero capsule overlap
	_add_sandbox_static_box(sandbox, "MantleLedge", Vector3(0.0, 0.55, -2.15), Vector3(4.0, 1.1, 2.5))
	await step_physics(2)

	var pre_y: float = player.global_position.y
	var max_y: float = pre_y
	_press_action(&"move_forward")
	for step_idx: int in range(55):
		if step_idx == 8 or step_idx == 24:
			_press_action(&"jump")
		elif step_idx == 14 or step_idx == 30:
			_release_actions([&"jump"])
		await step_physics(1)
		if player.global_position.y > max_y:
			max_y = player.global_position.y
	_release_actions([&"move_forward", &"jump"])

	assert_true(_is_vec3_finite(player.global_position), "Player transform must remain finite during mantle")
	assert_true(_is_vec3_finite(player.velocity), "Player velocity must remain finite during mantle")
	assert_gt(max_y, pre_y + 0.5, "Jump/mantle against waist-high 1.1m ledge must elevate player cleanly")


func _t1_f13_05_depth_cleared_3d_viewmodels() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		return
	await step_frames(2)

	var weapon_rig: Node = _find_weapon_rig(player)
	var cyberdeck: Node = _find_cyberdeck(player)
	assert_not_null(weapon_rig, "Player.tscn must contain WeaponRig 3D viewmodel node")
	assert_not_null(cyberdeck, "Player.tscn must contain BoilerBreaker / CyberDeckAbility node")

	var rig_has_mesh: bool = has_mesh_geometry(weapon_rig) if weapon_rig != null else false
	var deck_has_mesh: bool = has_mesh_geometry(cyberdeck) if cyberdeck != null else false
	assert_true(rig_has_mesh or has_mesh_geometry(player), "WeaponRig must contain non-empty 3D viewmodel mesh geometry")
	assert_true(deck_has_mesh or rig_has_mesh, "BoilerBreaker / viewmodel rig must contain 3D mesh geometry")

	# Check anti-wall-clipping depth-clear protection:
	# (1) SubViewport viewmodel, OR (2) no_depth_test / depth_test_disabled material, OR (3) dedicated render layer (!= 1)
	var has_depth_clear: bool = false
	var subviewports: Array[Node] = find_nodes_by_class_or_name(player, "SubViewport")
	if not subviewports.is_empty():
		has_depth_clear = true

	if not has_depth_clear:
		var search_roots: Array[Node] = []
		if weapon_rig != null:
			search_roots.append(weapon_rig)
		if cyberdeck != null:
			search_roots.append(cyberdeck)
		if search_roots.is_empty():
			search_roots.append(player)
		for root_node: Node in search_roots:
			var meshes: Array[Node] = find_nodes_by_class_or_name(root_node, "MeshInstance3D")
			for mnode: Node in meshes:
				if not (mnode is MeshInstance3D):
					continue
				var mi: MeshInstance3D = mnode as MeshInstance3D
				if mi.layers != 1:
					has_depth_clear = true
					break
				var mats: Array[Material] = []
				if mi.material_override != null:
					mats.append(mi.material_override)
				if mi.mesh != null:
					for sidx: int in range(mi.mesh.get_surface_count()):
						var am: Material = mi.get_active_material(sidx)
						if am != null:
							mats.append(am)
				for mat: Material in mats:
					if mat is BaseMaterial3D and (mat as BaseMaterial3D).no_depth_test:
						has_depth_clear = true
						break
					if mat is ShaderMaterial:
						var sh: Shader = (mat as ShaderMaterial).shader
						if sh != null and sh.code.contains("depth_test_disabled"):
							has_depth_clear = true
							break
				if has_depth_clear:
					break
			if has_depth_clear:
				break

	assert_true(has_depth_clear, "3D viewmodels must use depth-clear anti-wall-clipping (SubViewport, no_depth_test, or dedicated render layer)")


func _t1_f13_06_player_health_damage_signals() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required"):
		return
	if not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var hp_m: Array[StringName] = [&"get_health", &"get_hp", &"get_current_health"]
	var hp_p: Array[StringName] = [&"health", &"current_health", &"hp", &"player_health"]
	var arm_m: Array[StringName] = [&"get_armor", &"get_current_armor", &"get_shield"]
	var arm_p: Array[StringName] = [&"armor", &"current_armor", &"player_armor", &"shield"]

	var hp_before_d: Dictionary = _read_float_metric(player, hp_m, hp_p, -1.0)
	if not bool(hp_before_d["found"]):
		hp_before_d = _read_float_metric(gs, hp_m, hp_p, -1.0)
	var arm_before_d: Dictionary = _read_float_metric(player, arm_m, arm_p, 0.0)
	if not bool(arm_before_d["found"]):
		arm_before_d = _read_float_metric(gs, arm_m, arm_p, 0.0)

	if not assert_true(bool(hp_before_d["found"]), "Player/GameState must expose readable player health"):
		_restore_gamestate(gs, gs_snap)
		return
	var hp_before: float = float(hp_before_d["value"])
	var arm_before: float = float(arm_before_d["value"]) if bool(arm_before_d["found"]) else 0.0
	var total_before: float = hp_before + arm_before
	assert_gt(hp_before, 0.0, "Initial player health must be > 0")

	assert_true(bus.has_signal(&"player_health_changed"), "EventBus must define player_health_changed")
	assert_true(bus.has_signal(&"player_damaged"), "EventBus must define player_damaged")
	var hp_cap: Dictionary = capture_signal(bus, &"player_health_changed")
	var dmg_cap: Dictionary = capture_signal(bus, &"player_damaged")

	var dmg_called: bool = _invoke_damage(player, 25.0, false, false, Vector3(5.0, 1.0, 0.0), &"kinetic")
	if not dmg_called:
		dmg_called = _invoke_damage(gs, 25.0, false, false, Vector3(5.0, 1.0, 0.0), &"kinetic")
	assert_true(dmg_called, "Player must expose a damage method (take_damage / apply_damage)")

	await step_frames(2)

	var hp_after_d: Dictionary = _read_float_metric(player, hp_m, hp_p, -1.0)
	if not bool(hp_after_d["found"]):
		hp_after_d = _read_float_metric(gs, hp_m, hp_p, -1.0)
	var arm_after_d: Dictionary = _read_float_metric(player, arm_m, arm_p, 0.0)
	if not bool(arm_after_d["found"]):
		arm_after_d = _read_float_metric(gs, arm_m, arm_p, 0.0)

	var hp_after: float = float(hp_after_d["value"])
	var arm_after: float = float(arm_after_d["value"]) if bool(arm_after_d["found"]) else 0.0
	var total_after: float = hp_after + arm_after

	var hp_sig_count: int = int(hp_cap.get("count", 0))
	var dmg_sig_count: int = int(dmg_cap.get("count", 0))
	var dmg_args_var: Variant = dmg_cap.get("args", [])

	_disconnect_capture(hp_cap)
	_disconnect_capture(dmg_cap)
	_restore_gamestate(gs, gs_snap)

	assert_gt(float(hp_sig_count), 0.0, "player_health_changed must emit on player damage")
	assert_gt(float(dmg_sig_count), 0.0, "player_damaged must emit on player damage")
	assert_lt(total_after, total_before, "Player HP+armor must decrease after taking 25.0 damage")
	assert_approx(total_before - total_after, 25.0, 1.5, "Total HP+armor drop must be ~25.0")
	if dmg_args_var is Array and (dmg_args_var as Array).size() > 0:
		var first_em: Variant = (dmg_args_var as Array)[0]
		if first_em is Array and (first_em as Array).size() >= 1:
			assert_approx(float((first_em as Array)[0]), 25.0, 1.0, "player_damaged arg 0 must equal 25.0")


# =============================================================================
# F14: 4 Lab-Forged FP Weapons + Toggleable Grenade (6 Tests)
# =============================================================================

func _extract_weapon_specs_map(rig: Node, schemas_script: Script) -> Dictionary:
	var out: Dictionary = {}
	var canonical_ids: Array[StringName] = [
		&"coil_nailer_2k1",
		&"cryo_scatter_12",
		&"zucrow_carbine",
		&"lorentz_railgun",
	]

	# 1. Try per-id getter on WeaponRig
	if rig != null and is_instance_valid(rig):
		var get_one: StringName = _find_first_method(rig, [&"get_weapon_spec", &"get_spec"])
		if get_one != &"":
			for wid: StringName in canonical_ids:
				var sp: Variant = safe_call(rig, get_one, [wid], null)
				if sp != null:
					out[wid] = sp
		if out.size() < 4:
			var get_all: StringName = _find_first_method(rig, [&"get_all_weapon_specs", &"get_weapon_specs", &"get_specs"])
			if get_all != &"":
				var raw: Variant = safe_call(rig, get_all, [], null)
				_merge_specs_container(raw, out)
		if out.size() < 4:
			var prop_val: Variant = _read_first_property(rig, [&"weapon_specs", &"weapons", &"specs"], null)
			_merge_specs_container(prop_val, out)
		if out.size() < 4:
			var rig_scr: Variant = rig.get_script()
			if rig_scr is Script:
				var cmap: Dictionary = (rig_scr as Script).get_script_constant_map()
				for cname: String in ["WEAPON_SPECS", "WEAPONS", "SPECS"]:
					if cmap.has(cname):
						_merge_specs_container(cmap[cname], out)

	# 2. Fallback to Schemas.gd static factories/constants
	if out.size() < 4 and schemas_script != null:
		var smap: Dictionary = schemas_script.get_script_constant_map()
		for cname2: String in ["WEAPON_SPECS", "WEAPONS", "DEFAULT_WEAPONS"]:
			if smap.has(cname2):
				_merge_specs_container(smap[cname2], out)
		for smethod: StringName in [&"get_default_weapon_specs", &"create_default_weapons", &"get_weapon_specs"]:
			if schemas_script.has_method(smethod):
				var sraw: Variant = schemas_script.call(smethod)
				_merge_specs_container(sraw, out)

	return out


func _merge_specs_container(raw: Variant, out: Dictionary) -> void:
	if raw == null:
		return
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		for k_var: Variant in d.keys():
			var sn: StringName = StringName(str(k_var))
			out[sn] = d[k_var]
	elif raw is Array:
		for item: Variant in (raw as Array):
			var id_var: Variant = _get_spec_field(item, [&"id", &"weapon_id"], &"")
			var id_sn: StringName = StringName(str(id_var))
			if id_sn != &"":
				out[id_sn] = item


func _t1_f14_01_four_canonical_weapons_specs() -> void:
	var rig_res: Resource = load_res("res://entities/player/WeaponRig.gd")
	assert_not_null(rig_res, "res://entities/player/WeaponRig.gd must exist and load")
	var schemas_res: Resource = load_res("res://core/Schemas.gd")
	assert_not_null(schemas_res, "res://core/Schemas.gd must exist and load")

	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)
	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		return
	await step_frames(2)

	var rig: Node = _find_weapon_rig(player)
	assert_not_null(rig, "Player.tscn must contain WeaponRig")
	var schemas_scr: Script = schemas_res as Script if schemas_res is Script else null
	var specs: Dictionary = _extract_weapon_specs_map(rig, schemas_scr)

	var required_ids: Array[StringName] = [
		&"coil_nailer_2k1",
		&"cryo_scatter_12",
		&"zucrow_carbine",
		&"lorentz_railgun",
	]
	for wid: StringName in required_ids:
		assert_has(specs, wid, "Canonical weapon spec missing: %s" % String(wid))

	if specs.has(&"coil_nailer_2k1"):
		var s1: Variant = specs[&"coil_nailer_2k1"]
		var dmg1: float = float(_get_spec_field(s1, [&"damage", &"base_damage"], -1.0))
		var mag1: int = int(_get_spec_field(s1, [&"mag_size", &"magazine_size", &"max_mag"], -1))
		assert_approx(dmg1, 34.0, 1.5, "coil_nailer_2k1 damage must be 34")
		assert_eq(mag1, 18, "coil_nailer_2k1 mag_size must be 18")

	if specs.has(&"cryo_scatter_12"):
		var s2: Variant = specs[&"cryo_scatter_12"]
		var dmg2: float = float(_get_spec_field(s2, [&"damage", &"base_damage"], -1.0))
		var mag2: int = int(_get_spec_field(s2, [&"mag_size", &"magazine_size", &"max_mag"], -1))
		var valid_cryo_dmg: bool = absf(dmg2 - 14.0) <= 1.5 or absf(dmg2 - 112.0) <= 4.0
		assert_true(valid_cryo_dmg, "cryo_scatter_12 damage must be 14 (per pellet x8) or 112 (close burst), got %s" % str(dmg2))
		assert_eq(mag2, 8, "cryo_scatter_12 mag_size must be 8")

	if specs.has(&"zucrow_carbine"):
		var s3: Variant = specs[&"zucrow_carbine"]
		var dmg3: float = float(_get_spec_field(s3, [&"damage", &"base_damage"], -1.0))
		var mag3: int = int(_get_spec_field(s3, [&"mag_size", &"magazine_size", &"max_mag"], -1))
		assert_approx(dmg3, 24.0, 1.5, "zucrow_carbine damage must be 24")
		assert_eq(mag3, 36, "zucrow_carbine mag_size must be 36")

	if specs.has(&"lorentz_railgun"):
		var s4: Variant = specs[&"lorentz_railgun"]
		var dmg4: float = float(_get_spec_field(s4, [&"damage", &"base_damage"], -1.0))
		var mag4: int = int(_get_spec_field(s4, [&"mag_size", &"magazine_size", &"max_mag"], -1))
		var hitscan_val: Variant = _get_spec_field(s4, [&"is_hitscan", &"hitscan"], false)
		assert_approx(dmg4, 260.0, 5.0, "lorentz_railgun damage must be 260")
		assert_eq(mag4, 5, "lorentz_railgun mag_size must be 5")
		assert_true(bool(hitscan_val), "lorentz_railgun must specify is_hitscan == true")


func _t1_f14_02_weapon_slot_switch_1_to_4_signal() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required"):
		return
	if not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var rig: Node = _find_weapon_rig(player)
	if not assert_not_null(rig, "WeaponRig must exist on Player"):
		_restore_gamestate(gs, gs_snap)
		return
	_unlock_all_weapons(gs, rig)

	assert_true(bus.has_signal(&"weapon_switched"), "EventBus must define weapon_switched")
	var cap: Dictionary = capture_signal(bus, &"weapon_switched")

	var ordered: Array[StringName] = [
		&"coil_nailer_2k1",
		&"cryo_scatter_12",
		&"zucrow_carbine",
		&"lorentz_railgun",
	]
	for idx: int in range(ordered.size()):
		var expected_id: StringName = ordered[idx]
		var ok: bool = _equip_weapon_by_id_or_slot(player, rig, expected_id, idx + 1)
		assert_true(ok, "Weapon slot switch to %s must be supported" % String(expected_id))
		await step_frames(2)
		_release_actions([&"weapon_1", &"weapon_2", &"weapon_3", &"weapon_4"])
		var active_id: StringName = _read_active_weapon_id(player, rig)
		assert_eq(active_id, expected_id, "Slot %d must equip %s" % [idx + 1, String(expected_id)])

	var switch_count: int = int(cap.get("count", 0))
	_disconnect_capture(cap)
	_restore_gamestate(gs, gs_snap)

	assert_ge(float(switch_count), 3.0, "Switching across slots 1->2->3->4 must emit weapon_switched >= 3 times")


func _t1_f14_03_coil_nailer_fire_arc_pin_projectile() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required"):
		return
	if not assert_not_null(gs, "GameState autoload required"):
		return

	var proj_mgr_res: Resource = load_res("res://entities/projectiles/ProjectileManager.gd")
	assert_not_null(proj_mgr_res, "res://entities/projectiles/ProjectileManager.gd must exist and load cleanly")
	assert_true(proj_mgr_res is Script, "ProjectileManager.gd must be a valid GDScript")

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var rig: Node = _find_weapon_rig(player)
	if not assert_not_null(rig, "WeaponRig required on Player"):
		_restore_gamestate(gs, gs_snap)
		return
	_unlock_all_weapons(gs, rig)
	_equip_weapon_by_id_or_slot(player, rig, &"coil_nailer_2k1", 1)
	await step_frames(2)
	_release_actions([&"weapon_1"])

	var mag_before_d: Dictionary = _read_weapon_mag(player, rig)
	assert_true(bool(mag_before_d["found"]), "WeaponRig must expose ammo_in_mag")
	var mag_before: int = int(mag_before_d["value"])
	assert_ge(float(mag_before), 2.0, "coil_nailer_2k1 starting mag must be >= 2 (canonical 18)")

	assert_true(bus.has_signal(&"weapon_fired"), "EventBus must define weapon_fired")
	var cap: Dictionary = capture_signal(bus, &"weapon_fired")

	# Primary LMB shot
	_call_zero_arg_method_or_action(rig, [&"fire_primary", &"try_fire", &"fire"], &"fire_primary")
	await step_physics(5)
	_release_actions([&"fire_primary"])

	# Wait for 5.5 RPS cooldown (~0.20s = 25 ticks at 120 Hz) then trigger RMB Charged Arc-Pin
	await step_physics(28)
	_call_zero_arg_method_or_action(rig, [&"fire_secondary", &"fire_alt", &"alt_fire", &"fire_arc_pin"], &"fire_secondary")
	await step_physics(8)
	_release_actions([&"fire_secondary"])

	var mag_after_d: Dictionary = _read_weapon_mag(player, rig)
	var mag_after: int = int(mag_after_d["value"]) if bool(mag_after_d["found"]) else mag_before

	var fired_count: int = int(cap.get("count", 0))
	var fired_nailer: bool = _signal_emissions_contain_value(cap, 0, &"coil_nailer_2k1")
	_disconnect_capture(cap)
	_restore_gamestate(gs, gs_snap)

	assert_gt(float(fired_count), 0.0, "Firing coil_nailer_2k1 must emit EventBus.weapon_fired")
	assert_true(fired_nailer, "weapon_fired arg 0 must be &'coil_nailer_2k1'")
	assert_lt(float(mag_after), float(mag_before), "coil_nailer_2k1 ammo_in_mag must decrement after firing")


func _t1_f14_04_cryo_scatter_freeze_and_zucrow_shield() -> void:
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload required"):
		return
	var gs_snap: Dictionary = _snapshot_gamestate(gs)

	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	var player: Node3D = player_node as Node3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	player.rotation = Vector3.ZERO
	await step_physics(5)

	var head_pivot: Node3D = _find_head_pivot(player)
	var rig: Node = _find_weapon_rig(player)
	if not assert_not_null(head_pivot, "Player HeadPivot required") or not assert_not_null(rig, "WeaponRig required"):
		_restore_gamestate(gs, gs_snap)
		return
	_unlock_all_weapons(gs, rig)

	# --- Part A: cryo_scatter_12 applies BRITTLE_FROZEN ---
	_equip_weapon_by_id_or_slot(player, rig, &"cryo_scatter_12", 2)
	await step_frames(2)
	_release_actions([&"weapon_2"])

	var enforcer_node: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
	if not assert_not_null(enforcer_node, "StarshipEnforcer.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	var enforcer: Node3D = enforcer_node as Node3D
	enforcer.global_position = Vector3(0.0, 0.5, -5.0)
	await step_physics(4)
	_aim_player_at_point(player, head_pivot, enforcer.global_position + Vector3(0.0, 0.4, 0.0))

	var cryo_frozen: bool = false
	var fire_candidates: Array[StringName] = [&"fire_primary", &"try_fire", &"fire"]
	for shot_idx: int in range(2):
		if is_instance_valid(enforcer):
			_aim_player_at_point(player, head_pivot, enforcer.global_position + Vector3(0.0, 0.4, 0.0))
		_call_zero_arg_method_or_action(rig, fire_candidates, &"fire_primary")
		await step_physics(6)
		_release_actions([&"fire_primary"])
		if is_instance_valid(enforcer) and _is_brittle_frozen(enforcer):
			cryo_frozen = true
			break
		# Wait pump cooldown (1.6 RPS -> 0.625s -> ~82 ticks at 120 Hz)
		if shot_idx == 0:
			await step_physics(82)

	if not cryo_frozen and is_instance_valid(enforcer):
		cryo_frozen = _is_brittle_frozen(enforcer)

	# If close pellets killed 90-HP Star-Stalker before 2nd shot could observe BRITTLE_FROZEN,
	# verify 2 close shots against a 240-HP HeavyQuadMech so BRITTLE_FROZEN is genuinely asserted!
	if not cryo_frozen and _is_entity_dead(enforcer):
		var mech_node: Node = instantiate_scene("res://entities/enemies/HeavyQuadMech.tscn", sandbox)
		if mech_node != null and mech_node is Node3D:
			var mech: Node3D = mech_node as Node3D
			mech.global_position = Vector3(0.0, 0.8, -5.0)
			await step_physics(85)
			for mshot: int in range(2):
				_aim_player_at_point(player, head_pivot, mech.global_position + Vector3(0.0, 0.8, 0.0))
				_call_zero_arg_method_or_action(rig, fire_candidates, &"fire_primary")
				await step_physics(6)
				_release_actions([&"fire_primary"])
				if is_instance_valid(mech) and _is_brittle_frozen(mech):
					cryo_frozen = true
					break
				if mshot == 0:
					await step_physics(85)
			if is_instance_valid(mech):
				mech.queue_free()

	if is_instance_valid(enforcer):
		enforcer.queue_free()
	await step_frames(1)

	assert_true(cryo_frozen, "2 close shots of cryo_scatter_12 must apply BRITTLE_FROZEN")

	# --- Part B: zucrow_carbine deals 1.5x shield damage (~36.0) on PanopticonDrone (75/40) ---
	_equip_weapon_by_id_or_slot(player, rig, &"zucrow_carbine", 3)
	await step_frames(2)
	_release_actions([&"weapon_3"])

	var drone_node: Node = instantiate_scene("res://entities/enemies/PanopticonDrone.tscn", sandbox)
	if not assert_not_null(drone_node, "PanopticonDrone.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	var drone: Node3D = drone_node as Node3D
	drone.global_position = Vector3(0.0, 1.68, -4.5)
	await step_physics(3)

	var shield_before_d: Dictionary = _read_entity_shield(drone)
	if not assert_true(bool(shield_before_d["found"]), "PanopticonDrone must expose readable shield"):
		_restore_gamestate(gs, gs_snap)
		return
	var shield_before: float = float(shield_before_d["value"])
	assert_approx(shield_before, 40.0, 2.0, "PanopticonDrone initial shield must be ~40.0")

	_aim_player_at_point(player, head_pivot, drone.global_position)
	_call_zero_arg_method_or_action(rig, fire_candidates, &"fire_primary")
	# Hold fire strictly 2 physics ticks (< 11.4-tick 10.5 RPS inter-shot interval) so exactly 1 bolt fires,
	# then release immediately and step 10 physics ticks for projectile flight (4.5m / 240 m/s ~= 2.25 ticks).
	await step_physics(2)
	_release_actions([&"fire_primary"])
	await step_physics(10)

	var shield_after_d: Dictionary = _read_entity_shield(drone)
	var shield_after: float = float(shield_after_d["value"]) if bool(shield_after_d["found"]) else shield_before
	var shield_dmg: float = shield_before - shield_after

	_restore_gamestate(gs, gs_snap)

	assert_gt(shield_dmg, 24.0, "zucrow_carbine shield damage must exceed base 24.0 (1.5x shield bonus)")
	assert_approx(shield_dmg, 36.0, 2.0, "zucrow_carbine 1 hit must deal ~36.0 shield damage (24 x 1.5, +/-2.0)")


func _t1_f14_05_lorentz_railgun_pierce_hitscan_reload() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)
	# Elevated static bench so 3 aligned StarshipEnforcer rovers stand cleanly across the horizontal Y=1.68 aim ray
	_add_sandbox_static_box(sandbox, "RailTargetBench", Vector3(0.0, 0.625, -12.0), Vector3(6.0, 1.25, 18.0))

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	var player: Node3D = player_node as Node3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	player.rotation = Vector3.ZERO
	await step_physics(5)

	var head_pivot: Node3D = _find_head_pivot(player)
	var rig: Node = _find_weapon_rig(player)
	if not assert_not_null(head_pivot, "Player HeadPivot required") or not assert_not_null(rig, "WeaponRig required"):
		_restore_gamestate(gs, gs_snap)
		return
	_unlock_all_weapons(gs, rig)
	_equip_weapon_by_id_or_slot(player, rig, &"lorentz_railgun", 4)
	await step_frames(2)
	_release_actions([&"weapon_4"])

	var mag_start_d: Dictionary = _read_weapon_mag(player, rig)
	if assert_true(bool(mag_start_d["found"]), "WeaponRig must expose mag ammo for lorentz_railgun"):
		assert_eq(int(mag_start_d["value"]), 5, "lorentz_railgun must start with mag == 5")

	# Align 3 StarshipEnforcer targets along -Z aim ray
	var targets: Array[Node3D] = []
	var target_z: Array[float] = [-7.0, -11.0, -15.0]
	for tz: float in target_z:
		var en: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
		if not assert_not_null(en, "StarshipEnforcer.tscn must instantiate"):
			_restore_gamestate(gs, gs_snap)
			return
		var en3d: Node3D = en as Node3D
		en3d.global_position = Vector3(0.0, 1.35, tz)
		targets.append(en3d)

	await step_physics(5)

	# Aim directly along the line of aligned targets using first target's actual center
	var aim_y: float = head_pivot.global_position.y
	var t0_aabb: Dictionary = _compute_world_mesh_aabb(targets[0])
	if bool(t0_aabb["valid"]):
		var box0: AABB = t0_aabb["aabb"] as AABB
		aim_y = box0.get_center().y
	_aim_player_at_point(player, head_pivot, Vector3(0.0, aim_y, -11.0))

	var initial_hps: Array[float] = []
	for t: Node3D in targets:
		var hd: Dictionary = _read_entity_hp(t)
		initial_hps.append(float(hd["value"]) if bool(hd["found"]) else 90.0)

	var elim_cap: Dictionary = capture_signal(bus, &"enemy_eliminated")

	# Fire Lorentz Railgun (handle optional 0.35s charge time cleanly)
	var fire_m: StringName = _find_first_method(rig, [&"fire_primary", &"try_fire", &"fire"])
	if fire_m != &"":
		safe_call(rig, fire_m, [], null)
		await step_physics(5)
	var mag_check_d: Dictionary = _read_weapon_mag(player, rig)
	if not bool(mag_check_d["found"]) or int(mag_check_d["value"]) == 5:
		# Hold fire_primary across 0.35s railgun charge (~48 physics ticks at 120 Hz)
		_press_action(&"fire_primary")
		for _c: int in range(55):
			await step_physics(1)
			var mc: Dictionary = _read_weapon_mag(player, rig)
			if bool(mc["found"]) and int(mc["value"]) < 5:
				break
		_release_actions([&"fire_primary"])
		await step_physics(5)

	var mag_after_shot_d: Dictionary = _read_weapon_mag(player, rig)
	var mag_after_shot: int = int(mag_after_shot_d["value"]) if bool(mag_after_shot_d["found"]) else -1

	var damaged_count: int = 0
	for i: int in range(targets.size()):
		var t: Node3D = targets[i]
		if _is_entity_dead(t):
			damaged_count += 1
		else:
			var cur_hp_d: Dictionary = _read_entity_hp(t)
			if bool(cur_hp_d["found"]) and float(cur_hp_d["value"]) < initial_hps[i] - 1.0:
				damaged_count += 1

	var elim_count: int = int(elim_cap.get("count", 0))
	_disconnect_capture(elim_cap)

	var effective_hits: int = maxi(damaged_count, elim_count)
	assert_ge(float(effective_hits), 2.0, "lorentz_railgun piercing hitscan must hit >= 2 aligned targets (got %d)" % effective_hits)
	assert_eq(mag_after_shot, 4, "lorentz_railgun mag must decrement 5 -> 4 after 1 shot")

	# Invoke reload and wait up to 3.0s (canonical reload 2.4s) until mag restores to 5
	_call_zero_arg_method_or_action(rig, [&"reload", &"start_reload", &"try_reload"], &"reload")
	await step_physics(4)
	_release_actions([&"reload"])

	var mag_reloaded: int = mag_after_shot
	for _r: int in range(340):
		var mr: Dictionary = _read_weapon_mag(player, rig)
		if bool(mr["found"]) and int(mr["value"]) >= 5:
			mag_reloaded = int(mr["value"])
			break
		await step_physics(1)

	_restore_gamestate(gs, gs_snap)
	assert_eq(mag_reloaded, 5, "lorentz_railgun reload must restore mag to 5")


func _read_grenade_mode(host: Node, player: Node, gs: Node, g_methods: Array[StringName], g_props: Array[StringName]) -> StringName:
	var mode: StringName = _read_stringname_metric(host, g_methods, g_props)
	if mode == &"" and player != host:
		mode = _read_stringname_metric(player, g_methods, g_props)
	if mode == &"" and gs != null and is_instance_valid(gs):
		mode = _read_stringname_metric(gs, g_methods, g_props)
		if mode == &"" and _has_property(gs, &"active_grenade_id"):
			var raw_g: Variant = gs.get(&"active_grenade_id")
			if typeof(raw_g) == TYPE_STRING_NAME or typeof(raw_g) == TYPE_STRING:
				mode = StringName(str(raw_g))
	return mode


func _sample_exposed_emp_wave(sandbox: Node3D, player: Node, rig: Node, gs: Node) -> Dictionary:
	var wave_methods: Array[StringName] = [&"get_emp_wave_state", &"get_emp_wave", &"get_last_emp_wave", &"get_global_emp_wave"]
	var wave_props: Array[StringName] = [&"last_emp_wave", &"emp_wave", &"global_emp_wave", &"current_emp_wave", &"emp_wave_state"]
	var candidates: Array[Node] = []
	if rig != null and is_instance_valid(rig):
		candidates.append(rig)
	if player != null and is_instance_valid(player) and player != rig:
		candidates.append(player)
	if gs != null and is_instance_valid(gs):
		candidates.append(gs)
	if sandbox != null and is_instance_valid(sandbox):
		var pm_nodes: Array[Node] = find_nodes_by_class_or_name(sandbox, "ProjectileManager")
		for pm: Node in pm_nodes:
			if pm != null and is_instance_valid(pm) and not candidates.has(pm):
				candidates.append(pm)
	var tree: SceneTree = get_tree()
	if tree != null:
		for grp_pm: Node in tree.get_nodes_in_group(&"projectile_manager"):
			if grp_pm != null and is_instance_valid(grp_pm) and not candidates.has(grp_pm):
				candidates.append(grp_pm)
	var root_pm: Node = get_autoload(&"ProjectileManager")
	if root_pm != null and is_instance_valid(root_pm) and not candidates.has(root_pm):
		candidates.append(root_pm)

	var found: bool = false
	var peak_w: float = -1.0
	for node: Node in candidates:
		var m: StringName = _find_first_method(node, wave_methods)
		if m != &"" and _method_accepts_zero_args(node, m):
			var res: Variant = safe_call(node, m, [], null)
			if res is Vector4:
				found = true
				peak_w = maxf(peak_w, (res as Vector4).w)
		for p: StringName in wave_props:
			if _has_property(node, p):
				var val: Variant = node.get(p)
				if val is Vector4:
					found = true
					peak_w = maxf(peak_w, (val as Vector4).w)
	return {"found": found, "w": peak_w}


func _t1_f14_06_wthr_grenade_toggle_emp_shader_wave() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var has_rs_emp_param: bool = _has_global_shader_param(&"global_emp_wave")
	var emp_global_registered: bool = has_rs_emp_param or ProjectSettings.has_setting("shader_globals/global_emp_wave")
	var raw_rs_emp_before: Variant = null
	if has_rs_emp_param:
		raw_rs_emp_before = RenderingServer.global_shader_parameter_get(&"global_emp_wave")
	var rs_emp_readable: bool = raw_rs_emp_before is Vector4
	var orig_emp_wave: Vector4 = Vector4(0.0, 0.0, 0.0, -1.0)
	if rs_emp_readable:
		orig_emp_wave = raw_rs_emp_before as Vector4

	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var pm_res: Resource = load_res("res://entities/projectiles/ProjectileManager.gd")
	if pm_res is Script and (pm_res as Script).can_instantiate():
		var pm_obj: Variant = (pm_res as Script).call(&"new")
		if pm_obj is Node:
			var pm_node: Node = pm_obj as Node
			pm_node.name = "ProjectileManager"
			sandbox.add_child(pm_node)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_set_global_shader_param(&"global_emp_wave", orig_emp_wave)
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var rig: Node = _find_weapon_rig(player)
	var host: Node = rig if rig != null else player
	var g_methods: Array[StringName] = [&"get_grenade_type", &"get_active_grenade", &"get_active_grenade_id", &"get_grenade_mode"]
	var g_props: Array[StringName] = [&"grenade_type", &"active_grenade", &"active_grenade_id", &"grenade_mode"]
	var toggle_methods: Array[StringName] = [&"toggle_grenade", &"toggle_grenade_type", &"toggle_grenade_mode"]
	var throw_methods: Array[StringName] = [&"throw_grenade", &"launch_grenade", &"use_grenade"]

	var mode_a: StringName = _read_grenade_mode(host, player, gs, g_methods, g_props)

	# Toggle [X] grenade mode between Thermite and EMP
	var t_m: StringName = _find_first_method(host, toggle_methods)
	if t_m != &"":
		safe_call(host, t_m, [], null)
	else:
		var pt_m: StringName = _find_first_method(player, toggle_methods)
		if pt_m != &"":
			safe_call(player, pt_m, [], null)
		else:
			_press_action(&"toggle_grenade")
	await step_frames(2)
	_release_actions([&"toggle_grenade"])

	var mode_b: StringName = _read_grenade_mode(host, player, gs, g_methods, g_props)

	assert_ne(mode_a, &"", "Player/WeaponRig/GameState must expose readable grenade mode (grenade_thermite / grenade_emp)")
	assert_ne(mode_b, mode_a, "Toggling grenade mode [X] must switch between Thermite and EMP")

	# Ensure EMP mode is active before throwing
	var mode_b_low: String = String(mode_b).to_lower()
	if not mode_b_low.contains("emp"):
		if t_m != &"":
			safe_call(host, t_m, [], null)
		else:
			var pt_m2: StringName = _find_first_method(player, toggle_methods)
			if pt_m2 != &"":
				safe_call(player, pt_m2, [], null)
			else:
				_press_action(&"toggle_grenade")
		await step_frames(2)
		_release_actions([&"toggle_grenade"])
		mode_b = _read_grenade_mode(host, player, gs, g_methods, g_props)

	assert_true(String(mode_b).to_lower().contains("emp"), "Grenade mode must toggle to &'grenade_emp'")

	assert_true(bus.has_signal(&"emp_detonated"), "EventBus must define emp_detonated")
	var emp_cap: Dictionary = capture_signal(bus, &"emp_detonated")

	# Throw EMP grenade [G]
	var th_m: StringName = _find_first_method(host, throw_methods)
	if th_m != &"":
		safe_call(host, th_m, [], null)
	else:
		var pth_m: StringName = _find_first_method(player, throw_methods)
		if pth_m != &"":
			safe_call(player, pth_m, [], null)
		else:
			_press_action(&"throw_grenade")
	await step_physics(3)
	_release_actions([&"throw_grenade"])

	# Poll up to 2.5s (300 ticks at 120 Hz) for EMP detonation + global_emp_wave activation.
	# Stop early once emp_detonated fires and wave state is verified (avoiding 300-tick burn under headless).
	var peak_wave_w: float = -1.0
	var exposed_wave_found: bool = false
	var exposed_peak_wave_w: float = -1.0
	var emp_detonated_tick: int = -1
	for tick_idx: int in range(300):
		var raw_wave: Variant = null
		if has_rs_emp_param:
			raw_wave = RenderingServer.global_shader_parameter_get(&"global_emp_wave")
		if raw_wave is Vector4:
			rs_emp_readable = true
			var w: float = (raw_wave as Vector4).w
			if w > peak_wave_w:
				peak_wave_w = w

		var exp_wave: Dictionary = _sample_exposed_emp_wave(sandbox, player, rig, gs)
		if bool(exp_wave["found"]):
			exposed_wave_found = true
			var ew: float = float(exp_wave["w"])
			if ew > exposed_peak_wave_w:
				exposed_peak_wave_w = ew

		if int(emp_cap.get("count", 0)) >= 1:
			if emp_detonated_tick < 0:
				emp_detonated_tick = tick_idx
			if rs_emp_readable:
				if peak_wave_w > 0.0:
					break
				if tick_idx - emp_detonated_tick >= 15:
					break
			else:
				if exposed_wave_found and exposed_peak_wave_w > 0.0:
					break
				if tick_idx - emp_detonated_tick >= 6:
					break
		await step_physics(1)

	var emp_count: int = int(emp_cap.get("count", 0))
	var emp_args_var: Variant = emp_cap.get("args", [])
	var emp_has_valid_pos: bool = false
	var emp_peak_radius: float = -1.0
	var emp_has_valid_emission: bool = false
	if emp_args_var is Array:
		for em_var: Variant in (emp_args_var as Array):
			if em_var is Array:
				var em_arr: Array = em_var as Array
				if em_arr.size() >= 2:
					var pos_ok: bool = em_arr[0] is Vector3 and _is_vec3_finite(em_arr[0] as Vector3)
					var rad_val: float = -1.0
					var r_var: Variant = em_arr[1]
					if typeof(r_var) == TYPE_FLOAT or typeof(r_var) == TYPE_INT:
						rad_val = float(r_var)
					if pos_ok:
						emp_has_valid_pos = true
					if rad_val > emp_peak_radius:
						emp_peak_radius = rad_val
					if pos_ok and rad_val > 0.0:
						emp_has_valid_emission = true

	_disconnect_capture(emp_cap)
	_set_global_shader_param(&"global_emp_wave", orig_emp_wave)
	_restore_gamestate(gs, gs_snap)

	assert_true(emp_global_registered, "Shader global &'global_emp_wave' must be registered in RenderingServer or ProjectSettings")
	assert_gt(float(emp_count), 0.0, "Throwing/detonating EMP grenade must emit EventBus.emp_detonated")
	assert_true(emp_has_valid_pos, "EventBus.emp_detonated arg 0 must be a finite world_pos Vector3")
	assert_gt(emp_peak_radius, 0.0, "EventBus.emp_detonated arg 1 (radius) must be > 0.0")
	assert_true(emp_has_valid_emission, "EventBus.emp_detonated must emit a valid (world_pos: Vector3, radius > 0.0) pair")
	assert_true(
		rs_emp_readable or exposed_wave_found,
		"EMP detonation must expose readable global_emp_wave via RenderingServer or emp_wave/last_emp_wave state under headless"
	)
	if rs_emp_readable:
		assert_gt(peak_wave_w, 0.0, "EMP detonation must activate global_emp_wave shader uniform (w > 0.0)")
	elif exposed_wave_found:
		assert_gt(exposed_peak_wave_w, 0.0, "Exposed emp_wave / last_emp_wave property must activate (w > 0.0) on EMP detonation under headless")


# =============================================================================
# F15: BoilerBreaker FPGA Cyberdeck & 4 Quickhacks (5 Tests)
# =============================================================================

func _t1_f15_01_boilerbreaker_visor_toggle_signal() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var deck: Node = _find_cyberdeck(player)
	if not assert_not_null(deck, "Player.tscn must contain BoilerBreaker / CyberDeckAbility"):
		_restore_gamestate(gs, gs_snap)
		return

	assert_true(bus.has_signal(&"hack_mode_toggled"), "EventBus must define hack_mode_toggled")
	var cap: Dictionary = capture_signal(bus, &"hack_mode_toggled")

	var toggle_m: StringName = _find_first_method(deck, [&"toggle_hack_mode", &"toggle_visor", &"toggle_hack_visor"])
	var set_m: StringName = _find_first_method(deck, [&"set_hack_mode", &"set_visor_active"])

	# Toggle ON
	if toggle_m != &"":
		safe_call(deck, toggle_m, [], null)
	elif set_m != &"":
		safe_call(deck, set_m, [true], null)
	else:
		_press_action(&"hack_visor")
	await step_frames(3)
	_release_actions([&"hack_visor"])

	# Toggle OFF
	if toggle_m != &"":
		safe_call(deck, toggle_m, [], null)
	elif set_m != &"":
		safe_call(deck, set_m, [false], null)
	else:
		_press_action(&"hack_visor")
	await step_frames(3)
	_release_actions([&"hack_visor"])

	var count: int = int(cap.get("count", 0))
	var args_var: Variant = cap.get("args", [])
	_disconnect_capture(cap)
	_restore_gamestate(gs, gs_snap)

	assert_ge(float(count), 2.0, "Toggling BoilerBreaker [TAB] visor ON then OFF must emit hack_mode_toggled >= 2 times")
	if args_var is Array and (args_var as Array).size() >= 2:
		var em0: Variant = (args_var as Array)[0]
		var em1: Variant = (args_var as Array)[1]
		if em0 is Array and (em0 as Array).size() >= 1:
			assert_eq(bool((em0 as Array)[0]), true, "First hack_mode_toggled emission must be true (visor ON)")
		if em1 is Array and (em1 as Array).size() >= 1:
			assert_eq(bool((em1 as Array)[0]), false, "Second hack_mode_toggled emission must be false (visor OFF)")


func _t1_f15_02_cyber_ram_pool_and_regen() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var deck: Node = _find_cyberdeck(player)
	if not assert_not_null(deck, "CyberDeckAbility must exist on Player"):
		_restore_gamestate(gs, gs_snap)
		return

	var max_d: Dictionary = _read_max_cyber_ram(deck, gs)
	assert_true(bool(max_d["found"]), "Cyber-RAM max pool must be readable on CyberDeckAbility or GameState")
	if bool(max_d["found"]):
		assert_in_range(float(max_d["value"]), 8.0, 16.0, "max_cyber_ram must be within [8.0, 16.0]")

	assert_true(_set_cyber_ram(deck, gs, 4.0, 8.0), "Must be able to set cyber_ram=4.0 and max_cyber_ram=8.0")
	assert_true(bus.has_signal(&"cyber_ram_changed"), "EventBus must define cyber_ram_changed")
	var cap: Dictionary = capture_signal(bus, &"cyber_ram_changed")

	# Advance 2.0s of simulation time (240 physics ticks at 120 Hz -> expected +1.70 RAM at +0.85/s -> ~5.70)
	await step_physics(240)

	var ram_after_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_after: float = float(ram_after_d["value"]) if bool(ram_after_d["found"]) else -1.0
	var sig_count: int = int(cap.get("count", 0))

	# Verify upgrade to 16.0 clamps cleanly at 16.0
	_set_cyber_ram(deck, gs, 15.8, 16.0)
	await step_physics(60)
	var clamped_d: Dictionary = _read_cyber_ram(deck, gs)
	var clamped_ram: float = float(clamped_d["value"]) if bool(clamped_d["found"]) else -1.0
	var upgraded_max_d: Dictionary = _read_max_cyber_ram(deck, gs)
	var upgraded_max: float = float(upgraded_max_d["value"]) if bool(upgraded_max_d["found"]) else -1.0

	_disconnect_capture(cap)
	_restore_gamestate(gs, gs_snap)

	assert_gt(float(sig_count), 0.0, "Cyber-RAM regeneration must emit EventBus.cyber_ram_changed")
	assert_in_range(ram_after, 5.2, 6.2, "2.0s Cyber-RAM regen from 4.0 at +0.85/s must land in [5.2, 6.2] (canonical 5.7)")
	assert_approx(upgraded_max, 16.0, 0.1, "Upgraded max_cyber_ram must reach 16.0")
	assert_in_range(clamped_ram, 15.8, 16.01, "Cyber-RAM must clamp cleanly at 16.0 without overflow")


func _t1_f15_03_hack_short_circuit_emp_and_rain_arc() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var orig_wetness: Variant = _get_global_shader_param(&"global_rain_wetness", 0.65)
	_set_global_shader_param(&"global_rain_wetness", 0.8)
	if _has_property(gs, &"rain_wetness"):
		gs.set(&"rain_wetness", 0.8)

	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate"):
		_set_global_shader_param(&"global_rain_wetness", orig_wetness)
		_restore_gamestate(gs, gs_snap)
		return
	var player: Node3D = player_node as Node3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	player.rotation = Vector3.ZERO
	await step_physics(4)

	var deck: Node = _find_cyberdeck(player)
	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(deck, "CyberDeckAbility must exist on Player"):
		_set_global_shader_param(&"global_rain_wetness", orig_wetness)
		_restore_gamestate(gs, gs_snap)
		return

	_unlock_all_quickhacks(gs, deck)
	_set_cyber_ram(deck, gs, 8.0, 8.0)

	# Spawn two StarshipEnforcers within 3m of each other at 10m from player (< 35m range)
	var t1_node: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
	var t2_node: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
	if not assert_not_null(t1_node, "Target 1 StarshipEnforcer must instantiate") or not assert_not_null(t2_node, "Target 2 StarshipEnforcer must instantiate"):
		_set_global_shader_param(&"global_rain_wetness", orig_wetness)
		_restore_gamestate(gs, gs_snap)
		return
	var t1: Node3D = t1_node as Node3D
	var t2: Node3D = t2_node as Node3D
	t1.global_position = Vector3(0.0, 0.5, -10.0)
	t2.global_position = Vector3(3.0, 0.5, -10.0)
	await step_physics(4)

	var hp1_before_d: Dictionary = _read_entity_hp(t1)
	var hp2_before_d: Dictionary = _read_entity_hp(t2)
	var hp1_before: float = float(hp1_before_d["value"]) if bool(hp1_before_d["found"]) else 90.0
	var hp2_before: float = float(hp2_before_d["value"]) if bool(hp2_before_d["found"]) else 90.0
	_aim_player_at_point(player, head_pivot, t1.global_position + Vector3(0.0, 0.4, 0.0))

	assert_true(bus.has_signal(&"hack_executed"), "EventBus must define hack_executed")
	var cap: Dictionary = capture_signal(bus, &"hack_executed")

	var ram_before_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_before: float = float(ram_before_d["value"]) if bool(ram_before_d["found"]) else 8.0

	var executed: bool = _execute_quickhack_on_target(player, deck, &"hack_short_circuit", t1)
	assert_true(executed, "CyberDeckAbility must execute &'hack_short_circuit' on target")
	await step_physics(6)
	_release_actions([&"hack_execute"])

	var ram_after_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_after: float = float(ram_after_d["value"]) if bool(ram_after_d["found"]) else ram_before
	var ram_spent: float = ram_before - ram_after

	var t1_hit_or_killed: bool = _is_entity_dead(t1) or _is_entity_stunned_or_emp(t1)
	if not t1_hit_or_killed and is_instance_valid(t1):
		var hp1_after_d: Dictionary = _read_entity_hp(t1)
		if bool(hp1_after_d["found"]) and (hp1_before - float(hp1_after_d["value"])) >= 90.0:
			t1_hit_or_killed = true

	var t2_arced: bool = _is_entity_dead(t2) or _is_entity_stunned_or_emp(t2)
	if not t2_arced and is_instance_valid(t2):
		var hp2_after_d: Dictionary = _read_entity_hp(t2)
		if bool(hp2_after_d["found"]) and float(hp2_after_d["value"]) < hp2_before - 1.0:
			t2_arced = true

	var sig_count: int = int(cap.get("count", 0))
	var sig_has_sc: bool = _signal_emissions_contain_value(cap, 1, &"hack_short_circuit")

	_disconnect_capture(cap)
	_set_global_shader_param(&"global_rain_wetness", orig_wetness)
	_restore_gamestate(gs, gs_snap)

	assert_gt(float(sig_count), 0.0, "hack_short_circuit must emit EventBus.hack_executed")
	assert_true(sig_has_sc, "hack_executed arg 1 must be &'hack_short_circuit'")
	assert_approx(ram_spent, 2.0, 0.4, "hack_short_circuit must deduct ~2.0 Cyber-RAM")
	assert_true(t1_hit_or_killed, "Target 1 must suffer >= 90 EMP damage / stun / elimination from Short-Circuit")
	assert_true(t2_arced, "Nearby Target 2 (< 4m, rain wetness 0.8 > 0.4) must receive rain-puddle EMP arc shock")


func _t1_f15_04_hack_optic_blind_and_iff_frenzy() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	var player: Node3D = player_node as Node3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	await step_physics(4)

	var deck: Node = _find_cyberdeck(player)
	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(deck, "CyberDeckAbility must exist on Player"):
		_restore_gamestate(gs, gs_snap)
		return

	_unlock_all_quickhacks(gs, deck)
	_set_cyber_ram(deck, gs, 10.0, 12.0)

	var drone_node: Node = instantiate_scene("res://entities/enemies/PanopticonDrone.tscn", sandbox)
	var enforcer_node: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
	if not assert_not_null(drone_node, "PanopticonDrone must instantiate") or not assert_not_null(enforcer_node, "StarshipEnforcer must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	var drone: Node3D = drone_node as Node3D
	var enforcer: Node3D = enforcer_node as Node3D
	drone.global_position = Vector3(0.0, 2.0, -10.0)
	enforcer.global_position = Vector3(4.0, 0.5, -10.0)
	await step_physics(4)

	var cap: Dictionary = capture_signal(bus, &"hack_executed")

	# 1. Execute hack_optic_blind (2 RAM, 10s) on PanopticonDrone
	_aim_player_at_point(player, head_pivot, drone.global_position)
	var ram_0_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_0: float = float(ram_0_d["value"]) if bool(ram_0_d["found"]) else 10.0
	var exec_blind: bool = _execute_quickhack_on_target(player, deck, &"hack_optic_blind", drone)
	assert_true(exec_blind, "CyberDeckAbility must execute &'hack_optic_blind'")
	await step_physics(4)
	_release_actions([&"hack_execute"])

	var ram_1_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_1: float = float(ram_1_d["value"]) if bool(ram_1_d["found"]) else ram_0
	var blind_cost: float = ram_0 - ram_1

	var blind_bool: Dictionary = _read_bool_metric(drone, [&"is_blinded", &"is_optic_blinded"], [&"is_blinded", &"blinded", &"optic_blinded", &"sensors_blinded"])
	var blind_timer: Dictionary = _read_float_metric(drone, [&"get_blind_timer", &"get_optic_blind_timer"], [&"blind_timer", &"optic_blind_timer"], 0.0)
	var drone_blinded: bool = (bool(blind_bool["found"]) and bool(blind_bool["value"])) or (bool(blind_timer["found"]) and float(blind_timer["value"]) > 0.0)

	# 2. Execute hack_iff_frenzy (4 RAM, 18s) on StarshipEnforcer
	_aim_player_at_point(player, head_pivot, enforcer.global_position + Vector3(0.0, 0.4, 0.0))
	var exec_frenzy: bool = _execute_quickhack_on_target(player, deck, &"hack_iff_frenzy", enforcer)
	assert_true(exec_frenzy, "CyberDeckAbility must execute &'hack_iff_frenzy'")
	await step_physics(4)
	_release_actions([&"hack_execute"])

	var ram_2_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_2: float = float(ram_2_d["value"]) if bool(ram_2_d["found"]) else ram_1
	var frenzy_cost: float = ram_1 - ram_2

	var frenzy_bool: Dictionary = _read_bool_metric(enforcer, [&"is_iff_frenzied", &"is_frenzied", &"is_iff_flipped"], [&"is_iff_frenzied", &"iff_frenzied", &"is_frenzied", &"frenzied", &"iff_flipped", &"friendly_fire_active"])
	var frenzy_timer: Dictionary = _read_float_metric(enforcer, [&"get_iff_frenzy_timer", &"get_frenzy_timer"], [&"iff_frenzy_timer", &"frenzy_timer", &"iff_timer"], 0.0)
	var enforcer_frenzied: bool = (bool(frenzy_bool["found"]) and bool(frenzy_bool["value"])) or (bool(frenzy_timer["found"]) and float(frenzy_timer["value"]) > 0.0)

	var sig_count: int = int(cap.get("count", 0))
	var has_blind_sig: bool = _signal_emissions_contain_value(cap, 1, &"hack_optic_blind")
	var has_frenzy_sig: bool = _signal_emissions_contain_value(cap, 1, &"hack_iff_frenzy")

	_disconnect_capture(cap)
	_restore_gamestate(gs, gs_snap)

	assert_ge(float(sig_count), 2.0, "Executing Optic Blind + IFF Frenzy must emit hack_executed >= 2 times")
	assert_true(has_blind_sig, "hack_executed must emit with &'hack_optic_blind'")
	assert_true(has_frenzy_sig, "hack_executed must emit with &'hack_iff_frenzy'")
	assert_approx(blind_cost, 2.0, 0.4, "hack_optic_blind must deduct ~2.0 Cyber-RAM")
	assert_approx(frenzy_cost, 4.0, 0.4, "hack_iff_frenzy must deduct ~4.0 Cyber-RAM")
	assert_true(drone_blinded, "PanopticonDrone must enter blinded state (10s) after hack_optic_blind")
	assert_true(enforcer_frenzied, "StarshipEnforcer must enter IFF-flipped / frenzied state (18s) after hack_iff_frenzy")


func _t1_f15_05_hack_can_hijack_vehicle_unlock() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	var veh_node: Node = instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sandbox)
	if not assert_not_null(player_node, "Player.tscn must instantiate") or not assert_not_null(veh_node, "InterceptorEV.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return

	var player: Node3D = player_node as Node3D
	var veh: Node3D = veh_node as Node3D
	player.global_position = Vector3(0.0, 0.1, 0.0)
	veh.global_position = Vector3(0.0, 0.8, -12.0)
	await step_physics(6)

	var deck: Node = _find_cyberdeck(player)
	var head_pivot: Node3D = _find_head_pivot(player)
	if not assert_not_null(deck, "CyberDeckAbility must exist on Player"):
		_restore_gamestate(gs, gs_snap)
		return

	_unlock_all_quickhacks(gs, deck)
	_set_cyber_ram(deck, gs, 8.0, 8.0)
	_aim_player_at_point(player, head_pivot, veh.global_position + Vector3(0.0, 0.5, 0.0))

	var can_enter_tested: bool = false
	var can_enter_before: bool = true
	if _has_property(veh, &"is_locked") and veh.has_method(&"can_enter"):
		veh.set(&"is_locked", true)
		var ce_info: Dictionary = _get_method_info(veh, &"can_enter")
		var ce_args_var: Variant = ce_info.get("args", [])
		var ce_args: Array = [player] if (ce_args_var is Array and (ce_args_var as Array).size() >= 1) else []
		can_enter_before = bool(safe_call(veh, &"can_enter", ce_args, true))
		can_enter_tested = true

	var speed_before: float = 0.0
	if veh is RigidBody3D:
		(veh as RigidBody3D).linear_velocity = -veh.global_basis.z * 16.0
		speed_before = (veh as RigidBody3D).linear_velocity.length()

	var cap: Dictionary = capture_signal(bus, &"hack_executed")
	var ram_before_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_before: float = float(ram_before_d["value"]) if bool(ram_before_d["found"]) else 8.0

	var executed: bool = _execute_quickhack_on_target(player, deck, &"hack_can_hijack", veh)
	assert_true(executed, "CyberDeckAbility must execute &'hack_can_hijack' on InterceptorEV")

	var brake_applied: bool = false
	if veh is VehicleBody3D and (veh as VehicleBody3D).brake > 0.0:
		brake_applied = true
	for _tick: int in range(6):
		if veh is VehicleBody3D and (veh as VehicleBody3D).brake > 0.0:
			brake_applied = true
		await step_physics(1)
	if veh is VehicleBody3D and (veh as VehicleBody3D).brake > 0.0:
		brake_applied = true
	_release_actions([&"hack_execute"])

	var speed_after: float = (veh as RigidBody3D).linear_velocity.length() if veh is RigidBody3D else 0.0
	var decelerated: bool = speed_before > 1.0 and speed_after < speed_before * 0.95

	var ram_after_d: Dictionary = _read_cyber_ram(deck, gs)
	var ram_after: float = float(ram_after_d["value"]) if bool(ram_after_d["found"]) else ram_before
	var ram_spent: float = ram_before - ram_after

	var behavioral_unlock: bool = false
	if can_enter_tested:
		var ce_info2: Dictionary = _get_method_info(veh, &"can_enter")
		var ce_args_var2: Variant = ce_info2.get("args", [])
		var ce_args2: Array = [player] if (ce_args_var2 is Array and (ce_args_var2 as Array).size() >= 1) else []
		var can_enter_after: bool = bool(safe_call(veh, &"can_enter", ce_args2, false))
		behavioral_unlock = (not can_enter_before) and can_enter_after

	var hijack_bool: Dictionary = _read_bool_metric(
		veh,
		[&"is_hijacked", &"is_can_hijacked", &"is_cockpit_unlocked", &"is_unlocked", &"is_hijackable"],
		[&"is_hijacked", &"can_hijacked", &"cockpit_unlocked", &"is_unlocked", &"hijack_unlocked"]
	)
	var hijack_timer: Dictionary = _read_float_metric(
		veh,
		[&"get_hijack_timer", &"get_can_hijack_timer", &"get_unlock_timer"],
		[&"hijack_timer", &"can_hijack_timer", &"unlock_timer", &"cockpit_unlock_timer"],
		0.0
	)
	var veh_unlocked: bool = behavioral_unlock or (bool(hijack_bool["found"]) and bool(hijack_bool["value"])) or (bool(hijack_timer["found"]) and float(hijack_timer["value"]) > 0.0)
	if not brake_applied:
		var brake_bool: Dictionary = _read_bool_metric(veh, [&"is_braking", &"is_handbrake_active"], [&"handbrake_active", &"emergency_brake", &"can_brake_active"])
		if bool(brake_bool["found"]) and bool(brake_bool["value"]):
			brake_applied = true

	var sig_count: int = int(cap.get("count", 0))
	var has_hijack_sig: bool = _signal_emissions_contain_value(cap, 1, &"hack_can_hijack")

	_disconnect_capture(cap)
	_restore_gamestate(gs, gs_snap)

	assert_gt(float(sig_count), 0.0, "hack_can_hijack must emit EventBus.hack_executed")
	assert_true(has_hijack_sig, "hack_executed arg 1 must be &'hack_can_hijack'")
	assert_approx(ram_spent, 3.0, 0.4, "hack_can_hijack must deduct ~3.0 Cyber-RAM")
	assert_true(veh_unlocked, "InterceptorEV must enter unlocked/hijackable state (~8s) after hack_can_hijack")
	assert_true(brake_applied or decelerated or (bool(hijack_timer["found"]) and float(hijack_timer["value"]) >= 5.0), "hack_can_hijack must slam brakes or set ~8s hijack window on InterceptorEV")


# =============================================================================
# F16: 4 Drivable Jolt 120 Hz Vehicles & Cockpit/Chase Cam (6 Tests)
# =============================================================================

func _t1_f16_01_four_vehicles_instantiate_jolt_specs() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 300.0, 0.0)

	var vehicles_spec: Array[Dictionary] = [
		{"id": &"veh_spin_scooter", "path": "res://entities/vehicles/HoverMicro.tscn", "mass": 95.0},
		{"id": &"veh_turbo_gator", "path": "res://entities/vehicles/StarshipCarrier.tscn", "mass": 780.0},
		{"id": &"veh_pupd_interceptor", "path": "res://entities/vehicles/InterceptorEV.tscn", "mass": 1850.0},
		{"id": &"veh_boilermaker_special", "path": "res://entities/vehicles/BoilermakerSpecial.tscn", "mass": 5600.0},
	]

	for i: int in range(vehicles_spec.size()):
		var entry: Dictionary = vehicles_spec[i]
		var vid: StringName = entry["id"] as StringName
		var vpath: String = str(entry["path"])
		var expected_mass: float = float(entry["mass"])

		var vnode: Node = instantiate_scene(vpath, sandbox)
		if not assert_not_null(vnode, "Vehicle scene must instantiate: %s (%s)" % [vpath, String(vid)]):
			continue
		if vnode is Node3D:
			(vnode as Node3D).global_position = Vector3(float(i) * 18.0, 0.8, 0.0)
		await step_frames(1)

		assert_true(vnode is VehicleBody3D, "%s root must be VehicleBody3D" % vpath)
		if vnode is VehicleBody3D:
			var vbody: VehicleBody3D = vnode as VehicleBody3D
			assert_eq(vbody.collision_layer, 0x04, "%s collision_layer must be VEHICLES (0x04)" % vpath)
			assert_eq(vbody.collision_mask, 0x1F, "%s collision_mask must be 0x1F" % vpath)
			assert_approx(vbody.mass, expected_mass, expected_mass * 0.05, "%s mass must be ~%.0f kg (+/-5%%)" % [vpath, expected_mass])

		assert_true(has_mesh_geometry(vnode), "%s must have non-empty procedural mesh geometry" % vpath)
		assert_true(has_collision_shape(vnode), "%s must have Jolt CollisionShape3D" % vpath)

		var wheels: Array[Node] = find_nodes_by_class_or_name(vnode, "VehicleWheel3D")
		assert_ge(float(wheels.size()), 2.0, "%s must contain >= 2 VehicleWheel3D nodes" % vpath)

		var cockpit_sockets: Array[Node] = find_nodes_by_class_or_name(vnode, "Socket_CockpitCam")
		assert_ge(float(cockpit_sockets.size()), 1.0, "%s must contain Socket_CockpitCam marker" % vpath)

		var actual_id: StringName = _read_stringname_metric(vnode, [&"get_vehicle_id", &"get_spec_id"], [&"vehicle_id", &"vehicle_spec_id", &"spec_id"])
		if actual_id != &"":
			assert_eq(actual_id, vid, "%s spec ID must match canonical %s" % [vpath, String(vid)])


func _t1_f16_02_vehicle_enter_default_fp_cockpit() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_physics(3)

	assert_true(bus.has_signal(&"vehicle_entered"), "EventBus must define vehicle_entered")

	var test_vehicles: Array[Dictionary] = [
		{"id": &"veh_boilermaker_special", "path": "res://entities/vehicles/BoilermakerSpecial.tscn", "pos": Vector3(0.0, 0.8, -6.0)},
		{"id": &"veh_pupd_interceptor", "path": "res://entities/vehicles/InterceptorEV.tscn", "pos": Vector3(20.0, 0.8, -6.0)},
	]

	for entry: Dictionary in test_vehicles:
		var vid: StringName = entry["id"] as StringName
		var vpath: String = str(entry["path"])
		var vpos: Vector3 = entry["pos"] as Vector3

		var veh: Node = instantiate_scene(vpath, sandbox)
		if not assert_not_null(veh, "Vehicle must instantiate: %s" % vpath):
			continue
		if veh is Node3D:
			(veh as Node3D).global_position = vpos
		await step_physics(4)

		var enter_cap: Dictionary = capture_signal(bus, &"vehicle_entered")
		var entered: bool = _enter_vehicle_helper(player, veh)
		assert_true(entered, "Must support entering %s via player/vehicle API" % String(vid))
		await step_frames(3)

		var sig_count: int = int(enter_cap.get("count", 0))
		var sig_has_id: bool = _signal_emissions_contain_value(enter_cap, 1, vid)
		_disconnect_capture(enter_cap)

		assert_gt(float(sig_count), 0.0, "Entering %s must emit EventBus.vehicle_entered" % String(vid))
		assert_true(sig_has_id, "vehicle_entered arg 1 must equal %s" % String(vid))

		var tp_state: Dictionary = _read_vehicle_third_person(player, veh)
		assert_true(bool(tp_state["found"]), "%s / Player must expose FP vs 3P camera mode state" % String(vid))
		if bool(tp_state["found"]):
			assert_false(bool(tp_state["value"]), "Entering %s MUST default strictly to First-Person Cockpit (is_third_person == false)" % String(vid))

		_exit_vehicle_helper(player, veh)
		await step_frames(2)

	_restore_gamestate(gs, gs_snap)


func _t1_f16_03_vehicle_v_toggle_3p_chase_and_exit() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	var veh: Node = instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate") or not assert_not_null(veh, "InterceptorEV.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	if veh is Node3D:
		(veh as Node3D).global_position = Vector3(0.0, 0.8, -5.0)
	await step_physics(5)

	assert_true(_enter_vehicle_helper(player, veh), "Must enter InterceptorEV")
	await step_frames(2)

	var init_tp: Dictionary = _read_vehicle_third_person(player, veh)
	if bool(init_tp["found"]):
		assert_false(bool(init_tp["value"]), "InterceptorEV must start in FP Cockpit before [V] toggle")

	assert_true(bus.has_signal(&"vehicle_camera_mode_changed"), "EventBus must define vehicle_camera_mode_changed")
	assert_true(bus.has_signal(&"vehicle_exited"), "EventBus must define vehicle_exited")
	var cam_cap: Dictionary = capture_signal(bus, &"vehicle_camera_mode_changed")
	var exit_cap: Dictionary = capture_signal(bus, &"vehicle_exited")

	# Toggle [V] -> 3P GTA Chase Cam (true)
	assert_true(_toggle_vehicle_camera_helper(player, veh), "Must support [V] vehicle camera toggle")
	await step_frames(3)
	_release_actions([&"vehicle_camera_toggle"])
	var after_v1: Dictionary = _read_vehicle_third_person(player, veh)

	# Toggle [V] again -> back to FP Cockpit (false)
	assert_true(_toggle_vehicle_camera_helper(player, veh), "Must support second [V] vehicle camera toggle")
	await step_frames(3)
	_release_actions([&"vehicle_camera_toggle"])
	var after_v2: Dictionary = _read_vehicle_third_person(player, veh)

	# Exit vehicle [F]
	assert_true(_exit_vehicle_helper(player, veh), "Must support exiting vehicle cleanly")
	await step_frames(3)

	var cam_count: int = int(cam_cap.get("count", 0))
	var cam_args: Variant = cam_cap.get("args", [])
	var exit_count: int = int(exit_cap.get("count", 0))

	_disconnect_capture(cam_cap)
	_disconnect_capture(exit_cap)
	_restore_gamestate(gs, gs_snap)

	assert_ge(float(cam_count), 2.0, "Toggling [V] twice must emit vehicle_camera_mode_changed >= 2 times")
	if cam_args is Array and (cam_args as Array).size() >= 2:
		var e0: Variant = (cam_args as Array)[0]
		var e1: Variant = (cam_args as Array)[1]
		if e0 is Array and (e0 as Array).size() >= 1:
			assert_eq(bool((e0 as Array)[0]), true, "First [V] toggle must switch to 3P Chase (true)")
		if e1 is Array and (e1 as Array).size() >= 1:
			assert_eq(bool((e1 as Array)[0]), false, "Second [V] toggle must return to FP Cockpit (false)")
	if bool(after_v1["found"]):
		assert_true(bool(after_v1["value"]), "After first [V], vehicle camera must be 3P Chase")
	if bool(after_v2["found"]):
		assert_false(bool(after_v2["value"]), "After second [V], vehicle camera must return to FP Cockpit")

	assert_gt(float(exit_count), 0.0, "Exiting vehicle must emit EventBus.vehicle_exited")


func _t1_f16_04_jolt_120hz_driving_30_ticks_telemetry() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 400.0, 0.0)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	var loco_node: Node = instantiate_scene("res://entities/vehicles/BoilermakerSpecial.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate") or not assert_not_null(loco_node, "BoilermakerSpecial.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	if not assert_true(loco_node is VehicleBody3D, "BoilermakerSpecial must be VehicleBody3D"):
		_restore_gamestate(gs, gs_snap)
		return
	var loco: VehicleBody3D = loco_node as VehicleBody3D
	loco.global_position = Vector3(0.0, 1.0, 0.0)
	await step_physics(12)

	assert_true(_enter_vehicle_helper(player, loco), "Must seat player in BoilermakerSpecial")
	await step_physics(2)

	assert_true(bus.has_signal(&"vehicle_telemetry_updated"), "EventBus must define vehicle_telemetry_updated")
	var tel_cap: Dictionary = capture_signal(bus, &"vehicle_telemetry_updated")

	var start_pos: Vector3 = loco.global_position
	var throttle_m: StringName = _find_first_method(loco, [&"set_throttle", &"set_drive_input"])
	if throttle_m == &"set_throttle":
		safe_call(loco, throttle_m, [1.0], null)
	_press_action(&"move_forward")

	# Step 35 Jolt 120 Hz physics ticks (> 30 required)
	await step_physics(35)

	_release_actions([&"move_forward"])
	if throttle_m == &"set_throttle":
		safe_call(loco, throttle_m, [0.0], null)

	var end_pos: Vector3 = loco.global_position
	var vel: Vector3 = loco.linear_velocity
	var disp: float = Vector2(end_pos.x - start_pos.x, end_pos.z - start_pos.z).length()

	var tel_count: int = int(tel_cap.get("count", 0))
	var last_args_var: Variant = tel_cap.get("last_args", [])

	_disconnect_capture(tel_cap)
	_exit_vehicle_helper(player, loco)
	_restore_gamestate(gs, gs_snap)

	assert_true(_is_vec3_finite(end_pos), "BoilermakerSpecial position must remain finite over 35 Jolt ticks")
	assert_true(_is_vec3_finite(vel), "BoilermakerSpecial linear_velocity must remain finite over 35 Jolt ticks")
	assert_gt(disp, 0.1, "BoilermakerSpecial must displace > 0.1m under forward throttle over 35 Jolt 120 Hz ticks")
	assert_gt(float(tel_count), 0.0, "Driving BoilermakerSpecial must emit EventBus.vehicle_telemetry_updated")

	if last_args_var is Array and (last_args_var as Array).size() >= 4:
		var la: Array = last_args_var as Array
		var speed_mph: float = float(la[0])
		var rpm_norm: float = float(la[1])
		var hull_ratio: float = float(la[3])
		assert_ge(speed_mph, 0.0, "Telemetry speed_mph must be >= 0.0")
		assert_in_range(rpm_norm, 0.0, 1.05, "Telemetry rpm_norm must be in [0.0, 1.05]")
		assert_in_range(hull_ratio, 0.0, 1.0, "Telemetry hull_ratio must be in [0.0, 1.0]")


func _t1_f16_05_boilermaker_special_140db_horn_stuns_drones() -> void:
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	var loco_node: Node = instantiate_scene("res://entities/vehicles/BoilermakerSpecial.tscn", sandbox)
	var drone_node: Node = instantiate_scene("res://entities/enemies/PanopticonDrone.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	if not assert_not_null(loco_node, "BoilermakerSpecial.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	if not assert_not_null(drone_node, "PanopticonDrone.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return

	var loco: Node3D = loco_node as Node3D
	var drone: Node3D = drone_node as Node3D
	loco.global_position = Vector3(0.0, 1.0, 0.0)
	drone.global_position = Vector3(0.0, 2.5, -8.0)
	await step_physics(8)

	var horn_flag: Dictionary = _read_bool_metric(loco, [&"get_has_train_horn", &"has_multi_chime_horn"], [&"has_train_horn"])
	if not bool(horn_flag["found"]) and _has_property(loco, &"vehicle_spec"):
		var vspec: Variant = loco.get(&"vehicle_spec")
		var hval: Variant = _get_spec_field(vspec, [&"has_train_horn"], null)
		if typeof(hval) == TYPE_BOOL:
			horn_flag = {"found": true, "value": bool(hval)}
	assert_true(bool(horn_flag["found"]) and bool(horn_flag["value"]), "BoilermakerSpecial must expose has_train_horn == true")

	_enter_vehicle_helper(player, loco)
	await step_frames(2)

	# Trigger [H] 140 dB 4-chime railroad horn
	_call_zero_arg_method_or_action(loco, [&"trigger_horn", &"sound_horn", &"honk_horn", &"activate_train_horn", &"blast_horn"], &"vehicle_horn")
	await step_physics(10)
	_release_actions([&"vehicle_horn"])

	var drone_stunned: bool = _is_entity_dead(drone) or _is_entity_stunned_or_emp(drone)

	_exit_vehicle_helper(player, loco)
	_restore_gamestate(gs, gs_snap)

	assert_true(drone_stunned, "BoilermakerSpecial 140 dB 4-chime train horn [H] must stun/disrupt PanopticonDrone at 8m")


func _t1_f16_06_spin_scooter_compact_and_handbrake_boost() -> void:
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 400.0, 0.0)

	# Part A: HoverMicro (veh_spin_scooter) indoor clearance <= 1.2m width, <= 1.6m height
	var scooter: Node = instantiate_scene("res://entities/vehicles/HoverMicro.tscn", sandbox)
	if not assert_not_null(scooter, "HoverMicro.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	if scooter is Node3D:
		(scooter as Node3D).global_position = Vector3(-30.0, 0.4, 0.0)
	await step_frames(2)

	var aabb_info: Dictionary = _compute_world_mesh_aabb(scooter)
	assert_true(bool(aabb_info["valid"]), "HoverMicro.tscn must have valid mesh AABB")
	if bool(aabb_info["valid"]):
		var box: AABB = aabb_info["aabb"] as AABB
		var compact_width: float = minf(box.size.x, box.size.z)
		assert_le(compact_width, 1.2, "HoverMicro (veh_spin_scooter) width must be <= 1.2m to fit WALC hallways & tunnels")
		assert_le(box.size.y, 1.6, "HoverMicro (veh_spin_scooter) height must be <= 1.6m to fit tunnels cleanly")

	# Part B: InterceptorEV handbrake [SPACE] & LN2 boost [SHIFT]
	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	var ev_node: Node = instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sandbox)
	if not assert_not_null(player, "Player.tscn must instantiate") or not assert_not_null(ev_node, "InterceptorEV.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	if not assert_true(ev_node is VehicleBody3D, "InterceptorEV must be VehicleBody3D"):
		_restore_gamestate(gs, gs_snap)
		return
	var ev: VehicleBody3D = ev_node as VehicleBody3D
	ev.global_position = Vector3(20.0, 0.8, 0.0)
	ev.rotation = Vector3.ZERO
	await step_physics(12)

	assert_true(_enter_vehicle_helper(player, ev), "Must seat player in InterceptorEV")
	await step_physics(2)

	# Run 1: Normal forward throttle (25 ticks)
	_press_action(&"move_forward")
	await step_physics(25)
	var speed_normal: float = ev.linear_velocity.length()
	_release_actions([&"move_forward"])

	# Engage handbrake [SPACE] (15 ticks)
	_press_action(&"vehicle_handbrake")
	var hb_m: StringName = _find_first_method(ev, [&"set_handbrake"])
	if hb_m != &"":
		safe_call(ev, hb_m, [true], null)
	await step_physics(15)
	var speed_after_hb: float = ev.linear_velocity.length()
	var hb_engaged: bool = ev.brake > 0.0 or speed_after_hb < speed_normal
	if hb_m != &"":
		safe_call(ev, hb_m, [false], null)
	_release_actions([&"vehicle_handbrake"])

	# Reset vehicle to rest at same spot for Run 2 (LN2 Boost [SHIFT])
	ev.linear_velocity = Vector3.ZERO
	ev.angular_velocity = Vector3.ZERO
	ev.global_position = Vector3(20.0, 0.8, 0.0)
	ev.rotation = Vector3.ZERO
	await step_physics(10)

	_press_action(&"move_forward")
	_press_action(&"vehicle_boost")
	var boost_m: StringName = _find_first_method(ev, [&"set_boost", &"activate_boost"])
	if boost_m != &"":
		var binfo: Dictionary = _get_method_info(ev, boost_m)
		var bargs: Variant = binfo.get("args", [])
		if bargs is Array and (bargs as Array).size() >= 1:
			safe_call(ev, boost_m, [true], null)
		else:
			safe_call(ev, boost_m, [], null)
	await step_physics(25)
	var speed_boost: float = ev.linear_velocity.length()
	if boost_m == &"set_boost":
		safe_call(ev, boost_m, [false], null)
	_release_actions([&"move_forward", &"vehicle_boost"])

	var pos_ok: bool = _is_vec3_finite(ev.global_position)
	var vel_ok: bool = _is_vec3_finite(ev.linear_velocity)

	_exit_vehicle_helper(player, ev)
	_restore_gamestate(gs, gs_snap)

	assert_true(pos_ok and vel_ok, "InterceptorEV physics state must remain finite across handbrake and boost")
	assert_gt(speed_normal, 0.1, "InterceptorEV must accelerate under normal throttle")
	assert_true(hb_engaged, "Handbrake [SPACE] must engage brakes / decelerate InterceptorEV")
	assert_gt(speed_boost, speed_normal, "LN2 Boost [SHIFT] must increase InterceptorEV acceleration above normal throttle")


# =============================================================================
# F17: 4 Enemy Robotics Archetypes + 3-Phase PETE-OMEGA Boss (5 Tests)
# =============================================================================

func _has_collision_layer_bit(root: Node, bit: int) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			var co: CollisionObject3D = cur as CollisionObject3D
			if (co.collision_layer & bit) != 0:
				return true
		for child: Node in cur.get_children():
			stack.append(child)
	return false


func _t1_f17_01_four_enemy_archetypes_stats() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var roster: Array[Dictionary] = [
		{"id": &"enemy_star_stalker", "path": "res://entities/enemies/StarshipEnforcer.tscn", "hp": 90.0, "shield": 0.0},
		{"id": &"enemy_valkyrie_drone", "path": "res://entities/enemies/PanopticonDrone.tscn", "hp": 75.0, "shield": 40.0},
		{"id": &"enemy_boiler_hound", "path": "res://entities/enemies/HeavyQuadMech.tscn", "hp": 240.0, "shield": 60.0},
		{"id": &"enemy_hotbox_mortar", "path": "res://entities/enemies/HotBoxMortar.tscn", "hp": 360.0, "shield": 100.0},
	]

	for i: int in range(roster.size()):
		var entry: Dictionary = roster[i]
		var eid: StringName = entry["id"] as StringName
		var epath: String = str(entry["path"])
		var expected_hp: float = float(entry["hp"])
		var expected_shield: float = float(entry["shield"])

		var enemy: Node = instantiate_scene(epath, sandbox)
		if not assert_not_null(enemy, "Enemy scene must instantiate: %s (%s)" % [epath, String(eid)]):
			continue
		if enemy is Node3D:
			(enemy as Node3D).global_position = Vector3(float(i) * 10.0, 1.0, 0.0)
		await step_frames(2)

		assert_true(has_mesh_geometry(enemy), "%s must have non-empty procedural mesh geometry" % epath)
		assert_true(has_collision_shape(enemy), "%s must have valid Jolt CollisionShape3D" % epath)
		assert_true(_has_collision_layer_bit(enemy, 0x08), "%s must include ENEMIES_NPCS (0x08) collision layer" % epath)

		var hp_d: Dictionary = _read_entity_max_hp(enemy)
		assert_true(bool(hp_d["found"]), "%s must expose readable HP" % epath)
		if bool(hp_d["found"]):
			assert_approx(float(hp_d["value"]), expected_hp, 2.0, "%s max HP must be %.0f" % [epath, expected_hp])

		var sh_d: Dictionary = _read_entity_max_shield(enemy)
		if expected_shield > 0.0:
			assert_true(bool(sh_d["found"]), "%s must expose readable shield" % epath)
			if bool(sh_d["found"]):
				assert_approx(float(sh_d["value"]), expected_shield, 2.0, "%s max shield must be %.0f" % [epath, expected_shield])
		elif bool(sh_d["found"]):
			assert_approx(float(sh_d["value"]), 0.0, 1.0, "%s shield must be 0" % epath)


func _t1_f17_02_enemy_weakpoint_crit_and_death_signal() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var enemy: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
	if not assert_not_null(enemy, "StarshipEnforcer.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var hp0_d: Dictionary = _read_entity_hp(enemy)
	if not assert_true(bool(hp0_d["found"]), "StarshipEnforcer must expose readable HP"):
		_restore_gamestate(gs, gs_snap)
		return
	assert_approx(float(hp0_d["value"]), 90.0, 1.0, "StarshipEnforcer must start at 90 HP")

	# 1. Apply 20.0 normal body damage -> 70 HP
	assert_true(_invoke_damage(enemy, 20.0, false, false, Vector3.ZERO, &"kinetic"), "Enemy must accept take_damage")
	await step_frames(1)
	var hp1_d: Dictionary = _read_entity_hp(enemy)
	assert_approx(float(hp1_d["value"]), 70.0, 2.0, "20 body damage must reduce 90 HP -> ~70 HP")

	# 2. Apply 20.0 weakpoint crit damage (2.0x = 40 dmg) -> 30 HP
	assert_true(_invoke_damage(enemy, 20.0, true, false, Vector3.ZERO, &"kinetic"), "Enemy must accept weakpoint crit damage")
	await step_frames(1)
	var hp2_d: Dictionary = _read_entity_hp(enemy)
	assert_approx(float(hp2_d["value"]), 30.0, 2.0, "20 weakpoint damage (2.0x crit = 40) must reduce 70 HP -> ~30 HP")

	# 3. Apply fatal damage and verify EventBus.enemy_eliminated
	assert_true(bus.has_signal(&"enemy_eliminated"), "EventBus must define enemy_eliminated")
	var elim_cap: Dictionary = capture_signal(bus, &"enemy_eliminated")

	_invoke_damage(enemy, 50.0, false, false, Vector3.ZERO, &"kinetic")
	await step_frames(3)

	var elim_count: int = int(elim_cap.get("count", 0))
	var elim_args_var: Variant = elim_cap.get("args", [])
	var is_dead_now: bool = _is_entity_dead(enemy)

	_disconnect_capture(elim_cap)
	_restore_gamestate(gs, gs_snap)

	assert_true(is_dead_now, "StarshipEnforcer must die when HP drops to <= 0")
	assert_gt(float(elim_count), 0.0, "Fatal damage must emit EventBus.enemy_eliminated")
	if elim_args_var is Array and (elim_args_var as Array).size() > 0:
		var em0: Variant = (elim_args_var as Array)[0]
		if em0 is Array and (em0 as Array).size() >= 3:
			var arr0: Array = em0 as Array
			assert_eq(StringName(str(arr0[0])), &"enemy_star_stalker", "enemy_eliminated arg 0 must be &'enemy_star_stalker'")
			assert_gt(float(int(arr0[2])), 0.0, "enemy_eliminated bounty_credits (arg 2) must be > 0")


func _t1_f17_03_enemy_emp_crash_and_kamikaze() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	# Part A: PanopticonDrone EMP crash / stun without NaN
	var drone_node: Node = instantiate_scene("res://entities/enemies/PanopticonDrone.tscn", sandbox)
	if not assert_not_null(drone_node, "PanopticonDrone.tscn must instantiate"):
		return
	var drone: Node3D = drone_node as Node3D
	drone.global_position = Vector3(0.0, 5.0, 0.0)
	await step_physics(5)

	var emp_m: StringName = _find_first_method(drone, [&"apply_emp", &"apply_emp_stun", &"trigger_emp_crash", &"emp_stun"])
	if emp_m != &"":
		var einfo: Dictionary = _get_method_info(drone, emp_m)
		var eargs: Variant = einfo.get("args", [])
		if eargs is Array and (eargs as Array).size() >= 1:
			safe_call(drone, emp_m, [4.0], null)
		else:
			safe_call(drone, emp_m, [], null)
	else:
		assert_true(_invoke_damage(drone, 45.0, false, true, Vector3.ZERO, &"emp"), "PanopticonDrone must accept EMP damage or apply_emp")

	await step_physics(20)
	var drone_finite: bool = true
	var drone_crashed_or_stunned: bool = _is_entity_dead(drone)
	if is_instance_valid(drone):
		drone_finite = _is_vec3_finite(drone.global_position)
		if _is_entity_stunned_or_emp(drone) or drone.global_position.y < 4.5:
			drone_crashed_or_stunned = true

	assert_true(drone_finite, "PanopticonDrone transform must stay finite during EMP crash/stun")
	assert_true(drone_crashed_or_stunned, "PanopticonDrone must enter stunned/crashing state when EMP'd")

	# Part B: StarshipEnforcer <15% HP kamikaze rush state
	var enforcer_node: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn", sandbox)
	if not assert_not_null(enforcer_node, "StarshipEnforcer.tscn must instantiate"):
		return
	var enforcer: Node3D = enforcer_node as Node3D
	enforcer.global_position = Vector3(12.0, 0.5, 0.0)
	await step_physics(4)

	# Deal 80 damage to 90 HP -> 10 HP (11.1% < 15% kamikaze threshold)
	assert_true(_invoke_damage(enforcer, 80.0, false, false, Vector3.ZERO, &"kinetic"), "StarshipEnforcer must accept damage")
	await step_physics(6)

	var hp_low_d: Dictionary = _read_entity_hp(enforcer)
	assert_true(bool(hp_low_d["found"]), "StarshipEnforcer HP must remain readable at 10 HP")
	if bool(hp_low_d["found"]):
		assert_in_range(float(hp_low_d["value"]), 1.0, 13.5, "StarshipEnforcer HP should be ~10 (< 15% of 90)")

	var kami_bool: Dictionary = _read_bool_metric(
		enforcer,
		[&"is_kamikaze", &"is_kamikaze_active", &"is_kamikaze_rushing"],
		[&"is_kamikaze", &"kamikaze", &"kamikaze_active", &"kamikaze_mode", &"is_rushing"]
	)
	var kami_active: bool = bool(kami_bool["found"]) and bool(kami_bool["value"])
	if not kami_active:
		var state_sn: StringName = _read_stringname_metric(enforcer, [&"get_state_name", &"get_ai_state"], [&"state_name", &"ai_state_name", &"ai_state", &"state"])
		var s_low: String = String(state_sn).to_lower()
		if s_low.contains("kamikaze") or s_low.contains("rush") or s_low.contains("self_destruct"):
			kami_active = true

	assert_false(_is_entity_dead(enforcer), "StarshipEnforcer at 10 HP must remain alive in kamikaze rush state")
	assert_true(kami_active, "StarshipEnforcer must activate kamikaze state below 15% HP (10 / 90 HP)")


func _t1_f17_04_pete_omega_stats_height_brittle_frozen() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var boss_node: Node = instantiate_scene("res://entities/enemies/PeteOmegaBoss.tscn", sandbox)
	if not assert_not_null(boss_node, "res://entities/enemies/PeteOmegaBoss.tscn must instantiate"):
		return
	var boss: Node3D = boss_node as Node3D
	boss.global_position = Vector3(0.0, 0.1, 0.0)
	await step_frames(2)

	assert_true(has_mesh_geometry(boss), "PeteOmegaBoss.tscn must have non-empty mesh geometry")
	assert_true(has_collision_shape(boss), "PeteOmegaBoss.tscn must have valid Jolt CollisionShape3D")

	var max_hp_d: Dictionary = _read_entity_max_hp(boss)
	var max_sh_d: Dictionary = _read_entity_max_shield(boss)
	assert_true(bool(max_hp_d["found"]), "PETE-OMEGA must expose max_hp")
	assert_true(bool(max_sh_d["found"]), "PETE-OMEGA must expose max_shield")
	if bool(max_hp_d["found"]):
		assert_approx(float(max_hp_d["value"]), 4200.0, 10.0, "PETE-OMEGA max HP must be 4200")
	if bool(max_sh_d["found"]):
		assert_approx(float(max_sh_d["value"]), 800.0, 10.0, "PETE-OMEGA max shield must be 800")

	var aabb_info: Dictionary = _compute_world_mesh_aabb(boss)
	assert_true(bool(aabb_info["valid"]), "PETE-OMEGA must have valid world mesh AABB")
	if bool(aabb_info["valid"]):
		var bbox: AABB = aabb_info["aabb"] as AABB
		assert_ge(bbox.size.y, 3.4, "PETE-OMEGA height must be >= 3.4m (canonical ~4.1m)")

	# Normal kinetic hit MUST NOT stagger PETE-OMEGA
	assert_true(_invoke_damage(boss, 100.0, false, false, Vector3.ZERO, &"kinetic"), "PETE-OMEGA must accept kinetic damage")
	await step_frames(2)
	var stag_norm: Dictionary = _read_bool_metric(boss, [&"is_staggered"], [&"is_staggered", &"staggered"])
	if bool(stag_norm["found"]):
		assert_false(bool(stag_norm["value"]), "PETE-OMEGA must be immune to stagger from normal non-frozen kinetic hits")

	# Strip remaining shield so HP shatter math is exact
	var sh_rem_d: Dictionary = _read_entity_shield(boss)
	var sh_rem: float = float(sh_rem_d["value"]) if bool(sh_rem_d["found"]) else 700.0
	if sh_rem > 0.0:
		_invoke_damage(boss, sh_rem, false, false, Vector3.ZERO, &"kinetic")
		await step_frames(1)
	var hp_before_d: Dictionary = _read_entity_hp(boss)
	var hp_before_frozen: float = float(hp_before_d["value"]) if bool(hp_before_d["found"]) else 4200.0

	# Apply BRITTLE_FROZEN
	var freeze_m: StringName = _find_first_method(boss, [&"apply_brittle_frozen", &"apply_cryo_freeze", &"set_brittle_frozen", &"apply_freeze", &"apply_status"])
	var froze_called: bool = false
	if freeze_m != &"":
		var finfo: Dictionary = _get_method_info(boss, freeze_m)
		var fargs: Variant = finfo.get("args", [])
		if freeze_m == &"apply_status":
			safe_call(boss, freeze_m, [&"BRITTLE_FROZEN", 6.0], null)
		elif fargs is Array and (fargs as Array).size() >= 1:
			var fa0: Dictionary = (fargs as Array)[0] as Dictionary
			if int(fa0.get("type", TYPE_NIL)) == TYPE_BOOL:
				safe_call(boss, freeze_m, [true], null)
			else:
				safe_call(boss, freeze_m, [6.0], null)
		else:
			safe_call(boss, freeze_m, [], null)
		froze_called = true
	else:
		froze_called = _write_first_property(boss, [&"brittle_frozen", &"is_brittle_frozen", &"is_frozen"], true)
	assert_true(froze_called, "PETE-OMEGA must support applying BRITTLE_FROZEN status")
	await step_frames(1)

	assert_true(_is_brittle_frozen(boss), "PETE-OMEGA must report BRITTLE_FROZEN active")

	# Apply 100.0 kinetic damage while BRITTLE_FROZEN -> expect ~300.0 HP shatter loss (3.0x) + stagger enabled
	_invoke_damage(boss, 100.0, false, false, Vector3.ZERO, &"kinetic")
	await step_frames(2)

	var hp_after_d: Dictionary = _read_entity_hp(boss)
	var hp_after_frozen: float = float(hp_after_d["value"]) if bool(hp_after_d["found"]) else hp_before_frozen
	var shatter_dmg: float = hp_before_frozen - hp_after_frozen

	var stag_frozen: Dictionary = _read_bool_metric(boss, [&"is_staggered", &"can_be_staggered"], [&"is_staggered", &"staggered", &"can_stagger"])
	var stag_timer: Dictionary = _read_float_metric(boss, [&"get_stagger_timer"], [&"stagger_timer"], 0.0)
	var stagger_enabled: bool = (bool(stag_frozen["found"]) and bool(stag_frozen["value"])) or (bool(stag_timer["found"]) and float(stag_timer["value"]) > 0.0)

	assert_approx(shatter_dmg, 300.0, 15.0, "BRITTLE_FROZEN kinetic shatter must deal 3.0x damage (~300.0 from 100.0 base)")
	assert_true(stagger_enabled, "BRITTLE_FROZEN must enable stagger on PETE-OMEGA")


func _read_boss_phase(boss: Node) -> Dictionary:
	var methods: Array[StringName] = [&"get_phase", &"get_current_phase", &"get_boss_phase"]
	var props: Array[StringName] = [&"phase", &"current_phase", &"boss_phase"]
	return _read_float_metric(boss, methods, props, -1.0)


func _t1_f17_05_pete_omega_three_phases_signal() -> void:
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required"):
		return

	var gs_snap: Dictionary = _snapshot_gamestate(gs)
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox, 200.0, 0.0)

	var boss: Node = instantiate_scene("res://entities/enemies/PeteOmegaBoss.tscn", sandbox)
	if not assert_not_null(boss, "PeteOmegaBoss.tscn must instantiate"):
		_restore_gamestate(gs, gs_snap)
		return
	await step_frames(2)

	var p1_d: Dictionary = _read_boss_phase(boss)
	assert_true(bool(p1_d["found"]), "PETE-OMEGA must expose current phase (1..3)")
	if bool(p1_d["found"]):
		assert_eq(int(p1_d["value"]), 1, "PETE-OMEGA must start in Phase 1 (100%-65% HP)")

	assert_true(bus.has_signal(&"boss_health_changed"), "EventBus must define boss_health_changed")
	var bh_cap: Dictionary = capture_signal(bus, &"boss_health_changed")

	# Strip 800 shield + deal 1600 HP damage (4200 -> 2600 = 61.9%, Phase 2: 65%-30%)
	_invoke_damage(boss, 800.0, false, false, Vector3.ZERO, &"kinetic")
	await step_frames(1)
	var sh_chk: Dictionary = _read_entity_shield(boss)
	if bool(sh_chk["found"]) and float(sh_chk["value"]) > 0.0:
		_invoke_damage(boss, float(sh_chk["value"]), false, false, Vector3.ZERO, &"kinetic")
		await step_frames(1)
	_invoke_damage(boss, 1600.0, false, false, Vector3.ZERO, &"kinetic")
	await step_frames(2)

	var p2_d: Dictionary = _read_boss_phase(boss)
	assert_eq(int(p2_d["value"]), 2, "PETE-OMEGA at ~2600/4200 HP (61.9%) must transition to Phase 2")

	# Deal 1500 HP damage (2600 -> 1100 = 26.2%, Phase 3: 30%-0%)
	_invoke_damage(boss, 1500.0, false, false, Vector3.ZERO, &"kinetic")
	await step_frames(2)

	var p3_d: Dictionary = _read_boss_phase(boss)
	assert_eq(int(p3_d["value"]), 3, "PETE-OMEGA at ~1100/4200 HP (26.2%) must transition to Phase 3")

	# Deal fatal 1200 HP damage (1100 -> 0)
	_invoke_damage(boss, 1200.0, false, false, Vector3.ZERO, &"kinetic")
	await step_frames(3)

	var boss_defeated: bool = _is_entity_dead(boss)
	var bh_count: int = int(bh_cap.get("count", 0))
	var saw_phase_2: bool = _signal_emissions_contain_value(bh_cap, 5, 2)
	var saw_phase_3: bool = _signal_emissions_contain_value(bh_cap, 5, 3)

	_disconnect_capture(bh_cap)
	_restore_gamestate(gs, gs_snap)

	assert_true(boss_defeated, "PETE-OMEGA must be defeated when HP reaches 0")
	assert_ge(float(bh_count), 3.0, "boss_health_changed must emit across phase transitions (>= 3 times)")
	assert_true(saw_phase_2, "boss_health_changed (arg 5) must report Phase 2 transition")
	assert_true(saw_phase_3, "boss_health_changed (arg 5) must report Phase 3 transition")
