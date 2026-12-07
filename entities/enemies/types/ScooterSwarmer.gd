extends "res://entities/enemies/EnemyBase.gd"
## SCOOTER SWARMER (registry id `scooter`). GDD §3 #2: rental e-scooter gone feral.
## 30/0 HP, 11 m/s, 12 dmg ram, BB 4. Packs flank with jitter, bad at turning.
## Ram: rev telegraph (bell + headlight flare) -> committed dash -> 12 dmg -> bounce back + cooldown.
## Kick it: a player melee hit (damage_type &"melee", a close-range kinetic/impact hit) or any large knockback
## LAUNCHES it instead of killing it; it tumbles and explodes on landing (or on hitting a robot) for 40 AoE
## to nearby robots, credited to the kicker. "Ride ended. Parking violation: you."
## Script-only (EnemyRegistry instances it with .new()); visuals + collision are procedural.

const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

const RAM_DAMAGE: float = 12.0
const RAM_RANGE_M: float = 1.8
const REV_RANGE_M: float = 7.5
const REV_SEC: float = 0.38
const DASH_SEC: float = 0.85
const DASH_SPEED_MULT: float = 1.45
const RAM_COOLDOWN_SEC: float = 1.8
const BOUNCE_SPEED: float = 7.5
const TURN_RATE_RAD: float = 2.6  # "bad at turning"
const FLANK_MAX_M: float = 6.0
const SEPARATION_M: float = 2.2

const KICK_AOE_DAMAGE: float = 40.0
const KICK_AOE_RADIUS_M: float = 4.5
const KICK_MELEE_REACH_M: float = 3.6
const KICK_KNOCKBACK_MIN: float = 6.5
const KICK_LAUNCH_H: float = 12.0
const KICK_LAUNCH_UP: float = 8.5
const KICK_MAX_AIR_SEC: float = 3.0

## net_aux bits (synced; clients animate from these)
const AUX_REV: int = 1
const AUX_DASH: int = 2
const AUX_LAUNCHED: int = 4
const AUX_BOUNCE: int = 8

enum Mode { CRUISE, REV, DASH, BOUNCE }

const COL_NEON := Color(0.15, 0.95, 1.0)
const COL_BELL := Color(1.0, 0.25, 0.85)
const COL_FACE := Color(1.0, 0.22, 0.12)
const COL_BATTERY := Color(0.35, 1.0, 0.35)
const COL_FLAG := Color(1.0, 0.55, 0.05)
const COL_BOOM := Color(1.0, 0.55, 0.15)

var _mode: int = Mode.CRUISE
const CONTACT_WARN_SEC: float = 0.3
var _contact_warn_t: float = -1.0
var _mode_t: float = 0.0
var _ram_cd: float = 0.6
var _heading: Vector3 = Vector3.FORWARD
var _flank_sign: float = 1.0
var _flank_frac: float = 0.45
var _jitter_phase: float = 0.0
var _sep_timer: float = 0.0
var _sep_push: Vector3 = Vector3.ZERO

var _launched: bool = false
var _launch_t: float = 0.0
var _detonated: bool = false
var _kicker: Node = null
var _bypass_kick: bool = false

# Visual parts
var _wheel_f: Node3D = null
var _wheel_r: Node3D = null
var _body_pivot: Node3D = null
var _bell_mat: StandardMaterial3D = null
var _face_mat: StandardMaterial3D = null
var _eye_l: MeshInstance3D = null
var _eye_r: MeshInstance3D = null
var _headlight: SpotLight3D = null
var _bell_light: OmniLight3D = null
var _flag_pivot: Node3D = null
var _wheel_spin: float = 0.0
var _vis_t: float = 0.0
var _tumble: float = 0.0
var _showcase: bool = false


func _init() -> void:
	super._init()
	enemy_type = &"scooter"
	registry_id = &"scooter"
	enemy_display_name = "Scooter Swarmer"
	max_hp = 30.0
	max_shield = 0.0
	move_speed = 11.0
	preferred_range = 0.5
	bounty_credits = 4
	default_weakpoint_multiplier = 2.0
	taunt_pool = &"robot_scooter"
	taunt_cooldown_sec = 14.0
	use_gravity = true
	death_despawn_delay_sec = 0.9


func _ready() -> void:
	# Build visuals + collision BEFORE super._ready() so the base adopts them (no fallback box / capsule)
	# and auto-registers Socket_Weakpoint (battery, 2.0x).
	_build_collision()
	visual_root = _build_scooter_visual()
	add_child(visual_root)
	super._ready()
	var seed_i: int = get_instance_id()
	_flank_sign = 1.0 if (seed_i & 4) == 0 else -1.0
	_flank_frac = 0.3 + float((seed_i >> 3) % 7) * 0.05
	_jitter_phase = float(seed_i % 997) * 0.37
	_heading = -global_transform.basis.z if is_inside_tree() else Vector3.FORWARD
	_heading.y = 0.0
	if _heading.length_squared() < 0.01:
		_heading = Vector3.FORWARD
	_heading = _heading.normalized()


# ==============================================================================
# Host simulation
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if is_dead or not is_finite(delta):
		return
	var dt: float = minf(delta, 0.1)
	if _launched:
		_launch_t += dt
		var hit_robot: bool = _launch_t > 0.08 and _touching_other_robot(1.4)
		if (_launch_t > 0.22 and is_on_floor()) or hit_robot or _launch_t > KICK_MAX_AIR_SEC:
			_detonate()
			return
	_publish_aux()
	var vdt: float = eb_visual_step(dt)  # CPU: cosmetic step throttled by AI LOD (30 Hz mid / 10 Hz far)
	if vdt > 0.0:
		_animate(vdt)


