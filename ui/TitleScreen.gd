extends Control
## Editorial Minimalism Live 3D Title Screen for Protocol: Boilermaker — The Bell Tower Singularity.
## Mounts the 49m procedural Purdue Bell Tower + 90x90m wet-asphalt Boss Plaza under rainy
## blue-hour twilight, sweeping Old Gold <-> Panopticon Crimson volumetric searchlight,
## GPU rain streaks, orbital Camera3D, frameless 5-button editorial menu column,
## responsive 0-save-safe Load Slot drawer, and dynamic [F2] GraphicsMenu overlay.

const SchemasScript = preload("res://core/Schemas.gd")

const MAIN_WORLD_SCENE_PATH: String = "res://world/MainWorld.tscn"
const GRAPHICS_MENU_SCRIPT_PATH: String = "res://ui/GraphicsMenu.gd"
const UI_THEME_FACTORY_PATH: String = "res://ui/UIThemeFactory.gd"
const BELL_TOWER_BUILDER_PATH: String = "res://procgen/BellTowerBuilder.gd"
const PROP_BUILDER_PATH: String = "res://procgen/PropBuilder.gd"
const INPUT_BOOTSTRAP_PATH: String = "res://core/InputBootstrap.gd"

const SAVE_SLOT_COUNT: int = 3

# Orbital camera & Panopticon animation tuning
const CAM_ORBIT_RADIUS: float = 68.0
const CAM_BASE_HEIGHT: float = 14.5
const CAM_BOB_AMPLITUDE: float = 1.8
const CAM_ORBIT_SPEED_RAD: float = 0.05585  # ~3.2 deg/s
const CAM_INITIAL_ANGLE_RAD: float = 0.48869  # ~28 deg
const CAM_LOOK_HEIGHT: float = 26.8
const CAM_LATERAL_OFFSET: float = -7.0  # Frames full 49m Bell Tower + crown right-of-center with sky headroom

const BEAM_SWEEP_SPEED_RAD: float = 0.23562  # ~13.5 deg/s
const BEAM_PITCH_DEG: float = -17.0
const COLOR_OLD_GOLD_BEAM: Color = Color(1.0, 0.74, 0.18, 0.34)
const COLOR_CRIMSON_BEAM: Color = Color(1.0, 0.14, 0.22, 0.42)
const COLOR_OLD_GOLD_LIGHT: Color = Color(1.0, 0.76, 0.24, 1.0)
const COLOR_CRIMSON_LIGHT: Color = Color(1.0, 0.16, 0.24, 1.0)

# Frozen Editorial Minimalism Palette (Control x GTA VI — UIThemeFactory.gd)
const COL_MATTE_PRIMARY: Color = Color(0.055, 0.067, 0.086, 0.78)
const COL_MATTE_ELEVATED: Color = Color(0.071, 0.086, 0.110, 0.86)
const COL_MATTE_DEEP: Color = Color(0.043, 0.055, 0.075, 0.86)
const COL_MATTE_SUBTLE: Color = Color(0.055, 0.067, 0.086, 0.62)
const COL_SURFACE_HOVER: Color = Color(0.118, 0.141, 0.180, 0.92)
const COL_HAIRLINE_SUBTLE: Color = Color(1.000, 1.000, 1.000, 0.12)
const COL_HAIRLINE_STRONG: Color = Color(1.000, 1.000, 1.000, 0.22)
const COL_GOLD_MATTE: Color = Color(0.812, 0.655, 0.322, 1.00)
const COL_GOLD_SUBTLE_FILL: Color = Color(0.812, 0.655, 0.322, 0.14)
const COL_CRIMSON: Color = Color(0.788, 0.275, 0.275, 1.00)
const COL_SAGE_OK: Color = Color(0.420, 0.690, 0.565, 1.00)
const COL_OFF_WHITE: Color = Color(0.953, 0.941, 0.918, 1.00)
const COL_SLATE_MUTED: Color = Color(0.608, 0.639, 0.686, 1.00)
const COL_TEXT_SHADOW_SOFT: Color = Color(0.020, 0.024, 0.032, 0.84)

var _elapsed: float = 0.0
var _backdrop_built: bool = false
var _ui_built: bool = false
var _tf: GDScript = null

# 3D backdrop references
var _world_env: WorldEnvironment = null
var _moon_light: DirectionalLight3D = null
var _plaza_root: Node3D = null
var _atmosphere_root: Node3D = null
var _camera: Camera3D = null
var _bell_tower_node: Node3D = null
var _beam_pivot: Node3D = null
var _search_spot: SpotLight3D = null
var _beam_mats: Array[ShaderMaterial] = []

# UI node references
var _ui_root: Control = null
var _scrim_rect: TextureRect = null
var _campaign_btn: Button = null
var _free_roam_btn: Button = null
var _load_btn: Button = null
var _graphics_btn: Button = null
var _quit_btn: Button = null
var _status_label: Label = null
var _preset_badge_label: Label = null
var _load_panel: PanelContainer = null
var _load_empty_notice: Label = null
var _load_slot_buttons: Array[Button] = []
var _graphics_menu: Control = null


func _ready() -> void:
	_ensure_input_actions()

	# Only adjust global tree pause / mouse mode when TitleScreen is the active live scene.
	if is_inside_tree() and get_tree() != null and get_tree().current_scene == self:
		get_tree().paused = false
		if not _is_headless():
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_resolve_scene_nodes()
	_apply_title_shader_globals()
	_setup_world_environment()

	if not _backdrop_built:
		_build_3d_backdrop()
	if not _ui_built:
		_build_ui()

	_update_orbital_camera(0.0)
	_connect_event_bus()
	_refresh_preset_badge()
	refresh_save_slots()
	_start_ambient_audio()


func _exit_tree() -> void:
	_disconnect_event_bus()
	var gpm: Node = _graphics_preset_manager()
	if gpm != null and _world_env != null and is_instance_valid(_world_env):
		var cur_we: Variant = gpm.get("world_environment")
		if cur_we == _world_env and gpm.has_method(&"unregister_world_environment"):
			gpm.call(&"unregister_world_environment")


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not is_inside_tree():
		return
	_elapsed += maxf(0.0, delta)
	_update_orbital_camera(_elapsed)
	_update_panopticon_sweep(delta)


# ==============================================================================
# Public API (Buttons, Automated Verification & Scene Navigation)
# ==============================================================================

