class_name MinimapSubViewport
extends SubViewport
## Orthographic 3D Editorial Minimap SubViewport + 2D Vector Radar & [M] Full Campus Map.
## Works both inside ui/HUD.tscn (MinimapViewportContainer/MinimapSubViewport)
## AND standalone (MinimapSubViewport.new()).
## GPU-budgeted for 1440p RTX_ULTRA >= 110 FPS / < 2,800 MB VRAM:
##   280x174 landscape (KEEP_WIDTH isotropic), shared World3D, MSAA off, TAA off,
##   shadow atlas 0, stripped Environment, 6 Hz UPDATE_ONCE in Vulkan, UPDATE_DISABLED headless.
## Full-screen [M] map reuses a single Control overlay (ZERO extra SubViewports created).

const SchemasScript = preload("res://core/Schemas.gd")
const THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"

# Editorial Minimalism Palette (GTA VI x Control — ZERO neon cyan)
const COLOR_MATTE_BG := Color(0.055, 0.067, 0.086, 0.94)
const COLOR_RADAR_VEIL := Color(0.055, 0.067, 0.086, 0.60)
const COLOR_RADAR_HEADLESS := Color(0.055, 0.067, 0.086, 0.92)
const COLOR_SCRIM := Color(0.031, 0.039, 0.055, 0.72)
const COLOR_HAIRLINE := Color(1.000, 1.000, 1.000, 0.12)
const COLOR_HAIRLINE_STRONG := Color(1.000, 1.000, 1.000, 0.22)
const COLOR_GOLD_MATTE := Color(0.812, 0.655, 0.322, 1.0)
const COLOR_GOLD_SOFT := Color(0.875, 0.733, 0.427, 1.0)
const COLOR_SAGE := Color(0.420, 0.690, 0.565, 1.0)
const COLOR_STEEL := Color(0.569, 0.635, 0.710, 1.0)
const COLOR_CRIMSON := Color(0.788, 0.275, 0.275, 1.0)
const COLOR_CALLBOX_STEEL := Color(0.440, 0.595, 0.765, 1.0)
const COLOR_TEXT := Color(0.953, 0.941, 0.918, 1.0)
const COLOR_MUTED := Color(0.608, 0.639, 0.686, 1.0)
const COLOR_TEXT_SHADOW := Color(0.020, 0.024, 0.032, 0.82)
const COLOR_DARK_INK := Color(0.055, 0.067, 0.086, 1.0)
const COLOR_ROAD := Color(0.118, 0.137, 0.169, 0.94)
const COLOR_ROAD_CASING := Color(0.043, 0.051, 0.067, 0.85)
const COLOR_MALL := Color(0.153, 0.165, 0.192, 0.82)
const COLOR_GRASS := Color(0.082, 0.125, 0.106, 0.62)
const COLOR_BUILDING := Color(0.090, 0.106, 0.133, 0.94)
const COLOR_BUILDING_MINOR := Color(0.078, 0.094, 0.118, 0.88)
const COLOR_BUILDING_BORDER := Color(1.000, 1.000, 1.000, 0.12)
const COLOR_TUNNEL := Color(0.812, 0.655, 0.322, 0.72)
const COLOR_GRID := Color(1.000, 1.000, 1.000, 0.045)

const MINI_VIEWPORT_SIZE := Vector2i(280, 174)
const MINI_ORTHO_SIZE_M: float = 160.0
const FULL_ORTHO_SIZE_M: float = 840.0
const MINI_HALF_EXTENT_M: float = 80.0
const FULL_HALF_EXTENT_M: float = 410.0
const VULKAN_REFRESH_INTERVAL_SEC: float = 1.0 / 6.0
const ENTITY_POLL_INTERVAL_SEC: float = 0.20
const MINI_OVERLAY_REDRAW_INTERVAL_SEC: float = 1.0 / 20.0
const CUSTOM_WAYPOINT_AUTO_CLEAR_M: float = 10.0

## Canonical 8 Major Landmarks + 5 Secondary Campus Structures (docs/04 §2.3).
const LANDMARK_RECTS: Array[Dictionary] = [
	{"id": &"bell_tower", "label": "BELL TOWER", "pos": Vector2(0.0, 0.0), "size": Vector2(14.0, 14.0), "major": true},
	{"id": &"walc", "label": "WALC", "pos": Vector2(105.0, 55.0), "size": Vector2(58.0, 76.0), "major": true},
	{"id": &"engineering_fountain", "label": "ENG FOUNTAIN", "pos": Vector2(35.0, -175.0), "size": Vector2(38.0, 38.0), "major": true, "circle": true},
	{"id": &"hovde_hall", "label": "HOVDE HALL", "pos": Vector2(-25.0, -135.0), "size": Vector2(64.0, 28.0), "major": true},
	{"id": &"lawson_cs", "label": "LAWSON CS", "pos": Vector2(-245.0, -45.0), "size": Vector2(52.0, 68.0), "major": true},
	{"id": &"msee_knoy_bidc", "label": "MSEE / KNOY", "pos": Vector2(225.0, -140.0), "size": Vector2(70.0, 65.0), "major": true},
	{"id": &"pmu_stew_complex", "label": "PMU / STEW", "pos": Vector2(160.0, 230.0), "size": Vector2(115.0, 48.0), "major": true},
	{"id": &"birck_nanotech", "label": "BIRCK NANO", "pos": Vector2(-275.0, 335.0), "size": Vector2(68.0, 44.0), "major": true},
	{"id": &"state_st_checkpoint", "label": "STATE ST CHK", "pos": Vector2(-320.0, 285.0), "size": Vector2(22.0, 26.0), "major": false},
	{"id": &"bhee_spawn", "label": "BHEE", "pos": Vector2(145.0, -155.0), "size": Vector2(40.0, 44.0), "major": false},
	{"id": &"math", "label": "MATH", "pos": Vector2(-105.0, 145.0), "size": Vector2(46.0, 46.0), "major": false},
	{"id": &"elliott_hall", "label": "ELLIOTT", "pos": Vector2(-135.0, -55.0), "size": Vector2(56.0, 48.0), "major": false},
	{"id": &"armory", "label": "ARMORY", "pos": Vector2(-190.0, -285.0), "size": Vector2(64.0, 44.0), "major": false},
]

## Canonical 9 road & pedestrian mall corridors (synced 1:1 with CampusLayoutGenerator).
const FALLBACK_ROADS: Array[Dictionary] = [
	{"name": "STATE ST", "start": Vector2(-390.0, 285.0), "end": Vector2(390.0, 285.0), "width": 18.0, "mall": false},
	{"name": "STADIUM AVE", "start": Vector2(-390.0, -340.0), "end": Vector2(340.0, -340.0), "width": 16.0, "mall": false},
	{"name": "NORTHWESTERN", "start": Vector2(160.0, -390.0), "end": Vector2(360.0, 120.0), "width": 16.0, "mall": false},
	{"name": "N. GRANT ST", "start": Vector2(265.0, -260.0), "end": Vector2(265.0, 380.0), "width": 13.0, "mall": false},
	{"name": "UNIVERSITY ST", "start": Vector2(-185.0, -340.0), "end": Vector2(-185.0, 285.0), "width": 14.0, "mall": false},
	{"name": "MITCH DANIELS", "start": Vector2(-380.0, 355.0), "end": Vector2(120.0, 355.0), "width": 12.0, "mall": false},
	{"name": "THIRD ST", "start": Vector2(-360.0, -25.0), "end": Vector2(-192.0, -25.0), "width": 11.0, "mall": false},
	{"name": "CENTENNIAL MALL", "start": Vector2(65.0, -110.0), "end": Vector2(65.0, 180.0), "width": 12.0, "mall": true},
	{"name": "HELLO WALK", "start": Vector2(-80.0, 50.0), "end": Vector2(75.5, 50.0), "width": 10.0, "mall": true},
]

## Canonical 19 vaulted -12m Steam Tunnel corridors (synced 1:1 with CampusLayoutGenerator).
const STEAM_TUNNEL_SEGMENTS: Array[Array] = [
	[Vector2(7.0, 185.0), Vector2(77.0, 185.0)],
	[Vector2(80.0, 188.0), Vector2(80.0, 202.0)],
	[Vector2(80.0, 182.0), Vector2(80.0, 73.0)],
	[Vector2(83.0, 70.0), Vector2(92.0, 70.0)],
	[Vector2(80.0, 67.0), Vector2(80.0, -142.0)],
	[Vector2(83.0, -145.0), Vector2(132.0, -145.0)],
	[Vector2(138.0, -145.0), Vector2(212.0, -145.0)],
	[Vector2(215.0, -142.0), Vector2(215.0, -138.0)],
	[Vector2(0.0, 178.0), Vector2(0.0, 73.0)],
	[Vector2(3.0, 70.0), Vector2(77.0, 70.0)],
	[Vector2(0.0, 67.0), Vector2(0.0, 5.0)],
	[Vector2(-5.0, 0.0), Vector2(-42.0, 0.0)],
	[Vector2(-45.0, 3.0), Vector2(-45.0, 42.0)],
	[Vector2(-45.0, 48.0), Vector2(-45.0, 182.0)],
	[Vector2(-42.0, 185.0), Vector2(-7.0, 185.0)],
	[Vector2(-48.0, 185.0), Vector2(-102.0, 185.0)],
	[Vector2(-105.0, 182.0), Vector2(-105.0, 148.0)],
	[Vector2(-48.0, 0.0), Vector2(-222.0, 0.0)],
	[Vector2(-225.0, -3.0), Vector2(-225.0, -37.0)],
]

const MEMORIAL_MALL_RECT := Rect2(-80.0, 55.0, 125.0, 130.0)
const ENGINEERING_MALL_RECT := Rect2(-10.0, -240.0, 95.0, 130.0)

## Publicly readable full-map open flag and active GPS waypoint.
var is_full_map: bool = false
var waypoint: Vector3 = Vector3.ZERO

var _has_waypoint: bool = false
var _waypoint_label: String = ""
var _has_custom_waypoint: bool = false
var _custom_waypoint: Vector3 = Vector3.ZERO
var _custom_waypoint_label: String = ""
var _tracked_target: Node3D = null
var _camera: Camera3D = null
var _mini_overlay: Control = null
var _full_map_host: Control = null
var _full_map_overlay: Control = null
var _full_map_canvas: Control = null
var _full_map_coords_label: Label = null
var _full_map_waypoint_label: Label = null
var _full_map_tunnel_btn: Button = null
var _full_map_clear_btn: Button = null
var _full_map_close_btn: Button = null

var _tf: GDScript = null

var _is_headless: bool = false
var _render_accum: float = 0.0
var _entity_poll_accum: float = 0.0
var _overlay_redraw_accum: float = 0.0
var _sweep_angle_rad: float = 0.0
var _pulse_time: float = 0.0
var _panopticon_tracking: bool = false
var _panopticon_lock: float = 0.0
var _show_tunnels_on_full_map: bool = false
var _saved_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _mouse_mode_captured_on_open: bool = false

var _player_pos: Vector3 = SchemasScript.POS_BHEE_SPAWN
var _player_yaw: float = 0.0
var _player_underground: bool = false

var _cached_roads: Array[Dictionary] = []
var _enemy_markers: Array[Vector2] = []
var _boss_markers: Array[Vector2] = []
var _vehicle_markers: Array[Vector2] = []
var _witt_markers: Array[Dictionary] = []
var _story_ally_markers: Array[Dictionary] = []
var _activity_hub_markers: Array[Dictionary] = []
var _cached_witt_fallback: Node3D = null
var _witt_fallback_accum: float = 2.0


