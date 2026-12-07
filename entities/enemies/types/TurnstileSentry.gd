extends "res://entities/enemies/EnemyBase.gd"
## Turnstile Sentry (registry id `sentry`), GDD §3: 400 HP / 200 shield stationary turnstile + minigun.
## Minigun: 10 hitscans/s at 2.5 dmg vs players (25 DPS), spread 4 deg -> 1.4 deg over the first 1 s, after a spin-up telegraph.
## HACKABLE: hold E on the BoilerKey card reader (back) for 4 s -> fights for the players for 30 s
## (set_faction(&"player", 30)). While hacked it targets robots itself and damages them via apply_damage
## (EnemyProjectiles only hit players), crediting the hacker.
## Script-only (EnemyRegistry .new()s it); mesh + collision are procedural. Host-authoritative; clients animate
## from net_aux:
##   bits 0-6   hack progress %      bit 7  hacked (player faction)
##   bit 8      barrels spinning     bit 9  firing
##   bits 10-15 hacked seconds left  bits 16-23 gun pitch byte (-60..+60 deg)

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

const HACK_HOLD_SEC: float = 4.0
const HACK_DURATION_SEC: float = 30.0
const HACK_RANGE_M: float = 3.6
const HACK_DECAY_PER_SEC: float = 1.5
const HACK_HOLD_PING_SEC: float = 0.25
const BTN_INTERACT: int = 8

const ATTACK_RANGE_M: float = 42.0
const FIRE_INTERVAL_SEC: float = 0.1
const SHOT_DAMAGE: float = 2.5  # vs players: 10 rps x 2.5 = 25 DPS (fairness pass; ~65 per full burst)
const ROBOT_SHOT_DAMAGE: float = 6.0  # hacked mode vs robots
const SPREAD_START_DEG: float = 4.0  # burst opens wide, tightens to SPREAD_DEG over SPREAD_RAMP_SEC
const SPREAD_RAMP_SEC: float = 1.0
const SPIN_UP_SEC: float = 0.8
const BURST_SEC: float = 2.6
const COOLDOWN_SEC: float = 1.3
const SPREAD_DEG: float = 1.4
const TURN_SPEED: float = 2.6
const PITCH_MAX: float = 1.0471976  # 60 deg
const PITCH_SPEED: float = 2.2
const ENGAGE_YAW_DEG: float = 30.0
const ROBOT_HIT_RADIUS_M: float = 0.85
const ROBOT_ASSIST_DEG: float = 25.0
const LOST_TARGET_GRACE_SEC: float = 0.5

const PH_IDLE: int = 0
const PH_SPINUP: int = 1
const PH_FIRING: int = 2
const PH_COOLDOWN: int = 3

const AUX_HACKED: int = 1 << 7
const AUX_SPINNING: int = 1 << 8
const AUX_FIRING: int = 1 << 9

const COL_RED := Color(1.0, 0.1, 0.07)
const COL_GOLD := Color(1.0, 0.76, 0.28)  # Boilermaker gold, pushed for bloom
const COL_CYAN := Color(0.25, 0.9, 1.0)
const COL_TRACER_RED := Color(1.0, 0.45, 0.15)
const COL_HULL := Color(0.12, 0.13, 0.16)
const COL_STEEL := Color(0.55, 0.57, 0.62)
const COL_PANEL := Color(0.82, 0.83, 0.86)

# --- host state
var _phase: int = PH_IDLE
var _phase_t: float = 0.0
var _shot_acc: float = 0.0
var _sfx_t: float = 0.0
var _no_target_t: float = 0.0
var _pitch: float = 0.0
var _hacker: Node3D = null
var _hack_owner: Node = null
var _hack_progress: float = 0.0
var _last_hold_ping_ms: int = -100000
var _tracer_toggle: bool = false
var _showcase: bool = false

## Host counters (tests / debugging)
var shots_fired: int = 0
var shots_hit_players: int = 0
var robot_hits: int = 0
var hacks_completed: int = 0

# --- decoded replicated state (all peers)
var _v_hack_pct: int = 0
var _v_hacked: bool = false
var _v_spinning: bool = false
var _v_firing: bool = false
var _v_secs: int = 0
var _v_pitch: float = 0.0

# --- visual parts
var _gun: Node3D = null
var _barrels: Node3D = null
var _arms: Node3D = null
var _muzzle_flash: Node3D = null
var _muzzle_light: OmniLight3D = null
var _status_mat: StandardMaterial3D = null
var _status_dim_mat: StandardMaterial3D = null
var _screen_mat: StandardMaterial3D = null
var _heat_mat: StandardMaterial3D = null
var _eye_mat: StandardMaterial3D = null
var _fob_mat: StandardMaterial3D = null
var _status_light: OmniLight3D = null
var _hacked_label: Label3D = null
var _sub_label: Label3D = null
var _progress_label: Label3D = null
var _front_sign: Label3D = null
var _screen_label: Label3D = null
var _hack_area: Area3D = null
var _vis_t: float = 0.0
var _spin: float = 0.0
var _barrel_angle: float = 0.0
var _arm_angle: float = 0.0
var _applied_hacked: int = -1


func _init() -> void:
	super._init()
	enemy_type = &"sentry"
	registry_id = &"sentry"
	enemy_display_name = "Turnstile Sentry"
	max_hp = 400.0
	max_shield = 200.0
	bounty_credits = 50
	taunt_pool = &"robot_sentry"
	taunt_cooldown_sec = 14.0
	move_speed = 0.0
	preferred_range = 30.0
	detection_range = 45.0
	leash_radius = 60.0
	default_weakpoint_multiplier = 2.0
	use_gravity = true
	can_be_staggered = true


func _ready() -> void:
	_build_collision()
	visual_root = _build_sentry_visual()
	add_child(visual_root)
	super._ready()
	_build_hack_area()
	_decode_aux()
	_animate(0.0)


func _setup_archetype_visual_and_weakpoints() -> void:
	# BoilerKey fob power cell on the back of the yoke: 2.0x, emissive cyan (rewards flanking / hackers).
	if _weakpoint_areas.is_empty():
		register_weakpoint_area(&"Socket_Weakpoint", 0.24, default_weakpoint_multiplier, "Weakpoint_BoilerKeyFob")


func knockback_scale() -> float:
	return 0.0  # bolted to the floor


func _should_run_ground_patrol() -> bool:
	return false  # stationary emplacement


func _tick_objective_walk(_dt: float) -> bool:
	return false  # stationary emplacement


# ==============================================================================
# Host simulation
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if is_dead:
		_hacker = null
		_hack_progress = 0.0
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		_tick_phase(dt)
		_tick_hack(dt)
	_publish_aux()
	_decode_aux()
	_animate(dt)


