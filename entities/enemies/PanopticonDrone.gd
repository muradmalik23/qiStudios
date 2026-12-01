class_name PanopticonDrone
extends "res://entities/enemies/EnemyBase.gd"
## Valkyrie Hunter-Seeker Drone (&"enemy_valkyrie_drone") — Aerial quad-rotor spotter/hunter (M3C-2A).
## 75 HP / 40 Shield, 14.0 m/s 3D hover pursuit/orbit, 2.0x Bottom Gimbal weakpoint,
## dynamic volumetric Fresnel spotlight beam (volumetric_beam.gdshader, edge_softness >= 2.6,
## cast_shadow = OFF), rapid laser bursts, and EMP crash/drop-to-ground with 30 HP floor impact.

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")
const VOLUMETRIC_BEAM_SHADER_PATH: String = "res://shaders/volumetric_beam.gdshader"

enum DroneState {
	PATROL,
	PURSUIT,
	ORBIT,
	EMP_CRASH,
	EMP_GROUNDED,
	RECOVERING,
	DEAD,
}

const BODY_COLLIDER_SIZE := Vector3(1.46, 0.36, 1.46)
const BODY_COLLIDER_OFFSET := Vector3(0.0, 0.05, 0.0)
const BODY_BOTTOM_CLEARANCE_M: float = 0.13
const DRONE_OVERLAP_XZ_M: float = 1.75
const DRONE_OVERLAP_Y_M: float = 0.50
const DRONE_OVERLAP_SEPARATION_MPS: float = 5.0

const WEAKPOINT_RADIUS_M: float = 0.30
const WEAKPOINT_MULT: float = 2.0
const FALLBACK_WEAKPOINT_OFFSET := Vector3(0.0, -0.32, -0.08)
const FALLBACK_MUZZLE_OFFSET := Vector3(0.0, -0.10, -0.48)
const FALLBACK_EYE_OFFSET := Vector3(0.0, 0.02, -0.42)
const FALLBACK_SPOTLIGHT_OFFSET := Vector3(0.0, -0.34, -0.08)

# Volumetric beam shader parameters (all within volumetric_beam.gdshader hint_ranges; edge_softness >= 2.6)
const BEAM_COLOR_PATROL := Color(1.0, 0.76, 0.22, 0.24)
const BEAM_COLOR_LOCKED := Color(1.0, 0.14, 0.20, 0.30)
const BEAM_ENERGY_PATROL: float = 1.85
const BEAM_ENERGY_LOCKED: float = 2.40
const BEAM_EDGE_SOFTNESS_PATROL: float = 2.85
const BEAM_EDGE_SOFTNESS_LOCKED: float = 2.65
const BEAM_NEAR_CAMERA_FADE: float = 1.2
const BEAM_SOFT_DEPTH_FADE: float = 0.85

# Soft additive fallback StandardMaterial3D (used ONLY if volumetric_beam.gdshader is missing/fails load)
const FALLBACK_COLOR_PATROL := Color(1.0, 0.76, 0.22, 0.11)
const FALLBACK_COLOR_LOCKED := Color(1.0, 0.14, 0.20, 0.13)

const ROTOR_MAX_SPIN_RAD_S: float = 32.0
const ORBIT_MIN_RANGE_M: float = 10.0
const ORBIT_MAX_RANGE_M: float = 20.0
const FIRE_MAX_RANGE_M: float = 48.0
const BURST_SHOT_COUNT: int = 3
const BURST_SHOT_INTERVAL_SEC: float = 0.11
const BURST_COOLDOWN_SEC: float = 1.65
const LASER_DAMAGE: float = 9.0
const LASER_SPEED_MPS: float = 85.0
const LASER_LIFETIME_SEC: float = 2.2
const LASER_SPREAD_RAD: float = 0.018

const COLOR_LASER_HOSTILE := Color(1.0, 0.14, 0.22, 1.0)
const COLOR_LASER_FRENZY := Color(0.24, 0.94, 1.0, 1.0)

const FLOOR_SAMPLE_DEPTH_M: float = 24.0
const CEILING_CLEARANCE_M: float = 1.5
const RECOVERY_DURATION_SEC: float = 1.0
const BANK_MAX_RAD: float = 0.24
const EMP_GROUND_CLEARANCE_M: float = 0.45
const EMP_CRASH_MIN_DROP_M: float = 1.0
const EMP_CRASH_MIN_FALL_SPEED_MPS: float = 6.8
const EMP_ROTOR_STALL_PLUNGE_MPS: float = -3.8

@export var display_name: String = "Valkyrie Hunter-Seeker"
@export var hover_altitude_min: float = 5.5
@export var hover_altitude_max: float = 8.0
@export var hover_altitude_nominal: float = 6.5
@export var crash_impact_damage: float = 30.0

## Non-exported ergonomic alias synchronized with EnemyBase.use_gravity.
var uses_gravity: bool:
	get:
		return use_gravity
	set(value):
		use_gravity = value

var _state: int = DroneState.PATROL
var _anchor_pos: Vector3 = Vector3.ZERO
var _orbit_dir: float = 1.0
var _orbit_flip_timer: float = 5.0
var _bob_phase: float = 0.0
var _scan_phase: float = 0.0

var _weakpoint_area: Area3D = null
var _rotor_nodes: Array[Node3D] = []
var _rotor_signs: Array[float] = []
var _rotor_spin_speed: float = ROTOR_MAX_SPIN_RAD_S

var _spotlight_cone: MeshInstance3D = null
var _spotlight_material: Material = null
var _spotlight_base_scale: Vector3 = Vector3.ONE
var _using_volumetric_beam_shader: bool = false
var _cone_axis_is_neg_y: bool = true
var _alert_blend: float = 0.0
var _spotlight_target_world: Vector3 = Vector3.ZERO
var _has_spotlight_target: bool = false

var _emp_source_ref: WeakRef = null
var _crash_impact_applied: bool = false
var _has_crashed_on_emp: bool = false
var _emp_fall_start_y: float = 0.0
var _emp_peak_fall_speed: float = 0.0
var _emp_flicker_timer: float = 0.0
var _tumble_pitch_rate: float = 0.0
var _tumble_roll_rate: float = 0.0
var _recovery_timer: float = 0.0
var _dead_fall_vy: float = 0.0

var _burst_cooldown_timer: float = 0.4
var _burst_shots_remaining: int = 0
var _burst_shot_timer: float = 0.0
var _lcg_state: int = 1


func _init() -> void:
	enemy_type = SchemasScript.ENEMY_VALKYRIE_DRONE
	max_hp = 75.0
	hp = 75.0
	max_shield = 40.0
	shield = 40.0
	move_speed = 14.0
	preferred_range = 16.0
	detection_range = 85.0
	default_weakpoint_multiplier = WEAKPOINT_MULT
	bounty_credits = 40
	use_gravity = false
	gravity_mps2 = 24.0
	is_boss = false
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	platform_floor_layers = PhysicsLayersScript.WORLD_STATIC
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING


func _ready() -> void:
	super._ready()
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	platform_floor_layers = PhysicsLayersScript.WORLD_STATIC
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	use_gravity = false
	_state = DroneState.PATROL
	_anchor_pos = sanitize_vec3(global_position if is_inside_tree() else position)
	var seed_id: int = int(absi(get_instance_id()))
	_lcg_state = seed_id | 1
	_orbit_dir = 1.0 if (seed_id & 1) == 0 else -1.0
	_orbit_flip_timer = 4.5 + float(seed_id % 4)
	_bob_phase = float(seed_id % 360) * (TAU / 360.0)
	_scan_phase = float((seed_id * 13) % 360) * (TAU / 360.0)
	_burst_cooldown_timer = 0.30 + float(seed_id % 6) * 0.08


func _ensure_body_collision_shape() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			return
	var shape_node := CollisionShape3D.new()
	shape_node.name = "CollisionShape3D"
	var body_box := BoxShape3D.new()
	body_box.size = BODY_COLLIDER_SIZE
	shape_node.shape = body_box
	shape_node.position = BODY_COLLIDER_OFFSET
	add_child(shape_node)


func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_valkyrie_drone()


