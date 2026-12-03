class_name StarshipEnforcer
extends "res://entities/enemies/EnemyBase.gd"
## MK-IV Star-Stalker (&"enemy_star_stalker") — Fast 6-wheel pack-flanking enforcer (M3C-2A).
## 90 HP / 0 Shield, 8.5 m/s ground speed, 2.0x Orange Flag LIDAR weakpoint, pack flanking AI,
## rapid crimson pulse bursts, and < 15% HP kamikaze charge detonation.

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")

const BODY_COLLIDER_SIZE := Vector3(0.85, 0.72, 1.05)
const BODY_COLLIDER_OFFSET := Vector3(0.0, 0.36, 0.0)
const MAST_COLLIDER_SIZE := Vector3(0.32, 0.36, 0.42)
const MAST_COLLIDER_OFFSET := Vector3(0.0, 0.98, 0.31)

const FLOOR_WALKABLE_NORMAL_MIN_Y: float = 0.55
const FLOOR_FLAT_NORMAL_MIN_Y: float = 0.985
const FLOOR_FOOTPRINT_UP_INSET_M: float = 0.005
const FLOOR_FOOTPRINT_DOWN_INSET_M: float = 0.03
const FLOOR_RAY_MAX_HEADROOM_M: float = 0.65
const FLOOR_UP_FLAT_MAX_STEP_M: float = 0.26
const FLOOR_UP_SLOPE_MAX_STEP_M: float = 0.55
const FLOOR_DOWN_FLAT_MAX_STEP_M: float = 0.12
const FLOOR_DOWN_SLOPE_MAX_STEP_M: float = 0.55
const FLOOR_UP_MARGIN_M: float = 0.04
const FLOOR_DOWN_TOLERANCE_M: float = 0.015

const WHEEL_RADIUS_M: float = 0.13
const WEAKPOINT_RADIUS_M: float = 0.28
const WEAKPOINT_MULT: float = 2.0
const FALLBACK_WEAKPOINT_OFFSET := Vector3(0.0, 1.42, 0.0)
const FALLBACK_MUZZLE_OFFSET := Vector3(0.0, 0.68, -0.48)
const FALLBACK_EYE_OFFSET := Vector3(0.0, 0.44, -0.44)

const PACK_COORD_RADIUS_M: float = 36.0
const PACK_SEPARATION_RADIUS_M: float = 2.6
const PACK_SEPARATION_STRENGTH: float = 5.5
const SPAWN_SENSOR_LOCK_SEC: float = 0.45

const FIRE_RANGE_M: float = 38.0
const BURST_SHOT_COUNT: int = 3
const BURST_SHOT_INTERVAL_SEC: float = 0.13
const BURST_COOLDOWN_SEC: float = 1.25
const BOLT_SPEED_MPS: float = 54.0
const BOLT_DAMAGE: float = 9.0
const BOLT_LIFETIME_SEC: float = 2.4
const BOLT_SPREAD_RAD: float = 0.026

const COLOR_BOLT_HOSTILE := Color(1.0, 0.14, 0.22, 1.0)
const COLOR_BOLT_FRENZY := Color(0.24, 0.94, 1.0, 1.0)

const KAMIKAZE_HP_RATIO: float = 0.15
const KAMIKAZE_SPEED_MPS: float = 13.5
const KAMIKAZE_DETONATE_RANGE_M: float = 2.2
const KAMIKAZE_FUSE_SEC: float = 4.5
const KAMIKAZE_BLAST_RADIUS_M: float = 3.5
const KAMIKAZE_BLAST_DAMAGE: float = 55.0
const KAMIKAZE_BEEP_INTERVAL_SEC: float = 0.38

const HULL_VISOR_SURFACE_IDX: int = 3
const MAST_FLAG_SURFACE_IDX: int = 2

@export var display_name: String = "MK-IV Star-Stalker"
@export var kamikaze_speed_mps: float = KAMIKAZE_SPEED_MPS
@export var kamikaze_blast_radius: float = KAMIKAZE_BLAST_RADIUS_M
@export var kamikaze_blast_damage: float = KAMIKAZE_BLAST_DAMAGE

## Non-exported ergonomic alias synchronized with EnemyBase.use_gravity.
var uses_gravity: bool:
	get:
		return use_gravity
	set(value):
		use_gravity = value

var _weakpoint_area: Area3D = null
var _wheel_nodes: Array[Node3D] = []
var _wheels_mmi: MultiMeshInstance3D = null
var _hull_mesh: MeshInstance3D = null
var _mast_mesh: MeshInstance3D = null
var _hull_emissive_surfaces: Array[int] = []
var _mast_emissive_surfaces: Array[int] = []
var _fallback_flash_mesh: MeshInstance3D = null
var _kamikaze_flash_mat: StandardMaterial3D = null
var _kamikaze_overlay_mat: StandardMaterial3D = null

var _is_kamikaze: bool = false
var _kamikaze_detonated: bool = false
var _kamikaze_fuse_timer: float = KAMIKAZE_FUSE_SEC
var _kamikaze_flash_phase: float = 0.0
var _kamikaze_beep_timer: float = 0.0
var _kamikaze_override_applied: bool = false

var _strafe_phase: float = 0.0
var _spawn_sensor_lock_timer: float = SPAWN_SENSOR_LOCK_SEC
var _burst_cooldown_timer: float = 0.45
var _burst_shots_remaining: int = 0
var _burst_shot_timer: float = 0.0
var _last_flank_slot: Vector3 = Vector3.ZERO
var _lcg_state: int = 1


func _init() -> void:
	enemy_type = SchemasScript.ENEMY_STAR_STALKER
	max_hp = 90.0
	hp = 90.0
	max_shield = 0.0
	shield = 0.0
	move_speed = 8.5
	preferred_range = 12.0
	detection_range = 80.0
	default_weakpoint_multiplier = WEAKPOINT_MULT
	bounty_credits = 25
	use_gravity = true
	is_boss = false
	platform_floor_layers = PhysicsLayersScript.WORLD_STATIC
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING


