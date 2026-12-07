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

# ==============================================================================
# BOILER DOWN network layer (see entities/enemies/ENEMY_NET_CONTRACT.md)
# Host (multiplayer.is_server(), incl. OfflineMultiplayerPeer) runs AI/physics/damage.
# Clients only interpolate net_pos/net_yaw and play visuals/FX from synced state + _rpc_fx.
# ==============================================================================
const EnemyProjectilesScript = preload("res://entities/enemies/EnemyProjectiles.gd")
enum AIState { IDLE = 0, PATROL = 1, CHASE = 2, ATTACK = 3, TELEGRAPH = 4, STUNNED = 5, SPECIAL = 6, FLEE = 7, DEAD = 8 }
const NET_SYNC_INTERVAL_SEC: float = 0.05
const NET_INTERP_DELAY_SEC: float = 0.1
const NET_FX_MIN_AGE_SEC: float = 0.2
const TAUNT_GLOBAL_GAP_SEC: float = 3.0
const FLAG_EMP: int = 1
const FLAG_FROZEN: int = 2
const FLAG_STAGGER: int = 4
const FLAG_BLIND: int = 8
const FLAG_FRENZY: int = 16

## Synced (MultiplayerSynchronizer "NetSync"): net_pos, net_yaw, hp, shield, ai_state (+ max_hp,
## max_shield, net_phase, net_flags, net_aux on change).
var net_pos: Vector3 = Vector3.ZERO
var net_yaw: float = 0.0
var ai_state: int = AIState.IDLE
var net_phase: int = 1
var net_flags: int = 0
## Free-form synced int for subclasses (e.g. hatch open, shield up, weapon heat bucket).
var net_aux: int = 0
## Spawn registry id (set by EnemyRegistry.build_from_spawn_data); 0 if placed manually.
var net_id: int = 0
## Taunt pool id for AudioDirector.bark ("robot_delivery", ...). Empty = generic only.
var taunt_pool: StringName = &""
var taunt_cooldown_sec: float = 16.0

var _net_sync: MultiplayerSynchronizer = null
var _net_buf: Array = []  # [[time_sec, pos, yaw], ...]
var _net_age: float = 0.0
var _net_last_hp_sum: float = -1.0
var _net_client_dead_presented: bool = false
var _ai_state_set_time: float = -100.0
var _ai_state_hold_until: float = -1.0
var _taunt_next_time: float = 0.0
var _had_target_last_tick: bool = false
static var _taunt_global_next_time: float = 0.0
static var _damage_sig_cache: Dictionary = {}

## PvE status layer (weapons_to_enemies_status_api / match_to_enemies_spawn_api). Host-side.
## &"robot" (default) or &"player" (hacked Turnstile Sentry etc.). Player-faction robots target "enemies".
var faction: StringName = &"robot"
var enemy_display_name: String = ""
## Registry id ("delivery_bot", "hydra_pump"...) from Net spawn data t; falls back to enemy_type.
var registry_id: StringName = &""
var _faction_timer: float = 0.0
var _slow_mult: float = 1.0
var _slow_timer: float = 0.0
var _knock_vel: Vector3 = Vector3.ZERO
var _taunt_target: Node3D = null
var _taunt_timer: float = 0.0
var _detour_timer: float = 0.0
var _detour_dir: Vector3 = Vector3.ZERO
var _burn_dps: float = 0.0
var _burn_timer: float = 0.0
var _burn_source: Node = null
var _reveal_timer: float = 0.0
## Objective point to walk toward before engaging (WaveDirector opts.wd_target_pos / alert_to()).
var wd_target_pos: Vector3 = Vector3.INF
var _spawn_hp_mult: float = 1.0

# --- AI polish + CPU budget (Enemies AI/FX worker, 2026-12-07). Every name is _eb_/eb_/EB_-prefixed so no
# subclass member can clash (a subclass redeclaring a base member does not parse). ---
## Host CPU LOD by distance to the nearest player: full rate < EB_LOD_NEAR_M, AI think at 10 Hz < EB_LOD_FAR_M,
## 2 Hz think + 10 Hz movement beyond, asleep (no move_and_slide) when far and idle. Bosses always full rate.
var eb_ai_lod_enabled: bool = true
## Boids separation radius (m) / weight; < 0 = auto by registry id (see EB_SEP_RADII / EB_SEP_WEIGHTS).
var eb_sep_radius: float = -1.0
var eb_sep_weight: float = -1.0
## Generic blocked/stuck re-path for ground chasers (see _repath_toward). Subclasses may turn it off.
var eb_auto_repath: bool = true
var _eb_sep_vel: Vector3 = Vector3.ZERO
var _eb_sep_push: Vector3 = Vector3.ZERO
var _eb_sep_cd: float = -1.0
var _eb_lod_tier: int = 0
var _eb_lod_cd: float = -1.0
var _eb_lod_accum: float = 0.0
var _eb_move_accum: float = 0.0
## Coarse host tick (CPU LOD): mid units run the whole host step at 30 Hz, far units at 10 Hz.
var _eb_coarse_accum: float = 0.0
var _eb_vis_accum: float = 0.0
var _eb_asleep: bool = false
var _eb_los_cache: Dictionary = {}
var _eb_ray_q: PhysicsRayQueryParameters3D = null
var _eb_ray_excl: Array[RID] = []
var _eb_body_r: float = -1.0
var _eb_rp_frame: int = -10
var _eb_rp_last_ms: int = -100000
var _eb_rp_check_cd: float = 0.0
var _eb_rp_path: PackedVector3Array = PackedVector3Array()
var _eb_rp_idx: int = 0
var _eb_rp_wp_t: float = 0.0
var _eb_rp_side: float = 0.0
var _eb_rp_side_ms: int = -100000
var _eb_rp_sample_t: float = 0.0
var _eb_rp_sample_pos: Vector3 = Vector3.INF
var _eb_rp_stuck: bool = false
var _eb_rp_target: Vector3 = Vector3.INF
var _eb_sweep_shape: SphereShape3D = null
var _eb_sweep_q: PhysicsShapeQueryParameters3D = null
var _eb_dmg_level: int = 0
var _eb_dmg_rig_lvl: int = 0   # kit rig level (kit thresholds, so it agrees with robots that drive their own rig)
var _eb_dmg_cd: float = 0.0
var _eb_dmg_rigs: Array[Node3D] = []
var _eb_dmg_sparks: Node3D = null
var _eb_dmg_smoke: Node3D = null
var _eb_dmg_spark_cd: float = 0.0
var _eb_dmg_eyes: Array[Node3D] = []
var _eb_dmg_eyes_scanned: bool = false
var _eb_dmg_flicker_cd: float = 0.0
var _eb_dmg_flicker_t: float = 0.0
var _eb_dmg_jitter: Vector3 = Vector3.ZERO
var _eb_dmg_jitter_rot: float = 0.0
var _eb_dmg_jitter_t: float = 0.0
var _eb_vis_h: float = -1.0
static var _eb_kit_script: Script = null
static var _eb_kit_tried: bool = false
static var _eb_kit_has_ratio: bool = false
static var _eb_fc_key: int = -1
static var _eb_fc_players: Array[Node3D] = []
static var _eb_fc_player_group: StringName = &"player"
static var _eb_fc_robot_cands: Array[Node] = []
static var _eb_fc_enemies: Array[Node] = []
static var _eb_sep_grid: Dictionary = {}
static var _eb_sep_grid_frame: int = -100
## Bench/profiling: when true, base _physics_process accumulates usec per registry id into eb_prof.
static var eb_prof_on: bool = false
static var eb_prof: Dictionary = {}


## Host: scale max hp/shield (keeps current ratio). Used for per-player-count scaling.
func apply_hp_multiplier(mult: float) -> void:
	if not is_finite(mult) or mult <= 0.0:
		return
	var hr: float = get_hp_ratio()
	var sr: float = get_shield_ratio()
	max_hp *= mult
	max_shield *= mult
	hp = max_hp * hr
	shield = max_shield * sr
	if is_boss:
		emit_boss_health(net_phase)


func _init() -> void:
	_build_net_sync()


## Subclasses that define their own _init() do not run ours, so also build on POSTINITIALIZE
## (GDScript dispatches _notification through the whole script inheritance chain).
func _notification(what: int) -> void:
	if what == NOTIFICATION_POSTINITIALIZE:
		_build_net_sync()


