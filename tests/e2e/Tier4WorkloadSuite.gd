extends "res://tests/e2e/E2ETestBase.gd"

## Tier 4 Real-World End-to-End Application Workload Suite (W01-W12)
## Covers all 24 features (F01-F24) from PROJECT.md / TEST_INFRA.md strictly via
## dynamic runtime opaque-box interfaces (zero compile-time coupling outside tests/).

const CANONICAL_WEAPONS: Array = [
	&"coil_nailer_2k1",
	&"cryo_scatter_12",
	&"zucrow_carbine",
	&"lorentz_railgun",
]

const CANONICAL_QUICKHACKS: Array = [
	&"hack_short_circuit",
	&"hack_optic_blind",
	&"hack_iff_frenzy",
	&"hack_can_hijack",
]

const CANONICAL_VEHICLES: Array = [
	&"veh_spin_scooter",
	&"veh_turbo_gator",
	&"veh_pupd_interceptor",
	&"veh_boilermaker_special",
]

const CANONICAL_SIDE_ACTIVITIES: Array = [
	&"side_grand_prix",
	&"side_rootkit_relay",
	&"side_swarm_bounty",
	&"side_cryo_drop",
]

const CANONICAL_AUDIO_LOGS: Array = [
	&"LOG_BS_01",
	&"LOG_BS_02",
	&"LOG_BS_03",
	&"LOG_BS_04",
	&"LOG_BS_05",
	&"LOG_BS_06",
	&"LOG_BS_07",
	&"LOG_BS_08",
	&"LOG_BS_09",
	&"LOG_BS_10",
]

const CANONICAL_PA_IDS: Array = [
	"VO_PA_AUR_01", "VO_PA_AUR_02", "VO_PA_AUR_03", "VO_PA_AUR_04", "VO_PA_AUR_05",
	"VO_PA_AUR_06", "VO_PA_AUR_07", "VO_PA_AUR_08", "VO_PA_AUR_09", "VO_PA_AUR_10",
	"VO_PA_AUR_11", "VO_PA_AUR_12", "VO_PA_AUR_13", "VO_PA_AUR_14", "VO_PA_AUR_15",
	"VO_PA_AUR_16", "VO_PA_AUR_17", "VO_PA_AUR_18", "VO_PA_AUR_19", "VO_PA_AUR_20",
]

const CANONICAL_WITT_EXPRESSIONS: Array = [
	&"calm",
	&"encouraging",
	&"concerned",
	&"skeptical",
	&"profile_left",
	&"profile_right",
]

const CANONICAL_WITT_CLIPS: Array = [
	&"witt_m01_wakeup",
	&"witt_m01_complete",
	&"witt_m02_spire",
	&"witt_m03_walc_stealth",
	&"witt_m03_vance_reveal",
	&"witt_m04_fountain_pete",
	&"witt_m05_lawson_siege",
	&"witt_m06_final_choice",
	&"witt_heat_high",
	&"witt_low_hp",
	&"witt_grass_violation",
	&"witt_freeroam_welcome",
	&"witt_landmark_tip",
]