func _ready() -> void:
	super._ready()
	_ensure_mast_collision_shape()
	platform_floor_layers = PhysicsLayersScript.WORLD_STATIC
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	_spawn_sensor_lock_timer = SPAWN_SENSOR_LOCK_SEC
	_lcg_state = int(absi(get_instance_id())) | 1


func _ensure_mast_collision_shape() -> void:
	if get_node_or_null("MastCollisionShape") != null:
		return
	var mast_shape := CollisionShape3D.new()
	mast_shape.name = "MastCollisionShape"
	var mast_box := BoxShape3D.new()
	mast_box.size = MAST_COLLIDER_SIZE
	mast_shape.shape = mast_box
	mast_shape.position = MAST_COLLIDER_OFFSET
	add_child(mast_shape)


func _ensure_body_collision_shape() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			return
	var shape_node := CollisionShape3D.new()
	shape_node.name = "BodyCollisionShape"
	var hull_box := BoxShape3D.new()
	hull_box.size = BODY_COLLIDER_SIZE
	shape_node.shape = hull_box
	shape_node.position = BODY_COLLIDER_OFFSET
	add_child(shape_node)


func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_star_stalker()


func _setup_archetype_visual_and_weakpoints() -> void:
	# Do NOT call super._setup_archetype_visual_and_weakpoints() to prevent duplicate weakpoint registration.
	_ensure_socket(
		&"Socket_Weakpoint",
		FALLBACK_WEAKPOINT_OFFSET,
		{
			&"weakpoint_radius": WEAKPOINT_RADIUS_M,
			&"weakpoint_multiplier": WEAKPOINT_MULT,
			&"weakpoint_id": &"lidar_flag_pod",
		}
	)
	_ensure_socket(&"Socket_Muzzle", FALLBACK_MUZZLE_OFFSET, {})
	_ensure_socket(&"Socket_Eye", FALLBACK_EYE_OFFSET, {})

	_weakpoint_area = register_weakpoint_area(
		&"Socket_Weakpoint",
		WEAKPOINT_RADIUS_M,
		WEAKPOINT_MULT,
		"Weakpoint_LidarFlag"
	)

	_cache_visual_parts()
	_create_per_instance_flash_materials()

	var seed_id: int = int(absi(get_instance_id()))
	_lcg_state = seed_id | 1
	_strafe_phase = float(seed_id % 360) * (TAU / 360.0)
	_burst_cooldown_timer = 0.25 + float(seed_id % 7) * 0.08
	_burst_shots_remaining = 0
	_burst_shot_timer = 0.0
	_is_kamikaze = false
	_kamikaze_detonated = false
	_kamikaze_fuse_timer = KAMIKAZE_FUSE_SEC
	_kamikaze_flash_phase = 0.0
	_kamikaze_beep_timer = 0.0
	_last_flank_slot = sanitize_vec3(global_position if is_inside_tree() else position)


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

	if not is_dead:
		var frozen_scale: float = brittle_frozen_speed_scale if is_finite(brittle_frozen_speed_scale) else 0.0
		if is_brittle_frozen() and frozen_scale <= 0.0:
			velocity.x = 0.0
			velocity.z = 0.0
		if velocity.y > 0.0:
			velocity.y = 0.0

	var pre_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	super._physics_process(delta)
	if is_queued_for_deletion():
		return
	if not is_dead:
		if velocity.y > 0.0:
			velocity.y = 0.0
		if is_inside_tree():
			var post_pos: Vector3 = sanitize_vec3(global_position)
			var dy: float = post_pos.y - pre_pos.y
			if dy > 0.0:
				var footprint_up_y: float = _sample_static_footprint_max_y(
					post_pos,
					pre_pos.y,
					FLOOR_FOOTPRINT_UP_INSET_M,
					FLOOR_RAY_MAX_HEADROOM_M,
					2.0,
					pre_pos.y + FLOOR_UP_FLAT_MAX_STEP_M,
					pre_pos.y + FLOOR_UP_SLOPE_MAX_STEP_M
				)
				var max_allowed_y: float = pre_pos.y
				if is_finite(footprint_up_y):
					max_allowed_y = maxf(pre_pos.y, footprint_up_y + FLOOR_UP_MARGIN_M)
				if post_pos.y > max_allowed_y:
					global_position.y = max_allowed_y
					_last_safe_position = global_position
			elif dy < 0.0:
				var ray_down_dn: float = maxf(2.0, (pre_pos.y - post_pos.y) + 0.5)
				var footprint_dn_y: float = _sample_static_footprint_max_y(
					post_pos,
					pre_pos.y,
					FLOOR_FOOTPRINT_DOWN_INSET_M,
					FLOOR_RAY_MAX_HEADROOM_M,
					ray_down_dn,
					pre_pos.y + FLOOR_DOWN_FLAT_MAX_STEP_M,
					pre_pos.y + FLOOR_DOWN_SLOPE_MAX_STEP_M
				)
				if is_finite(footprint_dn_y) and post_pos.y < footprint_dn_y - FLOOR_DOWN_TOLERANCE_M:
					global_position.y = footprint_dn_y
					if velocity.y < 0.0:
						velocity.y = 0.0
					_last_safe_position = global_position
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	_animate_wheels(dt)
	_update_kamikaze_visuals(dt)


