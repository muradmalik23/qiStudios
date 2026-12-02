extends "res://tests/e2e/E2ETestBase.gd"

# Headless 11-criterion Smoke Test Runner for Protocol: Boilermaker.
# Zero compile-time coupling to implementation files outside tests/.
# Prints [SMOKE PASS] / [SMOKE FAIL] per criterion + [SMOKE SUMMARY], exiting 0 iff all 11 pass.

const REQUIRED_AUTOLOADS: Array[StringName] = [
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

const REQUIRED_EVENTBUS_SIGNALS: Array[StringName] = [
	&"player_health_changed",
	&"player_damaged",
	&"weapon_fired",
	&"cyber_ram_changed",
	&"hack_mode_toggled",
	&"hack_executed",
	&"emp_detonated",
	&"vehicle_entered",
	&"vehicle_exited",
	&"vehicle_telemetry_updated",
	&"heat_level_changed",
	&"panopticon_lock_changed",
	&"enemy_eliminated",
	&"mission_started",
	&"mission_objective_updated",
	&"mission_completed",
	&"aurelius_broadcast",
	&"graphics_preset_changed",
	&"weather_state_changed",
	&"advisor_message",
	&"advisor_dismissed",
	&"weapon_switched",
	&"quickhack_selected",
	&"vehicle_camera_mode_changed",
	&"grit_tokens_changed",
	&"audio_log_collected",
	&"radio_station_changed",
	&"boss_health_changed",
	&"ending_triggered",
	&"garage_opened",
	&"interaction_prompt_changed",
]

const REQUIRED_AUDIO_BUSES: Array[String] = [
	"Master",
	"SFX_World",
	"Vehicles",
	"Music_Synthwave",
	"Voice_Aurelius",
	"Voice_Advisor",
]

const REQUIRED_SHADER_GLOBALS: Array[String] = [
	"global_rain_wetness",
	"global_corruption_pulse",
	"global_panopticon_origin",
	"global_emp_wave",
]

const WITT_EXPRESSIONS: Array[String] = [
	"calm",
	"encouraging",
	"concerned",
	"skeptical",
	"profile_left",
	"profile_right",
]

const WITT_VOICE_CUES: Array[String] = [
	"witt_m01_wakeup",
	"witt_m01_complete",
	"witt_m02_spire",
	"witt_m03_walc_stealth",
	"witt_m03_vance_reveal",
	"witt_m04_fountain_pete",
	"witt_m05_lawson_siege",
	"witt_m06_final_choice",
	"witt_heat_high",
	"witt_low_hp",
	"witt_grass_violation",
	"witt_freeroam_welcome",
	"witt_landmark_tip",
]

const WEAPON_IDS: Array[StringName] = [
	&"coil_nailer_2k1",
	&"cryo_scatter_12",
	&"zucrow_carbine",
	&"lorentz_railgun",
]

const QUICKHACK_IDS: Array[StringName] = [
	&"hack_short_circuit",
	&"hack_optic_blind",
	&"hack_iff_frenzy",
	&"hack_can_hijack",
]

const VEHICLE_SCENES: Dictionary = {
	&"veh_spin_scooter": "res://entities/vehicles/HoverMicro.tscn",
	&"veh_turbo_gator": "res://entities/vehicles/StarshipCarrier.tscn",
	&"veh_pupd_interceptor": "res://entities/vehicles/InterceptorEV.tscn",
	&"veh_boilermaker_special": "res://entities/vehicles/BoilermakerSpecial.tscn",
}

const ENEMY_SCENES: Dictionary = {
	&"enemy_star_stalker": "res://entities/enemies/StarshipEnforcer.tscn",
	&"enemy_valkyrie_drone": "res://entities/enemies/PanopticonDrone.tscn",
	&"enemy_boiler_hound": "res://entities/enemies/HeavyQuadMech.tscn",
	&"enemy_hotbox_mortar": "res://entities/enemies/HotBoxMortar.tscn",
}

const MISSION_IDS: Array[StringName] = [
	&"M01_dead_week_wakeup",
	&"M02_grand_theft_boilermaker",
	&"M03_silent_study_walc",
	&"M04_midnight_fountain_run",
	&"M05_zero_day_lawson",
	&"M06_under_the_bell_tower",
]

const MISSION_SCRIPTS: Array[String] = [
	"res://missions/MissionCatalog.gd",
	"res://missions/M01_DeadWeekWakeup.gd",
	"res://missions/M02_GrandTheftBoilermaker.gd",
	"res://missions/M03_SilentStudyWalc.gd",
	"res://missions/M04_MidnightFountainRun.gd",
	"res://missions/M05_ZeroDayLawson.gd",
	"res://missions/M06_UnderTheBellTower.gd",
	"res://missions/FreeRoamActivities.gd",
]

const SIDE_ACTIVITY_IDS: Array[StringName] = [
	&"side_grand_prix",
	&"side_rootkit_relay",
	&"side_swarm_bounty",
	&"side_cryo_drop",
]


func get_suite_name() -> String:
	return "SmokeTestRunner"


func get_tier() -> int:
	return 0


func _ready() -> void:
	call_deferred(&"_run_smoke")


func register_tests() -> void:
	add_test("S01_autoloads_and_runtime_config", "F01", _test_s01_autoloads_and_runtime_config)
	add_test("S02_seven_custom_shaders", "F04", _test_s02_seven_custom_shaders)
	add_test("S03_mainworld_campus_landmarks_tunnels_callboxes", "F05-F07,F11", _test_s03_mainworld_campus)
	add_test("S04_player_fp_weapons_grenades_quickhacks", "F13-F15", _test_s04_player_combat_hacking)
	add_test("S05_vehicles_cockpit_camera_jolt_120hz", "F16", _test_s05_vehicles_cockpit_jolt)
	add_test("S06_enemies_and_pete_omega_3_phases", "F17", _test_s06_enemies_and_boss)
	add_test("S07_five_star_heat_and_callbox_wipe", "F11-F12", _test_s07_heat_and_callbox)
	add_test("S08_campaign_m01_m06_endings_freeroam", "F18-F19", _test_s08_campaign_endings_freeroam)
	add_test("S09_professor_witt_advisor_r4", "F22", _test_s09_professor_witt_r4)
	add_test("S10_json_save_load_roundtrip", "F23", _test_s10_json_save_load)
	add_test("S11_procedural_dsp_audio_pcm", "F21", _test_s11_procedural_dsp_pcm)


func _run_smoke() -> void:
	var json_out: String = _parse_json_out(OS.get_cmdline_user_args())
	print("[SMOKE] Starting Protocol: Boilermaker 11-criterion headless smoke suite...")

	var report: Dictionary = await run_suite("")
	var total: int = int(report.get("total", 0))
	var passed: int = int(report.get("passed", 0))
	var failed: int = int(report.get("failed", 0))
	var dur_ms: int = int(report.get("duration_ms", 0))

	var results_raw: Variant = report.get("results", [])
	if results_raw is Array:
		for item: Variant in (results_raw as Array):
			if item is Dictionary:
				var r: Dictionary = item as Dictionary
				var ok: bool = bool(r.get("passed", false))
				var rid: String = str(r.get("id", "unknown"))
				var rdur: int = int(r.get("duration_ms", 0))
				var tag: String = "[SMOKE PASS]" if ok else "[SMOKE FAIL]"
				print("%s %s (%d ms)" % [tag, rid, rdur])
				if not ok:
					var errs_raw: Variant = r.get("errors", [])
					if errs_raw is Array:
						for e: Variant in (errs_raw as Array):
							print("    -> %s" % str(e))

	var io_err: bool = false
	if not json_out.is_empty():
		var abs_path: String = _resolve_output_path(json_out)
		var mk_err: int = DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
		if mk_err != OK:
			print("[SMOKE FAIL] Failed creating JSON directory '%s' (err=%d)" % [abs_path.get_base_dir(), mk_err])
			io_err = true
		else:
			var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
			if f == null:
				print("[SMOKE FAIL] Failed writing smoke JSON '%s'" % abs_path)
				io_err = true
			else:
				f.store_string(JSON.stringify(report, "  "))
				f.close()
				print("[SMOKE] JSON report written: %s" % abs_path)

	var all_ok: bool = (total == 11 and failed == 0 and not io_err)
	print("[SMOKE SUMMARY] total=%d passed=%d failed=%d duration_ms=%d status=%s" % [
		total, passed, failed, dur_ms, "PASS" if all_ok else "FAIL",
	])

	await step_frames(1)
	get_tree().quit(0 if all_ok else 1)


# =============================================================================
# S01 — 9 Autoloads, Frozen EventBus, 120 Hz Jolt, 6 Audio Buses, 4 Globals
# =============================================================================

func _test_s01_autoloads_and_runtime_config() -> void:
	for al_name: StringName in REQUIRED_AUTOLOADS:
		var node: Node = get_autoload(al_name)
		assert_not_null(node, "Autoload '%s' must exist at /root/%s" % [String(al_name), String(al_name)])

	var eb: Node = get_autoload(&"EventBus")
	if eb != null:
		for sig: StringName in REQUIRED_EVENTBUS_SIGNALS:
			assert_true(eb.has_signal(sig), "EventBus missing frozen signal '%s'" % String(sig))

	var phys_engine: String = str(ProjectSettings.get_setting("physics/3d/physics_engine", ""))
	assert_true(phys_engine.to_lower().contains("jolt"),
		"physics/3d/physics_engine must use Jolt Physics (actual='%s')" % phys_engine)
	assert_eq(Engine.physics_ticks_per_second, 120,
		"Physics tick rate must be 120 Hz")

	for bus_name: String in REQUIRED_AUDIO_BUSES:
		assert_ge(float(AudioServer.get_bus_index(bus_name)), 0.0,
			"Audio bus '%s' must exist in default_bus_layout.tres" % bus_name)

	for gname: String in REQUIRED_SHADER_GLOBALS:
		var has_g: bool = ProjectSettings.has_setting("shader_globals/" + gname)
		assert_true(has_g, "Global shader uniform '%s' must be registered in [shader_globals]" % gname)


# =============================================================================
# S02 — All 7 Custom .gdshader Files & MaterialLibrary.gd
# =============================================================================

func _test_s02_seven_custom_shaders() -> void:
	var shader_specs: Array[Dictionary] = [
		{
			"path": "res://shaders/purdue_brick.gdshader",
			"uniforms": [
				"global_rain_wetness", "brick_color_a", "brick_color_b",
				"clinker_color", "mortar_color", "brick_size",
				"mortar_thickness", "bevel_width", "normal_strength", "soot_intensity",
			],
		},
		{
			"path": "res://shaders/indiana_limestone.gdshader",
			"uniforms": [
				"global_rain_wetness", "limestone_light", "limestone_warm",
				"grime_color", "block_size", "joint_width", "bump_scale",
			],
		},
		{
			"path": "res://shaders/wet_asphalt.gdshader",
			"uniforms": [
				"global_rain_wetness", "asphalt_base", "yellow_paint",
				"white_paint", "puddle_coverage", "enable_lane_markings", "road_lanes",
			],
		},
		{
			"path": "res://shaders/cyber_corruption.gdshader",
			"uniforms": [
				"global_corruption_pulse", "global_emp_wave", "chassis_albedo",
				"gold_emission", "crimson_emission", "corruption_level",
				"emission_energy", "vertex_pulse_amp", "circuit_scale",
			],
		},
		{
			"path": "res://shaders/hologram_ui.gdshader",
			"uniforms": [
				"depth_texture", "holo_primary", "holo_secondary",
				"fresnel_power", "scanline_density", "glitch_rate",
				"contact_glow_width", "hdr_boost",
			],
		},
		{
			"path": "res://shaders/volumetric_beam.gdshader",
			"uniforms": [
				"depth_texture", "beam_color", "beam_energy",
				"edge_softness", "near_camera_fade", "soft_depth_fade",
			],
		},
		{
			"path": "res://shaders/tactical_visor_postfx.gdshader",
			"uniforms": [
				"screen_tex", "damage_trauma", "hack_mode_blend",
				"emp_screen_uv", "emp_progress", "hack_tint_gold", "hack_tint_cyan",
			],
		},
	]

	for spec: Dictionary in shader_specs:
		var spath: String = str(spec["path"])
		var ulist: Array[String] = []
		ulist.assign(spec["uniforms"])
		var ok: bool = verify_shader_compiles(spath, ulist)
		assert_true(ok, "Shader '%s' must compile with canonical uniforms (%s)" % [
			spath, get_last_helper_error(),
		])

	var mat_lib: Resource = load_res("res://materials/MaterialLibrary.gd")
	assert_not_null(mat_lib, "res://materials/MaterialLibrary.gd must exist and load cleanly")


# =============================================================================
# S03 — MainWorld, 8 Landmarks, Roads, -12m Steam Tunnels, 16 Blue-Light Callboxes
# =============================================================================

func _test_s03_mainworld_campus() -> void:
	var world: Node = instantiate_scene("res://world/MainWorld.tscn")
	if not assert_not_null(world, "res://world/MainWorld.tscn must instantiate cleanly"):
		return

	await step_frames(2)
	await step_physics(2)
	if not assert_true(is_instance_valid(world), "MainWorld must remain valid after initial settle"):
		return

	var mesh_count: int = _count_valid_mesh_nodes(world)
	var static_col_count: int = _count_collision_shapes_on_layer(world, 0x01)
	assert_ge(float(mesh_count), 10.0,
		"MainWorld must have >= 10 non-empty mesh surfaces (found %d)" % mesh_count)
	assert_ge(float(static_col_count), 10.0,
		"MainWorld must have >= 10 WORLD_STATIC (0x01) Jolt CollisionShape3Ds (found %d)" % static_col_count)

	# Verify all 8 major landmarks exist and possess geometry + Jolt collision
	var landmarks: Array[Dictionary] = [
		{"label": "Bell Tower", "tokens": ["belltower", "bell_tower", "bell tower", "panopticon"]},
		{"label": "WALC", "tokens": ["walc", "wilmeth"]},
		{"label": "Engineering Fountain", "tokens": ["fountain", "engineeringfountain", "engineering_fountain"]},
		{"label": "Hovde Hall", "tokens": ["hovde"]},
		{"label": "Lawson CS", "tokens": ["lawson", "lwsn"]},
		{"label": "MSEE/Knoy/BIDC", "tokens": ["knoy", "msee", "bidc"]},
		{"label": "PMU & Stewart Center", "tokens": ["pmu", "stewart", "stew", "union"]},
		{"label": "Birck Nanotech / State St Checkpoint", "tokens": ["birck", "checkpoint", "nanotech"]},
	]
	for lm: Dictionary in landmarks:
		var lbl: String = str(lm["label"])
		var toks: Array[String] = []
		toks.assign(lm["tokens"])
		var lm_nodes: Array[Node] = _find_any_nodes(world, toks)
		assert_gt(float(lm_nodes.size()), 0.0, "Landmark '%s' must exist in MainWorld" % lbl)
		var lm_has_mesh: bool = false
		var lm_has_col: bool = false
		for n: Node in lm_nodes:
			if has_mesh_geometry(n):
				lm_has_mesh = true
			if has_collision_shape(n):
				lm_has_col = true
		assert_true(lm_has_mesh, "Landmark '%s' must have non-empty mesh geometry" % lbl)
		assert_true(lm_has_col, "Landmark '%s' must have Jolt CollisionShape3D" % lbl)

	# Road network
	var road_nodes: Array[Node] = _find_any_nodes(world, ["road", "street", "asphalt", "corridor", "campuslayout", "mall"])
	assert_gt(float(road_nodes.size()), 0.0, "Road network nodes must exist in MainWorld")
	var road_mesh: bool = false
	var road_col: bool = false
	for rn: Node in road_nodes:
		if has_mesh_geometry(rn):
			road_mesh = true
		if has_collision_shape(rn):
			road_col = true
	assert_true(road_mesh, "Road network must have non-empty mesh geometry")
	assert_true(road_col, "Road network must have Jolt CollisionShape3D")

	# -12m Underground Steam Tunnels
	var tunnel_nodes: Array[Node] = _find_any_nodes(world, ["tunnel", "steam", "junction", "subterranean", "safehouse"])
	var has_deep_geo: bool = _has_subterranean_geometry(world, -9.0)
	assert_true(tunnel_nodes.size() > 0 or has_deep_geo,
		"-12m Steam Tunnels must exist in MainWorld (nodes or subterranean Y<=-9m geometry)")
	if not tunnel_nodes.is_empty():
		var t_mesh: bool = false
		var t_col: bool = false
		for tn: Node in tunnel_nodes:
			if has_mesh_geometry(tn):
				t_mesh = true
			if has_collision_shape(tn):
				t_col = true
		assert_true(t_mesh or has_deep_geo, "Steam Tunnels must have non-empty mesh geometry")
		assert_true(t_col, "Steam Tunnels must have Jolt CollisionShape3D")

	# 16 Blue-Light Callboxes
	var layout_script: Resource = load_res("res://procgen/CampusLayoutGenerator.gd")
	var callbox_pos_count: int = 0
	if layout_script != null:
		var pos_val: Variant = layout_script.get("CALLBOX_POSITIONS")
		if pos_val is Array:
			callbox_pos_count = (pos_val as Array).size()
		elif pos_val is PackedVector3Array:
			callbox_pos_count = (pos_val as PackedVector3Array).size()
	var world_callboxes: Array[Node] = _find_any_nodes(world, ["callbox", "bluelight", "blue_light"])
	assert_true(callbox_pos_count == 16 or world_callboxes.size() >= 16,
		"Must define/spawn 16 Blue-Light Callboxes (CALLBOX_POSITIONS=%d, world_nodes=%d)" % [
			callbox_pos_count, world_callboxes.size(),
		])

	var cb_scene: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn")
	if assert_not_null(cb_scene, "res://entities/interactables/BlueLightCallbox.tscn must instantiate"):
		assert_true(has_mesh_geometry(cb_scene), "BlueLightCallbox must have non-empty mesh geometry")
		assert_true(has_collision_shape(cb_scene), "BlueLightCallbox must have Jolt collision shape")


# =============================================================================
# S04 — Strictly FP Player, 4 Weapons + Grenades, BoilerBreaker 4 Quickhacks
# =============================================================================

func _test_s04_player_combat_hacking() -> void:
	_create_static_floor(Vector3(60.0, 1.0, 60.0), Vector3(0.0, -0.5, 0.0))

	var player: Node = instantiate_scene("res://entities/player/Player.tscn")
	if not assert_not_null(player, "res://entities/player/Player.tscn must instantiate"):
		return
	if player is Node3D:
		(player as Node3D).global_position = Vector3(0.0, 0.2, 0.0)

	assert_true(player is CharacterBody3D, "Player root must be CharacterBody3D")
	if player is CharacterBody3D:
		var cb: CharacterBody3D = player as CharacterBody3D
		assert_true((cb.collision_layer & 0x02) != 0,
			"Player collision_layer must include PLAYER_BODY (0x02), actual=%d" % cb.collision_layer)

	# Strictly FP mandate: HeadPivot exists, Camera3D exists, ZERO 3P on-foot cameras
	var head_pivots: Array[Node] = find_nodes_by_class_or_name(player, "HeadPivot")
	assert_gt(float(head_pivots.size()), 0.0, "Player must contain a HeadPivot node")
	if not head_pivots.is_empty() and head_pivots[0] is Node3D:
		var hp_y: float = (head_pivots[0] as Node3D).position.y
		assert_in_range(hp_y, 1.3, 2.1, "Player HeadPivot standing height must be near 1.68m")

	var cams: Array[Node] = find_nodes_by_class_or_name(player, "Camera3D")
	assert_gt(float(cams.size()), 0.0, "Player must have a first-person Camera3D")
	var banned_3p: Array[Node] = _find_any_nodes(player, ["SpringArm3D", "thirdperson", "third_person", "chasecam", "chase_cam", "orbitcam"])
	assert_eq(banned_3p.size(), 0,
		"Player on-foot MUST be strictly First-Person (found prohibited 3P camera nodes: %d)" % banned_3p.size())

	await step_physics(5)
	if not assert_true(is_instance_valid(player), "Player must remain valid after physics ticks"):
		return
	if player is Node3D:
		var ppos: Vector3 = (player as Node3D).global_position
		assert_true(ppos.is_finite(), "Player position must remain finite after physics ticks")
		assert_gt(ppos.y, -2.0, "Player must not fall through static floor")

	# Ensure all 4 weapons and all 4 quickhacks unlocked for smoke verification
	var gs: Node = get_autoload(&"GameState")
	if gs != null:
		for wid: StringName in WEAPON_IDS:
			if gs.has_method(&"unlock_weapon"):
				gs.call(&"unlock_weapon", wid)
		for qid: StringName in QUICKHACK_IDS:
			if gs.has_method(&"unlock_quickhack"):
				gs.call(&"unlock_quickhack", qid)
		if gs.has_method(&"set_cyber_ram"):
			gs.call(&"set_cyber_ram", 12.0)
		elif "cyber_ram" in gs:
			gs.set("cyber_ram", 12.0)

	var eb: Node = get_autoload(&"EventBus")
	var fired_cap: Dictionary = capture_signal(eb, &"weapon_fired")

	var weapon_rig: Node = _find_first_node(player, ["WeaponRig", "weapon_rig", "WeaponController"])
	var weapon_host: Node = weapon_rig if weapon_rig != null else player
	var weapons_fired_count: int = 0
	for wid: StringName in WEAPON_IDS:
		var equipped: bool = _try_call_any_with_arg(weapon_host, [&"equip_weapon", &"select_weapon", &"switch_weapon", &"set_weapon"], wid)
		if not equipped and weapon_host != player:
			equipped = _try_call_any_with_arg(player, [&"equip_weapon", &"select_weapon", &"switch_weapon", &"set_weapon"], wid)
		assert_true(equipped, "Must be able to equip weapon '%s'" % String(wid))

		var before_cnt: int = int(fired_cap["count"])
		var did_fire: bool = _try_call_any_no_arg(weapon_host, [&"fire_primary", &"try_fire", &"fire", &"shoot", &"fire_weapon"])
		if not did_fire and weapon_host != player:
			did_fire = _try_call_any_no_arg(player, [&"fire_primary", &"try_fire", &"fire", &"shoot"])
		await step_frames(1)
		if did_fire and int(fired_cap["count"]) > before_cnt:
			weapons_fired_count += 1
		if not assert_true(is_instance_valid(player), "Player must remain valid after firing weapon '%s'" % String(wid)):
			return
		if weapon_host != player and not assert_true(is_instance_valid(weapon_host), "WeaponRig must remain valid after firing weapon '%s'" % String(wid)):
			return

	assert_eq(weapons_fired_count, 4,
		"All 4 weapons must fire and emit EventBus.weapon_fired (succeeded=%d/4)" % weapons_fired_count)

	# Grenade toggle & throw
	var toggled_grenade: bool = _try_call_any_no_arg(weapon_host, [&"toggle_grenade_type", &"toggle_grenade", &"switch_grenade"])
	if not toggled_grenade and weapon_host != player:
		toggled_grenade = _try_call_any_no_arg(player, [&"toggle_grenade_type", &"toggle_grenade", &"switch_grenade"])
	var threw_grenade: bool = _try_call_any_no_arg(weapon_host, [&"throw_grenade", &"fire_grenade", &"use_grenade"])
	if not threw_grenade and weapon_host != player:
		threw_grenade = _try_call_any_no_arg(player, [&"throw_grenade", &"fire_grenade", &"use_grenade"])
	assert_true(toggled_grenade or threw_grenade, "Player/WeaponRig must expose working grenade toggle/throw")

	# Spawn enemy target ahead of player and test BoilerBreaker 4 quickhacks
	var target: Node = instantiate_scene("res://entities/enemies/StarshipEnforcer.tscn")
	var had_target: bool = is_instance_valid(target)
	assert_true(had_target, "Quickhack target res://entities/enemies/StarshipEnforcer.tscn must instantiate")
	if target is Node3D:
		(target as Node3D).global_position = Vector3(0.0, 0.2, -8.0)
	await step_physics(2)
	if not assert_true(is_instance_valid(player), "Player must remain valid after spawning quickhack target"):
		return
	if had_target and not assert_true(is_instance_valid(target), "Quickhack target must remain valid after physics settle"):
		return

	var deck: Node = _find_first_node(player, ["CyberDeckAbility", "CyberDeck", "BoilerBreaker", "cyberdeck"])
	var deck_host: Node = deck if deck != null else player

	var visor_cap: Dictionary = capture_signal(eb, &"hack_mode_toggled")
	var hack_cap: Dictionary = capture_signal(eb, &"hack_executed")

	var toggled_visor: bool = _try_call_any_no_arg(deck_host, [&"toggle_hack_mode", &"toggle_visor"])
	if not toggled_visor:
		toggled_visor = _try_call_any_with_arg(deck_host, [&"set_hack_mode", &"set_visor_active"], true)
	assert_true(toggled_visor and int(visor_cap["count"]) >= 1,
		"BoilerBreaker must toggle visor mode and emit EventBus.hack_mode_toggled")

	var hacks_supported: int = 0
	for qid: StringName in QUICKHACK_IDS:
		if _try_call_any_with_arg(deck_host, [&"select_quickhack", &"set_quickhack", &"select_hack"], qid):
			hacks_supported += 1
		elif deck_host.has_method(&"get_quickhack_spec") and deck_host.call(&"get_quickhack_spec", qid) != null:
			hacks_supported += 1
	assert_eq(hacks_supported, 4,
		"All 4 BoilerBreaker quickhacks must be selectable/registered (found=%d/4)" % hacks_supported)

	# Re-select enemy-compatible &"hack_short_circuit" after QUICKHACK_IDS loop (which ends on vehicle-only &"hack_can_hijack").
	_try_call_any_with_arg(deck_host, [&"select_quickhack", &"set_quickhack", &"select_hack"], &"hack_short_circuit")

	var exec_ok: bool = false
	if deck_host.has_method(&"execute_quickhack"):
		var arity: int = _get_method_arg_count(deck_host, &"execute_quickhack")
		if arity >= 2:
			deck_host.call(&"execute_quickhack", &"hack_short_circuit", target)
			exec_ok = true
		elif arity == 1:
			deck_host.call(&"execute_quickhack", target)
			exec_ok = true
		else:
			deck_host.call(&"execute_quickhack")
			exec_ok = true
	elif deck_host.has_method(&"execute_hack"):
		var arity2: int = _get_method_arg_count(deck_host, &"execute_hack")
		if arity2 >= 2:
			deck_host.call(&"execute_hack", &"hack_short_circuit", target)
		elif arity2 == 1:
			deck_host.call(&"execute_hack", target)
		else:
			deck_host.call(&"execute_hack")
		exec_ok = true
	await step_frames(1)
	assert_true(exec_ok and int(hack_cap["count"]) >= 1,
		"BoilerBreaker quickhack execution must succeed and emit EventBus.hack_executed (count=%d)" % int(hack_cap["count"]))


# =============================================================================
# S05 — All 4 Vehicles, FP Cockpit Default, [V] Toggle, 30x 120 Hz Jolt Ticks
# =============================================================================

func _test_s05_vehicles_cockpit_jolt() -> void:
	_create_static_floor(Vector3(240.0, 1.0, 240.0), Vector3(0.0, -0.5, 0.0))

	var special_node: Node = null
	for vid: StringName in VEHICLE_SCENES.keys():
		var vpath: String = str(VEHICLE_SCENES[vid])
		var veh: Node = instantiate_scene(vpath)
		if not assert_not_null(veh, "Vehicle '%s' (%s) must instantiate" % [String(vid), vpath]):
			continue
		assert_true(has_mesh_geometry(veh), "Vehicle '%s' must have non-empty mesh geometry" % String(vid))
		assert_true(has_collision_shape(veh), "Vehicle '%s' must have Jolt CollisionShape3D" % String(vid))
		assert_true(_has_collision_layer_bit(veh, 0x04),
			"Vehicle '%s' must set VEHICLES (0x04) physics layer bit" % String(vid))

		if vid == &"veh_boilermaker_special":
			special_node = veh
			if special_node is Node3D:
				(special_node as Node3D).global_position = Vector3(0.0, 0.6, 0.0)
		else:
			veh.queue_free()

	await step_frames(1)
	if not assert_not_null(special_node, "BoilermakerSpecial must be instantiated for cockpit & drive test"):
		return
	if not assert_true(is_instance_valid(special_node), "BoilermakerSpecial must remain valid before cockpit & drive test"):
		return

	var cockpit_nodes: Array[Node] = _find_any_nodes(special_node, ["Socket_CockpitCam", "CockpitCam", "cockpit"])
	var veh_cams: Array[Node] = find_nodes_by_class_or_name(special_node, "Camera3D")
	assert_true(cockpit_nodes.size() > 0 or veh_cams.size() > 0,
		"BoilermakerSpecial must expose Socket_CockpitCam or cockpit Camera3D")

	var eb: Node = get_autoload(&"EventBus")
	var enter_cap: Dictionary = capture_signal(eb, &"vehicle_entered")
	var cam_cap: Dictionary = capture_signal(eb, &"vehicle_camera_mode_changed")
	var exit_cap: Dictionary = capture_signal(eb, &"vehicle_exited")

	# Enter vehicle with a lightweight sandbox Node3D driver (freed on teardown)
	var dummy_driver: Node3D = Node3D.new()
	dummy_driver.name = "SmokeTestDriver"
	get_test_sandbox().add_child(dummy_driver)
	dummy_driver.global_position = Vector3(0.0, 0.5, 2.0)
	var entered: bool = _enter_vehicle_helper(special_node, dummy_driver)
	assert_true(entered, "BoilermakerSpecial must support entering cockpit")
	await step_frames(1)
	if not assert_true(is_instance_valid(special_node), "BoilermakerSpecial must remain valid after entering cockpit"):
		return
	assert_ge(float(enter_cap["count"]), 1.0, "Entering vehicle must emit EventBus.vehicle_entered")

	# Verify FP cockpit default
	var is_3p_initial: bool = _read_vehicle_third_person_state(special_node)
	assert_false(is_3p_initial, "Vehicle MUST default to First-Person Cockpit camera (is_third_person == false)")

	# Toggle [V] -> 3P chase -> toggle [V] -> back to FP cockpit
	var toggled_1: bool = _try_call_any_no_arg(special_node, [&"toggle_camera_mode", &"toggle_view_mode", &"switch_camera_mode"])
	if not toggled_1:
		toggled_1 = _try_call_any_with_arg(special_node, [&"set_third_person", &"set_camera_mode"], true)
	await step_frames(1)
	if not assert_true(is_instance_valid(special_node), "BoilermakerSpecial must remain valid after first [V] camera toggle"):
		return
	var is_3p_after_1: bool = _read_vehicle_third_person_state(special_node)
	assert_true(toggled_1 and is_3p_after_1,
		"First [V] toggle must switch vehicle to Third-Person Chase camera")

	var toggled_2: bool = _try_call_any_no_arg(special_node, [&"toggle_camera_mode", &"toggle_view_mode", &"switch_camera_mode"])
	if not toggled_2:
		toggled_2 = _try_call_any_with_arg(special_node, [&"set_third_person", &"set_camera_mode"], false)
	await step_frames(1)
	if not assert_true(is_instance_valid(special_node), "BoilermakerSpecial must remain valid after second [V] camera toggle"):
		return
	var is_3p_after_2: bool = _read_vehicle_third_person_state(special_node)
	assert_true(toggled_2 and not is_3p_after_2,
		"Second [V] toggle must return vehicle to First-Person Cockpit camera")
	assert_ge(float(cam_cap["count"]), 2.0,
		"Camera toggles must emit EventBus.vehicle_camera_mode_changed >= 2 times")

	# Apply throttle and step 30 Jolt 120 Hz physics ticks
	_apply_vehicle_throttle(special_node, 1.0)
	await step_physics(30)

	if not assert_true(is_instance_valid(special_node), "BoilermakerSpecial must remain valid after 30 Jolt ticks"):
		return
	if special_node is Node3D:
		var vpos: Vector3 = (special_node as Node3D).global_position
		var vbasis: Basis = (special_node as Node3D).global_transform.basis
		assert_true(vpos.is_finite() and vbasis.is_finite(),
			"BoilermakerSpecial transform must remain finite after 30 Jolt 120 Hz ticks")
		assert_gt(vpos.y, -2.0,
			"BoilermakerSpecial must not fall through road slab (y=%.2f)" % vpos.y)
	if special_node is RigidBody3D:
		var vel: Vector3 = (special_node as RigidBody3D).linear_velocity
		assert_true(vel.is_finite(), "BoilermakerSpecial linear_velocity must remain finite")

	_try_call_any_no_arg(special_node, [&"exit_driver", &"exit_vehicle", &"dismount_driver", &"vacate"])
	await step_frames(1)
	assert_ge(float(exit_cap["count"]), 1.0, "Exiting vehicle must emit EventBus.vehicle_exited")


# =============================================================================
# S06 — All 4 Enemy Archetypes + 3-Phase PETE-OMEGA Boss
# =============================================================================

func _test_s06_enemies_and_boss() -> void:
	_create_static_floor(Vector3(120.0, 1.0, 120.0), Vector3(0.0, -0.5, 0.0))

	var stalker: Node = null
	var idx: int = 0
	for eid: StringName in ENEMY_SCENES.keys():
		var epath: String = str(ENEMY_SCENES[eid])
		var enemy: Node = instantiate_scene(epath)
		if assert_not_null(enemy, "Enemy '%s' (%s) must instantiate" % [String(eid), epath]):
			if enemy is Node3D:
				(enemy as Node3D).global_position = Vector3(float(idx * 6 - 9), 0.3, -10.0)
			assert_true(has_mesh_geometry(enemy), "Enemy '%s' must have non-empty mesh" % String(eid))
			assert_true(has_collision_shape(enemy), "Enemy '%s' must have Jolt collision shape" % String(eid))
			assert_true(_has_collision_layer_bit(enemy, 0x08),
				"Enemy '%s' must set ENEMIES_NPCS (0x08) physics layer bit" % String(eid))
			if eid == &"enemy_star_stalker":
				stalker = enemy
		idx += 1

	var boss: Node = instantiate_scene("res://entities/enemies/PeteOmegaBoss.tscn")
	if assert_not_null(boss, "res://entities/enemies/PeteOmegaBoss.tscn must instantiate"):
		if boss is Node3D:
			(boss as Node3D).global_position = Vector3(0.0, 0.3, -24.0)
		assert_true(has_mesh_geometry(boss), "PETE-OMEGA must have non-empty mesh")
		assert_true(has_collision_shape(boss), "PETE-OMEGA must have Jolt collision shape")
		assert_true(_has_collision_layer_bit(boss, 0x08),
			"PETE-OMEGA must set ENEMIES_NPCS (0x08) physics layer bit")

	var had_stalker: bool = is_instance_valid(stalker)
	var had_boss: bool = is_instance_valid(boss)
	await step_physics(5)

	# Damage, BRITTLE_FROZEN, and EMP/hack verification on StarshipEnforcer
	if is_instance_valid(stalker):
		if stalker is Node3D:
			assert_true((stalker as Node3D).global_position.is_finite(), "Star-Stalker pos finite")
		var hp_before: float = _read_float_prop(stalker, ["current_hp", "hp", "health"], -1.0)
		assert_gt(hp_before, 0.0, "Star-Stalker must have positive starting HP")
		var dmg_ok: bool = _deal_damage_helper(stalker, 25.0)
		await step_frames(1)
		if is_instance_valid(stalker):
			var hp_after: float = _read_float_prop(stalker, ["current_hp", "hp", "health"], -1.0)
			assert_true(dmg_ok and hp_after < hp_before,
				"Star-Stalker HP must decrease on damage (before=%.1f, after=%.1f)" % [hp_before, hp_after])

			var cryo_ok: bool = _apply_cryo_helper(stalker)
			assert_true(cryo_ok, "Enemy must support cryo / BRITTLE_FROZEN status application")
			var emp_ok: bool = _apply_emp_or_hack_helper(stalker)
			assert_true(emp_ok, "Enemy must support EMP / quickhack disruption")
		else:
			fail("Star-Stalker was unexpectedly freed after 25 damage")
	elif had_stalker or stalker != null:
		fail("Star-Stalker was unexpectedly freed during physics settle")

	# PETE-OMEGA 3-phase progression check (100-65% P1, 65-30% P2, 30-0% P3)
	if is_instance_valid(boss):
		if boss is Node3D:
			assert_true((boss as Node3D).global_position.is_finite(), "PETE-OMEGA pos finite")
		var max_hp: float = _read_float_prop(boss, ["max_hp", "max_health"], 0.0)
		assert_ge(max_hp, 4000.0, "PETE-OMEGA max_hp must be >= 4000 (canonical 4200, actual=%.1f)" % max_hp)

		var phase_1: int = _read_boss_phase(boss)
		assert_eq(phase_1, 1, "PETE-OMEGA must start in Phase 1 (actual=%d)" % phase_1)

		# Strip shield (800) + drop HP below 65% (keeps Phase 2 alive for both 800-shield & 0-shield)
		_deal_damage_helper(boss, 2600.0)
		await step_frames(2)
		if is_instance_valid(boss):
			var phase_2: int = _read_boss_phase(boss)
			assert_eq(phase_2, 2, "PETE-OMEGA must transition to Phase 2 below 65%% HP (actual=%d)" % phase_2)

			# Drop HP below 30% while remaining alive (23.8% w/ 800 shield, 4.8% w/ 0 shield)
			_deal_damage_helper(boss, 1400.0)
			await step_frames(2)
			if is_instance_valid(boss):
				var phase_3: int = _read_boss_phase(boss)
				assert_eq(phase_3, 3, "PETE-OMEGA must transition to Phase 3 below 30%% HP (actual=%d)" % phase_3)
			else:
				fail("PETE-OMEGA was unexpectedly freed before Phase 3")
		else:
			fail("PETE-OMEGA was unexpectedly freed before Phase 2")
	elif had_boss or boss != null:
		fail("PETE-OMEGA was unexpectedly freed during physics settle")


# =============================================================================
# S07 — 5-Star Heat Escalation (0* -> 5*) + Blue-Light Callbox -3* Wipe & Cooldown
# =============================================================================

func _test_s07_heat_and_callbox() -> void:
	var cd: Node = get_autoload(&"CampusDirector")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(cd, "CampusDirector autoload must exist"):
		return

	var heat_cap: Dictionary = capture_signal(eb, &"heat_level_changed")

	# Reset to 0*
	_reset_heat_helper(cd)
	await step_frames(1)
	assert_eq(_read_heat_stars(cd), 0, "Heat must start at 0 stars after reset")

	# Escalate to 5* (1000.0)
	var escalated: bool = _set_or_add_heat_helper(cd, 1000.0)
	await step_frames(1)
	assert_true(escalated, "CampusDirector must support escalating heat to 5 stars")
	assert_eq(_read_heat_stars(cd), 5, "Heat must reach 5 stars at heat_score=1000")
	assert_ge(float(heat_cap["count"]), 1.0, "Heat escalation must emit EventBus.heat_level_changed")

	# Instantiate BlueLightCallbox and trigger -3* heat-wipe + cooldown
	var callbox: Node = instantiate_scene("res://entities/interactables/BlueLightCallbox.tscn")
	if assert_not_null(callbox, "BlueLightCallbox.tscn must instantiate"):
		assert_true(has_mesh_geometry(callbox), "BlueLightCallbox must have mesh geometry")
		assert_true(has_collision_shape(callbox), "BlueLightCallbox must have collision shape")

		var wiped: bool = _try_call_any_no_arg(callbox, [
			&"complete_channel", &"trigger_heat_wipe", &"trigger_wipe", &"activate", &"execute_wipe", &"interact",
		])
		if not wiped:
			wiped = _try_call_any_with_arg(callbox, [&"interact", &"activate"], self)
		await step_frames(1)
		assert_true(wiped, "BlueLightCallbox must expose an interactive heat-wipe trigger")

		var stars_after: int = _read_heat_stars(cd)
		assert_le(float(stars_after), 2.0,
			"Blue-Light Callbox must reduce 5-star heat by -3 stars to <= 2 stars (actual=%d)" % stars_after)

		if assert_true(is_instance_valid(callbox), "Blue-Light Callbox must remain valid after heat wipe"):
			var on_cd: bool = _is_callbox_on_cooldown(callbox)
			assert_true(on_cd, "Blue-Light Callbox must enter cooldown after wiping heat")

	# Clean up heat state so subsequent tests start clean
	_reset_heat_helper(cd)


# =============================================================================
# S08 — Campaign M01-M06, Dual Endings (A & B), Free-Roam 4 Side Activities
# =============================================================================

func _test_s08_campaign_endings_freeroam() -> void:
	for mpath: String in MISSION_SCRIPTS:
		var mres: Resource = load_res(mpath)
		assert_not_null(mres, "Mission script must exist and load: %s" % mpath)

	var mm: Node = get_autoload(&"MissionManager")
	var eb: Node = get_autoload(&"EventBus")
	if not assert_not_null(mm, "MissionManager autoload must exist"):
		return

	# Check all 6 canonical mission IDs are known to MissionManager or MissionCatalog
	var catalog_res: Resource = load_res("res://missions/MissionCatalog.gd")
	var registered_count: int = 0
	for mid: StringName in MISSION_IDS:
		var known: bool = false
		if mm.has_method(&"has_mission") and bool(mm.call(&"has_mission", mid)):
			known = true
		elif mm.has_method(&"get_mission_spec") and mm.call(&"get_mission_spec", mid) != null:
			known = true
		elif mm.has_method(&"get_all_mission_ids"):
			var ids: Variant = mm.call(&"get_all_mission_ids")
			if ids is Array and ((ids as Array).has(mid) or (ids as Array).has(String(mid))):
				known = true
		elif catalog_res != null and catalog_res.has_method(&"get_mission_spec"):
			if catalog_res.call(&"get_mission_spec", mid) != null:
				known = true
		if known:
			registered_count += 1
	assert_eq(registered_count, 6,
		"All 6 canonical story missions (M01-M06) must be registered (found=%d/6)" % registered_count)

	# Start M01 and advance step
	var start_cap: Dictionary = capture_signal(eb, &"mission_started")
	var obj_cap: Dictionary = capture_signal(eb, &"mission_objective_updated")
	var started_m01: bool = _try_call_any_with_arg(mm, [&"start_mission", &"begin_mission", &"launch_mission"], &"M01_dead_week_wakeup")
	await step_frames(1)
	assert_true(started_m01 and int(start_cap["count"]) >= 1,
		"Starting M01_dead_week_wakeup must succeed and emit EventBus.mission_started")

	var advanced: bool = _try_call_any_no_arg(mm, [&"advance_step", &"complete_current_step", &"next_step", &"advance_objective"])
	await step_frames(1)
	assert_true(advanced and int(obj_cap["count"]) >= 1,
		"Advancing M01 step must succeed and emit EventBus.mission_objective_updated")

	# Dual Endings A and B
	var end_cap: Dictionary = capture_signal(eb, &"ending_triggered")
	var trig_a: bool = _try_call_any_with_arg(mm, [&"trigger_ending", &"select_ending", &"complete_ending"], &"ending_a_hard_reset")
	await step_frames(1)
	# Reset campaign/ending state between Ending A and Ending B to honor mutual exclusivity
	_try_call_any_no_arg(mm, [&"reset_campaign", &"reset_state"])
	var gs_s08: Node = get_autoload(&"GameState")
	if gs_s08 != null and "ending_choice" in gs_s08:
		gs_s08.set("ending_choice", &"")
	var trig_b: bool = _try_call_any_with_arg(mm, [&"trigger_ending", &"select_ending", &"complete_ending"], &"ending_b_root_access")
	await step_frames(1)
	assert_true(trig_a and trig_b and int(end_cap["count"]) >= 2,
		"Both dual endings (ending_a_hard_reset & ending_b_root_access) must trigger and emit ending_triggered (count=%d)" % int(end_cap["count"]))

	# Free-Roam & 4 repeatable side activities
	var fr_ok: bool = _try_call_any_no_arg(mm, [&"start_freeroam", &"start_free_roam", &"enter_free_roam", &"enable_free_roam"])
	assert_true(fr_ok, "MissionManager must support entering Free-Roam Sandbox mode")

	var side_ok_count: int = 0
	for sid: StringName in SIDE_ACTIVITY_IDS:
		if _try_call_any_with_arg(mm, [&"start_side_activity", &"begin_side_activity", &"start_side_op"], sid):
			side_ok_count += 1
			_try_call_any_no_arg(mm, [&"cancel_side_activity", &"abort_side_activity", &"stop_side_activity"])
	assert_eq(side_ok_count, 4,
		"All 4 Free-Roam side activities must initialize cleanly (succeeded=%d/4)" % side_ok_count)

	# Cleanly reset campaign/director/state so S09-S11 start spotless
	_try_call_any_no_arg(mm, [&"reset_state", &"reset_campaign"])
	var cd_s08: Node = get_autoload(&"CampusDirector")
	if cd_s08 != null:
		_try_call_any_no_arg(cd_s08, [&"reset_director", &"reset_state"])
	if gs_s08 != null:
		_try_call_any_no_arg(gs_s08, [&"reset_for_campaign", &"reset_state"])


# =============================================================================
# S09 — Professor Witt Advisor (R4): 6 Headshots, 13 Voice Clips, No MP4, UI
# =============================================================================

func _test_s09_professor_witt_r4() -> void:
	var advisor: Node = get_autoload(&"ProfessorWittAdvisor")
	var eb: Node = get_autoload(&"EventBus")
	assert_not_null(advisor, "ProfessorWittAdvisor autoload must exist")
	assert_ge(float(AudioServer.get_bus_index("Voice_Advisor")), 0.0,
		"Voice_Advisor audio bus must exist")

	# Verify all 6 headshot JPGs load as valid Texture2D with positive dimensions
	for expr: String in WITT_EXPRESSIONS:
		var tpath: String = "res://assets/textures/advisor/witt_%s.jpg" % expr
		assert_file_exists(tpath, "Professor Witt headshot '%s' must exist" % tpath)
		var tex: Texture2D = null
		if advisor != null and advisor.has_method(&"get_portrait_texture"):
			var tv: Variant = advisor.call(&"get_portrait_texture", StringName(expr))
			if tv is Texture2D:
				tex = tv as Texture2D
		if tex == null:
			var lr: Resource = load_res(tpath)
			if lr is Texture2D:
				tex = lr as Texture2D
		if assert_not_null(tex, "Headshot texture for expression '%s' must load as Texture2D" % expr):
			assert_gt(float(tex.get_width()), 0.0, "Headshot '%s' width must be > 0" % expr)
			assert_gt(float(tex.get_height()), 0.0, "Headshot '%s' height must be > 0" % expr)

	# Verify all 13 canonical voice clips (.ogg or .wav) exist and have duration > 0.5s
	for cue: String in WITT_VOICE_CUES:
		var ogg_path: String = "res://assets/audio/advisor/%s.ogg" % cue
		var wav_path: String = "res://assets/audio/advisor/%s.wav" % cue
		var clip_path: String = ""
		if _path_exists(ogg_path):
			clip_path = ogg_path
		elif _path_exists(wav_path):
			clip_path = wav_path
		assert_false(clip_path.is_empty(),
			"Professor Witt voice clip must exist at %s (or .wav)" % ogg_path)

		var stream: AudioStream = null
		if advisor != null and advisor.has_method(&"get_voice_stream"):
			var sv: Variant = advisor.call(&"get_voice_stream", StringName(cue))
			if sv is AudioStream:
				stream = sv as AudioStream
		if stream == null and not clip_path.is_empty():
			var ar: Resource = load_res(clip_path)
			if ar is AudioStream:
				stream = ar as AudioStream
		if assert_not_null(stream, "Voice clip '%s' must load as AudioStream" % cue):
			var dur_sec: float = stream.get_length()
			assert_gt(dur_sec, 0.5,
				"Voice clip '%s' duration must be > 0.5s (actual=%.3fs)" % [cue, dur_sec])

	# Verify ZERO .mp4 files anywhere inside res://assets/
	var mp4_files: Array[String] = _find_files_with_extension("res://assets", ".mp4")
	assert_eq(mp4_files.size(), 0,
		"Zero .mp4 files allowed inside res://assets/ (found: %s)" % str(mp4_files))

	# Verify trigger_cue emits EventBus.advisor_message
	if advisor != null:
		var adv_cap: Dictionary = capture_signal(eb, &"advisor_message")
		var triggered: bool = false
		if advisor.has_method(&"trigger_cue"):
			triggered = bool(advisor.call(&"trigger_cue", &"witt_m01_wakeup", true))
		assert_true(triggered, "ProfessorWittAdvisor.trigger_cue(&'witt_m01_wakeup', true) must return true")
		await step_frames(1)
		assert_ge(float(adv_cap["count"]), 1.0,
			"ProfessorWittAdvisor.trigger_cue must emit EventBus.advisor_message")
		var last_args: Array = adv_cap.get("last_args", []) as Array
		if last_args.size() >= 3:
			assert_false(str(last_args[2]).strip_edges().is_empty(),
				"advisor_message line_text must be non-empty")

	# Instantiate AdvisorPanel.tscn cleanly
	var panel: Node = instantiate_scene("res://ui/AdvisorPanel.tscn")
	assert_not_null(panel, "res://ui/AdvisorPanel.tscn must instantiate cleanly")


# =============================================================================
# S10 — Isolated JSON Save/Load Round-Trip via SaveManager + Cleanup
# =============================================================================

func _test_s10_json_save_load() -> void:
	var sm: Node = get_autoload(&"SaveManager")
	var gs: Node = get_autoload(&"GameState")
	if not assert_not_null(sm, "SaveManager autoload must exist"):
		return
	if not assert_not_null(gs, "GameState autoload must exist"):
		return

	const TEST_SLOT: int = 2
	var expected_path: String = "user://save_slot_%d.json" % TEST_SLOT
	if sm.has_method(&"get_save_path"):
		var sp: Variant = sm.call(&"get_save_path", TEST_SLOT)
		if sp is String and not (sp as String).is_empty():
			expected_path = sp as String
	elif sm.has_method(&"get_slot_path"):
		var sp2: Variant = sm.call(&"get_slot_path", TEST_SLOT)
		if sp2 is String and not (sp2 as String).is_empty():
			expected_path = sp2 as String

	# Back up any pre-existing save file at expected_path and remove stale file before test
	var abs_save: String = ProjectSettings.globalize_path(expected_path)
	var had_backup: bool = false
	var backup_bytes: PackedByteArray = PackedByteArray()
	if FileAccess.file_exists(abs_save):
		backup_bytes = FileAccess.get_file_as_bytes(abs_save)
		had_backup = true
		DirAccess.remove_absolute(abs_save)

	# Snapshot GameState before mutating
	var orig_grit: int = int(gs.get("grit_tokens")) if "grit_tokens" in gs else 0
	var orig_state_dict: Dictionary = {}
	if gs.has_method(&"to_dict"):
		var snap_v: Variant = gs.call(&"to_dict")
		if snap_v is Dictionary:
			orig_state_dict = (snap_v as Dictionary).duplicate(true)

	# Reset to clean campaign baseline, then mutate with verifiable sentinel values
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	elif gs.has_method(&"reset_state"):
		gs.call(&"reset_state")
	elif gs.has_method(&"reset"):
		gs.call(&"reset")

	if "grit_tokens" in gs:
		gs.set("grit_tokens", 1337)
	elif gs.has_method(&"set_grit_tokens"):
		gs.call(&"set_grit_tokens", 1337)
	if gs.has_method(&"unlock_weapon"):
		gs.call(&"unlock_weapon", &"lorentz_railgun")
	if gs.has_method(&"collect_audio_log"):
		gs.call(&"collect_audio_log", &"LOG_BS_01")
	if gs.has_method(&"mark_mission_completed"):
		gs.call(&"mark_mission_completed", &"M01_dead_week_wakeup")

	var saved: bool = _save_slot_helper(sm, TEST_SLOT)
	assert_true(saved, "SaveManager must save isolated slot %d cleanly" % TEST_SLOT)

	# Verify JSON file exists on disk and parses as a valid Dictionary
	assert_file_exists(expected_path, "Saved JSON file must exist at %s" % expected_path)
	var raw_json: String = read_text_file(expected_path)
	var parsed: Variant = null
	if not raw_json.strip_edges().is_empty():
		parsed = JSON.parse_string(raw_json)
	assert_true(parsed is Dictionary and not (parsed as Dictionary).is_empty(),
		"Save file '%s' must contain valid non-empty JSON Dictionary" % expected_path)

	# Reset GameState via frozen reset_for_campaign() and confirm mutations cleared
	if gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")
	elif gs.has_method(&"reset_state"):
		gs.call(&"reset_state")
	elif gs.has_method(&"reset"):
		gs.call(&"reset")
	if "grit_tokens" in gs:
		gs.set("grit_tokens", 0)
	elif gs.has_method(&"set_grit_tokens"):
		gs.call(&"set_grit_tokens", 0)

	var grit_cleared: int = int(gs.get("grit_tokens")) if "grit_tokens" in gs else -1
	assert_ne(grit_cleared, 1337, "GameState grit_tokens must differ from sentinel before load")
	if gs.has_method(&"has_weapon"):
		assert_false(bool(gs.call(&"has_weapon", &"lorentz_railgun")),
			"GameState lorentz_railgun must be cleared before load")
	if gs.has_method(&"has_audio_log"):
		assert_false(bool(gs.call(&"has_audio_log", &"LOG_BS_01")),
			"GameState LOG_BS_01 must be cleared before load")
	if gs.has_method(&"is_mission_completed"):
		assert_false(bool(gs.call(&"is_mission_completed", &"M01_dead_week_wakeup")),
			"GameState M01_dead_week_wakeup completion must be cleared before load")

	# Load isolated slot and assert full round-trip restoration
	var loaded: bool = _load_slot_helper(sm, TEST_SLOT)
	assert_true(loaded, "SaveManager must load isolated slot %d cleanly" % TEST_SLOT)
	var grit_restored: int = int(gs.get("grit_tokens")) if "grit_tokens" in gs else -1
	assert_eq(grit_restored, 1337, "Save/Load round-trip must restore grit_tokens=1337")
	if gs.has_method(&"has_weapon"):
		assert_true(bool(gs.call(&"has_weapon", &"lorentz_railgun")),
			"Save/Load round-trip must restore unlocked weapon 'lorentz_railgun'")
	if gs.has_method(&"has_audio_log"):
		assert_true(bool(gs.call(&"has_audio_log", &"LOG_BS_01")),
			"Save/Load round-trip must restore collected audio log 'LOG_BS_01'")
	if gs.has_method(&"is_mission_completed"):
		assert_true(bool(gs.call(&"is_mission_completed", &"M01_dead_week_wakeup")),
			"Save/Load round-trip must restore completed mission 'M01_dead_week_wakeup'")

	# Clean up isolated slot file (restoring any pre-existing user backup) & restore GameState
	if had_backup:
		var backup_dir: String = abs_save.get_base_dir()
		if not backup_dir.is_empty():
			DirAccess.make_dir_recursive_absolute(backup_dir)
		var bf: FileAccess = FileAccess.open(abs_save, FileAccess.WRITE)
		if bf != null:
			bf.store_buffer(backup_bytes)
			bf.close()
	else:
		if sm.has_method(&"delete_save_slot"):
			sm.call(&"delete_save_slot", TEST_SLOT)
		elif sm.has_method(&"delete_slot"):
			sm.call(&"delete_slot", TEST_SLOT)
		if FileAccess.file_exists(abs_save):
			DirAccess.remove_absolute(abs_save)

	if not orig_state_dict.is_empty() and gs.has_method(&"from_dict"):
		gs.call(&"from_dict", orig_state_dict)
	elif "grit_tokens" in gs:
		gs.set("grit_tokens", orig_grit)


# =============================================================================
# S11 — Procedural DSP Audio PCM (SFXPatches, AureliusVocoder, SynthwaveSequencer)
# =============================================================================

func _test_s11_procedural_dsp_pcm() -> void:
	var synth_autoload: Node = get_autoload(&"AudioSynthesizer")

	# Assert all 3 canonical DSP scripts exist (prevent fallback autoload masking missing scripts)
	var sfx_path: String = "res://audio/SFXPatches.gd"
	var voc_path: String = "res://audio/AureliusVocoder.gd"
	var seq_path: String = "res://audio/SynthwaveSequencer.gd"
	assert_file_exists(sfx_path, "DSP script %s must exist" % sfx_path)
	assert_file_exists(voc_path, "DSP script %s must exist" % voc_path)
	assert_file_exists(seq_path, "DSP script %s must exist" % seq_path)

	# 1. SFXPatches
	var sfx_frames: PackedVector2Array = _extract_dsp_frames(
		sfx_path,
		synth_autoload,
		[
			{"m": &"generate_patch_pcm", "args": [&"lorentz_railgun", 4096]},
			{"m": &"generate_patch_pcm", "args": [&"lorentz_railgun"]},
			{"m": &"get_wav_stream", "args": [&"lorentz_railgun"]},
			{"m": &"generate_railgun_pcm", "args": []},
			{"m": &"generate_nailer_pcm", "args": []},
			{"m": &"generate_explosion_pcm", "args": []},
			{"m": &"generate_sfx_pcm", "args": [&"lorentz_railgun"]},
			{"m": &"generate_patch", "args": [&"lorentz_railgun"]},
			{"m": &"generate_wav", "args": [&"lorentz_railgun"]},
			{"m": &"build_sfx_stream", "args": [&"lorentz_railgun"]},
			{"m": &"get_sfx_stream", "args": [&"lorentz_railgun"]},
			{"m": &"synthesize_sfx", "args": [&"lorentz_railgun"]},
			{"m": &"render_pcm", "args": [4096]},
			{"m": &"generate_pcm", "args": [4096]},
		],
		[
			{"m": &"generate_test_buffer", "args": [&"lorentz_railgun", 4096]},
			{"m": &"synthesize_preview_buffer", "args": [&"lorentz_railgun", 4096]},
			{"m": &"generate_sfx_pcm", "args": [&"lorentz_railgun"]},
			{"m": &"synthesize_sfx", "args": [&"lorentz_railgun"]},
			{"m": &"build_sfx_stream", "args": [&"lorentz_railgun"]},
			{"m": &"get_sfx_stream", "args": [&"lorentz_railgun"]},
		]
	)
	assert_true(verify_pcm_audio_frames(sfx_frames, 2048, 0.01),
		"SFXPatches must generate >= 2048 finite stereo PCM frames with peak > 0.01 (%s)" % get_last_helper_error())

	# 2. AureliusVocoder
	var voc_frames: PackedVector2Array = _extract_dsp_frames(
		voc_path,
		synth_autoload,
		[
			{"m": &"generate_pcm_buffer", "args": ["ACADEMIC PROBATION ACTIVE", 4096]},
			{"m": &"generate_pcm_buffer", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"synthesize_phrase_pcm", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"synthesize_pcm", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"synthesize_text", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"synthesize", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"generate_pcm", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"generate_wav", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"render_broadcast", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"render_pcm", "args": [4096]},
		],
		[
			{"m": &"generate_test_buffer", "args": [&"aurelius_vocoder", 4096]},
			{"m": &"synthesize_phrase_pcm", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"synthesize_vocoder_pcm", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"render_broadcast", "args": ["ACADEMIC PROBATION ACTIVE"]},
			{"m": &"synthesize_broadcast_pcm", "args": ["ACADEMIC PROBATION ACTIVE"]},
		]
	)
	assert_true(verify_pcm_audio_frames(voc_frames, 2048, 0.01),
		"AureliusVocoder must generate >= 2048 finite stereo PCM frames with peak > 0.01 (%s)" % get_last_helper_error())

	# 3. SynthwaveSequencer
	var seq_frames: PackedVector2Array = _extract_dsp_frames(
		seq_path,
		synth_autoload,
		[
			{"m": &"generate_pcm_buffer", "args": [4096]},
			{"m": &"render_frames", "args": [4096]},
			{"m": &"generate_frames", "args": [4096]},
			{"m": &"render_pcm", "args": [4096]},
			{"m": &"generate_pcm", "args": [4096]},
			{"m": &"mix_frames", "args": [4096]},
			{"m": &"synthesize_frames", "args": [4096]},
			{"m": &"render_bar_pcm", "args": []},
			{"m": &"generate_bar", "args": []},
		],
		[
			{"m": &"generate_test_buffer", "args": [&"synthwave", 4096]},
			{"m": &"render_bar_pcm", "args": []},
			{"m": &"render_synthwave_pcm", "args": [4096]},
			{"m": &"generate_music_frames", "args": [4096]},
			{"m": &"render_music_frames", "args": [4096]},
		]
	)
	assert_true(verify_pcm_audio_frames(seq_frames, 2048, 0.01),
		"SynthwaveSequencer must generate >= 2048 finite stereo PCM frames with peak > 0.01 (%s)" % get_last_helper_error())


# =============================================================================
# Internal Helpers (Zero Compile-Time Coupling)
# =============================================================================

func _create_static_floor(box_size: Vector3, pos: Vector3) -> StaticBody3D:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.name = "SmokeTestFloor"
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00
	var cs: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box_size
	cs.shape = shape
	sb.add_child(cs)
	get_test_sandbox().add_child(sb)
	sb.global_position = pos
	return sb


func _count_valid_mesh_nodes(root: Variant) -> int:
	if not is_instance_valid(root) or not (root is Node):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				count += 1
		elif cur is MultiMeshInstance3D:
			var mmi: MultiMeshInstance3D = cur as MultiMeshInstance3D
			if mmi.multimesh != null and mmi.multimesh.mesh != null:
				if mmi.multimesh.mesh.get_surface_count() > 0 and mmi.multimesh.instance_count > 0:
					count += 1
		for c: Node in cur.get_children():
			stack.append(c)
	return count


func _count_collision_shapes_on_layer(root: Variant, layer_bit: int) -> int:
	if not is_instance_valid(root) or not (root is Node):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is CollisionShape3D:
			var cs: CollisionShape3D = cur as CollisionShape3D
			if cs.shape != null:
				var p: Node = cs.get_parent()
				if is_instance_valid(p) and p is CollisionObject3D and ((p as CollisionObject3D).collision_layer & layer_bit) != 0:
					count += 1
		for c: Node in cur.get_children():
			stack.append(c)
	return count


func _has_collision_layer_bit(root: Variant, layer_bit: int) -> bool:
	if not is_instance_valid(root) or not (root is Node):
		return false
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is CollisionObject3D:
			if ((cur as CollisionObject3D).collision_layer & layer_bit) != 0:
				return true
		for c: Node in cur.get_children():
			stack.append(c)
	return false


func _has_subterranean_geometry(root: Variant, y_threshold: float) -> bool:
	if not is_instance_valid(root) or not (root is Node):
		return false
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var aabb: AABB = mi.get_aabb()
				var min_y: float = mi.global_position.y + aabb.position.y
				if min_y <= y_threshold:
					return true
		for c: Node in cur.get_children():
			stack.append(c)
	return false


func _find_any_nodes(root: Variant, tokens: Array[String]) -> Array[Node]:
	if not is_instance_valid(root) or not (root is Node):
		return []
	var root_node: Node = root as Node
	var seen: Dictionary = {}
	var out: Array[Node] = []
	for tok: String in tokens:
		var found: Array[Node] = find_nodes_by_class_or_name(root_node, tok)
		for n: Node in found:
			if not is_instance_valid(n):
				continue
			var iid: int = n.get_instance_id()
			if not seen.has(iid):
				seen[iid] = true
				out.append(n)
	return out


func _find_first_node(root: Variant, tokens: Array[String]) -> Node:
	var found: Array[Node] = _find_any_nodes(root, tokens)
	return found[0] if not found.is_empty() else null


func _try_call_any_no_arg(obj: Variant, names: Array[StringName]) -> bool:
	if not is_instance_valid(obj) or not (obj is Object):
		return false
	var target_obj: Object = obj as Object
	for m: StringName in names:
		if target_obj.has_method(m):
			var req: int = _get_method_required_arg_count(target_obj, m)
			if req == 0:
				target_obj.call(m)
				return true
	return false


func _try_call_any_with_arg(obj: Variant, names: Array[StringName], arg: Variant) -> bool:
	if not is_instance_valid(obj) or not (obj is Object):
		return false
	var target_obj: Object = obj as Object
	for m: StringName in names:
		if target_obj.has_method(m):
			var arity: int = _get_method_arg_count(target_obj, m)
			var req: int = _get_method_required_arg_count(target_obj, m)
			if arity >= 1 and req >= 0 and req <= 1:
				var res: Variant = target_obj.call(m, arg)
				if typeof(res) == TYPE_BOOL:
					return bool(res)
				return true
	return false


func _get_method_arg_count(obj: Variant, method_name: StringName) -> int:
	if not is_instance_valid(obj) or not (obj is Object):
		return -1
	var target_obj: Object = obj as Object
	var target: String = String(method_name)
	for info: Dictionary in target_obj.get_method_list():
		if str(info.get("name", "")) == target:
			var args: Variant = info.get("args", [])
			if args is Array:
				return (args as Array).size()
	if target_obj is Script:
		for sinfo: Dictionary in (target_obj as Script).get_script_method_list():
			if str(sinfo.get("name", "")) == target:
				var sargs: Variant = sinfo.get("args", [])
				if sargs is Array:
					return (sargs as Array).size()
	return -1


func _get_method_required_arg_count(obj: Variant, method_name: StringName) -> int:
	if not is_instance_valid(obj) or not (obj is Object):
		return -1
	var target_obj: Object = obj as Object
	var target: String = String(method_name)
	for info: Dictionary in target_obj.get_method_list():
		if str(info.get("name", "")) == target:
			var args: Variant = info.get("args", [])
			var defaults: Variant = info.get("default_args", [])
			var total: int = (args as Array).size() if args is Array else 0
			var defs: int = (defaults as Array).size() if defaults is Array else 0
			return maxi(0, total - defs)
	if target_obj is Script:
		for sinfo: Dictionary in (target_obj as Script).get_script_method_list():
			if str(sinfo.get("name", "")) == target:
				var sargs: Variant = sinfo.get("args", [])
				var sdefaults: Variant = sinfo.get("default_args", [])
				var stotal: int = (sargs as Array).size() if sargs is Array else 0
				var sdefs: int = (sdefaults as Array).size() if sdefaults is Array else 0
				return maxi(0, stotal - sdefs)
	return -1


func _enter_vehicle_helper(veh: Variant, driver: Variant) -> bool:
	if not is_instance_valid(veh) or not (veh is Node):
		return false
	var veh_node: Node = veh as Node
	var driver_node: Node = (driver as Node) if (is_instance_valid(driver) and driver is Node) else null
	for m: StringName in [&"enter_driver", &"enter_vehicle", &"set_driver", &"mount_driver", &"occupy", &"board_vehicle"]:
		if veh_node.has_method(m):
			var req: int = _get_method_required_arg_count(veh_node, m)
			var arity: int = _get_method_arg_count(veh_node, m)
			var res: Variant = null
			if arity == 0 or (req == 0 and driver_node == null):
				res = veh_node.call(m)
			elif arity >= 1 and req >= 0 and req <= 1:
				res = veh_node.call(m, driver_node)
			else:
				continue
			if typeof(res) == TYPE_BOOL:
				return bool(res)
			return true
	return false


func _read_vehicle_third_person_state(veh: Variant) -> bool:
	if not is_instance_valid(veh) or not (veh is Node):
		return false
	var veh_node: Node = veh as Node
	for m: StringName in [&"is_third_person_camera", &"is_third_person", &"get_is_third_person"]:
		if veh_node.has_method(m):
			return bool(veh_node.call(m))
	for prop: String in ["is_third_person", "third_person_camera", "use_third_person", "chase_cam_active"]:
		if prop in veh_node:
			return bool(veh_node.get(prop))
	return false


func _apply_vehicle_throttle(veh: Variant, throttle: float) -> void:
	if not is_instance_valid(veh) or not (veh is Node):
		return
	var veh_node: Node = veh as Node
	if veh_node.has_method(&"set_control_inputs"):
		var ctrl_arity: int = _get_method_arg_count(veh_node, &"set_control_inputs")
		var ctrl_req: int = _get_method_required_arg_count(veh_node, &"set_control_inputs")
		if ctrl_arity >= 3 and ctrl_req >= 0 and ctrl_req <= 3:
			veh_node.call(&"set_control_inputs", throttle, 0.0, 0.0)
			return
		elif ctrl_arity >= 2 and ctrl_req >= 0 and ctrl_req <= 2:
			veh_node.call(&"set_control_inputs", throttle, 0.0)
			return
		elif ctrl_arity >= 1 and ctrl_req >= 0 and ctrl_req <= 1:
			veh_node.call(&"set_control_inputs", throttle)
			return
	if veh_node.has_method(&"set_drive_input"):
		var arity: int = _get_method_arg_count(veh_node, &"set_drive_input")
		if arity >= 3:
			veh_node.call(&"set_drive_input", throttle, 0.0, 0.0)
		elif arity == 2:
			veh_node.call(&"set_drive_input", throttle, 0.0)
		else:
			veh_node.call(&"set_drive_input", throttle)
		return
	if veh_node.has_method(&"set_throttle"):
		veh_node.call(&"set_throttle", throttle)
		return
	if veh_node is VehicleBody3D:
		(veh_node as VehicleBody3D).engine_force = 38000.0 * throttle


func _read_float_prop(obj: Variant, names: Array[String], fallback: float) -> float:
	if not is_instance_valid(obj) or not (obj is Object):
		return fallback
	var target_obj: Object = obj as Object
	for prop: String in names:
		if prop in target_obj:
			return float(target_obj.get(prop))
	return fallback


func _deal_damage_helper(target: Variant, amount: float) -> bool:
	if not is_instance_valid(target) or not (target is Object):
		return false
	var target_obj: Object = target as Object
	for m: StringName in [&"apply_damage", &"take_damage", &"damage"]:
		if target_obj.has_method(m):
			var req: int = _get_method_required_arg_count(target_obj, m)
			if req <= 1:
				target_obj.call(m, amount)
				return true
			elif req == 2:
				target_obj.call(m, amount, &"kinetic")
				return true
	return false


func _apply_cryo_helper(target: Variant) -> bool:
	if not is_instance_valid(target) or not (target is Object):
		return false
	var target_obj: Object = target as Object
	for m: StringName in [&"apply_cryo", &"apply_freeze", &"apply_brittle_frozen", &"set_brittle_frozen"]:
		if target_obj.has_method(m):
			var req: int = _get_method_required_arg_count(target_obj, m)
			if req == 0:
				target_obj.call(m)
			else:
				target_obj.call(m, 100.0)
			return true
	if target_obj.has_method(&"apply_status"):
		var req: int = _get_method_required_arg_count(target_obj, &"apply_status")
		if req <= 1:
			target_obj.call(&"apply_status", &"BRITTLE_FROZEN")
		else:
			target_obj.call(&"apply_status", &"BRITTLE_FROZEN", 5.0)
		return true
	return false


func _apply_emp_or_hack_helper(target: Variant) -> bool:
	if not is_instance_valid(target) or not (target is Object):
		return false
	var target_obj: Object = target as Object
	for m: StringName in [&"apply_emp", &"apply_quickhack", &"on_hacked", &"stun"]:
		if target_obj.has_method(m):
			var req: int = _get_method_required_arg_count(target_obj, m)
			if req == 0:
				target_obj.call(m)
			elif m == &"apply_quickhack" or m == &"on_hacked":
				target_obj.call(m, &"hack_short_circuit")
			else:
				target_obj.call(m, 3.5)
			return true
	return false


func _read_boss_phase(boss: Variant) -> int:
	if not is_instance_valid(boss) or not (boss is Object):
		return -1
	var boss_obj: Object = boss as Object
	if boss_obj.has_method(&"get_current_phase"):
		return int(boss_obj.call(&"get_current_phase"))
	if boss_obj.has_method(&"get_phase"):
		return int(boss_obj.call(&"get_phase"))
	for prop: String in ["current_phase", "phase", "boss_phase"]:
		if prop in boss_obj:
			return int(boss_obj.get(prop))
	return -1


func _reset_heat_helper(cd: Variant) -> void:
	if not is_instance_valid(cd) or not (cd is Node):
		return
	var cd_node: Node = cd as Node
	if cd_node.has_method(&"reset_heat"):
		cd_node.call(&"reset_heat")
	elif cd_node.has_method(&"clear_heat"):
		cd_node.call(&"clear_heat")
	elif cd_node.has_method(&"set_heat"):
		cd_node.call(&"set_heat", 0.0)
	elif "heat_score" in cd_node:
		cd_node.set("heat_score", 0.0)


func _set_or_add_heat_helper(cd: Variant, val: float) -> bool:
	if not is_instance_valid(cd) or not (cd is Node):
		return false
	var cd_node: Node = cd as Node
	if cd_node.has_method(&"set_heat"):
		cd_node.call(&"set_heat", val)
		return true
	if cd_node.has_method(&"add_heat"):
		cd_node.call(&"add_heat", val)
		return true
	if cd_node.has_method(&"escalate_heat"):
		cd_node.call(&"escalate_heat", val)
		return true
	return false


func _read_heat_stars(cd: Variant) -> int:
	if not is_instance_valid(cd) or not (cd is Node):
		return -1
	var cd_node: Node = cd as Node
	if cd_node.has_method(&"get_heat_stars"):
		return int(cd_node.call(&"get_heat_stars"))
	if cd_node.has_method(&"get_star_level"):
		return int(cd_node.call(&"get_star_level"))
	if cd_node.has_method(&"get_stars"):
		return int(cd_node.call(&"get_stars"))
	for prop: String in ["heat_stars", "star_level", "current_stars", "stars"]:
		if prop in cd_node:
			return int(cd_node.get(prop))
	var gs: Node = get_autoload(&"GameState")
	if is_instance_valid(gs):
		for prop: String in ["heat_stars", "heat_level", "wanted_stars"]:
			if prop in gs:
				return int(gs.get(prop))
	return -1


func _is_callbox_on_cooldown(cb: Variant) -> bool:
	if not is_instance_valid(cb) or not (cb is Node):
		return false
	var cb_node: Node = cb as Node
	if cb_node.has_method(&"is_on_cooldown"):
		return bool(cb_node.call(&"is_on_cooldown"))
	for prop: String in ["cooldown_remaining", "cooldown_timer", "cooldown"]:
		if prop in cb_node:
			return float(cb_node.get(prop)) > 0.0
	for bprop: String in ["on_cooldown", "is_cooling_down"]:
		if bprop in cb_node:
			return bool(cb_node.get(bprop))
	return false


func _save_slot_helper(sm: Variant, slot: int) -> bool:
	if not is_instance_valid(sm) or not (sm is Node):
		return false
	var sm_node: Node = sm as Node
	for m: StringName in [&"save_slot", &"save_game", &"save"]:
		if sm_node.has_method(m):
			var r: Variant = sm_node.call(m, slot)
			if typeof(r) == TYPE_BOOL:
				return bool(r)
			if typeof(r) == TYPE_INT:
				return int(r) == OK
			return r != null
	return false


func _load_slot_helper(sm: Variant, slot: int) -> bool:
	if not is_instance_valid(sm) or not (sm is Node):
		return false
	var sm_node: Node = sm as Node
	for m: StringName in [&"load_slot", &"load_game", &"load"]:
		if sm_node.has_method(m):
			var r: Variant = sm_node.call(m, slot)
			if typeof(r) == TYPE_BOOL:
				return bool(r)
			if typeof(r) == TYPE_INT:
				return int(r) == OK
			if r is Dictionary:
				return not (r as Dictionary).is_empty()
			return r != null
	return false


func _find_files_with_extension(root_res_dir: String, ext_lower: String) -> Array[String]:
	var found: Array[String] = []
	var stack: Array[String] = [root_res_dir]
	while not stack.is_empty():
		var cur_dir: String = stack.pop_back()
		var da: DirAccess = DirAccess.open(cur_dir)
		if da == null:
			continue
		da.list_dir_begin()
		var fname: String = da.get_next()
		while not fname.is_empty():
			if not fname.begins_with("."):
				var child_path: String = cur_dir.path_join(fname)
				if da.current_is_dir():
					stack.append(child_path)
				elif fname.to_lower().ends_with(ext_lower):
					found.append(child_path)
			fname = da.get_next()
		da.list_dir_end()
	return found


func _extract_dsp_frames(
	script_path: String,
	fallback_autoload: Variant,
	script_candidates: Array[Dictionary],
	fallback_candidates: Array[Dictionary] = []
) -> PackedVector2Array:
	var target_entries: Array[Dictionary] = []
	var created_nodes: Array[Node] = []
	var created_objects: Array[Object] = []

	var res: Resource = load_res(script_path)
	if res is Script:
		var scr: Script = res as Script
		target_entries.append({"obj": scr, "cands": script_candidates})
		if scr.can_instantiate():
			var inst: Variant = scr.call(&"new")
			if is_instance_valid(inst) and inst is Object:
				if inst is Node:
					get_test_sandbox().add_child(inst as Node)
					if is_instance_valid(inst):
						created_nodes.append(inst as Node)
						target_entries.append({"obj": inst as Object, "cands": script_candidates})
				elif not (inst is RefCounted):
					created_objects.append(inst as Object)
					target_entries.append({"obj": inst as Object, "cands": script_candidates})
				else:
					target_entries.append({"obj": inst as Object, "cands": script_candidates})
		if is_instance_valid(fallback_autoload) and fallback_autoload is Node and not fallback_candidates.is_empty():
			target_entries.append({"obj": fallback_autoload as Object, "cands": fallback_candidates})

	var best: PackedVector2Array = PackedVector2Array()
	for tentry: Dictionary in target_entries:
		var obj_var: Variant = tentry["obj"]
		if not is_instance_valid(obj_var):
			continue
		var obj: Object = obj_var as Object
		var cands: Array[Dictionary] = []
		cands.assign(tentry["cands"])
		for cand: Dictionary in cands:
			if not is_instance_valid(obj):
				break
			var mname: StringName = cand["m"] as StringName
			if not obj.has_method(mname):
				continue
			var m_args: Array = cand["args"] as Array
			var arity: int = _get_method_arg_count(obj, mname)
			var req: int = _get_method_required_arg_count(obj, mname)
			if arity < m_args.size() or req < 0 or req > m_args.size():
				continue
			var out: Variant = obj.callv(mname, m_args)
			var frames: PackedVector2Array = _variant_to_stereo_frames(out)
			if frames.size() > best.size():
				best = frames
			if best.size() >= 2048:
				break
		if best.size() >= 2048:
			break

	for cn: Node in created_nodes:
		if is_instance_valid(cn):
			cn.queue_free()
	for co: Object in created_objects:
		if is_instance_valid(co):
			co.free()
	return best


func _variant_to_stereo_frames(v: Variant) -> PackedVector2Array:
	if v is PackedVector2Array:
		return v as PackedVector2Array
	if v is PackedFloat32Array:
		var mono: PackedFloat32Array = v as PackedFloat32Array
		var stereo: PackedVector2Array = PackedVector2Array()
		stereo.resize(mono.size())
		for i: int in range(mono.size()):
			var s: float = mono[i]
			stereo[i] = Vector2(s, s)
		return stereo
	if is_instance_valid(v) and v is AudioStreamWAV:
		return _wav_to_stereo_frames(v as AudioStreamWAV)
	return PackedVector2Array()


func _wav_to_stereo_frames(wav: Variant) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if not is_instance_valid(wav) or not (wav is AudioStreamWAV):
		return out
	var wav_stream: AudioStreamWAV = wav as AudioStreamWAV
	var data: PackedByteArray = wav_stream.data
	if data.is_empty():
		return out

	if wav_stream.format == AudioStreamWAV.FORMAT_16_BITS:
		if wav_stream.stereo:
			var n_frames: int = data.size() >> 2
			out.resize(n_frames)
			for i: int in range(n_frames):
				var o: int = i * 4
				var l_raw: int = data[o] | (data[o + 1] << 8)
				if l_raw >= 32768:
					l_raw -= 65536
				var r_raw: int = data[o + 2] | (data[o + 3] << 8)
				if r_raw >= 32768:
					r_raw -= 65536
				out[i] = Vector2(float(l_raw) / 32768.0, float(r_raw) / 32768.0)
		else:
			var n_frames: int = data.size() >> 1
			out.resize(n_frames)
			for i: int in range(n_frames):
				var o: int = i * 2
				var s_raw: int = data[o] | (data[o + 1] << 8)
				if s_raw >= 32768:
					s_raw -= 65536
				var sf: float = float(s_raw) / 32768.0
				out[i] = Vector2(sf, sf)
	elif wav_stream.format == AudioStreamWAV.FORMAT_8_BITS:
		if wav_stream.stereo:
			var n_frames: int = data.size() >> 1
			out.resize(n_frames)
			for i: int in range(n_frames):
				var l_s: int = data[i * 2]
				if l_s >= 128:
					l_s -= 256
				var r_s: int = data[i * 2 + 1]
				if r_s >= 128:
					r_s -= 256
				out[i] = Vector2(float(l_s) / 128.0, float(r_s) / 128.0)
		else:
			var n_frames: int = data.size()
			out.resize(n_frames)
			for i: int in range(n_frames):
				var s8: int = data[i]
				if s8 >= 128:
					s8 -= 256
				var sf8: float = float(s8) / 128.0
				out[i] = Vector2(sf8, sf8)
	return out


func _parse_json_out(args: PackedStringArray) -> String:
	var i: int = 0
	while i < args.size():
		var raw: String = args[i].strip_edges()
		if raw == "--json-out" and i + 1 < args.size():
			return args[i + 1].strip_edges()
		elif raw.begins_with("--json-out="):
			return raw.substr(11).strip_edges()
		i += 1
	return ""


func _resolve_output_path(path_in: String) -> String:
	var p: String = path_in.strip_edges().replace("\\", "/")
	if p.begins_with("user://") or p.begins_with("res://"):
		return ProjectSettings.globalize_path(p).replace("\\", "/")
	if p.is_absolute_path():
		return p
	var root_abs: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	return root_abs.path_join(p)