func _ai_tick(dt: float, target: Node3D) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	var has_t: bool = target != null and is_instance_valid(target) and has_current_target_los()
	var aim: Vector3 = Vector3.ZERO
	var dist: float = INF
	var yaw_err: float = PI
	if has_t:
		_no_target_t = 0.0
		aim = _aim_point_of(target)
		dist = global_position.distance_to(aim)
		if not _hack_locked():
			safe_look_at_horizontal(aim, dt, TURN_SPEED)
		yaw_err = _yaw_error_to(aim)
		var d: Vector3 = aim - _gun_pivot_pos()
		var h: float = Vector2(d.x, d.z).length()
		var want: float = clampf(atan2(d.y, maxf(h, 0.01)), -PITCH_MAX, PITCH_MAX)
		_pitch = move_toward(_pitch, want, PITCH_SPEED * dt)
	else:
		_no_target_t += dt
		_pitch = move_toward(_pitch, 0.0, 0.8 * dt)
	var engage: bool = has_t and dist <= ATTACK_RANGE_M
	match _phase:
		PH_IDLE:
			if engage and yaw_err <= deg_to_rad(ENGAGE_YAW_DEG):
				_set_phase(PH_SPINUP)
		PH_SPINUP:
			if not engage and _no_target_t > LOST_TARGET_GRACE_SEC:
				_set_phase(PH_IDLE)
			elif _phase_t >= SPIN_UP_SEC:
				_set_phase(PH_FIRING)
		PH_FIRING:
			_shot_acc += dt
			_sfx_t -= dt
			if _sfx_t <= 0.0:
				_sfx_t = 1.3
				net_sfx(&"minigun", get_muzzle_position(), -2.0)
			var guard: int = 0
			while _shot_acc >= FIRE_INTERVAL_SEC and guard < 4:
				_shot_acc -= FIRE_INTERVAL_SEC
				guard += 1
				_fire_round(target if has_t else null)
			if _phase_t >= BURST_SEC or (not engage and _no_target_t > LOST_TARGET_GRACE_SEC):
				_set_phase(PH_COOLDOWN)
		_:
			pass


func _tick_phase(dt: float) -> void:
	_phase_t += dt
	var blocked: bool = (
		is_emp_stunned() or is_staggered() or is_detoured() or is_blinded()
		or (is_brittle_frozen() and brittle_frozen_speed_scale <= 0.0)
	)
	if blocked and (_phase == PH_SPINUP or _phase == PH_FIRING):
		_set_phase(PH_COOLDOWN)
	if _phase == PH_COOLDOWN and _phase_t >= COOLDOWN_SEC:
		_set_phase(PH_IDLE)


func _set_phase(p: int) -> void:
	_phase = p
	_phase_t = 0.0
	match p:
		PH_SPINUP:
			_shot_acc = 0.0
			set_ai_state(AIState.TELEGRAPH, SPIN_UP_SEC + 0.2)
			net_sfx(&"enemy_laser_charge", get_muzzle_position(), -6.0)
			if not is_player_faction():
				try_taunt(&"attack", 0.3)
		PH_FIRING:
			_shot_acc = FIRE_INTERVAL_SEC  # first round immediately
			_sfx_t = 0.0
			set_ai_state(AIState.ATTACK)
		PH_COOLDOWN:
			set_ai_state(AIState.IDLE)
		_:
			set_ai_state(AIState.IDLE)


func _fire_round(target: Node3D) -> void:
	if not is_inside_tree():
		return
	var from: Vector3 = get_muzzle_position()
	var spread: float = deg_to_rad(lerpf(SPREAD_START_DEG, SPREAD_DEG, clampf(_phase_t / SPREAD_RAMP_SEC, 0.0, 1.0)))
	var dir: Vector3 = _jitter(_gun_forward(), spread)
	var to: Vector3 = from + dir * ATTACK_RANGE_M
	shots_fired += 1
	_tracer_toggle = not _tracer_toggle
	var hacked: bool = is_player_faction()
	if not hacked and (target == null or target.is_in_group(&"player")):
		var victim: Variant = fire_hitscan(from, to, SHOT_DAMAGE, {"color": COL_TRACER_RED, "width": 0.035, "dmg_type": &"kinetic"})
		if victim != null:
			shots_hit_players += 1
		return
	# Robots (when hacked / IFF frenzy), decoys, vehicles: EnemyProjectiles only hit players -> resolve here.
	# The gun barrels articulate a little inside the turret, so once the turret is roughly on a
	# (usually fast, strafing) robot, rounds go at its centre (+spread) instead of the lagging yaw.
	if target != null and is_instance_valid(target):
		var tp: Vector3 = _aim_point_of(target)
		if _yaw_error_to(tp) <= deg_to_rad(ROBOT_ASSIST_DEG):
			var to_t: Vector3 = tp - from
			if to_t.is_finite() and to_t.length_squared() > 0.01:
				dir = _jitter(to_t.normalized(), spread)
				to = from + dir * ATTACK_RANGE_M
	var end: Vector3 = _clip_world(from, to)
	if target != null and is_instance_valid(target):
		var ap: Vector3 = _aim_point_of(target)
		if _point_near_segment(ap, from, end, ROBOT_HIT_RADIUS_M):
			_damage_target(target, ROBOT_SHOT_DAMAGE, ap)
			end = ap
	if _tracer_toggle:
		telegraph_line(from, end, 0.07, COL_GOLD if hacked else COL_TRACER_RED, 0.03)


func _damage_target(t: Node3D, amount: float, pos: Vector3) -> void:
	if t == null or not is_instance_valid(t) or not t.has_method(&"apply_damage"):
		return
	robot_hits += 1
	var src: Node = self
	if is_player_faction() and _hack_owner != null and is_instance_valid(_hack_owner):
		src = _hack_owner  # kill credit / bounty goes to the hacker
	if "faction" in t:
		t.call(&"apply_damage", amount, &"kinetic", src, pos)
	else:
		damage_player(t, amount, &"kinetic", pos)


# ==============================================================================
# Hack (host-authoritative). PlayerController.try_interact() -> interact(player) on press;
# progress continues while the player's synced input holds BTN_INTERACT (or interact_hold() pings).
# ==============================================================================

func interact(actor: Node) -> bool:
	if not is_net_authority():
		return false
	return _begin_hack(actor)


## Optional per-frame hook (docs/pve/requests/enemies_to_combat_hold_interact.md).
func interact_hold(actor: Node, _delta: float = 0.0) -> void:
	if not is_net_authority():
		return
	if _hacker == null:
		_begin_hack(actor)
	if actor == _hacker:
		_last_hold_ping_ms = Time.get_ticks_msec()


func can_interact(actor: Node = null) -> bool:
	if is_dead or is_player_faction():
		return false
	if actor != null and actor is Node3D and is_inside_tree():
		return (actor as Node3D).global_position.distance_to(global_position) <= HACK_RANGE_M + 0.5
	return true


func get_interaction_prompt() -> String:
	if is_dead:
		return ""
	if _v_hacked:
		return "Turnstile Sentry: BoilerKey approved (%ds left)" % _v_secs
	if _v_hack_pct > 0:
		return "Approving BoilerKey push... %d%%  (keep holding [E])" % _v_hack_pct
	return "Hold [E]: Hack Turnstile Sentry (BoilerKey push, 4 s)"


func get_hack_progress() -> float:
	return clampf(_hack_progress / HACK_HOLD_SEC, 0.0, 1.0)


func is_hacked() -> bool:
	return is_player_faction()


