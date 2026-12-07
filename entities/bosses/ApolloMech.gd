extends "res://entities/bosses/BossBase.gd"
## APOLLO MECH: boss 2 (GDD §4) at the Neil Armstrong Hall of Engineering.
## A retro-space astronaut mech in white and gold with a gold visor. Original design: no agency logos.
##   P1 "One Small Step": walks the mall. The stomp sends out an expanding 7 m shock ring that only hits
##      grounded players (jump it). Two shoulder rocket pods (weakpoints, 500 HP each) fire 6-rocket salvos.
##   P2 "Liftoff": jets up 20 m and does telegraphed strafing runs. 800 dmg to the backpack boosters
##      (2.5x weakpoints) or an EMP crash-lands it, staggered for 6 s.
##   P3 "Moonwalk": low gravity for players (player.apply_status(&"low_gravity") when supported). The
##      lunar-module laser sweeps the arena and the Armstrong plinth blocks it (LOS on layer 1).
##      Overdrive: x1.3 cadence.
## Server-authoritative. Clients render from net_aux bits, net_phase, net_yaw and the FX RPCs.

signal pod_destroyed(index: int)
signal crash_landed
signal lifted_off
signal laser_sweep_started

const AUX_POD_L: int = 1
const AUX_POD_R: int = 2
const AUX_AIR: int = 4
const AUX_CRASHED: int = 8
const AUX_LASER: int = 16
const AUX_STOMP: int = 32
const AUX_SALVO: int = 64
const AUX_STRAFE: int = 128

const POD_MAX_HP: float = 500.0
const BOOSTER_CRASH_DMG: float = 800.0
const STOMP_DAMAGE: float = 80.0
const Kit := preload("res://entities/enemies/EnemyMeshKit.gd")
## The visual is authored in design units (~7.1 m) and uniformly scaled to ~8.9 m (about 5x player
## height). Every gameplay-space number derived from the mesh (emitter, sockets, capsule, blast
## radii) is in world units = design * VIS_SCALE.
const VIS_SCALE: float = 1.25
const STOMP_RADIUS: float = 8.75
const BLAST_RADIUS: float = 7.5   # liftoff scorch / crash-landing blast and their telegraphs
const FAR_ANIM_DIST_SQ: float = 150.0 * 150.0
const STOMP_RING_SEC: float = 0.6
const STOMP_TELEGRAPH_SEC: float = 1.1
const FLIGHT_ALT: float = 20.0
const CRASH_STAGGER_SEC: float = 6.0
const LASER_DAMAGE: float = 65.0
const LASER_ARC_DEG: float = 220.0
const LASER_TELEGRAPH_SEC: float = 1.6
const LASER_SWEEP_SEC: float = 3.0
const BASE_GRAVITY: float = 22.0
const LOW_GRAV_MULT: float = 0.4
const EMITTER_DESIGN: Vector3 = Vector3(0.0, 2.55, -1.95)          # in visual (design) space
const EMITTER_LOCAL: Vector3 = EMITTER_DESIGN * VIS_SCALE             # body space (world units)
const STATUE_POS: Vector3 = Vector3(-25.5, 2.09, -433.0)   # data/poi.json "armstrong_statue"

const C_WHITE: Color = Color(0.92, 0.92, 0.9)
const C_GOLD: Color = Color(1.0, 0.75, 0.25)
const C_ORANGE: Color = Color(1.0, 0.5, 0.12)
const C_MAGENTA: Color = Color(1.0, 0.15, 0.75)
const C_CYAN: Color = Color(0.1, 0.9, 1.0)
const C_RED: Color = Color(1.0, 0.12, 0.08)

# ---- public / debug state ----------------------------------------------------------
var pod_hp: Array[float] = [POD_MAX_HP, POD_MAX_HP]
var cadence: float = 1.0
var debug_ai_paused: bool = false
var debug_counts: Dictionary = {
	"stomps": 0, "rockets": 0, "strafe_runs": 0, "strafe_shots": 0, "crashes": 0,
	"laser_sweeps": 0, "laser_hits": 0, "laser_blocked": 0, "low_grav_calls": 0, "liftoffs": 0,
}
## True when a player lacked apply_status(), so the P3 low gravity was skipped for them.
var _low_gravity_unsupported: bool = false
var plinth_is_stand_in: bool = true

# ---- host combat state --------------------------------------------------------------
var _pod_areas: Array[Area3D] = [null, null]
var _booster_areas: Array[Area3D] = [null, null]
var _pod_destroyed: Array[bool] = [false, false]
var _booster_dmg: float = 0.0
## Sub-part HP / thresholds scaled with the boss's spawn hp multiplier (player count, elite).
var pod_max_hp: float = POD_MAX_HP
var booster_crash_dmg: float = BOOSTER_CRASH_DMG
var _airborne: bool = false
var _crashing: bool = false
var _crashed_visual: bool = false
var _liftoff_pending: bool = false
var _relaunch_timer: float = -1.0
var _strafe_stage: int = 0
var _strafe_a: Vector3 = Vector3.ZERO
var _strafe_b: Vector3 = Vector3.ZERO
var _strafe_timer: float = 0.0
var _strafe_shot_timer: float = 0.0
var _stomp_pending: bool = false
var _ring_active: bool = false
var _ring_t: float = 0.0
var _ring_center: Vector3 = Vector3.ZERO
var _ring_hit: Dictionary = {}
var _salvo_window: float = 0.0
var _laser_charging: bool = false
var _laser_active: bool = false
var _laser_t: float = 0.0
var _laser_dur: float = LASER_SWEEP_SEC
var _laser_from: float = 0.0
var _laser_to: float = 0.0
var _laser_prev: float = 0.0
var _laser_hit: Dictionary = {}
var _lowgrav_timer: float = 0.0
var _plinth_pos: Vector3 = Vector3.INF

# ---- visuals --------------------------------------------------------------------------
var _m_white: StandardMaterial3D
var _m_gold: StandardMaterial3D
var _m_dark: StandardMaterial3D
var _m_grey: StandardMaterial3D
var _m_visor: StandardMaterial3D
var _m_emitter: StandardMaterial3D
var _m_antenna: StandardMaterial3D
var _torso: Node3D
var _helmet: Node3D
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _shoulders: Array[Node3D] = []
var _elbows: Array[Node3D] = []
var _pods: Array[Node3D] = []
var _flames: Array[Node3D] = []
var _flame_light: OmniLight3D
var _beam: Node3D
var _countdown: Label3D
var _holo_astro: Node3D
var _walk_phase: float = 0.0
var _anim_t: float = 0.0
var _showcase_speed: float = -1.0
var _m_hud: StandardMaterial3D
var _radar: Node3D
var _shimmer: Node3D
var _far_accum: float = 0.0

static var _shimmer_mat: ShaderMaterial = null
static var _holo_mats: Dictionary = {}
# Holo barrier restyle (same look as HydraPump): see-through from inside, fresnel edges + rails only.
const HOLO_SHADER := "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;\nuniform vec4 tint : source_color = vec4(0.2, 0.9, 1.0, 1.0);\nvoid fragment() {\n\tfloat fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);\n\tfloat v = UV.y;\n\tfloat band = smoothstep(0.9, 1.0, v) * 0.9 + smoothstep(0.08, 0.0, v) * 0.6;\n\tfloat grid = step(0.96, fract(UV.x * 14.0)) * 0.25;\n\tfloat scan = smoothstep(0.97, 1.0, fract(v * 3.0 - TIME * 0.35)) * 0.12;\n\tALBEDO = tint.rgb * 1.6;\n\tALPHA = clamp(0.02 + fres * 0.5 + band + grid * (0.2 + fres) + scan, 0.0, 1.0) * tint.a;\n}\n"

