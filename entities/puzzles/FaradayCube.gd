class_name FaradayCube
extends RigidBody3D
## Tactile Jolt 3D Faraday Puzzle Cube (Division 3A-1).
## Self-constructing 0.72m beveled obsidian-and-braided-copper capacitor block supporting
## four systemic puzzle variants: &"standard", &"capacitor", &"companion_boiler", and &"refractor".
## Enforces multi-cube reference-counted `faraday_shielded` player aura protection, EMP/quickhack
## 14.0s high-voltage charge storage, horizontal-stabilized optical laser refraction, and
## dispenser-aware vaporization/respawn lifecycle.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const VALID_VARIANTS: Array[StringName] = [
	&"standard",
	&"capacitor",
	&"companion_boiler",
	&"refractor",
]

const CUBE_OUTER_SIZE: float = 0.72
const CUBE_HALF_SIZE: float = 0.36
const INTERACT_BOX_SIZE: float = 0.88
const MAX_LINEAR_SPEED_MPS: float = 36.0
const MAX_ANGULAR_SPEED_RPS: float = 24.0
const OOB_RESPAWN_Y: float = -40.0
const PLAYER_AURA_CAPSULE_MARGIN: float = 0.38

const COL_GOLD_HDR: Color = Color(1.0, 0.74, 0.14, 1.0)
const COL_STANDBY_AMBER: Color = Color(0.86, 0.58, 0.18, 1.0)
const COL_CAPACITOR_IDLE: Color = Color(0.22, 0.68, 0.88, 1.0)
const COL_COMPANION_GOLD: Color = Color(1.0, 0.78, 0.24, 1.0)
const COL_REFRACTOR_CYAN: Color = Color(0.32, 0.88, 1.0, 1.0)

static var _mesh_cache: Dictionary = {}
static var _live_tree_instances: int = 0

# ==============================================================================
# Signals
# ==============================================================================
signal cube_charged_changed(cube: Node3D, is_charged: bool)
signal cube_vaporized(cube: Node3D)
signal cube_picked_up(cube: Node3D, carrier: Node3D)
signal cube_dropped(cube: Node3D, punt_speed: float)

# ==============================================================================
# Exports
# ==============================================================================
@export var cube_id: StringName = &"CUBE_01"

var _cube_variant: StringName = &"standard"
@export var cube_variant: StringName = &"standard":
	get:
		return _cube_variant
	set(value):
		var norm: StringName = _normalize_variant(value)
		if norm == &"":
			return
		var changed: bool = _cube_variant != norm
		_cube_variant = norm
		if _cube_variant != &"capacitor":
			_charge_timer = 0.0
		if is_node_ready() and changed:
			_apply_variant_configuration()

var _capacitor_charge_duration_sec: float = 14.0
@export var capacitor_charge_duration_sec: float = 14.0:
	get:
		return _capacitor_charge_duration_sec
	set(value):
		if not is_finite(value):
			return
		_capacitor_charge_duration_sec = clampf(value, 0.1, 300.0)

var _shield_aura_radius: float = 2.8
@export var shield_aura_radius: float = 2.8:
	get:
		return _shield_aura_radius
	set(value):
		if not is_finite(value):
			return
		_shield_aura_radius = clampf(value, 0.25, 25.0)
		if is_node_ready():
			_sync_aura_geometry()
			_sync_aura_shielding()

# ==============================================================================
# Internal Nodes & Per-Instance Materials
# ==============================================================================
var _body_shape: CollisionShape3D = null
var _interact_area: Area3D = null
var _interact_shape: CollisionShape3D = null
var _visual_root: Node3D = null
var _chassis_mesh: MeshInstance3D = null
var _status_core_mesh: MeshInstance3D = null
var _boiler_crest_mesh: MeshInstance3D = null
var _refract_housing_mesh: MeshInstance3D = null
var _refract_lens_mesh: MeshInstance3D = null
var _charge_light: OmniLight3D = null
var _shield_aura: Area3D = null
var _shield_aura_shape: CollisionShape3D = null
var _shield_aura_sphere: SphereShape3D = null
var _shield_dome_mesh: MeshInstance3D = null

var _core_mat: StandardMaterial3D = null
var _crest_mat: StandardMaterial3D = null
var _lens_mat: StandardMaterial3D = null
var _dome_mat: StandardMaterial3D = null

# ==============================================================================
# Runtime State
# ==============================================================================
var _initial_spawn_transform: Transform3D = Transform3D.IDENTITY
var _spawn_transform_locked: bool = false
var _pad_energized: bool = false
var _charge_timer: float = 0.0
var _was_charged: bool = false
var _aura_active: bool = false
var _is_carried: bool = false
var _carrier: Node3D = null
var _is_vaporizing: bool = false
var _dispenser_ref: WeakRef = null
var _tracked_shielded_players: Dictionary = {}
var _feedback_pulse_timer: float = 0.0
var _anim_time: float = 0.0


# ==============================================================================
# Static Cache Helpers
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()


static func is_valid_variant(variant_name: StringName) -> bool:
	return VALID_VARIANTS.has(variant_name)


static func _normalize_variant(raw_value: Variant) -> StringName:
	if typeof(raw_value) != TYPE_STRING_NAME and typeof(raw_value) != TYPE_STRING:
		return &""
	var cleaned: String = String(raw_value).strip_edges().to_lower()
	match cleaned:
		"standard":
			return &"standard"
		"capacitor":
			return &"capacitor"
		"companion_boiler":
			return &"companion_boiler"
		"refractor":
			return &"refractor"
		_:
			return &""


static func _vc(ao: float, weather: float = 0.08, corruption: float = 0.0, sub_id: float = 0.0) -> Color:
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, sub_id)


# ==============================================================================
# Lifecycle
# ==============================================================================

func _enter_tree() -> void:
	_live_tree_instances += 1


func _ready() -> void:
	for grp: StringName in [&"faraday_cubes", &"puzzle_cubes", &"dynamic_props", &"interactable", &"hackable"]:
		if not is_in_group(grp):
			add_to_group(grp)

	PhysicsLayersScript.configure_prop(self)
	mass = 18.0
	continuous_cd = true
	can_sleep = true
	linear_damp = 0.35
	angular_damp = 0.65
	contact_monitor = true
	max_contacts_reported = maxi(6, max_contacts_reported)

	if not _spawn_transform_locked:
		var init_xform: Transform3D = global_transform if is_inside_tree() else transform
		_initial_spawn_transform = _sanitize_transform(init_xform)
		call_deferred(&"_capture_deferred_spawn_transform")

	_ensure_collision_and_interact_nodes()
	_ensure_visual_and_aura_nodes()
	_apply_variant_configuration()


