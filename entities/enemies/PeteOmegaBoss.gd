class_name PeteOmegaBoss
extends "res://entities/enemies/EnemyBase.gd"
## 3-Phase Apex Boss: PETE-OMEGA (WARDEN-1869 / &"boss_pete_omega") — Wave 2E / M3C-3.
## 4.1m-tall, 4,200 HP / 800 Shield juggernaut with 2 active 2.0x weakpoints
## (Cracked Eye & Dorsal Steam Stacks), unstaggerable armor broken solely by
## BRITTLE_FROZEN (3.0x shatter + stagger) or EMP_OVERLOAD, and 3 monotonic HP-ratio phases:
##   Phase 1 (100%->65%): Forge-Breaker Hammer Slam (jump-dodgeable shockwave) & 15 m/s Bull-Charge
##   Phase 2 (65%->30%):  Slag Mortar Barrage, 1,000W Sweeping Eye Laser (cover-occluded),
##                        and bounded Star-Stalker reinforcements
##   Phase 3 (30%->0%):   Thermal Overdrive (1.35x cadence, 8.4 m/s stride, crimson reactor/steam glow)

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")
const MathGeoScript = preload("res://core/MathGeo.gd")

enum BossAttackState {
	IDLE_CHASE,
	HAMMER_WINDUP,
	HAMMER_SLAM,
	HAMMER_RECOVER,
	CHARGE_WINDUP,
	CHARGING,
	CHARGE_RECOVER,
	MORTAR_BARRAGE,
	EYE_LASER_CHARGE,
	EYE_LASER_SWEEP,
	SUMMON_CALL,
	STAGGERED,
	EMP_OVERLOAD,
	DEAD,
}

# Canonical Boss Stat Defaults (docs/02 §5.3, docs/04 §2.2)
const BOSS_DEFAULT_MAX_HP: float = 4200.0
const BOSS_DEFAULT_MAX_SHIELD: float = 800.0
const BOSS_DEFAULT_MOVE_SPEED: float = 7.0
const BOSS_OVERDRIVE_MOVE_SPEED: float = 8.4
const BOSS_DEFAULT_CHARGE_SPEED: float = 15.0
const BOSS_DEFAULT_PREFERRED_RANGE: float = 7.5
const BOSS_DEFAULT_DETECTION_RANGE: float = 120.0
const BOSS_DEFAULT_BOUNTY_CREDITS: int = 500
const BOSS_DEFAULT_DEATH_DESPAWN_SEC: float = 3.0
const BOSS_DISPLAY_NAME_DEFAULT: String = "PETE-OMEGA"

# Phase Thresholds & Cadence Multipliers
const PHASE_2_HP_RATIO: float = 0.65
const PHASE_3_HP_RATIO: float = 0.30
const PHASE_EPSILON: float = 1e-5
const PHASE_1_CADENCE_MULT: float = 1.0
const PHASE_2_CADENCE_MULT: float = 1.12
const PHASE_3_CADENCE_MULT: float = 1.35

# Dual Stagger-Break & Resistance Constants
const EMP_OVERLOAD_THRESHOLD: float = 100.0
const EMP_OVERLOAD_EPSILON: float = 1e-4
const EMP_HEAVY_DAMAGE_THRESHOLD: float = 80.0
const EMP_HEAVY_DURATION_THRESHOLD: float = 3.0
const EMP_OVERLOAD_MIN_SEC: float = 3.5
const EMP_OVERLOAD_MAX_SEC: float = 5.0
const EMP_OVERLOAD_DIRECT_MAX_SEC: float = 8.0
const EMP_OVERLOAD_POST_COOLDOWN_SEC: float = 6.0
const EMP_METER_DECAY_DELAY_SEC: float = 4.0
const EMP_METER_DECAY_RATE_PER_SEC: float = 12.0
const BRITTLE_SHATTER_STAGGER_SEC: float = 3.0
const BOSS_OPTIC_BLIND_MAX_SEC: float = 5.0
const BOSS_IFF_FRENZY_MAX_SEC: float = 6.0
const MAX_REENTRANT_HEALTH_FLUSHES: int = 4

# Phase 1+: Forge-Breaker Hammer Slam
const HAMMER_WINDUP_SEC: float = 0.65
const HAMMER_SLAM_ACTIVE_SEC: float = 0.22
const HAMMER_RECOVER_SEC: float = 0.55
const HAMMER_COOLDOWN_SEC: float = 3.2
const HAMMER_RADIUS_P12: float = 7.5
const HAMMER_RADIUS_P3: float = 8.5
const HAMMER_DAMAGE_P12: float = 45.0
const HAMMER_DAMAGE_P3: float = 55.0
const HAMMER_JUMP_CLEARANCE_M: float = 0.95
const HAMMER_LOWER_CLEARANCE_M: float = 2.2
const HAMMER_ENGAGE_RANGE_M: float = 9.5

# Phase 1+: Juggernaut Bull-Charge
const CHARGE_WINDUP_SEC: float = 0.55
const CHARGE_MAX_DURATION_SEC: float = 1.80
const CHARGE_RECOVER_SEC: float = 0.65
const CHARGE_COOLDOWN_SEC: float = 7.5
const CHARGE_MIN_RANGE_M: float = 8.5
const CHARGE_MAX_RANGE_M: float = 34.0
const CHARGE_RAM_RADIUS_M: float = 2.1
const CHARGE_RAM_DAMAGE: float = 55.0
const CHARGE_RAM_KNOCKBACK: float = 14.0
const CHARGE_BYPASS_HOLD_SEC: float = 0.10
const CHARGE_BYPASS_NORMAL_DOT: float = -0.15
const CHARGE_BYPASS_WEDGE_DOT: float = -0.25
const CHARGE_BYPASS_TAIL_FWD_MIN: float = 0.55
const CHARGE_BYPASS_TAIL_LAT_MAX: float = 0.835

# Phase 2+: Slag Mortar Barrage
const MORTAR_SHELL_INTERVAL_SEC: float = 0.24
const MORTAR_RECOVER_SEC: float = 0.45
const MORTAR_COOLDOWN_SEC: float = 8.5
const MORTAR_SHELLS_P2: int = 3
const MORTAR_SHELLS_P3: int = 4
const MORTAR_GRAVITY: float = 18.0
const MORTAR_DAMAGE: float = 42.0
const MORTAR_AOE_RADIUS: float = 5.0
const MORTAR_LIFETIME_SEC: float = 4.0
const MORTAR_SPREAD_M: float = 3.2

# Phase 2+: 1,000W Sweeping Mascot Eye Laser
const EYE_LASER_CHARGE_SEC: float = 0.60
const EYE_LASER_SWEEP_SEC_P2: float = 2.20
const EYE_LASER_SWEEP_SEC_P3: float = 1.65
const EYE_LASER_COOLDOWN_SEC: float = 10.5
const EYE_LASER_HALF_ARC_RAD: float = 0.55850536 # 32 degrees
const EYE_LASER_MAX_RANGE_M: float = 42.0
const EYE_LASER_TICK_DAMAGE: float = 14.0
const EYE_LASER_TICK_INTERVAL_SEC: float = 0.20

# Phase 2+: Bounded Star-Stalker Reinforcements (Runtime Dynamic Load Only)
const SUMMON_SCENE_PATH: String = "res://entities/enemies/StarshipEnforcer.tscn"
const MAX_ACTIVE_SUMMONS: int = 4
const MAX_TOTAL_SUMMONS: int = 8
const SUMMON_COOLDOWN_SEC: float = 18.0
const SUMMON_BATCH_SIZE: int = 2
const SUMMON_RING_RADIUS_M: float = 5.5
const SUMMON_CALL_ANIM_SEC: float = 0.50

# Fallback local socket offsets (for parallel M_MODELS .glb overrides missing markers)
const FALLBACK_SOCK_WP_EYE: Vector3 = Vector3(0.14, 3.60, -0.38)
const FALLBACK_SOCK_WP_STACKS: Vector3 = Vector3(0.0, 3.48, 0.54)
const FALLBACK_SOCK_HAMMER: Vector3 = Vector3(1.10, 2.02, -2.09)
const FALLBACK_SOCK_EYE: Vector3 = Vector3(0.0, 3.60, -0.40)
const FALLBACK_SOCK_MUZZLE: Vector3 = Vector3(0.14, 3.60, -0.44)
const FALLBACK_SOCK_EXHAUST: Vector3 = Vector3(0.0, 3.94, 0.50)

# VFX Pool Capacities (all owned under BossVFXRoot -> 0 orphans on queue_free)
const SHOCKWAVE_POOL_SIZE: int = 3
const BURST_POOL_SIZE: int = 4
const STEAM_POOL_SIZE: int = 6

@export var warden_designation: String = "WARDEN-1869"
@export var charge_speed: float = BOSS_DEFAULT_CHARGE_SPEED

## Display-name property synced to EnemyBase.boss_display_name.
var display_name: String:
	get:
		return boss_display_name if not boss_display_name.is_empty() else BOSS_DISPLAY_NAME_DEFAULT
	set(value):
		if not value.is_empty():
			boss_display_name = value

# Public Boss Phase & Status State (computed aliases exposed in get_property_list())
var current_phase: int = 1
var phase: int:
	get:
		return current_phase

var staggered: bool:
	get:
		return is_staggered()

var brittle_frozen: bool:
	get:
		return is_brittle_frozen()
	set(value):
		set_brittle_frozen(value)

var emp_overloaded: bool:
	get:
		return is_emp_overloaded()

var overdrive_active: bool:
	get:
		return is_overdrive_active()

var is_overdrive: bool:
	get:
		return is_overdrive_active()

var emp_overload_meter: float = 0.0
var emp_overload_timer: float = 0.0
var emp_overload_cooldown_timer: float = 0.0
var attack_state: BossAttackState = BossAttackState.IDLE_CHASE

# Weakpoint Area References (exactly 2 active 2.0x weakpoints)
var _wp_eye: Area3D = null
var _wp_stacks: Area3D = null

# Optional Articulated Visual Nodes (strictly null-checked for .glb compatibility)
var _arm_right_pivot: Node3D = null
var _arm_left_pivot: Node3D = null
var _leg_left: Node3D = null
var _leg_right: Node3D = null
var _head_mesh: MeshInstance3D = null
var _reactor_core: MeshInstance3D = null
var _steam_stacks_mesh: MeshInstance3D = null
var _hammer_mesh: MeshInstance3D = null

var _arm_right_base_rot: Vector3 = Vector3.ZERO
var _arm_left_base_rot: Vector3 = Vector3.ZERO
var _leg_left_base_rot: Vector3 = Vector3.ZERO
var _leg_right_base_rot: Vector3 = Vector3.ZERO
var _head_base_rot: Vector3 = Vector3.ZERO

# Per-Instance Emissive Material Overrides (NEVER mutates shared ArrayMesh materials)
var _emissive_entries: Array[Dictionary] = []

# Navigation & Signal Guards
var _nav_agent: NavigationAgent3D = null
var _emitting_boss_health: bool = false
var _pending_health_emit: bool = false
var _death_health_emitted: bool = false
var _has_emitted_health: bool = false
var _last_emitted_hp: float = -1.0
var _last_emitted_shield: float = -1.0
var _last_emitted_phase: int = -1
var _phase2_entered: bool = false
var _phase3_entered: bool = false

# Timers & Combat State Machine Internals
var _emp_meter_decay_delay_timer: float = 0.0
var _state_timer: float = 0.0
var _hammer_cooldown: float = 0.5
var _charge_cooldown: float = 3.5
var _mortar_cooldown: float = 4.0
var _laser_cooldown: float = 5.0
var _summon_cooldown: float = 10.0

var _explicit_attack_target: Node3D = null
var _hammer_impact_applied: bool = false

var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_elapsed: float = 0.0
var _charge_hit_ids: Dictionary = {}
var _charge_bypass_side: float = 0.0
var _charge_bypass_timer: float = 0.0

var _mortar_shells_remaining: int = 0
var _mortar_shells_total: int = 0
var _mortar_shell_index: int = 0
var _mortar_shot_timer: float = 0.0
var _mortar_target_pos: Vector3 = Vector3.ZERO
var _fallback_mortars: Array[Dictionary] = []

var _laser_center_yaw: float = 0.0
var _laser_pitch: float = -0.15
var _laser_sweep_dir: float = 1.0
var _laser_sweep_elapsed: float = 0.0
var _laser_sweep_duration: float = EYE_LASER_SWEEP_SEC_P2
var _laser_burn_cooldowns: Dictionary = {}

var _active_summons: Array[Node3D] = []
var _total_summons_spawned: int = 0
var _summon_triggered_in_state: bool = false

# Animation & VFX Pool State (strictly child of self -> BossVFXRoot)
var _vfx_root: Node3D = null
var _laser_beam_mesh: MeshInstance3D = null
var _laser_beam_mat: StandardMaterial3D = null
var _shockwave_pool: Array[Dictionary] = []
var _burst_pool: Array[Dictionary] = []
var _steam_pool: Array[Dictionary] = []
var _steam_emit_timer: float = 0.0
var _anim_time: float = 0.0
var _walk_cycle: float = 0.0
var _footstep_timer: float = 0.0


