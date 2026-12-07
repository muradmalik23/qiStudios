class_name StarshipEnforcer
extends "res://entities/enemies/EnemyBase.gd"
## "Rogue Delivery Bot" (registry id: delivery_bot), GDD §3.
## A six-wheeled sidewalk courier that went off-route. It runs in packs of 3-6, flanks, and fires 8-damage pellet bursts.
## Below 15% HP it goes "express": it locks the nearest player, flashes and beeps, rushes them, and self-destructs
## (60 dmg, 3 m radius). Weakpoint: the emissive orange safety flag (2x).
## Server-authoritative: AI runs only on the host (_ai_tick). Clients animate from synced velocity plus net_aux bits.

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")
const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")
const KitScript = preload("res://entities/enemies/EnemyMeshKit.gd")

# --- GDD §3 stats
const STAT_MAX_HP: float = 90.0
const STAT_MAX_SHIELD: float = 0.0
const STAT_MOVE_SPEED: float = 8.5
const STAT_BOUNTY: int = 10
const PELLET_DAMAGE: float = 8.0
const PELLET_SPEED: float = 46.0
const PELLET_SPREAD_RAD: float = 0.035
const BURST_COUNT: int = 3
const BURST_GAP_SEC: float = 0.14
const BURST_COOLDOWN_MIN: float = 1.5
const BURST_COOLDOWN_MAX: float = 2.3
const ATTACK_RANGE_M: float = 24.0
const FLANK_RANGE_M: float = 9.0
const SEPARATION_RADIUS_M: float = 2.6

# --- Self-destruct ("express delivery")
const KAMIKAZE_HP_RATIO: float = 0.15
const BLAST_DAMAGE: float = 60.0
const BLAST_RADIUS_M: float = 3.0
const BLAST_FALLOFF_MIN: float = 0.5
const KAMIKAZE_FUSE_SEC: float = 3.5
const KAMIKAZE_TRIGGER_DIST_M: float = 1.6
const KAMIKAZE_SPEED_MULT: float = 1.45
const BEEP_SFX: StringName = &"enemy_laser_charge"  # TODO(audio): swap to &"delivery_beep" once registered.
const BLAST_SFX: StringName = &"enemy_explosion"
const SHOOT_SFX: StringName = &"enemy_shoot"

# --- net_aux bits (synced to clients)
const AUX_KAMIKAZE: int = 1
const AUX_FIRING: int = 2

const WHEEL_RADIUS_M: float = 0.13
const COLOR_FLAG := Color(1.0, 0.42, 0.04)
const COLOR_NEON := Color(0.15, 0.95, 1.0)
const COLOR_ALARM := Color(1.0, 0.08, 0.05)
const COLOR_PELLET := Color(1.0, 0.55, 0.12)

# Host state
var _burst_left: int = 0
var _burst_timer: float = 0.0
var _burst_cooldown: float = 1.0
var _kamikaze: bool = false
var _detonated: bool = false
var _fuse: float = 0.0
var _beep_timer: float = 0.0
var _last_attacker: Node = null
var _flank_sign: float = 1.0
var _flank_angle: float = 0.9

# Visual state (all peers)
var _vis_time: float = 0.0
var _kami_vis_time: float = 0.0
var _wheels: Array[Node3D] = []
var _flag_pivot: Node3D = null
var _beacon: MeshInstance3D = null
var _neon_meshes: Array[MeshInstance3D] = []
var _alarm_light: OmniLight3D = null
var _mat_neon: StandardMaterial3D = null
var _mat_alarm: StandardMaterial3D = null
var _mat_alarm_off: StandardMaterial3D = null
var _mat_beacon_idle: StandardMaterial3D = null
var _blink_on: bool = false
var _kit_antenna: Node3D = null
var _kit_anim_ok: bool = true
var _kit_anim_t: float = 0.0


func _init() -> void:
	super._init()
	enemy_type = &"delivery_bot"
	enemy_display_name = "Rogue Delivery Bot"
	max_hp = STAT_MAX_HP
	max_shield = STAT_MAX_SHIELD
	move_speed = STAT_MOVE_SPEED
	preferred_range = FLANK_RANGE_M
	bounty_credits = STAT_BOUNTY
	taunt_pool = &"robot_delivery"
	default_weakpoint_multiplier = 2.0
	use_gravity = true