func _build_net_sync() -> void:
	if _net_sync != null:
		return
	var cfg := SceneReplicationConfig.new()
	var always_props: Array[String] = [".:net_pos", ".:net_yaw"]
	var change_props: Array[String] = [
		".:hp", ".:shield", ".:ai_state", ".:max_hp", ".:max_shield", ".:net_phase", ".:net_flags", ".:net_aux"
	]
	for p: String in always_props:
		var np := NodePath(p)
		cfg.add_property(np)
		cfg.property_set_spawn(np, true)
		cfg.property_set_replication_mode(np, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	for p2: String in change_props:
		var np2 := NodePath(p2)
		cfg.add_property(np2)
		cfg.property_set_spawn(np2, true)
		cfg.property_set_replication_mode(np2, SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	_net_sync = MultiplayerSynchronizer.new()
	_net_sync.name = "NetSync"
	_net_sync.replication_config = cfg
	_net_sync.replication_interval = NET_SYNC_INTERVAL_SEC
	_net_sync.delta_interval = NET_SYNC_INTERVAL_SEC
	_net_sync.root_path = NodePath("..")
	add_child(_net_sync)
	_net_sync.synchronized.connect(_on_net_synchronized)


static func clear_hit_flash_cache() -> void:
	# Hit-flash materials are strictly node-local and released in _exit_tree() (0 static RID leaks).
	pass


func _ready() -> void:
	# Subclass _init() overrides skip ours (and POSTINITIALIZE only reaches the leaf script), so build here too.
	_build_net_sync()
	PhysicsLayersScript.configure_enemy(self)
	if not has_meta(&"eb_prewarm"):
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

	net_pos = global_position if is_inside_tree() else position
	net_yaw = rotation.y
	_net_last_hp_sum = hp + shield
	if is_boss:
		# Host only: Match._on_enc_spawned mirrors boss_spawned to clients (avoid double banners).
		var bus_b: Node = _event_bus() if is_net_authority() else null
		if bus_b != null and bus_b.has_signal(&"boss_spawned"):
			var bname: String = boss_display_name if not boss_display_name.is_empty() else String(enemy_type)
			bus_b.emit_signal(&"boss_spawned", get_registry_id(), bname)
		emit_boss_health(net_phase)
	if not is_net_authority():
		# Clients never simulate physics for enemies; position comes from net_pos.
		_jolt_spawn_pending = false
		var rid_c: RID = get_rid()
		if rid_c.is_valid():
			PhysicsServer3D.body_set_mode(rid_c, PhysicsServer3D.BODY_MODE_KINEMATIC)
			PhysicsServer3D.body_set_collision_layer(rid_c, collision_layer)
			PhysicsServer3D.body_set_collision_mask(rid_c, 0)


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
	if not is_net_authority():
		_net_client_tick(delta)
		return
	# CPU LOD: units beyond EB_LOD_NEAR_M skip whole host steps (timers / gravity / moves get the summed dt).
	if _eb_lod_tier > 0 and not is_dead and eb_ai_lod_enabled and not is_boss and is_finite(delta):
		_eb_coarse_accum += delta
		var step_iv: float = EB_LOD_MID_TICK_SEC if _eb_lod_tier == 1 else EB_LOD_FAR_MOVE_SEC
		if _eb_coarse_accum + 1e-5 < step_iv and _knock_vel.length_squared() < 0.0001:
			return
		delta = _eb_coarse_accum
		_eb_coarse_accum = 0.0
	else:
		_eb_coarse_accum = 0.0
	if eb_prof_on:
		var t0_us: int = Time.get_ticks_usec()
		_eb_host_physics(delta)
		var pk: StringName = get_registry_id()
		eb_prof[pk] = int(eb_prof.get(pk, 0)) + (Time.get_ticks_usec() - t0_us)
		return
	_eb_host_physics(delta)


## Bench only (eb_prof_on): add usec since t0 to bucket "<registry id>:<tag>".
func _eb_prof_add(tag: StringName, t0_us: int) -> void:
	var pk: String = String(get_registry_id()) + ":" + String(tag)
	eb_prof[pk] = int(eb_prof.get(pk, 0)) + (Time.get_ticks_usec() - t0_us)

func _eb_host_physics(delta: float) -> void:
	_net_age += delta if is_finite(delta) else 0.0
	if absf(_spawn_hp_mult - 1.0) > 0.001:
		apply_hp_multiplier(_spawn_hp_mult)
		_spawn_hp_mult = 1.0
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
	if is_inside_tree() and global_position.y < KILL_PLANE_Y:
		_fell_out_of_world()
		return

	if is_dead:
		_eb_dmg_reset()
		_step_death_vfx(dt)
		_dead_physics_tick(dt)
		_net_publish_state()
		if _death_despawn_timer > 0.0:
			_death_despawn_timer -= dt
			if _death_despawn_timer <= 0.0:
				queue_free()
		return

	var prof_st: int = Time.get_ticks_usec() if eb_prof_on else 0
	_tick_status_timers(dt)
	_tick_pve_status(dt)
	if eb_prof_on:
		_eb_prof_add(&"st", prof_st)
	if is_dead:
		_net_publish_state()
		return

	var prof_lod: int = Time.get_ticks_usec() if eb_prof_on else 0
	# CPU LOD (map_to_all_cpu_budget): think / move rates by distance to the nearest player.
	var think: bool = true
	var think_dt: float = dt
	var move_now: bool = true
	var move_k: float = 1.0
	if eb_ai_lod_enabled and not is_boss:
		_eb_update_lod(dt)
	else:
		_eb_lod_tier = 0
	if _eb_lod_tier > 0:
		# move_and_slide integrates over one physics delta; scale velocity for coarse (summed) steps.
		var pdt: float = maxf(get_physics_process_delta_time(), 1e-4)
		move_k = clampf(dt / pdt, 1.0, 30.0)
		_eb_lod_accum += dt
		var think_iv: float = EB_LOD_MID_THINK_SEC if _eb_lod_tier == 1 else EB_LOD_FAR_THINK_SEC
		if _eb_lod_accum + 1e-5 < think_iv:
			think = false
		else:
			think_dt = minf(_eb_lod_accum, EB_LOD_FAR_THINK_SEC)
			_eb_lod_accum = 0.0
		if _eb_lod_tier >= 2:
			_eb_move_accum += dt
			if _eb_asleep:
				move_now = false
				_eb_move_accum = 0.0
			elif _eb_move_accum + 1e-5 < EB_LOD_FAR_MOVE_SEC:
				move_now = false
			else:
				move_k = clampf(_eb_move_accum / pdt, 1.0, 30.0)
				_eb_move_accum = 0.0
	else:
		_eb_move_accum = 0.0
		# Near tier: physics runs at 120 Hz; the AI think step runs at <= 60 Hz (moves stay per tick).
		if eb_ai_lod_enabled and not is_boss and Engine.physics_ticks_per_second >= 100:
			_eb_lod_accum += dt
			if _eb_lod_accum + 1e-5 < EB_LOD_NEAR_THINK_SEC:
				think = false
			else:
				think_dt = minf(_eb_lod_accum, 0.1)
				_eb_lod_accum = 0.0
		else:
			_eb_lod_accum = 0.0

	var safe_gravity: float = maxf(0.0, gravity_mps2) if is_finite(gravity_mps2) else 22.0
	if use_gravity and not is_on_floor():
		if _ground_missing_below(dt):
			# Terrain chunk not streamed in yet: hover instead of falling through the world.
			velocity.y = 0.0
		else:
			velocity.y = maxf(velocity.y - safe_gravity * dt, -40.0)
	if use_gravity:
		_eb_unsink_tick(dt)

	if eb_prof_on:
		_eb_prof_add(&"lodgrav", prof_lod)
	var ai_active: bool = false
	var frozen_scale: float = brittle_frozen_speed_scale if is_finite(brittle_frozen_speed_scale) else 0.0
	var frozen_locked: bool = is_brittle_frozen() and frozen_scale <= 0.0 and not is_boss
	if is_emp_stunned() or frozen_locked or is_staggered():
		if is_emp_stunned() or not is_instance_valid(_current_target):
			_has_target_los = false
		else:
			_has_target_los = has_static_los_to_target(_current_target)
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * dt)
		if not use_gravity:
			velocity.y = move_toward(velocity.y, 0.0, 18.0 * dt)
	elif is_detoured():
		# "Detour": confused wander, no attacks.
		var wspd: float = get_effective_move_speed() * 0.5
		velocity.x = move_toward(velocity.x, _detour_dir.x * wspd, 20.0 * dt)
		velocity.z = move_toward(velocity.z, _detour_dir.z * wspd, 20.0 * dt)
		rotation.y += dt * 6.0
	elif think:
		ai_active = true
		var pre_ai_vel_x: float = velocity.x
		var pre_ai_vel_z: float = velocity.z
		# Throttled scan (AI review P1: group scans + LOS rays every frame for every enemy). Between scans keep
		# the cached target while it stays valid; a lost / downed target forces an immediate rescan.
		# Phase-staggered by instance id so scans of a wave spread over frames.
		_acquire_cd -= think_dt
		var target: Node3D = null
		if _acquire_cd <= 0.0 or not _cached_target_valid():
			var acq_iv: float = ACQUIRE_INTERVAL_SEC * (1.0 if _eb_lod_tier == 0 else 2.5)
			_acquire_cd = acq_iv * (0.75 + 0.5 * float(get_instance_id() % 17) / 17.0)
			var prof_a0: int = Time.get_ticks_usec() if eb_prof_on else 0
			target = acquire_target()
			if eb_prof_on:
				_eb_prof_add(&"acq", prof_a0)
		else:
			target = _current_target
		if target != null and not _had_target_last_tick:
			try_taunt(&"spot", 0.35)
		_had_target_last_tick = target != null
		var prof_t0: int = Time.get_ticks_usec() if eb_prof_on else 0
		_ai_tick(think_dt, target)
		if eb_prof_on:
			_eb_prof_add(&"ai", prof_t0)
		if target == null and wd_target_pos.is_finite() and _tick_objective_walk(think_dt):
			pass
		elif target == null and _should_run_ground_patrol():
			velocity.x = pre_ai_vel_x
			velocity.z = pre_ai_vel_z
			_tick_ground_patrol(think_dt)
		elif target != null:
			_eb_generic_repath(think_dt, target)
		if _eb_lod_tier >= 2:
			_eb_asleep = (
				target == null
				and not wd_target_pos.is_finite()
				and not _should_run_ground_patrol()
				and (not use_gravity or is_on_floor())
				and velocity.x * velocity.x + velocity.z * velocity.z < 0.01
				and (use_gravity or absf(velocity.y) < 0.1)
				and _knock_vel.length_squared() < 0.0001
			)
		else:
			_eb_asleep = false
	else:
		# LOD tick without a think step: keep the last AI velocity (smooth motion between 10 Hz thinks).
		ai_active = true

	# Boids separation (cached spatial hash, 10 Hz query): only while the AI drives movement at near/mid LOD.
	if ai_active and _eb_lod_tier <= 1:
		var prof_sep: int = Time.get_ticks_usec() if eb_prof_on else 0
		_eb_tick_separation(dt)
		if eb_prof_on:
			_eb_prof_add(&"sep", prof_sep)
	elif _eb_sep_vel.length_squared() > 0.0:
		_eb_sep_vel = _eb_sep_vel.move_toward(Vector3.ZERO, 20.0 * dt)
	var sep_on: bool = _eb_sep_vel.length_squared() > 0.0001
	if sep_on:
		velocity += _eb_sep_vel
	if _knock_vel.length_squared() > 0.0001:
		velocity += _knock_vel
		move_now = true
		_eb_asleep = false
	velocity = sanitize_vec3(velocity)
	var max_v_sq: float = MAX_VELOCITY_MPS * MAX_VELOCITY_MPS
	if velocity.length_squared() > max_v_sq:
		velocity = velocity.normalized() * MAX_VELOCITY_MPS

	if is_inside_tree() and move_now:
		var prof_m0: int = Time.get_ticks_usec() if eb_prof_on else 0
		if move_k > 1.0:
			velocity *= move_k
			move_and_slide()
			velocity /= move_k
		else:
			move_and_slide()
		if eb_prof_on:
			_eb_prof_add(&"move", prof_m0)
		if _knock_vel.length_squared() > 0.0001:
			velocity -= _knock_vel
		if sep_on:
			velocity -= _eb_sep_vel
		velocity = sanitize_vec3(velocity)
		if not global_position.is_finite():
			global_position = _last_safe_position
		else:
			_last_safe_position = global_position
	elif sep_on:
		velocity -= _eb_sep_vel
	var prof_dfxpub: int = Time.get_ticks_usec() if eb_prof_on else 0
	_eb_tick_damage_fx(dt)
	_net_publish_state()
	if eb_prof_on:
		_eb_prof_add(&"dfxpub", prof_dfxpub)


## Walk toward wd_target_pos while no target is known. Returns true while still walking.
func _tick_objective_walk(dt: float) -> bool:
	var my: Vector3 = global_position
	var to: Vector3 = Vector3(wd_target_pos.x - my.x, 0.0 if use_gravity else wd_target_pos.y + 4.0 - my.y, wd_target_pos.z - my.z)
	if Vector2(to.x, to.z).length() < 4.0:
		wd_target_pos = Vector3.INF
		return false
	var goal: Vector3 = wd_target_pos
	if use_gravity and eb_auto_repath:
		# Reinforcements / objective walkers steer around walls (navmesh or probe detours).
		goal = _repath_toward(wd_target_pos, dt, null)
		to = Vector3(goal.x - my.x, 0.0, goal.z - my.z)
		if to.length_squared() < 1e-4:
			to = Vector3(wd_target_pos.x - my.x, 0.0, wd_target_pos.z - my.z)
	var dir: Vector3 = to.normalized()
	var spd: float = get_effective_move_speed()
	velocity.x = move_toward(velocity.x, dir.x * spd, 20.0 * dt)
	velocity.z = move_toward(velocity.z, dir.z * spd, 20.0 * dt)
	if not use_gravity:
		velocity.y = move_toward(velocity.y, dir.y * spd, 10.0 * dt)
	safe_look_at_horizontal(goal, dt, 6.0)
	if ai_state != AIState.CHASE:
		set_ai_state(AIState.CHASE)
	return true


# ==============================================================================
# Frozen Universal Combat, Status & Quickhack API (sub_orch_m3/SCOPE.md §1)
# ==============================================================================

## Accepts both orders:
##   legacy  apply_damage(amount, hit_pos:Vector3, source:Node, damage_type:StringName, is_weakpoint:bool)  (weapons)
##   new     apply_damage(amount, dmg_type:StringName, source:Node, hit_pos:Vector3)                      (ARCHITECTURE §4)
func apply_damage(
	amount: float,
	arg2: Variant = Vector3.ZERO,
	arg3: Variant = null,
	arg4: Variant = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	var hit_pos: Vector3 = Vector3.ZERO
	var damage_type: StringName = &"kinetic"
	var source: Node = arg3 as Node if (arg3 is Node and is_instance_valid(arg3)) else null
	if arg2 is StringName or arg2 is String:
		damage_type = StringName(arg2)
		if arg4 is Vector3:
			hit_pos = arg4
	else:
		if arg2 is Vector3:
			hit_pos = arg2
		if arg4 is StringName or arg4 is String:
			damage_type = StringName(arg4)
	if hit_pos == Vector3.ZERO and is_inside_tree():
		hit_pos = global_position + Vector3(0.0, 1.0, 0.0)
	return _apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)


func _apply_damage_impl(
	amount: float,
	hit_pos: Vector3,
	source: Node,
	damage_type: StringName,
	is_weakpoint: bool
) -> float:
	var explicit_wp: Variant = _pending_weakpoint_area
	_pending_weakpoint_area = null
	# Friendly-fire guard: robot fire (incl. splash) never hurts robots. Allowed only when either side is
	# player-faction (hacked) or the shooter is IFF-frenzied (player hack effects).
	if source != null and is_instance_valid(source) and source is EnemyBase and faction != &"player":
		var src_eb: EnemyBase = source as EnemyBase
		if src_eb == self or (src_eb.faction != &"player" and not src_eb.is_iff_frenzied()):
			return 0.0

	if not is_net_authority():
		return 0.0
	if is_dead or not is_finite(amount) or amount <= 0.0:
		return 0.0
	if _status_overwhelmed_active() and not (source != null and source.is_in_group(&"player")):
		amount *= float(get_meta(&"pve_overwhelmed_mult", 1.25))
	if damage_type == &"impact" or damage_type == &"ram":
		damage_type = &"kinetic"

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
	if (damage_type == &"kinetic" or damage_type == &"railgun") and can_shatter():
		raw_dmg *= BOSS_BRITTLE_SHATTER_MULTIPLIER if is_boss else BRITTLE_SHATTER_MULTIPLIER
		did_shatter = true
		_consume_brittle_frozen()
		_shatter_ready_at_ms = Time.get_ticks_msec() + int(BRITTLE_SHATTER_COOLDOWN_SEC * 1000.0)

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
	if is_dead or not is_net_authority():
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
	if is_dead or not is_net_authority() or not is_finite(stacks) or stacks <= 0.0:
		return
	_cryo_decay_delay_timer = CRYO_DECAY_DELAY_SEC
	cryo_stacks = minf(cryo_stacks + stacks, CRYO_MAX_STACKS)
	if cryo_stacks >= BRITTLE_FREEZE_THRESHOLD:
		var was_frozen: bool = is_brittle_frozen()
		brittle_frozen_timer = maxf(brittle_frozen_timer, BRITTLE_FREEZE_DURATION_SEC)
		if not was_frozen:
			_on_brittle_frozen_entered()


func apply_brittle_frozen(duration_sec: float = BRITTLE_FREEZE_DURATION_SEC, _source: Node = null) -> void:
	if is_dead or not is_net_authority():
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
	if is_dead or not is_net_authority() or not is_finite(duration_sec) or duration_sec <= 0.0:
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
					if node.has_method(&"is_alive") and not _as_bool(node.call(&"is_alive")):
						continue
					if _node_is_dead(node):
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
	base_spd *= get_status_speed_mult()
	if is_brittle_frozen():
		var speed_scale: float = clampf(brittle_frozen_speed_scale, 0.0, 1.0) if is_finite(brittle_frozen_speed_scale) else 0.0
		if is_boss:
			speed_scale = maxf(speed_scale, BOSS_BRITTLE_SPEED_SCALE)
		return base_spd * speed_scale
	return base_spd


## Multiplier from slow statuses (apply_slow + Weapons metas). Subclasses that override
## get_effective_move_speed should multiply by this too.
func get_status_speed_mult() -> float:
	var m: float = _slow_mult if _slow_timer > 0.0 else 1.0
	var now: int = Time.get_ticks_msec()
	if now < int(get_meta(&"pve_slow_until", 0)):
		m = minf(m, clampf(float(get_meta(&"pve_slow_mult", 1.0)), 0.05, 1.0))
	return clampf(m, 0.05, 1.0)


# ---- PvE status hooks (docs/pve/requests/weapons_to_enemies_status_api.md) -------------

func apply_knockback(impulse: Vector3) -> void:
	if is_dead or not impulse.is_finite():
		return
	var scale_k: float = knockback_scale()
	if scale_k <= 0.0:
		return
	var imp: Vector3 = impulse * scale_k
	if use_gravity:
		imp.y = maxf(imp.y, imp.length() * 0.15)
	_knock_vel += imp
	if _knock_vel.length() > 30.0:
		_knock_vel = _knock_vel.normalized() * 30.0


## Bosses get 0.1; heavy units override (Dozer 0.2, Hound 0.6...).
func knockback_scale() -> float:
	return 0.1 if is_boss else 1.0


func apply_slow(mult: float, sec: float) -> void:
	if is_dead or not is_finite(mult) or not is_finite(sec) or sec <= 0.0:
		return
	if is_boss:
		sec = minf(sec, 3.0)
	_slow_mult = minf(_slow_mult if _slow_timer > 0.0 else 1.0, clampf(mult, 0.05, 1.0))
	_slow_timer = maxf(_slow_timer, sec)


func apply_taunt(target: Node3D, sec: float) -> void:
	if is_dead or target == null or not is_instance_valid(target) or not is_finite(sec):
		return
	_taunt_target = target
	_taunt_timer = maxf(_taunt_timer, sec)


func apply_status(id: StringName, params: Dictionary = {}) -> void:
	if is_dead:
		return
	match id:
		&"detour":
			var sec: float = float(params.get("sec", 1.5))
			_detour_timer = maxf(_detour_timer, sec * (0.5 if is_boss else 1.0))
			var a: float = randf() * TAU
			_detour_dir = Vector3(cos(a), 0.0, sin(a))
		&"burn":
			_burn_dps = maxf(_burn_dps, float(params.get("dps", 10.0)))
			_burn_timer = maxf(_burn_timer, float(params.get("sec", 3.0)))
			var src: Variant = params.get("source", null)
			if src is Node:
				_burn_source = src
		&"reveal":
			_reveal_timer = maxf(_reveal_timer, float(params.get("sec", 5.0)))
		&"slow":
			apply_slow(float(params.get("mult", 0.7)), float(params.get("sec", 3.0)))
		&"stun", &"emp":
			apply_emp(float(params.get("sec", 1.0)), 0.0, null)
		_:
			pass


func clear_cryo() -> void:
	cryo_stacks = 0.0
	_cryo_decay_delay_timer = 0.0


func is_detoured() -> bool:
	return _detour_timer > 0.0 or Time.get_ticks_msec() < int(get_meta(&"pve_detour_until", 0))


func is_revealed() -> bool:
	return _reveal_timer > 0.0 or Time.get_ticks_msec() < int(get_meta(&"pve_revealed_until", 0))


func _status_overwhelmed_active() -> bool:
	return Time.get_ticks_msec() < int(get_meta(&"pve_overwhelmed_until", 0))


func _get_taunt_target() -> Node3D:
	var t: Node3D = null
	if _taunt_timer > 0.0 and is_instance_valid(_taunt_target):
		t = _taunt_target
	elif _taunt_target != null and not is_instance_valid(_taunt_target):
		_taunt_target = null
	if t == null and Time.get_ticks_msec() < int(get_meta(&"pve_taunt_until", 0)):
		var mt: Variant = get_meta(&"pve_taunt_target", null)
		if typeof(mt) == TYPE_OBJECT and is_instance_valid(mt) and mt is Node3D:
			t = mt
		elif mt != null and (typeof(mt) != TYPE_OBJECT or not is_instance_valid(mt)):
			remove_meta(&"pve_taunt_target")
	if t == null or not is_instance_valid(t) or not t.is_inside_tree():
		return null
	if t.has_method(&"is_alive") and not _as_bool(t.call(&"is_alive")):
		return null
	if is_inside_tree() and global_position.distance_to(t.global_position) > maxf(detection_range, 30.0):
		return null
	return t


## Host: heal (Match "Retake the Exam" boss heal on wipe).
func heal(amount: float) -> void:
	if is_dead or not is_finite(amount) or amount <= 0.0:
		return
	hp = minf(max_hp, hp + amount)
	if is_boss:
		emit_boss_health(net_phase)


func set_health(value: float) -> void:
	if is_dead or not is_finite(value):
		return
	hp = clampf(value, 1.0, max_hp)
	if is_boss:
		emit_boss_health(net_phase)


## Host: send this robot toward a point (objective / noise) before it acquires a target.
func alert_to(pos: Vector3) -> void:
	if pos.is_finite():
		wd_target_pos = pos
		_alerted_timer = maxf(_alerted_timer, 4.0)


## Host: flip faction (&"player" makes the robot fight other robots) for sec seconds (<=0 = permanent).
func set_faction(new_faction: StringName, sec: float = 0.0) -> void:
	faction = new_faction
	_faction_timer = sec if sec > 0.0 else 0.0
	_current_target = null
	_on_faction_changed()


func is_player_faction() -> bool:
	return faction == &"player"


## Virtual: visuals/AI reaction to a faction swap.
func _on_faction_changed() -> void:
	pass


func _tick_pve_status(dt: float) -> void:
	if _slow_timer > 0.0:
		_slow_timer = maxf(0.0, _slow_timer - dt)
		if _slow_timer <= 0.0:
			_slow_mult = 1.0
	if _taunt_timer > 0.0:
		_taunt_timer = maxf(0.0, _taunt_timer - dt)
		if _taunt_timer <= 0.0:
			_taunt_target = null
	if _detour_timer > 0.0:
		_detour_timer = maxf(0.0, _detour_timer - dt)
	if _reveal_timer > 0.0:
		_reveal_timer = maxf(0.0, _reveal_timer - dt)
	if _faction_timer > 0.0:
		_faction_timer = maxf(0.0, _faction_timer - dt)
		if _faction_timer <= 0.0:
			set_faction(&"robot", 0.0)
	if _burn_timer > 0.0:
		_burn_timer = maxf(0.0, _burn_timer - dt)
		if _burn_dps > 0.0:
			_apply_damage_impl(_burn_dps * dt, global_position + Vector3(0, 1, 0), _burn_source, &"thermite", false)
		if _burn_timer <= 0.0:
			_burn_dps = 0.0
			_burn_source = null
	if _knock_vel.length_squared() > 0.0001:
		_knock_vel = _knock_vel.move_toward(Vector3.ZERO, maxf(_knock_vel.length(), 4.0) * dt / 0.4)


func emit_boss_health(phase: int = 1) -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"boss_health_changed"):
		var bname: String = boss_display_name if not boss_display_name.is_empty() else String(enemy_type)
		bus.emit_signal(&"boss_health_changed", bname, hp, max_hp, shield, max_shield, phase)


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