func _init() -> void:
	enemy_type = SchemasScript.BOSS_PETE_OMEGA
	max_hp = BOSS_DEFAULT_MAX_HP
	max_shield = BOSS_DEFAULT_MAX_SHIELD
	move_speed = BOSS_DEFAULT_MOVE_SPEED
	preferred_range = BOSS_DEFAULT_PREFERRED_RANGE
	detection_range = BOSS_DEFAULT_DETECTION_RANGE
	default_weakpoint_multiplier = 2.0
	weakpoint_kill_ram_refund = 1.5
	bounty_credits = BOSS_DEFAULT_BOUNTY_CREDITS
	use_gravity = true
	gravity_mps2 = 22.0
	can_be_staggered = false
	brittle_frozen_speed_scale = 0.0
	is_boss = true
	boss_display_name = BOSS_DISPLAY_NAME_DEFAULT
	death_despawn_delay_sec = BOSS_DEFAULT_DEATH_DESPAWN_SEC
	hp = max_hp
	shield = max_shield


func _ready() -> void:
	enemy_type = SchemasScript.BOSS_PETE_OMEGA
	is_boss = true
	can_be_staggered = false
	brittle_frozen_speed_scale = 0.0
	if not is_finite(max_hp) or max_hp <= 0.0:
		max_hp = BOSS_DEFAULT_MAX_HP
	if not is_finite(max_shield) or max_shield < 0.0:
		max_shield = BOSS_DEFAULT_MAX_SHIELD
	if not is_finite(move_speed) or move_speed <= 0.0:
		move_speed = BOSS_DEFAULT_MOVE_SPEED
	if not is_finite(charge_speed) or charge_speed <= 0.0:
		charge_speed = BOSS_DEFAULT_CHARGE_SPEED
	if boss_display_name.is_empty():
		boss_display_name = BOSS_DISPLAY_NAME_DEFAULT

	current_phase = 1
	attack_state = BossAttackState.IDLE_CHASE
	emp_overload_meter = 0.0
	emp_overload_timer = 0.0
	emp_overload_cooldown_timer = 0.0
	_emp_meter_decay_delay_timer = 0.0
	_phase2_entered = false
	_phase3_entered = false
	_emitting_boss_health = false
	_pending_health_emit = false
	_death_health_emitted = false
	_has_emitted_health = false
	_last_emitted_hp = -1.0
	_last_emitted_shield = -1.0
	_last_emitted_phase = -1
	_total_summons_spawned = 0
	_active_summons.clear()
	_fallback_mortars.clear()
	_charge_hit_ids.clear()
	_reset_charge_bypass()
	_laser_burn_cooldowns.clear()
	_explicit_attack_target = null

	_nav_agent = get_node_or_null("NavigationAgent3D") as NavigationAgent3D

	super._ready()

	_setup_vfx_pool()
	_update_visual_emissives(0.0)
	_emit_boss_health_safe()


func _exit_tree() -> void:
	_hide_eye_laser_beam()
	_reset_charge_bypass()
	if not is_dead and not _death_health_emitted and not _emitting_boss_health:
		var other_live_boss: bool = false
		var tree: SceneTree = get_tree()
		if tree != null:
			for node: Node in tree.get_nodes_in_group(&"boss"):
				if node == null or node == self or not is_instance_valid(node):
					continue
				if node.is_queued_for_deletion() or not node.is_inside_tree():
					continue
				if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
					continue
				if "is_dead" in node and bool(node.get("is_dead")):
					continue
				other_live_boss = true
				break
		if not other_live_boss:
			var bus: Node = _event_bus()
			if bus != null and bus.has_signal(&"boss_health_changed"):
				_emitting_boss_health = true
				bus.emit_signal(&"boss_health_changed", display_name, 0.0, max_hp, 0.0, max_shield, current_phase)
				_emitting_boss_health = false
	super._exit_tree()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	_tick_boss_timers(dt)

	if is_dead:
		_hide_eye_laser_beam()
		attack_state = BossAttackState.DEAD
	elif is_staggered() or is_emp_stunned() or is_brittle_frozen():
		_hide_eye_laser_beam()
		if attack_state != BossAttackState.STAGGERED and attack_state != BossAttackState.EMP_OVERLOAD:
			_cancel_active_attack()
		if is_emp_overloaded():
			attack_state = BossAttackState.EMP_OVERLOAD
	elif is_blinded():
		if attack_state == BossAttackState.EYE_LASER_CHARGE or attack_state == BossAttackState.EYE_LASER_SWEEP:
			_cancel_active_attack()

	super._physics_process(dt)

	# Sync post-stagger / post-overload state immediately after EnemyBase ticks status timers
	# so emp_overload_timer and stagger_timer expiring on the same tick leave zero 1-frame STAGGERED lag.
	if is_dead:
		attack_state = BossAttackState.DEAD
	elif is_emp_overloaded():
		attack_state = BossAttackState.EMP_OVERLOAD
	elif is_staggered():
		attack_state = BossAttackState.STAGGERED
	elif attack_state == BossAttackState.STAGGERED or attack_state == BossAttackState.EMP_OVERLOAD:
		attack_state = BossAttackState.IDLE_CHASE

	_tick_fallback_mortars(dt)
	_tick_vfx_pools(dt)
	_tick_procedural_animation(dt)
	_update_visual_emissives(dt)


# ==============================================================================
# Visual Setup, Weakpoints & Per-Instance Emissive Overrides
# ==============================================================================

func _ensure_body_collision_shape() -> void:
	var has_body: bool = false
	var has_torso: bool = false
	for child: Node in get_children():
		if child is CollisionShape3D:
			if String(child.name) == "TorsoCollisionShape":
				has_torso = true
			else:
				has_body = true
	if not has_body:
		var shape_node := CollisionShape3D.new()
		shape_node.name = "BodyCollisionShape"
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.75
		capsule.height = 4.1
		shape_node.shape = capsule
		shape_node.position = Vector3(0.0, 2.05, 0.0)
		add_child(shape_node)
	if not has_torso:
		var torso_node := CollisionShape3D.new()
		torso_node.name = "TorsoCollisionShape"
		var torso_box := BoxShape3D.new()
		torso_box.size = Vector3(2.4, 1.85, 1.3)
		torso_node.shape = torso_box
		torso_node.position = Vector3(0.0, 2.35, 0.0)
		add_child(torso_node)


func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_pete_omega()


## Override WITHOUT calling super() so EnemyBase does NOT register a 3rd duplicate
## weakpoint on the collocated Socket_Weakpoint alias.
func _setup_archetype_visual_and_weakpoints() -> void:
	var socket_parent: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self

	# Ensure fallback sockets exist when a parallel M_MODELS .glb omits any marker.
	_ensure_socket(socket_parent, &"Socket_Weakpoint_Eye", FALLBACK_SOCK_WP_EYE, {
		&"weakpoint_radius": 0.48,
		&"weakpoint_multiplier": 2.0,
		&"weakpoint_id": &"cracked_eye",
	})

	if get_socket(&"Socket_Weakpoint_Stacks") == null:
		var alias_sock: Node3D = get_socket(&"Socket_Weakpoint")
		if alias_sock != null and alias_sock.get_parent() is Node3D:
			_ensure_socket(alias_sock.get_parent() as Node3D, &"Socket_Weakpoint_Stacks", alias_sock.position, {
				&"weakpoint_radius": 0.65,
				&"weakpoint_multiplier": 2.0,
				&"weakpoint_id": &"dorsal_steam_stacks",
			})
		else:
			_ensure_socket(socket_parent, &"Socket_Weakpoint_Stacks", FALLBACK_SOCK_WP_STACKS, {
				&"weakpoint_radius": 0.65,
				&"weakpoint_multiplier": 2.0,
				&"weakpoint_id": &"dorsal_steam_stacks",
			})

	_ensure_socket(socket_parent, &"Socket_Hammer", FALLBACK_SOCK_HAMMER, {})
	_ensure_socket(socket_parent, &"Socket_Eye", FALLBACK_SOCK_EYE, {})
	_ensure_socket(socket_parent, &"Socket_Muzzle", FALLBACK_SOCK_MUZZLE, {})
	_ensure_socket(socket_parent, &"Socket_Exhaust", FALLBACK_SOCK_EXHAUST, {})

	# Register EXACTLY TWO 2.0x weakpoints (both active from Phase 1).
	_wp_eye = register_weakpoint_area(&"Socket_Weakpoint_Eye", 0.48, 2.0, "Weakpoint_CrackedEye")
	_wp_stacks = register_weakpoint_area(&"Socket_Weakpoint_Stacks", 0.65, 2.0, "Weakpoint_SteamStacks")

	# Null-checked cache of articulated visual sub-nodes for procedural animation.
	_arm_right_pivot = _find_visual_node3d("Arm_Right_Pivot")
	_arm_left_pivot = _find_visual_node3d("Arm_Left_Pivot")
	_leg_left = _find_visual_node3d("Leg_L")
	_leg_right = _find_visual_node3d("Leg_R")
	_head_mesh = _find_visual_mesh("HeadMesh")
	_reactor_core = _find_visual_mesh("ReactorCore")
	_steam_stacks_mesh = _find_visual_mesh("SteamStacksMesh")
	_hammer_mesh = _find_visual_mesh("HammerMesh")

	_arm_right_base_rot = _arm_right_pivot.rotation if _arm_right_pivot != null else Vector3.ZERO
	_arm_left_base_rot = _arm_left_pivot.rotation if _arm_left_pivot != null else Vector3.ZERO
	_leg_left_base_rot = _leg_left.rotation if _leg_left != null else Vector3.ZERO
	_leg_right_base_rot = _leg_right.rotation if _leg_right != null else Vector3.ZERO
	_head_base_rot = _head_mesh.rotation if _head_mesh != null else Vector3.ZERO

	_setup_instance_emissive_overrides()


func _ensure_socket(
	parent_node: Node3D,
	socket_name: StringName,
	fallback_pos: Vector3,
	metas: Dictionary
) -> Node3D:
	var existing: Node3D = get_socket(socket_name)
	if existing != null:
		return existing
	var marker := Marker3D.new()
	marker.name = String(socket_name)
	marker.position = fallback_pos
	for k: Variant in metas.keys():
		marker.set_meta(k as StringName, metas[k])
	parent_node.add_child(marker)
	return marker


func _find_visual_node3d(node_name: String) -> Node3D:
	if visual_root == null or not is_instance_valid(visual_root):
		return null
	var found: Node = visual_root.find_child(node_name, true, false)
	return found as Node3D if found is Node3D else null


func _find_visual_mesh(node_name: String) -> MeshInstance3D:
	var found: Node3D = _find_visual_node3d(node_name)
	return found as MeshInstance3D if found is MeshInstance3D else null


func _setup_instance_emissive_overrides() -> void:
	_emissive_entries.clear()
	_collect_emissive_overrides_for_mesh(_reactor_core, &"reactor")
	_collect_emissive_overrides_for_mesh(_steam_stacks_mesh, &"stacks")
	_collect_emissive_overrides_for_mesh(_hammer_mesh, &"hammer")
	_collect_emissive_overrides_for_mesh(_head_mesh, &"head")

	# Fallback scan for custom .glb visual trees with different node names.
	if _emissive_entries.is_empty() and visual_root != null and is_instance_valid(visual_root):
		_scan_emissive_overrides_recursive(visual_root)


func _scan_emissive_overrides_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		_collect_emissive_overrides_for_mesh(node as MeshInstance3D, &"generic")
	for child: Node in node.get_children():
		_scan_emissive_overrides_recursive(child)


func _collect_emissive_overrides_for_mesh(mi: MeshInstance3D, role: StringName) -> void:
	if mi == null or not is_instance_valid(mi) or mi.mesh == null:
		return
	var surf_count: int = mi.mesh.get_surface_count()
	for s: int in range(surf_count):
		var existing_override: Material = mi.get_surface_override_material(s)
		var src_mat: Material = existing_override if existing_override != null else mi.mesh.surface_get_material(s)
		if not (src_mat is StandardMaterial3D):
			continue
		var std_src: StandardMaterial3D = src_mat as StandardMaterial3D
		if not std_src.emission_enabled:
			continue
		# Duplicate per boss instance — NEVER mutate shared ArrayMesh / RobotMeshBuilder cache!
		var dup: StandardMaterial3D = std_src.duplicate() as StandardMaterial3D
		if dup == null:
			continue
		mi.set_surface_override_material(s, dup)
		_emissive_entries.append({
			"mesh_inst": mi,
			"surface_idx": s,
			"material": dup,
			"role": role,
			"base_color": dup.emission,
			"base_energy": dup.emission_energy_multiplier,
		})


# ==============================================================================
# Public Boss Phase, Status & Combat Inspection API
# ==============================================================================

func get_phase() -> int:
	return current_phase


func get_current_phase() -> int:
	return current_phase


func compute_phase_for_ratio(hp_ratio: float) -> int:
	if not is_finite(hp_ratio):
		return current_phase
	if hp_ratio > PHASE_2_HP_RATIO + PHASE_EPSILON:
		return 1
	if hp_ratio > PHASE_3_HP_RATIO + PHASE_EPSILON:
		return 2
	return 3