func _ready() -> void:
	super._ready()
	add_to_group(&"delivery_bots")
	var iid: int = get_instance_id()
	_flank_sign = 1.0 if (iid % 2) == 0 else -1.0
	_flank_angle = deg_to_rad(35.0 + float(iid % 5) * 9.0)
	_burst_cooldown = randf_range(0.6, BURST_COOLDOWN_MAX)


# ------------------------------------------------------------------------------
# Visuals (built locally on every peer)
# ------------------------------------------------------------------------------

func _build_visual_fallback() -> Node3D:
	var root: Node3D = RobotMeshBuilderScript.build_star_stalker()
	root.name = "VisualRoot"
	_mat_neon = EnemyFXScript.neon_material(COLOR_NEON, 2.6)
	_mat_alarm = EnemyFXScript.neon_material(COLOR_ALARM, 6.0)
	_mat_alarm_off = EnemyFXScript.neon_material(Color(0.25, 0.03, 0.02), 0.6)
	_mat_beacon_idle = EnemyFXScript.neon_material(Color(1.0, 0.7, 0.15), 2.0)

	# Safety flag (weakpoint): a whip pole plus an emissive orange pennant, mounted at Socket_Weakpoint.
	var sock: Node3D = root.find_child("Socket_Weakpoint", true, false) as Node3D
	if sock != null:
		# Raise the socket so the flag clears the lidar pod. Hide the builder's stock weakpoint orb so the pennant
		# is the one readable weakpoint. The 0.3 m weakpoint area follows the socket.
		sock.position.y += 0.28
		for c: Node in sock.get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).visible = false
	var flag_base: Vector3 = sock.position if sock != null else Vector3(0.0, 1.62, 0.26)
	var pole := MeshInstance3D.new()
	pole.name = "FlagPole"
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.012
	pole_mesh.bottom_radius = 0.016
	pole_mesh.height = 1.3
	pole.mesh = pole_mesh
	pole.material_override = EnemyFXScript.hull_material(Color(0.12, 0.12, 0.14), 0.4, 0.5)
	pole.position = Vector3(flag_base.x, flag_base.y - 0.43, flag_base.z)
	root.add_child(pole)

	_flag_pivot = Node3D.new()
	_flag_pivot.name = "FlagPivot"
	_flag_pivot.position = Vector3(flag_base.x, flag_base.y + 0.13, flag_base.z)
	root.add_child(_flag_pivot)
	var flag := MeshInstance3D.new()
	flag.name = "FlagMesh"
	var flag_mesh := BoxMesh.new()
	flag_mesh.size = Vector3(0.015, 0.14, 0.26)
	flag.mesh = flag_mesh
	flag.material_override = EnemyFXScript.neon_material(COLOR_FLAG, 3.2)
	flag.position = Vector3(0.0, 0.0, 0.14)
	_flag_pivot.add_child(flag)

	# Neon underglow skirt and lid seam lights: the cyberpunk accent.
	var skirt := MeshInstance3D.new()
	skirt.name = "NeonSkirt"
	var skirt_mesh := BoxMesh.new()
	skirt_mesh.size = Vector3(0.58, 0.025, 0.86)
	skirt.mesh = skirt_mesh
	skirt.material_override = _mat_neon
	skirt.position = Vector3(0.0, 0.2, 0.0)
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(skirt)
	_neon_meshes.append(skirt)
	for side: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		strip.name = "NeonStrip_%s" % ("L" if side < 0.0 else "R")
		var strip_mesh := BoxMesh.new()
		strip_mesh.size = Vector3(0.02, 0.025, 0.62)
		strip.mesh = strip_mesh
		strip.material_override = _mat_neon
		strip.position = Vector3(0.29 * side, 0.52, 0.0)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(strip)
		_neon_meshes.append(strip)

	# Rooftop hazard beacon: it strobes red during the self-destruct.
	_beacon = MeshInstance3D.new()
	_beacon.name = "Beacon"
	var bmesh := SphereMesh.new()
	bmesh.radius = 0.06
	bmesh.height = 0.09
	_beacon.mesh = bmesh
	_beacon.material_override = _mat_beacon_idle
	_beacon.position = Vector3(0.0, 0.66, -0.12)
	root.add_child(_beacon)

	# Witty decals (original IP).
	for side2: float in [-1.0, 1.0]:
		var label := Label3D.new()
		label.name = "Decal_%s" % ("L" if side2 < 0.0 else "R")
		label.text = "CAMPUS EATS\n★ 1.0 · LATE AGAIN"
		label.font_size = 24
		label.pixel_size = 0.0025
		label.modulate = Color(1.0, 0.85, 0.35)
		label.outline_size = 6
		label.outline_modulate = Color(0.05, 0.02, 0.0)
		label.double_sided = false
		label.position = Vector3(0.302 * side2, 0.34, 0.02)
		label.rotation = Vector3(0.0, deg_to_rad(90.0) * side2, 0.0)
		root.add_child(label)

	_alarm_light = OmniLight3D.new()
	_alarm_light.name = "AlarmLight"
	_alarm_light.light_color = COLOR_ALARM
	_alarm_light.omni_range = 3.5
	_alarm_light.light_energy = 0.0
	_alarm_light.visible = false
	_alarm_light.position = Vector3(0.0, 0.8, 0.0)
	root.add_child(_alarm_light)

	var wheels_root: Node = root.find_child("Wheels", true, false)
	if wheels_root != null:
		for w: Node in wheels_root.get_children():
			if w is Node3D:
				_wheels.append(w as Node3D)
	_kit_dress(root)
	return root


