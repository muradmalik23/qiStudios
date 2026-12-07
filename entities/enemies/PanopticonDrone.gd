class_name PanopticonDrone
extends "res://entities/enemies/EnemyBase.gd"
## "Spotlight Drone" (registry id: spotlight_drone), GDD §3.
## A quad-rotor campus surveillance drone. It hovers 6-7 m up and orbits its target, holding a spotlight cone on them
## (visible to every peer). A marked player takes +30% enemy accuracy, and every 20 s of lock calls one Rogue
## Delivery Bot through EnemyService (host only, respects caps). It attacks with a 5x6 dmg laser burst after a
## visible charge line. EMP drops its shield and crashes it (rotors spool down, it falls, takes impact damage, then
## re-launches). Weakpoint: the bottom gimbal (2x).
## Server-authoritative: AI only on the host. Spotlight lock, pitch and length are packed into net_aux for clients.

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")
const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

# --- GDD §3 stats
const STAT_MAX_HP: float = 75.0
const STAT_MAX_SHIELD: float = 40.0
const STAT_MOVE_SPEED: float = 14.0
const STAT_BOUNTY: int = 15
const LASER_DAMAGE: float = 6.0
const LASER_SHOTS: int = 5
const LASER_GAP_SEC: float = 0.09
const LASER_CHARGE_SEC: float = 0.45
const LASER_SPREAD_RAD: float = 0.03
const LASER_COOLDOWN_MIN: float = 2.0
const LASER_COOLDOWN_MAX: float = 3.0
const LASER_RANGE_M: float = 30.0

# --- Spotlight mark
const SPOT_RANGE_M: float = 36.0
const SPOT_HALF_ANGLE_DEG: float = 13.0
const MARK_ACCURACY_BONUS: float = 0.30
const MARK_HOLD_SEC: float = 0.75
const REINFORCE_INTERVAL_SEC: float = 20.0
const REINFORCE_RETRY_SEC: float = 5.0
const REINFORCE_TYPE: StringName = &"delivery_bot"
const LOS_RECHECK_SEC: float = 0.2

# --- Flight
const HOVER_ALTITUDE_M: float = 6.5
const ORBIT_MIN_M: float = 10.0
const ORBIT_MAX_M: float = 20.0
const CRASH_IMPACT_DAMAGE: float = 15.0
const ROTOR_SPIN_RAD_S: float = 70.0

# --- net_aux packing: bits 0-2 flags, bits 3-8 pitch (2 deg steps), bits 9-13 cone length (m)
const AUX_LOCK: int = 1
const AUX_CRASH: int = 2
const AUX_CHARGE: int = 4
const AUX_PITCH_SHIFT: int = 3
const AUX_PITCH_MASK: int = 63
const AUX_LEN_SHIFT: int = 9
const AUX_LEN_MASK: int = 31

const COLOR_SEARCH := Color(0.75, 0.95, 1.0)
const COLOR_LOCK := Color(1.0, 0.12, 0.08)
const COLOR_LASER := Color(1.0, 0.15, 0.25)
const COLOR_NEON := Color(0.2, 0.9, 1.0)
const SFX_LASER: StringName = &"enemy_shoot"
const SFX_CHARGE: StringName = &"enemy_laser_charge"
const SFX_SHIELD_BREAK: StringName = &"shield_break"
const SFX_CRASH: StringName = &"enemy_explosion"

## Read by weapons/behaviors/cone.gd to identify drones.
var hover_altitude_nominal: float = HOVER_ALTITUDE_M
var is_flying: bool = true
## Seconds until the next reinforcement call while a target is locked (public for tests/tuning).
var reinforce_timer: float = REINFORCE_INTERVAL_SEC
var reinforcements_called: int = 0

# Host state
var _locked_target: Node3D = null
var _los_ok: bool = false
var _los_timer: float = 0.0
var _laser_cooldown: float = 1.5
var _charge_timer: float = -1.0
var _shots_left: int = 0
var _shot_timer: float = 0.0
var _crashing: bool = false
var _crash_impacted: bool = false
var _crash_source: Node = null
var _orbit_sign: float = 1.0
var _orbit_radius: float = 15.0

