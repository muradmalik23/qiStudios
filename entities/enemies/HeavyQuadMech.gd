extends "res://entities/enemies/EnemyBase.gd"
## Boiler-Hound (registry id &"boiler_hound") — GDD §3 elite quadruped predator.
## 240 HP / 60 shield, 12.5 m/s. Telegraphed 16 m pounce (crouch + boiler glow) for 40 dmg that PINS the
## victim for 2 s (player.apply_pin, guarded). Teammate damage to the hound breaks the pin early. Sidesteps
## uncharged (low-damage) hits on a cooldown. Weakpoint: glowing rear battery spine, 2.2x.
## Network: host runs the FSM in _ai_tick; hound sub-state + pin/dodge bits ride net_aux so clients
## animate the crouch/glow/legs in _client_visual_tick (ENEMY_NET_CONTRACT §1).

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")
const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

enum HoundState {
	STALK,
	POUNCE_WINDUP,
	POUNCE_AIRBORNE,
	POUNCE_RECOVERY,
	MELEE_SLASH,
	PIN,
}

const REAR_WEAKPOINT_RADIUS: float = 0.36
const REAR_WEAKPOINT_MULTIPLIER: float = 2.2

const FALLBACK_SOCKET_WEAKPOINT: Vector3 = Vector3(0.0, 1.04, 0.30)
const FALLBACK_SOCKET_MUZZLE: Vector3 = Vector3(0.0, 0.78, -0.80)
const FALLBACK_SOCKET_EYE: Vector3 = Vector3(0.0, 0.88, -0.72)

const POUNCE_MIN_RANGE_M: float = 4.5
const POUNCE_MAX_RANGE_M: float = 16.0
const POUNCE_WINDUP_SEC: float = 0.6
const POUNCE_TRACK_CUTOFF_SEC: float = 0.4
const POUNCE_RECOVERY_SEC: float = 0.55
const POUNCE_COOLDOWN_SEC: float = 3.2
const POUNCE_MIN_AIRBORNE_SEC: float = 0.10
const POUNCE_MAX_AIRBORNE_SEC: float = 1.65
const POUNCE_WALL_EXIT_MIN_SEC: float = 0.12
const POUNCE_BODY_SLAM_MIN_SEC: float = 0.08
const POUNCE_DIRECT_SLAM_RADIUS_M: float = 2.2
const POUNCE_IMPACT_RADIUS_M: float = 3.4
const POUNCE_IMPACT_DAMAGE: float = 40.0
const PIN_DURATION_SEC: float = 2.0
## After any pin ends a player can't be re-pinned (by ANY hound) for this long. Stored on the player as
## meta PIN_IMMUNE_META = absolute engine time (sec) so it holds across hounds.
const PIN_IMMUNITY_SEC: float = 3.0
const PIN_IMMUNE_META: StringName = &"hound_pin_immune_until"

const MELEE_RANGE_M: float = 3.2
const MELEE_HIT_RADIUS_M: float = 3.2
## Telegraphed bite: jaw drops open + boiler flares for the whole windup, then the snap.
const MELEE_WINDUP_SEC: float = 0.45
const MELEE_TOTAL_SEC: float = 0.7
const MELEE_DAMAGE: float = 28.0
const MELEE_COOLDOWN_SEC: float = 1.2

const DODGE_MAX_UNCHARGED_DMG: float = 25.0
const DODGE_CHANCE: float = 0.45
const DODGE_DURATION_SEC: float = 0.26
const DODGE_COOLDOWN_SEC: float = 3.0
const DODGE_SPEED_MULT: float = 1.4
const STRAFE_FLIP_INTERVAL_SEC: float = 2.2
const DEFAULT_FLOOR_SNAP_M: float = 0.25

const AUX_STATE_MASK: int = 0x0F
const AUX_PIN_BIT: int = 1 << 4
const AUX_DODGE_BIT: int = 1 << 5

const COLOR_BATTERY: Color = Color(0.25, 0.95, 1.0)
const COLOR_BOILER: Color = Color(1.0, 0.42, 0.08)
const COLOR_EYE: Color = Color(1.0, 0.12, 0.08)
const COLOR_MAW: Color = Color(1.0, 0.3, 0.05)

static var _pin_missing_logged: bool = false

@export var pounce_impact_damage: float = POUNCE_IMPACT_DAMAGE
@export var melee_damage: float = MELEE_DAMAGE
## Chance to sidestep an uncharged hit (tests may set 1.0 for determinism).
@export var dodge_chance: float = DODGE_CHANCE

# Public read-only telemetry (tests / mission scripting)
var pounces_launched_count: int = 0
var pounce_impacts_count: int = 0
var melee_hits_count: int = 0
var dodges_triggered_count: int = 0
var pins_applied_count: int = 0
var pins_broken_count: int = 0
var last_pounce_origin: Vector3 = Vector3.ZERO
var last_pounce_target: Vector3 = Vector3.ZERO
var last_pounce_velocity: Vector3 = Vector3.ZERO

# Host FSM
var _hstate: int = HoundState.STALK
var _state_timer: float = 0.0
var _airborne_elapsed_sec: float = 0.0
var _pounce_expected_flight_sec: float = 0.82
var _pounce_target_pos: Vector3 = Vector3.ZERO
var _pounce_impact_delivered: bool = false
var _pounce_cooldown: float = 0.3
var _melee_hit_delivered: bool = false
var _melee_cooldown: float = 0.0
var _melee_swing_side: float = 1.0
var _dodge_timer: float = 0.0
var _dodge_cooldown: float = 0.0
var _dodge_dir_sign: float = 1.0
var _strafe_sign: float = 1.0
var _strafe_flip_timer: float = STRAFE_FLIP_INTERVAL_SEC
var _default_floor_snap_length: float = DEFAULT_FLOOR_SNAP_M
var _pinned_player: Node3D = null
var _pin_applied: bool = false
var _pin_timer: float = 0.0