func _setup_archetype_visual_and_weakpoints() -> void:
	# Do NOT call super._setup_archetype_visual_and_weakpoints() to prevent duplicate weakpoint registration.
	_ensure_socket(
		&"Socket_Weakpoint",
		FALLBACK_WEAKPOINT_OFFSET,
		{
			&"weakpoint_radius": WEAKPOINT_RADIUS_M,
			&"weakpoint_multiplier": WEAKPOINT_MULT,
			&"weakpoint_id": &"bottom_gimbal",
		}
	)
	_ensure_socket(&"Socket_Muzzle", FALLBACK_MUZZLE_OFFSET, {})
	_ensure_socket(&"Socket_Eye", FALLBACK_EYE_OFFSET, {})

	_weakpoint_area = register_weakpoint_area(
		&"Socket_Weakpoint",
		WEAKPOINT_RADIUS_M,
		WEAKPOINT_MULT,
		"Weakpoint_BottomGimbal"
	)

	_cache_rotors()
	_setup_volumetric_spotlight_cone()

	_rotor_spin_speed = ROTOR_MAX_SPIN_RAD_S
	_alert_blend = 0.0
	_has_spotlight_target = false
	_crash_impact_applied = false
	_has_crashed_on_emp = false
	_emp_fall_start_y = 0.0
	_emp_peak_fall_speed = 0.0
	_recovery_timer = 0.0


func _physics_process(delta: float) -> void:
	var root_basis: Basis = transform.basis
	var root_det: float = root_basis.determinant()
	var root_lx_sq: float = root_basis.x.length_squared()
	var root_ly_sq: float = root_basis.y.length_squared()
	var root_lz_sq: float = root_basis.z.length_squared()
	if (
		not root_basis.x.is_finite()
		or not root_basis.y.is_finite()
		or not root_basis.z.is_finite()
		or not is_finite(root_det)
		or absf(root_det) < 1e-4
		or absf(root_det) > 1e6
		or not is_finite(root_lx_sq) or root_lx_sq < 1e-4 or root_lx_sq > 1e4
		or not is_finite(root_ly_sq) or root_ly_sq < 1e-4 or root_ly_sq > 1e4
		or not is_finite(root_lz_sq) or root_lz_sq < 1e-4 or root_lz_sq > 1e4
	):
		transform.basis = Basis.IDENTITY
	if not transform.origin.is_finite():
		transform.origin = sanitize_vec3(transform.origin)

	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	var pre_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	var pre_vy: float = velocity.y if is_finite(velocity.y) else 0.0
	var frozen_scale: float = brittle_frozen_speed_scale if is_finite(brittle_frozen_speed_scale) else 0.0
	var frozen_locked: bool = is_brittle_frozen() and frozen_scale <= 0.0

	if not is_dead:
		if _state == DroneState.EMP_CRASH:
			velocity.y = minf(velocity.y, 0.0)
			if is_on_floor() and not _is_on_crash_surface():
				var safe_g_air: float = maxf(0.0, gravity_mps2) if is_finite(gravity_mps2) else 24.0
				velocity.y = maxf(velocity.y - safe_g_air * dt, -40.0)
			if is_finite(velocity.y):
				_emp_peak_fall_speed = maxf(_emp_peak_fall_speed, -velocity.y)
		if frozen_locked:
			if not use_gravity:
				velocity = Vector3.ZERO
			else:
				velocity.x = 0.0
				velocity.z = 0.0
		# Symmetric horizontal de-stacking ONLY when another live PanopticonDrone intersects our body box.
		if is_inside_tree() and _state != DroneState.EMP_GROUNDED and (_state == DroneState.EMP_CRASH or not frozen_locked):
			var overlap_push: Vector3 = _compute_overlapping_drone_separation(pre_pos)
			if overlap_push != Vector3.ZERO:
				velocity.x = overlap_push.x
				velocity.z = overlap_push.z
		pre_vy = velocity.y if is_finite(velocity.y) else 0.0

	super._physics_process(dt)
	if is_dead or is_queued_for_deletion():
		return

	# Keep CharacterBody3D root yaw-only so BoxShape3D floor contacts stay crisp during EMP_CRASH.
	rotation.x = 0.0
	rotation.z = 0.0
	if not is_finite(rotation.y):
		rotation.y = 0.0

	# Clamp spurious Jolt ceiling/wall kinematic velocity spikes from overlapping bodies.
	if _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED:
		velocity.y = minf(velocity.y, 0.0)
	elif frozen_locked and not use_gravity:
		velocity = Vector3.ZERO
	elif not use_gravity:
		var max_hover_spd: float = maxf(get_effective_move_speed(), 9.0)
		var min_step_vy: float = maxf(-9.0, minf(pre_vy, 0.0) - 30.0 * dt)
		var max_step_vy: float = minf(9.0, maxf(pre_vy, 0.0) + 30.0 * dt)
		velocity.y = clampf(velocity.y, min_step_vy, max_step_vy)
		velocity = _clamp_3d_speed(velocity, max_hover_spd)

	var hit_static_floor_guard: bool = false
	if is_inside_tree():
		var post_pos: Vector3 = sanitize_vec3(global_position)
		var dy: float = post_pos.y - pre_pos.y
		if dy > 0.0:
			var static_floor_up: float = _sample_static_floor_y(post_pos, pre_pos.y)
			var floor_rest_up: float = (static_floor_up + BODY_BOTTOM_CLEARANCE_M) if is_finite(static_floor_up) else -INF
			if _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED or (frozen_locked and not use_gravity):
				# Block Jolt's co-located +0.36 m/tick penetration-recovery elevator while preserving static floor clearance
				# and tiny (<= 0.05 m) surface-settle adjustments on valid crash supports.
				var settle_margin: float = 0.05 if (_state == DroneState.EMP_GROUNDED and _is_on_crash_surface()) else 0.0
				var max_up_y: float = maxf(pre_pos.y + settle_margin, floor_rest_up)
				if post_pos.y > max_up_y:
					global_position.y = max_up_y
					_last_safe_position = global_position
			else:
				var cmd_vy_up: float = maxf(0.0, maxf(pre_vy, velocity.y if is_finite(velocity.y) else 0.0))
				var max_hover_up_y: float = maxf(pre_pos.y + cmd_vy_up * dt + 0.05, floor_rest_up)
				if post_pos.y > max_hover_up_y:
					global_position.y = max_hover_up_y
					_last_safe_position = global_position
		elif dy < 0.0:
			var static_floor_dn: float = _sample_static_floor_y(post_pos, pre_pos.y)
			if is_finite(static_floor_dn):
				var floor_rest_dn: float = static_floor_dn + BODY_BOTTOM_CLEARANCE_M
				if pre_pos.y >= floor_rest_dn - 0.15 and post_pos.y < floor_rest_dn - 0.02:
					global_position.y = floor_rest_dn
					if velocity.y < 0.0:
						velocity.y = 0.0
					_last_safe_position = global_position
					hit_static_floor_guard = true

	if _state == DroneState.EMP_CRASH:
		if (_is_on_crash_surface() or hit_static_floor_guard) and not _crash_impact_applied:
			_handle_crash_floor_impact()
			if is_dead or is_queued_for_deletion():
				return
		else:
			_step_crash_tumble(dt)

	if (_state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED) and not is_emp_stunned():
		_begin_emp_recovery()

	if _state == DroneState.RECOVERING and not _is_on_crash_surface():
		_crash_impact_applied = false

	_update_rotors(dt)
	_update_banking(dt)
	_update_spotlight_visuals(dt)


func _ai_tick(delta: float, target: Node3D) -> void:
	if is_dead:
		return

	# On the exact tick emp_stun_timer hits 0.0, EnemyBase invokes _ai_tick() before post-super runs.
	if _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED:
		if _state == DroneState.EMP_CRASH and _is_on_crash_surface() and not _crash_impact_applied:
			_handle_crash_floor_impact()
			if is_dead:
				return
		_begin_emp_recovery()

	if _state == DroneState.RECOVERING:
		_tick_recovering(delta, target)
		return

	use_gravity = false
	var my_pos: Vector3 = sanitize_vec3(global_position)
	_bob_phase = wrapf(_bob_phase + delta * 1.9, 0.0, TAU)
	_scan_phase = wrapf(_scan_phase + delta * 1.15, 0.0, TAU)

	if target == null or not is_instance_valid(target) or is_blinded():
		_tick_patrol(delta, my_pos)
		return

	_tick_combat_hover(delta, target, my_pos)


