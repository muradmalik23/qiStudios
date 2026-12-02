extends "res://tests/e2e/E2ETestBase.gd"

# Tier 2 Boundary, Corner & Negative/Robustness Suite — Campus Systems (F07–F12).
# 33 distinct tests: F07 (6), F08 (6), F09 (5), F10 (5), F11 (5), F12 (6).
# Strictly opaque-box and parse-safe under Godot 4.6.3:
#   - ZERO static external class_name or bare autoload global references.
#   - ZERO explicit type inference on Variant-returning calls.
#   - Mandatory signal disconnect and global state restoration on every exit path.

const MAIN_WORLD_SCENE: String = "res://world/MainWorld.tscn"
const PLAYER_SCENE: String = "res://entities/player/Player.tscn"
const CALLBOX_SCENE: String = "res://entities/interactables/BlueLightCallbox.tscn"
const STAR_STALKER_SCENE: String = "res://entities/enemies/StarshipEnforcer.tscn"
const HOTBOX_MORTAR_SCENE: String = "res://entities/enemies/HotBoxMortar.tscn"
const PETE_OMEGA_SCENE: String = "res://entities/enemies/PeteOmegaBoss.tscn"

const CAMPUS_LAYOUT_SCRIPT: String = "res://procgen/CampusLayoutGenerator.gd"
const FOUNTAIN_BUILDER_SCRIPT: String = "res://procgen/EngineeringFountainBuilder.gd"
const WEATHER_CONTROLLER_SCRIPT: String = "res://world/WeatherTimeController.gd"
const PANOPTICON_CONTROLLER_SCRIPT: String = "res://world/PanopticonEyeController.gd"
const TRAFFIC_MANAGER_SCRIPT: String = "res://world/TrafficManager.gd"
const CROWD_MANAGER_SCRIPT: String = "res://world/PedestrianCrowdManager.gd"

const LAYER_WORLD_STATIC: int = 0x01
const MASK_WORLD_STATIC: int = 0x00

const POS_BELL_TOWER: Vector3 = Vector3(0.0, 0.0, 0.0)
const POS_PANOPTICON_EYE: Vector3 = Vector3(0.0, 52.0, 0.0)
const POS_FOUNTAIN: Vector3 = Vector3(35.0, 0.0, -175.0)
const POS_JUNCTION_4B: Vector3 = Vector3(0.0, -12.0, 185.0)
const POS_SURFACE_ABOVE_4B: Vector3 = Vector3(0.0, 0.0, 185.0)
const POS_MEMORIAL_MALL_CENTER: Vector3 = Vector3(0.0, 0.0, 120.0)
const POS_STATE_ST_OPEN: Vector3 = Vector3(10.0, 1.5, 285.0)


func get_suite_name() -> String:
	return "t2_campus_systems"


func get_tier() -> int:
	return 2


func register_tests() -> void:
	# F07 — -12m Underground Steam Tunnel Network (6 Tests)
	add_test("t2_f07_locked_hatches_reject_unauthorized_entry", "F07", Callable(self, "_test_f07_locked_hatches_reject_unauthorized_entry"))
	add_test("t2_f07_tunnel_y_minus_12m_elevation_and_vault_clearance_bounds", "F07", Callable(self, "_test_f07_tunnel_y_minus_12m_elevation_and_vault_clearance_bounds"))
	add_test("t2_f07_all_6_canonical_hatches_coordinates_and_unlock_states", "F07", Callable(self, "_test_f07_all_6_canonical_hatches_coordinates_and_unlock_states"))
	add_test("t2_f07_rf_blocking_boundary_surface_vs_subterranean", "F07", Callable(self, "_test_f07_rf_blocking_boundary_surface_vs_subterranean"))
	add_test("t2_f07_heat_decay_2_5x_multiplier_and_5star_tunnel_break", "F07", Callable(self, "_test_f07_heat_decay_2_5x_multiplier_and_5star_tunnel_break"))
	add_test("t2_f07_tunnel_surface_transition_no_void_fall", "F07", Callable(self, "_test_f07_tunnel_surface_transition_no_void_fall"))

	# F08 — Bell Tower Panopticon Gaze & Curse Protocol (6 Tests)
	add_test("t2_f08_under_arch_curse_instant_5star_1000_and_knockback", "F08", Callable(self, "_test_f08_under_arch_curse_instant_5star_1000_and_knockback"))
	add_test("t2_f08_curse_clearable_no_softlock_via_callbox_fog_tunnel", "F08", Callable(self, "_test_f08_curse_clearable_no_softlock_via_callbox_fog_tunnel"))
	add_test("t2_f08_m06_descend_into_nexus_disables_curse_protocol", "F08", Callable(self, "_test_f08_m06_descend_into_nexus_disables_curse_protocol"))
	add_test("t2_f08_panopticon_los_occluded_by_buildings_and_cryo_fog", "F08", Callable(self, "_test_f08_panopticon_los_occluded_by_buildings_and_cryo_fog"))
	add_test("t2_f08_panopticon_range_180m_and_2_2s_lock_threshold_boundary", "F08", Callable(self, "_test_f08_panopticon_range_180m_and_2_2s_lock_threshold_boundary"))
	add_test("t2_f08_four_resonance_couplers_45s_stun_boundary", "F08", Callable(self, "_test_f08_four_resonance_couplers_45s_stun_boundary"))

	# F09 — Engineering Fountain -196C LN2 Cryo-Basin (5 Tests)
	add_test("t2_f09_cryo_fog_55m_radius_inside_vs_outside_edge", "F09", Callable(self, "_test_f09_cryo_fog_55m_radius_inside_vs_outside_edge"))
	add_test("t2_f09_ln2_valve_cooldown_spam_rejection", "F09", Callable(self, "_test_f09_ln2_valve_cooldown_spam_rejection"))
	add_test("t2_f09_ln2_valve_full_ammo_refill_safe_no_overflow", "F09", Callable(self, "_test_f09_ln2_valve_full_ammo_refill_safe_no_overflow"))
	add_test("t2_f09_brittle_frozen_3x_shatter_multiplier_boundary", "F09", Callable(self, "_test_f09_brittle_frozen_3x_shatter_multiplier_boundary"))
	add_test("t2_f09_three_cryo_regulator_pylons_and_38m_basin_bounds", "F09", Callable(self, "_test_f09_three_cryo_regulator_pylons_and_38m_basin_bounds"))

	# F10 — Dynamic Weather, Time Cycle, Traffic & Crowds (5 Tests)
	add_test("t2_f10_weather_wetness_clamped_zero_to_one", "F10", Callable(self, "_test_f10_weather_wetness_clamped_zero_to_one"))
	add_test("t2_f10_volumetric_fog_density_bounded_range", "F10", Callable(self, "_test_f10_volumetric_fog_density_bounded_range"))
	add_test("t2_f10_traffic_manager_bounded_pool_and_finite_transforms", "F10", Callable(self, "_test_f10_traffic_manager_bounded_pool_and_finite_transforms"))
	add_test("t2_f10_crowd_multimesh_bounded_instances_and_flee_reaction", "F10", Callable(self, "_test_f10_crowd_multimesh_bounded_instances_and_flee_reaction"))
	add_test("t2_f10_time_cycle_24h_wraparound_boundary", "F10", Callable(self, "_test_f10_time_cycle_24h_wraparound_boundary"))

	# F11 — 16 Blue-Light Emergency Callboxes (5 Tests)
	add_test("t2_f11_exact_16_callboxes_canonical_coords_and_min_spacing", "F11", Callable(self, "_test_f11_exact_16_callboxes_canonical_coords_and_min_spacing"))
	add_test("t2_f11_callbox_90s_cooldown_rejection", "F11", Callable(self, "_test_f11_callbox_90s_cooldown_rejection"))
	add_test("t2_f11_channel_interruption_before_2_5s_does_not_wipe_heat", "F11", Callable(self, "_test_f11_channel_interruption_before_2_5s_does_not_wipe_heat"))
	add_test("t2_f11_heat_floor_clamped_at_zero_on_1star_and_0star", "F11", Callable(self, "_test_f11_heat_floor_clamped_at_zero_on_1star_and_0star"))
	add_test("t2_f11_callbox_5star_drops_3_stars_not_all_5", "F11", Callable(self, "_test_f11_callbox_5star_drops_3_stars_not_all_5"))

	# F12 — 5-Star Academic Probation Wanted System (6 Tests)
	add_test("t2_f12_heat_score_strict_clamp_0_to_1000_and_negative_delta", "F12", Callable(self, "_test_f12_heat_score_strict_clamp_0_to_1000_and_negative_delta"))
	add_test("t2_f12_exact_star_tier_boundary_thresholds", "F12", Callable(self, "_test_f12_exact_star_tier_boundary_thresholds"))
	add_test("t2_f12_stealth_short_circuit_kill_under_1_5s_suppresses_heat", "F12", Callable(self, "_test_f12_stealth_short_circuit_kill_under_1_5s_suppresses_heat"))
	add_test("t2_f12_memorial_mall_grass_exact_bounds_trigger", "F12", Callable(self, "_test_f12_memorial_mall_grass_exact_bounds_trigger"))
	add_test("t2_f12_5star_passive_decay_suppressed_on_open_surface", "F12", Callable(self, "_test_f12_5star_passive_decay_suppressed_on_open_surface"))
	add_test("t2_f12_unsuppressed_shot_inside_fog_or_tunnel_zero_heat", "F12", Callable(self, "_test_f12_unsuppressed_shot_inside_fog_or_tunnel_zero_heat"))


# =============================================================================
# Shared State Isolation & Contract Probe Helpers
# =============================================================================

func _disconnect_capture(cap: Dictionary) -> void:
	if cap.has("disconnect"):
		var disc_var: Variant = cap["disconnect"]
		if disc_var is Callable:
			var disc_fn: Callable = disc_var as Callable
			if disc_fn.is_valid():
				disc_fn.call()


func _snapshot_global_state() -> Dictionary:
	var snap: Dictionary = {
		"game_state": {},
		"rain_wetness": 0.65,
		"has_rain_global": false,
		"side_activity": &"",
		"has_curse_disabled": false,
		"curse_disabled": false,
	}
	var gs: Node = get_autoload(&"GameState")
	if gs != null and gs.has_method(&"to_dict"):
		var gs_raw: Variant = safe_call(gs, &"to_dict")
		if gs_raw is Dictionary:
			snap["game_state"] = (gs_raw as Dictionary).duplicate(true)

	var cd: Node = get_autoload(&"CampusDirector")
	if cd != null:
		if _has_property(cd, "curse_disabled"):
			snap["has_curse_disabled"] = true
			snap["curse_disabled"] = bool(cd.get("curse_disabled"))
		elif cd.has_method(&"is_curse_disabled"):
			snap["has_curse_disabled"] = true
			snap["curse_disabled"] = bool(safe_call(cd, &"is_curse_disabled", [], false))

	var mm: Node = get_autoload(&"MissionManager")
	if mm != null and _has_property(mm, "active_side_activity_id"):
		var side_raw: Variant = mm.get(&"active_side_activity_id")
		snap["side_activity"] = StringName(str(side_raw))

	if ProjectSettings.has_setting("shader_globals/global_rain_wetness"):
		snap["has_rain_global"] = true
		var rw_raw: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
		if typeof(rw_raw) == TYPE_FLOAT or typeof(rw_raw) == TYPE_INT:
			var rw_f: float = float(rw_raw)
			if not is_nan(rw_f) and not is_inf(rw_f):
				snap["rain_wetness"] = clampf(rw_f, 0.0, 1.0)
	return snap


func _restore_global_state(snap: Dictionary) -> void:
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	var mm: Node = get_autoload(&"MissionManager")

	if cd != null and bool(snap.get("has_curse_disabled", false)):
		var saved_curse: bool = bool(snap.get("curse_disabled", false))
		if cd.has_method(&"set_curse_disabled"):
			cd.call(&"set_curse_disabled", saved_curse)
		elif _has_property(cd, "curse_disabled"):
			cd.set("curse_disabled", saved_curse)

	if gs != null:
		if gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", 0.0)
		var gs_dict_raw: Variant = snap.get("game_state", {})
		if gs_dict_raw is Dictionary and not (gs_dict_raw as Dictionary).is_empty() and gs.has_method(&"from_dict"):
			gs.call(&"from_dict", (gs_dict_raw as Dictionary).duplicate(true))

	if cd != null:
		if cd.has_method(&"set_panopticon_lock"):
			cd.call(&"set_panopticon_lock", false, 0.0)
		var restored_heat: float = 0.0
		var gs_dict_raw2: Variant = snap.get("game_state", {})
		if gs_dict_raw2 is Dictionary:
			restored_heat = float((gs_dict_raw2 as Dictionary).get("heat_score", 0.0))
		if is_nan(restored_heat) or is_inf(restored_heat):
			restored_heat = 0.0
		if cd.has_method(&"clear_heat"):
			cd.call(&"clear_heat")
		if restored_heat > 0.0 and cd.has_method(&"add_heat"):
			cd.call(&"add_heat", restored_heat, &"t2_restore")

	if mm != null and mm.has_method(&"stop_side_activity"):
		mm.call(&"stop_side_activity")
		var saved_side: StringName = StringName(str(snap.get("side_activity", "")))
		if saved_side != &"" and mm.has_method(&"start_side_activity"):
			mm.call(&"start_side_activity", saved_side)

	if bool(snap.get("has_rain_global", false)):
		var rw: float = clampf(float(snap.get("rain_wetness", 0.65)), 0.0, 1.0)
		RenderingServer.global_shader_parameter_set(&"global_rain_wetness", rw)


func _has_property(obj: Object, prop_name: String) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop: Dictionary in obj.get_property_list():
		if str(prop.get("name", "")) == prop_name:
			return true
	return false


func _get_first_property(obj: Object, prop_names: Array[String], default_val: Variant = null) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return default_val
	for pname: String in prop_names:
		if _has_property(obj, pname):
			return obj.get(StringName(pname))
	return default_val


func _set_first_property(obj: Object, prop_names: Array[String], value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for pname: String in prop_names:
		if _has_property(obj, pname):
			obj.set(StringName(pname), value)
			return true
	return false


func _find_first_method(obj: Object, method_names: Array[String]) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	for mname: String in method_names:
		var sn: StringName = StringName(mname)
		if obj.has_method(sn):
			return sn
	return &""


func _get_heat_score(cd: Node, gs: Node) -> float:
	if cd != null and cd.has_method(&"get_heat_score"):
		var raw_cd: Variant = safe_call(cd, &"get_heat_score", [], NAN)
		return float(raw_cd)
	if gs != null and _has_property(gs, "heat_score"):
		var raw_gs: Variant = gs.get(&"heat_score")
		return float(raw_gs)
	return NAN


func _get_heat_stars(cd: Node, gs: Node) -> int:
	if cd != null and cd.has_method(&"get_heat_stars"):
		var raw_cd: Variant = safe_call(cd, &"get_heat_stars", [], -1)
		return int(raw_cd)
	if gs != null and _has_property(gs, "heat_stars"):
		var raw_gs: Variant = gs.get(&"heat_stars")
		return int(raw_gs)
	return -1


func _set_heat_exact(cd: Node, gs: Node, target_score: float) -> void:
	if gs != null and gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", target_score)
	elif cd != null:
		if cd.has_method(&"clear_heat"):
			cd.call(&"clear_heat")
		if target_score != 0.0 and cd.has_method(&"add_heat"):
			cd.call(&"add_heat", target_score, &"t2_set_heat")


func _is_transform_finite(xf: Transform3D) -> bool:
	return (
		xf.origin.is_finite()
		and xf.basis.x.is_finite()
		and xf.basis.y.is_finite()
		and xf.basis.z.is_finite()
	)


func _raycast_3d(from_pos: Vector3, to_pos: Vector3, mask_bits: int, collide_areas: bool = false) -> Dictionary:
	var sandbox: Node3D = get_test_sandbox()
	var world_3d: World3D = sandbox.get_world_3d()
	if world_3d == null:
		return {}
	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space == null:
		return {}
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from_pos, to_pos, mask_bits)
	query.collide_with_areas = collide_areas
	query.collide_with_bodies = true
	return space.intersect_ray(query)


