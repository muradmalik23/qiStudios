class_name HotBoxMortar
extends "res://entities/enemies/EnemyBase.gd"
## MK-VI Hot-Box Mortar (&"enemy_hotbox_mortar") — Heavy Tracked Siege Artillery (Wave 2E / M3C-2B).
## Anchors outrigger stabilizers (Stabilizer_L/R flush to Y=0.000m) with zero horizontal drift
## within 10m-55m, hinges MortarHatchPivot UP & BACK to +75 deg (+X) to strictly gate its 2.5x
## dorsal weakpoint (set_weakpoint_active + HatchArmorCollision), and lobs NaN-safe ballistic
## thermobaric AoE shells (damage_type=&"thermite", aoe_radius=5.5m).
##
## EMP Hatch Behavior Contract:
## - While is_emp_stunned() is active, EnemyBase._physics_process() halts _ai_tick(), freezing all
##   hydraulic actuators in place (zero movement, zero firing) and aborting any armed shot telegraph.
## - If EMP hits while closed (hatch < 52 deg), the 2.5x weakpoint stays strictly disabled (1.0x).
## - If EMP hits while the hatch is open (HATCH_OPENING / FIRING / VENTING), _on_emp_stunned()
##   aborts the shot and queues _state = SiegeState.HATCH_CLOSING so that once EMP expires, the
##   hatch smoothly closes back to 0.0 rad and disables the 2.5x weakpoint (while remaining open
##   during the EMP window if already past 52 deg as a tactical reward).

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")

enum SiegeState {
	MOBILE,
	ANCHORING,
	HATCH_OPENING,
	FIRING,
	VENTING,
	HATCH_CLOSING,
	ANCHORED_COOLDOWN,
	UNANCHORING,
}

const WEAKPOINT_RADIUS: float = 0.42
const WEAKPOINT_MULTIPLIER: float = 2.5

const HATCH_CLOSED_RAD: float = 0.0
const HATCH_OPEN_RAD: float = deg_to_rad(75.0)
const HATCH_WEAKPOINT_THRESHOLD_RAD: float = deg_to_rad(52.0)
const HATCH_SWING_SPEED_RAD: float = 6.0

const ANCHOR_DEPLOY_SEC: float = 0.17
const UNANCHOR_RETRACT_SEC: float = 0.40
const FIRE_TELEGRAPH_SEC: float = 0.35
const VENT_OPEN_DURATION_SEC: float = 1.45
const FIRE_CYCLE_COOLDOWN_SEC: float = 1.20
const RETREAT_WALL_FALLBACK_SEC: float = 1.20

const MORTAR_GRAVITY: float = 18.0
const MORTAR_APEX_CLEARANCE_MIN: float = 4.5
const MORTAR_APEX_CLEARANCE_PER_M: float = 0.22
const MORTAR_SHELL_SCALE: float = 2.6
const COLOR_MORTAR_SHELL: Color = Color(1.0, 0.24, 0.08, 1.0)

const FALLBACK_SOCKET_WEAKPOINT: Vector3 = Vector3(0.0, 1.14, 0.04)
const FALLBACK_SOCKET_MUZZLE: Vector3 = Vector3(0.0, 1.38, 0.04)
const FALLBACK_SOCKET_EYE: Vector3 = Vector3(0.0, 0.80, -0.82)
const FALLBACK_SOCKET_EXHAUST: Vector3 = Vector3(0.0, 1.34, 0.76)

@export var display_name: String = "MK-VI Hot-Box Mortar"
@export var mortar_damage: float = 42.0
@export var mortar_aoe_radius: float = 5.5
@export var min_siege_range: float = 10.0
@export var max_siege_range: float = 55.0

# Public read-only combat telemetry for M4 & verification probes
var shots_fired_count: int = 0
var fallback_detonations_count: int = 0
var last_launch_origin: Vector3 = Vector3.ZERO
var last_launch_velocity: Vector3 = Vector3.ZERO
var last_flight_time_sec: float = 0.0
var last_target_position: Vector3 = Vector3.ZERO

# Internal siege FSM & actuator state
var _state: int = SiegeState.MOBILE
var _state_timer: float = 0.0
var _retreat_wall_timer: float = 0.0
var _hatch_angle_rad: float = HATCH_CLOSED_RAD
var _stabilizer_deploy_alpha: float = 0.0
var _locked_target_pos: Vector3 = Vector3.ZERO
var _shot_fired_this_cycle: bool = false