func _begin_hack(actor: Node) -> bool:
	if is_dead or is_player_faction() or actor == null or not is_instance_valid(actor) or not (actor is Node3D):
		return false
	if not actor.is_in_group(&"player"):
		return false
	if actor.has_method(&"is_alive") and not _as_bool(actor.call(&"is_alive")):
		return false
	if not is_inside_tree() or (actor as Node3D).global_position.distance_to(global_position) > HACK_RANGE_M + 0.5:
		return false
	if _hacker != null and is_instance_valid(_hacker) and _hacker != actor:
		return false
	if _hacker != actor:
		_hacker = actor as Node3D
		net_sfx(&"enemy_laser_charge", global_position + Vector3(0.0, 1.2, 0.0), -8.0)
	_last_hold_ping_ms = Time.get_ticks_msec()
	return true


func _actor_holding(actor: Node) -> bool:
	if actor == null or not is_instance_valid(actor):
		return false
	if Time.get_ticks_msec() - _last_hold_ping_ms <= int(HACK_HOLD_PING_SEC * 1000.0):
		return true
	if actor.has_method(&"get_input_node"):
		var inp: Variant = actor.call(&"get_input_node")
		if inp is Object and is_instance_valid(inp) and (inp as Object).has_method(&"is_held"):
			return _as_bool((inp as Object).call(&"is_held", BTN_INTERACT))
	return false


func _tick_hack(dt: float) -> void:
	if is_player_faction():
		_hacker = null
		_hack_progress = 0.0
		return
	var holding: bool = false
	if _hacker != null and is_instance_valid(_hacker) and _hacker.is_inside_tree():
		var alive: bool = not _hacker.has_method(&"is_alive") or _as_bool(_hacker.call(&"is_alive"))
		var in_range: bool = _hacker.global_position.distance_to(global_position) <= HACK_RANGE_M + 0.5
		holding = alive and in_range and _actor_holding(_hacker)
	if holding:
		_hack_progress += dt
		if _hack_progress >= HACK_HOLD_SEC:
			_complete_hack()
	else:
		_hacker = null
		_hack_progress = maxf(0.0, _hack_progress - HACK_DECAY_PER_SEC * dt)


func _complete_hack() -> void:
	_hack_owner = _hacker
	_hacker = null
	_hack_progress = 0.0
	hacks_completed += 1
	set_faction(&"player", HACK_DURATION_SEC)
	net_fx(&"sentry_hacked", global_position + Vector3(0.0, 1.6, 0.0))
	net_sfx(&"weakpoint_crit", global_position + Vector3(0.0, 1.2, 0.0), -3.0)


func _on_faction_changed() -> void:
	super._on_faction_changed()
	_current_target = null
	_has_target_los = false
	_no_target_t = 0.0
	if _phase != PH_IDLE:
		_phase = PH_COOLDOWN
		_phase_t = COOLDOWN_SEC * 0.5
	if not is_player_faction():
		_hack_owner = null
		if is_net_authority() and not is_dead and is_inside_tree():
			net_fx(&"sentry_restored", global_position + Vector3(0.0, 1.6, 0.0))
			try_taunt(&"spot", 1.0)


func _hack_locked() -> bool:
	return _hack_progress > 0.0 and not is_player_faction()


func _publish_aux() -> void:
	var a: int = 0
	if _showcase:
		return
	var pct: int = clampi(int(round(get_hack_progress() * 100.0)), 0, 100)
	a |= pct & 0x7F
	if is_player_faction():
		a |= AUX_HACKED
		a |= (clampi(int(ceil(_faction_timer)), 0, 63) & 0x3F) << 10
	if _phase == PH_SPINUP or _phase == PH_FIRING:
		a |= AUX_SPINNING
	if _phase == PH_FIRING:
		a |= AUX_FIRING
	var pb: int = clampi(int(round((rad_to_deg(_pitch) + 60.0) / 120.0 * 255.0)), 0, 255)
	a |= pb << 16
	net_aux = a


func _decode_aux() -> void:
	var a: int = net_aux
	_v_hack_pct = a & 0x7F
	_v_hacked = (a & AUX_HACKED) != 0
	_v_spinning = (a & AUX_SPINNING) != 0
	_v_firing = (a & AUX_FIRING) != 0
	_v_secs = (a >> 10) & 0x3F
	_v_pitch = deg_to_rad(float((a >> 16) & 0xFF) / 255.0 * 120.0 - 60.0)


# ==============================================================================
# Death / FX hooks
# ==============================================================================

func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	super._on_death(was_weakpoint_kill, source)
	_hacker = null
	_hack_progress = 0.0
	_phase = PH_IDLE
	_disable_hack_area()


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	_disable_hack_area()
	for l: Label3D in [_hacked_label, _sub_label, _progress_label]:
		if l != null and is_instance_valid(l):
			l.visible = false
	if _muzzle_flash != null:
		_muzzle_flash.visible = false
	if _muzzle_light != null:
		_muzzle_light.visible = false


func _death_scrap_color() -> Color:
	return COL_GOLD if _v_hacked else Color(1.0, 0.3, 0.1)


func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"sentry_hacked":
			_spawn_burst(a, COL_GOLD)
		&"sentry_restored":
			_spawn_burst(a, COL_RED)
		_:
			super._play_fx(kind, a, b, f, s)


func _spawn_burst(pos: Vector3, col: Color) -> void:
	if not is_inside_tree() or EnemyFXScript.is_headless():
		return
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
	if host == null:
		return
	var burst: GeometryInstance3D = EnemyFXScript.make_spark_burst(28, col, 7.0)
	if burst == null:
		return
	host.add_child(burst)
	burst.global_position = pos
	get_tree().create_timer(2.0).timeout.connect(burst.queue_free)


func _disable_hack_area() -> void:
	if _hack_area != null and is_instance_valid(_hack_area):
		_hack_area.collision_layer = 0
		_hack_area.monitorable = false


func _client_visual_tick(delta: float) -> void:
	_decode_aux()
	_animate(delta)


# ==============================================================================
# Helpers
# ==============================================================================

func _aim_point_of(t: Node3D) -> Vector3:
	var p: Vector3 = sanitize_vec3(t.global_position)
	if "faction" in t:
		if "use_gravity" in t and _as_bool(t.get(&"use_gravity")):
			return p + Vector3(0.0, 0.65, 0.0)
		return p
	if t is CharacterBody3D:
		return p + Vector3(0.0, 1.05, 0.0)
	return p + Vector3(0.0, 0.8, 0.0)


func _gun_pivot_pos() -> Vector3:
	if _gun != null and is_instance_valid(_gun) and _gun.is_inside_tree():
		return _gun.global_position
	return global_position + Vector3(0.0, 1.65, 0.0)


func _gun_forward() -> Vector3:
	var b: Basis = global_transform.basis.orthonormalized()
	var local := Vector3(0.0, sin(_pitch), -cos(_pitch))
	var f: Vector3 = (b * local).normalized()
	return f if f.is_finite() and f.length_squared() > 0.5 else Vector3.FORWARD


