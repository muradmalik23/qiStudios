class_name ProjectileManager
extends Node3D
## Pooled Projectile, Piercing Hitscan Rail, Grenade & Detonation Manager (Wave 2E / M3C-1B).
## Joins group &"projectile_manager" on _ready().
## Zero parse-time dependencies outside the frozen M1 Spine (PhysicsLayers, Schemas, MathGeo).

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MathGeoScript = preload("res://core/MathGeo.gd")

const INITIAL_PROJECTILE_POOL: int = 96
const MAX_PROJECTILE_POOL: int = 256
const INITIAL_TRAIL_POOL: int = 24
const MAX_TRAIL_POOL: int = 64
const INITIAL_FX_POOL: int = 24
const MAX_FX_POOL: int = 64

const FRONT_WEAKPOINT_PROBE_DIST: float = 0.25
const TRIGGER_PASSTHROUGH_MAX_STEPS: int = 32
const STALE_COLLIDER_BASE_EPS: float = 0.032
const STALE_COLLIDER_BASE_EPS_SQ: float = STALE_COLLIDER_BASE_EPS * STALE_COLLIDER_BASE_EPS
const STALE_COLLIDER_STEP_REL_MARGIN: float = 0.35
const STALE_COLLIDER_STEP_MOVING_BIAS: float = 0.02
const STALE_COLLIDER_STEP_MAX_MARGIN: float = 0.25
const STALE_COLLIDER_MAX_TRACKED_SPEED: float = 120.0
const DEFAULT_RAIN_WETNESS: float = 0.65
const ARC_PIN_WET_THRESHOLD: float = 0.35
const ARC_PIN_MAX_CHAINS: int = 3
const ARC_PIN_DRY_MAX_RADIUS: float = 5.5
const ARC_PIN_MICRO_EMP_SEC: float = 0.75

const GRENADE_GRAVITY: float = 18.0
const GRENADE_FUSE_SEC: float = 2.0
const GRENADE_MAX_BOUNCES: int = 2
const GRENADE_RESTITUTION: float = 0.42
const GRENADE_TANGENT_DAMPING: float = 0.72
const GRENADE_EMP_RADIUS: float = 12.0
const GRENADE_EMP_STUN_SEC: float = 8.0
const GRENADE_EMP_DAMAGE: float = 95.0
const GRENADE_THERMITE_RADIUS: float = 8.0
const GRENADE_THERMITE_DAMAGE: float = 220.0

const MASK_DETONATION: int = (
	PhysicsLayersScript.PLAYER_BODY
	| PhysicsLayersScript.VEHICLES
	| PhysicsLayersScript.ENEMIES_NPCS
	| PhysicsLayersScript.DYNAMIC_PROPS
	| PhysicsLayersScript.INTERACT_HACK
)

const COLOR_RAIL_GOLD: Color = Color(1.0, 0.78, 0.18, 1.0)
const COLOR_EMP_CYAN: Color = Color(0.18, 0.92, 1.0, 1.0)
const COLOR_THERMITE_ORANGE: Color = Color(1.0, 0.44, 0.08, 1.0)
const COLOR_CRYO_BLUE: Color = Color(0.45, 0.88, 1.0, 1.0)
const COLOR_PLASMA_GOLD: Color = Color(1.0, 0.84, 0.25, 1.0)
const COLOR_KINETIC_PLAYER: Color = Color(1.0, 0.92, 0.58, 1.0)
const COLOR_ENEMY_CRIMSON: Color = Color(1.0, 0.18, 0.22, 1.0)


class _ProjectileSlot extends RefCounted:
	var active: bool = false
	var node: Area3D = null
	var shape_node: CollisionShape3D = null
	var mesh_inst: MeshInstance3D = null
	var material: StandardMaterial3D = null
	var tracer_inst: MeshInstance3D = null
	var tracer_mat: StandardMaterial3D = null
	var is_grenade: bool = false
	var grenade_type: StringName = &""
	var spawn_origin: Vector3 = Vector3.ZERO
	var position: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO
	var gravity: float = 0.0
	var damage: float = 0.0
	var damage_type: StringName = &"kinetic"
	var is_player: bool = true
	var hit_enemies: bool = false
	var owner_ref: WeakRef = null
	var exclude_rids: Array[RID] = []
	var age: float = 0.0
	var lifetime_sec: float = 3.5
	var aoe_radius: float = 0.0
	var cryo_stacks: float = 0.0
	var cryo_shot_id: int = 0
	var emp_duration: float = 0.0
	var arc_pin: bool = false
	var arc_damage: float = 45.0
	var arc_radius: float = 10.0
	var crit_multiplier: float = 0.0
	var shield_multiplier: float = 0.0
	var tracer_max_length: float = 2.0
	var bounce_count: int = 0
	var max_bounces: int = GRENADE_MAX_BOUNCES
	var fuse_sec: float = GRENADE_FUSE_SEC
	var is_settled: bool = false
	var spawn_seq: int = 0
	var base_scale: float = 1.0
	# Weapons (worker C): host damage callback, cosmetic replicas, silent/invisible carriers.
	var on_hit: Callable = Callable()      # (target, hit_pos, damage[, info]) replaces built-in damage (host only)
	var on_impact: Callable = Callable()   # (pos, normal, target, weakpoint) cosmetic hook, every peer
	var cosmetic: bool = false             # draw only: no damage / cryo / emp / arc / aoe side effects
	var silent: bool = false               # no PM impact sfx
	var invisible: bool = false            # no mesh / tracer / impact fx (host-side damage carrier)


class _TrailSlot extends RefCounted:
	var active: bool = false
	var root: Node3D = null
	var mesh_inst: MeshInstance3D = null
	var material: StandardMaterial3D = null
	var age: float = 0.0
	var duration: float = 0.45
	var base_energy: float = 8.0
	var base_color: Color = COLOR_RAIL_GOLD
	var base_radius: float = 1.0
	var length: float = 1.0
	var spawn_seq: int = 0


class _FxSlot extends RefCounted:
	var active: bool = false
	var mesh_inst: MeshInstance3D = null
	var material: StandardMaterial3D = null
	var is_ring: bool = false
	var age: float = 0.0
	var duration: float = 0.6
	var start_scale: float = 0.3
	var end_scale: float = 6.0
	var base_energy: float = 6.0
	var base_color: Color = COLOR_EMP_CYAN
	var spawn_seq: int = 0


var last_emp_wave: Vector4 = Vector4(0.0, 0.0, 0.0, -1.0)
var last_rail_end_pos: Vector3 = Vector3.ZERO

var _pools_initialized: bool = false
var _can_update_shader_globals: bool = false

var _proj_container: Node3D = null
var _trail_container: Node3D = null
var _fx_container: Node3D = null

var _projectile_pool: Array[_ProjectileSlot] = []
var _trail_pool: Array[_TrailSlot] = []
var _fx_pool: Array[_FxSlot] = []

var _proj_capsule_mesh: CapsuleMesh = null
var _proj_tracer_mesh: CylinderMesh = null
var _grenade_sphere_mesh: SphereMesh = null
var _proj_collision_sphere: SphereShape3D = null
var _rail_cylinder_mesh: CylinderMesh = null
var _emp_ring_mesh: TorusMesh = null
var _burst_sphere_mesh: SphereMesh = null
var _query_sphere: SphereShape3D = null

var _spawn_counter: int = 0
var _apply_damage_arg_count_cache: Dictionary = {}  # script_id/class_name -> int
var _cryo_shot_applied: Dictionary = {}  # "shot_id:target_instance_id" -> true

var _emp_wave_active: bool = false
var _emp_wave_origin: Vector3 = Vector3.ZERO
var _emp_wave_elapsed: float = 0.0
var _emp_wave_duration: float = 0.75
var _emp_wave_max_radius: float = 14.0


func _ready() -> void:
	add_to_group(&"projectile_manager")
	_can_update_shader_globals = _detect_shader_global_support(&"global_emp_wave")
	_ensure_pools_initialized()


func _exit_tree() -> void:
	_reset_emp_wave()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if not _pools_initialized:
		return
	_update_trails(dt)
	_update_fx(dt)
	_update_emp_wave(dt)


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	if not _pools_initialized:
		return
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	var pool_len: int = _projectile_pool.size()
	var max_seq_before_step: int = _spawn_counter
	for i: int in range(pool_len):
		var slot: _ProjectileSlot = _projectile_pool[i]
		if not slot.active or slot.spawn_seq > max_seq_before_step:
			continue
		if slot.is_grenade:
			_step_grenade(slot, dt, space_state)
		else:
			_step_projectile(slot, dt, space_state)


# ==============================================================================
# Public Frozen Cross-M3 API (sub_orch_m3/SCOPE.md §2 & sub_orch_m3c/SCOPE.md §3)
# ==============================================================================