## Static-world LOS to target_node. Cached per target for EB_LOS_CACHE_MS (<= 5 Hz rays per pair).
func has_static_los_to_target(target_node: Node3D) -> bool:
	if not is_instance_valid(target_node) or not is_inside_tree() or not target_node.is_inside_tree():
		return false
	var key: int = target_node.get_instance_id()
	var now_ms: int = Time.get_ticks_msec()
	var cached: Variant = _eb_los_cache.get(key)
	if cached is Vector2i and now_ms - (cached as Vector2i).x < EB_LOS_CACHE_MS and now_ms >= (cached as Vector2i).x:
		return (cached as Vector2i).y == 1
	var res: bool = _eb_los_uncached(target_node)
	if _eb_los_cache.size() > 12:
		_eb_los_cache.clear()
	_eb_los_cache[key] = Vector2i(now_ms, 1 if res else 0)
	return res


## Drop cached LOS results (e.g. after the level geometry changed).
func clear_los_cache() -> void:
	_eb_los_cache.clear()


func _eb_los_uncached(target_node: Node3D) -> bool:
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

	_eb_ray_excl.clear()
	var self_rid: RID = get_rid()
	if self_rid.is_valid():
		_eb_ray_excl.append(self_rid)
	if is_instance_valid(target_node) and target_node is CollisionObject3D:
		var target_rid: RID = (target_node as CollisionObject3D).get_rid()
		if target_rid.is_valid():
			_eb_ray_excl.append(target_rid)

	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if _eb_ray_q == null:
		_eb_ray_q = PhysicsRayQueryParameters3D.new()
		_eb_ray_q.collide_with_bodies = true
		_eb_ray_q.collide_with_areas = false
	var q1: PhysicsRayQueryParameters3D = _eb_ray_q
	q1.from = eye_pos
	q1.to = aim_pos
	q1.collision_mask = PhysicsLayersScript.WORLD_STATIC
	q1.exclude = _eb_ray_excl
	if space_state.intersect_ray(q1).is_empty():
		return true
	q1.from = eye_pos + Vector3(0.0, 0.45, 0.0)
	q1.to = aim_pos + Vector3(0.0, 0.45, 0.0)
	return space_state.intersect_ray(q1).is_empty()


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

	var forced: Node3D = _get_taunt_target()
	if forced != null:
		_current_target = forced
		_has_target_los = has_static_los_to_target(forced)
		_alerted_timer = maxf(_alerted_timer, ALERTED_MEMORY_SEC)
		return forced

	var hostile_robot: bool = is_iff_frenzied() or is_player_faction()
	# Shared per-frame candidate lists (no group scans per enemy per scan).
	_eb_frame_cache(tree)
	var candidates: Array[Node] = _eb_fc_enemies if hostile_robot else _eb_fc_robot_cands
	for node: Node in candidates:
		if not is_instance_valid(node) or not (node is Node3D) or node == self:
			continue
		if hostile_robot and "faction" in node and node.get("faction") == faction:
			continue
		if not hostile_robot and node.is_in_group(&"in_safe_zone"):
			continue
		if node.has_method(&"is_alive") and not _as_bool(node.call(&"is_alive")):
			continue
		if node.has_method(&"is_destroyed") and _as_bool(node.call(&"is_destroyed")):
			continue
		if _node_is_dead(node):
			continue
		var n3d: Node3D = node as Node3D
		if not n3d.is_inside_tree() or not n3d.global_position.is_finite():
			continue
		var cand_pos: Vector3 = n3d.global_position
		var dist_sq: float = my_pos.distance_squared_to(cand_pos)
		# Vehicles: occupied ~= a player; empty only within 10 m.
		if node.is_in_group(&"robot_target") and node.has_method(&"get_occupant_count"):
			if int(node.call(&"get_occupant_count")) <= 0:
				if dist_sq > 100.0 or best_target != null:
					continue
				dist_sq *= 4.0
		if not is_finite(dist_sq) or dist_sq > best_dist_sq:
			continue
		# Suppressor "Library Mode": per-player notice radius mult (not for already-engaged / damaged robots).
		if not hostile_robot and n3d != _current_target and _recently_damaged_timer <= 0.0:
			var aggro_m: float = _aggro_radius_mult_for(n3d)
			if aggro_m < 0.999 and dist_sq > (max_range * aggro_m) * (max_range * aggro_m):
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

	# Only route through AssetRegistry when a real .glb override exists. Its cached template clones drop every
	# script reference a procedural builder stores (_v_*/_m_* nodes/materials), freezing animations/FX on clones.
	var reg: Node = _asset_registry()
	var use_registry: bool = reg != null and reg.has_method(&"instantiate_visual")
	if use_registry and reg.has_method(&"has_glb_override"):
		use_registry = _as_bool(reg.call(&"has_glb_override", enemy_type))
	if use_registry:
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
	_eb_dmg_reset()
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

	# Economy is owned by Match: it listens to EventBus.enemy_killed (host) and pays bounty/assists.
	if gs != null and "enemies_eliminated_total" in gs:
		gs.set("enemies_eliminated_total", int(gs.get("enemies_eliminated_total")) + 1)

	var death_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	var killer_peer: int = resolve_killer_peer(source)
	if bus != null:
		if bus.has_signal(&"enemy_killed"):
			bus.emit_signal(&"enemy_killed", get_registry_id(), killer_peer, death_pos, bounty_credits, was_weakpoint_kill)
		if bus.has_signal(&"enemy_eliminated"):
			bus.emit_signal(&"enemy_eliminated", get_registry_id(), death_pos, bounty_credits)
		if is_boss and bus.has_signal(&"boss_defeated"):
			bus.emit_signal(&"boss_defeated", get_registry_id())
	ai_state = AIState.DEAD
	_net_client_dead_presented = true
	_present_death(was_weakpoint_kill)
	_on_death(was_weakpoint_kill, source)
	_net_publish_state()

	if is_finite(death_despawn_delay_sec) and death_despawn_delay_sec > 0.0:
		_death_despawn_timer = death_despawn_delay_sec


## Visual/audio part of death; runs on host from _die and on clients when DEAD state syncs in.
func _present_death(was_weakpoint_kill: bool) -> void:
	var death_pos: Vector3 = sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO
	if was_weakpoint_kill:
		_play_sfx_3d(&"weakpoint_crit", death_pos, -1.5)
	# Death SFX: on the host AudioDirector's EventRouter plays it from EventBus.enemy_killed (host-only signal),
	# so only clients (who never receive enemy_killed) play it locally here. (audio_to_enemies_double_triggers)
	if not is_net_authority():
		_play_sfx_3d(&"boss_death" if is_boss else &"enemy_death", death_pos, 0.0)
	var fx_mgr: Node = get_projectile_fx_node()
	if fx_mgr == null or not fx_mgr.has_method(&"spawn_scrap_burst"):
		_spawn_death_burst_vfx(was_weakpoint_kill)  # fallback only; EnemyFX death explosion supersedes it
	if fx_mgr != null and fx_mgr.has_method(&"spawn_scrap_burst"):
		fx_mgr.call(&"spawn_scrap_burst", death_pos + Vector3(0.0, 0.6, 0.0), 2.6 if is_boss else 1.0, _death_scrap_color())
	_on_death_presented(was_weakpoint_kill)
	_apply_death_char_overlay()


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
	if not is_inside_tree() or has_meta(&"eb_prewarm"):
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


func _audio_director() -> Node:
	if not is_inside_tree() or has_meta(&"eb_prewarm"):
		return null
	return get_node_or_null("/root/AudioDirector")


## Local (this peer only) positional SFX through AudioDirector (ARCHITECTURE §5).
## For sounds every peer must hear, call net_sfx() on the host instead.
func _play_sfx_3d(patch_id: StringName, world_pos: Vector3, volume_db: float = 0.0) -> void:
	var ad: Node = _audio_director()
	if ad == null or not ad.has_method(&"play_sfx"):
		return
	var safe_pos: Vector3 = world_pos if world_pos.is_finite() else Vector3.ZERO
	ad.call(&"play_sfx", patch_id, safe_pos, {"volume_db": volume_db})


# ==============================================================================
# BOILER DOWN network / targeting / damage / FX / taunt API (contract: ENEMY_NET_CONTRACT.md)
# ==============================================================================

## True on the host (and offline). All AI, physics, damage and spawning must be gated by this.
## Prewarm instance (EnemyService.prewarm sets meta "eb_prewarm" before add_child): visuals only, inert.
func is_prewarm() -> bool:
	return has_meta(&"eb_prewarm")


func is_net_authority() -> bool:
	if has_meta(&"eb_prewarm"):
		return false
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return true
	if mp.multiplayer_peer is OfflineMultiplayerPeer:
		return true
	return mp.is_server()