func _yaw_error_to(p: Vector3) -> float:
	var to := Vector3(p.x - global_position.x, 0.0, p.z - global_position.z)
	if to.length_squared() < 1e-6:
		return 0.0
	var fwd := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z)
	if fwd.length_squared() < 1e-6:
		return PI
	return fwd.normalized().angle_to(to.normalized())


func _jitter(dir: Vector3, max_angle: float) -> Vector3:
	var axis: Vector3 = dir.cross(Vector3.UP)
	if axis.length_squared() < 1e-4:
		axis = dir.cross(Vector3.RIGHT)
	axis = axis.normalized()
	var d: Vector3 = dir.rotated(axis, randf_range(-max_angle, max_angle))
	d = d.rotated(dir, randf() * TAU)
	return d.normalized() if d.is_finite() else dir


func _clip_world(from: Vector3, to: Vector3) -> Vector3:
	if not is_inside_tree():
		return to
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return to
	var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayersScript.WORLD_STATIC, [get_rid()])
	q.collide_with_areas = false
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return to
	return hit.get("position", to)


static func _point_near_segment(p: Vector3, a: Vector3, b: Vector3, r: float) -> bool:
	var ab: Vector3 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq < 1e-6:
		return p.distance_to(a) <= r
	var t: float = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t) <= r


# ==============================================================================
# Visual animation (host + clients, from decoded net_aux)
# ==============================================================================

func _animate(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var safe_dt: float = dt if is_finite(dt) else 0.0
	_vis_t += safe_dt
	var spin_target: float = 1.0 if (_v_spinning and not is_dead) else 0.0
	_spin = move_toward(_spin, spin_target, safe_dt * (1.6 if spin_target > _spin else 0.7))
	# LOD: cosmetic motion only when on screen and within 60 m (re-evaluated 4x/s; no allocations).
	_ts_lod_t -= safe_dt
	if _ts_lod_t <= 0.0:
		_ts_lod_t = 0.25
		_ts_near = _ts_on_screen()
		if _ts_dmg_rig != null:
			KitScript.set_damage_level(_ts_dmg_rig, 2 if is_dead else KitScript.damage_level_for_ratio(get_hp_ratio()))
	var near: bool = _ts_near or _showcase
	_barrel_angle = wrapf(_barrel_angle + (_spin * 38.0 + 0.15) * safe_dt, 0.0, TAU)
	if _barrels != null and near:
		_barrels.rotation.z = _barrel_angle
	# Turnstile tripod: idles slowly, whirs while spinning up, freewheels ("gate open") when hacked.
	_arm_angle = wrapf(_arm_angle + (0.35 + 4.0 * _spin + (1.4 if _v_hacked else 0.0)) * safe_dt, 0.0, TAU)
	if _arms != null and near:
		_arms.rotation.x = _arm_angle
	if _ts_radar != null and near and not is_dead:
		_ts_radar.rotation.y = wrapf(_ts_radar.rotation.y + (0.9 + 5.0 * _spin) * safe_dt, -PI, PI)
	if _gun != null:
		var hunt: float = (sin(_vis_t * 0.9) * 0.025 + sin(_vis_t * 2.3) * 0.01) * (1.0 - _spin) if (near and not is_dead) else 0.0
		if is_net_authority():
			_gun.rotation.x = (_pitch if not _showcase else _v_pitch) + hunt
		else:
			_gun.rotation.x = lerp_angle(_gun.rotation.x, _v_pitch + hunt, clampf(12.0 * safe_dt, 0.0, 1.0))
	var firing: bool = _v_firing and not is_dead
	if _muzzle_flash != null:
		var on: bool = firing and fmod(_vis_t * 28.0, 2.0) < 1.25
		_muzzle_flash.visible = on
		if on:
			var s: float = randf_range(0.75, 1.25)
			_muzzle_flash.scale = Vector3(s, s, randf_range(0.8, 1.4))
			_muzzle_flash.rotation.z = randf() * TAU
	if _muzzle_light != null:
		_muzzle_light.visible = firing
		_muzzle_light.light_energy = randf_range(2.0, 4.0) if firing else 0.0
	if _heat_mat != null:
		_heat_mat.emission_energy_multiplier = 0.2 + 5.0 * _spin * _spin
	# Faction colours
	var hacked_i: int = 1 if _v_hacked else 0
	if hacked_i != _applied_hacked:
		_applied_hacked = hacked_i
		_apply_faction_colors(_v_hacked)
	var hacking: bool = _v_hack_pct > 0 and not _v_hacked and not is_dead
	var hackable: bool = not _v_hacked and not is_dead
	if _status_mat != null:
		var base_e: float = 4.0
		if hacking:
			base_e = 2.0 + 3.0 * absf(sin(_vis_t * 14.0))
		elif _v_hacked:
			base_e = 4.0 + 1.2 * sin(_vis_t * 3.0)
		_status_mat.emission_energy_multiplier = base_e
	if _screen_mat != null:
		# Card reader: breathes cyan while hackable (invites the BoilerKey tap), strobes while hacking, gold once approved.
		var sc: Color = COL_CYAN if (hacking or hackable) else (COL_GOLD if _v_hacked else Color(0.15, 0.15, 0.17))
		_screen_mat.albedo_color = sc
		_screen_mat.emission = sc
		if hacking:
			_screen_mat.emission_energy_multiplier = 2.5 + 3.0 * absf(sin(_vis_t * 9.0))
		elif hackable:
			_screen_mat.emission_energy_multiplier = 1.8 + 1.4 * (0.5 + 0.5 * sin(_vis_t * 2.6))
		else:
			_screen_mat.emission_energy_multiplier = 2.6 if _v_hacked else 0.2
	if _fob_mat != null:
		_fob_mat.emission_energy_multiplier = 4.0 + 2.0 * sin(_vis_t * 5.0)
	if _screen_label != null:
		if hacking:
			_screen_label.text = "PUSH SENT\n%d%%" % _v_hack_pct
		elif _v_hacked:
			_screen_label.text = "APPROVED"
		else:
			_screen_label.text = "TAP\nBOILERKEY"
	if _hacked_label != null:
		_hacked_label.visible = _v_hacked and not is_dead
		if _hacked_label.visible:
			var k: float = 1.0 + 0.06 * sin(_vis_t * 6.0)
			_hacked_label.scale = Vector3(k, k, k)
	if _sub_label != null:
		_sub_label.visible = _v_hacked and not is_dead
		if _sub_label.visible:
			_sub_label.text = "FIGHTING FOR THE BOILERMAKERS  %ds" % _v_secs
	if _progress_label != null:
		_progress_label.visible = hacking
		if hacking:
			var n: int = clampi(int(float(_v_hack_pct) / 10.0), 0, 10)
			_progress_label.text = "BOILERKEY PUSH SENT TO YOUR DEVICE\n[%s%s] %d%%" % ["#".repeat(n), "-".repeat(10 - n), _v_hack_pct]


func _ts_on_screen() -> bool:
	if not is_inside_tree():
		return false
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return false
	var p: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)
	return cam.global_position.distance_squared_to(p) < 3600.0 and cam.is_position_in_frustum(p)


