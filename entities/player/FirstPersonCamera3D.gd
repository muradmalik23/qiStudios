class_name FirstPersonCamera3D
extends Camera3D
## Strictly First-Person Camera with Layer-20 Shared-World3D Depth-Cleared Viewmodel SubViewport,
## mouse look (+/-85 deg pitch clamp), headbob, crouch/slide height & roll, non-Q/E peek lean
## with wall-clipping guard, dynamic FOV warp, spring recoil kick, and quadratic trauma shake.
## Zero third-person on-foot mode: vehicle_camera_toggle ([V]) is intentionally ignored on foot.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const WORLD_CULL_MASK: int = 0x7FFFF        # 524287 — Layers 1..19 (excludes Layer 20 viewmodels)
const VIEWMODEL_LAYER_MASK: int = 1 << 19   # 524288 — Layer 20 exclusively

const PITCH_MIN_RAD: float = deg_to_rad(-85.0)
const PITCH_MAX_RAD: float = deg_to_rad(85.0)

const BASE_FOV: float = 82.0
const SPRINT_FOV_BONUS: float = 7.0
const SLIDE_FOV_BONUS: float = 12.0
const FOV_MIN: float = 30.0
const FOV_MAX: float = 140.0
const SETTINGS_FOV_MIN: float = 60.0
const SETTINGS_FOV_MAX: float = 120.0
const VIEWMODEL_BASE_FOV: float = 68.0

const LAND_DIP_PER_AIR_SEC: float = 0.11
const LAND_DIP_MAX_M: float = 0.085
const LAND_DIP_MIN_AIR_SEC: float = 0.18

const HEAD_HEIGHT_DEFAULT: float = 1.68
const LEAN_MAX_OFFSET_M: float = 0.32
const LEAN_WALL_MARGIN_M: float = 0.14
const LEAN_MAX_ROLL_RAD: float = deg_to_rad(10.0)
const SLIDE_ROLL_RAD: float = deg_to_rad(4.5)

const TRAUMA_DECAY_PER_SEC: float = 1.65
const SHAKE_MAX_PITCH_RAD: float = deg_to_rad(3.2)
const SHAKE_MAX_YAW_RAD: float = deg_to_rad(2.8)
const SHAKE_MAX_ROLL_RAD: float = deg_to_rad(4.2)
const SHAKE_MAX_OFFSET_M: float = 0.028

const RECOIL_SNAP_RATE: float = 28.0
const RECOIL_RECOVERY_RATE: float = 9.5
const RECOIL_MAX_PITCH_RAD: float = deg_to_rad(18.0)
const RECOIL_MAX_YAW_RAD: float = deg_to_rad(8.0)
const RECAPTURE_FIRE_GUARD_MSEC: int = 120

@export var mouse_sensitivity: float = 0.0022
@export var auto_capture_mouse: bool = true

var _head_pivot: Node3D = null
var _player_body: CharacterBody3D = null
var _viewmodel_anchor: Node3D = null
var _viewmodel_lighting_rig: Node3D = null
var _weapon_rig: Node3D = null
var _viewmodel_canvas_layer: CanvasLayer = null
var _viewmodel_container: SubViewportContainer = null
var _viewmodel_viewport: SubViewport = null
var _viewmodel_camera: Camera3D = null

var _is_headless: bool = false
var _mouse_captured_logical: bool = false
var _mouse_recapture_guard_until_msec: int = 0
var _viewmodels_visible: bool = true
var _last_viewmodel_active: int = -1

var _pitch_rad: float = 0.0
var _last_applied_head_pitch: float = 0.0
var _last_applied_cam_rot: Vector3 = Vector3.ZERO
var _fallback_yaw_rad: float = 0.0
var _current_head_y: float = HEAD_HEIGHT_DEFAULT

var _lean_x: float = 0.0
var _lean_roll: float = 0.0
var _slide_roll: float = 0.0

var _bob_phase: float = 0.0
var _bob_offset: Vector2 = Vector2.ZERO
var _extra_fov_deg: float = 0.0

var _trauma: float = 0.0
var _shake_clock: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _shake_rot: Vector3 = Vector3.ZERO

var _recoil_pitch: float = 0.0
var _recoil_yaw: float = 0.0
var _recoil_target_pitch: float = 0.0
var _recoil_target_yaw: float = 0.0

# ---- Settings consumers (owning client; guarded so the camera works without /root/Settings) ----
var _base_fov: float = BASE_FOV
var _invert_y: bool = false
var _shake_scale: float = 1.0
var _settings_connected: bool = false