func _ai_tick(delta: float, target: Node3D) -> void:
	if is_dead:
		return

	if (
		not _is_kamikaze
		and hp > 0.0
		and get_hp_ratio() < KAMIKAZE_HP_RATIO
		and not is_emp_stunned()
		and not is_brittle_frozen()
	):
		_enter_kamikaze()
	elif _is_kamikaze and get_hp_ratio() >= KAMIKAZE_HP_RATIO:
		_exit_kamikaze()

	if target == null or not is_instance_valid(target) or is_blinded():
		if _spawn_sensor_lock_timer > 0.0:
			_spawn_sensor_lock_timer = maxf(0.0, _spawn_sensor_lock_timer - delta)
		_burst_shots_remaining = 0
		velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
		return

	var my_pos: Vector3 = sanitize_vec3(global_position)
	var target_pos: Vector3 = sanitize_vec3(target.global_position)

	if _is_kamikaze:
		_tick_kamikaze_charge(delta, my_pos, target_pos)
		return

	if _spawn_sensor_lock_timer > 0.0:
		_spawn_sensor_lock_timer = maxf(0.0, _spawn_sensor_lock_timer - delta)
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
		safe_look_at_horizontal(target_pos, delta, 10.0)
		_tick_weapon_burst(delta, target, my_pos.distance_to(target_pos))
		return

	_tick_pack_flank_combat(delta, target, my_pos, target_pos)


# ==============================================================================
# Pack Flanking AI & Rapid Pulse Bursts
# ==============================================================================

func _tick_pack_flank_combat(delta: float, target: Node3D, my_pos: Vector3, target_pos: Vector3) -> void:
	_strafe_phase = wrapf(_strafe_phase + delta * 1.45, 0.0, TAU)

	var packmates: Array[Node3D] = _gather_packmates(my_pos)
	var pack_count: int = packmates.size()
	var pack_index: int = packmates.find(self)
	if pack_index < 0:
		pack_index = 0
		pack_count = maxi(1, pack_count)

	var centroid := Vector3.ZERO
	for member: Node3D in packmates:
		centroid += sanitize_vec3(member.global_position)
	centroid /= float(maxi(1, pack_count))

	var base_dx: float = centroid.x - target_pos.x
	var base_dz: float = centroid.z - target_pos.z
	var base_angle: float = 0.0
	if base_dx * base_dx + base_dz * base_dz > 1e-6:
		base_angle = atan2(base_dx, base_dz)
	else:
		var self_dx: float = my_pos.x - target_pos.x
		var self_dz: float = my_pos.z - target_pos.z
		if self_dx * self_dx + self_dz * self_dz > 1e-6:
			base_angle = atan2(self_dx, self_dz)
		else:
			base_angle = float(pack_index) * (TAU / float(maxi(1, pack_count)))

	var angle_offset: float = 0.0
	if pack_count > 1:
		var spread_arc: float = minf(PI * 1.15, float(pack_count - 1) * 0.58)
		var slot_t: float = float(pack_index) / float(pack_count - 1)
		angle_offset = lerpf(-spread_arc * 0.5, spread_arc * 0.5, slot_t) + sin(_strafe_phase) * 0.14
	else:
		angle_offset = sin(_strafe_phase) * 0.45

	var base_pref_range: float = maxf(3.0, preferred_range if is_finite(preferred_range) else 12.0)
	var depth_stagger: float = -1.5 if (pack_index % 2) == 0 else 1.5
	var desired_r: float = maxf(4.0, base_pref_range + depth_stagger)
	var flank_angle: float = base_angle + angle_offset

	var flank_pos := Vector3(
		target_pos.x + sin(flank_angle) * desired_r,
		my_pos.y,
		target_pos.z + cos(flank_angle) * desired_r
	)
	flank_pos = sanitize_vec3(flank_pos)
	_last_flank_slot = flank_pos

	var eff_speed: float = get_effective_move_speed()
	var to_flank_flat := Vector3(flank_pos.x - my_pos.x, 0.0, flank_pos.z - my_pos.z)
	var flank_dist: float = to_flank_flat.length()
	var desired_vel := Vector3.ZERO
	if flank_dist > 0.25:
		var move_dir: Vector3 = to_flank_flat / flank_dist
		var arrival_scale: float = clampf(flank_dist / 1.5, 0.25, 1.0)
		desired_vel += move_dir * (eff_speed * arrival_scale)
	else:
		# Maintain subtle lateral weave once seated in the flank slot.
		var radial_out := Vector3(sin(flank_angle), 0.0, cos(flank_angle))
		var tangent := Vector3(radial_out.z, 0.0, -radial_out.x)
		desired_vel += tangent * (cos(_strafe_phase) * eff_speed * 0.35)

	var separation: Vector3 = _compute_pack_separation(my_pos, packmates)
	desired_vel += separation

	desired_vel.y = 0.0
	desired_vel = sanitize_vec3(desired_vel)
	var horiz_speed_sq: float = desired_vel.length_squared()
	if horiz_speed_sq > eff_speed * eff_speed and eff_speed > 0.0:
		desired_vel = desired_vel.normalized() * eff_speed

	velocity.x = move_toward(velocity.x, desired_vel.x, 24.0 * delta)
	velocity.z = move_toward(velocity.z, desired_vel.z, 24.0 * delta)
	safe_look_at_horizontal(target_pos, delta, 10.0)

	var dist_3d: float = my_pos.distance_to(target_pos)
	_tick_weapon_burst(delta, target, dist_3d)


func _gather_packmates(my_pos: Vector3) -> Array[Node3D]:
	var members: Array[Node3D] = [self]
	if not is_inside_tree():
		return members
	var tree: SceneTree = get_tree()
	if tree == null:
		return members

	var my_frenzied: bool = is_iff_frenzied()
	var radius_sq: float = PACK_COORD_RADIUS_M * PACK_COORD_RADIUS_M
	for node: Node in tree.get_nodes_in_group(&"enemies"):
		if node == self or not is_instance_valid(node) or not (node is Node3D):
			continue
		if not ("enemy_type" in node) or StringName(node.get("enemy_type")) != SchemasScript.ENEMY_STAR_STALKER:
			continue
		if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
			continue
		if "is_dead" in node and bool(node.get("is_dead")):
			continue
		if node.has_method(&"is_iff_frenzied") and bool(node.call(&"is_iff_frenzied")) != my_frenzied:
			continue
		var n3d: Node3D = node as Node3D
		if not n3d.global_position.is_finite():
			continue
		if my_pos.distance_squared_to(n3d.global_position) <= radius_sq:
			members.append(n3d)

	members.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.get_instance_id() < b.get_instance_id()
	)
	return members