# Weakpoint, armor collider & optional visual handles (strictly null-safe for .glb overrides)
var _hatch_weakpoint: Area3D = null
var _hatch_armor_shape: CollisionShape3D = null
var _hatch_pivot: Node3D = null
var _hatch_rest_rot_x: float = 0.0
var _stab_l: Node3D = null
var _stab_r: Node3D = null
var _stab_l_rest_pos: Vector3 = Vector3(-0.62, 0.38, 0.0)
var _stab_l_rest_rot: Vector3 = Vector3.ZERO
var _stab_r_rest_pos: Vector3 = Vector3(0.62, 0.38, 0.0)
var _stab_r_rest_rot: Vector3 = Vector3.ZERO

# Pure-Dictionary zero-orphan ballistic shells used ONLY when ProjectileManager is unmounted
var _fallback_shells: Array[Dictionary] = []


func _init() -> void:
	enemy_type = SchemasScript.ENEMY_HOTBOX_MORTAR
	display_name = "MK-VI Hot-Box Mortar"
	max_hp = 360.0
	hp = 360.0
	max_shield = 100.0
	shield = 100.0
	move_speed = 4.2
	preferred_range = 32.0
	detection_range = 85.0
	default_weakpoint_multiplier = WEAKPOINT_MULTIPLIER
	bounty_credits = 85


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if not _fallback_shells.is_empty():
		_step_fallback_shells(dt)


# ==============================================================================
# Visual Hydration, Fallback Sockets & Hatch-Gated 2.5x Weakpoint Lifecycle
# ==============================================================================

func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_hotbox_mortar()


func _setup_archetype_visual_and_weakpoints() -> void:
	# Do NOT call super._setup_archetype_visual_and_weakpoints() to avoid duplicate weakpoints.
	_hatch_armor_shape = get_node_or_null("HatchArmorCollision") as CollisionShape3D

	var socket_parent: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self
	var wp_mult: float = default_weakpoint_multiplier if (is_finite(default_weakpoint_multiplier) and default_weakpoint_multiplier > 0.0) else WEAKPOINT_MULTIPLIER

	if get_socket(&"Socket_Weakpoint") == null:
		var fallback_wp := Marker3D.new()
		fallback_wp.name = "Socket_Weakpoint"
		fallback_wp.position = FALLBACK_SOCKET_WEAKPOINT
		fallback_wp.set_meta(&"weakpoint_radius", WEAKPOINT_RADIUS)
		fallback_wp.set_meta(&"weakpoint_multiplier", wp_mult)
		fallback_wp.set_meta(&"weakpoint_id", &"dorsal_mortar_hatch")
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

	if get_socket(&"Socket_Exhaust") == null:
		var fallback_exhaust := Marker3D.new()
		fallback_exhaust.name = "Socket_Exhaust"
		fallback_exhaust.position = FALLBACK_SOCKET_EXHAUST
		socket_parent.add_child(fallback_exhaust)

	_cache_optional_visual_parts()

	if _hatch_weakpoint == null or not is_instance_valid(_hatch_weakpoint):
		_hatch_weakpoint = register_weakpoint_area(
			&"Socket_Weakpoint",
			WEAKPOINT_RADIUS,
			wp_mult,
			"Weakpoint_DorsalMortarHatch"
		)

	# Enforce strict closed-hatch invariant on _ready(): hatch 0 deg, weakpoint OFF, armor ON.
	_state = SiegeState.MOBILE
	_state_timer = 0.0
	_hatch_angle_rad = HATCH_CLOSED_RAD
	_stabilizer_deploy_alpha = 0.0
	_shot_fired_this_cycle = false
	_sync_hatch_weakpoint_state()
	_apply_visual_articulation()


