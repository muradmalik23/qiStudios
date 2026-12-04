class_name EnemyBase
extends CharacterBody3D
## Shared Combat, Weakpoint, Status, Quickhack & NaN-Safe AI Base for Robotics & PETE-OMEGA (Wave 2E / M3C-1B).
## Zero parse-time dependencies outside the frozen M1 Spine (PhysicsLayers, Schemas).

signal enemy_damaged(
	enemy: Node3D,
	damage: float,
	hp: float,
	max_hp: float,
	shield: float,
	max_shield: float,
	is_weakpoint: bool,
	hit_pos: Vector3
)

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const HIT_FLASH_DURATION_SEC: float = 0.11
const HIT_FLASH_COLOR_BODY := Color(1.0, 0.96, 0.90, 0.85)
const HIT_FLASH_COLOR_CRIT := Color(1.0, 0.78, 0.15, 0.95)
const DEATH_COLLAPSE_DURATION_SEC: float = 0.32
const DEATH_COLLAPSE_TILT_RAD: float = deg_to_rad(75.0)
const DEATH_SCALEOUT_DURATION_SEC: float = 0.35
const DEATH_VFX_DURATION_SEC: float = 0.48

const PLASMA_SHIELD_MULTIPLIER: float = 1.5
const BRITTLE_FREEZE_THRESHOLD: float = 2.0
const BRITTLE_FREEZE_DURATION_SEC: float = 6.0
const BRITTLE_SHATTER_MULTIPLIER: float = 3.0
const CRYO_MAX_STACKS: float = 6.0
const CRYO_DECAY_DELAY_SEC: float = 3.0
const CRYO_DECAY_RATE_PER_SEC: float = 0.35

const SHORT_CIRCUIT_DAMAGE: float = 95.0
const SHORT_CIRCUIT_STUN_SEC: float = 3.5
const SHORT_CIRCUIT_RAIN_THRESHOLD: float = 0.4
const SHORT_CIRCUIT_ARC_RADIUS: float = 8.0
const SHORT_CIRCUIT_MAX_ARC_TARGETS: int = 6

const OPTIC_BLIND_DURATION_SEC: float = 10.0
const IFF_FRENZY_DURATION_SEC: float = 18.0
const CAN_HIJACK_MICRO_STAGGER_SEC: float = 0.35

const DEFAULT_RAIN_WETNESS: float = 0.65
const MAX_VELOCITY_MPS: float = 60.0
const WEAKPOINT_SPATIAL_MARGIN_M: float = 0.35

const DEFAULT_DETECTION_RANGE_M: float = 48.0
const ALERTED_DETECTION_RANGE_M: float = 65.0
const PROXIMITY_HEARING_RANGE_M: float = 15.0
const VISION_CONE_MIN_DOT: float = -0.25
const RECENTLY_DAMAGED_MEMORY_SEC: float = 8.0
const ALERTED_MEMORY_SEC: float = 5.0
const PATROL_WAYPOINT_REACH_M: float = 1.25

@export var enemy_type: StringName = &"enemy_star_stalker"
@export var max_hp: float = 100.0
@export var max_shield: float = 0.0
@export var move_speed: float = 8.0
@export var preferred_range: float = 10.0
@export var detection_range: float = 48.0
@export var patrol_waypoints: PackedVector3Array = PackedVector3Array()
@export var leash_radius: float = 70.0
@export var default_weakpoint_multiplier: float = 2.0
@export var weakpoint_kill_ram_refund: float = 1.5
@export var bounty_credits: int = 25
@export var use_gravity: bool = true
@export var gravity_mps2: float = 22.0
@export var can_be_staggered: bool = true
@export var brittle_frozen_speed_scale: float = 0.0
@export var is_boss: bool = false
@export var boss_display_name: String = ""
@export var death_despawn_delay_sec: float = 1.25

## Alias synchronized with default_weakpoint_multiplier for subclass/test ergonomics.
var weakpoint_multiplier: float:
	get:
		return default_weakpoint_multiplier
	set(value):
		if is_finite(value) and value > 0.0:
			default_weakpoint_multiplier = value

## Public read-only current combat target getter (for AI / IFF-Frenzy inspection).
var current_target: Node3D:
	get:
		return _current_target

## Public read-only recent-damage memory flag (8.0s window after taking hull/shield damage).
var recently_damaged: bool:
	get:
		return _recently_damaged_timer > 0.0

# Public runtime combat & status state
var hp: float = 100.0
var shield: float = 0.0
var is_dead: bool = false
var visual_root: Node3D = null
var cryo_stacks: float = 0.0
var brittle_frozen_timer: float = 0.0
var emp_stun_timer: float = 0.0
var blind_timer: float = 0.0
var iff_frenzy_timer: float = 0.0
var stagger_timer: float = 0.0

# Internal state
var _weakpoint_areas: Array[Area3D] = []
var _pending_weakpoint_area: Variant = null
var _current_target: Node3D = null
var _recently_damaged_timer: float = 0.0
var _alerted_timer: float = 0.0
var _leash_disengage_cooldown: float = 0.0
var _has_target_los: bool = false
var _home_anchor_pos: Vector3 = Vector3.ZERO
var _home_anchor_initialized: bool = false
var _returning_to_home: bool = false
var _patrol_index: int = 0
var _patrol_wait_timer: float = 0.0
var _patrol_stuck_timer: float = 0.0
var _patrol_sample_timer: float = 0.0
var _last_patrol_check_pos: Vector3 = Vector3.ZERO
var _cached_projectile_manager: Node = null
var _cryo_decay_delay_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _hit_flash_active: bool = false
var _hit_flash_is_crit: bool = false
var _hit_flash_mat: StandardMaterial3D = null
var _hit_flash_meshes: Array[MeshInstance3D] = []
var _death_despawn_timer: float = -1.0
var _death_elapsed: float = 0.0
var _death_total_duration: float = 1.25
var _death_visual_base_pos: Vector3 = Vector3.ZERO
var _death_visual_base_rot: Vector3 = Vector3.ZERO
var _death_visual_base_scale: Vector3 = Vector3.ONE
var _death_collapse_pitch_sign: float = 1.0
var _death_collapse_roll_sign: float = 1.0
var _death_char_mat: StandardMaterial3D = null
var _death_char_meshes: Array[MeshInstance3D] = []
var _death_vfx_root: Node3D = null
var _death_vfx_core: MeshInstance3D = null
var _death_vfx_ring: MeshInstance3D = null
var _death_vfx_sparks: Array[MeshInstance3D] = []
var _death_vfx_spark_dirs: Array[Vector3] = []
var _death_vfx_mat: StandardMaterial3D = null
var _death_vfx_ring_mat: StandardMaterial3D = null
var _death_vfx_elapsed: float = 0.0
var _death_vfx_active: bool = false
var _last_safe_position: Vector3 = Vector3.ZERO
var _jolt_spawn_pending: bool = false


static func clear_hit_flash_cache() -> void:
	# Hit-flash materials are strictly node-local and released in _exit_tree() (0 static RID leaks).
	pass