func _instantiate_script_node(script_path: String, parent: Node = null) -> Node:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var inst_var: Variant = scr.call(&"new")
	if inst_var == null or not (inst_var is Node):
		return null
	var node: Node = inst_var as Node
	if parent != null and is_instance_valid(parent):
		parent.add_child(node)
	else:
		get_test_sandbox().add_child(node)
	return node


func _simulate_node_time(node: Node, total_sec: float, step_dt: float = 0.1) -> bool:
	if node == null or not is_instance_valid(node) or total_sec <= 0.0:
		return false
	var step_methods: Array[String] = [
		"step_simulation",
		"advance_simulation",
		"advance_time",
		"step_heat_decay",
		"update_heat_decay",
		"tick",
	]
	var direct_m: StringName = &""
	for sm_name: String in step_methods:
		var sn: StringName = StringName(sm_name)
		if node.has_method(sn):
			var sig: Dictionary = _get_method_sig(node, sn)
			if bool(sig["found"]):
				var min_a: int = int(sig["min_args"])
				var max_a: int = int(sig["max_args"])
				var is_va: bool = bool(sig["is_vararg"])
				var pmetas: Array = sig["args"] as Array
				if min_a <= 1 and (is_va or max_a >= 1):
					if pmetas.is_empty() or not (pmetas[0] is Dictionary) or _is_arg_type_compatible(0.1, pmetas[0] as Dictionary):
						direct_m = sn
						break
	var use_phys: bool = node.has_method(&"_physics_process")
	var use_proc: bool = node.has_method(&"_process")
	if direct_m == &"" and not use_phys and not use_proc:
		return false

	var dt: float = maxf(0.01, step_dt)
	var remaining: float = total_sec
	var guard_iters: int = 0
	while remaining > 0.0001 and guard_iters < 5000:
		var slice: float = minf(dt, remaining)
		if direct_m != &"":
			node.call(direct_m, slice)
		elif use_phys:
			node.call(&"_physics_process", slice)
		else:
			node.call(&"_process", slice)
		remaining -= slice
		guard_iters += 1
	return true


func _collect_unique_nodes(root: Node, tokens: Array[String]) -> Array[Node]:
	var out: Array[Node] = []
	var seen: Dictionary = {}
	for tok: String in tokens:
		var found: Array[Node] = find_nodes_by_class_or_name(root, tok)
		for n: Node in found:
			var iid: int = n.get_instance_id()
			if not seen.has(iid):
				seen[iid] = true
				out.append(n)
	return out


func _find_hatch_node(root: Node, hatch_id: String, canonical_pos: Vector3, max_dist: float = 12.0) -> Node3D:
	if root == null or not is_instance_valid(root):
		return null
	var id_lower: String = hatch_id.to_lower()
	# 1. Exact ID or name match
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D:
			var n3: Node3D = cur as Node3D
			if n3.name.to_lower().contains(id_lower):
				return n3
			var prop_id: Variant = _get_first_property(n3, ["hatch_id", "door_id", "interactable_id", "id"], "")
			if str(prop_id).to_lower() == id_lower:
				return n3
			if n3.has_meta(&"hatch_id") and str(n3.get_meta(&"hatch_id")).to_lower() == id_lower:
				return n3
		for ch: Node in cur.get_children():
			stack.append(ch)

	# 2. Nearest hatch/door node within max_dist of canonical coordinate
	var candidates: Array[Node] = _collect_unique_nodes(root, ["hatch", "BoilerKeyDoor", "SteamHatch", "TunnelHatch"])
	var best: Node3D = null
	var best_dist: float = max_dist
	for cand: Node in candidates:
		if cand is Node3D:
			var c3: Node3D = cand as Node3D
			var d: float = c3.global_position.distance_to(canonical_pos)
			if d <= best_dist:
				best_dist = d
				best = c3
	return best


func _get_or_spawn_player(world: Node) -> Node3D:
	if world != null and is_instance_valid(world):
		var found: Array[Node] = _collect_unique_nodes(world, ["Player", "PlayerController"])
		for n: Node in found:
			if n is CharacterBody3D:
				return n as Node3D
		for n2: Node in found:
			if n2 is Node3D:
				return n2 as Node3D
	var spawned: Node = instantiate_scene(PLAYER_SCENE)
	if spawned is Node3D:
		return spawned as Node3D
	return null


func _get_method_sig(obj: Object, method_name: StringName) -> Dictionary:
	var empty_sig: Dictionary = {
		"found": false,
		"min_args": 0,
		"max_args": 0,
		"args": [],
		"is_vararg": false,
	}
	if obj == null or not is_instance_valid(obj):
		return empty_sig
	var mstr: String = String(method_name)
	var mlist: Array[Dictionary] = obj.get_method_list()
	for m: Dictionary in mlist:
		if str(m.get("name", "")) == mstr:
			var args_var: Variant = m.get("args", [])
			var defaults_var: Variant = m.get("default_args", [])
			var flags: int = int(m.get("flags", 0))
			var args_arr: Array = args_var as Array if args_var is Array else []
			var def_count: int = (defaults_var as Array).size() if defaults_var is Array else 0
			return {
				"found": true,
				"min_args": maxi(0, args_arr.size() - def_count),
				"max_args": args_arr.size(),
				"args": args_arr,
				"is_vararg": (flags & METHOD_FLAG_VARARG) != 0,
			}
	if obj is Script:
		var scr: Script = obj as Script
		for sm: Dictionary in scr.get_script_method_list():
			var s_flags: int = int(sm.get("flags", 0))
			if str(sm.get("name", "")) == mstr and (s_flags & METHOD_FLAG_STATIC) != 0:
				var s_args_var: Variant = sm.get("args", [])
				var s_def_var: Variant = sm.get("default_args", [])
				var s_args_arr: Array = s_args_var as Array if s_args_var is Array else []
				var s_def_count: int = (s_def_var as Array).size() if s_def_var is Array else 0
				return {
					"found": true,
					"min_args": maxi(0, s_args_arr.size() - s_def_count),
					"max_args": s_args_arr.size(),
					"args": s_args_arr,
					"is_vararg": (s_flags & METHOD_FLAG_VARARG) != 0,
				}
	return empty_sig


func _is_arg_type_compatible(val: Variant, arg_meta: Dictionary) -> bool:
	var expected_type: int = int(arg_meta.get("type", TYPE_NIL))
	if expected_type == TYPE_NIL:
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


func _call_typed_method(
	obj: Object,
	method_name: StringName,
	args: Array = [],
	allow_truncate: bool = true
) -> Dictionary:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method_name):
		return {"called": false, "result": null}
	var sig: Dictionary = _get_method_sig(obj, method_name)
	if not bool(sig["found"]):
		if args.is_empty():
			return {"called": true, "result": obj.callv(method_name, [])}
		return {"called": false, "result": null}
	var min_args: int = int(sig["min_args"])
	var max_args: int = int(sig["max_args"])
	var is_vararg: bool = bool(sig["is_vararg"])
	var param_metas: Array = sig["args"] as Array
	if args.size() < min_args:
		return {"called": false, "result": null}
	if not is_vararg and args.size() > max_args and not allow_truncate:
		return {"called": false, "result": null}
	var call_args: Array = args
	if not is_vararg and args.size() > max_args:
		call_args = args.slice(0, max_args)
	for i: int in range(call_args.size()):
		if i < param_metas.size() and param_metas[i] is Dictionary:
			if not _is_arg_type_compatible(call_args[i], param_metas[i] as Dictionary):
				return {"called": false, "result": null}
	return {"called": true, "result": obj.callv(method_name, call_args)}


func _call_first_typed_method(
	obj: Object,
	method_names: Array[String],
	args: Array = [],
	allow_truncate: bool = true
) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"found": false, "method": &"", "result": null}
	for mname: String in method_names:
		var sn: StringName = StringName(mname)
		var res: Dictionary = _call_typed_method(obj, sn, args, allow_truncate)
		if bool(res["called"]):
			return {"found": true, "method": sn, "result": res["result"]}
	return {"found": false, "method": &"", "result": null}


func _invoke_interact(interactable: Object, actor: Node = null) -> Dictionary:
	var result: Dictionary = {
		"found": false,
		"accepted": false,
		"raw": null,
	}
	var candidates: Array[String] = [
		"interact",
		"try_enter",
		"try_open",
		"try_interact",
		"activate",
		"trigger_geyser",
		"trigger",
		"use",
	]
	var call_res: Dictionary = _call_first_typed_method(interactable, candidates, [actor], true)
	if not bool(call_res["found"]):
		call_res = _call_first_typed_method(interactable, candidates, [], false)
	if not bool(call_res["found"]):
		return result
	result["found"] = true
	var ret: Variant = call_res["result"]
	result["raw"] = ret
	if typeof(ret) == TYPE_BOOL:
		result["accepted"] = bool(ret)
	elif ret != null:
		result["accepted"] = true
	return result


func _start_and_complete_callbox(callbox: Node, actor: Node = null) -> bool:
	if callbox == null or not is_instance_valid(callbox):
		return false
	var start_candidates: Array[String] = [
		"begin_channel",
		"start_channel",
		"start_hack",
		"begin_hack",
		"interact",
		"try_hack",
	]
	var start_res: Dictionary = _call_first_typed_method(callbox, start_candidates, [actor], true)
	if not bool(start_res["found"]):
		start_res = _call_first_typed_method(callbox, start_candidates, [], false)
	if bool(start_res["found"]):
		var start_ret: Variant = start_res["result"]
		if typeof(start_ret) == TYPE_BOOL and not bool(start_ret):
			return false
		_simulate_node_time(callbox, 2.7, 0.1)
		return true

	var complete_candidates: Array[String] = ["complete_hack", "complete_channel", "wipe_heat"]
	var comp_res: Dictionary = _call_first_typed_method(callbox, complete_candidates, [actor], true)
	if not bool(comp_res["found"]):
		comp_res = _call_first_typed_method(callbox, complete_candidates, [], false)
	if bool(comp_res["found"]):
		var cret: Variant = comp_res["result"]
		if typeof(cret) == TYPE_BOOL:
			return bool(cret)
		return true
	return false


func _is_callbox_on_cooldown(callbox: Node) -> bool:
	var cd_flag: Variant = _get_first_property(callbox, ["is_on_cooldown", "on_cooldown"], null)
	if typeof(cd_flag) == TYPE_BOOL:
		return bool(cd_flag)
	var cd_meth: StringName = _find_first_method(callbox, ["is_on_cooldown", "is_cooling_down"])
	if cd_meth != &"":
		return bool(callbox.call(cd_meth))
	var cd_rem: float = _get_callbox_cooldown_remaining(callbox)
	return cd_rem > 0.0


func _get_callbox_cooldown_remaining(callbox: Node) -> float:
	var cd_meth: StringName = _find_first_method(callbox, ["get_cooldown_remaining", "get_cooldown_timer"])
	if cd_meth != &"":
		var raw_m: Variant = callbox.call(cd_meth)
		return float(raw_m)
	var raw_p: Variant = _get_first_property(callbox, ["cooldown_remaining", "cooldown_timer", "_cooldown_timer", "_cooldown_remaining"], -1.0)
	return float(raw_p)


func _read_callbox_channel_progress(callbox: Node) -> Variant:
	var prog_p: Variant = _get_first_property(
		callbox,
		["channel_progress", "hack_progress", "_channel_elapsed", "_channel_progress"],
		null
	)
	if prog_p != null:
		return prog_p
	var prog_m: Dictionary = _call_first_typed_method(
		callbox,
		["get_channel_progress", "get_hack_progress"],
		[],
		false
	)
	if bool(prog_m["found"]) and prog_m["result"] != null:
		return prog_m["result"]
	return null


func _compute_world_aabb(root: Node3D) -> Dictionary:
	var has_any: bool = false
	var combined: AABB = AABB()
	var mesh_count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var local_aabb: AABB = mi.mesh.get_aabb()
				var world_aabb: AABB = mi.global_transform * local_aabb
				if world_aabb.position.is_finite() and world_aabb.size.is_finite():
					if not has_any:
						combined = world_aabb
						has_any = true
					else:
						combined = combined.merge(world_aabb)
					mesh_count += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return {
		"valid": has_any,
		"aabb": combined,
		"mesh_count": mesh_count,
	}


func _query_rf_blocked(cd: Node, world_pos: Vector3) -> Dictionary:
	var out: Dictionary = {"found": false, "value": false}
	if cd == null or not is_instance_valid(cd):
		return out
	var candidates: Array[String] = [
		"is_rf_blocked",
		"is_position_rf_blocked",
		"is_position_in_steam_tunnel",
		"is_in_steam_tunnel",
		"is_in_steam_tunnels",
		"is_subterranean",
	]
	# Prefer spatial 1-arg Vector3 signature (handles defaulted pos: Vector3 = Vector3.ZERO!)
	var call_res: Dictionary = _call_first_typed_method(cd, candidates, [world_pos], false)
	if not bool(call_res["found"]):
		call_res = _call_first_typed_method(cd, candidates, [], false)
	if bool(call_res["found"]):
		out["found"] = true
		out["value"] = bool(call_res["result"])
	return out


func _query_cryo_fog(cd: Node, fountain_node: Node, world_pos: Vector3) -> Dictionary:
	var out: Dictionary = {"found": false, "value": false}
	var targets: Array[Node] = []
	if cd != null and is_instance_valid(cd):
		targets.append(cd)
	if fountain_node != null and is_instance_valid(fountain_node):
		targets.append(fountain_node)
	var candidates: Array[String] = [
		"is_position_in_cryo_fog",
		"is_in_cryo_fog_at",
		"is_in_cryo_fog",
		"check_cryo_fog",
		"contains_cryo_fog_point",
	]
	for t: Node in targets:
		# Exact 1-arg Vector3/Variant check (max_args >= 1, min_args <= 1): catches default-arg spatial predicates!
		var call_res: Dictionary = _call_first_typed_method(t, candidates, [world_pos], false)
		if bool(call_res["found"]):
			out["found"] = true
			out["value"] = bool(call_res["result"])
			return out
	return out


func _set_director_player_context(cd: Node, gs: Node, world_pos: Vector3, in_tunnel: bool, in_fog: bool) -> void:
	if gs != null:
		if _has_property(gs, "player_position"):
			gs.set(&"player_position", world_pos)
		if _has_property(gs, "is_in_steam_tunnels"):
			gs.set(&"is_in_steam_tunnels", in_tunnel)
		if _has_property(gs, "is_in_cryo_fog"):
			gs.set(&"is_in_cryo_fog", in_fog)
	if cd != null:
		_call_first_typed_method(cd, ["set_player_position", "update_player_position", "set_tracked_position"], [world_pos], false)
		_call_first_typed_method(cd, ["set_player_in_los", "set_los_state"], [false], false)
		_set_first_property(cd, ["player_in_los", "has_los", "_player_in_los"], false)


func _read_panopticon_lock(eye: Node, gs: Node) -> float:
	if eye != null and is_instance_valid(eye):
		var m: StringName = _find_first_method(eye, ["get_lock_progress", "get_optical_lock_progress"])
		if m != &"":
			return float(eye.call(m))
		var p: Variant = _get_first_property(eye, ["lock_progress", "optical_lock_progress", "_lock_progress"], null)
		if p != null:
			return float(p)
	if gs != null and _has_property(gs, "panopticon_lock_progress"):
		return float(gs.get(&"panopticon_lock_progress"))
	return NAN


func _is_panopticon_stunned(eye: Node) -> Dictionary:
	var out: Dictionary = {"found": false, "stunned": false, "remaining": 0.0}
	if eye == null or not is_instance_valid(eye):
		return out
	var m_stun: StringName = _find_first_method(eye, ["is_stunned", "is_eye_stunned"])
	if m_stun != &"":
		out["found"] = true
		out["stunned"] = bool(eye.call(m_stun))
	else:
		var p_stun: Variant = _get_first_property(eye, ["is_stunned", "stunned", "_is_stunned"], null)
		if typeof(p_stun) == TYPE_BOOL:
			out["found"] = true
			out["stunned"] = bool(p_stun)

	var m_rem: StringName = _find_first_method(eye, ["get_stun_remaining", "get_stun_timer"])
	if m_rem != &"":
		out["found"] = true
		out["remaining"] = float(eye.call(m_rem))
	else:
		var p_rem: Variant = _get_first_property(eye, ["stun_remaining", "stun_timer", "_stun_timer", "_stun_remaining"], null)
		if p_rem != null:
			out["found"] = true
			out["remaining"] = float(p_rem)
	return out