# Visual state (all peers)
var _vis_time: float = 0.0
var _rotors: Array[Node3D] = []
var _rotor_speed: float = ROTOR_SPIN_RAD_S
var _spot_pivot: Node3D = null
var _spot_cone: MeshInstance3D = null
var _spot_cone_mesh: CylinderMesh = null
var _spot_pool: MeshInstance3D = null
var _spot_light: SpotLight3D = null
var _gimbal_ring: MeshInstance3D = null
var _rec_label: Label3D = null
var _mat_cone_search: StandardMaterial3D = null
var _mat_cone_lock: StandardMaterial3D = null
var _vis_pitch: float = 0.4
var _vis_len: float = 9.0
var _vis_bank: Vector2 = Vector2.ZERO


func _init() -> void:
	super._init()
	enemy_type = &"spotlight_drone"
	enemy_display_name = "Spotlight Drone"
	max_hp = STAT_MAX_HP
	max_shield = STAT_MAX_SHIELD
	move_speed = STAT_MOVE_SPEED
	preferred_range = 15.0
	bounty_credits = STAT_BOUNTY
	taunt_pool = &"robot_drone"
	default_weakpoint_multiplier = 2.0
	use_gravity = false


func _ready() -> void:
	super._ready()
	add_to_group(&"drones")
	add_to_group(&"flying")
	var iid: int = get_instance_id()
	_orbit_sign = 1.0 if (iid % 2) == 0 else -1.0
	_orbit_radius = lerpf(ORBIT_MIN_M + 2.0, ORBIT_MAX_M - 2.0, float(iid % 7) / 6.0)
	_laser_cooldown = randf_range(1.0, LASER_COOLDOWN_MAX)


# ------------------------------------------------------------------------------
# Visuals (built locally on every peer)
# ------------------------------------------------------------------------------