func _enter_tree() -> void:
	if not is_node_ready():
		return
	_connect_signals()
	if _mini_overlay != null and is_instance_valid(_mini_overlay):
		_mini_overlay.clip_contents = true
		var cb_mini := Callable(self, &"_draw_minimap_radar")
		if not _mini_overlay.draw.is_connected(cb_mini):
			_mini_overlay.draw.connect(cb_mini)
		_mini_overlay.queue_redraw()


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_configure_subviewport()
	_ensure_ortho_camera()
	_load_road_corridors()
	_auto_discover_mini_overlay()
	_connect_signals()
	_hydrate_custom_waypoint_from_gamestate()
	_update_player_pose()
	_sync_camera_pose()
	_refresh_live_entity_markers()
	if _mini_overlay != null:
		_mini_overlay.clip_contents = true
		_mini_overlay.queue_redraw()


func _exit_tree() -> void:
	_disconnect_signals()
	if _mini_overlay != null and is_instance_valid(_mini_overlay):
		var cb_mini := Callable(self, &"_draw_minimap_radar")
		if _mini_overlay.draw.is_connected(cb_mini):
			_mini_overlay.draw.disconnect(cb_mini)
	if _full_map_canvas != null and is_instance_valid(_full_map_canvas):
		var cb_full := Callable(self, &"_draw_full_campus_map")
		if _full_map_canvas.draw.is_connected(cb_full):
			_full_map_canvas.draw.disconnect(cb_full)
		var cb_gui := Callable(self, &"_on_full_map_gui_input")
		if _full_map_canvas.gui_input.is_connected(cb_gui):
			_full_map_canvas.gui_input.disconnect(cb_gui)
	if _full_map_overlay != null and is_instance_valid(_full_map_overlay):
		_full_map_overlay.visible = false
		if not _full_map_overlay.is_queued_for_deletion():
			_full_map_overlay.queue_free()
	_full_map_overlay = null
	_full_map_canvas = null
	_full_map_coords_label = null
	_full_map_waypoint_label = null
	_full_map_tunnel_btn = null
	_full_map_clear_btn = null
	_full_map_close_btn = null
	_cached_witt_fallback = null
	_witt_markers.clear()
	_story_ally_markers.clear()
	_activity_hub_markers.clear()
	if is_full_map and not _is_headless and _mouse_mode_captured_on_open:
		_mouse_mode_captured_on_open = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	is_full_map = false


static func _is_node_or_ancestor_dying(node: Node) -> bool:
	var cur: Node = node
	while cur != null:
		if cur.is_queued_for_deletion():
			return true
		cur = cur.get_parent()
	return false


func _process(delta: float) -> void:
	var safe_dt: float = clampf(delta if is_finite(delta) and delta > 0.0 else (1.0 / 60.0), 1.0 / 120.0, 0.1)
	_pulse_time += safe_dt
	var sweep_speed_deg: float = 36.0 if _panopticon_tracking else 18.0
	_sweep_angle_rad = fmod(_sweep_angle_rad + deg_to_rad(sweep_speed_deg) * safe_dt, TAU)

	_update_player_pose()
	_check_custom_waypoint_arrival()
	_sync_camera_pose()

	if not _is_headless:
		var parent_ctrl: CanvasItem = get_parent() as CanvasItem
		var map_visible: bool = (parent_ctrl == null) or parent_ctrl.is_visible_in_tree()
		if not map_visible:
			if render_target_update_mode != SubViewport.UPDATE_DISABLED:
				render_target_update_mode = SubViewport.UPDATE_DISABLED
		else:
			# Guard against Godot SubViewportContainer resetting update mode to UPDATE_ALWAYS on visibility show
			if render_target_update_mode == SubViewport.UPDATE_ALWAYS:
				render_target_update_mode = SubViewport.UPDATE_DISABLED
			_render_accum += safe_dt
			if _render_accum >= VULKAN_REFRESH_INTERVAL_SEC:
				_render_accum = 0.0
				render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		if render_target_update_mode != SubViewport.UPDATE_DISABLED:
			render_target_update_mode = SubViewport.UPDATE_DISABLED

	_witt_fallback_accum = minf(_witt_fallback_accum + safe_dt, 10.0)
	_entity_poll_accum += safe_dt
	if _entity_poll_accum >= ENTITY_POLL_INTERVAL_SEC:
		_entity_poll_accum = 0.0
		_refresh_live_entity_markers()

	_overlay_redraw_accum += safe_dt
	if _overlay_redraw_accum >= MINI_OVERLAY_REDRAW_INTERVAL_SEC:
		_overlay_redraw_accum = 0.0
		if _mini_overlay != null and _mini_overlay.is_visible_in_tree():
			_mini_overlay.queue_redraw()
	if is_full_map and _full_map_canvas != null and _full_map_canvas.is_visible_in_tree():
		_update_full_map_telemetry_labels()
		_full_map_canvas.queue_redraw()


# ==============================================================================
# Public API
# ==============================================================================

func toggle_full_map() -> bool:
	set_full_map(not is_full_map)
	return is_full_map


func set_full_map(open: bool) -> void:
	if is_full_map == open and (not open or _full_map_overlay != null or _full_map_host == null):
		if _full_map_overlay != null:
			_full_map_overlay.visible = open
		return

	is_full_map = open
	if _camera != null:
		_camera.size = FULL_ORTHO_SIZE_M if is_full_map else MINI_ORTHO_SIZE_M
		_sync_camera_pose()

	if _full_map_host != null and is_instance_valid(_full_map_host) and _full_map_overlay == null:
		_build_full_map_overlay()

	if _full_map_overlay != null:
		_full_map_overlay.visible = is_full_map
		if is_full_map:
			_show_tunnels_on_full_map = _show_tunnels_on_full_map or _player_underground
			_refresh_full_map_button_styles()
			_update_full_map_telemetry_labels()
			if _full_map_canvas != null:
				_full_map_canvas.queue_redraw()

	if not _is_headless:
		if is_full_map:
			_saved_mouse_mode = Input.mouse_mode
			_mouse_mode_captured_on_open = (_saved_mouse_mode == Input.MOUSE_MODE_CAPTURED)
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		elif _mouse_mode_captured_on_open:
			_mouse_mode_captured_on_open = false
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func is_full_map_open() -> bool:
	return is_full_map


func set_waypoint(pos: Vector3, label: String = "") -> void:
	if not pos.is_finite():
		return
	waypoint = Vector3(
		clampf(pos.x, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M),
		clampf(pos.y, -50.0, 200.0),
		clampf(pos.z, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M)
	)
	_has_waypoint = true
	if not label.strip_edges().is_empty():
		_waypoint_label = label.strip_edges()
	elif _waypoint_label.is_empty():
		_waypoint_label = "OBJECTIVE GPS"
	if _mini_overlay != null:
		_mini_overlay.queue_redraw()
	if _full_map_canvas != null and is_full_map:
		_update_full_map_telemetry_labels()
		_full_map_canvas.queue_redraw()


func get_waypoint() -> Vector3:
	return waypoint


func get_active_waypoint() -> Vector3:
	return waypoint


func clear_waypoint() -> void:
	_has_waypoint = false
	waypoint = Vector3.ZERO
	_waypoint_label = ""
	if _mini_overlay != null:
		_mini_overlay.queue_redraw()
	if _full_map_canvas != null and is_full_map:
		_update_full_map_telemetry_labels()
		_full_map_canvas.queue_redraw()


func has_waypoint() -> bool:
	return _has_waypoint


func set_custom_waypoint(pos: Vector3, label: String = "") -> void:
	if not pos.is_finite():
		return
	_custom_waypoint = Vector3(
		clampf(pos.x, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M),
		clampf(pos.y, -50.0, 200.0),
		clampf(pos.z, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M)
	)
	_has_custom_waypoint = true
	var clean_lbl: String = label.strip_edges()
	_custom_waypoint_label = clean_lbl if not clean_lbl.is_empty() else "CUSTOM GPS PIN"
	if _mini_overlay != null:
		_mini_overlay.queue_redraw()
	if _full_map_canvas != null and is_full_map:
		_update_full_map_telemetry_labels()
		_full_map_canvas.queue_redraw()


func clear_custom_waypoint() -> void:
	if not _has_custom_waypoint and _custom_waypoint_label.is_empty():
		return
	_has_custom_waypoint = false
	_custom_waypoint = Vector3.ZERO
	_custom_waypoint_label = ""
	if _mini_overlay != null:
		_mini_overlay.queue_redraw()
	if _full_map_canvas != null and is_full_map:
		_update_full_map_telemetry_labels()
		_full_map_canvas.queue_redraw()


func has_custom_waypoint() -> bool:
	return _has_custom_waypoint


func get_custom_waypoint() -> Vector3:
	return _custom_waypoint


func get_custom_waypoint_label() -> String:
	return _custom_waypoint_label


func set_tracked_target(target: Node3D) -> void:
	_tracked_target = target
	_update_player_pose()
	_sync_camera_pose()


func set_panopticon_alert(is_tracking: bool, lock_progress: float) -> void:
	_panopticon_tracking = is_tracking
	_panopticon_lock = clampf(lock_progress if is_finite(lock_progress) else 0.0, 0.0, 1.0)


func get_ortho_camera() -> Camera3D:
	_ensure_ortho_camera()
	return _camera


func bind_overlay_controls(mini_overlay: Control, full_map_host: Control) -> void:
	if mini_overlay != null:
		mini_overlay.clip_contents = true
		if _mini_overlay != mini_overlay:
			if _mini_overlay != null and is_instance_valid(_mini_overlay):
				var old_cb := Callable(self, &"_draw_minimap_radar")
				if _mini_overlay.draw.is_connected(old_cb):
					_mini_overlay.draw.disconnect(old_cb)
			_mini_overlay = mini_overlay
		var cb := Callable(self, &"_draw_minimap_radar")
		if not _mini_overlay.draw.is_connected(cb):
			_mini_overlay.draw.connect(cb)
		_mini_overlay.queue_redraw()

	if full_map_host != null and _full_map_host != full_map_host:
		_full_map_host = full_map_host
		if _full_map_overlay == null:
			_build_full_map_overlay()


func get_radar_snapshot() -> Dictionary:
	return {
		"is_full_map": is_full_map,
		"player_position": _player_pos,
		"player_yaw": _player_yaw,
		"player_underground": _player_underground,
		"has_waypoint": _has_waypoint,
		"waypoint": waypoint,
		"waypoint_label": _waypoint_label,
		"landmark_count": 8,
		"callbox_count": SchemasScript.CALLBOX_POSITIONS.size(),
		"steam_hatch_count": SchemasScript.STEAM_HATCH_POSITIONS.size(),
		"road_corridor_count": _cached_roads.size(),
		"panopticon_tracking": _panopticon_tracking,
		"panopticon_lock": _panopticon_lock,
		"enemy_blip_count": _enemy_markers.size(),
		"boss_blip_count": _boss_markers.size(),
		"vehicle_blip_count": _vehicle_markers.size(),
		"witt_blip_count": _witt_markers.size(),
		"story_ally_blip_count": _story_ally_markers.size(),
		"activity_hub_blip_count": _activity_hub_markers.size(),
		"has_custom_waypoint": _has_custom_waypoint,
		"custom_waypoint": _custom_waypoint,
		"custom_waypoint_label": _custom_waypoint_label,
	}