const CANONICAL_CALLBOX_COORDS: Array = [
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

const CANONICAL_SHOWCASE_PNGS: Array = [
	"01_bell_tower_panopticon_rain.png",
	"02_state_street_wet_asphalt_ssr.png",
	"03_landmarks_brick_limestone_cryo_fog.png",
	"04_fp_weapon_hud_professor_witt.png",
	"05_boilermaker_special_cockpit.png",
	"06_cyber_corruption_visor_emp.png",
	"07_pete_omega_boss_arena.png",
]


func get_suite_name() -> String:
	return "Tier4WorkloadSuite"


func get_tier() -> int:
	return 4


func register_tests() -> void:
	add_test("W01_full_campaign_ending_a", "F01,F06,F08,F12,F14,F15,F16,F17,F18,F22,F23", _test_w01_full_campaign_ending_a)
	add_test("W02_m06_ending_b_provost_sandbox", "F08,F17,F18,F19,F22,F23", _test_w02_m06_ending_b_provost_sandbox)
	add_test("W03_freeroam_sandbox_side_activities", "F05,F11,F16,F17,F19,F21,F23", _test_w03_freeroam_sandbox_side_activities)
	add_test("W04_five_star_heat_panopticon_tunnel_callbox_evasion", "F07,F08,F11,F12,F13,F17,F22", _test_w04_five_star_heat_evasion)
	add_test("W05_fountain_cryo_combat_pete_omega_3phase", "F09,F14,F15,F17,F21,F22", _test_w05_fountain_cryo_combat_pete_omega)
	add_test("W06_knoy_garage_economy_4vehicles_lifecycle", "F12,F16,F20,F21,F23", _test_w06_knoy_garage_economy_4vehicles)
	add_test("W07_narrative_audio_broadcast_dsp_pcm", "F18,F19,F20,F21,F23", _test_w07_narrative_audio_broadcast_dsp_pcm)
	add_test("W08_professor_witt_advisor_r4_lifecycle", "F01,F12,F18,F21,F22,F23", _test_w08_professor_witt_advisor_r4_lifecycle)
	add_test("W09_json_save_load_persistence_roundtrip", "F02,F18,F19,F20,F23", _test_w09_json_save_load_persistence_roundtrip)
	add_test("W10_hybrid_asset_shader_graphics_campus_stress", "F02,F03,F04,F05,F06,F10", _test_w10_hybrid_asset_shader_graphics_campus_stress)
	add_test("W11_vulkan_1440p_showcase_telemetry_verification", "F01,F02,F04,F06,F08,F09,F14,F16,F17,F22,F24", _test_w11_vulkan_1440p_showcase_telemetry_verification)
	add_test("W12_standalone_windows_packaging_launch_verification", "F01,F22,F24", _test_w12_standalone_windows_packaging_launch_verification)


# ==============================================================================
# SHARED OPAQUE-BOX CONTRACT, INTROSPECTION & SANDBOX HELPERS
# ==============================================================================

func _track_capture(captures: Array, obj: Object, sig_name: StringName) -> Dictionary:
	var cap: Dictionary = capture_signal(obj, sig_name)
	captures.append(cap)
	return cap


func _disconnect_all(captures: Array) -> void:
	for cap_var: Variant in captures:
		if cap_var is Dictionary:
			var cap_dict: Dictionary = cap_var
			if cap_dict.has("disconnect"):
				var disc: Variant = cap_dict.get("disconnect", null)
				if disc is Callable and (disc as Callable).is_valid():
					(disc as Callable).call()
	captures.clear()


func _is_valid_obj(obj: Variant) -> bool:
	return obj != null and (obj is Object) and is_instance_valid(obj)


func _as_str(val: Variant, fallback: String = "") -> String:
	if val == null:
		return fallback
	return str(val)


func _object_matches_class_name(arg_val: Variant, expected_cls: String) -> bool:
	if expected_cls.is_empty():
		return true
	if not _is_valid_obj(arg_val):
		return false
	var target: Object = arg_val as Object
	if target.is_class(expected_cls):
		return true
	var scr_var: Variant = target.get_script()
	while scr_var is Script:
		var scr: Script = scr_var as Script
		var gname: String = str(scr.get_global_name())
		if not gname.is_empty() and gname == expected_cls:
			return true
		scr_var = scr.get_base_script()
	return false


func _build_method_map(obj: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not _is_valid_obj(obj):
		return out
	var target: Object = obj as Object
	var method_list: Array = target.get_method_list()
	for entry_var: Variant in method_list:
		if entry_var is Dictionary:
			var entry: Dictionary = entry_var
			var m_name: String = _as_str(entry.get("name", ""))
			if m_name != "":
				out[m_name] = entry
	if target is Script:
		var script_methods: Array = (target as Script).get_script_method_list()
		for s_entry_var: Variant in script_methods:
			if s_entry_var is Dictionary:
				var s_entry: Dictionary = s_entry_var
				var sm_name: String = _as_str(s_entry.get("name", ""))
				if sm_name != "":
					out[sm_name] = s_entry
	return out


func _coerce_arg_for_param(arg_val: Variant, p_def: Dictionary) -> Dictionary:
	var param_type: int = int(p_def.get("type", TYPE_NIL))
	if param_type == TYPE_NIL:
		return {"ok": true, "value": arg_val}
	var actual_type: int = typeof(arg_val)
	if param_type == TYPE_OBJECT:
		if arg_val == null:
			return {"ok": true, "value": null}
		if actual_type != TYPE_OBJECT or not _is_valid_obj(arg_val):
			return {"ok": false, "value": null}
		var expected_cls: String = _as_str(p_def.get("class_name", ""))
		if not _object_matches_class_name(arg_val, expected_cls):
			return {"ok": false, "value": null}
		return {"ok": true, "value": arg_val}
	if actual_type == param_type:
		return {"ok": true, "value": arg_val}
	if param_type == TYPE_STRING_NAME and actual_type == TYPE_STRING:
		return {"ok": true, "value": StringName(arg_val as String)}
	if param_type == TYPE_STRING and actual_type == TYPE_STRING_NAME:
		return {"ok": true, "value": str(arg_val)}
	if param_type == TYPE_FLOAT and actual_type == TYPE_INT:
		return {"ok": true, "value": float(arg_val)}
	if param_type == TYPE_INT and actual_type == TYPE_FLOAT:
		var fval: float = float(arg_val)
		if is_equal_approx(fval, float(int(fval))):
			return {"ok": true, "value": int(fval)}
	return {"ok": false, "value": null}


func _is_void_return_method(info: Dictionary) -> bool:
	var ret_var: Variant = info.get("return", null)
	if ret_var is Dictionary:
		var ret_d: Dictionary = ret_var as Dictionary
		var ret_type: int = int(ret_d.get("type", TYPE_NIL))
		var ret_usage: int = int(ret_d.get("usage", 0))
		return (ret_type == TYPE_NIL) and ((ret_usage & PROPERTY_USAGE_NIL_IS_VARIANT) == 0)
	return false


func _invoke_contract(obj: Variant, candidates: Array, arg_sets: Array, ctx: String, required: bool = true) -> Dictionary:
	if not _is_valid_obj(obj):
		if required:
			fail("[%s] Target object is null or freed; cannot invoke %s" % [ctx, str(candidates)])
		return {"ok": false, "method": &"", "value": null, "is_void": false}

	var target: Object = obj as Object
	var method_map: Dictionary = _build_method_map(target)
	var effective_sets: Array = arg_sets
	if effective_sets.is_empty():
		effective_sets = [[]]

	for cand_var: Variant in candidates:
		var m_str: String = _as_str(cand_var)
		if m_str.is_empty():
			continue
		var m_sn: StringName = StringName(m_str)
		if not target.has_method(m_sn):
			continue
		var info_var: Variant = method_map.get(m_str, null)
		if not (info_var is Dictionary):
			var first_args: Array = effective_sets[0]
			var direct_res: Variant = target.callv(m_sn, first_args)
			return {"ok": true, "method": m_sn, "value": direct_res, "is_void": false}

		var info: Dictionary = info_var
		var param_defs: Array = info.get("args", [])
		var default_defs: Array = info.get("default_args", [])
		var max_args: int = param_defs.size()
		var min_args: int = max_args - default_defs.size()
		var is_void_ret: bool = _is_void_return_method(info)

		for set_var: Variant in effective_sets:
			if not (set_var is Array):
				continue
			var raw_args: Array = set_var
			if raw_args.size() < min_args or raw_args.size() > max_args:
				continue
			var coerced_args: Array = []
			var types_ok: bool = true
			for i: int in range(raw_args.size()):
				var p_def_var: Variant = param_defs[i]
				var p_def: Dictionary = p_def_var if (p_def_var is Dictionary) else {}
				var coerced: Dictionary = _coerce_arg_for_param(raw_args[i], p_def)
				if not bool(coerced.get("ok", false)):
					types_ok = false
					break
				coerced_args.append(coerced.get("value", null))
			if types_ok:
				var call_res: Variant = target.callv(m_sn, coerced_args)
				return {"ok": true, "method": m_sn, "value": call_res, "is_void": is_void_ret}

	if required:
		fail("[%s] Missing compatible public contract method on %s; tried %s" % [ctx, str(target), str(candidates)])
	return {"ok": false, "method": &"", "value": null, "is_void": false}


func _has_property(obj: Variant, prop_name: String) -> bool:
	if not _is_valid_obj(obj):
		return false
	var target: Object = obj as Object
	var prop_list: Array = target.get_property_list()
	for p_var: Variant in prop_list:
		if p_var is Dictionary:
			var p_dict: Dictionary = p_var
			if _as_str(p_dict.get("name", "")) == prop_name:
				return true
	return false


func _read_state(obj: Variant, getters: Array, prop_names: Array, ctx: String, required: bool = true) -> Dictionary:
	if not _is_valid_obj(obj):
		if required:
			fail("[%s] Target object is null or freed; cannot read state" % ctx)
		return {"found": false, "value": null}

	var target: Object = obj as Object
	var method_map: Dictionary = _build_method_map(target)
	for g_var: Variant in getters:
		var g_str: String = _as_str(g_var)
		if g_str.is_empty():
			continue
		var g_sn: StringName = StringName(g_str)
		if target.has_method(g_sn):
			var info_var: Variant = method_map.get(g_str, null)
			var can_call_zero: bool = true
			if info_var is Dictionary:
				var info: Dictionary = info_var
				var p_defs: Array = info.get("args", [])
				var d_defs: Array = info.get("default_args", [])
				can_call_zero = (p_defs.size() - d_defs.size()) == 0
			if can_call_zero:
				var g_val: Variant = target.call(g_sn)
				return {"found": true, "value": g_val}

	for p_var: Variant in prop_names:
		var p_str: String = _as_str(p_var)
		if _has_property(target, p_str):
			var p_val: Variant = target.get(p_str)
			return {"found": true, "value": p_val}

	if required:
		fail("[%s] Missing state getter/property on %s; getters=%s props=%s" % [ctx, str(target), str(getters), str(prop_names)])
	return {"found": false, "value": null}


func _write_state(obj: Variant, setters: Array, prop_names: Array, new_val: Variant, ctx: String, required: bool = true) -> bool:
	if not _is_valid_obj(obj):
		if required:
			fail("[%s] Target object is null or freed; cannot write state" % ctx)
		return false

	var target: Object = obj as Object
	var inv: Dictionary = _invoke_contract(target, setters, [[new_val]], ctx, false)
	if bool(inv.get("ok", false)):
		return true

	for p_var: Variant in prop_names:
		var p_str: String = _as_str(p_var)
		if _has_property(target, p_str):
			target.set(p_str, new_val)
			return true

	if required:
		fail("[%s] Missing state setter/property on %s; setters=%s props=%s" % [ctx, str(target), str(setters), str(prop_names)])
	return false


func _as_float(val: Variant, fallback: float = NAN) -> float:
	if val is int or val is float:
		return float(val)
	return fallback


func _as_bool(val: Variant, fallback: bool = false) -> bool:
	if val is bool:
		return val
	if val is int:
		return val != 0
	return fallback


func _is_truthy_result(val: Variant) -> bool:
	if val == null:
		return false
	if val is bool:
		return val
	if val is int:
		return val != 0
	if val is float:
		return not is_zero_approx(val)
	if val is String:
		return (val as String).length() > 0
	if val is StringName:
		return str(val).length() > 0
	if val is Array:
		return not (val as Array).is_empty()
	if val is Dictionary:
		return not (val as Dictionary).is_empty()
	if val is PackedVector2Array:
		return not (val as PackedVector2Array).is_empty()
	return true


func _is_nonempty_dsp_payload(val: Variant) -> bool:
	if val is PackedVector2Array:
		return (val as PackedVector2Array).size() > 0
	if val is AudioStreamWAV:
		return not (val as AudioStreamWAV).data.is_empty()
	return false


func _transform_is_finite(xf: Transform3D) -> bool:
	return xf.origin.is_finite() and xf.basis.x.is_finite() and xf.basis.y.is_finite() and xf.basis.z.is_finite()


func _signal_has_first_arg(cap: Dictionary, expected: Variant) -> bool:
	var all_args_var: Variant = cap.get("args", [])
	if not (all_args_var is Array):
		return false
	var all_args: Array = all_args_var
	for entry_var: Variant in all_args:
		if entry_var is Array:
			var entry: Array = entry_var
			if entry.size() > 0 and _variants_equal(entry[0], expected):
				return true
	return false


func _signal_find_emission(cap: Dictionary, expected_first: Variant) -> Array:
	var all_args_var: Variant = cap.get("args", [])
	if not (all_args_var is Array):
		return []
	var all_args: Array = all_args_var
	for i: int in range(all_args.size() - 1, -1, -1):
		var entry_var: Variant = all_args[i]
		if entry_var is Array:
			var entry: Array = entry_var
			if entry.size() > 0 and _variants_equal(entry[0], expected_first):
				return entry
	return []


func _container_has_id(container: Variant, target_id: Variant) -> bool:
	var target_str: String = _as_str(target_id)
	if container is Array:
		var arr: Array = container
		for item: Variant in arr:
			if _variants_equal(item, target_id):
				return true
		return false
	if container is PackedStringArray:
		var psa: PackedStringArray = container
		for item_s: String in psa:
			if item_s == target_str:
				return true
		return false
	if container is Dictionary:
		var dict: Dictionary = container
		for k: Variant in dict.keys():
			if _variants_equal(k, target_id):
				var v: Variant = dict.get(k, null)
				if v is bool:
					return v
				return v != null
		return false
	return false


func _read_grit_tokens(gs: Node, ctx: String) -> float:
	var res: Dictionary = _read_state(
		gs,
		[&"get_grit_tokens", &"get_credits", &"get_tokens"],
		["grit_tokens", "credits", "tokens"],
		ctx,
		false
	)
	if bool(res.get("found", false)):
		return _as_float(res.get("value", NAN))
	var d_res: Dictionary = _invoke_contract(gs, [&"to_dict", &"serialize"], [[]], ctx, false)
	if bool(d_res.get("ok", false)) and d_res.get("value", null) is Dictionary:
		var d: Dictionary = d_res.get("value", {})
		for k: String in ["grit_tokens", "credits", "tokens"]:
			if d.has(k):
				return _as_float(d.get(k, NAN))
	fail("[%s] Unable to read Grit Tokens balance from GameState" % ctx)
	return NAN


func _check_unlock(gs: Node, domain: String, item_id: StringName) -> bool:
	var check_methods: Array = []
	var prop_keys: Array = []
	if domain == "weapon":
		check_methods = [&"is_weapon_unlocked", &"has_weapon", &"is_unlocked"]
		prop_keys = ["unlocked_weapons", "weapons_unlocked", "weapons"]
	elif domain == "vehicle":
		check_methods = [&"is_vehicle_unlocked", &"has_vehicle", &"is_unlocked"]
		prop_keys = ["unlocked_vehicles", "vehicles_unlocked", "vehicles", "registered_vehicles"]
	elif domain == "quickhack":
		check_methods = [&"is_quickhack_unlocked", &"has_quickhack", &"is_hack_unlocked", &"is_unlocked"]
		prop_keys = ["unlocked_quickhacks", "quickhacks_unlocked", "unlocked_hacks", "quickhacks"]
	elif domain == "upgrade":
		check_methods = [&"has_upgrade", &"is_upgrade_owned", &"is_upgrade_unlocked"]
		prop_keys = ["upgrades", "garage_upgrades", "owned_upgrades", "vehicle_upgrades"]
	elif domain == "audio_log":
		check_methods = [&"has_audio_log", &"is_audio_log_collected"]
		prop_keys = ["collected_audio_logs", "audio_logs", "found_audio_logs"]

	var inv: Dictionary = _invoke_contract(gs, check_methods, [[item_id], [str(item_id)]], "unlock_" + domain, false)
	if bool(inv.get("ok", false)) and inv.get("value", null) is bool:
		return bool(inv.get("value", false))

	var st: Dictionary = _read_state(gs, [], prop_keys, "unlock_prop_" + domain, false)
	if bool(st.get("found", false)):
		return _container_has_id(st.get("value", null), item_id)

	var d_res: Dictionary = _invoke_contract(gs, [&"to_dict", &"serialize"], [[]], "unlock_dict_" + domain, false)
	if bool(d_res.get("ok", false)) and d_res.get("value", null) is Dictionary:
		var d: Dictionary = d_res.get("value", {})
		for k_var: Variant in prop_keys:
			var k: String = _as_str(k_var)
			if d.has(k):
				return _container_has_id(d.get(k, null), item_id)
	return false


func _read_ending_id(gs: Node) -> String:
	var st: Dictionary = _read_state(
		gs,
		[&"get_ending_choice", &"get_ending_id", &"get_active_ending", &"get_completed_ending"],
		["ending_choice", "ending_id", "active_ending", "completed_ending", "ending"],
		"read_ending",
		false
	)
	if bool(st.get("found", false)):
		return _as_str(st.get("value", ""))
	var d_res: Dictionary = _invoke_contract(gs, [&"to_dict", &"serialize"], [[]], "read_ending_dict", false)
	if bool(d_res.get("ok", false)) and d_res.get("value", null) is Dictionary:
		var d: Dictionary = d_res.get("value", {})
		for k: String in ["ending_choice", "ending_id", "active_ending", "completed_ending", "ending"]:
			if d.has(k):
				return _as_str(d.get(k, ""))
	return ""


func _read_provost_unlocked(gs: Node, mm: Node) -> Dictionary:
	var hosts: Array = [gs, mm]
	var getters: Array = [&"is_provost_wheel_unlocked", &"is_provost_sandbox_unlocked", &"has_provost_command_wheel", &"is_provost_unlocked"]
	var props: Array = ["provost_wheel_unlocked", "provost_command_wheel_unlocked", "provost_sandbox_unlocked", "provost_unlocked"]
	for h_var: Variant in hosts:
		if _is_valid_obj(h_var):
			var st: Dictionary = _read_state(h_var, getters, props, "read_provost", false)
			if bool(st.get("found", false)):
				return {"found": true, "value": _as_bool(st.get("value", false))}
	if _is_valid_obj(gs) and gs.has_method(&"get_mission_flag"):
		var mf_prop: Variant = gs.get("mission_flags") if _has_property(gs, "mission_flags") else null
		if mf_prop is Dictionary and (mf_prop as Dictionary).has("provost_wheel_unlocked"):
			return {"found": true, "value": _as_bool(gs.call(&"get_mission_flag", "provost_wheel_unlocked", false))}
	var d_res: Dictionary = _invoke_contract(gs, [&"to_dict", &"serialize"], [[]], "read_provost_dict", false)
	if bool(d_res.get("ok", false)) and d_res.get("value", null) is Dictionary:
		var d: Dictionary = d_res.get("value", {})
		for k_var: Variant in props:
			var k: String = _as_str(k_var)
			if d.has(k):
				return {"found": true, "value": _as_bool(d.get(k, false))}
		var mf_v: Variant = d.get("mission_flags", null)
		if mf_v is Dictionary and (mf_v as Dictionary).has("provost_wheel_unlocked"):
			return {"found": true, "value": _as_bool((mf_v as Dictionary).get("provost_wheel_unlocked", false))}
	return {"found": false, "value": false}


func _invoke_provost_op(
	hosts: Array,
	dedicated_methods: Array,
	cmd_ids: Array,
	spawn_pos: Vector3,
	ctx: String
) -> Dictionary:
	var dispatchers: Array = [&"execute_provost_command", &"trigger_provost_command"]
	for h_var: Variant in hosts:
		if not _is_valid_obj(h_var):
			continue
		var ded_res: Dictionary = _invoke_contract(h_var, dedicated_methods, [[spawn_pos], []], ctx + ".dedicated", false)
		if bool(ded_res.get("ok", false)):
			if bool(ded_res.get("is_void", false)) or _is_truthy_result(ded_res.get("value", null)):
				return ded_res
		for disp_v: Variant in dispatchers:
			var disp_sn: StringName = StringName(_as_str(disp_v))
			if not (h_var as Object).has_method(disp_sn):
				continue
			for cid_v: Variant in cmd_ids:
				var cid: StringName = cid_v
				var cid_s: String = str(cid)
				var disp_res: Dictionary = _invoke_contract(
					h_var,
					[disp_sn],
					[[cid, spawn_pos], [cid_s, spawn_pos], [cid], [cid_s]],
					ctx + "." + cid_s,
					false
				)
				if bool(disp_res.get("ok", false)):
					if bool(disp_res.get("is_void", false)) or _is_truthy_result(disp_res.get("value", null)):
						return disp_res
	return {"ok": false, "method": &"", "value": null, "is_void": false}


func _read_heat_stars(cd: Node, gs: Node, ctx: String) -> int:
	var st: Dictionary = _read_state(
		cd,
		[&"get_heat_stars", &"get_stars", &"get_wanted_stars", &"get_wanted_level"],
		["heat_stars", "stars", "wanted_stars", "wanted_level"],
		ctx,
		false
	)
	if bool(st.get("found", false)):
		return int(_as_float(st.get("value", -1.0), -1.0))
	if gs != null:
		var st_gs: Dictionary = _read_state(
			gs,
			[&"get_heat_stars", &"get_stars", &"get_wanted_stars"],
			["heat_stars", "stars", "wanted_stars"],
			ctx,
			false
		)
		if bool(st_gs.get("found", false)):
			return int(_as_float(st_gs.get("value", -1.0), -1.0))
	fail("[%s] Unable to read Heat star level from CampusDirector/GameState" % ctx)
	return -1


func _read_heat_score(cd: Node, gs: Node, ctx: String) -> float:
	var st: Dictionary = _read_state(
		cd,
		[&"get_heat_score", &"get_heat"],
		["heat_score", "heat"],
		ctx,
		false
	)
	if bool(st.get("found", false)):
		return _as_float(st.get("value", NAN))
	if gs != null:
		var st_gs: Dictionary = _read_state(
			gs,
			[&"get_heat_score", &"get_heat"],
			["heat_score", "heat"],
			ctx,
			false
		)
		if bool(st_gs.get("found", false)):
			return _as_float(st_gs.get("value", NAN))
	fail("[%s] Unable to read continuous heat_score from CampusDirector/GameState" % ctx)
	return NAN


func _sync_heat_environment(
	cd: Node,
	gs: Node,
	heat_val: float,
	in_tunnels: bool,
	in_cryo: bool,
	pos: Vector3,
	zone_id: StringName,
	ctx: String
) -> void:
	if heat_val >= 0.0:
		var cd_set: Dictionary = _invoke_contract(cd, [&"set_heat_score", &"set_heat"], [[heat_val]], ctx + ".cd_heat", false)
		if not bool(cd_set.get("ok", false)) and gs != null:
			_invoke_contract(gs, [&"set_heat_score", &"set_heat"], [[heat_val]], ctx + ".gs_heat", false)
		elif gs != null:
			var gs_cur: float = _as_float(_read_state(gs, [&"get_heat_score"], ["heat_score"], ctx + ".gs_chk", false).get("value", NAN))
			if is_nan(gs_cur) or not is_equal_approx(gs_cur, heat_val):
				_invoke_contract(gs, [&"set_heat_score", &"set_heat"], [[heat_val]], ctx + ".gs_heat_sync", false)
	if cd != null:
		_invoke_contract(cd, [&"set_in_steam_tunnels", &"set_in_tunnels"], [[in_tunnels]], ctx + ".cd_tunnels", false)
		_invoke_contract(cd, [&"set_in_cryo_fog"], [[in_cryo]], ctx + ".cd_cryo", false)
		if zone_id != &"":
			_invoke_contract(cd, [&"set_player_zone"], [[zone_id], [str(zone_id)]], ctx + ".cd_zone", false)
		_invoke_contract(cd, [&"set_player_position", &"update_player_position"], [[pos]], ctx + ".cd_pos", false)
	if gs != null:
		_write_state(gs, [&"set_in_steam_tunnels"], ["is_in_steam_tunnels"], in_tunnels, ctx + ".gs_tunnels", false)
		_write_state(gs, [&"set_in_cryo_fog"], ["is_in_cryo_fog"], in_cryo, ctx + ".gs_cryo", false)
		_write_state(gs, [&"set_player_position"], ["player_position"], pos, ctx + ".gs_pos", false)


func _reset_heat_clean(cd: Node, gs: Node, reset_director_full: bool = true) -> void:
	if cd != null:
		var did_full: bool = false
		if reset_director_full:
			var r_dir: Dictionary = _invoke_contract(
				cd,
				[&"reset_director", &"reset_state"],
				[[]],
				"reset_cd_full",
				false
			)
			did_full = bool(r_dir.get("ok", false))
		if not did_full:
			var r1: Dictionary = _invoke_contract(
				cd,
				[&"reset_heat", &"clear_heat", &"set_heat_score", &"set_heat"],
				[[], [0.0]],
				"reset_heat",
				false
			)
			if not bool(r1.get("ok", false)):
				_write_state(cd, [], ["heat_score", "heat"], 0.0, "reset_heat_prop", false)
			if reset_director_full:
				_invoke_contract(cd, [&"set_curse_disabled"], [[false]], "reset_curse_flag", false)
		_invoke_contract(cd, [&"set_in_steam_tunnels", &"set_in_tunnels"], [[false]], "reset_tunnels", false)
		_invoke_contract(cd, [&"set_in_cryo_fog"], [[false]], "reset_cryo", false)
	if gs != null:
		_invoke_contract(gs, [&"set_heat_score", &"set_heat", &"reset_heat"], [[0.0], []], "reset_gs_heat", false)
		_write_state(gs, [&"set_in_steam_tunnels"], ["is_in_steam_tunnels"], false, "reset_gs_tunnels", false)
		_write_state(gs, [&"set_in_cryo_fog"], ["is_in_cryo_fog"], false, "reset_gs_cryo", false)
		_write_state(gs, [&"set_player_position"], ["player_position"], Vector3(145.0, 0.0, -155.0), "reset_gs_pos", false)


func _reset_world_autoloads(gs: Node, cd: Node, mm: Node) -> void:
	if gs != null:
		_invoke_contract(
			gs,
			[&"reset_for_campaign", &"reset_for_new_campaign", &"reset_state", &"reset"],
			[[]],
			"reset_gs",
			false
		)
	if mm != null:
		_invoke_contract(
			mm,
			[&"reset_for_new_campaign", &"reset_campaign", &"reset_state", &"reset", &"abort_current_mission", &"clear_active_mission"],
			[[]],
			"reset_mm",
			false
		)
		_invoke_contract(mm, [&"stop_side_activity", &"cancel_activity", &"abort_activity"], [[]], "reset_mm_side", false)
	_reset_heat_clean(cd, gs)


func _snapshot_game_state_dict(gs: Node) -> Dictionary:
	if gs == null or not is_instance_valid(gs):
		return {}
	var snap_res: Dictionary = _invoke_contract(gs, [&"to_dict", &"serialize"], [[]], "t4_snap_gs", false)
	if bool(snap_res.get("ok", false)) and snap_res.get("value", null) is Dictionary:
		return (snap_res.get("value", {}) as Dictionary).duplicate(true)
	return {}


func _restore_game_state_dict(gs: Node, snap: Dictionary, ctx: String) -> void:
	if gs != null and is_instance_valid(gs) and not snap.is_empty():
		_invoke_contract(gs, [&"from_dict", &"deserialize", &"load_from_dict"], [[snap.duplicate(true)]], ctx, false)


func _snapshot_graphics_preset(gfx_mgr: Node, gs: Node) -> StringName:
	if gfx_mgr != null and is_instance_valid(gfx_mgr):
		var pr_res: Dictionary = _invoke_contract(gfx_mgr, [&"get_preset_name", &"get_current_preset_name", &"get_active_preset"], [[]], "t4_snap_preset_m", false)
		if bool(pr_res.get("ok", false)):
			var pv: Variant = pr_res.get("value", null)
			if (pv is StringName or pv is String) and not _as_str(pv).is_empty():
				return StringName(_as_str(pv))
		var pr_prop: Dictionary = _read_state(gfx_mgr, [], ["current_preset_name", "preset_name", "active_preset"], "t4_snap_preset_p", false)
		if bool(pr_prop.get("found", false)):
			var ppv: Variant = pr_prop.get("value", null)
			if (ppv is StringName or ppv is String) and not _as_str(ppv).is_empty():
				return StringName(_as_str(ppv))
	if gs != null and is_instance_valid(gs):
		var gs_prop: Dictionary = _read_state(gs, [&"get_graphics_preset"], ["graphics_preset"], "t4_snap_preset_gs", false)
		if bool(gs_prop.get("found", false)):
			var gpv: Variant = gs_prop.get("value", null)
			if (gpv is StringName or gpv is String) and not _as_str(gpv).is_empty():
				return StringName(_as_str(gpv))
	return &""


func _restore_graphics_preset(gfx_mgr: Node, gs: Node, preset_name: StringName, ctx: String) -> void:
	if preset_name == &"":
		return
	var preset_str: String = String(preset_name)
	if gfx_mgr != null and is_instance_valid(gfx_mgr):
		var applied: Dictionary = _invoke_contract(
			gfx_mgr,
			[&"apply_preset_by_name", &"set_preset", &"switch_preset", &"apply_preset"],
			[[preset_name], [preset_str]],
			ctx,
			false
		)
		if not bool(applied.get("ok", false)) and gfx_mgr.has_method(&"preset_from_name"):
			var enum_v: Variant = gfx_mgr.call(&"preset_from_name", preset_name)
			if enum_v is int and int(enum_v) >= 0:
				_invoke_contract(gfx_mgr, [&"apply_preset"], [[int(enum_v)]], ctx + "_enum", false)
	if gs != null and is_instance_valid(gs):
		_write_state(gs, [&"set_graphics_preset"], ["graphics_preset", "preset"], preset_name, ctx + "_gs", false)


func _snapshot_music_base_db() -> float:
	var audio_synth: Node = get_autoload(&"AudioSynthesizer")
	if audio_synth != null and is_instance_valid(audio_synth) and _has_property(audio_synth, "_music_base_volume_db"):
		var bv: float = _as_float(audio_synth.get("_music_base_volume_db"), NAN)
		if is_finite(bv):
			return bv
	var music_idx: int = AudioServer.get_bus_index("Music_Synthwave")
	if music_idx >= 0:
		return AudioServer.get_bus_volume_db(music_idx)
	return -3.0


func _reset_advisor_and_audio_hygiene(fallback_music_db: float = NAN) -> void:
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if advisor != null and is_instance_valid(advisor):
		var adv_rst: Dictionary = _invoke_contract(advisor, [&"reset_session_state", &"reset_state"], [[]], "t4_reset_advisor", false)
		if not bool(adv_rst.get("ok", false)):
			_invoke_contract(advisor, [&"dismiss_current_cue", &"dismiss_current", &"dismiss"], [[]], "t4_dismiss_advisor", false)
			_invoke_contract(advisor, [&"reset_cooldowns", &"clear_cooldowns"], [[]], "t4_reset_advisor_cd", false)

	var music_base_db: float = fallback_music_db
	var audio_synth: Node = get_autoload(&"AudioSynthesizer")
	if audio_synth != null and is_instance_valid(audio_synth):
		_invoke_contract(audio_synth, [&"stop_advisor_voice"], [[]], "t4_stop_adv_voice", false)
		_invoke_contract(audio_synth, [&"stop_all"], [[]], "t4_stop_all_audio", false)

		for child_name: String in ["AureliusVocoder", "SynthVoicePool", "AdvisorVoicePlayer"]:
			var ch: Node = audio_synth.get_node_or_null(child_name)
			if ch != null and is_instance_valid(ch):
				_invoke_contract(ch, [&"stop_all", &"stop"], [[]], "t4_stop_child_" + child_name, false)

		if _has_property(audio_synth, "_music_base_volume_db"):
			var bv: float = _as_float(audio_synth.get("_music_base_volume_db"), NAN)
			if is_finite(bv):
				music_base_db = bv

		if _has_property(audio_synth, "_duck_sources"):
			var ds_val: Variant = audio_synth.get("_duck_sources")
			if ds_val is Dictionary:
				(ds_val as Dictionary).clear()

		var reset_props: Dictionary = {
			"is_music_ducked": false,
			"_current_duck_db": 0.0,
			"_target_duck_db": 0.0,
			"_applied_duck_db": 0.0,
			"_advisor_logical_playing": false,
			"_advisor_remaining_sec": 0.0,
			"_current_advisor_clip_id": &"",
			"current_radio_station": "",
			"_boss_intensity_floor": 0,
			"_current_heat_stars": 0,
			"current_music_intensity": 0,
		}
		for pk: Variant in reset_props.keys():
			var p_str: String = _as_str(pk)
			if _has_property(audio_synth, p_str):
				audio_synth.set(p_str, reset_props[pk])

		_invoke_contract(audio_synth, [&"unduck_music"], [[0.0], []], "t4_unduck_music", false)

	var music_idx: int = AudioServer.get_bus_index("Music_Synthwave")
	if music_idx >= 0:
		var restore_db: float = music_base_db if is_finite(music_base_db) else -3.0
		AudioServer.set_bus_volume_db(music_idx, restore_db)


func _create_test_ground(sandbox: Node3D, center: Vector3 = Vector3.ZERO, size_xz: float = 240.0) -> StaticBody3D:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.name = "Tier4TestGround"
	ground.collision_layer = 0x01
	ground.collision_mask = 0x00
	ground.position = Vector3(center.x, center.y - 0.5, center.z)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(size_xz, 1.0, size_xz)
	col.shape = box
	ground.add_child(col)
	sandbox.add_child(ground)
	return ground


func _instantiate_script_object(res_path: String, sandbox: Node3D, ctx: String, required: bool = true) -> Object:
	var res: Resource = load_res(res_path)
	if not assert_not_null(res, "[%s] Resource must load: %s" % [ctx, res_path]):
		return null
	if res is PackedScene:
		var inst: Node = (res as PackedScene).instantiate()
		if inst != null and sandbox != null:
			sandbox.add_child(inst)
		return inst
	if res is Script:
		var scr: Script = res as Script
		if not scr.can_instantiate():
			if required:
				fail("[%s] Script at %s cannot be instantiated (can_instantiate() == false)" % [ctx, res_path])
			return null
		var obj: Variant = scr.new()
		if obj is Node and sandbox != null:
			sandbox.add_child(obj as Node)
		if obj is Object:
			return obj as Object
	if required:
		fail("[%s] Resource at %s is neither PackedScene nor instantiable Script" % [ctx, res_path])
	return null


func _collect_descendants(root: Node, out_list: Array) -> void:
	if not _is_valid_obj(root):
		return
	for child: Node in root.get_children():
		out_list.append(child)
		_collect_descendants(child, out_list)


func _read_constant_from_script(res_path: String, const_names: Array) -> Dictionary:
	var res: Resource = load_res(res_path)
	if res == null:
		return {"found": false, "value": null}
	if res is Script:
		var scr: Script = res
		var cmap: Dictionary = scr.get_script_constant_map()
		for cname_var: Variant in const_names:
			var cname: String = _as_str(cname_var)
			if cmap.has(cname):
				return {"found": true, "value": cmap.get(cname, null)}
		for cname_var: Variant in const_names:
			var cname2: String = _as_str(cname_var)
			var val: Variant = scr.get(cname2)
			if val != null:
				return {"found": true, "value": val}
	return {"found": false, "value": null}


# ==============================================================================
# W01: FULL STORY CAMPAIGN M01-M06 + ENDING A (HARD RESET / DECOMMISSIONING)
# ==============================================================================

func _test_w01_full_campaign_ending_a() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w01_body(captures)
	_disconnect_all(captures)
	var mm_clean: Node = get_autoload(&"MissionManager")
	var cd_clean: Node = get_autoload(&"CampusDirector")
	_reset_world_autoloads(null, cd_clean, mm_clean)
	_restore_game_state_dict(gs_clean, orig_gs, "W01.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _w01_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var mission_mgr: Node = get_autoload(&"MissionManager")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(event_bus, "[W01] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W01] GameState autoload required"):
		return
	if not assert_not_null(mission_mgr, "[W01] MissionManager autoload required"):
		return
	if not assert_not_null(campus_dir, "[W01] CampusDirector autoload required"):
		return
	if not assert_not_null(advisor, "[W01] ProfessorWittAdvisor autoload required"):
		return

	var req_files: Array = [
		"res://missions/MissionCatalog.gd",
		"res://missions/M01_DeadWeekWakeup.gd",
		"res://missions/M02_GrandTheftBoilermaker.gd",
		"res://missions/M03_SilentStudyWalc.gd",
		"res://missions/M04_MidnightFountainRun.gd",
		"res://missions/M05_ZeroDayLawson.gd",
		"res://missions/M06_UnderTheBellTower.gd",
		"res://entities/interactables/MissionCorona.tscn",
	]
	for rf_var: Variant in req_files:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W01] Required campaign file missing: " + rf):
			return

	var sandbox: Node3D = get_test_sandbox()
	var corona: Node = instantiate_scene("res://entities/interactables/MissionCorona.tscn", sandbox)
	if assert_not_null(corona, "[W01] MissionCorona.tscn must instantiate"):
		assert_true(has_mesh_geometry(corona), "[W01] MissionCorona must contain visible mesh geometry")
		assert_true(has_collision_shape(corona), "[W01] MissionCorona must contain a Jolt trigger CollisionShape3D")

	_reset_world_autoloads(game_state, campus_dir, mission_mgr)
	await step_frames(1)

	var cap_started: Dictionary = _track_capture(captures, event_bus, &"mission_started")
	var cap_obj: Dictionary = _track_capture(captures, event_bus, &"mission_objective_updated")
	var cap_completed: Dictionary = _track_capture(captures, event_bus, &"mission_completed")
	var cap_grit: Dictionary = _track_capture(captures, event_bus, &"grit_tokens_changed")
	var cap_ending: Dictionary = _track_capture(captures, event_bus, &"ending_triggered")
	var cap_advisor: Dictionary = _track_capture(captures, event_bus, &"advisor_message")

	var start_grit: float = _read_grit_tokens(game_state, "W01.start_grit")
	if is_nan(start_grit):
		return

	var campaign_specs: Array = [
		{
			"id": &"M01_dead_week_wakeup",
			"steps": [&"EQUIP_RIG", &"BREACH_DOOR", &"CLEAR_COURTYARD", &"HACK_BLUELIGHT", &"REACH_MOTOR_POOL"],
			"reward": 250,
			"unlocks": [["vehicle", &"veh_turbo_gator"]],
		},
		{
			"id": &"M02_grand_theft_boilermaker",
			"steps": [&"CLIMB_PMU_SPIRE", &"ZIPLINE_TO_STATE", &"INFILTRATE_CHECKPOINT", &"HIJACK_INTERCEPTOR", &"SMASH_AND_EVADE"],
			"reward": 500,
			"unlocks": [["vehicle", &"veh_pupd_interceptor"], ["weapon", &"cryo_scatter_12"]],
		},
		{
			"id": &"M03_silent_study_walc",
			"steps": [&"ENTER_WALC", &"NEUTRALIZE_ACOUSTIC_GRID", &"DOWNLOAD_WEIGHTS", &"EXFILTRATE_TO_TUNNELS"],
			"reward": 750,
			"unlocks": [["quickhack", &"hack_iff_frenzy"]],
		},
		{
			"id": &"M04_midnight_fountain_run",
			"steps": [&"ENTER_CRYO_FOG", &"PLANT_THERMITE_CHARGES", &"SURVIVE_SCHOOL_SPIRIT"],
			"reward": 1000,
			"unlocks": [["weapon", &"lorentz_railgun"]],
		},
		{
			"id": &"M05_zero_day_lawson",
			"steps": [&"ATTACH_SHUNTS", &"HOLD_THE_LINE", &"BOARD_THE_SPECIAL", &"RAM_THE_BARRICADES"],
			"reward": 1500,
			"unlocks": [["vehicle", &"veh_boilermaker_special"]],
		},
		{
			"id": &"M06_under_the_bell_tower",
			"steps": [&"SHATTER_RESONANCE_RELAYS", &"DEFEAT_PETE_OMEGA", &"DESCEND_INTO_NEXUS"],
			"reward": 0,
			"unlocks": [],
		},
	]

	for spec_var: Variant in campaign_specs:
		var spec: Dictionary = spec_var
		var mid: StringName = spec.get("id", &"")
		var mid_str: String = str(mid)
		var grit_before: float = _read_grit_tokens(game_state, "W01.pre_" + mid_str)
		var obj_before: int = int(cap_obj.get("count", 0))

		var start_res: Dictionary = _invoke_contract(
			mission_mgr,
			[&"start_mission", &"begin_mission", &"activate_mission", &"trigger_mission_corona"],
			[[mid], [mid_str]],
			"W01.start_" + mid_str,
			true
		)
		if not bool(start_res.get("ok", false)):
			return
		await step_frames(2)

		assert_true(_signal_has_first_arg(cap_started, mid), "[W01] mission_started must emit for " + mid_str)

		var steps_arr: Array = spec.get("steps", [])
		for step_var: Variant in steps_arr:
			var sid: StringName = step_var
			var step_res: Dictionary = _invoke_contract(
				mission_mgr,
				[&"complete_current_step", &"advance_step", &"complete_step", &"notify_step_completed", &"advance_objective"],
				[[sid], [str(sid)], [mid, sid], [mid_str, str(sid)], []],
				"W01.step_" + str(sid),
				true
			)
			if not bool(step_res.get("ok", false)):
				return
			await step_frames(2)

		var obj_after: int = int(cap_obj.get("count", 0))
		assert_gt(float(obj_after), float(obj_before), "[W01] mission_objective_updated must advance during " + mid_str)

		var expected_reward: int = int(spec.get("reward", 0))
		if expected_reward > 0:
			assert_true(_signal_has_first_arg(cap_completed, mid), "[W01] mission_completed must emit for " + mid_str)
			var comp_args: Array = _signal_find_emission(cap_completed, mid)
			if assert_ge(float(comp_args.size()), 2.0, "[W01] mission_completed must carry reward_credits for " + mid_str):
				assert_eq(int(_as_float(comp_args[1], -1.0)), expected_reward, "[W01] Exact Grit reward mismatch for " + mid_str)
			var grit_after: float = _read_grit_tokens(game_state, "W01.post_" + mid_str)
			assert_ge(grit_after - grit_before, float(expected_reward), "[W01] GameState Grit Tokens must rise by >= %d after %s" % [expected_reward, mid_str])

		var unlocks_arr: Array = spec.get("unlocks", [])
		for u_var: Variant in unlocks_arr:
			var pair: Array = u_var
			var u_domain: String = _as_str(pair[0])
			var u_id: StringName = pair[1]
			assert_true(
				_check_unlock(game_state, u_domain, u_id),
				"[W01] Completing %s must unlock %s '%s'" % [mid_str, u_domain, str(u_id)]
			)

	# Verify all objective waypoints emitted were finite Vector3s
	var all_obj_args: Array = cap_obj.get("args", [])
	for obj_em_var: Variant in all_obj_args:
		if obj_em_var is Array:
			var obj_em: Array = obj_em_var
			if obj_em.size() >= 4 and obj_em[3] is Vector3:
				var wp: Vector3 = obj_em[3]
				assert_true(wp.is_finite(), "[W01] Objective waypoint must be finite Vector3")

	var grit_after_m05: float = _read_grit_tokens(game_state, "W01.post_m05")
	assert_ge(grit_after_m05 - start_grit, 4000.0, "[W01] Cumulative M01-M05 Grit Tokens must be >= 4000")
	assert_ge(int(cap_grit.get("count", 0)), 5, "[W01] grit_tokens_changed must emit across M01-M05 rewards")

	# Final Choice: Ending A (Hard Reset / Decommissioning Semester)
	var end_a_res: Dictionary = _invoke_contract(
		mission_mgr,
		[&"select_ending", &"choose_ending", &"trigger_ending", &"submit_final_choice", &"complete_ending"],
		[[&"ending_a_hard_reset"], ["ending_a_hard_reset"]],
		"W01.ending_a",
		true
	)
	if not bool(end_a_res.get("ok", false)):
		return
	await step_frames(3)

	assert_true(_signal_has_first_arg(cap_ending, &"ending_a_hard_reset"), "[W01] ending_triggered must emit ending_a_hard_reset")
	assert_true(_signal_has_first_arg(cap_completed, &"M06_under_the_bell_tower"), "[W01] M06_under_the_bell_tower must complete on Ending A")
	assert_eq(_read_ending_id(game_state), "ending_a_hard_reset", "[W01] GameState must persist ending_a_hard_reset")

	var provost_a: Dictionary = _read_provost_unlocked(game_state, mission_mgr)
	if bool(provost_a.get("found", false)):
		assert_false(bool(provost_a.get("value", true)), "[W01] Ending A must NOT unlock Provost Command Wheel")
	else:
		fail("[W01] Unable to verify Provost Command Wheel lock status on GameState/MissionManager")

	# Verify Panopticon Laser / Bell Tower Curse is extinguished after Ending A
	_reset_heat_clean(campus_dir, game_state, false)
	var curse_flag: Dictionary = _read_state(
		campus_dir,
		[&"is_panopticon_disabled", &"is_curse_extinguished", &"is_bell_tower_extinguished", &"is_curse_active"],
		["panopticon_disabled", "curse_extinguished", "bell_tower_curse_disabled", "bell_tower_curse_active", "panopticon_active"],
		"W01.curse_extinguished",
		false
	)
	var arch_check: Dictionary = _invoke_contract(
		campus_dir,
		[&"check_bell_tower_curse", &"evaluate_bell_tower_arch", &"check_under_bell_tower"],
		[[Vector3.ZERO]],
		"W01.arch_after_ending_a",
		false
	)
	if bool(arch_check.get("ok", false)):
		var post_stars: int = _read_heat_stars(campus_dir, game_state, "W01.post_ending_a_stars")
		assert_lt(float(post_stars), 5.0, "[W01] After Ending A, walking under Bell Tower (0,0,0) must NOT trigger 5-star Curse")
	elif bool(curse_flag.get("found", false)):
		var gs_curse_off: Dictionary = _read_state(
			campus_dir,
			[&"is_panopticon_disabled", &"is_curse_extinguished", &"is_bell_tower_extinguished"],
			["panopticon_disabled", "curse_extinguished", "bell_tower_curse_disabled"],
			"W01.curse_off_check",
			false
		)
		if bool(gs_curse_off.get("found", false)):
			assert_true(_as_bool(gs_curse_off.get("value", false)), "[W01] Panopticon/Curse must be disabled after Ending A")
		else:
			assert_false(_as_bool(curse_flag.get("value", true)), "[W01] Panopticon/Curse active flag must be false after Ending A")
	else:
		var mf_curse: Variant = safe_call(game_state, &"get_mission_flag", ["curse_disabled", null], null)
		if mf_curse is bool:
			assert_true(bool(mf_curse), "[W01] GameState mission_flags['curse_disabled'] must be true after Ending A")
		else:
			var gs_flag: Dictionary = _read_state(
				game_state,
				[&"is_panopticon_disabled", &"is_curse_extinguished"],
				["panopticon_disabled", "curse_extinguished", "panopticon_extinguished"],
				"W01.gs_curse_off",
				true
			)
			if bool(gs_flag.get("found", false)):
				assert_true(_as_bool(gs_flag.get("value", false)), "[W01] GameState must record Panopticon extinguished in Ending A")

	# Verify Professor Witt campaign cues across acts
	var clip_ids_var: Variant = safe_call(advisor, &"get_all_clip_ids", [], [])
	var witt_campaign_cues: Array = [
		&"witt_m01_wakeup", &"witt_m01_complete", &"witt_m02_spire",
		&"witt_m03_walc_stealth", &"witt_m03_vance_reveal", &"witt_m04_fountain_pete",
		&"witt_m05_lawson_siege", &"witt_m06_final_choice",
	]
	for cue_var: Variant in witt_campaign_cues:
		var cue_id: StringName = cue_var
		assert_true(_container_has_id(clip_ids_var, cue_id), "[W01] ProfessorWittAdvisor missing campaign cue: " + str(cue_id))
	assert_ge(int(cap_advisor.get("count", 0)), 1, "[W01] Professor Witt advisor_message must fire organically during M01-M06 campaign")
	var calm_tex: Variant = safe_call(advisor, &"get_portrait_texture", [&"calm"], null)
	var enc_tex: Variant = safe_call(advisor, &"get_portrait_texture", [&"encouraging"], null)
	assert_true(calm_tex is Texture2D, "[W01] Witt 'calm' portrait must be a valid Texture2D")
	assert_true(enc_tex is Texture2D, "[W01] Witt 'encouraging' portrait must be a valid Texture2D")


# ==============================================================================
# W02: M06 -> ENDING B (ROOT ACCESS / PROVOST SANDBOX + PROVOST COMMAND WHEEL)
# ==============================================================================

func _test_w02_m06_ending_b_provost_sandbox() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w02_body(captures)
	_disconnect_all(captures)
	var mm_clean: Node = get_autoload(&"MissionManager")
	var cd_clean: Node = get_autoload(&"CampusDirector")
	_reset_world_autoloads(null, cd_clean, mm_clean)
	_restore_game_state_dict(gs_clean, orig_gs, "W02.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _w02_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var mission_mgr: Node = get_autoload(&"MissionManager")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(event_bus, "[W02] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W02] GameState autoload required"):
		return
	if not assert_not_null(mission_mgr, "[W02] MissionManager autoload required"):
		return
	if not assert_not_null(campus_dir, "[W02] CampusDirector autoload required"):
		return
	if not assert_not_null(advisor, "[W02] ProfessorWittAdvisor autoload required"):
		return

	for rf_var: Variant in [
		"res://missions/M06_UnderTheBellTower.gd",
		"res://missions/FreeRoamActivities.gd",
		"res://entities/enemies/PeteOmegaBoss.tscn",
	]:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W02] Required Ending B file missing: " + rf):
			return

	var sandbox: Node3D = get_test_sandbox()
	_create_test_ground(sandbox, Vector3.ZERO, 260.0)

	# Pre-ending negative guard: Provost Command Wheel MUST be locked before Ending B
	_reset_world_autoloads(game_state, campus_dir, mission_mgr)
	await step_frames(1)

	var pre_provost: Dictionary = _read_provost_unlocked(game_state, mission_mgr)
	if bool(pre_provost.get("found", false)):
		assert_false(bool(pre_provost.get("value", true)), "[W02] Provost Command Wheel must be LOCKED prior to Ending B")
	else:
		fail("[W02] Provost Command Wheel unlock status must be inspectable on GameState/MissionManager")

	# Satisfy Conflict A campaign ordering lock: seed M01-M05 prerequisites before launching M06
	for prereq_id: StringName in [
		&"M01_dead_week_wakeup",
		&"M02_grand_theft_boilermaker",
		&"M03_silent_study_walc",
		&"M04_midnight_fountain_run",
		&"M05_zero_day_lawson",
	]:
		_invoke_contract(game_state, [&"mark_mission_completed"], [[prereq_id]], "W02.seed_prereq", false)

	var cap_started: Dictionary = _track_capture(captures, event_bus, &"mission_started")
	var cap_obj: Dictionary = _track_capture(captures, event_bus, &"mission_objective_updated")
	var cap_completed: Dictionary = _track_capture(captures, event_bus, &"mission_completed")
	var cap_ending: Dictionary = _track_capture(captures, event_bus, &"ending_triggered")

	var start_res: Dictionary = _invoke_contract(
		mission_mgr,
		[&"start_mission", &"begin_mission", &"activate_mission", &"trigger_mission_corona"],
		[[&"M06_under_the_bell_tower"], ["M06_under_the_bell_tower"]],
		"W02.start_m06",
		true
	)
	if not bool(start_res.get("ok", false)):
		return
	await step_frames(2)
	assert_true(_signal_has_first_arg(cap_started, &"M06_under_the_bell_tower"), "[W02] mission_started must emit for M06_under_the_bell_tower")

	for step_var: Variant in [&"SHATTER_RESONANCE_RELAYS", &"DEFEAT_PETE_OMEGA", &"DESCEND_INTO_NEXUS"]:
		var sid: StringName = step_var
		var st_res: Dictionary = _invoke_contract(
			mission_mgr,
			[&"complete_current_step", &"advance_step", &"complete_step", &"notify_step_completed", &"advance_objective"],
			[[sid], [str(sid)], [&"M06_under_the_bell_tower", sid], []],
			"W02.step_" + str(sid),
			true
		)
		if not bool(st_res.get("ok", false)):
			return
		await step_frames(2)

	assert_ge(int(cap_obj.get("count", 0)), 1, "[W02] M06 must emit objective updates before FINAL_SUBMISSION")

	var end_b_res: Dictionary = _invoke_contract(
		mission_mgr,
		[&"select_ending", &"choose_ending", &"trigger_ending", &"submit_final_choice", &"complete_ending"],
		[[&"ending_b_root_access"], ["ending_b_root_access"]],
		"W02.ending_b",
		true
	)
	if not bool(end_b_res.get("ok", false)):
		return
	await step_frames(3)

	assert_true(_signal_has_first_arg(cap_ending, &"ending_b_root_access"), "[W02] ending_triggered must emit ending_b_root_access")
	assert_true(_signal_has_first_arg(cap_completed, &"M06_under_the_bell_tower"), "[W02] M06_under_the_bell_tower must complete on Ending B")
	assert_eq(_read_ending_id(game_state), "ending_b_root_access", "[W02] GameState must persist ending_b_root_access")

	var witt_clips_w02: Variant = safe_call(advisor, &"get_all_clip_ids", [], [])
	assert_true(_container_has_id(witt_clips_w02, &"witt_m06_final_choice"), "[W02] ProfessorWittAdvisor must register witt_m06_final_choice cue")
	assert_true(safe_call(advisor, &"get_portrait_texture", [&"concerned"], null) is Texture2D, "[W02] ProfessorWittAdvisor 'concerned' portrait must be a valid Texture2D")

	var post_provost: Dictionary = _read_provost_unlocked(game_state, mission_mgr)
	if bool(post_provost.get("found", false)):
		assert_true(bool(post_provost.get("value", false)), "[W02] Ending B must UNLOCK Provost Command Wheel")

	# Prepare Provost Command Wheel hosts (MissionManager, FreeRoamActivities, CampusDirector, GameState)
	var freeroam_obj: Object = _instantiate_script_object("res://missions/FreeRoamActivities.gd", sandbox, "W02.freeroam", false)
	var hosts: Array = [mission_mgr, campus_dir, game_state]
	if freeroam_obj != null:
		hosts.insert(1, freeroam_obj)

	_reset_heat_clean(campus_dir, game_state, false)

	# 1. Summon Gold Star-Stalkers (multi-ID retry + void-return safe; must NOT cause hostile heat spike)
	var op1_res: Dictionary = _invoke_provost_op(
		hosts,
		[&"summon_gold_stalkers", &"provost_summon_stalkers", &"summon_provost_stalkers"],
		[&"summon_stalkers", &"gold_star_stalkers", &"summon_gold_stalkers"],
		Vector3(0.0, 0.5, 25.0),
		"W02.provost_stalkers"
	)
	assert_true(bool(op1_res.get("ok", false)), "[W02] Must expose working Provost Command Wheel operation: Summon Gold Star-Stalkers")
	await step_frames(2)
	var heat_after_summon: int = _read_heat_stars(campus_dir, game_state, "W02.heat_after_summon")
	assert_eq(heat_after_summon, 0, "[W02] Summoning friendly Gold Star-Stalkers under Ending B must NOT spike hostile Heat")

	# 2. Call Locomotive VII
	var op2_res: Dictionary = _invoke_provost_op(
		hosts,
		[&"call_locomotive_vii", &"provost_call_locomotive"],
		[&"call_locomotive", &"locomotive_vii", &"call_locomotive_vii"],
		Vector3(0.0, 0.8, 60.0),
		"W02.provost_locomotive"
	)
	assert_true(bool(op2_res.get("ok", false)), "[W02] Must expose working Provost Command Wheel operation: Call Locomotive VII")

	# 3. Trigger Cryo-Eruption
	var op3_res: Dictionary = _invoke_provost_op(
		hosts,
		[&"trigger_cryo_eruption", &"provost_cryo_eruption"],
		[&"cryo_eruption", &"fountain_cryo_eruption", &"trigger_cryo_eruption"],
		Vector3(35.0, 0.0, -175.0),
		"W02.provost_cryo"
	)
	assert_true(bool(op3_res.get("ok", false)), "[W02] Must expose working Provost Command Wheel operation: Trigger Cryo-Eruption")

	# Step Jolt physics ticks and confirm all sandbox Node3D transforms remain finite
	await step_physics(10)
	var desc_nodes: Array = []
	_collect_descendants(sandbox, desc_nodes)
	for n_var: Variant in desc_nodes:
		if n_var is Node3D:
			var n3d: Node3D = n_var
			assert_true(_transform_is_finite(n3d.global_transform), "[W02] Spawned Provost sandbox node has non-finite transform: " + n3d.name)


# ==============================================================================
# W03: FREE-ROAM SANDBOX FULL LOOP + ALL 4 REPEATABLE SIDE ACTIVITIES
# ==============================================================================