func _bind_panopticon_target(eye: Node, target_node: Node3D) -> void:
	if eye == null or target_node == null:
		return
	if not target_node.is_in_group(&"player"):
		target_node.add_to_group(&"player")
	_call_first_typed_method(eye, ["set_target", "set_player", "set_target_node", "bind_player"], [target_node], false)
	_set_first_property(eye, ["target", "target_node", "player", "target_player", "_player"], target_node)


func _aim_panopticon_at(eye: Node, world_target: Vector3) -> void:
	if eye == null or not is_instance_valid(eye):
		return
	var deg: float = rad_to_deg(atan2(world_target.x, world_target.z))
	var aimed: Dictionary = _call_first_typed_method(eye, ["aim_at", "look_at_target", "set_aim_target"], [world_target], false)
	if not bool(aimed["found"]):
		aimed = _call_first_typed_method(eye, ["set_sweep_angle_deg"], [deg], false)
	if not bool(aimed["found"]) and eye is Node3D:
		var eye3: Node3D = eye as Node3D
		if eye3.global_position.distance_to(world_target) > 0.1:
			eye3.look_at(world_target, Vector3.UP)
	# Align sweep yaw angle properties if controller computes cone from azimuth
	var yaw_rad: float = atan2(world_target.x, world_target.z)
	_set_first_property(eye, ["sweep_angle_rad", "current_yaw_rad"], yaw_rad)
	_set_first_property(eye, ["sweep_angle_deg", "current_yaw_deg"], rad_to_deg(yaw_rad))


func _damage_entity(entity: Object, amount: float, damage_type: StringName = &"kinetic") -> bool:
	if entity == null or not is_instance_valid(entity):
		return false
	var candidates: Array[String] = ["take_damage", "apply_damage", "damage", "hit"]
	var is_emp_flag: bool = (damage_type == &"emp")
	if bool(_call_first_typed_method(entity, candidates, [amount, damage_type], false)["found"]):
		return true
	if bool(_call_first_typed_method(entity, candidates, [amount, Vector3.ZERO, is_emp_flag], false)["found"]):
		return true
	if bool(_call_first_typed_method(entity, candidates, [amount, Vector3.ZERO, damage_type], false)["found"]):
		return true
	if bool(_call_first_typed_method(entity, candidates, [amount, Vector3.ZERO], false)["found"]):
		return true
	if bool(_call_first_typed_method(entity, candidates, [amount, is_emp_flag], false)["found"]):
		return true
	return bool(_call_first_typed_method(entity, candidates, [amount], false)["found"])


func _read_entity_hp(entity: Object) -> Dictionary:
	var out: Dictionary = {"found": false, "hp": NAN}
	if entity == null or not is_instance_valid(entity):
		return out
	var m: StringName = _find_first_method(entity, ["get_hp", "get_health", "get_current_hp"])
	if m != &"":
		out["found"] = true
		out["hp"] = float(entity.call(m))
		return out
	var p: Variant = _get_first_property(entity, ["hp", "current_hp", "health", "hull_hp"], null)
	if p != null:
		out["found"] = true
		out["hp"] = float(p)
	return out


# =============================================================================
# F07 — -12m Underground Steam Tunnel Network (6 Tests)
# =============================================================================

func _test_f07_locked_hatches_reject_unauthorized_entry() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(gs, "GameState autoload must exist") or not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return

	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist to verify locked Steam Tunnel hatches"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var player: Node3D = _get_or_spawn_player(world)
	if not assert_not_null(player, "Player must exist to probe locked hatch rejection"):
		_restore_global_state(snap)
		return

	var cap_prompt: Dictionary = capture_signal(eb, &"interaction_prompt_changed")

	var locked_specs: Array[Dictionary] = [
		{"id": "HATCH_LWSN", "pos": Vector3(-225.0, 0.0, -40.0)},
		{"id": "HATCH_ANVIL", "pos": Vector3(-45.0, -12.0, 45.0)},
	]

	for spec: Dictionary in locked_specs:
		var hid: String = str(spec["id"])
		var hpos: Vector3 = spec["pos"] as Vector3
		var hatch: Node3D = _find_hatch_node(world, hid, hpos, 10.0)
		if not assert_not_null(hatch, "Locked hatch %s must exist near %s" % [hid, str(hpos)]):
			continue

		var start_pos: Vector3 = hatch.global_position + Vector3(1.5, 0.2, 0.0)
		player.global_position = start_pos
		await step_physics(1)

		var res: Dictionary = _invoke_interact(hatch, player)
		if not assert_true(bool(res["found"]), "Locked hatch %s must expose an interaction method (interact/try_enter)" % hid):
			continue
		assert_false(bool(res["accepted"]), "Locked hatch %s must reject unauthorized entry in fresh Campaign" % hid)
		assert_lt(
			player.global_position.distance_to(start_pos),
			3.0,
			"Player must not teleport through locked hatch %s" % hid
		)
		var locked_flag: Variant = _get_first_property(hatch, ["is_locked", "locked"], null)
		if typeof(locked_flag) == TYPE_BOOL:
			assert_true(bool(locked_flag), "Hatch %s must report locked=true before campaign unlock" % hid)

	_disconnect_capture(cap_prompt)
	_restore_global_state(snap)


func _test_f07_tunnel_y_minus_12m_elevation_and_vault_clearance_bounds() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist to verify -12m Steam Tunnel geometry"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	# Verify Junction 4B hub node/marker near (0, -12, +185)
	var hub_candidates: Array[Node] = _collect_unique_nodes(world, ["Junction4B", "Junction_4B", "Junction", "Safehouse"])
	var found_hub: Node3D = null
	var best_hub_dist: float = 99999.0
	for cand: Node in hub_candidates:
		if cand is Node3D:
			var c3: Node3D = cand as Node3D
			var dist: float = c3.global_position.distance_to(POS_JUNCTION_4B)
			if dist < best_hub_dist:
				best_hub_dist = dist
				found_hub = c3
	assert_not_null(found_hub, "Junction 4B Safehouse node must exist in MainWorld")
	if found_hub != null:
		assert_le(best_hub_dist, 5.0, "Junction 4B hub must be within 5.0m of (0, -12, +185)")

	# Downward floor ray at Junction 4B (mask WORLD_STATIC 0x01)
	var floor_hit: Dictionary = _raycast_3d(Vector3(0.0, -9.5, 185.0), Vector3(0.0, -15.0, 185.0), LAYER_WORLD_STATIC)
	if not assert_false(floor_hit.is_empty(), "Steam Tunnel floor collider must exist beneath Junction 4B (0, -12, +185)"):
		_restore_global_state(snap)
		return

	var floor_pos: Vector3 = floor_hit["position"] as Vector3
	assert_in_range(floor_pos.y, -12.5, -11.5, "Steam Tunnel floor elevation must be Y = -12.0m +- 0.5m")

	# Upward ceiling clearance ray (>= 2.8m; canonical 3.4m vault)
	var ceil_origin: Vector3 = Vector3(0.0, floor_pos.y + 0.5, 185.0)
	var ceil_hit: Dictionary = _raycast_3d(ceil_origin, Vector3(0.0, floor_pos.y + 10.0, 185.0), LAYER_WORLD_STATIC)
	assert_false(ceil_hit.is_empty(), "Steam Tunnel must have a vaulted WORLD_STATIC ceiling above Junction 4B")
	if not ceil_hit.is_empty():
		var ceil_pos: Vector3 = ceil_hit["position"] as Vector3
		var clearance_h: float = ceil_pos.y - floor_pos.y
		assert_ge(clearance_h, 2.8, "Steam Tunnel vertical clearance must be >= 2.8m (target 3.4m)")

	# Lateral width clearance rays (+X / -X at Y = floor + 1.5m; >= 3.0m, target 3.6m)
	var mid_origin: Vector3 = Vector3(0.0, floor_pos.y + 1.5, 185.0)
	var left_hit: Dictionary = _raycast_3d(mid_origin, mid_origin + Vector3(-12.0, 0.0, 0.0), LAYER_WORLD_STATIC)
	var right_hit: Dictionary = _raycast_3d(mid_origin, mid_origin + Vector3(12.0, 0.0, 0.0), LAYER_WORLD_STATIC)
	var left_clear: float = 12.0 if left_hit.is_empty() else absf((left_hit["position"] as Vector3).x - mid_origin.x)
	var right_clear: float = 12.0 if right_hit.is_empty() else absf((right_hit["position"] as Vector3).x - mid_origin.x)
	var total_width: float = left_clear + right_clear
	assert_ge(total_width, 3.0, "Steam Tunnel corridor horizontal clearance must be >= 3.0m (target 3.6m)")

	_restore_global_state(snap)


func _test_f07_all_6_canonical_hatches_coordinates_and_unlock_states() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist to verify all 6 canonical Steam Tunnel hatches"):
		_restore_global_state(snap)
		return
	await step_frames(2)

	var hatch_specs: Array[Dictionary] = [
		{"id": "HATCH_BHEE", "pos": Vector3(135.0, 0.0, -145.0), "locked": false},
		{"id": "HATCH_STEW", "pos": Vector3(80.0, 0.0, 205.0), "locked": false},
		{"id": "HATCH_KNOY", "pos": Vector3(215.0, 0.0, -135.0), "locked": false},
		{"id": "HATCH_WALC", "pos": Vector3(95.0, 0.0, 70.0), "locked": false},
		{"id": "HATCH_LWSN", "pos": Vector3(-225.0, 0.0, -40.0), "locked": true},
		{"id": "HATCH_ANVIL", "pos": Vector3(-45.0, -12.0, 45.0), "locked": true},
	]

	var matched_ids: Dictionary = {}
	for spec: Dictionary in hatch_specs:
		var hid: String = str(spec["id"])
		var expected_pos: Vector3 = spec["pos"] as Vector3
		var expected_locked: bool = bool(spec["locked"])
		var hatch: Node3D = _find_hatch_node(world, hid, expected_pos, 10.0)
		if not assert_not_null(hatch, "Canonical hatch %s must exist in MainWorld" % hid):
			continue
		matched_ids[hatch.get_instance_id()] = hid
		var dist: float = hatch.global_position.distance_to(expected_pos)
		assert_le(dist, 5.0, "Hatch %s must sit within 5.0m of canonical coord %s" % [hid, str(expected_pos)])

		var locked_prop: Variant = _get_first_property(hatch, ["is_locked", "locked"], null)
		if typeof(locked_prop) == TYPE_BOOL:
			assert_eq(bool(locked_prop), expected_locked, "Hatch %s initial lock state in fresh Campaign must be %s" % [hid, str(expected_locked)])
		else:
			var lock_m: StringName = _find_first_method(hatch, ["is_locked", "get_is_locked"])
			if lock_m != &"":
				assert_eq(bool(hatch.call(lock_m)), expected_locked, "Hatch %s initial lock method must return %s" % [hid, str(expected_locked)])
			else:
				fail("Hatch %s must expose is_locked/locked state" % hid)

	assert_eq(matched_ids.size(), 6, "All 6 canonical Steam Tunnel hatches must be distinct Node3D instances")
	if gs.has_method(&"get_mission_flag"):
		assert_false(bool(gs.call(&"get_mission_flag", "hatch_lwsn_unlocked", true)), "hatch_lwsn_unlocked must start false")
		assert_false(bool(gs.call(&"get_mission_flag", "hatch_anvil_unlocked", true)), "hatch_anvil_unlocked must start false")

	_restore_global_state(snap)


func _test_f07_rf_blocking_boundary_surface_vs_subterranean() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var eye_res: Resource = load_res(PANOPTICON_CONTROLLER_SCRIPT)
	assert_not_null(eye_res, "PanopticonEyeController.gd must exist to enforce subterranean RF/optical isolation")

	var surface_probe: Dictionary = _query_rf_blocked(cd, POS_SURFACE_ABOVE_4B)
	if not assert_true(bool(surface_probe["found"]), "CampusDirector must expose RF/tunnel shelter predicate (e.g. is_rf_blocked / is_position_in_steam_tunnel)"):
		_restore_global_state(snap)
		return

	var tunnel_probe: Dictionary = _query_rf_blocked(cd, POS_JUNCTION_4B)
	var curb_probe: Dictionary = _query_rf_blocked(cd, Vector3(0.0, -0.5, 185.0))
	var deep_probe: Dictionary = _query_rf_blocked(cd, Vector3(0.0, -11.0, 185.0))

	assert_false(bool(surface_probe["value"]), "Surface Y=0.0m above Junction 4B must NOT be RF-blocked")
	assert_false(bool(curb_probe["value"]), "Surface curb Y=-0.5m must NOT be RF-blocked")
	assert_true(bool(tunnel_probe["value"]), "Subterranean Junction 4B Y=-12.0m MUST be RF-blocked")
	assert_true(bool(deep_probe["value"]), "Subterranean tunnel interior Y=-11.0m MUST be RF-blocked")

	_restore_global_state(snap)


func _test_f07_heat_decay_2_5x_multiplier_and_5star_tunnel_break() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	# 1. Measure surface out-of-LOS decay over 3.0s at 1-star (150.0)
	_set_heat_exact(cd, gs, 150.0)
	_set_director_player_context(cd, gs, POS_MEMORIAL_MALL_CENTER, false, false)
	var stepped_surf: bool = _simulate_node_time(cd, 3.0, 0.1)
	assert_true(stepped_surf, "CampusDirector must implement active simulation stepping for Heat decay")
	var heat_after_surf: float = _get_heat_score(cd, gs)
	var surface_drop: float = 150.0 - heat_after_surf
	if not assert_gt(surface_drop, 0.5, "1-star surface Heat must passively decay out-of-LOS over 3.0s"):
		_restore_global_state(snap)
		return

	# 2. Measure subterranean Steam Tunnel decay over 3.0s at 1-star (150.0)
	_set_heat_exact(cd, gs, 150.0)
	_set_director_player_context(cd, gs, POS_JUNCTION_4B, true, false)
	_simulate_node_time(cd, 3.0, 0.1)
	var heat_after_tunnel: float = _get_heat_score(cd, gs)
	var tunnel_drop: float = 150.0 - heat_after_tunnel
	assert_gt(tunnel_drop, surface_drop, "Steam Tunnel Heat decay must exceed surface decay")
	var ratio: float = tunnel_drop / maxf(surface_drop, 0.001)
	assert_in_range(ratio, 2.0, 3.2, "Steam Tunnel Heat decay multiplier must be ~2.5x surface rate ([2.0, 3.2])")

	# 3. Verify Steam Tunnel breaks 5-star passive decay lock
	_set_heat_exact(cd, gs, 940.0)
	assert_eq(_get_heat_stars(cd, gs), 5, "940.0 Heat must register as 5-star")
	_set_director_player_context(cd, gs, POS_JUNCTION_4B, true, false)
	_simulate_node_time(cd, 3.0, 0.1)
	var heat_after_5s_tunnel: float = _get_heat_score(cd, gs)
	assert_lt(heat_after_5s_tunnel, 940.0, "5-star Heat MUST decay inside -12m Steam Tunnels (breaking surface lock)")

	_restore_global_state(snap)


