class_name PlayerController
extends CharacterBody3D
## Strictly First-Person Character Controller for Protocol: Boilermaker.
## 120 Hz Jolt Physics locomotion (walk, sprint, crouch, sprint-to-slide, jump w/ coyote+buffer,
## ledge mantle, non-Q/E peek lean), [E] interact ray, [K] Professor Witt advisor consult,
## [F] exclusive vehicle enter/exit contract, and universal apply_damage/apply_emp/apply_cryo.
## Zero third-person on-foot mode; zero parse-time dependencies on parallel M2/M3 tracks.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const InputBootstrapScript = preload("res://core/InputBootstrap.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")
const GameStateScript = preload("res://autoload/GameState.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const GRAVITY: float = 22.0
const WALK_SPEED: float = 6.2
const SPRINT_SPEED: float = 10.4
const CROUCH_SPEED: float = 3.6
const SLIDE_INITIAL_SPEED: float = 14.5
const SLIDE_MIN_SPEED: float = 4.2
const SLIDE_DURATION_MAX: float = 0.85
const SLIDE_COOLDOWN_SEC: float = 0.45
const SLIDE_FRICTION: float = 9.5

const GROUND_ACCEL: float = 54.0
const GROUND_DECEL: float = 46.0
const AIR_ACCEL: float = 16.0

const JUMP_VELOCITY: float = 7.8
const COYOTE_TIME_SEC: float = 0.13
const JUMP_BUFFER_SEC: float = 0.14

const HEAD_HEIGHT_STANDING: float = 1.68
const HEAD_HEIGHT_CROUCH: float = 0.95
const CAPSULE_RADIUS: float = 0.38
const CAPSULE_HEIGHT_STANDING: float = 1.80
const CAPSULE_HEIGHT_CROUCH: float = 1.08

const MANTLE_DURATION_SEC: float = 0.28
const MANTLE_MIN_HEIGHT: float = 0.55
const MANTLE_MAX_HEIGHT: float = 2.15
const MANTLE_COOLDOWN_SEC: float = 0.35

const VEHICLE_ENTER_RADIUS: float = 4.5
const BOILERMAKER_ENTER_RADIUS: float = 6.0
const VEHICLE_TOGGLE_COOLDOWN_SEC: float = 0.22
const MAX_SAFE_SPEED: float = 60.0

const CARRY_HOLD_DISTANCE: float = 1.65
const CARRY_WALL_MARGIN: float = 0.42
const CARRY_MIN_HOLD_DISTANCE: float = 0.78
const CARRY_WALL_NORMAL_OFFSET: float = 0.12
const CARRY_SNAG_DROP_DISTANCE: float = 3.2
const CARRY_LIN_KP: float = 22.0
const CARRY_MAX_LIN_SPEED: float = 24.0
const CARRY_YAW_KP: float = 16.0
const CARRY_ANG_DAMP_FACTOR: float = 0.35
const CARRY_MAX_ANG_SPEED: float = 18.0
const CARRY_PUNT_SPEED: float = 9.5
const CARRY_MAX_PUNT_SPEED: float = 24.0
const CARRY_PROMPT_KEY: String = "[LMB]"
const CARRY_PROMPT_LABEL: String = "Toss Cube · [E / RMB] Drop"

var _collision_shape: CollisionShape3D = null
var _ceiling_check: ShapeCast3D = null
var _wall_ray: RayCast3D = null
var _ledge_top_ray: RayCast3D = null
var _head_pivot: Node3D = null
var _fp_camera: Camera3D = null
var _interact_ray: RayCast3D = null
var _weapon_rig: Node3D = null
var _cyberdeck: Node3D = null

var _standing_capsule: CapsuleShape3D = null
var _crouch_capsule: CapsuleShape3D = null
var _mantle_clearance_shape: CylinderShape3D = null

# Locomotion state
var _is_crouching: bool = false
var _is_sprinting: bool = false
var _is_sliding: bool = false
var _slide_timer: float = 0.0
var _slide_cooldown: float = 0.0
var _slide_dir: Vector3 = Vector3.FORWARD
var _prev_crouch_held: bool = false
var _jolt_spawn_pending: bool = false

var _coyote_timer: float = 0.0
var _jump_buffer: float = 0.0
var _last_ground_y: float = 0.0

var _is_mantling: bool = false
var _mantle_elapsed: float = 0.0
var _mantle_cooldown: float = 0.0
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_target: Vector3 = Vector3.ZERO

# Status effects & fallback vitals
var _emp_timer: float = 0.0
var _cryo_stacks: float = 0.0
var _cryo_decay_delay: float = 0.0
var _local_hp: float = 100.0
var _local_max_hp: float = 100.0
var _local_armor: float = 50.0
var _local_max_armor: float = 100.0

# Vehicle & interaction state
var _in_vehicle_seat: bool = false
var _active_vehicle: Node3D = null
var _vehicle_toggle_cooldown: float = 0.0
var _hovered_interactable: Node = null
var _pending_breach_terminal: WeakRef = null
var _pending_breach_tier: int = 1
var _breach_modal_ref: WeakRef = null
var _prompt_visible: bool = false
var _prompt_key: String = ""
var _prompt_label: String = ""

# Tactile prop carry state (120 Hz Jolt Velocity-PD spring)
var _is_exiting_tree: bool = false
var _is_carrying_prop: bool = false
var _carried_prop: RigidBody3D = null
var _carried_prev_gravity_scale: float = 1.0
var _carried_prev_linear_damp: float = 0.0
var _carried_prev_angular_damp: float = 0.0
var _carry_pickup_frame: int = -1
var _carry_drop_frame: int = -1

# Programmatic locomotion test override
var _override_active: bool = false
var _override_move_vec: Vector2 = Vector2.ZERO
var _override_sprint: bool = false
var _override_crouch: bool = false
var _prev_override_crouch: bool = false
var _override_jump_queued: bool = false
var _override_jump_held: bool = false
var _override_lean: float = 0.0


func _ready() -> void:
	_is_exiting_tree = false
	add_to_group(&"player")
	InputBootstrapScript.ensure_actions()
	PhysicsLayersScript.configure_player(self)

	# Prevent Jolt CharacterBody3D from inheriting velocity off dynamic/kinematic entities
	# and guard initial spawn repositioning against synthetic kinematic-sweep impulses.
	platform_floor_layers = PhysicsLayersScript.WORLD_STATIC
	platform_wall_layers = 0
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	var spawn_rid: RID = get_rid()
	if spawn_rid.is_valid():
		PhysicsServer3D.body_set_mode(spawn_rid, PhysicsServer3D.BODY_MODE_STATIC)
		_jolt_spawn_pending = true
		call_deferred(&"_finalize_jolt_spawn_transform")

	_collision_shape = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_ceiling_check = get_node_or_null("CeilingCheck") as ShapeCast3D
	_wall_ray = get_node_or_null("MantleCheck/WallRay") as RayCast3D
	_ledge_top_ray = get_node_or_null("MantleCheck/LedgeTopRay") as RayCast3D
	_head_pivot = get_node_or_null("HeadPivot") as Node3D
	_fp_camera = get_node_or_null("HeadPivot/FirstPersonCamera3D") as Camera3D
	_interact_ray = get_node_or_null("HeadPivot/FirstPersonCamera3D/InteractRay") as RayCast3D
	_weapon_rig = get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/WeaponRig") as Node3D
	_cyberdeck = get_node_or_null("HeadPivot/FirstPersonCamera3D/ViewmodelAnchor/CyberDeckAbility") as Node3D

	_configure_capsules_and_probes()
	_wire_siblings()
	_last_ground_y = global_position.y

	var gs: GameStateScript = _game_state()
	if gs != null:
		_local_hp = gs.hp
		_local_max_hp = gs.max_hp
		_local_armor = gs.armor
		_local_max_armor = gs.max_armor


func _exit_tree() -> void:
	_is_exiting_tree = true
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	if _in_vehicle_seat:
		var veh: Node3D = _active_vehicle
		_in_vehicle_seat = false
		_active_vehicle = null
		if is_instance_valid(veh) and veh.has_method(&"exit_driver"):
			veh.call(&"exit_driver", false)
		var gs: GameStateScript = _game_state()
		if gs != null:
			if gs.vehicle_third_person_camera:
				gs.set_vehicle_third_person(false)
			if gs.is_in_vehicle:
				gs.set_vehicle_state(false, &"")
	_pending_breach_terminal = null
	_pending_breach_tier = 1
	_disconnect_breach_modal()
	var bus: EventBusScript = _event_bus()
	if bus != null and bus.has_signal(&"minigame_completed"):
		var cb := Callable(self, &"_on_breach_minigame_completed")
		if bus.is_connected(&"minigame_completed", cb):
			bus.disconnect(&"minigame_completed", cb)


func _unhandled_input(event: InputEvent) -> void:
	if event == null or _in_vehicle_seat or not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and (key_ev.physical_keycode == KEY_H or key_ev.keycode == KEY_H):
			if try_launch_breach_minigame():
				var vp: Viewport = get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func _finalize_jolt_spawn_transform() -> void:
	if not _jolt_spawn_pending:
		return
	_jolt_spawn_pending = false
	if not is_inside_tree() or _in_vehicle_seat:
		return
	force_update_transform()
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
	reset_physics_interpolation()
	_last_ground_y = global_position.y


func _teleport_jolt_kinematic(target_pos: Vector3, target_yaw: float) -> void:
	_jolt_spawn_pending = false
	var safe_pos: Vector3 = target_pos if target_pos.is_finite() else SchemasScript.POS_BHEE_SPAWN
	var safe_yaw: float = wrapf(target_yaw, -PI, PI) if is_finite(target_yaw) else 0.0
	if not is_inside_tree():
		position = safe_pos
		rotation.y = safe_yaw
		return
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_STATIC)
	global_position = safe_pos
	rotation.y = safe_yaw
	force_update_transform()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
	reset_physics_interpolation()