func start_campaign() -> bool:
	_play_ui_sfx(&"sfx_ui_click")
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false

	var witt: Node = _professor_witt_advisor()
	if witt != null and witt.has_method(&"reset_session_state"):
		witt.call(&"reset_session_state")

	# Defer MissionManager.start_campaign() until MainWorld._ready() finishes mounting
	# HUD, Player, EnemiesRoot, and CutsceneDirector so Witt's wakeup audio & Elena's
	# opening broadcast are never dropped into the void during scene transition.
	var mm: Node = _mission_manager()
	var gs: Node = _game_state()
	if mm != null and mm.has_method(&"reset_campaign"):
		mm.call(&"reset_campaign")
	elif gs != null and gs.has_method(&"reset_for_campaign"):
		gs.call(&"reset_for_campaign")

	if gs != null and "pending_campaign_intro" in gs:
		gs.set("pending_campaign_intro", true)

	return _transition_to_main_world("Launching Campaign: M01 Dead Week Wakeup...")


func start_free_roam() -> bool:
	_play_ui_sfx(&"sfx_ui_click")
	if is_inside_tree() and get_tree() != null:
		get_tree().paused = false

	var witt: Node = _professor_witt_advisor()
	if witt != null and witt.has_method(&"reset_session_state"):
		witt.call(&"reset_session_state")

	var mm: Node = _mission_manager()
	var gs: Node = _game_state()
	if mm != null and mm.has_method(&"start_free_roam"):
		mm.call(&"start_free_roam")
	elif mm != null and mm.has_method(&"start_freeroam"):
		mm.call(&"start_freeroam")
	elif gs != null and gs.has_method(&"reset_for_freeroam"):
		gs.call(&"reset_for_freeroam")

	if gs != null and "pending_campaign_intro" in gs:
		gs.set("pending_campaign_intro", false)

	return _transition_to_main_world("Launching Free-Roam Sandbox...")


func open_load_panel() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	refresh_save_slots()
	if _load_panel != null:
		_load_panel.visible = true
	if _count_occupied_save_slots() == 0:
		_set_status("No saved campaign data found — start a new session.", COL_GOLD_MATTE)
	else:
		_set_status("Select a save slot to resume West Lafayette operations.", COL_OFF_WHITE)


func close_load_panel() -> void:
	if _load_panel != null:
		_load_panel.visible = false


func refresh_save_slots() -> void:
	var slots: Array[Dictionary] = _query_save_slots()
	var occupied: int = 0

	for idx: int in range(SAVE_SLOT_COUNT):
		var slot_data: Dictionary = slots[idx] if idx < slots.size() else {"slot_index": idx, "exists": false, "metadata": {}}
		var slot_exists: bool = bool(slot_data.get("exists", false))
		var meta: Dictionary = slot_data.get("metadata", {}) as Dictionary if slot_data.get("metadata", null) is Dictionary else {}
		if slot_exists:
			occupied += 1

		if idx < _load_slot_buttons.size():
			var btn: Button = _load_slot_buttons[idx]
			if slot_exists:
				btn.disabled = false
				btn.text = _format_slot_label(idx, meta)
				_style_drawer_button(btn, COL_GOLD_MATTE, false, 13)
			else:
				btn.disabled = true
				btn.text = "Slot %d  ·  Empty" % (idx + 1)
				_style_drawer_button(btn, COL_GOLD_MATTE, true, 13)

	if _load_empty_notice != null:
		_load_empty_notice.visible = (occupied == 0)


func load_save_slot(slot_index: int = 0) -> bool:
	if slot_index < 0 or slot_index >= SAVE_SLOT_COUNT:
		_play_ui_sfx(&"hack_error")
		_set_status("Invalid save slot index (%d). Valid slots are 0–%d." % [slot_index, SAVE_SLOT_COUNT - 1], COL_CRIMSON)
		return false

	if not _has_save_in_slot(slot_index):
		_play_ui_sfx(&"hack_error")
		_set_status("Slot %d is empty — no saved data available." % (slot_index + 1), COL_GOLD_MATTE)
		return false

	var sm: Node = _save_manager()
	if sm == null or not sm.has_method(&"load_slot"):
		_play_ui_sfx(&"hack_error")
		_set_status("SAVE SLOT CORRUPTED OR UNAVAILABLE.", COL_CRIMSON)
		return false

	var res: Variant = sm.call(&"load_slot", slot_index)
	var ok: bool = _is_save_call_ok(res)
	if not ok:
		_play_ui_sfx(&"hack_error")
		_set_status("SAVE SLOT CORRUPTED OR UNAVAILABLE.", COL_CRIMSON)
		return false

	# Re-apply persisted graphics preset after hydration
	var gs: Node = _game_state()
	if gs != null and "pending_campaign_intro" in gs:
		gs.set("pending_campaign_intro", false)
	var gpm: Node = _graphics_preset_manager()
	if gs != null and gpm != null:
		var saved_preset: Variant = gs.get("graphics_preset")
		if saved_preset is StringName and (saved_preset as StringName) != &"":
			if gpm.has_method(&"apply_preset_by_name"):
				gpm.call(&"apply_preset_by_name", saved_preset)
			elif gpm.has_method(&"set_preset"):
				gpm.call(&"set_preset", saved_preset)

	_play_ui_sfx(&"sfx_brightspace_chime")
	return _transition_to_main_world("Loaded Save Slot %d. Entering Campus..." % (slot_index + 1))


func open_graphics_menu() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	close_load_panel()
	if _graphics_menu != null and _graphics_menu.has_method(&"toggle_menu"):
		_graphics_menu.call(&"toggle_menu")
	else:
		_set_status("GraphicsMenu module unavailable.", COL_CRIMSON)


func quit_game() -> void:
	_play_ui_sfx(&"sfx_ui_click")
	if is_inside_tree() and get_tree() != null:
		get_tree().quit(0)


func get_graphics_menu() -> Control:
	return _graphics_menu


func get_camera() -> Camera3D:
	return _camera


func get_world_environment() -> WorldEnvironment:
	return _world_env


func get_bell_tower_node() -> Node3D:
	return _bell_tower_node


func get_menu_buttons() -> Dictionary:
	return {
		"campaign": _campaign_btn,
		"free_roam": _free_roam_btn,
		"load_save": _load_btn,
		"graphics": _graphics_btn,
		"quit": _quit_btn,
	}


# ==============================================================================
# Live 3D Bell Tower Night Plaza Backdrop
# ==============================================================================