## Kit detail pass: PBR repaint, beveled secondary detail, decals, eyes, antenna and damage rig.
## Adds about 9 MeshInstances, all with cached meshes and materials.
func _kit_dress(root: Node3D) -> void:
	var K = KitScript
	# Repaint the carbon tub as a glossy off-white courier shell, so the silhouette reads on dark asphalt.
	var hull: MeshInstance3D = root.get_node_or_null("HullMesh") as MeshInstance3D
	if hull != null and hull.mesh != null and hull.mesh.get_surface_count() >= 2:
		hull.set_surface_override_material(0, K.mat_paint(Color(0.86, 0.87, 0.84), 0.36, 0.08, true))
		hull.set_surface_override_material(1, K.mat_paint(COLOR_FLAG, 0.4, 0.15, true))
	var mast: MeshInstance3D = root.get_node_or_null("LidarMastMesh") as MeshInstance3D
	if mast != null and mast.mesh != null and mast.mesh.get_surface_count() >= 2:
		mast.set_surface_override_material(1, K.mat_gunmetal())
	# Swap primitive pole/skirt/strips for beveled meshes so edges catch highlights.
	var pole: MeshInstance3D = root.get_node_or_null("FlagPole") as MeshInstance3D
	if pole != null:
		pole.mesh = K.bevel_cyl(0.016, 1.3, 8, 0.004)
		pole.material_override = K.mat_steel()
	var skirt: MeshInstance3D = root.get_node_or_null("NeonSkirt") as MeshInstance3D
	if skirt != null:
		skirt.mesh = K.bevel_box(Vector3(0.58, 0.025, 0.86), 0.008)
	for sn: String in ["NeonStrip_L", "NeonStrip_R"]:
		var s: MeshInstance3D = root.get_node_or_null(sn) as MeshInstance3D
		if s != null:
			s.mesh = K.bevel_box(Vector3(0.02, 0.025, 0.62), 0.006)
	# Gunmetal bumpers with rubber nose pads (one merged mesh each).
	K.mi(root, K.bevel_boxes([
		[Vector3(0.5, 0.07, 0.05), Vector3(0, 0.16, -0.445), 0.02],
		[Vector3(0.5, 0.07, 0.05), Vector3(0, 0.16, 0.445), 0.02],
	], "dbot_bumpers"), K.mat_gunmetal(), Vector3.ZERO, Vector3.ZERO, "Bumpers")
	K.mi(root, K.bevel_boxes([
		[Vector3(0.08, 0.05, 0.03), Vector3(-0.19, 0.16, -0.475), 0.012],
		[Vector3(0.08, 0.05, 0.03), Vector3(0.19, 0.16, -0.475), 0.012],
	], "dbot_pads"), K.mat_rubber(), Vector3.ZERO, Vector3.ZERO, "BumperPads")
	# Wheel hubs: brass caps on the outer face of every wheel (one merged mesh).
	var hub_parts: Array = []
	for hx: float in [-0.40, 0.40]:
		for hz: float in [-0.28, 0.0, 0.28]:
			hub_parts.append([Vector3(0.012, 0.09, 0.09), Vector3(hx, 0.13, hz), 0.01])
	K.mi(root, K.bevel_boxes(hub_parts, "dbot_hubs"), K.mat_brass(), Vector3.ZERO, Vector3.ZERO, "WheelHubs")
	# Twin cyan sensor eyes in the visor slit (single soft light).
	K.add_eyes(root, [Vector3(-0.085, 0.44, -0.445), Vector3(0.085, 0.44, -0.445)], COLOR_NEON, 0.028,
			Vector3(0, 0, -1), true, false)
	# Whip antenna with emissive tip on a pivot (sways in _animate).
	_kit_antenna = Node3D.new()
	_kit_antenna.name = "AntennaPivot"
	_kit_antenna.position = Vector3(-0.2, 0.6, 0.3)
	root.add_child(_kit_antenna)
	K.mi(_kit_antenna, K.bevel_cyl(0.006, 0.42, 6, 0.002), K.mat_steel(), Vector3(0, 0.21, 0), Vector3.ZERO, "AntennaWhip")
	K.mi(_kit_antenna, K.bevel_box(Vector3(0.026, 0.026, 0.026), 0.008), K.mat_emissive(COLOR_ALARM, 3.0),
			Vector3(0, 0.43, 0), Vector3.ZERO, "AntennaTip")
	# Decals: rear hazard band, parking-ticket stencil and serial.
	K.decal(root, "hazard", Vector2(0.46, 0.05), Vector3(0, 0.228, 0.4235))
	K.decal_text(root, "PURDUE PARKING\nPERMIT EXPIRED", Vector3(0, 0.5, 0.36), Vector3(-35, 0, 0), 32,
			Color(0.1, 0.1, 0.12), 0.0018)
	K.decal_text(root, "UNIT 0451", Vector3(0.0, 0.565, -0.30), Vector3(-90, 0, 0), 28,
			Color(0.1, 0.1, 0.12), 0.0018)
	K.add_damage_rig(root, 0.7, 0.25)


