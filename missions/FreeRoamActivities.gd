extends Node
## Free-Roam Sandbox 4 Repeatable Side Activities & Ending B Provost Command Wheel (M4C-4).
## Dispatched dynamically over 99.9 FM — Radio Free Chauncey by Sable (Cyan Hologram Coronas).
##
## Architecture Guarantees:
## - NO class_name (prevents global script class cache drift during parallel Wave 3 execution).
## - Zero parse-time cross-track coupling: ONLY preloads frozen M1 spine scripts (Schemas, PhysicsLayers).
## - All enemy, vehicle, interactable, and shader resources load dynamically via ResourceLoader.exists/load
##   with genuine procedural 3D / Jolt physics fallbacks.
## - Never overwrites GameState.current_mission_id (reserved for M01..M06); syncs MissionManager.active_side_activity_id.
## - Never double-emits EventBus signals already emitted by GameState or AudioSynthesizer.
## - Stores strictly JSON-safe primitives in GameState.side_activity_records (no StringName/Vector3/Object).
## - Orphan-free node lifecycle: all spawned world/FX/Provost nodes are parented to managed child containers
##   and cleanly freed on completion, abandonment, timer expiry, reset, and _exit_tree().

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

# ==============================================================================
# Canonical Constants
# ==============================================================================
const SIDE_ACTIVITY_IDS: Array[StringName] = [
	&"side_grand_prix",
	&"side_rootkit_relay",
	&"side_swarm_bounty",
	&"side_cryo_drop",
]

const DUO_SEED_ROTATION_SEC: float = 30.0
const CRYO_DROP_HOLDOUT_SEC: float = 30.0
const CRYO_DROP_INTERVAL_SEC: float = 360.0

const GRAND_PRIX_GOLD_SEC: float = 68.0
const GRAND_PRIX_SILVER_SEC: float = 82.0
const GRAND_PRIX_BRONZE_SEC: float = 98.0

const SMASH_RUN_TARGET_BARRICADES: int = 18
const SMASH_RUN_TIME_LIMIT_SEC: float = 60.0

const MIN_CYBER_RAM_FLOOR: float = 8.0
const MAX_CYBER_RAM_CAP: float = 16.0

const CRYO_ERUPTION_RADIUS_M: float = 36.0
const CRYO_ERUPTION_HEIGHT_M: float = 14.0
const CRYO_ERUPTION_STACKS: float = 4.0
const CRYO_ERUPTION_PLUME_TTL_SEC: float = 2.5
const CRYO_DROP_MIN_HEAT: float = 450.0  # Guarantees 3★ under both Schemas (380) and SCOPE (450)

const RADIO_STATION_SABLE: String = "99.9 FM Radio Free Chauncey"
const CORONA_COLOR_CYAN: Color = Color(0.12, 0.92, 1.0, 1.0)
const COLOR_OLD_GOLD: Color = Color(0.95, 0.78, 0.28, 1.0)
const COLOR_CRYO_CYAN: Color = Color(0.28, 0.90, 1.0, 0.62)

const PROVOST_POWER_SUMMON_STALKERS: StringName = &"summon_gold_stalkers"
const PROVOST_POWER_CALL_LOCOMOTIVE: StringName = &"call_locomotive_vii"
const PROVOST_POWER_CRYO_ERUPTION: StringName = &"trigger_cryo_eruption"

const PROVOST_POWER_IDS: Array[StringName] = [
	PROVOST_POWER_SUMMON_STALKERS,
	PROVOST_POWER_CALL_LOCOMOTIVE,
	PROVOST_POWER_CRYO_ERUPTION,
]

const PROVOST_MAX_ALLY_STALKERS: int = 4
const PROVOST_MAX_LOCOMOTIVES: int = 1
const PROVOST_ALLY_IFF_DURATION_SEC: float = 3600.0

const CHECKPOINT_TRIGGER_RADIUS_M: float = 12.0
const CALLBOX_PROXIMITY_RADIUS_M: float = 12.0
const CRATE_INTERACT_RADIUS_M: float = 4.5

const DESTRUCTIBLE_PROP_SCENE_PATH: String = "res://entities/interactables/DestructibleProp.tscn"
const HOLOGRAM_SHADER_PATH: String = "res://shaders/hologram_ui.gdshader"

# Medal ranking map for persistent best-medal comparison
const MEDAL_RANK: Dictionary = {
	"none": 0,
	"bronze": 1,
	"silver": 2,
	"gold": 3,
}

const INT64_MAX_SAFE: int = 9223372036854775807
const MAX_SAFE_INT_STRING_DIGITS: int = 18
const MAX_SAFE_FLOAT_STRING_EXP: int = 308
const MAX_RECORD_RAM_VARIANT_INDEX: int = 1024
const MAX_ACTIVITY_DURATION_SEC: float = 86400.0

const _FREED_STRIP_GROUPS: Array[StringName] = [
	&"enemies",
	&"destructible",
	&"destructible_props",
	&"dynamic_props",
	&"provost_allies",
	&"interactables",
	&"interactable",
	&"hackable",
	&"vehicles",
	&"vehicle_entry",
]

# ==============================================================================
# Local Activity & Provost Signals
# ==============================================================================
signal activity_started(activity_id: StringName, variant_index: int, spec: Dictionary)
signal activity_progressed(activity_id: StringName, progress: int, target: int, waypoint: Vector3)
signal activity_completed(activity_id: StringName, result: Dictionary)
signal activity_abandoned(activity_id: StringName, reason: String)
signal provost_power_executed(power_id: StringName, world_pos: Vector3, result: Dictionary)

# ==============================================================================
# Public Inspectable Runtime Properties
# ==============================================================================
var active_activity_id: StringName = &""
var active_variant_index: int = 0
var time_remaining: float = 0.0
var elapsed_time_sec: float = 0.0
var has_active_waypoint: bool = false
var active_waypoint: Vector3 = Vector3.ZERO
var active_timer_count: int = 0
var active_cryo_drop_count: int = 0
var relay_progress: int = 0
var duo_seed_rotation_sec: float = DUO_SEED_ROTATION_SEC
var cryo_drop_holdout_sec: float = CRYO_DROP_HOLDOUT_SEC
var cryo_drop_interval_sec: float = CRYO_DROP_INTERVAL_SEC

## Optional explicit 3D world parent override for spawned sandbox entities.
var _world_root_override: Variant = null
var world_root_override: Node3D:
	get:
		if is_instance_valid(_world_root_override) and _world_root_override is Node3D:
			return _world_root_override as Node3D
		return null
	set(value):
		_set_world_root_override(value)

# ==============================================================================
# Internal Runtime State
# ==============================================================================
var _progress: int = 0
var _target_count: int = 0
var _phase: StringName = &""
var _active_waypoints: Array[Vector3] = []
var _active_relay_positions: Array[Vector3] = []
var _hacked_relay_indices: Array[int] = []
var _active_bounty_enemy: Variant = null
var _active_bounty_enemy_type: StringName = &""
var _active_crate_node: Variant = null
var _cryo_drop_countdown_sec: float = CRYO_DROP_INTERVAL_SEC
var _cryo_plaza_cursor: int = 0
var _cryo_holdout_active: bool = false
var _cryo_patrol_spawned: bool = false
var _cryo_holdout_elapsed_sec: float = 0.0
var _suppress_callbox_sfx: bool = false
var _standalone_provost_unlocked: bool = false
var _event_bus_connected: bool = false
var _last_provost_result: Dictionary = {}
var _radio_line_cursor: int = 0

var _activity_run_token: int = 0
var _activity_spawn_parent: Variant = null
var _activity_container: Variant = null
var _provost_container: Variant = null
var _fx_container: Variant = null
var _activity_nodes: Array = []
var _barricade_nodes: Array = []
var _checkpoint_marker: Variant = null
var _provost_ally_nodes: Array = []
var _provost_locomotive_node: Variant = null
var _fx_entries: Array[Dictionary] = []


# ==============================================================================
# Inner Genuine 3D Interactive Fallback Entities (Zero External Scene Coupling)
# ==============================================================================

class SmashBarricadeBody extends RigidBody3D:
	signal barricade_destroyed(world_pos: Vector3)

	var max_hp: float = 80.0
	var current_hp: float = 80.0
	var is_destroyed: bool = false

	func _init() -> void:
		name = "PALRoadblockBarricade"
		mass = 95.0
		linear_damp = 0.45
		angular_damp = 0.65

	func _ready() -> void:
		PhysicsLayersScript.configure_prop(self)
		add_to_group(&"destructible")

	func _is_dying() -> bool:
		var cur: Node = self
		while cur != null:
			if cur.is_queued_for_deletion():
				return true
			cur = cur.get_parent()
		return false

	func apply_damage(
		amount: float,
		hit_pos: Vector3 = Vector3.ZERO,
		_source: Node = null,
		_damage_type: StringName = &"kinetic",
		_is_weakpoint: bool = false
	) -> float:
		if is_destroyed or _is_dying():
			return 0.0
		var applied: float = amount if (is_finite(amount) and amount > 0.0) else 0.0
		if applied <= 0.0:
			return 0.0
		take_damage(applied, hit_pos, Vector3.ZERO, _damage_type)
		return applied

	func take_damage(
		amount: float,
		hit_pos: Vector3 = Vector3.ZERO,
		impulse: Vector3 = Vector3.ZERO,
		_damage_type: StringName = &"kinetic"
	) -> bool:
		if is_destroyed or _is_dying() or not is_finite(amount) or amount <= 0.0:
			return false
		current_hp = maxf(0.0, current_hp - amount)
		if impulse.is_finite():
			var imp_len_sq: float = impulse.length_squared()
			if is_finite(imp_len_sq) and imp_len_sq > 1e-4:
				apply_central_impulse(impulse.limit_length(50000.0))
		if current_hp <= 0.0:
			is_destroyed = true
			var pos: Vector3 = global_position if (is_inside_tree() and global_position.is_finite()) else (
				hit_pos if hit_pos.is_finite() else position
			)
			if is_in_group(&"destructible"):
				remove_from_group(&"destructible")
			collision_layer = 0
			collision_mask = 0
			visible = false
			barricade_destroyed.emit(pos)
			return true
		return false


class AnvilCryoCrate extends Node3D:
	signal crate_interacted(crate: Node3D)

	var is_cracked: bool = false

	func _init() -> void:
		name = "AnvilHardwareCrate"

	func _ready() -> void:
		add_to_group(&"hackable")
		add_to_group(&"interactables")

	func _is_dying() -> bool:
		var cur: Node = self
		while cur != null:
			if cur.is_queued_for_deletion():
				return true
			cur = cur.get_parent()
		return false

	func can_interact(_actor: Node = null) -> bool:
		return not is_cracked and not _is_dying()

	func get_prompt_text() -> String:
		return "CRACK ANVIL CRYO-CRATE" if can_interact() else "HOLD POSITION"

	func get_key_hint() -> String:
		return "E"

	func interact(_actor: Node = null) -> bool:
		if is_cracked or _is_dying():
			return false
		is_cracked = true
		crate_interacted.emit(self)
		return true

	func receive_quickhack(_hack_id: StringName, _source: Node = null) -> bool:
		return interact(_source)

	func apply_quickhack(_hack_id: StringName, _source: Node = null, _params: Dictionary = {}) -> bool:
		return interact(_source)


# ==============================================================================
# Lifecycle
# ==============================================================================

func _enter_tree() -> void:
	_connect_event_bus()


func _ready() -> void:
	_connect_event_bus()


func _exit_tree() -> void:
	_activity_run_token += 1
	_activity_spawn_parent = null
	if active_activity_id != &"":
		var prev_id: StringName = active_activity_id
		var mm: Node = _mission_manager()
		if mm != null and is_instance_valid(mm) and "active_side_activity_id" in mm and mm.get("active_side_activity_id") == prev_id:
			mm.set("active_side_activity_id", &"")
		_reset_active_fields()
	_disconnect_event_bus()
	_cleanup_activity_nodes()
	_cleanup_provost_nodes()
	_cleanup_fx_nodes()
	_clear_containers()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_activity_run_token += 1
		_activity_spawn_parent = null
		_cleanup_activity_nodes()
		_cleanup_provost_nodes()
		_cleanup_fx_nodes()
		_clear_containers()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)
	_tick_transient_fx(dt)
	_animate_checkpoint_marker(dt)
	if active_activity_id != &"":
		tick_activity(dt)
	else:
		tick_freeroam_events(dt)


# ==============================================================================
# Safe Autoload & SceneTree Resolution (In-Tree + Off-Tree Safe)
# ==============================================================================

func _get_tree_safe() -> SceneTree:
	if is_inside_tree():
		return get_tree()
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		return loop as SceneTree
	return null


func _get_root_viewport() -> Window:
	var tree: SceneTree = _get_tree_safe()
	if tree != null:
		return tree.root
	return null


func _get_autoload(singleton_name: String) -> Node:
	if is_inside_tree():
		var direct: Node = get_node_or_null("/root/" + singleton_name)
		if direct != null:
			return direct
	var root_vp: Window = _get_root_viewport()
	if root_vp != null:
		return root_vp.get_node_or_null(singleton_name)
	return null


func _event_bus() -> Node:
	return _get_autoload("EventBus")


func _game_state() -> Node:
	return _get_autoload("GameState")


func _campus_director() -> Node:
	return _get_autoload("CampusDirector")


func _mission_manager() -> Node:
	return _get_autoload("MissionManager")


func _audio_synth() -> Node:
	return _get_autoload("AudioSynthesizer")


func _connect_event_bus() -> void:
	if _event_bus_connected:
		return
	var bus: Node = _event_bus()
	if bus == null:
		return
	if bus.has_signal(&"enemy_eliminated"):
		var cb_enemy := Callable(self, "_on_enemy_eliminated")
		if not bus.is_connected(&"enemy_eliminated", cb_enemy):
			bus.connect(&"enemy_eliminated", cb_enemy)
	if bus.has_signal(&"hack_executed"):
		var cb_hack := Callable(self, "_on_hack_executed")
		if not bus.is_connected(&"hack_executed", cb_hack):
			bus.connect(&"hack_executed", cb_hack)
	_event_bus_connected = true


func _disconnect_event_bus() -> void:
	if not _event_bus_connected:
		return
	var bus: Node = _event_bus()
	if bus != null:
		var cb_enemy := Callable(self, "_on_enemy_eliminated")
		if bus.has_signal(&"enemy_eliminated") and bus.is_connected(&"enemy_eliminated", cb_enemy):
			bus.disconnect(&"enemy_eliminated", cb_enemy)
		var cb_hack := Callable(self, "_on_hack_executed")
		if bus.has_signal(&"hack_executed") and bus.is_connected(&"hack_executed", cb_hack):
			bus.disconnect(&"hack_executed", cb_hack)
	_event_bus_connected = false


func _is_freeroam_active() -> bool:
	var gs: Node = _game_state()
	if gs == null:
		return true
	if "is_freeroam" in gs:
		return bool(gs.get("is_freeroam"))
	return true


static func _is_node_dead_or_dying(node_var: Variant) -> bool:
	if typeof(node_var) != TYPE_OBJECT or not is_instance_valid(node_var) or not (node_var is Node):
		return true
	var cur: Node = node_var as Node
	while cur != null:
		if cur.is_queued_for_deletion():
			return true
		cur = cur.get_parent()
	return false


func _is_activity_world_torn_down() -> bool:
	if _is_node_dead_or_dying(self):
		return true
	if typeof(_activity_container) == TYPE_OBJECT and _is_node_dead_or_dying(_activity_container):
		return true
	if typeof(_activity_spawn_parent) == TYPE_OBJECT and _is_node_dead_or_dying(_activity_spawn_parent):
		return true
	return false


func _resolve_spawn_parent() -> Node:
	if not _is_node_dead_or_dying(_world_root_override) and _world_root_override is Node3D:
		return _world_root_override as Node3D
	return self


static func _dispose_container(container_var: Variant) -> void:
	if typeof(container_var) != TYPE_OBJECT or not is_instance_valid(container_var) or not (container_var is Node):
		return
	var container: Node = container_var as Node
	if container.is_queued_for_deletion():
		return
	if not container.is_inside_tree() and container.get_child_count() == 0:
		var parent_node: Node = container.get_parent()
		if is_instance_valid(parent_node):
			parent_node.remove_child(container)
		container.free()
	else:
		_safe_free_node(container)


static func _reparent_child_safe(child: Node, target_container: Node3D) -> void:
	if _is_node_dead_or_dying(child) or _is_node_dead_or_dying(target_container):
		return
	if child.get_parent() == target_container:
		return
	if is_instance_valid(child.get_parent()):
		child.reparent(target_container, false)
	else:
		target_container.add_child(child)


func _ensure_container_on_parent(parent_node: Node, current: Variant, container_name: String) -> Node3D:
	if not _is_node_dead_or_dying(current) and current is Node3D:
		var cur_3d: Node3D = current as Node3D
		if cur_3d.get_parent() == parent_node:
			return cur_3d
	var existing: Node = parent_node.get_node_or_null(container_name)
	if not _is_node_dead_or_dying(existing) and existing is Node3D:
		return existing as Node3D
	var container := Node3D.new()
	container.name = container_name
	parent_node.add_child(container)
	return container


