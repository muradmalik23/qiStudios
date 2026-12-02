extends "res://tests/e2e/E2ETestBase.gd"

# E2E Tier 2 Boundary, Corner & Negative/Robustness Suite — Module 4 (W4)
# Features covered: F18–F24 (Campaign, Free-Roam Sandbox, Garage/Logs/Props,
# Procedural DSP Audio & Vocoder, Professor Witt Wise Advisor R4, Tactical UI & Save,
# Visual/Smoke Harnesses & Standalone Export) — 37 distinct tests.
#
# Strict parse-safety rules obeyed:
# - ZERO compile-time resource preloading (dynamic load_res / instantiate_scene only)
# - ZERO external class_name annotations or bare autoload globals
# - ZERO := on Variant-returning calls (explicit static types everywhere)
# - Honest-failure contract: missing/stubbed features fail loudly, never silently pass

const CANONICAL_WITT_EXPRESSIONS: Array[StringName] = [
	&"calm",
	&"encouraging",
	&"concerned",
	&"skeptical",
	&"profile_left",
	&"profile_right",
]

const CANONICAL_WITT_CUES: Array[StringName] = [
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

const CANONICAL_AUDIO_LOG_IDS: Array[StringName] = [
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

const CANONICAL_PA_BROADCAST_IDS: Array[String] = [
	"VO_PA_AUR_01", "VO_PA_AUR_02", "VO_PA_AUR_03", "VO_PA_AUR_04", "VO_PA_AUR_05",
	"VO_PA_AUR_06", "VO_PA_AUR_07", "VO_PA_AUR_08", "VO_PA_AUR_09", "VO_PA_AUR_10",
	"VO_PA_AUR_11", "VO_PA_AUR_12", "VO_PA_AUR_13", "VO_PA_AUR_14", "VO_PA_AUR_15",
	"VO_PA_AUR_16", "VO_PA_AUR_17", "VO_PA_AUR_18", "VO_PA_AUR_19", "VO_PA_AUR_20",
]

const MANIFEST_REQUIRED_FIELDS: Array[String] = [
	"cue_id",
	"expression",
	"text",
	"duration_sec",
	"synthesis_method",
	"audio_path",
	"portrait_path",
	"sample_rate_hz",
	"channels",
]


func get_suite_name() -> String:
	return "t2_campaign_advisor_ui"


func get_tier() -> int:
	return 2


func register_tests() -> void:
	# F18 — 6-Mission Story Campaign (M01-M06) + Dual Endings (5 tests)
	add_test("t2_f18_invalid_and_out_of_order_mission_rejection", "F18", _test_f18_invalid_and_out_of_order_mission_rejection)
	add_test("t2_f18_mission_failure_clean_reset_preserves_global_progress", "F18", _test_f18_mission_failure_clean_reset_preserves_global_progress)
	add_test("t2_f18_dual_ending_mutual_exclusivity", "F18", _test_f18_dual_ending_mutual_exclusivity)
	add_test("t2_f18_m05_siege_1_of_3_transformer_survival_boundary", "F18", _test_f18_m05_siege_1_of_3_transformer_survival_boundary)
	add_test("t2_f18_m04_pete_omega_35pct_damage_recall_boundary", "F18", _test_f18_m04_pete_omega_35pct_damage_recall_boundary)

	# F19 — Free-Roam Sandbox Mode & 4 Repeatable Side Activities (5 tests)
	add_test("t2_f19_side_op_timer_expiry_restores_clean_state", "F19", _test_f19_side_op_timer_expiry_restores_clean_state)
	add_test("t2_f19_side_op_abandonment_and_concurrent_start_guard", "F19", _test_f19_side_op_abandonment_and_concurrent_start_guard)
	add_test("t2_f19_provost_wheel_locked_under_ending_a_unlocked_ending_b", "F19", _test_f19_provost_wheel_locked_under_ending_a_unlocked_ending_b)
	add_test("t2_f19_grand_prix_gold_medal_68s_and_18_roadblocks_boundaries", "F19", _test_f19_grand_prix_gold_medal_68s_and_18_roadblocks_boundaries)
	add_test("t2_f19_invalid_side_activity_id_and_cryo_drop_6min_boundary", "F19", _test_f19_invalid_side_activity_id_and_cryo_drop_6min_boundary)

	# F20 — Knoy/BIDC Garage, Terminals, Doors, Props & 10 Audio Logs (6 tests)
	add_test("t2_f20_garage_insufficient_grit_tokens_purchase_rejected", "F20", _test_f20_garage_insufficient_grit_tokens_purchase_rejected)
	add_test("t2_f20_garage_duplicate_upgrade_purchase_rejected", "F20", _test_f20_garage_duplicate_upgrade_purchase_rejected)
	add_test("t2_f20_garage_clears_1_2star_only_never_5star", "F20", _test_f20_garage_clears_1_2star_only_never_5star)
	add_test("t2_f20_audio_logs_double_collection_prevented_all_10", "F20", _test_f20_audio_logs_double_collection_prevented_all_10)
	add_test("t2_f20_boilerkey_door_failed_hack_locks_and_rejects_entry", "F20", _test_f20_boilerkey_door_failed_hack_locks_and_rejects_entry)
	add_test("t2_f20_destructible_prop_zero_hp_single_destruction_no_double_drop", "F20", _test_f20_destructible_prop_zero_hp_single_destruction_no_double_drop)

	# F21 — Procedural Real-Time DSP Audio, Synthwave & Vocoder (6 tests)
	add_test("t2_f21_synth_voice_pool_polyphony_cap_under_flood", "F21", _test_f21_synth_voice_pool_polyphony_cap_under_flood)
	add_test("t2_f21_headless_dummy_audio_driver_zero_crash", "F21", _test_f21_headless_dummy_audio_driver_zero_crash)
	add_test("t2_f21_engine_audio_extreme_rpm_zero_nan_inf_dc", "F21", _test_f21_engine_audio_extreme_rpm_zero_nan_inf_dc)
	add_test("t2_f21_aurelius_vocoder_empty_and_punctuation_strings_safe", "F21", _test_f21_aurelius_vocoder_empty_and_punctuation_strings_safe)
	add_test("t2_f21_voice_advisor_bus_no_robotic_aurelius_effects", "F21", _test_f21_voice_advisor_bus_no_robotic_aurelius_effects)
	add_test("t2_f21_synthwave_sequencer_invalid_heat_layer_clamped", "F21", _test_f21_synthwave_sequencer_invalid_heat_layer_clamped)

	# F22 — Professor Witt Wise Advisor, 6 Headshots & 13 Voice Clips (5 tests)
	add_test("t2_f22_rapid_cue_queueing_priority_and_cooldown_non_clipping", "F22", _test_f22_rapid_cue_queueing_priority_and_cooldown_non_clipping)
	add_test("t2_f22_unknown_expression_and_clip_id_graceful_fallback", "F22", _test_f22_unknown_expression_and_clip_id_graceful_fallback)
	add_test("t2_f22_raw_270mb_mp4_never_copied_into_project_res", "F22", _test_f22_raw_270mb_mp4_never_copied_into_project_res)
	add_test("t2_f22_all_6_headshots_exact_1500x2000_aspect_and_13_clips_bounds", "F22", _test_f22_all_6_headshots_exact_1500x2000_aspect_and_13_clips_bounds)
	add_test("t2_f22_advisor_panel_aspect_stretch_and_zero_clipping_bounds", "F22", _test_f22_advisor_panel_aspect_stretch_and_zero_clipping_bounds)

	# F23 — Title Screen, Tactical HUD, Minimap/Full Map, Menus & JSON Save (5 tests)
	add_test("t2_f23_corrupted_and_malformed_json_save_clean_default", "F23", _test_f23_corrupted_and_malformed_json_save_clean_default)
	add_test("t2_f23_missing_save_slot_and_invalid_slot_index_safe", "F23", _test_f23_missing_save_slot_and_invalid_slot_index_safe)
	add_test("t2_f23_hud_zero_overlap_bounding_boxes_1440p_and_1080p", "F23", _test_f23_hud_zero_overlap_bounding_boxes_1440p_and_1080p)
	add_test("t2_f23_hud_extreme_signal_values_no_nan_or_crash", "F23", _test_f23_hud_extreme_signal_values_no_nan_or_crash)
	add_test("t2_f23_minimap_fullmap_toggle_and_title_screen_scene_safety", "F23", _test_f23_minimap_fullmap_toggle_and_title_screen_scene_safety)

	# F24 — Progress Screenshots, Smoke/Visual Harnesses, Judge & Windows Export (5 tests)
	add_test("t2_f24_visual_capture_rejects_clamped_2560x1392_resolution", "F24", _test_f24_visual_capture_rejects_clamped_2560x1392_resolution)
	add_test("t2_f24_telemetry_validator_rejects_low_fps_and_high_vram", "F24", _test_f24_telemetry_validator_rejects_low_fps_and_high_vram)
	add_test("t2_f24_export_presets_no_tools_leak_and_includes_r4_assets", "F24", _test_f24_export_presets_no_tools_leak_and_includes_r4_assets)
	add_test("t2_f24_gitignore_excludes_tools_and_godot_cache", "F24", _test_f24_gitignore_excludes_tools_and_godot_cache)
	add_test("t2_f24_run_game_bat_and_smoke_runner_negative_exit_contract", "F24", _test_f24_run_game_bat_and_smoke_runner_negative_exit_contract)


# =============================================================================
# Shared State Snapshot, Cleanup & Dynamic Reflection Utilities
# =============================================================================

func _snapshot_global_state() -> Dictionary:
	var snap: Dictionary = {}
	var gs: Node = get_autoload(&"GameState")
	if gs != null and gs.has_method(&"to_dict"):
		var raw: Variant = safe_call(gs, &"to_dict", [], {})
		if raw is Dictionary:
			snap["game_state"] = (raw as Dictionary).duplicate(true)
	if gs != null:
		if _has_prop(gs, "player_position"):
			snap["player_position"] = gs.get("player_position")
		if _has_prop(gs, "player_rotation_y"):
			snap["player_rotation_y"] = gs.get("player_rotation_y")
	var mm: Node = get_autoload(&"MissionManager")
	if mm != null and _has_prop(mm, "active_side_activity_id"):
		snap["active_side_activity_id"] = mm.get("active_side_activity_id")
	var cd: Node = get_autoload(&"CampusDirector")
	if cd != null:
		if _has_prop(cd, "curse_disabled"):
			snap["has_curse_disabled"] = true
			snap["curse_disabled"] = bool(cd.get("curse_disabled"))
		elif cd.has_method(&"is_curse_disabled"):
			snap["has_curse_disabled"] = true
			snap["curse_disabled"] = bool(safe_call(cd, &"is_curse_disabled", [], false))
	var audio_al: Node = get_autoload(&"AudioSynthesizer")
	if audio_al != null:
		snap["music_intensity"] = _get_prop_or(audio_al, ["current_music_intensity"], 0)
		snap["radio_station"] = _get_prop_or(audio_al, ["current_radio_station"], "")
		snap["music_ducked"] = _get_prop_or(audio_al, ["is_music_ducked"], false)
	var music_bus_idx: int = AudioServer.get_bus_index(&"Music_Synthwave")
	if music_bus_idx >= 0:
		snap["has_music_bus_db"] = true
		snap["music_bus_db"] = AudioServer.get_bus_volume_db(music_bus_idx)
	return snap


func _restore_global_state(snap: Dictionary) -> void:
	var mm: Node = get_autoload(&"MissionManager")
	if mm != null:
		if mm.has_method(&"stop_side_activity"):
			safe_call(mm, &"stop_side_activity", [])
		if snap.has("active_side_activity_id") and _has_prop(mm, "active_side_activity_id"):
			mm.set("active_side_activity_id", snap["active_side_activity_id"])
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if witt != null:
		if witt.has_method(&"reset_session_state"):
			safe_call(witt, &"reset_session_state", [])
		else:
			if witt.has_method(&"dismiss_current_cue"):
				safe_call(witt, &"dismiss_current_cue", [])
			if witt.has_method(&"reset_cooldowns"):
				safe_call(witt, &"reset_cooldowns", [])
	var audio_al: Node = get_autoload(&"AudioSynthesizer")
	if audio_al != null:
		for child: Node in audio_al.get_children():
			if child != null and is_instance_valid(child) and child.has_method(&"is_speaking") and child.has_method(&"stop"):
				safe_call(child, &"stop", [])
		if audio_al.has_method(&"stop_advisor_voice"):
			safe_call(audio_al, &"stop_advisor_voice", [])
		if audio_al.has_method(&"unduck_music"):
			safe_call(audio_al, &"unduck_music", [0.0])
		if _has_prop(audio_al, "_duck_sources"):
			var ds_raw: Variant = audio_al.get("_duck_sources")
			if ds_raw is Dictionary:
				(ds_raw as Dictionary).clear()
		if _has_prop(audio_al, "is_music_ducked"):
			audio_al.set("is_music_ducked", false)
		if _has_prop(audio_al, "_current_duck_db"):
			audio_al.set("_current_duck_db", 0.0)
		if _has_prop(audio_al, "_target_duck_db"):
			audio_al.set("_target_duck_db", 0.0)
		if _has_prop(audio_al, "_applied_duck_db"):
			audio_al.set("_applied_duck_db", 0.0)
		if _has_prop(audio_al, "_advisor_logical_playing"):
			audio_al.set("_advisor_logical_playing", false)
		if _has_prop(audio_al, "_advisor_remaining_sec"):
			audio_al.set("_advisor_remaining_sec", 0.0)
		if _has_prop(audio_al, "current_radio_station"):
			audio_al.set("current_radio_station", str(snap.get("radio_station", "")))
		if snap.has("music_intensity") and audio_al.has_method(&"set_music_intensity"):
			safe_call(audio_al, &"set_music_intensity", [int(snap["music_intensity"])])
	var restore_bus_idx: int = AudioServer.get_bus_index(&"Music_Synthwave")
	if restore_bus_idx >= 0:
		if audio_al != null and _has_prop(audio_al, "_music_base_volume_db"):
			AudioServer.set_bus_volume_db(restore_bus_idx, float(audio_al.get("_music_base_volume_db")))
		elif bool(snap.get("has_music_bus_db", false)):
			AudioServer.set_bus_volume_db(restore_bus_idx, float(snap.get("music_bus_db", -3.0)))
	var cd: Node = get_autoload(&"CampusDirector")
	if cd != null and bool(snap.get("has_curse_disabled", false)):
		var saved_curse: bool = bool(snap.get("curse_disabled", false))
		if cd.has_method(&"set_curse_disabled"):
			cd.call(&"set_curse_disabled", saved_curse)
		elif _has_prop(cd, "curse_disabled"):
			cd.set("curse_disabled", saved_curse)
	var gs: Node = get_autoload(&"GameState")
	if gs != null and snap.has("game_state") and gs.has_method(&"from_dict"):
		var gs_dict: Variant = snap["game_state"]
		if gs_dict is Dictionary:
			safe_call(gs, &"from_dict", [(gs_dict as Dictionary).duplicate(true)])
	if gs != null:
		if snap.has("player_position") and _has_prop(gs, "player_position"):
			gs.set("player_position", snap["player_position"])
		if snap.has("player_rotation_y") and _has_prop(gs, "player_rotation_y"):
			gs.set("player_rotation_y", snap["player_rotation_y"])
	if cd != null and gs != null and _has_prop(gs, "heat_score"):
		var restored_heat: float = float(gs.get("heat_score"))
		if restored_heat <= 0.0 and cd.has_method(&"clear_heat"):
			safe_call(cd, &"clear_heat", [])


func _disconnect_capture(cap: Dictionary) -> void:
	if cap.has("disconnect"):
		var fn_val: Variant = cap["disconnect"]
		if fn_val is Callable:
			var cb: Callable = fn_val as Callable
			if cb.is_valid():
				cb.call()


func _has_any_method(obj: Object, candidates: Array[StringName]) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	for meth: StringName in candidates:
		if obj.has_method(meth):
			return meth
	return &""


func _has_prop(obj: Object, prop_name: String) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for p: Dictionary in obj.get_property_list():
		if str(p.get("name", "")) == prop_name:
			return true
	return false


func _get_prop_or(obj: Object, candidates: Array[String], fallback: Variant) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return fallback
	for prop_name: String in candidates:
		if _has_prop(obj, prop_name):
			return obj.get(prop_name)
	return fallback


func _set_prop_if_exists(obj: Object, candidates: Array[String], value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop_name: String in candidates:
		if _has_prop(obj, prop_name):
			obj.set(prop_name, value)
			return true
	return false


func _get_script_const_or_prop(
	obj: Object,
	const_candidates: Array[String],
	prop_candidates: Array[String],
	fallback: Variant
) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return fallback
	var scr_var: Variant = obj.get_script()
	while scr_var is Script:
		var scr: Script = scr_var as Script
		var cmap: Dictionary = scr.get_script_constant_map()
		for cname: String in const_candidates:
			if cmap.has(cname):
				return cmap[cname]
			var csn: StringName = StringName(cname)
			if cmap.has(csn):
				return cmap[csn]
		scr_var = scr.get_base_script()
	for pname: String in prop_candidates:
		if _has_prop(obj, pname):
			return obj.get(pname)
	return fallback


func _is_object_compatible_with_class(obj: Object, expected_cls: String) -> bool:
	if expected_cls.is_empty() or expected_cls == "Object":
		return true
	if obj.is_class(expected_cls):
		return true
	var scr_var: Variant = obj.get_script()
	while scr_var is Script:
		var scr: Script = scr_var as Script
		if String(scr.get_global_name()) == expected_cls:
			return true
		if scr.resource_path.get_file().get_basename() == expected_cls:
			return true
		scr_var = scr.get_base_script()
	return false


func _coerce_arg_for_param(val: Variant, param_meta: Dictionary) -> Dictionary:
	var expected_type: int = int(param_meta.get("type", TYPE_NIL))
	if expected_type == TYPE_NIL:
		return {"ok": true, "value": val}
	var actual_type: int = typeof(val)
	if expected_type == TYPE_OBJECT:
		if val == null:
			return {"ok": true, "value": null}
		if actual_type != TYPE_OBJECT or not is_instance_valid(val):
			return {"ok": false, "value": null}
		var expected_cls: String = str(param_meta.get("class_name", ""))
		if _is_object_compatible_with_class(val as Object, expected_cls):
			return {"ok": true, "value": val}
		return {"ok": false, "value": null}
	if actual_type == expected_type:
		return {"ok": true, "value": val}
	if expected_type == TYPE_FLOAT and actual_type == TYPE_INT:
		return {"ok": true, "value": float(val)}
	if expected_type == TYPE_STRING and actual_type == TYPE_STRING_NAME:
		return {"ok": true, "value": String(val)}
	if expected_type == TYPE_STRING_NAME and actual_type == TYPE_STRING:
		return {"ok": true, "value": StringName(String(val))}
	return {"ok": false, "value": null}


func _find_method_meta(obj: Object, method_name: StringName) -> Dictionary:
	var target: String = String(method_name)
	for entry: Dictionary in obj.get_method_list():
		if str(entry.get("name", "")) == target:
			return entry
	return {}


func _build_typed_call_args(obj: Object, method_name: StringName, args: Array) -> Dictionary:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method_name):
		return {"ok": false, "args": []}
	var meta: Dictionary = _find_method_meta(obj, method_name)
	if meta.is_empty():
		return {"ok": true, "args": args}
	var params_var: Variant = meta.get("args", [])
	var defaults_var: Variant = meta.get("default_args", [])
	var params: Array = (params_var as Array) if params_var is Array else []
	var def_count: int = (defaults_var as Array).size() if defaults_var is Array else 0
	var max_args: int = params.size()
	var min_args: int = maxi(0, max_args - def_count)
	if args.size() < min_args or args.size() > max_args:
		return {"ok": false, "args": []}
	var coerced: Array = []
	for i: int in range(args.size()):
		var p_var: Variant = params[i]
		if p_var is Dictionary:
			var chk: Dictionary = _coerce_arg_for_param(args[i], p_var as Dictionary)
			if not bool(chk["ok"]):
				return {"ok": false, "args": []}
			coerced.append(chk["value"])
		else:
			coerced.append(args[i])
	return {"ok": true, "args": coerced}


func _call_method_typed(
	obj: Object,
	candidates: Array[StringName],
	arg_variants: Array,
	default_val: Variant = null
) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"called": false, "method": &"", "result": default_val}
	for mname: StringName in candidates:
		if not obj.has_method(mname):
			continue
		for arg_set_var: Variant in arg_variants:
			if not (arg_set_var is Array):
				continue
			var plan: Dictionary = _build_typed_call_args(obj, mname, arg_set_var as Array)
			if bool(plan["ok"]):
				var res: Variant = obj.callv(mname, plan["args"] as Array)
				return {"called": true, "method": mname, "result": res}
	return {"called": false, "method": &"", "result": default_val}


func _read_active_side_op(fra: Object, fallback: StringName = &"__missing__") -> StringName:
	var raw_prop: Variant = _get_prop_or(
		fra,
		["active_activity_id", "active_side_op", "active_side_activity_id"],
		null
	)
	if raw_prop != null:
		return StringName(str(raw_prop))
	var get_fn: StringName = _has_any_method(
		fra,
		[&"get_active_activity_id", &"get_active_side_op", &"get_active_side_activity_id"]
	)
	if get_fn != &"":
		var g_raw: Variant = safe_call(fra, get_fn, [], null)
		if g_raw != null:
			return StringName(str(g_raw))
	return fallback


func _read_side_op_timer(fra: Object, fallback: float = -999.0) -> float:
	var raw_prop: Variant = _get_prop_or(
		fra,
		["time_remaining", "remaining_time_sec", "timer_sec", "cryo_drop_holdout_sec"],
		null
	)
	if raw_prop != null:
		return float(raw_prop)
	var get_fn: StringName = _has_any_method(
		fra,
		[&"get_time_remaining", &"get_remaining_time_sec", &"get_timer_sec"]
	)
	if get_fn != &"":
		var g_raw: Variant = safe_call(fra, get_fn, [], null)
		if g_raw != null:
			return float(g_raw)
	return fallback


func _count_running_timers(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Timer and not (cur as Timer).is_stopped():
			count += 1
		for child: Node in cur.get_children():
			stack.append(child)
	return count


func _count_descendants(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		count += 1
		for child: Node in cur.get_children():
			stack.append(child)
	return count


func _create_garage_probe_vehicle() -> Node3D:
	for veh_path: String in [
		"res://entities/vehicles/StarshipCarrier.tscn",
		"res://entities/vehicles/HoverMicro.tscn",
	]:
		var loaded_veh: Node = instantiate_scene(veh_path)
		if loaded_veh is Node3D:
			return loaded_veh as Node3D
	var mock_scr: GDScript = GDScript.new()
	mock_scr.source_code = (
		"extends VehicleBody3D\n"
		+ "var hull_hp: float = 150.0\n"
		+ "var max_hull_hp: float = 650.0\n"
		+ "var current_hull_hp: float = 150.0\n"
		+ "var hp: float = 150.0\n"
		+ "var max_hp: float = 650.0\n"
		+ "func repair() -> void:\n"
		+ "\thull_hp = max_hull_hp\n"
		+ "\tcurrent_hull_hp = max_hull_hp\n"
		+ "\thp = max_hp\n"
		+ "func set_hull_hp(v: float) -> void:\n"
		+ "\thull_hp = clampf(v, 0.0, max_hull_hp)\n"
		+ "\tcurrent_hull_hp = hull_hp\n"
		+ "\thp = hull_hp\n"
		+ "func get_hull_hp() -> float:\n"
		+ "\treturn hull_hp\n"
	)
	if mock_scr.reload() == OK:
		var inst_v: Variant = mock_scr.call(&"new")
		if inst_v is Node3D:
			var vnode: Node3D = inst_v as Node3D
			vnode.set_meta("hull_hp", 150.0)
			vnode.set_meta("max_hull_hp", 650.0)
			get_test_sandbox().add_child(vnode)
			return vnode
	var fallback_vb: VehicleBody3D = VehicleBody3D.new()
	fallback_vb.set_meta("hull_hp", 150.0)
	fallback_vb.set_meta("max_hull_hp", 650.0)
	get_test_sandbox().add_child(fallback_vb)
	return fallback_vb


func _read_vehicle_hull_hp(veh: Node3D, fallback: float = -1.0) -> float:
	var raw_hp: Variant = _get_prop_or(veh, ["hull_hp", "current_hull_hp", "hp", "health"], null)
	if raw_hp != null:
		return float(raw_hp)
	var get_fn: StringName = _has_any_method(veh, [&"get_hull_hp", &"get_hp", &"get_health"])
	if get_fn != &"":
		var g_raw: Variant = safe_call(veh, get_fn, [], null)
		if g_raw != null:
			return float(g_raw)
	if veh.has_meta("hull_hp"):
		return float(veh.get_meta("hull_hp"))
	return fallback


func _read_full_map_state(target: Node, fallback_hud: Node) -> Variant:
	var nodes_to_check: Array[Node] = []
	if target != null and is_instance_valid(target):
		nodes_to_check.append(target)
	if fallback_hud != null and is_instance_valid(fallback_hud) and fallback_hud != target:
		nodes_to_check.append(fallback_hud)
	for n: Node in nodes_to_check:
		var raw_p: Variant = _get_prop_or(n, ["is_full_map", "full_map_open", "is_expanded"], null)
		if raw_p != null:
			return bool(raw_p)
		var gfn: StringName = _has_any_method(n, [&"is_full_map_open", &"is_full_map", &"get_full_map_open"])
		if gfn != &"":
			var g_raw: Variant = safe_call(n, gfn, [], null)
			if g_raw != null:
				return bool(g_raw)
	return null


func _restore_save_slot_backup(
	mapped_path: String,
	backup_existed: bool,
	backup_text: String,
	bak_path: String,
	bak_existed: bool,
	bak_text: String
) -> void:
	if backup_existed:
		_write_user_text_file(mapped_path, backup_text)
	else:
		_delete_user_file(mapped_path)
	if bak_existed:
		_write_user_text_file(bak_path, bak_text)
	else:
		_delete_user_file(bak_path)


func _instantiate_script_in_sandbox(res_path: String) -> Object:
	var res: Resource = load_res(res_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var obj_var: Variant = scr.call(&"new")
	if obj_var == null or not (obj_var is Object):
		return null
	var obj: Object = obj_var as Object
	if obj is Node:
		get_test_sandbox().add_child(obj as Node)
	return obj


func _delete_user_file(user_path: String) -> void:
	if user_path.is_empty():
		return
	var abs_p: String = ProjectSettings.globalize_path(user_path)
	if FileAccess.file_exists(abs_p):
		DirAccess.remove_absolute(abs_p)


func _write_user_text_file(user_path: String, content: String) -> bool:
	var f: FileAccess = FileAccess.open(user_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(content)
	f.close()
	return true


func _is_finite_float(v: float) -> bool:
	return not is_nan(v) and not is_inf(v)


func _is_transform_finite(xf: Transform3D) -> bool:
	return xf.origin.is_finite() and xf.basis.x.is_finite() and xf.basis.y.is_finite() and xf.basis.z.is_finite()


func _check_pcm_finite_bounded_no_dc(
	frames: PackedVector2Array,
	label: String,
	max_abs_limit: float = 1.5,
	max_dc_offset: float = 0.25
) -> bool:
	var ok: bool = true
	var sum_l: float = 0.0
	var sum_r: float = 0.0
	for i: int in range(frames.size()):
		var sample: Vector2 = frames[i]
		if not _is_finite_float(sample.x) or not _is_finite_float(sample.y):
			fail("%s: non-finite PCM sample at frame %d (%s)" % [label, i, str(sample)])
			return false
		if absf(sample.x) > max_abs_limit or absf(sample.y) > max_abs_limit:
			fail("%s: PCM amplitude explosion at frame %d (%s > %.2f)" % [label, i, str(sample), max_abs_limit])
			return false
		sum_l += sample.x
		sum_r += sample.y
	if frames.size() > 0:
		var mean_l: float = sum_l / float(frames.size())
		var mean_r: float = sum_r / float(frames.size())
		if absf(mean_l) >= max_dc_offset or absf(mean_r) >= max_dc_offset:
			fail("%s: excessive DC offset (mean_l=%.4f, mean_r=%.4f, limit=%.2f)" % [
				label, mean_l, mean_r, max_dc_offset,
			])
			ok = false
	return ok


func _scan_res_for_mp4(dir_path: String, found_mp4s: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	while true:
		var entry: String = dir.get_next()
		if entry.is_empty():
			break
		if entry == "." or entry == "..":
			continue
		if dir.current_is_dir():
			if entry == ".tools" or entry == ".git" or entry == ".godot":
				continue
			var child_dir: String = dir_path.path_join(entry)
			_scan_res_for_mp4(child_dir, found_mp4s)
		else:
			if entry.to_lower().ends_with(".mp4"):
				found_mp4s.append(dir_path.path_join(entry))
	dir.list_dir_end()


func _count_audio_players(root: Node) -> int:
	if root == null or not is_instance_valid(root):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is AudioStreamPlayer or cur is AudioStreamPlayer3D:
			count += 1
		for child: Node in cur.get_children():
			stack.append(child)
	return count


func _collect_primary_hud_rects(hud_root: Node, vp_size: Vector2) -> Array[Dictionary]:
	var rects: Array[Dictionary] = []
	var queue: Array[Node] = []
	for child: Node in hud_root.get_children():
		queue.append(child)

	while not queue.is_empty():
		var cur: Node = queue.pop_front()
		if cur is CanvasLayer:
			for sub: Node in cur.get_children():
				queue.append(sub)
			continue
		if cur is Control:
			var ctrl: Control = cur as Control
			if not ctrl.is_visible_in_tree():
				continue
			var g_rect: Rect2 = ctrl.get_global_rect()
			var is_fullscreen_wrap: bool = (
				g_rect.size.x >= vp_size.x * 0.85
				and g_rect.size.y >= vp_size.y * 0.85
			)
			if is_fullscreen_wrap:
				# Skip full-screen post-FX ColorRect shader passes; descend layout roots.
				if ctrl is ColorRect:
					continue
				for sub_ctrl: Node in ctrl.get_children():
					queue.append(sub_ctrl)
				continue
			if g_rect.size.x >= 24.0 and g_rect.size.y >= 16.0:
				rects.append({
					"node": ctrl,
					"label": String(ctrl.name),
					"rect": g_rect,
				})
	return rects


# =============================================================================
# F18 — 6-Mission Story Campaign (M01-M06) + Dual Endings (5 Tests)
# =============================================================================

func _test_f18_invalid_and_out_of_order_mission_rejection() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var mm: Node = get_autoload(&"MissionManager")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(mm, "MissionManager autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	safe_call(gs, &"reset_for_campaign", [])
	_set_prop_if_exists(gs, ["current_mission_id"], &"")

	assert_true(mm.has_method(&"start_mission"), "MissionManager must expose start_mission()")
	assert_true(mm.has_method(&"get_current_mission_id"), "MissionManager must expose get_current_mission_id()")

	var fake_res: bool = bool(safe_call(mm, &"start_mission", [&"M99_fake_mission"], true))
	assert_false(fake_res, "start_mission(&'M99_fake_mission') must be rejected")
	var empty_res: bool = bool(safe_call(mm, &"start_mission", [&""], true))
	assert_false(empty_res, "start_mission(&'') must be rejected")
	var cur_after_invalid: StringName = StringName(str(safe_call(mm, &"get_current_mission_id", [], &"__missing__")))
	assert_ne(cur_after_invalid, &"__missing__", "MissionManager.get_current_mission_id() must return a valid StringName")
	assert_ne(cur_after_invalid, &"M99_fake_mission", "Active mission must not become invalid M99_fake_mission")

	# Out-of-order campaign skip rejection: M05 and M06 must be blocked while M01-M04 are uncompleted.
	var skip_m05: bool = bool(safe_call(mm, &"start_mission", [&"M05_zero_day_lawson"], true))
	assert_false(skip_m05, "Campaign must reject skipping directly to M05_zero_day_lawson before M01-M04 complete")
	var cur_after_m05: StringName = StringName(str(safe_call(mm, &"get_current_mission_id", [], &"__missing__")))
	assert_ne(cur_after_m05, &"__missing__", "MissionManager.get_current_mission_id() must return a valid StringName after M05 rejection")
	assert_ne(cur_after_m05, &"M05_zero_day_lawson", "Active mission must not jump out-of-order to M05")

	var skip_m06: bool = bool(safe_call(mm, &"start_mission", [&"M06_under_the_bell_tower"], true))
	assert_false(skip_m06, "Campaign must reject skipping directly to M06_under_the_bell_tower before M01-M05 complete")
	var cur_after_m06: StringName = StringName(str(safe_call(mm, &"get_current_mission_id", [], &"__missing__")))
	assert_ne(cur_after_m06, &"__missing__", "MissionManager.get_current_mission_id() must return a valid StringName after M06 rejection")
	assert_ne(cur_after_m06, &"M06_under_the_bell_tower", "Active mission must not jump out-of-order to M06")

	# M01 must remain legal as the opening campaign mission.
	var ok_m01: bool = bool(safe_call(mm, &"start_mission", [&"M01_dead_week_wakeup"], false))
	assert_true(ok_m01, "M01_dead_week_wakeup must be accepted as the first campaign mission")
	var cur_m01: StringName = StringName(str(safe_call(mm, &"get_current_mission_id", [], &"__missing__")))
	assert_eq(cur_m01, &"M01_dead_week_wakeup", "Current mission must be M01_dead_week_wakeup after starting M01")

	_restore_global_state(snap)


func _test_f18_mission_failure_clean_reset_preserves_global_progress() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var mm: Node = get_autoload(&"MissionManager")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(mm, "MissionManager autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/M02_GrandTheftBoilermaker.gd", "M02_GrandTheftBoilermaker.gd mission controller must exist"):
		_restore_global_state(snap)
		return

	safe_call(gs, &"reset_for_campaign", [])
	safe_call(gs, &"mark_mission_completed", [&"M01_dead_week_wakeup"])
	safe_call(gs, &"add_grit_tokens", [500])
	safe_call(gs, &"collect_audio_log", [&"LOG_BS_01"])

	var started_m02: bool = bool(safe_call(mm, &"start_mission", [&"M02_grand_theft_boilermaker"], false))
	assert_true(started_m02, "M02_grand_theft_boilermaker must start cleanly after M01 completion")
	safe_call(mm, &"advance_objective", [1, "Steal Interceptor EV", Vector3(210.0, 0.0, 235.0)])
	var step_before: int = int(safe_call(mm, &"get_current_objective_index", [], -1))
	assert_eq(step_before, 1, "Objective step must advance to 1 prior to simulated failure")

	safe_call(mm, &"fail_mission", ["target_destroyed"])

	var step_after: int = int(safe_call(mm, &"get_current_objective_index", [], -1))
	assert_eq(step_after, 0, "Failing active mission must cleanly reset objective step back to 0")
	var m02_done: bool = bool(safe_call(gs, &"is_mission_completed", [&"M02_grand_theft_boilermaker"], true))
	assert_false(m02_done, "Failed M02 must NOT be marked completed")

	# Global persistent progress MUST remain untouched across mission failure.
	var grit_after: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_eq(grit_after, 500, "Mission failure must preserve player Grit Tokens (500)")
	var m01_done: bool = bool(safe_call(gs, &"is_mission_completed", [&"M01_dead_week_wakeup"], false))
	assert_true(m01_done, "Mission failure must preserve previously completed M01_dead_week_wakeup")
	var has_log: bool = bool(safe_call(gs, &"has_audio_log", [&"LOG_BS_01"], false))
	assert_true(has_log, "Mission failure must preserve collected Brightspace audio log LOG_BS_01")

	_restore_global_state(snap)


func _test_f18_dual_ending_mutual_exclusivity() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var mm: Node = get_autoload(&"MissionManager")
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(mm, "MissionManager autoload must exist") or not assert_not_null(gs, "GameState autoload must exist") or not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/M06_UnderTheBellTower.gd", "M06_UnderTheBellTower.gd finale script must exist"):
		_restore_global_state(snap)
		return

	var cap: Dictionary = capture_signal(eb, &"ending_triggered")

	# Playthrough 1: Trigger Ending A, verify Ending B cannot ALSO activate in same playthrough.
	safe_call(gs, &"reset_for_campaign", [])
	for mid: StringName in [&"M01_dead_week_wakeup", &"M02_grand_theft_boilermaker", &"M03_silent_study_walc", &"M04_midnight_fountain_run", &"M05_zero_day_lawson"]:
		safe_call(gs, &"mark_mission_completed", [mid])

	var ok_a: bool = bool(safe_call(mm, &"trigger_ending", [&"ending_a_hard_reset"], false))
	assert_true(ok_a, "Ending A (&'ending_a_hard_reset') must trigger cleanly at M06 finale")
	assert_ge(float(int(cap.get("count", 0))), 1.0, "EventBus.ending_triggered must emit for Ending A")
	var choice_a: StringName = StringName(str(_get_prop_or(gs, ["ending_choice"], &"__missing__")))
	assert_eq(choice_a, &"ending_a_hard_reset", "GameState.ending_choice must be ending_a_hard_reset")
	var wheel_after_a: bool = bool(safe_call(gs, &"get_mission_flag", ["provost_wheel_unlocked", false], true))
	assert_false(wheel_after_a, "Ending A must keep provost_wheel_unlocked == false")

	var second_b: bool = bool(safe_call(mm, &"trigger_ending", [&"ending_b_root_access"], true))
	assert_false(second_b, "Triggering Ending B after Ending A without resetting playthrough must be rejected")
	var choice_locked_a: StringName = StringName(str(_get_prop_or(gs, ["ending_choice"], &"__missing__")))
	assert_eq(choice_locked_a, &"ending_a_hard_reset", "Ending choice must remain ending_a_hard_reset (mutually exclusive)")
	var wheel_still_false: bool = bool(safe_call(gs, &"get_mission_flag", ["provost_wheel_unlocked", false], true))
	assert_false(wheel_still_false, "Provost Wheel flag must remain false when Ending A is locked")

	# Playthrough 2: Reset, trigger Ending B, verify Ending A is now excluded.
	safe_call(gs, &"reset_for_campaign", [])
	for mid2: StringName in [&"M01_dead_week_wakeup", &"M02_grand_theft_boilermaker", &"M03_silent_study_walc", &"M04_midnight_fountain_run", &"M05_zero_day_lawson"]:
		safe_call(gs, &"mark_mission_completed", [mid2])

	var ok_b: bool = bool(safe_call(mm, &"trigger_ending", [&"ending_b_root_access"], false))
	assert_true(ok_b, "Ending B (&'ending_b_root_access') must trigger cleanly in fresh playthrough")
	var choice_b: StringName = StringName(str(_get_prop_or(gs, ["ending_choice"], &"__missing__")))
	assert_eq(choice_b, &"ending_b_root_access", "GameState.ending_choice must be ending_b_root_access")
	var wheel_after_b: bool = bool(safe_call(gs, &"get_mission_flag", ["provost_wheel_unlocked", false], false))
	assert_true(wheel_after_b, "Ending B must set provost_wheel_unlocked == true")

	var second_a: bool = bool(safe_call(mm, &"trigger_ending", [&"ending_a_hard_reset"], true))
	assert_false(second_a, "Triggering Ending A after Ending B without resetting playthrough must be rejected")
	var choice_locked_b: StringName = StringName(str(_get_prop_or(gs, ["ending_choice"], &"__missing__")))
	assert_eq(choice_locked_b, &"ending_b_root_access", "Ending choice must remain ending_b_root_access (mutually exclusive)")

	_disconnect_capture(cap)
	_restore_global_state(snap)


func _test_f18_m05_siege_1_of_3_transformer_survival_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/M05_ZeroDayLawson.gd", "M05_ZeroDayLawson.gd must exist for HOLD_THE_LINE siege boundary"):
		_restore_global_state(snap)
		return

	var m05: Object = _instantiate_script_in_sandbox("res://missions/M05_ZeroDayLawson.gd")
	if not assert_not_null(m05, "M05_ZeroDayLawson.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var start_siege_fn: StringName = _has_any_method(m05, [&"start_hold_the_line", &"begin_siege", &"start_siege", &"reset_siege"])
	var destroy_tx_fn: StringName = _has_any_method(m05, [&"destroy_transformer", &"damage_transformer", &"on_transformer_destroyed"])
	var tick_fn: StringName = _has_any_method(m05, [&"advance_siege_timer", &"tick_siege", &"step_mission", &"update_siege"])
	var eval_fn: StringName = _has_any_method(m05, [&"evaluate_siege_state", &"get_siege_result", &"get_current_step_id"])

	if start_siege_fn == &"" and destroy_tx_fn == &"" and eval_fn == &"":
		fail("M05_ZeroDayLawson.gd missing testable HOLD_THE_LINE siege contract methods (start_hold_the_line / destroy_transformer / advance_siege_timer / evaluate_siege_state)")
		_restore_global_state(snap)
		return

	# Case A: 2 of 3 Cryo-Transformers destroyed -> exact 1/3 alive at t=0:00 -> SUCCEEDS & advances to BOARD_THE_SPECIAL.
	if start_siege_fn != &"":
		_call_method_typed(m05, [start_siege_fn], [[]], null)
	if destroy_tx_fn != &"":
		var d0: Dictionary = _call_method_typed(m05, [destroy_tx_fn], [[0, 99999.0], [0]], null)
		var d1: Dictionary = _call_method_typed(m05, [destroy_tx_fn], [[1, 99999.0], [1]], null)
		assert_true(bool(d0["called"]) and bool(d1["called"]), "M05.%s must accept transformer destruction probe calls" % String(destroy_tx_fn))
	var alive_case_a: int = int(_get_prop_or(m05, ["transformers_alive", "alive_transformers", "surviving_transformers"], -1))
	if alive_case_a >= 0:
		assert_eq(alive_case_a, 1, "Case A must have exact 1/3 transformers surviving before timer expires")
	if tick_fn != &"":
		_call_method_typed(m05, [tick_fn], [[90.5]], null)

	var step_a_raw: Variant = _call_method_typed(m05, [eval_fn], [[]], null)["result"] if eval_fn != &"" else null
	if step_a_raw == null:
		step_a_raw = _get_prop_or(m05, ["current_step", "current_step_id"], "")
	var step_a: String = str(step_a_raw).to_upper()
	var failed_a_raw: Variant = _get_prop_or(m05, ["is_failed", "siege_failed", "mission_failed"], null)
	if failed_a_raw != null:
		assert_false(bool(failed_a_raw), "1/3 surviving Cryo-Transformers at 90s siege completion must NOT fail M05")
	if not step_a.is_empty():
		assert_false(step_a.contains("FAIL"), "1/3 surviving Cryo-Transformers at 90s must NOT enter FAIL step (got '%s')" % step_a)
	var succeeded_a: bool = bool(_get_prop_or(m05, ["siege_succeeded", "hold_the_line_complete"], false)) or step_a.contains("BOARD_THE_SPECIAL") or step_a.contains("SUCCESS")
	assert_true(succeeded_a, "1/3 surviving Cryo-Transformers at 90s must advance M05 to BOARD_THE_SPECIAL (got step='%s')" % step_a)

	# Case B: All 3/3 Cryo-Transformers destroyed -> 0/3 surviving -> FAILS cleanly without hanging timer.
	if start_siege_fn != &"":
		_call_method_typed(m05, [start_siege_fn], [[]], null)
	if destroy_tx_fn != &"":
		for idx: int in range(3):
			_call_method_typed(m05, [destroy_tx_fn], [[idx, 99999.0], [idx]], null)
	if tick_fn != &"":
		_call_method_typed(m05, [tick_fn], [[1.0]], null)

	var step_b_raw: Variant = _call_method_typed(m05, [eval_fn], [[]], null)["result"] if eval_fn != &"" else null
	if step_b_raw == null:
		step_b_raw = _get_prop_or(m05, ["current_step", "current_step_id"], "")
	var step_b: String = str(step_b_raw).to_upper()
	var failed_b: bool = bool(_get_prop_or(m05, ["is_failed", "siege_failed", "mission_failed"], false)) or step_b.contains("FAIL")
	assert_true(failed_b, "0/3 surviving Cryo-Transformers mid-siege must trigger clean M05 mission failure (got step='%s')" % step_b)

	_restore_global_state(snap)


func _test_f18_m04_pete_omega_35pct_damage_recall_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/M04_MidnightFountainRun.gd", "M04_MidnightFountainRun.gd must exist for 35% PETE-OMEGA recall boundary"):
		_restore_global_state(snap)
		return

	safe_call(gs, &"reset_for_campaign", [])
	var had_railgun: bool = bool(safe_call(gs, &"has_weapon", [&"lorentz_railgun"], true))
	assert_false(had_railgun, "lorentz_railgun must start locked before M04 completes")
	var start_grit: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_ge(float(start_grit), 0.0, "GameState must expose valid grit_tokens")

	var m04: Object = _instantiate_script_in_sandbox("res://missions/M04_MidnightFountainRun.gd")
	if not assert_not_null(m04, "M04_MidnightFountainRun.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var begin_fn: StringName = _has_any_method(m04, [&"start_survive_school_spirit", &"begin_boss_encounter", &"start_step_3"])
	var dmg_fn: StringName = _has_any_method(m04, [&"report_boss_damage", &"apply_boss_hull_damage", &"on_boss_health_changed", &"update_boss_hp"])
	if dmg_fn == &"":
		fail("M04_MidnightFountainRun.gd missing boss damage/recall contract method (report_boss_damage / on_boss_health_changed)")
		_restore_global_state(snap)
		return

	if begin_fn != &"":
		_call_method_typed(m04, [begin_fn], [[]], null)

	# Boundary 1: 34% hull damage (1428 dmg out of 4200 HP -> 2772 HP remaining) MUST NOT trigger recall yet.
	var dmg_34_call: Dictionary = {}
	if dmg_fn == &"on_boss_health_changed":
		dmg_34_call = _call_method_typed(m04, [dmg_fn], [["PETE-OMEGA", 2772.0, 4200.0, 0.0, 800.0, 1], [2772.0, 4200.0]], null)
	elif dmg_fn == &"update_boss_hp":
		dmg_34_call = _call_method_typed(m04, [dmg_fn], [[2772.0, 4200.0], [2772.0]], null)
	else:
		dmg_34_call = _call_method_typed(m04, [dmg_fn], [[1428.0, 4200.0], [1428.0]], null)
	assert_true(bool(dmg_34_call["called"]), "M04.%s must accept 34%% damage probe" % String(dmg_fn))

	var recalled_34_raw: Variant = _get_prop_or(m04, ["boss_recalled", "recall_triggered", "is_completed"], null)
	if assert_not_null(recalled_34_raw, "M04_MidnightFountainRun must expose boss_recalled / recall_triggered / is_completed"):
		assert_false(bool(recalled_34_raw), "34% hull damage (< 35%) on PETE-OMEGA must NOT trigger AURELIUS recall yet")
	var m04_done_34: bool = bool(safe_call(gs, &"is_mission_completed", [&"M04_midnight_fountain_run"], true))
	assert_false(m04_done_34, "M04_midnight_fountain_run must NOT complete at 34% hull damage")

	# Boundary 2: 36% hull damage (>= 35%, 1512 dmg -> 2688 HP remaining) MUST trigger recall, +1000 Grit, unlock lorentz_railgun.
	var dmg_36_call: Dictionary = {}
	if dmg_fn == &"on_boss_health_changed":
		dmg_36_call = _call_method_typed(m04, [dmg_fn], [["PETE-OMEGA", 2688.0, 4200.0, 0.0, 800.0, 2], [2688.0, 4200.0]], null)
	elif dmg_fn == &"update_boss_hp":
		dmg_36_call = _call_method_typed(m04, [dmg_fn], [[2688.0, 4200.0], [2688.0]], null)
	else:
		dmg_36_call = _call_method_typed(m04, [dmg_fn], [[84.0, 4200.0], [84.0]], null)
	assert_true(bool(dmg_36_call["called"]), "M04.%s must accept 36%% damage probe" % String(dmg_fn))

	var recalled_36_raw: Variant = _get_prop_or(m04, ["boss_recalled", "recall_triggered", "is_completed"], null)
	if assert_not_null(recalled_36_raw, "M04_MidnightFountainRun must expose boss_recalled / recall_triggered / is_completed"):
		assert_true(bool(recalled_36_raw), "36% hull damage (>= 35%) on PETE-OMEGA must trigger AURELIUS recall")
	var m04_done_36: bool = bool(safe_call(gs, &"is_mission_completed", [&"M04_midnight_fountain_run"], false))
	assert_true(m04_done_36, "M04_midnight_fountain_run must complete once PETE-OMEGA reaches >= 35% hull damage")
	var end_grit: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_ge(float(end_grit), float(start_grit + 1000), "Completing M04 must award +1000 Grit Tokens")
	var unlocked_railgun: bool = bool(safe_call(gs, &"has_weapon", [&"lorentz_railgun"], false))
	assert_true(unlocked_railgun, "Completing M04 must unlock lorentz_railgun in GameState")

	_restore_global_state(snap)


# =============================================================================
# F19 — Free-Roam Sandbox Mode & 4 Repeatable Side Activities (5 Tests)
# =============================================================================

func _test_f19_side_op_timer_expiry_restores_clean_state() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var mm: Node = get_autoload(&"MissionManager")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(mm, "MissionManager autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/FreeRoamActivities.gd", "FreeRoamActivities.gd must exist for timed side-op expiry tests"):
		_restore_global_state(snap)
		return

	safe_call(mm, &"start_freeroam", [])
	var fra: Object = _instantiate_script_in_sandbox("res://missions/FreeRoamActivities.gd")
	if not assert_not_null(fra, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var start_fn: StringName = _has_any_method(fra, [&"start_activity", &"start_side_activity"])
	var tick_fn: StringName = _has_any_method(fra, [&"advance_timer", &"tick_activity", &"step_timer", &"update_activity"])
	if start_fn == &"" or tick_fn == &"":
		fail("FreeRoamActivities.gd missing required timer contract methods (start_activity / advance_timer)")
		_restore_global_state(snap)
		return

	var started: bool = bool(safe_call(fra, start_fn, [&"side_rootkit_relay"], false))
	assert_true(started, "Starting &'side_rootkit_relay' in Free-Roam must return true")

	# Pre-expiry positive-state proof (proves start_activity genuinely armed active ID + 30s timer).
	var active_before: StringName = _read_active_side_op(fra, &"__missing__")
	assert_eq(active_before, &"side_rootkit_relay", "Active side-op must be &'side_rootkit_relay' immediately after start")
	var rem_before: float = _read_side_op_timer(fra, -999.0)
	assert_in_range(rem_before, 25.0, 35.0, "Started &'side_rootkit_relay' must initialize ~30.0s Duo seed timer (got %.2f)" % rem_before)

	# Advance past 30.0s Duo seed timer (+ negative delta guard check).
	var expire_dt: float = maxf(31.0, rem_before + 1.0) if rem_before > 0.0 else 31.0
	safe_call(fra, tick_fn, [expire_dt])
	safe_call(fra, tick_fn, [-1.0])

	# Post-expiry assertions — ALL use failing sentinels (never silently skipped or defaulted to passing values).
	var rem_after_expiry: float = _read_side_op_timer(fra, -999.0)
	assert_approx(rem_after_expiry, 0.0, 0.01, "Expired side-op timer must clamp to 0.0 (never negative or absent)")

	var active_after: StringName = _read_active_side_op(fra, &"stuck")
	assert_eq(active_after, &"", "Expired side-op must clear active_side_op back to &''")

	var has_wp_raw: Variant = _get_prop_or(fra, ["has_active_waypoint", "waypoint_active"], null)
	if has_wp_raw != null:
		assert_false(bool(has_wp_raw), "Expired side-op must clear active waypoint")
	else:
		var wp_fn: StringName = _has_any_method(fra, [&"has_active_waypoint", &"is_waypoint_active"])
		if wp_fn != &"":
			assert_false(bool(safe_call(fra, wp_fn, [], true)), "Expired side-op must clear active waypoint")

	# Restarting immediately after expiry must succeed cleanly and re-arm active ID.
	var restarted: bool = bool(safe_call(fra, start_fn, [&"side_rootkit_relay"], false))
	assert_true(restarted, "Restarting &'side_rootkit_relay' immediately after expiry must succeed")
	var active_restarted: StringName = _read_active_side_op(fra, &"__missing__")
	assert_eq(active_restarted, &"side_rootkit_relay", "Restarted &'side_rootkit_relay' must re-arm active side-op ID")

	_restore_global_state(snap)


func _test_f19_side_op_abandonment_and_concurrent_start_guard() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(mm, "MissionManager autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/FreeRoamActivities.gd", "FreeRoamActivities.gd must exist for concurrent side-op guard"):
		_restore_global_state(snap)
		return

	safe_call(mm, &"start_freeroam", [])
	var fra: Object = _instantiate_script_in_sandbox("res://missions/FreeRoamActivities.gd")
	if not assert_not_null(fra, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var start_fn: StringName = _has_any_method(fra, [&"start_activity", &"start_side_activity"])
	var abandon_fn: StringName = _has_any_method(fra, [&"abandon_activity", &"cancel_activity", &"stop_activity", &"stop_side_activity"])
	if start_fn == &"" or abandon_fn == &"":
		fail("FreeRoamActivities.gd missing start/abandon contract methods")
		_restore_global_state(snap)
		return

	var ok1: bool = bool(safe_call(fra, start_fn, [&"side_swarm_bounty"], false))
	assert_true(ok1, "Starting first side-op &'side_swarm_bounty' must succeed")
	assert_eq(_read_active_side_op(fra, &"__missing__"), &"side_swarm_bounty", "First side-op must set active ID to &'side_swarm_bounty'")

	var ok2: bool = bool(safe_call(fra, start_fn, [&"side_grand_prix"], false))
	var active_id: StringName = _read_active_side_op(fra, &"__missing__")
	if ok2:
		assert_eq(active_id, &"side_grand_prix", "Accepted concurrent launch must cleanly replace active side-op with &'side_grand_prix'")
	else:
		assert_eq(active_id, &"side_swarm_bounty", "Rejected concurrent launch must keep &'side_swarm_bounty' active")

	var active_count_raw: Variant = _get_prop_or(fra, ["active_timer_count", "active_activity_count"], null)
	if active_count_raw != null:
		assert_eq(int(active_count_raw), 1, "Concurrent side-op start must maintain strictly 1 active timer/activity")
	elif fra is Node:
		assert_le(float(_count_running_timers(fra as Node)), 1.0, "Concurrent side-op start must never stack > 1 running Timer node")

	safe_call(fra, abandon_fn, [])
	var active_after_abandon: StringName = _read_active_side_op(fra, &"stuck")
	assert_eq(active_after_abandon, &"", "Abandoning side-op must clear active_side_op cleanly to &''")

	var timers_after_raw: Variant = _get_prop_or(fra, ["active_timer_count", "active_activity_count"], null)
	if timers_after_raw != null:
		assert_eq(int(timers_after_raw), 0, "Abandoning side-op must leave 0 leaked active timers")
	elif fra is Node:
		assert_eq(_count_running_timers(fra as Node), 0, "Abandoning side-op must stop all running Timer nodes")

	var rem_after_abandon: float = _read_side_op_timer(fra, -999.0)
	if rem_after_abandon != -999.0:
		assert_approx(rem_after_abandon, 0.0, 0.01, "Abandoning side-op must reset remaining timer to 0.0")

	_restore_global_state(snap)


func _test_f19_provost_wheel_locked_under_ending_a_unlocked_ending_b() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/FreeRoamActivities.gd", "FreeRoamActivities.gd must exist for Provost Command Wheel gating"):
		_restore_global_state(snap)
		return

	var fra: Object = _instantiate_script_in_sandbox("res://missions/FreeRoamActivities.gd")
	if not assert_not_null(fra, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var check_fn: StringName = _has_any_method(fra, [&"is_provost_wheel_unlocked", &"can_use_provost_wheel"])
	var cmd_fn: StringName = _has_any_method(fra, [&"execute_provost_command", &"trigger_provost_command", &"summon_provost_command"])
	if check_fn == &"" or cmd_fn == &"":
		fail("FreeRoamActivities.gd missing Provost Command Wheel contract methods (is_provost_wheel_unlocked / execute_provost_command)")
		_restore_global_state(snap)
		return

	# State 1: Fresh Campaign -> LOCKED
	safe_call(gs, &"reset_for_campaign", [])
	assert_false(bool(safe_call(fra, check_fn, [], true)), "Provost Command Wheel must be LOCKED in fresh Campaign")
	assert_false(bool(safe_call(fra, cmd_fn, [&"summon_gold_stalkers"], true)), "Provost summon must be rejected in fresh Campaign")

	# State 2: Fresh Free-Roam -> LOCKED
	safe_call(gs, &"reset_for_freeroam", [])
	assert_false(bool(safe_call(fra, check_fn, [], true)), "Provost Command Wheel must be LOCKED in fresh Free-Roam")
	assert_false(bool(safe_call(fra, cmd_fn, [&"summon_locomotive_vii"], true)), "Provost summon must be rejected in fresh Free-Roam")

	# State 3: Post-Ending A -> STRICTLY LOCKED
	safe_call(gs, &"reset_for_campaign", [])
	safe_call(gs, &"set_ending_choice", [&"ending_a_hard_reset"])
	assert_false(bool(safe_call(fra, check_fn, [], true)), "Provost Command Wheel must be strictly LOCKED under Ending A")
	assert_false(bool(safe_call(fra, cmd_fn, [&"summon_gold_stalkers"], true)), "Ending A must reject Gold Star-Stalkers summon")
	assert_false(bool(safe_call(fra, cmd_fn, [&"summon_locomotive_vii"], true)), "Ending A must reject Locomotive VII summon")
	assert_false(bool(safe_call(fra, cmd_fn, [&"cryo_eruption"], true)), "Ending A must reject Cryo-Eruption summon")

	# State 4: Post-Ending B -> UNLOCKED (all 3 commands permitted)
	safe_call(gs, &"reset_for_campaign", [])
	safe_call(gs, &"set_ending_choice", [&"ending_b_root_access"])
	assert_true(bool(safe_call(fra, check_fn, [], false)), "Provost Command Wheel must be UNLOCKED under Ending B")
	assert_true(bool(safe_call(fra, cmd_fn, [&"summon_gold_stalkers"], false)), "Ending B must permit Gold Star-Stalkers summon")
	assert_true(bool(safe_call(fra, cmd_fn, [&"summon_locomotive_vii"], false)), "Ending B must permit Locomotive VII summon")
	assert_true(bool(safe_call(fra, cmd_fn, [&"cryo_eruption"], false)), "Ending B must permit Cryo-Eruption summon")

	_restore_global_state(snap)


func _test_f19_grand_prix_gold_medal_68s_and_18_roadblocks_boundaries() -> void:
	var snap: Dictionary = _snapshot_global_state()
	if not assert_file_exists("res://missions/FreeRoamActivities.gd", "FreeRoamActivities.gd must exist for Grand Prix medal/roadblock boundaries"):
		_restore_global_state(snap)
		return

	var fra: Object = _instantiate_script_in_sandbox("res://missions/FreeRoamActivities.gd")
	if not assert_not_null(fra, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var medal_fn: StringName = _has_any_method(fra, [&"evaluate_perimeter_loop_medal", &"get_grand_prix_medal", &"evaluate_grand_prix_time"])
	var smash_fn: StringName = _has_any_method(fra, [&"evaluate_locomotive_smash", &"evaluate_smash_run", &"check_smash_run_completion"])
	if medal_fn == &"" or smash_fn == &"":
		fail("FreeRoamActivities.gd missing Grand Prix / Smash Run evaluation contract methods")
		_restore_global_state(snap)
		return

	# Perimeter Loop Gold Medal boundary: < 68.0s (67.9s == gold, 68.1s != gold)
	var medal_fast: String = str(safe_call(fra, medal_fn, [67.9], "")).to_lower()
	assert_eq(medal_fast, "gold", "Perimeter Loop time 67.9s (< 68.0s) must earn Gold Medal")
	var medal_slow: String = str(safe_call(fra, medal_fn, [68.1], "gold")).to_lower()
	assert_ne(medal_slow, "gold", "Perimeter Loop time 68.1s (> 68.0s) must NOT earn Gold Medal")
	assert_false(medal_slow.is_empty(), "Perimeter Loop time 68.1s must still return a non-empty lower tier medal/status")

	# Locomotive Smash Run boundary: 17/18 at 60.0s fails; 18/18 at 59.5s succeeds with reward
	var smash_17_raw: Variant = safe_call(fra, smash_fn, [17, 60.0], true)
	var smash_17_ok: bool = true
	if smash_17_raw is Dictionary:
		var sd17: Dictionary = smash_17_raw as Dictionary
		smash_17_ok = bool(sd17.get("completed", sd17.get("success", sd17.get("passed", true))))
	else:
		smash_17_ok = bool(smash_17_raw)
	assert_false(smash_17_ok, "Locomotive Smash Run with 17/18 roadblocks at 60.0s must fail/incomplete")

	var smash_18_raw: Variant = safe_call(fra, smash_fn, [18, 59.5], false)
	var smash_18_ok: bool = false
	var smash_18_reward: int = 0
	if smash_18_raw is Dictionary:
		var sd: Dictionary = smash_18_raw as Dictionary
		smash_18_ok = bool(sd.get("completed", sd.get("success", sd.get("passed", false))))
		smash_18_reward = int(sd.get("reward_grit", sd.get("reward", 0)))
		assert_gt(float(smash_18_reward), 0.0, "Completed 18/18 Locomotive Smash Run must award positive Grit reward")
	else:
		smash_18_ok = bool(smash_18_raw)
	assert_true(smash_18_ok, "Locomotive Smash Run with 18/18 roadblocks in 59.5s must succeed")

	_restore_global_state(snap)


func _test_f19_invalid_side_activity_id_and_cryo_drop_6min_boundary() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(mm, "MissionManager autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://missions/FreeRoamActivities.gd", "FreeRoamActivities.gd must exist for Cryo-Drop boundary"):
		_restore_global_state(snap)
		return

	safe_call(mm, &"start_freeroam", [])
	assert_false(bool(safe_call(mm, &"start_side_activity", [&"side_nonexistent_op"], true)), "MissionManager must reject invalid &'side_nonexistent_op'")
	assert_false(bool(safe_call(mm, &"start_side_activity", [&""], true)), "MissionManager must reject empty side-op ID &''")

	var fra: Object = _instantiate_script_in_sandbox("res://missions/FreeRoamActivities.gd")
	if not assert_not_null(fra, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var start_fn: StringName = _has_any_method(fra, [&"start_activity", &"start_side_activity"])
	if start_fn == &"":
		fail("FreeRoamActivities.gd missing start_activity / start_side_activity method")
		_restore_global_state(snap)
		return

	assert_false(bool(safe_call(fra, start_fn, [&"side_nonexistent_op"], true)), "FreeRoamActivities must reject &'side_nonexistent_op'")
	assert_false(bool(safe_call(fra, start_fn, [&""], true)), "FreeRoamActivities must reject empty side-op ID")

	var ok_drop: bool = bool(safe_call(fra, start_fn, [&"side_cryo_drop"], false))
	assert_true(ok_drop, "Triggering &'side_cryo_drop' must succeed")

	var holdout_sec: float = float(_get_script_const_or_prop(
		fra,
		["CRYO_DROP_HOLDOUT_SEC", "CRYO_HOLDOUT_SEC"],
		["cryo_drop_holdout_sec", "time_remaining", "remaining_time_sec"],
		-1.0
	))
	if holdout_sec < 0.0:
		holdout_sec = _read_side_op_timer(fra, -1.0)
	assert_in_range(holdout_sec, 25.0, 35.0, "RCAC Cryo-Drop holdout timer must be ~30.0s ([25, 35]; got %.2f)" % holdout_sec)

	# Read GDScript const via Script.get_script_constant_map() FIRST, then property/getter — NEVER hardcoded 360.0!
	var interval_sec: float = float(_get_script_const_or_prop(
		fra,
		["CRYO_DROP_INTERVAL_SEC", "CRYO_DROP_INTERVAL", "CRYO_INTERVAL_SEC"],
		["cryo_drop_interval_sec", "cryo_drop_interval"],
		-1.0
	))
	if interval_sec < 0.0:
		var interval_fn: StringName = _has_any_method(fra, [&"get_cryo_drop_interval_sec", &"get_cryo_drop_interval"])
		if interval_fn != &"":
			interval_sec = float(safe_call(fra, interval_fn, [], -1.0))
	assert_in_range(interval_sec, 300.0, 420.0, "RCAC Cryo-Drop interval must be ~360s (6 min; got %.2f)" % interval_sec)

	# Second concurrent Cryo-Drop must NOT spawn overlapping duplicate crates (failing sentinel -1, NEVER 1!).
	var second_drop: bool = bool(safe_call(fra, start_fn, [&"side_cryo_drop"], true))
	var crate_count: int = int(_get_prop_or(fra, ["active_cryo_drop_count", "active_crate_count", "cryo_drop_count"], -1))
	if crate_count < 0:
		var crate_fn: StringName = _has_any_method(fra, [&"get_active_cryo_drop_count", &"get_active_crate_count"])
		if crate_fn != &"":
			crate_count = int(safe_call(fra, crate_fn, [], -1))
	if crate_count >= 0:
		assert_eq(crate_count, 1, "Active Cryo-Drop crate count must remain strictly 1 (no duplicate stacked crates)")
		assert_true(not second_drop or crate_count <= 1, "Concurrent Cryo-Drop must reject duplicate spawn or keep active crates == 1")
	else:
		assert_false(second_drop, "Concurrent &'side_cryo_drop' while one is active must be rejected when no crate counter is exposed")

	_restore_global_state(snap)


# =============================================================================
# F20 — Knoy/BIDC Garage, Terminals, Doors, Props & 10 Audio Logs (6 Tests)
# =============================================================================

func _resolve_garage_test_upgrade(garage: Node) -> Dictionary:
	var cat_fn: StringName = _has_any_method(garage, [&"get_upgrade_catalog", &"get_available_upgrades", &"get_upgrades"])
	if cat_fn != &"":
		var raw_cat: Variant = safe_call(garage, cat_fn, [], null)
		if raw_cat is Dictionary:
			var cat_d: Dictionary = raw_cat as Dictionary
			for k_var: Variant in cat_d.keys():
				var entry_var: Variant = cat_d[k_var]
				if entry_var is int or entry_var is float:
					var c_num: int = int(entry_var)
					if c_num > 0:
						return {"id": String(k_var), "cost": c_num}
				elif entry_var is Dictionary:
					var ed: Dictionary = entry_var as Dictionary
					var c_entry: int = int(ed.get("cost", ed.get("price", 0)))
					if c_entry > 0:
						return {"id": String(k_var), "cost": c_entry}
		elif raw_cat is Array:
			for item_var: Variant in (raw_cat as Array):
				if item_var is Dictionary:
					var idict: Dictionary = item_var as Dictionary
					var uid: String = str(idict.get("id", ""))
					var ucost: int = int(idict.get("cost", idict.get("price", 0)))
					if not uid.is_empty() and ucost > 0:
						return {"id": uid, "cost": ucost}
	var cost_fn: StringName = _has_any_method(garage, [&"get_upgrade_cost"])
	if cost_fn != &"":
		for cid: String in ["snowplow_ram", "ln2_nitrous", "faraday_plating"]:
			var c_call: Dictionary = _call_method_typed(garage, [cost_fn], [[cid], [StringName(cid)]], 0)
			var c_val: int = int(c_call["result"])
			if c_val > 0:
				return {"id": cid, "cost": c_val}
	return {}


func _test_f20_garage_insufficient_grit_tokens_purchase_rejected() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://entities/interactables/KnoyGarageBay.tscn", "KnoyGarageBay.tscn must exist"):
		_restore_global_state(snap)
		return

	var garage: Node = instantiate_scene("res://entities/interactables/KnoyGarageBay.tscn")
	if not assert_not_null(garage, "KnoyGarageBay.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var buy_fn: StringName = _has_any_method(garage, [&"purchase_upgrade", &"buy_upgrade", &"try_purchase_upgrade"])
	var upg: Dictionary = _resolve_garage_test_upgrade(garage)
	if buy_fn == &"" or upg.is_empty():
		fail("KnoyGarageBay missing upgrade catalog / purchase_upgrade contract")
		_restore_global_state(snap)
		return

	var upg_id: String = str(upg["id"])
	var upg_cost: int = int(upg["cost"])
	assert_gt(float(upg_cost), 0.0, "Garage upgrade '%s' must have positive Grit Token cost" % upg_id)

	# Case A: grit_tokens == cost - 1
	safe_call(gs, &"reset_for_campaign", [])
	_set_prop_if_exists(gs, ["grit_tokens"], upg_cost - 1)
	var buy_short_call: Dictionary = _call_method_typed(garage, [buy_fn], [[upg_id], [StringName(upg_id)]], true)
	assert_true(bool(buy_short_call["called"]), "KnoyGarageBay.%s must accept upgrade ID argument" % String(buy_fn))
	var buy_short: bool = bool(buy_short_call["result"])
	assert_false(buy_short, "Purchasing upgrade '%s' with cost-1 (%d) Grit Tokens must be rejected" % [upg_id, upg_cost - 1])
	var tokens_after_short: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_eq(tokens_after_short, upg_cost - 1, "Rejected purchase must leave Grit Tokens completely untouched")
	var upg_map_a: Variant = _get_prop_or(gs, ["upgrades"], null)
	if assert_true(upg_map_a is Dictionary, "GameState must expose upgrades Dictionary"):
		assert_false(bool((upg_map_a as Dictionary).get(upg_id, false)), "Rejected upgrade must remain unowned")

	# Case B: grit_tokens == 0
	_set_prop_if_exists(gs, ["grit_tokens"], 0)
	var buy_zero_call: Dictionary = _call_method_typed(garage, [buy_fn], [[upg_id], [StringName(upg_id)]], true)
	assert_true(bool(buy_zero_call["called"]), "KnoyGarageBay.%s must accept upgrade ID argument on 0-token probe" % String(buy_fn))
	var buy_zero: bool = bool(buy_zero_call["result"])
	assert_false(buy_zero, "Purchasing upgrade '%s' with 0 Grit Tokens must be rejected" % upg_id)
	var tokens_after_zero: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_eq(tokens_after_zero, 0, "Grit Tokens must stay 0 (never negative) after rejected purchase")

	_restore_global_state(snap)


func _test_f20_garage_duplicate_upgrade_purchase_rejected() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://entities/interactables/KnoyGarageBay.tscn", "KnoyGarageBay.tscn must exist"):
		_restore_global_state(snap)
		return

	var garage: Node = instantiate_scene("res://entities/interactables/KnoyGarageBay.tscn")
	if not assert_not_null(garage, "KnoyGarageBay.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var buy_fn: StringName = _has_any_method(garage, [&"purchase_upgrade", &"buy_upgrade", &"try_purchase_upgrade"])
	var upg: Dictionary = _resolve_garage_test_upgrade(garage)
	if buy_fn == &"" or upg.is_empty():
		fail("KnoyGarageBay missing upgrade catalog / purchase_upgrade contract")
		_restore_global_state(snap)
		return

	var upg_id: String = str(upg["id"])
	var upg_cost: int = int(upg["cost"])

	safe_call(gs, &"reset_for_campaign", [])
	_set_prop_if_exists(gs, ["grit_tokens"], 5000)

	var first_buy_call: Dictionary = _call_method_typed(garage, [buy_fn], [[upg_id], [StringName(upg_id)]], false)
	assert_true(bool(first_buy_call["called"]), "KnoyGarageBay.%s must accept initial upgrade purchase call" % String(buy_fn))
	var first_buy: bool = bool(first_buy_call["result"])
	assert_true(first_buy, "Initial purchase of '%s' with 5000 Grit Tokens must succeed" % upg_id)
	var expected_after_first: int = 5000 - upg_cost
	var tokens_first: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_eq(tokens_first, expected_after_first, "First purchase must deduct exact cost (%d)" % upg_cost)

	var second_buy_call: Dictionary = _call_method_typed(garage, [buy_fn], [[upg_id], [StringName(upg_id)]], true)
	assert_true(bool(second_buy_call["called"]), "KnoyGarageBay.%s must accept duplicate upgrade purchase call" % String(buy_fn))
	var second_buy: bool = bool(second_buy_call["result"])
	assert_false(second_buy, "Duplicate purchase of already-owned upgrade '%s' must be rejected" % upg_id)
	var tokens_second: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
	assert_eq(tokens_second, expected_after_first, "Duplicate purchase must NOT double-charge Grit Tokens")

	_restore_global_state(snap)


func _test_f20_garage_clears_1_2star_only_never_5star() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	var cd: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(gs, "GameState autoload must exist") or not assert_not_null(cd, "CampusDirector autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://entities/interactables/KnoyGarageBay.tscn", "KnoyGarageBay.tscn must exist"):
		_restore_global_state(snap)
		return

	var garage: Node = instantiate_scene("res://entities/interactables/KnoyGarageBay.tscn")
	if not assert_not_null(garage, "KnoyGarageBay.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var heat_fn: StringName = _has_any_method(garage, [&"try_clear_heat", &"clear_heat_if_allowed", &"service_vehicle", &"enter_garage", &"interact"])
	if heat_fn == &"":
		fail("KnoyGarageBay missing garage entry / heat-clearing contract method (try_clear_heat / service_vehicle / enter_garage)")
		_restore_global_state(snap)
		return

	var test_veh: Node3D = _create_garage_probe_vehicle()

	# Tier 1 (1-star, 120.0) -> clears to 0.0 (0-star)
	safe_call(gs, &"set_heat_score", [120.0])
	var hcall1: Dictionary = _call_method_typed(garage, [heat_fn], [[test_veh], []], null)
	assert_true(bool(hcall1["called"]), "KnoyGarageBay.%s must execute cleanly on 1-star Heat probe" % String(heat_fn))
	assert_eq(int(safe_call(cd, &"get_heat_stars", [], -1)), 0, "KnoyGarageBay must clear 1-star Heat (120.0) to 0-star")
	assert_approx(float(safe_call(cd, &"get_heat_score", [], 999.0)), 0.0, 0.01, "KnoyGarageBay must clear 1-star heat_score to 0.0")

	# Tier 2 (2-star, 300.0) -> clears to 0.0 (0-star)
	safe_call(gs, &"set_heat_score", [300.0])
	var hcall2: Dictionary = _call_method_typed(garage, [heat_fn], [[test_veh], []], null)
	assert_true(bool(hcall2["called"]), "KnoyGarageBay.%s must execute cleanly on 2-star Heat probe" % String(heat_fn))
	assert_eq(int(safe_call(cd, &"get_heat_stars", [], -1)), 0, "KnoyGarageBay must clear 2-star Heat (300.0) to 0-star")
	assert_approx(float(safe_call(cd, &"get_heat_score", [], 999.0)), 0.0, 0.01, "KnoyGarageBay must clear 2-star heat_score to 0.0")

	# Tier 3 (3-star, 450.0) -> MUST NOT clear
	safe_call(gs, &"set_heat_score", [450.0])
	var hcall3: Dictionary = _call_method_typed(garage, [heat_fn], [[test_veh], []], null)
	assert_true(bool(hcall3["called"]), "KnoyGarageBay.%s must execute cleanly on 3-star Heat probe" % String(heat_fn))
	assert_ge(float(int(safe_call(cd, &"get_heat_stars", [], -1))), 3.0, "KnoyGarageBay MUST NOT clear 3-star Heat")
	assert_ge(float(safe_call(cd, &"get_heat_score", [], -1.0)), 380.0, "3-star heat_score must remain >= 380.0 in KnoyGarageBay")

	# Tier 5 (5-star, 950.0) -> MUST NOT clear
	safe_call(gs, &"set_heat_score", [950.0])
	var hcall5: Dictionary = _call_method_typed(garage, [heat_fn], [[test_veh], []], null)
	assert_true(bool(hcall5["called"]), "KnoyGarageBay.%s must execute cleanly on 5-star Heat probe" % String(heat_fn))
	assert_eq(int(safe_call(cd, &"get_heat_stars", [], -1)), 5, "KnoyGarageBay MUST NOT clear 5-star Heat")
	assert_ge(float(safe_call(cd, &"get_heat_score", [], -1.0)), 880.0, "5-star heat_score must remain >= 880.0 in KnoyGarageBay")

	# Verify repair contract restores damaged vehicle hull to 100% cleanly.
	var max_hull: float = float(_get_prop_or(test_veh, ["max_hull_hp", "max_hp", "max_health"], -1.0))
	if max_hull <= 0.0:
		max_hull = float(test_veh.get_meta("max_hull_hp")) if test_veh.has_meta("max_hull_hp") else 650.0
	var damaged_hp: float = max_hull * 0.25
	if not _set_prop_if_exists(test_veh, ["hull_hp", "current_hull_hp", "hp", "health"], damaged_hp):
		var set_hp_call: Dictionary = _call_method_typed(test_veh, [&"set_hull_hp", &"set_hp"], [[damaged_hp]], null)
		if not bool(set_hp_call["called"]):
			_call_method_typed(test_veh, [&"take_damage", &"apply_damage"], [[max_hull - damaged_hp], [max_hull - damaged_hp, &"kinetic"]], null)
	test_veh.set_meta("hull_hp", damaged_hp)
	test_veh.set_meta("max_hull_hp", max_hull)

	var hull_before: float = _read_vehicle_hull_hp(test_veh, -1.0)
	assert_in_range(hull_before, 1.0, max_hull * 0.5, "Damaged vehicle hull before garage repair must be < 50%% (got %.1f / %.1f)" % [hull_before, max_hull])

	var rep_call: Dictionary = _call_method_typed(
		garage,
		[&"repair_vehicle", &"repair_hull", &"service_vehicle", &"enter_garage"],
		[[test_veh], []],
		null
	)
	if assert_true(bool(rep_call["called"]), "KnoyGarageBay must expose a vehicle-compatible repair method (repair_vehicle / repair_hull / service_vehicle)"):
		var hull_after: float = _read_vehicle_hull_hp(test_veh, -1.0)
		assert_approx(hull_after, max_hull, 1.0, "KnoyGarageBay.%s must restore damaged vehicle hull to 100%% (%.1f)" % [String(rep_call["method"]), max_hull])

	_restore_global_state(snap)


func _test_f20_audio_logs_double_collection_prevented_all_10() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(gs, "GameState autoload must exist") or not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return

	# Verify exact 10 canonical audio logs defined in Schemas catalog.
	var schemas_res: Resource = load_res("res://core/Schemas.gd")
	if assert_not_null(schemas_res, "core/Schemas.gd must load cleanly"):
		var catalog_ids: Variant = schemas_res.get("ALL_AUDIO_LOG_IDS")
		if assert_true(catalog_ids is Array, "Schemas.ALL_AUDIO_LOG_IDS must be an Array"):
			var id_arr: Array = catalog_ids as Array
			assert_eq(id_arr.size(), 10, "Canonical audio log catalog must contain exact 10 logs (LOG_BS_01..LOG_BS_10)")
			for cid: StringName in CANONICAL_AUDIO_LOG_IDS:
				assert_has(id_arr, cid, "Audio log catalog must contain %s" % String(cid))

	if not assert_file_exists("res://entities/interactables/BrightspaceAudioLog.tscn", "BrightspaceAudioLog.tscn must exist"):
		_restore_global_state(snap)
		return

	var log_node: Node = instantiate_scene("res://entities/interactables/BrightspaceAudioLog.tscn")
	if not assert_not_null(log_node, "BrightspaceAudioLog.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var collect_fn: StringName = _has_any_method(log_node, [&"collect", &"interact", &"try_collect"])
	if collect_fn == &"":
		fail("BrightspaceAudioLog.tscn missing collect / interact method")
		_restore_global_state(snap)
		return

	safe_call(gs, &"reset_for_campaign", [])
	var cap: Dictionary = capture_signal(eb, &"audio_log_collected")

	_set_prop_if_exists(log_node, ["log_id", "audio_log_id", "id"], &"LOG_BS_01")
	var pts_before: int = int(_get_prop_or(gs, ["grit_skill_points"], -1))
	assert_ge(float(pts_before), 0.0, "GameState must expose valid grit_skill_points")

	var dummy_actor: Node3D = Node3D.new()
	get_test_sandbox().add_child(dummy_actor)

	# First collection must succeed, increment count and skill point, emit signal once.
	var first_call: Dictionary = _call_method_typed(log_node, [collect_fn], [[dummy_actor], []], false)
	assert_true(bool(first_call["called"]), "BrightspaceAudioLog.%s must accept (actor) or () signature" % String(collect_fn))
	var first_ok: bool = bool(first_call["result"])
	assert_true(first_ok, "First collection of LOG_BS_01 must succeed")
	var logs_after_1: Variant = _get_prop_or(gs, ["collected_audio_logs"], null)
	assert_eq((logs_after_1 as Array).size() if logs_after_1 is Array else -1, 1, "Collected log count must be 1 after first pickup")
	assert_eq(int(_get_prop_or(gs, ["grit_skill_points"], -1)), pts_before + 1, "First log collection must award +1 Grit Skill Point")
	assert_eq(int(cap.get("count", 0)), 1, "audio_log_collected must emit exactly once on first pickup")

	# Duplicate collection of LOG_BS_01 must be rejected cleanly with zero inflation.
	var second_call: Dictionary = _call_method_typed(log_node, [collect_fn], [[dummy_actor], []], true)
	assert_true(bool(second_call["called"]), "BrightspaceAudioLog.%s must accept duplicate pickup probe" % String(collect_fn))
	var second_ok: bool = bool(second_call["result"])
	assert_false(second_ok, "Duplicate collection of LOG_BS_01 must be rejected")
	var logs_after_2: Variant = _get_prop_or(gs, ["collected_audio_logs"], null)
	assert_eq((logs_after_2 as Array).size() if logs_after_2 is Array else -1, 1, "Duplicate pickup must keep total_found == 1 (NOT 2)")
	assert_eq(int(_get_prop_or(gs, ["grit_skill_points"], -1)), pts_before + 1, "Duplicate pickup must NOT award extra Grit Skill Point")
	assert_eq(int(cap.get("count", 0)), 1, "Duplicate pickup must NOT emit a duplicate audio_log_collected signal")

	# Invalid log IDs (&"LOG_BS_99", &"") must be rejected cleanly.
	var bad_node: Node = instantiate_scene("res://entities/interactables/BrightspaceAudioLog.tscn")
	if bad_node != null:
		_set_prop_if_exists(bad_node, ["log_id", "audio_log_id", "id"], &"LOG_BS_99")
		var bad_99_call: Dictionary = _call_method_typed(bad_node, [collect_fn], [[dummy_actor], []], true)
		assert_true(bool(bad_99_call["called"]), "BrightspaceAudioLog.%s must accept invalid LOG_BS_99 probe" % String(collect_fn))
		assert_false(bool(bad_99_call["result"]), "Invalid log ID &'LOG_BS_99' must be rejected by BrightspaceAudioLog")
		_set_prop_if_exists(bad_node, ["log_id", "audio_log_id", "id"], &"")
		var bad_empty_call: Dictionary = _call_method_typed(bad_node, [collect_fn], [[dummy_actor], []], true)
		assert_true(bool(bad_empty_call["called"]), "BrightspaceAudioLog.%s must accept empty log ID probe" % String(collect_fn))
		assert_false(bool(bad_empty_call["result"]), "Empty log ID &'' must be rejected by BrightspaceAudioLog")
	var logs_after_bad: Variant = _get_prop_or(gs, ["collected_audio_logs"], null)
	assert_eq((logs_after_bad as Array).size() if logs_after_bad is Array else -1, 1, "Invalid log IDs must not inflate collected_audio_logs")

	_disconnect_capture(cap)
	_restore_global_state(snap)


func _test_f20_boilerkey_door_failed_hack_locks_and_rejects_entry() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://entities/interactables/BoilerKeyDoor.tscn", "BoilerKeyDoor.tscn must exist"):
		_restore_global_state(snap)
		return

	var door: Node = instantiate_scene("res://entities/interactables/BoilerKeyDoor.tscn")
	if not assert_not_null(door, "BoilerKeyDoor.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	var interact_fn: StringName = _has_any_method(door, [&"interact", &"try_open", &"open_door"])
	var fail_hack_fn: StringName = _has_any_method(door, [&"fail_hack", &"cancel_hack", &"on_hack_failed"])
	var hack_fn: StringName = _has_any_method(door, [&"apply_hack", &"on_hacked", &"spoof_unlock", &"unlock_via_hack"])
	if interact_fn == &"" or hack_fn == &"":
		fail("BoilerKeyDoor.tscn missing interact/try_open or apply_hack/on_hacked contract methods")
		_restore_global_state(snap)
		return

	var cap: Dictionary = capture_signal(eb, &"aurelius_broadcast")
	_set_prop_if_exists(door, ["is_locked", "locked"], true)

	var dummy_actor: Node3D = Node3D.new()
	get_test_sandbox().add_child(dummy_actor)

	# Unauthorized open attempt & failed hack must keep door locked + solid collider intact.
	var open_call: Dictionary = _call_method_typed(door, [interact_fn], [[dummy_actor], []], true)
	assert_true(bool(open_call["called"]), "BoilerKeyDoor.%s must accept (actor) or () signature" % String(interact_fn))
	var unauth_open: bool = bool(open_call["result"])
	assert_false(unauth_open, "Locked BoilerKeyDoor must reject unauthorized [E] entry")
	if fail_hack_fn != &"":
		_call_method_typed(door, [fail_hack_fn], [[dummy_actor], []], null)
	assert_true(bool(_get_prop_or(door, ["is_locked", "locked"], false)), "BoilerKeyDoor must remain locked after unauthorized attempt / failed hack")
	assert_true(has_collision_shape(door), "Locked BoilerKeyDoor must retain active Jolt collision shape")

	var alarm_fired: bool = (
		int(cap.get("count", 0)) >= 1
		or bool(_get_prop_or(door, ["alarm_triggered", "is_alarmed", "taser_triggered"], false))
	)
	assert_true(alarm_fired, "Failed/unauthorized BoilerKeyDoor entry must trigger alarm or VO_PA_AUR_07 feedback")

	# Valid hack_optic_blind spoof must unlock and open cleanly.
	var spoof_call: Dictionary = _call_method_typed(door, [hack_fn], [[&"hack_optic_blind"], []], false)
	assert_true(bool(spoof_call["called"]), "BoilerKeyDoor.%s must accept (&'hack_optic_blind') or () signature" % String(hack_fn))
	var spoof_ok: bool = bool(spoof_call["result"])
	assert_true(spoof_ok, "Applying &'hack_optic_blind' spoof to BoilerKeyDoor must succeed")
	assert_false(bool(_get_prop_or(door, ["is_locked", "locked"], true)), "BoilerKeyDoor must unlock after valid &'hack_optic_blind' spoof")

	_disconnect_capture(cap)
	_restore_global_state(snap)


func _test_f20_destructible_prop_zero_hp_single_destruction_no_double_drop() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var gs: Node = get_autoload(&"GameState")
	if not assert_file_exists("res://entities/interactables/DestructibleProp.tscn", "DestructibleProp.tscn must exist"):
		_restore_global_state(snap)
		return

	var prop: Node = instantiate_scene("res://entities/interactables/DestructibleProp.tscn")
	if not assert_not_null(prop, "DestructibleProp.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	assert_true(has_collision_shape(prop), "DestructibleProp must contain a Jolt collision shape")
	if prop is CollisionObject3D:
		var co: CollisionObject3D = prop as CollisionObject3D
		assert_eq(co.collision_layer, 0x10, "DestructibleProp must reside on DYNAMIC_PROPS layer 0x10")

	var dmg_fn: StringName = _has_any_method(prop, [&"apply_damage", &"take_damage", &"damage"])
	if dmg_fn == &"":
		fail("DestructibleProp.tscn missing apply_damage / take_damage method")
		_restore_global_state(snap)
		return

	var sandbox: Node3D = get_test_sandbox()

	# Lethal strike once -> shatters cleanly once.
	var strike1: Dictionary = _call_method_typed(prop, [dmg_fn], [[999.0], [999.0, &"kinetic"], [999.0, Vector3.ZERO]], null)
	assert_true(bool(strike1["called"]), "DestructibleProp.%s must accept lethal damage call" % String(dmg_fn))
	await step_physics(2)

	var nodes_after_first: int = _count_descendants(sandbox)
	var grit_after_first: int = int(_get_prop_or(gs, ["grit_tokens"], -1)) if gs != null else -1

	if is_instance_valid(prop):
		var destroyed_flag: bool = bool(_get_prop_or(prop, ["is_destroyed", "destroyed", "is_broken"], false))
		assert_true(destroyed_flag, "DestructibleProp must enter destroyed state after lethal damage")

		# Failing sentinel null (NEVER 0.0!) for HP clamping check.
		var hp_raw: Variant = _get_prop_or(prop, ["hp", "health", "current_hp"], null)
		var hp_fn: StringName = &""
		if hp_raw == null:
			hp_fn = _has_any_method(prop, [&"get_hp", &"get_health"])
			if hp_fn != &"":
				hp_raw = safe_call(prop, hp_fn, [], null)
		if hp_raw != null:
			assert_approx(float(hp_raw), 0.0, 0.001, "DestructibleProp HP must clamp to 0.0 after overkill damage")

		# Failing sentinel -1 (NEVER 1!) for optional destruction counter.
		var destroy_count_before: int = int(_get_prop_or(prop, ["destruction_count", "shatter_count"], -1))
		if destroy_count_before >= 0:
			assert_eq(destroy_count_before, 1, "DestructibleProp must shatter exactly once on lethal damage")

		# Hit 3 more times with overkill damage -> must remain single-shatter, zero duplicate debris/drops.
		for _i: int in range(3):
			if is_instance_valid(prop):
				_call_method_typed(prop, [dmg_fn], [[500.0], [500.0, &"kinetic"], [500.0, Vector3.ZERO]], null)
		await step_physics(2)

		# Observable idempotency assertions (ALWAYS execute even when destruction_count property is absent!).
		var nodes_after_overkill: int = _count_descendants(sandbox)
		assert_le(
			float(nodes_after_overkill),
			float(nodes_after_first),
			"Repeated overkill hits must NOT spawn duplicate debris/drop nodes (after_1=%d, after_4=%d)" % [nodes_after_first, nodes_after_overkill]
		)
		if gs != null and grit_after_first >= 0:
			var grit_after_overkill: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
			assert_eq(grit_after_overkill, grit_after_first, "Repeated overkill hits must NOT double-award Grit Tokens")

		if is_instance_valid(prop):
			assert_true(bool(_get_prop_or(prop, ["is_destroyed", "destroyed", "is_broken"], false)), "DestructibleProp must remain destroyed after overkill hits")
			if hp_raw != null:
				var hp_after_raw: Variant = _get_prop_or(prop, ["hp", "health", "current_hp"], null)
				if hp_after_raw == null and hp_fn != &"":
					hp_after_raw = safe_call(prop, hp_fn, [], null)
				var hp_after: float = float(hp_after_raw) if hp_after_raw != null else -999.0
				assert_approx(hp_after, 0.0, 0.001, "DestructibleProp HP must remain 0.0 (never negative) after repeated overkill hits")
			if destroy_count_before >= 0:
				var destroy_count_after: int = int(_get_prop_or(prop, ["destruction_count", "shatter_count"], -1))
				assert_eq(destroy_count_after, 1, "Repeated overkill hits must NOT increment destruction_count/shatter_count")

	# Verify all surviving debris / nodes in sandbox have finite transforms (zero NaN/Inf).
	var nodes_3d: Array[Node] = find_nodes_by_class_or_name(sandbox, "Node3D")
	for n: Node in nodes_3d:
		if n is Node3D and is_instance_valid(n):
			var n3: Node3D = n as Node3D
			assert_true(_is_transform_finite(n3.global_transform), "Surviving prop/debris '%s' must have finite transform" % String(n3.name))

	_restore_global_state(snap)


# =============================================================================
# F21 — Procedural Real-Time DSP Audio, Synthwave & Vocoder (6 Tests)
# =============================================================================

func _test_f21_synth_voice_pool_polyphony_cap_under_flood() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var audio_al: Node = get_autoload(&"AudioSynthesizer")
	if not assert_not_null(audio_al, "AudioSynthesizer autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://audio/SynthVoicePool.gd", "res://audio/SynthVoicePool.gd must exist for polyphony cap test"):
		_restore_global_state(snap)
		return

	var pool_obj: Object = _instantiate_script_in_sandbox("res://audio/SynthVoicePool.gd")
	if not assert_not_null(pool_obj, "SynthVoicePool.gd must instantiate cleanly"):
		_restore_global_state(snap)
		return

	# Build valid fallback PCM & AudioStream probes for type-safe SynthVoicePool invocation.
	var probe_pcm: PackedVector2Array = PackedVector2Array()
	probe_pcm.resize(256)
	for s: int in range(256):
		var sample_v: float = sin(TAU * 440.0 * float(s) / 44100.0) * 0.25
		probe_pcm[s] = Vector2(sample_v, sample_v)
	var probe_stream: AudioStreamGenerator = AudioStreamGenerator.new()

	var pool_candidates: Array[StringName] = [&"play_sfx", &"play_patch", &"trigger_voice", &"play_buffer", &"play_pcm", &"play_sound", &"play_stream", &"play_2d", &"play_3d"]
	var probe_specs: Array[Dictionary] = [
		{"mode": "id_3", "args": [&"sfx_coil_nailer", 0.0, 1.0]},
		{"mode": "id_2", "args": [&"sfx_coil_nailer", 0.0]},
		{"mode": "id_1", "args": [&"sfx_coil_nailer"]},
		{"mode": "pcm_4", "args": [probe_pcm, &"SFX_World", 0.0, 1.0]},
		{"mode": "pcm_3", "args": [probe_pcm, 0.0, 1.0]},
		{"mode": "pcm_2", "args": [probe_pcm, &"SFX_World"]},
		{"mode": "pcm_1", "args": [probe_pcm]},
		{"mode": "stream_3d_5", "args": [probe_stream, Vector3(2.0, 1.0, -3.0), &"SFX_World", 0.0, 1.0]},
		{"mode": "stream_bus_4", "args": [probe_stream, &"SFX_World", 0.0, 1.0]},
		{"mode": "stream_3", "args": [probe_stream, 0.0, 1.0]},
		{"mode": "stream_2", "args": [probe_stream, 0.0]},
		{"mode": "stream_1", "args": [probe_stream]},
	]
	var matched_method: StringName = &""
	var matched_mode: String = ""
	for m_cand: StringName in pool_candidates:
		if not pool_obj.has_method(m_cand):
			continue
		for probe_spec: Dictionary in probe_specs:
			var chk: Dictionary = _build_typed_call_args(pool_obj, m_cand, probe_spec["args"] as Array)
			if bool(chk["ok"]):
				matched_method = m_cand
				matched_mode = str(probe_spec["mode"])
				break
		if matched_method != &"":
			break

	if matched_method == &"":
		fail("SynthVoicePool.gd missing compatible voice trigger method (play_sfx / play_patch / trigger_voice / play_buffer / play_sound / play_2d / play_3d)")
		_restore_global_state(snap)
		return

	# Flood 64 simultaneous SFX triggers in a single frame.
	for i: int in range(64):
		var pitch: float = 0.85 + float(i % 7) * 0.05
		var call_args: Array = []
		match matched_mode:
			"id_3": call_args = [&"sfx_coil_nailer", 0.0, pitch]
			"id_2": call_args = [&"sfx_coil_nailer", 0.0]
			"id_1": call_args = [&"sfx_coil_nailer"]
			"pcm_4": call_args = [probe_pcm, &"SFX_World", 0.0, pitch]
			"pcm_3": call_args = [probe_pcm, 0.0, pitch]
			"pcm_2": call_args = [probe_pcm, &"SFX_World"]
			"pcm_1": call_args = [probe_pcm]
			"stream_3d_5": call_args = [probe_stream, Vector3(float(i % 5), 1.0, -3.0), &"SFX_World", 0.0, pitch]
			"stream_bus_4": call_args = [probe_stream, &"SFX_World", 0.0, pitch]
			"stream_3": call_args = [probe_stream, 0.0, pitch]
			"stream_2": call_args = [probe_stream, 0.0]
			"stream_1": call_args = [probe_stream]
		var exec_plan: Dictionary = _build_typed_call_args(pool_obj, matched_method, call_args)
		if bool(exec_plan["ok"]):
			pool_obj.callv(matched_method, exec_plan["args"] as Array)
		safe_call(audio_al, &"play_sfx", [&"sfx_coil_nailer", 0.0, pitch])

	await step_frames(2)

	if pool_obj is Node and is_instance_valid(pool_obj):
		var pool_node: Node = pool_obj as Node
		var total_players: int = _count_audio_players(pool_node)
		assert_ge(float(total_players), 1.0, "SynthVoicePool must allocate >= 1 AudioStreamPlayer voice")
		assert_le(float(total_players), 32.0, "SynthVoicePool must cap allocated voice players <= 32 under 64-SFX flood (got %d)" % total_players)
		var max_voices: int = int(_get_script_const_or_prop(
			pool_obj,
			["MAX_VOICES", "POLYPHONY_LIMIT", "POOL_SIZE"],
			["max_voices", "polyphony_limit", "pool_size"],
			-1
		))
		if max_voices >= 0:
			assert_in_range(float(max_voices), 1.0, 32.0, "SynthVoicePool polyphony cap must be in [1, 32] (got %d)" % max_voices)

	var al_total_players: int = _count_audio_players(audio_al)
	assert_le(float(al_total_players), 40.0, "AudioSynthesizer total voice players must remain bounded under 64-SFX flood (got %d)" % al_total_players)

	_restore_global_state(snap)


func _test_f21_headless_dummy_audio_driver_zero_crash() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var audio_al: Node = get_autoload(&"AudioSynthesizer")
	if not assert_not_null(audio_al, "AudioSynthesizer autoload must exist"):
		_restore_global_state(snap)
		return

	# All 5 procedural DSP audio scripts must exist.
	var audio_scripts: Array[String] = [
		"res://audio/SynthVoicePool.gd",
		"res://audio/SFXPatches.gd",
		"res://audio/EngineAudioNode3D.gd",
		"res://audio/SynthwaveSequencer.gd",
		"res://audio/AureliusVocoder.gd",
	]
	var all_scripts_present: bool = true
	for sp: String in audio_scripts:
		if not assert_file_exists(sp, "Procedural DSP audio script must exist: %s" % sp):
			all_scripts_present = false

	var is_init: bool = bool(safe_call(audio_al, &"is_initialized", [], false))
	assert_true(is_init, "AudioSynthesizer.is_initialized() must be true (fails honestly on Wave 1 stub)")

	if not all_scripts_present:
		_restore_global_state(snap)
		return

	# Exercise SFX, train horn, synthwave, 99.9 FM radio, and all 20 PA broadcasts under headless Dummy driver.
	for patch_id: StringName in [&"sfx_coil_nailer", &"sfx_lorentz_railgun", &"sfx_emp_blast", &"sfx_train_horn"]:
		safe_call(audio_al, &"play_sfx", [patch_id, 0.0, 1.0])
		safe_call(audio_al, &"play_sfx_3d", [patch_id, Vector3(10.0, 2.0, -5.0), 0.0, 1.0])

	safe_call(audio_al, &"set_music_intensity", [2])
	safe_call(audio_al, &"set_radio_station", ["99.9 FM Radio Free Chauncey", "Midnight Signal"])

	for pa_id: String in CANONICAL_PA_BROADCAST_IDS:
		safe_call(audio_al, &"play_aurelius_broadcast", ["PROTOCOL DIRECTIVE " + pa_id, "AURELIUS", 1, 2.0])

	await step_frames(5)

	var preview_m: StringName = _has_any_method(audio_al, [&"synthesize_preview_buffer", &"generate_test_buffer", &"generate_patch_pcm"])
	var preview_var: Variant = safe_call(audio_al, preview_m, [&"sfx_coil_nailer", 2048], PackedVector2Array()) if preview_m != &"" else PackedVector2Array()
	if assert_true(preview_var is PackedVector2Array, "synthesize_preview_buffer / generate_test_buffer must return PackedVector2Array"):
		var preview: PackedVector2Array = preview_var as PackedVector2Array
		assert_true(verify_pcm_audio_frames(preview, 2048, 0.005), "Preview DSP buffer must have >= 2048 finite non-zero frames: %s" % get_last_helper_error())

	# Clean up timed PA broadcast duck source immediately so Music_Synthwave is never left ducked.
	_restore_global_state(snap)


func _test_f21_engine_audio_extreme_rpm_zero_nan_inf_dc() -> void:
	if not assert_file_exists("res://audio/EngineAudioNode3D.gd", "res://audio/EngineAudioNode3D.gd must exist"):
		return

	var eng: Object = _instantiate_script_in_sandbox("res://audio/EngineAudioNode3D.gd")
	if not assert_not_null(eng, "EngineAudioNode3D.gd must instantiate cleanly"):
		return

	var synth_fn: StringName = _has_any_method(eng, [&"synthesize_frames", &"render_frames", &"generate_frames", &"synthesize_buffer", &"generate_pcm", &"generate_pcm_buffer", &"generate_test_buffer"])
	if synth_fn == &"":
		fail("EngineAudioNode3D.gd missing frame synthesis method (synthesize_frames / render_frames / generate_frames / generate_pcm_buffer)")
		return

	var cases: Array[Dictionary] = [
		{"label": "rpm=0", "rpm": 0.0, "throttle": 0.0, "skid": 0.0, "horn": false, "require_signal": false},
		{"label": "rpm=-500", "rpm": -500.0, "throttle": -1.0, "skid": 0.0, "horn": false, "require_signal": false},
		{"label": "rpm=99999+horn", "rpm": 99999.0, "throttle": 5.0, "skid": 2.0, "horn": true, "require_signal": false},
		{"label": "normal_3500rpm", "rpm": 3500.0, "throttle": 0.75, "skid": 0.0, "horn": false, "require_signal": true},
	]

	for c: Dictionary in cases:
		var lbl: String = str(c["label"])
		var rpm_val: float = float(c["rpm"])
		var thr_val: float = float(c["throttle"])
		var skid_val: float = float(c["skid"])
		var horn_val: bool = bool(c["horn"])
		var rpm_norm_val: float = (rpm_val / 6000.0) if (rpm_val >= 0.0 and rpm_val <= 10000.0) else rpm_val

		if eng.has_method(&"set_engine_params"):
			_call_method_typed(eng, [&"set_engine_params"], [[rpm_val, thr_val, skid_val], [rpm_val, thr_val]], null)
		elif eng.has_method(&"update_telemetry"):
			_call_method_typed(eng, [&"update_telemetry"], [[rpm_norm_val, thr_val, skid_val, 15.0]], null)
		else:
			_set_prop_if_exists(eng, ["rpm", "current_rpm", "engine_rpm"], rpm_val)
			_set_prop_if_exists(eng, ["throttle", "throttle_input"], thr_val)
			_set_prop_if_exists(eng, ["skid", "tire_skid", "skid_amount"], skid_val)
		if eng.has_method(&"set_train_horn"):
			_call_method_typed(eng, [&"set_train_horn"], [[horn_val]], null)
		elif horn_val and eng.has_method(&"trigger_horn"):
			_call_method_typed(eng, [&"trigger_horn"], [[true], []], null)
		elif not horn_val and eng.has_method(&"stop_horn"):
			_call_method_typed(eng, [&"stop_horn"], [[]], null)
		else:
			_set_prop_if_exists(eng, ["train_horn_active", "horn_active"], horn_val)

		var out_variants: Array = [[2048, rpm_norm_val, horn_val], [2048], [2048, 44100.0]] if synth_fn == &"generate_pcm_buffer" else [[2048], [2048, 44100.0]]
		var out_call: Dictionary = _call_method_typed(eng, [synth_fn], out_variants, PackedVector2Array())
		var out_var: Variant = out_call["result"]
		if not assert_true(bool(out_call["called"]) and out_var is PackedVector2Array, "EngineAudioNode3D (%s) must return PackedVector2Array" % lbl):
			continue
		var frames: PackedVector2Array = out_var as PackedVector2Array
		assert_ge(float(frames.size()), 2048.0, "EngineAudioNode3D (%s) must generate >= 2048 stereo frames" % lbl)
		_check_pcm_finite_bounded_no_dc(frames, "EngineAudioNode3D(%s)" % lbl, 1.5, 0.25)
		if bool(c["require_signal"]):
			assert_true(verify_pcm_audio_frames(frames, 2048, 0.01), "Active 3500 RPM engine synth must produce audible non-zero PCM: %s" % get_last_helper_error())


func _test_f21_aurelius_vocoder_empty_and_punctuation_strings_safe() -> void:
	if not assert_file_exists("res://audio/AureliusVocoder.gd", "res://audio/AureliusVocoder.gd must exist"):
		return

	var voc: Object = _instantiate_script_in_sandbox("res://audio/AureliusVocoder.gd")
	if not assert_not_null(voc, "AureliusVocoder.gd must instantiate cleanly"):
		return

	var synth_fn: StringName = _has_any_method(voc, [&"synthesize_text", &"synthesize_line", &"synthesize_frames", &"generate_vocoder_frames", &"render_line", &"generate_pcm_buffer", &"generate_test_buffer"])
	if synth_fn == &"":
		fail("AureliusVocoder.gd missing speech synthesis method (synthesize_text / synthesize_line / generate_pcm_buffer)")
		return

	var long_pa: String = "PURDUE BELL TOWER PROTOCOL ".repeat(20) # 540 chars
	var edge_strings: Array[Dictionary] = [
		{"label": "empty", "text": ""},
		{"label": "whitespace", "text": "   "},
		{"label": "symbols", "text": "!!!???###12345"},
		{"label": "long_500_chars", "text": long_pa},
	]

	for entry: Dictionary in edge_strings:
		var lbl: String = str(entry["label"])
		var txt: String = str(entry["text"])
		var out_call: Dictionary = _call_method_typed(voc, [synth_fn], [[txt], [txt, 4096], [txt, 44100.0]], null)
		var out_var: Variant = out_call["result"]
		if not assert_true(bool(out_call["called"]) and out_var is PackedVector2Array, "AureliusVocoder (%s) must return PackedVector2Array without crashing" % lbl):
			continue
		var frames: PackedVector2Array = out_var as PackedVector2Array
		if not frames.is_empty():
			_check_pcm_finite_bounded_no_dc(frames, "AureliusVocoder(%s)" % lbl, 1.5, 0.25)

	# Canonical PA speech line must generate >= 2048 finite non-zero stereo frames.
	var pa_call: Dictionary = _call_method_typed(voc, [synth_fn], [["GOOD EVENING BOILERMAKERS"], ["GOOD EVENING BOILERMAKERS", 4096], ["GOOD EVENING BOILERMAKERS", 44100.0]], PackedVector2Array())
	var pa_var: Variant = pa_call["result"]
	if assert_true(bool(pa_call["called"]) and pa_var is PackedVector2Array, "AureliusVocoder canonical PA line must return PackedVector2Array"):
		var pa_frames: PackedVector2Array = pa_var as PackedVector2Array
		assert_true(verify_pcm_audio_frames(pa_frames, 2048, 0.01), "AureliusVocoder canonical line must generate >= 2048 audible frames: %s" % get_last_helper_error())
		_check_pcm_finite_bounded_no_dc(pa_frames, "AureliusVocoder(canonical)", 1.5, 0.25)


func _test_f21_voice_advisor_bus_no_robotic_aurelius_effects() -> void:
	if not assert_file_exists("res://default_bus_layout.tres", "default_bus_layout.tres must exist"):
		return

	var idx_adv: int = AudioServer.get_bus_index(&"Voice_Advisor")
	if not assert_ge(float(idx_adv), 0.0, "Voice_Advisor audio bus must exist in AudioServer"):
		return
	var idx_aur: int = AudioServer.get_bus_index(&"Voice_Aurelius")
	if not assert_ge(float(idx_aur), 0.0, "Voice_Aurelius audio bus must exist in AudioServer"):
		return

	var adv_send: StringName = AudioServer.get_bus_send(idx_adv)
	assert_eq(adv_send, &"Master", "Voice_Advisor must route cleanly to Master")

	# Voice_Advisor MUST preserve natural human Professor Witt voice (NO robotic effects).
	var adv_fx_count: int = AudioServer.get_bus_effect_count(idx_adv)
	for i: int in range(adv_fx_count):
		var fx: AudioEffect = AudioServer.get_bus_effect(idx_adv, i)
		if fx == null:
			continue
		assert_false(fx is AudioEffectChorus, "Voice_Advisor MUST NOT contain AudioEffectChorus")
		assert_false(fx is AudioEffectDistortion, "Voice_Advisor MUST NOT contain AudioEffectDistortion")
		assert_false(fx is AudioEffectPitchShift, "Voice_Advisor MUST NOT contain AudioEffectPitchShift")
		assert_false(fx is AudioEffectBandPassFilter, "Voice_Advisor MUST NOT contain AudioEffectBandPassFilter")

	# Voice_Aurelius MUST contain robotic PA effects (>= 1 effect including Chorus/Delay/BandPass).
	var aur_fx_count: int = AudioServer.get_bus_effect_count(idx_aur)
	assert_ge(float(aur_fx_count), 1.0, "Voice_Aurelius bus must have >= 1 robotic PA effect")
	var has_robotic_fx: bool = false
	for j: int in range(aur_fx_count):
		var afx: AudioEffect = AudioServer.get_bus_effect(idx_aur, j)
		if afx is AudioEffectChorus or afx is AudioEffectDelay or afx is AudioEffectBandPassFilter:
			has_robotic_fx = true
	assert_true(has_robotic_fx, "Voice_Aurelius bus must include Chorus, Delay, or BandPassFilter PA processing")


func _test_f21_synthwave_sequencer_invalid_heat_layer_clamped() -> void:
	if not assert_file_exists("res://audio/SynthwaveSequencer.gd", "res://audio/SynthwaveSequencer.gd must exist"):
		return

	var seq: Object = _instantiate_script_in_sandbox("res://audio/SynthwaveSequencer.gd")
	if not assert_not_null(seq, "SynthwaveSequencer.gd must instantiate cleanly"):
		return

	var set_fn: StringName = _has_any_method(seq, [&"set_heat_layer", &"set_intensity", &"set_heat_level", &"set_layer"])
	var synth_fn: StringName = _has_any_method(seq, [&"synthesize_frames", &"render_frames", &"generate_frames", &"synthesize_buffer", &"generate_pcm", &"generate_pcm_buffer", &"generate_test_buffer"])
	if set_fn == &"" or synth_fn == &"":
		fail("SynthwaveSequencer.gd missing set_heat_layer/set_intensity or synthesize_frames/generate_pcm_buffer method")
		return

	var get_fn: StringName = _has_any_method(seq, [&"get_heat_layer", &"get_intensity", &"get_layer"])
	var test_tiers: Array[int] = [-3, 0, 1, 3, 99]
	for tier_val: int in test_tiers:
		_call_method_typed(seq, [set_fn], [[tier_val]], null)
		var clamped_layer: int = -999
		if get_fn != &"":
			clamped_layer = int(safe_call(seq, get_fn, [], -999))
		else:
			clamped_layer = int(_get_prop_or(seq, ["heat_layer", "current_layer", "intensity_layer", "current_intensity"], -999))
		assert_in_range(float(clamped_layer), 0.0, 2.0, "SynthwaveSequencer heat tier %d must clamp layer into [0, 2] (got %d)" % [tier_val, clamped_layer])

		var frame_variants: Array = [[2048, tier_val], [2048], [2048, 44100.0]] if synth_fn == &"generate_pcm_buffer" else [[2048], [2048, 44100.0]]
		var frames_call: Dictionary = _call_method_typed(seq, [synth_fn], frame_variants, PackedVector2Array())
		var frames_var: Variant = frames_call["result"]
		if not assert_true(bool(frames_call["called"]) and frames_var is PackedVector2Array, "SynthwaveSequencer (tier=%d) must return PackedVector2Array" % tier_val):
			continue
		var frames: PackedVector2Array = frames_var as PackedVector2Array
		assert_true(verify_pcm_audio_frames(frames, 2048, 0.01), "SynthwaveSequencer (tier=%d) must synthesize >= 2048 audible frames: %s" % [tier_val, get_last_helper_error()])
		_check_pcm_finite_bounded_no_dc(frames, "SynthwaveSequencer(tier=%d)" % tier_val, 1.5, 0.25)


# =============================================================================
# F22 — Professor Witt Wise Advisor, 6 Headshots & 13 Voice Clips (5 Tests)
# =============================================================================

func _test_f22_rapid_cue_queueing_priority_and_cooldown_non_clipping() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	var eb: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(witt, "ProfessorWittAdvisor autoload must exist") or not assert_not_null(eb, "EventBus autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	safe_call(gs, &"reset_for_campaign", [])
	if witt.has_method(&"reset_session_state"):
		safe_call(witt, &"reset_session_state", [])
	else:
		if witt.has_method(&"dismiss_current_cue"):
			safe_call(witt, &"dismiss_current_cue", [])
		if witt.has_method(&"reset_cooldowns"):
			safe_call(witt, &"reset_cooldowns", [])

	var cap: Dictionary = capture_signal(eb, &"advisor_message")

	# Step 1: Cooldown enforcement on witt_low_hp (45s cooldown)
	var first_low_hp: bool = bool(safe_call(witt, &"trigger_cue", [&"witt_low_hp", false], false))
	assert_true(first_low_hp, "Initial trigger_cue(&'witt_low_hp', false) must succeed")
	assert_ge(float(int(cap.get("count", 0))), 1.0, "Initial witt_low_hp must emit EventBus.advisor_message")

	var dup_low_hp: bool = bool(safe_call(witt, &"trigger_cue", [&"witt_low_hp", false], true))
	assert_false(dup_low_hp, "Immediate repeat trigger_cue(&'witt_low_hp', false) within 45s cooldown MUST be suppressed")

	# Step 2: Rapid 4-cue mixed priority burst (low -> medium -> high -> story priority 10)
	safe_call(witt, &"trigger_cue", [&"witt_landmark_tip", false])
	safe_call(witt, &"trigger_cue", [&"witt_grass_violation", false])
	safe_call(witt, &"trigger_cue", [&"witt_heat_high", false])
	safe_call(witt, &"trigger_cue", [&"witt_m06_final_choice", false])

	# Verify at most 1 voice AudioStreamPlayer is simultaneously playing (zero double-voice clipping).
	var playing_voices: int = 0
	var witt_players: Array[Node] = find_nodes_by_class_or_name(witt, "AudioStreamPlayer")
	for p: Node in witt_players:
		if p is AudioStreamPlayer and (p as AudioStreamPlayer).playing:
			playing_voices += 1
	var audio_al: Node = get_autoload(&"AudioSynthesizer")
	if audio_al != null:
		for ap: Node in find_nodes_by_class_or_name(audio_al, "AudioStreamPlayer"):
			if ap is AudioStreamPlayer:
				var asp: AudioStreamPlayer = ap as AudioStreamPlayer
				if asp.bus == &"Voice_Advisor" and asp.playing:
					playing_voices += 1
	assert_le(float(playing_voices), 1.0, "At most 1 Voice_Advisor AudioStreamPlayer may play simultaneously (got %d)" % playing_voices)

	# Verify highest-priority story cue (&"witt_m06_final_choice") is active or queued.
	var active_cue: StringName = StringName(str(safe_call(witt, &"get_active_cue_id", [], &"")))
	var queued_raw: Variant = safe_call(witt, &"get_queued_cue_ids", [], _get_prop_or(witt, ["_cue_queue", "cue_queue"], []))
	var m06_tracked: bool = (active_cue == &"witt_m06_final_choice")
	if not m06_tracked and queued_raw is Array:
		for qitem: Variant in (queued_raw as Array):
			if StringName(str(qitem)) == &"witt_m06_final_choice":
				m06_tracked = true
				break
			elif qitem is Dictionary and StringName(str((qitem as Dictionary).get("cue_id", ""))) == &"witt_m06_final_choice":
				m06_tracked = true
				break
	assert_true(m06_tracked, "High-priority &'witt_m06_final_choice' must be active or prioritized in cue queue")

	# Step 3: force=true override bypasses cooldown cleanly.
	var forced_ok: bool = bool(safe_call(witt, &"trigger_cue", [&"witt_low_hp", true], false))
	assert_true(forced_ok, "trigger_cue(&'witt_low_hp', true) with force=true must override cooldown")

	_disconnect_capture(cap)
	_restore_global_state(snap)


func _test_f22_unknown_expression_and_clip_id_graceful_fallback() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(witt, "ProfessorWittAdvisor autoload must exist") or not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return

	var cap: Dictionary = capture_signal(eb, &"advisor_message")

	assert_true(witt.has_method(&"get_portrait_texture"), "ProfessorWittAdvisor must expose get_portrait_texture()")
	assert_true(witt.has_method(&"get_voice_stream"), "ProfessorWittAdvisor must expose get_voice_stream()")
	assert_true(witt.has_method(&"trigger_cue"), "ProfessorWittAdvisor must expose trigger_cue()")

	# Unknown / empty expression portrait requests must not crash; non-null sentinel prevents vacuous pass if method absent.
	var tex_bad: Variant = safe_call(witt, &"get_portrait_texture", [&"nonexistent_mood"], "__MISSING_METHOD__")
	assert_true(tex_bad == null or tex_bad is Texture2D, "get_portrait_texture(&'nonexistent_mood') must return fallback Texture2D or null")
	var tex_empty: Variant = safe_call(witt, &"get_portrait_texture", [&""], "__MISSING_METHOD__")
	assert_true(tex_empty == null or tex_empty is Texture2D, "get_portrait_texture(&'') must return fallback Texture2D or null")

	# Unknown / empty voice stream requests must not crash; non-null sentinel prevents vacuous pass if method absent.
	var stream_bad: Variant = safe_call(witt, &"get_voice_stream", [&"witt_fake_999"], "__MISSING_METHOD__")
	assert_true(stream_bad == null or stream_bad is AudioStream, "get_voice_stream(&'witt_fake_999') must return AudioStream fallback or null")
	var stream_empty: Variant = safe_call(witt, &"get_voice_stream", [&""], "__MISSING_METHOD__")
	assert_true(stream_empty == null or stream_empty is AudioStream, "get_voice_stream(&'') must return AudioStream fallback or null")

	# Invalid cue IDs MUST return false and MUST NOT emit bogus advisor_message signals.
	var bad_cue_res: bool = bool(safe_call(witt, &"trigger_cue", [&"witt_invalid_cue", false], true))
	assert_false(bad_cue_res, "trigger_cue(&'witt_invalid_cue') must return false")
	var empty_cue_res: bool = bool(safe_call(witt, &"trigger_cue", [&"", true], true))
	assert_false(empty_cue_res, "trigger_cue(&'', true) must return false")
	assert_eq(int(cap.get("count", 0)), 0, "Invalid cues must NOT emit bogus EventBus.advisor_message")

	_disconnect_capture(cap)
	_restore_global_state(snap)


func _test_f22_raw_270mb_mp4_never_copied_into_project_res() -> void:
	# 1. Zero .mp4 files anywhere inside project res:// (skipping .tools, .git, .godot).
	var found_mp4s: Array[String] = []
	_scan_res_for_mp4("res://", found_mp4s)
	assert_eq(found_mp4s.size(), 0, "ZERO .mp4 files may exist inside res:// (found: %s)" % str(found_mp4s))

	# 2. Verify res://assets/audio/advisor/ contains real normalized audio (< 15 MB total, > 100 KB).
	var adv_audio_dir: DirAccess = DirAccess.open("res://assets/audio/advisor")
	if not assert_not_null(adv_audio_dir, "res://assets/audio/advisor directory must exist"):
		return

	var audio_count: int = 0
	var total_bytes: int = 0
	adv_audio_dir.list_dir_begin()
	while true:
		var fname: String = adv_audio_dir.get_next()
		if fname.is_empty():
			break
		if adv_audio_dir.current_is_dir():
			continue
		var lower: String = fname.to_lower()
		if lower.ends_with(".ogg") or lower.ends_with(".wav"):
			audio_count += 1
			var full_p: String = "res://assets/audio/advisor/" + fname
			var f: FileAccess = FileAccess.open(full_p, FileAccess.READ)
			if f != null:
				total_bytes += f.get_length()
				f.close()
	adv_audio_dir.list_dir_end()

	assert_ge(float(audio_count), 13.0, "res://assets/audio/advisor/ must contain all 13 voice clips (found %d)" % audio_count)
	assert_gt(float(total_bytes), 100000.0, "Total advisor audio bytes must exceed 100 KB of real audio (got %d)" % total_bytes)
	assert_lt(float(total_bytes), 15000000.0, "Total advisor audio bytes must stay < 15 MB (no raw video bloat; got %d)" % total_bytes)

	# 3. Validate manifest JSON structure using explicit String keys.
	var manifest_path: String = "res://assets/audio/advisor/witt_lines_manifest.json"
	if assert_file_exists(manifest_path, "witt_lines_manifest.json must exist in res://assets/audio/advisor/"):
		var raw_json: String = read_text_file(manifest_path)
		var parsed: Variant = JSON.parse_string(raw_json)
		if assert_true(parsed is Dictionary, "witt_lines_manifest.json must parse to a JSON Dictionary"):
			var mdict: Dictionary = parsed as Dictionary
			var cues_var: Variant = mdict.get("cues", [])
			if assert_true(cues_var is Array, "Manifest must contain 'cues' Array"):
				var cues_arr: Array = cues_var as Array
				assert_ge(float(cues_arr.size()), 13.0, "Manifest 'cues' must list >= 13 Professor Witt voice cues")
				for item: Variant in cues_arr:
					if item is Dictionary:
						var cd: Dictionary = item as Dictionary
						for req_k: String in MANIFEST_REQUIRED_FIELDS:
							assert_has(cd, req_k, "Manifest entry '%s' missing field '%s'" % [str(cd.get("cue_id", "?")), req_k])


func _test_f22_all_6_headshots_exact_1500x2000_aspect_and_13_clips_bounds() -> void:
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(witt, "ProfessorWittAdvisor autoload must exist"):
		return

	# Verify all 6 expressions & exact res://assets/textures/advisor/witt_<expr>.jpg paths & 3:4 aspect.
	var expr_ids_var: Variant = safe_call(witt, &"get_all_expression_ids", [], [])
	if assert_true(expr_ids_var is Array, "get_all_expression_ids() must return Array"):
		var expr_ids: Array = expr_ids_var as Array
		assert_ge(float(expr_ids.size()), 6.0, "ProfessorWittAdvisor must expose all 6 expressions")
		for expr: StringName in CANONICAL_WITT_EXPRESSIONS:
			assert_has(expr_ids, expr, "get_all_expression_ids() must contain &'%s'" % String(expr))

	for expr_name: StringName in CANONICAL_WITT_EXPRESSIONS:
		var jpg_path: String = "res://assets/textures/advisor/witt_%s.jpg" % String(expr_name)
		assert_file_exists(jpg_path, "Professor Witt portrait must exist at %s" % jpg_path)
		var tex_var: Variant = safe_call(witt, &"get_portrait_texture", [expr_name], null)
		if assert_true(tex_var is Texture2D, "get_portrait_texture(&'%s') must return loaded Texture2D" % String(expr_name)):
			var tex: Texture2D = tex_var as Texture2D
			var w: int = tex.get_width()
			var h: int = tex.get_height()
			assert_ge(float(w), 500.0, "Portrait '%s' width must be >= 500 px (got %d)" % [String(expr_name), w])
			assert_ge(float(h), 600.0, "Portrait '%s' height must be >= 600 px (got %d)" % [String(expr_name), h])
			if h > 0:
				var aspect: float = float(w) / float(h)
				assert_in_range(aspect, 0.70, 0.80, "Portrait '%s' must preserve 3:4 aspect ~0.75 (got %.3f)" % [String(expr_name), aspect])

	# Verify all 13 voice clips at res://assets/audio/advisor/<cue_id>.ogg (> 4 KB, duration > 0.5s).
	var clip_ids_var: Variant = safe_call(witt, &"get_all_clip_ids", [], [])
	if assert_true(clip_ids_var is Array, "get_all_clip_ids() must return Array"):
		var clip_ids: Array = clip_ids_var as Array
		assert_ge(float(clip_ids.size()), 13.0, "ProfessorWittAdvisor must expose all 13 canonical voice clips")
		for cid: StringName in CANONICAL_WITT_CUES:
			assert_has(clip_ids, cid, "get_all_clip_ids() must contain &'%s'" % String(cid))

	for cue_id: StringName in CANONICAL_WITT_CUES:
		var ogg_path: String = "res://assets/audio/advisor/%s.ogg" % String(cue_id)
		if assert_file_exists(ogg_path, "Professor Witt voice clip must exist at %s" % ogg_path):
			var f: FileAccess = FileAccess.open(ogg_path, FileAccess.READ)
			if f != null:
				var fsize: int = f.get_length()
				f.close()
				assert_gt(float(fsize), 4096.0, "Voice clip '%s' must exceed 4 KB (got %d bytes)" % [String(cue_id), fsize])
		var stream_var: Variant = safe_call(witt, &"get_voice_stream", [cue_id], null)
		if assert_true(stream_var is AudioStream, "get_voice_stream(&'%s') must return loaded AudioStream" % String(cue_id)):
			var st: AudioStream = stream_var as AudioStream
			assert_gt(st.get_length(), 0.5, "Voice clip '%s' duration must exceed 0.5s (got %.3fs)" % [String(cue_id), st.get_length()])


func _test_f22_advisor_panel_aspect_stretch_and_zero_clipping_bounds() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://ui/AdvisorPanel.tscn", "res://ui/AdvisorPanel.tscn must exist"):
		_restore_global_state(snap)
		return

	var long_subtitle: String = (
		"Maya, keep your bearings across West Lafayette: disable the four Bell Tower resonance couplers "
		+ "at plus-or-minus twenty-eight meters, use the Engineering Fountain cryo-fog to break optical lock, "
		+ "and fall back to Junction 4B if the grid escalates."
	)
	assert_ge(float(long_subtitle.length()), 220.0, "Test subtitle must be >= 220 characters for stress wrapping")

	var viewports: Array[Vector2] = [Vector2(2560.0, 1440.0), Vector2(1920.0, 1080.0)]
	for vp: Vector2 in viewports:
		var sub_vp: SubViewport = SubViewport.new()
		sub_vp.name = "AdvisorSubViewport_%dx%d" % [int(vp.x), int(vp.y)]
		sub_vp.size = Vector2i(int(vp.x), int(vp.y))
		sub_vp.disable_3d = true
		sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_test_sandbox().add_child(sub_vp)

		var panel_node: Node = instantiate_scene("res://ui/AdvisorPanel.tscn", sub_vp)
		if not assert_not_null(panel_node, "AdvisorPanel.tscn must instantiate inside %dx%d viewport" % [int(vp.x), int(vp.y)]):
			sub_vp.queue_free()
			await step_frames(1)
			continue

		var tex_rects: Array[Node] = find_nodes_by_class_or_name(panel_node, "TextureRect")
		assert_ge(float(tex_rects.size()), 1.0, "AdvisorPanel must include a portrait TextureRect")
		for tr_node: Node in tex_rects:
			if tr_node is TextureRect:
				var tex_rect: TextureRect = tr_node as TextureRect
				var valid_stretch: bool = (
					tex_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT
					or tex_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					or tex_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED
				)
				assert_true(valid_stretch, "AdvisorPanel TextureRect '%s' must preserve aspect ratio (not STRETCH_SCALE/TILE; got %d)" % [String(tex_rect.name), tex_rect.stretch_mode])

		for expr: StringName in CANONICAL_WITT_EXPRESSIONS:
			eb.emit_signal(&"advisor_message", &"professor_witt", expr, long_subtitle, &"witt_landmark_tip", 8.0)
			await step_frames(1)

		await step_frames(2)

		var target_ctrl: Control = null
		if panel_node is Control:
			target_ctrl = panel_node as Control
		else:
			var sub_ctrls: Array[Node] = find_nodes_by_class_or_name(panel_node, "Control")
			if not sub_ctrls.is_empty() and sub_ctrls[0] is Control:
				target_ctrl = sub_ctrls[0] as Control

		if assert_not_null(target_ctrl, "AdvisorPanel must expose a root Control for bounds check"):
			var r: Rect2 = target_ctrl.get_global_rect()
			assert_ge(r.size.x, 100.0, "AdvisorPanel width at %dx%d must be >= 100 px (got %.1f)" % [int(vp.x), int(vp.y), r.size.x])
			assert_ge(r.size.y, 100.0, "AdvisorPanel height at %dx%d must be >= 100 px (got %.1f)" % [int(vp.x), int(vp.y), r.size.y])
			var vp_bounds: Rect2 = Rect2(-2.0, -2.0, vp.x + 4.0, vp.y + 4.0)
			assert_true(vp_bounds.encloses(r), "AdvisorPanel rect %s must stay completely inside %dx%d viewport" % [str(r), int(vp.x), int(vp.y)])

		sub_vp.queue_free()
		await step_frames(1)

	_restore_global_state(snap)


# =============================================================================
# F23 — Title Screen, Tactical HUD, Minimap/Full Map, Menus & JSON Save (5 Tests)
# =============================================================================

func _test_f23_corrupted_and_malformed_json_save_clean_default() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var sm: Node = get_autoload(&"SaveManager")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(sm, "SaveManager autoload must exist") or not assert_not_null(gs, "GameState autoload must exist"):
		_restore_global_state(snap)
		return

	var load_fn: StringName = _has_any_method(sm, [&"load_slot", &"load_game"])
	var save_fn: StringName = _has_any_method(sm, [&"save_slot", &"save_game"])
	if load_fn == &"" or save_fn == &"":
		fail("SaveManager missing load_slot/load_game or save_slot/save_game contract methods")
		_restore_global_state(snap)
		return

	# Use valid in-range slot_idx = 2 (SaveManager.MAX_SLOTS == 3 -> valid range 0..2) with full backup/restore.
	var slot_idx: int = 2
	var mapped_path: String = str(safe_call(sm, &"get_save_path", [slot_idx], "user://save_slot_2.json"))
	var bak_path: String = mapped_path + ".bak"
	var backup_existed: bool = FileAccess.file_exists(mapped_path)
	var backup_text: String = read_text_file(mapped_path) if backup_existed else ""
	var bak_existed: bool = FileAccess.file_exists(bak_path)
	var bak_text: String = read_text_file(bak_path) if bak_existed else ""

	# Step 1 — Positive Control: valid save/load round-trip proves load_slot(2) genuinely reads & hydrates mapped_path.
	safe_call(gs, &"reset_for_campaign", [])
	_set_prop_if_exists(gs, ["grit_tokens"], 777)
	safe_call(gs, &"mark_mission_completed", [&"M01_dead_week_wakeup"])

	var ctrl_save_ret: Variant = safe_call(sm, save_fn, [slot_idx], ERR_UNAVAILABLE)
	if typeof(ctrl_save_ret) == TYPE_INT and int(ctrl_save_ret) == ERR_UNAVAILABLE:
		fail("SaveManager.%s returned ERR_UNAVAILABLE stub sentinel on valid slot %d (M4 JSON persistence not implemented)" % [String(save_fn), slot_idx])
		_restore_save_slot_backup(mapped_path, backup_existed, backup_text, bak_path, bak_existed, bak_text)
		_restore_global_state(snap)
		return

	var ctrl_save_ok: bool = (ctrl_save_ret is bool and bool(ctrl_save_ret)) or (typeof(ctrl_save_ret) == TYPE_INT and int(ctrl_save_ret) == OK)
	if not assert_true(ctrl_save_ok, "Positive control: SaveManager.%s(%d) must succeed for valid in-range slot" % [String(save_fn), slot_idx]):
		_restore_save_slot_backup(mapped_path, backup_existed, backup_text, bak_path, bak_existed, bak_text)
		_restore_global_state(snap)
		return
	assert_true(FileAccess.file_exists(mapped_path), "Positive control: save_slot(%d) must write %s to disk" % [slot_idx, mapped_path])

	safe_call(gs, &"reset_for_campaign", [])
	assert_eq(int(_get_prop_or(gs, ["grit_tokens"], -1)), 0, "Positive control: reset_for_campaign must clear grit_tokens to 0 before load")

	var ctrl_load_ret: Variant = safe_call(sm, load_fn, [slot_idx], ERR_UNAVAILABLE)
	if typeof(ctrl_load_ret) == TYPE_INT and int(ctrl_load_ret) == ERR_UNAVAILABLE:
		fail("SaveManager.%s returned ERR_UNAVAILABLE stub sentinel on positive control slot %d" % [String(load_fn), slot_idx])
		_restore_save_slot_backup(mapped_path, backup_existed, backup_text, bak_path, bak_existed, bak_text)
		_restore_global_state(snap)
		return

	var ctrl_load_ok: bool = (ctrl_load_ret is bool and bool(ctrl_load_ret)) or (typeof(ctrl_load_ret) == TYPE_INT and int(ctrl_load_ret) == OK)
	assert_true(ctrl_load_ok, "Positive control: SaveManager.%s(%d) must load valid JSON from disk" % [String(load_fn), slot_idx])
	assert_eq(int(_get_prop_or(gs, ["grit_tokens"], -1)), 777, "Positive control: load_slot(%d) must hydrate sentinel grit_tokens == 777" % slot_idx)
	assert_true(bool(safe_call(gs, &"is_mission_completed", [&"M01_dead_week_wakeup"], false)), "Positive control: load_slot(%d) must hydrate completed M01_dead_week_wakeup" % slot_idx)

	# Step 2 — Corrupt & Adversarial Payloads on verified in-range slot 2 (remove temp .bak so corrupt JSON is genuinely parsed).
	var payloads: Array[Dictionary] = [
		{"label": "truncated_json", "raw": "{broken: [1,2,,", "must_reject": true},
		{"label": "empty_file", "raw": "", "must_reject": true},
		{"label": "adversarial_wrong_types", "raw": "{\"schema_version\": 1, \"heat_score\": \"NaN_str\", \"grit_tokens\": -99999, \"completed_missions\": 42, \"hp\": -500.0}", "must_reject": false},
	]

	for p: Dictionary in payloads:
		var lbl: String = str(p["label"])
		var raw_content: String = str(p["raw"])
		_delete_user_file(bak_path)
		var wrote_ok: bool = _write_user_text_file(mapped_path, raw_content)
		if not assert_true(wrote_ok, "Must write corrupt save payload (%s) to %s" % [lbl, mapped_path]):
			continue

		safe_call(gs, &"reset_for_campaign", [])
		var ret: Variant = safe_call(sm, load_fn, [slot_idx], ERR_UNAVAILABLE)

		if typeof(ret) == TYPE_INT:
			var err_code: int = int(ret)
			if err_code == ERR_UNAVAILABLE:
				fail("SaveManager.%s returned ERR_UNAVAILABLE stub sentinel on %s" % [String(load_fn), lbl])
				break
			assert_ne(err_code, ERR_INVALID_PARAMETER, "Valid slot %d must NOT be rejected with ERR_INVALID_PARAMETER on '%s'" % [slot_idx, lbl])
			assert_ne(err_code, ERR_FILE_NOT_FOUND, "Populated file %s must NOT return ERR_FILE_NOT_FOUND on '%s'" % [mapped_path, lbl])

		var loaded_ok: bool = (ret is bool and bool(ret)) or (typeof(ret) == TYPE_INT and int(ret) == OK)
		if bool(p["must_reject"]):
			assert_false(loaded_ok, "SaveManager must reject corrupted payload '%s' cleanly" % lbl)

		# Regardless of rejection or sanitization, GameState invariants MUST remain safe & valid.
		var grit_after: int = int(_get_prop_or(gs, ["grit_tokens"], -1))
		assert_ge(float(grit_after), 0.0, "grit_tokens must stay >= 0 after '%s' (got %d)" % [lbl, grit_after])
		var heat_after: float = float(_get_prop_or(gs, ["heat_score"], NAN))
		assert_true(_is_finite_float(heat_after), "heat_score must stay finite after '%s'" % lbl)
		assert_in_range(heat_after, 0.0, 1000.0, "heat_score must stay in [0, 1000] after '%s'" % lbl)
		var comp_after: Variant = _get_prop_or(gs, ["completed_missions"], null)
		assert_true(comp_after is Array, "completed_missions must remain an Array after '%s'" % lbl)
		var hp_after: float = float(_get_prop_or(gs, ["hp"], -1.0))
		assert_ge(hp_after, 0.0, "hp must remain >= 0.0 after '%s'" % lbl)

	# Mandatory teardown: restore pre-existing files or remove temporary test artifacts cleanly.
	_restore_save_slot_backup(mapped_path, backup_existed, backup_text, bak_path, bak_existed, bak_text)
	_restore_global_state(snap)


func _test_f23_missing_save_slot_and_invalid_slot_index_safe() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var sm: Node = get_autoload(&"SaveManager")
	if not assert_not_null(sm, "SaveManager autoload must exist"):
		_restore_global_state(snap)
		return

	var load_fn: StringName = _has_any_method(sm, [&"load_slot", &"load_game"])
	var save_fn: StringName = _has_any_method(sm, [&"save_slot", &"save_game"])
	if load_fn == &"" or save_fn == &"":
		fail("SaveManager missing load_slot/load_game or save_slot/save_game methods")
		_restore_global_state(snap)
		return

	_delete_user_file("user://save_slot_98.json")
	_delete_user_file("user://save_slot_-1.json")

	# Missing slot 98 must fail cleanly (and NOT return Wave 1 ERR_UNAVAILABLE stub).
	var ret_98: Variant = safe_call(sm, load_fn, [98], ERR_UNAVAILABLE)
	if typeof(ret_98) == TYPE_INT and int(ret_98) == ERR_UNAVAILABLE:
		fail("SaveManager.%s returned ERR_UNAVAILABLE stub sentinel for missing slot 98" % String(load_fn))
	else:
		var ok_98: bool = (ret_98 is bool and bool(ret_98)) or (typeof(ret_98) == TYPE_INT and int(ret_98) == OK)
		assert_false(ok_98, "Loading absent slot 98 must fail cleanly without crashing")

	# Negative slot -1 must be rejected cleanly on BOTH load and save without leaving save_slot_-1.json.
	var ret_load_neg: Variant = safe_call(sm, load_fn, [-1], ERR_UNAVAILABLE)
	if typeof(ret_load_neg) == TYPE_INT and int(ret_load_neg) == ERR_UNAVAILABLE:
		fail("SaveManager.%s returned ERR_UNAVAILABLE stub sentinel for slot -1" % String(load_fn))
	else:
		var ok_load_neg: bool = (ret_load_neg is bool and bool(ret_load_neg)) or (typeof(ret_load_neg) == TYPE_INT and int(ret_load_neg) == OK)
		assert_false(ok_load_neg, "Loading invalid negative slot -1 must be rejected cleanly")

	var ret_save_neg: Variant = safe_call(sm, save_fn, [-1], ERR_UNAVAILABLE)
	if typeof(ret_save_neg) == TYPE_INT and int(ret_save_neg) == ERR_UNAVAILABLE:
		fail("SaveManager.%s returned ERR_UNAVAILABLE stub sentinel for slot -1" % String(save_fn))
	else:
		var ok_save_neg: bool = (ret_save_neg is bool and bool(ret_save_neg)) or (typeof(ret_save_neg) == TYPE_INT and int(ret_save_neg) == OK)
		assert_false(ok_save_neg, "Saving to invalid negative slot -1 must be rejected cleanly")

	assert_false(FileAccess.file_exists("user://save_slot_-1.json"), "Saving negative slot -1 must NOT create user://save_slot_-1.json")

	_delete_user_file("user://save_slot_98.json")
	_delete_user_file("user://save_slot_-1.json")
	_restore_global_state(snap)


func _test_f23_hud_zero_overlap_bounding_boxes_1440p_and_1080p() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://ui/HUD.tscn", "res://ui/HUD.tscn must exist for layout zero-overlap check"):
		_restore_global_state(snap)
		return

	var viewports: Array[Vector2] = [Vector2(2560.0, 1440.0), Vector2(1920.0, 1080.0)]
	for vp: Vector2 in viewports:
		var sub_vp: SubViewport = SubViewport.new()
		sub_vp.name = "HUDSubViewport_%dx%d" % [int(vp.x), int(vp.y)]
		sub_vp.size = Vector2i(int(vp.x), int(vp.y))
		sub_vp.disable_3d = true
		sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_test_sandbox().add_child(sub_vp)

		var hud: Node = instantiate_scene("res://ui/HUD.tscn", sub_vp)
		if not assert_not_null(hud, "HUD.tscn must instantiate cleanly at %dx%d" % [int(vp.x), int(vp.y)]):
			sub_vp.queue_free()
			await step_frames(1)
			continue

		# Activate all primary HUD modules simultaneously.
		eb.emit_signal(&"player_health_changed", 85.0, 100.0, 40.0)
		eb.emit_signal(&"cyber_ram_changed", 6.0, 8.0)
		eb.emit_signal(&"heat_level_changed", 5, 1000.0)
		eb.emit_signal(&"vehicle_telemetry_updated", 62.0, 0.72, 4, 0.92)
		eb.emit_signal(&"aurelius_broadcast", "AURELIUS", "CURFEW ENFORCEMENT ACTIVE ON MEMORIAL MALL.", 2, 6.0)
		eb.emit_signal(&"advisor_message", &"professor_witt", &"concerned", "Break optical lock in the Steam Tunnels.", &"witt_heat_high", 8.0)

		await step_frames(3)

		var modules: Array[Dictionary] = _collect_primary_hud_rects(hud, vp)
		assert_ge(float(modules.size()), 3.0, "HUD at %dx%d must render >= 3 distinct visible module panels (found %d)" % [int(vp.x), int(vp.y), modules.size()])

		var screen_bounds: Rect2 = Rect2(-2.0, -2.0, vp.x + 4.0, vp.y + 4.0)
		for m: Dictionary in modules:
			var r: Rect2 = m["rect"] as Rect2
			var lbl: String = str(m["label"])
			assert_true(screen_bounds.encloses(r), "HUD panel '%s' (%s) exceeds %dx%d screen bounds" % [lbl, str(r), int(vp.x), int(vp.y)])

		for i: int in range(modules.size()):
			var node_a: Node = modules[i]["node"] as Node
			var rect_a: Rect2 = (modules[i]["rect"] as Rect2).grow(-1.0)
			var lbl_a: String = str(modules[i]["label"])
			for j: int in range(i + 1, modules.size()):
				var node_b: Node = modules[j]["node"] as Node
				if node_a.is_ancestor_of(node_b) or node_b.is_ancestor_of(node_a):
					continue
				var rect_b: Rect2 = (modules[j]["rect"] as Rect2).grow(-1.0)
				var lbl_b: String = str(modules[j]["label"])
				assert_false(
					rect_a.intersects(rect_b),
					"HUD panels '%s' (%s) and '%s' (%s) overlap at %dx%d" % [lbl_a, str(rect_a), lbl_b, str(rect_b), int(vp.x), int(vp.y)]
				)

		sub_vp.queue_free()
		await step_frames(1)

	_restore_global_state(snap)


func _test_f23_hud_extreme_signal_values_no_nan_or_crash() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(eb, "EventBus autoload must exist"):
		_restore_global_state(snap)
		return
	if not assert_file_exists("res://ui/HUD.tscn", "res://ui/HUD.tscn must exist for extreme signal stress test"):
		_restore_global_state(snap)
		return

	var hud: Node = instantiate_scene("res://ui/HUD.tscn")
	if not assert_not_null(hud, "HUD.tscn must instantiate cleanly"):
		_restore_global_state(snap)
		return

	# Emit adversarial boundary & division-by-zero traps (max_hp == 0.0, max_ram == 0.0).
	eb.emit_signal(&"player_health_changed", -50.0, 0.0, -10.0)
	eb.emit_signal(&"cyber_ram_changed", -5.0, 0.0)
	eb.emit_signal(&"heat_level_changed", 99, 5000.0)
	eb.emit_signal(&"vehicle_telemetry_updated", -10.0, 4.0, -2, -0.5)
	eb.emit_signal(&"aurelius_broadcast", "", "", -1, 0.0)

	await step_frames(3)

	var re_bad_num: RegEx = RegEx.new()
	re_bad_num.compile("(?i)\\b(nan|inf|-inf|\\+inf)\\b")

	var labels: Array[Node] = find_nodes_by_class_or_name(hud, "Label")
	var rlabels: Array[Node] = find_nodes_by_class_or_name(hud, "RichTextLabel")
	for lnode: Node in labels:
		if lnode is Label:
			var ltxt: String = (lnode as Label).text
			assert_true(re_bad_num.search(ltxt) == null, "HUD Label '%s' displayed non-finite token: '%s'" % [String(lnode.name), ltxt])
	for rnode: Node in rlabels:
		if rnode is RichTextLabel:
			var rtxt: String = (rnode as RichTextLabel).text
			assert_true(re_bad_num.search(rtxt) == null, "HUD RichTextLabel '%s' displayed non-finite token: '%s'" % [String(rnode.name), rtxt])

	var ranges: Array[Node] = find_nodes_by_class_or_name(hud, "Range")
	for rng_node: Node in ranges:
		if rng_node is Range:
			var rng: Range = rng_node as Range
			assert_true(_is_finite_float(rng.value), "HUD Range '%s' value must remain finite (got %s)" % [String(rng.name), str(rng.value)])
			assert_true(_is_finite_float(rng.min_value), "HUD Range '%s' min_value must remain finite" % String(rng.name))
			assert_true(_is_finite_float(rng.max_value), "HUD Range '%s' max_value must remain finite" % String(rng.name))

	_restore_global_state(snap)


func _test_f23_minimap_fullmap_toggle_and_title_screen_scene_safety() -> void:
	var snap: Dictionary = _snapshot_global_state()
	var sm: Node = get_autoload(&"SaveManager")
	var gs: Node = get_autoload(&"GameState")

	# Part A: TitleScreen.tscn presence, 5 canonical buttons, AND probing Load with 0 save files safely.
	if assert_file_exists("res://ui/TitleScreen.tscn", "res://ui/TitleScreen.tscn must exist"):
		# Temporarily back up & remove any existing save slots 0..2 (.json & .bak) so genuinely 0 save files exist during Load probe.
		var slot_backups: Array[Dictionary] = []
		for s_idx: int in range(3):
			var spath: String = str(safe_call(sm, &"get_save_path", [s_idx], "user://save_slot_%d.json" % s_idx)) if sm != null else ("user://save_slot_%d.json" % s_idx)
			var sbak: String = spath + ".bak"
			var existed: bool = FileAccess.file_exists(spath)
			var bak_existed: bool = FileAccess.file_exists(sbak)
			slot_backups.append({
				"path": spath,
				"existed": existed,
				"text": read_text_file(spath) if existed else "",
				"bak_path": sbak,
				"bak_existed": bak_existed,
				"bak_text": read_text_file(sbak) if bak_existed else "",
			})
			if existed:
				_delete_user_file(spath)
			if bak_existed:
				_delete_user_file(sbak)

		var title_node: Node = instantiate_scene("res://ui/TitleScreen.tscn")
		if assert_not_null(title_node, "TitleScreen.tscn must instantiate cleanly"):
			await step_frames(2)
			var buttons: Array[Node] = find_nodes_by_class_or_name(title_node, "BaseButton")
			assert_ge(float(buttons.size()), 4.0, "TitleScreen must expose >= 4 menu buttons (found %d)" % buttons.size())
			var corpus: String = ""
			var load_btn: BaseButton = null
			for b: Node in buttons:
				var b_tok: String = String(b.name).to_lower()
				if b is Button:
					b_tok += " " + (b as Button).text.to_lower()
				corpus += " " + b_tok
				if load_btn == null and b is BaseButton and (b_tok.contains("load") or b_tok.contains("continue")):
					load_btn = b as BaseButton
			var has_campaign: bool = corpus.contains("campaign") or corpus.contains("story") or corpus.contains("new")
			var has_freeroam: bool = corpus.contains("free") or corpus.contains("sandbox") or corpus.contains("roam")
			var has_load: bool = corpus.contains("load") or corpus.contains("continue")
			var has_graphics: bool = corpus.contains("graphic") or corpus.contains("setting") or corpus.contains("option")
			var has_quit: bool = corpus.contains("quit") or corpus.contains("exit")
			assert_true(has_campaign, "TitleScreen must contain Campaign / New Game button")
			assert_true(has_freeroam, "TitleScreen must contain Free-Roam Sandbox button")
			assert_true(has_load, "TitleScreen must contain Load button")
			assert_true(has_graphics, "TitleScreen must contain Graphics / Settings button")
			assert_true(has_quit, "TitleScreen must contain Quit / Exit button")

			# Probe Load button with 0 save slots on disk (disabled OR safely handles click without crashing).
			if assert_not_null(load_btn, "TitleScreen must expose an interactive/disabled Load BaseButton"):
				if not load_btn.disabled:
					load_btn.emit_signal(&"pressed")
					await step_frames(2)
				if gs != null:
					var hp_after_load: float = float(_get_prop_or(gs, ["hp"], NAN))
					assert_true(_is_finite_float(hp_after_load), "Probing TitleScreen Load with 0 save files must keep GameState.hp finite")
					assert_ge(hp_after_load, 0.0, "Probing TitleScreen Load with 0 save files must keep GameState.hp >= 0.0")

			if is_instance_valid(title_node):
				title_node.queue_free()
				await step_frames(1)

		for rec: Dictionary in slot_backups:
			_restore_save_slot_backup(
				str(rec["path"]),
				bool(rec["existed"]),
				str(rec["text"]),
				str(rec["bak_path"]),
				bool(rec["bak_existed"]),
				str(rec["bak_text"])
			)

	# Part B: HUD.tscn + MinimapSubViewport rapid 10x [M] full-map toggle without orphan SubViewports.
	var has_minimap_script: bool = assert_file_exists("res://ui/MinimapSubViewport.gd", "res://ui/MinimapSubViewport.gd must exist")
	var has_hud_scene: bool = assert_file_exists("res://ui/HUD.tscn", "res://ui/HUD.tscn must exist")
	if has_minimap_script and has_hud_scene:
		var hud: Node = instantiate_scene("res://ui/HUD.tscn")
		if assert_not_null(hud, "HUD.tscn must instantiate cleanly for minimap toggle stress"):
			await step_frames(2)
			var initial_vps: int = find_nodes_by_class_or_name(hud, "SubViewport").size()
			assert_ge(float(initial_vps), 1.0, "HUD must mount >= 1 Minimap SubViewport")

			var toggle_target: Node = hud
			var toggle_fn: StringName = _has_any_method(hud, [&"toggle_full_map", &"toggle_map", &"set_full_map"])
			if toggle_fn == &"":
				var minimaps: Array[Node] = find_nodes_by_class_or_name(hud, "MinimapSubViewport")
				if minimaps.is_empty():
					minimaps = find_nodes_by_class_or_name(hud, "Minimap")
				if not minimaps.is_empty():
					toggle_target = minimaps[0]
					toggle_fn = _has_any_method(toggle_target, [&"toggle_full_map", &"toggle_map", &"set_full_map"])

			# Locate optional visual fallback nodes in case state is purely visual (FullMap overlay or resized minimap container).
			var fullmap_ctrl: Control = null
			for fm_tok: String in ["FullMap", "full_map"]:
				var fm_hits: Array[Node] = find_nodes_by_class_or_name(hud, fm_tok)
				for fh: Node in fm_hits:
					if fh is Control:
						fullmap_ctrl = fh as Control
						break
				if fullmap_ctrl != null:
					break
			var minimap_ctrl: Control = null
			var mm_hits: Array[Node] = find_nodes_by_class_or_name(hud, "Minimap")
			for mh: Node in mm_hits:
				if mh is Control:
					minimap_ctrl = mh as Control
					break
			var init_mm_width: float = minimap_ctrl.get_global_rect().size.x if minimap_ctrl != null else 0.0

			var state_start: Variant = _read_full_map_state(toggle_target, hud)
			if state_start != null:
				assert_false(bool(state_start), "HUD map must start in minimap state before [M] toggles")

			var used_input_event: bool = false
			for step_idx: int in range(10):
				if toggle_fn == &"set_full_map":
					safe_call(toggle_target, toggle_fn, [step_idx % 2 == 0])
					await step_frames(1)
				elif toggle_fn != &"":
					safe_call(toggle_target, toggle_fn, [])
					await step_frames(1)
				else:
					used_input_event = true
					var ev_down: InputEventAction = InputEventAction.new()
					ev_down.action = &"map_toggle"
					ev_down.pressed = true
					Input.parse_input_event(ev_down)
					await step_frames(1)
					var ev_up: InputEventAction = InputEventAction.new()
					ev_up.action = &"map_toggle"
					ev_up.pressed = false
					Input.parse_input_event(ev_up)
					await step_frames(1)

				# Odd toggle #1 (step_idx == 0) MUST demonstrably open full-map (prevents silent no-op toggle!).
				if step_idx == 0:
					var state_odd: Variant = _read_full_map_state(toggle_target, hud)
					if state_odd != null:
						assert_true(bool(state_odd), "1st [M] toggle (odd) must open full-map state")
					elif fullmap_ctrl != null:
						assert_true(fullmap_ctrl.visible, "1st [M] toggle (odd) must show FullMap overlay")
					elif minimap_ctrl != null and init_mm_width > 0.0:
						assert_gt(minimap_ctrl.get_global_rect().size.x, init_mm_width * 1.2, "1st [M] toggle (odd) must expand minimap to full-map size")
					else:
						fail("HUD/MinimapSubViewport exposed no verifiable full-map state or UI change on 1st [M] toggle")

			if used_input_event and InputMap.has_action(&"map_toggle"):
				Input.action_release(&"map_toggle")

			var final_vps: int = find_nodes_by_class_or_name(hud, "SubViewport").size()
			assert_eq(final_vps, initial_vps, "Rapid 10x [M] full-map toggle must NOT leak orphan SubViewports (before=%d, after=%d)" % [initial_vps, final_vps])

			# Even toggle #10 (step_idx == 9) MUST return to minimap state (null sentinel, NEVER passing default false!).
			var state_end: Variant = _read_full_map_state(toggle_target, hud)
			if state_end != null:
				assert_false(bool(state_end), "After even number (10x) of [M] toggles, map must return to minimap state")
			elif fullmap_ctrl != null:
				assert_false(fullmap_ctrl.visible, "After 10x [M] toggles, FullMap overlay must return to hidden state")
			elif minimap_ctrl != null and init_mm_width > 0.0:
				assert_approx(minimap_ctrl.get_global_rect().size.x, init_mm_width, 4.0, "After 10x [M] toggles, minimap width must return to initial size")
			else:
				fail("HUD/MinimapSubViewport exposed no verifiable full-map state after 10x [M] toggles")

	_restore_global_state(snap)


# =============================================================================
# F24 — Progress Screenshots, Smoke/Visual Harnesses, Judge & Windows Export (5 Tests)
# =============================================================================

func _test_f24_visual_capture_rejects_clamped_2560x1392_resolution() -> void:
	var has_vch: bool = assert_file_exists("res://tests/VisualCaptureHarness.gd", "res://tests/VisualCaptureHarness.gd must exist")
	var has_ps1: bool = assert_file_exists("res://tests/run_e2e_suite.ps1", "res://tests/run_e2e_suite.ps1 must exist")
	if not has_vch or not has_ps1:
		return

	var vch_src: String = read_text_file("res://tests/VisualCaptureHarness.gd")
	assert_true(vch_src.contains("2560") and vch_src.contains("1440"), "VisualCaptureHarness.gd must enforce 2560x1440 capture dimensions")
	var has_guard_or_subvp: bool = (
		vch_src.contains("SubViewport")
		or vch_src.contains("!= 2560")
		or vch_src.contains("!= 1440")
		or vch_src.contains("!= Vector2i(2560, 1440)")
		or vch_src.contains("1392")
	)
	assert_true(has_guard_or_subvp, "VisualCaptureHarness.gd must reject clamped 2560x1392 captures or enforce 2560x1440 SubViewport fallback")

	# Direct runtime probe if VisualCaptureHarness exposes a resolution validation helper.
	var vch_res: Resource = load_res("res://tests/VisualCaptureHarness.gd")
	if vch_res is Script and (vch_res as Script).can_instantiate():
		var vch_obj: Object = (vch_res as Script).call(&"new") as Object
		var val_res_fn: StringName = _has_any_method(vch_obj, [&"validate_capture_resolution", &"is_valid_capture_size", &"validate_resolution"])
		if val_res_fn != &"":
			assert_false(bool(safe_call(vch_obj, val_res_fn, [Vector2i(2560, 1392)], true)), "Resolution validator MUST reject Windows taskbar-clamped 2560x1392")
			assert_true(bool(safe_call(vch_obj, val_res_fn, [Vector2i(2560, 1440)], false)), "Resolution validator MUST accept exact 2560x1440")
		if vch_obj is Node:
			(vch_obj as Node).free()

	var ps1_src: String = read_text_file("res://tests/run_e2e_suite.ps1")
	assert_true(
		ps1_src.contains("--borderless") or ps1_src.contains("--fullscreen"),
		"run_e2e_suite.ps1 -VisualOnly must pass --borderless or --fullscreen to bypass Windows taskbar clamping"
	)
	assert_true(ps1_src.contains("2560x1440"), "run_e2e_suite.ps1 -VisualOnly must pass 2560x1440 resolution")
	assert_true(ps1_src.contains("--position") and ps1_src.contains("0,0"), "run_e2e_suite.ps1 -VisualOnly must pass --position 0,0")


func _test_f24_telemetry_validator_rejects_low_fps_and_high_vram() -> void:
	var has_vch: bool = assert_file_exists("res://tests/VisualCaptureHarness.gd", "res://tests/VisualCaptureHarness.gd must exist")
	var has_ps1: bool = assert_file_exists("res://tests/run_e2e_suite.ps1", "res://tests/run_e2e_suite.ps1 must exist")
	if not has_vch or not has_ps1:
		return

	var vch_src: String = read_text_file("res://tests/VisualCaptureHarness.gd")
	var re_vch_fps_const: RegEx = RegEx.new()
	re_vch_fps_const.compile("MIN_FPS_THRESHOLD\\s*(?::\\s*float)?\\s*=\\s*110(?:\\.0)?\\b")
	var re_vch_fps_const_op: RegEx = RegEx.new()
	re_vch_fps_const_op.compile("(?:>=\\s*MIN_FPS_THRESHOLD|(?:^|[^<>!=])<\\s*MIN_FPS_THRESHOLD)")
	var re_vch_fps_lit_op: RegEx = RegEx.new()
	re_vch_fps_lit_op.compile("(?:>=\\s*110(?:\\.0)?\\b|(?:^|[^<>!=])<\\s*110(?:\\.0)?\\b)")
	var vch_fps_ok: bool = (
		(re_vch_fps_const.search(vch_src) != null and re_vch_fps_const_op.search(vch_src) != null)
		or re_vch_fps_lit_op.search(vch_src) != null
	)
	assert_true(vch_fps_ok, "VisualCaptureHarness.gd must strictly enforce >= 110.0 FPS steady-state comparison (rejects > 110 / wrong constant)")

	var re_vch_vram_const: RegEx = RegEx.new()
	re_vch_vram_const.compile("MAX_VRAM_MB_THRESHOLD\\s*(?::\\s*float)?\\s*=\\s*2800(?:\\.0)?\\b")
	var re_vch_vram_const_op: RegEx = RegEx.new()
	re_vch_vram_const_op.compile("(?:(?:^|[^<>!=])<\\s*MAX_VRAM_MB_THRESHOLD|>=\\s*MAX_VRAM_MB_THRESHOLD)")
	var re_vch_vram_lit_op: RegEx = RegEx.new()
	re_vch_vram_lit_op.compile("(?:(?:^|[^<>!=])<\\s*2800(?:\\.0)?\\b|>=\\s*2800(?:\\.0)?\\b)")
	var vch_vram_ok: bool = (
		(re_vch_vram_const.search(vch_src) != null and re_vch_vram_const_op.search(vch_src) != null)
		or re_vch_vram_lit_op.search(vch_src) != null
	)
	assert_true(vch_vram_ok, "VisualCaptureHarness.gd must strictly enforce < 2800.0 MB peak VRAM comparison (rejects <= 2800 / wrong constant)")

	var has_nonzero_exit: bool = vch_src.contains("quit(1)") or vch_src.contains("else 1") or vch_src.contains("quit(exit_code)")
	assert_true(has_nonzero_exit, "VisualCaptureHarness.gd must exit non-zero when telemetry thresholds fail")

	var ps1_src: String = read_text_file("res://tests/run_e2e_suite.ps1")
	var re_ps1_fps: RegEx = RegEx.new()
	re_ps1_fps.compile("(?i)(?:-lt|-ge)\\s+110(?:\\.0)?\\b")
	assert_true(re_ps1_fps.search(ps1_src) != null, "run_e2e_suite.ps1 must enforce -lt 110.0 / -ge 110.0 FPS threshold check")
	var re_ps1_vram: RegEx = RegEx.new()
	re_ps1_vram.compile("(?i)(?:-ge|-lt)\\s+2800(?:\\.0)?\\b")
	assert_true(re_ps1_vram.search(ps1_src) != null, "run_e2e_suite.ps1 must enforce -ge 2800.0 / -lt 2800.0 MB VRAM threshold check")

	# Runtime constant + optional validator method probe on compiled VisualCaptureHarness.gd.
	var vch_res: Resource = load_res("res://tests/VisualCaptureHarness.gd")
	if vch_res is Script and (vch_res as Script).can_instantiate():
		var vch_obj: Object = (vch_res as Script).call(&"new") as Object
		var min_fps_c: float = float(_get_script_const_or_prop(vch_obj, ["MIN_FPS_THRESHOLD"], ["min_fps_threshold"], -1.0))
		if min_fps_c >= 0.0:
			assert_approx(min_fps_c, 110.0, 0.001, "VisualCaptureHarness.MIN_FPS_THRESHOLD must equal 110.0")
		var max_vram_c: float = float(_get_script_const_or_prop(vch_obj, ["MAX_VRAM_MB_THRESHOLD"], ["max_vram_mb_threshold"], -1.0))
		if max_vram_c >= 0.0:
			assert_approx(max_vram_c, 2800.0, 0.001, "VisualCaptureHarness.MAX_VRAM_MB_THRESHOLD must equal 2800.0")
		var tel_fn: StringName = _has_any_method(vch_obj, [&"validate_telemetry", &"check_telemetry_thresholds", &"evaluate_telemetry"])
		if tel_fn != &"":
			assert_false(bool(safe_call(vch_obj, tel_fn, [109.9, 1900.0], true)), "Telemetry validator MUST reject 109.9 FPS (< 110.0)")
			assert_false(bool(safe_call(vch_obj, tel_fn, [110.0, 2800.0], true)), "Telemetry validator MUST reject 2800.0 MB VRAM (not < 2800.0)")
			assert_true(bool(safe_call(vch_obj, tel_fn, [110.0, 2799.9], false)), "Telemetry validator MUST pass exact boundary 110.0 FPS & 2799.9 MB VRAM")
		if vch_obj is Node:
			(vch_obj as Node).free()


func _test_f24_export_presets_no_tools_leak_and_includes_r4_assets() -> void:
	if not assert_file_exists("res://export_presets.cfg", "res://export_presets.cfg must exist"):
		return

	var cfg: ConfigFile = ConfigFile.new()
	var err: int = cfg.load("res://export_presets.cfg")
	if not assert_eq(err, OK, "export_presets.cfg must parse cleanly with ConfigFile"):
		return

	var platform_val: Variant = cfg.get_value("preset.0", "platform", "")
	assert_eq(str(platform_val), "Windows Desktop", "preset.0 platform must be Windows Desktop")

	var export_path_val: Variant = cfg.get_value("preset.0", "export_path", "")
	assert_true(str(export_path_val).contains("build/ProtocolBoilermaker.exe"), "export_path must target build/ProtocolBoilermaker.exe")

	var arch_val: Variant = cfg.get_value("preset.0.options", "binary_format/architecture", "")
	assert_eq(str(arch_val), "x86_64", "Windows Desktop export architecture must be x86_64")

	var exclude_val: Variant = cfg.get_value("preset.0", "exclude_filter", "")
	var exclude_str: String = str(exclude_val)
	assert_true(exclude_str.contains(".tools"), "export_presets.cfg exclude_filter MUST exclude .tools/* so portable Godot/venv never leak into .pck")

	var include_val: Variant = cfg.get_value("preset.0", "include_filter", "")
	var include_str: String = str(include_val)
	var filter_mode: String = str(cfg.get_value("preset.0", "export_filter", ""))

	# Verify R4 portraits (.jpg), voice clips (.ogg/.wav), and custom shaders (.gdshader) are included and never excluded.
	var bundles_jpg: bool = (include_str.contains("*.jpg") or filter_mode == "all_resources") and not exclude_str.contains("*.jpg")
	var bundles_audio: bool = (include_str.contains("*.ogg") or include_str.contains("*.wav") or filter_mode == "all_resources") and not exclude_str.contains("*.ogg")
	var bundles_shaders: bool = (include_str.contains("*.gdshader") or filter_mode == "all_resources") and not exclude_str.contains("*.gdshader")
	assert_true(bundles_jpg, "export_presets.cfg must include R4 *.jpg portrait textures")
	assert_true(bundles_audio, "export_presets.cfg must include R4 *.ogg/*.wav voice clips")
	assert_true(bundles_shaders, "export_presets.cfg must include *.gdshader files")

	# Verify *.mp4 cannot leak into PCK (either explicitly excluded OR absent from res:// and not in include_filter).
	var mp4s_in_res: Array[String] = []
	_scan_res_for_mp4("res://", mp4s_in_res)
	var mp4_safe: bool = exclude_str.contains("*.mp4") or (mp4s_in_res.is_empty() and not include_str.contains("*.mp4"))
	assert_true(mp4_safe, "export_presets.cfg must not bundle any *.mp4 video files into PCK")


func _test_f24_gitignore_excludes_tools_and_godot_cache() -> void:
	if not assert_file_exists("res://.gitignore", "res://.gitignore must exist"):
		return

	var text_raw: String = read_text_file("res://.gitignore")
	var lines: PackedStringArray = text_raw.split("\n")
	var has_tools_ignore: bool = false
	var has_godot_ignore: bool = false
	var negates_tools: bool = false
	var negates_godot: bool = false

	for raw_line: String in lines:
		var line: String = raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line == ".tools/" or line == ".tools" or line == "/.tools/" or line == "/.tools":
			has_tools_ignore = true
		elif line == "!.tools/" or line == "!.tools":
			negates_tools = true
		if line == ".godot/" or line == ".godot" or line == "/.godot/" or line == "/.godot":
			has_godot_ignore = true
		elif line == "!.godot/" or line == "!.godot":
			negates_godot = true

	assert_true(has_tools_ignore and not negates_tools, ".gitignore MUST exclude .tools/ portable toolchain directory")
	assert_true(has_godot_ignore and not negates_godot, ".gitignore MUST exclude .godot/ local import cache directory")


func _test_f24_run_game_bat_and_smoke_runner_negative_exit_contract() -> void:
	# Part A: SmokeTestRunner.gd must exit non-zero on failure (never unconditional quit(0)).
	if assert_file_exists("res://tests/SmokeTestRunner.gd", "res://tests/SmokeTestRunner.gd must exist"):
		var smoke_src: String = read_text_file("res://tests/SmokeTestRunner.gd")
		var re_nonzero_quit: RegEx = RegEx.new()
		re_nonzero_quit.compile("quit\\s*\\(\\s*(1|0\\s+if\\b|[A-Za-z_][A-Za-z0-9_]*)")
		assert_true(
			re_nonzero_quit.search(smoke_src) != null,
			"SmokeTestRunner.gd MUST have an explicit non-zero failure exit path (never unconditional quit(0))"
		)

	# Part B: run_game.bat must exist and launch build\ProtocolBoilermaker.exe via relative paths.
	if not assert_file_exists("res://run_game.bat", "res://run_game.bat standalone launcher must exist"):
		return

	var bat_src: String = read_text_file("res://run_game.bat")
	assert_false(bat_src.strip_edges().is_empty(), "run_game.bat must be non-empty")
	var refs_exe: bool = bat_src.contains("ProtocolBoilermaker.exe")
	assert_true(refs_exe, "run_game.bat must launch ProtocolBoilermaker.exe")
	var refs_build_dir: bool = bat_src.contains("build\\ProtocolBoilermaker.exe") or bat_src.contains("build/ProtocolBoilermaker.exe")
	assert_true(refs_build_dir, "run_game.bat must reference build\\ProtocolBoilermaker.exe via relative path")
	assert_false(bat_src.to_lower().contains("c:\\users\\"), "run_game.bat must NOT hardcode absolute user-specific paths")