func _build_visual_fallback() -> Node3D:
	var root: Node3D = RobotMeshBuilderScript.build_valkyrie_drone()
	root.name = "VisualRoot"
	var old_cone: Node = root.find_child("SpotlightCone", true, false)
	if old_cone is Node3D:
		(old_cone as Node3D).visible = false
	for n: Node in root.get_children():
		if n is Node3D and String(n.name).begins_with("Rotor_"):
			_rotors.append(n as Node3D)

	_mat_cone_search = EnemyFXScript.neon_material(Color(COLOR_SEARCH.r, COLOR_SEARCH.g, COLOR_SEARCH.b, 0.10), 1.2, true)
	_mat_cone_lock = EnemyFXScript.neon_material(Color(COLOR_LOCK.r, COLOR_LOCK.g, COLOR_LOCK.b, 0.16), 2.0, true)

	# Spotlight: the pivot sits at the gimbal and the cone extends along the pivot's local -Y.
	var sock: Node3D = root.find_child("Socket_Weakpoint", true, false) as Node3D
	var gimbal_pos: Vector3 = sock.position if sock != null else Vector3(0.0, -0.26, -0.06)
	_spot_pivot = Node3D.new()
	_spot_pivot.name = "SpotPivot"
	_spot_pivot.position = gimbal_pos + Vector3(0.0, -0.06, 0.0)
	root.add_child(_spot_pivot)
	_spot_cone_mesh = CylinderMesh.new()
	_spot_cone_mesh.top_radius = 0.07
	_spot_cone_mesh.bottom_radius = 2.0
	_spot_cone_mesh.height = 9.0
	_spot_cone_mesh.radial_segments = 24
	_spot_cone_mesh.rings = 1
	_spot_cone_mesh.cap_top = false
	_spot_cone_mesh.cap_bottom = false
	_spot_cone = MeshInstance3D.new()
	_spot_cone.name = "SpotCone"
	_spot_cone.mesh = _spot_cone_mesh
	_spot_cone.material_override = _mat_cone_search
	_spot_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spot_cone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_spot_pivot.add_child(_spot_cone)
	# Ground pool: a flat bright disc where the beam lands.
	_spot_pool = MeshInstance3D.new()
	_spot_pool.name = "SpotPool"
	var pool_mesh := CylinderMesh.new()
	pool_mesh.top_radius = 1.0
	pool_mesh.bottom_radius = 1.0
	pool_mesh.height = 0.02
	pool_mesh.radial_segments = 24
	_spot_pool.mesh = pool_mesh
	_spot_pool.material_override = EnemyFXScript.neon_material(Color(COLOR_SEARCH.r, COLOR_SEARCH.g, COLOR_SEARCH.b, 0.22), 1.5, true)
	_spot_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spot_pivot.add_child(_spot_pool)
	_spot_light = SpotLight3D.new()
	_spot_light.name = "SpotLight"
	_spot_light.light_color = COLOR_SEARCH
	_spot_light.light_energy = 6.0
	_spot_light.spot_range = 30.0
	_spot_light.spot_angle = SPOT_HALF_ANGLE_DEG
	_spot_light.shadow_enabled = false
	_spot_light.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)  # SpotLight3D shines along -Z; aim it down local -Y.
	_spot_pivot.add_child(_spot_light)

	# Emissive weakpoint ring around the gimbal.
	_gimbal_ring = MeshInstance3D.new()
	_gimbal_ring.name = "GimbalRing"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.17
	torus.outer_radius = 0.23
	torus.rings = 24
	torus.ring_segments = 8
	_gimbal_ring.mesh = torus
	_gimbal_ring.material_override = EnemyFXScript.neon_material(Color(1.0, 0.25, 0.1), 3.5)
	_gimbal_ring.position = gimbal_pos
	root.add_child(_gimbal_ring)

	# Neon halo under the chassis plus rotor-tip running lights.
	var halo := MeshInstance3D.new()
	halo.name = "NeonHalo"
	var htorus := TorusMesh.new()
	htorus.inner_radius = 0.5
	htorus.outer_radius = 0.54
	htorus.rings = 32
	htorus.ring_segments = 6
	halo.mesh = htorus
	halo.material_override = EnemyFXScript.neon_material(COLOR_NEON, 2.6)
	halo.position = Vector3(0.0, -0.12, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	for r: Node3D in _rotors:
		var tip := MeshInstance3D.new()
		tip.name = "RunLight_%s" % r.name
		var s := SphereMesh.new()
		s.radius = 0.035
		s.height = 0.07
		tip.mesh = s
		var front: bool = r.position.z < 0.0
		tip.material_override = EnemyFXScript.neon_material(Color(1.0, 1.0, 1.0) if front else Color(1.0, 0.1, 0.1), 4.0)
		tip.position = r.position + Vector3(0.0, -0.06, 0.0)
		root.add_child(tip)

	# "CAMPUS CAM" REC tally (original IP).
	_rec_label = Label3D.new()
	_rec_label.name = "RecTally"
	_rec_label.text = "● REC  CAMPUS CAM"
	_rec_label.font_size = 30
	_rec_label.pixel_size = 0.0022
	_rec_label.modulate = Color(1.0, 0.25, 0.2)
	_rec_label.outline_size = 6
	_rec_label.outline_modulate = Color(0.0, 0.0, 0.0)
	_rec_label.position = Vector3(0.0, 0.02, -0.55)
	_rec_label.rotation = Vector3(0.0, deg_to_rad(180.0), 0.0)
	root.add_child(_rec_label)
	_kit_dress(root)
	return root


## Kit detail pass (visual only): PBR repaint, camera eye, antennas, GPS puck, landing skids, decals, damage rig.
## Adds about 7 MeshInstances, all with cached meshes and materials.
func _kit_dress(root: Node3D) -> void:
	var K = preload("res://entities/enemies/EnemyMeshKit.gd")
	var chassis: MeshInstance3D = root.get_node_or_null("ChassisMesh") as MeshInstance3D
	if chassis != null and chassis.mesh != null and chassis.mesh.get_surface_count() >= 2:
		chassis.set_surface_override_material(0, K.mat_paint(Color(0.14, 0.19, 0.29), 0.34, 0.35, true))
	var pod: MeshInstance3D = root.get_node_or_null("GimbalPodMesh") as MeshInstance3D
	if pod != null and pod.mesh != null and pod.mesh.get_surface_count() >= 1:
		pod.set_surface_override_material(0, K.mat_gunmetal())
	# Red surveillance camera eye on the nose.
	K.add_eyes(root, [Vector3(0.0, 0.0, -0.35)], COLOR_LOCK, 0.055)
	# Twin whip antennas with emissive tips, plus a GPS puck on the tail.
	K.mi(root, K.bevel_boxes([
		[Vector3(0.014, 0.22, 0.014), Vector3(-0.17, 0.23, 0.27), 0.004],
		[Vector3(0.014, 0.16, 0.014), Vector3(0.17, 0.20, 0.27), 0.004],
	], "drone_antennas"), K.mat_steel(), Vector3.ZERO, Vector3.ZERO, "Antennas")
	K.mi(root, K.bevel_boxes([
		[Vector3(0.028, 0.028, 0.028), Vector3(-0.17, 0.35, 0.27), 0.008],
		[Vector3(0.028, 0.028, 0.028), Vector3(0.17, 0.29, 0.27), 0.008],
	], "drone_antenna_tips"), K.mat_emissive(COLOR_LOCK, 3.0), Vector3.ZERO, Vector3.ZERO, "AntennaTips")
	K.mi(root, K.bevel_cyl(0.07, 0.035, 16, 0.012), K.mat_paint(Color(0.85, 0.86, 0.84), 0.4, 0.05, true),
			Vector3(0.0, 0.14, 0.3), Vector3.ZERO, "GpsPuck")
	# Landing skids: four struts and two rails (one merged mesh).
	var skid: Array = []
	for sx: float in [-0.27, 0.27]:
		for sz: float in [-0.22, 0.22]:
			skid.append([Vector3(0.022, 0.19, 0.022), Vector3(sx, -0.205, sz), 0.006])
		skid.append([Vector3(0.03, 0.03, 0.66), Vector3(sx, -0.31, 0.0), 0.01])
	K.mi(root, K.bevel_boxes(skid, "drone_skids"), K.mat_gunmetal(), Vector3.ZERO, Vector3.ZERO, "Skids")
	# Decals: underside hazard plate and side serials.
	K.decal(root, "hazard", Vector2(0.34, 0.08), Vector3(0.0, -0.127, 0.25), Vector3(90, 0, 0))
	K.decal_text(root, "SD-07  CAMPUS SAFETY", Vector3(0.262, 0.0, 0.05), Vector3(0, 90, 0), 28,
			Color(0.95, 0.95, 0.9), 0.0016)
	K.decal_text(root, "SD-07  CAMPUS SAFETY", Vector3(-0.262, 0.0, 0.05), Vector3(0, -90, 0), 28,
			Color(0.95, 0.95, 0.9), 0.0016)
	K.add_damage_rig(root, 0.1, 0.3)
	# Readability: enlarge the airframe 1.3x. Only the visual children are scaled; SpotPivot (cone, pool, light),
	# the sockets and the DamageRig are just repositioned so the gimbal, weakpoint and beam stay aligned.
	const VIS_SCALE: float = 1.3
	for c: Node in root.get_children():
		var n3: Node3D = c as Node3D
		if n3 == null or n3.name == &"SpotlightCone":
			continue
		n3.position *= VIS_SCALE
		if n3 is GeometryInstance3D:
			n3.scale *= VIS_SCALE


func _instantiate_visual() -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		if get_node_or_null("VisualRoot") == null:
			visual_root = _build_visual_fallback()
	super._instantiate_visual()


func _setup_archetype_visual_and_weakpoints() -> void:
	if _weakpoint_areas.is_empty():
		register_weakpoint_area(&"Socket_Weakpoint", 0.3, 2.0, "Weakpoint_Gimbal")


func _death_scrap_color() -> Color:
	return COLOR_NEON


## Shared host/client animation driven only by synced state (net_aux, net_flags, velocity).
func _animate(dt: float) -> void:
	if is_dead or not is_finite(dt):
		return
	_vis_time += dt
	var crashed: bool = (net_aux & AUX_CRASH) != 0 or (net_flags & FLAG_EMP) != 0
	_rotor_speed = move_toward(_rotor_speed, 6.0 if crashed else ROTOR_SPIN_RAD_S, 90.0 * dt)
	for i: int in _rotors.size():
		var r: Node3D = _rotors[i]
		if is_instance_valid(r):
			r.rotate_object_local(Vector3.UP, _rotor_speed * dt * (1.0 if (i % 2) == 0 else -1.0))
	if visual_root != null and is_instance_valid(visual_root):
		if crashed:
			visual_root.rotation.z = sin(_vis_time * 9.0) * 0.45
			visual_root.rotation.x = 0.35 + sin(_vis_time * 6.3) * 0.2
		else:
			# Bank into motion; idle bob.
			var local_v: Vector3 = global_transform.basis.inverse() * velocity
			_vis_bank = _vis_bank.lerp(Vector2(clampf(-local_v.z * 0.025, -0.3, 0.3), clampf(-local_v.x * 0.025, -0.3, 0.3)), clampf(dt * 5.0, 0.0, 1.0))
			visual_root.rotation.x = -_vis_bank.x
			visual_root.rotation.z = _vis_bank.y
			visual_root.position.y = sin(_vis_time * 2.2) * 0.06
	_update_spot_visual(dt, crashed)
	if _rec_label != null and is_instance_valid(_rec_label):
		_rec_label.visible = fmod(_vis_time, 1.0) < 0.6


func _update_spot_visual(dt: float, crashed: bool) -> void:
	if _spot_pivot == null or not is_instance_valid(_spot_pivot):
		return
	var locked: bool = (net_aux & AUX_LOCK) != 0
	_spot_pivot.visible = not crashed
	var target_pitch: float
	var target_len: float
	if locked:
		target_pitch = deg_to_rad(float((net_aux >> AUX_PITCH_SHIFT) & AUX_PITCH_MASK) * 2.0)
		target_len = clampf(float((net_aux >> AUX_LEN_SHIFT) & AUX_LEN_MASK), 2.0, 31.0)
	else:
		target_pitch = deg_to_rad(28.0 + sin(_vis_time * 0.9) * 18.0)
		target_len = hover_altitude_nominal / maxf(0.2, cos(target_pitch))
	var k: float = clampf(dt * 10.0, 0.0, 1.0)
	_vis_pitch = lerp_angle(_vis_pitch, target_pitch, k)
	_vis_len = lerpf(_vis_len, target_len, k)
	_apply_spot_shape(_vis_pitch, _vis_len, locked, sin(_vis_time * 0.6) * (0.0 if locked else 0.5))


func _apply_spot_shape(pitch: float, length: float, locked: bool, sweep_yaw: float = 0.0) -> void:
	if _spot_pivot == null or not is_instance_valid(_spot_pivot):
		return
	_spot_pivot.rotation = Vector3(pitch, sweep_yaw, 0.0)
	var len_m: float = clampf(length, 1.0, 32.0)
	var r_end: float = len_m * tan(deg_to_rad(SPOT_HALF_ANGLE_DEG))
	if _spot_cone_mesh != null:
		_spot_cone_mesh.height = len_m
		_spot_cone_mesh.bottom_radius = r_end
	if _spot_cone != null:
		_spot_cone.position = Vector3(0.0, -len_m * 0.5, 0.0)
		_spot_cone.material_override = _mat_cone_lock if locked else _mat_cone_search
	if _spot_pool != null:
		_spot_pool.position = Vector3(0.0, -len_m + 0.05, 0.0)
		_spot_pool.scale = Vector3(r_end, 1.0, r_end)
		var pm: StandardMaterial3D = _spot_pool.material_override as StandardMaterial3D
		var c: Color = COLOR_LOCK if locked else COLOR_SEARCH
		_spot_pool.material_override = EnemyFXScript.neon_material(Color(c.r, c.g, c.b, 0.22), 1.5, true) if pm == null or pm.albedo_color.r != c.r else pm
	if _spot_light != null:
		_spot_light.light_color = COLOR_LOCK if locked else COLOR_SEARCH
		_spot_light.spot_range = len_m + 4.0


func _client_visual_tick(delta: float) -> void:
	_animate(delta)


func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if not is_dead:
		_host_crash_tick()
		var vdt: float = eb_visual_step(delta)  # CPU: cosmetic step throttled by AI LOD (30 Hz mid / 10 Hz far)
		if vdt > 0.0:
			_animate(vdt)


# ------------------------------------------------------------------------------
# Host AI
# ------------------------------------------------------------------------------

func _ai_tick(delta: float, target: Node3D) -> void:
	if _crashing:
		return
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var ground_y: float = _ground_height_below(my_pos)
	_laser_cooldown = maxf(0.0, _laser_cooldown - delta)
	var spd: float = get_effective_move_speed()

	if target == null or not is_instance_valid(target):
		_set_lock(null)
		_cancel_attack()
		velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
		_hold_altitude(ground_y + HOVER_ALTITUDE_M if is_finite(ground_y) else my_pos.y, delta)
		_publish_spot_aux(null)
		return

	var tpos: Vector3 = sanitize_vec3(target.global_position)
	safe_look_at_horizontal(tpos, delta, 6.0)

	# Orbit: hold a ring around the target and drift tangentially.
	var from_t := Vector3(my_pos.x - tpos.x, 0.0, my_pos.z - tpos.z)
	var flat_d: float = from_t.length()
	if flat_d < 0.01:
		from_t = Vector3(1.0, 0.0, 0.0)
		flat_d = 0.01
	var radial: Vector3 = from_t / flat_d
	var tangent: Vector3 = radial.cross(Vector3.UP) * _orbit_sign
	var radial_err: float = clampf((_orbit_radius - flat_d) / 4.0, -1.0, 1.0)
	var desired: Vector3 = (radial * radial_err + tangent * 0.55)
	if desired.length_squared() > 1.0:
		desired = desired.normalized()
	velocity.x = move_toward(velocity.x, desired.x * spd, 16.0 * delta)
	velocity.z = move_toward(velocity.z, desired.z * spd, 16.0 * delta)
	var base_y: float = maxf(ground_y, tpos.y) if is_finite(ground_y) else tpos.y
	_hold_altitude(base_y + HOVER_ALTITUDE_M, delta)

	# LOS (throttled) -> spotlight lock.
	_los_timer -= delta
	if _los_timer <= 0.0:
		_los_timer = LOS_RECHECK_SEC
		_los_ok = has_static_los_to_target(target)
	var dist: float = my_pos.distance_to(tpos)
	if dist <= SPOT_RANGE_M and _los_ok and not is_blinded():
		_set_lock(target)
	else:
		_set_lock(null)

	if _locked_target != null:
		_mark_target(_locked_target)
		reinforce_timer -= delta
		if reinforce_timer <= 0.0:
			if call_reinforcement(_locked_target):
				reinforce_timer = REINFORCE_INTERVAL_SEC
			else:
				reinforce_timer = REINFORCE_RETRY_SEC

	_tick_laser(delta, target, dist)
	_publish_spot_aux(_locked_target)


func _hold_altitude(desired_y: float, delta: float) -> void:
	var err: float = desired_y - global_position.y
	velocity.y = move_toward(velocity.y, clampf(err * 2.5, -7.0, 7.0), 20.0 * delta)


## Host: world-geometry height under pos (layer 1), or NAN.
func _ground_height_below(pos: Vector3) -> float:
	if not is_inside_tree():
		return NAN
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return NAN
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 0.5, 0.0), pos + Vector3(0.0, -60.0, 0.0), 1)
	q.exclude = [get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	return float((hit["position"] as Vector3).y)


func _set_lock(t: Node3D) -> void:
	if t == _locked_target:
		return
	if _locked_target != null and is_instance_valid(_locked_target):
		_unmark_target(_locked_target)
	var was_none: bool = _locked_target == null
	_locked_target = t
	if t != null and was_none:
		reinforce_timer = REINFORCE_INTERVAL_SEC
		net_sfx(SFX_CHARGE, global_position, -8.0)
		try_taunt(&"spot", 0.6, &"robot_drone")


## Host: +30% enemy accuracy on target while lit. Read via meta "spotlight_marked_until" (seconds) and
## "spotlight_accuracy_bonus"; also in group "spotlight_marked".
func _mark_target(t: Node3D) -> void:
	if t == null or not is_instance_valid(t):
		return
	t.set_meta(&"spotlight_marked_until", Time.get_ticks_msec() * 0.001 + MARK_HOLD_SEC)
	t.set_meta(&"spotlight_accuracy_bonus", MARK_ACCURACY_BONUS)
	if not t.is_in_group(&"spotlight_marked"):
		t.add_to_group(&"spotlight_marked")


func _unmark_target(t: Node3D) -> void:
	if t == null or not is_instance_valid(t):
		return
	# Leave the timestamp to expire naturally (another drone may also be lighting this player).
	if t.is_in_group(&"spotlight_marked"):
		var until: Variant = t.get_meta(&"spotlight_marked_until", 0.0)
		if not ((until is float or until is int) and float(until) > Time.get_ticks_msec() * 0.001 + 0.05):
			t.remove_from_group(&"spotlight_marked")


static func is_target_marked(t: Node) -> bool:
	if t == null or not is_instance_valid(t) or not t.has_meta(&"spotlight_marked_until"):
		return false
	var until: Variant = t.get_meta(&"spotlight_marked_until")
	return (until is float or until is int) and float(until) > Time.get_ticks_msec() * 0.001


## Host: request one reinforcement Delivery Bot near the marked target via EnemyService (respects caps).
func call_reinforcement(t: Node3D) -> bool:
	if not is_net_authority() or not is_inside_tree():
		return false
	var svc: Node = get_tree().get_first_node_in_group(&"enemy_spawn_api")
	if svc == null:
		svc = get_tree().get_first_node_in_group(&"enemy_service")
	if svc == null or not svc.has_method(&"spawn_enemy"):
		return false
	var anchor: Vector3 = sanitize_vec3(t.global_position) if (t != null and is_instance_valid(t)) else sanitize_vec3(global_position)
	var away := Vector3(global_position.x - anchor.x, 0.0, global_position.z - anchor.z)
	if away.length_squared() < 0.01:
		away = Vector3(0.0, 0.0, 1.0)
	away = away.normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var spawn_pos: Vector3 = anchor + away * randf_range(12.0, 16.0) + Vector3(0.0, 0.5, 0.0)
	# Prefer a drop point with a clear line to the anchor and ground under it (no spawning behind
	# walls / off ledges); the bot re-paths around anything left via EnemyBase._repath_toward.
	for attempt: int in 6:
		var cand: Vector3 = anchor + away.rotated(Vector3.UP, float(attempt) * 1.05) * randf_range(10.0, 16.0) + Vector3(0.0, 0.5, 0.0)
		var gy: float = _ground_height_below(cand + Vector3(0.0, 3.0, 0.0))
		if is_nan(gy) or absf(gy - anchor.y) > 4.0:
			continue
		cand.y = gy + 0.5
		if _segment_clear(cand + Vector3(0.0, 0.6, 0.0), anchor + Vector3(0.0, 0.9, 0.0)):
			spawn_pos = cand
			break
	var spawned: Variant = svc.call(&"spawn_enemy", REINFORCE_TYPE, spawn_pos, {})
	if not (spawned is Node) or not is_instance_valid(spawned):
		return false
	reinforcements_called += 1
	telegraph_circle(Vector3(spawn_pos.x, anchor.y + 0.05, spawn_pos.z), 1.4, 0.9, Color(1.0, 0.55, 0.1))
	try_taunt(&"attack", 1.0, &"robot_drone")
	if t != null and is_instance_valid(t) and spawned.has_method(&"alert_to"):
		spawned.call(&"alert_to", anchor)
	return true


func _tick_laser(delta: float, target: Node3D, dist: float) -> void:
	if _shots_left > 0:
		_shot_timer -= delta
		if _shot_timer <= 0.0:
			_fire_laser(target)
			_shots_left -= 1
			_shot_timer = LASER_GAP_SEC
			if _shots_left <= 0:
				_laser_cooldown = randf_range(LASER_COOLDOWN_MIN, LASER_COOLDOWN_MAX)
		return
	if _charge_timer >= 0.0:
		_charge_timer -= delta
		if _charge_timer <= 0.0:
			_charge_timer = -1.0
			net_aux &= ~AUX_CHARGE
			_shots_left = LASER_SHOTS
			_shot_timer = 0.0
		return
	if _laser_cooldown <= 0.0 and _los_ok and dist <= LASER_RANGE_M and not is_blinded():
		_charge_timer = LASER_CHARGE_SEC
		net_aux |= AUX_CHARGE
		set_ai_state(AIState.ATTACK, LASER_CHARGE_SEC + LASER_SHOTS * LASER_GAP_SEC)
		var from: Vector3 = get_muzzle_position()
		telegraph_line(from, sanitize_vec3(target.global_position) + Vector3(0.0, 1.0, 0.0), LASER_CHARGE_SEC, COLOR_LASER, 0.03)
		net_sfx(SFX_CHARGE, from, -4.0)


func _cancel_attack() -> void:
	_charge_timer = -1.0
	_shots_left = 0
	net_aux &= ~AUX_CHARGE


## Host: one hitscan laser bolt (6 dmg). Spread shrinks 1/1.3 on a spotlight-marked target.
func _fire_laser(target: Node3D) -> Node:
	if target == null or not is_instance_valid(target):
		return null
	var from: Vector3 = get_muzzle_position()
	var aim: Vector3 = sanitize_vec3(target.global_position) + Vector3(0.0, 1.0, 0.0)
	var dir: Vector3 = safe_direction_to(from, aim)
	if dir.length_squared() < 0.01:
		return null
	var spread: float = LASER_SPREAD_RAD * get_accuracy_spread_scale(target)
	dir = dir.rotated(Vector3.UP, randf_range(-spread, spread))
	var side: Vector3 = dir.cross(Vector3.UP)
	if side.length_squared() > 0.0001:
		dir = dir.rotated(side.normalized(), randf_range(-spread, spread))
	var to: Vector3 = from + dir.normalized() * (from.distance_to(aim) + 3.0)
	net_sfx(SFX_LASER, from, -6.0)
	return fire_hitscan(from, to, LASER_DAMAGE, {"color": COLOR_LASER, "width": 0.04, "dmg_type": &"energy"})


## 1/(1+bonus) when the target is spotlight-marked (GDD §3: +30% accuracy). Local until EnemyBase offers one.
func get_accuracy_spread_scale(target: Node) -> float:
	return 1.0 / (1.0 + MARK_ACCURACY_BONUS) if is_target_marked(target) else 1.0


func _publish_spot_aux(t: Node3D) -> void:
	var flags: int = net_aux & (AUX_CRASH | AUX_CHARGE)
	if t == null or not is_instance_valid(t) or _crashing:
		net_aux = flags
		return
	var from: Vector3 = global_position + Vector3(0.0, -0.32, 0.0)
	var aim: Vector3 = sanitize_vec3(t.global_position) + Vector3(0.0, 0.1, 0.0)
	var d: Vector3 = aim - from
	var drop: float = maxf(0.05, -d.y)
	var horiz: float = Vector2(d.x, d.z).length()
	var pitch_deg: float = clampf(rad_to_deg(atan2(horiz, drop)), 0.0, 120.0)
	var pq: int = clampi(int(round(pitch_deg / 2.0)), 0, AUX_PITCH_MASK)
	var lq: int = clampi(int(round(d.length())), 1, AUX_LEN_MASK)
	net_aux = flags | AUX_LOCK | (pq << AUX_PITCH_SHIFT) | (lq << AUX_LEN_SHIFT)


# ------------------------------------------------------------------------------
# EMP crash
# ------------------------------------------------------------------------------

func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	if not is_net_authority() or is_dead:
		return
	if shield > 0.0:
		shield = 0.0
		net_sfx(SFX_SHIELD_BREAK, global_position, 0.0)
	_set_lock(null)
	_cancel_attack()
	_crashing = true
	_crash_impacted = false
	_crash_source = source
	use_gravity = true
	velocity.y = minf(velocity.y, -2.0)
	net_aux = AUX_CRASH
	set_ai_state(AIState.STUNNED, maxf(0.1, duration_sec))


func is_crashing() -> bool:
	return _crashing or (net_aux & AUX_CRASH) != 0


func _host_crash_tick() -> void:
	if not _crashing:
		return
	if not _crash_impacted and is_on_floor():
		_crash_impacted = true
		var p: Vector3 = sanitize_vec3(global_position)
		explode_at(p + Vector3(0.0, 0.2, 0.0), 1.2, 0.0, &"kinetic", Color(0.4, 0.9, 1.0))
		net_sfx(SFX_CRASH, p, -4.0)
		var src: Node = _crash_source if (_crash_source != null and is_instance_valid(_crash_source)) else null
		apply_damage(CRASH_IMPACT_DAMAGE, p, src, &"kinetic", false)
		if is_dead:
			return
	if not is_emp_stunned():
		_crashing = false
		use_gravity = false
		net_aux &= ~AUX_CRASH
		_laser_cooldown = maxf(_laser_cooldown, 1.0)


func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	if _locked_target != null and is_instance_valid(_locked_target):
		_unmark_target(_locked_target)
	_locked_target = null
	if visual_root != null and is_instance_valid(visual_root) and _spot_pivot != null and is_instance_valid(_spot_pivot):
		_spot_pivot.visible = false


func _on_death_presented(was_weakpoint_kill: bool) -> void:
	if _spot_pivot != null and is_instance_valid(_spot_pivot):
		_spot_pivot.visible = false


# ------------------------------------------------------------------------------
# Debug / screenshots
# ------------------------------------------------------------------------------

## Signature pose: red lock cone down onto a target ~6 m ahead and below, plus the laser charge line.
func debug_showcase() -> void:
	var pitch_deg: float = 40.0
	var length: float = 9.0
	net_aux = AUX_LOCK | AUX_CHARGE | (int(pitch_deg / 2.0) << AUX_PITCH_SHIFT) | (int(length) << AUX_LEN_SHIFT)
	_vis_pitch = deg_to_rad(pitch_deg)
	_vis_len = length
	_apply_spot_shape(_vis_pitch, _vis_len, true)
	if is_net_authority() and is_inside_tree():
		var from: Vector3 = get_muzzle_position()
		var to: Vector3 = global_position + global_transform.basis * Vector3(0.0, -length * cos(_vis_pitch), -length * sin(_vis_pitch))
		telegraph_line(from, to, 30.0, COLOR_LASER, 0.03)