func _resolve_scene_nodes() -> void:
	var backdrop: Node3D = get_node_or_null("Backdrop3D") as Node3D
	if backdrop == null:
		backdrop = Node3D.new()
		backdrop.name = "Backdrop3D"
		add_child(backdrop)

	_world_env = backdrop.get_node_or_null("TitleWorldEnvironment") as WorldEnvironment
	if _world_env == null:
		_world_env = WorldEnvironment.new()
		_world_env.name = "TitleWorldEnvironment"
		backdrop.add_child(_world_env)

	_moon_light = backdrop.get_node_or_null("MoonDirectionalLight") as DirectionalLight3D
	if _moon_light == null:
		_moon_light = DirectionalLight3D.new()
		_moon_light.name = "MoonDirectionalLight"
		_moon_light.light_color = Color(0.56, 0.66, 0.84, 1.0)
		_moon_light.light_energy = 0.82
		_moon_light.shadow_enabled = true
		backdrop.add_child(_moon_light)

	_plaza_root = backdrop.get_node_or_null("PlazaRoot") as Node3D
	if _plaza_root == null:
		_plaza_root = Node3D.new()
		_plaza_root.name = "PlazaRoot"
		backdrop.add_child(_plaza_root)

	_atmosphere_root = backdrop.get_node_or_null("AtmosphereRoot") as Node3D
	if _atmosphere_root == null:
		_atmosphere_root = Node3D.new()
		_atmosphere_root.name = "AtmosphereRoot"
		backdrop.add_child(_atmosphere_root)

	_camera = backdrop.get_node_or_null("TitleCamera") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "TitleCamera"
		_camera.fov = 50.0
		_camera.near = 0.1
		_camera.far = 650.0
		backdrop.add_child(_camera)
	_camera.current = true

	var ui_layer: CanvasLayer = get_node_or_null("UILayer") as CanvasLayer
	if ui_layer == null:
		ui_layer = CanvasLayer.new()
		ui_layer.name = "UILayer"
		ui_layer.layer = 10
		add_child(ui_layer)

	_ui_root = ui_layer.get_node_or_null("UIRoot") as Control
	if _ui_root == null:
		_ui_root = Control.new()
		_ui_root.name = "UIRoot"
		_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui_layer.add_child(_ui_root)

	_scrim_rect = _ui_root.get_node_or_null("AtmosphericScrim") as TextureRect
	if _scrim_rect == null:
		_scrim_rect = TextureRect.new()
		_scrim_rect.name = "AtmosphericScrim"
		_scrim_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_scrim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scrim_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_scrim_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_ui_root.add_child(_scrim_rect)
		_ui_root.move_child(_scrim_rect, 0)
	_apply_atmospheric_scrim_texture()


func _apply_title_shader_globals() -> void:
	RenderingServer.global_shader_parameter_set(&"global_rain_wetness", 0.78)
	RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", 0.40)
	RenderingServer.global_shader_parameter_set(&"global_panopticon_origin", SchemasScript.POS_PANOPTICON_EYE)
	RenderingServer.global_shader_parameter_set(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))


func _setup_world_environment() -> void:
	if _world_env == null:
		return
	var gpm: Node = _graphics_preset_manager()
	if gpm != null and gpm.has_method(&"create_default_night_environment"):
		var env_res: Variant = gpm.call(&"create_default_night_environment")
		if env_res is Environment:
			_world_env.environment = env_res as Environment
	elif _world_env.environment == null:
		var fallback_env := Environment.new()
		fallback_env.background_mode = Environment.BG_COLOR
		fallback_env.background_color = Color(0.03, 0.04, 0.08, 1.0)
		_world_env.environment = fallback_env

	if gpm != null and gpm.has_method(&"register_world_environment"):
		gpm.call(&"register_world_environment", _world_env, _moon_light, true)


func _build_3d_backdrop() -> void:
	_backdrop_built = true
	_beam_mats.clear()

	# 1. Mount procedural 49m Purdue Bell Tower + 90x90m wet-asphalt Boss Plaza
	if ResourceLoader.exists(BELL_TOWER_BUILDER_PATH):
		var bt_res: Resource = load(BELL_TOWER_BUILDER_PATH)
		if bt_res != null and bt_res.has_method(&"build"):
			var built: Variant = bt_res.call(&"build")
			if built is Node3D:
				_bell_tower_node = built as Node3D
				_plaza_root.add_child(_bell_tower_node)

	# 2. Wire sweeping Panopticon searchlight & locally duplicated volumetric beam materials
	if _bell_tower_node != null:
		_beam_pivot = _bell_tower_node.get_node_or_null("Socket_PanopticonEye/Socket_VolumetricBeam") as Node3D
		if _beam_pivot != null:
			for beam_name: String in ["VolumetricBeamMesh", "VolumetricBeamCounterCone"]:
				var bmi: MeshInstance3D = _beam_pivot.get_node_or_null(beam_name) as MeshInstance3D
				if bmi != null:
					var active_mat: Material = bmi.get_active_material(0)
					if active_mat is ShaderMaterial:
						var local_mat: ShaderMaterial = (active_mat as ShaderMaterial).duplicate() as ShaderMaterial
						bmi.set_surface_override_material(0, local_mat)
						_beam_mats.append(local_mat)

			_search_spot = SpotLight3D.new()
			_search_spot.name = "PanopticonSearchSpot"
			_search_spot.rotation_degrees = Vector3(BEAM_PITCH_DEG, 0.0, 0.0)
			_search_spot.light_color = COLOR_OLD_GOLD_LIGHT
			_search_spot.light_energy = 14.0
			_search_spot.light_volumetric_fog_energy = 3.2
			_search_spot.spot_range = 138.0
			_search_spot.spot_angle = 20.0
			_search_spot.spot_attenuation = 1.25
			_search_spot.shadow_enabled = false
			_beam_pivot.add_child(_search_spot)

	# 3. Surround plaza with 8 Purdue Old Gold streetlamps + 4 warm puddle-reflection lights + 2 holo pylons
	if ResourceLoader.exists(PROP_BUILDER_PATH):
		var prop_res: Resource = load(PROP_BUILDER_PATH)
		if prop_res != null:
			if prop_res.has_method(&"build_street_lamp"):
				var lamp_coords: Array[Vector3] = [
					Vector3(-18.0, 0.0, -24.0),
					Vector3(18.0, 0.0, -24.0),
					Vector3(-18.0, 0.0, 24.0),
					Vector3(18.0, 0.0, 24.0),
					Vector3(-24.0, 0.0, -14.0),
					Vector3(24.0, 0.0, -14.0),
					Vector3(-24.0, 0.0, 14.0),
					Vector3(24.0, 0.0, 14.0),
				]
				for idx: int in range(lamp_coords.size()):
					var lamp_pos: Vector3 = lamp_coords[idx]
					var lamp_var: Variant = prop_res.call(&"build_street_lamp")
					if lamp_var is Node3D:
						var lamp: Node3D = lamp_var as Node3D
						lamp.name = "TitlePlazaLamp_%d" % idx
						var yaw_inward: float = atan2(-lamp_pos.x, -lamp_pos.z)
						lamp.transform = Transform3D(Basis(Vector3.UP, yaw_inward), lamp_pos)
						_plaza_root.add_child(lamp)

						# 4 warm zero-shadow corner OmniLights at lantern height for wet-asphalt SSR reflections
						if idx < 4:
							var glow := OmniLight3D.new()
							glow.name = "PlazaLanternPool_%d" % idx
							glow.position = lamp_pos + Vector3(0.0, 5.1, 0.0)
							glow.light_color = Color(1.0, 0.76, 0.42, 1.0)
							glow.light_energy = 3.2
							glow.omni_range = 24.0
							glow.omni_attenuation = 1.4
							glow.light_volumetric_fog_energy = 1.1
							glow.shadow_enabled = false
							_plaza_root.add_child(glow)

			if prop_res.has_method(&"build_holo_signage"):
				var holo_gold_var: Variant = prop_res.call(&"build_holo_signage", false)
				if holo_gold_var is Node3D:
					var hg: Node3D = holo_gold_var as Node3D
					hg.name = "TitleHoloSignGold"
					hg.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(22.0)), Vector3(-14.0, 0.0, 26.0))
					_plaza_root.add_child(hg)

	# 4. Soft blue-hour twilight fill separating Bell Tower masonry from rainy dusk sky
	var rim_light := OmniLight3D.new()
	rim_light.name = "TowerBlueHourFillLight"
	rim_light.position = Vector3(-22.0, 14.0, -24.0)
	rim_light.light_color = Color(0.45, 0.58, 0.76, 1.0)
	rim_light.light_energy = 1.8
	rim_light.omni_range = 38.0
	rim_light.light_volumetric_fog_energy = 0.85
	rim_light.shadow_enabled = false
	_plaza_root.add_child(rim_light)

	# 5. Falling night rain GPUParticles3D
	_build_rain_particles()