func _cache_optional_visual_parts() -> void:
	_hatch_pivot = null
	_hatch_rest_rot_x = 0.0
	_stab_l = null
	_stab_r = null
	_stab_l_rest_pos = Vector3(-0.62, 0.38, 0.0)
	_stab_l_rest_rot = Vector3.ZERO
	_stab_r_rest_pos = Vector3(0.62, 0.38, 0.0)
	_stab_r_rest_rot = Vector3.ZERO

	if visual_root == null or not is_instance_valid(visual_root):
		return

	var found_hatch: Node = visual_root.find_child("MortarHatchPivot", true, false)
	if found_hatch is Node3D:
		_hatch_pivot = found_hatch as Node3D
		_hatch_rest_rot_x = _hatch_pivot.rotation.x if is_finite(_hatch_pivot.rotation.x) else 0.0

	var found_sl: Node = visual_root.find_child("Stabilizer_L", true, false)
	if found_sl is Node3D:
		_stab_l = found_sl as Node3D
		_stab_l_rest_pos = _sanitize_vec3_static(_stab_l.position)
		_stab_l_rest_rot = _sanitize_vec3_static(_stab_l.rotation)

	var found_sr: Node = visual_root.find_child("Stabilizer_R", true, false)
	if found_sr is Node3D:
		_stab_r = found_sr as Node3D
		_stab_r_rest_pos = _sanitize_vec3_static(_stab_r.position)
		_stab_r_rest_rot = _sanitize_vec3_static(_stab_r.rotation)


func _sync_hatch_weakpoint_state() -> void:
	var wp_should_be_active: bool = (
		not is_dead
		and is_anchored()
		and _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD
	)
	if _hatch_weakpoint != null and is_instance_valid(_hatch_weakpoint):
		set_weakpoint_active(_hatch_weakpoint, wp_should_be_active)
	if _hatch_armor_shape != null and is_instance_valid(_hatch_armor_shape):
		_hatch_armor_shape.disabled = wp_should_be_active or is_dead


func apply_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	# Strictly gate weakpoint crit scaling & Cyber-RAM kill refunds on open-hatch exposure,
	# preventing closed-hatch bypass even if _hatch_weakpoint was freed mid-tick.
	var allowed_wp: bool = is_weakpoint and is_weakpoint_exposed()
	return super.apply_damage(amount, hit_pos, source, damage_type, allowed_wp)


func apply_weakpoint_damage(
	amount: float,
	weakpoint_area: Variant,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic"
) -> float:
	if not is_weakpoint_exposed():
		return super.apply_damage(amount, hit_pos, source, damage_type, false)
	return super.apply_weakpoint_damage(amount, weakpoint_area, hit_pos, source, damage_type)


func _apply_visual_articulation() -> void:
	var clamped_hatch: float = clampf(_hatch_angle_rad if is_finite(_hatch_angle_rad) else 0.0, HATCH_CLOSED_RAD, HATCH_OPEN_RAD)
	if _hatch_pivot != null and is_instance_valid(_hatch_pivot):
		_hatch_pivot.rotation.x = _hatch_rest_rot_x + clamped_hatch

	var raw_alpha: float = clampf(_stabilizer_deploy_alpha if is_finite(_stabilizer_deploy_alpha) else 0.0, 0.0, 1.0)
	var s: float = raw_alpha * raw_alpha * (3.0 - 2.0 * raw_alpha)

	# Stowed (s=0): +0.04m lift & +/-14 deg outward swing (12cm road clearance).
	# Deployed (s=1): +/-0.08m outward, -0.04m downward, 0 deg brace -> foot bottom at exact Y=0.000m.
	if _stab_l != null and is_instance_valid(_stab_l):
		_stab_l.position = _stab_l_rest_pos + Vector3(-0.08 * s, lerpf(0.04, -0.04, s), 0.0)
		_stab_l.rotation = Vector3(
			_stab_l_rest_rot.x,
			_stab_l_rest_rot.y,
			_stab_l_rest_rot.z - deg_to_rad(14.0) * (1.0 - s)
		)
	if _stab_r != null and is_instance_valid(_stab_r):
		_stab_r.position = _stab_r_rest_pos + Vector3(0.08 * s, lerpf(0.04, -0.04, s), 0.0)
		_stab_r.rotation = Vector3(
			_stab_r_rest_rot.x,
			_stab_r_rest_rot.y,
			_stab_r_rest_rot.z + deg_to_rad(14.0) * (1.0 - s)
		)