# ---- Landing dip ----
var _air_time: float = 0.0
var _was_grounded: bool = true
var _land_dip: float = 0.0
var _land_dip_vel: float = 0.0


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")

	_head_pivot = get_parent() as Node3D
	if _head_pivot != null:
		_current_head_y = _head_pivot.position.y
		_player_body = _head_pivot.get_parent() as CharacterBody3D

	_viewmodel_anchor = get_node_or_null("ViewmodelAnchor") as Node3D
	if _viewmodel_anchor != null:
		_weapon_rig = _viewmodel_anchor.get_node_or_null("WeaponRig") as Node3D

	var vm_owner: Node = _player_body
	if vm_owner == null and _head_pivot != null:
		vm_owner = _head_pivot.get_parent()
	if vm_owner == null:
		vm_owner = get_parent()
	if vm_owner != null:
		_viewmodel_canvas_layer = vm_owner.get_node_or_null(
			"ViewmodelCanvasLayer"
		) as CanvasLayer
		if _viewmodel_canvas_layer != null:
			_viewmodel_container = _viewmodel_canvas_layer.get_node_or_null(
				"ViewmodelSubViewportContainer"
			) as SubViewportContainer
		else:
			_viewmodel_container = vm_owner.get_node_or_null(
				"ViewmodelCanvasLayer/ViewmodelSubViewportContainer"
			) as SubViewportContainer
		if _viewmodel_container != null:
			_viewmodel_viewport = _viewmodel_container.get_node_or_null(
				"ViewmodelSubViewport"
			) as SubViewport
			if _viewmodel_viewport != null:
				_viewmodel_camera = _viewmodel_viewport.get_node_or_null(
					"ViewmodelCamera3D"
				) as Camera3D

	cull_mask = WORLD_CULL_MASK
	_refresh_settings_cache()
	fov = _base_fov
	near = 0.05
	far = 1200.0

	_configure_viewmodel_pipeline()
	refresh_viewmodel_layers()
	call_deferred(&"refresh_viewmodel_layers")

	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"graphics_preset_changed"):
		var preset_cb := Callable(self, &"_on_graphics_preset_changed")
		if not bus.is_connected(&"graphics_preset_changed", preset_cb):
			bus.connect(&"graphics_preset_changed", preset_cb)
	_connect_settings_signals()

	if auto_capture_mouse and not _is_modal_ui_open():
		set_mouse_captured(true)

	_apply_head_transform()
	_sync_viewmodel_viewport()


func _exit_tree() -> void:
	var bus: Node = get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"graphics_preset_changed"):
		var preset_cb := Callable(self, &"_on_graphics_preset_changed")
		if bus.is_connected(&"graphics_preset_changed", preset_cb):
			bus.disconnect(&"graphics_preset_changed", preset_cb)
	_disconnect_settings_signals()


# ---------------------------------------------------------------------------
# Settings consumers
# ---------------------------------------------------------------------------

func _settings_node() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Settings")


func _settings_value(section: String, key: String, fallback: Variant) -> Variant:
	var s: Node = _settings_node()
	if s == null or not s.has_method(&"get_value"):
		return fallback
	var v: Variant = s.call(&"get_value", section, key, fallback)
	return fallback if v == null else v


func _connect_settings_signals() -> void:
	var cb := Callable(self, &"_on_settings_changed")
	var s: Node = _settings_node()
	if s != null and s.has_signal(&"changed"):
		if not s.is_connected(&"changed", cb):
			s.connect(&"changed", cb)
		_settings_connected = true
		return
	# Fallback: EventBus relays the same payload (only used if Settings lacks the signal).
	var bus: Node = get_node_or_null(^"/root/EventBus")
	if bus != null and bus.has_signal(&"settings_changed") and not bus.is_connected(&"settings_changed", cb):
		bus.connect(&"settings_changed", cb)
		_settings_connected = true


func _disconnect_settings_signals() -> void:
	if not _settings_connected:
		return
	_settings_connected = false
	var cb := Callable(self, &"_on_settings_changed")
	var s: Node = get_node_or_null(^"/root/Settings")
	if s != null and s.has_signal(&"changed") and s.is_connected(&"changed", cb):
		s.disconnect(&"changed", cb)
	var bus: Node = get_node_or_null(^"/root/EventBus")
	if bus != null and bus.has_signal(&"settings_changed") and bus.is_connected(&"settings_changed", cb):
		bus.disconnect(&"settings_changed", cb)


func _on_settings_changed(_section: Variant = null, _key: Variant = null, _value: Variant = null) -> void:
	var old_base: float = _base_fov
	_refresh_settings_cache()
	if absf(_base_fov - old_base) > 1e-3:
		# Shift immediately so the change is visible even when locomotion feedback isn't ticking.
		fov = clampf(fov + (_base_fov - old_base), FOV_MIN, FOV_MAX)


func _refresh_settings_cache() -> void:
	var f: float = float(_settings_value("video", "fov", BASE_FOV))
	_base_fov = clampf(f, SETTINGS_FOV_MIN, SETTINGS_FOV_MAX) if is_finite(f) else BASE_FOV
	_invert_y = bool(_settings_value("controls", "invert_y", false))
	var s: Node = _settings_node()
	if s != null and s.has_method(&"get_camera_shake_scale"):
		var sc: float = float(s.call(&"get_camera_shake_scale"))
		_shake_scale = clampf(sc, 0.0, 1.0) if is_finite(sc) else 1.0
	else:
		_shake_scale = 1.0