func _test_w03_freeroam_sandbox_side_activities() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w03_body(captures)
	_disconnect_all(captures)
	var mm_clean: Node = get_autoload(&"MissionManager")
	if mm_clean != null:
		_invoke_contract(mm_clean, [&"stop_side_activity", &"cancel_activity", &"abort_activity"], [[]], "W03.teardown_side", false)
	var cd_clean: Node = get_autoload(&"CampusDirector")
	_reset_heat_clean(cd_clean, null)
	_restore_game_state_dict(gs_clean, orig_gs, "W03.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _w03_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var mission_mgr: Node = get_autoload(&"MissionManager")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(event_bus, "[W03] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W03] GameState autoload required"):
		return
	if not assert_not_null(mission_mgr, "[W03] MissionManager autoload required"):
		return
	if not assert_not_null(advisor, "[W03] ProfessorWittAdvisor autoload required"):
		return

	for rf_var: Variant in [
		"res://ui/TitleScreen.tscn",
		"res://missions/FreeRoamActivities.gd",
		"res://missions/MissionCatalog.gd",
	]:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W03] Required Free-Roam file missing: " + rf):
			return

	# Safely instantiate TitleScreen.tscn inside sandbox (NEVER call change_scene_to_file!)
	var sandbox: Node3D = get_test_sandbox()
	var title_screen: Node = instantiate_scene("res://ui/TitleScreen.tscn", sandbox)
	if not assert_not_null(title_screen, "[W03] TitleScreen.tscn must instantiate cleanly in sandbox"):
		return
	await step_frames(2)

	var has_3d_backdrop: bool = has_mesh_geometry(title_screen) or (find_nodes_by_class_or_name(title_screen, "Camera3D").size() > 0) or (find_nodes_by_class_or_name(title_screen, "SubViewport").size() > 0)
	assert_true(has_3d_backdrop, "[W03] TitleScreen.tscn must contain a live 3D backdrop (meshes/Camera3D/SubViewport)")

	var title_desc: Array = []
	_collect_descendants(title_screen, title_desc)
	var found_freeroam_btn: bool = false
	for tn_var: Variant in title_desc:
		if tn_var is BaseButton:
			var btn: BaseButton = tn_var
			var btn_name_low: String = btn.name.to_lower()
			var btn_text_low: String = ""
			if btn is Button:
				btn_text_low = (btn as Button).text.to_lower()
			if btn_name_low.contains("free") or btn_name_low.contains("roam") or btn_text_low.contains("free") or btn_text_low.contains("roam"):
				found_freeroam_btn = true
				break
	assert_true(found_freeroam_btn, "[W03] TitleScreen.tscn must expose a Free-Roam Sandbox button")

	_reset_world_autoloads(game_state, campus_dir, mission_mgr)
	await step_frames(1)

	var cap_started: Dictionary = _track_capture(captures, event_bus, &"mission_started")
	var cap_completed: Dictionary = _track_capture(captures, event_bus, &"mission_completed")
	var cap_grit: Dictionary = _track_capture(captures, event_bus, &"grit_tokens_changed")
	var cap_advisor: Dictionary = _track_capture(captures, event_bus, &"advisor_message")

	# Enter Free-Roam Sandbox via MissionManager / GameState public API
	var enter_res: Dictionary = _invoke_contract(
		mission_mgr,
		[&"start_freeroam", &"enter_freeroam", &"enter_free_roam", &"start_free_roam", &"enable_free_roam", &"set_free_roam_mode", &"launch_free_roam"],
		[[], [true]],
		"W03.enter_freeroam_mm",
		false
	)
	if not bool(enter_res.get("ok", false)):
		enter_res = _invoke_contract(
			game_state,
			[&"reset_for_freeroam", &"start_freeroam", &"enter_free_roam", &"start_free_roam", &"enable_free_roam", &"set_free_roam_mode", &"unlock_free_roam"],
			[[], [true]],
			"W03.enter_freeroam_gs",
			true
		)
		if not bool(enter_res.get("ok", false)):
			return
	await step_frames(2)

	var fr_flag: Dictionary = _read_state(game_state, [&"is_in_freeroam", &"is_freeroam_active"], ["is_freeroam", "freeroam_active", "free_roam_mode"], "W03.fr_flag", false)
	if bool(fr_flag.get("found", false)):
		assert_true(_as_bool(fr_flag.get("value", false)), "[W03] GameState is_freeroam flag must be true in Free-Roam Sandbox")

	# Assert ALL 4 weapons, ALL 4 quickhacks, and ALL 4 vehicles unlocked in Free-Roam
	for w_var: Variant in CANONICAL_WEAPONS:
		var wid: StringName = w_var
		assert_true(_check_unlock(game_state, "weapon", wid), "[W03] Free-Roam must unlock weapon: " + str(wid))
	for q_var: Variant in CANONICAL_QUICKHACKS:
		var qid: StringName = q_var
		assert_true(_check_unlock(game_state, "quickhack", qid), "[W03] Free-Roam must unlock quickhack: " + str(qid))
	for v_var: Variant in CANONICAL_VEHICLES:
		var vid: StringName = v_var
		assert_true(_check_unlock(game_state, "vehicle", vid), "[W03] Free-Roam must unlock vehicle: " + str(vid))

	# Strictly verify witt_freeroam_welcome fired ORGANICALLY upon entering Free-Roam (NO manual fallback!)
	var saw_welcome: bool = false
	var adv_args: Array = cap_advisor.get("args", [])
	for em_var: Variant in adv_args:
		if em_var is Array:
			var em: Array = em_var
			if em.size() >= 4 and _as_str(em[3]) == "witt_freeroam_welcome":
				saw_welcome = true
				break
	assert_true(saw_welcome, "[W03] Entering Free-Roam Sandbox must organically emit advisor_message for witt_freeroam_welcome")
	var enc_tex: Variant = safe_call(advisor, &"get_portrait_texture", [&"encouraging"], null)
	assert_true(enc_tex is Texture2D, "[W03] ProfessorWittAdvisor.get_portrait_texture(&\"encouraging\") must return a valid Texture2D")

	# Side-activity discovery (read-only introspection — ZERO side-effecting probe invocations!)
	if mission_mgr.has_method(&"get_all_side_activity_ids"):
		var mm_act_ids: Variant = safe_call(mission_mgr, &"get_all_side_activity_ids", [], [])
		for chk_act_v: Variant in CANONICAL_SIDE_ACTIVITIES:
			assert_true(_container_has_id(mm_act_ids, chk_act_v), "[W03] MissionManager.get_all_side_activity_ids() missing: " + str(chk_act_v))

	var start_methods: Array = [&"start_side_activity", &"start_activity", &"begin_side_op", &"start_mission"]
	var complete_methods: Array = [&"complete_side_activity", &"complete_activity", &"complete_current_activity", &"finish_activity", &"complete_current_step"]

	var freeroam_host: Object = mission_mgr
	var mm_has_side_start: bool = (
		mission_mgr.has_method(&"start_side_activity")
		or mission_mgr.has_method(&"get_all_side_activity_ids")
		or mission_mgr.has_method(&"has_side_activity")
		or mission_mgr.has_method(&"get_side_activities")
		or mission_mgr.has_method(&"list_side_activities")
	)
	var mm_has_side_complete: bool = false
	for cm_chk: Variant in complete_methods:
		if mission_mgr.has_method(cm_chk as StringName):
			mm_has_side_complete = true
			break
	var separate_fr: Object = null
	if not (mm_has_side_start and mm_has_side_complete):
		separate_fr = _instantiate_script_object("res://missions/FreeRoamActivities.gd", sandbox, "W03.freeroam_activities", false)
		if separate_fr != null:
			var fr_has_start: bool = (
				separate_fr.has_method(&"start_side_activity")
				or separate_fr.has_method(&"start_activity")
				or separate_fr.has_method(&"begin_side_op")
			)
			if fr_has_start:
				freeroam_host = separate_fr

	var grit_before: float = _read_grit_tokens(game_state, "W03.grit_before")
	if is_nan(grit_before):
		return

	for act_var: Variant in CANONICAL_SIDE_ACTIVITIES:
		var act_id: StringName = act_var
		var act_str: String = str(act_id)
		var g_pre: float = _read_grit_tokens(game_state, "W03.pre_" + act_str)
		var comp_pre: int = int(cap_completed.get("count", 0))

		var st_act: Dictionary = _invoke_contract(freeroam_host, start_methods, [[act_id], [act_str]], "W03.start_" + act_str, false)
		if not bool(st_act.get("ok", false)) and separate_fr != null and freeroam_host != separate_fr:
			freeroam_host = separate_fr
			st_act = _invoke_contract(freeroam_host, start_methods, [[act_id], [act_str]], "W03.start_fr_" + act_str, true)
		elif not bool(st_act.get("ok", false)):
			var alt_fr: Object = _instantiate_script_object("res://missions/FreeRoamActivities.gd", sandbox, "W03.alt_fr")
			if alt_fr != null:
				freeroam_host = alt_fr
				st_act = _invoke_contract(freeroam_host, start_methods, [[act_id], [act_str]], "W03.start_alt_" + act_str, true)
			else:
				fail("[W03] Unable to start side activity " + act_str)
				return
		if not bool(st_act.get("ok", false)):
			return
		await step_frames(2)

		var fin_act: Dictionary = _invoke_contract(freeroam_host, complete_methods, [[act_id], [act_str], []], "W03.complete_" + act_str, true)
		if not bool(fin_act.get("ok", false)):
			return
		await step_frames(2)

		var g_post: float = _read_grit_tokens(game_state, "W03.post_" + act_str)
		var comp_post: int = int(cap_completed.get("count", 0))
		assert_true(
			(g_post > g_pre) or (comp_post > comp_pre),
			"[W03] Completing side activity %s must grant Grit Tokens or emit mission_completed" % act_str
		)

	var grit_after_4: float = _read_grit_tokens(game_state, "W03.grit_after_4")
	assert_gt(grit_after_4, grit_before, "[W03] Completing all 4 side activities must increase Grit Tokens")
	assert_ge(int(cap_grit.get("count", 0)) + int(cap_started.get("count", 0)), 1, "[W03] Side activities must emit live game events")

	# Repeatability check: re-trigger side_grand_prix a second time
	var g_before_rep: float = _read_grit_tokens(game_state, "W03.pre_repeat")
	var rep_start: Dictionary = _invoke_contract(freeroam_host, start_methods, [[&"side_grand_prix"], ["side_grand_prix"]], "W03.repeat_start_gp", true)
	if bool(rep_start.get("ok", false)):
		await step_frames(2)
		var rep_fin: Dictionary = _invoke_contract(freeroam_host, complete_methods, [[&"side_grand_prix"], ["side_grand_prix"], []], "W03.repeat_complete_gp", true)
		await step_frames(2)
		assert_true(bool(rep_fin.get("ok", false)), "[W03] side_grand_prix must be repeatable a second time without locking out")
		var g_after_rep: float = _read_grit_tokens(game_state, "W03.post_repeat")
		assert_gt(g_after_rep, g_before_rep, "[W03] Repeating side_grand_prix must award Grit Tokens on repeat completion")
	_invoke_contract(freeroam_host, [&"stop_side_activity", &"cancel_activity", &"abort_activity", &"reset"], [[]], "W03.cleanup_host_side", false)


# ==============================================================================
# W04: 5-STAR HEAT -> PANOPTICON LOCK -> BELL TOWER CURSE -> CALLBOX -> TUNNELS
# ==============================================================================

func _test_w04_five_star_heat_evasion() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w04_body(captures)
	_disconnect_all(captures)
	var cd_clean: Node = get_autoload(&"CampusDirector")
	_reset_heat_clean(cd_clean, gs_clean)
	_restore_game_state_dict(gs_clean, orig_gs, "W04.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _w04_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(event_bus, "[W04] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W04] GameState autoload required"):
		return
	if not assert_not_null(campus_dir, "[W04] CampusDirector autoload required"):
		return
	if not assert_not_null(advisor, "[W04] ProfessorWittAdvisor autoload required"):
		return

	for rf_var: Variant in [
		"res://procgen/CampusLayoutGenerator.gd",
		"res://world/PanopticonEyeController.gd",
		"res://entities/interactables/BlueLightCallbox.tscn",
	]:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W04] Required Heat/Evasion file missing: " + rf):
			return

	var witt_clips_w04: Variant = safe_call(advisor, &"get_all_clip_ids", [], [])
	assert_true(_container_has_id(witt_clips_w04, &"witt_heat_high"), "[W04] ProfessorWittAdvisor must register witt_heat_high cue")

	# 1. Verify exact 16 canonical CALLBOX_POSITIONS on CampusLayoutGenerator
	var cb_const: Dictionary = _read_constant_from_script("res://procgen/CampusLayoutGenerator.gd", ["CALLBOX_POSITIONS"])
	if assert_true(bool(cb_const.get("found", false)), "[W04] CampusLayoutGenerator.CALLBOX_POSITIONS constant must exist"):
		var pos_var: Variant = cb_const.get("value", null)
		if assert_true(pos_var is Array or pos_var is PackedVector3Array, "[W04] CALLBOX_POSITIONS must be Array/PackedVector3Array"):
			var pos_list: Array = []
			if pos_var is Array:
				pos_list = pos_var
			else:
				var pv3: PackedVector3Array = pos_var
				for pt: Vector3 in pv3:
					pos_list.append(pt)
			assert_eq(pos_list.size(), 16, "[W04] CALLBOX_POSITIONS must contain exactly 16 canonical coordinates")
			for exp_var: Variant in CANONICAL_CALLBOX_COORDS:
				var exp_pt: Vector3 = exp_var
				var matched: bool = false
				for actual_var: Variant in pos_list:
					if actual_var is Vector3 and (actual_var as Vector3).distance_to(exp_pt) <= 0.5:
						matched = true
						break
				assert_true(matched, "[W04] CALLBOX_POSITIONS missing canonical coordinate " + str(exp_pt))

	var sandbox: Node3D = get_test_sandbox()
	_reset_heat_clean(campus_dir, game_state)
	await step_frames(1)

	var cap_heat: Dictionary = _track_capture(captures, event_bus, &"heat_level_changed")
	var cap_lock: Dictionary = _track_capture(captures, event_bus, &"panopticon_lock_changed")

	assert_eq(_read_heat_stars(campus_dir, game_state, "W04.base_stars"), 0, "[W04] Baseline Heat must be 0 stars")
	assert_approx(_read_heat_score(campus_dir, game_state, "W04.base_score"), 0.0, 0.5, "[W04] Baseline heat_score must be 0.0")

	# 2. Stepwise crime escalation: 0 -> 1 -> 2 -> 3 -> 4 stars
	var escalation_steps: Array = [
		{"delta": 71.0, "reason": &"bot_kill", "stars": 1, "min_h": 50.0, "max_h": 179.99},
		{"delta": 145.0, "reason": &"memorial_mall_grass", "stars": 2, "min_h": 180.0, "max_h": 379.99},
		{"delta": 200.0, "reason": &"patrol_destruction", "stars": 3, "min_h": 380.0, "max_h": 619.99},
		{"delta": 250.0, "reason": &"heavy_assault", "stars": 4, "min_h": 620.0, "max_h": 879.99},
	]
	for esc_var: Variant in escalation_steps:
		var esc: Dictionary = esc_var
		var delta_val: float = float(esc.get("delta", 0.0))
		var reason_id: StringName = esc.get("reason", &"crime")
		var exp_stars: int = int(esc.get("stars", 0))
		var add_res: Dictionary = _invoke_contract(
			campus_dir,
			[&"add_heat", &"report_crime", &"increase_heat", &"apply_heat_delta"],
			[[delta_val, reason_id], [delta_val, str(reason_id)], [delta_val]],
			"W04.escalate_%dstar" % exp_stars,
			true
		)
		if not bool(add_res.get("ok", false)):
			return
		await step_frames(2)
		var cur_stars: int = _read_heat_stars(campus_dir, game_state, "W04.stars_%d" % exp_stars)
		var cur_score: float = _read_heat_score(campus_dir, game_state, "W04.score_%d" % exp_stars)
		assert_eq(cur_stars, exp_stars, "[W04] Expected %d-star Academic Probation after crime delta" % exp_stars)
		assert_in_range(cur_score, float(esc.get("min_h", 0.0)), float(esc.get("max_h", 1000.0)), "[W04] heat_score band mismatch at %d stars" % exp_stars)

	assert_ge(int(cap_heat.get("count", 0)), 4, "[W04] heat_level_changed must emit across 1-star through 4-star escalation")

	# 3. PanopticonEyeController optical lock (panopticon_lock_changed)
	var panopticon_obj: Object = _instantiate_script_object("res://world/PanopticonEyeController.gd", sandbox, "W04.panopticon")
	if panopticon_obj != null:
		var target_pos: Vector3 = Vector3(0.0, 1.5, 40.0)
		var target_marker: Node3D = Node3D.new()
		target_marker.name = "W04PanopticonTarget"
		target_marker.position = target_pos
		sandbox.add_child(target_marker)

		_invoke_contract(panopticon_obj, [&"set_target", &"set_player_target", &"track_node"], [[target_marker]], "W04.panopticon_target", false)
		var step_lock: Dictionary = _invoke_contract(
			panopticon_obj,
			[&"update_tracking", &"step_tracking", &"evaluate_target", &"evaluate_player_visibility", &"force_track_target"],
			[[target_pos, 2.5], [target_marker, 2.5], [target_pos], [2.5]],
			"W04.panopticon_step",
			false
		)
		if not bool(step_lock.get("ok", false)):
			for _t: int in range(25):
				_invoke_contract(panopticon_obj, [&"step_lock", &"advance_lock", &"_physics_process", &"_process"], [[0.12]], "W04.panopticon_tick", false)
		await step_frames(2)

		var saw_tracking: bool = false
		var lock_args: Array = cap_lock.get("args", [])
		for la_var: Variant in lock_args:
			if la_var is Array:
				var la: Array = la_var
				if la.size() >= 2 and _as_bool(la[0], false) and _as_float(la[1], 0.0) > 0.0:
					saw_tracking = true
					break
		assert_true(saw_tracking, "[W04] PanopticonEyeController must emit panopticon_lock_changed(true, >0.0) under optical lock")

	# 4. Bell Tower Curse at (0, 0, 0) -> instant 5 stars (1000.0) (NO raw add_heat fallback!)
	var curse_res: Dictionary = _invoke_contract(
		campus_dir,
		[&"trigger_curse_protocol", &"trigger_bell_tower_curse", &"check_bell_tower_curse", &"evaluate_bell_tower_arch"],
		[[Vector3.ZERO], []],
		"W04.bell_tower_curse",
		false
	)
	if not bool(curse_res.get("ok", false)) and _is_valid_obj(panopticon_obj):
		curse_res = _invoke_contract(
			panopticon_obj,
			[&"trigger_curse_protocol", &"trigger_bell_tower_curse", &"check_bell_tower_curse", &"evaluate_bell_tower_arch"],
			[[Vector3.ZERO], []],
			"W04.panopticon_curse",
			false
		)
	if not assert_true(
		bool(curse_res.get("ok", false)),
		"[W04] CampusDirector or PanopticonEyeController must expose a Bell Tower Curse contract method (trigger_curse_protocol / trigger_bell_tower_curse / check_bell_tower_curse)"
	):
		return
	await step_frames(2)

	assert_eq(_read_heat_stars(campus_dir, game_state, "W04.curse_stars"), 5, "[W04] Bell Tower Curse at (0,0,0) must snap to 5 stars")
	assert_approx(_read_heat_score(campus_dir, game_state, "W04.curse_score"), 1000.0, 1.0, "[W04] Bell Tower Curse must snap heat_score to 1000.0")

	# 5. Assert 5-star Heat does NOT passively decay on open surface (>= 2.0s elapsed)
	_sync_heat_environment(campus_dir, game_state, -1.0, false, false, Vector3(0.0, 0.0, 90.0), &"surface", "W04.open_5star")
	var decayed_open: Dictionary = _invoke_contract(
		campus_dir,
		[&"tick_heat_decay", &"update_heat_decay", &"step_heat_decay", &"process_heat_decay"],
		[[3.0, false], [3.0]],
		"W04.open_5star_decay",
		false
	)
	if not bool(decayed_open.get("ok", false)):
		var stepped_5star: bool = false
		for _p5: int in range(25):
			var p5_res: Dictionary = _invoke_contract(campus_dir, [&"_physics_process", &"_process"], [[0.1]], "W04.open_5star_proc", false)
			if bool(p5_res.get("ok", false)):
				stepped_5star = true
		if not stepped_5star:
			await step_physics(240)
	else:
		await step_frames(1)
	assert_eq(_read_heat_stars(campus_dir, game_state, "W04.5star_persists"), 5, "[W04] 5-star Heat MUST NOT passively decay on open surface")
	assert_approx(_read_heat_score(campus_dir, game_state, "W04.5star_score_persists"), 1000.0, 0.5, "[W04] 5-star heat_score MUST remain at 1000.0 without passive decay on open surface")

	# 6. Blue-Light Callbox hack (-3 stars wipe + 90s cooldown guard)
	var callbox: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn", sandbox)
	if not assert_not_null(callbox, "[W04] BlueLightCallbox.tscn must instantiate"):
		return
	if callbox is Node3D:
		(callbox as Node3D).position = Vector3(175.0, 0.0, -145.0)
	assert_true(has_mesh_geometry(callbox), "[W04] BlueLightCallbox must have mesh geometry")
	assert_true(has_collision_shape(callbox), "[W04] BlueLightCallbox must have collision shape")
	await step_frames(1)

	var hack_res: Dictionary = _invoke_contract(
		callbox,
		[&"complete_hack", &"activate_hack", &"hack_callbox", &"trigger_heat_wipe", &"interact"],
		[[], [null]],
		"W04.callbox_hack_1",
		true
	)
	if not bool(hack_res.get("ok", false)):
		return
	await step_frames(2)

	var stars_after_cb: int = _read_heat_stars(campus_dir, game_state, "W04.post_cb_stars")
	var score_after_cb: float = _read_heat_score(campus_dir, game_state, "W04.post_cb_score")
	assert_le(float(stars_after_cb), 2.0, "[W04] Blue-Light Callbox must wipe -3 stars (5-star -> <= 2-star)")
	assert_lt(score_after_cb, 380.0, "[W04] heat_score must drop below 380.0 after Blue-Light Callbox -3-star wipe")

	# Immediate re-hack on SAME callbox must be rejected by 90s cooldown
	var rehack_res: Dictionary = _invoke_contract(
		callbox,
		[&"complete_hack", &"activate_hack", &"hack_callbox", &"trigger_heat_wipe", &"interact"],
		[[], [null]],
		"W04.callbox_rehack_cooldown",
		false
	)
	await step_frames(2)
	if bool(rehack_res.get("ok", false)) and rehack_res.get("value", null) is bool:
		assert_false(bool(rehack_res.get("value", true)), "[W04] Immediate re-hack of BlueLightCallbox must fail during 90s cooldown")
	var stars_after_rehack: int = _read_heat_stars(campus_dir, game_state, "W04.post_rehack_stars")
	assert_eq(stars_after_rehack, stars_after_cb, "[W04] 90s callbox cooldown must prevent immediate second heat wipe")

	# 7. Compare surface vs -12m Steam Tunnels (>= 2.0x decay rate; canonical 2.5x) back to 0 stars
	_sync_heat_environment(campus_dir, game_state, 300.0, false, false, Vector3(0.0, 0.0, 185.0), &"surface", "W04.surface_env")

	var surf_before: float = _read_heat_score(campus_dir, game_state, "W04.surf_before")
	var surf_tick: Dictionary = _invoke_contract(
		campus_dir,
		[&"tick_heat_decay", &"update_heat_decay", &"step_heat_decay", &"process_heat_decay"],
		[[2.0, false], [2.0]],
		"W04.surface_decay_2s",
		false
	)
	if not bool(surf_tick.get("ok", false)):
		for _i: int in range(20):
			_invoke_contract(campus_dir, [&"_physics_process", &"_process"], [[0.1]], "W04.surface_proc", false)
	var surf_after: float = _read_heat_score(campus_dir, game_state, "W04.surf_after")
	var surface_drop: float = surf_before - surf_after
	assert_gt(surface_drop, 0.0, "[W04] Out-of-LOS 2-star Heat must passively decay on surface")

	# Now move into -12m Steam Tunnels at Junction 4B (0, -12, 185)
	_sync_heat_environment(campus_dir, game_state, 300.0, true, false, Vector3(0.0, -12.0, 185.0), &"steam_tunnels", "W04.tunnel_env")

	var tun_before: float = _read_heat_score(campus_dir, game_state, "W04.tun_before")
	var tun_tick: Dictionary = _invoke_contract(
		campus_dir,
		[&"tick_heat_decay", &"update_heat_decay", &"step_heat_decay", &"process_heat_decay"],
		[[2.0, true], [2.0]],
		"W04.tunnel_decay_2s",
		false
	)
	if not bool(tun_tick.get("ok", false)):
		for _j: int in range(20):
			_invoke_contract(campus_dir, [&"_physics_process", &"_process"], [[0.1]], "W04.tunnel_proc", false)
	var tun_after: float = _read_heat_score(campus_dir, game_state, "W04.tun_after")
	var tunnel_drop: float = tun_before - tun_after
	assert_ge(tunnel_drop, surface_drop * 2.0, "[W04] -12m Steam Tunnels must decay Heat >= 2.0x faster (canonical 2.5x) than open surface")

	# Continue tunnel decay back to 0 stars
	for _step: int in range(45):
		if _read_heat_stars(campus_dir, game_state, "W04.tun_loop_stars") == 0 and _read_heat_score(campus_dir, game_state, "W04.tun_loop_score") <= 0.01:
			break
		var step_t: Dictionary = _invoke_contract(
			campus_dir,
			[&"tick_heat_decay", &"update_heat_decay", &"step_heat_decay", &"process_heat_decay"],
			[[1.5, true], [1.5]],
			"W04.tunnel_finish",
			false
		)
		if not bool(step_t.get("ok", false)):
			for _k: int in range(15):
				_invoke_contract(campus_dir, [&"_physics_process", &"_process"], [[0.1]], "W04.tunnel_finish_proc", false)
	await step_frames(2)

	assert_eq(_read_heat_stars(campus_dir, game_state, "W04.final_stars"), 0, "[W04] Steam Tunnel evasion must decay Heat fully back to 0 stars")
	assert_le(_read_heat_score(campus_dir, game_state, "W04.final_score"), 0.01, "[W04] Steam Tunnel evasion must decay heat_score to 0.0")
	assert_true(_signal_has_first_arg(cap_heat, 0), "[W04] heat_level_changed must emit 0 stars upon full evasion")


# ==============================================================================
# W05: ENGINEERING FOUNTAIN CRYO-COMBAT & 3-PHASE PETE-OMEGA BOSS WORKFLOW
# ==============================================================================

