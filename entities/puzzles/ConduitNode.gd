class_name ConduitNode
extends StaticBody3D
## Multi-Mode Weapon-Reactive Systemic Puzzle Conduit (M4 / Division 3D-1).
## Supports 4 bespoke weapon-reactive puzzle archetypes centered around local (0, 0, 0):
##   1. &"arc_bridge"      — Powered by Coil-Nailer Arc-Pin / EMP or [Q] Short-Circuit.
##   2. &"cryo_turbine"    — 4.0m fan_blades or 75C steam_jet aperture frozen by Cryo-Scatter.
##   3. &"plasma_cryolock" — -196C crystalline ice seal vaporized permanently by Plasma or Thermite.
##   4. &"rail_breaker"    — Armored dielectric glass box + inner FuseCore shattered by Lorentz Railgun.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const VALID_CONDUIT_TYPES: Array[StringName] = [
	&"arc_bridge",
	&"cryo_turbine",
	&"plasma_cryolock",
	&"rail_breaker",
]

const VALID_TURBINE_SUBMODES: Array[StringName] = [
	&"fan_blades",
	&"steam_jet",
]

const TURBINE_DPS: float = 28.0
const TURBINE_PUSH_ACCEL: float = 18.0
const TURBINE_MAX_PUSH_SPEED: float = 12.0
const TURBINE_ROTOR_RAD_PER_SEC: float = 9.5
const VAPORIZE_DURATION_SEC: float = 0.95

const COLOR_ARC_CYAN: Color = Color(0.16, 0.90, 1.00, 1.0)
const COLOR_ARC_GOLD: Color = Color(1.00, 0.78, 0.20, 1.0)
const COLOR_STANDBY_AMBER: Color = Color(0.96, 0.56, 0.14, 1.0)
const COLOR_CRYO_RIME: Color = Color(0.32, 0.88, 1.00, 1.0)
const COLOR_STEAM_WARM: Color = Color(0.96, 0.64, 0.34, 1.0)
const COLOR_RAIL_CORE: Color = Color(1.00, 0.76, 0.18, 1.0)

signal conduit_state_changed(node_id: StringName, is_active: bool)


## Inner StaticBody3D proxy for DielectricGlassBody in &"rail_breaker" mode.
## Extends StaticBody3D (a CollisionObject3D) with 0 shapes and 0 children as a sibling
## of FuseCore so ProjectileManager._collect_owner_exclude_rids stops at this proxy
## and never walks up to ConduitNode to exclude FuseCore's RID during piercing rail shots.
class _GlassShieldProxy extends StaticBody3D:
	func apply_damage(
		amt: float,
		_pos: Vector3 = Vector3.ZERO,
		_src: Node = null,
		damage_type: StringName = &"kinetic",
		_wp: bool = false
	) -> float:
		if is_finite(amt) and amt > 0.0 and damage_type == &"railgun":
			return 1.0
		return 0.0


# ==============================================================================
# Exported Configuration & Public Damage Flag
# ==============================================================================

@export var node_id: StringName = &"CONDUIT_NODE_01":
	set(value):
		node_id = value if value != &"" else &"CONDUIT_NODE_01"
		_refresh_prompt_meta()

var _conduit_type: StringName = &"arc_bridge"
@export var conduit_type: StringName = &"arc_bridge":
	get:
		return _conduit_type
	set(value):
		if not VALID_CONDUIT_TYPES.has(value):
			return
		var changed: bool = (_conduit_type != value)
		if not is_node_ready():
			_conduit_type = value
			return
		if not changed:
			return
		var was_powered: bool = is_powered()
		_reset_state_vars()
		_conduit_type = value
		_ensure_hierarchy()
		_rebuild_mode_layout()
		sync_jolt_transforms()
		if was_powered:
			conduit_state_changed.emit(node_id, false)

var _active_duration_sec: float = 12.0
@export var active_duration_sec: float = 12.0:
	get:
		return _active_duration_sec
	set(value):
		if not is_finite(value):
			return
		_active_duration_sec = value
		if is_node_ready():
			_refresh_prompt_meta()

var _latch_permanent: bool = false
@export var latch_permanent: bool = false:
	get:
		return _latch_permanent
	set(value):
		var changed: bool = (_latch_permanent != value)
		_latch_permanent = value
		if not is_node_ready():
			return
		if not _latch_permanent:
			if _conduit_type == &"arc_bridge" and _is_arc_active and _arc_timer <= 0.0 and _active_duration_sec > 0.0:
				_arc_timer = _active_duration_sec
			elif _conduit_type == &"cryo_turbine" and _is_frozen and _freeze_timer <= 0.0 and _freeze_duration_sec > 0.0:
				_freeze_timer = _freeze_duration_sec
		if changed:
			_ensure_hierarchy()
			_rebuild_mode_layout()
			sync_jolt_transforms()

var _turbine_submode: StringName = &"fan_blades"
@export var turbine_submode: StringName = &"fan_blades":
	get:
		return _turbine_submode
	set(value):
		if not VALID_TURBINE_SUBMODES.has(value):
			return
		var changed: bool = (_turbine_submode != value)
		_turbine_submode = value
		if is_node_ready() and changed:
			_ensure_hierarchy()
			_rebuild_mode_layout()
			sync_jolt_transforms()

var _freeze_duration_sec: float = 12.0
@export var freeze_duration_sec: float = 12.0:
	get:
		return _freeze_duration_sec
	set(value):
		if not is_finite(value):
			return
		_freeze_duration_sec = value
		if is_node_ready():
			_refresh_prompt_meta()

var _melt_threshold_damage: float = 20.0
@export var melt_threshold_damage: float = 20.0:
	get:
		return _melt_threshold_damage
	set(value):
		if not is_finite(value):
			return
		_melt_threshold_damage = value

@export var locked_target_path: NodePath = NodePath()

var is_damageable: bool = true

# ==============================================================================
# Runtime State Variables
# ==============================================================================

var _is_arc_active: bool = false
var _arc_timer: float = 0.0

var _is_frozen: bool = false
var _freeze_timer: float = 0.0

var _is_melted: bool = false
var _thermal_damage_accum: float = 0.0
var _vaporize_timer: float = 0.0

var _is_shattered: bool = false

var _anim_time: float = 0.0
var _last_state_sfx_frame: int = -1
var _hierarchy_built: bool = false

var _built_arc_visuals: bool = false
var _built_turbine_visuals: bool = false
var _built_cryolock_visuals: bool = false
var _built_rail_visuals: bool = false

# ==============================================================================
# Child Node & Shape/Material References
# ==============================================================================

var _root_shape: CollisionShape3D = null
var _root_box: BoxShape3D = null

var _interact_area: Area3D = null
var _interact_shape: CollisionShape3D = null
var _interact_box: BoxShape3D = null

var _splash_sensor_body: StaticBody3D = null
var _splash_sensor_shape: CollisionShape3D = null
var _splash_sensor_box: BoxShape3D = null

var _hazard_blocker_body: StaticBody3D = null
var _hazard_blocker_shape: CollisionShape3D = null
var _hazard_blocker_box: BoxShape3D = null

var _hazard_area: Area3D = null
var _hazard_area_shape: CollisionShape3D = null
var _hazard_area_box: BoxShape3D = null
var _hazard_shape_query: PhysicsShapeQueryParameters3D = null

var _glass_shield_proxy: _GlassShieldProxy = null

var _dielectric_glass_body: StaticBody3D = null
var _dielectric_glass_shape: CollisionShape3D = null
var _dielectric_glass_box: BoxShape3D = null

var _fuse_core: Area3D = null
var _fuse_core_shape: CollisionShape3D = null
var _fuse_core_sphere: SphereShape3D = null

var _visual_root: Node3D = null
var _status_light: OmniLight3D = null

# Mode 1 visuals
var _arc_group: Node3D = null
var _arc_base_mesh: MeshInstance3D = null
var _arc_electrodes_mesh: MeshInstance3D = null
var _arc_ceramics_mesh: MeshInstance3D = null
var _arc_plasma_mesh: MeshInstance3D = null
var _arc_status_ring_mesh: MeshInstance3D = null
var _mat_arc_plasma: StandardMaterial3D = null
var _mat_arc_status: StandardMaterial3D = null

# Mode 2 visuals
var _turbine_group: Node3D = null
var _turbine_shroud_mesh: MeshInstance3D = null
var _turbine_rotor_pivot: Node3D = null
var _turbine_rotor_mesh: MeshInstance3D = null
var _steam_manifold_mesh: MeshInstance3D = null
var _steam_plume_mesh: MeshInstance3D = null
var _rime_ice_mesh: MeshInstance3D = null
var _mat_steam_plume: StandardMaterial3D = null
var _mat_rime_ice: StandardMaterial3D = null

# Mode 3 visuals
var _cryolock_group: Node3D = null
var _cryo_pedestal_mesh: MeshInstance3D = null
var _cryo_ice_block_mesh: MeshInstance3D = null
var _vaporize_steam_mesh: MeshInstance3D = null
var _mat_cryolock_ice: StandardMaterial3D = null
var _mat_vaporize_steam: StandardMaterial3D = null

# Mode 4 visuals
var _rail_group: Node3D = null
var _breaker_frame_mesh: MeshInstance3D = null
var _breaker_glass_mesh: MeshInstance3D = null
var _breaker_cracked_glass_mesh: MeshInstance3D = null
var _fuse_core_intact_mesh: MeshInstance3D = null
var _fuse_core_shattered_mesh: MeshInstance3D = null
var _mat_fuse_intact: StandardMaterial3D = null


# ==============================================================================
# Lifecycle & Immediate Jolt Transform Synchronization
# ==============================================================================

func _ready() -> void:
	set_notify_transform(true)
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")
	_ensure_hierarchy()
	_rebuild_mode_layout()
	sync_jolt_transforms()


func _exit_tree() -> void:
	_hazard_shape_query = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		sync_jolt_transforms()


func sync_jolt_transforms() -> void:
	if not is_inside_tree():
		return
	_sync_node_jolt_recursive(self)