## Sensitivity multiplier from Settings (1.0 without Settings). ADS uses the ADS multiplier.
func _settings_sens_mult() -> float:
	var s: Node = _settings_node()
	if s == null or not s.has_method(&"get_mouse_sensitivity"):
		return 1.0
	var m: float = float(s.call(&"get_mouse_sensitivity", _is_ads_active()))
	return m if (is_finite(m) and m > 0.0) else 1.0


func _is_ads_active() -> bool:
	if _weapon_rig == null and _viewmodel_anchor != null:
		_weapon_rig = _viewmodel_anchor.get_node_or_null("WeaponRig") as Node3D
	if _weapon_rig != null and is_instance_valid(_weapon_rig) and _weapon_rig.has_method(&"is_aiming"):
		return bool(_weapon_rig.call(&"is_aiming"))
	return false


func _is_modal_ui_open() -> bool:
	if not is_inside_tree():
		return false
	var s: Node = _settings_node()
	if s != null and s.has_method(&"is_menu_open") and bool(s.call(&"is_menu_open")):
		return true
	for n: Node in get_tree().get_nodes_in_group(&"modal_ui"):
		if not is_instance_valid(n) or not n.is_inside_tree():
			continue
		if n is CanvasItem:
			if (n as CanvasItem).is_visible_in_tree():
				return true
		else:
			return true
	return false


func get_base_fov() -> float:
	return _base_fov


func get_shake_scale() -> float:
	return _shake_scale


func _configure_viewmodel_pipeline() -> void:
	if _viewmodel_container != null:
		_viewmodel_container.stretch = true
		_viewmodel_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if _viewmodel_viewport != null:
		_viewmodel_viewport.transparent_bg = true
		_viewmodel_viewport.own_world_3d = false
		_viewmodel_viewport.msaa_3d = Viewport.MSAA_DISABLED
		_viewmodel_viewport.use_taa = false
		_viewmodel_viewport.positional_shadow_atlas_size = 0
		_viewmodel_viewport.handle_input_locally = false
		_viewmodel_viewport.audio_listener_enable_2d = false
		_viewmodel_viewport.audio_listener_enable_3d = false

	if _viewmodel_camera != null:
		_viewmodel_camera.cull_mask = VIEWMODEL_LAYER_MASK
		_viewmodel_camera.near = 0.02
		_viewmodel_camera.far = 10.0
		_viewmodel_camera.fov = VIEWMODEL_BASE_FOV
		_viewmodel_camera.current = true
		_viewmodel_camera.environment = _build_viewmodel_environment()
		if _viewmodel_camera.environment != null and _viewmodel_camera.environment.sky == null:
			call_deferred(&"_sync_shared_world_sky")

	_setup_viewmodel_lighting_rig()


func _build_viewmodel_environment() -> Environment:
	var vm_env := Environment.new()
	vm_env.background_mode = Environment.BG_CLEAR_COLOR
	var shared_sky: Sky = _resolve_shared_world_sky()
	_apply_viewmodel_sky(vm_env, shared_sky)
	vm_env.ambient_light_color = Color(0.24, 0.29, 0.38, 1.0)
	vm_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	vm_env.tonemap_exposure = 1.02
	vm_env.tonemap_white = 8.0
	vm_env.fog_enabled = false
	vm_env.volumetric_fog_enabled = false
	vm_env.sdfgi_enabled = false
	vm_env.ssr_enabled = false
	vm_env.ssao_enabled = false
	vm_env.ssil_enabled = false
	vm_env.glow_enabled = false
	return vm_env


func _resolve_shared_world_sky() -> Sky:
	if not is_inside_tree():
		return null
	var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
	if gpm == null:
		return null
	var we: WorldEnvironment = gpm.get(&"world_environment") as WorldEnvironment
	if we == null or not is_instance_valid(we) or we.environment == null:
		return null
	return we.environment.sky


func _apply_viewmodel_sky(vm_env: Environment, shared_sky: Sky) -> void:
	if vm_env == null:
		return
	if shared_sky != null:
		vm_env.sky = shared_sky
		vm_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		vm_env.ambient_light_sky_contribution = 0.72
		vm_env.ambient_light_energy = 0.90
	else:
		vm_env.sky = null
		vm_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		vm_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		vm_env.ambient_light_energy = 1.00


func _sync_shared_world_sky() -> void:
	if _viewmodel_camera == null or not is_instance_valid(_viewmodel_camera):
		return
	var vm_env: Environment = _viewmodel_camera.environment
	if vm_env == null:
		return
	var shared_sky: Sky = _resolve_shared_world_sky()
	if shared_sky == null or vm_env.sky == shared_sky:
		return
	_apply_viewmodel_sky(vm_env, shared_sky)


func _on_graphics_preset_changed(_preset_name: StringName) -> void:
	_sync_shared_world_sky()