func spawn_projectile(
	origin: Vector3,
	direction: Vector3,
	speed: float,
	damage: float,
	owner_node: Node,
	is_player: bool = true,
	damage_type: StringName = &"kinetic",
	extra: Dictionary = {}
) -> Node3D:
	_ensure_pools_initialized()
	if not origin.is_finite():
		return null

	var safe_dir: Vector3 = _sanitize_direction(direction, Vector3.FORWARD)
	var safe_speed: float = _sanitize_float(speed, 120.0, 0.0, 2000.0)
	var safe_damage: float = _sanitize_float(damage, 0.0, 0.0, 100000.0)
	var safe_dtype: StringName = damage_type if damage_type != &"" else &"kinetic"
	var safe_gravity: float = _sanitize_float(extra.get("gravity", 0.0), 0.0, -200.0, 200.0)
	var safe_aoe: float = _sanitize_float(extra.get("aoe_radius", 0.0), 0.0, 0.0, 200.0)
	var safe_cryo: float = _sanitize_float(extra.get("cryo_stacks", 0.0), 0.0, 0.0, 20.0)
	var safe_cryo_shot_id: int = 0
	var raw_cryo_shot_id: Variant = extra.get("cryo_shot_id", 0)
	if raw_cryo_shot_id is int:
		safe_cryo_shot_id = maxi(0, raw_cryo_shot_id as int)
	elif raw_cryo_shot_id is float and is_finite(raw_cryo_shot_id as float):
		safe_cryo_shot_id = maxi(0, int(raw_cryo_shot_id as float))
	var safe_emp_dur: float = _sanitize_float(extra.get("emp_duration", 0.0), 0.0, 0.0, 60.0)
	var safe_lifetime: float = _sanitize_float(extra.get("lifetime_sec", 3.5), 3.5, 0.05, 60.0)
	var safe_scale: float = _sanitize_float(extra.get("scale", 1.0), 1.0, 0.1, 10.0)
	var use_arc_pin: bool = bool(extra.get("arc_pin", false))
	var safe_arc_damage: float = _sanitize_float(extra.get("arc_damage", 45.0), 45.0, 0.0, 10000.0)
	var safe_arc_radius: float = _sanitize_float(extra.get("arc_radius", 10.0), 10.0, 0.5, 100.0)
	var allow_hit_enemies: bool = bool(extra.get("hit_enemies", false))
	var safe_crit_mult: float = 0.0
	if extra.has("crit_multiplier"):
		safe_crit_mult = _sanitize_float(extra.get("crit_multiplier", 0.0), 0.0, 0.5, 10.0)
	var safe_shield_mult: float = 0.0
	if extra.has("shield_multiplier"):
		safe_shield_mult = _sanitize_float(extra.get("shield_multiplier", 0.0), 0.0, 0.5, 10.0)

	var color_val: Color = _default_projectile_color(safe_dtype, is_player)
	if extra.has("color") and extra["color"] is Color:
		color_val = extra["color"] as Color

	var slot: _ProjectileSlot = _acquire_projectile_slot()
	_reset_projectile_slot_state(slot)

	_spawn_counter += 1
	slot.active = true
	slot.is_grenade = false
	slot.grenade_type = &""
	slot.spawn_origin = origin
	slot.position = origin
	slot.velocity = safe_dir * safe_speed
	slot.gravity = safe_gravity
	slot.damage = safe_damage
	slot.damage_type = safe_dtype
	slot.is_player = is_player
	slot.hit_enemies = allow_hit_enemies
	slot.owner_ref = weakref(owner_node) if (owner_node != null and is_instance_valid(owner_node)) else null
	slot.exclude_rids = _collect_owner_exclude_rids(owner_node)
	slot.age = 0.0
	slot.lifetime_sec = safe_lifetime
	slot.aoe_radius = safe_aoe
	slot.cryo_stacks = safe_cryo
	slot.cryo_shot_id = safe_cryo_shot_id
	slot.emp_duration = safe_emp_dur
	slot.arc_pin = use_arc_pin
	slot.arc_damage = safe_arc_damage
	slot.arc_radius = safe_arc_radius
	slot.crit_multiplier = safe_crit_mult
	slot.shield_multiplier = safe_shield_mult
	slot.tracer_max_length = clampf(safe_speed * 0.015, 0.9, 3.2) if is_player else clampf(safe_speed * 0.012, 0.65, 1.8)
	if safe_cryo > 0.0:
		slot.tracer_max_length = minf(slot.tracer_max_length, 1.35)
	slot.base_scale = safe_scale
	slot.spawn_seq = _spawn_counter
	var raw_on_hit: Variant = extra.get("on_hit", null)
	slot.on_hit = raw_on_hit if (raw_on_hit is Callable and (raw_on_hit as Callable).is_valid()) else Callable()
	var raw_on_impact: Variant = extra.get("on_impact", null)
	slot.on_impact = raw_on_impact if (raw_on_impact is Callable and (raw_on_impact as Callable).is_valid()) else Callable()
	slot.cosmetic = bool(extra.get("cosmetic", false))
	slot.silent = bool(extra.get("silent", false))
	slot.invisible = bool(extra.get("invisible", false))

	if is_player:
		PhysicsLayersScript.configure_player_projectile(slot.node)
	else:
		PhysicsLayersScript.configure_enemy_projectile(slot.node)
		if allow_hit_enemies:
			slot.node.collision_mask = PhysicsLayersScript.MASK_PROJ_ENEMY | PhysicsLayersScript.ENEMIES_NPCS

	slot.node.set_meta(&"collision_layer", slot.node.collision_layer)
	slot.node.set_meta(&"collision_mask", slot.node.collision_mask)
	slot.node.set_meta(&"damage_type", safe_dtype)
	slot.node.set_meta(&"is_player", is_player)
	slot.node.set_meta(&"is_grenade", false)
	slot.node.set_meta(&"grenade_type", &"")

	slot.mesh_inst.mesh = _proj_capsule_mesh
	slot.mesh_inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	slot.mesh_inst.scale = Vector3.ONE * safe_scale
	slot.material.albedo_color = color_val
	slot.material.emission = color_val
	slot.material.emission_energy_multiplier = 6.5 if not use_arc_pin else 8.5

	if slot.tracer_inst != null and slot.tracer_mat != null:
		var show_tracer: bool = safe_aoe <= 0.0 and safe_speed >= 25.0
		slot.tracer_inst.visible = show_tracer
		if show_tracer:
			var t_col := Color(color_val.r, color_val.g, color_val.b, 0.85 if is_player else 0.72)
			slot.tracer_mat.albedo_color = t_col
			slot.tracer_mat.emission = color_val
			slot.tracer_mat.emission_energy_multiplier = 7.5 if is_player else 5.5
			var init_len: float = 0.28
			var t_rad: float = (1.15 if is_player else 0.90) * clampf(safe_scale, 0.65, 1.6)
			slot.tracer_inst.scale = Vector3(t_rad, init_len, t_rad)
			slot.tracer_inst.position = Vector3(0.0, 0.0, init_len * 0.5)

	if slot.invisible and slot.tracer_inst != null:
		slot.tracer_inst.visible = false

	var frame: Basis = MathGeoScript.compute_up_stabilized_frame(safe_dir)
	_set_node_world_transform(slot.node, origin, frame)
	slot.node.visible = not slot.invisible
	return slot.node


func fire_hitscan_rail(
	origin: Vector3,
	direction: Vector3,
	max_range: float,
	damage: float,
	owner_node: Node,
	max_pierce: int = 3,
	is_player: bool = true,
	damage_type: StringName = &"railgun",
	visual_origin: Vector3 = Vector3.INF
) -> Array[Dictionary]:
	_ensure_pools_initialized()
	var results: Array[Dictionary] = []
	if not origin.is_finite() or not direction.is_finite():
		return results
	if direction.length_squared() <= 1e-10:
		return results

	var safe_dir: Vector3 = direction.normalized()
	var safe_range: float = _sanitize_float(max_range, 160.0, 0.1, 2000.0)
	var safe_damage: float = _sanitize_float(damage, 260.0, 0.0, 100000.0)
	var pierce_limit: int = clampi(max_pierce, 1, 16)
	var safe_dtype: StringName = damage_type if damage_type != &"" else &"railgun"
	var safe_owner: Node = owner_node if (owner_node != null and is_instance_valid(owner_node)) else null

	var end_pos: Vector3 = origin + safe_dir * safe_range
	var beam_end: Vector3 = end_pos
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()

	if space_state != null:
		var query_mask: int = get_projectile_mask(is_player)
		var exclude_rids: Array[RID] = _collect_owner_exclude_rids(safe_owner)
		var damaged_target_ids: Dictionary = {}
		var pierced_count: int = 0
		var max_iters: int = pierce_limit * 6 + TRIGGER_PASSTHROUGH_MAX_STEPS

		for _iter: int in range(max_iters):
			var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				origin, end_pos, query_mask, exclude_rids, true, true
			)
			query.hit_from_inside = true
			var hit: Dictionary = space_state.intersect_ray(query)
			if hit.is_empty():
				break

			var hit_rid: RID = hit.get("rid", RID())
			if hit_rid.is_valid() and not exclude_rids.has(hit_rid):
				exclude_rids.append(hit_rid)

			var collider: Object = hit.get("collider")
			if collider == null or not is_instance_valid(collider):
				continue

			if _is_non_damageable_trigger(collider):
				continue

			var hit_pos: Vector3 = hit.get("position", end_pos)
			if not hit_pos.is_finite():
				hit_pos = end_pos
			var hit_normal: Vector3 = hit.get("normal", -safe_dir)
			if not hit_normal.is_finite():
				hit_normal = -safe_dir

			var is_world_static: bool = (
				collider is CollisionObject3D
				and PhysicsLayersScript.is_in_layer(collider as CollisionObject3D, PhysicsLayersScript.WORLD_STATIC)
			)
			if is_world_static:
				var static_target: Node = _resolve_damage_target(collider)
				var static_damageable: bool = (
					static_target != null
					and not ("is_damageable" in static_target and not bool(static_target.get("is_damageable")))
				)
				if static_damageable and not _is_same_or_related_owner(static_target, safe_owner):
					var static_tid: int = static_target.get_instance_id()
					if not damaged_target_ids.has(static_tid):
						damaged_target_ids[static_tid] = true
						var static_wp: bool = _is_weakpoint_collider(collider)
						var static_wp_area: Area3D = collider as Area3D if (static_wp and collider is Area3D) else null
						var static_wp_mult: float = _get_weakpoint_multiplier(collider) if static_wp else 1.0
						var static_dealt: float = _apply_hit_damage(
							static_target, safe_damage, hit_pos, safe_owner, safe_dtype,
							static_wp, static_wp_area, static_wp_mult
						)
						if static_dealt > 0.0 or safe_damage <= 0.0:
							results.append({
								"collider": collider,
								"target": static_target,
								"position": hit_pos,
								"normal": hit_normal,
								"is_weakpoint": static_wp,
								"damage_dealt": static_dealt,
							})
				beam_end = hit_pos
				_spawn_fx_burst(hit_pos, 0.25, 1.35, 0.28, COLOR_RAIL_GOLD, 6.5)
				if is_player:
					_play_throttled_impact_sfx(hit_pos, false, false)
				break

			var target: Node = _resolve_damage_target(collider)
			if target == null:
				continue
			if _is_same_or_related_owner(target, safe_owner):
				continue
			if "is_damageable" in target and not bool(target.get("is_damageable")):
				continue

			var tid: int = target.get_instance_id()
			if damaged_target_ids.has(tid):
				continue

			var hit_collider: Object = collider
			var is_wp: bool = _is_weakpoint_collider(collider)
			var wp_area: Area3D = collider as Area3D if (is_wp and collider is Area3D) else null
			var wp_mult: float = _get_weakpoint_multiplier(collider) if is_wp else 1.0

			if not is_wp:
				var probed_wp: Area3D = _probe_front_recessed_weakpoint(
					space_state, hit_pos, safe_dir, target, query_mask, exclude_rids
				)
				if probed_wp != null:
					is_wp = true
					wp_area = probed_wp
					wp_mult = _get_weakpoint_multiplier(probed_wp)
					hit_collider = probed_wp

			damaged_target_ids[tid] = true
			var target_rids: Array[RID] = _collect_owner_exclude_rids(target)
			for trid: RID in target_rids:
				if trid.is_valid() and not exclude_rids.has(trid):
					exclude_rids.append(trid)

			var was_alive_before: bool = not _is_target_dead(target)
			var dealt: float = _apply_hit_damage(
				target, safe_damage, hit_pos, safe_owner, safe_dtype,
				is_wp, wp_area, wp_mult
			)
			var genuinely_hit: bool = (dealt > 0.0) or (safe_damage <= 0.0 and was_alive_before)
			if not genuinely_hit:
				continue

			results.append({
				"collider": hit_collider,
				"target": target,
				"position": hit_pos,
				"normal": hit_normal,
				"is_weakpoint": is_wp,
				"damage_dealt": dealt,
			})
			if is_wp:
				_spawn_fx_burst(hit_pos, 0.28, 1.45, 0.28, COLOR_RAIL_GOLD, 9.5)
				_spawn_fx_ring(hit_pos, 0.22, 1.25, 0.24, COLOR_RAIL_GOLD, 8.0)
				_play_throttled_impact_sfx(hit_pos, true, true)
			else:
				_spawn_fx_burst(hit_pos, 0.22, 1.15, 0.24, COLOR_RAIL_GOLD, 7.5)
				if is_player:
					_play_throttled_impact_sfx(hit_pos, false, true)

			pierced_count += 1
			if pierced_count >= pierce_limit:
				beam_end = hit_pos
				break

	last_rail_end_pos = beam_end
	var beam_start: Vector3 = origin
	if visual_origin.is_finite() and visual_origin.distance_squared_to(beam_end) > 0.01:
		beam_start = visual_origin
	_spawn_trail(beam_start, beam_end, COLOR_RAIL_GOLD, 0.45, 8.0, 1.0)
	# Player shots: WeaponRig plays the weapon `fire` event. PM only voices AI/turret railguns (audio double-trigger §4).
	if not is_player:
		_play_sfx_3d(&"sfx_lorentz_railgun", origin, 0.0)
	return results


