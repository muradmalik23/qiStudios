extends "res://tests/e2e/E2ETestBase.gd"

# Tier 1 Feature Coverage Suite — Campaign, Advisor & UI (Features F18-F24, 37 Tests).
# Strictly opaque-box, zero compile-time coupling outside res://tests/.


const CANONICAL_MISSION_IDS: Array[StringName] = [
	&"M01_dead_week_wakeup",
	&"M02_grand_theft_boilermaker",
	&"M03_silent_study_walc",
	&"M04_midnight_fountain_run",
	&"M05_zero_day_lawson",
	&"M06_under_the_bell_tower",
]

const CANONICAL_MISSION_SCRIPTS: Array[String] = [
	"res://missions/MissionCatalog.gd",
	"res://missions/M01_DeadWeekWakeup.gd",
	"res://missions/M02_GrandTheftBoilermaker.gd",
	"res://missions/M03_SilentStudyWalc.gd",
	"res://missions/M04_MidnightFountainRun.gd",
	"res://missions/M05_ZeroDayLawson.gd",
	"res://missions/M06_UnderTheBellTower.gd",
]

const CANONICAL_WEAPON_IDS: Array[StringName] = [
	&"coil_nailer_2k1",
	&"cryo_scatter_12",
	&"zucrow_carbine",
	&"lorentz_railgun",
]