func _configure_capsules_and_probes() -> void:
	if _collision_shape != null and _collision_shape.shape is CapsuleShape3D:
		_standing_capsule = _collision_shape.shape as CapsuleShape3D
	else:
		_standing_capsule = CapsuleShape3D.new()
		_standing_capsule.radius = CAPSULE_RADIUS
		_standing_capsule.height = CAPSULE_HEIGHT_STANDING
		if _collision_shape != null:
			_collision_shape.shape = _standing_capsule

	_crouch_capsule = CapsuleShape3D.new()
	_crouch_capsule.radius = CAPSULE_RADIUS
	_crouch_capsule.height = CAPSULE_HEIGHT_CROUCH

	_mantle_clearance_shape = CylinderShape3D.new()
	_mantle_clearance_shape.radius = 0.34
	_mantle_clearance_shape.height = 1.65

	if _interact_ray != null:
		PhysicsLayersScript.configure_raycast(
			_interact_ray,
			PhysicsLayersScript.INTERACT_HACK | PhysicsLayersScript.WORLD_STATIC,
			true,
			true
		)
		_interact_ray.add_exception(self)

	if _ceiling_check != null:
		_ceiling_check.collision_mask = (
			PhysicsLayersScript.WORLD_STATIC
			| PhysicsLayersScript.VEHICLES
			| PhysicsLayersScript.DYNAMIC_PROPS
		)
		_ceiling_check.enabled = false
		_ceiling_check.add_exception(self)

	if _wall_ray != null:
		PhysicsLayersScript.configure_raycast(_wall_ray, PhysicsLayersScript.WORLD_STATIC, false, true)
		_wall_ray.enabled = false
		_wall_ray.add_exception(self)

	if _ledge_top_ray != null:
		PhysicsLayersScript.configure_raycast(_ledge_top_ray, PhysicsLayersScript.WORLD_STATIC, false, true)
		_ledge_top_ray.enabled = false
		_ledge_top_ray.add_exception(self)


func _wire_siblings() -> void:
	if _cyberdeck != null and _cyberdeck.has_method(&"setup"):
		_cyberdeck.call(&"setup", self, _fp_camera)
	if _weapon_rig != null and _weapon_rig.has_method(&"setup"):
		_weapon_rig.call(&"setup", self, _fp_camera, _cyberdeck)
	if _fp_camera != null and _fp_camera.has_method(&"refresh_viewmodel_layers"):
		_fp_camera.call(&"refresh_viewmodel_layers")
		_fp_camera.call_deferred(&"refresh_viewmodel_layers")


func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState") as GameStateScript


func _play_sfx_2d(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null("/root/AudioSynthesizer")
	if audio != null and audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)