func _build_rain_particles() -> void:
	if _atmosphere_root == null:
		return
	var rain := GPUParticles3D.new()
	rain.name = "TitleRainParticles"
	rain.position = Vector3(0.0, 48.0, 0.0)
	rain.amount = 650
	rain.lifetime = 1.4
	rain.preprocess = 1.0
	rain.visibility_aabb = AABB(Vector3(-48.0, -56.0, -48.0), Vector3(96.0, 68.0, 96.0))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(38.0, 2.0, 38.0)
	pmat.direction = Vector3(0.08, -1.0, 0.04)
	pmat.spread = 3.5
	pmat.initial_velocity_min = 24.0
	pmat.initial_velocity_max = 32.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	rain.process_material = pmat

	var streak_mesh := QuadMesh.new()
	streak_mesh.size = Vector2(0.025, 0.90)

	var streak_mat := StandardMaterial3D.new()
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak_mat.albedo_color = Color(0.72, 0.82, 0.98, 0.32)
	streak_mat.no_depth_test = false
	streak_mesh.material = streak_mat

	rain.draw_pass_1 = streak_mesh
	_atmosphere_root.add_child(rain)


func _update_orbital_camera(t_sec: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var angle: float = CAM_INITIAL_ANGLE_RAD + t_sec * CAM_ORBIT_SPEED_RAD
	var cam_y: float = CAM_BASE_HEIGHT + CAM_BOB_AMPLITUDE * sin(t_sec * 0.28)
	var cam_pos := Vector3(
		CAM_ORBIT_RADIUS * sin(angle),
		cam_y,
		CAM_ORBIT_RADIUS * cos(angle)
	)
	var base_target := Vector3(0.0, CAM_LOOK_HEIGHT, 0.0)
	var forward_horiz: Vector3 = Vector3(-cam_pos.x, 0.0, -cam_pos.z).normalized()
	var right_vec: Vector3 = forward_horiz.cross(Vector3.UP).normalized()
	# Shift look target slightly toward camera's -right so Bell Tower sits cleanly in right-center two-thirds
	var look_target: Vector3 = base_target + right_vec * CAM_LATERAL_OFFSET
	_camera.look_at_from_position(cam_pos, look_target, Vector3.UP)


func _update_panopticon_sweep(delta: float) -> void:
	var blend: float = 0.5 + 0.5 * sin(_elapsed * 0.65)
	if _beam_pivot != null and is_instance_valid(_beam_pivot):
		_beam_pivot.rotate_y(BEAM_SWEEP_SPEED_RAD * delta)

	if _search_spot != null and is_instance_valid(_search_spot):
		_search_spot.light_color = COLOR_OLD_GOLD_LIGHT.lerp(COLOR_CRIMSON_LIGHT, blend)
		_search_spot.light_energy = lerpf(13.5, 16.5, blend)

	if not _beam_mats.is_empty():
		var col: Color = COLOR_OLD_GOLD_BEAM.lerp(COLOR_CRIMSON_BEAM, blend)
		for smat: ShaderMaterial in _beam_mats:
			if smat != null and is_instance_valid(smat):
				smat.set_shader_parameter(&"beam_color", col)

	var pulse: float = 0.25 + 0.35 * (0.5 + 0.5 * sin(_elapsed * 1.1))
	RenderingServer.global_shader_parameter_set(&"global_corruption_pulse", pulse)


# ==============================================================================
# Editorial Minimalism Title UI (Control x GTA VI)
# ==============================================================================

func _apply_atmospheric_scrim_texture() -> void:
	if _scrim_rect == null:
		return
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.36, 0.62, 1.0])
	grad.colors = PackedColorArray([
		Color(0.039, 0.051, 0.071, 0.82),
		Color(0.039, 0.051, 0.071, 0.52),
		Color(0.039, 0.051, 0.071, 0.00),
		Color(0.039, 0.051, 0.071, 0.14),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 64
	tex.height = 1
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_scrim_rect.texture = tex


func _build_ui() -> void:
	_ui_built = true
	if _ui_root == null:
		return

	# Full-viewport margin hosting the frameless left editorial column + docked Load drawer (0 overlap at 1080p & 1440p)
	var left_margin := MarginContainer.new()
	left_margin.name = "LeftMenuMargin"
	left_margin.anchor_left = 0.0
	left_margin.anchor_top = 0.0
	left_margin.anchor_right = 1.0
	left_margin.anchor_bottom = 1.0
	left_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_margin.add_theme_constant_override("margin_left", 88)
	left_margin.add_theme_constant_override("margin_top", 64)
	left_margin.add_theme_constant_override("margin_right", 64)
	left_margin.add_theme_constant_override("margin_bottom", 64)
	_ui_root.add_child(left_margin)

	var workspace_hbox := HBoxContainer.new()
	workspace_hbox.name = "TitleWorkspaceHBox"
	workspace_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	workspace_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workspace_hbox.add_theme_constant_override("separation", 48)
	left_margin.add_child(workspace_hbox)

	var left_align := VBoxContainer.new()
	left_align.name = "LeftColumnAlign"
	left_align.alignment = BoxContainer.ALIGNMENT_CENTER
	left_align.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_align.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left_align.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workspace_hbox.add_child(left_align)

	# Frameless transparent container preserving canonical node name TitleMenuCard (width <= 420px)
	var menu_card := PanelContainer.new()
	menu_card.name = "TitleMenuCard"
	menu_card.custom_minimum_size = Vector2(396.0, 0.0)
	menu_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_apply_frameless_panel(menu_card)
	left_align.add_child(menu_card)

	var card_vbox := VBoxContainer.new()
	card_vbox.name = "TitleCardVBox"
	card_vbox.custom_minimum_size = Vector2(396.0, 0.0)
	card_vbox.add_theme_constant_override("separation", 8)
	menu_card.add_child(card_vbox)

	var kicker_lbl := Label.new()
	kicker_lbl.name = "KickerLabel"
	kicker_lbl.text = "WEST LAFAYETTE  ·  DEAD WEEK  ·  02:47 AM"
	_style_floating_label(kicker_lbl, &"micro", 11, COL_SLATE_MUTED)
	card_vbox.add_child(kicker_lbl)

	var main_title := Label.new()
	main_title.name = "MainTitleLabel"
	main_title.text = "PROTOCOL:\nBOILERMAKER"
	main_title.add_theme_constant_override(&"line_spacing", -4)
	_style_floating_label(main_title, &"display_bold", 48, COL_OFF_WHITE)
	card_vbox.add_child(main_title)

	var sub_title := Label.new()
	sub_title.name = "SubtitleLabel"
	sub_title.text = "THE BELL TOWER SINGULARITY"
	_style_floating_label(sub_title, &"display_semibold", 15, COL_GOLD_MATTE)
	card_vbox.add_child(sub_title)

	var title_gap := Control.new()
	title_gap.custom_minimum_size = Vector2(0.0, 4.0)
	card_vbox.add_child(title_gap)

	var gold_bar := _make_editorial_lead_divider("GoldAccentBar")
	card_vbox.add_child(gold_bar)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 12.0)
	card_vbox.add_child(spacer)

	# 5 Canonical Interactive Editorial Menu Items
	var btn_box := VBoxContainer.new()
	btn_box.name = "MenuButtonsVBox"
	btn_box.custom_minimum_size = Vector2(360.0, 0.0)
	btn_box.add_theme_constant_override("separation", 6)
	card_vbox.add_child(btn_box)

	_campaign_btn = _create_menu_button(btn_box, "CampaignButton", "Start Campaign", COL_GOLD_MATTE, 46.0, 18, true, false)
	_campaign_btn.pressed.connect(start_campaign)

	_free_roam_btn = _create_menu_button(btn_box, "FreeRoamButton", "Free-Roam Sandbox", COL_GOLD_MATTE, 44.0, 17, false, false)
	_free_roam_btn.pressed.connect(start_free_roam)

	_load_btn = _create_menu_button(btn_box, "LoadButton", "Load Save", COL_GOLD_MATTE, 44.0, 17, false, false)
	_load_btn.pressed.connect(open_load_panel)

	_graphics_btn = _create_menu_button(btn_box, "GraphicsButton", "Graphics Presets  [F2]", COL_GOLD_MATTE, 44.0, 17, false, false)
	_graphics_btn.pressed.connect(open_graphics_menu)

	_quit_btn = _create_menu_button(btn_box, "QuitButton", "Quit Game", COL_CRIMSON, 42.0, 16, false, true)
	_quit_btn.pressed.connect(quit_game)

	var footer_spacer := Control.new()
	footer_spacer.custom_minimum_size = Vector2(0.0, 14.0)
	card_vbox.add_child(footer_spacer)

	card_vbox.add_child(_make_hairline_divider("FooterHairline"))

	# Clean editorial status & build footer
	_status_label = Label.new()
	_status_label.name = "StatusLabel"
	_status_label.text = "Purdue Campus Panopticon feed active."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(380.0, 24.0)
	_style_floating_label(_status_label, &"body_regular", 12, COL_SLATE_MUTED)
	card_vbox.add_child(_status_label)

	var build_meta := Label.new()
	build_meta.name = "TelemetryMetaLabel"
	var api_ver: String = RenderingServer.get_video_adapter_api_version().strip_edges()
	var vulkan_tag: String = ("VULKAN %s" % api_ver) if (not api_ver.is_empty() and not _is_headless()) else "VULKAN FORWARD+"
	build_meta.text = "PURDUE WEST LAFAYETTE  ·  %s  ·  JOLT 120 HZ" % vulkan_tag
	_style_floating_label(build_meta, &"micro", 10, Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.72))
	card_vbox.add_child(build_meta)

	# Responsive Load Save Slot Drawer docked beside TitleMenuCard (guaranteed 0 overlap at 1080p & 1440p)
	_build_load_slot_panel(workspace_hbox)

	# Bottom-right minimal matte preset strip
	var badge_panel := PanelContainer.new()
	badge_panel.name = "PresetTelemetryBadge"
	badge_panel.anchor_left = 1.0
	badge_panel.anchor_top = 1.0
	badge_panel.anchor_right = 1.0
	badge_panel.anchor_bottom = 1.0
	badge_panel.offset_left = -332.0
	badge_panel.offset_top = -54.0
	badge_panel.offset_right = -28.0
	badge_panel.offset_bottom = -20.0
	_apply_glass_panel(badge_panel, COL_GOLD_MATTE, {
		"bg_top": COL_MATTE_SUBTLE,
		"bg_bot": COL_MATTE_PRIMARY,
		"border_color": COL_HAIRLINE_SUBTLE,
		"border_thickness": 1.0,
		"corner_radius": 2.0,
		"left_accent_width": 2.0,
		"pad_left": 14.0,
		"pad_right": 14.0,
		"pad_top": 8.0,
		"pad_bottom": 8.0,
	})
	_ui_root.add_child(badge_panel)

	_preset_badge_label = Label.new()
	_preset_badge_label.name = "PresetBadgeLabel"
	_preset_badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_preset_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(_preset_badge_label, &"mono_regular", 11, COL_SLATE_MUTED, false)
	badge_panel.add_child(_preset_badge_label)

	# Dynamically mount GraphicsMenu.gd (NO static preload!)
	_mount_graphics_menu()