func _ready() -> void:
	PhysicsLayersScript.configure_enemy(self)
	add_to_group(&"enemies")
	add_to_group(&"hackable")
	if is_boss:
		add_to_group(&"boss")

	if not is_boss and is_finite(detection_range) and detection_range >= 79.0:
		detection_range = DEFAULT_DETECTION_RANGE_M

	# Guard initial same-frame spawn repositioning against Jolt kinematic-sweep velocity spikes
	# and cross-body depenetration shoves (e.g., if Player._physics_process ticks before deferred flush).
	var spawn_rid: RID = get_rid()
	if spawn_rid.is_valid():
		PhysicsServer3D.body_set_mode(spawn_rid, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_set_collision_layer(spawn_rid, 0)
		PhysicsServer3D.body_set_collision_mask(spawn_rid, 0)
		_jolt_spawn_pending = true
		call_deferred(&"_finalize_jolt_spawn_transform")

	max_hp = maxf(1.0, max_hp if is_finite(max_hp) else 100.0)
	max_shield = maxf(0.0, max_shield if is_finite(max_shield) else 0.0)
	hp = max_hp
	shield = max_shield
	is_dead = false
	_death_despawn_timer = -1.0
	_sanitize_root_transform()
	_last_safe_position = sanitize_vec3(global_position if is_inside_tree() else position)

	_ensure_body_collision_shape()
	_instantiate_visual()
	_setup_archetype_visual_and_weakpoints()

	var director: Node = _campus_director()
	if director != null and director.has_method(&"register_active_enemy"):
		director.call(&"register_active_enemy", self)


func _exit_tree() -> void:
	_current_target = null
	_has_target_los = false
	_clear_hit_flash()
	_clear_death_char_overlay()
	_hit_flash_mat = null
	_death_char_mat = null
	_death_vfx_mat = null
	_death_vfx_ring_mat = null
	_death_vfx_sparks.clear()
	_death_vfx_spark_dirs.clear()
	_death_vfx_core = null
	_death_vfx_ring = null
	_death_vfx_root = null
	_death_vfx_active = false
	var director: Node = _campus_director()
	if director != null and director.has_method(&"unregister_active_enemy"):
		director.call(&"unregister_active_enemy", self)


func _finalize_jolt_spawn_transform() -> void:
	if not _jolt_spawn_pending:
		return
	_jolt_spawn_pending = false
	if not is_inside_tree():
		return
	_sanitize_root_transform()
	force_update_transform()
	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_mode(body_rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
		var eff_layer: int = 0 if is_dead else collision_layer
		var eff_mask: int = 0 if is_dead else collision_mask
		PhysicsServer3D.body_set_collision_layer(body_rid, eff_layer)
		PhysicsServer3D.body_set_collision_mask(body_rid, eff_mask)
	reset_physics_interpolation()
	_last_safe_position = sanitize_vec3(global_position)


func _physics_process(delta: float) -> void:
	if _jolt_spawn_pending:
		_finalize_jolt_spawn_transform()
	_sanitize_root_transform()
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	velocity = sanitize_vec3(velocity)
	if not rotation.is_finite():
		rotation = sanitize_vec3(rotation)
	if is_inside_tree() and not global_position.is_finite():
		global_position = _last_safe_position

	if is_dead:
		_step_death_vfx(dt)
		_dead_physics_tick(dt)
		if _death_despawn_timer > 0.0:
			_death_despawn_timer -= dt
			if _death_despawn_timer <= 0.0:
				queue_free()
		return

	_tick_status_timers(dt)

	var safe_gravity: float = maxf(0.0, gravity_mps2) if is_finite(gravity_mps2) else 22.0
	if use_gravity and not is_on_floor():
		velocity.y = maxf(velocity.y - safe_gravity * dt, -40.0)

	var frozen_scale: float = brittle_frozen_speed_scale if is_finite(brittle_frozen_speed_scale) else 0.0
	var frozen_locked: bool = is_brittle_frozen() and frozen_scale <= 0.0
	if is_emp_stunned() or frozen_locked or is_staggered():
		if is_emp_stunned() or not is_instance_valid(_current_target):
			_has_target_los = false
		else:
			_has_target_los = has_static_los_to_target(_current_target)
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * dt)
		if not use_gravity:
			velocity.y = move_toward(velocity.y, 0.0, 18.0 * dt)
	else:
		var pre_ai_vel_x: float = velocity.x
		var pre_ai_vel_z: float = velocity.z
		var target: Node3D = acquire_target()
		_ai_tick(dt, target)
		if target == null and _should_run_ground_patrol():
			velocity.x = pre_ai_vel_x
			velocity.z = pre_ai_vel_z
			_tick_ground_patrol(dt)

	velocity = sanitize_vec3(velocity)
	var max_v_sq: float = MAX_VELOCITY_MPS * MAX_VELOCITY_MPS
	if velocity.length_squared() > max_v_sq:
		velocity = velocity.normalized() * MAX_VELOCITY_MPS

	if is_inside_tree():
		move_and_slide()
		velocity = sanitize_vec3(velocity)
		if not global_position.is_finite():
			global_position = _last_safe_position
		else:
			_last_safe_position = global_position


# ==============================================================================
# Frozen Universal Combat, Status & Quickhack API (sub_orch_m3/SCOPE.md §1)
# ==============================================================================

func apply_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	var explicit_wp: Variant = _pending_weakpoint_area
	_pending_weakpoint_area = null

	if is_dead or not is_finite(amount) or amount <= 0.0:
		return 0.0

	var safe_hit_pos: Vector3 = hit_pos if hit_pos.is_finite() else (
		sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	)
	var raw_dmg: float = amount

	var effective_wp: bool = is_weakpoint
	var wp_mult: float = 1.0
	if effective_wp:
		var wp_res: Dictionary = _resolve_weakpoint_hit(safe_hit_pos, explicit_wp)
		effective_wp = bool(wp_res["active"])
		wp_mult = float(wp_res["multiplier"])
		if effective_wp:
			raw_dmg *= wp_mult

	var did_shatter: bool = false
	if is_brittle_frozen() and (damage_type == &"kinetic" or damage_type == &"railgun"):
		raw_dmg *= BRITTLE_SHATTER_MULTIPLIER
		did_shatter = true
		_consume_brittle_frozen()

	var shield_mult: float = PLASMA_SHIELD_MULTIPLIER if damage_type == &"plasma" else 1.0
	var shield_dealt: float = 0.0
	var hp_dealt: float = 0.0
	var remaining_raw: float = raw_dmg

	if shield > 0.0 and remaining_raw > 0.0:
		var effective_vs_shield: float = remaining_raw * shield_mult
		if effective_vs_shield <= shield:
			shield_dealt = effective_vs_shield
			shield = maxf(0.0, shield - shield_dealt)
			remaining_raw = 0.0
		else:
			shield_dealt = shield
			var raw_consumed: float = shield / shield_mult
			shield = 0.0
			remaining_raw = maxf(0.0, remaining_raw - raw_consumed)

	if remaining_raw > 0.0 and hp > 0.0:
		hp_dealt = minf(hp, remaining_raw)
		hp = maxf(0.0, hp - hp_dealt)

	var actual_dealt: float = shield_dealt + hp_dealt
	if actual_dealt > 0.0:
		if not is_dead:
			_recently_damaged_timer = RECENTLY_DAMAGED_MEMORY_SEC
			_alerted_timer = maxf(_alerted_timer, 10.0)
			_leash_disengage_cooldown = 0.0
		_apply_hit_flash(effective_wp)
		enemy_damaged.emit(self, actual_dealt, hp, max_hp, shield, max_shield, effective_wp, safe_hit_pos)
		_notify_hud_enemy_damaged(actual_dealt, effective_wp, safe_hit_pos)
	else:
		_hit_flash_timer = HIT_FLASH_DURATION_SEC

	if did_shatter:
		_on_brittle_shatter()

	_on_damaged(actual_dealt, safe_hit_pos, source, damage_type, effective_wp)

	if hp <= 0.0 and not is_dead:
		_die(effective_wp, source)

	return actual_dealt


func apply_weakpoint_damage(
	amount: float,
	weakpoint_area: Variant,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic"
) -> float:
	_pending_weakpoint_area = null
	var wp_active: bool = false
	if typeof(weakpoint_area) != TYPE_NIL:
		if is_instance_valid(weakpoint_area) and weakpoint_area is Area3D:
			var wp_a: Area3D = weakpoint_area as Area3D
			if _is_weakpoint_area_active(wp_a):
				wp_active = true
				_pending_weakpoint_area = wp_a
	else:
		wp_active = (not _has_any_valid_weakpoint()) or _has_any_active_weakpoint()
	return apply_damage(amount, hit_pos, source, damage_type, wp_active)


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	if is_dead:
		return
	var safe_dur: float = duration_sec if (is_finite(duration_sec) and duration_sec > 0.0) else 0.0
	var safe_dmg: float = damage if (is_finite(damage) and damage > 0.0) else 0.0
	if safe_dur > 0.0:
		emp_stun_timer = maxf(emp_stun_timer, safe_dur)
	if safe_dmg > 0.0:
		var hit_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
		apply_damage(safe_dmg, hit_pos, source, &"emp", false)
	if safe_dur > 0.0 and not is_dead:
		_on_emp_stunned(safe_dur, source)


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if is_dead or not is_finite(stacks) or stacks <= 0.0:
		return
	_cryo_decay_delay_timer = CRYO_DECAY_DELAY_SEC
	cryo_stacks = minf(cryo_stacks + stacks, CRYO_MAX_STACKS)
	if cryo_stacks >= BRITTLE_FREEZE_THRESHOLD:
		var was_frozen: bool = is_brittle_frozen()
		brittle_frozen_timer = maxf(brittle_frozen_timer, BRITTLE_FREEZE_DURATION_SEC)
		if not was_frozen:
			_on_brittle_frozen_entered()


func apply_brittle_frozen(duration_sec: float = BRITTLE_FREEZE_DURATION_SEC, _source: Node = null) -> void:
	if is_dead:
		return
	var safe_dur: float = duration_sec if (is_finite(duration_sec) and duration_sec > 0.0) else BRITTLE_FREEZE_DURATION_SEC
	var was_frozen: bool = is_brittle_frozen()
	cryo_stacks = maxf(cryo_stacks, BRITTLE_FREEZE_THRESHOLD)
	_cryo_decay_delay_timer = CRYO_DECAY_DELAY_SEC
	brittle_frozen_timer = maxf(brittle_frozen_timer, safe_dur)
	if not was_frozen:
		_on_brittle_frozen_entered()


func set_brittle_frozen(frozen: bool, duration_sec: float = BRITTLE_FREEZE_DURATION_SEC) -> void:
	if frozen:
		apply_brittle_frozen(duration_sec)
	else:
		clear_brittle_frozen()


func clear_brittle_frozen() -> void:
	_consume_brittle_frozen()


func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	if is_dead or not is_finite(duration_sec) or duration_sec <= 0.0:
		return false
	if not can_be_staggered and not bypass_immunity:
		return false
	stagger_timer = maxf(stagger_timer, duration_sec)
	return true


func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	if is_dead:
		return false

	match hack_id:
		SchemasScript.HACK_SHORT_CIRCUIT:
			var dmg: float = _safe_param_float(params, "damage", SHORT_CIRCUIT_DAMAGE, 0.0)
			var stun: float = _safe_param_float(params, "stun_sec", SHORT_CIRCUIT_STUN_SEC, 0.0)
			var arc_radius: float = _safe_param_float(params, "arc_radius", SHORT_CIRCUIT_ARC_RADIUS, 0.1)
			var is_arc: bool = (
				bool(params.get("_is_arc", false))
				or bool(params.get("is_rain_arc", false))
				or bool(params.get("is_arc", false))
			)
			var raw_visited: Variant = params.get("_visited_ids", null)
			var visited: Dictionary = raw_visited if raw_visited is Dictionary else {}
			# Capture origin & mark visited BEFORE lethal EMP damage so lethal Short-Circuit still arcs in rain.
			var origin_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
			var tree_ref: SceneTree = get_tree() if is_inside_tree() else null
			visited[get_instance_id()] = true
			var wetness: float = _resolve_rain_wetness(params)

			apply_emp(stun, dmg, source)

			var caller_handled_arc: bool = bool(params.get("arc_handled_by_caller", false))
			if not is_arc and not caller_handled_arc and wetness > SHORT_CIRCUIT_RAIN_THRESHOLD and tree_ref != null:
				var arc_params: Dictionary = params.duplicate()
				arc_params["_is_arc"] = true
				arc_params["is_rain_arc"] = true
				arc_params["_visited_ids"] = visited
				arc_params["rain_wetness"] = wetness

				var radius_sq: float = arc_radius * arc_radius
				var candidates: Array[Dictionary] = []
				for node: Node in tree_ref.get_nodes_in_group(&"enemies"):
					if not is_instance_valid(node) or not (node is Node3D) or node == self:
						continue
					var cid: int = node.get_instance_id()
					if visited.has(cid):
						continue
					if not node.has_method(&"apply_quickhack"):
						continue
					if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
						continue
					if "is_dead" in node and bool(node.get("is_dead")):
						continue
					var cpos: Vector3 = sanitize_vec3((node as Node3D).global_position)
					var dist_sq: float = origin_pos.distance_squared_to(cpos)
					if dist_sq <= radius_sq:
						candidates.append({
							"node": node,
							"id": cid,
							"dist_sq": dist_sq,
						})

				candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					return float(a["dist_sq"]) < float(b["dist_sq"])
				)

				var arc_count: int = mini(candidates.size(), SHORT_CIRCUIT_MAX_ARC_TARGETS)
				for i: int in range(arc_count):
					visited[candidates[i]["id"]] = true
				for i: int in range(arc_count):
					var cand: Node = candidates[i]["node"] as Node
					if is_instance_valid(cand):
						cand.call(&"apply_quickhack", SchemasScript.HACK_SHORT_CIRCUIT, source, arc_params)
			return true

		SchemasScript.HACK_OPTIC_BLIND:
			var dur: float = _safe_param_float(params, "duration_sec", OPTIC_BLIND_DURATION_SEC, 0.1)
			blind_timer = maxf(blind_timer, dur)
			_current_target = null
			_has_target_los = false
			_on_blinded(dur, source)
			return true

		SchemasScript.HACK_IFF_FRENZY:
			var dur: float = _safe_param_float(params, "duration_sec", IFF_FRENZY_DURATION_SEC, 0.1)
			iff_frenzy_timer = maxf(iff_frenzy_timer, dur)
			_current_target = null
			_has_target_los = false
			_on_iff_frenzy_entered(dur, source)
			return true

		SchemasScript.HACK_CAN_HIJACK:
			if can_be_staggered:
				apply_stagger(CAN_HIJACK_MICRO_STAGGER_SEC, false)
			return false

		_:
			return false