func _exit_tree() -> void:
	_revoke_shield_from_all_players()
	if _shield_aura != null and is_instance_valid(_shield_aura):
		if _shield_aura.body_entered.is_connected(_on_aura_body_entered):
			_shield_aura.body_entered.disconnect(_on_aura_body_entered)
		if _shield_aura.body_exited.is_connected(_on_aura_body_exited):
			_shield_aura.body_exited.disconnect(_on_aura_body_exited)
	_carrier = null
	_is_carried = false
	_live_tree_instances = maxi(0, _live_tree_instances - 1)
	if _live_tree_instances == 0:
		clear_cache()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _is_vaporizing:
		return

	_anim_time += delta

	if not freeze:
		if not linear_velocity.is_finite():
			linear_velocity = Vector3.ZERO
		elif linear_velocity.length() > MAX_LINEAR_SPEED_MPS:
			linear_velocity = linear_velocity.limit_length(MAX_LINEAR_SPEED_MPS)

		if not angular_velocity.is_finite():
			angular_velocity = Vector3.ZERO
		elif angular_velocity.length() > MAX_ANGULAR_SPEED_RPS:
			angular_velocity = angular_velocity.limit_length(MAX_ANGULAR_SPEED_RPS)

	if is_inside_tree():
		if not global_position.is_finite() or global_position.y < OOB_RESPAWN_Y:
			vaporize_and_respawn()
			return

	var visual_dirty: bool = false
	if _charge_timer > 0.0:
		_charge_timer = maxf(0.0, _charge_timer - delta)
		if _charge_timer <= 0.0:
			_evaluate_charge_and_aura()
		else:
			visual_dirty = true

	if _feedback_pulse_timer > 0.0:
		_feedback_pulse_timer = maxf(0.0, _feedback_pulse_timer - delta)
		visual_dirty = true

	if _aura_active:
		_sync_aura_shielding()
		visual_dirty = true

	if visual_dirty:
		_update_visual_materials()


# ==============================================================================
# Public Systemic Puzzle API
# ==============================================================================

func interact(player: Node) -> void:
	if _is_vaporizing or player == null or not is_instance_valid(player):
		return
	if _is_carried and _carrier == player:
		if player.has_method(&"drop_prop"):
			player.call(&"drop_prop", 0.0)
		return
	if player.has_method(&"hold_prop"):
		player.call(&"hold_prop", self)


func get_interaction_prompt() -> String:
	match _cube_variant:
		&"capacitor":
			if is_charged():
				return "Pick Up Capacitor Cube · Charged"
			return "Pick Up Capacitor Cube"
		&"companion_boiler":
			return "Pick Up Companion Boiler-Cube"
		&"refractor":
			return "Pick Up Optical Refractor Cube"
		_:
			return "Pick Up Faraday Cube"


func apply_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic",
	_is_weakpoint: bool = false
) -> float:
	var safe_amount: float = maxf(0.0, amount) if is_finite(amount) else 0.0
	if _is_vaporizing:
		return safe_amount

	var dtype_norm: String = String(damage_type).strip_edges().to_lower()
	if damage_type == &"emp" or dtype_norm == "emp":
		if _cube_variant == &"capacitor":
			_energize_capacitor(_get_safe_charge_duration())
		else:
			_trigger_feedback_pulse()
		return safe_amount

	if not _is_carried and not freeze and safe_amount > 0.0 and is_inside_tree() and global_position.is_finite():
		var push_dir: Vector3 = Vector3.ZERO
		if hit_pos.is_finite() and hit_pos != Vector3.ZERO:
			var away: Vector3 = global_position - hit_pos
			if away.length_squared() > 1e-6:
				push_dir = (away.normalized() + Vector3(0.0, 0.18, 0.0)).normalized()
		if push_dir == Vector3.ZERO and source != null and is_instance_valid(source) and source is Node3D:
			var src_3d: Node3D = source as Node3D
			if src_3d.is_inside_tree() and src_3d.global_position.is_finite():
				var from_src: Vector3 = global_position - src_3d.global_position
				if from_src.length_squared() > 1e-6:
					push_dir = (from_src.normalized() + Vector3(0.0, 0.18, 0.0)).normalized()
		if push_dir.is_finite() and push_dir.length_squared() > 1e-6:
			var impulse_mag: float = clampf(safe_amount * 2.4, 8.0, 220.0)
			sleeping = false
			apply_central_impulse(push_dir * impulse_mag)
			if not linear_velocity.is_finite():
				linear_velocity = Vector3.ZERO
			elif linear_velocity.length() > MAX_LINEAR_SPEED_MPS:
				linear_velocity = linear_velocity.limit_length(MAX_LINEAR_SPEED_MPS)

	return safe_amount


func apply_emp(duration_sec: float = 3.5, damage: float = 0.0, source: Node = null) -> void:
	var _unused_dur: float = duration_sec if is_finite(duration_sec) else 3.5
	var _unused_dmg: float = damage if is_finite(damage) else 0.0
	var _unused_src: Node = source
	if _is_vaporizing:
		return
	if _cube_variant == &"capacitor":
		_energize_capacitor(_get_safe_charge_duration())
	else:
		_trigger_feedback_pulse()


func apply_quickhack(hack_id: StringName, hacker: Node = null, params: Dictionary = {}) -> bool:
	var _unused_hacker: Node = hacker
	var _unused_params: Dictionary = params
	if _is_vaporizing:
		return false
	var hid_norm: String = String(hack_id).strip_edges().to_lower()
	if hid_norm.is_empty():
		return false
	if hack_id == &"hack_short_circuit" or hack_id == &"short_circuit" or hid_norm == "hack_short_circuit" or hid_norm == "short_circuit":
		if _cube_variant == &"capacitor":
			_energize_capacitor(_get_safe_charge_duration())
		else:
			_trigger_feedback_pulse()
		return true
	return false


func vaporize_and_respawn() -> void:
	if _is_vaporizing:
		return
	_is_vaporizing = true
	_spawn_transform_locked = true

	if _is_carried:
		var prev_carrier: Node3D = _carrier
		if prev_carrier != null and is_instance_valid(prev_carrier) and prev_carrier.has_method(&"drop_prop"):
			prev_carrier.call(&"drop_prop", 0.0)
		_is_carried = false
		_carrier = null

	_pad_energized = false
	_charge_timer = 0.0
	_feedback_pulse_timer = 0.0
	_evaluate_charge_and_aura()
	_revoke_shield_from_all_players()

	_play_cube_sfx(&"emp_blast", -5.0, 1.35)

	var has_dispenser: bool = _has_active_bound_dispenser()
	cube_vaporized.emit(self)

	if has_dispenser or _has_active_bound_dispenser():
		collision_layer = 0
		collision_mask = 0
		if _interact_area != null and is_instance_valid(_interact_area):
			_interact_area.collision_layer = 0
			_interact_area.collision_mask = 0
			_interact_area.monitoring = false
			_interact_area.monitorable = false
		queue_free()
		return

	_is_vaporizing = false
	PhysicsLayersScript.configure_prop(self)
	if _interact_area != null and is_instance_valid(_interact_area):
		PhysicsLayersScript.configure_interactable(_interact_area)
		_interact_area.monitoring = true
		_interact_area.monitorable = true

	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false

	var safe_xform: Transform3D = _sanitize_transform(_initial_spawn_transform)
	if is_inside_tree():
		global_transform = safe_xform
	else:
		transform = safe_xform

	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, safe_xform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)

	_evaluate_charge_and_aura()