func _sync_node_jolt_recursive(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is StaticBody3D:
		var sb: StaticBody3D = node as StaticBody3D
		if sb.is_inside_tree() and sb.global_transform.is_finite():
			var b_rid: RID = sb.get_rid()
			if b_rid.is_valid():
				PhysicsServer3D.body_set_state(
					b_rid,
					PhysicsServer3D.BODY_STATE_TRANSFORM,
					sb.global_transform
				)
	elif node is Area3D:
		var ar: Area3D = node as Area3D
		if ar.is_inside_tree() and ar.global_transform.is_finite():
			var a_rid: RID = ar.get_rid()
			if a_rid.is_valid():
				PhysicsServer3D.area_set_transform(a_rid, ar.global_transform)

	for child: Node in node.get_children():
		_sync_node_jolt_recursive(child)


# ==============================================================================
# Physics & Visual Tick Loops
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if _conduit_type == &"arc_bridge" and _is_arc_active:
		if not _latch_permanent and _active_duration_sec > 0.0:
			_arc_timer -= delta
			if _arc_timer <= 0.0:
				_arc_timer = 0.0
				_is_arc_active = false
				_apply_mode_state()
				conduit_state_changed.emit(node_id, false)

	elif _conduit_type == &"cryo_turbine":
		if _is_frozen:
			if not _latch_permanent and _freeze_duration_sec > 0.0:
				_freeze_timer -= delta
				if _freeze_timer <= 0.0:
					_freeze_timer = 0.0
					_is_frozen = false
					_apply_mode_state()
					sync_jolt_transforms()
					conduit_state_changed.emit(node_id, false)
		else:
			_apply_turbine_hazard(delta)

	if _vaporize_timer > 0.0:
		_vaporize_timer = maxf(0.0, _vaporize_timer - delta)
		_update_vaporize_animation()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	_anim_time += dt

	if _conduit_type == &"arc_bridge" and _is_arc_active:
		if is_instance_valid(_arc_plasma_mesh):
			var flicker: float = 0.90 + 0.16 * sin(_anim_time * 43.0) + 0.08 * cos(_anim_time * 71.0)
			_arc_plasma_mesh.scale = Vector3(1.0, clampf(flicker, 0.72, 1.25), clampf(1.9 - flicker, 0.72, 1.25))
			_arc_plasma_mesh.rotation.x = sin(_anim_time * 29.0) * 0.22
		if _mat_arc_plasma != null:
			_mat_arc_plasma.emission_energy_multiplier = 4.4 + 1.4 * sin(_anim_time * 37.0)
		if is_instance_valid(_status_light):
			_status_light.light_energy = 2.1 + 0.45 * sin(_anim_time * 31.0)

	elif _conduit_type == &"cryo_turbine" and not _is_frozen:
		if _turbine_submode == &"fan_blades" and is_instance_valid(_turbine_rotor_pivot):
			_turbine_rotor_pivot.rotation.z = wrapf(
				_turbine_rotor_pivot.rotation.z + dt * TURBINE_ROTOR_RAD_PER_SEC,
				-PI,
				PI
			)
		elif _turbine_submode == &"steam_jet" and is_instance_valid(_steam_plume_mesh):
			var pulse_s: float = 0.96 + 0.07 * sin(_anim_time * 18.0)
			var pulse_y: float = 0.97 + 0.05 * cos(_anim_time * 23.0)
			_steam_plume_mesh.scale = Vector3(pulse_s, pulse_y, pulse_s)

	elif _conduit_type == &"rail_breaker" and not _is_shattered:
		if _mat_fuse_intact != null:
			_mat_fuse_intact.emission_energy_multiplier = 3.2 + 0.75 * sin(_anim_time * 6.5)


# ==============================================================================
# Universal State & Interaction API
# ==============================================================================

func is_powered() -> bool:
	match _conduit_type:
		&"arc_bridge":
			return _is_arc_active
		&"cryo_turbine":
			return _is_frozen
		&"plasma_cryolock":
			return _is_melted
		&"rail_breaker":
			return _is_shattered
		_:
			return false


func is_active() -> bool:
	return is_powered()


func is_frozen() -> bool:
	return _is_frozen


func is_melted() -> bool:
	return _is_melted


func is_shattered() -> bool:
	return _is_shattered


func reset_conduit() -> void:
	var was_powered: bool = is_powered()
	_reset_state_vars()
	if _hierarchy_built or is_node_ready():
		_ensure_hierarchy()
		_rebuild_mode_layout()
		sync_jolt_transforms()
	if was_powered:
		conduit_state_changed.emit(node_id, false)


func get_interaction_prompt() -> String:
	match _conduit_type:
		&"arc_bridge":
			if _is_arc_active:
				if _latch_permanent or _active_duration_sec <= 0.0:
					return "Arc Bridge · POWERED · LATCHED"
				return "Arc Bridge · POWERED · %.1fs" % maxf(0.0, _arc_timer)
			return "Arc Bridge · UNPOWERED · [RMB] Coil Arc-Pin or [Q] Short-Circuit"

		&"cryo_turbine":
			var prefix: String = "Steam Manifold" if _turbine_submode == &"steam_jet" else "Cryo-Turbine"
			if _is_frozen:
				if _latch_permanent or _freeze_duration_sec <= 0.0:
					return "%s · FROZEN SOLID · SAFE PASSAGE" % prefix
				return "%s · FROZEN · %.1fs" % [prefix, maxf(0.0, _freeze_timer)]
			if _turbine_submode == &"steam_jet":
				return "Steam Manifold · 75C SCALDING JET · Freeze with Cryo-Scatter"
			return "Cryo-Turbine · LETHAL ROTOR · Freeze with Cryo-Scatter"

		&"plasma_cryolock":
			if _is_melted:
				return "Cryo-Lock · VAPORIZED · UNLOCKED"
			return "Cryo-Lock · -196C ICE SEAL · Melt with Zucrow Plasma or Thermite"

		&"rail_breaker":
			if _is_shattered:
				return "Dielectric Breaker · FUSE SHATTERED · CIRCUIT OPEN"
			return "Dielectric Breaker · ARMORED GLASS · Pierce with Lorentz Railgun"

	return "Conduit Node · STANDBY"


func interact(_actor: Node = null) -> bool:
	_play_sfx_3d(&"sfx_ui_click", -4.0)
	return false


# ==============================================================================
# Systemic Weapon, Status & Quickhack Receivers
# ==============================================================================

func apply_damage(
	amount: float,
	_hit_pos: Vector3 = Vector3.ZERO,
	_source: Node = null,
	damage_type: StringName = &"kinetic",
	_is_weakpoint: bool = false
) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0

	match _conduit_type:
		&"arc_bridge":
			if damage_type == &"emp":
				_activate_arc_bridge(&"emp_blast")
				return amount
			return 0.0

		&"cryo_turbine":
			if damage_type == &"cryo":
				_activate_cryo_freeze()
				return amount
			return 0.0

		&"plasma_cryolock":
			if _is_melted:
				return 0.0
			if damage_type != &"plasma" and damage_type != &"thermite":
				return 0.0
			_thermal_damage_accum += amount
			var threshold: float = (
				_melt_threshold_damage
				if (is_finite(_melt_threshold_damage) and _melt_threshold_damage > 0.0)
				else 20.0
			)
			if _thermal_damage_accum >= threshold:
				_trigger_cryolock_melt()
			else:
				_update_partial_melt_visual(threshold)
			return amount

		&"rail_breaker":
			if _is_shattered or damage_type != &"railgun":
				return 0.0
			_trigger_rail_breaker_shatter()
			return amount

	return 0.0


func apply_emp(duration_sec: float = 4.0, damage: float = 0.0, _source: Node = null) -> void:
	if _conduit_type != &"arc_bridge":
		return
	var valid_dur: bool = is_finite(duration_sec) and duration_sec > 0.0
	var valid_dmg: bool = is_finite(damage) and damage > 0.0
	if not valid_dur and not valid_dmg:
		return
	_activate_arc_bridge(&"emp_blast")


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if _conduit_type != &"cryo_turbine":
		return
	if not is_finite(stacks) or stacks <= 0.0:
		return
	_activate_cryo_freeze()


func apply_quickhack(hack_id: StringName, _hacker: Node = null, _params: Dictionary = {}) -> bool:
	if _conduit_type != &"arc_bridge":
		return false
	if hack_id != SchemasScript.HACK_SHORT_CIRCUIT:
		return false
	_activate_arc_bridge(&"hack_execute")
	return true


# ==============================================================================
# Mode Transition Handlers
# ==============================================================================

func _reset_state_vars() -> void:
	_is_arc_active = false
	_arc_timer = 0.0
	_is_frozen = false
	_freeze_timer = 0.0
	_is_melted = false
	_thermal_damage_accum = 0.0
	_vaporize_timer = 0.0
	_is_shattered = false


func _activate_arc_bridge(sfx_id: StringName) -> void:
	var was_active: bool = _is_arc_active
	_is_arc_active = true
	if not _latch_permanent and _active_duration_sec > 0.0:
		_arc_timer = _active_duration_sec
	else:
		_arc_timer = 0.0

	_apply_mode_state()
	if not was_active:
		_play_throttled_state_sfx(sfx_id)
		conduit_state_changed.emit(node_id, true)


func _activate_cryo_freeze() -> void:
	var was_frozen: bool = _is_frozen
	_is_frozen = true
	if not _latch_permanent and _freeze_duration_sec > 0.0:
		_freeze_timer = _freeze_duration_sec
	else:
		_freeze_timer = 0.0

	_apply_mode_state()
	sync_jolt_transforms()
	if not was_frozen:
		_play_throttled_state_sfx(&"sfx_cryo_scatter")
		conduit_state_changed.emit(node_id, true)


func _trigger_cryolock_melt() -> void:
	if _is_melted:
		return
	_is_melted = true
	_vaporize_timer = VAPORIZE_DURATION_SEC
	_apply_mode_state()
	_update_vaporize_animation()
	sync_jolt_transforms()
	_play_sfx_3d(&"thermite_blast", 0.0)
	_unlock_linked_target()
	conduit_state_changed.emit(node_id, true)


func _unlock_linked_target() -> void:
	if locked_target_path.is_empty():
		return
	var tgt: Node = get_node_or_null(locked_target_path)
	if is_instance_valid(tgt):
		if tgt.has_method(&"unlock"):
			tgt.call(&"unlock")
		elif tgt.has_method(&"set_powered"):
			tgt.call(&"set_powered", true)


func _trigger_rail_breaker_shatter() -> void:
	if _is_shattered:
		return
	_is_shattered = true
	_apply_mode_state()
	sync_jolt_transforms()
	_play_sfx_3d(&"weakpoint_crit", 0.0)
	conduit_state_changed.emit(node_id, true)


func _update_partial_melt_visual(threshold: float) -> void:
	if not is_instance_valid(_cryo_ice_block_mesh) or threshold <= 0.0:
		return
	var ratio: float = clampf(_thermal_damage_accum / threshold, 0.0, 0.95)
	var shrink: float = lerpf(1.0, 0.72, ratio)
	_cryo_ice_block_mesh.scale = Vector3(shrink, shrink, shrink)
	if _mat_cryolock_ice != null:
		_mat_cryolock_ice.albedo_color.a = lerpf(0.76, 0.48, ratio)


func _update_vaporize_animation() -> void:
	if not is_instance_valid(_vaporize_steam_mesh):
		return
	if _vaporize_timer <= 0.0:
		_vaporize_steam_mesh.visible = false
		return
	_vaporize_steam_mesh.visible = true
	var t: float = 1.0 - clampf(_vaporize_timer / VAPORIZE_DURATION_SEC, 0.0, 1.0)
	var exp_scale: float = lerpf(0.65, 2.35, t)
	_vaporize_steam_mesh.scale = Vector3(exp_scale, lerpf(0.70, 2.10, t), exp_scale)
	if _mat_vaporize_steam != null:
		_mat_vaporize_steam.albedo_color.a = (1.0 - t) * 0.52
		_mat_vaporize_steam.emission_energy_multiplier = (1.0 - t) * 1.35


# ==============================================================================
# Cryo-Turbine Hazard Volume (28 DPS + Gentle Pushback)
# ==============================================================================

func _apply_turbine_hazard(delta: float) -> void:
	if _conduit_type != &"cryo_turbine" or _is_frozen:
		return
	if not is_inside_tree():
		return

	var dmg_dt: float = clampf(delta, 0.0, 1.0)
	var push_dt: float = clampf(delta, 0.0, 0.1)
	if dmg_dt <= 0.0:
		return

	var hit_bodies: Dictionary = {}
	if is_instance_valid(_hazard_area) and _hazard_area.monitoring:
		var overlapping: Array[Node3D] = _hazard_area.get_overlapping_bodies()
		for body: Node3D in overlapping:
			if is_instance_valid(body) and body.is_inside_tree():
				hit_bodies[body.get_instance_id()] = body

	var w3d: World3D = get_world_3d()
	if w3d != null and is_instance_valid(_hazard_area) and _hazard_area_box != null:
		var space_state: PhysicsDirectSpaceState3D = w3d.direct_space_state
		if space_state != null and _hazard_area.global_transform.is_finite():
			if _hazard_shape_query == null:
				_hazard_shape_query = PhysicsShapeQueryParameters3D.new()
			_hazard_shape_query.shape = _hazard_area_box
			_hazard_shape_query.transform = _hazard_area.global_transform
			_hazard_shape_query.collision_mask = (
				PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.ENEMIES_NPCS
			)
			_hazard_shape_query.collide_with_bodies = true
			_hazard_shape_query.collide_with_areas = false
			var hits: Array[Dictionary] = space_state.intersect_shape(_hazard_shape_query, 16)
			for hit_dict: Dictionary in hits:
				var col_v: Variant = hit_dict.get("collider", null)
				if is_instance_valid(col_v) and col_v is Node3D:
					var col_n3d: Node3D = col_v as Node3D
					if col_n3d.is_inside_tree() and _is_point_near_turbine_hazard(col_n3d.global_position):
						hit_bodies[col_n3d.get_instance_id()] = col_n3d

	# Frame-0 SceneTree group fallback before Jolt kinematic broadphase ticks
	var tree: SceneTree = get_tree()
	if tree != null and global_transform.is_finite() and absf(global_transform.basis.determinant()) > 1e-6:
		var check_inv: Transform3D = global_transform.affine_inverse()
		var mask_pe: int = PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.ENEMIES_NPCS
		for grp: StringName in [&"player", &"enemies"]:
			for node: Node in tree.get_nodes_in_group(grp):
				if not (is_instance_valid(node) and node is CollisionObject3D):
					continue
				var co: CollisionObject3D = node as CollisionObject3D
				if not co.is_inside_tree() or (co.collision_layer & mask_pe) == 0:
					continue
				if "is_dead" in co and bool(co.get("is_dead")):
					continue
				var wpos: Vector3 = co.global_position
				if not wpos.is_finite():
					continue
				var lp_feet: Vector3 = check_inv * wpos
				var lp_mid: Vector3 = check_inv * (wpos + Vector3(0.0, 0.9, 0.0))
				var feet_in: bool = (
					lp_feet.is_finite()
					and absf(lp_feet.x) <= 2.25
					and absf(lp_feet.y) <= 1.95
					and absf(lp_feet.z) <= 1.65
				)
				var mid_in: bool = (
					lp_mid.is_finite()
					and absf(lp_mid.x) <= 2.25
					and absf(lp_mid.y) <= 1.95
					and absf(lp_mid.z) <= 1.65
				)
				if feet_in or mid_in:
					hit_bodies[co.get_instance_id()] = co

	if hit_bodies.is_empty():
		return

	var inv_xform: Transform3D = Transform3D.IDENTITY
	var has_valid_xform: bool = (
		global_transform.is_finite() and absf(global_transform.basis.determinant()) > 1e-6
	)
	if has_valid_xform:
		inv_xform = global_transform.affine_inverse()

	var dmg_amount: float = TURBINE_DPS * dmg_dt

	for key_v: Variant in hit_bodies.keys():
		var body_v: Variant = hit_bodies[key_v]
		if not (is_instance_valid(body_v) and body_v is Node3D):
			continue
		var body: Node3D = body_v as Node3D
		if body == self or is_ancestor_of(body):
			continue
		var body_pos: Vector3 = body.global_position if body.global_position.is_finite() else global_position

		if body.has_method(&"apply_damage"):
			body.call(&"apply_damage", dmg_amount, body_pos, self, &"kinetic")

		var push_dir: Vector3 = Vector3.BACK
		if has_valid_xform and body_pos.is_finite():
			var local_p: Vector3 = inv_xform * body_pos
			var side: float = 1.0 if local_p.z >= 0.0 else -1.0
			var raw_push: Vector3 = global_transform.basis.z * side
			if raw_push.is_finite() and raw_push.length_squared() > 1e-6:
				push_dir = raw_push.normalized()

		if body is CharacterBody3D:
			var cb: CharacterBody3D = body as CharacterBody3D
			var cur_vel: Vector3 = cb.velocity if cb.velocity.is_finite() else Vector3.ZERO
			var next_vel: Vector3 = cur_vel + push_dir * (TURBINE_PUSH_ACCEL * push_dt)
			if not next_vel.is_finite():
				next_vel = Vector3.ZERO
			elif next_vel.length() > TURBINE_MAX_PUSH_SPEED:
				var horiz_cap: Vector3 = next_vel.normalized() * TURBINE_MAX_PUSH_SPEED
				next_vel = horiz_cap
			cb.velocity = next_vel


func _is_point_near_turbine_hazard(world_pos: Vector3) -> bool:
	if not world_pos.is_finite() or not global_transform.is_finite():
		return false
	if absf(global_transform.basis.determinant()) <= 1e-6:
		return world_pos.distance_squared_to(global_position) <= 12.0
	var local_p: Vector3 = global_transform.affine_inverse() * world_pos
	if not local_p.is_finite():
		return false
	return absf(local_p.x) <= 2.5 and absf(local_p.y) <= 3.2 and absf(local_p.z) <= 2.2


# ==============================================================================
# Self-Construction & Dynamic Mode Layout Builder
# ==============================================================================

func _ensure_hierarchy() -> void:
	if _hierarchy_built and is_instance_valid(_root_shape) and is_instance_valid(_visual_root):
		return

	# 1. Root CollisionShape3D centered at (0, 0, 0)
	_root_shape = _ensure_collision_shape(self, "RootShape")
	if is_instance_valid(_root_shape.shape) and _root_shape.shape is BoxShape3D:
		_root_box = _root_shape.shape as BoxShape3D
	else:
		_root_box = BoxShape3D.new()
		_root_box.size = Vector3(0.92, 0.92, 0.52)
		_root_shape.shape = _root_box
	_root_shape.position = Vector3.ZERO

	# 2. InteractArea + InteractShape at (0, 0, 0)
	_interact_area = _ensure_area3d(self, "InteractArea")
	_interact_area.position = Vector3.ZERO
	_interact_area.set_meta(&"damage_owner", self)
	_interact_shape = _ensure_collision_shape(_interact_area, "InteractShape")
	if is_instance_valid(_interact_shape.shape) and _interact_shape.shape is BoxShape3D:
		_interact_box = _interact_shape.shape as BoxShape3D
	else:
		_interact_box = BoxShape3D.new()
		_interact_box.size = Vector3(1.10, 1.10, 0.72)
		_interact_shape.shape = _interact_box
	_interact_shape.position = Vector3.ZERO

	# 3. SplashSensorBody (DYNAMIC_PROPS inset sensor so AoE Thermite/EMP sphere queries hit)
	_splash_sensor_body = _ensure_static_body(self, "SplashSensorBody")
	_splash_sensor_body.position = Vector3.ZERO
	_splash_sensor_body.set_meta(&"damage_owner", self)
	_splash_sensor_shape = _ensure_collision_shape(_splash_sensor_body, "SplashSensorShape")
	if is_instance_valid(_splash_sensor_shape.shape) and _splash_sensor_shape.shape is BoxShape3D:
		_splash_sensor_box = _splash_sensor_shape.shape as BoxShape3D
	else:
		_splash_sensor_box = BoxShape3D.new()
		_splash_sensor_box.size = Vector3(0.84, 0.84, 0.44)
		_splash_sensor_shape.shape = _splash_sensor_box
	_splash_sensor_shape.position = Vector3.ZERO

	# 4. Cryo-Turbine HazardBlockerBody + HazardBlockerShape at (0, 0, 0)
	_hazard_blocker_body = _ensure_static_body(self, "HazardBlockerBody")
	_hazard_blocker_body.position = Vector3.ZERO
	_hazard_blocker_body.set_meta(&"damage_owner", self)
	if not _hazard_blocker_body.is_in_group(&"interactable"):
		_hazard_blocker_body.add_to_group(&"interactable")
	_hazard_blocker_shape = _ensure_collision_shape(_hazard_blocker_body, "HazardBlockerShape")
	if is_instance_valid(_hazard_blocker_shape.shape) and _hazard_blocker_shape.shape is BoxShape3D:
		_hazard_blocker_box = _hazard_blocker_shape.shape as BoxShape3D
	else:
		_hazard_blocker_box = BoxShape3D.new()
		_hazard_blocker_box.size = Vector3(3.80, 3.80, 0.70)
		_hazard_blocker_shape.shape = _hazard_blocker_box
	_hazard_blocker_shape.position = Vector3.ZERO

	# 5. Cryo-Turbine HazardArea + HazardAreaShape at (0, 0, 0)
	_hazard_area = _ensure_area3d(self, "HazardArea")
	_hazard_area.position = Vector3.ZERO
	_hazard_area_shape = _ensure_collision_shape(_hazard_area, "HazardAreaShape")
	if is_instance_valid(_hazard_area_shape.shape) and _hazard_area_shape.shape is BoxShape3D:
		_hazard_area_box = _hazard_area_shape.shape as BoxShape3D
	else:
		_hazard_area_box = BoxShape3D.new()
		_hazard_area_box.size = Vector3(3.80, 3.80, 2.60)
		_hazard_area_shape.shape = _hazard_area_box
	_hazard_area_shape.position = Vector3.ZERO

	# 6. Rail-Breaker _GlassShieldProxy (sibling of DielectricGlassBody & FuseCore, 0 shapes, 0 children)
	var existing_proxy: Node = get_node_or_null("GlassShieldProxy")
	if is_instance_valid(existing_proxy) and existing_proxy is _GlassShieldProxy:
		_glass_shield_proxy = existing_proxy as _GlassShieldProxy
	else:
		if is_instance_valid(existing_proxy):
			existing_proxy.name = "ObsoleteGlassProxy"
			existing_proxy.queue_free()
		_glass_shield_proxy = _GlassShieldProxy.new()
		_glass_shield_proxy.name = "GlassShieldProxy"
		add_child(_glass_shield_proxy)
	_glass_shield_proxy.position = Vector3.ZERO
	_glass_shield_proxy.collision_layer = 0
	_glass_shield_proxy.collision_mask = 0

	# 7. Rail-Breaker DielectricGlassBody + DielectricGlassShape at (0, 0, 0)
	_dielectric_glass_body = _ensure_static_body(self, "DielectricGlassBody")
	_dielectric_glass_body.position = Vector3.ZERO
	_dielectric_glass_body.set_meta(&"damage_owner", _glass_shield_proxy)
	_dielectric_glass_shape = _ensure_collision_shape(_dielectric_glass_body, "DielectricGlassShape")
	if is_instance_valid(_dielectric_glass_shape.shape) and _dielectric_glass_shape.shape is BoxShape3D:
		_dielectric_glass_box = _dielectric_glass_shape.shape as BoxShape3D
	else:
		_dielectric_glass_box = BoxShape3D.new()
		_dielectric_glass_box.size = Vector3(0.80, 0.80, 0.80)
		_dielectric_glass_shape.shape = _dielectric_glass_box
	_dielectric_glass_shape.position = Vector3.ZERO

	# 8. Rail-Breaker FuseCore + FuseCoreShape at (0, 0, 0)
	_fuse_core = _ensure_area3d(self, "FuseCore")
	_fuse_core.position = Vector3.ZERO
	_fuse_core.set_meta(&"damage_owner", self)
	_fuse_core_shape = _ensure_collision_shape(_fuse_core, "FuseCoreShape")
	if is_instance_valid(_fuse_core_shape.shape) and _fuse_core_shape.shape is SphereShape3D:
		_fuse_core_sphere = _fuse_core_shape.shape as SphereShape3D
	else:
		_fuse_core_sphere = SphereShape3D.new()
		_fuse_core_sphere.radius = 0.24
		_fuse_core_shape.shape = _fuse_core_sphere
	_fuse_core_shape.position = Vector3.ZERO

	# 9. VisualRoot + Mode Visual Subtrees + Shared StatusOmniLight
	_visual_root = _ensure_node3d(self, "VisualRoot")
	_visual_root.position = Vector3.ZERO

	_arc_group = _ensure_node3d(_visual_root, "ArcBridgeGroup")
	_turbine_group = _ensure_node3d(_visual_root, "CryoTurbineGroup")
	_cryolock_group = _ensure_node3d(_visual_root, "PlasmaCryoLockGroup")
	_rail_group = _ensure_node3d(_visual_root, "RailBreakerGroup")

	var existing_light: Node = _visual_root.get_node_or_null("StatusOmniLight")
	if is_instance_valid(existing_light) and existing_light is OmniLight3D:
		_status_light = existing_light as OmniLight3D
	else:
		if is_instance_valid(existing_light):
			existing_light.name = "ObsoleteLight"
			existing_light.queue_free()
		_status_light = OmniLight3D.new()
		_status_light.name = "StatusOmniLight"
		_visual_root.add_child(_status_light)
	_status_light.shadow_enabled = false
	_status_light.distance_fade_enabled = true
	_status_light.distance_fade_begin = 38.0
	_status_light.distance_fade_length = 12.0

	_hierarchy_built = true


func _rebuild_mode_layout() -> void:
	_ensure_hierarchy()
	_ensure_active_mode_visuals()
	_disable_all_mode_colliders()

	# Manage &"hackable" group strictly on &"arc_bridge" ONLY
	if _conduit_type == &"arc_bridge":
		if not is_in_group(&"hackable"):
			add_to_group(&"hackable")
	else:
		if is_in_group(&"hackable"):
			remove_from_group(&"hackable")

	if is_instance_valid(_arc_group):
		_arc_group.visible = (_conduit_type == &"arc_bridge")
	if is_instance_valid(_turbine_group):
		_turbine_group.visible = (_conduit_type == &"cryo_turbine")
	if is_instance_valid(_cryolock_group):
		_cryolock_group.visible = (_conduit_type == &"plasma_cryolock")
	if is_instance_valid(_rail_group):
		_rail_group.visible = (_conduit_type == &"rail_breaker")

	_apply_mode_state()


func _disable_all_mode_colliders() -> void:
	collision_layer = 0
	collision_mask = 0
	_set_shape_disabled(self, _root_shape, true)

	if is_instance_valid(_interact_area):
		_interact_area.collision_layer = 0
		_interact_area.collision_mask = 0
		_interact_area.monitoring = false
		_interact_area.monitorable = false
		if _interact_area.is_in_group(&"hackable"):
			_interact_area.remove_from_group(&"hackable")
		_set_shape_disabled(_interact_area, _interact_shape, true)

	if is_instance_valid(_splash_sensor_body):
		_splash_sensor_body.collision_layer = 0
		_splash_sensor_body.collision_mask = 0
		_set_shape_disabled(_splash_sensor_body, _splash_sensor_shape, true)

	if is_instance_valid(_hazard_blocker_body):
		_hazard_blocker_body.collision_layer = 0
		_hazard_blocker_body.collision_mask = 0
		_set_shape_disabled(_hazard_blocker_body, _hazard_blocker_shape, true)

	if is_instance_valid(_hazard_area):
		_hazard_area.collision_layer = 0
		_hazard_area.collision_mask = 0
		_hazard_area.monitoring = false
		_hazard_area.monitorable = false
		_set_shape_disabled(_hazard_area, _hazard_area_shape, true)

	if is_instance_valid(_glass_shield_proxy):
		_glass_shield_proxy.collision_layer = 0
		_glass_shield_proxy.collision_mask = 0

	if is_instance_valid(_dielectric_glass_body):
		_dielectric_glass_body.collision_layer = 0
		_dielectric_glass_body.collision_mask = 0
		_set_shape_disabled(_dielectric_glass_body, _dielectric_glass_shape, true)

	if is_instance_valid(_fuse_core):
		_fuse_core.collision_layer = 0
		_fuse_core.collision_mask = 0
		_fuse_core.monitoring = false
		_fuse_core.monitorable = false
		_fuse_core.set_meta(&"is_weakpoint", false)
		if _fuse_core.is_in_group(&"weakpoint"):
			_fuse_core.remove_from_group(&"weakpoint")
		_set_shape_disabled(_fuse_core, _fuse_core_shape, true)


func _apply_mode_state() -> void:
	match _conduit_type:
		&"arc_bridge":
			PhysicsLayersScript.configure_static(self)
			if _root_box != null:
				_root_box.size = Vector3(0.92, 0.92, 0.52)
			_set_shape_disabled(self, _root_shape, false)

			if is_instance_valid(_interact_area):
				PhysicsLayersScript.configure_interactable(_interact_area)
				_interact_area.monitoring = false
				_interact_area.monitorable = true
				_interact_area.set_meta(&"damage_owner", self)
				if not _interact_area.is_in_group(&"interactable"):
					_interact_area.add_to_group(&"interactable")
				if not _interact_area.is_in_group(&"hackable"):
					_interact_area.add_to_group(&"hackable")
				if _interact_box != null:
					_interact_box.size = Vector3(1.10, 1.10, 0.72)
				_set_shape_disabled(_interact_area, _interact_shape, false)

			if is_instance_valid(_splash_sensor_body):
				_splash_sensor_body.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS
				_splash_sensor_body.collision_mask = 0
				_splash_sensor_body.set_meta(&"damage_owner", self)
				if _splash_sensor_box != null:
					_splash_sensor_box.size = Vector3(0.84, 0.84, 0.44)
				_set_shape_disabled(_splash_sensor_body, _splash_sensor_shape, false)

			if is_instance_valid(_arc_plasma_mesh):
				_arc_plasma_mesh.visible = _is_arc_active
				if not _is_arc_active:
					_arc_plasma_mesh.scale = Vector3.ONE
					_arc_plasma_mesh.rotation = Vector3.ZERO

			if _mat_arc_status != null:
				var st_col: Color = COLOR_ARC_CYAN if _is_arc_active else COLOR_STANDBY_AMBER
				_mat_arc_status.albedo_color = st_col
				_mat_arc_status.emission = st_col
				_mat_arc_status.emission_energy_multiplier = 3.8 if _is_arc_active else 1.1

			if is_instance_valid(_status_light):
				_status_light.position = Vector3(0.0, 0.04, 0.22)
				_status_light.visible = true
				_status_light.light_color = COLOR_ARC_CYAN.lerp(COLOR_ARC_GOLD, 0.28) if _is_arc_active else COLOR_STANDBY_AMBER
				_status_light.light_energy = 2.2 if _is_arc_active else 0.45
				_status_light.omni_range = 5.5 if _is_arc_active else 2.2

		&"cryo_turbine":
			collision_layer = 0
			collision_mask = 0
			_set_shape_disabled(self, _root_shape, true)

			if is_instance_valid(_hazard_blocker_body):
				_hazard_blocker_body.set_meta(&"damage_owner", self)
				if not _hazard_blocker_body.is_in_group(&"interactable"):
					_hazard_blocker_body.add_to_group(&"interactable")
				if _hazard_blocker_body.is_in_group(&"hackable"):
					_hazard_blocker_body.remove_from_group(&"hackable")
				if _hazard_blocker_box != null:
					_hazard_blocker_box.size = Vector3(3.80, 3.80, 0.70)
				if _is_frozen:
					_hazard_blocker_body.collision_layer = 0
					_hazard_blocker_body.collision_mask = 0
					_set_shape_disabled(_hazard_blocker_body, _hazard_blocker_shape, true)
				else:
					PhysicsLayersScript.configure_static(_hazard_blocker_body)
					_set_shape_disabled(_hazard_blocker_body, _hazard_blocker_shape, false)

			if is_instance_valid(_hazard_area):
				if _hazard_area_box != null:
					_hazard_area_box.size = Vector3(3.80, 3.80, 2.60)
				if _is_frozen:
					_hazard_area.collision_layer = 0
					_hazard_area.collision_mask = 0
					_hazard_area.monitoring = false
					_hazard_area.monitorable = false
					_set_shape_disabled(_hazard_area, _hazard_area_shape, true)
				else:
					_hazard_area.collision_layer = 0
					_hazard_area.collision_mask = (
						PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.ENEMIES_NPCS
					)
					_hazard_area.monitoring = true
					_hazard_area.monitorable = false
					_set_shape_disabled(_hazard_area, _hazard_area_shape, false)

			var is_steam: bool = (_turbine_submode == &"steam_jet")
			if is_instance_valid(_turbine_shroud_mesh):
				_turbine_shroud_mesh.visible = not is_steam
			if is_instance_valid(_turbine_rotor_pivot):
				_turbine_rotor_pivot.visible = not is_steam
			if is_instance_valid(_steam_manifold_mesh):
				_steam_manifold_mesh.visible = is_steam
			if is_instance_valid(_steam_plume_mesh):
				_steam_plume_mesh.visible = is_steam and not _is_frozen
			if is_instance_valid(_rime_ice_mesh):
				_rime_ice_mesh.visible = _is_frozen

			if is_instance_valid(_status_light):
				_status_light.position = Vector3(0.0, 0.0, 0.35)
				_status_light.visible = true
				if _is_frozen:
					_status_light.light_color = COLOR_CRYO_RIME
					_status_light.light_energy = 2.0
					_status_light.omni_range = 6.2
				else:
					_status_light.light_color = COLOR_STEAM_WARM if is_steam else COLOR_STANDBY_AMBER
					_status_light.light_energy = 1.15
					_status_light.omni_range = 4.8

		&"plasma_cryolock":
			if _root_box != null:
				_root_box.size = Vector3(1.30, 1.50, 0.90)
			if _is_melted:
				collision_layer = 0
				collision_mask = 0
				_set_shape_disabled(self, _root_shape, true)

				if is_instance_valid(_interact_area):
					_interact_area.collision_layer = 0
					_interact_area.collision_mask = 0
					_interact_area.monitoring = false
					_interact_area.monitorable = false
					_set_shape_disabled(_interact_area, _interact_shape, true)

				if is_instance_valid(_splash_sensor_body):
					_splash_sensor_body.collision_layer = 0
					_splash_sensor_body.collision_mask = 0
					_set_shape_disabled(_splash_sensor_body, _splash_sensor_shape, true)
			else:
				PhysicsLayersScript.configure_static(self)
				_set_shape_disabled(self, _root_shape, false)

				if is_instance_valid(_interact_area):
					PhysicsLayersScript.configure_interactable(_interact_area)
					_interact_area.monitoring = false
					_interact_area.monitorable = true
					_interact_area.set_meta(&"damage_owner", self)
					if not _interact_area.is_in_group(&"interactable"):
						_interact_area.add_to_group(&"interactable")
					if _interact_area.is_in_group(&"hackable"):
						_interact_area.remove_from_group(&"hackable")
					if _interact_box != null:
						_interact_box.size = Vector3(1.45, 1.65, 1.05)
					_set_shape_disabled(_interact_area, _interact_shape, false)

				if is_instance_valid(_splash_sensor_body):
					_splash_sensor_body.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS
					_splash_sensor_body.collision_mask = 0
					_splash_sensor_body.set_meta(&"damage_owner", self)
					if _splash_sensor_box != null:
						_splash_sensor_box.size = Vector3(1.22, 1.42, 0.82)
					_set_shape_disabled(_splash_sensor_body, _splash_sensor_shape, false)

			if is_instance_valid(_cryo_pedestal_mesh):
				_cryo_pedestal_mesh.visible = not _is_melted
			if is_instance_valid(_cryo_ice_block_mesh):
				_cryo_ice_block_mesh.visible = not _is_melted
				if not _is_melted and _thermal_damage_accum <= 0.0:
					_cryo_ice_block_mesh.scale = Vector3.ONE
					if _mat_cryolock_ice != null:
						_mat_cryolock_ice.albedo_color.a = 0.76
			if is_instance_valid(_vaporize_steam_mesh) and _vaporize_timer <= 0.0:
				_vaporize_steam_mesh.visible = false

			if is_instance_valid(_status_light):
				_status_light.position = Vector3(0.0, 0.15, 0.35)
				_status_light.visible = not _is_melted
				_status_light.light_color = COLOR_CRYO_RIME
				_status_light.light_energy = 1.65
				_status_light.omni_range = 4.6

		&"rail_breaker":
			collision_layer = 0
			collision_mask = 0
			_set_shape_disabled(self, _root_shape, true)

			if is_instance_valid(_glass_shield_proxy):
				_glass_shield_proxy.collision_layer = 0
				_glass_shield_proxy.collision_mask = 0

			if is_instance_valid(_dielectric_glass_body):
				_dielectric_glass_body.set_meta(&"damage_owner", _glass_shield_proxy)
				if _dielectric_glass_box != null:
					_dielectric_glass_box.size = Vector3(0.80, 0.80, 0.80)
				if _is_shattered:
					_dielectric_glass_body.collision_layer = 0
					_dielectric_glass_body.collision_mask = 0
					_set_shape_disabled(_dielectric_glass_body, _dielectric_glass_shape, true)
				else:
					_dielectric_glass_body.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS
					_dielectric_glass_body.collision_mask = 0
					_set_shape_disabled(_dielectric_glass_body, _dielectric_glass_shape, false)

			if is_instance_valid(_fuse_core):
				_fuse_core.set_meta(&"damage_owner", self)
				if _fuse_core_sphere != null:
					_fuse_core_sphere.radius = 0.24
				if _is_shattered:
					_fuse_core.collision_layer = 0
					_fuse_core.collision_mask = 0
					_fuse_core.monitoring = false
					_fuse_core.monitorable = false
					_fuse_core.set_meta(&"is_weakpoint", false)
					if _fuse_core.is_in_group(&"weakpoint"):
						_fuse_core.remove_from_group(&"weakpoint")
					_set_shape_disabled(_fuse_core, _fuse_core_shape, true)
				else:
					_fuse_core.collision_layer = PhysicsLayersScript.INTERACT_HACK
					_fuse_core.collision_mask = 0
					_fuse_core.monitoring = false
					_fuse_core.monitorable = true
					_fuse_core.set_meta(&"is_weakpoint", true)
					if not _fuse_core.is_in_group(&"weakpoint"):
						_fuse_core.add_to_group(&"weakpoint")
					_set_shape_disabled(_fuse_core, _fuse_core_shape, false)

			if is_instance_valid(_breaker_glass_mesh):
				_breaker_glass_mesh.visible = not _is_shattered
			if is_instance_valid(_breaker_cracked_glass_mesh):
				_breaker_cracked_glass_mesh.visible = _is_shattered
			if is_instance_valid(_fuse_core_intact_mesh):
				_fuse_core_intact_mesh.visible = not _is_shattered
			if is_instance_valid(_fuse_core_shattered_mesh):
				_fuse_core_shattered_mesh.visible = _is_shattered

			if is_instance_valid(_status_light):
				_status_light.position = Vector3.ZERO
				_status_light.visible = true
				_status_light.light_color = COLOR_ARC_CYAN if _is_shattered else COLOR_RAIL_CORE
				_status_light.light_energy = 0.55 if _is_shattered else 1.85
				_status_light.omni_range = 2.4 if _is_shattered else 3.8

	_refresh_prompt_meta()


func _set_shape_disabled(co: CollisionObject3D, shape_node: CollisionShape3D, is_disabled: bool) -> void:
	if is_instance_valid(shape_node):
		shape_node.disabled = is_disabled
	if is_instance_valid(co):
		var owners: PackedInt32Array = co.get_shape_owners()
		for owner_id: int in owners:
			co.shape_owner_set_disabled(owner_id, is_disabled)


func _refresh_prompt_meta() -> void:
	var prompt: String = get_interaction_prompt()
	set_meta(&"interaction_label", prompt)
	if is_instance_valid(_interact_area):
		_interact_area.set_meta(&"interaction_label", prompt)
	if is_instance_valid(_hazard_blocker_body):
		_hazard_blocker_body.set_meta(&"interaction_label", prompt)


# ==============================================================================
# Procedural ArchPrimitives Mesh Construction (Lazy Per-Mode)
# ==============================================================================

func _ensure_active_mode_visuals() -> void:
	match _conduit_type:
		&"arc_bridge":
			if not _built_arc_visuals:
				_build_arc_bridge_visuals()
				_built_arc_visuals = true
		&"cryo_turbine":
			if not _built_turbine_visuals:
				_build_cryo_turbine_visuals()
				_built_turbine_visuals = true
		&"plasma_cryolock":
			if not _built_cryolock_visuals:
				_build_plasma_cryolock_visuals()
				_built_cryolock_visuals = true
		&"rail_breaker":
			if not _built_rail_visuals:
				_build_rail_breaker_visuals()
				_built_rail_visuals = true


func _build_arc_bridge_visuals() -> void:
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.24, 0.0, 0.0)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.08, 0.0, 0.0)

	var mat_obsidian: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()

	var mat_copper := StandardMaterial3D.new()
	mat_copper.vertex_color_use_as_albedo = false
	mat_copper.albedo_color = Color(0.76, 0.44, 0.22, 1.0)
	mat_copper.metallic = 0.92
	mat_copper.roughness = 0.26

	var mat_ceramic := StandardMaterial3D.new()
	mat_ceramic.vertex_color_use_as_albedo = false
	mat_ceramic.albedo_color = Color(0.84, 0.83, 0.79, 1.0)
	mat_ceramic.metallic = 0.05
	mat_ceramic.roughness = 0.22

	_mat_arc_plasma = StandardMaterial3D.new()
	_mat_arc_plasma.vertex_color_use_as_albedo = false
	_mat_arc_plasma.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_arc_plasma.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_arc_plasma.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_arc_plasma.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_arc_plasma.albedo_color = Color(0.24, 0.92, 1.00, 0.92)
	_mat_arc_plasma.emission_enabled = true
	_mat_arc_plasma.emission = COLOR_ARC_CYAN.lerp(COLOR_ARC_GOLD, 0.30)
	_mat_arc_plasma.emission_energy_multiplier = 4.6

	_mat_arc_status = StandardMaterial3D.new()
	_mat_arc_status.vertex_color_use_as_albedo = false
	_mat_arc_status.albedo_color = COLOR_STANDBY_AMBER
	_mat_arc_status.metallic = 0.20
	_mat_arc_status.roughness = 0.25
	_mat_arc_status.emission_enabled = true
	_mat_arc_status.emission = COLOR_STANDBY_AMBER
	_mat_arc_status.emission_energy_multiplier = 1.1

	# Obsidian insulator chassis
	var st_base: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_box(st_base, Vector3(0.0, 0.0, -0.14), Vector3(0.88, 0.86, 0.20), vc_bot, vc_top)
	ArchPrimitivesScript.add_box(st_base, Vector3(0.0, -0.36, 0.02), Vector3(0.90, 0.14, 0.48), vc_bot, vc_top)
	ArchPrimitivesScript.add_box(st_base, Vector3(0.0, 0.36, -0.02), Vector3(0.84, 0.12, 0.38), vc_bot, vc_top)
	ArchPrimitivesScript.add_box(st_base, Vector3(-0.40, 0.0, 0.02), Vector3(0.08, 0.62, 0.42), vc_bot, vc_top)
	ArchPrimitivesScript.add_box(st_base, Vector3(0.40, 0.0, 0.02), Vector3(0.08, 0.62, 0.42), vc_bot, vc_top)
	var mesh_base: ArrayMesh = ArchPrimitivesScript.commit_surface(st_base, mat_obsidian)
	_arc_base_mesh = _ensure_mesh_instance(_arc_group, "ArcBaseMesh", mesh_base)

	# Twin copper/bronze Tesla induction electrodes at +-X facing (0, 0, 0)
	var st_elec: SurfaceTool = ArchPrimitivesScript.begin_surface()
	for side_sign: float in [-1.0, 1.0]:
		var ex: float = side_sign * 0.25
		ArchPrimitivesScript.add_cylinder(
			st_elec, Vector3(ex, -0.29, 0.06), 0.055, 0.048, 0.56, 12, true, true, vc_bot, vc_top
		)
		var inward_basis: Basis = Basis(Vector3.FORWARD, Vector3(-side_sign, 0.0, 0.0), Vector3.UP)
		ArchPrimitivesScript.add_cylinder(
			st_elec, Vector3(ex, 0.0, 0.06), 0.046, 0.026, 0.13, 12, true, true, vc_bot, vc_top, inward_basis
		)
		ArchPrimitivesScript.add_cylinder(
			st_elec, Vector3(ex, 0.27, 0.06), 0.072, 0.072, 0.045, 14, true, true, vc_bot, vc_top
		)
	var mesh_elec: ArrayMesh = ArchPrimitivesScript.commit_surface(st_elec, mat_copper, null, true, 42.0)
	_arc_electrodes_mesh = _ensure_mesh_instance(_arc_group, "ArcElectrodesMesh", mesh_elec)

	# Stacked ribbed ceramic insulator rings
	var st_cer: SurfaceTool = ArchPrimitivesScript.begin_surface()
	for side_sign: float in [-1.0, 1.0]:
		var cx: float = side_sign * 0.25
		for r_idx: int in range(4):
			var ry: float = -0.22 + float(r_idx) * 0.115
			ArchPrimitivesScript.add_cylinder(
				st_cer, Vector3(cx, ry, 0.06), 0.088, 0.078, 0.034, 14, true, true, vc_bot, vc_top
			)
	var mesh_cer: ArrayMesh = ArchPrimitivesScript.commit_surface(st_cer, mat_ceramic, null, true, 40.0)
	_arc_ceramics_mesh = _ensure_mesh_instance(_arc_group, "ArcCeramicsMesh", mesh_cer)

	# Crackling HDR plasma arc bridge spanning across (0, 0, 0)
	var st_arc: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var span_basis: Basis = Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.UP)
	ArchPrimitivesScript.add_cylinder(
		st_arc, Vector3(-0.15, 0.0, 0.06), 0.032, 0.032, 0.30, 8, true, true, vc_top, vc_top, span_basis
	)
	var tilt_a: Basis = Basis.from_euler(Vector3(0.0, 0.0, -PI * 0.5)) * Basis.from_euler(Vector3(0.18, 0.0, 0.12))
	ArchPrimitivesScript.add_box(st_arc, Vector3(-0.06, 0.025, 0.06), Vector3(0.022, 0.18, 0.022), vc_top, vc_top, 1.0, tilt_a)
	var tilt_b: Basis = Basis.from_euler(Vector3(0.0, 0.0, -PI * 0.5)) * Basis.from_euler(Vector3(-0.22, 0.0, -0.14))
	ArchPrimitivesScript.add_box(st_arc, Vector3(0.06, -0.022, 0.06), Vector3(0.022, 0.18, 0.022), vc_top, vc_top, 1.0, tilt_b)
	var mesh_arc: ArrayMesh = ArchPrimitivesScript.commit_surface(st_arc, _mat_arc_plasma)
	_arc_plasma_mesh = _ensure_mesh_instance(_arc_group, "ArcPlasmaMesh", mesh_arc)
	_arc_plasma_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Status LED bar
	var st_led: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_box(st_led, Vector3(0.0, -0.35, 0.255), Vector3(0.46, 0.045, 0.03), vc_top, vc_top)
	var mesh_led: ArrayMesh = ArchPrimitivesScript.commit_surface(st_led, _mat_arc_status)
	_arc_status_ring_mesh = _ensure_mesh_instance(_arc_group, "ArcStatusRingMesh", mesh_led)
	_arc_status_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_cryo_turbine_visuals() -> void:
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.68, 0.28, 0.0, 0.0)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.08, 0.0, 0.0)

	var mat_steel: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var mat_bronze: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()

	_mat_steam_plume = StandardMaterial3D.new()
	_mat_steam_plume.vertex_color_use_as_albedo = false
	_mat_steam_plume.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_steam_plume.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_steam_plume.albedo_color = Color(0.92, 0.86, 0.80, 0.42)
	_mat_steam_plume.roughness = 0.92
	_mat_steam_plume.emission_enabled = true
	_mat_steam_plume.emission = COLOR_STEAM_WARM
	_mat_steam_plume.emission_energy_multiplier = 0.65

	_mat_rime_ice = StandardMaterial3D.new()
	_mat_rime_ice.vertex_color_use_as_albedo = false
	_mat_rime_ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_rime_ice.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_rime_ice.albedo_color = Color(0.36, 0.88, 1.00, 0.72)
	_mat_rime_ice.metallic = 0.08
	_mat_rime_ice.roughness = 0.14
	_mat_rime_ice.emission_enabled = true
	_mat_rime_ice.emission = COLOR_CRYO_RIME
	_mat_rime_ice.emission_energy_multiplier = 1.45

	# 1. 4.0m diameter ventilation shroud ring around (0, 0, 0) with open central bore
	var st_shroud: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var seg_count: int = 16
	var ring_radius: float = 1.94
	var chord_len: float = 2.0 * ring_radius * sin(PI / float(seg_count)) + 0.06
	for i: int in range(seg_count):
		var ang: float = TAU * (float(i) + 0.5) / float(seg_count)
		var pos := Vector3(cos(ang) * ring_radius, sin(ang) * ring_radius, 0.0)
		var seg_basis: Basis = Basis.from_euler(Vector3(0.0, 0.0, ang + PI * 0.5))
		ArchPrimitivesScript.add_box(
			st_shroud, pos, Vector3(chord_len, 0.16, 0.62), vc_bot, vc_top, 1.0, seg_basis
		)
	# Corner anchor brackets
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_shroud, Vector3(sx * 1.72, sy * 1.72, 0.0), Vector3(0.34, 0.34, 0.68), vc_bot, vc_top
			)
	var mesh_shroud: ArrayMesh = ArchPrimitivesScript.commit_surface(st_shroud, mat_steel)
	_turbine_shroud_mesh = _ensure_mesh_instance(_turbine_group, "TurbineShroudMesh", mesh_shroud)

	# 2. Rotating 6-blade bronze/steel rotor centered at (0, 0, 0)
	_turbine_rotor_pivot = _ensure_node3d(_turbine_group, "TurbineRotorPivot")
	_turbine_rotor_pivot.position = Vector3.ZERO
	var st_rotor: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var z_cyl_basis: Basis = Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP)
	ArchPrimitivesScript.add_cylinder(
		st_rotor, Vector3(0.0, 0.0, 0.20), 0.24, 0.20, 0.40, 14, true, true, vc_bot, vc_top, z_cyl_basis
	)
	for b_idx: int in range(6):
		var b_ang: float = TAU * float(b_idx) / 6.0
		var blade_rot: Basis = Basis.from_euler(Vector3(0.0, 0.0, b_ang)) * Basis.from_euler(Vector3(0.0, 0.42, 0.0))
		var blade_mid := Vector3(cos(b_ang) * 1.02, sin(b_ang) * 1.02, 0.0)
		ArchPrimitivesScript.add_box(
			st_rotor, blade_mid, Vector3(1.58, 0.30, 0.045), vc_bot, vc_top, 1.0, blade_rot
		)
	var mesh_rotor: ArrayMesh = ArchPrimitivesScript.commit_surface(st_rotor, mat_bronze, null, true, 36.0)
	_turbine_rotor_mesh = _ensure_mesh_instance(_turbine_rotor_pivot, "TurbineRotorMesh", mesh_rotor)

	# 3. Steam-jet submode heavy ruptured brass manifold along bottom & left perimeter
	var st_man: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var x_pipe_basis: Basis = Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.UP)
	ArchPrimitivesScript.add_cylinder(
		st_man, Vector3(-1.85, -1.82, 0.0), 0.16, 0.16, 3.70, 14, true, true, vc_bot, vc_top, x_pipe_basis
	)
	ArchPrimitivesScript.add_cylinder(
		st_man, Vector3(-1.82, -1.85, 0.0), 0.15, 0.15, 3.60, 14, true, true, vc_bot, vc_top
	)
	for n_idx: int in range(5):
		var nx: float = -1.28 + float(n_idx) * 0.64
		ArchPrimitivesScript.add_cylinder(
			st_man, Vector3(nx, -1.72, 0.0), 0.11, 0.085, 0.28, 10, true, true, vc_bot, vc_top
		)
	var mesh_man: ArrayMesh = ArchPrimitivesScript.commit_surface(st_man, mat_bronze, null, true, 40.0)
	_steam_manifold_mesh = _ensure_mesh_instance(_turbine_group, "SteamManifoldMesh", mesh_man)

	# 4. Scalding 4.0m 75C steam plume shooting across (0, 0, 0)
	var st_plume: SurfaceTool = ArchPrimitivesScript.begin_surface()
	for p_idx: int in range(3):
		var px: float = -0.95 + float(p_idx) * 0.95
		ArchPrimitivesScript.add_tapered_prism(
			st_plume,
			Vector3(px, -1.55, 0.0),
			Vector2(0.42, 0.42),
			Vector2(1.48, 1.25),
			3.35,
			vc_bot,
			vc_top
		)
	var side_jet_basis: Basis = Basis(Vector3.FORWARD, Vector3.RIGHT, Vector3.UP)
	ArchPrimitivesScript.add_tapered_prism(
		st_plume,
		Vector3(-1.60, 0.0, 0.0),
		Vector2(0.48, 0.48),
		Vector2(1.55, 1.30),
		3.35,
		vc_bot,
		vc_top,
		1.0,
		side_jet_basis
	)
	var mesh_plume: ArrayMesh = ArchPrimitivesScript.commit_surface(st_plume, _mat_steam_plume, null, true, 50.0)
	_steam_plume_mesh = _ensure_mesh_instance(_turbine_group, "SteamPlumeMesh", mesh_plume)
	_steam_plume_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 5. Crystalline cyan rime ice clusters around rim/nozzles (keeps central bore open!)
	var st_rime: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var shard_count: int = 12
	for s_idx: int in range(shard_count):
		var s_ang: float = TAU * float(s_idx) / float(shard_count)
		var r_pos := Vector3(cos(s_ang) * 1.72, sin(s_ang) * 1.72, 0.0)
		var inward_dir: Vector3 = (-r_pos).normalized()
		var up_axis: Vector3 = inward_dir
		var x_axis: Vector3 = Vector3.FORWARD.cross(up_axis).normalized()
		var z_axis: Vector3 = x_axis.cross(up_axis).normalized()
		var shard_basis := Basis(x_axis, up_axis, z_axis)
		ArchPrimitivesScript.add_tapered_prism(
			st_rime,
			r_pos,
			Vector2(0.36, 0.34),
			Vector2(0.05, 0.05),
			0.58,
			vc_bot,
			vc_top,
			1.0,
			shard_basis
		)
	var mesh_rime: ArrayMesh = ArchPrimitivesScript.commit_surface(st_rime, _mat_rime_ice)
	_rime_ice_mesh = _ensure_mesh_instance(_turbine_group, "RimeIceMesh", mesh_rime)
	_rime_ice_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_plasma_cryolock_visuals() -> void:
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.70, 0.22, 0.0, 0.0)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.06, 0.0, 0.0)

	var mat_metal: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()

	_mat_cryolock_ice = StandardMaterial3D.new()
	_mat_cryolock_ice.vertex_color_use_as_albedo = false
	_mat_cryolock_ice.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cryolock_ice.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cryolock_ice.albedo_color = Color(0.28, 0.86, 1.00, 0.76)
	_mat_cryolock_ice.metallic = 0.10
	_mat_cryolock_ice.roughness = 0.10
	_mat_cryolock_ice.rim_enabled = true
	_mat_cryolock_ice.rim = 0.45
	_mat_cryolock_ice.emission_enabled = true
	_mat_cryolock_ice.emission = COLOR_CRYO_RIME
	_mat_cryolock_ice.emission_energy_multiplier = 1.55

	_mat_vaporize_steam = StandardMaterial3D.new()
	_mat_vaporize_steam.vertex_color_use_as_albedo = false
	_mat_vaporize_steam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_vaporize_steam.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_vaporize_steam.albedo_color = Color(0.84, 0.95, 1.00, 0.52)
	_mat_vaporize_steam.roughness = 0.90
	_mat_vaporize_steam.emission_enabled = true
	_mat_vaporize_steam.emission = Color(0.55, 0.90, 1.00, 1.0)
	_mat_vaporize_steam.emission_energy_multiplier = 1.35

	# Low cryo anchor collar
	var st_ped: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_box(st_ped, Vector3(0.0, -0.71, 0.0), Vector3(1.16, 0.08, 0.78), vc_bot, vc_top)
	var mesh_ped: ArrayMesh = ArchPrimitivesScript.commit_surface(st_ped, mat_metal)
	_cryo_pedestal_mesh = _ensure_mesh_instance(_cryolock_group, "CryoPedestalMesh", mesh_ped)

	# Multi-facet -196C translucent cyan crystalline ice mass centered at (0, 0, 0)
	var st_ice: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_tapered_prism(
		st_ice, Vector3(0.0, -0.70, 0.0), Vector2(1.14, 0.78), Vector2(0.76, 0.52), 1.40, vc_bot, vc_top
	)
	var shard_specs: Array[Dictionary] = [
		{"pos": Vector3(-0.28, -0.58, 0.12), "euler": Vector3(0.16, 0.35, 0.24), "b": Vector2(0.52, 0.44), "t": Vector2(0.08, 0.08), "h": 1.24},
		{"pos": Vector3(0.30, -0.60, -0.10), "euler": Vector3(-0.18, -0.42, -0.22), "b": Vector2(0.50, 0.42), "t": Vector2(0.07, 0.07), "h": 1.28},
		{"pos": Vector3(0.08, -0.52, 0.20), "euler": Vector3(0.28, 0.12, -0.14), "b": Vector2(0.46, 0.38), "t": Vector2(0.06, 0.06), "h": 1.15},
		{"pos": Vector3(-0.14, -0.50, -0.20), "euler": Vector3(-0.25, 0.28, 0.18), "b": Vector2(0.44, 0.38), "t": Vector2(0.06, 0.06), "h": 1.12},
		{"pos": Vector3(-0.38, -0.35, -0.06), "euler": Vector3(0.10, -0.20, 0.42), "b": Vector2(0.36, 0.34), "t": Vector2(0.05, 0.05), "h": 0.88},
		{"pos": Vector3(0.38, -0.36, 0.08), "euler": Vector3(-0.12, 0.24, -0.40), "b": Vector2(0.36, 0.34), "t": Vector2(0.05, 0.05), "h": 0.90},
	]
	for spec: Dictionary in shard_specs:
		var spos: Vector3 = spec["pos"] as Vector3
		var seuler: Vector3 = spec["euler"] as Vector3
		var sb: Vector2 = spec["b"] as Vector2
		var stp: Vector2 = spec["t"] as Vector2
		var sh: float = float(spec["h"])
		ArchPrimitivesScript.add_tapered_prism(
			st_ice, spos, sb, stp, sh, vc_bot, vc_top, 1.0, Basis.from_euler(seuler)
		)
	var mesh_ice: ArrayMesh = ArchPrimitivesScript.commit_surface(st_ice, _mat_cryolock_ice)
	_cryo_ice_block_mesh = _ensure_mesh_instance(_cryolock_group, "CryoIceBlockMesh", mesh_ice)

	# Expanding/fading steam-vaporize mesh
	var st_vap: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_vap, Vector3(0.0, -0.45, 0.0), 0.52, 0.36, 0.90, 14, true, true, vc_bot, vc_top
	)
	ArchPrimitivesScript.add_cylinder(
		st_vap, Vector3(0.12, -0.30, -0.08), 0.38, 0.48, 0.65, 12, true, true, vc_bot, vc_top
	)
	var mesh_vap: ArrayMesh = ArchPrimitivesScript.commit_surface(st_vap, _mat_vaporize_steam, null, true, 55.0)
	_vaporize_steam_mesh = _ensure_mesh_instance(_cryolock_group, "VaporizeSteamMesh", mesh_vap)
	_vaporize_steam_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vaporize_steam_mesh.visible = false