func _ai_tick(dt: float, target: Node3D) -> void:
	if _launched:
		return  # ballistic: keep velocity, no steering
	_ram_cd = maxf(0.0, _ram_cd - dt)
	_mode_t += dt
	if target == null or not is_instance_valid(target):
		_set_mode(Mode.CRUISE)
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * dt)
		return
	var my: Vector3 = global_position
	var tp: Vector3 = target.global_position
	var flat_to: Vector3 = Vector3(tp.x - my.x, 0.0, tp.z - my.z)
	var dist: float = flat_to.length()
	var to_dir: Vector3 = flat_to / dist if dist > 0.01 else _heading
	var spd: float = get_effective_move_speed()
	match _mode:
		Mode.REV:
			# Telegraph: brake hard, swing the nose at the target, bell + headlight flare.
			velocity.x = move_toward(velocity.x, 0.0, 40.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 40.0 * dt)
			_heading = _rotate_toward(_heading, to_dir, 9.0 * dt)
			_face_heading()
			if _mode_t >= REV_SEC:
				_heading = to_dir
				_set_mode(Mode.DASH)
				set_ai_state(AIState.ATTACK, DASH_SEC)
				net_sfx(&"dozer_charge", my, -8.0)
		Mode.DASH:
			# Committed straight line (it can barely steer): sidestep to dodge.
			_heading = _rotate_toward(_heading, to_dir, 0.6 * dt)
			velocity.x = _heading.x * spd * DASH_SPEED_MULT
			velocity.z = _heading.z * spd * DASH_SPEED_MULT
			_face_heading()
			if _in_ram_contact(target, tp, my):
				_do_ram(target)
			elif _mode_t >= DASH_SEC:
				_ram_cd = 1.0
				_set_mode(Mode.CRUISE)
		Mode.BOUNCE:
			velocity.x = move_toward(velocity.x, 0.0, 9.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 9.0 * dt)
			if _mode_t >= RAM_COOLDOWN_SEC * 0.45:
				_set_mode(Mode.CRUISE)
		_:
			_cruise(dt, target, my, tp, dist, to_dir, spd)


func _cruise(dt: float, target: Node3D, my: Vector3, tp: Vector3, dist: float, to_dir: Vector3, spd: float) -> void:
	# Pack flanking: each scooter swings wide to its own side, then cuts in. Plus a nervous jitter.
	var side: Vector3 = Vector3(-to_dir.z, 0.0, to_dir.x) * _flank_sign
	var lateral: float = 0.0
	if dist > 5.0:
		lateral = minf(dist * _flank_frac, FLANK_MAX_M)
	var t_now: float = Time.get_ticks_msec() * 0.001
	var jitter: float = sin(t_now * 3.1 + _jitter_phase) * 1.2 + sin(t_now * 7.3 + _jitter_phase * 2.0) * 0.4
	var aim: Vector3 = Vector3(tp.x, my.y, tp.z) + side * (lateral + jitter)
	var desired: Vector3 = Vector3(aim.x - my.x, 0.0, aim.z - my.z)
	_sep_timer -= dt
	if _sep_timer <= 0.0:
		_sep_timer = 0.2
		_sep_push = _compute_separation(my)
	desired = desired.normalized() + _sep_push
	desired.y = 0.0
	if desired.length_squared() < 0.0001:
		desired = to_dir
	desired = desired.normalized()
	# Bad at turning: heading rotates at a capped rate, so it overshoots and arcs.
	_heading = _rotate_toward(_heading, desired, TURN_RATE_RAD * dt)
	velocity.x = move_toward(velocity.x, _heading.x * spd, 26.0 * dt)
	velocity.z = move_toward(velocity.z, _heading.z * spd, 26.0 * dt)
	_face_heading()
	if _ram_cd <= 0.0:
		if dist <= REV_RANGE_M and has_static_los_to_target(target):
			_contact_warn_t = -1.0
			_set_mode(Mode.REV)
			set_ai_state(AIState.TELEGRAPH, REV_SEC + 0.1)
			net_fx(&"scooter_rev", my + Vector3(0.0, 1.0, 0.0))
		elif dist <= RAM_RANGE_M + 3.5:
			# No clear rev lane (blocked LOS / scrum): beep + bell flash before any contact ram.
			if _contact_warn_t < 0.0:
				_contact_warn_t = 0.0
				net_fx(&"scooter_rev", my + Vector3(0.0, 1.0, 0.0))
			else:
				_contact_warn_t += dt
			if _contact_warn_t >= CONTACT_WARN_SEC and _in_ram_contact(target, tp, my):
				_do_ram(target)
		else:
			_contact_warn_t = -1.0


func _in_ram_contact(target: Node3D, tp: Vector3, my: Vector3) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var d: float = Vector2(tp.x - my.x, tp.z - my.z).length()
	return d <= RAM_RANGE_M and absf(tp.y - my.y) < 2.2


func _do_ram(target: Node3D) -> void:
	var hit_pos: Vector3 = target.global_position + Vector3(0.0, 0.8, 0.0)
	damage_player(target, RAM_DAMAGE, &"impact", hit_pos)
	push_player(target, _heading * 6.0 + Vector3.UP * 2.5)
	try_taunt(&"attack", 0.4)
	net_fx(&"scooter_ram", hit_pos, _heading)
	# Bounce back off the victim, then cool down before the next run.
	velocity = -_heading * BOUNCE_SPEED + Vector3.UP * 4.5
	_ram_cd = RAM_COOLDOWN_SEC
	_contact_warn_t = -1.0
	_set_mode(Mode.BOUNCE)
	set_ai_state(AIState.FLEE, RAM_COOLDOWN_SEC * 0.45)


func _set_mode(m: int) -> void:
	if _mode == m:
		return
	_mode = m
	_mode_t = 0.0