# ==============================================================================
# 120 Hz Jolt Physics Loop
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if _jolt_spawn_pending:
		_finalize_jolt_spawn_transform()

	# 1. Timers & status decay
	if _slide_cooldown > 0.0:
		_slide_cooldown = maxf(0.0, _slide_cooldown - delta)
	if _mantle_cooldown > 0.0:
		_mantle_cooldown = maxf(0.0, _mantle_cooldown - delta)
	if _vehicle_toggle_cooldown > 0.0:
		_vehicle_toggle_cooldown = maxf(0.0, _vehicle_toggle_cooldown - delta)
	if _emp_timer > 0.0:
		_emp_timer = maxf(0.0, _emp_timer - delta)
	if _cryo_decay_delay > 0.0:
		_cryo_decay_delay = maxf(0.0, _cryo_decay_delay - delta)
	elif _cryo_stacks > 0.0:
		_cryo_stacks = maxf(0.0, _cryo_stacks - 0.55 * delta)

	# 2. Global hotkeys active both on-foot and in-vehicle
	# Strictly FP on foot: NEVER handle vehicle_camera_toggle ([V]) here!
	if Input.is_action_just_pressed(&"advisor_consult"):
		consult_advisor()
	if _vehicle_toggle_cooldown <= 0.0 and Input.is_action_just_pressed(&"vehicle_enter_exit"):
		try_enter_or_exit_vehicle()

	# 3. Seated vehicle branch (gated on explicit _in_vehicle_seat because in Godot 4.6
	#    `<Freed Object> != null` evaluates false when a vehicle is freed mid-ride!)
	if _in_vehicle_seat:
		if not is_instance_valid(_active_vehicle) or not _active_vehicle.is_inside_tree():
			var safe_exit: Vector3 = (global_position + Vector3.UP * 1.2) if global_position.is_finite() else SchemasScript.POS_BHEE_SPAWN
			_restore_on_foot_state(safe_exit)
			return
		var veh_pos: Vector3 = _active_vehicle.global_position
		if veh_pos.is_finite():
			global_position = veh_pos
		var veh_yaw: float = _compute_vehicle_forward_yaw(_active_vehicle)
		if is_finite(veh_yaw):
			rotation.y = veh_yaw
		velocity = Vector3.ZERO
		_sync_game_state_transform()
		return

	# 4. Ledge mantle branch
	if _is_mantling:
		_step_mantle(delta)
		return

	# 5. Gather movement & posture inputs (live InputMap or programmatic test override)
	var move_input: Vector2
	var sprint_held: bool
	var crouch_held: bool
	var crouch_just_pressed: bool
	var jump_just_pressed: bool
	var jump_held: bool
	var lean_input: float

	if _override_active:
		move_input = _override_move_vec
		sprint_held = _override_sprint
		crouch_held = _override_crouch
		crouch_just_pressed = _override_crouch and not _prev_override_crouch
		_prev_override_crouch = _override_crouch
		jump_just_pressed = _override_jump_queued
		jump_held = _override_jump_held or _override_jump_queued
		_override_jump_queued = false
		lean_input = _override_lean
	else:
		move_input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		sprint_held = Input.is_action_pressed(&"sprint")
		crouch_held = Input.is_action_pressed(&"crouch")
		crouch_just_pressed = Input.is_action_just_pressed(&"crouch") or (crouch_held and not _prev_crouch_held)
		_prev_crouch_held = crouch_held
		jump_just_pressed = Input.is_action_just_pressed(&"jump")
		jump_held = Input.is_action_pressed(&"jump")
		lean_input = Input.get_axis(&"lean_left", &"lean_right")

	if is_on_floor():
		_coyote_timer = COYOTE_TIME_SEC
		_last_ground_y = global_position.y
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		if global_position.y < _last_ground_y:
			_last_ground_y = global_position.y

	if jump_just_pressed:
		_jump_buffer = JUMP_BUFFER_SEC
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	# Compute world XZ wish direction from player facing basis
	var raw_wish: Vector3 = global_transform.basis.x * move_input.x + global_transform.basis.z * move_input.y
	raw_wish.y = 0.0
	var wish_dir: Vector3 = raw_wish.normalized() if raw_wish.length_squared() > 1e-6 else Vector3.ZERO

	# Status speed modifiers
	var cryo_mult: float = lerpf(1.0, 0.55, clampf(_cryo_stacks * 0.5, 0.0, 1.0))
	var emp_mult: float = 0.80 if _emp_timer > 0.0 else 1.0
	var speed_mult: float = cryo_mult * emp_mult

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var horiz_speed: float = horiz_vel.length()

	# Crouch & sprint-to-slide state machine
	if (
		is_on_floor()
		and crouch_just_pressed
		and not _is_sliding
		and _slide_cooldown <= 0.0
		and sprint_held
		and horiz_speed >= WALK_SPEED * 0.50
		and _cryo_stacks < 1.5
	):
		_is_sliding = true
		_is_sprinting = false
		_slide_timer = 0.0
		_set_crouch_collider(true)
		_slide_dir = horiz_vel.normalized()
		var launch_speed: float = maxf(horiz_speed + 3.0, SLIDE_INITIAL_SPEED) * speed_mult
		horiz_vel = _slide_dir * launch_speed
		_play_sfx_2d(&"sfx_player_slide")
	elif _is_sliding:
		_slide_timer += delta
		# Gentle lateral steer during slide
		if wish_dir != Vector3.ZERO:
			var steer: Vector3 = (wish_dir - _slide_dir * wish_dir.dot(_slide_dir))
			_slide_dir = (_slide_dir + steer * 1.6 * delta).normalized()
		var friction: float = SLIDE_FRICTION
		if is_on_floor():
			var floor_n: Vector3 = get_floor_normal()
			if floor_n.dot(_slide_dir) > 0.05:
				friction *= 0.55  # Downslope slide boost
		var new_slide_speed: float = maxf(0.0, horiz_vel.length() - friction * delta)
		horiz_vel = _slide_dir * new_slide_speed
		horiz_speed = new_slide_speed

		var end_slide: bool = (
			not is_on_floor()
			or _slide_timer >= SLIDE_DURATION_MAX
			or horiz_speed <= SLIDE_MIN_SPEED
			or (not crouch_held and _slide_timer > 0.25)
		)
		if end_slide:
			_is_sliding = false
			_slide_cooldown = SLIDE_COOLDOWN_SEC
			if not crouch_held and _can_stand_up():
				_set_crouch_collider(false)
			else:
				_set_crouch_collider(true)
	else:
		if crouch_held:
			_set_crouch_collider(true)
		elif _is_crouching and _can_stand_up():
			_set_crouch_collider(false)

	# Jump & ledge mantle
	if _jump_buffer > 0.0 and _coyote_timer > 0.0:
		velocity.y = JUMP_VELOCITY
		_coyote_timer = 0.0
		_jump_buffer = 0.0
		if _is_sliding:
			_is_sliding = false
			_slide_cooldown = SLIDE_COOLDOWN_SEC
			if _can_stand_up():
				_set_crouch_collider(false)
		_play_sfx_2d(&"sfx_player_jump")
	elif not is_on_floor() and (jump_held or _jump_buffer > 0.0) and _mantle_cooldown <= 0.0 and velocity.y > -8.0:
		if _try_start_mantle():
			if _is_carrying_prop or is_instance_valid(_carried_prop):
				_handle_carry_inputs_and_step(delta)
			return

	# Horizontal acceleration & gravity
	if not _is_sliding:
		var wants_sprint: bool = (
			sprint_held
			and not _is_crouching
			and move_input.y < -0.1
			and _cryo_stacks < 1.5
		)
		_is_sprinting = wants_sprint
		var base_target_speed: float = (
			CROUCH_SPEED if _is_crouching else (SPRINT_SPEED if wants_sprint else WALK_SPEED)
		)
		var target_speed: float = base_target_speed * speed_mult
		if is_on_floor():
			var accel: float = GROUND_ACCEL if wish_dir != Vector3.ZERO else GROUND_DECEL
			horiz_vel = horiz_vel.move_toward(wish_dir * target_speed, accel * delta)
		else:
			if wish_dir != Vector3.ZERO:
				var air_cap: float = maxf(target_speed, minf(horiz_vel.length(), maxf(SPRINT_SPEED, SLIDE_INITIAL_SPEED)))
				horiz_vel = horiz_vel.move_toward(wish_dir * air_cap, AIR_ACCEL * delta)

	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	# NaN / Inf & speed safety clamp
	if not velocity.is_finite():
		velocity = Vector3.ZERO
	elif velocity.length() > MAX_SAFE_SPEED:
		velocity = velocity.normalized() * MAX_SAFE_SPEED

	move_and_slide()

	if is_on_floor():
		_last_ground_y = global_position.y

	if not global_position.is_finite():
		global_position = SchemasScript.POS_BHEE_SPAWN
		velocity = Vector3.ZERO

	# 6. Camera & WeaponRig locomotion feedback + GameState transform sync
	var post_horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var target_head_y: float = HEAD_HEIGHT_CROUCH if (_is_crouching or _is_sliding) else HEAD_HEIGHT_STANDING
	if _fp_camera != null and _fp_camera.has_method(&"update_locomotion_feedback"):
		_fp_camera.call(
			&"update_locomotion_feedback",
			delta,
			target_head_y,
			post_horiz_speed,
			is_on_floor(),
			_is_sprinting,
			_is_crouching,
			_is_sliding,
			move_input.x,
			lean_input
		)
	if _weapon_rig != null and _weapon_rig.has_method(&"update_locomotion_state"):
		_weapon_rig.call(
			&"update_locomotion_state",
			clampf(post_horiz_speed / SPRINT_SPEED, 0.0, 1.4),
			is_on_floor(),
			_is_sliding
		)

	_sync_game_state_transform()

	# 7. Tactile prop carry Velocity-PD spring, interact hover ray & [E] trigger
	_handle_carry_inputs_and_step(delta)
	if _pending_breach_terminal != null:
		var pending_obj: Object = _pending_breach_terminal.get_ref()
		if pending_obj == null or not is_instance_valid(pending_obj) or not (pending_obj is Node3D):
			_pending_breach_terminal = null
			_pending_breach_tier = 1
			_disconnect_breach_modal()
		elif (pending_obj as Node3D).is_inside_tree() and global_position.distance_to((pending_obj as Node3D).global_position) > 6.5:
			_pending_breach_terminal = null
			_pending_breach_tier = 1
			_disconnect_breach_modal()
	_update_interact_hover()
	if (
		not is_carrying_prop()
		and Input.is_action_just_pressed(&"interact")
		and Engine.get_physics_frames() != _carry_drop_frame
	):
		try_interact()


func _set_crouch_collider(crouched: bool) -> void:
	if _is_crouching == crouched:
		return
	_is_crouching = crouched
	if _collision_shape == null:
		return
	if _is_crouching:
		_collision_shape.shape = _crouch_capsule
		_collision_shape.position.y = CAPSULE_HEIGHT_CROUCH * 0.5
	else:
		_collision_shape.shape = _standing_capsule
		_collision_shape.position.y = CAPSULE_HEIGHT_STANDING * 0.5


func _can_stand_up() -> bool:
	if _ceiling_check == null or not is_inside_tree():
		return true
	_ceiling_check.force_update_transform()
	_ceiling_check.force_shapecast_update()
	return not _ceiling_check.is_colliding()


func _try_start_mantle() -> bool:
	if _wall_ray == null or not is_inside_tree():
		return false
	if _is_crouching and not _can_stand_up():
		return false

	_wall_ray.force_raycast_update()
	if not _wall_ray.is_colliding():
		return false

	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return false
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	var exclude_rids: Array[RID] = [get_rid()]
	if _is_carrying_prop and is_instance_valid(_carried_prop) and _carried_prop != null:
		var carried_rid: RID = _carried_prop.get_rid()
		if carried_rid.is_valid():
			exclude_rids.append(carried_rid)
	var clearance_mask: int = (
		PhysicsLayersScript.WORLD_STATIC
		| PhysicsLayersScript.VEHICLES
		| PhysicsLayersScript.DYNAMIC_PROPS
	)

	# 1. Cast overhead ceiling ray from strictly capsule-interior origin directly above player;
	#    cap downward ledge-top probe below any overhead slab AND (_last_ground_y + MANTLE_MAX_HEIGHT + 0.15).
	var probe_origin_y: float = 0.54 if _is_crouching else 0.85
	var head_origin: Vector3 = global_position + Vector3.UP * probe_origin_y
	var ceil_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		head_origin,
		global_position + Vector3.UP * (MANTLE_MAX_HEIGHT + 0.40),
		clearance_mask,
		exclude_rids,
		false,
		true
	)
	ceil_q.hit_from_inside = true
	var max_probe_y: float = minf(
		global_position.y + 2.25,
		_last_ground_y + MANTLE_MAX_HEIGHT + 0.15
	)
	var ceil_hit: Dictionary = space_state.intersect_ray(ceil_q)
	if not ceil_hit.is_empty():
		if (ceil_hit.get("normal", Vector3.ZERO) as Vector3) == Vector3.ZERO:
			return false
		var ceil_pos: Vector3 = ceil_hit.get("position", Vector3.ZERO)
		max_probe_y = minf(max_probe_y, ceil_pos.y - 0.05)
	if max_probe_y <= global_position.y + 0.55:
		return false

	# 2. Downward ledge-top probe at LedgeTopRay's forward offset (0.78m), with hit_from_inside=true
	#    so starting inside a tall wall or thin roof slab immediately yields normal=ZERO and rejects.
	var probe_offset: Vector3 = _ledge_top_ray.position if _ledge_top_ray != null else Vector3(0.0, 2.25, -0.78)
	var probe_xz: Vector3 = to_global(Vector3(probe_offset.x, 0.0, probe_offset.z))
	var top_ray_from := Vector3(probe_xz.x, max_probe_y, probe_xz.z)
	var top_ray_to := Vector3(probe_xz.x, global_position.y + 0.10, probe_xz.z)
	var top_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		top_ray_from,
		top_ray_to,
		PhysicsLayersScript.WORLD_STATIC,
		exclude_rids,
		false,
		true
	)
	top_q.hit_from_inside = true
	var top_hit: Dictionary = space_state.intersect_ray(top_q)
	if top_hit.is_empty():
		return false

	var top_normal: Vector3 = top_hit.get("normal", Vector3.ZERO)
	if top_normal.y < 0.70:
		return false

	var top_point: Vector3 = top_hit.get("position", Vector3.ZERO)
	var ground_h: float = top_point.y - _last_ground_y
	if ground_h < MANTLE_MIN_HEIGHT or ground_h > MANTLE_MAX_HEIGHT:
		return false
	var rel_h: float = top_point.y - global_position.y
	if rel_h < 0.20 or rel_h > MANTLE_MAX_HEIGHT:
		return false

	# 3. Verify unobstructed riser above player head and horizontal step-in above ledge lip
	#    so no overhead ceiling slab sits between the player and the mantle destination.
	var riser_top_y: float = maxf(global_position.y + CAPSULE_HEIGHT_STANDING, top_point.y + 0.30)
	var riser_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		head_origin,
		Vector3(global_position.x, riser_top_y, global_position.z),
		clearance_mask,
		exclude_rids,
		false,
		true
	)
	riser_q.hit_from_inside = true
	if not space_state.intersect_ray(riser_q).is_empty():
		return false

	var step_in_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		Vector3(global_position.x, top_point.y + 0.15, global_position.z),
		Vector3(top_point.x, top_point.y + 0.30, top_point.z),
		clearance_mask,
		exclude_rids,
		false,
		true
	)
	step_in_q.hit_from_inside = true
	if not space_state.intersect_ray(step_in_q).is_empty():
		return false

	# 4. Verify full standing clearance above top_point using CylinderShape3D (r=0.34, h=1.65)
	if _mantle_clearance_shape != null:
		var clear_shape_q := PhysicsShapeQueryParameters3D.new()
		clear_shape_q.shape = _mantle_clearance_shape
		clear_shape_q.transform = Transform3D(Basis.IDENTITY, top_point + Vector3.UP * 0.95)
		clear_shape_q.collision_mask = clearance_mask
		clear_shape_q.exclude = exclude_rids
		clear_shape_q.collide_with_areas = false
		clear_shape_q.collide_with_bodies = true
		if not space_state.intersect_shape(clear_shape_q, 1).is_empty():
			return false

	_is_mantling = true
	_is_sliding = false
	_jump_buffer = 0.0
	_coyote_timer = 0.0
	_set_crouch_collider(false)
	_mantle_elapsed = 0.0
	_mantle_start = global_position
	_mantle_target = top_point + Vector3.UP * 0.05
	velocity = Vector3.ZERO
	_play_sfx_2d(&"sfx_player_mantle")
	return true


