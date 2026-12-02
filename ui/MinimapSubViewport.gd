class_name MinimapSubViewport
extends SubViewport
## Orthographic 3D Tactical Minimap SubViewport + 2D Vector Radar & [M] Full Campus Map.
## Works both inside ui/HUD.tscn (MinimapViewportContainer/MinimapSubViewport)
## AND standalone (MinimapSubViewport.new()).
## GPU-budgeted for 1440p RTX_ULTRA >= 110 FPS / < 2,800 MB VRAM:
##   224x224, shared World3D, MSAA off, TAA off, shadow atlas 0, stripped Environment,
##   6 Hz UPDATE_ONCE in Vulkan, UPDATE_DISABLED in headless.
## Full-screen [M] map reuses a single Control overlay (ZERO extra SubViewports created).

const SchemasScript = preload("res://core/Schemas.gd")

const COLOR_OBSIDIAN_BG := Color(0.039, 0.051, 0.078, 0.92)
const COLOR_RADAR_VEIL := Color(0.039, 0.051, 0.078, 0.56)
const COLOR_RADAR_HEADLESS := Color(0.039, 0.051, 0.078, 0.92)
const COLOR_OLD_GOLD := Color(0.812, 0.725, 0.569, 1.0)
const COLOR_GOLD_BRIGHT := Color(0.878, 0.706, 0.298, 1.0)
const COLOR_CYAN := Color(0.220, 0.894, 1.000, 1.0)
const COLOR_CRIMSON := Color(0.902, 0.224, 0.275, 1.0)
const COLOR_COBALT := Color(0.220, 0.659, 1.000, 1.0)
const COLOR_TEXT := Color(0.957, 0.945, 0.910, 1.0)
const COLOR_ROAD := Color(0.22, 0.25, 0.31, 0.90)
const COLOR_MALL := Color(0.30, 0.28, 0.22, 0.72)
const COLOR_GRASS := Color(0.11, 0.26, 0.16, 0.55)
const COLOR_BUILDING := Color(0.16, 0.19, 0.26, 0.92)
const COLOR_BUILDING_BORDER := Color(0.812, 0.725, 0.569, 0.55)
const COLOR_TUNNEL := Color(0.878, 0.706, 0.298, 0.72)
const COLOR_GRID := Color(0.812, 0.725, 0.569, 0.10)