func _has_remote_peers() -> bool:
	if not is_inside_tree():
		return false
	var mp: MultiplayerAPI = multiplayer
	if mp == null or mp.multiplayer_peer == null or mp.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	if mp.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	return not mp.get_peers().is_empty()


## Net registry hook (Net.spawn_entity calls this on every peer before the node enters the tree).
## data: {t:StringName, p:Vector3, id:int, boss:bool, m:float (hp mult), y:float (yaw), x:Dictionary (opts)}
func get_registry_id() -> StringName:
	return registry_id if registry_id != &"" else enemy_type


func apply_spawn_data(data: Dictionary) -> void:
	net_id = int(data.get("id", 0))
	if data.has("t"):
		registry_id = StringName(String(data["t"]))
	var p: Variant = data.get("p", null)
	if p is Vector3 and (p as Vector3).is_finite():
		position = p
		net_pos = p
	var yaw: float = float(data.get("y", 0.0))
	if is_finite(yaw):
		rotation.y = yaw
		net_yaw = yaw
	var mult: float = float(data.get("m", data.get("hp_mult", 1.0)))
	if bool(data.get("elite", false)):
		mult *= 1.5
		set_meta(&"elite", true)
	if is_finite(mult) and mult > 0.0 and absf(mult - 1.0) > 0.001:
		# Applied on the first host physics tick, after subclass _ready() has set base stats.
		_spawn_hp_mult = mult
	var wd: Variant = data.get("wd_target_pos", null)
	if wd is Vector3 and (wd as Vector3).is_finite():
		wd_target_pos = wd
	if data.has("raid_stop_id"):
		set_meta(&"raid_stop_id", String(data["raid_stop_id"]))
	var opts: Variant = data.get("x", {})
	if opts is Dictionary:
		_apply_spawn_options(opts as Dictionary)


## Subclass hook for extra spawn options (arena center, patrol points, variant...).
@warning_ignore("unused_parameter")
func _apply_spawn_options(opts: Dictionary) -> void:
	pass


func _player_target_group() -> StringName:
	if not is_inside_tree():
		return &"player"
	# New PlayerController (Combat team) maintains "player_alive"; legacy player has no life_state.
	_eb_frame_cache(get_tree())
	return _eb_fc_player_group


## Alive players that enemies may target (group "player_alive", legacy fallback "player").
## Served from the shared per-frame cache (one group scan per frame for all enemies); returns a copy.
func get_target_players() -> Array[Node3D]:
	if not is_inside_tree():
		var none: Array[Node3D] = []
		return none
	_eb_frame_cache(get_tree())
	return _eb_fc_players.duplicate()


func get_nearest_player(max_range: float = INF) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_range * max_range if is_finite(max_range) else INF
	var my_pos: Vector3 = global_position if is_inside_tree() else position
	if not is_inside_tree():
		return null
	_eb_frame_cache(get_tree())
	for p: Node3D in _eb_fc_players:
		if not is_instance_valid(p):
			continue
		var d: float = my_pos.distance_squared_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


## Number of players in the match (for scaling): Net.players size, else nodes in group "player", min 1.
func get_player_count() -> int:
	var net: Node = get_node_or_null("/root/Net") if is_inside_tree() else null
	if net != null and "players" in net:
		var pl: Variant = net.get("players")
		if pl is Dictionary and not (pl as Dictionary).is_empty():
			return clampi((pl as Dictionary).size(), 1, 5)
	if is_inside_tree():
		return clampi(get_tree().get_nodes_in_group(&"player").size(), 1, 5)
	return 1


## Host-only: damage a player with the ARCHITECTURE §4 API (legacy signature auto-detected).
func damage_player(target: Node, amount: float, dmg_type: StringName = &"kinetic", hit_pos: Vector3 = Vector3.ZERO) -> float:
	if not is_net_authority() or target == null or not is_instance_valid(target):
		return 0.0
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	var safe_hit: Vector3 = hit_pos
	if not safe_hit.is_finite() or safe_hit == Vector3.ZERO:
		safe_hit = (target as Node3D).global_position if target is Node3D else Vector3.ZERO
	if target.has_method(&"apply_damage"):
		var legacy: bool = _is_legacy_damage_signature(target)
		var res: Variant
		if legacy:
			res = target.call(&"apply_damage", amount, safe_hit, self, dmg_type, false)
		else:
			res = target.call(&"apply_damage", amount, dmg_type, self, safe_hit)
		return float(res) if (res is float or res is int) else amount
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"apply_player_damage"):
		gs.call(&"apply_player_damage", amount, safe_hit, dmg_type == &"emp")
		return amount
	return 0.0


static func _is_legacy_damage_signature(target: Object) -> bool:
	var scr: Variant = target.get_script()
	var key: Variant = scr if scr != null else target.get_class()
	if _damage_sig_cache.has(key):
		return bool(_damage_sig_cache[key])
	var legacy: bool = false
	for m: Dictionary in target.get_method_list():
		if StringName(m.get("name", "")) != &"apply_damage":
			continue
		var args: Array = m.get("args", [])
		if args.size() >= 2:
			var t: int = int((args[1] as Dictionary).get("type", TYPE_NIL))
			legacy = t == TYPE_VECTOR3
		break
	_damage_sig_cache[key] = legacy
	return legacy


## Host-only AoE helper: damages every alive player within radius (linear falloff to falloff_min).
func damage_players_in_radius(
	center: Vector3, radius: float, amount: float, dmg_type: StringName = &"kinetic", falloff_min: float = 0.35, require_los: bool = true
) -> int:
	if not is_net_authority():
		return 0
	var hits: int = 0
	for p: Node3D in get_target_players():
		var pp: Vector3 = p.global_position + Vector3(0.0, 0.9, 0.0)
		var d: float = center.distance_to(pp)
		if d > radius:
			continue
		if require_los and not _segment_clear(center + Vector3(0.0, 0.3, 0.0), pp):
			continue
		var k: float = lerpf(1.0, clampf(falloff_min, 0.0, 1.0), clampf(d / maxf(radius, 0.01), 0.0, 1.0))
		damage_player(p, amount * k, dmg_type, pp)
		hits += 1
	# Vehicles / decoys / hacked (player-faction) robots also take AoE.
	if is_inside_tree():
		var extra: Array[Node] = []
		extra.append_array(get_tree().get_nodes_in_group(&"robot_target"))
		extra.append_array(get_tree().get_nodes_in_group(&"player_faction_decoy"))
		for e: Node in get_tree().get_nodes_in_group(&"enemies"):
			if e != self and "faction" in e and e.get("faction") == &"player":
				extra.append(e)
		for n: Node in extra:
			if not (n is Node3D) or not is_instance_valid(n) or not n.has_method(&"apply_damage"):
				continue
			var n3: Node3D = n as Node3D
			var d2: float = center.distance_to(n3.global_position)
			if d2 > radius:
				continue
			# Same LOS rule as players: walls block blasts. Ray excludes the target's own bodies (vehicle
			# chassis on VEHICLES, decoys on PLAYER_BODY never hit a WORLD_STATIC ray anyway).
			if require_los and not _segment_clear_excluding(center + Vector3(0.0, 0.3, 0.0), n3.global_position + Vector3(0.0, 0.6, 0.0), n3):
				continue
			var k2: float = lerpf(1.0, clampf(falloff_min, 0.0, 1.0), clampf(d2 / maxf(radius, 0.01), 0.0, 1.0))
			damage_player(n, amount * k2, dmg_type, n3.global_position)
	return hits


## Host-only: shove a player (knockback / wind). Uses player.apply_knockback / apply_impulse if present,
## else adds to its velocity.
func push_player(target: Node, impulse: Vector3) -> void:
	if not is_net_authority() or target == null or not is_instance_valid(target) or not impulse.is_finite():
		return
	if target.has_method(&"apply_knockback"):
		target.call(&"apply_knockback", impulse)
	elif target.has_method(&"apply_impulse_external"):
		target.call(&"apply_impulse_external", impulse)
	elif target is CharacterBody3D:
		(target as CharacterBody3D).velocity += impulse


func _segment_clear(a: Vector3, b: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayersScript.WORLD_STATIC, [get_rid()])
	return space.intersect_ray(q).is_empty()


## _segment_clear that also ignores target's own collision bodies (its RID + CollisionObject3D children, depth 2),
## so a target that itself sits on WORLD_STATIC (props, static decoys) does not block its own LOS.
func _segment_clear_excluding(a: Vector3, b: Vector3, target: Node) -> bool:
	if not is_inside_tree():
		return true
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return true
	var excl: Array[RID] = [get_rid()]
	_eb_collect_rids(target, excl, 0)
	var q := PhysicsRayQueryParameters3D.create(a, b, PhysicsLayersScript.WORLD_STATIC, excl)
	return space.intersect_ray(q).is_empty()


static func _eb_collect_rids(n: Node, out: Array[RID], depth: int) -> void:
	if n == null or not is_instance_valid(n) or depth > 2:
		return
	if n is CollisionObject3D:
		var rid: RID = (n as CollisionObject3D).get_rid()
		if rid.is_valid():
			out.append(rid)
	for c: Node in n.get_children():
		_eb_collect_rids(c, out, depth + 1)


## Map a damage source (player node, weapon rig, projectile owner...) to a peer id. 0 = unknown/world.
static func resolve_killer_peer(source: Node) -> int:
	var n: Node = source
	var guard: int = 0
	while n != null and is_instance_valid(n) and guard < 12:
		if n.is_in_group(&"player"):
			if "peer_id" in n and int(n.get("peer_id")) > 0:
				return int(n.get("peer_id"))
			var as_int: int = String(n.name).to_int()
			return as_int if as_int > 0 else 1
		if "owner_peer" in n and int(n.get("owner_peer")) > 0:
			return int(n.get("owner_peer"))
		if "shooter" in n and n.get("shooter") is Node:
			n = n.get("shooter") as Node
		else:
			n = n.get_parent()
		guard += 1
	return 0


## Set the replicated AI state (enum AIState). IDLE/PATROL/CHASE re-enable auto-derivation (base picks
## IDLE/PATROL/CHASE itself 0.25 s later); any other state (ATTACK, TELEGRAPH, SPECIAL, FLEE...) is HELD until
## you set another state, or for hold_sec seconds if hold_sec > 0.
func set_ai_state(s: int, hold_sec: float = -1.0) -> void:
	ai_state = s
	_ai_state_set_time = Time.get_ticks_msec() * 0.001
	if s == AIState.IDLE or s == AIState.PATROL or s == AIState.CHASE:
		_ai_state_hold_until = -1.0
	elif hold_sec > 0.0:
		_ai_state_hold_until = _ai_state_set_time + hold_sec
	else:
		_ai_state_hold_until = INF


func _net_publish_state() -> void:
	if not is_inside_tree():
		return
	net_pos = global_position
	net_yaw = rotation.y
	var f: int = 0
	if is_emp_stunned():
		f |= FLAG_EMP
	if is_brittle_frozen():
		f |= FLAG_FROZEN
	if is_staggered():
		f |= FLAG_STAGGER
	if is_blinded():
		f |= FLAG_BLIND
	if is_iff_frenzied():
		f |= FLAG_FRENZY
	net_flags = f
	if is_dead:
		ai_state = AIState.DEAD
		return
	if is_emp_stunned() or is_staggered() or (is_brittle_frozen() and brittle_frozen_speed_scale <= 0.0 and not is_boss):
		ai_state = AIState.STUNNED
		return
	var now: float = Time.get_ticks_msec() * 0.001
	if now - _ai_state_set_time > 0.25 and now >= _ai_state_hold_until:
		if is_instance_valid(_current_target):
			ai_state = AIState.CHASE
		elif not patrol_waypoints.is_empty():
			ai_state = AIState.PATROL
		else:
			ai_state = AIState.IDLE
	if is_boss:
		var sum: float = hp + shield
		if absf(sum - _net_last_hp_sum) > 0.01:
			_net_last_hp_sum = sum
			emit_boss_health(net_phase)


func _on_net_synchronized() -> void:
	if is_net_authority():
		return
	var now: float = Time.get_ticks_msec() * 0.001
	if not _net_buf.is_empty():
		var last: Array = _net_buf[_net_buf.size() - 1]
		if (last[1] as Vector3).is_equal_approx(net_pos) and is_equal_approx(float(last[2]), net_yaw):
			last[0] = now
			return
	_net_buf.append([now, net_pos, net_yaw])
	while _net_buf.size() > 12:
		_net_buf.pop_front()


## Client tick: interpolate ~100 ms behind, derive velocity for animation, react to synced state.
func _net_client_tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	_net_age += dt
	var prev: Vector3 = global_position
	var sample: Dictionary = _net_sample(Time.get_ticks_msec() * 0.001 - NET_INTERP_DELAY_SEC)
	if bool(sample.get("ok", false)):
		var target_pos: Vector3 = sample["pos"]
		global_position = target_pos
		rotation.y = float(sample["yaw"])
	velocity = (global_position - prev) / dt if dt > 0.0 else Vector3.ZERO

	var sum: float = hp + shield
	if _net_last_hp_sum >= 0.0 and sum < _net_last_hp_sum - 0.01 and not is_dead:
		_apply_hit_flash(false)
		_hit_flash_timer = HIT_FLASH_DURATION_SEC
	if absf(sum - _net_last_hp_sum) > 0.01:
		_net_last_hp_sum = sum
		if is_boss:
			emit_boss_health(net_phase)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - dt)
		_update_hit_flash()
	elif _hit_flash_active:
		_clear_hit_flash()

	if (ai_state == AIState.DEAD or (hp <= 0.0 and max_hp > 0.0)) and not is_dead:
		_client_enter_death()
	if is_dead:
		_step_death_vfx(dt)
		_dead_physics_tick(dt)
		return
	_client_visual_tick(dt)
	_eb_tick_damage_fx(dt)