func spawn_grenade(
	origin: Vector3,
	velocity: Vector3,
	grenade_type: StringName,
	owner_node: Node
) -> Node3D:
	_ensure_pools_initialized()
	if not origin.is_finite():
		return null

	var safe_vel: Vector3 = velocity if velocity.is_finite() else Vector3(0.0, 4.0, -12.0)
	if safe_vel.length_squared() > 120.0 * 120.0:
		safe_vel = safe_vel.normalized() * 120.0

	var resolved_type: StringName = grenade_type
	if resolved_type != SchemasScript.GRENADE_EMP and resolved_type != SchemasScript.GRENADE_THERMITE:
		resolved_type = SchemasScript.GRENADE_THERMITE

	var is_player_owner: bool = true
	if owner_node != null and is_instance_valid(owner_node) and owner_node.is_in_group(&"enemies"):
		is_player_owner = _is_effective_player_faction(owner_node, false)

	var slot: _ProjectileSlot = _acquire_projectile_slot()
	_reset_projectile_slot_state(slot)

	_spawn_counter += 1
	slot.active = true
	slot.is_grenade = true
	slot.grenade_type = resolved_type
	slot.position = origin
	slot.velocity = safe_vel
	slot.gravity = GRENADE_GRAVITY
	slot.is_player = is_player_owner
	slot.damage_type = &"emp" if resolved_type == SchemasScript.GRENADE_EMP else &"thermite"
	slot.damage = GRENADE_EMP_DAMAGE if resolved_type == SchemasScript.GRENADE_EMP else GRENADE_THERMITE_DAMAGE
	slot.aoe_radius = GRENADE_EMP_RADIUS if resolved_type == SchemasScript.GRENADE_EMP else GRENADE_THERMITE_RADIUS
	slot.emp_duration = GRENADE_EMP_STUN_SEC if resolved_type == SchemasScript.GRENADE_EMP else 0.0
	slot.owner_ref = weakref(owner_node) if (owner_node != null and is_instance_valid(owner_node)) else null
	slot.exclude_rids = _collect_owner_exclude_rids(owner_node)
	slot.age = 0.0
	slot.fuse_sec = GRENADE_FUSE_SEC
	slot.lifetime_sec = GRENADE_FUSE_SEC + 0.1
	slot.bounce_count = 0
	slot.max_bounces = GRENADE_MAX_BOUNCES
	slot.is_settled = false
	slot.spawn_seq = _spawn_counter

	if is_player_owner:
		PhysicsLayersScript.configure_player_projectile(slot.node)
	else:
		PhysicsLayersScript.configure_enemy_projectile(slot.node)

	slot.node.set_meta(&"collision_layer", slot.node.collision_layer)
	slot.node.set_meta(&"collision_mask", slot.node.collision_mask)
	slot.node.set_meta(&"damage_type", slot.damage_type)
	slot.node.set_meta(&"is_player", is_player_owner)
	slot.node.set_meta(&"is_grenade", true)
	slot.node.set_meta(&"grenade_type", resolved_type)

	var grenade_color: Color = COLOR_EMP_CYAN if resolved_type == SchemasScript.GRENADE_EMP else COLOR_THERMITE_ORANGE
	slot.mesh_inst.mesh = _grenade_sphere_mesh
	slot.mesh_inst.rotation = Vector3.ZERO
	slot.mesh_inst.scale = Vector3.ONE
	slot.material.albedo_color = grenade_color
	slot.material.emission = grenade_color
	slot.material.emission_energy_multiplier = 4.5
	if slot.tracer_inst != null:
		slot.tracer_inst.visible = false

	_set_node_world_transform(slot.node, origin, Basis.IDENTITY)
	slot.node.visible = true
	return slot.node


func detonate_emp(
	world_pos: Vector3,
	radius: float = 12.0,
	stun_sec: float = 8.0,
	damage: float = 95.0,
	source: Node = null
) -> int:
	return _detonate_emp_internal(world_pos, radius, stun_sec, damage, source, false, true)


func detonate_thermite(
	world_pos: Vector3,
	radius: float = 8.0,
	damage: float = 220.0,
	source: Node = null
) -> int:
	return _detonate_thermite_internal(world_pos, radius, damage, source, false, true)


func _detonate_emp_internal(
	world_pos: Vector3,
	radius: float,
	stun_sec: float,
	damage: float,
	source: Node,
	is_player_faction: bool,
	allow_hit_enemies: bool
) -> int:
	_ensure_pools_initialized()
	if not world_pos.is_finite():
		return 0

	var safe_radius: float = _sanitize_float(radius, 12.0, 0.1, 200.0)
	var safe_stun: float = _sanitize_float(stun_sec, 8.0, 0.0, 60.0)
	var safe_damage: float = _sanitize_float(damage, 95.0, 0.0, 100000.0)
	var safe_source: Node = source if (source != null and is_instance_valid(source)) else null

	var targets: Array[Node] = _discover_detonation_targets(
		world_pos, safe_radius, safe_source, is_player_faction, allow_hit_enemies
	)
	var affected: int = 0
	for target: Node in targets:
		if not is_instance_valid(target):
			continue
		if _is_target_dead(target):
			continue
		if target.has_method(&"apply_emp"):
			target.call(&"apply_emp", safe_stun, safe_damage, safe_source)
			affected += 1
		elif target.has_method(&"apply_damage") or target.is_in_group(&"player"):
			_apply_hit_damage(target, safe_damage, world_pos, safe_source, &"emp", false, null, 1.0)
			affected += 1

	_start_emp_wave(world_pos, safe_radius)
	_spawn_fx_ring(world_pos, 0.35, safe_radius, 0.65, COLOR_EMP_CYAN, 7.5)
	_spawn_fx_burst(world_pos, 0.4, safe_radius * 0.45, 0.35, COLOR_EMP_CYAN, 6.0)

	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"emp_detonated"):
		bus.emit_signal(&"emp_detonated", world_pos, safe_radius)
	else:
		_play_sfx_3d(&"sfx_emp_blast", world_pos, 0.0)
	return affected


func _detonate_thermite_internal(
	world_pos: Vector3,
	radius: float,
	damage: float,
	source: Node,
	is_player_faction: bool,
	allow_hit_enemies: bool
) -> int:
	_ensure_pools_initialized()
	if not world_pos.is_finite():
		return 0

	var safe_radius: float = _sanitize_float(radius, 8.0, 0.1, 200.0)
	var safe_damage: float = _sanitize_float(damage, 220.0, 0.0, 100000.0)
	var safe_source: Node = source if (source != null and is_instance_valid(source)) else null

	var targets: Array[Node] = _discover_detonation_targets(
		world_pos, safe_radius, safe_source, is_player_faction, allow_hit_enemies
	)
	var affected: int = 0
	for target: Node in targets:
		if not is_instance_valid(target):
			continue
		if _is_target_dead(target):
			continue
		if target.has_method(&"apply_damage") or target.is_in_group(&"player"):
			_apply_hit_damage(target, safe_damage, world_pos, safe_source, &"thermite", false, null, 1.0)
			affected += 1

	_spawn_fx_burst(world_pos, 0.5, safe_radius * 0.85, 0.55, COLOR_THERMITE_ORANGE, 8.0)
	_spawn_fx_ring(world_pos, 0.4, safe_radius, 0.50, COLOR_THERMITE_ORANGE, 6.5)
	_play_sfx_3d(&"sfx_explosion", world_pos, 0.0)
	return affected


# ==============================================================================
# Inspection, Layer & Lifecycle Helpers
# ==============================================================================

func get_projectile_layer(is_player: bool) -> int:
	return PhysicsLayersScript.PROJ_PLAYER if is_player else PhysicsLayersScript.PROJ_ENEMY


func get_projectile_mask(is_player: bool) -> int:
	return PhysicsLayersScript.MASK_PROJ_PLAYER if is_player else PhysicsLayersScript.MASK_PROJ_ENEMY


func get_emp_wave_state() -> Vector4:
	return last_emp_wave


func get_active_projectile_count() -> int:
	var count: int = 0
	for slot: _ProjectileSlot in _projectile_pool:
		if slot.active:
			count += 1
	return count


func get_pool_stats() -> Dictionary:
	var active_proj: int = 0
	for p: _ProjectileSlot in _projectile_pool:
		if p.active:
			active_proj += 1
	var active_trails: int = 0
	for t: _TrailSlot in _trail_pool:
		if t.active:
			active_trails += 1
	var active_fx: int = 0
	for f: _FxSlot in _fx_pool:
		if f.active:
			active_fx += 1
	return {
		"projectile_pool_size": _projectile_pool.size(),
		"active_projectiles": active_proj,
		"trail_pool_size": _trail_pool.size(),
		"active_trails": active_trails,
		"fx_pool_size": _fx_pool.size(),
		"active_fx": active_fx,
	}


func clear_all() -> void:
	for p: _ProjectileSlot in _projectile_pool:
		_recycle_projectile_slot(p)
	for t: _TrailSlot in _trail_pool:
		_recycle_trail_slot(t)
	for f: _FxSlot in _fx_pool:
		_recycle_fx_slot(f)
	_cryo_shot_applied.clear()
	_reset_emp_wave()


# ==============================================================================
# Pool Initialization & Recycling
# ==============================================================================

func _ensure_pools_initialized() -> void:
	if _pools_initialized:
		return
	_pools_initialized = true

	_proj_capsule_mesh = CapsuleMesh.new()
	_proj_capsule_mesh.radius = 0.045
	_proj_capsule_mesh.height = 0.34
	_proj_capsule_mesh.radial_segments = 8
	_proj_capsule_mesh.rings = 2

	_proj_tracer_mesh = CylinderMesh.new()
	_proj_tracer_mesh.top_radius = 0.006
	_proj_tracer_mesh.bottom_radius = 0.024
	_proj_tracer_mesh.height = 1.0
	_proj_tracer_mesh.radial_segments = 6
	_proj_tracer_mesh.rings = 1

	_grenade_sphere_mesh = SphereMesh.new()
	_grenade_sphere_mesh.radius = 0.11
	_grenade_sphere_mesh.height = 0.22
	_grenade_sphere_mesh.radial_segments = 10
	_grenade_sphere_mesh.rings = 6

	_proj_collision_sphere = SphereShape3D.new()
	_proj_collision_sphere.radius = 0.06

	_rail_cylinder_mesh = CylinderMesh.new()
	_rail_cylinder_mesh.top_radius = 0.035
	_rail_cylinder_mesh.bottom_radius = 0.035
	_rail_cylinder_mesh.height = 1.0
	_rail_cylinder_mesh.radial_segments = 8
	_rail_cylinder_mesh.rings = 1

	_emp_ring_mesh = TorusMesh.new()
	_emp_ring_mesh.inner_radius = 0.85
	_emp_ring_mesh.outer_radius = 1.0
	_emp_ring_mesh.rings = 24
	_emp_ring_mesh.ring_segments = 10

	_burst_sphere_mesh = SphereMesh.new()
	_burst_sphere_mesh.radius = 0.5
	_burst_sphere_mesh.height = 1.0
	_burst_sphere_mesh.radial_segments = 12
	_burst_sphere_mesh.rings = 8

	_query_sphere = SphereShape3D.new()
	_query_sphere.radius = 1.0

	_proj_container = Node3D.new()
	_proj_container.name = "ProjectilePool"
	add_child(_proj_container)

	_trail_container = Node3D.new()
	_trail_container.name = "TrailPool"
	add_child(_trail_container)

	_fx_container = Node3D.new()
	_fx_container.name = "FxPool"
	add_child(_fx_container)

	for _i: int in range(INITIAL_PROJECTILE_POOL):
		_projectile_pool.append(_create_projectile_slot())
	for _i: int in range(INITIAL_TRAIL_POOL):
		_trail_pool.append(_create_trail_slot())
	for _i: int in range(INITIAL_FX_POOL):
		_fx_pool.append(_create_fx_slot())


func _create_projectile_slot() -> _ProjectileSlot:
	var slot := _ProjectileSlot.new()
	var area := Area3D.new()
	area.name = "PooledProjectile_%d" % _projectile_pool.size()
	area.monitoring = false
	area.monitorable = false
	area.visible = false
	PhysicsLayersScript.configure_player_projectile(area)

	var shape_node := CollisionShape3D.new()
	shape_node.name = "Shape"
	shape_node.shape = _proj_collision_sphere
	shape_node.disabled = true
	area.add_child(shape_node)

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLOR_KINETIC_PLAYER
	mat.emission_enabled = true
	mat.emission = COLOR_KINETIC_PLAYER
	mat.emission_energy_multiplier = 5.5

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Visual"
	mesh_inst.mesh = _proj_capsule_mesh
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	area.add_child(mesh_inst)

	var tracer_mat := StandardMaterial3D.new()
	tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tracer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tracer_mat.albedo_color = Color(COLOR_KINETIC_PLAYER.r, COLOR_KINETIC_PLAYER.g, COLOR_KINETIC_PLAYER.b, 0.85)
	tracer_mat.emission_enabled = true
	tracer_mat.emission = COLOR_KINETIC_PLAYER
	tracer_mat.emission_energy_multiplier = 7.5
	tracer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var tracer_inst := MeshInstance3D.new()
	tracer_inst.name = "Tracer"
	tracer_inst.mesh = _proj_tracer_mesh
	tracer_inst.material_override = tracer_mat
	tracer_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracer_inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	tracer_inst.visible = false
	area.add_child(tracer_inst)

	_proj_container.add_child(area)
	slot.node = area
	slot.shape_node = shape_node
	slot.mesh_inst = mesh_inst
	slot.material = mat
	slot.tracer_inst = tracer_inst
	slot.tracer_mat = tracer_mat
	return slot


func _acquire_projectile_slot() -> _ProjectileSlot:
	for slot: _ProjectileSlot in _projectile_pool:
		if not slot.active:
			return slot
	if _projectile_pool.size() < MAX_PROJECTILE_POOL:
		var created: _ProjectileSlot = _create_projectile_slot()
		_projectile_pool.append(created)
		return created
	var oldest: _ProjectileSlot = _projectile_pool[0]
	for slot: _ProjectileSlot in _projectile_pool:
		if slot.spawn_seq < oldest.spawn_seq:
			oldest = slot
	_recycle_projectile_slot(oldest)
	return oldest


