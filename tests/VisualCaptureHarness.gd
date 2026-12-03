extends Node

# Real Vulkan 1.3 Forward+ 2560x1440 Visual Capture & GPU Telemetry Harness.
# Zero compile-time coupling to implementation files outside tests/.
# Tracks peak VRAM via Godot 4.6 RENDERING_INFO_VIDEO_MEM_USED / RENDER_VIDEO_MEM_USED.

const TARGET_SIZE: Vector2i = Vector2i(2560, 1440)
const SAMPLE_FRAMES: int = 30
const MIN_FPS_THRESHOLD: float = 110.0
const MAX_VRAM_MB_THRESHOLD: float = 4096.0
const VALID_PRESETS: Array[String] = ["RTX_ULTRA", "HIGH", "LAPTOP"]

var _preset: String = "RTX_ULTRA"
var _output_dir_arg: String = "qa_captures"
var _abs_output_dir: String = ""
var _poc_mode: bool = false
var _witt_showcase: bool = false
var _allies_showcase: bool = false
var _minigames_showcase: bool = false
var _ui_remaster_showcase: bool = false
var _wait_frames: int = 48
var _wait_frames_explicit: bool = false
var _force_subviewport: bool = false

var _using_subviewport: bool = false
var _capture_vp: Viewport = null
var _sub_vp: SubViewport = null
var _sub_cam: Camera3D = null
var _ui_proxy_host: Node = null
var _ui_proxy_layer: CanvasLayer = null

var _main_world: Node = null
var _staged_title_screen: Node = null
var _staging_root: Node3D = null
var _staged_vehicle: Node3D = null
var _staged_minigame_modal: Node = null
var _staged_menus_overlay: Node = null
var _staged_story_ally_modal: Node = null
var _staged_graphics_menu: Node = null
var _staged_ally_node: Node3D = null
var _staged_ally_orig_rot: Vector3 = Vector3.ZERO
var _staged_ally_rot_saved: bool = false
var _vp09_weapon_rig: Node3D = null
var _vp09_fp_cam: Camera3D = null
var _vp09_prev_weapon_rig_visible: bool = true
var _vp09_prev_fp_viewmodels_visible: bool = true
var _vp09_weapon_rig_hidden: bool = false
var _calibration_cam: Camera3D = null
var _active_source_camera: Camera3D = null

var _orig_root_disable_3d: bool = false
var _orig_root_shadow_atlas: int = 8192
var _rerouted_canvas_layers: Dictionary = {} # cl_id (int) -> {"enter_vp_id": int, "sub_vp_id": int, "from_staging": bool, "hook": Callable}
var _reparented_controls: Array[Dictionary] = [] # {"ctrl_id": int, "orig_parent_id": int, "orig_index": int, "from_staging": bool}

var _peak_vram_bytes: int = 0
var _orig_master_muted: bool = false
var _master_mute_overridden: bool = false
var _orig_cd_auto_spawn: bool = true
var _cd_auto_spawn_overridden: bool = false
var _orig_pano_sweep_speed: float = 18.0
var _pano_sweep_overridden: bool = false


func _ready() -> void:
	process_priority = 1000
	call_deferred(&"_run_harness")


func _exit_tree() -> void:
	_cleanup()


func _process(_delta: float) -> void:
	if _using_subviewport and is_instance_valid(_sub_cam) and _sub_cam.is_inside_tree():
		if is_instance_valid(_active_source_camera) and _active_source_camera.is_inside_tree() and not _active_source_camera.is_queued_for_deletion():
			_copy_camera_state(_active_source_camera, _sub_cam)


func _run_harness() -> void:
	# 1. Parse and validate CLI arguments
	var cli: Dictionary = _parse_cli_args(OS.get_cmdline_user_args())
	if not bool(cli.get("ok", false)):
		push_error("[VCH][ERROR] %s" % str(cli.get("error", "Invalid CLI arguments")))
		print("[VCH][ERROR] %s" % str(cli.get("error", "Invalid CLI arguments")))
		await _exit_harness(2)
		return

	_preset = str(cli["preset"])
	_output_dir_arg = str(cli["output_dir"])
	_poc_mode = bool(cli["poc_mode"])
	_witt_showcase = bool(cli.get("witt_showcase", false)) or OS.get_cmdline_args().has("--witt-showcase")
	_allies_showcase = bool(cli.get("allies_showcase", false)) or OS.get_cmdline_args().has("--allies-showcase")
	_minigames_showcase = bool(cli.get("minigames_showcase", false)) or OS.get_cmdline_args().has("--minigames-showcase")
	_ui_remaster_showcase = bool(cli.get("ui_remaster_showcase", false)) or OS.get_cmdline_args().has("--ui-remaster-showcase")
	var content_showcase: bool = (not _poc_mode and not _witt_showcase and (_allies_showcase or _minigames_showcase))
	var ui_remaster_mode: bool = (not _poc_mode and not _witt_showcase and not content_showcase and _ui_remaster_showcase)
	_force_subviewport = bool(cli["use_subviewport"])
	_wait_frames_explicit = bool(cli["wait_frames_explicit"])
	var mode_label: String = "poc" if _poc_mode else (
		"witt_showcase" if _witt_showcase else (
			("content_showcase" if (_allies_showcase and _minigames_showcase) else ("allies_showcase" if _allies_showcase else "minigames_showcase"))
			if content_showcase
			else ("ui_remaster_showcase" if ui_remaster_mode else "showcase")
		)
	)

	if _wait_frames_explicit:
		var req_wf: int = int(cli["wait_frames"])
		var min_wf: int = 10 if _poc_mode else 45
		if req_wf < min_wf:
			print("[VCH][WARN] --wait-frames %d < minimum %d for mode '%s'; clamping to %d" % [
				req_wf, min_wf, mode_label, min_wf,
			])
			_wait_frames = min_wf
		else:
			_wait_frames = req_wf
	else:
		_wait_frames = 30 if _poc_mode else 48

	# 2. Enforce real Vulkan 1.3 Forward+ renderer (reject --headless / dummy immediately)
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
	var non_vulkan_showcase: bool = (
		not _poc_mode
		and (
			(not drv_low.is_empty() and drv_low != "vulkan")
			or (not method_low.is_empty() and method_low != "forward_plus")
		)
	)
	if disp_name.to_lower() == "headless" or rd == null or adapter.is_empty() or drv_low == "dummy" or non_vulkan_showcase:
		var err_msg: String = "[VCH][ERROR] Real Vulkan 1.3 Forward+ renderer required (DisplayServer=%s, RD=%s, Driver=%s, Method=%s, Adapter=%s). Do NOT run with --headless." % [
			disp_name, str(rd != null), drv_name, method_name, adapter,
		]
		push_error(err_msg)
		print(err_msg)
		await _exit_harness(1)
		return

	# 3. Prepare output directory
	_abs_output_dir = _resolve_dir_path(_output_dir_arg)
	var mk_err: int = DirAccess.make_dir_recursive_absolute(_abs_output_dir)
	if mk_err != OK:
		var dir_err: String = "[VCH][ERROR] Failed to create output directory '%s' (err=%d)" % [_abs_output_dir, mk_err]
		push_error(dir_err)
		print(dir_err)
		await _exit_harness(1)
		return

	# 4. Unattended capture hygiene & uncapped GPU benchmarking (disable VSync)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_orig_master_muted = AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	_master_mute_overridden = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0

	print("[VCH] Starting VisualCaptureHarness (mode=%s, preset=%s, wait_frames=%d, adapter='%s', driver=%s, method=%s)" % [
		mode_label, _preset, _wait_frames, adapter, drv_name, method_name,
	])

	var vp_reports: Array[Dictionary] = []
	var all_captures_valid: bool = true
	var zero_magenta_pass: bool = true
	var zero_errors_pass: bool = true
	var fps_sum: float = 0.0
	var frame_ms_sum: float = 0.0
	var min_vp_fps: float = 999999.0

	# 4b. In --ui-remaster-showcase mode, capture Plate 11 (TitleScreen.tscn) in full isolation BEFORE
	#     instantiating MainWorld.tscn so TitleWorldEnvironment & 3D Bell Tower never collide with MainWorld.
	if ui_remaster_mode:
		await _acquire_1440p_viewport()
		if _capture_vp == null:
			print("[VCH][ERROR] Unable to initialize 2560x1440 capture viewport")
			await _exit_harness(1)
			return
		var title_res: Dictionary = await _capture_isolated_title_screen_plate()
		vp_reports.append(title_res)
		if not bool(title_res.get("valid", false)):
			all_captures_valid = false
		if float(title_res.get("magenta_ratio", 0.0)) > 0.0:
			zero_magenta_pass = false
		if _viewpoint_error_count(title_res) > 0:
			zero_errors_pass = false
		var t_fps: float = float(title_res.get("steady_state_fps", 0.0))
		var t_ms: float = float(title_res.get("avg_frame_ms", 0.0))
		fps_sum += t_fps
		frame_ms_sum += t_ms
		if t_fps < min_vp_fps:
			min_vp_fps = t_fps

	# 5. Load & instantiate MainWorld.tscn dynamically
	var world_path: String = "res://world/MainWorld.tscn"
	if not ResourceLoader.exists(world_path) and not FileAccess.file_exists(world_path):
		print("[VCH][ERROR] MainWorld scene missing: %s" % world_path)
		await _exit_harness(1)
		return

	var world_res: Resource = ResourceLoader.load(world_path)
	if world_res == null or not (world_res is PackedScene):
		print("[VCH][ERROR] Failed to load PackedScene: %s" % world_path)
		await _exit_harness(1)
		return

	_main_world = (world_res as PackedScene).instantiate()
	if _main_world == null:
		print("[VCH][ERROR] Failed to instantiate MainWorld.tscn")
		await _exit_harness(1)
		return
	add_child(_main_world)

	await _step_frames(8)
	await _step_physics(2)

	# 6. Apply graphics preset via GraphicsPresetManager
	_apply_graphics_preset(_preset)
	await _step_frames(4)

	# 6b. Isolate showcase staging from CampusDirector live pursuit auto-spawns
	var cd: Node = get_node_or_null("/root/CampusDirector")
	if cd != null and "auto_spawn_pursuit_units" in cd:
		_orig_cd_auto_spawn = bool(cd.get("auto_spawn_pursuit_units"))
		cd.set("auto_spawn_pursuit_units", false)
		_cd_auto_spawn_overridden = true
	if cd != null and cd.has_method(&"reset_director"):
		cd.call(&"reset_director")
	_park_idle_player_safely()

	# 7. Create persistent CalibrationCamera & per-viewpoint _staging_root
	_staging_root = Node3D.new()
	_staging_root.name = "VCHStagingRoot"
	_main_world.add_child(_staging_root)

	_calibration_cam = Camera3D.new()
	_calibration_cam.name = "VCHCalibrationCamera"
	_calibration_cam.near = 0.08
	_calibration_cam.far = 1200.0
	_calibration_cam.fov = 68.0
	_main_world.add_child(_calibration_cam)

	# 8. Acquire exact 2560x1440 capture viewport (direct root or zero-double-render SubViewport fallback)
	if _capture_vp == null:
		await _acquire_1440p_viewport()
		if _capture_vp == null:
			print("[VCH][ERROR] Unable to initialize 2560x1440 capture viewport")
			await _exit_harness(1)
			return
	elif _using_subviewport:
		_sync_ui_layers_to_subviewport()
		await _step_frames(2)

	# 9. Execute viewpoint sequence
	var vp_specs: Array[Dictionary] = (
		_get_poc_viewpoints()
		if _poc_mode
		else (
			_get_witt_showcase_viewpoints()
			if _witt_showcase
			else (
				_get_content_showcase_viewpoints()
				if content_showcase
				else (_get_ui_remaster_world_viewpoints() if ui_remaster_mode else _get_showcase_viewpoints())
			)
		)
	)

	for spec: Dictionary in vp_specs:
		var vp_res: Dictionary = await _capture_viewpoint(spec)
		vp_reports.append(vp_res)
		if not bool(vp_res.get("valid", false)):
			all_captures_valid = false
		if float(vp_res.get("magenta_ratio", 0.0)) > 0.0:
			zero_magenta_pass = false
		if _viewpoint_error_count(vp_res) > 0:
			zero_errors_pass = false
		var s_fps: float = float(vp_res.get("steady_state_fps", 0.0))
		var a_ms: float = float(vp_res.get("avg_frame_ms", 0.0))
		fps_sum += s_fps
		frame_ms_sum += a_ms
		if s_fps < min_vp_fps:
			min_vp_fps = s_fps

	var n_vp: int = maxi(1, vp_reports.size())
	var overall_steady_fps: float = fps_sum / float(n_vp)
	var overall_avg_ms: float = frame_ms_sum / float(n_vp)
	if vp_reports.is_empty():
		min_vp_fps = 0.0
	var peak_vram_mb: float = float(_peak_vram_bytes) / (1024.0 * 1024.0)

	var tel_filename: String = (
		"telemetry_witt_npc.json"
		if _witt_showcase
		else (
			"telemetry_content_npcs.json"
			if content_showcase
			else ("telemetry_ui_remaster.json" if ui_remaster_mode else "telemetry_3070ti.json")
		)
	)
	var tel_path: String = _abs_output_dir.path_join(tel_filename)

	if content_showcase and not (_allies_showcase and _minigames_showcase):
		var merged_info: Dictionary = _merge_existing_content_telemetry(tel_path, vp_reports, peak_vram_mb)
		if bool(merged_info.get("merged", false)):
			var merged_vps_var: Variant = merged_info.get("viewpoints", [])
			if merged_vps_var is Array:
				vp_reports.clear()
				for mvp_var: Variant in (merged_vps_var as Array):
					if mvp_var is Dictionary:
						vp_reports.append(mvp_var as Dictionary)
			overall_steady_fps = float(merged_info.get("steady_state_fps", overall_steady_fps))
			min_vp_fps = float(merged_info.get("min_viewpoint_fps", min_vp_fps))
			overall_avg_ms = float(merged_info.get("avg_frame_ms", overall_avg_ms))
			peak_vram_mb = float(merged_info.get("peak_vram_mb", peak_vram_mb))
			all_captures_valid = bool(merged_info.get("all_captures_valid", all_captures_valid))
			zero_magenta_pass = bool(merged_info.get("zero_magenta_pass", zero_magenta_pass))
			zero_errors_pass = bool(merged_info.get("zero_errors_pass", zero_errors_pass))
			var merged_mode: String = str(merged_info.get("mode", mode_label))
			if not merged_mode.is_empty():
				mode_label = merged_mode

	var steady_fps_pass: bool = overall_steady_fps >= MIN_FPS_THRESHOLD
	var peak_vram_pass: bool = (peak_vram_mb > 0.0 and peak_vram_mb < MAX_VRAM_MB_THRESHOLD)
	var is_rtx_3070_ti: bool = adapter.to_lower().contains("3070 ti")

	var overall_pass: bool = false
	if _poc_mode:
		overall_pass = all_captures_valid
	elif _witt_showcase:
		if _preset == "RTX_ULTRA":
			overall_pass = all_captures_valid and steady_fps_pass and peak_vram_pass and zero_magenta_pass and is_rtx_3070_ti
		else:
			overall_pass = all_captures_valid and steady_fps_pass and peak_vram_pass and zero_magenta_pass
	elif content_showcase or ui_remaster_mode:
		if _preset == "RTX_ULTRA":
			overall_pass = all_captures_valid and steady_fps_pass and peak_vram_pass and zero_magenta_pass and zero_errors_pass and is_rtx_3070_ti
		else:
			overall_pass = all_captures_valid and steady_fps_pass and peak_vram_pass and zero_magenta_pass and zero_errors_pass
	elif _preset == "RTX_ULTRA":
		overall_pass = all_captures_valid and steady_fps_pass and peak_vram_pass and is_rtx_3070_ti
	else:
		overall_pass = all_captures_valid and steady_fps_pass and peak_vram_pass

	# 10. Write telemetry JSON (telemetry_witt_npc.json / telemetry_content_npcs.json / telemetry_ui_remaster.json / telemetry_3070ti.json)
	var checks_dict: Dictionary = {
		"steady_state_fps_pass": steady_fps_pass,
		"peak_vram_pass": peak_vram_pass,
		"is_rtx_3070_ti": is_rtx_3070_ti,
		"all_captures_valid": all_captures_valid,
	}
	if _witt_showcase:
		checks_dict["zero_magenta_pass"] = zero_magenta_pass
	elif content_showcase or ui_remaster_mode:
		checks_dict["zero_magenta_pass"] = zero_magenta_pass
		checks_dict["zero_errors_pass"] = zero_errors_pass

	var telemetry: Dictionary = {
		"schema_version": "1.0",
		"timestamp_utc": Time.get_datetime_string_from_system(true) + "Z",
		"mode": mode_label,
		"gpu_adapter": adapter,
		"gpu_vendor": vendor,
		"gpu_api_version": api_ver,
		"rendering_driver": drv_name,
		"rendering_method": method_name,
		"preset": _preset,
		"resolution": [TARGET_SIZE.x, TARGET_SIZE.y],
		"capture_mode": "subviewport_fallback" if _using_subviewport else "root_viewport",
		"wait_frames": _wait_frames,
		"sample_frames": SAMPLE_FRAMES,
		"steady_state_fps": snappedf(overall_steady_fps, 0.01),
		"min_viewpoint_fps": snappedf(min_vp_fps, 0.01),
		"avg_frame_ms": snappedf(overall_avg_ms, 0.01),
		"peak_vram_mb": snappedf(peak_vram_mb, 0.01),
		"thresholds": {
			"min_fps": MIN_FPS_THRESHOLD,
			"max_vram_mb": MAX_VRAM_MB_THRESHOLD,
		},
		"checks": checks_dict,
		"pass": overall_pass,
		"viewpoints": vp_reports,
	}

	var f: FileAccess = FileAccess.open(tel_path, FileAccess.WRITE)
	if f == null:
		print("[VCH][ERROR] Failed writing telemetry JSON to %s" % tel_path)
		overall_pass = false
	else:
		f.store_string(JSON.stringify(telemetry, "  "))
		f.close()
		print("[VCH][TELEMETRY] %s" % tel_path)

	print("[VCH][SUMMARY] mode=%s preset=%s fps=%.2f min_fps=%.2f peak_vram_mb=%.2f valid=%s pass=%s" % [
		mode_label,
		_preset,
		overall_steady_fps,
		min_vp_fps,
		peak_vram_mb,
		str(all_captures_valid),
		str(overall_pass),
	])

	await _exit_harness(0 if overall_pass else 1)