func _face_heading() -> void:
	if _heading.length_squared() > 0.001:
		rotation.y = atan2(-_heading.x, -_heading.z)


static func _rotate_toward(from: Vector3, to: Vector3, max_angle: float) -> Vector3:
	var a: float = atan2(from.x, from.z)
	var b: float = atan2(to.x, to.z)
	var diff: float = wrapf(b - a, -PI, PI)
	var step: float = clampf(diff, -max_angle, max_angle)
	var r: float = a + step
	return Vector3(sin(r), 0.0, cos(r))


func _compute_separation(my: Vector3) -> Vector3:
	var push: Vector3 = Vector3.ZERO
	if not is_inside_tree():
		return push
	# CPU: shared EnemyBase spatial grid instead of an "enemies" group scan.
	for n: Node in eb_nearby_enemies(my, SEPARATION_M, _sc_nb, self):
		var op: Vector3 = (n as Node3D).global_position
		var off: Vector3 = Vector3(my.x - op.x, 0.0, my.z - op.z)
		var d: float = off.length()
		if d < SEPARATION_M and d > 0.01:
			push += off / d * (1.0 - d / SEPARATION_M) * 1.5
	return push


var _sc_nb: Array = []


func _touching_other_robot(radius: float) -> bool:
	var my: Vector3 = global_position
	for n: Node in eb_nearby_enemies(my, radius + 1.0, _sc_nb, self):
		if n == self or not (n is Node3D) or not is_instance_valid(n):
			continue
		if "faction" in n and n.get("faction") == &"player":
			continue
		var op: Vector3 = (n as Node3D).global_position + Vector3(0.0, 0.6, 0.0)
		if my.distance_to(op) <= radius:
			return true
	return false


func _publish_aux() -> void:
	var a: int = 0
	if _mode == Mode.REV:
		a |= AUX_REV
	elif _mode == Mode.DASH:
		a |= AUX_DASH
	elif _mode == Mode.BOUNCE:
		a |= AUX_BOUNCE
	if _launched:
		a |= AUX_LAUNCHED
	if _showcase:
		a |= AUX_REV
	net_aux = a


# ==============================================================================
# Kick -> launch -> explode
# ==============================================================================

func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if _bypass_kick or not is_net_authority() or is_dead:
		return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)
	if _launched:
		# Shot mid-flight: pop it right there (still the kicker's kill if no new player source).
		if _is_player_source(source):
			_kicker = source
		_detonate()
		return amount
	if _is_kick(source, damage_type):
		_kicker = source
		var from: Vector3 = (source as Node3D).global_position if source is Node3D else hit_pos
		_launch(Vector3(global_position.x - from.x, 0.0, global_position.z - from.z))
		# Keep it alive for the flight; still flash + notify HUD.
		var keep: float = minf(amount, maxf(0.0, hp - 1.0))
		if keep > 0.0:
			return super._apply_damage_impl(keep, hit_pos, source, damage_type, false)
		return 0.0
	return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)


func apply_knockback(impulse: Vector3) -> void:
	if _launched or is_dead:
		return
	if is_net_authority() and impulse.is_finite() and impulse.length() >= KICK_KNOCKBACK_MIN:
		_launch(Vector3(impulse.x, 0.0, impulse.z))
		return
	super.apply_knockback(impulse)


func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	if _launched:
		return false
	return super.apply_stagger(duration_sec, bypass_immunity)


func _is_kick(source: Node, damage_type: StringName) -> bool:
	if damage_type == &"melee":
		return true
	if damage_type != &"kinetic" and damage_type != &"impact" and damage_type != &"ram":
		return false
	if not (source is Node3D) or not is_instance_valid(source) or not (source as Node3D).is_inside_tree():
		return false
	var sp: Vector3 = (source as Node3D).global_position
	return sp.distance_to(global_position) <= KICK_MELEE_REACH_M


func _is_player_source(source: Node) -> bool:
	return source != null and is_instance_valid(source) and resolve_killer_peer(source) > 0


func _launch(dir_flat: Vector3) -> void:
	if _launched or is_dead:
		return
	var d: Vector3 = dir_flat
	d.y = 0.0
	if d.length_squared() < 0.0001:
		d = -_heading
	d = d.normalized()
	_launched = true
	_launch_t = 0.0
	stagger_timer = 0.0
	_knock_vel = Vector3.ZERO
	_heading = d
	velocity = d * KICK_LAUNCH_H + Vector3.UP * KICK_LAUNCH_UP
	set_ai_state(AIState.SPECIAL)
	_publish_aux()
	net_fx(&"scooter_kick", global_position + Vector3(0.0, 0.6, 0.0), d)
	net_sfx(&"enemy_shoot", global_position, -4.0)


## Host: explode (40 AoE to robots, credited to the kicker), then die as the kicker's kill.
func _detonate() -> void:
	if _detonated or is_dead:
		return
	_detonated = true
	var c: Vector3 = global_position + Vector3(0.0, 0.4, 0.0)
	var kicker: Node = _kicker if (_kicker != null and is_instance_valid(_kicker)) else null
	explode_at(c, KICK_AOE_RADIUS_M, 0.0, &"explosive", COL_BOOM)  # FX on all peers; robots only below
	net_sfx(&"enemy_explosion", c, 0.0)
	var victims: Array[Node] = []
	for n: Node in frame_enemies(get_tree()):
		if n == self or not (n is Node3D) or not is_instance_valid(n) or not n.has_method(&"apply_damage"):
			continue
		if "faction" in n and n.get("faction") == &"player":
			continue
		victims.append(n)
	for n2: Node in victims:
		if not is_instance_valid(n2):
			continue
		var p: Vector3 = (n2 as Node3D).global_position + Vector3(0.0, 0.7, 0.0)
		var d: float = c.distance_to(p)
		if d > KICK_AOE_RADIUS_M:
			continue
		var k: float = lerpf(1.0, 0.5, clampf(d / KICK_AOE_RADIUS_M, 0.0, 1.0))
		n2.call(&"apply_damage", KICK_AOE_DAMAGE * k, &"explosive", kicker, p)
		if n2.has_method(&"apply_knockback"):
			var away: Vector3 = (p - c)
			away.y = 0.0
			n2.call(&"apply_knockback", away.normalized() * 5.0 + Vector3.UP * 2.0)
	_bypass_kick = true
	_apply_damage_impl(hp + shield + 9999.0, c, kicker, &"explosive", false)
	_bypass_kick = false