func _reparent_activity_nodes_to(new_container: Node3D) -> void:
	var director: Node = _campus_director()
	var can_reg: bool = is_instance_valid(director) and director.has_method(&"register_active_enemy")
	for raw_node: Variant in _activity_nodes:
		if not _is_node_dead_or_dying(raw_node) and raw_node is Node:
			var node: Node = raw_node as Node
			_reparent_child_safe(node, new_container)
			if can_reg and node is Node3D and node.is_in_group(&"enemies"):
				director.call(&"register_active_enemy", node)


func _migrate_provost_container_to(target_parent: Node, create_if_empty: bool) -> Node3D:
	_prune_provost_allies()
	var live_loco: Node3D = null
	if not _is_node_dead_or_dying(_provost_locomotive_node) and _provost_locomotive_node is Node3D:
		live_loco = _provost_locomotive_node as Node3D
	elif typeof(_provost_locomotive_node) == TYPE_OBJECT:
		_provost_locomotive_node = null

	var has_live_entities: bool = not _provost_ally_nodes.is_empty() or live_loco != null
	var old_c: Node3D = null
	if not _is_node_dead_or_dying(_provost_container) and _provost_container is Node3D:
		old_c = _provost_container as Node3D
	else:
		_provost_container = null

	if old_c != null and old_c.get_parent() == target_parent:
		for raw_ally: Variant in _provost_ally_nodes:
			if not _is_node_dead_or_dying(raw_ally) and raw_ally is Node:
				_reparent_child_safe(raw_ally as Node, old_c)
		if live_loco != null:
			_reparent_child_safe(live_loco, old_c)
		return old_c

	if not has_live_entities and not create_if_empty:
		if old_c != null:
			_dispose_container(old_c)
		_provost_container = null
		return null

	var new_c: Node3D = _ensure_container_on_parent(target_parent, null, "ProvostEntities")
	for raw_ally: Variant in _provost_ally_nodes:
		if not _is_node_dead_or_dying(raw_ally) and raw_ally is Node:
			_reparent_child_safe(raw_ally as Node, new_c)
	if live_loco != null:
		_reparent_child_safe(live_loco, new_c)
	_provost_container = new_c
	if old_c != null and old_c != new_c:
		_dispose_container(old_c)
	return new_c


func _migrate_fx_container_to(target_parent: Node) -> void:
	var old_fx: Node3D = null
	if not _is_node_dead_or_dying(_fx_container) and _fx_container is Node3D:
		old_fx = _fx_container as Node3D
	else:
		_fx_container = null
	if old_fx != null and old_fx.get_parent() != target_parent:
		_cleanup_fx_nodes()
		_dispose_container(old_fx)
		_fx_container = null


func _migrate_activity_container_on_world_switch(next_override: Node3D, target_parent: Node) -> void:
	if active_activity_id != &"" and _is_activity_world_torn_down():
		_clear_active_state("world_teardown")

	var old_act: Node3D = null
	if not _is_node_dead_or_dying(_activity_container) and _activity_container is Node3D:
		old_act = _activity_container as Node3D
	else:
		_activity_container = null

	if active_activity_id == &"":
		if old_act != null and old_act.get_parent() != target_parent:
			_dispose_container(old_act)
			_activity_container = null
		return

	# Migrate live active activity entities when switching to a live Node3D override (LiveWorldA -> LiveWorldB).
	# If world_root_override is cleared to null while an activity is running on LiveWorldA, keep it bound there
	# so freeing LiveWorldA still fires "world_teardown" cleanly.
	if next_override != null:
		if old_act == null or old_act.get_parent() != next_override:
			var new_act: Node3D = _ensure_container_on_parent(next_override, null, "ActivityEntities")
			_reparent_activity_nodes_to(new_act)
			_activity_container = new_act
			_activity_spawn_parent = next_override
			if old_act != null and old_act != new_act:
				_dispose_container(old_act)


func _set_world_root_override(value: Variant) -> void:
	var prev_valid: bool = not _is_node_dead_or_dying(_world_root_override) and _world_root_override is Node3D
	var prev_node: Node3D = (_world_root_override as Node3D) if prev_valid else null
	var next_valid: bool = not _is_node_dead_or_dying(value) and value is Node3D
	var next_node: Node3D = (value as Node3D) if next_valid else null

	_world_root_override = next_node if next_valid else null

	if prev_node == next_node:
		return

	var target_parent: Node = _resolve_spawn_parent()
	_migrate_provost_container_to(target_parent, false)
	_migrate_fx_container_to(target_parent)
	_migrate_activity_container_on_world_switch(next_node, target_parent)


func _get_activity_container() -> Node3D:
	var target_parent: Node = _resolve_spawn_parent()
	if active_activity_id != &"" and not _is_node_dead_or_dying(_activity_spawn_parent) and _activity_spawn_parent is Node:
		target_parent = _activity_spawn_parent as Node
	var old_c: Node3D = null
	if not _is_node_dead_or_dying(_activity_container) and _activity_container is Node3D:
		old_c = _activity_container as Node3D
	if old_c != null and old_c.get_parent() != target_parent:
		if active_activity_id == &"":
			_dispose_container(old_c)
			_activity_container = null
		else:
			var new_c: Node3D = _ensure_container_on_parent(target_parent, null, "ActivityEntities")
			_reparent_activity_nodes_to(new_c)
			_activity_container = new_c
			_activity_spawn_parent = target_parent
			if old_c != new_c:
				_dispose_container(old_c)
			return new_c
	var c: Node3D = _ensure_container_on_parent(target_parent, _activity_container, "ActivityEntities")
	_activity_container = c
	return c


func _get_provost_container() -> Node3D:
	var target_parent: Node = _resolve_spawn_parent()
	return _migrate_provost_container_to(target_parent, true)


func _get_fx_container() -> Node3D:
	var target_parent: Node = _resolve_spawn_parent()
	_migrate_fx_container_to(target_parent)
	var c: Node3D = _ensure_container_on_parent(target_parent, _fx_container, "TransientFX")
	_fx_container = c
	return c


static func _neutralize_freed_subtree(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is Node3D:
		(node as Node3D).visible = false
	node.set_process(false)
	node.set_physics_process(false)
	for grp: StringName in _FREED_STRIP_GROUPS:
		if node.is_in_group(grp):
			node.remove_from_group(grp)
	if node is AnvilCryoCrate:
		(node as AnvilCryoCrate).is_cracked = true
	elif node is SmashBarricadeBody:
		(node as SmashBarricadeBody).is_destroyed = true
	elif not node.has_method(&"is_destroyed") and "is_destroyed" in node:
		node.set("is_destroyed", true)
	if node is CollisionObject3D:
		var co: CollisionObject3D = node as CollisionObject3D
		co.collision_layer = 0
		co.collision_mask = 0
	if node is Area3D:
		var area: Area3D = node as Area3D
		area.set_deferred(&"monitoring", false)
		area.set_deferred(&"monitorable", false)
	for child: Node in node.get_children():
		_neutralize_freed_subtree(child)


static func _safe_free_node(node_var: Variant) -> void:
	if typeof(node_var) != TYPE_OBJECT or not is_instance_valid(node_var) or not (node_var is Node):
		return
	var node: Node = node_var as Node
	if not node.get_meta(&"_fra_freed", false):
		node.set_meta(&"_fra_freed", true)
		_neutralize_freed_subtree(node)
	if node.is_queued_for_deletion():
		return
	if node.is_inside_tree():
		node.name = "_Freed_%d" % node.get_instance_id()
		node.queue_free()
	else:
		var parent_node: Node = node.get_parent()
		if is_instance_valid(parent_node):
			parent_node.remove_child(node)
		node.free()


func _cleanup_activity_nodes() -> void:
	var director: Node = _campus_director()
	var valid_dir: bool = is_instance_valid(director) and director.has_method(&"unregister_active_enemy")
	for raw_node: Variant in _activity_nodes:
		if is_instance_valid(raw_node) and raw_node is Node:
			var node: Node = raw_node as Node
			if valid_dir and node is Node3D:
				director.call(&"unregister_active_enemy", node)
			_safe_free_node(node)
	_activity_nodes.clear()
	_barricade_nodes.clear()
	_checkpoint_marker = null
	_active_bounty_enemy = null
	_active_bounty_enemy_type = &""
	_active_crate_node = null
	_activity_spawn_parent = null
	if typeof(_activity_container) == TYPE_OBJECT and _is_node_dead_or_dying(_activity_container):
		_activity_container = null


func _cleanup_provost_nodes() -> void:
	var director: Node = _campus_director()
	var valid_dir: bool = is_instance_valid(director) and director.has_method(&"unregister_active_enemy")
	for raw_ally: Variant in _provost_ally_nodes:
		if is_instance_valid(raw_ally) and raw_ally is Node3D:
			var ally: Node3D = raw_ally as Node3D
			if valid_dir:
				director.call(&"unregister_active_enemy", ally)
			_safe_free_node(ally)
	_provost_ally_nodes.clear()
	if is_instance_valid(_provost_locomotive_node):
		_safe_free_node(_provost_locomotive_node)
	_provost_locomotive_node = null


func _cleanup_fx_nodes() -> void:
	for entry: Dictionary in _fx_entries:
		var raw_node: Variant = entry.get("node", null)
		if is_instance_valid(raw_node) and raw_node is Node:
			_safe_free_node(raw_node)
	_fx_entries.clear()


func _clear_containers() -> void:
	var raw_containers: Array = [_activity_container, _provost_container, _fx_container]
	for raw_c: Variant in raw_containers:
		if is_instance_valid(raw_c) and raw_c is Node3D:
			var container: Node3D = raw_c as Node3D
			if not container.is_queued_for_deletion() and container.get_parent() != self:
				_dispose_container(container)
	_activity_container = null
	_provost_container = null
	_fx_container = null


# ==============================================================================
# Canonical Activity Catalog Builders (All 4 Repeatable Sable 99.9 FM Ops)
# ==============================================================================

func _build_grand_prix_circuits() -> Array[Dictionary]:
	# Variant 0: Perimeter Loop (State St Z=+285, University St X=-185, Stadium Ave Z=-340, Grant St X=+265 -> 2.15 km)
	var perimeter_checkpoints: Array[Vector3] = [
		Vector3(40.0, 0.5, 285.0),
		Vector3(-185.0, 0.5, 285.0),
		Vector3(-185.0, 0.5, -30.0),
		Vector3(-185.0, 0.5, -340.0),
		Vector3(40.0, 0.5, -340.0),
		Vector3(265.0, 0.5, -340.0),
		Vector3(265.0, 0.5, -30.0),
		Vector3(265.0, 0.5, 285.0),
	]
	# Variant 1: Mall Slalom (Centennial Mall X=+65 -> Engineering Mall around Fountain)
	var slalom_gates: Array[Vector3] = [
		Vector3(65.0, 0.5, 145.0),
		Vector3(58.0, 0.5, 85.0),
		Vector3(70.0, 0.5, 35.0),
		Vector3(60.0, 0.5, -35.0),
		Vector3(68.0, 0.5, -100.0),
		Vector3(5.0, 0.5, -155.0),
		Vector3(65.0, 0.5, -205.0),
		Vector3(35.0, 0.5, -235.0),
	]
	# Variant 2: Locomotive Smash Run (18 PAL roadblocks along State St Z=+285 in 60.0s)
	var smash_waypoints: Array[Vector3] = []
	for i: int in range(SMASH_RUN_TARGET_BARRICADES):
		var x_pos: float = -220.0 + float(i) * 30.0
		var z_off: float = -3.2 if (i % 2 == 0) else 3.2
		smash_waypoints.append(Vector3(x_pos, 0.5, 285.0 + z_off))

	return [
		{
			"activity_id": SchemasScript.SIDE_GRAND_PRIX,
			"variant_index": 0,
			"variant_id": &"gp_perimeter_loop",
			"name": "The Perimeter Loop (2.1 km)",
			"title": "Boilermaker Grand Prix — The Perimeter Loop",
			"mode": &"checkpoint_race",
			"description": "High-speed 2.1 km lap along State St, University St, Stadium Ave, and Grant St. Gold under 68s.",
			"recommended_vehicle": SchemasScript.VEH_PUPD_INTERCEPTOR,
			"distance_km": 2.15,
			"target_count": perimeter_checkpoints.size(),
			"time_limit_sec": 120.0,
			"gold_sec": GRAND_PRIX_GOLD_SEC,
			"silver_sec": GRAND_PRIX_SILVER_SEC,
			"bronze_sec": GRAND_PRIX_BRONZE_SEC,
			"grit_gold": 600,
			"grit_silver": 400,
			"grit_bronze": 250,
			"grit_base": 200,
			"waypoints": perimeter_checkpoints,
			"start_pos": Vector3(265.0, 0.5, 285.0),
		},
		{
			"activity_id": SchemasScript.SIDE_GRAND_PRIX,
			"variant_index": 1,
			"variant_id": &"gp_mall_slalom",
			"name": "Mall Slalom",
			"title": "Boilermaker Grand Prix — Mall Slalom",
			"mode": &"checkpoint_race",
			"description": "Agility Spin Boost-Scooter weave through Centennial, Memorial, and Engineering Malls.",
			"recommended_vehicle": SchemasScript.VEH_SPIN_SCOOTER,
			"distance_km": 0.65,
			"target_count": slalom_gates.size(),
			"time_limit_sec": 95.0,
			"gold_sec": 52.0,
			"silver_sec": 68.0,
			"bronze_sec": 85.0,
			"grit_gold": 500,
			"grit_silver": 350,
			"grit_bronze": 200,
			"grit_base": 175,
			"waypoints": slalom_gates,
			"start_pos": Vector3(65.0, 0.5, 165.0),
		},
		{
			"activity_id": SchemasScript.SIDE_GRAND_PRIX,
			"variant_index": 2,
			"variant_id": &"gp_locomotive_smash",
			"name": "Locomotive Smash Run",
			"title": "Boilermaker Grand Prix — Locomotive Smash Run",
			"mode": &"smash_run",
			"description": "Plow through 18 PAL roadblock barricades along State Street in 60s aboard the Boilermaker Special.",
			"recommended_vehicle": SchemasScript.VEH_BOILERMAKER_SPECIAL,
			"distance_km": 0.55,
			"target_count": SMASH_RUN_TARGET_BARRICADES,
			"time_limit_sec": SMASH_RUN_TIME_LIMIT_SEC,
			"gold_sec": 42.0,
			"silver_sec": 52.0,
			"bronze_sec": SMASH_RUN_TIME_LIMIT_SEC,
			"grit_gold": 700,
			"grit_silver": 500,
			"grit_bronze": 450,
			"grit_base": 450,
			"waypoints": smash_waypoints,
			"start_pos": Vector3(-245.0, 0.5, 285.0),
		},
	]


func _build_rootkit_courses() -> Array[Dictionary]:
	# 4 disjoint 4-node circuits partitioning all 16 canonical Schemas.CALLBOX_POSITIONS.
	var callboxes: Array[Vector3] = SchemasScript.CALLBOX_POSITIONS
	var course_defs: Array[Dictionary] = [
		{
			"variant_index": 0,
			"variant_id": &"relay_engineering_walc",
			"name": "Engineering & WALC Rootkit Relay",
			"title": "Blue-Light Rootkit Relay — Engineering & WALC",
			"indices": [0, 7, 2, 8],
		},
		{
			"variant_index": 1,
			"variant_id": &"relay_central_malls",
			"name": "Hovde & Memorial Mall Rootkit Relay",
			"title": "Blue-Light Rootkit Relay — Hovde & Memorial Mall",
			"indices": [6, 1, 9, 10],
		},
		{
			"variant_index": 2,
			"variant_id": &"relay_west_stadium",
			"name": "Lawson & Stadium Perimeter Rootkit Relay",
			"title": "Blue-Light Rootkit Relay — Lawson & Stadium",
			"indices": [3, 11, 5, 15],
		},
		{
			"variant_index": 3,
			"variant_id": &"relay_state_corridor",
			"name": "State Street & Union Spire Rootkit Relay",
			"title": "Blue-Light Rootkit Relay — State Street & Union",
			"indices": [12, 13, 4, 14],
		},
	]

	var out: Array[Dictionary] = []
	for def: Dictionary in course_defs:
		var idxs: Array = def["indices"]
		var nodes: Array[Vector3] = []
		for raw_idx: Variant in idxs:
			var idx: int = int(raw_idx)
			if idx >= 0 and idx < callboxes.size():
				nodes.append(callboxes[idx])
		out.append({
			"activity_id": SchemasScript.SIDE_ROOTKIT_RELAY,
			"variant_index": int(def["variant_index"]),
			"variant_id": def["variant_id"],
			"name": str(def["name"]),
			"title": str(def["title"]),
			"mode": &"rootkit_relay",
			"description": "Chain-hack 4 linked Blue-Light Callboxes before PAL-9000 rotates its 30s Duo seed.",
			"callbox_indices": idxs.duplicate(),
			"nodes": nodes,
			"waypoints": nodes.duplicate(),
			"target_count": nodes.size(),
			"time_limit_sec": DUO_SEED_ROTATION_SEC,
			"rotation_sec": DUO_SEED_ROTATION_SEC,
			"duo_seed_rotation_sec": DUO_SEED_ROTATION_SEC,
			"gold_sec": 50.0,
			"silver_sec": 75.0,
			"bronze_sec": 115.0,
			"grit_gold": 550,
			"grit_silver": 400,
			"grit_bronze": 275,
			"grit_base": 275,
			"ram_bonus": 1.0,
			"start_pos": nodes[0] if not nodes.is_empty() else Vector3.ZERO,
		})
	return out


func _build_swarm_bounties() -> Array[Dictionary]:
	return [
		{
			"activity_id": SchemasScript.SIDE_SWARM_BOUNTY,
			"variant_index": 0,
			"variant_id": &"bounty_unit_2k2",
			"codename": "UNIT-2K2",
			"name": "UNIT-2K2 (\"The Curve-Bender\")",
			"title": "Swarm Bounty — UNIT-2K2 \"The Curve-Bender\"",
			"mode": &"swarm_bounty",
			"description": "The Curve-Bender Sniper Drone patrolling BHEE and Engineering Mall.",
			"enemy_type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"scene_path": String(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_VALKYRIE_DRONE, "")),
			"spawn_pos": Vector3(145.0, 12.0, -155.0),
			"waypoints": [Vector3(145.0, 12.0, -155.0)],
			"target_count": 1,
			"time_limit_sec": 180.0,
			"elite_max_hp": 360.0,
			"elite_max_shield": 120.0,
			"elite_move_speed": 11.5,
			"elite_bounty_credits": 350,
			"gold_sec": 45.0,
			"silver_sec": 75.0,
			"bronze_sec": 180.0,
			"grit_gold": 700,
			"grit_silver": 600,
			"grit_bronze": 550,
			"grit_base": 550,
		},
		{
			"activity_id": SchemasScript.SIDE_SWARM_BOUNTY,
			"variant_index": 1,
			"variant_id": &"bounty_chef_bot_9",
			"codename": "CHEF-BOT-9",
			"name": "CHEF-BOT-9 (Thermobaric Dining Hauler)",
			"title": "Swarm Bounty — CHEF-BOT-9",
			"mode": &"swarm_bounty",
			"description": "Thermobaric Hot-Box Mortar elite terrorizing the Third Street dining court strip.",
			"enemy_type": SchemasScript.ENEMY_HOTBOX_MORTAR,
			"scene_path": String(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_HOTBOX_MORTAR, "")),
			"spawn_pos": Vector3(-250.0, 0.2, -25.0),
			"waypoints": [Vector3(-250.0, 0.2, -25.0)],
			"target_count": 1,
			"time_limit_sec": 180.0,
			"elite_max_hp": 680.0,
			"elite_max_shield": 200.0,
			"elite_move_speed": 6.2,
			"elite_bounty_credits": 450,
			"gold_sec": 60.0,
			"silver_sec": 90.0,
			"bronze_sec": 180.0,
			"grit_gold": 850,
			"grit_silver": 725,
			"grit_bronze": 650,
			"grit_base": 650,
		},
		{
			"activity_id": SchemasScript.SIDE_SWARM_BOUNTY,
			"variant_index": 2,
			"variant_id": &"bounty_dean_walker",
			"codename": "DEAN-WALKER",
			"name": "DEAN-WALKER (Armored Hovde Apex)",
			"title": "Swarm Bounty — DEAN-WALKER",
			"mode": &"swarm_bounty",
			"description": "Armored Boiler-Hound apex quadruped guarding the Hovde Hall south steps.",
			"enemy_type": SchemasScript.ENEMY_BOILER_HOUND,
			"scene_path": String(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_BOILER_HOUND, "")),
			"spawn_pos": Vector3(-25.0, 0.2, -105.0),
			"waypoints": [Vector3(-25.0, 0.2, -105.0)],
			"target_count": 1,
			"time_limit_sec": 180.0,
			"elite_max_hp": 640.0,
			"elite_max_shield": 220.0,
			"elite_move_speed": 13.5,
			"elite_bounty_credits": 550,
			"gold_sec": 65.0,
			"silver_sec": 100.0,
			"bronze_sec": 180.0,
			"grit_gold": 1050,
			"grit_silver": 900,
			"grit_bronze": 800,
			"grit_base": 800,
		},
	]


