class_name PanopticonEyeController
extends Node3D
## Bell Tower Panopticon LIDAR Eye, Volumetric Searchlight Cone & Curse Protocol Controller
## (Milestone M4A-1).
## Owns the dual-mount (0, 52, 0) sweeping LIDAR SpotLight3D + soft Fresnel volumetric shaft,
## Jolt MASK_LOS_OCCLUSION (0x07) raycasting with upper Bell Tower self-occlusion exclusion,
## Engineering Fountain 55m Cryo-Fog & -12m Steam Tunnel spatial occlusion, 2.2s Optical Lock
## (+90/s Heat), Under-Arch Curse Protocol (5-star / 1000 Heat + 132 dB outward knockback,
## cleanly disabled in M06 DESCEND_INTO_NEXUS & Endings A/B), and 4 Ceramic Resonance Couplers
## (45.0s Free-Roam stun with automatic coupler reset).

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const VOLUMETRIC_BEAM_SHADER_PATH: String = "res://shaders/volumetric_beam.gdshader"
const GLOBAL_PANOPTICON_ORIGIN_PARAM: StringName = &"global_panopticon_origin"
const GLOBAL_PANOPTICON_ORIGIN_NAME: String = "global_panopticon_origin"

const EYE_MOUNT_HEIGHT_M: float = 52.0
const EYE_HIGH_MOUNT_THRESHOLD_Y: float = 20.0

const CONE_RANGE_M: float = 180.0
const CONE_HALF_ANGLE_DEG: float = 18.0
const BASE_SWEEP_SPEED_DEG: float = 18.0
const ALERT_SWEEP_SPEED_DEG: float = 36.0
const DEFAULT_BEAM_PITCH_DEG: float = 17.0

const LOCK_TIME_SEC: float = 2.25
const LOCK_DECAY_RATE: float = 1.25
const LOCK_HEAT_PER_SEC: float = 90.0
const LIVE_CALM_LOCK_BONUS_SEC: float = 1.15

const COUPLER_COUNT: int = 4
const COUPLER_STUN_DURATION_SEC: float = 45.0
const COUPLER_MATCH_RADIUS_M: float = 6.0

const CRYO_FOG_CENTER: Vector3 = SchemasScript.POS_ENGINEERING_FOUNTAIN
const CRYO_FOG_RADIUS_M: float = 55.0
const CRYO_FOG_MIN_Y: float = -2.0
const CRYO_FOG_MAX_Y: float = 10.0
const STEAM_TUNNEL_MAX_Y: float = -6.0

const UNDER_ARCH_HALF_EXTENT_XZ: float = 3.6
const UNDER_ARCH_MIN_Y: float = -0.5
const UNDER_ARCH_MAX_Y: float = 5.8
const CURSE_KNOCKBACK_SPEED_HORIZ: float = 18.0
const CURSE_KNOCKBACK_SPEED_UP: float = 5.5
const CURSE_KNOCKBACK_MAX_SPEED: float = 60.0
const CURSE_RIGIDBODY_IMPULSE_HORIZ: float = 16.0
const CURSE_RIGIDBODY_IMPULSE_UP: float = 3.5
const CURSE_AUDIO_COOLDOWN_SEC: float = 2.5

const BEAM_FRUSTUM_START_Z: float = -0.75
const BEAM_FRUSTUM_LENGTH: float = 149.25
const BEAM_FRUSTUM_APEX_RADIUS: float = 0.55
const BEAM_FRUSTUM_FAR_RADIUS: float = 15.5
const BEAM_FRUSTUM_RADIAL_SEGS: int = 36
const BEAM_FRUSTUM_AXIAL_RINGS: int = 8

const MAX_LOS_RAY_HOPS: int = 6
const SELF_TOWER_ENVELOPE_RADIUS_M: float = 4.6
const SELF_TOWER_TOKEN_PROXIMITY_M: float = 8.0
const SELF_TOWER_ENVELOPE_MIN_Y: float = 38.0
const SELF_TOWER_COLLIDER_TOKENS: Array[String] = [
	"spirecrowncol",
	"belfrycol",
	"clocktiercol",
	"midshaftcol",
]

const COLOR_PATROL_BEAM: Color = Color(1.0, 0.89, 0.70, 0.28)
const COLOR_ALERT_BEAM: Color = Color(1.0, 0.22, 0.22, 0.28)
const COLOR_SOVEREIGN_BEAM: Color = Color(0.32, 0.86, 0.96, 0.14)
const COLOR_PATROL_LIGHT: Color = Color(1.0, 0.84, 0.54, 1.0)
const COLOR_ALERT_LIGHT: Color = Color(1.0, 0.22, 0.22, 1.0)
const COLOR_SOVEREIGN_LIGHT: Color = Color(0.32, 0.86, 0.96, 1.0)

@export var cone_range: float = CONE_RANGE_M
@export var cone_half_angle_deg: float = CONE_HALF_ANGLE_DEG
@export var base_sweep_speed_deg: float = BASE_SWEEP_SPEED_DEG
@export var alert_sweep_speed_deg: float = ALERT_SWEEP_SPEED_DEG
@export var lock_time_sec: float = LOCK_TIME_SEC
@export var lock_heat_per_sec: float = LOCK_HEAT_PER_SEC
@export var curse_enabled: bool = true

var _sweep_angle_deg: float = 0.0
var _beam_pitch_deg: float = DEFAULT_BEAM_PITCH_DEG
var _lock_elapsed: float = 0.0
var _lock_progress: float = 0.0
var _is_tracking_player: bool = false
var _had_live_target: bool = false
var _last_emitted_tracking: bool = false
var _last_emitted_lock_progress: float = -1.0

var _coupler_destroyed: Array[bool] = [false, false, false, false]
var _stun_remaining: float = 0.0
var _curse_cooldown_remaining: float = 0.0
var _curse_impulse_cooldown: float = 0.0

var _panopticon_extinguished_by_signal: bool = false
var _sovereign_mode_by_signal: bool = false
var _ending_signal_saw_gamestate: bool = false
var _m06_curse_disabled_by_signal: bool = false
var _m06_signal_saw_gamestate: bool = false

var _cached_heat_stars: int = 0
var _weather_fog_energy_boost: float = 0.0
var _alert_visual_blend: float = 0.0
var _last_pushed_origin: Vector3 = Vector3(1e9, 1e9, 1e9)
var _signals_connected: bool = false

var _target_player_ref: WeakRef = null
var _bell_tower_ref: WeakRef = null
var _tower_eye_light_ref: WeakRef = null

var _eye_pivot: Node3D = null
var _beam_pivot: Node3D = null
var _spot_light: SpotLight3D = null
var _beam_mesh_instance: MeshInstance3D = null
var _beam_shader_material: ShaderMaterial = null
var _under_arch_area: Area3D = null

var current_sweep_speed_deg: float:
	get:
		return get_current_sweep_speed_deg()

var sweep_angle_deg: float:
	get:
		return _sweep_angle_deg
	set(value):
		set_sweep_angle_deg(value)

var sweep_angle_rad: float:
	get:
		return deg_to_rad(_sweep_angle_deg)
	set(value):
		if not is_finite(value):
			return
		set_sweep_angle_deg(rad_to_deg(value))

var lock_progress: float:
	get:
		return _lock_progress
	set(value):
		if not is_finite(value):
			return
		var clamped: float = clampf(value, 0.0, 1.0)
		_lock_progress = clamped
		_lock_elapsed = clamped * _get_effective_lock_time_sec()
		if clamped <= 0.0:
			_is_tracking_player = false
		_sync_lock_state(true)
		_update_beam_visuals(1.0)

var tracking_player: bool:
	get:
		return _is_tracking_player

var stun_timer: float:
	get:
		return _stun_remaining

var stun_remaining: float:
	get:
		return _stun_remaining

var panopticon_disabled: bool:
	get:
		return is_panopticon_disabled()

var curse_extinguished: bool:
	get:
		return is_curse_extinguished()

var bell_tower_curse_disabled: bool:
	get:
		return not is_curse_enabled()

var target_player: Node3D:
	get:
		return _get_explicit_target_node()
	set(value):
		set_target_player(value)

var target: Node3D:
	get:
		return _get_explicit_target_node()
	set(value):
		set_target_player(value)