# ==============================================================================
# FX (all peers)
# ==============================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"scooter_rev":
			_spawn_ring(a, COL_BELL, 0.25, 1.6, 0.35)
		&"scooter_ram":
			_spawn_ring(a, COL_NEON, 0.2, 1.4, 0.25)
		&"scooter_kick":
			_spawn_ring(a, Color(1.0, 0.9, 0.3), 0.3, 2.2, 0.3)
		_:
			super._play_fx(kind, a, b, f, s)


func _spawn_ring(pos: Vector3, col: Color, r0: float, r1: float, dur: float) -> void:
	if not is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	ring.name = "VfxRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.material_override = EnemyFXScript.neon_material(col, 4.0)
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	host.add_child(ring)
	ring.global_position = pos
	ring.scale = Vector3.ONE * r0
	var tw: Tween = ring.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * r1, dur)
	tw.tween_callback(ring.queue_free)


func _death_scrap_color() -> Color:
	return COL_NEON


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	if _bell_mat != null:
		_bell_mat.emission_energy_multiplier = 0.2
	if _face_mat != null:
		_face_mat.emission_energy_multiplier = 0.1


# ==============================================================================
# Visual animation (host post-tick + clients)
# ==============================================================================

func _client_visual_tick(delta: float) -> void:
	_animate(delta)


var _sc_anim_ok: bool = true
var _sc_anim_cd: float = 0.0
var _sc_last_hot: int = -1


func _animate(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	_vis_t += dt
	# CPU: skip off-screen / far scooters (camera check cached every 0.25 s; true when headless).
	_sc_anim_cd -= dt
	if _sc_anim_cd <= 0.0:
		_sc_anim_cd = 0.25
		_sc_anim_ok = DetailKit.should_animate(self)
	if not _sc_anim_ok and not _showcase:
		return
	var aux: int = net_aux
	var rev: bool = (aux & AUX_REV) != 0
	var dash: bool = (aux & AUX_DASH) != 0
	var launched: bool = (aux & AUX_LAUNCHED) != 0
	var fwd_speed: float = Vector2(velocity.x, velocity.z).length()
	if rev:
		fwd_speed = 22.0  # wheelspin while revving
	_wheel_spin -= fwd_speed / 0.15 * dt
	if _wheel_f != null:
		_wheel_f.rotation.x = _wheel_spin
	if _wheel_r != null:
		_wheel_r.rotation.x = _wheel_spin
	# Body pose: wheelie on rev, crouch on dash, tumble when launched.
	if _body_pivot != null:
		if launched:
			_tumble += dt * 14.0
			_body_pivot.rotation = Vector3(_tumble, 0.0, _tumble * 0.6)
		else:
			_tumble = 0.0
			var pitch: float = 0.0
			if rev:
				pitch = 0.32 + sin(_vis_t * 30.0) * 0.03
			elif dash:
				pitch = -0.06
			var roll: float = sin(_vis_t * 5.0 + _jitter_phase) * 0.05 if fwd_speed > 3.0 else 0.0
			_body_pivot.rotation = Vector3(lerpf(_body_pivot.rotation.x, pitch, clampf(dt * 12.0, 0.0, 1.0)), 0.0, roll)
	var hot: bool = rev or dash or launched
	# CPU: lights / eye pose / idle emission only change on a hot<->cool transition; only the short hot
	# telegraph pulses the materials every frame.
	var hot_i: int = 1 if hot else 0
	if hot_i != _sc_last_hot:
		_sc_last_hot = hot_i
		if _bell_light != null:
			_bell_light.light_energy = 2.5 if hot else 0.6
		if _headlight != null:
			_headlight.light_energy = 6.0 if hot else 1.5
		if _bell_mat != null:
			_bell_mat.emission_energy_multiplier = 2.5
		if _face_mat != null:
			_face_mat.emission_energy_multiplier = 6.0 if hot else 3.0
	# Eye pose is rewritten every animated frame: _animate_detail() multiplies the scale on top of it.
	if _eye_l != null and _eye_r != null:
		var squint: float = 0.55 if hot else 1.0
		var tilt: float = 0.55 if hot else 0.32
		_eye_l.scale = Vector3(1.0, squint, 1.0)
		_eye_r.scale = Vector3(1.0, squint, 1.0)
		_eye_l.rotation.z = -tilt
		_eye_r.rotation.z = tilt
	if hot:
		if _bell_mat != null:
			_bell_mat.emission_energy_multiplier = 5.0 + 4.0 * absf(sin(_vis_t * 24.0))
		if _face_mat != null:
			_face_mat.emission_energy_multiplier = 6.0 * (0.85 + 0.15 * sin(_vis_t * 11.0))
	if _flag_pivot != null:
		_flag_pivot.rotation.x = 0.1 + sin(_vis_t * 9.0) * 0.08 + minf(fwd_speed, 16.0) * 0.016
	_animate_detail(dt)


## Hold the most characteristic state for screenshots: rev telegraph wheelie, bell + headlight blazing.
func debug_showcase() -> void:
	_showcase = true
	_mode = Mode.REV
	net_aux = AUX_REV
	for i in 12:
		_animate(1.0 / 60.0)
	if is_net_authority() and is_inside_tree():
		_spawn_ring(global_position + Vector3(0.0, 0.04, 0.0), COL_BELL, 0.9, 0.95, 30.0)


# ==============================================================================
# Procedural build
# ==============================================================================

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "BodyCollisionShape"
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 1.5, 1.05)  # deck + crouched rider bot
	cs.shape = box
	cs.position = Vector3(0.0, 0.8, 0.0)
	add_child(cs)