func conducts_pad_power() -> bool:
	return not _is_vaporizing


func is_charged() -> bool:
	return _cube_variant == &"capacitor" and (_pad_energized or _charge_timer > 0.0)


func get_charge_remaining() -> float:
	if _cube_variant != &"capacitor":
		return 0.0
	if _pad_energized:
		return maxf(maxf(0.0, _charge_timer), _get_safe_charge_duration())
	return maxf(0.0, _charge_timer)


func set_pad_energized(energized: bool) -> void:
	if _is_vaporizing and energized:
		return
	if _pad_energized == energized:
		return
	_pad_energized = energized
	_evaluate_charge_and_aura()


func get_cube_variant() -> StringName:
	return _cube_variant


func is_carried() -> bool:
	return _is_carried


func bind_dispenser(dispenser: Node3D) -> void:
	if dispenser != null and is_instance_valid(dispenser):
		_dispenser_ref = weakref(dispenser)
	else:
		_dispenser_ref = null


func set_initial_spawn_transform(xform: Transform3D) -> void:
	_initial_spawn_transform = _sanitize_transform(xform)
	_spawn_transform_locked = true


func get_initial_spawn_transform() -> Transform3D:
	return _initial_spawn_transform


func reset_to_spawn_transform() -> void:
	if _is_vaporizing:
		return
	if _is_carried:
		var prev_carrier: Node3D = _carrier
		if is_instance_valid(prev_carrier) and prev_carrier is Node3D and prev_carrier.has_method(&"drop_prop"):
			prev_carrier.call(&"drop_prop", 0.0)
		_is_carried = false
		_carrier = null

	_pad_energized = false
	_charge_timer = 0.0
	_feedback_pulse_timer = 0.0
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false

	var safe_xform: Transform3D = _sanitize_transform(_initial_spawn_transform)
	if is_inside_tree():
		global_transform = safe_xform
	else:
		transform = safe_xform

	var body_rid: RID = get_rid()
	if body_rid.is_valid():
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, safe_xform)
		PhysicsServer3D.body_set_state(body_rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)

	_evaluate_charge_and_aura()


func on_picked_up(carrier: Node3D) -> void:
	_is_carried = true
	if carrier != null and is_instance_valid(carrier):
		_carrier = carrier
	else:
		_carrier = null
	_sync_aura_shielding()
	cube_picked_up.emit(self, _carrier)


func on_dropped(carrier: Node3D, punt_speed: float) -> void:
	var _unused_carrier: Node3D = carrier
	var safe_punt: float = maxf(0.0, punt_speed) if is_finite(punt_speed) else 0.0
	_is_carried = false
	_carrier = null
	sleeping = false
	_sync_aura_shielding()
	cube_dropped.emit(self, safe_punt)


func is_laser_refractor() -> bool:
	return _cube_variant == &"refractor"


func get_refraction_origin() -> Vector3:
	var pos: Vector3 = global_position if is_inside_tree() else position
	if not pos.is_finite():
		return Vector3.ZERO
	return pos


func get_refracted_laser_direction(incoming_dir: Vector3 = Vector3.FORWARD) -> Vector3:
	var xform_basis: Basis = global_transform.basis if is_inside_tree() else transform.basis
	var fwd: Vector3 = -xform_basis.z
	if not fwd.is_finite() or fwd.length_squared() <= 1e-8:
		if incoming_dir.is_finite() and incoming_dir.length_squared() > 1e-8:
			fwd = incoming_dir.normalized()
		else:
			return Vector3.FORWARD

	var up_y: float = absf(xform_basis.y.y) if is_finite(xform_basis.y.y) else 0.0
	if up_y > 0.72 or _is_carried:
		var flat := Vector3(fwd.x, 0.0, fwd.z)
		if flat.is_finite() and flat.length_squared() > 1e-6:
			return flat.normalized()
		var fallback_flat := Vector3(incoming_dir.x, 0.0, incoming_dir.z)
		if fallback_flat.is_finite() and fallback_flat.length_squared() > 1e-6:
			return fallback_flat.normalized()
		return Vector3.FORWARD

	return fwd.normalized()


# ==============================================================================
# Internal Charge, Aura & Player Shield Meta Synchronization
# ==============================================================================

func _get_safe_charge_duration() -> float:
	if is_finite(_capacitor_charge_duration_sec) and _capacitor_charge_duration_sec > 0.0:
		return _capacitor_charge_duration_sec
	return 14.0


func _energize_capacitor(duration_sec: float) -> void:
	var safe_dur: float = maxf(0.1, duration_sec) if is_finite(duration_sec) else 14.0
	var prev_charged: bool = is_charged()
	_charge_timer = maxf(_charge_timer, safe_dur)
	_feedback_pulse_timer = 0.25
	if not prev_charged:
		_play_cube_sfx(&"sfx_brightspace_chime", -6.0, 1.18)
	_evaluate_charge_and_aura()


func _trigger_feedback_pulse() -> void:
	_feedback_pulse_timer = 0.32
	_update_visual_materials()


func _evaluate_charge_and_aura() -> void:
	var now_charged: bool = is_charged()
	var charge_changed: bool = now_charged != _was_charged
	_was_charged = now_charged

	var next_aura: bool = (not _is_vaporizing) and (_cube_variant == &"companion_boiler" or now_charged)
	var aura_changed: bool = next_aura != _aura_active
	_aura_active = next_aura

	if _shield_dome_mesh != null and is_instance_valid(_shield_dome_mesh):
		_shield_dome_mesh.visible = _aura_active

	if aura_changed or _aura_active:
		_sync_aura_shielding()
	elif not _aura_active and not _tracked_shielded_players.is_empty():
		_revoke_shield_from_all_players()

	_update_visual_materials()
	_sync_interaction_metadata()

	if charge_changed:
		cube_charged_changed.emit(self, now_charged)