func _instantiate_visual() -> void:
	# Always use our procedural courier, never a stale AssetRegistry mapping.
	if visual_root == null or not is_instance_valid(visual_root):
		if get_node_or_null("VisualRoot") == null:
			visual_root = _build_visual_fallback()
	super._instantiate_visual()


func _setup_archetype_visual_and_weakpoints() -> void:
	if _weakpoint_areas.is_empty():
		register_weakpoint_area(&"Socket_Weakpoint", 0.3, 2.0, "Weakpoint_Flag")


func _animate(dt: float) -> void:
	if is_dead or not is_finite(dt):
		return
	_vis_time += dt
	# Wheels roll according to the signed forward speed.
	var fwd: Vector3 = -global_transform.basis.z
	var flat_v := Vector3(velocity.x, 0.0, velocity.z)
	var spd: float = flat_v.dot(Vector3(fwd.x, 0.0, fwd.z).normalized()) if fwd.length_squared() > 0.001 else flat_v.length()
	var spin: float = (spd / WHEEL_RADIUS_M) * dt
	for w: Node3D in _wheels:
		if is_instance_valid(w):
			w.rotate_object_local(Vector3.RIGHT, -spin)
	if _flag_pivot != null and is_instance_valid(_flag_pivot):
		var flutter: float = 0.18 + clampf(flat_v.length() / STAT_MOVE_SPEED, 0.0, 1.5) * 0.25
		_flag_pivot.rotation.y = sin(_vis_time * 7.0) * flutter
		_flag_pivot.rotation.x = sin(_vis_time * 11.0) * 0.05
	_kit_anim_t -= dt
	if _kit_anim_t <= 0.0:
		_kit_anim_t = 0.25
		_kit_anim_ok = preload("res://entities/enemies/EnemyMeshKit.gd").should_animate(self)
	if _kit_antenna != null and _kit_anim_ok:
		_kit_antenna.rotation.x = sin(_vis_time * 5.3) * 0.09 - clampf(flat_v.length() / STAT_MOVE_SPEED, 0.0, 1.0) * 0.25
		_kit_antenna.rotation.z = sin(_vis_time * 3.7 + 1.1) * 0.07
	var kami: bool = (net_aux & AUX_KAMIKAZE) != 0
	if kami:
		_kami_vis_time += dt
		var hz: float = lerpf(3.0, 11.0, clampf(_kami_vis_time / KAMIKAZE_FUSE_SEC, 0.0, 1.0))
		_set_alarm_blink(fmod(_kami_vis_time * hz, 1.0) < 0.5)
	elif _kami_vis_time > 0.0 or _blink_on:
		_kami_vis_time = 0.0
		_set_alarm_visual_idle()