func _reset_projectile_slot_state(slot: _ProjectileSlot) -> void:
	slot.active = false
	slot.is_grenade = false
	slot.grenade_type = &""
	slot.spawn_origin = Vector3.ZERO
	slot.position = Vector3.ZERO
	slot.velocity = Vector3.ZERO
	slot.gravity = 0.0
	slot.damage = 0.0
	slot.damage_type = &"kinetic"
	slot.is_player = true
	slot.hit_enemies = false
	slot.owner_ref = null
	slot.exclude_rids.clear()
	slot.age = 0.0
	slot.lifetime_sec = 3.5
	slot.aoe_radius = 0.0
	slot.cryo_stacks = 0.0
	slot.cryo_shot_id = 0
	slot.emp_duration = 0.0
	slot.arc_pin = false
	slot.arc_damage = 45.0
	slot.arc_radius = 10.0
	slot.crit_multiplier = 0.0
	slot.shield_multiplier = 0.0
	slot.tracer_max_length = 2.0
	slot.bounce_count = 0
	slot.max_bounces = GRENADE_MAX_BOUNCES
	slot.fuse_sec = GRENADE_FUSE_SEC
	slot.is_settled = false
	slot.base_scale = 1.0
	slot.on_hit = Callable()
	slot.on_impact = Callable()
	slot.cosmetic = false
	slot.silent = false
	slot.invisible = false


func _recycle_projectile_slot(slot: _ProjectileSlot) -> void:
	_reset_projectile_slot_state(slot)
	if slot.tracer_inst != null and is_instance_valid(slot.tracer_inst):
		slot.tracer_inst.visible = false
	if slot.node != null and is_instance_valid(slot.node):
		slot.node.visible = false
		slot.node.position = Vector3.ZERO
		slot.node.basis = Basis.IDENTITY


func _create_trail_slot() -> _TrailSlot:
	var slot := _TrailSlot.new()
	var root := Node3D.new()
	root.name = "PooledTrail_%d" % _trail_pool.size()
	root.visible = false

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = COLOR_RAIL_GOLD
	mat.emission_enabled = true
	mat.emission = COLOR_RAIL_GOLD
	mat.emission_energy_multiplier = 8.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Beam"
	mesh_inst.mesh = _rail_cylinder_mesh
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	root.add_child(mesh_inst)

	_trail_container.add_child(root)
	slot.root = root
	slot.mesh_inst = mesh_inst
	slot.material = mat
	return slot


func _acquire_trail_slot() -> _TrailSlot:
	for slot: _TrailSlot in _trail_pool:
		if not slot.active:
			return slot
	if _trail_pool.size() < MAX_TRAIL_POOL:
		var created: _TrailSlot = _create_trail_slot()
		_trail_pool.append(created)
		return created
	var oldest: _TrailSlot = _trail_pool[0]
	for slot: _TrailSlot in _trail_pool:
		if slot.spawn_seq < oldest.spawn_seq:
			oldest = slot
	_recycle_trail_slot(oldest)
	return oldest


func _recycle_trail_slot(slot: _TrailSlot) -> void:
	slot.active = false
	slot.age = 0.0
	if slot.root != null and is_instance_valid(slot.root):
		slot.root.visible = false
		slot.root.scale = Vector3.ONE


func _create_fx_slot() -> _FxSlot:
	var slot := _FxSlot.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = COLOR_EMP_CYAN
	mat.emission_enabled = true
	mat.emission = COLOR_EMP_CYAN
	mat.emission_energy_multiplier = 6.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "PooledFx_%d" % _fx_pool.size()
	mesh_inst.mesh = _burst_sphere_mesh
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.visible = false

	_fx_container.add_child(mesh_inst)
	slot.mesh_inst = mesh_inst
	slot.material = mat
	return slot


func _acquire_fx_slot() -> _FxSlot:
	for slot: _FxSlot in _fx_pool:
		if not slot.active:
			return slot
	if _fx_pool.size() < MAX_FX_POOL:
		var created: _FxSlot = _create_fx_slot()
		_fx_pool.append(created)
		return created
	var oldest: _FxSlot = _fx_pool[0]
	for slot: _FxSlot in _fx_pool:
		if slot.spawn_seq < oldest.spawn_seq:
			oldest = slot
	_recycle_fx_slot(oldest)
	return oldest


func _recycle_fx_slot(slot: _FxSlot) -> void:
	slot.active = false
	slot.age = 0.0
	if slot.mesh_inst != null and is_instance_valid(slot.mesh_inst):
		slot.mesh_inst.visible = false
		slot.mesh_inst.scale = Vector3.ONE


# ==============================================================================
# Swept Projectile & Grenade Simulation (120 Hz)
# ==============================================================================

func _step_projectile(
	slot: _ProjectileSlot,
	dt: float,
	space_state: PhysicsDirectSpaceState3D
) -> void:
	slot.age += dt
	if slot.age >= slot.lifetime_sec:
		_recycle_projectile_slot(slot)
		return

	var prev_pos: Vector3 = slot.position
	slot.velocity.y -= slot.gravity * dt
	var next_pos: Vector3 = prev_pos + slot.velocity * dt
	if not next_pos.is_finite():
		_recycle_projectile_slot(slot)
		return

	var seg: Vector3 = next_pos - prev_pos
	var seg_len_sq: float = seg.length_squared()
	var owner_node: Node = _resolve_weak_owner(slot.owner_ref)

	if space_state != null and seg_len_sq > 1e-10:
		var seg_dir: Vector3 = seg / sqrt(seg_len_sq)
		var query_mask: int = get_projectile_mask(slot.is_player)
		if not slot.is_player and slot.hit_enemies:
			query_mask |= PhysicsLayersScript.ENEMIES_NPCS

		var step_exclude: Array[RID] = slot.exclude_rids.duplicate()
		var hit: Dictionary = {}

		for _step: int in range(TRIGGER_PASSTHROUGH_MAX_STEPS):
			var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				prev_pos, next_pos, query_mask, step_exclude, true, true
			)
			query.hit_from_inside = true
			var candidate_hit: Dictionary = space_state.intersect_ray(query)
			if candidate_hit.is_empty():
				break

			var collider: Object = candidate_hit.get("collider")
			var hit_rid: RID = candidate_hit.get("rid", RID())
			if collider == null or not is_instance_valid(collider):
				if hit_rid.is_valid():
					step_exclude.append(hit_rid)
				continue

			if _is_non_damageable_trigger(collider):
				if hit_rid.is_valid():
					step_exclude.append(hit_rid)
				continue

			var resolved_check: Node = _resolve_damage_target(collider)
			if resolved_check != null and _is_same_or_related_owner(resolved_check, owner_node):
				if hit_rid.is_valid():
					step_exclude.append(hit_rid)
				continue

			hit = candidate_hit
			break

		if not hit.is_empty():
			var hit_pos: Vector3 = hit.get("position", next_pos)
			if not hit_pos.is_finite():
				hit_pos = next_pos
			var collider: Object = hit.get("collider")
			# Snapshot slot payload and recycle BEFORE impact callbacks so re-entrant
			# spawn_projectile() at full pool (256/256) never gets clobbered.
			var impact_spawn_origin: Vector3 = slot.spawn_origin
			var impact_damage: float = slot.damage
			var impact_dtype: StringName = slot.damage_type
			var impact_is_player: bool = slot.is_player
			var impact_hit_enemies: bool = slot.hit_enemies
			var impact_gravity: float = slot.gravity
			var impact_aoe: float = slot.aoe_radius
			var impact_cryo: float = slot.cryo_stacks
			var impact_cryo_shot_id: int = slot.cryo_shot_id
			var impact_emp_dur: float = slot.emp_duration
			var impact_arc_pin: bool = slot.arc_pin
			var impact_arc_damage: float = slot.arc_damage
			var impact_arc_radius: float = slot.arc_radius
			var impact_crit_mult: float = slot.crit_multiplier
			var impact_shield_mult: float = slot.shield_multiplier
			var impact_flags: Dictionary = {
				"on_hit": slot.on_hit,
				"on_impact": slot.on_impact,
				"cosmetic": slot.cosmetic,
				"silent": slot.silent,
				"invisible": slot.invisible,
				"normal": hit.get("normal", -seg_dir),
			}
			_recycle_projectile_slot(slot)
			_handle_projectile_impact(
				collider, hit_pos, seg_dir, owner_node, space_state, query_mask, step_exclude,
				impact_damage, impact_dtype, impact_is_player, impact_hit_enemies,
				impact_aoe, impact_cryo, impact_cryo_shot_id, impact_emp_dur,
				impact_arc_pin, impact_arc_damage, impact_arc_radius,
				impact_spawn_origin, impact_gravity, impact_crit_mult, impact_shield_mult,
				impact_flags
			)
			return

	slot.position = next_pos
	var orient_dir: Vector3 = _sanitize_direction(slot.velocity, Vector3.FORWARD)
	var frame: Basis = MathGeoScript.compute_up_stabilized_frame(orient_dir)
	_set_node_world_transform(slot.node, slot.position, frame)
	if slot.tracer_inst != null and slot.tracer_inst.visible:
		var traveled: float = slot.spawn_origin.distance_to(slot.position)
		var t_len: float = clampf(traveled, 0.25, slot.tracer_max_length)
		var t_rad: float = (1.15 if slot.is_player else 0.90) * clampf(slot.base_scale, 0.65, 1.6)
		slot.tracer_inst.scale = Vector3(t_rad, t_len, t_rad)
		slot.tracer_inst.position = Vector3(0.0, 0.0, t_len * 0.5)