func _step_mantle(delta: float) -> void:
	_mantle_elapsed += delta
	var t: float = clampf(_mantle_elapsed / MANTLE_DURATION_SEC, 0.0, 1.0)
	var vert_t: float = smoothstep(0.0, 0.60, t)
	var horiz_t: float = smoothstep(0.35, 1.0, t)

	var next_pos := Vector3(
		lerpf(_mantle_start.x, _mantle_target.x, horiz_t),
		lerpf(_mantle_start.y, _mantle_target.y, vert_t),
		lerpf(_mantle_start.z, _mantle_target.z, horiz_t)
	)
	global_position = next_pos
	velocity = Vector3.ZERO

	if _fp_camera != null and _fp_camera.has_method(&"update_locomotion_feedback"):
		_fp_camera.call(
			&"update_locomotion_feedback",
			delta,
			HEAD_HEIGHT_STANDING,
			0.0,
			false,
			false,
			false,
			false,
			0.0,
			0.0
		)
	_sync_game_state_transform()

	if t >= 1.0:
		_is_mantling = false
		_mantle_cooldown = MANTLE_COOLDOWN_SEC
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		_last_ground_y = global_position.y
		var forward_nudge: Vector3 = -global_transform.basis.z
		forward_nudge.y = 0.0
		if forward_nudge.length_squared() > 1e-6:
			velocity = forward_nudge.normalized() * 2.0

	if _is_carrying_prop or is_instance_valid(_carried_prop):
		_handle_carry_inputs_and_step(delta)
		_update_interact_hover()


func _sync_game_state_transform() -> void:
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.player_position = global_position
		gs.player_rotation_y = rotation.y


# ==============================================================================
# Interaction Ray ([E]) & Professor Witt Advisor Consult ([K])
# ==============================================================================

func _update_interact_hover() -> void:
	if is_carrying_prop():
		_hovered_interactable = null
		_set_interaction_prompt(true, CARRY_PROMPT_KEY, CARRY_PROMPT_LABEL)
		return

	_hovered_interactable = null
	var next_vis: bool = false
	var next_key: String = ""
	var next_label: String = ""

	if _interact_ray != null and is_instance_valid(_interact_ray) and _interact_ray.is_inside_tree() and is_inside_tree():
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			var collider: Object = _interact_ray.get_collider()
			var veh: Node3D = _resolve_vehicle_from_object(collider)
			if veh != null and _is_vehicle_enterable(veh):
				next_vis = true
				next_key = "[F]"
				next_label = _get_vehicle_prompt_label(veh)
			else:
				var inter: Node = _resolve_interactable_from_object(collider)
				if inter != null:
					_hovered_interactable = inter
					next_vis = true
					next_key = "[E]"
					next_label = _get_interactable_label(inter)
					if inter.has_method(&"can_launch_breach_minigame") and bool(inter.call(&"can_launch_breach_minigame")):
						next_label += "  |  [H] Deep Breach (2FA)"

	if not next_vis:
		var near_veh: Node3D = find_nearest_enterable_vehicle()
		if near_veh != null:
			next_vis = true
			next_key = "[F]"
			next_label = _get_vehicle_prompt_label(near_veh)

	_set_interaction_prompt(next_vis, next_key, next_label)


func _set_interaction_prompt(vis: bool, key_hint: String, label: String) -> void:
	if _prompt_visible == vis and _prompt_key == key_hint and _prompt_label == label:
		return
	_prompt_visible = vis
	_prompt_key = key_hint
	_prompt_label = label
	var bus: EventBusScript = _event_bus()
	if bus != null:
		bus.interaction_prompt_changed.emit(_prompt_visible, _prompt_key, _prompt_label)


func _resolve_interactable_from_object(collider: Object) -> Node:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return null
	var node: Node = collider as Node
	# Verify it is on INTERACT_HACK layer (or explicitly in group &"interactable")
	var is_hack_layer: bool = false
	if node is CollisionObject3D:
		is_hack_layer = PhysicsLayersScript.is_in_layer(
			node as CollisionObject3D, PhysicsLayersScript.INTERACT_HACK
		)
	if not is_hack_layer and not node.is_in_group(&"interactable"):
		return null

	var cur: Node = node
	for _hop: int in range(4):
		if cur == null:
			break
		if cur.has_method(&"interact"):
			return cur
		cur = cur.get_parent()
	return null


func _get_interactable_label(target: Node) -> String:
	if target.has_method(&"get_interaction_prompt"):
		var s: String = str(target.call(&"get_interaction_prompt"))
		if not s.is_empty():
			return s
	if target.has_meta(&"interaction_label"):
		var m: String = str(target.get_meta(&"interaction_label"))
		if not m.is_empty():
			return m
	return "Interact"


func try_interact() -> bool:
	if _in_vehicle_seat:
		if not is_instance_valid(_active_vehicle):
			_restore_on_foot_state(global_position + Vector3.UP * 1.2)
		else:
			return false
	_update_interact_hover()
	if _hovered_interactable != null and is_instance_valid(_hovered_interactable):
		if _hovered_interactable.has_method(&"interact"):
			_hovered_interactable.call(&"interact", self)
			return true
	return false


func try_launch_breach_minigame() -> bool:
	if _in_vehicle_seat or not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null or tree.paused:
		return false
	_update_interact_hover()
	var target: Node = _hovered_interactable
	if target == null or not is_instance_valid(target):
		return false
	if not target.has_method(&"can_launch_breach_minigame") or not bool(target.call(&"can_launch_breach_minigame")):
		return false
	var hud: Node = _find_hud()
	if hud == null or not hud.has_method(&"open_minigame"):
		return false
	var tier: int = int(target.call(&"get_breach_tier")) if target.has_method(&"get_breach_tier") else 1
	_disconnect_breach_modal()
	_pending_breach_terminal = weakref(target)
	_pending_breach_tier = clampi(tier, 1, 3)
	var bus: EventBusScript = _event_bus()
	if bus != null and bus.has_signal(&"minigame_completed"):
		var cb := Callable(self, &"_on_breach_minigame_completed")
		if not bus.is_connected(&"minigame_completed", cb):
			bus.connect(&"minigame_completed", cb)
	var opened: bool = bool(hud.call(
		&"open_minigame",
		&"boilerkey_breach",
		{
			"tier": tier,
			"terminal_ref": weakref(target),
		}
	))
	if not opened:
		_pending_breach_terminal = null
		_pending_breach_tier = 1
		return false
	if hud.has_method(&"get_minigame_modal"):
		var modal_var: Variant = hud.call(&"get_minigame_modal", &"boilerkey_breach")
		if is_instance_valid(modal_var) and modal_var is Node:
			var modal_node: Node = modal_var as Node
			_breach_modal_ref = weakref(modal_node)
			if modal_node.has_signal(&"minigame_closed"):
				var close_cb := Callable(self, &"_on_breach_modal_closed")
				if not modal_node.is_connected(&"minigame_closed", close_cb):
					modal_node.connect(&"minigame_closed", close_cb)
	return true


