class_name HeavyQuadMech
extends "res://entities/enemies/EnemyBase.gd"
## Boiler-Hound Enforcer (&"enemy_boiler_hound") — Heavy Quadruped Predator (Wave 2E / M3C-2B).
## High-speed stalker (240 HP / 60 Shld, 12.5 m/s) with 2.2x Rear Battery Spine weakpoint,
## telegraphed 16m ballistic pounce leap, close-range melee slash, short-range suppression bursts,
## lateral uncharged-hit dodge, seated-vehicle target routing, and null-safe 4-leg animation.

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")

enum AIState {
	STALK,
	POUNCE_WINDUP,
	POUNCE_AIRBORNE,
	POUNCE_RECOVERY,
	MELEE_SLASH,
}

const REAR_WEAKPOINT_RADIUS: float = 0.34
const REAR_WEAKPOINT_MULTIPLIER: float = 2.2

const FALLBACK_SOCKET_WEAKPOINT: Vector3 = Vector3(0.0, 1.04, 0.30)
const FALLBACK_SOCKET_MUZZLE: Vector3 = Vector3(0.0, 0.78, -0.80)
const FALLBACK_SOCKET_EYE: Vector3 = Vector3(0.0, 0.88, -0.72)

const POUNCE_MIN_RANGE_M: float = 4.5
const POUNCE_MAX_RANGE_M: float = 16.0
const POUNCE_WINDUP_SEC: float = 0.45
const POUNCE_TRACK_CUTOFF_SEC: float = 0.30
const POUNCE_RECOVERY_SEC: float = 0.55
const POUNCE_COOLDOWN_SEC: float = 3.2
const POUNCE_MIN_AIRBORNE_SEC: float = 0.10
const POUNCE_MAX_AIRBORNE_SEC: float = 1.65
const POUNCE_WALL_EXIT_MIN_SEC: float = 0.12
const POUNCE_BODY_SLAM_MIN_SEC: float = 0.08
const POUNCE_DIRECT_SLAM_RADIUS_M: float = 2.2
const POUNCE_IMPACT_RADIUS_M: float = 3.4
const POUNCE_IMPACT_DAMAGE: float = 40.0

const MELEE_RANGE_M: float = 3.5
const MELEE_HIT_RADIUS_M: float = 4.1
const MELEE_WINDUP_SEC: float = 0.14
const MELEE_TOTAL_SEC: float = 0.38
const MELEE_DAMAGE: float = 28.0
const MELEE_COOLDOWN_SEC: float = 1.15

const BURST_MIN_RANGE_M: float = 4.0
const BURST_MAX_RANGE_M: float = 22.0
const BURST_COOLDOWN_SEC: float = 2.4
const BURST_SHOT_INTERVAL_SEC: float = 0.14
const BURST_SHOTS_PER_VOLLEY: int = 2
const BURST_PROJECTILE_SPEED: float = 72.0
const BURST_DAMAGE: float = 11.0
const COLOR_SUPPRESSION_SHOT: Color = Color(1.0, 0.38, 0.16, 1.0)

const DODGE_DURATION_SEC: float = 0.26
const DODGE_COOLDOWN_SEC: float = 3.0
const STRAFE_FLIP_INTERVAL_SEC: float = 2.2
const VEHICLE_EXTRA_REACH_M: float = 1.2
const DEFAULT_FLOOR_SNAP_M: float = 0.25
const CRYO_CHILL_SPEED_SCALE: float = 0.20

@export var display_name: String = "Boiler-Hound Enforcer"
@export var pounce_impact_damage: float = POUNCE_IMPACT_DAMAGE
@export var melee_damage: float = MELEE_DAMAGE
@export var burst_damage: float = BURST_DAMAGE

# Public read-only combat telemetry for verification & mission scripting
var pounces_launched_count: int = 0
var pounce_impacts_count: int = 0
var melee_hits_count: int = 0
var burst_shots_fired_count: int = 0
var dodges_triggered_count: int = 0
var last_pounce_origin: Vector3 = Vector3.ZERO
var last_pounce_target: Vector3 = Vector3.ZERO
var last_pounce_velocity: Vector3 = Vector3.ZERO

# Internal combat FSM state
var _ai_state: int = AIState.STALK
var _state_timer: float = 0.0
var _airborne_elapsed_sec: float = 0.0
var _pounce_expected_flight_sec: float = 0.82
var _pounce_target_pos: Vector3 = Vector3.ZERO
var _pounce_impact_delivered: bool = false
var _pounce_cooldown: float = 0.0
var _melee_hit_delivered: bool = false
var _melee_cooldown: float = 0.0
var _melee_swing_side: float = 1.0

var _burst_cooldown: float = 0.45
var _burst_shots_remaining: int = 0
var _burst_shot_timer: float = 0.0

var _dodge_timer: float = 0.0
var _dodge_cooldown: float = 0.0
var _dodge_dir_sign: float = 1.0
var _strafe_sign: float = 1.0
var _strafe_flip_timer: float = STRAFE_FLIP_INTERVAL_SEC
var _default_floor_snap_length: float = DEFAULT_FLOOR_SNAP_M