func world_to_map_point(
	world_pos: Vector3,
	map_rect: Rect2,
	center_world: Vector2,
	half_extent_m: float
) -> Vector2:
	var safe_half: float = maxf(1.0, half_extent_m) if is_finite(half_extent_m) else MINI_HALF_EXTENT_M
	var wx: float = world_pos.x if is_finite(world_pos.x) else 0.0
	var wz: float = world_pos.z if is_finite(world_pos.z) else 0.0
	var cx: float = center_world.x if is_finite(center_world.x) else 0.0
	var cz: float = center_world.y if is_finite(center_world.y) else 0.0
	var px_per_m: float = map_rect.size.x / (safe_half * 2.0)
	var center_px: Vector2 = map_rect.position + map_rect.size * 0.5
	return Vector2(
		center_px.x + (wx - cx) * px_per_m,
		center_px.y + (wz - cz) * px_per_m
	)


# ==============================================================================
# SubViewport & Camera Configuration (Strict 1440p GPU Budget)
# ==============================================================================

func _configure_subviewport() -> void:
	var parent_svc: SubViewportContainer = get_parent() as SubViewportContainer
	if parent_svc == null or not parent_svc.stretch:
		size = MINI_VIEWPORT_SIZE
	own_world_3d = false
	transparent_bg = false
	handle_input_locally = false
	msaa_3d = Viewport.MSAA_DISABLED
	use_taa = false
	positional_shadow_atlas_size = 0
	audio_listener_enable_2d = false
	audio_listener_enable_3d = false
	if _is_headless:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		debug_draw = Viewport.DEBUG_DRAW_UNSHADED
		scaling_3d_scale = 0.5
		render_target_update_mode = SubViewport.UPDATE_ONCE


func _ensure_ortho_camera() -> void:
	if _camera != null and is_instance_valid(_camera):
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		return
	var existing: Node = get_node_or_null("MinimapCamera3D")
	if existing is Camera3D:
		_camera = existing as Camera3D
	else:
		for child: Node in get_children():
			if child is Camera3D:
				_camera = child as Camera3D
				break
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "MinimapCamera3D"
		add_child(_camera)

	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.size = FULL_ORTHO_SIZE_M if is_full_map else MINI_ORTHO_SIZE_M
	_camera.near = 1.0
	_camera.far = 320.0
	_camera.cull_mask = 524285  # 0x7FFFD: excludes Layer 2 clutter/crowds & Layer 20 viewmodels
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_camera.current = true

	if _camera.environment == null:
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.055, 0.067, 0.086, 1.0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.62, 0.72, 1.0)
		env.ambient_light_energy = 0.85
		env.sdfgi_enabled = false
		env.ssr_enabled = false
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.glow_enabled = false
		env.volumetric_fog_enabled = false
		env.fog_enabled = false
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_camera.environment = env


func _auto_discover_mini_overlay() -> void:
	if _mini_overlay != null:
		return
	var p1: Node = get_parent()
	if p1 == null:
		return
	var p2: Node = p1.get_parent()
	if p2 == null:
		return
	var candidate: Node = p2.get_node_or_null("MinimapOverlay")
	if candidate is Control:
		bind_overlay_controls(candidate as Control, null)


func _load_road_corridors() -> void:
	_cached_roads.clear()
	for road: Dictionary in FALLBACK_ROADS:
		_cached_roads.append(road)


# ==============================================================================
# Signal Wiring & Live Entity Tracking
# ==============================================================================

func _connect_signals() -> void:
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	var cb_obj := Callable(self, &"_on_mission_objective_updated")
	if bus.has_signal(&"mission_objective_updated") and not bus.is_connected(&"mission_objective_updated", cb_obj):
		bus.connect(&"mission_objective_updated", cb_obj)
	var cb_comp := Callable(self, &"_on_mission_completed")
	if bus.has_signal(&"mission_completed") and not bus.is_connected(&"mission_completed", cb_comp):
		bus.connect(&"mission_completed", cb_comp)
	var cb_lock := Callable(self, &"_on_panopticon_lock_changed")
	if bus.has_signal(&"panopticon_lock_changed") and not bus.is_connected(&"panopticon_lock_changed", cb_lock):
		bus.connect(&"panopticon_lock_changed", cb_lock)
	var cb_custom := Callable(self, &"_on_custom_waypoint_changed")
	if bus.has_signal(&"custom_waypoint_changed") and not bus.is_connected(&"custom_waypoint_changed", cb_custom):
		bus.connect(&"custom_waypoint_changed", cb_custom)


func _disconnect_signals() -> void:
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus == null:
		return
	var cb_obj := Callable(self, &"_on_mission_objective_updated")
	if bus.has_signal(&"mission_objective_updated") and bus.is_connected(&"mission_objective_updated", cb_obj):
		bus.disconnect(&"mission_objective_updated", cb_obj)
	var cb_comp := Callable(self, &"_on_mission_completed")
	if bus.has_signal(&"mission_completed") and bus.is_connected(&"mission_completed", cb_comp):
		bus.disconnect(&"mission_completed", cb_comp)
	var cb_lock := Callable(self, &"_on_panopticon_lock_changed")
	if bus.has_signal(&"panopticon_lock_changed") and bus.is_connected(&"panopticon_lock_changed", cb_lock):
		bus.disconnect(&"panopticon_lock_changed", cb_lock)
	var cb_custom := Callable(self, &"_on_custom_waypoint_changed")
	if bus.has_signal(&"custom_waypoint_changed") and bus.is_connected(&"custom_waypoint_changed", cb_custom):
		bus.disconnect(&"custom_waypoint_changed", cb_custom)


func _on_mission_objective_updated(
	_mission_id: StringName,
	_step_index: int,
	objective_text: String,
	wp: Vector3
) -> void:
	if wp.is_finite():
		set_waypoint(wp, objective_text)


func _on_mission_completed(_mission_id: StringName, _reward_credits: int) -> void:
	clear_waypoint()


func _on_panopticon_lock_changed(is_tracking_player: bool, lock_progress: float) -> void:
	set_panopticon_alert(is_tracking_player, lock_progress)


func _on_custom_waypoint_changed(active: bool, world_pos: Vector3, label: String) -> void:
	if active and world_pos.is_finite():
		set_custom_waypoint(world_pos, label)
	else:
		clear_custom_waypoint()


func _hydrate_custom_waypoint_from_gamestate() -> void:
	if not is_inside_tree():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return
	var act_var: Variant = gs.get("custom_waypoint_active")
	if typeof(act_var) == TYPE_BOOL and bool(act_var):
		var pos_var: Variant = gs.get("custom_waypoint_pos")
		var lbl_var: Variant = gs.get("custom_waypoint_label")
		if pos_var is Vector3 and (pos_var as Vector3).is_finite():
			set_custom_waypoint(pos_var as Vector3, str(lbl_var) if lbl_var != null else "")


func _check_custom_waypoint_arrival() -> void:
	if not _has_custom_waypoint:
		return
	var pin_underground: bool = _custom_waypoint.y < -6.0
	if pin_underground != _player_underground:
		return
	var horiz_dist: float = Vector2(
		_player_pos.x - _custom_waypoint.x,
		_player_pos.z - _custom_waypoint.z
	).length()
	if is_finite(horiz_dist) and horiz_dist <= CUSTOM_WAYPOINT_AUTO_CLEAR_M:
		clear_custom_waypoint()
		if is_inside_tree():
			var gs: Node = get_node_or_null("/root/GameState")
			if gs != null and gs.has_method(&"clear_custom_waypoint"):
				gs.call(&"clear_custom_waypoint")


func _update_player_pose() -> void:
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var in_vehicle: bool = false
	if gs != null:
		var v_flag: Variant = gs.get("is_in_vehicle")
		if typeof(v_flag) == TYPE_BOOL:
			in_vehicle = bool(v_flag)

	if _tracked_target != null and is_instance_valid(_tracked_target):
		var tp: Vector3 = _tracked_target.global_position
		if tp.is_finite():
			_player_pos = tp
		var ry: float = _tracked_target.global_rotation.y
		if is_finite(ry):
			_player_yaw = ry
	elif not in_vehicle and is_inside_tree():
		var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
		var found_node: bool = false
		for n: Node in players:
			if is_instance_valid(n) and n is Node3D:
				var p3: Node3D = n as Node3D
				if p3.global_position.is_finite():
					_player_pos = p3.global_position
				if is_finite(p3.global_rotation.y):
					_player_yaw = p3.global_rotation.y
				found_node = true
				break
		if not found_node and gs != null:
			_read_pose_from_gamestate(gs)
	elif gs != null:
		_read_pose_from_gamestate(gs)

	_player_underground = _player_pos.y < -6.0
	if gs != null:
		var tun_var: Variant = gs.get("is_in_steam_tunnels")
		if typeof(tun_var) == TYPE_BOOL and bool(tun_var):
			_player_underground = true


func _read_pose_from_gamestate(gs: Node) -> void:
	var gp: Variant = gs.get("player_position")
	if gp is Vector3 and (gp as Vector3).is_finite():
		_player_pos = gp as Vector3
	var gy: Variant = gs.get("player_rotation_y")
	if (typeof(gy) == TYPE_FLOAT or typeof(gy) == TYPE_INT) and is_finite(float(gy)):
		_player_yaw = float(gy)


func _sync_camera_pose() -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	if is_full_map:
		_camera.position = Vector3(0.0, 220.0, 0.0)
	else:
		_camera.position = Vector3(_player_pos.x, 140.0, _player_pos.z)
	_camera.far = 320.0 if (is_full_map or _player_underground) else 148.0
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)


func _refresh_live_entity_markers() -> void:
	_enemy_markers.clear()
	_boss_markers.clear()
	_vehicle_markers.clear()
	_witt_markers.clear()
	_story_ally_markers.clear()
	_activity_hub_markers.clear()
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	for grp: StringName in [&"enemies", &"enemy"]:
		for n: Node in tree.get_nodes_in_group(grp):
			if is_instance_valid(n) and n is Node3D:
				var p: Vector3 = (n as Node3D).global_position
				if p.is_finite():
					_enemy_markers.append(Vector2(p.x, p.z))
	for grp_b: StringName in [&"boss", &"bosses"]:
		for n: Node in tree.get_nodes_in_group(grp_b):
			if is_instance_valid(n) and n is Node3D:
				var p: Vector3 = (n as Node3D).global_position
				if p.is_finite():
					_boss_markers.append(Vector2(p.x, p.z))
	for grp_v: StringName in [&"vehicles", &"vehicle"]:
		for n: Node in tree.get_nodes_in_group(grp_v):
			if is_instance_valid(n) and n is Node3D:
				var p: Vector3 = (n as Node3D).global_position
				if p.is_finite():
					_vehicle_markers.append(Vector2(p.x, p.z))

	# Primary O(1) Professor Witt 3D Mentor NPC query (M_WITT_NPC contract).
	for n: Node in tree.get_nodes_in_group(&"professor_witt_npc"):
		if is_instance_valid(n) and n is Node3D:
			_append_witt_marker_from_node(n as Node3D)

	# Throttled 2.0s fallback lookup only when group query is empty.
	if _witt_markers.is_empty():
		if _cached_witt_fallback != null and not is_instance_valid(_cached_witt_fallback):
			_cached_witt_fallback = null
		if _cached_witt_fallback == null and _witt_fallback_accum >= 2.0:
			_witt_fallback_accum = 0.0
			if tree.root != null:
				var found: Node = tree.root.find_child("ProfessorWittNPC", true, false)
				if is_instance_valid(found) and found is Node3D:
					_cached_witt_fallback = found as Node3D
		if _cached_witt_fallback != null and is_instance_valid(_cached_witt_fallback):
			_append_witt_marker_from_node(_cached_witt_fallback)

	# Story Ally 3D NPCs (M_CONTENT_NPCS contract — separate from professor_witt_npc).
	for an: Node in tree.get_nodes_in_group(&"story_ally_npc"):
		if is_instance_valid(an) and an is Node3D:
			_append_story_ally_marker_from_node(an as Node3D)

	# Activity Hub Markers (Circuit Workbench & Railgun Target Gallery).
	for hn: Node in tree.get_nodes_in_group(&"activity_hub_marker"):
		if is_instance_valid(hn) and hn is Node3D:
			_append_activity_hub_marker_from_node(hn as Node3D)