func _disconnect_breach_modal() -> void:
	if _breach_modal_ref == null:
		return
	var modal_obj: Object = _breach_modal_ref.get_ref()
	_breach_modal_ref = null
	if modal_obj != null and is_instance_valid(modal_obj) and modal_obj is Node:
		var modal_node: Node = modal_obj as Node
		if modal_node.has_signal(&"minigame_closed"):
			var close_cb := Callable(self, &"_on_breach_modal_closed")
			if modal_node.is_connected(&"minigame_closed", close_cb):
				modal_node.disconnect(&"minigame_closed", close_cb)


func _on_breach_modal_closed(closed_id: StringName = &"") -> void:
	if closed_id != &"" and closed_id != &"boilerkey_breach":
		return
	_pending_breach_terminal = null
	_pending_breach_tier = 1
	_disconnect_breach_modal()


func _find_hud() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var grouped_hud: Node = tree.get_first_node_in_group(&"hud")
	if grouped_hud != null and is_instance_valid(grouped_hud):
		return grouped_hud
	var cur: Node = get_parent()
	while cur != null:
		if cur.has_method(&"get_hud"):
			var found: Variant = cur.call(&"get_hud")
			if is_instance_valid(found) and found is Node:
				return found as Node
		cur = cur.get_parent()
	var cur_scene: Node = tree.current_scene
	if cur_scene != null:
		if cur_scene.has_method(&"get_hud"):
			var scene_hud: Variant = cur_scene.call(&"get_hud")
			if is_instance_valid(scene_hud) and scene_hud is Node:
				return scene_hud as Node
		var child_hud: Node = cur_scene.find_child("HUD", true, false)
		if child_hud != null and is_instance_valid(child_hud):
			return child_hud
	return null


func _on_breach_minigame_completed(
	minigame_id: StringName,
	score: int,
	medal: String,
	reward_grit: int
) -> void:
	if minigame_id != &"boilerkey_breach" or _pending_breach_terminal == null:
		return
	var required_tier: int = _pending_breach_tier
	if _breach_modal_ref != null:
		var modal_obj: Object = _breach_modal_ref.get_ref()
		if modal_obj != null and is_instance_valid(modal_obj):
			if "_terminal_ref" in modal_obj and modal_obj.get("_terminal_ref") == null:
				_pending_breach_terminal = null
				_pending_breach_tier = 1
				return
			if "_tier" in modal_obj and int(modal_obj.get("_tier")) < required_tier:
				_pending_breach_terminal = null
				_pending_breach_tier = 1
				return
	var pending_obj: Object = _pending_breach_terminal.get_ref()
	_pending_breach_terminal = null
	_pending_breach_tier = 1
	if pending_obj == null or not is_instance_valid(pending_obj) or not (pending_obj is Node):
		return
	var term_node: Node = pending_obj as Node
	if term_node is Node3D and (term_node as Node3D).is_inside_tree() and is_inside_tree():
		if global_position.distance_to((term_node as Node3D).global_position) > 6.5:
			return
	var lower_medal: String = medal.strip_edges().to_lower()
	var won: bool = (
		lower_medal == "bronze"
		or lower_medal == "silver"
		or lower_medal == "gold"
		or reward_grit > 0
	)
	if won and term_node.has_method(&"complete_breach_minigame") and not bool(term_node.get(&"is_hacked")):
		term_node.call(&"complete_breach_minigame", true, score)


func consult_advisor() -> void:
	if not is_inside_tree():
		return
	var advisor: Node = get_node_or_null("/root/ProfessorWittAdvisor")
	if advisor != null and advisor.has_method(&"consult_advisor"):
		advisor.call(&"consult_advisor")


# ==============================================================================
# Tactile Prop Carry (120 Hz Velocity-PD Spring & Yaw Alignment)
# ==============================================================================

func hold_prop(prop: RigidBody3D) -> bool:
	if (
		not is_instance_valid(prop)
		or prop == null
		or not (prop is RigidBody3D)
		or not prop.is_inside_tree()
		or prop.is_queued_for_deletion()
		or _in_vehicle_seat
		or not is_inside_tree()
	):
		return false

	if _is_carrying_prop or is_instance_valid(_carried_prop):
		if is_instance_valid(_carried_prop) and _carried_prop == prop:
			return true
		drop_prop(0.0)

	_add_carry_exceptions(prop)

	_carried_prev_gravity_scale = prop.gravity_scale
	_carried_prev_linear_damp = prop.linear_damp
	_carried_prev_angular_damp = prop.angular_damp

	prop.gravity_scale = 0.0
	prop.sleeping = false
	prop.linear_velocity = Vector3.ZERO
	prop.angular_velocity = Vector3.ZERO

	_carried_prop = prop
	_is_carrying_prop = true
	_carry_pickup_frame = Engine.get_physics_frames()

	if _weapon_rig != null and is_instance_valid(_weapon_rig):
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", false)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", false)
		if _weapon_rig.has_method(&"set_viewmodel_visible"):
			_weapon_rig.call(&"set_viewmodel_visible", false)

	if prop.has_method(&"on_picked_up"):
		prop.call(&"on_picked_up", self)

	if not _is_carrying_prop or not is_instance_valid(_carried_prop):
		return false

	_play_sfx_2d(&"sfx_weapon_switch")
	_hovered_interactable = null
	_set_interaction_prompt(true, CARRY_PROMPT_KEY, CARRY_PROMPT_LABEL)
	return true


func drop_prop(punt_speed: float = 0.0) -> void:
	if not _is_carrying_prop and not is_instance_valid(_carried_prop):
		_carried_prop = null
		return

	var prop_valid: bool = is_instance_valid(_carried_prop)
	var prop: RigidBody3D = _carried_prop if prop_valid else null
	_is_carrying_prop = false
	_carried_prop = null
	_carry_drop_frame = Engine.get_physics_frames()

	var safe_punt: float = clampf(punt_speed, 0.0, CARRY_MAX_PUNT_SPEED) if is_finite(punt_speed) else 0.0
	if prop != null and is_instance_valid(prop):
		prop.gravity_scale = _carried_prev_gravity_scale
		prop.linear_damp = _carried_prev_linear_damp
		prop.angular_damp = _carried_prev_angular_damp
		prop.sleeping = false

		_remove_carry_exceptions(prop)

		var base_vel: Vector3 = velocity if velocity.is_finite() else Vector3.ZERO
		if safe_punt > 0.0:
			var aim_dir: Vector3 = _get_carry_aim_dir()
			var punt_vel: Vector3 = (base_vel * 0.35 + aim_dir * safe_punt).limit_length(CARRY_MAX_PUNT_SPEED)
			if punt_vel.is_finite():
				prop.linear_velocity = punt_vel
			if _fp_camera != null and is_instance_valid(_fp_camera) and _fp_camera.has_method(&"add_trauma"):
				_fp_camera.call(&"add_trauma", 0.14)
			_play_sfx_2d(&"sfx_weapon_switch")
		else:
			var gentle_vel: Vector3 = (base_vel * 0.25).limit_length(6.0)
			prop.linear_velocity = gentle_vel if gentle_vel.is_finite() else Vector3.ZERO
			prop.angular_velocity = Vector3.ZERO

		if prop.has_method(&"on_dropped"):
			prop.call(&"on_dropped", self, safe_punt)

	if not _in_vehicle_seat and _weapon_rig != null and is_instance_valid(_weapon_rig):
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", true)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", true)
		if _weapon_rig.has_method(&"set_viewmodel_visible"):
			_weapon_rig.call(&"set_viewmodel_visible", true)

	if not _is_exiting_tree and is_inside_tree() and not is_queued_for_deletion() and not _in_vehicle_seat:
		_update_interact_hover()


func _handle_carry_inputs_and_step(delta: float) -> void:
	if not _is_carrying_prop and not is_instance_valid(_carried_prop):
		return
	if (
		not is_instance_valid(_carried_prop)
		or _carried_prop == null
		or not _carried_prop.is_inside_tree()
		or _carried_prop.is_queued_for_deletion()
	):
		drop_prop(0.0)
		return

	if Engine.get_physics_frames() > _carry_pickup_frame:
		if Input.is_action_just_pressed(&"fire_primary"):
			drop_prop(CARRY_PUNT_SPEED)
			_suppress_weapon_fire_this_frame()
			return
		if Input.is_action_just_pressed(&"interact") or Input.is_action_just_pressed(&"fire_secondary"):
			var dropped_via_rmb: bool = Input.is_action_just_pressed(&"fire_secondary")
			drop_prop(0.0)
			if dropped_via_rmb:
				_suppress_weapon_fire_this_frame()
			return

	_step_carried_prop(delta)