# ==============================================================================
# Weakpoint, Socket & Boss Helpers
# ==============================================================================

func register_weakpoint_area(
	socket_name: StringName,
	radius: float,
	multiplier: float,
	area_name: String = ""
) -> Area3D:
	var socket: Node3D = get_socket(socket_name)

	var resolved_radius: float = radius
	if not is_finite(resolved_radius) or resolved_radius <= 0.0:
		if socket != null and socket.has_meta(&"weakpoint_radius"):
			var raw_r: Variant = socket.get_meta(&"weakpoint_radius")
			if (raw_r is float or raw_r is int) and is_finite(float(raw_r)) and float(raw_r) > 0.0:
				resolved_radius = float(raw_r)
		if not is_finite(resolved_radius) or resolved_radius <= 0.0:
			resolved_radius = 0.35

	var resolved_mult: float = multiplier
	if not is_finite(resolved_mult) or resolved_mult <= 0.0:
		if socket != null and socket.has_meta(&"weakpoint_multiplier"):
			var raw_m: Variant = socket.get_meta(&"weakpoint_multiplier")
			if (raw_m is float or raw_m is int) and is_finite(float(raw_m)) and float(raw_m) > 0.0:
				resolved_mult = float(raw_m)
		if not is_finite(resolved_mult) or resolved_mult <= 0.0:
			resolved_mult = default_weakpoint_multiplier if (is_finite(default_weakpoint_multiplier) and default_weakpoint_multiplier > 0.0) else 2.0

	var area := Area3D.new()
	area.name = area_name if not area_name.is_empty() else ("Weakpoint_%s" % String(socket_name))
	area.collision_layer = PhysicsLayersScript.ENEMIES_NPCS
	area.collision_mask = 0
	area.monitorable = not is_dead
	area.monitoring = false
	area.add_to_group(&"weakpoint")
	area.set_meta(&"is_weakpoint", true)
	area.set_meta(&"weakpoint_multiplier", resolved_mult)
	area.set_meta(&"weakpoint_radius", resolved_radius)
	area.set_meta(&"damage_owner", self)
	area.set_meta(&"socket_name", socket_name)

	var sphere := SphereShape3D.new()
	sphere.radius = resolved_radius
	var shape_node := CollisionShape3D.new()
	shape_node.name = "WeakpointShape"
	shape_node.shape = sphere
	shape_node.disabled = is_dead
	area.add_child(shape_node)

	if socket != null:
		socket.add_child(area)
	else:
		push_warning(
			"EnemyBase: socket '%s' missing on '%s'; attaching fallback weakpoint."
			% [String(socket_name), String(enemy_type)]
		)
		area.position = Vector3(0.0, 1.0, 0.0)
		add_child(area)

	_weakpoint_areas.append(area)
	return area


func set_weakpoint_active(area: Area3D, active: bool) -> void:
	if area == null or not is_instance_valid(area):
		return
	var effective_active: bool = active and not is_dead
	area.monitorable = effective_active
	area.monitoring = false
	area.collision_layer = PhysicsLayersScript.ENEMIES_NPCS if effective_active else 0
	for child: Node in area.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not effective_active


func get_weakpoint_areas() -> Array[Area3D]:
	var alive_areas: Array[Area3D] = []
	for area: Area3D in _weakpoint_areas:
		if area != null and is_instance_valid(area):
			alive_areas.append(area)
	_weakpoint_areas = alive_areas
	return alive_areas.duplicate()


func get_socket(socket_name: StringName) -> Node3D:
	if socket_name == &"":
		return null
	var target_name: String = String(socket_name)
	if visual_root != null and is_instance_valid(visual_root):
		var found: Node = visual_root.find_child(target_name, true, false)
		if found is Node3D:
			return found as Node3D
	var self_found: Node = find_child(target_name, true, false)
	if self_found is Node3D:
		return self_found as Node3D
	return null


func get_muzzle_position() -> Vector3:
	var socket: Node3D = get_socket(&"Socket_Muzzle")
	if socket != null and socket.is_inside_tree():
		return sanitize_vec3(socket.global_position)
	var base_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	return base_pos + Vector3(0.0, 1.1, 0.0)


func get_eye_position() -> Vector3:
	var socket: Node3D = get_socket(&"Socket_Eye")
	if socket != null and socket.is_inside_tree():
		return sanitize_vec3(socket.global_position)
	var base_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	return base_pos + Vector3(0.0, 1.4, 0.0)


func get_projectile_manager() -> Node:
	if _cached_projectile_manager != null and is_instance_valid(_cached_projectile_manager):
		return _cached_projectile_manager
	if is_inside_tree() and get_tree() != null:
		_cached_projectile_manager = get_tree().get_first_node_in_group(&"projectile_manager")
		return _cached_projectile_manager
	return null


func get_projectile_is_player_faction() -> bool:
	return is_iff_frenzied()


func get_effective_move_speed() -> float:
	var base_spd: float = maxf(0.0, move_speed) if is_finite(move_speed) else 0.0
	if is_brittle_frozen():
		var speed_scale: float = clampf(brittle_frozen_speed_scale, 0.0, 1.0) if is_finite(brittle_frozen_speed_scale) else 0.0
		return base_spd * speed_scale
	return base_spd