func _append_story_ally_marker_from_node(node: Node3D) -> void:
	var wpos: Vector3 = node.global_position
	if node.has_method(&"get_minimap_world_position"):
		var mp_var: Variant = node.call(&"get_minimap_world_position")
		if mp_var is Vector3 and (mp_var as Vector3).is_finite():
			wpos = mp_var as Vector3
	else:
		var wp_var: Variant = node.get("world_position")
		if wp_var is Vector3 and (wp_var as Vector3).is_finite():
			wpos = wp_var as Vector3
	if not wpos.is_finite():
		return

	var aid_raw: Variant = node.call(&"get_ally_id") if node.has_method(&"get_ally_id") else node.get("ally_id")
	var aid_str: String = str(aid_raw).strip_edges().to_lower() if aid_raw != null else ""

	var lbl_raw: Variant = node.call(&"get_display_name") if node.has_method(&"get_display_name") else node.get("display_name")
	var albl: String = _sanitize_text(str(lbl_raw).strip_edges()) if lbl_raw != null else ""
	if albl.is_empty():
		albl = "CAMPUS ALLY"

	var tag_raw: Variant = node.call(&"get_map_tag") if node.has_method(&"get_map_tag") else node.get("map_tag")
	var mtag: String = str(tag_raw).strip_edges().to_upper() if tag_raw != null else ""
	if mtag.is_empty():
		if aid_str == "elena_vance":
			mtag = "V"
		elif aid_str == "torque_kowski":
			mtag = "T"
		elif aid_str == "sable_dj":
			mtag = "S"

	var is_major: bool = not mtag.is_empty()
	if node.has_method(&"is_major_ally_npc"):
		is_major = bool(node.call(&"is_major_ally_npc"))
	else:
		var maj_var: Variant = node.get("is_major_ally")
		if typeof(maj_var) == TYPE_BOOL:
			is_major = bool(maj_var)

	var is_ug: bool = wpos.y < -5.0
	if node.has_method(&"is_underground_npc"):
		is_ug = bool(node.call(&"is_underground_npc"))
	else:
		var ug_var: Variant = node.get("is_underground")
		if typeof(ug_var) == TYPE_BOOL:
			is_ug = bool(ug_var)

	var raw_col: Color = COLOR_GOLD_MATTE
	if node.has_method(&"get_marker_color"):
		var mc_var: Variant = node.call(&"get_marker_color")
		if mc_var is Color:
			raw_col = mc_var as Color
	else:
		var mc_prop: Variant = node.get("marker_color")
		if mc_prop is Color:
			raw_col = mc_prop as Color
	var col: Color = _harmonize_ally_color(aid_str, mtag, raw_col)

	_story_ally_markers.append({
		"pos": Vector2(wpos.x, wpos.z),
		"label": albl.to_upper(),
		"tag": mtag,
		"color": col,
		"major": is_major,
		"underground": is_ug,
	})


static func _harmonize_ally_color(aid_str: String, mtag: String, raw_col: Color) -> Color:
	if aid_str == "elena_vance" or mtag == "V":
		return COLOR_SAGE
	if aid_str == "torque_kowski" or mtag == "T":
		return COLOR_GOLD_MATTE
	if aid_str == "sable_dj" or mtag == "S":
		return COLOR_TEXT
	var is_neon_cyan: bool = (raw_col.b > 0.60 and raw_col.g > 0.55 and raw_col.r < 0.48)
	if is_neon_cyan:
		return COLOR_TEXT
	if raw_col.s > 0.50:
		return Color.from_hsv(raw_col.h, minf(raw_col.s, 0.42), clampf(raw_col.v, 0.62, 0.86), 1.0)
	return raw_col


func _append_activity_hub_marker_from_node(node: Node3D) -> void:
	var wpos: Vector3 = node.global_position
	if node.has_method(&"get_minimap_world_position"):
		var mp_var: Variant = node.call(&"get_minimap_world_position")
		if mp_var is Vector3 and (mp_var as Vector3).is_finite():
			wpos = mp_var as Vector3
	elif node.has_method(&"get_firing_deck_position"):
		var fp_var: Variant = node.call(&"get_firing_deck_position")
		if fp_var is Vector3 and (fp_var as Vector3).is_finite():
			wpos = fp_var as Vector3
	if not wpos.is_finite():
		return

	var hlbl: String = ""
	if node.has_meta(&"label"):
		hlbl = str(node.get_meta(&"label")).strip_edges()
	elif node.has_meta(&"activity_label"):
		hlbl = str(node.get_meta(&"activity_label")).strip_edges()
	else:
		var p_lbl: Variant = node.get("hub_label")
		if p_lbl != null:
			hlbl = str(p_lbl).strip_edges()
	hlbl = _sanitize_text(hlbl)
	if hlbl.is_empty():
		hlbl = "ACTIVITY HUB"

	_activity_hub_markers.append({
		"pos": Vector2(wpos.x, wpos.z),
		"label": hlbl.to_upper(),
		"underground": wpos.y < -5.0,
	})


func _append_witt_marker_from_node(node: Node3D) -> void:
	var wp_var: Variant = node.get("world_position")
	var wpos: Vector3 = (wp_var as Vector3) if (wp_var is Vector3) else node.global_position
	if not wpos.is_finite():
		return
	var lbl_var: Variant = node.get("npc_label")
	var wlbl: String = _sanitize_text(str(lbl_var).strip_edges()) if lbl_var != null else ""
	if wlbl.is_empty():
		wlbl = "PROF. WITT"
	var ug_var: Variant = node.get("is_underground")
	var is_ug: bool = bool(ug_var) if typeof(ug_var) == TYPE_BOOL else (wpos.y < -5.0)
	_witt_markers.append({
		"pos": Vector2(wpos.x, wpos.z),
		"label": wlbl,
		"underground": is_ug,
	})


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(THEME_FACTORY_PATH) as GDScript
	return _tf


func _get_radar_font(role: StringName = &"mono_bold") -> Font:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"get_font"):
		var f_var: Variant = tf.call(&"get_font", role)
		if f_var is Font:
			return f_var as Font
	return ThemeDB.fallback_font


func _sanitize_text(text: String) -> String:
	if text.is_empty():
		return text
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"sanitize_editorial_text"):
		return str(tf.call(&"sanitize_editorial_text", text))
	return text


# ==============================================================================
# 2D Editorial Radar Renderer (Shared Between Compact Radar & Full Map)
# ==============================================================================