func _apply_faction_colors(hacked: bool) -> void:
	var c: Color = COL_GOLD if hacked else COL_RED
	for m: StandardMaterial3D in [_status_mat, _status_dim_mat, _eye_mat]:
		if m != null:
			m.albedo_color = c
			m.emission = c
	if _status_light != null:
		_status_light.light_color = c
	if _ts_eye_light != null and is_instance_valid(_ts_eye_light):
		_ts_eye_light.light_color = c
	if _front_sign != null:
		_front_sign.text = "ACCESS\nGRANTED" if hacked else "NO\nENTRY"
		_front_sign.modulate = Color(c.r * 2.4, c.g * 2.4, c.b * 2.4, 1.0)


## Hold the most characteristic state: hacked (Boilermaker gold), barrels spinning, muzzle flashing, HACKED holo.
## Faces the capture camera (+Z).
func debug_showcase() -> void:
	_showcase = true
	rotation.y = PI
	_pitch = deg_to_rad(6.0)
	var pb: int = clampi(int(round((6.0 + 60.0) / 120.0 * 255.0)), 0, 255)
	net_aux = AUX_HACKED | AUX_SPINNING | AUX_FIRING | (24 << 10) | (pb << 16)
	_decode_aux()
	_spin = 1.0
	for i in 6:
		_animate(1.0 / 60.0)
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
	if _muzzle_light != null:
		_muzzle_light.visible = true
		_muzzle_light.light_energy = 3.0
	if is_inside_tree():
		var from: Vector3 = get_muzzle_position()
		telegraph_line(from, from + _gun_forward() * 18.0, 60.0, COL_GOLD, 0.03)


# ==============================================================================
# Procedural build
# ==============================================================================

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "BodyCollisionShape"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.62 * TS_VIS_SCALE
	cyl.height = 2.05 * TS_VIS_SCALE
	cs.shape = cyl
	cs.position = Vector3(0.0, 1.025 * TS_VIS_SCALE, 0.0)
	add_child(cs)


func _build_hack_area() -> void:
	# Small box on the rear BoilerKey reader only, so it does not shadow the weakpoint for player bullets.
	_hack_area = Area3D.new()
	_hack_area.name = "HackArea"
	_hack_area.collision_layer = PhysicsLayersScript.INTERACT_HACK
	_hack_area.collision_mask = 0
	_hack_area.monitoring = false
	_hack_area.monitorable = true
	_hack_area.add_to_group(&"interactable")
	_hack_area.set_meta(&"damage_owner", self)
	_hack_area.set_meta(&"interaction_label", "Hold [E]: Hack Turnstile Sentry")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 0.55, 0.3) * TS_VIS_SCALE
	cs.shape = box
	_hack_area.add_child(cs)
	add_child(_hack_area)
	_hack_area.position = Vector3(0.0, 1.05, 0.52) * TS_VIS_SCALE


static func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


# ------------------------------------------------------------------------------
# AAA visual pass: EnemyMeshKit bevelled parts merged into one cached ArrayMesh per
# material per moving part (~23 MeshInstances), PBR stainless / paint / brass, hazard +
# barcode + chevron decals, stencil serials, emissive sensor eye, damage rig.
# Only the faction-tinted glow materials are per instance (they recolour red <-> gold).
# ------------------------------------------------------------------------------

const KitScript = preload("res://entities/enemies/EnemyMeshKit.gd")
const TS_SERIAL := "TS-17"

static var _ts_mesh_cache: Dictionary = {}
static var _ts_mat_cache: Dictionary = {}

var _ts_radar: Node3D = null
var _ts_dmg_rig: Node3D = null
var _ts_eye_light: OmniLight3D = null
var _ts_lod_t: float = 0.0
var _ts_near: bool = false


static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)


static func _seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var bas := Basis()
	if d.length_squared() > 1e-8:
		var n: Vector3 = d.normalized()
		if absf(n.dot(Vector3.UP)) < 0.9999:
			bas = Basis(Quaternion(Vector3.UP, n))
		elif n.y < 0.0:
			bas = Basis(Vector3.RIGHT, PI)
	return Transform3D(bas, (a + b) * 0.5)


static func _ts_quad(size: Vector2) -> QuadMesh:
	var key := "q|%.3f|%.3f" % [size.x, size.y]
	var q: QuadMesh = _ts_mesh_cache.get(key) as QuadMesh
	if q == null:
		q = QuadMesh.new()
		q.size = size
		_ts_mesh_cache[key] = q
	return q


static func _ts_add(g: Dictionary, tag: String, mat: Material, mesh: Mesh, xf: Transform3D) -> void:
	if not g.has(tag):
		g[tag] = [mat, []]
	(g[tag][1] as Array).append([mesh, xf])


static func _ts_bx(g: Dictionary, tag: String, mat: Material, size: Vector3, xf: Transform3D, bevel: float = 0.02) -> void:
	_ts_add(g, tag, mat, KitScript.bevel_box(size, bevel), xf)


static func _ts_cy(g: Dictionary, tag: String, mat: Material, r: float, h: float, xf: Transform3D, segs: int = 16, bevel: float = 0.012) -> void:
	_ts_add(g, tag, mat, KitScript.bevel_cyl(r, h, segs, bevel), xf)


static func _ts_dc(g: Dictionary, pattern: String, size: Vector2, xf: Transform3D) -> void:
	_ts_add(g, "decal_" + pattern, KitScript.mat_decal(pattern), _ts_quad(size), xf)