# =============================================================================
# Viewport Acquisition & Zero-Double-Render SubViewport Fallback
# =============================================================================

func _acquire_1440p_viewport() -> void:
	var root_vp: Window = get_tree().root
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
			print("[VCH] Using direct root viewport capture at %dx%d" % [cur_sz.x, cur_sz.y])
			return
		print("[VCH][INFO] Root framebuffer size is %dx%d (wanted 2560x1440); activating zero-double-render SubViewport fallback" % [
			cur_sz.x, cur_sz.y,
		])

	await _setup_subviewport_fallback(root_vp)


func _setup_subviewport_fallback(root_vp: Window) -> void:
	_using_subviewport = true
	_orig_root_disable_3d = root_vp.disable_3d
	_orig_root_shadow_atlas = root_vp.positional_shadow_atlas_size

	_sub_vp = SubViewport.new()
	_sub_vp.name = "VCHSubViewport1440p"
	_sub_vp.size = TARGET_SIZE
	_sub_vp.own_world_3d = false
	_sub_vp.world_3d = root_vp.find_world_3d()
	_sub_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub_vp.transparent_bg = false
	_sub_vp.gui_disable_input = true

	# Mirror quality properties from root viewport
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

	add_child(_sub_vp)
	_ensure_sub_vp_exit_hook()

	_sub_cam = Camera3D.new()
	_sub_cam.name = "VCHSubViewportCamera"
	_sub_cam.current = true
	_sub_vp.add_child(_sub_cam)

	_ui_proxy_host = Node.new()
	_ui_proxy_host.name = "VCHUiProxyHost"
	add_child(_ui_proxy_host)

	_ui_proxy_layer = CanvasLayer.new()
	_ui_proxy_layer.name = "VCHUiProxyLayer"
	_ui_proxy_layer.layer = 20
	_ui_proxy_layer.custom_viewport = _sub_vp
	_ui_proxy_host.add_child(_ui_proxy_layer)

	# Prevent double 3D rendering distortion on GPU telemetry
	root_vp.disable_3d = true
	root_vp.positional_shadow_atlas_size = 0

	_capture_vp = _sub_vp
	_sync_ui_layers_to_subviewport()
	await _step_frames(3)
	await RenderingServer.frame_post_draw
	print("[VCH] Active zero-double-render SubViewport fallback at %dx%d" % [TARGET_SIZE.x, TARGET_SIZE.y])


func _ensure_sub_vp_exit_hook() -> void:
	if not is_instance_valid(_sub_vp):
		return
	# Isolate _ui_proxy_layer under a dedicated _ui_proxy_host parent so removing _sub_vp
	# from its parent never blocks _on_sub_vp_tree_exiting() from detaching _ui_proxy_layer.
	if is_instance_valid(_ui_proxy_layer) and _ui_proxy_layer.is_inside_tree():
		var sub_p: Node = _sub_vp.get_parent()
		var proxy_p: Node = _ui_proxy_layer.get_parent()
		if is_instance_valid(sub_p) and proxy_p == sub_p:
			if not is_instance_valid(_ui_proxy_host) or not _ui_proxy_host.is_inside_tree():
				_ui_proxy_host = Node.new()
				_ui_proxy_host.name = "VCHUiProxyHost"
				if is_inside_tree():
					add_child(_ui_proxy_host)
				else:
					sub_p.add_child(_ui_proxy_host)
			if is_instance_valid(_ui_proxy_host) and _ui_proxy_host != sub_p:
				proxy_p.remove_child(_ui_proxy_layer)
				_ui_proxy_host.add_child(_ui_proxy_layer)
	if not _sub_vp.tree_exiting.is_connected(_on_sub_vp_tree_exiting):
		_sub_vp.tree_exiting.connect(_on_sub_vp_tree_exiting, CONNECT_ONE_SHOT)


func _on_sub_vp_tree_exiting() -> void:
	# Fires BEFORE _sub_vp's RenderingServer viewport RID is destroyed.
	# Restore all rerouted CanvasLayers, restore/detach reparented Controls,
	# and detach _ui_proxy_layer cleanly while _sub_vp is still alive.
	var tree: SceneTree = get_tree()
	if tree == null and is_instance_valid(_sub_vp):
		tree = _sub_vp.get_tree()
	var root_vp: Window = tree.root if tree != null else null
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
	# Restore remaining reparented Controls in REVERSE order (exact inverse of sequential remove_child)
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
				var cur_p: Node = ctrl.get_parent()
				if cur_p != orig_parent:
					if is_instance_valid(cur_p):
						cur_p.remove_child(ctrl)
					orig_parent.add_child(ctrl)
				var max_idx: int = maxi(0, orig_parent.get_child_count() - 1)
				orig_parent.move_child(ctrl, clampi(int(rec.get("orig_index", 0)), 0, max_idx))
	_reparented_controls.clear()


static func _on_rerouted_canvas_layer_tree_exiting(cl_id: int, enter_vp_id: int, sub_vp_id: int) -> void:
	# Godot 4.6 CanvasLayer::set_custom_viewport() does not migrate parent.child_order_changed
	# from the enter-tree viewport to the custom viewport. Restoring custom_viewport to the
	# enter-tree viewport on tree_exiting (which fires before NOTIFICATION_EXIT_TREE) ensures
	# Godot's C++ exit-tree disconnect matches the original connection with zero errors.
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


func _sync_ui_layers_to_subviewport() -> void:
	if not _using_subviewport or not is_instance_valid(_sub_vp):
		return
	_ensure_sub_vp_exit_hook()
	var roots: Array[Node] = []
	if is_instance_valid(_main_world):
		roots.append(_main_world)
	if is_instance_valid(_staged_title_screen):
		roots.append(_staged_title_screen)
	var tree: SceneTree = get_tree()
	var tree_root: Window = tree.root if tree != null else null
	if is_instance_valid(tree_root):
		for child: Node in tree_root.get_children():
			if child != self and child != _main_world:
				roots.append(child)

	for r: Node in roots:
		_reroute_ui_recursive(r, false, false)


func _reroute_ui_recursive(node: Variant, inside_canvas_or_control: bool, in_staging: bool) -> void:
	if not is_instance_valid(node) or not (node is Node):
		return
	var n: Node = node as Node
	if n.is_queued_for_deletion() or not n.is_inside_tree():
		return
	# Never recurse into any Viewport (protects MinimapSubViewport, ViewmodelSubViewport, and Popup/Window nodes)
	if n is Viewport:
		return
	if n == _ui_proxy_layer or n == _ui_proxy_host:
		return

	var now_staging: bool = in_staging or (is_instance_valid(_staging_root) and n == _staging_root)

	if n is CanvasLayer:
		var cl: CanvasLayer = n as CanvasLayer
		var tree: SceneTree = get_tree()
		var root_vp: Viewport = tree.root if tree != null else null
		var existing_vp: Node = cl.custom_viewport
		# Preserve any CanvasLayer already targeting a dedicated SubViewport (e.g. MinimapSubViewport)
		if existing_vp != null and existing_vp != root_vp and existing_vp != _sub_vp:
			return
		var cl_id: int = cl.get_instance_id()
		var sub_vp_id: int = _sub_vp.get_instance_id()
		if not _rerouted_canvas_layers.has(cl_id) or not (_rerouted_canvas_layers[cl_id] is Dictionary):
			var enter_vp: Node = existing_vp if is_instance_valid(existing_vp) else cl.get_viewport()
			if not is_instance_valid(enter_vp):
				enter_vp = root_vp
			var enter_vp_id: int = enter_vp.get_instance_id() if is_instance_valid(enter_vp) else 0
			var hook: Callable = _on_rerouted_canvas_layer_tree_exiting.bind(
				cl_id,
				enter_vp_id,
				sub_vp_id
			)
			if enter_vp_id != 0 and not cl.tree_exiting.is_connected(hook):
				cl.tree_exiting.connect(hook, CONNECT_ONE_SHOT)
			_rerouted_canvas_layers[cl_id] = {
				"enter_vp_id": enter_vp_id,
				"sub_vp_id": sub_vp_id,
				"from_staging": now_staging,
				"hook": hook,
			}
		else:
			var existing_entry: Dictionary = _rerouted_canvas_layers[cl_id] as Dictionary
			if now_staging:
				existing_entry["from_staging"] = true
			var prev_enter_vp_id: int = int(existing_entry.get("enter_vp_id", 0))
			var prev_sub_vp_id: int = int(existing_entry.get("sub_vp_id", 0))
			var enter_vp_id: int = prev_enter_vp_id
			if cl.custom_viewport != _sub_vp:
				var refreshed_vp: Node = existing_vp if is_instance_valid(existing_vp) else cl.get_viewport()
				if not is_instance_valid(refreshed_vp):
					refreshed_vp = root_vp
				if is_instance_valid(refreshed_vp):
					enter_vp_id = refreshed_vp.get_instance_id()
			var hook_var: Variant = existing_entry.get("hook", Callable())
			var old_hook: Callable = (hook_var as Callable) if (hook_var is Callable) else Callable()
			var hook: Callable = old_hook
			var needs_rebuild: bool = (
				not hook.is_valid()
				or enter_vp_id != prev_enter_vp_id
				or sub_vp_id != prev_sub_vp_id
			)
			if needs_rebuild:
				if old_hook.is_valid() and cl.tree_exiting.is_connected(old_hook):
					cl.tree_exiting.disconnect(old_hook)
				hook = _on_rerouted_canvas_layer_tree_exiting.bind(
					cl_id,
					enter_vp_id,
					sub_vp_id
				)
			if enter_vp_id != 0 and not cl.tree_exiting.is_connected(hook):
				cl.tree_exiting.connect(hook, CONNECT_ONE_SHOT)
			existing_entry["enter_vp_id"] = enter_vp_id
			existing_entry["sub_vp_id"] = sub_vp_id
			existing_entry["hook"] = hook
		if cl.custom_viewport != _sub_vp:
			cl.custom_viewport = _sub_vp
		# Children inside this CanvasLayer already render into _sub_vp; still scan for nested CanvasLayers
		var cl_children: Array[Node] = []
		cl_children.assign(cl.get_children())
		for c: Node in cl_children:
			_reroute_ui_recursive(c, true, now_staging)
		return

	if n is Control and not inside_canvas_or_control:
		var ctrl: Control = n as Control
		var parent: Node = ctrl.get_parent()
		if is_instance_valid(parent) and parent != _ui_proxy_layer and is_instance_valid(_ui_proxy_layer):
			var from_staging: bool = now_staging or (
				is_instance_valid(_staging_root)
				and (_staging_root == parent or _staging_root.is_ancestor_of(ctrl))
			)
			_reparented_controls.append({
				"ctrl_id": ctrl.get_instance_id(),
				"orig_parent_id": parent.get_instance_id(),
				"orig_index": ctrl.get_index(),
				"from_staging": from_staging,
			})
			parent.remove_child(ctrl)
			_ui_proxy_layer.add_child(ctrl)
			# Still scan reparented Control's subtree for nested CanvasLayers (they remain bound to root viewport)
			var ctrl_children: Array[Node] = []
			ctrl_children.assign(ctrl.get_children())
			for c: Node in ctrl_children:
				_reroute_ui_recursive(c, true, from_staging)
		return

	var next_inside: bool = inside_canvas_or_control or (n is Control)
	var children_copy: Array[Node] = []
	children_copy.assign(n.get_children())
	for c: Node in children_copy:
		_reroute_ui_recursive(c, next_inside, now_staging)


func _get_viewport_texture_size(vp: Variant) -> Vector2i:
	if not is_instance_valid(vp) or not (vp is Viewport):
		return Vector2i.ZERO
	var tex: ViewportTexture = (vp as Viewport).get_texture()
	if tex == null:
		return Vector2i.ZERO
	return Vector2i(tex.get_width(), tex.get_height())


func _copy_camera_state(src: Variant, dst: Variant) -> void:
	if not is_instance_valid(src) or not (src is Camera3D):
		return
	if not is_instance_valid(dst) or not (dst is Camera3D):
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
	if _using_subviewport:
		if is_instance_valid(_sub_cam) and is_instance_valid(cam_3d):
			_copy_camera_state(cam_3d, _sub_cam)


# =============================================================================
# Viewpoint Definitions (7 Showcase + 3 PoC)
# =============================================================================

func _get_showcase_viewpoints() -> Array[Dictionary]:
	return [
		{
			"id": "01_bell_tower_panopticon_rain",
			"filename": "01_bell_tower_panopticon_rain.png",
			"stage": &"vp01_bell_tower",
		},
		{
			"id": "02_state_street_wet_asphalt_ssr",
			"filename": "02_state_street_wet_asphalt_ssr.png",
			"stage": &"vp02_state_street",
		},
		{
			"id": "03_landmarks_brick_limestone_cryo_fog",
			"filename": "03_landmarks_brick_limestone_cryo_fog.png",
			"stage": &"vp03_landmarks_cryo",
		},
		{
			"id": "04_fp_weapon_hud_professor_witt",
			"filename": "04_fp_weapon_hud_professor_witt.png",
			"stage": &"vp04_fp_witt",
		},
		{
			"id": "05_boilermaker_special_cockpit",
			"filename": "05_boilermaker_special_cockpit.png",
			"stage": &"vp05_cockpit",
		},
		{
			"id": "06_cyber_corruption_visor_emp",
			"filename": "06_cyber_corruption_visor_emp.png",
			"stage": &"vp06_visor_emp",
		},
		{
			"id": "07_pete_omega_boss_arena",
			"filename": "07_pete_omega_boss_arena.png",
			"stage": &"vp07_pete_omega",
		},
	]


func _get_poc_viewpoints() -> Array[Dictionary]:
	return [
		{
			"id": "poc_01_campus_bell_tower",
			"filename": "poc_01_campus_bell_tower.png",
			"stage": &"vp01_bell_tower",
		},
		{
			"id": "poc_02_fp_hud_witt",
			"filename": "poc_02_fp_hud_witt.png",
			"stage": &"vp04_fp_witt",
		},
		{
			"id": "poc_03_vehicle_or_street",
			"filename": "poc_03_vehicle_or_street.png",
			"stage": &"poc03_vehicle_or_street",
		},
	]


func _get_witt_showcase_viewpoints() -> Array[Dictionary]:
	return [
		{
			"id": "08_professor_witt_in_world_npc",
			"filename": "08_professor_witt_in_world_npc.png",
			"stage": &"vp08_witt_npc",
		},
	]


func _get_content_showcase_viewpoints() -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	if _allies_showcase:
		specs.append({
			"id": "09_resistance_allies_3d_npcs",
			"filename": "09_resistance_allies_3d_npcs.png",
			"stage": &"vp09_resistance_allies",
		})
	if _minigames_showcase:
		specs.append({
			"id": "10_minigames_ui_showcase",
			"filename": "10_minigames_ui_showcase.png",
			"stage": &"vp10_minigames_ui",
		})
	return specs


