extends SceneTree

# Protocol: Boilermaker — Dual-Mode Pivot 10-Shot 2560x1440 RTX_ULTRA Showcase Capture Harness.
# Invoked via:
#   Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . \
#     -s res://tests/pivot/CapturePivotShowcase.gd -- \
#     --output-dir "<dir>" [--only 1..10] [--wait-frames 64] [--preset RTX_ULTRA] [--use-subviewport]

const TARGET_SIZE: Vector2i = Vector2i(2560, 1440)
const TARGET_SIZE_F: Vector2 = Vector2(2560.0, 1440.0)
const DEFAULT_WAIT_FRAMES: int = 75
const SAMPLE_FRAMES: int = 30
const VALID_PRESETS: Array[String] = ["RTX_ULTRA", "HIGH", "LAPTOP"]

const PATH_TITLE_SCREEN: String = "res://ui/TitleScreen.tscn"
const PATH_CAMPAIGN_WORLD: String = "res://world/CampaignWorld.tscn"
const PATH_PURDUE_1TO1_WORLD: String = "res://world/PurdueOneToOneWorld.tscn"

var _preset: String = "RTX_ULTRA"
var _output_dir_arg: String = "qa_captures_pivot"
var _abs_output_dir: String = ""
var _wait_frames: int = DEFAULT_WAIT_FRAMES
var _force_subviewport: bool = false
var _only_explicit: bool = false
var _selected_shots: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

var _host_node: Node = null
var _using_subviewport: bool = false
var _capture_vp: Viewport = null
var _sub_vp: SubViewport = null
var _sub_cam: Camera3D = null
var _ui_proxy_host: Node = null
var _ui_proxy_layer: CanvasLayer = null
var _active_source_camera: Camera3D = null
var _process_hook_connected: bool = false

var _orig_root_disable_3d: bool = false
var _orig_root_shadow_atlas: int = 8192
var _orig_master_muted: bool = false
var _master_mute_overridden: bool = false
var _orig_cd_auto_spawn: bool = true
var _cd_auto_spawn_overridden: bool = false

var _peak_vram_bytes: int = 0
var _campaign_peak_vram_bytes: int = 0
var _purdue_1to1_peak_vram_bytes: int = 0

# cl_instance_id (int) -> { "enter_vp_id": int, "sub_vp_id": int, "from_staging": bool, "hook": Callable }
var _rerouted_canvas_layers: Dictionary = {}
# Array[Dictionary]: { "ctrl_id": int, "orig_parent_id": int, "orig_index": int, "from_staging": bool }
var _reparented_controls: Array[Dictionary] = []

# Optional per-frame pin hook run on every warmup & sample frame (e.g. Shot 07 LIVE TX waveform pin)
var _per_frame_pin_hook: Callable = Callable()


func _initialize() -> void:
	if not process_frame.is_connected(_on_process_frame):
		process_frame.connect(_on_process_frame)
		_process_hook_connected = true
	call_deferred(&"_run_showcase")


func _on_process_frame() -> void:
	if _using_subviewport and is_instance_valid(_sub_cam) and _sub_cam.is_inside_tree():
		if (
			is_instance_valid(_active_source_camera)
			and _active_source_camera.is_inside_tree()
			and not _active_source_camera.is_queued_for_deletion()
		):
			_copy_camera_state(_active_source_camera, _sub_cam)


# ==============================================================================
# Main Orchestrator (3-Phase World Execution Order + Telemetry Merge)
# ==============================================================================

func _run_showcase() -> void:
	var raw_args: PackedStringArray = OS.get_cmdline_user_args()
	if raw_args.is_empty():
		raw_args = OS.get_cmdline_args()

	var cli: Dictionary = _parse_cli_args(raw_args)
	if not bool(cli.get("ok", false)):
		var cli_err: String = "[PIVOT-CAP][ERROR] %s" % str(cli.get("error", "Invalid CLI arguments"))
		push_error(cli_err)
		print(cli_err)
		await _exit_showcase(2)
		return

	_preset = str(cli.get("preset", "RTX_ULTRA"))
	_output_dir_arg = str(cli.get("output_dir", "qa_captures_pivot"))
	_wait_frames = maxi(30, int(cli.get("wait_frames", DEFAULT_WAIT_FRAMES)))
	_force_subviewport = bool(cli.get("use_subviewport", false))
	_only_explicit = bool(cli.get("only_explicit", false))
	_selected_shots.clear()
	var parsed_shots_var: Variant = cli.get("shots", [])
	if parsed_shots_var is Array:
		for s_var: Variant in (parsed_shots_var as Array):
			_selected_shots.append(int(s_var))

	# Enforce live Vulkan 1.3 Forward+ renderer at runtime (reject --headless / dummy)
	var disp_name: String = DisplayServer.get_name()
	var rd: RenderingDevice = RenderingServer.get_rendering_device()
	var adapter: String = RenderingServer.get_video_adapter_name().strip_edges()
	var vendor: String = RenderingServer.get_video_adapter_vendor().strip_edges()
	var api_ver: String = RenderingServer.get_video_adapter_api_version().strip_edges()
	var drv_name: String = ""
	if RenderingServer.has_method(&"get_current_rendering_driver_name"):
		drv_name = str(RenderingServer.call(&"get_current_rendering_driver_name")).strip_edges()
	var method_name: String = ""
	if RenderingServer.has_method(&"get_current_rendering_method"):
		method_name = str(RenderingServer.call(&"get_current_rendering_method")).strip_edges()

	var drv_low: String = drv_name.to_lower()
	var method_low: String = method_name.to_lower()
	var bad_renderer: bool = (
		disp_name.to_lower() == "headless"
		or rd == null
		or adapter.is_empty()
		or drv_low == "dummy"
		or (not drv_low.is_empty() and drv_low != "vulkan")
		or (not method_low.is_empty() and method_low != "forward_plus")
	)
	if bad_renderer:
		var rd_err: String = (
			"[PIVOT-CAP][ERROR] Live Vulkan Forward+ renderer required "
			+ "(DisplayServer=%s · RD=%s · Driver=%s · Method=%s · Adapter=%s). Do NOT run with --headless."
			% [disp_name, str(rd != null), drv_name, method_name, adapter]
		)
		push_error(rd_err)
		print(rd_err)
		await _exit_showcase(1)
		return

	_abs_output_dir = _resolve_dir_path(_output_dir_arg)
	var mk_err: int = DirAccess.make_dir_recursive_absolute(_abs_output_dir)
	if mk_err != OK:
		var dir_err: String = "[PIVOT-CAP][ERROR] Failed creating output dir '%s' (err=%d)" % [_abs_output_dir, mk_err]
		push_error(dir_err)
		print(dir_err)
		await _exit_showcase(1)
		return

	_configure_runtime_locks()

	_host_node = Node.new()
	_host_node.name = "PivotShowcaseHost"
	root.add_child(_host_node)
	await _step_frames(2)

	await _acquire_1440p_viewport()
	if _capture_vp == null:
		var vp_err: String = "[PIVOT-CAP][ERROR] Unable to initialize 2560x1440 capture viewport"
		push_error(vp_err)
		print(vp_err)
		await _exit_showcase(1)
		return
	_capture_vp.debug_draw = Viewport.DEBUG_DRAW_DISABLED

	print("[PIVOT-CAP] Starting 10-shot showcase capture (shots=%s · preset=%s · warmup=%d · adapter='%s')" % [
		str(_selected_shots),
		_preset,
		_wait_frames,
		adapter,
	])

	var fresh_shots: Array[Dictionary] = []

	# --------------------------------------------------------------------------
	# GROUP A — Isolated TitleScreen.tscn (Shot 01)
	# --------------------------------------------------------------------------
	if _selected_shots.has(1):
		var s01: Dictionary = await _capture_shot_01_title_chapter_select()
		fresh_shots.append(s01)
		_log_shot_result(s01)

	# --------------------------------------------------------------------------
	# GROUP B — CampaignWorld.tscn (Shots 02, 03, 04, 05, 06)
	# --------------------------------------------------------------------------
	var need_campaign: bool = (
		_selected_shots.has(2)
		or _selected_shots.has(3)
		or _selected_shots.has(4)
		or _selected_shots.has(5)
		or _selected_shots.has(6)
	)
	if need_campaign:
		var gs_camp: Node = root.get_node_or_null("GameState")
		var saved_gs_camp: Dictionary = _snapshot_gamestate_unlocks(gs_camp)
		if is_instance_valid(gs_camp):
			if gs_camp.has_method(&"unlock_all_campaign_levels"):
				gs_camp.call(&"unlock_all_campaign_levels", true)
			if gs_camp.has_method(&"set_game_mode"):
				gs_camp.call(&"set_game_mode", &"campaign")

		var cw_res: Resource = ResourceLoader.load(PATH_CAMPAIGN_WORLD) if ResourceLoader.exists(PATH_CAMPAIGN_WORLD) else null
		if not (cw_res is PackedScene):
			for c_num: int in [2, 3, 4, 5, 6]:
				if _selected_shots.has(c_num):
					var fail_c: Dictionary = _make_failed_shot_report(c_num, "Failed loading %s" % PATH_CAMPAIGN_WORLD)
					fresh_shots.append(fail_c)
					_log_shot_result(fail_c)
		else:
			var cw_inst: Node = (cw_res as PackedScene).instantiate()
			var cw: Node3D = cw_inst as Node3D if (is_instance_valid(cw_inst) and cw_inst is Node3D) else null
			if cw == null:
				if is_instance_valid(cw_inst):
					cw_inst.free()
				for c_num2: int in [2, 3, 4, 5, 6]:
					if _selected_shots.has(c_num2):
						var fail_c2: Dictionary = _make_failed_shot_report(c_num2, "CampaignWorld root is not Node3D")
						fresh_shots.append(fail_c2)
						_log_shot_result(fail_c2)
			else:
				cw.set(&"auto_load_initial_stage", false)
				_host_node.add_child(cw)
				await _step_frames(6)
				await _step_physics(2)
				_apply_graphics_preset(_preset)
				await _step_frames(4)
				_sample_world_vram(&"CampaignWorld")

				if _selected_shots.has(2):
					var s02: Dictionary = await _capture_shot_02_cutscene_witt_glass(cw)
					fresh_shots.append(s02)
					_log_shot_result(s02)
				if _selected_shots.has(3):
					var s03: Dictionary = await _capture_shot_03_l01_breadboard_chamber(cw)
					fresh_shots.append(s03)
					_log_shot_result(s03)
				if _selected_shots.has(4):
					var s04: Dictionary = await _capture_shot_04_l03_skybridge_laser(cw)
					fresh_shots.append(s04)
					_log_shot_result(s04)
				if _selected_shots.has(5):
					var s05: Dictionary = await _capture_shot_05_l08_elliott_maestro(cw)
					fresh_shots.append(s05)
					_log_shot_result(s05)
				if _selected_shots.has(6):
					var s06: Dictionary = await _capture_shot_06_l12_bell_tower_finale(cw)
					fresh_shots.append(s06)
					_log_shot_result(s06)

				_sample_world_vram(&"CampaignWorld")
				await _teardown_world_subtree(cw)

		_restore_gamestate_unlocks(gs_camp, saved_gs_camp)

	# --------------------------------------------------------------------------
	# GROUP C — PurdueOneToOneWorld.tscn (Execution Order: Shot 08, Shot 07, Shot 09, Shot 10)
	# --------------------------------------------------------------------------
	var need_purdue: bool = (
		_selected_shots.has(7)
		or _selected_shots.has(8)
		or _selected_shots.has(9)
		or _selected_shots.has(10)
	)
	if need_purdue:
		var gs_ow: Node = root.get_node_or_null("GameState")
		if is_instance_valid(gs_ow):
			if gs_ow.has_method(&"set_game_mode"):
				gs_ow.call(&"set_game_mode", &"sandbox")
			if "is_in_vehicle" in gs_ow:
				gs_ow.set("is_in_vehicle", false)
			if "player_position" in gs_ow:
				gs_ow.set("player_position", Vector3(0.0, 0.3, 42.0))

		var pw_res: Resource = ResourceLoader.load(PATH_PURDUE_1TO1_WORLD) if ResourceLoader.exists(PATH_PURDUE_1TO1_WORLD) else null
		if not (pw_res is PackedScene):
			for p_num: int in [8, 7, 9, 10]:
				if _selected_shots.has(p_num):
					var fail_p: Dictionary = _make_failed_shot_report(p_num, "Failed loading %s" % PATH_PURDUE_1TO1_WORLD)
					fresh_shots.append(fail_p)
					_log_shot_result(fail_p)
		else:
			var pw_inst: Node = (pw_res as PackedScene).instantiate()
			var pw: Node3D = pw_inst as Node3D if (is_instance_valid(pw_inst) and pw_inst is Node3D) else null
			if pw == null:
				if is_instance_valid(pw_inst):
					pw_inst.free()
				for p_num2: int in [8, 7, 9, 10]:
					if _selected_shots.has(p_num2):
						var fail_p2: Dictionary = _make_failed_shot_report(p_num2, "PurdueOneToOneWorld root is not Node3D")
						fresh_shots.append(fail_p2)
						_log_shot_result(fail_p2)
			else:
				_host_node.add_child(pw)
				await _step_frames(10)
				await _step_physics(4)
				_apply_graphics_preset(_preset)
				await _step_frames(4)
				_suppress_purdue_hud_player_and_beacon(pw)
				_sample_world_vram(&"PurdueOneToOneWorld")

				# Outdoor Golden-Hour Sun & 580m OSM Chunk Streaming for Shots 08 & 07
				if _selected_shots.has(8) or _selected_shots.has(7):
					await _configure_purdue_golden_hour_daylight(pw)

				if _selected_shots.has(8):
					var s08: Dictionary = await _capture_shot_08_purdue_osm_vista(pw)
					fresh_shots.append(s08)
					_log_shot_result(s08)

				if _selected_shots.has(7):
					var s07: Dictionary = await _capture_shot_07_ask_witt_console(pw)
					fresh_shots.append(s07)
					_log_shot_result(s07)

				# Walkable Architectural Interiors for Shots 09 & 10
				if _selected_shots.has(9) or _selected_shots.has(10):
					await _configure_purdue_indoor_environment(pw)

				if _selected_shots.has(9):
					var s09: Dictionary = await _capture_shot_09_walc_rotunda(pw)
					fresh_shots.append(s09)
					_log_shot_result(s09)

				if _selected_shots.has(10):
					var s10: Dictionary = await _capture_shot_10_pmu_great_hall(pw)
					fresh_shots.append(s10)
					_log_shot_result(s10)

				_sample_world_vram(&"PurdueOneToOneWorld")
				await _teardown_world_subtree(pw)

	# --------------------------------------------------------------------------
	# Build & Write telemetry.json (merging existing shots/worlds when --only used)
	# --------------------------------------------------------------------------
	var tel_path: String = _abs_output_dir.path_join("telemetry.json")
	var final_telemetry: Dictionary = _build_and_merge_telemetry(
		tel_path,
		fresh_shots,
		adapter,
		vendor,
		api_ver,
		drv_name,
		method_name
	)

	var tf: FileAccess = FileAccess.open(tel_path, FileAccess.WRITE)
	var write_ok: bool = false
	if tf != null:
		tf.store_string(JSON.stringify(final_telemetry, "  "))
		tf.close()
		write_ok = true
		print("[PIVOT-CAP][TELEMETRY] Wrote %s" % tel_path)
	else:
		push_error("[PIVOT-CAP][ERROR] Failed writing telemetry JSON to %s" % tel_path)
		print("[PIVOT-CAP][ERROR] Failed writing telemetry JSON to %s" % tel_path)

	var fresh_all_ok: bool = not fresh_shots.is_empty()
	for fs: Dictionary in fresh_shots:
		if not bool(fs.get("valid", false)):
			fresh_all_ok = false
		if int(fs.get("width", 0)) != TARGET_SIZE.x or int(fs.get("height", 0)) != TARGET_SIZE.y:
			fresh_all_ok = false
		if float(fs.get("magenta_ratio", 0.0)) > 0.0:
			fresh_all_ok = false

	var rtx_ok: bool = adapter.to_lower().contains("3070 ti") if _preset == "RTX_ULTRA" else true
	var full_pass: bool = bool(final_telemetry.get("pass", false))
	var exit_ok: bool = write_ok and rtx_ok and (fresh_all_ok if _only_explicit else full_pass)

	print("[PIVOT-CAP][SUMMARY] shots_captured=%d steady_fps=%.2f min_fps=%.2f peak_vram_mb=%.2f pass=%s" % [
		fresh_shots.size(),
		float(final_telemetry.get("steady_state_fps", 0.0)),
		float(final_telemetry.get("min_shot_fps", 0.0)),
		float(final_telemetry.get("peak_vram_mb", 0.0)),
		str(full_pass),
	])

	await _exit_showcase(0 if exit_ok else 1)


# ==============================================================================
# Shot 01 — Isolated TitleScreen + Docked [L01-L12] Chapter Select Drawer
# ==============================================================================