func emit_boss_health(phase: int = 1) -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"boss_health_changed"):
		var display_name: String = boss_display_name if not boss_display_name.is_empty() else String(enemy_type)
		bus.emit_signal(&"boss_health_changed", display_name, hp, max_hp, shield, max_shield, phase)


# ==============================================================================
# NaN-Safe Math & Targeting Helpers
# ==============================================================================

static func sanitize_vec3(v: Vector3) -> Vector3:
	return Vector3(
		v.x if is_finite(v.x) else 0.0,
		v.y if is_finite(v.y) else 0.0,
		v.z if is_finite(v.z) else 0.0
	)


static func safe_direction_to(from: Vector3, to: Vector3) -> Vector3:
	var safe_from: Vector3 = sanitize_vec3(from)
	var safe_to: Vector3 = sanitize_vec3(to)
	var diff: Vector3 = safe_to - safe_from
	var len_sq: float = diff.length_squared()
	if not is_finite(len_sq) or len_sq <= 1e-8:
		return Vector3.ZERO
	return diff / sqrt(len_sq)


func safe_look_at_horizontal(target_pos: Vector3, delta: float, turn_speed: float = 8.0) -> void:
	if not target_pos.is_finite() or not is_finite(delta) or delta <= 0.0:
		return
	var my_pos: Vector3 = sanitize_vec3(global_position if is_inside_tree() else position)
	var dx: float = target_pos.x - my_pos.x
	var dz: float = target_pos.z - my_pos.z
	if dx * dx + dz * dz <= 1e-8:
		return
	var target_yaw: float = atan2(-dx, -dz)
	if not is_finite(target_yaw):
		return
	var safe_turn: float = clampf(turn_speed if is_finite(turn_speed) else 8.0, 0.0, 100.0)
	var current_yaw: float = rotation.y if is_finite(rotation.y) else 0.0
	var weight: float = clampf(safe_turn * delta, 0.0, 1.0)
	rotation.y = lerp_angle(current_yaw, target_yaw, weight)


func has_current_target_los() -> bool:
	return _has_target_los and is_instance_valid(_current_target) and not is_dead and not is_blinded()


func has_static_los_to_target(target_node: Node3D) -> bool:
	if not is_instance_valid(target_node) or not is_inside_tree() or not target_node.is_inside_tree():
		return false
	if not target_node.global_position.is_finite():
		return false
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true

	var my_pos: Vector3 = sanitize_vec3(global_position)
	var cand_pos: Vector3 = target_node.global_position

	var eye_pos: Vector3 = my_pos + (Vector3(0.0, 0.85, 0.0) if use_gravity else Vector3(0.0, 0.2, 0.0))
	var eye_socket: Node3D = get_socket(&"Socket_Eye")
	if is_instance_valid(eye_socket) and eye_socket.is_inside_tree() and eye_socket.global_position.is_finite():
		eye_pos = eye_socket.global_position
		if use_gravity and eye_pos.y < my_pos.y + 0.55:
			eye_pos.y = my_pos.y + 0.55

	var aim_pos: Vector3 = cand_pos
	if is_instance_valid(target_node) and target_node is EnemyBase:
		var eb_target: EnemyBase = target_node as EnemyBase
		aim_pos = cand_pos + (Vector3(0.0, 0.65, 0.0) if eb_target.use_gravity else Vector3.ZERO)
	elif is_instance_valid(target_node) and target_node is CharacterBody3D:
		aim_pos = cand_pos + Vector3(0.0, 1.05, 0.0)
	else:
		aim_pos = cand_pos + (Vector3(0.0, 0.85, 0.0) if cand_pos.y < my_pos.y + 0.35 else Vector3(0.0, 0.25, 0.0))

	if eye_pos.distance_squared_to(aim_pos) <= 1e-6:
		return true

	var exclude: Array[RID] = []
	var self_rid: RID = get_rid()
	if self_rid.is_valid():
		exclude.append(self_rid)
	if is_instance_valid(target_node) and target_node is CollisionObject3D:
		var target_rid: RID = (target_node as CollisionObject3D).get_rid()
		if target_rid.is_valid():
			exclude.append(target_rid)

	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	var q1: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		eye_pos,
		aim_pos,
		PhysicsLayersScript.WORLD_STATIC,
		exclude
	)
	q1.collide_with_bodies = true
	q1.collide_with_areas = false
	if space_state.intersect_ray(q1).is_empty():
		return true

	var q2: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		eye_pos + Vector3(0.0, 0.45, 0.0),
		aim_pos + Vector3(0.0, 0.45, 0.0),
		PhysicsLayersScript.WORLD_STATIC,
		exclude
	)
	q2.collide_with_bodies = true
	q2.collide_with_areas = false
	return space_state.intersect_ray(q2).is_empty()


func _ensure_home_anchor_synced(my_pos: Vector3) -> void:
	var safe_pos: Vector3 = sanitize_vec3(my_pos)
	if not _home_anchor_initialized:
		_home_anchor_pos = safe_pos
		_last_safe_position = safe_pos
		_last_patrol_check_pos = safe_pos
		_home_anchor_initialized = true
		return
	if (
		patrol_waypoints.is_empty()
		and _last_safe_position.is_finite()
		and safe_pos.distance_squared_to(_last_safe_position) > 625.0
	):
		_home_anchor_pos = safe_pos
		_last_safe_position = safe_pos
		_last_patrol_check_pos = safe_pos
		_returning_to_home = false


func _get_leash_anchor_pos(my_pos: Vector3) -> Vector3:
	if not patrol_waypoints.is_empty():
		var best_wp: Vector3 = _home_anchor_pos
		var best_d_sq: float = INF
		var found_wp: bool = false
		for wp: Vector3 in patrol_waypoints:
			if not wp.is_finite():
				continue
			var d_sq: float = my_pos.distance_squared_to(wp)
			if d_sq < best_d_sq:
				best_d_sq = d_sq
				best_wp = wp
				found_wp = true
		if found_wp:
			return best_wp
	return _home_anchor_pos if _home_anchor_pos.is_finite() else my_pos


func acquire_target() -> Node3D:
	if is_dead or is_blinded() or not is_inside_tree():
		_current_target = null
		_has_target_los = false
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		_current_target = null
		_has_target_los = false
		return null

	var my_pos: Vector3 = sanitize_vec3(global_position)
	_ensure_home_anchor_synced(my_pos)
	var anchor_pos: Vector3 = _get_leash_anchor_pos(my_pos)

	var enforce_leash: bool = (
		not is_boss
		and not is_iff_frenzied()
		and is_finite(leash_radius)
		and leash_radius > 0.0
	)
	var my_anchor_dist_xz: float = Vector2(my_pos.x - anchor_pos.x, my_pos.z - anchor_pos.z).length()
	if enforce_leash:
		if is_instance_valid(_current_target) and my_anchor_dist_xz > leash_radius:
			_current_target = null
			_has_target_los = false
			_alerted_timer = 0.0
			_recently_damaged_timer = 0.0
			_leash_disengage_cooldown = 1.5
			_returning_to_home = true
		if _leash_disengage_cooldown > 0.0 and _recently_damaged_timer <= 0.0:
			_current_target = null
			_has_target_los = false
			return null

	var base_range: float = maxf(
		1.0,
		detection_range if is_finite(detection_range) else DEFAULT_DETECTION_RANGE_M
	)
	var is_alerted: bool = (_recently_damaged_timer > 0.0) or (_alerted_timer > 0.0) or is_iff_frenzied()
	var max_range: float = maxf(base_range, ALERTED_DETECTION_RANGE_M) if (is_alerted and not is_boss) else base_range
	var best_dist_sq: float = max_range * max_range
	var best_target: Node3D = null

	var raw_fwd := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z)
	var fwd_len_sq: float = raw_fwd.length_squared()
	var fwd: Vector3 = (raw_fwd / sqrt(fwd_len_sq)) if (is_finite(fwd_len_sq) and fwd_len_sq > 1e-6) else Vector3.FORWARD

	var search_group: StringName = &"enemies" if is_iff_frenzied() else &"player"
	for node: Node in tree.get_nodes_in_group(search_group):
		if not is_instance_valid(node) or not (node is Node3D) or node == self:
			continue
		if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
			continue
		if "is_dead" in node and bool(node.get("is_dead")):
			continue
		var n3d: Node3D = node as Node3D
		if not n3d.is_inside_tree() or not n3d.global_position.is_finite():
			continue
		var cand_pos: Vector3 = n3d.global_position
		var dist_sq: float = my_pos.distance_squared_to(cand_pos)
		if not is_finite(dist_sq) or dist_sq > best_dist_sq:
			continue

		if enforce_leash:
			var horiz_to_cand: float = Vector2(cand_pos.x - my_pos.x, cand_pos.z - my_pos.z).length()
			var cand_anchor_dist: float = Vector2(cand_pos.x - anchor_pos.x, cand_pos.z - anchor_pos.z).length()
			if horiz_to_cand > leash_radius or (my_anchor_dist_xz > leash_radius and cand_anchor_dist > leash_radius):
				continue

		var dist_3d: float = sqrt(dist_sq)
		var flat_to := Vector3(cand_pos.x - my_pos.x, 0.0, cand_pos.z - my_pos.z)
		var flat_len_sq: float = flat_to.length_squared()
		var in_cone: bool = true if flat_len_sq <= 1e-6 else (fwd.dot(flat_to / sqrt(flat_len_sq)) >= VISION_CONE_MIN_DOT)
		var in_sensory_arc: bool = (
			is_boss
			or is_iff_frenzied()
			or (_recently_damaged_timer > 0.0)
			or (_alerted_timer > 0.0 and n3d == _current_target)
			or (dist_3d <= PROXIMITY_HEARING_RANGE_M)
			or in_cone
		)
		if not in_sensory_arc:
			continue

		if not has_static_los_to_target(n3d):
			continue

		best_dist_sq = dist_sq
		best_target = n3d

	if best_target != null:
		_current_target = best_target
		_has_target_los = true
		_alerted_timer = maxf(_alerted_timer, ALERTED_MEMORY_SEC)
		_returning_to_home = false
		_patrol_stuck_timer = 0.0
		_patrol_sample_timer = 0.0
	else:
		if _current_target != null and patrol_waypoints.is_empty():
			_returning_to_home = true
		_current_target = null
		_has_target_los = false

	return best_target