func _set_alarm_blink(on: bool) -> void:
	_blink_on = on
	var m: StandardMaterial3D = _mat_alarm if on else _mat_alarm_off
	for mi: MeshInstance3D in _neon_meshes:
		if is_instance_valid(mi):
			mi.material_override = m
	if _beacon != null and is_instance_valid(_beacon):
		_beacon.material_override = m
		_beacon.scale = Vector3.ONE * (1.6 if on else 1.0)
	if _alarm_light != null and is_instance_valid(_alarm_light):
		_alarm_light.visible = true
		_alarm_light.light_energy = 3.0 if on else 0.2


func _set_alarm_visual_idle() -> void:
	_blink_on = false
	for mi: MeshInstance3D in _neon_meshes:
		if is_instance_valid(mi):
			mi.material_override = _mat_neon
	if _beacon != null and is_instance_valid(_beacon):
		_beacon.material_override = _mat_beacon_idle
		_beacon.scale = Vector3.ONE
	if _alarm_light != null and is_instance_valid(_alarm_light):
		_alarm_light.visible = false


func _client_visual_tick(delta: float) -> void:
	_animate(delta)


func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	var vdt: float = eb_visual_step(delta)  # CPU: cosmetic step throttled by AI LOD (30 Hz mid / 10 Hz far)
	if vdt > 0.0:
		_animate(vdt)


func _death_scrap_color() -> Color:
	return COLOR_FLAG


# ------------------------------------------------------------------------------
# Host AI
# ------------------------------------------------------------------------------

func _ai_tick(delta: float, target: Node3D) -> void:
	if _kamikaze:
		_tick_kamikaze(delta)
		return
	_burst_cooldown = maxf(0.0, _burst_cooldown - delta)
	if target == null or not is_instance_valid(target):
		_burst_left = 0
		net_aux &= ~AUX_FIRING
		super._ai_tick(delta, target)
		return

	var my_pos: Vector3 = sanitize_vec3(global_position)
	var tpos: Vector3 = sanitize_vec3(target.global_position)
	safe_look_at_horizontal(tpos, delta, 9.0)

	# Flank: hold an angled slot around the target so packs spread out instead of trailing in a line.
	var from_t := Vector3(my_pos.x - tpos.x, 0.0, my_pos.z - tpos.z)
	if from_t.length_squared() < 0.01:
		from_t = Vector3(_flank_sign, 0.0, 0.0)
	var slot_dir: Vector3 = from_t.normalized().rotated(Vector3.UP, _flank_angle * _flank_sign * 0.5)
	var slot: Vector3 = tpos + slot_dir * FLANK_RANGE_M
	var to_slot := Vector3(slot.x - my_pos.x, 0.0, slot.z - my_pos.z)
	var desired := Vector3.ZERO
	if to_slot.length() > 0.8:
		desired = to_slot.normalized()
	desired += _separation_vector(my_pos) * 1.4
	if desired.length_squared() > 1.0:
		desired = desired.normalized()
	var spd: float = get_effective_move_speed()
	velocity.x = move_toward(velocity.x, desired.x * spd, 24.0 * delta)
	velocity.z = move_toward(velocity.z, desired.z * spd, 24.0 * delta)

	# Pellet bursts.
	var dist: float = my_pos.distance_to(tpos)
	if _burst_left > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_fire_pellet(target)
			_burst_left -= 1
			_burst_timer = BURST_GAP_SEC
			if _burst_left <= 0:
				net_aux &= ~AUX_FIRING
				_burst_cooldown = randf_range(BURST_COOLDOWN_MIN, BURST_COOLDOWN_MAX)
	elif _burst_cooldown <= 0.0 and dist <= ATTACK_RANGE_M and not is_blinded() and has_static_los_to_target(target):
		_burst_left = BURST_COUNT
		_burst_timer = 0.0
		net_aux |= AUX_FIRING
		set_ai_state(AIState.ATTACK, 0.6)
		try_taunt(&"attack", 0.15)