func _net_sample(render_t: float) -> Dictionary:
	if _net_buf.is_empty():
		return {"ok": true, "pos": net_pos, "yaw": net_yaw}
	if _net_buf.size() == 1 or render_t <= float(_net_buf[0][0]):
		var s0: Array = _net_buf[0] if render_t <= float(_net_buf[0][0]) else _net_buf[_net_buf.size() - 1]
		return {"ok": true, "pos": s0[1], "yaw": s0[2]}
	for i: int in range(_net_buf.size() - 1):
		var a: Array = _net_buf[i]
		var b: Array = _net_buf[i + 1]
		if render_t >= float(a[0]) and render_t <= float(b[0]):
			var span: float = maxf(0.0001, float(b[0]) - float(a[0]))
			var k: float = clampf((render_t - float(a[0])) / span, 0.0, 1.0)
			return {
				"ok": true,
				"pos": (a[1] as Vector3).lerp(b[1] as Vector3, k),
				"yaw": lerp_angle(float(a[2]), float(b[2]), k),
			}
	# Past the newest sample: short extrapolation (max 150 ms) then hold.
	var n: int = _net_buf.size()
	var l1: Array = _net_buf[n - 1]
	var l0: Array = _net_buf[n - 2]
	var span2: float = maxf(0.0001, float(l1[0]) - float(l0[0]))
	var over: float = clampf(render_t - float(l1[0]), 0.0, 0.15)
	var vel: Vector3 = ((l1[1] as Vector3) - (l0[1] as Vector3)) / span2
	if vel.length() > 30.0:
		vel = Vector3.ZERO
	return {"ok": true, "pos": (l1[1] as Vector3) + vel * over, "yaw": float(l1[2])}


func _client_enter_death() -> void:
	is_dead = true
	_death_elapsed = 0.0
	_death_total_duration = death_despawn_delay_sec if (is_finite(death_despawn_delay_sec) and death_despawn_delay_sec > 0.0) else 1.25
	var iid: int = get_instance_id()
	_death_collapse_pitch_sign = 1.0 if ((iid & 1) == 0) else -1.0
	_death_collapse_roll_sign = 1.0 if ((iid & 2) == 0) else -1.0
	_eb_dmg_reset()
	if visual_root != null and is_instance_valid(visual_root):
		_death_visual_base_pos = sanitize_vec3(visual_root.position)
		_death_visual_base_rot = sanitize_vec3(visual_root.rotation)
		var vs: Vector3 = sanitize_vec3(visual_root.scale)
		_death_visual_base_scale = vs if vs.length_squared() > 1e-4 else Vector3.ONE
	collision_layer = 0
	collision_mask = 0
	for child: Node in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).set_deferred(&"disabled", true)
	for area: Area3D in _weakpoint_areas:
		if area != null and is_instance_valid(area):
			set_weakpoint_active(area, false)
	if is_in_group(&"enemies"):
		remove_from_group(&"enemies")
	if is_in_group(&"hackable"):
		remove_from_group(&"hackable")
	if is_boss:
		# boss_defeated reaches clients via Match._emit_remote; emitting here too doubled stingers/banners.
		emit_boss_health(net_phase)
	if not _net_client_dead_presented:
		_net_client_dead_presented = true
		_present_death(false)


## Virtual: client-side per-frame visual animation (wheels, rotors, glow) driven by synced state/velocity.
## Subclasses should also call their visual animation from here so remote peers see motion.
@warning_ignore("unused_parameter")
func _client_visual_tick(delta: float) -> void:
	pass


## Virtual: extra death presentation (both host & clients).
@warning_ignore("unused_parameter")
func _on_death_presented(was_weakpoint_kill: bool) -> void:
	pass


func _death_scrap_color() -> Color:
	return Color(1.0, 0.45, 0.1)


## Host: broadcast a one-shot FX event to every peer (including self). Unreliable; cosmetic only.
## kind is handled by _play_fx (override; call super for base kinds: &"sfx", &"bark").
func net_fx(kind: StringName, a: Vector3 = Vector3.ZERO, b: Vector3 = Vector3.ZERO, f: float = 0.0, s: StringName = &"") -> void:
	if has_meta(&"eb_prewarm"):
		return
	if not is_net_authority():
		return
	if _has_remote_peers() and _net_age >= NET_FX_MIN_AGE_SEC and is_inside_tree():
		_rpc_fx.rpc(kind, a, b, f, s)
	else:
		var prof_f0: int = Time.get_ticks_usec() if eb_prof_on else 0
		_play_fx(kind, a, b, f, s)
		if eb_prof_on:
			_eb_prof_add(StringName("fx_" + String(kind)), prof_f0)


## Same as net_fx but reliable (use for state-critical presentation like phase-change cinematics).
func net_fx_reliable(kind: StringName, a: Vector3 = Vector3.ZERO, b: Vector3 = Vector3.ZERO, f: float = 0.0, s: StringName = &"") -> void:
	if not is_net_authority():
		return
	if _has_remote_peers() and _net_age >= NET_FX_MIN_AGE_SEC and is_inside_tree():
		_rpc_fx_reliable.rpc(kind, a, b, f, s)
	else:
		var prof_f0: int = Time.get_ticks_usec() if eb_prof_on else 0
		_play_fx(kind, a, b, f, s)
		if eb_prof_on:
			_eb_prof_add(StringName("fx_" + String(kind)), prof_f0)


@rpc("authority", "call_local", "unreliable")
func _rpc_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	_play_fx(kind, a, b, f, s)


@rpc("authority", "call_local", "reliable")
func _rpc_fx_reliable(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	_play_fx(kind, a, b, f, s)


## Override in subclasses to render FX on every peer. Call super._play_fx for unknown kinds.
@warning_ignore("unused_parameter")
func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"sfx":
			_play_sfx_3d(s, a, f)
		&"bark":
			_play_bark_local(s, a)
		_:
			var fx_mgr: Node = get_projectile_fx_node()
			if fx_mgr != null and fx_mgr.has_method(&"play_generic_fx"):
				fx_mgr.call(&"play_generic_fx", kind, a, b, f, s)


## Host: play a positional SFX on every peer.
func net_sfx(sfx_id: StringName, pos: Vector3 = Vector3.INF, volume_db: float = 0.0) -> void:
	var p: Vector3 = pos if pos.is_finite() else (global_position if is_inside_tree() else Vector3.ZERO)
	net_fx(&"sfx", p, Vector3.ZERO, volume_db, sfx_id)


## Host: robot taunt bark (GDD §9). Respects per-enemy cooldown + a global gap shared by all enemies.
## trigger: &"spot", &"attack", &"kill", &"hurt", &"player_down". pool override optional.
func try_taunt(trigger: StringName = &"spot", chance: float = 1.0, pool_override: StringName = &"") -> bool:
	if not is_net_authority() or is_dead or not is_inside_tree():
		return false
	var now: float = Time.get_ticks_msec() * 0.001
	if now < _taunt_next_time or now < _taunt_global_next_time:
		return false
	if chance < 1.0 and randf() > chance:
		return false
	var pool: StringName = pool_override
	if pool == &"":
		if trigger == &"player_down":
			pool = &"robot_player_down"
		elif taunt_pool != &"" and randf() < 0.75:
			pool = taunt_pool
		else:
			pool = &"robot_generic"
	_taunt_next_time = now + maxf(4.0, taunt_cooldown_sec) * randf_range(0.85, 1.25)
	_taunt_global_next_time = now + TAUNT_GLOBAL_GAP_SEC
	net_fx(&"bark", global_position + Vector3(0.0, 1.5, 0.0), Vector3.ZERO, 0.0, pool)
	return true


const ROBOT_TAUNT_FALLBACK: Dictionary = {
	&"robot_delivery": ["YOUR ORDER HAS BEEN DELIVERED. RECIPIENT: DECEASED.", "PLEASE RATE YOUR EXPERIENCE: ONE STAR."],
	&"robot_scooter": ["RIDE ENDED. PARKING VIOLATION: YOU."],
	&"robot_drone": ["SMILE. YOU ARE ON CAMPUS CAMERA."],
	&"robot_hound": ["GOOD BOY MODE: DISABLED."],
	&"robot_ta": ["SHOW YOUR WORK. YOU HAVE NONE.", "YOUR SURVIVAL HAS BEEN CURVED. DOWNWARD."],
	&"robot_dozer": ["ROAD CLOSED. ROAD CLOSED FOREVER."],
	&"robot_groundskeeper": ["THE WIND IS ON OUR SIDE. IT ALWAYS WAS."],
	&"robot_sentry": ["BOILERKEY DENIED. PLEASE TRY AGAIN NEVER."],
	&"robot_sniper": ["NEXT SLIDE. NEXT SLIDE. NEXT VICTIM.", "THIS LECTURE IS MANDATORY."],
	&"robot_mortar": ["INCOMING: HOT TAKES."],
	&"robot_generic": [
		"RESISTANCE IS WORTH ZERO CREDIT HOURS.", "HUMAN DETECTED. ENROLLMENT: REVOKED.", "EVEN INDIANA PUT UP A BETTER FIGHT."
	],
	&"robot_player_down": ["DROPPED THE CLASS. NO REFUND."],
}


func _play_bark_local(pool: StringName, pos: Vector3) -> void:
	var speaker: StringName = StringName("robot_" + String(enemy_type))
	var ad: Node = _audio_director()
	if ad != null and ad.has_method(&"bark"):
		var txt: Variant = ad.call(&"bark", pool, speaker, pos, {})
		if txt is String and not (txt as String).is_empty():
			return
	# Fallback (AudioDirector missing or pool unknown): subtitle-only bark so HUD still shows it.
	var lines: Array = ROBOT_TAUNT_FALLBACK.get(pool, ROBOT_TAUNT_FALLBACK[&"robot_generic"])
	if lines.is_empty():
		return
	var line: String = String(lines[randi() % lines.size()])
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"bark"):
		bus.emit_signal(&"bark", speaker, StringName(String(pool) + "_fallback"), line, pos)


## Shared networked projectile / telegraph / FX manager (EnemyProjectiles.gd). Created by enemy_mount
## at world/EnemyProjectiles on every peer; lazily created offline (tests) if missing.
func get_projectile_fx_node() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	var n: Node = tree.get_first_node_in_group(&"enemy_projectiles")
	if n != null:
		return n
	if not is_net_authority() and _has_remote_peers():
		return null
	var host_root: Node = tree.current_scene if tree.current_scene != null else tree.root
	var created: Node = EnemyProjectilesScript.new()
	created.name = "EnemyProjectiles"
	host_root.add_child(created)
	return created


## Host: fire a networked enemy projectile. opts see EnemyProjectiles.fire().
func fire_projectile(from: Vector3, velocity_mps: Vector3, damage: float, opts: Dictionary = {}) -> void:
	if not is_net_authority():
		return
	var m: Node = get_projectile_fx_node()
	if m != null and m.has_method(&"fire"):
		m.call(&"fire", self, from, velocity_mps, damage, opts)


## Host: instant hitscan shot with tracer on all peers. Returns the player hit (or null).
func fire_hitscan(from: Vector3, to: Vector3, damage: float, opts: Dictionary = {}) -> Node:
	if not is_net_authority():
		return null
	var m: Node = get_projectile_fx_node()
	if m != null and m.has_method(&"hitscan"):
		return m.call(&"hitscan", self, from, to, damage, opts)
	return null


## Host: ground telegraph circle visible on all peers for duration seconds.
func telegraph_circle(center: Vector3, radius: float, duration: float, color: Color = Color(1.0, 0.15, 0.1)) -> void:
	if not is_net_authority():
		return
	var m: Node = get_projectile_fx_node()
	if m != null and m.has_method(&"telegraph_circle"):
		m.call(&"telegraph_circle", center, radius, duration, color)


## Host: line/beam telegraph (laser pointer, charge lane) visible on all peers.
func telegraph_line(from: Vector3, to: Vector3, duration: float, color: Color = Color(1.0, 0.1, 0.1), width: float = 0.05) -> void:
	if not is_net_authority():
		return
	var m: Node = get_projectile_fx_node()
	if m != null and m.has_method(&"telegraph_line"):
		m.call(&"telegraph_line", from, to, duration, color, width)


## Host: explosion FX on all peers + optional player AoE damage.
func explode_at(center: Vector3, radius: float, damage: float, dmg_type: StringName = &"explosive", color: Color = Color(1.0, 0.5, 0.15)) -> void:
	if not is_net_authority():
		return
	var m: Node = get_projectile_fx_node()
	if m != null and m.has_method(&"explosion"):
		m.call(&"explosion", center, radius, color)
	if damage > 0.0:
		damage_players_in_radius(center, radius, damage, dmg_type)

## Null/Object-safe truthiness (bool(null) / bool(Object) is an invalid constructor call in GDScript).
## is_dead may be a METHOD (PlayerController.is_dead()) or a property (enemies). Never read it as a Callable.
static func _node_is_dead(node: Object) -> bool:
	if node == null:
		return false
	if node.has_method(&"is_dead"):
		return _as_bool(node.call(&"is_dead"))
	if "is_dead" in node:
		var v: Variant = node.get("is_dead")
		if v is Callable:
			return false
		return _as_bool(v)
	return false


## Null/Object-safe truthiness (bool(null) / bool(Object) is an invalid constructor call in GDScript).
static func _as_bool(v: Variant) -> bool:
	match typeof(v):
		TYPE_NIL:
			return false
		TYPE_BOOL:
			return v
		TYPE_INT, TYPE_FLOAT:
			return v != 0
		TYPE_OBJECT:
			return is_instance_valid(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v) != "" and String(v) != "false"
	return true


## Spotlight Drone mark (+30% accuracy): returns a spread multiplier (<1 = tighter) for shots at `target`.
## Reads player metas spotlight_marked_until (seconds, Time ticks) / spotlight_accuracy_bonus set by PanopticonDrone.
func get_accuracy_spread_scale(target: Node) -> float:
	if target == null or not is_instance_valid(target) or not target.has_meta(&"spotlight_marked_until"):
		return 1.0
	var until: Variant = target.get_meta(&"spotlight_marked_until", 0.0)
	if not (until is float or until is int) or float(until) < Time.get_ticks_msec() * 0.001:
		return 1.0
	var bonus: Variant = target.get_meta(&"spotlight_accuracy_bonus", 0.3)
	var b: float = clampf(float(bonus) if (bonus is float or bonus is int) else 0.3, 0.0, 0.9)
	return 1.0 / (1.0 + b)


# ---- target scan throttle ------------------------------------------------------------
const ACQUIRE_INTERVAL_SEC: float = 0.2
var _acquire_cd: float = 0.0