const SHIMMER_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	float t = TIME * 7.0;
	float edge = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.4);
	float fade = smoothstep(0.0, 0.2, UV.y) * smoothstep(1.0, 0.55, UV.y);
	vec2 d = vec2(sin(UV.y * 38.0 - t + UV.x * 25.1327), cos(UV.y * 29.0 - t * 1.3 + UV.x * 18.8496));
	d *= 0.014 * edge * fade;
	ALBEDO = textureLod(screen_tex, SCREEN_UV + d, 0.0).rgb + vec3(1.0, 0.5, 0.15) * 0.05 * fade;
	ALPHA = edge * fade;
}
"""


func _init() -> void:
	super._init()
	enemy_type = &"apollo_mech"
	enemy_display_name = "Apollo Mech"
	boss_display_name = "APOLLO MECH"
	max_hp = 6000.0
	max_shield = 1200.0
	hp = max_hp
	shield = max_shield
	bounty_credits = 1500
	phase_thresholds = [0.66, 0.33]
	taunt_pool = &"boss_apollo"
	move_speed = 3.6
	preferred_range = 10.0
	detection_range = 90.0
	gravity_mps2 = BASE_GRAVITY
	arena_radius = 42.0
	arena_neon_color = C_GOLD
	arena_accent_color = C_CYAN


func _ready() -> void:
	if get_node_or_null("BodyShape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "BodyShape"
		var cap := CapsuleShape3D.new()
		cap.radius = 1.7 * VIS_SCALE
		cap.height = 6.4 * VIS_SCALE
		cs.shape = cap
		cs.position = Vector3(0.0, 3.2 * VIS_SCALE, 0.0)
		add_child(cs)
	if visual_root == null:
		visual_root = _build_visual()
		add_child(visual_root)
	super._ready()


func _setup_archetype_visual_and_weakpoints() -> void:
	# Sockets live under the scaled visual root, so the sphere radius is given in design units and
	# the world radius is published in the meta (pods ~1.2 m, boosters ~1.0 m in world space).
	_pod_areas[0] = _scaled_weakpoint(&"Socket_PodL", 1.2, 2.0, "Weakpoint_PodL")
	_pod_areas[1] = _scaled_weakpoint(&"Socket_PodR", 1.2, 2.0, "Weakpoint_PodR")
	_booster_areas[0] = _scaled_weakpoint(&"Socket_BoosterL", 1.0, 2.5, "Weakpoint_BoosterL")
	_booster_areas[1] = _scaled_weakpoint(&"Socket_BoosterR", 1.0, 2.5, "Weakpoint_BoosterR")
	for a: Area3D in _booster_areas:
		set_weakpoint_active(a, false)


# ======================================================================================
# Helpers
# ======================================================================================

func _scaled_weakpoint(sock: StringName, world_r: float, mult: float, area_name: String) -> Area3D:
	var a: Area3D = register_weakpoint_area(sock, world_r / VIS_SCALE, mult, area_name)
	if a != null:
		a.set_meta(&"weakpoint_radius", world_r)
	return a


func _ground_y() -> float:
	if arena_center.is_finite():
		return arena_center.y
	return global_position.y if is_inside_tree() else 0.0


func _center() -> Vector3:
	return arena_center if arena_center.is_finite() else global_position


func _pod_alive(i: int) -> bool:
	return i >= 0 and i < 2 and not _pod_destroyed[i]


func pods_alive() -> int:
	return (0 if _pod_destroyed[0] else 1) + (0 if _pod_destroyed[1] else 1)


func is_airborne() -> bool:
	return _airborne


func _busy_stunned() -> bool:
	return is_emp_stunned() or is_staggered() or is_brittle_frozen()


func get_emitter_position() -> Vector3:
	return global_transform * EMITTER_LOCAL


func get_plinth_position() -> Vector3:
	return _plinth_pos


func get_pod_area(i: int) -> Area3D:
	return _pod_areas[i] if i >= 0 and i < 2 else null


func get_booster_area(i: int) -> Area3D:
	return _booster_areas[i] if i >= 0 and i < 2 else null


static func _yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


static func _yaw_dir(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _clamp_to_arena(p: Vector3, margin: float) -> Vector3:
	var c: Vector3 = _center()
	var off := Vector3(p.x - c.x, 0.0, p.z - c.z)
	var lim: float = maxf(4.0, arena_radius - margin)
	if off.length() > lim:
		off = off.normalized() * lim
	return Vector3(c.x + off.x, p.y, c.z + off.z)


func _player_grounded(p: Node3D, plane_y: float) -> bool:
	var h: float = p.global_position.y - plane_y
	if h >= 0.55:
		return false
	if p is CharacterBody3D and not (p as CharacterBody3D).is_on_floor() and h > 0.2:
		return false
	return true


# ======================================================================================
# Tick (host): pre -> BossBase/EnemyBase -> hazards
# ======================================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if is_dead or not is_finite(delta) or delta <= 0.0:
		return
	_tick_hazards(minf(delta, 0.1))


func _boss_tick(delta: float, target: Node3D) -> void:
	if _airborne:
		_flight_tick(delta, target)
		return
	if _crashing:
		return
	if _laser_active or _laser_charging or _stomp_pending:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		return
	if target == null or not is_instance_valid(target) or debug_ai_paused:
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		return
	var my: Vector3 = global_position
	var tp: Vector3 = target.global_position
	var flat := Vector3(tp.x - my.x, 0.0, tp.z - my.z)
	var dist: float = flat.length()
	var dir: Vector3 = flat / dist if dist > 0.01 else _yaw_dir(rotation.y)
	safe_look_at_horizontal(tp, delta, 3.0 if net_phase < 3 else 5.0)
	var want := Vector3.ZERO
	var spd: float = get_effective_move_speed()
	if net_phase >= 3:
		# Moonwalk: glide backwards while facing the target, keeping ~15 m.
		var side := Vector3(-dir.z, 0.0, dir.x) * (0.6 if fmod(_boss_time, 8.0) < 4.0 else -0.6)
		if dist < 12.0:
			want = (-dir + side).normalized() * spd * 1.25
		elif dist > 18.0:
			want = dir * spd
		else:
			want = side * spd
	elif dist > preferred_range:
		want = dir * spd
	var off: Vector3 = my - _center()
	off.y = 0.0
	if off.length() > arena_radius - 4.0:
		want += -off.normalized() * spd
	velocity.x = move_toward(velocity.x, want.x, 14.0 * delta)
	velocity.z = move_toward(velocity.z, want.z, 14.0 * delta)
	# Decisions.
	if net_phase == 2 and _relaunch_timer <= 0.0 and not _liftoff_pending:
		_begin_liftoff()
		return
	if dist <= STOMP_RADIUS + 1.5 and cooldown_ready(&"stomp"):
		_start_stomp()
	elif net_phase >= 3 and cooldown_ready(&"laser") and dist < arena_radius * 2.0:
		_start_laser(tp)
	elif pods_alive() > 0 and cooldown_ready(&"salvo") and dist > 6.0:
		_start_salvo(target)


func _tick_hazards(dt: float) -> void:
	# Stomp shock ring: expands 0..7 m over 0.6 s, hits grounded players once.
	if _ring_active:
		var r_prev: float = STOMP_RADIUS * clampf(_ring_t / STOMP_RING_SEC, 0.0, 1.0)
		_ring_t += dt
		var r: float = STOMP_RADIUS * clampf(_ring_t / STOMP_RING_SEC, 0.0, 1.0)
		for p: Node3D in get_target_players():
			var id: int = p.get_instance_id()
			if _ring_hit.has(id):
				continue
			var d: float = Vector2(p.global_position.x - _ring_center.x, p.global_position.z - _ring_center.z).length()
			if d < r_prev - 0.5 or d > r + 0.5:
				continue
			if not _player_grounded(p, _ring_center.y):
				continue
			_ring_hit[id] = true
			damage_player(p, STOMP_DAMAGE, &"kinetic", p.global_position + Vector3(0.0, 0.3, 0.0))
			var out := Vector3(p.global_position.x - _ring_center.x, 0.0, p.global_position.z - _ring_center.z)
			push_player(p, (out.normalized() if out.length() > 0.01 else Vector3.FORWARD) * 9.0 + Vector3(0.0, 4.0, 0.0))
		if _ring_t >= STOMP_RING_SEC:
			_ring_active = false

	if _salvo_window > 0.0:
		_salvo_window -= dt

	# Crash landing.
	if _crashing and (is_on_floor() or global_position.y <= _ground_y() + 0.2):
		_on_crash_landed()
	if _crashed_visual and not is_staggered():
		_crashed_visual = false

	# P2 relaunch countdown (only while upright and grounded).
	if net_phase == 2 and not _airborne and not _crashing and not _liftoff_pending and not is_staggered():
		if _relaunch_timer > 0.0:
			_relaunch_timer -= dt

	# Laser sweep.
	if _laser_active:
		_laser_tick(dt)

	# P3 low gravity pulses.
	if net_phase >= 3:
		_lowgrav_timer -= dt
		if _lowgrav_timer <= 0.0:
			_lowgrav_timer = 2.0
			_pulse_low_gravity()

	_update_aux()


func _update_aux() -> void:
	var a: int = 0
	if _pod_destroyed[0]:
		a |= AUX_POD_L
	if _pod_destroyed[1]:
		a |= AUX_POD_R
	if _airborne or _crashing:
		a |= AUX_AIR
	if _crashed_visual:
		a |= AUX_CRASHED
	if _laser_active:
		a |= AUX_LASER
	if _stomp_pending or _ring_active:
		a |= AUX_STOMP
	if _salvo_window > 0.0:
		a |= AUX_SALVO
	if _strafe_stage == 3:
		a |= AUX_STRAFE
	net_aux = a


# ======================================================================================
# Phases
# ======================================================================================

func _on_phase_entered(phase: int) -> void:
	match phase:
		2:
			for a: Area3D in _booster_areas:
				set_weakpoint_active(a, true)
			if is_net_authority():
				net_sfx(&"boss_phase")
				_begin_liftoff()
		3:
			_set_visor(C_MAGENTA, 4.0)
			if is_net_authority():
				net_sfx(&"boss_phase")
				cadence = 1.3
				if _airborne or _crashing:
					_soft_land()
				_strafe_stage = 0
				gravity_mps2 = BASE_GRAVITY * LOW_GRAV_MULT
				_lowgrav_timer = 0.0
				_pulse_low_gravity()
				start_cooldown(&"laser", 2.5)
	_update_countdown()


func _soft_land() -> void:
	_airborne = false
	_crashing = false
	use_gravity = true
	velocity.y = minf(velocity.y, -2.0)


# ======================================================================================
# P1: One Small Step (stomp) + rocket pods
# ======================================================================================

func _start_stomp() -> void:
	if _stomp_pending or is_dead:
		return
	start_cooldown(&"stomp", 7.5 / cadence)
	_stomp_pending = true
	set_ai_state(AIState.TELEGRAPH, STOMP_TELEGRAPH_SEC)
	var feet := Vector3(global_position.x, _ground_y() + 0.05, global_position.z)
	telegraph_circle(feet, STOMP_RADIUS, STOMP_TELEGRAPH_SEC / cadence, C_ORANGE)
	try_taunt(&"attack", 0.4)
	after(STOMP_TELEGRAPH_SEC / cadence, _stomp_impact)


func _stomp_impact() -> void:
	_stomp_pending = false
	if is_dead or _busy_stunned() or _airborne:
		return
	_ring_center = Vector3(global_position.x, global_position.y, global_position.z)
	_ring_t = 0.0
	_ring_hit.clear()
	_ring_active = true
	debug_counts["stomps"] = int(debug_counts["stomps"]) + 1
	net_fx(&"apollo_ring", _ring_center + Vector3(0.0, 0.15, 0.0), Vector3.ZERO, STOMP_RADIUS)
	net_sfx(&"boss_slam")


func _start_salvo(target: Node3D) -> void:
	if target == null or not is_instance_valid(target) or pods_alive() == 0:
		return
	start_cooldown(&"salvo", 9.0 / cadence)
	_salvo_window = 1.4
	set_ai_state(AIState.ATTACK, 1.0)
	net_sfx(&"mortar_launch")
	try_taunt(&"attack", 0.5)
	var tp: Vector3 = target.global_position
	for pod in 2:
		if not _pod_alive(pod):
			continue
		for j in 3:
			after(0.5 + float(j) * 0.12 + float(pod) * 0.06, _fire_rocket.bind(pod, tp))


func _fire_rocket(pod: int, tp: Vector3) -> void:
	if not _pod_alive(pod) or is_dead or is_emp_stunned():
		return
	var sock: Node3D = get_socket(&"Socket_PodL" if pod == 0 else &"Socket_PodR")
	var from: Vector3 = (sock.global_position if sock != null else global_position + Vector3(0.0, 6.0 * VIS_SCALE, 0.0)) + Vector3(0.0, 0.5 * VIS_SCALE, 0.0)
	var ang: float = randf() * TAU
	var rad: float = sqrt(randf()) * 5.0
	var dst := Vector3(tp.x + cos(ang) * rad, _ground_y(), tp.z + sin(ang) * rad)
	var vel: Vector3 = EnemyProjectilesScript.ballistic_velocity(from, dst, 14.0, 1.6)
	fire_projectile(from, vel, 30.0, {
		"gravity": 14.0, "radius": 3.2, "kind": &"rocket", "dmg_type": &"explosive", "telegraph": true,
		"color": C_ORANGE, "size": 1.3, "life": 4.0,
	})
	debug_counts["rockets"] = int(debug_counts["rockets"]) + 1


func _destroy_pod(i: int) -> void:
	if _pod_destroyed[i]:
		return
	_pod_destroyed[i] = true
	pod_hp[i] = 0.0
	set_weakpoint_active(_pod_areas[i], false)
	var sock: Node3D = get_socket(&"Socket_PodL" if i == 0 else &"Socket_PodR")
	var p: Vector3 = sock.global_position if sock != null else global_position + Vector3(0.0, 6.0 * VIS_SCALE, 0.0)
	explode_at(p, 3.5, 0.0, &"explosive", C_ORANGE)
	net_fx(&"apollo_spark", p)
	net_sfx(&"enemy_explosion", p)
	try_taunt(&"hurt", 1.0)
	_update_aux()
	pod_destroyed.emit(i)


# ======================================================================================
# Damage routing: pods / boosters
# ======================================================================================

func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	var part: int = -1
	if is_weakpoint and is_net_authority() and not is_dead:
		var area: Area3D = null
		var pend: Variant = _pending_weakpoint_area
		if typeof(pend) == TYPE_OBJECT and is_instance_valid(pend) and pend is Area3D:
			area = pend as Area3D
		else:
			area = _nearest_active_area(hit_pos)
		part = _part_of(area)
	var dealt: float = super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)
	if part >= 0 and dealt > 0.0 and not is_dead:
		_on_part_damaged(part, dealt)
	return dealt


func _nearest_active_area(p: Vector3) -> Area3D:
	if not p.is_finite():
		return null
	var best: Area3D = null
	var best_d: float = INF
	for a: Area3D in _pod_areas + _booster_areas:
		if a == null or not is_instance_valid(a) or a.collision_layer == 0 or not a.is_inside_tree():
			continue
		var r: float = float(a.get_meta(&"weakpoint_radius", 0.5)) + WEAKPOINT_SPATIAL_MARGIN_M
		var d: float = a.global_position.distance_to(p)
		if d <= r and d < best_d:
			best_d = d
			best = a
	return best


func _part_of(a: Area3D) -> int:
	if a == null:
		return -1
	if a == _pod_areas[0]:
		return 0
	if a == _pod_areas[1]:
		return 1
	if a == _booster_areas[0] or a == _booster_areas[1]:
		return 2
	return -1


func _on_part_damaged(part: int, dealt: float) -> void:
	if part < 2:
		if _pod_destroyed[part]:
			return
		pod_hp[part] = maxf(0.0, pod_hp[part] - dealt)
		if pod_hp[part] <= 0.0:
			_destroy_pod(part)
	elif _airborne:
		_booster_dmg += dealt
		if _booster_dmg >= booster_crash_dmg:
			_crash()


func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	super._on_emp_stunned(duration_sec, source)
	if _airborne:
		_crash()


# ======================================================================================
# P2: Liftoff / strafing runs / crash
# ======================================================================================

func _begin_liftoff() -> void:
	if _airborne or _crashing or _liftoff_pending or is_dead or net_phase != 2:
		return
	_liftoff_pending = true
	set_ai_state(AIState.TELEGRAPH, 1.0)
	telegraph_circle(Vector3(global_position.x, _ground_y() + 0.05, global_position.z), BLAST_RADIUS, 1.0, C_ORANGE)
	net_sfx(&"mortar_launch")
	try_taunt(&"attack", 0.8)
	after(1.0, _liftoff)


func _liftoff() -> void:
	_liftoff_pending = false
	if is_dead or net_phase != 2 or _airborne:
		return
	if _busy_stunned():
		_relaunch_timer = 3.0
		return
	explode_at(Vector3(global_position.x, _ground_y() + 0.3, global_position.z), BLAST_RADIUS, 35.0, &"fire", C_ORANGE)
	_airborne = true
	_crashing = false
	use_gravity = false
	_booster_dmg = 0.0
	_strafe_stage = 0
	velocity.y = 9.0
	start_cooldown(&"strafe", 1.5)
	debug_counts["liftoffs"] = int(debug_counts["liftoffs"]) + 1
	_update_aux()
	lifted_off.emit()


func _flight_tick(delta: float, target: Node3D) -> void:
	var tgt_y: float = _ground_y() + FLIGHT_ALT
	velocity.y = clampf((tgt_y - global_position.y) * 2.0, -8.0, 10.0)
	var my: Vector3 = global_position
	match _strafe_stage:
		0:
			var want := Vector3.ZERO
			if target != null and is_instance_valid(target):
				safe_look_at_horizontal(target.global_position, delta, 3.0)
				var off := Vector3(my.x - target.global_position.x, 0.0, my.z - target.global_position.z)
				if off.length() > 16.0:
					want = -off.normalized() * 6.0
				if not debug_ai_paused and cooldown_ready(&"strafe") and my.y > tgt_y - 4.0:
					plan_strafe(target.global_position)
			velocity.x = move_toward(velocity.x, want.x, 10.0 * delta)
			velocity.z = move_toward(velocity.z, want.z, 10.0 * delta)
		1:
			var to_a := Vector3(_strafe_a.x - my.x, 0.0, _strafe_a.z - my.z)
			_strafe_timer -= delta
			safe_look_at_horizontal(_strafe_b, delta, 4.0)
			if to_a.length() < 1.5 or _strafe_timer <= 0.0:
				_strafe_stage = 2
				_strafe_timer = 1.3 / cadence
				velocity.x = 0.0
				velocity.z = 0.0
				var ga := Vector3(_strafe_a.x, _ground_y() + 0.08, _strafe_a.z)
				var gb := Vector3(_strafe_b.x, _ground_y() + 0.08, _strafe_b.z)
				var dir: Vector3 = (gb - ga).normalized()
				var side := Vector3(-dir.z, 0.0, dir.x) * 2.6
				telegraph_line(ga, gb, _strafe_timer, C_RED, 0.6)
				telegraph_line(ga + side, gb + side, _strafe_timer, C_ORANGE, 0.15)
				telegraph_line(ga - side, gb - side, _strafe_timer, C_ORANGE, 0.15)
				net_sfx(&"enemy_laser_charge")
			else:
				var v: Vector3 = to_a.normalized() * minf(18.0, to_a.length() * 3.0)
				velocity.x = v.x
				velocity.z = v.z
		2:
			velocity.x = 0.0
			velocity.z = 0.0
			safe_look_at_horizontal(_strafe_b, delta, 6.0)
			_strafe_timer -= delta
			if _strafe_timer <= 0.0:
				_strafe_stage = 3
				_strafe_shot_timer = 0.0
				_strafe_timer = 6.0
				debug_counts["strafe_runs"] = int(debug_counts["strafe_runs"]) + 1
				try_taunt(&"attack", 0.3)
		3:
			var dir3 := Vector3(_strafe_b.x - _strafe_a.x, 0.0, _strafe_b.z - _strafe_a.z).normalized()
			velocity.x = dir3.x * 20.0
			velocity.z = dir3.z * 20.0
			_strafe_timer -= delta
			_strafe_shot_timer -= delta
			if _strafe_shot_timer <= 0.0:
				_strafe_shot_timer = 0.12 / cadence
				var from: Vector3 = my + Vector3(0.0, 2.0 * VIS_SCALE, 0.0) + dir3 * (1.5 * VIS_SCALE)
				var ground := Vector3(my.x, _ground_y(), my.z) + dir3 * 3.0 + Vector3(-dir3.z, 0.0, dir3.x) * randf_range(-1.4, 1.4)
				fire_projectile(from, (ground - from).normalized() * 70.0, 28.0, {
					"radius": 2.6, "kind": &"bolt", "dmg_type": &"explosive", "color": C_ORANGE, "size": 1.0, "life": 2.0,
				})
				debug_counts["strafe_shots"] = int(debug_counts["strafe_shots"]) + 1
			var rem: Vector3 = _strafe_b - my
			rem.y = 0.0
			if rem.dot(dir3) <= 0.0 or _strafe_timer <= 0.0:
				_strafe_stage = 0
				start_cooldown(&"strafe", 3.5 / cadence)


## Host/test: plan a strafing run through point p (A -> B along the boss->p line, clamped to the arena).
func plan_strafe(p: Vector3) -> void:
	var my: Vector3 = global_position
	var d := Vector3(p.x - my.x, 0.0, p.z - my.z)
	if d.length() < 1.0:
		d = _yaw_dir(rotation.y)
	d = d.normalized()
	var reach: float = arena_radius * 0.8
	_strafe_a = _clamp_to_arena(Vector3(p.x, my.y, p.z) - d * reach, 3.0)
	_strafe_b = _clamp_to_arena(Vector3(p.x, my.y, p.z) + d * reach, 3.0)
	_strafe_stage = 1
	_strafe_timer = 6.0


func _crash() -> void:
	if not _airborne or is_dead:
		return
	_airborne = false
	_crashing = true
	_strafe_stage = 0
	use_gravity = true
	gravity_mps2 = 45.0
	velocity = Vector3(velocity.x * 0.3, -6.0, velocity.z * 0.3)
	telegraph_circle(Vector3(global_position.x, _ground_y() + 0.05, global_position.z), BLAST_RADIUS, 0.9, C_RED)
	net_fx(&"apollo_spark", global_position + Vector3(0.0, 3.3, 1.7) * VIS_SCALE)
	net_sfx(&"enemy_explosion")
	try_taunt(&"hurt", 1.0, &"boss_apollo")
	debug_counts["crashes"] = int(debug_counts["crashes"]) + 1
	_update_aux()


func _on_crash_landed() -> void:
	_crashing = false
	gravity_mps2 = BASE_GRAVITY * (LOW_GRAV_MULT if net_phase >= 3 else 1.0)
	velocity = Vector3.ZERO
	explode_at(Vector3(global_position.x, _ground_y() + 0.3, global_position.z), BLAST_RADIUS, 45.0, &"explosive", C_ORANGE)
	net_fx(&"apollo_ring", Vector3(global_position.x, _ground_y() + 0.15, global_position.z), Vector3.ZERO, BLAST_RADIUS)
	net_sfx(&"boss_slam")
	apply_stagger(CRASH_STAGGER_SEC, true)
	set_ai_state(AIState.STUNNED, CRASH_STAGGER_SEC)
	_crashed_visual = true
	_relaunch_timer = 10.0
	_update_aux()
	crash_landed.emit()


# ======================================================================================
# P3: Moonwalk (low gravity + lunar-module laser sweep)
# ======================================================================================

func _pulse_low_gravity() -> void:
	var c: Vector3 = _center()
	for p: Node3D in get_target_players():
		if Vector2(p.global_position.x - c.x, p.global_position.z - c.z).length() > arena_radius + 5.0:
			continue
		if p.has_method(&"apply_status"):
			p.call(&"apply_status", &"low_gravity", {"mult": LOW_GRAV_MULT, "sec": 3.0, "source": self})
			debug_counts["low_grav_calls"] = int(debug_counts["low_grav_calls"]) + 1
		else:
			_low_gravity_unsupported = true


func _start_laser(aim: Vector3) -> void:
	if _laser_active or _laser_charging or is_dead:
		return
	start_cooldown(&"laser", 12.0 / cadence)
	_laser_charging = true
	set_ai_state(AIState.TELEGRAPH, LASER_TELEGRAPH_SEC)
	velocity.x = 0.0
	velocity.z = 0.0
	var e: Vector3 = get_emitter_position()
	var yaw0: float = _yaw_to(e, aim)
	var half: float = deg_to_rad(LASER_ARC_DEG * 0.5)
	var s: float = 1.0 if randf() < 0.5 else -1.0
	_laser_from = yaw0 - half * s
	_laser_to = yaw0 + half * s
	rotation.y = _laser_from
	var g: Vector3 = Vector3(e.x, _ground_y() + 0.1, e.z)
	var reach: float = arena_radius * 1.6
	for i in 7:
		var yaw: float = lerpf(_laser_from, _laser_to, float(i) / 6.0)
		var edge: bool = i == 0 or i == 6
		telegraph_line(g, g + _yaw_dir(yaw) * reach, LASER_TELEGRAPH_SEC, C_MAGENTA, 0.5 if edge else 0.15)
	net_sfx(&"enemy_laser_charge")
	try_taunt(&"attack", 0.6)
	after(LASER_TELEGRAPH_SEC, _laser_begin)


func _laser_begin() -> void:
	_laser_charging = false
	if is_dead or _busy_stunned():
		return
	_laser_active = true
	_laser_t = 0.0
	_laser_dur = LASER_SWEEP_SEC / cadence
	_laser_prev = _laser_from
	_laser_hit.clear()
	rotation.y = _laser_from
	set_ai_state(AIState.SPECIAL, _laser_dur)
	debug_counts["laser_sweeps"] = int(debug_counts["laser_sweeps"]) + 1
	net_sfx(&"enemy_shoot")
	_update_aux()
	laser_sweep_started.emit()


func _laser_tick(dt: float) -> void:
	if _busy_stunned():
		_laser_end()
		return
	_laser_t += dt
	var k: float = clampf(_laser_t / maxf(0.05, _laser_dur), 0.0, 1.0)
	var yaw: float = lerpf(_laser_from, _laser_to, k)
	rotation.y = yaw
	var e: Vector3 = get_emitter_position()
	var span: float = yaw - _laser_prev
	var sgn: float = 1.0 if span >= 0.0 else -1.0
	var reach: float = arena_radius * 2.0 + 5.0
	for p: Node3D in get_target_players():
		var id: int = p.get_instance_id()
		if _laser_hit.has(id):
			continue
		var pp: Vector3 = p.global_position
		if Vector2(pp.x - e.x, pp.z - e.z).length() > reach:
			continue
		var b: float = _yaw_to(e, pp)
		var rel: float = angle_difference(_laser_prev, b) * sgn
		if rel < -0.02 or rel > absf(span) + 0.02:
			continue
		var chest: Vector3 = pp + Vector3(0.0, 1.0, 0.0)
		_laser_hit[id] = true
		if _segment_clear(e, chest):
			fire_hitscan(e, chest, LASER_DAMAGE, {"color": C_MAGENTA, "width": 0.3, "dmg_type": &"laser"})
			debug_counts["laser_hits"] = int(debug_counts["laser_hits"]) + 1
		else:
			debug_counts["laser_blocked"] = int(debug_counts["laser_blocked"]) + 1
	_laser_prev = yaw
	if k >= 1.0:
		_laser_end()


func _laser_end() -> void:
	_laser_active = false
	set_ai_state(AIState.CHASE)
	_update_aux()


# ======================================================================================
# Death
# ======================================================================================

func _boss_on_death(was_weakpoint_kill: bool, source: Node) -> void:
	super._boss_on_death(was_weakpoint_kill, source)
	_ring_active = false
	_laser_active = false
	_laser_charging = false
	_airborne = false
	_crashing = false
	use_gravity = true
	if is_inside_tree():
		for p: Node3D in get_target_players():
			if p.has_method(&"clear_status"):
				p.call(&"clear_status", &"low_gravity")
			elif p.has_method(&"apply_status"):
				p.call(&"apply_status", &"low_gravity", {"mult": 1.0, "sec": 0.01, "source": self})
	if _beam != null:
		_beam.visible = false
	for f: Node3D in _flames:
		f.visible = false


# ======================================================================================
# FX (all peers)
# ======================================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"apollo_ring":
			_spawn_ring_fx(a, f)
		&"apollo_spark":
			if not is_inside_tree():
				return
			var burst: GeometryInstance3D = EnemyFX.make_spark_burst(28, Color(1.0, 0.7, 0.3), 11.0)
			if burst != null:
				var host_node: Node = get_tree().current_scene if get_tree().current_scene != null else get_parent()
				if host_node == null:
					burst.queue_free()
					return
				host_node.add_child(burst)
				burst.global_position = a
				var tw0: Tween = burst.create_tween()
				tw0.tween_interval(1.6)
				tw0.tween_callback(burst.queue_free)
		_:
			super._play_fx(kind, a, b, f, s)


func _spawn_ring_fx(at: Vector3, radius: float) -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var ring := MeshInstance3D.new()
	ring.name = "ApolloShockRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 64
	tm.ring_segments = 8
	ring.mesh = tm
	ring.material_override = EnemyFX.neon_material(Color(1.0, 0.6, 0.2, 0.9), 5.0, true)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.top_level = true
	get_parent().add_child(ring)
	ring.global_position = at
	ring.scale = Vector3(0.3, 2.0, 0.3)
	var tw: Tween = ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(radius, 3.0, radius), STOMP_RING_SEC)
	tw.tween_property(ring, "scale", Vector3(radius * 1.08, 0.2, radius * 1.08), 0.2)
	tw.tween_callback(ring.queue_free)


# ======================================================================================
# Visual animation (all peers)
# ======================================================================================

func _boss_visual_tick(delta: float) -> void:
	if visual_root == null or _torso == null:
		return
	# Far LOD: beyond 150 m from the active camera, animate at ~4 Hz (no allocations either way).
	if delta > 0.0 and is_inside_tree():
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(global_position) > FAR_ANIM_DIST_SQ:
			_far_accum += delta
			if _far_accum < 0.25:
				return
			delta = _far_accum
		_far_accum = 0.0
	_anim_t += delta
	var aux: int = net_aux
	var air: bool = (aux & AUX_AIR) != 0
	var crashed: bool = (aux & AUX_CRASHED) != 0
	var speed: float = Vector2(velocity.x, velocity.z).length()
	if _showcase_speed >= 0.0:
		speed = _showcase_speed
	var stride: float = clampf(speed / 3.0, 0.0, 1.0)
	_walk_phase += delta * (1.2 + speed * 1.1)
	var swing: float = sin(_walk_phase) * 0.42 * stride
	var idle: float = 1.0 - stride
	for i in 2:
		var sgn: float = 1.0 if i == 0 else -1.0
		if air:
			_hips[i].rotation.x = lerpf(_hips[i].rotation.x, -0.25 + 0.05 * sin(_anim_t * 3.0 + float(i)), 0.2)
			_knees[i].rotation.x = lerpf(_knees[i].rotation.x, 0.55, 0.2)
		elif crashed:
			_hips[i].rotation.x = lerpf(_hips[i].rotation.x, -0.6, 0.2)
			_knees[i].rotation.x = lerpf(_knees[i].rotation.x, 1.1, 0.2)
		else:
			var lift: float = 0.0
			if (aux & AUX_STOMP) != 0 and i == 1:
				lift = -0.85
			_hips[i].rotation.x = swing * sgn + lift
			_knees[i].rotation.x = maxf(0.0, -sin(_walk_phase + (0.0 if i == 0 else PI)) * 0.6 * stride) + (-lift * 1.1)
		# servo sway on the arms when idle
		var servo: float = 0.06 * idle * sin(_anim_t * 1.3 + float(i) * 1.7)
		_shoulders[i].rotation.x = -swing * sgn * 0.8 + (-0.5 if air else 0.0) + servo
		_shoulders[i].rotation.z = sgn * (0.12 + (0.35 if air else 0.0))
		_elbows[i].rotation.x = -0.35 - (0.25 if (aux & AUX_SALVO) != 0 else 0.0) - servo * 0.8
	# Torso lean / bob / idle servo sway.
	var lean: float = 0.0
	if crashed:
		lean = 0.38
	elif (aux & AUX_STRAFE) != 0:
		lean = 0.3
	elif air:
		lean = 0.12
	_torso.rotation.x = lerpf(_torso.rotation.x, lean, 0.15)
	_torso.rotation.y = 0.0 if crashed else 0.06 * idle * sin(_anim_t * 0.7)
	_torso.rotation.z = 0.0 if crashed else 0.018 * sin(_anim_t * 1.1)
	_torso.position.y = 3.3 + absf(sin(_walk_phase)) * 0.08 * stride + (0.0 if crashed else 0.035 * sin(_anim_t * 1.7))
	if _helmet != null:
		_helmet.rotation.x = 0.3 if crashed else 0.0
		_helmet.rotation.y = 0.0 if crashed else 0.12 * idle * sin(_anim_t * 0.45 + 0.8)
	if _radar != null and not crashed:
		_radar.rotation.y = fmod(_radar.rotation.y + delta * 1.7, TAU)
	# Pods.
	for i in 2:
		if _pods.size() > i and _pods[i] != null:
			_pods[i].visible = (aux & (AUX_POD_L if i == 0 else AUX_POD_R)) == 0
	# Thruster cluster: pilot flames flicker on the ground, full plumes while airborne.
	for fl: Node3D in _flames:
		fl.visible = not crashed
		if fl.visible:
			var base: float = float(fl.get_meta(&"base", 1.0))
			var flick: float = 1.0 + 0.16 * sin(_anim_t * 37.0 + fl.position.x * 5.0) + 0.07 * sin(_anim_t * 91.0 + fl.position.z * 7.0)
			if air:
				# ~2x length + fatter plume while airborne so liftoff reads at 30 m
				fl.scale = Vector3(flick * 1.45, 2.1 + 0.4 * sin(_anim_t * 23.0), flick * 1.45) * base
			else:
				fl.scale = Vector3(flick * 0.6, 0.34 + 0.08 * sin(_anim_t * 29.0 + fl.position.x * 3.0), flick * 0.6) * base
	if _shimmer != null:
		_shimmer.visible = not crashed
		_shimmer.scale = Vector3(1.0, 1.0, 1.0) if air else Vector3(0.7, 0.4, 0.7)
	if _flame_light != null:
		_flame_light.visible = not crashed
		_flame_light.light_energy = (7.0 + 1.5 * sin(_anim_t * 31.0)) if air else (1.4 + 0.5 * sin(_anim_t * 27.0))
	# Laser beam (beam lives under the scaled visual root: convert world length to design units).
	if _beam != null:
		var on: bool = (aux & AUX_LASER) != 0
		_beam.visible = on
		if on:
			var length: float = arena_radius * 2.0
			if is_inside_tree():
				var from: Vector3 = _beam.global_position
				var to: Vector3 = from + (-_beam.global_transform.basis.z).normalized() * length
				var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
				if space != null:
					var q := PhysicsRayQueryParameters3D.create(from, to, PhysicsLayersScript.WORLD_STATIC, [get_rid()])
					var hit: Dictionary = space.intersect_ray(q)
					if not hit.is_empty():
						length = from.distance_to(hit["position"])
			_beam.scale = Vector3(1.0 + 0.15 * sin(_anim_t * 40.0), 1.0, maxf(0.2, length) / VIS_SCALE)
	if _m_emitter != null:
		var charge: bool = ai_state == AIState.TELEGRAPH and net_phase >= 3
		_m_emitter.emission_energy_multiplier = (3.0 + 4.0 * absf(sin(_anim_t * 14.0))) if charge or (aux & AUX_LASER) != 0 else 2.0
	if _m_antenna != null:
		_m_antenna.emission_energy_multiplier = 6.0 if fmod(_anim_t, 1.0) < 0.5 else 0.3
	if crashed and _m_visor != null:
		_m_visor.emission_energy_multiplier = 0.3 + 2.0 * float(fmod(_anim_t, 0.25) < 0.12)
	elif _m_visor != null:
		_m_visor.emission_energy_multiplier = 1.6 if net_phase >= 3 else 0.95
	if _m_hud != null:
		var hc: Color = C_RED if crashed else (C_MAGENTA if net_phase >= 3 else C_CYAN)
		var he: float = 5.0 + 1.5 * sin(_anim_t * 9.0)
		if fmod(_anim_t, 3.7) < 0.07:
			he *= 0.15   # brief HUD glitch
		_m_hud.emission = hc
		_m_hud.albedo_color = hc
		_m_hud.emission_energy_multiplier = he
	if _holo_astro != null:
		_holo_astro.rotation.y += delta * 0.6
	_update_countdown()


func _set_visor(c: Color, energy: float) -> void:
	if _m_visor == null:
		return
	_m_visor.albedo_color = Color(c.r * 0.6, c.g * 0.6, c.b * 0.6)
	_m_visor.emission = c
	_m_visor.emission_energy_multiplier = energy


func _update_countdown() -> void:
	if _countdown == null:
		return
	var txt: String
	var col: Color = C_ORANGE
	if (net_aux & AUX_CRASHED) != 0:
		txt = "ABORT! ABORT!"
		col = C_RED
	elif net_phase >= 3:
		txt = "MOONWALK // OVERDRIVE"
		col = C_MAGENTA
	elif net_phase == 2:
		txt = "LIFTOFF"
		col = C_CYAN
	else:
		txt = "T-MINUS %02d" % int(maxf(0.0, 10.0 - fmod(_boss_time, 11.0)))
	if _countdown.text != txt:
		_countdown.text = txt
		_countdown.modulate = Color(col.r * 2.4, col.g * 2.4, col.b * 2.4, 1.0)
		_countdown.outline_modulate = Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.9)


# ======================================================================================
# Procedural mesh (forward = -Z). Authored in design units (~7.1 m) under a VisualRoot scaled by
# VIS_SCALE (~8.9 m). Rigid parts are merged per animated pivot into ONE multi-surface ArrayMesh
# (one surface per shared material), so the whole mech is ~24 MeshInstances / draw-call groups.
# ======================================================================================

func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	m.scale = scl
	parent.add_child(m)
	return m


static func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


static func _cyl(top: float, bottom: float, h: float, segs: int = 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func _sph(r: float, h: float = -1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 if h <= 0.0 else h
	s.radial_segments = 24
	s.rings = 12
	return s


static func _torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 32
	t.ring_segments = 10
	return t


func _marker(parent: Node3D, n: String, pos: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = n
	m.position = pos
	parent.add_child(m)
	return m


# ---- mesh batching ------------------------------------------------------------------------
# A batch is { Material: [PackedVector3Array verts, PackedVector3Array normals, PackedInt32Array idx] }.

static func _mesh_arrays(mesh: Mesh) -> Array:
	if mesh == null:
		return []
	if mesh is PrimitiveMesh:
		return (mesh as PrimitiveMesh).get_mesh_arrays()
	if mesh.get_surface_count() > 0:
		return mesh.surface_get_arrays(0)
	return []


static func _bput(b: Dictionary, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
	var arr: Array = _mesh_arrays(mesh)
	if arr.size() <= Mesh.ARRAY_INDEX:
		return
	var raw_v: Variant = arr[Mesh.ARRAY_VERTEX]
	if not (raw_v is PackedVector3Array):
		return
	var sv: PackedVector3Array = raw_v
	if sv.is_empty():
		return
	var raw_n: Variant = arr[Mesh.ARRAY_NORMAL]
	var sn: PackedVector3Array = raw_n if raw_n is PackedVector3Array else PackedVector3Array()
	var raw_i: Variant = arr[Mesh.ARRAY_INDEX]
	var si: PackedInt32Array = raw_i if raw_i is PackedInt32Array else PackedInt32Array()
	var basis: Basis = Basis.from_euler(rot) * Basis.from_scale(scl)
	var nb: Basis = basis.inverse().transposed()
	var flip: bool = basis.determinant() < 0.0
	if not b.has(mat):
		b[mat] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	var g: Array = b[mat]
	var dv: PackedVector3Array = g[0]
	var dn: PackedVector3Array = g[1]
	var di: PackedInt32Array = g[2]
	# drop the Array's references so appends below don't copy-on-write
	g[0] = PackedVector3Array()
	g[1] = PackedVector3Array()
	g[2] = PackedInt32Array()
	var base: int = dv.size()
	var has_n: bool = sn.size() == sv.size()
	for k in sv.size():
		dv.append(basis * sv[k] + pos)
		dn.append((nb * sn[k]).normalized() if has_n else Vector3.UP)
	var ni: int = si.size() if not si.is_empty() else sv.size()
	var t: int = 0
	while t + 2 < ni:
		var i0: int = si[t] if not si.is_empty() else t
		var i1: int = si[t + 1] if not si.is_empty() else t + 1
		var i2: int = si[t + 2] if not si.is_empty() else t + 2
		di.append(base + i0)
		if flip:
			di.append(base + i2)
			di.append(base + i1)
		else:
			di.append(base + i1)
			di.append(base + i2)
		t += 3
	g[0] = dv
	g[1] = dn
	g[2] = di


static func _bcommit(b: Dictionary, parent: Node3D, node_name: String, shadows: bool = true) -> MeshInstance3D:
	var am := ArrayMesh.new()
	for key: Variant in b.keys():
		var g: Array = b[key]
		var v: PackedVector3Array = g[0]
		if v.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = g[1]
		arr[Mesh.ARRAY_INDEX] = g[2]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(am.get_surface_count() - 1, key as Material)
	b.clear()
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = am
	if not shadows:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


static func _get_shimmer_mat() -> ShaderMaterial:
	if _shimmer_mat == null:
		var sh := Shader.new()
		sh.code = SHIMMER_SHADER
		_shimmer_mat = ShaderMaterial.new()
		_shimmer_mat.shader = sh
	return _shimmer_mat


## Front surface of the visor ellipsoid (centre (0, 0.02, -0.5), radii 0.84 / 0.655 / 0.52), helmet space.
static func _visor_z(x: float, y: float) -> float:
	var q: float = 1.0 - pow(x / 0.84, 2.0) - pow((y - 0.02) / 0.655, 2.0)
	return -0.5 - 0.52 * sqrt(maxf(0.0, q)) - 0.014


## Flat HUD glyph conformed to the visor curvature.
static func _glyph(b: Dictionary, mat: Material, x: float, y: float, w: float, h: float, roll: float = 0.0) -> void:
	_bput(b, _box(Vector3(w, h, 0.012)), mat, Vector3(x, y, _visor_z(x, y)), Vector3(1.45 * (y - 0.02), -0.86 * x, roll))


func _build_visual() -> Node3D:
	# Shared kit materials (cached across instances); only animated ones are per-instance.
	var white: StandardMaterial3D = Kit.mat_paint(Color(1.0, 0.99, 0.96), 0.26, 0.12, true)  # brighter hull for dusk
	var black: StandardMaterial3D = Kit.mat_paint(Color(0.045, 0.045, 0.055), 0.4, 0.35, true)
	var gold: StandardMaterial3D = Kit.mat_metal(Color(1.0, 0.76, 0.32), 0.2)
	var gun: StandardMaterial3D = Kit.mat_gunmetal()
	var steel: StandardMaterial3D = Kit.mat_steel()
	var groove: StandardMaterial3D = Kit.mat_groove()
	var red: StandardMaterial3D = Kit.mat_paint(Color(0.78, 0.07, 0.05), 0.38, 0.2, true)
	var cyan: StandardMaterial3D = Kit.mat_emissive(C_CYAN, 4.5)
	var amber: StandardMaterial3D = Kit.mat_emissive(C_GOLD, 3.5)
	var orange: StandardMaterial3D = Kit.mat_emissive(C_ORANGE, 5.0)
	var warm: StandardMaterial3D = Kit.mat_emissive(Color(1.0, 0.62, 0.28), 3.2)  # warm cockpit glow
	_m_white = white
	_m_gold = gold
	_m_dark = gun
	_m_grey = steel
	_m_visor = StandardMaterial3D.new()   # per-instance: tinted / pulsed at runtime
	_m_visor.albedo_color = Color(0.9, 0.64, 0.2)
	_m_visor.metallic = 1.0
	_m_visor.roughness = 0.05
	_m_visor.metallic_specular = 1.0
	_m_visor.clearcoat_enabled = true
	_m_visor.clearcoat = 1.0
	_m_visor.clearcoat_roughness = 0.02
	_m_visor.emission_enabled = true
	_m_visor.emission = C_GOLD
	_m_visor.emission_energy_multiplier = 0.95
	_m_emitter = EnemyFX.neon_material(C_MAGENTA, 2.0).duplicate() as StandardMaterial3D
	_m_antenna = EnemyFX.neon_material(C_RED, 6.0).duplicate() as StandardMaterial3D
	_m_hud = Kit.mat_emissive(C_CYAN, 5.0).duplicate() as StandardMaterial3D
	var flame_out: Material = EnemyFX.neon_material(Color(1.0, 0.55, 0.15, 0.9), 10.0, true)
	var flame_in: Material = EnemyFX.neon_material(Color(0.6, 0.85, 1.0, 0.95), 12.0, true)
	var half_pi := PI * 0.5
	var b: Dictionary = {}

	var root := Node3D.new()
	root.name = "VisualRoot"
	root.scale = Vector3.ONE * VIS_SCALE

	# --- pelvis: armoured hip block, gold belt, black roll-pattern flanks, hip actuators
	_bput(b, Kit.bevel_box(Vector3(2.1, 0.75, 1.5), 0.09), white, Vector3(0.0, 3.0, 0.0))
	_bput(b, Kit.bevel_box(Vector3(2.3, 0.22, 1.66), 0.04), gold, Vector3(0.0, 3.32, 0.0))
	_bput(b, Kit.bevel_box(Vector3(0.9, 0.08, 0.05), 0.01), cyan, Vector3(0.0, 3.32, -0.85))
	_bput(b, Kit.bevel_box(Vector3(1.8, 0.5, 0.3), 0.05), gun, Vector3(0.0, 2.78, 0.74))
	for s: float in [-1.0, 1.0]:
		_bput(b, Kit.bevel_box(Vector3(0.08, 0.5, 0.7), 0.02), black, Vector3(s * 1.07, 3.0, 0.35))
		_bput(b, Kit.bevel_cyl(0.4, 0.5, 18, 0.04), gun, Vector3(s * 0.95, 2.78, 0.0), Vector3(0.0, 0.0, half_pi))
		_bput(b, Kit.bevel_cyl(0.24, 0.56, 14, 0.03), gold, Vector3(s * 0.95, 2.78, 0.0), Vector3(0.0, 0.0, half_pi))
		_bput(b, Kit.bevel_box(Vector3(0.05, 0.06, 0.6), 0.01), amber, Vector3(s * 1.12, 3.12, -0.3))
	_bcommit(b, root, "PelvisMesh")

	# --- lunar-module descent stage (laser module) on the pelvis front
	var ez: Vector3 = EMITTER_DESIGN
	var lm := Node3D.new()
	lm.name = "LunarModule"
	root.add_child(lm)
	var lmc := Vector3(0.0, ez.y, -1.1)
	_bput(b, _cyl(0.74, 0.74, 0.8, 8), gold, lmc, Vector3(half_pi, 0.0, PI / 8.0))
	_bput(b, _cyl(0.56, 0.56, 0.86, 8), black, lmc, Vector3(half_pi, 0.0, PI / 8.0))
	_bput(b, _cyl(0.76, 0.76, 0.06, 8), cyan, lmc + Vector3(0.0, 0.0, -0.3), Vector3(half_pi, 0.0, PI / 8.0))
	for k in 4:
		var ang: float = PI * 0.25 + float(k) * half_pi
		var dx: float = cos(ang) * 0.75
		var dy: float = sin(ang) * 0.75
		_bput(b, _cyl(0.05, 0.05, 0.7, 8), steel, Vector3(dx, ez.y + dy, -1.45), Vector3(half_pi + dy * 0.6, 0.0, -dx * 0.6))
		_bput(b, _cyl(0.13, 0.13, 0.05, 12), gold, Vector3(dx * 1.3, ez.y + dy * 1.3, -1.75), Vector3(half_pi, 0.0, 0.0))
	_bput(b, _cyl(0.2, 0.3, 0.5, 16), gun, Vector3(0.0, ez.y, -1.65), Vector3(half_pi, 0.0, 0.0))
	_bput(b, _torus(0.24, 0.31), _m_emitter, Vector3(0.0, ez.y, -1.88), Vector3(half_pi, 0.0, 0.0))
	_bput(b, _sph(0.2), _m_emitter, ez + Vector3(0.0, 0.0, 0.03))
	_bcommit(b, lm, "LunarModuleMesh")
	_beam = EnemyFX.make_beam(C_MAGENTA, 0.35)
	_beam.name = "LaserBeam"
	_beam.position = ez
	_beam.rotation.x = -atan2(1.6, 18.0)
	_beam.visible = false
	root.add_child(_beam)
	_marker(root, "Socket_Muzzle", ez)

	# --- legs (pivot at hips)
	for i in 2:
		var sgn: float = -1.0 if i == 0 else 1.0
		var hip := Node3D.new()
		hip.name = "Hip%s" % ("L" if i == 0 else "R")
		hip.position = Vector3(sgn * 0.72, 2.75, 0.0)
		root.add_child(hip)
		_hips.append(hip)
		_bput(b, Kit.bevel_cyl(0.47, 0.95, 18, 0.05), white, Vector3(0.0, -0.45, 0.0))
		for r in 2:
			_bput(b, _torus(0.44, 0.54), steel, Vector3(0.0, -0.18 - float(r) * 0.5, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.8, 0.72, 0.2), 0.05), white, Vector3(0.0, -0.45, -0.5), Vector3(0.06, 0.0, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.82, 0.14, 0.21), 0.02), black, Vector3(0.0, -0.3, -0.5), Vector3(0.06, 0.0, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.16, 0.7, 0.72), 0.04), white, Vector3(sgn * 0.5, -0.45, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.04, 0.5, 0.05), 0.01), cyan, Vector3(sgn * 0.59, -0.45, -0.22))
		_bput(b, _box(Vector3(0.62, 0.035, 0.03)), cyan, Vector3(0.0, -0.62, -0.61), Vector3(0.06, 0.0, 0.0))
		_bcommit(b, hip, "ThighMesh")
		var knee := Node3D.new()
		knee.name = "Knee"
		knee.position = Vector3(0.0, -0.95, 0.0)
		hip.add_child(knee)
		_knees.append(knee)
		_bput(b, _sph(0.44), gun, Vector3.ZERO)
		_bput(b, Kit.bevel_box(Vector3(0.56, 0.5, 0.24), 0.06), gold, Vector3(0.0, 0.0, -0.42), Vector3(0.2, 0.0, 0.0))
		_bput(b, _cyl(0.44, 0.56, 1.05, 20), white, Vector3(0.0, -0.6, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.74, 0.86, 0.2), 0.05), white, Vector3(0.0, -0.66, -0.52), Vector3(-0.12, 0.0, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.5, 0.05, 0.05), 0.01), cyan, Vector3(0.0, -0.4, -0.64), Vector3(-0.12, 0.0, 0.0))
		_bput(b, _cyl(0.07, 0.07, 0.9, 8), steel, Vector3(0.0, -0.75, 0.52))
		_bput(b, _box(Vector3(0.04, 0.55, 0.03)), amber, Vector3(0.0, -0.8, -0.63), Vector3(-0.12, 0.0, 0.0))
		_bput(b, Kit.bevel_box(Vector3(1.0, 0.62, 1.5), 0.08), white, Vector3(0.0, -1.42, -0.18))
		_bput(b, Kit.bevel_box(Vector3(1.08, 0.2, 1.62), 0.04), black, Vector3(0.0, -1.72, -0.18))
		_bput(b, Kit.bevel_box(Vector3(1.04, 0.14, 1.54), 0.03), gold, Vector3(0.0, -1.2, -0.18))
		_bput(b, Kit.bevel_box(Vector3(0.9, 0.36, 0.3), 0.06), gun, Vector3(0.0, -1.52, -0.98))
		_bput(b, Kit.bevel_box(Vector3(0.5, 0.05, 0.03), 0.01), amber, Vector3(0.0, -1.46, -1.14))
		_bput(b, Kit.bevel_box(Vector3(0.05, 0.3, 0.9), 0.01), cyan, Vector3(sgn * 0.52, -1.42, -0.18))
		_bcommit(b, knee, "ShinMesh")

	# --- torso (pivot at waist)
	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0.0, 3.3, 0.0)
	root.add_child(_torso)
	# segmented abdomen: gunmetal core + overlapping white plates
	_bput(b, Kit.bevel_box(Vector3(2.2, 1.2, 1.5), 0.06), gun, Vector3(0.0, 0.62, 0.0))
	for k in 3:
		_bput(b, Kit.bevel_box(Vector3(2.0 - float(k) * 0.12, 0.32, 0.24), 0.06), white, Vector3(0.0, 0.18 + float(k) * 0.3, -0.76), Vector3(-0.1, 0.0, 0.0))
	for s: float in [-1.0, 1.0]:
		_bput(b, Kit.bevel_box(Vector3(0.24, 1.0, 1.36), 0.05), white, Vector3(s * 1.14, 0.62, 0.0))
	_bput(b, _cyl(1.05, 1.2, 0.3, 24), white, Vector3(0.0, 1.25, 0.0))
	_bput(b, _cyl(1.22, 1.22, 0.07, 24), gold, Vector3(0.0, 1.1, 0.0))
	# chest shell with layered plates
	_bput(b, Kit.bevel_box(Vector3(3.0, 1.35, 2.0), 0.14), white, Vector3(0.0, 1.85, 0.0))
	for s: float in [-1.0, 1.0]:
		_bput(b, Kit.bevel_box(Vector3(1.25, 0.95, 0.22), 0.07), white, Vector3(s * 0.7, 1.95, -1.06), Vector3(0.06, -s * 0.12, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.05, 0.8, 0.05), 0.01), cyan, Vector3(s * 1.34, 1.95, -1.08), Vector3(0.06, -s * 0.12, 0.0))
		# Saturn-V roll-pattern quarters on the chest flanks
		_bput(b, Kit.bevel_box(Vector3(0.05, 0.62, 0.96), 0.01), black, Vector3(s * 1.51, 2.18, -0.5 if s < 0.0 else 0.5))
		_bput(b, Kit.bevel_box(Vector3(0.05, 0.62, 0.96), 0.01), black, Vector3(s * 1.51, 1.5, 0.5 if s < 0.0 else -0.5))
	_bput(b, Kit.bevel_box(Vector3(2.9, 0.08, 0.1), 0.02), gold, Vector3(0.0, 2.5, -1.0))
	_bput(b, Kit.bevel_box(Vector3(2.4, 0.06, 0.05), 0.01), cyan, Vector3(0.0, 1.44, -1.13))
	# dusk-readability accent seams: abdomen plate seams, sternum seam, flank seams, cockpit glow
	for k in 3:
		_bput(b, _box(Vector3(1.7 - float(k) * 0.12, 0.035, 0.03)), cyan, Vector3(0.0, 0.33 + float(k) * 0.3, -0.9), Vector3(-0.1, 0.0, 0.0))
	_bput(b, _box(Vector3(0.05, 0.85, 0.04)), cyan, Vector3(0.0, 1.95, -1.15))
	for s: float in [-1.0, 1.0]:
		_bput(b, _box(Vector3(0.04, 0.9, 0.04)), cyan, Vector3(s * 1.27, 0.62, -0.5))
	_bput(b, _box(Vector3(1.5, 0.9, 0.02)), warm, Vector3(0.0, 1.05, -0.83))
	_bput(b, _box(Vector3(1.5, 0.05, 0.04)), warm, Vector3(0.0, 2.38, -1.12))
	_bput(b, Kit.bevel_box(Vector3(0.95, 0.12, 0.04), 0.01), red, Vector3(0.7, 2.22, -1.19), Vector3(0.06, -0.12, 0.0))
	# chest control box
	_bput(b, Kit.bevel_box(Vector3(1.4, 0.8, 0.35), 0.05), gun, Vector3(0.0, 1.05, -1.0))
	var btn_cols: Array[Color] = [C_RED, C_CYAN, C_GOLD, Color(0.3, 1.0, 0.4), C_MAGENTA, C_CYAN]
	for bi in 6:
		_bput(b, _box(Vector3(0.16, 0.12, 0.06)), Kit.mat_emissive(btn_cols[bi], 3.5),
			Vector3(-0.42 + float(bi % 3) * 0.42, 1.17 - float(bi / 3) * 0.26, -1.19))
	# collar
	_bput(b, _torus(0.85, 1.12), gold, Vector3(0.0, 2.55, 0.0))
	# backpack (life support) with roll-pattern panels, vents, side tanks
	_bput(b, Kit.bevel_box(Vector3(2.2, 2.3, 1.1), 0.12), white, Vector3(0.0, 1.3, 1.45))
	_bput(b, Kit.bevel_box(Vector3(2.26, 0.2, 1.16), 0.03), gold, Vector3(0.0, 2.1, 1.45))
	_bput(b, Kit.bevel_box(Vector3(0.9, 0.85, 0.04), 0.01), black, Vector3(-0.52, 1.5, 2.01))
	_bput(b, Kit.bevel_box(Vector3(0.9, 0.85, 0.04), 0.01), black, Vector3(0.52, 0.62, 2.01))
	for v in 3:
		_bput(b, _box(Vector3(0.7, 0.06, 0.04)), groove, Vector3(0.52, 1.25 + float(v) * 0.17, 2.02))
	_bput(b, Kit.bevel_box(Vector3(1.6, 0.05, 0.04), 0.01), cyan, Vector3(0.0, 1.98, 2.02))
	for s: float in [-1.0, 1.0]:
		_bput(b, Kit.bevel_cyl(0.3, 2.0, 18, 0.06), white, Vector3(s * 1.25, 1.25, 1.55))
		_bput(b, _cyl(0.315, 0.315, 0.16, 18), black, Vector3(s * 1.25, 0.6, 1.55))
		_bput(b, _cyl(0.315, 0.315, 0.16, 18), black, Vector3(s * 1.25, 1.9, 1.55))
		_bput(b, _box(Vector3(0.04, 1.3, 0.05)), cyan, Vector3(s * 1.55, 1.25, 1.55))
		# shoulder pauldrons: layered plates sloping outward
		_bput(b, Kit.bevel_box(Vector3(1.35, 0.85, 1.55), 0.12), white, Vector3(s * 1.78, 2.2, 0.0), Vector3(0.0, 0.0, -s * 0.18))
		_bput(b, Kit.bevel_box(Vector3(1.2, 0.18, 1.35), 0.04), black, Vector3(s * 1.74, 2.66, 0.0), Vector3(0.0, 0.0, -s * 0.18))
		_bput(b, Kit.bevel_box(Vector3(1.2, 0.6, 0.15), 0.05), white, Vector3(s * 1.8, 2.02, -0.82), Vector3(0.0, 0.0, -s * 0.18))
		_bput(b, Kit.bevel_box(Vector3(0.08, 0.5, 1.6), 0.02), gold, Vector3(s * 2.43, 2.02, 0.0), Vector3(0.0, 0.0, -s * 0.18))
		_bput(b, _box(Vector3(0.04, 0.07, 1.3)), cyan, Vector3(s * 2.48, 1.86, 0.0), Vector3(0.0, 0.0, -s * 0.18))
	# thruster cluster: manifold + 3 bells (2 side boosters = weakpoints, 1 big centre bell)
	_bput(b, Kit.bevel_box(Vector3(1.9, 0.25, 1.05), 0.05), gun, Vector3(0.0, 0.2, 1.5))
	var nozzles: Array[Vector3] = [Vector3(-0.6, 0.0, 1.25), Vector3(0.6, 0.0, 1.25), Vector3(0.0, -0.05, 1.86)]
	var nscale: Array[float] = [1.0, 1.0, 1.2]
	for n in 3:
		var nz: Vector3 = nozzles[n]
		var ns: float = nscale[n]
		_bput(b, _cyl(0.26, 0.44, 0.6, 20), gun, nz, Vector3.ZERO, Vector3.ONE * ns)
		_bput(b, _cyl(0.31, 0.31, 0.12, 20), gold, nz + Vector3(0.0, 0.3 * ns, 0.0), Vector3.ZERO, Vector3.ONE * ns)
		_bput(b, _torus(0.4, 0.46), cyan, nz + Vector3(0.0, -0.12 * ns, 0.0), Vector3.ZERO, Vector3.ONE * ns)
		_bput(b, _cyl(0.38, 0.38, 0.03, 20), orange, nz + Vector3(0.0, -0.31 * ns, 0.0), Vector3.ZERO, Vector3.ONE * ns)
		if n < 2:
			_marker(_torso, "Socket_Booster%s" % ("L" if n == 0 else "R"), nz + Vector3(0.0, -0.1, 0.0))
		var flame := Node3D.new()
		flame.name = "Flame%d" % n
		flame.position = nz + Vector3(0.0, -0.35 * ns, 0.0)
		flame.set_meta(&"base", ns)
		_torso.add_child(flame)
		var fb: Dictionary = {}
		_bput(fb, _cyl(0.4, 0.06, 2.8, 12), flame_out, Vector3(0.0, -1.4, 0.0))
		_bput(fb, _cyl(0.2, 0.02, 1.6, 12), flame_in, Vector3(0.0, -0.8, 0.0))
		_bcommit(fb, flame, "FlameMesh", false)
		_flames.append(flame)
	_flame_light = OmniLight3D.new()
	_flame_light.light_color = C_ORANGE
	_flame_light.light_energy = 1.4
	_flame_light.omni_range = 9.0
	_flame_light.position = Vector3(0.0, -1.2, 1.6)
	_torso.add_child(_flame_light)
	_shimmer = Node3D.new()
	_shimmer.name = "HeatShimmer"
	_shimmer.position = Vector3(0.0, -0.45, 1.5)
	_torso.add_child(_shimmer)
	var shm := CylinderMesh.new()
	shm.top_radius = 0.55
	shm.bottom_radius = 1.25
	shm.height = 3.2
	shm.radial_segments = 16
	shm.rings = 1
	shm.cap_top = false
	shm.cap_bottom = false
	var shi: MeshInstance3D = _mi(_shimmer, shm, _get_shimmer_mat(), Vector3(0.0, -1.6, 0.0))
	shi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bcommit(b, _torso, "TorsoMesh")
	Kit.decal_text(_torso, "BOILER-1", Vector3(-0.7, 2.18, -1.185), Vector3(3.4, 186.9, 0.0), 72, Color(0.08, 0.08, 0.1))

	# --- rotating radar dish on the backpack
	_radar = Node3D.new()
	_radar.name = "RadarDish"
	_radar.position = Vector3(-0.72, 2.45, 1.7)
	_torso.add_child(_radar)
	_bput(b, _cyl(0.05, 0.07, 0.7, 8), steel, Vector3(0.0, 0.35, 0.0))
	_bput(b, _sph(0.11), gun, Vector3(0.0, 0.72, 0.0))
	var dish_rot := Vector3(0.6, 0.0, 0.0)
	var axis: Vector3 = Basis.from_euler(dish_rot) * Vector3.UP
	_bput(b, _cyl(0.58, 0.08, 0.2, 24), white, Vector3(0.0, 0.76, 0.0) + axis * 0.08, dish_rot)
	_bput(b, _torus(0.54, 0.6), gold, Vector3(0.0, 0.76, 0.0) + axis * 0.18, dish_rot)
	_bput(b, _cyl(0.02, 0.02, 0.5, 6), gold, Vector3(0.0, 0.76, 0.0) + axis * 0.4, dish_rot)
	_bput(b, _sph(0.06), _m_antenna, Vector3(0.0, 0.76, 0.0) + axis * 0.66)
	_bcommit(b, _radar, "RadarMesh")

	# --- helmet: white shell, gold-mirror visor with emissive HUD glyphs, crest, ear pods
	_helmet = Node3D.new()
	_helmet.name = "Helmet"
	_helmet.position = Vector3(0.0, 2.85, 0.0)
	_torso.add_child(_helmet)
	_bput(b, _sph(1.0), white, Vector3.ZERO)
	_bput(b, _sph(0.84), _m_visor, Vector3(0.0, 0.02, -0.5), Vector3.ZERO, Vector3(1.0, 0.78, 0.62))
	_bput(b, _torus(0.8, 0.94), gold, Vector3(0.0, 0.02, -0.52), Vector3(half_pi, 0.0, 0.0), Vector3(1.0, 1.0, 0.8))
	_bput(b, Kit.bevel_box(Vector3(0.26, 0.26, 1.4), 0.06), white, Vector3(0.0, 0.94, 0.15))
	_bput(b, _box(Vector3(0.05, 0.03, 1.2)), cyan, Vector3(0.0, 1.08, 0.15))
	_bput(b, Kit.bevel_box(Vector3(0.7, 0.25, 0.3), 0.05), gun, Vector3(0.0, -0.72, -0.5))
	for v in 3:
		_bput(b, _box(Vector3(0.5, 0.03, 0.02)), groove, Vector3(0.0, -0.66 - float(v) * 0.06, -0.66))
	for s: float in [-1.0, 1.0]:
		_bput(b, _cyl(0.32, 0.32, 0.2, 20), gold, Vector3(s * 0.98, 0.0, 0.0), Vector3(0.0, 0.0, half_pi))
		_bput(b, _cyl(0.15, 0.15, 0.22, 16), cyan, Vector3(s * 1.07, 0.0, 0.0), Vector3(0.0, 0.0, half_pi))
		_bput(b, _box(Vector3(0.12, 0.05, 0.05)), amber, Vector3(s * 0.66, 0.5, -0.6), Vector3(0.0, -s * 0.6, 0.0))
	_bput(b, _cyl(0.03, 0.04, 1.1, 8), steel, Vector3(0.55, 1.0, 0.25), Vector3(0.0, 0.0, -0.2))
	_bput(b, _sph(0.1), _m_antenna, Vector3(0.66, 1.55, 0.25))
	# HUD glyphs: reticle, crosshair ticks, corner brackets, altimeter ladder, bar graph, horizon
	_bput(b, _torus(0.1, 0.12), _m_hud, Vector3(0.0, 0.05, _visor_z(0.0, 0.05)), Vector3(half_pi, 0.0, 0.0), Vector3(1.0, 0.3, 1.0))
	_glyph(b, _m_hud, -0.18, 0.05, 0.09, 0.014)
	_glyph(b, _m_hud, 0.18, 0.05, 0.09, 0.014)
	_glyph(b, _m_hud, 0.0, 0.23, 0.014, 0.08)
	_glyph(b, _m_hud, 0.0, -0.13, 0.014, 0.08)
	for cx: float in [-1.0, 1.0]:
		for cy: float in [-1.0, 1.0]:
			_glyph(b, _m_hud, cx * 0.36, 0.05 + cy * 0.24, 0.12, 0.014)
			_glyph(b, _m_hud, cx * 0.41, 0.05 + cy * 0.2, 0.014, 0.09)
	for l in 5:
		_glyph(b, _m_hud, -0.55, -0.12 + float(l) * 0.08, 0.06 if l % 2 == 0 else 0.035, 0.01)
	var bars: Array[float] = [0.1, 0.16, 0.07, 0.12]
	for l in 4:
		_glyph(b, _m_hud, 0.5 + bars[l] * 0.5 - 0.05, -0.08 + float(l) * 0.07, bars[l], 0.022)
	_glyph(b, _m_hud, -0.2, -0.22, 0.2, 0.008, 0.05)
	_glyph(b, _m_hud, 0.2, -0.22, 0.2, 0.008, 0.05)
	_bcommit(b, _helmet, "HelmetMesh")
	_marker(_helmet, "Socket_Eye", Vector3(0.0, 0.0, -0.9))

	# --- arms + shoulder-mounted rocket pods
	for i in 2:
		var sgn: float = -1.0 if i == 0 else 1.0
		var sh := Node3D.new()
		sh.name = "Shoulder%s" % ("L" if i == 0 else "R")
		sh.position = Vector3(sgn * 1.85, 1.9, 0.0)
		_torso.add_child(sh)
		_shoulders.append(sh)
		_bput(b, _sph(0.42), gun, Vector3.ZERO)
		_bput(b, Kit.bevel_cyl(0.36, 0.95, 18, 0.04), white, Vector3(0.0, -0.6, 0.0))
		_bput(b, _torus(0.35, 0.44), red, Vector3(0.0, -0.32, 0.0))
		_bput(b, _torus(0.35, 0.43), steel, Vector3(0.0, -0.95, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.18, 0.7, 0.6), 0.04), white, Vector3(sgn * 0.38, -0.62, 0.0))
		_bput(b, _box(Vector3(0.03, 0.5, 0.05)), amber, Vector3(sgn * 0.48, -0.62, -0.2))
		_bput(b, _torus(0.35, 0.39), cyan, Vector3(0.0, -0.78, 0.0))
		_bcommit(b, sh, "UpperArmMesh")
		var el := Node3D.new()
		el.name = "Elbow"
		el.position = Vector3(0.0, -1.15, 0.0)
		sh.add_child(el)
		_elbows.append(el)
		_bput(b, _sph(0.38), gun, Vector3.ZERO)
		_bput(b, _cyl(0.38, 0.32, 0.9, 20), white, Vector3(0.0, -0.5, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.2, 0.72, 0.62), 0.05), white, Vector3(sgn * 0.34, -0.5, 0.0))
		_bput(b, _box(Vector3(0.04, 0.55, 0.06)), cyan, Vector3(sgn * 0.45, -0.5, -0.16))
		_bput(b, _torus(0.33, 0.375), cyan, Vector3(0.0, -0.72, 0.0))
		_bput(b, _cyl(0.42, 0.42, 0.18, 20), gold, Vector3(0.0, -0.95, 0.0))
		_bput(b, _sph(0.44), gold, Vector3(0.0, -1.25, 0.0), Vector3.ZERO, Vector3(1.0, 1.1, 0.85))
		_bput(b, Kit.bevel_box(Vector3(0.62, 0.22, 0.3), 0.05), gun, Vector3(0.0, -1.32, -0.33))
		_bcommit(b, el, "ForearmMesh")
		# Rocket pod on a rail above the pauldron.
		var pod := Node3D.new()
		pod.name = "Pod%s" % ("L" if i == 0 else "R")
		pod.position = Vector3(sgn * 2.0, 3.15, 0.1)
		_torso.add_child(pod)
		_pods.append(pod)
		_bput(b, Kit.bevel_box(Vector3(0.42, 0.6, 0.62), 0.05), gun, Vector3(-sgn * 0.48, -0.55, 0.1))
		_bput(b, Kit.bevel_box(Vector3(1.15, 1.0, 1.6), 0.09), white, Vector3.ZERO)
		_bput(b, Kit.bevel_box(Vector3(0.04, 0.48, 0.78), 0.01), black, Vector3(sgn * 0.585, 0.24, -0.38))
		_bput(b, Kit.bevel_box(Vector3(0.04, 0.48, 0.78), 0.01), black, Vector3(sgn * 0.585, -0.24, 0.38))
		_bput(b, Kit.bevel_box(Vector3(1.22, 0.12, 1.66), 0.03), gold, Vector3(0.0, 0.47, 0.0))
		_bput(b, Kit.bevel_box(Vector3(1.2, 0.12, 1.64), 0.03), gun, Vector3(0.0, -0.47, 0.0))
		_bput(b, Kit.bevel_box(Vector3(1.05, 0.8, 0.08), 0.02), gun, Vector3(0.0, 0.0, -0.79))
		_bput(b, _box(Vector3(0.04, 0.06, 1.3)), cyan, Vector3(sgn * 0.6, 0.0, 0.0))
		for fy: float in [-0.43, 0.43]:
			_bput(b, _box(Vector3(1.08, 0.04, 0.03)), cyan, Vector3(0.0, fy, -0.84))
		_bput(b, Kit.bevel_box(Vector3(0.06, 0.36, 0.5), 0.02), white, Vector3(-sgn * 0.3, 0.64, 0.5))
		for t in 6:
			var tx: float = -0.3 + float(t % 3) * 0.3
			var ty: float = 0.15 - float(t / 3) * 0.32
			_bput(b, _cyl(0.13, 0.13, 0.25, 12), gun, Vector3(tx, ty, -0.86), Vector3(half_pi, 0.0, 0.0))
			_bput(b, _cyl(0.0, 0.085, 0.16, 10), white, Vector3(tx, ty, -0.98), Vector3(-half_pi, 0.0, 0.0))
			_bput(b, _torus(0.11, 0.14), orange, Vector3(tx, ty, -0.99), Vector3(half_pi, 0.0, 0.0))
		_bcommit(b, pod, "PodMesh")
		Kit.decal(pod, "hazard", Vector2(1.4, 0.16), Vector3(sgn * 0.586, -0.38, 0.0), Vector3(0.0, sgn * 90.0, 0.0))
		_marker(pod, "Socket_Pod%s" % ("L" if i == 0 else "R"), Vector3(0.0, 0.0, -0.45))
	return root


# ======================================================================================
# Arena dressing: launch gantry + T-MINUS holo + Armstrong plinth (local on every peer)
# ======================================================================================

func _beam_between(parent: Node3D, a: Vector3, b: Vector3, t: float, mat: Material) -> void:
	var d: Vector3 = b - a
	var l: float = d.length()
	if l < 0.01:
		return
	var up: Vector3 = Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var m := MeshInstance3D.new()
	m.mesh = _box(Vector3(t, t, l))
	m.material_override = mat
	parent.add_child(m)
	m.transform = Transform3D(Basis.looking_at(d, up), (a + b) * 0.5)


# ---- holo barrier restyle ----

func _build_arena() -> void:
	super._build_arena()
	_restyle_holo()


static func _holo_material(c: Color) -> ShaderMaterial:
	var key: String = c.to_html()
	if _holo_mats.has(key):
		return _holo_mats[key]
	var sh := Shader.new()
	sh.code = HOLO_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter(&"tint", Color(c.r, c.g, c.b, 1.0))
	_holo_mats[key] = m
	return m


func _restyle_holo() -> void:
	if _holo_root == null or not is_instance_valid(_holo_root):
		return
	var mat: ShaderMaterial = _holo_material(arena_accent_color)
	for w: Node in _holo_root.get_children():
		var bar_i: int = 0
		for c: Node in w.get_children():
			var m: MeshInstance3D = c as MeshInstance3D
			if m == null:
				continue
			if m.mesh is QuadMesh:
				m.material_override = mat
			else:
				# keep the floor and top rails, drop the mid-height rail that cut across the view
				if bar_i == 1:
					m.visible = false
				bar_i += 1


func _build_arena_dressing(root: Node3D) -> void:
	super._build_arena_dressing(root)
	var r: float = arena_radius
	var steel: StandardMaterial3D = EnemyFX.hull_material(Color(0.16, 0.17, 0.2), 0.8, 0.4)
	var rust: StandardMaterial3D = EnemyFX.hull_material(Color(0.55, 0.18, 0.08), 0.5, 0.6)
	var neon_c: StandardMaterial3D = EnemyFX.neon_material(C_CYAN, 4.0)
	var neon_r: StandardMaterial3D = EnemyFX.neon_material(C_RED, 6.0)

	# --- launch gantry
	var ga: float = deg_to_rad(210.0)
	var gp := Vector3(cos(ga), 0.0, sin(ga)) * (r - 5.0)
	var inward: Vector3 = -Vector3(cos(ga), 0.0, sin(ga))
	var gantry := Node3D.new()
	gantry.name = "LaunchGantry"
	gantry.position = gp
	gantry.rotation.y = atan2(inward.x, inward.z)   # local +Z faces the arena center
	root.add_child(gantry)
	var h: float = 22.0
	var w: float = 1.6
	var base := MeshInstance3D.new()
	base.mesh = _box(Vector3(6.5, 0.4, 6.5))
	base.material_override = EnemyFX.make_warning_stripes_material()
	base.position = Vector3(0.0, 0.2, 0.0)
	gantry.add_child(base)
	var corners: Array[Vector3] = [Vector3(-w, 0, -w), Vector3(w, 0, -w), Vector3(w, 0, w), Vector3(-w, 0, w)]
	for c: Vector3 in corners:
		_beam_between(gantry, c + Vector3(0, 0.4, 0), c + Vector3(0, h, 0), 0.3, rust)
	var level: float = 3.0
	while level <= h + 0.01:
		for k in 4:
			var c0: Vector3 = corners[k] + Vector3(0, level, 0)
			var c1: Vector3 = corners[(k + 1) % 4] + Vector3(0, level, 0)
			_beam_between(gantry, c0, c1, 0.18, steel)
			_beam_between(gantry, c0 - Vector3(0, 3.0, 0), c1, 0.1, steel)
		level += 3.0
	for k in [2, 3]:
		var cc: Vector3 = corners[k] + Vector3(0, 0, 0.2)
		var strip := MeshInstance3D.new()
		strip.mesh = _box(Vector3(0.1, h - 1.0, 0.1))
		strip.material_override = neon_c
		strip.position = cc + Vector3(0, h * 0.5, 0)
		gantry.add_child(strip)
	# swing arm reaching toward the arena at 14 m
	_beam_between(gantry, Vector3(-0.6, 14.0, w), Vector3(-0.6, 14.0, w + 6.0), 0.5, _m_gold if _m_gold != null else steel)
	_beam_between(gantry, Vector3(0.6, 14.0, w), Vector3(0.6, 14.0, w + 6.0), 0.5, _m_gold if _m_gold != null else steel)
	_beam_between(gantry, Vector3(0.0, 15.2, w), Vector3(0.0, 14.2, w + 6.0), 0.12, steel)
	var arm_strip := MeshInstance3D.new()
	arm_strip.mesh = _box(Vector3(1.4, 0.06, 6.0))
	arm_strip.material_override = neon_c
	arm_strip.position = Vector3(0.0, 14.28, w + 3.0)
	gantry.add_child(arm_strip)
	# red beacons
	for c: Vector3 in corners:
		var bc := MeshInstance3D.new()
		bc.mesh = _sph(0.28)
		bc.material_override = neon_r
		bc.position = c + Vector3(0, h + 0.3, 0)
		gantry.add_child(bc)
	var beacon_light := OmniLight3D.new()
	beacon_light.light_color = C_RED
	beacon_light.light_energy = 2.5
	beacon_light.omni_range = 14.0
	beacon_light.position = Vector3(0, h + 1.0, 0)
	gantry.add_child(beacon_light)
	# holo countdown
	var panel: Node3D = EnemyFX.make_holo_panel(Vector2(10.0, 3.2), C_ORANGE)
	panel.position = Vector3(0.0, 18.0, w + 2.6)   # hung forward of the truss so struts don't eat the text
	gantry.add_child(panel)
	_countdown = EnemyFX.make_neon_sign("T-MINUS 10", C_ORANGE, 2.2, true)
	_countdown.name = "TMinusCountdown"
	_countdown.position = Vector3(0.0, 18.0, w + 3.0)
	gantry.add_child(_countdown)
	var pad_sign: Label3D = EnemyFX.make_neon_sign("PAD 1869 // BOILER-1", C_CYAN, 0.7, false)
	pad_sign.position = Vector3(0.0, 1.4, w + 0.2)
	gantry.add_child(pad_sign)

	# --- Armstrong plinth (laser cover)
	var statue_local: Vector3 = STATUE_POS - (arena_center if arena_center.is_finite() else global_position)
	var statue_in: bool = Vector2(statue_local.x, statue_local.z).length() < r - 2.0
	plinth_is_stand_in = not statue_in
	var pa: float = deg_to_rad(30.0)
	var pp: Vector3 = Vector3(statue_local.x, 0.0, statue_local.z) if statue_in else Vector3(cos(pa), 0.0, sin(pa)) * (r * 0.38)
	var to_c: Vector3 = -Vector3(pp.x, 0.0, pp.z)
	var plinth := StaticBody3D.new()
	plinth.name = "ArmstrongPlinthCover" if statue_in else "ArmstrongPlinthStandIn"
	plinth.collision_layer = PhysicsLayersScript.WORLD_STATIC
	plinth.collision_mask = 0
	plinth.position = pp
	plinth.rotation.y = atan2(to_c.x, to_c.z) if to_c.length() > 0.1 else 0.0
	root.add_child(plinth)
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(4.4, 3.4, 3.0)
	pcs.shape = pbox
	pcs.position = Vector3(0.0, 1.7, 0.0)
	plinth.add_child(pcs)
	_plinth_pos = root.global_transform * pp if root.is_inside_tree() else (arena_center if arena_center.is_finite() else global_position) + pp
	if not statue_in:
		var stone: StandardMaterial3D = EnemyFX.hull_material(Color(0.78, 0.76, 0.72), 0.0, 0.85)
		_mi(plinth, _box(Vector3(4.4, 3.0, 3.0)), stone, Vector3(0.0, 1.5, 0.0))
		_mi(plinth, _box(Vector3(4.8, 0.4, 3.4)), stone, Vector3(0.0, 3.2, 0.0))
		_mi(plinth, _box(Vector3(4.8, 0.3, 3.4)), stone, Vector3(0.0, 0.15, 0.0))
		_mi(plinth, _box(Vector3(4.9, 0.08, 3.5)), neon_c, Vector3(0.0, 0.34, 0.0))
		_mi(plinth, _box(Vector3(2.6, 0.7, 0.05)), EnemyFX.hull_material(C_GOLD, 0.95, 0.25), Vector3(0.0, 1.9, 1.52))
		var plaque := Label3D.new()
		plaque.text = "ONE SMALL STEP"
		plaque.font_size = 64
		plaque.outline_size = 8
		plaque.pixel_size = 0.0045
		plaque.modulate = Color(0.12, 0.08, 0.02)
		plaque.outline_modulate = Color(1.0, 0.85, 0.4, 0.6)
		plaque.position = Vector3(0.0, 1.9, 1.56)
		plinth.add_child(plaque)
		# holo astronaut on top
		_holo_astro = Node3D.new()
		_holo_astro.name = "HoloAstronaut"
		_holo_astro.position = Vector3(0.0, 3.4, 0.0)
		plinth.add_child(_holo_astro)
		var holo: StandardMaterial3D = EnemyFX.neon_material(Color(0.3, 0.9, 1.0, 0.45), 2.5, true)
		_mi(_holo_astro, _cyl(0.35, 0.4, 1.1), holo, Vector3(0.0, 1.05, 0.0))
		_mi(_holo_astro, _sph(0.36), holo, Vector3(0.0, 1.9, 0.0))
		_mi(_holo_astro, _box(Vector3(0.6, 0.7, 0.3)), holo, Vector3(0.0, 1.15, 0.35))
		for s in [-1.0, 1.0]:
			_mi(_holo_astro, _cyl(0.13, 0.15, 0.6), holo, Vector3(s * 0.2, 0.3, 0.0))
		_mi(_holo_astro, _cyl(0.03, 0.03, 2.4, 6), holo, Vector3(0.75, 1.2, 0.0))
		_mi(_holo_astro, _box(Vector3(0.8, 0.5, 0.02)), EnemyFX.neon_material(Color(1.0, 0.75, 0.25, 0.55), 2.5, true), Vector3(1.15, 2.15, 0.0))
	_update_countdown()


# ======================================================================================
# Debug / capture
# ======================================================================================

## Host: player-count / elite scaling also scales pod HP (keeps ratio) and the booster-crash threshold.
func apply_hp_multiplier(mult: float) -> void:
	super.apply_hp_multiplier(mult)
	if not is_finite(mult) or mult <= 0.0:
		return
	pod_max_hp *= mult
	booster_crash_dmg *= mult
	for i in pod_hp.size():
		pod_hp[i] *= mult


func debug_showcase() -> void:
	super.debug_showcase()
	var cam_yaw: float = deg_to_rad(35.0)
	rotation.y = cam_yaw + PI - deg_to_rad(18.0)   # face the capture camera at 3/4
	var g: Vector3 = Vector3(global_position.x, _ground_y() + 0.06, global_position.z)
	var fwd: Vector3 = _yaw_dir(rotation.y)
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	match maxi(1, net_phase):
		1:
			_showcase_speed = 3.0
			_walk_phase = 0.9
			_salvo_window = 1.0
			telegraph_circle(g, STOMP_RADIUS, 30.0, C_ORANGE)
			for k in 3:
				telegraph_circle(g + fwd * (12.0 + float(k) * 2.5) + right * (float(k) - 1.0) * 4.0, 3.2, 30.0, C_ORANGE)
		2:
			_airborne = true
			global_position.y = _ground_y() + 6.5
			_strafe_stage = 3
			telegraph_line(g + fwd * 2.0, g + fwd * 30.0, 30.0, C_RED, 0.6)
			telegraph_line(g + fwd * 2.0 + right * 2.6, g + fwd * 30.0 + right * 2.6, 30.0, C_ORANGE, 0.15)
			telegraph_line(g + fwd * 2.0 - right * 2.6, g + fwd * 30.0 - right * 2.6, 30.0, C_ORANGE, 0.15)
		_:
			_laser_active = true
			var e: Vector3 = get_emitter_position()
			var eg := Vector3(e.x, _ground_y() + 0.1, e.z)
			for i in 5:
				var yaw: float = rotation.y + deg_to_rad(-80.0 + 40.0 * float(i))
				telegraph_line(eg, eg + _yaw_dir(yaw) * 30.0, 30.0, C_MAGENTA, 0.5 if (i == 0 or i == 4) else 0.15)
	_update_aux()
	_boss_visual_tick(0.016)
	# settle the lerped poses
	for _i in 12:
		_boss_visual_tick(0.0)