func _build_load_slot_panel(workspace_hbox: HBoxContainer) -> void:
	var drawer_align := VBoxContainer.new()
	drawer_align.name = "LoadDrawerAlign"
	drawer_align.alignment = BoxContainer.ALIGNMENT_CENTER
	drawer_align.size_flags_vertical = Control.SIZE_EXPAND_FILL
	drawer_align.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	drawer_align.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workspace_hbox.add_child(drawer_align)

	_load_panel = PanelContainer.new()
	_load_panel.name = "LoadSlotPanel"
	_load_panel.visible = false
	_load_panel.custom_minimum_size = Vector2(440.0, 0.0)
	_load_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_apply_glass_panel(_load_panel, COL_GOLD_MATTE, {
		"bg_top": COL_MATTE_PRIMARY,
		"bg_bot": COL_MATTE_DEEP,
		"border_color": COL_HAIRLINE_SUBTLE,
		"border_thickness": 1.0,
		"corner_radius": 2.0,
		"left_accent_width": 2.0,
		"pad_left": 24.0,
		"pad_right": 24.0,
		"pad_top": 22.0,
		"pad_bottom": 22.0,
	})
	drawer_align.add_child(_load_panel)

	var lvbox := VBoxContainer.new()
	lvbox.name = "LoadSlotVBox"
	lvbox.add_theme_constant_override("separation", 10)
	_load_panel.add_child(lvbox)

	var ltitle := Label.new()
	ltitle.name = "LoadPanelTitle"
	ltitle.text = "LOAD SAVED SESSION"
	_style_label(ltitle, &"display_bold", 17, COL_OFF_WHITE, false)
	lvbox.add_child(ltitle)

	lvbox.add_child(_make_hairline_divider("LoadDivider"))

	_load_empty_notice = Label.new()
	_load_empty_notice.name = "EmptySavesNotice"
	_load_empty_notice.text = "No saved campaign data found — start a new session."
	_load_empty_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_style_label(_load_empty_notice, &"body_regular", 12, COL_SLATE_MUTED, false)
	lvbox.add_child(_load_empty_notice)

	_load_slot_buttons.clear()
	for idx: int in range(SAVE_SLOT_COUNT):
		var sbtn := Button.new()
		sbtn.name = "SaveSlotRow_%d" % idx
		sbtn.text = "Slot %d  ·  Empty" % (idx + 1)
		sbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sbtn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sbtn.custom_minimum_size = Vector2(392.0, 48.0)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.disabled = true
		sbtn.pressed.connect(load_save_slot.bind(idx))
		_style_drawer_button(sbtn, COL_GOLD_MATTE, true, 13)
		lvbox.add_child(sbtn)
		_load_slot_buttons.append(sbtn)

	var back_btn := Button.new()
	back_btn.name = "DrawerCloseButton"
	back_btn.text = "Back"
	back_btn.custom_minimum_size = Vector2(0.0, 38.0)
	_style_drawer_button(back_btn, COL_GOLD_MATTE, false, 13)
	back_btn.pressed.connect(close_load_panel)
	lvbox.add_child(back_btn)