func _step_carried_prop(_delta: float) -> void:
	if not _is_carrying_prop:
		return
	if (
		not is_instance_valid(_carried_prop)
		or _carried_prop == null
		or not _carried_prop.is_inside_tree()
		or _carried_prop.is_queued_for_deletion()
	):
		drop_prop(0.0)
		return

	var prop: RigidBody3D = _carried_prop
	var cam_origin: Vector3 = _get_carry_aim_origin()
	var aim_dir: Vector3 = _get_carry_aim_dir()
	var hold_target: Vector3 = _compute_carry_hold_target(cam_origin, aim_dir)
	var prop_pos: Vector3 = prop.global_position
	if not prop_pos.is_finite() or prop_pos.distance_to(hold_target) > CARRY_SNAG_DROP_DISTANCE:
		drop_prop(0.0)
		return

	prop.sleeping = false

	var base_vel: Vector3 = velocity if velocity.is_finite() else Vector3.ZERO
	var err: Vector3 = hold_target - prop_pos
	var lin_vel: Vector3 = (err * CARRY_LIN_KP + base_vel * 0.25).limit_length(CARRY_MAX_LIN_SPEED)
	if lin_vel.is_finite():
		prop.linear_velocity = lin_vel

	var cur_basis: Basis = prop.global_transform.basis
	if not cur_basis.is_finite() or absf(cur_basis.determinant()) < 1e-5:
		cur_basis = Basis.IDENTITY
	else:
		cur_basis = cur_basis.orthonormalized()

	var safe_yaw: float = rotation.y if is_finite(rotation.y) else 0.0
	var target_basis: Basis = Basis.from_euler(Vector3(0.0, safe_yaw, 0.0))
	var err_basis: Basis = (target_basis * cur_basis.inverse()).orthonormalized()
	var q_err: Quaternion = err_basis.get_rotation_quaternion()
	if q_err.w < 0.0:
		q_err = -q_err

	var q_vec := Vector3(q_err.x, q_err.y, q_err.z)
	var sin_half: float = q_vec.length()
	var ang_drive: Vector3 = Vector3.ZERO
	if sin_half > 1e-5:
		var axis: Vector3 = q_vec / sin_half
		var angle: float = 2.0 * atan2(sin_half, clampf(q_err.w, 0.0, 1.0))
		ang_drive = axis * (angle * CARRY_YAW_KP)
	else:
		ang_drive = q_vec * (2.0 * CARRY_YAW_KP)

	var cur_ang_vel: Vector3 = prop.angular_velocity
	if not cur_ang_vel.is_finite():
		cur_ang_vel = Vector3.ZERO
	var next_ang_vel: Vector3 = (ang_drive - cur_ang_vel * CARRY_ANG_DAMP_FACTOR).limit_length(CARRY_MAX_ANG_SPEED)
	if next_ang_vel.is_finite():
		prop.angular_velocity = next_ang_vel


func _get_carry_aim_origin() -> Vector3:
	if _fp_camera != null and is_instance_valid(_fp_camera) and _fp_camera.is_inside_tree():
		var cam_pos: Vector3 = _fp_camera.global_position
		if cam_pos.is_finite():
			return cam_pos
	var base_pos: Vector3 = global_position if is_inside_tree() else position
	var fallback_origin: Vector3 = base_pos + Vector3.UP * get_head_height()
	return fallback_origin if fallback_origin.is_finite() else Vector3(0.0, HEAD_HEIGHT_STANDING, 0.0)


func _get_carry_aim_dir() -> Vector3:
	var raw_dir: Vector3
	if _fp_camera != null and is_instance_valid(_fp_camera) and _fp_camera.is_inside_tree():
		raw_dir = -_fp_camera.global_transform.basis.z
	elif is_inside_tree():
		raw_dir = -global_transform.basis.z
	else:
		raw_dir = -transform.basis.z
	if raw_dir.is_finite() and raw_dir.length_squared() > 1e-6:
		return raw_dir.normalized()
	return Vector3.FORWARD


func _compute_carry_hold_target(cam_origin: Vector3, aim_dir: Vector3) -> Vector3:
	var default_target: Vector3 = cam_origin + aim_dir * CARRY_HOLD_DISTANCE
	if not is_inside_tree():
		return default_target
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return default_target

	var exclude_rids: Array[RID] = []
	var self_rid: RID = get_rid()
	if self_rid.is_valid():
		exclude_rids.append(self_rid)
	if _is_carrying_prop and is_instance_valid(_carried_prop) and _carried_prop != null:
		var prop_rid: RID = _carried_prop.get_rid()
		if prop_rid.is_valid():
			exclude_rids.append(prop_rid)

	var ray_to: Vector3 = cam_origin + aim_dir * (CARRY_HOLD_DISTANCE + CARRY_WALL_MARGIN)
	var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
		cam_origin,
		ray_to,
		PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.VEHICLES,
		exclude_rids,
		false,
		true
	)
	var hit: Dictionary = w3d.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit.get("position", default_target)
		var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
		if hit_pos.is_finite() and hit_normal.is_finite():
			var hit_dist: float = cam_origin.distance_to(hit_pos)
			var raw_offset: Vector3 = aim_dir * (hit_dist - CARRY_WALL_MARGIN) + hit_normal * CARRY_WALL_NORMAL_OFFSET
			var fwd_dist: float = raw_offset.dot(aim_dir)
			if fwd_dist < CARRY_MIN_HOLD_DISTANCE:
				raw_offset += aim_dir * (CARRY_MIN_HOLD_DISTANCE - fwd_dist)
			return cam_origin + raw_offset
	return default_target


func _add_carry_exceptions(prop: RigidBody3D) -> void:
	if not is_instance_valid(prop):
		return
	add_collision_exception_with(prop)
	prop.add_collision_exception_with(self)
	if _interact_ray != null and is_instance_valid(_interact_ray):
		_interact_ray.add_exception(prop)
	if _ceiling_check != null and is_instance_valid(_ceiling_check):
		_ceiling_check.add_exception(prop)
	if _wall_ray != null and is_instance_valid(_wall_ray):
		_wall_ray.add_exception(prop)
	if _ledge_top_ray != null and is_instance_valid(_ledge_top_ray):
		_ledge_top_ray.add_exception(prop)


func _remove_carry_exceptions(prop: RigidBody3D) -> void:
	if not is_instance_valid(prop):
		return
	remove_collision_exception_with(prop)
	prop.remove_collision_exception_with(self)
	if _interact_ray != null and is_instance_valid(_interact_ray):
		_interact_ray.remove_exception(prop)
	if _ceiling_check != null and is_instance_valid(_ceiling_check):
		_ceiling_check.remove_exception(prop)
	if _wall_ray != null and is_instance_valid(_wall_ray):
		_wall_ray.remove_exception(prop)
	if _ledge_top_ray != null and is_instance_valid(_ledge_top_ray):
		_ledge_top_ray.remove_exception(prop)


func _suppress_weapon_fire_this_frame() -> void:
	if _weapon_rig != null and is_instance_valid(_weapon_rig):
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", false)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", false)
		call_deferred(&"_restore_weapon_combat_post_frame")


func _restore_weapon_combat_post_frame() -> void:
	if not is_inside_tree() or _in_vehicle_seat or _is_carrying_prop or is_instance_valid(_carried_prop):
		return
	if _weapon_rig != null and is_instance_valid(_weapon_rig):
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", true)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", true)


# ==============================================================================
# Frozen Vehicle Contract ([F] Owned Exclusively by PlayerController)
# ==============================================================================

func find_nearest_enterable_vehicle() -> Node3D:
	if not is_inside_tree():
		return null

	# 1. Prioritize vehicle currently under InteractRay crosshair
	if _interact_ray != null and is_instance_valid(_interact_ray) and _interact_ray.is_inside_tree():
		_interact_ray.force_raycast_update()
		if _interact_ray.is_colliding():
			var aimed_veh: Node3D = _resolve_vehicle_from_object(_interact_ray.get_collider())
			if aimed_veh != null and _is_vehicle_enterable(aimed_veh):
				var max_r: float = _get_vehicle_enter_radius(aimed_veh)
				if global_position.distance_to(aimed_veh.global_position) <= max_r + 1.5:
					return aimed_veh

	# 2. Nearest enterable vehicle in group &"vehicles" within canonical radius
	var best: Node3D = null
	var best_dist_sq: float = INF
	for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if not is_instance_valid(node) or not (node is Node3D):
			continue
		var v: Node3D = node as Node3D
		if not _is_vehicle_enterable(v):
			continue
		var max_radius: float = _get_vehicle_enter_radius(v)
		var d_sq: float = global_position.distance_squared_to(v.global_position)
		if d_sq <= max_radius * max_radius and d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best = v
	return best