# ==============================================================================
# Siege Artillery FSM (Zero Horizontal Drift While Anchored)
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	var has_target: bool = target != null and is_instance_valid(target)
	var target_pos: Vector3 = _resolve_target_world_pos(target) if has_target else Vector3.ZERO
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var flat_dist: float = Vector2(target_pos.x - my_pos.x, target_pos.z - my_pos.z).length() if has_target else INF

	var safe_min_range: float = clampf(min_siege_range if is_finite(min_siege_range) else 10.0, 2.0, 40.0)
	var safe_max_range: float = clampf(max_siege_range if is_finite(max_siege_range) else 55.0, safe_min_range + 5.0, 120.0)

	match _state:
		SiegeState.MOBILE:
			_hatch_angle_rad = move_toward(_hatch_angle_rad, HATCH_CLOSED_RAD, HATCH_SWING_SPEED_RAD * delta)
			_stabilizer_deploy_alpha = move_toward(_stabilizer_deploy_alpha, 0.0, delta / UNANCHOR_RETRACT_SEC)
			if not has_target:
				_retreat_wall_timer = 0.0
				velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			else:
				safe_look_at_horizontal(target_pos, delta, 4.5)
				var spd: float = get_effective_move_speed()
				var to_dir: Vector3 = safe_direction_to(
					Vector3(my_pos.x, 0.0, my_pos.z),
					Vector3(target_pos.x, 0.0, target_pos.z)
				)
				if flat_dist > safe_max_range:
					_retreat_wall_timer = 0.0
					velocity.x = move_toward(velocity.x, to_dir.x * spd, 14.0 * delta)
					velocity.z = move_toward(velocity.z, to_dir.z * spd, 14.0 * delta)
				elif flat_dist < safe_min_range:
					var back_spd: float = spd * 0.75
					velocity.x = move_toward(velocity.x, -to_dir.x * back_spd, 14.0 * delta)
					velocity.z = move_toward(velocity.z, -to_dir.z * back_spd, 14.0 * delta)
					if is_on_wall():
						_retreat_wall_timer += delta
						if _retreat_wall_timer >= RETREAT_WALL_FALLBACK_SEC:
							_enter_anchoring(target_pos)
					else:
						_retreat_wall_timer = 0.0
				else:
					_enter_anchoring(target_pos)

		SiegeState.ANCHORING:
			velocity.x = 0.0
			velocity.z = 0.0
			_hatch_angle_rad = HATCH_CLOSED_RAD
			if not has_target:
				_state = SiegeState.UNANCHORING
				_state_timer = 0.0
			else:
				if _stabilizer_deploy_alpha < 0.5:
					safe_look_at_horizontal(target_pos, delta, 3.0)
				_locked_target_pos = target_pos
				_stabilizer_deploy_alpha = move_toward(_stabilizer_deploy_alpha, 1.0, delta / ANCHOR_DEPLOY_SEC)
				_state_timer += delta
				if _stabilizer_deploy_alpha >= 1.0 - 1e-4:
					_stabilizer_deploy_alpha = 1.0
					_state = SiegeState.HATCH_OPENING
					_state_timer = 0.0

		SiegeState.HATCH_OPENING:
			velocity.x = 0.0
			velocity.z = 0.0
			_stabilizer_deploy_alpha = 1.0
			if not has_target:
				_state = SiegeState.HATCH_CLOSING
				_state_timer = 0.0
			else:
				_locked_target_pos = target_pos
				_hatch_angle_rad = move_toward(_hatch_angle_rad, HATCH_OPEN_RAD, HATCH_SWING_SPEED_RAD * delta)
				if _hatch_angle_rad >= HATCH_OPEN_RAD - 1e-4:
					_hatch_angle_rad = HATCH_OPEN_RAD
					_state = SiegeState.FIRING
					_state_timer = 0.0
					_shot_fired_this_cycle = false

		SiegeState.FIRING:
			velocity.x = 0.0
			velocity.z = 0.0
			_stabilizer_deploy_alpha = 1.0
			_hatch_angle_rad = HATCH_OPEN_RAD
			if not has_target:
				_state = SiegeState.HATCH_CLOSING
				_state_timer = 0.0
			else:
				_locked_target_pos = target_pos
				_state_timer += delta
				if not _shot_fired_this_cycle and _state_timer >= FIRE_TELEGRAPH_SEC:
					_shot_fired_this_cycle = true
					fire_mortar_shell(_locked_target_pos)
					_state = SiegeState.VENTING
					_state_timer = 0.0

		SiegeState.VENTING:
			velocity.x = 0.0
			velocity.z = 0.0
			_stabilizer_deploy_alpha = 1.0
			_hatch_angle_rad = HATCH_OPEN_RAD
			if not has_target:
				_state = SiegeState.HATCH_CLOSING
				_state_timer = 0.0
			else:
				_state_timer += delta
				if _state_timer >= VENT_OPEN_DURATION_SEC:
					_state = SiegeState.HATCH_CLOSING
					_state_timer = 0.0

		SiegeState.HATCH_CLOSING:
			velocity.x = 0.0
			velocity.z = 0.0
			_stabilizer_deploy_alpha = 1.0
			_hatch_angle_rad = move_toward(_hatch_angle_rad, HATCH_CLOSED_RAD, HATCH_SWING_SPEED_RAD * delta)
			if _hatch_angle_rad <= HATCH_CLOSED_RAD + 1e-4:
				_hatch_angle_rad = HATCH_CLOSED_RAD
				_state_timer = 0.0
				if has_target:
					_state = SiegeState.ANCHORED_COOLDOWN
				else:
					_state = SiegeState.UNANCHORING

		SiegeState.ANCHORED_COOLDOWN:
			velocity.x = 0.0
			velocity.z = 0.0
			_stabilizer_deploy_alpha = 1.0
			_hatch_angle_rad = HATCH_CLOSED_RAD
			if not has_target:
				_state = SiegeState.UNANCHORING
				_state_timer = 0.0
			else:
				_state_timer += delta
				if _state_timer >= FIRE_CYCLE_COOLDOWN_SEC:
					var hold_min: float = maxf(2.0, safe_min_range - 2.0)
					var hold_max: float = safe_max_range + 5.0
					if flat_dist >= hold_min and flat_dist <= hold_max:
						_locked_target_pos = target_pos
						_state = SiegeState.HATCH_OPENING
						_state_timer = 0.0
					else:
						_state = SiegeState.UNANCHORING
						_state_timer = 0.0

		SiegeState.UNANCHORING:
			velocity.x = 0.0
			velocity.z = 0.0
			_hatch_angle_rad = HATCH_CLOSED_RAD
			_stabilizer_deploy_alpha = move_toward(_stabilizer_deploy_alpha, 0.0, delta / UNANCHOR_RETRACT_SEC)
			_state_timer += delta
			if _stabilizer_deploy_alpha <= 1e-4:
				_stabilizer_deploy_alpha = 0.0
				_state = SiegeState.MOBILE
				_state_timer = 0.0

	_sync_hatch_weakpoint_state()
	_apply_visual_articulation()