# Weakpoint & optional procedural/GLB visual handles (strictly null-safe)
var _rear_weakpoint_area: Area3D = null
var _leg_fl: Node3D = null
var _leg_fr: Node3D = null
var _leg_rl: Node3D = null
var _leg_rr: Node3D = null
var _base_visual_pos: Vector3 = Vector3.ZERO
var _base_visual_rot: Vector3 = Vector3.ZERO
var _base_leg_rot_x: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _gait_phase: float = 0.0
var _emp_twitch_phase: float = 0.0


func _init() -> void:
	enemy_type = SchemasScript.ENEMY_BOILER_HOUND
	display_name = "Boiler-Hound Enforcer"
	max_hp = 240.0
	hp = 240.0
	max_shield = 60.0
	shield = 60.0
	move_speed = 12.5
	preferred_range = 10.0
	detection_range = 85.0
	default_weakpoint_multiplier = REAR_WEAKPOINT_MULTIPLIER
	bounty_credits = 75


func _ready() -> void:
	_default_floor_snap_length = floor_snap_length if (is_finite(floor_snap_length) and floor_snap_length > 0.0) else DEFAULT_FLOOR_SNAP_M
	super._ready()


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_finite(delta) or delta <= 0.0:
		return
	if not is_queued_for_deletion():
		_update_visual_animation(minf(delta, 0.1))


func get_effective_move_speed() -> float:
	var base_spd: float = super.get_effective_move_speed()
	if not is_brittle_frozen() and cryo_stacks >= 1.0 and base_spd > 0.0:
		return base_spd * CRYO_CHILL_SPEED_SCALE
	return base_spd


# ==============================================================================
# Visual Hydration, Fallback Sockets & 2.2x Rear Battery Spine Weakpoint
# ==============================================================================

func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_boiler_hound()


func _setup_archetype_visual_and_weakpoints() -> void:
	# Do NOT call super._setup_archetype_visual_and_weakpoints() to avoid duplicate weakpoints.
	var socket_parent: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self

	var wp_mult: float = default_weakpoint_multiplier if (is_finite(default_weakpoint_multiplier) and default_weakpoint_multiplier > 0.0) else REAR_WEAKPOINT_MULTIPLIER

	var wp_sock: Node3D = get_socket(&"Socket_Weakpoint")
	if wp_sock == null:
		var fallback_wp := Marker3D.new()
		fallback_wp.name = "Socket_Weakpoint"
		fallback_wp.position = FALLBACK_SOCKET_WEAKPOINT
		fallback_wp.set_meta(&"weakpoint_radius", REAR_WEAKPOINT_RADIUS)
		fallback_wp.set_meta(&"weakpoint_multiplier", wp_mult)
		fallback_wp.set_meta(&"weakpoint_id", &"rear_battery_spine")
		socket_parent.add_child(fallback_wp)

	if get_socket(&"Socket_Muzzle") == null:
		var fallback_muzzle := Marker3D.new()
		fallback_muzzle.name = "Socket_Muzzle"
		fallback_muzzle.position = FALLBACK_SOCKET_MUZZLE
		socket_parent.add_child(fallback_muzzle)

	if get_socket(&"Socket_Eye") == null:
		var fallback_eye := Marker3D.new()
		fallback_eye.name = "Socket_Eye"
		fallback_eye.position = FALLBACK_SOCKET_EYE
		socket_parent.add_child(fallback_eye)

	if _rear_weakpoint_area == null or not is_instance_valid(_rear_weakpoint_area):
		_rear_weakpoint_area = register_weakpoint_area(
			&"Socket_Weakpoint",
			REAR_WEAKPOINT_RADIUS,
			wp_mult,
			"Weakpoint_RearBatterySpine"
		)

	_cache_visual_rig()


func _cache_visual_rig() -> void:
	_leg_fl = null
	_leg_fr = null
	_leg_rl = null
	_leg_rr = null
	_base_visual_pos = Vector3.ZERO
	_base_visual_rot = Vector3.ZERO
	_base_leg_rot_x = [0.0, 0.0, 0.0, 0.0]

	if visual_root == null or not is_instance_valid(visual_root):
		return

	_base_visual_pos = _sanitize_vec3_static(visual_root.position)
	_base_visual_rot = _sanitize_vec3_static(visual_root.rotation)

	var found_fl: Node = visual_root.find_child("Leg_FL", true, false)
	var found_fr: Node = visual_root.find_child("Leg_FR", true, false)
	var found_rl: Node = visual_root.find_child("Leg_RL", true, false)
	var found_rr: Node = visual_root.find_child("Leg_RR", true, false)

	if found_fl is Node3D:
		_leg_fl = found_fl as Node3D
		_base_leg_rot_x[0] = _leg_fl.rotation.x if is_finite(_leg_fl.rotation.x) else 0.0
	if found_fr is Node3D:
		_leg_fr = found_fr as Node3D
		_base_leg_rot_x[1] = _leg_fr.rotation.x if is_finite(_leg_fr.rotation.x) else 0.0
	if found_rl is Node3D:
		_leg_rl = found_rl as Node3D
		_base_leg_rot_x[2] = _leg_rl.rotation.x if is_finite(_leg_rl.rotation.x) else 0.0
	if found_rr is Node3D:
		_leg_rr = found_rr as Node3D
		_base_leg_rot_x[3] = _leg_rr.rotation.x if is_finite(_leg_rr.rotation.x) else 0.0