# Visual (host + clients)
var _rear_weakpoint_area: Area3D = null
var _leg_fl: Node3D = null
var _leg_fr: Node3D = null
var _leg_rl: Node3D = null
var _leg_rr: Node3D = null
var _base_visual_pos: Vector3 = Vector3.ZERO
var _kit_anim_ok: bool = true
var _kit_anim_t: float = 0.0
var _base_visual_rot: Vector3 = Vector3.ZERO
var _base_leg_rot_x: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _gait_phase: float = 0.0
var _emp_twitch_phase: float = 0.0
var _vis_state: int = -1
var _vis_t: float = 0.0
var _glow_t: float = 0.0
var _battery_mat: StandardMaterial3D = null
var _boiler_mat: StandardMaterial3D = null
var _eye_mat: StandardMaterial3D = null
var _boiler_nodes: Array[Node3D] = []
var _jaw_pivot: Node3D = null
var _maw_mat: StandardMaterial3D = null
var _maw_node: MeshInstance3D = null
var pins_blocked_by_immunity_count: int = 0


func _init() -> void:
	enemy_type = &"boiler_hound"
	enemy_display_name = "Boiler-Hound"
	max_hp = 240.0
	hp = 240.0
	max_shield = 60.0
	shield = 60.0
	move_speed = 12.5
	preferred_range = 10.0
	detection_range = 48.0
	default_weakpoint_multiplier = REAR_WEAKPOINT_MULTIPLIER
	bounty_credits = 35
	taunt_pool = &"robot_hound"
	taunt_cooldown_sec = 14.0


func _ready() -> void:
	_default_floor_snap_length = floor_snap_length if (is_finite(floor_snap_length) and floor_snap_length > 0.0) else DEFAULT_FLOOR_SNAP_M
	super._ready()


func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)  # client interpolation + _client_visual_tick
		return
	super._physics_process(delta)
	if is_dead or is_queued_for_deletion() or not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if _pinned_player != null:
		_tick_pin_host(dt)
	_publish_aux()
	var vdt: float = eb_visual_step(dt)  # CPU: cosmetic step throttled by AI LOD (30 Hz mid / 10 Hz far)
	if vdt > 0.0:
		_animate(vdt)


func _client_visual_tick(delta: float) -> void:
	_animate(delta)


func knockback_scale() -> float:
	return 0.6


func _death_scrap_color() -> Color:
	return COLOR_BOILER


# ==============================================================================
# Visual, sockets & 2.2x rear battery weakpoint
# ==============================================================================

func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_boiler_hound()


func _setup_archetype_visual_and_weakpoints() -> void:
	# No super call: avoids a duplicate default weakpoint.
	var socket_parent: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self
	if get_socket(&"Socket_Weakpoint") == null:
		var fallback_wp := Marker3D.new()
		fallback_wp.name = "Socket_Weakpoint"
		fallback_wp.position = FALLBACK_SOCKET_WEAKPOINT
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
			&"Socket_Weakpoint", REAR_WEAKPOINT_RADIUS, REAR_WEAKPOINT_MULTIPLIER, "Weakpoint_RearBattery"
		)
	_cache_visual_rig()
	_build_glow_parts()


func _cache_visual_rig() -> void:
	_leg_fl = null
	_leg_fr = null
	_leg_rl = null
	_leg_rr = null
	_base_leg_rot_x = [0.0, 0.0, 0.0, 0.0]
	if visual_root == null or not is_instance_valid(visual_root):
		return
	_base_visual_pos = sanitize_vec3(visual_root.position)
	_base_visual_rot = sanitize_vec3(visual_root.rotation)
	var names: Array[String] = ["Leg_FL", "Leg_FR", "Leg_RL", "Leg_RR"]
	var found: Array[Node3D] = []
	for i: int in names.size():
		var n: Node = visual_root.find_child(names[i], true, false)
		var leg: Node3D = n as Node3D if n is Node3D else null
		found.append(leg)
		if leg != null:
			_base_leg_rot_x[i] = leg.rotation.x if is_finite(leg.rotation.x) else 0.0
	_leg_fl = found[0]
	_leg_fr = found[1]
	_leg_rl = found[2]
	_leg_rr = found[3]


## Emissive battery cell (weakpoint), boiler vents along the flanks (pounce glow) and a red sensor eye.
func _build_glow_parts() -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	if visual_root.get_node_or_null("HoundGlow") != null:
		return
	var glow_root := Node3D.new()
	glow_root.name = "HoundGlow"
	visual_root.add_child(glow_root)

	_battery_mat = EnemyFXScript.neon_material(COLOR_BATTERY, 4.0)
	_boiler_mat = EnemyFXScript.neon_material(COLOR_BOILER, 1.6)
	_eye_mat = EnemyFXScript.neon_material(COLOR_EYE, 5.0)

	# Battery cell geometry lives in RobotMeshBuilder (BatterySpineMesh: core + 3 coils + terminal cap).
	var spine: MeshInstance3D = visual_root.find_child("BatterySpineMesh", true, false) as MeshInstance3D
	if spine != null and spine.mesh != null and spine.mesh.get_surface_count() > 1:
		spine.set_surface_override_material(1, _battery_mat)

	# Shock-bite jaw (melee telegraph): hinged under the muzzle, glowing maw shows when it drops open.
	_build_jaw(glow_root)

	# Boiler vents: flank strips that flare during the pounce crouch.
	_boiler_nodes.clear()
	for side: float in [-1.0, 1.0]:
		var vent := MeshInstance3D.new()
		vent.name = "BoilerVent_%s" % ("L" if side < 0.0 else "R")
		var bm := BoxMesh.new()
		bm.size = Vector3(0.04, 0.09, 0.62)
		vent.mesh = bm
		vent.material_override = _boiler_mat
		vent.position = Vector3(0.27 * side, 0.92, -0.05)
		vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow_root.add_child(vent)
		_boiler_nodes.append(vent)
	var chest := MeshInstance3D.new()
	chest.name = "BoilerFurnace"
	var cm := SphereMesh.new()
	cm.radius = 0.12
	cm.height = 0.18
	chest.mesh = cm
	chest.material_override = _boiler_mat
	chest.position = Vector3(0.0, 0.78, -0.62)
	chest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_root.add_child(chest)
	_boiler_nodes.append(chest)

	var eye_pos: Vector3 = FALLBACK_SOCKET_EYE
	var eye_sock: Node3D = get_socket(&"Socket_Eye")
	if eye_sock != null and eye_sock.get_parent() == visual_root:
		eye_pos = eye_sock.position
	var K = preload("res://entities/enemies/EnemyMeshKit.gd")
	var lenses: Array = K.add_eyes(glow_root, [eye_pos + Vector3(-0.09, 0.02, -0.03), eye_pos + Vector3(0.09, 0.02, -0.03)],
			COLOR_EYE, 0.042)
	for i: int in lenses.size():
		var lens: MeshInstance3D = lenses[i] as MeshInstance3D
		if lens != null:
			lens.material_override = _eye_mat
	_kit_dress(glow_root)