func _build_cryo_drop_variants() -> Array[Dictionary]:
	var plazas: Array[Dictionary] = [
		{"id": &"cryo_drop_plaza_0", "name": "Engineering Mall Cryo-Drop", "pos": Vector3(35.0, 0.0, -125.0)},
		{"id": &"cryo_drop_plaza_1", "name": "Memorial Mall Cryo-Drop", "pos": Vector3(-15.0, 0.0, 110.0)},
		{"id": &"cryo_drop_plaza_2", "name": "PMU & Stewart Plaza Cryo-Drop", "pos": Vector3(150.0, 0.0, 210.0)},
		{"id": &"cryo_drop_plaza_3", "name": "Lawson CS Courtyard Cryo-Drop", "pos": Vector3(-215.0, 0.0, -45.0)},
		{"id": &"cryo_drop_plaza_4", "name": "Bell Tower South Plaza Cryo-Drop", "pos": Vector3(0.0, 0.0, 42.0)},
	]
	var out: Array[Dictionary] = []
	for idx: int in range(plazas.size()):
		var p: Dictionary = plazas[idx]
		var pos: Vector3 = p["pos"] as Vector3
		out.append({
			"activity_id": SchemasScript.SIDE_CRYO_DROP,
			"variant_index": idx,
			"variant_id": p["id"],
			"name": str(p["name"]),
			"title": "RCAC Cryo-Drop — %s" % str(p["name"]),
			"mode": &"cryo_drop",
			"description": "Crack the shielded Anvil Hardware Crate and hold off a 3-star patrol wave for 30s.",
			"spawn_pos": pos,
			"waypoints": [pos],
			"target_count": 2,
			"time_limit_sec": CRYO_DROP_HOLDOUT_SEC,
			"holdout_sec": CRYO_DROP_HOLDOUT_SEC,
			"interval_sec": CRYO_DROP_INTERVAL_SEC,
			"gold_sec": 45.0,
			"silver_sec": 75.0,
			"bronze_sec": 120.0,
			"grit_gold": 950,
			"grit_silver": 850,
			"grit_bronze": 750,
			"grit_base": 750,
			"ram_bonus": 2.0,
		})
	return out


func _build_catalog() -> Array[Dictionary]:
	var gp_circuits: Array[Dictionary] = _build_grand_prix_circuits()
	var rk_courses: Array[Dictionary] = _build_rootkit_courses()
	var bounties: Array[Dictionary] = _build_swarm_bounties()
	var cryo_drops: Array[Dictionary] = _build_cryo_drop_variants()

	return [
		{
			"id": SchemasScript.SIDE_GRAND_PRIX,
			"title": "Boilermaker Grand Prix Time Trials",
			"dispatcher": "Sable (99.9 FM)",
			"station": RADIO_STATION_SABLE,
			"corona_color": CORONA_COLOR_CYAN,
			"repeatable": true,
			"max_ram_cap": MAX_CYBER_RAM_CAP,
			"gold_sec": GRAND_PRIX_GOLD_SEC,
			"silver_sec": GRAND_PRIX_SILVER_SEC,
			"bronze_sec": GRAND_PRIX_BRONZE_SEC,
			"target_barricades": SMASH_RUN_TARGET_BARRICADES,
			"smash_time_limit_sec": SMASH_RUN_TIME_LIMIT_SEC,
			"variants": gp_circuits,
			"circuits": gp_circuits,
		},
		{
			"id": SchemasScript.SIDE_ROOTKIT_RELAY,
			"title": "Blue-Light Rootkit Relays",
			"dispatcher": "Sable (99.9 FM)",
			"station": RADIO_STATION_SABLE,
			"corona_color": CORONA_COLOR_CYAN,
			"repeatable": true,
			"max_ram_cap": MAX_CYBER_RAM_CAP,
			"rotation_sec": DUO_SEED_ROTATION_SEC,
			"duo_seed_rotation_sec": DUO_SEED_ROTATION_SEC,
			"variants": rk_courses,
			"courses": rk_courses,
		},
		{
			"id": SchemasScript.SIDE_SWARM_BOUNTY,
			"title": "Swarm Bounty Hunts",
			"dispatcher": "Sable (99.9 FM)",
			"station": RADIO_STATION_SABLE,
			"corona_color": CORONA_COLOR_CYAN,
			"repeatable": true,
			"max_ram_cap": MAX_CYBER_RAM_CAP,
			"variants": bounties,
			"bounties": bounties,
		},
		{
			"id": SchemasScript.SIDE_CRYO_DROP,
			"title": "RCAC Cryo-Drop Interceptions",
			"dispatcher": "Sable (99.9 FM)",
			"station": RADIO_STATION_SABLE,
			"corona_color": CORONA_COLOR_CYAN,
			"repeatable": true,
			"max_ram_cap": MAX_CYBER_RAM_CAP,
			"holdout_sec": CRYO_DROP_HOLDOUT_SEC,
			"interval_sec": CRYO_DROP_INTERVAL_SEC,
			"variants": cryo_drops,
			"plazas": cryo_drops,
		},
	]


# ==============================================================================
# Catalog & State Query API
# ==============================================================================

func get_activity_catalog() -> Array[Dictionary]:
	var catalog: Array[Dictionary] = _build_catalog()
	var out: Array[Dictionary] = []
	for entry: Dictionary in catalog:
		out.append(entry.duplicate(true))
	return out


func get_all_activities() -> Array[Dictionary]:
	return get_activity_catalog()


func get_activity_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SIDE_ACTIVITY_IDS)
	return out


func get_activity(activity_id: StringName) -> Dictionary:
	for entry: Dictionary in _build_catalog():
		if entry.get("id", &"") == activity_id:
			return entry.duplicate(true)
	return {}


func get_activity_spec(activity_id: StringName) -> Dictionary:
	return get_activity(activity_id)


func get_variant_spec(activity_id: StringName, variant_index: int = 0) -> Dictionary:
	var spec: Dictionary = get_activity(activity_id)
	if spec.is_empty():
		return {}
	var variants: Array = spec.get("variants", [])
	if variant_index < 0 or variant_index >= variants.size():
		return {}
	var v: Variant = variants[variant_index]
	return (v as Dictionary).duplicate(true) if v is Dictionary else {}


func get_grand_prix_circuits() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in _build_grand_prix_circuits():
		out.append(c.duplicate(true))
	return out


func get_rootkit_courses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c: Dictionary in _build_rootkit_courses():
		out.append(c.duplicate(true))
	return out


func get_swarm_bounties() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in _build_swarm_bounties():
		out.append(b.duplicate(true))
	return out


func get_active_activity_id() -> StringName:
	return active_activity_id


func get_active_variant_index() -> int:
	return active_variant_index


func is_activity_active() -> bool:
	return active_activity_id != &""


func get_time_remaining() -> float:
	return time_remaining


func get_elapsed_time() -> float:
	return elapsed_time_sec


func has_active_waypoint_target() -> bool:
	return has_active_waypoint


func get_current_waypoint() -> Vector3:
	return active_waypoint


func get_active_waypoints() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for wp: Vector3 in _active_waypoints:
		out.append(wp)
	return out


func get_active_relay_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for pos: Vector3 in _active_relay_positions:
		out.append(pos)
	return out


func get_relay_progress() -> int:
	return relay_progress


func get_progress() -> int:
	return _progress


func get_target_count() -> int:
	return _target_count


func get_cryo_drop_interval_sec() -> float:
	return cryo_drop_interval_sec


func get_cryo_drop_countdown() -> float:
	return _cryo_drop_countdown_sec


func get_active_cryo_drop_count() -> int:
	return active_cryo_drop_count