func _should_run_ground_patrol() -> bool:
	if (
		is_dead
		or is_blinded()
		or is_emp_stunned()
		or is_staggered()
		or is_brittle_frozen()
		or not use_gravity
		or is_boss
	):
		return false
	if "_is_kamikaze" in self and bool(get("_is_kamikaze")):
		return false
	if "_state" in self and int(get("_state")) != 0:
		return false
	if "_ai_state" in self and int(get("_ai_state")) != 0:
		return false
	return not patrol_waypoints.is_empty() or _returning_to_home


func _tick_ground_patrol(dt: float) -> void:
	if not is_inside_tree():
		return
	var my_pos: Vector3 = sanitize_vec3(global_position)
	_ensure_home_anchor_synced(my_pos)

	var goal_pos: Vector3 = _home_anchor_pos
	var wp_count: int = patrol_waypoints.size()

	if wp_count > 0:
		_patrol_index = posmod(_patrol_index, wp_count)
		if _patrol_wait_timer > 0.0:
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 18.0 * dt)
			return

		goal_pos = sanitize_vec3(patrol_waypoints[_patrol_index])
		var flat_dist: float = Vector2(goal_pos.x - my_pos.x, goal_pos.z - my_pos.z).length()
		if flat_dist <= PATROL_WAYPOINT_REACH_M:
			_patrol_index = (_patrol_index + 1) % wp_count
			_patrol_stuck_timer = 0.0
			_patrol_sample_timer = 0.0
			_last_patrol_check_pos = my_pos
			if wp_count >= 2:
				_patrol_wait_timer = 0.25
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 18.0 * dt)
			return
	elif _returning_to_home:
		goal_pos = sanitize_vec3(_home_anchor_pos)
		var home_dist: float = Vector2(goal_pos.x - my_pos.x, goal_pos.z - my_pos.z).length()
		if home_dist <= 1.8:
			_returning_to_home = false
			_patrol_stuck_timer = 0.0
			_patrol_sample_timer = 0.0
			velocity.x = move_toward(velocity.x, 0.0, 18.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 18.0 * dt)
			return
	else:
		return

	if _patrol_stuck_timer <= 0.0 and _patrol_sample_timer <= 0.0:
		_last_patrol_check_pos = my_pos

	safe_look_at_horizontal(goal_pos, dt, 6.0)
	var dir: Vector3 = safe_direction_to(
		Vector3(my_pos.x, 0.0, my_pos.z),
		Vector3(goal_pos.x, 0.0, goal_pos.z)
	)
	var patrol_spd: float = maxf(2.4, get_effective_move_speed() * 0.58)
	velocity.x = move_toward(velocity.x, dir.x * patrol_spd, 18.0 * dt)
	velocity.z = move_toward(velocity.z, dir.z * patrol_spd, 18.0 * dt)

	if wp_count >= 2:
		_patrol_sample_timer += dt
		_patrol_stuck_timer += dt
		if _patrol_sample_timer >= 0.5:
			_patrol_sample_timer = 0.0
			var moved_xz: float = Vector2(
				my_pos.x - _last_patrol_check_pos.x,
				my_pos.z - _last_patrol_check_pos.z
			).length()
			if moved_xz >= 0.15:
				_last_patrol_check_pos = my_pos
				_patrol_stuck_timer = 0.0
			elif _patrol_stuck_timer >= 1.5:
				_patrol_index = (_patrol_index + 1) % wp_count
				_patrol_stuck_timer = 0.0
				_last_patrol_check_pos = my_pos
	elif _returning_to_home:
		_patrol_sample_timer += dt
		_patrol_stuck_timer += dt
		if _patrol_sample_timer >= 0.5:
			_patrol_sample_timer = 0.0
			var moved_home_xz: float = Vector2(
				my_pos.x - _last_patrol_check_pos.x,
				my_pos.z - _last_patrol_check_pos.z
			).length()
			if moved_home_xz >= 0.15:
				_last_patrol_check_pos = my_pos
				_patrol_stuck_timer = 0.0
			elif _patrol_stuck_timer >= 2.5:
				_returning_to_home = false
				_patrol_stuck_timer = 0.0
				_last_patrol_check_pos = my_pos


# ==============================================================================
# Status Getters
# ==============================================================================

func is_alive() -> bool:
	return not is_dead


func is_brittle_frozen() -> bool:
	return brittle_frozen_timer > 0.0


func is_emp_stunned() -> bool:
	return emp_stun_timer > 0.0


func is_blinded() -> bool:
	return blind_timer > 0.0


func is_iff_frenzied() -> bool:
	return iff_frenzy_timer > 0.0


func is_staggered() -> bool:
	return stagger_timer > 0.0


func get_hp_ratio() -> float:
	if not is_finite(max_hp) or max_hp <= 0.0 or not is_finite(hp):
		return 0.0
	return clampf(hp / max_hp, 0.0, 1.0)


func get_shield_ratio() -> float:
	if not is_finite(max_shield) or max_shield <= 0.0 or not is_finite(shield):
		return 0.0
	return clampf(shield / max_shield, 0.0, 1.0)


func get_cryo_stacks() -> float:
	return maxf(0.0, cryo_stacks) if is_finite(cryo_stacks) else 0.0


# ==============================================================================
# Virtual Subclass Extension Hooks (M3C-2A, M3C-2B, M3C-3)
# ==============================================================================

func _build_visual_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"

	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(0.8, 1.5, 0.8)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.2, 0.24, 1.0)
	mat.metallic = 0.7
	mat.roughness = 0.35

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "BodyMesh"
	mesh_inst.mesh = body_mesh
	mesh_inst.material_override = mat
	mesh_inst.position = Vector3(0.0, 0.75, 0.0)
	root.add_child(mesh_inst)

	var wp_socket := Marker3D.new()
	wp_socket.name = "Socket_Weakpoint"
	wp_socket.position = Vector3(0.0, 1.35, 0.0)
	wp_socket.set_meta(&"weakpoint_radius", 0.35)
	wp_socket.set_meta(&"weakpoint_multiplier", default_weakpoint_multiplier)
	wp_socket.set_meta(&"weakpoint_id", &"weakpoint_core")
	root.add_child(wp_socket)

	var muzzle_socket := Marker3D.new()
	muzzle_socket.name = "Socket_Muzzle"
	muzzle_socket.position = Vector3(0.0, 1.1, -0.5)
	root.add_child(muzzle_socket)

	var eye_socket := Marker3D.new()
	eye_socket.name = "Socket_Eye"
	eye_socket.position = Vector3(0.0, 1.4, -0.4)
	root.add_child(eye_socket)

	return root


func _setup_archetype_visual_and_weakpoints() -> void:
	if _weakpoint_areas.is_empty():
		var wp_socket: Node3D = get_socket(&"Socket_Weakpoint")
		if wp_socket != null:
			register_weakpoint_area(&"Socket_Weakpoint", 0.0, default_weakpoint_multiplier)


func _ai_tick(delta: float, target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)
		return

	var target_pos: Vector3 = sanitize_vec3(target.global_position)
	var my_pos: Vector3 = sanitize_vec3(global_position)
	safe_look_at_horizontal(target_pos, delta, 8.0)

	var flat_to := Vector3(target_pos.x - my_pos.x, 0.0, target_pos.z - my_pos.z)
	var dist: float = flat_to.length()
	var desired_range: float = maxf(1.0, preferred_range if is_finite(preferred_range) else 10.0)
	var spd: float = get_effective_move_speed()

	if dist > desired_range:
		var dir: Vector3 = safe_direction_to(Vector3(my_pos.x, 0.0, my_pos.z), Vector3(target_pos.x, 0.0, target_pos.z))
		velocity.x = move_toward(velocity.x, dir.x * spd, 20.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * spd, 20.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)