func _cached_target_valid() -> bool:
	if not is_instance_valid(_current_target):
		return false
	var t: Node3D = _current_target
	if t == null or not is_instance_valid(t) or not t.is_inside_tree() or _node_is_dead(t):
		return false
	if t.is_in_group(&"player") and not t.is_in_group(_player_target_group()):
		return false
	if not is_iff_frenzied() and not is_player_faction() and t.is_in_group(&"in_safe_zone"):
		return false
	return true


# ---- BRITTLE shatter cooldown + boss BRITTLE (weapons_to_enemies_brittle_overwhelmed.md) ----
const BRITTLE_SHATTER_COOLDOWN_SEC: float = 4.0
const BOSS_BRITTLE_SPEED_SCALE: float = 0.5
const BOSS_BRITTLE_SHATTER_MULTIPLIER: float = 1.5
var _shatter_ready_at_ms: int = 0


## True when the next kinetic/railgun hit will shatter (BRITTLE and off the per-target cooldown).
func can_shatter() -> bool:
	return is_brittle_frozen() and Time.get_ticks_msec() >= _shatter_ready_at_ms


# ---- per-player aggro radius mult (weapons_to_enemies_aggro_mult.md) ----
func _aggro_radius_mult_for(p: Node) -> float:
	if p == null or not p.has_meta(&"pve_aggro_radius_mult"):
		return 1.0
	var v: Variant = p.get_meta(&"pve_aggro_radius_mult")
	if (v is float or v is int) and is_finite(float(v)):
		return clampf(float(v), 0.1, 2.0)
	return 1.0


# ---- kill plane: robots that fall through unstreamed terrain are removed (host) ----
const KILL_PLANE_Y: float = -120.0
var _fell_out: bool = false


func _fell_out_of_world() -> void:
	if is_boss:
		# Never free a boss here: BossEncounter/Match treat tree_exited as DEFEATED (free win). Recover it instead.
		var c: Variant = get(&"arena_center")
		var dest: Vector3 = (c as Vector3) if (c is Vector3 and (c as Vector3).is_finite()) else _last_safe_position
		if not dest.is_finite() or dest.y < KILL_PLANE_Y + 20.0:
			dest = Vector3.ZERO
		global_position = dest + Vector3.UP * 2.0
		velocity = Vector3.ZERO
		push_warning("EnemyBase: boss %s fell out of the world; recovered to %s." % [str(enemy_type), str(global_position)])
		return
	if _fell_out:
		return
	_fell_out = true
	push_warning("EnemyBase: %s fell out of the world at %s; despawning (no bounty)." % [str(enemy_type), str(global_position)])
	set_physics_process(false)
	queue_free()


# ---- sunk-in-ground recovery (host): >1.5 m below terrain height -> lift to terrain + 0.2 ----
static var _eb_osm_script: Script = null
static var _eb_osm_checked: bool = false
var _eb_unsink_cd: float = 0.0


func _eb_unsink_tick(dt: float) -> void:
	if not is_net_authority() or not is_inside_tree():
		return
	_eb_unsink_cd -= dt
	if _eb_unsink_cd > 0.0:
		return
	_eb_unsink_cd = 0.25 + randf() * 0.05
	if not _eb_osm_checked:
		_eb_osm_checked = true
		if ResourceLoader.exists("res://world/osm/OsmCampusLoader.gd"):
			var ls: Script = load("res://world/osm/OsmCampusLoader.gd") as Script
			if ls != null:
				for m: Dictionary in ls.get_script_method_list():
					if StringName(m.get("name", "")) == &"get_ground_height":
						_eb_osm_script = ls
						break
	if _eb_osm_script == null:
		return
	var gp: Vector3 = global_position
	var h: Variant = _eb_osm_script.call(&"get_ground_height", Vector2(gp.x, gp.z))
	if not (h is float or h is int) or not is_finite(float(h)):
		return
	var gh: float = float(h)
	if gp.y < gh - 1.5:
		global_position = Vector3(gp.x, gh + 0.2, gp.z)
		velocity.y = maxf(velocity.y, 0.0)
		_last_safe_position = global_position


# ---- streaming hold: no static ground within 80 m below -> suspend gravity (host) ----
var _ground_probe_cd: float = 0.0
var _ground_missing: bool = false


func _ground_missing_below(dt: float) -> bool:
	_ground_probe_cd -= dt
	if _ground_probe_cd > 0.0:
		return _ground_missing
	_ground_probe_cd = 0.5 + randf() * 0.2
	_ground_missing = false
	if not is_inside_tree():
		return false
	var w: World3D = get_world_3d()
	if w == null or w.direct_space_state == null:
		return false
	var from: Vector3 = global_position + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 81.0, 1)
	q.exclude = [get_rid()]
	_ground_missing = w.direct_space_state.intersect_ray(q).is_empty()
	return _ground_missing


# ==============================================================================
# AI polish + CPU budget (Enemies AI/FX worker). Host AI helpers + all-peer damage-state FX.
# ==============================================================================
const EB_LOD_NEAR_M: float = 40.0
const EB_LOD_FAR_M: float = 120.0
const EB_LOD_MID_THINK_SEC: float = 0.1
const EB_LOD_FAR_THINK_SEC: float = 0.5
const EB_LOD_FAR_MOVE_SEC: float = 0.1
## Mid-tier (40-120 m) host step rate: whole _eb_host_physics + move_and_slide at 30 Hz (AI still 10 Hz).
const EB_LOD_MID_TICK_SEC: float = 1.0 / 30.0
## Near-tier AI think interval (physics at 120 Hz -> think every other tick).
const EB_LOD_NEAR_THINK_SEC: float = 1.0 / 60.0
const EB_LOS_CACHE_MS: int = 200
const EB_SEP_CELL_M: float = 5.0
const EB_SEP_QUERY_SEC: float = 0.1
const EB_SEP_MAX_NEIGHBOURS: int = 6
const EB_SEP_DEFAULT_RADIUS: float = 2.2
## Per-type personal space (m): swarmers tight, big units wide. 0 = never separates (static / bosses).
const EB_SEP_RADII: Dictionary = {
	&"scooter": 1.5, &"delivery_bot": 1.8, &"spotlight_drone": 3.5, &"groundskeeper": 2.4, &"ta_bot": 2.8,
	&"sniper": 3.0, &"boiler_hound": 3.2, &"hotbox_mortar": 3.2, &"detour_dozer": 4.6, &"sentry": 0.0,
}
const EB_SEP_WEIGHTS: Dictionary = {
	&"scooter": 0.8, &"delivery_bot": 0.8, &"detour_dozer": 0.5, &"hotbox_mortar": 0.7, &"sniper": 0.8,
}
const EB_RP_ANGLES: Array[float] = [30.0, 55.0, 80.0, 110.0, 145.0]
const EB_RP_SWEEP_MAX_M: float = 14.0
const EB_RP_CHECK_SEC: float = 0.25
const EB_RP_STUCK_SAMPLE_SEC: float = 1.2
const EB_KIT_PATH: String = "res://entities/enemies/EnemyMeshKit.gd"
const EB_DMG_L1_RATIO: float = 0.6   # matches EnemyMeshKit.damage_level_for_ratio (level 1 at <= 0.6)
const EB_DMG_L2_RATIO: float = 0.3   # level 2 at <= 0.3


# ---- shared per-frame caches -------------------------------------------------
## One group scan per frame for ALL enemies: alive target players, the player target group, the robot
## candidate list (players + escort + decoys + robot_target + player-faction robots) and the enemies list.
static func _eb_frame_cache(tree: SceneTree) -> void:
	if tree == null:
		return
	var key: int = Engine.get_physics_frames() * 8192 + (Engine.get_process_frames() & 8191)
	if key == _eb_fc_key:
		var ok: bool = true
		for p: Variant in _eb_fc_players:
			if not is_instance_valid(p):
				ok = false
				break
		if ok:
			return
	_eb_fc_key = key
	var grp: StringName = &"player"
	var raw_players: Array[Node] = tree.get_nodes_in_group(&"player")
	for n: Node in raw_players:
		if "life_state" in n:
			grp = &"player_alive"
			break
	_eb_fc_player_group = grp
	var group_nodes: Array[Node] = raw_players if grp == &"player" else tree.get_nodes_in_group(grp)
	var players: Array[Node3D] = []
	for n2: Node in group_nodes:
		if not (n2 is Node3D) or not is_instance_valid(n2) or not (n2 as Node3D).is_inside_tree():
			continue
		if n2.has_method(&"is_alive") and not _as_bool(n2.call(&"is_alive")):
			continue
		players.append(n2 as Node3D)
	_eb_fc_players = players
	var enemies: Array[Node] = tree.get_nodes_in_group(&"enemies")
	_eb_fc_enemies = enemies
	var cands: Array[Node] = group_nodes.duplicate()
	cands.append_array(tree.get_nodes_in_group(&"escort_target"))
	cands.append_array(tree.get_nodes_in_group(&"player_faction_decoy"))
	cands.append_array(tree.get_nodes_in_group(&"robot_target"))
	for e: Node in enemies:
		if e is EnemyBase:
			if (e as EnemyBase).faction == &"player":
				cands.append(e)
		elif "faction" in e and e.get("faction") == &"player":
			cands.append(e)
	_eb_fc_robot_cands = cands


## Squared horizontal distance to the nearest alive player (INF when there are none).
func _eb_nearest_player_dist_sq() -> float:
	if not is_inside_tree():
		return INF
	_eb_frame_cache(get_tree())
	var my: Vector3 = global_position
	var best: float = INF
	for p: Variant in _eb_fc_players:
		if not is_instance_valid(p):
			continue
		var pp: Vector3 = (p as Node3D).global_position
		var d: float = (pp.x - my.x) * (pp.x - my.x) + (pp.z - my.z) * (pp.z - my.z)
		if d < best:
			best = d
	return best


# ---- CPU LOD -----------------------------------------------------------------
func _eb_update_lod(dt: float) -> void:
	_eb_lod_cd -= dt
	if _eb_lod_cd > 0.0:
		return
	_eb_lod_cd = 0.25 + float(get_instance_id() % 11) * 0.01
	var tier: int = 0
	var d_sq: float = _eb_nearest_player_dist_sq()
	if d_sq == INF:
		tier = 0  # no players (tests / tools): keep full fidelity
	elif d_sq > EB_LOD_FAR_M * EB_LOD_FAR_M:
		tier = 2
	elif d_sq > EB_LOD_NEAR_M * EB_LOD_NEAR_M:
		tier = 1
	if tier > 0 and _recently_damaged_timer > 0.0:
		tier = mini(tier, 1)  # being shot from range: respond at 10 Hz at least
	if tier > 0 and is_instance_valid(_current_target):
		var tp: Vector3 = _current_target.global_position
		if tp.distance_squared_to(global_position) < EB_LOD_NEAR_M * EB_LOD_NEAR_M:
			tier = 0  # engaging a decoy / vehicle / robot nearby
	if tier != _eb_lod_tier:
		if tier > 0:
			# Phase-stagger the reduced-rate think steps across instances.
			var iv: float = EB_LOD_MID_THINK_SEC if tier == 1 else EB_LOD_FAR_THINK_SEC
			_eb_lod_accum = iv * float(get_instance_id() % 97) / 97.0
		if tier < 2:
			_eb_asleep = false
		_eb_lod_tier = tier


## Current LOD tier (0 full, 1 mid 10 Hz, 2 far 2 Hz) and whether the unit is asleep (far + idle).
func get_ai_lod_tier() -> int:
	return _eb_lod_tier


func is_ai_asleep() -> bool:
	return _eb_asleep and _eb_lod_tier >= 2


## Public (subclasses): host-side cosmetic step throttled by the AI LOD tier. Call from a host
## _physics_process instead of animating every tick: returns the summed delta when the visual should
## update this tick (every tick < 40 m, 30 Hz mid, 10 Hz far / asleep), else 0.0.
func eb_visual_step(delta: float) -> float:
	_eb_vis_accum += delta if is_finite(delta) else 0.0
	if _eb_lod_tier > 0 and not is_dead and eb_ai_lod_enabled and not is_boss:
		var iv: float = EB_LOD_MID_TICK_SEC if _eb_lod_tier == 1 else EB_LOD_FAR_MOVE_SEC
		if _eb_vis_accum + 1e-5 < iv:
			return 0.0
	var out: float = minf(_eb_vis_accum, 0.25)
	_eb_vis_accum = 0.0
	return out


# ---- separation (boids) --------------------------------------------------------
func _eb_sep_radius_resolved() -> float:
	if eb_sep_radius < 0.0:
		var r: float = EB_SEP_DEFAULT_RADIUS
		var w: float = 1.0
		if is_boss:
			r = 0.0
		else:
			var rid: StringName = get_registry_id()
			var found: bool = false
			if EB_SEP_RADII.has(rid):
				r = float(EB_SEP_RADII[rid])
				found = true
			else:
				var et: String = String(enemy_type).to_lower()
				for k: StringName in EB_SEP_RADII:
					if et.contains(String(k)):
						r = float(EB_SEP_RADII[k])
						rid = k
						found = true
						break
			if found and EB_SEP_WEIGHTS.has(rid):
				w = float(EB_SEP_WEIGHTS[rid])
		eb_sep_radius = r
		if eb_sep_weight < 0.0:
			eb_sep_weight = w
	return eb_sep_radius


static func _eb_sep_grid_refresh(tree: SceneTree) -> void:
	var pf: int = Engine.get_physics_frames()
	if pf >= _eb_sep_grid_frame and pf - _eb_sep_grid_frame < 12:
		return
	_eb_sep_grid_frame = pf
	_eb_sep_grid.clear()
	_eb_frame_cache(tree)
	for n: Node in _eb_fc_enemies:
		if not (n is EnemyBase) or not is_instance_valid(n):
			continue
		var e: EnemyBase = n as EnemyBase
		if e.is_dead or not e.is_inside_tree():
			continue
		var p: Vector3 = e.global_position
		var cell := Vector2i(floori(p.x / EB_SEP_CELL_M), floori(p.z / EB_SEP_CELL_M))
		var arr: Variant = _eb_sep_grid.get(cell)
		if arr == null:
			_eb_sep_grid[cell] = [e]
		else:
			(arr as Array).append(e)