const CANONICAL_QUICKHACK_IDS: Array[StringName] = [
	&"hack_short_circuit",
	&"hack_optic_blind",
	&"hack_iff_frenzy",
	&"hack_can_hijack",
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

const CANONICAL_PA_IDS: Array[StringName] = [
	&"VO_PA_AUR_01",
	&"VO_PA_AUR_02",
	&"VO_PA_AUR_03",
	&"VO_PA_AUR_04",
	&"VO_PA_AUR_05",
	&"VO_PA_AUR_06",
	&"VO_PA_AUR_07",
	&"VO_PA_AUR_08",
	&"VO_PA_AUR_09",
	&"VO_PA_AUR_10",
	&"VO_PA_AUR_11",
	&"VO_PA_AUR_12",
	&"VO_PA_AUR_13",
	&"VO_PA_AUR_14",
	&"VO_PA_AUR_15",
	&"VO_PA_AUR_16",
	&"VO_PA_AUR_17",
	&"VO_PA_AUR_18",
	&"VO_PA_AUR_19",
	&"VO_PA_AUR_20",
]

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

const CANONICAL_SHOWCASE_PNGS: Array[String] = [
	"01_bell_tower_panopticon_rain.png",
	"02_state_street_wet_asphalt_ssr.png",
	"03_landmarks_brick_limestone_cryo_fog.png",
	"04_fp_weapon_hud_professor_witt.png",
	"05_boilermaker_special_cockpit.png",
	"06_cyber_corruption_visor_emp.png",
	"07_pete_omega_boss_arena.png",
]


func get_suite_name() -> String:
	return "Tier1_CampaignAdvisorUI"


func get_tier() -> int:
	return 1


func register_tests() -> void:
	# F18: 6-Mission Story Campaign (M01-M06) + Mission Coronas + Dual Endings (6 tests)
	add_test("T1_F18_01_mission_catalog_registers_m01_to_m06", "F18", _t1_f18_01_mission_catalog_registers_m01_to_m06)
	add_test("T1_F18_02_mission_corona_hologram_and_area", "F18", _t1_f18_02_mission_corona_hologram_and_area)
	add_test("T1_F18_03_m01_lifecycle_steps_and_rewards", "F18", _t1_f18_03_m01_lifecycle_steps_and_rewards)
	add_test("T1_F18_04_m02_to_m05_progression_and_unlocks", "F18", _t1_f18_04_m02_to_m05_progression_and_unlocks)
	add_test("T1_F18_05_m06_ending_a_hard_reset", "F18", _t1_f18_05_m06_ending_a_hard_reset)
	add_test("T1_F18_06_m06_ending_b_root_access", "F18", _t1_f18_06_m06_ending_b_root_access)

	# F19: Free-Roam Sandbox Mode & 4 Repeatable Side Activities + Provost Wheel (5 tests)
	add_test("T1_F19_01_freeroam_mode_immediate_unlocks", "F19", _t1_f19_01_freeroam_mode_immediate_unlocks)
	add_test("T1_F19_02_side_grand_prix_three_circuits", "F19", _t1_f19_02_side_grand_prix_three_circuits)
	add_test("T1_F19_03_side_rootkit_relay_four_courses", "F19", _t1_f19_03_side_rootkit_relay_four_courses)
	add_test("T1_F19_04_side_swarm_bounty_and_cryo_drop", "F19", _t1_f19_04_side_swarm_bounty_and_cryo_drop)
	add_test("T1_F19_05_provost_command_wheel_actions", "F19", _t1_f19_05_provost_command_wheel_actions)

	# F20: Knoy/BIDC Garage, Doors, Terminals, Props & 10 Audio Logs (5 tests)
	add_test("T1_F20_01_knoy_garage_bay_repair_heat_upgrades", "F20", _t1_f20_01_knoy_garage_bay_repair_heat_upgrades)
	add_test("T1_F20_02_boiler_key_door_lock_and_spoof", "F20", _t1_f20_02_boiler_key_door_lock_and_spoof)
	add_test("T1_F20_03_hackable_terminal_interaction", "F20", _t1_f20_03_hackable_terminal_interaction)
	add_test("T1_F20_04_destructible_prop_rigidbody_break", "F20", _t1_f20_04_destructible_prop_rigidbody_break)
	add_test("T1_F20_05_ten_brightspace_audio_logs_collection", "F20", _t1_f20_05_ten_brightspace_audio_logs_collection)

	# F21: Procedural DSP Audio, Synthwave, Vocoder, 20 PA Broadcasts & Sable 99.9 FM (6 tests)
	add_test("T1_F21_01_sfx_patches_finite_nonzero_pcm", "F21", _t1_f21_01_sfx_patches_finite_nonzero_pcm)
	add_test("T1_F21_02_engine_audio_rpm_and_4chime_horn_pcm", "F21", _t1_f21_02_engine_audio_rpm_and_4chime_horn_pcm)
	add_test("T1_F21_03_synthwave_sequencer_122bpm_3layers_pcm", "F21", _t1_f21_03_synthwave_sequencer_122bpm_3layers_pcm)
	add_test("T1_F21_04_aurelius_vocoder_formant_speech_pcm", "F21", _t1_f21_04_aurelius_vocoder_formant_speech_pcm)
	add_test("T1_F21_05_twenty_pa_broadcasts_and_signal", "F21", _t1_f21_05_twenty_pa_broadcasts_and_signal)
	add_test("T1_F21_06_sable_99_9_fm_radio_signal", "F21", _t1_f21_06_sable_99_9_fm_radio_signal)

	# F22: Professor Witt Wise Advisor R4, 6 Headshots & 13 Voice Clips (5 tests)
	add_test("T1_F22_01_witt_six_bundled_headshots_texture2d", "F22", _t1_f22_01_witt_six_bundled_headshots_texture2d)
	add_test("T1_F22_02_witt_thirteen_voice_clips_gt_0_5s", "F22", _t1_f22_02_witt_thirteen_voice_clips_gt_0_5s)
	add_test("T1_F22_03_witt_advisor_api_and_trigger_cue", "F22", _t1_f22_03_witt_advisor_api_and_trigger_cue)
	add_test("T1_F22_04_witt_consult_hotkey_and_clean_bus", "F22", _t1_f22_04_witt_consult_hotkey_and_clean_bus)
	add_test("T1_F22_05_advisor_panel_ui_portrait_and_text", "F22", _t1_f22_05_advisor_panel_ui_portrait_and_text)

	# F23: Title Screen, Tactical HUD, Minimap/Full Map, Menus & JSON Save/Load (5 tests)
	add_test("T1_F23_01_title_screen_scene_and_controls", "F23", _t1_f23_01_title_screen_scene_and_controls)
	add_test("T1_F23_02_hud_scene_visor_and_signals", "F23", _t1_f23_02_hud_scene_visor_and_signals)
	add_test("T1_F23_03_minimap_subviewport_and_full_map", "F23", _t1_f23_03_minimap_subviewport_and_full_map)
	add_test("T1_F23_04_graphics_menu_and_menus_overlay", "F23", _t1_f23_04_graphics_menu_and_menus_overlay)
	add_test("T1_F23_05_save_manager_json_roundtrip", "F23", _t1_f23_05_save_manager_json_roundtrip)

	# F24: Smoke/Visual Harnesses, Unified E2E Runner & Standalone Windows Export (5 tests)
	add_test("T1_F24_01_smoke_test_runner_present_and_valid", "F24", _t1_f24_01_smoke_test_runner_present_and_valid)
	add_test("T1_F24_02_visual_capture_harness_7_viewpoints", "F24", _t1_f24_02_visual_capture_harness_7_viewpoints)
	add_test("T1_F24_03_unified_e2e_powershell_runner", "F24", _t1_f24_03_unified_e2e_powershell_runner)
	add_test("T1_F24_04_export_presets_cfg_windows_r4_assets", "F24", _t1_f24_04_export_presets_cfg_windows_r4_assets)
	add_test("T1_F24_05_standalone_exe_and_run_game_bat", "F24", _t1_f24_05_standalone_exe_and_run_game_bat)


# =============================================================================
# Shared Safe Helpers (Zero Compile-Time Coupling, Explicit Static Typing Only)
# =============================================================================

func _disconnect_capture(cap: Dictionary) -> void:
	var disc: Variant = cap.get("disconnect", null)
	if disc is Callable and (disc as Callable).is_valid():
		(disc as Callable).call()


func _raw_file_exists(res_path: String) -> bool:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	return FileAccess.file_exists(abs_path)


func _find_first_method(obj: Object, candidates: Array[StringName]) -> StringName:
	if obj == null or not is_instance_valid(obj):
		return &""
	for method_name: StringName in candidates:
		if obj.has_method(method_name):
			return method_name
	return &""


func _has_prop(obj: Object, prop_name: StringName) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var target: String = String(prop_name)
	for prop_info: Dictionary in obj.get_property_list():
		if str(prop_info.get("name", "")) == target:
			return true
	return false


func _get_first_prop(obj: Object, candidates: Array[StringName], default_val: Variant = null) -> Variant:
	if obj == null or not is_instance_valid(obj):
		return default_val
	for prop_name: StringName in candidates:
		if _has_prop(obj, prop_name):
			return obj.get(prop_name)
	return default_val


func _set_first_prop(obj: Object, candidates: Array[StringName], value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	for prop_name: StringName in candidates:
		if _has_prop(obj, prop_name):
			obj.set(prop_name, value)
			return true
	return false


func _get_method_info(obj: Object, method_name: StringName) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {}
	var target: String = String(method_name)
	if obj is Script:
		var scr: Script = obj as Script
		for m: Dictionary in scr.get_script_method_list():
			if str(m.get("name", "")) == target and (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
				return m
		return {}
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target:
			return m
	return {}


func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	var m: Dictionary = _get_method_info(obj, method_name)
	if m.is_empty():
		return -1
	var args_raw: Variant = m.get("args", [])
	if args_raw is Array:
		return (args_raw as Array).size()
	return -1


func _get_method_required_arg_count(obj: Object, method_name: StringName) -> int:
	var m: Dictionary = _get_method_info(obj, method_name)
	if m.is_empty():
		return -1
	var args_raw: Variant = m.get("args", [])
	var defs_raw: Variant = m.get("default_args", [])
	var total_args: int = (args_raw as Array).size() if args_raw is Array else 0
	var def_args: int = (defs_raw as Array).size() if defs_raw is Array else 0
	return maxi(0, total_args - def_args)


func _get_method_return_type(obj: Object, method_name: StringName) -> int:
	var m: Dictionary = _get_method_info(obj, method_name)
	if m.is_empty():
		return TYPE_NIL
	var ret_raw: Variant = m.get("return", null)
	if ret_raw is Dictionary:
		return int((ret_raw as Dictionary).get("type", TYPE_NIL))
	return TYPE_NIL


func _get_method_first_arg_type(obj: Object, method_name: StringName) -> int:
	var m: Dictionary = _get_method_info(obj, method_name)
	if m.is_empty():
		return TYPE_NIL
	var args_raw: Variant = m.get("args", [])
	if args_raw is Array and not (args_raw as Array).is_empty():
		var first_arg: Variant = (args_raw as Array)[0]
		if first_arg is Dictionary:
			return int((first_arg as Dictionary).get("type", TYPE_NIL))
	return TYPE_NIL


func _add_sandbox_floor(sandbox: Node3D) -> StaticBody3D:
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.name = "TestFloor"
	floor_body.collision_layer = 0x01
	floor_body.collision_mask = 0x00
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	col.shape = box
	floor_body.add_child(col)
	sandbox.add_child(floor_body)
	return floor_body


func _instantiate_script_object(script_path: String, sandbox: Node3D) -> Object:
	var res: Resource = load_res(script_path)
	if res == null or not (res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var obj_var: Variant = scr.call(&"new")
	if obj_var == null or not (obj_var is Object):
		return null
	var obj: Object = obj_var as Object
	if obj is Node and sandbox != null and is_instance_valid(sandbox):
		sandbox.add_child(obj as Node)
	return obj


func _has_collision_layer_bit(root: Node, layer_bit: int) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CollisionObject3D:
			var co: CollisionObject3D = cur as CollisionObject3D
			if (co.collision_layer & layer_bit) != 0:
				return true
		for child: Node in cur.get_children():
			stack.append(child)
	return false


func _find_shader_material_by_path(root: Node, path_substr: String) -> ShaderMaterial:
	if root == null or not is_instance_valid(root):
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			var gi: GeometryInstance3D = cur as GeometryInstance3D
			if gi.material_override is ShaderMaterial:
				var sm_ov: ShaderMaterial = gi.material_override as ShaderMaterial
				if sm_ov.shader != null and sm_ov.shader.resource_path.contains(path_substr):
					return sm_ov
			if gi.material_overlay is ShaderMaterial:
				var sm_ol: ShaderMaterial = gi.material_overlay as ShaderMaterial
				if sm_ol.shader != null and sm_ol.shader.resource_path.contains(path_substr):
					return sm_ol
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				for surf_idx: int in range(mi.mesh.get_surface_count()):
					var mat_ov: Material = mi.get_surface_override_material(surf_idx)
					if mat_ov is ShaderMaterial:
						var sm_so: ShaderMaterial = mat_ov as ShaderMaterial
						if sm_so.shader != null and sm_so.shader.resource_path.contains(path_substr):
							return sm_so
					var mat_base: Material = mi.mesh.surface_get_material(surf_idx)
					if mat_base is ShaderMaterial:
						var sm_sb: ShaderMaterial = mat_base as ShaderMaterial
						if sm_sb.shader != null and sm_sb.shader.resource_path.contains(path_substr):
							return sm_sb
		if cur is CanvasItem:
			var ci: CanvasItem = cur as CanvasItem
			if ci.material is ShaderMaterial:
				var sm_ci: ShaderMaterial = ci.material as ShaderMaterial
				if sm_ci.shader != null and sm_ci.shader.resource_path.contains(path_substr):
					return sm_ci
		for child: Node in cur.get_children():
			stack.append(child)
	return null


func _collect_tokens(raw: Variant, out_tokens: Dictionary, depth: int = 0) -> void:
	if raw == null or depth > 6:
		return
	var t: int = typeof(raw)
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var s: String = String(raw)
		if not s.is_empty():
			out_tokens[s] = true
			out_tokens[s.to_lower()] = true
		return
	if t == TYPE_DICTIONARY:
		var d: Dictionary = raw as Dictionary
		for k: Variant in d.keys():
			_collect_tokens(k, out_tokens, depth + 1)
			_collect_tokens(d[k], out_tokens, depth + 1)
		return
	if t == TYPE_ARRAY:
		var arr: Array = raw as Array
		for item: Variant in arr:
			_collect_tokens(item, out_tokens, depth + 1)
		return
	if t == TYPE_PACKED_STRING_ARRAY:
		var psa: PackedStringArray = raw as PackedStringArray
		for s_item: String in psa:
			out_tokens[s_item] = true
			out_tokens[s_item.to_lower()] = true
		return
	if t == TYPE_OBJECT and is_instance_valid(raw):
		var obj: Object = raw as Object
		var id_props: Array[StringName] = [
			&"id", &"mission_id", &"activity_id", &"log_id", &"broadcast_id",
			&"cue_id", &"name", &"title", &"display_name", &"target_name",
		]
		for p: StringName in id_props:
			if _has_prop(obj, p):
				_collect_tokens(obj.get(p), out_tokens, depth + 1)


func _snapshot_runtime_state() -> Dictionary:
	var snap: Dictionary = {}
	var gs: Node = get_autoload(&"GameState")
	if gs != null:
		var to_dict_cands: Array[StringName] = [&"to_dict", &"serialize", &"get_save_data"]
		var to_dict_m: StringName = _find_first_method(gs, to_dict_cands)
		if to_dict_m != &"":
			var d_var: Variant = safe_call(gs, to_dict_m, [], null)
			if d_var is Dictionary:
				snap["gs_dict"] = (d_var as Dictionary).duplicate(true)
		var grit_var: Variant = _get_grit_tokens(gs)
		snap["grit_tokens"] = int(grit_var)
		if _has_prop(gs, &"advisor_cues_seen"):
			var cues_raw: Variant = gs.get(&"advisor_cues_seen")
			if cues_raw is Array:
				snap["advisor_cues_seen"] = (cues_raw as Array).duplicate(true)
		if _has_prop(gs, &"player_position"):
			snap["player_position"] = gs.get(&"player_position")
		if _has_prop(gs, &"player_rotation_y"):
			snap["player_rotation_y"] = gs.get(&"player_rotation_y")
	var director: Node = get_autoload(&"CampusDirector")
	if director != null:
		var heat_cands: Array[StringName] = [&"get_heat_score", &"get_heat"]
		var hm: StringName = _find_first_method(director, heat_cands)
		if hm != &"":
			snap["heat_score"] = float(safe_call(director, hm, [], 0.0))
		elif _has_prop(director, &"heat_score"):
			snap["heat_score"] = float(director.get(&"heat_score"))
		if director.has_method(&"is_curse_disabled"):
			snap["has_curse_disabled"] = true
			snap["curse_disabled"] = bool(safe_call(director, &"is_curse_disabled", [], false))
		elif _has_prop(director, &"curse_disabled"):
			snap["has_curse_disabled"] = true
			snap["curse_disabled"] = bool(director.get(&"curse_disabled"))
	var audio: Node = get_autoload(&"AudioSynthesizer")
	if audio != null:
		if _has_prop(audio, &"current_radio_station"):
			snap["has_radio_station"] = true
			snap["current_radio_station"] = str(audio.get(&"current_radio_station"))
		if _has_prop(audio, &"current_music_intensity"):
			snap["has_music_intensity"] = true
			snap["current_music_intensity"] = int(audio.get(&"current_music_intensity"))
	var music_bus_idx: int = AudioServer.get_bus_index(&"Music_Synthwave")
	if music_bus_idx >= 0:
		snap["has_music_bus_db"] = true
		snap["music_bus_db"] = AudioServer.get_bus_volume_db(music_bus_idx)
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if witt != null and witt.has_method(&"get_active_cue_id"):
		snap["witt_active_cue_id"] = StringName(str(safe_call(witt, &"get_active_cue_id", [], "")))
	return snap


func _restore_runtime_state(snap: Dictionary) -> void:
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if witt != null:
		if witt.has_method(&"reset_session_state"):
			safe_call(witt, &"reset_session_state", [], null)
		else:
			if witt.has_method(&"dismiss_current_cue"):
				safe_call(witt, &"dismiss_current_cue", [], null)
			if witt.has_method(&"reset_cooldowns"):
				safe_call(witt, &"reset_cooldowns", [], null)
	var audio: Node = get_autoload(&"AudioSynthesizer")
	if audio != null:
		for child: Node in audio.get_children():
			if child != null and is_instance_valid(child) and child.has_method(&"is_speaking") and child.has_method(&"stop"):
				safe_call(child, &"stop", [], null)
		if audio.has_method(&"stop_advisor_voice"):
			safe_call(audio, &"stop_advisor_voice", [], null)
		if audio.has_method(&"unduck_music"):
			var unduck_argc: int = _get_method_arg_count(audio, &"unduck_music")
			if unduck_argc >= 1:
				safe_call(audio, &"unduck_music", [0.0], null)
			else:
				safe_call(audio, &"unduck_music", [], null)
		if _has_prop(audio, &"_duck_sources"):
			var ds_raw: Variant = audio.get(&"_duck_sources")
			if ds_raw is Dictionary:
				(ds_raw as Dictionary).clear()
		if _has_prop(audio, &"is_music_ducked"):
			audio.set(&"is_music_ducked", false)
		if _has_prop(audio, &"_current_duck_db"):
			audio.set(&"_current_duck_db", 0.0)
		if _has_prop(audio, &"_target_duck_db"):
			audio.set(&"_target_duck_db", 0.0)
		if _has_prop(audio, &"_applied_duck_db"):
			audio.set(&"_applied_duck_db", 0.0)
		if _has_prop(audio, &"_advisor_logical_playing"):
			audio.set(&"_advisor_logical_playing", false)
		if _has_prop(audio, &"_advisor_remaining_sec"):
			audio.set(&"_advisor_remaining_sec", 0.0)
		if _has_prop(audio, &"current_radio_station"):
			audio.set(&"current_radio_station", str(snap.get("current_radio_station", "")))
		if bool(snap.get("has_music_intensity", false)):
			var restored_int: int = int(snap.get("current_music_intensity", 0))
			if audio.has_method(&"set_music_intensity"):
				safe_call(audio, &"set_music_intensity", [restored_int], null)
			elif _has_prop(audio, &"current_music_intensity"):
				audio.set(&"current_music_intensity", restored_int)
	var restore_bus_idx: int = AudioServer.get_bus_index(&"Music_Synthwave")
	if restore_bus_idx >= 0:
		if audio != null and _has_prop(audio, &"_music_base_volume_db"):
			AudioServer.set_bus_volume_db(restore_bus_idx, float(audio.get(&"_music_base_volume_db")))
		elif bool(snap.get("has_music_bus_db", false)):
			AudioServer.set_bus_volume_db(restore_bus_idx, float(snap.get("music_bus_db", -3.0)))
	var director: Node = get_autoload(&"CampusDirector")
	if director != null and bool(snap.get("has_curse_disabled", false)):
		var prev_curse_disabled: bool = bool(snap.get("curse_disabled", false))
		if director.has_method(&"set_curse_disabled"):
			safe_call(director, &"set_curse_disabled", [prev_curse_disabled], null)
		elif _has_prop(director, &"curse_disabled"):
			director.set(&"curse_disabled", prev_curse_disabled)
	var gs: Node = get_autoload(&"GameState")
	if gs != null and snap.has("gs_dict"):
		var from_dict_cands: Array[StringName] = [&"from_dict", &"deserialize", &"load_save_data"]
		var from_dict_m: StringName = _find_first_method(gs, from_dict_cands)
		var gs_dict_raw: Variant = snap["gs_dict"]
		if from_dict_m != &"" and gs_dict_raw is Dictionary:
			safe_call(gs, from_dict_m, [(gs_dict_raw as Dictionary).duplicate(true)], null)
	if gs != null:
		if snap.has("player_position") and _has_prop(gs, &"player_position"):
			gs.set(&"player_position", snap["player_position"])
		if snap.has("player_rotation_y") and _has_prop(gs, &"player_rotation_y"):
			gs.set(&"player_rotation_y", snap["player_rotation_y"])
	if gs != null and snap.has("advisor_cues_seen") and _has_prop(gs, &"advisor_cues_seen"):
		var cur_cues: Variant = gs.get(&"advisor_cues_seen")
		if cur_cues is Array:
			var cur_arr: Array = cur_cues as Array
			cur_arr.clear()
			var saved_cues: Array = snap["advisor_cues_seen"] as Array
			for item: Variant in saved_cues:
				cur_arr.append(StringName(str(item)))
	if director != null:
		var prev_heat: float = float(snap.get("heat_score", 0.0))
		var cur_heat: float = _get_campus_heat_score(director)
		if cur_heat < 0.0 or absf(cur_heat - prev_heat) > 0.001:
			_set_campus_heat(director, prev_heat)
	var mm: Node = get_autoload(&"MissionManager")
	if mm != null:
		var clear_cands: Array[StringName] = [&"abort_mission", &"cancel_mission", &"clear_active_mission", &"reset_missions", &"reset"]
		var cm: StringName = _find_first_method(mm, clear_cands)
		if cm != &"":
			safe_call(mm, cm, [], null)
		if mm.has_method(&"stop_side_activity"):
			safe_call(mm, &"stop_side_activity", [], null)


func _set_campus_heat(director: Node, score: float) -> bool:
	if director == null:
		return false
	var clamped_score: float = clampf(score, 0.0, 1000.0)
	if clamped_score <= 0.0:
		var reset_cands: Array[StringName] = [&"reset_heat", &"clear_heat"]
		var rm: StringName = _find_first_method(director, reset_cands)
		if rm != &"":
			safe_call(director, rm, [], null)
			return true
	var set_cands: Array[StringName] = [&"set_heat_score", &"set_heat"]
	var sm: StringName = _find_first_method(director, set_cands)
	if sm != &"":
		safe_call(director, sm, [clamped_score], null)
		return true
	if _has_prop(director, &"heat_score"):
		director.set(&"heat_score", clamped_score)
		return true
	var gs: Node = get_autoload(&"GameState")
	if gs != null and gs.has_method(&"set_heat_score"):
		safe_call(gs, &"set_heat_score", [clamped_score], null)
		if absf(_get_campus_heat_score(director) - clamped_score) <= 1.0:
			return true
	var clear_m: StringName = _find_first_method(director, [&"clear_heat", &"reset_heat"])
	var add_m: StringName = _find_first_method(director, [&"add_heat", &"add_heat_score"])
	if clear_m != &"" and add_m != &"":
		safe_call(director, clear_m, [], null)
		if clamped_score > 0.0:
			safe_call(director, add_m, [clamped_score], null)
		return true
	if gs != null and _has_prop(gs, &"heat_score"):
		gs.set(&"heat_score", clamped_score)
		return true
	return false


func _get_campus_heat_stars(director: Node) -> int:
	if director == null:
		return -1
	var m_cands: Array[StringName] = [&"get_heat_stars", &"get_wanted_stars", &"get_stars", &"get_heat_level"]
	var m: StringName = _find_first_method(director, m_cands)
	if m != &"":
		return int(safe_call(director, m, [], -1))
	var p_cands: Array[StringName] = [&"heat_stars", &"wanted_stars", &"stars", &"heat_level"]
	var p_val: Variant = _get_first_prop(director, p_cands, -1)
	return int(p_val)


func _get_campus_heat_score(director: Node) -> float:
	if director == null:
		return -1.0
	var m_cands: Array[StringName] = [&"get_heat_score", &"get_heat"]
	var m: StringName = _find_first_method(director, m_cands)
	if m != &"":
		return float(safe_call(director, m, [], -1.0))
	var p_cands: Array[StringName] = [&"heat_score", &"heat"]
	var p_val: Variant = _get_first_prop(director, p_cands, -1.0)
	return float(p_val)


func _get_grit_tokens(gs: Node) -> int:
	if gs == null:
		return -1
	var m_cands: Array[StringName] = [&"get_grit_tokens", &"get_credits"]
	var m: StringName = _find_first_method(gs, m_cands)
	if m != &"":
		return int(safe_call(gs, m, [], -1))
	var p_cands: Array[StringName] = [&"grit_tokens", &"credits"]
	var p_val: Variant = _get_first_prop(gs, p_cands, -1)
	return int(p_val)


func _set_grit_tokens(gs: Node, amount: int) -> bool:
	if gs == null:
		return false
	var m_cands: Array[StringName] = [&"set_grit_tokens", &"set_credits"]
	var m: StringName = _find_first_method(gs, m_cands)
	if m != &"":
		safe_call(gs, m, [amount], null)
		return true
	var p_cands: Array[StringName] = [&"grit_tokens", &"credits"]
	if _set_first_prop(gs, p_cands, amount):
		return true
	var add_cands: Array[StringName] = [&"add_grit_tokens", &"add_credits"]
	var am: StringName = _find_first_method(gs, add_cands)
	if am != &"":
		var cur: int = _get_grit_tokens(gs)
		safe_call(gs, am, [amount - cur], null)
		return true
	return false


func _is_item_unlocked(gs: Node, category: String, item_id: StringName) -> bool:
	if gs == null:
		return false
	var check_methods: Array[StringName] = []
	var prop_names: Array[StringName] = []
	if category == "weapon":
		check_methods = [&"is_weapon_unlocked", &"has_weapon", &"is_unlocked"]
		prop_names = [&"unlocked_weapons", &"weapons"]
	elif category == "quickhack":
		check_methods = [&"is_quickhack_unlocked", &"has_quickhack", &"is_hack_unlocked", &"is_unlocked"]
		prop_names = [&"unlocked_quickhacks", &"unlocked_hacks", &"quickhacks"]
	elif category == "vehicle":
		check_methods = [&"is_vehicle_unlocked", &"has_vehicle", &"is_unlocked"]
		prop_names = [&"unlocked_vehicles", &"vehicles"]
	elif category == "audio_log":
		check_methods = [&"has_audio_log", &"is_audio_log_collected"]
		prop_names = [&"collected_audio_logs", &"audio_logs"]
	elif category == "mission":
		check_methods = [&"is_mission_completed", &"has_completed_mission"]
		prop_names = [&"completed_missions"]

	for cm: StringName in check_methods:
		if gs.has_method(cm):
			var res_v: Variant = safe_call(gs, cm, [item_id], false)
			if typeof(res_v) == TYPE_BOOL and bool(res_v):
				return true

	for pn: StringName in prop_names:
		if _has_prop(gs, pn):
			var container: Variant = gs.get(pn)
			var toks: Dictionary = {}
			_collect_tokens(container, toks)
			if toks.has(String(item_id)) or toks.has(String(item_id).to_lower()):
				return true
	return false


func _get_active_ending_id(gs: Node) -> StringName:
	if gs == null:
		return &""
	var m_cands: Array[StringName] = [&"get_ending_choice", &"get_ending", &"get_active_ending", &"get_selected_ending", &"get_ending_id"]
	var m: StringName = _find_first_method(gs, m_cands)
	if m != &"":
		return StringName(str(safe_call(gs, m, [], "")))
	var p_cands: Array[StringName] = [&"ending_choice", &"ending_id", &"active_ending", &"selected_ending", &"completed_ending", &"ending"]
	var pv: Variant = _get_first_prop(gs, p_cands, "")
	return StringName(str(pv))


func _set_active_ending_id(gs: Node, ending_id: StringName) -> bool:
	if gs == null:
		return false
	var m_cands: Array[StringName] = [&"set_ending_choice", &"set_ending", &"set_active_ending", &"set_selected_ending"]
	var m: StringName = _find_first_method(gs, m_cands)
	if m != &"":
		safe_call(gs, m, [ending_id], null)
		return true
	var p_cands: Array[StringName] = [&"ending_choice", &"ending_id", &"active_ending", &"selected_ending", &"completed_ending", &"ending"]
	return _set_first_prop(gs, p_cands, ending_id)


func _get_mission_flag_bool(gs: Node, flag_key: String) -> bool:
	if gs == null or not is_instance_valid(gs):
		return false
	if gs.has_method(&"get_mission_flag"):
		var f_argc: int = _get_method_arg_count(gs, &"get_mission_flag")
		var f_val: Variant = safe_call(gs, &"get_mission_flag", [flag_key, false] if f_argc >= 2 else [flag_key], false)
		if typeof(f_val) == TYPE_BOOL and bool(f_val):
			return true
	if _has_prop(gs, &"mission_flags"):
		var mf_raw: Variant = gs.get(&"mission_flags")
		if mf_raw is Dictionary:
			var mf: Dictionary = mf_raw as Dictionary
			if mf.has(flag_key) and bool(mf[flag_key]):
				return true
			var flag_sn: StringName = StringName(flag_key)
			if mf.has(flag_sn) and bool(mf[flag_sn]):
				return true
	return false


func _extract_pcm_frames(raw: Variant) -> PackedVector2Array:
	if raw == null:
		return PackedVector2Array()
	if raw is PackedVector2Array:
		return raw as PackedVector2Array
	if raw is PackedFloat32Array:
		var fa: PackedFloat32Array = raw as PackedFloat32Array
		var out_f: PackedVector2Array = PackedVector2Array()
		out_f.resize(fa.size())
		for i: int in range(fa.size()):
			var v: float = fa[i]
			out_f[i] = Vector2(v, v)
		return out_f
	if raw is AudioStreamWAV:
		var wav: AudioStreamWAV = raw as AudioStreamWAV
		var data: PackedByteArray = wav.data
		var out_w: PackedVector2Array = PackedVector2Array()
		if data.is_empty():
			return out_w
		var is_stereo: bool = wav.stereo
		if wav.format == AudioStreamWAV.FORMAT_16_BITS:
			var stride: int = 4 if is_stereo else 2
			var frame_count: int = int(floor(float(data.size()) / float(stride)))
			out_w.resize(frame_count)
			for i: int in range(frame_count):
				var off: int = i * stride
				var left_s: float = float(data.decode_s16(off)) / 32768.0
				var right_s: float = float(data.decode_s16(off + 2)) / 32768.0 if is_stereo else left_s
				out_w[i] = Vector2(left_s, right_s)
			return out_w
		if wav.format == AudioStreamWAV.FORMAT_8_BITS:
			var stride8: int = 2 if is_stereo else 1
			var frame_count8: int = int(floor(float(data.size()) / float(stride8)))
			out_w.resize(frame_count8)
			for i: int in range(frame_count8):
				var off8: int = i * stride8
				var left8: float = float(data.decode_s8(off8)) / 128.0
				var right8: float = float(data.decode_s8(off8 + 1)) / 128.0 if is_stereo else left8
				out_w[i] = Vector2(left8, right8)
			return out_w
		return out_w
	if raw is Array:
		var arr: Array = raw as Array
		var out_a: PackedVector2Array = PackedVector2Array()
		out_a.resize(arr.size())
		for i: int in range(arr.size()):
			var el: Variant = arr[i]
			if el is Vector2:
				out_a[i] = el as Vector2
			elif typeof(el) == TYPE_FLOAT or typeof(el) == TYPE_INT:
				var fv: float = float(el)
				out_a[i] = Vector2(fv, fv)
			else:
				return PackedVector2Array()
		return out_a
	return PackedVector2Array()


func _advance_mission_to_completion(mm: Node, mission_id: StringName, comp_cap: Dictionary, prev_comp_count: int, max_steps: int) -> bool:
	var step_cands: Array[StringName] = [
		&"complete_current_step",
		&"advance_step",
		&"advance_objective",
		&"complete_objective",
		&"notify_step_completed",
		&"complete_active_step",
	]
	var step_m: StringName = _find_first_method(mm, step_cands)
	if step_m != &"":
		var req_argc: int = _get_method_required_arg_count(mm, step_m)
		for _i: int in range(max_steps):
			if int(comp_cap.get("count", 0)) > prev_comp_count:
				return true
			if req_argc == 0:
				safe_call(mm, step_m, [], null)
			else:
				safe_call(mm, step_m, [mission_id], null)
			if int(comp_cap.get("count", 0)) > prev_comp_count:
				return true
		return int(comp_cap.get("count", 0)) > prev_comp_count

	var comp_cands: Array[StringName] = [&"complete_mission", &"finish_mission"]
	var comp_m: StringName = _find_first_method(mm, comp_cands)
	if comp_m != &"":
		var req_argc2: int = _get_method_required_arg_count(mm, comp_m)
		if req_argc2 == 0:
			safe_call(mm, comp_m, [], null)
		else:
			safe_call(mm, comp_m, [mission_id], null)
		return int(comp_cap.get("count", 0)) > prev_comp_count
	return false


func _scan_dir_for_mp4(dir_path: String, found_paths: Array[String], depth: int = 0) -> void:
	if depth > 6:
		return
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var entry: String = da.get_next()
	while not entry.is_empty():
		if entry != "." and entry != "..":
			var lower_entry: String = entry.to_lower()
			var child_path: String = dir_path.path_join(entry)
			if da.current_is_dir():
				if lower_entry != ".git" and lower_entry != ".godot" and lower_entry != ".tools":
					_scan_dir_for_mp4(child_path, found_paths, depth + 1)
			else:
				if lower_entry.ends_with(".mp4"):
					found_paths.append(child_path)
		entry = da.get_next()
	da.list_dir_end()


# =============================================================================
# Feature F18 — 6-Mission Story Campaign (M01-M06) + Dual Endings (6 Tests)
# =============================================================================

func _t1_f18_01_mission_catalog_registers_m01_to_m06() -> void:
	# Verify MissionCatalog.gd and all 6 canonical M01-M06 scripts exist and load cleanly.
	for path: String in CANONICAL_MISSION_SCRIPTS:
		if assert_file_exists(path, "Canonical mission script must exist: " + path):
			var res: Resource = load_res(path)
			assert_not_null(res, "Mission script must load cleanly: " + path)
			if res != null:
				assert_true(res is Script, "Loaded resource must be Script: " + path)

	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(mm, "MissionManager autoload must exist"):
		return

	var tokens: Dictionary = {}
	var mm_catalog_methods: Array[StringName] = [
		&"get_all_mission_ids",
		&"get_mission_ids",
		&"get_story_mission_ids",
		&"get_missions",
		&"get_catalog",
	]
	for m: StringName in mm_catalog_methods:
		if mm.has_method(m):
			_collect_tokens(safe_call(mm, m, [], null), tokens)

	var mm_props: Array[StringName] = [&"missions", &"mission_catalog", &"story_missions", &"MISSION_IDS"]
	for p: StringName in mm_props:
		if _has_prop(mm, p):
			_collect_tokens(mm.get(p), tokens)

	var catalog_res: Resource = load_res("res://missions/MissionCatalog.gd")
	if catalog_res is Script:
		var c_scr: Script = catalog_res as Script
		var cmap: Dictionary = c_scr.get_script_constant_map()
		_collect_tokens(cmap, tokens)
		var cat_methods: Array[StringName] = [&"get_all_mission_ids", &"get_mission_ids", &"get_missions", &"get_story_missions"]
		for cm: StringName in cat_methods:
			if c_scr.has_method(cm):
				_collect_tokens(c_scr.call(cm), tokens)
		if c_scr.can_instantiate():
			var cat_inst: Variant = c_scr.call(&"new")
			if cat_inst is Object:
				var cat_obj: Object = cat_inst as Object
				for cm2: StringName in cat_methods:
					if cat_obj.has_method(cm2):
						_collect_tokens(cat_obj.call(cm2), tokens)
				if cat_obj is Node:
					(cat_obj as Node).free()

	for m_id: StringName in CANONICAL_MISSION_IDS:
		var has_id: bool = tokens.has(String(m_id)) or tokens.has(String(m_id).to_lower())
		if not has_id and mm.has_method(&"has_mission"):
			has_id = bool(safe_call(mm, &"has_mission", [m_id], false))
		if not has_id and mm.has_method(&"get_mission"):
			has_id = safe_call(mm, &"get_mission", [m_id], null) != null
		assert_true(has_id, "MissionCatalog / MissionManager must register canonical mission ID: " + String(m_id))


func _t1_f18_02_mission_corona_hologram_and_area() -> void:
	var path: String = "res://entities/interactables/MissionCorona.tscn"
	if not assert_file_exists(path, "MissionCorona.tscn must exist"):
		return
	var corona: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(corona, "MissionCorona.tscn must instantiate cleanly"):
		return
	await step_frames(1)

	assert_true(has_mesh_geometry(corona), "MissionCorona must have non-empty MeshInstance3D geometry")
	assert_true(has_collision_shape(corona), "MissionCorona must have a valid CollisionShape3D")

	var areas: Array[Node] = find_nodes_by_class_or_name(corona, "Area3D")
	assert_ge(float(areas.size()), 1.0, "MissionCorona must contain an Area3D trigger")
	assert_true(_has_collision_layer_bit(corona, 0x80), "MissionCorona Area3D must include INTERACT_HACK layer (0x80)")

	var holo_mat: ShaderMaterial = _find_shader_material_by_path(corona, "hologram_ui.gdshader")
	assert_not_null(holo_mat, "MissionCorona must render with res://shaders/hologram_ui.gdshader")


func _t1_f18_03_m01_lifecycle_steps_and_rewards() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required") or not assert_not_null(mm, "MissionManager autoload required"):
		_restore_runtime_state(snap)
		return

	var start_cap: Dictionary = capture_signal(bus, &"mission_started")
	var obj_cap: Dictionary = capture_signal(bus, &"mission_objective_updated")
	var comp_cap: Dictionary = capture_signal(bus, &"mission_completed")

	var start_cands: Array[StringName] = [&"start_mission", &"begin_mission"]
	var start_m: StringName = _find_first_method(mm, start_cands)
	if start_m == &"":
		_disconnect_capture(start_cap)
		_disconnect_capture(obj_cap)
		_disconnect_capture(comp_cap)
		_restore_runtime_state(snap)
		fail("MissionManager missing start_mission() method")
		return

	var initial_grit: int = _get_grit_tokens(gs)
	var started_var: Variant = safe_call(mm, start_m, [&"M01_dead_week_wakeup"], false)
	await step_frames(2)

	if typeof(started_var) == TYPE_BOOL:
		assert_true(bool(started_var), "MissionManager.start_mission(&\"M01_dead_week_wakeup\") must return true")
	assert_ge(float(int(start_cap.get("count", 0))), 1.0, "EventBus.mission_started must emit when M01 starts")
	var start_last: Variant = start_cap.get("last_args", [])
	if start_last is Array and not (start_last as Array).is_empty():
		assert_eq(StringName(str((start_last as Array)[0])), &"M01_dead_week_wakeup", "mission_started arg[0] must be M01_dead_week_wakeup")

	var completed: bool = _advance_mission_to_completion(mm, &"M01_dead_week_wakeup", comp_cap, 0, 8)
	await step_frames(2)

	var obj_count: int = int(obj_cap.get("count", 0))
	var comp_count: int = int(comp_cap.get("count", 0))
	var comp_last: Variant = comp_cap.get("last_args", [])
	var final_grit: int = _get_grit_tokens(gs)

	_disconnect_capture(start_cap)
	_disconnect_capture(obj_cap)
	_disconnect_capture(comp_cap)
	_restore_runtime_state(snap)

	assert_true(completed, "M01_dead_week_wakeup must advance through its 5 steps and complete")
	assert_ge(float(obj_count), 1.0, "EventBus.mission_objective_updated must emit during M01 step progression")
	assert_ge(float(comp_count), 1.0, "EventBus.mission_completed must emit on M01 completion")
	if comp_last is Array and (comp_last as Array).size() >= 2:
		assert_eq(StringName(str((comp_last as Array)[0])), &"M01_dead_week_wakeup", "mission_completed arg[0] must be M01_dead_week_wakeup")
		assert_eq(int((comp_last as Array)[1]), 250, "M01 canonical reward_credits must be 250 Grit Tokens")
	if initial_grit >= 0 and final_grit >= 0:
		assert_ge(float(final_grit - initial_grit), 250.0, "GameState Grit Tokens must increment by at least +250 on M01 completion")


func _t1_f18_04_m02_to_m05_progression_and_unlocks() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required") or not assert_not_null(mm, "MissionManager autoload required"):
		_restore_runtime_state(snap)
		return

	var start_cands: Array[StringName] = [&"start_mission", &"begin_mission"]
	var start_m: StringName = _find_first_method(mm, start_cands)
	if start_m == &"":
		_restore_runtime_state(snap)
		fail("MissionManager missing start_mission() method")
		return

	var start_cap: Dictionary = capture_signal(bus, &"mission_started")
	var comp_cap: Dictionary = capture_signal(bus, &"mission_completed")

	# Ensure M01 prerequisite is satisfied before testing M02-M05 progression.
	_unlock_for_save_test(gs, "mission", &"M01_dead_week_wakeup")

	var sequence: Array[Dictionary] = [
		{"id": &"M02_grand_theft_boilermaker", "reward": 500},
		{"id": &"M03_silent_study_walc", "reward": 750},
		{"id": &"M04_midnight_fountain_run", "reward": 1000},
		{"id": &"M05_zero_day_lawson", "reward": 1500},
	]

	for entry: Dictionary in sequence:
		var m_id: StringName = entry["id"] as StringName
		var exp_reward: int = int(entry["reward"])
		var prev_starts: int = int(start_cap.get("count", 0))
		var prev_comps: int = int(comp_cap.get("count", 0))
		safe_call(mm, start_m, [m_id], false)
		await step_frames(1)
		assert_gt(float(int(start_cap.get("count", 0))), float(prev_starts), "mission_started must emit for " + String(m_id))
		var ok_done: bool = _advance_mission_to_completion(mm, m_id, comp_cap, prev_comps, 10)
		await step_frames(1)
		assert_true(ok_done, "Mission must complete cleanly: " + String(m_id))
		var last_c: Variant = comp_cap.get("last_args", [])
		if ok_done and last_c is Array and (last_c as Array).size() >= 2:
			assert_eq(StringName(str((last_c as Array)[0])), m_id, "mission_completed ID mismatch for " + String(m_id))
			assert_eq(int((last_c as Array)[1]), exp_reward, "Canonical Grit reward mismatch for " + String(m_id))

	var has_cryo: bool = _is_item_unlocked(gs, "weapon", &"cryo_scatter_12")
	var has_iff: bool = _is_item_unlocked(gs, "quickhack", &"hack_iff_frenzy")
	var has_railgun: bool = _is_item_unlocked(gs, "weapon", &"lorentz_railgun")
	var has_special: bool = _is_item_unlocked(gs, "vehicle", &"veh_boilermaker_special")

	_disconnect_capture(start_cap)
	_disconnect_capture(comp_cap)
	_restore_runtime_state(snap)

	assert_true(has_cryo, "Completing M02 must unlock cryo_scatter_12 in GameState")
	assert_true(has_iff, "Completing M03 must unlock Tier-2 quickhack hack_iff_frenzy in GameState")
	assert_true(has_railgun, "Completing M04 must unlock lorentz_railgun in GameState")
	assert_true(has_special, "Completing M05 must unlock veh_boilermaker_special in GameState")


func _t1_f18_05_m06_ending_a_hard_reset() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required") or not assert_not_null(mm, "MissionManager autoload required"):
		_restore_runtime_state(snap)
		return

	var end_cap: Dictionary = capture_signal(bus, &"ending_triggered")
	var start_cands: Array[StringName] = [&"start_mission", &"begin_mission"]
	var start_m: StringName = _find_first_method(mm, start_cands)
	if start_m != &"":
		safe_call(mm, start_m, [&"M06_under_the_bell_tower"], null)
		await step_frames(1)

	var end_cands: Array[StringName] = [&"trigger_ending", &"select_ending", &"choose_ending", &"complete_ending"]
	var end_m: StringName = _find_first_method(mm, end_cands)
	if end_m == &"":
		_disconnect_capture(end_cap)
		_restore_runtime_state(snap)
		fail("MissionManager missing ending selection method (trigger_ending/select_ending/choose_ending)")
		return

	safe_call(mm, end_m, [&"ending_a_hard_reset"], null)
	await step_frames(2)

	var end_count: int = int(end_cap.get("count", 0))
	var end_last: Variant = end_cap.get("last_args", [])
	var stored_ending: StringName = _get_active_ending_id(gs)

	var panopticon_disabled: bool = (
		_get_mission_flag_bool(gs, "curse_disabled")
		or _get_mission_flag_bool(gs, "panopticon_disabled")
		or _get_mission_flag_bool(gs, "bell_tower_extinguished")
	)
	var gs_dis_props: Array[StringName] = [&"panopticon_disabled", &"bell_tower_extinguished", &"curse_disabled"]
	for p: StringName in gs_dis_props:
		if _has_prop(gs, p) and bool(gs.get(p)):
			panopticon_disabled = true
	var gs_act_props: Array[StringName] = [&"panopticon_active", &"bell_tower_curse_enabled", &"curse_protocol_active"]
	for p2: StringName in gs_act_props:
		if _has_prop(gs, p2) and not bool(gs.get(p2)):
			panopticon_disabled = true
	if not panopticon_disabled and director != null:
		var dir_dis_m: Array[StringName] = [&"is_panopticon_disabled", &"is_curse_disabled"]
		var dm: StringName = _find_first_method(director, dir_dis_m)
		if dm != &"" and bool(safe_call(director, dm, [], false)):
			panopticon_disabled = true
		var dir_act_m: Array[StringName] = [&"is_panopticon_active", &"is_curse_enabled"]
		var am: StringName = _find_first_method(director, dir_act_m)
		if am != &"" and not bool(safe_call(director, am, [], true)):
			panopticon_disabled = true
		if _has_prop(director, &"panopticon_disabled") and bool(director.get(&"panopticon_disabled")):
			panopticon_disabled = true
		if _has_prop(director, &"panopticon_active") and not bool(director.get(&"panopticon_active")):
			panopticon_disabled = true

	_disconnect_capture(end_cap)
	_restore_runtime_state(snap)

	assert_ge(float(end_count), 1.0, "EventBus.ending_triggered must emit for Ending A")
	if end_last is Array and not (end_last as Array).is_empty():
		assert_eq(StringName(str((end_last as Array)[0])), &"ending_a_hard_reset", "ending_triggered arg[0] must be ending_a_hard_reset")
	assert_eq(stored_ending, &"ending_a_hard_reset", "GameState must persist ending_a_hard_reset")
	assert_true(panopticon_disabled, "Ending A (Hard Reset) must extinguish Bell Tower Panopticon / Curse Protocol")


func _t1_f18_06_m06_ending_b_root_access() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(gs, "GameState autoload required") or not assert_not_null(mm, "MissionManager autoload required"):
		_restore_runtime_state(snap)
		return

	var end_cap: Dictionary = capture_signal(bus, &"ending_triggered")
	var start_cands: Array[StringName] = [&"start_mission", &"begin_mission"]
	var start_m: StringName = _find_first_method(mm, start_cands)
	if start_m != &"":
		safe_call(mm, start_m, [&"M06_under_the_bell_tower"], null)
		await step_frames(1)

	var end_cands: Array[StringName] = [&"trigger_ending", &"select_ending", &"choose_ending", &"complete_ending"]
	var end_m: StringName = _find_first_method(mm, end_cands)
	if end_m == &"":
		_disconnect_capture(end_cap)
		_restore_runtime_state(snap)
		fail("MissionManager missing ending selection method (trigger_ending/select_ending/choose_ending)")
		return

	safe_call(mm, end_m, [&"ending_b_root_access"], null)
	await step_frames(2)

	var end_count: int = int(end_cap.get("count", 0))
	var end_last: Variant = end_cap.get("last_args", [])
	var stored_ending: StringName = _get_active_ending_id(gs)

	var provost_unlocked: bool = (
		_get_mission_flag_bool(gs, "provost_wheel_unlocked")
		or _get_mission_flag_bool(gs, "provost_command_wheel_unlocked")
		or _get_mission_flag_bool(gs, "provost_sandbox_unlocked")
	)
	var prov_m_cands: Array[StringName] = [&"is_provost_unlocked", &"has_provost_command_wheel", &"is_provost_wheel_unlocked"]
	var pm: StringName = _find_first_method(gs, prov_m_cands)
	if pm != &"" and bool(safe_call(gs, pm, [], false)):
		provost_unlocked = true
	var prov_p_cands: Array[StringName] = [&"provost_wheel_unlocked", &"provost_command_wheel_unlocked", &"provost_sandbox_unlocked", &"is_provost"]
	for pp: StringName in prov_p_cands:
		if _has_prop(gs, pp) and bool(gs.get(pp)):
			provost_unlocked = true

	_disconnect_capture(end_cap)
	_restore_runtime_state(snap)

	assert_ge(float(end_count), 1.0, "EventBus.ending_triggered must emit for Ending B")
	if end_last is Array and not (end_last as Array).is_empty():
		assert_eq(StringName(str((end_last as Array)[0])), &"ending_b_root_access", "ending_triggered arg[0] must be ending_b_root_access")
	assert_eq(stored_ending, &"ending_b_root_access", "GameState must persist ending_b_root_access")
	assert_true(provost_unlocked, "Ending B (Root Access) must unlock the Provost Command Wheel / Provost Sandbox")


# =============================================================================
# Feature F19 — Free-Roam Sandbox Mode & 4 Repeatable Side Activities (5 Tests)
# =============================================================================

func _t1_f19_01_freeroam_mode_immediate_unlocks() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	if not assert_not_null(gs, "GameState autoload required") or not assert_not_null(mm, "MissionManager autoload required"):
		_restore_runtime_state(snap)
		return

	var fr_cands: Array[StringName] = [
		&"start_freeroam",
		&"reset_for_freeroam",
		&"start_free_roam",
		&"enter_free_roam",
		&"launch_free_roam",
		&"enable_free_roam",
		&"reset_for_free_roam",
	]
	var mm_fr: StringName = _find_first_method(mm, fr_cands)
	var gs_fr: StringName = _find_first_method(gs, fr_cands)
	if mm_fr != &"":
		safe_call(mm, mm_fr, [], null)
	elif gs_fr != &"":
		safe_call(gs, gs_fr, [], null)
	else:
		_restore_runtime_state(snap)
		fail("Neither MissionManager nor GameState exposes a Free-Roam launch method (start_freeroam/reset_for_freeroam/start_free_roam)")
		return
	await step_frames(1)

	var fr_flag: bool = false
	var fr_m_cands: Array[StringName] = [&"is_freeroam", &"is_freeroam_active", &"is_free_roam_active", &"is_free_roam"]
	var gm: StringName = _find_first_method(gs, fr_m_cands)
	if gm != &"" and bool(safe_call(gs, gm, [], false)):
		fr_flag = true
	var fr_p_cands: Array[StringName] = [&"is_freeroam", &"freeroam_mode", &"freeroam_enabled", &"is_free_roam", &"free_roam_mode", &"free_roam_enabled"]
	for fp: StringName in fr_p_cands:
		if _has_prop(gs, fp) and bool(gs.get(fp)):
			fr_flag = true
	if not fr_flag and _has_prop(gs, &"game_mode"):
		fr_flag = str(gs.get(&"game_mode")).to_lower().contains("free")

	var weapons_ok: Dictionary = {}
	for wid: StringName in CANONICAL_WEAPON_IDS:
		weapons_ok[String(wid)] = _is_item_unlocked(gs, "weapon", wid)

	var hacks_ok: Dictionary = {}
	for hid: StringName in CANONICAL_QUICKHACK_IDS:
		hacks_ok[String(hid)] = _is_item_unlocked(gs, "quickhack", hid)

	var garage_ok: bool = (
		_get_mission_flag_bool(gs, "garage_unlocked")
		or _get_mission_flag_bool(gs, "knoy_garage_unlocked")
	)
	var gar_p: Array[StringName] = [&"garage_unlocked", &"knoy_garage_unlocked"]
	for gp: StringName in gar_p:
		if _has_prop(gs, gp) and bool(gs.get(gp)):
			garage_ok = true
	if not garage_ok and gs.has_method(&"is_garage_unlocked"):
		garage_ok = bool(safe_call(gs, &"is_garage_unlocked", [], false))
	if not garage_ok:
		garage_ok = _is_item_unlocked(gs, "vehicle", &"veh_boilermaker_special")

	_restore_runtime_state(snap)

	assert_true(fr_flag, "Free-Roam mode flag must be active after starting Free-Roam Sandbox")
	for wid2: StringName in CANONICAL_WEAPON_IDS:
		assert_true(bool(weapons_ok.get(String(wid2), false)), "Free-Roam must immediately unlock weapon: " + String(wid2))
	for hid2: StringName in CANONICAL_QUICKHACK_IDS:
		assert_true(bool(hacks_ok.get(String(hid2), false)), "Free-Roam must immediately unlock quickhack: " + String(hid2))
	assert_true(garage_ok, "Free-Roam must immediately unlock Knoy Garage / full vehicle roster")


func _t1_f19_02_side_grand_prix_three_circuits() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var path: String = "res://missions/FreeRoamActivities.gd"
	if not assert_file_exists(path, "FreeRoamActivities.gd must exist"):
		_restore_runtime_state(snap)
		return
	var obj: Object = _instantiate_script_object(path, get_test_sandbox())
	if not assert_not_null(obj, "FreeRoamActivities.gd must load and instantiate cleanly"):
		_restore_runtime_state(snap)
		return

	var gs: Node = get_autoload(&"GameState")
	var tokens: Dictionary = {}
	var scr: Script = load_res(path) as Script
	if scr != null:
		_collect_tokens(scr.get_script_constant_map(), tokens)
	var get_cands: Array[StringName] = [&"get_activity", &"get_side_activity", &"get_circuits", &"get_grand_prix_circuits", &"get_all_activities"]
	for gm: StringName in get_cands:
		if obj.has_method(gm):
			var argc: int = _get_method_arg_count(obj, gm)
			if argc == 0:
				_collect_tokens(safe_call(obj, gm, [], null), tokens)
			else:
				_collect_tokens(safe_call(obj, gm, [&"side_grand_prix"], null), tokens)

	var circuits_count: int = 0
	var count_m: StringName = _find_first_method(obj, [&"get_grand_prix_circuits", &"get_circuits"])
	if count_m != &"":
		var c_res: Variant = safe_call(obj, count_m, [], null)
		if c_res is Array:
			circuits_count = (c_res as Array).size()
		elif c_res is Dictionary:
			circuits_count = (c_res as Dictionary).size()
	elif obj.has_method(&"get_activity"):
		var act_v: Variant = safe_call(obj, &"get_activity", [&"side_grand_prix"], null)
		if act_v is Dictionary:
			var sub: Variant = (act_v as Dictionary).get("circuits", (act_v as Dictionary).get("variants", []))
			if sub is Array:
				circuits_count = (sub as Array).size()

	assert_true(tokens.has("side_grand_prix"), "FreeRoamActivities must define canonical &'side_grand_prix'")
	var has_perim: bool = tokens.has("perimeter loop") or tokens.has("the perimeter loop") or _tokens_contain_substr(tokens, "perimeter")
	var has_slalom: bool = tokens.has("mall slalom") or _tokens_contain_substr(tokens, "slalom")
	var has_smash: bool = tokens.has("locomotive smash run") or _tokens_contain_substr(tokens, "smash")
	assert_true(has_perim and has_slalom and has_smash, "side_grand_prix must define all 3 canonical circuits (Perimeter Loop, Mall Slalom, Locomotive Smash Run)")
	if circuits_count > 0:
		assert_ge(float(circuits_count), 3.0, "side_grand_prix must expose >= 3 circuits")

	var start_m: StringName = _find_first_method(obj, [&"start_activity", &"start_side_activity", &"start_grand_prix"])
	var comp_m: StringName = _find_first_method(obj, [&"complete_activity", &"complete_side_activity", &"finish_activity", &"complete_grand_prix"])
	if start_m == &"" or comp_m == &"":
		_restore_runtime_state(snap)
		fail("FreeRoamActivities must provide start and completion methods for side_grand_prix")
		return

	var grit_before: int = _get_grit_tokens(gs)
	var s_argc: int = _get_method_arg_count(obj, start_m)
	var started: Variant = safe_call(obj, start_m, [&"side_grand_prix"] if s_argc >= 1 else [], false)
	if typeof(started) == TYPE_BOOL:
		assert_true(bool(started), "Starting side_grand_prix trial must succeed")

	var c_argc: int = _get_method_arg_count(obj, comp_m)
	var comp_ret: Variant = safe_call(obj, comp_m, [&"side_grand_prix"] if c_argc >= 1 else [], null)
	var grit_after: int = _get_grit_tokens(gs)

	var reward_ok: bool = false
	if grit_before >= 0 and grit_after > grit_before:
		reward_ok = true
	elif typeof(comp_ret) == TYPE_INT and int(comp_ret) > 0:
		reward_ok = true
	elif comp_ret is Dictionary and int((comp_ret as Dictionary).get("reward", (comp_ret as Dictionary).get("grit_tokens", 0))) > 0:
		reward_ok = true

	_restore_runtime_state(snap)
	assert_true(reward_ok, "Completing side_grand_prix trial must grant positive Grit Token reward")


func _t1_f19_03_side_rootkit_relay_four_courses() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var path: String = "res://missions/FreeRoamActivities.gd"
	if not assert_file_exists(path, "FreeRoamActivities.gd must exist"):
		_restore_runtime_state(snap)
		return
	var obj: Object = _instantiate_script_object(path, get_test_sandbox())
	if not assert_not_null(obj, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_runtime_state(snap)
		return

	var tokens: Dictionary = {}
	var scr: Script = load_res(path) as Script
	if scr != null:
		_collect_tokens(scr.get_script_constant_map(), tokens)

	var courses_count: int = 0
	var rotation_sec: float = -1.0
	var course_m: StringName = _find_first_method(obj, [&"get_rootkit_courses", &"get_relay_courses", &"get_activity", &"get_side_activity"])
	if course_m != &"":
		var argc: int = _get_method_arg_count(obj, course_m)
		var res: Variant = safe_call(obj, course_m, [&"side_rootkit_relay"] if argc >= 1 else [], null)
		_collect_tokens(res, tokens)
		if res is Array:
			courses_count = (res as Array).size()
		elif res is Dictionary:
			var d: Dictionary = res as Dictionary
			var sub: Variant = d.get("courses", d.get("variants", d.get("runs", [])))
			if sub is Array:
				courses_count = (sub as Array).size()
			var rot_v: Variant = d.get("rotation_sec", d.get("duo_seed_rotation_sec", d.get("seed_rotation_sec", d.get("timer_sec", -1.0))))
			if typeof(rot_v) == TYPE_FLOAT or typeof(rot_v) == TYPE_INT:
				rotation_sec = float(rot_v)

	if rotation_sec < 0.0:
		var rot_prop: Variant = _get_first_prop(obj, [&"duo_seed_rotation_sec", &"relay_rotation_sec", &"seed_rotation_sec"], -1.0)
		rotation_sec = float(rot_prop)
	if rotation_sec < 0.0 and scr != null:
		var cmap: Dictionary = scr.get_script_constant_map()
		for ck: String in ["DUO_SEED_ROTATION_SEC", "RELAY_ROTATION_SEC", "ROOTKIT_ROTATION_SEC"]:
			if cmap.has(ck):
				rotation_sec = float(cmap[ck])
				break

	assert_true(tokens.has("side_rootkit_relay"), "FreeRoamActivities must define canonical &'side_rootkit_relay'")
	assert_ge(float(courses_count), 4.0, "side_rootkit_relay must define >= 4 timed parkour relay courses")
	assert_approx(rotation_sec, 30.0, 1.0, "side_rootkit_relay Duo seed rotation window must be 30.0s")

	var start_m: StringName = _find_first_method(obj, [&"start_activity", &"start_side_activity", &"start_rootkit_relay"])
	var adv_m: StringName = _find_first_method(obj, [&"advance_relay_node", &"hack_relay_node", &"advance_activity_step", &"complete_activity_step", &"complete_activity"])
	if start_m == &"" or adv_m == &"":
		_restore_runtime_state(snap)
		fail("FreeRoamActivities must expose start and relay node progression methods for side_rootkit_relay")
		return

	var s_argc: int = _get_method_arg_count(obj, start_m)
	var ok_start: Variant = safe_call(obj, start_m, [&"side_rootkit_relay"] if s_argc >= 1 else [], false)
	if typeof(ok_start) == TYPE_BOOL:
		assert_true(bool(ok_start), "Starting side_rootkit_relay course must succeed")

	var a_argc: int = _get_method_arg_count(obj, adv_m)
	var adv_ok: Variant = safe_call(obj, adv_m, [&"side_rootkit_relay"] if a_argc >= 1 else [], false)
	if typeof(adv_ok) == TYPE_BOOL:
		assert_true(bool(adv_ok), "Advancing side_rootkit_relay chain node must succeed cleanly")

	_restore_runtime_state(snap)


func _t1_f19_04_side_swarm_bounty_and_cryo_drop() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var path: String = "res://missions/FreeRoamActivities.gd"
	if not assert_file_exists(path, "FreeRoamActivities.gd must exist"):
		_restore_runtime_state(snap)
		return
	var obj: Object = _instantiate_script_object(path, get_test_sandbox())
	if not assert_not_null(obj, "FreeRoamActivities.gd must instantiate cleanly"):
		_restore_runtime_state(snap)
		return

	var gs: Node = get_autoload(&"GameState")
	var tokens: Dictionary = {}
	var scr: Script = load_res(path) as Script
	if scr != null:
		_collect_tokens(scr.get_script_constant_map(), tokens)
	for m_name: StringName in [&"get_all_activities", &"get_swarm_bounties", &"get_bounty_targets"]:
		if obj.has_method(m_name):
			_collect_tokens(safe_call(obj, m_name, [], null), tokens)
	if obj.has_method(&"get_activity"):
		_collect_tokens(safe_call(obj, &"get_activity", [&"side_swarm_bounty"], null), tokens)
		_collect_tokens(safe_call(obj, &"get_activity", [&"side_cryo_drop"], null), tokens)

	assert_true(tokens.has("side_swarm_bounty"), "FreeRoamActivities must define &'side_swarm_bounty'")
	assert_true(tokens.has("side_cryo_drop"), "FreeRoamActivities must define &'side_cryo_drop'")
	assert_true(_tokens_contain_substr(tokens, "unit-2k2"), "side_swarm_bounty must include named elite UNIT-2K2")
	assert_true(_tokens_contain_substr(tokens, "chef-bot-9"), "side_swarm_bounty must include named elite CHEF-BOT-9")
	assert_true(_tokens_contain_substr(tokens, "dean-walker"), "side_swarm_bounty must include named elite DEAN-WALKER")

	var start_m: StringName = _find_first_method(obj, [&"start_activity", &"start_side_activity", &"trigger_cryo_drop"])
	var comp_m: StringName = _find_first_method(obj, [&"complete_activity", &"complete_side_activity", &"finish_activity", &"complete_cryo_drop"])
	if start_m == &"" or comp_m == &"":
		_restore_runtime_state(snap)
		fail("FreeRoamActivities must provide start and complete methods for side_cryo_drop")
		return

	var grit_before: int = _get_grit_tokens(gs)
	var ram_before: float = float(_get_first_prop(gs, [&"max_cyber_ram", &"max_ram"], 8.0))

	var s_argc: int = _get_method_arg_count(obj, start_m)
	safe_call(obj, start_m, [&"side_cryo_drop"] if s_argc >= 1 else [], false)
	var c_argc: int = _get_method_arg_count(obj, comp_m)
	var comp_ret: Variant = safe_call(obj, comp_m, [&"side_cryo_drop"] if c_argc >= 1 else [], null)

	var grit_after: int = _get_grit_tokens(gs)
	var ram_after: float = float(_get_first_prop(gs, [&"max_cyber_ram", &"max_ram"], 8.0))

	var rewarded: bool = (grit_before >= 0 and grit_after > grit_before) or (ram_after > ram_before)
	if not rewarded and typeof(comp_ret) == TYPE_INT and int(comp_ret) > 0:
		rewarded = true
	elif not rewarded and comp_ret is Dictionary:
		var d: Dictionary = comp_ret as Dictionary
		if int(d.get("reward", d.get("grit_tokens", 0))) > 0 or float(d.get("ram_bonus", 0.0)) > 0.0:
			rewarded = true

	_restore_runtime_state(snap)
	assert_true(rewarded, "Completing side_cryo_drop must award Grit Tokens and/or Max Cyber-RAM upgrade")


func _t1_f19_05_provost_command_wheel_actions() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var gs: Node = get_autoload(&"GameState")
	var mm: Node = get_autoload(&"MissionManager")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(gs, "GameState autoload required") or not assert_not_null(mm, "MissionManager autoload required"):
		_restore_runtime_state(snap)
		return

	var end_m: StringName = _find_first_method(mm, [&"trigger_ending", &"select_ending", &"choose_ending", &"complete_ending"])
	if end_m != &"":
		safe_call(mm, end_m, [&"ending_b_root_access"], null)
	else:
		_set_active_ending_id(gs, &"ending_b_root_access")
		if gs.has_method(&"set_mission_flag"):
			safe_call(gs, &"set_mission_flag", ["provost_wheel_unlocked", true], null)
		_set_first_prop(gs, [&"provost_wheel_unlocked", &"provost_command_wheel_unlocked"], true)

	var fr_obj: Object = _instantiate_script_object("res://missions/FreeRoamActivities.gd", get_test_sandbox())
	var providers: Array[Object] = []
	if fr_obj != null:
		providers.append(fr_obj)
	if director != null:
		providers.append(director)
	if mm != null:
		providers.append(mm)
	var menu_obj: Object = _instantiate_script_object("res://ui/MenusOverlay.gd", get_test_sandbox())
	if menu_obj != null:
		providers.append(menu_obj)

	var summon_ok: bool = _invoke_provost_action(
		providers,
		[&"provost_summon_bodyguards", &"summon_gold_star_stalkers", &"summon_star_stalkers"],
		[&"summon_bodyguards", &"summon_gold_star_stalkers", &"gold_star_stalkers"]
	)
	var loco_ok: bool = _invoke_provost_action(
		providers,
		[&"provost_call_locomotive", &"call_locomotive_vii", &"summon_locomotive_vii"],
		[&"call_locomotive", &"call_locomotive_vii", &"locomotive_vii"]
	)
	var cryo_ok: bool = _invoke_provost_action(
		providers,
		[&"provost_cryo_eruption", &"trigger_cryo_eruption", &"trigger_fountain_cryo_eruption"],
		[&"cryo_eruption", &"trigger_cryo_eruption", &"fountain_cryo_eruption"]
	)

	_restore_runtime_state(snap)

	assert_true(summon_ok, "Ending B Provost Command Wheel must execute friendly Gold Star-Stalker bodyguard summon")
	assert_true(loco_ok, "Ending B Provost Command Wheel must execute Locomotive VII vehicle call")
	assert_true(cryo_ok, "Ending B Provost Command Wheel must execute remote Engineering Fountain cryo-eruption")


func _invoke_provost_action(providers: Array[Object], direct_methods: Array[StringName], cmd_ids: Array[StringName]) -> bool:
	for prov: Object in providers:
		if prov == null or not is_instance_valid(prov):
			continue
		var dm: StringName = _find_first_method(prov, direct_methods)
		if dm != &"":
			var ret_type: int = _get_method_return_type(prov, dm)
			var res: Variant = safe_call(prov, dm, [], false)
			if typeof(res) == TYPE_BOOL:
				if bool(res):
					return true
			elif res != null:
				return true
			elif ret_type == TYPE_NIL:
				return true
		var exec_m: StringName = _find_first_method(prov, [&"execute_provost_command", &"trigger_provost_command", &"invoke_provost_command"])
		if exec_m != &"":
			for cid: StringName in cmd_ids:
				var res2: Variant = safe_call(prov, exec_m, [cid], false)
				if typeof(res2) == TYPE_BOOL and bool(res2):
					return true
				if typeof(res2) != TYPE_BOOL and res2 != null:
					return true
	return false


func _tokens_contain_substr(tokens: Dictionary, needle_lower: String) -> bool:
	for k: Variant in tokens.keys():
		if str(k).to_lower().contains(needle_lower):
			return true
	return false


# =============================================================================
# Feature F20 — Knoy/BIDC Garage, Doors, Terminals, Props & 10 Audio Logs (5 Tests)
# =============================================================================

func _t1_f20_01_knoy_garage_bay_repair_heat_upgrades() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var garage_path: String = "res://entities/interactables/KnoyGarageBay.tscn"
	if not assert_file_exists(garage_path, "KnoyGarageBay.tscn must exist"):
		_restore_runtime_state(snap)
		return
	var garage: Node = instantiate_scene(garage_path, sandbox)
	if not assert_not_null(garage, "KnoyGarageBay.tscn must instantiate cleanly"):
		_restore_runtime_state(snap)
		return

	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	var director: Node = get_autoload(&"CampusDirector")
	if not assert_not_null(bus, "EventBus required") or not assert_not_null(gs, "GameState required") or not assert_not_null(director, "CampusDirector required"):
		_restore_runtime_state(snap)
		return

	# Check canonical Knoy Garage coordinate (+250, 0, -140) on script constant or property if defined.
	var g_scr_var: Variant = garage.get_script()
	if g_scr_var is Script:
		var cmap: Dictionary = (g_scr_var as Script).get_script_constant_map()
		for ck: String in ["CANONICAL_POSITION", "GARAGE_POSITION", "GARAGE_POS"]:
			if cmap.has(ck) and cmap[ck] is Vector3:
				assert_vec3_approx(cmap[ck] as Vector3, Vector3(250.0, 0.0, -140.0), 1.0, "KnoyGarageBay canonical coord must be (+250, 0, -140)")
				break
	assert_true(has_mesh_geometry(garage) or has_collision_shape(garage), "KnoyGarageBay must have geometry or trigger collider")

	var veh: Node = instantiate_scene("res://entities/vehicles/StarshipCarrier.tscn", sandbox)
	if not assert_not_null(veh, "StarshipCarrier.tscn required to test KnoyGarageBay vehicle service"):
		_restore_runtime_state(snap)
		return
	await step_physics(2)

	# Damage vehicle to 50% hull, set Heat to 2 stars (250.0), fund 500 Grit Tokens.
	var max_hull: float = float(_get_first_prop(veh, [&"max_hull_hp", &"max_hp", &"max_health"], 650.0))
	var dmg_m: StringName = _find_first_method(veh, [&"take_damage", &"apply_damage", &"damage"])
	if dmg_m != &"":
		safe_call(veh, dmg_m, [max_hull * 0.5], null)
	else:
		_set_first_prop(veh, [&"hull_hp", &"hp", &"health"], max_hull * 0.5)
	assert_true(_set_campus_heat(director, 250.0), "CampusDirector / GameState must allow seeding 2-star Heat (250.0) before KnoyGarageBay entry")
	assert_eq(_get_campus_heat_stars(director), 2, "Heat must be exactly 2 stars before invoking KnoyGarageBay service_vehicle")
	_set_grit_tokens(gs, 500)

	var garage_cap: Dictionary = capture_signal(bus, &"garage_opened")
	var grit_cap: Dictionary = capture_signal(bus, &"grit_tokens_changed")

	var service_m: StringName = _find_first_method(garage, [&"service_vehicle", &"enter_garage", &"open_garage", &"on_vehicle_entered", &"repair_and_clear"])
	if service_m == &"":
		_disconnect_capture(garage_cap)
		_disconnect_capture(grit_cap)
		_restore_runtime_state(snap)
		fail("KnoyGarageBay missing vehicle entry/service method (service_vehicle/enter_garage/open_garage)")
		return

	var svc_argc: int = _get_method_arg_count(garage, service_m)
	if svc_argc >= 1:
		safe_call(garage, service_m, [veh], null)
	else:
		safe_call(garage, service_m, [], null)
	await step_frames(2)

	var hull_after: float = float(_get_first_prop(veh, [&"hull_hp", &"hp", &"health"], -1.0))
	var hull_ratio_after: float = -1.0
	if veh.has_method(&"get_hull_ratio"):
		hull_ratio_after = float(safe_call(veh, &"get_hull_ratio", [], -1.0))
	elif max_hull > 0.0 and hull_after >= 0.0:
		hull_ratio_after = hull_after / max_hull

	var heat_stars_after: int = _get_campus_heat_stars(director)
	var heat_score_after: float = _get_campus_heat_score(director)
	var veh_registered: bool = _is_item_unlocked(gs, "vehicle", &"veh_turbo_gator")

	# Purchase an upgrade with Grit Tokens
	var grit_before_buy: int = _get_grit_tokens(gs)
	var buy_m: StringName = _find_first_method(garage, [&"purchase_upgrade", &"buy_upgrade", &"apply_upgrade"])
	var buy_ok: bool = false
	if buy_m != &"":
		var upgrade_ids: Array[StringName] = [&"snowplow", &"ln2_nitrous", &"faraday_cage", &"armor_plate", &"turbo_boost"]
		if garage.has_method(&"get_available_upgrades"):
			var av_v: Variant = safe_call(garage, &"get_available_upgrades", [], null)
			if av_v is Array and not (av_v as Array).is_empty():
				var first_u: Variant = (av_v as Array)[0]
				if first_u is Dictionary and (first_u as Dictionary).has("id"):
					upgrade_ids.push_front(StringName(str((first_u as Dictionary)["id"])))
				elif typeof(first_u) == TYPE_STRING or typeof(first_u) == TYPE_STRING_NAME:
					upgrade_ids.push_front(StringName(str(first_u)))
		for uid: StringName in upgrade_ids:
			var b_ret: Variant = safe_call(garage, buy_m, [uid], false)
			if typeof(b_ret) == TYPE_BOOL and bool(b_ret):
				buy_ok = true
				break
	await step_frames(1)

	var grit_after_buy: int = _get_grit_tokens(gs)
	var garage_sig_count: int = int(garage_cap.get("count", 0))
	var grit_sig_count: int = int(grit_cap.get("count", 0))

	_disconnect_capture(garage_cap)
	_disconnect_capture(grit_cap)
	_restore_runtime_state(snap)

	assert_ge(float(garage_sig_count), 1.0, "EventBus.garage_opened must emit when entering KnoyGarageBay")
	assert_approx(hull_ratio_after, 1.0, 0.02, "KnoyGarageBay must repair vehicle hull to 100%")
	assert_true(heat_stars_after == 0 and (heat_score_after < 0.0 or heat_score_after < 50.0), "KnoyGarageBay must clear 1-2 star Heat to 0 stars")
	assert_true(veh_registered, "KnoyGarageBay must register entered vehicle to player call menu")
	assert_true(buy_ok, "KnoyGarageBay must support purchasing an upgrade with 500 Grit Tokens")
	assert_lt(float(grit_after_buy), float(grit_before_buy), "Purchasing garage upgrade must deduct Grit Tokens")
	assert_ge(float(grit_sig_count), 1.0, "Purchasing garage upgrade must emit EventBus.grit_tokens_changed")


func _t1_f20_02_boiler_key_door_lock_and_spoof() -> void:
	var path: String = "res://entities/interactables/BoilerKeyDoor.tscn"
	if not assert_file_exists(path, "BoilerKeyDoor.tscn must exist"):
		return
	var door: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(door, "BoilerKeyDoor.tscn must instantiate cleanly"):
		return
	await step_frames(1)

	assert_true(has_mesh_geometry(door), "BoilerKeyDoor must contain valid mesh geometry")
	assert_true(has_collision_shape(door), "BoilerKeyDoor must contain a valid CollisionShape3D")

	var locked_before: bool = bool(_get_first_prop(door, [&"is_locked", &"locked"], false))
	if not locked_before and door.has_method(&"is_door_locked"):
		locked_before = bool(safe_call(door, &"is_door_locked", [], false))
	assert_true(locked_before, "BoilerKeyDoor must start in locked state")

	var spoof_m: StringName = _find_first_method(door, [&"apply_quickhack", &"on_hacked", &"hack", &"spoof_unlock", &"unlock", &"open"])
	if spoof_m == &"":
		fail("BoilerKeyDoor missing Duo Spoof / Optic Blind unlock method")
		return
	var argc: int = _get_method_arg_count(door, spoof_m)
	if argc >= 1:
		safe_call(door, spoof_m, [&"hack_optic_blind"], null)
	else:
		safe_call(door, spoof_m, [], null)
	await step_frames(2)

	var locked_after: bool = bool(_get_first_prop(door, [&"is_locked", &"locked"], true))
	var open_after: bool = bool(_get_first_prop(door, [&"is_open", &"opened"], false))
	assert_true(not locked_after or open_after, "BoilerKeyDoor must unlock/open after Optic Blind / Duo Spoof hack")


func _t1_f20_03_hackable_terminal_interaction() -> void:
	var path: String = "res://entities/interactables/HackableTerminal.tscn"
	if not assert_file_exists(path, "HackableTerminal.tscn must exist"):
		return
	var term: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(term, "HackableTerminal.tscn must instantiate cleanly"):
		return
	await step_frames(1)

	assert_true(has_mesh_geometry(term), "HackableTerminal must have valid mesh geometry")
	assert_true(has_collision_shape(term), "HackableTerminal must have a valid CollisionShape3D")
	assert_true(_has_collision_layer_bit(term, 0x80), "HackableTerminal must be on INTERACT_HACK layer (0x80)")

	var hacked_before: bool = bool(_get_first_prop(term, [&"is_hacked", &"hacked", &"is_activated"], false))
	assert_false(hacked_before, "HackableTerminal must start unhacked")

	var hack_m: StringName = _find_first_method(term, [&"apply_quickhack", &"on_hacked", &"hack", &"interact", &"activate"])
	if hack_m == &"":
		fail("HackableTerminal missing hack/interact method")
		return
	var argc: int = _get_method_arg_count(term, hack_m)
	if argc >= 1:
		safe_call(term, hack_m, [&"hack_short_circuit"], null)
	else:
		safe_call(term, hack_m, [], null)
	await step_frames(2)

	var hacked_after: bool = bool(_get_first_prop(term, [&"is_hacked", &"hacked", &"is_activated"], false))
	assert_true(hacked_after, "HackableTerminal hacked state must flip to true after hack/interact")


func _t1_f20_04_destructible_prop_rigidbody_break() -> void:
	var sandbox: Node3D = get_test_sandbox()
	_add_sandbox_floor(sandbox)

	var path: String = "res://entities/interactables/DestructibleProp.tscn"
	if not assert_file_exists(path, "DestructibleProp.tscn must exist"):
		return
	var prop: Node = instantiate_scene(path, sandbox)
	if not assert_not_null(prop, "DestructibleProp.tscn must instantiate cleanly"):
		return
	if prop is Node3D:
		(prop as Node3D).position = Vector3(0.0, 1.0, 0.0)
	await step_physics(2)

	assert_true(has_mesh_geometry(prop), "DestructibleProp must have valid mesh geometry")
	assert_true(has_collision_shape(prop), "DestructibleProp must have a valid CollisionShape3D")
	assert_true(_has_collision_layer_bit(prop, 0x10), "DestructibleProp must use DYNAMIC_PROPS collision layer (0x10)")

	var dmg_m: StringName = _find_first_method(prop, [&"take_damage", &"apply_damage", &"damage", &"hit"])
	if dmg_m == &"":
		fail("DestructibleProp missing damage method (take_damage/apply_damage)")
		return
	safe_call(prop, dmg_m, [9999.0], null)
	await step_frames(2)

	var broken: bool = false
	if not is_instance_valid(prop) or prop.is_queued_for_deletion():
		broken = true
	else:
		if bool(_get_first_prop(prop, [&"is_destroyed", &"is_broken", &"destroyed", &"broken"], false)):
			broken = true
		var hp_after: float = float(_get_first_prop(prop, [&"hp", &"health", &"current_hp"], 1.0))
		if hp_after <= 0.0:
			broken = true
	assert_true(broken, "DestructibleProp must enter destroyed/broken state under lethal damage")


func _t1_f20_05_ten_brightspace_audio_logs_collection() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var path: String = "res://entities/interactables/BrightspaceAudioLog.tscn"
	if not assert_file_exists(path, "BrightspaceAudioLog.tscn must exist"):
		_restore_runtime_state(snap)
		return
	var log_node: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(log_node, "BrightspaceAudioLog.tscn must instantiate cleanly"):
		_restore_runtime_state(snap)
		return

	var bus: Node = get_autoload(&"EventBus")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(bus, "EventBus required") or not assert_not_null(gs, "GameState required"):
		_restore_runtime_state(snap)
		return

	# Collect all defined Brightspace audio log IDs across BrightspaceAudioLog.gd, MissionCatalog.gd, and GameState.
	var tokens: Dictionary = {}
	var log_scr_v: Variant = log_node.get_script()
	if log_scr_v is Script:
		var l_scr: Script = log_scr_v as Script
		_collect_tokens(l_scr.get_script_constant_map(), tokens)
		for sm: StringName in [&"get_all_logs", &"get_log_catalog", &"get_all_log_ids"]:
			if l_scr.has_method(sm):
				_collect_tokens(l_scr.call(sm), tokens)
	for lm: StringName in [&"get_all_logs", &"get_log_catalog", &"get_all_log_ids"]:
		if log_node.has_method(lm):
			_collect_tokens(safe_call(log_node, lm, [], null), tokens)
	var cat_res: Resource = load_res("res://missions/MissionCatalog.gd")
	if cat_res is Script:
		var c_scr: Script = cat_res as Script
		_collect_tokens(c_scr.get_script_constant_map(), tokens)
		for cm: StringName in [&"get_audio_logs", &"get_all_audio_logs", &"get_audio_log_ids"]:
			if c_scr.has_method(cm):
				_collect_tokens(c_scr.call(cm), tokens)

	for lid: StringName in CANONICAL_AUDIO_LOG_IDS:
		assert_true(tokens.has(String(lid)) or tokens.has(String(lid).to_lower()), "Brightspace audio log catalog must define canonical ID: " + String(lid))

	# Configure node to LOG_BS_01 and collect it.
	_set_first_prop(log_node, [&"log_id", &"audio_log_id", &"id"], &"LOG_BS_01")
	var log_cap: Dictionary = capture_signal(bus, &"audio_log_collected")

	var col_m: StringName = _find_first_method(log_node, [&"collect", &"interact", &"pickup", &"on_interacted"])
	if col_m == &"":
		_disconnect_capture(log_cap)
		_restore_runtime_state(snap)
		fail("BrightspaceAudioLog missing collection/interact method (collect/interact/pickup)")
		return
	safe_call(log_node, col_m, [], null)
	await step_frames(2)

	var sig_count: int = int(log_cap.get("count", 0))
	var sig_last: Variant = log_cap.get("last_args", [])
	var recorded_in_gs: bool = _is_item_unlocked(gs, "audio_log", &"LOG_BS_01")

	_disconnect_capture(log_cap)
	_restore_runtime_state(snap)

	assert_ge(float(sig_count), 1.0, "Collecting BrightspaceAudioLog must emit EventBus.audio_log_collected")
	if sig_last is Array and (sig_last as Array).size() >= 3:
		assert_eq(StringName(str((sig_last as Array)[0])), &"LOG_BS_01", "audio_log_collected arg[0] must be LOG_BS_01")
		assert_gt(float(str((sig_last as Array)[1]).strip_edges().length()), 0.0, "audio_log_collected arg[1] title must be non-empty")
		assert_ge(float(int((sig_last as Array)[2])), 1.0, "audio_log_collected arg[2] total_found must be >= 1")
	assert_true(recorded_in_gs, "Collected audio log LOG_BS_01 must be persisted in GameState")


# =============================================================================
# Feature F21 — Procedural DSP Audio, Synthwave, Vocoder & Broadcasts (6 Tests)
# =============================================================================

func _t1_f21_01_sfx_patches_finite_nonzero_pcm() -> void:
	var path: String = "res://audio/SFXPatches.gd"
	if not assert_file_exists(path, "audio/SFXPatches.gd must exist"):
		return
	assert_file_exists("res://audio/SynthVoicePool.gd", "audio/SynthVoicePool.gd must exist")

	var scr_res: Resource = load_res(path)
	if not assert_not_null(scr_res, "SFXPatches.gd must load cleanly"):
		return
	var scr: Script = scr_res as Script
	var inst: Object = _instantiate_script_object(path, get_test_sandbox())

	var gun_frames: PackedVector2Array = _probe_sfx_patch(
		scr,
		inst,
		[&"generate_gunshot", &"generate_railgun", &"bake_gunshot", &"bake_railgun"],
		[&"coil_nailer_2k1", &"lorentz_railgun", &"gunshot", &"railgun", &"carbine"]
	)
	var emp_frames: PackedVector2Array = _probe_sfx_patch(
		scr,
		inst,
		[&"generate_emp", &"generate_explosion", &"bake_emp", &"bake_explosion"],
		[&"emp", &"emp_detonation", &"explosion", &"grenade_emp"]
	)

	assert_true(verify_pcm_audio_frames(gun_frames, 2048, 0.01), "SFXPatches weapon gunshot/railgun PCM invalid: " + get_last_helper_error())
	assert_true(verify_pcm_audio_frames(emp_frames, 2048, 0.01), "SFXPatches EMP/explosion PCM invalid: " + get_last_helper_error())


func _probe_sfx_patch(scr: Script, inst: Object, direct_methods: Array[StringName], patch_ids: Array[StringName]) -> PackedVector2Array:
	var targets: Array[Object] = []
	if inst != null:
		targets.append(inst)
	if scr != null:
		targets.append(scr)

	for target: Object in targets:
		for dm: StringName in direct_methods:
			if target.has_method(dm):
				var req_argc: int = _get_method_required_arg_count(target, dm)
				if req_argc < 0:
					continue
				var raw: Variant = target.call(dm, 4096) if req_argc >= 1 else target.call(dm)
				var frames: PackedVector2Array = _extract_pcm_frames(raw)
				if frames.size() < 2048 and req_argc == 0 and _get_method_arg_count(target, dm) >= 1:
					var arg0_t: int = _get_method_first_arg_type(target, dm)
					if arg0_t == TYPE_INT or arg0_t == TYPE_NIL:
						frames = _extract_pcm_frames(target.call(dm, 4096))
				if frames.size() >= 2048:
					return frames

		var generic_cands: Array[StringName] = [&"generate_patch_pcm", &"generate_pcm_buffer", &"generate_test_buffer", &"generate_patch_frames", &"synthesize_patch", &"bake_patch", &"get_patch_wav", &"get_wav_stream", &"generate_patch", &"render_patch_pcm"]
		for gm: StringName in generic_cands:
			if target.has_method(gm):
				var g_req_argc: int = _get_method_required_arg_count(target, gm)
				if g_req_argc < 0:
					continue
				for pid: StringName in patch_ids:
					var raw2: Variant = target.call(gm, pid, 4096) if g_req_argc >= 2 else target.call(gm, pid)
					var frames2: PackedVector2Array = _extract_pcm_frames(raw2)
					if frames2.size() >= 2048:
						return frames2
	return PackedVector2Array()


func _t1_f21_02_engine_audio_rpm_and_4chime_horn_pcm() -> void:
	var path: String = "res://audio/EngineAudioNode3D.gd"
	if not assert_file_exists(path, "audio/EngineAudioNode3D.gd must exist"):
		return
	var obj: Object = _instantiate_script_object(path, get_test_sandbox())
	if not assert_not_null(obj, "EngineAudioNode3D.gd must instantiate cleanly"):
		return
	await step_frames(1)

	# Configure active RPM + throttle
	var set_rpm_m: StringName = _find_first_method(obj, [&"set_rpm", &"set_engine_state", &"update_telemetry"])
	if set_rpm_m == &"set_rpm":
		safe_call(obj, &"set_rpm", [3600.0], null)
	elif set_rpm_m != &"":
		var argc: int = _get_method_arg_count(obj, set_rpm_m)
		var req_argc: int = _get_method_required_arg_count(obj, set_rpm_m)
		if req_argc >= 0 and req_argc <= 4:
			if argc == 1:
				safe_call(obj, set_rpm_m, [3600.0], null)
			elif argc == 2:
				safe_call(obj, set_rpm_m, [3600.0, 0.8], null)
			elif argc == 3:
				safe_call(obj, set_rpm_m, [3600.0, 0.8, 0.0], null)
			elif argc == 4:
				if set_rpm_m == &"update_telemetry":
					safe_call(obj, set_rpm_m, [0.65, 0.8, 0.0, 22.0], null)
				else:
					safe_call(obj, set_rpm_m, [3600.0, 0.8, 0.0, 22.0], null)
	_set_first_prop(obj, [&"rpm", &"current_rpm", &"engine_rpm"], 3600.0)
	_set_first_prop(obj, [&"throttle", &"throttle_input"], 0.8)

	var gen_m: StringName = _find_first_method(obj, [&"synthesize_frames", &"generate_frames", &"generate_pcm_buffer", &"render_pcm", &"generate_pcm", &"synthesize_pcm", &"generate_test_buffer"])
	if gen_m == &"":
		fail("EngineAudioNode3D missing PCM frame synthesis method (synthesize_frames/generate_frames/generate_pcm_buffer/render_pcm)")
		return

	var rpm_frames: PackedVector2Array = _extract_pcm_frames(safe_call(obj, gen_m, [2048], null))
	assert_true(verify_pcm_audio_frames(rpm_frames, 2048, 0.01), "EngineAudioNode3D active RPM PCM invalid: " + get_last_helper_error())

	# Enable 4-chime Boilermaker Special train horn (311.1 / 392.0 / 466.2 / 622.3 Hz)
	var horn_frames: PackedVector2Array = PackedVector2Array()
	var horn_gen_m: StringName = _find_first_method(obj, [&"synthesize_train_horn", &"generate_train_horn_frames", &"synthesize_horn_frames"])
	if horn_gen_m != &"":
		horn_frames = _extract_pcm_frames(safe_call(obj, horn_gen_m, [2048], null))
	else:
		var set_horn_m: StringName = _find_first_method(obj, [&"set_horn_active", &"set_train_horn_active", &"trigger_train_horn", &"trigger_horn", &"set_horn"])
		if set_horn_m != &"":
			safe_call(obj, set_horn_m, [true], null)
		else:
			_set_first_prop(obj, [&"horn_active", &"train_horn_active", &"is_horn_active"], true)
		if gen_m == &"generate_pcm_buffer" and _get_method_arg_count(obj, gen_m) >= 3:
			horn_frames = _extract_pcm_frames(safe_call(obj, gen_m, [2048, 0.65, true], null))
		else:
			horn_frames = _extract_pcm_frames(safe_call(obj, gen_m, [2048], null))

	assert_true(verify_pcm_audio_frames(horn_frames, 2048, 0.01), "EngineAudioNode3D 4-chime train horn PCM invalid: " + get_last_helper_error())

	var src_text: String = read_text_file(path)
	var has_chime: bool = src_text.contains("311.1") and src_text.contains("392") and src_text.contains("466.2") and src_text.contains("622.3")
	assert_true(has_chime, "EngineAudioNode3D.gd must implement canonical 4-chime railroad chord (311.1, 392.0, 466.2, 622.3 Hz)")


func _t1_f21_03_synthwave_sequencer_122bpm_3layers_pcm() -> void:
	var path: String = "res://audio/SynthwaveSequencer.gd"
	if not assert_file_exists(path, "audio/SynthwaveSequencer.gd must exist"):
		return
	var obj: Object = _instantiate_script_object(path, get_test_sandbox())
	if not assert_not_null(obj, "SynthwaveSequencer.gd must instantiate cleanly"):
		return
	await step_frames(1)

	# Verify 122 BPM canonical tempo
	var bpm_val: float = -1.0
	if obj.has_method(&"get_bpm"):
		bpm_val = float(safe_call(obj, &"get_bpm", [], -1.0))
	elif _has_prop(obj, &"bpm"):
		bpm_val = float(obj.get(&"bpm"))
	else:
		var scr: Script = load_res(path) as Script
		if scr != null:
			var cmap: Dictionary = scr.get_script_constant_map()
			if cmap.has("BPM"):
				bpm_val = float(cmap["BPM"])
	assert_approx(bpm_val, 122.0, 0.5, "SynthwaveSequencer canonical tempo must be 122.0 BPM")

	var gen_m: StringName = _find_first_method(obj, [&"synthesize_frames", &"generate_frames", &"generate_pcm_buffer", &"render_pcm", &"generate_pcm", &"synthesize_pcm", &"generate_test_buffer"])
	if gen_m == &"":
		fail("SynthwaveSequencer missing PCM frame synthesis method (synthesize_frames/generate_frames/generate_pcm_buffer/render_pcm)")
		return

	var gen_argc: int = _get_method_arg_count(obj, gen_m)
	var set_layer_m: StringName = _find_first_method(obj, [&"set_intensity", &"set_heat_level", &"set_layer_level", &"set_heat_stars", &"set_layer"])
	var layers: Array[int] = [0, 1, 3]
	for lvl: int in layers:
		if set_layer_m != &"":
			safe_call(obj, set_layer_m, [lvl], null)
		else:
			_set_first_prop(obj, [&"heat_level", &"intensity", &"layer_level", &"active_layer"], lvl)
		var gen_args: Array = [2048, lvl] if (gen_m == &"generate_pcm_buffer" and gen_argc >= 2) else [2048]
		var frames: PackedVector2Array = _extract_pcm_frames(safe_call(obj, gen_m, gen_args, null))
		assert_true(verify_pcm_audio_frames(frames, 2048, 0.01), "SynthwaveSequencer PCM invalid at layer/heat %d: %s" % [lvl, get_last_helper_error()])


func _t1_f21_04_aurelius_vocoder_formant_speech_pcm() -> void:
	var path: String = "res://audio/AureliusVocoder.gd"
	if not assert_file_exists(path, "audio/AureliusVocoder.gd must exist"):
		return
	var obj: Object = _instantiate_script_object(path, get_test_sandbox())
	if not assert_not_null(obj, "AureliusVocoder.gd must instantiate cleanly"):
		return
	await step_frames(1)

	var sample_text: String = "Attention Boilermakers, Dead Week compliance is mandatory."
	var synth_m: StringName = _find_first_method(obj, [
		&"synthesize_text",
		&"synthesize_speech",
		&"generate_speech_pcm",
		&"generate_pcm_buffer",
		&"generate_test_buffer",
		&"speak_to_pcm",
		&"render_text_pcm",
		&"bake_speech_wav",
		&"synthesize_frames",
	])
	if synth_m == &"":
		fail("AureliusVocoder missing text-to-PCM synthesis method (synthesize_text/synthesize_speech/generate_speech_pcm/generate_pcm_buffer)")
		return

	var raw_pcm: Variant = null
	var req_argc: int = _get_method_required_arg_count(obj, synth_m)
	if synth_m == &"synthesize_frames":
		var q_m: StringName = _find_first_method(obj, [&"speak", &"queue_text", &"set_text"])
		if q_m != &"":
			safe_call(obj, q_m, [sample_text], null)
		raw_pcm = safe_call(obj, synth_m, [2048], null)
	elif req_argc >= 2:
		raw_pcm = safe_call(obj, synth_m, [sample_text, 4096], null)
	else:
		raw_pcm = safe_call(obj, synth_m, [sample_text], null)

	var frames: PackedVector2Array = _extract_pcm_frames(raw_pcm)
	assert_true(verify_pcm_audio_frames(frames, 2048, 0.01), "AureliusVocoder formant speech PCM invalid: " + get_last_helper_error())


func _t1_f21_05_twenty_pa_broadcasts_and_signal() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var audio: Node = get_autoload(&"AudioSynthesizer")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(audio, "AudioSynthesizer autoload required"):
		_restore_runtime_state(snap)
		return

	var tokens: Dictionary = {}
	var cat_res: Resource = load_res("res://missions/MissionCatalog.gd")
	if cat_res is Script:
		var c_scr: Script = cat_res as Script
		_collect_tokens(c_scr.get_script_constant_map(), tokens)
		for cm: StringName in [&"get_pa_broadcasts", &"get_all_pa_broadcasts", &"get_all_pa_broadcast_ids"]:
			if c_scr.has_method(cm):
				_collect_tokens(c_scr.call(cm), tokens)
	for am: StringName in [&"get_pa_broadcasts", &"get_all_pa_broadcast_ids", &"get_pa_catalog"]:
		if audio.has_method(am):
			_collect_tokens(safe_call(audio, am, [], null), tokens)
	var a_scr_v: Variant = audio.get_script()
	if a_scr_v is Script:
		_collect_tokens((a_scr_v as Script).get_script_constant_map(), tokens)

	for pa_id: StringName in CANONICAL_PA_IDS:
		assert_true(tokens.has(String(pa_id)) or tokens.has(String(pa_id).to_lower()), "PA broadcast catalog must define canonical ID: " + String(pa_id))

	var pa_cap: Dictionary = capture_signal(bus, &"aurelius_broadcast")
	var mm: Node = get_autoload(&"MissionManager")
	var triggered: bool = false
	var id_play_cands: Array[StringName] = [&"play_pa_broadcast", &"trigger_pa_broadcast", &"broadcast_pa", &"play_broadcast"]
	var am_id_play: StringName = _find_first_method(audio, id_play_cands)
	if am_id_play != &"":
		safe_call(audio, am_id_play, [&"VO_PA_AUR_01"], null)
		triggered = true
	elif mm != null:
		var mm_id_play: StringName = _find_first_method(mm, id_play_cands)
		if mm_id_play != &"":
			safe_call(mm, mm_id_play, [&"VO_PA_AUR_01"], null)
			triggered = true
	if not triggered:
		if audio.has_method(&"play_aurelius_broadcast"):
			safe_call(audio, &"play_aurelius_broadcast", [&"VO_PA_AUR_01"], null)
			triggered = true
		elif mm != null and mm.has_method(&"play_aurelius_broadcast"):
			safe_call(mm, &"play_aurelius_broadcast", [&"VO_PA_AUR_01"], null)
			triggered = true

	await step_frames(2)
	var pa_count: int = int(pa_cap.get("count", 0))
	var pa_last: Variant = pa_cap.get("last_args", [])
	_disconnect_capture(pa_cap)
	_restore_runtime_state(snap)

	assert_true(triggered, "AudioSynthesizer or MissionManager must expose PA broadcast trigger method")
	assert_ge(float(pa_count), 1.0, "Triggering VO_PA_AUR_01 must emit EventBus.aurelius_broadcast")
	if pa_last is Array and (pa_last as Array).size() >= 4:
		var line_text: String = str((pa_last as Array)[1]).strip_edges()
		assert_gt(float(line_text.length()), 0.0, "aurelius_broadcast line_text must be non-empty")
		assert_ne(line_text, "VO_PA_AUR_01", "aurelius_broadcast line_text must contain resolved PA broadcast prose, not raw ID echo 'VO_PA_AUR_01'")
		assert_gt(float(line_text.length()), 16.0, "aurelius_broadcast line_text must be genuine broadcast prose (length > 16 chars)")
		assert_gt(float((pa_last as Array)[3]), 0.5, "aurelius_broadcast duration_sec must be > 0.5s")


func _t1_f21_06_sable_99_9_fm_radio_signal() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var audio: Node = get_autoload(&"AudioSynthesizer")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(audio, "AudioSynthesizer autoload required"):
		_restore_runtime_state(snap)
		return

	var radio_cap: Dictionary = capture_signal(bus, &"radio_station_changed")
	var toggle_cands: Array[StringName] = [&"toggle_radio", &"tune_radio", &"next_radio_station", &"play_sable_radio", &"toggle_sable_radio"]
	var radio_owner: Node = audio
	var rm: StringName = _find_first_method(audio, toggle_cands)
	if rm == &"":
		var mm: Node = get_autoload(&"MissionManager")
		if mm != null:
			var mm_rm: StringName = _find_first_method(mm, toggle_cands)
			if mm_rm != &"":
				radio_owner = mm
				rm = mm_rm
	if rm == &"" and audio.has_method(&"set_radio_station"):
		radio_owner = audio
		rm = &"set_radio_station"
	elif rm == &"":
		var mm2: Node = get_autoload(&"MissionManager")
		if mm2 != null and mm2.has_method(&"set_radio_station"):
			radio_owner = mm2
			rm = &"set_radio_station"

	if rm == &"":
		_disconnect_capture(radio_cap)
		_restore_runtime_state(snap)
		fail("AudioSynthesizer missing Sable 99.9 FM radio toggle/tune method")
		return

	var req_argc: int = _get_method_required_arg_count(radio_owner, rm)
	if req_argc >= 1:
		safe_call(radio_owner, rm, ["99.9 FM - Radio Free Chauncey"], null)
	else:
		safe_call(radio_owner, rm, [], null)
	await step_frames(2)

	var r_count: int = int(radio_cap.get("count", 0))
	var r_last: Variant = radio_cap.get("last_args", [])

	# Toggle off cleanly if toggled on, then restore pre-test AudioSynthesizer & GameState snapshot
	if rm == &"toggle_radio" or rm == &"toggle_sable_radio":
		safe_call(radio_owner, rm, [], null)
	_disconnect_capture(radio_cap)
	_restore_runtime_state(snap)

	assert_ge(float(r_count), 1.0, "Tuning Sable 99.9 FM must emit EventBus.radio_station_changed")
	if r_last is Array and (r_last as Array).size() >= 2:
		var station_str: String = str((r_last as Array)[0]).to_lower()
		var track_str: String = str((r_last as Array)[1]).strip_edges()
		var valid_station: bool = station_str.contains("99.9") or station_str.contains("chauncey") or station_str.contains("sable")
		assert_true(valid_station, "radio_station_changed station_name must identify Sable 99.9 FM — Radio Free Chauncey (got: '" + station_str + "')")
		assert_gt(float(track_str.length()), 0.0, "radio_station_changed track_or_line must be non-empty")


# =============================================================================
# Feature F22 — Professor Witt Wise Advisor R4, 6 Headshots & 13 Clips (5 Tests)
# =============================================================================

func _t1_f22_01_witt_six_bundled_headshots_texture2d() -> void:
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(witt, "ProfessorWittAdvisor autoload must exist"):
		return
	if not assert_true(witt.has_method(&"get_portrait_texture"), "ProfessorWittAdvisor must expose frozen get_portrait_texture(expression)"):
		return

	var loaded_paths: Dictionary = {}
	for expr: StringName in CANONICAL_WITT_EXPRESSIONS:
		var path: String = "res://assets/textures/advisor/witt_" + String(expr) + ".jpg"
		assert_true(_raw_file_exists(path), "Bundled Witt headshot file must exist on disk: " + path)
		assert_file_exists(path, "Bundled Witt headshot resource must exist: " + path)

		var direct_res: Resource = load_res(path)
		assert_not_null(direct_res, "load_res() must load Witt headshot: " + path)
		if direct_res != null:
			assert_true(direct_res is Texture2D, "Loaded Witt headshot must be Texture2D: " + path)
			if direct_res is Texture2D:
				var dt: Texture2D = direct_res as Texture2D
				assert_gt(float(dt.get_width()), 0.0, "Witt headshot width must be > 0: " + path)
				assert_gt(float(dt.get_height()), 0.0, "Witt headshot height must be > 0: " + path)
				if dt.get_height() > 0:
					var aspect: float = float(dt.get_width()) / float(dt.get_height())
					assert_approx(aspect, 0.75, 0.05, "Witt headshot must preserve 3:4 (1500x2000) portrait aspect ratio: " + path)

		var api_tex_var: Variant = safe_call(witt, &"get_portrait_texture", [expr], null)
		assert_not_null(api_tex_var, "ProfessorWittAdvisor.get_portrait_texture(&\"" + String(expr) + "\") must return non-null Texture2D")
		if api_tex_var is Texture2D:
			var api_tex: Texture2D = api_tex_var as Texture2D
			assert_gt(float(api_tex.get_width()), 0.0, "API portrait width must be > 0 for expression: " + String(expr))
			assert_gt(float(api_tex.get_height()), 0.0, "API portrait height must be > 0 for expression: " + String(expr))
			if not api_tex.resource_path.is_empty():
				loaded_paths[api_tex.resource_path] = true
		elif api_tex_var != null:
			fail("ProfessorWittAdvisor.get_portrait_texture(&\"" + String(expr) + "\") did not return a Texture2D")

	if not loaded_paths.is_empty():
		assert_eq(loaded_paths.size(), 6, "All 6 Professor Witt expressions must map to 6 distinct portrait textures")


func _t1_f22_02_witt_thirteen_voice_clips_gt_0_5s() -> void:
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(witt, "ProfessorWittAdvisor autoload must exist"):
		return
	if not assert_true(witt.has_method(&"get_voice_stream"), "ProfessorWittAdvisor must expose frozen get_voice_stream(clip_id)"):
		return

	# 1. Verify all 13 canonical .ogg clips exist and load as AudioStream with duration > 0.5s
	for cue_id: StringName in CANONICAL_WITT_CUES:
		var path: String = "res://assets/audio/advisor/" + String(cue_id) + ".ogg"
		assert_true(_raw_file_exists(path), "Bundled Witt voice clip must exist on disk: " + path)
		assert_file_exists(path, "Bundled Witt voice clip resource must exist: " + path)

		var direct_res: Resource = load_res(path)
		assert_not_null(direct_res, "load_res() must load Witt voice clip: " + path)
		if direct_res is AudioStream:
			var ds: AudioStream = direct_res as AudioStream
			assert_gt(ds.get_length(), 0.5, "Witt voice clip duration must be > 0.5s: " + path)
		elif direct_res != null:
			fail("Loaded Witt voice clip is not an AudioStream: " + path)

		var api_stream_var: Variant = safe_call(witt, &"get_voice_stream", [cue_id], null)
		assert_not_null(api_stream_var, "ProfessorWittAdvisor.get_voice_stream(&\"" + String(cue_id) + "\") must return non-null AudioStream")
		if api_stream_var is AudioStream:
			var api_stream: AudioStream = api_stream_var as AudioStream
			assert_gt(api_stream.get_length(), 0.5, "API voice stream duration must be > 0.5s for cue: " + String(cue_id))
		elif api_stream_var != null:
			fail("ProfessorWittAdvisor.get_voice_stream(&\"" + String(cue_id) + "\") did not return an AudioStream")

	# 2. Verify witt_lines_manifest.json parses cleanly and defines all 13 cues
	var manifest_path: String = "res://assets/audio/advisor/witt_lines_manifest.json"
	assert_true(_raw_file_exists(manifest_path), "witt_lines_manifest.json must exist at " + manifest_path)
	var manifest_text: String = read_text_file(manifest_path)
	assert_gt(float(manifest_text.strip_edges().length()), 0.0, "witt_lines_manifest.json must be non-empty")
	var parsed: Variant = JSON.parse_string(manifest_text)
	assert_not_null(parsed, "witt_lines_manifest.json must parse as valid JSON")

	var cues_arr: Array = []
	if parsed is Dictionary:
		var cues_v: Variant = (parsed as Dictionary).get("cues", [])
		if cues_v is Array:
			cues_arr = cues_v as Array
	elif parsed is Array:
		cues_arr = parsed as Array
	assert_eq(cues_arr.size(), 13, "witt_lines_manifest.json must contain exactly 13 cue entries")

	var manifest_ids: Dictionary = {}
	for entry_v: Variant in cues_arr:
		if entry_v is Dictionary:
			var entry: Dictionary = entry_v as Dictionary
			var cid: String = str(entry.get("cue_id", ""))
			manifest_ids[cid] = true
			assert_gt(float(str(entry.get("text", "")).strip_edges().length()), 0.0, "Manifest cue text must be non-empty: " + cid)
			assert_gt(float(entry.get("duration_sec", 0.0)), 0.5, "Manifest duration_sec must be > 0.5s: " + cid)
	for req_cue: StringName in CANONICAL_WITT_CUES:
		assert_has(manifest_ids, String(req_cue), "witt_lines_manifest.json missing canonical cue: " + String(req_cue))

	# 3. Verify ZERO .mp4 files are bundled anywhere inside exportable res://
	var mp4_files: Array[String] = []
	_scan_dir_for_mp4(ProjectSettings.globalize_path("res://"), mp4_files)
	assert_eq(mp4_files.size(), 0, "Zero .mp4 files may exist inside res:// (found: " + str(mp4_files) + ")")


func _t1_f22_03_witt_advisor_api_and_trigger_cue() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(witt, "ProfessorWittAdvisor autoload required"):
		_restore_runtime_state(snap)
		return

	var frozen_methods: Array[StringName] = [
		&"trigger_cue",
		&"consult_advisor",
		&"get_portrait_texture",
		&"get_voice_stream",
		&"get_all_expression_ids",
		&"get_all_clip_ids",
	]
	for fm: StringName in frozen_methods:
		assert_true(witt.has_method(fm), "ProfessorWittAdvisor missing frozen API method: " + String(fm))

	var exprs_raw: Variant = safe_call(witt, &"get_all_expression_ids", [], null)
	if assert_true(exprs_raw is Array, "get_all_expression_ids() must return Array"):
		var exprs_arr: Array = exprs_raw as Array
		assert_eq(exprs_arr.size(), 6, "get_all_expression_ids() must return exactly 6 expressions")
		for e: StringName in CANONICAL_WITT_EXPRESSIONS:
			assert_has(exprs_arr, e, "get_all_expression_ids() missing expression: " + String(e))

	var clips_raw: Variant = safe_call(witt, &"get_all_clip_ids", [], null)
	if assert_true(clips_raw is Array, "get_all_clip_ids() must return Array"):
		var clips_arr: Array = clips_raw as Array
		assert_eq(clips_arr.size(), 13, "get_all_clip_ids() must return exactly 13 clip IDs")
		for c: StringName in CANONICAL_WITT_CUES:
			assert_has(clips_arr, c, "get_all_clip_ids() missing clip ID: " + String(c))

	if not assert_true(bus.has_signal(&"advisor_message"), "EventBus missing frozen advisor_message signal"):
		_restore_runtime_state(snap)
		return
	var adv_cap: Dictionary = capture_signal(bus, &"advisor_message")
	var triggered_var: Variant = safe_call(witt, &"trigger_cue", [&"witt_m01_wakeup", true], false)
	await step_frames(2)

	var sig_count: int = int(adv_cap.get("count", 0))
	var sig_last: Variant = adv_cap.get("last_args", [])
	_disconnect_capture(adv_cap)
	_restore_runtime_state(snap)

	assert_true(bool(triggered_var), "ProfessorWittAdvisor.trigger_cue(&\"witt_m01_wakeup\", true) must return true")
	assert_ge(float(sig_count), 1.0, "trigger_cue(&\"witt_m01_wakeup\", true) must emit EventBus.advisor_message")
	if sig_last is Array and (sig_last as Array).size() >= 5:
		var args: Array = sig_last as Array
		assert_eq(StringName(str(args[1])), &"calm", "witt_m01_wakeup must emit canonical &'calm' expression")
		assert_gt(float(str(args[2]).strip_edges().length()), 0.0, "advisor_message line_text must be non-empty")
		assert_eq(StringName(str(args[3])), &"witt_m01_wakeup", "advisor_message audio_clip_id must be &'witt_m01_wakeup'")
		assert_gt(float(args[4]), 0.5, "advisor_message duration_sec must be > 0.5s")


func _t1_f22_04_witt_consult_hotkey_and_clean_bus() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var bus: Node = get_autoload(&"EventBus")
	var witt: Node = get_autoload(&"ProfessorWittAdvisor")
	if not assert_not_null(bus, "EventBus autoload required") or not assert_not_null(witt, "ProfessorWittAdvisor autoload required"):
		_restore_runtime_state(snap)
		return

	assert_true(InputMap.has_action(&"advisor_consult"), "InputMap must define [K] advisor_consult action")
	if InputMap.has_action(&"advisor_consult"):
		assert_gt(float(InputMap.action_get_events(&"advisor_consult").size()), 0.0, "advisor_consult action must have at least one bound input event")

	if not assert_true(witt.has_method(&"consult_advisor"), "ProfessorWittAdvisor missing consult_advisor()"):
		_restore_runtime_state(snap)
		return
	var adv_cap: Dictionary = capture_signal(bus, &"advisor_message")
	safe_call(witt, &"consult_advisor", [], null)
	await step_frames(2)

	var sig_count: int = int(adv_cap.get("count", 0))
	var sig_last: Variant = adv_cap.get("last_args", [])
	_disconnect_capture(adv_cap)
	_restore_runtime_state(snap)

	assert_ge(float(sig_count), 1.0, "consult_advisor() must emit EventBus.advisor_message")
	if sig_last is Array and (sig_last as Array).size() >= 5:
		var args: Array = sig_last as Array
		assert_has(CANONICAL_WITT_EXPRESSIONS, StringName(str(args[1])), "consult_advisor() must emit a valid canonical expression")
		assert_gt(float(str(args[2]).strip_edges().length()), 0.0, "consult_advisor() must emit non-empty advice text")
		assert_gt(float(args[4]), 0.5, "consult_advisor() duration_sec must be > 0.5s")

	# Verify clean Voice_Advisor audio bus routed to Master without robotic chorus/bandpass/distortion
	var bus_idx: int = AudioServer.get_bus_index("Voice_Advisor")
	if not assert_ge(float(bus_idx), 0.0, "AudioServer must contain Voice_Advisor bus"):
		return
	assert_eq(String(AudioServer.get_bus_send(bus_idx)), "Master", "Voice_Advisor bus must route directly to Master")

	var fx_count: int = AudioServer.get_bus_effect_count(bus_idx)
	for i: int in range(fx_count):
		var fx: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		assert_false(fx is AudioEffectChorus, "Voice_Advisor bus MUST NOT contain robotic AudioEffectChorus")
		assert_false(fx is AudioEffectBandPassFilter, "Voice_Advisor bus MUST NOT contain PA AudioEffectBandPassFilter")
		assert_false(fx is AudioEffectDistortion, "Voice_Advisor bus MUST NOT contain AudioEffectDistortion")


func _t1_f22_05_advisor_panel_ui_portrait_and_text() -> void:
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(bus, "EventBus autoload required"):
		return
	var path: String = "res://ui/AdvisorPanel.tscn"
	if not assert_file_exists(path, "ui/AdvisorPanel.tscn must exist"):
		return

	var panel: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(panel, "ui/AdvisorPanel.tscn must instantiate cleanly"):
		return
	await step_frames(1)

	if not assert_true(bus.has_signal(&"advisor_message"), "EventBus missing advisor_message signal"):
		return
	var test_line: String = "Keep steady, Maya."
	bus.emit_signal(&"advisor_message", &"professor_witt", &"encouraging", test_line, &"witt_m01_complete", 4.0)
	await step_frames(2)

	var panel_visible: bool = false
	if panel is CanvasItem and (panel as CanvasItem).visible:
		panel_visible = true
	else:
		for child: Node in panel.get_children():
			if child is CanvasItem and (child as CanvasItem).visible:
				panel_visible = true
				break
	assert_true(panel_visible, "AdvisorPanel must become visible on EventBus.advisor_message")

	var tex_rects: Array[Node] = find_nodes_by_class_or_name(panel, "TextureRect")
	var has_portrait_tex: bool = false
	for tr_node: Node in tex_rects:
		if tr_node is TextureRect:
			var tex_rect: TextureRect = tr_node as TextureRect
			if tex_rect.texture != null and tex_rect.texture.get_width() > 0 and tex_rect.texture.get_height() > 0:
				has_portrait_tex = true
				break
	assert_true(has_portrait_tex, "AdvisorPanel must bind Professor Witt's Texture2D portrait into a TextureRect")

	var has_line_text: bool = false
	var labels: Array[Node] = find_nodes_by_class_or_name(panel, "Label")
	for lbl_node: Node in labels:
		if lbl_node is Label and (lbl_node as Label).text.contains(test_line):
			has_line_text = true
			break
	if not has_line_text:
		var rlabels: Array[Node] = find_nodes_by_class_or_name(panel, "RichTextLabel")
		for rlbl_node: Node in rlabels:
			if rlbl_node is RichTextLabel and (rlbl_node as RichTextLabel).text.contains(test_line):
				has_line_text = true
				break
	assert_true(has_line_text, "AdvisorPanel must display advisor_message guidance text in a Label or RichTextLabel")


# =============================================================================
# Feature F23 — Title Screen, HUD, Minimap/Full Map, Menus & JSON Save (5 Tests)
# =============================================================================

func _t1_f23_01_title_screen_scene_and_controls() -> void:
	var path: String = "res://ui/TitleScreen.tscn"
	if not assert_file_exists(path, "ui/TitleScreen.tscn must exist"):
		return
	var title: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(title, "TitleScreen.tscn must instantiate cleanly"):
		return
	await step_frames(2)

	var buttons: Array[Node] = find_nodes_by_class_or_name(title, "BaseButton")
	if buttons.is_empty():
		buttons = find_nodes_by_class_or_name(title, "Button")
	assert_ge(float(buttons.size()), 5.0, "TitleScreen must expose >= 5 menu buttons (Campaign, Free-Roam, Load, Graphics, Quit)")

	var combined_labels: String = ""
	for b_node: Node in buttons:
		combined_labels += " " + b_node.name.to_lower()
		if b_node is Button:
			combined_labels += " " + (b_node as Button).text.to_lower()
	for lbl_node: Node in find_nodes_by_class_or_name(title, "Label"):
		if lbl_node is Label:
			combined_labels += " " + (lbl_node as Label).text.to_lower()

	var has_campaign: bool = combined_labels.contains("campaign") or combined_labels.contains("story") or combined_labels.contains("new game") or combined_labels.contains("start")
	var has_freeroam: bool = combined_labels.contains("free") or combined_labels.contains("roam") or combined_labels.contains("sandbox")
	var has_load: bool = combined_labels.contains("load") or combined_labels.contains("continue")
	var has_graphics: bool = combined_labels.contains("graphics") or combined_labels.contains("preset") or combined_labels.contains("settings")
	var has_quit: bool = combined_labels.contains("quit") or combined_labels.contains("exit")

	assert_true(has_campaign, "TitleScreen must provide Campaign / Story start option")
	assert_true(has_freeroam, "TitleScreen must provide Free-Roam Sandbox option")
	assert_true(has_load, "TitleScreen must provide Load / Continue option")
	assert_true(has_graphics, "TitleScreen must provide Graphics Presets option")
	assert_true(has_quit, "TitleScreen must provide Quit / Exit option")


func _t1_f23_02_hud_scene_visor_and_signals() -> void:
	var bus: Node = get_autoload(&"EventBus")
	if not assert_not_null(bus, "EventBus autoload required"):
		return
	var path: String = "res://ui/HUD.tscn"
	if not assert_file_exists(path, "ui/HUD.tscn must exist"):
		return

	# Instantiate HUD.tscn directly (do not assume HUD.gd vs HUDController.gd script filename)
	var hud: Node = instantiate_scene(path, get_test_sandbox())
	if not assert_not_null(hud, "ui/HUD.tscn must instantiate cleanly"):
		return
	await step_frames(1)

	var visor_mat: ShaderMaterial = _find_shader_material_by_path(hud, "tactical_visor_postfx.gdshader")
	assert_not_null(visor_mat, "HUD.tscn must bind res://shaders/tactical_visor_postfx.gdshader")

	var banner_nodes: Array[Node] = find_nodes_by_class_or_name(hud, "AureliusBanner")
	if banner_nodes.is_empty():
		banner_nodes = find_nodes_by_class_or_name(hud, "Banner")
	assert_ge(float(banner_nodes.size()), 1.0, "HUD.tscn must mount AureliusBanner PA overlay")

	var adv_nodes: Array[Node] = find_nodes_by_class_or_name(hud, "AdvisorPanel")
	if adv_nodes.is_empty():
		adv_nodes = find_nodes_by_class_or_name(hud, "Advisor")
	assert_ge(float(adv_nodes.size()), 1.0, "HUD.tscn must mount Professor Witt AdvisorPanel")

	# Drive EventBus HUD signals and confirm clean response without runtime errors
	if bus.has_signal(&"player_health_changed"):
		bus.emit_signal(&"player_health_changed", 75.0, 100.0, 50.0)
	if bus.has_signal(&"heat_level_changed"):
		bus.emit_signal(&"heat_level_changed", 2, 220.0)
	if bus.has_signal(&"hack_mode_toggled"):
		bus.emit_signal(&"hack_mode_toggled", true)
	if bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", "AURELIUS", "Test PA", 1, 3.0)
	await step_frames(2)

	assert_true(is_instance_valid(hud), "HUD must remain valid after receiving EventBus signals")

	# Restore clean HUD/global EventBus state
	if bus.has_signal(&"hack_mode_toggled"):
		bus.emit_signal(&"hack_mode_toggled", false)
	if bus.has_signal(&"heat_level_changed"):
		bus.emit_signal(&"heat_level_changed", 0, 0.0)


func _t1_f23_03_minimap_subviewport_and_full_map() -> void:
	var path: String = "res://ui/MinimapSubViewport.gd"
	if not assert_file_exists(path, "ui/MinimapSubViewport.gd must exist"):
		return
	var mm_res: Resource = load_res(path)
	if not assert_not_null(mm_res, "ui/MinimapSubViewport.gd must load cleanly"):
		return
	assert_true(InputMap.has_action(&"map_toggle"), "InputMap must define [M] map_toggle action for Full Map")

	var sandbox: Node3D = get_test_sandbox()
	var container_root: Node = null
	var hud: Node = instantiate_scene("res://ui/HUD.tscn", sandbox)
	if hud != null:
		await step_frames(1)
		var sv_nodes: Array[Node] = find_nodes_by_class_or_name(hud, "MinimapSubViewport")
		if not sv_nodes.is_empty():
			container_root = sv_nodes[0]
		else:
			var any_sv: Array[Node] = find_nodes_by_class_or_name(hud, "SubViewport")
			if not any_sv.is_empty():
				container_root = any_sv[0]

	if container_root == null:
		var inst_obj: Object = _instantiate_script_object(path, sandbox)
		if inst_obj is Node:
			container_root = inst_obj as Node
			await step_frames(1)

	if not assert_not_null(container_root, "MinimapSubViewport must mount inside HUD.tscn or instantiate cleanly"):
		return

	var has_sv: bool = (container_root is SubViewport) or not find_nodes_by_class_or_name(container_root, "SubViewport").is_empty()
	assert_true(has_sv, "Minimap must use a SubViewport node")

	var cams: Array[Node] = find_nodes_by_class_or_name(container_root, "Camera3D")
	var found_ortho: bool = false
	for cam_node: Node in cams:
		if cam_node is Camera3D and (cam_node as Camera3D).projection == Camera3D.PROJECTION_ORTHOGONAL:
			found_ortho = true
			break
	assert_true(found_ortho, "MinimapSubViewport must contain a Camera3D with PROJECTION_ORTHOGONAL")

	# Verify Full Map [M] toggle method responds cleanly on MinimapSubViewport or HUD
	var toggle_cands: Array[StringName] = [&"toggle_full_map", &"set_full_map", &"toggle_map", &"set_full_map_visible", &"set_map_expanded"]
	var target_node: Node = container_root
	var tm: StringName = _find_first_method(target_node, toggle_cands)
	if tm == &"" and hud != null:
		target_node = hud
		tm = _find_first_method(target_node, toggle_cands)
	if tm == &"":
		fail("Neither MinimapSubViewport nor HUD exposes a Full Map [M] toggle method")
		return

	var argc: int = _get_method_arg_count(target_node, tm)
	if argc >= 1:
		safe_call(target_node, tm, [true], null)
		await step_frames(1)
		safe_call(target_node, tm, [false], null)
	else:
		safe_call(target_node, tm, [], null)
		await step_frames(1)
		safe_call(target_node, tm, [], null)
	assert_true(is_instance_valid(target_node), "Full Map [M] toggle must execute cleanly without errors")


func _t1_f23_04_graphics_menu_and_menus_overlay() -> void:
	var gfx_path: String = "res://ui/GraphicsMenu.gd"
	var ovl_path: String = "res://ui/MenusOverlay.gd"
	if not assert_file_exists(gfx_path, "ui/GraphicsMenu.gd must exist"):
		return
	if not assert_file_exists(ovl_path, "ui/MenusOverlay.gd must exist"):
		return

	var sandbox: Node3D = get_test_sandbox()
	var gfx_node: Node = null
	if _raw_file_exists("res://ui/GraphicsMenu.tscn"):
		gfx_node = instantiate_scene("res://ui/GraphicsMenu.tscn", sandbox)
	if gfx_node == null:
		var g_obj: Object = _instantiate_script_object(gfx_path, sandbox)
		if g_obj is Node:
			gfx_node = g_obj as Node

	var ovl_node: Node = null
	if _raw_file_exists("res://ui/MenusOverlay.tscn"):
		ovl_node = instantiate_scene("res://ui/MenusOverlay.tscn", sandbox)
	if ovl_node == null:
		var o_obj: Object = _instantiate_script_object(ovl_path, sandbox)
		if o_obj is Node:
			ovl_node = o_obj as Node

	if not assert_not_null(gfx_node, "GraphicsMenu must instantiate as a Node"):
		return
	if not assert_not_null(ovl_node, "MenusOverlay must instantiate as a Node"):
		return
	await step_frames(2)

	# Verify GraphicsMenu exposes RTX_ULTRA / HIGH / LAPTOP preset controls or API
	var gfx_src: String = read_text_file(gfx_path)
	assert_true(
		gfx_src.contains("RTX_ULTRA") and gfx_src.contains("HIGH") and gfx_src.contains("LAPTOP"),
		"GraphicsMenu.gd must expose RTX_ULTRA, HIGH, and LAPTOP runtime presets"
	)

	# Verify MenusOverlay exposes Pause / Garage / Archive menu switching
	var ovl_src: String = read_text_file(ovl_path).to_lower()
	var has_tabs: bool = ovl_src.contains("pause") and (ovl_src.contains("garage") or ovl_src.contains("archive") or ovl_src.contains("provost"))
	assert_true(has_tabs, "MenusOverlay.gd must expose Pause / Garage / Archive menu views")

	var ovl_toggle_m: StringName = _find_first_method(ovl_node, [&"open_menu", &"show_menu", &"open_tab", &"toggle_pause", &"open_pause", &"set_active_tab"])
	if ovl_toggle_m != &"":
		var argc: int = _get_method_arg_count(ovl_node, ovl_toggle_m)
		if argc >= 1:
			safe_call(ovl_node, ovl_toggle_m, [&"pause"], null)
		else:
			safe_call(ovl_node, ovl_toggle_m, [], null)
		await step_frames(1)
		var close_m: StringName = _find_first_method(ovl_node, [&"close_menu", &"hide_menu", &"close", &"toggle_pause"])
		if close_m != &"":
			safe_call(ovl_node, close_m, [], null)
	assert_true(is_instance_valid(gfx_node) and is_instance_valid(ovl_node), "GraphicsMenu and MenusOverlay must operate cleanly")


func _t1_f23_05_save_manager_json_roundtrip() -> void:
	var snap: Dictionary = _snapshot_runtime_state()
	var gs: Node = get_autoload(&"GameState")
	var sm: Node = get_autoload(&"SaveManager")
	if not assert_not_null(gs, "GameState autoload required") or not assert_not_null(sm, "SaveManager autoload required"):
		_restore_runtime_state(snap)
		return

	var save_m: StringName = _find_first_method(sm, [&"save_game", &"save_slot", &"save_to_slot", &"save"])
	var load_m: StringName = _find_first_method(sm, [&"load_game", &"load_slot", &"load_from_slot", &"load"])
	if save_m == &"" or load_m == &"":
		_restore_runtime_state(snap)
		fail("SaveManager missing save/load methods (save_game/save_slot & load_game/load_slot)")
		return

	# Choose valid slot index (SaveManager.MAX_SLOTS - 1, i.e., slot 2) matching SaveManager signature
	var max_slots: int = 3
	var sm_scr_v: Variant = sm.get_script()
	if sm_scr_v is Script:
		var sm_cmap: Dictionary = (sm_scr_v as Script).get_script_constant_map()
		if sm_cmap.has("MAX_SLOTS") and int(sm_cmap["MAX_SLOTS"]) >= 1:
			max_slots = int(sm_cmap["MAX_SLOTS"])
	var slot_index: int = maxi(0, max_slots - 1)
	var slot_arg_type: int = _get_method_first_arg_type(sm, save_m)
	var test_slot: Variant = slot_index
	var fallback_path: String = "user://save_slot_%d.json" % slot_index
	if slot_arg_type == TYPE_STRING or slot_arg_type == TYPE_STRING_NAME:
		test_slot = str(slot_index)

	var save_path: String = fallback_path
	var path_m: StringName = _find_first_method(sm, [&"get_save_path", &"get_slot_path"])
	if path_m != &"":
		var p_var: Variant = safe_call(sm, path_m, [test_slot], "")
		if not str(p_var).is_empty():
			save_path = str(p_var)

	# Back up any pre-existing save file at this valid slot so teardown restores it losslessly
	var abs_save: String = ProjectSettings.globalize_path(save_path)
	var had_existing_save: bool = FileAccess.file_exists(abs_save)
	var existing_save_bytes: PackedByteArray = PackedByteArray()
	if had_existing_save:
		existing_save_bytes = FileAccess.get_file_as_bytes(abs_save)
		DirAccess.remove_absolute(abs_save)

	# Mutate 5 canonical GameState fields
	assert_true(_set_grit_tokens(gs, 1337), "GameState must support setting grit_tokens = 1337")
	_unlock_for_save_test(gs, "weapon", &"lorentz_railgun")
	_unlock_for_save_test(gs, "audio_log", &"LOG_BS_01")
	_unlock_for_save_test(gs, "mission", &"M01_dead_week_wakeup")
	assert_true(_set_active_ending_id(gs, &"ending_a_hard_reset"), "GameState must support setting ending_choice = ending_a_hard_reset")

	# Save to valid slot (MAX_SLOTS - 1)
	var saved_var: Variant = safe_call(sm, save_m, [test_slot], false)
	var saved_ok: bool = (typeof(saved_var) == TYPE_BOOL and bool(saved_var)) or (typeof(saved_var) == TYPE_INT and int(saved_var) == OK)
	assert_true(saved_ok, "SaveManager." + String(save_m) + "(slot " + str(test_slot) + ") must succeed")

	# Validate written JSON file
	var json_exists: bool = FileAccess.file_exists(save_path) or FileAccess.file_exists(abs_save)
	assert_true(json_exists, "SaveManager must write JSON save file at: " + save_path)
	if json_exists:
		var json_text: String = read_text_file(save_path)
		var parsed: Variant = JSON.parse_string(json_text)
		assert_true(parsed is Dictionary and not (parsed as Dictionary).is_empty(), "Saved file must parse as a non-empty JSON Dictionary")

	# Reset GameState and explicitly clear ALL 5 mutated fields prior to load_slot()
	var reset_m: StringName = _find_first_method(gs, [&"reset_for_campaign", &"reset_new_campaign", &"reset_state", &"reset", &"reset_to_defaults"])
	if reset_m != &"":
		safe_call(gs, reset_m, [], null)
	else:
		_set_grit_tokens(gs, 0)
		_clear_for_save_test(gs, "weapon", &"lorentz_railgun")
		_clear_for_save_test(gs, "audio_log", &"LOG_BS_01")
		_clear_for_save_test(gs, "mission", &"M01_dead_week_wakeup")
		_set_active_ending_id(gs, &"")

	if _get_grit_tokens(gs) == 1337:
		_set_grit_tokens(gs, 0)
	if _is_item_unlocked(gs, "weapon", &"lorentz_railgun"):
		_clear_for_save_test(gs, "weapon", &"lorentz_railgun")
	if _is_item_unlocked(gs, "audio_log", &"LOG_BS_01"):
		_clear_for_save_test(gs, "audio_log", &"LOG_BS_01")
	if _is_item_unlocked(gs, "mission", &"M01_dead_week_wakeup"):
		_clear_for_save_test(gs, "mission", &"M01_dead_week_wakeup")
	if _get_active_ending_id(gs) != &"":
		_set_active_ending_id(gs, &"")

	assert_ne(_get_grit_tokens(gs), 1337, "GameState reset must clear grit_tokens prior to load verification")
	assert_false(_is_item_unlocked(gs, "weapon", &"lorentz_railgun"), "GameState reset must clear lorentz_railgun prior to load verification")
	assert_false(_is_item_unlocked(gs, "audio_log", &"LOG_BS_01"), "GameState reset must clear LOG_BS_01 prior to load verification")
	assert_false(_is_item_unlocked(gs, "mission", &"M01_dead_week_wakeup"), "GameState reset must clear M01_dead_week_wakeup prior to load verification")
	assert_eq(_get_active_ending_id(gs), &"", "GameState reset must clear ending_choice prior to load verification")

	# Load back and verify lossless round-trip of all 5 mutated fields
	var loaded_var: Variant = safe_call(sm, load_m, [test_slot], false)
	var loaded_ok: bool = (typeof(loaded_var) == TYPE_BOOL and bool(loaded_var)) or (typeof(loaded_var) == TYPE_INT and int(loaded_var) == OK)

	var grit_restored: int = _get_grit_tokens(gs)
	var railgun_restored: bool = _is_item_unlocked(gs, "weapon", &"lorentz_railgun")
	var log_restored: bool = _is_item_unlocked(gs, "audio_log", &"LOG_BS_01")
	var m01_restored: bool = _is_item_unlocked(gs, "mission", &"M01_dead_week_wakeup")
	var ending_restored: StringName = _get_active_ending_id(gs)

	# Cleanup temporary test save slot file (or restore backed-up bytes) & restore original GameState
	var del_m: StringName = _find_first_method(sm, [&"delete_save_slot", &"delete_save", &"delete_slot", &"remove_save"])
	if del_m != &"":
		safe_call(sm, del_m, [test_slot], null)
	if FileAccess.file_exists(abs_save):
		DirAccess.remove_absolute(abs_save)
	if had_existing_save:
		var restore_f: FileAccess = FileAccess.open(abs_save, FileAccess.WRITE)
		if restore_f != null:
			restore_f.store_buffer(existing_save_bytes)
			restore_f.close()
	_restore_runtime_state(snap)

	assert_true(loaded_ok, "SaveManager." + String(load_m) + "(slot " + str(test_slot) + ") must succeed")
	assert_eq(grit_restored, 1337, "SaveManager round-trip must restore grit_tokens == 1337")
	assert_true(railgun_restored, "SaveManager round-trip must restore unlocked weapon lorentz_railgun")
	assert_true(log_restored, "SaveManager round-trip must restore collected audio log LOG_BS_01")
	assert_true(m01_restored, "SaveManager round-trip must restore completed mission M01_dead_week_wakeup")
	assert_eq(ending_restored, &"ending_a_hard_reset", "SaveManager round-trip must restore ending_a_hard_reset")


func _clear_for_save_test(gs: Node, category: String, item_id: StringName) -> void:
	var prop_cands: Array[StringName] = []
	if category == "weapon":
		prop_cands = [&"unlocked_weapons", &"weapons"]
	elif category == "audio_log":
		prop_cands = [&"collected_audio_logs", &"audio_logs"]
	elif category == "mission":
		prop_cands = [&"completed_missions"]
	for p: StringName in prop_cands:
		if _has_prop(gs, p):
			var cur: Variant = gs.get(p)
			if cur is Array:
				var arr: Array = cur as Array
				arr.erase(item_id)
				arr.erase(String(item_id))
			elif cur is Dictionary:
				var d: Dictionary = cur as Dictionary
				d.erase(item_id)
				d.erase(String(item_id))


func _unlock_for_save_test(gs: Node, category: String, item_id: StringName) -> void:
	var method_cands: Array[StringName] = []
	var prop_cands: Array[StringName] = []
	if category == "weapon":
		method_cands = [&"unlock_weapon", &"add_weapon"]
		prop_cands = [&"unlocked_weapons", &"weapons"]
	elif category == "audio_log":
		method_cands = [&"collect_audio_log", &"mark_audio_log_collected", &"add_audio_log"]
		prop_cands = [&"collected_audio_logs", &"audio_logs"]
	elif category == "mission":
		method_cands = [&"mark_mission_completed", &"complete_mission", &"add_completed_mission"]
		prop_cands = [&"completed_missions"]

	var m: StringName = _find_first_method(gs, method_cands)
	if m != &"":
		safe_call(gs, m, [item_id], null)
		return
	for p: StringName in prop_cands:
		if _has_prop(gs, p):
			var cur: Variant = gs.get(p)
			if cur is Array:
				var arr: Array = cur as Array
				if not arr.has(item_id):
					arr.append(item_id)
				return
			elif cur is Dictionary:
				(cur as Dictionary)[item_id] = true
				return


# =============================================================================
# Feature F24 — Harnesses, Unified E2E Runner & Standalone Windows Export (5 Tests)
# =============================================================================

func _t1_f24_01_smoke_test_runner_present_and_valid() -> void:
	var tscn_path: String = "res://tests/SmokeTestRunner.tscn"
	var gd_path: String = "res://tests/SmokeTestRunner.gd"
	assert_true(_raw_file_exists(tscn_path), "SmokeTestRunner.tscn must exist on disk")
	assert_true(_raw_file_exists(gd_path), "SmokeTestRunner.gd must exist on disk")
	assert_file_exists(tscn_path, "SmokeTestRunner.tscn must exist")
	assert_file_exists(gd_path, "SmokeTestRunner.gd must exist")

	var scene_res: Resource = load_res(tscn_path)
	var script_res: Resource = load_res(gd_path)
	assert_not_null(scene_res, "SmokeTestRunner.tscn must load cleanly")
	assert_not_null(script_res, "SmokeTestRunner.gd must load cleanly")
	if scene_res != null:
		assert_true(scene_res is PackedScene, "SmokeTestRunner.tscn must be a PackedScene")
	if script_res != null:
		assert_true(script_res is Script, "SmokeTestRunner.gd must be a Script")

	var src: String = read_text_file(gd_path)
	var lower: String = src.to_lower()
	assert_true(src.contains("EventBus") and src.contains("ProfessorWittAdvisor"), "SmokeTestRunner.gd must verify Autoloads including EventBus and ProfessorWittAdvisor")
	assert_true(lower.contains("gdshader"), "SmokeTestRunner.gd must verify custom .gdshader compilation")
	assert_true(src.contains("MainWorld"), "SmokeTestRunner.gd must verify MainWorld campus assembly")
	assert_true(src.contains("BoilermakerSpecial") or lower.contains("vehicle"), "SmokeTestRunner.gd must verify vehicle physics & cockpit camera")
	assert_true(src.contains("AureliusVocoder") or src.contains("SynthwaveSequencer") or lower.contains("audio"), "SmokeTestRunner.gd must verify procedural DSP audio")
	assert_true(lower.contains("witt") or lower.contains("advisor"), "SmokeTestRunner.gd must verify Professor Witt R4 assets & triggers")


func _t1_f24_02_visual_capture_harness_7_viewpoints() -> void:
	var tscn_path: String = "res://tests/VisualCaptureHarness.tscn"
	var gd_path: String = "res://tests/VisualCaptureHarness.gd"
	assert_true(_raw_file_exists(tscn_path), "VisualCaptureHarness.tscn must exist on disk")
	assert_true(_raw_file_exists(gd_path), "VisualCaptureHarness.gd must exist on disk")
	assert_file_exists(tscn_path, "VisualCaptureHarness.tscn must exist")
	assert_file_exists(gd_path, "VisualCaptureHarness.gd must exist")

	var scene_res: Resource = load_res(tscn_path)
	var script_res: Resource = load_res(gd_path)
	assert_not_null(scene_res, "VisualCaptureHarness.tscn must load cleanly")
	assert_not_null(script_res, "VisualCaptureHarness.gd must load cleanly")

	var src: String = read_text_file(gd_path)
	assert_true(src.contains("2560") and src.contains("1440"), "VisualCaptureHarness.gd must target exact 2560x1440 resolution")
	assert_true(src.contains("RTX_ULTRA"), "VisualCaptureHarness.gd must target RTX_ULTRA preset")
	assert_true(src.contains("telemetry_3070ti.json"), "VisualCaptureHarness.gd must output telemetry_3070ti.json")
	assert_true(src.contains("110") and src.contains("2800"), "VisualCaptureHarness.gd must assert >= 110 FPS and < 2800 MB VRAM thresholds")

	for png_name: String in CANONICAL_SHOWCASE_PNGS:
		assert_true(src.contains(png_name), "VisualCaptureHarness.gd must capture canonical viewpoint PNG: " + png_name)


func _t1_f24_03_unified_e2e_powershell_runner() -> void:
	var ps1_path: String = "res://tests/run_e2e_suite.ps1"
	if not assert_true(_raw_file_exists(ps1_path), "tests/run_e2e_suite.ps1 must exist on disk"):
		return
	var src: String = read_text_file(ps1_path)
	assert_gt(float(src.strip_edges().length()), 0.0, "tests/run_e2e_suite.ps1 must be non-empty")

	var required_switches: Array[String] = [
		"Tier",
		"StaticOnly",
		"SmokeOnly",
		"VisualOnly",
		"PocMode",
		"ExportCheck",
		"Filter",
		"JsonOut",
	]
	for sw: String in required_switches:
		var has_sw: bool = src.contains("$" + sw) or src.contains("-" + sw)
		assert_true(has_sw, "run_e2e_suite.ps1 must support canonical CLI switch: -" + sw)

	assert_true(src.contains("Godot_v4.6") and src.contains("console.exe"), "run_e2e_suite.ps1 must discover portable Godot 4.6 console binary")


func _t1_f24_04_export_presets_cfg_windows_r4_assets() -> void:
	var cfg_path: String = "res://export_presets.cfg"
	if not assert_true(_raw_file_exists(cfg_path), "export_presets.cfg must exist at project root"):
		return

	var src: String = read_text_file(cfg_path)
	assert_true(src.contains("Windows Desktop"), "export_presets.cfg must configure Windows Desktop preset")
	assert_true(src.contains("build/ProtocolBoilermaker.exe"), "export_presets.cfg must export to build/ProtocolBoilermaker.exe")

	var cfg: ConfigFile = ConfigFile.new()
	var err: int = cfg.load(ProjectSettings.globalize_path(cfg_path))
	assert_eq(err, OK, "export_presets.cfg must parse cleanly via ConfigFile")
	if err == OK:
		var platform_str: String = str(cfg.get_value("preset.0", "platform", ""))
		var export_path_str: String = str(cfg.get_value("preset.0", "export_path", ""))
		var include_str: String = str(cfg.get_value("preset.0", "include_filter", ""))
		var exclude_str: String = str(cfg.get_value("preset.0", "exclude_filter", ""))
		assert_eq(platform_str, "Windows Desktop", "preset.0 platform must be Windows Desktop")
		assert_true(export_path_str.contains("build/ProtocolBoilermaker.exe"), "preset.0 export_path must target build/ProtocolBoilermaker.exe")
		assert_true(include_str.contains(".jpg") and include_str.contains(".ogg") and include_str.contains(".gdshader") and include_str.contains(".json"), "preset.0 include_filter must bundle .jpg, .ogg, .gdshader, and .json R4/shader assets")
		assert_true(exclude_str.contains(".tools"), "preset.0 exclude_filter must exclude gitignored .tools directory")


func _t1_f24_05_standalone_exe_and_run_game_bat() -> void:
	# Honest progressive check: fails until M6 standalone Windows export completes.
	var exe_res_path: String = "res://build/ProtocolBoilermaker.exe"
	var bat_res_path: String = "res://run_game.bat"
	var exe_abs_path: String = ProjectSettings.globalize_path(exe_res_path)
	var bat_abs_path: String = ProjectSettings.globalize_path(bat_res_path)

	var exe_exists: bool = FileAccess.file_exists(exe_abs_path)
	assert_true(exe_exists, "Standalone Windows executable must exist at build/ProtocolBoilermaker.exe")
	if exe_exists:
		var f: FileAccess = FileAccess.open(exe_abs_path, FileAccess.READ)
		if assert_not_null(f, "build/ProtocolBoilermaker.exe must open cleanly for PE inspection"):
			var exe_size: int = f.get_length()
			var magic: PackedByteArray = f.get_buffer(2)
			f.close()
			assert_gt(float(exe_size), 1048576.0, "build/ProtocolBoilermaker.exe must be > 1 MB (real standalone export)")
			assert_eq(magic.size(), 2, "build/ProtocolBoilermaker.exe must have >= 2 header bytes")
			if magic.size() == 2:
				assert_eq(magic[0], 0x4D, "build/ProtocolBoilermaker.exe PE header byte 0 must be 'M' (0x4D)")
				assert_eq(magic[1], 0x5A, "build/ProtocolBoilermaker.exe PE header byte 1 must be 'Z' (0x5A)")

	var bat_exists: bool = FileAccess.file_exists(bat_abs_path)
	assert_true(bat_exists, "One-click launcher run_game.bat must exist at project root")
	if bat_exists:
		var bat_text: String = read_text_file(bat_res_path)
		assert_gt(float(bat_text.strip_edges().length()), 0.0, "run_game.bat must be non-empty")
		assert_true(bat_text.contains("ProtocolBoilermaker.exe"), "run_game.bat must launch ProtocolBoilermaker.exe")