# ==============================================================================
# Combat AI State Machine (STALK / 16m POUNCE / MELEE SLASH / SUPPRESSION BURST)
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	if _pounce_cooldown > 0.0:
		_pounce_cooldown = maxf(0.0, _pounce_cooldown - delta)
	if _melee_cooldown > 0.0:
		_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	if _burst_cooldown > 0.0:
		_burst_cooldown = maxf(0.0, _burst_cooldown - delta)
	if _dodge_cooldown > 0.0:
		_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	if _dodge_timer > 0.0:
		_dodge_timer = maxf(0.0, _dodge_timer - delta)

	match _ai_state:
		AIState.POUNCE_WINDUP:
			_tick_pounce_windup(delta, target)
		AIState.POUNCE_AIRBORNE:
			_tick_pounce_airborne(delta, target)
		AIState.POUNCE_RECOVERY:
			_tick_pounce_recovery(delta, target)
		AIState.MELEE_SLASH:
			_tick_melee_slash(delta, target)
		_:
			_tick_stalk(delta, target)


func _tick_stalk(delta: float, target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		_burst_shots_remaining = 0
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		return

	var my_pos: Vector3 = sanitize_vec3(global_position)
	var target_pos: Vector3 = _resolve_target_world_pos(target)
	var flat_delta := Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
	var flat_dist: float = flat_delta.length()
	if not is_finite(flat_dist):
		flat_dist = 0.0

	safe_look_at_horizontal(target_pos, delta, 10.0)

	# Priority 1: Close-range hydraulic melee slash (<= 3.5m)
	if flat_dist <= MELEE_RANGE_M and _melee_cooldown <= 0.0:
		_enter_melee_slash(target_pos)
		return

	# Priority 2: Telegraphed 16m ballistic pounce leap
	if (
		flat_dist >= POUNCE_MIN_RANGE_M
		and flat_dist <= POUNCE_MAX_RANGE_M
		and _pounce_cooldown <= 0.0
		and _dodge_timer <= 0.0
		and (is_on_floor() or not use_gravity)
	):
		_enter_pounce_windup(target_pos)
		return

	# Priority 3: High-speed flanking stalk + lateral dodge on uncharged hits
	_strafe_flip_timer -= delta
	if _strafe_flip_timer <= 0.0:
		_strafe_flip_timer = STRAFE_FLIP_INTERVAL_SEC
		_strafe_sign = -_strafe_sign

	var spd: float = get_effective_move_speed()
	var to_dir: Vector3 = safe_direction_to(
		Vector3(my_pos.x, 0.0, my_pos.z),
		Vector3(target_pos.x, 0.0, target_pos.z)
	)
	var right_dir := Vector3(-to_dir.z, 0.0, to_dir.x)
	if right_dir.length_squared() <= 1e-6:
		right_dir = Vector3.RIGHT

	var desired_horiz: Vector3 = Vector3.ZERO
	if _dodge_timer > 0.0:
		desired_horiz = right_dir * (_dodge_dir_sign * spd * 1.15)
	elif flat_dist > 14.0:
		var chase_dir: Vector3 = (to_dir * 0.92 + right_dir * (_strafe_sign * 0.38)).normalized()
		desired_horiz = chase_dir * spd
	elif flat_dist > MELEE_RANGE_M * 0.85:
		var flank_dir: Vector3 = (to_dir * 0.78 + right_dir * (_strafe_sign * 0.62)).normalized()
		desired_horiz = flank_dir * spd
	else:
		var orbit_dir: Vector3 = (right_dir * (_strafe_sign * 0.90) - to_dir * 0.15).normalized()
		desired_horiz = orbit_dir * (spd * 0.72)

	var accel: float = 52.0 if _dodge_timer > 0.0 else 26.0
	velocity.x = move_toward(velocity.x, desired_horiz.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired_horiz.z, accel * delta)

	# Short-range suppression bursts while stalking
	_tick_suppression_burst(delta, target, flat_dist)


func _tick_suppression_burst(delta: float, target: Node3D, flat_dist: float) -> void:
	if flat_dist < BURST_MIN_RANGE_M or flat_dist > BURST_MAX_RANGE_M:
		_burst_shots_remaining = 0
		return

	if _burst_shots_remaining > 0:
		_burst_shot_timer -= delta
		if _burst_shot_timer <= 0.0:
			_fire_suppression_shot(target)
			_burst_shots_remaining -= 1
			if _burst_shots_remaining > 0:
				_burst_shot_timer = BURST_SHOT_INTERVAL_SEC
			else:
				_burst_cooldown = BURST_COOLDOWN_SEC
	elif _burst_cooldown <= 0.0:
		_burst_shots_remaining = BURST_SHOTS_PER_VOLLEY
		_burst_shot_timer = 0.0


func _fire_suppression_shot(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	var pm: Node = get_projectile_manager()
	if pm == null or not pm.has_method(&"spawn_projectile"):
		return

	var muzzle_pos: Vector3 = get_muzzle_position()
	var aim_pos: Vector3 = _resolve_target_aim_pos(target)
	var shot_dir: Vector3 = safe_direction_to(muzzle_pos, aim_pos)
	if shot_dir == Vector3.ZERO:
		var fwd: Vector3 = sanitize_vec3(-global_transform.basis.z)
		shot_dir = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD

	var safe_dmg: float = maxf(0.0, burst_damage if is_finite(burst_damage) else BURST_DAMAGE)
	var extra: Dictionary = {
		"lifetime_sec": 1.6,
		"scale": 0.85,
		"color": COLOR_SUPPRESSION_SHOT,
		"hit_enemies": is_iff_frenzied(),
	}
	pm.call(
		&"spawn_projectile",
		muzzle_pos,
		shot_dir,
		BURST_PROJECTILE_SPEED,
		safe_dmg,
		self,
		get_projectile_is_player_faction(),
		&"kinetic",
		extra
	)
	burst_shots_fired_count += 1
	_play_sfx_3d(&"coil_nailer_2k1", muzzle_pos, -4.0)


func _enter_pounce_windup(target_pos: Vector3) -> void:
	_ai_state = AIState.POUNCE_WINDUP
	_state_timer = 0.0
	_pounce_target_pos = sanitize_vec3(target_pos)
	_pounce_impact_delivered = false
	_burst_shots_remaining = 0


func _tick_pounce_windup(delta: float, target: Node3D) -> void:
	_state_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 28.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 28.0 * delta)

	if target == null or not is_instance_valid(target):
		_abort_pounce(0.5)
		return

	if _state_timer < POUNCE_TRACK_CUTOFF_SEC:
		_pounce_target_pos = _resolve_target_world_pos(target)
		safe_look_at_horizontal(_pounce_target_pos, delta, 14.0)

	if _state_timer >= POUNCE_WINDUP_SEC:
		_launch_pounce()


func _launch_pounce() -> void:
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var traj: Dictionary = compute_pounce_launch_velocity(my_pos, _pounce_target_pos)
	var launch_vel: Vector3 = traj["velocity"] as Vector3
	var flight_sec: float = float(traj["flight_time"])

	safe_look_at_horizontal(_pounce_target_pos, 1.0, 100.0)
	velocity = sanitize_vec3(launch_vel)
	floor_snap_length = 0.0

	_ai_state = AIState.POUNCE_AIRBORNE
	_state_timer = 0.0
	_airborne_elapsed_sec = 0.0
	_pounce_expected_flight_sec = clampf(flight_sec, 0.35, POUNCE_MAX_AIRBORNE_SEC)
	_pounce_impact_delivered = false

	pounces_launched_count += 1
	last_pounce_origin = my_pos
	last_pounce_target = _pounce_target_pos
	last_pounce_velocity = velocity
	_play_sfx_3d(&"footstep", my_pos, -1.0)


func _tick_pounce_airborne(delta: float, _target: Node3D) -> void:
	# NOTE: Do NOT apply gravity here — EnemyBase._physics_process() already applies
	# gravity_mps2 (22.0 m/s^2) while not is_on_floor() before calling _ai_tick().
	_airborne_elapsed_sec += delta

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	if horiz_vel.length_squared() > 0.25:
		safe_look_at_horizontal(sanitize_vec3(global_position) + horiz_vel, delta, 6.0)

	# Mid-air direct body-slam intercept (prevents flying clean over tall vehicles or targets)
	if _airborne_elapsed_sec >= POUNCE_BODY_SLAM_MIN_SEC and not _pounce_impact_delivered:
		var slam_dmg: float = maxf(0.0, pounce_impact_damage if is_finite(pounce_impact_damage) else POUNCE_IMPACT_DAMAGE)
		var slammed: int = _deliver_area_melee_damage(POUNCE_DIRECT_SLAM_RADIUS_M, slam_dmg, false)
		if slammed > 0:
			_pounce_impact_delivered = true
			pounce_impacts_count += 1
			velocity.x *= 0.45
			velocity.z *= 0.45
			_play_sfx_3d(&"sfx_pete_stomp", sanitize_vec3(global_position), -2.0)

	var landed_floor: bool = _airborne_elapsed_sec >= POUNCE_MIN_AIRBORNE_SEC and is_on_floor()
	var hit_wall: bool = _airborne_elapsed_sec >= POUNCE_WALL_EXIT_MIN_SEC and is_on_wall()
	var effective_no_grav: bool = (not use_gravity) or (is_finite(gravity_mps2) and gravity_mps2 <= 0.0)
	var finished_no_grav: bool = effective_no_grav and _airborne_elapsed_sec >= _pounce_expected_flight_sec
	var timed_out: bool = _airborne_elapsed_sec >= POUNCE_MAX_AIRBORNE_SEC

	if landed_floor or hit_wall or finished_no_grav or timed_out:
		var is_void_timeout: bool = timed_out and not landed_floor and not hit_wall and not finished_no_grav
		_finish_pounce_landing(is_void_timeout)


func _finish_pounce_landing(is_void_timeout: bool) -> void:
	floor_snap_length = _default_floor_snap_length
	velocity.y = minf(velocity.y, 0.0)
	var land_pos: Vector3 = sanitize_vec3(global_position)

	if not is_void_timeout and not _pounce_impact_delivered:
		var shock_dmg: float = maxf(0.0, pounce_impact_damage if is_finite(pounce_impact_damage) else POUNCE_IMPACT_DAMAGE)
		var hits: int = _deliver_area_melee_damage(POUNCE_IMPACT_RADIUS_M, shock_dmg, true)
		if hits > 0:
			_pounce_impact_delivered = true
			pounce_impacts_count += 1
		_play_sfx_3d(&"sfx_pete_stomp", land_pos, -2.0)
	elif is_void_timeout:
		velocity.x *= 0.5
		velocity.z *= 0.5
		velocity.y = minf(velocity.y, 0.0)

	_pounce_cooldown = POUNCE_COOLDOWN_SEC
	_ai_state = AIState.POUNCE_RECOVERY
	_state_timer = 0.0
	_airborne_elapsed_sec = 0.0


func _tick_pounce_recovery(delta: float, target: Node3D) -> void:
	_state_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
	if target != null and is_instance_valid(target):
		safe_look_at_horizontal(_resolve_target_world_pos(target), delta, 4.0)
	if _state_timer >= POUNCE_RECOVERY_SEC:
		_ai_state = AIState.STALK
		_state_timer = 0.0


func _enter_melee_slash(target_pos: Vector3) -> void:
	_ai_state = AIState.MELEE_SLASH
	_state_timer = 0.0
	_melee_hit_delivered = false
	_melee_swing_side = -_melee_swing_side
	_burst_shots_remaining = 0
	safe_look_at_horizontal(target_pos, 1.0, 100.0)


func _tick_melee_slash(delta: float, target: Node3D) -> void:
	_state_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)

	if target != null and is_instance_valid(target):
		safe_look_at_horizontal(_resolve_target_world_pos(target), delta, 12.0)

	if not _melee_hit_delivered and _state_timer >= MELEE_WINDUP_SEC:
		_melee_hit_delivered = true
		var dmg: float = maxf(0.0, melee_damage if is_finite(melee_damage) else MELEE_DAMAGE)
		var hits: int = _deliver_area_melee_damage(MELEE_HIT_RADIUS_M, dmg, true)
		if hits > 0:
			melee_hits_count += 1
		_play_sfx_3d(&"footstep", sanitize_vec3(global_position), -1.0)

	if _state_timer >= MELEE_TOTAL_SEC:
		_melee_cooldown = MELEE_COOLDOWN_SEC
		_ai_state = AIState.STALK
		_state_timer = 0.0