func _test_w05_fountain_cryo_combat_pete_omega() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w05_body(captures)
	_disconnect_all(captures)
	_restore_game_state_dict(gs_clean, orig_gs, "W05.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _read_boss_hp(boss: Variant, ctx: String) -> float:
	if not _is_valid_obj(boss):
		fail("[%s] Boss instance is null or freed when reading HP" % ctx)
		return NAN
	var st: Dictionary = _read_state(boss, [&"get_hp", &"get_health", &"get_current_hp"], ["hp", "health", "current_hp"], ctx, true)
	return _as_float(st.get("value", NAN))


func _read_boss_shield(boss: Variant, ctx: String) -> float:
	if not _is_valid_obj(boss):
		fail("[%s] Boss instance is null or freed when reading shield" % ctx)
		return NAN
	var st: Dictionary = _read_state(boss, [&"get_shield", &"get_current_shield"], ["shield", "current_shield", "shields"], ctx, true)
	return _as_float(st.get("value", NAN))


func _read_boss_phase(boss: Variant, ctx: String) -> int:
	if not _is_valid_obj(boss):
		fail("[%s] Boss instance is null or freed when reading phase" % ctx)
		return -1
	var st: Dictionary = _read_state(boss, [&"get_phase", &"get_current_phase"], ["phase", "current_phase"], ctx, true)
	return int(_as_float(st.get("value", -1.0), -1.0))


func _apply_boss_damage(boss: Variant, amount: float, damage_type: StringName, ctx: String) -> bool:
	if not _is_valid_obj(boss):
		fail("[%s] Boss instance is null or freed when applying damage" % ctx)
		return false
	var res: Dictionary = _invoke_contract(
		boss,
		[&"take_damage", &"apply_damage", &"damage", &"receive_damage"],
		[
			[amount, damage_type, false],
			[amount, damage_type],
			[amount, str(damage_type)],
			[amount, Vector3.ZERO, damage_type],
			[amount],
		],
		ctx,
		true
	)
	return bool(res.get("ok", false))


func _w05_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(event_bus, "[W05] EventBus autoload required"):
		return
	if not assert_not_null(advisor, "[W05] ProfessorWittAdvisor autoload required"):
		return

	for rf_var: Variant in [
		"res://entities/enemies/PeteOmegaBoss.tscn",
		"res://entities/enemies/EnemyBase.gd",
		"res://procgen/EngineeringFountainBuilder.gd",
		"res://entities/player/Player.tscn",
		"res://entities/player/WeaponRig.gd",
	]:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W05] Required Cryo/Boss file missing: " + rf):
			return

	var witt_clips_w05: Variant = safe_call(advisor, &"get_all_clip_ids", [], [])
	assert_true(_container_has_id(witt_clips_w05, &"witt_m04_fountain_pete"), "[W05] ProfessorWittAdvisor must register witt_m04_fountain_pete cue")

	var sandbox: Node3D = get_test_sandbox()
	var fountain_origin: Vector3 = Vector3(35.0, 0.0, -175.0)
	_create_test_ground(sandbox, fountain_origin, 220.0)

	# 1. Build Engineering Fountain at (+35, 0, -175)
	var f_builder: Object = _instantiate_script_object("res://procgen/EngineeringFountainBuilder.gd", sandbox, "W05.fountain_builder", false)
	var fountain_root: Node = null
	if f_builder != null:
		var build_res: Dictionary = _invoke_contract(
			f_builder,
			[&"build_fountain", &"build", &"create_fountain", &"generate"],
			[[sandbox, fountain_origin], [fountain_origin], [sandbox], []],
			"W05.build_fountain",
			false
		)
		if bool(build_res.get("ok", false)) and build_res.get("value", null) is Node:
			fountain_root = build_res.get("value", null)
			if fountain_root.get_parent() == null:
				sandbox.add_child(fountain_root)
		elif f_builder is Node:
			fountain_root = f_builder as Node
	if fountain_root == null:
		var scr_res: Resource = load_res("res://procgen/EngineeringFountainBuilder.gd")
		if scr_res != null:
			var s_build: Dictionary = _invoke_contract(
				scr_res,
				[&"build_fountain", &"build", &"create_fountain", &"generate"],
				[[sandbox, fountain_origin], [fountain_origin], [sandbox], []],
				"W05.static_build_fountain",
				true
			)
			if bool(s_build.get("ok", false)) and s_build.get("value", null) is Node:
				fountain_root = s_build.get("value", null)
				if fountain_root.get_parent() == null:
					sandbox.add_child(fountain_root)

	if not assert_not_null(fountain_root, "[W05] EngineeringFountainBuilder must construct a fountain Node"):
		return
	if fountain_root is Node3D and (fountain_root as Node3D).position.distance_to(fountain_origin) > 50.0:
		(fountain_root as Node3D).position = fountain_origin
	await step_frames(1)
	assert_true(has_mesh_geometry(fountain_root), "[W05] Engineering Fountain must have mesh geometry")
	assert_true(has_collision_shape(fountain_root), "[W05] Engineering Fountain must have collision shapes")

	# 2. Instantiate PETE-OMEGA boss (4200 HP / 800 Shield, Phase 1)
	var cap_boss: Dictionary = _track_capture(captures, event_bus, &"boss_health_changed")
	var cap_elim: Dictionary = _track_capture(captures, event_bus, &"enemy_eliminated")

	var boss: Variant = instantiate_scene("res://entities/enemies/PeteOmegaBoss.tscn", sandbox)
	if not assert_not_null(boss, "[W05] PeteOmegaBoss.tscn must instantiate"):
		return
	if boss is Node3D:
		(boss as Node3D).position = Vector3(fountain_origin.x, 0.5, fountain_origin.z)
	await step_physics(5)

	assert_true(has_mesh_geometry(boss as Node), "[W05] PETE-OMEGA must have procedural mesh geometry")
	assert_true(has_collision_shape(boss as Node), "[W05] PETE-OMEGA must have Jolt collision shape")

	var init_hp: float = _read_boss_hp(boss, "W05.init_hp")
	var init_shield: float = _read_boss_shield(boss, "W05.init_shield")
	var init_phase: int = _read_boss_phase(boss, "W05.init_phase")
	assert_approx(init_hp, 4200.0, 5.0, "[W05] PETE-OMEGA must initialize with 4200 HP")
	assert_approx(init_shield, 800.0, 5.0, "[W05] PETE-OMEGA must initialize with 800 Shield")
	assert_eq(init_phase, 1, "[W05] PETE-OMEGA must initialize in Phase 1")

	# 3. Strip 800 Shield cleanly
	for _sh_i: int in range(8):
		if not _is_valid_obj(boss) or _read_boss_shield(boss, "W05.strip_check") <= 0.1:
			break
		if not _apply_boss_damage(boss, 200.0, &"zucrow_carbine", "W05.strip_shield"):
			return
		await step_physics(1)
	assert_le(_read_boss_shield(boss, "W05.post_strip_shield"), 0.1, "[W05] PETE-OMEGA 800 Shield must strip to <= 0.1")
	assert_ge(int(cap_boss.get("count", 0)), 1, "[W05] boss_health_changed must emit while stripping shield")

	# 4. Measure unfrozen lorentz_railgun hit (260 base dmg)
	var hp_pre_unfrozen: float = _read_boss_hp(boss, "W05.pre_unfrozen")
	if not _apply_boss_damage(boss, 260.0, &"lorentz_railgun", "W05.unfrozen_railgun"):
		return
	await step_physics(2)
	var hp_post_unfrozen: float = _read_boss_hp(boss, "W05.post_unfrozen")
	var unfrozen_drop: float = hp_pre_unfrozen - hp_post_unfrozen
	assert_in_range(unfrozen_drop, 200.0, 320.0, "[W05] Unfrozen lorentz_railgun body hit must deal ~260 dmg (in [200, 320])")

	# 5. Strictly require Engineering Fountain interactive -196C LN2 Geyser Valve -> organic BRITTLE_FROZEN -> 3.0x railgun shatter (NO direct freeze bypass!)
	var valve_triggered: bool = false
	var fountain_nodes: Array = [fountain_root]
	_collect_descendants(fountain_root, fountain_nodes)
	var dedicated_valve_methods: Array = [&"trigger_ln2_geyser", &"activate_ln2_valve", &"trigger_geyser", &"open_valve"]
	for fn_var: Variant in fountain_nodes:
		if fn_var is Node and _is_valid_obj(fn_var):
			var fn: Node = fn_var as Node
			var v_res: Dictionary = _invoke_contract(
				fn,
				dedicated_valve_methods,
				[[boss], [fountain_origin], []],
				"W05.ln2_valve_dedicated",
				false
			)
			if bool(v_res.get("ok", false)):
				valve_triggered = true
				break
	if not valve_triggered:
		for fn_var2: Variant in fountain_nodes:
			if fn_var2 is Node and _is_valid_obj(fn_var2):
				var fn2: Node = fn_var2 as Node
				var low_fn: String = fn2.name.to_lower()
				if low_fn.contains("pylon"):
					continue
				if not (low_fn.contains("valve") or low_fn.contains("geyser") or low_fn.contains("ln2")):
					continue
				var v_res2: Dictionary = _invoke_contract(
					fn2,
					[&"interact"],
					[[boss], [fountain_origin], []],
					"W05.ln2_valve_interact",
					false
				)
				if bool(v_res2.get("ok", false)):
					valve_triggered = true
					break
	assert_true(valve_triggered, "[W05] Engineering Fountain must provide an interactive LN2 Geyser Valve")
	await step_physics(3)

	var frozen_state: Dictionary = _read_state(
		boss,
		[&"is_brittle_frozen", &"is_frozen"],
		["brittle_frozen", "is_brittle_frozen", "is_frozen"],
		"W05.verify_brittle_frozen",
		true
	)
	assert_true(_as_bool(frozen_state.get("value", false)), "[W05] Engineering Fountain LN2 Geyser Valve must organically put PETE-OMEGA into BRITTLE_FROZEN state")

	var hp_pre_frozen: float = _read_boss_hp(boss, "W05.pre_frozen")
	if not _apply_boss_damage(boss, 260.0, &"lorentz_railgun", "W05.frozen_railgun"):
		return
	await step_physics(2)
	var hp_post_frozen: float = _read_boss_hp(boss, "W05.post_frozen")
	var frozen_drop: float = hp_pre_frozen - hp_post_frozen
	assert_ge(frozen_drop, unfrozen_drop * 2.5, "[W05] BRITTLE_FROZEN railgun shatter must deal >= 2.5x unfrozen damage (canonical 3.0x)")
	assert_ge(frozen_drop, 700.0, "[W05] BRITTLE_FROZEN lorentz_railgun shatter must deal >= 700 dmg (canonical 780)")

	# 6. Stepped 3-Phase Boss Progression: Phase 1 -> Phase 2 (<= 2730 HP) -> Phase 3 (<= 1260 HP) -> Defeat (0 HP)
	# Attempt clean unfreeze before phase stepping, and use bounded incremental hits so duration-based 3x freeze or phase shield regens never overshoot!
	_invoke_contract(boss, [&"clear_status_effects", &"clear_brittle_frozen", &"unfreeze"], [[]], "W05.unfreeze_zero", false)
	_invoke_contract(boss, [&"set_brittle_frozen"], [[false]], "W05.unfreeze_bool", false)

	for _p2_iter: int in range(60):
		if not _is_valid_obj(boss):
			break
		if _read_boss_phase(boss, "W05.p2_loop_phase") >= 2:
			break
		var sh_p2: float = _read_boss_shield(boss, "W05.p2_loop_shield")
		if not is_nan(sh_p2) and sh_p2 > 0.1:
			if not _apply_boss_damage(boss, minf(200.0, sh_p2 + 5.0), &"zucrow_carbine", "W05.p2_strip_shield"):
				return
		else:
			if not _apply_boss_damage(boss, 100.0, &"lorentz_railgun", "W05.push_phase2"):
				return
		await step_physics(2)
	if assert_true(_is_valid_obj(boss), "[W05] PETE-OMEGA must remain alive upon transitioning to Phase 2"):
		assert_eq(_read_boss_phase(boss, "W05.phase2"), 2, "[W05] PETE-OMEGA must transition to Phase 2 at <= 65% HP (<= 2730)")

	for _p3_iter: int in range(60):
		if not _is_valid_obj(boss):
			break
		if _read_boss_phase(boss, "W05.p3_loop_phase") >= 3:
			break
		var sh_p3: float = _read_boss_shield(boss, "W05.p3_loop_shield")
		if not is_nan(sh_p3) and sh_p3 > 0.1:
			if not _apply_boss_damage(boss, minf(200.0, sh_p3 + 5.0), &"zucrow_carbine", "W05.p3_strip_shield"):
				return
		else:
			if not _apply_boss_damage(boss, 100.0, &"lorentz_railgun", "W05.push_phase3"):
				return
		await step_physics(2)
	if assert_true(_is_valid_obj(boss), "[W05] PETE-OMEGA must remain alive upon transitioning to Phase 3"):
		assert_eq(_read_boss_phase(boss, "W05.phase3"), 3, "[W05] PETE-OMEGA must transition to Phase 3 at <= 30% HP (<= 1260)")

	# Lethal finish (safe against queue_free() on defeat!)
	for _kill_i: int in range(30):
		if not _is_valid_obj(boss):
			break
		var k_hp: float = _read_boss_hp(boss, "W05.kill_check")
		if not is_nan(k_hp) and k_hp <= 0.0:
			break
		var k_sh: float = _read_boss_shield(boss, "W05.kill_shield")
		if not is_nan(k_sh) and k_sh > 0.1:
			_apply_boss_damage(boss, minf(300.0, k_sh + 5.0), &"zucrow_carbine", "W05.lethal_shield")
		else:
			_apply_boss_damage(boss, 250.0, &"lorentz_railgun", "W05.lethal_hit")
		await step_physics(2)
	await step_physics(5)

	if _is_valid_obj(boss):
		assert_le(_read_boss_hp(boss, "W05.final_hp"), 0.0, "[W05] PETE-OMEGA HP must reach <= 0.0 on defeat")
	else:
		var boss_em_check: Array = cap_boss.get("args", [])
		var last_hp_val: float = NAN
		if not boss_em_check.is_empty():
			var last_be_var: Variant = boss_em_check[boss_em_check.size() - 1]
			if last_be_var is Array and (last_be_var as Array).size() >= 2:
				last_hp_val = _as_float((last_be_var as Array)[1], NAN)
		assert_false(is_nan(last_hp_val), "[W05] Freed PETE-OMEGA must have emitted boss_health_changed before queue_free()")
		if not is_nan(last_hp_val):
			assert_le(last_hp_val, 0.0, "[W05] Last boss_health_changed emission before queue_free() must record hp <= 0.0")

	# Verify boss_health_changed emitted across Phases 1, 2, and 3
	var seen_p1: bool = false
	var seen_p2: bool = false
	var seen_p3: bool = false
	var boss_em_list: Array = cap_boss.get("args", [])
	for be_var: Variant in boss_em_list:
		if be_var is Array:
			var be: Array = be_var
			if be.size() >= 6:
				var p_val: int = int(_as_float(be[5], -1.0))
				if p_val == 1:
					seen_p1 = true
				elif p_val == 2:
					seen_p2 = true
				elif p_val == 3:
					seen_p3 = true
	assert_true(seen_p1 and seen_p2 and seen_p3, "[W05] boss_health_changed must emit across all 3 phases (seen p1=%s p2=%s p3=%s)" % [str(seen_p1), str(seen_p2), str(seen_p3)])

	# Verify enemy_eliminated emitted for boss_pete_omega with positive bounty
	assert_true(_signal_has_first_arg(cap_elim, &"boss_pete_omega"), "[W05] enemy_eliminated must emit for boss_pete_omega")
	var elim_args: Array = _signal_find_emission(cap_elim, &"boss_pete_omega")
	if assert_ge(float(elim_args.size()), 3.0, "[W05] enemy_eliminated must include (enemy_type, world_pos, bounty_credits)"):
		assert_gt(_as_float(elim_args[2], 0.0), 0.0, "[W05] PETE-OMEGA defeat bounty_credits must be > 0")


# ==============================================================================
# W06: KNOY/BIDC GARAGE ECONOMY & 4-VEHICLE COCKPIT/CHASE/JOLT LIFECYCLE
# ==============================================================================