func _setup_viewmodel_lighting_rig() -> void:
	if _viewmodel_anchor == null:
		return
	var rig := _viewmodel_anchor.get_node_or_null("ViewmodelLightingRig") as Node3D
	if rig == null:
		rig = Node3D.new()
		rig.name = "ViewmodelLightingRig"
		_viewmodel_anchor.add_child(rig)
	_viewmodel_lighting_rig = rig

	var moon_key := rig.get_node_or_null("ViewmodelMoonKey") as OmniLight3D
	if moon_key == null:
		moon_key = OmniLight3D.new()
		moon_key.name = "ViewmodelMoonKey"
		rig.add_child(moon_key)
	moon_key.position = Vector3(-0.38, 0.42, 0.12)
	moon_key.light_color = Color(0.76, 0.84, 0.96, 1.0)
	moon_key.light_energy = 1.15
	moon_key.light_specular = 0.85
	moon_key.omni_range = 2.8
	moon_key.omni_attenuation = 1.0
	moon_key.shadow_enabled = false
	moon_key.light_volumetric_fog_energy = 0.0
	moon_key.light_cull_mask = VIEWMODEL_LAYER_MASK

	var street_rim := rig.get_node_or_null("ViewmodelStreetRim") as OmniLight3D
	if street_rim == null:
		street_rim = OmniLight3D.new()
		street_rim.name = "ViewmodelStreetRim"
		rig.add_child(street_rim)
	street_rim.position = Vector3(0.52, -0.14, -0.78)
	street_rim.light_color = Color(1.00, 0.78, 0.50, 1.0)
	street_rim.light_energy = 0.62
	street_rim.light_specular = 0.75
	street_rim.omni_range = 2.6
	street_rim.omni_attenuation = 1.0
	street_rim.shadow_enabled = false
	street_rim.light_volumetric_fog_energy = 0.0
	street_rim.light_cull_mask = VIEWMODEL_LAYER_MASK


func _unhandled_input(event: InputEvent) -> void:
	# Strictly First-Person on foot: NEVER handle vehicle_camera_toggle ([V]).
	if not current:
		return

	if event is InputEventMouseMotion:
		if not _is_mouse_look_active() or _is_modal_ui_open():
			return
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var sens: float = mouse_sensitivity * _settings_sens_mult()
		var dyaw: float = -motion.relative.x * sens
		var dpitch: float = -motion.relative.y * sens
		if _invert_y:
			dpitch = -dpitch
		apply_look_delta(dyaw, dpitch)
	elif event is InputEventMouseButton and auto_capture_mouse and not _is_headless:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not _is_modal_ui_open():
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				set_mouse_captured(true)
				_mouse_recapture_guard_until_msec = Time.get_ticks_msec() + RECAPTURE_FIRE_GUARD_MSEC
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func _is_mouse_look_active() -> bool:
	if _is_headless:
		return _mouse_captured_logical
	return Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED


func set_mouse_captured(captured: bool) -> void:
	_mouse_captured_logical = captured
	if not captured:
		_mouse_recapture_guard_until_msec = 0
	if _is_headless:
		return
	if captured and _is_modal_ui_open():
		return  # Never steal the cursor from an open menu; Settings restores the mode on close.
	Input.set_mouse_mode(
		Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE
	)


func is_mouse_captured() -> bool:
	return _is_mouse_look_active()


func is_recapture_click_guarded() -> bool:
	if _is_headless:
		return false
	return Time.get_ticks_msec() < _mouse_recapture_guard_until_msec


func apply_look_delta(delta_yaw_rad: float, delta_pitch_rad: float) -> void:
	if not is_finite(delta_yaw_rad) or not is_finite(delta_pitch_rad):
		return

	if _player_body != null:
		_player_body.rotation.y = wrapf(_player_body.rotation.y + delta_yaw_rad, -PI, PI)
	else:
		_fallback_yaw_rad = wrapf(_fallback_yaw_rad + delta_yaw_rad, -PI, PI)

	if _head_pivot != null and is_finite(_head_pivot.rotation.x) and absf(_head_pivot.rotation.x - _last_applied_head_pitch) > 1e-4:
		_pitch_rad = clampf(_head_pivot.rotation.x - _recoil_pitch, PITCH_MIN_RAD, PITCH_MAX_RAD)

	var rem_pitch_delta: float = delta_pitch_rad
	if rem_pitch_delta < 0.0 and (_recoil_target_pitch > 0.0 or _recoil_pitch > 0.0):
		var pull_down: float = -rem_pitch_delta
		if _recoil_target_pitch > 0.0:
			var bleed_target: float = minf(_recoil_target_pitch, pull_down)
			_recoil_target_pitch = maxf(0.0, _recoil_target_pitch - bleed_target)
		if _recoil_pitch > 0.0:
			var bleed_cur: float = minf(_recoil_pitch, pull_down)
			_recoil_pitch = maxf(0.0, _recoil_pitch - bleed_cur)
			rem_pitch_delta += bleed_cur

	_pitch_rad = clampf(_pitch_rad + rem_pitch_delta, PITCH_MIN_RAD, PITCH_MAX_RAD)

	if _weapon_rig == null and _viewmodel_anchor != null:
		_weapon_rig = _viewmodel_anchor.get_node_or_null("WeaponRig") as Node3D
	if _weapon_rig != null and _weapon_rig.has_method(&"apply_look_sway"):
		_weapon_rig.call(&"apply_look_sway", delta_yaw_rad, delta_pitch_rad)

	_apply_head_transform(false)