func get_attack_state_name() -> StringName:
	match attack_state:
		BossAttackState.IDLE_CHASE:
			return &"IDLE_CHASE"
		BossAttackState.HAMMER_WINDUP:
			return &"HAMMER_WINDUP"
		BossAttackState.HAMMER_SLAM:
			return &"HAMMER_SLAM"
		BossAttackState.HAMMER_RECOVER:
			return &"HAMMER_RECOVER"
		BossAttackState.CHARGE_WINDUP:
			return &"CHARGE_WINDUP"
		BossAttackState.CHARGING:
			return &"CHARGING"
		BossAttackState.CHARGE_RECOVER:
			return &"CHARGE_RECOVER"
		BossAttackState.MORTAR_BARRAGE:
			return &"MORTAR_BARRAGE"
		BossAttackState.EYE_LASER_CHARGE:
			return &"EYE_LASER_CHARGE"
		BossAttackState.EYE_LASER_SWEEP:
			return &"EYE_LASER_SWEEP"
		BossAttackState.SUMMON_CALL:
			return &"SUMMON_CALL"
		BossAttackState.STAGGERED:
			return &"STAGGERED"
		BossAttackState.EMP_OVERLOAD:
			return &"EMP_OVERLOAD"
		BossAttackState.DEAD:
			return &"DEAD"
		_:
			return &"IDLE_CHASE"


func is_overdrive_active() -> bool:
	return current_phase >= 3 and not is_dead


func is_emp_overloaded() -> bool:
	return emp_overload_timer > 0.0 and not is_dead


func get_emp_overload_ratio() -> float:
	if is_emp_overloaded():
		return 1.0
	return clampf(emp_overload_meter / EMP_OVERLOAD_THRESHOLD, 0.0, 1.0)


func get_effective_move_speed() -> float:
	var base_spd: float = super.get_effective_move_speed()
	if is_overdrive_active() and base_spd > 0.0:
		return base_spd * (BOSS_OVERDRIVE_MOVE_SPEED / BOSS_DEFAULT_MOVE_SPEED)
	return base_spd


# ==============================================================================
# Unstaggerable Armor & Dual Stagger-Break (BRITTLE_FROZEN + EMP_OVERLOAD)
# ==============================================================================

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
	brittle_frozen_timer = 0.0
	cryo_stacks = 0.0
	_cryo_decay_delay_timer = 0.0
	_update_visual_emissives(0.0)


## Override: PETE-OMEGA's unstaggerable armor rejects dry staggers (can_be_staggered = false),
## allowing stagger ONLY when bypass_immunity is true OR while BRITTLE_FROZEN / EMP_OVERLOAD.
## Does NOT consume brittle_frozen_timer so a subsequent kinetic/railgun hit still shatters for 3.0x.
func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	if is_dead or not is_finite(duration_sec) or duration_sec <= 0.0:
		return false
	var permitted: bool = (
		bypass_immunity
		or can_be_staggered
		or is_brittle_frozen()
		or is_emp_overloaded()
	)
	if not permitted:
		return false
	stagger_timer = maxf(stagger_timer, duration_sec)
	_cancel_active_attack()
	if attack_state != BossAttackState.EMP_OVERLOAD:
		attack_state = BossAttackState.STAGGERED
	return true


## Override WITHOUT calling super.apply_emp() (which unconditionally stuns on any duration > 0).
## Weak EMP builds emp_overload_meter; heavy EMP (>=80 dmg or >=3.0s dur) or cumulative >=100
## triggers EMP_OVERLOAD with anti-infinite-stunlock cooldown.
func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	if is_dead:
		return
	var safe_dur: float = duration_sec if (is_finite(duration_sec) and duration_sec > 0.0) else 0.0
	var safe_dmg: float = damage if (is_finite(damage) and damage > 0.0) else 0.0

	if safe_dmg > 0.0:
		var hit_pos: Vector3 = _safe_world_pos() + Vector3(0.0, 2.2, 0.0)
		apply_damage(safe_dmg, hit_pos, source, &"emp", false)
		if is_dead:
			return

	# Anti-infinite-stunlock: ignore overload buildup while overloaded or cooling down.
	if is_emp_overloaded() or emp_overload_cooldown_timer > 0.0:
		return

	var is_heavy: bool = (safe_dmg >= EMP_HEAVY_DAMAGE_THRESHOLD) or (safe_dur >= EMP_HEAVY_DURATION_THRESHOLD)
	if is_heavy:
		var overload_dur: float = clampf(maxf(EMP_OVERLOAD_MIN_SEC, safe_dur), EMP_OVERLOAD_MIN_SEC, EMP_OVERLOAD_MAX_SEC)
		_trigger_emp_overload(overload_dur, source)
		return

	if safe_dmg > 0.0 or safe_dur > 0.0:
		_emp_meter_decay_delay_timer = EMP_METER_DECAY_DELAY_SEC
		var buildup: float = safe_dmg * 1.0 + safe_dur * 25.0
		emp_overload_meter = minf(EMP_OVERLOAD_THRESHOLD, emp_overload_meter + buildup)
		if emp_overload_meter + EMP_OVERLOAD_EPSILON >= EMP_OVERLOAD_THRESHOLD:
			var overload_dur: float = clampf(maxf(EMP_OVERLOAD_MIN_SEC, safe_dur), EMP_OVERLOAD_MIN_SEC, EMP_OVERLOAD_MAX_SEC)
			_trigger_emp_overload(overload_dur, source)


func apply_emp_overload(duration_sec: float = EMP_OVERLOAD_MIN_SEC, source: Node = null) -> bool:
	if is_dead:
		return false
	if is_emp_overloaded() or emp_overload_cooldown_timer > 0.0:
		return false
	var safe_dur: float = duration_sec if (is_finite(duration_sec) and duration_sec > 0.0) else EMP_OVERLOAD_MIN_SEC
	var overload_dur: float = clampf(maxf(EMP_OVERLOAD_MIN_SEC, safe_dur), EMP_OVERLOAD_MIN_SEC, EMP_OVERLOAD_DIRECT_MAX_SEC)
	_trigger_emp_overload(overload_dur, source)
	return true


func _trigger_emp_overload(overload_dur: float, source: Node) -> void:
	emp_overload_meter = 0.0
	_emp_meter_decay_delay_timer = 0.0
	emp_overload_timer = maxf(emp_overload_timer, overload_dur)
	emp_stun_timer = maxf(emp_stun_timer, overload_dur)
	emp_overload_cooldown_timer = maxf(emp_overload_cooldown_timer, overload_dur + EMP_OVERLOAD_POST_COOLDOWN_SEC)
	_cancel_active_attack()
	apply_stagger(overload_dur, true)
	attack_state = BossAttackState.EMP_OVERLOAD
	var burst_pos: Vector3 = _safe_world_pos() + Vector3(0.0, 2.5, 0.0)
	_spawn_burst_vfx(burst_pos, Color(0.18, 0.90, 1.0, 1.0), 0.85, 4.4, 0.50, 8.0)
	_play_sfx_3d(&"emp_blast", burst_pos, 0.0)
	_on_emp_stunned(overload_dur, source)
	_update_visual_emissives(0.0)


func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	if is_dead:
		return false
	match hack_id:
		SchemasScript.HACK_SHORT_CIRCUIT:
			# Delegates through EnemyBase so rain >0.4 single-hop arcing stays intact while
			# self.apply_emp() routes through PeteOmegaBoss's EMP_OVERLOAD override.
			return super.apply_quickhack(hack_id, source, params)

		SchemasScript.HACK_OPTIC_BLIND:
			var capped_params: Dictionary = params.duplicate()
			var req_dur: float = _safe_param_float(params, "duration_sec", BOSS_OPTIC_BLIND_MAX_SEC, 0.1)
			capped_params["duration_sec"] = minf(req_dur, BOSS_OPTIC_BLIND_MAX_SEC)
			return super.apply_quickhack(hack_id, source, capped_params)

		SchemasScript.HACK_IFF_FRENZY:
			var capped_params: Dictionary = params.duplicate()
			var req_dur: float = _safe_param_float(params, "duration_sec", BOSS_IFF_FRENZY_MAX_SEC, 0.1)
			capped_params["duration_sec"] = minf(req_dur, BOSS_IFF_FRENZY_MAX_SEC)
			return super.apply_quickhack(hack_id, source, capped_params)

		SchemasScript.HACK_CAN_HIJACK:
			return super.apply_quickhack(hack_id, source, params)

		_:
			return super.apply_quickhack(hack_id, source, params)


# ==============================================================================
# Combat Lifecycle Hooks & Phase Transitions
# ==============================================================================

func _on_brittle_frozen_entered() -> void:
	_cancel_active_attack()
	_update_visual_emissives(0.0)
	_play_sfx_3d(&"weakpoint_crit", _safe_world_pos() + Vector3(0.0, 2.2, 0.0), -3.0)


func _on_brittle_shatter() -> void:
	_cancel_active_attack()
	if not is_dead and hp > 0.0:
		apply_stagger(BRITTLE_SHATTER_STAGGER_SEC, true)
	var burst_pos: Vector3 = _safe_world_pos() + Vector3(0.0, 2.3, 0.0)
	_spawn_burst_vfx(burst_pos, Color(0.45, 0.92, 1.0, 1.0), 0.70, 3.6, 0.45, 7.5)
	_play_sfx_3d(&"weakpoint_crit", burst_pos, 0.0)
	_play_sfx_3d(&"sfx_pete_stomp", burst_pos, -1.5)
	_update_visual_emissives(0.0)


@warning_ignore("unused_parameter")
func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	_hide_eye_laser_beam()
	_reset_charge_bypass()


@warning_ignore("unused_parameter")
func _on_blinded(duration_sec: float, source: Node) -> void:
	_explicit_attack_target = null
	if attack_state == BossAttackState.EYE_LASER_CHARGE or attack_state == BossAttackState.EYE_LASER_SWEEP:
		_cancel_active_attack()
	else:
		_hide_eye_laser_beam()


@warning_ignore("unused_parameter")
func _on_iff_frenzy_entered(duration_sec: float, source: Node) -> void:
	_explicit_attack_target = null
	_reset_charge_bypass()


@warning_ignore("unused_parameter")
func _on_damaged(
	actual_damage: float,
	hit_pos: Vector3,
	source: Node,
	damage_type: StringName,
	is_weakpoint: bool
) -> void:
	_sync_phase_from_hp()
	if hp > 0.0 and not is_dead:
		_emit_boss_health_safe()


@warning_ignore("unused_parameter")
func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	_sync_phase_from_hp()
	_cancel_active_attack()
	attack_state = BossAttackState.DEAD
	emp_overload_timer = 0.0
	emp_overload_meter = 0.0
	_fallback_mortars.clear()
	_hide_eye_laser_beam()
	var burst_pos: Vector3 = _safe_world_pos() + Vector3(0.0, 2.2, 0.0)
	_spawn_burst_vfx(burst_pos, Color(1.0, 0.35, 0.06, 1.0), 1.0, 6.0, 0.75, 9.0)
	_update_visual_emissives(0.0)
	_emit_death_boss_health()


func _sync_phase_from_hp() -> bool:
	var target_phase: int = maxi(current_phase, compute_phase_for_ratio(get_hp_ratio()))
	if target_phase <= current_phase:
		return false

	current_phase = target_phase

	if current_phase >= 2 and not _phase2_entered:
		_phase2_entered = true
		_on_enter_phase_2(hp > 0.0 and not is_dead)
	if current_phase >= 3 and not _phase3_entered:
		_phase3_entered = true
		_on_enter_phase_3(hp > 0.0 and not is_dead)

	if hp > 0.0 and not is_dead and attack_state != BossAttackState.STAGGERED and attack_state != BossAttackState.EMP_OVERLOAD:
		_cancel_active_attack()
	_update_visual_emissives(0.0)
	return true


func _on_enter_phase_2(boss_alive: bool) -> void:
	if not boss_alive:
		return
	var pos: Vector3 = _safe_world_pos() + Vector3(0.0, 3.4, 0.0)
	_spawn_burst_vfx(pos, Color(1.0, 0.65, 0.12, 1.0), 0.7, 4.5, 0.55, 7.5)
	_play_sfx_3d(&"sfx_carillon_curse", pos, 0.0)
	_mortar_cooldown = minf(_mortar_cooldown, 1.2)
	_laser_cooldown = minf(_laser_cooldown, 2.5)
	_summon_cooldown = SUMMON_COOLDOWN_SEC
	try_spawn_reinforcements(SUMMON_BATCH_SIZE)


func _on_enter_phase_3(boss_alive: bool) -> void:
	if not boss_alive:
		return
	var pos: Vector3 = _safe_world_pos() + Vector3(0.0, 3.0, 0.0)
	_spawn_burst_vfx(pos, Color(1.0, 0.16, 0.04, 1.0), 0.9, 5.5, 0.65, 9.5)
	_play_sfx_3d(&"train_horn", pos, 0.0)
	_play_sfx_3d(&"sfx_carillon_curse", pos, -1.0)
	_hammer_cooldown = minf(_hammer_cooldown, 0.8)
	_charge_cooldown = minf(_charge_cooldown, 2.0)
	_mortar_cooldown = minf(_mortar_cooldown, 1.5)
	_laser_cooldown = minf(_laser_cooldown, 2.5)


func _has_boss_health_snapshot_changed() -> bool:
	if not _has_emitted_health:
		return true
	return (
		not is_equal_approx(hp, _last_emitted_hp)
		or not is_equal_approx(shield, _last_emitted_shield)
		or current_phase != _last_emitted_phase
	)


func _emit_boss_health_once() -> void:
	_has_emitted_health = true
	_last_emitted_hp = hp
	_last_emitted_shield = shield
	_last_emitted_phase = current_phase
	emit_boss_health(current_phase)