func _resolve_vehicle_from_object(collider: Object) -> Node3D:
	if collider == null or not is_instance_valid(collider) or not (collider is Node):
		return null
	var node: Node = collider as Node
	if node.has_meta(&"vehicle_owner"):
		var raw: Variant = node.get_meta(&"vehicle_owner")
		if is_instance_valid(raw) and raw is Node3D:
			return raw as Node3D
		if raw is NodePath:
			var resolved: Node = node.get_node_or_null(raw as NodePath)
			if is_instance_valid(resolved) and resolved is Node3D:
				return resolved as Node3D
	var cur: Node = node
	for _hop: int in range(4):
		if cur == null or not is_instance_valid(cur):
			break
		if cur is Node3D and cur.is_in_group(&"vehicles"):
			return cur as Node3D
		cur = cur.get_parent()
	return null


func _is_vehicle_enterable(vehicle: Node3D) -> bool:
	if vehicle == null or not is_instance_valid(vehicle) or not vehicle.is_inside_tree() or vehicle.is_queued_for_deletion():
		return false
	if not vehicle.has_method(&"can_enter") or not vehicle.has_method(&"enter_driver"):
		return false
	return bool(vehicle.call(&"can_enter", self))


func _get_vehicle_enter_radius(vehicle: Node3D) -> float:
	if vehicle != null:
		var spec_id: Variant = vehicle.get(&"vehicle_spec_id")
		if spec_id is StringName and (spec_id as StringName) == SchemasScript.VEH_BOILERMAKER_SPECIAL:
			return BOILERMAKER_ENTER_RADIUS
	return VEHICLE_ENTER_RADIUS


func _get_vehicle_prompt_label(vehicle: Node3D) -> String:
	if vehicle != null:
		var spec_id: Variant = vehicle.get(&"vehicle_spec_id")
		if spec_id is StringName:
			match spec_id as StringName:
				SchemasScript.VEH_SPIN_SCOOTER:
					return "Ride Spin-X Scooter"
				SchemasScript.VEH_TURBO_GATOR:
					return "Drive Turbo-Gator"
				SchemasScript.VEH_PUPD_INTERCEPTOR:
					return "Drive PUPD Interceptor"
				SchemasScript.VEH_BOILERMAKER_SPECIAL:
					return "Commandeer Boilermaker Special"
	return "Enter Vehicle"


func _compute_vehicle_forward_yaw(veh: Node3D) -> float:
	if veh == null or not is_instance_valid(veh) or not veh.is_inside_tree() or not veh.global_basis.is_finite():
		return rotation.y
	var veh_fwd := Vector3(veh.global_basis.z.x, 0.0, veh.global_basis.z.z)
	if veh_fwd.length_squared() > 1e-4:
		return wrapf(atan2(-veh_fwd.x, -veh_fwd.z), -PI, PI)
	var raw_yaw: float = veh.global_rotation.y
	return wrapf(raw_yaw + PI, -PI, PI) if is_finite(raw_yaw) else rotation.y


func enter_vehicle(vehicle: Node3D) -> bool:
	if not is_inside_tree() or is_queued_for_deletion():
		return false
	if _in_vehicle_seat:
		if not is_instance_valid(_active_vehicle) or not _active_vehicle.is_inside_tree():
			_restore_on_foot_state(global_position + Vector3.UP * 1.2)
		else:
			return false
	if not _is_vehicle_enterable(vehicle):
		return false
	var entered: bool = bool(vehicle.call(&"enter_driver", self))
	if not entered:
		return false

	_in_vehicle_seat = true
	_active_vehicle = vehicle
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
	_is_sliding = false
	_is_mantling = false
	_is_sprinting = false
	_prev_crouch_held = false
	velocity = Vector3.ZERO

	if _collision_shape != null:
		_collision_shape.disabled = true

	_set_combat_and_hacking_enabled(false)

	if _fp_camera != null:
		_fp_camera.current = false
		if _fp_camera.has_method(&"set_viewmodels_visible"):
			_fp_camera.call(&"set_viewmodels_visible", false)

	_set_interaction_prompt(false, "", "")
	_teleport_jolt_kinematic(vehicle.global_position, _compute_vehicle_forward_yaw(vehicle))
	_sync_game_state_transform()
	return true


func exit_vehicle() -> bool:
	if not _in_vehicle_seat:
		return false
	var exit_pos: Vector3 = global_position + Vector3.UP * 1.2
	if is_instance_valid(_active_vehicle) and _active_vehicle.is_inside_tree() and _active_vehicle.has_method(&"exit_driver"):
		var raw_pos: Variant = _active_vehicle.call(&"exit_driver", false)
		if raw_pos is Vector3 and (raw_pos as Vector3).is_finite():
			exit_pos = raw_pos as Vector3
	_restore_on_foot_state(exit_pos)
	return true


func try_enter_or_exit_vehicle() -> bool:
	if _in_vehicle_seat:
		return exit_vehicle()
	var vehicle: Node3D = find_nearest_enterable_vehicle()
	if vehicle != null:
		return enter_vehicle(vehicle)
	return false


func on_vehicle_force_ejected(vehicle: Node3D, exit_pos: Vector3) -> void:
	if not _in_vehicle_seat:
		return
	if is_instance_valid(_active_vehicle) and vehicle != null and _active_vehicle != vehicle:
		return
	var safe_pos: Vector3 = exit_pos if exit_pos.is_finite() else (global_position + Vector3.UP * 1.2)
	_restore_on_foot_state(safe_pos)
	if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", 0.35)


func _restore_on_foot_state(exit_pos: Vector3) -> void:
	var exit_yaw: float = rotation.y
	if is_instance_valid(_active_vehicle):
		exit_yaw = _compute_vehicle_forward_yaw(_active_vehicle)

	_in_vehicle_seat = false
	_active_vehicle = null
	_vehicle_toggle_cooldown = VEHICLE_TOGGLE_COOLDOWN_SEC
	velocity = Vector3.ZERO
	_is_sliding = false
	_is_mantling = false
	_prev_crouch_held = false

	var target_pos: Vector3 = exit_pos if exit_pos.is_finite() else SchemasScript.POS_BHEE_SPAWN

	# Keep collision disabled while teleporting Jolt's internal kinematic body transform
	# via STATIC -> TRANSFORM -> KINEMATIC so Jolt performs SetPositionAndRotation with
	# zero synthetic kinematic-sweep velocity instead of sweeping through the vehicle chassis.
	if _collision_shape != null:
		_collision_shape.disabled = true

	_teleport_jolt_kinematic(target_pos, exit_yaw)

	_last_ground_y = global_position.y

	# Evaluate overhead clearance at exit_pos BEFORE re-enabling collider so low-ceiling
	# exits (e.g. 1.45m Steam Tunnels) spawn crouched with zero ceiling overlap.
	var can_stand: bool = _can_stand_up()
	if not can_stand:
		_set_crouch_collider(true)
	elif _is_crouching:
		_set_crouch_collider(false)

	if _collision_shape != null:
		_collision_shape.disabled = false

	var target_head_y: float = HEAD_HEIGHT_CROUCH if _is_crouching else HEAD_HEIGHT_STANDING
	if _head_pivot != null:
		_head_pivot.position.y = target_head_y

	var gs: GameStateScript = _game_state()
	if gs != null:
		if gs.vehicle_third_person_camera:
			gs.set_vehicle_third_person(false)
		if gs.is_in_vehicle:
			gs.set_vehicle_state(false, &"")

	if _fp_camera != null:
		if _fp_camera.has_method(&"set_look_angles"):
			_fp_camera.call(&"set_look_angles", exit_yaw, 0.0)
		if _fp_camera.has_method(&"snap_head_height"):
			_fp_camera.call(&"snap_head_height", target_head_y)
		_fp_camera.make_current()
		if _fp_camera.has_method(&"set_viewmodels_visible"):
			_fp_camera.call(&"set_viewmodels_visible", true)

	_set_combat_and_hacking_enabled(true)
	_sync_game_state_transform()


func _set_combat_and_hacking_enabled(enabled: bool) -> void:
	var weapon_enabled: bool = enabled and not is_carrying_prop()
	if _weapon_rig != null:
		if _weapon_rig.has_method(&"set_combat_enabled"):
			_weapon_rig.call(&"set_combat_enabled", weapon_enabled)
		elif _weapon_rig.has_method(&"set_controls_enabled"):
			_weapon_rig.call(&"set_controls_enabled", weapon_enabled)
		if _weapon_rig.has_method(&"set_viewmodel_visible"):
			_weapon_rig.call(&"set_viewmodel_visible", weapon_enabled)

	if _cyberdeck != null:
		if _cyberdeck.has_method(&"set_hacking_enabled"):
			_cyberdeck.call(&"set_hacking_enabled", enabled)
		elif _cyberdeck.has_method(&"set_controls_enabled"):
			_cyberdeck.call(&"set_controls_enabled", enabled)
		if _cyberdeck.has_method(&"set_viewmodel_visible"):
			_cyberdeck.call(&"set_viewmodel_visible", enabled)