func set_cryo_drop_interval(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	cryo_drop_interval_sec = clampf(seconds, 5.0, 3600.0)
	if not is_finite(_cryo_drop_countdown_sec) or _cryo_drop_countdown_sec > cryo_drop_interval_sec:
		_cryo_drop_countdown_sec = cryo_drop_interval_sec


func get_active_bounty_enemy() -> Node3D:
	if not _is_node_dead_or_dying(_active_bounty_enemy) and _active_bounty_enemy is Node3D:
		return _active_bounty_enemy as Node3D
	return null


func get_spawned_activity_nodes() -> Array[Node]:
	var out: Array[Node] = []
	for raw_node: Variant in _activity_nodes:
		if not _is_node_dead_or_dying(raw_node) and raw_node is Node:
			out.append(raw_node as Node)
	return out


func get_provost_spawned_nodes() -> Array[Node]:
	var out: Array[Node] = []
	for raw_ally: Variant in _provost_ally_nodes:
		if not _is_node_dead_or_dying(raw_ally) and raw_ally is Node3D:
			out.append(raw_ally as Node3D)
	if not _is_node_dead_or_dying(_provost_locomotive_node) and _provost_locomotive_node is Node3D:
		out.append(_provost_locomotive_node as Node3D)
	return out


func get_active_activity_state() -> Dictionary:
	return {
		"active": active_activity_id != &"",
		"activity_id": active_activity_id,
		"variant_index": active_variant_index,
		"phase": _phase,
		"progress": _progress,
		"target_count": _target_count,
		"relay_progress": relay_progress,
		"elapsed_time_sec": elapsed_time_sec,
		"time_remaining": time_remaining,
		"has_active_waypoint": has_active_waypoint,
		"active_waypoint": active_waypoint,
		"active_timer_count": active_timer_count,
		"active_cryo_drop_count": active_cryo_drop_count,
	}


func _sanitize_variant_record_copy(src: Dictionary) -> Dictionary:
	var out: Dictionary = src.duplicate(true)
	if out.has("completions"):
		out["completions"] = maxi(0, _safe_record_int(out["completions"], 0))
	if out.has("best_time_sec"):
		var bt: float = _safe_record_float(out["best_time_sec"], -1.0)
		out["best_time_sec"] = bt if bt > 0.0 else -1.0
	if out.has("best_medal"):
		out["best_medal"] = _sanitize_medal_str(out["best_medal"])
	if out.has("variant_id"):
		out["variant_id"] = SchemasScript.safe_str(out["variant_id"], "")
	return out


func get_activity_record(activity_id: StringName, variant_index: int = -1) -> Dictionary:
	var gs: Node = _game_state()
	if gs == null or not ("side_activity_records" in gs):
		return {}
	var records: Variant = gs.get("side_activity_records")
	if not (records is Dictionary):
		return {}
	var key: String = String(activity_id)
	if not (records as Dictionary).has(key):
		return {}
	var entry_var: Variant = (records as Dictionary)[key]
	if not (entry_var is Dictionary):
		return {}
	var entry: Dictionary = entry_var as Dictionary
	if entry.is_empty():
		return {}
	if variant_index >= 0:
		var variants_map: Variant = entry.get("variants", {})
		var v_key: String = str(variant_index)
		if variants_map is Dictionary and (variants_map as Dictionary).has(v_key):
			var v_rec: Variant = (variants_map as Dictionary)[v_key]
			return _sanitize_variant_record_copy(v_rec as Dictionary) if v_rec is Dictionary else {}
		return {}
	var out: Dictionary = entry.duplicate(true)
	if out.has("completions"):
		out["completions"] = maxi(0, _safe_record_int(out["completions"], 0))
	if out.has("total_grit_earned"):
		out["total_grit_earned"] = maxi(0, _safe_record_int(out["total_grit_earned"], 0))
	if out.has("best_time_sec"):
		var bt: float = _safe_record_float(out["best_time_sec"], -1.0)
		out["best_time_sec"] = bt if bt > 0.0 else -1.0
	if out.has("best_medal"):
		out["best_medal"] = _sanitize_medal_str(out["best_medal"])
	if out.has("ram_claimed_variants"):
		out["ram_claimed_variants"] = _normalize_ram_claimed_variants(
			out["ram_claimed_variants"],
			_get_max_variant_index(activity_id)
		)
	if out.has("variants"):
		var clean_variants: Dictionary = {}
		if out["variants"] is Dictionary:
			var vm: Dictionary = out["variants"] as Dictionary
			for vk: Variant in vm.keys():
				if vm[vk] is Dictionary:
					clean_variants[str(vk)] = _sanitize_variant_record_copy(vm[vk] as Dictionary)
		out["variants"] = clean_variants
	return out


func get_provost_powers() -> Array[Dictionary]:
	return [
		{
			"id": PROVOST_POWER_SUMMON_STALKERS,
			"name": "Summon Gold Star-Stalkers",
			"description": "Deploy 2 allied Gold-Plated MK-IV Star-Stalker bodyguards (IFF-locked, zero Heat).",
			"icon_tag": "gold_stalkers",
			"unlocked": is_provost_wheel_unlocked(),
		},
		{
			"id": PROVOST_POWER_CALL_LOCOMOTIVE,
			"name": "Call Locomotive VII",
			"description": "Summon the armored Boilermaker Special directly to your street with a 140 dB horn salute.",
			"icon_tag": "locomotive_vii",
			"unlocked": is_provost_wheel_unlocked(),
		},
		{
			"id": PROVOST_POWER_CRYO_ERUPTION,
			"name": "Trigger Cryo-Eruption",
			"description": "Vent -196C LN2 remotely (36m radius), inflicting BRITTLE_FROZEN (3.0x shatter) on hostiles.",
			"icon_tag": "cryo_eruption",
			"unlocked": is_provost_wheel_unlocked(),
		},
	]


func get_last_provost_result() -> Dictionary:
	return _last_provost_result.duplicate(true)


# ==============================================================================
# Grand Prix Evaluators (Exact Boundary Semantics)
# ==============================================================================

func evaluate_perimeter_loop_medal(elapsed_sec: float) -> String:
	if not is_finite(elapsed_sec) or elapsed_sec <= 0.0:
		return "none"
	if elapsed_sec < GRAND_PRIX_GOLD_SEC:
		return "gold"
	if elapsed_sec < GRAND_PRIX_SILVER_SEC:
		return "silver"
	if elapsed_sec < GRAND_PRIX_BRONZE_SEC:
		return "bronze"
	return "none"


func evaluate_locomotive_smash(barricades_smashed: int, elapsed_sec: float) -> Dictionary:
	var valid_time: bool = is_finite(elapsed_sec) and elapsed_sec >= 0.0 and elapsed_sec <= SMASH_RUN_TIME_LIMIT_SEC
	var passed: bool = valid_time and barricades_smashed >= SMASH_RUN_TARGET_BARRICADES
	var medal: String = "none"
	var reward: int = 0
	if passed:
		if elapsed_sec < 42.0:
			medal = "gold"
			reward = 700
		elif elapsed_sec < 52.0:
			medal = "silver"
			reward = 500
		else:
			medal = "bronze"
			reward = 450
	return {
		"completed": passed,
		"success": passed,
		"passed": passed,
		"reward_grit": reward,
		"grit_reward": reward,
		"grit_tokens": reward,
		"medal": medal,
		"barricades_smashed": maxi(0, barricades_smashed),
		"target_barricades": SMASH_RUN_TARGET_BARRICADES,
		"elapsed_sec": elapsed_sec if is_finite(elapsed_sec) else -1.0,
		"time_limit_sec": SMASH_RUN_TIME_LIMIT_SEC,
	}


# ==============================================================================
# Activity Lifecycle & Progression API
# ==============================================================================

func start_side_activity(activity_id: StringName, variant_index: int = 0) -> bool:
	return start_activity(activity_id, variant_index)


func start_activity(activity_id: StringName, variant_index: int = 0) -> bool:
	_connect_event_bus()

	# Reject invalid canonical ID
	if not SchemasScript.ALL_SIDE_ACTIVITY_IDS.has(activity_id):
		return false

	# Auto-clear any prior activity whose host world was torn down before concurrent-start check
	if active_activity_id != &"" and _is_activity_world_torn_down():
		_clear_active_state("world_teardown")

	# Concurrent start guard: reject while another side activity is active
	if active_activity_id != &"":
		return false

	# Reject out-of-range variant_index
	var spec: Dictionary = get_activity(activity_id)
	var variants: Array = spec.get("variants", [])
	if variant_index < 0 or variant_index >= variants.size():
		return false
	var variant: Dictionary = (variants[variant_index] as Dictionary).duplicate(true)

	# Initialize runtime state
	_activity_run_token += 1
	active_activity_id = activity_id
	active_variant_index = variant_index
	elapsed_time_sec = 0.0
	time_remaining = _safe_positive_duration(float(variant.get("time_limit_sec", 60.0)), 60.0)
	active_timer_count = 1
	_progress = 0
	_target_count = maxi(1, int(variant.get("target_count", 1)))
	relay_progress = 0
	_hacked_relay_indices.clear()
	_active_waypoints.clear()
	_active_relay_positions.clear()
	_cryo_holdout_active = false
	_cryo_patrol_spawned = false
	_cryo_holdout_elapsed_sec = 0.0
	_suppress_callbox_sfx = false
	active_cryo_drop_count = 0
	_phase = &"active"
	_activity_spawn_parent = _resolve_spawn_parent()
	_get_activity_container()

	var raw_wps: Variant = variant.get("waypoints", [])
	if raw_wps is Array:
		for wp_var: Variant in (raw_wps as Array):
			if wp_var is Vector3 and (wp_var as Vector3).is_finite():
				_active_waypoints.append(wp_var as Vector3)

	if activity_id == SchemasScript.SIDE_ROOTKIT_RELAY:
		var raw_nodes: Variant = variant.get("nodes", [])
		if raw_nodes is Array:
			for n_var: Variant in (raw_nodes as Array):
				if n_var is Vector3 and (n_var as Vector3).is_finite():
					_active_relay_positions.append(n_var as Vector3)
		time_remaining = _safe_positive_duration(duo_seed_rotation_sec, DUO_SEED_ROTATION_SEC)
		_target_count = maxi(1, _active_relay_positions.size())

	if not _active_waypoints.is_empty():
		active_waypoint = _active_waypoints[0]
		has_active_waypoint = true
	else:
		active_waypoint = Vector3.ZERO
		has_active_waypoint = false

	# Spawn genuine live world entities for the active side op
	match activity_id:
		SchemasScript.SIDE_GRAND_PRIX:
			_setup_grand_prix_entities(variant)
		SchemasScript.SIDE_ROOTKIT_RELAY:
			_setup_rootkit_relay_entities()
		SchemasScript.SIDE_SWARM_BOUNTY:
			_setup_swarm_bounty_entities(variant)
		SchemasScript.SIDE_CRYO_DROP:
			_setup_cryo_drop_entities(variant)

	# Sync MissionManager.active_side_activity_id ONLY (NEVER overwrite GameState.current_mission_id!)
	var mm: Node = _mission_manager()
	if mm != null and "active_side_activity_id" in mm:
		mm.set("active_side_activity_id", activity_id)

	# Sable 99.9 FM radio dispatch + EventBus signals (AudioSynthesizer plays sfx_mission_start on mission_started)
	dispatch_radio_announcement(activity_id)

	var title: String = str(variant.get("title", spec.get("title", String(activity_id))))
	var objective_text: String = _format_objective_text(activity_id, variant)
	var bus: Node = _event_bus()
	if bus == null or not bus.has_signal(&"mission_started"):
		_play_sfx(&"sfx_mission_start")
	if bus != null:
		if bus.has_signal(&"mission_started"):
			bus.emit_signal(&"mission_started", activity_id, title, objective_text)
		if bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", activity_id, 0, objective_text, active_waypoint)

	activity_started.emit(activity_id, variant_index, variant)
	return true


func trigger_dynamic_cryo_drop(plaza_index: int = -1) -> bool:
	if active_activity_id != &"" and _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
	if active_activity_id != &"":
		return false
	var count: int = _build_cryo_drop_variants().size()
	var idx: int = plaza_index
	if idx < 0:
		idx = posmod(_cryo_plaza_cursor, count)
		_cryo_plaza_cursor = (idx + 1) % count
	elif idx >= count:
		return false
	_cryo_drop_countdown_sec = _safe_positive_duration(cryo_drop_interval_sec, CRYO_DROP_INTERVAL_SEC)
	return start_activity(SchemasScript.SIDE_CRYO_DROP, idx)


func tick_freeroam_events(delta_sec: float) -> bool:
	if not is_finite(delta_sec) or delta_sec <= 0.0:
		return false
	if active_activity_id != &"" or not _is_freeroam_active():
		return false
	var safe_interval: float = _safe_positive_duration(cryo_drop_interval_sec, CRYO_DROP_INTERVAL_SEC)
	if not is_finite(_cryo_drop_countdown_sec):
		_cryo_drop_countdown_sec = safe_interval
	_cryo_drop_countdown_sec = maxf(0.0, _cryo_drop_countdown_sec - delta_sec)
	if _cryo_drop_countdown_sec <= 0.0:
		_cryo_drop_countdown_sec = safe_interval
		return trigger_dynamic_cryo_drop(-1)
	return false


func advance_timer(delta_sec: float) -> bool:
	if not is_finite(delta_sec) or delta_sec <= 0.0:
		return false
	if active_activity_id == &"":
		time_remaining = 0.0
		active_timer_count = 0
		return false
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return true

	if not is_finite(elapsed_time_sec) or elapsed_time_sec < 0.0:
		elapsed_time_sec = 0.0
	if not is_finite(_cryo_holdout_elapsed_sec) or _cryo_holdout_elapsed_sec < 0.0:
		_cryo_holdout_elapsed_sec = 0.0
	if not is_finite(time_remaining) or time_remaining < 0.0:
		time_remaining = 0.0

	var prev_remaining: float = time_remaining
	var effective_dt: float = minf(minf(delta_sec, maxf(prev_remaining, 0.0)), MAX_ACTIVITY_DURATION_SEC)
	elapsed_time_sec = minf(elapsed_time_sec + effective_dt, MAX_ACTIVITY_DURATION_SEC)
	if active_activity_id == SchemasScript.SIDE_CRYO_DROP and _cryo_holdout_active:
		_cryo_holdout_elapsed_sec = minf(_cryo_holdout_elapsed_sec + effective_dt, MAX_ACTIVITY_DURATION_SEC)
	time_remaining = maxf(0.0, prev_remaining - delta_sec)

	if time_remaining <= 0.0:
		if active_activity_id == SchemasScript.SIDE_CRYO_DROP and _cryo_holdout_active:
			# Surviving the 30.0s Cryo-Drop holdout after cracking the crate completes the interception!
			complete_activity()
			return true
		_clear_active_state("timer_expired")
		return true

	return true


func tick_activity(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or active_activity_id == &"":
		return
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return

	# Check live world interaction & enemy tracking before advancing timer
	match active_activity_id:
		SchemasScript.SIDE_GRAND_PRIX:
			if active_variant_index == 0 or active_variant_index == 1:
				var actor_pos: Vector3 = _get_live_actor_position()
				if has_active_waypoint and actor_pos.is_finite() and actor_pos.distance_to(active_waypoint) <= CHECKPOINT_TRIGGER_RADIUS_M:
					advance_activity(1)
					if active_activity_id == &"":
						return
		SchemasScript.SIDE_SWARM_BOUNTY:
			if typeof(_active_bounty_enemy) == TYPE_OBJECT:
				if _is_node_dead_or_dying(_active_bounty_enemy):
					_active_bounty_enemy = null
					advance_activity(1)
					return
				var bounty_node: Node3D = _active_bounty_enemy as Node3D
				var enemy_dead: bool = (
					("is_dead" in bounty_node and bool(bounty_node.get("is_dead")))
					or (bounty_node.has_method(&"is_alive") and not bool(bounty_node.call(&"is_alive")))
				)
				if enemy_dead:
					advance_activity(1)
					return
				if bounty_node.is_inside_tree() and bounty_node.global_position.is_finite():
					active_waypoint = bounty_node.global_position
					has_active_waypoint = true
		SchemasScript.SIDE_CRYO_DROP:
			if _progress == 0 and not _cryo_holdout_active and has_active_waypoint:
				var actor_pos: Vector3 = _get_live_actor_position()
				if actor_pos.is_finite() and actor_pos.distance_to(active_waypoint) <= CRATE_INTERACT_RADIUS_M:
					var crate_arg: Variant = _active_crate_node if not _is_node_dead_or_dying(_active_crate_node) else null
					notify_crate_interacted(crate_arg)
					if active_activity_id == &"":
						return

	advance_timer(delta)


func advance_activity(progress_delta: Variant = 1) -> bool:
	if active_activity_id == &"":
		return false
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return false

	var safe_target: int = maxi(1, _target_count)
	_target_count = safe_target
	_progress = clampi(_progress, 0, safe_target)
	var remaining_steps: int = safe_target - _progress
	if remaining_steps <= 0:
		return false

	var step: int = 0
	if progress_delta is int:
		var raw_step: int = int(progress_delta)
		if raw_step <= 0:
			return false
		step = mini(raw_step, remaining_steps)
	elif progress_delta is float:
		var f_val: float = float(progress_delta)
		if not is_finite(f_val) or f_val < 1.0:
			return false
		step = int(floor(minf(f_val, float(remaining_steps))))
	else:
		return false

	if step <= 0:
		return false

	_progress += mini(step, remaining_steps)
	var variant: Dictionary = get_variant_spec(active_activity_id, active_variant_index)

	match active_activity_id:
		SchemasScript.SIDE_GRAND_PRIX:
			if active_variant_index == 2:
				# Locomotive Smash Run: update waypoint to next intact barricade
				_refresh_smash_run_waypoint()
			elif _progress >= 0 and _progress < _active_waypoints.size():
				active_waypoint = _active_waypoints[_progress]
				has_active_waypoint = true
				_reposition_checkpoint_marker(active_waypoint)

		SchemasScript.SIDE_ROOTKIT_RELAY:
			relay_progress = _progress
			# Sync _hacked_relay_indices whenever advance_activity() is called directly
			while _hacked_relay_indices.size() < _progress:
				var mark_idx: int = _find_first_unhacked_relay_index()
				if mark_idx < 0:
					break
				_hacked_relay_indices.append(mark_idx)
			# Duo 2FA seed rotates on every linked callbox hack: reset leg timer to 30.0s
			time_remaining = _safe_positive_duration(duo_seed_rotation_sec, DUO_SEED_ROTATION_SEC)
			if not _suppress_callbox_sfx:
				_play_sfx(&"sfx_callbox_wipe")
			var next_wp_idx: int = _find_first_unhacked_relay_index()
			if next_wp_idx >= 0 and next_wp_idx < _active_relay_positions.size():
				active_waypoint = _active_relay_positions[next_wp_idx]
				has_active_waypoint = true
				_reposition_checkpoint_marker(active_waypoint)

		SchemasScript.SIDE_SWARM_BOUNTY:
			pass

		SchemasScript.SIDE_CRYO_DROP:
			if _progress >= 1 and not _cryo_holdout_active:
				if not _is_node_dead_or_dying(_active_crate_node) and _active_crate_node is Node:
					if "is_cracked" in _active_crate_node:
						_active_crate_node.set("is_cracked", true)
				_phase = &"holdout"
				_cryo_holdout_active = true
				_cryo_holdout_elapsed_sec = 0.0
				time_remaining = _safe_positive_duration(cryo_drop_holdout_sec, CRYO_DROP_HOLDOUT_SEC)
				_ensure_cryo_drop_heat()
				_spawn_cryo_drop_patrol_wave(active_waypoint)

	var bus: Node = _event_bus()
	var objective_text: String = _format_objective_text(active_activity_id, variant)
	if _progress < _target_count:
		if bus != null and bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", active_activity_id, _progress, objective_text, active_waypoint)
		activity_progressed.emit(active_activity_id, _progress, _target_count, active_waypoint)
	else:
		activity_progressed.emit(active_activity_id, _progress, _target_count, active_waypoint)
		complete_activity()

	return true


func advance_relay_node(arg: Variant = null) -> bool:
	if active_activity_id != SchemasScript.SIDE_ROOTKIT_RELAY:
		return false
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return false
	if typeof(arg) == TYPE_NIL:
		return on_callbox_hacked(null)
	if typeof(arg) == TYPE_OBJECT and _is_node_dead_or_dying(arg):
		return false
	if arg is StringName or arg is String:
		var sn := StringName(str(arg))
		if sn == &"" or sn == SchemasScript.SIDE_ROOTKIT_RELAY:
			return on_callbox_hacked(null)
		return false
	return on_callbox_hacked(arg)


func on_callbox_hacked(node_index_or_pos: Variant = null) -> bool:
	if active_activity_id != SchemasScript.SIDE_ROOTKIT_RELAY:
		return false
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return false
	if _active_relay_positions.is_empty():
		return false
	if typeof(node_index_or_pos) == TYPE_OBJECT and _is_node_dead_or_dying(node_index_or_pos):
		return false

	var matched_index: int = -1
	if typeof(node_index_or_pos) == TYPE_NIL:
		matched_index = _find_first_unhacked_relay_index()
	elif node_index_or_pos is int:
		var idx: int = int(node_index_or_pos)
		if idx < 0 or idx >= _active_relay_positions.size():
			return false
		if _hacked_relay_indices.has(idx):
			return false
		matched_index = idx
	elif node_index_or_pos is Vector3:
		var pos: Vector3 = node_index_or_pos as Vector3
		if not pos.is_finite():
			return false
		matched_index = _find_unhacked_relay_index_near(pos, CALLBOX_PROXIMITY_RADIUS_M)
	elif not _is_node_dead_or_dying(node_index_or_pos) and node_index_or_pos is Node3D:
		var n3d: Node3D = node_index_or_pos as Node3D
		if n3d.is_inside_tree() and n3d.global_position.is_finite():
			matched_index = _find_unhacked_relay_index_near(n3d.global_position, CALLBOX_PROXIMITY_RADIUS_M)
	else:
		return false

	if matched_index < 0:
		return false

	_hacked_relay_indices.append(matched_index)
	return advance_activity(1)


func notify_callbox_hacked(callbox_pos: Vector3, _callbox_id: StringName = &"") -> bool:
	return on_callbox_hacked(callbox_pos)


func notify_barricade_destroyed(_world_pos: Vector3 = Vector3.ZERO) -> bool:
	if active_activity_id != SchemasScript.SIDE_GRAND_PRIX or active_variant_index != 2:
		return false
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return false
	return advance_activity(1)


func notify_crate_interacted(crate_node: Variant = null) -> bool:
	if typeof(crate_node) == TYPE_OBJECT and _is_node_dead_or_dying(crate_node):
		return false
	if typeof(crate_node) != TYPE_NIL and not (crate_node is Node):
		return false
	if active_activity_id != SchemasScript.SIDE_CRYO_DROP:
		return false
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return false
	if _progress >= 1 or _cryo_holdout_active:
		return false
	if typeof(crate_node) == TYPE_OBJECT:
		if _is_node_dead_or_dying(_active_crate_node) or crate_node != _active_crate_node:
			return false
	return advance_activity(1)


func complete_side_activity(elapsed_or_id: Variant = 0.0, elapsed_sec_override: float = -1.0) -> Dictionary:
	return complete_activity(elapsed_or_id, elapsed_sec_override)


func complete_activity(elapsed_or_id: Variant = 0.0, elapsed_sec_override: float = -1.0) -> Dictionary:
	if active_activity_id == &"":
		return {"ok": false, "completed": false}
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return {"ok": false, "completed": false}

	# Reject freed object instances before null/type checks (freed == null is true in GDScript 4.6)
	if typeof(elapsed_or_id) == TYPE_OBJECT and not is_instance_valid(elapsed_or_id):
		return {"ok": false, "completed": false}

	# Validate explicit elapsed_sec_override if provided
	if not is_finite(elapsed_sec_override):
		return {"ok": false, "completed": false}
	if elapsed_sec_override < 0.0 and not is_equal_approx(elapsed_sec_override, -1.0):
		return {"ok": false, "completed": false}

	var explicit_elapsed: float = -1.0
	if typeof(elapsed_or_id) == TYPE_NIL:
		explicit_elapsed = -1.0
	elif elapsed_or_id is float or elapsed_or_id is int:
		var numeric_val: float = float(elapsed_or_id)
		if not is_finite(numeric_val) or numeric_val < 0.0:
			return {"ok": false, "completed": false}
		if numeric_val > 0.0:
			explicit_elapsed = numeric_val
	elif elapsed_or_id is StringName or elapsed_or_id is String:
		var passed_id := StringName(str(elapsed_or_id))
		if passed_id != &"" and passed_id != active_activity_id:
			return {"ok": false, "completed": false}
	else:
		return {"ok": false, "completed": false}

	if elapsed_sec_override >= 0.0:
		explicit_elapsed = elapsed_sec_override

	var prev_id: StringName = active_activity_id
	var prev_variant: int = active_variant_index
	var variant: Dictionary = get_variant_spec(prev_id, prev_variant)
	var variant_id: String = str(variant.get("variant_id", "%s_%d" % [String(prev_id), prev_variant]))
	var title: String = str(variant.get("title", String(prev_id)))

	var final_elapsed: float = explicit_elapsed
	if final_elapsed < 0.0:
		final_elapsed = elapsed_time_sec if (is_finite(elapsed_time_sec) and elapsed_time_sec >= 0.0) else 0.0
	if not is_finite(final_elapsed) or final_elapsed < 0.0:
		return {"ok": false, "completed": false}

	# Evaluate medal and Grit payout
	var medal_elapsed: float = final_elapsed
	if prev_id == SchemasScript.SIDE_CRYO_DROP and explicit_elapsed < 0.0 and _cryo_holdout_active:
		medal_elapsed = _cryo_holdout_elapsed_sec if (is_finite(_cryo_holdout_elapsed_sec) and _cryo_holdout_elapsed_sec >= 0.0) else final_elapsed
	var medal: String = _evaluate_variant_medal(prev_id, prev_variant, variant, medal_elapsed)
	var total_grit: int = _compute_grit_reward(variant, medal)
	var ram_granted: float = 0.0
	var current_max_ram: float = MIN_CYBER_RAM_FLOOR
	var is_new_pb: bool = false
	var total_completions: int = 1

	var gs: Node = _game_state()
	if gs != null:
		# Award Grit Tokens (GameState.add_grit_tokens already emits EventBus.grit_tokens_changed!)
		# Saturate before calling frozen GameState.add_grit_tokens() to prevent INT64_MAX wrap to 0.
		if total_grit > 0 and gs.has_method(&"add_grit_tokens"):
			var cur_grit: int = maxi(0, _safe_record_int(gs.get("grit_tokens"), 0)) if ("grit_tokens" in gs) else 0
			var safe_grit_add: int = mini(total_grit, INT64_MAX_SAFE - cur_grit)
			if safe_grit_add > 0:
				gs.call(&"add_grit_tokens", safe_grit_add)

		# Record JSON-safe completion history & determine unique RAM eligibility
		var record_meta: Dictionary = _record_completion_in_gamestate(
			gs, prev_id, prev_variant, variant_id, final_elapsed, medal, total_grit
		)
		is_new_pb = bool(record_meta.get("is_new_best_time", false))
		total_completions = int(record_meta.get("completions", 1))
		var first_variant_clear: bool = bool(record_meta.get("first_variant_clear", false))

		# Award Max Cyber-RAM upgrades (strictly clamped 8.0..16.0)
		var ram_bonus: float = 0.0
		if prev_id == SchemasScript.SIDE_ROOTKIT_RELAY and first_variant_clear:
			ram_bonus = float(variant.get("ram_bonus", 1.0))
		elif prev_id == SchemasScript.SIDE_CRYO_DROP:
			ram_bonus = float(variant.get("ram_bonus", 2.0))

		if "max_cyber_ram" in gs:
			var raw_ram_var: Variant = gs.get("max_cyber_ram")
			var raw_ram: float = float(raw_ram_var) if (raw_ram_var is float or raw_ram_var is int) else NAN
			var was_corrupt: bool = not is_finite(raw_ram)
			if was_corrupt:
				raw_ram = MIN_CYBER_RAM_FLOOR
			if not is_finite(ram_bonus) or ram_bonus < 0.0:
				ram_bonus = 0.0
			var old_max_ram: float = clampf(raw_ram, MIN_CYBER_RAM_FLOOR, MAX_CYBER_RAM_CAP)
			if ram_bonus > 0.0 and old_max_ram < MAX_CYBER_RAM_CAP:
				var new_max_ram: float = clampf(old_max_ram + ram_bonus, MIN_CYBER_RAM_FLOOR, MAX_CYBER_RAM_CAP)
				ram_granted = maxf(0.0, new_max_ram - old_max_ram)
				gs.set("max_cyber_ram", new_max_ram)
				current_max_ram = new_max_ram
				if gs.has_method(&"set_cyber_ram"):
					gs.call(&"set_cyber_ram", new_max_ram)
			else:
				if was_corrupt or not is_equal_approx(raw_ram, old_max_ram):
					gs.set("max_cyber_ram", old_max_ram)
				current_max_ram = old_max_ram
				var cur_ram_corrupt: bool = false
				if "cyber_ram" in gs:
					var cur_ram_var: Variant = gs.get("cyber_ram")
					cur_ram_corrupt = not (cur_ram_var is float or cur_ram_var is int) or not is_finite(float(cur_ram_var))
				if (prev_id == SchemasScript.SIDE_CRYO_DROP or cur_ram_corrupt) and gs.has_method(&"set_cyber_ram"):
					gs.call(&"set_cyber_ram", current_max_ram)

		# Cryo-Drop bonus: full weapon ammo & grenade surge
		if prev_id == SchemasScript.SIDE_CRYO_DROP:
			_apply_cryo_drop_resupply(gs)
	else:
		# Headless standalone fallback without GameState autoload
		if prev_id == SchemasScript.SIDE_ROOTKIT_RELAY:
			ram_granted = 1.0
		elif prev_id == SchemasScript.SIDE_CRYO_DROP:
			ram_granted = 2.0
		current_max_ram = clampf(MIN_CYBER_RAM_FLOOR + ram_granted, MIN_CYBER_RAM_FLOOR, MAX_CYBER_RAM_CAP)

	# Clean up world nodes and reset active state
	_cleanup_activity_nodes()
	_reset_active_fields()

	var mm: Node = _mission_manager()
	if mm != null and "active_side_activity_id" in mm and mm.get("active_side_activity_id") == prev_id:
		mm.set("active_side_activity_id", &"")

	# Audio + EventBus notifications (AudioSynthesizer plays sfx_mission_complete on mission_completed)
	_broadcast_sable_completion(prev_id, title, medal, total_grit)

	var bus: Node = _event_bus()
	if bus == null or not bus.has_signal(&"mission_completed"):
		_play_sfx(&"sfx_mission_complete")
	if bus != null:
		if gs == null and total_grit > 0 and bus.has_signal(&"grit_tokens_changed"):
			bus.emit_signal(&"grit_tokens_changed", total_grit, total_grit)
		if bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", &"", 0, "", Vector3.ZERO)
		if bus.has_signal(&"mission_completed"):
			bus.emit_signal(&"mission_completed", prev_id, total_grit)

	var result: Dictionary = {
		"ok": true,
		"completed": true,
		"activity_id": prev_id,
		"variant_index": prev_variant,
		"variant_id": variant_id,
		"title": title,
		"elapsed_sec": final_elapsed,
		"medal": medal,
		"grit_reward": total_grit,
		"reward": total_grit,
		"grit_tokens": total_grit,
		"ram_upgrade": ram_granted,
		"ram_bonus": ram_granted,
		"max_cyber_ram": current_max_ram,
		"is_new_best_time": is_new_pb,
		"completions": total_completions,
	}
	activity_completed.emit(prev_id, result)
	return result


func abandon_activity() -> void:
	_clear_active_state("abandoned")


func cancel_activity() -> void:
	abandon_activity()


func stop_activity() -> void:
	abandon_activity()


func stop_side_activity() -> void:
	abandon_activity()


func reset() -> void:
	_clear_active_state("reset")
	_cleanup_provost_nodes()
	_cleanup_fx_nodes()
	_cryo_drop_countdown_sec = _safe_positive_duration(cryo_drop_interval_sec, CRYO_DROP_INTERVAL_SEC)
	_last_provost_result.clear()


func _dispose_spawn_container_for_teardown(container_var: Variant) -> void:
	if typeof(container_var) != TYPE_OBJECT or not is_instance_valid(container_var) or not (container_var is Node):
		return
	var container: Node = container_var as Node
	if container.is_queued_for_deletion():
		return
	if container.get_parent() == self and not Engine.is_in_physics_frame():
		_neutralize_freed_subtree(container)
		remove_child(container)
		container.free()
		return
	_dispose_container(container)


func cleanup_provost_spawns() -> void:
	_cleanup_provost_nodes()
	_cleanup_fx_nodes()
	_dispose_spawn_container_for_teardown(_provost_container)
	_provost_container = null
	_dispose_spawn_container_for_teardown(_fx_container)
	_fx_container = null
	if active_activity_id == &"":
		_dispose_spawn_container_for_teardown(_activity_container)
		_activity_container = null


func reset_all(clear_records: bool = false) -> void:
	reset()
	if clear_records:
		var gs: Node = _game_state()
		if gs != null and "side_activity_records" in gs:
			var rec: Variant = gs.get("side_activity_records")
			if rec is Dictionary:
				var rec_dict: Dictionary = rec as Dictionary
				if rec_dict.is_read_only():
					gs.set("side_activity_records", {})
				else:
					rec_dict.clear()
			else:
				gs.set("side_activity_records", {})


func dispatch_radio_announcement(activity_id: StringName = &"") -> void:
	var target_id: StringName = activity_id if activity_id != &"" else active_activity_id
	var line: String = _pick_sable_dispatch_line(target_id)
	var gs: Node = _game_state()
	if gs != null:
		if "active_radio_station" in gs:
			gs.set("active_radio_station", RADIO_STATION_SABLE)
		if "radio_enabled" in gs:
			gs.set("radio_enabled", true)

	# AudioSynthesizer.set_radio_station already emits EventBus.radio_station_changed (never double-emit!)
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"set_radio_station"):
		audio.call(&"set_radio_station", RADIO_STATION_SABLE, line)
	else:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"radio_station_changed"):
			bus.emit_signal(&"radio_station_changed", RADIO_STATION_SABLE, line)