## Kit detail pass (visual only): PBR repaint, beveled vents/jaw, brass exhaust stacks, ear fins, decals, damage rig.
func _kit_dress(glow_root: Node3D) -> void:
	var K = preload("res://entities/enemies/EnemyMeshKit.gd")
	var torso: MeshInstance3D = visual_root.find_child("TorsoMesh", true, false) as MeshInstance3D
	if torso != null and torso.mesh != null and torso.mesh.get_surface_count() >= 3:
		torso.set_surface_override_material(0, K.mat_paint(Color(0.19, 0.19, 0.21), 0.5, 0.5))
		torso.set_surface_override_material(2, K.mat_paint(Color(1.0, 0.42, 0.06), 0.38, 0.15, true))
	for vn: String in ["BoilerVent_L", "BoilerVent_R"]:
		var v: MeshInstance3D = glow_root.get_node_or_null(vn) as MeshInstance3D
		if v != null:
			v.mesh = K.bevel_box(Vector3(0.04, 0.09, 0.62), 0.012)
	var jaw: MeshInstance3D = glow_root.find_child("HoundJaw", true, false) as MeshInstance3D
	if jaw != null:
		jaw.mesh = K.bevel_box(Vector3(0.24, 0.06, 0.26), 0.015)
		jaw.material_override = K.mat_gunmetal()
	# Twin brass exhaust stacks behind the shoulders, with soot-dark rims (2 + 1 merged).
	for sx: float in [-0.29, 0.29]:
		K.mi(glow_root, K.bevel_cyl(0.045, 0.3, 12, 0.01), K.mat_brass(), Vector3(sx, 1.1, 0.36),
				Vector3(-12, 0, 0), "ExhaustStack")
	K.mi(glow_root, K.bevel_boxes([
		[Vector3(0.03, 0.13, 0.11), Vector3(-0.15, 1.02, -0.6), 0.01],
		[Vector3(0.03, 0.13, 0.11), Vector3(0.15, 1.02, -0.6), 0.01],
	], "hound_ears"), K.mat_gunmetal(), Vector3.ZERO, Vector3.ZERO, "EarFins")
	# Flank hazard stripes and serial stencils.
	for side: float in [-1.0, 1.0]:
		K.decal(glow_root, "hazard", Vector2(0.42, 0.06), Vector3(0.422 * side, 0.74, 0.05), Vector3(0, 90.0 * side, 0))
		K.decal_text(glow_root, "BH-1869", Vector3(0.422 * side, 0.83, 0.05), Vector3(0, 90.0 * side, 0), 40,
				Color(0.95, 0.93, 0.85), 0.002)
	K.add_damage_rig(visual_root, 1.0, 0.35)


func _build_jaw(glow_root: Node3D) -> void:
	_jaw_pivot = Node3D.new()
	_jaw_pivot.name = "HoundJawPivot"
	_jaw_pivot.position = Vector3(0.0, 0.7, -0.64)
	glow_root.add_child(_jaw_pivot)
	var metal: StandardMaterial3D = EnemyFXScript.hull_material(Color(0.07, 0.075, 0.09), 0.75, 0.4)
	var jaw := MeshInstance3D.new()
	jaw.name = "HoundJaw"
	var jm := BoxMesh.new()
	jm.size = Vector3(0.24, 0.06, 0.26)
	jaw.mesh = jm
	jaw.material_override = metal
	jaw.position = Vector3(0.0, 0.0, -0.13)
	_jaw_pivot.add_child(jaw)
	var fang_mat: StandardMaterial3D = EnemyFXScript.hull_material(Color(0.85, 0.86, 0.9), 0.9, 0.2)
	for side: float in [-1.0, 1.0]:
		var fang := MeshInstance3D.new()
		fang.name = "Fang_%s" % ("L" if side < 0.0 else "R")
		var fm := BoxMesh.new()
		fm.size = Vector3(0.03, 0.08, 0.03)
		fang.mesh = fm
		fang.material_override = fang_mat
		fang.position = Vector3(0.08 * side, 0.06, -0.23)
		_jaw_pivot.add_child(fang)
	_maw_mat = EnemyFXScript.neon_material(COLOR_MAW, 0.0)
	_maw_node = MeshInstance3D.new()
	_maw_node.name = "HoundMawGlow"
	var mm := SphereMesh.new()
	mm.radius = 0.09
	mm.height = 0.12
	_maw_node.mesh = mm
	_maw_node.material_override = _maw_mat
	_maw_node.position = Vector3(0.0, 0.73, -0.76)
	_maw_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_maw_node.visible = false
	glow_root.add_child(_maw_node)