func _enter_anchoring(target_pos: Vector3) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_retreat_wall_timer = 0.0
	_locked_target_pos = sanitize_vec3(target_pos)
	_state = SiegeState.ANCHORING
	_state_timer = 0.0


# ==============================================================================
# Apex-Parameterized NaN-Safe Ballistic Solver & Thermobaric AoE Shell Launch
# ==============================================================================

static func _sanitize_vec3_static(v: Vector3) -> Vector3:
	return Vector3(
		v.x if is_finite(v.x) else 0.0,
		v.y if is_finite(v.y) else 0.0,
		v.z if is_finite(v.z) else 0.0
	)


static func solve_ballistic_arc(
	origin: Vector3,
	target_pos: Vector3,
	gravity: float = MORTAR_GRAVITY
) -> Dictionary:
	var safe_origin: Vector3 = _sanitize_vec3_static(origin)
	var safe_target: Vector3 = _sanitize_vec3_static(target_pos)
	var g: float = clampf(gravity if (is_finite(gravity) and gravity > 0.0) else MORTAR_GRAVITY, 1.0, 120.0)

	var horiz := Vector3(safe_target.x - safe_origin.x, 0.0, safe_target.z - safe_origin.z)
	var horiz_dist: float = horiz.length()
	if not is_finite(horiz_dist):
		horiz = Vector3.ZERO
		horiz_dist = 0.0
	elif horiz_dist > 120.0:
		horiz = horiz * (120.0 / horiz_dist)
		horiz_dist = 120.0

	var apex_clearance: float = clampf(
		MORTAR_APEX_CLEARANCE_MIN + horiz_dist * MORTAR_APEX_CLEARANCE_PER_M,
		4.5,
		16.0
	)
	var y_apex: float = maxf(safe_origin.y, safe_target.y) + apex_clearance
	var h_up: float = maxf(0.5, y_apex - safe_origin.y)
	var h_down: float = maxf(0.5, y_apex - safe_target.y)

	var vy: float = sqrt(2.0 * g * h_up)
	var t_up: float = vy / g
	var t_down: float = sqrt(2.0 * h_down / g)
	var flight_time: float = maxf(0.25, t_up + t_down)

	var vx: float = horiz.x / flight_time
	var vz: float = horiz.z / flight_time
	# Compensate 120 Hz symplectic Euler half-step drop (0.5 * g * dt) in ProjectileManager.
	var launch_vel: Vector3 = _sanitize_vec3_static(Vector3(
		vx,
		vy + 0.5 * g * (1.0 / 120.0),
		vz
	))

	var raw_speed: float = launch_vel.length()
	var launch_dir: Vector3 = Vector3.UP
	var launch_speed: float = 12.0
	if is_finite(raw_speed) and raw_speed > 1e-4:
		launch_dir = launch_vel / raw_speed
		launch_speed = clampf(raw_speed, 6.0, 95.0)
		launch_vel = launch_dir * launch_speed

	var lifetime_sec: float = clampf(flight_time + 2.5, 4.5, 60.0)
	return {
		"velocity": launch_vel,
		"direction": launch_dir,
		"speed": launch_speed,
		"flight_time": flight_time,
		"lifetime_sec": lifetime_sec,
		"apex_y": y_apex,
	}