func _emit_boss_health_safe() -> void:
	if _emitting_boss_health:
		_pending_health_emit = true
		return
	if _death_health_emitted:
		return

	var flushes: int = 0
	while true:
		_pending_health_emit = false
		if is_dead or hp <= 0.0:
			if _death_health_emitted:
				break
			_death_health_emitted = true
			_emitting_boss_health = true
			_emit_boss_health_once()
			_emitting_boss_health = false
			break

		if flushes > 0 and not _has_boss_health_snapshot_changed():
			break

		_emitting_boss_health = true
		_emit_boss_health_once()
		_emitting_boss_health = false

		if not _pending_health_emit:
			break

		if (is_dead or hp <= 0.0) and not _death_health_emitted:
			_pending_health_emit = false
			_death_health_emitted = true
			_emitting_boss_health = true
			_emit_boss_health_once()
			_emitting_boss_health = false
			break

		flushes += 1
		if flushes > MAX_REENTRANT_HEALTH_FLUSHES:
			_pending_health_emit = false
			break


func _emit_death_boss_health() -> void:
	if _death_health_emitted:
		return
	if _emitting_boss_health:
		_pending_health_emit = true
		return
	_death_health_emitted = true
	_pending_health_emit = false
	_emitting_boss_health = true
	_emit_boss_health_once()
	_emitting_boss_health = false


# ==============================================================================
# Bounded Star-Stalker Reinforcements (Runtime Dynamic Load)
# ==============================================================================

func get_active_summons() -> Array[Node3D]:
	_prune_active_summons()
	return _active_summons.duplicate()


func get_active_summon_count() -> int:
	_prune_active_summons()
	return _active_summons.size()


func get_total_summons_spawned() -> int:
	return _total_summons_spawned


func try_spawn_reinforcements(count: int = SUMMON_BATCH_SIZE) -> int:
	_prune_active_summons()
	if is_dead or not is_inside_tree() or count <= 0:
		return 0
	var parent_node: Node = get_parent()
	if parent_node == null:
		return 0

	var active_slots: int = maxi(0, MAX_ACTIVE_SUMMONS - _active_summons.size())
	var total_slots: int = maxi(0, MAX_TOTAL_SUMMONS - _total_summons_spawned)
	var budget: int = mini(count, mini(active_slots, total_slots))
	if budget <= 0:
		return 0

	var scene_path: String = _get_summon_scene_path()
	if not ResourceLoader.exists(scene_path):
		return 0
	var res: Resource = ResourceLoader.load(scene_path)
	if not (res is PackedScene):
		return 0
	var packed: PackedScene = res as PackedScene
	if not packed.can_instantiate():
		return 0

	var base_pos: Vector3 = _safe_world_pos()
	var spawned: int = 0
	for _i: int in range(budget):
		var inst: Node = packed.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			continue
		var minion: Node3D = inst as Node3D
		var angle: float = (float(_total_summons_spawned) * 1.6180339) * TAU
		var offset := Vector3(cos(angle) * SUMMON_RING_RADIUS_M, 0.1, sin(angle) * SUMMON_RING_RADIUS_M)
		parent_node.add_child(minion)
		minion.global_position = base_pos + offset
		_active_summons.append(minion)
		_total_summons_spawned += 1
		spawned += 1

	if spawned > 0:
		_play_sfx_3d(&"sfx_carillon_curse", base_pos + Vector3(0.0, 3.0, 0.0), -2.0)
	return spawned


func _prune_active_summons() -> void:
	var alive: Array[Node3D] = []
	for minion: Node3D in _active_summons:
		if minion == null or not is_instance_valid(minion):
			continue
		if minion.is_queued_for_deletion():
			continue
		if minion.has_method(&"is_alive") and not bool(minion.call(&"is_alive")):
			continue
		if "is_dead" in minion and bool(minion.get("is_dead")):
			continue
		alive.append(minion)
	_active_summons = alive


func _get_summon_scene_path() -> String:
	return String(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, SUMMON_SCENE_PATH))


func _can_spawn_reinforcements() -> bool:
	if is_dead or not is_inside_tree() or get_parent() == null:
		return false
	_prune_active_summons()
	if _active_summons.size() >= MAX_ACTIVE_SUMMONS or _total_summons_spawned >= MAX_TOTAL_SUMMONS:
		return false
	return ResourceLoader.exists(_get_summon_scene_path())


# ==============================================================================
# Public Attack Starters (Used by AI State Machine & Direct Probes)
# ==============================================================================

func start_hammer_slam(target: Node3D = null) -> bool:
	if not _can_start_attack():
		return false
	_cancel_active_attack()
	_explicit_attack_target = _resolve_attack_target(target)
	_hammer_impact_applied = false
	attack_state = BossAttackState.HAMMER_WINDUP
	_state_timer = HAMMER_WINDUP_SEC / _get_cadence_mult()
	return true


func start_bull_charge(target: Node3D = null) -> bool:
	if not _can_start_attack():
		return false
	_cancel_active_attack()
	var tgt: Node3D = _resolve_attack_target(target)
	_explicit_attack_target = tgt
	_charge_dir = _compute_flat_charge_dir(tgt)
	_charge_elapsed = 0.0
	_charge_hit_ids.clear()
	_reset_charge_bypass()
	attack_state = BossAttackState.CHARGE_WINDUP
	_state_timer = CHARGE_WINDUP_SEC / _get_cadence_mult()
	_play_sfx_3d(&"sfx_pete_stomp", _safe_world_pos(), -2.0)
	return true


func start_slag_mortar_barrage(target: Node3D = null) -> bool:
	if not _can_start_attack():
		return false
	_cancel_active_attack()
	var tgt: Node3D = _resolve_attack_target(target)
	_explicit_attack_target = tgt
	_mortar_shells_total = MORTAR_SHELLS_P3 if current_phase >= 3 else MORTAR_SHELLS_P2
	_mortar_shells_remaining = _mortar_shells_total
	_mortar_shell_index = 0
	_mortar_shot_timer = 0.02
	_mortar_target_pos = _compute_mortar_aim_pos(tgt)
	attack_state = BossAttackState.MORTAR_BARRAGE
	_state_timer = (float(_mortar_shells_total) * MORTAR_SHELL_INTERVAL_SEC + MORTAR_RECOVER_SEC) / _get_cadence_mult()
	return true


func start_eye_laser_sweep(target: Node3D = null) -> bool:
	if not _can_start_attack() or is_blinded():
		return false
	_cancel_active_attack()
	var tgt: Node3D = _resolve_attack_target(target)
	_explicit_attack_target = tgt
	_init_eye_laser_aim(tgt)
	_laser_sweep_dir = -_laser_sweep_dir
	_laser_sweep_elapsed = 0.0
	_laser_sweep_duration = EYE_LASER_SWEEP_SEC_P3 if current_phase >= 3 else EYE_LASER_SWEEP_SEC_P2
	_laser_burn_cooldowns.clear()
	attack_state = BossAttackState.EYE_LASER_CHARGE
	_state_timer = EYE_LASER_CHARGE_SEC / _get_cadence_mult()
	_play_sfx_3d(&"lorentz_railgun", _get_eye_laser_origin(), -2.0)
	return true


func _can_start_attack() -> bool:
	return not is_dead and not is_staggered() and not is_emp_stunned() and not is_brittle_frozen()


func _resolve_attack_target(explicit_target: Node3D) -> Node3D:
	if explicit_target != null and is_instance_valid(explicit_target):
		return explicit_target
	return acquire_target()


func _cancel_active_attack() -> void:
	_hide_eye_laser_beam()
	_hammer_impact_applied = false
	_mortar_shells_remaining = 0
	_charge_hit_ids.clear()
	_reset_charge_bypass()
	_laser_burn_cooldowns.clear()
	_summon_triggered_in_state = false
	_explicit_attack_target = null
	if not is_dead:
		attack_state = BossAttackState.IDLE_CHASE


func _reset_charge_bypass() -> void:
	_charge_bypass_side = 0.0
	_charge_bypass_timer = 0.0


# ==============================================================================
# Boss AI Combat State Machine
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	if is_dead:
		attack_state = BossAttackState.DEAD
		return

	if attack_state == BossAttackState.STAGGERED or attack_state == BossAttackState.EMP_OVERLOAD:
		attack_state = BossAttackState.IDLE_CHASE

	var live_target: Node3D = null
	if target != null and is_instance_valid(target):
		live_target = target
	elif _explicit_attack_target != null and is_instance_valid(_explicit_attack_target):
		live_target = _explicit_attack_target
	else:
		_explicit_attack_target = null

	match attack_state:
		BossAttackState.IDLE_CHASE:
			_tick_idle_chase(delta, live_target)
		BossAttackState.HAMMER_WINDUP:
			_tick_hammer_windup(delta, live_target)
		BossAttackState.HAMMER_SLAM:
			_tick_hammer_slam(delta)
		BossAttackState.HAMMER_RECOVER:
			_tick_recover_state(delta, _hammer_cooldown_reset)
		BossAttackState.CHARGE_WINDUP:
			_tick_charge_windup(delta, live_target)
		BossAttackState.CHARGING:
			_tick_charging(delta, live_target)
		BossAttackState.CHARGE_RECOVER:
			_tick_recover_state(delta, _charge_cooldown_reset)
		BossAttackState.MORTAR_BARRAGE:
			_tick_mortar_barrage(delta, live_target)
		BossAttackState.EYE_LASER_CHARGE:
			_tick_eye_laser_charge(delta, live_target)
		BossAttackState.EYE_LASER_SWEEP:
			_tick_eye_laser_sweep(delta)
		BossAttackState.SUMMON_CALL:
			_tick_summon_call(delta)
		_:
			attack_state = BossAttackState.IDLE_CHASE


func _tick_idle_chase(dt: float, target: Node3D) -> void:
	if target == null or not is_instance_valid(target) or is_blinded():
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * dt)
		return

	var target_pos: Vector3 = sanitize_vec3(target.global_position)
	var my_pos: Vector3 = _safe_world_pos()
	safe_look_at_horizontal(target_pos, dt, 6.5 * _get_cadence_mult())

	var flat_dist: float = Vector2(target_pos.x - my_pos.x, target_pos.z - my_pos.z).length()

	# Priority 1: Phase 2+ bounded reinforcements
	if current_phase >= 2 and _summon_cooldown <= 0.0 and _can_spawn_reinforcements():
		_summon_triggered_in_state = false
		attack_state = BossAttackState.SUMMON_CALL
		_state_timer = SUMMON_CALL_ANIM_SEC / _get_cadence_mult()
		return

	# Priority 2: Close-range Forge-Breaker Hammer Slam
	if flat_dist <= HAMMER_ENGAGE_RANGE_M and _hammer_cooldown <= 0.0:
		if start_hammer_slam(target):
			return

	# Priority 3: Phase 2+ Sweeping Eye Laser
	if current_phase >= 2 and flat_dist >= 8.0 and flat_dist <= 38.0 and _laser_cooldown <= 0.0:
		if start_eye_laser_sweep(target):
			return

	# Priority 4: Phase 2+ Slag Mortar Barrage
	if current_phase >= 2 and flat_dist >= 9.0 and flat_dist <= 45.0 and _mortar_cooldown <= 0.0:
		if start_slag_mortar_barrage(target):
			return

	# Priority 5: Mid-range Juggernaut Bull-Charge
	if flat_dist >= CHARGE_MIN_RANGE_M and flat_dist <= CHARGE_MAX_RANGE_M and _charge_cooldown <= 0.0:
		if start_bull_charge(target):
			return

	# Stride pursuit via NavigationAgent3D (guarded) or NaN-safe direct steering
	var stop_dist: float = maxf(3.0, preferred_range * 0.72)
	if flat_dist > stop_dist:
		var chase_dir: Vector3 = _compute_chase_direction(target_pos)
		var spd: float = get_effective_move_speed()
		velocity.x = move_toward(velocity.x, chase_dir.x * spd, 22.0 * dt)
		velocity.z = move_toward(velocity.z, chase_dir.z * spd, 22.0 * dt)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)


func _tick_hammer_windup(dt: float, target: Node3D) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
	if target != null and is_instance_valid(target):
		safe_look_at_horizontal(sanitize_vec3(target.global_position), dt, 7.5)
	_state_timer -= dt
	if _state_timer <= 0.0:
		attack_state = BossAttackState.HAMMER_SLAM
		_state_timer = HAMMER_SLAM_ACTIVE_SEC / _get_cadence_mult()
		_hammer_impact_applied = false


func _tick_hammer_slam(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 28.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 28.0 * dt)
	if not _hammer_impact_applied:
		_hammer_impact_applied = true
		_execute_hammer_shockwave()
	_state_timer -= dt
	if _state_timer <= 0.0:
		attack_state = BossAttackState.HAMMER_RECOVER
		_state_timer = HAMMER_RECOVER_SEC / _get_cadence_mult()