# ==============================================================================
# NaN-Safe Ballistic Pounce Trajectory Solver
# ==============================================================================

static func _sanitize_vec3_static(v: Vector3) -> Vector3:
	return Vector3(
		v.x if is_finite(v.x) else 0.0,
		v.y if is_finite(v.y) else 0.0,
		v.z if is_finite(v.z) else 0.0
	)


static func solve_pounce_trajectory(
	from_pos: Vector3,
	to_pos: Vector3,
	gravity: float = 22.0,
	apply_vertical_arc: bool = true,
	fallback_forward: Vector3 = Vector3.FORWARD
) -> Dictionary:
	var safe_from: Vector3 = _sanitize_vec3_static(from_pos)
	var safe_to: Vector3 = _sanitize_vec3_static(to_pos)
	var flat_delta := Vector3(safe_to.x - safe_from.x, 0.0, safe_to.z - safe_from.z)
	var raw_horiz: float = flat_delta.length()
	var horiz_dist: float = clampf(raw_horiz if is_finite(raw_horiz) else 6.0, 1.0, POUNCE_MAX_RANGE_M)

	var horiz_dir: Vector3 = Vector3.ZERO
	if is_finite(raw_horiz) and raw_horiz > 1e-4:
		horiz_dir = flat_delta / raw_horiz
	else:
		var safe_fwd: Vector3 = _sanitize_vec3_static(fallback_forward)
		safe_fwd.y = 0.0
		horiz_dir = safe_fwd.normalized() if safe_fwd.length_squared() > 1e-6 else Vector3.FORWARD

	var dy: float = clampf(safe_to.y - safe_from.y, -4.0, 4.5)
	var g: float = clampf(gravity if (is_finite(gravity) and gravity > 0.0) else 22.0, 1.0, 120.0)
	var h_up: float = maxf(1.85, dy + 1.25)
	var h_down: float = maxf(0.15, h_up - dy)

	var v_y: float = sqrt(2.0 * g * h_up)
	var t_up: float = v_y / g
	var t_down: float = sqrt(2.0 * h_down / g)
	var flight_sec: float = clampf(t_up + t_down, 0.45, 1.35)
	var v_horiz: float = clampf(horiz_dist / flight_sec, 5.0, 26.0)

	# Compensate 120 Hz Euler half-step so landing distance hits target accurately.
	var launch_y: float = (v_y + 0.5 * g * (1.0 / 120.0)) if apply_vertical_arc else 0.0
	var launch_vel: Vector3 = _sanitize_vec3_static(Vector3(
		horiz_dir.x * v_horiz,
		launch_y,
		horiz_dir.z * v_horiz
	))
	return {
		"velocity": launch_vel,
		"flight_time": flight_sec,
		"horizontal_distance": horiz_dist,
		"apex_height": h_up,
	}