func _mount_graphics_menu() -> void:
	if _ui_root == null or not ResourceLoader.exists(GRAPHICS_MENU_SCRIPT_PATH):
		return
	var gscript: Resource = load(GRAPHICS_MENU_SCRIPT_PATH)
	if gscript is Script:
		var inst: Variant = (gscript as Script).new()
		if inst is Control:
			_graphics_menu = inst as Control
			_graphics_menu.set("handle_f2_hotkey", true)
			_graphics_menu.set("manage_pause_and_mouse", false)
			_graphics_menu.set("embedded_mode", false)
			_graphics_menu.visible = false
			_ui_root.add_child(_graphics_menu)


func _create_menu_button(
	parent: Control,
	node_name: String,
	label_text: String,
	hover_accent: Color,
	min_height: float = 44.0,
	font_px: int = 17,
	is_primary: bool = false,
	is_destructive: bool = false
) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.text = label_text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(360.0, min_height)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_editorial_menu_item(btn, hover_accent, is_primary, is_destructive, font_px)
	parent.add_child(btn)
	return btn


func _make_editorial_lead_divider(node_name: String) -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.name = node_name
	bar.add_theme_constant_override("separation", 0)
	bar.custom_minimum_size = Vector2(0.0, 2.0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var lead := ColorRect.new()
	lead.name = "GoldLeadSegment"
	lead.custom_minimum_size = Vector2(48.0, 2.0)
	lead.color = COL_GOLD_MATTE
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(lead)

	var rule := ColorRect.new()
	rule.name = "HairlineSegment"
	rule.custom_minimum_size = Vector2(0.0, 1.0)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.color = COL_HAIRLINE_SUBTLE
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(rule)
	return bar


func _make_hairline_divider(node_name: String) -> ColorRect:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_hairline_divider"):
		var res: Variant = tf.call(&"make_hairline_divider", node_name, COL_HAIRLINE_SUBTLE, 1.0, false)
		if res is ColorRect:
			return res as ColorRect
	var rect := ColorRect.new()
	rect.name = node_name
	rect.color = COL_HAIRLINE_SUBTLE
	rect.custom_minimum_size = Vector2(0.0, 1.0)
	rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _get_theme_factory() -> GDScript:
	if _tf == null and ResourceLoader.exists(UI_THEME_FACTORY_PATH):
		_tf = ResourceLoader.load(UI_THEME_FACTORY_PATH) as GDScript
	return _tf


func _apply_frameless_panel(panel: Control) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_frameless_panel"):
		tf.call(&"apply_frameless_panel", panel)
		return
	panel.material = null
	panel.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())