func _sync_aura_shielding() -> void:
	if not _aura_active or _is_vaporizing or not is_inside_tree():
		if not _tracked_shielded_players.is_empty():
			_revoke_shield_from_all_players()
		return

	var active_players: Dictionary = {}

	if _shield_aura != null and is_instance_valid(_shield_aura) and _shield_aura.monitoring:
		var overlaps: Array[Node3D] = _shield_aura.get_overlapping_bodies()
		for body: Node3D in overlaps:
			if body != null and is_instance_valid(body) and body.is_in_group(&"player"):
				active_players[body.get_instance_id()] = body

	var tree: SceneTree = get_tree()
	if tree != null and global_position.is_finite():
		var reach: float = _shield_aura_radius + PLAYER_AURA_CAPSULE_MARGIN
		var players: Array[Node] = tree.get_nodes_in_group(&"player")
		for p_node: Node in players:
			if p_node != null and is_instance_valid(p_node) and p_node is Node3D:
				var p3d: Node3D = p_node as Node3D
				if p3d.is_inside_tree() and p3d.global_position.is_finite():
					if p3d.global_position.distance_to(global_position) <= reach:
						active_players[p3d.get_instance_id()] = p3d

	for pid_var: Variant in active_players.keys():
		var p_obj: Variant = active_players[pid_var]
		if typeof(p_obj) == TYPE_OBJECT and p_obj != null and is_instance_valid(p_obj) and p_obj is Node:
			_grant_shield_to_player(p_obj as Node)

	var prev_ids: Array = _tracked_shielded_players.keys()
	for old_id_var: Variant in prev_ids:
		var old_id: int = int(old_id_var)
		if not active_players.has(old_id):
			var wref_var: Variant = _tracked_shielded_players.get(old_id, null)
			if typeof(wref_var) == TYPE_OBJECT and wref_var != null and is_instance_valid(wref_var) and wref_var is WeakRef:
				var target_obj: Object = (wref_var as WeakRef).get_ref()
				if target_obj != null and is_instance_valid(target_obj) and target_obj is Node:
					_revoke_shield_from_player(target_obj as Node)
			_tracked_shielded_players.erase(old_id)


func _grant_shield_to_player(player: Node) -> void:
	if player == null or not is_instance_valid(player) or not player.is_in_group(&"player"):
		return
	var sources: Dictionary = _read_player_aura_sources(player)
	_prune_stale_aura_sources(sources)
	sources[get_instance_id()] = true
	player.set_meta(&"_faraday_aura_sources", sources)
	player.set_meta(&"faraday_shielded", true)
	_tracked_shielded_players[player.get_instance_id()] = weakref(player)


func _revoke_shield_from_player(player: Node) -> void:
	if player == null or not is_instance_valid(player):
		return
	var sources: Dictionary = _read_player_aura_sources(player)
	sources.erase(get_instance_id())
	_prune_stale_aura_sources(sources)
	player.set_meta(&"_faraday_aura_sources", sources)
	player.set_meta(&"faraday_shielded", not sources.is_empty())
	_tracked_shielded_players.erase(player.get_instance_id())


func _revoke_shield_from_all_players() -> void:
	if _tracked_shielded_players.is_empty():
		return
	var refs: Array = _tracked_shielded_players.values()
	_tracked_shielded_players.clear()
	var my_id: int = get_instance_id()
	for ref_var: Variant in refs:
		if typeof(ref_var) == TYPE_OBJECT and ref_var != null and is_instance_valid(ref_var) and ref_var is WeakRef:
			var p_obj: Object = (ref_var as WeakRef).get_ref()
			if p_obj != null and is_instance_valid(p_obj) and p_obj is Node:
				var p_node: Node = p_obj as Node
				var sources: Dictionary = _read_player_aura_sources(p_node)
				sources.erase(my_id)
				_prune_stale_aura_sources(sources)
				p_node.set_meta(&"_faraday_aura_sources", sources)
				p_node.set_meta(&"faraday_shielded", not sources.is_empty())


static func _read_player_aura_sources(player: Node) -> Dictionary:
	if player.has_meta(&"_faraday_aura_sources"):
		var raw_meta: Variant = player.get_meta(&"_faraday_aura_sources")
		if raw_meta is Dictionary:
			return raw_meta as Dictionary
	return {}


static func _prune_stale_aura_sources(sources: Dictionary) -> void:
	if sources.is_empty():
		return
	var stale_keys: Array[Variant] = []
	for key_var: Variant in sources.keys():
		if typeof(key_var) == TYPE_INT:
			var inst: Object = instance_from_id(int(key_var))
			if inst == null or not is_instance_valid(inst):
				stale_keys.append(key_var)
		else:
			stale_keys.append(key_var)
	for dead_key: Variant in stale_keys:
		sources.erase(dead_key)


func _on_aura_body_entered(body: Node3D) -> void:
	if not _aura_active or _is_vaporizing:
		return
	if body != null and is_instance_valid(body) and body.is_in_group(&"player"):
		_grant_shield_to_player(body)


func _on_aura_body_exited(body: Node3D) -> void:
	if body == null or not is_instance_valid(body) or not body.is_in_group(&"player"):
		return
	if not _aura_active or _is_vaporizing or not is_inside_tree():
		_revoke_shield_from_player(body)
		return
	if body.is_inside_tree() and body.global_position.is_finite() and global_position.is_finite():
		if body.global_position.distance_to(global_position) <= _shield_aura_radius + PLAYER_AURA_CAPSULE_MARGIN:
			return
	_revoke_shield_from_player(body)


# ==============================================================================
# Self-Constructing Nodes, Variant Visuals & Audio Helpers
# ==============================================================================

func _capture_deferred_spawn_transform() -> void:
	if _spawn_transform_locked or _is_vaporizing or not is_inside_tree():
		return
	if _initial_spawn_transform != Transform3D.IDENTITY:
		return
	if global_transform.is_finite() and global_position.y > OOB_RESPAWN_Y + 5.0:
		_initial_spawn_transform = _sanitize_transform(global_transform)


static func _sanitize_transform(xform: Transform3D) -> Transform3D:
	if not xform.is_finite():
		return Transform3D.IDENTITY
	var b: Basis = xform.basis
	if absf(b.determinant()) <= 1e-6:
		b = Basis.IDENTITY
	else:
		b = b.orthonormalized()
	return Transform3D(b, xform.origin)


func _has_active_bound_dispenser() -> bool:
	if _dispenser_ref == null:
		return false
	var disp_obj: Object = _dispenser_ref.get_ref()
	if disp_obj == null or not is_instance_valid(disp_obj) or not (disp_obj is Node3D):
		return false
	var disp_node: Node3D = disp_obj as Node3D
	return disp_node.is_inside_tree() and not disp_node.is_queued_for_deletion()