func set_look_angles(yaw_rad: float, pitch_rad: float) -> void:
	if is_finite(yaw_rad):
		var wrapped_yaw: float = wrapf(yaw_rad, -PI, PI)
		if _player_body != null:
			_player_body.rotation.y = wrapped_yaw
		else:
			_fallback_yaw_rad = wrapped_yaw
	if is_finite(pitch_rad):
		_pitch_rad = clampf(pitch_rad, PITCH_MIN_RAD, PITCH_MAX_RAD)
	_apply_head_transform(false)


func snap_head_height(target_y: float) -> void:
	if not is_finite(target_y):
		return
	if _head_pivot == null:
		_head_pivot = get_parent() as Node3D
	_current_head_y = target_y
	_lean_x = 0.0
	_lean_roll = 0.0
	_slide_roll = 0.0
	_bob_offset = Vector2.ZERO
	_land_dip = 0.0
	_land_dip_vel = 0.0
	_air_time = 0.0
	if _head_pivot != null:
		_head_pivot.position = Vector3(0.0, _current_head_y, 0.0)
	_apply_head_transform()
	_sync_viewmodel_viewport()


func get_pitch_rad() -> float:
	return _pitch_rad


func get_yaw_rad() -> float:
	if _player_body != null:
		return _player_body.rotation.y
	return _fallback_yaw_rad


func update_locomotion_feedback(
	delta: float,
	head_target_y: float,
	horizontal_speed: float,
	is_grounded: bool,
	is_sprinting: bool,
	is_crouching: bool,
	is_sliding: bool,
	slide_strafe_sign: float,
	lean_input: float
) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var safe_head_y: float = head_target_y if is_finite(head_target_y) else HEAD_HEIGHT_DEFAULT
	var safe_speed: float = maxf(0.0, horizontal_speed) if is_finite(horizontal_speed) else 0.0
	var safe_strafe: float = clampf(slide_strafe_sign, -1.0, 1.0) if is_finite(slide_strafe_sign) else 0.0
	var safe_lean: float = clampf(lean_input, -1.0, 1.0) if is_finite(lean_input) else 0.0

	# 1. Smooth eye height (1.68m standing <-> 0.95m crouch/slide)
	var height_alpha: float = 1.0 - exp(-14.0 * delta)
	_current_head_y = lerpf(_current_head_y, safe_head_y, height_alpha)

	# 2. Non-Q/E peek lean with Jolt wall-clipping guard
	var desired_lean_x: float = 0.0
	var desired_lean_roll: float = 0.0
	if not is_sliding and absf(safe_lean) > 0.01:
		var lean_sign: float = signf(safe_lean)
		var max_allowed: float = _compute_safe_lean_distance(lean_sign)
		desired_lean_x = lean_sign * minf(absf(safe_lean) * LEAN_MAX_OFFSET_M, max_allowed)
		var lean_ratio: float = desired_lean_x / LEAN_MAX_OFFSET_M if LEAN_MAX_OFFSET_M > 1e-4 else 0.0
		# Godot right-handed +Z CCW roll: leaning right (+X) tilts head clockwise (-Z).
		desired_lean_roll = -lean_ratio * LEAN_MAX_ROLL_RAD

	var lean_alpha: float = 1.0 - exp(-12.0 * delta)
	_lean_x = lerpf(_lean_x, desired_lean_x, lean_alpha)
	_lean_roll = lerpf(_lean_roll, desired_lean_roll, lean_alpha)

	# 3. Slide roll tilt
	var desired_slide_roll: float = 0.0
	if is_sliding:
		var tilt_dir: float = -safe_strafe if absf(safe_strafe) > 0.1 else -1.0
		desired_slide_roll = tilt_dir * SLIDE_ROLL_RAD
	_slide_roll = lerpf(_slide_roll, desired_slide_roll, lean_alpha)

	# 4. Headbob (disabled while sliding, airborne, or idle)
	var target_bob := Vector2.ZERO
	if is_grounded and not is_sliding and safe_speed >= 0.25:
		var bob_freq: float = 9.0
		var amp_y: float = 0.032
		var amp_x: float = 0.022
		if is_crouching:
			bob_freq = 6.5
			amp_y = 0.018
			amp_x = 0.012
		elif is_sprinting:
			bob_freq = 13.5
			amp_y = 0.055
			amp_x = 0.038
		var speed_scale: float = clampf(safe_speed / 6.2, 0.35, 1.35)
		_bob_phase = fmod(_bob_phase + delta * bob_freq, TAU * 64.0)
		target_bob.x = cos(_bob_phase * 0.5) * amp_x * speed_scale
		target_bob.y = sin(_bob_phase) * amp_y * speed_scale

	var bob_alpha: float = 1.0 - exp(-14.0 * delta)
	_bob_offset = _bob_offset.lerp(target_bob, bob_alpha)

	# 5. Dynamic FOV warp
	var speed_fov_bonus: float = 0.0
	if is_sliding:
		speed_fov_bonus = SLIDE_FOV_BONUS * clampf(safe_speed / 14.5, 0.35, 1.15)
	elif is_sprinting and safe_speed > 5.0:
		speed_fov_bonus = SPRINT_FOV_BONUS
	var target_fov: float = clampf(
		_base_fov + (_extra_fov_deg + speed_fov_bonus) * (_base_fov / BASE_FOV), FOV_MIN, FOV_MAX
	)
	fov = lerpf(fov, target_fov, 1.0 - exp(-10.0 * delta))

	# 6. Landing dip (spring), scaled by airtime and the reduce-camera-shake setting.
	if is_grounded:
		if not _was_grounded and _air_time >= LAND_DIP_MIN_AIR_SEC:
			_land_dip_vel -= minf(_air_time * LAND_DIP_PER_AIR_SEC, LAND_DIP_MAX_M) * 14.0 * _shake_scale
		_air_time = 0.0
	else:
		_air_time = minf(_air_time + delta, 5.0)
	_was_grounded = is_grounded
	_land_dip_vel += (-_land_dip * 220.0 - _land_dip_vel * 24.0) * delta
	_land_dip = clampf(_land_dip + _land_dip_vel * delta, -LAND_DIP_MAX_M, LAND_DIP_MAX_M * 0.5)
	if absf(_land_dip) < 1e-5 and absf(_land_dip_vel) < 1e-4:
		_land_dip = 0.0
		_land_dip_vel = 0.0

	_apply_head_transform()