func _ts_flush(parent: Node3D, g: Dictionary, prefix: String) -> void:
	for tag: String in g:
		var entry: Array = g[tag]
		var key: String = prefix + "|" + tag
		var mesh: ArrayMesh = _ts_mesh_cache.get(key) as ArrayMesh
		if mesh == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for p: Array in entry[1]:
				st.append_from(p[0] as Mesh, 0, p[1] as Transform3D)
			mesh = st.commit()
			_ts_mesh_cache[key] = mesh
		var mi := MeshInstance3D.new()
		mi.name = prefix + "_" + tag
		mi.mesh = mesh
		mi.material_override = entry[0] as Material
		if tag.begins_with("decal_") or tag.begins_with("glow"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


static func _ts_hazard_floor_mat() -> StandardMaterial3D:
	var m: StandardMaterial3D = _ts_mat_cache.get("hazard_floor") as StandardMaterial3D
	if m == null:
		m = (KitScript.mat_decal("hazard") as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		m.uv1_scale = Vector3(2.2, 2.2, 1.0)
		m.roughness = 0.7
		_ts_mat_cache["hazard_floor"] = m
	return m


const TS_VIS_SCALE: float = 1.2  # whole-unit scale so the sentry reads at player-capsule scale


func _build_sentry_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	root.scale = Vector3(TS_VIS_SCALE, TS_VIS_SCALE, TS_VIS_SCALE)
	var stainless: StandardMaterial3D = KitScript.mat_metal(Color(0.7, 0.71, 0.74), 0.3)
	var hull: StandardMaterial3D = KitScript.mat_paint(Color(0.1, 0.105, 0.12), 0.38, 0.5, true)
	var gun: StandardMaterial3D = KitScript.mat_gunmetal()
	var steel: StandardMaterial3D = KitScript.mat_steel()
	var brass: StandardMaterial3D = KitScript.mat_brass()
	var groove: StandardMaterial3D = KitScript.mat_groove()
	var glass: StandardMaterial3D = KitScript.mat_glass_visor(Color(0.03, 0.035, 0.05, 1.0))
	_status_mat = _glow_mat(COL_RED, 4.0)
	_status_dim_mat = _glow_mat(COL_RED, 1.8)
	_screen_mat = _glow_mat(COL_CYAN, 2.4)
	_heat_mat = _glow_mat(Color(1.0, 0.42, 0.12), 0.2)
	_eye_mat = _glow_mat(COL_RED, 6.0)
	_fob_mat = _glow_mat(COL_CYAN, 5.0)

	var g: Dictionary = {}
	# --- floor plate (striped), bolted pedestal, status ring
	_ts_cy(g, "hazard", _ts_hazard_floor_mat(), 0.92, 0.06, _xf(Vector3(0, 0.03, 0)), 32, 0.015)
	_ts_cy(g, "gun", gun, 0.72, 0.18, _xf(Vector3(0, 0.15, 0)), 28, 0.04)
	_ts_cy(g, "hull", hull, 0.6, 0.16, _xf(Vector3(0, 0.31, 0)), 28, 0.04)
	for i in 8:
		var ang: float = TAU * float(i) / 8.0 + PI / 8.0
		_ts_cy(g, "steel", steel, 0.04, 0.05, _xf(Vector3(cos(ang) * 0.82, 0.075, sin(ang) * 0.82)), 6, 0.01)
		_ts_bx(g, "gun", gun, Vector3(0.1, 0.12, 0.06), Transform3D(Basis(Vector3.UP, -ang + PI * 0.5), Vector3(cos(ang) * 0.68, 0.3, sin(ang) * 0.68)), 0.015)
	# --- turnstile cabinet: brushed stainless with panel seams, smoked glass flanks, LED pillars
	var cab := KitScript.mi(root, KitScript.trim_box(Vector3(0.5, 1.0, 0.8), 0.035, stainless, groove, 3, 1, 0.012), null, Vector3(0, 0.85, 0), Vector3.ZERO, "Cabinet")
	cab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_ts_bx(g, "steel", steel, Vector3(0.58, 0.06, 0.88), _xf(Vector3(0, 1.375, 0)), 0.02)
	_ts_bx(g, "gun", gun, Vector3(0.53, 0.16, 0.83), _xf(Vector3(0, 0.44, 0)), 0.03)
	for sx: float in [-0.262, 0.262]:
		for sz: float in [-0.39, 0.39]:
			_ts_bx(g, "glow_status", _status_mat, Vector3(0.03, 0.74, 0.03), _xf(Vector3(sx, 0.97, sz)), 0.008)
		_ts_bx(g, "glass", glass, Vector3(0.014, 0.5, 0.6), _xf(Vector3(sx * 1.01, 0.98, 0.0)), 0.006)
		_ts_bx(g, "glow_dim", _status_dim_mat, Vector3(0.016, 0.03, 0.56), _xf(Vector3(sx * 1.015, 0.98, 0.0)), 0.004)
	# front reader window (front = -Z) + chevrons + hazard kick band + serials
	_ts_bx(g, "glass", glass, Vector3(0.38, 0.36, 0.02), _xf(Vector3(0, 1.08, -0.405)), 0.008)
	_ts_bx(g, "glow_dim", _status_dim_mat, Vector3(0.32, 0.03, 0.022), _xf(Vector3(0, 0.88, -0.406)), 0.004)
	_ts_dc(g, "hazard", Vector2(0.5, 0.12), _xf(Vector3(0, 0.44, -0.418), Vector3(0, 180, 0)))
	_ts_dc(g, "hazard", Vector2(0.5, 0.12), _xf(Vector3(0, 0.44, 0.418)))
	_ts_dc(g, "chevron", Vector2(0.16, 0.16), _xf(Vector3(0, 0.7, -0.402), Vector3(0, 180, 180)))
	for sx2: float in [-1.0, 1.0]:
		_ts_dc(g, "barcode", Vector2(0.15, 0.09), _xf(Vector3(sx2 * 0.255, 0.62, -0.2), Vector3(0, sx2 * 90.0, 0)))
		_ts_dc(g, "hazard", Vector2(0.8, 0.1), _xf(Vector3(sx2 * 0.267, 0.44, 0.0), Vector3(0, sx2 * 90.0, 0)))
	_front_sign = EnemyFXScript.make_neon_sign("NO\nENTRY", COL_RED, 0.1, false)
	_front_sign.position = Vector3(0.0, 1.12, -0.418)
	_front_sign.rotation.y = PI
	_front_sign.scale = Vector3(0.8, 0.8, 0.8)
	_front_sign.double_sided = false
	root.add_child(_front_sign)
	KitScript.decal_text(root, TS_SERIAL, Vector3(0.0, 1.375, -0.442), Vector3(0, 180, 0), 36, Color(0.08, 0.08, 0.09), 0.0022)
	KitScript.decal_text(root, "CAMPUS ACCESS CONTROL", Vector3(-0.257, 1.26, 0.0), Vector3(0, -90, 0), 26, KitScript.STENCIL_WHITE, 0.0022)
	KitScript.decal_text(root, "AUTHORIZED BOILERKEY ONLY", Vector3(0.257, 1.26, 0.0), Vector3(0, 90, 0), 24, KitScript.STENCIL_WHITE, 0.0022)

	# --- rear BoilerKey card reader (+Z): the hack point. Screen + NFC pad breathe cyan while hackable.
	var console := Node3D.new()
	console.name = "BoilerKeyReader"
	console.position = Vector3(0.0, 1.08, 0.43)
	console.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	root.add_child(console)
	var cxf: Transform3D = console.transform
	_ts_bx(g, "gun", gun, Vector3(0.42, 0.32, 0.08), cxf * _xf(Vector3.ZERO), 0.025)
	_ts_bx(g, "steel", steel, Vector3(0.44, 0.03, 0.12), cxf * _xf(Vector3(0, 0.17, 0.02)), 0.01)  # rain hood
	_ts_bx(g, "steel", steel, Vector3(0.1, 0.2, 0.08), cxf * _xf(Vector3(0, -0.22, -0.02)), 0.02)  # stem
	_ts_dc(g, "warning", Vector2(0.07, 0.07), cxf * _xf(Vector3(0.16, -0.11, 0.042)))
	var sg: Dictionary = {}
	_ts_bx(sg, "glow_screen", _screen_mat, Vector3(0.32, 0.17, 0.012), _xf(Vector3(0, 0.03, 0.045)), 0.004)
	_ts_cy(sg, "glow_screen", _screen_mat, 0.045, 0.012, _xf(Vector3(0, -0.105, 0.045), Vector3(90, 0, 0)), 16, 0.003)
	_ts_flush(console, sg, "ts_reader")
	_screen_label = EnemyFXScript.make_neon_sign("TAP\nBOILERKEY", Color(1, 1, 1), 0.045, false)
	_screen_label.position = Vector3(0.0, 0.03, 0.054)
	_screen_label.modulate = Color(1.6, 1.6, 1.6, 1.0)
	console.add_child(_screen_label)

	# --- yoke (static relative to the yawing body) + BoilerKey fob weakpoint + status ring
	_ts_cy(g, "steel", steel, 0.34, 0.1, _xf(Vector3(0, 1.45, 0)), 28, 0.025)
	_ts_cy(g, "gun", gun, 0.28, 0.06, _xf(Vector3(0, 1.52, 0)), 24, 0.015)
	for sx3: float in [-0.28, 0.28]:
		_ts_bx(g, "hull", hull, Vector3(0.07, 0.44, 0.4), _xf(Vector3(sx3, 1.69, 0.0)), 0.025)
		_ts_bx(g, "glow_status", _status_mat, Vector3(0.075, 0.035, 0.32), _xf(Vector3(sx3, 1.82, 0.0)), 0.006)
		_ts_cy(g, "steel", steel, 0.07, 0.09, _xf(Vector3(sx3, 1.7, 0.0), Vector3(0, 0, 90)), 14, 0.012)  # trunnion
	_ts_bx(g, "gun", gun, Vector3(0.3, 0.22, 0.1), _xf(Vector3(0, 1.68, 0.25)), 0.02)
	_ts_cy(g, "steel", steel, 0.05, 0.016, _xf(Vector3(0.17, 1.68, 0.31), Vector3(90, 0, 0)), 12, 0.004)
	var fob_mesh: CapsuleMesh = _ts_mesh_cache.get("fob") as CapsuleMesh
	if fob_mesh == null:
		fob_mesh = CapsuleMesh.new()
		fob_mesh.radius = 0.07
		fob_mesh.height = 0.26
		_ts_mesh_cache["fob"] = fob_mesh
	KitScript.mi(root, fob_mesh, _fob_mat, Vector3(0.0, 1.68, 0.31), Vector3(0.0, 0.0, 90.0), "BoilerKeyFob")
	var yoke := Node3D.new()
	yoke.name = "Yoke"
	yoke.position = Vector3(0.0, 1.4, 0.0)
	root.add_child(yoke)
	var wp := Marker3D.new()
	wp.name = "Socket_Weakpoint"
	wp.position = Vector3(0.0, 0.28, 0.3)
	yoke.add_child(wp)
	var ring: TorusMesh = _ts_mesh_cache.get("ring") as TorusMesh
	if ring == null:
		ring = TorusMesh.new()
		ring.inner_radius = 0.6
		ring.outer_radius = 0.66
		ring.rings = 32
		ring.ring_segments = 6
		_ts_mesh_cache["ring"] = ring
	KitScript.mi(root, ring, _status_mat, Vector3(0.0, 0.4, 0.0), Vector3.ZERO, "StatusRing").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ts_flush(root, g, "ts_body")

	# --- tripod turnstile barrier on the +X side (rotates about X)
	_arms = Node3D.new()
	_arms.name = "Arms"
	_arms.position = Vector3(0.3, 0.95, 0.0)
	root.add_child(_arms)
	var ag: Dictionary = {}
	_ts_cy(ag, "steel", steel, 0.1, 0.14, _xf(Vector3(0.05, 0, 0), Vector3(0, 0, 90)), 18, 0.02)
	_ts_cy(ag, "gun", gun, 0.06, 0.04, _xf(Vector3(0.135, 0, 0), Vector3(0, 0, 90)), 14, 0.01)
	# Thick brushed-steel tripod on +X, mirrored tripod on -X (same pivot/axis) so >= 2 arms read from any angle.
	var brushed: StandardMaterial3D = KitScript.mat_metal(Color(0.8, 0.81, 0.85), 0.24)
	_ts_cy(ag, "steel", steel, 0.1, 0.14, _xf(Vector3(-0.65, 0, 0), Vector3(0, 0, 90)), 18, 0.02)
	_ts_cy(ag, "gun", gun, 0.06, 0.04, _xf(Vector3(-0.735, 0, 0), Vector3(0, 0, 90)), 14, 0.01)
	for side: float in [1.0, -1.0]:
		var hub := Vector3(0.0 if side > 0.0 else -0.6, 0.0, 0.0)
		var arm_dir := Vector3(0.5 * side, 0.866, 0.0).normalized()
		var phase: float = 0.0 if side > 0.0 else PI / 3.0
		for i in 3:
			var pb := Transform3D(Basis(Vector3.RIGHT, TAU * float(i) / 3.0 + phase), Vector3.ZERO)
			_ts_add(ag, "brushed", brushed, KitScript.bevel_cyl(0.058, 0.72, 14, 0.012), pb * _seg_xf(hub + arm_dir * 0.04, hub + arm_dir * 0.76))
			_ts_add(ag, "gun", gun, KitScript.bevel_cyl(0.068, 0.14, 14, 0.014), pb * _seg_xf(hub + arm_dir * 0.5, hub + arm_dir * 0.64))  # rubber grip
			_ts_add(ag, "glow_status", _status_mat, KitScript.bevel_cyl(0.074, 0.1, 14, 0.02), pb * _seg_xf(hub + arm_dir * 0.75, hub + arm_dir * 0.85))  # neon tip
	_ts_flush(_arms, ag, "ts_arms")

	# --- gun (pitches about X); muzzle forward (-Z)
	_gun = Node3D.new()
	_gun.name = "Gun"
	_gun.position = Vector3(0.0, 0.3, 0.0)
	yoke.add_child(_gun)
	var gg: Dictionary = {}
	_ts_bx(gg, "hull", hull, Vector3(0.42, 0.32, 0.56), _xf(Vector3(0, 0, -0.05)), 0.05)
	_ts_bx(gg, "hull", hull, Vector3(0.34, 0.12, 0.3), _xf(Vector3(0, 0.15, 0.04), Vector3(-8, 0, 0)), 0.04)  # sloped top armour
	_ts_bx(gg, "brass", brass, Vector3(0.43, 0.035, 0.5), _xf(Vector3(0, -0.06, -0.05)), 0.01)  # Boilermaker-gold band
	_ts_bx(gg, "steel", steel, Vector3(0.12, 0.05, 0.5), _xf(Vector3(0, 0.215, -0.05)), 0.015)
	_ts_bx(gg, "gun", gun, Vector3(0.16, 0.24, 0.32), _xf(Vector3(-0.3, -0.03, 0.0)), 0.03)  # ammo can
	_ts_bx(gg, "gun", gun, Vector3(0.14, 0.1, 0.12), _xf(Vector3(0.14, 0.12, -0.31)), 0.02)  # sensor housing
	_ts_bx(gg, "gun", gun, Vector3(0.3, 0.06, 0.1), _xf(Vector3(0, -0.02, -0.34)), 0.015)  # barrel bearing
	for bi in 4:
		_ts_bx(gg, "brass", brass, Vector3(0.05, 0.03, 0.05), _xf(Vector3(-0.2 + 0.0 * float(bi), 0.06 - 0.045 * float(bi), 0.08 - 0.03 * float(bi)), Vector3(0, 0, 20)), 0.006)  # ammo belt links
	_ts_bx(gg, "glow_dim", _status_dim_mat, Vector3(0.165, 0.03, 0.26), _xf(Vector3(-0.3, 0.06, 0.0)), 0.006)
	_ts_dc(gg, "hazard", Vector2(0.3, 0.05), _xf(Vector3(0, -0.11, -0.331), Vector3(0, 180, 0)))
	_ts_dc(gg, "vent", Vector2(0.2, 0.12), _xf(Vector3(0.211, 0.03, 0.08), Vector3(0, 90, 0)))
	_ts_dc(gg, "barcode", Vector2(0.12, 0.08), _xf(Vector3(-0.381, -0.03, 0.0), Vector3(0, -90, 0)))
	_ts_flush(_gun, gg, "ts_gun")
	KitScript.decal_text(_gun, "MG-6", Vector3(0.212, -0.02, -0.15), Vector3(0, 90, 0), 30, KitScript.STENCIL_WHITE, 0.0022)
	var lenses: Array = KitScript.add_eyes(_gun, [Vector3(0.14, 0.12, -0.375)], COL_RED, 0.042, Vector3(0, 0, -1), not EnemyFXScript.is_headless(), false)
	for l: Variant in lenses:
		if l is MeshInstance3D:
			(l as MeshInstance3D).material_override = _eye_mat
	_ts_eye_light = _gun.get_node_or_null("EyeLight") as OmniLight3D
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, 0.12, -0.36)
	_gun.add_child(eye)
	_barrels = Node3D.new()
	_barrels.name = "Barrels"
	_barrels.position = Vector3(0.0, -0.02, -0.33)
	_gun.add_child(_barrels)
	var bg: Dictionary = {}
	for i in 6:
		var ang2: float = TAU * float(i) / 6.0
		var off := Vector3(cos(ang2) * 0.085, sin(ang2) * 0.085, 0.0)
		_ts_cy(bg, "steel", steel, 0.027, 0.82, _xf(off + Vector3(0.0, 0.0, -0.41), Vector3(90.0, 0.0, 0.0)), 10, 0.006)
		_ts_cy(bg, "glow_heat", _heat_mat, 0.03, 0.08, _xf(off + Vector3(0.0, 0.0, -0.8), Vector3(90.0, 0.0, 0.0)), 10, 0.008)
	_ts_cy(bg, "steel", steel, 0.035, 0.8, _xf(Vector3(0, 0, -0.4), Vector3(90, 0, 0)), 10, 0.006)
	for z: float in [-0.05, -0.42, -0.72]:
		_ts_cy(bg, "gun", gun, 0.135, 0.05, _xf(Vector3(0.0, 0.0, z), Vector3(90.0, 0.0, 0.0)), 20, 0.012)
	_ts_flush(_barrels, bg, "ts_barrels")
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, -0.02, -1.22)
	_gun.add_child(muzzle)
	_muzzle_flash = Node3D.new()
	_muzzle_flash.name = "MuzzleFlash"
	_muzzle_flash.position = Vector3(0.0, -0.02, -1.3)
	_muzzle_flash.visible = false
	_gun.add_child(_muzzle_flash)
	var flash_mat: StandardMaterial3D = _ts_mat_cache.get("flash") as StandardMaterial3D
	if flash_mat == null:
		flash_mat = _glow_mat(Color(1.0, 0.7, 0.3, 0.85), 7.0)
		flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ts_mat_cache["flash"] = flash_mat
	var core: SphereMesh = _ts_mesh_cache.get("flash_core") as SphereMesh
	if core == null:
		core = SphereMesh.new()
		core.radius = 0.11
		core.height = 0.22
		core.radial_segments = 10
		core.rings = 5
		_ts_mesh_cache["flash_core"] = core
	KitScript.mi(_muzzle_flash, core, flash_mat, Vector3.ZERO).scale = Vector3(1.0, 1.0, 2.0)
	var fg: Dictionary = {}
	for r: float in [0.0, 90.0]:
		_ts_add(fg, "glow_flash", flash_mat, _ts_quad(Vector2(0.34, 0.6)), _xf(Vector3(0.0, 0.0, -0.18), Vector3(90.0, r, 0.0)))
	_ts_flush(_muzzle_flash, fg, "ts_flash")

	# --- idle scanner: little radar dish on the left yoke cheek (micro-motion)
	_ts_radar = Node3D.new()
	_ts_radar.name = "Radar"
	_ts_radar.position = Vector3(-0.28, 1.93, 0.06)
	root.add_child(_ts_radar)
	var rg: Dictionary = {}
	_ts_cy(rg, "steel", steel, 0.015, 0.12, _xf(Vector3(0, 0.0, 0)), 8, 0.004)
	_ts_cy(rg, "gun", gun, 0.08, 0.02, _xf(Vector3(0, 0.07, -0.02), Vector3(70, 0, 0)), 16, 0.006)
	_ts_add(rg, "gun", gun, KitScript.bevel_box(Vector3(0.02, 0.02, 0.07), 0.004), _xf(Vector3(0, 0.08, -0.06)))
	_ts_flush(_ts_radar, rg, "ts_radar")

	if not EnemyFXScript.is_headless():
		_muzzle_light = OmniLight3D.new()
		_muzzle_light.light_color = Color(1.0, 0.65, 0.3)
		_muzzle_light.omni_range = 4.0
		_muzzle_light.light_energy = 0.0
		_muzzle_light.visible = false
		_muzzle_light.position = Vector3(0.0, 0.0, -1.3)
		_gun.add_child(_muzzle_light)
		_status_light = OmniLight3D.new()
		_status_light.light_color = COL_RED
		_status_light.light_energy = 1.2
		_status_light.omni_range = 2.6
		_status_light.position = Vector3(0.0, 0.6, 0.0)
		root.add_child(_status_light)
		var fob_light := OmniLight3D.new()
		fob_light.light_color = COL_CYAN
		fob_light.light_energy = 0.8
		fob_light.omni_range = 1.4
		fob_light.position = Vector3(0.0, 1.3, 0.75)
		root.add_child(fob_light)

	# --- damage rig (smoke from the yoke when hurt, sparks when critical)
	_ts_dmg_rig = KitScript.add_damage_rig(root, 1.55, 0.3)
	set_meta(&"rig_driven_locally", true)  # EnemyBase central rig drive skips this robot

	# --- holo labels
	_hacked_label = EnemyFXScript.make_neon_sign("HACKED", COL_GOLD, 0.36, true)
	_hacked_label.position = Vector3(0.0, 2.55, 0.0)
	_hacked_label.visible = false
	root.add_child(_hacked_label)
	_sub_label = EnemyFXScript.make_neon_sign("", COL_GOLD, 0.1, true)
	_sub_label.position = Vector3(0.0, 2.28, 0.0)
	_sub_label.visible = false
	root.add_child(_sub_label)
	_progress_label = EnemyFXScript.make_neon_sign("", COL_CYAN, 0.11, true)
	_progress_label.position = Vector3(0.0, 2.35, 0.0)
	_progress_label.visible = false
	root.add_child(_progress_label)
	return root