func _execute_hammer_shockwave() -> void:
	if _arm_right_pivot != null and is_instance_valid(_arm_right_pivot):
		_arm_right_pivot.rotation.x = _arm_right_base_rot.x - 0.72
	var my_pos: Vector3 = _safe_world_pos()
	var ground_y: float = my_pos.y
	var impact_pos := Vector3(my_pos.x, ground_y, my_pos.z)

	var is_p3: bool = current_phase >= 3
	var radius: float = HAMMER_RADIUS_P3 if is_p3 else HAMMER_RADIUS_P12
	var damage: float = HAMMER_DAMAGE_P3 if is_p3 else HAMMER_DAMAGE_P12
	var ring_color: Color = Color(1.0, 0.18, 0.04, 1.0) if is_p3 else Color(1.0, 0.68, 0.14, 1.0)

	_spawn_shockwave_vfx(impact_pos + Vector3(0.0, 0.12, 0.0), ring_color, 0.65, radius, 0.55)
	_play_sfx_3d(&"sfx_pete_stomp", impact_pos, 1.0)
	_play_sfx_3d(&"thermite_blast", impact_pos, -1.5)

	var hit_ids: Dictionary = {}
	var frenzied: bool = is_iff_frenzied()
	var mask: int = (
		(PhysicsLayersScript.ENEMIES_NPCS | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
		if frenzied
		else (PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
	)

	if is_inside_tree() and get_world_3d() != null:
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsShapeQueryParameters3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = radius + 0.5
			query.shape = sphere
			query.transform = Transform3D(Basis.IDENTITY, impact_pos + Vector3(0.0, 0.8, 0.0))
			query.collision_mask = mask
			query.collide_with_areas = false
			query.collide_with_bodies = true
			query.exclude = _collect_self_exclude_rids()
			var results: Array[Dictionary] = space_state.intersect_shape(query, 32)
			for res: Dictionary in results:
				var col: Variant = res.get("collider", null)
				if col is Node3D:
					_try_apply_hammer_hit(col as Node3D, impact_pos, radius, damage, frenzied, hit_ids)

	# Non-collider group fallback (lightweight mock targets in isolated tests).
	if is_inside_tree() and get_tree() != null:
		var group_name: StringName = &"enemies" if frenzied else &"player"
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if node is Node3D and not (node is CollisionObject3D):
				_try_apply_hammer_hit(node as Node3D, impact_pos, radius, damage, frenzied, hit_ids)


func _try_apply_hammer_hit(
	candidate: Node3D,
	impact_pos: Vector3,
	radius: float,
	damage: float,
	frenzied: bool,
	hit_ids: Dictionary
) -> void:
	var target: Node3D = _resolve_damage_owner(candidate)
	if target == null or target == self:
		return
	if frenzied and _is_player_or_occupied_vehicle(target):
		return
	if not frenzied and target.is_in_group(&"enemies"):
		return
	var tid: int = target.get_instance_id()
	if hit_ids.has(tid):
		return
	var tpos: Vector3 = sanitize_vec3(target.global_position)
	var flat_dist: float = Vector2(tpos.x - impact_pos.x, tpos.z - impact_pos.z).length()
	if flat_dist > radius:
		return
	# Jump-dodgeable ground shockwave: targets elevated above impact_pos.y + HAMMER_JUMP_CLEARANCE_M (0.95m) clear it cleanly.
	if tpos.y > impact_pos.y + HAMMER_JUMP_CLEARANCE_M:
		return
	if tpos.y < impact_pos.y - HAMMER_LOWER_CLEARANCE_M:
		return
	hit_ids[tid] = true
	var out_dir: Vector3 = safe_direction_to(
		Vector3(impact_pos.x, 0.0, impact_pos.z),
		Vector3(tpos.x, 0.0, tpos.z)
	)
	if out_dir.length_squared() < 0.01:
		out_dir = _safe_horizontal_forward()
	var impulse: Vector3 = out_dir * 10.0 + Vector3(0.0, 5.0, 0.0)
	_deal_damage_to_node(target, damage, tpos, &"thermite", impulse)


func _tick_charge_windup(dt: float, target: Node3D) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 26.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 26.0 * dt)
	if target != null and is_instance_valid(target):
		safe_look_at_horizontal(sanitize_vec3(target.global_position), dt, 9.0)
	_state_timer -= dt
	if _state_timer <= 0.0:
		_charge_dir = _compute_flat_charge_dir(target)
		_charge_elapsed = 0.0
		_charge_hit_ids.clear()
		_reset_charge_bypass()
		attack_state = BossAttackState.CHARGING
		_state_timer = CHARGE_MAX_DURATION_SEC
		_play_sfx_3d(&"sfx_pete_stomp", _safe_world_pos(), 0.5)


func _tick_charging(dt: float, target: Node3D) -> void:
	_charge_elapsed += dt
	_state_timer -= dt

	if target != null and is_instance_valid(target):
		var desired_dir: Vector3 = _compute_flat_charge_dir(target)
		if desired_dir.length_squared() > 0.01:
			var cur_yaw: float = atan2(-_charge_dir.x, -_charge_dir.z)
			var dst_yaw: float = atan2(-desired_dir.x, -desired_dir.z)
			var new_yaw: float = lerp_angle(cur_yaw, dst_yaw, clampf(1.1 * dt, 0.0, 1.0))
			_charge_dir = Vector3(-sin(new_yaw), 0.0, -cos(new_yaw)).normalized()

	var safe_spd: float = charge_speed if (is_finite(charge_speed) and charge_speed > 0.0) else BOSS_DEFAULT_CHARGE_SPEED
	var hit_wall: bool = _charge_elapsed > 0.08 and _hit_static_wall_slide()
	var move_dir: Vector3 = _charge_dir
	if not hit_wall:
		var bypass_dir: Vector3 = _compute_dynamic_body_bypass_dir(dt)
		if bypass_dir.length_squared() > 0.01:
			move_dir = bypass_dir
	velocity.x = move_dir.x * safe_spd
	velocity.z = move_dir.z * safe_spd
	safe_look_at_horizontal(_safe_world_pos() + _charge_dir * 10.0, dt, 14.0)

	_check_charge_ram_hits()

	if hit_wall:
		var wall_pos: Vector3 = _safe_world_pos() + _charge_dir * 1.2 + Vector3(0.0, 1.6, 0.0)
		_spawn_burst_vfx(wall_pos, Color(1.0, 0.55, 0.12, 1.0), 0.5, 2.6, 0.35, 6.5)
		_play_sfx_3d(&"sfx_pete_stomp", wall_pos, 1.0)

	if hit_wall or _state_timer <= 0.0:
		_reset_charge_bypass()
		attack_state = BossAttackState.CHARGE_RECOVER
		_state_timer = CHARGE_RECOVER_SEC / _get_cadence_mult()


func _hit_static_wall_slide() -> bool:
	var count: int = get_slide_collision_count()
	for i: int in range(count):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col == null:
			continue
		var normal: Vector3 = col.get_normal()
		if not normal.is_finite() or absf(normal.y) >= 0.5:
			continue
		var collider: Object = col.get_collider()
		if collider is CollisionObject3D:
			if ((collider as CollisionObject3D).collision_layer & PhysicsLayersScript.WORLD_STATIC) != 0:
				return true
	return false


func _compute_dynamic_body_bypass_dir(dt: float) -> Vector3:
	var right := Vector3(-_charge_dir.z, 0.0, _charge_dir.x)
	if right.length_squared() < 1e-6:
		right = Vector3.RIGHT
	else:
		right = right.normalized()

	var my_pos: Vector3 = _safe_world_pos()
	var count: int = get_slide_collision_count()
	var hit_count: int = 0
	var rel_right_sum: float = 0.0

	# Pass 1: detect blocking dynamic bodies and average lateral offset to latch side cleanly.
	for i: int in range(count):
		var col: KinematicCollision3D = get_slide_collision(i)
		if col == null:
			continue
		var normal: Vector3 = col.get_normal()
		if not normal.is_finite() or absf(normal.y) >= 0.5:
			continue
		var collider: Object = col.get_collider()
		if not (collider is CollisionObject3D):
			continue
		var co: CollisionObject3D = collider as CollisionObject3D
		if (co.collision_layer & PhysicsLayersScript.WORLD_STATIC) != 0:
			continue
		var flat_n := Vector3(normal.x, 0.0, normal.z)
		if flat_n.length_squared() < 1e-4:
			continue
		flat_n = flat_n.normalized()
		if flat_n.dot(_charge_dir) < CHARGE_BYPASS_NORMAL_DOT:
			hit_count += 1
			var rel_to_self: Vector3 = sanitize_vec3(co.global_position) - my_pos
			rel_right_sum += rel_to_self.dot(right)

	if hit_count > 0:
		if _charge_bypass_side == 0.0:
			var avg_rel_right: float = rel_right_sum / float(hit_count)
			_charge_bypass_side = -1.0 if avg_rel_right > 0.05 else 1.0

		var side_vec: Vector3 = right * _charge_bypass_side
		var has_blocking: bool = false
		var best_n := Vector3.ZERO
		var best_oppose: float = INF

		# Pass 2: pick the blocking normal most opposing our committed bypass side (un-wedges tight gaps).
		for i: int in range(count):
			var col: KinematicCollision3D = get_slide_collision(i)
			if col == null:
				continue
			var normal: Vector3 = col.get_normal()
			if not normal.is_finite() or absf(normal.y) >= 0.5:
				continue
			var collider: Object = col.get_collider()
			if not (collider is CollisionObject3D):
				continue
			var co: CollisionObject3D = collider as CollisionObject3D
			if (co.collision_layer & PhysicsLayersScript.WORLD_STATIC) != 0:
				continue
			var flat_n := Vector3(normal.x, 0.0, normal.z)
			if flat_n.length_squared() < 1e-4:
				continue
			flat_n = flat_n.normalized()
			if flat_n.dot(_charge_dir) < CHARGE_BYPASS_NORMAL_DOT:
				var oppose: float = flat_n.dot(side_vec)
				if not has_blocking or oppose < best_oppose:
					has_blocking = true
					best_oppose = oppose
					best_n = flat_n

		if has_blocking:
			_charge_bypass_timer = CHARGE_BYPASS_HOLD_SEC
			var tangent := Vector3(best_n.z, 0.0, -best_n.x) * _charge_bypass_side
			if best_oppose < CHARGE_BYPASS_WEDGE_DOT:
				return (tangent + side_vec * 0.25).normalized()
			return (tangent + _charge_dir * 0.25).normalized()

	if _charge_bypass_timer > 0.0 and _charge_bypass_side != 0.0:
		_charge_bypass_timer = maxf(0.0, _charge_bypass_timer - dt)
		var alpha: float = clampf(_charge_bypass_timer / CHARGE_BYPASS_HOLD_SEC, 0.0, 1.0)
		var fwd_w: float = lerpf(1.0, CHARGE_BYPASS_TAIL_FWD_MIN, alpha)
		var lat_w: float = CHARGE_BYPASS_TAIL_LAT_MAX * alpha
		return (_charge_dir * fwd_w + right * _charge_bypass_side * lat_w).normalized()

	return Vector3.ZERO


func _check_charge_ram_hits() -> void:
	var my_pos: Vector3 = _safe_world_pos()
	var probe_pos: Vector3 = my_pos + Vector3(0.0, 1.5, 0.0) + _charge_dir * 1.1
	var frenzied: bool = is_iff_frenzied()
	var mask: int = (
		(PhysicsLayersScript.ENEMIES_NPCS | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
		if frenzied
		else (PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
	)

	if is_inside_tree() and get_world_3d() != null:
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsShapeQueryParameters3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = CHARGE_RAM_RADIUS_M
			query.shape = sphere
			query.transform = Transform3D(Basis.IDENTITY, probe_pos)
			query.collision_mask = mask
			query.collide_with_areas = false
			query.collide_with_bodies = true
			query.exclude = _collect_self_exclude_rids()
			var results: Array[Dictionary] = space_state.intersect_shape(query, 16)
			for res: Dictionary in results:
				var col: Variant = res.get("collider", null)
				if col is Node3D:
					_try_apply_charge_hit(col as Node3D, frenzied)

	if is_inside_tree() and get_tree() != null:
		var group_name: StringName = &"enemies" if frenzied else &"player"
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if node is Node3D and not (node is CollisionObject3D):
				var tpos: Vector3 = sanitize_vec3((node as Node3D).global_position)
				if Vector2(tpos.x - probe_pos.x, tpos.z - probe_pos.z).length() <= CHARGE_RAM_RADIUS_M:
					_try_apply_charge_hit(node as Node3D, frenzied)


func _try_apply_charge_hit(candidate: Node3D, frenzied: bool) -> void:
	var target: Node3D = _resolve_damage_owner(candidate)
	if target == null or target == self:
		return
	if frenzied and _is_player_or_occupied_vehicle(target):
		return
	if not frenzied and target.is_in_group(&"enemies"):
		return
	var tid: int = target.get_instance_id()
	if _charge_hit_ids.has(tid):
		return
	_charge_hit_ids[tid] = true
	var tpos: Vector3 = sanitize_vec3(target.global_position)
	var impulse: Vector3 = _charge_dir * CHARGE_RAM_KNOCKBACK + Vector3(0.0, 4.5, 0.0)
	_deal_damage_to_node(target, CHARGE_RAM_DAMAGE, tpos, &"kinetic", impulse)
	_play_sfx_3d(&"sfx_pete_stomp", tpos, 0.5)


func _tick_mortar_barrage(dt: float, target: Node3D) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 22.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 22.0 * dt)
	if target != null and is_instance_valid(target):
		_mortar_target_pos = _compute_mortar_aim_pos(target)
		safe_look_at_horizontal(_mortar_target_pos, dt, 6.0)

	if _mortar_shells_remaining > 0:
		_mortar_shot_timer -= dt
		if _mortar_shot_timer <= 0.0:
			_fire_one_slag_mortar_shell()
			_mortar_shells_remaining -= 1
			_mortar_shell_index += 1
			_mortar_shot_timer = MORTAR_SHELL_INTERVAL_SEC / _get_cadence_mult()

	_state_timer -= dt
	if _mortar_shells_remaining <= 0 and _state_timer <= 0.0:
		_mortar_cooldown = MORTAR_COOLDOWN_SEC / _get_cadence_mult()
		_explicit_attack_target = null
		attack_state = BossAttackState.IDLE_CHASE


func _fire_one_slag_mortar_shell() -> void:
	var origin: Vector3 = _get_mortar_origin()
	var spread := Vector3.ZERO
	if _mortar_shell_index > 0:
		var ring_count: int = maxi(1, _mortar_shells_total - 1)
		var angle: float = (float(_mortar_shell_index - 1) / float(ring_count)) * TAU
		spread = Vector3(cos(angle) * MORTAR_SPREAD_M, 0.0, sin(angle) * MORTAR_SPREAD_M)

	var aim_pos: Vector3 = sanitize_vec3(_mortar_target_pos + spread)
	var delta_pos: Vector3 = aim_pos - origin
	var horiz_dist: float = Vector2(delta_pos.x, delta_pos.z).length()
	var flight_t: float = clampf(horiz_dist / 16.0, 0.75, 1.85)
	var vx: float = delta_pos.x / flight_t
	var vz: float = delta_pos.z / flight_t
	var vy: float = (delta_pos.y + 0.5 * MORTAR_GRAVITY * flight_t * flight_t) / flight_t
	var launch_vel: Vector3 = sanitize_vec3(Vector3(vx, vy, vz))
	if launch_vel.length_squared() < 1.0:
		launch_vel = (_safe_horizontal_forward() + Vector3(0.0, 0.85, 0.0)).normalized() * 18.0

	var launch_speed: float = clampf(launch_vel.length(), 6.0, 48.0)
	var launch_dir: Vector3 = launch_vel.normalized()

	var frenzied: bool = is_iff_frenzied()
	var is_player_faction: bool = get_projectile_is_player_faction()
	var pm: Node = get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		pm.call(
			&"spawn_projectile",
			origin,
			launch_dir,
			launch_speed,
			MORTAR_DAMAGE,
			self,
			is_player_faction,
			&"thermite",
			{
				"gravity": MORTAR_GRAVITY,
				"aoe_radius": MORTAR_AOE_RADIUS,
				"lifetime_sec": MORTAR_LIFETIME_SEC,
				"color": Color(1.0, 0.36, 0.05, 1.0),
				"scale": 1.85,
				"hit_enemies": frenzied,
			}
		)
	else:
		# Standalone fallback when ProjectileManager is unmounted.
		_spawn_fallback_mortar_shell(origin, launch_dir * launch_speed, frenzied)

	_play_sfx_3d(&"thermite_blast", origin, -5.0)


func _spawn_fallback_mortar_shell(origin: Vector3, launch_vel: Vector3, frenzied: bool) -> void:
	_fallback_mortars.append({
		"pos": origin,
		"vel": launch_vel,
		"age": 0.0,
		"max_age": MORTAR_LIFETIME_SEC,
		"ground_y": _safe_world_pos().y,
		"frenzied": frenzied,
	})


func _tick_fallback_mortars(dt: float) -> void:
	if _fallback_mortars.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for shell: Dictionary in _fallback_mortars:
		var pos: Vector3 = sanitize_vec3(shell["pos"] as Vector3)
		var vel: Vector3 = sanitize_vec3(shell["vel"] as Vector3)
		var age: float = float(shell["age"]) + dt
		var max_age: float = float(shell["max_age"])
		var ground_y: float = float(shell["ground_y"])
		vel.y -= MORTAR_GRAVITY * dt
		pos += vel * dt
		if pos.y <= ground_y or age >= max_age:
			_detonate_fallback_mortar(Vector3(pos.x, maxf(pos.y, ground_y), pos.z), bool(shell["frenzied"]))
		else:
			shell["pos"] = pos
			shell["vel"] = vel
			shell["age"] = age
			remaining.append(shell)
	_fallback_mortars = remaining


func _detonate_fallback_mortar(impact_pos: Vector3, shell_frenzied: bool) -> void:
	_spawn_burst_vfx(impact_pos + Vector3(0.0, 0.3, 0.0), Color(1.0, 0.36, 0.05, 1.0), 0.6, MORTAR_AOE_RADIUS * 0.75, 0.45, 7.5)
	_play_sfx_3d(&"thermite_blast", impact_pos, -1.5)
	if not is_inside_tree():
		return

	var hit_ids: Dictionary = {}
	var mask: int = (
		(PhysicsLayersScript.ENEMIES_NPCS | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
		if shell_frenzied
		else (PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
	)

	if get_world_3d() != null:
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsShapeQueryParameters3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = MORTAR_AOE_RADIUS
			query.shape = sphere
			query.transform = Transform3D(Basis.IDENTITY, impact_pos)
			query.collision_mask = mask
			query.collide_with_areas = false
			query.collide_with_bodies = true
			query.exclude = _collect_self_exclude_rids()
			for res: Dictionary in space_state.intersect_shape(query, 24):
				var col: Variant = res.get("collider", null)
				if col is Node3D:
					var target: Node3D = _resolve_damage_owner(col as Node3D)
					if target == null or target == self:
						continue
					if shell_frenzied and _is_player_or_occupied_vehicle(target):
						continue
					if not shell_frenzied and target.is_in_group(&"enemies"):
						continue
					var tid: int = target.get_instance_id()
					if hit_ids.has(tid):
						continue
					hit_ids[tid] = true
					_deal_damage_to_node(target, MORTAR_DAMAGE, sanitize_vec3(target.global_position), &"thermite")

	# Non-collider group fallback (strictly excludes &"player" when shell_frenzied).
	if get_tree() != null:
		var group_name: StringName = &"enemies" if shell_frenzied else &"player"
		for node: Node in get_tree().get_nodes_in_group(group_name):
			if node is Node3D and not (node is CollisionObject3D):
				var target: Node3D = _resolve_damage_owner(node as Node3D)
				if target == null or target == self:
					continue
				if shell_frenzied and _is_player_or_occupied_vehicle(target):
					continue
				if not shell_frenzied and target.is_in_group(&"enemies"):
					continue
				var tid: int = target.get_instance_id()
				if hit_ids.has(tid):
					continue
				var tpos: Vector3 = sanitize_vec3(target.global_position)
				if tpos.distance_to(impact_pos) <= MORTAR_AOE_RADIUS:
					hit_ids[tid] = true
					_deal_damage_to_node(target, MORTAR_DAMAGE, tpos, &"thermite")


func _tick_eye_laser_charge(dt: float, target: Node3D) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
	if is_blinded():
		_cancel_active_attack()
		return
	if target != null and is_instance_valid(target):
		_init_eye_laser_aim(target)
		safe_look_at_horizontal(sanitize_vec3(target.global_position), dt, 7.0)
	_update_eye_laser_telegraph()
	_state_timer -= dt
	if _state_timer <= 0.0:
		_laser_sweep_elapsed = 0.0
		_laser_burn_cooldowns.clear()
		attack_state = BossAttackState.EYE_LASER_SWEEP


func _tick_eye_laser_sweep(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
	if is_blinded():
		_cancel_active_attack()
		return

	# Tick per-target burn cooldowns.
	var expired_keys: Array = []
	for tid: Variant in _laser_burn_cooldowns.keys():
		var rem: float = float(_laser_burn_cooldowns[tid]) - dt
		if rem <= 0.0:
			expired_keys.append(tid)
		else:
			_laser_burn_cooldowns[tid] = rem
	for tid: Variant in expired_keys:
		_laser_burn_cooldowns.erase(tid)

	_laser_sweep_elapsed += dt
	var t: float = clampf(_laser_sweep_elapsed / maxf(0.1, _laser_sweep_duration), 0.0, 1.0)
	var angle_offset: float = lerpf(-EYE_LASER_HALF_ARC_RAD, EYE_LASER_HALF_ARC_RAD, t) * _laser_sweep_dir
	var sweep_yaw: float = _laser_center_yaw + angle_offset
	var cos_p: float = cos(_laser_pitch)
	var ray_dir: Vector3 = Vector3(
		-sin(sweep_yaw) * cos_p,
		sin(_laser_pitch),
		-cos(sweep_yaw) * cos_p
	).normalized()

	var origin: Vector3 = _get_eye_laser_origin()
	var end_pos: Vector3 = origin + ray_dir * EYE_LASER_MAX_RANGE_M
	var hit_point: Vector3 = end_pos
	var hit_dist: float = EYE_LASER_MAX_RANGE_M

	var frenzied: bool = is_iff_frenzied()
	var mask: int = (
		(PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.ENEMIES_NPCS | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS)
		if frenzied
		else PhysicsLayersScript.MASK_PROJ_ENEMY
	)

	if is_inside_tree() and get_world_3d() != null:
		var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space_state != null:
			var query := PhysicsLayersScript.make_ray_query(
				origin, end_pos, mask, _collect_self_exclude_rids(), false, true
			)
			var hit: Dictionary = space_state.intersect_ray(query)
			if not hit.is_empty():
				hit_point = sanitize_vec3(hit.get("position", end_pos) as Vector3)
				hit_dist = clampf(origin.distance_to(hit_point), 0.1, EYE_LASER_MAX_RANGE_M)
				var col: Variant = hit.get("collider", null)
				if col is Node3D:
					var col_node: Node3D = col as Node3D
					var is_static_cover: bool = (
						col_node is CollisionObject3D
						and ((col_node as CollisionObject3D).collision_layer & PhysicsLayersScript.WORLD_STATIC) != 0
						and not col_node.has_method(&"apply_damage")
					)
					if not is_static_cover:
						var target: Node3D = _resolve_damage_owner(col_node)
						if target != null and target != self:
							var faction_ok: bool = (not _is_player_or_occupied_vehicle(target)) if frenzied else (not target.is_in_group(&"enemies"))
							if faction_ok:
								var tid: int = target.get_instance_id()
								if not _laser_burn_cooldowns.has(tid):
									_laser_burn_cooldowns[tid] = EYE_LASER_TICK_INTERVAL_SEC
									_deal_damage_to_node(target, EYE_LASER_TICK_DAMAGE, hit_point, &"plasma")

	_update_eye_laser_beam(origin, hit_point, hit_dist, false)
	safe_look_at_horizontal(origin + Vector3(-sin(sweep_yaw), 0.0, -cos(sweep_yaw)) * 12.0, dt, 10.0)

	if _laser_sweep_elapsed >= _laser_sweep_duration:
		_hide_eye_laser_beam()
		_laser_cooldown = EYE_LASER_COOLDOWN_SEC / _get_cadence_mult()
		_explicit_attack_target = null
		attack_state = BossAttackState.IDLE_CHASE


func _tick_summon_call(dt: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
	if not _summon_triggered_in_state:
		_summon_triggered_in_state = true
		try_spawn_reinforcements(SUMMON_BATCH_SIZE)
		_summon_cooldown = SUMMON_COOLDOWN_SEC / _get_cadence_mult()
	_state_timer -= dt
	if _state_timer <= 0.0:
		_explicit_attack_target = null
		attack_state = BossAttackState.IDLE_CHASE


func _tick_recover_state(dt: float, on_finish: Callable) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
	velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
	_state_timer -= dt
	if _state_timer <= 0.0:
		on_finish.call()
		_explicit_attack_target = null
		attack_state = BossAttackState.IDLE_CHASE


func _hammer_cooldown_reset() -> void:
	_hammer_cooldown = HAMMER_COOLDOWN_SEC / _get_cadence_mult()


func _charge_cooldown_reset() -> void:
	_charge_cooldown = CHARGE_COOLDOWN_SEC / _get_cadence_mult()


# ==============================================================================
# Timers, Navigation, Math & Damage Helpers
# ==============================================================================

func _tick_boss_timers(dt: float) -> void:
	_anim_time += dt

	if emp_overload_timer > 0.0:
		emp_overload_timer = maxf(0.0, emp_overload_timer - dt)
	if emp_overload_cooldown_timer > 0.0:
		emp_overload_cooldown_timer = maxf(0.0, emp_overload_cooldown_timer - dt)

	if not is_emp_overloaded() and emp_overload_meter > 0.0:
		if _emp_meter_decay_delay_timer > 0.0:
			_emp_meter_decay_delay_timer = maxf(0.0, _emp_meter_decay_delay_timer - dt)
		else:
			emp_overload_meter = maxf(0.0, emp_overload_meter - EMP_METER_DECAY_RATE_PER_SEC * dt)

	if _hammer_cooldown > 0.0:
		_hammer_cooldown = maxf(0.0, _hammer_cooldown - dt)
	if _charge_cooldown > 0.0:
		_charge_cooldown = maxf(0.0, _charge_cooldown - dt)
	if _mortar_cooldown > 0.0:
		_mortar_cooldown = maxf(0.0, _mortar_cooldown - dt)
	if _laser_cooldown > 0.0:
		_laser_cooldown = maxf(0.0, _laser_cooldown - dt)
	if _summon_cooldown > 0.0:
		_summon_cooldown = maxf(0.0, _summon_cooldown - dt)


func _get_cadence_mult() -> float:
	if current_phase >= 3:
		return PHASE_3_CADENCE_MULT
	if current_phase == 2:
		return PHASE_2_CADENCE_MULT
	return PHASE_1_CADENCE_MULT


func _compute_chase_direction(target_pos: Vector3) -> Vector3:
	var my_pos: Vector3 = _safe_world_pos()
	var flat_my := Vector3(my_pos.x, 0.0, my_pos.z)
	var flat_target := Vector3(target_pos.x, 0.0, target_pos.z)

	# Strictly guard NavigationAgent3D on valid baked navmesh (0 B stderr in off-navmesh sandboxes).
	if _nav_agent != null and is_instance_valid(_nav_agent) and is_inside_tree():
		var nav_map: RID = _nav_agent.get_navigation_map()
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			_nav_agent.target_position = target_pos
			if not _nav_agent.is_navigation_finished():
				var next_pt: Vector3 = sanitize_vec3(_nav_agent.get_next_path_position())
				var nav_dir: Vector3 = safe_direction_to(flat_my, Vector3(next_pt.x, 0.0, next_pt.z))
				if nav_dir.length_squared() > 0.01:
					return nav_dir

	return safe_direction_to(flat_my, flat_target)


func _compute_flat_charge_dir(target: Node3D) -> Vector3:
	var my_pos: Vector3 = _safe_world_pos()
	if target != null and is_instance_valid(target):
		var tpos: Vector3 = sanitize_vec3(target.global_position)
		var dir: Vector3 = safe_direction_to(Vector3(my_pos.x, 0.0, my_pos.z), Vector3(tpos.x, 0.0, tpos.z))
		if dir.length_squared() > 0.01:
			return dir
	return _safe_horizontal_forward()


func _compute_mortar_aim_pos(target: Node3D) -> Vector3:
	if target != null and is_instance_valid(target):
		return sanitize_vec3(target.global_position)
	return _safe_world_pos() + _safe_horizontal_forward() * 16.0


func _init_eye_laser_aim(target: Node3D) -> void:
	var origin: Vector3 = _get_eye_laser_origin()
	var aim_pt: Vector3 = origin + _safe_horizontal_forward() * 14.0 + Vector3(0.0, -2.0, 0.0)
	if target != null and is_instance_valid(target):
		aim_pt = _resolve_target_aim_point(target)
	var diff: Vector3 = sanitize_vec3(aim_pt - origin)
	var horiz: float = Vector2(diff.x, diff.z).length()
	if horiz > 1e-4:
		_laser_center_yaw = atan2(-diff.x, -diff.z)
		_laser_pitch = clampf(atan2(diff.y, horiz), -0.65, 0.40)
	else:
		_laser_center_yaw = rotation.y if is_finite(rotation.y) else 0.0
		_laser_pitch = -0.15


func _resolve_target_aim_point(target: Node3D) -> Vector3:
	if target == null or not is_instance_valid(target):
		return _safe_world_pos() + _safe_horizontal_forward() * 12.0
	for child: Node in target.get_children():
		if child is CollisionShape3D and child.is_inside_tree():
			return sanitize_vec3((child as CollisionShape3D).global_position)
	var tpos: Vector3 = sanitize_vec3(target.global_position)
	if target is CharacterBody3D:
		return tpos + Vector3(0.0, 0.9, 0.0)
	return tpos


func _get_eye_laser_origin() -> Vector3:
	var muzzle: Node3D = get_socket(&"Socket_Muzzle")
	if muzzle != null and muzzle.is_inside_tree():
		return sanitize_vec3(muzzle.global_position)
	var eye_sock: Node3D = get_socket(&"Socket_Eye")
	if eye_sock != null and eye_sock.is_inside_tree():
		return sanitize_vec3(eye_sock.global_position)
	var base_pos: Vector3 = _safe_world_pos()
	return base_pos + (global_transform.basis * FALLBACK_SOCK_MUZZLE if is_inside_tree() else FALLBACK_SOCK_MUZZLE)


func _get_mortar_origin() -> Vector3:
	var hammer_sock: Node3D = get_socket(&"Socket_Hammer")
	if hammer_sock != null and hammer_sock.is_inside_tree():
		return sanitize_vec3(hammer_sock.global_position)
	var muzzle: Node3D = get_socket(&"Socket_Muzzle")
	if muzzle != null and muzzle.is_inside_tree():
		return sanitize_vec3(muzzle.global_position)
	return _safe_world_pos() + Vector3(0.0, 3.0, 0.0) + _safe_horizontal_forward() * 0.6


func _get_exhaust_origin() -> Vector3:
	var ex: Node3D = get_socket(&"Socket_Exhaust")
	if ex != null and ex.is_inside_tree():
		return sanitize_vec3(ex.global_position)
	var base_pos: Vector3 = _safe_world_pos()
	return base_pos + (global_transform.basis * FALLBACK_SOCK_EXHAUST if is_inside_tree() else FALLBACK_SOCK_EXHAUST)


func _safe_world_pos() -> Vector3:
	return sanitize_vec3(global_position if is_inside_tree() else position)


func _safe_horizontal_forward() -> Vector3:
	var raw_fwd: Vector3 = -global_transform.basis.z if is_inside_tree() else Vector3.FORWARD
	var flat := Vector3(raw_fwd.x, 0.0, raw_fwd.z)
	var len_sq: float = flat.length_squared()
	if not is_finite(len_sq) or len_sq <= 1e-6:
		return Vector3.FORWARD
	return flat / sqrt(len_sq)


func _collect_self_exclude_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if is_inside_tree():
		rids.append(get_rid())
	for area: Area3D in get_weakpoint_areas():
		if area != null and is_instance_valid(area) and area.is_inside_tree():
			rids.append(area.get_rid())
	return rids


func _resolve_damage_owner(node: Node3D) -> Node3D:
	if node == null or not is_instance_valid(node):
		return null
	if node.has_meta(&"damage_owner"):
		var raw_owner: Variant = node.get_meta(&"damage_owner")
		if is_instance_valid(raw_owner) and raw_owner is Node3D:
			return raw_owner as Node3D
	return node


func _is_player_or_occupied_vehicle(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var cursor: Node = target
	for _hop: int in range(7):
		if cursor == null or not is_instance_valid(cursor):
			break
		if cursor.is_in_group(&"player"):
			return true
		cursor = cursor.get_parent()
	if not is_inside_tree() or get_tree() == null:
		return false
	var occupied_ids: Dictionary = {}
	for raw_player: Node in get_tree().get_nodes_in_group(&"player"):
		if raw_player == null or not is_instance_valid(raw_player):
			continue
		if raw_player.has_method(&"is_in_vehicle") and bool(raw_player.call(&"is_in_vehicle")):
			if raw_player.has_method(&"get_active_vehicle"):
				var veh_v: Variant = raw_player.call(&"get_active_vehicle")
				if is_instance_valid(veh_v) and veh_v is Node:
					occupied_ids[(veh_v as Node).get_instance_id()] = true
	if occupied_ids.is_empty():
		return false
	cursor = target
	for _hop: int in range(7):
		if cursor == null or not is_instance_valid(cursor):
			return false
		if occupied_ids.has(cursor.get_instance_id()):
			return true
		cursor = cursor.get_parent()
	return false


func _deal_damage_to_node(
	target: Node,
	amount: float,
	hit_pos: Vector3,
	damage_type: StringName,
	impulse: Vector3 = Vector3.ZERO
) -> bool:
	if target == null or not is_instance_valid(target) or target == self:
		return false
	if not is_finite(amount) or amount <= 0.0:
		return false
	var safe_hit: Vector3 = sanitize_vec3(hit_pos)
	var applied: bool = false

	if target.has_method(&"apply_damage"):
		target.call(&"apply_damage", amount, safe_hit, self, damage_type, false)
		applied = true
	elif target.is_in_group(&"player"):
		var gs: Node = _game_state()
		if gs != null and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", amount, safe_hit, damage_type == &"emp")
			applied = true
	elif target.has_method(&"take_damage"):
		target.call(&"take_damage", amount)
		applied = true

	if impulse.is_finite() and impulse.length_squared() > 1e-4:
		if target is RigidBody3D:
			(target as RigidBody3D).apply_central_impulse(impulse)
		elif target is CharacterBody3D and target != self:
			var body: CharacterBody3D = target as CharacterBody3D
			body.velocity = sanitize_vec3(body.velocity + impulse * 0.5)

	return applied


# ==============================================================================
# Procedural Articulated Animation & Per-Instance Emissive Pulses
# ==============================================================================

func _tick_procedural_animation(dt: float) -> void:
	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	var is_moving: bool = horiz_speed > 0.35 and not is_dead and not is_brittle_frozen()

	if is_moving:
		var stride_rate: float = 4.6 if attack_state != BossAttackState.CHARGING else 9.5
		_walk_cycle += dt * stride_rate
		var step_interval: float = 0.55 if attack_state != BossAttackState.CHARGING else 0.28
		_footstep_timer -= dt
		if _footstep_timer <= 0.0:
			_footstep_timer = step_interval / _get_cadence_mult()
			_play_sfx_3d(&"sfx_pete_stomp", _safe_world_pos(), -6.0)
	else:
		_footstep_timer = minf(_footstep_timer, 0.15)

	var leg_amp: float = 0.42 if is_moving else 0.0
	var target_leg_l_x: float = _leg_left_base_rot.x + sin(_walk_cycle) * leg_amp
	var target_leg_r_x: float = _leg_right_base_rot.x - sin(_walk_cycle) * leg_amp
	if _leg_left != null and is_instance_valid(_leg_left):
		_leg_left.rotation.x = lerpf(_leg_left.rotation.x, target_leg_l_x, clampf(10.0 * dt, 0.0, 1.0))
	if _leg_right != null and is_instance_valid(_leg_right):
		_leg_right.rotation.x = lerpf(_leg_right.rotation.x, target_leg_r_x, clampf(10.0 * dt, 0.0, 1.0))

	# Arm_Right_Pivot polarity: +rotation.x raises Forge-Breaker overhead, -rotation.x slams down in front.
	var target_arm_r_x: float = _arm_right_base_rot.x + sin(_anim_time * 2.2) * 0.06
	var target_arm_l_x: float = _arm_left_base_rot.x - sin(_walk_cycle) * (leg_amp * 0.65)
	var target_head_x: float = _head_base_rot.x
	var arm_lerp: float = 10.0

	match attack_state:
		BossAttackState.HAMMER_WINDUP:
			target_arm_r_x = _arm_right_base_rot.x + 1.40
			target_arm_l_x = _arm_left_base_rot.x + 0.45
			arm_lerp = 12.0
		BossAttackState.HAMMER_SLAM:
			target_arm_r_x = _arm_right_base_rot.x - 0.72
			target_arm_l_x = _arm_left_base_rot.x - 0.35
			arm_lerp = 26.0
		BossAttackState.HAMMER_RECOVER:
			target_arm_r_x = _arm_right_base_rot.x - 0.35
			arm_lerp = 6.0
		BossAttackState.CHARGE_WINDUP:
			target_arm_r_x = _arm_right_base_rot.x + 0.55
			target_arm_l_x = _arm_left_base_rot.x + 0.50
			target_head_x = _head_base_rot.x - 0.18
			arm_lerp = 10.0
		BossAttackState.CHARGING:
			target_arm_r_x = _arm_right_base_rot.x + 0.30
			target_arm_l_x = _arm_left_base_rot.x + 0.65
			target_head_x = _head_base_rot.x - 0.22
			arm_lerp = 14.0
		BossAttackState.MORTAR_BARRAGE:
			target_arm_r_x = _arm_right_base_rot.x + 0.85
			arm_lerp = 12.0
		BossAttackState.STAGGERED, BossAttackState.EMP_OVERLOAD:
			target_arm_r_x = _arm_right_base_rot.x - 0.28
			target_arm_l_x = _arm_left_base_rot.x - 0.22
			target_head_x = _head_base_rot.x - 0.34
			arm_lerp = 8.0
		BossAttackState.DEAD:
			target_arm_r_x = _arm_right_base_rot.x - 0.45
			target_arm_l_x = _arm_left_base_rot.x - 0.40
			target_head_x = _head_base_rot.x - 0.45
			arm_lerp = 5.0
		_:
			pass

	if _arm_right_pivot != null and is_instance_valid(_arm_right_pivot):
		_arm_right_pivot.rotation.x = lerpf(_arm_right_pivot.rotation.x, target_arm_r_x, clampf(arm_lerp * dt, 0.0, 1.0))
	if _arm_left_pivot != null and is_instance_valid(_arm_left_pivot):
		_arm_left_pivot.rotation.x = lerpf(_arm_left_pivot.rotation.x, target_arm_l_x, clampf(10.0 * dt, 0.0, 1.0))
	if _head_mesh != null and is_instance_valid(_head_mesh):
		_head_mesh.rotation.x = lerpf(_head_mesh.rotation.x, target_head_x, clampf(8.0 * dt, 0.0, 1.0))


func _update_visual_emissives(_dt: float) -> void:
	if _emissive_entries.is_empty():
		return

	var pulse_slow: float = 0.5 + 0.5 * sin(_anim_time * 3.5)
	var pulse_fast: float = 0.5 + 0.5 * sin(_anim_time * 12.0)
	var frozen_now: bool = is_brittle_frozen()
	var emp_now: bool = is_emp_overloaded()
	var overdrive_now: bool = is_overdrive_active()

	for entry: Dictionary in _emissive_entries:
		var mat: StandardMaterial3D = entry["material"] as StandardMaterial3D
		if mat == null:
			continue
		var base_color: Color = entry["base_color"] as Color
		var base_energy: float = float(entry["base_energy"])
		var role: StringName = entry["role"] as StringName

		if is_dead:
			mat.emission = base_color * 0.15
			mat.emission_energy_multiplier = 0.25
		elif frozen_now:
			mat.emission = Color(0.35, 0.88, 1.0, 1.0)
			mat.emission_energy_multiplier = 4.2 + pulse_slow * 1.4
		elif emp_now:
			mat.emission = Color(0.18, 0.90, 1.0, 1.0)
			mat.emission_energy_multiplier = 3.5 + pulse_fast * 4.5
		elif overdrive_now and (role == &"reactor" or role == &"stacks" or role == &"hammer" or role == &"generic"):
			mat.emission = Color(1.0, 0.14, 0.04, 1.0)
			mat.emission_energy_multiplier = 6.5 + pulse_fast * 4.5
		else:
			var phase_boost: float = 1.2 if current_phase == 2 else 1.0
			mat.emission = base_color
			mat.emission_energy_multiplier = base_energy * phase_boost * (0.88 + pulse_slow * 0.28)


# ==============================================================================
# Pooled Boss VFX Under BossVFXRoot (Zero Orphans Guaranteed)
# ==============================================================================

func _setup_vfx_pool() -> void:
	if _vfx_root != null and is_instance_valid(_vfx_root):
		return

	_vfx_root = Node3D.new()
	_vfx_root.name = "BossVFXRoot"
	add_child(_vfx_root)

	# 1. Pooled Eye Laser Beam (CylinderMesh length 1.0 along local Y)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 1.0
	cyl.radial_segments = 12
	_laser_beam_mat = StandardMaterial3D.new()
	_laser_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_laser_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_laser_beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_laser_beam_mat.albedo_color = Color(1.0, 0.74, 0.14, 0.88)
	_laser_beam_mat.emission_enabled = true
	_laser_beam_mat.emission = Color(1.0, 0.65, 0.10, 1.0)
	_laser_beam_mat.emission_energy_multiplier = 8.0

	_laser_beam_mesh = MeshInstance3D.new()
	_laser_beam_mesh.name = "EyeLaserBeam"
	_laser_beam_mesh.mesh = cyl
	_laser_beam_mesh.material_override = _laser_beam_mat
	_laser_beam_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser_beam_mesh.top_level = true
	_laser_beam_mesh.visible = false
	_vfx_root.add_child(_laser_beam_mesh)

	# 2. Pooled Hammer Shockwave Rings (TorusMesh)
	_shockwave_pool.clear()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 24
	torus.ring_segments = 10
	for i: int in range(SHOCKWAVE_POOL_SIZE):
		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		ring_mat.albedo_color = Color(1.0, 0.68, 0.14, 0.85)

		var ring_node := MeshInstance3D.new()
		ring_node.name = "ShockwaveRing_%d" % i
		ring_node.mesh = torus
		ring_node.material_override = ring_mat
		ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_node.top_level = true
		ring_node.visible = false
		_vfx_root.add_child(ring_node)

		_shockwave_pool.append({
			"node": ring_node,
			"mat": ring_mat,
			"active": false,
			"age": 0.0,
			"duration": 0.55,
			"start_r": 0.65,
			"end_r": 7.5,
			"pos": Vector3.ZERO,
			"color": Color(1.0, 0.68, 0.14, 1.0),
		})

	# 3. Pooled Impact / Shatter / EMP Burst Spheres
	_burst_pool.clear()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 12
	sphere.rings = 8
	for i: int in range(BURST_POOL_SIZE):
		var b_mat := StandardMaterial3D.new()
		b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		b_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		b_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		b_mat.albedo_color = Color(1.0, 0.4, 0.1, 0.75)

		var b_node := MeshInstance3D.new()
		b_node.name = "BurstSphere_%d" % i
		b_node.mesh = sphere
		b_node.material_override = b_mat
		b_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b_node.top_level = true
		b_node.visible = false
		_vfx_root.add_child(b_node)

		_burst_pool.append({
			"node": b_node,
			"mat": b_mat,
			"active": false,
			"age": 0.0,
			"duration": 0.45,
			"start_r": 0.5,
			"end_r": 3.5,
			"pos": Vector3.ZERO,
			"color": Color(1.0, 0.4, 0.1, 1.0),
		})

	# 4. Pooled Phase 3 Thermal Overdrive Steam Puffs
	_steam_pool.clear()
	var puff_mesh := SphereMesh.new()
	puff_mesh.radius = 0.26
	puff_mesh.height = 0.52
	puff_mesh.radial_segments = 10
	puff_mesh.rings = 6
	for i: int in range(STEAM_POOL_SIZE):
		var s_mat := StandardMaterial3D.new()
		s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		s_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		s_mat.albedo_color = Color(1.0, 0.30, 0.10, 0.45)

		var s_node := MeshInstance3D.new()
		s_node.name = "OverdriveSteam_%d" % i
		s_node.mesh = puff_mesh
		s_node.material_override = s_mat
		s_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s_node.top_level = true
		s_node.visible = false
		_vfx_root.add_child(s_node)

		_steam_pool.append({
			"node": s_node,
			"mat": s_mat,
			"active": false,
			"age": 0.0,
			"duration": 0.70,
			"pos": Vector3.ZERO,
			"vel": Vector3(0.0, 3.2, 0.0),
		})


func _spawn_shockwave_vfx(world_pos: Vector3, color: Color, start_r: float, end_r: float, duration: float) -> void:
	if _shockwave_pool.is_empty():
		return
	var slot: Dictionary = _pick_vfx_slot(_shockwave_pool)
	slot["active"] = true
	slot["age"] = 0.0
	slot["duration"] = maxf(0.1, duration)
	slot["start_r"] = maxf(0.1, start_r)
	slot["end_r"] = maxf(start_r + 0.2, end_r)
	slot["pos"] = sanitize_vec3(world_pos)
	slot["color"] = color
	var node: MeshInstance3D = slot["node"] as MeshInstance3D
	var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(start_r, 0.35, start_r)), slot["pos"] as Vector3)
		node.visible = true


func _spawn_burst_vfx(
	world_pos: Vector3,
	color: Color,
	start_r: float,
	end_r: float,
	duration: float,
	energy: float = 7.0
) -> void:
	if _burst_pool.is_empty():
		return
	var slot: Dictionary = _pick_vfx_slot(_burst_pool)
	slot["active"] = true
	slot["age"] = 0.0
	slot["duration"] = maxf(0.1, duration)
	slot["start_r"] = maxf(0.1, start_r)
	slot["end_r"] = maxf(start_r + 0.1, end_r)
	slot["pos"] = sanitize_vec3(world_pos)
	slot["color"] = color
	var node: MeshInstance3D = slot["node"] as MeshInstance3D
	var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
	if mat != null:
		mat.albedo_color = Color(color.r, color.g, color.b, 0.78)
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = energy
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * start_r), slot["pos"] as Vector3)
		node.visible = true


func _spawn_overdrive_steam_puff() -> void:
	if _steam_pool.is_empty():
		return
	var slot: Dictionary = _pick_vfx_slot(_steam_pool)
	var base_origin: Vector3 = _get_exhaust_origin()
	var jitter_x: float = sin(_anim_time * 17.3) * 0.38
	var jitter_z: float = cos(_anim_time * 13.7) * 0.22
	slot["active"] = true
	slot["age"] = 0.0
	slot["duration"] = 0.65
	slot["pos"] = base_origin + Vector3(jitter_x, 0.0, jitter_z)
	slot["vel"] = Vector3(jitter_x * 1.4, 3.6, jitter_z * 1.4)
	var node: MeshInstance3D = slot["node"] as MeshInstance3D
	if node != null and is_instance_valid(node) and node.is_inside_tree():
		node.global_transform = Transform3D(Basis.IDENTITY, slot["pos"] as Vector3)
		node.visible = true


func _pick_vfx_slot(pool: Array[Dictionary]) -> Dictionary:
	var oldest: Dictionary = pool[0]
	var oldest_age: float = -1.0
	for slot: Dictionary in pool:
		if not bool(slot["active"]):
			return slot
		var age: float = float(slot["age"])
		if age > oldest_age:
			oldest_age = age
			oldest = slot
	return oldest


func _update_eye_laser_telegraph() -> void:
	var origin: Vector3 = _get_eye_laser_origin()
	var start_yaw: float = _laser_center_yaw - EYE_LASER_HALF_ARC_RAD * _laser_sweep_dir
	var cos_p: float = cos(_laser_pitch)
	var dir: Vector3 = Vector3(-sin(start_yaw) * cos_p, sin(_laser_pitch), -cos(start_yaw) * cos_p).normalized()
	var dist: float = 18.0
	_update_eye_laser_beam(origin, origin + dir * dist, dist, true)


func _update_eye_laser_beam(origin: Vector3, end_pos: Vector3, beam_length: float, is_telegraph: bool) -> void:
	if _laser_beam_mesh == null or not is_instance_valid(_laser_beam_mesh) or not _laser_beam_mesh.is_inside_tree():
		return
	var safe_len: float = clampf(beam_length, 0.1, EYE_LASER_MAX_RANGE_M)
	var dir: Vector3 = safe_direction_to(origin, end_pos)
	if dir.length_squared() < 0.01:
		dir = _safe_horizontal_forward()
	var mid: Vector3 = origin + dir * (safe_len * 0.5)
	var frame: Basis = MathGeoScript.compute_up_stabilized_frame(dir)
	# CylinderMesh local Y aligns along beam direction (-frame.z).
	var beam_basis := Basis(frame.x, -frame.z, frame.y).orthonormalized()
	var radius: float = 0.045 if is_telegraph else (0.14 if current_phase >= 3 else 0.11)
	_laser_beam_mesh.global_transform = Transform3D(beam_basis.scaled(Vector3(radius, safe_len, radius)), mid)
	if _laser_beam_mat != null:
		if is_telegraph:
			_laser_beam_mat.albedo_color = Color(1.0, 0.80, 0.25, 0.35)
			_laser_beam_mat.emission = Color(1.0, 0.72, 0.15, 1.0)
			_laser_beam_mat.emission_energy_multiplier = 3.5
		elif current_phase >= 3:
			_laser_beam_mat.albedo_color = Color(1.0, 0.22, 0.06, 0.92)
			_laser_beam_mat.emission = Color(1.0, 0.18, 0.04, 1.0)
			_laser_beam_mat.emission_energy_multiplier = 10.0
		else:
			_laser_beam_mat.albedo_color = Color(1.0, 0.74, 0.14, 0.88)
			_laser_beam_mat.emission = Color(1.0, 0.65, 0.10, 1.0)
			_laser_beam_mat.emission_energy_multiplier = 8.0
	_laser_beam_mesh.visible = true


func _hide_eye_laser_beam() -> void:
	if _laser_beam_mesh != null and is_instance_valid(_laser_beam_mesh):
		_laser_beam_mesh.visible = false


func _tick_vfx_pools(dt: float) -> void:
	for slot: Dictionary in _shockwave_pool:
		if not bool(slot["active"]):
			continue
		var age: float = float(slot["age"]) + dt
		var dur: float = float(slot["duration"])
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		if age >= dur:
			slot["active"] = false
			if node != null and is_instance_valid(node):
				node.visible = false
			continue
		slot["age"] = age
		var u: float = clampf(age / dur, 0.0, 1.0)
		var r: float = lerpf(float(slot["start_r"]), float(slot["end_r"]), 1.0 - pow(1.0 - u, 2.0))
		var col: Color = slot["color"] as Color
		if mat != null:
			mat.albedo_color = Color(col.r, col.g, col.b, (1.0 - u) * 0.85)
		if node != null and is_instance_valid(node) and node.is_inside_tree():
			node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3(r, 0.35, r)), slot["pos"] as Vector3)

	for slot: Dictionary in _burst_pool:
		if not bool(slot["active"]):
			continue
		var age: float = float(slot["age"]) + dt
		var dur: float = float(slot["duration"])
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		if age >= dur:
			slot["active"] = false
			if node != null and is_instance_valid(node):
				node.visible = false
			continue
		slot["age"] = age
		var u: float = clampf(age / dur, 0.0, 1.0)
		var r: float = lerpf(float(slot["start_r"]), float(slot["end_r"]), u)
		var col: Color = slot["color"] as Color
		if mat != null:
			mat.albedo_color = Color(col.r, col.g, col.b, (1.0 - u) * 0.78)
		if node != null and is_instance_valid(node) and node.is_inside_tree():
			node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r), slot["pos"] as Vector3)

	if is_overdrive_active() and is_inside_tree():
		_steam_emit_timer -= dt
		if _steam_emit_timer <= 0.0:
			_steam_emit_timer = 0.14
			_spawn_overdrive_steam_puff()

	for slot: Dictionary in _steam_pool:
		if not bool(slot["active"]):
			continue
		var age: float = float(slot["age"]) + dt
		var dur: float = float(slot["duration"])
		var node: MeshInstance3D = slot["node"] as MeshInstance3D
		var mat: StandardMaterial3D = slot["mat"] as StandardMaterial3D
		if age >= dur:
			slot["active"] = false
			if node != null and is_instance_valid(node):
				node.visible = false
			continue
		slot["age"] = age
		var pos: Vector3 = (slot["pos"] as Vector3) + (slot["vel"] as Vector3) * dt
		slot["pos"] = pos
		var u: float = clampf(age / dur, 0.0, 1.0)
		var scl: float = lerpf(0.75, 2.4, u)
		if mat != null:
			mat.albedo_color = Color(1.0, 0.28, 0.08, (1.0 - u) * 0.50)
		if node != null and is_instance_valid(node) and node.is_inside_tree():
			node.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scl), pos)