func _test_f07_tunnel_surface_transition_no_void_fall() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist for Steam Tunnel transition test"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var hatch_bhee: Node3D = _find_hatch_node(world, "HATCH_BHEE", Vector3(135.0, 0.0, -145.0), 10.0)
	if not assert_not_null(hatch_bhee, "Unlocked HATCH_BHEE must exist near (+135, 0, -145)"):
		_restore_global_state(snap)
		return

	var player: Node3D = _get_or_spawn_player(world)
	if not assert_not_null(player, "Player must exist for hatch transition"):
		_restore_global_state(snap)
		return

	player.global_position = hatch_bhee.global_position + Vector3(0.0, 0.25, 1.0)
	await step_physics(2)

	var enter_res: Dictionary = _invoke_interact(hatch_bhee, player)
	if not assert_true(bool(enter_res["found"]), "HATCH_BHEE must expose interact/try_enter method"):
		_restore_global_state(snap)
		return
	assert_true(bool(enter_res["accepted"]), "Unlocked HATCH_BHEE must allow entry into Steam Tunnels")

	await step_physics(30)
	if not assert_true(is_instance_valid(player), "Player must remain valid after 30 Jolt physics ticks in tunnel"):
		_restore_global_state(snap)
		return
	assert_true(player.global_position.is_finite(), "Player position in Steam Tunnel must be finite")
	assert_gt(player.global_position.y, -20.0, "Player must NEVER fall into void (Y < -20.0m) in Steam Tunnels")
	assert_in_range(player.global_position.y, -13.0, -10.5, "Player must rest cleanly on -12m tunnel Jolt floor")

	# Exit back to surface via subterranean return hatch or hatch exit API
	var exit_call: Dictionary = _call_first_typed_method(hatch_bhee, ["exit_tunnel", "return_to_surface"], [player], true)
	if not bool(exit_call["found"]):
		exit_call = _call_first_typed_method(hatch_bhee, ["exit_tunnel", "return_to_surface"], [], false)
	if not bool(exit_call["found"]):
		var return_hatch: Node3D = _find_hatch_node(world, "HATCH_BHEE", Vector3(135.0, -12.0, -145.0), 12.0)
		if return_hatch != null:
			_invoke_interact(return_hatch, player)
		else:
			_invoke_interact(hatch_bhee, player)

	await step_physics(30)
	assert_true(player.global_position.is_finite(), "Player position after exiting to surface must be finite")
	assert_in_range(player.global_position.y, -0.5, 2.5, "Player must rest cleanly on surface ground after exiting tunnel")

	_restore_global_state(snap)


# =============================================================================
# F08 — Bell Tower Panopticon Gaze & Curse Protocol (6 Tests)
# =============================================================================

func _test_f08_under_arch_curse_instant_5star_1000_and_knockback() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if (
		not assert_not_null(cd, "CampusDirector autoload must exist")
		or not assert_not_null(gs, "GameState autoload must exist")
		or not assert_not_null(eb, "EventBus autoload must exist")
	):
		_restore_global_state(snap)
		return

	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	_set_heat_exact(cd, gs, 0.0)

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist for Bell Tower Curse test"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var eye_nodes: Array[Node] = _collect_unique_nodes(world, ["PanopticonEyeController", "PanopticonEye", "Panopticon"])
	assert_gt(float(eye_nodes.size()), 0.0, "MainWorld must contain an active PanopticonEyeController")

	var player: Node3D = _get_or_spawn_player(world)
	if not assert_not_null(player, "Player must exist for under-arch Curse Protocol test"):
		_restore_global_state(snap)
		return

	var cap_heat: Dictionary = capture_signal(eb, &"heat_level_changed")

	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.5, 0.0)
	_set_director_player_context(cd, gs, player.global_position, false, false)

	var max_speed: float = 0.0
	var max_horiz_disp: float = 0.0
	for _i: int in range(15):
		await step_physics(1)
		if not is_instance_valid(player):
			break
		if player is CharacterBody3D:
			var vel_len: float = (player as CharacterBody3D).velocity.length()
			if vel_len > max_speed:
				max_speed = vel_len
		var h_disp: float = Vector2(player.global_position.x, player.global_position.z).length()
		if h_disp > max_horiz_disp:
			max_horiz_disp = h_disp

	assert_approx(_get_heat_score(cd, gs), 1000.0, 0.5, "Walking under Bell Tower arches must trigger instant heat_score == 1000.0")
	assert_eq(_get_heat_stars(cd, gs), 5, "Bell Tower Curse must escalate immediately to 5 stars")
	assert_ge(float(int(cap_heat.get("count", 0))), 1.0, "EventBus.heat_level_changed must emit on Bell Tower Curse")
	var last_args_raw: Variant = cap_heat.get("last_args", [])
	if last_args_raw is Array and (last_args_raw as Array).size() >= 2:
		var last_arr: Array = last_args_raw as Array
		assert_eq(int(last_arr[0]), 5, "Emitted heat_level_changed stars must be 5")
		assert_approx(float(last_arr[1]), 1000.0, 0.5, "Emitted heat_level_changed score must be 1000.0")

	assert_true(
		max_speed > 1.0 or max_horiz_disp > 0.5,
		"Bell Tower Curse must apply 132 dB outward sonic knockback impulse (max_speed=%.2f, disp=%.2f)" % [max_speed, max_horiz_disp]
	)

	_disconnect_capture(cap_heat)
	_restore_global_state(snap)


func _test_f08_curse_clearable_no_softlock_via_callbox_fog_tunnel() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	# Escape A: Blue-Light Callbox (-3 stars)
	cd.call(&"trigger_curse_protocol", POS_BELL_TOWER)
	assert_approx(_get_heat_score(cd, gs), 1000.0, 0.5, "Curse must start at 1000.0 Heat")
	assert_eq(_get_heat_stars(cd, gs), 5, "Curse must start at 5 stars")

	var callbox: Node = instantiate_scene(CALLBOX_SCENE)
	if assert_not_null(callbox, "BlueLightCallbox.tscn must exist to verify Curse escape A"):
		await step_frames(1)
		var hacked: bool = _start_and_complete_callbox(callbox)
		assert_true(hacked, "BlueLightCallbox must accept and complete 2.5s hack under 5-star Curse")
		assert_le(float(_get_heat_stars(cd, gs)), 2.0, "Blue-Light Callbox must drop 5-star Curse to <= 2 stars")
		assert_lt(_get_heat_score(cd, gs), 620.0, "Blue-Light Callbox must reduce Heat strictly below 4-star threshold (620.0)")

	# Escape B: Engineering Fountain 55m Cryo-Fog
	cd.call(&"trigger_curse_protocol", POS_BELL_TOWER)
	_set_director_player_context(cd, gs, Vector3(35.0, 1.0, -175.0), false, true)
	_simulate_node_time(cd, 5.0, 0.1)
	assert_lt(_get_heat_score(cd, gs), 1000.0, "Engineering Fountain Cryo-Fog must break 5-star Curse lock and decay Heat")

	# Escape C: -12m Steam Tunnels
	cd.call(&"trigger_curse_protocol", POS_BELL_TOWER)
	_set_director_player_context(cd, gs, POS_JUNCTION_4B, true, false)
	_simulate_node_time(cd, 5.0, 0.1)
	assert_lt(_get_heat_score(cd, gs), 1000.0, "-12m Steam Tunnels must break 5-star Curse lock and decay Heat")

	_restore_global_state(snap)


func _test_f08_m06_descend_into_nexus_disables_curse_protocol() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	if (
		not assert_not_null(cd, "CampusDirector autoload must exist")
		or not assert_not_null(gs, "GameState autoload must exist")
		or not assert_not_null(mm, "MissionManager autoload must exist")
	):
		_restore_global_state(snap)
		return

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist for M06 Nexus Curse-disable verification"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var eye_nodes: Array[Node] = _collect_unique_nodes(world, ["PanopticonEyeController", "PanopticonEye", "Panopticon"])
	assert_gt(float(eye_nodes.size()), 0.0, "MainWorld must mount PanopticonEyeController")

	var player: Node3D = _get_or_spawn_player(world)
	if not assert_not_null(player, "Player must exist for M06 under-arch entry check"):
		_restore_global_state(snap)
		return

	# Part 1: M06_under_the_bell_tower step DESCEND_INTO_NEXUS (index 2)
	# Satisfy M01-M05 prerequisites so F08 and F18 sequential gating remain mutually satisfiable.
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	var prereq_missions: Array[StringName] = [
		&"M01_dead_week_wakeup",
		&"M02_grand_theft_boilermaker",
		&"M03_silent_study_walc",
		&"M04_midnight_fountain_run",
		&"M05_zero_day_lawson",
	]
	if assert_true(gs.has_method(&"mark_mission_completed"), "GameState must expose mark_mission_completed for M06 prerequisite setup"):
		for mid: StringName in prereq_missions:
			gs.call(&"mark_mission_completed", mid)
	assert_true(bool(mm.call(&"start_mission", &"M06_under_the_bell_tower")), "MissionManager must start M06_under_the_bell_tower after M01-M05 complete")
	mm.call(&"advance_objective", 2, "DESCEND_INTO_NEXUS", POS_BELL_TOWER)
	_set_heat_exact(cd, gs, 0.0)

	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.5, 0.0)
	_set_director_player_context(cd, gs, player.global_position, false, false)
	await step_physics(15)

	assert_lt(float(_get_heat_stars(cd, gs)), 5.0, "Bell Tower Curse MUST NOT trigger 5-star during M06 DESCEND_INTO_NEXUS")
	assert_lt(_get_heat_score(cd, gs), 880.0, "Heat must stay below 5-star during M06 DESCEND_INTO_NEXUS")
	assert_lt(
		Vector2(player.global_position.x, player.global_position.z).length(),
		3.0,
		"Player must NOT be knocked back out of Bell Tower arch during M06 DESCEND_INTO_NEXUS"
	)

	# Part 2: Ending A (Hard Reset / Ever Free) post-game disables Curse
	assert_true(bool(mm.call(&"trigger_ending", &"ending_a_hard_reset")), "MissionManager must trigger Ending A")
	_set_heat_exact(cd, gs, 0.0)
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.5, 0.0)
	await step_physics(15)

	assert_eq(_get_heat_stars(cd, gs), 0, "Bell Tower Curse must remain disabled in Ending A post-game")
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.5, "Heat must remain 0.0 under arches after Ending A")
	if gs.has_method(&"get_mission_flag"):
		assert_true(bool(gs.call(&"get_mission_flag", "curse_disabled", false)), "Ending A must set mission_flags['curse_disabled'] = true")

	_restore_global_state(snap)