func _build_rail_breaker_visuals() -> void:
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.24, 0.0, 0.0)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.08, 0.0, 0.0)

	var mat_frame: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()

	var mat_glass := StandardMaterial3D.new()
	mat_glass.vertex_color_use_as_albedo = false
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_glass.albedo_color = Color(0.20, 0.56, 0.72, 0.34)
	mat_glass.metallic = 0.18
	mat_glass.roughness = 0.06
	mat_glass.emission_enabled = true
	mat_glass.emission = Color(0.16, 0.62, 0.84, 1.0)
	mat_glass.emission_energy_multiplier = 0.35

	_mat_fuse_intact = StandardMaterial3D.new()
	_mat_fuse_intact.vertex_color_use_as_albedo = false
	_mat_fuse_intact.albedo_color = COLOR_RAIL_CORE
	_mat_fuse_intact.metallic = 0.35
	_mat_fuse_intact.roughness = 0.18
	_mat_fuse_intact.emission_enabled = true
	_mat_fuse_intact.emission = COLOR_RAIL_CORE.lerp(COLOR_ARC_CYAN, 0.22)
	_mat_fuse_intact.emission_energy_multiplier = 3.2

	var mat_charred := StandardMaterial3D.new()
	mat_charred.vertex_color_use_as_albedo = false
	mat_charred.albedo_color = Color(0.12, 0.13, 0.15, 1.0)
	mat_charred.metallic = 0.72
	mat_charred.roughness = 0.68
	mat_charred.emission_enabled = true
	mat_charred.emission = Color(0.14, 0.55, 0.68, 1.0)
	mat_charred.emission_energy_multiplier = 0.45

	# 1. 0.80m x 0.80m x 0.80m dark-metal armored corner frame
	var st_frame: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var edge: float = 0.365
	var bar_w: float = 0.07
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_frame, Vector3(sx * edge, 0.0, sz * edge), Vector3(bar_w, 0.80, bar_w), vc_bot, vc_top
			)
	for sy: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_frame, Vector3(0.0, sy * edge, sz * edge), Vector3(0.66, bar_w, bar_w), vc_bot, vc_top
			)
		for sx: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_frame, Vector3(sx * edge, sy * edge, 0.0), Vector3(bar_w, bar_w, 0.66), vc_bot, vc_top
			)
	var mesh_frame: ArrayMesh = ArchPrimitivesScript.commit_surface(st_frame, mat_frame)
	_breaker_frame_mesh = _ensure_mesh_instance(_rail_group, "BreakerFrameMesh", mesh_frame)

	# 2. Translucent dielectric glass panels on all 6 faces
	var st_glass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	for s_sign: float in [-1.0, 1.0]:
		var gp: float = s_sign * 0.375
		ArchPrimitivesScript.add_box(st_glass, Vector3(0.0, 0.0, gp), Vector3(0.66, 0.66, 0.02), vc_bot, vc_top)
		ArchPrimitivesScript.add_box(st_glass, Vector3(gp, 0.0, 0.0), Vector3(0.02, 0.66, 0.66), vc_bot, vc_top)
		ArchPrimitivesScript.add_box(st_glass, Vector3(0.0, gp, 0.0), Vector3(0.66, 0.02, 0.66), vc_bot, vc_top)
	var mesh_glass: ArrayMesh = ArchPrimitivesScript.commit_surface(st_glass, mat_glass)
	_breaker_glass_mesh = _ensure_mesh_instance(_rail_group, "BreakerGlassMesh", mesh_glass)
	_breaker_glass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 3. Cracked glass corner shards (visible when shattered)
	var st_cracked: SurfaceTool = ArchPrimitivesScript.begin_surface()
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var rot_c: Basis = Basis.from_euler(Vector3(0.0, 0.0, sx * sy * 0.65))
			ArchPrimitivesScript.add_tapered_prism(
				st_cracked,
				Vector3(sx * 0.27, sy * 0.27, 0.375),
				Vector2(0.16, 0.022),
				Vector2(0.02, 0.015),
				0.18,
				vc_bot,
				vc_top,
				1.0,
				rot_c
			)
			ArchPrimitivesScript.add_tapered_prism(
				st_cracked,
				Vector3(sx * 0.27, sy * 0.27, -0.375),
				Vector2(0.16, 0.022),
				Vector2(0.02, 0.015),
				0.18,
				vc_bot,
				vc_top,
				1.0,
				rot_c
			)
	var mesh_cracked: ArrayMesh = ArchPrimitivesScript.commit_surface(st_cracked, mat_glass)
	_breaker_cracked_glass_mesh = _ensure_mesh_instance(_rail_group, "BreakerCrackedGlassMesh", mesh_cracked)
	_breaker_cracked_glass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 4. Intact glowing FuseCore sphere + equatorial coil at (0, 0, 0)
	var st_core: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_core, Vector3(0.0, -0.21, 0.0), 0.08, 0.19, 0.11, 14, true, false, vc_top, vc_top
	)
	ArchPrimitivesScript.add_cylinder(
		st_core, Vector3(0.0, -0.10, 0.0), 0.19, 0.22, 0.10, 14, false, false, vc_top, vc_top
	)
	ArchPrimitivesScript.add_cylinder(
		st_core, Vector3(0.0, 0.0, 0.0), 0.22, 0.19, 0.10, 14, false, false, vc_top, vc_top
	)
	ArchPrimitivesScript.add_cylinder(
		st_core, Vector3(0.0, 0.10, 0.0), 0.19, 0.08, 0.11, 14, false, true, vc_top, vc_top
	)
	ArchPrimitivesScript.add_cylinder(
		st_core, Vector3(0.0, -0.34, 0.0), 0.038, 0.038, 0.68, 10, true, true, vc_bot, vc_top
	)
	var mesh_core: ArrayMesh = ArchPrimitivesScript.commit_surface(st_core, _mat_fuse_intact, null, true, 48.0)
	_fuse_core_intact_mesh = _ensure_mesh_instance(_rail_group, "FuseCoreIntactMesh", mesh_core)
	_fuse_core_intact_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 5. Shattered FuseCore remnants
	var st_shat: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_cylinder(
		st_shat, Vector3(0.0, -0.35, 0.0), 0.042, 0.025, 0.21, 10, true, true, vc_bot, vc_top
	)
	ArchPrimitivesScript.add_cylinder(
		st_shat, Vector3(0.0, 0.14, 0.0), 0.025, 0.042, 0.21, 10, true, true, vc_bot, vc_top
	)
	ArchPrimitivesScript.add_box(
		st_shat,
		Vector3(-0.08, -0.06, 0.04),
		Vector3(0.11, 0.09, 0.08),
		vc_bot,
		vc_top,
		1.0,
		Basis.from_euler(Vector3(0.35, 0.45, -0.28))
	)
	ArchPrimitivesScript.add_box(
		st_shat,
		Vector3(0.09, 0.05, -0.05),
		Vector3(0.10, 0.08, 0.09),
		vc_bot,
		vc_top,
		1.0,
		Basis.from_euler(Vector3(-0.40, -0.32, 0.36))
	)
	var mesh_shat: ArrayMesh = ArchPrimitivesScript.commit_surface(st_shat, mat_charred)
	_fuse_core_shattered_mesh = _ensure_mesh_instance(_rail_group, "FuseCoreShatteredMesh", mesh_shat)