# ==============================================================================
# Host AI (STALK / POUNCE -> PIN / MELEE) — runs only on the authority
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	_pounce_cooldown = maxf(0.0, _pounce_cooldown - delta)
	_melee_cooldown = maxf(0.0, _melee_cooldown - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	_dodge_timer = maxf(0.0, _dodge_timer - delta)

	match _hstate:
		HoundState.POUNCE_WINDUP:
			_tick_pounce_windup(delta, target)
		HoundState.POUNCE_AIRBORNE:
			_tick_pounce_airborne(delta)
		HoundState.POUNCE_RECOVERY:
			_tick_pounce_recovery(delta, target)
		HoundState.MELEE_SLASH:
			_tick_melee_slash(delta, target)
		HoundState.PIN:
			_tick_pin_ai(delta)
		_:
			_tick_stalk(delta, target)


func _set_hstate(s: int) -> void:
	_hstate = s
	_state_timer = 0.0
	match s:
		HoundState.POUNCE_WINDUP:
			set_ai_state(AIState.TELEGRAPH)
		HoundState.POUNCE_AIRBORNE:
			set_ai_state(AIState.SPECIAL)
		HoundState.MELEE_SLASH, HoundState.PIN:
			set_ai_state(AIState.ATTACK)
		_:
			set_ai_state(AIState.CHASE)
	_publish_aux()


func _tick_stalk(delta: float, target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		return
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var target_pos: Vector3 = sanitize_vec3(target.global_position)
	var flat_dist: float = Vector2(target_pos.x - my_pos.x, target_pos.z - my_pos.z).length()
	if not is_finite(flat_dist):
		flat_dist = 0.0
	safe_look_at_horizontal(target_pos, delta, 10.0)

	if _dodge_timer <= 0.0:
		if flat_dist <= MELEE_RANGE_M and _melee_cooldown <= 0.0:
			_enter_melee_slash(target_pos)
			return
		if (
			flat_dist >= POUNCE_MIN_RANGE_M
			and flat_dist <= POUNCE_MAX_RANGE_M
			and _pounce_cooldown <= 0.0
			and (is_on_floor() or not use_gravity)
			and has_static_los_to_target(target)  # no leaping into walls (LOS cached <= 5 Hz in EnemyBase)
		):
			_enter_pounce_windup(target_pos)
			return

	_strafe_flip_timer -= delta
	if _strafe_flip_timer <= 0.0:
		_strafe_flip_timer = STRAFE_FLIP_INTERVAL_SEC
		_strafe_sign = -_strafe_sign
	var spd: float = get_effective_move_speed()
	var to_dir: Vector3 = safe_direction_to(Vector3(my_pos.x, 0.0, my_pos.z), Vector3(target_pos.x, 0.0, target_pos.z))
	var right_dir := Vector3(-to_dir.z, 0.0, to_dir.x)
	if right_dir.length_squared() <= 1e-6:
		right_dir = Vector3.RIGHT
	var desired: Vector3
	if _dodge_timer > 0.0:
		desired = right_dir * (_dodge_dir_sign * spd * DODGE_SPEED_MULT)
	elif flat_dist > 14.0:
		desired = (to_dir * 0.92 + right_dir * (_strafe_sign * 0.38)).normalized() * spd
	elif flat_dist > MELEE_RANGE_M * 0.85:
		desired = (to_dir * 0.78 + right_dir * (_strafe_sign * 0.62)).normalized() * spd
	else:
		desired = (right_dir * (_strafe_sign * 0.9) - to_dir * 0.15).normalized() * (spd * 0.72)
	var accel: float = 60.0 if _dodge_timer > 0.0 else 26.0
	velocity.x = move_toward(velocity.x, desired.x, accel * delta)
	velocity.z = move_toward(velocity.z, desired.z, accel * delta)


func _enter_pounce_windup(target_pos: Vector3) -> void:
	_set_hstate(HoundState.POUNCE_WINDUP)
	_pounce_target_pos = sanitize_vec3(target_pos)
	_pounce_impact_delivered = false
	net_sfx(&"sfx_hound_boiler_hiss", global_position, -2.0)


func _tick_pounce_windup(delta: float, target: Node3D) -> void:
	_state_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
	if target == null or not is_instance_valid(target):
		_abort_pounce(0.5)
		return
	if _state_timer < POUNCE_TRACK_CUTOFF_SEC:
		_pounce_target_pos = sanitize_vec3(target.global_position)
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
	_set_hstate(HoundState.POUNCE_AIRBORNE)
	_airborne_elapsed_sec = 0.0
	_pounce_expected_flight_sec = clampf(flight_sec, 0.35, POUNCE_MAX_AIRBORNE_SEC)
	_pounce_impact_delivered = false
	pounces_launched_count += 1
	last_pounce_origin = my_pos
	last_pounce_target = _pounce_target_pos
	last_pounce_velocity = velocity
	# Landing zone telegraph for the whole flight.
	var land_dir: Vector3 = Vector3(launch_vel.x, 0.0, launch_vel.z).normalized()
	var land: Vector3 = my_pos + land_dir * float(traj["horizontal_distance"])
	land.y = _pounce_target_pos.y
	telegraph_circle(land, POUNCE_IMPACT_RADIUS_M, _pounce_expected_flight_sec, Color(1.0, 0.35, 0.08))
	net_sfx(&"sfx_hound_pounce", my_pos, 0.0)
	try_taunt(&"attack", 0.5)


func _tick_pounce_airborne(delta: float) -> void:
	# Gravity is applied by EnemyBase before _ai_tick.
	_airborne_elapsed_sec += delta
	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	if horiz_vel.length_squared() > 0.25:
		safe_look_at_horizontal(sanitize_vec3(global_position) + horiz_vel, delta, 6.0)
	if _airborne_elapsed_sec >= POUNCE_BODY_SLAM_MIN_SEC and not _pounce_impact_delivered:
		var victims: Array[Node3D] = _players_in_radius(POUNCE_DIRECT_SLAM_RADIUS_M, false)
		if not victims.is_empty():
			_deliver_pounce_impact(victims)
			velocity.x *= 0.35
			velocity.z *= 0.35
	var landed_floor: bool = _airborne_elapsed_sec >= POUNCE_MIN_AIRBORNE_SEC and is_on_floor()
	var hit_wall: bool = _airborne_elapsed_sec >= POUNCE_WALL_EXIT_MIN_SEC and is_on_wall()
	var no_grav: bool = (not use_gravity) or (is_finite(gravity_mps2) and gravity_mps2 <= 0.0)
	var finished_no_grav: bool = no_grav and _airborne_elapsed_sec >= _pounce_expected_flight_sec
	var timed_out: bool = _airborne_elapsed_sec >= POUNCE_MAX_AIRBORNE_SEC
	if landed_floor or hit_wall or finished_no_grav or timed_out:
		_finish_pounce_landing(timed_out and not landed_floor and not hit_wall and not finished_no_grav)


func _finish_pounce_landing(is_void_timeout: bool) -> void:
	floor_snap_length = _default_floor_snap_length
	velocity.y = minf(velocity.y, 0.0)
	_pounce_cooldown = POUNCE_COOLDOWN_SEC
	var land_pos: Vector3 = sanitize_vec3(global_position)
	net_sfx(&"sfx_hound_land", land_pos, -1.0)
	if not is_void_timeout and not _pounce_impact_delivered:
		var victims: Array[Node3D] = _players_in_radius(POUNCE_IMPACT_RADIUS_M, true)
		if not victims.is_empty():
			_deliver_pounce_impact(victims)
	if _hstate == HoundState.POUNCE_AIRBORNE:
		if _pinned_player != null:
			_set_hstate(HoundState.PIN)
		else:
			_set_hstate(HoundState.POUNCE_RECOVERY)
	_airborne_elapsed_sec = 0.0


## 40 dmg to every victim; the nearest one gets pinned for 2 s.
func _deliver_pounce_impact(victims: Array[Node3D]) -> void:
	_pounce_impact_delivered = true
	pounce_impacts_count += 1
	var dmg: float = maxf(0.0, pounce_impact_damage if is_finite(pounce_impact_damage) else POUNCE_IMPACT_DAMAGE)
	var my_pos: Vector3 = global_position
	var nearest: Node3D = null
	var best: float = INF
	for v: Node3D in victims:
		_hit_player(v, dmg, &"melee")
		var d: float = my_pos.distance_squared_to(v.global_position)
		if d < best and v.is_in_group(&"player") and not is_pin_immune(v):
			best = d
			nearest = v
	net_fx(&"explosion", my_pos, Vector3.ZERO, 1.6, &"")
	if nearest != null and is_instance_valid(nearest):
		_start_pin(nearest)


static func _now_sec() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


## True while the player is inside the post-pin grace window (shared across every hound).
static func is_pin_immune(p: Node) -> bool:
	if p == null or not is_instance_valid(p) or not p.has_meta(PIN_IMMUNE_META):
		return false
	var until: Variant = p.get_meta(PIN_IMMUNE_META)
	if not (until is float or until is int):
		return false
	return _now_sec() < float(until)


func _start_pin(p: Node3D) -> void:
	if is_pin_immune(p):
		pins_blocked_by_immunity_count += 1
		return
	if p.has_method(&"apply_pin"):
		p.call(&"apply_pin", PIN_DURATION_SEC, self)
		_pinned_player = p
		_pin_applied = true
		_pin_timer = PIN_DURATION_SEC
		pins_applied_count += 1
		net_sfx(&"sfx_hound_pin_clamp", p.global_position, 0.0)
		try_taunt(&"attack", 0.6)
	else:
		if not _pin_missing_logged:
			_pin_missing_logged = true
			print("Boiler-Hound: player has no apply_pin(sec, src); pin skipped (logged once).")


func _tick_pin_ai(delta: float) -> void:
	# Hold position on top of the victim.
	velocity.x = move_toward(velocity.x, 0.0, 40.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 40.0 * delta)
	if _pinned_player != null and is_instance_valid(_pinned_player):
		safe_look_at_horizontal(_pinned_player.global_position, delta, 10.0)


## Runs every host tick (also while statuses suppress _ai_tick) so the pin always expires.
func _tick_pin_host(dt: float) -> void:
	_pin_timer -= dt
	var victim_ok: bool = _pinned_player != null and is_instance_valid(_pinned_player) and _pinned_player.is_inside_tree()
	if victim_ok and _pinned_player.has_method(&"is_alive") and not _as_bool(_pinned_player.call(&"is_alive")):
		victim_ok = false
	if not victim_ok:
		_end_pin(false)
	elif _pin_timer <= 0.0:
		_end_pin(false)


## early=true -> player's pin is cancelled (clear_pin). Natural expiry lets the player's own 2 s timer run out.
func _end_pin(early: bool) -> void:
	var p: Node3D = _pinned_player
	_pinned_player = null
	_pin_timer = 0.0
	if _pin_applied and p != null and is_instance_valid(p):
		# Anti stun-lock: grace window starts when the pin ends (natural or broken).
		p.set_meta(PIN_IMMUNE_META, _now_sec() + PIN_IMMUNITY_SEC)
	if early and _pin_applied and p != null and is_instance_valid(p) and p.has_method(&"clear_pin"):
		p.call(&"clear_pin")
		pins_broken_count += 1
	elif early and _pin_applied:
		pins_broken_count += 1
	_pin_applied = false
	if _hstate == HoundState.PIN and not is_dead:
		_set_hstate(HoundState.POUNCE_RECOVERY)
		if early:
			# Shoved off: hop backwards.
			var back: Vector3 = global_transform.basis.z
			back.y = 0.0
			velocity += back.normalized() * 6.0 + Vector3(0.0, 4.0, 0.0)


func _tick_pounce_recovery(delta: float, target: Node3D) -> void:
	_state_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
	if target != null and is_instance_valid(target):
		safe_look_at_horizontal(target.global_position, delta, 4.0)
	if _state_timer >= POUNCE_RECOVERY_SEC:
		_set_hstate(HoundState.STALK)


func _enter_melee_slash(target_pos: Vector3) -> void:
	_set_hstate(HoundState.MELEE_SLASH)
	_melee_hit_delivered = false
	_melee_swing_side = -_melee_swing_side
	safe_look_at_horizontal(target_pos, 1.0, 100.0)


func _tick_melee_slash(delta: float, target: Node3D) -> void:
	_state_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
	if target != null and is_instance_valid(target):
		safe_look_at_horizontal(target.global_position, delta, 12.0)
	if not _melee_hit_delivered and _state_timer >= MELEE_WINDUP_SEC:
		_melee_hit_delivered = true
		var dmg: float = maxf(0.0, melee_damage if is_finite(melee_damage) else MELEE_DAMAGE)
		var victims: Array[Node3D] = _players_in_radius(MELEE_HIT_RADIUS_M, true)
		var landed: bool = false
		for v: Node3D in victims:
			# No biting through walls / cover.
			if not has_static_los_to_target(v):
				continue
			_hit_player(v, dmg, &"melee")
			landed = true
		if landed:
			melee_hits_count += 1
			try_taunt(&"attack", 0.25)
		net_sfx(&"sfx_hound_bite", global_position, -2.0)
	if _state_timer >= MELEE_TOTAL_SEC:
		_melee_cooldown = MELEE_COOLDOWN_SEC
		_set_hstate(HoundState.STALK)


func _hit_player(p: Node3D, dmg: float, dmg_type: StringName) -> void:
	if p == null or not is_instance_valid(p):
		return
	damage_player(p, dmg, dmg_type, p.global_position + Vector3(0.0, 0.9, 0.0))
	if p.has_method(&"is_alive") and not _as_bool(p.call(&"is_alive")):
		try_taunt(&"kill", 1.0)


## Players (or the current non-player target: decoy, vehicle, hacked robot) within radius.
func _players_in_radius(radius_m: float, horizontal: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var cands: Array[Node3D] = get_target_players()
	var cur: Node3D = current_target
	if cur != null and is_instance_valid(cur) and not cands.has(cur) and cur.has_method(&"apply_damage"):
		cands.append(cur)
	var my_pos: Vector3 = sanitize_vec3(global_position)
	for c: Node3D in cands:
		if c == null or not is_instance_valid(c) or c == self:
			continue
		var cp: Vector3 = sanitize_vec3(c.global_position)
		var ok: bool
		if horizontal:
			var dx: float = cp.x - my_pos.x
			var dz: float = cp.z - my_pos.z
			ok = dx * dx + dz * dz <= radius_m * radius_m and absf(cp.y - my_pos.y) <= 2.8
		else:
			ok = my_pos.distance_squared_to(cp) <= radius_m * radius_m
		if ok:
			out.append(c)
	return out


# ==============================================================================
# Ballistic pounce solver (NaN-safe)
# ==============================================================================

static func solve_pounce_trajectory(
	from_pos: Vector3,
	to_pos: Vector3,
	gravity: float = 22.0,
	apply_vertical_arc: bool = true,
	fallback_forward: Vector3 = Vector3.FORWARD
) -> Dictionary:
	var safe_from: Vector3 = sanitize_vec3(from_pos)
	var safe_to: Vector3 = sanitize_vec3(to_pos)
	var flat_delta := Vector3(safe_to.x - safe_from.x, 0.0, safe_to.z - safe_from.z)
	var raw_horiz: float = flat_delta.length()
	var horiz_dist: float = clampf(raw_horiz if is_finite(raw_horiz) else 6.0, 1.0, POUNCE_MAX_RANGE_M)
	var horiz_dir: Vector3
	if is_finite(raw_horiz) and raw_horiz > 1e-4:
		horiz_dir = flat_delta / raw_horiz
	else:
		var safe_fwd: Vector3 = sanitize_vec3(fallback_forward)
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
	var launch_y: float = (v_y + 0.5 * g * (1.0 / 120.0)) if apply_vertical_arc else 0.0
	return {
		"velocity": sanitize_vec3(Vector3(horiz_dir.x * v_horiz, launch_y, horiz_dir.z * v_horiz)),
		"flight_time": flight_sec,
		"horizontal_distance": horiz_dist,
		"apex_height": h_up,
	}


func compute_pounce_launch_velocity(from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var fwd: Vector3 = -global_transform.basis.z if is_inside_tree() else Vector3.FORWARD
	var apply_arc: bool = use_gravity and (not is_finite(gravity_mps2) or gravity_mps2 > 0.0)
	return solve_pounce_trajectory(from_pos, to_pos, gravity_mps2, apply_arc, fwd)


# ==============================================================================
# Status / damage reactions (host)
# ==============================================================================

func _abort_pounce(cooldown_sec: float) -> void:
	floor_snap_length = _default_floor_snap_length
	if _hstate == HoundState.PIN or _pinned_player != null:
		_end_pin(true)
	_airborne_elapsed_sec = 0.0
	_pounce_impact_delivered = false
	_melee_hit_delivered = false
	_dodge_timer = 0.0
	if cooldown_sec > 0.0:
		_pounce_cooldown = maxf(_pounce_cooldown, cooldown_sec)
	if not is_dead:
		_set_hstate(HoundState.STALK)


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
	if _hstate == HoundState.POUNCE_WINDUP or _hstate == HoundState.MELEE_SLASH:
		_abort_pounce(0.8)


@warning_ignore("unused_parameter")
func _on_iff_frenzy_entered(duration_sec: float, source: Node) -> void:
	if _hstate != HoundState.POUNCE_AIRBORNE:
		_abort_pounce(0.4)


func _on_damaged(
	actual_damage: float,
	hit_pos: Vector3,
	source: Node,
	damage_type: StringName,
	is_weakpoint: bool
) -> void:
	if is_dead or actual_damage <= 0.0:
		return
	# Teammate rescue: damage from any player other than the pinned one breaks the pin
	# (also during the landing frames right after a mid-air body-slam pin).
	if _pinned_player != null:
		var shooter: Node = _resolve_source_player(source)
		if shooter != null and shooter != _pinned_player:
			_end_pin(true)
			return
	# Sidestep uncharged (low-damage, direct) hits while stalking.
	if (
		_hstate == HoundState.STALK
		and _dodge_cooldown <= 0.0
		and _dodge_timer <= 0.0
		and not is_weakpoint
		and actual_damage <= DODGE_MAX_UNCHARGED_DMG
		and not (damage_type in [&"burn", &"fire", &"thermite", &"emp", &"poison", &"explosive"])
		and not is_emp_stunned()
		and not is_brittle_frozen()
		and not is_staggered()
		and randf() < clampf(dodge_chance, 0.0, 1.0)
	):
		_start_dodge(hit_pos)


func _start_dodge(hit_pos: Vector3) -> void:
	# Dodge perpendicular to the incoming hit, away from the side that was struck.
	var right: Vector3 = global_transform.basis.x
	right.y = 0.0
	right = right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var local_side: float = (hit_pos - global_position).dot(right)
	_dodge_dir_sign = -1.0 if local_side > 0.0 else 1.0
	if absf(local_side) < 0.05:
		_dodge_dir_sign = -_dodge_dir_sign
	_dodge_timer = DODGE_DURATION_SEC
	_dodge_cooldown = DODGE_COOLDOWN_SEC
	dodges_triggered_count += 1
	var spd: float = maxf(get_effective_move_speed(), 6.0) * DODGE_SPEED_MULT
	velocity.x = right.x * _dodge_dir_sign * spd
	velocity.z = right.z * _dodge_dir_sign * spd
	net_sfx(&"sfx_hound_dodge", global_position, -4.0)
	_publish_aux()


static func _resolve_source_player(source: Node) -> Node:
	var n: Node = source
	var guard: int = 0
	while n != null and is_instance_valid(n) and guard < 10:
		if n.is_in_group(&"player"):
			return n
		if "shooter" in n and n.get("shooter") is Node:
			n = n.get("shooter") as Node
		elif "owner_player" in n and n.get("owner_player") is Node:
			n = n.get("owner_player") as Node
		else:
			n = n.get_parent()
		guard += 1
	return null


@warning_ignore("unused_parameter")
func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	if _pinned_player != null:
		_end_pin(true)
	floor_snap_length = _default_floor_snap_length
	_hstate = HoundState.STALK
	net_aux = 0


# ==============================================================================
# Replicated visual state + shared animation (host & clients)
# ==============================================================================

func _publish_aux() -> void:
	var a: int = _hstate & AUX_STATE_MASK
	if _hstate == HoundState.PIN:
		a |= AUX_PIN_BIT
	if _dodge_timer > 0.0:
		a |= AUX_DODGE_BIT
	net_aux = a


func _vis_flag(bit: int) -> bool:
	return (net_flags & bit) != 0


func _animate(dt: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root) or is_dead:
		return
	if not is_finite(dt) or dt <= 0.0:
		return
	var st: int = net_aux & AUX_STATE_MASK
	if st != _vis_state:
		_vis_state = st
		_vis_t = 0.0
	else:
		_vis_t += dt
	_glow_t += dt
	_kit_anim_t -= dt
	if _kit_anim_t <= 0.0:
		_kit_anim_t = 0.25
		_kit_anim_ok = preload("res://entities/enemies/EnemyMeshKit.gd").should_animate(self)

	var emp: bool = is_emp_stunned() or _vis_flag(FLAG_EMP)
	var frozen: bool = is_brittle_frozen() or _vis_flag(FLAG_FROZEN)
	var stag: bool = is_staggered() or _vis_flag(FLAG_STAGGER)
	if frozen:
		return

	var target_pos: Vector3 = _base_visual_pos
	var target_rot: Vector3 = _base_visual_rot
	var legs: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var blend: float = clampf(14.0 * dt, 0.0, 1.0)
	var boiler: float = 1.6
	var battery: float = 4.0 + sin(_glow_t * 3.0) * 0.8
	var jaw_open: float = 0.0

	if emp:
		_emp_twitch_phase = fmod(_emp_twitch_phase + dt * 42.0, TAU)
		var tw: float = sin(_emp_twitch_phase) * 0.16
		target_pos.y -= 0.12
		target_rot.z += tw * 0.25
		legs = [0.22 + tw, 0.22 - tw, -0.22 - tw, -0.22 + tw]
		blend = clampf(20.0 * dt, 0.0, 1.0)
		boiler = 0.3
		battery = 1.0 + absf(tw) * 20.0
	elif stag:
		target_rot.x += 0.18
		legs = [0.28, 0.28, -0.28, -0.28]
	else:
		match st:
			HoundState.POUNCE_WINDUP:
				var w: float = clampf(_vis_t / POUNCE_WINDUP_SEC, 0.0, 1.0)
				target_pos.y -= 0.22 * w
				target_rot.x += 0.16 * w
				legs = [0.42 * w, 0.42 * w, -0.62 * w, -0.62 * w]
				boiler = lerpf(2.0, 9.0, w) + sin(_glow_t * 40.0) * 1.2 * w
				battery = lerpf(4.0, 7.0, w)
				jaw_open = 0.6 * w
				blend = clampf(18.0 * dt, 0.0, 1.0)
			HoundState.POUNCE_AIRBORNE:
				target_rot.x += clampf(velocity.y * 0.035, -0.35, 0.38)
				legs = [0.72, 0.72, -0.72, -0.72]
				boiler = 7.0
				blend = clampf(16.0 * dt, 0.0, 1.0)
			HoundState.PIN:
				target_pos.y -= 0.16
				target_rot.x += 0.24
				var chew: float = sin(_glow_t * 18.0) * 0.12
				legs = [0.75 + chew, 0.75 - chew, -0.35, -0.35]
				boiler = 5.0 + sin(_glow_t * 18.0) * 2.0
				jaw_open = 0.35 + chew * 2.0
			HoundState.POUNCE_RECOVERY:
				var r: float = 1.0 - clampf(_vis_t / POUNCE_RECOVERY_SEC, 0.0, 1.0)
				target_pos.y -= 0.14 * r
				legs = [0.25 * r, 0.25 * r, -0.25 * r, -0.25 * r]
				boiler = lerpf(1.6, 5.0, r)
			HoundState.MELEE_SLASH:
				if _vis_t < MELEE_WINDUP_SEC:
					# Telegraph: rear back, jaw drops open, maw + boiler flare.
					var w2: float = clampf(_vis_t / MELEE_WINDUP_SEC, 0.0, 1.0)
					target_rot.x += 0.14 * w2
					target_pos.y -= 0.06 * w2
					legs = [-0.2 * w2, -0.2 * w2, -0.35 * w2, -0.35 * w2]
					jaw_open = w2
					boiler = lerpf(3.0, 9.0, w2) + sin(_glow_t * 36.0) * 1.0 * w2
				else:
					# Snap: lunge forward, jaw slams shut.
					var s: float = sin(clampf((_vis_t - MELEE_WINDUP_SEC) / (MELEE_TOTAL_SEC - MELEE_WINDUP_SEC), 0.0, 1.0) * PI)
					target_rot.x -= 0.2 * s
					legs = [0.82 * s, 0.18 * s, -0.30 * s, -0.30 * s]
					jaw_open = 0.15 * (1.0 - s)
					boiler = 5.0
				blend = clampf(20.0 * dt, 0.0, 1.0)
			_:
				var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
				var max_spd: float = maxf(1.0, move_speed if is_finite(move_speed) else 12.5)
				var sn: float = clampf(horiz_speed / max_spd, 0.0, 1.0)
				if sn > 0.05:
					_gait_phase = fmod(_gait_phase + dt * (4.0 + horiz_speed * 0.85), TAU)
					var amp: float = sn * 0.52
					var da: float = sin(_gait_phase) * amp
					var db: float = sin(_gait_phase + PI) * amp
					legs = [da, db, db, da]
					target_pos.y += absf(sin(_gait_phase)) * 0.04 * sn
					target_rot.x -= 0.05 * sn
				elif _kit_anim_ok:
					# Idle micro-motion: slow boiler breathing (gated: on-screen and within 60 m).
					target_pos.y += sin(_glow_t * 2.1) * 0.012
					target_rot.x += sin(_glow_t * 2.1 + 0.6) * 0.012
				if (net_aux & AUX_DODGE_BIT) != 0:
					target_rot.z += 0.3 * _dodge_dir_sign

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
	var leg_nodes: Array[Node3D] = [_leg_fl, _leg_fr, _leg_rl, _leg_rr]
	for i: int in 4:
		var leg: Node3D = leg_nodes[i]
		if leg != null and is_instance_valid(leg):
			var cur_x: float = leg.rotation.x if is_finite(leg.rotation.x) else 0.0
			leg.rotation.x = lerp_angle(cur_x, _base_leg_rot_x[i] + legs[i], blend)

	if _boiler_mat != null:
		_boiler_mat.emission_energy_multiplier = lerpf(_boiler_mat.emission_energy_multiplier, boiler, clampf(20.0 * dt, 0.0, 1.0))
	if _battery_mat != null:
		_battery_mat.emission_energy_multiplier = battery
	var vent_scale: float = 1.0 + clampf((boiler - 1.6) / 7.4, 0.0, 1.0) * 0.6
	for vn: Node3D in _boiler_nodes:
		if vn != null and is_instance_valid(vn):
			vn.scale = Vector3(vent_scale, vent_scale, 1.0)
	_apply_jaw(jaw_open, dt)


## jaw_open 0..1 -> lower jaw drops ~40 deg and the maw glow lights up (visual only, host + clients).
func _apply_jaw(jaw_open: float, dt: float) -> void:
	if _jaw_pivot != null and is_instance_valid(_jaw_pivot):
		var cur: float = _jaw_pivot.rotation.x if is_finite(_jaw_pivot.rotation.x) else 0.0
		_jaw_pivot.rotation.x = lerp_angle(cur, -deg_to_rad(40.0) * clampf(jaw_open, 0.0, 1.0), clampf(22.0 * dt, 0.0, 1.0))
	if _maw_mat != null:
		_maw_mat.emission_energy_multiplier = 10.0 * jaw_open
	if _maw_node != null and is_instance_valid(_maw_node):
		_maw_node.visible = jaw_open > 0.02


## Capture/QA pose: fully crouched mid-pounce windup with boiler vents at max glow + landing telegraph.
func debug_showcase() -> void:
	_hstate = HoundState.POUNCE_WINDUP
	_state_timer = POUNCE_WINDUP_SEC
	_pounce_cooldown = 999.0
	set_ai_state(AIState.TELEGRAPH)
	_publish_aux()
	_vis_state = HoundState.POUNCE_WINDUP
	_vis_t = POUNCE_WINDUP_SEC
	_glow_t = 0.0
	for _i: int in 4:
		_vis_t = POUNCE_WINDUP_SEC
		_animate(1.0)
	if _boiler_mat != null:
		_boiler_mat.emission_energy_multiplier = 9.0
	# Side-on QA pose (faces world -X) so silhouette, glow and impact ring read in one frame.
	rotation.y = PI * 0.5
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	telegraph_circle(global_position + fwd * 5.5 + Vector3(0.0, 0.02, 0.0), POUNCE_IMPACT_RADIUS_M, 30.0, Color(1.0, 0.35, 0.08))


# ==============================================================================
# Public read-only getters
# ==============================================================================

func get_hound_state() -> int:
	return _hstate


func get_hound_state_name() -> StringName:
	match _hstate:
		HoundState.POUNCE_WINDUP:
			return &"pounce_windup"
		HoundState.POUNCE_AIRBORNE:
			return &"pounce_airborne"
		HoundState.POUNCE_RECOVERY:
			return &"pounce_recovery"
		HoundState.MELEE_SLASH:
			return &"melee_slash"
		HoundState.PIN:
			return &"pin"
		_:
			return &"stalk"


func is_pouncing() -> bool:
	return _hstate == HoundState.POUNCE_WINDUP or _hstate == HoundState.POUNCE_AIRBORNE


func is_pounce_airborne() -> bool:
	return _hstate == HoundState.POUNCE_AIRBORNE


func is_pinning() -> bool:
	return _pinned_player != null and is_instance_valid(_pinned_player)


func get_pinned_player() -> Node3D:
	return _pinned_player if (_pinned_player != null and is_instance_valid(_pinned_player)) else null


func get_rear_weakpoint() -> Area3D:
	if _rear_weakpoint_area != null and is_instance_valid(_rear_weakpoint_area):
		return _rear_weakpoint_area
	return null