# ==============================================================================
# 3D Hover Pursuit, Orbit, Spotlight Lock & Rapid Laser Bursts
# ==============================================================================

func _tick_patrol(delta: float, my_pos: Vector3) -> void:
	_state = DroneState.PATROL
	_burst_shots_remaining = 0
	_has_spotlight_target = false

	var eff_speed: float = get_effective_move_speed()
	var desired_vel := Vector3.ZERO
	var desired_y: float = _compute_desired_hover_y(null, my_pos)

	if is_blinded():
		# Drift smoothly in place while blinded; never home or fire.
		desired_vel.x = 0.0
		desired_vel.z = 0.0
	else:
		var orbit_r: float = 4.5
		var patrol_target := Vector3(
			_anchor_pos.x + cos(_scan_phase * 0.45) * orbit_r,
			desired_y,
			_anchor_pos.z + sin(_scan_phase * 0.45) * orbit_r
		)
		var to_patrol := Vector3(patrol_target.x - my_pos.x, 0.0, patrol_target.z - my_pos.z)
		var p_dist: float = to_patrol.length()
		if p_dist > 0.4:
			var p_dir: Vector3 = to_patrol / p_dist
			var patrol_spd: float = minf(eff_speed * 0.45, p_dist * 1.8)
			desired_vel.x = p_dir.x * patrol_spd
			desired_vel.z = p_dir.z * patrol_spd
			safe_look_at_horizontal(patrol_target, delta, 4.0)

	desired_vel.y = clampf((desired_y - my_pos.y) * 2.4, -6.0, 6.0)
	desired_vel = _apply_ceiling_guard(my_pos, desired_vel)
	desired_vel = _clamp_3d_speed(desired_vel, eff_speed)
	velocity = velocity.move_toward(desired_vel, 18.0 * delta)


func _tick_combat_hover(delta: float, target: Node3D, my_pos: Vector3) -> void:
	var target_pos: Vector3 = sanitize_vec3(target.global_position)
	var aim_pos: Vector3 = _get_target_aim_position(target)
	_spotlight_target_world = aim_pos
	_has_spotlight_target = true

	safe_look_at_horizontal(target_pos, delta, 7.5)

	_orbit_flip_timer -= delta
	if _orbit_flip_timer <= 0.0:
		_orbit_dir = -_orbit_dir
		_orbit_flip_timer = 4.5 + absf(_next_lcg_signed()) * 3.0

	var flat_to := Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
	var horiz_dist: float = flat_to.length()
	var radial_dir: Vector3 = (flat_to / horiz_dist) if horiz_dist > 1e-4 else Vector3.FORWARD
	var tangent_dir := Vector3(-radial_dir.z * _orbit_dir, 0.0, radial_dir.x * _orbit_dir)

	var eff_speed: float = get_effective_move_speed()
	var desired_horiz := Vector3.ZERO

	if horiz_dist > ORBIT_MAX_RANGE_M:
		_state = DroneState.PURSUIT
		var weave: float = sin(_bob_phase * 0.85) * 0.28
		desired_horiz = (radial_dir + tangent_dir * weave).normalized() * eff_speed
	elif horiz_dist < ORBIT_MIN_RANGE_M:
		_state = DroneState.ORBIT
		var retreat_dir: Vector3 = (-radial_dir * 0.72 + tangent_dir * 0.69).normalized()
		desired_horiz = retreat_dir * (eff_speed * 0.82)
	else:
		_state = DroneState.ORBIT
		var pref_r: float = clampf(preferred_range if is_finite(preferred_range) else 16.0, ORBIT_MIN_RANGE_M, ORBIT_MAX_RANGE_M)
		var radial_corr: float = clampf((horiz_dist - pref_r) * 0.35, -0.5, 0.5)
		var orbit_vec: Vector3 = (tangent_dir * 0.92 + radial_dir * radial_corr)
		if orbit_vec.length_squared() > 1e-6:
			desired_horiz = orbit_vec.normalized() * (eff_speed * 0.78)

	var desired_y: float = _compute_desired_hover_y(target, my_pos)
	var desired_vy: float = clampf((desired_y - my_pos.y) * 2.8, -8.0, 8.0)

	var desired_vel := Vector3(desired_horiz.x, desired_vy, desired_horiz.z)
	desired_vel = _apply_ceiling_guard(my_pos, desired_vel)
	desired_vel = _clamp_3d_speed(desired_vel, eff_speed)
	velocity = velocity.move_toward(desired_vel, 24.0 * delta)

	var dist_3d: float = my_pos.distance_to(target_pos)
	_tick_laser_burst(delta, target, aim_pos, dist_3d)


func _tick_recovering(delta: float, target: Node3D) -> void:
	use_gravity = false
	_burst_shots_remaining = 0
	_has_spotlight_target = false
	_recovery_timer = maxf(0.0, _recovery_timer - delta)

	var my_pos: Vector3 = sanitize_vec3(global_position)
	var desired_y: float = _compute_desired_hover_y(target, my_pos)
	var climb_vy: float = clampf((desired_y - my_pos.y) * 2.6, 2.5, 8.5)
	if my_pos.y >= desired_y - 0.35:
		climb_vy = clampf((desired_y - my_pos.y) * 2.2, -3.0, 3.0)

	var desired_vel := Vector3(0.0, climb_vy, 0.0)
	desired_vel = _apply_ceiling_guard(my_pos, desired_vel)
	velocity = velocity.move_toward(desired_vel, 18.0 * delta)

	if _recovery_timer <= 0.0:
		_state = DroneState.PURSUIT if (target != null and is_instance_valid(target) and not is_blinded()) else DroneState.PATROL


func _compute_desired_hover_y(target: Node3D, my_pos: Vector3) -> float:
	var min_alt: float = maxf(1.5, hover_altitude_min if is_finite(hover_altitude_min) else 5.5)
	var max_alt: float = maxf(min_alt + 0.5, hover_altitude_max if is_finite(hover_altitude_max) else 8.0)
	var nom_alt: float = clampf(hover_altitude_nominal if is_finite(hover_altitude_nominal) else 6.5, min_alt, max_alt)
	var bob_amp: float = minf(0.65, (max_alt - min_alt) * 0.32)
	var alt_offset: float = clampf(nom_alt + sin(_bob_phase) * bob_amp, min_alt, max_alt)

	var floor_y: float = _sample_ground_y(my_pos)
	var has_floor: bool = is_finite(floor_y)
	var base_ref_y: float = _anchor_pos.y

	if target != null and is_instance_valid(target) and target.global_position.is_finite():
		var target_y: float = target.global_position.y
		base_ref_y = maxf(target_y, floor_y) if has_floor else target_y
		return base_ref_y + alt_offset

	if has_floor:
		return floor_y + alt_offset

	var anchor_target_y: float = _anchor_pos.y
	if anchor_target_y < min_alt:
		anchor_target_y = min_alt
	return anchor_target_y + sin(_bob_phase) * bob_amp


func _sample_ground_y(my_pos: Vector3) -> float:
	if not is_inside_tree():
		return NAN
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return NAN
	var from_p: Vector3 = my_pos + Vector3(0.0, 0.25, 0.0)
	var to_p: Vector3 = my_pos - Vector3(0.0, FLOOR_SAMPLE_DEPTH_M, 0.0)
	var query := PhysicsLayersScript.make_ray_query(
		from_p,
		to_p,
		PhysicsLayersScript.WORLD_STATIC,
		_collect_self_rids(),
		false,
		true
	)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var hit_p: Variant = hit.get("position", null)
	if hit_p is Vector3 and (hit_p as Vector3).is_finite():
		return (hit_p as Vector3).y
	return NAN