# ==============================================================================
# Child Node Factory & Audio Helpers
# ==============================================================================

func _ensure_node3d(parent: Node, child_name: String) -> Node3D:
	var existing: Node = parent.get_node_or_null(child_name)
	if is_instance_valid(existing) and existing is Node3D:
		return existing as Node3D
	if is_instance_valid(existing):
		existing.name = child_name + "_Old"
		existing.queue_free()
	var n := Node3D.new()
	n.name = child_name
	parent.add_child(n)
	return n


func _ensure_static_body(parent: Node, child_name: String) -> StaticBody3D:
	var existing: Node = parent.get_node_or_null(child_name)
	if is_instance_valid(existing) and existing is StaticBody3D:
		return existing as StaticBody3D
	if is_instance_valid(existing):
		existing.name = child_name + "_Old"
		existing.queue_free()
	var sb := StaticBody3D.new()
	sb.name = child_name
	parent.add_child(sb)
	return sb


func _ensure_area3d(parent: Node, child_name: String) -> Area3D:
	var existing: Node = parent.get_node_or_null(child_name)
	if is_instance_valid(existing) and existing is Area3D:
		return existing as Area3D
	if is_instance_valid(existing):
		existing.name = child_name + "_Old"
		existing.queue_free()
	var ar := Area3D.new()
	ar.name = child_name
	parent.add_child(ar)
	return ar