func _test_f08_panopticon_los_occluded_by_buildings_and_cryo_fog() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if (
		not assert_not_null(cd, "CampusDirector autoload must exist")
		or not assert_not_null(gs, "GameState autoload must exist")
		or not assert_not_null(eb, "EventBus autoload must exist")
	):
		_restore_global_state(snap)
		return

	var eye_node: Node = _instantiate_script_node(PANOPTICON_CONTROLLER_SCRIPT)
	if not assert_not_null(eye_node, "PanopticonEyeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return
	if eye_node is Node3D:
		(eye_node as Node3D).global_position = POS_PANOPTICON_EYE

	var target_node: CharacterBody3D = CharacterBody3D.new()
	target_node.name = "Player"
	target_node.collision_layer = 0x02
	target_node.collision_mask = 0x1D
	var target_shape: CollisionShape3D = CollisionShape3D.new()
	var cap_shape: CapsuleShape3D = CapsuleShape3D.new()
	cap_shape.radius = 0.4
	cap_shape.height = 1.8
	target_shape.shape = cap_shape
	target_node.add_child(target_shape)
	get_test_sandbox().add_child(target_node)
	target_node.global_position = Vector3(0.0, 1.0, 40.0)
	_bind_panopticon_target(eye_node, target_node)

	# Place thick WORLD_STATIC occluder directly between (0, 52, 0) and (0, 1, 40)
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = LAYER_WORLD_STATIC
	wall.collision_mask = MASK_WORLD_STATIC
	var wall_cs: CollisionShape3D = CollisionShape3D.new()
	var wall_box: BoxShape3D = BoxShape3D.new()
	wall_box.size = Vector3(16.0, 30.0, 4.0)
	wall_cs.shape = wall_box
	wall.add_child(wall_cs)
	get_test_sandbox().add_child(wall)
	wall.global_position = Vector3(0.0, 26.0, 20.0)
	await step_physics(2)

	var cap_lock: Dictionary = capture_signal(eb, &"panopticon_lock_changed")
	_set_heat_exact(cd, gs, 0.0)
	_set_director_player_context(cd, gs, target_node.global_position, false, false)
	_aim_panopticon_at(eye_node, target_node.global_position)
	_simulate_node_time(eye_node, 3.0, 0.1)

	var occluded_lock: float = _read_panopticon_lock(eye_node, gs)
	assert_approx(occluded_lock, 0.0, 0.01, "WORLD_STATIC wall occlusion (mask 0x07) must keep Panopticon lock_progress at 0.0")

	# Remove wall -> unobstructed positive control at (0, 1, 40) must accumulate lock (prevents no-op false pass)
	wall.queue_free()
	await step_physics(2)
	for _u: int in range(15):
		_aim_panopticon_at(eye_node, target_node.global_position)
		_simulate_node_time(eye_node, 0.1, 0.1)
	var unoccluded_lock: float = _read_panopticon_lock(eye_node, gs)
	assert_gt(unoccluded_lock, 0.1, "Removing WORLD_STATIC wall blocker at 40m must allow Panopticon optical lock to build")

	# Reset lock and move target inside Engineering Fountain 55m Cryo-Fog:
	# (+35, 1, -125) is 50.0m from fountain center (< 55m fog) and 139.5m 3D slant from Eye (< 180m range)
	if cd.has_method(&"set_panopticon_lock"):
		cd.call(&"set_panopticon_lock", false, 0.0)
	_set_first_property(eye_node, ["lock_progress", "optical_lock_progress", "_lock_progress"], 0.0)
	target_node.global_position = Vector3(35.0, 1.0, -125.0)
	_set_director_player_context(cd, gs, target_node.global_position, false, true)
	for _f: int in range(30):
		_aim_panopticon_at(eye_node, target_node.global_position)
		_simulate_node_time(eye_node, 0.1, 0.1)

	var fog_lock: float = _read_panopticon_lock(eye_node, gs)
	assert_approx(fog_lock, 0.0, 0.01, "Engineering Fountain Cryo-Fog must keep Panopticon lock_progress at 0.0 even within 180m")

	_disconnect_capture(cap_lock)
	_restore_global_state(snap)


func _test_f08_panopticon_range_180m_and_2_2s_lock_threshold_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var eye_node: Node = _instantiate_script_node(PANOPTICON_CONTROLLER_SCRIPT)
	if not assert_not_null(eye_node, "PanopticonEyeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return
	if eye_node is Node3D:
		(eye_node as Node3D).global_position = POS_PANOPTICON_EYE

	var target_node: CharacterBody3D = CharacterBody3D.new()
	target_node.name = "Player"
	target_node.collision_layer = 0x02
	target_node.collision_mask = 0x1D
	var target_cs: CollisionShape3D = CollisionShape3D.new()
	var cap_shape: CapsuleShape3D = CapsuleShape3D.new()
	cap_shape.radius = 0.4
	cap_shape.height = 1.8
	target_cs.shape = cap_shape
	target_node.add_child(target_cs)
	get_test_sandbox().add_child(target_node)
	_bind_panopticon_target(eye_node, target_node)
	await step_physics(2)

	# 1. Outside 180m range (185m horizontal -> >192m slant)
	_set_heat_exact(cd, gs, 0.0)
	target_node.global_position = Vector3(0.0, 1.0, 185.0)
	_set_director_player_context(cd, gs, target_node.global_position, false, false)
	_aim_panopticon_at(eye_node, target_node.global_position)
	_simulate_node_time(eye_node, 3.0, 0.1)
	assert_approx(_read_panopticon_lock(eye_node, gs), 0.0, 0.01, "Target at 185m (>180m) must accumulate 0.0 Panopticon lock")

	# 2. Inside 180m unobstructed (50m) -> partial lock at 1.0s, full lock + Heat escalation at 2.5s
	_set_heat_exact(cd, gs, 0.0)
	target_node.global_position = Vector3(0.0, 1.0, 50.0)
	_set_director_player_context(cd, gs, target_node.global_position, false, false)
	for _a: int in range(10):
		_aim_panopticon_at(eye_node, target_node.global_position)
		_simulate_node_time(eye_node, 0.1, 0.1)
	var lock_1s: float = _read_panopticon_lock(eye_node, gs)
	assert_in_range(lock_1s, 0.20, 0.90, "Unobstructed target at 50m for 1.0s (<2.2s) must have partial lock in (0.20, 0.90)")

	for _b: int in range(15):
		_aim_panopticon_at(eye_node, target_node.global_position)
		_simulate_node_time(eye_node, 0.1, 0.1)
	var lock_2_5s: float = _read_panopticon_lock(eye_node, gs)
	assert_ge(lock_2_5s, 0.99, "Unobstructed target at 50m for 2.5s (>2.2s) must reach full optical lock (>= 1.0)")
	assert_ge(_get_heat_score(cd, gs), 20.0, "Full Panopticon lock (>2.2s) must escalate Heat at +90/s (>= +20 after 2.5s)")

	# 3. Sweep rate: 18 deg/s at 0-star vs 36 deg/s at 3-star+
	_set_heat_exact(cd, gs, 0.0)
	var rate_0: float = _probe_panopticon_sweep_deg_per_sec(eye_node)
	assert_in_range(rate_0, 15.0, 21.0, "Panopticon sweep speed at <3 stars must be ~18 deg/s ([15, 21])")

	_set_heat_exact(cd, gs, 450.0)
	var rate_3: float = _probe_panopticon_sweep_deg_per_sec(eye_node)
	assert_in_range(rate_3, 32.0, 40.0, "Panopticon sweep speed at >=3 stars must double to ~36 deg/s ([32, 40])")

	_restore_global_state(snap)


func _probe_panopticon_sweep_deg_per_sec(eye_node: Node) -> float:
	var rate_m: StringName = _find_first_method(eye_node, ["get_sweep_speed_deg", "get_current_sweep_speed_deg", "get_sweep_rate_deg"])
	if rate_m != &"":
		return float(eye_node.call(rate_m))
	var rate_p: Variant = _get_first_property(eye_node, ["current_sweep_speed_deg", "sweep_speed_deg"], null)
	if rate_p != null:
		return float(rate_p)
	if eye_node is Node3D:
		var e3: Node3D = eye_node as Node3D
		var yaw_before: float = e3.rotation_degrees.y
		_simulate_node_time(eye_node, 0.5, 0.05)
		var yaw_after: float = e3.rotation_degrees.y
		var diff: float = absf(wrapf(yaw_after - yaw_before, -180.0, 180.0))
		return diff / 0.5
	return 0.0


func _test_f08_four_resonance_couplers_45s_stun_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist for 4-coupler stun boundary test"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var eye_list: Array[Node] = _collect_unique_nodes(world, ["PanopticonEyeController", "PanopticonEye"])
	if not assert_gt(float(eye_list.size()), 0.0, "MainWorld must contain PanopticonEyeController"):
		_restore_global_state(snap)
		return
	var eye: Node = eye_list[0]

	var couplers: Array[Node] = _collect_unique_nodes(world, ["Coupler", "ResonanceCoupler", "ResonanceRelay"])
	var matched_couplers: Array[Node3D] = []
	var coupler_coords: Array[Vector3] = [
		Vector3(28.0, 0.0, 28.0),
		Vector3(-28.0, 0.0, 28.0),
		Vector3(28.0, 0.0, -28.0),
		Vector3(-28.0, 0.0, -28.0),
	]
	for coord: Vector3 in coupler_coords:
		var best: Node3D = null
		var best_d: float = 6.0
		for c: Node in couplers:
			if c is Node3D and not matched_couplers.has(c):
				var c3: Node3D = c as Node3D
				var d_xz: float = Vector2(c3.global_position.x - coord.x, c3.global_position.z - coord.z).length()
				if d_xz <= best_d:
					best_d = d_xz
					best = c3
		if best != null:
			matched_couplers.append(best)

	if not assert_eq(matched_couplers.size(), 4, "Bell Tower Plaza must have all 4 Ceramic Resonance Couplers near (+-28, 0, +-28)"):
		_restore_global_state(snap)
		return

	var init_state: Dictionary = _is_panopticon_stunned(eye)
	if not assert_true(bool(init_state["found"]), "PanopticonEyeController must expose stun state (is_stunned / stun_remaining)"):
		_restore_global_state(snap)
		return
	assert_false(bool(init_state["stunned"]), "Panopticon Eye must start active (not stunned)")

	# Destroy 3/4 couplers -> Eye MUST remain active
	for idx: int in range(3):
		var destroyed_ok: bool = _destroy_coupler(matched_couplers[idx], eye)
		assert_true(destroyed_ok, "Resonance coupler #%d must be destroyable" % (idx + 1))
	await step_frames(2)

	var after_3: Dictionary = _is_panopticon_stunned(eye)
	assert_false(bool(after_3["stunned"]), "Destroying only 3/4 resonance couplers must NOT stun the Panopticon Eye")

	# Destroy 4th coupler -> Eye MUST stun for ~45s
	assert_true(_destroy_coupler(matched_couplers[3], eye), "4th resonance coupler must be destroyable")
	await step_frames(2)

	var after_4: Dictionary = _is_panopticon_stunned(eye)
	assert_true(bool(after_4["stunned"]), "Destroying 4/4 resonance couplers must stun the Panopticon Eye")
	assert_in_range(float(after_4["remaining"]), 40.0, 50.0, "4-coupler Eye stun duration must be ~45s ([40.0, 50.0])")

	# While stunned, Eye must refuse to build optical lock
	var player: Node3D = _get_or_spawn_player(world)
	if player != null:
		player.global_position = Vector3(0.0, 1.0, 50.0)
		_bind_panopticon_target(eye, player)
		_aim_panopticon_at(eye, player.global_position)
		_simulate_node_time(eye, 1.0, 0.1)
		assert_approx(_read_panopticon_lock(eye, gs), 0.0, 0.01, "Stunned Panopticon Eye must not accumulate optical lock")

	# Advance past 45s stun window -> Eye recovers to active
	_simulate_node_time(eye, 46.0, 0.25)
	var after_recover: Dictionary = _is_panopticon_stunned(eye)
	assert_false(bool(after_recover["stunned"]), "Panopticon Eye must recover from stun once 45s timer elapses")

	_restore_global_state(snap)


func _destroy_coupler(coupler: Node3D, eye: Node) -> bool:
	var dest_m: StringName = _find_first_method(coupler, ["destroy", "shatter", "break_prop"])
	if dest_m != &"":
		coupler.call(dest_m)
		return true
	if _damage_entity(coupler, 5000.0, &"kinetic"):
		return true
	var eye_notify_cands: Array[String] = ["on_coupler_destroyed", "notify_coupler_destroyed", "register_coupler_destroyed"]
	var notify_res: Dictionary = _call_first_typed_method(eye, eye_notify_cands, [coupler], true)
	if not bool(notify_res["found"]):
		notify_res = _call_first_typed_method(eye, eye_notify_cands, [], false)
	return bool(notify_res["found"])


# =============================================================================
# F09 — Engineering Fountain -196C LN2 Cryo-Basin (5 Tests)
# =============================================================================

func _test_f09_cryo_fog_55m_radius_inside_vs_outside_edge() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(cd, "CampusDirector autoload must exist"):
		_restore_global_state(snap)
		return

	assert_file_exists(FOUNTAIN_BUILDER_SCRIPT, "EngineeringFountainBuilder.gd must exist")

	var fountain_node: Node = null
	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if world != null:
		await step_frames(1)
		var flist: Array[Node] = _collect_unique_nodes(world, ["EngineeringFountain", "CryoFountain", "CryoFog"])
		if not flist.is_empty():
			fountain_node = flist[0]

	var center_probe: Dictionary = _query_cryo_fog(cd, fountain_node, Vector3(35.0, 1.0, -175.0))
	if not assert_true(bool(center_probe["found"]), "CampusDirector or EngineeringFountain must expose a spatial Cryo-Fog radius predicate"):
		_restore_global_state(snap)
		return

	var inside_south: Dictionary = _query_cryo_fog(cd, fountain_node, Vector3(35.0, 1.0, -122.0))   # 53.0m < 55m
	var outside_south: Dictionary = _query_cryo_fog(cd, fountain_node, Vector3(35.0, 1.0, -118.0))  # 57.0m > 55m
	var inside_east: Dictionary = _query_cryo_fog(cd, fountain_node, Vector3(88.0, 1.0, -175.0))    # 53.0m < 55m
	var outside_east: Dictionary = _query_cryo_fog(cd, fountain_node, Vector3(92.0, 1.0, -175.0))   # 57.0m > 55m

	assert_true(bool(center_probe["value"]), "Fountain center (+35, 1, -175) [0m] must be inside Cryo-Fog")
	assert_true(bool(inside_south["value"]), "Point (+35, 1, -122) [53m < 55m] must be inside Cryo-Fog")
	assert_false(bool(outside_south["value"]), "Point (+35, 1, -118) [57m > 55m] must be OUTSIDE 55m Cryo-Fog")
	assert_true(bool(inside_east["value"]), "Point (+88, 1, -175) [53m < 55m] must be inside Cryo-Fog")
	assert_false(bool(outside_east["value"]), "Point (+92, 1, -175) [57m > 55m] must be OUTSIDE 55m Cryo-Fog")

	_restore_global_state(snap)


func _test_f09_ln2_valve_cooldown_spam_rejection() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist to locate Engineering Fountain LN2 Geyser Valve"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var valve: Node3D = _find_fountain_valve(world)
	if not assert_not_null(valve, "Engineering Fountain must expose an interactable LN2 Geyser Valve near (+35, 0, -175)"):
		_restore_global_state(snap)
		return

	var player: Node3D = _get_or_spawn_player(world)
	var first_res: Dictionary = _invoke_interact(valve, player)
	if not assert_true(bool(first_res["found"]), "LN2 Geyser Valve must expose an activation/interact method"):
		_restore_global_state(snap)
		return
	assert_true(bool(first_res["accepted"]), "First LN2 Geyser Valve activation must succeed")

	var cd_after_first: float = _get_callbox_cooldown_remaining(valve)
	assert_gt(cd_after_first, 0.0, "LN2 Geyser Valve must enter positive cooldown (> 0.0s) after venting")

	for spam_idx: int in range(5):
		_simulate_node_time(valve, 0.02, 0.02)
		var spam_res: Dictionary = _invoke_interact(valve, player)
		assert_false(bool(spam_res["accepted"]), "LN2 Valve spam attempt #%d during cooldown must be rejected" % (spam_idx + 1))

	var cd_after_spam: float = _get_callbox_cooldown_remaining(valve)
	assert_gt(cd_after_spam, 0.0, "LN2 Valve cooldown must remain positive throughout 0.1s spam burst")

	_restore_global_state(snap)


func _find_fountain_valve(world: Node) -> Node3D:
	var candidates: Array[Node] = _collect_unique_nodes(world, ["LN2Valve", "CryoValve", "GeyserValve", "Valve", "IntakeValve"])
	var best: Node3D = null
	var best_dist: float = 45.0
	for cand: Node in candidates:
		if cand is Node3D:
			var c3: Node3D = cand as Node3D
			var d: float = Vector2(c3.global_position.x - POS_FOUNTAIN.x, c3.global_position.z - POS_FOUNTAIN.z).length()
			if d <= best_dist:
				best_dist = d
				best = c3
	return best


func _test_f09_ln2_valve_full_ammo_refill_safe_no_overflow() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if not assert_not_null(world, "MainWorld.tscn must exist for LN2 Cryo-Cell intake refill test"):
		_restore_global_state(snap)
		return
	await step_physics(2)

	var valve: Node3D = _find_fountain_valve(world)
	if not assert_not_null(valve, "Engineering Fountain Cryo-Cell intake valve must exist near (+35, 0, -175)"):
		_restore_global_state(snap)
		return

	var player: Node3D = _get_or_spawn_player(world)
	if not assert_not_null(player, "Player must exist for Cryo-Cell intake refill test"):
		_restore_global_state(snap)
		return

	gs.call(&"unlock_weapon", &"cryo_scatter_12")
	gs.call(&"set_active_weapon", &"cryo_scatter_12")
	var max_reserve: int = 48
	var max_mag: int = 8
	gs.call(&"set_weapon_ammo", &"cryo_scatter_12", max_mag, max_reserve)

	# Case 1: Already at 100% max reserve -> refill must clamp safely without overflow
	var refill_cands: Array[String] = ["refill_cryo_ammo", "refill_player_cryo", "interact", "use"]
	var r1: Dictionary = _call_first_typed_method(valve, refill_cands, [player], true)
	if not bool(r1["found"]):
		r1 = _call_first_typed_method(valve, refill_cands, [], false)
	if not assert_true(bool(r1["found"]), "Intake valve must expose refill/interact method"):
		_restore_global_state(snap)
		return

	var ammo_full_raw: Variant = gs.call(&"get_weapon_ammo", &"cryo_scatter_12")
	var ammo_full: Dictionary = ammo_full_raw as Dictionary if ammo_full_raw is Dictionary else {}
	var res_full: int = int(ammo_full.get("reserve", -1))
	assert_eq(res_full, max_reserve, "Refilling Cryo-Cells at full cap must keep reserve == max_reserve (no overflow)")

	# Case 2: Drain reserve to 0, advance any valve cooldown, refill -> restores cleanly <= max_reserve
	gs.call(&"set_weapon_ammo", &"cryo_scatter_12", 0, 0)
	_simulate_node_time(valve, 20.0, 0.25)
	var r2: Dictionary = _call_first_typed_method(valve, refill_cands, [player], true)
	if not bool(r2["found"]):
		_call_first_typed_method(valve, refill_cands, [], false)

	var ammo_refilled_raw: Variant = gs.call(&"get_weapon_ammo", &"cryo_scatter_12")
	var ammo_refilled: Dictionary = ammo_refilled_raw as Dictionary if ammo_refilled_raw is Dictionary else {}
	var res_after: int = int(ammo_refilled.get("reserve", -1))
	assert_gt(float(res_after), 0.0, "Refilling Cryo-Cells from 0 reserve must restore positive reserve ammo")
	assert_le(float(res_after), float(max_reserve), "Refilled Cryo-Cell reserve must stay <= max_reserve")

	_restore_global_state(snap)


func _test_f09_brittle_frozen_3x_shatter_multiplier_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var enemy_a: Node = instantiate_scene(HOTBOX_MORTAR_SCENE)
	var enemy_b: Node = instantiate_scene(HOTBOX_MORTAR_SCENE)
	if enemy_a == null or enemy_b == null:
		enemy_a = instantiate_scene(PETE_OMEGA_SCENE)
		enemy_b = instantiate_scene(PETE_OMEGA_SCENE)
	if not assert_not_null(enemy_a, "High-HP enemy (HotBoxMortar/PeteOmegaBoss) must instantiate for unfrozen baseline") or not assert_not_null(enemy_b, "High-HP enemy must instantiate for BRITTLE_FROZEN shatter check"):
		_restore_global_state(snap)
		return
	await step_frames(2)

	# Strip shields on both enemies so kinetic damage hits HP cleanly
	_set_first_property(enemy_a, ["shield", "current_shield", "shield_hp"], 0.0)
	_set_first_property(enemy_b, ["shield", "current_shield", "shield_hp"], 0.0)

	var hp_a0_info: Dictionary = _read_entity_hp(enemy_a)
	var hp_b0_info: Dictionary = _read_entity_hp(enemy_b)
	if not assert_true(bool(hp_a0_info["found"]) and bool(hp_b0_info["found"]), "EnemyBase must expose readable HP"):
		_restore_global_state(snap)
		return
	var hp_a0: float = float(hp_a0_info["hp"])
	var hp_b0: float = float(hp_b0_info["hp"])
	assert_ge(hp_a0, 320.0, "Baseline enemy HP must be >= 320.0 to avoid zero-clamping on 300 shatter hit")

	# Unfrozen baseline hit (100.0 kinetic/railgun damage)
	if not assert_true(_damage_entity(enemy_a, 100.0, &"kinetic"), "Enemy must expose take_damage/apply_damage API"):
		_restore_global_state(snap)
		return
	var hp_a1: float = float(_read_entity_hp(enemy_a)["hp"])
	var drop_unfrozen: float = hp_a0 - hp_a1
	assert_in_range(drop_unfrozen, 95.0, 105.0, "Unfrozen enemy must take ~100.0 (1.0x) damage from 100.0 kinetic hit")

	# Apply BRITTLE_FROZEN to enemy B
	var freeze_res: Dictionary = _call_first_typed_method(
		enemy_b,
		["apply_brittle_frozen", "apply_cryo_freeze", "freeze"],
		[6.0],
		false
	)
	if not bool(freeze_res["found"]):
		freeze_res = _call_first_typed_method(
			enemy_b,
			["set_brittle_frozen", "apply_brittle_frozen", "apply_cryo_freeze", "freeze"],
			[true],
			false
		)
	if not bool(freeze_res["found"]):
		freeze_res = _call_first_typed_method(
			enemy_b,
			["apply_brittle_frozen", "apply_cryo_freeze", "freeze"],
			[],
			false
		)
	if not assert_true(bool(freeze_res["found"]), "EnemyBase must expose BRITTLE_FROZEN contract method"):
		_restore_global_state(snap)
		return

	var frozen_flag: Variant = _get_first_property(enemy_b, ["is_brittle_frozen", "brittle_frozen", "is_frozen"], null)
	if typeof(frozen_flag) == TYPE_BOOL:
		assert_true(bool(frozen_flag), "Enemy B must report is_brittle_frozen == true after LN2 freeze")
	else:
		var fcheck_m: StringName = _find_first_method(enemy_b, ["is_brittle_frozen", "is_frozen"])
		assert_true(fcheck_m != &"" and bool(enemy_b.call(fcheck_m)), "Enemy B must report BRITTLE_FROZEN state active")

	# Identical 100.0 kinetic hit against BRITTLE_FROZEN enemy B -> 300.0 (3.0x shatter!)
	_damage_entity(enemy_b, 100.0, &"kinetic")
	var hp_b1: float = float(_read_entity_hp(enemy_b)["hp"])
	var drop_frozen: float = hp_b0 - hp_b1
	assert_in_range(drop_frozen, 285.0, 315.0, "BRITTLE_FROZEN enemy must take 3.0x shatter damage (~300.0 on 100.0 hit)")

	_restore_global_state(snap)


func _test_f09_three_cryo_regulator_pylons_and_38m_basin_bounds() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	var fountain_root: Node3D = null
	if world != null:
		await step_frames(2)
		var flist: Array[Node] = _collect_unique_nodes(world, ["EngineeringFountain", "Fountain"])
		for f: Node in flist:
			if f is Node3D:
				var f3: Node3D = f as Node3D
				if Vector2(f3.global_position.x - POS_FOUNTAIN.x, f3.global_position.z - POS_FOUNTAIN.z).length() <= 10.0:
					fountain_root = f3
					break

	if fountain_root == null:
		var builder_res: Resource = load_res(FOUNTAIN_BUILDER_SCRIPT)
		if not assert_not_null(builder_res, "EngineeringFountainBuilder.gd or MainWorld EngineeringFountain must exist"):
			_restore_global_state(snap)
			return
		var builder_scr: Script = builder_res as Script
		var build_cands: Array[String] = ["build_fountain", "build", "create_fountain"]
		var built_var: Variant = null
		var static_res: Dictionary = _call_first_typed_method(builder_scr, build_cands, [], false)
		if not bool(static_res["found"]):
			static_res = _call_first_typed_method(builder_scr, build_cands, [get_test_sandbox()], false)
		if bool(static_res["found"]):
			built_var = static_res["result"]
		elif builder_scr.can_instantiate():
			var inst_var: Variant = builder_scr.call(&"new")
			if inst_var is Node:
				get_test_sandbox().add_child(inst_var as Node)
				await step_frames(1)
			if inst_var is Object:
				var inst_obj: Object = inst_var as Object
				var inst_res: Dictionary = _call_first_typed_method(inst_obj, build_cands, [], false)
				if not bool(inst_res["found"]):
					inst_res = _call_first_typed_method(inst_obj, build_cands, [get_test_sandbox()], false)
				if bool(inst_res["found"]):
					built_var = inst_res["result"]
				elif inst_var is Node3D and has_mesh_geometry(inst_var as Node3D):
					built_var = inst_var
				if built_var != inst_var and not (inst_var is RefCounted) and not (inst_var is Node) and is_instance_valid(inst_obj):
					inst_obj.free()
		if built_var is Node3D:
			fountain_root = built_var as Node3D
			if fountain_root.get_parent() == null:
				get_test_sandbox().add_child(fountain_root)
			fountain_root.global_position = POS_FOUNTAIN
			await step_frames(1)

	if not assert_not_null(fountain_root, "Engineering Fountain node must exist at (+35, 0, -175)"):
		_restore_global_state(snap)
		return

	assert_true(has_mesh_geometry(fountain_root), "Engineering Fountain must contain non-empty mesh geometry")
	assert_true(has_collision_shape(fountain_root), "Engineering Fountain must contain Jolt collision shapes")

	var bounds_info: Dictionary = _compute_world_aabb(fountain_root)
	if assert_true(bool(bounds_info["valid"]), "Engineering Fountain must have finite visual AABB"):
		var box: AABB = bounds_info["aabb"] as AABB
		assert_in_range(box.size.x, 34.0, 44.0, "Engineering Fountain basin X diameter must be ~38m ([34, 44])")
		assert_in_range(box.size.z, 34.0, 44.0, "Engineering Fountain basin Z diameter must be ~38m ([34, 44])")
		var top_y: float = box.position.y + box.size.y
		assert_in_range(top_y, 10.0, 15.0, "Engineering Fountain 4-arch sculpture top Y must be ~12m ([10, 15])")

	var search_root: Node = world if world != null else fountain_root
	var pylon_nodes: Array[Node] = _collect_unique_nodes(search_root, ["CryoPylon", "CryoRegulator", "RegulatorPylon", "Pylon"])
	var rim_pylons: Array[Node3D] = []
	for p: Node in pylon_nodes:
		if p is Node3D:
			var p3: Node3D = p as Node3D
			var dist_xz: float = Vector2(p3.global_position.x - POS_FOUNTAIN.x, p3.global_position.z - POS_FOUNTAIN.z).length()
			if dist_xz >= 12.0 and dist_xz <= 30.0:
				rim_pylons.append(p3)

	assert_eq(rim_pylons.size(), 3, "Engineering Fountain must have exact 3 Cryo-Regulator Pylons around rim (N, SW, SE)")

	var angles: Array[float] = []
	for idx: int in range(rim_pylons.size()):
		var rp: Node3D = rim_pylons[idx]
		var dx: float = rp.global_position.x - POS_FOUNTAIN.x
		var dz: float = rp.global_position.z - POS_FOUNTAIN.z
		var dist_rim: float = Vector2(dx, dz).length()
		assert_in_range(dist_rim, 14.0, 26.0, "Cryo-Regulator Pylon #%d distance from fountain center must be in [14, 26]m" % (idx + 1))
		angles.append(atan2(dz, dx))
		var targetable: bool = (
			has_collision_shape(rp)
			or _find_first_method(rp, ["interact", "plant_thermite", "take_damage", "activate"]) != &""
		)
		assert_true(targetable, "Cryo-Regulator Pylon #%d must be interactable/thermite-targetable" % (idx + 1))

	# Verify distinct angular sectors (N, SW, SE -> >= 60 deg separation pairwise)
	for i: int in range(angles.size()):
		for j: int in range(i + 1, angles.size()):
			var sep_deg: float = absf(rad_to_deg(wrapf(angles[i] - angles[j], -PI, PI)))
			assert_ge(sep_deg, 60.0, "Cryo-Regulator Pylons #%d and #%d must occupy distinct rim sectors (>= 60 deg apart)" % [i + 1, j + 1])

	_restore_global_state(snap)


# =============================================================================
# F10 — Dynamic Weather, Time Cycle, Traffic & Crowds (5 Tests)
# =============================================================================

func _test_f10_weather_wetness_clamped_zero_to_one() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var eb: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(eb, "EventBus autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var wtc: Node = _instantiate_script_node(WEATHER_CONTROLLER_SCRIPT)
	if not assert_not_null(wtc, "WeatherTimeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return
	await step_frames(1)

	var wet_setter: StringName = _find_first_method(wtc, ["set_rain_wetness", "set_wetness", "set_weather_wetness"])
	var has_wet_prop: bool = _has_property(wtc, "rain_wetness") or _has_property(wtc, "wetness")
	if not assert_true(wet_setter != &"" or has_wet_prop, "WeatherTimeController must expose rain wetness setter or property"):
		_restore_global_state(snap)
		return

	var cap_weather: Dictionary = capture_signal(eb, &"weather_state_changed")
	var test_inputs: Array[float] = [-1.0, 0.0, 1.0, 5.0, NAN]
	var expected_clamped: Array[float] = [0.0, 0.0, 1.0, 1.0, -1.0]

	for i: int in range(test_inputs.size()):
		var raw_in: float = test_inputs[i]
		if wet_setter != &"":
			wtc.call(wet_setter, raw_in)
		else:
			_set_first_property(wtc, ["rain_wetness", "wetness"], raw_in)
			_simulate_node_time(wtc, 0.05, 0.05)

		var out_val: float = _read_weather_wetness(wtc, gs)
		assert_false(is_nan(out_val), "Weather wetness must NEVER be NaN for input %s" % str(raw_in))
		assert_false(is_inf(out_val), "Weather wetness must NEVER be Inf for input %s" % str(raw_in))
		assert_in_range(out_val, 0.0, 1.0, "Weather wetness must clamp strictly to [0.0, 1.0] for input %s" % str(raw_in))
		if expected_clamped[i] >= 0.0:
			assert_approx(out_val, expected_clamped[i], 0.02, "Weather wetness for input %.1f must clamp to %.1f" % [raw_in, expected_clamped[i]])

	var sig_count: int = int(cap_weather.get("count", 0))
	assert_ge(float(sig_count), 1.0, "WeatherTimeController must emit EventBus.weather_state_changed")
	var args_hist_raw: Variant = cap_weather.get("args", [])
	if args_hist_raw is Array:
		for entry: Variant in (args_hist_raw as Array):
			if entry is Array and (entry as Array).size() >= 2:
				var emitted_w: float = float((entry as Array)[1])
				assert_false(is_nan(emitted_w), "Emitted weather_state_changed wetness must not be NaN")
				assert_in_range(emitted_w, 0.0, 1.0, "Emitted weather_state_changed wetness must stay in [0.0, 1.0]")

	_disconnect_capture(cap_weather)
	_restore_global_state(snap)


func _read_weather_wetness(wtc: Node, gs: Node) -> float:
	var get_m: StringName = _find_first_method(wtc, ["get_rain_wetness", "get_wetness"])
	if get_m != &"":
		return float(wtc.call(get_m))
	var prop_v: Variant = _get_first_property(wtc, ["rain_wetness", "wetness"], null)
	if prop_v != null:
		return float(prop_v)
	if gs != null and _has_property(gs, "rain_wetness"):
		return float(gs.get(&"rain_wetness"))
	return NAN


func _test_f10_volumetric_fog_density_bounded_range() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var wtc: Node = _instantiate_script_node(WEATHER_CONTROLLER_SCRIPT)
	if not assert_not_null(wtc, "WeatherTimeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return

	var world_env: WorldEnvironment = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.020
	world_env.environment = env
	get_test_sandbox().add_child(world_env)

	var env_bound: Dictionary = _call_first_typed_method(wtc, ["set_world_environment", "bind_world_environment"], [world_env], false)
	if not bool(env_bound["found"]):
		_call_first_typed_method(wtc, ["set_environment"], [env], false)
	_set_first_property(wtc, ["world_environment", "world_env"], world_env)
	_set_first_property(wtc, ["environment"], env)
	await step_frames(1)

	# Clear night extreme (wetness 0.0)
	_apply_weather_mode(wtc, &"clear_night", 0.0)
	_simulate_node_time(wtc, 1.0, 0.1)
	var clear_density: float = env.volumetric_fog_density
	assert_false(is_nan(clear_density) or is_inf(clear_density), "Clear-night volumetric fog density must be finite")
	assert_in_range(clear_density, 0.010, 0.045, "Clear-night volumetric fog density must stay in [0.010, 0.045]")

	# Wabash storm extreme (wetness 1.0)
	_apply_weather_mode(wtc, &"wabash_storm", 1.0)
	_simulate_node_time(wtc, 1.0, 0.1)
	var storm_density: float = env.volumetric_fog_density
	assert_false(is_nan(storm_density) or is_inf(storm_density), "Storm volumetric fog density must be finite")
	assert_in_range(storm_density, 0.010, 0.045, "Storm volumetric fog density must stay in [0.010, 0.045] (no whiteout > 0.1)")
	assert_gt(storm_density, clear_density, "Wabash storm volumetric fog density must exceed clear night density")

	_restore_global_state(snap)


func _apply_weather_mode(wtc: Node, weather_id: StringName, wetness: float) -> void:
	var weather_cands: Array[String] = ["set_weather", "set_weather_state", "apply_weather"]
	_call_first_typed_method(wtc, weather_cands, [weather_id, wetness], true)
	var set_rw: Dictionary = _call_first_typed_method(wtc, ["set_rain_wetness", "set_wetness"], [wetness], false)
	if not bool(set_rw["found"]):
		_set_first_property(wtc, ["rain_wetness", "wetness"], wetness)


func _test_f10_traffic_manager_bounded_pool_and_finite_transforms() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var tm: Node = _instantiate_script_node(TRAFFIC_MANAGER_SCRIPT)
	if not assert_not_null(tm, "TrafficManager.gd must load and instantiate"):
		_restore_global_state(snap)
		return

	await step_frames(30)

	# Edge dt calls: 0.0 and 0.25
	if tm.has_method(&"_process"):
		tm.call(&"_process", 0.0)
		tm.call(&"_process", 0.25)
	if tm.has_method(&"_physics_process"):
		tm.call(&"_physics_process", 0.0)
		tm.call(&"_physics_process", 0.25)

	var transforms: Array[Transform3D] = _collect_traffic_transforms(tm)
	assert_ge(float(transforms.size()), 1.0, "TrafficManager must spawn >= 1 active traffic vehicle")
	assert_le(float(transforms.size()), 32.0, "TrafficManager active pool must stay strictly bounded <= 32 vehicles")

	for idx: int in range(transforms.size()):
		var xf: Transform3D = transforms[idx]
		assert_true(_is_transform_finite(xf), "Traffic vehicle #%d transform must be finite (zero NaN/Inf)" % idx)
		assert_le(absf(xf.origin.x), 415.0, "Traffic vehicle #%d X must stay within +-415m campus envelope" % idx)
		assert_le(absf(xf.origin.z), 415.0, "Traffic vehicle #%d Z must stay within +-415m campus envelope" % idx)

	_restore_global_state(snap)


func _collect_traffic_transforms(tm: Node) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var get_v: StringName = _find_first_method(tm, ["get_active_vehicles", "get_vehicles"])
	if get_v != &"":
		var raw_arr: Variant = tm.call(get_v)
		if raw_arr is Array:
			for item: Variant in (raw_arr as Array):
				if item is Node3D and is_instance_valid(item):
					out.append((item as Node3D).global_transform)
			if not out.is_empty():
				return out

	# Fallback: MultiMeshInstance3D or direct Node3D traffic children
	var mmis: Array[Node] = find_nodes_by_class_or_name(tm, "MultiMeshInstance3D")
	for m_node: Node in mmis:
		if m_node is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = m_node as MultiMeshInstance3D
			if mmi.multimesh != null:
				for i: int in range(mmi.multimesh.instance_count):
					out.append(mmi.global_transform * mmi.multimesh.get_instance_transform(i))
	if not out.is_empty():
		return out

	for child: Node in tm.get_children():
		if child is Node3D and is_instance_valid(child):
			out.append((child as Node3D).global_transform)
	return out


func _read_multimesh_instance_transform(mm: MultiMesh, idx: int) -> Transform3D:
	if mm == null or idx < 0 or idx >= mm.instance_count:
		return Transform3D.IDENTITY
	var xf: Transform3D = mm.get_instance_transform(idx)
	if xf != Transform3D.IDENTITY:
		return xf
	var is_headless_dummy: bool = (
		DisplayServer.get_name() == "headless"
		or RenderingServer.get_video_adapter_name().is_empty()
	)
	if not is_headless_dummy:
		return xf
	if mm.transform_format != MultiMesh.TRANSFORM_3D:
		return xf
	var buf: PackedFloat32Array = mm.buffer
	var stride: int = 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	var o: int = idx * stride
	if o >= 0 and o + 11 < buf.size():
		var b: Basis = Basis(
			Vector3(buf[o + 0], buf[o + 4], buf[o + 8]),
			Vector3(buf[o + 1], buf[o + 5], buf[o + 9]),
			Vector3(buf[o + 2], buf[o + 6], buf[o + 10])
		)
		var orig: Vector3 = Vector3(buf[o + 3], buf[o + 7], buf[o + 11])
		return Transform3D(b, orig)
	return xf


func _test_f10_crowd_multimesh_bounded_instances_and_flee_reaction() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return

	var pcm: Node = _instantiate_script_node(CROWD_MANAGER_SCRIPT)
	if not assert_not_null(pcm, "PedestrianCrowdManager.gd must load and instantiate"):
		_restore_global_state(snap)
		return

	await step_frames(10)

	var mmis: Array[Node] = find_nodes_by_class_or_name(pcm, "MultiMeshInstance3D")
	var crowd_mmi: MultiMeshInstance3D = null
	for n: Node in mmis:
		if n is MultiMeshInstance3D:
			var cand: MultiMeshInstance3D = n as MultiMeshInstance3D
			if cand.multimesh != null and cand.multimesh.instance_count > 0:
				crowd_mmi = cand
				break
	if not assert_not_null(crowd_mmi, "PedestrianCrowdManager must own a populated MultiMeshInstance3D"):
		_restore_global_state(snap)
		return

	var count_before: int = crowd_mmi.multimesh.instance_count
	assert_gt(float(count_before), 0.0, "PedestrianCrowdManager must have > 0 instances")
	assert_le(float(count_before), 256.0, "PedestrianCrowdManager MultiMesh pool must stay <= 256 instances")

	var orig_origins: Array[Vector3] = []
	for i: int in range(count_before):
		var xf0: Transform3D = _read_multimesh_instance_transform(crowd_mmi.multimesh, i)
		assert_true(_is_transform_finite(xf0), "Initial crowd instance #%d transform must be finite" % i)
		orig_origins.append(xf0.origin)

	# Trigger combat & 3-star heat panic
	eb.emit_signal(&"weapon_fired", &"coil_nailer_2k1", Vector3(0.0, 1.5, 60.0), 17, 90)
	eb.emit_signal(&"heat_level_changed", 3, 450.0)
	await step_frames(10)

	var count_after: int = crowd_mmi.multimesh.instance_count
	assert_le(float(count_after), 256.0, "PedestrianCrowdManager instance count must stay <= 256 after combat panic")

	var moved_any: bool = false
	var check_n: int = mini(count_before, count_after)
	for j: int in range(count_after):
		var xf1: Transform3D = _read_multimesh_instance_transform(crowd_mmi.multimesh, j)
		assert_true(_is_transform_finite(xf1), "Post-flee crowd instance #%d transform must be finite" % j)
		if j < check_n and xf1.origin.distance_to(orig_origins[j]) > 0.01:
			moved_any = true

	var flee_flag: Variant = _get_first_property(pcm, ["is_fleeing", "is_panicking", "flee_active", "_is_fleeing"], false)
	var flee_meth: StringName = _find_first_method(pcm, ["is_fleeing", "is_crowd_panicking"])
	var flee_active: bool = bool(flee_flag) or (flee_meth != &"" and bool(pcm.call(flee_meth)))
	assert_true(moved_any or flee_active, "PedestrianCrowdManager must react (move or enter flee state) on combat/Heat")

	_restore_global_state(snap)


func _test_f10_time_cycle_24h_wraparound_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var wtc: Node = _instantiate_script_node(WEATHER_CONTROLLER_SCRIPT)
	if not assert_not_null(wtc, "WeatherTimeController.gd must load and instantiate"):
		_restore_global_state(snap)
		return

	var sun_light: DirectionalLight3D = DirectionalLight3D.new()
	get_test_sandbox().add_child(sun_light)
	_set_first_property(wtc, ["directional_light", "sun_light", "moon_light"], sun_light)
	await step_frames(1)

	var set_hour_m: StringName = _find_first_method(wtc, ["set_time_of_day", "set_hour", "set_time_hours"])
	var has_hour_prop: bool = _has_property(wtc, "time_of_day") or _has_property(wtc, "current_hour") or _has_property(wtc, "hour")
	if not assert_true(set_hour_m != &"" or has_hour_prop, "WeatherTimeController must expose 24h time-of-day setter or property"):
		_restore_global_state(snap)
		return

	# 1. Midnight wraparound: 23.9 + 0.2 -> 0.1
	_set_clock_hour(wtc, set_hour_m, 23.9)
	var adv_m: StringName = _find_first_method(wtc, ["advance_hours", "advance_time_hours"])
	if adv_m != &"":
		wtc.call(adv_m, 0.2)
	else:
		_set_clock_hour(wtc, set_hour_m, 24.1)

	var h_wrap: float = _read_clock_hour(wtc)
	assert_false(is_nan(h_wrap) or is_inf(h_wrap), "Wrapped 24h clock must be finite")
	assert_ge(h_wrap, 0.0, "Wrapped 24h clock must be >= 0.0")
	assert_lt(h_wrap, 24.0, "Wrapped 24h clock must be < 24.0")
	assert_approx(h_wrap, 0.1, 0.08, "23.9 + 0.2 hours must wrap cleanly to ~0.1")

	# 2. Negative hour: -2.0 -> normalized into [0.0, 24.0)
	_set_clock_hour(wtc, set_hour_m, -2.0)
	var h_neg: float = _read_clock_hour(wtc)
	assert_false(is_nan(h_neg) or is_inf(h_neg), "Clock after -2.0 input must be finite")
	assert_ge(h_neg, 0.0, "Clock after -2.0 input must normalize >= 0.0")
	assert_lt(h_neg, 24.0, "Clock after -2.0 input must normalize < 24.0")

	# 3. Overflow hour: 26.5 -> normalized into [0.0, 24.0)
	_set_clock_hour(wtc, set_hour_m, 26.5)
	var h_over: float = _read_clock_hour(wtc)
	assert_false(is_nan(h_over) or is_inf(h_over), "Clock after 26.5 input must be finite")
	assert_ge(h_over, 0.0, "Clock after 26.5 input must normalize >= 0.0")
	assert_lt(h_over, 24.0, "Clock after 26.5 input must normalize < 24.0")

	# Check DirectionalLight3D rotation and energy remain finite
	var lights: Array[Node] = find_nodes_by_class_or_name(get_test_sandbox(), "DirectionalLight3D")
	for lnode: Node in lights:
		if lnode is DirectionalLight3D:
			var dl: DirectionalLight3D = lnode as DirectionalLight3D
			assert_true(dl.rotation.is_finite(), "DirectionalLight3D rotation must remain finite across 24h wrap")
			assert_false(is_nan(dl.light_energy) or is_inf(dl.light_energy), "DirectionalLight3D energy must remain finite")
			assert_ge(dl.light_energy, 0.0, "DirectionalLight3D energy must remain >= 0.0")

	_restore_global_state(snap)


func _set_clock_hour(wtc: Node, set_hour_m: StringName, hour_val: float) -> void:
	if set_hour_m != &"":
		wtc.call(set_hour_m, hour_val)
	else:
		_set_first_property(wtc, ["time_of_day", "current_hour", "hour"], hour_val)
		_simulate_node_time(wtc, 0.02, 0.02)


func _read_clock_hour(wtc: Node) -> float:
	var get_m: StringName = _find_first_method(wtc, ["get_time_of_day", "get_hour", "get_current_hour"])
	if get_m != &"":
		return float(wtc.call(get_m))
	var prop_v: Variant = _get_first_property(wtc, ["time_of_day", "current_hour", "hour"], NAN)
	return float(prop_v)


# =============================================================================
# F11 — 16 Blue-Light Emergency Callboxes (5 Tests)
# =============================================================================

func _test_f11_exact_16_callboxes_canonical_coords_and_min_spacing() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var layout_res: Resource = load_res(CAMPUS_LAYOUT_SCRIPT)
	if not assert_not_null(layout_res, "CampusLayoutGenerator.gd must exist to verify CALLBOX_POSITIONS"):
		_restore_global_state(snap)
		return

	var raw_positions: Variant = layout_res.get(&"CALLBOX_POSITIONS")
	var positions: Array[Vector3] = []
	if raw_positions is PackedVector3Array:
		for p: Vector3 in (raw_positions as PackedVector3Array):
			positions.append(p)
	elif raw_positions is Array:
		for item: Variant in (raw_positions as Array):
			if item is Vector3:
				positions.append(item as Vector3)

	assert_eq(positions.size(), 16, "CampusLayoutGenerator.CALLBOX_POSITIONS must contain exact 16 coordinates")

	# Verify all 5 docs/02 anchor coordinates exist within <= 3.0m
	var anchors: Array[Vector3] = [
		Vector3(175.0, 0.0, -145.0),
		Vector3(45.0, 0.0, 95.0),
		Vector3(75.0, 0.0, -115.0),
		Vector3(-175.0, 0.0, -35.0),
		Vector3(185.0, 0.0, 210.0),
	]
	for anchor: Vector3 in anchors:
		var matched: bool = false
		for p: Vector3 in positions:
			if p.distance_to(anchor) <= 3.0:
				matched = true
				break
		assert_true(matched, "CALLBOX_POSITIONS must include docs/02 anchor %s within 3.0m" % str(anchor))

	# Bounds check (+-400m) and pairwise minimum spacing (>= 20m)
	for i: int in range(positions.size()):
		var pi: Vector3 = positions[i]
		assert_true(pi.is_finite(), "Callbox position #%d must be finite" % i)
		assert_in_range(pi.x, -400.0, 400.0, "Callbox #%d X must be inside [-400, +400]" % i)
		assert_in_range(pi.z, -400.0, 400.0, "Callbox #%d Z must be inside [-400, +400]" % i)
		for j: int in range(i + 1, positions.size()):
			var pj: Vector3 = positions[j]
			var pair_dist: float = Vector2(pi.x - pj.x, pi.z - pj.z).length()
			assert_ge(pair_dist, 20.0, "Callboxes #%d and #%d must have pairwise spacing >= 20.0m (no stacked duplicates)" % [i, j])

	# Verify MainWorld spawns exact 16 BlueLightCallbox instances
	var world: Node = instantiate_scene(MAIN_WORLD_SCENE)
	if assert_not_null(world, "MainWorld.tscn must exist to verify 16 spawned BlueLightCallbox nodes"):
		await step_frames(2)
		var spawned: Array[Node] = _collect_unique_nodes(world, ["BlueLightCallbox"])
		assert_eq(spawned.size(), 16, "MainWorld must spawn exact 16 BlueLightCallbox instances")

	_restore_global_state(snap)


func _test_f11_callbox_90s_cooldown_rejection() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var callbox: Node = instantiate_scene(CALLBOX_SCENE)
	if not assert_not_null(callbox, "BlueLightCallbox.tscn must load and instantiate"):
		_restore_global_state(snap)
		return
	await step_frames(1)

	# Initial hack at 4-star (700.0) -> drops -3 stars to 1-star, enters 90s cooldown
	_set_heat_exact(cd, gs, 700.0)
	if not assert_true(_start_and_complete_callbox(callbox), "Initial BlueLightCallbox 2.5s hack must succeed"):
		_restore_global_state(snap)
		return

	assert_eq(_get_heat_stars(cd, gs), 1, "Hacking callbox at 4-star must drop Heat by -3 stars to 1-star")
	assert_true(_is_callbox_on_cooldown(callbox), "BlueLightCallbox must enter cooldown after Heat wipe")
	var init_cd: float = _get_callbox_cooldown_remaining(callbox)
	assert_in_range(init_cd, 85.0, 91.0, "BlueLightCallbox cooldown must start at ~90.0s ([85, 91])")

	# Re-raise Heat to 4-star (700.0) and test rejection at t = 0.1s
	_set_heat_exact(cd, gs, 700.0)
	_simulate_node_time(callbox, 0.1, 0.1)
	assert_false(_start_and_complete_callbox(callbox), "Callbox hack at t=0.1s into 90s cooldown MUST be rejected")
	assert_approx(_get_heat_score(cd, gs), 700.0, 0.5, "Rejected callbox hack at t=0.1s must leave Heat unchanged at 700.0")

	# Advance to t = 89.0s (< 90.0s) -> STILL rejected
	_simulate_node_time(callbox, 88.9, 0.5)
	assert_false(_start_and_complete_callbox(callbox), "Callbox hack at t=89.0s (< 90.0s) MUST still be rejected")
	assert_approx(_get_heat_score(cd, gs), 700.0, 0.5, "Rejected callbox hack at t=89.0s must leave Heat unchanged at 700.0")

	# Advance +1.5s (total 90.5s >= 90.0s) -> MUST succeed again!
	_simulate_node_time(callbox, 1.5, 0.25)
	assert_true(_start_and_complete_callbox(callbox), "Callbox hack at t=90.5s (>= 90.0s) MUST succeed again")
	assert_le(float(_get_heat_stars(cd, gs)), 1.0, "Re-enabled callbox at t=90.5s must drop 4-star Heat to <= 1-star")

	_restore_global_state(snap)


func _test_f11_channel_interruption_before_2_5s_does_not_wipe_heat() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var callbox: Node = instantiate_scene(CALLBOX_SCENE)
	if not assert_not_null(callbox, "BlueLightCallbox.tscn must load and instantiate"):
		_restore_global_state(snap)
		return
	await step_frames(1)

	_set_heat_exact(cd, gs, 500.0)
	assert_eq(_get_heat_stars(cd, gs), 3, "500.0 Heat must register as 3-star")

	var start_cands: Array[String] = ["begin_channel", "start_channel", "start_hack", "begin_hack", "interact"]
	var cancel_m: StringName = _find_first_method(callbox, ["cancel_channel", "interrupt_channel", "stop_channel", "cancel_hack", "abort_channel"])
	var start_res: Dictionary = _call_first_typed_method(callbox, start_cands, [null], true)
	if not bool(start_res["found"]):
		start_res = _call_first_typed_method(callbox, start_cands, [], false)
	if not assert_true(bool(start_res["found"]), "BlueLightCallbox must expose channel start method"):
		_restore_global_state(snap)
		return
	if not assert_true(cancel_m != &"", "BlueLightCallbox must expose channel cancel/interrupt method"):
		_restore_global_state(snap)
		return

	# Advance 1.2s (< 2.5s required), verify progress > 0 when exposed, then interrupt
	_simulate_node_time(callbox, 1.2, 0.1)
	var prog_before: Variant = _read_callbox_channel_progress(callbox)
	if prog_before != null:
		assert_gt(float(prog_before), 0.0, "Active callbox channel must report progress > 0.0 after 1.2s before cancel")

	var cancel_res: Dictionary = _call_typed_method(callbox, cancel_m, [null], true)
	if not bool(cancel_res["called"]):
		_call_typed_method(callbox, cancel_m, [], false)
	await step_frames(1)

	assert_approx(_get_heat_score(cd, gs), 500.0, 0.5, "Interrupted callbox channel (< 2.5s) MUST NOT wipe Heat")
	assert_eq(_get_heat_stars(cd, gs), 3, "Stars must remain 3 after interrupted callbox channel")
	assert_false(_is_callbox_on_cooldown(callbox), "Interrupted callbox channel MUST NOT trigger 90s cooldown")

	var prog_after: Variant = _read_callbox_channel_progress(callbox)
	if prog_after != null:
		assert_approx(float(prog_after), 0.0, 0.01, "Interrupted callbox channel progress must reset to 0.0")

	# Behavioral progress-reset proof + Positive control:
	# Restart channel and step 1.5s (< 2.5s; would be 2.7s > 2.5s if pre-cancel 1.2s had NOT reset!)
	var retry_res: Dictionary = _call_first_typed_method(callbox, start_cands, [null], true)
	if not bool(retry_res["found"]):
		retry_res = _call_first_typed_method(callbox, start_cands, [], false)
	assert_true(bool(retry_res["found"]), "Restarting channel after interruption must succeed immediately")
	if typeof(retry_res["result"]) == TYPE_BOOL:
		assert_true(bool(retry_res["result"]), "Restarting interrupted callbox must return true")
	_simulate_node_time(callbox, 1.5, 0.1)
	assert_approx(_get_heat_score(cd, gs), 500.0, 0.5, "Restarted callbox at 1.5s (< 2.5s) must NOT complete early from un-reset progress")

	# Complete remaining 1.2s (total 2.7s >= 2.5s since restart) -> wipes 3-star -> 0-star and enters 90s cooldown
	_simulate_node_time(callbox, 1.2, 0.1)
	assert_eq(_get_heat_stars(cd, gs), 0, "Uninterrupted callbox completion at 3-star must wipe Heat to 0 stars")
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.1, "Uninterrupted callbox completion at 3-star must wipe heat_score to 0.0")
	assert_true(_is_callbox_on_cooldown(callbox), "Completed callbox hack must enter 90s cooldown")

	_restore_global_state(snap)


func _test_f11_heat_floor_clamped_at_zero_on_1star_and_0star() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	# Case A: 1-star (100.0) -> -3 stars clamps cleanly at 0.0 (never negative)
	var box_a: Node = instantiate_scene(CALLBOX_SCENE)
	if not assert_not_null(box_a, "BlueLightCallbox.tscn must instantiate for 1-star floor clamp test"):
		_restore_global_state(snap)
		return
	await step_frames(1)

	_set_heat_exact(cd, gs, 100.0)
	assert_eq(_get_heat_stars(cd, gs), 1, "100.0 Heat must register as 1-star")
	assert_true(_start_and_complete_callbox(box_a), "Callbox hack at 1-star must complete cleanly")
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.01, "Callbox -3 star wipe from 1-star must clamp heat_score at 0.0")
	assert_eq(_get_heat_stars(cd, gs), 0, "Callbox -3 star wipe from 1-star must clamp stars at 0")

	# Case B: 0-star (0.0) -> remains 0.0 with zero underflow or crash
	var box_b: Node = instantiate_scene(CALLBOX_SCENE)
	if assert_not_null(box_b, "Second BlueLightCallbox.tscn must instantiate for 0-star boundary test"):
		await step_frames(1)
		_set_heat_exact(cd, gs, 0.0)
		_start_and_complete_callbox(box_b)
		assert_approx(_get_heat_score(cd, gs), 0.0, 0.01, "Callbox interaction at 0-star must never underflow heat_score below 0.0")
		assert_eq(_get_heat_stars(cd, gs), 0, "Callbox interaction at 0-star must keep stars == 0")

	_restore_global_state(snap)


func _test_f11_callbox_5star_drops_3_stars_not_all_5() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if (
		not assert_not_null(cd, "CampusDirector autoload must exist")
		or not assert_not_null(gs, "GameState autoload must exist")
		or not assert_not_null(eb, "EventBus autoload must exist")
	):
		_restore_global_state(snap)
		return

	var callbox: Node = instantiate_scene(CALLBOX_SCENE)
	if not assert_not_null(callbox, "BlueLightCallbox.tscn must instantiate for 5-star -> 2-star delta test"):
		_restore_global_state(snap)
		return
	await step_frames(1)

	_set_heat_exact(cd, gs, 1000.0)
	assert_eq(_get_heat_stars(cd, gs), 5, "1000.0 Heat must register as 5-star")

	var cap_heat: Dictionary = capture_signal(eb, &"heat_level_changed")
	assert_true(_start_and_complete_callbox(callbox), "Callbox 2.5s hack at 5-star must succeed")

	var stars_after: int = _get_heat_stars(cd, gs)
	var score_after: float = _get_heat_score(cd, gs)
	assert_eq(stars_after, 2, "Hacking callbox at 5-star must drop exactly -3 stars to 2-star (not 0 and not 5)")
	assert_in_range(score_after, 180.0, 379.9, "Post-callbox 2-star heat_score must fall in exact 2-star band [180.0, 379.9]")
	assert_ge(float(int(cap_heat.get("count", 0))), 1.0, "EventBus.heat_level_changed must emit on 5-star -> 2-star drop")

	_disconnect_capture(cap_heat)
	_restore_global_state(snap)


# =============================================================================
# F12 — 5-Star Academic Probation Wanted System (6 Tests)
# =============================================================================

func _test_f12_heat_score_strict_clamp_0_to_1000_and_negative_delta() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	_set_heat_exact(cd, gs, 0.0)

	cd.call(&"add_heat", -50.0, &"t2_neg_50")
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.001, "Adding -50.0 from 0.0 must clamp heat_score at 0.0")
	assert_eq(_get_heat_stars(cd, gs), 0, "Stars must stay 0 after negative delta")

	cd.call(&"add_heat", -0.001, &"t2_neg_eps")
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.001, "Adding -0.001 from 0.0 must clamp heat_score at 0.0")

	cd.call(&"add_heat", 5000.0, &"t2_over_5000")
	assert_approx(_get_heat_score(cd, gs), 1000.0, 0.001, "Adding +5000.0 must clamp heat_score at 1000.0")
	assert_eq(_get_heat_stars(cd, gs), 5, "Stars must clamp at 5 for max Heat 1000.0")

	cd.call(&"add_heat", -5000.0, &"t2_under_5000")
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.001, "Adding -5000.0 from 1000.0 must clamp heat_score at 0.0")
	assert_eq(_get_heat_stars(cd, gs), 0, "Stars must clamp back to 0")

	# Guard against NaN and +Inf poisoning heat_score
	cd.call(&"add_heat", NAN, &"t2_nan_guard")
	var h_nan: float = _get_heat_score(cd, gs)
	var s_nan: int = _get_heat_stars(cd, gs)
	assert_false(is_nan(h_nan), "Adding NAN to CampusDirector heat must NEVER poison heat_score to NaN")
	assert_false(is_inf(h_nan), "Adding NAN must keep heat_score finite")
	assert_in_range(h_nan, 0.0, 1000.0, "heat_score after NAN input must remain in [0.0, 1000.0]")
	assert_in_range(float(s_nan), 0.0, 5.0, "heat_stars after NAN input must remain in [0, 5]")

	if is_nan(h_nan):
		_set_heat_exact(cd, gs, 0.0)
	cd.call(&"add_heat", INF, &"t2_inf_guard")
	var h_inf: float = _get_heat_score(cd, gs)
	assert_false(is_nan(h_inf) or is_inf(h_inf), "Adding INF to CampusDirector heat must stay finite")
	assert_in_range(h_inf, 0.0, 1000.0, "heat_score after INF input must remain in [0.0, 1000.0]")

	if is_nan(_get_heat_score(cd, gs)) or is_inf(_get_heat_score(cd, gs)):
		_set_heat_exact(cd, gs, 0.0)
	_restore_global_state(snap)