func _apply_ceiling_guard(my_pos: Vector3, desired_vel: Vector3) -> Vector3:
	if desired_vel.y <= 0.0 or not is_inside_tree():
		return desired_vel
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return desired_vel
	var query := PhysicsLayersScript.make_ray_query(
		my_pos,
		my_pos + Vector3(0.0, CEILING_CLEARANCE_M, 0.0),
		PhysicsLayersScript.WORLD_STATIC,
		_collect_self_rids(),
		false,
		true
	)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		desired_vel.y = minf(desired_vel.y, -1.0)
	return desired_vel


func _tick_laser_burst(delta: float, target: Node3D, aim_pos: Vector3, dist_3d: float) -> void:
	if is_blinded() or is_dead or _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED or _state == DroneState.RECOVERING:
		_burst_shots_remaining = 0
		return

	if _burst_shots_remaining > 0:
		_burst_shot_timer -= delta
		if _burst_shot_timer <= 0.0:
			_fire_laser_bolt(target, aim_pos)
			_burst_shots_remaining -= 1
			if _burst_shots_remaining > 0:
				_burst_shot_timer = BURST_SHOT_INTERVAL_SEC
			else:
				_burst_cooldown_timer = BURST_COOLDOWN_SEC
		return

	if _burst_cooldown_timer > 0.0:
		_burst_cooldown_timer = maxf(0.0, _burst_cooldown_timer - delta)
		return

	if dist_3d <= FIRE_MAX_RANGE_M:
		var eye_pos: Vector3 = get_eye_position()
		if _has_static_los(eye_pos, aim_pos):
			_burst_shots_remaining = BURST_SHOT_COUNT
			_burst_shot_timer = 0.0


func _fire_laser_bolt(target: Node3D, aim_pos: Vector3) -> void:
	var muzzle_pos: Vector3 = get_muzzle_position()
	var base_dir: Vector3 = safe_direction_to(muzzle_pos, aim_pos)
	if base_dir == Vector3.ZERO:
		base_dir = sanitize_vec3(-global_basis.z)
		if base_dir.length_squared() <= 1e-6:
			base_dir = Vector3.FORWARD
		else:
			base_dir = base_dir.normalized()

	var shot_dir: Vector3 = _apply_deterministic_spread(base_dir, LASER_SPREAD_RAD)
	var is_frenzied: bool = get_projectile_is_player_faction()
	var bolt_color: Color = COLOR_LASER_FRENZY if is_frenzied else COLOR_LASER_HOSTILE

	var pm: Node = get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		pm.call(
			&"spawn_projectile",
			muzzle_pos,
			shot_dir,
			LASER_SPEED_MPS,
			LASER_DAMAGE,
			self,
			is_frenzied,
			&"plasma",
			{
				"color": bolt_color,
				"scale": 0.85,
				"lifetime_sec": LASER_LIFETIME_SEC,
				"gravity": 0.0,
				"hit_enemies": is_frenzied,
			}
		)
	else:
		_fire_standalone_laser_fallback(muzzle_pos, shot_dir, target, aim_pos, is_frenzied)

	_play_sfx_3d(&"sfx_plasma_bolt", muzzle_pos, -5.0)