func _apply_glass_panel(panel: Control, accent: Color, opts: Dictionary = {}) -> void:
	if panel == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"apply_glass_panel"):
		tf.call(&"apply_glass_panel", panel, accent, opts)
		return
	var pad_l: float = float(opts.get("pad_left", opts.get("pad_h", 20.0)))
	var pad_r: float = float(opts.get("pad_right", opts.get("pad_h", 20.0)))
	var pad_t: float = float(opts.get("pad_top", opts.get("pad_v", 18.0)))
	var pad_b: float = float(opts.get("pad_bottom", opts.get("pad_v", 18.0)))
	var border_col: Color = opts.get("border_color", COL_HAIRLINE_SUBTLE) as Color if opts.get("border_color", null) is Color else COL_HAIRLINE_SUBTLE
	var bg_col: Color = opts.get("bg_bot", COL_MATTE_DEEP) as Color if opts.get("bg_bot", null) is Color else COL_MATTE_DEEP
	var left_w: int = int(roundf(float(opts.get("left_accent_width", 0.0))))
	var sb: StyleBoxFlat = _make_editorial_box(bg_col, border_col, accent if left_w > 0 else Color(0, 0, 0, 0), left_w, 2, pad_l, pad_t)
	sb.content_margin_right = pad_r
	sb.content_margin_bottom = pad_b
	panel.add_theme_stylebox_override(&"panel", sb)


func _style_label(lbl: Control, role: StringName, font_px: int, color: Color, shadow: bool = true) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", lbl, role, font_px, color, shadow)
		return
	lbl.add_theme_font_size_override(&"font_size", font_px)
	lbl.add_theme_color_override(&"font_color", color)
	if shadow:
		lbl.add_theme_color_override(&"font_shadow_color", COL_TEXT_SHADOW_SOFT)
		lbl.add_theme_constant_override(&"shadow_offset_x", 0)
		lbl.add_theme_constant_override(&"shadow_offset_y", 2)
		lbl.add_theme_constant_override(&"shadow_outline_size", 4)


func _style_floating_label(lbl: Control, role: StringName, font_px: int, color: Color) -> void:
	if lbl == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_floating_label"):
		tf.call(&"style_floating_label", lbl, role, font_px, color)
		return
	_style_label(lbl, role, font_px, color, true)