# ------------------------------------------------------------------------------
# R1 detail pass: kit bevel meshes merged per material (1 draw call each), shared
# kit PBR materials, decals/stencils, emissive eyes, damage rig, rider micro-motion.
# ------------------------------------------------------------------------------
const DetailKit = preload("res://entities/enemies/EnemyMeshKit.gd")
const COL_RENTAL := Color(0.96, 0.72, 0.08)
const RIDER_LEAN := -0.55
static var _r1_cache: Dictionary = {}
var _damage_rig: Node3D = null
var _rider_lean: Node3D = null
var _rider_head: Node3D = null


static func _xf(pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot_deg * (PI / 180.0)), pos)


## Transform placing a +Y-aligned part centred between a and b.
static func _seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var bas := Basis()
	if d.length_squared() > 1e-8:
		var up: Vector3 = d.normalized()
		var axis: Vector3 = Vector3.UP.cross(up)
		if axis.length_squared() > 1e-8:
			bas = Basis(axis.normalized(), Vector3.UP.angle_to(up))
		elif up.y < 0.0:
			bas = Basis(Vector3.RIGHT, PI)
	return Transform3D(bas, (a + b) * 0.5)


static func _bp(size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, bevel: float = 0.02) -> Array:
	return [DetailKit.bevel_box(size, bevel), _xf(pos, rot_deg)]


static func _cp(r: float, h: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, segs: int = 14, bevel: float = 0.01) -> Array:
	return [DetailKit.bevel_cyl(r, h, segs, bevel), _xf(pos, rot_deg)]


static func _seg_box(a: Vector3, b: Vector3, w: float, d: float) -> Array:
	return [DetailKit.bevel_box(Vector3(w, a.distance_to(b) + w * 0.5, d), minf(w, d) * 0.25), _seg_xf(a, b)]


static func _seg_cyl(a: Vector3, b: Vector3, r: float, segs: int = 12) -> Array:
	return [DetailKit.bevel_cyl(r, a.distance_to(b), segs, r * 0.25), _seg_xf(a, b)]


## Merge the builder's [[kit mesh, Transform3D], ...] into ONE cached ArrayMesh (built once per process).
static func _merged(key: String, builder: Callable) -> ArrayMesh:
	if _r1_cache.has(key):
		return _r1_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: Array in builder.call():
		var pm: Mesh = p[0]
		for si in pm.get_surface_count():
			# De-index first: mixing indexed primitives with the kit's flat meshes drops geometry.
			var flat := SurfaceTool.new()
			flat.create_from(pm, si)
			flat.deindex()
			st.append_from(flat.commit(), 0, p[1] as Transform3D)
	var m: ArrayMesh = st.commit()
	_r1_cache[key] = m
	return m


static func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if not nm.is_empty():
		m.name = nm
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


func _build_wheel(parent: Node3D, z: float, nm: String) -> Node3D:
	var piv := Node3D.new()
	piv.name = nm
	piv.position = Vector3(0.0, 0.16, z)
	parent.add_child(piv)
	_mi(piv, DetailKit.bevel_cyl(0.16, 0.085, 20, 0.03), DetailKit.mat_rubber(), Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5), "Tire")
	# Neon rim disc (proud of the tyre walls) + steel hub cap and 3 spokes crossing it so the spin reads.
	_mi(piv, DetailKit.bevel_cyl(0.125, 0.092, 18, 0.008), DetailKit.mat_emissive(COL_NEON, 5.0), Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5), "WheelGlow")
	var hub: ArrayMesh = _merged("sc_hub", func() -> Array: return [
		_cp(0.07, 0.104, Vector3.ZERO, Vector3(0.0, 0.0, 90.0), 12),
		_bp(Vector3(0.1, 0.25, 0.028), Vector3.ZERO, Vector3.ZERO, 0.008),
		_bp(Vector3(0.1, 0.25, 0.028), Vector3.ZERO, Vector3(60.0, 0.0, 0.0), 0.008),
		_bp(Vector3(0.1, 0.25, 0.028), Vector3.ZERO, Vector3(120.0, 0.0, 0.0), 0.008),
	])
	_mi(piv, hub, DetailKit.mat_steel(), Vector3.ZERO, Vector3.ZERO, "Hub")
	return piv


## Rider arm/leg geometry (static; lean-space for the arms).
static func _rider_arm_parts() -> Array:
	var parts: Array = []
	var inv: Basis = Basis(Vector3.RIGHT, RIDER_LEAN).inverse()
	var pivot := Vector3(0.0, 0.95, 0.04)
	for sx: float in [-1.0, 1.0]:
		var sh := Vector3(0.2 * sx, 0.36, 0.0)
		var grip: Vector3 = inv * (Vector3(0.25 * sx, 1.1, -0.335) - pivot)
		var elbow: Vector3 = sh.lerp(grip, 0.5) + Vector3(0.07 * sx, -0.07, 0.05)
		parts.append(_seg_box(sh, elbow, 0.075, 0.08))
		parts.append(_seg_box(elbow, grip, 0.065, 0.07))
		parts.append([DetailKit.bevel_box(Vector3(0.075, 0.075, 0.085), 0.02), Transform3D(Basis(), grip)])
		parts.append([DetailKit.bevel_box(Vector3(0.09, 0.09, 0.09), 0.025), Transform3D(Basis(), elbow)])
	return parts