func _handle_projectile_impact(
	collider: Object,
	hit_pos: Vector3,
	seg_dir: Vector3,
	owner_node: Node,
	space_state: PhysicsDirectSpaceState3D,
	query_mask: int,
	exclude_rids: Array[RID],
	damage: float,
	damage_type: StringName,
	is_player: bool,
	hit_enemies: bool,
	aoe_radius: float,
	cryo_stacks: float,
	cryo_shot_id: int,
	emp_duration: float,
	arc_pin: bool,
	arc_damage: float,
	arc_radius: float,
	spawn_origin: Vector3 = Vector3.INF,
	gravity: float = 0.0,
	crit_multiplier: float = 0.0,
	shield_multiplier: float = 0.0,
	flags: Dictionary = {}
) -> void:
	var is_cosmetic: bool = bool(flags.get("cosmetic", false))
	var is_silent: bool = bool(flags.get("silent", false))
	var is_invisible: bool = bool(flags.get("invisible", false))
	var on_hit_cb: Callable = flags.get("on_hit", Callable())
	var on_impact_cb: Callable = flags.get("on_impact", Callable())
	var hit_normal: Vector3 = flags.get("normal", -seg_dir)
	# Damage authority: cosmetic replicas never deal damage, and in a networked session only the host does.
	var can_damage: bool = not is_cosmetic and _has_damage_authority()
	if not can_damage:
		var c_target: Node = _resolve_damage_target(collider)
		var c_wp: bool = _is_weakpoint_collider(collider)
		if not is_invisible:
			var c_color: Color = _default_projectile_color(damage_type, is_player)
			_spawn_player_impact_trail(is_player, gravity, spawn_origin, hit_pos, seg_dir, c_color, cryo_stacks)
			_spawn_fx_burst(hit_pos, 0.18, 0.85, 0.19, c_color, 6.2)
		if not is_silent and is_player:
			_play_throttled_impact_sfx(hit_pos, c_wp, c_target != null)
		_call_on_impact(on_impact_cb, hit_pos, hit_normal, c_target, c_wp)
		return
	# Dedicated EMP or Thermite AoE projectile delegates directly (zero double damage).
	if aoe_radius > 0.0 and damage_type == &"emp" and emp_duration > 0.0:
		_detonate_emp_internal(hit_pos, aoe_radius, emp_duration, damage, owner_node, is_player, hit_enemies)
		_call_on_impact(on_impact_cb, hit_pos, hit_normal, null, false)
		return
	if aoe_radius > 0.0 and damage_type == &"thermite":
		_detonate_thermite_internal(hit_pos, aoe_radius, damage, owner_node, is_player, hit_enemies)
		_call_on_impact(on_impact_cb, hit_pos, hit_normal, null, false)
		return

	var target: Node = _resolve_damage_target(collider)
	var is_wp: bool = _is_weakpoint_collider(collider)
	var wp_area: Area3D = collider as Area3D if (is_wp and collider is Area3D) else null
	var wp_mult: float = _get_weakpoint_multiplier(collider) if is_wp else 1.0

	if not is_wp and target != null and space_state != null:
		var probed_wp: Area3D = _probe_front_recessed_weakpoint(
			space_state, hit_pos, seg_dir, target, query_mask, exclude_rids
		)
		if probed_wp != null:
			is_wp = true
			wp_area = probed_wp
			wp_mult = _get_weakpoint_multiplier(probed_wp)

	var dealt: float = 0.0
	if target != null and is_instance_valid(target):
		if on_hit_cb.is_valid():
			# Weapon-owned damage path (WeaponContext.deal_damage emits damage_dealt / procs / kill feed itself).
			if on_hit_cb.get_argument_count() >= 4:
				on_hit_cb.call(target, hit_pos, damage, {
					"weakpoint": is_wp, "wp_area": wp_area, "wp_mult": wp_mult, "normal": hit_normal, "dir": seg_dir,
				})
			else:
				on_hit_cb.call(target, hit_pos, damage)
			dealt = damage
		else:
			dealt = _apply_hit_damage(
				target, damage, hit_pos, owner_node, damage_type,
				is_wp, wp_area, wp_mult, crit_multiplier, shield_multiplier
			)
			if dealt > 0.0 and _is_effective_player_faction(owner_node, is_player) and not target.is_in_group(&"player"):
				_emit_player_damage_dealt(owner_node, target, dealt, is_wp, hit_pos)
		if cryo_stacks > 0.0 and is_instance_valid(target) and target.has_method(&"apply_cryo"):
			var should_apply_cryo: bool = true
			if cryo_shot_id > 0:
				var cryo_key: String = "%d:%d" % [cryo_shot_id, target.get_instance_id()]
				if _cryo_shot_applied.has(cryo_key):
					should_apply_cryo = false
				else:
					if _cryo_shot_applied.size() >= 256:
						var active_prefix: String = "%d:" % cryo_shot_id
						var stale_keys: Array = []
						for k_var: Variant in _cryo_shot_applied.keys():
							if not String(k_var).begins_with(active_prefix):
								stale_keys.append(k_var)
						for stale_k: Variant in stale_keys:
							_cryo_shot_applied.erase(stale_k)
					_cryo_shot_applied[cryo_key] = true
			if should_apply_cryo:
				target.call(&"apply_cryo", cryo_stacks, owner_node)
		if emp_duration > 0.0 and is_instance_valid(target) and target.has_method(&"apply_emp"):
			# Pass 0.0 damage because direct hit damage was already applied above.
			target.call(&"apply_emp", emp_duration, 0.0, owner_node)

	if aoe_radius > 0.0:
		_apply_aoe_splash(
			hit_pos, aoe_radius, damage, damage_type,
			owner_node, is_player, hit_enemies, target
		)
		if not is_invisible:
			_spawn_fx_burst(hit_pos, 0.35, aoe_radius * 0.75, 0.45, COLOR_THERMITE_ORANGE, 7.0)
		if not is_silent:
			_play_sfx_3d(&"sfx_explosion", hit_pos, -2.0)
	else:
		var impact_color: Color = _default_projectile_color(damage_type, is_player)
		if not is_invisible:
			_spawn_player_impact_trail(is_player, gravity, spawn_origin, hit_pos, seg_dir, impact_color, cryo_stacks)
		if is_wp and dealt > 0.0:
			if not is_invisible:
				_spawn_fx_burst(hit_pos, 0.24, 1.15, 0.22, COLOR_RAIL_GOLD, 9.0)
				_spawn_fx_ring(hit_pos, 0.18, 0.95, 0.20, COLOR_RAIL_GOLD, 7.5)
			if not is_silent:
				_play_throttled_impact_sfx(hit_pos, true, true)
		else:
			if not is_invisible:
				_spawn_fx_burst(hit_pos, 0.18, 0.85, 0.19, impact_color, 6.2)
			if is_player and not is_silent:
				_play_throttled_impact_sfx(hit_pos, false, target != null and dealt > 0.0)

	if arc_pin:
		_trigger_arc_pin_chain(hit_pos, target, owner_node, arc_damage, arc_radius)
	_call_on_impact(on_impact_cb, hit_pos, hit_normal, target, is_wp)


func _spawn_player_impact_trail(is_player: bool, gravity: float, spawn_origin: Vector3, hit_pos: Vector3,
		seg_dir: Vector3, impact_color: Color, cryo_stacks: float) -> void:
	if not is_player or gravity != 0.0 or not spawn_origin.is_finite():
		return
	var travel_dist: float = spawn_origin.distance_to(hit_pos)
	if travel_dist < 0.35:
		return
	var trail_from: Vector3 = spawn_origin
	if travel_dist > 18.0:
		trail_from = hit_pos - seg_dir * 18.0
	var trail_rad: float = 0.22 if cryo_stacks > 0.0 else 0.30
	_spawn_trail(trail_from, hit_pos, impact_color, 0.085, 6.2, trail_rad)


func _call_on_impact(cb: Callable, pos: Vector3, normal: Vector3, target: Node, weakpoint: bool) -> void:
	if not cb.is_valid():
		return
	var safe_target: Node = target if (target != null and is_instance_valid(target)) else null
	cb.call(pos, normal, safe_target, weakpoint)


## Host-only damage (no multiplayer peer, offline peer, or the server).
func _has_damage_authority() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return true
	if mp.multiplayer_peer is OfflineMultiplayerPeer:
		return true
	return mp.is_server()


## Legacy (no on_hit) player-faction PM hits: emit EventBus.damage_dealt once, from the host.
func _emit_player_damage_dealt(owner_node: Node, target: Node, dealt: float, crit: bool, hit_pos: Vector3) -> void:
	var eb: Node = _event_bus()
	if eb == null or not eb.has_signal(&"damage_dealt"):
		return
	var peer: int = 1
	if owner_node != null and is_instance_valid(owner_node):
		if "peer_id" in owner_node:
			peer = int(owner_node.get("peer_id"))
		elif String(owner_node.name).is_valid_int():
			peer = int(String(owner_node.name))
	eb.emit_signal(&"damage_dealt", peer, target, dealt, crit, hit_pos)


func _step_grenade(
	slot: _ProjectileSlot,
	dt: float,
	space_state: PhysicsDirectSpaceState3D
) -> void:
	slot.age += dt
	var owner_node: Node = _resolve_weak_owner(slot.owner_ref)
	if slot.age >= slot.fuse_sec:
		var det_pos: Vector3 = slot.position
		var g_type: StringName = slot.grenade_type
		var g_is_player: bool = slot.is_player
		_recycle_projectile_slot(slot)
		_detonate_grenade(g_type, det_pos, owner_node, g_is_player)
		return

	if not slot.is_settled:
		var prev_pos: Vector3 = slot.position
		slot.velocity.y = maxf(slot.velocity.y - slot.gravity * dt, -50.0)
		var next_pos: Vector3 = prev_pos + slot.velocity * dt
		if not next_pos.is_finite():
			_recycle_projectile_slot(slot)
			return

		var seg: Vector3 = next_pos - prev_pos
		if space_state != null and seg.length_squared() > 1e-10:
			var query_mask: int = get_projectile_mask(slot.is_player)
			var step_exclude: Array[RID] = slot.exclude_rids.duplicate()
			var hit: Dictionary = {}

			for _step: int in range(TRIGGER_PASSTHROUGH_MAX_STEPS):
				var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
					prev_pos, next_pos, query_mask, step_exclude, true, true
				)
				query.hit_from_inside = true
				var candidate_hit: Dictionary = space_state.intersect_ray(query)
				if candidate_hit.is_empty():
					break
				var collider: Object = candidate_hit.get("collider")
				var hit_rid: RID = candidate_hit.get("rid", RID())
				if collider == null or not is_instance_valid(collider):
					if hit_rid.is_valid():
						step_exclude.append(hit_rid)
					continue
				if _is_non_damageable_trigger(collider):
					if hit_rid.is_valid():
						step_exclude.append(hit_rid)
					continue
				var resolved: Node = _resolve_damage_target(collider)
				if resolved != null and _is_same_or_related_owner(resolved, owner_node):
					if hit_rid.is_valid():
						step_exclude.append(hit_rid)
					continue
				hit = candidate_hit
				break

			if not hit.is_empty():
				var collider: Object = hit.get("collider")
				var hit_pos: Vector3 = hit.get("position", next_pos)
				if not hit_pos.is_finite():
					hit_pos = next_pos
				var target: Node = _resolve_damage_target(collider)
				var is_damageable_impact: bool = (
					target != null
					and (target.has_method(&"apply_damage") or target.has_method(&"apply_emp") or target.is_in_group(&"player"))
				)
				if is_damageable_impact:
					var g_type: StringName = slot.grenade_type
					var g_is_player: bool = slot.is_player
					_recycle_projectile_slot(slot)
					_detonate_grenade(g_type, hit_pos, owner_node, g_is_player)
					return

				# Bounce against static world / non-damageable solid geometry.
				var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
				var n: Vector3 = hit_normal.normalized() if (hit_normal.is_finite() and hit_normal.length_squared() > 1e-6) else Vector3.UP
				slot.position = hit_pos + n * 0.12
				slot.bounce_count += 1
				if slot.bounce_count > slot.max_bounces:
					slot.velocity = Vector3.ZERO
					slot.is_settled = true
				else:
					var vn: float = slot.velocity.dot(n)
					var v_norm: Vector3 = n * vn
					var v_tan: Vector3 = slot.velocity - v_norm
					slot.velocity = v_tan * GRENADE_TANGENT_DAMPING - v_norm * GRENADE_RESTITUTION
					if slot.velocity.length_squared() < 0.16:
						slot.velocity = Vector3.ZERO
						slot.is_settled = true
			else:
				slot.position = next_pos
		else:
			slot.position = next_pos

	_set_node_world_transform(slot.node, slot.position, Basis.IDENTITY)


func _detonate_grenade(
	grenade_type: StringName,
	det_pos: Vector3,
	owner_node: Node,
	is_player_faction: bool = true
) -> void:
	if grenade_type == SchemasScript.GRENADE_EMP:
		_detonate_emp_internal(
			det_pos, GRENADE_EMP_RADIUS, GRENADE_EMP_STUN_SEC, GRENADE_EMP_DAMAGE,
			owner_node, is_player_faction, true
		)
	else:
		_detonate_thermite_internal(
			det_pos, GRENADE_THERMITE_RADIUS, GRENADE_THERMITE_DAMAGE,
			owner_node, is_player_faction, true
		)


# ==============================================================================
# Arc-Pin Chain & AoE Splash Helpers
# ==============================================================================

func _trigger_arc_pin_chain(
	hit_pos: Vector3,
	direct_target: Node,
	owner_node: Node,
	arc_damage: float,
	arc_radius: float
) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var wetness: float = _resolve_rain_wetness()
	var effective_radius: float = arc_radius if wetness > ARC_PIN_WET_THRESHOLD else minf(arc_radius, ARC_PIN_DRY_MAX_RADIUS)
	var radius_sq: float = effective_radius * effective_radius

	var seen: Dictionary = {}
	if direct_target != null and is_instance_valid(direct_target):
		seen[direct_target.get_instance_id()] = true
	if owner_node != null and is_instance_valid(owner_node):
		seen[owner_node.get_instance_id()] = true

	var candidates: Array[Dictionary] = []
	for group_name: StringName in [&"enemies", &"hackable"]:
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if not is_instance_valid(node) or not (node is Node3D):
				continue
			var nid: int = node.get_instance_id()
			if seen.has(nid):
				continue
			if _is_same_or_related_owner(node, owner_node) or _is_target_dead(node):
				continue
			if not (node.has_method(&"apply_damage") or node.has_method(&"apply_emp")):
				continue
			var n3d: Node3D = node as Node3D
			if not n3d.global_position.is_finite():
				continue
			var dist_sq: float = hit_pos.distance_squared_to(n3d.global_position)
			if dist_sq <= radius_sq:
				seen[nid] = true
				candidates.append({
					"node": n3d,
					"pos": n3d.global_position,
					"dist_sq": dist_sq,
				})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist_sq"]) < float(b["dist_sq"])
	)

	var chain_count: int = mini(candidates.size(), ARC_PIN_MAX_CHAINS)
	for i: int in range(chain_count):
		var cand: Node3D = candidates[i]["node"] as Node3D
		if not is_instance_valid(cand) or _is_target_dead(cand):
			continue
		var cand_pos: Vector3 = candidates[i]["pos"] as Vector3
		_apply_hit_damage(cand, arc_damage, cand_pos, owner_node, &"emp", false, null, 1.0)
		if is_instance_valid(cand) and not _is_target_dead(cand) and cand.has_method(&"apply_emp"):
			cand.call(&"apply_emp", ARC_PIN_MICRO_EMP_SEC, 0.0, owner_node)
		_spawn_trail(hit_pos, cand_pos, COLOR_EMP_CYAN, 0.22, 7.5, 0.75)