func _style_editorial_menu_item(
	btn: Button,
	hover_accent: Color,
	is_primary: bool,
	is_destructive: bool,
	font_px: int = 17
) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"get_font"):
		var f_res: Variant = tf.call(&"get_font", &"display_semibold")
		if f_res is Font:
			btn.add_theme_font_override(&"font", f_res as Font)
	btn.add_theme_font_size_override(&"font_size", maxi(font_px, 1))

	var rest_rule: Color = COL_GOLD_MATTE if is_primary else Color(1.0, 1.0, 1.0, 0.14 if not is_destructive else 0.10)
	var rest_bg: Color = Color(0.055, 0.067, 0.086, 0.0)
	var hover_bg: Color = Color(1.0, 1.0, 1.0, 0.07)
	var pressed_bg: Color = Color(hover_accent.r, hover_accent.g, hover_accent.b, 0.16)

	btn.add_theme_stylebox_override(&"normal", _make_editorial_box(rest_bg, Color(0, 0, 0, 0), rest_rule, 2, 0, 16.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_box(hover_bg, Color(0, 0, 0, 0), hover_accent, 2, 0, 16.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_box(pressed_bg, Color(0, 0, 0, 0), hover_accent, 2, 0, 16.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_box(hover_bg, Color(0, 0, 0, 0), hover_accent, 2, 0, 16.0, 8.0))
	btn.add_theme_stylebox_override(&"disabled", _make_editorial_box(rest_bg, Color(0, 0, 0, 0), Color(1.0, 1.0, 1.0, 0.06), 2, 0, 16.0, 8.0))

	var base_text: Color = COL_SLATE_MUTED.lerp(COL_OFF_WHITE, 0.55) if is_destructive else COL_OFF_WHITE
	var hover_text: Color = COL_CRIMSON.lightened(0.18) if is_destructive else Color(1.0, 0.992, 0.976, 1.0)
	btn.add_theme_color_override(&"font_color", base_text)
	btn.add_theme_color_override(&"font_hover_color", hover_text)
	btn.add_theme_color_override(&"font_pressed_color", hover_accent)
	btn.add_theme_color_override(&"font_focus_color", hover_text)
	btn.add_theme_color_override(&"font_disabled_color", Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.55))


func _style_drawer_button(btn: Button, accent: Color, is_disabled_style: bool, font_px: int = 13) -> void:
	if btn == null:
		return
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"style_button"):
		tf.call(&"style_button", btn, accent, false, is_disabled_style, font_px)
		return
	var bg: Color = Color(COL_MATTE_SUBTLE.r, COL_MATTE_SUBTLE.g, COL_MATTE_SUBTLE.b, 0.56) if is_disabled_style else COL_MATTE_ELEVATED
	var border: Color = Color(1.0, 1.0, 1.0, 0.06) if is_disabled_style else COL_HAIRLINE_SUBTLE
	btn.add_theme_stylebox_override(&"normal", _make_editorial_box(bg, border, Color(0, 0, 0, 0), 0, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"hover", _make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"pressed", _make_editorial_box(COL_GOLD_SUBTLE_FILL, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"focus", _make_editorial_box(COL_SURFACE_HOVER, COL_HAIRLINE_STRONG, accent, 2, 2, 14.0, 8.0))
	btn.add_theme_stylebox_override(&"disabled", _make_editorial_box(bg, border, Color(0, 0, 0, 0), 0, 2, 14.0, 8.0))
	btn.add_theme_font_size_override(&"font_size", font_px)
	btn.add_theme_color_override(&"font_color", COL_SLATE_MUTED if is_disabled_style else COL_OFF_WHITE)
	btn.add_theme_color_override(&"font_hover_color", COL_OFF_WHITE)
	btn.add_theme_color_override(&"font_pressed_color", COL_OFF_WHITE)
	btn.add_theme_color_override(&"font_focus_color", COL_OFF_WHITE)
	btn.add_theme_color_override(&"font_disabled_color", Color(COL_SLATE_MUTED.r, COL_SLATE_MUTED.g, COL_SLATE_MUTED.b, 0.55))


func _make_editorial_box(
	bg: Color,
	border: Color,
	left_accent: Color = Color(0.0, 0.0, 0.0, 0.0),
	left_w: int = 0,
	radius_px: int = 2,
	pad_h: float = 12.0,
	pad_v: float = 8.0
) -> StyleBoxFlat:
	var tf: GDScript = _get_theme_factory()
	if tf != null and tf.has_method(&"make_editorial_panel_stylebox"):
		var res: Variant = tf.call(&"make_editorial_panel_stylebox", bg, border, left_accent, left_w, radius_px, pad_h, pad_v)
		if res is StyleBoxFlat:
			return res as StyleBoxFlat
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if left_w > 0 and left_accent.a > 0.005:
		sb.border_color = left_accent
		sb.border_width_left = maxi(left_w, 1)
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	elif border.a > 0.005:
		sb.border_color = border
		sb.border_width_left = 1
		sb.border_width_top = 1
		sb.border_width_right = 1
		sb.border_width_bottom = 1
	sb.corner_detail = 4
	sb.set_corner_radius_all(clampi(radius_px, 0, 8))
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


# ==============================================================================
# SaveManager Dual-Signature Adapter & Scene Transition Helpers
# ==============================================================================

func _transition_to_main_world(status_msg: String) -> bool:
	_set_status(status_msg, COL_GOLD_MATTE)
	if not ResourceLoader.exists(MAIN_WORLD_SCENE_PATH):
		_set_status("MainWorld.tscn not yet available on disk.", COL_GOLD_MATTE)
		return false
	if not is_inside_tree() or get_tree() == null:
		return false
	var err: Error = get_tree().change_scene_to_file(MAIN_WORLD_SCENE_PATH)
	if err != OK:
		_set_status("Failed to load MainWorld.tscn (error %d)." % int(err), COL_CRIMSON)
		return false
	return true


func _query_save_slots() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var sm: Node = _save_manager()
	if sm != null:
		var raw_list: Variant = null
		if sm.has_method(&"list_save_slots"):
			raw_list = sm.call(&"list_save_slots")
		elif sm.has_method(&"list_slots"):
			raw_list = sm.call(&"list_slots")
		if raw_list is Array:
			for item: Variant in (raw_list as Array):
				if item is Dictionary:
					result.append(item as Dictionary)
			if result.size() >= SAVE_SLOT_COUNT:
				return result

	result.clear()
	for idx: int in range(SAVE_SLOT_COUNT):
		var exists: bool = _has_save_in_slot(idx)
		var meta: Dictionary = {}
		if sm != null and sm.has_method(&"get_slot_metadata"):
			var raw_meta: Variant = sm.call(&"get_slot_metadata", idx)
			if raw_meta is Dictionary:
				meta = raw_meta as Dictionary
		result.append({
			"slot_index": idx,
			"exists": exists,
			"metadata": meta,
		})
	return result


func _has_save_in_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SAVE_SLOT_COUNT:
		return false
	var sm: Node = _save_manager()
	if sm != null:
		if sm.has_method(&"has_save_slot"):
			return bool(sm.call(&"has_save_slot", slot_index))
		if sm.has_method(&"has_save"):
			return bool(sm.call(&"has_save", slot_index))
		if sm.has_method(&"get_save_path"):
			var save_path: String = str(sm.call(&"get_save_path", slot_index))
			return not save_path.is_empty() and FileAccess.file_exists(save_path)
	return FileAccess.file_exists("user://save_slot_%d.json" % slot_index)


func _count_occupied_save_slots() -> int:
	var count: int = 0
	for idx: int in range(SAVE_SLOT_COUNT):
		if _has_save_in_slot(idx):
			count += 1
	return count


func _is_save_call_ok(res: Variant) -> bool:
	var t: int = typeof(res)
	if t == TYPE_BOOL:
		return bool(res)
	if t == TYPE_INT:
		return int(res) == OK
	return false


func _format_slot_label(slot_index: int, meta: Dictionary) -> String:
	var mode_str: String = "Free-Roam" if bool(meta.get("is_freeroam", false)) else "Campaign"
	var mission_str: String = str(meta.get("current_mission_id", meta.get("mission_id", "")))
	if mission_str.is_empty():
		mission_str = "Campus Open World"
	var grit_val: int = int(meta.get("grit_tokens", 0))
	var logs_val: int = int(meta.get("audio_logs_count", meta.get("collected_logs_count", 0)))
	return "Slot %d  ·  %s (%s)  ·  %d Grit  ·  %d/10 Logs" % [
		slot_index + 1, mode_str, mission_str, grit_val, logs_val
	]


# ==============================================================================
# Signals, Audio & Autoload Accessors
# ==============================================================================

func _on_graphics_preset_changed(_preset_name: StringName) -> void:
	_refresh_preset_badge()


func _refresh_preset_badge() -> void:
	if _preset_badge_label == null:
		return
	var gpm: Node = _graphics_preset_manager()
	var preset_txt: String = "RTX_ULTRA"
	if gpm != null and gpm.has_method(&"get_preset_name"):
		var raw_name: String = str(gpm.call(&"get_preset_name")).strip_edges()
		if not raw_name.is_empty():
			preset_txt = raw_name
	_preset_badge_label.text = "%s  ·  [F2] GRAPHICS" % preset_txt


func _set_status(msg: String, color: Color) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)


func _start_ambient_audio() -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"set_music_intensity"):
		synth.call(&"set_music_intensity", 0)


func _play_ui_sfx(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, -6.0, 1.0)


func _ensure_input_actions() -> void:
	if ResourceLoader.exists(INPUT_BOOTSTRAP_PATH):
		var scr: Resource = load(INPUT_BOOTSTRAP_PATH)
		if scr != null and scr.has_method(&"ensure_actions"):
			scr.call(&"ensure_actions")


func _is_headless() -> bool:
	return DisplayServer.get_name().to_lower() == "headless" or RenderingServer.get_rendering_device() == null


func _connect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"graphics_preset_changed"):
		if not bus.is_connected(&"graphics_preset_changed", _on_graphics_preset_changed):
			bus.connect(&"graphics_preset_changed", _on_graphics_preset_changed)


func _disconnect_event_bus() -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"graphics_preset_changed"):
		if bus.is_connected(&"graphics_preset_changed", _on_graphics_preset_changed):
			bus.disconnect(&"graphics_preset_changed", _on_graphics_preset_changed)


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _graphics_preset_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GraphicsPresetManager")


func _mission_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/MissionManager")


func _save_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/SaveManager")


func _professor_witt_advisor() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/ProfessorWittAdvisor")