func _test_f12_exact_star_tier_boundary_thresholds() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var scores: Array[float] = [0.0, 49.9, 50.0, 179.9, 180.0, 379.9, 380.0, 619.9, 620.0, 879.9, 880.0, 1000.0]
	var expected_stars: Array[int] = [0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5]

	for i: int in range(scores.size()):
		var sc: float = scores[i]
		var exp_s: int = expected_stars[i]
		_set_heat_exact(cd, gs, sc)
		assert_eq(_get_heat_stars(cd, gs), exp_s, "heat_score=%.1f must map to exact %d stars" % [sc, exp_s])

	assert_eq(str(cd.call(&"get_heat_tier_title", 1)), "TARDY WARNING", "1-star title must be TARDY WARNING")
	assert_eq(str(cd.call(&"get_heat_tier_title", 2)), "ACADEMIC PROBATION", "2-star title must be ACADEMIC PROBATION")
	assert_eq(str(cd.call(&"get_heat_tier_title", 3)), "HONOR CODE VIOLATION", "3-star title must be HONOR CODE VIOLATION")
	assert_eq(str(cd.call(&"get_heat_tier_title", 4)), "DEAN'S HOLD", "4-star title must be DEAN'S HOLD")
	assert_eq(str(cd.call(&"get_heat_tier_title", 5)), "EXPULSION PURGE", "5-star title must be EXPULSION PURGE")

	_restore_global_state(snap)