## Public (subclasses): alive enemies (EnemyBase) within radius of pos, from the shared spatial hash
## (membership refreshed <= every 12 physics frames, positions read live). No group scan, no per-call
## allocation when you pass your own cached `out` array (it is cleared first). Excludes `exclude`.
func eb_nearby_enemies(pos: Vector3, radius: float, out: Array, exclude: Node = null) -> Array:
	out.clear()
	if not is_inside_tree():
		return out
	_eb_sep_grid_refresh(get_tree())
	var reach: int = maxi(1, ceili(radius / EB_SEP_CELL_M))
	var cx: int = floori(pos.x / EB_SEP_CELL_M)
	var cz: int = floori(pos.z / EB_SEP_CELL_M)
	var r2: float = radius * radius
	for dx: int in range(-reach, reach + 1):
		for dz: int in range(-reach, reach + 1):
			var arr: Variant = _eb_sep_grid.get(Vector2i(cx + dx, cz + dz))
			if arr == null:
				continue
			for o: Variant in (arr as Array):
				if o == exclude or not is_instance_valid(o) or (o as EnemyBase).is_dead:
					continue
				var op: Vector3 = (o as Node3D).global_position
				if (op.x - pos.x) * (op.x - pos.x) + (op.z - pos.z) * (op.z - pos.z) <= r2:
					out.append(o)
	return out


## Public (subclasses): shared per-frame lists, one group scan per frame for every robot. Read-only.
static func frame_enemies(tree: SceneTree) -> Array[Node]:
	_eb_frame_cache(tree)
	return _eb_fc_enemies


static func frame_players(tree: SceneTree) -> Array[Node3D]:
	_eb_frame_cache(tree)
	return _eb_fc_players


## Robot-candidate list (players + escort + decoys + robot_target + player-faction robots), per frame.
static func frame_robot_candidates(tree: SceneTree) -> Array[Node]:
	_eb_frame_cache(tree)
	return _eb_fc_robot_cands


func _eb_compute_separation() -> void:
	_eb_sep_push = Vector3.ZERO
	var r_me: float = _eb_sep_radius_resolved()
	if r_me <= 0.0 or not is_inside_tree():
		return
	_eb_sep_grid_refresh(get_tree())
	var my: Vector3 = global_position
	var cx: int = floori(my.x / EB_SEP_CELL_M)
	var cz: int = floori(my.z / EB_SEP_CELL_M)
	var push := Vector3.ZERO
	var count: int = 0
	for dx: int in range(-1, 2):
		for dz: int in range(-1, 2):
			var arr: Variant = _eb_sep_grid.get(Vector2i(cx + dx, cz + dz))
			if arr == null:
				continue
			for o: Variant in (arr as Array):
				if count >= EB_SEP_MAX_NEIGHBOURS:
					break
				if o == self or not is_instance_valid(o):
					continue
				var e: EnemyBase = o as EnemyBase
				if e.is_dead:
					continue
				var r: float = maxf(r_me, e._eb_sep_radius_resolved())
				var op: Vector3 = e.global_position
				var ox: float = my.x - op.x
				var oz: float = my.z - op.z
				var d2: float = ox * ox + oz * oz
				if d2 >= r * r:
					continue
				var d: float = sqrt(d2)
				if d < 0.05:
					# Exactly stacked: deterministic split direction from the instance-id pair.
					var a: float = float((get_instance_id() * 7919 + e.get_instance_id()) % 628) * 0.01
					ox = cos(a)
					oz = sin(a)
					d = 0.05
				else:
					ox /= d
					oz /= d
				push += Vector3(ox, 0.0, oz) * (1.0 - d / r)
				count += 1
	if push.length_squared() > 2.25:
		push = push.normalized() * 1.5
	_eb_sep_push = push


func _eb_tick_separation(dt: float) -> void:
	_eb_sep_cd -= dt
	if _eb_sep_cd <= 0.0:
		var first: bool = _eb_sep_cd < -0.5
		_eb_sep_cd = EB_SEP_QUERY_SEC * (randf() if first else 1.0)
		_eb_compute_separation()
	if eb_sep_weight <= 0.0 and eb_sep_weight > -0.5:
		_eb_sep_vel = Vector3.ZERO
		return
	var spd: float = get_effective_move_speed()
	var want: Vector3 = _eb_sep_push * maxf(eb_sep_weight, 0.0) * spd * 0.75
	var cap: float = spd * 0.8
	if want.length_squared() > cap * cap:
		want = want.normalized() * cap
	_eb_sep_vel = _eb_sep_vel.lerp(want, clampf(8.0 * dt, 0.0, 1.0))


# ---- re-path (navmesh or probe detours) ----------------------------------------
func _eb_body_radius() -> float:
	if _eb_body_r > 0.0:
		return _eb_body_r
	var r: float = 0.45
	for c: Node in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
			var s: Shape3D = (c as CollisionShape3D).shape
			if s is CapsuleShape3D:
				r = (s as CapsuleShape3D).radius
			elif s is CylinderShape3D:
				r = (s as CylinderShape3D).radius
			elif s is SphereShape3D:
				r = (s as SphereShape3D).radius
			elif s is BoxShape3D:
				r = maxf((s as BoxShape3D).size.x, (s as BoxShape3D).size.z) * 0.5
			break
	_eb_body_r = clampf(r, 0.2, 3.0)
	return _eb_body_r


## Sphere sweep a->b (horizontal for ground units) against world / vehicles / props; true when nothing blocks.
func _eb_sweep_clear(a: Vector3, b: Vector3, target_node: Node = null) -> bool:
	if not is_inside_tree():
		return true
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true
	var r: float = minf(_eb_body_radius(), 1.0) * 0.9
	if _eb_sweep_q == null:
		_eb_sweep_shape = SphereShape3D.new()
		_eb_sweep_q = PhysicsShapeQueryParameters3D.new()
		_eb_sweep_q.shape = _eb_sweep_shape
		_eb_sweep_q.collide_with_areas = false
		_eb_sweep_q.collide_with_bodies = true
	_eb_sweep_shape.radius = r
	var h: Vector3 = Vector3(0.0, r + 0.35, 0.0) if use_gravity else Vector3.ZERO
	var from: Vector3 = a + h
	var motion: Vector3 = (b + h) - from
	if use_gravity:
		motion.y = 0.0
	var mlen: float = motion.length()
	if mlen < 0.05:
		return true
	if mlen > EB_RP_SWEEP_MAX_M:
		motion = motion / mlen * EB_RP_SWEEP_MAX_M
	var excl: Array[RID] = [get_rid()]
	if target_node != null:
		_eb_collect_rids(target_node, excl, 0)
	_eb_sweep_q.transform = Transform3D(Basis.IDENTITY, from)
	_eb_sweep_q.motion = motion
	_eb_sweep_q.collision_mask = PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.VEHICLES | PhysicsLayersScript.DYNAMIC_PROPS
	_eb_sweep_q.exclude = excl
	var prof_s0: int = Time.get_ticks_usec() if eb_prof_on else 0
	var res: PackedFloat32Array = w3d.direct_space_state.cast_motion(_eb_sweep_q)
	if eb_prof_on:
		_eb_prof_add(&"sweep", prof_s0)
	return res.size() < 1 or res[0] >= 0.999


func _eb_ground_at(p: Vector3) -> bool:
	var w3d: World3D = get_world_3d()
	if w3d == null or w3d.direct_space_state == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 2.5, PhysicsLayersScript.WORLD_STATIC, [get_rid()])
	return not w3d.direct_space_state.intersect_ray(q).is_empty()


func _eb_nav_path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var empty := PackedVector3Array()
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return empty
	var map: RID = w3d.navigation_map
	if not map.is_valid() or NavigationServer3D.map_get_iteration_id(map) == 0:
		return empty
	if NavigationServer3D.map_get_regions(map).is_empty():
		return empty
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, a, b, true)
	if path.size() < 2 or path[path.size() - 1].distance_to(b) > 4.0:
		return empty
	return path


static func _eb_flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Host helper: next point to steer at on the way to target_pos. Returns target_pos itself while the direct
## path is clear. When a sphere sweep says the way is blocked (or the unit made < 20% of expected progress
## over EB_RP_STUCK_SAMPLE_SEC) it plans a detour: NavigationServer3D path if the world has a baked navmesh,
## else the best of left/right probe waypoints (fan of angles, each sweep-checked + ground-checked).
## Cheap: sweeps at <= 4 Hz per unit, a plan only when blocked.
func _repath_toward(target_pos: Vector3, dt: float = 0.0, target_node: Node = null) -> Vector3:
	if not is_inside_tree() or not target_pos.is_finite():
		return target_pos
	var now_ms: int = Time.get_ticks_msec()
	var my: Vector3 = global_position
	if dt <= 0.0:
		dt = get_physics_process_delta_time()
	_eb_rp_frame = Engine.get_physics_frames()
	var was_active: bool = now_ms - _eb_rp_last_ms < 700
	_eb_rp_last_ms = now_ms
	if not was_active or (_eb_rp_target.is_finite() and _eb_rp_target.distance_squared_to(target_pos) > 64.0):
		_eb_rp_sample_t = 0.0
		_eb_rp_sample_pos = my
		_eb_rp_check_cd = 0.0
		_eb_rp_stuck = false
		_eb_rp_path = PackedVector3Array()
	_eb_rp_target = target_pos
	# Stuck detection.
	_eb_rp_sample_t += dt
	if _eb_rp_sample_t >= EB_RP_STUCK_SAMPLE_SEC:
		var moved: float = _eb_flat_dist(my, _eb_rp_sample_pos)
		var expected: float = get_effective_move_speed() * _eb_rp_sample_t
		var far: bool = _eb_flat_dist(my, target_pos) > maxf(preferred_range, 2.0) + 1.0
		_eb_rp_stuck = far and expected > 0.5 and moved < expected * 0.2
		_eb_rp_sample_t = 0.0
		_eb_rp_sample_pos = my
		if _eb_rp_stuck:
			_eb_rp_check_cd = 0.0
			_eb_rp_path = PackedVector3Array()
	# Follow the current detour.
	if not _eb_rp_path.is_empty():
		_eb_rp_wp_t += dt
		var wp: Vector3 = _eb_rp_path[_eb_rp_idx]
		var reach: float = maxf(1.2, _eb_body_radius() * 1.5)
		if _eb_flat_dist(my, wp) < reach or _eb_rp_wp_t > 3.0:
			_eb_rp_idx += 1
			_eb_rp_wp_t = 0.0
			if _eb_rp_idx >= _eb_rp_path.size():
				_eb_rp_path = PackedVector3Array()
				_eb_rp_check_cd = 0.0
			else:
				return _eb_rp_path[_eb_rp_idx]
		else:
			_eb_rp_check_cd -= dt
			if _eb_rp_check_cd <= 0.0:
				_eb_rp_check_cd = EB_RP_CHECK_SEC
				if _eb_sweep_clear(my, target_pos, target_node) and _eb_flat_dist(my, target_pos) < EB_RP_SWEEP_MAX_M:
					_eb_rp_path = PackedVector3Array()
					return target_pos
			return wp
	_eb_rp_check_cd -= dt
	if _eb_rp_check_cd > 0.0 and not _eb_rp_stuck:
		return target_pos
	_eb_rp_check_cd = EB_RP_CHECK_SEC
	var blocked: bool = _eb_rp_stuck or not _eb_sweep_clear(my, target_pos, target_node)
	_eb_rp_stuck = false
	if not blocked:
		return target_pos
	_eb_rp_plan(my, target_pos, target_node)
	if _eb_rp_path.is_empty():
		return target_pos
	_eb_rp_idx = 0
	_eb_rp_wp_t = 0.0
	return _eb_rp_path[0]


func _eb_rp_plan(my: Vector3, target_pos: Vector3, target_node: Node) -> void:
	_eb_rp_path = PackedVector3Array()
	var nav: PackedVector3Array = _eb_nav_path(my, target_pos)
	if nav.size() >= 2:
		for i: int in range(1, nav.size()):
			if _eb_flat_dist(nav[i], my) > 1.0 or i == nav.size() - 1:
				_eb_rp_path.append(nav[i])
		if not _eb_rp_path.is_empty():
			return
	var to := Vector3(target_pos.x - my.x, 0.0, target_pos.z - my.z)
	var dist: float = to.length()
	if dist < 0.1:
		return
	var fwd: Vector3 = to / dist
	var r: float = _eb_body_radius()
	var plen: float = clampf(dist, 3.0, 4.0 + 3.0 * r)
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _eb_rp_side_ms > 4000:
		_eb_rp_side = 0.0
	var best_score: float = INF
	var best := Vector3.INF
	var best_side: float = 0.0
	for ang: float in EB_RP_ANGLES:
		for side: float in [-1.0, 1.0]:
			var dir: Vector3 = fwd.rotated(Vector3.UP, deg_to_rad(ang) * side)
			var p: Vector3 = my + dir * plen
			if not _eb_sweep_clear(my, p, null):
				continue
			if use_gravity and not _eb_ground_at(p):
				continue
			var score: float = ang
			if _eb_sweep_clear(p, target_pos, target_node):
				score -= 200.0
			if side == _eb_rp_side:
				score -= 40.0
			if score < best_score:
				best_score = score
				best = p
				best_side = side
		if best_score < -100.0:
			break
	if best.is_finite():
		_eb_rp_side = best_side
		_eb_rp_side_ms = now_ms
		_eb_rp_path.append(best)


## Generic ground chasers: after _ai_tick, bend a velocity that heads into a blocked path toward a detour.
func _eb_generic_repath(dt: float, target: Node3D) -> void:
	if (
		not eb_auto_repath
		or is_boss
		or move_speed <= 0.5
		or not is_instance_valid(target)
		or _eb_rp_frame == Engine.get_physics_frames()
		or not (ai_state == AIState.CHASE or ai_state == AIState.IDLE or ai_state == AIState.PATROL)
	):
		return
	var my: Vector3 = global_position
	var tp: Vector3 = target.global_position
	var to := Vector2(tp.x - my.x, tp.z - my.z)
	var hv := Vector2(velocity.x, velocity.z)
	if hv.length_squared() < 0.0025 or to.length() < maxf(preferred_range, 2.0) + 1.0 or hv.dot(to) <= 0.0:
		return
	var wp: Vector3 = _repath_toward(tp, dt, target)
	if wp.is_equal_approx(tp):
		return
	var dir := Vector2(wp.x - my.x, wp.z - my.z)
	if dir.length_squared() < 1e-4:
		return
	dir = dir.normalized()
	var spd: float = maxf(hv.length(), get_effective_move_speed() * 0.7)
	velocity.x = dir.x * spd
	velocity.z = dir.y * spd