func _apply_aoe_splash(
	world_pos: Vector3,
	radius: float,
	damage: float,
	damage_type: StringName,
	owner_node: Node,
	is_player: bool,
	hit_enemies: bool,
	direct_target: Node
) -> void:
	var targets: Array[Node] = _discover_detonation_targets(
		world_pos, radius, owner_node, is_player, hit_enemies
	)
	var direct_id: int = direct_target.get_instance_id() if (direct_target != null and is_instance_valid(direct_target)) else 0
	for target: Node in targets:
		if not is_instance_valid(target) or _is_target_dead(target):
			continue
		if target.get_instance_id() == direct_id:
			continue
		if not is_player and not hit_enemies and target.is_in_group(&"enemies"):
			continue
		if target.has_method(&"apply_damage") or target.is_in_group(&"player"):
			_apply_hit_damage(target, damage, world_pos, owner_node, damage_type, false, null, 1.0)


func _discover_detonation_targets(
	world_pos: Vector3,
	safe_radius: float,
	source: Node,
	is_player_faction: bool = false,
	allow_hit_enemies: bool = true
) -> Array[Node]:
	var candidate_map: Dictionary = {}  # instance_id -> Node
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()

	# Pass 1: Jolt sphere overlap (excludes WORLD_STATIC so buildings never exhaust 128 slots).
	if space_state != null:
		_query_sphere.radius = safe_radius
		var sq := PhysicsShapeQueryParameters3D.new()
		sq.shape = _query_sphere
		sq.transform = Transform3D(Basis.IDENTITY, world_pos)
		sq.collision_mask = MASK_DETONATION
		sq.collide_with_bodies = true
		sq.collide_with_areas = true
		var max_sanity_dist_sq: float = (safe_radius + 5.0) * (safe_radius + 5.0)
		var hits: Array[Dictionary] = space_state.intersect_shape(sq, 128)
		for hit: Dictionary in hits:
			var collider: Object = hit.get("collider")
			if _is_stale_physics_collider(collider):
				continue
			if _is_non_damageable_trigger(collider):
				continue
			if collider is Node3D:
				var cpos: Vector3 = (collider as Node3D).global_position
				if not cpos.is_finite() or cpos.distance_squared_to(world_pos) > max_sanity_dist_sq:
					continue
			var resolved: Node = _resolve_damage_target(collider)
			if resolved != null and is_instance_valid(resolved):
				if resolved != collider and _is_stale_physics_collider(resolved):
					continue
				if resolved is Node3D:
					var rpos: Vector3 = (resolved as Node3D).global_position
					if not rpos.is_finite() or rpos.distance_squared_to(world_pos) > max_sanity_dist_sq:
						continue
				candidate_map[resolved.get_instance_id()] = resolved

	# Pass 2: SceneTree group fallback (guarantees frame-0 accuracy before Jolt broadphase ticks).
	if is_inside_tree() and get_tree() != null:
		var radius_sq: float = safe_radius * safe_radius
		for group_name: StringName in [&"enemies", &"vehicles", &"hackable", &"player"]:
			for node: Node in get_tree().get_nodes_in_group(group_name):
				if not is_instance_valid(node) or not (node is Node3D):
					continue
				var n3d: Node3D = node as Node3D
				if not n3d.global_position.is_finite():
					continue
				if n3d.global_position.distance_squared_to(world_pos) <= radius_sq:
					var resolved: Node = _resolve_damage_target(n3d)
					if resolved != null and is_instance_valid(resolved):
						candidate_map[resolved.get_instance_id()] = resolved

	var effective_player_faction: bool = _is_effective_player_faction(source, is_player_faction)
	var occupied_player_vehicle_ids: Dictionary = (
		_collect_occupied_player_vehicle_ids() if effective_player_faction else {}
	)
	var out: Array[Node] = []
	for tid_variant: Variant in candidate_map.keys():
		var target: Node = candidate_map[tid_variant] as Node
		if target == null or not is_instance_valid(target):
			continue
		if _is_same_or_related_owner(target, source):
			continue
		if effective_player_faction:
			if _node_or_ancestor_in_group(target, &"player"):
				continue
			if _node_or_ancestor_in_id_set(target, occupied_player_vehicle_ids):
				continue
		elif not allow_hit_enemies and _node_or_ancestor_in_group(target, &"enemies"):
			continue
		out.append(target)
	return out


func _is_effective_player_faction(source: Node, is_player_faction: bool) -> bool:
	if is_player_faction:
		return true
	if source == null or not is_instance_valid(source):
		return false
	if _node_or_ancestor_in_group(source, &"player"):
		return true
	if source.has_method(&"is_iff_frenzied") and bool(source.call(&"is_iff_frenzied")):
		return true
	if source.has_meta(&"was_iff_frenzied_on_death") and bool(source.get_meta(&"was_iff_frenzied_on_death")):
		return true
	return false


func _collect_occupied_player_vehicle_ids() -> Dictionary:
	var vehicle_ids: Dictionary = {}
	if not is_inside_tree() or get_tree() == null:
		return vehicle_ids
	for raw_player: Node in get_tree().get_nodes_in_group(&"player"):
		if raw_player == null or not is_instance_valid(raw_player):
			continue
		if raw_player.has_method(&"is_in_vehicle") and bool(raw_player.call(&"is_in_vehicle")):
			if raw_player.has_method(&"get_active_vehicle"):
				var veh_v: Variant = raw_player.call(&"get_active_vehicle")
				if is_instance_valid(veh_v) and veh_v is Node:
					vehicle_ids[(veh_v as Node).get_instance_id()] = true
	return vehicle_ids


func _node_or_ancestor_in_id_set(node: Node, id_set: Dictionary) -> bool:
	if id_set.is_empty():
		return false
	var cursor: Node = node
	for _hop: int in range(7):
		if cursor == null or not is_instance_valid(cursor):
			return false
		if id_set.has(cursor.get_instance_id()):
			return true
		cursor = cursor.get_parent()
	return false


func _sanitize_tracked_velocity(v: Variant) -> Vector3:
	if not (v is Vector3):
		return Vector3.ZERO
	var vec: Vector3 = v as Vector3
	if not vec.is_finite():
		return Vector3.ZERO
	var len_sq: float = vec.length_squared()
	var max_sq: float = STALE_COLLIDER_MAX_TRACKED_SPEED * STALE_COLLIDER_MAX_TRACKED_SPEED
	if len_sq > max_sq:
		return vec.normalized() * STALE_COLLIDER_MAX_TRACKED_SPEED
	return vec


func _get_effective_physics_dt() -> float:
	var phys_hz: float = float(maxi(1, Engine.physics_ticks_per_second))
	var ts: float = Engine.time_scale if (is_finite(Engine.time_scale) and Engine.time_scale >= 0.0) else 1.0
	return clampf(ts / phys_hz, 0.0, 0.1)