func _test_f12_stealth_short_circuit_kill_under_1_5s_suppresses_heat() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var bot_stealth: Node = instantiate_scene(STAR_STALKER_SCENE)
	var bot_loud: Node = instantiate_scene(STAR_STALKER_SCENE)
	if not assert_not_null(bot_stealth, "StarshipEnforcer.tscn must instantiate for stealth Short-Circuit kill test") or not assert_not_null(bot_loud, "Second StarshipEnforcer.tscn must instantiate for loud gunfire kill test"):
		_restore_global_state(snap)
		return
	if bot_stealth is Node3D:
		(bot_stealth as Node3D).global_position = Vector3(-12.0, 0.0, 0.0)
	if bot_loud is Node3D:
		(bot_loud as Node3D).global_position = Vector3(12.0, 0.0, 0.0)
	await step_frames(2)

	# Case A: Stealth hack_short_circuit kill in < 1.5s -> +0 Heat
	_set_heat_exact(cd, gs, 0.0)
	_set_director_player_context(cd, gs, POS_STATE_ST_OPEN, false, false)

	var hack_cands: Array[String] = ["apply_quickhack", "receive_quickhack", "on_hacked", "execute_quickhack"]
	var hack_res: Dictionary = _call_first_typed_method(bot_stealth, hack_cands, [&"hack_short_circuit"], true)
	if not bool(hack_res["found"]):
		hack_res = _call_first_typed_method(bot_stealth, hack_cands, [&"hack_short_circuit", null], false)
	if not bool(hack_res["found"]):
		hack_res = _call_first_typed_method(bot_stealth, hack_cands, [], false)
	if not assert_true(bool(hack_res["found"]), "StarshipEnforcer must expose quickhack receiver for stealth Short-Circuit kill"):
		_restore_global_state(snap)
		return
	await step_frames(2)

	assert_approx(_get_heat_score(cd, gs), 0.0, 0.5, "Stealth hack_short_circuit kill (<1.5s) MUST add +0 Heat")

	# Case B: Unsuppressed loud combat kill -> +35 Heat
	_set_heat_exact(cd, gs, 0.0)
	_set_director_player_context(cd, gs, POS_STATE_ST_OPEN, false, false)
	_simulate_node_time(bot_loud, 1.6, 0.2)
	assert_true(_damage_entity(bot_loud, 120.0, &"kinetic"), "StarshipEnforcer must expose take_damage for loud combat kill")
	await step_frames(2)

	assert_in_range(_get_heat_score(cd, gs), 30.0, 40.0, "Loud unsuppressed Star-Stalker kill must add ~+35.0 Heat")

	_restore_global_state(snap)