func _ensure_collision_and_interact_nodes() -> void:
	_body_shape = get_node_or_null("BodyCollisionShape") as CollisionShape3D
	if _body_shape == null:
		_body_shape = CollisionShape3D.new()
		_body_shape.name = "BodyCollisionShape"
		add_child(_body_shape)
	_body_shape.position = Vector3.ZERO
	var box: BoxShape3D = _body_shape.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		_body_shape.shape = box
	box.size = Vector3(CUBE_OUTER_SIZE, CUBE_OUTER_SIZE, CUBE_OUTER_SIZE)

	_interact_area = get_node_or_null("InteractArea") as Area3D
	if _interact_area == null:
		_interact_area = Area3D.new()
		_interact_area.name = "InteractArea"
		add_child(_interact_area)
	_interact_area.position = Vector3.ZERO
	PhysicsLayersScript.configure_interactable(_interact_area)
	_interact_area.monitoring = true
	_interact_area.monitorable = true
	_interact_area.set_meta(&"damage_owner", self)
	for igrp: StringName in [&"interactable", &"hackable"]:
		if not _interact_area.is_in_group(igrp):
			_interact_area.add_to_group(igrp)

	_interact_shape = _interact_area.get_node_or_null("InteractShape") as CollisionShape3D
	if _interact_shape == null:
		_interact_shape = CollisionShape3D.new()
		_interact_shape.name = "InteractShape"
		_interact_area.add_child(_interact_shape)
	_interact_shape.position = Vector3.ZERO
	var ibox: BoxShape3D = _interact_shape.shape as BoxShape3D
	if ibox == null:
		ibox = BoxShape3D.new()
		_interact_shape.shape = ibox
	ibox.size = Vector3(INTERACT_BOX_SIZE, INTERACT_BOX_SIZE, INTERACT_BOX_SIZE)


func _ensure_visual_and_aura_nodes() -> void:
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)

	_core_mat = _create_instance_material(COL_STANDBY_AMBER, 0.9, 0.25, 0.15)
	_crest_mat = _create_instance_material(COL_COMPANION_GOLD, 1.35, 0.78, 0.22)
	_lens_mat = _create_instance_material(COL_REFRACTOR_CYAN, 1.85, 0.12, 0.08)

	_dome_mat = StandardMaterial3D.new()
	_dome_mat.vertex_color_use_as_albedo = false
	_dome_mat.vertex_color_is_srgb = false
	_dome_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dome_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_dome_mat.albedo_color = Color(1.0, 0.76, 0.18, 0.11)
	_dome_mat.metallic = 0.14
	_dome_mat.roughness = 0.18
	_dome_mat.emission_enabled = true
	_dome_mat.emission = COL_GOLD_HDR
	_dome_mat.emission_energy_multiplier = 0.85
	_dome_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	_dome_mat.rim_enabled = true
	_dome_mat.rim = 0.85
	_dome_mat.rim_tint = 0.35

	_chassis_mesh = _visual_root.get_node_or_null("ChassisMesh") as MeshInstance3D
	if _chassis_mesh == null:
		_chassis_mesh = MeshInstance3D.new()
		_chassis_mesh.name = "ChassisMesh"
		_visual_root.add_child(_chassis_mesh)
	_chassis_mesh.mesh = _get_or_build_chassis_mesh()

	_status_core_mesh = _visual_root.get_node_or_null("StatusCoreMesh") as MeshInstance3D
	if _status_core_mesh == null:
		_status_core_mesh = MeshInstance3D.new()
		_status_core_mesh.name = "StatusCoreMesh"
		_visual_root.add_child(_status_core_mesh)
	_status_core_mesh.mesh = _get_or_build_status_core_mesh()
	_status_core_mesh.material_override = _core_mat
	_status_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_boiler_crest_mesh = _visual_root.get_node_or_null("BoilerCrestMesh") as MeshInstance3D
	if _boiler_crest_mesh == null:
		_boiler_crest_mesh = MeshInstance3D.new()
		_boiler_crest_mesh.name = "BoilerCrestMesh"
		_visual_root.add_child(_boiler_crest_mesh)
	_boiler_crest_mesh.mesh = _get_or_build_boiler_crest_mesh()
	if _boiler_crest_mesh.mesh != null and _boiler_crest_mesh.mesh.get_surface_count() > 1:
		_boiler_crest_mesh.set_surface_override_material(1, _crest_mat)

	_refract_housing_mesh = _visual_root.get_node_or_null("RefractHousingMesh") as MeshInstance3D
	if _refract_housing_mesh == null:
		_refract_housing_mesh = MeshInstance3D.new()
		_refract_housing_mesh.name = "RefractHousingMesh"
		_visual_root.add_child(_refract_housing_mesh)
	_refract_housing_mesh.mesh = _get_or_build_refract_housing_mesh()
	if _refract_housing_mesh.mesh != null and _refract_housing_mesh.mesh.get_surface_count() > 2:
		_refract_housing_mesh.set_surface_override_material(2, _lens_mat)

	_refract_lens_mesh = _visual_root.get_node_or_null("RefractLensMesh") as MeshInstance3D
	if _refract_lens_mesh == null:
		_refract_lens_mesh = MeshInstance3D.new()
		_refract_lens_mesh.name = "RefractLensMesh"
		_visual_root.add_child(_refract_lens_mesh)
	_refract_lens_mesh.position = Vector3(0.0, 0.0, -0.352)
	_refract_lens_mesh.mesh = _get_or_build_refract_lens_mesh()
	_refract_lens_mesh.material_override = _lens_mat
	_refract_lens_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_charge_light = _visual_root.get_node_or_null("ChargeLight") as OmniLight3D
	if _charge_light == null:
		_charge_light = OmniLight3D.new()
		_charge_light.name = "ChargeLight"
		_visual_root.add_child(_charge_light)
	_charge_light.shadow_enabled = false
	_charge_light.position = Vector3.ZERO
	_charge_light.distance_fade_enabled = true
	_charge_light.distance_fade_begin = 22.0
	_charge_light.distance_fade_length = 8.0

	_shield_dome_mesh = _visual_root.get_node_or_null("ShieldDomeMesh") as MeshInstance3D
	if _shield_dome_mesh == null:
		_shield_dome_mesh = MeshInstance3D.new()
		_shield_dome_mesh.name = "ShieldDomeMesh"
		_visual_root.add_child(_shield_dome_mesh)
	_shield_dome_mesh.mesh = _get_or_build_unit_dome_mesh()
	_shield_dome_mesh.material_override = _dome_mat
	_shield_dome_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_dome_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	_shield_aura = get_node_or_null("FaradayShieldAura") as Area3D
	if _shield_aura == null:
		_shield_aura = Area3D.new()
		_shield_aura.name = "FaradayShieldAura"
		add_child(_shield_aura)
	_shield_aura.position = Vector3.ZERO
	_shield_aura.collision_layer = 0
	_shield_aura.collision_mask = PhysicsLayersScript.PLAYER_BODY
	_shield_aura.monitoring = true
	_shield_aura.monitorable = false

	_shield_aura_shape = _shield_aura.get_node_or_null("ShieldAuraShape") as CollisionShape3D
	if _shield_aura_shape == null:
		_shield_aura_shape = CollisionShape3D.new()
		_shield_aura_shape.name = "ShieldAuraShape"
		_shield_aura.add_child(_shield_aura_shape)
	_shield_aura_shape.position = Vector3.ZERO
	_shield_aura_sphere = _shield_aura_shape.shape as SphereShape3D
	if _shield_aura_sphere == null:
		_shield_aura_sphere = SphereShape3D.new()
		_shield_aura_shape.shape = _shield_aura_sphere

	if not _shield_aura.body_entered.is_connected(_on_aura_body_entered):
		_shield_aura.body_entered.connect(_on_aura_body_entered)
	if not _shield_aura.body_exited.is_connected(_on_aura_body_exited):
		_shield_aura.body_exited.connect(_on_aura_body_exited)

	_sync_aura_geometry()