# ==============================================================================
# Ending B — Provost Command Wheel API (Strict Ending B Gating)
# ==============================================================================

func is_provost_wheel_unlocked() -> bool:
	var gs: Node = _game_state()
	if gs == null:
		return _standalone_provost_unlocked
	var ending_sn: StringName = &""
	if "ending_choice" in gs:
		var raw_choice: Variant = gs.get("ending_choice")
		if raw_choice is StringName:
			ending_sn = raw_choice as StringName
		elif raw_choice is String:
			ending_sn = StringName(raw_choice as String)
	if ending_sn == &"" and "active_ending" in gs:
		var raw_active: Variant = gs.get("active_ending")
		if raw_active is StringName:
			ending_sn = raw_active as StringName
		elif raw_active is String:
			ending_sn = StringName(raw_active as String)
	return ending_sn == SchemasScript.ENDING_B_ROOT_ACCESS


func can_use_provost_wheel() -> bool:
	return is_provost_wheel_unlocked()


func execute_provost_power(power_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> bool:
	if not is_provost_wheel_unlocked():
		return false
	var canonical_id: StringName = _normalize_provost_power_id(power_id)
	if canonical_id == &"":
		return false

	match canonical_id:
		PROVOST_POWER_SUMMON_STALKERS:
			return _do_summon_gold_stalkers(world_pos)
		PROVOST_POWER_CALL_LOCOMOTIVE:
			return _do_call_locomotive_vii(world_pos)
		PROVOST_POWER_CRYO_ERUPTION:
			return _do_trigger_cryo_eruption(world_pos)
		_:
			return false


func execute_provost_command(command_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_power(command_id, world_pos)


func trigger_provost_command(command_id: StringName, world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_power(command_id, world_pos)


func summon_gold_stalkers(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_power(PROVOST_POWER_SUMMON_STALKERS, world_pos)


func call_locomotive_vii(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_power(PROVOST_POWER_CALL_LOCOMOTIVE, world_pos)


func trigger_cryo_eruption(world_pos: Vector3 = Vector3.ZERO) -> bool:
	return execute_provost_power(PROVOST_POWER_CRYO_ERUPTION, world_pos)


func _normalize_provost_power_id(raw_id: StringName) -> StringName:
	match raw_id:
		&"summon_gold_stalkers", &"summon_bodyguards", &"summon_stalkers", \
		&"summon_gold_star_stalkers", &"summon_star_stalkers", &"gold_star_stalkers", \
		&"provost_summon_bodyguards":
			return PROVOST_POWER_SUMMON_STALKERS
		&"call_locomotive_vii", &"summon_locomotive_vii", &"call_locomotive", \
		&"locomotive_vii", &"provost_call_locomotive":
			return PROVOST_POWER_CALL_LOCOMOTIVE
		&"trigger_cryo_eruption", &"cryo_eruption", &"fountain_cryo_eruption", \
		&"trigger_fountain_cryo_eruption", &"provost_cryo_eruption":
			return PROVOST_POWER_CRYO_ERUPTION
		_:
			return &""


func _do_summon_gold_stalkers(world_pos: Vector3) -> bool:
	var fallback_center: Vector3 = _get_live_actor_position()
	var center: Vector3 = _sanitize_world_pos(world_pos, fallback_center)
	var director: Node = _campus_director()

	# Prune dead/dying allies BEFORE resolving/migrating Provost container, then enforce bounded ally pool <= 4
	_prune_provost_allies()
	var container: Node3D = _get_provost_container()
	var scene_path: String = String(SchemasScript.ENEMY_SCENE_PATHS.get(SchemasScript.ENEMY_STAR_STALKER, ""))
	var packed: PackedScene = _load_packed_scene(scene_path)
	var offsets: Array[Vector3] = [Vector3(-2.2, 0.15, 2.0), Vector3(2.2, 0.15, 2.0)]
	while _provost_ally_nodes.size() + offsets.size() > PROVOST_MAX_ALLY_STALKERS and not _provost_ally_nodes.is_empty():
		var oldest_raw: Variant = _provost_ally_nodes.pop_front()
		if is_instance_valid(oldest_raw):
			if director != null and is_instance_valid(director) and director.has_method(&"unregister_active_enemy"):
				director.call(&"unregister_active_enemy", oldest_raw)
			_safe_free_node(oldest_raw)

	var spawned_now: Array[Node3D] = []
	for i: int in range(offsets.size()):
		var spawn_pos: Vector3 = _clamp_campus_pos(center + offsets[i])
		var ally: Node3D = null
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				ally = inst as Node3D
			else:
				_safe_free_node(inst)
		if ally == null:
			ally = _build_fallback_gold_stalker()

		# Configure elite ally stats BEFORE add_child() so EnemyBase._ready() adopts them cleanly
		if "display_name" in ally:
			ally.set("display_name", "Gold Star-Stalker Bodyguard")
		if "max_hp" in ally:
			ally.set("max_hp", 180.0)
		if "max_shield" in ally:
			ally.set("max_shield", 60.0)
		if "bounty_credits" in ally:
			ally.set("bounty_credits", 0)
		ally.position = spawn_pos

		container.add_child(ally)
		if ally.is_inside_tree():
			ally.global_position = spawn_pos

		# Convert faction to allied Provost escort: remove from &"enemies", unregister from CampusDirector, lock IFF
		if ally.is_in_group(&"enemies"):
			ally.remove_from_group(&"enemies")
		ally.add_to_group(&"provost_allies")
		ally.set_meta(&"provost_ally", true)
		ally.set_meta(&"is_provost_ally", true)
		if director != null and director.has_method(&"unregister_active_enemy"):
			director.call(&"unregister_active_enemy", ally)
		if ally.has_method(&"apply_quickhack"):
			ally.call(&"apply_quickhack", SchemasScript.HACK_IFF_FRENZY, self, {"duration_sec": PROVOST_ALLY_IFF_DURATION_SEC})
		if "iff_frenzy_timer" in ally:
			ally.set("iff_frenzy_timer", PROVOST_ALLY_IFF_DURATION_SEC)

		_apply_old_gold_material_override(ally)
		_provost_ally_nodes.append(ally)
		spawned_now.append(ally)

	_play_sfx(&"hack_execute")
	_broadcast_aurelius_provost(
		"Hello! Admin Privilege Verified. Deploying Gold-Plated Star-Stalker bodyguards to your coordinates, Madam Provost."
	)

	_last_provost_result = {
		"ok": true,
		"power_id": PROVOST_POWER_SUMMON_STALKERS,
		"world_pos": center,
		"spawned_count": spawned_now.size(),
		"active_ally_count": _provost_ally_nodes.size(),
	}
	provost_power_executed.emit(PROVOST_POWER_SUMMON_STALKERS, center, _last_provost_result.duplicate(true))
	return true


func _do_call_locomotive_vii(world_pos: Vector3) -> bool:
	var fallback_center: Vector3 = _get_live_actor_position() + Vector3(0.0, 0.0, 5.0)
	var center: Vector3 = _sanitize_world_pos(world_pos, fallback_center)
	var spawn_pos := Vector3(center.x, maxf(center.y, 0.55), center.z)

	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"unlock_vehicle"):
		gs.call(&"unlock_vehicle", SchemasScript.VEH_BOILERMAKER_SPECIAL)

	# Resolve/migrate target Provost container unconditionally before checking recycled locomotive
	var container: Node3D = _get_provost_container()
	var recycled: bool = false
	var loco: Node3D = null
	if not _is_node_dead_or_dying(_provost_locomotive_node) and _provost_locomotive_node is Node3D:
		var existing_loco: Node3D = _provost_locomotive_node as Node3D
		_reparent_child_safe(existing_loco, container)
		loco = existing_loco
		recycled = true
	if loco == null:
		var scene_path: String = String(SchemasScript.VEHICLE_SCENE_PATHS.get(SchemasScript.VEH_BOILERMAKER_SPECIAL, ""))
		var packed: PackedScene = _load_packed_scene(scene_path)
		if packed != null:
			var inst: Node = packed.instantiate()
			if inst is Node3D:
				loco = inst as Node3D
			else:
				_safe_free_node(inst)
		if loco == null:
			loco = _build_fallback_locomotive()
		if "is_locked" in loco:
			loco.set("is_locked", false)
		loco.position = spawn_pos
		container.add_child(loco)
		_provost_locomotive_node = loco

	# Ensure finite transform, unlocked state, zero residual velocity, and full hull integrity
	if loco.is_inside_tree():
		loco.global_position = spawn_pos
	else:
		loco.position = spawn_pos
	loco.rotation = Vector3.ZERO
	if loco is RigidBody3D:
		var rb := loco as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
	if "is_locked" in loco:
		loco.set("is_locked", false)
	if loco.has_method(&"repair_full"):
		loco.call(&"repair_full")
	loco.set_meta(&"provost_locomotive", true)

	# 140 dB 4-chime Boilermaker Special train horn delivery salute
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"trigger_train_horn"):
		audio.call(&"trigger_train_horn", spawn_pos)
	else:
		_play_sfx_3d(&"train_horn", spawn_pos)

	_broadcast_aurelius_provost(
		"Locomotive VII routed to your street coordinates, Madam Provost. All pedestrian traffic has been advised to scatter."
	)

	_last_provost_result = {
		"ok": true,
		"power_id": PROVOST_POWER_CALL_LOCOMOTIVE,
		"world_pos": spawn_pos,
		"recycled": recycled,
		"vehicle_id": SchemasScript.VEH_BOILERMAKER_SPECIAL,
	}
	provost_power_executed.emit(PROVOST_POWER_CALL_LOCOMOTIVE, spawn_pos, _last_provost_result.duplicate(true))
	return true


func _do_trigger_cryo_eruption(world_pos: Vector3) -> bool:
	var center: Vector3 = _sanitize_world_pos(world_pos, SchemasScript.POS_ENGINEERING_FOUNTAIN)
	var affected_count: int = 0
	var visited_ids: Dictionary = {}

	var candidates: Array = []
	var tree: SceneTree = _get_tree_safe()
	if tree != null:
		for node: Node in tree.get_nodes_in_group(&"enemies"):
			candidates.append(node)
	if not _is_node_dead_or_dying(_world_root_override) and _world_root_override is Node3D:
		_collect_cryo_candidates(_world_root_override, candidates)

	for raw_node: Variant in candidates:
		if _is_node_dead_or_dying(raw_node):
			continue
		var node: Node = raw_node as Node
		var nid: int = node.get_instance_id()
		if visited_ids.has(nid):
			continue
		visited_ids[nid] = true

		# Strictly spare player, vehicles, destructible props, and friendly Provost Gold Star-Stalker allies
		if node.is_in_group(&"player") or node.is_in_group(&"vehicles") or node is VehicleBody3D:
			continue
		if node.is_in_group(&"destructible"):
			continue
		if node.is_in_group(&"provost_allies") or node.get_meta(&"provost_ally", false) or node.get_meta(&"is_provost_ally", false):
			continue
		if not (node is Node3D) or not node.has_method(&"apply_cryo"):
			continue
		if "is_dead" in node and bool(node.get("is_dead")):
			continue
		if node.has_method(&"is_alive") and not bool(node.call(&"is_alive")):
			continue

		var n3d := node as Node3D
		var pos: Vector3 = n3d.global_position if n3d.is_inside_tree() else n3d.position
		if not pos.is_finite():
			continue
		var horiz_dist: float = Vector2(pos.x - center.x, pos.z - center.z).length()
		var vert_dist: float = absf(pos.y - center.y)
		if horiz_dist <= CRYO_ERUPTION_RADIUS_M and vert_dist <= CRYO_ERUPTION_HEIGHT_M:
			n3d.call(&"apply_cryo", CRYO_ERUPTION_STACKS, self)
			affected_count += 1

	_spawn_cryo_eruption_plume(center)
	_play_sfx_3d(&"cryo_scatter_12", center)
	_broadcast_aurelius_provost(
		"Remote Engineering Fountain LN2 cryo-eruption executed at minus one hundred ninety-six degrees Celsius, Madam Provost."
	)

	_last_provost_result = {
		"ok": true,
		"power_id": PROVOST_POWER_CRYO_ERUPTION,
		"world_pos": center,
		"radius_m": CRYO_ERUPTION_RADIUS_M,
		"affected_count": affected_count,
	}
	provost_power_executed.emit(PROVOST_POWER_CRYO_ERUPTION, center, _last_provost_result.duplicate(true))
	return true


# ==============================================================================
# Live World Entity Spawners & EventBus Handlers
# ==============================================================================

func _setup_grand_prix_entities(variant: Dictionary) -> void:
	var mode: StringName = variant.get("mode", &"checkpoint_race")
	if mode == &"smash_run":
		var container: Node3D = _get_activity_container()
		var prop_scene: PackedScene = _load_packed_scene(DESTRUCTIBLE_PROP_SCENE_PATH)
		for i: int in range(_active_waypoints.size()):
			var pos: Vector3 = _active_waypoints[i]
			var barricade: Node3D = _spawn_barricade_at(pos, i, prop_scene)
			container.add_child(barricade)
			if barricade.is_inside_tree():
				barricade.global_position = pos
			_activity_nodes.append(barricade)
			_barricade_nodes.append(barricade)
	else:
		if has_active_waypoint:
			_checkpoint_marker = _spawn_waypoint_marker(active_waypoint, 4.5)


func _setup_rootkit_relay_entities() -> void:
	if has_active_waypoint:
		_checkpoint_marker = _spawn_waypoint_marker(active_waypoint, 2.6)


func _setup_swarm_bounty_entities(variant: Dictionary) -> void:
	var spawn_pos: Vector3 = _clamp_campus_pos(variant.get("spawn_pos", Vector3(115.0, 0.2, -165.0)) as Vector3)
	var scene_path: String = str(variant.get("scene_path", ""))
	var enemy_type: StringName = variant.get("enemy_type", SchemasScript.ENEMY_STAR_STALKER)
	var codename: String = str(variant.get("codename", "ELITE"))
	var variant_id: StringName = variant.get("variant_id", &"bounty_elite")

	var container: Node3D = _get_activity_container()
	var packed: PackedScene = _load_packed_scene(scene_path)
	var enemy: Node3D = null
	if packed != null:
		var inst: Node = packed.instantiate()
		if inst is Node3D:
			enemy = inst as Node3D
		else:
			_safe_free_node(inst)
	if enemy == null:
		enemy = _build_fallback_bounty_enemy(enemy_type)

	# Apply elite stats BEFORE add_child() so EnemyBase._ready() initializes hp = max_hp & shield = max_shield
	if "enemy_type" in enemy:
		enemy.set("enemy_type", enemy_type)
	if "display_name" in enemy:
		enemy.set("display_name", str(variant.get("name", codename)))
	if "max_hp" in enemy:
		enemy.set("max_hp", float(variant.get("elite_max_hp", 360.0)))
	if "max_shield" in enemy:
		enemy.set("max_shield", float(variant.get("elite_max_shield", 120.0)))
	if "move_speed" in enemy:
		enemy.set("move_speed", float(variant.get("elite_move_speed", 10.0)))
	if "bounty_credits" in enemy:
		enemy.set("bounty_credits", int(variant.get("elite_bounty_credits", 350)))
	enemy.set_meta(&"swarm_bounty_id", variant_id)
	enemy.set_meta(&"swarm_bounty_codename", codename)
	enemy.position = spawn_pos

	container.add_child(enemy)
	if enemy.is_inside_tree():
		enemy.global_position = spawn_pos

	_active_bounty_enemy = enemy
	_active_bounty_enemy_type = enemy_type
	_activity_nodes.append(enemy)
	active_waypoint = spawn_pos
	has_active_waypoint = true


func _setup_cryo_drop_entities(variant: Dictionary) -> void:
	var plaza_pos: Vector3 = _clamp_campus_pos(variant.get("spawn_pos", Vector3(35.0, 0.0, -125.0)) as Vector3)
	active_cryo_drop_count = 1
	time_remaining = _safe_positive_duration(cryo_drop_holdout_sec, CRYO_DROP_HOLDOUT_SEC)
	_cryo_holdout_active = false
	_cryo_patrol_spawned = false
	_cryo_holdout_elapsed_sec = 0.0
	_phase = &"approach"
	active_waypoint = plaza_pos
	has_active_waypoint = true

	var container: Node3D = _get_activity_container()
	var crate: AnvilCryoCrate = _build_anvil_cryo_crate()
	crate.position = plaza_pos
	var run_token: int = _activity_run_token
	crate.crate_interacted.connect(func(c: Node3D) -> void:
		if _activity_run_token != run_token or _is_node_dead_or_dying(c):
			return
		notify_crate_interacted(c)
	)
	container.add_child(crate)
	if crate.is_inside_tree():
		crate.global_position = plaza_pos
	_active_crate_node = crate
	_activity_nodes.append(crate)


func _spawn_cryo_drop_patrol_wave(plaza_pos: Vector3) -> void:
	if _cryo_patrol_spawned:
		return
	_cryo_patrol_spawned = true
	var center: Vector3 = _clamp_campus_pos(plaza_pos) if plaza_pos.is_finite() else Vector3(35.0, 0.0, -125.0)
	var container: Node3D = _get_activity_container()
	# Spawn 3★ patrol wave around the drop zone (2 Star-Stalkers + 1 Valkyrie Drone)
	var wave_specs: Array[Dictionary] = [
		{"type": SchemasScript.ENEMY_STAR_STALKER, "offset": Vector3(-7.0, 0.2, 6.0)},
		{"type": SchemasScript.ENEMY_STAR_STALKER, "offset": Vector3(7.0, 0.2, -6.0)},
		{"type": SchemasScript.ENEMY_VALKYRIE_DRONE, "offset": Vector3(0.0, 6.5, -8.0)},
	]
	for w: Dictionary in wave_specs:
		var etype: StringName = w["type"]
		var spath: String = String(SchemasScript.ENEMY_SCENE_PATHS.get(etype, ""))
		var packed: PackedScene = _load_packed_scene(spath)
		if packed == null:
			continue
		var inst: Node = packed.instantiate()
		if not (inst is Node3D):
			_safe_free_node(inst)
			continue
		var unit := inst as Node3D
		var u_pos: Vector3 = _clamp_campus_pos(center + (w["offset"] as Vector3))
		unit.position = u_pos
		container.add_child(unit)
		if unit.is_inside_tree():
			unit.global_position = u_pos
		_activity_nodes.append(unit)


func _ensure_cryo_drop_heat() -> void:
	var director: Node = _campus_director()
	var gs: Node = _game_state()
	var raw_heat: Variant = 0.0
	if director != null and director.has_method(&"get_heat_score"):
		raw_heat = director.call(&"get_heat_score")
	elif gs != null and "heat_score" in gs:
		raw_heat = gs.get("heat_score")

	var heat_corrupt: bool = false
	var current_heat: float = 0.0
	if raw_heat is float or raw_heat is int:
		current_heat = float(raw_heat)
		if not is_finite(current_heat) or current_heat < 0.0:
			heat_corrupt = true
	else:
		heat_corrupt = true

	if heat_corrupt:
		if director != null and director.has_method(&"set_heat_score"):
			director.call(&"set_heat_score", CRYO_DROP_MIN_HEAT)
		elif gs != null and gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", CRYO_DROP_MIN_HEAT)
		else:
			var bus: Node = _event_bus()
			if bus != null and bus.has_signal(&"heat_level_changed"):
				bus.emit_signal(&"heat_level_changed", 3, CRYO_DROP_MIN_HEAT)
		return

	if current_heat < CRYO_DROP_MIN_HEAT:
		var delta_heat: float = CRYO_DROP_MIN_HEAT - current_heat
		if director != null and director.has_method(&"add_heat"):
			director.call(&"add_heat", delta_heat, &"rcac_cryo_drop")
		elif gs != null and gs.has_method(&"set_heat_score"):
			gs.call(&"set_heat_score", CRYO_DROP_MIN_HEAT)
		else:
			var bus: Node = _event_bus()
			if bus != null and bus.has_signal(&"heat_level_changed"):
				bus.emit_signal(&"heat_level_changed", 3, CRYO_DROP_MIN_HEAT)


func _on_enemy_eliminated(enemy_type: StringName, _world_pos: Vector3, _bounty_credits: int) -> void:
	if active_activity_id != SchemasScript.SIDE_SWARM_BOUNTY:
		return
	if _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return
	if typeof(_active_bounty_enemy) == TYPE_OBJECT:
		if _is_node_dead_or_dying(_active_bounty_enemy):
			_active_bounty_enemy = null
			advance_activity(1)
			return
		var bounty_node: Node3D = _active_bounty_enemy as Node3D
		var dead_flag: bool = (
			("is_dead" in bounty_node and bool(bounty_node.get("is_dead")))
			or (bounty_node.has_method(&"is_alive") and not bool(bounty_node.call(&"is_alive")))
		)
		if dead_flag:
			advance_activity(1)
	elif enemy_type == _active_bounty_enemy_type:
		advance_activity(1)


func _on_hack_executed(target_node: Variant, hack_action: StringName) -> void:
	if _is_node_dead_or_dying(target_node) or not (target_node is Node3D):
		return
	if active_activity_id != &"" and _is_activity_world_torn_down():
		_clear_active_state("world_teardown")
		return
	var target_3d: Node3D = target_node as Node3D
	if active_activity_id == SchemasScript.SIDE_ROOTKIT_RELAY:
		if (
			target_3d.is_in_group(&"enemies")
			or target_3d.is_in_group(&"vehicles")
			or target_3d.is_in_group(&"provost_allies")
			or target_3d.is_in_group(&"destructible")
		):
			return
		var is_callbox_hack: bool = (
			hack_action == &"callbox_heat_wipe"
			or target_3d.is_in_group(&"blue_light_callboxes")
			or target_3d.is_in_group(&"callboxes")
			or target_3d.has_method(&"complete_heat_wipe")
		)
		if not is_callbox_hack:
			return
		if target_3d.is_inside_tree() and target_3d.global_position.is_finite():
			_suppress_callbox_sfx = true
			on_callbox_hacked(target_3d.global_position)
			_suppress_callbox_sfx = false
	elif active_activity_id == SchemasScript.SIDE_CRYO_DROP:
		if not _is_node_dead_or_dying(_active_crate_node) and target_3d == _active_crate_node:
			notify_crate_interacted(target_3d)


# ==============================================================================
# Procedural Visual & Fallback Builders
# ==============================================================================

func _load_packed_scene(path: String) -> PackedScene:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if res is PackedScene:
		return res as PackedScene
	return null


func _make_hologram_material(tint: Color) -> Material:
	if ResourceLoader.exists(HOLOGRAM_SHADER_PATH):
		var sh: Resource = ResourceLoader.load(HOLOGRAM_SHADER_PATH)
		if sh is Shader:
			var smat := ShaderMaterial.new()
			smat.shader = sh as Shader
			smat.set_shader_parameter("holo_primary", tint)
			smat.set_shader_parameter("holo_secondary", tint.lightened(0.25))
			return smat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(tint.r, tint.g, tint.b, 1.0)
	mat.emission_energy_multiplier = 2.4
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _spawn_waypoint_marker(world_pos: Vector3, radius: float) -> Node3D:
	var container: Node3D = _get_activity_container()
	var root := Node3D.new()
	root.name = "CyanCoronaMarker"
	root.position = world_pos

	var ring_mi := MeshInstance3D.new()
	ring_mi.name = "CoronaRing"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = maxf(0.4, radius - 0.35)
	ring_mesh.outer_radius = radius
	ring_mi.mesh = ring_mesh
	ring_mi.material_override = _make_hologram_material(CORONA_COLOR_CYAN)
	ring_mi.position = Vector3(0.0, 0.35, 0.0)
	root.add_child(ring_mi)

	var pillar_mi := MeshInstance3D.new()
	pillar_mi.name = "CoronaBeam"
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius * 0.14
	cyl.bottom_radius = radius * 0.28
	cyl.height = 14.0
	pillar_mi.mesh = cyl
	pillar_mi.material_override = _make_hologram_material(Color(CORONA_COLOR_CYAN.r, CORONA_COLOR_CYAN.g, CORONA_COLOR_CYAN.b, 0.28))
	pillar_mi.position = Vector3(0.0, 7.0, 0.0)
	root.add_child(pillar_mi)

	var area := Area3D.new()
	area.name = "TriggerArea"
	PhysicsLayersScript.configure_interactable(area)
	var shape_node := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = radius
	cyl_shape.height = 5.0
	shape_node.shape = cyl_shape
	shape_node.position = Vector3(0.0, 2.5, 0.0)
	area.add_child(shape_node)
	root.add_child(area)

	container.add_child(root)
	if root.is_inside_tree():
		root.global_position = world_pos
	_activity_nodes.append(root)
	return root


func _reposition_checkpoint_marker(world_pos: Vector3) -> void:
	if not _is_node_dead_or_dying(_checkpoint_marker) and _checkpoint_marker is Node3D:
		var marker: Node3D = _checkpoint_marker as Node3D
		if marker.is_inside_tree():
			marker.global_position = world_pos
		else:
			marker.position = world_pos


func _animate_checkpoint_marker(delta: float) -> void:
	if not _is_node_dead_or_dying(_checkpoint_marker) and _checkpoint_marker is Node3D:
		(_checkpoint_marker as Node3D).rotate_y(delta * 1.4)


func _spawn_barricade_at(pos: Vector3, index: int, prop_scene: PackedScene) -> Node3D:
	var run_token: int = _activity_run_token
	if prop_scene != null:
		var inst: Node = prop_scene.instantiate()
		if inst is Node3D:
			var prop_node := inst as Node3D
			prop_node.name = "SmashBarricade_%02d" % index
			if prop_node.has_method(&"configure"):
				prop_node.call(&"configure", &"barricade", -1, 80.0)
			else:
				if "prop_type" in prop_node:
					prop_node.set("prop_type", &"barricade")
				if "max_hp" in prop_node:
					prop_node.set("max_hp", 80.0)
				if "current_hp" in prop_node:
					prop_node.set("current_hp", 80.0)
			prop_node.position = pos
			prop_node.add_to_group(&"destructible")
			if prop_node.has_signal(&"prop_destroyed"):
				prop_node.connect(&"prop_destroyed", func(_ptype: Variant = null, _cidx: Variant = null, wpos: Variant = null) -> void:
					if _activity_run_token != run_token:
						return
					if _is_node_dead_or_dying(prop_node) or not _barricade_nodes.has(prop_node):
						return
					_barricade_nodes.erase(prop_node)
					var resolved_pos: Vector3 = (wpos as Vector3) if (wpos is Vector3 and (wpos as Vector3).is_finite()) else pos
					notify_barricade_destroyed(resolved_pos)
				)
			elif prop_node.has_signal(&"destroyed"):
				prop_node.connect(&"destroyed", func(_arg: Variant = null) -> void:
					if _activity_run_token != run_token:
						return
					if _is_node_dead_or_dying(prop_node) or not _barricade_nodes.has(prop_node):
						return
					_barricade_nodes.erase(prop_node)
					notify_barricade_destroyed(pos)
				)
			return prop_node
		_safe_free_node(inst)

	# Genuine Jolt RigidBody3D fallback implementing both apply_damage and take_damage
	var body := SmashBarricadeBody.new()
	body.name = "SmashBarricade_%02d" % index
	body.position = pos

	var mesh_inst := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(1.1, 1.05, 3.2)
	mesh_inst.mesh = box_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.20, 0.24, 1.0)
	mat.roughness = 0.65
	mat.metallic = 0.25
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.22, 0.14, 1.0)
	mat.emission_energy_multiplier = 0.35
	mesh_inst.material_override = mat
	mesh_inst.position = Vector3(0.0, 0.525, 0.0)
	body.add_child(mesh_inst)

	var col := CollisionShape3D.new()
	var col_shape := BoxShape3D.new()
	col_shape.size = Vector3(1.1, 1.05, 3.2)
	col.shape = col_shape
	col.position = Vector3(0.0, 0.525, 0.0)
	body.add_child(col)

	body.barricade_destroyed.connect(func(wpos: Vector3) -> void:
		if _activity_run_token != run_token:
			return
		if _is_node_dead_or_dying(body) or not _barricade_nodes.has(body):
			return
		_barricade_nodes.erase(body)
		notify_barricade_destroyed(wpos)
	)
	return body


func _build_anvil_cryo_crate() -> AnvilCryoCrate:
	var crate := AnvilCryoCrate.new()

	var chassis := MeshInstance3D.new()
	chassis.name = "CrateChassis"
	var box := BoxMesh.new()
	box.size = Vector3(1.8, 1.25, 1.4)
	chassis.mesh = box
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.10, 0.13, 0.18, 1.0)
	hull_mat.metallic = 0.72
	hull_mat.roughness = 0.32
	hull_mat.emission_enabled = true
	hull_mat.emission = Color(0.14, 0.86, 1.0, 1.0)
	hull_mat.emission_energy_multiplier = 0.65
	chassis.material_override = hull_mat
	chassis.position = Vector3(0.0, 0.625, 0.0)
	crate.add_child(chassis)

	var beacon := MeshInstance3D.new()
	beacon.name = "CryoBeacon"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.38
	cyl.height = 12.0
	beacon.mesh = cyl
	beacon.material_override = _make_hologram_material(CORONA_COLOR_CYAN)
	beacon.position = Vector3(0.0, 6.0, 0.0)
	crate.add_child(beacon)

	var area := Area3D.new()
	area.name = "InteractArea"
	PhysicsLayersScript.configure_interactable(area)
	var col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.6
	col.shape = sphere
	col.position = Vector3(0.0, 0.8, 0.0)
	area.add_child(col)
	crate.add_child(area)

	return crate