func _get_ui_remaster_world_viewpoints() -> Array[Dictionary]:
	return [
		{
			"id": "12_hud_full_composition_editorial",
			"filename": "12_hud_full_composition_editorial.png",
			"stage": &"vp12_hud_full",
		},
		{
			"id": "13_menus_overlay_editorial",
			"filename": "13_menus_overlay_editorial.png",
			"stage": &"vp13_menus_overlay",
		},
		{
			"id": "14_story_ally_modal_editorial",
			"filename": "14_story_ally_modal_editorial.png",
			"stage": &"vp14_story_ally_modal",
		},
		{
			"id": "15_graphics_menu_editorial",
			"filename": "15_graphics_menu_editorial.png",
			"stage": &"vp15_graphics_menu",
		},
	]


# =============================================================================
# Capture Pipeline: Stage -> Converge -> Benchmark -> Readback -> Sanity -> Save
# =============================================================================

func _capture_viewpoint(spec: Dictionary) -> Dictionary:
	var vp_id: String = str(spec["id"])
	var fname: String = str(spec["filename"])
	var stage_id: StringName = spec["stage"] as StringName
	var abs_png: String = _abs_output_dir.path_join(fname)
	var errs: Array[String] = []

	_clear_staging()
	var pin_visor_emp: bool = false

	match stage_id:
		&"vp01_bell_tower":
			_stage_vp01_bell_tower()
		&"vp02_state_street":
			await _stage_vp02_state_street()
		&"vp03_landmarks_cryo":
			_stage_vp03_landmarks_cryo()
		&"vp04_fp_witt":
			await _stage_vp04_fp_witt(errs)
		&"vp05_cockpit":
			await _stage_vp05_cockpit(errs)
		&"vp06_visor_emp":
			_stage_vp06_visor_emp()
			pin_visor_emp = true
		&"vp07_pete_omega":
			await _stage_vp07_pete_omega(errs)
		&"vp08_witt_npc":
			await _stage_vp08_witt_npc(errs)
		&"vp09_resistance_allies":
			await _stage_vp09_resistance_allies(errs)
		&"vp10_minigames_ui":
			await _stage_vp10_minigames_ui(errs)
		&"vp12_hud_full":
			await _stage_vp12_hud_full(errs)
		&"vp13_menus_overlay":
			await _stage_vp13_menus_overlay(errs)
		&"vp14_story_ally_modal":
			await _stage_vp14_story_ally_modal(errs)
		&"vp15_graphics_menu":
			await _stage_vp15_graphics_menu(errs)
		&"poc03_vehicle_or_street":
			if ResourceLoader.exists("res://entities/vehicles/BoilermakerSpecial.tscn"):
				await _stage_vp05_cockpit(errs)
			else:
				await _stage_vp02_state_street()

	if _using_subviewport:
		_sync_ui_layers_to_subviewport()
		await _step_frames(2)

	# 1. Convergence frames (SDFGI, Froxel Volumetric Fog, Hi-Z Temporal SSR)
	for _i: int in range(_wait_frames):
		if pin_visor_emp:
			_pin_visor_emp_uniforms()
		await get_tree().process_frame
		_sample_peak_vram()

	# 2. Steady-state benchmark window (30 frames timed via Time.get_ticks_usec())
	var frame_ms_samples: Array[float] = []
	var prev_us: int = Time.get_ticks_usec()
	var total_us: int = 0
	var last_vram_bytes: int = 0
	var last_tex_bytes: int = 0
	var last_buf_bytes: int = 0
	var last_draw_calls: int = 0
	var last_primitives: int = 0
	var last_objects: int = 0

	for _f: int in range(SAMPLE_FRAMES):
		if pin_visor_emp:
			_pin_visor_emp_uniforms()
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		var dt_us: int = maxi(1, now_us - prev_us)
		prev_us = now_us
		total_us += dt_us
		frame_ms_samples.append(float(dt_us) / 1000.0)

		last_vram_bytes = _sample_peak_vram()
		last_tex_bytes = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
		last_buf_bytes = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)
		last_draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		last_primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		last_objects = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)

	var avg_frame_ms: float = (float(total_us) / float(SAMPLE_FRAMES)) / 1000.0
	var steady_fps: float = (1000.0 / avg_frame_ms) if avg_frame_ms > 0.0 else 0.0
	var engine_fps: float = Performance.get_monitor(Performance.TIME_FPS)

	frame_ms_samples.sort()
	var p95_idx: int = clampi(int(ceil(float(frame_ms_samples.size()) * 0.95)) - 1, 0, frame_ms_samples.size() - 1)
	var p95_frame_ms: float = frame_ms_samples[p95_idx]

	# 3. Synchronized GPU readback AFTER benchmark window so readback never pollutes FPS
	if is_instance_valid(_staged_graphics_menu) and _staged_graphics_menu.has_method(&"refresh_telemetry"):
		_staged_graphics_menu.call(&"refresh_telemetry")
		await get_tree().process_frame
	if pin_visor_emp:
		_pin_visor_emp_uniforms()
	await RenderingServer.frame_post_draw
	var img: Image = _capture_vp.get_texture().get_image()

	var width: int = 0
	var height: int = 0
	var sanity: Dictionary = {
		"min_luma": 0.0,
		"max_luma": 0.0,
		"mean_luma": 0.0,
		"stddev_luma": 0.0,
		"magenta_ratio": 0.0,
		"valid": false,
		"errors": ["Image readback returned null"],
	}

	if img == null:
		errs.append("Viewport get_image() returned null")
	else:
		width = img.get_width()
		height = img.get_height()
		sanity = _analyze_image_sanity(img)
		if not bool(sanity["valid"]):
			var s_errs: Variant = sanity.get("errors", [])
			if s_errs is Array:
				for se: Variant in (s_errs as Array):
					errs.append(str(se))
		if stage_id == &"vp08_witt_npc" and float(sanity["magenta_ratio"]) > 0.0:
			errs.append("Viewpoint 08: Non-zero magenta/missing-shader pixels (magenta_ratio=%.4f != 0.0)" % float(sanity["magenta_ratio"]))
		elif (
			stage_id == &"vp09_resistance_allies"
			or stage_id == &"vp10_minigames_ui"
			or stage_id == &"vp12_hud_full"
			or stage_id == &"vp13_menus_overlay"
			or stage_id == &"vp14_story_ally_modal"
			or stage_id == &"vp15_graphics_menu"
		) and float(sanity["magenta_ratio"]) > 0.0:
			errs.append("Viewpoint %s: Non-zero magenta/missing-shader pixels (magenta_ratio=%.4f != 0.0)" % [vp_id, float(sanity["magenta_ratio"])])
		var save_err: int = img.save_png(abs_png)
		if save_err != OK:
			errs.append("Failed to save PNG '%s' (err=%d)" % [abs_png, save_err])
		else:
			print("[VCH][SAVED] %s" % abs_png)

	var is_valid: bool = errs.is_empty()
	print("[VCH][VP] id=%s size=%dx%d fps=%.2f vram_mb=%.1f luma=%.3f std=%.3f valid=%s" % [
		vp_id,
		width,
		height,
		steady_fps,
		float(last_vram_bytes) / (1024.0 * 1024.0),
		float(sanity["mean_luma"]),
		float(sanity["stddev_luma"]),
		str(is_valid),
	])
	for e: String in errs:
		print("    -> [VCH][FAIL] %s: %s" % [vp_id, e])

	return {
		"id": vp_id,
		"filename": fname,
		"abs_path": abs_png,
		"width": width,
		"height": height,
		"steady_state_fps": snappedf(steady_fps, 0.01),
		"engine_reported_fps": snappedf(engine_fps, 0.01),
		"avg_frame_ms": snappedf(avg_frame_ms, 0.01),
		"p95_frame_ms": snappedf(p95_frame_ms, 0.01),
		"vram_mb": snappedf(float(last_vram_bytes) / (1024.0 * 1024.0), 0.01),
		"texture_vram_mb": snappedf(float(last_tex_bytes) / (1024.0 * 1024.0), 0.01),
		"buffer_vram_mb": snappedf(float(last_buf_bytes) / (1024.0 * 1024.0), 0.01),
		"draw_calls": last_draw_calls,
		"primitives": last_primitives,
		"objects": last_objects,
		"min_luma": snappedf(float(sanity["min_luma"]), 0.0001),
		"max_luma": snappedf(float(sanity["max_luma"]), 0.0001),
		"mean_luma": snappedf(float(sanity["mean_luma"]), 0.0001),
		"stddev_luma": snappedf(float(sanity["stddev_luma"]), 0.0001),
		"magenta_ratio": snappedf(float(sanity["magenta_ratio"]), 0.0001),
		"valid": is_valid,
		"errors": errs,
	}


# =============================================================================
# Individual Viewpoint Staging (Open-Air Verified Campus Coordinates)
# =============================================================================

func _stage_vp01_bell_tower() -> void:
	_set_hud_visible(false)
	_dismiss_advisor()
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.85)
	_set_global_shader_param(&"global_corruption_pulse", 0.25)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_emit_eb(&"weather_state_changed", [&"wabash_storm", 0.85])

	# Aim Panopticon searchlight at a dramatic cross-angle (~82 deg to camera) across the storm sky
	var pano: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano != null:
		if "base_sweep_speed_deg" in pano and not _pano_sweep_overridden:
			_orig_pano_sweep_speed = float(pano.get("base_sweep_speed_deg"))
			_pano_sweep_overridden = true
		if "base_sweep_speed_deg" in pano:
			pano.set("base_sweep_speed_deg", 0.0)
		if pano.has_method(&"set_sweep_angle_deg"):
			pano.call(&"set_sweep_angle_deg", 65.0)
		elif "sweep_angle_deg" in pano:
			pano.set("sweep_angle_deg", 65.0)

	_position_calibration_cam(Vector3(-34.0, 6.8, 52.0), Vector3(0.0, 26.0, 0.0), 68.0)
	_set_active_camera(_calibration_cam)


func _stage_vp02_state_street() -> void:
	_set_hud_visible(false)
	_dismiss_advisor()
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.92)
	_set_global_shader_param(&"global_corruption_pulse", 0.20)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])

	# Hero PUPD Interceptor EV at ~14.7m 3/4 forward-facing showcase pose on wet State Street
	var ev: Node = _stage_scene("res://entities/vehicles/InterceptorEV.tscn", Vector3(-27.5, 0.2, 282.8))
	if is_instance_valid(ev) and ev is Node3D:
		(ev as Node3D).look_at(Vector3(-42.0, 0.2, 287.5), Vector3.UP, true)
		await _step_physics(2)
		if is_instance_valid(ev):
			_freeze_physics_recursive(ev)

	_position_calibration_cam(Vector3(-42.0, 1.35, 285.0), Vector3(55.0, 3.8, 283.0), 58.0)
	_set_active_camera(_calibration_cam)


func _stage_vp03_landmarks_cryo() -> void:
	_set_hud_visible(false)
	_dismiss_advisor()
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.65)
	_set_global_shader_param(&"global_corruption_pulse", 0.15)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])

	# Framed across wet-night Engineering Mall pavers showcasing Hovde Hall (left) & Fountain Cryo-Fog (right)
	_position_calibration_cam(Vector3(22.0, 3.8, -114.0), Vector3(14.0, 7.2, -164.0), 62.0)
	_set_active_camera(_calibration_cam)