# ==============================================================================
# Universal Combat, Status & Weakpoint Kill Hook (sub_orch_m3/SCOPE.md)
# ==============================================================================

func on_weakpoint_kill() -> void:
	if _cyberdeck == null:
		return
	if _cyberdeck.has_method(&"notify_weakpoint_kill_from_source"):
		_cyberdeck.call(&"notify_weakpoint_kill_from_source")
	elif _cyberdeck.has_method(&"add_weakpoint_kill_ram"):
		_cyberdeck.call(&"add_weakpoint_kill_ram")


func apply_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	_source: Node = null,
	damage_type: StringName = &"kinetic",
	_is_weakpoint: bool = false
) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	if damage_type == &"emp" and is_faraday_shielded():
		return 0.0

	var safe_pos: Vector3 = hit_pos if hit_pos.is_finite() else (global_position if is_inside_tree() else position)
	var effective_amount: float = amount
	var is_emp_hit: bool = (damage_type == &"emp")

	var gs: GameStateScript = _game_state()
	if is_emp_hit and gs != null and bool(gs.upgrades.get("faraday_plating", false)):
		effective_amount *= 0.70

	var dealt: float = 0.0
	if gs != null:
		var before_total: float = gs.hp + gs.armor
		# GameState.apply_player_damage ALREADY emits EventBus.player_damaged + player_health_changed.
		gs.apply_player_damage(effective_amount, safe_pos, is_emp_hit)
		var after_total: float = gs.hp + gs.armor
		dealt = maxf(0.0, before_total - after_total)
		_local_hp = gs.hp
		_local_armor = gs.armor
	else:
		var before_local: float = _local_hp + _local_armor
		var remaining: float = effective_amount
		if _local_armor > 0.0:
			var absorbed: float = minf(_local_armor, remaining)
			_local_armor = clampf(_local_armor - absorbed, 0.0, _local_max_armor)
			remaining -= absorbed
		if remaining > 0.0:
			_local_hp = clampf(_local_hp - remaining, 0.0, _local_max_hp)
		dealt = maxf(0.0, before_local - (_local_hp + _local_armor))
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.player_damaged.emit(effective_amount, safe_pos, is_emp_hit)
			bus.player_health_changed.emit(_local_hp, _local_max_hp, _local_armor)

	if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", clampf(dealt / 45.0, 0.12, 0.85))
	if _event_bus() == null:
		_play_sfx_2d(&"sfx_player_damaged_emp" if is_emp_hit else &"sfx_player_damaged")
	return dealt


func respawn(spawn_pos: Vector3 = SchemasScript.POS_BHEE_SPAWN) -> void:
	if _is_carrying_prop or is_instance_valid(_carried_prop):
		drop_prop(0.0)
	var gs: GameStateScript = _game_state()
	if _in_vehicle_seat:
		if is_instance_valid(_active_vehicle) and _active_vehicle.is_inside_tree():
			exit_vehicle()
		else:
			_in_vehicle_seat = false
			_active_vehicle = null
			if gs != null:
				if gs.vehicle_third_person_camera:
					gs.set_vehicle_third_person(false)
				if gs.is_in_vehicle:
					gs.set_vehicle_state(false, &"")

	var target_pos: Vector3 = spawn_pos if spawn_pos.is_finite() else SchemasScript.POS_BHEE_SPAWN

	if gs != null:
		_local_max_hp = gs.max_hp
		_local_max_armor = gs.max_armor
		gs.set_health(gs.max_hp, minf(50.0, gs.max_armor))
		_local_hp = gs.hp
		_local_armor = gs.armor
	else:
		_local_hp = _local_max_hp
		_local_armor = minf(50.0, _local_max_armor)
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.player_health_changed.emit(_local_hp, _local_max_hp, _local_armor)

	_emp_timer = 0.0
	_cryo_stacks = 0.0
	_cryo_decay_delay = 0.0
	_is_sliding = false
	_is_sprinting = false
	_is_mantling = false
	_slide_timer = 0.0
	_slide_cooldown = 0.0
	_mantle_cooldown = 0.0
	_coyote_timer = 0.0
	_jump_buffer = 0.0
	_prev_crouch_held = false
	velocity = Vector3.ZERO

	if _collision_shape != null:
		_collision_shape.disabled = true
	_set_crouch_collider(false)
	_teleport_jolt_kinematic(target_pos, 0.0)
	_last_ground_y = global_position.y if is_inside_tree() else position.y
	if _collision_shape != null:
		_collision_shape.disabled = false

	if _head_pivot != null:
		_head_pivot.position.y = HEAD_HEIGHT_STANDING
	if _fp_camera != null:
		if _fp_camera.has_method(&"set_look_angles"):
			_fp_camera.call(&"set_look_angles", 0.0, 0.0)
		if _fp_camera.has_method(&"snap_head_height"):
			_fp_camera.call(&"snap_head_height", HEAD_HEIGHT_STANDING)
		_fp_camera.make_current()
		if _fp_camera.has_method(&"set_viewmodels_visible"):
			_fp_camera.call(&"set_viewmodels_visible", true)

	_set_combat_and_hacking_enabled(true)
	_sync_game_state_transform()


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	var valid_dur: bool = is_finite(duration_sec) and duration_sec > 0.0
	var valid_dmg: bool = is_finite(damage) and damage > 0.0
	if not valid_dur and not valid_dmg:
		return
	if is_faraday_shielded():
		return
	if valid_dur:
		_emp_timer = maxf(_emp_timer, duration_sec)
	if valid_dmg:
		apply_damage(damage, global_position if is_inside_tree() else position, source, &"emp", false)
	if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", 0.35)
	if _cyberdeck != null and _cyberdeck.has_method(&"is_visor_active") and bool(_cyberdeck.call(&"is_visor_active")):
		if _cyberdeck.has_method(&"toggle_visor"):
			_cyberdeck.call(&"toggle_visor", false)


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if not is_finite(stacks) or stacks <= 0.0:
		return
	_cryo_stacks = clampf(_cryo_stacks + stacks, 0.0, 3.0)
	_cryo_decay_delay = 2.0
	if _fp_camera != null and _fp_camera.has_method(&"add_trauma"):
		_fp_camera.call(&"add_trauma", 0.12)


# ==============================================================================
# Public Accessors & Programmatic Test Helpers
# ==============================================================================

func get_weapon_rig() -> Node3D:
	return _weapon_rig


func get_cyberdeck() -> Node3D:
	return _cyberdeck


func get_fp_camera() -> Camera3D:
	return _fp_camera


func is_in_vehicle() -> bool:
	return _in_vehicle_seat and is_instance_valid(_active_vehicle)


func get_active_vehicle() -> Node3D:
	if not _in_vehicle_seat or not is_instance_valid(_active_vehicle):
		return null
	return _active_vehicle


func is_sliding() -> bool:
	return _is_sliding


func is_crouching() -> bool:
	return _is_crouching


func is_sprinting() -> bool:
	return _is_sprinting


func is_mantling() -> bool:
	return _is_mantling


func get_head_height() -> float:
	if _head_pivot != null:
		return _head_pivot.position.y
	return HEAD_HEIGHT_CROUCH if (_is_crouching or _is_sliding) else HEAD_HEIGHT_STANDING


func get_emp_remaining() -> float:
	return _emp_timer


func get_cryo_stacks() -> float:
	return _cryo_stacks


func get_carried_prop() -> RigidBody3D:
	if (
		_is_carrying_prop
		and is_instance_valid(_carried_prop)
		and _carried_prop != null
		and _carried_prop.is_inside_tree()
	):
		return _carried_prop
	return null


func is_carrying_prop() -> bool:
	return get_carried_prop() != null


func is_faraday_shielded() -> bool:
	if not has_meta(&"faraday_shielded"):
		return false
	var val: Variant = get_meta(&"faraday_shielded")
	return bool(val)


func set_move_input_override(
	move_vec: Vector2,
	sprint_on: bool = false,
	crouch_on: bool = false,
	jump_once: bool = false,
	lean_val: float = 0.0
) -> void:
	_override_active = true
	_override_move_vec = move_vec if move_vec.is_finite() else Vector2.ZERO
	_override_sprint = sprint_on
	_override_crouch = crouch_on
	if jump_once:
		_override_jump_queued = true
	_override_jump_held = jump_once
	_override_lean = clampf(lean_val, -1.0, 1.0) if is_finite(lean_val) else 0.0


func clear_move_input_override() -> void:
	_override_active = false
	_override_move_vec = Vector2.ZERO
	_override_sprint = false
	_override_crouch = false
	_prev_override_crouch = false
	_override_jump_queued = false
	_override_jump_held = false
	_override_lean = 0.0