func _point_to_segment_dist_sq(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var ab_len_sq: float = ab.length_squared()
	if ab_len_sq <= 1e-12:
		return p.distance_squared_to(a)
	var t: float = clampf((p - a).dot(ab) / ab_len_sq, 0.0, 1.0)
	return p.distance_squared_to(a + ab * t)


func _is_stale_physics_collider(co: Object) -> bool:
	if co == null or not is_instance_valid(co):
		return true
	if co is PhysicsBody3D:
		var pb: PhysicsBody3D = co as PhysicsBody3D
		if not pb.is_inside_tree() or not pb.global_position.is_finite():
			return true
		var phys_xform_v: Variant = PhysicsServer3D.body_get_state(
			pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM
		)
		if not (phys_xform_v is Transform3D):
			return false
		var phys_xform: Transform3D = phys_xform_v as Transform3D
		if not phys_xform.origin.is_finite():
			return true
		var diff: Vector3 = phys_xform.origin - pb.global_position
		if diff.length_squared() <= STALE_COLLIDER_BASE_EPS_SQ:
			return false

		var phys_dt: float = _get_effective_physics_dt()
		if phys_dt <= 0.0:
			return true

		if pb is CharacterBody3D:
			# CharacterBody3D only lags PhysicsServer3D during _physics_process after move_and_slide().
			if not Engine.is_in_physics_frame():
				return true
			var cb: CharacterBody3D = pb as CharacterBody3D
			var real_vel: Vector3 = _sanitize_tracked_velocity(cb.get_real_velocity())
			var real_spd: float = real_vel.length()
			if real_spd > 0.1:
				var tol_r: float = STALE_COLLIDER_BASE_EPS + minf(
					real_spd * phys_dt * STALE_COLLIDER_STEP_REL_MARGIN + STALE_COLLIDER_STEP_MOVING_BIAS,
					STALE_COLLIDER_STEP_MAX_MARGIN
				)
				if (diff + real_vel * phys_dt).length_squared() <= tol_r * tol_r:
					return false
			var phys_vel: Vector3 = _sanitize_tracked_velocity(
				PhysicsServer3D.body_get_state(cb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
			)
			var phys_spd: float = phys_vel.length()
			if phys_spd > 0.1:
				var tol_p: float = STALE_COLLIDER_BASE_EPS + minf(
					phys_spd * phys_dt * STALE_COLLIDER_STEP_REL_MARGIN + STALE_COLLIDER_STEP_MOVING_BIAS,
					STALE_COLLIDER_STEP_MAX_MARGIN
				)
				if (diff + phys_vel * phys_dt).length_squared() <= tol_p * tol_p:
					return false
			return true

		if pb is RigidBody3D or pb is AnimatableBody3D:
			# RigidBody3D/VehicleBody3D/AnimatableBody3D step 1 tick ahead in Jolt during _process().
			if Engine.is_in_physics_frame() or Engine.get_physics_frames() == 0:
				return true
			var v_phys: Vector3 = _sanitize_tracked_velocity(
				PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
			)
			var v_new: Vector3 = v_phys
			var v_old: Vector3 = v_phys
			if pb is RigidBody3D:
				var rb: RigidBody3D = pb as RigidBody3D
				var com: Vector3 = rb.center_of_mass
				var ds: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(rb.get_rid())
				if ds != null and ds.center_of_mass_local.is_finite():
					com = ds.center_of_mass_local
				var has_com: bool = com.is_finite() and com.length_squared() > 1e-8
				if has_com and phys_xform.basis.is_finite():
					var w_phys: Vector3 = _sanitize_tracked_velocity(
						PhysicsServer3D.body_get_state(pb.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY)
					)
					var world_com_new: Vector3 = phys_xform.basis * com
					if world_com_new.is_finite():
						v_new = _sanitize_tracked_velocity(v_phys - w_phys.cross(world_com_new))
				var lv_node: Vector3 = _sanitize_tracked_velocity(rb.linear_velocity)
				v_old = lv_node
				if has_com and rb.global_transform.basis.is_finite():
					var w_node: Vector3 = _sanitize_tracked_velocity(rb.angular_velocity)
					var world_com_old: Vector3 = rb.global_transform.basis * com
					if world_com_old.is_finite():
						v_old = _sanitize_tracked_velocity(lv_node - w_node.cross(world_com_old))

			var max_spd: float = maxf(v_new.length(), v_old.length())
			if max_spd <= 0.1:
				return true
			var tol: float = STALE_COLLIDER_BASE_EPS + minf(
				max_spd * phys_dt * STALE_COLLIDER_STEP_REL_MARGIN + STALE_COLLIDER_STEP_MOVING_BIAS,
				STALE_COLLIDER_STEP_MAX_MARGIN
			)
			var resid_sq: float = _point_to_segment_dist_sq(diff, v_new * phys_dt, v_old * phys_dt)
			return resid_sq > tol * tol

		# Regular StaticBody3D (non-AnimatableBody3D): any > 3.2 cm offset is stale/teleported.
		return true

	elif co is Area3D:
		var ar: Area3D = co as Area3D
		if not ar.is_inside_tree() or not ar.global_position.is_finite():
			return true
		var area_xform: Transform3D = PhysicsServer3D.area_get_transform(ar.get_rid())
		if not area_xform.origin.is_finite():
			return true
		if (area_xform.origin - ar.global_position).length_squared() <= STALE_COLLIDER_BASE_EPS_SQ:
			return false
		# Accept only when lag is purely inherited from a legitimately moving/rotating ancestor PhysicsBody3D.
		var enclosing_pb: PhysicsBody3D = null
		var cursor: Node = ar.get_parent()
		for _hop: int in range(6):
			if cursor == null or not is_instance_valid(cursor):
				break
			if cursor is PhysicsBody3D:
				enclosing_pb = cursor as PhysicsBody3D
				break
			cursor = cursor.get_parent()
		if enclosing_pb == null or _is_stale_physics_collider(enclosing_pb):
			return true
		var par_xform_v: Variant = PhysicsServer3D.body_get_state(
			enclosing_pb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM
		)
		if not (par_xform_v is Transform3D):
			return true
		var par_node_xform: Transform3D = enclosing_pb.global_transform
		if (
			not par_node_xform.is_finite()
			or not ar.global_transform.is_finite()
			or absf(par_node_xform.basis.determinant()) <= 1e-6
		):
			return true
		var local_to_par: Transform3D = par_node_xform.affine_inverse() * ar.global_transform
		var expected_origin: Vector3 = ((par_xform_v as Transform3D) * local_to_par).origin
		if not expected_origin.is_finite():
			return true
		return (area_xform.origin - expected_origin).length_squared() > STALE_COLLIDER_BASE_EPS_SQ

	return false


# ==============================================================================
# Weakpoint, Damage Dispatch & Collider Resolution
# ==============================================================================

func _probe_front_recessed_weakpoint(
	space_state: PhysicsDirectSpaceState3D,
	hit_pos: Vector3,
	dir: Vector3,
	target: Node,
	query_mask: int,
	base_exclude: Array[RID]
) -> Area3D:
	if space_state == null or target == null or not is_instance_valid(target):
		return null
	var probe_to: Vector3 = hit_pos + dir * FRONT_WEAKPOINT_PROBE_DIST
	var local_exclude: Array[RID] = base_exclude.duplicate()
	# Ensure target's own weakpoint areas are NOT excluded from this probe.
	for child: Node in target.find_children("*", "Area3D", true, false):
		if child is Area3D and _is_weakpoint_collider(child):
			local_exclude.erase((child as Area3D).get_rid())

	for _attempt: int in range(8):
		var probe_query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
			hit_pos, probe_to, query_mask, local_exclude, true, false
		)
		probe_query.hit_from_inside = true
		var phit: Dictionary = space_state.intersect_ray(probe_query)
		if phit.is_empty():
			return null
		var pcol: Object = phit.get("collider")
		var prid: RID = phit.get("rid", RID())
		if _is_non_damageable_trigger(pcol):
			if prid.is_valid() and not local_exclude.has(prid):
				local_exclude.append(prid)
				continue
			return null
		if pcol != null and is_instance_valid(pcol) and pcol is Area3D and _is_weakpoint_collider(pcol):
			var powner: Node = _resolve_damage_target(pcol)
			if powner == target:
				return pcol as Area3D
		if prid.is_valid() and not local_exclude.has(prid):
			local_exclude.append(prid)
		else:
			return null
	return null


func _apply_hit_damage(
	target: Node,
	base_damage: float,
	hit_pos: Vector3,
	source: Node,
	damage_type: StringName,
	is_weakpoint: bool,
	wp_area: Area3D,
	wp_mult: float,
	crit_mult_override: float = 0.0,
	shield_mult_override: float = 0.0
) -> float:
	if target == null or not is_instance_valid(target):
		return 0.0
	if not is_finite(base_damage) or base_damage <= 0.0:
		return 0.0
	if not _has_damage_authority():
		return 0.0

	var safe_source: Node = source if (source != null and is_instance_valid(source)) else null
	var safe_hit_pos: Vector3 = hit_pos if hit_pos.is_finite() else Vector3.ZERO

	# Players (host only): PlayerController.apply_damage(amount, dmg_type, source, hit_pos). GameState shim last.
	if target.is_in_group(&"player"):
		if target.has_method(&"apply_damage"):
			var pres: Variant = target.call(&"apply_damage", base_damage, damage_type, safe_source, safe_hit_pos)
			if (pres is float or pres is int) and is_finite(float(pres)):
				return float(pres)
			return base_damage
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", base_damage, safe_hit_pos, damage_type == &"emp")
			return base_damage
		return 0.0

	var native_damage: float = base_damage
	if is_weakpoint and crit_mult_override > 0.0 and absf(crit_mult_override - 2.0) > 1e-4:
		native_damage *= (crit_mult_override / 2.0)
	if shield_mult_override > 0.0 and "shield" in target:
		var raw_shield_v: Variant = target.get("shield")
		if (raw_shield_v is float or raw_shield_v is int) and is_finite(float(raw_shield_v)):
			var cur_shield: float = float(raw_shield_v)
			if cur_shield > 0.0:
				var native_sm: float = 1.5 if damage_type == &"plasma" else 1.0
				if absf(shield_mult_override - native_sm) > 1e-4:
					var wp_eff: float = wp_mult if is_weakpoint else 1.0
					var raw_after_wp: float = native_damage * wp_eff
					var desired_shield_dmg: float = raw_after_wp * shield_mult_override
					if desired_shield_dmg <= cur_shield:
						native_damage *= (shield_mult_override / native_sm)
					else:
						var overflow_hp_dmg: float = maxf(0.0, raw_after_wp - (cur_shield / shield_mult_override))
						var adjusted_raw: float = (cur_shield / native_sm) + overflow_hp_dmg
						native_damage = adjusted_raw / maxf(0.01, wp_eff)

	# Exact weakpoint disambiguation for EnemyBase (single source of truth for weakpoint scaling).
	if is_weakpoint and wp_area != null and is_instance_valid(wp_area) and target.has_method(&"apply_weakpoint_damage"):
		var wp_res: Variant = target.call(
			&"apply_weakpoint_damage", native_damage, wp_area, safe_hit_pos, safe_source, damage_type
		)
		if (wp_res is float or wp_res is int) and is_finite(float(wp_res)):
			return float(wp_res)
		return native_damage * wp_mult

	if target.has_method(&"apply_damage"):
		var arg_count: int = _get_apply_damage_arg_count(target)
		if arg_count >= 5:
			# 5-arg target (EnemyBase / Vehicle / Player) owns weakpoint multiplication.
			var res5: Variant = target.call(
				&"apply_damage", native_damage, safe_hit_pos, safe_source, damage_type, is_weakpoint
			)
			if (res5 is float or res5 is int) and is_finite(float(res5)):
				return float(res5)
			return native_damage * (wp_mult if is_weakpoint else 1.0)
		else:
			# Legacy < 5-arg target cannot receive is_weakpoint; pre-multiply here only.
			var legacy_wp_mult: float = crit_mult_override if crit_mult_override > 0.0 else wp_mult
			var effective: float = base_damage * (legacy_wp_mult if is_weakpoint else 1.0)
			var full_args: Array = [effective, safe_hit_pos, safe_source, damage_type]
			var sliced: Array = full_args.slice(0, maxi(1, arg_count))
			var res_legacy: Variant = target.callv(&"apply_damage", sliced)
			if (res_legacy is float or res_legacy is int) and is_finite(float(res_legacy)):
				return float(res_legacy)
			return effective

	if target.is_in_group(&"player"):
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", base_damage, safe_hit_pos, damage_type == &"emp")
			return base_damage

	return 0.0


func _get_apply_damage_arg_count(target: Node) -> int:
	var cache_key: Variant = target.get_class()
	var script_obj: Variant = target.get_script()
	if script_obj != null and script_obj is Object:
		cache_key = (script_obj as Object).get_instance_id()
	if _apply_damage_arg_count_cache.has(cache_key):
		return int(_apply_damage_arg_count_cache[cache_key])

	var detected: int = 5
	for method_dict: Dictionary in target.get_method_list():
		if String(method_dict.get("name", "")) == "apply_damage":
			var args_arr: Variant = method_dict.get("args", [])
			if args_arr is Array:
				detected = (args_arr as Array).size()
			break
	_apply_damage_arg_count_cache[cache_key] = detected
	return detected


func _is_weakpoint_collider(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider):
		return false
	if collider is Node and (collider as Node).is_in_group(&"weakpoint"):
		return true
	if collider.has_meta(&"is_weakpoint") and bool(collider.get_meta(&"is_weakpoint")):
		return true
	return false


func _is_vehicle_entry_area(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider) or not (collider is Area3D):
		return false
	if _is_weakpoint_collider(collider):
		return false
	var node: Node = collider as Node
	return node.is_in_group(&"vehicle_entry") or collider.has_meta(&"vehicle_owner")


func _get_weakpoint_multiplier(collider: Object) -> float:
	if collider != null and is_instance_valid(collider) and collider.has_meta(&"weakpoint_multiplier"):
		var raw: Variant = collider.get_meta(&"weakpoint_multiplier")
		if (raw is float or raw is int) and is_finite(float(raw)) and float(raw) > 0.0:
			return float(raw)
	return 2.0


func _resolve_damage_target(collider: Object) -> Node:
	if collider == null or not is_instance_valid(collider):
		return null
	if _is_vehicle_entry_area(collider):
		return null
	if collider.has_meta(&"damage_owner"):
		var owner_v: Variant = collider.get_meta(&"damage_owner")
		if is_instance_valid(owner_v) and owner_v is Node:
			return owner_v as Node
	if collider is Node:
		var cursor: Node = collider as Node
		for _hop: int in range(5):
			if cursor == null:
				break
			if (
				cursor.has_method(&"apply_damage")
				or cursor.has_method(&"apply_emp")
				or cursor.is_in_group(&"player")
			):
				return cursor
			cursor = cursor.get_parent()
	return null


func _is_non_damageable_trigger(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider) or not (collider is Area3D):
		return false
	# All Area3D triggers pass projectiles through except active enemy weakpoint areas.
	return not _is_weakpoint_collider(collider)


func _collect_owner_exclude_rids(owner_node: Node) -> Array[RID]:
	var rids: Array[RID] = []
	if owner_node == null or not is_instance_valid(owner_node):
		return rids

	var root_co: Node = null
	if owner_node is CollisionObject3D:
		root_co = owner_node
	else:
		# If owner_node is a weapon attachment / child of Player/Enemy, locate enclosing CollisionObject3D.
		var parent_cursor: Node = owner_node.get_parent()
		for _hop: int in range(6):
			if parent_cursor == null:
				break
			if parent_cursor is CollisionObject3D:
				root_co = parent_cursor
				break
			parent_cursor = parent_cursor.get_parent()

	if root_co != null:
		_collect_collision_rids_recursive(root_co, rids, 6)
	return rids


func _collect_collision_rids_recursive(node: Node, out_rids: Array[RID], max_depth: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is CollisionObject3D:
		var rid: RID = (node as CollisionObject3D).get_rid()
		if rid.is_valid() and not out_rids.has(rid):
			out_rids.append(rid)
	if max_depth <= 0:
		return
	for child: Node in node.get_children():
		_collect_collision_rids_recursive(child, out_rids, max_depth - 1)


func _is_same_or_related_owner(target: Node, owner_node: Node) -> bool:
	if target == null or owner_node == null:
		return false
	if not is_instance_valid(target) or not is_instance_valid(owner_node):
		return false
	if target == owner_node:
		return true
	if target.is_ancestor_of(owner_node) or owner_node.is_ancestor_of(target):
		return true
	return false


func _node_or_ancestor_in_group(node: Node, group_name: StringName) -> bool:
	var cursor: Node = node
	for _hop: int in range(7):
		if cursor == null or not is_instance_valid(cursor):
			return false
		if cursor.is_in_group(group_name):
			return true
		cursor = cursor.get_parent()
	return false


func _is_target_dead(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return true
	if target.has_method(&"is_alive"):
		return not bool(target.call(&"is_alive"))
	if "is_dead" in target:
		return bool(target.get("is_dead"))
	return false


func _resolve_weak_owner(ref: WeakRef) -> Node:
	if ref == null:
		return null
	var obj: Variant = ref.get_ref()
	if is_instance_valid(obj) and obj is Node:
		return obj as Node
	return null


# ==============================================================================
# Trails, Impact FX & Headless-Safe Global EMP Shader Wave
# ==============================================================================

func _spawn_trail(
	from_pos: Vector3,
	to_pos: Vector3,
	color: Color,
	duration: float,
	energy: float,
	radius_scale: float
) -> void:
	if not from_pos.is_finite() or not to_pos.is_finite():
		return
	var diff: Vector3 = to_pos - from_pos
	var dist: float = diff.length()
	if not is_finite(dist) or dist < 0.01:
		return

	var slot: _TrailSlot = _acquire_trail_slot()
	_spawn_counter += 1
	slot.active = true
	slot.age = 0.0
	slot.duration = maxf(0.05, duration)
	slot.base_energy = energy
	slot.base_color = color
	slot.base_radius = maxf(0.1, radius_scale)
	slot.length = dist
	slot.spawn_seq = _spawn_counter

	var mid: Vector3 = (from_pos + to_pos) * 0.5
	var frame: Basis = MathGeoScript.compute_up_stabilized_frame(diff / dist)
	_set_node_world_transform(slot.root, mid, frame)
	slot.root.scale = Vector3(slot.base_radius, slot.base_radius, dist)
	slot.material.albedo_color = color
	slot.material.emission = color
	slot.material.emission_energy_multiplier = energy
	slot.root.visible = true


func _update_trails(dt: float) -> void:
	for slot: _TrailSlot in _trail_pool:
		if not slot.active:
			continue
		slot.age += dt
		if slot.age >= slot.duration:
			_recycle_trail_slot(slot)
			continue
		var t: float = clampf(slot.age / slot.duration, 0.0, 1.0)
		var fade: float = (1.0 - t) * (1.0 - t)
		var col: Color = slot.base_color
		col.a = fade
		slot.material.albedo_color = col
		slot.material.emission_energy_multiplier = slot.base_energy * fade
		var r: float = slot.base_radius * lerpf(1.0, 0.2, t)
		slot.root.scale = Vector3(r, r, slot.length)


func _spawn_fx_ring(
	world_pos: Vector3,
	start_scale: float,
	end_scale: float,
	duration: float,
	color: Color,
	energy: float
) -> void:
	if not world_pos.is_finite():
		return
	var slot: _FxSlot = _acquire_fx_slot()
	_spawn_counter += 1
	slot.active = true
	slot.is_ring = true
	slot.age = 0.0
	slot.duration = maxf(0.08, duration)
	slot.start_scale = maxf(0.05, start_scale)
	slot.end_scale = maxf(slot.start_scale, end_scale)
	slot.base_energy = energy
	slot.base_color = color
	slot.spawn_seq = _spawn_counter

	slot.mesh_inst.mesh = _emp_ring_mesh
	slot.material.albedo_color = color
	slot.material.emission = color
	slot.material.emission_energy_multiplier = energy
	_set_node_world_transform(slot.mesh_inst, world_pos, Basis.IDENTITY)
	slot.mesh_inst.scale = Vector3(slot.start_scale, 0.5, slot.start_scale)
	slot.mesh_inst.visible = true


func _spawn_fx_burst(
	world_pos: Vector3,
	start_scale: float,
	end_scale: float,
	duration: float,
	color: Color,
	energy: float
) -> void:
	if not world_pos.is_finite():
		return
	var slot: _FxSlot = _acquire_fx_slot()
	_spawn_counter += 1
	slot.active = true
	slot.is_ring = false
	slot.age = 0.0
	slot.duration = maxf(0.06, duration)
	slot.start_scale = maxf(0.05, start_scale)
	slot.end_scale = maxf(slot.start_scale, end_scale)
	slot.base_energy = energy
	slot.base_color = color
	slot.spawn_seq = _spawn_counter

	slot.mesh_inst.mesh = _burst_sphere_mesh
	slot.material.albedo_color = color
	slot.material.emission = color
	slot.material.emission_energy_multiplier = energy
	_set_node_world_transform(slot.mesh_inst, world_pos, Basis.IDENTITY)
	slot.mesh_inst.scale = Vector3.ONE * slot.start_scale
	slot.mesh_inst.visible = true


func _update_fx(dt: float) -> void:
	for slot: _FxSlot in _fx_pool:
		if not slot.active:
			continue
		slot.age += dt
		if slot.age >= slot.duration:
			_recycle_fx_slot(slot)
			continue
		var t: float = clampf(slot.age / slot.duration, 0.0, 1.0)
		var ease_out: float = 1.0 - (1.0 - t) * (1.0 - t)
		var cur_scale: float = lerpf(slot.start_scale, slot.end_scale, ease_out)
		var fade: float = 1.0 - t
		var col: Color = slot.base_color
		col.a = fade
		slot.material.albedo_color = col
		slot.material.emission_energy_multiplier = slot.base_energy * fade
		if slot.is_ring:
			slot.mesh_inst.scale = Vector3(cur_scale, 0.45 + 0.35 * fade, cur_scale)
		else:
			slot.mesh_inst.scale = Vector3.ONE * cur_scale


func _start_emp_wave(world_pos: Vector3, radius: float) -> void:
	_emp_wave_active = true
	_emp_wave_origin = world_pos
	_emp_wave_elapsed = 0.0
	_emp_wave_duration = clampf(0.45 + radius * 0.025, 0.5, 1.25)
	_emp_wave_max_radius = radius + 2.0
	_set_emp_wave_state(Vector4(world_pos.x, world_pos.y, world_pos.z, 0.25))


func _update_emp_wave(dt: float) -> void:
	if not _emp_wave_active:
		return
	_emp_wave_elapsed += dt
	if _emp_wave_elapsed >= _emp_wave_duration:
		_reset_emp_wave()
		return
	var t: float = clampf(_emp_wave_elapsed / _emp_wave_duration, 0.0, 1.0)
	var current_r: float = lerpf(0.25, _emp_wave_max_radius, t)
	_set_emp_wave_state(Vector4(_emp_wave_origin.x, _emp_wave_origin.y, _emp_wave_origin.z, current_r))


func _reset_emp_wave() -> void:
	_emp_wave_active = false
	_emp_wave_elapsed = 0.0
	_set_emp_wave_state(Vector4(0.0, 0.0, 0.0, -1.0))


func _set_emp_wave_state(vec: Vector4) -> void:
	last_emp_wave = vec
	if _can_update_shader_globals:
		RenderingServer.global_shader_parameter_set(&"global_emp_wave", vec)


func _detect_shader_global_support(param_name: StringName) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if RenderingServer.get_video_adapter_name().is_empty():
		return false
	return ProjectSettings.has_setting("shader_globals/" + String(param_name))


func _resolve_rain_wetness() -> float:
	var gs_wetness: float = -1.0
	var gs: Node = _game_state()
	if gs != null and "rain_wetness" in gs:
		var raw_gs: Variant = gs.get("rain_wetness")
		if (raw_gs is float or raw_gs is int) and is_finite(float(raw_gs)):
			gs_wetness = clampf(float(raw_gs), 0.0, 1.0)

	var rs_wetness: float = -1.0
	if _detect_shader_global_support(&"global_rain_wetness"):
		var raw_rs: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
		if (raw_rs is float or raw_rs is int) and is_finite(float(raw_rs)):
			rs_wetness = clampf(float(raw_rs), 0.0, 1.0)

	if gs_wetness >= 0.0 and rs_wetness >= 0.0:
		if not is_equal_approx(gs_wetness, DEFAULT_RAIN_WETNESS):
			return gs_wetness
		if not is_equal_approx(rs_wetness, DEFAULT_RAIN_WETNESS):
			return rs_wetness
		return gs_wetness
	if gs_wetness >= 0.0:
		return gs_wetness
	if rs_wetness >= 0.0:
		return rs_wetness
	return DEFAULT_RAIN_WETNESS


# ==============================================================================
# Safe Autoloads, Audio & Math Utilities
# ==============================================================================

func _get_space_state() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree():
		return null
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return null
	return w3d.direct_space_state


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


## Legacy patch ids -> AudioDirector ids, first one that exists wins (docs/pve/requests/weapons_to_audio_sfx.md,
## new ids requested in docs/pve/requests/weapons_to_audio_ballistics.md). Sound goes through AudioDirector only.
const _SFX_ID_MAP: Dictionary = {
	&"sfx_lorentz_railgun": [&"wpn_rail_fire"],
	&"sfx_emp_blast": [&"wpn_emp_burst"],
	&"sfx_explosion": [&"wpn_explosion", &"wpn_textbook_boom"],
	&"weakpoint_crit": [&"weakpoint_crit", &"wpn_hit_crit"],
	&"enemy_hit_hull": [&"enemy_hit_hull", &"wpn_hit_body"],
	&"impact": [&"impact", &"wpn_hit_world"],
}


func _audio_director() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioDirector")


## First id of the chain that the AudioDirector registry knows (exactly ONE play per event: a retrigger-limited
## `false` from play_sfx must never fall through to a second id).
func _pick_sfx_id(audio: Node, patch_id: StringName) -> StringName:
	var ids: Array = _SFX_ID_MAP.get(patch_id, [patch_id])
	var reg: Variant = audio.get(&"registry")
	if reg is Object and (reg as Object).has_method(&"has_id"):
		for id_v: Variant in ids:
			if bool((reg as Object).call(&"has_id", StringName(id_v))):
				return StringName(id_v)
	return StringName(ids[0])


## AudioDirector helper (audio double-trigger §1): one direct play_sfx, null position when non-finite.
func _play_sfx_3d(patch_id: StringName, world_pos: Vector3, volume_db: float = 0.0) -> void:
	var audio: Node = _audio_director()
	if audio == null or not audio.has_method(&"play_sfx"):
		return
	var id: StringName = _pick_sfx_id(audio, patch_id)
	audio.call(&"play_sfx", id, world_pos if world_pos.is_finite() else null, {"volume_db": volume_db} if volume_db != 0.0 else {})


## Impact sfx (audio double-trigger §4): crit -> weakpoint_crit, body -> enemy_hit_hull -7 dB, world -> impact -9.5 dB.
## No local throttles: the director's per-id min_retrigger_ms covers bursts. (Name kept for the call sites.)
func _play_throttled_impact_sfx(world_pos: Vector3, is_crit: bool, hit_body: bool) -> void:
	if is_crit:
		_play_sfx_3d(&"weakpoint_crit", world_pos)
	elif hit_body:
		_play_sfx_3d(&"enemy_hit_hull", world_pos, -7.0)
	else:
		_play_sfx_3d(&"impact", world_pos, -9.5)


func _set_node_world_transform(node: Node3D, world_pos: Vector3, world_basis: Basis) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.is_inside_tree():
		node.global_position = world_pos
		node.global_basis = world_basis
	else:
		node.position = world_pos
		node.basis = world_basis


func _default_projectile_color(damage_type: StringName, is_player: bool) -> Color:
	if not is_player:
		return COLOR_ENEMY_CRIMSON
	match damage_type:
		&"cryo":
			return COLOR_CRYO_BLUE
		&"plasma":
			return COLOR_PLASMA_GOLD
		&"emp":
			return COLOR_EMP_CYAN
		&"thermite":
			return COLOR_THERMITE_ORANGE
		&"railgun":
			return COLOR_RAIL_GOLD
		_:
			return COLOR_KINETIC_PLAYER


static func _sanitize_float(raw: Variant, fallback: float, min_val: float, max_val: float) -> float:
	if raw is float or raw is int:
		var f: float = float(raw)
		if is_finite(f):
			return clampf(f, min_val, max_val)
	return clampf(fallback, min_val, max_val)


static func _sanitize_direction(v: Vector3, fallback: Vector3) -> Vector3:
	if v.is_finite():
		var len_sq: float = v.length_squared()
		if is_finite(len_sq) and len_sq > 1e-10:
			return v / sqrt(len_sq)
	return fallback