func _test_f12_memorial_mall_grass_exact_bounds_trigger() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if (
		not assert_not_null(cd, "CampusDirector autoload must exist")
		or not assert_not_null(gs, "GameState autoload must exist")
		or not assert_not_null(eb, "EventBus autoload must exist")
	):
		_restore_global_state(snap)
		return

	var cap_pa: Dictionary = capture_signal(eb, &"aurelius_broadcast")
	_set_heat_exact(cd, gs, 0.0)
	if gs.has_method(&"set_vehicle_state"):
		gs.call(&"set_vehicle_state", true, &"veh_turbo_gator")

	var grass_m: StringName = _find_first_method(cd, [
		"check_memorial_mall_grass",
		"evaluate_grass_violation",
		"check_grass_violation",
		"update_vehicle_position",
	])

	# Outside all 4 edges of X in [-80, +45], Z in [+55, +185]
	var outside_pts: Array[Vector3] = [
		Vector3(-85.0, 0.0, 120.0),
		Vector3(50.0, 0.0, 120.0),
		Vector3(0.0, 0.0, 50.0),
		Vector3(0.0, 0.0, 190.0),
	]
	for pt: Vector3 in outside_pts:
		_set_director_player_context(cd, gs, pt, false, false)
		if grass_m != &"":
			_call_typed_method(cd, grass_m, [pt], true)
		else:
			_simulate_node_time(cd, 0.2, 0.1)
		await step_physics(1)
		assert_approx(_get_heat_score(cd, gs), 0.0, 0.1, "Driving outside Memorial Mall grass at %s must add 0 Heat" % str(pt))

	assert_eq(int(cap_pa.get("count", 0)), 0, "No Groundskeeping Violation PA should fire outside grass bounds")

	# Just inside NW corner: (-79, 0, +56) -> MUST trigger +80 Heat + VO_PA_AUR_12
	var inside_pt: Vector3 = Vector3(-79.0, 0.0, 56.0)
	_set_director_player_context(cd, gs, inside_pt, false, false)
	if grass_m != &"":
		_call_typed_method(cd, grass_m, [inside_pt], true)
	else:
		_simulate_node_time(cd, 0.3, 0.1)
	await step_physics(2)

	var heat_after_entry: float = _get_heat_score(cd, gs)
	assert_ge(heat_after_entry, 80.0, "Driving inside Memorial Mall grass (-79, 0, +56) must add +80 Heat")
	assert_ge(float(int(cap_pa.get("count", 0))), 1.0, "Memorial Mall grass violation must emit EventBus.aurelius_broadcast (VO_PA_AUR_12)")

	# Anti-spam check: staying inside grass for 2 more physics ticks MUST NOT add +80 every tick
	var inside_pt2: Vector3 = Vector3(0.0, 0.0, 120.0)
	_set_director_player_context(cd, gs, inside_pt2, false, false)
	if grass_m != &"":
		_call_typed_method(cd, grass_m, [inside_pt2], true)
		_call_typed_method(cd, grass_m, [inside_pt2], true)
	await step_physics(2)
	var heat_after_stay: float = _get_heat_score(cd, gs)
	assert_lt(heat_after_stay, heat_after_entry + 80.0, "Staying on Memorial Mall grass must debounce and NOT spam +80 every frame")

	_disconnect_capture(cap_pa)
	_restore_global_state(snap)


func _test_f12_5star_passive_decay_suppressed_on_open_surface() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(cd, "CampusDirector autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	# Anti-stub guard: confirm passive decay actually runs at 1-star on open surface first
	_set_heat_exact(cd, gs, 150.0)
	_set_director_player_context(cd, gs, POS_MEMORIAL_MALL_CENTER, false, false)
	_simulate_node_time(cd, 3.0, 0.1)
	if not assert_lt(_get_heat_score(cd, gs), 150.0, "CampusDirector must actively decay 1-star Heat on open surface (proving decay loop is implemented)"):
		_restore_global_state(snap)
		return

	# 5-star boundary: 920.0 on open surface (no Cryo-Fog, no Steam Tunnels, no callbox) MUST NOT passively decay
	_set_heat_exact(cd, gs, 920.0)
	assert_eq(_get_heat_stars(cd, gs), 5, "920.0 Heat must register as 5-star")
	_set_director_player_context(cd, gs, POS_MEMORIAL_MALL_CENTER, false, false)
	_simulate_node_time(cd, 10.0, 0.2)

	assert_ge(_get_heat_score(cd, gs), 880.0, "5-star Heat MUST NOT passively decay below 5-star on open surface")
	assert_eq(_get_heat_stars(cd, gs), 5, "Stars must remain 5 after 10.0s on open surface without Fog/Tunnel/Callbox")

	_restore_global_state(snap)


func _test_f12_unsuppressed_shot_inside_fog_or_tunnel_zero_heat() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var cd: Node = get_autoload(&"CampusDirector")
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if (
		not assert_not_null(cd, "CampusDirector autoload must exist")
		or not assert_not_null(gs, "GameState autoload must exist")
		or not assert_not_null(eb, "EventBus autoload must exist")
	):
		_restore_global_state(snap)
		return

	# Case 1: Unsuppressed shot inside Engineering Fountain Cryo-Fog -> +0 Heat
	_set_heat_exact(cd, gs, 0.0)
	var fog_pos: Vector3 = Vector3(35.0, 1.5, -175.0)
	_set_director_player_context(cd, gs, fog_pos, false, true)
	eb.emit_signal(&"weapon_fired", &"coil_nailer_2k1", fog_pos, 17, 90)
	await step_frames(2)
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.1, "Unsuppressed shot inside Engineering Fountain Cryo-Fog must add +0 Heat")

	# Case 2: Unsuppressed shot inside -12m Steam Tunnel -> +0 Heat
	_set_heat_exact(cd, gs, 0.0)
	var tunnel_pos: Vector3 = Vector3(0.0, -11.0, 185.0)
	_set_director_player_context(cd, gs, tunnel_pos, true, false)
	eb.emit_signal(&"weapon_fired", &"coil_nailer_2k1", tunnel_pos, 16, 90)
	await step_frames(2)
	assert_approx(_get_heat_score(cd, gs), 0.0, 0.1, "Unsuppressed shot inside -12m Steam Tunnels must add +0 Heat")

	# Case 3: Unsuppressed shot on open State St -> +18 Heat
	_set_heat_exact(cd, gs, 0.0)
	_set_director_player_context(cd, gs, POS_STATE_ST_OPEN, false, false)
	eb.emit_signal(&"weapon_fired", &"coil_nailer_2k1", POS_STATE_ST_OPEN, 15, 90)
	await step_frames(2)
	var open_heat: float = _get_heat_score(cd, gs)
	assert_gt(open_heat, 0.0, "Unsuppressed shot on open State St must generate positive Heat")
	assert_in_range(open_heat, 12.0, 24.0, "Unsuppressed shot on open State St must add ~+18.0 Heat")

	_restore_global_state(snap)