func fire_mortar_shell(target_pos: Vector3) -> Node3D:
	var launch_origin: Vector3 = get_muzzle_position()
	var safe_target: Vector3 = _sanitize_vec3_static(target_pos)
	var arc: Dictionary = solve_ballistic_arc(launch_origin, safe_target, MORTAR_GRAVITY)
	var launch_dir: Vector3 = arc["direction"] as Vector3
	var launch_speed: float = float(arc["speed"])
	var launch_vel: Vector3 = arc["velocity"] as Vector3
	var flight_time: float = float(arc["flight_time"])
	var lifetime_sec: float = float(arc["lifetime_sec"])

	var safe_dmg: float = maxf(0.0, mortar_damage if is_finite(mortar_damage) else 42.0)
	var safe_aoe: float = clampf(mortar_aoe_radius if is_finite(mortar_aoe_radius) else 5.5, 0.5, 30.0)
	var is_player_faction: bool = get_projectile_is_player_faction()
	var allow_hit_enemies: bool = is_iff_frenzied()

	shots_fired_count += 1
	last_launch_origin = launch_origin
	last_launch_velocity = launch_vel
	last_flight_time_sec = flight_time
	last_target_position = safe_target

	_play_sfx_3d(&"sfx_pete_stomp", launch_origin, -3.0)

	var pm: Node = get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		var extra: Dictionary = {
			"gravity": MORTAR_GRAVITY,
			"aoe_radius": safe_aoe,
			"hit_enemies": allow_hit_enemies,
			"lifetime_sec": lifetime_sec,
			"scale": MORTAR_SHELL_SCALE,
			"color": COLOR_MORTAR_SHELL,
		}
		var spawned: Variant = pm.call(
			&"spawn_projectile",
			launch_origin,
			launch_dir,
			launch_speed,
			safe_dmg,
			self,
			is_player_faction,
			&"thermite",
			extra
		)
		if spawned is Node3D:
			return spawned as Node3D
		return null

	# Zero-orphan pure-Dictionary fallback simulation when ProjectileManager is unmounted.
	_fallback_shells.append({
		"position": launch_origin,
		"velocity": launch_vel,
		"gravity": MORTAR_GRAVITY,
		"damage": safe_dmg,
		"aoe_radius": safe_aoe,
		"is_player": is_player_faction,
		"age": 0.0,
		"lifetime_sec": lifetime_sec,
		"target_y": safe_target.y,
	})
	return null