func _compute_pack_separation(my_pos: Vector3, packmates: Array[Node3D]) -> Vector3:
	var push := Vector3.ZERO
	var sep_r: float = PACK_SEPARATION_RADIUS_M
	var sep_r_sq: float = sep_r * sep_r
	var my_id: int = get_instance_id()

	for member: Node3D in packmates:
		if member == self or not is_instance_valid(member):
			continue
		var m_pos: Vector3 = sanitize_vec3(member.global_position)
		var diff := Vector3(my_pos.x - m_pos.x, 0.0, my_pos.z - m_pos.z)
		var dist_sq: float = diff.length_squared()
		if dist_sq >= sep_r_sq:
			continue
		if dist_sq <= 1e-6:
			# Deterministic symmetric tie-break: overlapping pairs always push strictly 180 deg apart.
			var other_id: int = member.get_instance_id()
			var lo_id: int = mini(my_id, other_id)
			var hi_id: int = maxi(my_id, other_id)
			var hash_deg: int = posmod((lo_id % 360) * 37 + (hi_id % 360) * 17, 360)
			var angle: float = float(hash_deg) * (TAU / 360.0)
			if my_id < other_id:
				angle += PI
			push += Vector3(cos(angle), 0.0, sin(angle)) * PACK_SEPARATION_STRENGTH
		else:
			var dist: float = sqrt(dist_sq)
			var weight: float = (sep_r - dist) / sep_r
			push += (diff / dist) * (weight * PACK_SEPARATION_STRENGTH)

	return sanitize_vec3(push)


func _tick_weapon_burst(delta: float, target: Node3D, dist_3d: float) -> void:
	if is_blinded() or is_dead:
		_burst_shots_remaining = 0
		return

	if _burst_shots_remaining > 0:
		_burst_shot_timer -= delta
		if _burst_shot_timer <= 0.0:
			var aim_pos: Vector3 = _get_target_aim_position(target)
			_fire_pulse_bolt(target, aim_pos)
			_burst_shots_remaining -= 1
			if _burst_shots_remaining > 0:
				_burst_shot_timer = BURST_SHOT_INTERVAL_SEC
			else:
				_burst_cooldown_timer = BURST_COOLDOWN_SEC
		return

	if _burst_cooldown_timer > 0.0:
		_burst_cooldown_timer = maxf(0.0, _burst_cooldown_timer - delta)
		return

	if dist_3d <= FIRE_RANGE_M:
		var eye_pos: Vector3 = get_eye_position()
		var aim_pos: Vector3 = _get_target_aim_position(target)
		if _has_static_los(eye_pos, aim_pos):
			_burst_shots_remaining = BURST_SHOT_COUNT
			_burst_shot_timer = 0.0


func _fire_pulse_bolt(target: Node3D, aim_pos: Vector3) -> void:
	var muzzle_pos: Vector3 = get_muzzle_position()
	var base_dir: Vector3 = safe_direction_to(muzzle_pos, aim_pos)
	if base_dir == Vector3.ZERO:
		base_dir = sanitize_vec3(-global_basis.z)
		if base_dir.length_squared() <= 1e-6:
			base_dir = Vector3.FORWARD
		else:
			base_dir = base_dir.normalized()

	var shot_dir: Vector3 = _apply_deterministic_spread(base_dir, BOLT_SPREAD_RAD)
	var is_frenzied: bool = get_projectile_is_player_faction()
	var bolt_color: Color = COLOR_BOLT_FRENZY if is_frenzied else COLOR_BOLT_HOSTILE

	var pm: Node = get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		pm.call(
			&"spawn_projectile",
			muzzle_pos,
			shot_dir,
			BOLT_SPEED_MPS,
			BOLT_DAMAGE,
			self,
			is_frenzied,
			&"plasma",
			{
				"color": bolt_color,
				"scale": 0.9,
				"lifetime_sec": BOLT_LIFETIME_SEC,
				"gravity": 0.0,
				"hit_enemies": is_frenzied,
			}
		)
	else:
		_fire_standalone_bolt_fallback(muzzle_pos, shot_dir, target, aim_pos, is_frenzied)

	_play_sfx_3d(&"zucrow_carbine", muzzle_pos, -6.0)