func _build_scooter_visual() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	_body_pivot.position = Vector3(0.0, 0.0, 0.42)  # pivot on the rear axle so revs pop a wheelie
	root.add_child(_body_pivot)
	var body := Node3D.new()
	body.name = "Body"
	body.position = Vector3(0.0, 0.0, -0.42)
	_body_pivot.add_child(body)

	var frame: StandardMaterial3D = DetailKit.mat_gunmetal()
	var paint: StandardMaterial3D = DetailKit.mat_paint(COL_RENTAL, 0.3, 0.25, true)  # rental-fleet yellow, clearcoat

	# --- Frame + rider legs (gunmetal, one mesh)
	_mi(body, _merged("sc_frame", func() -> Array:
		var p: Array = [
			_bp(Vector3(0.3, 0.08, 0.94), Vector3(0.0, 0.22, 0.0), Vector3.ZERO, 0.03),
			_bp(Vector3(0.2, 0.05, 0.7), Vector3(0.0, 0.16, 0.0)),
			_bp(Vector3(0.24, 0.012, 0.62), Vector3(0.0, 0.265, 0.04), Vector3.ZERO, 0.004),
			_bp(Vector3(0.028, 0.24, 0.05), Vector3(-0.065, 0.26, -0.42)),
			_bp(Vector3(0.028, 0.24, 0.05), Vector3(0.065, 0.26, -0.42)),
			_bp(Vector3(0.18, 0.05, 0.08), Vector3(0.0, 0.38, -0.41)),
			_bp(Vector3(0.028, 0.07, 0.3), Vector3(-0.065, 0.19, 0.33)),
			_bp(Vector3(0.028, 0.07, 0.3), Vector3(0.065, 0.19, 0.33)),
			_bp(Vector3(0.18, 0.25, 0.05), Vector3(0.0, 0.6, -0.445)),
			_bp(Vector3(0.1, 0.06, 0.08), Vector3(0.0, 1.08, -0.335)),
			_bp(Vector3(0.25, 0.12, 0.16), Vector3(0.0, 0.92, 0.04), Vector3.ZERO, 0.03),
		]
		var legs: Array = [
			[Vector3(-0.075, 0.3, -0.1), Vector3(-0.075, 0.62, -0.2), Vector3(-0.08, 0.9, 0.02)],
			[Vector3(0.075, 0.3, 0.24), Vector3(0.075, 0.6, 0.04), Vector3(0.08, 0.9, 0.06)],
		]
		for leg: Array in legs:
			p.append(_seg_box(leg[0], leg[1], 0.075, 0.08))
			p.append(_seg_box(leg[1], leg[2], 0.09, 0.095))
			p.append([DetailKit.bevel_box(Vector3(0.1, 0.1, 0.1), 0.03), Transform3D(Basis(), leg[1])])
			p.append(_bp(Vector3(0.1, 0.06, 0.18), (leg[0] as Vector3) + Vector3(0.0, -0.0, -0.02), Vector3.ZERO, 0.02))
		return p), frame, Vector3.ZERO, Vector3.ZERO, "Frame")

	# --- Rental-yellow bodywork: stem, fenders, skirts, headlight housing
	_mi(body, _merged("sc_paint", func() -> Array: return [
		_seg_cyl(Vector3(0.0, 0.4, -0.415), Vector3(0.0, 1.06, -0.337), 0.04),
		_bp(Vector3(0.11, 0.025, 0.32), Vector3(0.0, 0.345, -0.43), Vector3(8.0, 0.0, 0.0)),
		_bp(Vector3(0.13, 0.025, 0.34), Vector3(0.0, 0.345, 0.45), Vector3(-14.0, 0.0, 0.0)),
		_bp(Vector3(0.016, 0.07, 0.86), Vector3(-0.158, 0.225, 0.0), Vector3.ZERO, 0.006),
		_bp(Vector3(0.016, 0.07, 0.86), Vector3(0.158, 0.225, 0.0), Vector3.ZERO, 0.006),
		_bp(Vector3(0.13, 0.12, 0.12), Vector3(0.0, 0.44, -0.41)),
		_bp(Vector3(0.15, 0.1, 0.07), Vector3(0.0, 0.86, -0.4), Vector3.ZERO, 0.025),
	]), paint, Vector3.ZERO, Vector3.ZERO, "Paint")

	# --- Neon underglow strips + glow plate (reads as FAST from any angle)
	_mi(body, _merged("sc_neon", func() -> Array: return [
		_bp(Vector3(0.012, 0.018, 0.84), Vector3(-0.168, 0.19, 0.0), Vector3.ZERO, 0.004),
		_bp(Vector3(0.012, 0.018, 0.84), Vector3(0.168, 0.19, 0.0), Vector3.ZERO, 0.004),
		_bp(Vector3(0.14, 0.008, 0.62), Vector3(0.0, 0.132, 0.0), Vector3.ZERO, 0.003),
	]), DetailKit.mat_emissive(COL_NEON, 6.75), Vector3.ZERO, Vector3.ZERO, "Underglow")

	# --- Steel: handlebar, brake levers, bell stalk
	_mi(body, _merged("sc_steel", func() -> Array: return [
		_cp(0.02, 0.62, Vector3(0.0, 1.1, -0.335), Vector3(0.0, 0.0, 90.0), 10),
		_bp(Vector3(0.11, 0.012, 0.03), Vector3(-0.2, 1.09, -0.38), Vector3(0.0, 12.0, 0.0), 0.004),
		_bp(Vector3(0.11, 0.012, 0.03), Vector3(0.2, 1.09, -0.38), Vector3(0.0, -12.0, 0.0), 0.004),
		_cp(0.01, 0.04, Vector3(0.15, 1.12, -0.335), Vector3.ZERO, 6, 0.002),
	]), DetailKit.mat_steel(), Vector3.ZERO, Vector3.ZERO, "Steel")
	_mi(body, _merged("sc_grips", func() -> Array: return [
		_cp(0.032, 0.13, Vector3(-0.275, 1.1, -0.335), Vector3(0.0, 0.0, 90.0), 10),
		_cp(0.032, 0.13, Vector3(0.275, 1.1, -0.335), Vector3(0.0, 0.0, 90.0), 10),
	]), DetailKit.mat_emissive(COL_BELL, 3.0), Vector3.ZERO, Vector3.ZERO, "Grip")
	# Tail light on the kicked-up fender tip
	_mi(body, DetailKit.bevel_box(Vector3(0.12, 0.035, 0.025), 0.008), DetailKit.mat_emissive(Color(1.0, 0.1, 0.15), 5.0), Vector3(0.0, 0.385, 0.625), Vector3(deg_to_rad(-14.0), 0.0, 0.0), "TailLight")

	_wheel_f = _build_wheel(body, -0.42, "WheelF")
	_wheel_r = _build_wheel(body, 0.42, "WheelR")

	# Neon bell (pulses on rev)
	_bell_mat = StandardMaterial3D.new()
	_bell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bell_mat.albedo_color = COL_BELL
	_bell_mat.emission_enabled = true
	_bell_mat.emission = COL_BELL
	_bell_mat.emission_energy_multiplier = 2.5
	var bell: SphereMesh = _r1_cache.get("sc_bell")
	if bell == null:
		bell = SphereMesh.new()
		bell.radius = 0.042
		bell.height = 0.056
		bell.is_hemisphere = true
		bell.radial_segments = 12
		bell.rings = 4
		_r1_cache["sc_bell"] = bell
	_mi(body, bell, _bell_mat, Vector3(0.15, 1.14, -0.335), Vector3.ZERO, "Bell")
	_bell_light = OmniLight3D.new()
	_bell_light.light_color = COL_BELL
	_bell_light.omni_range = 1.6
	_bell_light.light_energy = 0.6
	_bell_light.shadow_enabled = false
	_bell_light.position = Vector3(0.15, 1.2, -0.335)
	body.add_child(_bell_light)

	# Headlight lens + spot
	_mi(body, DetailKit.bevel_cyl(0.055, 0.04, 14, 0.01), DetailKit.mat_emissive(Color(1.0, 0.97, 0.85), 6.0), Vector3(0.0, 0.86, -0.44), Vector3(PI * 0.5, 0.0, 0.0), "Headlight")
	_headlight = SpotLight3D.new()
	_headlight.light_color = Color(1.0, 0.95, 0.85)
	_headlight.spot_range = 9.0
	_headlight.spot_angle = 28.0
	_headlight.light_energy = 1.5
	_headlight.position = Vector3(0.0, 0.86, -0.47)
	_headlight.rotation.x = -0.18
	body.add_child(_headlight)

	# Battery canister WEAKPOINT (2.0x): glowing cell strapped to the front of the stem
	_mi(body, DetailKit.bevel_box(Vector3(0.13, 0.2, 0.04), 0.012), DetailKit.mat_emissive(COL_BATTERY, 4.0), Vector3(0.0, 0.6, -0.475), Vector3.ZERO, "Battery")
	var wp := Marker3D.new()
	wp.name = "Socket_Weakpoint"
	wp.position = Vector3(0.0, 0.6, -0.48)
	wp.set_meta(&"weakpoint_radius", 0.2)
	wp.set_meta(&"weakpoint_multiplier", 2.0)
	wp.set_meta(&"weakpoint_id", &"battery")
	body.add_child(wp)

	# Rear safety whip-flag (pole + pennant, one mesh)
	_flag_pivot = Node3D.new()
	_flag_pivot.name = "FlagPivot"
	_flag_pivot.position = Vector3(0.09, 0.37, 0.56)
	body.add_child(_flag_pivot)
	_mi(_flag_pivot, _merged("sc_flag", func() -> Array: return [
		_bp(Vector3(0.014, 1.1, 0.014), Vector3(0.0, 0.55, 0.0), Vector3.ZERO, 0.004),
		_bp(Vector3(0.008, 0.2, 0.28), Vector3(0.0, 0.99, 0.14), Vector3(-8.0, 0.0, 0.0), 0.003),
	]), DetailKit.mat_emissive(COL_FLAG, 3.5), Vector3.ZERO, Vector3.ZERO, "Flag")

	# --- Rider bot: crouched racing tuck (hips on the deck, torso leans over the bar)
	_rider_lean = Node3D.new()
	_rider_lean.name = "RiderLean"
	_rider_lean.position = Vector3(0.0, 0.95, 0.04)
	_rider_lean.rotation.x = RIDER_LEAN
	body.add_child(_rider_lean)
	_mi(_rider_lean, _merged("sc_rider_core", func() -> Array:
		var p: Array = [
			_bp(Vector3(0.24, 0.34, 0.17), Vector3(0.0, 0.2, 0.0), Vector3.ZERO, 0.04),
			_bp(Vector3(0.38, 0.09, 0.15), Vector3(0.0, 0.38, 0.0), Vector3.ZERO, 0.03),
			_bp(Vector3(0.18, 0.22, 0.08), Vector3(0.0, 0.22, 0.12), Vector3.ZERO, 0.02),
			_cp(0.04, 0.12, Vector3(0.0, 0.46, -0.01), Vector3.ZERO, 8),
		]
		p.append_array(_rider_arm_parts())
		return p), frame, Vector3.ZERO, Vector3.ZERO, "RiderCore")
	_mi(_rider_lean, _merged("sc_rider_paint", func() -> Array: return [
		_bp(Vector3(0.2, 0.22, 0.04), Vector3(0.0, 0.22, -0.095), Vector3.ZERO, 0.015),
		_bp(Vector3(0.11, 0.065, 0.16), Vector3(-0.2, 0.43, 0.0), Vector3(0.0, 0.0, 12.0), 0.02),
		_bp(Vector3(0.11, 0.065, 0.16), Vector3(0.2, 0.43, 0.0), Vector3(0.0, 0.0, -12.0), 0.02),
	]), paint, Vector3.ZERO, Vector3.ZERO, "RiderPlate")
	DetailKit.decal_text(_rider_lean, "BOILR-SHARE\nFLEET 0447", Vector3(0.0, 0.24, 0.161), Vector3.ZERO, 32, DetailKit.STENCIL_WHITE, 0.0016)

	_rider_head = Node3D.new()
	_rider_head.name = "RiderHead"
	_rider_head.position = Vector3(0.0, 0.52, -0.02)
	_rider_head.rotation.x = -RIDER_LEAN - 0.1
	_rider_lean.add_child(_rider_head)
	_mi(_rider_head, _merged("sc_helmet", func() -> Array: return [
		_bp(Vector3(0.22, 0.18, 0.25), Vector3(0.0, 0.09, 0.0), Vector3.ZERO, 0.05),
		_bp(Vector3(0.03, 0.05, 0.22), Vector3(0.0, 0.19, 0.02), Vector3.ZERO, 0.012),
		_bp(Vector3(0.24, 0.04, 0.1), Vector3(0.0, 0.02, 0.09), Vector3(-10.0, 0.0, 0.0), 0.015),
	]), paint, Vector3.ZERO, Vector3.ZERO, "Helmet")
	_mi(_rider_head, DetailKit.bevel_box(Vector3(0.2, 0.075, 0.03), 0.012), DetailKit.mat_glass_visor(), Vector3(0.0, 0.09, -0.125), Vector3.ZERO, "Visor")
	# Angry slit eyes behind the visor (per-instance face mat so revs make them blaze)
	_face_mat = StandardMaterial3D.new()
	_face_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_face_mat.albedo_color = COL_FACE
	_face_mat.emission_enabled = true
	_face_mat.emission = COL_FACE
	_face_mat.emission_energy_multiplier = 3.0
	var eyes: Array = DetailKit.add_eyes(_rider_head, [Vector3(-0.05, 0.095, -0.142), Vector3(0.05, 0.095, -0.142)], COL_FACE, 0.024, Vector3(0, 0, -1), false, false)
	for e: MeshInstance3D in eyes:
		e.material_override = _face_mat
	if eyes.size() >= 2:
		_eye_l = eyes[0]
		_eye_r = eyes[1]
		_eye_l.name = "EyeL"
		_eye_r.name = "EyeR"

	# --- Decals: hazard stripes on the fender, barcode + fleet stencil on the deck skirts
	DetailKit.decal(body, "hazard", Vector2(0.11, 0.2), Vector3(0.0, 0.361, 0.46), Vector3(-104.0, 0.0, 0.0))
	DetailKit.decal(body, "barcode", Vector2(0.12, 0.055), Vector3(0.167, 0.225, 0.22), Vector3(0.0, 90.0, 0.0))
	DetailKit.decal_text(body, "BOILR-SHARE  #0447", Vector3(-0.167, 0.225, 0.0), Vector3(0.0, -90.0, 0.0), 32, Color(0.06, 0.06, 0.07), 0.0011)

	# Neon underglow light
	var under := OmniLight3D.new()
	under.light_color = COL_NEON
	under.omni_range = 2.2
	under.light_energy = 2.4
	under.shadow_enabled = false
	under.position = Vector3(0.0, 0.08, 0.0)
	body.add_child(under)

	_damage_rig = DetailKit.add_damage_rig(body, 0.55, 0.18)

	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 0.5, -0.5)
	body.add_child(muzzle)
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, 0.1, -0.15)
	_rider_head.add_child(eye)
	return root