func _step_fallback_shells(dt: float) -> void:
	var space_state: PhysicsDirectSpaceState3D = null
	if is_inside_tree() and get_world_3d() != null:
		space_state = get_world_3d().direct_space_state

	var self_exclude: Array[RID] = _collect_self_rids()
	var idx: int = _fallback_shells.size() - 1
	while idx >= 0:
		var shell: Dictionary = _fallback_shells[idx]
		var age: float = float(shell["age"]) + dt
		var lifetime_sec: float = float(shell["lifetime_sec"])
		var prev_pos: Vector3 = shell["position"] as Vector3
		var vel: Vector3 = shell["velocity"] as Vector3
		var g: float = float(shell["gravity"])
		var target_y: float = float(shell["target_y"])
		var shell_is_player: bool = bool(shell.get("is_player", false))

		vel.y -= g * dt
		var next_pos: Vector3 = prev_pos + vel * dt
		if not next_pos.is_finite():
			_fallback_shells.remove_at(idx)
			idx -= 1
			continue

		var detonated: bool = false
		var impact_pos: Vector3 = next_pos

		if space_state != null and prev_pos.distance_squared_to(next_pos) > 1e-8:
			var query_mask: int = (
				(PhysicsLayersScript.MASK_PROJ_PLAYER & ~PhysicsLayersScript.INTERACT_HACK)
				if shell_is_player
				else PhysicsLayersScript.MASK_PROJ_ENEMY
			)
			var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				prev_pos, next_pos, query_mask, self_exclude, true, true
			)
			var hit: Dictionary = space_state.intersect_ray(query)
			if not hit.is_empty():
				var hp_v: Variant = hit.get("position", next_pos)
				impact_pos = (hp_v as Vector3) if (hp_v is Vector3 and (hp_v as Vector3).is_finite()) else next_pos
				detonated = true

		if not detonated and vel.y < 0.0 and next_pos.y <= target_y:
			impact_pos = Vector3(next_pos.x, target_y, next_pos.z)
			detonated = true

		if not detonated and age >= lifetime_sec:
			impact_pos = next_pos
			detonated = true

		if detonated:
			_detonate_fallback_thermite(impact_pos, float(shell["aoe_radius"]), float(shell["damage"]), shell_is_player)
			_fallback_shells.remove_at(idx)
		else:
			shell["age"] = age
			shell["position"] = next_pos
			shell["velocity"] = vel
		idx -= 1


func _detonate_fallback_thermite(
	impact_pos: Vector3,
	radius_m: float,
	damage_amount: float,
	shell_is_player: bool = false
) -> void:
	fallback_detonations_count += 1
	_play_sfx_3d(&"sfx_explosion", impact_pos, -1.0)
	if not is_inside_tree() or get_tree() == null or damage_amount <= 0.0:
		return

	var player_vehicle_ids: Dictionary = {}
	if shell_is_player:
		for raw_player: Node in get_tree().get_nodes_in_group(&"player"):
			if not is_instance_valid(raw_player):
				continue
			if raw_player.has_method(&"is_in_vehicle") and bool(raw_player.call(&"is_in_vehicle")):
				if raw_player.has_method(&"get_active_vehicle"):
					var pveh_v: Variant = raw_player.call(&"get_active_vehicle")
					if is_instance_valid(pveh_v) and pveh_v is Node3D:
						player_vehicle_ids[(pveh_v as Node3D).get_instance_id()] = true

	var radius_sq: float = radius_m * radius_m
	var hit_ids: Dictionary = {}
	var groups_to_scan: Array[StringName] = [&"player", &"vehicles"]
	if shell_is_player:
		groups_to_scan = [&"enemies", &"vehicles"]
	for grp: StringName in groups_to_scan:
		for raw_node: Node in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(raw_node) or not (raw_node is Node3D) or raw_node == self:
				continue
			if raw_node.has_method(&"is_alive") and not bool(raw_node.call(&"is_alive")):
				continue
			if "is_dead" in raw_node and bool(raw_node.get("is_dead")):
				continue
			if shell_is_player and raw_node.is_in_group(&"player"):
				continue

			var target_node: Node3D = raw_node as Node3D
			var damage_recipient: Node3D = target_node
			if target_node.has_method(&"is_in_vehicle") and bool(target_node.call(&"is_in_vehicle")):
				if target_node.has_method(&"get_active_vehicle"):
					var veh_v: Variant = target_node.call(&"get_active_vehicle")
					if is_instance_valid(veh_v) and veh_v is Node3D:
						damage_recipient = veh_v as Node3D

			var rid: int = damage_recipient.get_instance_id()
			if shell_is_player and (damage_recipient.is_in_group(&"player") or player_vehicle_ids.has(rid)):
				continue
			if hit_ids.has(rid):
				continue

			var pos: Vector3 = _sanitize_vec3_static(damage_recipient.global_position)
			if impact_pos.distance_squared_to(pos) > radius_sq:
				continue

			hit_ids[rid] = true
			_apply_damage_to_node(damage_recipient, damage_amount, impact_pos, &"thermite")


func _collect_self_rids() -> Array[RID]:
	var rids: Array[RID] = [get_rid()]
	if _hatch_weakpoint != null and is_instance_valid(_hatch_weakpoint):
		rids.append(_hatch_weakpoint.get_rid())
	return rids