func _separation_vector(my_pos: Vector3) -> Vector3:
	var push := Vector3.ZERO
	if not is_inside_tree():
		return push
	# CPU: shared EnemyBase spatial grid instead of a "delivery_bots" group scan.
	for n: Node in eb_nearby_enemies(my_pos, SEPARATION_RADIUS_M, _se_nb, self):
		if not n.is_in_group(&"delivery_bots"):
			continue
		if "is_dead" in n and _as_bool(n.get("is_dead")):
			continue
		var d := Vector3(my_pos.x - (n as Node3D).global_position.x, 0.0, my_pos.z - (n as Node3D).global_position.z)
		var l: float = d.length()
		if l > 0.001 and l < SEPARATION_RADIUS_M:
			push += d / l * (1.0 - l / SEPARATION_RADIUS_M)
	return push


var _se_nb: Array = []


## Host: one pellet toward the target's chest with light spread.
func _fire_pellet(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	var from: Vector3 = get_muzzle_position()
	var aim: Vector3 = sanitize_vec3(target.global_position) + Vector3(0.0, 1.0, 0.0)
	var dir: Vector3 = safe_direction_to(from, aim)
	if dir.length_squared() < 0.01:
		return
	var spread: float = PELLET_SPREAD_RAD * get_accuracy_spread_scale(target)
	dir = dir.rotated(Vector3.UP, randf_range(-spread, spread))
	var side: Vector3 = dir.cross(Vector3.UP)
	if side.length_squared() > 0.0001:
		dir = dir.rotated(side.normalized(), randf_range(-spread, spread) * 0.6)
	fire_projectile(from, dir.normalized() * PELLET_SPEED, PELLET_DAMAGE, {
		"color": COLOR_PELLET, "kind": &"bolt", "size": 0.55, "dmg_type": &"kinetic", "life": 1.4,
	})
	net_sfx(SHOOT_SFX, from, -6.0)


## Spread scale for shots at a target: inherited from EnemyBase.get_accuracy_spread_scale (Spotlight mark gives +30% accuracy).


# ------------------------------------------------------------------------------
# Self-destruct
# ------------------------------------------------------------------------------

func _on_damaged(actual_damage: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> void:
	if not is_net_authority():
		return
	if source != null and is_instance_valid(source) and source != self:
		_last_attacker = source
	if not _kamikaze and not is_dead and hp > 0.0 and get_hp_ratio() < KAMIKAZE_HP_RATIO:
		start_kamikaze()


## Host: enter the "express delivery" self-destruct run. Idempotent.
func start_kamikaze() -> void:
	if _kamikaze or is_dead or not is_net_authority():
		return
	_kamikaze = true
	_fuse = KAMIKAZE_FUSE_SEC
	_beep_timer = 0.0
	_burst_left = 0
	net_aux = (net_aux | AUX_KAMIKAZE) & ~AUX_FIRING
	set_ai_state(AIState.SPECIAL)
	try_taunt(&"attack", 1.0, &"robot_delivery")


func is_kamikaze() -> bool:
	return _kamikaze or (net_aux & AUX_KAMIKAZE) != 0


var _kami_victim: Node3D = null
var _kami_los_timer: float = 0.0


## Host: pick the rush victim. Prefer the currently acquired target. Otherwise take the nearest player in line of
## sight. Never home on someone behind a wall. LOS is re-checked every 0.2 s, not every frame.
func _pick_kamikaze_victim(delta: float) -> Node3D:
	_kami_los_timer -= delta
	if _kami_victim != null and (not is_instance_valid(_kami_victim) or _node_is_dead(_kami_victim)):
		_kami_victim = null
	if _kami_victim != null and _kami_los_timer > 0.0:
		return _kami_victim
	_kami_los_timer = 0.2
	var cand: Node3D = null
	if _current_target != null and is_instance_valid(_current_target) and not _node_is_dead(_current_target) \
			and has_static_los_to_target(_current_target):
		cand = _current_target
	else:
		var best_d: float = 60.0
		var my: Vector3 = sanitize_vec3(global_position)
		for p: Node3D in get_target_players():
			if p == null or not is_instance_valid(p) or _node_is_dead(p):
				continue
			var d: float = my.distance_to(sanitize_vec3(p.global_position))
			if d < best_d and has_static_los_to_target(p):
				best_d = d
				cand = p
	_kami_victim = cand
	return _kami_victim


func _tick_kamikaze(delta: float) -> void:
	if _detonated or is_dead:
		return
	_fuse -= delta
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var victim: Node3D = _pick_kamikaze_victim(delta)
	if victim != null and is_instance_valid(victim):
		var vpos: Vector3 = sanitize_vec3(victim.global_position)
		safe_look_at_horizontal(vpos, delta, 14.0)
		var dir: Vector3 = safe_direction_to(Vector3(my_pos.x, 0.0, my_pos.z), Vector3(vpos.x, 0.0, vpos.z))
		var spd: float = get_effective_move_speed() * KAMIKAZE_SPEED_MULT
		velocity.x = move_toward(velocity.x, dir.x * spd, 40.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * spd, 40.0 * delta)
		if Vector2(vpos.x - my_pos.x, vpos.z - my_pos.z).length() <= KAMIKAZE_TRIGGER_DIST_M:
			detonate()
			return
	else:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	# Beep + blast-radius telegraph speed up as the fuse burns down.
	_beep_timer -= delta
	if _beep_timer <= 0.0:
		var interval: float = lerpf(0.16, 0.55, clampf(_fuse / KAMIKAZE_FUSE_SEC, 0.0, 1.0))
		_beep_timer = interval
		net_sfx(BEEP_SFX, my_pos, -2.0)
		telegraph_circle(my_pos + Vector3(0.0, 0.05, 0.0), BLAST_RADIUS_M, interval * 1.15, COLOR_ALARM)
	if _fuse <= 0.0:
		detonate()


## Host: 60 dmg / 3 m blast, then die (bounty credited to whoever pushed it under 15%). Idempotent.
func detonate() -> void:
	if _detonated or is_dead or not is_net_authority():
		return
	_detonated = true
	var center: Vector3 = sanitize_vec3(global_position) + Vector3(0.0, 0.5, 0.0)
	explode_at(center, BLAST_RADIUS_M, 0.0, &"explosive", COLOR_FLAG)
	damage_players_in_radius(center, BLAST_RADIUS_M, BLAST_DAMAGE, &"explosive", BLAST_FALLOFF_MIN, true)
	net_sfx(BLAST_SFX, center, 2.0)
	var credit: Node = _last_attacker if (_last_attacker != null and is_instance_valid(_last_attacker)) else null
	_die(false, credit)


# ------------------------------------------------------------------------------
# Debug / screenshots
# ------------------------------------------------------------------------------

## Signature pose: mid-self-destruct with alarm strobe on and the blast radius shown.
func debug_showcase() -> void:
	net_aux |= AUX_KAMIKAZE
	_kami_vis_time = KAMIKAZE_FUSE_SEC * 0.6
	_set_alarm_blink(true)
	if _flag_pivot != null:
		_flag_pivot.rotation.y = 0.35
	if is_net_authority() and is_inside_tree():
		telegraph_circle(global_position + Vector3(0.0, 0.05, 0.0), BLAST_RADIUS_M, 30.0, COLOR_ALARM)