func _build_fallback_bounty_enemy(enemy_type: StringName) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = "FallbackBounty_%s" % String(enemy_type)
	PhysicsLayersScript.configure_enemy(body)
	body.add_to_group(&"enemies")
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.55
	cap.height = 1.4
	mi.mesh = cap
	mi.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var cshape := CapsuleShape3D.new()
	cshape.radius = 0.55
	cshape.height = 1.4
	col.shape = cshape
	col.position = Vector3(0.0, 0.9, 0.0)
	body.add_child(col)
	return body


func _build_fallback_gold_stalker() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = "GoldStarStalkerFallback"
	PhysicsLayersScript.configure_enemy(body)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.85, 0.72, 1.05)
	mi.mesh = box
	mi.position = Vector3(0.0, 0.36, 0.0)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.85, 0.72, 1.05)
	col.shape = shape
	col.position = Vector3(0.0, 0.36, 0.0)
	body.add_child(col)
	return body


func _build_fallback_locomotive() -> Node3D:
	var root := Node3D.new()
	root.name = "LocomotiveVIIFallback"
	root.add_to_group(&"vehicles")
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.6, 2.4, 6.2)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.12, 0.14, 1.0)
	mat.metallic = 0.82
	mat.roughness = 0.28
	mi.material_override = mat
	mi.position = Vector3(0.0, 1.2, 0.0)
	root.add_child(mi)
	return root