func _draw_minimap_radar() -> void:
	if _mini_overlay == null:
		return
	var sz: Vector2 = _mini_overlay.size
	if sz.x < 16.0 or sz.y < 16.0:
		return

	var map_rect := Rect2(Vector2.ZERO, sz)
	var center_world := Vector2(_player_pos.x, _player_pos.z)
	_draw_campus_map_layer(
		_mini_overlay,
		map_rect,
		center_world,
		MINI_HALF_EXTENT_M,
		false,
		_player_underground
	)

	# Restrained 1px inner architectural hairline.
	_mini_overlay.draw_rect(map_rect.grow(-0.5), Color(1.0, 1.0, 1.0, 0.10), false, 1.0)

	# Clean floating minimalist 'N' compass indicator at top-center (no box/hex/brackets).
	var display_font: Font = _get_radar_font(&"display_semibold")
	if display_font != null:
		var cx: float = sz.x * 0.5
		var n_sz: Vector2 = display_font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		var n_pos := Vector2(cx - n_sz.x * 0.5, 14.0)
		_mini_overlay.draw_string(display_font, n_pos + Vector2(0.0, 1.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_TEXT_SHADOW)
		_mini_overlay.draw_string(display_font, n_pos, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_TEXT)


func _draw_full_campus_map() -> void:
	if _full_map_canvas == null:
		return
	var sz: Vector2 = _full_map_canvas.size
	if sz.x < 32.0 or sz.y < 32.0:
		return
	var side: float = minf(sz.x, sz.y)
	var origin := Vector2((sz.x - side) * 0.5, (sz.y - side) * 0.5)
	var map_rect := Rect2(origin, Vector2(side, side))

	_draw_campus_map_layer(
		_full_map_canvas,
		map_rect,
		Vector2.ZERO,
		FULL_HALF_EXTENT_M,
		true,
		_show_tunnels_on_full_map or _player_underground
	)

	# Clean 1px architectural perimeter hairline (zero corner L-brackets).
	_full_map_canvas.draw_rect(map_rect, COLOR_HAIRLINE, false, 1.0)

	# Floating minimalist 'N' north marker at top-center of map sheet.
	var display_font: Font = _get_radar_font(&"display_semibold")
	if display_font != null:
		var cx: float = map_rect.position.x + map_rect.size.x * 0.5
		var n_sz: Vector2 = display_font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		var n_pos := Vector2(cx - n_sz.x * 0.5, map_rect.position.y + 16.0)
		_full_map_canvas.draw_string(display_font, n_pos + Vector2(0.0, 1.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_TEXT_SHADOW)
		_full_map_canvas.draw_string(display_font, n_pos, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, COLOR_TEXT)


func _draw_campus_map_layer(
	canvas: Control,
	map_rect: Rect2,
	center_world: Vector2,
	half_extent_m: float,
	show_labels: bool,
	show_tunnels: bool
) -> void:
	var veil_col: Color = COLOR_MATTE_BG if show_labels else (COLOR_RADAR_HEADLESS if _is_headless else COLOR_RADAR_VEIL)
	canvas.draw_rect(map_rect, veil_col, true)

	var px_per_m: float = map_rect.size.x / (half_extent_m * 2.0)
	var half_extent_z: float = half_extent_m * (map_rect.size.y / maxf(1.0, map_rect.size.x))
	var mono_font: Font = _get_radar_font(&"mono_bold")
	var mono_reg: Font = _get_radar_font(&"mono_regular")
	var display_font: Font = _get_radar_font(&"display_semibold")

	# 1. Whisper-subtle architectural metric grid lines (40m radar / 100m full map).
	var step_m: float = 100.0 if show_labels else 40.0
	var min_x: float = floorf((center_world.x - half_extent_m) / step_m) * step_m
	var max_x: float = center_world.x + half_extent_m
	var gx: float = min_x
	while gx <= max_x:
		var p_top: Vector2 = world_to_map_point(Vector3(gx, 0.0, center_world.y - half_extent_z), map_rect, center_world, half_extent_m)
		var p_bot: Vector2 = world_to_map_point(Vector3(gx, 0.0, center_world.y + half_extent_z), map_rect, center_world, half_extent_m)
		if p_top.x >= map_rect.position.x and p_top.x <= map_rect.end.x:
			canvas.draw_line(Vector2(p_top.x, map_rect.position.y), Vector2(p_bot.x, map_rect.end.y), COLOR_GRID, 1.0)
		gx += step_m

	var min_z: float = floorf((center_world.y - half_extent_z) / step_m) * step_m
	var max_z: float = center_world.y + half_extent_z
	var gz: float = min_z
	while gz <= max_z:
		var p_left: Vector2 = world_to_map_point(Vector3(center_world.x - half_extent_m, 0.0, gz), map_rect, center_world, half_extent_m)
		var p_right: Vector2 = world_to_map_point(Vector3(center_world.x + half_extent_m, 0.0, gz), map_rect, center_world, half_extent_m)
		if p_left.y >= map_rect.position.y and p_left.y <= map_rect.end.y:
			canvas.draw_line(Vector2(map_rect.position.x, p_left.y), Vector2(map_rect.end.x, p_right.y), COLOR_GRID, 1.0)
		gz += step_m

	# 1b. Subtle single 40m orientation hairline ring on compact radar.
	if not show_labels:
		var radar_center: Vector2 = map_rect.position + map_rect.size * 0.5
		var r40_px: float = 40.0 * px_per_m
		canvas.draw_arc(radar_center, r40_px, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.065), 1.0)

	# 2. Memorial Mall grass & Engineering Mall plaza zones.
	_draw_world_rect(canvas, MEMORIAL_MALL_RECT, map_rect, center_world, half_extent_m, COLOR_GRASS, Color(COLOR_SAGE.r, COLOR_SAGE.g, COLOR_SAGE.b, 0.16))
	_draw_world_rect(canvas, ENGINEERING_MALL_RECT, map_rect, center_world, half_extent_m, Color(0.082, 0.098, 0.125, 0.48), Color(1.0, 1.0, 1.0, 0.08))

	# Bell Tower 90x90m Boss Plaza footprint.
	_draw_world_rect(canvas, Rect2(-45.0, -45.0, 90.0, 90.0), map_rect, center_world, half_extent_m, Color(0.110, 0.102, 0.090, 0.30), Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.24))

	# 3. 9 Canonical West Lafayette roads & pedestrian malls (#1E232B dark slate).
	for road: Dictionary in _cached_roads:
		var rs: Vector2 = road["start"] as Vector2
		var re: Vector2 = road["end"] as Vector2
		var p0: Vector2 = world_to_map_point(Vector3(rs.x, 0.0, rs.y), map_rect, center_world, half_extent_m)
		var p1: Vector2 = world_to_map_point(Vector3(re.x, 0.0, re.y), map_rect, center_world, half_extent_m)
		var is_mall: bool = bool(road.get("mall", false))
		var road_w: float = maxf(2.0, float(road.get("width", 12.0)) * px_per_m)
		if not is_mall:
			canvas.draw_line(p0, p1, COLOR_ROAD_CASING, road_w + 1.5)
		canvas.draw_line(p0, p1, COLOR_MALL if is_mall else COLOR_ROAD, road_w)
		if not is_mall:
			canvas.draw_line(p0, p1, Color(1.0, 1.0, 1.0, 0.07), 1.0)
		if show_labels and mono_reg != null:
			var mid: Vector2 = (p0 + p1) * 0.5
			if map_rect.has_point(mid):
				canvas.draw_string(mono_reg, mid + Vector2(-24.0, -4.0), String(road.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(COLOR_MUTED.r, COLOR_MUTED.g, COLOR_MUTED.b, 0.80))

	# 4. Engineering Fountain 55m Cryo-Fog stealth basin (muted steel #91A2B5).
	var ftn_px: Vector2 = world_to_map_point(SchemasScript.POS_ENGINEERING_FOUNTAIN, map_rect, center_world, half_extent_m)
	var cryo_r_px: float = 55.0 * px_per_m
	if map_rect.grow(cryo_r_px).has_point(ftn_px):
		canvas.draw_circle(ftn_px, cryo_r_px, Color(COLOR_STEEL.r, COLOR_STEEL.g, COLOR_STEEL.b, 0.22))
		var dash_count: int = 24
		for s: int in range(dash_count):
			var a0: float = TAU * (float(s) / float(dash_count))
			var a1: float = TAU * ((float(s) + 0.55) / float(dash_count))
			canvas.draw_arc(ftn_px, cryo_r_px, a0, a1, 4, Color(COLOR_STEEL.r, COLOR_STEEL.g, COLOR_STEEL.b, 0.45), 1.2)

	# 5. Sweeping Bell Tower Panopticon LIDAR cone (restrained matte gold -> muted crimson).
	var bt_px: Vector2 = world_to_map_point(SchemasScript.POS_BELL_TOWER, map_rect, center_world, half_extent_m)
	var sweep_r_px: float = 180.0 * px_per_m
	if map_rect.grow(sweep_r_px).has_point(bt_px):
		var sweep_base: Color = COLOR_CRIMSON if _panopticon_tracking else COLOR_GOLD_MATTE
		# Soft trailing wake behind the sweep beam
		var wake_pts := PackedVector2Array([bt_px])
		var wake_start: float = _sweep_angle_rad - deg_to_rad(30.0)
		var wake_end: float = _sweep_angle_rad - deg_to_rad(13.0)
		for seg_w: int in range(6):
			var tw: float = float(seg_w) / 5.0
			var ang_w: float = lerpf(wake_start, wake_end, tw)
			wake_pts.append(bt_px + Vector2(cos(ang_w), sin(ang_w)) * sweep_r_px)
		canvas.draw_colored_polygon(wake_pts, Color(sweep_base.r, sweep_base.g, sweep_base.b, 0.09 if _panopticon_tracking else 0.05))

		# Main focused LIDAR sweep cone (0.14 idle matte-gold, 0.24 muted crimson on lock)
		var cone_half: float = deg_to_rad(13.5)
		var cone_pts := PackedVector2Array([bt_px])
		for seg: int in range(7):
			var t: float = float(seg) / 6.0
			var ang: float = _sweep_angle_rad - cone_half + t * cone_half * 2.0
			cone_pts.append(bt_px + Vector2(cos(ang), sin(ang)) * sweep_r_px)
		canvas.draw_colored_polygon(cone_pts, Color(sweep_base.r, sweep_base.g, sweep_base.b, 0.24 if _panopticon_tracking else 0.14))

		# Subtle inner focus wedge
		var core_half: float = deg_to_rad(4.5)
		var core_pts := PackedVector2Array([bt_px])
		for seg_c: int in range(5):
			var tc: float = float(seg_c) / 4.0
			var ang_c: float = _sweep_angle_rad - core_half + tc * core_half * 2.0
			core_pts.append(bt_px + Vector2(cos(ang_c), sin(ang_c)) * sweep_r_px)
		canvas.draw_colored_polygon(core_pts, Color(sweep_base.r, sweep_base.g, sweep_base.b, 0.14 if _panopticon_tracking else 0.08))

		# Restrained leading edge ray and range arc cap
		var trail_col := Color(sweep_base.r, sweep_base.g, sweep_base.b, 0.28 if _panopticon_tracking else 0.18)
		var lead_col := Color(sweep_base.r, sweep_base.g, sweep_base.b, 0.60 if _panopticon_tracking else 0.40)
		canvas.draw_line(bt_px, cone_pts[1], trail_col, 1.0)
		canvas.draw_line(bt_px, cone_pts[cone_pts.size() - 1], lead_col, 1.2)
		canvas.draw_arc(bt_px, sweep_r_px, _sweep_angle_rad - cone_half, _sweep_angle_rad + cone_half, 10, Color(sweep_base.r, sweep_base.g, sweep_base.b, 0.45 if _panopticon_tracking else 0.30), 1.0)

	# 6. 8 Major Landmarks + 5 Secondary Structures (#171B22 footprints + rgba(255,255,255,0.12) outline).
	for lm: Dictionary in LANDMARK_RECTS:
		var pos2: Vector2 = lm["pos"] as Vector2
		var sz2: Vector2 = lm["size"] as Vector2
		var is_major: bool = bool(lm.get("major", false))
		var is_circle: bool = bool(lm.get("circle", false))
		var center_px: Vector2 = world_to_map_point(Vector3(pos2.x, 0.0, pos2.y), map_rect, center_world, half_extent_m)
		if is_circle:
			var rad_px: float = maxf(3.0, (sz2.x * 0.5) * px_per_m)
			if map_rect.grow(rad_px).has_point(center_px):
				canvas.draw_circle(center_px, rad_px, Color(0.118, 0.149, 0.184, 0.88))
				canvas.draw_arc(center_px, rad_px, 0.0, TAU, 20, Color(COLOR_STEEL.r, COLOR_STEEL.g, COLOR_STEEL.b, 0.62), 1.2)
		else:
			var wr := Rect2(pos2 - sz2 * 0.5, sz2)
			var fill_col: Color = COLOR_BUILDING if is_major else COLOR_BUILDING_MINOR
			var border_col: Color = Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.65) if lm["id"] == &"bell_tower" else (COLOR_BUILDING_BORDER if is_major else Color(1.0, 1.0, 1.0, 0.09))
			_draw_world_rect(canvas, wr, map_rect, center_world, half_extent_m, fill_col, border_col)

		if show_labels and is_major and display_font != null and map_rect.has_point(center_px):
			var lbl: String = String(lm.get("label", ""))
			var lpos: Vector2 = center_px + Vector2(-26.0, -6.0)
			canvas.draw_string(display_font, lpos + Vector2(0.0, 1.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_TEXT_SHADOW)
			canvas.draw_string(display_font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_TEXT)

	# Knoy Garage Bay indicator (+250, 0, -140).
	var garage_px: Vector2 = world_to_map_point(SchemasScript.POS_KNOY_GARAGE_DOOR, map_rect, center_world, half_extent_m)
	if map_rect.has_point(garage_px):
		var g_rect := Rect2(garage_px - Vector2(3.0, 3.0), Vector2(6.0, 6.0))
		canvas.draw_rect(g_rect, COLOR_GOLD_MATTE, true)
		canvas.draw_rect(g_rect, COLOR_DARK_INK, false, 1.0)

	# 7. -12m Underground Steam Tunnels (when underground or toggled on Full Map).
	if show_tunnels:
		for seg: Array in STEAM_TUNNEL_SEGMENTS:
			var a2: Vector2 = seg[0] as Vector2
			var b2: Vector2 = seg[1] as Vector2
			var pa: Vector2 = world_to_map_point(Vector3(a2.x, -12.0, a2.y), map_rect, center_world, half_extent_m)
			var pb: Vector2 = world_to_map_point(Vector3(b2.x, -12.0, b2.y), map_rect, center_world, half_extent_m)
			canvas.draw_line(pa, pb, COLOR_TUNNEL, 2.2 if show_labels else 1.8)
		var j4b_px: Vector2 = world_to_map_point(SchemasScript.POS_JUNCTION_4B, map_rect, center_world, half_extent_m)
		if map_rect.has_point(j4b_px):
			canvas.draw_circle(j4b_px, 4.2, COLOR_GOLD_MATTE)
			if show_labels and mono_font != null:
				canvas.draw_string(mono_font, j4b_px + Vector2(6.0, 4.0), "JUNCTION 4B", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_GOLD_SOFT)

	# 8. 6 Steam Tunnel Hatches (Matte Purdue Gold diamonds).
	for hatch_key: Variant in SchemasScript.STEAM_HATCH_POSITIONS.keys():
		var hp: Vector3 = SchemasScript.STEAM_HATCH_POSITIONS[hatch_key] as Vector3
		var h_px: Vector2 = world_to_map_point(hp, map_rect, center_world, half_extent_m)
		if map_rect.has_point(h_px):
			var r: float = 3.8 if show_labels else 3.0
			var diamond := PackedVector2Array([
				h_px + Vector2(0.0, -r),
				h_px + Vector2(r, 0.0),
				h_px + Vector2(0.0, r),
				h_px + Vector2(-r, 0.0),
			])
			canvas.draw_colored_polygon(diamond, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.88))
			canvas.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), COLOR_DARK_INK, 1.0)

	# 9. 16 Blue-Light Emergency Callboxes (Muted steel-blue dots).
	for cb_pos: Vector3 in SchemasScript.CALLBOX_POSITIONS:
		var cb_px: Vector2 = world_to_map_point(cb_pos, map_rect, center_world, half_extent_m)
		if map_rect.has_point(cb_px):
			canvas.draw_circle(cb_px, 4.4 if show_labels else 3.4, Color(COLOR_CALLBOX_STEEL.r, COLOR_CALLBOX_STEEL.g, COLOR_CALLBOX_STEEL.b, 0.20))
			canvas.draw_circle(cb_px, 2.4 if show_labels else 1.9, COLOR_CALLBOX_STEEL)

	# 10. Live Vehicle, Enemy & Boss blips.
	for v2: Vector2 in _vehicle_markers:
		var vp: Vector2 = world_to_map_point(Vector3(v2.x, 0.0, v2.y), map_rect, center_world, half_extent_m)
		if map_rect.has_point(vp):
			var v_rect := Rect2(vp - Vector2(2.8, 2.8), Vector2(5.6, 5.6))
			canvas.draw_rect(v_rect, COLOR_DARK_INK, true)
			canvas.draw_rect(v_rect, COLOR_STEEL, false, 1.2)
			canvas.draw_circle(vp, 1.0, COLOR_TEXT)
	for e2: Vector2 in _enemy_markers:
		var ep: Vector2 = world_to_map_point(Vector3(e2.x, 0.0, e2.y), map_rect, center_world, half_extent_m)
		if map_rect.has_point(ep):
			canvas.draw_circle(ep, 3.4, COLOR_DARK_INK)
			canvas.draw_circle(ep, 2.6, COLOR_CRIMSON)
	for b2: Vector2 in _boss_markers:
		var bp: Vector2 = world_to_map_point(Vector3(b2.x, 0.0, b2.y), map_rect, center_world, half_extent_m)
		if map_rect.has_point(bp):
			var boss_r: float = 5.4 + 1.2 * sin(_pulse_time * 5.0)
			canvas.draw_circle(bp, boss_r, Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.26))
			canvas.draw_circle(bp, 3.8, COLOR_CRIMSON)
			canvas.draw_arc(bp, 4.4, 0.0, TAU, 14, COLOR_GOLD_MATTE, 1.4)

	# 10b. Professor Witt Academic Mentor Beacons (M_WITT_NPC surface/underground layer-filtered).
	# Restrained matte Purdue Gold #CFA752 diamond + crisp dark [W] label (ZERO cyan).
	for wm: Dictionary in _witt_markers:
		var is_ug: bool = bool(wm.get("underground", false))
		var show_beacon: bool = (
			(_player_underground or (show_labels and show_tunnels))
			if is_ug
			else (not _player_underground)
		)
		if not show_beacon:
			continue
		var w2: Vector2 = wm.get("pos", Vector2.ZERO) as Vector2
		var w_px: Vector2 = world_to_map_point(Vector3(w2.x, 0.0, w2.y), map_rect, center_world, half_extent_m)
		if not map_rect.has_point(w_px):
			continue
		var pulse_t: float = 0.5 + 0.5 * sin(_pulse_time * 3.0)
		var aura_r: float = lerpf(6.5, 9.6, pulse_t)
		var aura_a: float = lerpf(0.42, 0.12, pulse_t)
		canvas.draw_circle(w_px, aura_r, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, aura_a * 0.30))
		canvas.draw_arc(w_px, aura_r, 0.0, TAU, 20, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, aura_a), 1.1)
		var w_core := PackedVector2Array([
			w_px + Vector2(0.0, -4.6),
			w_px + Vector2(4.6, 0.0),
			w_px + Vector2(0.0, 4.6),
			w_px + Vector2(-4.6, 0.0),
		])
		canvas.draw_colored_polygon(w_core, COLOR_GOLD_MATTE)
		canvas.draw_polyline(PackedVector2Array([w_core[0], w_core[1], w_core[2], w_core[3], w_core[0]]), COLOR_DARK_INK, 1.1)
		canvas.draw_circle(w_px, 1.2, COLOR_TEXT)

		if show_labels:
			if display_font != null:
				var wlbl: String = String(wm.get("label", "PROF. WITT"))
				if is_ug and not _player_underground:
					wlbl = "%s (-12m)" % wlbl
				var lbl_sz: Vector2 = display_font.get_string_size(wlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
				var pill_pos := Vector2(
					clampf(w_px.x + 8.0, map_rect.position.x + 4.0, map_rect.end.x - lbl_sz.x - 10.0),
					clampf(w_px.y - 8.0, map_rect.position.y + 4.0, map_rect.end.y - 18.0)
				)
				var pill_rect := Rect2(pill_pos, Vector2(lbl_sz.x + 8.0, 15.0))
				canvas.draw_rect(pill_rect, Color(0.055, 0.067, 0.086, 0.90), true)
				canvas.draw_rect(pill_rect, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.55), false, 1.0)
				canvas.draw_string(display_font, pill_pos + Vector2(4.0, 11.0), wlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_GOLD_MATTE)
		else:
			if mono_font != null:
				var tag: String = "[W]"
				var tag_sz: Vector2 = mono_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
				var b_pos := Vector2(
					clampf(w_px.x + 6.0, map_rect.position.x + 3.0, map_rect.end.x - tag_sz.x - 7.0),
					clampf(w_px.y - 11.0, map_rect.position.y + 18.0, map_rect.end.y - 15.0)
				)
				var b_rect := Rect2(b_pos, Vector2(tag_sz.x + 5.0, 12.0))
				canvas.draw_rect(b_rect, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.94), true)
				canvas.draw_string(mono_font, b_pos + Vector2(2.5, 9.5), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COLOR_DARK_INK)

	# 10c. Activity Hub Beacons (Circuit Workbench & Railgun Target Gallery — Muted Sage diamond).
	for hm: Dictionary in _activity_hub_markers:
		var hub_ug: bool = bool(hm.get("underground", false))
		var show_hub: bool = (
			(_player_underground or (show_labels and show_tunnels))
			if hub_ug
			else (not _player_underground)
		)
		if not show_hub:
			continue
		var h2: Vector2 = hm.get("pos", Vector2.ZERO) as Vector2
		var h_px: Vector2 = world_to_map_point(Vector3(h2.x, 0.0, h2.y), map_rect, center_world, half_extent_m)
		if not map_rect.has_point(h_px):
			continue
		var hr: float = 4.4 if show_labels else 3.6
		var h_dia := PackedVector2Array([
			h_px + Vector2(0.0, -hr),
			h_px + Vector2(hr, 0.0),
			h_px + Vector2(0.0, hr),
			h_px + Vector2(-hr, 0.0),
		])
		canvas.draw_colored_polygon(h_dia, COLOR_SAGE)
		canvas.draw_polyline(PackedVector2Array([h_dia[0], h_dia[1], h_dia[2], h_dia[3], h_dia[0]]), COLOR_DARK_INK, 1.0)
		canvas.draw_circle(h_px, 1.1, COLOR_TEXT)
		if show_labels and mono_font != null:
			var hlbl: String = String(hm.get("label", "ACTIVITY HUB"))
			var hsz: Vector2 = mono_font.get_string_size(hlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
			var hp_pos := Vector2(
				clampf(h_px.x + 7.0, map_rect.position.x + 4.0, map_rect.end.x - hsz.x - 10.0),
				clampf(h_px.y - 7.0, map_rect.position.y + 4.0, map_rect.end.y - 16.0)
			)
			var hp_rect := Rect2(hp_pos, Vector2(hsz.x + 6.0, 13.0))
			canvas.draw_rect(hp_rect, Color(0.055, 0.067, 0.086, 0.90), true)
			canvas.draw_rect(hp_rect, Color(COLOR_SAGE.r, COLOR_SAGE.g, COLOR_SAGE.b, 0.50), false, 1.0)
			canvas.draw_string(mono_font, hp_pos + Vector2(3.0, 10.0), hlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COLOR_SAGE)

	# 10d. Story Ally & Ambient Resistance NPC Beacons (M_CONTENT_NPCS editorial harmonized).
	for am: Dictionary in _story_ally_markers:
		var ally_ug: bool = bool(am.get("underground", false))
		var show_ally: bool = (
			(_player_underground or (show_labels and show_tunnels))
			if ally_ug
			else (not _player_underground)
		)
		if not show_ally:
			continue
		var a2: Vector2 = am.get("pos", Vector2.ZERO) as Vector2
		var a_px: Vector2 = world_to_map_point(Vector3(a2.x, 0.0, a2.y), map_rect, center_world, half_extent_m)
		if not map_rect.has_point(a_px):
			continue
		var is_major_ally: bool = bool(am.get("major", false))
		var ally_col: Color = am.get("color", COLOR_GOLD_MATTE) as Color

		if is_major_ally:
			var a_pulse: float = 0.5 + 0.5 * sin(_pulse_time * 3.0)
			var a_aura_r: float = lerpf(5.6, 8.4, a_pulse)
			canvas.draw_circle(a_px, a_aura_r, Color(ally_col.r, ally_col.g, ally_col.b, lerpf(0.18, 0.05, a_pulse)))
			var a_core := PackedVector2Array([
				a_px + Vector2(0.0, -4.0),
				a_px + Vector2(4.0, 0.0),
				a_px + Vector2(0.0, 4.0),
				a_px + Vector2(-4.0, 0.0),
			])
			canvas.draw_colored_polygon(a_core, ally_col)
			canvas.draw_polyline(PackedVector2Array([a_core[0], a_core[1], a_core[2], a_core[3], a_core[0]]), COLOR_DARK_INK, 1.0)
			canvas.draw_circle(a_px, 1.1, COLOR_DARK_INK)

			if show_labels:
				if display_font != null:
					var albl: String = String(am.get("label", "ALLY"))
					if ally_ug and not _player_underground:
						albl = "%s (-12m)" % albl
					var asz: Vector2 = display_font.get_string_size(albl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
					var ap_pos := Vector2(
						clampf(a_px.x + 8.0, map_rect.position.x + 4.0, map_rect.end.x - asz.x - 10.0),
						clampf(a_px.y - 8.0, map_rect.position.y + 4.0, map_rect.end.y - 18.0)
					)
					var ap_rect := Rect2(ap_pos, Vector2(asz.x + 8.0, 15.0))
					canvas.draw_rect(ap_rect, Color(0.055, 0.067, 0.086, 0.90), true)
					canvas.draw_rect(ap_rect, Color(ally_col.r, ally_col.g, ally_col.b, 0.45), false, 1.0)
					canvas.draw_string(display_font, ap_pos + Vector2(4.0, 11.0), albl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, ally_col)
			else:
				var atag_raw: String = String(am.get("tag", ""))
				if not atag_raw.is_empty() and mono_font != null:
					var atag: String = "[%s]" % atag_raw
					var tsz: Vector2 = mono_font.get_string_size(atag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
					var tb_pos := Vector2(
						clampf(a_px.x + 6.0, map_rect.position.x + 3.0, map_rect.end.x - tsz.x - 7.0),
						clampf(a_px.y - 11.0, map_rect.position.y + 18.0, map_rect.end.y - 15.0)
					)
					var tb_rect := Rect2(tb_pos, Vector2(tsz.x + 5.0, 12.0))
					canvas.draw_rect(tb_rect, Color(0.055, 0.067, 0.086, 0.90), true)
					canvas.draw_rect(tb_rect, Color(ally_col.r, ally_col.g, ally_col.b, 0.50), false, 1.0)
					canvas.draw_string(mono_font, tb_pos + Vector2(2.5, 9.5), atag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, ally_col)
		else:
			# Compact muted matte-gold dot on radar; label on [M] Full Map.
			canvas.draw_circle(a_px, 2.8, COLOR_DARK_INK)
			canvas.draw_circle(a_px, 2.0, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.85))
			if show_labels and mono_reg != null:
				var amb_lbl: String = String(am.get("label", "ALLY"))
				var msz: Vector2 = mono_reg.get_string_size(amb_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
				var mp_pos := Vector2(
					clampf(a_px.x + 6.0, map_rect.position.x + 4.0, map_rect.end.x - msz.x - 8.0),
					clampf(a_px.y - 6.0, map_rect.position.y + 4.0, map_rect.end.y - 14.0)
				)
				canvas.draw_string(mono_reg, mp_pos + Vector2(0.0, 9.0), amb_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COLOR_MUTED)

	# 11. Active Objective GPS Waypoint + matte gold dashed route + edge-clamped chevron.
	var player_px: Vector2 = world_to_map_point(_player_pos, map_rect, center_world, half_extent_m)
	if _has_waypoint:
		var wp_px: Vector2 = world_to_map_point(waypoint, map_rect, center_world, half_extent_m)
		var clamped_wp := Vector2(
			clampf(wp_px.x, map_rect.position.x + 8.0, map_rect.end.x - 8.0),
			clampf(wp_px.y, map_rect.position.y + 8.0, map_rect.end.y - 8.0)
		)
		canvas.draw_dashed_line(player_px, clamped_wp, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.74), 1.5, 5.0)
		var pulse_r: float = 6.8 + 2.0 * sin(_pulse_time * 4.5)
		if map_rect.has_point(wp_px):
			canvas.draw_arc(wp_px, pulse_r, 0.0, TAU, 16, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.50), 1.2)
			var w_dia := PackedVector2Array([
				wp_px + Vector2(0.0, -4.8),
				wp_px + Vector2(4.8, 0.0),
				wp_px + Vector2(0.0, 4.8),
				wp_px + Vector2(-4.8, 0.0),
			])
			canvas.draw_colored_polygon(w_dia, COLOR_GOLD_MATTE)
			canvas.draw_polyline(PackedVector2Array([w_dia[0], w_dia[1], w_dia[2], w_dia[3], w_dia[0]]), COLOR_DARK_INK, 1.0)
		else:
			# Edge-clamped directional matte gold chevron pointing toward off-radar objective.
			var dir: Vector2 = (wp_px - player_px).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var tip: Vector2 = clamped_wp + dir * 5.0
			var left_pt: Vector2 = clamped_wp - dir * 4.0 + perp * 4.2
			var right_pt: Vector2 = clamped_wp - dir * 4.0 - perp * 4.2
			canvas.draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), COLOR_GOLD_MATTE)

	# 11b. Separate Custom GPS Pin Channel (Matte Purdue Gold & Warm Off-White — never overwrites mission waypoint!).
	if _has_custom_waypoint:
		var cwp_px: Vector2 = world_to_map_point(_custom_waypoint, map_rect, center_world, half_extent_m)
		var clamped_cwp := Vector2(
			clampf(cwp_px.x, map_rect.position.x + 8.0, map_rect.end.x - 8.0),
			clampf(cwp_px.y, map_rect.position.y + 8.0, map_rect.end.y - 8.0)
		)
		canvas.draw_dashed_line(player_px, clamped_cwp, Color(COLOR_TEXT.r, COLOR_TEXT.g, COLOR_TEXT.b, 0.72), 1.5, 5.0)
		var c_pulse_r: float = 6.6 + 2.0 * sin(_pulse_time * 4.2)
		if map_rect.has_point(cwp_px):
			canvas.draw_arc(cwp_px, c_pulse_r, 0.0, TAU, 16, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.52), 1.2)
			var c_dia := PackedVector2Array([
				cwp_px + Vector2(0.0, -4.8),
				cwp_px + Vector2(4.8, 0.0),
				cwp_px + Vector2(0.0, 4.8),
				cwp_px + Vector2(-4.8, 0.0),
			])
			canvas.draw_colored_polygon(c_dia, COLOR_TEXT)
			canvas.draw_polyline(PackedVector2Array([c_dia[0], c_dia[1], c_dia[2], c_dia[3], c_dia[0]]), COLOR_GOLD_MATTE, 1.4)
			canvas.draw_circle(cwp_px, 1.3, COLOR_DARK_INK)
			if show_labels and mono_font != null and not _custom_waypoint_label.is_empty():
				var plbl: String = "PIN: %s" % _sanitize_text(_custom_waypoint_label)
				var psz: Vector2 = mono_font.get_string_size(plbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
				var pp_pos := Vector2(
					clampf(cwp_px.x + 8.0, map_rect.position.x + 4.0, map_rect.end.x - psz.x - 10.0),
					clampf(cwp_px.y + 4.0, map_rect.position.y + 4.0, map_rect.end.y - 16.0)
				)
				var pp_rect := Rect2(pp_pos, Vector2(psz.x + 6.0, 13.0))
				canvas.draw_rect(pp_rect, Color(0.055, 0.067, 0.086, 0.90), true)
				canvas.draw_rect(pp_rect, Color(COLOR_GOLD_MATTE.r, COLOR_GOLD_MATTE.g, COLOR_GOLD_MATTE.b, 0.55), false, 1.0)
				canvas.draw_string(mono_font, pp_pos + Vector2(3.0, 10.0), plbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COLOR_TEXT)
		else:
			# Edge-clamped subtle diamond-chevron pointing toward off-radar custom GPS pin.
			var cdir: Vector2 = (cwp_px - player_px).normalized()
			var cperp := Vector2(-cdir.y, cdir.x)
			var ctip: Vector2 = clamped_cwp + cdir * 5.0
			var cleft_pt: Vector2 = clamped_cwp + cperp * 3.8
			var ctail_pt: Vector2 = clamped_cwp - cdir * 3.8
			var cright_pt: Vector2 = clamped_cwp - cperp * 3.8
			var cchev := PackedVector2Array([ctip, cleft_pt, ctail_pt, cright_pt])
			canvas.draw_colored_polygon(cchev, COLOR_TEXT)
			canvas.draw_polyline(PackedVector2Array([ctip, cleft_pt, ctail_pt, cright_pt, ctip]), COLOR_GOLD_MATTE, 1.2)

	# 12. Player heading cone & directional arrow (heading_2d = -player_yaw).
	if map_rect.has_point(player_px):
		var heading_2d: float = -_player_yaw
		var fwd: Vector2 = Vector2(0.0, -1.0).rotated(heading_2d)
		var right_v: Vector2 = Vector2(1.0, 0.0).rotated(heading_2d)
		var fov_len: float = 24.0 if not show_labels else 28.0
		var fov_left: Vector2 = player_px + fwd.rotated(-0.48) * fov_len
		var fov_right: Vector2 = player_px + fwd.rotated(0.48) * fov_len
		canvas.draw_colored_polygon(
			PackedVector2Array([player_px, fov_left, fov_right]),
			Color(COLOR_TEXT.r, COLOR_TEXT.g, COLOR_TEXT.b, 0.12)
		)
		var arrow := PackedVector2Array([
			player_px + fwd * 7.5,
			player_px - fwd * 4.5 + right_v * 5.0,
			player_px - fwd * 2.0,
			player_px - fwd * 4.5 - right_v * 5.0,
		])
		canvas.draw_colored_polygon(arrow, COLOR_TEXT)
		canvas.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), COLOR_DARK_INK, 1.2)