const MINI_VIEWPORT_SIZE := Vector2i(224, 224)
const MINI_ORTHO_SIZE_M: float = 160.0
const FULL_ORTHO_SIZE_M: float = 840.0
const MINI_HALF_EXTENT_M: float = 80.0
const FULL_HALF_EXTENT_M: float = 410.0
const VULKAN_REFRESH_INTERVAL_SEC: float = 1.0 / 6.0
const ENTITY_POLL_INTERVAL_SEC: float = 0.20
const MINI_OVERLAY_REDRAW_INTERVAL_SEC: float = 1.0 / 20.0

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
var _tracked_target: Node3D = null
var _camera: Camera3D = null
var _mini_overlay: Control = null
var _full_map_host: Control = null
var _full_map_overlay: Control = null
var _full_map_canvas: Control = null
var _full_map_coords_label: Label = null
var _full_map_waypoint_label: Label = null
var _full_map_tunnel_btn: Button = null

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


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_configure_subviewport()
	_ensure_ortho_camera()
	_load_road_corridors()
	_auto_discover_mini_overlay()
	_connect_signals()
	_update_player_pose()
	_sync_camera_pose()
	if _mini_overlay != null:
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
		if not _is_node_or_ancestor_dying(_full_map_overlay):
			var overlay_parent: Node = _full_map_overlay.get_parent()
			if overlay_parent != null:
				overlay_parent.remove_child(_full_map_overlay)
			_full_map_overlay.queue_free()
	_full_map_overlay = null
	_full_map_canvas = null
	_full_map_coords_label = null
	_full_map_waypoint_label = null
	_full_map_tunnel_btn = null
	if is_full_map and not _is_headless and _mouse_mode_captured_on_open:
		_mouse_mode_captured_on_open = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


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
	if is_full_map == open:
		if _full_map_overlay != null:
			_full_map_overlay.visible = open
		return

	is_full_map = open
	if _camera != null:
		_camera.size = FULL_ORTHO_SIZE_M if is_full_map else MINI_ORTHO_SIZE_M
		_sync_camera_pose()

	if _full_map_host != null and _full_map_overlay == null:
		_build_full_map_overlay()

	if _full_map_overlay != null:
		_full_map_overlay.visible = is_full_map
		if is_full_map:
			_show_tunnels_on_full_map = _show_tunnels_on_full_map or _player_underground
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
	if mini_overlay != null and _mini_overlay != mini_overlay:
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
	var nx: float = (wx - cx) / safe_half
	var ny: float = (wz - cz) / safe_half
	var center_px: Vector2 = map_rect.position + map_rect.size * 0.5
	return Vector2(
		center_px.x + nx * (map_rect.size.x * 0.5),
		center_px.y + ny * (map_rect.size.y * 0.5)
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
	_camera.size = FULL_ORTHO_SIZE_M if is_full_map else MINI_ORTHO_SIZE_M
	_camera.near = 1.0
	_camera.far = 320.0
	_camera.cull_mask = 524287  # 0x7FFFF: excludes Layer 20 viewmodels
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_camera.current = true

	if _camera.environment == null:
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.035, 0.048, 0.075, 1.0)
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
			if n is Node3D and is_instance_valid(n):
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
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	for grp: StringName in [&"enemies", &"enemy"]:
		for n: Node in tree.get_nodes_in_group(grp):
			if n is Node3D and is_instance_valid(n):
				var p: Vector3 = (n as Node3D).global_position
				if p.is_finite():
					_enemy_markers.append(Vector2(p.x, p.z))
	for grp_b: StringName in [&"boss", &"bosses"]:
		for n: Node in tree.get_nodes_in_group(grp_b):
			if n is Node3D and is_instance_valid(n):
				var p: Vector3 = (n as Node3D).global_position
				if p.is_finite():
					_boss_markers.append(Vector2(p.x, p.z))
	for grp_v: StringName in [&"vehicles", &"vehicle"]:
		for n: Node in tree.get_nodes_in_group(grp_v):
			if n is Node3D and is_instance_valid(n):
				var p: Vector3 = (n as Node3D).global_position
				if p.is_finite():
					_vehicle_markers.append(Vector2(p.x, p.z))