func _apply_old_gold_material_override(root_node: Node) -> void:
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = COLOR_OLD_GOLD
	gold_mat.metallic = 0.88
	gold_mat.roughness = 0.22
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(0.92, 0.72, 0.22, 1.0)
	gold_mat.emission_energy_multiplier = 0.28
	gold_mat.vertex_color_use_as_albedo = false
	_apply_material_recursive(root_node, gold_mat)


func _apply_material_recursive(node: Node, mat: Material) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child: Node in node.get_children():
		_apply_material_recursive(child, mat)


func _spawn_cryo_eruption_plume(center: Vector3) -> void:
	var container: Node3D = _get_fx_container()
	var root := Node3D.new()
	root.name = "CryoEruptionPlume"
	root.position = center

	var cryo_mat := StandardMaterial3D.new()
	cryo_mat.albedo_color = COLOR_CRYO_CYAN
	cryo_mat.emission_enabled = true
	cryo_mat.emission = Color(0.35, 0.92, 1.0, 1.0)
	cryo_mat.emission_energy_multiplier = 2.6
	cryo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cryo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cryo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var jet := MeshInstance3D.new()
	var jet_mesh := CylinderMesh.new()
	jet_mesh.top_radius = 4.2
	jet_mesh.bottom_radius = 1.6
	jet_mesh.height = 16.0
	jet.mesh = jet_mesh
	jet.material_override = cryo_mat
	jet.position = Vector3(0.0, 8.0, 0.0)
	root.add_child(jet)

	var dome := MeshInstance3D.new()
	var dome_mesh := SphereMesh.new()
	dome_mesh.radius = 6.5
	dome_mesh.height = 8.0
	dome.mesh = dome_mesh
	dome.material_override = cryo_mat
	dome.position = Vector3(0.0, 2.0, 0.0)
	root.add_child(dome)

	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 10.0
	ring_mesh.outer_radius = 13.5
	ring.mesh = ring_mesh
	ring.material_override = cryo_mat
	ring.position = Vector3(0.0, 0.35, 0.0)
	root.add_child(ring)

	container.add_child(root)
	if root.is_inside_tree():
		root.global_position = center

	_fx_entries.append({
		"node": root,
		"material": cryo_mat,
		"ttl": CRYO_ERUPTION_PLUME_TTL_SEC,
		"max_ttl": CRYO_ERUPTION_PLUME_TTL_SEC,
	})


func _tick_transient_fx(delta: float) -> void:
	if _fx_entries.is_empty():
		return
	var remaining: Array[Dictionary] = []
	for entry: Dictionary in _fx_entries:
		var raw_node: Variant = entry.get("node", null)
		if _is_node_dead_or_dying(raw_node) or not (raw_node is Node3D):
			continue
		var node: Node3D = raw_node as Node3D
		var ttl: float = float(entry.get("ttl", 0.0)) - delta
		var max_ttl: float = maxf(0.05, float(entry.get("max_ttl", CRYO_ERUPTION_PLUME_TTL_SEC)))
		if ttl <= 0.0:
			_safe_free_node(node)
			continue
		var alpha_ratio: float = clampf(ttl / max_ttl, 0.0, 1.0)
		var expand: float = 1.0 + (1.0 - alpha_ratio) * 1.15
		node.scale = Vector3(expand, 1.0 + (1.0 - alpha_ratio) * 0.45, expand)
		var mat_var: Variant = entry.get("material", null)
		if is_instance_valid(mat_var) and mat_var is StandardMaterial3D:
			var smat := mat_var as StandardMaterial3D
			smat.albedo_color.a = COLOR_CRYO_CYAN.a * alpha_ratio
		entry["ttl"] = ttl
		remaining.append(entry)
	_fx_entries = remaining


# ==============================================================================
# Internal Helpers (State Cleanup, Scoring, Records, Audio, Spatial Math)
# ==============================================================================

func _reset_active_fields() -> void:
	_activity_run_token += 1
	active_activity_id = &""
	active_variant_index = 0
	time_remaining = 0.0
	elapsed_time_sec = 0.0
	has_active_waypoint = false
	active_waypoint = Vector3.ZERO
	active_timer_count = 0
	active_cryo_drop_count = 0
	relay_progress = 0
	_progress = 0
	_target_count = 0
	_phase = &""
	_cryo_holdout_active = false
	_cryo_patrol_spawned = false
	_cryo_holdout_elapsed_sec = 0.0
	_suppress_callbox_sfx = false
	_active_waypoints.clear()
	_active_relay_positions.clear()
	_hacked_relay_indices.clear()


func _clear_active_state(reason: String) -> void:
	var prev_id: StringName = active_activity_id
	_cleanup_activity_nodes()
	_reset_active_fields()

	if prev_id != &"":
		var mm: Node = _mission_manager()
		if mm != null and "active_side_activity_id" in mm and mm.get("active_side_activity_id") == prev_id:
			mm.set("active_side_activity_id", &"")
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"mission_objective_updated"):
			bus.emit_signal(&"mission_objective_updated", &"", 0, "", Vector3.ZERO)
		activity_abandoned.emit(prev_id, reason)


func _refresh_smash_run_waypoint() -> void:
	var actor_pos: Vector3 = _get_live_actor_position()
	var best_pos: Vector3 = Vector3.ZERO
	var best_dist_sq: float = INF
	var found: bool = false
	for raw_node: Variant in _barricade_nodes:
		if _is_node_dead_or_dying(raw_node) or not (raw_node is Node3D):
			continue
		var n3d: Node3D = raw_node as Node3D
		if not n3d.has_method(&"is_destroyed") and "is_destroyed" in n3d and bool(n3d.get("is_destroyed")):
			continue
		var p: Vector3 = n3d.global_position if n3d.is_inside_tree() else n3d.position
		if not p.is_finite():
			continue
		var d_sq: float = actor_pos.distance_squared_to(p)
		if d_sq < best_dist_sq:
			best_dist_sq = d_sq
			best_pos = p
			found = true
	if found:
		active_waypoint = best_pos
		has_active_waypoint = true


func _find_first_unhacked_relay_index() -> int:
	for i: int in range(_active_relay_positions.size()):
		if not _hacked_relay_indices.has(i):
			return i
	return -1


func _find_unhacked_relay_index_near(world_pos: Vector3, max_dist: float) -> int:
	var best_idx: int = -1
	var best_dist_sq: float = max_dist * max_dist
	for i: int in range(_active_relay_positions.size()):
		if _hacked_relay_indices.has(i):
			continue
		var d_sq: float = world_pos.distance_squared_to(_active_relay_positions[i])
		if d_sq <= best_dist_sq:
			best_dist_sq = d_sq
			best_idx = i
	return best_idx


func _evaluate_variant_medal(
	activity_id: StringName,
	variant_index: int,
	variant: Dictionary,
	final_elapsed: float
) -> String:
	if activity_id == SchemasScript.SIDE_GRAND_PRIX and variant_index == 0:
		if final_elapsed <= 0.0:
			return "bronze"
		return evaluate_perimeter_loop_medal(final_elapsed)

	if activity_id == SchemasScript.SIDE_CRYO_DROP and final_elapsed <= 0.0:
		return "gold"

	if final_elapsed <= 0.0:
		return "bronze"

	var gold_sec: float = float(variant.get("gold_sec", 45.0))
	var silver_sec: float = float(variant.get("silver_sec", 75.0))
	var bronze_sec: float = float(variant.get("bronze_sec", 120.0))
	if final_elapsed < gold_sec:
		return "gold"
	if final_elapsed < silver_sec:
		return "silver"
	if final_elapsed <= bronze_sec:
		return "bronze"
	return "none"


func _compute_grit_reward(variant: Dictionary, medal: String) -> int:
	match medal:
		"gold":
			return int(variant.get("grit_gold", 600))
		"silver":
			return int(variant.get("grit_silver", 400))
		"bronze":
			return int(variant.get("grit_bronze", 250))
		_:
			return maxi(100, int(variant.get("grit_base", 150)))