func _capture_shot_01_title_chapter_select() -> Dictionary:
	var shot_num: int = 1
	var shot_id: String = "01_title_chapter_select_12_levels"
	var filename: String = "01_title_chapter_select_12_levels.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var gs: Node = root.get_node_or_null("GameState")
	var saved_gs: Dictionary = _snapshot_gamestate_unlocks(gs)

	var title_res: Resource = ResourceLoader.load(PATH_TITLE_SCREEN) if ResourceLoader.exists(PATH_TITLE_SCREEN) else null
	if not (title_res is PackedScene):
		return _make_failed_shot_report(shot_num, "Shot 01: Failed loading %s" % PATH_TITLE_SCREEN)

	var title_screen: Node = (title_res as PackedScene).instantiate()
	if title_screen == null:
		return _make_failed_shot_report(shot_num, "Shot 01: Failed instantiating TitleScreen.tscn")

	_host_node.add_child(title_screen)
	await _step_frames(6)

	_apply_graphics_preset(_preset)
	await _step_frames(4)
	if _using_subviewport:
		_sync_ui_layers_to_subviewport([title_screen])
		await _step_frames(2)

	var ui_root: Control = title_screen.get_node_or_null("UILayer/UIRoot") as Control
	if is_instance_valid(ui_root):
		ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui_root.size = TARGET_SIZE_F

	var title_cam: Camera3D = null
	if title_screen.has_method(&"get_camera"):
		var cam_var: Variant = title_screen.call(&"get_camera")
		if is_instance_valid(cam_var) and cam_var is Camera3D:
			title_cam = cam_var as Camera3D
	if title_cam == null:
		title_cam = title_screen.get_node_or_null("Backdrop3D/TitleCamera") as Camera3D
	if is_instance_valid(title_cam):
		_set_active_camera(title_cam)
	else:
		errs.append("Shot 01: Backdrop3D/TitleCamera not found")

	if title_screen.has_method(&"open_chapter_drawer"):
		title_screen.call(&"open_chapter_drawer", true)
	else:
		errs.append("Shot 01: TitleScreen missing open_chapter_drawer()")

	var drawer: Control = null
	if title_screen.has_method(&"get_chapter_select_drawer"):
		var drw_var: Variant = title_screen.call(&"get_chapter_select_drawer")
		if is_instance_valid(drw_var) and drw_var is Control:
			drawer = drw_var as Control

	if is_instance_valid(drawer):
		if drawer.has_method(&"unlock_all_chapters"):
			drawer.call(&"unlock_all_chapters")
		drawer.custom_minimum_size = Vector2(540.0, 996.0)
	else:
		errs.append("Shot 01: ChapterSelectDrawer instance not found")

	if _using_subviewport:
		_sync_ui_layers_to_subviewport([title_screen])
	await _step_frames(4)

	var menu_card: Control = title_screen.get_node_or_null(
		"UILayer/UIRoot/LeftMenuMargin/TitleWorkspaceHBox/LeftColumnAlign/TitleMenuCard"
	) as Control
	var btn_campaign: Button = title_screen.get_node_or_null(
		"UILayer/UIRoot/LeftMenuMargin/TitleWorkspaceHBox/LeftColumnAlign/TitleMenuCard/TitleCardVBox/MenuButtonsVBox/CampaignButton"
	) as Button
	var btn_sandbox: Button = title_screen.get_node_or_null(
		"UILayer/UIRoot/LeftMenuMargin/TitleWorkspaceHBox/LeftColumnAlign/TitleMenuCard/TitleCardVBox/MenuButtonsVBox/FreeRoamButton"
	) as Button

	if not (is_instance_valid(btn_campaign) and btn_campaign.is_visible_in_tree()):
		errs.append("Shot 01: CampaignButton not visible")
	if not (is_instance_valid(btn_sandbox) and btn_sandbox.is_visible_in_tree()):
		errs.append("Shot 01: FreeRoamButton not visible")

	if is_instance_valid(menu_card) and is_instance_valid(drawer):
		var r_card: Rect2 = menu_card.get_global_rect()
		var r_drawer: Rect2 = drawer.get_global_rect()
		if not drawer.is_visible_in_tree():
			errs.append("Shot 01: ChapterSelectDrawer not visible in tree")
		elif r_card.intersects(r_drawer):
			errs.append("Shot 01: TitleMenuCard %s overlaps ChapterSelectDrawer %s" % [str(r_card), str(r_drawer)])
		if drawer.has_method(&"get_chapter_buttons"):
			var btns_var: Variant = drawer.call(&"get_chapter_buttons")
			if btns_var is Dictionary:
				var btns_dict: Dictionary = btns_var as Dictionary
				if btns_dict.size() < 12:
					errs.append("Shot 01: Expected 12 chapter cards, got %d" % btns_dict.size())
				var btn_l01_var: Variant = btns_dict.get("L01")
				var btn_l12_var: Variant = btns_dict.get("L12")
				if (
					is_instance_valid(btn_l01_var)
					and btn_l01_var is Control
					and is_instance_valid(btn_l12_var)
					and btn_l12_var is Control
				):
					var l12_bottom: float = (btn_l12_var as Control).get_global_rect().end.y
					if l12_bottom > float(TARGET_SIZE.y):
						errs.append("Shot 01: L12 card bottom %.1f exceeds 1440px viewport" % l12_bottom)

	var ray_clear_m: float = _measure_camera_ray_clearance(title_cam, Vector3(0.0, 22.0, 0.0), [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"TitleScreen",
		abs_png,
		ray_clear_m,
		errs
	)

	await _teardown_world_subtree(title_screen)
	_restore_gamestate_unlocks(gs, saved_gs)
	return report


# ==============================================================================
# Shot 02 — Awakening Cutscene: 3D Professor Witt Behind BHEE Faraday Glass
# ==============================================================================

func _capture_shot_02_cutscene_witt_glass(cw: Node3D) -> Dictionary:
	var shot_num: int = 2
	var shot_id: String = "02_cutscene_awakening_witt_glass"
	var filename: String = "02_cutscene_awakening_witt_glass.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var stage_var: Variant = cw.call(&"load_campaign_level", &"L01")
	var stage_node: Node3D = stage_var as Node3D if (is_instance_valid(stage_var) and stage_var is Node3D) else null
	await _step_frames(8)
	await _step_physics(4)
	_suppress_campaign_hud_cutscenes_and_player(cw)
	_apply_graphics_preset(_preset)
	await _step_frames(4)

	if stage_node == null and cw.has_method(&"get_active_stage"):
		var st2: Variant = cw.call(&"get_active_stage")
		if is_instance_valid(st2) and st2 is Node3D:
			stage_node = st2 as Node3D

	var booth: Node3D = (
		stage_node.get_node_or_null("GeometryRoot/Lab207_ObservationBooth") as Node3D
		if is_instance_valid(stage_node)
		else null
	)
	var glass_body: CollisionObject3D = (
		booth.get_node_or_null("ObservationSafetyGlass") as CollisionObject3D
		if is_instance_valid(booth)
		else null
	)
	var glass_mesh: MeshInstance3D = (
		booth.get_node_or_null("ObservationSafetyGlass/SlabMesh") as MeshInstance3D
		if is_instance_valid(booth)
		else null
	)
	var witt_npc: Node3D = (
		booth.get_node_or_null("ObserverWitt_witt_lab_207") as Node3D
		if is_instance_valid(booth)
		else null
	)

	if not is_instance_valid(booth):
		errs.append("Shot 02: GeometryRoot/Lab207_ObservationBooth not found in L01")
	if not is_instance_valid(glass_mesh):
		errs.append("Shot 02: ObservationSafetyGlass/SlabMesh not found")
	if not is_instance_valid(witt_npc):
		errs.append("Shot 02: ObserverWitt_witt_lab_207 3D NPC not found")

	var cutscene_dir: Node = cw.get_node_or_null("CutsceneDirector")
	if not is_instance_valid(cutscene_dir):
		return _make_failed_shot_report(shot_num, "Shot 02: CampaignWorld/CutsceneDirector not found")

	var started_var: Variant = cutscene_dir.call(&"play_cutscene", &"cs_01_dead_week_awakening", {"force_replay": true})
	if not bool(started_var):
		errs.append("Shot 02: play_cutscene('cs_01_dead_week_awakening') returned false")

	for _s: int in range(6):
		cutscene_dir.call(&"advance_shot")

	if cw.has_method(&"get_player"):
		var p_after_var: Variant = cw.call(&"get_player")
		if is_instance_valid(p_after_var) and p_after_var is Node3D:
			(p_after_var as Node3D).visible = false

	if int(cutscene_dir.call(&"get_current_shot_index")) != 6:
		errs.append("Shot 02: Expected Beat 6 (SHOT 07 · 12), got %d" % int(cutscene_dir.call(&"get_current_shot_index")))

	cutscene_dir.set_process(false)
	if cutscene_dir.has_method(&"_disable_camera_dof"):
		cutscene_dir.call(&"_disable_camera_dof", false)
	if cutscene_dir.has_method(&"_disable_stage_lights"):
		cutscene_dir.call(&"_disable_stage_lights")

	var stage_root_3d: Node3D = (
		cutscene_dir.call(&"get_stage_root") as Node3D
		if cutscene_dir.has_method(&"get_stage_root")
		else null
	)
	if is_instance_valid(stage_root_3d):
		stage_root_3d.visible = false

	var cam_pos: Vector3 = Vector3(8.15, 4.18, -61.60)
	var cam_target: Vector3 = Vector3(10.72, 4.30, -62.95)
	var cutscene_cam: Camera3D = cutscene_dir.call(&"get_cutscene_camera") as Camera3D
	if is_instance_valid(cutscene_cam):
		cutscene_cam.attributes = null
		cutscene_cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cutscene_cam.fov = 36.0
		cutscene_cam.near = 0.08
		cutscene_cam.far = 350.0
		cutscene_cam.cull_mask = 0x7FFFF
		cutscene_cam.look_at_from_position(cam_pos, cam_target, Vector3.UP)
		_set_active_camera(cutscene_cam)
	else:
		errs.append("Shot 02: CutsceneCamera3D is null")

	var orig_witt_rot: Vector3 = witt_npc.rotation if is_instance_valid(witt_npc) else Vector3.ZERO
	if is_instance_valid(witt_npc):
		if witt_npc.has_method(&"face_world_position_immediate"):
			witt_npc.call(&"face_world_position_immediate", cam_pos)
		witt_npc.look_at(Vector3(cam_pos.x, witt_npc.global_position.y, cam_pos.z), Vector3.UP)
		if witt_npc.has_method(&"_start_talk_gesture"):
			witt_npc.call(&"_start_talk_gesture", 25.0)
		if witt_npc.has_method(&"_update_character_animation"):
			witt_npc.call(&"_update_character_animation", 0.25)
		witt_npc.set_process(false)

	var orig_glass_override: Material = glass_mesh.material_override if is_instance_valid(glass_mesh) else null
	if is_instance_valid(glass_mesh):
		var crisp_glass: StandardMaterial3D = StandardMaterial3D.new()
		crisp_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		crisp_glass.cull_mode = BaseMaterial3D.CULL_BACK
		crisp_glass.albedo_color = Color(0.80, 0.90, 0.96, 0.17)
		crisp_glass.roughness = 0.20
		crisp_glass.metallic = 0.04
		crisp_glass.metallic_specular = 0.24
		glass_mesh.material_override = crisp_glass

	var temp_rig: Node3D = Node3D.new()
	temp_rig.name = "Shot02TempLights"
	if is_instance_valid(stage_node):
		stage_node.add_child(temp_rig)
		var key_fill: OmniLight3D = _add_shadowless_omni(
			temp_rig,
			"Shot02WittPortraitFill",
			Vector3(9.92, 4.72, -62.45),
			Color(1.0, 0.89, 0.72, 1.0),
			1.65,
			5.5,
			1.35
		)
		key_fill.light_specular = 0.0
		key_fill.light_volumetric_fog_energy = 0.04
		var outer_rim: OmniLight3D = _add_shadowless_omni(
			temp_rig,
			"Shot02GlassFrameFill",
			Vector3(8.75, 4.45, -63.85),
			Color(0.58, 0.80, 1.0, 1.0),
			0.85,
			5.8,
			1.40
		)
		outer_rim.light_specular = 0.0
		outer_rim.light_volumetric_fog_energy = 0.04
		var booth_rack_fill: OmniLight3D = _add_shadowless_omni(
			temp_rig,
			"Shot02BoothEquipmentWarm",
			Vector3(11.65, 4.40, -63.10),
			Color(1.0, 0.82, 0.52, 1.0),
			0.78,
			4.5,
			1.35
		)
		booth_rack_fill.light_specular = 0.0
		booth_rack_fill.light_volumetric_fog_energy = 0.0
		_build_shot02_faraday_booth_props(temp_rig)

	var overlay: CanvasLayer = cutscene_dir.call(&"get_overlay") as CanvasLayer
	var orig_act_banner_txt: String = ""
	var has_orig_act_banner: bool = false
	if is_instance_valid(overlay):
		overlay.visible = true
		if _using_subviewport:
			_sync_ui_layers_to_subviewport([cw, overlay])
		_refresh_full_rect_controls_for_1440p(overlay)
		if overlay.has_method(&"set_curtain_alpha"):
			overlay.call(&"set_curtain_alpha", 0.0, true)
		overlay.set("_bar_ratio", 0.11)
		overlay.set("_target_bar_ratio", 0.11)
		overlay.set("_subtitle_alpha", 1.0)
		overlay.set("_target_subtitle_alpha", 1.0)
		overlay.set("_title_alpha", 0.0)
		overlay.set("_target_title_alpha", 0.0)
		if overlay.has_method(&"_apply_layout_state"):
			overlay.call(&"_apply_layout_state")
		var act_lbl_var: Variant = overlay.get("_act_banner_lbl")
		if is_instance_valid(act_lbl_var) and act_lbl_var is Label:
			var act_lbl: Label = act_lbl_var as Label
			orig_act_banner_txt = act_lbl.text
			has_orig_act_banner = true
			act_lbl.text = "ACT I · THE FARADAY CAGE  ·  BHEE 007B LAB ALCOVE"
		overlay.set_process(false)

		var act_txt: String = str(overlay.call(&"get_act_banner_text"))
		var badge_txt: String = str(overlay.call(&"get_comm_badge_text"))
		var spk_txt: String = str(overlay.call(&"get_speaker_text"))
		var sub_txt: String = str(overlay.call(&"get_subtitle_text"))
		if not act_txt.contains("FARADAY CAGE"):
			errs.append("Shot 02: Unexpected Act banner '%s'" % act_txt)
		if badge_txt.to_upper() != "CH 103.5 MHZ":
			errs.append("Shot 02: Expected comm badge 'CH 103.5 MHZ', got '%s'" % badge_txt)
		if not spk_txt.contains("WITT"):
			errs.append("Shot 02: Expected Witt speaker, got '%s'" % spk_txt)
		if sub_txt.length() < 40:
			errs.append("Shot 02: Subtitle text truncated or empty: '%s'" % sub_txt)
	else:
		errs.append("Shot 02: CutsceneOverlay is null")

	await _step_frames(3)
	var exclude_rids: Array[RID] = []
	if is_instance_valid(glass_body) and glass_body.get_rid().is_valid():
		exclude_rids.append(glass_body.get_rid())
	var ray_clear_m: float = _measure_camera_ray_clearance(cutscene_cam, cam_target, exclude_rids)

	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"CampaignWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"CampaignWorld")

	if is_instance_valid(overlay):
		if has_orig_act_banner:
			var act_lbl_restore_var: Variant = overlay.get("_act_banner_lbl")
			if is_instance_valid(act_lbl_restore_var) and act_lbl_restore_var is Label:
				(act_lbl_restore_var as Label).text = orig_act_banner_txt
		overlay.set_process(true)
	if is_instance_valid(stage_root_3d):
		stage_root_3d.visible = true
	if is_instance_valid(cutscene_dir):
		cutscene_dir.set_process(true)
		if cutscene_dir.has_method(&"stop_cutscene"):
			cutscene_dir.call(&"stop_cutscene", true)
	if is_instance_valid(overlay):
		overlay.visible = false
	if is_instance_valid(glass_mesh):
		glass_mesh.material_override = orig_glass_override
	if is_instance_valid(witt_npc):
		witt_npc.set_process(true)
		witt_npc.rotation = orig_witt_rot
	_detach_and_free_node(temp_rig)
	await _step_frames(2)
	return report


func _build_shot02_faraday_booth_props(rig: Node3D) -> void:
	var copper_mat: StandardMaterial3D = StandardMaterial3D.new()
	copper_mat.albedo_color = Color(0.76, 0.48, 0.24, 1.0)
	copper_mat.metallic = 0.88
	copper_mat.roughness = 0.28

	var bronze_trim_mat: StandardMaterial3D = StandardMaterial3D.new()
	bronze_trim_mat.albedo_color = Color(0.62, 0.46, 0.22, 1.0)
	bronze_trim_mat.metallic = 0.82
	bronze_trim_mat.roughness = 0.34

	var dark_chassis_mat: StandardMaterial3D = StandardMaterial3D.new()
	dark_chassis_mat.albedo_color = Color(0.11, 0.13, 0.16, 1.0)
	dark_chassis_mat.metallic = 0.72
	dark_chassis_mat.roughness = 0.42

	var scope_glow_mat: StandardMaterial3D = StandardMaterial3D.new()
	scope_glow_mat.albedo_color = Color(0.18, 0.72, 0.56, 1.0)
	scope_glow_mat.emission_enabled = true
	scope_glow_mat.emission = Color(0.22, 0.88, 0.68, 1.0)
	scope_glow_mat.emission_energy_multiplier = 1.65
	scope_glow_mat.roughness = 0.20

	var amber_led_mat: StandardMaterial3D = StandardMaterial3D.new()
	amber_led_mat.albedo_color = Color(1.0, 0.76, 0.22, 1.0)
	amber_led_mat.emission_enabled = true
	amber_led_mat.emission = Color(1.0, 0.72, 0.16, 1.0)
	amber_led_mat.emission_energy_multiplier = 2.10
	amber_led_mat.roughness = 0.20

	# 1. Copper/bronze Faraday vertical mullions & RF grounding trim at glass plane X = 9.54
	#    (framing Witt cleanly at Z = -61.82 and Z = -63.72 without splitting his face!)
	var mullion_zs: Array[float] = [-60.75, -61.82, -63.72, -64.95]
	for mz: float in mullion_zs:
		_add_temp_box_mesh(rig, "FaradayMullion", Vector3(9.54, 4.66, mz), Vector3(0.042, 2.02, 0.052), copper_mat)
	_add_temp_box_mesh(rig, "FaradayHeaderRail", Vector3(9.54, 5.64, -63.00), Vector3(0.055, 0.06, 5.88), copper_mat)
	_add_temp_box_mesh(rig, "FaradaySillRail", Vector3(9.54, 3.68, -63.00), Vector3(0.055, 0.06, 5.88), copper_mat)
	_add_temp_box_mesh(rig, "FaradayUpperMeshTrim", Vector3(9.54, 5.44, -63.00), Vector3(0.024, 0.018, 5.84), bronze_trim_mat)
	_add_temp_box_mesh(rig, "FaradayLowerMeshTrim", Vector3(9.54, 3.84, -63.00), Vector3(0.024, 0.018, 5.84), bronze_trim_mat)

	# 2. Rear booth ECE 103.5 FM transceiver server rack & oscilloscope bench silhouettes (X ~ 12.18..12.50)
	_add_temp_box_mesh(rig, "BoothServerRackN", Vector3(12.22, 4.02, -64.18), Vector3(0.56, 2.38, 0.88), dark_chassis_mat)
	_add_temp_box_mesh(rig, "BoothRackTrimN", Vector3(11.93, 4.02, -64.18), Vector3(0.03, 2.32, 0.82), bronze_trim_mat)
	_add_temp_box_mesh(rig, "BoothRackAmberDisplay", Vector3(11.91, 4.68, -64.18), Vector3(0.02, 0.22, 0.58), amber_led_mat)
	_add_temp_box_mesh(rig, "BoothRackTelemetryStrip", Vector3(11.91, 4.24, -64.18), Vector3(0.02, 0.10, 0.54), scope_glow_mat)

	_add_temp_box_mesh(rig, "BoothLabBenchS", Vector3(12.16, 3.26, -62.15), Vector3(0.68, 0.92, 1.50), dark_chassis_mat)
	_add_temp_box_mesh(rig, "BoothBenchTopCopper", Vector3(12.15, 3.74, -62.15), Vector3(0.72, 0.05, 1.56), bronze_trim_mat)
	_add_temp_box_mesh(rig, "BoothOscilloscopeBody", Vector3(12.10, 4.00, -62.22), Vector3(0.46, 0.44, 0.58), dark_chassis_mat)
	_add_temp_box_mesh(rig, "BoothOscilloscopeScreen", Vector3(11.86, 4.03, -62.22), Vector3(0.02, 0.26, 0.38), scope_glow_mat)
	_add_temp_box_mesh(rig, "BoothSignalGenBody", Vector3(12.12, 3.94, -61.62), Vector3(0.42, 0.32, 0.44), dark_chassis_mat)
	_add_temp_box_mesh(rig, "BoothSignalGenReadout", Vector3(11.90, 3.98, -61.62), Vector3(0.02, 0.10, 0.28), amber_led_mat)
	_add_temp_box_mesh(rig, "BoothRearCopperBusbar", Vector3(12.48, 4.96, -63.10), Vector3(0.05, 0.08, 4.40), copper_mat)


func _add_temp_box_mesh(
	parent: Node3D,
	mesh_name: String,
	pos: Vector3,
	box_size: Vector3,
	mat: Material
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = mesh_name
	var bm: BoxMesh = BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.position = pos
	parent.add_child(mi)
	return mi


# ==============================================================================
# Shot 03 — L01 Chamber 2 ECE 20001 Faraday Cube 2-Input AND Conduit Chamber
# ==============================================================================

func _capture_shot_03_l01_breadboard_chamber(cw: Node3D) -> Dictionary:
	var shot_num: int = 3
	var shot_id: String = "03_l01_faraday_cube_conduit_chamber"
	var filename: String = "03_l01_faraday_cube_conduit_chamber.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var stage_var: Variant = cw.call(&"load_campaign_level", &"L01")
	var stage: Node3D = stage_var as Node3D if (is_instance_valid(stage_var) and stage_var is Node3D) else null
	await _step_frames(6)
	await _step_physics(4)
	_suppress_campaign_hud_cutscenes_and_player(cw)
	_apply_graphics_preset(_preset)
	await _step_frames(3)

	if not is_instance_valid(stage):
		return _make_failed_shot_report(shot_num, "Shot 03: Failed loading L01 stage")

	# 1. Obtain Cube A (from ceiling dispenser) & Cube B
	var cube_a: Node3D = null
	var disp_var: Variant = stage.get(&"_ch2_dispenser")
	if is_instance_valid(disp_var) and disp_var is Node3D:
		var disp: Node3D = disp_var as Node3D
		if disp.has_method(&"get_active_cube"):
			var ca_var: Variant = disp.call(&"get_active_cube")
			if is_instance_valid(ca_var) and ca_var is Node3D:
				cube_a = ca_var as Node3D
		if cube_a == null and disp.has_method(&"dispense_cube"):
			var spawned_var: Variant = disp.call(&"dispense_cube")
			if is_instance_valid(spawned_var) and spawned_var is Node3D:
				cube_a = spawned_var as Node3D

	var cb_var: Variant = stage.get(&"_ch2_cube_b")
	var cube_b: Node3D = cb_var as Node3D if (is_instance_valid(cb_var) and cb_var is Node3D) else null

	if not is_instance_valid(cube_a) or not is_instance_valid(cube_b):
		errs.append("Shot 03: Missing FaradayCube(s) in Chamber 2")

	# 2. Physically seat BOTH FaradayCubes onto _ch2_pad_west & _ch2_pad_east to fire 2-input AND gate
	_seat_cube_on_pad(cube_a, Vector3(-3.20, 0.51, -36.80), 14.0)
	_seat_cube_on_pad(cube_b, Vector3(3.20, 0.51, -36.80), -18.0)

	# 3. Unlock Chamber 3 hardlight bridge, exit conduit & flush North LevelAirlockElevator along X=0 axis
	var arc_var: Variant = stage.get(&"_ch3_arc_node")
	if is_instance_valid(arc_var) and arc_var is Node3D:
		var arc_node: Node3D = arc_var as Node3D
		arc_node.set(&"latch_permanent", true)
		if arc_node.has_method(&"set_powered"):
			arc_node.call(&"set_powered", true)

	stage.set(&"_stalker_wave_cleared", true)
	if stage.has_method(&"_refresh_ch3_exit_state"):
		stage.call(&"_refresh_ch3_exit_state", true)

	var bridge_var: Variant = stage.get(&"_ch3_hardlight_bridge")
	if is_instance_valid(bridge_var) and bridge_var is Node3D:
		stage.call(&"set_puzzle_target_powered", bridge_var as Node3D, true)

	var airlock_var: Variant = stage.get(&"exit_airlock")
	if is_instance_valid(airlock_var) and airlock_var is Node3D:
		var airlock: Node3D = airlock_var as Node3D
		stage.call(&"set_puzzle_target_powered", airlock, true)
		_snap_airlock_doors_open(airlock)

	await _step_physics(12)

	var door2_var: Variant = stage.get(&"_door_ch2_north")
	if is_instance_valid(door2_var) and door2_var is Node3D:
		var door2: Node3D = door2_var as Node3D
		stage.call(&"set_puzzle_target_powered", door2, true)
		_snap_boiler_door_open(door2)

	var puzzles_var: Variant = stage.call(&"get_puzzles_root") if stage.has_method(&"get_puzzles_root") else null
	if is_instance_valid(puzzles_var) and puzzles_var is Node3D:
		for child: Node in (puzzles_var as Node3D).get_children():
			if is_instance_valid(child) and child.has_method(&"evaluate_logic"):
				child.call(&"evaluate_logic")

	var main_cond_var: Variant = stage.get(&"_ch2_main_conduit")
	var orig_main_cond_wps: PackedVector3Array = PackedVector3Array()
	var has_orig_main_cond_wps: bool = false
	if is_instance_valid(main_cond_var) and main_cond_var is Node3D:
		var main_cond: Node3D = main_cond_var as Node3D
		var cur_wps_var: Variant = main_cond.get("waypoints")
		if cur_wps_var is PackedVector3Array:
			orig_main_cond_wps = (cur_wps_var as PackedVector3Array).duplicate()
			has_orig_main_cond_wps = true
		# Reroute final riser around West door jamb so open doorway sightline at X=0 is 100% unobstructed!
		var jamb_wps: PackedVector3Array = PackedVector3Array([
			Vector3(-3.20, 0.0, -36.80),
			Vector3(0.0, 0.0, -36.80),
			Vector3(0.0, 0.0, -42.88),
			Vector3(-1.68, 0.0, -42.88),
			Vector3(-1.68, 2.25, -42.88),
		])
		main_cond.set("waypoints", jamb_wps)
		if main_cond.has_method(&"rebuild_trace_mesh"):
			main_cond.call(&"rebuild_trace_mesh")
		if main_cond.has_method(&"evaluate_logic"):
			main_cond.call(&"evaluate_logic")
		if main_cond.has_method(&"is_powered") and not bool(main_cond.call(&"is_powered")):
			errs.append("Shot 03: _ch2_main_conduit did not energize to Purdue Gold")

	var rig: Node3D = Node3D.new()
	rig.name = "Shot03StagingRig"
	stage.add_child(rig)
	var s03_spot_w: SpotLight3D = _add_shadowless_spot(rig, "Shot03_KeyWestCube", Vector3(-1.40, 3.85, -31.50), Vector3(-3.20, 0.45, -36.80), Color(1.00, 0.91, 0.74), 2.10, 11.0, 38.0)
	s03_spot_w.light_specular = 0.08
	var s03_spot_e: SpotLight3D = _add_shadowless_spot(rig, "Shot03_KeyEastCube", Vector3(1.40, 3.85, -31.50), Vector3(3.20, 0.45, -36.80), Color(1.00, 0.91, 0.74), 2.10, 11.0, 38.0)
	s03_spot_e.light_specular = 0.08
	var s03_sign_fill: OmniLight3D = _add_shadowless_omni(rig, "Shot03_SignboardFill", Vector3(-2.30, 2.45, -40.80), Color(0.94, 0.96, 1.00), 0.95, 5.8)
	s03_sign_fill.light_specular = 0.08
	var s03_airlock_fill: OmniLight3D = _add_shadowless_omni(rig, "Shot03_AxialAirlockBoost", Vector3(0.00, 1.90, -72.20), Color(1.00, 0.78, 0.28), 2.05, 8.5)
	s03_airlock_fill.light_specular = 0.08

	var cam_pos: Vector3 = Vector3(-1.15, 1.78, -31.50)
	var look_target: Vector3 = Vector3(-0.20, 1.32, -42.50)
	var hero_cam: Camera3D = _create_hero_camera(rig, "Cam_Shot03_BreadboardHero", cam_pos, look_target, 55.0)
	_set_active_camera(hero_cam)

	await _step_frames(3)
	var ray_clear_m: float = _measure_camera_ray_clearance(hero_cam, look_target, [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"CampaignWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"CampaignWorld")

	if has_orig_main_cond_wps and is_instance_valid(main_cond_var) and main_cond_var is Node3D:
		(main_cond_var as Node3D).set("waypoints", orig_main_cond_wps)
	_active_source_camera = null
	_detach_and_free_node(rig)
	await _step_frames(2)
	return report


# ==============================================================================
# Shot 04 — L03 MSEE Glass Skybridge Laser Relay + Prism + Refractor Cube
# ==============================================================================

func _capture_shot_04_l03_skybridge_laser(cw: Node3D) -> Dictionary:
	var shot_num: int = 4
	var shot_id: String = "04_l03_msee_laser_prism_skybridge"
	var filename: String = "04_l03_msee_laser_prism_skybridge.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var stage_var: Variant = cw.call(&"load_campaign_level", &"L03")
	var stage: Node3D = stage_var as Node3D if (is_instance_valid(stage_var) and stage_var is Node3D) else null
	await _step_frames(6)
	await _step_physics(4)
	_suppress_campaign_hud_cutscenes_and_player(cw)
	_apply_graphics_preset(_preset)
	await _step_frames(3)

	if not is_instance_valid(stage):
		return _make_failed_shot_report(shot_num, "Shot 04: Failed loading L03 stage")

	if stage.has_method(&"solve_for_automated_test"):
		stage.call(&"solve_for_automated_test")

	var prism_var: Variant = stage.get(&"_c3_prism")
	if is_instance_valid(prism_var) and prism_var is Node3D:
		var prism: Node3D = prism_var as Node3D
		if prism.has_method(&"get_prism_yaw_degrees") and prism.has_method(&"rotate_prism_degrees"):
			var cur_yaw: float = float(prism.call(&"get_prism_yaw_degrees"))
			var delta_yaw: float = wrapf(0.0 - cur_yaw, -180.0, 180.0)
			if absf(delta_yaw) > 0.001:
				prism.call(&"rotate_prism_degrees", delta_yaw)
		if prism.has_method(&"_sync_jolt_collider_transforms"):
			prism.call(&"_sync_jolt_collider_transforms")
	else:
		errs.append("Shot 04: _c3_prism not found on L03")

	var rig: Node3D = Node3D.new()
	rig.name = "Shot04StagingRig"
	stage.add_child(rig)

	# Temporarily tighten MoonLight shadow cascades on MSEE Skybridge to eliminate floor shadow teeth
	var moon: DirectionalLight3D = cw.get_node_or_null("MoonLight") as DirectionalLight3D
	var has_orig_moon: bool = false
	var orig_moon_max_dist: float = 250.0
	var orig_moon_split_1: float = 0.10
	var orig_moon_blur: float = 1.0
	if is_instance_valid(moon):
		has_orig_moon = true
		orig_moon_max_dist = moon.directional_shadow_max_distance
		orig_moon_split_1 = moon.directional_shadow_split_1
		orig_moon_blur = moon.shadow_blur
		moon.directional_shadow_max_distance = 75.0
		moon.directional_shadow_split_1 = 0.06
		moon.shadow_blur = 1.8

	# Slightly tighten exposure & fog density so the amber optical laser beam gleams with crisp contrast
	var cw_we: WorldEnvironment = cw.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var has_orig_env_s04: bool = false
	var orig_s04_exposure: float = 1.0
	var orig_s04_vfog_density: float = 0.01
	if is_instance_valid(cw_we) and cw_we.environment != null:
		has_orig_env_s04 = true
		orig_s04_exposure = cw_we.environment.tonemap_exposure
		orig_s04_vfog_density = cw_we.environment.volumetric_fog_density
		cw_we.environment.tonemap_exposure = 0.94
		if cw_we.environment.volumetric_fog_enabled:
			cw_we.environment.volumetric_fog_density = minf(orig_s04_vfog_density, 0.0045)

	# Stage inline optical plinth + _c2_refractor_cube along active beam X = 0, Z = -76.50 (Y_beam = 1.05m)
	var plinth_dark_mat: StandardMaterial3D = StandardMaterial3D.new()
	plinth_dark_mat.albedo_color = Color(0.12, 0.14, 0.17, 1.0)
	plinth_dark_mat.metallic = 0.78
	plinth_dark_mat.roughness = 0.34
	var plinth_bronze_mat: StandardMaterial3D = StandardMaterial3D.new()
	plinth_bronze_mat.albedo_color = Color(0.76, 0.56, 0.24, 1.0)
	plinth_bronze_mat.metallic = 0.85
	plinth_bronze_mat.roughness = 0.28

	var inline_plinth_base: MeshInstance3D = _add_temp_box_mesh(
		rig, "InlineRefractorPlinthBase", Vector3(0.0, 0.33, -76.50), Vector3(0.84, 0.66, 0.84), plinth_dark_mat
	)
	var inline_plinth_collar: MeshInstance3D = _add_temp_box_mesh(
		rig, "InlineRefractorPlinthCollar", Vector3(0.0, 0.675, -76.50), Vector3(0.90, 0.035, 0.90), plinth_bronze_mat
	)

	var refr_var: Variant = stage.get(&"_c2_refractor_cube")
	var refr_cube: Node3D = refr_var as Node3D if (is_instance_valid(refr_var) and refr_var is Node3D) else null
	if is_instance_valid(refr_cube):
		var inline_xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.05, -76.50))
		refr_cube.global_transform = inline_xform
		if refr_cube.has_method(&"set_pad_energized"):
			refr_cube.call(&"set_pad_energized", true)
		if refr_cube is RigidBody3D:
			var rb: RigidBody3D = refr_cube as RigidBody3D
			rb.freeze = true
			var rid: RID = rb.get_rid()
			if rid.is_valid():
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, inline_xform)

	await _step_physics(4)

	var em_var: Variant = stage.get(&"_c3_emitter")
	var emitter: Node3D = em_var as Node3D if (is_instance_valid(em_var) and em_var is Node3D) else null
	var rec_var: Variant = stage.get(&"_c3_receiver")
	var receiver: Node3D = rec_var as Node3D if (is_instance_valid(rec_var) and rec_var is Node3D) else null

	if is_instance_valid(receiver):
		receiver.set("_has_unconsumed_laser_hit", false)
	if is_instance_valid(emitter):
		emitter.set_physics_process(true)
		if emitter.has_method(&"set_powered"):
			emitter.call(&"set_powered", true)
		if emitter.has_method(&"trace_beams_step"):
			emitter.call(&"trace_beams_step", 1.0 / 60.0)
	else:
		errs.append("Shot 04: _c3_emitter not found on L03")

	# Verify inline refractor forwarded ray cleanly into _c3_receiver; fallback beside optical bench if blocked
	var inline_hit_ok: bool = (
		is_instance_valid(receiver) and bool(receiver.get("_has_unconsumed_laser_hit"))
	)
	if not inline_hit_ok and is_instance_valid(refr_cube):
		inline_plinth_base.visible = false
		inline_plinth_collar.visible = false
		var bench_xform: Transform3D = Transform3D(
			Basis(Vector3.UP, deg_to_rad(28.0)),
			Vector3(-0.85, 0.52, -71.40)
		)
		refr_cube.global_transform = bench_xform
		if refr_cube is RigidBody3D:
			var rb_fb: RigidBody3D = refr_cube as RigidBody3D
			var rid_fb: RID = rb_fb.get_rid()
			if rid_fb.is_valid():
				PhysicsServer3D.body_set_state(rid_fb, PhysicsServer3D.BODY_STATE_TRANSFORM, bench_xform)
		await _step_physics(2)
		if is_instance_valid(emitter) and emitter.has_method(&"trace_beams_step"):
			emitter.call(&"trace_beams_step", 1.0 / 60.0)

	if is_instance_valid(receiver) and receiver.has_method(&"force_instant_charge"):
		receiver.call(&"force_instant_charge")

	var cond_var: Variant = stage.get(&"_c3_conduit")
	if is_instance_valid(cond_var) and cond_var is Node3D:
		var cond: Node3D = cond_var as Node3D
		if cond.has_method(&"evaluate_logic"):
			cond.call(&"evaluate_logic")

	var airlock_var: Variant = stage.get(&"exit_airlock")
	if is_instance_valid(airlock_var) and airlock_var is Node3D:
		_snap_airlock_doors_open(airlock_var as Node3D)

	await _step_physics(2)

	var s04_spot: SpotLight3D = _add_shadowless_spot(rig, "Shot04_PrismKeySpot", Vector3(1.65, 3.45, -67.20), Vector3(-0.40, 0.95, -70.00), Color(1.00, 0.88, 0.62), 2.15, 9.5, 40.0)
	s04_spot.light_specular = 0.0
	s04_spot.light_volumetric_fog_energy = 0.0
	var s04_rim: OmniLight3D = _add_shadowless_omni(rig, "Shot04_EmitterRim", Vector3(-1.80, 2.20, -68.40), Color(0.72, 0.86, 1.00), 1.05, 7.0)
	s04_rim.light_specular = 0.0
	s04_rim.light_volumetric_fog_energy = 0.0
	var s04_mid: OmniLight3D = _add_shadowless_omni(rig, "Shot04_MidBridgeGlow", Vector3(1.35, 2.40, -76.50), Color(1.00, 0.86, 0.62), 1.25, 10.5)
	s04_mid.light_specular = 0.0
	s04_mid.light_volumetric_fog_energy = 0.0

	var cam_pos: Vector3 = Vector3(2.25, 2.05, -65.60)
	var look_target: Vector3 = Vector3(-2.10, 1.35, -78.50)
	var hero_cam: Camera3D = _create_hero_camera(rig, "Cam_Shot04_SkybridgeOptics", cam_pos, look_target, 72.0)
	_set_active_camera(hero_cam)

	await _step_frames(3)
	var ray_clear_m: float = _measure_camera_ray_clearance(hero_cam, look_target, [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"CampaignWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"CampaignWorld")

	if has_orig_moon and is_instance_valid(moon):
		moon.directional_shadow_max_distance = orig_moon_max_dist
		moon.directional_shadow_split_1 = orig_moon_split_1
		moon.shadow_blur = orig_moon_blur
	if has_orig_env_s04 and is_instance_valid(cw_we) and cw_we.environment != null:
		cw_we.environment.tonemap_exposure = orig_s04_exposure
		cw_we.environment.volumetric_fog_density = orig_s04_vfog_density
	_active_source_camera = null
	_detach_and_free_node(rig)
	await _step_frames(2)
	return report


# ==============================================================================
# Shot 05 — L08 Elliott Hall of Music Auditorium & MAESTRO-VI Mid-Boss
# ==============================================================================

func _capture_shot_05_l08_elliott_maestro(cw: Node3D) -> Dictionary:
	var shot_num: int = 5
	var shot_id: String = "05_l08_elliott_auditorium_midboss"
	var filename: String = "05_l08_elliott_auditorium_midboss.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var stage_var: Variant = cw.call(&"load_campaign_level", &"L08")
	var stage: Node3D = stage_var as Node3D if (is_instance_valid(stage_var) and stage_var is Node3D) else null
	await _step_frames(6)
	await _step_physics(4)
	_suppress_campaign_hud_cutscenes_and_player(cw)
	_apply_graphics_preset(_preset)
	await _step_frames(3)

	if not is_instance_valid(stage):
		return _make_failed_shot_report(shot_num, "Shot 05: Failed loading L08 stage")

	if stage.has_method(&"_start_maestro_phase_1"):
		stage.call(&"_start_maestro_phase_1")

	for prism_prop: StringName in [&"_west_laser_prism", &"_east_laser_prism"]:
		var p_var: Variant = stage.get(prism_prop)
		if is_instance_valid(p_var) and p_var is Node3D:
			var prism: Node3D = p_var as Node3D
			if prism.has_method(&"get_prism_yaw_degrees") and prism.has_method(&"rotate_prism_degrees"):
				var cur_yaw: float = float(prism.call(&"get_prism_yaw_degrees"))
				var delta_deg: float = wrapf(0.0 - cur_yaw, -180.0, 180.0)
				if absf(delta_deg) > 0.001:
					prism.call(&"rotate_prism_degrees", delta_deg)
			if prism.has_method(&"_sync_jolt_collider_transforms"):
				prism.call(&"_sync_jolt_collider_transforms")

	await _step_physics(4)

	for em_prop: StringName in [&"_west_laser_emitter", &"_east_laser_emitter"]:
		var em_var: Variant = stage.get(em_prop)
		if is_instance_valid(em_var) and em_var is Node3D:
			var em: Node3D = em_var as Node3D
			if em.has_method(&"set_powered"):
				em.call(&"set_powered", true)
			if em.has_method(&"trace_beams_step"):
				em.call(&"trace_beams_step", 1.0 / 60.0)

	for rec_prop: StringName in [&"_west_laser_receiver", &"_east_laser_receiver"]:
		var rec_var: Variant = stage.get(rec_prop)
		if is_instance_valid(rec_var) and rec_var is Node3D:
			var rec: Node3D = rec_var as Node3D
			if rec.has_method(&"force_instant_charge"):
				rec.call(&"force_instant_charge")

	var spot_cond_var: Variant = stage.get(&"_spotlight_conduit")
	if is_instance_valid(spot_cond_var) and spot_cond_var is Node3D:
		var spot_cond: Node3D = spot_cond_var as Node3D
		if spot_cond.has_method(&"evaluate_logic"):
			spot_cond.call(&"evaluate_logic")

	if stage.has_method(&"_start_maestro_phase_2"):
		stage.call(&"_start_maestro_phase_2")

	if stage.has_method(&"_set_stage_lifts_progress"):
		stage.call(&"_set_stage_lifts_progress", 1.0)

	# Phase 2 has shattered the Phase 1 shield — hide _harmonic_shield_mesh so MAESTRO-VI's
	# brass/steel pipe-organ ranks & overdrive core pop without milky cyan washout!
	var shield_var: Variant = stage.get(&"_harmonic_shield_mesh")
	if is_instance_valid(shield_var) and shield_var is MeshInstance3D:
		(shield_var as MeshInstance3D).visible = false

	stage.set(&"_shockwave_timer", 6.86)
	if stage.has_method(&"_step_phase_2_shockwaves"):
		stage.call(&"_step_phase_2_shockwaves", 0.01)

	stage.set_process(false)
	var enemies_var: Variant = stage.call(&"get_enemies_root") if stage.has_method(&"get_enemies_root") else null
	var drone_positions: Array[Vector3] = []
	if is_instance_valid(enemies_var) and enemies_var is Node3D:
		for child: Node in (enemies_var as Node3D).get_children():
			if is_instance_valid(child) and child is Node3D:
				var ec: Node3D = child as Node3D
				ec.set_physics_process(false)
				ec.set_process(false)
				if ec.global_position.y > 2.2 and ec.global_position.z > -93.5:
					drone_positions.append(ec.global_position)

	# Re-enforce HUD suppression after phase transitions
	_suppress_campaign_hud_cutscenes_and_player(cw)

	# Lower indoor volumetric fog density so stage brass, couplings & seating read with crisp contrast
	var cw_we: WorldEnvironment = cw.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var has_orig_env_s05: bool = false
	var orig_s05_vfog_density: float = 0.01
	if is_instance_valid(cw_we) and cw_we.environment != null:
		has_orig_env_s05 = true
		orig_s05_vfog_density = cw_we.environment.volumetric_fog_density
		if cw_we.environment.volumetric_fog_enabled:
			cw_we.environment.volumetric_fog_density = 0.0018

	var rig: Node3D = Node3D.new()
	rig.name = "Shot05StagingRig"
	stage.add_child(rig)
	var s05_pipes_down_w: SpotLight3D = _add_shadowless_spot(
		rig, "Shot05_OrganPipesDownSpotW", Vector3(-5.40, 10.60, -89.50), Vector3(-2.10, 5.40, -96.80), Color(1.00, 0.80, 0.36), 3.60, 18.0, 38.0
	)
	s05_pipes_down_w.light_volumetric_fog_energy = 0.0
	s05_pipes_down_w.light_specular = 0.22
	var s05_pipes_down_e: SpotLight3D = _add_shadowless_spot(
		rig, "Shot05_OrganPipesDownSpotE", Vector3(5.40, 10.60, -89.50), Vector3(2.10, 5.40, -96.80), Color(1.00, 0.56, 0.24), 3.30, 18.0, 38.0
	)
	s05_pipes_down_e.light_volumetric_fog_energy = 0.0
	s05_pipes_down_e.light_specular = 0.22
	var s05_stage_deck: OmniLight3D = _add_shadowless_omni(
		rig, "Shot05_StageCouplingsWarm", Vector3(0.00, 4.20, -89.80), Color(1.00, 0.82, 0.44), 1.65, 13.0
	)
	s05_stage_deck.light_volumetric_fog_energy = 0.0
	s05_stage_deck.light_specular = 0.16
	var s05_seating: SpotLight3D = _add_shadowless_spot(
		rig, "Shot05_VelvetSeatingRake", Vector3(0.00, 9.20, -64.00), Vector3(0.00, 0.60, -73.50), Color(1.00, 0.86, 0.66), 2.55, 24.0, 54.0
	)
	s05_seating.light_volumetric_fog_energy = 0.0
	s05_seating.light_specular = 0.10
	var s05_balc_w: OmniLight3D = _add_shadowless_omni(
		rig, "Shot05_WestBalconyWarm", Vector3(-12.80, 5.40, -76.00), Color(1.00, 0.84, 0.62), 1.45, 14.0
	)
	s05_balc_w.light_volumetric_fog_energy = 0.0
	s05_balc_w.light_specular = 0.10
	var s05_balc_e: OmniLight3D = _add_shadowless_omni(
		rig, "Shot05_EastBalconyWarm", Vector3(12.80, 5.40, -76.00), Color(1.00, 0.84, 0.62), 1.45, 14.0
	)
	s05_balc_e.light_volumetric_fog_energy = 0.0
	s05_balc_e.light_specular = 0.10

	# Subtle rim lights on hovering Valkyrie drones so their silhouettes show crisp metallic edges
	for d_idx: int in range(drone_positions.size()):
		var dpos: Vector3 = drone_positions[d_idx]
		var drim: OmniLight3D = _add_shadowless_omni(
			rig,
			"Shot05_ValkyrieRim_%d" % d_idx,
			dpos + Vector3(0.0, 0.95, 1.55),
			Color(0.68, 0.88, 1.00),
			1.65,
			6.0
		)
		drim.light_volumetric_fog_energy = 0.0
		drim.light_specular = 0.25

	var cam_pos: Vector3 = Vector3(-3.60, 3.25, -66.80)
	var look_target: Vector3 = Vector3(0.20, 4.25, -93.00)
	var hero_cam: Camera3D = _create_hero_camera(rig, "Cam_Shot05_ElliottMaestroHero", cam_pos, look_target, 62.0)
	_set_active_camera(hero_cam)

	await _step_frames(3)
	var ray_clear_m: float = _measure_camera_ray_clearance(hero_cam, look_target, [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"CampaignWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"CampaignWorld")

	if has_orig_env_s05 and is_instance_valid(cw_we) and cw_we.environment != null:
		cw_we.environment.volumetric_fog_density = orig_s05_vfog_density
	_active_source_camera = null
	_detach_and_free_node(rig)
	await _step_frames(2)
	return report


# ==============================================================================
# Shot 06 — L12 Purdue Bell Tower Plaza & PETE-OMEGA Singularity Finale
# ==============================================================================

func _capture_shot_06_l12_bell_tower_finale(cw: Node3D) -> Dictionary:
	var shot_num: int = 6
	var shot_id: String = "06_l12_bell_tower_pete_omega_finale"
	var filename: String = "06_l12_bell_tower_pete_omega_finale.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var stage_var: Variant = cw.call(&"load_campaign_level", &"L12")
	var stage: Node3D = stage_var as Node3D if (is_instance_valid(stage_var) and stage_var is Node3D) else null
	await _step_frames(6)
	await _step_physics(4)
	_suppress_campaign_hud_cutscenes_and_player(cw)
	_apply_graphics_preset(_preset)
	await _step_frames(3)

	if not is_instance_valid(stage):
		return _make_failed_shot_report(shot_num, "Shot 06: Failed loading L12 stage")

	var w_prism_var: Variant = stage.get(&"_west_laser_prism")
	if is_instance_valid(w_prism_var) and w_prism_var is Node3D:
		var wp: Node3D = w_prism_var as Node3D
		if wp.has_method(&"get_prism_yaw_degrees") and wp.has_method(&"rotate_prism_degrees"):
			var dy: float = wrapf(-90.0 - float(wp.call(&"get_prism_yaw_degrees")), -180.0, 180.0)
			if absf(dy) > 0.001:
				wp.call(&"rotate_prism_degrees", dy)
		if wp.has_method(&"_sync_jolt_collider_transforms"):
			wp.call(&"_sync_jolt_collider_transforms")

	var e_prism_var: Variant = stage.get(&"_east_laser_prism")
	if is_instance_valid(e_prism_var) and e_prism_var is Node3D:
		var ep: Node3D = e_prism_var as Node3D
		if ep.has_method(&"get_prism_yaw_degrees") and ep.has_method(&"rotate_prism_degrees"):
			var dy_e: float = wrapf(90.0 - float(ep.call(&"get_prism_yaw_degrees")), -180.0, 180.0)
			if absf(dy_e) > 0.001:
				ep.call(&"rotate_prism_degrees", dy_e)
		if ep.has_method(&"_sync_jolt_collider_transforms"):
			ep.call(&"_sync_jolt_collider_transforms")

	await _step_physics(4)

	for em_prop: StringName in [&"_west_laser_emitter", &"_east_laser_emitter"]:
		var em_var: Variant = stage.get(em_prop)
		if is_instance_valid(em_var) and em_var is Node3D:
			var em: Node3D = em_var as Node3D
			if em.has_method(&"set_powered"):
				em.call(&"set_powered", true)
			if em.has_method(&"trace_beams_step"):
				em.call(&"trace_beams_step", 1.0 / 60.0)

	for rec_prop: StringName in [&"_west_laser_receiver", &"_east_laser_receiver"]:
		var rec_var: Variant = stage.get(rec_prop)
		if is_instance_valid(rec_var) and rec_var is Node3D:
			var rec: Node3D = rec_var as Node3D
			if rec.has_method(&"force_instant_charge"):
				rec.call(&"force_instant_charge")

	var puzzles_var: Variant = stage.call(&"get_puzzles_root") if stage.has_method(&"get_puzzles_root") else null
	if is_instance_valid(puzzles_var) and puzzles_var is Node3D:
		for child: Node in (puzzles_var as Node3D).get_children():
			if not (is_instance_valid(child) and child is Node3D):
				continue
			if child.has_method(&"evaluate_logic"):
				child.call(&"evaluate_logic")
			if child.has_method(&"is_powered") and not bool(child.call(&"is_powered")):
				child.set_physics_process(false)
				child.set(&"_is_powered", true)
				if child.has_method(&"_apply_trace_material_state"):
					child.call(&"_apply_trace_material_state")

	# Hide detached volumetric searchlight cones (both procedural Socket_VolumetricBeam and GLB CrownBeamAnchor)
	# so they never slice edge-on as a vertical pink sky stripe, while keeping Panopticon Eye & belfry glow active!
	var beam_sock_var: Variant = stage.get(&"_volumetric_beam_socket")
	if is_instance_valid(beam_sock_var) and beam_sock_var is Node3D:
		var beam_sock: Node3D = beam_sock_var as Node3D
		beam_sock.rotation_degrees = Vector3(0.0, -58.0, 0.0)
		beam_sock.visible = false
	var crown_beam_node: Node = stage.find_child("CrownBeamAnchor", true, false)
	if is_instance_valid(crown_beam_node) and crown_beam_node is Node3D:
		(crown_beam_node as Node3D).visible = false
	var crown_hero_node: Node = stage.find_child("TowerCrownHeroVisual", true, false)
	if is_instance_valid(crown_hero_node):
		var crown_stack: Array[Node] = [crown_hero_node]
		while not crown_stack.is_empty():
			var ccur: Node = crown_stack.pop_back()
			if not is_instance_valid(ccur):
				continue
			if ccur is MeshInstance3D:
				var cmi: MeshInstance3D = ccur as MeshInstance3D
				if cmi.mesh != null and cmi.mesh.get_aabb().get_longest_axis_size() > 18.0:
					cmi.visible = false
			for cch: Node in ccur.get_children():
				crown_stack.append(cch)

	var eye_lt_var: Variant = stage.get(&"_panopticon_eye_light")
	if is_instance_valid(eye_lt_var) and eye_lt_var is OmniLight3D:
		(eye_lt_var as OmniLight3D).light_energy = 4.4

	# Tone down or hide any unshaded flat baby-blue debug orb (ReceptorOrbMesh) in the arena
	var orb_matches: Array[Node] = stage.find_children("ReceptorOrbMesh", "MeshInstance3D", true, false)
	for orb_n: Node in orb_matches:
		if is_instance_valid(orb_n) and orb_n is MeshInstance3D:
			(orb_n as MeshInstance3D).visible = false

	# Trigger & freeze all 4 LN2 cryo-steam geyser plumes at peak expansion (_plume_timer = 1.15)
	# with softened translucent mist material (alpha ~ 0.22)
	var soft_plume_mat: StandardMaterial3D = StandardMaterial3D.new()
	soft_plume_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soft_plume_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	soft_plume_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	soft_plume_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	soft_plume_mat.albedo_color = Color(0.72, 0.94, 1.0, 0.22)

	var valves_var: Variant = stage.get(&"_ln2_valves")
	if valves_var is Array:
		for v_item: Variant in (valves_var as Array):
			if is_instance_valid(v_item) and v_item is Node3D:
				var valve: Node3D = v_item as Node3D
				if valve.has_method(&"trigger_ln2_vent"):
					valve.call(&"trigger_ln2_vent")
				valve.set(&"_plume_timer", 1.15)
				if valve.has_method(&"_update_plume_vfx"):
					valve.call(&"_update_plume_vfx")
				var pvfx_var: Variant = valve.get("_plume_vfx")
				if is_instance_valid(pvfx_var) and pvfx_var is MeshInstance3D:
					(pvfx_var as MeshInstance3D).material_override = soft_plume_mat
				valve.set_process(false)
				valve.set_physics_process(false)

	var vault_door_var: Variant = stage.get(&"_sub_tower_vault_door")
	if is_instance_valid(vault_door_var) and vault_door_var is Node3D:
		stage.call(&"set_puzzle_target_powered", vault_door_var as Node3D, true)
		_snap_boiler_door_open(vault_door_var as Node3D)

	var ring_var: Variant = stage.get(&"_carillon_ring_mesh")
	if is_instance_valid(ring_var) and ring_var is MeshInstance3D:
		var ring_mi: MeshInstance3D = ring_var as MeshInstance3D
		ring_mi.visible = true
		ring_mi.scale = Vector3(21.0, 1.0, 21.0)
	var ring_mat_var: Variant = stage.get(&"_carillon_ring_mat")
	if is_instance_valid(ring_mat_var) and ring_mat_var is StandardMaterial3D:
		(ring_mat_var as StandardMaterial3D).albedo_color = Color(1.0, 0.58, 0.18, 0.62)

	var rig: Node3D = Node3D.new()
	rig.name = "Shot06StagingRig"
	stage.add_child(rig)

	# Pose PETE-OMEGA in Phase 3 Thermal Overdrive at (4.20, 0.08, 19.50) with dark Boiler-Black/Old-Gold PBR armor!
	var pete_var: Variant = stage.get(&"_pete_omega")
	var pete_eye_orig: Vector3 = Vector3(3.85, 3.45, 19.85)
	var laser_end: Vector3 = Vector3(-6.20, 0.22, 20.80)
	if is_instance_valid(pete_var) and pete_var is Node3D:
		var pete: Node3D = pete_var as Node3D
		pete.set_physics_process(false)
		pete.set_process(false)

		# CRITICAL: Clear tether-sever hit-flash overlay, LN2 brittle-freeze & EMP overload burst spheres!
		if pete.has_method(&"_clear_hit_flash"):
			pete.call(&"_clear_hit_flash")
		if pete.has_method(&"clear_brittle_frozen"):
			pete.call(&"clear_brittle_frozen")
		pete.set("emp_stun_timer", 0.0)
		if "_emp_overload_timer" in pete:
			pete.set("_emp_overload_timer", 0.0)
		var pete_mesh_stack: Array[Node] = [pete]
		while not pete_mesh_stack.is_empty():
			var pnode: Node = pete_mesh_stack.pop_back()
			if not is_instance_valid(pnode):
				continue
			if pnode is MeshInstance3D:
				var pmi: MeshInstance3D = pnode as MeshInstance3D
				pmi.material_overlay = null
				if String(pmi.name).begins_with("BurstSphere_"):
					pmi.visible = false
			for pch: Node in pnode.get_children():
				pete_mesh_stack.append(pch)

		var pete_pos: Vector3 = Vector3(4.20, 0.08, 19.50)
		pete.global_position = pete_pos
		pete.look_at(Vector3(-10.50, 0.08, 23.50), Vector3.UP)
		if pete is CharacterBody3D:
			var prid: RID = (pete as CharacterBody3D).get_rid()
			if prid.is_valid():
				PhysicsServer3D.body_set_state(prid, PhysicsServer3D.BODY_STATE_TRANSFORM, pete.global_transform)

		pete.set(&"hp", 1050.0)
		pete.set(&"shield", 0.0)
		pete.set(&"current_phase", 3)
		pete.set(&"attack_state", 1)
		if pete.has_method(&"_tick_procedural_animation"):
			pete.call(&"_tick_procedural_animation", 0.5)
		if pete.has_method(&"_update_visual_emissives"):
			pete.call(&"_update_visual_emissives", 0.05)
		if "_emissive_entries" in pete:
			var em_entries_var: Variant = pete.get("_emissive_entries")
			if em_entries_var is Array:
				for em_item_var: Variant in (em_entries_var as Array):
					if em_item_var is Dictionary:
						var em_dict: Dictionary = em_item_var as Dictionary
						var role_var: Variant = em_dict.get("role", &"")
						var mat_var: Variant = em_dict.get("material", null)
						if is_instance_valid(mat_var) and mat_var is StandardMaterial3D:
							var pmat: StandardMaterial3D = mat_var as StandardMaterial3D
							var role_sn: StringName = (role_var as StringName) if (role_var is StringName) else &""
							if role_sn == &"generic":
								pmat.emission_enabled = false
								pmat.emission_energy_multiplier = 0.0
							else:
								pmat.emission_energy_multiplier = minf(pmat.emission_energy_multiplier, 3.8)
		if pete.has_method(&"_spawn_shockwave_vfx"):
			pete.call(&"_spawn_shockwave_vfx", pete_pos + Vector3(0.0, 0.12, 0.0), Color(1.0, 0.36, 0.10, 1.0), 3.6, 8.5, 1.0)
		for _p: int in range(2):
			if pete.has_method(&"_spawn_overdrive_steam_puff"):
				pete.call(&"_spawn_overdrive_steam_puff")
		if pete.has_method(&"_get_eye_laser_origin"):
			var raw_orig_var: Variant = pete.call(&"_get_eye_laser_origin")
			if raw_orig_var is Vector3:
				var cand_orig: Vector3 = raw_orig_var as Vector3
				if cand_orig.is_finite() and cand_orig.y >= pete_pos.y + 2.2 and cand_orig.distance_to(pete_pos) <= 4.8:
					pete_eye_orig = cand_orig
		if pete.has_method(&"_hide_eye_laser_beam"):
			pete.call(&"_hide_eye_laser_beam")
		# Add coaxial hero crimson plasma core + outer halo + ground scorch glow sweeping visibly across the wet plaza!
		_stage_shot06_hero_eye_laser(rig, pete_eye_orig, laser_end)
		# Localized reactor & visor accent lights on PETE-OMEGA
		var pete_reactor_lt: OmniLight3D = _add_shadowless_omni(
			rig, "Shot06_PeteReactorGlow", pete_pos + Vector3(-0.45, 2.25, 0.45), Color(1.00, 0.38, 0.08), 1.85, 4.6
		)
		pete_reactor_lt.light_volumetric_fog_energy = 0.0
		var pete_visor_lt: OmniLight3D = _add_shadowless_omni(
			rig, "Shot06_PeteVisorGlow", pete_eye_orig + Vector3(-0.20, 0.08, 0.20), Color(1.00, 0.22, 0.06), 1.45, 3.4
		)
		pete_visor_lt.light_volumetric_fog_energy = 0.0
	else:
		errs.append("Shot 06: _pete_omega boss node not found on L12")

	stage.set_process(false)
	_suppress_campaign_hud_cutscenes_and_player(cw)

	var s06_key: SpotLight3D = _add_shadowless_spot(
		rig, "Shot06_PeteKeySpot", Vector3(-4.80, 7.60, 29.50), Vector3(4.20, 2.35, 19.50), Color(1.00, 0.85, 0.60), 1.85, 24.0, 42.0
	)
	s06_key.light_volumetric_fog_energy = 0.0
	s06_key.light_specular = 0.28
	var s06_rim: OmniLight3D = _add_shadowless_omni(
		rig, "Shot06_PeteCryoRim", Vector3(9.20, 3.90, 17.00), Color(0.34, 0.88, 1.00), 1.65, 14.0
	)
	s06_rim.light_volumetric_fog_energy = 0.0
	s06_rim.light_specular = 0.28
	var s06_tower: SpotLight3D = _add_shadowless_spot(
		rig, "Shot06_TowerShaftGoldGrazing", Vector3(-6.00, 4.00, 18.00), Vector3(0.00, 32.00, 0.00), Color(1.00, 0.78, 0.30), 3.20, 52.0, 38.0
	)
	s06_tower.light_volumetric_fog_energy = 0.0
	var s06_plume: OmniLight3D = _add_shadowless_omni(
		rig, "Shot06_CryoPlumeGlowSW", Vector3(-19.00, 2.80, 23.50), Color(0.24, 0.90, 1.00), 1.45, 11.0
	)
	s06_plume.light_volumetric_fog_energy = 0.0

	var cam_pos: Vector3 = Vector3(-11.20, 3.85, 36.80)
	var look_target: Vector3 = Vector3(-0.20, 22.20, 0.00)
	var hero_cam: Camera3D = _create_hero_camera(rig, "Cam_Shot06_BellTowerPeteFinale", cam_pos, look_target, 70.0)
	_set_active_camera(hero_cam)

	await _step_frames(3)
	var ray_clear_m: float = _measure_camera_ray_clearance(hero_cam, look_target, [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"CampaignWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"CampaignWorld")

	_active_source_camera = null
	_detach_and_free_node(rig)
	await _step_frames(2)
	return report


func _stage_shot06_hero_eye_laser(rig: Node3D, origin: Vector3, end_pos: Vector3) -> void:
	var seg_vec: Vector3 = end_pos - origin
	var seg_len: float = seg_vec.length()
	if seg_len < 0.25:
		return
	var dir: Vector3 = seg_vec / seg_len
	var mid: Vector3 = origin + dir * (seg_len * 0.5)
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis: Vector3 = up_ref.cross(dir).normalized()
	var z_axis: Vector3 = x_axis.cross(dir).normalized()
	var cyl_basis: Basis = Basis(x_axis, dir, z_axis).orthonormalized()

	var core_cyl: CylinderMesh = CylinderMesh.new()
	core_cyl.top_radius = 0.065
	core_cyl.bottom_radius = 0.085
	core_cyl.height = seg_len
	core_cyl.radial_segments = 12
	var core_mat: StandardMaterial3D = StandardMaterial3D.new()
	core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	core_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	core_mat.albedo_color = Color(1.0, 0.44, 0.14, 0.94)
	var core_mi: MeshInstance3D = MeshInstance3D.new()
	core_mi.name = "Shot06_EyeLaserHeroCore"
	core_mi.mesh = core_cyl
	core_mi.material_override = core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.global_transform = Transform3D(cyl_basis, mid)
	rig.add_child(core_mi)
	core_mi.global_transform = Transform3D(cyl_basis, mid)

	var halo_cyl: CylinderMesh = CylinderMesh.new()
	halo_cyl.top_radius = 0.18
	halo_cyl.bottom_radius = 0.24
	halo_cyl.height = seg_len
	halo_cyl.radial_segments = 12
	var halo_mat: StandardMaterial3D = StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo_mat.albedo_color = Color(1.0, 0.16, 0.05, 0.42)
	var halo_mi: MeshInstance3D = MeshInstance3D.new()
	halo_mi.name = "Shot06_EyeLaserHeroHalo"
	halo_mi.mesh = halo_cyl
	halo_mi.material_override = halo_mat
	halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(halo_mi)
	halo_mi.global_transform = Transform3D(cyl_basis, mid)

	var scorch_lt: OmniLight3D = _add_shadowless_omni(
		rig, "Shot06_EyeLaserPlazaScorch", end_pos + Vector3(0.0, 0.18, 0.0), Color(1.0, 0.24, 0.06), 2.40, 4.8
	)
	scorch_lt.light_volumetric_fog_energy = 0.0


# ==============================================================================
# Shot 08 — 1:1 OpenStreetMap Purdue Campus Golden-Hour Elevated Vista
# ==============================================================================

func _capture_shot_08_purdue_osm_vista(pw: Node3D) -> Dictionary:
	var shot_num: int = 8
	var shot_id: String = "08_osm_1to1_purdue_campus_vista"
	var filename: String = "08_osm_1to1_purdue_campus_vista.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	_suppress_purdue_hud_player_and_beacon(pw)

	var rig: Node3D = Node3D.new()
	rig.name = "Shot08VistaRig"
	pw.add_child(rig)

	var cam_pos: Vector3 = Vector3(21.5, 19.5, 102.0)
	var look_target: Vector3 = Vector3(14.0, 10.2, -6.0)
	var vista_cam: Camera3D = _create_hero_camera(rig, "Cam_Shot08_OsmCampusVista", cam_pos, look_target, 56.0)
	vista_cam.near = 0.25
	vista_cam.far = 1200.0
	_set_active_camera(vista_cam)

	_flush_purdue_chunk_streamer(pw, vista_cam, 580.0, errs, "Shot 08")

	# Nudge TurboGator_HelloWalk 4.5m East into the sunlit plaza across from wayfinding kiosk!
	var gator_node: Node3D = pw.get_node_or_null("VehiclesRoot/TurboGator_HelloWalk") as Node3D
	if gator_node == null:
		gator_node = pw.find_child("TurboGator_HelloWalk", true, false) as Node3D
	var has_orig_gator: bool = false
	var orig_gator_xform: Transform3D = Transform3D.IDENTITY
	var orig_gator_phys_proc: bool = true
	if is_instance_valid(gator_node):
		has_orig_gator = true
		orig_gator_xform = gator_node.global_transform
		orig_gator_phys_proc = gator_node.is_physics_processing()
		gator_node.set_physics_process(false)
		var sunlit_gator_xform: Transform3D = Transform3D(orig_gator_xform.basis, Vector3(14.2, 0.48, 63.5))
		gator_node.global_transform = sunlit_gator_xform
		if gator_node is CollisionObject3D:
			var grid: RID = (gator_node as CollisionObject3D).get_rid()
			if grid.is_valid():
				PhysicsServer3D.body_set_state(grid, PhysicsServer3D.BODY_STATE_TRANSFORM, sunlit_gator_xform)

	var kiosk_lbl_state: Array[Dictionary] = _enhance_foreground_wayfinding_labels(pw, cam_pos, 78.0)
	await _rebake_purdue_reflection_probes(pw)
	await _step_frames(24)

	var ray_clear_m: float = _measure_camera_ray_clearance(vista_cam, look_target, [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"PurdueOneToOneWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"PurdueOneToOneWorld")

	if has_orig_gator and is_instance_valid(gator_node):
		gator_node.global_transform = orig_gator_xform
		if gator_node is CollisionObject3D:
			var grid_restore: RID = (gator_node as CollisionObject3D).get_rid()
			if grid_restore.is_valid():
				PhysicsServer3D.body_set_state(grid_restore, PhysicsServer3D.BODY_STATE_TRANSFORM, orig_gator_xform)
		gator_node.set_physics_process(orig_gator_phys_proc)
	_restore_foreground_wayfinding_labels(kiosk_lbl_state)
	_active_source_camera = null
	_detach_and_free_node(rig)
	await _step_frames(2)
	return report


# ==============================================================================
# Shot 07 — [K] Ask Professor Witt Generative Console Over Sunlit Purdue Campus
# ==============================================================================

func _capture_shot_07_ask_witt_console(pw: Node3D) -> Dictionary:
	var shot_num: int = 7
	var shot_id: String = "07_ask_witt_generative_console"
	var filename: String = "07_ask_witt_generative_console.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	_suppress_purdue_hud_player_and_beacon(pw)

	var rig: Node3D = Node3D.new()
	rig.name = "Shot07WittConsoleRig"
	pw.add_child(rig)

	# Frame full 51m Bell Tower clock + belfry + spire in upper-left sky without top-cropping,
	# and sunlit WALC Indiana Limestone West Colonnade in right margin!
	var cam_pos: Vector3 = Vector3(13.5, 3.2, 52.5)
	var look_target: Vector3 = Vector3(20.5, 18.2, 0.0)
	var bg_cam: Camera3D = _create_hero_camera(rig, "Cam_Shot07_SunlitCampusBackdrop", cam_pos, look_target, 62.0)
	bg_cam.far = 1000.0
	_set_active_camera(bg_cam)

	# Anchor player at outdoor Centennial Plaza so Witt's telemetry sector matches outdoor backdrop
	if pw.has_method(&"get_player"):
		var pl_var: Variant = pw.call(&"get_player")
		if is_instance_valid(pl_var) and pl_var is Node3D:
			(pl_var as Node3D).global_position = Vector3(13.5, 0.25, 52.5)

	# Temporarily hide ProfessorWitt_MemorialMall so his legs don't poke out beneath the modal card border
	var witt_mall_npc: Node3D = pw.get_node_or_null("InteractablesRoot/MentorNPCs/ProfessorWitt_MemorialMall") as Node3D
	if witt_mall_npc == null:
		witt_mall_npc = pw.find_child("ProfessorWitt_MemorialMall", true, false) as Node3D
	var has_orig_witt_mall_vis: bool = false
	var orig_witt_mall_vis: bool = true
	if is_instance_valid(witt_mall_npc):
		has_orig_witt_mall_vis = true
		orig_witt_mall_vis = witt_mall_npc.visible
		witt_mall_npc.visible = false

	_flush_purdue_chunk_streamer(pw, bg_cam, 520.0, errs, "Shot 07")
	await _step_frames(6)

	var eb: Node = root.get_node_or_null("EventBus")
	if is_instance_valid(eb) and eb.has_signal(&"advisor_dismissed"):
		eb.emit_signal(&"advisor_dismissed")

	var advisor: Node = root.get_node_or_null("ProfessorWittAdvisor")
	if not is_instance_valid(advisor):
		_detach_and_free_node(rig)
		return _make_failed_shot_report(shot_num, "Shot 07: ProfessorWittAdvisor autoload not found")

	var modal: CanvasLayer = null
	if advisor.has_method(&"get_ask_console_modal"):
		var m_var: Variant = advisor.call(&"get_ask_console_modal")
		if is_instance_valid(m_var) and m_var is CanvasLayer:
			modal = m_var as CanvasLayer
	if modal == null:
		modal = advisor.get_node_or_null("AskWittConsoleModal") as CanvasLayer
	if not is_instance_valid(modal):
		_detach_and_free_node(rig)
		return _make_failed_shot_report(shot_num, "Shot 07: AskWittConsoleModal CanvasLayer not found")

	if modal.has_method(&"clear_conversation_log"):
		modal.call(&"clear_conversation_log")
	modal.set("_welcome_seeded", false)

	modal.call(&"open_console")
	if _using_subviewport:
		_sync_ui_layers_to_subviewport([advisor, modal, pw])

	# Enforce exact 2560x1440 container bounds so CenterContainer centers the 1040x640 card at (760, 400)
	_refresh_full_rect_controls_for_1440p(modal)
	var root_ctrl_var: Variant = modal.get("_root_control")
	if is_instance_valid(root_ctrl_var) and root_ctrl_var is Control:
		var root_ctrl: Control = root_ctrl_var as Control
		root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root_ctrl.size = TARGET_SIZE_F
	var scrim_var: Variant = modal.get("_scrim")
	var orig_scrim_col: Color = Color(0.02, 0.03, 0.05, 0.72)
	var has_orig_scrim: bool = false
	if is_instance_valid(scrim_var) and scrim_var is ColorRect:
		var scrim_rect: ColorRect = scrim_var as ColorRect
		scrim_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim_rect.size = TARGET_SIZE_F
		orig_scrim_col = scrim_rect.color
		has_orig_scrim = true
		scrim_rect.color = Color(orig_scrim_col.r, orig_scrim_col.g, orig_scrim_col.b, 0.24)
	var center_var: Variant = modal.get("_center_wrap")
	if is_instance_valid(center_var) and center_var is Control:
		var center_ctrl: Control = center_var as Control
		center_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		center_ctrl.size = TARGET_SIZE_F
	var card_var: Variant = modal.get("_console_card")
	if is_instance_valid(card_var) and card_var is Control:
		(card_var as Control).custom_minimum_size = Vector2(1040.0, 640.0)
	var prect_var: Variant = modal.get("_portrait_rect")
	if is_instance_valid(prect_var) and prect_var is Control:
		(prect_var as Control).custom_minimum_size = Vector2(210.0, 280.0)

	await _step_frames(2)

	# Seed indoor-only Slot A stems into WittGenerativeDialogue's tabu ring so the opening sentence
	# matches our outdoor Centennial Mall / Bell Tower backdrop with zero indoor contradiction!
	var gen_dlg_var: Variant = advisor.get("_gen_dialogue")
	if is_instance_valid(gen_dlg_var) and gen_dlg_var is Node:
		var gen_dlg: Node = gen_dlg_var as Node
		if gen_dlg.has_method(&"reset_session"):
			gen_dlg.call(&"reset_session", true)
		if gen_dlg.has_method(&"poll_telemetry_now"):
			gen_dlg.call(&"poll_telemetry_now")
		if gen_dlg.has_method(&"_record_tabu_turn"):
			for indoor_slot_a: int in [1, 2, 16, 27, 28, 30]:
				gen_dlg.call(&"_record_tabu_turn", indoor_slot_a, -1, -1, -1, 0, &"")

	var prompt_str: String = "How do the Faraday cubes block AURELIUS?"
	var qa_var: Variant = modal.call(&"submit_free_text", prompt_str)
	var qa_res: Dictionary = (qa_var as Dictionary) if (qa_var is Dictionary) else {}
	var reply_txt: String = str(qa_res.get("text", "")).strip_edges()
	if reply_txt.length() < 40:
		errs.append("Shot 07: Generative reply unexpectedly short (%d chars): '%s'" % [reply_txt.length(), reply_txt])

	await _step_frames(3)
	if modal.has_method(&"_scroll_log_to_bottom"):
		modal.call(&"_scroll_log_to_bottom")
	await _step_frames(2)

	_per_frame_pin_hook = func() -> void:
		if is_instance_valid(advisor):
			var cur_cue: Variant = advisor.get("_active_cue_id")
			if not (cur_cue is StringName) or (cur_cue as StringName) == &"":
				advisor.set("_active_cue_id", &"witt_stem_cube")
			advisor.set("_active_remaining_sec", 30.0)

	var verify_on_capture_frame: Callable = func(check_errs: Array[String]) -> void:
		if not is_instance_valid(modal) or not bool(modal.call(&"is_open")):
			check_errs.append("Shot 07: AskWittConsoleModal is not open on capture frame")
			return

		var portrait_rect: TextureRect = modal.call(&"get_portrait_texture_rect") as TextureRect
		if not (is_instance_valid(portrait_rect) and portrait_rect.is_visible_in_tree()):
			check_errs.append("Shot 07: WittPortraitTextureRect not visible in tree")
		elif portrait_rect.texture == null or portrait_rect.texture.get_width() < 64:
			check_errs.append("Shot 07: WittPortraitTextureRect texture is null or invalid")
		elif portrait_rect.size.x < 160.0 or portrait_rect.size.y < 210.0:
			check_errs.append("Shot 07: WittPortraitTextureRect size too small: %s" % str(portrait_rect.size))

		var q_btns_var: Variant = modal.call(&"get_quick_ask_buttons")
		if not (q_btns_var is Array) or (q_btns_var as Array).size() != 4:
			check_errs.append("Shot 07: Expected 4 quick-ask buttons")
		else:
			for qb_idx: int in range(4):
				var qb_var: Variant = (q_btns_var as Array)[qb_idx]
				if not (is_instance_valid(qb_var) and qb_var is Button and (qb_var as Button).is_visible_in_tree()):
					check_errs.append("Shot 07: Quick-ask button [%d] not visible" % (qb_idx + 1))

		var entries_var: Variant = modal.call(&"get_conversation_entries")
		var found_prompt: bool = false
		var found_reply: bool = false
		if entries_var is Array:
			for ent_var: Variant in (entries_var as Array):
				if ent_var is Dictionary:
					var ent: Dictionary = ent_var as Dictionary
					var role_sn: StringName = StringName(str(ent.get("role", "")))
					var body_s: String = str(ent.get("text", ""))
					if role_sn == &"user" and body_s == prompt_str:
						found_prompt = true
					elif role_sn == &"witt" and body_s == reply_txt and body_s.length() >= 40:
						found_reply = true
		if not found_prompt:
			check_errs.append("Shot 07: Exact prompt '%s' not found in conversation entries" % prompt_str)
		if not found_reply:
			check_errs.append("Shot 07: Full generative Witt response not found in conversation entries")

		var tx_lbl_var: Variant = modal.get("_tx_state_lbl")
		if is_instance_valid(tx_lbl_var) and tx_lbl_var is Label:
			if (tx_lbl_var as Label).text != "LIVE TX":
				check_errs.append("Shot 07: Expected TxStateLabel 'LIVE TX', got '%s'" % (tx_lbl_var as Label).text)

		var bars_var: Variant = modal.get("_waveform_bars")
		var max_bar_h: float = 0.0
		var active_bar_count: int = 0
		if bars_var is Array:
			for b_var: Variant in (bars_var as Array):
				if is_instance_valid(b_var) and b_var is ColorRect:
					var bh: float = maxf((b_var as ColorRect).size.y, (b_var as ColorRect).custom_minimum_size.y)
					if bh > max_bar_h:
						max_bar_h = bh
					if bh > 4.5:
						active_bar_count += 1
		if max_bar_h < 8.0 or active_bar_count < 6:
			check_errs.append(
				"Shot 07: Waveform visualizer idle on capture frame (max_bar_h=%.2f · active_bars=%d)"
				% [max_bar_h, active_bar_count]
			)

	var ray_clear_m: float = _measure_camera_ray_clearance(bg_cam, look_target, [])
	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"PurdueOneToOneWorld",
		abs_png,
		ray_clear_m,
		errs,
		verify_on_capture_frame
	)
	_sample_world_vram(&"PurdueOneToOneWorld")

	_per_frame_pin_hook = Callable()
	if has_orig_witt_mall_vis and is_instance_valid(witt_mall_npc):
		witt_mall_npc.visible = orig_witt_mall_vis
	if has_orig_scrim and is_instance_valid(scrim_var) and scrim_var is ColorRect:
		(scrim_var as ColorRect).color = orig_scrim_col
	if is_instance_valid(modal) and modal.has_method(&"close_console"):
		modal.call(&"close_console")
	if is_instance_valid(advisor) and advisor.has_method(&"stop_speaking"):
		advisor.call(&"stop_speaking")
	_active_source_camera = null
	_detach_and_free_node(rig)
	await _step_frames(2)
	return report


# ==============================================================================
# Shot 09 — Walkable Interior: Wilmeth Active Learning Center (WALC) Rotunda
# ==============================================================================

func _capture_shot_09_walc_rotunda(pw: Node3D) -> Dictionary:
	var shot_num: int = 9
	var shot_id: String = "09_walkable_interior_walc_rotunda"
	var filename: String = "09_walkable_interior_walc_rotunda.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var fill_specs: Array[Dictionary] = [
		{
			"name": "Fill_WALC_RotundaLowerWarm",
			"local_pos": Vector3(-2.00, 5.20, 4.50),
			"color": Color(1.00, 0.91, 0.76),
			"energy": 1.90,
			"range": 26.0,
			"attenuation": 1.12,
			"specular": 0.18,
		},
		{
			"name": "Fill_WALC_StairAndMezzWarm",
			"local_pos": Vector3(4.50, 8.20, -8.50),
			"color": Color(1.00, 0.89, 0.72),
			"energy": 2.15,
			"range": 28.0,
			"attenuation": 1.08,
			"specular": 0.18,
		},
		{
			"name": "Fill_WALC_OculusCofferedWarm",
			"local_pos": Vector3(0.00, 15.80, -1.50),
			"color": Color(1.00, 0.95, 0.84),
			"energy": 2.05,
			"range": 26.0,
			"attenuation": 1.10,
			"specular": 0.18,
		},
		{
			"name": "Fill_WALC_2F_ReadingRoom",
			"local_pos": Vector3(0.00, 7.80, -16.50),
			"color": Color(1.00, 0.90, 0.74),
			"energy": 2.10,
			"range": 22.0,
			"attenuation": 1.10,
			"specular": 0.15,
		},
		{
			"name": "Fill_WALC_SkylightShaft",
			"local_pos": Vector3(0.00, 18.00, 0.00),
			"color": Color(0.95, 0.96, 1.00),
			"energy": 2.00,
			"range": 28.0,
			"attenuation": 1.08,
			"specular": 0.15,
		},
	]

	var cam_holder: Node3D = Node3D.new()
	cam_holder.name = "Shot09WalcCamHolder"
	pw.add_child(cam_holder)
	var cam: Camera3D = Camera3D.new()
	cam.name = "Cam_Shot09_WalcRotunda"
	cam.cull_mask = 0x7FFFF
	cam_holder.add_child(cam)

	var state: Dictionary = await _stage_walkable_interior_shot(
		pw,
		&"walc",
		Vector3(45.3218, 0.25, 2.8400),
		Vector3(0.35, 2.35, 11.20),
		Vector3(0.15, 7.60, -6.00),
		72.0,
		fill_specs,
		cam,
		errs,
		"Shot 09"
	)
	_set_active_camera(cam)
	await _step_frames(10)

	var look_world: Vector3 = state.get("world_look", Vector3(68.8755, 9.60, -2.2283)) as Vector3
	var excl_rids: Array[RID] = []
	var excl_var: Variant = state.get("excluded_rids", [])
	if excl_var is Array:
		excl_rids.assign(excl_var as Array)
	var ray_clear_m: float = _measure_camera_ray_clearance(cam, look_world, excl_rids)

	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"PurdueOneToOneWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"PurdueOneToOneWorld")

	_active_source_camera = null
	_restore_walkable_interior_shot(pw, state)
	_detach_and_free_node(cam_holder)
	await _step_frames(3)
	return report


# ==============================================================================
# Shot 10 — Walkable Interior: 1924 Purdue Memorial Union (PMU) Great Hall
# ==============================================================================

func _capture_shot_10_pmu_great_hall(pw: Node3D) -> Dictionary:
	var shot_num: int = 10
	var shot_id: String = "10_walkable_interior_pmu_great_hall"
	var filename: String = "10_walkable_interior_pmu_great_hall.png"
	var abs_png: String = _abs_output_dir.path_join(filename)
	var errs: Array[String] = []
	_per_frame_pin_hook = Callable()

	var fill_specs: Array[Dictionary] = [
		{
			"name": "Fill_PMU_ScaleModelDirect",
			"local_pos": Vector3(-0.30, 2.55, 4.60),
			"color": Color(1.00, 0.93, 0.80),
			"energy": 1.95,
			"range": 6.5,
			"attenuation": 1.15,
			"specular": 0.03,
		},
		{
			"name": "Fill_PMU_NaveSouthArchesWarm",
			"local_pos": Vector3(0.00, 8.85, 4.50),
			"color": Color(1.00, 0.89, 0.72),
			"energy": 2.15,
			"range": 26.0,
			"attenuation": 1.10,
			"specular": 0.18,
		},
		{
			"name": "Fill_PMU_NaveMidArchesWarm",
			"local_pos": Vector3(0.00, 8.85, -1.50),
			"color": Color(1.00, 0.88, 0.70),
			"energy": 2.15,
			"range": 26.0,
			"attenuation": 1.10,
			"specular": 0.18,
		},
		{
			"name": "Fill_PMU_NorthSanctuaryWarm",
			"local_pos": Vector3(0.00, 8.85, -12.50),
			"color": Color(1.00, 0.87, 0.68),
			"energy": 2.15,
			"range": 26.0,
			"attenuation": 1.10,
			"specular": 0.18,
		},
		{
			"name": "Fill_PMU_NorthVestibuleWash",
			"local_pos": Vector3(0.00, 2.50, -17.80),
			"color": Color(1.00, 0.88, 0.70),
			"energy": 1.35,
			"range": 8.0,
			"attenuation": 1.15,
			"specular": 0.10,
		},
	]

	var cam_holder: Node3D = Node3D.new()
	cam_holder.name = "Shot10PmuCamHolder"
	pw.add_child(cam_holder)
	var cam: Camera3D = Camera3D.new()
	cam.name = "Cam_Shot10_PmuGreatHall"
	cam.cull_mask = 0x7FFFF
	cam_holder.add_child(cam)

	var state: Dictionary = await _stage_walkable_interior_shot(
		pw,
		&"pmu",
		Vector3(270.4300, 0.25, 295.5834),
		Vector3(-1.45, 2.78, 7.60),
		Vector3(0.18, 3.10, -5.40),
		72.0,
		fill_specs,
		cam,
		errs,
		"Shot 10"
	)
	var pmu_rig_var: Variant = state.get("spawned_root", null)
	if is_instance_valid(pmu_rig_var) and pmu_rig_var is Node3D:
		var vest_panel: MeshInstance3D = MeshInstance3D.new()
		vest_panel.name = "NorthVestibuleWalnutBackdrop"
		var vest_box: BoxMesh = BoxMesh.new()
		vest_box.size = Vector3(5.2, 4.4, 0.25)
		vest_panel.mesh = vest_box
		var vest_mat: StandardMaterial3D = StandardMaterial3D.new()
		vest_mat.albedo_color = Color(0.16, 0.11, 0.08, 1.0)
		vest_mat.roughness = 0.72
		vest_panel.material_override = vest_mat
		vest_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vest_panel.position = Vector3(0.0, 2.1, -19.65)
		(pmu_rig_var as Node3D).add_child(vest_panel)

	# Temporarily soften non-emissive vitrine glass reflection/opacity so all 5 miniature Purdue landmarks gleam!
	var mounted_pmu_var: Variant = state.get("mounted_interior", null)
	var glass_overrides: Array[Dictionary] = []
	if is_instance_valid(mounted_pmu_var) and mounted_pmu_var is Node3D:
		glass_overrides = _soften_non_emissive_interior_glass(mounted_pmu_var as Node3D)
	state["glass_overrides"] = glass_overrides
	_set_active_camera(cam)
	await _step_frames(10)

	var look_world: Vector3 = state.get("world_look", Vector3(270.3739, 4.15, 270.5585)) as Vector3
	var excl_rids: Array[RID] = []
	var excl_var: Variant = state.get("excluded_rids", [])
	if excl_var is Array:
		excl_rids.assign(excl_var as Array)
	var ray_clear_m: float = _measure_camera_ray_clearance(cam, look_world, excl_rids)

	var report: Dictionary = await _warmup_sample_and_capture_png(
		shot_num,
		shot_id,
		filename,
		"PurdueOneToOneWorld",
		abs_png,
		ray_clear_m,
		errs
	)
	_sample_world_vram(&"PurdueOneToOneWorld")

	_active_source_camera = null
	_restore_walkable_interior_shot(pw, state)
	_detach_and_free_node(cam_holder)
	await _step_frames(3)
	return report


# ==============================================================================
# PurdueOneToOneWorld Daylight, Chunk Streaming & Walkable Interior Helpers
# ==============================================================================

func _suppress_purdue_hud_player_and_beacon(pw: Node3D) -> void:
	if not is_instance_valid(pw):
		return

	if pw.has_method(&"get_player"):
		var p_var: Variant = pw.call(&"get_player")
		if is_instance_valid(p_var) and p_var is Node3D:
			var player: Node3D = p_var as Node3D
			player.visible = false
			player.set_process(false)
			player.set_physics_process(false)
			player.set_process_input(false)
			player.set_process_unhandled_input(false)

	if pw.has_method(&"get_hud"):
		var hud_var: Variant = pw.call(&"get_hud")
		if is_instance_valid(hud_var) and hud_var is Node:
			var hud: Node = hud_var as Node
			if hud.has_method(&"set_full_map"):
				hud.call(&"set_full_map", false)
			if hud.has_method(&"set_cutscene_mode"):
				hud.call(&"set_cutscene_mode", true)
			if hud is CanvasLayer:
				(hud as CanvasLayer).visible = false

	if pw.has_method(&"get_waypoint_beacon"):
		var wb_var: Variant = pw.call(&"get_waypoint_beacon")
		if is_instance_valid(wb_var) and wb_var is Node3D:
			var wb: Node3D = wb_var as Node3D
			if wb.has_method(&"set_suppressed"):
				wb.call(&"set_suppressed", true)
			wb.visible = false


func _configure_purdue_golden_hour_daylight(pw: Node3D) -> void:
	if not is_instance_valid(pw):
		return

	if pw.has_method(&"get_weather_controller"):
		var wc_var: Variant = pw.call(&"get_weather_controller")
		if is_instance_valid(wc_var) and wc_var is Node3D:
			var wc: Node3D = wc_var as Node3D
			wc.set("auto_cycle_enabled", false)
			wc.set("auto_weather_cycle_enabled", false)
			if wc.has_method(&"set_weather"):
				wc.call(&"set_weather", &"clear_night", 0.0)
			if wc.has_method(&"set_time_of_day"):
				wc.call(&"set_time_of_day", 15.8)
			wc.set_process(false)

	if ProjectSettings.has_setting("shader_globals/global_rain_wetness"):
		RenderingServer.global_shader_parameter_set(&"global_rain_wetness", 0.0)

	if pw.has_method(&"get_panopticon_controller"):
		var pano_var: Variant = pw.call(&"get_panopticon_controller")
		if is_instance_valid(pano_var) and pano_var is Node3D:
			var pano: Node3D = pano_var as Node3D
			pano.visible = false
			pano.set_physics_process(false)

	var gpm: Node = root.get_node_or_null("GraphicsPresetManager")
	if is_instance_valid(gpm):
		var lens_layer: CanvasLayer = gpm.get_node_or_null("FilmicLensOverlay") as CanvasLayer
		if is_instance_valid(lens_layer):
			lens_layer.visible = false

	if pw.has_method(&"get_directional_light"):
		var sun_var: Variant = pw.call(&"get_directional_light")
		if is_instance_valid(sun_var) and sun_var is DirectionalLight3D:
			var sun: DirectionalLight3D = sun_var as DirectionalLight3D
			sun.visible = true
			sun.rotation_degrees = Vector3(-36.0, -42.0, 0.0)
			sun.light_color = Color(1.0, 0.91, 0.78, 1.0)
			sun.light_energy = 1.65
			sun.light_angular_distance = 0.55
			sun.light_volumetric_fog_energy = 0.15
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_blend_splits = true
			sun.directional_shadow_max_distance = 320.0
			sun.directional_shadow_split_1 = 0.08
			sun.directional_shadow_split_2 = 0.22
			sun.directional_shadow_split_3 = 0.50
			sun.shadow_bias = 0.04
			sun.shadow_normal_bias = 1.25
			sun.shadow_blur = 1.10

	var rim: DirectionalLight3D = pw.get_node_or_null("CityHorizonRim") as DirectionalLight3D
	if is_instance_valid(rim):
		rim.visible = true
		rim.rotation_degrees = Vector3(-22.0, 138.0, 0.0)
		rim.light_color = Color(0.78, 0.86, 0.98, 1.0)
		rim.light_energy = 0.28
		rim.light_volumetric_fog_energy = 0.0
		rim.shadow_enabled = false

	if pw.has_method(&"get_world_environment"):
		var we_var: Variant = pw.call(&"get_world_environment")
		if is_instance_valid(we_var) and we_var is WorldEnvironment:
			var we: WorldEnvironment = we_var as WorldEnvironment
			if we.environment != null:
				var env: Environment = we.environment
				var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
				sky_mat.sky_top_color = Color(0.18, 0.42, 0.78, 1.0)
				sky_mat.sky_horizon_color = Color(0.76, 0.82, 0.89, 1.0)
				sky_mat.sky_curve = 0.11
				sky_mat.sky_energy_multiplier = 1.15
				sky_mat.ground_bottom_color = Color(0.18, 0.17, 0.15, 1.0)
				sky_mat.ground_horizon_color = Color(0.58, 0.56, 0.52, 1.0)
				sky_mat.ground_curve = 0.06
				sky_mat.sun_angle_max = 22.0
				sky_mat.sun_curve = 0.14
				sky_mat.use_debanding = true

				var day_sky: Sky = Sky.new()
				day_sky.sky_material = sky_mat
				day_sky.process_mode = Sky.PROCESS_MODE_REALTIME
				day_sky.radiance_size = Sky.RADIANCE_SIZE_256
				env.background_mode = Environment.BG_SKY
				env.sky = day_sky

				env.adjustment_color_correction = null
				env.adjustment_enabled = true
				env.adjustment_brightness = 1.00
				env.adjustment_contrast = 1.05
				env.adjustment_saturation = 1.06

				env.tonemap_mode = Environment.TONE_MAPPER_AGX
				env.tonemap_exposure = 1.02
				env.tonemap_white = 8.5
				env.tonemap_agx_white = 8.5
				env.tonemap_agx_contrast = 1.16

				env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
				env.ambient_light_color = Color(0.62, 0.72, 0.88, 1.0)
				env.ambient_light_sky_contribution = 0.85
				env.ambient_light_energy = 0.68
				if env.sdfgi_enabled:
					env.sdfgi_energy = 1.05
					env.sdfgi_read_sky_light = true

				env.volumetric_fog_enabled = false
				env.fog_enabled = true
				env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
				env.fog_density = 0.00028
				env.fog_light_color = Color(0.78, 0.84, 0.92, 1.0)
				env.fog_light_energy = 0.95
				env.fog_sun_scatter = 0.12
				env.fog_aerial_perspective = 0.18
				env.fog_sky_affect = 0.15

	await _rebake_purdue_reflection_probes(pw)


func _configure_purdue_indoor_environment(pw: Node3D) -> void:
	if not is_instance_valid(pw):
		return

	var gpm: Node = root.get_node_or_null("GraphicsPresetManager")
	if is_instance_valid(gpm):
		var lens_layer: CanvasLayer = gpm.get_node_or_null("FilmicLensOverlay") as CanvasLayer
		if is_instance_valid(lens_layer):
			lens_layer.visible = false

	if pw.has_method(&"get_world_environment"):
		var we_var: Variant = pw.call(&"get_world_environment")
		if is_instance_valid(we_var) and we_var is WorldEnvironment:
			var we: WorldEnvironment = we_var as WorldEnvironment
			if we.environment != null:
				var env: Environment = we.environment
				var indoor_sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
				indoor_sky_mat.sky_top_color = Color(0.84, 0.90, 0.98, 1.0)
				indoor_sky_mat.sky_horizon_color = Color(0.92, 0.94, 0.97, 1.0)
				indoor_sky_mat.ground_bottom_color = Color(0.42, 0.39, 0.35, 1.0)
				indoor_sky_mat.ground_horizon_color = Color(0.68, 0.64, 0.58, 1.0)
				indoor_sky_mat.sky_energy_multiplier = 1.35

				var indoor_sky: Sky = Sky.new()
				indoor_sky.sky_material = indoor_sky_mat
				indoor_sky.process_mode = Sky.PROCESS_MODE_REALTIME
				indoor_sky.radiance_size = Sky.RADIANCE_SIZE_256
				env.background_mode = Environment.BG_SKY
				env.sky = indoor_sky

				env.adjustment_color_correction = null
				env.adjustment_enabled = true
				env.adjustment_brightness = 1.00
				env.adjustment_contrast = 1.04
				env.adjustment_saturation = 1.04

				env.tonemap_mode = Environment.TONE_MAPPER_AGX
				env.tonemap_exposure = 1.16
				env.tonemap_white = 8.0
				env.tonemap_agx_white = 8.0
				env.tonemap_agx_contrast = 1.14

				env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
				env.ambient_light_color = Color(0.88, 0.85, 0.78, 1.0)
				env.ambient_light_sky_contribution = 0.55
				env.ambient_light_energy = 0.68

				env.volumetric_fog_enabled = false
				env.fog_enabled = false

	await _step_frames(3)


func _flush_purdue_chunk_streamer(
	pw: Node3D,
	focus_cam: Camera3D,
	radius_m: float,
	errs: Array[String],
	shot_tag: String
) -> void:
	if not (is_instance_valid(pw) and pw.has_method(&"get_chunk_streamer")):
		errs.append("%s: PurdueOneToOneWorld missing get_chunk_streamer()" % shot_tag)
		return
	var cs_var: Variant = pw.call(&"get_chunk_streamer")
	if not (is_instance_valid(cs_var) and cs_var is Node3D):
		errs.append("%s: ChunkStreamer3D instance is null" % shot_tag)
		return
	var streamer: Node3D = cs_var as Node3D
	streamer.set("enable_patrol_spawning", false)
	streamer.set("active_radius_m", radius_m)
	streamer.set("preload_radius_m", radius_m + 80.0)
	streamer.set("evict_radius_m", radius_m + 160.0)
	streamer.set("max_mounts_per_frame", 64)
	if streamer.has_method(&"set_focus_target"):
		streamer.call(&"set_focus_target", focus_cam)
	if streamer.has_method(&"force_update_streaming"):
		var stats_var: Variant = streamer.call(&"force_update_streaming", focus_cam.global_position, true)
		if stats_var is Dictionary:
			var pending: int = int((stats_var as Dictionary).get("pending_count", 0))
			if pending > 0:
				errs.append("%s: ChunkStreamer3D left %d pending chunks" % [shot_tag, pending])


func _rebake_purdue_reflection_probes(pw: Node3D) -> void:
	if not (is_instance_valid(pw) and pw.has_method(&"get_reflection_probes")):
		return
	var probes_var: Variant = pw.call(&"get_reflection_probes")
	if not (probes_var is Array):
		return
	var probes_arr: Array = probes_var as Array
	for p_var: Variant in probes_arr:
		if is_instance_valid(p_var) and p_var is ReflectionProbe:
			(p_var as ReflectionProbe).update_mode = ReflectionProbe.UPDATE_ALWAYS
	await _step_frames(2)
	for p_var2: Variant in probes_arr:
		if is_instance_valid(p_var2) and p_var2 is ReflectionProbe:
			(p_var2 as ReflectionProbe).update_mode = ReflectionProbe.UPDATE_ONCE
	await _step_frames(2)


func _stage_walkable_interior_shot(
	pw: Node3D,
	building_id: StringName,
	fallback_portal_pos: Vector3,
	local_cam_pos: Vector3,
	local_cam_look: Vector3,
	cam_fov_deg: float,
	fill_light_specs: Array[Dictionary],
	capture_cam: Camera3D,
	errs: Array[String],
	shot_tag: String
) -> Dictionary:
	var state: Dictionary = {
		"hidden_nodes": [],
		"spawned_root": null,
		"excluded_rids": [],
		"world_look": local_cam_look,
	}
	if not is_instance_valid(pw):
		errs.append("%s: PurdueOneToOneWorld invalid" % shot_tag)
		return state

	_suppress_purdue_hud_player_and_beacon(pw)

	var portal_world_pos: Vector3 = fallback_portal_pos
	if pw.has_method(&"get_portal_alignment_table"):
		var pt_var: Variant = pw.call(&"get_portal_alignment_table")
		if pt_var is Dictionary and (pt_var as Dictionary).has(building_id):
			var entry_var: Variant = (pt_var as Dictionary)[building_id]
			if entry_var is Dictionary:
				var wp_var: Variant = (entry_var as Dictionary).get("world_pos", fallback_portal_pos)
				if wp_var is Vector3:
					portal_world_pos = wp_var as Vector3

	var player: Node3D = (
		pw.call(&"get_player") as Node3D
		if pw.has_method(&"get_player")
		else null
	)
	if is_instance_valid(player):
		player.global_position = Vector3(portal_world_pos.x, 0.25, portal_world_pos.z)

	# Step 1: Prime InteriorStreamer3D within <= 16.0m of real 1:1 OSM portal
	if pw.has_method(&"update_interior_streaming"):
		pw.call(&"update_interior_streaming", Vector3(portal_world_pos.x, 0.25, portal_world_pos.z))
	await _step_frames(2)

	var istreamer: Node3D = (
		pw.call(&"get_interior_streamer") as Node3D
		if pw.has_method(&"get_interior_streamer")
		else null
	)
	if not (is_instance_valid(istreamer) and istreamer.has_method(&"get_mounted_interior")):
		errs.append("%s: InteriorStreamer3D unavailable" % shot_tag)
		return state

	var mounted_var: Variant = istreamer.call(&"get_mounted_interior", building_id)
	if not (is_instance_valid(mounted_var) and mounted_var is Node3D):
		errs.append("%s: Failed mounting Tier-2 walkable interior '%s'" % [shot_tag, String(building_id)])
		return state

	var mounted: Node3D = mounted_var as Node3D
	state["mounted_interior"] = mounted
	var interior_xform: Transform3D = mounted.global_transform
	var world_cam_pos: Vector3 = interior_xform * local_cam_pos
	var world_cam_look: Vector3 = interior_xform * local_cam_look
	var world_floor_anchor: Vector3 = interior_xform * Vector3(local_cam_pos.x, 0.25, local_cam_pos.z)
	state["world_look"] = world_cam_look

	# Step 2: Advance observer inside room bounds to engage indoor transition
	if is_instance_valid(player):
		player.global_position = world_floor_anchor
	if pw.has_method(&"update_interior_streaming"):
		pw.call(&"update_interior_streaming", world_floor_anchor)

	# Step 3: Hide exterior OSM shell (_FLAGSHIP_CEIL_Y = 4.80m / _FLAGSHIP_FLOOR_Y = 0.02m),
	#         OsmGroundAndRoadsRoot (+ _ground_root fallback), MoonLight, CityHorizonRim, and outdoor probes!
	var ground_prop_var: Variant = pw.get("_ground_root")
	var ground_prop_node: Node = (ground_prop_var as Node) if (is_instance_valid(ground_prop_var) and ground_prop_var is Node) else null
	var to_hide: Array[Node] = [
		pw.get_node_or_null("CampusRoot/ChunkStreamer3D"),
		pw.get_node_or_null("CampusRoot/OsmGroundAndRoadsRoot"),
		pw.get_node_or_null("CampusRoot/OsmGroundAndRoads"),
		ground_prop_node,
		pw.get_node_or_null("MoonLight"),
		pw.get_node_or_null("CityHorizonRim"),
		pw.get_node_or_null("ReflectionProbesRoot"),
		pw.get_node_or_null("WorldSystems/AtmosphereFXRoot"),
		pw.get_node_or_null("VehiclesRoot"),
		pw.get_node_or_null("EnemiesRoot"),
		pw.get_node_or_null("InteractablesRoot"),
		pw.get_node_or_null("WaypointBeacon3D"),
		player,
	]
	var hidden_list: Array[Dictionary] = []
	var seen_hide_ids: Dictionary = {}
	var excluded_rids: Array[RID] = []
	for n: Node in to_hide:
		if is_instance_valid(n) and n is Node3D:
			var n3: Node3D = n as Node3D
			var nid: int = n3.get_instance_id()
			if seen_hide_ids.has(nid):
				continue
			seen_hide_ids[nid] = true
			hidden_list.append({"node": n3, "was_visible": n3.visible})
			n3.visible = false
			_collect_collision_rids_recursive(n3, excluded_rids)
	state["hidden_nodes"] = hidden_list
	state["excluded_rids"] = excluded_rids

	# Step 4: Add shadowless warm architectural fill lights in interior local space
	var rig: Node3D = Node3D.new()
	rig.name = "CaptureArchFillRig"
	mounted.add_child(rig)
	state["spawned_root"] = rig

	for lspec: Dictionary in fill_light_specs:
		var omni: OmniLight3D = OmniLight3D.new()
		omni.name = str(lspec.get("name", "ArchFillOmni"))
		omni.position = lspec.get("local_pos", Vector3.ZERO) as Vector3
		omni.light_color = lspec.get("color", Color(1.0, 0.90, 0.74)) as Color
		omni.light_energy = float(lspec.get("energy", 1.1))
		omni.omni_range = float(lspec.get("range", 24.0))
		omni.omni_attenuation = float(lspec.get("attenuation", 1.15))
		omni.light_specular = float(lspec.get("specular", 0.35))
		omni.light_volumetric_fog_energy = 0.0
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 50.0
		omni.distance_fade_length = 20.0
		rig.add_child(omni)

	# Step 5: Position wide-angle architectural Camera3D & rebake InteriorReflectionProbe cleanly
	if is_instance_valid(capture_cam):
		capture_cam.keep_aspect = Camera3D.KEEP_HEIGHT
		capture_cam.fov = cam_fov_deg
		capture_cam.near = 0.08
		capture_cam.far = 250.0
		capture_cam.look_at_from_position(world_cam_pos, world_cam_look, Vector3.UP)
		capture_cam.current = true

	var iprobe: ReflectionProbe = mounted.find_child("InteriorReflectionProbe", true, false) as ReflectionProbe
	if is_instance_valid(iprobe):
		iprobe.update_mode = ReflectionProbe.UPDATE_ALWAYS
		await _step_frames(2)
		iprobe.update_mode = ReflectionProbe.UPDATE_ONCE

	return state


func _restore_walkable_interior_shot(pw: Node3D, state: Dictionary) -> void:
	var glass_ov_var: Variant = state.get("glass_overrides", [])
	if glass_ov_var is Array:
		for gov_item: Variant in (glass_ov_var as Array):
			if gov_item is Dictionary:
				var gd: Dictionary = gov_item as Dictionary
				var mi_var: Variant = gd.get("mesh_instance", null)
				var surf_idx: int = int(gd.get("surface", 0))
				var prev_mat_var: Variant = gd.get("prev_override", null)
				if is_instance_valid(mi_var) and mi_var is MeshInstance3D:
					var prev_mat: Material = (prev_mat_var as Material) if (is_instance_valid(prev_mat_var) and prev_mat_var is Material) else null
					(mi_var as MeshInstance3D).set_surface_override_material(surf_idx, prev_mat)

	var rig_var: Variant = state.get("spawned_root", null)
	if is_instance_valid(rig_var) and rig_var is Node:
		_detach_and_free_node(rig_var as Node)

	var hidden_var: Variant = state.get("hidden_nodes", [])
	if hidden_var is Array:
		for item_var: Variant in (hidden_var as Array):
			if item_var is Dictionary:
				var d: Dictionary = item_var as Dictionary
				var n_var: Variant = d.get("node", null)
				if is_instance_valid(n_var) and n_var is Node3D:
					(n_var as Node3D).visible = bool(d.get("was_visible", true))

	if is_instance_valid(pw) and pw.has_method(&"update_interior_streaming"):
		pw.call(&"update_interior_streaming", Vector3(0.0, 0.3, 42.0))


func _soften_non_emissive_interior_glass(interior_root: Node3D) -> Array[Dictionary]:
	var saved: Array[Dictionary] = []
	var stack: Array[Node] = [interior_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				var surf_count: int = mi.mesh.get_surface_count()
				for s: int in range(surf_count):
					var active_mat: Material = mi.get_active_material(s)
					if is_instance_valid(active_mat) and active_mat is StandardMaterial3D:
						var smat: StandardMaterial3D = active_mat as StandardMaterial3D
						if smat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not smat.emission_enabled:
							var prev_ov: Material = mi.get_surface_override_material(s)
							var soft_dup: StandardMaterial3D = smat.duplicate() as StandardMaterial3D
							var col: Color = soft_dup.albedo_color
							soft_dup.albedo_color = Color(col.r, col.g, col.b, 0.10)
							soft_dup.roughness = 0.20
							soft_dup.metallic_specular = 0.08
							mi.set_surface_override_material(s, soft_dup)
							saved.append({
								"mesh_instance": mi,
								"surface": s,
								"prev_override": prev_ov,
							})
		for ch: Node in cur.get_children():
			stack.append(ch)
	return saved


func _collect_collision_rids_recursive(subtree_root: Node, out_rids: Array[RID]) -> void:
	var stack: Array[Node] = [subtree_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is CollisionObject3D:
			var crid: RID = (cur as CollisionObject3D).get_rid()
			if crid.is_valid():
				out_rids.append(crid)
		for ch: Node in cur.get_children():
			stack.append(ch)


func _enhance_foreground_wayfinding_labels(
	pw: Node3D,
	cam_world_pos: Vector3,
	max_dist_m: float
) -> Array[Dictionary]:
	var saved: Array[Dictionary] = []
	if not is_instance_valid(pw):
		return saved
	var stack: Array[Node] = [pw]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is Label3D:
			var lbl: Label3D = cur as Label3D
			var lname: String = String(lbl.name)
			if lname.begins_with("WayfindingLabel_") and lbl.global_position.distance_to(cam_world_pos) <= max_dist_m:
				saved.append({
					"lbl": lbl,
					"billboard": lbl.billboard,
					"pixel_size": lbl.pixel_size,
					"visible": lbl.visible,
					"position": lbl.position,
				})
				if lname.ends_with("_Front"):
					lbl.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
					lbl.pixel_size = maxf(lbl.pixel_size, 0.0095)
					lbl.position = lbl.position + Vector3(0.0, 0.85, 0.0)
				elif lname.ends_with("_Back"):
					lbl.visible = false
		for ch: Node in cur.get_children():
			stack.append(ch)
	return saved


func _restore_foreground_wayfinding_labels(saved: Array[Dictionary]) -> void:
	for rec: Dictionary in saved:
		var lbl_var: Variant = rec.get("lbl", null)
		if is_instance_valid(lbl_var) and lbl_var is Label3D:
			var lbl: Label3D = lbl_var as Label3D
			lbl.billboard = int(rec.get("billboard", BaseMaterial3D.BILLBOARD_DISABLED)) as BaseMaterial3D.BillboardMode
			lbl.pixel_size = float(rec.get("pixel_size", 0.005))
			lbl.visible = bool(rec.get("visible", true))
			var pos_var: Variant = rec.get("position", lbl.position)
			if pos_var is Vector3:
				lbl.position = pos_var as Vector3


# ==============================================================================
# Campaign Stage & Lighting Staging Helpers
# ==============================================================================

func _suppress_campaign_hud_cutscenes_and_player(cw: Node3D) -> void:
	if not is_instance_valid(cw):
		return

	if cw.has_method(&"get_cutscene_director"):
		var cd_var: Variant = cw.call(&"get_cutscene_director")
		if is_instance_valid(cd_var) and cd_var is Node:
			var cd: Node = cd_var as Node
			if cd.has_method(&"stop_cutscene"):
				cd.call(&"stop_cutscene", true)
			if cd.has_method(&"get_overlay"):
				var ov_var: Variant = cd.call(&"get_overlay")
				if is_instance_valid(ov_var) and ov_var is CanvasLayer:
					(ov_var as CanvasLayer).visible = false

	if cw.has_method(&"get_hud"):
		var hud_var: Variant = cw.call(&"get_hud")
		if is_instance_valid(hud_var) and hud_var is CanvasLayer:
			(hud_var as CanvasLayer).visible = false

	if cw.has_method(&"get_waypoint_beacon"):
		var beacon_var: Variant = cw.call(&"get_waypoint_beacon")
		if is_instance_valid(beacon_var) and beacon_var is Node3D:
			(beacon_var as Node3D).visible = false

	if cw.has_method(&"get_player"):
		var p_var: Variant = cw.call(&"get_player")
		if is_instance_valid(p_var) and p_var is Node3D:
			var player: Node3D = p_var as Node3D
			player.visible = false
			player.set_process(false)
			player.set_physics_process(false)
			player.set_process_input(false)
			player.set_process_unhandled_input(false)
			if player is CollisionObject3D:
				var co: CollisionObject3D = player as CollisionObject3D
				co.collision_layer = 0
				co.collision_mask = 0
			var safe_xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 80.0, 80.0))
			player.global_transform = safe_xform
			if player is CharacterBody3D:
				var rid: RID = (player as CharacterBody3D).get_rid()
				if rid.is_valid():
					PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, safe_xform)


func _seat_cube_on_pad(cube: Node3D, world_pos: Vector3, yaw_deg: float) -> void:
	if not is_instance_valid(cube):
		return
	var xform: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), world_pos)
	cube.global_transform = xform
	if cube.has_method(&"set_pad_energized"):
		cube.call(&"set_pad_energized", true)
	if cube is RigidBody3D:
		var rb: RigidBody3D = cube as RigidBody3D
		rb.freeze = false
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.sleeping = false
		var rid: RID = rb.get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xform)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)


func _snap_boiler_door_open(door: Node3D) -> void:
	if not is_instance_valid(door):
		return
	if door.has_method(&"unlock"):
		door.call(&"unlock", &"puzzle")
	for _step: int in range(30):
		if door.has_method(&"_process"):
			door.call(&"_process", 0.05)


func _snap_airlock_doors_open(airlock: Node3D) -> void:
	if not is_instance_valid(airlock):
		return
	if airlock.has_method(&"unlock"):
		airlock.call(&"unlock")
	for _step: int in range(35):
		if airlock.has_method(&"_physics_process"):
			airlock.call(&"_physics_process", 0.05)


func _create_hero_camera(
	parent_node: Node3D,
	cam_name: String,
	cam_pos: Vector3,
	look_target: Vector3,
	vfov_deg: float
) -> Camera3D:
	var cam: Camera3D = Camera3D.new()
	cam.name = cam_name
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.fov = vfov_deg
	cam.near = 0.08
	cam.far = 350.0
	cam.cull_mask = 0x7FFFF
	parent_node.add_child(cam)
	cam.look_at_from_position(cam_pos, look_target, Vector3.UP)
	cam.make_current()
	return cam


func _add_shadowless_omni(
	parent_node: Node3D,
	light_name: String,
	light_pos: Vector3,
	col: Color,
	energy: float,
	omni_range_m: float,
	attenuation: float = 1.25
) -> OmniLight3D:
	var lt: OmniLight3D = OmniLight3D.new()
	lt.name = light_name
	lt.shadow_enabled = false
	lt.position = light_pos
	lt.light_color = col
	lt.light_energy = energy
	lt.omni_range = omni_range_m
	lt.omni_attenuation = attenuation
	parent_node.add_child(lt)
	return lt


func _add_shadowless_spot(
	parent_node: Node3D,
	light_name: String,
	light_pos: Vector3,
	target: Vector3,
	col: Color,
	energy: float,
	spot_range_m: float,
	spot_angle_deg: float,
	attenuation: float = 1.20
) -> SpotLight3D:
	var sp: SpotLight3D = SpotLight3D.new()
	sp.name = light_name
	sp.shadow_enabled = false
	sp.light_color = col
	sp.light_energy = energy
	sp.spot_range = spot_range_m
	sp.spot_angle = spot_angle_deg
	sp.spot_attenuation = attenuation
	parent_node.add_child(sp)
	sp.look_at_from_position(light_pos, target, Vector3.UP)
	return sp


# ==============================================================================
# 1440p Viewport Acquisition & Zero-Double-Render SubViewport Fallback
# ==============================================================================

func _configure_runtime_locks() -> void:
	if AudioServer.bus_count > 0:
		_orig_master_muted = AudioServer.is_bus_mute(0)
		AudioServer.set_bus_mute(0, true)
		_master_mute_overridden = true

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if DisplayServer.get_name().to_lower() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var cd: Node = root.get_node_or_null("CampusDirector")
	if is_instance_valid(cd) and ("auto_spawn_pursuit_units" in cd):
		_orig_cd_auto_spawn = bool(cd.get("auto_spawn_pursuit_units"))
		cd.set("auto_spawn_pursuit_units", false)
		_cd_auto_spawn_overridden = true
	if is_instance_valid(cd) and cd.has_method(&"reset_director"):
		cd.call(&"reset_director")


func _apply_graphics_preset(preset_name: String = "RTX_ULTRA") -> void:
	var gpm: Node = root.get_node_or_null("GraphicsPresetManager")
	if not is_instance_valid(gpm):
		return
	var preset_int: int = 0
	if preset_name == "HIGH":
		preset_int = 1
	elif preset_name == "LAPTOP":
		preset_int = 2

	if gpm.has_method(&"apply_preset"):
		gpm.call(&"apply_preset", preset_int)
	elif gpm.has_method(&"apply_preset_by_name"):
		gpm.call(&"apply_preset_by_name", StringName(preset_name))

	_reapply_subviewport_preset_locks()


func _reapply_subviewport_preset_locks() -> void:
	if not _using_subviewport or not is_instance_valid(_sub_vp):
		return
	var root_vp: Window = root
	if is_instance_valid(root_vp):
		_sub_vp.msaa_3d = root_vp.msaa_3d
		_sub_vp.use_taa = root_vp.use_taa
		_sub_vp.screen_space_aa = root_vp.screen_space_aa
		_sub_vp.scaling_3d_mode = root_vp.scaling_3d_mode
		_sub_vp.scaling_3d_scale = root_vp.scaling_3d_scale
		_sub_vp.use_debanding = root_vp.use_debanding
		_sub_vp.positional_shadow_atlas_size = 8192 if _preset == "RTX_ULTRA" else 4096
		root_vp.disable_3d = true
		root_vp.positional_shadow_atlas_size = 0
	_sync_ui_layers_to_subviewport()


func _acquire_1440p_viewport() -> void:
	var root_vp: Window = root
	if not _force_subviewport:
		if root_vp.content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT:
			root_vp.content_scale_size = TARGET_SIZE

		await _step_frames(2)
		await RenderingServer.frame_post_draw
		var cur_sz: Vector2i = _get_viewport_texture_size(root_vp)

		if cur_sz != TARGET_SIZE:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_position(Vector2i(0, 0))
			DisplayServer.window_set_size(TARGET_SIZE)
			await _step_frames(4)
			await RenderingServer.frame_post_draw
			cur_sz = _get_viewport_texture_size(root_vp)

		if cur_sz != TARGET_SIZE:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			await _step_frames(4)
			await RenderingServer.frame_post_draw
			cur_sz = _get_viewport_texture_size(root_vp)

		if cur_sz == TARGET_SIZE:
			_using_subviewport = false
			_capture_vp = root_vp
			print("[PIVOT-CAP] Using direct root viewport capture at %dx%d" % [cur_sz.x, cur_sz.y])
			return
		print("[PIVOT-CAP] Root framebuffer is %dx%d; enabling zero-double-render 2560x1440 SubViewport" % [cur_sz.x, cur_sz.y])

	await _setup_subviewport_fallback(root_vp)


func _setup_subviewport_fallback(root_vp: Window) -> void:
	_using_subviewport = true
	_orig_root_disable_3d = root_vp.disable_3d
	_orig_root_shadow_atlas = root_vp.positional_shadow_atlas_size

	_sub_vp = SubViewport.new()
	_sub_vp.name = "PivotSubViewport1440p"
	_sub_vp.size = TARGET_SIZE
	_sub_vp.own_world_3d = false
	_sub_vp.world_3d = root_vp.find_world_3d()
	_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub_vp.transparent_bg = false
	_sub_vp.gui_disable_input = true

	_sub_vp.msaa_3d = root_vp.msaa_3d
	_sub_vp.use_taa = root_vp.use_taa
	_sub_vp.screen_space_aa = root_vp.screen_space_aa
	_sub_vp.scaling_3d_mode = root_vp.scaling_3d_mode
	_sub_vp.scaling_3d_scale = root_vp.scaling_3d_scale
	_sub_vp.use_debanding = root_vp.use_debanding
	_sub_vp.use_occlusion_culling = root_vp.use_occlusion_culling
	_sub_vp.mesh_lod_threshold = root_vp.mesh_lod_threshold
	_sub_vp.positional_shadow_atlas_size = maxi(
		root_vp.positional_shadow_atlas_size,
		8192 if _preset == "RTX_ULTRA" else 4096
	)
	_sub_vp.positional_shadow_atlas_16_bits = root_vp.positional_shadow_atlas_16_bits
	_sub_vp.positional_shadow_atlas_quad_0 = root_vp.positional_shadow_atlas_quad_0
	_sub_vp.positional_shadow_atlas_quad_1 = root_vp.positional_shadow_atlas_quad_1
	_sub_vp.positional_shadow_atlas_quad_2 = root_vp.positional_shadow_atlas_quad_2
	_sub_vp.positional_shadow_atlas_quad_3 = root_vp.positional_shadow_atlas_quad_3
	_sub_vp.canvas_item_default_texture_filter = root_vp.canvas_item_default_texture_filter

	_host_node.add_child(_sub_vp)
	if not _sub_vp.tree_exiting.is_connected(_on_sub_vp_tree_exiting):
		_sub_vp.tree_exiting.connect(_on_sub_vp_tree_exiting, CONNECT_ONE_SHOT)

	_sub_cam = Camera3D.new()
	_sub_cam.name = "PivotSubViewportCamera"
	_sub_cam.current = true
	_sub_vp.add_child(_sub_cam)

	_ui_proxy_host = Node.new()
	_ui_proxy_host.name = "PivotUiProxyHost"
	_host_node.add_child(_ui_proxy_host)

	_ui_proxy_layer = CanvasLayer.new()
	_ui_proxy_layer.name = "PivotUiProxyLayer"
	_ui_proxy_layer.layer = 20
	_ui_proxy_layer.custom_viewport = _sub_vp
	_ui_proxy_host.add_child(_ui_proxy_layer)

	root_vp.disable_3d = true
	root_vp.positional_shadow_atlas_size = 0

	_capture_vp = _sub_vp
	_sync_ui_layers_to_subviewport()
	await _step_frames(3)
	await RenderingServer.frame_post_draw


func _sync_ui_layers_to_subviewport(extra_roots: Array[Node] = []) -> void:
	if not _using_subviewport or not is_instance_valid(_sub_vp):
		return
	var roots_list: Array[Node] = []
	for er: Node in extra_roots:
		if is_instance_valid(er) and not roots_list.has(er):
			roots_list.append(er)
	if is_instance_valid(root):
		for child: Node in root.get_children():
			if child != _host_node and not roots_list.has(child):
				roots_list.append(child)
	if is_instance_valid(_host_node):
		for child_h: Node in _host_node.get_children():
			if child_h != _sub_vp and child_h != _ui_proxy_host and not roots_list.has(child_h):
				roots_list.append(child_h)

	for r: Node in roots_list:
		_reroute_ui_recursive(r, false, false)


func _reroute_ui_recursive(node_var: Variant, inside_canvas_or_control: bool, in_staging: bool) -> void:
	if not (is_instance_valid(node_var) and node_var is Node):
		return
	var n: Node = node_var as Node
	if n.is_queued_for_deletion() or not n.is_inside_tree():
		return
	if n is Viewport:
		return
	if n == _ui_proxy_layer or n == _ui_proxy_host:
		return

	if n is CanvasLayer:
		var cl: CanvasLayer = n as CanvasLayer
		var root_vp: Viewport = root
		var existing_vp: Node = cl.custom_viewport
		if existing_vp != null and existing_vp != root_vp and existing_vp != _sub_vp:
			return
		var cl_id: int = cl.get_instance_id()
		var sub_vp_id: int = _sub_vp.get_instance_id()
		if not _rerouted_canvas_layers.has(cl_id) or not (_rerouted_canvas_layers[cl_id] is Dictionary):
			var enter_vp: Node = existing_vp if is_instance_valid(existing_vp) else cl.get_viewport()
			if not is_instance_valid(enter_vp):
				enter_vp = root_vp
			var enter_vp_id: int = enter_vp.get_instance_id() if is_instance_valid(enter_vp) else 0
			var hook: Callable = _on_rerouted_canvas_layer_tree_exiting.bind(cl_id, enter_vp_id, sub_vp_id)
			if enter_vp_id != 0 and not cl.tree_exiting.is_connected(hook):
				cl.tree_exiting.connect(hook, CONNECT_ONE_SHOT)
			_rerouted_canvas_layers[cl_id] = {
				"enter_vp_id": enter_vp_id,
				"sub_vp_id": sub_vp_id,
				"from_staging": in_staging,
				"hook": hook,
			}
		if cl.custom_viewport != _sub_vp:
			cl.custom_viewport = _sub_vp
		_refresh_full_rect_controls_for_1440p(cl)
		var cl_children: Array[Node] = []
		cl_children.assign(cl.get_children())
		for c: Node in cl_children:
			_reroute_ui_recursive(c, true, in_staging)
		return

	if n is Control and not inside_canvas_or_control:
		var ctrl: Control = n as Control
		var parent_node: Node = ctrl.get_parent()
		if is_instance_valid(parent_node) and parent_node != _ui_proxy_layer and is_instance_valid(_ui_proxy_layer):
			_reparented_controls.append({
				"ctrl_id": ctrl.get_instance_id(),
				"orig_parent_id": parent_node.get_instance_id(),
				"orig_index": ctrl.get_index(),
				"from_staging": in_staging,
			})
			parent_node.remove_child(ctrl)
			_ui_proxy_layer.add_child(ctrl)
			_refresh_single_control_1440p(ctrl)
			var ctrl_children: Array[Node] = []
			ctrl_children.assign(ctrl.get_children())
			for c2: Node in ctrl_children:
				_reroute_ui_recursive(c2, true, in_staging)
		return

	var next_inside: bool = inside_canvas_or_control or (n is Control)
	var children_copy: Array[Node] = []
	children_copy.assign(n.get_children())
	for c3: Node in children_copy:
		_reroute_ui_recursive(c3, next_inside, in_staging)


func _refresh_full_rect_controls_for_1440p(cl: CanvasLayer) -> void:
	if not is_instance_valid(cl):
		return
	for child: Node in cl.get_children():
		if is_instance_valid(child) and child is Control:
			_refresh_single_control_1440p(child as Control)


func _refresh_single_control_1440p(ctrl: Control) -> void:
	if not is_instance_valid(ctrl):
		return
	if (
		is_zero_approx(ctrl.anchor_left)
		and is_zero_approx(ctrl.anchor_top)
		and is_equal_approx(ctrl.anchor_right, 1.0)
		and is_equal_approx(ctrl.anchor_bottom, 1.0)
	):
		ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ctrl.size = TARGET_SIZE_F


static func _on_rerouted_canvas_layer_tree_exiting(cl_id: int, enter_vp_id: int, sub_vp_id: int) -> void:
	if not is_instance_id_valid(cl_id) or not is_instance_id_valid(enter_vp_id) or not is_instance_id_valid(sub_vp_id):
		return
	var cl_obj: Object = instance_from_id(cl_id)
	var vp_obj: Object = instance_from_id(enter_vp_id)
	var sub_obj: Object = instance_from_id(sub_vp_id)
	if not (is_instance_valid(cl_obj) and cl_obj is CanvasLayer):
		return
	if not (is_instance_valid(vp_obj) and vp_obj is Node):
		return
	if not is_instance_valid(sub_obj):
		return
	var cl: CanvasLayer = cl_obj as CanvasLayer
	if cl.custom_viewport == sub_obj:
		cl.custom_viewport = vp_obj as Node


func _restore_rerouted_canvas_layer(cl_id: int, entry: Dictionary, root_vp: Variant) -> void:
	if cl_id == 0 or not is_instance_id_valid(cl_id):
		return
	var cl_obj: Object = instance_from_id(cl_id)
	if not (is_instance_valid(cl_obj) and cl_obj is CanvasLayer):
		return
	var cl: CanvasLayer = cl_obj as CanvasLayer
	var hook_var: Variant = entry.get("hook", Callable())
	if hook_var is Callable:
		var hook: Callable = hook_var as Callable
		if hook.is_valid() and cl.tree_exiting.is_connected(hook):
			cl.tree_exiting.disconnect(hook)
	var enter_vp_id: int = int(entry.get("enter_vp_id", 0))
	var target_vp: Node = null
	if enter_vp_id != 0 and is_instance_id_valid(enter_vp_id):
		var vp_obj: Object = instance_from_id(enter_vp_id)
		if is_instance_valid(vp_obj) and vp_obj is Node:
			target_vp = vp_obj as Node
	if target_vp == null and is_instance_valid(root_vp) and root_vp is Node:
		target_vp = root_vp as Node
	if target_vp != null and is_instance_valid(_sub_vp) and cl.custom_viewport == _sub_vp:
		cl.custom_viewport = target_vp


func _restore_rerouted_layers_under(subtree_root: Node) -> void:
	if not _using_subviewport or not is_instance_valid(subtree_root):
		return
	var root_vp: Window = root
	var erase_ids: Array[int] = []
	for cl_id_var: Variant in _rerouted_canvas_layers.keys():
		var cl_id: int = int(cl_id_var)
		var cl_obj: Object = instance_from_id(cl_id) if (cl_id != 0 and is_instance_id_valid(cl_id)) else null
		if is_instance_valid(cl_obj) and cl_obj is Node:
			var cl_node: Node = cl_obj as Node
			if subtree_root == cl_node or subtree_root.is_ancestor_of(cl_node):
				var entry_var: Variant = _rerouted_canvas_layers[cl_id_var]
				if entry_var is Dictionary:
					_restore_rerouted_canvas_layer(cl_id, entry_var as Dictionary, root_vp)
				erase_ids.append(cl_id)
	for eid: int in erase_ids:
		_rerouted_canvas_layers.erase(eid)


func _on_sub_vp_tree_exiting() -> void:
	var root_vp: Window = root
	for cl_id_var: Variant in _rerouted_canvas_layers.keys():
		var entry_var: Variant = _rerouted_canvas_layers[cl_id_var]
		if entry_var is Dictionary:
			_restore_rerouted_canvas_layer(int(cl_id_var), entry_var as Dictionary, root_vp)
	_rerouted_canvas_layers.clear()
	_restore_reparented_controls()
	if is_instance_valid(_ui_proxy_layer) and _ui_proxy_layer.is_inside_tree():
		var pp: Node = _ui_proxy_layer.get_parent()
		if is_instance_valid(pp):
			pp.remove_child(_ui_proxy_layer)
		if not _ui_proxy_layer.is_queued_for_deletion():
			_ui_proxy_layer.queue_free()


func _restore_reparented_controls() -> void:
	for i: int in range(_reparented_controls.size() - 1, -1, -1):
		var rec: Dictionary = _reparented_controls[i]
		var ctrl_id: int = int(rec.get("ctrl_id", 0))
		var orig_parent_id: int = int(rec.get("orig_parent_id", 0))
		var from_staging: bool = bool(rec.get("from_staging", false))
		if ctrl_id == 0 or not is_instance_id_valid(ctrl_id):
			continue
		var ctrl_obj: Object = instance_from_id(ctrl_id)
		if not (is_instance_valid(ctrl_obj) and ctrl_obj is Control):
			continue
		var ctrl: Control = ctrl_obj as Control
		if from_staging:
			var cur_p: Node = ctrl.get_parent()
			if is_instance_valid(cur_p):
				cur_p.remove_child(ctrl)
			if not ctrl.is_queued_for_deletion():
				ctrl.queue_free()
		elif orig_parent_id != 0 and is_instance_id_valid(orig_parent_id):
			var orig_parent_obj: Object = instance_from_id(orig_parent_id)
			if is_instance_valid(orig_parent_obj) and orig_parent_obj is Node:
				var orig_parent: Node = orig_parent_obj as Node
				var cur_p2: Node = ctrl.get_parent()
				if cur_p2 != orig_parent:
					if is_instance_valid(cur_p2):
						cur_p2.remove_child(ctrl)
					orig_parent.add_child(ctrl)
				var max_idx: int = maxi(0, orig_parent.get_child_count() - 1)
				orig_parent.move_child(ctrl, clampi(int(rec.get("orig_index", 0)), 0, max_idx))
	_reparented_controls.clear()


func _get_viewport_texture_size(vp: Variant) -> Vector2i:
	if not (is_instance_valid(vp) and vp is Viewport):
		return Vector2i.ZERO
	var tex: ViewportTexture = (vp as Viewport).get_texture()
	if tex == null:
		return Vector2i.ZERO
	return Vector2i(tex.get_width(), tex.get_height())


func _copy_camera_state(src: Variant, dst: Variant) -> void:
	if not (is_instance_valid(src) and src is Camera3D):
		return
	if not (is_instance_valid(dst) and dst is Camera3D):
		return
	var src_cam: Camera3D = src as Camera3D
	var dst_cam: Camera3D = dst as Camera3D
	if not src_cam.is_inside_tree() or not dst_cam.is_inside_tree():
		return
	dst_cam.global_transform = src_cam.global_transform
	dst_cam.projection = src_cam.projection
	dst_cam.fov = src_cam.fov
	dst_cam.size = src_cam.size
	dst_cam.near = src_cam.near
	dst_cam.far = src_cam.far
	dst_cam.h_offset = src_cam.h_offset
	dst_cam.v_offset = src_cam.v_offset
	dst_cam.cull_mask = src_cam.cull_mask
	dst_cam.environment = src_cam.environment
	dst_cam.attributes = src_cam.attributes
	dst_cam.compositor = src_cam.compositor
	dst_cam.current = true


func _set_active_camera(cam: Variant) -> void:
	var cam_3d: Camera3D = (cam as Camera3D) if (is_instance_valid(cam) and cam is Camera3D) else null
	_active_source_camera = cam_3d
	if is_instance_valid(cam_3d):
		cam_3d.current = true
	if _using_subviewport and is_instance_valid(_sub_cam) and is_instance_valid(cam_3d):
		_copy_camera_state(cam_3d, _sub_cam)


# ==============================================================================
# Warmup, 30-Frame Steady-State Benchmark, Ray Clearance & PNG Sanity Analysis
# ==============================================================================

func _sample_peak_vram() -> int:
	var rs_bytes: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	var perf_bytes: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var vram_bytes: int = maxi(rs_bytes, perf_bytes)
	if vram_bytes > _peak_vram_bytes:
		_peak_vram_bytes = vram_bytes
	return vram_bytes


func _sample_world_vram(world_tag: StringName) -> int:
	var cur_bytes: int = _sample_peak_vram()
	if world_tag == &"CampaignWorld" and cur_bytes > _campaign_peak_vram_bytes:
		_campaign_peak_vram_bytes = cur_bytes
	elif world_tag == &"PurdueOneToOneWorld" and cur_bytes > _purdue_1to1_peak_vram_bytes:
		_purdue_1to1_peak_vram_bytes = cur_bytes
	return cur_bytes


func _measure_camera_ray_clearance(
	cam: Variant,
	look_target: Vector3,
	exclude_rids: Array[RID]
) -> float:
	if not (is_instance_valid(cam) and cam is Camera3D):
		return 0.0
	var cam_3d: Camera3D = cam as Camera3D
	if not cam_3d.is_inside_tree():
		return 0.0
	var w3d: World3D = cam_3d.get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return 0.0

	var origin: Vector3 = cam_3d.global_position
	var delta_vec: Vector3 = look_target - origin
	var probe_len: float = clampf(delta_vec.length(), 6.0, 120.0)
	var dir: Vector3 = (
		delta_vec.normalized()
		if delta_vec.length_squared() > 0.001
		else (-cam_3d.global_transform.basis.z).normalized()
	)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		origin,
		origin + dir * probe_len,
		1
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if not exclude_rids.is_empty():
		query.exclude = exclude_rids

	var hit: Dictionary = w3d.direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.has("position"):
		return probe_len
	var hit_pos_var: Variant = hit.get("position", origin)
	if hit_pos_var is Vector3:
		return origin.distance_to(hit_pos_var as Vector3)
	return probe_len


func _warmup_sample_and_capture_png(
	shot_number: int,
	shot_id: String,
	filename: String,
	world_name: String,
	abs_png_path: String,
	ray_clearance_m: float,
	errs: Array[String],
	pre_readback_check: Callable = Callable()
) -> Dictionary:
	if _using_subviewport:
		_sync_ui_layers_to_subviewport()
		await _step_frames(2)

	var wtag: StringName = StringName(world_name)

	# 1. Convergence warmup (SDFGI, Froxel Volumetric Fog, SSR, TAA) + >= 1.35s wall-clock
	#    so Godot's 1-second Performance.TIME_FPS accumulator rolls past scene-load spikes
	var min_warmup_frames: int = maxi(75, _wait_frames)
	var warmup_start_us: int = Time.get_ticks_usec()
	var warmup_done: int = 0
	while warmup_done < min_warmup_frames or (Time.get_ticks_usec() - warmup_start_us) < 1350000:
		if _per_frame_pin_hook.is_valid():
			_per_frame_pin_hook.call()
		await process_frame
		_sample_world_vram(wtag)
		warmup_done += 1
		if warmup_done >= 450:
			break

	# 2. 30-frame steady-state benchmark window (explicitly sampling Performance.TIME_FPS & RENDER_VIDEO_MEM_USED)
	var frame_ms_samples: Array[float] = []
	var prev_us: int = Time.get_ticks_usec()
	var total_us: int = 0
	var time_fps_sum: float = 0.0
	var last_vram_bytes: int = 0
	var last_perf_vram_bytes: int = 0
	var shot_peak_vram_bytes: int = 0

	for _f: int in range(SAMPLE_FRAMES):
		if _per_frame_pin_hook.is_valid():
			_per_frame_pin_hook.call()
		await process_frame
		var now_us: int = Time.get_ticks_usec()
		var dt_us: int = maxi(1, now_us - prev_us)
		prev_us = now_us
		total_us += dt_us
		frame_ms_samples.append(float(dt_us) / 1000.0)
		var frame_time_fps: float = Performance.get_monitor(Performance.TIME_FPS)
		time_fps_sum += frame_time_fps
		var perf_mem: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		last_vram_bytes = _sample_world_vram(wtag)
		last_perf_vram_bytes = perf_mem if perf_mem > 0 else last_vram_bytes
		if last_vram_bytes > shot_peak_vram_bytes:
			shot_peak_vram_bytes = last_vram_bytes
		if last_perf_vram_bytes > shot_peak_vram_bytes:
			shot_peak_vram_bytes = last_perf_vram_bytes

	var avg_frame_ms: float = (float(total_us) / float(SAMPLE_FRAMES)) / 1000.0
	var steady_fps: float = (1000.0 / avg_frame_ms) if avg_frame_ms > 0.0 else 0.0
	var time_fps_avg: float = time_fps_sum / float(SAMPLE_FRAMES)
	var engine_fps: float = Performance.get_monitor(Performance.TIME_FPS)
	frame_ms_samples.sort()
	var p95_idx: int = clampi(int(ceil(float(frame_ms_samples.size()) * 0.95)) - 1, 0, frame_ms_samples.size() - 1)
	var p95_frame_ms: float = frame_ms_samples[p95_idx]
	var scene_path_str: String = _resolve_world_scene_path(world_name)

	# 3. Exact capture-frame assertion + post-draw GPU framebuffer readback
	if _per_frame_pin_hook.is_valid():
		_per_frame_pin_hook.call()
	if pre_readback_check.is_valid():
		pre_readback_check.call(errs)

	await RenderingServer.frame_post_draw
	var img: Image = _capture_vp.get_texture().get_image() if is_instance_valid(_capture_vp) else null
	var img_w: int = 0
	var img_h: int = 0
	var mean_luma: float = 0.0
	var stddev_luma: float = 0.0
	var dark_ratio: float = 0.0
	var magenta_ratio: float = 0.0

	if img == null:
		errs.append("%s: Viewport get_image() returned null" % shot_id)
	else:
		img_w = img.get_width()
		img_h = img.get_height()
		if Vector2i(img_w, img_h) != TARGET_SIZE:
			errs.append("%s: Image size %dx%d != 2560x1440" % [shot_id, img_w, img_h])
		var sanity: Dictionary = _analyze_image_sanity(img)
		mean_luma = float(sanity.get("mean_luma", 0.0))
		stddev_luma = float(sanity.get("stddev_luma", 0.0))
		dark_ratio = float(sanity.get("dark_pixel_ratio", 0.0))
		magenta_ratio = float(sanity.get("magenta_ratio", 0.0))
		var s_errs_var: Variant = sanity.get("errors", [])
		if s_errs_var is Array:
			for se: Variant in (s_errs_var as Array):
				errs.append("%s: %s" % [shot_id, str(se)])
		if magenta_ratio > 0.0:
			errs.append("%s: Non-zero magenta pixels (ratio=%.4f)" % [shot_id, magenta_ratio])
		var save_err: int = img.save_png(abs_png_path)
		if save_err != OK:
			errs.append("%s: Failed saving PNG '%s' (err=%d)" % [shot_id, abs_png_path, save_err])

	return {
		"shot_number": shot_number,
		"id": shot_id,
		"filename": filename,
		"world": world_name,
		"scene_path": scene_path_str,
		"width": img_w,
		"height": img_h,
		"steady_state_fps": snappedf(steady_fps, 0.01),
		"time_fps_avg": snappedf(time_fps_avg, 0.01),
		"engine_reported_fps": snappedf(engine_fps, 0.01),
		"avg_frame_ms": snappedf(avg_frame_ms, 0.01),
		"p95_frame_ms": snappedf(p95_frame_ms, 0.01),
		"render_video_mem_used_bytes": last_perf_vram_bytes,
		"render_video_mem_used_mb": snappedf(float(last_perf_vram_bytes) / (1024.0 * 1024.0), 0.01),
		"vram_mb": snappedf(float(last_vram_bytes) / (1024.0 * 1024.0), 0.01),
		"peak_vram_bytes": shot_peak_vram_bytes,
		"peak_vram_mb": snappedf(float(shot_peak_vram_bytes) / (1024.0 * 1024.0), 0.01),
		"mean_luma": snappedf(mean_luma, 0.0001),
		"stddev_luma": snappedf(stddev_luma, 0.0001),
		"dark_pixel_ratio": snappedf(dark_ratio, 0.0001),
		"magenta_ratio": snappedf(magenta_ratio, 0.0001),
		"ray_clearance_m": snappedf(ray_clearance_m, 0.01),
		"valid": errs.is_empty(),
		"errors": errs,
	}


func _analyze_image_sanity(img: Image) -> Dictionary:
	var errs: Array[String] = []
	var w: int = img.get_width()
	var h: int = img.get_height()
	var sum_luma: float = 0.0
	var sum_sq: float = 0.0
	var dark_hits: int = 0
	var magenta_hits: int = 0
	var n: int = 0
	var step_x: int = maxi(1, int(floor(float(w) / 128.0)))
	var step_y: int = maxi(1, int(floor(float(h) / 72.0)))
	var y: int = int(floor(float(step_y) / 2.0))
	while y < h:
		var x: int = int(floor(float(step_x) / 2.0))
		while x < w:
			var c: Color = img.get_pixel(x, y)
			var luma: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			sum_luma += luma
			sum_sq += luma * luma
			if luma < 0.02:
				dark_hits += 1
			if c.r > 0.85 and c.g < 0.15 and c.b > 0.85:
				magenta_hits += 1
			n += 1
			x += step_x
		y += step_y

	var mean_luma: float = (sum_luma / float(n)) if n > 0 else 0.0
	var variance: float = maxf(0.0, (sum_sq / float(n)) - (mean_luma * mean_luma)) if n > 0 else 0.0
	var stddev_luma: float = sqrt(variance)
	var dark_ratio: float = (float(dark_hits) / float(n)) if n > 0 else 0.0
	var magenta_ratio: float = (float(magenta_hits) / float(n)) if n > 0 else 0.0

	if mean_luma < 0.01:
		errs.append("Pitch-black frame (mean_luma=%.5f < 0.01)" % mean_luma)
	if dark_ratio > 0.96:
		errs.append("Near-completely dark frame (dark_pixel_ratio=%.4f > 0.96)" % dark_ratio)
	if mean_luma > 0.99:
		errs.append("Blown-out white frame (mean_luma=%.5f > 0.99)" % mean_luma)
	if stddev_luma < 0.005:
		errs.append("Uniform or unrendered frame (stddev_luma=%.5f < 0.005)" % stddev_luma)

	return {
		"mean_luma": mean_luma,
		"stddev_luma": stddev_luma,
		"dark_pixel_ratio": dark_ratio,
		"magenta_ratio": magenta_ratio,
		"errors": errs,
	}


# ==============================================================================
# Telemetry Aggregation & --only JSON Merge
# ==============================================================================

func _build_and_merge_telemetry(
	tel_path: String,
	fresh_shots: Array[Dictionary],
	adapter: String,
	vendor: String,
	api_ver: String,
	drv_name: String,
	method_name: String
) -> Dictionary:
	var existing_data: Dictionary = {}
	if _only_explicit and FileAccess.file_exists(tel_path):
		var rf: FileAccess = FileAccess.open(tel_path, FileAccess.READ)
		if rf != null:
			var raw_json: String = rf.get_as_text()
			rf.close()
			if not raw_json.strip_edges().is_empty():
				var parser: JSON = JSON.new()
				if parser.parse(raw_json) == OK and (parser.data is Dictionary):
					existing_data = parser.data as Dictionary

	var shots_by_num: Dictionary = {}
	if not existing_data.is_empty():
		var prev_shots_var: Variant = existing_data.get("shots", [])
		if prev_shots_var is Array:
			for ps_var: Variant in (prev_shots_var as Array):
				if ps_var is Dictionary:
					var ps: Dictionary = (ps_var as Dictionary).duplicate(true)
					var snum: int = int(ps.get("shot_number", 0))
					if snum >= 1 and snum <= 10:
						ps["shot_number"] = snum
						ps["width"] = int(ps.get("width", 0))
						ps["height"] = int(ps.get("height", 0))
						ps["render_video_mem_used_bytes"] = int(ps.get("render_video_mem_used_bytes", 0))
						ps["peak_vram_bytes"] = int(ps.get("peak_vram_bytes", 0))
						shots_by_num[snum] = ps

	for fs: Dictionary in fresh_shots:
		var fs_num: int = int(fs.get("shot_number", 0))
		if fs_num >= 1 and fs_num <= 10:
			shots_by_num[fs_num] = fs

	var merged_shots: Array[Dictionary] = []
	for num_idx: int in range(1, 11):
		if shots_by_num.has(num_idx):
			var entry_var: Variant = shots_by_num[num_idx]
			if entry_var is Dictionary:
				merged_shots.append(entry_var as Dictionary)

	var prev_worlds: Dictionary = {}
	if existing_data.has("worlds") and (existing_data["worlds"] is Dictionary):
		prev_worlds = existing_data["worlds"] as Dictionary

	var worlds_out: Dictionary = {}
	var cw_summary: Dictionary = _summarize_world_telemetry(
		"CampaignWorld",
		PATH_CAMPAIGN_WORLD,
		merged_shots,
		_campaign_peak_vram_bytes,
		prev_worlds.get("CampaignWorld", {}) as Dictionary if (prev_worlds.get("CampaignWorld", null) is Dictionary) else {}
	)
	if not cw_summary.is_empty():
		worlds_out["CampaignWorld"] = cw_summary

	var pw_summary: Dictionary = _summarize_world_telemetry(
		"PurdueOneToOneWorld",
		PATH_PURDUE_1TO1_WORLD,
		merged_shots,
		_purdue_1to1_peak_vram_bytes,
		prev_worlds.get("PurdueOneToOneWorld", {}) as Dictionary if (prev_worlds.get("PurdueOneToOneWorld", null) is Dictionary) else {}
	)
	if not pw_summary.is_empty():
		worlds_out["PurdueOneToOneWorld"] = pw_summary

	var fps_sum: float = 0.0
	var time_fps_sum_all: float = 0.0
	var ms_sum: float = 0.0
	var min_shot_fps: float = 999999.0
	var peak_vram_bytes_all: int = _peak_vram_bytes
	var peak_vram_mb: float = float(_peak_vram_bytes) / (1024.0 * 1024.0)
	var last_render_vram_bytes_all: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	if last_render_vram_bytes_all <= 0:
		last_render_vram_bytes_all = _peak_vram_bytes
	if not existing_data.is_empty():
		peak_vram_bytes_all = maxi(peak_vram_bytes_all, int(existing_data.get("peak_vram_bytes", 0)))
		peak_vram_mb = maxf(peak_vram_mb, float(existing_data.get("peak_vram_mb", 0.0)))

	var all_captures_valid: bool = not merged_shots.is_empty()
	var all_1440p: bool = not merged_shots.is_empty()
	var zero_magenta: bool = not merged_shots.is_empty()

	for s: Dictionary in merged_shots:
		var sfps: float = float(s.get("steady_state_fps", 0.0))
		var tfps: float = float(s.get("time_fps_avg", s.get("engine_reported_fps", 0.0)))
		var ams: float = float(s.get("avg_frame_ms", 0.0))
		var svram: float = float(s.get("vram_mb", 0.0))
		var srv_bytes: int = int(s.get("render_video_mem_used_bytes", 0))
		var spk_bytes: int = int(s.get("peak_vram_bytes", srv_bytes))
		fps_sum += sfps
		time_fps_sum_all += tfps
		ms_sum += ams
		if sfps < min_shot_fps:
			min_shot_fps = sfps
		if srv_bytes > 0:
			last_render_vram_bytes_all = srv_bytes
		if spk_bytes > peak_vram_bytes_all:
			peak_vram_bytes_all = spk_bytes
		if svram > peak_vram_mb:
			peak_vram_mb = svram
		var spk_mb: float = float(s.get("peak_vram_mb", svram))
		if spk_mb > peak_vram_mb:
			peak_vram_mb = spk_mb
		if not bool(s.get("valid", false)):
			all_captures_valid = false
		var serrs_var: Variant = s.get("errors", [])
		if serrs_var is Array and not (serrs_var as Array).is_empty():
			all_captures_valid = false
		if int(s.get("width", 0)) != TARGET_SIZE.x or int(s.get("height", 0)) != TARGET_SIZE.y:
			all_1440p = false
		if float(s.get("magenta_ratio", 0.0)) > 0.0:
			zero_magenta = false

	if merged_shots.is_empty():
		min_shot_fps = 0.0
	var denom: float = float(maxi(1, merged_shots.size()))
	var steady_fps_avg: float = fps_sum / denom
	var overall_time_fps_avg: float = time_fps_sum_all / denom
	var avg_ms_all: float = ms_sum / denom
	peak_vram_mb = maxf(peak_vram_mb, float(peak_vram_bytes_all) / (1024.0 * 1024.0))

	var is_rtx_3070_ti: bool = adapter.to_lower().contains("3070 ti")
	var cw_sampled: bool = worlds_out.has("CampaignWorld")
	var pw_sampled: bool = worlds_out.has("PurdueOneToOneWorld")

	var checks_dict: Dictionary = {
		"is_rtx_3070_ti": is_rtx_3070_ti,
		"all_captures_valid": all_captures_valid,
		"all_2560x1440": all_1440p,
		"zero_magenta_pass": zero_magenta,
		"campaign_world_sampled": cw_sampled,
		"purdue_one_to_one_world_sampled": pw_sampled,
	}

	var overall_pass: bool = (
		merged_shots.size() == 10
		and all_captures_valid
		and all_1440p
		and zero_magenta
		and cw_sampled
		and pw_sampled
		and (is_rtx_3070_ti if _preset == "RTX_ULTRA" else true)
	)

	return {
		"schema_version": "2.0",
		"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
		"gpu_adapter": adapter,
		"gpu_vendor": vendor,
		"gpu_api_version": api_ver,
		"rendering_driver": drv_name,
		"rendering_method": method_name,
		"preset": _preset,
		"resolution": [TARGET_SIZE.x, TARGET_SIZE.y],
		"capture_mode": "subviewport_fallback" if _using_subviewport else "root_viewport",
		"warmup_frames": _wait_frames,
		"sample_frames": SAMPLE_FRAMES,
		"worlds": worlds_out,
		"steady_state_fps": snappedf(steady_fps_avg, 0.01),
		"time_fps_avg": snappedf(overall_time_fps_avg, 0.01),
		"min_shot_fps": snappedf(min_shot_fps, 0.01),
		"avg_frame_ms": snappedf(avg_ms_all, 0.01),
		"render_video_mem_used_bytes": last_render_vram_bytes_all,
		"render_video_mem_used_mb": snappedf(float(last_render_vram_bytes_all) / (1024.0 * 1024.0), 0.01),
		"peak_vram_bytes": peak_vram_bytes_all,
		"peak_vram_mb": snappedf(peak_vram_mb, 0.01),
		"checks": checks_dict,
		"pass": overall_pass,
		"shots": merged_shots,
	}


func _summarize_world_telemetry(
	world_name: String,
	scene_path_str: String,
	merged_shots: Array[Dictionary],
	fresh_world_peak_bytes: int,
	prev_world_summary: Dictionary
) -> Dictionary:
	var matching: Array[Dictionary] = []
	for s: Dictionary in merged_shots:
		if str(s.get("world", "")) == world_name:
			matching.append(s)

	if matching.is_empty():
		return prev_world_summary

	var fps_sum: float = 0.0
	var time_fps_sum: float = 0.0
	var eng_sum: float = 0.0
	var ms_sum: float = 0.0
	var min_fps: float = 999999.0
	var last_vram: float = 0.0
	var last_render_bytes: int = 0
	var peak_bytes: int = maxi(fresh_world_peak_bytes, int(prev_world_summary.get("peak_vram_bytes", 0)))
	var peak_vram: float = maxf(
		float(peak_bytes) / (1024.0 * 1024.0),
		float(prev_world_summary.get("peak_vram_mb", 0.0))
	)

	for ms_shot: Dictionary in matching:
		var sfps: float = float(ms_shot.get("steady_state_fps", 0.0))
		var tfps: float = float(ms_shot.get("time_fps_avg", ms_shot.get("engine_reported_fps", 0.0)))
		var efps: float = float(ms_shot.get("engine_reported_fps", 0.0))
		var fms: float = float(ms_shot.get("avg_frame_ms", 0.0))
		var vmb: float = float(ms_shot.get("vram_mb", 0.0))
		var rbytes: int = int(ms_shot.get("render_video_mem_used_bytes", 0))
		var pbytes: int = int(ms_shot.get("peak_vram_bytes", rbytes))
		fps_sum += sfps
		time_fps_sum += tfps
		eng_sum += efps
		ms_sum += fms
		if sfps < min_fps:
			min_fps = sfps
		last_vram = vmb
		if rbytes > 0:
			last_render_bytes = rbytes
		if pbytes > peak_bytes:
			peak_bytes = pbytes
		if vmb > peak_vram:
			peak_vram = vmb
		var spk_mb: float = float(ms_shot.get("peak_vram_mb", vmb))
		if spk_mb > peak_vram:
			peak_vram = spk_mb

	peak_vram = maxf(peak_vram, float(peak_bytes) / (1024.0 * 1024.0))
	if last_render_bytes <= 0:
		last_render_bytes = int(roundf(last_vram * 1024.0 * 1024.0))

	var cnt: float = float(matching.size())
	return {
		"scene_path": scene_path_str,
		"steady_state_fps": snappedf(fps_sum / cnt, 0.01),
		"time_fps_avg": snappedf(time_fps_sum / cnt, 0.01),
		"engine_fps": snappedf(eng_sum / cnt, 0.01),
		"min_shot_fps": snappedf(min_fps, 0.01),
		"avg_frame_ms": snappedf(ms_sum / cnt, 0.01),
		"render_video_mem_used_bytes": last_render_bytes,
		"render_video_mem_used_mb": snappedf(float(last_render_bytes) / (1024.0 * 1024.0), 0.01),
		"vram_mb": snappedf(last_vram, 0.01),
		"peak_vram_bytes": peak_bytes,
		"peak_vram_mb": snappedf(peak_vram, 0.01),
		"sample_frames": SAMPLE_FRAMES,
		"shots_sampled": matching.size(),
	}


func _resolve_world_scene_path(world_name: String) -> String:
	if world_name == "TitleScreen":
		return PATH_TITLE_SCREEN
	if world_name == "CampaignWorld":
		return PATH_CAMPAIGN_WORLD
	if world_name == "PurdueOneToOneWorld":
		return PATH_PURDUE_1TO1_WORLD
	return ""


func _make_failed_shot_report(shot_num: int, reason: String) -> Dictionary:
	var meta: Dictionary = _get_shot_meta(shot_num)
	var world_str: String = str(meta.get("world", "Unknown"))
	var cur_bytes: int = _sample_peak_vram()
	var errs: Array[String] = [reason]
	return {
		"shot_number": shot_num,
		"id": str(meta.get("id", "unknown")),
		"filename": str(meta.get("filename", "unknown.png")),
		"world": world_str,
		"scene_path": _resolve_world_scene_path(world_str),
		"width": 0,
		"height": 0,
		"steady_state_fps": 0.0,
		"time_fps_avg": 0.0,
		"engine_reported_fps": 0.0,
		"avg_frame_ms": 0.0,
		"p95_frame_ms": 0.0,
		"render_video_mem_used_bytes": cur_bytes,
		"render_video_mem_used_mb": snappedf(float(cur_bytes) / (1024.0 * 1024.0), 0.01),
		"vram_mb": snappedf(float(cur_bytes) / (1024.0 * 1024.0), 0.01),
		"peak_vram_bytes": cur_bytes,
		"peak_vram_mb": snappedf(float(cur_bytes) / (1024.0 * 1024.0), 0.01),
		"mean_luma": 0.0,
		"stddev_luma": 0.0,
		"dark_pixel_ratio": 0.0,
		"magenta_ratio": 0.0,
		"ray_clearance_m": 0.0,
		"valid": false,
		"errors": errs,
	}


func _get_shot_meta(shot_num: int) -> Dictionary:
	match shot_num:
		1:
			return {"id": "01_title_chapter_select_12_levels", "filename": "01_title_chapter_select_12_levels.png", "world": "TitleScreen"}
		2:
			return {"id": "02_cutscene_awakening_witt_glass", "filename": "02_cutscene_awakening_witt_glass.png", "world": "CampaignWorld"}
		3:
			return {"id": "03_l01_faraday_cube_conduit_chamber", "filename": "03_l01_faraday_cube_conduit_chamber.png", "world": "CampaignWorld"}
		4:
			return {"id": "04_l03_msee_laser_prism_skybridge", "filename": "04_l03_msee_laser_prism_skybridge.png", "world": "CampaignWorld"}
		5:
			return {"id": "05_l08_elliott_auditorium_midboss", "filename": "05_l08_elliott_auditorium_midboss.png", "world": "CampaignWorld"}
		6:
			return {"id": "06_l12_bell_tower_pete_omega_finale", "filename": "06_l12_bell_tower_pete_omega_finale.png", "world": "CampaignWorld"}
		7:
			return {"id": "07_ask_witt_generative_console", "filename": "07_ask_witt_generative_console.png", "world": "PurdueOneToOneWorld"}
		8:
			return {"id": "08_osm_1to1_purdue_campus_vista", "filename": "08_osm_1to1_purdue_campus_vista.png", "world": "PurdueOneToOneWorld"}
		9:
			return {"id": "09_walkable_interior_walc_rotunda", "filename": "09_walkable_interior_walc_rotunda.png", "world": "PurdueOneToOneWorld"}
		10:
			return {"id": "10_walkable_interior_pmu_great_hall", "filename": "10_walkable_interior_pmu_great_hall.png", "world": "PurdueOneToOneWorld"}
		_:
			return {"id": "unknown", "filename": "unknown.png", "world": "Unknown"}


func _log_shot_result(rep: Dictionary) -> void:
	var ok: bool = bool(rep.get("valid", false))
	var tag: String = "[PIVOT-CAP][PASS]" if ok else "[PIVOT-CAP][FAIL]"
	print("%s #%02d %s · %dx%d · %.1f FPS · %.1f MB VRAM · luma=%.3f · clear=%.2fm" % [
		tag,
		int(rep.get("shot_number", 0)),
		str(rep.get("filename", "")),
		int(rep.get("width", 0)),
		int(rep.get("height", 0)),
		float(rep.get("steady_state_fps", 0.0)),
		float(rep.get("vram_mb", 0.0)),
		float(rep.get("mean_luma", 0.0)),
		float(rep.get("ray_clearance_m", 0.0)),
	])
	if not ok:
		var errs_var: Variant = rep.get("errors", [])
		if errs_var is Array:
			for e_var: Variant in (errs_var as Array):
				print("    -> %s" % str(e_var))


# ==============================================================================
# CLI Argument Parsing, Coroutine Stepping & Zero-Leak Teardown
# ==============================================================================

func _parse_cli_args(args: PackedStringArray) -> Dictionary:
	var preset: String = "RTX_ULTRA"
	var out_dir: String = "qa_captures_pivot"
	var wf: int = DEFAULT_WAIT_FRAMES
	var use_subvp: bool = false
	var only_explicit: bool = false
	var shots: Array[int] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]

	var i: int = 0
	while i < args.size():
		var raw: String = args[i].strip_edges()
		if raw == "--preset":
			if i + 1 >= args.size():
				return {"ok": false, "error": "Missing value after --preset"}
			preset = args[i + 1].strip_edges().to_upper()
			i += 2
		elif raw.begins_with("--preset="):
			preset = raw.substr(9).strip_edges().to_upper()
			i += 1
		elif raw == "--output-dir":
			if i + 1 >= args.size():
				return {"ok": false, "error": "Missing value after --output-dir"}
			out_dir = args[i + 1].strip_edges()
			i += 2
		elif raw.begins_with("--output-dir="):
			out_dir = raw.substr(13).strip_edges()
			i += 1
		elif raw == "--wait-frames":
			if i + 1 >= args.size() or not args[i + 1].strip_edges().is_valid_int():
				return {"ok": false, "error": "Invalid integer value after --wait-frames"}
			wf = args[i + 1].strip_edges().to_int()
			i += 2
		elif raw.begins_with("--wait-frames="):
			var wf_str: String = raw.substr(14).strip_edges()
			if not wf_str.is_valid_int():
				return {"ok": false, "error": "Invalid integer value for --wait-frames=%s" % wf_str}
			wf = wf_str.to_int()
			i += 1
		elif raw == "--only":
			if i + 1 >= args.size():
				return {"ok": false, "error": "Missing shot list after --only"}
			var parsed_only: Dictionary = _parse_only_list(args[i + 1])
			if not bool(parsed_only.get("ok", false)):
				return parsed_only
			shots.clear()
			var list_var: Variant = parsed_only.get("shots", [])
			if list_var is Array:
				for item_v: Variant in (list_var as Array):
					shots.append(int(item_v))
			only_explicit = true
			i += 2
		elif raw.begins_with("--only="):
			var parsed_only2: Dictionary = _parse_only_list(raw.substr(7))
			if not bool(parsed_only2.get("ok", false)):
				return parsed_only2
			shots.clear()
			var list_var2: Variant = parsed_only2.get("shots", [])
			if list_var2 is Array:
				for item_v2: Variant in (list_var2 as Array):
					shots.append(int(item_v2))
			only_explicit = true
			i += 1
		elif raw == "--use-subviewport":
			use_subvp = true
			i += 1
		else:
			i += 1

	if not VALID_PRESETS.has(preset):
		return {"ok": false, "error": "Invalid --preset '%s' (expected RTX_ULTRA, HIGH, or LAPTOP)" % preset}
	if out_dir.is_empty():
		return {"ok": false, "error": "--output-dir must not be empty"}

	return {
		"ok": true,
		"preset": preset,
		"output_dir": out_dir,
		"wait_frames": wf,
		"use_subviewport": use_subvp,
		"only_explicit": only_explicit,
		"shots": shots,
	}


func _parse_only_list(spec_str: String) -> Dictionary:
	var out: Array[int] = []
	var parts: PackedStringArray = spec_str.split(",", false)
	if parts.is_empty():
		return {"ok": false, "error": "--only list is empty"}
	for part_raw: String in parts:
		var tok: String = part_raw.strip_edges()
		if tok.length() >= 2 and tok.substr(0, 2).is_valid_int() and not tok.is_valid_int():
			tok = tok.substr(0, 2)
		if not tok.is_valid_int():
			return {"ok": false, "error": "Invalid shot number '%s' in --only" % part_raw}
		var n: int = tok.to_int()
		if n < 1 or n > 10:
			return {"ok": false, "error": "Shot number %d out of range 1..10 in --only" % n}
		if not out.has(n):
			out.append(n)
	out.sort()
	return {"ok": true, "shots": out}


func _resolve_dir_path(dir_in: String) -> String:
	var p: String = dir_in.strip_edges().replace("\\", "/")
	if p.begins_with("user://") or p.begins_with("res://"):
		return ProjectSettings.globalize_path(p).replace("\\", "/")
	if p.is_absolute_path():
		return p
	var root_abs: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	return root_abs.path_join(p)


func _step_frames(count: int) -> void:
	for _i: int in range(maxi(1, count)):
		await process_frame


func _step_physics(count: int) -> void:
	for _i: int in range(maxi(1, count)):
		await physics_frame


func _snapshot_gamestate_unlocks(gs: Node) -> Dictionary:
	var snap: Dictionary = {
		"has_override": is_instance_valid(gs) and ("campaign_all_unlocked_override" in gs),
		"override_val": false,
		"has_idx": is_instance_valid(gs) and ("unlocked_level_index" in gs),
		"idx_val": 1,
	}
	if bool(snap["has_override"]):
		snap["override_val"] = bool(gs.get("campaign_all_unlocked_override"))
	if bool(snap["has_idx"]):
		snap["idx_val"] = int(gs.get("unlocked_level_index"))
	return snap


func _restore_gamestate_unlocks(gs: Node, snap: Dictionary) -> void:
	if not is_instance_valid(gs):
		return
	if bool(snap.get("has_override", false)):
		gs.set("campaign_all_unlocked_override", bool(snap.get("override_val", false)))
	if bool(snap.get("has_idx", false)):
		gs.set("unlocked_level_index", int(snap.get("idx_val", 1)))


func _detach_and_free_node(target_node: Node) -> void:
	if not is_instance_valid(target_node):
		return
	var p: Node = target_node.get_parent()
	if is_instance_valid(p):
		p.remove_child(target_node)
	if not target_node.is_queued_for_deletion():
		target_node.queue_free()


func _teardown_world_subtree(world_node: Node) -> void:
	_per_frame_pin_hook = Callable()
	_active_source_camera = null
	if is_instance_valid(world_node):
		_restore_rerouted_layers_under(world_node)
		_restore_reparented_controls()
		_detach_and_free_node(world_node)
	var gpm: Node = root.get_node_or_null("GraphicsPresetManager")
	if is_instance_valid(gpm) and gpm.has_method(&"unregister_world_environment"):
		gpm.call(&"unregister_world_environment")
	await _step_frames(4)


func _cleanup_all() -> void:
	_per_frame_pin_hook = Callable()
	_active_source_camera = null
	paused = false

	if _process_hook_connected and process_frame.is_connected(_on_process_frame):
		process_frame.disconnect(_on_process_frame)
		_process_hook_connected = false

	if is_instance_valid(_sub_vp) and _sub_vp.tree_exiting.is_connected(_on_sub_vp_tree_exiting):
		_sub_vp.tree_exiting.disconnect(_on_sub_vp_tree_exiting)

	var root_vp: Window = root
	for cl_id_var: Variant in _rerouted_canvas_layers.keys():
		var entry_var: Variant = _rerouted_canvas_layers[cl_id_var]
		if entry_var is Dictionary:
			_restore_rerouted_canvas_layer(int(cl_id_var), entry_var as Dictionary, root_vp)
	_rerouted_canvas_layers.clear()

	_restore_reparented_controls()

	if _using_subviewport and is_instance_valid(root_vp):
		root_vp.disable_3d = _orig_root_disable_3d
		root_vp.positional_shadow_atlas_size = _orig_root_shadow_atlas

	if _master_mute_overridden and AudioServer.bus_count > 0:
		AudioServer.set_bus_mute(0, _orig_master_muted)
		_master_mute_overridden = false

	if _cd_auto_spawn_overridden:
		var cd: Node = root.get_node_or_null("CampusDirector")
		if is_instance_valid(cd) and ("auto_spawn_pursuit_units" in cd):
			cd.set("auto_spawn_pursuit_units", _orig_cd_auto_spawn)
		_cd_auto_spawn_overridden = false

	_detach_and_free_node(_ui_proxy_layer)
	_ui_proxy_layer = null
	_detach_and_free_node(_ui_proxy_host)
	_ui_proxy_host = null
	_detach_and_free_node(_sub_vp)
	_sub_vp = null
	_sub_cam = null
	_capture_vp = null
	_detach_and_free_node(_host_node)
	_host_node = null


func _script_has_static_method(script_res: Script, method_name: StringName) -> bool:
	if script_res == null:
		return false
	var target: String = String(method_name)
	for info: Dictionary in script_res.get_script_method_list():
		if str(info.get("name", "")) == target:
			return true
	return false


func _release_static_gpu_caches() -> void:
	var reg: Node = root.get_node_or_null("AssetRegistry")
	if is_instance_valid(reg) and reg.has_method(&"clear_cache"):
		reg.call(&"clear_cache")

	var gpm: Node = root.get_node_or_null("GraphicsPresetManager")
	if is_instance_valid(gpm):
		if gpm.has_method(&"unregister_world_environment"):
			gpm.call(&"unregister_world_environment")
		for gpm_prop: String in ["_filmic_lut_3d", "_blue_hour_hdri_4k_tex", "_blue_hour_hdri_2k_tex"]:
			if gpm_prop in gpm:
				gpm.set(gpm_prop, null)

	var witt_adv: Node = root.get_node_or_null("ProfessorWittAdvisor")
	if is_instance_valid(witt_adv):
		if "_portrait_cache" in witt_adv:
			var pcache: Variant = witt_adv.get("_portrait_cache")
			if pcache is Dictionary:
				(pcache as Dictionary).clear()
		if witt_adv.has_method(&"get_ask_console_modal"):
			var m_var: Variant = witt_adv.call(&"get_ask_console_modal")
			if is_instance_valid(m_var) and m_var is Node:
				var m_node: Node = m_var as Node
				if "_fallback_portrait_cache" in m_node:
					var fpc: Variant = m_node.get("_fallback_portrait_cache")
					if fpc is Dictionary:
						(fpc as Dictionary).clear()
				if "_portrait_rect" in m_node:
					var prect_v: Variant = m_node.get("_portrait_rect")
					if is_instance_valid(prect_v) and prect_v is TextureRect:
						(prect_v as TextureRect).texture = null
						(prect_v as TextureRect).material = null
				if "_portrait_material" in m_node:
					m_node.set("_portrait_material", null)

	for cache_spec: Array in [
		["res://procgen/interiors/InteriorWALC.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorPMU.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorBHEE.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorElliott.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorBellTowerAnvil.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorHovde.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorLawson.gd", &"clear_cache"],
		["res://procgen/interiors/InteriorMseeKnoy.gd", &"clear_cache"],
		["res://audio/CharacterVoiceSynth.gd", &"clear_cache"],
		["res://audio/SFXPatches.gd", &"clear_cache"],
		["res://materials/MaterialLibrary.gd", &"clear_cache"],
		["res://ui/UIThemeFactory.gd", &"clear_cache"],
		["res://world/osm/OsmCampusLoader.gd", &"clear_cache"],
		["res://procgen/OsmGroundAndRoadsBuilder.gd", &"clear_cache"],
		["res://procgen/OsmBuildingExtruder.gd", &"clear_cache"],
		["res://procgen/OsmStreetLifePopulator.gd", &"clear_cache"],
		["res://procgen/PurdueInteriorBuilder.gd", &"clear_cache"],
		["res://procgen/InteriorKit.gd", &"clear_cache"],
		["res://entities/puzzles/FaradayCube.gd", &"clear_cache"],
		["res://entities/puzzles/FaradayCubeDispenser.gd", &"clear_cache"],
		["res://entities/puzzles/FloorPedestalPad.gd", &"clear_cache"],
		["res://entities/puzzles/PowerConduitLine.gd", &"clear_cache"],
		["res://entities/puzzles/LaserRelayPuzzle.gd", &"clear_cache"],
		["res://entities/puzzles/BoilerKeyDoor.gd", &"clear_cache"],
		["res://entities/puzzles/LevelAirlockElevator.gd", &"clear_cache"],
		["res://entities/puzzles/PuzzleSignboard3D.gd", &"clear_cache"],
		["res://procgen/PropBuilder.gd", &"clear_cache"],
		["res://procgen/PropDensityPopulator.gd", &"clear_cache"],
		["res://procgen/CampusLayoutGenerator.gd", &"clear_cache"],
		["res://procgen/CampusInfillBuilder.gd", &"clear_cache"],
		["res://procgen/LandmarkBuilders.gd", &"clear_cache"],
		["res://procgen/HovdeHallBuilder.gd", &"clear_mesh_cache"],
		["res://procgen/WalcBuilder.gd", &"clear_mesh_cache"],
		["res://procgen/RobotMeshBuilder.gd", &"clear_mesh_cache"],
		["res://procgen/VehicleMeshBuilder.gd", &"clear_cache"],
		["res://world/TrafficManager.gd", &"clear_cache"],
		["res://world/PedestrianCrowdManager.gd", &"clear_cache"],
		["res://entities/interactables/HackableTerminal.gd", &"clear_cache"],
		["res://entities/interactables/DestructibleProp.gd", &"clear_cache"],
		["res://entities/interactables/CircuitWorkbench.gd", &"clear_cache"],
		["res://missions/StuntJumpManager.gd", &"clear_cache"],
		["res://missions/TargetGalleryMinigame.gd", &"clear_cache"],
	]:
		var spath: String = str(cache_spec[0])
		var mname: StringName = cache_spec[1] as StringName
		if ResourceLoader.has_cached(spath):
			var sres: Resource = ResourceLoader.load(spath)
			if sres is Script and _script_has_static_method(sres as Script, mname):
				(sres as Script).call(mname)


func _exit_showcase(code: int) -> void:
	_cleanup_all()
	await process_frame
	await process_frame
	_release_static_gpu_caches()
	await process_frame
	quit(code)