func _test_w06_knoy_garage_economy_4vehicles() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w06_body(captures)
	_disconnect_all(captures)
	var cd_clean: Node = get_autoload(&"CampusDirector")
	_reset_heat_clean(cd_clean, gs_clean)
	_restore_game_state_dict(gs_clean, orig_gs, "W06.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _w06_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(event_bus, "[W06] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W06] GameState autoload required"):
		return
	if not assert_not_null(campus_dir, "[W06] CampusDirector autoload required"):
		return

	var req_files: Array = [
		"res://entities/vehicles/BaseVehicle.tscn",
		"res://entities/vehicles/HoverMicro.tscn",
		"res://entities/vehicles/StarshipCarrier.tscn",
		"res://entities/vehicles/InterceptorEV.tscn",
		"res://entities/vehicles/BoilermakerSpecial.tscn",
		"res://entities/interactables/KnoyGarageBay.tscn",
		"res://entities/player/Player.tscn",
	]
	for rf_var: Variant in req_files:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W06] Required Vehicle/Garage file missing: " + rf):
			return

	var sandbox: Node3D = get_test_sandbox()
	# Ground pad spanning origin (0,0,0) and Knoy/BIDC Garage (+250, 0, -140)
	_create_test_ground(sandbox, Vector3(125.0, 0.0, -70.0), 420.0)

	var player: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
	var garage: Node = instantiate_scene("res://entities/interactables/KnoyGarageBay.tscn", sandbox)
	if not assert_not_null(player, "[W06] Player.tscn must instantiate"):
		return
	if not assert_not_null(garage, "[W06] KnoyGarageBay.tscn must instantiate"):
		return
	if player is Node3D:
		(player as Node3D).position = Vector3(0.0, 1.0, 5.0)
	if garage is Node3D:
		(garage as Node3D).position = Vector3(250.0, 0.0, -140.0)
	assert_true(has_mesh_geometry(garage), "[W06] KnoyGarageBay must contain mesh geometry")
	assert_true(has_collision_shape(garage), "[W06] KnoyGarageBay must contain trigger/collision shape")

	var cap_entered: Dictionary = _track_capture(captures, event_bus, &"vehicle_entered")
	var cap_exited: Dictionary = _track_capture(captures, event_bus, &"vehicle_exited")
	var cap_cam: Dictionary = _track_capture(captures, event_bus, &"vehicle_camera_mode_changed")
	var cap_telemetry: Dictionary = _track_capture(captures, event_bus, &"vehicle_telemetry_updated")
	var cap_garage: Dictionary = _track_capture(captures, event_bus, &"garage_opened")
	var cap_grit: Dictionary = _track_capture(captures, event_bus, &"grit_tokens_changed")
	var cap_heat: Dictionary = _track_capture(captures, event_bus, &"heat_level_changed")

	# 1. Drive all 4 canonical vehicles in FP Cockpit + [V] 3P Chase for 120 Hz Jolt ticks
	var vehicle_specs: Array = [
		{"id": &"veh_spin_scooter", "scene": "res://entities/vehicles/HoverMicro.tscn", "ticks": 20, "horn": false},
		{"id": &"veh_turbo_gator", "scene": "res://entities/vehicles/StarshipCarrier.tscn", "ticks": 20, "horn": false},
		{"id": &"veh_pupd_interceptor", "scene": "res://entities/vehicles/InterceptorEV.tscn", "ticks": 20, "horn": false},
		{"id": &"veh_boilermaker_special", "scene": "res://entities/vehicles/BoilermakerSpecial.tscn", "ticks": 30, "horn": true},
	]

	for vs_var: Variant in vehicle_specs:
		var vs: Dictionary = vs_var
		var vid: StringName = vs.get("id", &"")
		var vscene: String = _as_str(vs.get("scene", ""))
		var vticks: int = int(vs.get("ticks", 20))
		var v_label: String = str(vid)

		var veh: Node = instantiate_scene(vscene, sandbox)
		if not assert_not_null(veh, "[W06] Vehicle scene must instantiate: " + vscene):
			return
		if veh is Node3D:
			(veh as Node3D).position = Vector3(0.0, 0.9, 0.0)
		assert_true(has_mesh_geometry(veh), "[W06] Vehicle must have mesh geometry: " + v_label)
		assert_true(has_collision_shape(veh), "[W06] Vehicle must have Jolt collision shape: " + v_label)

		var cockpit_nodes: Array[Node] = find_nodes_by_class_or_name(veh, "Socket_CockpitCam")
		if cockpit_nodes.is_empty():
			cockpit_nodes = find_nodes_by_class_or_name(veh, "CockpitCam")
		if cockpit_nodes.is_empty():
			cockpit_nodes = find_nodes_by_class_or_name(veh, "Camera3D")
		assert_gt(float(cockpit_nodes.size()), 0.0, "[W06] Vehicle must provide Socket_CockpitCam / cockpit camera: " + v_label)

		var pre_enter_count: int = int(cap_entered.get("count", 0))
		var ent_res: Dictionary = _invoke_contract(
			veh,
			[&"enter_vehicle", &"mount_driver", &"set_driver", &"enter"],
			[[player], []],
			"W06.enter_" + v_label,
			false
		)
		if not bool(ent_res.get("ok", false)):
			ent_res = _invoke_contract(player, [&"enter_vehicle", &"mount_vehicle"], [[veh]], "W06.player_enter_" + v_label, true)
		if not bool(ent_res.get("ok", false)):
			return
		await step_frames(2)

		assert_gt(float(int(cap_entered.get("count", 0))), float(pre_enter_count), "[W06] vehicle_entered must emit for " + v_label)

		# Verify default camera is First-Person Cockpit (is_third_person == false), falling back to GameState.vehicle_third_person_camera
		var cam_state: Dictionary = _read_state(
			veh,
			[&"is_third_person_camera", &"is_third_person", &"is_chase_camera"],
			["is_third_person", "third_person_camera", "chase_camera_active"],
			"W06.default_fp_" + v_label,
			false
		)
		if not bool(cam_state.get("found", false)):
			cam_state = _read_state(
				game_state,
				[&"is_vehicle_third_person_camera", &"is_third_person_camera"],
				["vehicle_third_person_camera", "is_third_person"],
				"W06.default_fp_gs_" + v_label,
				false
			)
		if assert_true(bool(cam_state.get("found", false)), "[W06] Vehicle '%s' or GameState must expose third-person camera state to verify default FP cockpit" % v_label):
			assert_false(_as_bool(cam_state.get("value", true)), "[W06] Vehicle %s must default to First-Person Cockpit camera" % v_label)

		# Apply throttle and step 120 Hz Jolt physics ticks; verify vehicle_telemetry_updated
		var pre_tel_count: int = int(cap_telemetry.get("count", 0))
		_invoke_contract(veh, [&"set_controls", &"set_drive_input", &"apply_drive_input"], [[1.0, 0.0, 0.0, false], [1.0, 0.0, 0.0], [1.0, 0.0]], "W06.drive_" + v_label, false)
		await step_physics(vticks)
		if veh is Node3D:
			assert_true(_transform_is_finite((veh as Node3D).global_transform), "[W06] Vehicle %s transform became non-finite after %d Jolt ticks" % [v_label, vticks])
		assert_gt(float(int(cap_telemetry.get("count", 0))), float(pre_tel_count), "[W06] Driving vehicle %s must emit vehicle_telemetry_updated" % v_label)
		var tel_args: Array = cap_telemetry.get("args", [])
		if not tel_args.is_empty():
			var last_tel_v: Variant = tel_args[tel_args.size() - 1]
			if last_tel_v is Array:
				var last_tel: Array = last_tel_v
				if last_tel.size() >= 4:
					assert_false(is_nan(_as_float(last_tel[0], NAN)) or is_inf(_as_float(last_tel[0], INF)), "[W06] vehicle_telemetry_updated speed_mph must be finite on " + v_label)
					assert_in_range(_as_float(last_tel[3], NAN), 0.0, 1.0, "[W06] vehicle_telemetry_updated hull_ratio must be in [0.0, 1.0] on " + v_label)

		# Toggle [V] to 3P Chase camera and back to FP Cockpit (strictly separating 0-arg toggles from explicit bool setters, with player fallback!)
		var cam_pre: int = int(cap_cam.get("count", 0))
		var cam_host: Object = veh
		var cam_used_setter: bool = false
		var tog1: Dictionary = _invoke_contract(veh, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera_mode"], [[]], "W06.cam_3p_tog_" + v_label, false)
		if not bool(tog1.get("ok", false)):
			tog1 = _invoke_contract(veh, [&"set_third_person", &"set_camera_mode"], [[true]], "W06.cam_3p_set_" + v_label, false)
			if bool(tog1.get("ok", false)):
				cam_used_setter = true
		if not bool(tog1.get("ok", false)):
			cam_host = player
			tog1 = _invoke_contract(player, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera_mode", &"toggle_vehicle_camera"], [[]], "W06.player_cam_3p_tog_" + v_label, false)
		if not bool(tog1.get("ok", false)):
			tog1 = _invoke_contract(player, [&"set_third_person", &"set_vehicle_third_person", &"set_camera_mode"], [[true]], "W06.player_cam_3p_set_" + v_label, true)
			if bool(tog1.get("ok", false)):
				cam_used_setter = true

		if bool(tog1.get("ok", false)):
			await step_physics(10)
			assert_gt(float(int(cap_cam.get("count", 0))), float(cam_pre), "[W06] [V] camera toggle to 3P Chase must emit vehicle_camera_mode_changed on " + v_label)
			var cam_args: Array = cap_cam.get("args", [])
			if not cam_args.is_empty():
				var last_cam: Array = cam_args[cam_args.size() - 1]
				if last_cam.size() > 0:
					assert_true(_as_bool(last_cam[0], false), "[W06] First [V] toggle must switch to 3P Chase (true) on " + v_label)
			if veh is Node3D:
				assert_true(_transform_is_finite((veh as Node3D).global_transform), "[W06] Vehicle %s transform became non-finite in 3P Chase" % v_label)

			var cam_mid: int = int(cap_cam.get("count", 0))
			if cam_used_setter:
				_invoke_contract(cam_host, [&"set_third_person", &"set_vehicle_third_person", &"set_camera_mode"], [[false]], "W06.cam_fp_set_" + v_label, true)
			else:
				_invoke_contract(cam_host, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera_mode", &"toggle_vehicle_camera"], [[]], "W06.cam_fp_tog_" + v_label, true)
			await step_frames(2)
			assert_gt(float(int(cap_cam.get("count", 0))), float(cam_mid), "[W06] Second [V] toggle must emit vehicle_camera_mode_changed back to FP on " + v_label)
			cam_args = cap_cam.get("args", [])
			if not cam_args.is_empty():
				var last_cam2: Array = cam_args[cam_args.size() - 1]
				if last_cam2.size() > 0:
					assert_false(_as_bool(last_cam2[0], true), "[W06] Second [V] toggle must return to FP Cockpit (false) on " + v_label)

		# Boilermaker Special 140 dB 4-chime horn
		if bool(vs.get("horn", false)):
			_invoke_contract(veh, [&"activate_horn", &"honk_horn", &"trigger_horn", &"trigger_train_horn", &"sound_horn"], [[], [true]], "W06.boilermaker_horn", true)
			await step_frames(2)

		var pre_exit_count: int = int(cap_exited.get("count", 0))
		var ex_res: Dictionary = _invoke_contract(veh, [&"exit_vehicle", &"dismount_driver", &"exit"], [[], [player]], "W06.exit_" + v_label, false)
		if not bool(ex_res.get("ok", false)):
			_invoke_contract(player, [&"exit_vehicle", &"dismount_vehicle"], [[]], "W06.player_exit_" + v_label, true)
		await step_frames(2)
		assert_gt(float(int(cap_exited.get("count", 0))), float(pre_exit_count), "[W06] vehicle_exited must emit for " + v_label)
		var ex_args: Array = cap_exited.get("args", [])
		if not ex_args.is_empty():
			var last_ex: Array = ex_args[ex_args.size() - 1]
			if last_ex.size() >= 2 and last_ex[1] is Vector3:
				assert_true((last_ex[1] as Vector3).is_finite(), "[W06] vehicle_exited exit_pos must be finite")

		veh.queue_free()
		await step_frames(1)

	# 2. Knoy/BIDC Garage Economy Lifecycle at (+250, 0, -140)
	var garage_veh: Node = instantiate_scene("res://entities/vehicles/InterceptorEV.tscn", sandbox)
	if not assert_not_null(garage_veh, "[W06] InterceptorEV.tscn must instantiate for Knoy Garage economy test"):
		return
	if garage_veh is Node3D:
		(garage_veh as Node3D).position = Vector3(250.0, 0.9, -140.0)
	await step_physics(3)

	# 2a. Earn +1200 Grit Tokens
	var grit_start: float = _read_grit_tokens(game_state, "W06.grit_start")
	var grit_ev_pre: int = int(cap_grit.get("count", 0))
	var add_grit_res: Dictionary = _invoke_contract(game_state, [&"add_grit_tokens", &"add_credits", &"award_grit_tokens"], [[1200]], "W06.add_grit", true)
	if not bool(add_grit_res.get("ok", false)):
		return
	await step_frames(1)
	assert_approx(_read_grit_tokens(game_state, "W06.grit_after_earn"), grit_start + 1200.0, 0.5, "[W06] Earning +1200 Grit Tokens must update GameState balance")
	assert_gt(float(int(cap_grit.get("count", 0))), float(grit_ev_pre), "[W06] Earning Grit Tokens must emit grit_tokens_changed")

	# 2b. Damage vehicle to ~40% HP and repair to 100% via KnoyGarageBay
	var max_hp_st: Dictionary = _read_state(garage_veh, [&"get_max_hp", &"get_max_hull_hp"], ["max_hp", "max_hull_hp", "max_hull"], "W06.veh_max_hp", true)
	var max_hp: float = _as_float(max_hp_st.get("value", 1250.0), 1250.0)
	var dmg_res: Dictionary = _invoke_contract(garage_veh, [&"take_damage", &"apply_damage", &"damage_hull"], [[max_hp * 0.6], [max_hp * 0.6, &"kinetic"]], "W06.damage_veh", false)
	if not bool(dmg_res.get("ok", false)):
		_write_state(garage_veh, [&"set_hp", &"set_hull_hp"], ["hp", "hull_hp", "current_hp"], max_hp * 0.4, "W06.set_damaged_hp", true)
	var damaged_hp_st: Dictionary = _read_state(garage_veh, [&"get_hp", &"get_hull_hp", &"get_current_hp"], ["hp", "hull_hp", "current_hp"], "W06.read_damaged_hp", true)
	var damaged_hp: float = _as_float(damaged_hp_st.get("value", NAN))
	assert_lt(damaged_hp, max_hp * 0.6, "[W06] Vehicle hull must be damaged below 60% (~40%) before Knoy Garage repair")

	var gar_open_pre: int = int(cap_garage.get("count", 0))
	var rep_res: Dictionary = _invoke_contract(
		garage,
		[&"service_vehicle", &"repair_vehicle", &"enter_garage", &"open_garage", &"interact"],
		[[garage_veh], [garage_veh, player], []],
		"W06.garage_repair",
		true
	)
	if not bool(rep_res.get("ok", false)):
		return
	await step_frames(2)
	var repaired_hp_st: Dictionary = _read_state(garage_veh, [&"get_hp", &"get_hull_hp", &"get_current_hp"], ["hp", "hull_hp", "current_hp"], "W06.read_repaired_hp", true)
	assert_approx(_as_float(repaired_hp_st.get("value", NAN)), max_hp, 1.5, "[W06] KnoyGarageBay must repair vehicle hull back to 100%")
	assert_gt(float(int(cap_garage.get("count", 0))), float(gar_open_pre), "[W06] Servicing vehicle at KnoyGarageBay must emit garage_opened")

	# 2c. Clear 2-star Heat -> 0-star at Knoy Garage
	_reset_heat_clean(campus_dir, game_state)
	_invoke_contract(campus_dir, [&"add_heat", &"set_heat_score", &"set_heat"], [[250.0], [250.0, &"garage_test"]], "W06.set_2star", true)
	await step_frames(1)
	assert_eq(_read_heat_stars(campus_dir, game_state, "W06.pre_clear_stars"), 2, "[W06] Heat must be at 2 stars prior to Knoy Garage heat clear")
	var heat_pre_clear: int = int(cap_heat.get("count", 0))
	var clr_res: Dictionary = _invoke_contract(
		garage,
		[&"clear_heat", &"clear_wanted_level", &"service_vehicle", &"enter_garage"],
		[[], [garage_veh]],
		"W06.garage_clear_heat",
		true
	)
	if bool(clr_res.get("ok", false)):
		await step_frames(2)
		assert_eq(_read_heat_stars(campus_dir, game_state, "W06.post_clear_stars"), 0, "[W06] KnoyGarageBay must clear 2-star Heat to 0 stars")
		assert_gt(float(int(cap_heat.get("count", 0))), float(heat_pre_clear), "[W06] Clearing Heat at KnoyGarageBay must emit heat_level_changed")

	# 2d. Purchase upgrade deducting Grit Tokens + insufficient-funds guard
	var grit_pre_upg: float = _read_grit_tokens(game_state, "W06.pre_upgrade_grit")
	var upg_id: StringName = &"snowplow_ram"
	var used_gs_upgrade: bool = false
	var buy_res: Dictionary = _invoke_contract(
		garage,
		[&"purchase_upgrade", &"buy_upgrade", &"install_upgrade"],
		[[upg_id], [str(upg_id)], [upg_id, garage_veh], [garage_veh, upg_id]],
		"W06.garage_buy_upgrade",
		false
	)
	if not bool(buy_res.get("ok", false)):
		used_gs_upgrade = true
		buy_res = _invoke_contract(
			game_state,
			[&"purchase_upgrade", &"buy_upgrade", &"unlock_upgrade"],
			[[upg_id, 400], [upg_id], [str(upg_id)]],
			"W06.gs_buy_upgrade",
			true
		)
	if bool(buy_res.get("ok", false)):
		await step_frames(1)
		if buy_res.get("value", null) is bool:
			assert_true(bool(buy_res.get("value", false)), "[W06] Purchasing affordable upgrade must succeed")
		var grit_post_upg: float = _read_grit_tokens(game_state, "W06.post_upgrade_grit")
		assert_lt(grit_post_upg, grit_pre_upg, "[W06] Purchasing upgrade must deduct Grit Tokens")
		assert_true(_check_unlock(game_state, "upgrade", upg_id), "[W06] Purchased upgrade must be recorded owned in GameState")

		# Insufficient-funds negative guard (mirrors buy_res target & arg order; asserts probe invocation!)
		var saved_grit: int = int(grit_post_upg)
		_write_state(game_state, [&"set_grit_tokens", &"set_credits"], ["grit_tokens", "credits"], 0, "W06.zero_grit_guard", false)
		if assert_le(_read_grit_tokens(game_state, "W06.check_zero"), 0.5, "[W06] GameState grit_tokens must be resettable to 0 for insufficient-funds guard"):
			var broke_res: Dictionary = {}
			if not used_gs_upgrade:
				broke_res = _invoke_contract(
					garage,
					[&"purchase_upgrade", &"buy_upgrade", &"install_upgrade"],
					[
						[&"faraday_plating"],
						["faraday_plating"],
						[&"faraday_plating", garage_veh],
						[garage_veh, &"faraday_plating"],
						[&"faraday_cage"],
						["faraday_cage"],
						[&"faraday_cage", garage_veh],
						[garage_veh, &"faraday_cage"],
					],
					"W06.insufficient_funds",
					false
				)
			else:
				broke_res = _invoke_contract(
					game_state,
					[&"purchase_upgrade", &"buy_upgrade", &"unlock_upgrade"],
					[
						[&"faraday_plating", 400],
						[&"faraday_plating"],
						["faraday_plating"],
						[&"faraday_cage", 400],
						[&"faraday_cage"],
						["faraday_cage"],
					],
					"W06.gs_insufficient_funds",
					false
				)
			if assert_true(bool(broke_res.get("ok", false)), "[W06] Insufficient-funds 0-Grit probe must invoke a compatible upgrade purchase contract"):
				await step_frames(1)
				if broke_res.get("value", null) is bool:
					assert_false(bool(broke_res.get("value", true)), "[W06] KnoyGarageBay must reject upgrade purchase with 0 Grit Tokens")
			assert_false(_check_unlock(game_state, "upgrade", &"faraday_plating"), "[W06] faraday_plating must NOT unlock when purchased with 0 Grit Tokens")
			assert_false(_check_unlock(game_state, "upgrade", &"faraday_cage"), "[W06] faraday_cage must NOT unlock when purchased with 0 Grit Tokens")
			assert_ge(_read_grit_tokens(game_state, "W06.non_neg_grit"), 0.0, "[W06] Grit Tokens must never go negative")
		_write_state(game_state, [&"set_grit_tokens", &"set_credits"], ["grit_tokens", "credits"], saved_grit, "W06.restore_grit", false)

	# 2e. Register & Call Vehicle cleanly
	_invoke_contract(
		garage,
		[&"register_vehicle", &"unlock_vehicle"],
		[[&"veh_pupd_interceptor"], ["veh_pupd_interceptor"], [garage_veh]],
		"W06.register_veh",
		false
	)
	var call_res: Dictionary = _invoke_contract(
		garage,
		[&"call_vehicle", &"deliver_vehicle", &"spawn_registered_vehicle", &"request_vehicle"],
		[[&"veh_pupd_interceptor", Vector3(260.0, 0.9, -140.0)], ["veh_pupd_interceptor", Vector3(260.0, 0.9, -140.0)], [&"veh_pupd_interceptor"]],
		"W06.call_vehicle",
		true
	)
	if bool(call_res.get("ok", false)):
		await step_physics(3)
		var called_val: Variant = call_res.get("value", null)
		assert_true(_is_truthy_result(called_val), "[W06] Calling registered vehicle must return spawned vehicle or truthy confirmation")
		if called_val is Node3D:
			var cv3: Node3D = called_val
			if cv3.get_parent() == null:
				sandbox.add_child(cv3)
			assert_true(_transform_is_finite(cv3.global_transform), "[W06] Delivered vehicle must have finite Transform3D")


# ==============================================================================
# W07: FULL NARRATIVE & AUDIO BROADCAST LOOP + 4-GENERATOR DSP PCM VALIDATION
# ==============================================================================

func _test_w07_narrative_audio_broadcast_dsp_pcm() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w07_body(captures)
	_disconnect_all(captures)
	_restore_game_state_dict(gs_clean, orig_gs, "W07.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _decode_wav_to_frames(wav: AudioStreamWAV) -> PackedVector2Array:
	var frames: PackedVector2Array = PackedVector2Array()
	if wav == null:
		return frames
	var raw: PackedByteArray = wav.data
	if raw.is_empty():
		return frames
	if wav.format == AudioStreamWAV.FORMAT_16_BITS:
		if wav.stereo:
			var limit_st: int = raw.size() - 3
			var idx_st: int = 0
			while idx_st < limit_st:
				var l_sample: float = float(raw.decode_s16(idx_st)) / 32768.0
				var r_sample: float = float(raw.decode_s16(idx_st + 2)) / 32768.0
				frames.append(Vector2(l_sample, r_sample))
				idx_st += 4
		else:
			var limit_mo: int = raw.size() - 1
			var idx_mo: int = 0
			while idx_mo < limit_mo:
				var m_sample: float = float(raw.decode_s16(idx_mo)) / 32768.0
				frames.append(Vector2(m_sample, m_sample))
				idx_mo += 2
	elif wav.format == AudioStreamWAV.FORMAT_8_BITS:
		if wav.stereo:
			var lim8_st: int = raw.size() - 1
			var i8_st: int = 0
			while i8_st < lim8_st:
				var b_l: int = raw[i8_st]
				if b_l >= 128:
					b_l -= 256
				var b_r: int = raw[i8_st + 1]
				if b_r >= 128:
					b_r -= 256
				frames.append(Vector2(float(b_l) / 128.0, float(b_r) / 128.0))
				i8_st += 2
		else:
			for i8_mo: int in range(raw.size()):
				var b_m: int = raw[i8_mo]
				if b_m >= 128:
					b_m -= 256
				var val_m: float = float(b_m) / 128.0
				frames.append(Vector2(val_m, val_m))
	return frames


func _verify_dsp_buffer(payload: Variant, label: String) -> bool:
	var frames: PackedVector2Array = PackedVector2Array()
	if payload is PackedVector2Array:
		frames = payload
	elif payload is AudioStreamWAV:
		frames = _decode_wav_to_frames(payload as AudioStreamWAV)
	else:
		fail("[W07] %s returned unsupported DSP audio payload type: %s" % [label, str(typeof(payload))])
		return false

	var base_ok: bool = verify_pcm_audio_frames(frames, 2048, 0.01)
	if not assert_ge(float(frames.size()), 2048.0, "[W07] %s PCM buffer must contain >= 2048 stereo frames" % label):
		return false

	var min_s: float = INF
	var max_s: float = -INF
	var max_abs: float = 0.0
	var non_finite_count: int = 0
	for i: int in range(frames.size()):
		var f: Vector2 = frames[i]
		if is_nan(f.x) or is_inf(f.x) or is_nan(f.y) or is_inf(f.y):
			non_finite_count += 1
			continue
		if f.x < min_s:
			min_s = f.x
		if f.y < min_s:
			min_s = f.y
		if f.x > max_s:
			max_s = f.x
		if f.y > max_s:
			max_s = f.y
		var ax: float = absf(f.x)
		var ay: float = absf(f.y)
		if ax > max_abs:
			max_abs = ax
		if ay > max_abs:
			max_abs = ay

	var ok: bool = base_ok
	ok = assert_eq(non_finite_count, 0, "[W07] %s PCM buffer must have ZERO NaN/Inf samples" % label) and ok
	ok = assert_gt(max_abs, 0.01, "[W07] %s PCM buffer must be non-silent (max_abs > 0.01)" % label) and ok
	ok = assert_le(max_abs, 4.0, "[W07] %s PCM buffer amplitude must remain bounded (<= 4.0)" % label) and ok
	ok = assert_gt(max_s - min_s, 0.01, "[W07] %s PCM buffer must oscillate (non-DC, max-min > 0.01)" % label) and ok
	return ok


func _extract_catalog_collection(catalog_script: Resource, catalog_inst: Object, const_names: Array, method_names: Array) -> Variant:
	if catalog_script is Script:
		var cmap: Dictionary = (catalog_script as Script).get_script_constant_map()
		for cn_var: Variant in const_names:
			var cn: String = _as_str(cn_var)
			if cmap.has(cn):
				return cmap.get(cn, null)
		var sc_call: Dictionary = _invoke_contract(catalog_script, method_names, [[]], "W07.cat_static", false)
		if bool(sc_call.get("ok", false)) and sc_call.get("value", null) != null:
			return sc_call.get("value", null)
	if catalog_inst != null:
		var inst_call: Dictionary = _invoke_contract(catalog_inst, method_names, [[]], "W07.cat_inst", false)
		if bool(inst_call.get("ok", false)) and inst_call.get("value", null) != null:
			return inst_call.get("value", null)
		var prop_st: Dictionary = _read_state(catalog_inst, [], const_names, "W07.cat_prop", false)
		if bool(prop_st.get("found", false)):
			return prop_st.get("value", null)
	return null


func _collect_banner_texts(banner_obj: Variant) -> Array[String]:
	var texts: Array[String] = []
	if not _is_valid_obj(banner_obj):
		return texts
	var st: Dictionary = _read_state(
		banner_obj,
		[&"get_current_text", &"get_broadcast_text", &"get_banner_text", &"get_text"],
		["current_text", "broadcast_text", "banner_text", "last_broadcast_text", "text"],
		"W07.banner_text",
		false
	)
	if bool(st.get("found", false)):
		var direct_t: String = _as_str(st.get("value", "")).strip_edges()
		if not direct_t.is_empty() and not texts.has(direct_t):
			texts.append(direct_t)
	if banner_obj is Node:
		var nodes: Array = [banner_obj]
		_collect_descendants(banner_obj as Node, nodes)
		for n_v: Variant in nodes:
			if n_v is RichTextLabel:
				var rtl: RichTextLabel = n_v as RichTextLabel
				var pt: String = rtl.get_parsed_text().strip_edges()
				if not pt.is_empty() and not texts.has(pt):
					texts.append(pt)
				var rt: String = rtl.text.strip_edges()
				if not rt.is_empty() and not texts.has(rt):
					texts.append(rt)
			elif n_v is Label:
				var lt: String = (n_v as Label).text.strip_edges()
				if not lt.is_empty() and not texts.has(lt):
					texts.append(lt)
	return texts


func _banner_matches_emitted_pa(pre_texts: Array[String], post_texts: Array[String], emitted_lines: Array[String]) -> bool:
	if post_texts.is_empty() or emitted_lines.is_empty():
		return false
	for cand_txt: String in post_texts:
		if pre_texts.has(cand_txt):
			continue
		var cand_low: String = cand_txt.to_lower()
		for pa_line: String in emitted_lines:
			var em_low: String = pa_line.to_lower()
			if em_low.is_empty():
				continue
			if cand_low.contains(em_low):
				return true
			if cand_low.length() >= mini(8, em_low.length()) and em_low.contains(cand_low):
				return true
	return false


func _w07_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var mission_mgr: Node = get_autoload(&"MissionManager")
	var audio_synth: Node = get_autoload(&"AudioSynthesizer")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(event_bus, "[W07] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W07] GameState autoload required"):
		return
	if not assert_not_null(mission_mgr, "[W07] MissionManager autoload required"):
		return
	if not assert_not_null(audio_synth, "[W07] AudioSynthesizer autoload required"):
		return

	var req_files: Array = [
		"res://entities/interactables/BrightspaceAudioLog.tscn",
		"res://missions/MissionCatalog.gd",
		"res://ui/AureliusBanner.gd",
		"res://audio/SFXPatches.gd",
		"res://audio/AureliusVocoder.gd",
		"res://audio/SynthwaveSequencer.gd",
		"res://audio/EngineAudioNode3D.gd",
	]
	for rf_var: Variant in req_files:
		var rf: String = _as_str(rf_var)
		if not assert_file_exists(rf, "[W07] Required Narrative/Audio file missing: " + rf):
			return

	var sandbox: Node3D = get_test_sandbox()
	_reset_world_autoloads(game_state, campus_dir, mission_mgr)
	await step_frames(1)

	# 1. Collect all 10 Brightspace Audio Logs (LOG_BS_01..LOG_BS_10) + Anti-Double-Collect
	var cap_logs: Dictionary = _track_capture(captures, event_bus, &"audio_log_collected")
	var first_log_node: Variant = null

	for idx: int in range(CANONICAL_AUDIO_LOGS.size()):
		var log_id: StringName = CANONICAL_AUDIO_LOGS[idx]
		var log_str: String = str(log_id)
		var log_node: Node = instantiate_scene("res://entities/interactables/BrightspaceAudioLog.tscn", sandbox)
		if not assert_not_null(log_node, "[W07] BrightspaceAudioLog.tscn must instantiate for " + log_str):
			return
		if idx == 0:
			first_log_node = log_node
		_write_state(log_node, [&"set_log_id", &"configure"], ["log_id", "audio_log_id", "id"], log_id, "W07.set_log_" + log_str, false)
		var col_res: Dictionary = _invoke_contract(
			log_node,
			[&"collect", &"interact", &"activate", &"trigger_collect"],
			[[], [null]],
			"W07.collect_" + log_str,
			true
		)
		if not bool(col_res.get("ok", false)):
			return
		await step_frames(1)

		var expected_count: int = idx + 1
		assert_eq(int(cap_logs.get("count", 0)), expected_count, "[W07] audio_log_collected count must reach %d after %s" % [expected_count, log_str])
		var log_args_all: Array = cap_logs.get("args", [])
		if log_args_all.size() >= expected_count:
			var last_log: Array = log_args_all[log_args_all.size() - 1]
			if assert_ge(float(last_log.size()), 3.0, "[W07] audio_log_collected must carry (log_id, title, total_found)"):
				assert_eq(_as_str(last_log[0]), log_str, "[W07] audio_log_collected log_id mismatch")
				assert_gt(_as_str(last_log[1]).strip_edges().length(), 0, "[W07] audio_log_collected title must be non-empty for " + log_str)
				assert_eq(int(_as_float(last_log[2], -1.0)), expected_count, "[W07] audio_log_collected total_found mismatch")

	# Anti-double-collect idempotency on LOG_BS_01 (safe against freed or is_queued_for_deletion() nodes!)
	var dup_node: Node = null
	if _is_valid_obj(first_log_node) and (first_log_node is Node) and not (first_log_node as Node).is_queued_for_deletion():
		dup_node = first_log_node as Node
	else:
		dup_node = instantiate_scene("res://entities/interactables/BrightspaceAudioLog.tscn", sandbox)
		if dup_node != null:
			_write_state(dup_node, [&"set_log_id", &"configure"], ["log_id", "audio_log_id", "id"], &"LOG_BS_01", "W07.dup_set", false)
	if _is_valid_obj(dup_node) and not dup_node.is_queued_for_deletion():
		_invoke_contract(dup_node, [&"collect", &"interact", &"activate", &"trigger_collect"], [[], [null]], "W07.dup_collect", false)
		await step_frames(1)
	assert_eq(int(cap_logs.get("count", 0)), 10, "[W07] Re-collecting LOG_BS_01 must be idempotent (total stays 10, never 11)")

	for chk_var: Variant in CANONICAL_AUDIO_LOGS:
		var chk_id: StringName = chk_var
		assert_true(_check_unlock(game_state, "audio_log", chk_id), "[W07] GameState must persist collected audio log: " + str(chk_id))

	# 2. All 20 AURELIUS PA Broadcasts (VO_PA_AUR_01..VO_PA_AUR_20) & Sable 99.9 FM
	var cat_script: Resource = load_res("res://missions/MissionCatalog.gd")
	var cat_inst: Object = _instantiate_script_object("res://missions/MissionCatalog.gd", sandbox, "W07.catalog", false)

	var pa_data: Variant = _extract_catalog_collection(
		cat_script,
		cat_inst,
		["PA_BROADCASTS", "AURELIUS_BROADCASTS", "AURELIUS_PA_BROADCASTS", "BROADCASTS"],
		[&"get_pa_broadcasts", &"get_all_pa_broadcasts", &"get_aurelius_broadcasts"]
	)
	var pa_line_map: Dictionary = {}
	if assert_not_null(pa_data, "[W07] MissionCatalog must expose all 20 AURELIUS PA broadcasts"):
		for pa_var: Variant in CANONICAL_PA_IDS:
			var pa_id: String = _as_str(pa_var)
			var line_text: String = ""
			if pa_data is Dictionary:
				var pa_dict: Dictionary = pa_data
				var entry_v: Variant = pa_dict.get(pa_id, pa_dict.get(StringName(pa_id), null))
				if entry_v is String:
					line_text = entry_v
				elif entry_v is Dictionary:
					var ed: Dictionary = entry_v
					line_text = _as_str(ed.get("text", ed.get("line_text", ed.get("line", ""))))
			elif pa_data is Array:
				var pa_arr: Array = pa_data
				for item_v: Variant in pa_arr:
					if item_v is Dictionary:
						var item_d: Dictionary = item_v
						var item_id: String = _as_str(item_d.get("id", item_d.get("broadcast_id", "")))
						if item_id == pa_id:
							line_text = _as_str(item_d.get("text", item_d.get("line_text", item_d.get("line", ""))))
							break
			pa_line_map[pa_id] = line_text
			assert_ge(float(line_text.strip_edges().length()), 20.0, "[W07] MissionCatalog missing or truncated AURELIUS PA line for " + pa_id)

	var radio_data: Variant = _extract_catalog_collection(
		cat_script,
		cat_inst,
		["SABLE_RADIO_LINES", "RADIO_LINES", "RADIO_99_9_LINES", "SABLE_LINES"],
		[&"get_sable_radio_lines", &"get_radio_lines", &"get_all_radio_lines"]
	)
	var valid_radio_lines: int = 0
	var sample_sable_line: String = ""
	if radio_data is Array:
		var r_arr: Array = radio_data
		for rv: Variant in r_arr:
			if rv is String and (rv as String).strip_edges().length() > 10:
				valid_radio_lines += 1
				if sample_sable_line.is_empty():
					sample_sable_line = (rv as String).strip_edges()
			elif rv is Dictionary:
				var rd: Dictionary = rv
				var rtxt: String = _as_str(rd.get("text", rd.get("line_text", rd.get("line", ""))))
				if rtxt.strip_edges().length() > 10:
					valid_radio_lines += 1
					if sample_sable_line.is_empty():
						sample_sable_line = rtxt.strip_edges()
	elif radio_data is Dictionary:
		var r_dict: Dictionary = radio_data
		for rk: Variant in r_dict.keys():
			var rval: Variant = r_dict.get(rk, "")
			if rval is String and (rval as String).strip_edges().length() > 10:
				valid_radio_lines += 1
				if sample_sable_line.is_empty():
					sample_sable_line = (rval as String).strip_edges()
			elif rval is Dictionary:
				var rd2: Dictionary = rval
				var rtxt2: String = _as_str(rd2.get("text", rd2.get("line_text", "")))
				if rtxt2.strip_edges().length() > 10:
					valid_radio_lines += 1
					if sample_sable_line.is_empty():
						sample_sable_line = rtxt2.strip_edges()
	assert_ge(float(valid_radio_lines), 3.0, "[W07] MissionCatalog must provide >= 3 non-empty Sable 99.9 FM radio lines")
	assert_gt(sample_sable_line.strip_edges().length(), 0, "[W07] MissionCatalog must provide a non-empty Sable 99.9 FM sample radio line")

	# Mount AureliusBanner and trigger PA Broadcast + Sable 99.9 FM via real autoload APIs
	var banner_obj: Object = _instantiate_script_object("res://ui/AureliusBanner.gd", sandbox, "W07.banner")
	assert_not_null(banner_obj, "[W07] AureliusBanner.gd must instantiate cleanly")
	await step_frames(1)
	var pre_banner_texts: Array[String] = _collect_banner_texts(banner_obj)

	var cap_pa: Dictionary = _track_capture(captures, event_bus, &"aurelius_broadcast")
	var cap_radio: Dictionary = _track_capture(captures, event_bus, &"radio_station_changed")

	var pa_hosts: Array = [audio_synth, mission_mgr, campus_dir]
	var pa_triggered_count: int = 0
	for target_pa_var: Variant in [&"VO_PA_AUR_01", &"VO_PA_AUR_12"]:
		var target_pa: StringName = target_pa_var
		var target_pa_s: String = str(target_pa)
		var cat_text: String = _as_str(pa_line_map.get(target_pa_s, target_pa_s))
		for ph_var: Variant in pa_hosts:
			if _is_valid_obj(ph_var):
				var ph_obj: Object = ph_var as Object
				var pb_res: Dictionary = _invoke_contract(
					ph_obj,
					[&"play_pa_broadcast", &"trigger_pa_broadcast", &"broadcast_pa", &"announce_pa"],
					[[target_pa], [target_pa_s], [target_pa, 2]],
					"W07.pa_" + target_pa_s,
					false
				)
				if not bool(pb_res.get("ok", false)) and ph_obj.has_method(&"play_aurelius_broadcast"):
					pb_res = _invoke_contract(
						ph_obj,
						[&"play_aurelius_broadcast"],
						[[cat_text, "AURELIUS", 2, 6.0], [cat_text]],
						"W07.pa_aur_" + target_pa_s,
						false
					)
				if bool(pb_res.get("ok", false)):
					pa_triggered_count += 1
					break
		await step_frames(2)

	assert_ge(float(pa_triggered_count), 2.0, "[W07] AudioSynthesizer/MissionManager/CampusDirector must expose PA broadcast trigger API")
	assert_ge(int(cap_pa.get("count", 0)), 2, "[W07] Triggering VO_PA_AUR_01 & VO_PA_AUR_12 must emit aurelius_broadcast >= 2 times")
	var pa_em_list: Array = cap_pa.get("args", [])
	var pa_emitted_lines: Array[String] = []
	for pem_var: Variant in pa_em_list:
		if pem_var is Array:
			var pem: Array = pem_var
			if assert_ge(float(pem.size()), 4.0, "[W07] aurelius_broadcast must emit (speaker, line_text, priority, duration_sec)"):
				assert_gt(_as_str(pem[0]).strip_edges().length(), 0, "[W07] aurelius_broadcast speaker must be non-empty")
				var em_line: String = _as_str(pem[1]).strip_edges()
				assert_gt(em_line.length(), 0, "[W07] aurelius_broadcast line_text must be non-empty")
				if not em_line.is_empty():
					pa_emitted_lines.append(em_line)
				assert_gt(_as_float(pem[3], 0.0), 0.0, "[W07] aurelius_broadcast duration_sec must be > 0.0")
	if _is_valid_obj(banner_obj):
		var post_banner_texts: Array[String] = _collect_banner_texts(banner_obj)
		assert_gt(post_banner_texts.size(), 0, "[W07] AureliusBanner must display non-empty broadcast text after PA triggers")
		assert_true(
			_banner_matches_emitted_pa(pre_banner_texts, post_banner_texts, pa_emitted_lines),
			"[W07] AureliusBanner must update from pre-broadcast state to display emitted PA broadcast text (pre=%s, post=%s)" % [
				str(pre_banner_texts), str(post_banner_texts),
			]
		)

	# Sable 99.9 FM radio tuning (NO hardcoded fallback line if catalog sample is empty!)
	var radio_triggered: bool = false
	var radio_arg_sets: Array = [[&"99.9 FM"], ["99.9 FM"], []]
	if not sample_sable_line.is_empty():
		radio_arg_sets.insert(0, ["99.9 FM Radio Free Chauncey", sample_sable_line])
	for rh_var: Variant in [audio_synth, mission_mgr]:
		if _is_valid_obj(rh_var):
			var rh_obj: Object = rh_var as Object
			var rad_res: Dictionary = _invoke_contract(
				rh_obj,
				[&"toggle_radio", &"switch_radio_station", &"tune_radio", &"play_sable_radio", &"set_radio_station"],
				radio_arg_sets,
				"W07.radio_sable",
				false
			)
			if bool(rad_res.get("ok", false)):
				radio_triggered = true
				break
	await step_frames(2)
	assert_true(radio_triggered, "[W07] AudioSynthesizer/MissionManager must expose Sable 99.9 FM radio toggle/tune API")
	assert_ge(int(cap_radio.get("count", 0)), 1, "[W07] Tuning Sable 99.9 FM must emit radio_station_changed")
	var rad_args: Array = cap_radio.get("args", [])
	if not rad_args.is_empty():
		var last_rad: Array = rad_args[rad_args.size() - 1]
		if assert_ge(float(last_rad.size()), 2.0, "[W07] radio_station_changed must emit (station_name, track_or_line)"):
			var st_low: String = _as_str(last_rad[0]).to_lower()
			assert_true(
				st_low.contains("99.9") or st_low.contains("sable") or st_low.contains("chauncey") or st_low.contains("radio"),
				"[W07] radio_station_changed station_name should identify 99.9 FM / Sable / Radio Free Chauncey (got: %s)" % _as_str(last_rad[0])
			)
			assert_gt(_as_str(last_rad[1]).strip_edges().length(), 0, "[W07] radio_station_changed track_or_line must be non-empty")

	# 3. Real-Time DSP PCM Validation for ALL 4 Audio Generators
	# 3a. SFXPatches (canonical sfx_* patch IDs + generate_patch_pcm / generate_pcm_buffer / generate_test_buffer + multi-ID retry)
	var sfx_script: Resource = load_res("res://audio/SFXPatches.gd")
	var sfx_inst: Object = _instantiate_script_object("res://audio/SFXPatches.gd", sandbox, "W07.sfx_patches", false)
	var sfx_payload: Variant = null
	var sfx_methods: Array = [
		&"generate_patch_pcm",
		&"generate_pcm_buffer",
		&"generate_test_buffer",
		&"synthesize_preview_buffer",
		&"generate_patch_frames",
		&"synthesize_patch",
		&"render_patch",
		&"generate_sfx",
		&"get_wav_stream",
		&"build_wav",
		&"get_patch_wav",
		&"get_patch",
	]
	var sfx_patch_ids: Array = [
		&"sfx_lorentz_railgun",
		&"sfx_coil_nailer",
		&"sfx_cryo_scatter",
		&"sfx_zucrow_carbine",
		&"lorentz_railgun",
		&"coil_nailer_2k1",
		&"explosion",
	]
	var sfx_found_nonempty: bool = false
	for sfx_host_v: Variant in [sfx_inst, sfx_script, audio_synth]:
		if not _is_valid_obj(sfx_host_v):
			continue
		var sfx_host: Object = sfx_host_v as Object
		for sm_v: Variant in sfx_methods:
			var sm_sn: StringName = sm_v
			if not sfx_host.has_method(sm_sn):
				continue
			for pid_v: Variant in sfx_patch_ids:
				var pid: StringName = pid_v
				var pid_s: String = str(pid)
				var sfx_call: Dictionary = _invoke_contract(
					sfx_host,
					[sm_sn],
					[[pid, 2048], [pid_s, 2048], [pid], [pid_s]],
					"W07.dsp_sfx_" + pid_s,
					false
				)
				if bool(sfx_call.get("ok", false)):
					var cand_sfx: Variant = sfx_call.get("value", null)
					if _is_nonempty_dsp_payload(cand_sfx):
						sfx_payload = cand_sfx
						sfx_found_nonempty = true
						break
					elif sfx_payload == null and (cand_sfx is PackedVector2Array or cand_sfx is AudioStreamWAV):
						sfx_payload = cand_sfx
			if sfx_found_nonempty:
				break
		if sfx_found_nonempty:
			break
	_verify_dsp_buffer(sfx_payload, "SFXPatches")

	# 3b. AureliusVocoder
	var voc_script: Resource = load_res("res://audio/AureliusVocoder.gd")
	var voc_inst: Object = _instantiate_script_object("res://audio/AureliusVocoder.gd", sandbox, "W07.vocoder", false)
	var voc_payload: Variant = null
	var voc_methods: Array = [
		&"generate_pcm_buffer",
		&"synthesize_text",
		&"generate_speech_frames",
		&"render_frames",
		&"synthesize",
		&"synthesize_vocoder_frames",
		&"fill_buffer",
		&"generate_patch_pcm",
		&"generate_test_buffer",
	]
	var voc_found: bool = false
	for voc_host_v: Variant in [voc_inst, voc_script, audio_synth]:
		if not _is_valid_obj(voc_host_v):
			continue
		var voc_host: Object = voc_host_v as Object
		for vm_v: Variant in voc_methods:
			var vm_sn: StringName = vm_v
			if not voc_host.has_method(vm_sn):
				continue
			var voc_arg_sets: Array = (
				[[&"vocoder", 4096], [&"vocoder", 2048]]
				if (vm_sn == &"generate_test_buffer" or vm_sn == &"generate_patch_pcm")
				else [["BOILER ZERO COMPLIANCE REQUIRED", 4096], ["BOILER ZERO COMPLIANCE REQUIRED"], [4096]]
			)
			var voc_call: Dictionary = _invoke_contract(
				voc_host,
				[vm_sn],
				voc_arg_sets,
				"W07.dsp_vocoder",
				false
			)
			if bool(voc_call.get("ok", false)):
				var cand_voc: Variant = voc_call.get("value", null)
				if _is_nonempty_dsp_payload(cand_voc):
					voc_payload = cand_voc
					voc_found = true
					break
				elif voc_payload == null and (cand_voc is PackedVector2Array or cand_voc is AudioStreamWAV):
					voc_payload = cand_voc
		if voc_found:
			break
	_verify_dsp_buffer(voc_payload, "AureliusVocoder")

	# 3c. SynthwaveSequencer
	var seq_script: Resource = load_res("res://audio/SynthwaveSequencer.gd")
	var seq_inst: Object = _instantiate_script_object("res://audio/SynthwaveSequencer.gd", sandbox, "W07.synthwave", false)
	if seq_inst != null:
		_write_state(seq_inst, [&"set_heat_level", &"set_intensity", &"set_layer"], ["heat_level", "heat_stars", "intensity_layer"], 3, "W07.seq_heat3", false)
	var seq_payload: Variant = null
	var seq_methods: Array = [
		&"generate_pcm_buffer",
		&"render_frames",
		&"generate_frames",
		&"synthesize_frames",
		&"render_synthwave_frames",
		&"fill_buffer",
		&"step_frames",
		&"generate_patch_pcm",
		&"generate_test_buffer",
	]
	var seq_found: bool = false
	for seq_host_v: Variant in [seq_inst, seq_script, audio_synth]:
		if not _is_valid_obj(seq_host_v):
			continue
		var seq_host: Object = seq_host_v as Object
		for qm_v: Variant in seq_methods:
			var qm_sn: StringName = qm_v
			if not seq_host.has_method(qm_sn):
				continue
			var seq_arg_sets: Array = (
				[[&"synthwave", 4096], [&"synthwave", 2048]]
				if (qm_sn == &"generate_test_buffer" or qm_sn == &"generate_patch_pcm")
				else [[4096], [2048], []]
			)
			var seq_call: Dictionary = _invoke_contract(
				seq_host,
				[qm_sn],
				seq_arg_sets,
				"W07.dsp_synthwave",
				false
			)
			if bool(seq_call.get("ok", false)):
				var cand_seq: Variant = seq_call.get("value", null)
				if _is_nonempty_dsp_payload(cand_seq):
					seq_payload = cand_seq
					seq_found = true
					break
				elif seq_payload == null and (cand_seq is PackedVector2Array or cand_seq is AudioStreamWAV):
					seq_payload = cand_seq
		if seq_found:
			break
	_verify_dsp_buffer(seq_payload, "SynthwaveSequencer")

	# 3d. EngineAudioNode3D
	var eng_script: Resource = load_res("res://audio/EngineAudioNode3D.gd")
	var eng_inst: Object = _instantiate_script_object("res://audio/EngineAudioNode3D.gd", sandbox, "W07.engine_audio", false)
	if eng_inst != null:
		_write_state(eng_inst, [&"set_rpm"], ["rpm", "current_rpm"], 3200.0, "W07.eng_rpm", false)
		_write_state(eng_inst, [&"set_throttle"], ["throttle"], 0.75, "W07.eng_throttle", false)
		_invoke_contract(eng_inst, [&"set_engine_state", &"update_engine"], [[3200.0, 0.75, 0.0], [3200.0, 0.75]], "W07.eng_state", false)
		_invoke_contract(eng_inst, [&"trigger_train_horn", &"set_horn_active"], [[true], []], "W07.eng_horn", false)
	var eng_payload: Variant = null
	var eng_methods: Array = [
		&"generate_pcm_buffer",
		&"render_frames",
		&"generate_frames",
		&"synthesize_frames",
		&"render_engine_frames",
		&"fill_buffer",
		&"generate_patch_pcm",
		&"generate_test_buffer",
	]
	var eng_found: bool = false
	for eng_host_v: Variant in [eng_inst, eng_script, audio_synth]:
		if not _is_valid_obj(eng_host_v):
			continue
		var eng_host: Object = eng_host_v as Object
		for em_v: Variant in eng_methods:
			var em_sn: StringName = em_v
			if not eng_host.has_method(em_sn):
				continue
			var eng_arg_sets: Array = (
				[[&"engine", 4096], [&"engine", 2048]]
				if (em_sn == &"generate_test_buffer" or em_sn == &"generate_patch_pcm")
				else [[4096], [2048], []]
			)
			var eng_call: Dictionary = _invoke_contract(
				eng_host,
				[em_sn],
				eng_arg_sets,
				"W07.dsp_engine",
				false
			)
			if bool(eng_call.get("ok", false)):
				var cand_eng: Variant = eng_call.get("value", null)
				if _is_nonempty_dsp_payload(cand_eng):
					eng_payload = cand_eng
					eng_found = true
					break
				elif eng_payload == null and (cand_eng is PackedVector2Array or cand_eng is AudioStreamWAV):
					eng_payload = cand_eng
		if eng_found:
			break
	_verify_dsp_buffer(eng_payload, "EngineAudioNode3D")


# ==============================================================================
# W08: PROFESSOR WITT FULL R4 ADVISOR LIFECYCLE (HEADSHOTS, VOICE, BUS, UI)
# ==============================================================================

func _test_w08_professor_witt_advisor_r4_lifecycle() -> void:
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var captures: Array = []
	await _w08_body(captures)
	_disconnect_all(captures)
	var cd_clean: Node = get_autoload(&"CampusDirector")
	_reset_heat_clean(cd_clean, gs_clean)
	if gs_clean != null:
		if gs_clean.has_method(&"set_health"):
			_invoke_contract(gs_clean, [&"set_health"], [[100.0, 50.0], [100.0]], "W08.restore_hp_armor", false)
		else:
			_write_state(gs_clean, [&"set_player_health", &"set_health"], ["player_health", "health", "hp"], 100.0, "W08.restore_hp", false)
	_restore_game_state_dict(gs_clean, orig_gs, "W08.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _compute_image_quadrant_signature(img: Image) -> String:
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w <= 0 or h <= 0:
		return ""
	var parts: Array = []
	for qy: int in range(2):
		for qx: int in range(2):
			var sum_r: float = 0.0
			var sum_g: float = 0.0
			var sum_b: float = 0.0
			var samples: int = 0
			for sy: int in range(4):
				for sx: int in range(4):
					var px: int = clampi(int((float(qx) * 0.5 + (float(sx) + 0.5) * 0.125) * float(w)), 0, w - 1)
					var py: int = clampi(int((float(qy) * 0.5 + (float(sy) + 0.5) * 0.125) * float(h)), 0, h - 1)
					var c: Color = img.get_pixel(px, py)
					sum_r += c.r
					sum_g += c.g
					sum_b += c.b
					samples += 1
			var inv_s: float = 1.0 / float(samples)
			parts.append("%d,%d,%d" % [int(round(sum_r * inv_s * 64.0)), int(round(sum_g * inv_s * 64.0)), int(round(sum_b * inv_s * 64.0))])
	return "|".join(PackedStringArray(parts))


func _scan_dir_for_extension(res_dir: String, ext_lower: String, excluded_dirs: Array, out_matches: Array) -> void:
	var dir: DirAccess = DirAccess.open(res_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var joined: String = res_dir.path_join(entry)
			if dir.current_is_dir():
				if not excluded_dirs.has(entry):
					_scan_dir_for_extension(joined, ext_lower, excluded_dirs, out_matches)
			else:
				if entry.to_lower().ends_with(ext_lower):
					out_matches.append(joined)
		entry = dir.get_next()
	dir.list_dir_end()


func _name_has_any_token(low_name: String, tokens: Array) -> bool:
	for t_v: Variant in tokens:
		var tok: String = _as_str(t_v)
		if not tok.is_empty() and low_name.contains(tok):
			return true
	return false


func _find_panel_portrait_and_caption(panel: Node) -> Dictionary:
	var all_nodes: Array = [panel]
	_collect_descendants(panel, all_nodes)
	var decorative_tokens: Array = [
		"frame", "border", "bg", "background", "shadow",
		"hint", "dismiss", "header", "channel", "tag",
	]
	var portrait_strong: Array = ["portrait", "avatar", "headshot"]
	var portrait_medium: Array = ["witt", "face", "photo", "image"]
	var caption_strong: Array = ["caption", "dialogue", "message", "body", "subtitle", "speech", "quote", "guidance"]
	var caption_medium: Array = ["line", "text", "advice", "content"]

	var portrait_rect: TextureRect = null
	var best_portrait_score: int = -1
	var fallback_portrait: TextureRect = null

	var caption_node: Node = null
	var best_caption_score: int = -1
	var fallback_caption: Node = null

	for n_var: Variant in all_nodes:
		if n_var is TextureRect:
			var tex_rect: TextureRect = n_var
			var low_tex: String = tex_rect.name.to_lower()
			var is_portrait_decorative: bool = _name_has_any_token(low_tex, decorative_tokens) or low_tex.contains("title")
			if is_portrait_decorative:
				if fallback_portrait == null:
					fallback_portrait = tex_rect
				continue
			var p_score: int = 1
			if _name_has_any_token(low_tex, portrait_strong):
				p_score = 3
			elif _name_has_any_token(low_tex, portrait_medium):
				p_score = 2
			if p_score > best_portrait_score:
				best_portrait_score = p_score
				portrait_rect = tex_rect
		elif n_var is RichTextLabel or n_var is Label:
			var lbl: Node = n_var
			var low_n: String = lbl.name.to_lower()
			var is_caption_decorative: bool = (
				_name_has_any_token(low_n, decorative_tokens)
				or low_n.contains("speaker")
				or low_n.replace("subtitle", "").contains("title")
			)
			if is_caption_decorative:
				if fallback_caption == null:
					fallback_caption = lbl
				continue
			var c_score: int = 1
			if _name_has_any_token(low_n, caption_strong):
				c_score = 3
			elif _name_has_any_token(low_n, caption_medium):
				c_score = 2
			if c_score > best_caption_score:
				best_caption_score = c_score
				caption_node = lbl

	if portrait_rect == null:
		portrait_rect = fallback_portrait
	if caption_node == null:
		caption_node = fallback_caption
	return {"portrait": portrait_rect, "caption": caption_node}


func _read_caption_text(caption_node: Node) -> String:
	if caption_node is Label:
		return (caption_node as Label).text
	if caption_node is RichTextLabel:
		return (caption_node as RichTextLabel).text
	return ""


func _w08_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var campus_dir: Node = get_autoload(&"CampusDirector")
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(event_bus, "[W08] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W08] GameState autoload required"):
		return
	if not assert_not_null(campus_dir, "[W08] CampusDirector autoload required"):
		return
	if not assert_not_null(advisor, "[W08] ProfessorWittAdvisor autoload required"):
		return

	if not assert_file_exists("res://ui/AdvisorPanel.tscn", "[W08] res://ui/AdvisorPanel.tscn must exist"):
		return
	if not assert_file_exists("res://assets/audio/advisor/witt_lines_manifest.json", "[W08] witt_lines_manifest.json must exist"):
		return

	# 1. All 6 Bundled 1500x2000 Headshots (Texture2D API + Raw Image Pixel Variance + Distinctness)
	var expr_ids_var: Variant = safe_call(advisor, &"get_all_expression_ids", [], [])
	var portrait_sigs: Dictionary = {}
	for expr_var: Variant in CANONICAL_WITT_EXPRESSIONS:
		var expr: StringName = expr_var
		var expr_s: String = str(expr)
		assert_true(_container_has_id(expr_ids_var, expr), "[W08] get_all_expression_ids() missing: " + expr_s)

		var jpg_res: String = "res://assets/textures/advisor/witt_%s.jpg" % expr_s
		if not assert_file_exists(jpg_res, "[W08] Bundled Witt portrait missing: " + jpg_res):
			continue

		var tex_v: Variant = safe_call(advisor, &"get_portrait_texture", [expr], null)
		if assert_true(tex_v is Texture2D, "[W08] get_portrait_texture(%s) must return non-null Texture2D" % expr_s):
			var tex: Texture2D = tex_v
			assert_eq(tex.get_width(), 1500, "[W08] Portrait Texture2D width must be 1500 for " + expr_s)
			assert_eq(tex.get_height(), 2000, "[W08] Portrait Texture2D height must be 2000 for " + expr_s)

		var jpg_abs: String = ProjectSettings.globalize_path(jpg_res)
		var img: Image = Image.load_from_file(jpg_abs)
		if assert_true(img != null and not img.is_empty(), "[W08] Image.load_from_file must succeed for " + jpg_res):
			if img.is_compressed():
				img.decompress()
			var img_w: int = img.get_width()
			var img_h: int = img.get_height()
			assert_eq(img_w, 1500, "[W08] Raw portrait width must be 1500 for " + expr_s)
			assert_eq(img_h, 2000, "[W08] Raw portrait height must be 2000 for " + expr_s)
			if img_w < 1500 or img_h < 2000:
				continue

			var min_luma: float = 1.0
			var max_luma: float = 0.0
			for gy: int in range(10):
				for gx: int in range(10):
					var px: int = clampi(int((float(gx) + 0.5) * (float(img_w) / 10.0)), 0, img_w - 1)
					var py: int = clampi(int((float(gy) + 0.5) * (float(img_h) / 10.0)), 0, img_h - 1)
					var c: Color = img.get_pixel(px, py)
					var luma: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
					if luma < min_luma:
						min_luma = luma
					if luma > max_luma:
						max_luma = luma
			assert_gt(max_luma - min_luma, 0.10, "[W08] Portrait %s must have real photographic luminance variance (> 0.10)" % expr_s)
			portrait_sigs[_compute_image_quadrant_signature(img)] = true

	assert_eq(portrait_sigs.size(), 6, "[W08] All 6 bundled Professor Witt headshots must be visually distinct (got %d unique)" % portrait_sigs.size())

	# 2. All 13 Video-Derived Voice .ogg Clips + Manifest + Zero .mp4 Inside res://assets/
	var clip_ids_var: Variant = safe_call(advisor, &"get_all_clip_ids", [], [])
	for clip_var: Variant in CANONICAL_WITT_CLIPS:
		var clip_id: StringName = clip_var
		var clip_s: String = str(clip_id)
		assert_true(_container_has_id(clip_ids_var, clip_id), "[W08] get_all_clip_ids() missing: " + clip_s)

		var ogg_res: String = "res://assets/audio/advisor/%s.ogg" % clip_s
		if assert_file_exists(ogg_res, "[W08] Bundled Witt voice clip missing: " + ogg_res):
			var ogg_abs: String = ProjectSettings.globalize_path(ogg_res)
			var f_ogg: FileAccess = FileAccess.open(ogg_abs, FileAccess.READ)
			if assert_not_null(f_ogg, "[W08] Unable to open voice clip: " + ogg_res):
				assert_gt(float(f_ogg.get_length()), 4096.0, "[W08] Voice clip file must be > 4096 bytes: " + ogg_res)
				f_ogg.close()

		var stream_v: Variant = safe_call(advisor, &"get_voice_stream", [clip_id], null)
		if assert_true(stream_v is AudioStream, "[W08] get_voice_stream(%s) must return valid AudioStream" % clip_s):
			var stream: AudioStream = stream_v
			var dur: float = float(stream.get_length())
			assert_gt(dur, 0.5, "[W08] Voice stream duration must be > 0.5s for " + clip_s)
			assert_lt(dur, 60.0, "[W08] Voice stream duration must be < 60.0s for " + clip_s)
			if stream is AudioStreamOggVorbis:
				assert_not_null((stream as AudioStreamOggVorbis).packet_sequence, "[W08] Ogg Vorbis stream must have non-null packet_sequence for " + clip_s)
			elif stream is AudioStreamWAV:
				assert_gt(float((stream as AudioStreamWAV).data.size()), 4096.0, "[W08] WAV stream data must be > 4096 bytes for " + clip_s)

	var manifest_text: String = read_text_file("res://assets/audio/advisor/witt_lines_manifest.json")
	var manifest_json: JSON = JSON.new()
	var manifest_err: int = manifest_json.parse(manifest_text)
	assert_eq(manifest_err, OK, "[W08] witt_lines_manifest.json must parse as valid JSON")
	if manifest_err == OK:
		for clip_var2: Variant in CANONICAL_WITT_CLIPS:
			var cid_str: String = _as_str(clip_var2)
			assert_true(manifest_text.contains(cid_str), "[W08] witt_lines_manifest.json must account for cue: " + cid_str)

	var leaked_mp4s: Array = []
	_scan_dir_for_extension("res://assets", ".mp4", [], leaked_mp4s)
	assert_eq(leaked_mp4s.size(), 0, "[W08] ZERO .mp4 files allowed inside res://assets/ (found: %s)" % str(leaked_mp4s))

	# 3. Clean Voice_Advisor Audio Bus Verification
	var adv_bus_idx: int = AudioServer.get_bus_index(&"Voice_Advisor")
	if assert_ge(float(adv_bus_idx), 0.0, "[W08] Voice_Advisor audio bus must exist in AudioServer"):
		assert_eq(AudioServer.get_bus_send(adv_bus_idx), &"Master", "[W08] Voice_Advisor bus must route directly to Master")
		var fx_count: int = AudioServer.get_bus_effect_count(adv_bus_idx)
		for fx_i: int in range(fx_count):
			var fx: AudioEffect = AudioServer.get_bus_effect(adv_bus_idx, fx_i)
			assert_false(fx is AudioEffectChorus, "[W08] Voice_Advisor bus must NOT have AudioEffectChorus")
			assert_false(fx is AudioEffectBandPassFilter, "[W08] Voice_Advisor bus must NOT have AudioEffectBandPassFilter")
			assert_false(fx is AudioEffectDistortion, "[W08] Voice_Advisor bus must NOT have AudioEffectDistortion")
	var aur_bus_idx: int = AudioServer.get_bus_index(&"Voice_Aurelius")
	assert_ge(float(aur_bus_idx), 0.0, "[W08] Voice_Aurelius bus must exist")
	assert_ne(aur_bus_idx, adv_bus_idx, "[W08] Voice_Advisor must be separate from Voice_Aurelius")
	assert_true(read_text_file("res://default_bus_layout.tres").contains("Voice_Advisor"), "[W08] default_bus_layout.tres must define Voice_Advisor")

	# 4. AdvisorPanel.tscn + Real Organic Lifecycle Triggers (ZERO EventBus.emit_signal faking!)
	var sandbox: Node3D = get_test_sandbox()
	var panel: Node = instantiate_scene("res://ui/AdvisorPanel.tscn", sandbox)
	if not assert_not_null(panel, "[W08] AdvisorPanel.tscn must instantiate"):
		return
	await step_frames(2)

	var panel_parts: Dictionary = _find_panel_portrait_and_caption(panel)
	var portrait_rect: TextureRect = panel_parts.get("portrait", null)
	var caption_node: Node = panel_parts.get("caption", null)
	if not assert_not_null(portrait_rect, "[W08] AdvisorPanel must contain a portrait TextureRect"):
		return
	if not assert_not_null(caption_node, "[W08] AdvisorPanel must contain a caption Label/RichTextLabel"):
		return

	var cap_adv: Dictionary = _track_capture(captures, event_bus, &"advisor_message")

	# 4a. Story cues: witt_m01_wakeup (calm), witt_m03_walc_stealth (profile_left), witt_m05_lawson_siege (profile_right)
	var fired_m01: Variant = safe_call(advisor, &"trigger_cue", [&"witt_m01_wakeup", true], false)
	await step_frames(2)
	assert_true(_as_bool(fired_m01, false), "[W08] trigger_cue(witt_m01_wakeup, true) must succeed")
	var tex_calm: Texture2D = portrait_rect.texture
	assert_not_null(tex_calm, "[W08] AdvisorPanel portrait must load after witt_m01_wakeup")

	var fired_m03: Variant = safe_call(advisor, &"trigger_cue", [&"witt_m03_walc_stealth", true], false)
	await step_frames(2)
	assert_true(_as_bool(fired_m03, false), "[W08] trigger_cue(witt_m03_walc_stealth, true) must succeed")
	var tex_left: Texture2D = portrait_rect.texture
	assert_ne(tex_left, tex_calm, "[W08] witt_m03_walc_stealth (profile_left) must update portrait away from calm")

	var fired_m05: Variant = safe_call(advisor, &"trigger_cue", [&"witt_m05_lawson_siege", true], false)
	await step_frames(2)
	assert_true(_as_bool(fired_m05, false), "[W08] trigger_cue(witt_m05_lawson_siege, true) must succeed")
	var tex_right: Texture2D = portrait_rect.texture
	assert_not_null(tex_right, "[W08] AdvisorPanel portrait must load after witt_m05_lawson_siege (profile_right)")
	assert_ne(tex_right, tex_left, "[W08] witt_m05_lawson_siege (profile_right) must update portrait away from profile_left")
	assert_ne(tex_right, tex_calm, "[W08] witt_m05_lawson_siege (profile_right) must update portrait away from calm")

	# 4b. High-Heat (4-star / 5-star) driven organically through CampusDirector (NO EventBus faking!)
	_reset_heat_clean(campus_dir, game_state)
	await step_frames(1)
	var pre_heat_adv: int = int(cap_adv.get("count", 0))
	_invoke_contract(campus_dir, [&"add_heat", &"set_heat_score", &"set_heat"], [[720.0, &"w08_high_heat"], [720.0]], "W08.drive_4star", true)
	await step_frames(2)
	_invoke_contract(campus_dir, [&"add_heat", &"set_heat_score", &"set_heat"], [[280.0, &"w08_5star"], [1000.0]], "W08.drive_5star", false)
	await step_frames(2)

	var saw_high_heat_cue: bool = false
	var saw_high_heat_concerned: bool = false
	var adv_list: Array = cap_adv.get("args", [])
	for i_h: int in range(pre_heat_adv, adv_list.size()):
		var em_h: Array = adv_list[i_h]
		if em_h.size() >= 4 and _as_str(em_h[3]) == "witt_heat_high":
			saw_high_heat_cue = true
			if _as_str(em_h[1]) == "concerned":
				saw_high_heat_concerned = true
				break
	assert_true(saw_high_heat_cue, "[W08] Escalating CampusDirector to 4-star/5-star Heat must organically trigger witt_heat_high via advisor_message")
	assert_true(saw_high_heat_concerned, "[W08] Organic witt_heat_high cue must use 'concerned' expression")
	var tex_concerned: Texture2D = portrait_rect.texture
	if tex_concerned != null and tex_calm != null:
		assert_ne(tex_concerned, tex_calm, "[W08] Concerned portrait during 4-star/5-star Heat must differ from calm portrait")
	_reset_heat_clean(campus_dir, game_state)

	# 4c. Low-HP (< 30%) driven organically through Player / GameState (NO EventBus faking!)
	# Normalize GameState vitals to hp=100.0, armor=50.0 right before 4c so leftover Free-Roam armor=100.0 cannot skew damage math.
	if not bool(_invoke_contract(game_state, [&"set_health"], [[100.0, 50.0]], "W08.norm_hp_armor", false).get("ok", false)):
		_write_state(game_state, [&"set_player_health", &"set_health"], ["hp", "health", "player_health"], 100.0, "W08.norm_hp", false)
		_write_state(game_state, [&"set_armor"], ["armor", "player_armor"], 50.0, "W08.norm_armor", false)
	await step_frames(1)

	# Deal 128.0 dmg (50 armor + 78 hp -> 22.0 hp = 22% < 30%) via damage methods; separate from set_health(22.0, 0.0) so set_health(128.0) is impossible!
	var pre_hp_adv: int = int(cap_adv.get("count", 0))
	var drove_low_hp: bool = false
	if FileAccess.file_exists(ProjectSettings.globalize_path("res://entities/player/Player.tscn")):
		var p_node: Node = instantiate_scene("res://entities/player/Player.tscn", sandbox)
		if p_node != null:
			await step_frames(1)
			var dmg_p: Dictionary = _invoke_contract(
				p_node,
				[&"take_damage", &"apply_damage", &"damage"],
				[[128.0, Vector3.ZERO, false], [128.0, Vector3.ZERO], [128.0]],
				"W08.player_damage_low_hp",
				false
			)
			if bool(dmg_p.get("ok", false)):
				drove_low_hp = true
			else:
				var set_p: Dictionary = _invoke_contract(
					p_node,
					[&"set_health", &"set_player_health"],
					[[22.0, 0.0], [22.0]],
					"W08.player_set_low_hp",
					false
				)
				if bool(set_p.get("ok", false)):
					drove_low_hp = true
	if not drove_low_hp:
		var gs_dmg: Dictionary = _invoke_contract(
			game_state,
			[&"apply_player_damage", &"damage_player"],
			[[128.0, Vector3.ZERO, false], [128.0, Vector3.ZERO], [128.0]],
			"W08.gs_damage_low_hp",
			false
		)
		if bool(gs_dmg.get("ok", false)):
			drove_low_hp = true
		else:
			var gs_set: Dictionary = _invoke_contract(
				game_state,
				[&"set_health", &"set_player_health"],
				[[22.0, 0.0], [22.0]],
				"W08.gs_set_low_hp",
				true
			)
			drove_low_hp = bool(gs_set.get("ok", false))
	await step_frames(2)

	var saw_low_hp_cue: bool = false
	adv_list = cap_adv.get("args", [])
	for i_hp: int in range(pre_hp_adv, adv_list.size()):
		var em_hp: Array = adv_list[i_hp]
		if em_hp.size() >= 4 and _as_str(em_hp[3]) == "witt_low_hp":
			saw_low_hp_cue = true
			break
	assert_true(saw_low_hp_cue, "[W08] Dropping player HP below 30% via Player/GameState must organically trigger witt_low_hp")

	# 4d. Grass Violation via CampusDirector (STRICT organic check — NO manual advisor.trigger_cue fallback!)
	var pre_grass_adv: int = int(cap_adv.get("count", 0))
	_invoke_contract(
		campus_dir,
		[&"report_grass_violation", &"trigger_grass_violation", &"check_memorial_mall_grass"],
		[[Vector3(-20.0, 0.0, 120.0)], []],
		"W08.grass_cd",
		true
	)
	await step_frames(2)
	var saw_grass_cue: bool = false
	var saw_grass_skeptical: bool = false
	adv_list = cap_adv.get("args", [])
	for i_gr: int in range(pre_grass_adv, adv_list.size()):
		var em_gr: Array = adv_list[i_gr]
		if em_gr.size() >= 4 and _as_str(em_gr[3]) == "witt_grass_violation":
			saw_grass_cue = true
			if _as_str(em_gr[1]) == "skeptical":
				saw_grass_skeptical = true
			break
	assert_true(saw_grass_cue, "[W08] CampusDirector.report_grass_violation() must organically trigger witt_grass_violation via advisor_message")
	assert_true(saw_grass_skeptical, "[W08] Organic witt_grass_violation cue must use 'skeptical' expression")

	# 4e. [K] Manual Consult: consult_advisor()
	var pre_consult: int = int(cap_adv.get("count", 0))
	var consult_res: Dictionary = _invoke_contract(advisor, [&"consult_advisor"], [[]], "W08.consult_advisor", true)
	if not bool(consult_res.get("ok", false)):
		return
	await step_frames(2)
	assert_gt(float(int(cap_adv.get("count", 0))), float(pre_consult), "[W08] consult_advisor() must emit advisor_message")

	adv_list = cap_adv.get("args", [])
	if not adv_list.is_empty():
		var last_adv: Array = adv_list[adv_list.size() - 1]
		if assert_ge(float(last_adv.size()), 5.0, "[W08] advisor_message must carry 5 arguments"):
			var last_expr: String = _as_str(last_adv[1])
			var last_line: String = _as_str(last_adv[2])
			var last_clip: String = _as_str(last_adv[3])
			assert_true(_container_has_id(CANONICAL_WITT_EXPRESSIONS, last_expr), "[W08] consult_advisor expression must be canonical: " + last_expr)
			assert_gt(last_line.strip_edges().length(), 0, "[W08] consult_advisor line_text must be non-empty")
			assert_true(_container_has_id(CANONICAL_WITT_CLIPS, last_clip), "[W08] consult_advisor audio_clip_id must be canonical: " + last_clip)

			if assert_not_null(portrait_rect.texture, "[W08] AdvisorPanel TextureRect must show active portrait after consult"):
				assert_eq(portrait_rect.texture.get_width(), 1500, "[W08] AdvisorPanel displayed portrait width must be 1500")
				assert_eq(portrait_rect.texture.get_height(), 2000, "[W08] AdvisorPanel displayed portrait height must be 2000")
			var cap_text: String = _read_caption_text(caption_node)
			assert_true(cap_text.contains(last_line) or (last_line.contains(cap_text.strip_edges()) and cap_text.strip_edges().length() > 0), "[W08] AdvisorPanel caption must display the emitted guidance text")
			if panel is CanvasItem:
				assert_true((panel as CanvasItem).visible, "[W08] AdvisorPanel (CanvasItem) must be visible while displaying Professor Witt cue")
			elif panel is CanvasLayer:
				assert_true((panel as CanvasLayer).visible, "[W08] AdvisorPanel (CanvasLayer) must be visible while displaying Professor Witt cue")
			else:
				fail("[W08] AdvisorPanel root must be CanvasItem or CanvasLayer with verifiable visibility (got: %s)" % panel.get_class())
			assert_true(portrait_rect.is_visible_in_tree(), "[W08] AdvisorPanel portrait TextureRect must be visible in scene tree while cue is active")
			if caption_node is CanvasItem:
				assert_true((caption_node as CanvasItem).is_visible_in_tree(), "[W08] AdvisorPanel caption node must be visible in scene tree while cue is active")


# ==============================================================================
# W09: FULL JSON SAVE/LOAD PERSISTENCE ROUND-TRIP + UNCONDITIONAL CLEANUP
# ==============================================================================

func _test_w09_json_save_load_persistence_roundtrip() -> void:
	var game_state: Node = get_autoload(&"GameState")
	var save_mgr: Node = get_autoload(&"SaveManager")
	var gfx_mgr: Node = get_autoload(&"GraphicsPresetManager")

	var orig_preset: StringName = _snapshot_graphics_preset(gfx_mgr, game_state)
	var orig_snapshot: Dictionary = _snapshot_game_state_dict(game_state)
	var orig_music_db: float = _snapshot_music_base_db()

	var cleanup_ctx: Dictionary = {"save_abs_path": "", "had_preexisting": false, "preexisting_bytes": PackedByteArray()}
	await _w09_body(game_state, save_mgr, gfx_mgr, cleanup_ctx)

	# UNCONDITIONAL CLEANUP (runs even if assertions fail mid-body!)
	var save_abs: String = _as_str(cleanup_ctx.get("save_abs_path", ""))
	if bool(cleanup_ctx.get("had_preexisting", false)):
		var restore_f: FileAccess = FileAccess.open(save_abs, FileAccess.WRITE)
		if restore_f != null:
			restore_f.store_buffer(cleanup_ctx.get("preexisting_bytes", PackedByteArray()) as PackedByteArray)
			restore_f.close()
	else:
		if save_abs != "" and FileAccess.file_exists(save_abs):
			var rm_err: int = DirAccess.remove_absolute(save_abs)
			assert_eq(rm_err, OK, "[W09] Cleanup DirAccess.remove_absolute must delete isolated test save slot")
		if save_abs != "":
			assert_false(FileAccess.file_exists(save_abs), "[W09] Isolated test save file must NOT remain on disk after teardown: " + save_abs)

	# Restore exact snapshotted GraphicsPresetManager preset BEFORE GameState.from_dict() (never hardcode RTX_ULTRA!),
	# then clear any Witt/Audio state triggered by ending_b_root_access / is_freeroam mutations inside W09.
	_restore_graphics_preset(gfx_mgr, game_state, orig_preset, "W09.restore_preset")
	_restore_game_state_dict(game_state, orig_snapshot, "W09.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _assert_variant_equal_normalized(actual: Variant, expected: Variant, path_ctx: String) -> bool:
	if actual == null and expected == null:
		return true
	if (actual is int or actual is float) and (expected is int or expected is float):
		return assert_approx(float(actual), float(expected), 0.001, "[W09] Numeric mismatch at %s" % path_ctx)
	if (actual is String or actual is StringName) and (expected is String or expected is StringName):
		return assert_eq(str(actual), str(expected), "[W09] String mismatch at %s" % path_ctx)
	if actual is bool and expected is bool:
		return assert_eq(bool(actual), bool(expected), "[W09] Bool mismatch at %s" % path_ctx)
	if actual is Dictionary and expected is Dictionary:
		var a_dict: Dictionary = actual
		var e_dict: Dictionary = expected
		var ok_d: bool = assert_eq(a_dict.size(), e_dict.size(), "[W09] Dictionary key count mismatch at %s" % path_ctx)
		for k_var: Variant in e_dict.keys():
			var k_str: String = _as_str(k_var)
			var found_k: bool = false
			var a_val: Variant = null
			if a_dict.has(k_var):
				found_k = true
				a_val = a_dict.get(k_var, null)
			elif a_dict.has(k_str):
				found_k = true
				a_val = a_dict.get(k_str, null)
			elif a_dict.has(StringName(k_str)):
				found_k = true
				a_val = a_dict.get(StringName(k_str), null)
			if not assert_true(found_k, "[W09] Missing key '%s' at %s" % [k_str, path_ctx]):
				ok_d = false
				continue
			ok_d = _assert_variant_equal_normalized(a_val, e_dict.get(k_var, null), path_ctx + "." + k_str) and ok_d
		return ok_d
	if actual is Array and expected is Array:
		var a_arr: Array = actual
		var e_arr: Array = expected
		var ok_a: bool = assert_eq(a_arr.size(), e_arr.size(), "[W09] Array length mismatch at %s" % path_ctx)
		var min_len: int = mini(a_arr.size(), e_arr.size())
		for i: int in range(min_len):
			ok_a = _assert_variant_equal_normalized(a_arr[i], e_arr[i], "%s[%d]" % [path_ctx, i]) and ok_a
		return ok_a
	return assert_eq(actual, expected, "[W09] Value mismatch at %s" % path_ctx)


func _w09_body(game_state: Node, save_mgr: Node, gfx_mgr: Node, cleanup_ctx: Dictionary) -> void:
	if not assert_not_null(game_state, "[W09] GameState autoload required"):
		return
	if not assert_not_null(save_mgr, "[W09] SaveManager autoload required"):
		return
	if not assert_not_null(gfx_mgr, "[W09] GraphicsPresetManager autoload required"):
		return

	# Inspect SaveManager method list and MAX_SLOTS to select a valid in-range slot matching its contract
	var save_candidates: Array = [&"save_game", &"save_slot", &"save_to_slot", &"save"]
	var load_candidates: Array = [&"load_game", &"load_slot", &"load_from_slot", &"load"]
	var sm_methods: Dictionary = _build_method_map(save_mgr)
	var use_int_slot: bool = false
	for sc_var: Variant in save_candidates:
		var sc_str: String = _as_str(sc_var)
		if sm_methods.has(sc_str):
			var info: Dictionary = sm_methods.get(sc_str, {})
			var p_defs: Array = info.get("args", [])
			if p_defs.size() >= 1 and p_defs[0] is Dictionary:
				var p0: Dictionary = p_defs[0]
				if int(p0.get("type", TYPE_NIL)) == TYPE_INT:
					use_int_slot = true
			break

	var max_slots: int = 3
	var sm_script_v: Variant = save_mgr.get_script()
	if sm_script_v is Script:
		var sm_consts: Dictionary = (sm_script_v as Script).get_script_constant_map()
		if sm_consts.has("MAX_SLOTS"):
			var ms_const: int = int(_as_float(sm_consts.get("MAX_SLOTS", 3), 3.0))
			if ms_const > 0:
				max_slots = ms_const
	var ms_prop_v: Variant = save_mgr.get("MAX_SLOTS")
	if ms_prop_v is int and int(ms_prop_v) > 0:
		max_slots = int(ms_prop_v)
	var slot_arg: Variant = "e2e_tier4_w09_test"
	if use_int_slot:
		slot_arg = maxi(0, max_slots - 1)
	var save_res_path: String = "user://save_slot_%s.json" % str(slot_arg)
	var path_probe: Dictionary = _invoke_contract(
		save_mgr,
		[&"get_save_path", &"get_slot_path", &"resolve_save_path"],
		[[slot_arg]],
		"W09.save_path",
		false
	)
	if bool(path_probe.get("ok", false)) and path_probe.get("value", null) is String:
		var resolved_p: String = _as_str(path_probe.get("value", ""))
		if resolved_p.strip_edges().length() > 0:
			save_res_path = resolved_p
	var save_abs_path: String = ProjectSettings.globalize_path(save_res_path)
	cleanup_ctx["save_abs_path"] = save_abs_path
	if FileAccess.file_exists(save_abs_path):
		cleanup_ctx["had_preexisting"] = true
		cleanup_ctx["preexisting_bytes"] = FileAccess.get_file_as_bytes(save_abs_path)

	# Ensure clean starting state before mutating all 8 domains
	_invoke_contract(game_state, [&"reset_for_campaign", &"reset_for_new_campaign", &"reset_state", &"reset"], [[]], "W09.pre_reset", false)
	await step_frames(1)

	# Mutate all 8 persistence domains to non-default sentinel values
	# 1. Campaign progress (M01-M03 completed, M04 step 2)
	for cm_var: Variant in [&"M01_dead_week_wakeup", &"M02_grand_theft_boilermaker", &"M03_silent_study_walc"]:
		var cm: StringName = cm_var
		var mc_res: Dictionary = _invoke_contract(game_state, [&"mark_mission_completed", &"complete_mission", &"add_completed_mission"], [[cm], [str(cm)]], "W09.comp_m", false)
		if not bool(mc_res.get("ok", false)) and _has_property(game_state, "completed_missions"):
			var cm_arr_v: Variant = game_state.get("completed_missions")
			if cm_arr_v is Array and not (cm_arr_v as Array).has(cm):
				(cm_arr_v as Array).append(cm)
	_write_state(game_state, [&"set_current_mission", &"set_active_mission"], ["current_mission_id", "active_mission_id", "current_mission"], &"M04_midnight_fountain_run", "W09.cur_mission", false)
	_write_state(game_state, [&"set_mission_step", &"set_current_step"], ["current_objective_index", "current_mission_step", "mission_step", "step_index"], 2, "W09.cur_step", false)

	# 2. Grit Tokens = 2750
	if not _write_state(game_state, [&"set_grit_tokens", &"set_credits"], ["grit_tokens", "credits"], 2750, "W09.set_grit", false):
		var g_now: float = _read_grit_tokens(game_state, "W09.read_g_now")
		_invoke_contract(game_state, [&"add_grit_tokens", &"add_credits"], [[2750 - int(g_now)]], "W09.add_grit_sentinel", true)

	# 3. All 4 Weapons unlocked + active lorentz_railgun
	for w_var: Variant in CANONICAL_WEAPONS:
		var wid: StringName = w_var
		_invoke_contract(game_state, [&"unlock_weapon", &"add_weapon"], [[wid], [str(wid)]], "W09.unlock_w", false)
	_write_state(game_state, [&"set_active_weapon", &"equip_weapon"], ["active_weapon_id", "equipped_weapon", "active_weapon"], &"lorentz_railgun", "W09.active_w", false)

	# 4. All 4 Vehicles unlocked
	for v_var: Variant in CANONICAL_VEHICLES:
		var vid: StringName = v_var
		_invoke_contract(game_state, [&"unlock_vehicle", &"register_vehicle", &"add_vehicle"], [[vid], [str(vid)]], "W09.unlock_v", false)

	# 5. All 4 Quickhacks unlocked + Max Cyber-RAM 14.0
	for q_var: Variant in CANONICAL_QUICKHACKS:
		var qid: StringName = q_var
		_invoke_contract(game_state, [&"unlock_quickhack", &"unlock_hack", &"add_quickhack"], [[qid], [str(qid)]], "W09.unlock_q", false)
	_write_state(game_state, [&"set_max_cyber_ram", &"set_max_ram"], ["max_cyber_ram", "max_ram"], 14.0, "W09.max_ram", false)
	_write_state(game_state, [&"set_cyber_ram"], ["cyber_ram"], 14.0, "W09.cur_ram", false)

	# 6. Collected Audio Logs (LOG_BS_01, LOG_BS_03, LOG_BS_07, LOG_BS_10)
	for lg_var: Variant in [&"LOG_BS_01", &"LOG_BS_03", &"LOG_BS_07", &"LOG_BS_10"]:
		var lid: StringName = lg_var
		_invoke_contract(game_state, [&"collect_audio_log", &"add_audio_log", &"mark_audio_log_collected"], [[lid], [str(lid)]], "W09.log", false)

	# 7. Garage / weapon upgrades (handles both mutator API and GameState.upgrades Dictionary)
	var upg_mutated: bool = false
	for up_var: Variant in [&"snowplow_ram", &"ln2_nitrous", &"faraday_plating"]:
		var up_id: StringName = up_var
		var u_res: Dictionary = _invoke_contract(game_state, [&"unlock_upgrade", &"add_upgrade", &"set_upgrade"], [[up_id], [str(up_id)], [up_id, true]], "W09.upg", false)
		if bool(u_res.get("ok", false)):
			upg_mutated = true
	if not upg_mutated and _has_property(game_state, "upgrades"):
		var upg_dict_v: Variant = game_state.get("upgrades")
		if upg_dict_v is Dictionary:
			var upg_dict: Dictionary = upg_dict_v
			upg_dict["snowplow_ram"] = true
			upg_dict["ln2_nitrous"] = true
			upg_dict["faraday_plating"] = true

	# 8. Ending flag + Free-Roam + Graphics preset HIGH
	_write_state(game_state, [&"set_ending_choice", &"set_ending_id", &"set_completed_ending", &"set_ending"], ["ending_choice", "ending_id", "completed_ending", "active_ending"], &"ending_b_root_access", "W09.ending", false)
	_write_state(game_state, [&"set_free_roam_unlocked", &"set_freeroam_unlocked"], ["is_freeroam", "freeroam_unlocked", "free_roam_unlocked"], true, "W09.freeroam", false)
	_invoke_contract(gfx_mgr, [&"apply_preset_by_name", &"apply_preset", &"set_preset", &"switch_preset"], [[&"HIGH"], ["HIGH"]], "W09.set_high_preset", true)
	_write_state(game_state, [&"set_graphics_preset"], ["graphics_preset", "preset"], &"HIGH", "W09.gs_preset", false)
	await step_frames(1)

	var exp_res: Dictionary = _invoke_contract(game_state, [&"to_dict", &"serialize"], [[]], "W09.to_dict_pre", true)
	if not bool(exp_res.get("ok", false)) or not (exp_res.get("value", null) is Dictionary):
		fail("[W09] GameState.to_dict() must return a Dictionary snapshot")
		return
	var expected_dict: Dictionary = (exp_res.get("value", {}) as Dictionary).duplicate(true)

	# Save to isolated test slot
	var save_res: Dictionary = _invoke_contract(save_mgr, save_candidates, [[slot_arg]], "W09.save_slot", true)
	if not bool(save_res.get("ok", false)):
		return
	var save_ret: Variant = save_res.get("value", null)
	if save_ret is bool:
		assert_true(bool(save_ret), "[W09] SaveManager save call must return true")
	elif save_ret is int:
		assert_eq(int(save_ret), OK, "[W09] SaveManager save call must return OK (0)")

	if not assert_true(FileAccess.file_exists(save_abs_path), "[W09] Saved JSON file must exist on disk: " + save_abs_path):
		return

	# Validate raw JSON file parses cleanly and contains sentinel values
	var raw_json_text: String = FileAccess.get_file_as_string(save_abs_path)
	var parser: JSON = JSON.new()
	var parse_err: int = parser.parse(raw_json_text)
	assert_eq(parse_err, OK, "[W09] Saved JSON file on disk must parse with zero JSON errors")
	var parsed_data: Variant = parser.data
	assert_true(parsed_data is Dictionary, "[W09] Saved JSON root must be a Dictionary")
	assert_true(raw_json_text.contains("2750"), "[W09] Raw JSON must serialize sentinel Grit Tokens 2750")
	assert_true(raw_json_text.contains("LOG_BS_07"), "[W09] Raw JSON must serialize sentinel audio log LOG_BS_07")
	assert_true(raw_json_text.contains("ending_b_root_access"), "[W09] Raw JSON must serialize ending_b_root_access")
	assert_true(raw_json_text.contains("HIGH"), "[W09] Raw JSON must serialize HIGH graphics preset")

	# Reset live GameState and switch graphics back to RTX_ULTRA (including GameState.graphics_preset)
	_invoke_contract(game_state, [&"reset_for_campaign", &"reset_for_new_campaign", &"reset_state", &"reset"], [[]], "W09.reset_between", true)
	_invoke_contract(gfx_mgr, [&"apply_preset_by_name", &"apply_preset", &"set_preset", &"switch_preset"], [[&"RTX_ULTRA"], ["RTX_ULTRA"]], "W09.reset_rtx", false)
	_write_state(game_state, [&"set_graphics_preset"], ["graphics_preset", "preset"], &"RTX_ULTRA", "W09.reset_gs_rtx", false)
	await step_frames(1)

	var mid_res: Dictionary = _invoke_contract(game_state, [&"to_dict", &"serialize"], [[]], "W09.to_dict_mid", true)
	if bool(mid_res.get("ok", false)) and mid_res.get("value", null) is Dictionary:
		assert_ne(JSON.stringify(mid_res.get("value", {})), JSON.stringify(expected_dict), "[W09] Reset must clear live GameState before reload")

	# Reload from isolated JSON slot
	var slot_load_res: Dictionary = _invoke_contract(save_mgr, load_candidates, [[slot_arg]], "W09.load_slot", true)
	if not bool(slot_load_res.get("ok", false)):
		return
	var load_ret: Variant = slot_load_res.get("value", null)
	if load_ret is bool:
		assert_true(bool(load_ret), "[W09] SaveManager load call must return true")
	elif load_ret is int:
		assert_eq(int(load_ret), OK, "[W09] SaveManager load call must return OK (0)")
	await step_frames(1)

	var rest_res: Dictionary = _invoke_contract(game_state, [&"to_dict", &"serialize"], [[]], "W09.to_dict_post", true)
	if not bool(rest_res.get("ok", false)) or not (rest_res.get("value", null) is Dictionary):
		fail("[W09] GameState.to_dict() after load must return a Dictionary")
		return
	var restored_dict: Dictionary = rest_res.get("value", {})
	_assert_variant_equal_normalized(restored_dict, expected_dict, "W09.save_roundtrip")


# ==============================================================================
# W10: HYBRID ASSET, SHADER, GRAPHICS PRESET & DYNAMIC CAMPUS STRESS LOOP
# ==============================================================================

func _test_w10_hybrid_asset_shader_graphics_campus_stress() -> void:
	var gfx_clean: Node = get_autoload(&"GraphicsPresetManager")
	var gs_clean: Node = get_autoload(&"GameState")
	var orig_preset: StringName = _snapshot_graphics_preset(gfx_clean, gs_clean)
	var orig_gs: Dictionary = _snapshot_game_state_dict(gs_clean)
	var orig_music_db: float = _snapshot_music_base_db()
	var orig_world_env: Variant = null
	if gfx_clean != null and _has_property(gfx_clean, "world_environment"):
		orig_world_env = gfx_clean.get("world_environment")

	var captures: Array = []
	await _w10_body(captures)
	_disconnect_all(captures)

	# Always restore canonical shader globals and exact pre-test graphics preset (never hardcode RTX_ULTRA!)
	var g_list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	if g_list.has("global_rain_wetness"):
		RenderingServer.global_shader_parameter_set(&"global_rain_wetness", 0.65)
	if g_list.has("global_corruption_pulse"):
		RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", 0.0)
	if g_list.has("global_panopticon_origin"):
		RenderingServer.global_shader_parameter_set(&"global_panopticon_origin", Vector3(0.0, 52.0, 0.0))
	if g_list.has("global_emp_wave"):
		RenderingServer.global_shader_parameter_set(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))

	if gfx_clean != null:
		if orig_world_env != null and orig_world_env is WorldEnvironment and is_instance_valid(orig_world_env):
			_invoke_contract(gfx_clean, [&"register_world_environment", &"set_world_environment"], [[orig_world_env, null, false], [orig_world_env]], "W10.restore_world_env", false)
		else:
			var unreg: Dictionary = _invoke_contract(gfx_clean, [&"unregister_world_environment"], [[]], "W10.unreg_world_env", false)
			if not bool(unreg.get("ok", false)) and _has_property(gfx_clean, "world_environment"):
				gfx_clean.set("world_environment", null)
	_restore_graphics_preset(gfx_clean, gs_clean, orig_preset, "W10.cleanup_preset")
	_restore_game_state_dict(gs_clean, orig_gs, "W10.restore_gs")
	_reset_advisor_and_audio_hygiene(orig_music_db)


func _to_typed_string_array(items: Array) -> Array[String]:
	var out: Array[String] = []
	for it: Variant in items:
		out.append(_as_str(it))
	return out


func _assert_global_shader_value(gkey: String, actual: Variant, expected: Variant, ctx_label: String) -> void:
	if expected is float:
		assert_approx(_as_float(actual, NAN), float(expected), 0.001, "[W10] %s float mismatch for %s" % [ctx_label, gkey])
	elif expected is Vector3:
		if assert_true(actual is Vector3, "[W10] %s expected Vector3 for %s (got type %d)" % [ctx_label, gkey, typeof(actual)]):
			assert_vec3_approx(actual as Vector3, expected as Vector3, 0.001, "[W10] %s vec3 mismatch for %s" % [ctx_label, gkey])
	elif expected is Vector4:
		if assert_true(actual is Vector4, "[W10] %s expected Vector4 for %s (got type %d)" % [ctx_label, gkey, typeof(actual)]):
			var rv4: Vector4 = actual as Vector4
			var tv4: Vector4 = expected as Vector4
			assert_true(rv4.is_equal_approx(tv4), "[W10] %s vec4 mismatch for %s (actual=%s, expected=%s)" % [ctx_label, gkey, str(rv4), str(tv4)])


func _shader_has_active_hint_sampler(shader_path: String, sampler_name: String, hint_name: String) -> bool:
	var raw_src: String = read_text_file(shader_path)
	if raw_src.is_empty():
		return false
	var clean_src: String = _strip_glsl_comments(raw_src)
	var re: RegEx = RegEx.new()
	var pattern: String = "\\buniform\\s+(?:(?:lowp|mediump|highp)\\s+)?sampler2D\\s+%s\\s*:[^;]*\\b%s\\b[^;]*;" % [sampler_name, hint_name]
	if re.compile(pattern) != OK:
		return false
	return re.search(clean_src) != null


func _w10_body(captures: Array) -> void:
	var event_bus: Node = get_autoload(&"EventBus")
	var game_state: Node = get_autoload(&"GameState")
	var gfx_mgr: Node = get_autoload(&"GraphicsPresetManager")
	var asset_reg: Node = get_autoload(&"AssetRegistry")
	if not assert_not_null(event_bus, "[W10] EventBus autoload required"):
		return
	if not assert_not_null(game_state, "[W10] GameState autoload required"):
		return
	if not assert_not_null(gfx_mgr, "[W10] GraphicsPresetManager autoload required"):
		return
	if not assert_not_null(asset_reg, "[W10] AssetRegistry autoload required"):
		return

	# 1. All 4 Global Shader Uniforms (ProjectSettings schema/defaults + RenderingServer registration + GPU/headless-safe round-trip)
	var is_headless_dummy: bool = (
		DisplayServer.get_name().to_lower() == "headless"
		or RenderingServer.get_rendering_device() == null
	)
	var rs_globals: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	var global_specs: Array = [
		{"key": "global_rain_wetness", "expected_type": "float", "default_val": 0.65, "test_val": 0.92},
		{"key": "global_corruption_pulse", "expected_type": "float", "default_val": 0.0, "test_val": 0.75},
		{"key": "global_panopticon_origin", "expected_type": "vec3", "default_val": Vector3(0.0, 52.0, 0.0), "test_val": Vector3(12.5, 52.0, -7.5)},
		{"key": "global_emp_wave", "expected_type": "vec4", "default_val": Vector4(0.0, 0.0, 0.0, -1.0), "test_val": Vector4(10.0, 1.5, -20.0, 18.0)},
	]
	for gs_var: Variant in global_specs:
		var gspec: Dictionary = gs_var
		var gkey: String = _as_str(gspec.get("key", ""))
		var exp_type: String = _as_str(gspec.get("expected_type", ""))
		var def_v: Variant = gspec.get("default_val", null)
		var setting_path: String = "shader_globals/" + gkey
		if assert_true(ProjectSettings.has_setting(setting_path), "[W10] project.godot must declare " + setting_path):
			var ps_val: Variant = ProjectSettings.get_setting(setting_path)
			if assert_true(ps_val is Dictionary, "[W10] ProjectSettings %s must be a Dictionary" % setting_path):
				var ps_dict: Dictionary = ps_val as Dictionary
				assert_eq(_as_str(ps_dict.get("type", "")), exp_type, "[W10] ProjectSettings %s type mismatch" % setting_path)
				_assert_global_shader_value(gkey, ps_dict.get("value", null), def_v, "ProjectSettings canonical default")
		if assert_true(rs_globals.has(gkey), "[W10] RenderingServer missing global shader parameter: " + gkey):
			var test_v: Variant = gspec.get("test_val", null)
			RenderingServer.global_shader_parameter_set(StringName(gkey), test_v)
			var read_back: Variant = RenderingServer.global_shader_parameter_get(StringName(gkey))
			if not is_headless_dummy:
				if assert_not_null(read_back, "[W10] Non-headless global_shader_parameter_get returned null for " + gkey):
					_assert_global_shader_value(gkey, read_back, test_v, "Global shader round-trip")
			elif read_back != null:
				_assert_global_shader_value(gkey, read_back, test_v, "Global shader round-trip")

	# 2. All 7 .gdshader Compilation + Exact Canonical Uniform Lists + Active (Comment-Stripped) Hint Sampler Checks + ShaderMaterial + MaterialLibrary
	# E2ETestBase.verify_shader_compiles() strips GLSL comments and validates hint samplers via source_hint_samplers;
	# _shader_has_active_hint_sampler() additionally enforces the exact sampler2D + required hint token (rejecting commented, missing-hint, or wrong-hint declarations).
	var shader_matrix: Array = [
		{
			"path": "res://shaders/purdue_brick.gdshader",
			"uniforms": ["brick_color_a", "brick_color_b", "clinker_color", "mortar_color", "brick_size", "mortar_thickness", "bevel_width", "normal_strength", "soot_intensity"],
			"hint_samplers": [],
			"probe_param": "soot_intensity",
			"probe_val": 0.5,
		},
		{
			"path": "res://shaders/indiana_limestone.gdshader",
			"uniforms": ["limestone_light", "limestone_warm", "grime_color", "block_size", "joint_width", "bump_scale"],
			"hint_samplers": [],
			"probe_param": "bump_scale",
			"probe_val": 1.2,
		},
		{
			"path": "res://shaders/wet_asphalt.gdshader",
			"uniforms": ["asphalt_base", "yellow_paint", "white_paint", "puddle_coverage", "enable_lane_markings", "road_lanes"],
			"hint_samplers": [],
			"probe_param": "puddle_coverage",
			"probe_val": 0.65,
		},
		{
			"path": "res://shaders/cyber_corruption.gdshader",
			"uniforms": ["chassis_albedo", "gold_emission", "crimson_emission", "corruption_level", "emission_energy", "vertex_pulse_amp", "circuit_scale"],
			"hint_samplers": [],
			"probe_param": "corruption_level",
			"probe_val": 0.8,
		},
		{
			"path": "res://shaders/hologram_ui.gdshader",
			"uniforms": ["depth_texture", "holo_primary", "holo_secondary", "fresnel_power", "scanline_density", "glitch_rate", "contact_glow_width", "hdr_boost"],
			"hint_samplers": [{"name": "depth_texture", "hint": "hint_depth_texture"}],
			"probe_param": "hdr_boost",
			"probe_val": 2.0,
		},
		{
			"path": "res://shaders/volumetric_beam.gdshader",
			"uniforms": ["depth_texture", "beam_color", "beam_energy", "edge_softness", "near_camera_fade", "soft_depth_fade"],
			"hint_samplers": [{"name": "depth_texture", "hint": "hint_depth_texture"}],
			"probe_param": "beam_energy",
			"probe_val": 3.0,
		},
		{
			"path": "res://shaders/tactical_visor_postfx.gdshader",
			"uniforms": ["screen_tex", "damage_trauma", "hack_mode_blend", "emp_screen_uv", "emp_progress", "hack_tint_gold", "hack_tint_cyan"],
			"hint_samplers": [{"name": "screen_tex", "hint": "hint_screen_texture"}],
			"probe_param": "hack_mode_blend",
			"probe_val": 0.5,
		},
	]
	for sh_var: Variant in shader_matrix:
		var sh: Dictionary = sh_var
		var sh_path: String = _as_str(sh.get("path", ""))
		var expected_u: Array[String] = _to_typed_string_array(sh.get("uniforms", []))
		assert_true(verify_shader_compiles(sh_path, expected_u), "[W10] Shader must compile with all canonical uniforms: %s (%s)" % [sh_path, get_last_helper_error()])
		var hint_samplers_v: Variant = sh.get("hint_samplers", [])
		if hint_samplers_v is Array:
			for hs_v: Variant in (hint_samplers_v as Array):
				if hs_v is Dictionary:
					var hs_dict: Dictionary = hs_v
					var hs_name: String = _as_str(hs_dict.get("name", ""))
					var hs_hint: String = _as_str(hs_dict.get("hint", ""))
					assert_true(
						_shader_has_active_hint_sampler(sh_path, hs_name, hs_hint),
						"[W10] Shader %s must actively declare uncommented 'uniform sampler2D %s : %s'" % [sh_path, hs_name, hs_hint]
					)
		var sh_res: Resource = load_res(sh_path)
		if sh_res is Shader:
			var smat: ShaderMaterial = ShaderMaterial.new()
			smat.shader = sh_res as Shader
			var p_key: String = _as_str(sh.get("probe_param", ""))
			var p_val: Variant = sh.get("probe_val", 0.5)
			smat.set_shader_parameter(StringName(p_key), p_val)
			assert_approx(_as_float(smat.get_shader_parameter(StringName(p_key)), NAN), float(p_val), 0.001, "[W10] ShaderMaterial parameter round-trip failed for " + sh_path)

	if assert_file_exists("res://materials/MaterialLibrary.gd", "[W10] res://materials/MaterialLibrary.gd must exist"):
		var mat_lib_res: Resource = load_res("res://materials/MaterialLibrary.gd")
		assert_not_null(mat_lib_res, "[W10] MaterialLibrary.gd must load cleanly")

	# 3. AssetRegistry.instantiate_visual() Fallback & Cache Verification
	var sandbox: Node3D = get_test_sandbox()
	assert_true(asset_reg.has_method(&"instantiate_visual"), "[W10] AssetRegistry must implement instantiate_visual()")
	if asset_reg.has_method(&"instantiate_visual"):
		var call_state: Dictionary = {"calls": 0}
		var fallback_fn: Callable = func() -> Node3D:
			call_state["calls"] = int(call_state.get("calls", 0)) + 1
			var holder: Node3D = Node3D.new()
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.mesh = BoxMesh.new()
			holder.add_child(mi)
			return holder
		var v1: Variant = asset_reg.call(&"instantiate_visual", &"e2e_synthetic_fallback_test", fallback_fn)
		var v2: Variant = asset_reg.call(&"instantiate_visual", &"e2e_synthetic_fallback_test", fallback_fn)
		if assert_true(v1 is Node3D, "[W10] AssetRegistry.instantiate_visual() first fallback must return Node3D"):
			sandbox.add_child(v1 as Node3D)
			assert_true(has_mesh_geometry(v1 as Node), "[W10] AssetRegistry first fallback visual must have mesh geometry")
		if assert_true(v2 is Node3D, "[W10] AssetRegistry.instantiate_visual() second call must return Node3D"):
			sandbox.add_child(v2 as Node3D)
			assert_true(has_mesh_geometry(v2 as Node), "[W10] AssetRegistry second visual must have mesh geometry")
		assert_ge(float(int(call_state.get("calls", 0))), 1.0, "[W10] AssetRegistry fallback callable must have executed")

	# 4. Boot MainWorld.tscn + Graphics Preset Cycle (RTX_ULTRA -> HIGH -> LAPTOP -> RTX_ULTRA)
	if not assert_file_exists("res://world/MainWorld.tscn", "[W10] res://world/MainWorld.tscn must exist"):
		return
	var world: Node = instantiate_scene("res://world/MainWorld.tscn", sandbox)
	if not assert_not_null(world, "[W10] MainWorld.tscn must instantiate in sandbox"):
		return
	await step_frames(3)
	await step_physics(3)

	assert_true(has_mesh_geometry(world), "[W10] MainWorld must contain procedural campus mesh geometry")
	assert_true(has_collision_shape(world), "[W10] MainWorld must contain Jolt WORLD_STATIC collision shapes")

	var env_nodes: Array[Node] = find_nodes_by_class_or_name(world, "WorldEnvironment")
	var world_env: WorldEnvironment = null
	for en: Node in env_nodes:
		if en is WorldEnvironment:
			world_env = en as WorldEnvironment
			break
	if not assert_not_null(world_env, "[W10] MainWorld must contain a WorldEnvironment node"):
		return
	if not assert_not_null(world_env.environment, "[W10] WorldEnvironment.environment must be non-null"):
		return
	var env: Environment = world_env.environment

	var cap_preset: Dictionary = _track_capture(captures, event_bus, &"graphics_preset_changed")
	var cap_weather: Dictionary = _track_capture(captures, event_bus, &"weather_state_changed")

	# Register WorldEnvironment with GraphicsPresetManager before cycling presets
	_invoke_contract(gfx_mgr, [&"register_world_environment", &"set_world_environment"], [[world_env]], "W10.register_world_env", false)

	# Cycle RTX_ULTRA -> HIGH -> LAPTOP -> RTX_ULTRA
	var cycle_order: Array = [&"RTX_ULTRA", &"HIGH", &"LAPTOP", &"RTX_ULTRA"]
	for p_var: Variant in cycle_order:
		var preset_id: StringName = p_var
		var p_str: String = str(preset_id)
		var pre_p_count: int = int(cap_preset.get("count", 0))
		var sw_res: Dictionary = _invoke_contract(
			gfx_mgr,
			[&"apply_preset_by_name", &"apply_preset", &"set_preset", &"switch_preset"],
			[[preset_id, world_env], [preset_id], [p_str]],
			"W10.preset_" + p_str,
			true
		)
		if not bool(sw_res.get("ok", false)):
			return
		await step_frames(2)
		assert_gt(float(int(cap_preset.get("count", 0))), float(pre_p_count), "[W10] graphics_preset_changed must emit for " + p_str)

		if preset_id == &"RTX_ULTRA":
			assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "[W10] RTX_ULTRA must use AgX tonemapper")
			assert_true(env.sdfgi_enabled, "[W10] RTX_ULTRA must enable SDFGI")
			assert_eq(env.sdfgi_cascades, 6, "[W10] RTX_ULTRA must use 6 SDFGI cascades")
			assert_true(env.volumetric_fog_enabled, "[W10] RTX_ULTRA must enable Froxel Volumetric Fog")
			assert_true(env.ssr_enabled, "[W10] RTX_ULTRA must enable Hi-Z Temporal SSR")
			assert_true(env.ssao_enabled, "[W10] RTX_ULTRA must enable SSAO")
			assert_true(env.ssil_enabled, "[W10] RTX_ULTRA must enable SSIL")
			assert_true(env.glow_enabled, "[W10] RTX_ULTRA must enable AgX Glow/Bloom")
		elif preset_id == &"HIGH":
			assert_true(env.sdfgi_enabled, "[W10] HIGH must enable SDFGI")
			assert_eq(env.sdfgi_cascades, 4, "[W10] HIGH must use 4 SDFGI cascades")
			assert_true(env.volumetric_fog_enabled, "[W10] HIGH must enable Volumetric Fog")
			assert_true(env.ssr_enabled, "[W10] HIGH must enable SSR")
			assert_false(env.ssil_enabled, "[W10] HIGH must disable SSIL")
		elif preset_id == &"LAPTOP":
			assert_false(env.sdfgi_enabled, "[W10] LAPTOP must disable SDFGI")
			assert_false(env.volumetric_fog_enabled, "[W10] LAPTOP must disable Volumetric Fog")
			assert_false(env.ssr_enabled, "[W10] LAPTOP must disable SSR")
			assert_false(env.ssil_enabled, "[W10] LAPTOP must disable SSIL")
			assert_true(env.fog_enabled, "[W10] LAPTOP must enable classic depth Fog")

	# 5. WeatherTimeController, TrafficManager, PedestrianCrowdManager Multi-Frame Jolt Stress
	var weather_nodes: Array[Node] = find_nodes_by_class_or_name(world, "WeatherTime")
	if weather_nodes.is_empty():
		weather_nodes = find_nodes_by_class_or_name(world, "Weather")
	var traffic_nodes: Array[Node] = find_nodes_by_class_or_name(world, "TrafficManager")
	if traffic_nodes.is_empty():
		traffic_nodes = find_nodes_by_class_or_name(world, "Traffic")
	var crowd_nodes: Array[Node] = find_nodes_by_class_or_name(world, "PedestrianCrowd")
	if crowd_nodes.is_empty():
		crowd_nodes = find_nodes_by_class_or_name(world, "Crowd")

	assert_gt(float(weather_nodes.size()), 0.0, "[W10] MainWorld must contain WeatherTimeController")
	assert_gt(float(traffic_nodes.size()), 0.0, "[W10] MainWorld must contain TrafficManager")
	assert_gt(float(crowd_nodes.size()), 0.0, "[W10] MainWorld must contain PedestrianCrowdManager")

	if not weather_nodes.is_empty():
		var w_ctrl: Node = weather_nodes[0]
		var pre_weather_cnt: int = int(cap_weather.get("count", 0))
		for wet_v: Variant in [0.15, 0.95, 0.65]:
			var wf: float = float(wet_v)
			_invoke_contract(w_ctrl, [&"set_rain_wetness", &"set_wetness", &"set_weather"], [[wf], [&"rain", wf]], "W10.weather_wet", false)
			await step_frames(1)
			var g_wet_raw: Variant = null
			if RenderingServer.global_shader_parameter_get_list().has("global_rain_wetness"):
				g_wet_raw = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
			if not is_headless_dummy:
				if assert_not_null(g_wet_raw, "[W10] global_rain_wetness must be non-null on GPU renderer"):
					assert_in_range(_as_float(g_wet_raw, NAN), 0.0, 1.0, "[W10] global_rain_wetness must remain finite in [0.0, 1.0]")
			elif g_wet_raw != null:
				assert_in_range(_as_float(g_wet_raw, NAN), 0.0, 1.0, "[W10] global_rain_wetness must remain finite in [0.0, 1.0]")
			else:
				var ctrl_wet: Dictionary = _read_state(w_ctrl, [&"get_rain_wetness", &"get_wetness"], ["rain_wetness", "wetness"], "W10.ctrl_wet", false)
				if not bool(ctrl_wet.get("found", false)):
					ctrl_wet = _read_state(game_state, [&"get_rain_wetness"], ["rain_wetness"], "W10.gs_wet", false)
				if assert_true(bool(ctrl_wet.get("found", false)), "[W10] Headless mode must expose rain_wetness on WeatherTimeController or GameState"):
					assert_in_range(_as_float(ctrl_wet.get("value", NAN), NAN), 0.0, 1.0, "[W10] WeatherTimeController/GameState rain_wetness must remain finite in [0.0, 1.0]")
		assert_gt(float(int(cap_weather.get("count", 0))), float(pre_weather_cnt), "[W10] Cycling WeatherTimeController wetness must emit weather_state_changed")

	var crowd_mm: MultiMeshInstance3D = null
	if not crowd_nodes.is_empty():
		var mm_list: Array[Node] = find_nodes_by_class_or_name(crowd_nodes[0], "MultiMeshInstance3D")
		for m_node: Node in mm_list:
			if m_node is MultiMeshInstance3D:
				crowd_mm = m_node as MultiMeshInstance3D
				break
	if assert_not_null(crowd_mm, "[W10] PedestrianCrowdManager must contain a MultiMeshInstance3D"):
		if assert_not_null(crowd_mm.multimesh, "[W10] Pedestrian MultiMeshInstance3D.multimesh must be non-null"):
			assert_gt(float(crowd_mm.multimesh.instance_count), 0.0, "[W10] Pedestrian MultiMesh must have instance_count > 0")

	# Step 20 Jolt physics ticks and 10 render frames under full campus simulation
	await step_physics(20)
	await step_frames(10)

	# Assert all traffic nodes and pedestrian MultiMesh transforms are finite and inside campus bounds
	if not traffic_nodes.is_empty():
		var t_desc: Array = []
		_collect_descendants(traffic_nodes[0], t_desc)
		for td_var: Variant in t_desc:
			if td_var is Node3D:
				var tn3: Node3D = td_var
				var pos: Vector3 = tn3.global_position
				assert_true(_transform_is_finite(tn3.global_transform), "[W10] Traffic node has non-finite transform: " + tn3.name)
				assert_in_range(pos.x, -500.0, 500.0, "[W10] Traffic node X out of campus bounds: " + tn3.name)
				assert_in_range(pos.z, -500.0, 500.0, "[W10] Traffic node Z out of campus bounds: " + tn3.name)
				assert_in_range(pos.y, -50.0, 200.0, "[W10] Traffic node Y out of campus bounds: " + tn3.name)

	if crowd_mm != null and crowd_mm.multimesh != null:
		var mm: MultiMesh = crowd_mm.multimesh
		for inst_i: int in range(mm.instance_count):
			var ixf: Transform3D = _read_multimesh_instance_transform(mm, inst_i)
			assert_true(_transform_is_finite(ixf), "[W10] Pedestrian MultiMesh instance %d transform is non-finite" % inst_i)
			var w_origin: Vector3 = crowd_mm.global_transform * ixf.origin
			assert_in_range(w_origin.x, -500.0, 500.0, "[W10] Pedestrian %d X out of campus bounds" % inst_i)
			assert_in_range(w_origin.z, -500.0, 500.0, "[W10] Pedestrian %d Z out of campus bounds" % inst_i)
			assert_in_range(w_origin.y, -50.0, 200.0, "[W10] Pedestrian %d Y out of campus bounds" % inst_i)


func _read_multimesh_instance_transform(mm: MultiMesh, idx: int) -> Transform3D:
	if mm == null or mm.transform_format != MultiMesh.TRANSFORM_3D or idx < 0 or idx >= mm.instance_count:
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


# ==============================================================================
# W11: REAL-VULKAN 1440P RTX_ULTRA SHOWCASE & TELEMETRY VERIFICATION
# ==============================================================================

func _dict_pick_first(dict: Dictionary, keys: Array) -> Dictionary:
	for k_var: Variant in keys:
		var k: String = _as_str(k_var)
		if dict.has(k):
			return {"found": true, "key": k, "value": dict.get(k, null)}
	return {"found": false, "key": "", "value": null}


func _test_w11_vulkan_1440p_showcase_telemetry_verification() -> void:
	var primary_dir: String = ProjectSettings.globalize_path("res://qa_captures")
	var fallback_dir: String = ProjectSettings.globalize_path("user://qa_captures")
	var cap_dir: String = primary_dir
	var tel_path: String = primary_dir.path_join("telemetry_3070ti.json")
	if not FileAccess.file_exists(tel_path):
		var fb_tel: String = fallback_dir.path_join("telemetry_3070ti.json")
		if FileAccess.file_exists(fb_tel):
			cap_dir = fallback_dir
			tel_path = fb_tel

	if not assert_true(
		FileAccess.file_exists(tel_path),
		"[W11] Missing qa_captures/telemetry_3070ti.json (checked res://qa_captures and user://qa_captures) — run VisualCaptureHarness on RTX 3070 Ti first"
	):
		return

	var tel_text: String = FileAccess.get_file_as_string(tel_path)
	var parser: JSON = JSON.new()
	var parse_err: int = parser.parse(tel_text)
	if not assert_eq(parse_err, OK, "[W11] telemetry_3070ti.json must be valid JSON"):
		return
	var tel_var: Variant = parser.data
	if not assert_true(tel_var is Dictionary, "[W11] telemetry_3070ti.json root must be a Dictionary"):
		return
	var tel: Dictionary = tel_var

	# 0. Reject PoC-mode telemetry (full 7-viewpoint showcase capture required)
	assert_ne(_as_str(tel.get("mode", "showcase")).to_lower(), "poc", "[W11] telemetry_3070ti.json must be full 'showcase' mode, NOT 'poc'")

	# 1. GPU Adapter (RTX 3070 Ti)
	var ad_pick: Dictionary = _dict_pick_first(tel, ["adapter", "gpu_adapter", "video_adapter", "adapter_name", "gpu"])
	if assert_true(bool(ad_pick.get("found", false)), "[W11] telemetry_3070ti.json must record GPU adapter name"):
		var adapter_str: String = _as_str(ad_pick.get("value", ""))
		assert_true(adapter_str.to_lower().contains("3070 ti"), "[W11] Telemetry GPU adapter must be RTX 3070 Ti (got: %s)" % adapter_str)

	# 2. Graphics Preset (RTX_ULTRA)
	var pr_pick: Dictionary = _dict_pick_first(tel, ["preset", "graphics_preset"])
	if assert_true(bool(pr_pick.get("found", false)), "[W11] telemetry_3070ti.json must record graphics preset"):
		assert_eq(_as_str(pr_pick.get("value", "")).to_upper(), "RTX_ULTRA", "[W11] Showcase telemetry must be captured on RTX_ULTRA preset")

	# 3. Steady-State FPS >= 110.0 (overall AND strictly required >= 7 per-viewpoint entries)
	var fps_pick: Dictionary = _dict_pick_first(tel, ["steady_state_fps", "avg_fps", "mean_fps", "min_steady_state_fps", "fps", "time_fps"])
	var overall_fps: float = NAN
	if bool(fps_pick.get("found", false)):
		overall_fps = _as_float(fps_pick.get("value", NAN))

	var vp_var: Variant = tel.get("viewpoints", tel.get("captures", null))
	var vp_fps_sum: float = 0.0
	var vp_fps_count: int = 0
	var vp_min_fps: float = INF
	if assert_true(vp_var is Array or vp_var is Dictionary, "[W11] telemetry_3070ti.json must include 'viewpoints' (or 'captures') with >= 7 showcase entries"):
		if vp_var is Array:
			var vp_arr: Array = vp_var
			assert_ge(float(vp_arr.size()), 7.0, "[W11] Telemetry viewpoints array must cover all 7 showcase viewpoints")
			for vp_idx: int in range(vp_arr.size()):
				var vpe_v: Variant = vp_arr[vp_idx]
				if assert_true(vpe_v is Dictionary, "[W11] Telemetry viewpoint entry %d must be a Dictionary" % vp_idx):
					var vpe: Dictionary = vpe_v
					var vp_label: String = _as_str(vpe.get("id", vpe.get("filename", vpe.get("name", vpe.get("file", "index_%d" % vp_idx)))))
					if vpe.has("valid"):
						assert_true(_as_bool(vpe.get("valid", false)), "[W11] Viewpoint '%s' telemetry 'valid' flag must be true" % vp_label)
					var vf_pick: Dictionary = _dict_pick_first(vpe, ["steady_state_fps", "avg_fps", "fps", "mean_fps"])
					if assert_true(bool(vf_pick.get("found", false)), "[W11] Viewpoint '%s' must report numeric steady-state FPS" % vp_label):
						var vf: float = _as_float(vf_pick.get("value", NAN))
						assert_false(is_nan(vf), "[W11] Viewpoint '%s' steady-state FPS must be numeric" % vp_label)
						if not is_nan(vf):
							assert_ge(vf, 110.0, "[W11] Per-viewpoint steady-state FPS must be >= 110.0 (viewpoint=%s)" % vp_label)
							vp_fps_sum += vf
							vp_fps_count += 1
							if vf < vp_min_fps:
								vp_min_fps = vf
		elif vp_var is Dictionary:
			var vp_dict: Dictionary = vp_var
			assert_ge(float(vp_dict.size()), 7.0, "[W11] Telemetry viewpoints dictionary must cover all 7 showcase viewpoints")
			for vpk: Variant in vp_dict.keys():
				var vpe_v2: Variant = vp_dict.get(vpk, null)
				var vp_label2: String = _as_str(vpk)
				if assert_true(vpe_v2 is Dictionary, "[W11] Telemetry viewpoint '%s' must be a Dictionary" % vp_label2):
					var vpe2: Dictionary = vpe_v2
					vp_label2 = _as_str(vpe2.get("id", vpe2.get("filename", vpe2.get("name", vp_label2))))
					if vpe2.has("valid"):
						assert_true(_as_bool(vpe2.get("valid", false)), "[W11] Viewpoint '%s' telemetry 'valid' flag must be true" % vp_label2)
					var vf_pick2: Dictionary = _dict_pick_first(vpe2, ["steady_state_fps", "avg_fps", "fps", "mean_fps"])
					if assert_true(bool(vf_pick2.get("found", false)), "[W11] Viewpoint '%s' must report numeric steady-state FPS" % vp_label2):
						var vf2: float = _as_float(vf_pick2.get("value", NAN))
						assert_false(is_nan(vf2), "[W11] Viewpoint '%s' steady-state FPS must be numeric" % vp_label2)
						if not is_nan(vf2):
							assert_ge(vf2, 110.0, "[W11] Per-viewpoint steady-state FPS must be >= 110.0 (viewpoint=%s)" % vp_label2)
							vp_fps_sum += vf2
							vp_fps_count += 1
							if vf2 < vp_min_fps:
								vp_min_fps = vf2
	assert_ge(float(vp_fps_count), 7.0, "[W11] At least 7 showcase viewpoints must report valid numeric steady-state FPS")

	if is_nan(overall_fps) and vp_fps_count > 0:
		overall_fps = vp_fps_sum / float(vp_fps_count)
	assert_false(is_nan(overall_fps), "[W11] telemetry_3070ti.json must report numeric steady-state FPS")
	if not is_nan(overall_fps):
		assert_ge(overall_fps, 110.0, "[W11] Overall steady-state FPS at 2560x1440 RTX_ULTRA must be >= 110.0")

	# 4. Peak VRAM > 0.0 and < 2800.0 MB
	var vram_mb: float = NAN
	var vram_pick: Dictionary = _dict_pick_first(tel, ["peak_vram_mb", "max_vram_mb", "memory_video_max_mb", "vram_mb", "peak_memory_video_mb"])
	if bool(vram_pick.get("found", false)):
		vram_mb = _as_float(vram_pick.get("value", NAN))
	else:
		var vram_bytes_pick: Dictionary = _dict_pick_first(tel, ["peak_vram_bytes", "max_vram_bytes", "memory_video_max_bytes"])
		if bool(vram_bytes_pick.get("found", false)):
			var vb: float = _as_float(vram_bytes_pick.get("value", NAN))
			if not is_nan(vb):
				vram_mb = vb / 1048576.0
	assert_false(is_nan(vram_mb), "[W11] telemetry_3070ti.json must report numeric peak VRAM")
	if not is_nan(vram_mb):
		assert_gt(vram_mb, 0.0, "[W11] Peak VRAM must be > 0 MB")
		assert_lt(vram_mb, 2800.0, "[W11] Peak VRAM must stay strictly < 2800 MB per docs/03 §5.3")

	for flag_k: String in ["pass", "passed", "fps_passed", "vram_passed"]:
		if tel.has(flag_k):
			assert_true(_as_bool(tel.get(flag_k, false)), "[W11] Telemetry flag '%s' must be true" % flag_k)

	var checks_var: Variant = tel.get("checks", null)
	if checks_var is Dictionary:
		var checks_dict: Dictionary = checks_var as Dictionary
		for ck_var: Variant in checks_dict.keys():
			var ck_val: Variant = checks_dict.get(ck_var, null)
			if ck_val is bool:
				assert_true(bool(ck_val), "[W11] Telemetry checks['%s'] must be true" % _as_str(ck_var))

	# 5. Validate all 7 canonical 2560x1440 showcase PNGs via Image.load_from_file()
	var distinct_view_sigs: Dictionary = {}
	for png_var: Variant in CANONICAL_SHOWCASE_PNGS:
		var png_name: String = _as_str(png_var)
		var png_abs: String = cap_dir.path_join(png_name)
		if not assert_true(FileAccess.file_exists(png_abs), "[W11] Missing canonical 1440p showcase PNG: " + png_abs):
			continue

		var f_png: FileAccess = FileAccess.open(png_abs, FileAccess.READ)
		if assert_not_null(f_png, "[W11] Unable to open PNG file: " + png_name):
			assert_gt(float(f_png.get_length()), 10000.0, "[W11] Showcase PNG file size must be > 10 KB: " + png_name)
			f_png.close()

		var img: Image = Image.load_from_file(png_abs)
		if not assert_true(img != null and not img.is_empty(), "[W11] Image.load_from_file failed for " + png_name):
			continue
		if img.is_compressed():
			img.decompress()

		assert_eq(img.get_width(), 2560, "[W11] Showcase PNG width must be exact 2560: " + png_name)
		assert_eq(img.get_height(), 1440, "[W11] Showcase PNG height must be exact 1440: " + png_name)
		if img.get_width() < 2560 or img.get_height() < 1440:
			continue

		# 16 x 9 grid (144 pixels across [80..2480] x [80..1360])
		var luma_vals: Array = []
		var luma_sum: float = 0.0
		var min_luma: float = 1.0
		var max_luma: float = 0.0
		var non_black: int = 0
		var non_white: int = 0
		var magenta_cnt: int = 0
		var rgb16_bins: Dictionary = {}

		for gy: int in range(9):
			var py: int = clampi(int(80.0 + float(gy) * (1280.0 / 8.0)), 0, 1439)
			for gx: int in range(16):
				var px: int = clampi(int(80.0 + float(gx) * (2400.0 / 15.0)), 0, 2559)
				var c: Color = img.get_pixel(px, py)
				var luma: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
				luma_vals.append(luma)
				luma_sum += luma
				if luma < min_luma:
					min_luma = luma
				if luma > max_luma:
					max_luma = luma
				if luma > 0.015:
					non_black += 1
				if luma < 0.985:
					non_white += 1
				if c.r > 0.85 and c.g < 0.15 and c.b > 0.85:
					magenta_cnt += 1
				var bin_key: String = "%d,%d,%d" % [int(c.r * 15.0), int(c.g * 15.0), int(c.b * 15.0)]
				rgb16_bins[bin_key] = true

		var sample_count: float = float(luma_vals.size())
		var mean_luma: float = luma_sum / sample_count
		var var_sum: float = 0.0
		for lv_var: Variant in luma_vals:
			var diff: float = float(lv_var) - mean_luma
			var_sum += diff * diff
		var stddev_luma: float = sqrt(var_sum / sample_count)

		var non_black_ratio: float = float(non_black) / sample_count
		var non_white_ratio: float = float(non_white) / sample_count
		var magenta_ratio: float = float(magenta_cnt) / sample_count

		assert_gt(max_luma - min_luma, 0.08, "[W11] PNG %s luminance range too flat (max-min <= 0.08)" % png_name)
		assert_gt(stddev_luma, 0.02, "[W11] PNG %s luminance stddev too low (<= 0.02)" % png_name)
		assert_ge(float(rgb16_bins.size()), 6.0, "[W11] PNG %s must contain >= 6 distinct RGB bins" % png_name)
		assert_gt(non_black_ratio, 0.10, "[W11] PNG %s appears blank black (non_black_ratio <= 0.10)" % png_name)
		assert_gt(non_white_ratio, 0.10, "[W11] PNG %s appears blown-out white (non_white_ratio <= 0.10)" % png_name)
		assert_lt(magenta_ratio, 0.15, "[W11] PNG %s shows broken magenta error shader pixels (ratio >= 0.15)" % png_name)

		distinct_view_sigs[_compute_image_quadrant_signature(img)] = true

	assert_ge(float(distinct_view_sigs.size()), 5.0, "[W11] At least 5 of 7 showcase PNGs must have distinct visual signatures (got %d)" % distinct_view_sigs.size())


# ==============================================================================
# W12: STANDALONE WINDOWS PACKAGING & CLEAN HEADLESS LAUNCH VERIFICATION
# ==============================================================================

func _normalize_export_rel_path(raw_path: String) -> String:
	var norm: String = raw_path.strip_edges().replace("\\", "/")
	if norm.to_lower().begins_with("res://"):
		norm = norm.substr(6)
	while norm.begins_with("./"):
		norm = norm.substr(2)
	while norm.begins_with("/"):
		norm = norm.substr(1)
	return norm


func _path_matches_exclude_filter(rel_path: String, exclude_filter: String) -> bool:
	var norm_path: String = _normalize_export_rel_path(rel_path)
	if norm_path.is_empty():
		return false
	var norm_path_low: String = norm_path.to_lower()
	var patterns: PackedStringArray = exclude_filter.split(",", false)
	for raw_pat: String in patterns:
		var pat: String = _normalize_export_rel_path(raw_pat)
		if pat.is_empty():
			continue
		if pat.ends_with("/"):
			pat = pat + "*"
		if norm_path.matchn(pat):
			return true
		if not pat.contains("/") and norm_path.get_file().matchn(pat):
			return true
		if not pat.contains("*") and not pat.contains("?") and norm_path_low.begins_with(pat.to_lower() + "/"):
			return true
	return false


func _test_w12_standalone_windows_packaging_launch_verification() -> void:
	# 1. Validate build/ProtocolBoilermaker.exe exists, > 10 MB, and has "MZ" PE magic header
	var exe_abs: String = ProjectSettings.globalize_path("res://build/ProtocolBoilermaker.exe")
	var exe_exists: bool = assert_true(FileAccess.file_exists(exe_abs), "[W12] Standalone binary build/ProtocolBoilermaker.exe must exist")
	var exe_valid: bool = false
	if exe_exists:
		var f_exe: FileAccess = FileAccess.open(exe_abs, FileAccess.READ)
		if assert_not_null(f_exe, "[W12] Unable to open build/ProtocolBoilermaker.exe"):
			var exe_len: int = f_exe.get_length()
			var size_ok: bool = assert_gt(float(exe_len), 10000000.0, "[W12] ProtocolBoilermaker.exe must be > 10 MB (got %d bytes)" % exe_len)
			var magic_bytes: PackedByteArray = f_exe.get_buffer(2)
			f_exe.close()
			var mz_ok: bool = assert_true(
				magic_bytes.size() == 2 and magic_bytes[0] == 0x4D and magic_bytes[1] == 0x5A,
				"[W12] ProtocolBoilermaker.exe must begin with valid Windows PE 'MZ' header"
			)
			exe_valid = size_ok and mz_ok

	# 2. Validate run_game.bat launcher
	if assert_file_exists("res://run_game.bat", "[W12] One-click launcher run_game.bat must exist in project root"):
		var bat_text: String = read_text_file("res://run_game.bat")
		assert_gt(bat_text.strip_edges().length(), 0, "[W12] run_game.bat must be non-empty")
		assert_true(bat_text.to_lower().contains("protocolboilermaker.exe"), "[W12] run_game.bat must invoke ProtocolBoilermaker.exe")
		assert_false(bat_text.to_lower().contains("downloads\\"), "[W12] run_game.bat must NOT reference external Downloads\\ path")
		assert_false(bat_text.to_lower().contains(".mp4"), "[W12] run_game.bat must NOT reference raw .mp4 files")

	# 3. Validate export_presets.cfg via ConfigFile
	if assert_file_exists("res://export_presets.cfg", "[W12] export_presets.cfg must exist"):
		var cfg: ConfigFile = ConfigFile.new()
		var cfg_err: int = cfg.load("res://export_presets.cfg")
		if assert_eq(cfg_err, OK, "[W12] export_presets.cfg must load cleanly via ConfigFile"):
			if assert_true(cfg.has_section("preset.0"), "[W12] export_presets.cfg must define [preset.0]"):
				var plat: String = _as_str(cfg.get_value("preset.0", "platform", ""))
				var exp_path: String = _as_str(cfg.get_value("preset.0", "export_path", ""))
				var exp_filter: String = _as_str(cfg.get_value("preset.0", "export_filter", ""))
				var inc_filter: String = _as_str(cfg.get_value("preset.0", "include_filter", ""))
				var exc_filter: String = _as_str(cfg.get_value("preset.0", "exclude_filter", ""))
				var embed_pck: bool = _as_bool(cfg.get_value("preset.0.options", "binary_format/embed_pck", false))

				assert_eq(plat, "Windows Desktop", "[W12] preset.0 platform must be 'Windows Desktop'")
				assert_true(exp_path.to_lower().contains("protocolboilermaker.exe"), "[W12] preset.0 export_path must target ProtocolBoilermaker.exe")

				if not embed_pck:
					var pck_abs: String = ProjectSettings.globalize_path("res://build/ProtocolBoilermaker.pck")
					if assert_true(FileAccess.file_exists(pck_abs), "[W12] External .pck build/ProtocolBoilermaker.pck must exist when embed_pck=false"):
						var f_pck: FileAccess = FileAccess.open(pck_abs, FileAccess.READ)
						if assert_not_null(f_pck, "[W12] Unable to open ProtocolBoilermaker.pck"):
							assert_gt(float(f_pck.get_length()), 100000.0, "[W12] ProtocolBoilermaker.pck must be > 100 KB")
							f_pck.close()

				# Verify ALL 20 R4 advisor assets (6 portraits + 13 voice clips + manifest JSON) are bundled and not excluded
				var exc_low: String = exc_filter.to_lower()
				var inc_low: String = inc_filter.to_lower()
				var required_r4_assets: Array[String] = []
				for expr_v: Variant in CANONICAL_WITT_EXPRESSIONS:
					required_r4_assets.append("assets/textures/advisor/witt_%s.jpg" % _as_str(expr_v))
				for clip_v: Variant in CANONICAL_WITT_CLIPS:
					required_r4_assets.append("assets/audio/advisor/%s.ogg" % _as_str(clip_v))
				required_r4_assets.append("assets/audio/advisor/witt_lines_manifest.json")

				var excluded_r4_assets: Array[String] = []
				for asset_rel: String in required_r4_assets:
					if _path_matches_exclude_filter(asset_rel, exc_filter):
						excluded_r4_assets.append(asset_rel)

				var missing_r4_refs: Array[String] = []
				if exp_filter != "all_resources":
					var exp_files_norm: Dictionary = {}
					var exp_files_v: Variant = cfg.get_value("preset.0", "export_files", PackedStringArray())
					if exp_files_v is PackedStringArray:
						for ef: String in (exp_files_v as PackedStringArray):
							exp_files_norm[_normalize_export_rel_path(ef).to_lower()] = true
					for asset_rel2: String in required_r4_assets:
						var in_export_files: bool = exp_files_norm.has(asset_rel2.to_lower())
						var in_inc_filter: bool = _path_matches_exclude_filter(asset_rel2, inc_filter)
						if not in_export_files and not in_inc_filter:
							missing_r4_refs.append(asset_rel2)

				assert_true(
					excluded_r4_assets.is_empty(),
					"[W12] export_presets.cfg exclude_filter must NOT exclude any R4 Professor Witt asset (excluded: %s)" % ", ".join(excluded_r4_assets)
				)
				assert_true(
					missing_r4_refs.is_empty(),
					"[W12] export_presets.cfg (%s) must include all 20 R4 Professor Witt assets (missing: %s)" % [exp_filter, ", ".join(missing_r4_refs)]
				)
				assert_true(exc_low.contains(".tools"), "[W12] export_presets.cfg exclude_filter must exclude .tools/")
				assert_false(inc_low.contains(".mp4"), "[W12] export_presets.cfg include_filter must NOT include .mp4 files")

	# 4. Assert ZERO .mp4 files exist anywhere inside res:// (excluding .tools, .git, .godot, build)
	var project_mp4s: Array = []
	_scan_dir_for_extension("res://", ".mp4", [".tools", ".git", ".godot", "build"], project_mp4s)
	assert_eq(project_mp4s.size(), 0, "[W12] ZERO .mp4 files allowed in res:// project resources (found: %s)" % str(project_mp4s))

	# 5. Guarded Clean Headless Launch Verification via OS.execute (preferring .console.exe + --log-file capture with unconditional temp-log deletion)
	if not exe_valid:
		fail("[W12] Skipping OS.execute launch check because build/ProtocolBoilermaker.exe is missing or invalid")
		return

	var console_exe_abs: String = ProjectSettings.globalize_path("res://build/ProtocolBoilermaker.console.exe")
	var launch_exe_abs: String = console_exe_abs if FileAccess.file_exists(console_exe_abs) else exe_abs
	var temp_log_abs: String = ProjectSettings.globalize_path("user://w12_standalone_launch_check.log")
	if FileAccess.file_exists(temp_log_abs):
		DirAccess.remove_absolute(temp_log_abs)

	var exec_output: Array = []
	var exec_args: PackedStringArray = PackedStringArray(["--headless", "--quit", "--log-file", temp_log_abs])
	var exit_code: int = OS.execute(launch_exe_abs, exec_args, exec_output, true, false)

	var file_log_text: String = ""
	if FileAccess.file_exists(temp_log_abs):
		file_log_text = FileAccess.get_file_as_string(temp_log_abs)
		DirAccess.remove_absolute(temp_log_abs)

	assert_eq(exit_code, 0, "[W12] Standalone binary (%s) --headless --quit must exit with code 0 (got %d)" % [launch_exe_abs.get_file(), exit_code])

	var log_lines: PackedStringArray = PackedStringArray()
	for line_v: Variant in exec_output:
		log_lines.append(_as_str(line_v))
	if not file_log_text.is_empty():
		log_lines.append(file_log_text)
	var combined_log: String = "\n".join(log_lines)

	var forbidden_errors: Array = [
		"SCRIPT ERROR",
		"Parse Error",
		"Failed loading resource",
		"Cannot open file",
		"No loader found",
		"Invalid call",
	]
	for err_tok_var: Variant in forbidden_errors:
		var err_tok: String = _as_str(err_tok_var)
		assert_false(
			combined_log.contains(err_tok),
			"[W12] Standalone launch output contained fatal error '%s': %s" % [err_tok, combined_log.left(400)]
		)