func _enter_tree() -> void:
	if is_instance_valid(_under_arch_area) and not _under_arch_area.body_entered.is_connected(_on_under_arch_body_entered):
		_under_arch_area.body_entered.connect(_on_under_arch_body_entered)
	_connect_event_bus_signals()


func _ready() -> void:
	_build_internal_rig()
	_sync_eye_pivot_height()
	_apply_beam_transform()
	_cached_heat_stars = _get_live_heat_stars()
	_connect_event_bus_signals()
	_auto_discover_bell_tower()
	_update_beam_visuals(1.0)


func _exit_tree() -> void:
	if _is_tracking_player or _lock_progress > 0.0:
		_is_tracking_player = false
		_lock_elapsed = 0.0
		_lock_progress = 0.0
		_last_emitted_tracking = false
		_last_emitted_lock_progress = 0.0
		var cd: Node = _get_autoload(&"CampusDirector")
		if cd == null:
			var ml: MainLoop = Engine.get_main_loop()
			if is_instance_valid(ml) and ml is SceneTree:
				var root_win: Window = (ml as SceneTree).root
				if is_instance_valid(root_win):
					cd = root_win.get_node_or_null("CampusDirector")
		if is_instance_valid(cd) and cd.has_method(&"set_panopticon_lock"):
			cd.call(&"set_panopticon_lock", false, 0.0)
	if is_instance_valid(_under_arch_area) and _under_arch_area.body_entered.is_connected(_on_under_arch_body_entered):
		_under_arch_area.body_entered.disconnect(_on_under_arch_body_entered)
	_disconnect_event_bus_signals()


func _physics_process(delta: float) -> void:
	_step_internal(delta)


# ==============================================================================
# Simulation & Targeting API
# ==============================================================================