static func _create_instance_material(
	base_col: Color,
	emission_energy: float,
	metallic_val: float,
	roughness_val: float
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.vertex_color_is_srgb = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.albedo_color = base_col
	mat.metallic = metallic_val
	mat.roughness = roughness_val
	mat.emission_enabled = true
	mat.emission = base_col
	mat.emission_energy_multiplier = emission_energy
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	return mat


func _sync_aura_geometry() -> void:
	var safe_r: float = clampf(_shield_aura_radius, 0.25, 25.0)
	if _shield_aura_sphere != null:
		_shield_aura_sphere.radius = safe_r
	if _shield_dome_mesh != null and is_instance_valid(_shield_dome_mesh):
		_shield_dome_mesh.scale = Vector3.ONE * safe_r
	if _charge_light != null and is_instance_valid(_charge_light):
		_charge_light.omni_range = maxf(3.2, safe_r * 1.45)


func _apply_variant_configuration() -> void:
	if _boiler_crest_mesh != null and is_instance_valid(_boiler_crest_mesh):
		_boiler_crest_mesh.visible = (_cube_variant == &"companion_boiler")
	if _refract_housing_mesh != null and is_instance_valid(_refract_housing_mesh):
		_refract_housing_mesh.visible = (_cube_variant == &"refractor")
	if _refract_lens_mesh != null and is_instance_valid(_refract_lens_mesh):
		_refract_lens_mesh.visible = (_cube_variant == &"refractor")
	_evaluate_charge_and_aura()


func _update_visual_materials() -> void:
	if _core_mat == null:
		return

	var pulse_boost: float = 0.0
	if _feedback_pulse_timer > 0.0:
		pulse_boost = (_feedback_pulse_timer / 0.32) * 2.4

	match _cube_variant:
		&"capacitor":
			if is_charged():
				var low_warn: float = 1.0
				if not _pad_energized and _charge_timer > 0.0 and _charge_timer < 3.0:
					low_warn = 0.55 + 0.45 * absf(sin(_anim_time * 14.0))
				_core_mat.albedo_color = COL_GOLD_HDR
				_core_mat.emission = COL_GOLD_HDR
				_core_mat.emission_energy_multiplier = 4.2 * low_warn + pulse_boost
				if _charge_light != null:
					_charge_light.visible = true
					_charge_light.light_color = COL_GOLD_HDR
					_charge_light.light_energy = 1.85 * low_warn
			else:
				_core_mat.albedo_color = COL_CAPACITOR_IDLE.lerp(COL_GOLD_HDR, clampf(pulse_boost * 0.3, 0.0, 1.0))
				_core_mat.emission = _core_mat.albedo_color
				_core_mat.emission_energy_multiplier = 0.85 + pulse_boost
				if _charge_light != null:
					_charge_light.visible = pulse_boost > 0.05
					_charge_light.light_color = COL_CAPACITOR_IDLE
					_charge_light.light_energy = pulse_boost * 0.5
		&"companion_boiler":
			var warm_breath: float = 0.92 + 0.08 * sin(_anim_time * 2.6)
			_core_mat.albedo_color = COL_COMPANION_GOLD
			_core_mat.emission = COL_GOLD_HDR
			_core_mat.emission_energy_multiplier = 2.8 * warm_breath + pulse_boost
			if _crest_mat != null:
				_crest_mat.albedo_color = COL_COMPANION_GOLD
				_crest_mat.emission = COL_GOLD_HDR
				_crest_mat.emission_energy_multiplier = 1.45 * warm_breath + pulse_boost * 0.5
			if _charge_light != null:
				_charge_light.visible = true
				_charge_light.light_color = COL_COMPANION_GOLD
				_charge_light.light_energy = 1.35 * warm_breath
		&"refractor":
			_core_mat.albedo_color = COL_REFRACTOR_CYAN
			_core_mat.emission = COL_REFRACTOR_CYAN
			_core_mat.emission_energy_multiplier = 1.55 + pulse_boost
			if _lens_mat != null:
				_lens_mat.albedo_color = Color(0.55, 0.94, 1.0, 1.0)
				_lens_mat.emission = COL_REFRACTOR_CYAN
				_lens_mat.emission_energy_multiplier = 2.15 + pulse_boost
			if _charge_light != null:
				_charge_light.visible = pulse_boost > 0.05
				_charge_light.light_color = COL_REFRACTOR_CYAN
				_charge_light.light_energy = pulse_boost * 0.55
		_:
			_core_mat.albedo_color = COL_STANDBY_AMBER
			_core_mat.emission = COL_STANDBY_AMBER
			_core_mat.emission_energy_multiplier = 0.72 + pulse_boost
			if _charge_light != null:
				_charge_light.visible = pulse_boost > 0.05
				_charge_light.light_color = COL_STANDBY_AMBER
				_charge_light.light_energy = pulse_boost * 0.45

	if _dome_mat != null and _aura_active:
		var shimmer: float = 0.92 + 0.08 * sin(_anim_time * 3.4)
		_dome_mat.albedo_color = Color(1.0, 0.76, 0.18, 0.105 * shimmer)
		_dome_mat.emission_energy_multiplier = 0.85 * shimmer


func _sync_interaction_metadata() -> void:
	var prompt_str: String = get_interaction_prompt()
	set_meta(&"interaction_label", prompt_str)
	if _interact_area != null and is_instance_valid(_interact_area):
		_interact_area.set_meta(&"interaction_label", prompt_str)


func _play_cube_sfx(patch_id: StringName, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null("/root/AudioSynthesizer")
	if audio == null or not is_instance_valid(audio):
		return
	if global_position.is_finite() and audio.has_method(&"play_sfx_3d"):
		audio.call(&"play_sfx_3d", patch_id, global_position, volume_db, pitch_scale)
	elif audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id, volume_db, pitch_scale)


# ==============================================================================
# Static Procedural Mesh Builders (0.72m Beveled Obsidian & Braided-Copper Block)
# ==============================================================================

static func _face_bases() -> Array[Basis]:
	return [
		Basis.IDENTITY,
		Basis(Vector3(1.0, 0.0, 0.0), PI),
		Basis(Vector3(0.0, 0.0, 1.0), -PI * 0.5),
		Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5),
		Basis(Vector3(1.0, 0.0, 0.0), PI * 0.5),
		Basis(Vector3(1.0, 0.0, 0.0), -PI * 0.5),
	]