# ==============================================================================
# 2D Tactical Radar Renderer (Shared Between Minimap & Full Map)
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

	# Crisp Boilermaker Gold radar border & cardinal N indicator.
	_mini_overlay.draw_rect(map_rect.grow(-0.5), Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.55), false, 1.5)
	var b_len: float = 12.0
	var b_col: Color = COLOR_GOLD_BRIGHT
	_mini_overlay.draw_line(Vector2(1.0, 1.0), Vector2(b_len, 1.0), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(1.0, 1.0), Vector2(1.0, b_len), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(sz.x - 1.0, 1.0), Vector2(sz.x - b_len, 1.0), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(sz.x - 1.0, 1.0), Vector2(sz.x - 1.0, b_len), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(1.0, sz.y - 1.0), Vector2(b_len, sz.y - 1.0), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(1.0, sz.y - 1.0), Vector2(1.0, sz.y - b_len), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(sz.x - 1.0, sz.y - 1.0), Vector2(sz.x - b_len, sz.y - 1.0), b_col, 2.0)
	_mini_overlay.draw_line(Vector2(sz.x - 1.0, sz.y - 1.0), Vector2(sz.x - 1.0, sz.y - b_len), b_col, 2.0)

	var font: Font = ThemeDB.fallback_font
	if font != null:
		var badge_rect := Rect2(sz.x * 0.5 - 9.0, 2.0, 18.0, 15.0)
		_mini_overlay.draw_rect(badge_rect, Color(0.039, 0.051, 0.078, 0.90), true)
		_mini_overlay.draw_string(font, Vector2(sz.x * 0.5 - 4.0, 13.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_GOLD_BRIGHT)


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
	_full_map_canvas.draw_rect(map_rect, COLOR_OLD_GOLD, false, 2.0)


func _draw_campus_map_layer(
	canvas: Control,
	map_rect: Rect2,
	center_world: Vector2,
	half_extent_m: float,
	show_labels: bool,
	show_tunnels: bool
) -> void:
	var veil_col: Color = COLOR_OBSIDIAN_BG if show_labels else (COLOR_RADAR_HEADLESS if _is_headless else COLOR_RADAR_VEIL)
	canvas.draw_rect(map_rect, veil_col, true)

	var px_per_m: float = map_rect.size.x / (half_extent_m * 2.0)
	var font: Font = ThemeDB.fallback_font

	# 1. Tactical metric grid lines (every 40m on minimap, 100m on full map).
	var step_m: float = 100.0 if show_labels else 40.0
	var min_x: float = floorf((center_world.x - half_extent_m) / step_m) * step_m
	var max_x: float = center_world.x + half_extent_m
	var gx: float = min_x
	while gx <= max_x:
		var p_top: Vector2 = world_to_map_point(Vector3(gx, 0.0, center_world.y - half_extent_m), map_rect, center_world, half_extent_m)
		var p_bot: Vector2 = world_to_map_point(Vector3(gx, 0.0, center_world.y + half_extent_m), map_rect, center_world, half_extent_m)
		if p_top.x >= map_rect.position.x and p_top.x <= map_rect.end.x:
			canvas.draw_line(Vector2(p_top.x, map_rect.position.y), Vector2(p_bot.x, map_rect.end.y), COLOR_GRID, 1.0)
		gx += step_m

	var min_z: float = floorf((center_world.y - half_extent_m) / step_m) * step_m
	var max_z: float = center_world.y + half_extent_m
	var gz: float = min_z
	while gz <= max_z:
		var p_left: Vector2 = world_to_map_point(Vector3(center_world.x - half_extent_m, 0.0, gz), map_rect, center_world, half_extent_m)
		var p_right: Vector2 = world_to_map_point(Vector3(center_world.x + half_extent_m, 0.0, gz), map_rect, center_world, half_extent_m)
		if p_left.y >= map_rect.position.y and p_left.y <= map_rect.end.y:
			canvas.draw_line(Vector2(map_rect.position.x, p_left.y), Vector2(map_rect.end.x, p_right.y), COLOR_GRID, 1.0)
		gz += step_m

	# 2. Memorial Mall grass & Engineering Mall plaza zones.
	_draw_world_rect(canvas, MEMORIAL_MALL_RECT, map_rect, center_world, half_extent_m, COLOR_GRASS, Color(0.24, 0.56, 0.34, 0.40))
	_draw_world_rect(canvas, ENGINEERING_MALL_RECT, map_rect, center_world, half_extent_m, Color(0.14, 0.17, 0.23, 0.45), Color(0.812, 0.725, 0.569, 0.22))

	# Bell Tower 90x90m Boss Plaza ring.
	_draw_world_rect(canvas, Rect2(-45.0, -45.0, 90.0, 90.0), map_rect, center_world, half_extent_m, Color(0.18, 0.14, 0.10, 0.32), Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.45))

	# 3. 9 Canonical West Lafayette roads & pedestrian malls.
	for road: Dictionary in _cached_roads:
		var rs: Vector2 = road["start"] as Vector2
		var re: Vector2 = road["end"] as Vector2
		var p0: Vector2 = world_to_map_point(Vector3(rs.x, 0.0, rs.y), map_rect, center_world, half_extent_m)
		var p1: Vector2 = world_to_map_point(Vector3(re.x, 0.0, re.y), map_rect, center_world, half_extent_m)
		var is_mall: bool = bool(road.get("mall", false))
		var road_w: float = maxf(2.0, float(road.get("width", 12.0)) * px_per_m)
		canvas.draw_line(p0, p1, COLOR_MALL if is_mall else COLOR_ROAD, road_w)
		if not is_mall:
			canvas.draw_line(p0, p1, Color(COLOR_OLD_GOLD.r, COLOR_OLD_GOLD.g, COLOR_OLD_GOLD.b, 0.22), 1.0)
		if show_labels and font != null:
			var mid: Vector2 = (p0 + p1) * 0.5
			if map_rect.has_point(mid):
				canvas.draw_string(font, mid + Vector2(-24.0, -4.0), String(road.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.82, 0.85, 0.90, 0.75))

	# 4. Engineering Fountain 55m Cryo-Fog stealth dashed ring.
	var ftn_px: Vector2 = world_to_map_point(SchemasScript.POS_ENGINEERING_FOUNTAIN, map_rect, center_world, half_extent_m)
	var cryo_r_px: float = 55.0 * px_per_m
	if map_rect.grow(cryo_r_px).has_point(ftn_px):
		canvas.draw_circle(ftn_px, cryo_r_px, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.08))
		var dash_count: int = 24
		for s: int in range(dash_count):
			var a0: float = TAU * (float(s) / float(dash_count))
			var a1: float = TAU * ((float(s) + 0.55) / float(dash_count))
			canvas.draw_arc(ftn_px, cryo_r_px, a0, a1, 4, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.65), 1.5)

	# 5. Sweeping Bell Tower Panopticon LIDAR cone from (0, 0).
	var bt_px: Vector2 = world_to_map_point(SchemasScript.POS_BELL_TOWER, map_rect, center_world, half_extent_m)
	var sweep_r_px: float = 180.0 * px_per_m
	if map_rect.grow(sweep_r_px).has_point(bt_px):
		var cone_half: float = deg_to_rad(14.0)
		var cone_pts := PackedVector2Array([bt_px])
		for seg: int in range(7):
			var t: float = float(seg) / 6.0
			var ang: float = _sweep_angle_rad - cone_half + t * cone_half * 2.0
			cone_pts.append(bt_px + Vector2(cos(ang), sin(ang)) * sweep_r_px)
		var cone_col: Color = Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.24) if _panopticon_tracking else Color(COLOR_GOLD_BRIGHT.r, COLOR_GOLD_BRIGHT.g, COLOR_GOLD_BRIGHT.b, 0.14)
		canvas.draw_colored_polygon(cone_pts, cone_col)
		var edge_col: Color = Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.55) if _panopticon_tracking else Color(COLOR_GOLD_BRIGHT.r, COLOR_GOLD_BRIGHT.g, COLOR_GOLD_BRIGHT.b, 0.35)
		canvas.draw_line(bt_px, cone_pts[1], edge_col, 1.0)
		canvas.draw_line(bt_px, cone_pts[cone_pts.size() - 1], edge_col, 1.0)

	# 6. 8 Major Landmarks + 5 Secondary Structures.
	for lm: Dictionary in LANDMARK_RECTS:
		var pos2: Vector2 = lm["pos"] as Vector2
		var sz2: Vector2 = lm["size"] as Vector2
		var is_major: bool = bool(lm.get("major", false))
		var is_circle: bool = bool(lm.get("circle", false))
		var center_px: Vector2 = world_to_map_point(Vector3(pos2.x, 0.0, pos2.y), map_rect, center_world, half_extent_m)
		if is_circle:
			var rad_px: float = maxf(3.0, (sz2.x * 0.5) * px_per_m)
			if map_rect.grow(rad_px).has_point(center_px):
				canvas.draw_circle(center_px, rad_px, Color(0.10, 0.24, 0.32, 0.90))
				canvas.draw_arc(center_px, rad_px, 0.0, TAU, 20, COLOR_CYAN, 1.5)
		else:
			var wr := Rect2(pos2 - sz2 * 0.5, sz2)
			var fill_col: Color = COLOR_BUILDING if is_major else Color(0.13, 0.15, 0.21, 0.80)
			var border_col: Color = COLOR_GOLD_BRIGHT if lm["id"] == &"bell_tower" else COLOR_BUILDING_BORDER
			_draw_world_rect(canvas, wr, map_rect, center_world, half_extent_m, fill_col, border_col)

		if show_labels and is_major and font != null and map_rect.has_point(center_px):
			var lbl: String = String(lm.get("label", ""))
			canvas.draw_string(font, center_px + Vector2(-26.0, -6.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, COLOR_OLD_GOLD)

	# Knoy Garage Bay indicator (+250, 0, -140).
	var garage_px: Vector2 = world_to_map_point(SchemasScript.POS_KNOY_GARAGE_DOOR, map_rect, center_world, half_extent_m)
	if map_rect.has_point(garage_px):
		canvas.draw_rect(Rect2(garage_px - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), COLOR_GOLD_BRIGHT, true)

	# 7. -12m Underground Steam Tunnels (when underground or toggled on Full Map).
	if show_tunnels:
		for seg: Array in STEAM_TUNNEL_SEGMENTS:
			var a2: Vector2 = seg[0] as Vector2
			var b2: Vector2 = seg[1] as Vector2
			var pa: Vector2 = world_to_map_point(Vector3(a2.x, -12.0, a2.y), map_rect, center_world, half_extent_m)
			var pb: Vector2 = world_to_map_point(Vector3(b2.x, -12.0, b2.y), map_rect, center_world, half_extent_m)
			canvas.draw_line(pa, pb, COLOR_TUNNEL, 2.5 if show_labels else 2.0)
		var j4b_px: Vector2 = world_to_map_point(SchemasScript.POS_JUNCTION_4B, map_rect, center_world, half_extent_m)
		if map_rect.has_point(j4b_px):
			canvas.draw_circle(j4b_px, 4.5, COLOR_GOLD_BRIGHT)
			if show_labels and font != null:
				canvas.draw_string(font, j4b_px + Vector2(6.0, 4.0), "JUNCTION 4B", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COLOR_GOLD_BRIGHT)

	# 8. 6 Steam Tunnel Hatches (Gold diamonds).
	for hatch_key: Variant in SchemasScript.STEAM_HATCH_POSITIONS.keys():
		var hp: Vector3 = SchemasScript.STEAM_HATCH_POSITIONS[hatch_key] as Vector3
		var h_px: Vector2 = world_to_map_point(hp, map_rect, center_world, half_extent_m)
		if map_rect.has_point(h_px):
			var r: float = 4.0 if show_labels else 3.2
			var diamond := PackedVector2Array([
				h_px + Vector2(0.0, -r),
				h_px + Vector2(r, 0.0),
				h_px + Vector2(0.0, r),
				h_px + Vector2(-r, 0.0),
			])
			canvas.draw_colored_polygon(diamond, Color(COLOR_GOLD_BRIGHT.r, COLOR_GOLD_BRIGHT.g, COLOR_GOLD_BRIGHT.b, 0.88))

	# 9. 16 Blue-Light Emergency Callboxes (Cobalt dots).
	for cb_pos: Vector3 in SchemasScript.CALLBOX_POSITIONS:
		var cb_px: Vector2 = world_to_map_point(cb_pos, map_rect, center_world, half_extent_m)
		if map_rect.has_point(cb_px):
			canvas.draw_circle(cb_px, 4.8 if show_labels else 3.8, Color(COLOR_COBALT.r, COLOR_COBALT.g, COLOR_COBALT.b, 0.25))
			canvas.draw_circle(cb_px, 2.6 if show_labels else 2.1, COLOR_COBALT)

	# 10. Live Vehicle, Enemy & Boss blips.
	for v2: Vector2 in _vehicle_markers:
		var vp: Vector2 = world_to_map_point(Vector3(v2.x, 0.0, v2.y), map_rect, center_world, half_extent_m)
		if map_rect.has_point(vp):
			canvas.draw_rect(Rect2(vp - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), COLOR_CYAN, false, 1.5)
	for e2: Vector2 in _enemy_markers:
		var ep: Vector2 = world_to_map_point(Vector3(e2.x, 0.0, e2.y), map_rect, center_world, half_extent_m)
		if map_rect.has_point(ep):
			canvas.draw_circle(ep, 2.8, COLOR_CRIMSON)
	for b2: Vector2 in _boss_markers:
		var bp: Vector2 = world_to_map_point(Vector3(b2.x, 0.0, b2.y), map_rect, center_world, half_extent_m)
		if map_rect.has_point(bp):
			var boss_r: float = 5.5 + 1.5 * sin(_pulse_time * 6.0)
			canvas.draw_circle(bp, boss_r, Color(COLOR_CRIMSON.r, COLOR_CRIMSON.g, COLOR_CRIMSON.b, 0.35))
			canvas.draw_circle(bp, 4.0, COLOR_CRIMSON)
			canvas.draw_arc(bp, 4.5, 0.0, TAU, 12, COLOR_GOLD_BRIGHT, 1.5)

	# 11. Active GPS Waypoint + dashed route line + edge-clamped chevron.
	var player_px: Vector2 = world_to_map_point(_player_pos, map_rect, center_world, half_extent_m)
	if _has_waypoint:
		var wp_px: Vector2 = world_to_map_point(waypoint, map_rect, center_world, half_extent_m)
		var clamped_wp := Vector2(
			clampf(wp_px.x, map_rect.position.x + 8.0, map_rect.end.x - 8.0),
			clampf(wp_px.y, map_rect.position.y + 8.0, map_rect.end.y - 8.0)
		)
		canvas.draw_dashed_line(player_px, clamped_wp, Color(COLOR_GOLD_BRIGHT.r, COLOR_GOLD_BRIGHT.g, COLOR_GOLD_BRIGHT.b, 0.78), 1.8, 5.0)
		var pulse_r: float = 7.0 + 2.5 * sin(_pulse_time * 5.5)
		if map_rect.has_point(wp_px):
			canvas.draw_arc(wp_px, pulse_r, 0.0, TAU, 16, Color(COLOR_GOLD_BRIGHT.r, COLOR_GOLD_BRIGHT.g, COLOR_GOLD_BRIGHT.b, 0.65), 1.5)
			var w_dia := PackedVector2Array([
				wp_px + Vector2(0.0, -5.0),
				wp_px + Vector2(5.0, 0.0),
				wp_px + Vector2(0.0, 5.0),
				wp_px + Vector2(-5.0, 0.0),
			])
			canvas.draw_colored_polygon(w_dia, COLOR_GOLD_BRIGHT)
		else:
			# Edge-clamped directional gold chevron pointing toward off-radar waypoint.
			var dir: Vector2 = (wp_px - player_px).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var tip: Vector2 = clamped_wp + dir * 5.0
			var left_pt: Vector2 = clamped_wp - dir * 4.0 + perp * 4.5
			var right_pt: Vector2 = clamped_wp - dir * 4.0 - perp * 4.5
			canvas.draw_colored_polygon(PackedVector2Array([tip, left_pt, right_pt]), COLOR_GOLD_BRIGHT)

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
			Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.22)
		)
		var arrow := PackedVector2Array([
			player_px + fwd * 7.5,
			player_px - fwd * 4.5 + right_v * 5.0,
			player_px - fwd * 2.0,
			player_px - fwd * 4.5 - right_v * 5.0,
		])
		canvas.draw_colored_polygon(arrow, COLOR_TEXT)
		canvas.draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), COLOR_GOLD_BRIGHT, 1.3)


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

	_full_map_overlay = Control.new()
	_full_map_overlay.name = "FullMapOverlay"
	_full_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_full_map_overlay.visible = is_full_map
	_full_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_map_host.add_child(_full_map_overlay)

	var dimmer := ColorRect.new()
	dimmer.name = "FullMapDimmer"
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dimmer.color = Color(0.02, 0.028, 0.045, 0.82)
	dimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_map_overlay.add_child(dimmer)

	var frame := Panel.new()
	frame.name = "FullMapFrame"
	frame.anchor_left = 0.07
	frame.anchor_top = 0.06
	frame.anchor_right = 0.93
	frame.anchor_bottom = 0.94
	frame.clip_contents = true
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = COLOR_OBSIDIAN_BG
	frame_style.border_width_left = 3
	frame_style.border_width_top = 1
	frame_style.border_width_right = 1
	frame_style.border_width_bottom = 1
	frame_style.border_color = COLOR_GOLD_BRIGHT
	frame_style.corner_radius_top_left = 4
	frame_style.corner_radius_top_right = 4
	frame_style.corner_radius_bottom_right = 4
	frame_style.corner_radius_bottom_left = 4
	frame.add_theme_stylebox_override(&"panel", frame_style)
	_full_map_overlay.add_child(frame)

	var header_lbl := Label.new()
	header_lbl.name = "FullMapHeaderLabel"
	header_lbl.anchor_left = 0.0
	header_lbl.anchor_top = 0.0
	header_lbl.anchor_right = 0.72
	header_lbl.anchor_bottom = 0.0
	header_lbl.offset_left = 20.0
	header_lbl.offset_top = 12.0
	header_lbl.offset_right = -10.0
	header_lbl.offset_bottom = 42.0
	header_lbl.text = "PURDUE WEST LAFAYETTE // 800m x 800m TACTICAL CAMPUS GRID"
	header_lbl.add_theme_font_size_override(&"font_size", 18)
	header_lbl.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT)
	frame.add_child(header_lbl)

	var close_hint := Label.new()
	close_hint.name = "FullMapCloseHint"
	close_hint.anchor_left = 0.72
	close_hint.anchor_top = 0.0
	close_hint.anchor_right = 1.0
	close_hint.anchor_bottom = 0.0
	close_hint.offset_left = 0.0
	close_hint.offset_top = 14.0
	close_hint.offset_right = -20.0
	close_hint.offset_bottom = 42.0
	close_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	close_hint.text = "[LMB] SET GPS   |   [RMB] CLEAR   |   [M]/[ESC] CLOSE"
	close_hint.add_theme_font_size_override(&"font_size", 12)
	close_hint.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)
	frame.add_child(close_hint)

	_full_map_canvas = Control.new()
	_full_map_canvas.name = "FullMapCanvas"
	_full_map_canvas.anchor_left = 0.0
	_full_map_canvas.anchor_top = 0.0
	_full_map_canvas.anchor_right = 0.73
	_full_map_canvas.anchor_bottom = 1.0
	_full_map_canvas.offset_left = 20.0
	_full_map_canvas.offset_top = 50.0
	_full_map_canvas.offset_right = -12.0
	_full_map_canvas.offset_bottom = -20.0
	_full_map_canvas.clip_contents = true
	_full_map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_map_canvas.draw.connect(Callable(self, &"_draw_full_campus_map"))
	_full_map_canvas.gui_input.connect(Callable(self, &"_on_full_map_gui_input"))
	frame.add_child(_full_map_canvas)

	var sidebar := VBoxContainer.new()
	sidebar.name = "FullMapSidebar"
	sidebar.anchor_left = 0.73
	sidebar.anchor_top = 0.0
	sidebar.anchor_right = 1.0
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = 12.0
	sidebar.offset_top = 50.0
	sidebar.offset_right = -20.0
	sidebar.offset_bottom = -20.0
	sidebar.add_theme_constant_override(&"separation", 10)
	frame.add_child(sidebar)

	_full_map_coords_label = Label.new()
	_full_map_coords_label.name = "FullMapCoordsLabel"
	_full_map_coords_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_full_map_coords_label.add_theme_font_size_override(&"font_size", 13)
	_full_map_coords_label.add_theme_color_override(&"font_color", COLOR_TEXT)
	sidebar.add_child(_full_map_coords_label)

	_full_map_waypoint_label = Label.new()
	_full_map_waypoint_label.name = "FullMapWaypointLabel"
	_full_map_waypoint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_full_map_waypoint_label.add_theme_font_size_override(&"font_size", 13)
	_full_map_waypoint_label.add_theme_color_override(&"font_color", COLOR_GOLD_BRIGHT)
	sidebar.add_child(_full_map_waypoint_label)

	var legend_lbl := Label.new()
	legend_lbl.name = "FullMapLegendLabel"
	legend_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend_lbl.add_theme_font_size_override(&"font_size", 12)
	legend_lbl.add_theme_color_override(&"font_color", COLOR_OLD_GOLD)
	legend_lbl.text = (
		"TACTICAL LEGEND\n"
		+ "• WHITE CHEVRON : MAYA (HEADING)\n"
		+ "• GOLD DIAMOND  : GPS WAYPOINT / HATCHES (6)\n"
		+ "• COBALT DOT    : BLUE-LIGHT CALLBOXES (16)\n"
		+ "• CYAN RING     : FOUNTAIN -196C CRYO-FOG\n"
		+ "• GOLD/RED CONE : BELL TOWER PANOPTICON\n"
		+ "• CRIMSON BLIP  : HOSTILE ROBOTICS / BOSS\n"
		+ "• AMBER LINES   : -12m STEAM TUNNELS"
	)
	sidebar.add_child(legend_lbl)

	_full_map_tunnel_btn = Button.new()
	_full_map_tunnel_btn.name = "ToggleTunnelsButton"
	_full_map_tunnel_btn.text = "TOGGLE -12m STEAM TUNNELS"
	_full_map_tunnel_btn.pressed.connect(Callable(self, &"_on_toggle_tunnels_pressed"))
	sidebar.add_child(_full_map_tunnel_btn)

	var clear_btn := Button.new()
	clear_btn.name = "ClearWaypointButton"
	clear_btn.text = "CLEAR GPS WAYPOINT"
	clear_btn.pressed.connect(Callable(self, &"clear_waypoint"))
	sidebar.add_child(clear_btn)

	var close_btn := Button.new()
	close_btn.name = "CloseFullMapButton"
	close_btn.text = "[M] RETURN TO CAMPUS"
	close_btn.pressed.connect(Callable(self, &"_on_close_map_pressed"))
	sidebar.add_child(close_btn)

	_update_full_map_telemetry_labels()


func _on_full_map_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		clear_waypoint()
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
	if _full_map_canvas != null:
		_full_map_canvas.queue_redraw()


func _on_close_map_pressed() -> void:
	set_full_map(false)


func _update_full_map_telemetry_labels() -> void:
	if _full_map_coords_label != null:
		var depth_str: String = "-12m STEAM TUNNELS" if _player_underground else "SURFACE LEVEL"
		_full_map_coords_label.text = "POSITION: (%.0f, %.0f) m\nLAYER: %s" % [_player_pos.x, _player_pos.z, depth_str]
	if _full_map_waypoint_label != null:
		if _has_waypoint:
			var dist_m: float = Vector2(_player_pos.x - waypoint.x, _player_pos.z - waypoint.z).length()
			_full_map_waypoint_label.text = "ACTIVE GPS: %s\n(%.0f, %.0f) — %.0fm" % [_waypoint_label, waypoint.x, waypoint.z, dist_m]
		else:
			_full_map_waypoint_label.text = "ACTIVE GPS: NONE\n(Left-click map to set pin)"