func _resolve_target_world_pos(target: Node3D) -> Vector3:
	if target == null or not is_instance_valid(target):
		return sanitize_vec3(global_position)
	if target.has_method(&"is_in_vehicle") and bool(target.call(&"is_in_vehicle")):
		if target.has_method(&"get_active_vehicle"):
			var veh_v: Variant = target.call(&"get_active_vehicle")
			if is_instance_valid(veh_v) and veh_v is Node3D:
				return sanitize_vec3((veh_v as Node3D).global_position)
	return sanitize_vec3(target.global_position)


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
# Deterministic EMP, Freeze, Blind, IFF Frenzy, Stagger & Death Hooks
# ==============================================================================

func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	var applied: bool = super.apply_stagger(duration_sec, bypass_immunity)
	if applied and _state == SiegeState.FIRING:
		_state_timer = 0.0
		_shot_fired_this_cycle = false
	return applied


@warning_ignore("unused_parameter")
func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	# Abort any armed shot; actuators stay frozen during EMP, then close hatch immediately on recovery.
	_shot_fired_this_cycle = false
	_state_timer = 0.0
	if _state == SiegeState.HATCH_OPENING or _state == SiegeState.FIRING or _state == SiegeState.VENTING:
		_state = SiegeState.HATCH_CLOSING
	_sync_hatch_weakpoint_state()


func _on_brittle_frozen_entered() -> void:
	# Ice locks actuators in place (brittle_frozen_speed_scale=0.0): if frozen while open,
	# player can chain 2.5x open-hatch weakpoint x 3.0x railgun shatter (7.5x total).
	_shot_fired_this_cycle = false
	_state_timer = 0.0


@warning_ignore("unused_parameter")
func _on_blinded(duration_sec: float, source: Node) -> void:
	_shot_fired_this_cycle = false
	_state_timer = 0.0
	if _state == SiegeState.HATCH_OPENING or _state == SiegeState.FIRING or _state == SiegeState.VENTING:
		_state = SiegeState.HATCH_CLOSING


@warning_ignore("unused_parameter")
func _on_iff_frenzy_entered(duration_sec: float, source: Node) -> void:
	# Reset armed shot timer so mortar immediately re-locks onto rival &"enemies" instead of player.
	_shot_fired_this_cycle = false
	if _state == SiegeState.FIRING:
		_state_timer = 0.0


@warning_ignore("unused_parameter")
func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	_shot_fired_this_cycle = false
	_state = SiegeState.HATCH_CLOSING
	_sync_hatch_weakpoint_state()


func _dead_physics_tick(delta: float) -> void:
	# Smoothly drop lid toward closed while weakpoint remains permanently disabled (is_dead == true),
	# and delegate collapse/char/scale-out animation to EnemyBase.
	if _hatch_angle_rad > HATCH_CLOSED_RAD:
		_hatch_angle_rad = move_toward(_hatch_angle_rad, HATCH_CLOSED_RAD, HATCH_SWING_SPEED_RAD * delta)
		_apply_visual_articulation()
	super._dead_physics_tick(delta)


# ==============================================================================
# Public Read-Only State & Telemetry Getters
# ==============================================================================

func get_siege_state() -> int:
	return _state


func get_siege_state_name() -> StringName:
	match _state:
		SiegeState.ANCHORING:
			return &"anchoring"
		SiegeState.HATCH_OPENING:
			return &"hatch_opening"
		SiegeState.FIRING:
			return &"firing"
		SiegeState.VENTING:
			return &"venting"
		SiegeState.HATCH_CLOSING:
			return &"hatch_closing"
		SiegeState.ANCHORED_COOLDOWN:
			return &"anchored_cooldown"
		SiegeState.UNANCHORING:
			return &"unanchoring"
		_:
			return &"mobile"


func is_anchored() -> bool:
	return (
		_state == SiegeState.HATCH_OPENING
		or _state == SiegeState.FIRING
		or _state == SiegeState.VENTING
		or _state == SiegeState.HATCH_CLOSING
		or _state == SiegeState.ANCHORED_COOLDOWN
	)


func is_hatch_open() -> bool:
	return _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD


func is_weakpoint_exposed() -> bool:
	return (
		not is_dead
		and is_anchored()
		and _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD
		and _hatch_weakpoint != null
		and is_instance_valid(_hatch_weakpoint)
		and _hatch_weakpoint.monitorable
	)


func get_hatch_angle_rad() -> float:
	return _hatch_angle_rad


func get_stabilizer_deploy_ratio() -> float:
	return _stabilizer_deploy_alpha


func get_hatch_weakpoint() -> Area3D:
	if _hatch_weakpoint != null and is_instance_valid(_hatch_weakpoint):
		return _hatch_weakpoint
	return null