func _draw_world_rect(
	canvas: Control,
	world_rect: Rect2,
	map_rect: Rect2,
	center_world: Vector2,
	half_extent_m: float,
	fill_col: Color,
	border_col: Color
) -> void:
	var tl: Vector2 = world_to_map_point(Vector3(world_rect.position.x, 0.0, world_rect.position.y), map_rect, center_world, half_extent_m)
	var br: Vector2 = world_to_map_point(Vector3(world_rect.end.x, 0.0, world_rect.end.y), map_rect, center_world, half_extent_m)
	var screen_rect := Rect2(tl, br - tl)
	if not screen_rect.intersects(map_rect):
		return
	var clipped: Rect2 = screen_rect.intersection(map_rect)
	if clipped.size.x > 0.5 and clipped.size.y > 0.5:
		canvas.draw_rect(clipped, fill_col, true)
		canvas.draw_rect(clipped, border_col, false, 1.0)


# ==============================================================================
# Single Reusable [M] Full Campus Map Overlay (ZERO Extra SubViewports)
# ==============================================================================

func _build_full_map_overlay() -> void:
	if _full_map_host == null or _full_map_overlay != null:
		return

	var tf: GDScript = _get_theme_factory()

	_full_map_overlay = Control.new()
	_full_map_overlay.name = "FullMapOverlay"
	_full_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_full_map_overlay.visible = is_full_map
	_full_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_map_host.add_child(_full_map_overlay)

	var dimmer := ColorRect.new()
	dimmer.name = "FullMapDimmer"
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = COLOR_SCRIM
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_map_overlay.add_child(dimmer)

	var frame := Panel.new()
	frame.name = "FullMapFrame"
	frame.anchor_left = 0.07
	frame.anchor_top = 0.06
	frame.anchor_right = 0.93
	frame.anchor_bottom = 0.94
	frame.clip_contents = true
	var applied_glass: bool = false
	if tf != null and tf.has_method(&"apply_glass_panel"):
		var mat_var: Variant = tf.call(
			&"apply_glass_panel",
			frame,
			COLOR_GOLD_MATTE,
			{
				"bg_top": Color(0.067, 0.082, 0.106, 0.90),
				"bg_bot": Color(0.055, 0.067, 0.086, 0.94),
				"border_color": COLOR_HAIRLINE,
				"border_thickness": 1.0,
				"corner_radius": 2.0,
				"left_accent_width": 0.0,
				"top_accent_width": 0.0,
			}
		)
		applied_glass = (mat_var is ShaderMaterial)
	if not applied_glass:
		var frame_style := _make_editorial_fallback(COLOR_MATTE_BG, COLOR_HAIRLINE, 1, 0, 2, 0.0, 0.0)
		frame.add_theme_stylebox_override(&"panel", frame_style)
	_full_map_overlay.add_child(frame)

	var header_lbl := Label.new()
	header_lbl.name = "FullMapHeaderLabel"
	header_lbl.anchor_left = 0.0
	header_lbl.anchor_top = 0.0
	header_lbl.anchor_right = 0.66
	header_lbl.anchor_bottom = 0.0
	header_lbl.offset_left = 22.0
	header_lbl.offset_top = 12.0
	header_lbl.offset_right = -10.0
	header_lbl.offset_bottom = 42.0
	header_lbl.text = "West Lafayette Campus  ·  800m Grid"
	_style_full_map_label(tf, header_lbl, &"display_bold", 18, COLOR_TEXT, true)
	frame.add_child(header_lbl)

	var close_hint := Label.new()
	close_hint.name = "FullMapCloseHint"
	close_hint.anchor_left = 0.66
	close_hint.anchor_top = 0.0
	close_hint.anchor_right = 1.0
	close_hint.anchor_bottom = 0.0
	close_hint.offset_left = 0.0
	close_hint.offset_top = 15.0
	close_hint.offset_right = -22.0
	close_hint.offset_bottom = 42.0
	close_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	close_hint.text = "Left-Click Pin  ·  Right-Click Clear  ·  [M] / [Esc] Close"
	_style_full_map_label(tf, close_hint, &"mono_regular", 11, COLOR_MUTED, false)
	frame.add_child(close_hint)

	var header_div := ColorRect.new()
	header_div.name = "FullMapHeaderDivider"
	header_div.anchor_left = 0.0
	header_div.anchor_top = 0.0
	header_div.anchor_right = 1.0
	header_div.anchor_bottom = 0.0
	header_div.offset_left = 22.0
	header_div.offset_top = 45.0
	header_div.offset_right = -22.0
	header_div.offset_bottom = 46.0
	header_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_div.color = COLOR_HAIRLINE
	frame.add_child(header_div)

	_full_map_canvas = Control.new()
	_full_map_canvas.name = "FullMapCanvas"
	_full_map_canvas.anchor_left = 0.0
	_full_map_canvas.anchor_top = 0.0
	_full_map_canvas.anchor_right = 0.72
	_full_map_canvas.anchor_bottom = 1.0
	_full_map_canvas.offset_left = 22.0
	_full_map_canvas.offset_top = 56.0
	_full_map_canvas.offset_right = -12.0
	_full_map_canvas.offset_bottom = -22.0
	_full_map_canvas.clip_contents = true
	_full_map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_map_canvas.draw.connect(Callable(self, &"_draw_full_campus_map"))
	_full_map_canvas.gui_input.connect(Callable(self, &"_on_full_map_gui_input"))
	frame.add_child(_full_map_canvas)

	var sidebar := VBoxContainer.new()
	sidebar.name = "FullMapSidebar"
	sidebar.anchor_left = 0.72
	sidebar.anchor_top = 0.0
	sidebar.anchor_right = 1.0
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = 14.0
	sidebar.offset_top = 56.0
	sidebar.offset_right = -22.0
	sidebar.offset_bottom = -22.0
	sidebar.add_theme_constant_override(&"separation", 12)
	frame.add_child(sidebar)

	_full_map_coords_label = Label.new()
	_full_map_coords_label.name = "FullMapCoordsLabel"
	_full_map_coords_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_full_map_label(tf, _full_map_coords_label, &"mono_regular", 12, COLOR_TEXT, false)
	sidebar.add_child(_full_map_coords_label)

	_full_map_waypoint_label = Label.new()
	_full_map_waypoint_label.name = "FullMapWaypointLabel"
	_full_map_waypoint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_full_map_label(tf, _full_map_waypoint_label, &"mono_regular", 12, COLOR_GOLD_MATTE, false)
	sidebar.add_child(_full_map_waypoint_label)

	var sidebar_div := ColorRect.new()
	sidebar_div.name = "FullMapSidebarDivider"
	sidebar_div.custom_minimum_size = Vector2(0.0, 1.0)
	sidebar_div.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sidebar_div.color = COLOR_HAIRLINE
	sidebar.add_child(sidebar_div)

	var legend_lbl := Label.new()
	legend_lbl.name = "FullMapLegendLabel"
	legend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_full_map_label(tf, legend_lbl, &"mono_regular", 11, COLOR_MUTED, false)
	legend_lbl.text = (
		"MAP LEGEND\n"
		+ "• WHITE CHEVRON   : Maya (Heading)\n"
		+ "• GOLD [W]        : Prof. Witt (Mentor)\n"
		+ "• SAGE/GOLD/WHITE : Story Allies [V]/[T]/[S]\n"
		+ "• WHITE/GOLD PIN  : Custom GPS Pin\n"
		+ "• SAGE DIAMOND    : Activity Hubs\n"
		+ "• GOLD DIAMOND    : Objective / Hatches (6)\n"
		+ "• STEEL DOT       : Callboxes (16) / Vehicles\n"
		+ "• STEEL RING      : Fountain -196C Cryo-Fog\n"
		+ "• GOLD/RED CONE   : Bell Tower Panopticon\n"
		+ "• CRIMSON BLIP    : Hostiles / Boss\n"
		+ "• GOLD LINES      : -12m Steam Tunnels"
	)
	sidebar.add_child(legend_lbl)

	_full_map_tunnel_btn = Button.new()
	_full_map_tunnel_btn.name = "ToggleTunnelsButton"
	_full_map_tunnel_btn.text = "Toggle -12m Steam Tunnels"
	_full_map_tunnel_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_full_map_tunnel_btn.pressed.connect(Callable(self, &"_on_toggle_tunnels_pressed"))
	sidebar.add_child(_full_map_tunnel_btn)

	_full_map_clear_btn = Button.new()
	_full_map_clear_btn.name = "ClearWaypointButton"
	_full_map_clear_btn.text = "Clear GPS Waypoint"
	_full_map_clear_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_full_map_clear_btn.pressed.connect(Callable(self, &"clear_waypoint"))
	sidebar.add_child(_full_map_clear_btn)

	_full_map_close_btn = Button.new()
	_full_map_close_btn.name = "CloseFullMapButton"
	_full_map_close_btn.text = "[M] Return to Campus"
	_full_map_close_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_full_map_close_btn.pressed.connect(Callable(self, &"_on_close_map_pressed"))
	sidebar.add_child(_full_map_close_btn)

	_refresh_full_map_button_styles()
	_update_full_map_telemetry_labels()