func _compute_safe_lean_distance(lean_sign: float) -> float:
	if _player_body == null or not is_inside_tree():
		return LEAN_MAX_OFFSET_M
	var world_3d: World3D = get_world_3d()
	if world_3d == null:
		return LEAN_MAX_OFFSET_M
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space_state == null:
		return LEAN_MAX_OFFSET_M

	var head_center: Vector3 = _player_body.to_global(Vector3(0.0, _current_head_y, 0.0))
	var right_world: Vector3 = _player_body.global_transform.basis.x.normalized()
	var probe_dist: float = LEAN_MAX_OFFSET_M + LEAN_WALL_MARGIN_M
	var ray_end: Vector3 = head_center + right_world * (lean_sign * probe_dist)
	var exclude_rids: Array[RID] = [_player_body.get_rid()]
	var mask_bits: int = (
		PhysicsLayersScript.WORLD_STATIC
		| PhysicsLayersScript.VEHICLES
		| PhysicsLayersScript.DYNAMIC_PROPS
	)
	var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		head_center, ray_end, mask_bits, exclude_rids, false, true
	)
	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return LEAN_MAX_OFFSET_M
	var hit_pos: Vector3 = hit.get("position", ray_end)
	var hit_dist: float = head_center.distance_to(hit_pos)
	return clampf(hit_dist - LEAN_WALL_MARGIN_M, 0.0, LEAN_MAX_OFFSET_M)


func add_trauma(amount: float) -> void:
	if not is_finite(amount) or amount <= 0.0:
		return
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


func get_trauma() -> float:
	return _trauma


func add_recoil_kick(pitch_rad: float, yaw_rad: float) -> void:
	if is_finite(pitch_rad):
		_recoil_target_pitch = clampf(
			_recoil_target_pitch + pitch_rad, 0.0, RECOIL_MAX_PITCH_RAD
		)
	if is_finite(yaw_rad):
		_recoil_target_yaw = clampf(
			_recoil_target_yaw + yaw_rad, -RECOIL_MAX_YAW_RAD, RECOIL_MAX_YAW_RAD
		)


func set_fov_modifier(extra_deg: float) -> void:
	if not is_finite(extra_deg):
		return
	_extra_fov_deg = clampf(extra_deg, -25.0, 20.0)


func set_viewmodels_visible(visible_flag: bool) -> void:
	_viewmodels_visible = visible_flag
	if _viewmodel_anchor != null:
		_viewmodel_anchor.visible = visible_flag
	_sync_viewmodel_viewport()


func are_viewmodels_visible() -> bool:
	return _viewmodels_visible


func refresh_viewmodel_layers() -> void:
	if _viewmodel_anchor != null:
		register_viewmodel_subtree(_viewmodel_anchor)


func register_viewmodel_subtree(node: Node) -> void:
	if node == null:
		return
	_apply_viewmodel_node_flags(node)
	var cb := Callable(self, &"_on_viewmodel_child_entered")
	if not node.child_entered_tree.is_connected(cb):
		node.child_entered_tree.connect(cb)
	for child: Node in node.get_children():
		register_viewmodel_subtree(child)