static func _get_or_build_chassis_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_cube_chassis_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_recess: Color = _vc(0.58, 0.16, 0.0, 0.0)
	var vc_plate: Color = _vc(0.96, 0.06, 0.0, 0.0)
	var vc_gold_lo: Color = _vc(0.72, 0.14, 0.0, 0.25)
	var vc_gold_hi: Color = _vc(1.0, 0.05, 0.0, 0.25)

	# Inner obsidian dielectric core body
	ArchPrimitivesScript.add_box(st_dark, Vector3.ZERO, Vector3(0.636, 0.636, 0.636), vc_recess, vc_plate, 1.4)

	# Six chamfered obsidian face armor plates with recessed central core window
	for f_basis: Basis in _face_bases():
		# Four beveled armor segments framing the 0.22m central status aperture (y = 0.318..0.360)
		ArchPrimitivesScript.add_tapered_prism(
			st_dark, f_basis * Vector3(0.0, 0.318, -0.195),
			Vector2(0.56, 0.17), Vector2(0.50, 0.13), 0.042,
			vc_recess, vc_plate, 1.5, f_basis
		)
		ArchPrimitivesScript.add_tapered_prism(
			st_dark, f_basis * Vector3(0.0, 0.318, 0.195),
			Vector2(0.56, 0.17), Vector2(0.50, 0.13), 0.042,
			vc_recess, vc_plate, 1.5, f_basis
		)
		ArchPrimitivesScript.add_tapered_prism(
			st_dark, f_basis * Vector3(-0.195, 0.318, 0.0),
			Vector2(0.17, 0.22), Vector2(0.13, 0.22), 0.042,
			vc_recess, vc_plate, 1.5, f_basis
		)
		ArchPrimitivesScript.add_tapered_prism(
			st_dark, f_basis * Vector3(0.195, 0.318, 0.0),
			Vector2(0.17, 0.22), Vector2(0.13, 0.22), 0.042,
			vc_recess, vc_plate, 1.5, f_basis
		)

		# Braided-copper circular core retaining bezel collar & 4 cardinal busbar lugs
		ArchPrimitivesScript.add_cylinder(
			st_gold, f_basis * Vector3(0.0, 0.318, 0.0),
			0.118, 0.104, 0.036, 12, false, true, vc_gold_lo, vc_gold_hi, f_basis
		)
		ArchPrimitivesScript.add_cylinder(
			st_dark, f_basis * Vector3(0.0, 0.320, 0.0),
			0.090, 0.090, 0.036, 12, false, true, vc_recess, vc_recess, f_basis
		)
		for lug_idx: int in range(4):
			var ang: float = float(lug_idx) * PI * 0.5 + PI * 0.25
			var lx: float = cos(ang) * 0.145
			var lz: float = sin(ang) * 0.145
			ArchPrimitivesScript.add_box(
				st_gold, f_basis * Vector3(lx, 0.342, lz),
				Vector3(0.036, 0.026, 0.036), vc_gold_lo, vc_gold_hi, 1.5, f_basis
			)

	# 12 recessed braided-copper edge busbars + clamp ribs
	var edge_off: float = 0.322
	var signs: Array[float] = [-1.0, 1.0]
	for sa: float in signs:
		for sb: float in signs:
			# X-aligned edges
			ArchPrimitivesScript.add_box(
				st_gold, Vector3(0.0, sa * edge_off, sb * edge_off),
				Vector3(0.46, 0.046, 0.046), vc_gold_lo, vc_gold_hi, 2.0
			)
			# Y-aligned edges
			ArchPrimitivesScript.add_box(
				st_gold, Vector3(sa * edge_off, 0.0, sb * edge_off),
				Vector3(0.046, 0.46, 0.046), vc_gold_lo, vc_gold_hi, 2.0
			)
			# Z-aligned edges
			ArchPrimitivesScript.add_box(
				st_gold, Vector3(sa * edge_off, sb * edge_off, 0.0),
				Vector3(0.046, 0.046, 0.46), vc_gold_lo, vc_gold_hi, 2.0
			)
			for rib: float in [-0.14, 0.0, 0.14]:
				ArchPrimitivesScript.add_box(
					st_gold, Vector3(rib, sa * 0.330, sb * 0.330),
					Vector3(0.028, 0.048, 0.048), vc_gold_lo, vc_gold_hi, 2.0
				)
				ArchPrimitivesScript.add_box(
					st_gold, Vector3(sa * 0.330, rib, sb * 0.330),
					Vector3(0.048, 0.028, 0.048), vc_gold_lo, vc_gold_hi, 2.0
				)
				ArchPrimitivesScript.add_box(
					st_gold, Vector3(sa * 0.330, sb * 0.330, rib),
					Vector3(0.048, 0.048, 0.028), vc_gold_lo, vc_gold_hi, 2.0
				)

	# 8 heavy Boilermaker corner bumpers defining exact 0.72m (+/-0.36m) outer envelope
	for sx: float in signs:
		for sy: float in signs:
			for sz: float in signs:
				var c_pos := Vector3(sx * 0.308, sy * 0.308, sz * 0.308)
				ArchPrimitivesScript.add_box(
					st_dark, c_pos, Vector3(0.104, 0.104, 0.104), vc_recess, vc_plate, 1.5
				)
				ArchPrimitivesScript.add_box(
					st_gold, Vector3(sx * 0.314, sy * 0.314, sz * 0.314),
					Vector3(0.084, 0.084, 0.084), vc_gold_lo, vc_gold_hi, 1.8
				)

	var dark_mat: Material = MaterialLibraryScript.get_dark_metal()
	var gold_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_dark, dark_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, gold_mat, mesh, false)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_status_core_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_cube_status_core_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_glow: Color = _vc(1.0, 0.0, 0.0, 0.0)
	for f_basis: Basis in _face_bases():
		ArchPrimitivesScript.add_cylinder(
			st, f_basis * Vector3(0.0, 0.338, 0.0),
			0.078, 0.072, 0.020, 12, false, true, vc_glow, vc_glow, f_basis
		)
		for pip_idx: int in range(4):
			var ang: float = float(pip_idx) * PI * 0.5
			var px: float = cos(ang) * 0.235
			var pz: float = sin(ang) * 0.235
			ArchPrimitivesScript.add_box(
				st, f_basis * Vector3(px, 0.355, pz),
				Vector3(0.052, 0.012, 0.016) if (pip_idx % 2 == 1) else Vector3(0.016, 0.012, 0.052),
				vc_glow, vc_glow, 1.0, f_basis
			)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, null, null, false)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_boiler_crest_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_cube_boiler_crest_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_black: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_crest: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_dark: Color = _vc(0.85, 0.06, 0.0, 0.0)
	var vc_gold: Color = _vc(1.0, 0.02, 0.0, 0.3)

	# Purdue Gold & Black Boilermaker crest stencil/relief plates on all 6 faces
	for f_basis: Basis in _face_bases():
		# Black obsidian shield escutcheon frame around core
		ArchPrimitivesScript.add_tapered_prism(
			st_black, f_basis * Vector3(0.0, 0.356, 0.0),
			Vector2(0.36, 0.36), Vector2(0.32, 0.32), 0.006,
			vc_dark, vc_dark, 1.0, f_basis
		)
		# Stylized Purdue Boilermaker crest relief bars (top/bottom locomotive cowcatcher & side wings)
		ArchPrimitivesScript.add_box(
			st_crest, f_basis * Vector3(0.0, 0.361, -0.135),
			Vector3(0.24, 0.008, 0.028), vc_gold, vc_gold, 1.0, f_basis
		)
		ArchPrimitivesScript.add_box(
			st_crest, f_basis * Vector3(0.0, 0.361, 0.135),
			Vector3(0.20, 0.008, 0.028), vc_gold, vc_gold, 1.0, f_basis
		)
		ArchPrimitivesScript.add_box(
			st_crest, f_basis * Vector3(-0.135, 0.361, 0.0),
			Vector3(0.028, 0.008, 0.22), vc_gold, vc_gold, 1.0, f_basis
		)
		ArchPrimitivesScript.add_box(
			st_crest, f_basis * Vector3(0.135, 0.361, 0.0),
			Vector3(0.028, 0.008, 0.22), vc_gold, vc_gold, 1.0, f_basis
		)
		# Corner Boilermaker rivets
		for sx: float in [-0.135, 0.135]:
			for sz: float in [-0.135, 0.135]:
				ArchPrimitivesScript.add_cylinder(
					st_crest, f_basis * Vector3(sx, 0.358, sz),
					0.022, 0.018, 0.010, 8, false, true, vc_gold, vc_gold, f_basis
				)

	var dark_mat: Material = MaterialLibraryScript.get_dark_metal()
	var gold_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_black, dark_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_crest, gold_mat, mesh, false)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_refract_housing_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_cube_refract_housing_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_dark: Color = _vc(0.88, 0.06, 0.0, 0.0)
	var vc_gold: Color = _vc(1.0, 0.04, 0.0, 0.25)
	var vc_glow: Color = _vc(1.0, 0.0, 0.0, 0.0)

	# Forward -Z precision optical collimator housing (oriented outward along -Z)
	var neg_z_basis := Basis(Vector3(1.0, 0.0, 0.0), -PI * 0.5)
	ArchPrimitivesScript.add_cylinder(
		st_dark, Vector3(0.0, 0.0, -0.320),
		0.195, 0.172, 0.046, 16, false, true, vc_dark, vc_dark, neg_z_basis
	)
	ArchPrimitivesScript.add_cylinder(
		st_gold, Vector3(0.0, 0.0, -0.342),
		0.176, 0.158, 0.026, 16, false, true, vc_gold, vc_gold, neg_z_basis
	)
	for fin_idx: int in range(4):
		var ang: float = float(fin_idx) * PI * 0.5 + PI * 0.25
		var fx: float = cos(ang) * 0.185
		var fy: float = sin(ang) * 0.185
		ArchPrimitivesScript.add_box(
			st_gold, Vector3(fx, fy, -0.348),
			Vector3(0.032, 0.032, 0.030), vc_gold, vc_gold, 1.0
		)

	# Top (+Y) directional chevron pointing unambiguously along -Z
	var left_arm_basis := Basis(Vector3.UP, deg_to_rad(-36.0))
	var right_arm_basis := Basis(Vector3.UP, deg_to_rad(36.0))

	ArchPrimitivesScript.add_box(
		st_dark, Vector3(0.0, 0.360, -0.02),
		Vector3(0.32, 0.008, 0.36), vc_dark, vc_dark, 1.0
	)
	ArchPrimitivesScript.add_box(
		st_gold, Vector3(-0.062, 0.365, -0.065),
		Vector3(0.040, 0.012, 0.22), vc_gold, vc_gold, 1.0, left_arm_basis
	)
	ArchPrimitivesScript.add_box(
		st_gold, Vector3(0.062, 0.365, -0.065),
		Vector3(0.040, 0.012, 0.22), vc_gold, vc_gold, 1.0, right_arm_basis
	)
	# Luminous optical sightline & chevron core pointing to -Z
	ArchPrimitivesScript.add_box(
		st_glow, Vector3(-0.058, 0.369, -0.065),
		Vector3(0.018, 0.008, 0.19), vc_glow, vc_glow, 1.0, left_arm_basis
	)
	ArchPrimitivesScript.add_box(
		st_glow, Vector3(0.058, 0.369, -0.065),
		Vector3(0.018, 0.008, 0.19), vc_glow, vc_glow, 1.0, right_arm_basis
	)
	ArchPrimitivesScript.add_box(
		st_glow, Vector3(0.0, 0.369, 0.05),
		Vector3(0.020, 0.008, 0.18), vc_glow, vc_glow, 1.0
	)

	var dark_mat: Material = MaterialLibraryScript.get_dark_metal()
	var gold_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_dark, dark_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, gold_mat, mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_glow, null, mesh, false)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_refract_lens_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_cube_refract_lens_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_lens: Color = _vc(1.0, 0.0, 0.0, 0.0)
	var neg_z_basis := Basis(Vector3(1.0, 0.0, 0.0), -PI * 0.5)

	# Stepped convex crystal prism lens facing -Z
	ArchPrimitivesScript.add_cylinder(
		st, Vector3(0.0, 0.0, 0.012),
		0.142, 0.118, 0.018, 16, true, true, vc_lens, vc_lens, neg_z_basis
	)
	ArchPrimitivesScript.add_cylinder(
		st, Vector3(0.0, 0.0, -0.006),
		0.118, 0.064, 0.014, 16, false, true, vc_lens, vc_lens, neg_z_basis
	)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, null, null, true, 48.0)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_unit_dome_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_shield_unit_dome_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_dome: Color = _vc(1.0, 0.0, 0.0, 0.0)
	var rings: int = 12
	var segs: int = 24
	for r: int in range(rings):
		var phi0: float = -PI * 0.5 + PI * float(r) / float(rings)
		var phi1: float = -PI * 0.5 + PI * float(r + 1) / float(rings)
		var y0: float = sin(phi0)
		var y1: float = sin(phi1)
		var rad0: float = maxf(0.0, cos(phi0))
		var rad1: float = maxf(0.0, cos(phi1))
		var h: float = y1 - y0
		if h <= 1e-4:
			continue
		ArchPrimitivesScript.add_cylinder(
			st, Vector3(0.0, y0, 0.0),
			rad0, rad1, h, segs, false, false, vc_dome, vc_dome
		)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, null, null, true, 65.0)
	_mesh_cache[cache_key] = mesh
	return mesh