func _ensure_collision_shape(parent: Node, child_name: String) -> CollisionShape3D:
	var existing: Node = parent.get_node_or_null(child_name)
	if is_instance_valid(existing) and existing is CollisionShape3D:
		return existing as CollisionShape3D
	if is_instance_valid(existing):
		existing.name = child_name + "_Old"
		existing.queue_free()
	var cs := CollisionShape3D.new()
	cs.name = child_name
	parent.add_child(cs)
	return cs


func _ensure_mesh_instance(parent: Node, child_name: String, mesh_res: Mesh) -> MeshInstance3D:
	var existing: Node = parent.get_node_or_null(child_name)
	var mi: MeshInstance3D = null
	if is_instance_valid(existing) and existing is MeshInstance3D:
		mi = existing as MeshInstance3D
	else:
		if is_instance_valid(existing):
			existing.name = child_name + "_Old"
			existing.queue_free()
		mi = MeshInstance3D.new()
		mi.name = child_name
		parent.add_child(mi)
	mi.mesh = mesh_res
	return mi


func _play_throttled_state_sfx(patch_id: StringName) -> void:
	var cur_frame: int = Engine.get_physics_frames()
	if _last_state_sfx_frame == cur_frame:
		return
	_last_state_sfx_frame = cur_frame
	_play_sfx_3d(patch_id, 0.0)


func _play_sfx_3d(patch_id: StringName, volume_db: float = 0.0) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null("/root/AudioSynthesizer")
	if not is_instance_valid(audio):
		return
	var pos: Vector3 = global_position if global_position.is_finite() else Vector3.ZERO
	if audio.has_method(&"play_sfx_3d"):
		audio.call(&"play_sfx_3d", patch_id, pos, volume_db, 1.0)
	elif audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)