@warning_ignore("unused_parameter")
func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	pass


func _on_brittle_frozen_entered() -> void:
	pass


func _on_brittle_shatter() -> void:
	pass


@warning_ignore("unused_parameter")
func _on_damaged(
	actual_damage: float,
	hit_pos: Vector3,
	source: Node,
	damage_type: StringName,
	is_weakpoint: bool
) -> void:
	pass


@warning_ignore("unused_parameter")
func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	pass


@warning_ignore("unused_parameter")
func _on_blinded(duration_sec: float, source: Node) -> void:
	pass


@warning_ignore("unused_parameter")
func _on_iff_frenzy_entered(duration_sec: float, source: Node) -> void:
	pass


func _dead_physics_tick(delta: float) -> void:
	_death_elapsed += delta
	if visual_root == null or not is_instance_valid(visual_root):
		return

	var collapse_t: float = clampf(_death_elapsed / DEATH_COLLAPSE_DURATION_SEC, 0.0, 1.0)
	var fall_ease: float = collapse_t * collapse_t
	var pitch_target: float = _death_visual_base_rot.x + _death_collapse_pitch_sign * DEATH_COLLAPSE_TILT_RAD * fall_ease
	var roll_target: float = _death_visual_base_rot.z + _death_collapse_roll_sign * deg_to_rad(22.0) * fall_ease
	var drop_m: float = (0.72 if is_boss else 0.26) * fall_ease
	visual_root.rotation = Vector3(pitch_target, _death_visual_base_rot.y, roll_target)
	visual_root.position = Vector3(
		_death_visual_base_pos.x,
		_death_visual_base_pos.y - drop_m,
		_death_visual_base_pos.z
	)

	if _death_char_mat != null:
		_death_char_mat.albedo_color = Color(0.05, 0.05, 0.06, lerpf(0.0, 0.58, collapse_t))

	var scaleout_start: float = maxf(DEATH_COLLAPSE_DURATION_SEC, _death_total_duration - DEATH_SCALEOUT_DURATION_SEC)
	if _death_elapsed > scaleout_start:
		var shrink_t: float = clampf(
			(_death_elapsed - scaleout_start) / maxf(0.05, _death_total_duration - scaleout_start),
			0.0,
			1.0
		)
		var s_factor: float = maxf(0.02, 1.0 - shrink_t * shrink_t)
		visual_root.scale = _death_visual_base_scale * s_factor


# ==============================================================================
# Internal Combat, Visual & Autoload Plumbing
# ==============================================================================

func _sanitize_root_transform() -> void:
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


func _ensure_body_collision_shape() -> void:
	for child: Node in get_children():
		if child is CollisionShape3D:
			return
	var shape_node := CollisionShape3D.new()
	shape_node.name = "BodyCollisionShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.6
	shape_node.shape = capsule
	shape_node.position = Vector3(0.0, 0.8, 0.0)
	add_child(shape_node)


func _instantiate_visual() -> void:
	if visual_root != null and is_instance_valid(visual_root):
		if visual_root.get_parent() == null:
			add_child(visual_root)
		return

	var existing: Node = get_node_or_null("VisualRoot")
	if existing is Node3D:
		visual_root = existing as Node3D
		return

	var reg: Node = _asset_registry()
	if reg != null and reg.has_method(&"instantiate_visual"):
		var built: Variant = reg.call(&"instantiate_visual", enemy_type, Callable(self, "_build_visual_fallback"))
		if built is Node3D:
			visual_root = built as Node3D

	if visual_root == null:
		visual_root = _build_visual_fallback()

	if visual_root != null and visual_root.get_parent() == null:
		if visual_root.name.is_empty():
			visual_root.name = "VisualRoot"
		add_child(visual_root)


func _tick_status_timers(dt: float) -> void:
	if emp_stun_timer > 0.0:
		emp_stun_timer = maxf(0.0, emp_stun_timer - dt)
	if blind_timer > 0.0:
		blind_timer = maxf(0.0, blind_timer - dt)
	if iff_frenzy_timer > 0.0:
		iff_frenzy_timer = maxf(0.0, iff_frenzy_timer - dt)
	if stagger_timer > 0.0:
		stagger_timer = maxf(0.0, stagger_timer - dt)
	if _recently_damaged_timer > 0.0:
		_recently_damaged_timer = maxf(0.0, _recently_damaged_timer - dt)
	if _alerted_timer > 0.0:
		_alerted_timer = maxf(0.0, _alerted_timer - dt)
	if _leash_disengage_cooldown > 0.0:
		_leash_disengage_cooldown = maxf(0.0, _leash_disengage_cooldown - dt)
	if _patrol_wait_timer > 0.0:
		_patrol_wait_timer = maxf(0.0, _patrol_wait_timer - dt)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - dt)
		_update_hit_flash()
	elif _hit_flash_active:
		_clear_hit_flash()

	if brittle_frozen_timer > 0.0:
		brittle_frozen_timer = maxf(0.0, brittle_frozen_timer - dt)
		if brittle_frozen_timer <= 0.0:
			cryo_stacks = 0.0
			_cryo_decay_delay_timer = 0.0
	elif cryo_stacks > 0.0:
		if _cryo_decay_delay_timer > 0.0:
			_cryo_decay_delay_timer = maxf(0.0, _cryo_decay_delay_timer - dt)
		else:
			cryo_stacks = maxf(0.0, cryo_stacks - CRYO_DECAY_RATE_PER_SEC * dt)


func _consume_brittle_frozen() -> void:
	brittle_frozen_timer = 0.0
	cryo_stacks = 0.0
	_cryo_decay_delay_timer = 0.0


func _is_weakpoint_area_active(area: Area3D) -> bool:
	if area == null or not is_instance_valid(area) or is_dead:
		return false
	if area.has_meta(&"damage_owner"):
		var d_owner: Variant = area.get_meta(&"damage_owner")
		if not is_instance_valid(d_owner) or d_owner != self:
			return false
	if not area.monitorable or area.collision_layer == 0:
		return false
	var has_shape: bool = false
	var any_enabled: bool = false
	for child: Node in area.get_children():
		if child is CollisionShape3D:
			has_shape = true
			if not (child as CollisionShape3D).disabled:
				any_enabled = true
	if has_shape and not any_enabled:
		return false
	return true


func _has_any_valid_weakpoint() -> bool:
	for area: Area3D in _weakpoint_areas:
		if area != null and is_instance_valid(area):
			return true
	return false


func _has_any_active_weakpoint() -> bool:
	for area: Area3D in _weakpoint_areas:
		if area == null or not is_instance_valid(area):
			continue
		if _is_weakpoint_area_active(area):
			return true
	return false


func _get_default_weakpoint_mult() -> float:
	if is_finite(default_weakpoint_multiplier) and default_weakpoint_multiplier > 0.0:
		return default_weakpoint_multiplier
	return 2.0


func _read_area_weakpoint_multiplier(area: Area3D) -> float:
	if area != null and is_instance_valid(area) and area.has_meta(&"weakpoint_multiplier"):
		var raw_m: Variant = area.get_meta(&"weakpoint_multiplier")
		if (raw_m is float or raw_m is int) and is_finite(float(raw_m)) and float(raw_m) > 0.0:
			return float(raw_m)
	return _get_default_weakpoint_mult()


func _read_area_weakpoint_radius(area: Area3D) -> float:
	if area != null and is_instance_valid(area) and area.has_meta(&"weakpoint_radius"):
		var raw_r: Variant = area.get_meta(&"weakpoint_radius")
		if (raw_r is float or raw_r is int) and is_finite(float(raw_r)) and float(raw_r) > 0.0:
			return float(raw_r)
	return 0.35


func _resolve_weakpoint_hit(hit_pos: Vector3, explicit_area: Variant) -> Dictionary:
	# Case A: explicit weakpoint area supplied via apply_weakpoint_damage().
	if typeof(explicit_area) != TYPE_NIL:
		if is_instance_valid(explicit_area) and explicit_area is Area3D:
			var wp_a: Area3D = explicit_area as Area3D
			if _is_weakpoint_area_active(wp_a):
				return {
					"active": true,
					"multiplier": _read_area_weakpoint_multiplier(wp_a),
				}
		return {"active": false, "multiplier": 1.0}

	# Case B: spatial or synthetic weakpoint hit via apply_damage(..., is_weakpoint = true).
	if _has_any_valid_weakpoint():
		if not _has_any_active_weakpoint():
			return {"active": false, "multiplier": 1.0}

		if hit_pos.is_finite():
			var best_active_dist: float = INF
			var best_active_mult: float = -1.0
			var matched_inactive: bool = false

			for area: Area3D in _weakpoint_areas:
				if area == null or not is_instance_valid(area):
					continue
				var area_pos: Vector3 = area.global_position if area.is_inside_tree() else area.position
				if not area_pos.is_finite():
					continue
				var max_d: float = maxf(0.1, _read_area_weakpoint_radius(area)) + WEAKPOINT_SPATIAL_MARGIN_M
				var dist: float = area_pos.distance_to(hit_pos)
				if dist > max_d:
					continue
				if _is_weakpoint_area_active(area):
					if dist < best_active_dist:
						best_active_dist = dist
						best_active_mult = _read_area_weakpoint_multiplier(area)
				else:
					matched_inactive = true

			if best_active_mult > 0.0:
				return {"active": true, "multiplier": best_active_mult}
			if matched_inactive:
				return {"active": false, "multiplier": 1.0}

		return {"active": true, "multiplier": _get_default_weakpoint_mult()}

	# No registered weakpoint areas at all: fall back to default weakpoint multiplier.
	return {"active": true, "multiplier": _get_default_weakpoint_mult()}