func _style_full_map_label(
	tf: GDScript,
	lbl: Label,
	role: StringName,
	font_px: int,
	col: Color,
	shadow: bool
) -> void:
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, col, shadow)
	else:
		lbl.add_theme_font_size_override(&"font_size", font_px)
		lbl.add_theme_color_override(&"font_color", col)
		if shadow:
			lbl.add_theme_color_override(&"font_shadow_color", COLOR_TEXT_SHADOW)
			lbl.add_theme_constant_override(&"shadow_offset_x", 0)
			lbl.add_theme_constant_override(&"shadow_offset_y", 1)


func _style_full_map_button(tf: GDScript, btn: Button, accent: Color, is_active: bool) -> void:
	if btn == null:
		return
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, is_active, false, 13)
		return
	var bg_norm := Color(0.071, 0.086, 0.110, 0.88) if not is_active else Color(lerpf(0.071, accent.r, 0.14), lerpf(0.086, accent.g, 0.14), lerpf(0.110, accent.b, 0.14), 0.92)
	var bg_hover := Color(0.118, 0.141, 0.180, 0.92)
	var bg_press := Color(lerpf(0.118, accent.r, 0.18), lerpf(0.141, accent.g, 0.18), lerpf(0.180, accent.b, 0.18), 0.96)
	btn.add_theme_stylebox_override(&"normal", _make_editorial_fallback(bg_norm, accent if is_active else COLOR_HAIRLINE, 1, 2 if is_active else 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_fallback(bg_hover, COLOR_HAIRLINE_STRONG, 1, 2 if is_active else 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_fallback(bg_press, accent, 1, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_fallback(bg_hover, accent, 1, 2, 2, 14.0, 8.0))
	btn.add_theme_font_size_override(&"font_size", 13)
	btn.add_theme_color_override(&"font_color", COLOR_TEXT)
	btn.add_theme_color_override(&"font_hover_color", COLOR_TEXT)
	btn.add_theme_color_override(&"font_pressed_color", COLOR_TEXT)


func _refresh_full_map_button_styles() -> void:
	var tf: GDScript = _get_theme_factory()
	var tunnels_active: bool = _show_tunnels_on_full_map or _player_underground
	_style_full_map_button(tf, _full_map_tunnel_btn, COLOR_GOLD_MATTE, tunnels_active)
	_style_full_map_button(tf, _full_map_clear_btn, COLOR_CRIMSON, false)
	_style_full_map_button(tf, _full_map_close_btn, COLOR_STEEL, false)


static func _make_editorial_fallback(
	bg: Color,
	border: Color,
	border_w: int = 1,
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 8.0
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	if left_w > 0:
		sb.border_width_left = left_w
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	else:
		sb.border_width_left = border_w
		sb.border_width_top = border_w
		sb.border_width_right = border_w
		sb.border_width_bottom = border_w
	var safe_r: int = clampi(radius_px, 0, 8)
	sb.corner_radius_top_left = safe_r
	sb.corner_radius_top_right = safe_r
	sb.corner_radius_bottom_right = safe_r
	sb.corner_radius_bottom_left = safe_r
	sb.corner_detail = 4
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _on_full_map_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		clear_waypoint()
		if _has_custom_waypoint:
			clear_custom_waypoint()
			if is_inside_tree():
				var gs: Node = get_node_or_null("/root/GameState")
				if gs != null and gs.has_method(&"clear_custom_waypoint"):
					gs.call(&"clear_custom_waypoint")
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and _full_map_canvas != null:
		var sz: Vector2 = _full_map_canvas.size
		var side: float = minf(sz.x, sz.y)
		var origin := Vector2((sz.x - side) * 0.5, (sz.y - side) * 0.5)
		var map_rect := Rect2(origin, Vector2(side, side))
		if map_rect.has_point(mb.position):
			var center_px: Vector2 = map_rect.position + map_rect.size * 0.5
			var rel: Vector2 = (mb.position - center_px) / maxf(1.0, side * 0.5)
			var wx: float = clampf(rel.x * FULL_HALF_EXTENT_M, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M)
			var wz: float = clampf(rel.y * FULL_HALF_EXTENT_M, -SchemasScript.CAMPUS_HALF_EXTENT_M, SchemasScript.CAMPUS_HALF_EXTENT_M)
			set_waypoint(Vector3(wx, 0.0, wz), "CUSTOM GPS PIN")


func _on_toggle_tunnels_pressed() -> void:
	_show_tunnels_on_full_map = not _show_tunnels_on_full_map
	_refresh_full_map_button_styles()
	if _full_map_canvas != null:
		_full_map_canvas.queue_redraw()


func _on_close_map_pressed() -> void:
	set_full_map(false)


func _update_full_map_telemetry_labels() -> void:
	if _full_map_coords_label != null:
		var depth_str: String = "-12m Steam Tunnels" if _player_underground else "Surface Level"
		_full_map_coords_label.text = "Position: (%.0f, %.0f) m\nLayer: %s" % [_player_pos.x, _player_pos.z, depth_str]
	if _full_map_waypoint_label != null:
		var base_txt: String = ""
		if _has_waypoint:
			var dist_m: float = Vector2(_player_pos.x - waypoint.x, _player_pos.z - waypoint.z).length()
			if not is_finite(dist_m):
				dist_m = 0.0
			base_txt = "Active GPS: %s\n(%.0f, %.0f) — %.0fm" % [_sanitize_text(_waypoint_label), waypoint.x, waypoint.z, dist_m]
		else:
			base_txt = "Active GPS: None\nLeft-click map to set pin"
		if _has_custom_waypoint:
			var cdist_m: float = Vector2(_player_pos.x - _custom_waypoint.x, _player_pos.z - _custom_waypoint.z).length()
			if not is_finite(cdist_m):
				cdist_m = 0.0
			var pin_name: String = _sanitize_text(_custom_waypoint_label) if not _custom_waypoint_label.is_empty() else "Custom"
			base_txt += "  ·  Pin: %s (%.0fm)" % [pin_name, cdist_m]
		_full_map_waypoint_label.text = base_txt