static func _saturating_add_nonneg_int(base: int, delta: int) -> int:
	var safe_base: int = maxi(0, base)
	var safe_delta: int = maxi(0, delta)
	var headroom: int = INT64_MAX_SAFE - safe_base
	return safe_base + mini(safe_delta, headroom)


static func _safe_record_int(val: Variant, fallback: int) -> int:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return val as int
	if t == TYPE_FLOAT:
		var f: float = val as float
		if is_finite(f) and absf(f) <= 9.0e18:
			return int(f)
		return fallback
	if t == TYPE_STRING:
		var s: String = (val as String).strip_edges()
		if s.is_empty():
			return fallback
		var is_neg: bool = false
		var digits: String = s
		if digits.begins_with("-"):
			is_neg = true
			digits = digits.substr(1)
		elif digits.begins_with("+"):
			digits = digits.substr(1)
		if digits.is_empty():
			return fallback
		for i: int in range(digits.length()):
			var ch: int = digits.unicode_at(i)
			if ch < 48 or ch > 57:
				return fallback
		var trimmed: String = digits.lstrip("0")
		if trimmed.is_empty():
			return 0
		if trimmed.length() > MAX_SAFE_INT_STRING_DIGITS:
			return fallback
		var normalized: String = ("-" + trimmed) if is_neg else trimmed
		return SchemasScript.safe_int(normalized, fallback)
	return fallback


static func _safe_record_float(val: Variant, fallback: float) -> float:
	var t: int = typeof(val)
	if t == TYPE_FLOAT:
		var f: float = val as float
		return f if is_finite(f) else fallback
	if t == TYPE_INT:
		return float(val as int)
	if t == TYPE_STRING:
		var s: String = (val as String).strip_edges()
		if s.is_empty() or s.length() > 64 or not s.is_valid_float():
			return fallback
		var e_idx: int = s.find("e")
		if e_idx < 0:
			e_idx = s.find("E")
		if e_idx >= 0:
			var exp_str: String = s.substr(e_idx + 1)
			if exp_str.begins_with("-") or exp_str.begins_with("+"):
				exp_str = exp_str.substr(1)
			var exp_trimmed: String = exp_str.lstrip("0")
			if exp_trimmed.length() > 3:
				return fallback
			if not exp_trimmed.is_empty():
				for i: int in range(exp_trimmed.length()):
					var ch: int = exp_trimmed.unicode_at(i)
					if ch < 48 or ch > 57:
						return fallback
				if exp_trimmed.to_int() > MAX_SAFE_FLOAT_STRING_EXP:
					return fallback
		return SchemasScript.safe_float(s, fallback)
	return fallback


static func _safe_positive_duration(val: float, fallback: float) -> float:
	if not is_finite(val) or val <= 0.0:
		return fallback
	return minf(val, MAX_ACTIVITY_DURATION_SEC)


static func _sanitize_medal_str(val: Variant) -> String:
	var t: int = typeof(val)
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var m: String = String(val).strip_edges().to_lower()
		if MEDAL_RANK.has(m):
			return m
	return "none"


static func _normalize_ram_claimed_variants(claimed_raw: Variant, max_valid_variant: int) -> Array:
	var cap: int = clampi(max_valid_variant, 0, MAX_RECORD_RAM_VARIANT_INDEX)
	var out: Array = []
	if not (claimed_raw is Array):
		return out
	for item: Variant in (claimed_raw as Array):
		var t: int = typeof(item)
		if t == TYPE_INT:
			var iv_i: int = item as int
			if iv_i >= 0 and iv_i <= cap and not out.has(iv_i):
				out.append(iv_i)
		elif t == TYPE_FLOAT:
			var f_item: float = item as float
			if is_finite(f_item) and f_item >= 0.0 and f_item <= float(cap) and f_item == floor(f_item):
				var iv_f: int = int(floor(f_item))
				if iv_f >= 0 and iv_f <= cap and not out.has(iv_f):
					out.append(iv_f)
	return out


func _get_max_variant_index(activity_id: StringName, min_variant_index: int = 0) -> int:
	var spec: Dictionary = get_activity(activity_id)
	var raw_variants: Variant = spec.get("variants", [])
	if raw_variants is Array and not (raw_variants as Array).is_empty():
		return clampi(maxi(min_variant_index, (raw_variants as Array).size() - 1), 0, MAX_RECORD_RAM_VARIANT_INDEX)
	return clampi(maxi(min_variant_index, MAX_RECORD_RAM_VARIANT_INDEX), 0, MAX_RECORD_RAM_VARIANT_INDEX)


func _record_completion_in_gamestate(
	gs: Node,
	activity_id: StringName,
	variant_index: int,
	variant_id: String,
	final_elapsed: float,
	medal: String,
	grit_awarded: int
) -> Dictionary:
	# Strictly JSON-safe primitives only (String, int, float, bool, Array, Dictionary)
	if not ("side_activity_records" in gs):
		return {"is_new_best_time": false, "completions": 1, "first_variant_clear": true}
	var records_var: Variant = gs.get("side_activity_records")
	var records: Dictionary = {}
	if records_var is Dictionary:
		var rec_src: Dictionary = records_var as Dictionary
		records = rec_src.duplicate(true) if rec_src.is_read_only() else rec_src

	var act_key: String = String(activity_id)
	var act_rec: Dictionary = {}
	if records.has(act_key) and records[act_key] is Dictionary:
		var act_src: Dictionary = records[act_key] as Dictionary
		act_rec = act_src.duplicate(true) if act_src.is_read_only() else act_src
	else:
		act_rec = {
			"completions": 0,
			"best_time_sec": -1.0,
			"best_medal": "none",
			"total_grit_earned": 0,
			"ram_claimed_variants": [],
			"variants": {},
		}

	var prev_completions: int = maxi(0, _safe_record_int(act_rec.get("completions", 0), 0))
	var total_completions: int = _saturating_add_nonneg_int(prev_completions, 1)
	act_rec["completions"] = total_completions

	var prev_total_grit: int = maxi(0, _safe_record_int(act_rec.get("total_grit_earned", 0), 0))
	act_rec["total_grit_earned"] = _saturating_add_nonneg_int(prev_total_grit, maxi(0, grit_awarded))

	var prev_best: float = _safe_record_float(act_rec.get("best_time_sec", -1.0), -1.0)
	if prev_best <= 0.0:
		prev_best = -1.0
	var is_new_pb: bool = false
	if is_finite(final_elapsed) and final_elapsed > 0.0 and (prev_best <= 0.0 or final_elapsed < prev_best):
		act_rec["best_time_sec"] = final_elapsed
		is_new_pb = true
	else:
		act_rec["best_time_sec"] = prev_best

	var safe_medal: String = _sanitize_medal_str(medal)
	var prev_medal: String = _sanitize_medal_str(act_rec.get("best_medal", "none"))
	act_rec["best_medal"] = safe_medal if int(MEDAL_RANK[safe_medal]) > int(MEDAL_RANK[prev_medal]) else prev_medal

	var max_valid_variant: int = _get_max_variant_index(activity_id, variant_index)
	var claimed_variants: Array = _normalize_ram_claimed_variants(
		act_rec.get("ram_claimed_variants", []),
		max_valid_variant
	)
	var first_variant_clear: bool = not claimed_variants.has(variant_index)
	if first_variant_clear and variant_index >= 0 and variant_index <= max_valid_variant:
		claimed_variants.append(variant_index)
	act_rec["ram_claimed_variants"] = claimed_variants

	var variants_raw: Variant = act_rec.get("variants", {})
	var variants_map: Dictionary = {}
	if variants_raw is Dictionary:
		var vm_src: Dictionary = variants_raw as Dictionary
		variants_map = vm_src.duplicate(true) if vm_src.is_read_only() else vm_src
	var v_key: String = str(variant_index)
	var v_rec: Dictionary = {}
	if variants_map.has(v_key) and variants_map[v_key] is Dictionary:
		var vr_src: Dictionary = variants_map[v_key] as Dictionary
		v_rec = vr_src.duplicate(true) if vr_src.is_read_only() else vr_src
	else:
		v_rec = {
			"variant_id": variant_id,
			"completions": 0,
			"best_time_sec": -1.0,
			"best_medal": "none",
		}
	v_rec["variant_id"] = variant_id
	var v_prev_completions: int = maxi(0, _safe_record_int(v_rec.get("completions", 0), 0))
	v_rec["completions"] = _saturating_add_nonneg_int(v_prev_completions, 1)
	var v_prev_best: float = _safe_record_float(v_rec.get("best_time_sec", -1.0), -1.0)
	if v_prev_best <= 0.0:
		v_prev_best = -1.0
	if is_finite(final_elapsed) and final_elapsed > 0.0 and (v_prev_best <= 0.0 or final_elapsed < v_prev_best):
		v_rec["best_time_sec"] = final_elapsed
	else:
		v_rec["best_time_sec"] = v_prev_best
	var v_prev_medal: String = _sanitize_medal_str(v_rec.get("best_medal", "none"))
	v_rec["best_medal"] = safe_medal if int(MEDAL_RANK[safe_medal]) > int(MEDAL_RANK[v_prev_medal]) else v_prev_medal
	variants_map[v_key] = v_rec
	act_rec["variants"] = variants_map

	records[act_key] = act_rec
	gs.set("side_activity_records", records)
	return {
		"is_new_best_time": is_new_pb,
		"completions": total_completions,
		"first_variant_clear": first_variant_clear,
	}


func _apply_cryo_drop_resupply(gs: Node) -> void:
	var weapon_specs: Dictionary = SchemasScript.get_default_weapon_specs()
	if gs.has_method(&"set_weapon_ammo"):
		for wid_var: Variant in weapon_specs.keys():
			var wid: StringName = wid_var as StringName
			var wspec: SchemasScript.WeaponSpec = weapon_specs[wid]
			gs.call(&"set_weapon_ammo", wid, wspec.mag_size, wspec.max_reserve)
	if "grenade_count" in gs and "max_grenade_count" in gs:
		gs.set("grenade_count", maxi(0, _safe_record_int(gs.get("max_grenade_count"), 4)))


func _format_objective_text(activity_id: StringName, variant: Dictionary) -> String:
	var safe_rem: float = clampf(time_remaining, 0.0, MAX_ACTIVITY_DURATION_SEC) if is_finite(time_remaining) else 0.0
	match activity_id:
		SchemasScript.SIDE_GRAND_PRIX:
			if active_variant_index == 2:
				return "Locomotive Smash Run: %d / %d PAL roadblocks smashed" % [_progress, _target_count]
			return "%s: Checkpoint %d / %d" % [str(variant.get("name", "Grand Prix")), _progress, _target_count]
		SchemasScript.SIDE_ROOTKIT_RELAY:
			return "Rootkit Relay: %d / %d Blue-Light Callboxes hacked (%.0fs Duo seed)" % [
				relay_progress, _target_count, safe_rem
			]
		SchemasScript.SIDE_SWARM_BOUNTY:
			return "Eliminate %s" % str(variant.get("name", "Swarm Bounty Elite"))
		SchemasScript.SIDE_CRYO_DROP:
			if _cryo_holdout_active:
				return "Hold RCAC Anvil Cryo-Drop (%ds remaining, 3-Star Patrol)" % int(ceil(safe_rem))
			return "Crack RCAC Anvil Cryo-Crate (%ds before extraction)" % int(ceil(safe_rem))
		_:
			return ""


func _pick_sable_dispatch_line(activity_id: StringName) -> String:
	var lines: Array[String] = []
	match activity_id:
		SchemasScript.SIDE_GRAND_PRIX:
			lines = [
				"Sable on 99.9 FM: Boilermaker Grand Prix telemetry is live — burn wet asphalt and beat the PAL clock!",
				"Sable on 99.9 FM: Cyan gates armed across West Lafayette. Keep your foot down and outrun the curve!",
			]
		SchemasScript.SIDE_ROOTKIT_RELAY:
			lines = [
				"Sable on 99.9 FM: Blue-Light Rootkit Relay online — chain all four callboxes before PAL-9000 rotates its 30-second Duo seed!",
				"Sable on 99.9 FM: Four cobalt boxes, thirty seconds per hop. Jack in fast, Boiler-0!",
			]
		SchemasScript.SIDE_SWARM_BOUNTY:
			lines = [
				"Sable on 99.9 FM: Birck prototype broke containment — track the rogue elite and collect the Grit bounty!",
				"Sable on 99.9 FM: High-value autonomous hunter pinged on campus radar. Put it in the scrap bin!",
			]
		SchemasScript.SIDE_CRYO_DROP:
			lines = [
				"Sable on 99.9 FM: RCAC Anvil Hardware Crate just touched down! Crack the cryo-lock and survive 30 seconds of 3-star heat!",
				"Sable on 99.9 FM: Autonomous cargo drone dropped fresh Anvil RAM hardware — grab it before PUPD sweeps the plaza!",
			]
		_:
			lines = [
				"Sable on 99.9 FM: Radio Free Chauncey is live across West Lafayette — stay off AURELIUS's radar!",
			]
	var line_idx: int = posmod(_radio_line_cursor, lines.size())
	_radio_line_cursor = (line_idx + 1) % lines.size()
	return lines[line_idx]


func _broadcast_sable_completion(activity_id: StringName, title: String, medal: String, grit: int) -> void:
	var line: String = "Sable on 99.9 FM: %s cleared (%s medal) — +%d Grit Tokens wired straight to your BoilerBreaker!" % [
		title, medal.to_upper(), grit
	]
	if activity_id == SchemasScript.SIDE_CRYO_DROP:
		line = "Sable on 99.9 FM: Anvil Cryo-Crate secured! +%d Grit Tokens, ammo topped off, and Cyber-RAM overclocked!" % grit
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"set_radio_station"):
		audio.call(&"set_radio_station", RADIO_STATION_SABLE, line)
	else:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"radio_station_changed"):
			bus.emit_signal(&"radio_station_changed", RADIO_STATION_SABLE, line)


func _broadcast_aurelius_provost(line_text: String) -> void:
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"play_aurelius_broadcast"):
		audio.call(&"play_aurelius_broadcast", line_text, "AURELIUS (Chief of Staff)", 2, 5.5)
	else:
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"aurelius_broadcast"):
			bus.emit_signal(&"aurelius_broadcast", "AURELIUS (Chief of Staff)", line_text, 2, 5.5)


func _play_sfx(patch_id: StringName) -> void:
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)


func _play_sfx_3d(patch_id: StringName, world_pos: Vector3) -> void:
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"play_sfx_3d"):
		audio.call(&"play_sfx_3d", patch_id, world_pos)
	elif audio != null and audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)


func _get_live_actor_position() -> Vector3:
	var tree: SceneTree = _get_tree_safe()
	if tree != null:
		var player: Node = tree.get_first_node_in_group(&"player")
		if not _is_node_dead_or_dying(player):
			if player.has_method(&"is_in_vehicle") and bool(player.call(&"is_in_vehicle")):
				if player.has_method(&"get_current_vehicle"):
					var veh: Variant = player.call(&"get_current_vehicle")
					if not _is_node_dead_or_dying(veh) and veh is Node3D and (veh as Node3D).is_inside_tree():
						var vpos: Vector3 = (veh as Node3D).global_position
						if vpos.is_finite():
							return vpos
			if player is Node3D:
				var p3d := player as Node3D
				if p3d.is_inside_tree() and p3d.global_position.is_finite():
					return p3d.global_position
	var gs: Node = _game_state()
	if gs != null and "player_position" in gs:
		var raw_pos: Variant = gs.get("player_position")
		if raw_pos is Vector3 and (raw_pos as Vector3).is_finite():
			return raw_pos as Vector3
	return SchemasScript.POS_HELLO_WALK_START


func _clamp_campus_pos(pos: Vector3) -> Vector3:
	if not pos.is_finite():
		return SchemasScript.POS_HELLO_WALK_START
	var lim: float = SchemasScript.CAMPUS_HALF_EXTENT_M
	return Vector3(
		clampf(pos.x, -lim, lim),
		clampf(pos.y, -20.0, 120.0),
		clampf(pos.z, -lim, lim)
	)


func _sanitize_world_pos(world_pos: Vector3, default_pos: Vector3) -> Vector3:
	var safe_default: Vector3 = _clamp_campus_pos(default_pos) if default_pos.is_finite() else SchemasScript.POS_HELLO_WALK_START
	if not world_pos.is_finite() or world_pos == Vector3.ZERO:
		return safe_default
	return _clamp_campus_pos(world_pos)


func _prune_provost_allies() -> void:
	var alive: Array = []
	for raw_ally: Variant in _provost_ally_nodes:
		if _is_node_dead_or_dying(raw_ally) or not (raw_ally is Node3D):
			continue
		var ally: Node3D = raw_ally as Node3D
		if "is_dead" in ally and bool(ally.get("is_dead")):
			continue
		alive.append(ally)
	_provost_ally_nodes = alive


func _collect_cryo_candidates(root: Variant, out: Array) -> void:
	if _is_node_dead_or_dying(root):
		return
	var node: Node = root as Node
	if node.has_method(&"apply_cryo") and not node.is_in_group(&"destructible"):
		out.append(node)
	for child: Node in node.get_children():
		_collect_cryo_candidates(child, out)
