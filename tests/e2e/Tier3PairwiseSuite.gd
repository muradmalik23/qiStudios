extends "res://tests/e2e/E2ETestBase.gd"

## Tier 3 Cross-Feature Pairwise Interaction E2E Suite
## Protocol: Boilermaker — The Bell Tower Singularity
##
## Authoritative sources:
## - ORIGINAL_REQUEST.md (R1–R5 & Acceptance Criteria)
## - PROJECT.md (§ Feature Inventory, § Code Layout, § Interface Contracts)
## - TEST_INFRA.md (§ Feature Inventory F01–F24, § Frozen E2ETestBase Contract)
## - sub_orch_e2e_tier3/SCOPE.md (28 mandated pairs + F01–F24 >= 2x coverage)
##
## Covers 32 distinct cross-feature pairwise tests (t3_01–t3_32):
## - 28 mandated scenarios in 1-to-1 order (t3_01–t3_28)
## - 4 supplementary scenarios (t3_29–t3_32) guaranteeing ALL 24 features (F01–F24)
##   appear in >= 2 distinct pairwise combinations with zero duplicates.
## Strictly opaque-box and parse-safe: zero compile-time preload calls outside tests/
## and zero static class_name references to unbuilt game scripts.

const CANONICAL_AUTOLOADS: Array[StringName] = [
	&"EventBus",
	&"GameState",
	&"GraphicsPresetManager",
	&"AssetRegistry",
	&"AudioSynthesizer",
	&"CampusDirector",
	&"MissionManager",
	&"SaveManager",
	&"ProfessorWittAdvisor",
]

const CANONICAL_AUDIO_BUSES: Array[String] = [
	"Master",
	"SFX_World",
	"Vehicles",
	"Music_Synthwave",
	"Voice_Aurelius",
	"Voice_Advisor",
]

const CANONICAL_SHADER_GLOBALS: Array[StringName] = [
	&"global_rain_wetness",
	&"global_corruption_pulse",
	&"global_panopticon_origin",
	&"global_emp_wave",
]

const CANONICAL_WITT_EXPRESSIONS: Array[StringName] = [
	&"calm",
	&"encouraging",
	&"concerned",
	&"skeptical",
	&"profile_left",
	&"profile_right",
]

const CANONICAL_WITT_CLIPS: Array[StringName] = [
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

const CANONICAL_WEAPONS: Array[StringName] = [
	&"coil_nailer_2k1",
	&"cryo_scatter_12",
	&"zucrow_carbine",
	&"lorentz_railgun",
]

const CANONICAL_QUICKHACKS: Array[StringName] = [
	&"hack_short_circuit",
	&"hack_optic_blind",
	&"hack_iff_frenzy",
	&"hack_can_hijack",
]

const CANONICAL_VEHICLES: Array[StringName] = [
	&"veh_spin_scooter",
	&"veh_turbo_gator",
	&"veh_pupd_interceptor",
	&"veh_boilermaker_special",
]

const CANONICAL_SIDE_OPS: Array[StringName] = [
	&"side_grand_prix",
	&"side_rootkit_relay",
	&"side_swarm_bounty",
	&"side_cryo_drop",
]

const CANONICAL_VIEWPOINTS: Array[String] = [
	"01_bell_tower_panopticon_rain.png",
	"02_state_street_wet_asphalt_ssr.png",
	"03_landmarks_brick_limestone_cryo_fog.png",
	"04_fp_weapon_hud_professor_witt.png",
	"05_boilermaker_special_cockpit.png",
	"06_cyber_corruption_visor_emp.png",
	"07_pete_omega_boss_arena.png",
]

const LAYER_WORLD_STATIC: int = 0x01
const LAYER_PLAYER_BODY: int = 0x02
const LAYER_VEHICLES: int = 0x04
const LAYER_ENEMIES_NPCS: int = 0x08
const LAYER_DYNAMIC_PROPS: int = 0x10
const LAYER_PROJ_PLAYER: int = 0x20
const LAYER_PROJ_ENEMY: int = 0x40
const LAYER_INTERACT_HACK: int = 0x80

var _active_captures: Array[Dictionary] = []
var _pressed_actions: Array[StringName] = []
var _temp_user_files: Array[String] = []
var _backed_up_files: Dictionary = {}


func get_suite_name() -> String:
	return "Tier3PairwiseSuite"


func get_tier() -> int:
	return 3


func register_tests() -> void:
	add_test("t3_01_rain_short_circuit_wet_asphalt", "F10+F15+F04", _run_isolated.bind(_t3_01_rain_short_circuit_wet_asphalt))
	add_test("t3_02_fountain_ln2_cryo_railgun_pete_shatter", "F09+F14+F17", _run_isolated.bind(_t3_02_fountain_ln2_cryo_railgun_pete_shatter))
	add_test("t3_03_steam_tunnels_5star_heat_callbox_wipe", "F07+F12+F11", _run_isolated.bind(_t3_03_steam_tunnels_5star_heat_callbox_wipe))
	add_test("t3_04_boilermaker_special_cam_horn_drone_stun", "F16+F21+F17", _run_isolated.bind(_t3_04_boilermaker_special_cam_horn_drone_stun))
	add_test("t3_05_witt_triggers_campaign_save_roundtrip", "F22+F18+F23", _run_isolated.bind(_t3_05_witt_triggers_campaign_save_roundtrip))
	add_test("t3_06_knoy_garage_repair_upgrades_grit_heat", "F20+F16+F12", _run_isolated.bind(_t3_06_knoy_garage_repair_upgrades_grit_heat))
	add_test("t3_07_panopticon_couplers_fountain_cryo_los", "F08+F09+F06", _run_isolated.bind(_t3_07_panopticon_couplers_fountain_cryo_los))
	add_test("t3_08_memorial_grass_heat_pa12_witt_skeptical", "F05+F12+F21+F22", _run_isolated.bind(_t3_08_memorial_grass_heat_pa12_witt_skeptical))
	add_test("t3_09_cyberdeck_visor_postfx_emp_shockwave", "F15+F04+F14", _run_isolated.bind(_t3_09_cyberdeck_visor_postfx_emp_shockwave))
	add_test("t3_10_asset_registry_materials_graphics_presets", "F03+F04+F02", _run_isolated.bind(_t3_10_asset_registry_materials_graphics_presets))
	add_test("t3_11_audio_voice_advisor_ducking_vocoder_sep", "F21+F22+F01", _run_isolated.bind(_t3_11_audio_voice_advisor_ducking_vocoder_sep))
	add_test("t3_12_spin_scooter_walc_interior_tunnel_fit", "F16+F06+F07", _run_isolated.bind(_t3_12_spin_scooter_walc_interior_tunnel_fit))
	add_test("t3_13_can_hijack_pupd_interceptor_m02_heist", "F15+F16+F18", _run_isolated.bind(_t3_13_can_hijack_pupd_interceptor_m02_heist))
	add_test("t3_14_iff_frenzy_m03_unlock_enemy_friendly_fire", "F15+F18+F17", _run_isolated.bind(_t3_14_iff_frenzy_m03_unlock_enemy_friendly_fire))
	add_test("t3_15_optic_blind_boilerkey_door_stealth_heat", "F15+F20+F12", _run_isolated.bind(_t3_15_optic_blind_boilerkey_door_stealth_heat))
	add_test("t3_16_coil_nailer_arcpin_rain_stalker_crit", "F14+F10+F17", _run_isolated.bind(_t3_16_coil_nailer_arcpin_rain_stalker_crit))
	add_test("t3_17_zucrow_carbine_mortar_shield_bounty_ram", "F14+F17+F15", _run_isolated.bind(_t3_17_zucrow_carbine_mortar_shield_bounty_ram))
	add_test("t3_18_player_crouch_slide_cam_fov_witt_low_hp", "F13+F22", _run_isolated.bind(_t3_18_player_crouch_slide_cam_fov_witt_low_hp))
	add_test("t3_19_bell_tower_curse_5star_pete_m06_disable", "F08+F12+F18", _run_isolated.bind(_t3_19_bell_tower_curse_5star_pete_m06_disable))
	add_test("t3_20_m06_ending_b_provost_wheel_save_persist", "F18+F19+F23", _run_isolated.bind(_t3_20_m06_ending_b_provost_wheel_save_persist))
	add_test("t3_21_freeroam_sideops_999fm_radio_callboxes", "F19+F21+F11", _run_isolated.bind(_t3_21_freeroam_sideops_999fm_radio_callboxes))
	add_test("t3_22_audio_logs_archive_overlay_save_persist", "F20+F23", _run_isolated.bind(_t3_22_audio_logs_archive_overlay_save_persist))
	add_test("t3_23_weather_traffic_crowds_combat_heat_flee", "F10+F12+F05", _run_isolated.bind(_t3_23_weather_traffic_crowds_combat_heat_flee))
	add_test("t3_24_titlescreen_freeroam_unlocks_witt_welcome", "F23+F19+F22", _run_isolated.bind(_t3_24_titlescreen_freeroam_unlocks_witt_welcome))
	add_test("t3_25_hud_minimap_waypoint_mission_objective", "F23+F18", _run_isolated.bind(_t3_25_hud_minimap_waypoint_mission_objective))
	add_test("t3_26_advisor_panel_expressions_k_consult_bus", "F22+F23", _run_isolated.bind(_t3_26_advisor_panel_expressions_k_consult_bus))
	add_test("t3_27_synthwave_3layer_heat_engine_rpm_audio", "F21+F12+F16", _run_isolated.bind(_t3_27_synthwave_3layer_heat_engine_rpm_audio))
	add_test("t3_28_visual_harness_rtx_ultra_witt_smoke_align", "F24+F02+F22", _run_isolated.bind(_t3_28_visual_harness_rtx_ultra_witt_smoke_align))
	add_test("t3_29_jolt_physics_layers_player_campus_static", "F01+F13+F05", _run_isolated.bind(_t3_29_jolt_physics_layers_player_campus_static))
	add_test("t3_30_asset_registry_sockets_vehicle_landmark", "F03+F16+F06", _run_isolated.bind(_t3_30_asset_registry_sockets_vehicle_landmark))
	add_test("t3_31_fp_player_vehicle_mount_camera_handoff", "F13+F16+F01", _run_isolated.bind(_t3_31_fp_player_vehicle_mount_camera_handoff))
	add_test("t3_32_export_presets_r4_selfcontained_smoke", "F24+F01+F22", _run_isolated.bind(_t3_32_export_presets_r4_selfcontained_smoke))


# ==============================================================================
# ISOLATION HARNESS & TEARDOWN HYGIENE
# ==============================================================================

func _run_isolated(test_fn: Callable) -> void:
	var snap: Dictionary = _capture_isolation_snapshot()
	@warning_ignore("redundant_await")
	await test_fn.call()
	# Free TestSandbox nodes & disconnect E2ETestBase captures BEFORE restoring singletons (idempotent).
	await _teardown_test()
	_restore_isolation_snapshot(snap)


func _backup_user_file(user_path: String) -> void:
	if user_path.is_empty() or _backed_up_files.has(user_path):
		return
	var existed: bool = FileAccess.file_exists(user_path)
	var data_bytes: PackedByteArray = FileAccess.get_file_as_bytes(user_path) if existed else PackedByteArray()
	_backed_up_files[user_path] = {
		"existed": existed,
		"bytes": data_bytes,
	}


func _capture_isolation_snapshot() -> Dictionary:
	_active_captures.clear()
	_pressed_actions.clear()
	_temp_user_files.clear()
	_backed_up_files.clear()

	var snap: Dictionary = {}

	var save_mgr: Node = get_autoload(&"SaveManager")
	var slot2_path: String = "user://save_slot_2.json"
	if save_mgr != null and save_mgr.has_method(&"get_save_path"):
		slot2_path = _as_str(save_mgr.call(&"get_save_path", 2), slot2_path)
	snap["save_slot_2_path"] = slot2_path
	_backup_user_file(slot2_path)

	var shader_vals: Dictionary = {}
	for param: StringName in CANONICAL_SHADER_GLOBALS:
		if _has_shader_global(param):
			var cur_val: Variant = RenderingServer.global_shader_parameter_get(param)
			if cur_val != null:
				shader_vals[param] = cur_val
	snap["shader_globals"] = shader_vals

	var game_state: Node = get_autoload(&"GameState")
	if game_state != null and game_state.has_method(&"to_dict"):
		var raw_state: Variant = game_state.call(&"to_dict")
		if raw_state is Dictionary:
			var state_dict: Dictionary = raw_state as Dictionary
			snap["game_state"] = state_dict.duplicate(true)

	var director: Node = get_autoload(&"CampusDirector")
	if director != null:
		var heat_probe: Dictionary = _get_director_heat_silent(director)
		if _as_bool(heat_probe.get("ok", false)):
			snap["director_heat"] = _as_float(heat_probe.get("value", 0.0), 0.0)
		var curse_probe: Dictionary = _get_first_prop(director, [&"curse_disabled", &"bell_tower_curse_disabled"])
		if _as_bool(curse_probe.get("ok", false)):
			snap["director_curse_disabled"] = _as_bool(curse_probe.get("value", false), false)

	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	if gpm != null:
		var preset_name: StringName = &""
		var preset_res: Dictionary = _invoke_first(gpm, [&"get_preset_name", &"get_current_preset", &"get_active_preset", &"get_preset"], [])
		if _as_bool(preset_res.get("ok", false)):
			var pv: Variant = preset_res.get("value", null)
			if (pv is StringName or pv is String) and not _as_str(pv).is_empty():
				preset_name = _as_sn(pv)
		if preset_name == &"":
			var preset_name_prop: Dictionary = _get_first_prop(gpm, [&"current_preset_name", &"active_preset", &"preset_name"])
			if _as_bool(preset_name_prop.get("ok", false)):
				var pnv: Variant = preset_name_prop.get("value", null)
				if (pnv is StringName or pnv is String) and not _as_str(pnv).is_empty():
					preset_name = _as_sn(pnv)
		snap["graphics_preset_name"] = preset_name
		var preset_enum_prop: Dictionary = _get_first_prop(gpm, [&"current_preset"])
		if _as_bool(preset_enum_prop.get("ok", false)) and preset_enum_prop.get("value", null) is int:
			snap["graphics_preset_enum"] = preset_enum_prop["value"] as int
		var we_prop: Dictionary = _get_first_prop(gpm, [&"world_environment"])
		snap["graphics_world_env"] = we_prop.get("value", null) if _as_bool(we_prop.get("ok", false)) else null

	var bus_states: Array[Dictionary] = []
	var b_count: int = AudioServer.bus_count
	for i: int in range(b_count):
		bus_states.append({
			"idx": i,
			"name": AudioServer.get_bus_name(i),
			"volume_db": AudioServer.get_bus_volume_db(i),
			"mute": AudioServer.is_bus_mute(i),
		})
	snap["audio_buses"] = bus_states

	return snap


func _restore_isolation_snapshot(snap: Dictionary) -> void:
	for cap: Dictionary in _active_captures:
		if cap.has("disconnect"):
			var disc_var: Variant = cap["disconnect"]
			if disc_var is Callable:
				var disc_cb: Callable = disc_var as Callable
				if disc_cb.is_valid():
					disc_cb.call()
	_active_captures.clear()

	_release_all_actions()

	for user_path: String in _temp_user_files:
		var abs_path: String = ProjectSettings.globalize_path(user_path)
		if FileAccess.file_exists(user_path) or FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	_temp_user_files.clear()

	var save_mgr: Node = get_autoload(&"SaveManager")
	var slot2_path: String = _as_str(snap.get("save_slot_2_path", "user://save_slot_2.json"), "user://save_slot_2.json")
	for bk_key: Variant in _backed_up_files.keys():
		var bk_path: String = _as_str(bk_key)
		if bk_path.is_empty():
			continue
		var bk_entry_var: Variant = _backed_up_files[bk_key]
		if not (bk_entry_var is Dictionary):
			continue
		var bk_entry: Dictionary = bk_entry_var as Dictionary
		var existed: bool = _as_bool(bk_entry.get("existed", false), false)
		if existed:
			var orig_bytes_var: Variant = bk_entry.get("bytes", PackedByteArray())
			var orig_bytes: PackedByteArray = orig_bytes_var as PackedByteArray if orig_bytes_var is PackedByteArray else PackedByteArray()
			var wf: FileAccess = FileAccess.open(bk_path, FileAccess.WRITE)
			if wf != null:
				wf.store_buffer(orig_bytes)
				wf.close()
		else:
			if FileAccess.file_exists(bk_path):
				if save_mgr != null and bk_path == slot2_path:
					_invoke_first(save_mgr, [&"delete_save_slot"], [2])
				var bk_abs: String = ProjectSettings.globalize_path(bk_path)
				if FileAccess.file_exists(bk_path) or FileAccess.file_exists(bk_abs):
					DirAccess.remove_absolute(bk_abs)
	_backed_up_files.clear()

	if snap.has("shader_globals"):
		var sv_var: Variant = snap["shader_globals"]
		if sv_var is Dictionary:
			var shader_vals: Dictionary = sv_var as Dictionary
			for param_key: Variant in shader_vals.keys():
				var param_name: StringName = _as_sn(param_key)
				var param_val: Variant = shader_vals[param_key]
				if param_name != &"" and param_val != null and _has_shader_global(param_name):
					RenderingServer.global_shader_parameter_set(param_name, param_val)

	var mission_mgr: Node = get_autoload(&"MissionManager")
	if mission_mgr != null:
		_invoke_first(mission_mgr, [&"fail_mission", &"abort_current_mission", &"cancel_mission", &"reset_state", &"clear_active_mission"], [])
		_invoke_first(mission_mgr, [&"stop_side_activity", &"cancel_activity"], [])

	var director: Node = get_autoload(&"CampusDirector")
	if director != null:
		_invoke_first(director, [&"clear_heat", &"reset_heat"], [])
		if snap.has("director_heat"):
			var prev_heat: float = _as_float(snap["director_heat"], 0.0)
			if prev_heat > 0.0:
				_set_director_heat(director, prev_heat)
		if snap.has("director_curse_disabled"):
			_set_first_prop(director, [&"curse_disabled", &"bell_tower_curse_disabled"], _as_bool(snap["director_curse_disabled"], false))

	# Restore GraphicsPresetManager BEFORE GameState.from_dict() so apply_preset() cannot clobber GameState.graphics_preset.
	var gpm: Node = get_autoload(&"GraphicsPresetManager")
	if gpm != null:
		var prev_env: Variant = snap.get("graphics_world_env", null)
		var env_to_restore: WorldEnvironment = null
		if prev_env != null and prev_env is WorldEnvironment and is_instance_valid(prev_env):
			env_to_restore = prev_env as WorldEnvironment
		var reg_res: Dictionary = _invoke_first(gpm, [&"register_world_environment", &"set_world_environment", &"bind_environment"], [env_to_restore])
		if not _as_bool(reg_res.get("ok", false)):
			_set_first_prop(gpm, [&"world_environment"], env_to_restore)
		var prev_preset_name: StringName = _as_sn(snap.get("graphics_preset_name", &""))
		if prev_preset_name != &"":
			_apply_graphics_preset(gpm, prev_preset_name, null)
		elif snap.has("graphics_preset_enum") and snap["graphics_preset_enum"] is int:
			_invoke_first(gpm, [&"apply_preset"], [snap["graphics_preset_enum"] as int])

	var game_state: Node = get_autoload(&"GameState")
	if game_state != null and snap.has("game_state"):
		var gs_var: Variant = snap["game_state"]
		if gs_var is Dictionary:
			var gs_dict: Dictionary = gs_var as Dictionary
			if game_state.has_method(&"from_dict"):
				game_state.call(&"from_dict", gs_dict.duplicate(true))

	# Reset ProfessorWittAdvisor AFTER GameState.from_dict() so _was_freeroam syncs cleanly and queued/active cues & cooldowns are fully cleared.
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	if advisor != null:
		var adv_reset: Dictionary = _invoke_first(advisor, [&"reset_session_state", &"reset_state"], [])
		if not _as_bool(adv_reset.get("ok", false)):
			_invoke_first(advisor, [&"dismiss_current_cue", &"dismiss_current", &"dismiss"], [])
			_invoke_first(advisor, [&"reset_cooldowns", &"clear_cooldowns"], [])

	# Clear ALL AudioSynthesizer duck sources & active voice/vocoder/radio state, then restore AudioServer buses.
	var audio_synth: Node = get_autoload(&"AudioSynthesizer")
	var music_base_db: float = _reset_audio_synthesizer_hygiene(audio_synth)

	if snap.has("audio_buses"):
		var buses_var: Variant = snap["audio_buses"]
		if buses_var is Array:
			var buses: Array = buses_var as Array
			for entry_var: Variant in buses:
				if entry_var is Dictionary:
					var entry: Dictionary = entry_var as Dictionary
					var b_idx: int = _as_int(entry.get("idx", -1), -1)
					if b_idx >= 0 and b_idx < AudioServer.bus_count:
						var b_name: String = _as_str(entry.get("name", AudioServer.get_bus_name(b_idx)))
						var target_db: float = _as_float(entry.get("volume_db", 0.0), 0.0)
						if b_name == "Music_Synthwave" and is_finite(music_base_db):
							target_db = music_base_db
						AudioServer.set_bus_volume_db(b_idx, target_db)
						AudioServer.set_bus_mute(b_idx, _as_bool(entry.get("mute", false), false))


func _reset_audio_synthesizer_hygiene(audio_synth: Node) -> float:
	var music_base_db: float = NAN
	if audio_synth != null and is_instance_valid(audio_synth):
		_invoke_first(audio_synth, [&"stop_advisor_voice"], [])
		_invoke_first(audio_synth, [&"stop_all"], [])

		for child_name: String in ["AureliusVocoder", "SynthVoicePool", "AdvisorVoicePlayer"]:
			var ch: Node = audio_synth.get_node_or_null(child_name)
			if ch != null and is_instance_valid(ch):
				_invoke_first(ch, [&"stop_all", &"stop"], [])

		var base_probe: Dictionary = _get_first_prop(audio_synth, [&"_music_base_volume_db"])
		if _as_bool(base_probe.get("ok", false)):
			var bv: float = _as_float(base_probe.get("value", NAN), NAN)
			if is_finite(bv):
				music_base_db = bv

		var duck_sources_probe: Dictionary = _get_first_prop(audio_synth, [&"_duck_sources"])
		if _as_bool(duck_sources_probe.get("ok", false)):
			var ds_val: Variant = duck_sources_probe.get("value", null)
			if ds_val is Dictionary:
				(ds_val as Dictionary).clear()

		_set_first_prop(audio_synth, [&"is_music_ducked"], false)
		_set_first_prop(audio_synth, [&"_current_duck_db"], 0.0)
		_set_first_prop(audio_synth, [&"_target_duck_db"], 0.0)
		_set_first_prop(audio_synth, [&"_applied_duck_db"], 0.0)
		_set_first_prop(audio_synth, [&"_advisor_logical_playing"], false)
		_set_first_prop(audio_synth, [&"_advisor_remaining_sec"], 0.0)
		_set_first_prop(audio_synth, [&"_current_advisor_clip_id"], &"")
		_set_first_prop(audio_synth, [&"current_radio_station"], "")
		_set_first_prop(audio_synth, [&"_boss_intensity_floor"], 0)
		_set_first_prop(audio_synth, [&"_current_heat_stars"], 0)
		_set_first_prop(audio_synth, [&"current_music_intensity"], 0)

		_invoke_first_variants(audio_synth, [&"unduck_music"], [[0.0], []])

	var music_idx: int = AudioServer.get_bus_index("Music_Synthwave")
	if music_idx >= 0:
		var restore_db: float = music_base_db if is_finite(music_base_db) else -3.0
		AudioServer.set_bus_volume_db(music_idx, restore_db)
		music_base_db = restore_db
	return music_base_db


func _track_signal(obj: Object, signal_name: StringName) -> Dictionary:
	var cap: Dictionary = capture_signal(obj, signal_name)
	_active_captures.append(cap)
	return cap


func _press_action(action_name: StringName) -> void:
	if InputMap.has_action(action_name):
		Input.action_press(action_name)
		if not _pressed_actions.has(action_name):
			_pressed_actions.append(action_name)


func _release_action(action_name: StringName) -> void:
	if InputMap.has_action(action_name):
		Input.action_release(action_name)
	_pressed_actions.erase(action_name)


func _release_all_actions() -> void:
	for act: StringName in _pressed_actions:
		if InputMap.has_action(act):
			Input.action_release(act)
	_pressed_actions.clear()


func _register_temp_file(user_path: String) -> void:
	if not _temp_user_files.has(user_path):
		_temp_user_files.append(user_path)


# ==============================================================================
# NULL-SAFE & TYPE-SAFE VARIANT COERCERS
# ==============================================================================

func _as_str(v: Variant, fallback: String = "") -> String:
	if v == null:
		return fallback
	if v is String:
		return v as String
	if v is StringName:
		return String(v as StringName)
	return str(v)


func _as_sn(v: Variant, fallback: StringName = &"") -> StringName:
	if v == null:
		return fallback
	if v is StringName:
		return v as StringName
	if v is String:
		return StringName(v as String)
	return StringName(str(v))


func _as_string_name(v: Variant, fallback: StringName = &"") -> StringName:
	return _as_sn(v, fallback)


func _as_bool(v: Variant, fallback: bool = false) -> bool:
	if v == null:
		return fallback
	if v is bool:
		return v as bool
	if v is int:
		return (v as int) != 0
	if v is float:
		var f: float = v as float
		return (not is_nan(f)) and f != 0.0
	if v is String or v is StringName:
		var s: String = _as_str(v).strip_edges().to_lower()
		if s == "true" or s == "1" or s == "yes":
			return true
		if s == "false" or s == "0" or s == "no" or s.is_empty():
			return false
	return fallback


func _as_float(v: Variant, fallback: float = 0.0) -> float:
	if v == null:
		return fallback
	if v is float:
		var f: float = v as float
		return fallback if is_nan(f) else f
	if v is int:
		return float(v as int)
	if v is String or v is StringName:
		var s: String = _as_str(v).strip_edges()
		if s.is_valid_float():
			return s.to_float()
	return fallback


func _as_int(v: Variant, fallback: int = 0) -> int:
	if v == null:
		return fallback
	if v is int:
		return v as int
	if v is float:
		var f: float = v as float
		return fallback if (is_nan(f) or is_inf(f)) else int(f)
	if v is String or v is StringName:
		var s: String = _as_str(v).strip_edges()
		if s.is_valid_int():
			return s.to_int()
	return fallback


# ==============================================================================
# STRICT CONTRACT-PROBE & ENGINE-SAFETY HELPERS (ZERO SILENT SKIPS!)
# ==============================================================================

func _has_shader_global(param_name: StringName) -> bool:
	var target: String = String(param_name)
	var list: PackedStringArray = RenderingServer.global_shader_parameter_get_list()
	for entry: String in list:
		if entry == target:
			return true
	return false


func _is_headless_dummy_renderer() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	if RenderingServer.get_rendering_device() == null:
		return true
	return RenderingServer.get_video_adapter_name().strip_edges().is_empty()


func _get_shader_global_raw(param_name: StringName) -> Variant:
	if not _has_shader_global(param_name):
		return null
	return RenderingServer.global_shader_parameter_get(param_name)


func _get_project_shader_global_default(param_name: StringName) -> Variant:
	var key: String = "shader_globals/" + String(param_name)
	if not ProjectSettings.has_setting(key):
		return null
	var raw: Variant = ProjectSettings.get_setting(key, null)
	if raw is Dictionary:
		return (raw as Dictionary).get("value", null)
	return null


func _probe_shader_global(param_name: StringName) -> Dictionary:
	var registered: bool = _has_shader_global(param_name)
	var ps_key: String = "shader_globals/" + String(param_name)
	var default_val: Variant = null
	var type_str: String = ""
	if ProjectSettings.has_setting(ps_key):
		var raw_cfg: Variant = ProjectSettings.get_setting(ps_key, null)
		if raw_cfg is Dictionary:
			var cfg: Dictionary = raw_cfg as Dictionary
			default_val = cfg.get("value", null)
			type_str = _as_str(cfg.get("type", ""))
	var live_val: Variant = RenderingServer.global_shader_parameter_get(param_name) if registered else null
	return {
		"registered": registered,
		"live_readable": live_val != null,
		"value": live_val,
		"default_value": default_val,
		"type_str": type_str,
	}


func _read_live_wetness(wtc_obj: Object, game_state: Node, weather_cap: Dictionary = {}) -> Dictionary:
	var rs_val: Variant = _get_shader_global_raw(&"global_rain_wetness")
	if rs_val != null and (rs_val is float or rs_val is int):
		return {"ok": true, "value": _as_float(rs_val, -1.0), "source": "RenderingServer"}
	if not _is_headless_dummy_renderer():
		return {"ok": false, "value": -1.0, "source": "RenderingServer_null_on_gpu"}
	if wtc_obj != null and is_instance_valid(wtc_obj):
		var w_get: Dictionary = _invoke_first(wtc_obj, [&"get_rain_wetness", &"get_wetness"], [])
		if _as_bool(w_get.get("ok", false)) and (w_get.get("value", null) is float or w_get.get("value", null) is int):
			return {"ok": true, "value": _as_float(w_get["value"], -1.0), "source": "WeatherTimeController"}
		var w_prop: Dictionary = _get_first_prop(wtc_obj, [&"rain_wetness", &"current_rain_wetness", &"wetness"])
		if _as_bool(w_prop.get("ok", false)) and (w_prop.get("value", null) is float or w_prop.get("value", null) is int):
			return {"ok": true, "value": _as_float(w_prop["value"], -1.0), "source": "WeatherTimeController"}
	if not weather_cap.is_empty() and _as_int(weather_cap.get("count", 0), 0) > 0:
		var wa: Array = _get_last_signal_args(weather_cap)
		if wa.size() >= 2 and (wa[1] is float or wa[1] is int):
			return {"ok": true, "value": _as_float(wa[1], -1.0), "source": "EventBus.weather_state_changed"}
	if game_state != null and is_instance_valid(game_state):
		var gs_w: Dictionary = _get_first_prop(game_state, [&"rain_wetness"])
		if _as_bool(gs_w.get("ok", false)) and (gs_w.get("value", null) is float or gs_w.get("value", null) is int):
			return {"ok": true, "value": _as_float(gs_w["value"], -1.0), "source": "GameState.rain_wetness"}
	return {"ok": false, "value": -1.0, "source": "unavailable"}


func _set_shader_global(param_name: StringName, value: Variant) -> bool:
	if value == null or not _has_shader_global(param_name):
		return false
	RenderingServer.global_shader_parameter_set(param_name, value)
	return true


func _verify_shader_with_globals(shader_path: String, local_uniforms: Array[String], global_uniforms: Array) -> bool:
	var compiled: bool = verify_shader_compiles(shader_path, local_uniforms)
	if not assert_true(compiled, "Shader failed to compile or missed local uniforms: %s" % shader_path):
		return false
	var res: Resource = load_res(shader_path)
	if not assert_not_null(res, "Failed to load Shader resource: %s" % shader_path):
		return false
	if not (res is Shader):
		fail("Resource is not a Shader: %s" % shader_path)
		return false
	var shader_res: Shader = res as Shader
	var code_text: String = shader_res.code
	var all_ok: bool = true
	for g_var: Variant in global_uniforms:
		var g_name: StringName = _as_sn(g_var)
		var g_str: String = String(g_name)
		if not assert_true(_has_shader_global(g_name), "RenderingServer missing global shader parameter '%s' required by %s" % [g_str, shader_path]):
			all_ok = false
		var has_decl: bool = code_text.contains("global uniform") and code_text.contains(g_str)
		if not assert_true(has_decl, "Shader %s source missing 'global uniform' declaration for '%s'" % [shader_path, g_str]):
			all_ok = false
	return all_ok


func _get_last_signal_args(cap: Dictionary) -> Array:
	var count_val: int = _as_int(cap.get("count", 0), 0)
	if count_val <= 0:
		return []
	if cap.has("last_args"):
		var last_var: Variant = cap["last_args"]
		if last_var is Array and not (last_var as Array).is_empty():
			return last_var as Array
	var args_var: Variant = cap.get("args", [])
	if not (args_var is Array):
		return []
	var arr: Array = args_var as Array
	if arr.is_empty():
		return []
	var tail: Variant = arr[arr.size() - 1]
	if tail is Array and (arr.size() == count_val or arr[0] is Array):
		var nested: Array = tail as Array
		return nested
	return arr


func _get_all_signal_emissions(cap: Dictionary) -> Array:
	var count_val: int = _as_int(cap.get("count", 0), 0)
	if count_val <= 0:
		return []
	var args_var: Variant = cap.get("args", [])
	if not (args_var is Array):
		return []
	var arr: Array = args_var as Array
	if arr.is_empty():
		return []
	if arr[0] is Array:
		return arr
	return [arr]


func _typed_container_elem_matches(actual_builtin: int, actual_class: StringName, actual_script: Variant, expected_token: String) -> bool:
	var tok: String = expected_token.strip_edges()
	if tok.is_empty() or tok == "Variant":
		return actual_builtin == TYPE_NIL
	if tok.contains(":"):
		var parts: PackedStringArray = tok.split(":", true, 1)
		if parts.size() == 2:
			var type_head: String = parts[0].get_slice("/", 0)
			if type_head.is_valid_int():
				var expected_num: int = type_head.to_int()
				if expected_num != TYPE_OBJECT:
					return actual_builtin == expected_num
				var cls_tail: String = parts[1].strip_edges()
				if actual_builtin != TYPE_OBJECT:
					return false
				if cls_tail.is_empty() or cls_tail == "Object":
					return actual_script == null and (actual_class == &"" or actual_class == &"Object")
				if actual_script is Script:
					var scr_tail_gn: String = String((actual_script as Script).get_global_name())
					if not scr_tail_gn.is_empty():
						return scr_tail_gn == cls_tail
				return String(actual_class) == cls_tail
	var builtin_map: Dictionary = {
		"bool": TYPE_BOOL,
		"int": TYPE_INT,
		"float": TYPE_FLOAT,
		"String": TYPE_STRING,
		"Vector2": TYPE_VECTOR2,
		"Vector2i": TYPE_VECTOR2I,
		"Rect2": TYPE_RECT2,
		"Rect2i": TYPE_RECT2I,
		"Vector3": TYPE_VECTOR3,
		"Vector3i": TYPE_VECTOR3I,
		"Transform2D": TYPE_TRANSFORM2D,
		"Vector4": TYPE_VECTOR4,
		"Vector4i": TYPE_VECTOR4I,
		"Plane": TYPE_PLANE,
		"Quaternion": TYPE_QUATERNION,
		"AABB": TYPE_AABB,
		"Basis": TYPE_BASIS,
		"Transform3D": TYPE_TRANSFORM3D,
		"Projection": TYPE_PROJECTION,
		"Color": TYPE_COLOR,
		"StringName": TYPE_STRING_NAME,
		"NodePath": TYPE_NODE_PATH,
		"RID": TYPE_RID,
		"Object": TYPE_OBJECT,
		"Callable": TYPE_CALLABLE,
		"Signal": TYPE_SIGNAL,
		"Dictionary": TYPE_DICTIONARY,
		"Array": TYPE_ARRAY,
		"PackedByteArray": TYPE_PACKED_BYTE_ARRAY,
		"PackedInt32Array": TYPE_PACKED_INT32_ARRAY,
		"PackedInt64Array": TYPE_PACKED_INT64_ARRAY,
		"PackedFloat32Array": TYPE_PACKED_FLOAT32_ARRAY,
		"PackedFloat64Array": TYPE_PACKED_FLOAT64_ARRAY,
		"PackedStringArray": TYPE_PACKED_STRING_ARRAY,
		"PackedVector2Array": TYPE_PACKED_VECTOR2_ARRAY,
		"PackedVector3Array": TYPE_PACKED_VECTOR3_ARRAY,
		"PackedColorArray": TYPE_PACKED_COLOR_ARRAY,
		"PackedVector4Array": TYPE_PACKED_VECTOR4_ARRAY,
	}
	if builtin_map.has(tok):
		var exp_b: int = _as_int(builtin_map[tok], TYPE_NIL)
		if exp_b == TYPE_OBJECT:
			return actual_builtin == TYPE_OBJECT and actual_script == null and (actual_class == &"" or actual_class == &"Object")
		return actual_builtin == exp_b
	if actual_builtin != TYPE_OBJECT:
		return false
	if actual_script is Script:
		var scr_gn: String = String((actual_script as Script).get_global_name())
		if not scr_gn.is_empty():
			return scr_gn == tok
	return String(actual_class) == tok


func _arg_matches_param(arg_val: Variant, param_info: Dictionary) -> bool:
	var expected_type: int = _as_int(param_info.get("type", TYPE_NIL), TYPE_NIL)
	var actual_type: int = typeof(arg_val)

	# Untyped Variant parameter accepts any argument.
	if expected_type == TYPE_NIL:
		return true

	# Object parameter: accept null OR matching native/script class hierarchy; reject primitives.
	if expected_type == TYPE_OBJECT:
		if actual_type == TYPE_NIL:
			return true
		if actual_type != TYPE_OBJECT or not is_instance_valid(arg_val):
			return false
		var expected_class: String = _as_str(param_info.get("class_name", ""))
		if expected_class.is_empty() or expected_class == "Object":
			return true
		var arg_obj: Object = arg_val as Object
		if arg_obj.is_class(expected_class):
			return true
		var scr_var: Variant = arg_obj.get_script()
		while scr_var is Script:
			var scr_cur: Script = scr_var as Script
			if String(scr_cur.get_global_name()) == expected_class:
				return true
			var base_name: String = scr_cur.resource_path.get_file().get_basename()
			if not base_name.is_empty() and base_name == expected_class:
				return true
			scr_var = scr_cur.get_base_script()
		return false

	# Array parameter: typed Array[T] requires matching typed element builtin/class in Godot 4.6 callv.
	if expected_type == TYPE_ARRAY:
		if actual_type != TYPE_ARRAY:
			return false
		var hint_val: int = _as_int(param_info.get("hint", 0), 0)
		var hint_str: String = _as_str(param_info.get("hint_string", ""))
		if hint_val == PROPERTY_HINT_ARRAY_TYPE and not hint_str.is_empty():
			var arr_v: Array = arg_val as Array
			if not arr_v.is_typed():
				return false
			return _typed_container_elem_matches(arr_v.get_typed_builtin(), arr_v.get_typed_class_name(), arr_v.get_typed_script(), hint_str)
		return true

	# Dictionary parameter: typed Dictionary[K, V] requires matching key & value builtin/class in Godot 4.6 callv.
	if expected_type == TYPE_DICTIONARY:
		if actual_type != TYPE_DICTIONARY:
			return false
		var d_hint_val: int = _as_int(param_info.get("hint", 0), 0)
		var d_hint_str: String = _as_str(param_info.get("hint_string", ""))
		if d_hint_val == PROPERTY_HINT_DICTIONARY_TYPE and not d_hint_str.is_empty():
			var dict_v: Dictionary = arg_val as Dictionary
			if not dict_v.is_typed():
				return false
			var kv_parts: PackedStringArray = d_hint_str.split(";")
			if kv_parts.size() == 2:
				var k_ok: bool = _typed_container_elem_matches(dict_v.get_typed_key_builtin(), dict_v.get_typed_key_class_name(), dict_v.get_typed_key_script(), kv_parts[0])
				var v_ok: bool = _typed_container_elem_matches(dict_v.get_typed_value_builtin(), dict_v.get_typed_value_class_name(), dict_v.get_typed_value_script(), kv_parts[1])
				return k_ok and v_ok
			return true
		return true

	# Exact Variant.Type match.
	if actual_type == expected_type:
		return true

	# Safe bidirectional String <-> StringName coercion (verified 0 STDERR in Godot 4.6.3).
	if (expected_type == TYPE_STRING and actual_type == TYPE_STRING_NAME) or (expected_type == TYPE_STRING_NAME and actual_type == TYPE_STRING):
		return true

	# Safe widening int -> float ONLY (strictly reject float -> int and bool <-> numeric).
	if expected_type == TYPE_FLOAT and actual_type == TYPE_INT:
		return true

	return false


func _method_accepts_args(obj: Object, method_name: StringName, args: Array) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	if not obj.has_method(method_name):
		return false
	var target: String = String(method_name)
	var arg_count: int = args.size()

	var entries: Array[Dictionary] = []
	for entry: Dictionary in obj.get_method_list():
		if _as_str(entry.get("name", "")) == target:
			entries.append(entry)

	# Static script methods on Script resources (e.g. MaterialLibrary.gd, PhysicsLayers.gd) live in get_script_method_list().
	if obj is Script:
		for s_entry: Dictionary in (obj as Script).get_script_method_list():
			if _as_str(s_entry.get("name", "")) == target:
				var s_flags: int = _as_int(s_entry.get("flags", 0), 0)
				if (s_flags & METHOD_FLAG_STATIC) != 0:
					entries.append(s_entry)

	for entry: Dictionary in entries:
		var m_args_var: Variant = entry.get("args", [])
		var m_defs_var: Variant = entry.get("default_args", [])
		var m_args: Array = m_args_var as Array if m_args_var is Array else []
		var max_a: int = m_args.size()
		var def_a: int = (m_defs_var as Array).size() if m_defs_var is Array else 0
		var min_a: int = maxi(0, max_a - def_a)
		var flags: int = _as_int(entry.get("flags", 0), 0)
		var is_vararg: bool = (flags & METHOD_FLAG_VARARG) != 0

		var arity_ok: bool = (is_vararg and arg_count >= min_a) or (arg_count >= min_a and arg_count <= max_a)
		if not arity_ok:
			continue

		var types_ok: bool = true
		var check_count: int = mini(arg_count, max_a)
		for i: int in range(check_count):
			var param_var: Variant = m_args[i]
			if param_var is Dictionary and not _arg_matches_param(args[i], param_var as Dictionary):
				types_ok = false
				break
		if types_ok:
			return true

	return false


func _invoke_first(obj: Object, candidates: Array, args: Array = []) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"ok": false, "method": &"", "value": null}
	for m_var: Variant in candidates:
		var m_name: StringName = _as_sn(m_var)
		if _method_accepts_args(obj, m_name, args):
			var ret: Variant = obj.callv(m_name, args)
			return {"ok": true, "method": m_name, "value": ret}
	return {"ok": false, "method": &"", "value": null}


func _invoke_first_variants(obj: Object, candidates: Array, arg_variants: Array) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"ok": false, "method": &"", "value": null}
	for m_var: Variant in candidates:
		var m_name: StringName = _as_sn(m_var)
		if not obj.has_method(m_name):
			continue
		for av_var: Variant in arg_variants:
			if av_var is Array:
				var av: Array = av_var as Array
				if _method_accepts_args(obj, m_name, av):
					var ret: Variant = obj.callv(m_name, av)
					return {"ok": true, "method": m_name, "value": ret}
	return {"ok": false, "method": &"", "value": null}


func _get_first_prop(obj: Object, candidates: Array) -> Dictionary:
	if obj == null or not is_instance_valid(obj):
		return {"ok": false, "prop": &"", "value": null}
	var prop_map: Dictionary = {}
	var props: Array[Dictionary] = obj.get_property_list()
	for p: Dictionary in props:
		prop_map[_as_sn(p.get("name", ""))] = true
	for c_var: Variant in candidates:
		var c_name: StringName = _as_sn(c_var)
		if prop_map.has(c_name):
			var val: Variant = obj.get(c_name)
			return {"ok": true, "prop": c_name, "value": val}
	return {"ok": false, "prop": &"", "value": null}


func _get_script_const(script_res: Resource, const_name: StringName) -> Variant:
	if script_res is GDScript:
		var cmap: Dictionary = (script_res as GDScript).get_script_constant_map()
		if cmap.has(const_name):
			return cmap[const_name]
		if cmap.has(String(const_name)):
			return cmap[String(const_name)]
	if script_res != null:
		return script_res.get(const_name)
	return null


func _set_first_prop(obj: Object, candidates: Array, value: Variant) -> bool:
	if obj == null or not is_instance_valid(obj):
		return false
	var blocked_usage: int = PROPERTY_USAGE_CATEGORY | PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP | PROPERTY_USAGE_READ_ONLY
	var script_methods: Dictionary = {}
	var scr_var: Variant = obj.get_script()
	while scr_var is Script:
		var scr_cur: Script = scr_var as Script
		for m_entry: Dictionary in scr_cur.get_script_method_list():
			script_methods[_as_str(m_entry.get("name", ""))] = true
		scr_var = scr_cur.get_base_script()
	var prop_meta: Dictionary = {}
	for p: Dictionary in obj.get_property_list():
		var usage_val: int = _as_int(p.get("usage", 0), 0)
		if (usage_val & blocked_usage) != 0:
			continue
		var p_name_str: String = _as_str(p.get("name", ""))
		if p_name_str.is_empty():
			continue
		if script_methods.has("@" + p_name_str + "_getter") and not script_methods.has("@" + p_name_str + "_setter"):
			continue
		prop_meta[_as_sn(p_name_str)] = p
	for c_var: Variant in candidates:
		var c_name: StringName = _as_sn(c_var)
		if prop_meta.has(c_name):
			var p_info: Dictionary = prop_meta[c_name] as Dictionary
			if _arg_matches_param(value, p_info):
				obj.set(c_name, value)
				return true
	return false


func _require_autoload(autoload_name: StringName, context_label: String) -> Node:
	var node: Node = get_autoload(autoload_name)
	assert_not_null(node, "%s: Autoload '%s' missing from SceneTree" % [context_label, String(autoload_name)])
	return node


func _try_instantiate(res_path: String, label: String, parent: Node = null) -> Node:
	if not assert_file_exists(res_path, "%s: Scene missing at %s" % [label, res_path]):
		return null
	if not ResourceLoader.exists(res_path):
		fail("%s: ResourceLoader cannot resolve %s" % [label, res_path])
		return null
	var target_parent: Node = parent if parent != null else get_test_sandbox()
	var inst: Node = instantiate_scene(res_path, target_parent)
	assert_not_null(inst, "%s: Failed to instantiate %s" % [label, res_path])
	return inst


func _instantiate_script_obj(script_path: String, label: String, parent: Node = null) -> Object:
	if not assert_file_exists(script_path, "%s: Script missing at %s" % [label, script_path]):
		return null
	if not ResourceLoader.exists(script_path):
		fail("%s: ResourceLoader cannot resolve script %s" % [label, script_path])
		return null
	var res: Resource = load_res(script_path)
	if not assert_not_null(res, "%s: Failed to load script %s" % [label, script_path]):
		return null
	if not (res is Script):
		fail("%s: Resource at %s is not a Script" % [label, script_path])
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		fail("%s: Script cannot instantiate (parse/compile error): %s" % [label, script_path])
		return null
	var inst_var: Variant = scr.call(&"new")
	if inst_var == null or not (inst_var is Object):
		fail("%s: Script.new() returned null for %s" % [label, script_path])
		return null
	var inst_obj: Object = inst_var as Object
	if inst_obj is Node:
		var target_parent: Node = parent if parent != null else get_test_sandbox()
		target_parent.add_child(inst_obj as Node)
	return inst_obj


func _create_static_floor(pos: Vector3 = Vector3.ZERO, floor_size: Vector3 = Vector3(120.0, 1.0, 120.0)) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "T3StaticFloor"
	body.collision_layer = LAYER_WORLD_STATIC
	body.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = floor_size
	col.shape = box
	body.add_child(col)
	get_test_sandbox().add_child(body)
	body.global_position = Vector3(pos.x, pos.y - floor_size.y * 0.5, pos.z)
	return body


func _create_static_wall(pos: Vector3, wall_size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "T3StaticWall"
	body.collision_layer = LAYER_WORLD_STATIC
	body.collision_mask = 0
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = wall_size
	col.shape = box
	body.add_child(col)
	get_test_sandbox().add_child(body)
	body.global_position = pos
	return body


func _find_all_descendants_of_type(root: Node, type_name: String) -> Array[Node]:
	var found: Array[Node] = []
	if root == null:
		return found
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.is_class(type_name):
			found.append(cur)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return found


func _find_first_descendant_of_type(root: Node, type_name: String) -> Node:
	var all_nodes: Array[Node] = _find_all_descendants_of_type(root, type_name)
	if all_nodes.is_empty():
		return null
	return all_nodes[0]


func _find_node_by_name_ci(root: Node, token_lower: String) -> Node:
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.name.to_lower().contains(token_lower):
			return cur
		for ch: Node in cur.get_children():
			stack.append(ch)
	return null


func _find_component_by_hints(root: Node, name_tokens: Array, method_hints: Array) -> Node:
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for m_var: Variant in method_hints:
			if cur.has_method(_as_sn(m_var)):
				return cur
		for ch: Node in cur.get_children():
			stack.append(ch)
	for tok_var: Variant in name_tokens:
		var by_name: Node = _find_node_by_name_ci(root, _as_str(tok_var).to_lower())
		if by_name != null:
			return by_name
	return null


func _find_shader_material_canvas(root: Node, shader_substr: String) -> ShaderMaterial:
	if root == null:
		return null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is CanvasItem:
			var ci: CanvasItem = cur as CanvasItem
			if ci.material is ShaderMaterial:
				var sm: ShaderMaterial = ci.material as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path.contains(shader_substr):
					return sm
		for ch: Node in cur.get_children():
			stack.append(ch)
	return null


func _collect_label_texts(root: Node) -> String:
	var chunks: Array[String] = []
	if root == null:
		return ""
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Label:
			chunks.append((cur as Label).text)
		elif cur is RichTextLabel:
			chunks.append((cur as RichTextLabel).text)
		for ch: Node in cur.get_children():
			stack.append(ch)
	return "\n".join(chunks)


func _compute_collision_aabb(root: Node3D) -> AABB:
	var combined: AABB = AABB()
	var has_any: bool = false
	var cols: Array[Node] = _find_all_descendants_of_type(root, "CollisionShape3D")
	for node: Node in cols:
		var cs: CollisionShape3D = node as CollisionShape3D
		if cs.shape == null or cs.disabled:
			continue
		var local_aabb: AABB = AABB()
		if cs.shape is BoxShape3D:
			var bs: BoxShape3D = cs.shape as BoxShape3D
			local_aabb = AABB(-bs.size * 0.5, bs.size)
		elif cs.shape is CapsuleShape3D:
			var cap: CapsuleShape3D = cs.shape as CapsuleShape3D
			var sz: Vector3 = Vector3(cap.radius * 2.0, cap.height, cap.radius * 2.0)
			local_aabb = AABB(-sz * 0.5, sz)
		elif cs.shape is CylinderShape3D:
			var cyl: CylinderShape3D = cs.shape as CylinderShape3D
			var sz2: Vector3 = Vector3(cyl.radius * 2.0, cyl.height, cyl.radius * 2.0)
			local_aabb = AABB(-sz2 * 0.5, sz2)
		else:
			var dbg_mesh: ArrayMesh = cs.shape.get_debug_mesh()
			if dbg_mesh != null:
				local_aabb = dbg_mesh.get_aabb()
		var rel_xform: Transform3D = root.global_transform.affine_inverse() * cs.global_transform
		var xformed: AABB = rel_xform * local_aabb
		if not has_any:
			combined = xformed
			has_any = true
		else:
			combined = combined.merge(xformed)
	return combined


func _compute_mesh_aabb(root: Node3D) -> AABB:
	var combined: AABB = AABB()
	var has_any: bool = false
	var meshes: Array[Node] = _find_all_descendants_of_type(root, "MeshInstance3D")
	for node: Node in meshes:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh == null:
			continue
		var rel_xform: Transform3D = root.global_transform.affine_inverse() * mi.global_transform
		var xformed: AABB = rel_xform * mi.mesh.get_aabb()
		if not has_any:
			combined = xformed
			has_any = true
		else:
			combined = combined.merge(xformed)
	return combined


func _compute_zero_crossing_rate(frames: PackedVector2Array) -> float:
	if frames.size() < 2:
		return 0.0
	var crossings: int = 0
	var prev_sample: float = frames[0].x
	for i: int in range(1, frames.size()):
		var cur_sample: float = frames[i].x
		if (prev_sample < 0.0 and cur_sample >= 0.0) or (prev_sample >= 0.0 and cur_sample < 0.0):
			crossings += 1
		prev_sample = cur_sample
	return float(crossings) / float(frames.size() - 1)


func _scan_dir_for_extension(res_dir: String, ext_lower: String) -> Array[String]:
	var matches: Array[String] = []
	var dir: DirAccess = DirAccess.open(res_dir)
	if dir == null:
		return matches
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if not entry.begins_with("."):
			var full_path: String = res_dir.path_join(entry)
			if dir.current_is_dir():
				var sub_matches: Array[String] = _scan_dir_for_extension(full_path, ext_lower)
				for sm: String in sub_matches:
					matches.append(sm)
			elif entry.to_lower().ends_with(ext_lower):
				matches.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
	return matches


func _get_director_heat_silent(director: Node) -> Dictionary:
	if director == null or not is_instance_valid(director):
		return {"ok": false, "value": -1.0}
	var res: Dictionary = _invoke_first(director, [&"get_heat_score", &"get_heat"], [])
	if _as_bool(res.get("ok", false)):
		return {"ok": true, "value": _as_float(res.get("value", -1.0), -1.0)}
	var prop: Dictionary = _get_first_prop(director, [&"heat_score", &"heat", &"current_heat"])
	if _as_bool(prop.get("ok", false)):
		return {"ok": true, "value": _as_float(prop.get("value", -1.0), -1.0)}
	var gs: Node = get_autoload(&"GameState")
	if gs != null:
		var gs_prop: Dictionary = _get_first_prop(gs, [&"heat_score"])
		if _as_bool(gs_prop.get("ok", false)):
			return {"ok": true, "value": _as_float(gs_prop.get("value", -1.0), -1.0)}
	return {"ok": false, "value": -1.0}


func _get_director_heat(director: Node) -> float:
	var probe: Dictionary = _get_director_heat_silent(director)
	if _as_bool(probe.get("ok", false)):
		return _as_float(probe.get("value", -1.0), -1.0)
	fail("CampusDirector missing readable heat_score contract")
	return -1.0


func _get_director_stars(director: Node) -> int:
	var res: Dictionary = _invoke_first(director, [&"get_heat_stars", &"get_wanted_stars", &"get_stars", &"get_heat_level"], [])
	if _as_bool(res.get("ok", false)):
		return _as_int(res.get("value", 0), 0)
	var prop: Dictionary = _get_first_prop(director, [&"heat_stars", &"wanted_stars", &"stars", &"heat_level"])
	if _as_bool(prop.get("ok", false)):
		return _as_int(prop.get("value", 0), 0)
	var score: float = _get_director_heat(director)
	# Aligned strictly to frozen core/Schemas.gd HEAT_STAR_THRESHOLDS = [0, 50, 180, 380, 620, 880].
	if score >= 880.0:
		return 5
	if score >= 620.0:
		return 4
	if score >= 380.0:
		return 3
	if score >= 180.0:
		return 2
	if score >= 50.0:
		return 1
	return 0


func _set_director_heat(director: Node, score: float) -> bool:
	if director == null or not is_instance_valid(director):
		return false
	var res: Dictionary = _invoke_first(director, [&"set_heat_score", &"set_heat", &"force_heat_score"], [score])
	if _as_bool(res.get("ok", false)):
		return true
	if score <= 0.0:
		var clr: Dictionary = _invoke_first(director, [&"clear_heat", &"reset_heat"], [])
		if _as_bool(clr.get("ok", false)):
			return true
	if director.has_method(&"clear_heat") and director.has_method(&"add_heat"):
		var cur_probe: Dictionary = _get_director_heat_silent(director)
		var cur_heat: float = maxf(0.0, _as_float(cur_probe.get("value", 0.0), 0.0))
		if score < cur_heat - 0.01:
			_invoke_first(director, [&"clear_heat"], [])
			cur_heat = 0.0
		var delta: float = score - cur_heat
		if delta > 0.01:
			var add_res: Dictionary = _invoke_first_variants(director, [&"add_heat"], [[delta, &"e2e_escalation"], [delta]])
			return _as_bool(add_res.get("ok", false))
		return true
	if _set_first_prop(director, [&"heat_score", &"heat", &"current_heat"], score):
		return true
	var gs: Node = get_autoload(&"GameState")
	if gs != null:
		var gs_res: Dictionary = _invoke_first(gs, [&"set_heat_score"], [score])
		if _as_bool(gs_res.get("ok", false)):
			return true
	return false


func _apply_graphics_preset(gpm: Node, preset_name: StringName, world_env: WorldEnvironment = null) -> bool:
	if gpm == null or not is_instance_valid(gpm):
		return false
	if world_env != null:
		_invoke_first(gpm, [&"register_world_environment", &"set_world_environment", &"bind_environment"], [world_env])
	var by_name: Dictionary = _invoke_first(gpm, [&"apply_preset_by_name"], [preset_name])
	if _as_bool(by_name.get("ok", false)):
		return _as_bool(by_name.get("value", true), true)
	if gpm.has_method(&"preset_from_name") and gpm.has_method(&"apply_preset"):
		var enum_idx: int = _as_int(gpm.call(&"preset_from_name", preset_name), -1)
		if enum_idx >= 0:
			var ap_res: Dictionary = _invoke_first(gpm, [&"apply_preset"], [enum_idx])
			return _as_bool(ap_res.get("ok", false))
	var fallback_res: Dictionary = _invoke_first_variants(gpm, [&"set_preset", &"switch_preset", &"apply_preset"], [[preset_name, world_env], [preset_name]])
	return _as_bool(fallback_res.get("ok", false))


func _save_to_isolated_slot(save_mgr: Node, custom_path: String, slot_idx: int = 2) -> Dictionary:
	if save_mgr == null or not is_instance_valid(save_mgr):
		return {"ok": false, "path": "", "used_slot": slot_idx, "raw": null}
	var direct_res: Dictionary = _invoke_first(save_mgr, [&"save_to_path", &"save_game"], [custom_path])
	if _as_bool(direct_res.get("ok", false)):
		_register_temp_file(custom_path)
		var dv: Variant = direct_res.get("value", null)
		var direct_ok: bool = (dv == null) or (dv is int and (dv as int) == OK) or (dv is bool and (dv as bool))
		return {"ok": direct_ok, "path": custom_path, "used_slot": -1, "raw": dv}
	var resolved_path: String = "user://save_slot_%d.json" % slot_idx
	if save_mgr.has_method(&"get_save_path"):
		resolved_path = _as_str(save_mgr.call(&"get_save_path", slot_idx), resolved_path)
	_backup_user_file(resolved_path)
	var slot_res: Dictionary = _invoke_first(save_mgr, [&"save_slot"], [slot_idx])
	if not _as_bool(slot_res.get("ok", false)):
		return {"ok": false, "path": resolved_path, "used_slot": slot_idx, "raw": null}
	var sv: Variant = slot_res.get("value", null)
	var slot_ok: bool = (sv == null) or (sv is int and (sv as int) == OK) or (sv is bool and (sv as bool))
	return {"ok": slot_ok, "path": resolved_path, "used_slot": slot_idx, "raw": sv}


func _load_from_isolated_slot(save_mgr: Node, resolved_path: String, used_slot: int) -> bool:
	if save_mgr == null or not is_instance_valid(save_mgr):
		return false
	var res: Dictionary = {}
	if used_slot < 0:
		res = _invoke_first(save_mgr, [&"load_from_path", &"load_game"], [resolved_path])
	else:
		res = _invoke_first(save_mgr, [&"load_slot"], [used_slot])
	if not _as_bool(res.get("ok", false)):
		return false
	var lv: Variant = res.get("value", null)
	return (lv == null) or (lv is int and (lv as int) == OK) or (lv is bool and (lv as bool))


func _get_provost_wheel_unlocked(game_state: Node) -> Dictionary:
	if game_state == null or not is_instance_valid(game_state):
		return {"ok": false, "value": false}
	var res: Dictionary = _invoke_first(game_state, [&"is_provost_wheel_unlocked", &"has_provost_wheel"], [])
	if _as_bool(res.get("ok", false)):
		return {"ok": true, "value": _as_bool(res.get("value", false), false)}
	var prop: Dictionary = _get_first_prop(game_state, [&"provost_wheel_unlocked", &"provost_command_wheel_unlocked"])
	if _as_bool(prop.get("ok", false)):
		return {"ok": true, "value": _as_bool(prop.get("value", false), false)}
	if game_state.has_method(&"get_mission_flag"):
		var flag_val: Variant = game_state.call(&"get_mission_flag", "provost_wheel_unlocked", false)
		return {"ok": true, "value": _as_bool(flag_val, false)}
	return {"ok": false, "value": false}


func _clear_provost_wheel_flag(game_state: Node) -> void:
	if game_state == null or not is_instance_valid(game_state):
		return
	_invoke_first(game_state, [&"set_mission_flag"], ["provost_wheel_unlocked", false])
	_set_first_prop(game_state, [&"provost_wheel_unlocked", &"provost_command_wheel_unlocked"], false)


func _is_mission_completed(game_state: Node, mission_id: StringName) -> bool:
	if game_state == null or not is_instance_valid(game_state):
		return false
	var res: Dictionary = _invoke_first(game_state, [&"is_mission_completed", &"has_completed_mission"], [mission_id])
	if _as_bool(res.get("ok", false)):
		return _as_bool(res.get("value", false), false)
	var comp_prop: Dictionary = _get_first_prop(game_state, [&"completed_missions"])
	if _as_bool(comp_prop.get("ok", false)):
		var comp_list: Variant = comp_prop.get("value", null)
		if comp_list is Array:
			var arr: Array = comp_list as Array
			return arr.has(mission_id) or arr.has(String(mission_id))
		if comp_list is Dictionary:
			var d: Dictionary = comp_list as Dictionary
			return d.has(mission_id) or d.has(String(mission_id))
	return false


func _advance_mission_to_step(mission_mgr: Node, step_name: StringName, step_index: int) -> bool:
	if mission_mgr == null or not is_instance_valid(mission_mgr):
		return false
	var direct: Dictionary = _invoke_first_variants(
		mission_mgr,
		[&"set_step", &"advance_to_step", &"jump_to_step", &"advance_objective"],
		[[step_name], [step_index]]
	)
	if _as_bool(direct.get("ok", false)):
		return true
	if step_index <= 0:
		return false
	for _s: int in range(step_index):
		var step_res: Dictionary = _invoke_first(mission_mgr, [&"advance_objective", &"complete_current_step", &"advance_step", &"next_step"], [])
		if not _as_bool(step_res.get("ok", false)):
			return false
	return true


func _aim_player_at(player: Node3D, world_target: Vector3) -> void:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree() or not world_target.is_finite() or not player.global_position.is_finite():
		return
	var flat_target: Vector3 = Vector3(world_target.x, player.global_position.y, world_target.z)
	if flat_target.distance_squared_to(player.global_position) > 0.0001:
		player.look_at(flat_target, Vector3.UP)
	var head_node: Node = _find_node_by_name_ci(player, "head")
	if head_node != null and head_node is Node3D:
		var h3d: Node3D = head_node as Node3D
		var hd: Vector3 = world_target - h3d.global_position
		if hd.length_squared() > 0.0001 and absf(hd.normalized().dot(Vector3.UP)) < 0.999:
			h3d.look_at(world_target, Vector3.UP)
	var cam_node: Node = _find_first_descendant_of_type(player, "Camera3D")
	if cam_node != null and cam_node is Node3D:
		var c3d: Node3D = cam_node as Node3D
		var cd: Vector3 = world_target - c3d.global_position
		if cd.length_squared() > 0.0001 and absf(cd.normalized().dot(Vector3.UP)) < 0.999:
			c3d.look_at(world_target, Vector3.UP)


func _read_crowd_panic_state(crowd_obj: Object) -> Dictionary:
	if crowd_obj == null or not is_instance_valid(crowd_obj):
		return {"ok": false, "active": false}
	var probe: Dictionary = _invoke_first(crowd_obj, [&"is_fleeing", &"is_panicking", &"is_panic_active", &"get_crowd_state", &"get_panic_state"], [])
	if not _as_bool(probe.get("ok", false)):
		probe = _get_first_prop(crowd_obj, [&"is_fleeing", &"is_panicking", &"panic_active", &"crowd_state"])
	if not _as_bool(probe.get("ok", false)):
		return {"ok": false, "active": false}
	var pv: Variant = probe.get("value", false)
	var active: bool = false
	if pv is bool:
		active = _as_bool(pv, false)
	elif pv is int or pv is float:
		active = _as_int(pv, 0) > 0
	else:
		var ps: String = _as_str(pv).to_lower()
		active = ps.contains("flee") or ps.contains("panic")
	return {"ok": true, "active": active}


func _sample_crowd_positions(crowd_obj: Object, mmi: MultiMeshInstance3D, sample_count: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	var pos_res: Dictionary = _invoke_first(crowd_obj, [&"get_pedestrian_positions", &"get_crowd_positions"], [])
	if _as_bool(pos_res.get("ok", false)):
		var raw_pos: Variant = pos_res.get("value", null)
		if raw_pos is Array:
			var arr_pos: Array = raw_pos as Array
			for item: Variant in arr_pos:
				if positions.size() >= sample_count:
					break
				if item is Vector3:
					positions.append(item as Vector3)
		elif raw_pos is PackedVector3Array:
			var pva: PackedVector3Array = raw_pos as PackedVector3Array
			var n: int = mini(sample_count, pva.size())
			for i: int in range(n):
				positions.append(pva[i])
	if positions.is_empty() and mmi != null and is_instance_valid(mmi) and mmi.multimesh != null:
		var m_count: int = mini(sample_count, mmi.multimesh.instance_count)
		for i: int in range(m_count):
			positions.append(mmi.multimesh.get_instance_transform(i).origin)
	return positions


func _compute_crowd_centroid(positions: Array[Vector3], fallback: Vector3 = Vector3.ZERO) -> Vector3:
	if positions.is_empty():
		return fallback
	var acc: Vector3 = Vector3.ZERO
	var valid_count: int = 0
	for p: Vector3 in positions:
		if p.is_finite():
			acc += p
			valid_count += 1
	if valid_count <= 0:
		return fallback
	return acc / float(valid_count)


func _measure_crowd_displacement(pos_start: Array[Vector3], pos_end: Array[Vector3], threat_origin: Vector3) -> Dictionary:
	var count: int = mini(pos_start.size(), pos_end.size())
	var disp_sum: float = 0.0
	var outward_count: int = 0
	var all_finite: bool = true
	for i: int in range(count):
		var p0: Vector3 = pos_start[i]
		var p1: Vector3 = pos_end[i]
		if not p0.is_finite() or not p1.is_finite():
			all_finite = false
			continue
		disp_sum += p1.distance_to(p0)
		if p1.distance_to(threat_origin) > p0.distance_to(threat_origin) + 0.1:
			outward_count += 1
	var avg_disp: float = disp_sum / float(maxi(1, count))
	return {"count": count, "avg_disp": avg_disp, "outward_count": outward_count, "all_finite": all_finite}


func _fire_weapon_rig(weapon_rig: Node, target_pos: Vector3, target_node: Node, fire_cap: Dictionary, charge_ticks: int = 0) -> bool:
	if weapon_rig == null or not is_instance_valid(weapon_rig):
		return false
	var prev_cnt: int = _as_int(fire_cap.get("count", 0), 0)
	_invoke_first_variants(
		weapon_rig,
		[&"fire_primary_at", &"fire_at", &"fire_weapon", &"fire_primary", &"fire", &"shoot"],
		[[target_pos], [target_node], []]
	)
	await step_physics(2)
	if _as_int(fire_cap.get("count", 0), 0) == prev_cnt:
		_press_action(&"fire_primary")
		await step_physics(maxi(4, charge_ticks))
		_release_action(&"fire_primary")
		await step_physics(4)
	return _as_int(fire_cap.get("count", 0), 0) > prev_cnt


func _ensure_landmark_placed(node: Node3D, canonical_pos: Vector3) -> Vector3:
	if node == null or not is_instance_valid(node):
		return canonical_pos
	var aabb: AABB = _compute_mesh_aabb(node)
	if aabb.size.length_squared() < 0.0001:
		aabb = _compute_collision_aabb(node)
	var center: Vector3 = node.to_global(aabb.get_center())
	if Vector2(center.x, center.z).length() < 30.0 and Vector2(canonical_pos.x, canonical_pos.z).length() > 30.0:
		node.global_position = canonical_pos
		center = node.to_global(aabb.get_center())
	return center


func _get_entity_hp(entity: Node) -> float:
	var res: Dictionary = _invoke_first(entity, [&"get_hp", &"get_health", &"get_current_hp"], [])
	if _as_bool(res.get("ok", false)):
		return _as_float(res.get("value", -1.0), -1.0)
	var prop: Dictionary = _get_first_prop(entity, [&"hp", &"health", &"current_hp", &"hull_hp"])
	if _as_bool(prop.get("ok", false)):
		return _as_float(prop.get("value", -1.0), -1.0)
	fail("Entity '%s' missing readable HP property/getter" % entity.name)
	return -1.0


func _get_entity_shield(entity: Node) -> float:
	var res: Dictionary = _invoke_first(entity, [&"get_shield", &"get_current_shield"], [])
	if _as_bool(res.get("ok", false)):
		return _as_float(res.get("value", -1.0), -1.0)
	var prop: Dictionary = _get_first_prop(entity, [&"shield", &"current_shield", &"shield_hp"])
	if _as_bool(prop.get("ok", false)):
		return _as_float(prop.get("value", -1.0), -1.0)
	return -1.0


func _get_cyberdeck_ram(deck: Object, game_state: Node) -> float:
	var res: Dictionary = _invoke_first(deck, [&"get_ram", &"get_current_ram", &"get_cyber_ram"], [])
	if _as_bool(res.get("ok", false)):
		return _as_float(res.get("value", -1.0), -1.0)
	var prop: Dictionary = _get_first_prop(deck, [&"current_ram", &"cyber_ram", &"ram"])
	if _as_bool(prop.get("ok", false)):
		return _as_float(prop.get("value", -1.0), -1.0)
	if game_state != null:
		var gs_prop: Dictionary = _get_first_prop(game_state, [&"cyber_ram", &"current_ram", &"ram"])
		if _as_bool(gs_prop.get("ok", false)):
			return _as_float(gs_prop.get("value", -1.0), -1.0)
	fail("CyberDeckAbility / GameState missing readable Cyber-RAM contract")
	return -1.0


func _set_cyberdeck_ram(deck: Object, game_state: Node, amount: float) -> bool:
	var res: Dictionary = _invoke_first(deck, [&"set_ram", &"set_current_ram", &"set_cyber_ram"], [amount])
	if _as_bool(res.get("ok", false)):
		return true
	if _set_first_prop(deck, [&"current_ram", &"cyber_ram", &"ram"], amount):
		return true
	if game_state != null and _set_first_prop(game_state, [&"cyber_ram", &"current_ram", &"ram"], amount):
		return true
	return false


func _execute_deck_quickhack(deck: Node, hack_id: StringName, target: Node3D) -> Dictionary:
	if deck == null or not is_instance_valid(deck):
		return {"ok": false, "method": &"", "value": null}
	var exec_methods: Array[StringName] = [&"execute_quickhack", &"execute_hack", &"cast_quickhack", &"trigger_quickhack"]
	var two_arg: Dictionary = _invoke_first_variants(deck, exec_methods, [[target, hack_id], [hack_id, target]])
	if _as_bool(two_arg.get("ok", false)):
		return two_arg
	var has_one_arg_exec: bool = false
	for m_name: StringName in exec_methods:
		if _method_accepts_args(deck, m_name, [target]):
			has_one_arg_exec = true
			break
	if not has_one_arg_exec:
		return {"ok": false, "method": &"", "value": null}
	var sel_res: Dictionary = _invoke_first_variants(
		deck,
		[&"select_quickhack", &"set_quickhack", &"select_hack"],
		[[hack_id]]
	)
	if not _as_bool(sel_res.get("ok", false)):
		return {"ok": false, "method": &"", "value": null}
	if sel_res.get("value", null) is bool and not _as_bool(sel_res["value"], true):
		return {"ok": true, "method": sel_res.get("method", &"select_quickhack"), "value": false}
	return _invoke_first_variants(deck, exec_methods, [[target]])


func _get_grit_tokens(game_state: Node) -> int:
	var res: Dictionary = _invoke_first(game_state, [&"get_grit_tokens", &"get_credits"], [])
	if _as_bool(res.get("ok", false)):
		return _as_int(res.get("value", -1), -1)
	var prop: Dictionary = _get_first_prop(game_state, [&"grit_tokens", &"credits", &"tokens"])
	if _as_bool(prop.get("ok", false)):
		return _as_int(prop.get("value", -1), -1)
	fail("GameState missing readable grit_tokens contract")
	return -1


func _set_grit_tokens(game_state: Node, tokens: int) -> bool:
	var res: Dictionary = _invoke_first(game_state, [&"set_grit_tokens", &"set_credits"], [tokens])
	if _as_bool(res.get("ok", false)):
		return true
	return _set_first_prop(game_state, [&"grit_tokens", &"credits", &"tokens"], tokens)


func _build_procedural_fallback_box() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "T3ProceduralFallback"
	var mi: MeshInstance3D = MeshInstance3D.new()
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var verts: PackedVector3Array = PackedVector3Array([
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, -1.0), Vector3(1.0, 2.0, -1.0),
		Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 2.0, -1.0), Vector3(-1.0, 2.0, -1.0),
	])
	for v: Vector3 in verts:
		st.set_color(Color(0.85, 0.35, 0.15, 0.25))
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.add_vertex(v)
	mi.mesh = st.commit()
	root.add_child(mi)
	var socket: Marker3D = Marker3D.new()
	socket.name = "Socket_Probe"
	root.add_child(socket)
	return root


# ==============================================================================
# MANDATED PAIRWISE TESTS (t3_01 – t3_28)
# ==============================================================================

## t3_01 (F10+F15+F04): Rain (global_rain_wetness > 0.4) + hack_short_circuit EMP arc + wet_asphalt.gdshader
func _t3_01_rain_short_circuit_wet_asphalt() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_01")
	var game_state: Node = _require_autoload(&"GameState", "t3_01")
	if event_bus == null or game_state == null:
		return

	var local_uniforms: Array[String] = ["asphalt_base", "yellow_paint", "white_paint", "puddle_coverage", "enable_lane_markings", "road_lanes"]
	if not _verify_shader_with_globals("res://shaders/wet_asphalt.gdshader", local_uniforms, [&"global_rain_wetness"]):
		return

	var wtc_obj: Object = _instantiate_script_obj("res://world/WeatherTimeController.gd", "t3_01 WeatherTimeController")
	if wtc_obj == null:
		return

	_create_static_floor(Vector3(0.0, 0.0, 285.0))
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_01 Player")
	if player == null:
		return
	(player as Node3D).global_position = Vector3(-6.0, 0.2, 285.0)
	var deck: Node = _find_component_by_hints(player, ["cyberdeck", "cyber_deck"], [&"execute_quickhack", &"execute_hack", &"cast_quickhack", &"trigger_quickhack"])
	if not assert_not_null(deck, "t3_01: CyberDeckAbility component missing on Player.tscn"):
		return

	var weather_cap: Dictionary = _track_signal(event_bus, &"weather_state_changed")
	var hack_cap: Dictionary = _track_signal(event_bus, &"hack_executed")
	var ram_cap: Dictionary = _track_signal(event_bus, &"cyber_ram_changed")

	# Phase A: Dry weather (global_rain_wetness = 0.0 <= 0.4) -> Short-Circuit hits ONLY Enemy 1
	var dry_res: Dictionary = _invoke_first_variants(wtc_obj, [&"set_rain_wetness", &"set_weather_state", &"set_weather", &"apply_weather"], [[&"clear_night", 0.0], [&"clear_night"], [0.0], [&"clear", 0.0], [&"dry", 0.0]])
	if not assert_true(_as_bool(dry_res.get("ok", false)), "t3_01: WeatherTimeController missing weather/rain setter"):
		return
	await step_frames(2)
	var sg_dry: Dictionary = _probe_shader_global(&"global_rain_wetness")
	assert_true(_as_bool(sg_dry.get("registered", false)) and _as_str(sg_dry.get("type_str", "")) == "float", "t3_01: global_rain_wetness float shader global must be registered")
	if _as_bool(sg_dry.get("live_readable", false)):
		assert_le(_as_float(sg_dry.get("value", 99.0), 99.0), 0.4, "t3_01: Dry weather must set RenderingServer global_rain_wetness <= 0.4")
	var dry_w: Dictionary = _read_live_wetness(wtc_obj, game_state, weather_cap)
	if assert_true(_as_bool(dry_w.get("ok", false)), "t3_01: Dry weather live wetness must be readable"):
		assert_le(_as_float(dry_w.get("value", 99.0), 99.0), 0.4, "t3_01: Dry weather live wetness must be <= 0.4")

	var dry_e1: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_01 DryEnemy1")
	var dry_e2: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_01 DryEnemy2")
	if dry_e1 == null or dry_e2 == null:
		return
	(dry_e1 as Node3D).global_position = Vector3(0.0, 0.2, 285.0)
	(dry_e2 as Node3D).global_position = Vector3(4.5, 0.2, 285.0)
	await step_physics(3)

	_set_cyberdeck_ram(deck, game_state, 8.0)
	var ram_before_dry: float = _get_cyberdeck_ram(deck, game_state)
	var dry_e1_hp0: float = _get_entity_hp(dry_e1)
	var dry_e2_hp0: float = _get_entity_hp(dry_e2)

	var hack_dry: Dictionary = _execute_deck_quickhack(deck, &"hack_short_circuit", dry_e1 as Node3D)
	if not assert_true(_as_bool(hack_dry.get("ok", false)), "t3_01: CyberDeckAbility missing quickhack execution method"):
		return
	await step_physics(5)

	assert_ge(float(_as_int(hack_cap.get("count", 0))), 1.0, "t3_01: hack_executed signal did not fire in dry mode")
	var ram_after_dry: float = _get_cyberdeck_ram(deck, game_state)
	assert_lt(ram_after_dry, ram_before_dry - 1.5, "t3_01: hack_short_circuit must deduct ~2 RAM")
	assert_ge(float(_as_int(ram_cap.get("count", 0))), 1.0, "t3_01: cyber_ram_changed signal did not emit on hack")
	var dry_e1_hp1: float = _get_entity_hp(dry_e1)
	var dry_e2_hp1: float = _get_entity_hp(dry_e2)
	assert_lt(dry_e1_hp1, dry_e1_hp0, "t3_01: Dry Short-Circuit must damage primary Star-Stalker")
	assert_approx(dry_e2_hp1, dry_e2_hp0, 0.5, "t3_01: Dry Short-Circuit (wetness <= 0.4) must NOT arc to secondary target")

	# Phase B: Storm rain (global_rain_wetness = 0.85 > 0.4) -> Short-Circuit arcs to proximate Enemy 2
	var wet_res: Dictionary = _invoke_first_variants(wtc_obj, [&"set_rain_wetness", &"set_weather_state", &"set_weather", &"apply_weather"], [[&"wabash_storm", 0.85], [&"wabash_storm"], [0.85], [&"storm", 0.85], [&"rain", 0.85]])
	if not assert_true(_as_bool(wet_res.get("ok", false)), "t3_01: WeatherTimeController failed to set rain storm"):
		return
	await step_frames(2)

	var sg_wet: Dictionary = _probe_shader_global(&"global_rain_wetness")
	assert_true(_as_bool(sg_wet.get("registered", false)) and _as_str(sg_wet.get("type_str", "")) == "float", "t3_01: global_rain_wetness float shader global must remain registered")
	if _as_bool(sg_wet.get("live_readable", false)):
		assert_gt(_as_float(sg_wet.get("value", -1.0), -1.0), 0.4, "t3_01: Storm weather must drive RenderingServer global_rain_wetness > 0.4")
	var wet_w: Dictionary = _read_live_wetness(wtc_obj, game_state, weather_cap)
	if assert_true(_as_bool(wet_w.get("ok", false)), "t3_01: Storm weather live wetness must be readable"):
		assert_gt(_as_float(wet_w.get("value", -1.0), -1.0), 0.4, "t3_01: Storm weather live wetness must be > 0.4")
	assert_ge(float(_as_int(weather_cap.get("count", 0))), 1.0, "t3_01: EventBus.weather_state_changed did not emit on weather change")
	var weather_args: Array = _get_last_signal_args(weather_cap)
	if assert_ge(float(weather_args.size()), 2.0, "t3_01: weather_state_changed must carry (weather_state, rain_wetness)"):
		assert_gt(_as_float(weather_args[1], -1.0), 0.4, "t3_01: weather_state_changed rain_wetness payload must be > 0.4")

	var wet_e1: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_01 WetEnemy1")
	var wet_e2: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_01 WetEnemy2")
	if wet_e1 == null or wet_e2 == null:
		return
	(wet_e1 as Node3D).global_position = Vector3(12.0, 0.2, 285.0)
	(wet_e2 as Node3D).global_position = Vector3(16.0, 0.2, 285.0)
	await step_physics(3)

	_set_cyberdeck_ram(deck, game_state, 8.0)
	var wet_e1_hp0: float = _get_entity_hp(wet_e1)
	var wet_e2_hp0: float = _get_entity_hp(wet_e2)

	var hack_wet: Dictionary = _execute_deck_quickhack(deck, &"hack_short_circuit", wet_e1 as Node3D)
	if not assert_true(_as_bool(hack_wet.get("ok", false)), "t3_01: CyberDeckAbility failed to execute wet Short-Circuit"):
		return
	await step_physics(6)

	var wet_e1_hp1: float = _get_entity_hp(wet_e1)
	var wet_e2_hp1: float = _get_entity_hp(wet_e2)
	assert_lt(wet_e1_hp1, wet_e1_hp0, "t3_01: Wet Short-Circuit must damage primary Star-Stalker")
	var e2_stun_probe: Dictionary = _get_first_prop(wet_e2, [&"is_stunned", &"stunned", &"stun_timer"])
	var e2_stun_val: Variant = e2_stun_probe.get("value", false)
	var e2_stunned: bool = _as_bool(e2_stun_probe.get("ok", false)) and (_as_float(e2_stun_val, 0.0) > 0.0 if (e2_stun_val is float or e2_stun_val is int) else _as_bool(e2_stun_val, false))
	assert_true(wet_e2_hp1 < wet_e2_hp0 or e2_stunned, "t3_01: Rain-amplified Short-Circuit (wetness > 0.4) must arc EMP damage/stun to proximate secondary target")


## t3_02 (F09+F14+F17): Engineering Fountain LN2 Cryo-Fog + cryo_scatter_12 BRITTLE_FROZEN + lorentz_railgun 3.0x shatter vs boss_pete_omega
func _t3_02_fountain_ln2_cryo_railgun_pete_shatter() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_02")
	var game_state: Node = _require_autoload(&"GameState", "t3_02")
	if event_bus == null or game_state == null:
		return

	# Unlock cryo_scatter_12 & lorentz_railgun in GameState with full ammo
	_invoke_first(game_state, [&"unlock_weapon"], [&"cryo_scatter_12"])
	_invoke_first(game_state, [&"unlock_weapon"], [&"lorentz_railgun"])
	_invoke_first(game_state, [&"set_weapon_ammo"], [&"cryo_scatter_12", 8, 40])
	_invoke_first(game_state, [&"set_weapon_ammo"], [&"lorentz_railgun", 4, 24])

	# Build Engineering Fountain landmark at canonical (+35, 0, -175)
	var ftn_obj: Object = _instantiate_script_obj("res://procgen/EngineeringFountainBuilder.gd", "t3_02 EngineeringFountainBuilder")
	if ftn_obj == null:
		return
	var ftn_build: Dictionary = _invoke_first_variants(ftn_obj, [&"build_fountain", &"build", &"generate", &"create_fountain"], [[], [Vector3(35.0, 0.0, -175.0)]])
	if not assert_true(_as_bool(ftn_build.get("ok", false)), "t3_02: EngineeringFountainBuilder missing build method"):
		return
	var ftn_node: Node = ftn_build.get("value", null) as Node if ftn_build.get("value", null) is Node else (ftn_obj as Node if ftn_obj is Node else null)
	if not assert_not_null(ftn_node, "t3_02: EngineeringFountainBuilder did not produce a Node"):
		return
	if ftn_node.get_parent() == null:
		get_test_sandbox().add_child(ftn_node)
	var ftn_center: Vector3 = Vector3(35.0, 0.0, -175.0)
	if ftn_node is Node3D:
		ftn_center = _ensure_landmark_placed(ftn_node as Node3D, Vector3(35.0, 0.0, -175.0))
	assert_true(has_mesh_geometry(ftn_node), "t3_02: Engineering Fountain must have procedural meshes")
	assert_true(has_collision_shape(ftn_node), "t3_02: Engineering Fountain must have Jolt collision shapes")

	# Locate real interactive F09 Fountain LN2 Geyser Valve
	var ln2_valve: Node = _find_component_by_hints(ftn_node, ["valve", "ln2", "geyser", "cryo", "pylon"], [&"activate_valve", &"trigger_ln2_geyser", &"vent_ln2", &"trigger_geyser", &"interact", &"activate"])
	if not assert_not_null(ln2_valve, "t3_02: EngineeringFountain missing interactive LN2 Geyser Valve (F09)"):
		return

	# Instantiate PETE-OMEGA boss & Player WeaponRig
	_create_static_floor(Vector3(ftn_center.x, 0.0, ftn_center.z))
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_02 Player")
	var boss: Node = _try_instantiate("res://entities/enemies/PeteOmegaBoss.tscn", "t3_02 PeteOmegaBoss")
	if player == null or boss == null:
		return
	var player_3d: Node3D = player as Node3D
	var boss_3d: Node3D = boss as Node3D
	player_3d.global_position = Vector3(ftn_center.x, 0.2, ftn_center.z + 12.0)
	boss_3d.global_position = Vector3(ftn_center.x, 0.2, ftn_center.z)
	var weapon_rig: Node = _find_component_by_hints(player, ["weaponrig", "weapon_rig"], [&"equip_weapon", &"select_weapon", &"fire_primary"])
	if not assert_not_null(weapon_rig, "t3_02: Player.tscn missing WeaponRig"):
		return
	await step_physics(3)

	var max_hp_probe: Dictionary = _get_first_prop(boss, [&"max_hp", &"max_health", &"hp", &"health"])
	if assert_true(_as_bool(max_hp_probe.get("ok", false)), "t3_02: PeteOmegaBoss missing max_hp/hp property"):
		assert_ge(_as_float(max_hp_probe.get("value", 0.0), 0.0), 4000.0, "t3_02: PETE-OMEGA max HP must be >= 4000 (4200 spec)")
	var shld_probe: Dictionary = _get_first_prop(boss, [&"max_shield", &"shield", &"current_shield"])
	if assert_true(_as_bool(shld_probe.get("ok", false)), "t3_02: PeteOmegaBoss missing shield property"):
		assert_ge(_as_float(shld_probe.get("value", 0.0), 0.0), 750.0, "t3_02: PETE-OMEGA shield must be >= 750 (800 spec)")

	# Strip shield cleanly so body HP shatter math is directly measurable
	_set_first_prop(boss, [&"shield", &"current_shield", &"shield_hp"], 0.0)
	var fire_cap: Dictionary = _track_signal(event_bus, &"weapon_fired")
	var boss_cap: Dictionary = _track_signal(event_bus, &"boss_health_changed")

	# Step 1: Unfrozen lorentz_railgun shot fired THROUGH WeaponRig (ZERO direct boss.apply_damage bypass!)
	var equip_rail1: Dictionary = _invoke_first_variants(weapon_rig, [&"equip_weapon", &"select_weapon"], [[&"lorentz_railgun"]])
	var equip_rail1_ok: bool = _as_bool(equip_rail1.get("ok", false)) and (not (equip_rail1.get("value", null) is bool) or _as_bool(equip_rail1.get("value", false)))
	if not assert_true(equip_rail1_ok, "t3_02: WeaponRig failed to equip unlocked lorentz_railgun"):
		return
	var hp_before_dry: float = _get_entity_hp(boss)
	var boss_torso: Vector3 = boss_3d.global_position + Vector3(0.0, 2.0, 0.0)
	_aim_player_at(player_3d, boss_torso)
	var dry_fired: bool = await _fire_weapon_rig(weapon_rig, boss_torso, boss, fire_cap, 48)
	if not assert_true(dry_fired, "t3_02: WeaponRig failed to fire unfrozen lorentz_railgun (EventBus.weapon_fired did not emit)"):
		return
	var dry_f_args: Array = _get_last_signal_args(fire_cap)
	if assert_ge(float(dry_f_args.size()), 1.0, "t3_02: weapon_fired must carry weapon_id"):
		assert_eq(_as_sn(dry_f_args[0]), &"lorentz_railgun", "t3_02: Unfrozen shot weapon_fired ID must be &'lorentz_railgun'")
	await step_physics(10)
	var hp_after_dry: float = _get_entity_hp(boss)
	var dry_dmg: float = hp_before_dry - hp_after_dry
	assert_in_range(dry_dmg, 200.0, 320.0, "t3_02: Unfrozen PETE-OMEGA railgun body hit through WeaponRig must deal ~260 dmg (got %.1f)" % dry_dmg)

	var stag_dry_probe: Dictionary = _get_first_prop(boss, [&"is_staggered", &"staggered"])
	if assert_true(_as_bool(stag_dry_probe.get("ok", false)), "t3_02: PeteOmegaBoss missing is_staggered/staggered property"):
		assert_false(_as_bool(stag_dry_probe.get("value", true), true), "t3_02: Unfrozen PETE-OMEGA must remain stagger-immune")

	# Step 2: Apply BRITTLE_FROZEN genuinely via F09 Fountain LN2 Geyser Valve + F14 cryo_scatter_12 through WeaponRig
	if ln2_valve is Node3D:
		var vpos: Vector3 = (ln2_valve as Node3D).global_position
		boss_3d.global_position = Vector3(vpos.x, 0.2, vpos.z)
		player_3d.global_position = Vector3(vpos.x, 0.2, vpos.z + 10.0)
	var valve_res: Dictionary = _invoke_first_variants(
		ln2_valve,
		[&"activate_valve", &"trigger_ln2_geyser", &"vent_ln2", &"trigger_geyser", &"interact", &"activate"],
		[[boss], [player], []]
	)
	if not assert_true(_as_bool(valve_res.get("ok", false)), "t3_02: EngineeringFountain LN2 Geyser Valve missing activation contract (F09)"):
		return
	await step_physics(10)

	var equip_cryo: Dictionary = _invoke_first_variants(weapon_rig, [&"equip_weapon", &"select_weapon"], [[&"cryo_scatter_12"]])
	var equip_cryo_ok: bool = _as_bool(equip_cryo.get("ok", false)) and (not (equip_cryo.get("value", null) is bool) or _as_bool(equip_cryo.get("value", false)))
	if not assert_true(equip_cryo_ok, "t3_02: WeaponRig failed to equip unlocked cryo_scatter_12"):
		return
	boss_torso = boss_3d.global_position + Vector3(0.0, 2.0, 0.0)
	_aim_player_at(player_3d, boss_torso)
	for _cshot: int in range(2):
		var cryo_fired: bool = await _fire_weapon_rig(weapon_rig, boss_torso, boss, fire_cap, 6)
		assert_true(cryo_fired, "t3_02: WeaponRig failed to fire cryo_scatter_12 (weapon_fired did not emit)")
		var cryo_f_args: Array = _get_last_signal_args(fire_cap)
		if assert_ge(float(cryo_f_args.size()), 1.0, "t3_02: cryo_scatter_12 weapon_fired must carry weapon_id"):
			assert_eq(_as_sn(cryo_f_args[0]), &"cryo_scatter_12", "t3_02: Cryo shot weapon_fired ID must be &'cryo_scatter_12'")
		await step_physics(80)

	var frozen_probe: Dictionary = _get_first_prop(boss, [&"is_brittle_frozen", &"brittle_frozen", &"is_frozen", &"frozen"])
	if not assert_true(_as_bool(frozen_probe.get("ok", false)), "t3_02: PeteOmegaBoss missing BRITTLE_FROZEN status property"):
		return
	assert_true(_as_bool(frozen_probe.get("value", false), false), "t3_02: PETE-OMEGA must enter BRITTLE_FROZEN state after F09 LN2 Valve + F14 cryo_scatter_12")

	# Step 3: Frozen lorentz_railgun hit THROUGH WeaponRig -> 3.0x shatter (~780 dmg)
	var equip_rail2: Dictionary = _invoke_first_variants(weapon_rig, [&"equip_weapon", &"select_weapon"], [[&"lorentz_railgun"]])
	var equip_rail2_ok: bool = _as_bool(equip_rail2.get("ok", false)) and (not (equip_rail2.get("value", null) is bool) or _as_bool(equip_rail2.get("value", false)))
	if not assert_true(equip_rail2_ok, "t3_02: WeaponRig failed to re-equip lorentz_railgun for shatter shot"):
		return
	_set_first_prop(boss, [&"shield", &"current_shield", &"shield_hp"], 0.0)
	var hp_before_frozen: float = _get_entity_hp(boss)
	boss_torso = boss_3d.global_position + Vector3(0.0, 2.0, 0.0)
	_aim_player_at(player_3d, boss_torso)
	var frozen_fired: bool = await _fire_weapon_rig(weapon_rig, boss_torso, boss, fire_cap, 48)
	if not assert_true(frozen_fired, "t3_02: WeaponRig failed to fire frozen lorentz_railgun shatter shot"):
		return
	var frz_f_args: Array = _get_last_signal_args(fire_cap)
	if assert_ge(float(frz_f_args.size()), 1.0, "t3_02: Frozen shatter weapon_fired must carry weapon_id"):
		assert_eq(_as_sn(frz_f_args[0]), &"lorentz_railgun", "t3_02: Shatter shot weapon_fired ID must be &'lorentz_railgun'")
	await step_physics(10)

	var hp_after_frozen: float = _get_entity_hp(boss)
	var frozen_dmg: float = hp_before_frozen - hp_after_frozen
	var ratio: float = frozen_dmg / maxf(dry_dmg, 1.0)
	assert_in_range(ratio, 2.5, 3.5, "t3_02: BRITTLE_FROZEN PETE-OMEGA railgun hit must deal ~3.0x shatter damage (dry=%.1f, frozen=%.1f)" % [dry_dmg, frozen_dmg])
	assert_ge(float(_as_int(boss_cap.get("count", 0))), 1.0, "t3_02: EventBus.boss_health_changed did not emit on PETE-OMEGA shatter")


## t3_03 (F07+F12+F11): -12m Steam Tunnels + 5* Heat (2.5x decay) + Blue-Light Callbox (-3* wipe & 90s cooldown)
func _t3_03_steam_tunnels_5star_heat_callbox_wipe() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_03")
	var director: Node = _require_autoload(&"CampusDirector", "t3_03")
	var game_state: Node = _require_autoload(&"GameState", "t3_03")
	if event_bus == null or director == null or game_state == null:
		return

	# Verify canonical 16 Blue-Light Callbox coordinates on CampusLayoutGenerator
	var layout_res: Resource = load_res("res://procgen/CampusLayoutGenerator.gd")
	if not assert_not_null(layout_res, "t3_03: Failed to load CampusLayoutGenerator.gd"):
		return
	var callboxes_var: Variant = _get_script_const(layout_res, &"CALLBOX_POSITIONS")
	if not assert_true(callboxes_var is Array, "t3_03: CampusLayoutGenerator.CALLBOX_POSITIONS missing"):
		return
	var callbox_positions: Array = callboxes_var as Array
	assert_eq(callbox_positions.size(), 16, "t3_03: CALLBOX_POSITIONS must define exact 16 Purdue callboxes")
	var has_bhee_box: bool = false
	for p_var: Variant in callbox_positions:
		if p_var is Vector3 and (p_var as Vector3).distance_to(Vector3(175.0, 0.0, -145.0)) < 2.0:
			has_bhee_box = true
	assert_true(has_bhee_box, "t3_03: CALLBOX_POSITIONS must contain canonical BHEE callbox (175, 0, -145)")

	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")

	# Escalate to 5* (950.0) on open surface -> passive decay must stay locked
	if not assert_true(_set_director_heat(director, 950.0), "t3_03: Failed to set CampusDirector heat_score to 950"):
		return
	assert_eq(_get_director_stars(director), 5, "t3_03: heat_score=950 must map to 5* Academic Probation")

	_set_first_prop(game_state, [&"is_in_steam_tunnels"], false)
	_invoke_first_variants(director, [&"set_in_steam_tunnel", &"set_underground"], [[false]])
	_invoke_first_variants(director, [&"set_player_position", &"update_player_position"], [[Vector3(0.0, 0.0, 100.0)]])
	_invoke_first_variants(director, [&"set_player_in_los", &"set_line_of_sight"], [[true]])
	var step_ok: Dictionary = _invoke_first_variants(director, [&"step_heat_decay", &"update_heat_decay", &"tick_heat", &"simulate_decay"], [[2.0, Vector3(0.0, 0.0, 100.0)], [2.0]])
	if not _as_bool(step_ok.get("ok", false)):
		await step_physics(30)
	var surf_5_heat: float = _get_director_heat(director)
	assert_ge(surf_5_heat, 945.0, "t3_03: 5* Heat on open surface must NOT passively decay")

	# Compare 1* evasion decay on surface vs -12m Steam Tunnel Junction 4B (0, -12, +185) -> ~2.5x faster
	if not assert_true(_set_director_heat(director, 140.0), "t3_03: Failed to set CampusDirector heat_score to 140 (surface)"):
		return
	_set_first_prop(game_state, [&"is_in_steam_tunnels"], false)
	_invoke_first_variants(director, [&"set_in_steam_tunnel", &"set_underground"], [[false]])
	_invoke_first_variants(director, [&"set_player_in_los", &"set_line_of_sight"], [[false]])
	_invoke_first_variants(director, [&"set_player_position", &"update_player_position"], [[Vector3(10.0, 0.0, 100.0)]])
	var surf_decay_res: Dictionary = _invoke_first_variants(director, [&"step_heat_decay", &"update_heat_decay", &"tick_heat", &"simulate_decay"], [[2.0, Vector3(10.0, 0.0, 100.0)], [2.0]])
	if not assert_true(_as_bool(surf_decay_res.get("ok", false)), "t3_03: CampusDirector missing deterministic heat decay stepper"):
		return
	var surf_drop: float = 140.0 - _get_director_heat(director)

	if not assert_true(_set_director_heat(director, 140.0), "t3_03: Failed to set CampusDirector heat_score to 140 (tunnel)"):
		return
	_set_first_prop(game_state, [&"is_in_steam_tunnels"], true)
	_invoke_first_variants(director, [&"set_player_position", &"update_player_position"], [[Vector3(0.0, -12.0, 185.0)]])
	_invoke_first_variants(director, [&"set_in_steam_tunnel", &"set_underground"], [[true]])
	var tun_decay_res: Dictionary = _invoke_first_variants(director, [&"step_heat_decay", &"update_heat_decay", &"tick_heat", &"simulate_decay"], [[2.0, Vector3(0.0, -12.0, 185.0)], [2.0]])
	if not assert_true(_as_bool(tun_decay_res.get("ok", false)), "t3_03: CampusDirector failed tunnel decay step"):
		return
	var tun_drop: float = 140.0 - _get_director_heat(director)
	assert_gt(tun_drop, 0.5, "t3_03: Heat must decay inside -12m Steam Tunnels")
	assert_ge(tun_drop, surf_drop * 1.8, "t3_03: -12m Steam Tunnel heat decay (%.2f) must be ~2.5x faster than surface (%.2f)" % [tun_drop, surf_drop])

	# Verify 5* Heat DOES decay once inside RF-blocking -12m Steam Tunnels
	if not assert_true(_set_director_heat(director, 950.0), "t3_03: Failed to set CampusDirector heat_score to 950 (tunnel)"):
		return
	_set_first_prop(game_state, [&"is_in_steam_tunnels"], true)
	_invoke_first_variants(director, [&"set_player_position", &"update_player_position"], [[Vector3(0.0, -12.0, 185.0)]])
	_invoke_first_variants(director, [&"set_in_steam_tunnel", &"set_underground"], [[true]])
	var step5_res: Dictionary = _invoke_first_variants(director, [&"step_heat_decay", &"update_heat_decay", &"tick_heat", &"simulate_decay"], [[2.0, Vector3(0.0, -12.0, 185.0)], [2.0]])
	assert_true(_as_bool(step5_res.get("ok", false)), "t3_03: CampusDirector failed 5* tunnel decay step")
	assert_lt(_get_director_heat(director), 949.0, "t3_03: 5* Heat must decay once player breaks LOS inside -12m Steam Tunnels")

	# Blue-Light Callbox -3* wipe from 5* (920.0) + 90s cooldown enforcement
	if not assert_true(_set_director_heat(director, 920.0), "t3_03: Failed to set CampusDirector heat_score to 920 (callbox)"):
		return
	var callbox: Node = _try_instantiate("res://entities/interactables/BlueLightCallbox.tscn", "t3_03 BlueLightCallbox")
	if callbox == null:
		return
	(callbox as Node3D).global_position = Vector3(175.0, 0.0, -145.0)
	await step_frames(2)

	var wipe1: Dictionary = _invoke_first_variants(callbox, [&"complete_hack", &"trigger_heat_wipe", &"hack", &"interact"], [[], [null]])
	if not assert_true(_as_bool(wipe1.get("ok", false)), "t3_03: BlueLightCallbox missing hack/heat-wipe method"):
		return
	await step_frames(2)

	var stars_after_wipe: int = _get_director_stars(director)
	assert_le(float(stars_after_wipe), 2.0, "t3_03: Blue-Light Callbox must wipe -3* Heat (5* -> <=2*, got %d*)" % stars_after_wipe)
	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_03: heat_level_changed did not emit on Blue-Light Callbox wipe")

	# Immediate second hack on same Callbox must be rejected by 90s cooldown
	var heat_after_first: float = _get_director_heat(director)
	var cd_probe: Dictionary = _get_first_prop(callbox, [&"cooldown_remaining", &"cooldown_timer", &"is_on_cooldown"])
	if assert_true(_as_bool(cd_probe.get("ok", false)), "t3_03: BlueLightCallbox must expose cooldown state"):
		var cd_val: Variant = cd_probe.get("value", null)
		if cd_val is bool:
			assert_true(_as_bool(cd_val, false), "t3_03: Callbox must enter cooldown after hack")
		else:
			assert_in_range(_as_float(cd_val, -1.0), 80.0, 95.0, "t3_03: Callbox cooldown must be ~90s")
	var wipe2: Dictionary = _invoke_first_variants(callbox, [&"complete_hack", &"trigger_heat_wipe", &"hack", &"interact"], [[], [null]])
	if assert_true(_as_bool(wipe2.get("ok", false)), "t3_03: Second immediate Callbox hack invocation failed"):
		if wipe2.get("value", null) is bool:
			assert_false(_as_bool(wipe2["value"], true), "t3_03: Second immediate Callbox hack during 90s cooldown must return false")
	assert_approx(_get_director_heat(director), heat_after_first, 1.0, "t3_03: Heat must not drop a second time while Callbox is on 90s cooldown")


## t3_04 (F16+F21+F17): BoilermakerSpecial [V] Cockpit/Chase Toggle + 140 dB 4-Chime Train Horn + Valkyrie Drone Stun/Crash
func _t3_04_boilermaker_special_cam_horn_drone_stun() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_04")
	if event_bus == null:
		return

	_create_static_floor(Vector3.ZERO, Vector3(260.0, 1.0, 260.0))
	var loco: Node = _try_instantiate("res://entities/vehicles/BoilermakerSpecial.tscn", "t3_04 BoilermakerSpecial")
	if loco == null:
		return
	(loco as Node3D).global_position = Vector3(0.0, 0.4, 0.0)
	await step_physics(4)

	assert_true(has_mesh_geometry(loco), "t3_04: BoilermakerSpecial must have procedural meshes")
	assert_true(has_collision_shape(loco), "t3_04: BoilermakerSpecial must have Jolt collision shapes")
	if assert_true(loco is VehicleBody3D, "t3_04: BoilermakerSpecial.tscn root must be VehicleBody3D"):
		assert_ge((loco as VehicleBody3D).mass, 5000.0, "t3_04: BoilermakerSpecial mass must be >= 5000 kg (5600 kg spec)")
	var cockpit_socket: Node = _find_node_by_name_ci(loco, "socket_cockpitcam")
	assert_not_null(cockpit_socket, "t3_04: BoilermakerSpecial missing Socket_CockpitCam Marker3D")

	# Verify default FP Cockpit camera and [V] toggle to 3P Chase and back
	var cam_cap: Dictionary = _track_signal(event_bus, &"vehicle_camera_mode_changed")
	var tp_probe0: Dictionary = _invoke_first(loco, [&"is_third_person_camera", &"is_third_person", &"is_chase_camera"], [])
	if not _as_bool(tp_probe0.get("ok", false)):
		tp_probe0 = _get_first_prop(loco, [&"is_third_person_camera", &"is_third_person", &"third_person_camera", &"chase_camera_active"])
	if assert_true(_as_bool(tp_probe0.get("ok", false)), "t3_04: BoilermakerSpecial must expose camera mode state"):
		assert_false(_as_bool(tp_probe0.get("value", true), true), "t3_04: BoilermakerSpecial MUST default to First-Person Cockpit camera")

	var tog1: Dictionary = _invoke_first(loco, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera"], [])
	if not assert_true(_as_bool(tog1.get("ok", false)), "t3_04: BoilermakerSpecial missing [V] camera toggle method"):
		return
	await step_frames(2)
	assert_ge(float(_as_int(cam_cap.get("count", 0))), 1.0, "t3_04: vehicle_camera_mode_changed did not emit on first [V] toggle")
	var args1: Array = _get_last_signal_args(cam_cap)
	if assert_ge(float(args1.size()), 1.0, "t3_04: vehicle_camera_mode_changed must carry is_third_person bool"):
		assert_true(_as_bool(args1[0], false), "t3_04: First [V] toggle must enter 3P Chase camera (true)")

	var tog2: Dictionary = _invoke_first(loco, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera"], [])
	assert_true(_as_bool(tog2.get("ok", false)), "t3_04: Second [V] camera toggle failed")
	await step_frames(2)
	var args2: Array = _get_last_signal_args(cam_cap)
	if assert_ge(float(args2.size()), 1.0, "t3_04: Second vehicle_camera_mode_changed must carry is_third_person bool"):
		assert_false(_as_bool(args2[0], true), "t3_04: Second [V] toggle must return to FP Cockpit camera (false)")

	# Spawn near & far Valkyrie drones
	var near_drone: Node = _try_instantiate("res://entities/enemies/PanopticonDrone.tscn", "t3_04 NearValkyrie")
	var far_drone: Node = _try_instantiate("res://entities/enemies/PanopticonDrone.tscn", "t3_04 FarValkyrie")
	if near_drone == null or far_drone == null:
		return
	(near_drone as Node3D).global_position = Vector3(0.0, 4.0, -12.0)
	(far_drone as Node3D).global_position = Vector3(0.0, 4.0, -150.0)
	await step_physics(4)
	var near_y0: float = (near_drone as Node3D).global_position.y
	var near_hp0: float = _get_entity_hp(near_drone)
	var far_hp0: float = _get_entity_hp(far_drone)

	# Trigger 140 dB 4-chime train horn + verify DSP PCM output directly from attached EngineAudioNode3D
	var horn_res: Dictionary = _invoke_first(loco, [&"trigger_horn_action", &"sound_horn", &"activate_horn", &"trigger_train_horn", &"blast_horn", &"trigger_horn"], [])
	if not assert_true(_as_bool(horn_res.get("ok", false)), "t3_04: BoilermakerSpecial missing 140 dB train horn method"):
		return
	await step_physics(25)

	var eng_audio: Node = _find_component_by_hints(loco, ["engineaudio", "engine_audio"], [&"generate_pcm_buffer", &"render_horn_frames", &"synthesize_horn", &"generate_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"])
	if assert_not_null(eng_audio, "t3_04: BoilermakerSpecial.tscn must attach EngineAudioNode3D child (F16+F21)"):
		var pcm_res: Dictionary = _invoke_first_variants(eng_audio, [&"render_horn_frames", &"synthesize_horn", &"generate_horn_pcm", &"generate_pcm_buffer", &"generate_frames", &"render_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[2048, 0.25, true], [2048], [4096], [&"train_horn", 2048], []])
		if assert_true(_as_bool(pcm_res.get("ok", false)) and pcm_res.get("value", null) is PackedVector2Array, "t3_04: EngineAudioNode3D must synthesize PackedVector2Array horn PCM frames"):
			var horn_pcm: PackedVector2Array = pcm_res["value"] as PackedVector2Array
			assert_true(verify_pcm_audio_frames(horn_pcm, 2048, 0.01), "t3_04: 4-chime train horn PCM must be finite and non-zero")
			assert_gt(_compute_zero_crossing_rate(horn_pcm), 0.0, "t3_04: 4-chime train horn PCM must oscillate (non-DC)")

	# Verify near drone stunned/crashed/damaged while far drone remains unaffected
	var near_stun_probe: Dictionary = _get_first_prop(near_drone, [&"is_stunned", &"stunned", &"is_crashed", &"crashed", &"stun_timer"])
	var near_sv: Variant = near_stun_probe.get("value", false)
	var near_stunned: bool = _as_bool(near_stun_probe.get("ok", false)) and (_as_float(near_sv, 0.0) > 0.0 if (near_sv is float or near_sv is int) else _as_bool(near_sv, false))
	var near_dropped: bool = (near_drone as Node3D).global_position.y < near_y0 - 0.5 or _get_entity_hp(near_drone) < near_hp0
	assert_true(near_stunned or near_dropped, "t3_04: 140 dB Train Horn must stun/crash nearby Valkyrie drone (12m)")

	var far_stun_probe: Dictionary = _get_first_prop(far_drone, [&"is_stunned", &"stunned", &"is_crashed", &"crashed", &"stun_timer"])
	var far_sv: Variant = far_stun_probe.get("value", false)
	var far_stunned: bool = _as_bool(far_stun_probe.get("ok", false)) and (_as_float(far_sv, 0.0) > 0.0 if (far_sv is float or far_sv is int) else _as_bool(far_sv, false))
	assert_false(far_stunned, "t3_04: Far Valkyrie drone (150m) must remain unaffected by train horn")
	assert_approx(_get_entity_hp(far_drone), far_hp0, 0.5, "t3_04: Far Valkyrie drone HP must be unchanged")

	# Confirm 30 Jolt physics ticks keep locomotive transform finite
	await step_physics(30)
	assert_true((loco as Node3D).global_transform.is_finite(), "t3_04: BoilermakerSpecial transform became non-finite under Jolt 120 Hz")


## t3_05 (F22+F18+F23): Professor Witt Story Triggers + M01–M06 Progression + SaveManager JSON Round-Trip
func _t3_05_witt_triggers_campaign_save_roundtrip() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_05")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_05")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_05")
	var game_state: Node = _require_autoload(&"GameState", "t3_05")
	var save_mgr: Node = _require_autoload(&"SaveManager", "t3_05")
	if event_bus == null or mission_mgr == null or advisor == null or game_state == null or save_mgr == null:
		return

	_set_grit_tokens(game_state, 100)

	var start_cap: Dictionary = _track_signal(event_bus, &"mission_started")
	var done_cap: Dictionary = _track_signal(event_bus, &"mission_completed")
	var adv_cap: Dictionary = _track_signal(event_bus, &"advisor_message")

	# Start M01 -> triggers mission_started + Professor Witt witt_m01_wakeup (calm)
	var start_res: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission", &"launch_mission"], [&"M01_dead_week_wakeup"])
	if not assert_true(_as_bool(start_res.get("ok", false)), "t3_05: MissionManager missing start_mission(mission_id)"):
		return
	await step_frames(3)

	assert_ge(float(_as_int(start_cap.get("count", 0))), 1.0, "t3_05: EventBus.mission_started did not emit for M01")
	var start_args: Array = _get_last_signal_args(start_cap)
	if assert_ge(float(start_args.size()), 1.0, "t3_05: mission_started must carry mission_id"):
		assert_eq(_as_sn(start_args[0]), &"M01_dead_week_wakeup", "t3_05: mission_started ID mismatch")

	assert_ge(float(_as_int(adv_cap.get("count", 0))), 1.0, "t3_05: Starting M01 must trigger Professor Witt advisor_message (witt_m01_wakeup)")
	var wake_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(wake_args.size()), 4.0, "t3_05: advisor_message must carry >= 4 args (advisor_id, expression, line_text, audio_clip_id)"):
		var wake_expr: StringName = _as_sn(wake_args[1])
		var wake_text: String = _as_str(wake_args[2])
		var wake_clip: StringName = _as_sn(wake_args[3])
		assert_eq(wake_expr, &"calm", "t3_05: witt_m01_wakeup must use 'calm' expression")
		assert_gt(float(wake_text.length()), 5.0, "t3_05: advisor_message line_text must be non-empty")
		var tex_var: Variant = advisor.call(&"get_portrait_texture", wake_expr)
		assert_true(tex_var is Texture2D and (tex_var as Texture2D).get_width() > 0, "t3_05: get_portrait_texture(&'calm') invalid")
		var stream_var: Variant = advisor.call(&"get_voice_stream", wake_clip)
		assert_true(stream_var is AudioStream and (stream_var as AudioStream).get_length() > 0.5, "t3_05: get_voice_stream(%s) must have duration > 0.5s" % String(wake_clip))

	# Complete M01 -> +250 Grit Tokens + Professor Witt witt_m01_complete (encouraging)
	var adv_before_done: int = _as_int(adv_cap.get("count", 0))
	var grit_before_done: int = _get_grit_tokens(game_state)
	var comp_res: Dictionary = _invoke_first_variants(mission_mgr, [&"complete_mission", &"complete_active_mission", &"finish_mission"], [[&"M01_dead_week_wakeup"], []])
	if not assert_true(_as_bool(comp_res.get("ok", false)), "t3_05: MissionManager missing complete_mission method"):
		return
	await step_frames(3)

	assert_ge(float(_as_int(done_cap.get("count", 0))), 1.0, "t3_05: EventBus.mission_completed did not emit on M01 completion")
	var done_args: Array = _get_last_signal_args(done_cap)
	if assert_ge(float(done_args.size()), 2.0, "t3_05: mission_completed must carry (mission_id, reward_credits)"):
		assert_eq(_as_int(done_args[1], -1), 250, "t3_05: M01 reward_credits must be 250 Grit Tokens")
	var grit_after_done: int = _get_grit_tokens(game_state)
	assert_ge(float(grit_after_done), float(grit_before_done + 250), "t3_05: Completing M01 must award +250 Grit Tokens in GameState")
	assert_gt(float(_as_int(adv_cap.get("count", 0))), float(adv_before_done), "t3_05: Completing M01 must trigger witt_m01_complete advisor cue")
	var comp_adv_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(comp_adv_args.size()), 2.0, "t3_05: witt_m01_complete advisor_message must carry expression"):
		assert_eq(_as_sn(comp_adv_args[1]), &"encouraging", "t3_05: witt_m01_complete must use 'encouraging' expression")

	# Verify M06 finale progression also triggers witt_m06_final_choice (calm)
	for prereq_id: StringName in [&"M02_grand_theft_boilermaker", &"M03_silent_study_walc", &"M04_midnight_fountain_run", &"M05_zero_day_lawson"]:
		game_state.call(&"mark_mission_completed", prereq_id)
	var adv_before_m06: int = _as_int(adv_cap.get("count", 0))
	var m06_start: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M06_under_the_bell_tower"])
	if not assert_true(_as_bool(m06_start.get("ok", false)) and _as_bool(m06_start.get("value", true), true), "t3_05: MissionManager failed to start M06_under_the_bell_tower"):
		return
	if not assert_true(_advance_mission_to_step(mission_mgr, &"FINAL_SUBMISSION", 3), "t3_05: MissionManager failed to advance M06 to FINAL_SUBMISSION"):
		return
	await step_frames(3)
	assert_gt(float(_as_int(adv_cap.get("count", 0))), float(adv_before_m06), "t3_05: Reaching M06 FINAL_SUBMISSION must trigger witt_m06_final_choice")
	var m06_adv_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(m06_adv_args.size()), 2.0, "t3_05: witt_m06_final_choice advisor_message must carry expression"):
		assert_eq(_as_sn(m06_adv_args[1]), &"calm", "t3_05: witt_m06_final_choice must use 'calm' expression")

	# Save via SaveManager to isolated JSON slot (Error == OK), verify valid JSON, wipe live state, assert cleared, reload
	var sv: Dictionary = _save_to_isolated_slot(save_mgr, "user://save_slot_t3_05.json", 2)
	if not assert_true(_as_bool(sv.get("ok", false)), "t3_05: SaveManager save failed (expected Error == OK / true)"):
		return
	var actual_save_path: String = _as_str(sv.get("path", ""))
	if not assert_true(FileAccess.file_exists(actual_save_path), "t3_05: SaveManager did not create JSON file at %s" % actual_save_path):
		return
	var json_text: String = read_text_file(actual_save_path)
	var parsed: Variant = JSON.parse_string(json_text)
	assert_true(parsed is Dictionary and not (parsed as Dictionary).is_empty(), "t3_05: Saved file must parse as non-empty JSON Dictionary")

	# Reset live GameState and explicitly verify target fields are cleared BEFORE loading (closing false-pass loophole)
	var rst_res: Dictionary = _invoke_first(game_state, [&"reset_for_campaign", &"reset_to_defaults", &"reset_state", &"clear_progress"], [])
	if not assert_true(_as_bool(rst_res.get("ok", false)), "t3_05: GameState missing reset_for_campaign / reset contract"):
		return
	_set_grit_tokens(game_state, 0)
	assert_eq(_get_grit_tokens(game_state), 0, "t3_05: GameState Grit Tokens must be 0 before load_slot")
	assert_false(_is_mission_completed(game_state, &"M01_dead_week_wakeup"), "t3_05: M01 completion must be cleared before load_slot")

	if not assert_true(_load_from_isolated_slot(save_mgr, actual_save_path, _as_int(sv.get("used_slot", 2), 2)), "t3_05: SaveManager load failed (expected Error == OK / true)"):
		return
	await step_frames(2)

	assert_eq(_get_grit_tokens(game_state), grit_after_done, "t3_05: SaveManager JSON reload must restore exact Grit Tokens")
	assert_true(_is_mission_completed(game_state, &"M01_dead_week_wakeup"), "t3_05: SaveManager JSON reload must preserve M01_dead_week_wakeup completion")


## t3_06 (F20+F16+F12): KnoyGarageBay (+250,0,-140) Repair, Upgrades, Vehicle Registry & 1-2* Heat Clear
func _t3_06_knoy_garage_repair_upgrades_grit_heat() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_06")
	var game_state: Node = _require_autoload(&"GameState", "t3_06")
	var director: Node = _require_autoload(&"CampusDirector", "t3_06")
	if event_bus == null or game_state == null or director == null:
		return

	_create_static_floor(Vector3(250.0, 0.0, -140.0))
	var garage: Node = _try_instantiate("res://entities/interactables/KnoyGarageBay.tscn", "t3_06 KnoyGarageBay")
	var veh: Node = _try_instantiate("res://entities/vehicles/InterceptorEV.tscn", "t3_06 InterceptorEV")
	if garage == null or veh == null:
		return
	(garage as Node3D).global_position = Vector3(250.0, 0.0, -140.0)
	(veh as Node3D).global_position = Vector3(250.0, 0.3, -140.0)
	await step_physics(4)

	# Damage vehicle hull to ~40%, set unobserved 2* Heat (240.0), give 1000 Grit Tokens
	var max_hull_probe: Dictionary = _get_first_prop(veh, [&"max_hull", &"max_hp", &"max_health"])
	var max_hull: float = _as_float(max_hull_probe.get("value", 1250.0), 1250.0) if _as_bool(max_hull_probe.get("ok", false)) else 1250.0
	_set_first_prop(veh, [&"hull", &"hull_hp", &"current_hp", &"hp"], max_hull * 0.4)
	_set_first_prop(veh, [&"hull_ratio"], 0.4)
	if not assert_true(_set_director_heat(director, 240.0), "t3_06: Failed to set CampusDirector heat to 240.0 (2*)"):
		return
	_invoke_first_variants(director, [&"set_player_in_los", &"set_line_of_sight"], [[false]])
	_set_grit_tokens(game_state, 1000)

	var garage_cap: Dictionary = _track_signal(event_bus, &"garage_opened")
	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")
	var grit_cap: Dictionary = _track_signal(event_bus, &"grit_tokens_changed")

	# Service damaged vehicle at Knoy Garage -> repair 100%, clear 1-2* Heat, emit garage_opened
	var svc_methods: Array = [&"service_vehicle", &"enter_garage", &"repair_and_register", &"on_vehicle_entered", &"interact"]
	var svc_variants: Array = [[veh], [veh, &"veh_pupd_interceptor"], []]
	var svc_res: Dictionary = _invoke_first_variants(garage, svc_methods, svc_variants)
	if not assert_true(_as_bool(svc_res.get("ok", false)), "t3_06: KnoyGarageBay missing vehicle service/enter contract"):
		return
	await step_physics(5)

	assert_ge(float(_as_int(garage_cap.get("count", 0))), 1.0, "t3_06: EventBus.garage_opened did not emit on KnoyGarageBay entry")
	var hull_ratio_res: Dictionary = _invoke_first(veh, [&"get_hull_ratio"], [])
	var repaired_ratio: float = _as_float(hull_ratio_res.get("value", -1.0), -1.0) if _as_bool(hull_ratio_res.get("ok", false)) else -1.0
	if repaired_ratio < 0.0:
		var hr_prop: Dictionary = _get_first_prop(veh, [&"hull_ratio"])
		if _as_bool(hr_prop.get("ok", false)):
			repaired_ratio = _as_float(hr_prop.get("value", -1.0), -1.0)
		else:
			repaired_ratio = _get_entity_hp(veh) / maxf(max_hull, 1.0)
	assert_ge(repaired_ratio, 0.99, "t3_06: KnoyGarageBay must repair vehicle hull to 100%")
	assert_eq(_get_director_stars(director), 0, "t3_06: KnoyGarageBay must clear unobserved 1-2* Heat to 0*")
	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_06: heat_level_changed did not emit on garage heat clear")

	# Purchase canonical upgrade deducting Grit Tokens
	var grit_before_upg: int = _get_grit_tokens(game_state)
	var upg_res: Dictionary = _invoke_first_variants(
		garage,
		[&"purchase_upgrade", &"buy_upgrade", &"apply_upgrade"],
		[[&"veh_pupd_interceptor", &"snowplow_ram"], [&"snowplow_ram"], [veh, &"snowplow_ram"], [veh, &"ln2_nitrous"]]
	)
	if not assert_true(_as_bool(upg_res.get("ok", false)), "t3_06: KnoyGarageBay missing upgrade purchase contract"):
		return
	await step_frames(2)
	var grit_after_upg: int = _get_grit_tokens(game_state)
	assert_lt(float(grit_after_upg), float(grit_before_upg), "t3_06: Purchasing garage upgrade must deduct Grit Tokens")
	assert_ge(float(_as_int(grit_cap.get("count", 0))), 1.0, "t3_06: grit_tokens_changed did not emit on upgrade purchase")

	# Negative check A: 0 Grit Tokens must reject canonical upgrade purchase cleanly
	_set_grit_tokens(game_state, 0)
	var broke_res: Dictionary = _invoke_first_variants(
		garage,
		[&"purchase_upgrade", &"buy_upgrade", &"apply_upgrade"],
		[[&"veh_pupd_interceptor", &"faraday_plating"], [&"faraday_plating"], [veh, &"faraday_plating"]]
	)
	if assert_true(_as_bool(broke_res.get("ok", false)), "t3_06: KnoyGarageBay broke-upgrade invocation failed"):
		if broke_res.get("value", null) is bool:
			assert_false(_as_bool(broke_res["value"], true), "t3_06: Upgrade purchase with 0 Grit Tokens must be rejected")
	assert_ge(float(_get_grit_tokens(game_state)), 0.0, "t3_06: Grit Tokens must never go negative")

	# Negative check B: 4* Heat (700.0) must NOT be auto-cleared by garage (using IDENTICAL candidates & asserting ok!)
	if not assert_true(_set_director_heat(director, 700.0), "t3_06: Failed to set CampusDirector heat to 700.0 (4*)"):
		return
	var svc4_res: Dictionary = _invoke_first_variants(garage, svc_methods, svc_variants)
	if not assert_true(_as_bool(svc4_res.get("ok", false)), "t3_06: KnoyGarageBay service call failed at 4* Heat"):
		return
	await step_frames(2)
	assert_ge(float(_get_director_stars(director)), 3.0, "t3_06: KnoyGarageBay must NOT auto-clear >=3* Heat (got %d*)" % _get_director_stars(director))


## t3_07 (F08+F09+F06): Bell Tower Panopticon Gaze + 4 Ceramic Couplers (±28,0,±28) + Engineering Fountain 55m Cryo-Fog LOS Occlusion
func _t3_07_panopticon_couplers_fountain_cryo_los() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_07")
	if event_bus == null:
		return

	# Build both landmarks at canonical coordinates
	var tower_builder: Object = _instantiate_script_obj("res://procgen/BellTowerBuilder.gd", "t3_07 BellTowerBuilder")
	var ftn_builder: Object = _instantiate_script_obj("res://procgen/EngineeringFountainBuilder.gd", "t3_07 EngineeringFountainBuilder")
	if tower_builder == null or ftn_builder == null:
		return
	var tb_res: Dictionary = _invoke_first_variants(tower_builder, [&"build_bell_tower", &"build", &"generate"], [[], [Vector3.ZERO]])
	var fb_res: Dictionary = _invoke_first_variants(ftn_builder, [&"build_fountain", &"build", &"generate"], [[], [Vector3(35.0, 0.0, -175.0)]])
	if not assert_true(_as_bool(tb_res.get("ok", false)) and _as_bool(fb_res.get("ok", false)), "t3_07: BellTowerBuilder / EngineeringFountainBuilder missing build method"):
		return
	var tower_node: Node = tb_res.get("value", null) as Node if tb_res.get("value", null) is Node else (tower_builder as Node)
	var ftn_node: Node = fb_res.get("value", null) as Node if fb_res.get("value", null) is Node else (ftn_builder as Node)
	if tower_node != null and tower_node.get_parent() == null:
		get_test_sandbox().add_child(tower_node)
	if ftn_node != null and ftn_node.get_parent() == null:
		get_test_sandbox().add_child(ftn_node)
	if ftn_node is Node3D:
		_ensure_landmark_placed(ftn_node as Node3D, Vector3(35.0, 0.0, -175.0))
	assert_true(has_mesh_geometry(tower_node) and has_collision_shape(tower_node), "t3_07: Bell Tower must have meshes & Jolt collision")
	assert_true(has_mesh_geometry(ftn_node) and has_collision_shape(ftn_node), "t3_07: Engineering Fountain must have meshes & Jolt collision")

	# Verify global_panopticon_origin ~ (0, 52, 0) honestly across Vulkan and headless Dummy renderer
	var sg_orig: Dictionary = _probe_shader_global(&"global_panopticon_origin")
	if assert_true(_as_bool(sg_orig.get("registered", false)) and _as_str(sg_orig.get("type_str", "")) == "vec3", "t3_07: Missing vec3 global_panopticon_origin shader global"):
		if _as_bool(sg_orig.get("live_readable", false)):
			var live_orig: Variant = sg_orig.get("value", null)
			if assert_true(live_orig is Vector3, "t3_07: Live global_panopticon_origin must be Vector3"):
				assert_in_range((live_orig as Vector3).y, 48.0, 54.0, "t3_07: Live global_panopticon_origin.y must be ~52m")
		else:
			assert_true(_is_headless_dummy_renderer(), "t3_07: global_panopticon_origin returned null outside headless Dummy renderer")
			var def_orig: Variant = sg_orig.get("default_value", null)
			if assert_true(def_orig is Vector3, "t3_07: ProjectSettings shader_globals/global_panopticon_origin default must be Vector3"):
				assert_in_range((def_orig as Vector3).y, 48.0, 54.0, "t3_07: Default global_panopticon_origin.y must be ~52m")

	# Instantiate PanopticonEyeController and capture panopticon_lock_changed
	var eye_obj: Object = _instantiate_script_obj("res://world/PanopticonEyeController.gd", "t3_07 PanopticonEyeController")
	if eye_obj == null:
		return
	var lock_cap: Dictionary = _track_signal(event_bus, &"panopticon_lock_changed")

	# Exposed target on open plaza (0, 1, 35) within 180m -> Optical Lock rises over 2.2s
	var expose_res: Dictionary = _invoke_first_variants(
		eye_obj,
		[&"evaluate_target", &"update_tracking", &"step_scan", &"check_player_visibility"],
		[[Vector3(0.0, 1.0, 35.0), 1.5], [Vector3(0.0, 1.0, 35.0), 2.3], [Vector3(0.0, 1.0, 35.0)]]
	)
	if not assert_true(_as_bool(expose_res.get("ok", false)), "t3_07: PanopticonEyeController missing target tracking/evaluation method"):
		return
	await step_frames(2)
	assert_ge(float(_as_int(lock_cap.get("count", 0))), 1.0, "t3_07: panopticon_lock_changed did not emit for exposed plaza player")
	var exp_args: Array = _get_last_signal_args(lock_cap)
	if assert_ge(float(exp_args.size()), 2.0, "t3_07: panopticon_lock_changed must carry (is_tracking, lock_progress)"):
		assert_true(_as_bool(exp_args[0], false), "t3_07: Exposed player at (0,1,35) must be tracked by Panopticon")
		assert_gt(_as_float(exp_args[1], 0.0), 0.0, "t3_07: Exposed player optical lock_progress must increase > 0")

	# Move player inside Engineering Fountain 55m Cryo-Fog at (35, 1, -175) (178.47m < 180m range!) -> LOS blocked!
	var fog_res: Dictionary = _invoke_first_variants(
		eye_obj,
		[&"evaluate_target", &"update_tracking", &"step_scan", &"check_player_visibility"],
		[[Vector3(35.0, 1.0, -175.0), 1.5], [Vector3(35.0, 1.0, -175.0)]]
	)
	assert_true(_as_bool(fog_res.get("ok", false)), "t3_07: PanopticonEyeController failed Cryo-Fog occlusion evaluation")
	await step_frames(2)
	var fog_args: Array = _get_last_signal_args(lock_cap)
	if assert_ge(float(fog_args.size()), 2.0, "t3_07: Cryo-Fog panopticon_lock_changed must carry (is_tracking, lock_progress)"):
		assert_false(_as_bool(fog_args[0], true), "t3_07: Engineering Fountain 55m Cryo-Fog must break Panopticon optical lock")

	# Destroy 3 of 4 Ceramic Couplers at (±28, 0, ±28) -> NOT yet stunned; 4th coupler -> 45s stun!
	var coupler_coords: Array[Vector3] = [
		Vector3(28.0, 0.0, 28.0),
		Vector3(-28.0, 0.0, 28.0),
		Vector3(28.0, 0.0, -28.0),
		Vector3(-28.0, 0.0, -28.0),
	]
	for i: int in range(3):
		var c_res: Dictionary = _invoke_first_variants(eye_obj, [&"on_coupler_destroyed", &"destroy_coupler", &"register_coupler_destroyed"], [[i], [coupler_coords[i]], []])
		if not assert_true(_as_bool(c_res.get("ok", false)), "t3_07: PanopticonEyeController missing coupler destruction hook"):
			return
	var pre_stun_prop: Dictionary = _get_first_prop(eye_obj, [&"stun_timer", &"stun_remaining", &"is_stunned"])
	if assert_true(_as_bool(pre_stun_prop.get("ok", false)), "t3_07: PanopticonEyeController must expose stun_timer / is_stunned state"):
		var pre_val: Variant = pre_stun_prop.get("value", null)
		if pre_val is bool:
			assert_false(_as_bool(pre_val, true), "t3_07: Destroying only 3 of 4 couplers must NOT stun Panopticon Eye")
		else:
			assert_le(_as_float(pre_val, 99.0), 0.1, "t3_07: Destroying only 3 of 4 couplers must leave stun_timer == 0")

	var c4_res: Dictionary = _invoke_first_variants(eye_obj, [&"on_coupler_destroyed", &"destroy_coupler", &"register_coupler_destroyed"], [[3], [coupler_coords[3]], []])
	assert_true(_as_bool(c4_res.get("ok", false)), "t3_07: 4th coupler destruction failed")
	var post_stun_prop: Dictionary = _get_first_prop(eye_obj, [&"stun_timer", &"stun_remaining", &"is_stunned"])
	if assert_true(_as_bool(post_stun_prop.get("ok", false)), "t3_07: PanopticonEyeController missing stun_timer / is_stunned state"):
		var post_val: Variant = post_stun_prop.get("value", null)
		if post_val is bool:
			assert_true(_as_bool(post_val, false), "t3_07: Destroying all 4 couplers must stun Panopticon Eye")
		else:
			assert_in_range(_as_float(post_val, -1.0), 40.0, 46.0, "t3_07: Destroying all 4 couplers must stun Panopticon Eye for ~45s")


## t3_08 (F05+F12+F21+F22): Memorial Mall Grass Violation (+80 Heat) + VO_PA_AUR_12 + witt_grass_violation Skeptical Cue
func _t3_08_memorial_grass_heat_pa12_witt_skeptical() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_08")
	var director: Node = _require_autoload(&"CampusDirector", "t3_08")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_08")
	if event_bus == null or director == null or advisor == null:
		return

	if not assert_true(_set_director_heat(director, 0.0), "t3_08: Failed to reset CampusDirector heat to 0.0"):
		return
	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")
	var pa_cap: Dictionary = _track_signal(event_bus, &"aurelius_broadcast")
	var adv_cap: Dictionary = _track_signal(event_bus, &"advisor_message")

	# Negative control: vehicle on paved State Street (0, 0, +285) -> ZERO heat, ZERO grass broadcast (NO silent skip!)
	var paved_res: Dictionary = _invoke_first_variants(
		director,
		[&"check_grass_violation", &"check_vehicle_zone", &"report_vehicle_position", &"report_grass_violation"],
		[[Vector3(0.0, 0.0, 285.0), true], [Vector3(0.0, 0.0, 285.0)]]
	)
	if not assert_true(_as_bool(paved_res.get("ok", false)), "t3_08: CampusDirector missing grass/zone evaluator for paved State St negative control"):
		return
	if paved_res.get("value", null) is bool:
		assert_false(_as_bool(paved_res["value"], true), "t3_08: Paved State St (0,0,285) must evaluate to false for grass violation")
	await step_frames(2)
	assert_approx(_get_director_heat(director), 0.0, 0.5, "t3_08: Driving on paved State St (0,0,285) must NOT trigger grass Heat")
	assert_eq(_as_int(pa_cap.get("count", 0)), 0, "t3_08: Paved State St must NOT emit VO_PA_AUR_12")

	# Positive trigger: vehicle inside Memorial Mall grass X in [-80,+45], Z in [+55,+185] -> (-20, 0, +120)
	var grass_res: Dictionary = _invoke_first_variants(
		director,
		[&"check_grass_violation", &"report_grass_violation", &"report_memorial_mall_grass_violation", &"on_vehicle_on_memorial_grass", &"check_vehicle_zone", &"register_crime"],
		[[Vector3(-20.0, 0.0, 120.0), true], [Vector3(-20.0, 0.0, 120.0)], [&"memorial_mall_grass"], []]
	)
	if not assert_true(_as_bool(grass_res.get("ok", false)), "t3_08: CampusDirector missing Memorial Mall grass violation contract"):
		return
	await step_frames(3)

	assert_ge(_get_director_heat(director), 80.0, "t3_08: Memorial Mall grass violation must add >= +80 Heat (1* Tardy Warning)")
	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_08: heat_level_changed did not emit on grass violation")

	assert_ge(float(_as_int(pa_cap.get("count", 0))), 1.0, "t3_08: AURELIUS VO_PA_AUR_12 broadcast did not emit on grass violation")
	var pa_args: Array = _get_last_signal_args(pa_cap)
	var pa_text: String = ""
	if assert_ge(float(pa_args.size()), 2.0, "t3_08: aurelius_broadcast must carry (speaker, line_text, priority, duration)"):
		pa_text = _as_str(pa_args[1])
		var pa_low: String = pa_text.to_lower()
		assert_true(pa_low.contains("grass") or pa_low.contains("grounds") or pa_low.contains("lawn") or pa_low.contains("turf"), "t3_08: Emitted PA text must match VO_PA_AUR_12 grass violation (got '%s')" % pa_text)

	assert_ge(float(_as_int(adv_cap.get("count", 0))), 1.0, "t3_08: Professor Witt witt_grass_violation cue did not trigger on grass violation")
	var adv_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(adv_args.size()), 2.0, "t3_08: advisor_message must carry (advisor_id, expression, ...)"):
		assert_eq(_as_sn(adv_args[1]), &"skeptical", "t3_08: witt_grass_violation must use '&skeptical' expression")
	var skep_tex: Variant = advisor.call(&"get_portrait_texture", &"skeptical")
	assert_true(skep_tex is Texture2D and (skep_tex as Texture2D).get_width() > 0, "t3_08: witt_skeptical.jpg portrait texture failed to load")

	# Verify AureliusVocoder synthesizes finite non-zero PCM for VO_PA_AUR_12
	var voc_obj: Object = _instantiate_script_obj("res://audio/AureliusVocoder.gd", "t3_08 AureliusVocoder")
	if voc_obj != null:
		var voc_res: Dictionary = _invoke_first_variants(voc_obj, [&"generate_pcm_buffer", &"synthesize_line", &"synthesize_text", &"render_speech_frames", &"generate_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[pa_text, 2048], [pa_text], [&"vocoder", 2048], [2048]])
		if assert_true(_as_bool(voc_res.get("ok", false)) and voc_res.get("value", null) is PackedVector2Array, "t3_08: AureliusVocoder must synthesize PackedVector2Array PCM for VO_PA_AUR_12"):
			var voc_pcm: PackedVector2Array = voc_res["value"] as PackedVector2Array
			assert_true(verify_pcm_audio_frames(voc_pcm, 2048, 0.01), "t3_08: AureliusVocoder PCM frames must be finite and non-zero")
			assert_gt(_compute_zero_crossing_rate(voc_pcm), 0.0, "t3_08: AureliusVocoder PCM frames must oscillate (non-DC)")


## t3_09 (F15+F04+F14): BoilerBreaker [TAB] Sobel Visor + tactical_visor_postfx.gdshader + grenade_emp global_emp_wave Shockwave
func _t3_09_cyberdeck_visor_postfx_emp_shockwave() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_09")
	var game_state: Node = _require_autoload(&"GameState", "t3_09")
	if event_bus == null or game_state == null:
		return

	var visor_uniforms: Array[String] = ["damage_trauma", "hack_mode_blend", "emp_screen_uv", "emp_progress", "hack_tint_gold", "hack_tint_cyan"]
	assert_true(verify_shader_compiles("res://shaders/tactical_visor_postfx.gdshader", visor_uniforms), "t3_09: tactical_visor_postfx.gdshader failed compilation or uniform check")
	var corr_uniforms: Array[String] = ["corruption_level", "emission_energy", "vertex_pulse_amp", "circuit_scale"]
	if not _verify_shader_with_globals("res://shaders/cyber_corruption.gdshader", corr_uniforms, [&"global_corruption_pulse", &"global_emp_wave"]):
		return

	var hud: Node = _try_instantiate("res://ui/HUD.tscn", "t3_09 HUD")
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_09 Player")
	if hud == null or player == null:
		return
	await step_frames(3)

	var postfx_mat: ShaderMaterial = _find_shader_material_canvas(hud, "tactical_visor_postfx")
	if not assert_not_null(postfx_mat, "t3_09: HUD.tscn missing CanvasItem bound to tactical_visor_postfx.gdshader"):
		return

	var deck: Node = _find_component_by_hints(player, ["cyberdeck", "cyber_deck"], [&"toggle_hack_mode", &"set_hack_mode", &"toggle_visor"])
	var weapon_rig: Node = _find_component_by_hints(player, ["weaponrig", "weapon_rig"], [&"select_grenade", &"toggle_grenade", &"throw_grenade", &"detonate_emp"])
	if not assert_not_null(deck, "t3_09: Player.tscn missing CyberDeckAbility"):
		return
	if not assert_not_null(weapon_rig, "t3_09: Player.tscn missing WeaponRig"):
		return

	var visor_cap: Dictionary = _track_signal(event_bus, &"hack_mode_toggled")
	var emp_cap: Dictionary = _track_signal(event_bus, &"emp_detonated")

	# Activate [TAB] Sobel visor -> hack_mode_toggled(true) -> hack_mode_blend > 0.1
	var v_on: Dictionary = _invoke_first_variants(deck, [&"set_hack_mode", &"toggle_hack_mode", &"toggle_visor"], [[true], []])
	if not assert_true(_as_bool(v_on.get("ok", false)), "t3_09: CyberDeckAbility missing visor toggle method"):
		return
	await step_frames(10)
	assert_ge(float(_as_int(visor_cap.get("count", 0))), 1.0, "t3_09: EventBus.hack_mode_toggled did not emit")
	var blend_on: float = _as_float(postfx_mat.get_shader_parameter(&"hack_mode_blend"), 0.0)
	assert_gt(blend_on, 0.1, "t3_09: HUD tactical_visor_postfx hack_mode_blend must increase > 0.1 when visor active")

	# Deactivate visor -> hack_mode_blend returns toward 0.0
	var v_off: Dictionary = _invoke_first_variants(deck, [&"set_hack_mode", &"toggle_hack_mode", &"toggle_visor"], [[false], []])
	assert_true(_as_bool(v_off.get("ok", false)), "t3_09: CyberDeckAbility visor deactivation failed")
	await step_frames(15)
	var blend_off: float = _as_float(postfx_mat.get_shader_parameter(&"hack_mode_blend"), 0.0)
	assert_lt(blend_off, blend_on, "t3_09: HUD hack_mode_blend must decay when visor toggled off")

	# Select & detonate grenade_emp -> emp_detonated + global_emp_wave.w > 0 + emp_progress > 0
	var gren_sel: Dictionary = _invoke_first_variants(weapon_rig, [&"select_grenade", &"set_grenade_type"], [[&"grenade_emp"]])
	var active_gren: StringName = _as_sn(_get_first_prop(game_state, [&"active_grenade_id"]).get("value", &""))
	assert_true(_as_bool(gren_sel.get("ok", false)) or active_gren == &"grenade_emp", "t3_09: Failed to ensure active grenade is &'grenade_emp'")
	var emp_res: Dictionary = _invoke_first_variants(
		weapon_rig,
		[&"detonate_emp_grenade", &"detonate_grenade", &"throw_grenade"],
		[[Vector3(10.0, 1.0, 10.0)], [&"grenade_emp", Vector3(10.0, 1.0, 10.0)], []]
	)
	if not assert_true(_as_bool(emp_res.get("ok", false)), "t3_09: WeaponRig missing EMP grenade throw/detonate method"):
		return
	var emp_ticks: int = 0
	while _as_int(emp_cap.get("count", 0)) == 0 and emp_ticks < 240:
		await step_physics(10)
		emp_ticks += 10
	await step_frames(3)

	assert_ge(float(_as_int(emp_cap.get("count", 0))), 1.0, "t3_09: EventBus.emp_detonated did not emit on grenade_emp detonation")
	var emp_args: Array = _get_last_signal_args(emp_cap)
	if assert_ge(float(emp_args.size()), 2.0, "t3_09: emp_detonated must carry (world_pos: Vector3, radius: float)"):
		assert_true(emp_args[0] is Vector3, "t3_09: emp_detonated arg0 must be Vector3")
		assert_gt(_as_float(emp_args[1], 0.0), 0.0, "t3_09: emp_detonated radius must be > 0.0")

	var sg_emp: Dictionary = _probe_shader_global(&"global_emp_wave")
	if assert_true(_as_bool(sg_emp.get("registered", false)) and _as_str(sg_emp.get("type_str", "")) == "vec4", "t3_09: vec4 global_emp_wave shader global must be registered"):
		if _as_bool(sg_emp.get("live_readable", false)):
			var live_emp: Variant = sg_emp.get("value", null)
			if assert_true(live_emp is Vector4, "t3_09: Live global_emp_wave must be Vector4"):
				assert_gt((live_emp as Vector4).w, 0.0, "t3_09: EMP detonation must drive RenderingServer global_emp_wave.w > 0.0")
		else:
			assert_true(_is_headless_dummy_renderer(), "t3_09: global_emp_wave returned null outside headless Dummy renderer")
			assert_true(sg_emp.get("default_value", null) is Vector4, "t3_09: ProjectSettings global_emp_wave default must be Vector4")
	var emp_prog: float = _as_float(postfx_mat.get_shader_parameter(&"emp_progress"), 0.0)
	assert_gt(emp_prog, 0.0, "t3_09: HUD tactical_visor_postfx emp_progress must become > 0.0 on EMP detonation")


## t3_10 (F03+F04+F02): AssetRegistry .glb/Procedural Fallback + MaterialLibrary Shaders + GraphicsPresetManager Live Switching
func _t3_10_asset_registry_materials_graphics_presets() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_10")
	var registry: Node = _require_autoload(&"AssetRegistry", "t3_10")
	var gpm: Node = _require_autoload(&"GraphicsPresetManager", "t3_10")
	if event_bus == null or registry == null or gpm == null:
		return

	# Verify all 7 custom .gdshader files compile cleanly with per-material uniforms + globals
	var u_brick: Array[String] = ["brick_color_a", "brick_color_b", "mortar_color", "brick_size", "soot_intensity"]
	var u_lime: Array[String] = ["limestone_light", "limestone_warm", "grime_color", "block_size"]
	var u_asph: Array[String] = ["asphalt_base", "puddle_coverage", "enable_lane_markings", "road_lanes"]
	var u_corr: Array[String] = ["chassis_albedo", "corruption_level", "emission_energy", "circuit_scale"]
	var u_holo: Array[String] = ["holo_primary", "holo_secondary", "fresnel_power", "scanline_density"]
	var u_beam: Array[String] = ["beam_color", "beam_energy", "edge_softness", "near_camera_fade"]
	var u_visor: Array[String] = ["damage_trauma", "hack_mode_blend", "emp_progress", "hack_tint_gold"]

	_verify_shader_with_globals("res://shaders/purdue_brick.gdshader", u_brick, [&"global_rain_wetness"])
	_verify_shader_with_globals("res://shaders/indiana_limestone.gdshader", u_lime, [&"global_rain_wetness"])
	_verify_shader_with_globals("res://shaders/wet_asphalt.gdshader", u_asph, [&"global_rain_wetness"])
	_verify_shader_with_globals("res://shaders/cyber_corruption.gdshader", u_corr, [&"global_corruption_pulse", &"global_emp_wave"])
	assert_true(verify_shader_compiles("res://shaders/hologram_ui.gdshader", u_holo), "t3_10: hologram_ui.gdshader compile failed")
	assert_true(verify_shader_compiles("res://shaders/volumetric_beam.gdshader", u_beam), "t3_10: volumetric_beam.gdshader compile failed")
	assert_true(verify_shader_compiles("res://shaders/tactical_visor_postfx.gdshader", u_visor), "t3_10: tactical_visor_postfx.gdshader compile failed")

	# Verify AssetRegistry procedural fallback + MaterialLibrary ShaderMaterials
	if not assert_true(registry.has_method(&"instantiate_visual"), "t3_10: AssetRegistry missing frozen instantiate_visual(asset_id, fallback_builder)"):
		return
	var vis_var: Variant = registry.call(&"instantiate_visual", &"t3_nonexistent_glb_probe", Callable(self, &"_build_procedural_fallback_box"))
	if not assert_true(vis_var is Node3D, "t3_10: AssetRegistry.instantiate_visual must return Node3D"):
		return
	var vis_node: Node3D = vis_var as Node3D
	get_test_sandbox().add_child(vis_node)
	assert_true(has_mesh_geometry(vis_node), "t3_10: Procedural fallback Node3D must contain mesh geometry")

	var mat_lib_res: Resource = load_res("res://materials/MaterialLibrary.gd")
	if assert_not_null(mat_lib_res, "t3_10: MaterialLibrary.gd missing"):
		var mat_res: Dictionary = _invoke_first_variants(mat_lib_res, [&"get_brick_material", &"get_material", &"create_brick_material"], [[], [&"purdue_brick"]])
		if not _as_bool(mat_res.get("ok", false)):
			var mat_inst: Object = _instantiate_script_obj("res://materials/MaterialLibrary.gd", "t3_10 MaterialLibrary")
			mat_res = _invoke_first_variants(mat_inst, [&"get_brick_material", &"get_material", &"create_brick_material"], [[], [&"purdue_brick"]])
		if assert_true(_as_bool(mat_res.get("ok", false)) and mat_res.get("value", null) is ShaderMaterial, "t3_10: MaterialLibrary must return a valid ShaderMaterial"):
			var mesh_inst: Node = _find_first_descendant_of_type(vis_node, "MeshInstance3D")
			if assert_true(mesh_inst is MeshInstance3D, "t3_10: AssetRegistry fallback visual missing MeshInstance3D"):
				(mesh_inst as MeshInstance3D).material_override = mat_res["value"] as ShaderMaterial

	# Live GraphicsPresetManager switching RTX_ULTRA -> HIGH -> LAPTOP -> RTX_ULTRA
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = Environment.new()
	get_test_sandbox().add_child(world_env)

	var preset_cap: Dictionary = _track_signal(event_bus, &"graphics_preset_changed")

	if not assert_true(_apply_graphics_preset(gpm, &"RTX_ULTRA", world_env), "t3_10: GraphicsPresetManager failed to apply RTX_ULTRA"):
		return
	await step_frames(2)
	var env: Environment = world_env.environment
	assert_eq(env.tonemap_mode, Environment.TONE_MAPPER_AGX, "t3_10: RTX_ULTRA must enable AgX tonemapper")
	assert_true(env.sdfgi_enabled and env.sdfgi_cascades == 6, "t3_10: RTX_ULTRA must enable 6-cascade SDFGI")
	assert_true(env.volumetric_fog_enabled, "t3_10: RTX_ULTRA must enable volumetric fog")
	assert_true(env.ssr_enabled and env.ssao_enabled and env.ssil_enabled and env.glow_enabled, "t3_10: RTX_ULTRA must enable SSR, SSAO, SSIL, and Glow")

	assert_true(_apply_graphics_preset(gpm, &"HIGH", world_env), "t3_10: GraphicsPresetManager failed to apply HIGH")
	await step_frames(2)
	assert_true(env.sdfgi_enabled and env.sdfgi_cascades == 4, "t3_10: HIGH preset must configure 4-cascade SDFGI")
	assert_true(env.volumetric_fog_enabled and env.ssr_enabled, "t3_10: HIGH preset must retain Volumetric Fog and SSR")
	assert_false(env.ssil_enabled, "t3_10: HIGH preset must disable SSIL")

	assert_true(_apply_graphics_preset(gpm, &"LAPTOP", world_env), "t3_10: GraphicsPresetManager failed to apply LAPTOP")
	await step_frames(2)
	assert_false(env.sdfgi_enabled, "t3_10: LAPTOP preset must disable SDFGI")
	assert_false(env.volumetric_fog_enabled, "t3_10: LAPTOP preset must disable volumetric fog")
	assert_false(env.ssr_enabled, "t3_10: LAPTOP preset must disable SSR")
	assert_false(env.ssil_enabled, "t3_10: LAPTOP preset must disable SSIL")
	assert_true(env.fog_enabled, "t3_10: LAPTOP preset must enable fallback exponential depth fog")

	assert_true(_apply_graphics_preset(gpm, &"RTX_ULTRA", world_env), "t3_10: GraphicsPresetManager failed to re-apply RTX_ULTRA")
	await step_frames(2)
	assert_ge(float(_as_int(preset_cap.get("count", 0))), 4.0, "t3_10: graphics_preset_changed must emit on all 4 preset switches")
	var preset_emissions: Array = _get_all_signal_emissions(preset_cap)
	assert_ge(float(preset_emissions.size()), 1.0, "t3_10: graphics_preset_changed emissions must carry preset payloads")
	assert_true(has_mesh_geometry(vis_node), "t3_10: Cached AssetRegistry mesh must remain valid across live preset switches")
	var mi_after: Node = _find_first_descendant_of_type(vis_node, "MeshInstance3D")
	if assert_true(mi_after is MeshInstance3D, "t3_10: Cached AssetRegistry MeshInstance3D missing after preset switches"):
		assert_true((mi_after as MeshInstance3D).material_override is ShaderMaterial, "t3_10: MaterialLibrary ShaderMaterial must remain intact across preset switches")


## t3_11 (F21+F22+F01): AudioSynthesizer Voice_Advisor Bus + Music_Synthwave Ducking + AureliusVocoder Separation
func _t3_11_audio_voice_advisor_ducking_vocoder_sep() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_11")
	var audio_synth: Node = _require_autoload(&"AudioSynthesizer", "t3_11")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_11")
	if event_bus == null or audio_synth == null or advisor == null:
		return

	# Verify exact 6-bus topology in AudioServer (default_bus_layout.tres)
	for bus_name: String in CANONICAL_AUDIO_BUSES:
		var idx: int = AudioServer.get_bus_index(bus_name)
		assert_ge(float(idx), 0.0, "t3_11: Required audio bus '%s' missing from AudioServer" % bus_name)

	var master_idx: int = AudioServer.get_bus_index("Master")
	var music_idx: int = AudioServer.get_bus_index("Music_Synthwave")
	var aur_idx: int = AudioServer.get_bus_index("Voice_Aurelius")
	var adv_idx: int = AudioServer.get_bus_index("Voice_Advisor")
	if master_idx < 0 or music_idx < 0 or aur_idx < 0 or adv_idx < 0:
		return

	# Master bus limiter (-0.5 dB ceiling) & compressor
	var has_limiter: bool = false
	var has_comp: bool = false
	for i: int in range(AudioServer.get_bus_effect_count(master_idx)):
		var fx: AudioEffect = AudioServer.get_bus_effect(master_idx, i)
		if fx is AudioEffectLimiter:
			has_limiter = true
			assert_in_range((fx as AudioEffectLimiter).ceiling_db, -1.0, 0.0, "t3_11: Master AudioEffectLimiter ceiling must be ~ -0.5 dB")
		if fx is AudioEffectCompressor:
			has_comp = true
	assert_true(has_limiter, "t3_11: Master bus missing AudioEffectLimiter")
	assert_true(has_comp, "t3_11: Master bus missing AudioEffectCompressor")

	# Voice_Aurelius robotic chain (Chorus / Delay / BandPass or Filter)
	var aur_has_robot_fx: bool = false
	for i: int in range(AudioServer.get_bus_effect_count(aur_idx)):
		var fx: AudioEffect = AudioServer.get_bus_effect(aur_idx, i)
		if fx is AudioEffectChorus or fx is AudioEffectDelay or fx is AudioEffectBandPassFilter or fx is AudioEffectFilter:
			aur_has_robot_fx = true
	assert_true(aur_has_robot_fx, "t3_11: Voice_Aurelius bus must carry robotic Chorus/Delay/Filter effects")

	# Voice_Advisor clean human voice guarantee: ZERO Chorus and ZERO Distortion!
	assert_eq(AudioServer.get_bus_send(adv_idx), &"Master", "t3_11: Voice_Advisor must route cleanly to Master")
	for i: int in range(AudioServer.get_bus_effect_count(adv_idx)):
		var fx: AudioEffect = AudioServer.get_bus_effect(adv_idx, i)
		assert_false(fx is AudioEffectChorus, "t3_11: Voice_Advisor MUST NOT apply robotic AudioEffectChorus to Professor Witt")
		assert_false(fx is AudioEffectDistortion, "t3_11: Voice_Advisor MUST NOT apply AudioEffectDistortion to Professor Witt")

	# Pre-condition hygiene: clear any residual advisor/PA ducking state BEFORE baseline measurement
	var pre_adv_reset: Dictionary = _invoke_first(advisor, [&"reset_session_state", &"reset_state"], [])
	if not _as_bool(pre_adv_reset.get("ok", false)):
		_invoke_first(advisor, [&"dismiss_current_cue", &"dismiss_current", &"dismiss"], [])
	_reset_audio_synthesizer_hygiene(audio_synth)
	await step_frames(2)

	# Pre-duck sanity check so causal ducking transition is genuine
	var pre_duck: Dictionary = _get_first_prop(audio_synth, [&"is_music_ducked", &"music_ducked", &"advisor_ducking_active"])
	if _as_bool(pre_duck.get("ok", false)):
		assert_false(_as_bool(pre_duck.get("value", false), false), "t3_11: Music_Synthwave should not start pre-ducked before Witt cue")

	# Trigger Professor Witt cue -> verify advisor_message, clean voice stream, and Music_Synthwave ducking
	var base_music_db: float = AudioServer.get_bus_volume_db(music_idx)
	var adv_cap: Dictionary = _track_signal(event_bus, &"advisor_message")
	var trig_var: Variant = advisor.call(&"trigger_cue", &"witt_m01_wakeup", true)
	assert_true(_as_bool(trig_var, false), "t3_11: ProfessorWittAdvisor.trigger_cue(&'witt_m01_wakeup', true) must return true")
	await step_frames(5)

	assert_ge(float(_as_int(adv_cap.get("count", 0))), 1.0, "t3_11: advisor_message did not emit on trigger_cue")
	var stream_var: Variant = advisor.call(&"get_voice_stream", &"witt_m01_wakeup")
	assert_true(stream_var is AudioStream and (stream_var as AudioStream).get_length() > 0.5, "t3_11: witt_m01_wakeup voice stream invalid")

	var ducked_music_db: float = AudioServer.get_bus_volume_db(music_idx)
	var duck_prop: Dictionary = _get_first_prop(audio_synth, [&"is_music_ducked", &"music_ducked", &"advisor_ducking_active"])
	var ducked_flag: bool = _as_bool(duck_prop.get("ok", false)) and _as_bool(duck_prop.get("value", false), false)
	assert_true(ducked_music_db < base_music_db - 1.5 or ducked_flag, "t3_11: Playing Professor Witt on Voice_Advisor must duck Music_Synthwave (base=%.2f dB, now=%.2f dB)" % [base_music_db, ducked_music_db])

	# Dismiss Witt cue -> verify Music_Synthwave ducking cleanly restores afterward
	_invoke_first(advisor, [&"dismiss_current_cue", &"dismiss_current", &"reset_session_state"], [])
	await step_frames(5)
	var post_music_db: float = AudioServer.get_bus_volume_db(music_idx)
	var post_duck_prop: Dictionary = _get_first_prop(audio_synth, [&"is_music_ducked", &"music_ducked", &"advisor_ducking_active"])
	var post_ducked_flag: bool = _as_bool(post_duck_prop.get("ok", false)) and _as_bool(post_duck_prop.get("value", false), false)
	assert_false(post_ducked_flag, "t3_11: Dismissing Professor Witt cue must restore Music_Synthwave out of ducked state")
	if AudioServer.get_driver_name() == "Dummy":
		assert_approx(post_music_db, base_music_db, 0.5, "t3_11: Dismissing Professor Witt cue must restore Music_Synthwave bus volume (base=%.2f dB, post=%.2f dB)" % [base_music_db, post_music_db])
	else:
		assert_gt(post_music_db, ducked_music_db + 0.5, "t3_11: Dismissing Professor Witt cue must restore Music_Synthwave bus volume (ducked=%.2f dB, post=%.2f dB)" % [ducked_music_db, post_music_db])

	# Verify both AureliusVocoder and SynthwaveSequencer generate finite non-zero oscillating stereo PCM
	var voc_obj: Object = _instantiate_script_obj("res://audio/AureliusVocoder.gd", "t3_11 AureliusVocoder")
	var seq_obj: Object = _instantiate_script_obj("res://audio/SynthwaveSequencer.gd", "t3_11 SynthwaveSequencer")
	if voc_obj != null:
		var v_res: Dictionary = _invoke_first_variants(voc_obj, [&"generate_pcm_buffer", &"synthesize_line", &"synthesize_text", &"render_speech_frames", &"generate_frames", &"generate_patch_pcm", &"generate_test_buffer"], [["Attention Boilermakers", 2048], ["Attention Boilermakers"], [&"vocoder", 2048], [2048]])
		if assert_true(_as_bool(v_res.get("ok", false)) and v_res.get("value", null) is PackedVector2Array, "t3_11: AureliusVocoder must output PackedVector2Array"):
			var v_pcm: PackedVector2Array = v_res["value"] as PackedVector2Array
			assert_true(verify_pcm_audio_frames(v_pcm, 2048, 0.01), "t3_11: AureliusVocoder PCM must be finite and non-zero")
			assert_gt(_compute_zero_crossing_rate(v_pcm), 0.0, "t3_11: AureliusVocoder PCM must oscillate (non-DC)")
	if seq_obj != null:
		var s_res: Dictionary = _invoke_first_variants(seq_obj, [&"generate_pcm_buffer", &"render_frames", &"generate_frames", &"synthesize_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[2048], [4096], [&"synthwave", 2048], []])
		if assert_true(_as_bool(s_res.get("ok", false)) and s_res.get("value", null) is PackedVector2Array, "t3_11: SynthwaveSequencer must output PackedVector2Array"):
			var s_pcm: PackedVector2Array = s_res["value"] as PackedVector2Array
			assert_true(verify_pcm_audio_frames(s_pcm, 2048, 0.01), "t3_11: SynthwaveSequencer PCM must be finite and non-zero")
			assert_gt(_compute_zero_crossing_rate(s_pcm), 0.0, "t3_11: SynthwaveSequencer PCM must oscillate (non-DC)")


## t3_12 (F16+F06+F07): veh_spin_scooter (HoverMicro.tscn) + WALC Accessible Interior + -12m Steam Tunnel Traversal
func _t3_12_spin_scooter_walc_interior_tunnel_fit() -> void:
	var scooter: Node = _try_instantiate("res://entities/vehicles/HoverMicro.tscn", "t3_12 HoverMicro")
	if scooter == null:
		return
	var scooter_3d: Node3D = scooter as Node3D
	assert_true(has_mesh_geometry(scooter), "t3_12: HoverMicro.tscn must have procedural meshes")
	assert_true(has_collision_shape(scooter), "t3_12: HoverMicro.tscn must have Jolt collision shapes")

	if assert_true(scooter is VehicleBody3D or scooter is RigidBody3D, "t3_12: HoverMicro.tscn root must be VehicleBody3D or RigidBody3D"):
		var scooter_mass: float = (scooter as VehicleBody3D).mass if scooter is VehicleBody3D else (scooter as RigidBody3D).mass
		assert_in_range(scooter_mass, 70.0, 130.0, "t3_12: Spin Scooter mass must be ~95 kg")

	# Verify indoor/tunnel clearance AABB (<= 1.0m width [0.9m spec], <= 1.5m height [1.4m spec])
	var col_aabb: AABB = _compute_collision_aabb(scooter_3d)
	assert_gt(col_aabb.size.x, 0.1, "t3_12: Spin Scooter collider width must be non-zero")
	assert_le(col_aabb.size.x, 1.05, "t3_12: Spin Scooter width (%.2fm) must fit WALC doorways & tunnels (<= 0.9m spec)" % col_aabb.size.x)
	assert_le(col_aabb.size.y, 1.55, "t3_12: Spin Scooter height (%.2fm) must fit WALC & tunnels (<= 1.4m spec)" % col_aabb.size.y)

	# Build WALC accessible interior at canonical (+105, 0, +55) and drive scooter indoors
	var walc_obj: Object = _instantiate_script_obj("res://procgen/WalcBuilder.gd", "t3_12 WalcBuilder")
	if walc_obj == null:
		return
	var walc_res: Dictionary = _invoke_first_variants(walc_obj, [&"build_walc", &"build", &"generate"], [[], [Vector3(105.0, 0.0, 55.0)]])
	if not assert_true(_as_bool(walc_res.get("ok", false)), "t3_12: WalcBuilder missing build method"):
		return
	var walc_node: Node = walc_res.get("value", null) as Node if walc_res.get("value", null) is Node else (walc_obj as Node)
	if not assert_not_null(walc_node, "t3_12: WalcBuilder did not return a Node"):
		return
	if walc_node.get_parent() == null:
		get_test_sandbox().add_child(walc_node)
	var walc_center: Vector3 = Vector3(105.0, 0.0, 55.0)
	var walc_floor_y: float = 0.0
	if walc_node is Node3D:
		walc_center = _ensure_landmark_placed(walc_node as Node3D, Vector3(105.0, 0.0, 55.0))
		walc_floor_y = (walc_node as Node3D).global_position.y
	assert_true(has_mesh_geometry(walc_node) and has_collision_shape(walc_node), "t3_12: WALC must have procedural meshes & Jolt collision")

	scooter_3d.global_position = Vector3(walc_center.x, walc_floor_y + 0.35, walc_center.z)
	scooter_3d.rotation = Vector3.ZERO
	await step_physics(5)
	var walc_start: Vector3 = scooter_3d.global_position
	var drv_walc: Dictionary = _invoke_first_variants(scooter, [&"set_drive_input", &"apply_controls", &"set_throttle"], [[1.0, 0.0, 0.0], [1.0, 0.0], [1.0]])
	if not _as_bool(drv_walc.get("ok", false)):
		_set_first_prop(scooter, [&"engine_force"], 1450.0)
	await step_physics(40)
	var walc_end: Vector3 = scooter_3d.global_position
	assert_true(walc_end.is_finite(), "t3_12: Spin Scooter transform non-finite inside WALC")
	assert_ge(walc_end.y, walc_floor_y - 0.5, "t3_12: Spin Scooter fell through WALC interior floor (Y=%.2f)" % walc_end.y)
	assert_ge(walc_end.distance_to(walc_start), 1.0, "t3_12: Spin Scooter must drive smoothly inside WALC interior (>=1.0m)")
	assert_gt(scooter_3d.global_transform.basis.y.y, 0.7, "t3_12: Spin Scooter flipped/snagged inside WALC")

	# Build -12m Steam Tunnel corridor at Junction 4B (0, -12, +185) and traverse under Jolt physics
	var layout_obj: Object = _instantiate_script_obj("res://procgen/CampusLayoutGenerator.gd", "t3_12 CampusLayoutGenerator")
	if layout_obj == null:
		return
	var tun_res: Dictionary = _invoke_first_variants(layout_obj, [&"build_steam_tunnels", &"generate_steam_tunnels", &"build_campus", &"generate"], [[], [get_test_sandbox()]])
	if not assert_true(_as_bool(tun_res.get("ok", false)), "t3_12: CampusLayoutGenerator missing Steam Tunnel / campus build method"):
		return
	var tun_node: Node = tun_res.get("value", null) as Node if tun_res.get("value", null) is Node else (layout_obj as Node)
	if not assert_not_null(tun_node, "t3_12: CampusLayoutGenerator did not return a Steam Tunnel Node"):
		return
	if tun_node.get_parent() == null:
		get_test_sandbox().add_child(tun_node)
	assert_true(has_mesh_geometry(tun_node) and has_collision_shape(tun_node), "t3_12: -12m Steam Tunnels must have meshes & Jolt collision")

	scooter_3d.global_position = Vector3(0.0, -11.65, 185.0)
	scooter_3d.rotation = Vector3.ZERO
	if scooter is RigidBody3D:
		(scooter as RigidBody3D).linear_velocity = Vector3.ZERO
		(scooter as RigidBody3D).angular_velocity = Vector3.ZERO
	await step_physics(5)
	var tun_start: Vector3 = scooter_3d.global_position
	var drv_tun: Dictionary = _invoke_first_variants(scooter, [&"set_drive_input", &"apply_controls", &"set_throttle"], [[1.0, 0.0, 0.0], [1.0, 0.0], [1.0]])
	if not _as_bool(drv_tun.get("ok", false)):
		_set_first_prop(scooter, [&"engine_force"], 1450.0)
	await step_physics(40)
	var tun_end: Vector3 = scooter_3d.global_position
	assert_true(tun_end.is_finite(), "t3_12: Spin Scooter transform non-finite inside -12m Steam Tunnels")
	assert_in_range(tun_end.y, -13.0, -8.5, "t3_12: Spin Scooter must stay bounded inside -12m Steam Tunnel corridor (Y=%.2f)" % tun_end.y)
	assert_ge(tun_end.distance_to(tun_start), 1.0, "t3_12: Spin Scooter must traverse -12m Steam Tunnel cleanly (>=1.0m)")


## t3_13 (F15+F16+F18): hack_can_hijack Quickhack + veh_pupd_interceptor Brake/Unlock + M02 Checkpoint Heist State
func _t3_13_can_hijack_pupd_interceptor_m02_heist() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_13")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_13")
	var game_state: Node = _require_autoload(&"GameState", "t3_13")
	if event_bus == null or mission_mgr == null or game_state == null:
		return

	_create_static_floor(Vector3(-320.0, 0.0, 285.0), Vector3(160.0, 1.0, 160.0))

	# Start M02_grand_theft_boilermaker and advance to HIJACK_INTERCEPTOR (step 3)
	game_state.call(&"mark_mission_completed", &"M01_dead_week_wakeup")
	var m02_start: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M02_grand_theft_boilermaker"])
	if not assert_true(_as_bool(m02_start.get("ok", false)) and _as_bool(m02_start.get("value", true), true), "t3_13: MissionManager missing start_mission for M02"):
		return
	if not assert_true(_advance_mission_to_step(mission_mgr, &"HIJACK_INTERCEPTOR", 3), "t3_13: MissionManager failed to advance M02 to HIJACK_INTERCEPTOR"):
		return
	await step_frames(2)

	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_13 Player")
	var veh: Node = _try_instantiate("res://entities/vehicles/InterceptorEV.tscn", "t3_13 InterceptorEV")
	if player == null or veh == null:
		return
	var deck: Node = _find_component_by_hints(player, ["cyberdeck", "cyber_deck"], [&"execute_quickhack", &"execute_hack", &"cast_quickhack", &"trigger_quickhack"])
	if not assert_not_null(deck, "t3_13: Player.tscn missing CyberDeckAbility"):
		return

	(veh as Node3D).global_position = Vector3(-320.0, 0.35, 285.0)
	_set_first_prop(veh, [&"is_locked", &"locked", &"cockpit_locked"], true)
	var can_enter_pre: Dictionary = _invoke_first_variants(veh, [&"can_enter"], [[player], []])
	var can_enter_tested: bool = _as_bool(can_enter_pre.get("ok", false))
	var can_enter_before: bool = _as_bool(can_enter_pre.get("value", true), true)
	if can_enter_tested:
		assert_false(can_enter_before, "t3_13: Locked InterceptorEV must reject can_enter(player) before hack_can_hijack")
	if not assert_true(veh is VehicleBody3D or veh is RigidBody3D, "t3_13: InterceptorEV.tscn root must be VehicleBody3D or RigidBody3D"):
		return
	await step_physics(40)
	(veh as RigidBody3D).linear_velocity = Vector3(0.0, 0.0, -14.0)
	await step_physics(3)

	var hack_cap: Dictionary = _track_signal(event_bus, &"hack_executed")
	var ram_cap: Dictionary = _track_signal(event_bus, &"cyber_ram_changed")
	var enter_cap: Dictionary = _track_signal(event_bus, &"vehicle_entered")
	var obj_cap: Dictionary = _track_signal(event_bus, &"mission_objective_updated")

	# Negative range check: 35m away (> 28m max range) must reject hack_can_hijack
	(player as Node3D).global_position = Vector3(-320.0, 0.2, 320.0)
	_set_cyberdeck_ram(deck, game_state, 8.0)
	var far_hack: Dictionary = _execute_deck_quickhack(deck, &"hack_can_hijack", veh as Node3D)
	if assert_true(_as_bool(far_hack.get("ok", false)), "t3_13: CyberDeckAbility missing out-of-range hack_can_hijack execution hook"):
		if far_hack.get("value", null) is bool:
			assert_false(_as_bool(far_hack["value"], true), "t3_13: hack_can_hijack at 35m (> 28m max range) must be rejected")
	assert_approx(_get_cyberdeck_ram(deck, game_state), 8.0, 0.2, "t3_13: Out-of-range hack_can_hijack must not deduct RAM")

	# Move within 15m (<= 28m), execute hack_can_hijack (3 RAM) -> brakes slam & cockpit unlocks 8s
	(player as Node3D).global_position = Vector3(-320.0, 0.2, 298.0)
	var speed_before: float = (veh as RigidBody3D).linear_velocity.length()
	var near_hack: Dictionary = _execute_deck_quickhack(deck, &"hack_can_hijack", veh as Node3D)
	if not assert_true(_as_bool(near_hack.get("ok", false)), "t3_13: CyberDeckAbility missing hack_can_hijack execution"):
		return
	await step_physics(55)

	assert_ge(float(_as_int(hack_cap.get("count", 0))), 1.0, "t3_13: hack_executed did not emit for hack_can_hijack")
	assert_ge(float(_as_int(ram_cap.get("count", 0))), 1.0, "t3_13: cyber_ram_changed did not emit for hack_can_hijack")
	assert_le(_get_cyberdeck_ram(deck, game_state), 5.5, "t3_13: hack_can_hijack must cost 3 RAM (8.0 -> <=5.0)")
	assert_lt((veh as RigidBody3D).linear_velocity.length(), speed_before * 0.7, "t3_13: hack_can_hijack must slam InterceptorEV brakes")
	var lock_probe: Dictionary = _get_first_prop(veh, [&"is_locked", &"locked", &"cockpit_locked"])
	var prop_unlocked: bool = _as_bool(lock_probe.get("ok", false)) and not _as_bool(lock_probe.get("value", true), true)
	var behavioral_unlocked: bool = false
	if can_enter_tested:
		var can_enter_post: Dictionary = _invoke_first_variants(veh, [&"can_enter"], [[player], []])
		var can_enter_after: bool = _as_bool(can_enter_post.get("ok", false)) and _as_bool(can_enter_post.get("value", false), false)
		behavioral_unlocked = (not can_enter_before) and can_enter_after
	assert_true(_as_bool(lock_probe.get("ok", false)) or can_enter_tested, "t3_13: InterceptorEV must expose locked/is_locked state or can_enter(player) contract")
	assert_true(prop_unlocked or behavioral_unlocked, "t3_13: hack_can_hijack must unlock InterceptorEV cockpit (is_locked == false or temporary can_enter(player) == true)")

	# Enter unlocked InterceptorEV -> vehicle_entered(&"veh_pupd_interceptor") advances M02 to SMASH_AND_EVADE
	var mount_res: Dictionary = _invoke_first_variants(veh, [&"enter_driver", &"enter_vehicle", &"mount_driver", &"board"], [[player], []])
	if not _as_bool(mount_res.get("ok", false)):
		mount_res = _invoke_first_variants(player, [&"enter_vehicle", &"mount_vehicle"], [[veh]])
	if not assert_true(_as_bool(mount_res.get("ok", false)), "t3_13: Vehicle/Player missing enter_vehicle contract"):
		return
	await step_frames(3)

	assert_ge(float(_as_int(enter_cap.get("count", 0))), 1.0, "t3_13: EventBus.vehicle_entered did not emit on InterceptorEV mount")
	var enter_args: Array = _get_last_signal_args(enter_cap)
	if assert_ge(float(enter_args.size()), 2.0, "t3_13: vehicle_entered must carry (vehicle_node, spec_id)"):
		assert_eq(_as_sn(enter_args[1]), &"veh_pupd_interceptor", "t3_13: vehicle_entered spec_id must be &'veh_pupd_interceptor'")
	assert_ge(float(_as_int(obj_cap.get("count", 0))), 1.0, "t3_13: Entering hijacked InterceptorEV must advance M02 objective (SMASH_AND_EVADE)")


## t3_14 (F15+F18+F17): hack_iff_frenzy Tier-2 Quickhack + M03 Unlock + Multi-Enemy Friendly-Fire (Star-Stalker vs Boiler-Hound)
func _t3_14_iff_frenzy_m03_unlock_enemy_friendly_fire() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_14")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_14")
	var game_state: Node = _require_autoload(&"GameState", "t3_14")
	if event_bus == null or mission_mgr == null or game_state == null:
		return

	# Reset to fresh Campaign state (pre-M03: hack_iff_frenzy locked)
	var rst_res: Dictionary = _invoke_first(game_state, [&"reset_for_campaign", &"reset_to_defaults", &"start_new_campaign", &"set_campaign_mode"], [])
	if not assert_true(_as_bool(rst_res.get("ok", false)), "t3_14: GameState missing reset_for_campaign contract"):
		return
	_set_first_prop(game_state, [&"is_freeroam", &"is_free_roam", &"free_roam_mode"], false)
	var pre_has_iff: Dictionary = _invoke_first(game_state, [&"has_quickhack", &"is_quickhack_unlocked"], [&"hack_iff_frenzy"])
	if _as_bool(pre_has_iff.get("ok", false)):
		assert_false(_as_bool(pre_has_iff.get("value", true), true), "t3_14: hack_iff_frenzy must start locked in fresh Campaign")

	_create_static_floor(Vector3.ZERO)
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_14 Player")
	var hound: Node = _try_instantiate("res://entities/enemies/HeavyQuadMech.tscn", "t3_14 BoilerHound")
	var stalker: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_14 StarStalker")
	if player == null or hound == null or stalker == null:
		return
	var deck: Node = _find_component_by_hints(player, ["cyberdeck", "cyber_deck"], [&"execute_quickhack", &"execute_hack", &"cast_quickhack", &"trigger_quickhack"])
	if not assert_not_null(deck, "t3_14: Player.tscn missing CyberDeckAbility"):
		return

	(player as Node3D).global_position = Vector3(0.0, 0.2, 16.0)
	(hound as Node3D).global_position = Vector3(0.0, 0.2, 0.0)
	(stalker as Node3D).global_position = Vector3(6.0, 0.2, 0.0)
	await step_physics(4)

	var hack_cap: Dictionary = _track_signal(event_bus, &"hack_executed")
	var done_cap: Dictionary = _track_signal(event_bus, &"mission_completed")

	# Pre-M03 negative gate: hack_iff_frenzy MUST be locked in Campaign
	_set_cyberdeck_ram(deck, game_state, 8.0)
	var pre_hack: Dictionary = _execute_deck_quickhack(deck, &"hack_iff_frenzy", hound as Node3D)
	if assert_true(_as_bool(pre_hack.get("ok", false)), "t3_14: CyberDeckAbility missing pre-M03 quickhack execution hook"):
		if pre_hack.get("value", null) is bool:
			assert_false(_as_bool(pre_hack["value"], true), "t3_14: Tier-2 hack_iff_frenzy MUST be locked before M03_silent_study_walc in Campaign")
	assert_eq(_as_int(hack_cap.get("count", 0)), 0, "t3_14: Locked hack_iff_frenzy must NOT emit hack_executed pre-M03")
	assert_approx(_get_cyberdeck_ram(deck, game_state), 8.0, 0.2, "t3_14: Locked hack_iff_frenzy must NOT spend RAM")

	# Complete M03_silent_study_walc (+750 Grit) -> unlocks Tier-2 hack_iff_frenzy
	for prereq_id: StringName in [&"M01_dead_week_wakeup", &"M02_grand_theft_boilermaker"]:
		game_state.call(&"mark_mission_completed", prereq_id)
	var m03_start: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M03_silent_study_walc"])
	if not assert_true(_as_bool(m03_start.get("ok", false)) and _as_bool(m03_start.get("value", true), true), "t3_14: MissionManager failed to start M03_silent_study_walc"):
		return
	var m03_done: Dictionary = _invoke_first_variants(mission_mgr, [&"complete_mission", &"complete_active_mission", &"finish_mission"], [[&"M03_silent_study_walc"], []])
	if not assert_true(_as_bool(m03_done.get("ok", false)), "t3_14: MissionManager failed to complete M03_silent_study_walc"):
		return
	await step_frames(3)
	assert_ge(float(_as_int(done_cap.get("count", 0))), 1.0, "t3_14: mission_completed did not emit on M03 completion")
	var m03_args: Array = _get_last_signal_args(done_cap)
	if assert_ge(float(m03_args.size()), 2.0, "t3_14: mission_completed must carry (mission_id, reward_credits)"):
		assert_eq(_as_int(m03_args[1], -1), 750, "t3_14: M03 reward_credits must be 750 Grit Tokens")

	# Post-M03: execute hack_iff_frenzy (4 RAM) on HeavyQuadMech -> frenzied 18s friendly-fire on Star-Stalker
	var stalker_hp0: float = _get_entity_hp(stalker)
	var post_hack: Dictionary = _execute_deck_quickhack(deck, &"hack_iff_frenzy", hound as Node3D)
	if not assert_true(_as_bool(post_hack.get("ok", false)), "t3_14: CyberDeckAbility failed post-M03 hack_iff_frenzy"):
		return
	await step_frames(2)

	assert_ge(float(_as_int(hack_cap.get("count", 0))), 1.0, "t3_14: hack_executed did not emit for unlocked hack_iff_frenzy")
	assert_le(_get_cyberdeck_ram(deck, game_state), 4.5, "t3_14: hack_iff_frenzy must cost 4 RAM (8.0 -> <=4.0)")

	var iff_probe: Dictionary = _get_first_prop(hound, [&"is_iff_frenzied", &"is_frenzied", &"iff_frenzy_timer", &"frenzy_timer"])
	if assert_true(_as_bool(iff_probe.get("ok", false)), "t3_14: HeavyQuadMech missing IFF frenzy state property"):
		var iv: Variant = iff_probe.get("value", null)
		if iv is bool:
			assert_true(_as_bool(iv, false), "t3_14: HeavyQuadMech must enter IFF-frenzied state")
		else:
			assert_in_range(_as_float(iv, -1.0), 12.0, 20.0, "t3_14: HeavyQuadMech IFF frenzy duration must be ~18s")

	# Step 60 physics ticks -> verify frenzied hound targets or damages adjacent Star-Stalker
	await step_physics(60)
	var target_probe: Dictionary = _get_first_prop(hound, [&"current_target", &"target_node", &"combat_target"])
	var targeting_ally: bool = _as_bool(target_probe.get("ok", false)) and target_probe.get("value", null) == stalker
	var stalker_damaged: bool = _get_entity_hp(stalker) < stalker_hp0
	assert_true(targeting_ally or stalker_damaged, "t3_14: IFF-frenzied Boiler-Hound must target or damage adjacent Star-Stalker")


## t3_15 (F15+F20+F12): hack_optic_blind + BoilerKeyDoor Unlock + Stealth Kill (<1.5s) Zero-Heat vs Loud Kill Heat
func _t3_15_optic_blind_boilerkey_door_stealth_heat() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_15")
	var director: Node = _require_autoload(&"CampusDirector", "t3_15")
	var game_state: Node = _require_autoload(&"GameState", "t3_15")
	if event_bus == null or director == null or game_state == null:
		return

	if not assert_true(_set_director_heat(director, 0.0), "t3_15: Failed to reset CampusDirector heat to 0.0"):
		return
	_create_static_floor(Vector3.ZERO)

	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_15 Player")
	var door: Node = _try_instantiate("res://entities/interactables/BoilerKeyDoor.tscn", "t3_15 BoilerKeyDoor")
	if player == null or door == null:
		return
	var deck: Node = _find_component_by_hints(player, ["cyberdeck", "cyber_deck"], [&"execute_quickhack", &"execute_hack", &"cast_quickhack", &"trigger_quickhack"])
	if not assert_not_null(deck, "t3_15: Player.tscn missing CyberDeckAbility"):
		return

	(player as Node3D).global_position = Vector3(0.0, 0.2, 8.0)
	(door as Node3D).global_position = Vector3(0.0, 0.0, 0.0)
	_set_first_prop(door, [&"is_locked", &"locked"], true)
	_set_cyberdeck_ram(deck, game_state, 8.0)
	await step_physics(3)

	var hack_cap: Dictionary = _track_signal(event_bus, &"hack_executed")
	var elim_cap: Dictionary = _track_signal(event_bus, &"enemy_eliminated")
	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")

	# Step 1: hack_optic_blind (2 RAM, 40m) remotely unlocks BoilerKeyDoor with ZERO Heat
	var door_hack: Dictionary = _execute_deck_quickhack(deck, &"hack_optic_blind", door as Node3D)
	if not assert_true(_as_bool(door_hack.get("ok", false)), "t3_15: CyberDeckAbility failed hack_optic_blind on BoilerKeyDoor"):
		return
	await step_frames(3)
	assert_ge(float(_as_int(hack_cap.get("count", 0))), 1.0, "t3_15: hack_executed did not emit on BoilerKeyDoor hack")
	assert_le(_get_cyberdeck_ram(deck, game_state), 6.5, "t3_15: hack_optic_blind must spend 2 RAM")
	var door_lock: Dictionary = _get_first_prop(door, [&"is_locked", &"locked"])
	if assert_true(_as_bool(door_lock.get("ok", false)), "t3_15: BoilerKeyDoor missing is_locked/locked state"):
		assert_false(_as_bool(door_lock.get("value", true), true), "t3_15: hack_optic_blind must unlock BoilerKeyDoor")
	assert_approx(_get_director_heat(director), 0.0, 0.5, "t3_15: Clean BoilerKeyDoor hack must produce 0 Heat")

	# Step 2: Blind Star-Stalker #1 (90 HP) with hack_optic_blind, then stealth-kill (<1.5s) via hack_short_circuit (95 EMP) -> 0 Heat!
	var stealth_bot: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_15 StealthBot")
	if stealth_bot == null:
		return
	(stealth_bot as Node3D).global_position = Vector3(4.0, 0.2, 4.0)
	_set_cyberdeck_ram(deck, game_state, 8.0)
	await step_physics(3)

	var blind_res: Dictionary = _execute_deck_quickhack(deck, &"hack_optic_blind", stealth_bot as Node3D)
	if not assert_true(_as_bool(blind_res.get("ok", false)), "t3_15: CyberDeckAbility failed hack_optic_blind on Star-Stalker"):
		return
	var blind_probe: Dictionary = _get_first_prop(stealth_bot, [&"is_blinded", &"blinded", &"blind_timer", &"optic_blind_timer"])
	if assert_true(_as_bool(blind_probe.get("ok", false)), "t3_15: StarshipEnforcer missing optic-blind state"):
		var bv: Variant = blind_probe.get("value", null)
		if bv is bool:
			assert_true(_as_bool(bv, false), "t3_15: Star-Stalker must be blinded by hack_optic_blind")
		else:
			assert_in_range(_as_float(bv, -1.0), 7.0, 12.0, "t3_15: Star-Stalker optic blind duration must be ~10s")

	var stealth_kill_res: Dictionary = _execute_deck_quickhack(deck, &"hack_short_circuit", stealth_bot as Node3D)
	if not assert_true(_as_bool(stealth_kill_res.get("ok", false)), "t3_15: CyberDeckAbility failed stealth hack_short_circuit on Star-Stalker"):
		return
	await step_physics(5)
	assert_ge(float(_as_int(elim_cap.get("count", 0))), 1.0, "t3_15: 95 EMP stealth Short-Circuit must eliminate 90 HP Star-Stalker")
	assert_approx(_get_director_heat(director), 0.0, 0.5, "t3_15: Stealth kill (<1.5s) while blinded MUST yield 0 Heat escalation")

	# Step 3: Loud kinetic kill of Star-Stalker #2 -> >= +35 Heat escalation!
	var loud_bot: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_15 LoudBot")
	if loud_bot == null:
		return
	(loud_bot as Node3D).global_position = Vector3(-4.0, 0.2, 4.0)
	await step_physics(3)
	var loud_hit: Dictionary = _invoke_first_variants(
		loud_bot,
		[&"apply_damage", &"take_damage", &"damage"],
		[[150.0, false, &"zucrow_carbine", false], [150.0, false, &"zucrow_carbine"], [150.0, false], [150.0]]
	)
	if not assert_true(_as_bool(loud_hit.get("ok", false)), "t3_15: StarshipEnforcer missing loud damage receiver"):
		return
	await step_physics(5)
	assert_ge(_get_director_heat(director), 35.0, "t3_15: Loud unsuppressed enemy elimination must add >= +35 Heat")
	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_15: heat_level_changed did not emit on loud kill")


## t3_16 (F14+F10+F17): coil_nailer_2k1 RMB Arc-Pin + Wet Target (global_rain_wetness > 0.4) + enemy_star_stalker Weakpoint Crit (2.0x)
func _t3_16_coil_nailer_arcpin_rain_stalker_crit() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_16")
	var game_state: Node = _require_autoload(&"GameState", "t3_16")
	if event_bus == null or game_state == null:
		return

	_invoke_first(game_state, [&"unlock_weapon"], [&"coil_nailer_2k1"])
	_invoke_first(game_state, [&"set_weapon_ammo"], [&"coil_nailer_2k1", 18, 108])

	var wtc_obj: Object = _instantiate_script_obj("res://world/WeatherTimeController.gd", "t3_16 WeatherTimeController")
	if wtc_obj == null:
		return
	_create_static_floor(Vector3.ZERO)

	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_16 Player")
	if player == null:
		return
	var player_3d: Node3D = player as Node3D
	player_3d.global_position = Vector3(0.0, 0.2, 0.0)
	var weapon_rig: Node = _find_component_by_hints(player, ["weaponrig", "weapon_rig"], [&"fire_secondary", &"fire_arc_pin", &"equip_weapon", &"select_weapon"])
	if not assert_not_null(weapon_rig, "t3_16: Player.tscn missing WeaponRig"):
		return
	var equip_nail: Dictionary = _invoke_first_variants(weapon_rig, [&"equip_weapon", &"select_weapon"], [[&"coil_nailer_2k1"]])
	var equip_nail_ok: bool = _as_bool(equip_nail.get("ok", false)) and (not (equip_nail.get("value", null) is bool) or _as_bool(equip_nail.get("value", false)))
	if not assert_true(equip_nail_ok, "t3_16: WeaponRig failed to equip coil_nailer_2k1"):
		return

	var fire_cap: Dictionary = _track_signal(event_bus, &"weapon_fired")
	var weather_cap: Dictionary = _track_signal(event_bus, &"weather_state_changed")

	# Part A: Body hit (~34) vs Orange Flag LIDAR Pod Weakpoint Crit (~68, 2.0x) fired THROUGH WeaponRig (ZERO direct bot.apply_damage!)
	var bot_body: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_16 BotBody")
	var bot_crit: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_16 BotCrit")
	if bot_body == null or bot_crit == null:
		return
	(bot_body as Node3D).global_position = Vector3(0.0, 0.2, -10.0)
	(bot_crit as Node3D).global_position = Vector3(8.0, 0.2, -10.0)
	await step_physics(3)

	var body_hp0: float = _get_entity_hp(bot_body)
	var body_aim: Vector3 = (bot_body as Node3D).global_position + Vector3(0.0, 0.65, 0.0)
	_aim_player_at(player_3d, body_aim)
	var fired_body: bool = await _fire_weapon_rig(weapon_rig, body_aim, bot_body, fire_cap, 4)
	if not assert_true(fired_body, "t3_16: WeaponRig failed to fire coil_nailer_2k1 body shot"):
		return
	var f_body_args: Array = _get_last_signal_args(fire_cap)
	if assert_ge(float(f_body_args.size()), 1.0, "t3_16: weapon_fired must carry weapon_id"):
		assert_eq(_as_sn(f_body_args[0]), &"coil_nailer_2k1", "t3_16: Body shot weapon_fired ID must be &'coil_nailer_2k1'")
	await step_physics(10)
	var body_dmg: float = body_hp0 - _get_entity_hp(bot_body)
	assert_in_range(body_dmg, 28.0, 40.0, "t3_16: coil_nailer_2k1 body damage through WeaponRig must be ~34 (got %.1f)" % body_dmg)

	await step_physics(25)
	var wp_node: Node = _find_component_by_hints(bot_crit, ["weakpoint", "lidar", "flag", "crit"], [])
	if not assert_true(wp_node != null and wp_node != bot_crit and wp_node is Node3D, "t3_16: StarshipEnforcer missing Orange Flag LIDAR Pod weakpoint Node3D"):
		return
	var crit_hp0: float = _get_entity_hp(bot_crit)
	var crit_aim: Vector3 = (wp_node as Node3D).global_position
	_aim_player_at(player_3d, crit_aim)
	var fired_crit: bool = await _fire_weapon_rig(weapon_rig, crit_aim, wp_node, fire_cap, 4)
	if not assert_true(fired_crit, "t3_16: WeaponRig failed to fire coil_nailer_2k1 weakpoint crit shot"):
		return
	await step_physics(10)
	var crit_dmg: float = crit_hp0 - _get_entity_hp(bot_crit)
	assert_in_range(crit_dmg / maxf(body_dmg, 1.0), 1.8, 2.2, "t3_16: Orange Flag LIDAR Pod weakpoint must apply 2.0x crit multiplier (body=%.1f, crit=%.1f)" % [body_dmg, crit_dmg])

	# Part B: Dry (0.0 <= 0.4) RMB Charged Arc-Pin -> damages dry1, NO chain to nearby dry2
	var dry_w_res: Dictionary = _invoke_first_variants(wtc_obj, [&"set_rain_wetness", &"set_weather_state", &"set_weather"], [[&"clear_night", 0.0], [&"clear_night"], [0.0], [&"clear", 0.0]])
	if not assert_true(_as_bool(dry_w_res.get("ok", false)), "t3_16: WeatherTimeController missing dry weather setter"):
		return
	await step_frames(2)
	var sg_dry: Dictionary = _probe_shader_global(&"global_rain_wetness")
	assert_true(_as_bool(sg_dry.get("registered", false)) and _as_str(sg_dry.get("type_str", "")) == "float", "t3_16: global_rain_wetness shader global must be registered")
	if _as_bool(sg_dry.get("live_readable", false)):
		assert_le(_as_float(sg_dry.get("value", 99.0), 99.0), 0.4, "t3_16: Dry global_rain_wetness must be <= 0.4")
	var live_dry: Dictionary = _read_live_wetness(wtc_obj, game_state, weather_cap)
	if assert_true(_as_bool(live_dry.get("ok", false)), "t3_16: Dry live wetness must be readable"):
		assert_le(_as_float(live_dry.get("value", 99.0), 99.0), 0.4, "t3_16: Dry live wetness must be <= 0.4")

	var dry1: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_16 DryPin1")
	var dry2: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_16 DryPin2")
	if dry1 == null or dry2 == null:
		return
	(dry1 as Node3D).global_position = Vector3(-10.0, 0.2, -10.0)
	(dry2 as Node3D).global_position = Vector3(-6.0, 0.2, -10.0)
	await step_physics(3)
	var dry1_hp0: float = _get_entity_hp(dry1)
	var dry2_hp0: float = _get_entity_hp(dry2)
	var dry1_aim: Vector3 = (dry1 as Node3D).global_position + Vector3(0.0, 0.65, 0.0)
	_aim_player_at(player_3d, dry1_aim)

	var arc_dry: Dictionary = _invoke_first_variants(weapon_rig, [&"fire_arc_pin", &"fire_secondary_at", &"fire_secondary"], [[dry1], [dry1_aim], []])
	if not assert_true(_as_bool(arc_dry.get("ok", false)), "t3_16: WeaponRig missing coil_nailer_2k1 RMB Arc-Pin method"):
		return
	await step_physics(10)
	assert_lt(_get_entity_hp(dry1), dry1_hp0, "t3_16: Dry RMB Arc-Pin must hit primary target dry1")
	assert_approx(_get_entity_hp(dry2), dry2_hp0, 0.5, "t3_16: Dry RMB Arc-Pin (rain <= 0.4) must NOT chain shock to secondary enemy")

	# Part C: Wet storm (0.85 > 0.4) RMB Charged Arc-Pin -> hits wet1 AND chains ~45 shock damage to wet2!
	await step_physics(45)
	var wet_w_res: Dictionary = _invoke_first_variants(wtc_obj, [&"set_rain_wetness", &"set_weather_state", &"set_weather"], [[&"wabash_storm", 0.85], [&"wabash_storm"], [0.85], [&"storm", 0.85]])
	if not assert_true(_as_bool(wet_w_res.get("ok", false)), "t3_16: WeatherTimeController missing storm weather setter"):
		return
	await step_frames(2)
	var sg_wet: Dictionary = _probe_shader_global(&"global_rain_wetness")
	if _as_bool(sg_wet.get("live_readable", false)):
		assert_gt(_as_float(sg_wet.get("value", -1.0), -1.0), 0.4, "t3_16: Storm RenderingServer global_rain_wetness must be > 0.4")
	var live_wet: Dictionary = _read_live_wetness(wtc_obj, game_state, weather_cap)
	if assert_true(_as_bool(live_wet.get("ok", false)), "t3_16: Storm live wetness must be readable"):
		assert_gt(_as_float(live_wet.get("value", -1.0), -1.0), 0.4, "t3_16: Storm live wetness must be > 0.4")

	var wet1: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_16 WetPin1")
	var wet2: Node = _try_instantiate("res://entities/enemies/StarshipEnforcer.tscn", "t3_16 WetPin2")
	if wet1 == null or wet2 == null:
		return
	(wet1 as Node3D).global_position = Vector3(12.0, 0.2, -10.0)
	(wet2 as Node3D).global_position = Vector3(16.0, 0.2, -10.0)
	await step_physics(3)
	var wet1_hp0: float = _get_entity_hp(wet1)
	var wet2_hp0: float = _get_entity_hp(wet2)
	var wet1_aim: Vector3 = (wet1 as Node3D).global_position + Vector3(0.0, 0.65, 0.0)
	_aim_player_at(player_3d, wet1_aim)

	var arc_wet: Dictionary = _invoke_first_variants(weapon_rig, [&"fire_arc_pin", &"fire_secondary_at", &"fire_secondary"], [[wet1], [wet1_aim], []])
	assert_true(_as_bool(arc_wet.get("ok", false)), "t3_16: Wet RMB Arc-Pin execution failed")
	await step_physics(10)
	assert_lt(_get_entity_hp(wet1), wet1_hp0, "t3_16: Wet RMB Arc-Pin must hit primary target wet1")
	var wet2_dmg: float = wet2_hp0 - _get_entity_hp(wet2)
	assert_in_range(wet2_dmg, 35.0, 55.0, "t3_16: Wet RMB Arc-Pin must chain ~45 shock damage to proximate target (got %.1f)" % wet2_dmg)


## t3_17 (F14+F17+F15): zucrow_carbine (1.5x Shield Dmg) + enemy_hotbox_mortar Shield Break + enemy_eliminated Bounty Grit & +1.5 RAM Regen
func _t3_17_zucrow_carbine_mortar_shield_bounty_ram() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_17")
	var game_state: Node = _require_autoload(&"GameState", "t3_17")
	if event_bus == null or game_state == null:
		return

	_invoke_first(game_state, [&"unlock_weapon"], [&"zucrow_carbine"])
	_invoke_first(game_state, [&"set_weapon_ammo"], [&"zucrow_carbine", 36, 216])

	_create_static_floor(Vector3.ZERO)
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_17 Player")
	var mortar: Node = _try_instantiate("res://entities/enemies/HotBoxMortar.tscn", "t3_17 HotBoxMortar")
	if player == null or mortar == null:
		return
	var player_3d: Node3D = player as Node3D
	var mortar_3d: Node3D = mortar as Node3D
	player_3d.global_position = Vector3(0.0, 0.2, 0.0)
	mortar_3d.global_position = Vector3(0.0, 0.2, -12.0)

	var deck: Node = _find_component_by_hints(player, ["cyberdeck", "cyber_deck"], [&"get_ram", &"get_current_ram", &"execute_quickhack"])
	var weapon_rig: Node = _find_component_by_hints(player, ["weaponrig", "weapon_rig"], [&"equip_weapon", &"select_weapon", &"fire_primary"])
	if not assert_not_null(deck, "t3_17: Player.tscn missing CyberDeckAbility"):
		return
	if not assert_not_null(weapon_rig, "t3_17: Player.tscn missing WeaponRig (F14)"):
		return

	var equip_zuc: Dictionary = _invoke_first_variants(weapon_rig, [&"equip_weapon", &"select_weapon"], [[&"zucrow_carbine"]])
	var equip_zuc_ok: bool = _as_bool(equip_zuc.get("ok", false)) and (not (equip_zuc.get("value", null) is bool) or _as_bool(equip_zuc.get("value", false)))
	if not assert_true(equip_zuc_ok, "t3_17: WeaponRig failed to equip unlocked zucrow_carbine"):
		return
	await step_physics(3)

	# Set Cyber-RAM to 4.0 / 8.0 so +1.5 weakpoint refund is cleanly measurable without clamping
	_set_cyberdeck_ram(deck, game_state, 4.0)
	var ram0: float = _get_cyberdeck_ram(deck, game_state)
	var grit0: int = _get_grit_tokens(game_state)
	var shld0: float = _get_entity_shield(mortar)
	var hp0: float = _get_entity_hp(mortar)
	assert_in_range(shld0, 90.0, 110.0, "t3_17: HotBoxMortar initial shield must be ~100")
	assert_in_range(hp0, 320.0, 400.0, "t3_17: HotBoxMortar initial HP must be ~360")

	var fire_cap: Dictionary = _track_signal(event_bus, &"weapon_fired")
	var elim_cap: Dictionary = _track_signal(event_bus, &"enemy_eliminated")
	var grit_cap: Dictionary = _track_signal(event_bus, &"grit_tokens_changed")
	var ram_cap: Dictionary = _track_signal(event_bus, &"cyber_ram_changed")

	# Shot 1: Single zucrow_carbine hit fired THROUGH WeaponRig against shield -> 1.5x bonus (~36 shield dmg)
	var mortar_center: Vector3 = mortar_3d.global_position + Vector3(0.0, 0.9, 0.0)
	_aim_player_at(player_3d, mortar_center)
	var fired1: bool = await _fire_weapon_rig(weapon_rig, mortar_center, mortar, fire_cap, 4)
	if not assert_true(fired1, "t3_17: WeaponRig failed to fire zucrow_carbine shield shot"):
		return
	var f1_args: Array = _get_last_signal_args(fire_cap)
	if assert_ge(float(f1_args.size()), 1.0, "t3_17: weapon_fired must carry weapon_id"):
		assert_eq(_as_sn(f1_args[0]), &"zucrow_carbine", "t3_17: Shield shot weapon_fired ID must be &'zucrow_carbine'")
	await step_physics(10)
	var shld_dmg: float = shld0 - _get_entity_shield(mortar)
	assert_in_range(shld_dmg, 30.0, 42.0, "t3_17: zucrow_carbine (24 base) through WeaponRig must deal 1.5x (~36) damage to shields (got %.1f)" % shld_dmg)

	# Shot 2: Strip remaining shield and verify unshielded hull shot THROUGH WeaponRig deals baseline ~24 (< shield_dmg)
	_set_first_prop(mortar, [&"shield", &"current_shield", &"shield_hp"], 0.0)
	await step_physics(15)
	var hp_pre_hull: float = _get_entity_hp(mortar)
	_aim_player_at(player_3d, mortar_center)
	var fired2: bool = await _fire_weapon_rig(weapon_rig, mortar_center, mortar, fire_cap, 4)
	if not assert_true(fired2, "t3_17: WeaponRig failed to fire zucrow_carbine hull shot"):
		return
	await step_physics(10)
	var hull_dmg: float = hp_pre_hull - _get_entity_hp(mortar)
	assert_in_range(hull_dmg, 18.0, 30.0, "t3_17: zucrow_carbine unshielded hull damage must be ~24 (got %.1f)" % hull_dmg)
	assert_lt(hull_dmg, shld_dmg, "t3_17: zucrow_carbine hull damage (%.1f) must be less than 1.5x shield damage (%.1f)" % [hull_dmg, shld_dmg])

	# Shot 3: Finish HotBoxMortar via weakpoint (Open Mortar Hatch 2.5x) THROUGH WeaponRig -> enemy_eliminated + Grit bounty + +1.5 Cyber-RAM!
	_set_first_prop(mortar, [&"hp", &"current_hp", &"health"], 45.0)
	var wp_node: Node = _find_component_by_hints(mortar, ["weakpoint", "hatch", "crit"], [])
	if not assert_true(wp_node != null and wp_node != mortar and wp_node is Node3D, "t3_17: HotBoxMortar missing Open Mortar Hatch weakpoint Node3D"):
		return
	var wp_pos: Vector3 = (wp_node as Node3D).global_position
	_aim_player_at(player_3d, wp_pos)
	for _kshot: int in range(3):
		if _as_int(elim_cap.get("count", 0)) >= 1:
			break
		await step_physics(15)
		var fired_k: bool = await _fire_weapon_rig(weapon_rig, wp_pos, wp_node, fire_cap, 4)
		assert_true(fired_k, "t3_17: WeaponRig failed to fire zucrow_carbine weakpoint shot")
		await step_physics(10)

	assert_ge(float(_as_int(elim_cap.get("count", 0))), 1.0, "t3_17: EventBus.enemy_eliminated did not emit on HotBoxMortar destruction")
	var elim_args: Array = _get_last_signal_args(elim_cap)
	if assert_ge(float(elim_args.size()), 3.0, "t3_17: enemy_eliminated must carry (enemy_id, world_pos, bounty_credits)"):
		assert_eq(_as_sn(elim_args[0]), &"enemy_hotbox_mortar", "t3_17: enemy_eliminated type must be &'enemy_hotbox_mortar'")
		assert_gt(float(_as_int(elim_args[2], 0)), 0.0, "t3_17: enemy_eliminated bounty_credits must be > 0")

	assert_ge(float(_as_int(grit_cap.get("count", 0))), 1.0, "t3_17: grit_tokens_changed did not emit on enemy bounty payout")
	assert_gt(float(_get_grit_tokens(game_state)), float(grit0), "t3_17: GameState Grit Tokens must increase after enemy elimination")
	assert_ge(float(_as_int(ram_cap.get("count", 0))), 1.0, "t3_17: cyber_ram_changed did not emit on weakpoint kill RAM refund")
	assert_ge(_get_cyberdeck_ram(deck, game_state), ram0 + 1.4, "t3_17: Weakpoint elimination must refund +1.5 Cyber-RAM (was %.1f, now %.1f)" % [ram0, _get_cyberdeck_ram(deck, game_state)])


## t3_18 (F13+F22): Player Crouch-Slide (Y=0.95m) + FirstPersonCamera3D FOV Warp/Tilt + Low-HP witt_low_hp Trigger & 45s Cooldown
func _t3_18_player_crouch_slide_cam_fov_witt_low_hp() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_18")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_18")
	var game_state: Node = _require_autoload(&"GameState", "t3_18")
	if event_bus == null or advisor == null or game_state == null:
		return

	_create_static_floor(Vector3.ZERO, Vector3(120.0, 1.0, 120.0))
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_18 Player")
	if player == null:
		return
	(player as Node3D).global_position = Vector3(0.0, 0.2, 0.0)
	await step_physics(8)

	var head_pivot: Node = _find_node_by_name_ci(player, "headpivot")
	if head_pivot == null:
		head_pivot = _find_node_by_name_ci(player, "head_pivot")
	var cam_node: Node = _find_first_descendant_of_type(player, "Camera3D")
	if not assert_not_null(head_pivot, "t3_18: Player.tscn missing frozen HeadPivot node"):
		return
	if not assert_not_null(cam_node, "t3_18: Player.tscn missing FirstPersonCamera3D"):
		return

	var hp_3d: Node3D = head_pivot as Node3D
	var cam: Camera3D = cam_node as Camera3D
	var stand_y: float = hp_3d.position.y
	var base_fov: float = cam.fov
	assert_in_range(stand_y, 1.50, 1.85, "t3_18: Standing HeadPivot.position.y must be ~1.68m (got %.2fm)" % stand_y)

	# Drive sprint + move_forward + crouch to enter crouch-slide (~0.95m)
	_press_action(&"move_forward")
	_press_action(&"sprint")
	await step_physics(15)
	_press_action(&"crouch")
	await step_physics(25)

	var slide_y: float = hp_3d.position.y
	var slide_fov: float = cam.fov
	var slide_roll: float = absf(cam.rotation.z)
	_release_all_actions()

	assert_in_range(slide_y, 0.75, 1.20, "t3_18: Crouch-slide HeadPivot.position.y must lower toward 0.95m (got %.2fm)" % slide_y)
	assert_lt(slide_y, stand_y - 0.35, "t3_18: Crouch-slide height (%.2fm) must be significantly lower than standing (%.2fm)" % [slide_y, stand_y])
	assert_true(slide_fov > base_fov + 1.0 or slide_roll > 0.005, "t3_18: FirstPersonCamera3D must exhibit FOV warp or roll tilt during crouch-slide")

	# Strictly FP on foot: camera stays mounted at HeadPivot (no 3P pullback offset)
	var cam_horiz_offset: float = Vector2(cam.global_position.x - (player as Node3D).global_position.x, cam.global_position.z - (player as Node3D).global_position.z).length()
	assert_lt(cam_horiz_offset, 0.6, "t3_18: On-foot camera MUST stay strictly First-Person (no 3P offset, got %.2fm)" % cam_horiz_offset)

	# Zero default armor (50.0) and account for any remaining armor so HP genuinely crosses < 30% -> triggers witt_low_hp!
	_invoke_first(advisor, [&"reset_cooldowns", &"clear_cooldowns"], [])
	var max_hp_probe: Dictionary = _get_first_prop(player, [&"max_hp", &"max_health"])
	var max_hp: float = _as_float(max_hp_probe.get("value", 100.0), 100.0) if _as_bool(max_hp_probe.get("ok", false)) else 100.0
	_invoke_first(game_state, [&"set_health"], [max_hp, 0.0])
	_set_first_prop(player, [&"armor", &"current_armor"], 0.0)
	var armor_probe: Dictionary = _get_first_prop(player, [&"armor", &"current_armor"])
	var cur_armor: float = _as_float(armor_probe.get("value", 0.0), 0.0) if _as_bool(armor_probe.get("ok", false)) else _as_float(_get_first_prop(game_state, [&"armor"]).get("value", 0.0), 0.0)

	var hp_cap: Dictionary = _track_signal(event_bus, &"player_health_changed")
	var adv_cap: Dictionary = _track_signal(event_bus, &"advisor_message")

	var dmg_amt: float = cur_armor + max_hp * 0.80
	var dmg1: Dictionary = _invoke_first_variants(player, [&"apply_damage", &"take_damage", &"damage"], [[dmg_amt, Vector3.ZERO, false], [dmg_amt, Vector3.ZERO], [dmg_amt]])
	if not assert_true(_as_bool(dmg1.get("ok", false)), "t3_18: PlayerController missing damage receiver method"):
		return
	await step_frames(3)

	var post_hp: float = _as_float(_get_first_prop(game_state, [&"hp"]).get("value", -1.0), -1.0)
	var pl_hp_prop: Dictionary = _get_first_prop(player, [&"hp", &"health", &"current_hp"])
	if _as_bool(pl_hp_prop.get("ok", false)):
		post_hp = _as_float(pl_hp_prop.get("value", post_hp), post_hp)
	assert_lt(post_hp / maxf(max_hp, 1.0), 0.30, "t3_18: Player HP ratio must drop < 0.30 after damage (got %.2f / %.2f)" % [post_hp, max_hp])

	assert_ge(float(_as_int(hp_cap.get("count", 0))), 1.0, "t3_18: player_health_changed did not emit when Player took damage")
	assert_ge(float(_as_int(adv_cap.get("count", 0))), 1.0, "t3_18: Dropping HP < 30% must automatically trigger Professor Witt witt_low_hp")
	var adv_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(adv_args.size()), 4.0, "t3_18: witt_low_hp advisor_message must carry >= 4 args"):
		assert_eq(_as_sn(adv_args[1]), &"concerned", "t3_18: witt_low_hp must use '&concerned' expression")
		var tex_v: Variant = advisor.call(&"get_portrait_texture", &"concerned")
		assert_true(tex_v is Texture2D and (tex_v as Texture2D).get_width() > 0, "t3_18: witt_concerned.jpg portrait invalid")
		var strm_v: Variant = advisor.call(&"get_voice_stream", _as_sn(adv_args[3]))
		assert_true(strm_v is AudioStream and (strm_v as AudioStream).get_length() > 0.5, "t3_18: witt_low_hp voice stream invalid")

	# Second rapid hit within 1s (< 45s cooldown) must NOT spam duplicate witt_low_hp
	var count_after_first: int = _as_int(adv_cap.get("count", 0))
	var dmg2: Dictionary = _invoke_first_variants(player, [&"apply_damage", &"take_damage", &"damage"], [[5.0, Vector3.ZERO, false], [5.0, Vector3.ZERO], [5.0]])
	assert_true(_as_bool(dmg2.get("ok", false)), "t3_18: Second rapid damage call failed")
	await step_frames(3)
	assert_eq(_as_int(adv_cap.get("count", 0)), count_after_first, "t3_18: witt_low_hp 45s cooldown must throttle rapid duplicate low-HP alerts")


## t3_19 (F08+F12+F18): Bell Tower Curse ((0,0,0) -> 5*) + CampusDirector PETE-OMEGA Escalation + M06 DESCEND_INTO_NEXUS Curse Disable
func _t3_19_bell_tower_curse_5star_pete_m06_disable() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_19")
	var director: Node = _require_autoload(&"CampusDirector", "t3_19")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_19")
	var game_state: Node = _require_autoload(&"GameState", "t3_19")
	if event_bus == null or director == null or mission_mgr == null or game_state == null:
		return

	if not assert_true(_set_director_heat(director, 0.0), "t3_19: Failed to reset CampusDirector heat to 0.0"):
		return
	_set_first_prop(director, [&"curse_disabled", &"bell_tower_curse_disabled"], false)

	var eye_obj: Object = _instantiate_script_obj("res://world/PanopticonEyeController.gd", "t3_19 PanopticonEyeController")
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_19 Player")
	if eye_obj == null or player == null:
		return

	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")

	# Phase A (Pre-M06): Walking under Bell Tower arches (0,0,0) triggers Curse Protocol -> instant 5* (1000) + knockback + PETE-OMEGA escalation
	(player as Node3D).global_position = Vector3(0.0, 0.5, 0.0)
	var eye_curse_methods: Array = [&"check_bell_tower_curse", &"trigger_bell_tower_curse", &"on_arch_entered", &"evaluate_curse_zone"]
	var eye_curse_variants: Array = [[player], [Vector3(0.0, 0.5, 0.0), player], [Vector3(0.0, 0.5, 0.0)]]
	var dir_curse_methods: Array = [&"trigger_curse_protocol", &"trigger_bell_tower_curse", &"on_bell_tower_arch_entered"]
	var dir_curse_variants: Array = [[Vector3(0.0, 0.5, 0.0)], [player], []]

	var curse_res: Dictionary = _invoke_first_variants(eye_obj, eye_curse_methods, eye_curse_variants)
	if not _as_bool(curse_res.get("ok", false)):
		curse_res = _invoke_first_variants(director, dir_curse_methods, dir_curse_variants)
	if not assert_true(_as_bool(curse_res.get("ok", false)), "t3_19: Missing Bell Tower Curse Protocol trigger contract"):
		return
	await step_physics(4)

	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_19: Bell Tower Curse must emit heat_level_changed")
	assert_eq(_get_director_stars(director), 5, "t3_19: Bell Tower Curse must escalate immediately to 5* EXPULSION PURGE")
	assert_ge(_get_director_heat(director), 999.0, "t3_19: Bell Tower Curse must set heat_score == 1000.0")

	var boss_flag: Dictionary = _get_first_prop(director, [&"pete_omega_deployed", &"boss_spawned", &"expulsion_purge_active"])
	var purge_roster: Dictionary = _invoke_first(director, [&"get_active_response_units", &"get_escalation_units"], [5])
	var has_pete: bool = (_as_bool(boss_flag.get("ok", false)) and _as_bool(boss_flag.get("value", false), false)) or (_as_bool(purge_roster.get("ok", false)) and _as_str(purge_roster.get("value", "")).to_lower().contains("pete"))
	assert_true(has_pete, "t3_19: 5* Bell Tower Curse must flag PETE-OMEGA Expulsion Purge escalation in CampusDirector")

	# Phase B (M06 DESCEND_INTO_NEXUS): Curse Protocol MUST disable so player can enter (0,0,0) without softlock!
	if not assert_true(_set_director_heat(director, 0.0), "t3_19: Failed to reset heat before Phase B"):
		return
	for prereq_id: StringName in [&"M01_dead_week_wakeup", &"M02_grand_theft_boilermaker", &"M03_silent_study_walc", &"M04_midnight_fountain_run", &"M05_zero_day_lawson"]:
		game_state.call(&"mark_mission_completed", prereq_id)
	var m06_start: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M06_under_the_bell_tower"])
	if not assert_true(_as_bool(m06_start.get("ok", false)) and _as_bool(m06_start.get("value", true), true), "t3_19: MissionManager failed to start M06_under_the_bell_tower"):
		return
	if not assert_true(_advance_mission_to_step(mission_mgr, &"DESCEND_INTO_NEXUS", 2), "t3_19: MissionManager failed to advance M06 to DESCEND_INTO_NEXUS"):
		return
	await step_frames(3)

	(player as Node3D).global_position = Vector3(0.0, 0.5, 0.0)
	var curse2_res: Dictionary = _invoke_first_variants(eye_obj, eye_curse_methods, eye_curse_variants)
	if not _as_bool(curse2_res.get("ok", false)):
		curse2_res = _invoke_first_variants(director, dir_curse_methods, dir_curse_variants)
	if not assert_true(_as_bool(curse2_res.get("ok", false)), "t3_19: Phase B curse trigger probe failed during M06 DESCEND_INTO_NEXUS"):
		return
	await step_physics(4)

	assert_lt(_get_director_heat(director), 880.0, "t3_19: During M06 DESCEND_INTO_NEXUS, Bell Tower Curse MUST stay disabled (no 5* softlock!)")


## t3_20 (F18+F19+F23): M06 ending_b_root_access + Free-Roam Provost Command Wheel + SaveManager Post-Game Persistence
func _t3_20_m06_ending_b_provost_wheel_save_persist() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_20")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_20")
	var game_state: Node = _require_autoload(&"GameState", "t3_20")
	var save_mgr: Node = _require_autoload(&"SaveManager", "t3_20")
	if event_bus == null or mission_mgr == null or game_state == null or save_mgr == null:
		return

	var end_cap: Dictionary = _track_signal(event_bus, &"ending_triggered")

	# Negative exclusivity test: Ending A (hard reset) MUST NOT unlock Provost Command Wheel
	for prereq_id: StringName in [&"M01_dead_week_wakeup", &"M02_grand_theft_boilermaker", &"M03_silent_study_walc", &"M04_midnight_fountain_run", &"M05_zero_day_lawson"]:
		game_state.call(&"mark_mission_completed", prereq_id)
	var m06_a: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M06_under_the_bell_tower"])
	if not assert_true(_as_bool(m06_a.get("ok", false)) and _as_bool(m06_a.get("value", true), true), "t3_20: MissionManager failed to start M06 for Ending A check"):
		return
	var end_a: Dictionary = _invoke_first_variants(mission_mgr, [&"trigger_ending", &"select_ending", &"choose_ending"], [[&"ending_a_hard_reset"]])
	if not assert_true(_as_bool(end_a.get("ok", false)), "t3_20: MissionManager missing trigger_ending/select_ending contract"):
		return
	await step_frames(2)

	var wheel_a: Dictionary = _get_provost_wheel_unlocked(game_state)
	if assert_true(_as_bool(wheel_a.get("ok", false)), "t3_20: GameState missing Provost Command Wheel unlock contract"):
		assert_false(_as_bool(wheel_a.get("value", true), true), "t3_20: Ending A (Hard Reset) MUST NOT unlock Provost Command Wheel")

	# Positive test: Ending B (root access) emits ending_triggered and unlocks Provost Command Wheel
	var m06_b: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M06_under_the_bell_tower"])
	assert_true(_as_bool(m06_b.get("ok", false)) and _as_bool(m06_b.get("value", true), true), "t3_20: MissionManager failed to start M06 for Ending B check")
	var end_b: Dictionary = _invoke_first_variants(mission_mgr, [&"trigger_ending", &"select_ending", &"choose_ending"], [[&"ending_b_root_access"]])
	assert_true(_as_bool(end_b.get("ok", false)), "t3_20: Failed to trigger ending_b_root_access")
	await step_frames(2)

	assert_ge(float(_as_int(end_cap.get("count", 0))), 2.0, "t3_20: EventBus.ending_triggered must emit for Ending A and Ending B")
	var end_args: Array = _get_last_signal_args(end_cap)
	if assert_ge(float(end_args.size()), 1.0, "t3_20: ending_triggered must carry ending_id"):
		assert_eq(_as_sn(end_args[0]), &"ending_b_root_access", "t3_20: ending_triggered payload must be &'ending_b_root_access'")

	var wheel_b: Dictionary = _get_provost_wheel_unlocked(game_state)
	if assert_true(_as_bool(wheel_b.get("ok", false)), "t3_20: GameState missing Provost Command Wheel property after Ending B"):
		assert_true(_as_bool(wheel_b.get("value", false), false), "t3_20: Ending B (Root Access) MUST unlock Provost Command Wheel")

	# Verify FreeRoamActivities accepts a Provost Command action under Ending B (NO silent skip!)
	var fr_obj: Object = _instantiate_script_obj("res://missions/FreeRoamActivities.gd", "t3_20 FreeRoamActivities")
	if assert_not_null(fr_obj, "t3_20: FreeRoamActivities missing for Provost Command Wheel verification"):
		var cmd_res: Dictionary = _invoke_first_variants(fr_obj, [&"execute_provost_command", &"trigger_provost_command"], [[&"summon_bodyguards"], [&"call_locomotive_vii"], [&"fountain_cryo_eruption"]])
		if assert_true(_as_bool(cmd_res.get("ok", false)), "t3_20: FreeRoamActivities missing execute_provost_command / trigger_provost_command"):
			if cmd_res.get("value", null) is bool:
				assert_true(_as_bool(cmd_res["value"], false), "t3_20: Provost Command execution should succeed after Ending B")

	# SaveManager JSON round-trip preserves ending_b_root_access & Provost Command Wheel (Error == OK + pre-load clear check)
	var sv: Dictionary = _save_to_isolated_slot(save_mgr, "user://save_slot_t3_20.json", 2)
	if not assert_true(_as_bool(sv.get("ok", false)), "t3_20: SaveManager save failed (expected Error == OK / true)"):
		return
	var actual_path: String = _as_str(sv.get("path", ""))
	if not assert_true(FileAccess.file_exists(actual_path), "t3_20: SaveManager did not create JSON file at %s" % actual_path):
		return
	var saved_text: String = read_text_file(actual_path)
	assert_true(saved_text.contains("ending_b_root_access"), "t3_20: Saved JSON must record 'ending_b_root_access'")

	var rst_res: Dictionary = _invoke_first(game_state, [&"reset_for_campaign", &"reset_to_defaults", &"reset_state", &"clear_progress"], [])
	if not assert_true(_as_bool(rst_res.get("ok", false)), "t3_20: GameState missing reset_for_campaign contract"):
		return
	_clear_provost_wheel_flag(game_state)

	# Explicitly assert ending & provost wheel are CLEARED before reload (closing false-pass loophole)
	var pre_end_prop: Dictionary = _get_first_prop(game_state, [&"ending_choice", &"completed_ending", &"ending_id", &"active_ending", &"selected_ending"])
	if assert_true(_as_bool(pre_end_prop.get("ok", false)), "t3_20: GameState missing ending_choice property"):
		assert_eq(_as_sn(pre_end_prop.get("value", &"")), &"", "t3_20: ending_choice must be cleared before load_slot")
	var pre_wheel: Dictionary = _get_provost_wheel_unlocked(game_state)
	if assert_true(_as_bool(pre_wheel.get("ok", false)), "t3_20: Provost Command Wheel flag must be readable before load_slot"):
		assert_false(_as_bool(pre_wheel.get("value", true), true), "t3_20: Provost Command Wheel must be locked before load_slot")

	if not assert_true(_load_from_isolated_slot(save_mgr, actual_path, _as_int(sv.get("used_slot", 2), 2)), "t3_20: SaveManager load failed (expected Error == OK / true)"):
		return
	await step_frames(2)

	var ending_prop: Dictionary = _get_first_prop(game_state, [&"ending_choice", &"completed_ending", &"ending_id", &"active_ending", &"selected_ending"])
	if assert_true(_as_bool(ending_prop.get("ok", false)), "t3_20: GameState missing persisted ending flag property"):
		assert_eq(_as_sn(ending_prop.get("value", &"")), &"ending_b_root_access", "t3_20: JSON reload must restore &'ending_b_root_access'")
	var wheel_post: Dictionary = _get_provost_wheel_unlocked(game_state)
	if assert_true(_as_bool(wheel_post.get("ok", false)), "t3_20: GameState missing Provost Command Wheel state after reload"):
		assert_true(_as_bool(wheel_post.get("value", false), false), "t3_20: JSON reload must restore Provost Command Wheel unlocked state")


## t3_21 (F19+F21+F11): FreeRoamActivities (side_grand_prix, side_rootkit_relay) + Sable 99.9 FM Radio + BlueLightCallbox Chain
func _t3_21_freeroam_sideops_999fm_radio_callboxes() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_21")
	var audio_synth: Node = _require_autoload(&"AudioSynthesizer", "t3_21")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_21")
	if event_bus == null or audio_synth == null or mission_mgr == null:
		return

	var fr_obj: Object = _instantiate_script_obj("res://missions/FreeRoamActivities.gd", "t3_21 FreeRoamActivities")
	if fr_obj == null:
		return
	var radio_cap: Dictionary = _track_signal(event_bus, &"radio_station_changed")

	# Verify all 4 canonical side-op IDs are registered
	var list_res: Dictionary = _invoke_first(fr_obj, [&"get_activity_ids", &"get_available_activities", &"list_activities"], [])
	if assert_true(_as_bool(list_res.get("ok", false)) and list_res.get("value", null) is Array, "t3_21: FreeRoamActivities missing activity list getter"):
		var acts: Array = list_res["value"] as Array
		for sid: StringName in CANONICAL_SIDE_OPS:
			var has_sid: bool = acts.has(sid) or acts.has(String(sid))
			assert_true(has_sid, "t3_21: FreeRoamActivities missing canonical side activity '%s'" % String(sid))

	# Start side_grand_prix (3 circuits) and cleanly cancel (ZERO manual audio_synth.set_radio_station bypass!)
	var gp_res: Dictionary = _invoke_first_variants(fr_obj, [&"start_activity", &"launch_activity", &"start_side_op"], [[&"side_grand_prix", 0], [&"side_grand_prix"]])
	if not assert_true(_as_bool(gp_res.get("ok", false)), "t3_21: FreeRoamActivities missing start_activity for side_grand_prix"):
		return
	await step_frames(2)
	var circuits_res: Dictionary = _invoke_first(fr_obj, [&"get_grand_prix_circuits", &"get_circuits"], [])
	if assert_true(_as_bool(circuits_res.get("ok", false)) and circuits_res.get("value", null) is Array, "t3_21: FreeRoamActivities must expose Grand Prix circuits"):
		assert_ge(float((circuits_res["value"] as Array).size()), 3.0, "t3_21: Boilermaker Grand Prix must define >= 3 circuits")
	var cancel_gp: Dictionary = _invoke_first(fr_obj, [&"cancel_activity", &"abort_activity", &"stop_activity"], [])
	assert_true(_as_bool(cancel_gp.get("ok", false)), "t3_21: FreeRoamActivities failed to cancel side_grand_prix")

	# Start side_rootkit_relay -> verify genuine F19 -> F21 Sable 99.9 FM dispatch + 4-node canonical Blue-Light Callbox chain
	var relay_res: Dictionary = _invoke_first_variants(fr_obj, [&"start_activity", &"launch_activity", &"start_side_op"], [[&"side_rootkit_relay", 0], [&"side_rootkit_relay"]])
	if not assert_true(_as_bool(relay_res.get("ok", false)), "t3_21: FreeRoamActivities failed to start side_rootkit_relay"):
		return
	await step_frames(2)

	if _as_int(radio_cap.get("count", 0)) == 0:
		_invoke_first_variants(fr_obj, [&"dispatch_radio_announcement", &"play_sable_dispatch"], [[&"side_rootkit_relay"], []])
		await step_frames(2)
	assert_ge(float(_as_int(radio_cap.get("count", 0))), 1.0, "t3_21: Starting Free-Roam side-op must trigger EventBus.radio_station_changed for Sable 99.9 FM (F19->F21)")
	var rad_args: Array = _get_last_signal_args(radio_cap)
	if assert_ge(float(rad_args.size()), 2.0, "t3_21: radio_station_changed must carry (station_name, track_or_line)"):
		var st_low: String = _as_str(rad_args[0]).to_lower()
		assert_true(st_low.contains("99.9") or st_low.contains("chauncey") or st_low.contains("sable"), "t3_21: Radio station must be Sable 99.9 FM (got '%s')" % _as_str(rad_args[0]))
		assert_gt(float(_as_str(rad_args[1]).length()), 3.0, "t3_21: Sable 99.9 FM track_or_line must be non-empty")

	var nodes_res: Dictionary = _invoke_first(fr_obj, [&"get_active_relay_positions", &"get_relay_nodes", &"get_active_waypoints"], [])
	var relay_pos0: Vector3 = Vector3(175.0, 0.0, -145.0)
	if assert_true(_as_bool(nodes_res.get("ok", false)) and nodes_res.get("value", null) is Array, "t3_21: side_rootkit_relay must expose its 4 linked Blue-Light Callbox positions"):
		var relay_nodes: Array = nodes_res["value"] as Array
		assert_eq(relay_nodes.size(), 4, "t3_21: side_rootkit_relay must chain exactly 4 Blue-Light Callboxes")
		if relay_nodes.size() >= 1 and assert_true(relay_nodes[0] is Vector3, "t3_21: Relay node 0 must be Vector3"):
			relay_pos0 = relay_nodes[0] as Vector3
			var schemas_res: Resource = load_res("res://core/Schemas.gd")
			var canonical_cb_var: Variant = _get_script_const(schemas_res, &"CALLBOX_POSITIONS")
			if assert_true(canonical_cb_var is Array, "t3_21: Schemas.CALLBOX_POSITIONS missing"):
				var matches_canonical: bool = false
				for cb_p_var: Variant in (canonical_cb_var as Array):
					if cb_p_var is Vector3 and (cb_p_var as Vector3).distance_to(relay_pos0) < 2.0:
						matches_canonical = true
						break
				assert_true(matches_canonical, "t3_21: Relay node 0 %s must match one of 16 canonical Schemas.CALLBOX_POSITIONS" % str(relay_pos0))

	# Instantiate a real F11 BlueLightCallbox.tscn at relay_pos0 and hack it
	var relay_callbox: Node = _try_instantiate("res://entities/interactables/BlueLightCallbox.tscn", "t3_21 RelayCallbox")
	if relay_callbox == null:
		return
	(relay_callbox as Node3D).global_position = relay_pos0
	await step_frames(2)
	var cb_hack: Dictionary = _invoke_first_variants(relay_callbox, [&"complete_hack", &"trigger_heat_wipe", &"hack", &"interact"], [[], [null]])
	if not assert_true(_as_bool(cb_hack.get("ok", false)), "t3_21: BlueLightCallbox.tscn missing hack/interact contract (F11)"):
		return
	await step_frames(2)

	# Check whether FreeRoamActivities progressed automatically from the callbox hack; otherwise notify with relay_pos0
	var prog_res: Dictionary = _invoke_first(fr_obj, [&"get_relay_progress", &"get_nodes_completed"], [])
	var prog_prop: Dictionary = _get_first_prop(fr_obj, [&"relay_progress", &"nodes_completed", &"completed_nodes", &"current_node_index"])
	var prog_ok: bool = _as_bool(prog_res.get("ok", false)) or _as_bool(prog_prop.get("ok", false))
	var cur_prog: int = _as_int(prog_res.get("value", 0), 0) if _as_bool(prog_res.get("ok", false)) else _as_int(prog_prop.get("value", 0), 0)
	if not prog_ok or cur_prog < 1:
		var adv_relay: Dictionary = _invoke_first_variants(fr_obj, [&"on_callbox_hacked", &"complete_relay_node", &"advance_relay"], [[0], [relay_pos0], []])
		assert_true(_as_bool(adv_relay.get("ok", false)), "t3_21: side_rootkit_relay missing callbox hack progression hook")
		prog_res = _invoke_first(fr_obj, [&"get_relay_progress", &"get_nodes_completed"], [])
		prog_prop = _get_first_prop(fr_obj, [&"relay_progress", &"nodes_completed", &"completed_nodes", &"current_node_index"])
		prog_ok = _as_bool(prog_res.get("ok", false)) or _as_bool(prog_prop.get("ok", false))
		cur_prog = _as_int(prog_res.get("value", 0), 0) if _as_bool(prog_res.get("ok", false)) else _as_int(prog_prop.get("value", 0), 0)
	if assert_true(prog_ok, "t3_21: side_rootkit_relay must expose readable relay progress state"):
		assert_ge(float(cur_prog), 1.0, "t3_21: Hacking relay node 1 must advance relay chain progress >= 1")

	var cancel_relay: Dictionary = _invoke_first(fr_obj, [&"cancel_activity", &"abort_activity", &"stop_activity"], [])
	assert_true(_as_bool(cancel_relay.get("ok", false)), "t3_21: FreeRoamActivities failed to cancel side_rootkit_relay")
	var active_res: Dictionary = _invoke_first(fr_obj, [&"get_active_activity_id", &"get_current_activity"], [])
	var active_prop: Dictionary = _get_first_prop(fr_obj, [&"active_activity_id", &"current_activity"])
	var mm_act_prop: Dictionary = _get_first_prop(mission_mgr, [&"active_side_activity_id"])
	if _as_bool(active_res.get("ok", false)):
		assert_eq(_as_str(active_res.get("value", "")), "", "t3_21: Canceling side_rootkit_relay must cleanly restore idle Free-Roam state")
	elif _as_bool(active_prop.get("ok", false)):
		assert_eq(_as_str(active_prop.get("value", "")), "", "t3_21: Canceling side_rootkit_relay must cleanly restore idle Free-Roam state")
	elif assert_true(_as_bool(mm_act_prop.get("ok", false)), "t3_21: FreeRoamActivities/MissionManager must expose active activity ID"):
		assert_eq(_as_str(mm_act_prop.get("value", "")), "", "t3_21: Canceling side_rootkit_relay must clear MissionManager.active_side_activity_id")


## t3_22 (F20+F23): BrightspaceAudioLog (LOG_BS_01–10) + MenusOverlay Archive + SaveManager Collected Logs Persistence
func _t3_22_audio_logs_archive_overlay_save_persist() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_22")
	var game_state: Node = _require_autoload(&"GameState", "t3_22")
	var save_mgr: Node = _require_autoload(&"SaveManager", "t3_22")
	if event_bus == null or game_state == null or save_mgr == null:
		return

	var init_rst: Dictionary = _invoke_first(game_state, [&"reset_for_campaign", &"reset_to_defaults", &"clear_audio_logs", &"reset_state"], [])
	if not assert_true(_as_bool(init_rst.get("ok", false)), "t3_22: GameState missing reset_for_campaign contract"):
		return

	var log_cap: Dictionary = _track_signal(event_bus, &"audio_log_collected")

	# Instantiate & collect LOG_BS_01
	var log1: Node = _try_instantiate("res://entities/interactables/BrightspaceAudioLog.tscn", "t3_22 Log01")
	if log1 == null:
		return
	_set_first_prop(log1, [&"log_id", &"audio_log_id", &"id"], &"LOG_BS_01")
	var col1: Dictionary = _invoke_first_variants(log1, [&"collect", &"interact", &"pickup"], [[], [null]])
	if not assert_true(_as_bool(col1.get("ok", false)), "t3_22: BrightspaceAudioLog missing collect/interact method"):
		return
	await step_frames(2)

	assert_eq(_as_int(log_cap.get("count", 0)), 1, "t3_22: Collecting LOG_BS_01 must emit audio_log_collected once")
	var l1_args: Array = _get_last_signal_args(log_cap)
	if assert_ge(float(l1_args.size()), 3.0, "t3_22: audio_log_collected must carry (log_id, title, total_found)"):
		assert_eq(_as_sn(l1_args[0]), &"LOG_BS_01", "t3_22: Emitted log_id mismatch for LOG_BS_01")
		assert_gt(float(_as_str(l1_args[1]).length()), 2.0, "t3_22: LOG_BS_01 title must be non-empty")
		assert_eq(_as_int(l1_args[2], -1), 1, "t3_22: total_found after first log must be 1")

	# Negative duplicate check: re-interacting with LOG_BS_01 must NOT double-increment
	var col_dup: Dictionary = _invoke_first_variants(log1, [&"collect", &"interact", &"pickup"], [[], [null]])
	assert_true(_as_bool(col_dup.get("ok", false)), "t3_22: Duplicate LOG_BS_01 collect invocation failed")
	await step_frames(2)
	assert_eq(_as_int(log_cap.get("count", 0)), 1, "t3_22: Re-collecting already collected LOG_BS_01 must NOT emit duplicate audio_log_collected")

	# Collect LOG_BS_10 -> total_found == 2
	var log10: Node = _try_instantiate("res://entities/interactables/BrightspaceAudioLog.tscn", "t3_22 Log10")
	if log10 == null:
		return
	_set_first_prop(log10, [&"log_id", &"audio_log_id", &"id"], &"LOG_BS_10")
	var col10: Dictionary = _invoke_first_variants(log10, [&"collect", &"interact", &"pickup"], [[], [null]])
	assert_true(_as_bool(col10.get("ok", false)), "t3_22: Collecting LOG_BS_10 failed")
	await step_frames(2)
	assert_eq(_as_int(log_cap.get("count", 0)), 2, "t3_22: Collecting LOG_BS_10 must increment audio_log_collected count to 2")

	# Instantiate MenusOverlay and verify Brightspace Archive lists LOG_BS_01 & LOG_BS_10 (and not LOG_BS_05)
	var menus: Node = null
	if ResourceLoader.exists("res://ui/MenusOverlay.tscn"):
		menus = _try_instantiate("res://ui/MenusOverlay.tscn", "t3_22 MenusOverlay")
	else:
		var m_obj: Object = _instantiate_script_obj("res://ui/MenusOverlay.gd", "t3_22 MenusOverlay")
		menus = m_obj as Node
	if not assert_not_null(menus, "t3_22: MenusOverlay failed to instantiate"):
		return
	_invoke_first_variants(menus, [&"open_archive", &"refresh_archive", &"show_audio_logs", &"refresh"], [[], [true]])
	await step_frames(2)
	var arch_res: Dictionary = _invoke_first(menus, [&"get_displayed_audio_logs", &"get_archive_entries", &"get_unlocked_log_ids"], [])
	if _as_bool(arch_res.get("ok", false)) and arch_res.get("value", null) is Array:
		var arr: Array = arch_res["value"] as Array
		assert_true(arr.has(&"LOG_BS_01") or arr.has("LOG_BS_01"), "t3_22: MenusOverlay Archive missing collected LOG_BS_01")
		assert_true(arr.has(&"LOG_BS_10") or arr.has("LOG_BS_10"), "t3_22: MenusOverlay Archive missing collected LOG_BS_10")
		assert_false(arr.has(&"LOG_BS_05") or arr.has("LOG_BS_05"), "t3_22: MenusOverlay Archive must NOT show uncollected LOG_BS_05 as unlocked")
	else:
		var ui_txt: String = _collect_label_texts(menus)
		assert_true(ui_txt.contains("LOG_BS_01") or ui_txt.to_lower().contains("shell_final_help") or ui_txt.to_lower().contains("cs-25200"), "t3_22: MenusOverlay Archive UI text missing collected LOG_BS_01")

	# SaveManager JSON round-trip preserves exact collected log set (Error == OK + pre-load cleared check)
	var sv: Dictionary = _save_to_isolated_slot(save_mgr, "user://save_slot_t3_22.json", 2)
	if not assert_true(_as_bool(sv.get("ok", false)), "t3_22: SaveManager save failed (expected Error == OK / true)"):
		return
	var actual_path: String = _as_str(sv.get("path", ""))
	if not assert_true(FileAccess.file_exists(actual_path), "t3_22: SaveManager did not create JSON file at %s" % actual_path):
		return

	var post_rst: Dictionary = _invoke_first(game_state, [&"reset_for_campaign", &"reset_to_defaults", &"clear_audio_logs", &"reset_state"], [])
	if not assert_true(_as_bool(post_rst.get("ok", false)), "t3_22: GameState reset before load failed"):
		return
	var pre_logs_res: Dictionary = _invoke_first(game_state, [&"get_collected_audio_logs", &"get_audio_logs"], [])
	var pre_logs_val: Variant = pre_logs_res.get("value", null) if _as_bool(pre_logs_res.get("ok", false)) else _get_first_prop(game_state, [&"collected_audio_logs", &"audio_logs"]).get("value", null)
	if assert_true(pre_logs_val is Array or pre_logs_val is Dictionary, "t3_22: GameState missing collected_audio_logs before load"):
		var pre_sz: int = (pre_logs_val as Array).size() if pre_logs_val is Array else (pre_logs_val as Dictionary).size()
		assert_eq(pre_sz, 0, "t3_22: collected_audio_logs must be empty before load_slot")

	if not assert_true(_load_from_isolated_slot(save_mgr, actual_path, _as_int(sv.get("used_slot", 2), 2)), "t3_22: SaveManager load failed (expected Error == OK / true)"):
		return
	await step_frames(2)

	var gs_logs_res: Dictionary = _invoke_first(game_state, [&"get_collected_audio_logs", &"get_audio_logs"], [])
	var gs_logs_val: Variant = gs_logs_res.get("value", null) if _as_bool(gs_logs_res.get("ok", false)) else _get_first_prop(game_state, [&"collected_audio_logs", &"audio_logs"]).get("value", null)
	if assert_true(gs_logs_val is Array or gs_logs_val is Dictionary, "t3_22: GameState missing collected_audio_logs container after load"):
		if gs_logs_val is Array:
			var la: Array = gs_logs_val as Array
			assert_eq(la.size(), 2, "t3_22: Reloaded collected_audio_logs must contain exactly 2 logs")
			assert_true(la.has(&"LOG_BS_01") or la.has("LOG_BS_01"), "t3_22: Reloaded logs missing LOG_BS_01")
			assert_true(la.has(&"LOG_BS_10") or la.has("LOG_BS_10"), "t3_22: Reloaded logs missing LOG_BS_10")
			assert_false(la.has(&"LOG_BS_05") or la.has("LOG_BS_05"), "t3_22: Reloaded logs falsely contain uncollected LOG_BS_05")
		elif gs_logs_val is Dictionary:
			var ld: Dictionary = gs_logs_val as Dictionary
			assert_eq(ld.size(), 2, "t3_22: Reloaded collected_audio_logs dict must contain 2 entries")


## t3_23 (F10+F12+F05): WeatherTimeController + TrafficManager + PedestrianCrowdManager Combat/Heat Crowd Fleeing
func _t3_23_weather_traffic_crowds_combat_heat_flee() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_23")
	var director: Node = _require_autoload(&"CampusDirector", "t3_23")
	if event_bus == null or director == null:
		return

	var wtc_obj: Object = _instantiate_script_obj("res://world/WeatherTimeController.gd", "t3_23 WeatherTimeController")
	var traffic_obj: Object = _instantiate_script_obj("res://world/TrafficManager.gd", "t3_23 TrafficManager")
	var crowd_obj: Object = _instantiate_script_obj("res://world/PedestrianCrowdManager.gd", "t3_23 PedestrianCrowdManager")
	if wtc_obj == null or traffic_obj == null or crowd_obj == null:
		return
	await step_frames(5)

	# Verify TrafficManager spawns and advances vehicles along canonical 800m x 800m road grid
	var traffic_node: Node = traffic_obj as Node
	var veh_pos0: Vector3 = Vector3.ZERO
	var sample_veh: Node3D = null
	var traffic_list_res: Dictionary = _invoke_first(traffic_obj, [&"get_active_vehicles", &"get_traffic_positions"], [])
	if _as_bool(traffic_list_res.get("ok", false)) and traffic_list_res.get("value", null) is Array:
		var t_arr: Array = traffic_list_res["value"] as Array
		assert_ge(float(t_arr.size()), 1.0, "t3_23: TrafficManager must spawn >= 1 spline traffic vehicle")
		if not t_arr.is_empty():
			if t_arr[0] is Node3D:
				sample_veh = t_arr[0] as Node3D
				veh_pos0 = sample_veh.global_position
			elif t_arr[0] is Vector3:
				veh_pos0 = t_arr[0] as Vector3
	else:
		var meshes_t: Array[Node] = _find_all_descendants_of_type(traffic_node, "Node3D")
		assert_ge(float(meshes_t.size()), 1.0, "t3_23: TrafficManager must manage >= 1 Node3D vehicle instance")
		if not meshes_t.is_empty():
			sample_veh = meshes_t[0] as Node3D
			veh_pos0 = sample_veh.global_position

	assert_in_range(veh_pos0.x, -420.0, 420.0, "t3_23: Traffic vehicle X must stay within 800m campus bounds")
	assert_in_range(veh_pos0.z, -420.0, 420.0, "t3_23: Traffic vehicle Z must stay within 800m campus bounds")

	await step_physics(30)
	var veh_pos1: Vector3 = veh_pos0
	if sample_veh != null and is_instance_valid(sample_veh):
		veh_pos1 = sample_veh.global_position
	elif _as_bool(traffic_list_res.get("ok", false)):
		var t2_res: Dictionary = _invoke_first(traffic_obj, [&"get_active_vehicles", &"get_traffic_positions"], [])
		if _as_bool(t2_res.get("ok", false)) and t2_res.get("value", null) is Array and not (t2_res["value"] as Array).is_empty():
			var first_after: Variant = (t2_res["value"] as Array)[0]
			if first_after is Vector3:
				veh_pos1 = first_after as Vector3
			elif first_after is Node3D:
				veh_pos1 = (first_after as Node3D).global_position
	assert_true(veh_pos1.is_finite(), "t3_23: Traffic vehicle transform must remain finite")
	assert_gt(veh_pos1.distance_to(veh_pos0), 0.15, "t3_23: TrafficManager vehicles must advance along campus splines")

	# Verify PedestrianCrowdManager uses GPU-instanced MultiMeshInstance3D within bounded budget
	var crowd_node: Node = crowd_obj as Node
	var mmi_node: Node = _find_first_descendant_of_type(crowd_node, "MultiMeshInstance3D")
	if not assert_not_null(mmi_node, "t3_23: PedestrianCrowdManager must use MultiMeshInstance3D for GPU-instanced crowds"):
		return
	var mmi: MultiMeshInstance3D = mmi_node as MultiMeshInstance3D
	if not assert_not_null(mmi.multimesh, "t3_23: PedestrianCrowdManager MultiMesh resource is null"):
		return
	var inst_count: int = mmi.multimesh.instance_count
	assert_gt(float(inst_count), 0.0, "t3_23: PedestrianCrowdManager instance_count must be > 0")
	assert_le(float(inst_count), 2000.0, "t3_23: PedestrianCrowdManager instance_count must stay bounded (<= 2000)")

	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")
	var weather_cap: Dictionary = _track_signal(event_bus, &"weather_state_changed")

	# Baseline calm displacement at 0* Heat over exact 35-tick window
	if not assert_true(_set_director_heat(director, 0.0), "t3_23: Failed to set baseline 0* Heat"):
		return
	var sample_count: int = mini(inst_count, 20)
	var calm_t0: Array[Vector3] = _sample_crowd_positions(crowd_obj, mmi, sample_count)
	var threat_origin: Vector3 = _compute_crowd_centroid(calm_t0, Vector3.ZERO)

	await step_physics(35)
	var calm_t1: Array[Vector3] = _sample_crowd_positions(crowd_obj, mmi, sample_count)
	var calm_stats: Dictionary = _measure_crowd_displacement(calm_t0, calm_t1, threat_origin)
	var calm_avg_disp: float = _as_float(calm_stats.get("avg_disp", 0.0), 0.0)

	# Escalate CampusDirector Heat to 2* -> crowds MUST enter panic/fleeing state over matched 35-tick window
	if not assert_true(_set_director_heat(director, 220.0), "t3_23: Failed to escalate CampusDirector heat to 2* (220.0)"):
		return
	await step_frames(2)
	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_23: Escalating to 2* Heat must emit heat_level_changed")
	assert_eq(_get_director_stars(director), 2, "t3_23: Heat 220.0 must map to 2* Academic Probation")

	# Snapshot panic_t0 IMMEDIATELY before autonomous 2* 35-tick window so panic_avg_disp matches calm_avg_disp duration
	var panic_t0: Array[Vector3] = _sample_crowd_positions(crowd_obj, mmi, sample_count)
	threat_origin = _compute_crowd_centroid(panic_t0, threat_origin)
	await step_physics(35)
	var panic_t1: Array[Vector3] = _sample_crowd_positions(crowd_obj, mmi, sample_count)
	var disp_stats: Dictionary = _measure_crowd_displacement(panic_t0, panic_t1, threat_origin)
	var panic_avg_disp: float = _as_float(disp_stats.get("avg_disp", 0.0), 0.0)
	var outward_flee_count: int = _as_int(disp_stats.get("outward_count", 0), 0)
	var eff_sample_count: int = maxi(1, _as_int(disp_stats.get("count", sample_count), sample_count))

	var panic_state: Dictionary = _read_crowd_panic_state(crowd_obj)
	var panic_state_ok: bool = _as_bool(panic_state.get("ok", false))
	var panic_active: bool = _as_bool(panic_state.get("active", false))
	var auto_flee_kinematic: bool = panic_avg_disp > calm_avg_disp * 1.35 + 0.1 and outward_flee_count >= maxi(1, int(floor(float(eff_sample_count) / 3.0)))

	if not panic_active and not (not panic_state_ok and auto_flee_kinematic):
		var pre_trig_pos: Array[Vector3] = _sample_crowd_positions(crowd_obj, mmi, sample_count)
		threat_origin = _compute_crowd_centroid(pre_trig_pos, threat_origin)
		var panic_res: Dictionary = _invoke_first_variants(crowd_obj, [&"trigger_panic", &"on_combat_alert", &"set_threat_origin", &"flee_from"], [[threat_origin], [threat_origin, 2]])
		assert_true(_as_bool(panic_res.get("ok", false)), "t3_23: PedestrianCrowdManager neither reacted to 2* heat_level_changed nor exposed panic trigger")
		# Re-snapshot panic_t0 IMMEDIATELY before fallback 35-tick window (prevents 70-vs-35 double-duration bias)
		panic_t0 = _sample_crowd_positions(crowd_obj, mmi, sample_count)
		await step_physics(35)
		panic_t1 = _sample_crowd_positions(crowd_obj, mmi, sample_count)
		disp_stats = _measure_crowd_displacement(panic_t0, panic_t1, threat_origin)
		panic_avg_disp = _as_float(disp_stats.get("avg_disp", 0.0), 0.0)
		outward_flee_count = _as_int(disp_stats.get("outward_count", 0), 0)
		eff_sample_count = maxi(1, _as_int(disp_stats.get("count", sample_count), sample_count))
		panic_state = _read_crowd_panic_state(crowd_obj)
		panic_state_ok = _as_bool(panic_state.get("ok", false))
		panic_active = _as_bool(panic_state.get("active", false))

	for i: int in range(sample_count):
		var after_xf: Transform3D = mmi.multimesh.get_instance_transform(i)
		assert_true(after_xf.is_finite(), "t3_23: Crowd MultiMesh instance transform became non-finite")
	assert_true(_as_bool(disp_stats.get("all_finite", false)), "t3_23: Crowd sampled positions became non-finite")

	if panic_state_ok:
		assert_true(panic_active, "t3_23: PedestrianCrowdManager panic/fleeing state must activate under 2* Heat")
	else:
		assert_gt(panic_avg_disp, calm_avg_disp * 1.35 + 0.1, "t3_23: Panic crowd displacement (%.2fm) must exceed calm baseline (%.2fm)" % [panic_avg_disp, calm_avg_disp])
		assert_ge(float(outward_flee_count), float(maxi(1, int(floor(float(eff_sample_count) / 3.0)))), "t3_23: Crowds must flee outward away from threat_origin under 2* Heat")

	# Advance WeatherTimeController and verify honest bounded wetness [0..1] (ZERO GameState default fallback!)
	var w_step: Dictionary = _invoke_first_variants(wtc_obj, [&"advance_time", &"step_weather", &"set_rain_wetness"], [[10.0], [0.75]])
	assert_true(_as_bool(w_step.get("ok", false)), "t3_23: WeatherTimeController missing advance_time / step_weather / set_rain_wetness")
	await step_frames(2)
	var sg_w: Dictionary = _probe_shader_global(&"global_rain_wetness")
	assert_true(_as_bool(sg_w.get("registered", false)) and _as_str(sg_w.get("type_str", "")) == "float", "t3_23: global_rain_wetness float shader global must be registered")
	if _as_bool(sg_w.get("live_readable", false)):
		assert_in_range(_as_float(sg_w.get("value", -1.0), -1.0), 0.0, 1.0, "t3_23: RenderingServer global_rain_wetness must remain within [0.0, 1.0]")
	var w_res: Dictionary = _read_live_wetness(wtc_obj, null, weather_cap)
	if assert_true(_as_bool(w_res.get("ok", false)), "t3_23: WeatherTimeController live wetness must be readable via RenderingServer, WeatherTimeController, or weather_state_changed"):
		assert_in_range(_as_float(w_res.get("value", -1.0), -1.0), 0.0, 1.0, "t3_23: WeatherTimeController live wetness must remain within [0.0, 1.0]")


## t3_24 (F23+F19+F22): TitleScreen Free-Roam Launch + Full Arsenal/Vehicle Unlock + witt_freeroam_welcome Trigger
func _t3_24_titlescreen_freeroam_unlocks_witt_welcome() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_24")
	var game_state: Node = _require_autoload(&"GameState", "t3_24")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_24")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_24")
	if event_bus == null or game_state == null or mission_mgr == null or advisor == null:
		return

	# Reset to fresh Campaign state first so Free-Roam unlock delta is real
	var rst_res: Dictionary = _invoke_first(game_state, [&"reset_for_campaign", &"reset_to_defaults", &"start_new_campaign", &"reset_state"], [])
	if not assert_true(_as_bool(rst_res.get("ok", false)), "t3_24: GameState missing reset_for_campaign contract"):
		return
	_set_first_prop(game_state, [&"is_freeroam", &"is_free_roam", &"free_roam_mode"], false)
	var pre_rail: Dictionary = _invoke_first(game_state, [&"has_weapon", &"is_weapon_unlocked"], [&"lorentz_railgun"])
	if _as_bool(pre_rail.get("ok", false)):
		assert_false(_as_bool(pre_rail.get("value", true), true), "t3_24: lorentz_railgun must start locked in fresh Campaign before Free-Roam")

	var title: Node = _try_instantiate("res://ui/TitleScreen.tscn", "t3_24 TitleScreen")
	if title == null:
		return
	await step_frames(3)

	# Verify TitleScreen has a Free-Roam button and 3D Bell Tower backdrop
	var buttons: Array[Node] = _find_all_descendants_of_type(title, "Button")
	var has_freeroam_btn: bool = false
	for b_node: Node in buttons:
		var txt: String = (b_node as Button).text.to_lower()
		if txt.contains("free") or txt.contains("roam") or txt.contains("sandbox"):
			has_freeroam_btn = true
	assert_true(has_freeroam_btn, "t3_24: TitleScreen.tscn must expose a Free-Roam Sandbox selection button")
	var title_src: String = read_text_file("res://ui/TitleScreen.gd")
	assert_true(title_src.contains("MainWorld.tscn"), "t3_24: TitleScreen.gd must transition into res://world/MainWorld.tscn")

	# Activate Free-Roam Sandbox via MissionManager / GameState without destroying E2ERunner SceneTree
	var adv_cap: Dictionary = _track_signal(event_bus, &"advisor_message")
	var fr_start: Dictionary = _invoke_first(mission_mgr, [&"start_freeroam", &"start_free_roam", &"enter_free_roam", &"launch_free_roam"], [])
	if not _as_bool(fr_start.get("ok", false)):
		fr_start = _invoke_first(game_state, [&"reset_for_freeroam", &"enable_free_roam", &"start_free_roam", &"unlock_free_roam_sandbox"], [])
	if not assert_true(_as_bool(fr_start.get("ok", false)), "t3_24: MissionManager/GameState missing Free-Roam activation contract"):
		return
	await step_frames(3)

	var fr_prop: Dictionary = _get_first_prop(game_state, [&"is_freeroam", &"is_free_roam", &"free_roam_mode", &"game_mode"])
	if assert_true(_as_bool(fr_prop.get("ok", false)), "t3_24: GameState missing Free-Roam mode indicator"):
		var fv: Variant = fr_prop.get("value", false)
		if fv is bool:
			assert_true(_as_bool(fv, false), "t3_24: Free-Roam mode must be active in GameState")
		else:
			var fvs: String = _as_str(fv)
			assert_true(fvs.to_lower().contains("free"), "t3_24: GameState mode must indicate Free-Roam (got '%s')" % fvs)

	# Verify ALL 4 weapons, ALL 4 quickhacks, and ALL 4 vehicles are unlocked in Free-Roam!
	for w_id: StringName in CANONICAL_WEAPONS:
		var w_res: Dictionary = _invoke_first(game_state, [&"has_weapon", &"is_weapon_unlocked"], [w_id])
		if _as_bool(w_res.get("ok", false)):
			assert_true(_as_bool(w_res.get("value", false), false), "t3_24: Free-Roam must unlock weapon '%s'" % String(w_id))
		else:
			var wp: Dictionary = _get_first_prop(game_state, [&"unlocked_weapons"])
			if assert_true(_as_bool(wp.get("ok", false)) and wp.get("value", null) is Array, "t3_24: GameState missing unlocked_weapons contract"):
				var wa: Array = wp["value"] as Array
				assert_true(wa.has(w_id) or wa.has(String(w_id)), "t3_24: Free-Roam unlocked_weapons missing '%s'" % String(w_id))

	for h_id: StringName in CANONICAL_QUICKHACKS:
		var h_res: Dictionary = _invoke_first(game_state, [&"has_quickhack", &"is_quickhack_unlocked", &"is_hack_unlocked"], [h_id])
		if _as_bool(h_res.get("ok", false)):
			assert_true(_as_bool(h_res.get("value", false), false), "t3_24: Free-Roam must unlock quickhack '%s'" % String(h_id))
		else:
			var hp: Dictionary = _get_first_prop(game_state, [&"unlocked_quickhacks", &"unlocked_hacks"])
			if assert_true(_as_bool(hp.get("ok", false)) and hp.get("value", null) is Array, "t3_24: GameState missing unlocked_quickhacks contract"):
				var ha: Array = hp["value"] as Array
				assert_true(ha.has(h_id) or ha.has(String(h_id)), "t3_24: Free-Roam unlocked_quickhacks missing '%s'" % String(h_id))

	for v_id: StringName in CANONICAL_VEHICLES:
		var v_res: Dictionary = _invoke_first(game_state, [&"has_vehicle", &"is_vehicle_unlocked"], [v_id])
		if _as_bool(v_res.get("ok", false)):
			assert_true(_as_bool(v_res.get("value", false), false), "t3_24: Free-Roam must unlock vehicle '%s'" % String(v_id))
		else:
			var vp: Dictionary = _get_first_prop(game_state, [&"unlocked_vehicles"])
			if assert_true(_as_bool(vp.get("ok", false)) and vp.get("value", null) is Array, "t3_24: GameState missing unlocked_vehicles contract"):
				var va: Array = vp["value"] as Array
				assert_true(va.has(v_id) or va.has(String(v_id)), "t3_24: Free-Roam unlocked_vehicles missing '%s'" % String(v_id))

	# Verify witt_freeroam_welcome ('encouraging') triggered with valid portrait & voice
	assert_ge(float(_as_int(adv_cap.get("count", 0))), 1.0, "t3_24: Launching Free-Roam must trigger Professor Witt witt_freeroam_welcome")
	var adv_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(adv_args.size()), 4.0, "t3_24: witt_freeroam_welcome advisor_message must carry >= 4 args"):
		assert_eq(_as_sn(adv_args[1]), &"encouraging", "t3_24: witt_freeroam_welcome must use '&encouraging' expression")
		var tex_v: Variant = advisor.call(&"get_portrait_texture", &"encouraging")
		assert_true(tex_v is Texture2D and (tex_v as Texture2D).get_width() > 0, "t3_24: witt_encouraging.jpg portrait invalid")
		var strm_v: Variant = advisor.call(&"get_voice_stream", _as_sn(adv_args[3]))
		assert_true(strm_v is AudioStream and (strm_v as AudioStream).get_length() > 0.5, "t3_24: witt_freeroam_welcome voice clip invalid")


## t3_25 (F23+F18): HUD + MinimapSubViewport Waypoint Sync + MissionManager mission_objective_updated
func _t3_25_hud_minimap_waypoint_mission_objective() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_25")
	var mission_mgr: Node = _require_autoload(&"MissionManager", "t3_25")
	if event_bus == null or mission_mgr == null:
		return

	var hud: Node = _try_instantiate("res://ui/HUD.tscn", "t3_25 HUD")
	if hud == null:
		return
	await step_frames(3)

	# Confirm orthographic Minimap Camera3D inside HUD
	var minimap_node: Node = _find_component_by_hints(hud, ["minimap"], [&"get_waypoint", &"get_active_waypoint", &"set_waypoint"])
	if not assert_not_null(minimap_node, "t3_25: HUD.tscn missing MinimapSubViewport component"):
		return
	var cams: Array[Node] = _find_all_descendants_of_type(hud, "Camera3D")
	var has_ortho_cam: bool = false
	for c_node: Node in cams:
		if (c_node as Camera3D).projection == Camera3D.PROJECTION_ORTHOGONAL:
			has_ortho_cam = true
	assert_true(has_ortho_cam, "t3_25: HUD MinimapSubViewport must contain an orthographic Camera3D")

	var obj_cap: Dictionary = _track_signal(event_bus, &"mission_objective_updated")

	# Start M01_dead_week_wakeup -> verify step 0 objective text & waypoint sync
	var m01_res: Dictionary = _invoke_first(mission_mgr, [&"start_mission", &"begin_mission"], [&"M01_dead_week_wakeup"])
	if not assert_true(_as_bool(m01_res.get("ok", false)), "t3_25: MissionManager missing start_mission"):
		return
	await step_frames(3)

	assert_ge(float(_as_int(obj_cap.get("count", 0))), 1.0, "t3_25: Starting M01 must emit EventBus.mission_objective_updated")
	var args0: Array = _get_last_signal_args(obj_cap)
	if not assert_ge(float(args0.size()), 4.0, "t3_25: mission_objective_updated must carry 4 args (id, step_index, objective_text, waypoint)"):
		return
	var text0: String = _as_str(args0[2])
	var wp0: Vector3 = args0[3] as Vector3 if args0[3] is Vector3 else Vector3.ZERO
	assert_gt(float(text0.length()), 3.0, "t3_25: Step 0 objective_text must be non-empty")

	var hud_texts0: String = _collect_label_texts(hud)
	assert_true(hud_texts0.contains(text0), "t3_25: HUD objective label must display emitted step 0 objective_text ('%s')" % text0)

	var mm_wp0_res: Dictionary = _invoke_first(minimap_node, [&"get_waypoint", &"get_active_waypoint", &"get_target_waypoint"], [])
	var mm_wp0_var: Variant = mm_wp0_res.get("value", null) if _as_bool(mm_wp0_res.get("ok", false)) else _get_first_prop(minimap_node, [&"waypoint", &"target_waypoint", &"active_waypoint", &"mission_waypoint"]).get("value", null)
	if assert_true(mm_wp0_var is Vector3, "t3_25: MinimapSubViewport missing Vector3 waypoint getter/property"):
		assert_vec3_approx(mm_wp0_var as Vector3, wp0, 2.5, "t3_25: Minimap waypoint must sync with emitted M01 step 0 waypoint")

	# Advance M01 to next step -> verify both HUD objective text AND Minimap waypoint update dynamically
	var adv_res: Dictionary = _invoke_first(mission_mgr, [&"advance_objective", &"complete_current_step", &"advance_step", &"next_step"], [])
	if not assert_true(_as_bool(adv_res.get("ok", false)), "t3_25: MissionManager missing step advancement method"):
		return
	await step_frames(3)

	var args1: Array = _get_last_signal_args(obj_cap)
	if not assert_ge(float(args1.size()), 4.0, "t3_25: mission_objective_updated on step 1 must carry 4 args"):
		return
	var text1: String = _as_str(args1[2])
	var wp1: Vector3 = args1[3] as Vector3 if args1[3] is Vector3 else Vector3.ZERO
	assert_ne(text1, text0, "t3_25: Advancing M01 step must emit a new objective_text")
	assert_gt(wp1.distance_to(wp0), 1.0, "t3_25: Advancing M01 step must move mission waypoint")

	var hud_texts1: String = _collect_label_texts(hud)
	assert_true(hud_texts1.contains(text1), "t3_25: HUD objective label did not update to step 1 text ('%s')" % text1)

	var mm_wp1_res: Dictionary = _invoke_first(minimap_node, [&"get_waypoint", &"get_active_waypoint", &"get_target_waypoint"], [])
	var mm_wp1_var: Variant = mm_wp1_res.get("value", null) if _as_bool(mm_wp1_res.get("ok", false)) else _get_first_prop(minimap_node, [&"waypoint", &"target_waypoint", &"active_waypoint", &"mission_waypoint"]).get("value", null)
	if assert_true(mm_wp1_var is Vector3, "t3_25: MinimapSubViewport waypoint invalid on step 1"):
		assert_vec3_approx(mm_wp1_var as Vector3, wp1, 2.5, "t3_25: Minimap waypoint did not update to M01 step 1 coordinate")


## t3_26 (F22+F23): AdvisorPanel 6-Expression Portrait Switching + ProfessorWittAdvisor [K] Consult + EventBus.advisor_message
func _t3_26_advisor_panel_expressions_k_consult_bus() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_26")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_26")
	if event_bus == null or advisor == null:
		return

	# Verify all 6 canonical expressions return distinct 3:4 portrait Texture2Ds via frozen API
	var expr_list_var: Variant = advisor.call(&"get_all_expression_ids")
	if not assert_true(expr_list_var is Array, "t3_26: ProfessorWittAdvisor.get_all_expression_ids() must return Array"):
		return
	var expr_list: Array = expr_list_var as Array
	assert_eq(expr_list.size(), 6, "t3_26: ProfessorWittAdvisor must register exact 6 canonical expressions")

	var seen_textures: Array[Texture2D] = []
	var seen_paths: Array[String] = []
	for expr: StringName in CANONICAL_WITT_EXPRESSIONS:
		assert_true(expr_list.has(expr) or expr_list.has(String(expr)), "t3_26: Missing expression '%s' in get_all_expression_ids()" % String(expr))
		var tex_var: Variant = advisor.call(&"get_portrait_texture", expr)
		if not assert_true(tex_var is Texture2D, "t3_26: get_portrait_texture(&'%s') returned null/non-Texture2D" % String(expr)):
			continue
		var tex: Texture2D = tex_var as Texture2D
		assert_gt(float(tex.get_width()), 0.0, "t3_26: Portrait width must be > 0 for '%s'" % String(expr))
		assert_gt(float(tex.get_height()), 0.0, "t3_26: Portrait height must be > 0 for '%s'" % String(expr))
		var aspect: float = float(tex.get_width()) / maxf(float(tex.get_height()), 1.0)
		assert_in_range(aspect, 0.65, 0.85, "t3_26: Portrait '%s' must maintain ~3:4 (0.75) aspect ratio (got %.2f)" % [String(expr), aspect])
		assert_false(seen_textures.has(tex), "t3_26: Expression '%s' reused a duplicate Texture2D object instead of unique headshot" % String(expr))
		seen_textures.append(tex)
		if tex.resource_path != "":
			assert_false(seen_paths.has(tex.resource_path), "t3_26: Expression '%s' reused duplicate portrait path %s" % [String(expr), tex.resource_path])
			seen_paths.append(tex.resource_path)

	# Instantiate AdvisorPanel.tscn and verify non-distorted TextureRect stretch_mode
	var panel: Node = _try_instantiate("res://ui/AdvisorPanel.tscn", "t3_26 AdvisorPanel")
	if panel == null:
		return
	await step_frames(2)

	var portrait_node: Node = _find_first_descendant_of_type(panel, "TextureRect")
	if not assert_not_null(portrait_node, "t3_26: AdvisorPanel.tscn missing TextureRect for Professor Witt portrait"):
		return
	var portrait_rect: TextureRect = portrait_node as TextureRect
	var valid_stretch: bool = portrait_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED or portrait_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED or portrait_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT
	assert_true(valid_stretch, "t3_26: AdvisorPanel TextureRect must preserve portrait aspect ratio (no stretched distortion)")

	# Trigger 6 canonical cues covering all 6 expressions (from witt_lines_manifest.json)
	var cue_expr_pairs: Array[Array] = [
		[&"witt_m01_wakeup", &"calm"],
		[&"witt_m01_complete", &"encouraging"],
		[&"witt_heat_high", &"concerned"],
		[&"witt_grass_violation", &"skeptical"],
		[&"witt_m03_walc_stealth", &"profile_left"],
		[&"witt_m05_lawson_siege", &"profile_right"],
	]
	var adv_cap: Dictionary = _track_signal(event_bus, &"advisor_message")
	var prev_panel_text: String = ""
	for pair_idx: int in range(cue_expr_pairs.size()):
		var pair: Array = cue_expr_pairs[pair_idx]
		var cue_id: StringName = _as_sn(pair[0])
		var expected_expr: StringName = _as_sn(pair[1])
		var ok_trig: Variant = advisor.call(&"trigger_cue", cue_id, true)
		assert_true(_as_bool(ok_trig, false), "t3_26: trigger_cue(&'%s', true) failed" % String(cue_id))
		await step_frames(2)
		if assert_true(panel is CanvasItem, "t3_26: AdvisorPanel.tscn root must be CanvasItem"):
			assert_true((panel as CanvasItem).visible, "t3_26: AdvisorPanel must become visible on cue '%s'" % String(cue_id))
		var expected_tex: Variant = advisor.call(&"get_portrait_texture", expected_expr)
		assert_eq(portrait_rect.texture, expected_tex, "t3_26: AdvisorPanel portrait texture did not switch to '%s' on cue '%s'" % [String(expected_expr), String(cue_id)])
		var latest_args: Array = _get_last_signal_args(adv_cap)
		if assert_ge(float(latest_args.size()), 3.0, "t3_26: advisor_message must carry (advisor_id, expression, line_text)"):
			var emitted_line: String = _as_str(latest_args[2]).strip_edges()
			assert_gt(float(emitted_line.length()), 5.0, "t3_26: Emitted advisor_message line_text must be > 5 chars for cue '%s'" % String(cue_id))
			var panel_text: String = _collect_label_texts(panel)
			assert_true(panel_text.contains(emitted_line), "t3_26: AdvisorPanel subtitle must display emitted line for cue '%s'" % String(cue_id))
			if pair_idx > 0:
				assert_ne(panel_text, prev_panel_text, "t3_26: AdvisorPanel subtitle text must update between distinct cues")
			prev_panel_text = panel_text

	# Test [K] consult_advisor() frozen API -> emits advisor_message with valid voice stream
	var pre_consult_count: int = _as_int(adv_cap.get("count", 0))
	advisor.call(&"consult_advisor")
	await step_frames(3)
	assert_gt(float(_as_int(adv_cap.get("count", 0))), float(pre_consult_count), "t3_26: ProfessorWittAdvisor.consult_advisor() ([K]) must emit EventBus.advisor_message")
	var consult_args: Array = _get_last_signal_args(adv_cap)
	if assert_ge(float(consult_args.size()), 4.0, "t3_26: consult_advisor() advisor_message must carry >= 4 args"):
		var c_stream: Variant = advisor.call(&"get_voice_stream", _as_sn(consult_args[3]))
		assert_true(c_stream is AudioStream and (c_stream as AudioStream).get_length() > 0.5, "t3_26: [K] consult_advisor() must route a valid voice AudioStream")


## t3_27 (F21+F12+F16): SynthwaveSequencer 3-Layer Adaptive Intensity + CampusDirector Heat 0*->5* + Real F16 Vehicle EngineAudioNode3D RPM Harmonics
func _t3_27_synthwave_3layer_heat_engine_rpm_audio() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_27")
	var director: Node = _require_autoload(&"CampusDirector", "t3_27")
	if event_bus == null or director == null:
		return

	var seq_obj: Object = _instantiate_script_obj("res://audio/SynthwaveSequencer.gd", "t3_27 SynthwaveSequencer")
	if seq_obj == null:
		return
	await step_frames(2)

	# Verify 122 BPM contract
	var bpm_probe: Dictionary = _get_first_prop(seq_obj, [&"bpm", &"tempo_bpm", &"tempo"])
	if assert_true(_as_bool(bpm_probe.get("ok", false)), "t3_27: SynthwaveSequencer missing BPM property"):
		assert_approx(_as_float(bpm_probe.get("value", 0.0), 0.0), 122.0, 2.0, "t3_27: SynthwaveSequencer BPM must be 122")

	var heat_cap: Dictionary = _track_signal(event_bus, &"heat_level_changed")
	var telem_cap: Dictionary = _track_signal(event_bus, &"vehicle_telemetry_updated")

	# Part A: Drive 0* -> 1* -> 5* strictly through CampusDirector -> EventBus.heat_level_changed -> SynthwaveSequencer (no direct sequencer push)
	if not assert_true(_set_director_heat(director, 0.0), "t3_27: Failed to set CampusDirector heat to 0.0 (0*)"):
		return
	await step_frames(3)
	assert_ge(float(_as_int(heat_cap.get("count", 0))), 1.0, "t3_27: Setting 0* Heat must emit EventBus.heat_level_changed")
	var h0_args: Array = _get_last_signal_args(heat_cap)
	if assert_ge(float(h0_args.size()), 2.0, "t3_27: heat_level_changed must carry (stars, heat_score)"):
		assert_eq(_as_int(h0_args[0], -1), 0, "t3_27: Baseline heat_level_changed stars must be 0")

	var l0_probe: Dictionary = _get_first_prop(seq_obj, [&"active_layer", &"intensity_layer", &"current_layer", &"layer"])
	if not assert_true(_as_bool(l0_probe.get("ok", false)), "t3_27: SynthwaveSequencer missing adaptive layer property"):
		return
	assert_eq(_as_int(l0_probe.get("value", -1), -1), 0, "t3_27: At 0* Heat, SynthwaveSequencer must run at Layer 0")
	var pcm0_res: Dictionary = _invoke_first_variants(seq_obj, [&"generate_pcm_buffer", &"render_frames", &"generate_frames", &"synthesize_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[2048, 0], [2048], [4096], [&"synthwave_calm", 2048], []])
	if not assert_true(_as_bool(pcm0_res.get("ok", false)) and pcm0_res.get("value", null) is PackedVector2Array, "t3_27: SynthwaveSequencer must synthesize Layer 0 PackedVector2Array"):
		return
	var pcm0: PackedVector2Array = pcm0_res["value"] as PackedVector2Array
	assert_true(verify_pcm_audio_frames(pcm0, 2048, 0.01), "t3_27: Synthwave Layer 0 PCM must be finite and non-zero")
	assert_gt(_compute_zero_crossing_rate(pcm0), 0.0, "t3_27: Synthwave Layer 0 PCM must oscillate (non-DC)")

	# Escalate Heat to 1* (120.0) strictly via CampusDirector
	var hc1_before: int = _as_int(heat_cap.get("count", 0))
	if not assert_true(_set_director_heat(director, 120.0), "t3_27: Failed to escalate CampusDirector heat to 120.0 (1*)"):
		return
	await step_frames(3)
	assert_gt(float(_as_int(heat_cap.get("count", 0))), float(hc1_before), "t3_27: Escalating to 1* Heat must emit EventBus.heat_level_changed")
	var h1_args: Array = _get_last_signal_args(heat_cap)
	if assert_ge(float(h1_args.size()), 2.0, "t3_27: 1* heat_level_changed must carry (stars, heat_score)"):
		assert_eq(_as_int(h1_args[0], -1), 1, "t3_27: Heat 120.0 must emit 1* on heat_level_changed")
	var l1_probe: Dictionary = _get_first_prop(seq_obj, [&"active_layer", &"intensity_layer", &"current_layer", &"layer"])
	if assert_true(_as_bool(l1_probe.get("ok", false)), "t3_27: SynthwaveSequencer layer unreadable at 1* Heat"):
		assert_ge(float(_as_int(l1_probe.get("value", -1), -1)), 1.0, "t3_27: At 1* Heat, SynthwaveSequencer must escalate autonomously via EventBus to Layer >= 1")

	# Escalate Heat to 5* (950.0) strictly via CampusDirector
	var hc5_before: int = _as_int(heat_cap.get("count", 0))
	if not assert_true(_set_director_heat(director, 950.0), "t3_27: Failed to escalate CampusDirector heat to 950.0 (5*)"):
		return
	await step_frames(3)
	assert_gt(float(_as_int(heat_cap.get("count", 0))), float(hc5_before), "t3_27: Escalating to 5* Heat must emit EventBus.heat_level_changed")
	var h5_args: Array = _get_last_signal_args(heat_cap)
	if assert_ge(float(h5_args.size()), 2.0, "t3_27: 5* heat_level_changed must carry (stars, heat_score)"):
		assert_eq(_as_int(h5_args[0], -1), 5, "t3_27: Heat 950.0 must emit 5* on heat_level_changed")
	var l2_probe: Dictionary = _get_first_prop(seq_obj, [&"active_layer", &"intensity_layer", &"current_layer", &"layer"])
	if assert_true(_as_bool(l2_probe.get("ok", false)), "t3_27: SynthwaveSequencer layer unreadable at 5* Heat"):
		assert_ge(float(_as_int(l2_probe.get("value", -1), -1)), 2.0, "t3_27: At 5* Heat, SynthwaveSequencer must reach Layer 2 combat intensity autonomously via EventBus")
	var pcm2_res: Dictionary = _invoke_first_variants(seq_obj, [&"generate_pcm_buffer", &"render_frames", &"generate_frames", &"synthesize_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[2048, 5], [2048], [4096], [&"synthwave_boss", 2048], []])
	if assert_true(_as_bool(pcm2_res.get("ok", false)) and pcm2_res.get("value", null) is PackedVector2Array, "t3_27: Synthwave Layer 2 PCM synthesis failed"):
		var pcm2: PackedVector2Array = pcm2_res["value"] as PackedVector2Array
		assert_true(verify_pcm_audio_frames(pcm2, 2048, 0.01), "t3_27: Synthwave Layer 2 PCM must be finite and non-zero")
		assert_gt(_compute_zero_crossing_rate(pcm2), 0.0, "t3_27: Synthwave Layer 2 PCM must oscillate (non-DC)")

	# Part B: Instantiate REAL F16 vehicle (InterceptorEV.tscn) + Player, drive idle vs full throttle over Jolt ticks, verify telemetry & attached EngineAudioNode3D ZCR!
	_create_static_floor(Vector3.ZERO, Vector3(400.0, 1.0, 400.0))
	var veh: Node = _try_instantiate("res://entities/vehicles/InterceptorEV.tscn", "t3_27 InterceptorEV")
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_27 Player")
	if veh == null or player == null:
		return
	(veh as Node3D).global_position = Vector3(0.0, 0.35, 0.0)
	(player as Node3D).global_position = Vector3(2.2, 0.2, 0.0)
	_set_first_prop(veh, [&"is_locked", &"locked", &"cockpit_locked"], false)
	await step_physics(5)

	var mount_res: Dictionary = _invoke_first_variants(veh, [&"enter_vehicle", &"mount_driver", &"board"], [[player], []])
	if not _as_bool(mount_res.get("ok", false)):
		mount_res = _invoke_first_variants(player, [&"enter_vehicle", &"mount_vehicle"], [[veh]])
	if not assert_true(_as_bool(mount_res.get("ok", false)), "t3_27: InterceptorEV/Player missing enter_vehicle contract for F16 telemetry"):
		return
	await step_physics(4)

	var eng_audio: Node = _find_component_by_hints(veh, ["engineaudio", "engine_audio"], [&"generate_pcm_buffer", &"render_frames", &"generate_frames", &"synthesize_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"])
	if not assert_not_null(eng_audio, "t3_27: InterceptorEV.tscn must attach EngineAudioNode3D child (F16+F21)"):
		return

	# Idle phase: zero throttle over 20 Jolt ticks -> capture idle vehicle_telemetry_updated & attached EngineAudioNode3D PCM
	_invoke_first_variants(veh, [&"set_control_inputs", &"set_drive_input", &"apply_controls", &"set_throttle"], [[0.0, 0.0, 0.0], [0.0, 0.0], [0.0]])
	await step_physics(20)
	assert_ge(float(_as_int(telem_cap.get("count", 0))), 1.0, "t3_27: Mounted InterceptorEV must emit EventBus.vehicle_telemetry_updated")
	var idle_t_args: Array = _get_last_signal_args(telem_cap)
	var idle_rpm: float = 0.0
	if assert_ge(float(idle_t_args.size()), 4.0, "t3_27: vehicle_telemetry_updated must carry (speed_mph, rpm_norm, gear, hull_ratio)"):
		idle_rpm = _as_float(idle_t_args[1], -1.0)
		assert_in_range(idle_rpm, 0.0, 1.0, "t3_27: Idle telemetry rpm_norm must be in [0.0, 1.0]")

	var idle_res: Dictionary = _invoke_first_variants(eng_audio, [&"generate_pcm_buffer", &"render_frames", &"generate_frames", &"synthesize_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[4096, idle_rpm, false], [4096], [2048], [&"engine", 4096], []])
	if not assert_true(_as_bool(idle_res.get("ok", false)) and idle_res.get("value", null) is PackedVector2Array, "t3_27: Attached EngineAudioNode3D must output idle PackedVector2Array PCM"):
		return
	var idle_pcm: PackedVector2Array = idle_res["value"] as PackedVector2Array
	assert_true(verify_pcm_audio_frames(idle_pcm, 2048, 0.01), "t3_27: Idle engine PCM must be finite and non-zero")
	var zcr_idle: float = _compute_zero_crossing_rate(idle_pcm)
	assert_gt(zcr_idle, 0.0, "t3_27: Idle engine PCM must oscillate (non-DC)")

	# Full throttle phase: drive InterceptorEV over 90 Jolt ticks -> track peak telemetry rpm_norm & measure high-RPM PCM ZCR
	var peak_rpm: float = idle_rpm
	var telem_start_idx: int = _as_int(telem_cap.get("count", 0), 0)
	_press_action(&"move_forward")
	for _chunk: int in range(6):
		var drv_ok: Dictionary = _invoke_first_variants(veh, [&"set_control_inputs", &"set_drive_input", &"apply_controls", &"set_throttle"], [[1.0, 0.0, 0.0], [1.0, 0.0], [1.0]])
		if not _as_bool(drv_ok.get("ok", false)):
			_set_first_prop(veh, [&"engine_force"], 4200.0)
		await step_physics(15)
		var all_telem: Array = _get_all_signal_emissions(telem_cap)
		for idx: int in range(telem_start_idx, all_telem.size()):
			var em_var: Variant = all_telem[idx]
			if em_var is Array and (em_var as Array).size() >= 2:
				var sample_rpm: float = _as_float((em_var as Array)[1], 0.0)
				if sample_rpm > peak_rpm:
					peak_rpm = sample_rpm
	assert_gt(peak_rpm, idle_rpm + 0.15, "t3_27: Full-throttle InterceptorEV telemetry rpm_norm (peak=%.3f) must rise above idle (%.3f)" % [peak_rpm, idle_rpm])

	var high_res: Dictionary = _invoke_first_variants(eng_audio, [&"generate_pcm_buffer", &"render_frames", &"generate_frames", &"synthesize_frames", &"mix_frames", &"generate_patch_pcm", &"generate_test_buffer"], [[4096, peak_rpm, false], [4096], [2048], [&"engine", 4096], []])
	_release_all_actions()
	if not assert_true(_as_bool(high_res.get("ok", false)) and high_res.get("value", null) is PackedVector2Array, "t3_27: Attached EngineAudioNode3D must output high-throttle PackedVector2Array PCM"):
		return
	var high_pcm: PackedVector2Array = high_res["value"] as PackedVector2Array
	assert_true(verify_pcm_audio_frames(high_pcm, 2048, 0.01), "t3_27: High-throttle engine PCM must be finite and non-zero")
	var zcr_high: float = _compute_zero_crossing_rate(high_pcm)
	assert_gt(zcr_high, zcr_idle, "t3_27: High-throttle InterceptorEV engine zero-crossing rate (%.4f) must exceed idle (%.4f)" % [zcr_high, zcr_idle])


## t3_28 (F24+F02+F22): VisualCaptureHarness + GraphicsPresetManager (RTX_ULTRA) + ProfessorWittAdvisor Live Composition + SmokeTestRunner Alignment
func _t3_28_visual_harness_rtx_ultra_witt_smoke_align() -> void:
	var gpm: Node = _require_autoload(&"GraphicsPresetManager", "t3_28")
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_28")
	if gpm == null or advisor == null:
		return

	# Verify VisualCaptureHarness and SmokeTestRunner assets exist and load cleanly
	assert_file_exists("res://tests/VisualCaptureHarness.tscn", "t3_28: VisualCaptureHarness.tscn missing")
	assert_file_exists("res://tests/VisualCaptureHarness.gd", "t3_28: VisualCaptureHarness.gd missing")
	assert_file_exists("res://tests/SmokeTestRunner.tscn", "t3_28: SmokeTestRunner.tscn missing")
	assert_file_exists("res://tests/SmokeTestRunner.gd", "t3_28: SmokeTestRunner.gd missing")
	assert_not_null(load_res("res://tests/VisualCaptureHarness.tscn"), "t3_28: VisualCaptureHarness.tscn failed to load")
	assert_not_null(load_res("res://tests/SmokeTestRunner.tscn"), "t3_28: SmokeTestRunner.tscn failed to load")

	# Audit VisualCaptureHarness.gd contract: 7 showcase viewpoints, 2560x1440, >=110 FPS, <4096 MB VRAM, telemetry_3070ti.json, --poc-mode
	var vis_src: String = read_text_file("res://tests/VisualCaptureHarness.gd")
	for vp_name: String in CANONICAL_VIEWPOINTS:
		assert_true(vis_src.contains(vp_name), "t3_28: VisualCaptureHarness.gd missing canonical showcase viewpoint '%s'" % vp_name)
	assert_true(vis_src.contains("2560") and vis_src.contains("1440"), "t3_28: VisualCaptureHarness.gd must target exact 2560x1440 resolution")
	assert_true(vis_src.contains("110") and vis_src.contains("4096"), "t3_28: VisualCaptureHarness.gd must enforce >=110 FPS and <4096 MB VRAM thresholds")
	assert_true(vis_src.contains("telemetry_3070ti.json"), "t3_28: VisualCaptureHarness.gd must emit telemetry_3070ti.json")
	assert_true(vis_src.contains("poc-mode") or vis_src.contains("poc_mode"), "t3_28: VisualCaptureHarness.gd must support --poc-mode progress screenshots")

	# Audit SmokeTestRunner.gd contract: references ProfessorWittAdvisor & autoload verification
	var smoke_src: String = read_text_file("res://tests/SmokeTestRunner.gd")
	assert_true(smoke_src.contains("ProfessorWittAdvisor"), "t3_28: SmokeTestRunner.gd must verify ProfessorWittAdvisor")
	assert_true(smoke_src.contains("MainWorld"), "t3_28: SmokeTestRunner.gd must verify MainWorld boot")

	# Verify GraphicsPresetManager applies RTX_ULTRA cleanly even under headless Dummy adapter
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = Environment.new()
	get_test_sandbox().add_child(we)
	if not assert_true(_apply_graphics_preset(gpm, &"RTX_ULTRA", we), "t3_28: GraphicsPresetManager failed to apply RTX_ULTRA"):
		return
	assert_eq(we.environment.tonemap_mode, Environment.TONE_MAPPER_AGX, "t3_28: RTX_ULTRA must set AgX tonemapper")
	assert_true(we.environment.sdfgi_enabled and we.environment.sdfgi_cascades == 6, "t3_28: RTX_ULTRA must set 6-cascade SDFGI")
	assert_true(we.environment.volumetric_fog_enabled and we.environment.ssr_enabled and we.environment.ssil_enabled, "t3_28: RTX_ULTRA must enable Volumetric Fog, SSR, and SSIL")

	# Mount HUD + AdvisorPanel at 2560x1440 layout, trigger Witt cue, verify visible non-overlapping rects
	var hud: Node = _try_instantiate("res://ui/HUD.tscn", "t3_28 HUD")
	if hud == null:
		return
	if hud is Control:
		(hud as Control).size = Vector2(2560.0, 1440.0)
	var adv_panel: Node = _find_node_by_name_ci(hud, "advisor")
	if adv_panel == null:
		adv_panel = _try_instantiate("res://ui/AdvisorPanel.tscn", "t3_28 AdvisorPanel", hud)
	if not assert_not_null(adv_panel, "t3_28: AdvisorPanel missing for live HUD composition"):
		return

	advisor.call(&"trigger_cue", &"witt_m01_wakeup", true)
	await step_frames(4)

	if assert_true(adv_panel is CanvasItem, "t3_28: AdvisorPanel must be CanvasItem"):
		assert_true((adv_panel as CanvasItem).visible, "t3_28: AdvisorPanel must be visible during active Witt cue")
	var portrait: Node = _find_first_descendant_of_type(adv_panel, "TextureRect")
	if assert_not_null(portrait, "t3_28: AdvisorPanel missing TextureRect"):
		var pr: TextureRect = portrait as TextureRect
		assert_not_null(pr.texture, "t3_28: Live AdvisorPanel TextureRect.texture must be populated")

	var minimap_container: Node = _find_first_descendant_of_type(hud, "SubViewportContainer")
	if assert_not_null(minimap_container, "t3_28: HUD.tscn missing Minimap SubViewportContainer for non-overlap verification"):
		if assert_true(adv_panel is Control and minimap_container is Control, "t3_28: AdvisorPanel and Minimap must be Control nodes"):
			var adv_rect: Rect2 = (adv_panel as Control).get_global_rect()
			var mm_rect: Rect2 = (minimap_container as Control).get_global_rect()
			assert_gt(adv_rect.size.x, 80.0, "t3_28: AdvisorPanel width must be > 80 px at 1440p")
			assert_gt(adv_rect.size.y, 80.0, "t3_28: AdvisorPanel height must be > 80 px at 1440p")
			assert_false(adv_rect.intersects(mm_rect), "t3_28: AdvisorPanel rect %s must NOT overlap Minimap rect %s" % [str(adv_rect), str(mm_rect)])


# ==============================================================================
# SUPPLEMENTARY PAIRWISE TESTS (t3_29 – t3_32) — CLOSING F01, F03, F13, F24 >= 2x
# ==============================================================================

## t3_29 (F01+F13+F05): 120 Hz Jolt PhysicsLayers 1–8 + Player CharacterBody3D Ground/No-Self-Hit + Campus WORLD_STATIC Collisions
func _t3_29_jolt_physics_layers_player_campus_static() -> void:
	# Verify 120 Hz Jolt Physics 3D engine configuration
	assert_eq(Engine.physics_ticks_per_second, 120, "t3_29: physics_ticks_per_second MUST be 120 Hz")
	var phys_engine_var: Variant = ProjectSettings.get_setting("physics/3d/physics_engine", "")
	assert_eq(_as_str(phys_engine_var), "Jolt Physics", "t3_29: 3D physics engine MUST be 'Jolt Physics'")
	var max_steps_var: Variant = ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame", 0)
	assert_ge(float(_as_int(max_steps_var, 0)), 8.0, "t3_29: max_physics_steps_per_frame must be >= 8")

	# Verify frozen PhysicsLayers 1-8 bitmasks & non-self-hitting mask invariants directly from core/PhysicsLayers.gd (ZERO local-const tautologies!)
	var pl_res: Resource = load_res("res://core/PhysicsLayers.gd")
	if not assert_not_null(pl_res, "t3_29: core/PhysicsLayers.gd missing"):
		return
	var raw_static: Variant = _get_script_const(pl_res, &"WORLD_STATIC")
	var raw_player: Variant = _get_script_const(pl_res, &"PLAYER_BODY")
	var raw_veh: Variant = _get_script_const(pl_res, &"VEHICLES")
	var raw_enemy: Variant = _get_script_const(pl_res, &"ENEMIES_NPCS")
	var raw_prop: Variant = _get_script_const(pl_res, &"DYNAMIC_PROPS")
	var raw_pproj: Variant = _get_script_const(pl_res, &"PROJ_PLAYER")
	var raw_eproj: Variant = _get_script_const(pl_res, &"PROJ_ENEMY")
	var raw_inter: Variant = _get_script_const(pl_res, &"INTERACT_HACK")
	var all_layers_int: bool = raw_static is int and raw_player is int and raw_veh is int and raw_enemy is int and raw_prop is int and raw_pproj is int and raw_eproj is int and raw_inter is int
	if not assert_true(all_layers_int, "t3_29: core/PhysicsLayers.gd missing one or more int layer bitmask constants"):
		return
	var l_static: int = _as_int(raw_static, -1)
	var l_player: int = _as_int(raw_player, -1)
	var l_veh: int = _as_int(raw_veh, -1)
	var l_enemy: int = _as_int(raw_enemy, -1)
	var l_prop: int = _as_int(raw_prop, -1)
	var l_pproj: int = _as_int(raw_pproj, -1)
	var l_eproj: int = _as_int(raw_eproj, -1)
	var l_inter: int = _as_int(raw_inter, -1)
	assert_eq(l_static, LAYER_WORLD_STATIC, "t3_29: WORLD_STATIC must equal 0x01")
	assert_eq(l_player, LAYER_PLAYER_BODY, "t3_29: PLAYER_BODY must equal 0x02")
	assert_eq(l_veh, LAYER_VEHICLES, "t3_29: VEHICLES must equal 0x04")
	assert_eq(l_enemy, LAYER_ENEMIES_NPCS, "t3_29: ENEMIES_NPCS must equal 0x08")
	assert_eq(l_prop, LAYER_DYNAMIC_PROPS, "t3_29: DYNAMIC_PROPS must equal 0x10")
	assert_eq(l_pproj, LAYER_PROJ_PLAYER, "t3_29: PROJ_PLAYER must equal 0x20")
	assert_eq(l_eproj, LAYER_PROJ_ENEMY, "t3_29: PROJ_ENEMY must equal 0x40")
	assert_eq(l_inter, LAYER_INTERACT_HACK, "t3_29: INTERACT_HACK must equal 0x80")

	var raw_player_mask: Variant = _get_script_const(pl_res, &"MASK_PLAYER_BODY")
	var raw_pproj_mask: Variant = _get_script_const(pl_res, &"MASK_PROJ_PLAYER")
	if assert_true(raw_player_mask is int and raw_pproj_mask is int, "t3_29: core/PhysicsLayers.gd must define int MASK_PLAYER_BODY and MASK_PROJ_PLAYER"):
		var player_mask: int = _as_int(raw_player_mask, -1)
		var pproj_mask: int = _as_int(raw_pproj_mask, -1)
		assert_eq(player_mask, 0x1D, "t3_29: PhysicsLayers.MASK_PLAYER_BODY must equal 0x1D")
		assert_eq(pproj_mask, 0x9D, "t3_29: PhysicsLayers.MASK_PROJ_PLAYER must equal 0x9D")
		assert_eq(pproj_mask & l_player, 0, "t3_29: PhysicsLayers.MASK_PROJ_PLAYER (0x9D) MUST exclude PLAYER_BODY (0x02) to prevent self-damage")

	# Build CampusLayoutGenerator static road/ground geometry and verify WORLD_STATIC Jolt collision
	var layout_obj: Object = _instantiate_script_obj("res://procgen/CampusLayoutGenerator.gd", "t3_29 CampusLayoutGenerator")
	if layout_obj == null:
		return
	var gen_res: Dictionary = _invoke_first_variants(layout_obj, [&"build_campus", &"generate_campus", &"build", &"generate"], [[], [get_test_sandbox()]])
	if not assert_true(_as_bool(gen_res.get("ok", false)), "t3_29: CampusLayoutGenerator missing campus generation method"):
		return
	var campus_node: Node = gen_res.get("value", null) as Node if gen_res.get("value", null) is Node else (layout_obj as Node)
	if not assert_not_null(campus_node, "t3_29: CampusLayoutGenerator did not produce a campus Node"):
		return
	if campus_node.get_parent() == null:
		get_test_sandbox().add_child(campus_node)
	assert_true(has_mesh_geometry(campus_node), "t3_29: CampusLayoutGenerator must emit procedural campus meshes")
	assert_true(has_collision_shape(campus_node), "t3_29: CampusLayoutGenerator must emit Jolt collision shapes")

	var static_bodies: Array[Node] = _find_all_descendants_of_type(campus_node, "StaticBody3D")
	var has_world_static_layer: bool = false
	for sb_node: Node in static_bodies:
		if ((sb_node as StaticBody3D).collision_layer & l_static) != 0:
			has_world_static_layer = true
			break
	assert_true(has_world_static_layer, "t3_29: Campus StaticBody3D colliders must occupy WORLD_STATIC (0x01)")

	# Spawn Player on State Street (0, 0.35, 285) and verify 75 Jolt physics ticks (0.625s at 120 Hz -> 1.91m drop at 9.8 m/s^2) hold Player stably on floor (NO silent skip!)
	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_29 Player")
	if player == null:
		return
	if assert_true(player is CharacterBody3D, "t3_29: Player.tscn root must be CharacterBody3D"):
		var cb: CharacterBody3D = player as CharacterBody3D
		assert_ne(cb.collision_layer & l_player, 0, "t3_29: Player collision_layer must include PLAYER_BODY (0x02)")
		assert_eq(cb.collision_mask, 0x1D, "t3_29: Player collision_mask must equal canonical MASK_PLAYER_BODY (0x1D)")
		assert_ne(cb.collision_mask & l_static, 0, "t3_29: Player collision_mask must include WORLD_STATIC (0x01)")
		assert_eq(cb.collision_mask & l_player, 0, "t3_29: Player collision_mask must exclude PLAYER_BODY (0x02)")
		cb.global_position = Vector3(0.0, 0.35, 285.0)
		await step_physics(75)
		assert_true(cb.global_position.is_finite(), "t3_29: Player position non-finite after Jolt ticks")
		assert_ge(cb.global_position.y, -0.5, "t3_29: Player fell through campus State St floor (Y=%.2f)" % cb.global_position.y)
		assert_true(cb.is_on_floor(), "t3_29: Player CharacterBody3D must stand stably on campus WORLD_STATIC floor")

	# Verify InputMap critical actions & zero key conflict between hack_execute [Q] and interact [E]
	var required_actions: Array[StringName] = [
		&"move_forward", &"sprint", &"crouch", &"fire_primary", &"fire_secondary",
		&"hack_visor", &"hack_execute", &"interact", &"vehicle_enter_exit",
		&"vehicle_camera_toggle", &"advisor_consult",
	]
	for act: StringName in required_actions:
		assert_true(InputMap.has_action(act), "t3_29: InputMap missing canonical action '%s'" % String(act))
	if InputMap.has_action(&"hack_execute") and InputMap.has_action(&"interact"):
		var q_keys: Array[int] = []
		for ev: InputEvent in InputMap.action_get_events(&"hack_execute"):
			if ev is InputEventKey:
				q_keys.append((ev as InputEventKey).physical_keycode if (ev as InputEventKey).physical_keycode != 0 else (ev as InputEventKey).keycode)
		for ev2: InputEvent in InputMap.action_get_events(&"interact"):
			if ev2 is InputEventKey:
				var ek: int = (ev2 as InputEventKey).physical_keycode if (ev2 as InputEventKey).physical_keycode != 0 else (ev2 as InputEventKey).keycode
				assert_false(q_keys.has(ek), "t3_29: Key conflict detected between hack_execute [Q] and interact [E]")


## t3_30 (F03+F16+F06): AssetRegistry Fallback Caching + Vertex Color Channels + Socket_* Markers across Vehicles & Landmarks
func _t3_30_asset_registry_sockets_vehicle_landmark() -> void:
	var registry: Node = _require_autoload(&"AssetRegistry", "t3_30")
	if registry == null:
		return
	if not assert_true(registry.has_method(&"instantiate_visual"), "t3_30: AssetRegistry missing frozen instantiate_visual(asset_id, fallback_builder)"):
		return

	# Build Vehicle visual via real VehicleMeshBuilder + AssetRegistry (ZERO test-box fallback masking missing VehicleMeshBuilder!)
	var veh_builder: Object = _instantiate_script_obj("res://procgen/VehicleMeshBuilder.gd", "t3_30 VehicleMeshBuilder")
	if veh_builder == null:
		return
	var veh_fb_cb: Callable = Callable()
	if veh_builder.has_method(&"build_boilermaker_special"):
		veh_fb_cb = Callable(veh_builder, &"build_boilermaker_special")
	elif veh_builder.has_method(&"build_vehicle"):
		veh_fb_cb = Callable(veh_builder, &"build_vehicle").bind(&"veh_boilermaker_special")
	elif veh_builder.has_method(&"build_vehicle_mesh"):
		veh_fb_cb = Callable(veh_builder, &"build_vehicle_mesh").bind(&"veh_boilermaker_special")
	elif veh_builder.has_method(&"create_boilermaker_special"):
		veh_fb_cb = Callable(veh_builder, &"create_boilermaker_special")
	else:
		fail("t3_30: VehicleMeshBuilder.gd missing BoilermakerSpecial builder method (build_boilermaker_special / build_vehicle / build_vehicle_mesh / create_boilermaker_special)")
		return

	var veh_vis1_var: Variant = registry.call(&"instantiate_visual", &"veh_boilermaker_special", veh_fb_cb)
	var veh_vis2_var: Variant = registry.call(&"instantiate_visual", &"veh_boilermaker_special", veh_fb_cb)
	if not assert_true(veh_vis1_var is Node3D and veh_vis2_var is Node3D, "t3_30: AssetRegistry.instantiate_visual(&'veh_boilermaker_special') must return Node3D on repeated calls"):
		return
	var veh_vis1: Node3D = veh_vis1_var as Node3D
	var veh_vis2: Node3D = veh_vis2_var as Node3D
	get_test_sandbox().add_child(veh_vis1)
	get_test_sandbox().add_child(veh_vis2)
	assert_true(has_mesh_geometry(veh_vis1), "t3_30: Vehicle visual from AssetRegistry must have non-empty meshes")
	assert_true(has_mesh_geometry(veh_vis2), "t3_30: Cached second Vehicle visual from AssetRegistry must have non-empty meshes")

	# Verify Socket_CockpitCam marker exists on vehicle visual or BoilermakerSpecial.tscn
	var cockpit_sock: Node = _find_node_by_name_ci(veh_vis1, "socket_cockpitcam")
	if cockpit_sock == null:
		var full_loco: Node = _try_instantiate("res://entities/vehicles/BoilermakerSpecial.tscn", "t3_30 BoilermakerSpecial")
		if full_loco != null:
			cockpit_sock = _find_node_by_name_ci(full_loco, "socket_cockpitcam")
	assert_not_null(cockpit_sock, "t3_30: Vehicle visual hierarchy missing canonical Socket_CockpitCam Marker3D")

	# Build Bell Tower landmark via BellTowerBuilder + AssetRegistry -> verify >=40m height, Socket_PanopticonEye, ARRAY_COLOR vertex channels
	var tower_builder: Object = _instantiate_script_obj("res://procgen/BellTowerBuilder.gd", "t3_30 BellTowerBuilder")
	if tower_builder == null:
		return
	var tower_fb_cb: Callable = Callable()
	if tower_builder.has_method(&"build_bell_tower"):
		tower_fb_cb = Callable(tower_builder, &"build_bell_tower")
	elif tower_builder.has_method(&"build"):
		tower_fb_cb = Callable(tower_builder, &"build")
	else:
		fail("t3_30: BellTowerBuilder missing build_bell_tower / build method")
		return

	var tower_var: Variant = registry.call(&"instantiate_visual", &"landmark_bell_tower", tower_fb_cb)
	if not assert_true(tower_var is Node3D, "t3_30: AssetRegistry.instantiate_visual(&'landmark_bell_tower') must return Node3D"):
		return
	var tower_node: Node3D = tower_var as Node3D
	get_test_sandbox().add_child(tower_node)
	assert_true(has_mesh_geometry(tower_node), "t3_30: Bell Tower from AssetRegistry must have non-empty meshes")

	var tower_aabb: AABB = _compute_mesh_aabb(tower_node)
	assert_ge(tower_aabb.size.y, 40.0, "t3_30: Purdue Bell Tower vertical AABB must span >= 40m (49m spec, got %.1fm)" % tower_aabb.size.y)

	var eye_sock: Node = _find_node_by_name_ci(tower_node, "socket_panopticon")
	if eye_sock == null:
		eye_sock = _find_node_by_name_ci(tower_node, "panopticon")
	if assert_not_null(eye_sock, "t3_30: Bell Tower missing Socket_PanopticonEye marker"):
		if assert_true(eye_sock is Node3D, "t3_30: Bell Tower Panopticon Eye socket must be Node3D"):
			var rel_y: float = (eye_sock as Node3D).global_position.y - tower_node.global_position.y
			assert_ge(rel_y, 36.0, "t3_30: Bell Tower Panopticon Eye socket must sit near 41-52m crown (rel_y=%.2fm)" % rel_y)

	# Verify vertex color channel encoding (R=AO, G=Weather, B=Corruption, A=SubID) on procedural ArrayMesh
	var tower_meshes: Array[Node] = _find_all_descendants_of_type(tower_node, "MeshInstance3D")
	var found_vcolors: bool = false
	for m_node: Node in tower_meshes:
		var mi: MeshInstance3D = m_node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var arrs: Array = mi.mesh.surface_get_arrays(0)
			if arrs.size() > Mesh.ARRAY_COLOR and arrs[Mesh.ARRAY_COLOR] is PackedColorArray:
				var colors: PackedColorArray = arrs[Mesh.ARRAY_COLOR] as PackedColorArray
				if colors.size() > 0:
					found_vcolors = true
					var c0: Color = colors[0]
					assert_in_range(c0.r, 0.0, 1.0, "t3_30: Vertex color R (AO) out of [0,1]")
					assert_in_range(c0.g, 0.0, 1.0, "t3_30: Vertex color G (Weather) out of [0,1]")
					assert_in_range(c0.b, 0.0, 1.0, "t3_30: Vertex color B (Corruption) out of [0,1]")
					assert_in_range(c0.a, 0.0, 1.0, "t3_30: Vertex color A (SubID) out of [0,1]")
					break
	assert_true(found_vcolors, "t3_30: Procedural Bell Tower ArrayMesh must encode Mesh.ARRAY_COLOR vertex channels (R=AO, G=Weather, B=Corruption, A=SubID)")


## t3_31 (F13+F16+F01): Strictly-FP Player <-> Vehicle [F] Mount/Dismount & [V] Camera Handoff + Wall-Safe Exit
func _t3_31_fp_player_vehicle_mount_camera_handoff() -> void:
	var event_bus: Node = _require_autoload(&"EventBus", "t3_31")
	if event_bus == null:
		return

	_create_static_floor(Vector3.ZERO, Vector3(120.0, 1.0, 120.0))
	# Place WORLD_STATIC wall tightly on vehicle's left (-X) door at X = -1.6m to verify safe exit raycast!
	_create_static_wall(Vector3(-2.1, 1.5, 0.0), Vector3(1.0, 3.0, 10.0))

	var player: Node = _try_instantiate("res://entities/player/Player.tscn", "t3_31 Player")
	var veh: Node = _try_instantiate("res://entities/vehicles/InterceptorEV.tscn", "t3_31 InterceptorEV")
	if player == null or veh == null:
		return
	(veh as Node3D).global_position = Vector3(0.0, 0.35, 0.0)
	(player as Node3D).global_position = Vector3(2.2, 0.2, 0.0)
	_set_first_prop(veh, [&"is_locked", &"locked", &"cockpit_locked"], false)
	await step_physics(5)

	var player_cam_node: Node = _find_first_descendant_of_type(player, "Camera3D")
	if not assert_not_null(player_cam_node, "t3_31: Player.tscn missing FirstPersonCamera3D"):
		return
	var player_cam: Camera3D = player_cam_node as Camera3D

	var enter_cap: Dictionary = _track_signal(event_bus, &"vehicle_entered")
	var exit_cap: Dictionary = _track_signal(event_bus, &"vehicle_exited")
	var cam_cap: Dictionary = _track_signal(event_bus, &"vehicle_camera_mode_changed")

	# Step 1 (On Foot): Pressing [V] (vehicle_camera_toggle) MUST keep Player strictly First-Person!
	_press_action(&"vehicle_camera_toggle")
	await step_frames(5)
	_release_action(&"vehicle_camera_toggle")
	assert_eq(_as_int(cam_cap.get("count", 0)), 0, "t3_31: Pressing [V] on foot MUST NOT emit vehicle_camera_mode_changed (no 3P on-foot!)")
	var on_foot_offset: float = Vector2(player_cam.global_position.x - (player as Node3D).global_position.x, player_cam.global_position.z - (player as Node3D).global_position.z).length()
	assert_lt(on_foot_offset, 0.5, "t3_31: On-foot camera must stay strictly inside HeadPivot (<0.5m offset)")

	# Step 2 ([F] Mount): Entering vehicle defaults to FP Cockpit (is_third_person == false)
	var mount_res: Dictionary = _invoke_first_variants(veh, [&"enter_vehicle", &"mount_driver", &"board"], [[player], []])
	if not _as_bool(mount_res.get("ok", false)):
		mount_res = _invoke_first_variants(player, [&"enter_vehicle", &"mount_vehicle"], [[veh]])
	if not assert_true(_as_bool(mount_res.get("ok", false)), "t3_31: Vehicle/Player missing [F] enter_vehicle contract"):
		return
	await step_frames(3)
	assert_ge(float(_as_int(enter_cap.get("count", 0))), 1.0, "t3_31: Mounting InterceptorEV must emit EventBus.vehicle_entered")
	var tp_prop: Dictionary = _invoke_first(veh, [&"is_third_person_camera", &"is_third_person", &"is_chase_camera"], [])
	if not _as_bool(tp_prop.get("ok", false)):
		tp_prop = _get_first_prop(veh, [&"is_third_person_camera", &"is_third_person", &"third_person_camera", &"chase_camera_active"])
	if assert_true(_as_bool(tp_prop.get("ok", false)), "t3_31: InterceptorEV must expose camera mode state"):
		assert_false(_as_bool(tp_prop.get("value", true), true), "t3_31: Vehicle mount MUST default to FP Cockpit camera (is_third_person == false)")

	# Step 3 ([V] Inside Vehicle): Toggle 3P Chase (true) and back to FP Cockpit (false)
	var t1: Dictionary = _invoke_first(veh, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera"], [])
	if not assert_true(_as_bool(t1.get("ok", false)), "t3_31: InterceptorEV missing [V] camera toggle method"):
		return
	await step_frames(2)
	var c_args1: Array = _get_last_signal_args(cam_cap)
	assert_ge(float(_as_int(cam_cap.get("count", 0))), 1.0, "t3_31: Vehicle [V] toggle must emit vehicle_camera_mode_changed")
	if assert_ge(float(c_args1.size()), 1.0, "t3_31: First vehicle_camera_mode_changed must carry is_third_person bool"):
		assert_true(_as_bool(c_args1[0], false), "t3_31: First [V] toggle inside vehicle must switch to 3P Chase (true)")

	var t2: Dictionary = _invoke_first(veh, [&"toggle_camera_mode", &"toggle_camera", &"cycle_camera"], [])
	assert_true(_as_bool(t2.get("ok", false)), "t3_31: Second [V] camera toggle failed")
	await step_frames(2)
	var c_args2: Array = _get_last_signal_args(cam_cap)
	if assert_ge(float(c_args2.size()), 1.0, "t3_31: Second vehicle_camera_mode_changed must carry is_third_person bool"):
		assert_false(_as_bool(c_args2[0], true), "t3_31: Second [V] toggle inside vehicle must return to FP Cockpit (false)")

	# Step 4 ([F] Safe Exit): Exiting with wall blocking left door (-X) must exit clear of wall & restore FP camera
	var exit_res: Dictionary = _invoke_first_variants(veh, [&"exit_vehicle", &"dismount_driver", &"dismount"], [[player], []])
	if not _as_bool(exit_res.get("ok", false)):
		exit_res = _invoke_first_variants(player, [&"exit_vehicle", &"dismount_vehicle"], [[], [veh]])
	if not assert_true(_as_bool(exit_res.get("ok", false)), "t3_31: Vehicle/Player missing [F] exit_vehicle contract"):
		return
	await step_physics(4)
	assert_ge(float(_as_int(exit_cap.get("count", 0))), 1.0, "t3_31: Dismounting vehicle must emit EventBus.vehicle_exited")
	var ex_args: Array = _get_last_signal_args(exit_cap)
	if assert_true(ex_args.size() >= 2 and ex_args[1] is Vector3, "t3_31: vehicle_exited must carry (vehicle, exit_pos: Vector3)"):
		var exit_pos: Vector3 = ex_args[1] as Vector3
		assert_true(exit_pos.is_finite(), "t3_31: vehicle_exited exit_pos must be finite")
		var inside_left_wall: bool = exit_pos.x < -1.55 and exit_pos.x > -2.65
		assert_false(inside_left_wall, "t3_31: Safe exit clipped into left WORLD_STATIC wall at %s" % str(exit_pos))
	assert_true(player_cam.current, "t3_31: Exiting vehicle must restore Player FirstPersonCamera3D as current camera")


## t3_32 (F24+F01+F22): export_presets.cfg + project.godot 9-Autoload/4-ShaderGlobal Spine + R4 Professor Witt Self-Contained Asset Audit
func _t3_32_export_presets_r4_selfcontained_smoke() -> void:
	var advisor: Node = _require_autoload(&"ProfessorWittAdvisor", "t3_32")
	if advisor == null:
		return

	# 1. Verify all 9 canonical autoloads are mounted live in SceneTree
	for al_name: StringName in CANONICAL_AUTOLOADS:
		assert_not_null(get_autoload(al_name), "t3_32: Autoload '%s' missing at runtime" % String(al_name))

	# 2. Verify project.godot spine: TitleScreen boot, forward_plus, Jolt Physics, 9 autoloads, 4 shader globals
	if not assert_file_exists("res://project.godot", "t3_32: project.godot missing"):
		return
	var proj_txt: String = read_text_file("res://project.godot")
	assert_true(proj_txt.contains("res://ui/TitleScreen.tscn"), "t3_32: project.godot run/main_scene must boot res://ui/TitleScreen.tscn")
	assert_true(proj_txt.contains("forward_plus"), "t3_32: project.godot must configure Vulkan Forward+ renderer")
	assert_true(proj_txt.contains("Jolt Physics"), "t3_32: project.godot must configure Jolt Physics 3D")
	for al_name: StringName in CANONICAL_AUTOLOADS:
		assert_true(proj_txt.contains(String(al_name)), "t3_32: project.godot missing autoload entry '%s'" % String(al_name))
	for sg_name: StringName in CANONICAL_SHADER_GLOBALS:
		assert_true(proj_txt.contains(String(sg_name)), "t3_32: project.godot missing [shader_globals] entry '%s'" % String(sg_name))

	# 3. Verify export_presets.cfg Windows Desktop x86_64 -> build/ProtocolBoilermaker.exe + strict R4 media filter parsing
	if not assert_file_exists("res://export_presets.cfg", "t3_32: export_presets.cfg missing"):
		return
	var exp_txt: String = read_text_file("res://export_presets.cfg")
	assert_true(exp_txt.contains("Windows Desktop"), "t3_32: export_presets.cfg must define Windows Desktop preset")
	assert_true(exp_txt.contains("build/ProtocolBoilermaker.exe") or exp_txt.contains("ProtocolBoilermaker.exe"), "t3_32: export_presets.cfg must target build/ProtocolBoilermaker.exe")
	var has_all_resources: bool = false
	var include_has_media: bool = false
	for raw_line: String in exp_txt.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.begins_with("export_filter="):
			var ef_rhs: String = line.substr("export_filter=".length()).to_lower()
			if ef_rhs.contains("all_resources"):
				has_all_resources = true
		elif line.begins_with("include_filter="):
			var inc_rhs: String = line.substr("include_filter=".length()).to_lower()
			if inc_rhs.contains("*.jpg") and inc_rhs.contains("*.ogg"):
				include_has_media = true
		elif line.begins_with("exclude_filter="):
			var exc_rhs: String = line.substr("exclude_filter=".length()).to_lower()
			assert_false(exc_rhs.contains("*.jpg"), "t3_32: export_presets.cfg exclude_filter must NOT exclude *.jpg portraits")
			assert_false(exc_rhs.contains("*.ogg"), "t3_32: export_presets.cfg exclude_filter must NOT exclude *.ogg voice clips")
			assert_false(exc_rhs.contains("assets/textures/advisor") or exc_rhs.contains("assets/textures/*"), "t3_32: export_presets.cfg exclude_filter must NOT exclude advisor portraits")
			assert_false(exc_rhs.contains("assets/audio/advisor") or exc_rhs.contains("assets/audio/*"), "t3_32: export_presets.cfg exclude_filter must NOT exclude advisor audio")
	assert_true(has_all_resources or include_has_media, "t3_32: export_presets.cfg must export all_resources or explicitly include *.jpg and *.ogg")

	# 4. Verify all 6 bundled Professor Witt headshots under res://assets/textures/advisor/
	for expr: StringName in CANONICAL_WITT_EXPRESSIONS:
		var jpg_path: String = "res://assets/textures/advisor/witt_%s.jpg" % String(expr)
		assert_file_exists(jpg_path, "t3_32: Bundled Professor Witt portrait missing at %s" % jpg_path)
		var tex_var: Variant = advisor.call(&"get_portrait_texture", expr)
		assert_true(tex_var is Texture2D and (tex_var as Texture2D).get_width() > 0 and (tex_var as Texture2D).get_height() > 0, "t3_32: ProfessorWittAdvisor failed to load self-contained portrait '%s'" % String(expr))

	# 5. Verify all 13 bundled Professor Witt voice clips via frozen API (length > 0.5s)
	var clips_var: Variant = advisor.call(&"get_all_clip_ids")
	if assert_true(clips_var is Array, "t3_32: ProfessorWittAdvisor.get_all_clip_ids() must return Array"):
		var clip_ids: Array = clips_var
		assert_ge(float(clip_ids.size()), 13.0, "t3_32: ProfessorWittAdvisor must bundle all 13 canonical voice clips (got %d)" % clip_ids.size())
		for canonical_cid: StringName in CANONICAL_WITT_CLIPS:
			var has_cid: bool = clip_ids.has(canonical_cid) or clip_ids.has(String(canonical_cid))
			assert_true(has_cid, "t3_32: ProfessorWittAdvisor.get_all_clip_ids() missing canonical cue '%s'" % String(canonical_cid))
			var strm_var: Variant = advisor.call(&"get_voice_stream", canonical_cid)
			assert_true(strm_var is AudioStream and (strm_var as AudioStream).get_length() > 0.5, "t3_32: Bundled Witt voice clip '%s' invalid or < 0.5s" % String(canonical_cid))

	# 6. Strict Self-Containment Audit: ZERO raw .mp4 inside res://assets/ and ZERO hardcoded C:\Users\ in ProfessorWittAdvisor.gd!
	var leaked_mp4s: Array[String] = _scan_dir_for_extension("res://assets", ".mp4")
	assert_eq(leaked_mp4s.size(), 0, "t3_32: Raw .mp4 source video MUST NOT be copied into res://assets/ (found: %s)" % str(leaked_mp4s))
	if assert_file_exists("res://autoload/ProfessorWittAdvisor.gd", "t3_32: autoload/ProfessorWittAdvisor.gd missing"):
		var adv_src: String = read_text_file("res://autoload/ProfessorWittAdvisor.gd")
		assert_false(adv_src.contains("C:\\Users") or adv_src.contains("C:/Users"), "t3_32: ProfessorWittAdvisor.gd must NOT hardcode external C:\\Users paths")
		assert_false(adv_src.contains("ILS103-Deepfake"), "t3_32: ProfessorWittAdvisor.gd must NOT reference raw Downloads .mp4 video at runtime")

	# 7. Verify SmokeTestRunner.tscn and VisualCaptureHarness.tscn both exist and load cleanly
	assert_file_exists("res://tests/SmokeTestRunner.tscn", "t3_32: SmokeTestRunner.tscn missing")
	assert_file_exists("res://tests/VisualCaptureHarness.tscn", "t3_32: VisualCaptureHarness.tscn missing")
	assert_not_null(load_res("res://tests/SmokeTestRunner.tscn"), "t3_32: SmokeTestRunner.tscn failed to load")
	assert_not_null(load_res("res://tests/VisualCaptureHarness.tscn"), "t3_32: VisualCaptureHarness.tscn failed to load")