func _fire_standalone_bolt_fallback(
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
		var end_pos: Vector3 = muzzle_pos + shot_dir * FIRE_RANGE_M
		var query := PhysicsLayersScript.make_ray_query(
			muzzle_pos,
			end_pos,
			mask_bits,
			_collect_self_rids(),
			is_frenzied,
			true
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		if not hit.is_empty():
			var collider_var: Variant = hit.get("collider", null)
			var hit_pos: Vector3 = sanitize_vec3(hit.get("position", aim_pos) as Vector3)
			if is_instance_valid(collider_var) and collider_var is Node:
				var col_node: Node = collider_var as Node
				var dmg_target: Node = _resolve_damage_owner(col_node)
				if dmg_target != null and dmg_target != self:
					hit_damageable = true
					var is_wp: bool = col_node.is_in_group(&"weakpoint") or bool(col_node.get_meta(&"is_weakpoint", false))
					if is_wp and col_node is Area3D and dmg_target.has_method(&"apply_weakpoint_damage"):
						dmg_target.call(&"apply_weakpoint_damage", BOLT_DAMAGE, col_node, hit_pos, self, &"plasma")
					elif dmg_target.has_method(&"apply_damage"):
						dmg_target.call(&"apply_damage", BOLT_DAMAGE, hit_pos, self, &"plasma", is_wp)
					elif dmg_target.is_in_group(&"player"):
						var gs: Node = _game_state()
						if gs != null and gs.has_method(&"apply_player_damage"):
							gs.call(&"apply_player_damage", BOLT_DAMAGE, hit_pos)
				elif muzzle_pos.distance_squared_to(hit_pos) < maxf(0.0, target_dist_sq - 0.05):
					blocked_by_static = true

	# Support standalone non-physics Node3D targets lacking physics bodies when unobstructed by WORLD_STATIC.
	if not hit_damageable and not blocked_by_static and target != null and is_instance_valid(target):
		if muzzle_pos.distance_to(aim_pos) <= FIRE_RANGE_M and _has_static_los(muzzle_pos, aim_pos):
			if target.has_method(&"apply_damage"):
				target.call(&"apply_damage", BOLT_DAMAGE, aim_pos, self, &"plasma", false)
			elif target.is_in_group(&"player"):
				var gs_fb: Node = _game_state()
				if gs_fb != null and gs_fb.has_method(&"apply_player_damage"):
					gs_fb.call(&"apply_player_damage", BOLT_DAMAGE, aim_pos)


# ==============================================================================
# Kamikaze Charge (< 15% HP) & Idempotent Detonation
# ==============================================================================

func _enter_kamikaze() -> void:
	if _is_kamikaze or is_dead or hp <= 0.0 or _kamikaze_detonated:
		return
	_is_kamikaze = true
	_spawn_sensor_lock_timer = 0.0
	_burst_shots_remaining = 0
	_kamikaze_fuse_timer = KAMIKAZE_FUSE_SEC
	_kamikaze_beep_timer = KAMIKAZE_BEEP_INTERVAL_SEC
	_kamikaze_flash_phase = 0.0
	var pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	_play_sfx_3d(&"sfx_brightspace_chime", pos, -2.0)
	_apply_kamikaze_flash_overrides(true)


func _exit_kamikaze() -> void:
	if not _is_kamikaze:
		return
	_is_kamikaze = false
	_apply_kamikaze_flash_overrides(false)


func _tick_kamikaze_charge(delta: float, my_pos: Vector3, target_pos: Vector3) -> void:
	_kamikaze_fuse_timer -= delta
	_kamikaze_beep_timer -= delta
	if _kamikaze_beep_timer <= 0.0:
		_kamikaze_beep_timer = KAMIKAZE_BEEP_INTERVAL_SEC
		_play_sfx_3d(&"hack_error", my_pos, -5.0)

	safe_look_at_horizontal(target_pos, delta, 16.0)

	var flat_my := Vector3(my_pos.x, 0.0, my_pos.z)
	var flat_target := Vector3(target_pos.x, 0.0, target_pos.z)
	var dir_flat: Vector3 = safe_direction_to(flat_my, flat_target)
	var sprint_spd: float = maxf(move_speed, kamikaze_speed_mps if is_finite(kamikaze_speed_mps) else KAMIKAZE_SPEED_MPS)
	velocity.x = move_toward(velocity.x, dir_flat.x * sprint_spd, 36.0 * delta)
	velocity.z = move_toward(velocity.z, dir_flat.z * sprint_spd, 36.0 * delta)

	var dist_3d: float = my_pos.distance_to(target_pos)
	if dist_3d <= KAMIKAZE_DETONATE_RANGE_M or _kamikaze_fuse_timer <= 0.0:
		_detonate_kamikaze()


func _detonate_kamikaze() -> void:
	if _kamikaze_detonated or is_dead:
		return
	_kamikaze_detonated = true

	var was_frenzied: bool = is_iff_frenzied()
	set_meta(&"was_iff_frenzied_on_death", was_frenzied)

	var blast_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	var pm: Node = get_projectile_manager()
	var tree_ref: SceneTree = get_tree() if is_inside_tree() else null
	var blast_radius: float = maxf(0.5, kamikaze_blast_radius if is_finite(kamikaze_blast_radius) else KAMIKAZE_BLAST_RADIUS_M)
	var blast_damage: float = maxf(0.0, kamikaze_blast_damage if is_finite(kamikaze_blast_damage) else KAMIKAZE_BLAST_DAMAGE)

	# Eliminate self FIRST so EnemyBase._die() emits enemy_eliminated exactly once
	# and prevents any re-entrant damage/double-detonation.
	_die(false, self)

	if pm != null and pm.has_method(&"detonate_thermite"):
		pm.call(&"detonate_thermite", blast_pos, blast_radius, blast_damage, self)
		return

	# Standalone fallback when no ProjectileManager is mounted.
	if tree_ref != null and blast_damage > 0.0:
		var player_vehicle_ids: Dictionary = {}
		if was_frenzied:
			for raw_player: Node in tree_ref.get_nodes_in_group(&"player"):
				if raw_player == null or not is_instance_valid(raw_player):
					continue
				if raw_player.has_method(&"is_in_vehicle") and bool(raw_player.call(&"is_in_vehicle")):
					if raw_player.has_method(&"get_active_vehicle"):
						var veh_v: Variant = raw_player.call(&"get_active_vehicle")
						if is_instance_valid(veh_v) and veh_v is Node:
							player_vehicle_ids[(veh_v as Node).get_instance_id()] = true

		var seen: Dictionary = {}
		var radius_sq: float = blast_radius * blast_radius
		var scan_groups: Array[StringName] = [&"enemies", &"vehicles"]
		if not was_frenzied:
			scan_groups.insert(0, &"player")
		for group_name: StringName in scan_groups:
			for node: Node in tree_ref.get_nodes_in_group(group_name):
				if node == self or not is_instance_valid(node) or not (node is Node3D):
					continue
				var nid: int = node.get_instance_id()
				if seen.has(nid):
					continue
				seen[nid] = true
				if was_frenzied:
					if _is_node_or_ancestor_in_group(node, &"player") or player_vehicle_ids.has(nid):
						continue
				if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
					continue
				if "is_dead" in node and bool(node.get("is_dead")):
					continue
				var n3d: Node3D = node as Node3D
				if not n3d.global_position.is_finite():
					continue
				if blast_pos.distance_squared_to(n3d.global_position) > radius_sq:
					continue
				if node.has_method(&"apply_damage"):
					node.call(&"apply_damage", blast_damage, blast_pos, self, &"thermite", false)
				elif node.is_in_group(&"player"):
					var gs: Node = _game_state()
					if gs != null and gs.has_method(&"apply_player_damage"):
						gs.call(&"apply_player_damage", blast_damage, blast_pos)

	_play_sfx_3d(&"thermite_blast", blast_pos, 0.0)


func _is_node_or_ancestor_in_group(node: Node, group_name: StringName) -> bool:
	var cursor: Node = node
	for _hop: int in range(7):
		if cursor == null or not is_instance_valid(cursor):
			return false
		if cursor.is_in_group(group_name):
			return true
		cursor = cursor.get_parent()
	return false


# ==============================================================================
# Wheel Rolling & Per-Instance Kamikaze Flash Visuals
# ==============================================================================

func _animate_wheels(dt: float) -> void:
	if is_dead or _wheel_nodes.is_empty():
		return

	var fwd: Vector3 = sanitize_vec3(-global_basis.z if is_inside_tree() else Vector3.FORWARD)
	fwd.y = 0.0
	if fwd.length_squared() <= 1e-6:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed: float = horiz_vel.dot(fwd)
	if not is_finite(forward_speed) or absf(forward_speed) <= 1e-4:
		return

	# Forward (-Z) motion rotates wheels negatively around their local +X axle.
	var angle_delta: float = -(forward_speed / WHEEL_RADIUS_M) * dt
	if not is_finite(angle_delta):
		return

	var valid_wheels: Array[Node3D] = []
	var has_mmi: bool = _wheels_mmi != null and is_instance_valid(_wheels_mmi) and _wheels_mmi.multimesh != null
	for wheel: Node3D in _wheel_nodes:
		if wheel == null or not is_instance_valid(wheel):
			continue
		valid_wheels.append(wheel)
		var next_rx: float = wrapf(wheel.rotation.x + angle_delta, -PI, PI)
		if is_finite(next_rx):
			wheel.rotation.x = next_rx
	_wheel_nodes = valid_wheels
	if has_mmi:
		var mm: MultiMesh = _wheels_mmi.multimesh
		var count: int = mini(mm.instance_count, _wheel_nodes.size())
		for i: int in range(count):
			mm.set_instance_transform(i, _wheel_nodes[i].transform)


func _update_kamikaze_visuals(dt: float) -> void:
	if not _is_kamikaze or is_dead:
		if _kamikaze_override_applied:
			_apply_kamikaze_flash_overrides(false)
		return

	if not _kamikaze_override_applied:
		_apply_kamikaze_flash_overrides(true)

	# Pause visual pulse while EMP-stunned or BRITTLE_FROZEN.
	if not is_emp_stunned() and not is_brittle_frozen():
		_kamikaze_flash_phase = wrapf(_kamikaze_flash_phase + dt * 16.0, 0.0, TAU)

	var pulse: float = 0.5 + 0.5 * sin(_kamikaze_flash_phase)
	if _kamikaze_flash_mat != null:
		_kamikaze_flash_mat.emission_energy_multiplier = lerpf(3.2, 12.0, pulse)
		_kamikaze_flash_mat.emission = Color(1.0, lerpf(0.10, 0.32, pulse), 0.04, 1.0)
	if _kamikaze_overlay_mat != null:
		_kamikaze_overlay_mat.albedo_color = Color(1.0, 0.22, 0.06, lerpf(0.15, 0.55, pulse))


func _apply_kamikaze_flash_overrides(enabled: bool) -> void:
	_kamikaze_override_applied = enabled
	var applied_surface_override: bool = false

	if _hull_mesh != null and is_instance_valid(_hull_mesh) and _hull_mesh.mesh != null:
		var hull_surf_count: int = _hull_mesh.mesh.get_surface_count()
		for surf_idx: int in _hull_emissive_surfaces:
			if surf_idx >= 0 and surf_idx < hull_surf_count:
				_hull_mesh.set_surface_override_material(
					surf_idx,
					_kamikaze_flash_mat if enabled else null
				)
				applied_surface_override = true

	if _mast_mesh != null and is_instance_valid(_mast_mesh) and _mast_mesh.mesh != null:
		var mast_surf_count: int = _mast_mesh.mesh.get_surface_count()
		for surf_idx: int in _mast_emissive_surfaces:
			if surf_idx >= 0 and surf_idx < mast_surf_count:
				_mast_mesh.set_surface_override_material(
					surf_idx,
					_kamikaze_flash_mat if enabled else null
				)
				applied_surface_override = true

	if not applied_surface_override and _fallback_flash_mesh != null and is_instance_valid(_fallback_flash_mesh):
		_fallback_flash_mesh.material_overlay = _kamikaze_overlay_mat if enabled else null


# ==============================================================================
# Lifecycle Virtual Hook Overrides
# ==============================================================================

func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	_spawn_sensor_lock_timer = 0.0
	return super.apply_quickhack(hack_id, source, params)


func _on_damaged(
	_actual_damage: float,
	_hit_pos: Vector3,
	_source: Node,
	_damage_type: StringName,
	_is_weakpoint: bool
) -> void:
	_spawn_sensor_lock_timer = 0.0
	if (
		not is_dead
		and hp > 0.0
		and not _is_kamikaze
		and get_hp_ratio() < KAMIKAZE_HP_RATIO
		and not is_emp_stunned()
		and not is_brittle_frozen()
	):
		_enter_kamikaze()


func _on_emp_stunned(_duration_sec: float, _source: Node) -> void:
	_spawn_sensor_lock_timer = 0.0
	_burst_shots_remaining = 0


func _on_brittle_frozen_entered() -> void:
	_spawn_sensor_lock_timer = 0.0
	_burst_shots_remaining = 0
	velocity.x = 0.0
	velocity.z = 0.0


func _on_blinded(_duration_sec: float, _source: Node) -> void:
	_spawn_sensor_lock_timer = 0.0
	_burst_shots_remaining = 0


func _on_iff_frenzy_entered(_duration_sec: float, _source: Node) -> void:
	_spawn_sensor_lock_timer = 0.0
	_burst_shots_remaining = 0
	_burst_cooldown_timer = minf(_burst_cooldown_timer, 0.15)


func _on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_is_kamikaze = false
	_spawn_sensor_lock_timer = 0.0
	_burst_shots_remaining = 0
	_apply_kamikaze_flash_overrides(false)


# ==============================================================================
# Public Diagnostic / Inspection Helpers
# ==============================================================================

func is_kamikaze() -> bool:
	return _is_kamikaze and not is_dead


func is_kamikaze_active() -> bool:
	return _is_kamikaze and not is_dead


func has_kamikaze_detonated() -> bool:
	return _kamikaze_detonated


func get_wheel_count() -> int:
	var valid_wheels: Array[Node3D] = []
	for wheel: Node3D in _wheel_nodes:
		if wheel != null and is_instance_valid(wheel):
			valid_wheels.append(wheel)
	_wheel_nodes = valid_wheels
	return _wheel_nodes.size()


func get_weakpoint_area() -> Area3D:
	return _weakpoint_area


func get_last_flank_slot() -> Vector3:
	return _last_flank_slot


func get_ai_state_name() -> StringName:
	if is_dead:
		return &"dead"
	if is_emp_stunned():
		return &"stunned"
	if is_brittle_frozen():
		return &"frozen"
	if is_blinded():
		return &"blinded"
	if _is_kamikaze:
		return &"kamikaze"
	return &"flank"


# ==============================================================================
# Internal Socket, Visual, LOS & Utility Helpers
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


func _cache_visual_parts() -> void:
	_wheel_nodes.clear()
	_wheels_mmi = null
	_hull_mesh = null
	_mast_mesh = null
	_hull_emissive_surfaces.clear()
	_mast_emissive_surfaces.clear()
	_fallback_flash_mesh = null

	if visual_root == null or not is_instance_valid(visual_root):
		return

	var wheels_container: Node = visual_root.find_child("Wheels", true, false)
	if wheels_container != null:
		for child: Node in wheels_container.get_children():
			if child is Node3D and child.name != "WheelsBatchedMMI":
				_wheel_nodes.append(child as Node3D)

	if _wheel_nodes.is_empty():
		_collect_wheels_fallback(visual_root)

	# Batch all 6 identical 5-surface Wheel_* meshes into 1 MultiMeshInstance3D (30 -> 5 draw calls/bot)
	if wheels_container != null and _wheel_nodes.size() >= 2:
		var first_w: MeshInstance3D = _wheel_nodes[0] as MeshInstance3D
		if first_w != null and first_w.mesh != null:
			var all_mesh_wheels: bool = true
			for w: Node3D in _wheel_nodes:
				if not (w is MeshInstance3D) or (w as MeshInstance3D).mesh == null:
					all_mesh_wheels = false
					break
			if all_mesh_wheels:
				var existing_mmi: Node = wheels_container.get_node_or_null("WheelsBatchedMMI")
				if existing_mmi is MultiMeshInstance3D:
					_wheels_mmi = existing_mmi as MultiMeshInstance3D
				else:
					var mmi := MultiMeshInstance3D.new()
					mmi.name = "WheelsBatchedMMI"
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					mmi.visibility_range_end = 95.0
					mmi.visibility_range_end_margin = 10.0
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = first_w.mesh
					mm.instance_count = _wheel_nodes.size()
					for i: int in range(_wheel_nodes.size()):
						mm.set_instance_transform(i, _wheel_nodes[i].transform)
					mmi.multimesh = mm
					wheels_container.add_child(mmi)
					_wheels_mmi = mmi
				for w: Node3D in _wheel_nodes:
					w.visible = false

	var hull_node: Node = visual_root.find_child("HullMesh", true, false)
	if hull_node is MeshInstance3D:
		_hull_mesh = hull_node as MeshInstance3D

	var mast_node: Node = visual_root.find_child("LidarMastMesh", true, false)
	if mast_node is MeshInstance3D:
		_mast_mesh = mast_node as MeshInstance3D

	# Prune 4-cascade PSSM shadow draw calls on tiny wheels/antenna sub-meshes (keep primary hull shadow!)
	var sh_stack: Array[Node] = [visual_root]
	while not sh_stack.is_empty():
		var scur: Node = sh_stack.pop_back()
		if scur is MeshInstance3D and scur != _hull_mesh:
			(scur as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for sch: Node in scur.get_children():
			sh_stack.append(sch)

	_hull_emissive_surfaces = _collect_emissive_surface_indices(_hull_mesh, HULL_VISOR_SURFACE_IDX)
	_mast_emissive_surfaces = _collect_emissive_surface_indices(_mast_mesh, MAST_FLAG_SURFACE_IDX)

	if _hull_emissive_surfaces.is_empty() and _mast_emissive_surfaces.is_empty():
		if _hull_mesh != null and _hull_mesh.mesh != null:
			_fallback_flash_mesh = _hull_mesh
		elif _mast_mesh != null and _mast_mesh.mesh != null:
			_fallback_flash_mesh = _mast_mesh
		else:
			_fallback_flash_mesh = _find_first_mesh_instance(visual_root)


func _collect_emissive_surface_indices(mi: MeshInstance3D, fallback_idx: int) -> Array[int]:
	var indices: Array[int] = []
	if mi == null or not is_instance_valid(mi) or mi.mesh == null:
		return indices
	var surf_count: int = mi.mesh.get_surface_count()
	for s: int in range(surf_count):
		var mat: Material = mi.get_active_material(s)
		if mat == null:
			mat = mi.mesh.surface_get_material(s)
		if mat is BaseMaterial3D and (mat as BaseMaterial3D).emission_enabled:
			indices.append(s)
	if indices.is_empty() and fallback_idx >= 0 and fallback_idx < surf_count:
		indices.append(fallback_idx)
	return indices


func _collect_wheels_fallback(node: Node) -> void:
	for child: Node in node.get_children():
		if child is Node3D:
			var lower_name: String = child.name.to_lower()
			if lower_name.begins_with("wheel") or child.is_in_group(&"wheels"):
				_wheel_nodes.append(child as Node3D)
		_collect_wheels_fallback(child)


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	for child: Node in node.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
			return child as MeshInstance3D
		var nested: MeshInstance3D = _find_first_mesh_instance(child)
		if nested != null:
			return nested
	return null


func _create_per_instance_flash_materials() -> void:
	_kamikaze_flash_mat = StandardMaterial3D.new()
	_kamikaze_flash_mat.albedo_color = Color(1.0, 0.18, 0.05, 1.0)
	_kamikaze_flash_mat.metallic = 0.25
	_kamikaze_flash_mat.roughness = 0.22
	_kamikaze_flash_mat.emission_enabled = true
	_kamikaze_flash_mat.emission = Color(1.0, 0.16, 0.04, 1.0)
	_kamikaze_flash_mat.emission_energy_multiplier = 6.0
	_kamikaze_flash_mat.vertex_color_use_as_albedo = false

	_kamikaze_overlay_mat = StandardMaterial3D.new()
	_kamikaze_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_kamikaze_overlay_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_kamikaze_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_kamikaze_overlay_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_kamikaze_overlay_mat.albedo_color = Color(1.0, 0.22, 0.06, 0.35)
	_kamikaze_overlay_mat.vertex_color_use_as_albedo = false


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


func _sample_static_footprint_max_y(
	pos: Vector3,
	ref_y: float,
	inset: float,
	ray_up: float,
	ray_down: float,
	max_flat_y: float,
	max_slope_y: float
) -> float:
	if not is_inside_tree():
		return NAN
	var world: World3D = get_world_3d()
	if world == null or world.direct_space_state == null:
		return NAN
	var space_state: PhysicsDirectSpaceState3D = world.direct_space_state

	var right_xz := Vector3(global_basis.x.x, 0.0, global_basis.x.z)
	if not right_xz.is_finite() or right_xz.length_squared() <= 1e-6:
		right_xz = Vector3.RIGHT
	else:
		right_xz = right_xz.normalized()

	var fwd_xz := Vector3(global_basis.z.x, 0.0, global_basis.z.z)
	if not fwd_xz.is_finite() or fwd_xz.length_squared() <= 1e-6:
		fwd_xz = Vector3(right_xz.z, 0.0, -right_xz.x)
	else:
		fwd_xz = fwd_xz.normalized()

	var hx: float = maxf(0.05, BODY_COLLIDER_SIZE.x * 0.5 - inset)
	var hz: float = maxf(0.05, BODY_COLLIDER_SIZE.z * 0.5 - inset)
	var offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(hx, hz),
		Vector2(hx, -hz),
		Vector2(-hx, hz),
		Vector2(-hx, -hz),
		Vector2(hx, 0.0),
		Vector2(-hx, 0.0),
		Vector2(0.0, hz),
		Vector2(0.0, -hz),
	]

	var exclude: Array[RID] = _collect_self_rids()
	var from_y: float = ref_y + ray_up
	var to_y: float = ref_y - ray_down
	var best_y: float = -INF
	var found: bool = false

	for off: Vector2 in offsets:
		var sample_xz: Vector3 = pos + right_xz * off.x + fwd_xz * off.y
		var from_p := Vector3(sample_xz.x, from_y, sample_xz.z)
		var to_p := Vector3(sample_xz.x, to_y, sample_xz.z)
		var query := PhysicsLayersScript.make_ray_query(
			from_p,
			to_p,
			PhysicsLayersScript.WORLD_STATIC,
			exclude,
			false,
			true
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var ny: float = 1.0
		var hit_n: Variant = hit.get("normal", Vector3.UP)
		if hit_n is Vector3 and (hit_n as Vector3).is_finite():
			ny = (hit_n as Vector3).y
			if ny < FLOOR_WALKABLE_NORMAL_MIN_Y:
				continue
		var hit_p: Variant = hit.get("position", null)
		if hit_p is Vector3 and (hit_p as Vector3).is_finite():
			var hy: float = (hit_p as Vector3).y
			var accept_cap: float = max_flat_y if ny >= FLOOR_FLAT_NORMAL_MIN_Y else max_slope_y
			if hy > accept_cap:
				# Re-cast from accept_cap so an overhead barrier/ledge does not mask the walkable floor beneath it.
				if accept_cap > to_y + 0.01:
					var sub_q := PhysicsLayersScript.make_ray_query(
						Vector3(sample_xz.x, accept_cap, sample_xz.z),
						to_p,
						PhysicsLayersScript.WORLD_STATIC,
						exclude,
						false,
						true
					)
					var sub_hit: Dictionary = space_state.intersect_ray(sub_q)
					if sub_hit.is_empty():
						continue
					var sub_ny: float = 1.0
					var sub_n: Variant = sub_hit.get("normal", Vector3.UP)
					if sub_n is Vector3 and (sub_n as Vector3).is_finite():
						sub_ny = (sub_n as Vector3).y
						if sub_ny < FLOOR_WALKABLE_NORMAL_MIN_Y:
							continue
					var sub_p: Variant = sub_hit.get("position", null)
					if not (sub_p is Vector3 and (sub_p as Vector3).is_finite()):
						continue
					hy = (sub_p as Vector3).y
					var sub_cap: float = max_flat_y if sub_ny >= FLOOR_FLAT_NORMAL_MIN_Y else max_slope_y
					if hy > sub_cap:
						continue
				else:
					continue
			if hy > best_y:
				best_y = hy
				found = true

	return best_y if found else NAN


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