func _stage_vp04_fp_witt(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.72)
	_set_global_shader_param(&"global_corruption_pulse", 0.25)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)

	# Locate Player in MainWorld (or instantiate into staging root)
	var player: Node = null
	if get_tree() != null:
		var grp_p: Node = get_tree().get_first_node_in_group(&"player")
		if is_instance_valid(grp_p) and (not is_instance_valid(_main_world) or _main_world.is_ancestor_of(grp_p)):
			player = grp_p
	if player == null:
		player = _find_node_by_tokens(_main_world, ["Player", "PlayerController"])
	if player == null and ResourceLoader.exists("res://entities/player/Player.tscn"):
		player = _stage_scene("res://entities/player/Player.tscn", Vector3(36.0, 0.15, 42.0))

	var fp_cam: Camera3D = null
	if player is Node3D:
		var p3d: Node3D = player as Node3D
		p3d.global_position = Vector3(36.0, 0.15, 42.0)
		p3d.look_at(Vector3(0.0, 0.15, 0.0), Vector3.UP)
		# Unlock and equip hero weapon
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", &"lorentz_railgun")
			gs.call(&"unlock_weapon", &"coil_nailer_2k1")
		var rig: Node = _find_node_by_tokens(player, ["WeaponRig", "weapon_rig"])
		var whost: Node = rig if rig != null else player
		for m: StringName in [&"equip_weapon", &"select_weapon", &"switch_weapon"]:
			if whost.has_method(m):
				whost.call(m, &"lorentz_railgun")
				break
		fp_cam = _find_first_camera(player)
		if fp_cam != null:
			fp_cam.look_at(Vector3(0.0, 14.0, 0.0), Vector3.UP)

	if fp_cam != null:
		_set_active_camera(fp_cam)
	else:
		if not _poc_mode:
			errs.append("Viewpoint 04: Player FirstPersonCamera3D not found")
		_position_calibration_cam(Vector3(36.0, 1.78, 42.0), Vector3(0.0, 14.0, 0.0), 78.0)
		_set_active_camera(_calibration_cam)

	# Keep Panopticon beam sweeping cleanly across open sky without locking onto stationary showcase Player
	var pano_vp04: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano_vp04 != null:
		if "lock_progress" in pano_vp04:
			pano_vp04.set("lock_progress", 0.0)
		if pano_vp04.has_method(&"set_sweep_angle_deg"):
			pano_vp04.call(&"set_sweep_angle_deg", 220.0)

	# Populate HUD telemetry & trigger Professor Witt advisor panel (long duration so visible through 48+ frames)
	_emit_eb(&"player_health_changed", [86.0, 100.0, 65.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(340.0)
	_emit_eb(&"mission_started", [&"M01_dead_week_wakeup", "DEAD WEEK WAKEUP", "Reach Knoy/BIDC Garage and consult Prof. Witt"])
	_emit_eb(&"mission_objective_updated", [&"M01_dead_week_wakeup", 0, "Reach Knoy/BIDC Garage and consult Prof. Witt", Vector3(250.0, 0.0, -140.0)])

	var advisor: Node = get_node_or_null("/root/ProfessorWittAdvisor")
	var witt_triggered: bool = false
	if advisor != null and advisor.has_method(&"trigger_cue"):
		witt_triggered = bool(advisor.call(&"trigger_cue", &"witt_m01_wakeup", true))
	if not witt_triggered:
		_emit_eb(&"advisor_message", [
			&"professor_witt",
			&"calm",
			"Stay calm, Maya. Keep out of the Bell Tower sweep and use Blue-Light Callboxes to clear your Academic Probation heat.",
			&"witt_m01_wakeup",
			15.0,
		])

	await _step_frames(3)

	# Verify AdvisorPanel portrait TextureRect has a non-null Texture2D
	var adv_panel: Node = _find_node_by_tokens(_main_world, ["AdvisorPanel", "advisor_panel"])
	if adv_panel == null:
		adv_panel = _find_node_by_tokens(get_tree().root, ["AdvisorPanel", "advisor_panel"])
	if adv_panel != null:
		if adv_panel is CanvasItem:
			(adv_panel as CanvasItem).visible = true
		var has_portrait_tex: bool = false
		var stack: Array[Node] = [adv_panel]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is TextureRect and (cur as TextureRect).texture != null:
				has_portrait_tex = true
				break
			for c: Node in cur.get_children():
				stack.append(c)
		if not has_portrait_tex and not _poc_mode:
			errs.append("Viewpoint 04: AdvisorPanel TextureRect.texture is null")
	elif not _poc_mode:
		errs.append("Viewpoint 04: AdvisorPanel not found in scene tree")


func _stage_vp05_cockpit(errs: Array[String]) -> void:
	_dismiss_advisor()
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.80)
	_set_global_shader_param(&"global_corruption_pulse", 0.30)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)

	var special: Node = _stage_scene("res://entities/vehicles/BoilermakerSpecial.tscn", Vector3(0.0, 0.25, 72.0))
	if special == null:
		errs.append("Viewpoint 05: Failed to instantiate BoilermakerSpecial.tscn")
		_position_calibration_cam(Vector3(0.0, 2.2, 72.0), Vector3(0.0, 4.0, 0.0), 74.0)
		_set_active_camera(_calibration_cam)
		return

	if special is Node3D:
		(special as Node3D).look_at(Vector3(0.0, 0.25, 0.0), Vector3.UP, true)

	# Ensure FP cockpit mode (activates VehicleController satin-matte interior SSR hygiene)
	for m: StringName in [&"set_third_person", &"set_camera_mode"]:
		if special.has_method(m):
			special.call(m, false)
			break

	# Stage 3 Star-Stalkers ahead of the cowcatcher
	var enemy_positions: Array[Vector3] = [
		Vector3(-5.0, 0.15, 52.0),
		Vector3(2.5, 0.15, 47.0),
		Vector3(7.0, 0.15, 54.0),
	]
	var staged_enemies: Array[Node] = []
	for epos: Vector3 in enemy_positions:
		var en: Node = _stage_scene("res://entities/enemies/StarshipEnforcer.tscn", epos)
		if en != null:
			if en is Node3D:
				(en as Node3D).look_at(Vector3(0.0, 0.15, 72.0), Vector3.UP)
			staged_enemies.append(en)

	await _step_physics(2)
	if not is_instance_valid(special):
		errs.append("Viewpoint 05: BoilermakerSpecial freed during physics settle")
		_position_calibration_cam(Vector3(0.0, 2.2, 72.0), Vector3(0.0, 4.0, 0.0), 74.0)
		_set_active_camera(_calibration_cam)
		return
	_freeze_physics_recursive(special)
	special.set_physics_process(false)
	var vmb_res: Resource = ResourceLoader.load("res://procgen/VehicleMeshBuilder.gd")
	if vmb_res != null and vmb_res.has_method(&"update_dashboard_oled"):
		var vroot: Node3D = _find_node_by_tokens(special, ["VisualRoot"]) as Node3D
		if vroot != null:
			vmb_res.call(&"update_dashboard_oled", vroot, 42.0, 0.68, 3, 0.94, false, false)
	for en: Node in staged_enemies:
		if is_instance_valid(en):
			_freeze_physics_recursive(en)

	# Activate FP Cockpit Camera (Socket_CockpitCam or descendant Camera3D)
	var cockpit_cam: Camera3D = null
	var sock: Node = _find_node_by_tokens(special, ["Socket_CockpitCam", "CockpitCam"])
	if is_instance_valid(sock) and sock is Camera3D:
		cockpit_cam = sock as Camera3D
	elif is_instance_valid(sock) and sock is Node3D:
		var child_cam: Camera3D = _find_first_camera(sock)
		if child_cam != null:
			cockpit_cam = child_cam
		else:
			_calibration_cam.global_transform = (sock as Node3D).global_transform
			_calibration_cam.fov = 74.0
			cockpit_cam = _calibration_cam
	if cockpit_cam == null:
		cockpit_cam = _find_first_camera(special)
	if cockpit_cam != null:
		_set_active_camera(cockpit_cam)
	else:
		_position_calibration_cam(Vector3(0.0, 2.1, 71.2), Vector3(0.0, 3.0, 0.0), 74.0)
		_set_active_camera(_calibration_cam)

	_emit_eb(&"player_health_changed", [94.0, 100.0, 65.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(340.0)
	_emit_eb(&"mission_started", [&"M02_grand_theft_boilermaker", "GRAND THEFT BOILERMAKER", "Breach Bell Tower Plaza in the Boilermaker Special"])
	_emit_eb(&"mission_objective_updated", [&"M02_grand_theft_boilermaker", 1, "Breach Bell Tower Plaza in the Boilermaker Special", Vector3(0.0, 0.0, 0.0)])
	_dismiss_advisor()
	if is_instance_valid(special) and special is Node3D:
		_staged_vehicle = special as Node3D
		_emit_eb(&"vehicle_entered", [_staged_vehicle, &"veh_boilermaker_special"])
	_emit_eb(&"vehicle_telemetry_updated", [42.0, 0.68, 3, 0.94])


func _stage_vp06_visor_emp() -> void:
	_dismiss_advisor()
	_reset_visor_emp_uniforms()
	_set_hud_visible(true)
	_set_global_shader_param(&"global_rain_wetness", 0.75)
	_set_global_shader_param(&"global_corruption_pulse", 0.85)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 23.0, 0.0, 14.0))
	_emit_eb(&"player_health_changed", [92.0, 100.0, 60.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(0.0)
	_emit_eb(&"mission_started", [&"M05_zero_day_lawson", "ZERO-DAY LAWSON", "Breach Bell Tower EMP Array with BoilerBreaker Visor"])
	_emit_eb(&"mission_objective_updated", [&"M05_zero_day_lawson", 1, "Breach Bell Tower EMP Array with BoilerBreaker Visor", Vector3(0.0, 0.0, 0.0)])
	_emit_eb(&"hack_mode_toggled", [true])
	_emit_eb(&"emp_detonated", [Vector3(0.0, 23.0, 0.0), 18.0])
	_pin_visor_emp_uniforms()

	# Frame the ENTIRE 49m Bell Tower cleanly inside the EMP shockwave ring below the top HUD bar
	_position_calibration_cam(Vector3(28.0, 9.0, 36.0), Vector3(0.0, 23.0, 0.0), 68.0)
	_set_active_camera(_calibration_cam)


func _stage_vp07_pete_omega(errs: Array[String]) -> void:
	_dismiss_advisor()
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.80)
	_set_global_shader_param(&"global_corruption_pulse", 0.65)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)

	var boss: Node = _stage_scene("res://entities/enemies/PeteOmegaBoss.tscn", Vector3(0.0, 0.05, 22.0))
	if boss == null:
		errs.append("Viewpoint 07: Failed to instantiate PeteOmegaBoss.tscn")
	else:
		if is_instance_valid(boss) and boss is Node3D:
			(boss as Node3D).look_at(Vector3(2.5, 0.05, 30.8), Vector3.UP)
		await _step_physics(2)
		if is_instance_valid(boss):
			_freeze_physics_recursive(boss)

	# Set canonical 5-star EXPULSION PURGE & Phase II Boss HUD AFTER freezing staged boss
	_set_staged_heat_score(1000.0)
	_emit_eb(&"player_health_changed", [88.0, 100.0, 50.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_emit_eb(&"mission_started", [&"M06_under_the_bell_tower", "UNDER THE BELL TOWER", "Defeat PETE-OMEGA in Bell Tower Arena"])
	_emit_eb(&"mission_objective_updated", [&"M06_under_the_bell_tower", 1, "Defeat PETE-OMEGA in Bell Tower Arena", Vector3(0.0, 0.0, 22.0)])
	_emit_eb(&"boss_health_changed", ["PETE-OMEGA  ·  WARDEN-1869", 3150.0, 4200.0, 520.0, 800.0, 2])
	_dismiss_advisor()
	_reset_visor_emp_uniforms()

	# Heroic low-angle closeup (~9.2m standoff) filling ~40% of frame height in front of the Bell Tower
	_position_calibration_cam(Vector3(2.5, 1.85, 30.8), Vector3(0.0, 2.8, 21.5), 58.0)
	_set_active_camera(_calibration_cam)


func _find_surface_witt_npc() -> Node3D:
	var tree: SceneTree = get_tree()
	if tree != null:
		for n: Node in tree.get_nodes_in_group(&"professor_witt_npc"):
			if is_instance_valid(n) and n is Node3D:
				var n3d: Node3D = n as Node3D
				if n3d.global_position.y > -2.0:
					if not is_instance_valid(_main_world) or _main_world.is_ancestor_of(n3d):
						return n3d
		for n: Node in tree.get_nodes_in_group(&"professor_witt_npc"):
			if is_instance_valid(n) and n is Node3D and (n as Node3D).global_position.y > -2.0:
				return n as Node3D
	var by_name: Node = _find_node_by_tokens(_main_world, ["ProfessorWitt_CampusHub", "ProfessorWittNPC"])
	if is_instance_valid(by_name) and by_name is Node3D and (by_name as Node3D).global_position.y > -2.0:
		return by_name as Node3D
	return null


func _refresh_minimap_for_witt() -> void:
	var mm: Node = _find_node_by_tokens(_main_world, ["MinimapSubViewport"])
	if mm == null and get_tree() != null:
		mm = _find_node_by_tokens(get_tree().root, ["MinimapSubViewport"])
	if mm == null or not is_instance_valid(mm):
		return
	if mm.has_method(&"_update_player_pose"):
		mm.call(&"_update_player_pose")
	if mm.has_method(&"_sync_camera_pose"):
		mm.call(&"_sync_camera_pose")
	if mm.has_method(&"_refresh_live_entity_markers"):
		mm.call(&"_refresh_live_entity_markers")
	if mm is SubViewport:
		(mm as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	if "_mini_overlay" in mm:
		var overlay_var: Variant = mm.get("_mini_overlay")
		if is_instance_valid(overlay_var) and overlay_var is CanvasItem:
			(overlay_var as CanvasItem).queue_redraw()


func _stage_vp08_witt_npc(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.78)
	_set_global_shader_param(&"global_corruption_pulse", 0.15)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)

	# 1. Locate surface ProfessorWitt_CampusHub (fallback locked BHEE courtyard hub coords)
	var witt_npc: Node3D = _find_surface_witt_npc()
	var witt_pos: Vector3 = witt_npc.global_position if witt_npc != null else Vector3(141.0, 0.04, -149.2)
	if witt_npc == null:
		print("[VCH][WARN] Viewpoint 08: Surface ProfessorWittNPC not found; using fallback coord (141.0, 0.04, -149.2)")
		errs.append("Viewpoint 08: Surface ProfessorWittNPC not found in scene tree")

	# 2. Ground Maya at exact locked showcase pose (2.46m face-to-face inside 3.50m InteractRay)
	var maya_pos := Vector3(142.45, 0.04, -151.18)
	var aim_target := Vector3(140.75, 1.48, -149.2)
	var eye_pos: Vector3 = maya_pos + Vector3(0.0, 1.68, 0.0)
	var to_aim: Vector3 = aim_target - eye_pos
	var horiz_dist: float = maxf(Vector2(to_aim.x, to_aim.z).length(), 1e-4)
	var target_yaw: float = atan2(-to_aim.x, -to_aim.z)
	var target_pitch: float = atan2(to_aim.y, horiz_dist)

	var player: Node = null
	if get_tree() != null:
		var grp_p: Node = get_tree().get_first_node_in_group(&"player")
		if is_instance_valid(grp_p) and (not is_instance_valid(_main_world) or _main_world.is_ancestor_of(grp_p)):
			player = grp_p
	if player == null:
		player = _find_node_by_tokens(_main_world, ["Player", "PlayerController"])
	if player == null and ResourceLoader.exists("res://entities/player/Player.tscn"):
		player = _stage_scene("res://entities/player/Player.tscn", maya_pos)

	var fp_cam: Camera3D = null
	if player is Node3D:
		var p3d: Node3D = player as Node3D
		if player.has_method(&"_teleport_jolt_kinematic"):
			player.call(&"_teleport_jolt_kinematic", maya_pos, target_yaw)
		else:
			p3d.global_position = maya_pos
			p3d.rotation.y = target_yaw
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		if player.has_method(&"get_fp_camera"):
			var cam_var: Variant = player.call(&"get_fp_camera")
			if is_instance_valid(cam_var) and cam_var is Camera3D:
				fp_cam = cam_var as Camera3D
		if fp_cam == null:
			fp_cam = _find_first_camera(player)
		if fp_cam != null:
			if fp_cam.has_method(&"set_mouse_captured"):
				fp_cam.call(&"set_mouse_captured", false)
			if fp_cam.has_method(&"snap_head_height"):
				fp_cam.call(&"snap_head_height", 1.68)
			if fp_cam.has_method(&"set_look_angles"):
				fp_cam.call(&"set_look_angles", target_yaw, target_pitch)
			else:
				fp_cam.look_at(aim_target, Vector3.UP)
			p3d.force_update_transform()
			fp_cam.force_update_transform()

	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if fp_cam != null:
		_set_active_camera(fp_cam)
	else:
		errs.append("Viewpoint 08: Player FirstPersonCamera3D not found")
		_position_calibration_cam(eye_pos, aim_target, 74.0)
		_set_active_camera(_calibration_cam)

	# 3. Orient ProfessorWitt_CampusHub directly facing Maya (-Z forward)
	if witt_npc != null:
		var face_target := Vector3(maya_pos.x, witt_pos.y, maya_pos.z)
		if witt_pos.distance_squared_to(face_target) > 1e-4:
			witt_npc.look_at(face_target, Vector3.UP)
			witt_npc.force_update_transform()

	# 4. Keep Panopticon sweep off BHEE courtyard and populate calm HUD state
	var pano_vp08: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano_vp08 != null:
		if "lock_progress" in pano_vp08:
			pano_vp08.set("lock_progress", 0.0)
		if pano_vp08.has_method(&"set_sweep_angle_deg"):
			pano_vp08.call(&"set_sweep_angle_deg", 220.0)

	_emit_eb(&"player_health_changed", [92.0, 100.0, 65.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(0.0)
	_emit_eb(&"mission_started", [&"M01_dead_week_wakeup", "DEAD WEEK WAKEUP", "Consult Prof. Witt at BHEE Courtyard Hub"])
	_emit_eb(&"mission_objective_updated", [&"M01_dead_week_wakeup", 0, "Consult Prof. Witt at BHEE Courtyard Hub", witt_pos])

	# 5. Step 3 physics ticks so Jolt syncs InteractArea & [E] Talk to Prof. Witt (Support) activates organically
	await _step_physics(3)
	if is_instance_valid(player) and player.has_method(&"_update_interact_hover"):
		player.call(&"_update_interact_hover")

	# 6. Deliver in-person advisor briefing (pinned >= 15.0s across convergence + benchmark frames)
	var advisor: Node = get_node_or_null("/root/ProfessorWittAdvisor")
	var advice_delivered: bool = false
	if advisor != null and advisor.has_method(&"deliver_in_person_advice"):
		var res_var: Variant = advisor.call(&"deliver_in_person_advice", {
			"hub_location": &"bhee_courtyard",
			"care_package_granted": true,
			"duration_override": 18.0,
		})
		if res_var is Dictionary and bool((res_var as Dictionary).get("ok", false)):
			advice_delivered = true
	if not advice_delivered:
		_emit_eb(&"advisor_message", [
			&"professor_witt",
			&"encouraging",
			"Field care package loaded — patch up and stay sharp. Keep out of the Bell Tower sweep and use Blue-Light Callboxes to clear your Academic Probation heat.",
			&"witt_m01_wakeup",
			18.0,
		])

	# 7. Refresh MinimapSubViewport so cyan/gold [W] mentor icon renders right beside Maya
	_refresh_minimap_for_witt()
	await _step_frames(3)
	_refresh_minimap_for_witt()

	# 8. Verify AdvisorPanel portrait TextureRect has a non-null Texture2D
	var adv_panel: Node = _find_node_by_tokens(_main_world, ["AdvisorPanel", "advisor_panel"])
	if adv_panel == null and get_tree() != null:
		adv_panel = _find_node_by_tokens(get_tree().root, ["AdvisorPanel", "advisor_panel"])
	if adv_panel != null:
		if adv_panel is CanvasItem:
			(adv_panel as CanvasItem).visible = true
		var has_portrait_tex: bool = false
		var stack: Array[Node] = [adv_panel]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is TextureRect and (cur as TextureRect).texture != null:
				has_portrait_tex = true
				break
			for c: Node in cur.get_children():
				stack.append(c)
		if not has_portrait_tex:
			errs.append("Viewpoint 08: AdvisorPanel TextureRect.texture is null")
	else:
		errs.append("Viewpoint 08: AdvisorPanel not found in scene tree")


func _find_story_ally_npc(ally_id: StringName, name_tokens: Array[String]) -> Node3D:
	var tree: SceneTree = get_tree()
	if tree != null:
		var world_fallback: Node3D = null
		var any_fallback: Node3D = null
		for n: Node in tree.get_nodes_in_group(&"story_ally_npc"):
			if not is_instance_valid(n) or not (n is Node3D):
				continue
			var n3d: Node3D = n as Node3D
			var matched: bool = false
			if n3d.has_method(&"get_ally_id"):
				matched = StringName(str(n3d.call(&"get_ally_id"))) == ally_id
			elif "ally_id" in n3d:
				matched = StringName(str(n3d.get("ally_id"))) == ally_id
			if not matched:
				var nlow: String = n3d.name.to_lower()
				for tok: String in name_tokens:
					if nlow.contains(tok.to_lower()):
						matched = true
						break
			if matched:
				if not is_instance_valid(_main_world) or _main_world.is_ancestor_of(n3d):
					return n3d
				if any_fallback == null:
					any_fallback = n3d
			elif world_fallback == null and (not is_instance_valid(_main_world) or _main_world.is_ancestor_of(n3d)):
				var nlow_fb: String = n3d.name.to_lower()
				for tok: String in name_tokens:
					if nlow_fb.contains(tok.to_lower()):
						world_fallback = n3d
						break
		if world_fallback != null:
			return world_fallback
		if any_fallback != null:
			return any_fallback
	var by_name: Node = _find_node_by_tokens(_main_world, name_tokens)
	if is_instance_valid(by_name) and by_name is Node3D:
		return by_name as Node3D
	return null


func _has_mesh_descendant(root: Node) -> bool:
	if not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D and (cur as MeshInstance3D).mesh != null:
			return true
		if cur is MultiMeshInstance3D and (cur as MultiMeshInstance3D).multimesh != null:
			return true
		for c: Node in cur.get_children():
			stack.append(c)
	return false


func _disable_shadows_recursive(root: Node) -> void:
	if not is_instance_valid(root):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is GeometryInstance3D:
			(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for c: Node in cur.get_children():
			stack.append(c)


func _stage_showcase_ally_visual(
	asset_id: StringName,
	container_name: String,
	world_pos: Vector3,
	look_target: Vector3,
	yaw_offset_deg: float,
	errs: Array[String],
) -> Node3D:
	if not is_instance_valid(_staging_root):
		errs.append("Viewpoint 09: Staging root missing while mounting %s" % String(asset_id))
		return null

	var visual: Node3D = null
	var reg: Node = get_node_or_null("/root/AssetRegistry")
	if reg != null and reg.has_method(&"instantiate_visual"):
		var inst_var: Variant = reg.call(&"instantiate_visual", asset_id)
		if is_instance_valid(inst_var) and inst_var is Node3D:
			var cand: Node3D = inst_var as Node3D
			if _has_mesh_descendant(cand):
				visual = cand
			else:
				cand.free()

	if visual == null:
		var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
		if ResourceLoader.exists(glb_path) or FileAccess.file_exists(glb_path):
			var glb_res: Resource = ResourceLoader.load(glb_path)
			if glb_res is PackedScene:
				var glb_inst: Node = (glb_res as PackedScene).instantiate()
				if is_instance_valid(glb_inst) and glb_inst is Node3D:
					visual = glb_inst as Node3D
				elif is_instance_valid(glb_inst):
					glb_inst.free()

	if visual == null or not _has_mesh_descendant(visual):
		if is_instance_valid(visual):
			visual.free()
		errs.append("Viewpoint 09: Failed to instantiate visual model for %s" % String(asset_id))
		return null

	var container := Node3D.new()
	container.name = container_name
	_staging_root.add_child(container)
	container.add_child(visual)
	container.global_position = world_pos
	var flat_target := Vector3(look_target.x, world_pos.y, look_target.z)
	if world_pos.distance_squared_to(flat_target) > 1e-4:
		container.look_at(flat_target, Vector3.UP)
	if absf(yaw_offset_deg) > 0.001:
		container.rotate_y(deg_to_rad(yaw_offset_deg))
	container.force_update_transform()
	_disable_shadows_recursive(container)
	_apply_showcase_ally_ssr_hygiene(container)
	return container


func _apply_showcase_ally_ssr_hygiene(root: Node) -> void:
	if not is_instance_valid(root):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.material_override == null:
				for s: int in range(mi.mesh.get_surface_count()):
					var mat: Material = mi.get_active_material(s)
					if mat is StandardMaterial3D:
						var sm: StandardMaterial3D = mat as StandardMaterial3D
						var mlow: String = sm.resource_name.to_lower()
						if (
							sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
							and not sm.emission_enabled
							and sm.roughness < 0.58
							and not mlow.contains("eye")
							and not mlow.contains("lens")
						):
							var dup: StandardMaterial3D = sm.duplicate(false) as StandardMaterial3D
							dup.roughness = 0.58
							mi.set_surface_override_material(s, dup)
		for c: Node in cur.get_children():
			stack.append(c)


func _stage_vp09_resistance_allies(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.78)
	_set_global_shader_param(&"global_corruption_pulse", 0.15)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)
	_dismiss_advisor()

	# 1. Locate canonical Ally_TorqueKowski in-place without relocating any permanent world NPC
	var torque_npc: Node3D = _find_story_ally_npc(&"torque_kowski", ["Ally_TorqueKowski", "StoryAlly_TorqueKowski", "TorqueKowski"])
	var torque_pos: Vector3 = torque_npc.global_position if torque_npc != null else Vector3(249.6, 0.0, -129.0)
	if torque_npc == null:
		print("[VCH][WARN] Viewpoint 09: Canonical Ally_TorqueKowski not found; using fallback coord (249.6, 0.0, -129.0)")
		errs.append("Viewpoint 09: Canonical Ally_TorqueKowski not found in scene tree")

	# 2. Ground Maya at Knoy/BIDC Motor Pool crowd-free zone (3.26m <= 3.45m InteractRay to Torque)
	var maya_pos := Vector3(252.28, 0.00, -130.86)
	var aim_target := Vector3(torque_pos.x, torque_pos.y + 1.38, torque_pos.z)
	var eye_pos: Vector3 = maya_pos + Vector3(0.0, 1.68, 0.0)
	var to_aim: Vector3 = aim_target - eye_pos
	var horiz_dist: float = maxf(Vector2(to_aim.x, to_aim.z).length(), 1e-4)
	var target_yaw: float = atan2(-to_aim.x, -to_aim.z)
	var target_pitch: float = atan2(to_aim.y, horiz_dist)

	var player: Node = null
	if get_tree() != null:
		var grp_p: Node = get_tree().get_first_node_in_group(&"player")
		if is_instance_valid(grp_p) and (not is_instance_valid(_main_world) or _main_world.is_ancestor_of(grp_p)):
			player = grp_p
	if player == null:
		player = _find_node_by_tokens(_main_world, ["Player", "PlayerController"])
	if player == null and ResourceLoader.exists("res://entities/player/Player.tscn"):
		player = _stage_scene("res://entities/player/Player.tscn", maya_pos)

	var fp_cam: Camera3D = null
	if player is Node3D:
		var p3d: Node3D = player as Node3D
		if player.has_method(&"_teleport_jolt_kinematic"):
			player.call(&"_teleport_jolt_kinematic", maya_pos, target_yaw)
		else:
			p3d.global_position = maya_pos
			p3d.rotation.y = target_yaw
		if player is CharacterBody3D:
			(player as CharacterBody3D).velocity = Vector3.ZERO
		if player.has_method(&"get_fp_camera"):
			var cam_var: Variant = player.call(&"get_fp_camera")
			if is_instance_valid(cam_var) and cam_var is Camera3D:
				fp_cam = cam_var as Camera3D
		if fp_cam == null:
			fp_cam = _find_first_camera(player)
		if fp_cam != null:
			if fp_cam.has_method(&"set_mouse_captured"):
				fp_cam.call(&"set_mouse_captured", false)
			if fp_cam.has_method(&"snap_head_height"):
				fp_cam.call(&"snap_head_height", 1.68)
			if fp_cam.has_method(&"set_look_angles"):
				fp_cam.call(&"set_look_angles", target_yaw, target_pitch)
			else:
				fp_cam.look_at(aim_target, Vector3.UP)
			p3d.force_update_transform()
			fp_cam.force_update_transform()

		# Holster/hide Maya's FP weapon rig during the peaceful Knoy safehouse briefing so all 3 allies
		# (including Sable's boots, cargo pants, hip SDR rig & ground contact) read 100% unobstructed.
		var w_rig: Node3D = null
		if player.has_method(&"get_weapon_rig"):
			var rig_var: Variant = player.call(&"get_weapon_rig")
			if is_instance_valid(rig_var) and rig_var is Node3D:
				w_rig = rig_var as Node3D
		if w_rig == null:
			w_rig = player.get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig") as Node3D
		_vp09_weapon_rig = w_rig
		_vp09_fp_cam = fp_cam
		_vp09_prev_weapon_rig_visible = true
		_vp09_prev_fp_viewmodels_visible = true
		if w_rig != null:
			if "_viewmodel_visible" in w_rig:
				_vp09_prev_weapon_rig_visible = bool(w_rig.get("_viewmodel_visible"))
			else:
				_vp09_prev_weapon_rig_visible = w_rig.visible
			if w_rig.has_method(&"set_viewmodel_visible"):
				w_rig.call(&"set_viewmodel_visible", false)
			else:
				w_rig.visible = false
		if fp_cam != null:
			if fp_cam.has_method(&"are_viewmodels_visible"):
				_vp09_prev_fp_viewmodels_visible = bool(fp_cam.call(&"are_viewmodels_visible"))
			if fp_cam.has_method(&"set_viewmodels_visible"):
				fp_cam.call(&"set_viewmodels_visible", false)
		_vp09_weapon_rig_hidden = (w_rig != null or fp_cam != null)

	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if fp_cam != null:
		_set_active_camera(fp_cam)
	else:
		errs.append("Viewpoint 09: Player FirstPersonCamera3D not found")
		_position_calibration_cam(eye_pos, aim_target, 74.0)
		_set_active_camera(_calibration_cam)

	# 3. Orient canonical Torque toward Maya without moving him (original rotation restored in _clear_staging)
	if torque_npc != null:
		_staged_ally_node = torque_npc
		_staged_ally_orig_rot = torque_npc.rotation
		_staged_ally_rot_saved = true
		var torque_face := Vector3(maya_pos.x, torque_pos.y, maya_pos.z)
		if torque_pos.distance_squared_to(torque_face) > 1e-4:
			torque_npc.look_at(torque_face, Vector3.UP)
			torque_npc.force_update_transform()

	# 4. Mount temporary visual showcase instances of Elena Vance (screen-left) & Sable DJ (screen-right)
	# Clean 3-hero semi-circle spaced 1.34-1.35m from Torque, >= 1.48m clear of BIDC_SouthShop wall (X=247.7),
	# spanning unobstructed central/left ~68% viewport head-to-toe with crisp ground contact on Knoy apron.
	_stage_showcase_ally_visual(
		&"npc_elena_vance",
		"VCHPlate09Ally_Elena",
		Vector3(250.60, 0.00, -128.09),
		maya_pos,
		-8.0,
		errs,
	)
	_stage_showcase_ally_visual(
		&"npc_sable_dj",
		"VCHPlate09Ally_Sable",
		Vector3(249.18, 0.00, -130.27),
		maya_pos,
		-14.0,
		errs,
	)

	# 5. Add gentle temporary non-shadow 3100K portrait fill light inside _staging_root (auto-freed in _clear_staging)
	if is_instance_valid(_staging_root):
		var fill := OmniLight3D.new()
		fill.name = "VCHPlate09PortraitFill"
		fill.shadow_enabled = false
		fill.light_color = Color(1.0, 0.835, 0.62, 1.0)
		fill.light_energy = 1.35
		fill.omni_range = 8.5
		fill.omni_attenuation = 1.20
		fill.light_volumetric_fog_energy = 0.0
		_staging_root.add_child(fill)
		fill.global_position = Vector3(251.4, 2.35, -129.9)

	# 6. Sweep Panopticon away & set calm 0-star HUD state (AdvisorPanel dismissed)
	var pano_vp09: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano_vp09 != null:
		if "lock_progress" in pano_vp09:
			pano_vp09.set("lock_progress", 0.0)
		if pano_vp09.has_method(&"set_sweep_angle_deg"):
			pano_vp09.call(&"set_sweep_angle_deg", 220.0)

	_emit_eb(&"player_health_changed", [94.0, 100.0, 65.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(0.0)
	_emit_eb(&"mission_started", [&"M02_grand_theft_boilermaker", "MOTOR POOL BRIEFING", "Meet Torque, Elena & Sable at BIDC Motor Pool"])
	_emit_eb(&"mission_objective_updated", [&"M02_grand_theft_boilermaker", 0, "Meet Torque, Elena & Sable at BIDC Motor Pool", torque_pos])
	_dismiss_advisor()

	# 7. Step physics so Jolt syncs Torque's InteractArea & [E] Talk to Torque Kowski lights up organically
	await _step_physics(3)
	if is_instance_valid(player) and player.has_method(&"_update_interact_hover"):
		player.call(&"_update_interact_hover")

	# 8. Refresh MinimapSubViewport so resistance ally markers render beside Maya
	_refresh_minimap_for_witt()
	await _step_frames(3)
	_refresh_minimap_for_witt()


func _stage_vp10_minigames_ui(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.82)
	_set_global_shader_param(&"global_corruption_pulse", 0.14)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_emit_eb(&"weather_state_changed", [&"wabash_storm", 0.82])

	# Frame the iconic wet-night Purdue Bell Tower rain & SSR backdrop behind the smoked-glass board
	var pano_vp10: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano_vp10 != null:
		if "base_sweep_speed_deg" in pano_vp10 and not _pano_sweep_overridden:
			_orig_pano_sweep_speed = float(pano_vp10.get("base_sweep_speed_deg"))
			_pano_sweep_overridden = true
		if "base_sweep_speed_deg" in pano_vp10:
			pano_vp10.set("base_sweep_speed_deg", 0.0)
		if "lock_progress" in pano_vp10:
			pano_vp10.set("lock_progress", 0.0)
		if pano_vp10.has_method(&"set_sweep_angle_deg"):
			pano_vp10.call(&"set_sweep_angle_deg", 68.0)
		elif "sweep_angle_deg" in pano_vp10:
			pano_vp10.set("sweep_angle_deg", 68.0)

	_position_calibration_cam(Vector3(28.0, 4.2, 48.0), Vector3(0.0, 18.0, 0.0), 66.0)
	_set_active_camera(_calibration_cam)

	_set_hud_visible(true)
	_dismiss_advisor()
	_emit_eb(&"player_health_changed", [92.0, 100.0, 65.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(0.0)
	_emit_eb(&"mission_started", [&"M05_zero_day_lawson", "BOILERKEY 2FA BREACH", "Override Bell Tower Access Relay"])
	_emit_eb(&"mission_objective_updated", [&"M05_zero_day_lawson", 0, "Override Bell Tower Access Relay", Vector3(0.0, 0.0, 0.0)])

	# Locate HUD & live BoilerKey 2FA Breach modal (fallback: dynamic instantiation under _staging_root)
	var hud: Node = null
	if is_instance_valid(_main_world) and _main_world.has_method(&"get_hud"):
		var hud_var: Variant = _main_world.call(&"get_hud")
		if is_instance_valid(hud_var) and hud_var is Node:
			hud = hud_var as Node
	if hud == null:
		hud = _find_node_by_tokens(_main_world, ["HUD", "HUDController"])
	if hud == null and get_tree() != null:
		hud = _find_node_by_tokens(get_tree().root, ["HUD", "HUDController"])

	var modal: Node = null
	if hud != null and hud.has_method(&"get_minigame_modal"):
		var m_var: Variant = hud.call(&"get_minigame_modal", &"boilerkey_breach")
		if is_instance_valid(m_var) and m_var is Node:
			modal = m_var as Node

	if modal == null and is_instance_valid(_staging_root):
		var mg_path: String = "res://ui/minigames/BoilerKeyBreachMinigame.gd"
		if ResourceLoader.exists(mg_path) or FileAccess.file_exists(mg_path):
			var mg_res: Resource = ResourceLoader.load(mg_path)
			if mg_res is Script and (mg_res as Script).can_instantiate():
				var mg_inst: Variant = (mg_res as Script).call(&"new")
				if is_instance_valid(mg_inst) and mg_inst is Control:
					var cl := CanvasLayer.new()
					cl.name = "VCHPlate10OverlayLayer"
					cl.layer = 20
					_staging_root.add_child(cl)
					var ctrl: Control = mg_inst as Control
					ctrl.name = "VCHPlate10BreachModal"
					cl.add_child(ctrl)
					modal = ctrl
				elif is_instance_valid(mg_inst) and mg_inst is Node:
					(mg_inst as Node).free()

	if modal == null:
		errs.append("Viewpoint 10: BoilerKeyBreachMinigame modal unavailable (HUD & fallback failed)")
		return

	_staged_minigame_modal = modal
	if modal.has_method(&"stage_showcase_state"):
		modal.call(&"stage_showcase_state")
	elif modal.has_method(&"open_minigame"):
		modal.call(&"open_minigame", {"tier": 2, "pause_tree": false})
	elif modal is CanvasItem:
		(modal as CanvasItem).visible = true

	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if _using_subviewport:
		_sync_ui_layers_to_subviewport()
	await _step_frames(3)

	if get_tree() != null and get_tree().paused:
		errs.append("Viewpoint 10: SceneTree was paused during showcase (expected get_tree().paused == false)")
		get_tree().paused = false

	if is_instance_valid(modal) and modal is Control:
		var m_ctrl: Control = modal as Control
		if not m_ctrl.visible:
			errs.append("Viewpoint 10: BoilerKeyBreachMinigame modal is not visible after stage_showcase_state()")
		elif modal.has_method(&"is_open") and not bool(modal.call(&"is_open")):
			errs.append("Viewpoint 10: BoilerKeyBreachMinigame modal is_open() returned false after stage_showcase_state()")
		elif m_ctrl.size.x < 100.0 or m_ctrl.size.y < 100.0:
			errs.append("Viewpoint 10: BoilerKeyBreachMinigame modal rect too small (%.1fx%.1f)" % [m_ctrl.size.x, m_ctrl.size.y])


func _find_hud() -> Node:
	if is_instance_valid(_main_world) and _main_world.has_method(&"get_hud"):
		var hud_var: Variant = _main_world.call(&"get_hud")
		if is_instance_valid(hud_var) and hud_var is Node:
			return hud_var as Node
	var hud: Node = _find_node_by_tokens(_main_world, ["HUD", "HUDController"])
	if hud == null and get_tree() != null:
		hud = _find_node_by_tokens(get_tree().root, ["HUD", "HUDController"])
	return hud


func _dismiss_aurelius_banner() -> void:
	var hud: Node = _find_hud()
	var banner: Node = null
	if hud != null and hud.has_method(&"get_aurelius_banner"):
		var b_var: Variant = hud.call(&"get_aurelius_banner")
		if is_instance_valid(b_var) and b_var is Node:
			banner = b_var as Node
	if banner == null:
		banner = _find_node_by_tokens(_main_world, ["AureliusBanner"])
	if banner != null and is_instance_valid(banner):
		if banner.has_method(&"dismiss"):
			banner.call(&"dismiss")
		elif banner is CanvasItem:
			(banner as CanvasItem).visible = false


func _capture_isolated_title_screen_plate() -> Dictionary:
	var vp_id: String = "11_title_screen_editorial"
	var fname: String = "11_title_screen_editorial.png"
	var abs_png: String = _abs_output_dir.path_join(fname)
	var errs: Array[String] = []

	var title_path: String = "res://ui/TitleScreen.tscn"
	if not ResourceLoader.exists(title_path) and not FileAccess.file_exists(title_path):
		errs.append("Viewpoint 11: TitleScreen.tscn missing at %s" % title_path)
	else:
		var title_res: Resource = ResourceLoader.load(title_path)
		if title_res == null or not (title_res is PackedScene):
			errs.append("Viewpoint 11: Failed to load TitleScreen.tscn as PackedScene")
		else:
			_staged_title_screen = (title_res as PackedScene).instantiate()
			if _staged_title_screen == null:
				errs.append("Viewpoint 11: Failed to instantiate TitleScreen.tscn")
			else:
				add_child(_staged_title_screen)
				await _step_frames(6)
				_apply_graphics_preset(_preset)
				await _step_frames(4)
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

				var title_cam: Camera3D = null
				if _staged_title_screen.has_method(&"get_camera"):
					var cam_var: Variant = _staged_title_screen.call(&"get_camera")
					if is_instance_valid(cam_var) and cam_var is Camera3D:
						title_cam = cam_var as Camera3D
				if title_cam == null:
					title_cam = _find_first_camera(_staged_title_screen)
				if title_cam != null:
					_set_active_camera(title_cam)
				else:
					errs.append("Viewpoint 11: TitleScreen Camera3D not found")

				if _using_subviewport:
					_sync_ui_layers_to_subviewport()
					await _step_frames(2)

				# Exercise LoadSlotPanel inside TitleWorkspaceHBox to verify zero overlap, then restore hero landing
				if _staged_title_screen.has_method(&"open_load_panel"):
					_staged_title_screen.call(&"open_load_panel")
					await _step_frames(2)
					var menu_card: Node = _find_node_by_tokens(_staged_title_screen, ["TitleMenuCard"])
					var load_panel: Node = _find_node_by_tokens(_staged_title_screen, ["LoadSlotPanel"])
					if menu_card is Control and load_panel is Control:
						var r_card: Rect2 = (menu_card as Control).get_global_rect()
						var r_load: Rect2 = (load_panel as Control).get_global_rect()
						if not (load_panel as Control).visible:
							errs.append("Viewpoint 11: LoadSlotPanel did not open via open_load_panel()")
						elif r_card.intersects(r_load):
							errs.append("Viewpoint 11: TitleMenuCard %s overlaps LoadSlotPanel %s" % [str(r_card), str(r_load)])
					if _staged_title_screen.has_method(&"close_load_panel"):
						_staged_title_screen.call(&"close_load_panel")
						await _step_frames(2)

	# 1. Convergence frames
	for _i: int in range(_wait_frames):
		await get_tree().process_frame
		_sample_peak_vram()

	# 2. Steady-state benchmark window
	var frame_ms_samples: Array[float] = []
	var prev_us: int = Time.get_ticks_usec()
	var total_us: int = 0
	var last_vram_bytes: int = 0
	var last_tex_bytes: int = 0
	var last_buf_bytes: int = 0
	var last_draw_calls: int = 0
	var last_primitives: int = 0
	var last_objects: int = 0

	for _f: int in range(SAMPLE_FRAMES):
		await get_tree().process_frame
		var now_us: int = Time.get_ticks_usec()
		var dt_us: int = maxi(1, now_us - prev_us)
		prev_us = now_us
		total_us += dt_us
		frame_ms_samples.append(float(dt_us) / 1000.0)

		last_vram_bytes = _sample_peak_vram()
		last_tex_bytes = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
		last_buf_bytes = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)
		last_draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		last_primitives = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		last_objects = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)

	var avg_frame_ms: float = (float(total_us) / float(SAMPLE_FRAMES)) / 1000.0
	var steady_fps: float = (1000.0 / avg_frame_ms) if avg_frame_ms > 0.0 else 0.0
	var engine_fps: float = Performance.get_monitor(Performance.TIME_FPS)

	frame_ms_samples.sort()
	var p95_idx: int = clampi(int(ceil(float(frame_ms_samples.size()) * 0.95)) - 1, 0, frame_ms_samples.size() - 1)
	var p95_frame_ms: float = frame_ms_samples[p95_idx]

	# 3. Synchronized GPU readback
	await RenderingServer.frame_post_draw
	var img: Image = _capture_vp.get_texture().get_image()

	var width: int = 0
	var height: int = 0
	var sanity: Dictionary = {
		"min_luma": 0.0,
		"max_luma": 0.0,
		"mean_luma": 0.0,
		"stddev_luma": 0.0,
		"magenta_ratio": 0.0,
		"valid": false,
		"errors": ["Image readback returned null"],
	}

	if img == null:
		errs.append("Viewport get_image() returned null")
	else:
		width = img.get_width()
		height = img.get_height()
		sanity = _analyze_image_sanity(img)
		if not bool(sanity["valid"]):
			var s_errs: Variant = sanity.get("errors", [])
			if s_errs is Array:
				for se: Variant in (s_errs as Array):
					errs.append(str(se))
		if float(sanity["magenta_ratio"]) > 0.0:
			errs.append("Viewpoint %s: Non-zero magenta/missing-shader pixels (magenta_ratio=%.4f != 0.0)" % [vp_id, float(sanity["magenta_ratio"])])
		var save_err: int = img.save_png(abs_png)
		if save_err != OK:
			errs.append("Failed to save PNG '%s' (err=%d)" % [abs_png, save_err])
		else:
			print("[VCH][SAVED] %s" % abs_png)

	# 4. Tear down isolated TitleScreen cleanly BEFORE instantiating MainWorld
	_active_source_camera = null
	if _using_subviewport and is_instance_valid(_staged_title_screen):
		var tree: SceneTree = get_tree()
		var root_vp: Window = tree.root if tree != null else null
		var erase_ids: Array[int] = []
		for cl_id_var: Variant in _rerouted_canvas_layers.keys():
			var cl_id: int = int(cl_id_var)
			var cl_obj: Object = instance_from_id(cl_id) if (cl_id != 0 and is_instance_id_valid(cl_id)) else null
			if is_instance_valid(cl_obj) and cl_obj is Node and (_staged_title_screen == cl_obj or _staged_title_screen.is_ancestor_of(cl_obj as Node)):
				var entry_var: Variant = _rerouted_canvas_layers[cl_id_var]
				if entry_var is Dictionary:
					_restore_rerouted_canvas_layer(cl_id, entry_var as Dictionary, root_vp)
				erase_ids.append(cl_id)
		for eid: int in erase_ids:
			_rerouted_canvas_layers.erase(eid)
		_restore_reparented_controls()

	if is_instance_valid(_staged_title_screen):
		if _staged_title_screen.get_parent() != null:
			_staged_title_screen.get_parent().remove_child(_staged_title_screen)
		_staged_title_screen.queue_free()
		_staged_title_screen = null
	await _step_frames(3)

	var is_valid: bool = errs.is_empty()
	print("[VCH][VP] id=%s size=%dx%d fps=%.2f vram_mb=%.1f luma=%.3f std=%.3f valid=%s" % [
		vp_id,
		width,
		height,
		steady_fps,
		float(last_vram_bytes) / (1024.0 * 1024.0),
		float(sanity["mean_luma"]),
		float(sanity["stddev_luma"]),
		str(is_valid),
	])
	for e: String in errs:
		print("    -> [VCH][FAIL] %s: %s" % [vp_id, e])

	return {
		"id": vp_id,
		"filename": fname,
		"abs_path": abs_png,
		"width": width,
		"height": height,
		"steady_state_fps": snappedf(steady_fps, 0.01),
		"engine_reported_fps": snappedf(engine_fps, 0.01),
		"avg_frame_ms": snappedf(avg_frame_ms, 0.01),
		"p95_frame_ms": snappedf(p95_frame_ms, 0.01),
		"vram_mb": snappedf(float(last_vram_bytes) / (1024.0 * 1024.0), 0.01),
		"texture_vram_mb": snappedf(float(last_tex_bytes) / (1024.0 * 1024.0), 0.01),
		"buffer_vram_mb": snappedf(float(last_buf_bytes) / (1024.0 * 1024.0), 0.01),
		"draw_calls": last_draw_calls,
		"primitives": last_primitives,
		"objects": last_objects,
		"min_luma": snappedf(float(sanity["min_luma"]), 0.0001),
		"max_luma": snappedf(float(sanity["max_luma"]), 0.0001),
		"mean_luma": snappedf(float(sanity["mean_luma"]), 0.0001),
		"stddev_luma": snappedf(float(sanity["stddev_luma"]), 0.0001),
		"magenta_ratio": snappedf(float(sanity["magenta_ratio"]), 0.0001),
		"valid": is_valid,
		"errors": errs,
	}


func _stage_vp12_hud_full(errs: Array[String]) -> void:
	# Full editorial HUD composition over live rainy blue-hour Bell Tower Plaza:
	# bottom-left 288x200 matte radar + 288x142 vitals dock, frameless top-right stars/objective,
	# frameless bottom-right weapon counter, AureliusBanner, and AdvisorPanel w/ 3D MPFB2 Witt bust.
	_reset_visor_emp_uniforms()
	_set_global_shader_param(&"global_rain_wetness", 0.78)
	_set_global_shader_param(&"global_corruption_pulse", 0.22)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_emit_eb(&"weather_state_changed", [&"wabash_storm", 0.78])
	_set_hud_visible(true)

	var player: Node = null
	if get_tree() != null:
		var grp_p: Node = get_tree().get_first_node_in_group(&"player")
		if is_instance_valid(grp_p) and (not is_instance_valid(_main_world) or _main_world.is_ancestor_of(grp_p)):
			player = grp_p
	if player == null:
		player = _find_node_by_tokens(_main_world, ["Player", "PlayerController"])

	var fp_cam: Camera3D = null
	if player is Node3D:
		var p3d: Node3D = player as Node3D
		p3d.global_position = Vector3(36.0, 0.15, 42.0)
		p3d.look_at(Vector3(0.0, 0.15, 0.0), Vector3.UP)
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", &"lorentz_railgun")
			gs.call(&"unlock_weapon", &"coil_nailer_2k1")
		var rig: Node = _find_node_by_tokens(player, ["WeaponRig", "weapon_rig"])
		var whost: Node = rig if rig != null else player
		for m: StringName in [&"equip_weapon", &"select_weapon", &"switch_weapon"]:
			if whost.has_method(m):
				whost.call(m, &"lorentz_railgun")
				break
		fp_cam = _find_first_camera(player)
		if fp_cam != null:
			fp_cam.look_at(Vector3(0.0, 14.0, 0.0), Vector3.UP)

	if fp_cam != null:
		_set_active_camera(fp_cam)
	else:
		_position_calibration_cam(Vector3(36.0, 1.78, 42.0), Vector3(0.0, 14.0, 0.0), 74.0)
		_set_active_camera(_calibration_cam)

	var pano: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano != null:
		if "lock_progress" in pano:
			pano.set("lock_progress", 0.0)
		if pano.has_method(&"set_sweep_angle_deg"):
			pano.call(&"set_sweep_angle_deg", 65.0)

	_emit_eb(&"player_health_changed", [86.0, 100.0, 65.0])
	_emit_eb(&"cyber_ram_changed", [10.0, 12.0])
	_emit_eb(&"quickhack_selected", [&"hack_short_circuit", 2.0])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_set_staged_heat_score(340.0)
	_emit_eb(&"mission_started", [&"M01_dead_week_wakeup", "DEAD WEEK WAKEUP", "Reach Knoy/BIDC Garage and consult Prof. Witt"])
	_emit_eb(&"mission_objective_updated", [&"M01_dead_week_wakeup", 0, "Reach Knoy/BIDC Garage and consult Prof. Witt", Vector3(250.0, 0.0, -140.0)])
	_emit_eb(&"aurelius_broadcast", [
		"AURELIUS PA",
		"West Lafayette curfew remains active across Bell Tower Plaza. Present BoilerKey credentials at WALC.",
		2,
		18.0,
	])
	_emit_eb(&"advisor_message", [
		&"professor_witt",
		&"encouraging",
		"Stay sharp, Maya. Keep out of the Bell Tower sweep and use Blue-Light Callboxes to clear your Academic Probation heat.",
		&"witt_m01_wakeup",
		18.0,
	])

	_refresh_minimap_for_witt()
	await _step_frames(3)
	_refresh_minimap_for_witt()

	var hud: Node = _find_hud()
	var banner: Node = hud.call(&"get_aurelius_banner") if (hud != null and hud.has_method(&"get_aurelius_banner")) else _find_node_by_tokens(_main_world, ["AureliusBanner"])
	if banner == null or not (banner is CanvasItem) or not (banner as CanvasItem).visible:
		errs.append("Viewpoint 12: AureliusBanner is not visible")

	var adv_panel: Node = _find_node_by_tokens(_main_world, ["AdvisorPanel", "advisor_panel"])
	if adv_panel == null and get_tree() != null:
		adv_panel = _find_node_by_tokens(get_tree().root, ["AdvisorPanel", "advisor_panel"])
	if adv_panel != null:
		if adv_panel is CanvasItem:
			(adv_panel as CanvasItem).visible = true
		var has_portrait_tex: bool = false
		var stack: Array[Node] = [adv_panel]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is TextureRect and (cur as TextureRect).texture != null:
				has_portrait_tex = true
				break
			for c: Node in cur.get_children():
				stack.append(c)
		if not has_portrait_tex:
			errs.append("Viewpoint 12: AdvisorPanel TextureRect.texture is null")
	else:
		errs.append("Viewpoint 12: AdvisorPanel not found in scene tree")


func _stage_vp13_menus_overlay(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_dismiss_advisor()
	_dismiss_aurelius_banner()
	_set_global_shader_param(&"global_rain_wetness", 0.80)
	_set_global_shader_param(&"global_corruption_pulse", 0.16)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_emit_eb(&"weather_state_changed", [&"wabash_storm", 0.80])
	_set_hud_visible(true)

	_position_calibration_cam(Vector3(-34.0, 6.8, 52.0), Vector3(0.0, 22.0, 0.0), 64.0)
	_set_active_camera(_calibration_cam)

	var hud: Node = _find_hud()
	var menus: Node = hud.call(&"get_menus_overlay") if (hud != null and hud.has_method(&"get_menus_overlay")) else _find_node_by_tokens(_main_world, ["MenusOverlay"])
	if menus == null or not (menus is Control):
		errs.append("Viewpoint 13: MenusOverlay unavailable")
		return

	_staged_menus_overlay = menus
	# First verify Pause tab + embedded GraphicsMenu cleanly
	if menus.has_method(&"open_pause"):
		menus.call(&"open_pause")
	if get_tree() != null:
		get_tree().paused = false
	var pause_gfx_btn: Node = _find_node_by_tokens(menus, ["PauseGraphicsButton"])
	if pause_gfx_btn is Button:
		(pause_gfx_btn as Button).emit_signal(&"pressed")
		await _step_frames(2)
		var emb_gfx: Node = _find_node_by_tokens(menus, ["GraphicsMenu"])
		if emb_gfx == null or not (emb_gfx is Control) or not (emb_gfx as Control).visible:
			errs.append("Viewpoint 13: Embedded GraphicsMenu did not open via PauseGraphicsButton")

	# Switch cleanly to Activities & Minigames editorial tab for full-sheet capture
	if menus.has_method(&"open_activities"):
		menus.call(&"open_activities")
	if get_tree() != null:
		get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if _using_subviewport:
		_sync_ui_layers_to_subviewport()
	await _step_frames(3)

	var m_ctrl: Control = menus as Control
	if not m_ctrl.visible or m_ctrl.size.x < 200.0 or m_ctrl.size.y < 200.0:
		errs.append("Viewpoint 13: MenusOverlay not visible or undersized (%.1fx%.1f)" % [m_ctrl.size.x, m_ctrl.size.y])


func _stage_vp14_story_ally_modal(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_dismiss_advisor()
	_dismiss_aurelius_banner()
	_set_global_shader_param(&"global_rain_wetness", 0.72)
	_set_global_shader_param(&"global_corruption_pulse", 0.14)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)

	_position_calibration_cam(Vector3(24.0, 4.0, -118.0), Vector3(14.0, 7.0, -164.0), 62.0)
	_set_active_camera(_calibration_cam)

	var hud: Node = _find_hud()
	if hud == null or not hud.has_method(&"open_npc_modal"):
		errs.append("Viewpoint 14: HUD.open_npc_modal() unavailable")
		return

	var opened: bool = bool(hud.call(&"open_npc_modal", {
		"ally_id": &"elena_vance",
		"pause_tree": false,
	}))
	if not opened:
		errs.append("Viewpoint 14: HUD.open_npc_modal() returned false for elena_vance")
		return

	var modal: Node = _find_node_by_tokens(hud, ["StoryAllyModal"])
	if modal == null:
		modal = _find_node_by_tokens(_main_world, ["StoryAllyModal"])
	_staged_story_ally_modal = modal
	if get_tree() != null:
		get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if _using_subviewport:
		_sync_ui_layers_to_subviewport()
	await _step_frames(3)

	if not (modal is Control) or not (modal as Control).visible:
		errs.append("Viewpoint 14: StoryAllyModal not visible for Elena Vance")
	elif (modal as Control).size.x < 200.0 or (modal as Control).size.y < 200.0:
		errs.append("Viewpoint 14: StoryAllyModal rect too small (%.1fx%.1f)" % [(modal as Control).size.x, (modal as Control).size.y])


func _stage_vp15_graphics_menu(errs: Array[String]) -> void:
	_reset_visor_emp_uniforms()
	_dismiss_advisor()
	_dismiss_aurelius_banner()
	_set_global_shader_param(&"global_rain_wetness", 0.80)
	_set_global_shader_param(&"global_corruption_pulse", 0.18)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))
	_emit_eb(&"hack_mode_toggled", [false])
	_set_hud_visible(true)

	_position_calibration_cam(Vector3(28.0, 4.2, 48.0), Vector3(0.0, 18.0, 0.0), 66.0)
	_set_active_camera(_calibration_cam)

	var hud: Node = _find_hud()
	var gfx: Node = hud.call(&"get_graphics_menu") if (hud != null and hud.has_method(&"get_graphics_menu")) else _find_node_by_tokens(_main_world, ["GraphicsMenu"])
	if gfx == null or not (gfx is Control):
		errs.append("Viewpoint 15: Standalone GraphicsMenu unavailable")
		return

	_staged_graphics_menu = gfx
	if gfx.has_method(&"open_menu"):
		gfx.call(&"open_menu")
	else:
		(gfx as Control).visible = true
	if get_tree() != null:
		get_tree().paused = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if _using_subviewport:
		_sync_ui_layers_to_subviewport()
	await _step_frames(3)

	var g_ctrl: Control = gfx as Control
	if not g_ctrl.visible or g_ctrl.size.x < 200.0 or g_ctrl.size.y < 200.0:
		errs.append("Viewpoint 15: GraphicsMenu not visible or undersized (%.1fx%.1f)" % [g_ctrl.size.x, g_ctrl.size.y])
	else:
		var found_64: bool = false
		var found_4096: bool = false
		var stack: Array[Node] = [g_ctrl]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if cur is Label:
				var txt: String = (cur as Label).text
				if txt.contains("64³"):
					found_64 = true
				if txt.contains("4096²"):
					found_4096 = true
			elif cur is Button:
				var btxt: String = (cur as Button).text
				if btxt.contains("64³"):
					found_64 = true
				if btxt.contains("4096²"):
					found_4096 = true
			for c: Node in cur.get_children():
				stack.append(c)
		if not found_64 or not found_4096:
			errs.append("Viewpoint 15: GraphicsMenu preset labels missing 64³ (%s) or 4096² (%s)" % [str(found_64), str(found_4096)])


func _viewpoint_error_count(vp: Dictionary) -> int:
	var ev: Variant = vp.get("errors", [])
	if ev is Array:
		return (ev as Array).size()
	return 0


func _merge_existing_content_telemetry(
	tel_path: String,
	fresh_vps: Array[Dictionary],
	cur_peak_vram_mb: float,
) -> Dictionary:
	if not FileAccess.file_exists(tel_path):
		return {"merged": false}
	var rf: FileAccess = FileAccess.open(tel_path, FileAccess.READ)
	if rf == null:
		return {"merged": false}
	var raw_txt: String = rf.get_as_text()
	rf.close()
	if raw_txt.strip_edges().is_empty():
		return {"merged": false}

	var parser := JSON.new()
	if parser.parse(raw_txt) != OK or not (parser.data is Dictionary):
		return {"merged": false}
	var existing: Dictionary = parser.data as Dictionary
	if str(existing.get("preset", "")).to_upper() != _preset.to_upper():
		return {"merged": false}
	var existing_vps_var: Variant = existing.get("viewpoints", [])
	if not (existing_vps_var is Array):
		return {"merged": false}

	var by_id: Dictionary = {}
	var allowed_ids: Array[String] = [
		"09_resistance_allies_3d_npcs",
		"10_minigames_ui_showcase",
	]
	var kept_sibling: bool = false
	for evp_var: Variant in (existing_vps_var as Array):
		if not (evp_var is Dictionary):
			continue
		var evp: Dictionary = evp_var as Dictionary
		var eid: String = str(evp.get("id", ""))
		if allowed_ids.has(eid):
			by_id[eid] = evp

	var fresh_ids: Dictionary = {}
	for fvp: Dictionary in fresh_vps:
		var fid: String = str(fvp.get("id", ""))
		if not fid.is_empty():
			fresh_ids[fid] = true
			by_id[fid] = fvp

	for k_var: Variant in by_id.keys():
		if not fresh_ids.has(str(k_var)):
			kept_sibling = true
			break
	if not kept_sibling:
		return {"merged": false}

	var merged_vps: Array[Dictionary] = []
	for k_var: Variant in by_id.keys():
		var entry_var: Variant = by_id[k_var]
		if entry_var is Dictionary:
			merged_vps.append(entry_var as Dictionary)
	merged_vps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("id", "")) < str(b.get("id", ""))
	)

	var fps_sum: float = 0.0
	var ms_sum: float = 0.0
	var min_fps: float = 999999.0
	var peak_mb: float = maxf(cur_peak_vram_mb, float(existing.get("peak_vram_mb", 0.0)))
	var all_valid: bool = not merged_vps.is_empty()
	var zero_magenta: bool = true
	var zero_errors: bool = true
	for vp: Dictionary in merged_vps:
		var sfps: float = float(vp.get("steady_state_fps", 0.0))
		var ams: float = float(vp.get("avg_frame_ms", 0.0))
		var vmb: float = float(vp.get("vram_mb", 0.0))
		fps_sum += sfps
		ms_sum += ams
		if sfps < min_fps:
			min_fps = sfps
		if vmb > peak_mb:
			peak_mb = vmb
		if not bool(vp.get("valid", false)):
			all_valid = false
		if float(vp.get("magenta_ratio", 0.0)) > 0.0:
			zero_magenta = false
		if _viewpoint_error_count(vp) > 0:
			zero_errors = false

	var count_vp: int = maxi(1, merged_vps.size())
	var has_vp09: bool = by_id.has("09_resistance_allies_3d_npcs")
	var has_vp10: bool = by_id.has("10_minigames_ui_showcase")
	var merged_mode: String = "content_showcase" if (has_vp09 and has_vp10) else (
		"allies_showcase" if has_vp09 else "minigames_showcase"
	)

	return {
		"merged": true,
		"mode": merged_mode,
		"viewpoints": merged_vps,
		"steady_state_fps": fps_sum / float(count_vp),
		"min_viewpoint_fps": min_fps if not merged_vps.is_empty() else 0.0,
		"avg_frame_ms": ms_sum / float(count_vp),
		"peak_vram_mb": peak_mb,
		"all_captures_valid": all_valid,
		"zero_magenta_pass": zero_magenta,
		"zero_errors_pass": zero_errors,
	}


# =============================================================================
# Pixel Luma / Variance Sanity Analysis (64x36 Grid)
# =============================================================================

func _analyze_image_sanity(img: Image) -> Dictionary:
	var errs: Array[String] = []
	var w: int = img.get_width()
	var h: int = img.get_height()
	if Vector2i(w, h) != TARGET_SIZE:
		errs.append("Image resolution %dx%d != required 2560x1440" % [w, h])

	var min_luma: float = 1.0
	var max_luma: float = 0.0
	var sum_luma: float = 0.0
	var sum_sq: float = 0.0
	var magenta_hits: int = 0
	var n: int = 0

	var step_x: int = maxi(1, int(floor(float(w) / 64.0)))
	var step_y: int = maxi(1, int(floor(float(h) / 36.0)))
	var start_x: int = int(floor(float(step_x) / 2.0))
	var start_y: int = int(floor(float(step_y) / 2.0))

	var y: int = start_y
	while y < h:
		var x: int = start_x
		while x < w:
			var c: Color = img.get_pixel(x, y)
			var luma: float = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			if luma < min_luma:
				min_luma = luma
			if luma > max_luma:
				max_luma = luma
			sum_luma += luma
			sum_sq += luma * luma
			if c.r > 0.85 and c.g < 0.15 and c.b > 0.85:
				magenta_hits += 1
			n += 1
			x += step_x
		y += step_y

	var mean_luma: float = (sum_luma / float(n)) if n > 0 else 0.0
	var variance: float = maxf(0.0, (sum_sq / float(n)) - (mean_luma * mean_luma)) if n > 0 else 0.0
	var stddev_luma: float = sqrt(variance)
	var magenta_ratio: float = (float(magenta_hits) / float(n)) if n > 0 else 0.0

	if mean_luma < 0.01:
		errs.append("Frame appears pitch-black (mean_luma=%.5f < 0.01)" % mean_luma)
	if mean_luma > 0.99:
		errs.append("Frame appears blown-out white (mean_luma=%.5f > 0.99)" % mean_luma)
	if stddev_luma < 0.005:
		errs.append("Frame appears uniform/unrendered (stddev_luma=%.5f < 0.005)" % stddev_luma)
	if magenta_ratio > 0.25:
		errs.append("Frame exhibits excessive magenta/missing-shader pixels (magenta_ratio=%.4f > 0.25)" % magenta_ratio)

	return {
		"min_luma": min_luma,
		"max_luma": max_luma,
		"mean_luma": mean_luma,
		"stddev_luma": stddev_luma,
		"magenta_ratio": magenta_ratio,
		"valid": errs.is_empty(),
		"errors": errs,
	}


# =============================================================================
# Helpers (Telemetry, Shaders, Presets, Cleanup, CLI)
# =============================================================================

func _sample_peak_vram() -> int:
	var rs_bytes: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	var perf_bytes: int = int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
	var vram_bytes: int = maxi(rs_bytes, perf_bytes)
	if vram_bytes > _peak_vram_bytes:
		_peak_vram_bytes = vram_bytes
	return vram_bytes


func _apply_graphics_preset(preset_name: String) -> void:
	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if gpm == null:
		print("[VCH][WARN] GraphicsPresetManager autoload not found")
		return

	var preset_int: int = 0
	if preset_name == "HIGH":
		preset_int = 1
	elif preset_name == "LAPTOP":
		preset_int = 2

	for mname: StringName in [&"apply_preset", &"set_preset", &"apply_graphics_preset"]:
		if not gpm.has_method(mname):
			continue
		var arg_type: int = _get_first_arg_type(gpm, mname)
		if arg_type == TYPE_INT:
			gpm.call(mname, preset_int)
		elif arg_type == TYPE_STRING_NAME:
			gpm.call(mname, StringName(preset_name))
		else:
			gpm.call(mname, preset_name)
		return


func _get_first_arg_type(obj: Variant, method_name: StringName) -> int:
	if not is_instance_valid(obj) or not (obj is Object):
		return TYPE_NIL
	var target: String = String(method_name)
	for info: Dictionary in (obj as Object).get_method_list():
		if str(info.get("name", "")) == target:
			var args: Variant = info.get("args", [])
			if args is Array and not (args as Array).is_empty():
				var first: Variant = (args as Array)[0]
				if first is Dictionary:
					return int((first as Dictionary).get("type", TYPE_NIL))
	return TYPE_NIL


func _set_global_shader_param(param_name: StringName, val: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/" + String(param_name)):
		RenderingServer.global_shader_parameter_set(param_name, val)


func _pin_visor_emp_uniforms() -> void:
	_set_global_shader_param(&"global_corruption_pulse", 0.85)
	_set_global_shader_param(&"global_emp_wave", Vector4(0.0, 23.0, 0.0, 14.0))
	var mat: ShaderMaterial = _find_visor_shader_material()
	if mat != null:
		mat.set_shader_parameter(&"hack_mode_blend", 0.85)
		mat.set_shader_parameter(&"emp_progress", 0.44)
		mat.set_shader_parameter(&"emp_screen_uv", Vector2(0.5, 0.52))
		mat.set_shader_parameter(&"damage_trauma", 0.0)


func _reset_visor_emp_uniforms() -> void:
	var hud: Node = _find_node_by_tokens(_main_world, ["HUD", "HUDController"])
	if hud == null and get_tree() != null:
		hud = _find_node_by_tokens(get_tree().root, ["HUD", "HUDController"])
	if hud != null:
		if hud.has_method(&"_reset_visor_uniforms"):
			hud.call(&"_reset_visor_uniforms")
		if hud.has_method(&"_sync_visor_postfx_visibility"):
			hud.call(&"_sync_visor_postfx_visibility")
	var mat: ShaderMaterial = _find_visor_shader_material()
	if mat != null:
		mat.set_shader_parameter(&"hack_mode_blend", 0.0)
		mat.set_shader_parameter(&"emp_progress", 0.0)
		mat.set_shader_parameter(&"damage_trauma", 0.0)


func _set_staged_heat_score(score: float) -> void:
	var clamped: float = clampf(score, 0.0, 1000.0)
	var cd: Node = get_node_or_null("/root/CampusDirector")
	if cd != null and cd.has_method(&"set_heat_score"):
		cd.call(&"set_heat_score", clamped)
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", clamped)
		return
	var stars: int = 0
	if clamped >= 950.0:
		stars = 5
	elif clamped >= 700.0:
		stars = 4
	elif clamped >= 500.0:
		stars = 3
	elif clamped >= 250.0:
		stars = 2
	elif clamped >= 100.0:
		stars = 1
	_emit_eb(&"heat_level_changed", [stars, clamped])


func _park_idle_player_safely() -> void:
	if get_tree() == null:
		return
	var p: Node = get_tree().get_first_node_in_group(&"player")
	if is_instance_valid(p) and p is Node3D:
		(p as Node3D).global_position = Vector3(145.0, 0.20, -155.0)
		if p is CharacterBody3D:
			(p as CharacterBody3D).velocity = Vector3.ZERO


func _find_visor_shader_material() -> ShaderMaterial:
	var tree: SceneTree = get_tree()
	if tree == null or not is_instance_valid(tree.root):
		return null
	var stack: Array[Node] = [tree.root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is CanvasItem:
			var m: Material = (cur as CanvasItem).material
			if m is ShaderMaterial:
				var sm: ShaderMaterial = m as ShaderMaterial
				if sm.shader != null and sm.shader.resource_path.to_lower().contains("tactical_visor_postfx"):
					return sm
		for c: Node in cur.get_children():
			stack.append(c)
	return null


func _set_hud_visible(vis: bool) -> void:
	var hud: Node = _find_node_by_tokens(_main_world, ["HUD", "HUDController"])
	if hud == null:
		hud = _find_node_by_tokens(get_tree().root, ["HUD", "HUDController"])
	if hud != null:
		if hud is CanvasLayer:
			(hud as CanvasLayer).visible = vis
		elif hud is CanvasItem:
			(hud as CanvasItem).visible = vis


func _dismiss_advisor() -> void:
	_emit_eb(&"advisor_dismissed", [])
	var adv_panel: Node = _find_node_by_tokens(_main_world, ["AdvisorPanel", "advisor_panel"])
	if adv_panel == null:
		adv_panel = _find_node_by_tokens(get_tree().root, ["AdvisorPanel", "advisor_panel"])
	if adv_panel is CanvasItem:
		(adv_panel as CanvasItem).visible = false


func _emit_eb(sig_name: StringName, args: Array) -> void:
	var eb: Node = get_node_or_null("/root/EventBus")
	if eb == null or not eb.has_signal(sig_name):
		return
	var call_args: Array = [sig_name]
	call_args.append_array(args)
	eb.callv(&"emit_signal", call_args)


func _position_calibration_cam(pos: Vector3, look_target: Vector3, fov_deg: float) -> void:
	if not is_instance_valid(_calibration_cam):
		return
	_calibration_cam.fov = fov_deg
	_calibration_cam.global_position = pos
	_calibration_cam.look_at(look_target, Vector3.UP)


func _stage_scene(res_path: String, world_pos: Vector3) -> Node:
	if not is_instance_valid(_staging_root):
		return null
	if not ResourceLoader.exists(res_path) and not FileAccess.file_exists(res_path):
		return null
	var res: Resource = ResourceLoader.load(res_path)
	if res == null or not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if inst == null:
		return null
	_staging_root.add_child(inst)
	if not is_instance_valid(inst):
		return null
	if inst is Node3D:
		(inst as Node3D).global_position = world_pos
	return inst


func _clear_staging() -> void:
	# 0. Close any staged modals/overlays & restore canonical ally orientation cleanly so zero UI/world residue remains
	if is_instance_valid(_staged_minigame_modal):
		if _staged_minigame_modal.has_method(&"close_modal"):
			_staged_minigame_modal.call(&"close_modal")
		elif _staged_minigame_modal is CanvasItem:
			(_staged_minigame_modal as CanvasItem).visible = false
	_staged_minigame_modal = null

	if is_instance_valid(_staged_menus_overlay):
		if _staged_menus_overlay.has_method(&"close_menu"):
			_staged_menus_overlay.call(&"close_menu")
		elif _staged_menus_overlay is CanvasItem:
			(_staged_menus_overlay as CanvasItem).visible = false
	_staged_menus_overlay = null

	if is_instance_valid(_staged_story_ally_modal):
		if _staged_story_ally_modal.has_method(&"close_modal"):
			_staged_story_ally_modal.call(&"close_modal")
		elif _staged_story_ally_modal is CanvasItem:
			(_staged_story_ally_modal as CanvasItem).visible = false
	_staged_story_ally_modal = null

	if is_instance_valid(_staged_graphics_menu):
		if _staged_graphics_menu.has_method(&"close_menu"):
			_staged_graphics_menu.call(&"close_menu")
		elif _staged_graphics_menu is CanvasItem:
			(_staged_graphics_menu as CanvasItem).visible = false
	_staged_graphics_menu = null

	_dismiss_aurelius_banner()
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false
	if DisplayServer.get_name().to_lower() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if _staged_ally_rot_saved:
		if is_instance_valid(_staged_ally_node) and _staged_ally_node.is_inside_tree():
			_staged_ally_node.rotation = _staged_ally_orig_rot
			_staged_ally_node.force_update_transform()
		_staged_ally_node = null
		_staged_ally_orig_rot = Vector3.ZERO
		_staged_ally_rot_saved = false

	if _vp09_weapon_rig_hidden:
		if is_instance_valid(_vp09_weapon_rig):
			if _vp09_weapon_rig.has_method(&"set_viewmodel_visible"):
				_vp09_weapon_rig.call(&"set_viewmodel_visible", _vp09_prev_weapon_rig_visible)
			else:
				_vp09_weapon_rig.visible = _vp09_prev_weapon_rig_visible
		if is_instance_valid(_vp09_fp_cam) and _vp09_fp_cam.has_method(&"set_viewmodels_visible"):
			_vp09_fp_cam.call(&"set_viewmodels_visible", _vp09_prev_fp_viewmodels_visible)
		_vp09_weapon_rig = null
		_vp09_fp_cam = null
		_vp09_prev_weapon_rig_visible = true
		_vp09_prev_fp_viewmodels_visible = true
		_vp09_weapon_rig_hidden = false

	# 1. Emit vehicle_exited while staged vehicle is still valid & in tree so VP06/VP07 have zero leaked vehicle HUD
	if is_instance_valid(_staged_vehicle) and _staged_vehicle.is_inside_tree():
		_emit_eb(&"vehicle_exited", [_staged_vehicle, _staged_vehicle.global_position])
	_staged_vehicle = null

	# 2. Drop _active_source_camera if it lives inside _staging_root so _process() never reads a detached Camera3D
	if not is_instance_valid(_active_source_camera):
		_active_source_camera = null
	elif is_instance_valid(_staging_root) and (_active_source_camera == _staging_root or _staging_root.is_ancestor_of(_active_source_camera)):
		_active_source_camera = null

	# 3. Restore & unhook staged (and prune dead) CanvasLayers BEFORE detaching Controls or _staging_root children
	var tree: SceneTree = get_tree()
	var root_vp: Window = tree.root if tree != null else null
	var erase_cl_ids: Array[int] = []
	for cl_id_var: Variant in _rerouted_canvas_layers.keys():
		var cl_id: int = int(cl_id_var)
		var entry_var: Variant = _rerouted_canvas_layers[cl_id_var]
		if not (entry_var is Dictionary):
			erase_cl_ids.append(cl_id)
			continue
		var entry: Dictionary = entry_var as Dictionary
		if cl_id == 0 or not is_instance_id_valid(cl_id):
			erase_cl_ids.append(cl_id)
			continue
		var cl_obj: Object = instance_from_id(cl_id)
		if not (is_instance_valid(cl_obj) and cl_obj is CanvasLayer):
			erase_cl_ids.append(cl_id)
			continue
		var is_staged: bool = bool(entry.get("from_staging", false))
		if not is_staged and is_instance_valid(_staging_root) and _staging_root.is_ancestor_of(cl_obj as Node):
			is_staged = true
		if is_staged:
			_restore_rerouted_canvas_layer(cl_id, entry, root_vp)
			erase_cl_ids.append(cl_id)
	for sid: int in erase_cl_ids:
		_rerouted_canvas_layers.erase(sid)

	# 4. Detach & free bare Controls reparented from _staging_root onto _ui_proxy_layer; prune dead non-staging records
	var kept_controls: Array[Dictionary] = []
	for rec: Dictionary in _reparented_controls:
		var ctrl_id: int = int(rec.get("ctrl_id", 0))
		var from_staging: bool = bool(rec.get("from_staging", false))
		if from_staging:
			if ctrl_id != 0 and is_instance_id_valid(ctrl_id):
				var ctrl_obj: Object = instance_from_id(ctrl_id)
				if is_instance_valid(ctrl_obj) and ctrl_obj is Control:
					var ctrl: Control = ctrl_obj as Control
					var cur_parent: Node = ctrl.get_parent()
					if is_instance_valid(cur_parent):
						cur_parent.remove_child(ctrl)
					if not ctrl.is_queued_for_deletion():
						ctrl.queue_free()
		elif ctrl_id != 0 and is_instance_id_valid(ctrl_id):
			kept_controls.append(rec)
	_reparented_controls = kept_controls

	# 5. Detach each staged child via remove_child() BEFORE queue_free() so same-frame _sync_ui_layers_to_subviewport()
	#    never re-traverses queued-for-deletion nodes and NOTIFICATION_EXIT_TREE completes cleanly right now.
	if is_instance_valid(_staging_root):
		var staged_children: Array[Node] = []
		staged_children.assign(_staging_root.get_children())
		for c: Node in staged_children:
			if is_instance_valid(c):
				if c.get_parent() == _staging_root:
					_staging_root.remove_child(c)
				if not c.is_queued_for_deletion():
					c.queue_free()

	# 6. Strict cross-viewpoint state isolation (CampusDirector, GameState, PanopticonEye, VisorPostFX, idle Player)
	var cd: Node = get_node_or_null("/root/CampusDirector")
	if cd != null and cd.has_method(&"reset_director"):
		cd.call(&"reset_director")
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		if gs.has_method(&"set_health"):
			gs.call(&"set_health", 100.0)
		elif "health" in gs:
			gs.set("health", 100.0)
		if "armor" in gs:
			gs.set("armor", 65.0)
		if gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", 0.0)
		elif "heat_stars" in gs:
			gs.set("heat_stars", 0)
		if "panopticon_lock_progress" in gs:
			gs.set("panopticon_lock_progress", 0.0)
	var pano: Node = _find_node_by_tokens(_main_world, ["PanopticonEyeController"])
	if pano != null:
		if _pano_sweep_overridden and "base_sweep_speed_deg" in pano:
			pano.set("base_sweep_speed_deg", _orig_pano_sweep_speed)
			_pano_sweep_overridden = false
		if "lock_progress" in pano:
			pano.set("lock_progress", 0.0)
	_emit_eb(&"boss_health_changed", ["", 0.0, 4200.0, 0.0, 800.0, 1])
	_emit_eb(&"panopticon_lock_changed", [false, 0.0])
	_reset_visor_emp_uniforms()
	_park_idle_player_safely()


func _freeze_physics_recursive(root: Variant) -> void:
	if not is_instance_valid(root) or not (root is Node):
		return
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is RigidBody3D:
			var rb: RigidBody3D = cur as RigidBody3D
			rb.freeze = true
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		elif cur is CharacterBody3D:
			var cb: CharacterBody3D = cur as CharacterBody3D
			cb.velocity = Vector3.ZERO
			cb.set_physics_process(false)
			cb.set_process(false)
		for c: Node in cur.get_children():
			stack.append(c)


func _find_node_by_tokens(root: Variant, tokens: Array[String]) -> Node:
	if not is_instance_valid(root) or not (root is Node):
		return null
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		var nlow: String = cur.name.to_lower()
		for tok: String in tokens:
			if nlow.contains(tok.to_lower()):
				return cur
		var children: Array[Node] = cur.get_children()
		for i: int in range(children.size() - 1, -1, -1):
			stack.append(children[i])
	return null


func _find_first_camera(root: Variant) -> Camera3D:
	if not is_instance_valid(root) or not (root is Node):
		return null
	var fallback_subvp_cam: Camera3D = null
	var stack: Array[Node] = [root as Node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is SubViewport:
			if fallback_subvp_cam == null:
				var sub_stack: Array[Node] = [cur]
				while not sub_stack.is_empty():
					var sc: Node = sub_stack.pop_back()
					if not is_instance_valid(sc):
						continue
					if sc is Camera3D:
						fallback_subvp_cam = sc as Camera3D
						break
					var sch: Array[Node] = sc.get_children()
					for j: int in range(sch.size() - 1, -1, -1):
						sub_stack.append(sch[j])
			continue
		if cur is Camera3D:
			return cur as Camera3D
		var children: Array[Node] = cur.get_children()
		for i: int in range(children.size() - 1, -1, -1):
			stack.append(children[i])
	return fallback_subvp_cam


func _step_frames(count: int) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for _i: int in range(maxi(0, count)):
		await tree.process_frame


func _step_physics(count: int) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for _i: int in range(maxi(0, count)):
		await tree.physics_frame


func _parse_cli_args(args: PackedStringArray) -> Dictionary:
	var preset: String = "RTX_ULTRA"
	var out_dir: String = "qa_captures"
	var poc: bool = false
	var witt_showcase: bool = false
	var allies_showcase: bool = false
	var minigames_showcase: bool = false
	var ui_remaster_showcase: bool = false
	var wf: int = 48
	var wf_explicit: bool = false
	var use_subvp: bool = false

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
		elif raw == "--poc-mode":
			poc = true
			i += 1
		elif raw == "--witt-showcase":
			witt_showcase = true
			i += 1
		elif raw == "--allies-showcase":
			allies_showcase = true
			i += 1
		elif raw == "--minigames-showcase":
			minigames_showcase = true
			i += 1
		elif raw == "--ui-remaster-showcase":
			ui_remaster_showcase = true
			i += 1
		elif raw == "--use-subviewport":
			use_subvp = true
			i += 1
		elif raw == "--wait-frames":
			if i + 1 >= args.size() or not args[i + 1].strip_edges().is_valid_int():
				return {"ok": false, "error": "Invalid integer value after --wait-frames"}
			wf = args[i + 1].strip_edges().to_int()
			wf_explicit = true
			i += 2
		elif raw.begins_with("--wait-frames="):
			var vstr: String = raw.substr(14).strip_edges()
			if not vstr.is_valid_int():
				return {"ok": false, "error": "Invalid integer value for --wait-frames=%s" % vstr}
			wf = vstr.to_int()
			wf_explicit = true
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
		"poc_mode": poc,
		"witt_showcase": witt_showcase,
		"allies_showcase": allies_showcase,
		"minigames_showcase": minigames_showcase,
		"ui_remaster_showcase": ui_remaster_showcase,
		"wait_frames": wf,
		"wait_frames_explicit": wf_explicit,
		"use_subviewport": use_subvp,
	}


func _resolve_dir_path(dir_in: String) -> String:
	var p: String = dir_in.strip_edges().replace("\\", "/")
	if p.begins_with("user://") or p.begins_with("res://"):
		return ProjectSettings.globalize_path(p).replace("\\", "/")
	if p.is_absolute_path():
		return p
	var root_abs: String = ProjectSettings.globalize_path("res://").replace("\\", "/")
	return root_abs.path_join(p)


func _cleanup() -> void:
	# 1. Tear down all staged vehicles, CanvasLayers, Controls, and _staging_root children cleanly first
	_clear_staging()
	_active_source_camera = null

	# Disconnect SubViewport exit hook cleanly if still connected
	if is_instance_valid(_sub_vp) and _sub_vp.tree_exiting.is_connected(_on_sub_vp_tree_exiting):
		_sub_vp.tree_exiting.disconnect(_on_sub_vp_tree_exiting)

	# 2. Restore all remaining rerouted CanvasLayers & disconnect tree_exiting hooks (never assign custom_viewport = null)
	var tree: SceneTree = get_tree()
	var root_vp: Window = tree.root if tree != null else null
	for cl_id_var: Variant in _rerouted_canvas_layers.keys():
		var entry_var: Variant = _rerouted_canvas_layers[cl_id_var]
		if entry_var is Dictionary:
			_restore_rerouted_canvas_layer(int(cl_id_var), entry_var as Dictionary, root_vp)
	_rerouted_canvas_layers.clear()

	# 3. Restore remaining reparented Controls in REVERSE order (exact inverse of sequential remove_child)
	_restore_reparented_controls()

	if _using_subviewport and is_instance_valid(root_vp):
		root_vp.disable_3d = _orig_root_disable_3d
		root_vp.positional_shadow_atlas_size = _orig_root_shadow_atlas

	if _master_mute_overridden:
		AudioServer.set_bus_mute(0, _orig_master_muted)
		_master_mute_overridden = false

	if _cd_auto_spawn_overridden:
		var cd: Node = get_node_or_null("/root/CampusDirector")
		if cd != null and "auto_spawn_pursuit_units" in cd:
			cd.set("auto_spawn_pursuit_units", _orig_cd_auto_spawn)
		_cd_auto_spawn_overridden = false


func _script_has_static_method(script_res: Script, method_name: StringName) -> bool:
	if script_res == null:
		return false
	var target: String = String(method_name)
	for info: Dictionary in script_res.get_script_method_list():
		if str(info.get("name", "")) == target:
			return true
	return false


func _release_static_gpu_caches() -> void:
	var reg: Node = get_node_or_null("/root/AssetRegistry")
	if reg != null and reg.has_method(&"clear_cache"):
		reg.call(&"clear_cache")
	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if gpm != null:
		if gpm.has_method(&"unregister_world_environment"):
			gpm.call(&"unregister_world_environment")
		for gpm_prop: String in ["_filmic_lut_3d", "_blue_hour_hdri_4k_tex", "_blue_hour_hdri_2k_tex"]:
			if gpm_prop in gpm:
				gpm.set(gpm_prop, null)
	var witt_adv: Node = get_node_or_null("/root/ProfessorWittAdvisor")
	if witt_adv != null and "_portrait_cache" in witt_adv:
		var pcache: Variant = witt_adv.get("_portrait_cache")
		if pcache is Dictionary:
			(pcache as Dictionary).clear()
	for cache_spec: Array in [
		["res://materials/MaterialLibrary.gd", &"clear_cache"],
		["res://ui/UIThemeFactory.gd", &"clear_cache"],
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


func _exit_harness(code: int) -> void:
	_cleanup()
	if is_instance_valid(_staged_title_screen):
		if _staged_title_screen.get_parent() != null:
			_staged_title_screen.get_parent().remove_child(_staged_title_screen)
		_staged_title_screen.queue_free()
		_staged_title_screen = null
	if is_instance_valid(_main_world):
		if _main_world.get_parent() != null:
			_main_world.get_parent().remove_child(_main_world)
		_main_world.queue_free()
		_main_world = null
	await _step_frames(1)
	_release_static_gpu_caches()
	await _step_frames(1)
	if get_tree() != null:
		get_tree().quit(code)