func _fire_standalone_laser_fallback(
	muzzle_pos: Vector3,
	shot_dir: Vector3,
	target: Node3D,
	aim_pos: Vector3,
	is_frenzied: bool
) -> void:
	var hit_damageable: bool = false
	var blocked_by_static: bool = false
	var target_dist_sq: float = muzzle_pos.distance_squared_to(aim_pos)
	var world: World3D = get_world_3d() if is_inside_tree() else null
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state if world != null else null
	if space_state != null:
		var mask_bits: int = PhysicsLayersScript.MASK_PROJ_PLAYER if is_frenzied else PhysicsLayersScript.MASK_PROJ_ENEMY
		var query := PhysicsLayersScript.make_ray_query(
			muzzle_pos,
			muzzle_pos + shot_dir * FIRE_MAX_RANGE_M,
			mask_bits,
			_collect_self_rids(),
			is_frenzied,
			true
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			var collider_var: Variant = hit.get("collider", null)
			var hit_pos: Vector3 = sanitize_vec3(hit.get("position", aim_pos) as Vector3)
			if collider_var is Node and is_instance_valid(collider_var):
				var col_node: Node = collider_var as Node
				var dmg_target: Node = _resolve_damage_owner(col_node)
				if dmg_target != null and dmg_target != self:
					hit_damageable = true
					var is_wp: bool = col_node.is_in_group(&"weakpoint") or bool(col_node.get_meta(&"is_weakpoint", false))
					if is_wp and col_node is Area3D and dmg_target.has_method(&"apply_weakpoint_damage"):
						dmg_target.call(&"apply_weakpoint_damage", LASER_DAMAGE, col_node, hit_pos, self, &"plasma")
					elif dmg_target.has_method(&"apply_damage"):
						dmg_target.call(&"apply_damage", LASER_DAMAGE, hit_pos, self, &"plasma", is_wp)
					elif dmg_target.is_in_group(&"player"):
						var gs: Node = _game_state()
						if gs != null and gs.has_method(&"apply_player_damage"):
							gs.call(&"apply_player_damage", LASER_DAMAGE, hit_pos)
				elif muzzle_pos.distance_squared_to(hit_pos) < maxf(0.0, target_dist_sq - 0.05):
					blocked_by_static = true

	if not hit_damageable and not blocked_by_static and target != null and is_instance_valid(target):
		if muzzle_pos.distance_to(aim_pos) <= FIRE_MAX_RANGE_M and _has_static_los(muzzle_pos, aim_pos):
			if target.has_method(&"apply_damage"):
				target.call(&"apply_damage", LASER_DAMAGE, aim_pos, self, &"plasma", false)
			elif target.is_in_group(&"player"):
				var gs_fb: Node = _game_state()
				if gs_fb != null and gs_fb.has_method(&"apply_player_damage"):
					gs_fb.call(&"apply_player_damage", LASER_DAMAGE, aim_pos)


# ==============================================================================
# EMP Crash, Floor Impact & Recovery Mechanics
# ==============================================================================

func _on_emp_stunned(_duration_sec: float, source: Node) -> void:
	if is_dead:
		return
	# EMP overload collapses the deflector shield immediately.
	shield = 0.0
	_emp_source_ref = weakref(source) if (source != null and is_instance_valid(source)) else null
	use_gravity = true
	_burst_shots_remaining = 0
	_has_spotlight_target = false

	if _state != DroneState.EMP_CRASH and _state != DroneState.EMP_GROUNDED:
		var my_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
		var floor_y: float = _sample_ground_y(my_pos)
		var near_ground: bool = _is_on_crash_surface() or (is_finite(floor_y) and (my_pos.y - floor_y) <= EMP_GROUND_CLEARANCE_M)
		if near_ground:
			_state = DroneState.EMP_GROUNDED
			_crash_impact_applied = true
			_emp_fall_start_y = my_pos.y
			_emp_peak_fall_speed = 0.0
			_tumble_pitch_rate = 0.0
			_tumble_roll_rate = 0.0
		else:
			_state = DroneState.EMP_CRASH
			_crash_impact_applied = false
			_emp_fall_start_y = my_pos.y
			_emp_peak_fall_speed = 0.0
			_emp_flicker_timer = 0.45
			velocity.y = minf(velocity.y, EMP_ROTOR_STALL_PLUNGE_MPS)
			_tumble_pitch_rate = 3.2
			_tumble_roll_rate = 4.6 * _orbit_dir
	elif _state == DroneState.EMP_CRASH:
		_emp_flicker_timer = maxf(_emp_flicker_timer, 0.25)


func _sample_static_floor_y(pos: Vector3, ref_y: float) -> float:
	if not is_inside_tree():
		return NAN
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return NAN
	var from_p := Vector3(pos.x, ref_y + 0.25, pos.z)
	var to_p := Vector3(pos.x, minf(ref_y, pos.y) - 2.0, pos.z)
	var query := PhysicsLayersScript.make_ray_query(
		from_p,
		to_p,
		PhysicsLayersScript.WORLD_STATIC,
		_collect_self_rids(),
		false,
		true
	)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return NAN
	var hit_p: Variant = hit.get("position", null)
	if hit_p is Vector3 and (hit_p as Vector3).is_finite():
		return (hit_p as Vector3).y
	return NAN


func _compute_overlapping_drone_separation(my_pos: Vector3) -> Vector3:
	if not is_inside_tree():
		return Vector3.ZERO
	var tree: SceneTree = get_tree()
	if tree == null:
		return Vector3.ZERO
	var push := Vector3.ZERO
	var my_id: int = get_instance_id()
	var xz_r_sq: float = DRONE_OVERLAP_XZ_M * DRONE_OVERLAP_XZ_M
	for node: Node in tree.get_nodes_in_group(&"enemies"):
		if node == self or not is_instance_valid(node) or not (node is Node3D):
			continue
		if not ("enemy_type" in node) or StringName(node.get("enemy_type")) != SchemasScript.ENEMY_VALKYRIE_DRONE:
			continue
		if "is_dead" in node and bool(node.get("is_dead")):
			continue
		var other: Node3D = node as Node3D
		if not other.global_position.is_finite():
			continue
		var o_pos: Vector3 = other.global_position
		if absf(my_pos.y - o_pos.y) > DRONE_OVERLAP_Y_M:
			continue
		var diff := Vector3(my_pos.x - o_pos.x, 0.0, my_pos.z - o_pos.z)
		var dist_sq: float = diff.length_squared()
		if dist_sq >= xz_r_sq:
			continue
		if dist_sq <= 1e-6:
			var other_id: int = other.get_instance_id()
			var lo_id: int = mini(my_id, other_id)
			var hi_id: int = maxi(my_id, other_id)
			var hash_deg: int = posmod((lo_id % 360) * 37 + (hi_id % 360) * 17, 360)
			var angle: float = float(hash_deg) * (TAU / 360.0)
			if my_id < other_id:
				angle += PI
			push += Vector3(cos(angle), 0.0, sin(angle)) * DRONE_OVERLAP_SEPARATION_MPS
		else:
			var dist: float = sqrt(dist_sq)
			var weight: float = maxf(0.35, (DRONE_OVERLAP_XZ_M - dist) / DRONE_OVERLAP_XZ_M)
			push += (diff / dist) * (weight * DRONE_OVERLAP_SEPARATION_MPS)
	if push.length_squared() > DRONE_OVERLAP_SEPARATION_MPS * DRONE_OVERLAP_SEPARATION_MPS:
		push = push.normalized() * DRONE_OVERLAP_SEPARATION_MPS
	return sanitize_vec3(push)


func _is_on_crash_surface() -> bool:
	if not is_on_floor():
		return false
	var slide_count: int = get_slide_collision_count()
	for i: int in range(slide_count):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col == null:
			continue
		var n: Vector3 = col.get_normal()
		if not n.is_finite() or n.y < 0.5:
			continue
		var collider: Object = col.get_collider()
		if collider == null or not is_instance_valid(collider):
			continue
		if collider is CollisionObject3D:
			var co: CollisionObject3D = collider as CollisionObject3D
			var solid_mask: int = PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS
			if (co.collision_layer & solid_mask) != 0:
				return true
		if collider is CharacterBody3D:
			var cb: CharacterBody3D = collider as CharacterBody3D
			if cb.has_method(&"get_drone_state"):
				if int(cb.call(&"get_drone_state")) == DroneState.EMP_GROUNDED:
					return true
				continue
			if cb.is_on_floor():
				return true
	var my_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	var floor_y: float = _sample_ground_y(my_pos)
	if is_finite(floor_y) and (my_pos.y - floor_y) <= 0.35:
		return true
	return false


func _handle_crash_floor_impact() -> void:
	if _crash_impact_applied or is_dead:
		return
	var impact_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	var fall_drop: float = (_emp_fall_start_y - impact_pos.y) if is_finite(_emp_fall_start_y) else 0.0
	var significant_impact: bool = (fall_drop >= EMP_CRASH_MIN_DROP_M) or (_emp_peak_fall_speed >= EMP_CRASH_MIN_FALL_SPEED_MPS)

	_crash_impact_applied = true
	_emp_peak_fall_speed = 0.0
	_state = DroneState.EMP_GROUNDED
	_tumble_pitch_rate = 0.0
	_tumble_roll_rate = 0.0
	velocity.x *= 0.25
	velocity.z *= 0.25
	velocity.y = 0.0

	if not significant_impact:
		return

	_has_crashed_on_emp = true
	_play_sfx_3d(&"sfx_explosion", impact_pos, 0.0)

	var emp_source: Node = null
	if _emp_source_ref != null:
		var src_v: Variant = _emp_source_ref.get_ref()
		if src_v is Node and is_instance_valid(src_v):
			emp_source = src_v as Node

	var impact_dmg: float = maxf(0.0, crash_impact_damage if is_finite(crash_impact_damage) else 30.0)
	if impact_dmg > 0.0:
		apply_damage(impact_dmg, impact_pos, emp_source, &"ram", false)


func _begin_emp_recovery() -> void:
	if is_dead:
		return
	_state = DroneState.RECOVERING
	use_gravity = false
	_recovery_timer = RECOVERY_DURATION_SEC
	_emp_peak_fall_speed = 0.0
	_tumble_pitch_rate = 0.0
	_tumble_roll_rate = 0.0
	if not _is_on_crash_surface():
		_crash_impact_applied = false


func _step_crash_tumble(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	visual_root.rotation.x = wrapf(visual_root.rotation.x + _tumble_pitch_rate * dt, -PI, PI)
	visual_root.rotation.z = wrapf(visual_root.rotation.z + _tumble_roll_rate * dt, -PI, PI)


# ==============================================================================
# Rotor Spin, Hover Banking & Volumetric Spotlight Beam
# ==============================================================================

func _compact_rotors() -> void:
	var count: int = mini(_rotor_nodes.size(), _rotor_signs.size())
	var needs_compact: bool = _rotor_nodes.size() != _rotor_signs.size()
	if not needs_compact:
		for i: int in range(count):
			var r: Node3D = _rotor_nodes[i]
			if r == null or not is_instance_valid(r):
				needs_compact = true
				break
	if not needs_compact:
		return
	var valid_nodes: Array[Node3D] = []
	var valid_signs: Array[float] = []
	for i: int in range(count):
		var r: Node3D = _rotor_nodes[i]
		if r == null or not is_instance_valid(r):
			continue
		valid_nodes.append(r)
		valid_signs.append(_rotor_signs[i])
	_rotor_nodes = valid_nodes
	_rotor_signs = valid_signs


func _update_rotors(dt: float) -> void:
	_compact_rotors()
	if _rotor_nodes.is_empty():
		return

	if is_dead or is_brittle_frozen() or _state == DroneState.EMP_GROUNDED or _state == DroneState.DEAD:
		_rotor_spin_speed = 0.0
		return

	var target_speed: float = ROTOR_MAX_SPIN_RAD_S
	if is_emp_stunned() or _state == DroneState.EMP_CRASH:
		target_speed = 0.0
	elif _state == DroneState.RECOVERING:
		var ramp_t: float = 1.0 - clampf(_recovery_timer / RECOVERY_DURATION_SEC, 0.0, 1.0)
		target_speed = lerpf(8.0, ROTOR_MAX_SPIN_RAD_S, ramp_t)

	var accel: float = 72.0 if target_speed <= 0.0 else 36.0
	_rotor_spin_speed = move_toward(_rotor_spin_speed, target_speed, accel * dt)
	if _rotor_spin_speed <= 1e-4:
		return

	var count: int = mini(_rotor_nodes.size(), _rotor_signs.size())
	for i: int in range(count):
		var rotor: Node3D = _rotor_nodes[i]
		if rotor == null or not is_instance_valid(rotor):
			continue
		var next_y: float = wrapf(rotor.rotation.y + _rotor_signs[i] * _rotor_spin_speed * dt, -PI, PI)
		if is_finite(next_y):
			rotor.rotation.y = next_y


func _update_banking(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	if _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED or _state == DroneState.DEAD:
		return

	var target_pitch: float = 0.0
	var target_roll: float = 0.0
	if _state != DroneState.RECOVERING and not is_brittle_frozen() and is_inside_tree():
		var local_vel: Vector3 = global_basis.inverse() * sanitize_vec3(velocity)
		target_pitch = clampf(local_vel.z * 0.018, -BANK_MAX_RAD, BANK_MAX_RAD)
		target_roll = clampf(-local_vel.x * 0.022, -BANK_MAX_RAD, BANK_MAX_RAD)

	var weight: float = clampf(6.5 * dt, 0.0, 1.0)
	visual_root.rotation.x = lerp_angle(visual_root.rotation.x, target_pitch, weight)
	visual_root.rotation.z = lerp_angle(visual_root.rotation.z, target_roll, weight)


func _update_spotlight_visuals(dt: float) -> void:
	if _spotlight_cone == null or not is_instance_valid(_spotlight_cone):
		return

	if is_dead or _state == DroneState.DEAD:
		_spotlight_cone.visible = false
		return

	# EMP crash / grounded: brief power-loss flicker then extinguish spotlight.
	if _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED or is_emp_stunned():
		if _state == DroneState.EMP_CRASH and _emp_flicker_timer > 0.0:
			_emp_flicker_timer = maxf(0.0, _emp_flicker_timer - dt)
			_spotlight_cone.visible = sin(_emp_flicker_timer * 52.0) > 0.15
		else:
			_spotlight_cone.visible = false
		return

	# Freeze beam pose & color cleanly while BRITTLE_FROZEN.
	if is_brittle_frozen():
		return

	_spotlight_cone.visible = true

	var target_alert: float = 1.0 if (_has_spotlight_target and not is_blinded() and _state != DroneState.RECOVERING) else 0.0
	_alert_blend = move_toward(_alert_blend, target_alert, 3.2 * dt)

	var recover_scale: float = 1.0
	if _state == DroneState.RECOVERING:
		recover_scale = clampf(1.0 - (_recovery_timer / RECOVERY_DURATION_SEC), 0.15, 1.0)

	_apply_spotlight_material_state(_alert_blend, recover_scale)
	_aim_spotlight_cone(dt)


func _apply_spotlight_material_state(alert_t: float, energy_scale: float) -> void:
	var t: float = clampf(alert_t, 0.0, 1.0)
	var e_scale: float = clampf(energy_scale, 0.0, 1.0)

	if _using_volumetric_beam_shader and _spotlight_material is ShaderMaterial:
		var smat: ShaderMaterial = _spotlight_material as ShaderMaterial
		var beam_col: Color = BEAM_COLOR_PATROL.lerp(BEAM_COLOR_LOCKED, t)
		beam_col.a *= e_scale
		var beam_energy: float = lerpf(BEAM_ENERGY_PATROL, BEAM_ENERGY_LOCKED, t) * e_scale
		var edge_soft: float = maxf(2.6, lerpf(BEAM_EDGE_SOFTNESS_PATROL, BEAM_EDGE_SOFTNESS_LOCKED, t))
		smat.set_shader_parameter(&"beam_color", beam_col)
		smat.set_shader_parameter(&"beam_energy", beam_energy)
		smat.set_shader_parameter(&"edge_softness", edge_soft)
		smat.set_shader_parameter(&"near_camera_fade", BEAM_NEAR_CAMERA_FADE)
		smat.set_shader_parameter(&"soft_depth_fade", BEAM_SOFT_DEPTH_FADE)
	elif _spotlight_material is StandardMaterial3D:
		var std_mat: StandardMaterial3D = _spotlight_material as StandardMaterial3D
		var fb_col: Color = FALLBACK_COLOR_PATROL.lerp(FALLBACK_COLOR_LOCKED, t)
		fb_col.a = minf(0.14, fb_col.a * e_scale)
		std_mat.albedo_color = fb_col


func _aim_spotlight_cone(dt: float) -> void:
	if _spotlight_cone == null or not is_instance_valid(_spotlight_cone):
		return
	var parent_3d: Node3D = _spotlight_cone.get_parent() as Node3D
	if parent_3d == null or not parent_3d.is_inside_tree():
		return

	var local_dir := Vector3(0.0, -0.927, -0.375)
	if _has_spotlight_target and not is_blinded() and _state != DroneState.RECOVERING and _spotlight_cone.is_inside_tree():
		var world_dir: Vector3 = safe_direction_to(_spotlight_cone.global_position, _spotlight_target_world)
		if world_dir != Vector3.ZERO:
			var local_raw: Vector3 = parent_3d.global_basis.inverse() * world_dir
			if local_raw.is_finite() and local_raw.length_squared() > 1e-6:
				local_dir = local_raw.normalized()
	else:
		# Smooth sinusoidal Old Gold searchlight sweep when patrolling or blinded.
		var sweep_x: float = sin(_scan_phase) * 0.34
		var sweep_z: float = -0.38 + cos(_scan_phase * 0.7) * 0.12
		local_dir = Vector3(sweep_x, -0.92, sweep_z).normalized()

	# Keep spotlight aimed downward from the under-belly gimbal without clipping upward through the chassis.
	local_dir.y = minf(local_dir.y, -0.15)
	if local_dir.length_squared() <= 1e-6 or not local_dir.is_finite():
		local_dir = Vector3(0.0, -0.927, -0.375)
	else:
		local_dir = local_dir.normalized()

	var target_basis: Basis = _build_cone_aim_basis(local_dir, _cone_axis_is_neg_y)
	var raw_basis: Basis = _spotlight_cone.transform.basis
	var next_rot: Basis = target_basis
	if _has_valid_positive_basis(raw_basis):
		var cur_basis: Basis = raw_basis.orthonormalized()
		if _is_valid_rotation_basis(cur_basis):
			var weight: float = clampf(7.5 * dt, 0.0, 1.0)
			next_rot = cur_basis.slerp(target_basis, weight).orthonormalized()

	if _spotlight_base_scale != Vector3.ONE:
		_spotlight_cone.transform.basis = next_rot.scaled_local(_spotlight_base_scale)
	else:
		_spotlight_cone.transform.basis = next_rot


static func _extract_positive_scale(b: Basis) -> Vector3:
	if not b.x.is_finite() or not b.y.is_finite() or not b.z.is_finite():
		return Vector3.ONE
	var det: float = b.determinant()
	if not is_finite(det) or absf(det) > 1e9:
		return Vector3.ONE
	var sx: float = b.x.length()
	var sy: float = b.y.length()
	var sz: float = b.z.length()
	if not is_finite(sx) or not is_finite(sy) or not is_finite(sz):
		return Vector3.ONE
	if sx < 1e-4 or sy < 1e-4 or sz < 1e-4 or sx > 1000.0 or sy > 1000.0 or sz > 1000.0:
		return Vector3.ONE
	if is_equal_approx(sx, 1.0) and is_equal_approx(sy, 1.0) and is_equal_approx(sz, 1.0):
		return Vector3.ONE
	return Vector3(maxf(sx, 0.01), maxf(sy, 0.01), maxf(sz, 0.01))


static func _has_valid_positive_basis(b: Basis) -> bool:
	if not b.x.is_finite() or not b.y.is_finite() or not b.z.is_finite():
		return false
	var lx_sq: float = b.x.length_squared()
	var ly_sq: float = b.y.length_squared()
	var lz_sq: float = b.z.length_squared()
	if (
		not is_finite(lx_sq)
		or not is_finite(ly_sq)
		or not is_finite(lz_sq)
		or lx_sq <= 1e-8
		or ly_sq <= 1e-8
		or lz_sq <= 1e-8
		or lx_sq > 1e6
		or ly_sq > 1e6
		or lz_sq > 1e6
	):
		return false
	var det: float = b.determinant()
	return is_finite(det) and det > 1e-8 and det <= 1e9


static func _is_valid_rotation_basis(b: Basis) -> bool:
	if not b.x.is_finite() or not b.y.is_finite() or not b.z.is_finite():
		return false
	var det: float = b.determinant()
	return is_finite(det) and det > 0.5 and det < 1.5


static func _build_cone_aim_basis(local_dir: Vector3, axis_is_neg_y: bool) -> Basis:
	var dir: Vector3 = local_dir.normalized() if local_dir.length_squared() > 1e-8 else Vector3(0.0, -1.0, 0.0)
	if axis_is_neg_y:
		# Procedural SpotlightCone extends along local -Y -> map local (0, -1, 0) to +dir => y_axis = -dir.
		# Since downward cone clamping keeps y_axis.y >= 0.15, |y_axis.z| <= 0.9887 < 0.995 everywhere,
		# keeping UV.x azimuth continuous with zero roll-flip discontinuities.
		var y_axis: Vector3 = -dir
		var ref: Vector3 = Vector3.BACK if absf(y_axis.dot(Vector3.BACK)) < 0.995 else Vector3.RIGHT
		var x_axis: Vector3 = y_axis.cross(ref).normalized()
		var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
		return Basis(x_axis, y_axis, z_axis).orthonormalized()

	# Fallback for -Z-oriented .glb spotlight cones -> map local (0, 0, -1) to +dir => z_axis = -dir.
	var z_axis_alt: Vector3 = -dir
	var ref_alt: Vector3 = Vector3.UP if absf(z_axis_alt.dot(Vector3.UP)) < 0.995 else Vector3.RIGHT
	var x_axis_alt: Vector3 = ref_alt.cross(z_axis_alt).normalized()
	var y_axis_alt: Vector3 = z_axis_alt.cross(x_axis_alt).normalized()
	return Basis(x_axis_alt, y_axis_alt, z_axis_alt).orthonormalized()


# ==============================================================================
# Lifecycle Virtual Hook Overrides
# ==============================================================================

func _on_brittle_frozen_entered() -> void:
	_burst_shots_remaining = 0
	_rotor_spin_speed = 0.0
	if not use_gravity:
		velocity = Vector3.ZERO
	else:
		velocity.x = 0.0
		velocity.z = 0.0


func _on_blinded(_duration_sec: float, _source: Node) -> void:
	_burst_shots_remaining = 0
	_has_spotlight_target = false


func _on_iff_frenzy_entered(_duration_sec: float, _source: Node) -> void:
	_burst_shots_remaining = 0
	_burst_cooldown_timer = minf(_burst_cooldown_timer, 0.15)


func _on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_state = DroneState.DEAD
	use_gravity = true
	_crash_impact_applied = true
	_rotor_spin_speed = 0.0
	_burst_shots_remaining = 0
	_has_spotlight_target = false
	_dead_fall_vy = minf(velocity.y, -2.0)
	_tumble_pitch_rate = 2.8
	_tumble_roll_rate = 3.6 * _orbit_dir
	if _spotlight_cone != null and is_instance_valid(_spotlight_cone):
		_spotlight_cone.visible = false


func _dead_physics_tick(delta: float) -> void:
	if not is_inside_tree():
		return
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var floor_y: float = _sample_ground_y(my_pos)
	var has_floor: bool = is_finite(floor_y)
	var rest_y: float = (floor_y + 0.22) if has_floor else -INF

	if not has_floor or my_pos.y > rest_y:
		var safe_g: float = maxf(0.0, gravity_mps2) if is_finite(gravity_mps2) else 24.0
		_dead_fall_vy = maxf(_dead_fall_vy - safe_g * delta, -40.0)
		var next_y: float = my_pos.y + _dead_fall_vy * delta
		if has_floor and next_y <= rest_y:
			next_y = rest_y
			_dead_fall_vy = 0.0
			_tumble_pitch_rate = 0.0
			_tumble_roll_rate = 0.0
		if is_finite(next_y):
			global_position.y = next_y
		_step_crash_tumble(delta)


# ==============================================================================
# Public Diagnostic / Inspection Helpers
# ==============================================================================

func get_drone_state() -> int:
	return _state


func get_drone_state_name() -> StringName:
	match _state:
		DroneState.PATROL:
			return &"patrol"
		DroneState.PURSUIT:
			return &"pursuit"
		DroneState.ORBIT:
			return &"orbit"
		DroneState.EMP_CRASH:
			return &"emp_crash"
		DroneState.EMP_GROUNDED:
			return &"emp_grounded"
		DroneState.RECOVERING:
			return &"recovering"
		DroneState.DEAD:
			return &"dead"
		_:
			return &"unknown"


func get_spotlight_cone() -> MeshInstance3D:
	return _spotlight_cone


func get_spotlight_material() -> Material:
	return _spotlight_material


func is_using_volumetric_beam_shader() -> bool:
	return _using_volumetric_beam_shader


func is_crashing() -> bool:
	return _state == DroneState.EMP_CRASH or _state == DroneState.EMP_GROUNDED


func has_crashed_on_emp() -> bool:
	return _has_crashed_on_emp


func get_rotor_count() -> int:
	_compact_rotors()
	return _rotor_nodes.size()


func get_weakpoint_area() -> Area3D:
	return _weakpoint_area


static func create_fallback_spotlight_material() -> StandardMaterial3D:
	var fb_mat := StandardMaterial3D.new()
	fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fb_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	fb_mat.cull_mode = BaseMaterial3D.CULL_BACK
	fb_mat.vertex_color_use_as_albedo = false
	fb_mat.albedo_color = FALLBACK_COLOR_PATROL
	return fb_mat


# ==============================================================================
# Internal Visual, Spotlight Shader, Socket & Utility Helpers
# ==============================================================================

func _ensure_socket(socket_name: StringName, fallback_offset: Vector3, meta_entries: Dictionary) -> Node3D:
	var existing: Node3D = get_socket(socket_name)
	if existing != null:
		return existing

	var marker := Marker3D.new()
	marker.name = String(socket_name)
	marker.position = fallback_offset
	for key: Variant in meta_entries.keys():
		marker.set_meta(StringName(key), meta_entries[key])

	var parent_node: Node = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self
	parent_node.add_child(marker)
	return marker


func _cache_rotors() -> void:
	_rotor_nodes.clear()
	_rotor_signs.clear()
	if visual_root == null or not is_instance_valid(visual_root):
		return

	var rotor_specs: Array = [
		["Rotor_FL", 1.0],
		["Rotor_FR", -1.0],
		["Rotor_RL", -1.0],
		["Rotor_RR", 1.0],
	]
	for spec_var: Variant in rotor_specs:
		var spec: Array = spec_var as Array
		var found: Node = visual_root.find_child(String(spec[0]), true, false)
		if found is Node3D:
			_rotor_nodes.append(found as Node3D)
			_rotor_signs.append(float(spec[1]))


func _setup_volumetric_spotlight_cone() -> void:
	_spotlight_cone = null
	_spotlight_material = null
	_spotlight_base_scale = Vector3.ONE
	_using_volumetric_beam_shader = false
	_cone_axis_is_neg_y = true

	var parent_node: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self
	var found: Node = parent_node.find_child("SpotlightCone", true, false)
	if found is MeshInstance3D:
		_spotlight_cone = found as MeshInstance3D
		if _spotlight_cone.mesh == null:
			var fb_cone: MeshInstance3D = _build_fallback_spotlight_cone()
			_spotlight_cone.mesh = fb_cone.mesh
			fb_cone.free()
	else:
		_spotlight_cone = _build_fallback_spotlight_cone()
		var sock_spot: Node3D = get_socket(&"Socket_Spotlight")
		if sock_spot != null:
			if sock_spot.position.is_finite():
				_spotlight_cone.position = sock_spot.position
			if sock_spot.rotation.is_finite():
				_spotlight_cone.rotation = sock_spot.rotation
		parent_node.add_child(_spotlight_cone)

	_spotlight_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spotlight_cone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var init_raw: Basis = _spotlight_cone.transform.basis
	_spotlight_base_scale = _extract_positive_scale(init_raw)
	var init_valid: bool = _has_valid_positive_basis(init_raw) and _is_valid_rotation_basis(init_raw.orthonormalized())
	if not init_valid:
		var reset_rot: Basis = Basis.from_euler(Vector3(deg_to_rad(22.0), 0.0, 0.0))
		if _spotlight_base_scale != Vector3.ONE:
			_spotlight_cone.transform.basis = reset_rot.scaled_local(_spotlight_base_scale)
		else:
			_spotlight_cone.transform.basis = reset_rot

	if _spotlight_cone.mesh != null:
		var aabb: AABB = _spotlight_cone.mesh.get_aabb()
		_cone_axis_is_neg_y = aabb.size.y >= aabb.size.z

	_spotlight_material = _build_spotlight_material(VOLUMETRIC_BEAM_SHADER_PATH)
	# Assign ONLY via per-instance material_override; NEVER mutate shared ArrayMesh surfaces!
	_spotlight_cone.material_override = _spotlight_material


func _build_spotlight_material(shader_path: String) -> Material:
	if not shader_path.is_empty() and ResourceLoader.exists(shader_path):
		var loaded: Resource = ResourceLoader.load(shader_path)
		if loaded is Shader:
			var smat := ShaderMaterial.new()
			smat.shader = loaded as Shader
			smat.set_shader_parameter(&"beam_color", BEAM_COLOR_PATROL)
			smat.set_shader_parameter(&"beam_energy", BEAM_ENERGY_PATROL)
			smat.set_shader_parameter(&"edge_softness", BEAM_EDGE_SOFTNESS_PATROL)
			smat.set_shader_parameter(&"near_camera_fade", BEAM_NEAR_CAMERA_FADE)
			smat.set_shader_parameter(&"soft_depth_fade", BEAM_SOFT_DEPTH_FADE)
			_using_volumetric_beam_shader = true
			return smat

	_using_volumetric_beam_shader = false
	return create_fallback_spotlight_material()


func _build_fallback_spotlight_cone() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var apex := Vector3.ZERO
	var base_center := Vector3(0.0, -6.0, 0.0)
	var r0: float = 0.09
	var r1: float = 1.60
	var segments: int = 16
	var axis := Vector3(0.0, -1.0, 0.0)
	var length: float = 6.0
	var tangent := Vector3.RIGHT
	var bitangent := Vector3.BACK
	var vc_apex := Color(1.0, 0.05, 0.95, 0.75)
	var vc_base := Color(0.45, 0.35, 0.65, 0.75)

	for i: int in range(segments):
		var u0: float = float(i) / float(segments)
		var u1: float = float(i + 1) / float(segments)
		var a0: float = TAU * u0
		var a1: float = TAU * u1

		var rad0: Vector3 = tangent * cos(a0) + bitangent * sin(a0)
		var rad1: Vector3 = tangent * cos(a1) + bitangent * sin(a1)
		var n0: Vector3 = (rad0 * length - axis * (r1 - r0)).normalized()
		var n1: Vector3 = (rad1 * length - axis * (r1 - r0)).normalized()
		var n_mid: Vector3 = (n0 + n1).normalized()

		var v00: Vector3 = apex + rad0 * r0
		var v01: Vector3 = apex + rad1 * r0
		var v10: Vector3 = base_center + rad0 * r1
		var v11: Vector3 = base_center + rad1 * r1

		_emit_cw_tri(st, v00, v10, v11, n0, n0, n1, Vector2(u0, 0.0), Vector2(u0, 1.0), Vector2(u1, 1.0), vc_apex, vc_base, vc_base, n_mid)
		_emit_cw_tri(st, v00, v11, v01, n0, n1, n1, Vector2(u0, 0.0), Vector2(u1, 1.0), Vector2(u1, 0.0), vc_apex, vc_base, vc_apex, n_mid)

	var cone_mesh: ArrayMesh = st.commit()
	var cone_mi := MeshInstance3D.new()
	cone_mi.name = "SpotlightCone"
	cone_mi.mesh = cone_mesh
	cone_mi.position = FALLBACK_SPOTLIGHT_OFFSET
	cone_mi.rotation = Vector3(deg_to_rad(22.0), 0.0, 0.0)
	cone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return cone_mi


static func _emit_cw_tri(
	st: SurfaceTool,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	n0: Vector3,
	n1: Vector3,
	n2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	c0: Color,
	c1: Color,
	c2: Color,
	expected_n: Vector3
) -> void:
	var cross_n: Vector3 = (v2 - v0).cross(v1 - v0)
	if cross_n.dot(expected_n) < 0.0:
		var tv: Vector3 = v1
		v1 = v2
		v2 = tv
		var tn: Vector3 = n1
		n1 = n2
		n2 = tn
		var tuv: Vector2 = uv1
		uv1 = uv2
		uv2 = tuv
		var tc: Color = c1
		c1 = c2
		c2 = tc

	st.set_color(c0)
	st.set_normal(n0)
	st.set_uv(uv0)
	st.add_vertex(v0)

	st.set_color(c1)
	st.set_normal(n1)
	st.set_uv(uv1)
	st.add_vertex(v1)

	st.set_color(c2)
	st.set_normal(n2)
	st.set_uv(uv2)
	st.add_vertex(v2)


func _get_target_aim_position(target: Node3D) -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	for child: Node in target.get_children():
		if child is CollisionShape3D:
			var cs: CollisionShape3D = child as CollisionShape3D
			if not cs.disabled and cs.is_inside_tree() and cs.global_position.is_finite():
				return cs.global_position
	var base_pos: Vector3 = sanitize_vec3(target.global_position)
	if target.is_in_group(&"player"):
		return base_pos + Vector3(0.0, 0.9, 0.0)
	if target.has_method(&"get_eye_position"):
		var eye_v: Variant = target.call(&"get_eye_position")
		if eye_v is Vector3 and (eye_v as Vector3).is_finite():
			return eye_v as Vector3
	return base_pos + Vector3(0.0, 0.4, 0.0)


func _has_static_los(from_pos: Vector3, to_pos: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return true
	var query := PhysicsLayersScript.make_ray_query(
		from_pos,
		to_pos,
		PhysicsLayersScript.WORLD_STATIC,
		_collect_self_rids(),
		false,
		true
	)
	var hit: Dictionary = world.direct_space_state.intersect_ray(query)
	return hit.is_empty()


func _collect_self_rids() -> Array[RID]:
	var rids: Array[RID] = [get_rid()]
	for area: Area3D in get_weakpoint_areas():
		if is_instance_valid(area):
			rids.append(area.get_rid())
	return rids


func _resolve_damage_owner(col: Node) -> Node:
	if col == null or not is_instance_valid(col):
		return null
	if col.has_meta(&"damage_owner"):
		var owner_v: Variant = col.get_meta(&"damage_owner")
		if is_instance_valid(owner_v) and owner_v is Node:
			return owner_v as Node
	if col.has_method(&"apply_damage") or col.is_in_group(&"player"):
		return col
	var cur: Node = col.get_parent()
	var depth: int = 0
	while cur != null and depth < 6:
		if cur.has_method(&"apply_damage") or cur.is_in_group(&"player"):
			return cur
		cur = cur.get_parent()
		depth += 1
	return null


func _clamp_3d_speed(vel: Vector3, max_spd: float) -> Vector3:
	var safe_v: Vector3 = sanitize_vec3(vel)
	var spd: float = maxf(0.0, max_spd) if is_finite(max_spd) else 0.0
	if spd <= 0.0:
		return Vector3.ZERO
	if safe_v.length_squared() > spd * spd:
		return safe_v.normalized() * spd
	return safe_v


func _next_lcg_signed() -> float:
	_lcg_state = (_lcg_state * 1103515245 + 12345) & 0x7fffffff
	return (float(_lcg_state) / float(0x7fffffff)) * 2.0 - 1.0


func _apply_deterministic_spread(dir: Vector3, max_angle_rad: float) -> Vector3:
	var safe_dir: Vector3 = sanitize_vec3(dir)
	if safe_dir.length_squared() <= 1e-8:
		return Vector3.FORWARD
	safe_dir = safe_dir.normalized()
	var ref_up: Vector3 = Vector3.UP if absf(safe_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var right: Vector3 = safe_dir.cross(ref_up).normalized()
	var up: Vector3 = right.cross(safe_dir).normalized()
	var yaw_off: float = _next_lcg_signed() * max_angle_rad
	var pitch_off: float = _next_lcg_signed() * max_angle_rad
	var spread_vec: Vector3 = safe_dir + right * tan(yaw_off) + up * tan(pitch_off)
	if spread_vec.length_squared() <= 1e-8 or not spread_vec.is_finite():
		return safe_dir
	return spread_vec.normalized()