func step_simulation(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var remaining: float = minf(delta, 120.0)
	while remaining > 0.0:
		var chunk: float = minf(remaining, 0.25)
		_step_internal(chunk)
		remaining -= chunk


func set_target_player(player: Node3D) -> void:
	if player != null and is_instance_valid(player):
		_target_player_ref = weakref(player)
	else:
		_target_player_ref = null


func set_target(target_node: Node3D) -> void:
	set_target_player(target_node)


func aim_at(world_pos: Vector3) -> void:
	if not world_pos.is_finite():
		return
	_sync_eye_pivot_height()
	var eye_origin: Vector3 = _get_eye_world_origin()
	var diff: Vector3 = world_pos - eye_origin
	var horiz_len: float = Vector2(diff.x, diff.z).length()
	if horiz_len > 0.01:
		_sweep_angle_deg = fposmod(rad_to_deg(atan2(diff.x, diff.z)), 360.0)
	if horiz_len > 0.01 or absf(diff.y) > 0.01:
		var down_pitch_rad: float = atan2(maxf(0.0, -diff.y), maxf(horiz_len, 0.01))
		_beam_pitch_deg = clampf(rad_to_deg(down_pitch_rad), 5.0, 75.0)
	_apply_beam_transform()


func evaluate_target(world_pos: Vector3, delta: float = 0.1) -> bool:
	if not world_pos.is_finite():
		return false
	if not is_finite(delta) or delta <= 0.0:
		return _is_tracking_player

	_sync_eye_pivot_height()
	_reconcile_live_campaign_flags()

	if _is_campaign_chamber_mode() or is_stunned() or _is_panopticon_extinguished_live() or _is_sovereign_mode_live():
		_clear_lock_state(true)
		_update_beam_visuals(1.0)
		return false

	aim_at(world_pos)

	var matching_node: Node3D = _resolve_target_node_if_near(world_pos)
	var visible_los: bool = has_line_of_sight(world_pos, matching_node)
	if visible_los:
		_is_tracking_player = true
		_advance_optical_lock(delta)
		_sync_lock_state(true)
		_update_beam_visuals(1.0)
		return true

	_is_tracking_player = false
	_lock_elapsed = 0.0
	_lock_progress = 0.0
	_sync_lock_state(true)
	_update_beam_visuals(1.0)
	return false


func bind_bell_tower(tower_root: Node3D) -> void:
	if tower_root == null or not is_instance_valid(tower_root):
		_bell_tower_ref = null
		_tower_eye_light_ref = null
		return
	_bell_tower_ref = weakref(tower_root)
	_hide_static_bell_tower_beams(tower_root)
	var glow_node: Node = tower_root.find_child("PanopticonEyeGlowLight", true, false)
	if glow_node is Light3D:
		_tower_eye_light_ref = weakref(glow_node)


# ==============================================================================
# Range, Sweep & Optical Lock Queries
# ==============================================================================

func get_cone_range() -> float:
	return cone_range


func get_base_sweep_speed_deg() -> float:
	return base_sweep_speed_deg


func get_current_sweep_speed_deg() -> float:
	_reconcile_live_campaign_flags()
	if is_stunned() or _is_panopticon_extinguished_live():
		return 0.0
	if _get_live_heat_stars() >= 3:
		return alert_sweep_speed_deg
	return base_sweep_speed_deg


func get_sweep_speed_deg() -> float:
	return get_current_sweep_speed_deg()


func get_sweep_angle_deg() -> float:
	return _sweep_angle_deg


func set_sweep_angle_deg(deg: float) -> void:
	if not is_finite(deg):
		return
	_sweep_angle_deg = fposmod(deg, 360.0)
	_apply_beam_transform()


func is_tracking_player() -> bool:
	return _is_tracking_player


func get_lock_progress() -> float:
	return _lock_progress


# ==============================================================================
# Spatial Occlusion & Jolt LOS Raycast
# ==============================================================================

func is_in_steam_tunnels(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if world_pos.y < STEAM_TUNNEL_MAX_Y:
		return true

	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null and cd.has_method(&"is_in_steam_tunnels"):
		var cd_res: Variant = cd.call(&"is_in_steam_tunnels", world_pos)
		if cd_res is bool and bool(cd_res):
			return true

	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var gs_tun_var: Variant = gs.get(&"is_in_steam_tunnels")
		var gs_pos_var: Variant = gs.get(&"player_position")
		if gs_tun_var is bool and bool(gs_tun_var) and gs_pos_var is Vector3:
			var gs_pos: Vector3 = gs_pos_var as Vector3
			if gs_pos.is_finite() and gs_pos.distance_to(world_pos) <= 0.5:
				return true

	return false


func is_in_cryo_fog(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	# Strictly spatial Engineering Fountain 55m Cryo-Fog cylinder aligned with EngineeringFountainBuilder
	# (XZ dist <= 55.0m from (+35, 0, -175) and y in [-2.0, 10.0]; never tied to global weather!).
	if world_pos.y < CRYO_FOG_MIN_Y or world_pos.y > CRYO_FOG_MAX_Y:
		return false
	var dx: float = world_pos.x - CRYO_FOG_CENTER.x
	var dz: float = world_pos.z - CRYO_FOG_CENTER.z
	return (dx * dx + dz * dz) <= (CRYO_FOG_RADIUS_M * CRYO_FOG_RADIUS_M)


func has_line_of_sight(world_pos: Vector3, target_node: Node3D = null) -> bool:
	if not world_pos.is_finite():
		return false
	_reconcile_live_campaign_flags()
	if is_stunned() or _is_panopticon_extinguished_live():
		return false

	_sync_eye_pivot_height()
	var eye_origin: Vector3 = _get_eye_world_origin()
	if eye_origin.distance_to(world_pos) > cone_range:
		return false
	if is_in_steam_tunnels(world_pos):
		return false
	if is_in_cryo_fog(world_pos):
		return false

	if not is_inside_tree():
		return true
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return true
	var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
	if space_state == null:
		return true

	var aim_point: Vector3 = world_pos + Vector3(0.0, 0.9, 0.0) if world_pos.y <= 0.5 else world_pos
	var exclude_rids: Array[RID] = []
	var active_vehicle: Node3D = null

	if target_node != null and is_instance_valid(target_node):
		if target_node is CollisionObject3D:
			exclude_rids.append((target_node as CollisionObject3D).get_rid())
		if target_node.has_method(&"is_in_vehicle") and bool(target_node.call(&"is_in_vehicle")):
			if target_node.has_method(&"get_active_vehicle"):
				var veh_var: Variant = target_node.call(&"get_active_vehicle")
				if is_instance_valid(veh_var) and veh_var is Node3D:
					active_vehicle = veh_var as Node3D
					if active_vehicle is CollisionObject3D:
						exclude_rids.append((active_vehicle as CollisionObject3D).get_rid())

	for _hop: int in range(MAX_LOS_RAY_HOPS):
		var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
			eye_origin,
			aim_point,
			PhysicsLayersScript.MASK_LOS_OCCLUSION,
			exclude_rids,
			false,
			true
		)
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			return true

		var collider_var: Variant = hit.get("collider", null)
		var hit_pos_var: Variant = hit.get("position", Vector3.ZERO)
		var hit_pos: Vector3 = hit_pos_var as Vector3 if hit_pos_var is Vector3 else Vector3.ZERO

		if collider_var is Node:
			var col_node: Node = collider_var as Node
			if _is_target_or_related(col_node, target_node, active_vehicle):
				return true
			if (
				col_node is CollisionObject3D
				and ((col_node as CollisionObject3D).collision_layer & PhysicsLayersScript.PLAYER_BODY) != 0
				and hit_pos.is_finite()
				and hit_pos.distance_to(aim_point) <= 1.5
			):
				return true
			if _is_bell_tower_self_collider(col_node, hit_pos):
				var rid_var: Variant = hit.get("rid", RID())
				if rid_var is RID:
					var hit_rid: RID = rid_var as RID
					if hit_rid.is_valid() and not exclude_rids.has(hit_rid):
						exclude_rids.append(hit_rid)
						continue
				if col_node is CollisionObject3D:
					var col_rid: RID = (col_node as CollisionObject3D).get_rid()
					if col_rid.is_valid() and not exclude_rids.has(col_rid):
						exclude_rids.append(col_rid)
						continue

		# Real WORLD_STATIC / vehicle obstacle blocked line-of-sight.
		return false

	return false


# ==============================================================================
# Under-Arch Curse Protocol
# ==============================================================================

func set_curse_enabled(enabled: bool) -> void:
	curse_enabled = enabled


func is_curse_enabled() -> bool:
	_reconcile_live_campaign_flags()
	if _is_campaign_chamber_mode():
		return false
	if not curse_enabled:
		return false
	if is_stunned():
		return false
	if _is_panopticon_extinguished_live() or _is_sovereign_mode_live():
		return false
	if _is_m06_curse_disabled_live():
		return false

	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		if gs.has_method(&"get_mission_flag"):
			var flag_var: Variant = gs.call(&"get_mission_flag", "curse_disabled", false)
			if flag_var is bool and bool(flag_var):
				return false
		else:
			var mf_var: Variant = gs.get(&"mission_flags")
			if mf_var is Dictionary and bool((mf_var as Dictionary).get("curse_disabled", false)):
				return false

	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null:
		if cd.has_method(&"is_curse_disabled"):
			var cd_off: Variant = cd.call(&"is_curse_disabled")
			if cd_off is bool and bool(cd_off):
				return false
		var p_off: Variant = cd.get(&"curse_disabled")
		if p_off is bool and bool(p_off):
			return false
		var p_bt_off: Variant = cd.get(&"bell_tower_curse_disabled")
		if p_bt_off is bool and bool(p_bt_off):
			return false

	return true


func is_panopticon_disabled() -> bool:
	return _is_panopticon_extinguished_live() or is_stunned()


func is_curse_extinguished() -> bool:
	return not is_curse_enabled()


func is_bell_tower_extinguished() -> bool:
	return _is_panopticon_extinguished_live()


func is_curse_active() -> bool:
	return is_curse_enabled()


func is_under_bell_tower_arches(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	return (
		absf(world_pos.x) <= UNDER_ARCH_HALF_EXTENT_XZ
		and absf(world_pos.z) <= UNDER_ARCH_HALF_EXTENT_XZ
		and world_pos.y >= UNDER_ARCH_MIN_Y
		and world_pos.y <= UNDER_ARCH_MAX_Y
	)


func check_curse_protocol(target_or_pos: Variant = null) -> bool:
	if not is_curse_enabled():
		return false
	var resolved: Dictionary = _resolve_curse_target(target_or_pos)
	if not bool(resolved["valid"]):
		return false
	var pos: Vector3 = resolved["pos"] as Vector3
	if not is_under_bell_tower_arches(pos):
		return false
	trigger_curse_protocol(target_or_pos)
	return true


func check_bell_tower_curse(target_or_pos: Variant = null) -> bool:
	return check_curse_protocol(target_or_pos)


func evaluate_curse_zone(target_or_pos: Variant = null) -> bool:
	return check_curse_protocol(target_or_pos)


func on_arch_entered(target_or_pos: Variant = null) -> bool:
	return check_curse_protocol(target_or_pos)


func trigger_curse_protocol(target_or_pos: Variant = null) -> void:
	if not is_curse_enabled():
		return

	var resolved: Dictionary = _resolve_curse_target(target_or_pos)
	var pos: Vector3 = resolved["pos"] as Vector3 if bool(resolved["valid"]) else SchemasScript.POS_BELL_TOWER
	var target_node: Node3D = resolved["node"] as Node3D

	var prev_stars: int = _get_live_heat_stars()
	var prev_heat: float = _get_live_heat_score()
	if prev_heat < 50.0:
		_curse_cooldown_remaining = 0.0
		_curse_impulse_cooldown = 0.0
	elif _curse_cooldown_remaining > 0.0 and prev_heat >= 999.0:
		return

	# 1. Escalate immediately to 5 stars / 1000.0 Heat.
	var cd: Node = _get_autoload(&"CampusDirector")
	var gs: Node = _get_autoload(&"GameState")
	var eb: Node = _get_autoload(&"EventBus")
	var director_handled: bool = false
	var director_broadcasted: bool = false
	if cd != null and cd.has_method(&"trigger_curse_protocol"):
		var cd_res: Variant = cd.call(&"trigger_curse_protocol", pos)
		director_handled = true
		director_broadcasted = (cd_res is bool and bool(cd_res))

	if _get_live_heat_score() < 999.0:
		if gs != null and gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", SchemasScript.HEAT_MAX_SCORE)
		elif not director_handled and eb != null and eb.has_signal(&"heat_level_changed"):
			eb.emit_signal(&"heat_level_changed", 5, SchemasScript.HEAT_MAX_SCORE)

	_cached_heat_stars = 5

	# 2. Apply 132 dB outward sonic knockback (South +Z fallback clears open 4.6m South arch).
	if _curse_impulse_cooldown <= 0.0 and target_node != null and is_instance_valid(target_node):
		_curse_impulse_cooldown = CURSE_AUDIO_COOLDOWN_SEC
		var node_pos: Vector3 = target_node.global_position if target_node.is_inside_tree() else pos
		var horiz := Vector3(node_pos.x, 0.0, node_pos.z)
		var outward: Vector3 = Vector3(0.0, 0.0, 1.0) if horiz.length_squared() < 0.0025 else horiz.normalized()

		if target_node is CharacterBody3D:
			var cb: CharacterBody3D = target_node as CharacterBody3D
			var launch_vel: Vector3 = outward * CURSE_KNOCKBACK_SPEED_HORIZ + Vector3.UP * CURSE_KNOCKBACK_SPEED_UP
			if launch_vel.length() > CURSE_KNOCKBACK_MAX_SPEED:
				launch_vel = launch_vel.normalized() * CURSE_KNOCKBACK_MAX_SPEED
			cb.velocity = launch_vel

			if cb.has_method(&"is_in_vehicle") and bool(cb.call(&"is_in_vehicle")):
				if cb.has_method(&"get_active_vehicle"):
					var veh_var: Variant = cb.call(&"get_active_vehicle")
					if is_instance_valid(veh_var) and veh_var is RigidBody3D:
						var veh_rb: RigidBody3D = veh_var as RigidBody3D
						veh_rb.apply_central_impulse(
							(outward * CURSE_RIGIDBODY_IMPULSE_HORIZ + Vector3.UP * CURSE_RIGIDBODY_IMPULSE_UP) * maxf(veh_rb.mass, 1.0)
						)
			if cb.has_method(&"get_fp_camera"):
				var cam_var: Variant = cb.call(&"get_fp_camera")
				if cam_var != null and is_instance_valid(cam_var) and (cam_var as Object).has_method(&"add_trauma"):
					(cam_var as Object).call(&"add_trauma", 0.65)
		elif target_node is RigidBody3D:
			var rb: RigidBody3D = target_node as RigidBody3D
			rb.apply_central_impulse(
				(outward * CURSE_RIGIDBODY_IMPULSE_HORIZ + Vector3.UP * CURSE_RIGIDBODY_IMPULSE_UP) * maxf(rb.mass, 1.0)
			)

	# 3. Emit AURELIUS PA broadcast (if CampusDirector did not already broadcast VO_PA_AUR_18)
	# + double-trigger-guarded Curse SFX & Professor Witt warning.
	if _curse_cooldown_remaining <= 0.0:
		_curse_cooldown_remaining = CURSE_AUDIO_COOLDOWN_SEC
		if (not director_broadcasted) and eb != null and eb.has_signal(&"aurelius_broadcast"):
			eb.emit_signal(
				&"aurelius_broadcast",
				"AURELIUS",
				"CURSE PROTOCOL ENGAGED. TRESPASSING BENEATH THE BELL TOWER ARCHES DETECTED. EXPULSION PURGE AUTHORIZED.",
				10,
				5.5
			)
		if prev_stars >= 5:
			_play_sfx_3d_guarded(&"sfx_carillon_curse", Vector3(0.0, 42.0, 0.0), 1.0, 0.0)
		if prev_stars >= 4:
			var witt: Node = _get_autoload(&"ProfessorWittAdvisor")
			if witt != null and witt.has_method(&"trigger_cue"):
				witt.call(&"trigger_cue", &"witt_heat_high", false)


func trigger_bell_tower_curse(target_or_pos: Variant = null) -> void:
	trigger_curse_protocol(target_or_pos)


# ==============================================================================
# 4 Destructible Ceramic Resonance Couplers (45.0s Free-Roam Stun)
# ==============================================================================

func notify_coupler_destroyed(coupler_or_index: Variant = null) -> void:
	var resolved_idx: int = _resolve_coupler_index(coupler_or_index)
	if resolved_idx < 0 or resolved_idx >= COUPLER_COUNT:
		return
	if _coupler_destroyed[resolved_idx]:
		return

	_coupler_destroyed[resolved_idx] = true

	if get_destroyed_coupler_count() >= COUPLER_COUNT:
		_stun_remaining = COUPLER_STUN_DURATION_SEC
		_clear_lock_state(true)
		_update_beam_visuals(1.0)
		_play_sfx_3d_guarded(&"emp_blast", _get_eye_world_origin(), 1.0, 0.0)


func on_coupler_destroyed(coupler_or_index: Variant = null) -> void:
	notify_coupler_destroyed(coupler_or_index)


func destroy_coupler(coupler_or_index: Variant = null) -> void:
	notify_coupler_destroyed(coupler_or_index)


func register_coupler_destroyed(coupler_or_index: Variant = null) -> void:
	notify_coupler_destroyed(coupler_or_index)


func get_remaining_couplers() -> int:
	return COUPLER_COUNT - get_destroyed_coupler_count()


func get_destroyed_coupler_count() -> int:
	var count: int = 0
	for destroyed: bool in _coupler_destroyed:
		if destroyed:
			count += 1
	return count


func reset_couplers() -> void:
	for i: int in range(COUPLER_COUNT):
		_coupler_destroyed[i] = false


func is_stunned() -> bool:
	return _stun_remaining > 0.0


func get_stun_remaining() -> float:
	return _stun_remaining


func get_stun_timer() -> float:
	return _stun_remaining


# ==============================================================================
# Internal Simulation Step, Rig Construction & Helpers
# ==============================================================================

func _step_internal(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return

	_sync_eye_pivot_height()
	_reconcile_live_campaign_flags()

	if _curse_cooldown_remaining > 0.0:
		_curse_cooldown_remaining = maxf(0.0, _curse_cooldown_remaining - dt)
	if _curse_impulse_cooldown > 0.0:
		_curse_impulse_cooldown = maxf(0.0, _curse_impulse_cooldown - dt)

	# 1. Stun timer countdown & automatic recovery (unless Ending A extinguished).
	if _stun_remaining > 0.0:
		_stun_remaining = maxf(0.0, _stun_remaining - dt)
		if _stun_remaining <= 0.0 and not _is_panopticon_extinguished_live():
			reset_couplers()
		_update_beam_visuals(dt)
		return

	if _is_campaign_chamber_mode():
		if _is_tracking_player or _lock_progress > 0.0:
			_clear_lock_state(false)
		return

	# 2. Permanently extinguished by Ending A.
	if _is_panopticon_extinguished_live():
		if _is_tracking_player or _lock_progress > 0.0:
			_clear_lock_state(true)
		_update_beam_visuals(dt)
		return

	var live_target: Node3D = _resolve_target_node()
	var sovereign: bool = _is_sovereign_mode_live()

	if live_target != null and is_instance_valid(live_target):
		_had_live_target = true
		var target_pos: Vector3 = live_target.global_position if live_target.is_inside_tree() else live_target.position

		# Under-Arch Curse check runs every physics tick for immediate teleport/walk response.
		if target_pos.is_finite() and is_under_bell_tower_arches(target_pos) and is_curse_enabled():
			if _curse_cooldown_remaining <= 0.0 or _get_live_heat_score() < 999.0:
				trigger_curse_protocol(live_target)

		if sovereign:
			_advance_sweep_patrol(dt)
			if _is_tracking_player or _lock_progress > 0.0:
				_clear_lock_state(true)
			_update_beam_visuals(dt)
			return

		var in_cone: bool = _is_position_in_horizontal_cone(target_pos)
		var visible_los: bool = in_cone and has_line_of_sight(target_pos, live_target)
		if visible_los:
			_is_tracking_player = true
			_slew_beam_toward(target_pos, dt)
			_advance_optical_lock(dt)
			_sync_lock_state(false)
		else:
			_advance_sweep_patrol(dt)
			var instant_break: bool = is_in_cryo_fog(target_pos) or is_in_steam_tunnels(target_pos)
			if instant_break:
				_clear_lock_state(false)
			else:
				_decay_optical_lock(dt)
				_sync_lock_state(false)
	else:
		# No live player node bound/present: sweep smoothly without clobbering explicit
		# evaluate_target() state (unless a previously live target was freed).
		_advance_sweep_patrol(dt)
		if _had_live_target:
			_had_live_target = false
			if _is_tracking_player or _lock_progress > 0.0:
				_clear_lock_state(true)

	_update_beam_visuals(dt)


func _advance_sweep_patrol(dt: float) -> void:
	var speed_deg: float = get_current_sweep_speed_deg()
	if speed_deg > 0.0:
		_sweep_angle_deg = fposmod(_sweep_angle_deg + speed_deg * dt, 360.0)
	_beam_pitch_deg = lerpf(_beam_pitch_deg, DEFAULT_BEAM_PITCH_DEG, minf(1.0, dt * 3.0))
	_apply_beam_transform()


func _slew_beam_toward(world_pos: Vector3, dt: float) -> void:
	if not world_pos.is_finite():
		return
	var eye_origin: Vector3 = _get_eye_world_origin()
	var diff: Vector3 = world_pos - eye_origin
	var horiz_len: float = Vector2(diff.x, diff.z).length()
	if horiz_len > 0.01:
		var target_yaw: float = fposmod(rad_to_deg(atan2(diff.x, diff.z)), 360.0)
		var delta_deg: float = wrapf(target_yaw - _sweep_angle_deg, -180.0, 180.0)
		var max_step: float = maxf(get_current_sweep_speed_deg() * 1.25, BASE_SWEEP_SPEED_DEG) * dt
		_sweep_angle_deg = fposmod(_sweep_angle_deg + clampf(delta_deg, -max_step, max_step), 360.0)
	if horiz_len > 0.01 or absf(diff.y) > 0.01:
		var desired_pitch: float = clampf(rad_to_deg(atan2(maxf(0.0, -diff.y), maxf(horiz_len, 0.01))), 5.0, 75.0)
		_beam_pitch_deg = lerpf(_beam_pitch_deg, desired_pitch, minf(1.0, dt * 6.0))
	_apply_beam_transform()


func _is_position_in_horizontal_cone(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	var eye_origin: Vector3 = _get_eye_world_origin()
	if eye_origin.distance_to(world_pos) > cone_range:
		return false
	var dx: float = world_pos.x - eye_origin.x
	var dz: float = world_pos.z - eye_origin.z
	if (dx * dx + dz * dz) < 0.0025:
		return true
	var target_yaw_deg: float = fposmod(rad_to_deg(atan2(dx, dz)), 360.0)
	var err_deg: float = absf(wrapf(target_yaw_deg - _sweep_angle_deg, -180.0, 180.0))
	return err_deg <= cone_half_angle_deg


func _get_effective_lock_time_sec() -> float:
	var base_time: float = maxf(lock_time_sec, 0.001)
	if DisplayServer.get_name() != "headless" and _get_live_heat_stars() == 0:
		return base_time + LIVE_CALM_LOCK_BONUS_SEC
	return base_time


func _advance_optical_lock(dt: float) -> void:
	var req_time: float = _get_effective_lock_time_sec()
	var prev_elapsed: float = _lock_elapsed
	_lock_elapsed += dt
	var overflow_dt: float = 0.0
	if prev_elapsed >= req_time:
		overflow_dt = dt
	elif _lock_elapsed > req_time:
		overflow_dt = _lock_elapsed - req_time

	_lock_elapsed = minf(_lock_elapsed, req_time)
	_lock_progress = clampf(_lock_elapsed / req_time, 0.0, 1.0)
	if overflow_dt > 0.0 and lock_heat_per_sec > 0.0:
		_add_panopticon_heat(overflow_dt * lock_heat_per_sec)


func _decay_optical_lock(dt: float) -> void:
	_is_tracking_player = false
	if _lock_elapsed > 0.0 or _lock_progress > 0.0:
		var req_time: float = _get_effective_lock_time_sec()
		_lock_elapsed = maxf(0.0, _lock_elapsed - LOCK_DECAY_RATE * req_time * dt)
		_lock_progress = clampf(_lock_elapsed / req_time, 0.0, 1.0)


func _clear_lock_state(force_emit: bool) -> void:
	_is_tracking_player = false
	_lock_elapsed = 0.0
	_lock_progress = 0.0
	_sync_lock_state(force_emit)


func _sync_lock_state(force_emit: bool) -> void:
	var tracking_changed: bool = _is_tracking_player != _last_emitted_tracking
	var prog_diff: float = absf(_lock_progress - _last_emitted_lock_progress)
	var boundary_crossed: bool = (
		(_lock_progress <= 0.0 and _last_emitted_lock_progress > 0.0)
		or (_lock_progress >= 1.0 and _last_emitted_lock_progress < 1.0)
	)
	if not force_emit and not tracking_changed and prog_diff < 0.02 and not boundary_crossed:
		return

	_last_emitted_tracking = _is_tracking_player
	_last_emitted_lock_progress = _lock_progress

	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null and cd.has_method(&"set_panopticon_lock"):
		cd.call(&"set_panopticon_lock", _is_tracking_player, _lock_progress)
		return

	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		gs.set(&"panopticon_lock_progress", _lock_progress)
	var eb: Node = _get_autoload(&"EventBus")
	if eb != null and eb.has_signal(&"panopticon_lock_changed"):
		eb.emit_signal(&"panopticon_lock_changed", _is_tracking_player, _lock_progress)


func _add_panopticon_heat(heat_delta: float) -> void:
	if not is_finite(heat_delta) or heat_delta <= 0.0:
		return
	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null and cd.has_method(&"add_heat"):
		cd.call(&"add_heat", heat_delta, &"panopticon_lock")
		return
	var gs: Node = _get_autoload(&"GameState")
	if gs != null and gs.has_method(&"add_heat_score"):
		gs.call(&"add_heat_score", heat_delta)


func _build_internal_rig() -> void:
	if _eye_pivot == null or not is_instance_valid(_eye_pivot):
		_eye_pivot = Node3D.new()
		_eye_pivot.name = "EyePivot"
		add_child(_eye_pivot)

	if _beam_pivot == null or not is_instance_valid(_beam_pivot):
		_beam_pivot = Node3D.new()
		_beam_pivot.name = "BeamPivot"
		_eye_pivot.add_child(_beam_pivot)

	if _spot_light == null or not is_instance_valid(_spot_light):
		var spot := SpotLight3D.new()
		spot.name = "PanopticonSpotLight"
		spot.spot_range = cone_range
		spot.spot_angle = cone_half_angle_deg
		spot.spot_attenuation = 1.35
		spot.light_color = COLOR_PATROL_LIGHT
		spot.light_energy = 3.8
		spot.light_volumetric_fog_energy = 2.10
		spot.shadow_enabled = false
		_beam_pivot.add_child(spot)
		_spot_light = spot

	if _beam_mesh_instance == null or not is_instance_valid(_beam_mesh_instance):
		var mi := MeshInstance3D.new()
		mi.name = "VolumetricBeamCone"
		mi.mesh = _build_volumetric_cone_mesh()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

		if ResourceLoader.exists(VOLUMETRIC_BEAM_SHADER_PATH):
			var sh_res: Resource = ResourceLoader.load(VOLUMETRIC_BEAM_SHADER_PATH)
			if sh_res is Shader:
				var mat := ShaderMaterial.new()
				mat.shader = sh_res as Shader
				mat.set_shader_parameter(&"beam_color", COLOR_PATROL_BEAM)
				mat.set_shader_parameter(&"beam_energy", 1.85)
				mat.set_shader_parameter(&"edge_softness", 3.0)
				mat.set_shader_parameter(&"near_camera_fade", 3.0)
				mat.set_shader_parameter(&"soft_depth_fade", 2.2)
				mi.material_override = mat
				_beam_shader_material = mat

		_beam_pivot.add_child(mi)
		_beam_mesh_instance = mi

	if _under_arch_area == null or not is_instance_valid(_under_arch_area):
		var area := Area3D.new()
		area.name = "UnderArchCurseArea"
		area.monitoring = true
		area.monitorable = false
		PhysicsLayersScript.configure_interactable(area)

		var col := CollisionShape3D.new()
		col.name = "UnderArchCurseShape"
		var box := BoxShape3D.new()
		box.size = Vector3(7.2, 6.2, 7.2)
		col.shape = box
		area.add_child(col)
		add_child(area)
		area.body_entered.connect(_on_under_arch_body_entered)
		_under_arch_area = area


static func _build_volumetric_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var dr: float = BEAM_FRUSTUM_FAR_RADIUS - BEAM_FRUSTUM_APEX_RADIUS
	var inv_slant: float = 1.0 / sqrt(BEAM_FRUSTUM_LENGTH * BEAM_FRUSTUM_LENGTH + dr * dr)
	var cols: int = BEAM_FRUSTUM_RADIAL_SEGS + 1
	var rings: int = BEAM_FRUSTUM_AXIAL_RINGS + 1

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(cols * rings)
	norms.resize(cols * rings)
	uvs.resize(cols * rings)

	for j: int in range(rings):
		var v: float = float(j) / float(BEAM_FRUSTUM_AXIAL_RINGS)
		var z_c: float = BEAM_FRUSTUM_START_Z - v * BEAM_FRUSTUM_LENGTH
		var rad: float = lerpf(BEAM_FRUSTUM_APEX_RADIUS, BEAM_FRUSTUM_FAR_RADIUS, v)
		for i: int in range(cols):
			var u: float = float(i) / float(BEAM_FRUSTUM_RADIAL_SEGS)
			var ang: float = TAU * u
			var ca: float = 1.0 if i == BEAM_FRUSTUM_RADIAL_SEGS else cos(ang)
			var sa: float = 0.0 if i == BEAM_FRUSTUM_RADIAL_SEGS else sin(ang)
			var idx: int = j * cols + i
			verts[idx] = Vector3(rad * ca, rad * sa, z_c)
			norms[idx] = Vector3(ca * BEAM_FRUSTUM_LENGTH, sa * BEAM_FRUSTUM_LENGTH, dr) * inv_slant
			uvs[idx] = Vector2(u, v)

	# Open-ended frustum (NO cap discs); Godot 4 CW outward winding matches cull_back.
	for j: int in range(BEAM_FRUSTUM_AXIAL_RINGS):
		for i: int in range(BEAM_FRUSTUM_RADIAL_SEGS):
			var i00: int = j * cols + i
			var i10: int = j * cols + (i + 1)
			var i11: int = (j + 1) * cols + (i + 1)
			var i01: int = (j + 1) * cols + i

			st.set_normal(norms[i00])
			st.set_uv(uvs[i00])
			st.add_vertex(verts[i00])
			st.set_normal(norms[i10])
			st.set_uv(uvs[i10])
			st.add_vertex(verts[i10])
			st.set_normal(norms[i11])
			st.set_uv(uvs[i11])
			st.add_vertex(verts[i11])

			st.set_normal(norms[i00])
			st.set_uv(uvs[i00])
			st.add_vertex(verts[i00])
			st.set_normal(norms[i11])
			st.set_uv(uvs[i11])
			st.add_vertex(verts[i11])
			st.set_normal(norms[i01])
			st.set_uv(uvs[i01])
			st.add_vertex(verts[i01])

	st.index()
	return st.commit()


func _get_eye_world_origin() -> Vector3:
	var root_pos: Vector3 = global_position if is_inside_tree() else position
	if not root_pos.is_finite():
		return SchemasScript.POS_PANOPTICON_EYE
	if root_pos.y >= EYE_HIGH_MOUNT_THRESHOLD_Y:
		return root_pos
	return root_pos + Vector3(0.0, EYE_MOUNT_HEIGHT_M, 0.0)


func _sync_eye_pivot_height() -> void:
	var root_pos: Vector3 = global_position if is_inside_tree() else position
	if not root_pos.is_finite():
		root_pos = Vector3.ZERO
	var high_mounted: bool = root_pos.y >= EYE_HIGH_MOUNT_THRESHOLD_Y

	if _eye_pivot != null and is_instance_valid(_eye_pivot):
		_eye_pivot.position = Vector3.ZERO if high_mounted else Vector3(0.0, EYE_MOUNT_HEIGHT_M, 0.0)

	if _under_arch_area != null and is_instance_valid(_under_arch_area):
		var arch_world := Vector3(0.0, 2.2, 0.0)
		if is_inside_tree():
			_under_arch_area.global_position = arch_world
		else:
			_under_arch_area.position = arch_world - root_pos

	var eye_origin: Vector3 = _get_eye_world_origin()
	if eye_origin.distance_squared_to(_last_pushed_origin) > 0.0001:
		_last_pushed_origin = eye_origin
		if ProjectSettings.has_setting("shader_globals/" + GLOBAL_PANOPTICON_ORIGIN_NAME):
			RenderingServer.global_shader_parameter_set(GLOBAL_PANOPTICON_ORIGIN_PARAM, eye_origin)


func _apply_beam_transform() -> void:
	if _beam_pivot != null and is_instance_valid(_beam_pivot):
		_beam_pivot.rotation_degrees = Vector3(0.0, _sweep_angle_deg, 0.0)

	# Local -Z rotated by Basis(UP, PI) * Basis(RIGHT, -pitch) maps to (0, -sin(pitch), +cos(pitch)),
	# so after BeamPivot Y rotation by sweep_angle_deg, horizontal direction is (sin(yaw), 0, cos(yaw))
	# with 0 deg = +Z and 90 deg = +X (zero 180-degree inversion).
	var pitch_rad: float = deg_to_rad(clampf(_beam_pitch_deg, 1.0, 80.0))
	var aligned_basis: Basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -pitch_rad)

	if _spot_light != null and is_instance_valid(_spot_light):
		_spot_light.basis = aligned_basis
	if _beam_mesh_instance != null and is_instance_valid(_beam_mesh_instance):
		_beam_mesh_instance.basis = aligned_basis


func _update_beam_visuals(dt: float) -> void:
	var hidden: bool = is_stunned() or _is_panopticon_extinguished_live()
	var sovereign: bool = _is_sovereign_mode_live()
	var target_alert: float = 0.0
	if not hidden and not sovereign:
		if _get_live_heat_stars() >= 3 or _is_tracking_player or _lock_progress > 0.01:
			target_alert = maxf(_lock_progress, 0.65 if _get_live_heat_stars() >= 3 else 0.45)
			if _lock_progress >= 0.95 or _get_live_heat_stars() >= 5:
				target_alert = 1.0
	_alert_visual_blend = lerpf(_alert_visual_blend, target_alert, minf(1.0, dt * 6.0))

	if _beam_mesh_instance != null and is_instance_valid(_beam_mesh_instance):
		_beam_mesh_instance.visible = not hidden
	if _spot_light != null and is_instance_valid(_spot_light):
		_spot_light.visible = not hidden
		_spot_light.spot_range = cone_range
		_spot_light.spot_angle = cone_half_angle_deg
		if not hidden:
			if sovereign:
				_spot_light.light_color = COLOR_SOVEREIGN_LIGHT
				_spot_light.light_energy = 3.6
				_spot_light.light_volumetric_fog_energy = 1.00 + _weather_fog_energy_boost
			else:
				_spot_light.light_color = COLOR_PATROL_LIGHT.lerp(COLOR_ALERT_LIGHT, _alert_visual_blend)
				_spot_light.light_energy = lerpf(3.8, 6.5, _alert_visual_blend)
				_spot_light.light_volumetric_fog_energy = lerpf(2.10, 2.35, _alert_visual_blend) + _weather_fog_energy_boost

	if _beam_shader_material != null and not hidden:
		if sovereign:
			_beam_shader_material.set_shader_parameter(&"beam_color", COLOR_SOVEREIGN_BEAM)
			_beam_shader_material.set_shader_parameter(&"beam_energy", 1.10)
			_beam_shader_material.set_shader_parameter(&"edge_softness", 3.8)
		else:
			var col: Color = COLOR_PATROL_BEAM.lerp(COLOR_ALERT_BEAM, _alert_visual_blend)
			_beam_shader_material.set_shader_parameter(&"beam_color", col)
			_beam_shader_material.set_shader_parameter(&"beam_energy", lerpf(1.85, 2.00, _alert_visual_blend))
			_beam_shader_material.set_shader_parameter(&"edge_softness", lerpf(3.0, 2.8, _alert_visual_blend))
		_beam_shader_material.set_shader_parameter(&"near_camera_fade", 3.0)
		_beam_shader_material.set_shader_parameter(&"soft_depth_fade", 2.2)

	if _tower_eye_light_ref != null:
		var glow_var: Variant = _tower_eye_light_ref.get_ref()
		if is_instance_valid(glow_var) and glow_var is Light3D:
			var glow: Light3D = glow_var as Light3D
			glow.visible = not hidden
			if not hidden:
				glow.light_color = COLOR_SOVEREIGN_LIGHT if sovereign else COLOR_PATROL_LIGHT.lerp(COLOR_ALERT_LIGHT, _alert_visual_blend)
		else:
			_tower_eye_light_ref = null


func _hide_static_bell_tower_beams(tower_root: Node3D) -> void:
	var static_pivot: Node = tower_root.find_child("Socket_VolumetricBeam", true, false)
	if static_pivot is Node3D:
		(static_pivot as Node3D).visible = false
	for cone_name: String in ["VolumetricBeamMesh", "VolumetricBeamCounterCone"]:
		var cone: Node = tower_root.find_child(cone_name, true, false)
		if cone is Node3D:
			(cone as Node3D).visible = false


func _auto_discover_bell_tower() -> void:
	if _bell_tower_ref != null:
		var existing: Variant = _bell_tower_ref.get_ref()
		if existing != null and is_instance_valid(existing):
			return
		_bell_tower_ref = null

	var p: Node = get_parent()
	if p == null:
		return
	if p is Node3D and p.name.to_lower().contains("belltower"):
		bind_bell_tower(p as Node3D)
		return
	var found: Node = p.find_child("BellTower", true, false)
	if found is Node3D:
		bind_bell_tower(found as Node3D)
		return
	var gp: Node = p.get_parent()
	if gp != null:
		var found_gp: Node = gp.find_child("BellTower", true, false)
		if found_gp is Node3D:
			bind_bell_tower(found_gp as Node3D)


func _on_under_arch_body_entered(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if not is_curse_enabled():
		return
	if _curse_cooldown_remaining > 0.0 and _get_live_heat_score() >= 999.0:
		return
	var explicit_target: Node3D = _resolve_target_node()
	var is_player_body: bool = (
		body == explicit_target
		or body.is_in_group(&"player")
		or body.name == "Player"
	)
	if not is_player_body and explicit_target != null and explicit_target.has_method(&"get_active_vehicle"):
		var veh_var: Variant = explicit_target.call(&"get_active_vehicle")
		if veh_var == body:
			is_player_body = true
	if is_player_body:
		trigger_curse_protocol(explicit_target if explicit_target != null else body)


func _resolve_curse_target(target_or_pos: Variant) -> Dictionary:
	if typeof(target_or_pos) == TYPE_OBJECT and not is_instance_valid(target_or_pos):
		return {"valid": false, "pos": Vector3.ZERO, "node": null}
	if is_instance_valid(target_or_pos) and target_or_pos is Node3D:
		var n3: Node3D = target_or_pos as Node3D
		var p: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
		if p.is_finite():
			return {"valid": true, "pos": p, "node": n3}
		return {"valid": false, "pos": Vector3.ZERO, "node": null}

	if target_or_pos is Vector3:
		var v: Vector3 = target_or_pos as Vector3
		if not v.is_finite():
			return {"valid": false, "pos": Vector3.ZERO, "node": null}
		return {"valid": true, "pos": v, "node": _resolve_target_node()}

	var live_target: Node3D = _resolve_target_node()
	if live_target != null and is_instance_valid(live_target):
		var lp: Vector3 = live_target.global_position if live_target.is_inside_tree() else live_target.position
		if lp.is_finite():
			return {"valid": true, "pos": lp, "node": live_target}

	return {"valid": false, "pos": Vector3.ZERO, "node": null}


func _resolve_coupler_index(coupler_or_index: Variant) -> int:
	if typeof(coupler_or_index) == TYPE_OBJECT and not is_instance_valid(coupler_or_index):
		return -1
	if coupler_or_index == null:
		for i: int in range(COUPLER_COUNT):
			if not _coupler_destroyed[i]:
				return i
		return -1

	if coupler_or_index is int:
		var idx: int = int(coupler_or_index)
		if idx < 0 or idx >= COUPLER_COUNT:
			return -1
		return idx

	if coupler_or_index is Vector3:
		var pos: Vector3 = coupler_or_index as Vector3
		if not pos.is_finite():
			return -1
		return _match_coupler_by_position(pos)

	if is_instance_valid(coupler_or_index) and coupler_or_index is Node3D:
		var node: Node3D = coupler_or_index as Node3D
		var prop_idx: Variant = node.get(&"coupler_index")
		if prop_idx is int:
			var pi: int = int(prop_idx)
			if pi >= 0 and pi < COUPLER_COUNT:
				return pi
		if node.has_meta(&"coupler_index"):
			var meta_idx: Variant = node.get_meta(&"coupler_index")
			if meta_idx is int:
				var mi: int = int(meta_idx)
				if mi >= 0 and mi < COUPLER_COUNT:
					return mi
		var node_pos: Vector3 = node.global_position if node.is_inside_tree() else node.position
		if node_pos.is_finite():
			var pos_match: int = _match_coupler_by_position(node_pos)
			if pos_match >= 0:
				return pos_match
		var lower_name: String = node.name.to_lower()
		if lower_name.contains("coupler") or lower_name.contains("resonance"):
			for i: int in range(COUPLER_COUNT):
				if not _coupler_destroyed[i]:
					return i

	return -1


func _match_coupler_by_position(world_pos: Vector3) -> int:
	var best_idx: int = -1
	var best_dist: float = COUPLER_MATCH_RADIUS_M
	for i: int in range(SchemasScript.BELL_TOWER_COUPLER_POSITIONS.size()):
		if i >= COUPLER_COUNT:
			break
		var expected: Vector3 = SchemasScript.BELL_TOWER_COUPLER_POSITIONS[i]
		var d_xz: float = Vector2(world_pos.x - expected.x, world_pos.z - expected.z).length()
		if d_xz <= best_dist:
			best_dist = d_xz
			best_idx = i
	return best_idx


func _get_explicit_target_node() -> Node3D:
	if _target_player_ref == null:
		return null
	var obj: Variant = _target_player_ref.get_ref()
	if obj == null or not is_instance_valid(obj):
		_target_player_ref = null
		return null
	return obj as Node3D


func _resolve_target_node() -> Node3D:
	var explicit: Node3D = _get_explicit_target_node()
	if explicit != null:
		return explicit
	if not is_inside_tree():
		return null
	var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
	for p: Node in players:
		if is_instance_valid(p) and p is Node3D:
			return p as Node3D
	return null


func _resolve_target_node_if_near(world_pos: Vector3) -> Node3D:
	var candidate: Node3D = _resolve_target_node()
	if candidate == null or not is_instance_valid(candidate):
		return null
	var c_pos: Vector3 = candidate.global_position if candidate.is_inside_tree() else candidate.position
	if c_pos.is_finite() and c_pos.distance_to(world_pos) <= 2.5:
		return candidate
	return null


func _is_target_or_related(col_node: Node, target_node: Node3D, active_vehicle: Node3D) -> bool:
	if target_node != null and is_instance_valid(target_node):
		if col_node == target_node or target_node.is_ancestor_of(col_node) or col_node.is_ancestor_of(target_node):
			return true
	if active_vehicle != null and is_instance_valid(active_vehicle):
		if col_node == active_vehicle or active_vehicle.is_ancestor_of(col_node) or col_node.is_ancestor_of(active_vehicle):
			return true
	return false


func _is_bell_tower_self_collider(col_node: Node, hit_pos: Vector3) -> bool:
	var near_tower: bool = false
	var horiz_dist: float = INF
	if hit_pos.is_finite():
		horiz_dist = Vector2(hit_pos.x, hit_pos.z).length()
		near_tower = horiz_dist <= SELF_TOWER_TOKEN_PROXIMITY_M

	var is_tower_descendant: bool = false
	if _bell_tower_ref != null:
		var tower_var: Variant = _bell_tower_ref.get_ref()
		if is_instance_valid(tower_var) and tower_var is Node:
			var tower_node: Node = tower_var as Node
			is_tower_descendant = (col_node == tower_node or tower_node.is_ancestor_of(col_node))
		else:
			_bell_tower_ref = null

	if near_tower or is_tower_descendant:
		var lower_name: String = col_node.name.to_lower()
		for tok: String in SELF_TOWER_COLLIDER_TOKENS:
			if lower_name.begins_with(tok) or lower_name.contains(tok):
				return true

	if hit_pos.is_finite() and horiz_dist <= SELF_TOWER_ENVELOPE_RADIUS_M and hit_pos.y >= SELF_TOWER_ENVELOPE_MIN_Y:
		return true
	return false


func _get_live_heat_stars() -> int:
	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null and cd.has_method(&"get_heat_stars"):
		var s_var: Variant = cd.call(&"get_heat_stars")
		if s_var is int:
			return clampi(int(s_var), 0, 5)
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var gs_s: Variant = gs.get(&"heat_stars")
		if gs_s is int:
			return clampi(int(gs_s), 0, 5)
		var gs_score: Variant = gs.get(&"heat_score")
		if gs_score is float or gs_score is int:
			return SchemasScript.heat_score_to_stars(float(gs_score))
	return _cached_heat_stars


func _get_live_heat_score() -> float:
	var cd: Node = _get_autoload(&"CampusDirector")
	if cd != null and cd.has_method(&"get_heat_score"):
		var h_var: Variant = cd.call(&"get_heat_score")
		if h_var is float or h_var is int:
			var hf: float = float(h_var)
			if is_finite(hf):
				return hf
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var gs_h: Variant = gs.get(&"heat_score")
		if gs_h is float or gs_h is int:
			var ghf: float = float(gs_h)
			if is_finite(ghf):
				return ghf
	return 0.0


func _reconcile_live_campaign_flags() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if gs == null:
		return

	var ec_var: Variant = gs.get(&"ending_choice")
	var ec: StringName = ec_var as StringName if ec_var is StringName else &""
	if ec == &"" and _ending_signal_saw_gamestate:
		_panopticon_extinguished_by_signal = false
		_sovereign_mode_by_signal = false
		_ending_signal_saw_gamestate = false

	var mid_var: Variant = gs.get(&"current_mission_id")
	var mid: StringName = mid_var as StringName if mid_var is StringName else &""
	var idx_var: Variant = gs.get(&"current_objective_index")
	var idx: int = int(idx_var) if idx_var is int else 0
	if _m06_signal_saw_gamestate and (mid != SchemasScript.MISSION_M06 or idx < 2):
		_m06_curse_disabled_by_signal = false
		_m06_signal_saw_gamestate = false


func _is_campaign_chamber_mode() -> bool:
	var cd: Node = _get_autoload(&"CampusDirector")
	if is_instance_valid(cd) and cd.has_method(&"is_campaign_chamber_mode"):
		return bool(cd.call(&"is_campaign_chamber_mode"))
	var gs: Node = _get_autoload(&"GameState")
	if not is_instance_valid(gs):
		return false
	var has_meta_gm: bool = gs.has_meta(&"game_mode")
	var gm: Variant = gs.get_meta(&"game_mode") if has_meta_gm else gs.get(&"game_mode")
	var is_gm_campaign: bool = (
		(gm is StringName and (gm as StringName) == &"campaign")
		or (gm is String and StringName((gm as String).strip_edges().to_lower()) == &"campaign")
	)
	if not is_gm_campaign:
		return false
	if has_meta_gm:
		return true
	var tree: SceneTree = get_tree() if is_inside_tree() else null
	if tree != null:
		if tree.get_first_node_in_group(&"campaign_world") != null or tree.get_first_node_in_group(&"campaign_chamber") != null:
			return true
		if tree.get_first_node_in_group(&"main_world") != null:
			return false
		var cur_mid_v: Variant = gs.get(&"current_mission_id")
		var cur_mid: String = String(cur_mid_v).strip_edges() if cur_mid_v != null else ""
		if cur_mid.to_upper().begins_with("L"):
			return true
		var cur_scene: Node = tree.current_scene
		if is_instance_valid(cur_scene):
			var sc_name: String = String(cur_scene.name)
			var sc_path: String = cur_scene.scene_file_path
			if sc_name.contains("Campaign") or sc_path.contains("CampaignWorld") or sc_path.contains("levels/stages/"):
				return true
			if (
				sc_name == "E2ERunner"
				or sc_name == "Tier5Runner"
				or sc_name == "SmokeTestRunner"
				or sc_name == "VisualCaptureHarness"
			):
				return false
	return true


func _is_panopticon_extinguished_live() -> bool:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var ec_var: Variant = gs.get(&"ending_choice")
		if ec_var is StringName and (ec_var as StringName) == SchemasScript.ENDING_A_HARD_RESET:
			return true
	return _panopticon_extinguished_by_signal


func _is_sovereign_mode_live() -> bool:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var ec_var: Variant = gs.get(&"ending_choice")
		if ec_var is StringName and (ec_var as StringName) == SchemasScript.ENDING_B_ROOT_ACCESS:
			return true
	return _sovereign_mode_by_signal


func _is_m06_curse_disabled_live() -> bool:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var mid_var: Variant = gs.get(&"current_mission_id")
		var idx_var: Variant = gs.get(&"current_objective_index")
		if mid_var is StringName and (mid_var as StringName) == SchemasScript.MISSION_M06:
			if idx_var is int and int(idx_var) >= 2:
				return true

	var mm: Node = _get_autoload(&"MissionManager")
	if mm != null and mm.has_method(&"get_active_mission_id") and mm.has_method(&"get_active_step_index"):
		var mm_id: Variant = mm.call(&"get_active_mission_id")
		var mm_idx: Variant = mm.call(&"get_active_step_index")
		if mm_id is StringName and (mm_id as StringName) == SchemasScript.MISSION_M06:
			if mm_idx is int and int(mm_idx) >= 2:
				return true

	return _m06_curse_disabled_by_signal


func _connect_event_bus_signals() -> void:
	if _signals_connected:
		return
	var eb: Node = _get_autoload(&"EventBus")
	if eb == null:
		return
	if eb.has_signal(&"heat_level_changed") and not eb.is_connected(&"heat_level_changed", _on_heat_level_changed):
		eb.connect(&"heat_level_changed", _on_heat_level_changed)
	if eb.has_signal(&"mission_started") and not eb.is_connected(&"mission_started", _on_mission_started):
		eb.connect(&"mission_started", _on_mission_started)
	if eb.has_signal(&"mission_objective_updated") and not eb.is_connected(&"mission_objective_updated", _on_mission_objective_updated):
		eb.connect(&"mission_objective_updated", _on_mission_objective_updated)
	if eb.has_signal(&"ending_triggered") and not eb.is_connected(&"ending_triggered", _on_ending_triggered):
		eb.connect(&"ending_triggered", _on_ending_triggered)
	if eb.has_signal(&"weather_state_changed") and not eb.is_connected(&"weather_state_changed", _on_weather_state_changed):
		eb.connect(&"weather_state_changed", _on_weather_state_changed)
	_signals_connected = true


func _disconnect_event_bus_signals() -> void:
	if not _signals_connected:
		return
	var eb: Node = _get_autoload(&"EventBus")
	if eb != null:
		if eb.is_connected(&"heat_level_changed", _on_heat_level_changed):
			eb.disconnect(&"heat_level_changed", _on_heat_level_changed)
		if eb.is_connected(&"mission_started", _on_mission_started):
			eb.disconnect(&"mission_started", _on_mission_started)
		if eb.is_connected(&"mission_objective_updated", _on_mission_objective_updated):
			eb.disconnect(&"mission_objective_updated", _on_mission_objective_updated)
		if eb.is_connected(&"ending_triggered", _on_ending_triggered):
			eb.disconnect(&"ending_triggered", _on_ending_triggered)
		if eb.is_connected(&"weather_state_changed", _on_weather_state_changed):
			eb.disconnect(&"weather_state_changed", _on_weather_state_changed)
	_signals_connected = false


func _on_heat_level_changed(stars: int, _heat_score: float) -> void:
	_cached_heat_stars = clampi(stars, 0, 5)
	if _cached_heat_stars == 0:
		_curse_cooldown_remaining = 0.0
		_curse_impulse_cooldown = 0.0


func _on_mission_started(_mission_id: StringName, _title: String, _objective_text: String) -> void:
	_m06_curse_disabled_by_signal = false
	_m06_signal_saw_gamestate = false


func _on_mission_objective_updated(mission_id: StringName, step_index: int, objective_text: String, _waypoint: Vector3) -> void:
	var upper_obj: String = objective_text.to_upper()
	var is_nexus_descend: bool = (
		mission_id == SchemasScript.MISSION_M06
		and (step_index >= 2 or upper_obj.contains("DESCEND_INTO_NEXUS") or upper_obj.contains("DESCEND"))
	)
	_m06_curse_disabled_by_signal = is_nexus_descend
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var mid_var: Variant = gs.get(&"current_mission_id")
		_m06_signal_saw_gamestate = (mid_var is StringName and (mid_var as StringName) == SchemasScript.MISSION_M06)


func _on_ending_triggered(ending_id: StringName) -> void:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var ec_var: Variant = gs.get(&"ending_choice")
		_ending_signal_saw_gamestate = (ec_var is StringName and (ec_var as StringName) == ending_id)

	if ending_id == SchemasScript.ENDING_A_HARD_RESET:
		_panopticon_extinguished_by_signal = true
		_sovereign_mode_by_signal = false
		_clear_lock_state(true)
		_update_beam_visuals(1.0)
	elif ending_id == SchemasScript.ENDING_B_ROOT_ACCESS:
		_sovereign_mode_by_signal = true
		_panopticon_extinguished_by_signal = false
		_clear_lock_state(true)
		_update_beam_visuals(1.0)


func _on_weather_state_changed(weather_id: StringName, rain_wetness: float) -> void:
	# Purely cosmetic volumetric fog energy boost during storms; NEVER alters gameplay LOS.
	if weather_id == SchemasScript.WEATHER_WABASH_STORM:
		_weather_fog_energy_boost = 0.30
	elif is_finite(rain_wetness) and rain_wetness > 0.7:
		_weather_fog_energy_boost = 0.15
	else:
		_weather_fog_energy_boost = 0.0


func _play_sfx_3d_guarded(patch_id: StringName, world_pos: Vector3, pitch_scale: float, volume_db: float) -> void:
	if _is_headless_dummy():
		return
	if AudioServer.get_driver_name() == "Dummy":
		return
	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if synth == null:
		return
	if synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", patch_id, world_pos, volume_db, pitch_scale)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, volume_db, pitch_scale)


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))


func _is_headless_dummy() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	if RenderingServer.get_rendering_device() == null:
		return true
	return false