func _on_viewmodel_child_entered(child: Node) -> void:
	register_viewmodel_subtree(child)


func _apply_viewmodel_node_flags(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = VIEWMODEL_LAYER_MASK
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if node is Light3D and String(node.name) != "MuzzleFlashLight":
		var light_3d: Light3D = node as Light3D
		light_3d.light_cull_mask = VIEWMODEL_LAYER_MASK
		light_3d.light_volumetric_fog_energy = 0.0


func get_aim_origin() -> Vector3:
	return global_position


func get_aim_basis() -> Basis:
	if is_inside_tree():
		var ext_cam_rot: bool = (
			rotation.is_finite()
			and (
				absf(rotation.x - _last_applied_cam_rot.x) > 1e-4
				or absf(rotation.y - _last_applied_cam_rot.y) > 1e-4
				or absf(rotation.z - _last_applied_cam_rot.z) > 1e-4
			)
		)
		if ext_cam_rot:
			_apply_head_transform(true)
		if _head_pivot != null and is_instance_valid(_head_pivot) and _head_pivot.is_inside_tree():
			var head_basis: Basis = _head_pivot.global_transform.basis.orthonormalized()
			if head_basis.z.is_finite() and head_basis.z.length_squared() > 1e-6:
				# Yaw + pitch + recoil without camera trauma _shake_rot or _lean_roll tilt.
				var fwd: Vector3 = (-head_basis.z).normalized()
				var up_ref: Vector3 = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.995 else head_basis.y.normalized()
				var right_axis: Vector3 = fwd.cross(up_ref).normalized()
				var up_axis: Vector3 = right_axis.cross(fwd).normalized()
				return Basis(right_axis, up_axis, -fwd).orthonormalized()
		return global_transform.basis.orthonormalized()
	var pitch_total: float = clampf(_pitch_rad + _recoil_pitch, PITCH_MIN_RAD, PITCH_MAX_RAD)
	var yaw_total: float = get_yaw_rad() + _recoil_yaw
	return Basis.from_euler(Vector3(pitch_total, yaw_total, 0.0), EULER_ORDER_YXZ)


func get_aim_direction() -> Vector3:
	var aim_b: Basis = get_aim_basis()
	var dir: Vector3 = -aim_b.z
	if dir.is_finite() and dir.length_squared() > 1e-6:
		return dir.normalized()
	return Vector3.FORWARD


func get_viewmodel_camera() -> Camera3D:
	return _viewmodel_camera


func get_viewmodel_viewport() -> SubViewport:
	return _viewmodel_viewport


func get_viewmodel_container() -> SubViewportContainer:
	return _viewmodel_container


func get_viewmodel_canvas_layer() -> CanvasLayer:
	return _viewmodel_canvas_layer


func get_viewmodel_anchor() -> Node3D:
	return _viewmodel_anchor


func get_current_head_height() -> float:
	return _current_head_y


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		_sync_viewmodel_viewport()
		return

	# 1. Trauma decay & deterministic multi-harmonic camera shake
	if _trauma > 0.0:
		_trauma = maxf(0.0, _trauma - TRAUMA_DECAY_PER_SEC * delta)
		_shake_clock = fmod(_shake_clock + delta, 1024.0)
		var shake_mag: float = _trauma * _trauma * _shake_scale
		var t: float = _shake_clock
		_shake_rot = Vector3(
			(sin(t * 37.0) * 0.65 + cos(t * 71.0) * 0.35) * SHAKE_MAX_PITCH_RAD * shake_mag,
			(cos(t * 43.0) * 0.60 + sin(t * 83.0) * 0.40) * SHAKE_MAX_YAW_RAD * shake_mag,
			(sin(t * 29.0) * 0.55 + cos(t * 61.0) * 0.45) * SHAKE_MAX_ROLL_RAD * shake_mag
		)
		_shake_offset = Vector2(
			cos(t * 53.0) * SHAKE_MAX_OFFSET_M * shake_mag,
			sin(t * 67.0) * SHAKE_MAX_OFFSET_M * shake_mag
		)
	else:
		_shake_rot = Vector3.ZERO
		_shake_offset = Vector2.ZERO

	# 2. Spring-damped weapon recoil kick & recovery
	var snap_alpha: float = 1.0 - exp(-RECOIL_SNAP_RATE * delta)
	var rec_alpha: float = 1.0 - exp(-RECOIL_RECOVERY_RATE * delta)
	_recoil_pitch = lerpf(_recoil_pitch, _recoil_target_pitch, snap_alpha)
	_recoil_yaw = lerpf(_recoil_yaw, _recoil_target_yaw, snap_alpha)
	_recoil_target_pitch = lerpf(_recoil_target_pitch, 0.0, rec_alpha)
	_recoil_target_yaw = lerpf(_recoil_target_yaw, 0.0, rec_alpha)
	if absf(_recoil_pitch) < 1e-5 and absf(_recoil_target_pitch) < 1e-5:
		_recoil_pitch = 0.0
		_recoil_target_pitch = 0.0
	if absf(_recoil_yaw) < 1e-5 and absf(_recoil_target_yaw) < 1e-5:
		_recoil_yaw = 0.0
		_recoil_target_yaw = 0.0

	_apply_head_transform()
	_sync_viewmodel_viewport()


func _apply_head_transform(adopt_external_pitch: bool = true) -> void:
	if adopt_external_pitch:
		var ext_cam_rot: bool = (
			rotation.is_finite()
			and (
				absf(rotation.x - _last_applied_cam_rot.x) > 1e-4
				or absf(rotation.y - _last_applied_cam_rot.y) > 1e-4
				or absf(rotation.z - _last_applied_cam_rot.z) > 1e-4
			)
		)
		if ext_cam_rot:
			if is_inside_tree():
				var world_fwd: Vector3 = (-global_basis.z).normalized()
				if world_fwd.is_finite() and world_fwd.length_squared() > 0.5:
					var ref_fwd: Vector3 = world_fwd
					if _player_body != null:
						var body_parent: Node3D = _player_body.get_parent() as Node3D
						if (
							body_parent != null
							and body_parent.is_inside_tree()
							and absf(body_parent.global_basis.determinant()) > 1e-6
						):
							ref_fwd = (body_parent.global_basis.orthonormalized().inverse() * world_fwd).normalized()
					if ref_fwd.is_finite() and ref_fwd.length_squared() > 0.5:
						if (ref_fwd.x * ref_fwd.x + ref_fwd.z * ref_fwd.z) > 1e-8:
							var target_yaw: float = wrapf(atan2(-ref_fwd.x, -ref_fwd.z), -PI, PI)
							if _player_body != null:
								_player_body.rotation.y = target_yaw
							else:
								_fallback_yaw_rad = target_yaw
						_pitch_rad = clampf(
							asin(clampf(ref_fwd.y, -1.0, 1.0)), PITCH_MIN_RAD, PITCH_MAX_RAD
						)
						_recoil_pitch = 0.0
						_recoil_yaw = 0.0
						_recoil_target_pitch = 0.0
						_recoil_target_yaw = 0.0
			else:
				if is_finite(rotation.x):
					_pitch_rad = clampf(
						_pitch_rad + (rotation.x - _last_applied_cam_rot.x),
						PITCH_MIN_RAD,
						PITCH_MAX_RAD
					)
				if _player_body != null and is_finite(rotation.y):
					_player_body.rotation.y = wrapf(
						_player_body.rotation.y + (rotation.y - _last_applied_cam_rot.y), -PI, PI
					)
		elif (
			_head_pivot != null
			and is_finite(_head_pivot.rotation.x)
			and absf(_head_pivot.rotation.x - _last_applied_head_pitch) > 1e-4
		):
			_pitch_rad = clampf(_head_pivot.rotation.x - _recoil_pitch, PITCH_MIN_RAD, PITCH_MAX_RAD)
	if _head_pivot != null:
		_head_pivot.position = Vector3(_lean_x, _current_head_y, 0.0)
		var clamped_pitch: float = clampf(
			_pitch_rad + _recoil_pitch, PITCH_MIN_RAD, PITCH_MAX_RAD
		)
		_head_pivot.rotation = Vector3(clamped_pitch, _recoil_yaw, _lean_roll)
		_last_applied_head_pitch = clamped_pitch
	position = Vector3(_bob_offset.x + _shake_offset.x, _bob_offset.y + _shake_offset.y + _land_dip, 0.0)
	rotation = Vector3(_shake_rot.x, _shake_rot.y, _shake_rot.z + _slide_roll)
	_last_applied_cam_rot = rotation


func _sync_viewmodel_viewport() -> void:
	var show_vm: bool = current and _viewmodels_visible
	var active_state: int = 1 if show_vm else 0
	if active_state != _last_viewmodel_active:
		_last_viewmodel_active = active_state
		if _viewmodel_canvas_layer != null and is_instance_valid(_viewmodel_canvas_layer):
			_viewmodel_canvas_layer.visible = show_vm
		if _viewmodel_container != null and is_instance_valid(_viewmodel_container):
			_viewmodel_container.visible = show_vm
		if _viewmodel_viewport != null and is_instance_valid(_viewmodel_viewport):
			_viewmodel_viewport.render_target_update_mode = (
				SubViewport.UPDATE_ALWAYS if show_vm else SubViewport.UPDATE_DISABLED
			)
		if _viewmodel_lighting_rig != null and is_instance_valid(_viewmodel_lighting_rig):
			_viewmodel_lighting_rig.visible = show_vm
	if show_vm and _viewmodel_camera != null and is_instance_valid(_viewmodel_camera) and is_inside_tree():
		_viewmodel_camera.global_transform = global_transform
		_viewmodel_camera.fov = clampf(
			VIEWMODEL_BASE_FOV + (fov - _base_fov) * 0.25, 56.0, 78.0
		)