func compute_pounce_launch_velocity(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var fwd: Vector3 = -global_transform.basis.z if is_inside_tree() else Vector3.FORWARD
	var apply_arc: bool = use_gravity and (not is_finite(gravity_mps2) or gravity_mps2 > 0.0)
	return solve_pounce_trajectory(from_pos, to_pos, gravity_mps2, apply_arc, fwd)


# ==============================================================================
# Seated-Vehicle & IFF-Aware Melee / Pounce Damage Delivery
# ==============================================================================

func _resolve_target_world_pos(target: Node3D) -> Vector3:
	if target == null or not is_instance_valid(target):
		return sanitize_vec3(global_position)
	if target.has_method(&"is_in_vehicle") and bool(target.call(&"is_in_vehicle")):
		if target.has_method(&"get_active_vehicle"):
			var veh: Variant = target.call(&"get_active_vehicle")
			if is_instance_valid(veh) and veh is Node3D:
				return sanitize_vec3((veh as Node3D).global_position)
	return sanitize_vec3(target.global_position)


func _resolve_target_aim_pos(target: Node3D) -> Vector3:
	var base: Vector3 = _resolve_target_world_pos(target)
	return base + Vector3(0.0, 0.95, 0.0)


func _deliver_area_melee_damage(radius_m: float, damage_amount: float, use_horizontal_check: bool) -> int:
	if not is_inside_tree() or get_tree() == null or damage_amount <= 0.0:
		return 0

	var my_pos: Vector3 = sanitize_vec3(global_position)
	var search_group: StringName = &"enemies" if is_iff_frenzied() else &"player"
	var hit_ids: Dictionary = {}
	var hits_delivered: int = 0

	for raw_node: Node in get_tree().get_nodes_in_group(search_group):
		if not is_instance_valid(raw_node) or not (raw_node is Node3D) or raw_node == self:
			continue
		if raw_node.has_method(&"is_alive") and not bool(raw_node.call(&"is_alive")):
			continue
		if "is_dead" in raw_node and bool(raw_node.get("is_dead")):
			continue

		var candidate_node: Node3D = raw_node as Node3D
		var damage_recipient: Node3D = candidate_node
		var extra_reach: float = 0.0

		# Route seated player impacts cleanly to their occupied vehicle hull
		if candidate_node.has_method(&"is_in_vehicle") and bool(candidate_node.call(&"is_in_vehicle")):
			if candidate_node.has_method(&"get_active_vehicle"):
				var veh_v: Variant = candidate_node.call(&"get_active_vehicle")
				if is_instance_valid(veh_v) and veh_v is Node3D:
					damage_recipient = veh_v as Node3D
					extra_reach = VEHICLE_EXTRA_REACH_M
		elif candidate_node.is_in_group(&"vehicles"):
			extra_reach = VEHICLE_EXTRA_REACH_M

		var recipient_id: int = damage_recipient.get_instance_id()
		if hit_ids.has(recipient_id):
			continue

		var recip_pos: Vector3 = sanitize_vec3(damage_recipient.global_position)
		var eff_radius: float = radius_m + extra_reach
		var in_range: bool = false
		if use_horizontal_check:
			var dx: float = recip_pos.x - my_pos.x
			var dz: float = recip_pos.z - my_pos.z
			var dy: float = absf(recip_pos.y - my_pos.y)
			in_range = (dx * dx + dz * dz) <= (eff_radius * eff_radius) and dy <= 2.8
		else:
			in_range = my_pos.distance_squared_to(recip_pos) <= (eff_radius * eff_radius)

		if not in_range:
			continue

		hit_ids[recipient_id] = true
		var hit_pos: Vector3 = recip_pos + Vector3(0.0, 0.85, 0.0)
		var dealt: float = _apply_damage_to_node(damage_recipient, damage_amount, hit_pos, &"melee")
		if dealt > 0.0 or damage_recipient.is_in_group(&"player"):
			hits_delivered += 1

	return hits_delivered


func _apply_damage_to_node(
	target_node: Node,
	amount: float,
	hit_pos: Vector3,
	damage_type: StringName
) -> float:
	if target_node == null or not is_instance_valid(target_node) or not is_finite(amount) or amount <= 0.0:
		return 0.0

	if target_node.has_method(&"apply_damage"):
		var arg_count: int = _get_method_arg_count(target_node, &"apply_damage")
		var res: Variant = 0.0
		if arg_count >= 5:
			res = target_node.call(&"apply_damage", amount, hit_pos, self, damage_type, false)
		elif arg_count == 4:
			res = target_node.call(&"apply_damage", amount, hit_pos, self, damage_type)
		elif arg_count == 3:
			res = target_node.call(&"apply_damage", amount, hit_pos, self)
		elif arg_count == 2:
			res = target_node.call(&"apply_damage", amount, hit_pos)
		else:
			res = target_node.call(&"apply_damage", amount)
		if res is float or res is int:
			return float(res)
		return amount

	if target_node.is_in_group(&"player"):
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", amount, hit_pos, false)
			return amount
	return 0.0


func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	var target_str: String = String(method_name)
	for info: Dictionary in obj.get_method_list():
		if String(info.get("name", "")) == target_str:
			var args_v: Variant = info.get("args", [])
			if args_v is Array:
				return (args_v as Array).size()
	return 5


# ==============================================================================
# Status, Damage, Quickhack & Death Interruptions
# ==============================================================================

func _abort_pounce(cooldown_sec: float) -> void:
	floor_snap_length = _default_floor_snap_length
	_ai_state = AIState.STALK
	_state_timer = 0.0
	_airborne_elapsed_sec = 0.0
	_pounce_impact_delivered = false
	_melee_hit_delivered = false
	_burst_shots_remaining = 0
	_dodge_timer = 0.0
	if cooldown_sec > 0.0:
		_pounce_cooldown = maxf(_pounce_cooldown, cooldown_sec)


func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	var applied: bool = super.apply_stagger(duration_sec, bypass_immunity)
	if applied:
		_abort_pounce(0.9)
	return applied


@warning_ignore("unused_parameter")
func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	_abort_pounce(1.5)
	velocity.y = minf(velocity.y, 0.0)


func _on_brittle_frozen_entered() -> void:
	_abort_pounce(1.5)
	velocity.y = minf(velocity.y, 0.0)


func _on_brittle_shatter() -> void:
	apply_stagger(0.45, false)


@warning_ignore("unused_parameter")
func _on_blinded(duration_sec: float, source: Node) -> void:
	_burst_shots_remaining = 0
	_dodge_timer = 0.0
	# Cancel windup/melee cleanly; allow an already-airborne leap to finish its ballistic arc.
	if _ai_state == AIState.POUNCE_WINDUP or _ai_state == AIState.MELEE_SLASH:
		_abort_pounce(0.8)


@warning_ignore("unused_parameter")
func _on_iff_frenzy_entered(duration_sec: float, source: Node) -> void:
	_burst_shots_remaining = 0
	_dodge_timer = 0.0
	if _ai_state == AIState.POUNCE_WINDUP or _ai_state == AIState.MELEE_SLASH:
		_abort_pounce(0.4)


@warning_ignore("unused_parameter")
func _on_damaged(
	actual_damage: float,
	hit_pos: Vector3,
	source: Node,
	damage_type: StringName,
	is_weakpoint: bool
) -> void:
	if is_dead or actual_damage <= 0.0:
		return
	# Lateral predator dodge on uncharged kinetic/plasma hits while stalking
	if (
		_ai_state == AIState.STALK
		and _dodge_cooldown <= 0.0
		and not is_emp_stunned()
		and not is_brittle_frozen()
		and not is_staggered()
		and (damage_type == &"kinetic" or damage_type == &"plasma")
	):
		_dodge_dir_sign = -_dodge_dir_sign
		_dodge_timer = DODGE_DURATION_SEC
		_dodge_cooldown = DODGE_COOLDOWN_SEC
		dodges_triggered_count += 1


@warning_ignore("unused_parameter")
func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	_abort_pounce(0.0)


# ==============================================================================
# Null-Safe 4-Leg & Torso Animation (Per-Instance Transforms Only)
# ==============================================================================

func _update_visual_animation(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return

	# Frozen enemies hold their exact sculptural ice pose.
	if is_brittle_frozen() and not is_dead:
		return

	var target_pos: Vector3 = _base_visual_pos
	var target_rot: Vector3 = _base_visual_rot
	var leg_offsets: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var blend: float = clampf(14.0 * dt, 0.0, 1.0)

	if is_dead:
		# EnemyBase._dead_physics_tick owns dramatic hull collapse/char/scale-out on visual_root;
		# splay the 4 hydraulic legs outward cleanly without fighting visual_root's fall transform.
		var dead_leg_blend: float = clampf(9.0 * dt, 0.0, 1.0)
		var dead_legs: Array[float] = [0.65, 0.65, -0.65, -0.65]
		if not is_instance_valid(_leg_fl):
			_leg_fl = null
		if not is_instance_valid(_leg_fr):
			_leg_fr = null
		if not is_instance_valid(_leg_rl):
			_leg_rl = null
		if not is_instance_valid(_leg_rr):
			_leg_rr = null
		if _leg_fl != null:
			_animate_leg(_leg_fl, _base_leg_rot_x[0], dead_legs[0], dead_leg_blend)
		if _leg_fr != null:
			_animate_leg(_leg_fr, _base_leg_rot_x[1], dead_legs[1], dead_leg_blend)
		if _leg_rl != null:
			_animate_leg(_leg_rl, _base_leg_rot_x[2], dead_legs[2], dead_leg_blend)
		if _leg_rr != null:
			_animate_leg(_leg_rr, _base_leg_rot_x[3], dead_legs[3], dead_leg_blend)
		return
	elif is_emp_stunned():
		_emp_twitch_phase = fmod(_emp_twitch_phase + dt * 42.0, TAU)
		var twitch: float = sin(_emp_twitch_phase) * 0.16
		target_pos.y = _base_visual_pos.y - 0.12
		target_rot.z = _base_visual_rot.z + twitch * 0.25
		leg_offsets = [0.22 + twitch, 0.22 - twitch, -0.22 - twitch, -0.22 + twitch]
		blend = clampf(20.0 * dt, 0.0, 1.0)
	elif is_staggered():
		target_rot.x = _base_visual_rot.x + 0.18
		leg_offsets = [0.28, 0.28, -0.28, -0.28]
	elif _ai_state == AIState.POUNCE_WINDUP:
		var windup_t: float = clampf(_state_timer / POUNCE_WINDUP_SEC, 0.0, 1.0)
		target_pos.y = _base_visual_pos.y - 0.18 * windup_t
		target_rot.x = _base_visual_rot.x + 0.14 * windup_t
		leg_offsets = [0.38 * windup_t, 0.38 * windup_t, -0.55 * windup_t, -0.55 * windup_t]
	elif _ai_state == AIState.POUNCE_AIRBORNE:
		target_rot.x = _base_visual_rot.x + clampf(velocity.y * 0.035, -0.35, 0.38)
		leg_offsets = [0.68, 0.68, -0.68, -0.68]
		blend = clampf(16.0 * dt, 0.0, 1.0)
	elif _ai_state == AIState.POUNCE_RECOVERY:
		var rec_t: float = 1.0 - clampf(_state_timer / POUNCE_RECOVERY_SEC, 0.0, 1.0)
		target_pos.y = _base_visual_pos.y - 0.14 * rec_t
		leg_offsets = [0.25 * rec_t, 0.25 * rec_t, -0.25 * rec_t, -0.25 * rec_t]
	elif _ai_state == AIState.MELEE_SLASH:
		var slash_t: float = sin(clampf(_state_timer / MELEE_TOTAL_SEC, 0.0, 1.0) * PI)
		target_rot.x = _base_visual_rot.x - 0.16 * slash_t
		var fl_swing: float = 0.82 * slash_t if _melee_swing_side < 0.0 else 0.18 * slash_t
		var fr_swing: float = 0.82 * slash_t if _melee_swing_side >= 0.0 else 0.18 * slash_t
		leg_offsets = [fl_swing, fr_swing, -0.30 * slash_t, -0.30 * slash_t]
		blend = clampf(20.0 * dt, 0.0, 1.0)
	else:
		var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
		var max_spd: float = maxf(1.0, move_speed if is_finite(move_speed) else 12.5)
		var speed_norm: float = clampf(horiz_speed / max_spd, 0.0, 1.0)
		if speed_norm > 0.05:
			_gait_phase = fmod(_gait_phase + dt * (4.0 + horiz_speed * 0.85), TAU)
			var amp: float = speed_norm * 0.52
			var diag_a: float = sin(_gait_phase) * amp
			var diag_b: float = sin(_gait_phase + PI) * amp
			# Right-hand +X rotation swings paw forward (-Z); diagonal trot pairs FL+RR and FR+RL.
			leg_offsets = [diag_a, diag_b, diag_b, diag_a]
			target_pos.y = _base_visual_pos.y + absf(sin(_gait_phase)) * 0.04 * speed_norm
			target_rot.x = _base_visual_rot.x - 0.05 * speed_norm

	if not visual_root.position.is_finite():
		visual_root.position = _base_visual_pos
	if not visual_root.rotation.is_finite():
		visual_root.rotation = _base_visual_rot

	visual_root.position = visual_root.position.lerp(target_pos, blend)
	visual_root.rotation = Vector3(
		lerp_angle(visual_root.rotation.x, target_rot.x, blend),
		lerp_angle(visual_root.rotation.y, target_rot.y, blend),
		lerp_angle(visual_root.rotation.z, target_rot.z, blend)
	)

	if not is_instance_valid(_leg_fl):
		_leg_fl = null
	if not is_instance_valid(_leg_fr):
		_leg_fr = null
	if not is_instance_valid(_leg_rl):
		_leg_rl = null
	if not is_instance_valid(_leg_rr):
		_leg_rr = null

	if _leg_fl != null:
		_animate_leg(_leg_fl, _base_leg_rot_x[0], leg_offsets[0], blend)
	if _leg_fr != null:
		_animate_leg(_leg_fr, _base_leg_rot_x[1], leg_offsets[1], blend)
	if _leg_rl != null:
		_animate_leg(_leg_rl, _base_leg_rot_x[2], leg_offsets[2], blend)
	if _leg_rr != null:
		_animate_leg(_leg_rr, _base_leg_rot_x[3], leg_offsets[3], blend)


func _animate_leg(leg: Node3D, rest_rot_x: float, offset_rad: float, blend: float) -> void:
	if leg == null or not is_instance_valid(leg):
		return
	var cur_x: float = leg.rotation.x if is_finite(leg.rotation.x) else 0.0
	var desired_x: float = rest_rot_x + offset_rad
	leg.rotation.x = lerp_angle(cur_x, desired_x, blend)


# ==============================================================================
# Public Read-Only State & Telemetry Getters
# ==============================================================================

func get_ai_state() -> int:
	return _ai_state


func get_ai_state_name() -> StringName:
	match _ai_state:
		AIState.POUNCE_WINDUP:
			return &"pounce_windup"
		AIState.POUNCE_AIRBORNE:
			return &"pounce_airborne"
		AIState.POUNCE_RECOVERY:
			return &"pounce_recovery"
		AIState.MELEE_SLASH:
			return &"melee_slash"
		_:
			return &"stalk"


func is_pouncing() -> bool:
	return _ai_state == AIState.POUNCE_WINDUP or _ai_state == AIState.POUNCE_AIRBORNE


func is_pounce_airborne() -> bool:
	return _ai_state == AIState.POUNCE_AIRBORNE


func get_rear_weakpoint() -> Area3D:
	if _rear_weakpoint_area != null and is_instance_valid(_rear_weakpoint_area):
		return _rear_weakpoint_area
	return null