func _die(was_weakpoint_kill: bool, source: Node) -> void:
	if is_dead:
		return
	is_dead = true
	hp = 0.0
	shield = 0.0
	velocity = Vector3.ZERO
	_current_target = null
	_has_target_los = false
	_recently_damaged_timer = 0.0
	_alerted_timer = 0.0
	_leash_disengage_cooldown = 0.0
	_returning_to_home = false
	_clear_hit_flash()
	_death_elapsed = 0.0
	_death_total_duration = death_despawn_delay_sec if (is_finite(death_despawn_delay_sec) and death_despawn_delay_sec > 0.0) else 1.25
	var iid: int = get_instance_id()
	_death_collapse_pitch_sign = 1.0 if ((iid & 1) == 0) else -1.0
	_death_collapse_roll_sign = 1.0 if ((iid & 2) == 0) else -1.0
	if visual_root != null and is_instance_valid(visual_root):
		_death_visual_base_pos = sanitize_vec3(visual_root.position)
		_death_visual_base_rot = sanitize_vec3(visual_root.rotation)
		var vs: Vector3 = sanitize_vec3(visual_root.scale)
		_death_visual_base_scale = vs if vs.length_squared() > 1e-4 else Vector3.ONE
	else:
		_death_visual_base_pos = Vector3.ZERO
		_death_visual_base_rot = Vector3.ZERO
		_death_visual_base_scale = Vector3.ONE
	# Preserve BRITTLE_FROZEN when killed frozen without a kinetic/railgun shatter
	# (kinetic/railgun shatter already called _consume_brittle_frozen() before _die()).
	if not is_brittle_frozen():
		cryo_stacks = 0.0
		_cryo_decay_delay_timer = 0.0

	collision_layer = 0
	collision_mask = 0
	for child: Node in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true

	var alive_wps: Array[Area3D] = []
	for area: Area3D in _weakpoint_areas:
		if area == null or not is_instance_valid(area):
			continue
		alive_wps.append(area)
		set_weakpoint_active(area, false)
	_weakpoint_areas = alive_wps

	if is_in_group(&"enemies"):
		remove_from_group(&"enemies")
	if is_in_group(&"hackable"):
		remove_from_group(&"hackable")

	var gs: Node = _game_state()
	var bus: Node = _event_bus()

	# Single-source weakpoint-kill +1.5 Cyber-RAM refund: delegate to source.on_weakpoint_kill()
	# when available (dedupes against CyberDeckAbility._on_enemy_eliminated), else restore directly.
	if was_weakpoint_kill and is_finite(weakpoint_kill_ram_refund) and weakpoint_kill_ram_refund > 0.0:
		if source != null and is_instance_valid(source) and source.has_method(&"on_weakpoint_kill"):
			source.call(&"on_weakpoint_kill")
		elif gs != null and gs.has_method(&"restore_cyber_ram"):
			gs.call(&"restore_cyber_ram", weakpoint_kill_ram_refund)
		elif bus != null and bus.has_signal(&"cyber_ram_changed"):
			bus.emit_signal(&"cyber_ram_changed", weakpoint_kill_ram_refund, 8.0)

	# GameState.add_grit_tokens already emits EventBus.grit_tokens_changed (never double-emit).
	if gs != null:
		if "enemies_eliminated_total" in gs:
			gs.set("enemies_eliminated_total", int(gs.get("enemies_eliminated_total")) + 1)
		if bounty_credits > 0 and gs.has_method(&"add_grit_tokens"):
			gs.call(&"add_grit_tokens", bounty_credits)

	var director: Node = _campus_director()
	if director != null and director.has_method(&"unregister_active_enemy"):
		director.call(&"unregister_active_enemy", self)

	var death_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	if bus != null and bus.has_signal(&"enemy_eliminated"):
		bus.emit_signal(&"enemy_eliminated", enemy_type, death_pos, bounty_credits)
		if was_weakpoint_kill:
			_play_sfx_3d(&"weakpoint_crit", death_pos, -1.5)
	else:
		_play_sfx_3d(&"sfx_explosion", death_pos, 0.0)
	_spawn_death_burst_vfx(was_weakpoint_kill)
	_on_death(was_weakpoint_kill, source)
	_apply_death_char_overlay()

	if is_finite(death_despawn_delay_sec) and death_despawn_delay_sec > 0.0:
		_death_despawn_timer = death_despawn_delay_sec


# ==============================================================================
# Hit-Flash, HUD Damage Notification & Death Explosion VFX
# ==============================================================================

func _notify_hud_enemy_damaged(actual_dealt: float, is_weakpoint: bool, hit_pos: Vector3) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var notified: Dictionary = {}
	for grp: StringName in [&"hud_controller", &"hud"]:
		for hud_node: Node in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(hud_node):
				continue
			var hid: int = hud_node.get_instance_id()
			if notified.has(hid):
				continue
			notified[hid] = true
			if hud_node.has_method(&"notify_enemy_damaged"):
				hud_node.call(
					&"notify_enemy_damaged",
					self,
					actual_dealt,
					hp,
					max_hp,
					shield,
					max_shield,
					is_weakpoint,
					hit_pos
				)