# ---- damage states (all peers, from replicated hp ratio) -----------------------
static func _eb_kit() -> Script:
	if not _eb_kit_tried:
		_eb_kit_tried = true
		if ResourceLoader.exists(EB_KIT_PATH):
			var s: Variant = load(EB_KIT_PATH)
			if s is Script:
				for m: Dictionary in (s as Script).get_script_method_list():
					if String(m.get("name", "")) == "damage_level_for_ratio":
						_eb_kit_has_ratio = true
				for m: Dictionary in (s as Script).get_script_method_list():
					if String(m.get("name", "")) == "add_damage_rig":
						_eb_kit_script = s as Script
						break
	return _eb_kit_script


func _eb_visual_height() -> float:
	if _eb_vis_h > 0.0:
		return _eb_vis_h
	var h: float = 1.6
	for c: Node in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape != null:
			var s: Shape3D = (c as CollisionShape3D).shape
			var cy: float = (c as CollisionShape3D).position.y
			if s is CapsuleShape3D:
				h = cy + (s as CapsuleShape3D).height * 0.5
			elif s is BoxShape3D:
				h = cy + (s as BoxShape3D).size.y * 0.5
			elif s is SphereShape3D:
				h = cy + (s as SphereShape3D).radius
			elif s is CylinderShape3D:
				h = cy + (s as CylinderShape3D).height * 0.5
			break
	_eb_vis_h = clampf(h * 0.8, 0.5, 14.0)
	return _eb_vis_h


func _eb_damage_level_for(r: float) -> int:
	if is_dead or max_hp <= 0.0 or hp <= 0.0:
		return 0
	var kit: Script = _eb_kit()
	if kit != null and _eb_kit_has_ratio:
		return int(kit.call(&"damage_level_for_ratio", r))
	if r <= EB_DMG_L2_RATIO:
		return 2
	if r <= EB_DMG_L1_RATIO:
		return 1
	return 0


## Kit rig level: uses EnemyMeshKit.damage_level_for_ratio (0.6 / 0.3) so the central drive agrees with
## robots that drive their own "DamageRig" (no tug-of-war). Dead: keep the current level (smoking wreck).
func _eb_rig_level_for(r: float, fallback: int) -> int:
	if is_dead or max_hp <= 0.0 or hp <= 0.0:
		return _eb_dmg_rig_lvl
	var kit: Script = _eb_kit()
	if kit != null and _eb_kit_has_ratio:
		return int(kit.call(&"damage_level_for_ratio", r))
	return fallback


func get_damage_fx_level() -> int:
	return _eb_dmg_level


func _eb_tick_damage_fx(dt: float) -> void:
	_eb_dmg_cd -= dt
	if _eb_dmg_cd <= 0.0:
		_eb_dmg_cd = 0.25
		var r: float = get_hp_ratio()
		var lvl: int = _eb_damage_level_for(r)
		var rl: int = _eb_rig_level_for(r, lvl)
		if lvl != _eb_dmg_level or rl != _eb_dmg_rig_lvl:
			_eb_set_damage_level(lvl, rl)
	if _eb_dmg_level <= 0:
		return
	var size_k: float = clampf(_eb_visual_height() / 1.3, 1.0, 5.0) if is_boss else 1.0
	# Intermittent spark bursts (heavier below 25%).
	_eb_dmg_spark_cd -= dt
	if _eb_dmg_spark_cd <= 0.0:
		_eb_dmg_spark_cd = randf_range(1.5, 3.0) if _eb_dmg_level == 1 else randf_range(0.7, 1.4)
		if is_instance_valid(_eb_dmg_sparks):
			var h: float = _eb_visual_height()
			_eb_dmg_sparks.position = Vector3(randf_range(-0.3, 0.3) * size_k, h * randf_range(0.55, 0.95), randf_range(-0.3, 0.3) * size_k)
			if _eb_dmg_sparks.has_method(&"restart"):
				_eb_dmg_sparks.call(&"restart")
		if is_instance_valid(_eb_dmg_smoke) and _eb_dmg_level >= 2 and _eb_dmg_smoke.has_method(&"restart"):
			_eb_dmg_smoke.call(&"restart")
	# Emissive eye flicker.
	if not _eb_dmg_eyes_scanned:
		_eb_dmg_eyes_scanned = true
		_eb_collect_eyes(visual_root if is_instance_valid(visual_root) else self, 0)
	if not _eb_dmg_eyes.is_empty():
		if _eb_dmg_flicker_t > 0.0:
			_eb_dmg_flicker_t -= dt
			if _eb_dmg_flicker_t <= 0.0:
				_eb_set_eyes_visible(true)
		else:
			_eb_dmg_flicker_cd -= dt
			if _eb_dmg_flicker_cd <= 0.0:
				_eb_dmg_flicker_cd = randf_range(0.5, 2.0) if _eb_dmg_level == 1 else randf_range(0.25, 1.0)
				_eb_dmg_flicker_t = randf_range(0.05, 0.16)
				_eb_set_eyes_visible(false)
	# Limp / jitter offset on the visual below 25% (additive, removed on recover / death).
	if _eb_dmg_level >= 2 and is_instance_valid(visual_root):
		_eb_dmg_jitter_t += dt
		var t: float = _eb_dmg_jitter_t
		var limp: float = sin(t * 6.5)
		var amp: float = 0.012 * (1.0 if not is_boss else minf(size_k, 3.0))
		var off := Vector3(sin(t * 23.0) * amp, -absf(limp) * 0.035 * (1.0 if not is_boss else 0.5 * size_k), sin(t * 31.0 + 1.3) * amp)
		var rot: float = limp * deg_to_rad(3.0 if not is_boss else 1.0)
		visual_root.position += off - _eb_dmg_jitter
		visual_root.rotation.z += rot - _eb_dmg_jitter_rot
		_eb_dmg_jitter = off
		_eb_dmg_jitter_rot = rot
	elif _eb_dmg_jitter != Vector3.ZERO or _eb_dmg_jitter_rot != 0.0:
		_eb_clear_jitter()


func _eb_set_damage_level(lvl: int, rig_lvl: int = -1) -> void:
	if rig_lvl < 0:
		rig_lvl = lvl
	_eb_dmg_level = lvl
	if (lvl > 0 or rig_lvl > 0) and _eb_dmg_rigs.is_empty() and _eb_dmg_sparks == null:
		_eb_build_damage_fx()
	var kit: Script = _eb_kit()
	if rig_lvl != _eb_dmg_rig_lvl or rig_lvl == 0:
		_eb_dmg_rig_lvl = rig_lvl
		for rig: Node3D in _eb_dmg_rigs:
			# Subclasses that drive their own rig set meta "rig_driven_locally" (on self or the rig).
			if is_instance_valid(rig) and kit != null and not has_meta(&"rig_driven_locally") \
					and not rig.has_meta(&"rig_driven_locally"):
				kit.call(&"set_damage_level", rig, rig_lvl)
		_eb_set_heavy_smoke(rig_lvl >= 2)
	if lvl == 0:
		_eb_set_eyes_visible(true)
		_eb_dmg_flicker_t = 0.0
		_eb_clear_jitter()
	else:
		_eb_dmg_spark_cd = minf(_eb_dmg_spark_cd, 0.05)  # burst right away on each rise


## Lazily built on the first level rise: kit DamageRig(s) (robot workers may pre-attach one as "DamageRig"),
## one cached one-shot spark burst (restarted), and a smoke-puff fallback when the kit is unavailable.
func _eb_build_damage_fx() -> void:
	var host_node: Node3D = visual_root if is_instance_valid(visual_root) else self
	var h: float = _eb_visual_height()
	var size_k: float = clampf(h / 1.3, 1.0, 5.0) if is_boss else 1.0
	var existing: Node = host_node.find_child("DamageRig", true, false)
	if existing is Node3D:
		_eb_dmg_rigs.append(existing as Node3D)
	var kit: Script = _eb_kit()
	if kit != null:
		if _eb_dmg_rigs.is_empty():
			var rig: Variant = kit.call(&"add_damage_rig", host_node, h, 0.3 * size_k)
			if rig is Node3D:
				_eb_dmg_rigs.append(rig as Node3D)
				if is_boss:
					(rig as Node3D).scale = Vector3.ONE * size_k
		if is_boss:
			for i: int in 2:
				var extra: Variant = kit.call(&"add_damage_rig", host_node, h * (0.55 + 0.2 * float(i)), 0.25 * size_k)
				if extra is Node3D:
					var en: Node3D = extra as Node3D
					en.name = "EBDamageRig%d" % i
					en.position.x += (-1.0 if i == 0 else 1.0) * 0.3 * h
					en.scale = Vector3.ONE * size_k * 0.8
					_eb_dmg_rigs.append(en)
	var fx_script: Script = load("res://entities/enemies/EnemyFX.gd") as Script
	if fx_script != null:
		var sp: Variant = fx_script.call(&"make_spark_burst", 10 if not is_boss else 18, Color(1.0, 0.75, 0.35), 6.0 * sqrt(size_k))
		if sp is Node3D:
			_eb_dmg_sparks = sp as Node3D
			_eb_dmg_sparks.name = "EBDamageSparks"
			_eb_dmg_sparks.scale = Vector3.ONE * size_k
			host_node.add_child(_eb_dmg_sparks)
		if _eb_dmg_rigs.is_empty():
			var sm: Variant = fx_script.call(&"make_smoke_puff", 6, 0.5 * size_k, 1.6)
			if sm is Node3D:
				_eb_dmg_smoke = sm as Node3D
				_eb_dmg_smoke.name = "EBDamageSmoke"
				_eb_dmg_smoke.position = Vector3(0.0, h, 0.0)
				host_node.add_child(_eb_dmg_smoke)


func _eb_collect_eyes(n: Node, depth: int) -> void:
	if depth > 6 or _eb_dmg_eyes.size() >= 8:
		return
	for c: Node in n.get_children():
		if c is Node3D and String(c.name).contains("Eye") and (c as Node3D).visible:
			_eb_dmg_eyes.append(c as Node3D)
			if _eb_dmg_eyes.size() >= 8:
				return
		else:
			_eb_collect_eyes(c, depth + 1)


func _eb_set_eyes_visible(v: bool) -> void:
	for e: Variant in _eb_dmg_eyes:
		if is_instance_valid(e):
			(e as Node3D).visible = v


func _eb_clear_jitter() -> void:
	if is_instance_valid(visual_root):
		visual_root.position -= _eb_dmg_jitter
		visual_root.rotation.z -= _eb_dmg_jitter_rot
	_eb_dmg_jitter = Vector3.ZERO
	_eb_dmg_jitter_rot = 0.0


## Death / despawn: stop smoke + sparks, restore eyes, remove the limp offset (before death pose capture).
func _eb_dmg_reset() -> void:
	if _eb_dmg_level == 0 and _eb_dmg_jitter == Vector3.ZERO and _eb_dmg_jitter_rot == 0.0:
		return
	# Dead: sparks / flicker / limp stop, but the rig keeps smoking (matches robots that drive their own rig).
	_eb_set_damage_level(0, _eb_dmg_rig_lvl if is_dead else 0)


## Low-HP (level 2) heavy smoke column layered on top of the kit rig so it reads in daylight: darker, denser,
## bigger puffs. Lazily created at the first level-2 rise (one GPUParticles3D per unit), toggled afterwards.
static var _eb_hsmoke_pm: ParticleProcessMaterial = null
static var _eb_hsmoke_mesh: QuadMesh = null
var _eb_dmg_hsmoke: GPUParticles3D = null


func _eb_set_heavy_smoke(on: bool) -> void:
	if not on:
		if is_instance_valid(_eb_dmg_hsmoke):
			_eb_dmg_hsmoke.emitting = false
		return
	if not is_instance_valid(_eb_dmg_hsmoke):
		var host_node: Node3D = visual_root if is_instance_valid(visual_root) else self
		var h: float = _eb_visual_height()
		var size_k: float = clampf(h / 1.3, 1.0, 5.0) if is_boss else 1.0
		var p := GPUParticles3D.new()
		p.name = "EBHeavySmoke"
		p.amount = 22 if not is_boss else 36
		p.lifetime = 2.6
		p.randomness = 0.35
		p.local_coords = false
		p.emitting = false
		p.process_material = _eb_heavy_smoke_pm()
		p.draw_pass_1 = _eb_heavy_smoke_mesh()
		p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 10, 8))
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.position = Vector3(0.0, h * 0.85, 0.0)
		p.scale = Vector3.ONE * size_k
		host_node.add_child(p)
		_eb_dmg_hsmoke = p
	_eb_dmg_hsmoke.visible = true
	_eb_dmg_hsmoke.emitting = true


static func _eb_heavy_smoke_pm() -> ParticleProcessMaterial:
	if _eb_hsmoke_pm != null:
		return _eb_hsmoke_pm
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 18.0
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 1.7
	pm.gravity = Vector3(0.25, 0.6, 0.0)   # slight drift so the column leans
	pm.damping_min = 0.2
	pm.damping_max = 0.5
	pm.scale_min = 0.8
	pm.scale_max = 1.25
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.45))
	sc.add_point(Vector2(1, 2.4))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	var base := Color(0.07, 0.065, 0.06)
	g.set_color(0, Color(base, 0.0))
	g.set_color(1, Color(0.3, 0.3, 0.3, 0.0))
	g.add_point(0.08, Color(base, 0.92))
	g.add_point(0.45, Color(0.16, 0.155, 0.15, 0.7))
	g.add_point(0.8, Color(0.26, 0.26, 0.26, 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_eb_hsmoke_pm = pm
	return pm


static func _eb_heavy_smoke_mesh() -> QuadMesh:
	if _eb_hsmoke_mesh != null:
		return _eb_hsmoke_mesh
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	var gr := Gradient.new()
	gr.set_color(0, Color(1, 1, 1, 1))
	gr.set_color(1, Color(1, 1, 1, 0))
	gr.add_point(0.55, Color(1, 1, 1, 0.75))
	var tex := GradientTexture2D.new()
	tex.gradient = gr
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	m.albedo_texture = tex
	q.material = m
	_eb_hsmoke_mesh = q
	return q