## Idle micro-motion + rider tuck (visual only; all peers). Called from _animate().
## Cheap: no allocations; camera-distance gate re-evaluated every 12 frames.
var _r1_vis_tick: int = 0
var _r1_near: bool = true


func _r1_detail_visible() -> bool:
	_r1_vis_tick -= 1
	if _r1_vis_tick <= 0:
		_r1_vis_tick = 12
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		_r1_near = cam == null or cam.global_position.distance_squared_to(global_position) < 1225.0  # 35 m
	return _r1_near


func _animate_detail(dt: float) -> void:
	if _eye_l != null and _eye_r != null:
		_eye_l.scale *= Vector3(1.7, 0.8, 0.6)
		_eye_r.scale *= Vector3(1.7, 0.8, 0.6)
	if not _showcase and not _r1_detail_visible():
		return
	var hot: bool = (net_aux & (AUX_REV | AUX_DASH)) != 0
	var k: float = clampf(dt * 8.0, 0.0, 1.0)
	if _rider_lean != null:
		var want: float = RIDER_LEAN - (0.12 if hot else 0.0) + sin(_vis_t * 2.2 + _jitter_phase) * 0.025
		_rider_lean.rotation.x = lerpf(_rider_lean.rotation.x, want, k)
		_rider_lean.rotation.z = sin(_vis_t * 1.3 + _jitter_phase) * 0.035
	if _rider_head != null:
		var look: float = 0.0 if hot else sin(_vis_t * 0.9 + _jitter_phase * 1.7) * 0.28
		_rider_head.rotation.y = lerpf(_rider_head.rotation.y, look, k)
		_rider_head.rotation.x = -(_rider_lean.rotation.x if _rider_lean != null else RIDER_LEAN) - 0.1