func _collect_flashable_meshes() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if visual_root == null or not is_instance_valid(visual_root):
		return out
	var stack: Array[Node] = [visual_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur == null or not is_instance_valid(cur):
			continue
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			var low_name: String = String(mi.name).to_lower()
			var skip_name: bool = (
				low_name.contains("cone")
				or low_name.contains("beam")
				or low_name.contains("spotlight")
				or low_name.contains("vfx")
				or low_name.contains("spark")
				or low_name.contains("flash")
				or low_name.contains("halo")
				or low_name.contains("ring")
				or low_name.contains("aura")
				or low_name.contains("telegraph")
			)
			if not skip_name:
				var skip_mat: bool = false
				var mat_ov: Material = mi.material_override
				if mat_ov is ShaderMaterial:
					skip_mat = true
				elif mat_ov is BaseMaterial3D and (mat_ov as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					skip_mat = true
				if not skip_mat:
					out.append(mi)
		for child: Node in cur.get_children():
			stack.append(child)
	return out


func _apply_hit_flash(is_weakpoint: bool) -> void:
	_hit_flash_timer = HIT_FLASH_DURATION_SEC
	_hit_flash_is_crit = is_weakpoint
	if is_dead:
		return
	if _hit_flash_mat == null:
		_hit_flash_mat = StandardMaterial3D.new()
		_hit_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hit_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hit_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_hit_flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_hit_flash_mat.emission_enabled = true

	var col: Color = HIT_FLASH_COLOR_CRIT if is_weakpoint else HIT_FLASH_COLOR_BODY
	_hit_flash_mat.albedo_color = col
	_hit_flash_mat.emission = col
	_hit_flash_mat.emission_energy_multiplier = 4.2 if is_weakpoint else 2.6

	if not _hit_flash_active:
		_hit_flash_meshes.clear()
		for mi: MeshInstance3D in _collect_flashable_meshes():
			if mi.material_overlay == null or mi.material_overlay == _hit_flash_mat:
				mi.material_overlay = _hit_flash_mat
				_hit_flash_meshes.append(mi)
		_hit_flash_active = not _hit_flash_meshes.is_empty()


func _update_hit_flash() -> void:
	if _hit_flash_timer <= 0.0:
		_clear_hit_flash()
		return
	if not _hit_flash_active or _hit_flash_mat == null:
		return
	var ratio: float = clampf(_hit_flash_timer / HIT_FLASH_DURATION_SEC, 0.0, 1.0)
	var base_col: Color = HIT_FLASH_COLOR_CRIT if _hit_flash_is_crit else HIT_FLASH_COLOR_BODY
	_hit_flash_mat.albedo_color = Color(base_col.r, base_col.g, base_col.b, base_col.a * ratio)
	_hit_flash_mat.emission_energy_multiplier = (4.2 if _hit_flash_is_crit else 2.6) * ratio


func _clear_hit_flash() -> void:
	for mi: MeshInstance3D in _hit_flash_meshes:
		if is_instance_valid(mi) and mi.material_overlay == _hit_flash_mat:
			mi.material_overlay = null
	_hit_flash_meshes.clear()
	_hit_flash_active = false
	_hit_flash_timer = 0.0


func _apply_death_char_overlay() -> void:
	_clear_death_char_overlay()
	var meshes: Array[MeshInstance3D] = _collect_flashable_meshes()
	if meshes.is_empty():
		return
	if _death_char_mat == null:
		_death_char_mat = StandardMaterial3D.new()
		_death_char_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_death_char_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_death_char_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		_death_char_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_death_char_mat.albedo_color = Color(0.05, 0.05, 0.06, 0.0)
	for mi: MeshInstance3D in meshes:
		if mi.material_overlay == null or mi.material_overlay == _death_char_mat:
			mi.material_overlay = _death_char_mat
			_death_char_meshes.append(mi)


func _clear_death_char_overlay() -> void:
	for mi: MeshInstance3D in _death_char_meshes:
		if is_instance_valid(mi) and mi.material_overlay == _death_char_mat:
			mi.material_overlay = null
	_death_char_meshes.clear()


func _spawn_death_burst_vfx(was_weakpoint_kill: bool) -> void:
	if _death_vfx_root != null and is_instance_valid(_death_vfx_root):
		_death_vfx_root.queue_free()
	_death_vfx_sparks.clear()
	_death_vfx_spark_dirs.clear()

	var burst_y: float = 2.1 if is_boss else 0.72
	var core_col: Color = Color(1.0, 0.82, 0.22, 0.95) if was_weakpoint_kill else Color(1.0, 0.48, 0.12, 0.92)
	var ring_col: Color = Color(1.0, 0.72, 0.16, 0.90)

	var vfx_root := Node3D.new()
	vfx_root.name = "DeathBurstVFX"
	vfx_root.position = Vector3(0.0, burst_y, 0.0)
	add_child(vfx_root)
	_death_vfx_root = vfx_root

	_death_vfx_mat = StandardMaterial3D.new()
	_death_vfx_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_death_vfx_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_death_vfx_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_death_vfx_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_death_vfx_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_death_vfx_mat.albedo_color = core_col
	_death_vfx_mat.emission_enabled = true
	_death_vfx_mat.emission = core_col
	_death_vfx_mat.emission_energy_multiplier = 7.5

	var core_sph := SphereMesh.new()
	core_sph.radius = 0.5
	core_sph.height = 1.0
	core_sph.radial_segments = 12
	core_sph.rings = 6
	var core_mi := MeshInstance3D.new()
	core_mi.name = "DeathFlashCore"
	core_mi.mesh = core_sph
	core_mi.material_override = _death_vfx_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_mi.scale = Vector3.ONE * (0.75 if is_boss else 0.35)
	vfx_root.add_child(core_mi)
	_death_vfx_core = core_mi

	_death_vfx_ring_mat = StandardMaterial3D.new()
	_death_vfx_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_death_vfx_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_death_vfx_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_death_vfx_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_death_vfx_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_death_vfx_ring_mat.albedo_color = ring_col
	_death_vfx_ring_mat.emission_enabled = true
	_death_vfx_ring_mat.emission = ring_col
	_death_vfx_ring_mat.emission_energy_multiplier = 6.5

	var ring_torus := TorusMesh.new()
	ring_torus.inner_radius = 0.78
	ring_torus.outer_radius = 1.0
	ring_torus.rings = 18
	ring_torus.ring_segments = 8
	var ring_mi := MeshInstance3D.new()
	ring_mi.name = "DeathShockRing"
	ring_mi.mesh = ring_torus
	ring_mi.material_override = _death_vfx_ring_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring_mi.scale = Vector3(0.45, 0.35, 0.45)
	vfx_root.add_child(ring_mi)
	_death_vfx_ring = ring_mi

	var spark_box := BoxMesh.new()
	spark_box.size = Vector3(0.06, 0.06, 0.34)
	for i: int in range(6):
		var ang: float = TAU * float(i) / 6.0 + 0.35
		var elev: float = 0.38 if (i % 2 == 0) else 0.72
		var sdir: Vector3 = Vector3(cos(ang), elev, sin(ang)).normalized()
		var spark_mi := MeshInstance3D.new()
		spark_mi.name = "DeathSpark_%d" % i
		spark_mi.mesh = spark_box
		spark_mi.material_override = _death_vfx_mat
		spark_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spark_mi.position = sdir * 0.15
		vfx_root.add_child(spark_mi)
		_death_vfx_sparks.append(spark_mi)
		_death_vfx_spark_dirs.append(sdir)

	_death_vfx_elapsed = 0.0
	_death_vfx_active = true


func _step_death_vfx(dt: float) -> void:
	if not _death_vfx_active:
		return
	_death_vfx_elapsed += dt
	var t: float = clampf(_death_vfx_elapsed / DEATH_VFX_DURATION_SEC, 0.0, 1.0)
	if t >= 1.0:
		_death_vfx_active = false
		if _death_vfx_root != null and is_instance_valid(_death_vfx_root):
			_death_vfx_root.visible = false
		return

	var ease_out: float = 1.0 - (1.0 - t) * (1.0 - t)
	var fade: float = (1.0 - t) * (1.0 - t)
	var scale_mult: float = 2.4 if is_boss else 1.0

	if _death_vfx_core != null and is_instance_valid(_death_vfx_core):
		var cs: float = lerpf(0.35, 1.95, ease_out) * scale_mult
		_death_vfx_core.scale = Vector3.ONE * cs
	if _death_vfx_ring != null and is_instance_valid(_death_vfx_ring):
		var rs: float = lerpf(0.4, 2.8, ease_out) * scale_mult
		_death_vfx_ring.scale = Vector3(rs, maxf(0.12, 0.45 * fade), rs)

	if _death_vfx_mat != null:
		var c: Color = _death_vfx_mat.albedo_color
		c.a = 0.92 * fade
		_death_vfx_mat.albedo_color = c
		_death_vfx_mat.emission_energy_multiplier = 7.5 * fade
	if _death_vfx_ring_mat != null:
		var rc: Color = _death_vfx_ring_mat.albedo_color
		rc.a = 0.90 * fade
		_death_vfx_ring_mat.albedo_color = rc
		_death_vfx_ring_mat.emission_energy_multiplier = 6.5 * fade

	var spark_dist: float = 2.6 * scale_mult * ease_out
	var spark_grav_drop: float = 1.45 * t * t * scale_mult
	for i: int in range(_death_vfx_sparks.size()):
		var smi: MeshInstance3D = _death_vfx_sparks[i]
		if smi == null or not is_instance_valid(smi):
			continue
		var sdir: Vector3 = _death_vfx_spark_dirs[i]
		smi.position = sdir * spark_dist + Vector3(0.0, -spark_grav_drop, 0.0)
		var ss: float = maxf(0.1, (1.0 - t * 0.75) * scale_mult)
		smi.scale = Vector3.ONE * ss


func _resolve_rain_wetness(params: Dictionary) -> float:
	if params.has("rain_wetness"):
		var raw_p: Variant = params["rain_wetness"]
		if (raw_p is float or raw_p is int) and is_finite(float(raw_p)):
			return clampf(float(raw_p), 0.0, 1.0)

	var gs_wetness: float = -1.0
	var gs: Node = _game_state()
	if gs != null and "rain_wetness" in gs:
		var raw_gs: Variant = gs.get("rain_wetness")
		if (raw_gs is float or raw_gs is int) and is_finite(float(raw_gs)):
			gs_wetness = clampf(float(raw_gs), 0.0, 1.0)

	var rs_wetness: float = -1.0
	if _can_read_shader_globals():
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

	if ProjectSettings.has_setting("shader_globals/global_rain_wetness"):
		var cfg: Variant = ProjectSettings.get_setting("shader_globals/global_rain_wetness")
		if cfg is Dictionary and cfg.has("value"):
			var raw_cfg: Variant = cfg["value"]
			if (raw_cfg is float or raw_cfg is int) and is_finite(float(raw_cfg)):
				return clampf(float(raw_cfg), 0.0, 1.0)

	return DEFAULT_RAIN_WETNESS


func _can_read_shader_globals() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if RenderingServer.get_video_adapter_name().is_empty():
		return false
	return ProjectSettings.has_setting("shader_globals/global_rain_wetness")


func _safe_param_float(params: Dictionary, key: String, fallback: float, min_val: float) -> float:
	if params.has(key):
		var raw: Variant = params[key]
		if (raw is float or raw is int) and is_finite(float(raw)):
			return maxf(min_val, float(raw))
	return maxf(min_val, fallback)


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _asset_registry() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AssetRegistry")


func _campus_director() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/CampusDirector")


func _audio_synth() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _play_sfx_3d(patch_id: StringName, world_pos: Vector3, volume_db: float = 0.0) -> void:
	var audio: Node = _audio_synth()
	if audio == null:
		return
	var safe_pos: Vector3 = world_pos if world_pos.is_finite() else Vector3.ZERO
	if audio.has_method(&"play_sfx_3d"):
		audio.call(&"play_sfx_3d", patch_id, safe_pos, volume_db)
	elif audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)
