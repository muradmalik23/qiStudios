class_name LevelAirlockElevator
extends Node3D
## Portal-inspired 3.6m x 3.6m x 4.2m Octagonal Diagnostic Airlock Cab (L01..L12).
## Self-constructing obsidian, braided-copper, and glass atrium chamber transition
## airlock with Jolt-synced static colliders, twin sliding outer/arrival bulkhead doors,
## sweeping HDR Purdue Gold diagnostic scan ring, non-companion cube fizzling, and
## player vitals/status restoration.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

signal airlock_completed(next_level_id: StringName, cab_transform: Transform3D)
signal airlock_unlocked(airlock_id: StringName)
signal diagnostic_scan_started(airlock_id: StringName)

const CAB_WIDTH_M: float = 3.60
const CAB_DEPTH_M: float = 3.60
const CAB_HEIGHT_M: float = 4.20
const DOOR_CLEAR_WIDTH_M: float = 1.90
const DOOR_CLEAR_HEIGHT_M: float = 2.70
const DOOR_SLIDE_OPEN_OFFSET_M: float = 0.98
const DOOR_SLIDE_SPEED_PER_SEC: float = 2.65
const DOOR_PASSABLE_RATIO: float = 0.65

const RING_REST_Y: float = 2.10
const RING_MIN_Y: float = 0.35
const RING_MAX_Y: float = 3.65

const COLOR_LOCKED_CRIMSON: Color = Color(0.76, 0.14, 0.18, 1.0)
const COLOR_UNLOCKED_GOLD: Color = Color(1.0, 0.74, 0.14, 1.0)
const COLOR_RING_GOLD: Color = Color(1.0, 0.76, 0.20, 1.0)
const COLOR_OBSIDIAN_SHELL: Color = Color(0.055, 0.062, 0.078, 1.0)
const COLOR_BRAIDED_COPPER: Color = Color(0.78, 0.48, 0.24, 1.0)

@export var airlock_id: StringName = &"AIRLOCK_01"
@export var next_level_id: StringName = &"L02"
@export var starts_unlocked: bool = false
@export var is_arrival_airlock: bool = false
@export var scan_duration_sec: float = 1.8
@export var min_restore_hp: float = 75.0
@export var auto_trigger_on_player_enter: bool = true

var _cab_shell_body: StaticBody3D = null
var _cab_shell_mesh: MeshInstance3D = null
var _cab_glass_mesh: MeshInstance3D = null

var _outer_door_left: MeshInstance3D = null
var _outer_door_right: MeshInstance3D = null
var _outer_door_blocker_body: StaticBody3D = null
var _outer_door_blocker_shape: CollisionShape3D = null

var _inner_door_left: MeshInstance3D = null
var _inner_door_right: MeshInstance3D = null
var _inner_door_blocker_body: StaticBody3D = null
var _inner_door_blocker_shape: CollisionShape3D = null

var _diagnostic_ring_pivot: Node3D = null
var _diagnostic_ring_mesh: MeshInstance3D = null
var _diagnostic_ring_light: OmniLight3D = null

var _status_strip_mesh: MeshInstance3D = null
var _cab_ambient_light: OmniLight3D = null

var _cab_interior_area: Area3D = null
var _cab_interior_shape: CollisionShape3D = null

var _interior_console_area: Area3D = null
var _interior_console_shape: CollisionShape3D = null
var _interior_console_mesh: MeshInstance3D = null

var _obsidian_mat: StandardMaterial3D = null
var _copper_mat: StandardMaterial3D = null
var _status_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null

var _is_powered: bool = false
var _is_unlocked: bool = false
var _is_scanning: bool = false
var _is_completed: bool = false

var _outer_doors_target_open: bool = false
var _inner_doors_target_open: bool = false
var _outer_open_ratio: float = 0.0
var _inner_open_ratio: float = 0.0

var _ready_executed: bool = false
var _has_pre_ready_lock_override: bool = false
var _has_pre_ready_outer_override: bool = false
var _has_pre_ready_inner_override: bool = false

var _scan_elapsed: float = 0.0
var _scan_player_ref: WeakRef = null
var _overlapping_players: Array[WeakRef] = []


func _ready() -> void:
	set_notify_transform(true)
	if not is_in_group(&"airlock_elevators"):
		add_to_group(&"airlock_elevators")
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")

	_ensure_instance_materials()
	_ensure_hierarchy_and_geometry()
	_connect_interior_signals()

	if not _has_pre_ready_lock_override:
		if starts_unlocked:
			_is_unlocked = true
			_is_powered = true
		else:
			_is_unlocked = false
			_is_powered = false

	if not _has_pre_ready_outer_override:
		if _is_unlocked and not is_arrival_airlock:
			_outer_doors_target_open = true
			_outer_open_ratio = 1.0 if starts_unlocked else _outer_open_ratio
		else:
			_outer_doors_target_open = false
			_outer_open_ratio = 0.0

	if not _has_pre_ready_inner_override:
		_inner_doors_target_open = false
		_inner_open_ratio = 0.0

	_ready_executed = true

	_apply_door_positions_and_blockers()
	_update_status_visuals()
	_update_diagnostic_ring_visuals(0.0)
	_refresh_console_prompt_meta()
	sync_jolt_transforms()
	call_deferred(&"sync_jolt_transforms")


func _exit_tree() -> void:
	if is_instance_valid(_cab_interior_area) and _cab_interior_area is Area3D:
		if _cab_interior_area.body_entered.is_connected(_on_cab_interior_body_entered):
			_cab_interior_area.body_entered.disconnect(_on_cab_interior_body_entered)
		if _cab_interior_area.body_exited.is_connected(_on_cab_interior_body_exited):
			_cab_interior_area.body_exited.disconnect(_on_cab_interior_body_exited)
	if is_instance_valid(_interior_console_area) and _interior_console_area is Area3D:
		if _interior_console_area.has_meta(&"damage_owner"):
			_interior_console_area.remove_meta(&"damage_owner")
	_scan_player_ref = null
	_overlapping_players.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		if is_inside_tree():
			sync_jolt_transforms()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 60.0)

	var target_outer: float = 1.0 if _outer_doors_target_open else 0.0
	var target_inner: float = 1.0 if _inner_doors_target_open else 0.0
	var doors_changed: bool = false

	if not is_equal_approx(_outer_open_ratio, target_outer):
		_outer_open_ratio = move_toward(_outer_open_ratio, target_outer, DOOR_SLIDE_SPEED_PER_SEC * dt)
		doors_changed = true

	if not is_equal_approx(_inner_open_ratio, target_inner):
		_inner_open_ratio = move_toward(_inner_open_ratio, target_inner, DOOR_SLIDE_SPEED_PER_SEC * dt)
		doors_changed = true

	if doors_changed:
		_apply_door_positions_and_blockers()

	if _is_scanning:
		_scan_elapsed += dt
		var eff_duration: float = maxf(0.0, scan_duration_sec) if is_finite(scan_duration_sec) else 1.8
		if eff_duration <= 0.0 or _scan_elapsed >= eff_duration:
			_complete_diagnostic_cycle()
		else:
			var progress: float = clampf(_scan_elapsed / eff_duration, 0.0, 1.0)
			_update_diagnostic_ring_visuals(progress)
			if is_instance_valid(_diagnostic_ring_pivot) and _diagnostic_ring_pivot is Node3D:
				_diagnostic_ring_pivot.rotate_y(dt * 1.65)
	else:
		if is_instance_valid(_diagnostic_ring_pivot) and _diagnostic_ring_pivot is Node3D:
			if not is_equal_approx(_diagnostic_ring_pivot.position.y, RING_REST_Y):
				_diagnostic_ring_pivot.position.y = move_toward(
					_diagnostic_ring_pivot.position.y,
					RING_REST_Y,
					2.4 * dt
				)


# ==============================================================================
# Jolt Physics Transform Synchronization
# ==============================================================================

func sync_jolt_transforms() -> void:
	if not is_inside_tree():
		return

	var static_bodies: Array[StaticBody3D] = [
		_cab_shell_body,
		_outer_door_blocker_body,
		_inner_door_blocker_body,
	]
	for body: StaticBody3D in static_bodies:
		if is_instance_valid(body) and body is StaticBody3D and body.is_inside_tree():
			var xform: Transform3D = body.global_transform
			if xform.origin.is_finite() and xform.basis.is_finite():
				var rid: RID = body.get_rid()
				if rid.is_valid():
					PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xform)

	var trigger_areas: Array[Area3D] = [
		_cab_interior_area,
		_interior_console_area,
	]
	for area: Area3D in trigger_areas:
		if is_instance_valid(area) and area is Area3D and area.is_inside_tree():
			var axform: Transform3D = area.global_transform
			if axform.origin.is_finite() and axform.basis.is_finite():
				var arid: RID = area.get_rid()
				if arid.is_valid():
					PhysicsServer3D.area_set_transform(arid, axform)


# ==============================================================================
# Public Power, Lock, Door & Diagnostic Scan API
# ==============================================================================

func set_powered(active: bool) -> void:
	if not _ready_executed:
		_has_pre_ready_lock_override = true
	_is_powered = active
	if active:
		unlock()
	elif not starts_unlocked and not _is_scanning and not _is_completed:
		lock()


func unlock() -> bool:
	if not _ready_executed:
		_has_pre_ready_lock_override = true
	var was_unlocked: bool = _is_unlocked
	_is_unlocked = true
	_update_status_visuals()
	_update_diagnostic_ring_visuals(0.0)
	_refresh_console_prompt_meta()

	if not is_arrival_airlock and not _is_scanning and not _is_completed:
		open_outer_doors()

	if not was_unlocked:
		airlock_unlocked.emit(airlock_id)

	if auto_trigger_on_player_enter and not is_arrival_airlock and not _is_scanning and not _is_completed:
		var overlapping_player: Node = _find_overlapping_player_in_cab()
		if is_instance_valid(overlapping_player) and overlapping_player is Node:
			begin_diagnostic_cycle(overlapping_player)

	return true


func lock() -> void:
	if _is_scanning or _is_completed:
		return
	if not _ready_executed:
		_has_pre_ready_lock_override = true
	_is_unlocked = false
	_is_powered = false
	close_outer_doors()
	_update_status_visuals()
	_update_diagnostic_ring_visuals(0.0)
	_refresh_console_prompt_meta()


func open_arrival_doors() -> void:
	if not _ready_executed:
		_has_pre_ready_inner_override = true
	_inner_doors_target_open = true
	_apply_door_positions_and_blockers()
	_set_status_strip_gold(true)
	_refresh_console_prompt_meta()
	_play_sfx(&"sfx_brightspace_chime")
	sync_jolt_transforms()


func close_arrival_doors() -> void:
	if not _ready_executed:
		_has_pre_ready_inner_override = true
	_inner_doors_target_open = false
	_apply_door_positions_and_blockers()
	_update_status_visuals()
	_refresh_console_prompt_meta()
	sync_jolt_transforms()


func open_outer_doors() -> void:
	if not _ready_executed:
		_has_pre_ready_outer_override = true
	_outer_doors_target_open = true
	_apply_door_positions_and_blockers()
	sync_jolt_transforms()


func close_outer_doors() -> void:
	if not _ready_executed:
		_has_pre_ready_outer_override = true
	_outer_doors_target_open = false
	_apply_door_positions_and_blockers()
	sync_jolt_transforms()


func begin_diagnostic_cycle(player: Node = null) -> bool:
	if is_arrival_airlock or not _is_unlocked or _is_scanning or _is_completed:
		return false

	var target_player: Node = _resolve_player_node(player)
	if is_instance_valid(target_player) and target_player is Node:
		_scan_player_ref = weakref(target_player)
	else:
		_scan_player_ref = null

	# Step 1: Seal outer bulkhead doors and fizzle/eject any non-companion FaradayCube.
	close_outer_doors()
	_sanitize_non_companion_cubes(target_player)

	# Step 2: Activate sweeping HDR Purdue Gold diagnostic scan ring.
	_is_scanning = true
	_scan_elapsed = 0.0
	_update_diagnostic_ring_visuals(0.0)
	_refresh_console_prompt_meta()
	_play_sfx(&"sfx_hack_visor")
	diagnostic_scan_started.emit(airlock_id)

	var eff_duration: float = maxf(0.0, scan_duration_sec) if is_finite(scan_duration_sec) else 1.8
	if eff_duration <= 0.0:
		_complete_diagnostic_cycle()

	return true


func interact(player: Node = null) -> bool:
	if _is_unlocked and not is_arrival_airlock and not _is_scanning and not _is_completed:
		return begin_diagnostic_cycle(player)
	_play_sfx(&"hack_error")
	return false


func get_interaction_prompt() -> String:
	var id_label: String = String(airlock_id)
	var next_label: String = String(next_level_id)
	if is_arrival_airlock:
		return "AIRLOCK %s · ARRIVAL CHAMBER CLEAR" % id_label
	if _is_completed:
		return "AIRLOCK %s · TRANSIT COMPLETE · %s" % [id_label, next_label]
	if _is_scanning:
		return "AIRLOCK %s · DIAGNOSTIC SCAN IN PROGRESS" % id_label
	if _is_unlocked:
		return "AIRLOCK %s · INITIATE DIAGNOSTIC SCAN · %s" % [id_label, next_label]
	return "AIRLOCK %s · LOCKED · SOLVE CHAMBER CIRCUIT" % id_label


func is_powered() -> bool:
	return _is_powered


func is_unlocked() -> bool:
	return _is_unlocked


func is_scanning() -> bool:
	return _is_scanning


func is_completed() -> bool:
	return _is_completed


func get_cab_transform() -> Transform3D:
	var raw_xform: Transform3D = global_transform if is_inside_tree() else transform
	if raw_xform.origin.is_finite() and raw_xform.basis.is_finite():
		return raw_xform
	return Transform3D.IDENTITY


# ==============================================================================
# Internal Scan Completion, Vitals Restoration & Cube Sanitization
# ==============================================================================

func _complete_diagnostic_cycle() -> void:
	if _is_completed:
		return
	_is_scanning = false
	_is_completed = true

	if is_instance_valid(_diagnostic_ring_pivot) and _diagnostic_ring_pivot is Node3D:
		_diagnostic_ring_pivot.position = Vector3(0.0, RING_MIN_Y, 0.0)
	_update_diagnostic_ring_visuals(1.0)
	_refresh_console_prompt_meta()

	var target_player: Node = null
	if _scan_player_ref != null:
		var ref_val: Variant = _scan_player_ref.get_ref()
		if is_instance_valid(ref_val) and ref_val is Node:
			target_player = ref_val as Node
	if target_player == null:
		target_player = _resolve_player_node(null)

	# Step 3: Restore player HP >= min_restore_hp and clear EMP & Cryo status effects.
	_restore_player_vitals_and_clear_status(target_player)

	# Step 4: Play completion chime and emit airlock_completed.
	_play_sfx(&"sfx_mission_complete")
	airlock_completed.emit(next_level_id, get_cab_transform())


func _restore_player_vitals_and_clear_status(target_player: Node) -> void:
	var safe_min_hp: float = maxf(0.0, min_restore_hp) if is_finite(min_restore_hp) else 75.0

	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if is_instance_valid(gs) and gs is Node:
			var raw_gs_hp: Variant = gs.get(&"hp")
			var cur_gs_hp: float = SchemasScript.safe_float(raw_gs_hp, 0.0)
			if cur_gs_hp < safe_min_hp:
				var restored_gs_hp: float = maxf(cur_gs_hp, safe_min_hp)
				if gs.has_method(&"set_health"):
					gs.call(&"set_health", restored_gs_hp)
				elif "hp" in gs:
					gs.set(&"hp", restored_gs_hp)

	if not (is_instance_valid(target_player) and target_player is Node):
		return

	if not target_player.has_method(&"_local_hp") and "_local_hp" in target_player:
		var raw_local_hp: Variant = target_player.get(&"_local_hp")
		var cur_local_hp: float = SchemasScript.safe_float(raw_local_hp, 0.0)
		target_player.set(&"_local_hp", maxf(cur_local_hp, safe_min_hp))

	if not target_player.has_method(&"hp") and "hp" in target_player:
		var raw_p_hp: Variant = target_player.get(&"hp")
		var cur_p_hp: float = SchemasScript.safe_float(raw_p_hp, 0.0)
		target_player.set(&"hp", maxf(cur_p_hp, safe_min_hp))

	if target_player.has_method(&"clear_status_effects"):
		target_player.call(&"clear_status_effects")

	if not target_player.has_method(&"_emp_timer") and "_emp_timer" in target_player:
		target_player.set(&"_emp_timer", 0.0)
	if not target_player.has_method(&"_cryo_stacks") and "_cryo_stacks" in target_player:
		target_player.set(&"_cryo_stacks", 0.0)
	if not target_player.has_method(&"_cryo_decay_delay") and "_cryo_decay_delay" in target_player:
		target_player.set(&"_cryo_decay_delay", 0.0)


func _sanitize_non_companion_cubes(target_player: Node) -> void:
	var candidates: Array[Node] = []
	var player_held_prop: Node = _resolve_player_held_prop(target_player)
	if is_instance_valid(player_held_prop) and player_held_prop is Node:
		candidates.append(player_held_prop)

	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var cube_groups: Array[StringName] = [&"faraday_cubes", &"puzzle_cubes"]
			for grp: StringName in cube_groups:
				for grp_node: Node in tree.get_nodes_in_group(grp):
					if not (is_instance_valid(grp_node) and grp_node is Node):
						continue
					if candidates.has(grp_node):
						continue
					if _is_cube_held_or_inside_cab(grp_node):
						candidates.append(grp_node)

	for cube: Node in candidates:
		if not (is_instance_valid(cube) and cube is Node):
			continue
		if not _is_puzzle_cube_node(cube):
			continue
		var ctype: StringName = _get_cube_type(cube)
		if ctype == &"companion_boiler":
			continue

		var should_drop_from_player: bool = (
			cube == player_held_prop
			or (player_held_prop == null and _is_cube_currently_carried(cube))
		)
		if should_drop_from_player and is_instance_valid(target_player) and target_player is Node:
			if target_player.has_method(&"drop_prop"):
				target_player.call(&"drop_prop", 0.0)
			elif target_player.has_method(&"drop_carried_object"):
				target_player.call(&"drop_carried_object")
			elif target_player.has_method(&"release_carried_prop"):
				target_player.call(&"release_carried_prop")
			elif target_player.has_method(&"drop_held_object"):
				target_player.call(&"drop_held_object")
			if cube == player_held_prop:
				player_held_prop = null

		if is_instance_valid(cube) and cube is Node and _is_cube_currently_carried(cube):
			if cube.has_method(&"drop"):
				cube.call(&"drop")
			elif cube.has_method(&"release"):
				cube.call(&"release")

		if is_instance_valid(cube) and cube is Node:
			if cube.has_method(&"fizzle"):
				cube.call(&"fizzle")
			elif cube.has_method(&"vaporize_and_respawn"):
				cube.call(&"vaporize_and_respawn")
			elif cube is Node3D:
				_eject_node_outside_entrance(cube as Node3D)


func _resolve_player_held_prop(target_player: Node) -> Node:
	if not (is_instance_valid(target_player) and target_player is Node):
		return null

	var getter_names: Array[StringName] = [
		&"get_carried_prop",
		&"get_held_object",
		&"get_carried_object",
		&"get_held_prop",
	]
	for m_name: StringName in getter_names:
		if target_player.has_method(m_name):
			var held_val: Variant = target_player.call(m_name)
			if typeof(held_val) != TYPE_CALLABLE and is_instance_valid(held_val) and held_val is Node:
				return held_val as Node

	var prop_names: Array[StringName] = [
		&"carried_object",
		&"held_prop",
		&"carried_prop",
		&"held_object",
		&"_carried_prop",
	]
	for p_name: StringName in prop_names:
		if not target_player.has_method(p_name) and String(p_name) in target_player:
			var prop_val: Variant = target_player.get(p_name)
			if typeof(prop_val) != TYPE_CALLABLE and is_instance_valid(prop_val) and prop_val is Node:
				return prop_val as Node

	return null


func _is_puzzle_cube_node(node: Node) -> bool:
	if not (is_instance_valid(node) and node is Node):
		return false
	if node.is_in_group(&"faraday_cubes") or node.is_in_group(&"puzzle_cubes"):
		return true
	if (
		node.has_method(&"get_cube_variant")
		or node.has_method(&"get_cube_type")
		or node.has_method(&"vaporize_and_respawn")
		or node.has_method(&"fizzle")
	):
		return true
	if node.has_meta(&"cube_variant") or node.has_meta(&"cube_type"):
		return true
	if (
		(not node.has_method(&"cube_variant") and "cube_variant" in node)
		or (not node.has_method(&"cube_type") and "cube_type" in node)
	):
		return true
	return false


func _get_cube_type(cube: Node) -> StringName:
	if not (is_instance_valid(cube) and cube is Node):
		return &""

	if cube.has_method(&"get_cube_variant"):
		var v_var: Variant = cube.call(&"get_cube_variant")
		if not (v_var is Callable):
			var sn_var: StringName = SchemasScript.safe_string_name(v_var, &"", true)
			if sn_var != &"":
				return sn_var

	if cube.has_method(&"get_cube_type"):
		var v_type: Variant = cube.call(&"get_cube_type")
		if not (v_type is Callable):
			var sn_type: StringName = SchemasScript.safe_string_name(v_type, &"", true)
			if sn_type != &"":
				return sn_type

	if not cube.has_method(&"cube_variant") and "cube_variant" in cube:
		var prop_var: Variant = cube.get(&"cube_variant")
		if not (prop_var is Callable):
			var sn_pvar: StringName = SchemasScript.safe_string_name(prop_var, &"", true)
			if sn_pvar != &"":
				return sn_pvar

	if not cube.has_method(&"cube_type") and "cube_type" in cube:
		var prop_ct: Variant = cube.get(&"cube_type")
		if not (prop_ct is Callable):
			var sn_pct: StringName = SchemasScript.safe_string_name(prop_ct, &"", true)
			if sn_pct != &"":
				return sn_pct

	if cube.has_meta(&"cube_variant"):
		var meta_var: Variant = cube.get_meta(&"cube_variant")
		if not (meta_var is Callable):
			var sn_mvar: StringName = SchemasScript.safe_string_name(meta_var, &"", true)
			if sn_mvar != &"":
				return sn_mvar

	if cube.has_meta(&"cube_type"):
		var meta_ct: Variant = cube.get_meta(&"cube_type")
		if not (meta_ct is Callable):
			var sn_mct: StringName = SchemasScript.safe_string_name(meta_ct, &"", true)
			if sn_mct != &"":
				return sn_mct

	return &""


func _is_cube_currently_carried(cube: Node) -> bool:
	if not (is_instance_valid(cube) and cube is Node):
		return false

	var method_keys: Array[StringName] = [
		&"is_carried",
		&"is_being_carried",
		&"is_held",
	]
	for m_key: StringName in method_keys:
		if cube.has_method(m_key):
			var call_v: Variant = cube.call(m_key)
			if call_v is bool and (call_v as bool):
				return true

	var prop_keys: Array[StringName] = [
		&"is_carried",
		&"is_held",
		&"_is_carried",
	]
	for p_key: StringName in prop_keys:
		if not cube.has_method(p_key) and String(p_key) in cube:
			var raw_v: Variant = cube.get(p_key)
			if raw_v is bool and (raw_v as bool):
				return true

	return false


func _is_cube_held_or_inside_cab(cube: Node) -> bool:
	if not (is_instance_valid(cube) and cube is Node):
		return false
	if _is_cube_currently_carried(cube):
		return true
	if cube is Node3D:
		var cube_3d: Node3D = cube as Node3D
		if cube_3d.is_inside_tree() and is_inside_tree():
			var wpos: Vector3 = cube_3d.global_position
			if wpos.is_finite():
				var local_pos: Vector3 = to_local(wpos)
				if (
					local_pos.is_finite()
					and absf(local_pos.x) <= 1.65
					and local_pos.y >= -0.25
					and local_pos.y <= 4.05
					and absf(local_pos.z) <= 1.65
				):
					return true
	return false


func _eject_node_outside_entrance(prop: Node3D) -> void:
	if not (is_instance_valid(prop) and prop is Node3D):
		return
	var eject_pos: Vector3 = get_cab_transform() * Vector3(0.0, 0.6, -2.5)
	if not eject_pos.is_finite():
		return
	if prop.is_inside_tree():
		prop.global_position = eject_pos
		if prop is RigidBody3D:
			var rb: RigidBody3D = prop as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			var rid: RID = rb.get_rid()
			if rid.is_valid():
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, rb.global_transform)
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	else:
		prop.position = eject_pos


# ==============================================================================
# Trigger Callbacks & Player Resolution
# ==============================================================================

func _connect_interior_signals() -> void:
	if not (is_instance_valid(_cab_interior_area) and _cab_interior_area is Area3D):
		return
	if not _cab_interior_area.body_entered.is_connected(_on_cab_interior_body_entered):
		_cab_interior_area.body_entered.connect(_on_cab_interior_body_entered)
	if not _cab_interior_area.body_exited.is_connected(_on_cab_interior_body_exited):
		_cab_interior_area.body_exited.connect(_on_cab_interior_body_exited)


func _on_cab_interior_body_entered(body: Node3D) -> void:
	if not _is_player_body(body):
		return
	_remember_overlapping_player(body)
	if auto_trigger_on_player_enter and _is_unlocked and not is_arrival_airlock and not _is_scanning and not _is_completed:
		begin_diagnostic_cycle(body)


func _on_cab_interior_body_exited(body: Node3D) -> void:
	if not (is_instance_valid(body) and body is Node):
		return
	for i: int in range(_overlapping_players.size() - 1, -1, -1):
		var ref_item: WeakRef = _overlapping_players[i]
		var obj: Variant = ref_item.get_ref() if ref_item != null else null
		if not (is_instance_valid(obj) and obj is Node) or obj == body:
			_overlapping_players.remove_at(i)


func _remember_overlapping_player(player_node: Node) -> void:
	if not (is_instance_valid(player_node) and player_node is Node):
		return
	for i: int in range(_overlapping_players.size() - 1, -1, -1):
		var ref_item: WeakRef = _overlapping_players[i]
		var obj: Variant = ref_item.get_ref() if ref_item != null else null
		if not (is_instance_valid(obj) and obj is Node):
			_overlapping_players.remove_at(i)
		elif obj == player_node:
			return
	_overlapping_players.append(weakref(player_node))


func _find_overlapping_player_in_cab() -> Node:
	if is_instance_valid(_cab_interior_area) and _cab_interior_area is Area3D and _cab_interior_area.is_inside_tree():
		if _cab_interior_area.monitoring:
			var bodies: Array[Node3D] = _cab_interior_area.get_overlapping_bodies()
			for b: Node3D in bodies:
				if _is_player_body(b):
					return b

	for i: int in range(_overlapping_players.size() - 1, -1, -1):
		var ref_item: WeakRef = _overlapping_players[i]
		var obj: Variant = ref_item.get_ref() if ref_item != null else null
		if is_instance_valid(obj) and obj is Node:
			return obj as Node
		_overlapping_players.remove_at(i)

	return null


func _is_player_body(body: Node) -> bool:
	if not (is_instance_valid(body) and body is Node):
		return false
	if body.is_in_group(&"player"):
		return true
	if body is CharacterBody3D:
		if body.has_method(&"apply_damage") or ("_local_hp" in body):
			return true
	return false


func _resolve_player_node(candidate: Node) -> Node:
	if is_instance_valid(candidate) and candidate is Node:
		return candidate
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var p: Node = tree.get_first_node_in_group(&"player")
			if is_instance_valid(p) and p is Node:
				return p
	return null


# ==============================================================================
# Door Animation, Blockers, Lighting & Audio Helpers
# ==============================================================================

func _apply_door_positions_and_blockers() -> void:
	var outer_offset: float = clampf(_outer_open_ratio, 0.0, 1.0) * DOOR_SLIDE_OPEN_OFFSET_M
	if is_instance_valid(_outer_door_left) and _outer_door_left is Node3D:
		_outer_door_left.position = Vector3(-outer_offset, 0.0, -1.70)
	if is_instance_valid(_outer_door_right) and _outer_door_right is Node3D:
		_outer_door_right.position = Vector3(outer_offset, 0.0, -1.70)

	var outer_passable: bool = _outer_doors_target_open or (_outer_open_ratio >= DOOR_PASSABLE_RATIO and _outer_doors_target_open)
	if is_instance_valid(_outer_door_blocker_shape) and _outer_door_blocker_shape is CollisionShape3D:
		_outer_door_blocker_shape.disabled = outer_passable
	if is_instance_valid(_outer_door_blocker_body) and _outer_door_blocker_body is StaticBody3D:
		if outer_passable:
			PhysicsLayersScript.apply(_outer_door_blocker_body, 0, 0)
		else:
			PhysicsLayersScript.configure_static(_outer_door_blocker_body)

	var inner_offset: float = clampf(_inner_open_ratio, 0.0, 1.0) * DOOR_SLIDE_OPEN_OFFSET_M
	if is_instance_valid(_inner_door_left) and _inner_door_left is Node3D:
		_inner_door_left.position = Vector3(-inner_offset, 0.0, 1.70)
	if is_instance_valid(_inner_door_right) and _inner_door_right is Node3D:
		_inner_door_right.position = Vector3(inner_offset, 0.0, 1.70)

	var inner_passable: bool = _inner_doors_target_open or (_inner_open_ratio >= DOOR_PASSABLE_RATIO and _inner_doors_target_open)
	if is_instance_valid(_inner_door_blocker_shape) and _inner_door_blocker_shape is CollisionShape3D:
		_inner_door_blocker_shape.disabled = inner_passable
	if is_instance_valid(_inner_door_blocker_body) and _inner_door_blocker_body is StaticBody3D:
		if inner_passable:
			PhysicsLayersScript.apply(_inner_door_blocker_body, 0, 0)
		else:
			PhysicsLayersScript.configure_static(_inner_door_blocker_body)


func _update_status_visuals() -> void:
	var show_gold: bool = _is_unlocked or _inner_doors_target_open
	_set_status_strip_gold(show_gold)


func _set_status_strip_gold(gold_active: bool) -> void:
	if _status_mat == null:
		return
	if gold_active:
		_status_mat.albedo_color = COLOR_UNLOCKED_GOLD
		_status_mat.emission = COLOR_UNLOCKED_GOLD
		_status_mat.emission_energy_multiplier = 2.8
	else:
		_status_mat.albedo_color = COLOR_LOCKED_CRIMSON
		_status_mat.emission = COLOR_LOCKED_CRIMSON
		_status_mat.emission_energy_multiplier = 0.55


func _update_diagnostic_ring_visuals(scan_progress: float) -> void:
	var safe_p: float = clampf(scan_progress, 0.0, 1.0) if is_finite(scan_progress) else 0.0

	if _is_scanning:
		var tri_wave: float = 1.0 - absf(2.0 * safe_p - 1.0)
		var smooth_wave: float = tri_wave * tri_wave * (3.0 - 2.0 * tri_wave)
		var ring_y: float = lerpf(RING_MIN_Y, RING_MAX_Y, smooth_wave)
		if is_instance_valid(_diagnostic_ring_pivot) and _diagnostic_ring_pivot is Node3D:
			_diagnostic_ring_pivot.position = Vector3(0.0, ring_y, 0.0)
		if _ring_mat != null:
			_ring_mat.albedo_color = COLOR_RING_GOLD
			_ring_mat.emission = COLOR_RING_GOLD
			_ring_mat.emission_energy_multiplier = 4.2
		if is_instance_valid(_diagnostic_ring_light) and _diagnostic_ring_light is OmniLight3D:
			_diagnostic_ring_light.light_color = COLOR_RING_GOLD
			_diagnostic_ring_light.light_energy = 3.4
	elif _is_completed:
		if _ring_mat != null:
			_ring_mat.albedo_color = COLOR_RING_GOLD
			_ring_mat.emission = COLOR_RING_GOLD
			_ring_mat.emission_energy_multiplier = 2.6
		if is_instance_valid(_diagnostic_ring_light) and _diagnostic_ring_light is OmniLight3D:
			_diagnostic_ring_light.light_color = COLOR_RING_GOLD
			_diagnostic_ring_light.light_energy = 1.65
	elif _is_unlocked:
		if _ring_mat != null:
			_ring_mat.albedo_color = COLOR_RING_GOLD
			_ring_mat.emission = COLOR_RING_GOLD
			_ring_mat.emission_energy_multiplier = 1.55
		if is_instance_valid(_diagnostic_ring_light) and _diagnostic_ring_light is OmniLight3D:
			_diagnostic_ring_light.light_color = COLOR_RING_GOLD
			_diagnostic_ring_light.light_energy = 1.05
	else:
		if _ring_mat != null:
			_ring_mat.albedo_color = Color(0.85, 0.64, 0.22, 1.0)
			_ring_mat.emission = COLOR_RING_GOLD
			_ring_mat.emission_energy_multiplier = 0.65
		if is_instance_valid(_diagnostic_ring_light) and _diagnostic_ring_light is OmniLight3D:
			_diagnostic_ring_light.light_color = COLOR_RING_GOLD
			_diagnostic_ring_light.light_energy = 0.45


func _refresh_console_prompt_meta() -> void:
	var prompt: String = get_interaction_prompt()
	set_meta(&"interaction_label", prompt)
	if is_instance_valid(_interior_console_area) and _interior_console_area is Area3D:
		_interior_console_area.set_meta(&"interaction_label", prompt)


func _play_sfx(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var audio_synth: Node = get_node_or_null("/root/AudioSynthesizer")
	if is_instance_valid(audio_synth) and audio_synth is Node and audio_synth.has_method(&"play_sfx"):
		audio_synth.call(&"play_sfx", patch_id)


# ==============================================================================
# Procedural Octagonal Cab Construction (Idempotent)
# ==============================================================================

func _ensure_instance_materials() -> void:
	if _obsidian_mat == null:
		_obsidian_mat = StandardMaterial3D.new()
		_obsidian_mat.vertex_color_use_as_albedo = false
		_obsidian_mat.albedo_color = COLOR_OBSIDIAN_SHELL
		_obsidian_mat.metallic = 0.84
		_obsidian_mat.roughness = 0.24
		_obsidian_mat.metallic_specular = 0.62
		_obsidian_mat.clearcoat_enabled = true
		_obsidian_mat.clearcoat = 0.48
		_obsidian_mat.clearcoat_roughness = 0.16

	if _copper_mat == null:
		_copper_mat = StandardMaterial3D.new()
		_copper_mat.vertex_color_use_as_albedo = false
		_copper_mat.albedo_color = COLOR_BRAIDED_COPPER
		_copper_mat.metallic = 0.92
		_copper_mat.roughness = 0.26
		_copper_mat.metallic_specular = 0.68
		_copper_mat.clearcoat_enabled = true
		_copper_mat.clearcoat = 0.30
		_copper_mat.clearcoat_roughness = 0.18

	if _status_mat == null:
		_status_mat = StandardMaterial3D.new()
		_status_mat.vertex_color_use_as_albedo = false
		_status_mat.albedo_color = COLOR_LOCKED_CRIMSON
		_status_mat.metallic = 0.18
		_status_mat.roughness = 0.22
		_status_mat.emission_enabled = true
		_status_mat.emission = COLOR_LOCKED_CRIMSON
		_status_mat.emission_energy_multiplier = 0.55

	if _ring_mat == null:
		_ring_mat = StandardMaterial3D.new()
		_ring_mat.vertex_color_use_as_albedo = false
		_ring_mat.albedo_color = COLOR_RING_GOLD
		_ring_mat.metallic = 0.35
		_ring_mat.roughness = 0.18
		_ring_mat.emission_enabled = true
		_ring_mat.emission = COLOR_RING_GOLD
		_ring_mat.emission_energy_multiplier = 1.45


func _ensure_hierarchy_and_geometry() -> void:
	# 1. CabShellBody: Walkable octagonal floor, ceiling crown, 6 glass-atrium facets, and -Z/+Z frames.
	_cab_shell_body = get_node_or_null("CabShellBody") as StaticBody3D
	if _cab_shell_body == null:
		_cab_shell_body = StaticBody3D.new()
		_cab_shell_body.name = "CabShellBody"
		add_child(_cab_shell_body)
	PhysicsLayersScript.configure_static(_cab_shell_body)

	_ensure_cab_shell_colliders(_cab_shell_body)

	_cab_shell_mesh = _cab_shell_body.get_node_or_null("CabShellMesh") as MeshInstance3D
	if _cab_shell_mesh == null:
		_cab_shell_mesh = MeshInstance3D.new()
		_cab_shell_mesh.name = "CabShellMesh"
		_cab_shell_body.add_child(_cab_shell_mesh)
	if _cab_shell_mesh.mesh == null:
		_cab_shell_mesh.mesh = _build_cab_shell_mesh()

	_cab_glass_mesh = _cab_shell_body.get_node_or_null("CabGlassMesh") as MeshInstance3D
	if _cab_glass_mesh == null:
		_cab_glass_mesh = MeshInstance3D.new()
		_cab_glass_mesh.name = "CabGlassMesh"
		_cab_glass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cab_shell_body.add_child(_cab_glass_mesh)
	if _cab_glass_mesh.mesh == null:
		_cab_glass_mesh.mesh = _build_cab_glass_mesh()

	# 2. Outer (-Z) Twin Sliding Bulkhead Doors & Blocker Body.
	var shared_left_leaf_mesh: ArrayMesh = _build_door_leaf_mesh(true)
	var shared_right_leaf_mesh: ArrayMesh = _build_door_leaf_mesh(false)

	_outer_door_left = get_node_or_null("OuterDoorLeft") as MeshInstance3D
	if _outer_door_left == null:
		_outer_door_left = MeshInstance3D.new()
		_outer_door_left.name = "OuterDoorLeft"
		_outer_door_left.position = Vector3(0.0, 0.0, -1.70)
		add_child(_outer_door_left)
	if _outer_door_left.mesh == null:
		_outer_door_left.mesh = shared_left_leaf_mesh

	_outer_door_right = get_node_or_null("OuterDoorRight") as MeshInstance3D
	if _outer_door_right == null:
		_outer_door_right = MeshInstance3D.new()
		_outer_door_right.name = "OuterDoorRight"
		_outer_door_right.position = Vector3(0.0, 0.0, -1.70)
		add_child(_outer_door_right)
	if _outer_door_right.mesh == null:
		_outer_door_right.mesh = shared_right_leaf_mesh

	_outer_door_blocker_body = get_node_or_null("OuterDoorBlockerBody") as StaticBody3D
	if _outer_door_blocker_body == null:
		_outer_door_blocker_body = StaticBody3D.new()
		_outer_door_blocker_body.name = "OuterDoorBlockerBody"
		_outer_door_blocker_body.position = Vector3(0.0, 1.36, -1.70)
		add_child(_outer_door_blocker_body)
	PhysicsLayersScript.configure_static(_outer_door_blocker_body)

	_outer_door_blocker_shape = _outer_door_blocker_body.get_node_or_null("OuterDoorBlockerShape") as CollisionShape3D
	if _outer_door_blocker_shape == null:
		_outer_door_blocker_shape = CollisionShape3D.new()
		_outer_door_blocker_shape.name = "OuterDoorBlockerShape"
		var outer_box: BoxShape3D = BoxShape3D.new()
		outer_box.size = Vector3(1.94, 2.72, 0.16)
		_outer_door_blocker_shape.shape = outer_box
		_outer_door_blocker_body.add_child(_outer_door_blocker_shape)

	# 3. Inner / Arrival (+Z) Twin Sliding Bulkhead Doors & Blocker Body.
	_inner_door_left = get_node_or_null("InnerDoorLeft") as MeshInstance3D
	if _inner_door_left == null:
		_inner_door_left = MeshInstance3D.new()
		_inner_door_left.name = "InnerDoorLeft"
		_inner_door_left.position = Vector3(0.0, 0.0, 1.70)
		add_child(_inner_door_left)
	if _inner_door_left.mesh == null:
		_inner_door_left.mesh = shared_left_leaf_mesh

	_inner_door_right = get_node_or_null("InnerDoorRight") as MeshInstance3D
	if _inner_door_right == null:
		_inner_door_right = MeshInstance3D.new()
		_inner_door_right.name = "InnerDoorRight"
		_inner_door_right.position = Vector3(0.0, 0.0, 1.70)
		add_child(_inner_door_right)
	if _inner_door_right.mesh == null:
		_inner_door_right.mesh = shared_right_leaf_mesh

	_inner_door_blocker_body = get_node_or_null("InnerDoorBlockerBody") as StaticBody3D
	if _inner_door_blocker_body == null:
		_inner_door_blocker_body = StaticBody3D.new()
		_inner_door_blocker_body.name = "InnerDoorBlockerBody"
		_inner_door_blocker_body.position = Vector3(0.0, 1.36, 1.70)
		add_child(_inner_door_blocker_body)
	PhysicsLayersScript.configure_static(_inner_door_blocker_body)

	_inner_door_blocker_shape = _inner_door_blocker_body.get_node_or_null("InnerDoorBlockerShape") as CollisionShape3D
	if _inner_door_blocker_shape == null:
		_inner_door_blocker_shape = CollisionShape3D.new()
		_inner_door_blocker_shape.name = "InnerDoorBlockerShape"
		var inner_box: BoxShape3D = BoxShape3D.new()
		inner_box.size = Vector3(1.94, 2.72, 0.16)
		_inner_door_blocker_shape.shape = inner_box
		_inner_door_blocker_body.add_child(_inner_door_blocker_shape)

	# 4. Sweeping HDR Purdue Gold Diagnostic Light Ring.
	_diagnostic_ring_pivot = get_node_or_null("DiagnosticRingPivot") as Node3D
	if _diagnostic_ring_pivot == null:
		_diagnostic_ring_pivot = Node3D.new()
		_diagnostic_ring_pivot.name = "DiagnosticRingPivot"
		_diagnostic_ring_pivot.position = Vector3(0.0, RING_REST_Y, 0.0)
		add_child(_diagnostic_ring_pivot)

	_diagnostic_ring_mesh = _diagnostic_ring_pivot.get_node_or_null("DiagnosticRingMesh") as MeshInstance3D
	if _diagnostic_ring_mesh == null:
		_diagnostic_ring_mesh = MeshInstance3D.new()
		_diagnostic_ring_mesh.name = "DiagnosticRingMesh"
		_diagnostic_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_diagnostic_ring_pivot.add_child(_diagnostic_ring_mesh)
	if _diagnostic_ring_mesh.mesh == null:
		_diagnostic_ring_mesh.mesh = _build_diagnostic_ring_mesh()

	_diagnostic_ring_light = _diagnostic_ring_pivot.get_node_or_null("DiagnosticRingLight") as OmniLight3D
	if _diagnostic_ring_light == null:
		_diagnostic_ring_light = OmniLight3D.new()
		_diagnostic_ring_light.name = "DiagnosticRingLight"
		_diagnostic_ring_light.shadow_enabled = false
		_diagnostic_ring_light.light_color = COLOR_RING_GOLD
		_diagnostic_ring_light.light_energy = 0.85
		_diagnostic_ring_light.omni_range = 4.6
		_diagnostic_ring_light.omni_attenuation = 1.25
		_diagnostic_ring_pivot.add_child(_diagnostic_ring_light)

	# 5. Entrance & Interior Arch Status Strip + Soft Cab Plenum Light.
	_status_strip_mesh = get_node_or_null("StatusStripMesh") as MeshInstance3D
	if _status_strip_mesh == null:
		_status_strip_mesh = MeshInstance3D.new()
		_status_strip_mesh.name = "StatusStripMesh"
		_status_strip_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_status_strip_mesh)
	if _status_strip_mesh.mesh == null:
		_status_strip_mesh.mesh = _build_status_strip_mesh()

	_cab_ambient_light = get_node_or_null("CabAmbientLight") as OmniLight3D
	if _cab_ambient_light == null:
		_cab_ambient_light = OmniLight3D.new()
		_cab_ambient_light.name = "CabAmbientLight"
		_cab_ambient_light.position = Vector3(0.0, 3.55, 0.0)
		_cab_ambient_light.shadow_enabled = false
		_cab_ambient_light.light_color = Color(0.96, 0.84, 0.62, 1.0)
		_cab_ambient_light.light_energy = 0.72
		_cab_ambient_light.omni_range = 4.8
		add_child(_cab_ambient_light)

	# 6. CabInteriorArea: Safely centered inside cab so player fully clears -Z doorway before seal.
	_cab_interior_area = get_node_or_null("CabInteriorArea") as Area3D
	if _cab_interior_area == null:
		_cab_interior_area = Area3D.new()
		_cab_interior_area.name = "CabInteriorArea"
		_cab_interior_area.position = Vector3(0.0, 1.35, 0.0)
		add_child(_cab_interior_area)
	_cab_interior_area.collision_layer = 0
	_cab_interior_area.collision_mask = PhysicsLayersScript.PLAYER_BODY
	_cab_interior_area.monitoring = true
	_cab_interior_area.monitorable = false

	_cab_interior_shape = _cab_interior_area.get_node_or_null("CabInteriorShape") as CollisionShape3D
	if _cab_interior_shape == null:
		_cab_interior_shape = CollisionShape3D.new()
		_cab_interior_shape.name = "CabInteriorShape"
		var interior_box: BoxShape3D = BoxShape3D.new()
		interior_box.size = Vector3(2.20, 2.60, 2.10)
		_cab_interior_shape.shape = interior_box
		_cab_interior_area.add_child(_cab_interior_shape)

	# 7. InteriorConsoleArea: Off-center diagnostic pedestal against angled SE facet.
	_interior_console_area = get_node_or_null("InteriorConsoleArea") as Area3D
	if _interior_console_area == null:
		_interior_console_area = Area3D.new()
		_interior_console_area.name = "InteriorConsoleArea"
		_interior_console_area.position = Vector3(1.12, 0.0, 0.65)
		_interior_console_area.rotation = Vector3(0.0, atan2(-1.12, -0.65), 0.0)
		add_child(_interior_console_area)
	PhysicsLayersScript.configure_interactable(_interior_console_area)
	_interior_console_area.monitoring = false
	_interior_console_area.monitorable = true
	if not _interior_console_area.is_in_group(&"interactable"):
		_interior_console_area.add_to_group(&"interactable")
	_interior_console_area.set_meta(&"damage_owner", self)

	_interior_console_shape = _interior_console_area.get_node_or_null("InteriorConsoleShape") as CollisionShape3D
	if _interior_console_shape == null:
		_interior_console_shape = CollisionShape3D.new()
		_interior_console_shape.name = "InteriorConsoleShape"
		_interior_console_shape.position = Vector3(0.0, 0.62, 0.0)
		var console_box: BoxShape3D = BoxShape3D.new()
		console_box.size = Vector3(0.46, 1.24, 0.38)
		_interior_console_shape.shape = console_box
		_interior_console_area.add_child(_interior_console_shape)

	_interior_console_mesh = _interior_console_area.get_node_or_null("InteriorConsoleMesh") as MeshInstance3D
	if _interior_console_mesh == null:
		_interior_console_mesh = MeshInstance3D.new()
		_interior_console_mesh.name = "InteriorConsoleMesh"
		_interior_console_area.add_child(_interior_console_mesh)
	if _interior_console_mesh.mesh == null:
		_interior_console_mesh.mesh = _build_interior_console_mesh()


func _ensure_cab_shell_colliders(shell_body: StaticBody3D) -> void:
	# Walkable floor slab: top flush at Y = 0.0 (center Y = -0.10, height = 0.20).
	_ensure_box_collider(shell_body, "FloorSlabShape", Vector3(0.0, -0.10, 0.0), Vector3(3.56, 0.20, 3.56), 0.0)
	# Solid octagonal ceiling crown: Y = 3.92..4.20.
	_ensure_box_collider(shell_body, "CeilingCrownShape", Vector3(0.0, 4.06, 0.0), Vector3(3.56, 0.28, 3.56), 0.0)

	# +X and -X solid side wall facets.
	_ensure_box_collider(shell_body, "WallEastShape", Vector3(1.70, 1.96, 0.0), Vector3(0.18, 3.92, 2.24), 0.0)
	_ensure_box_collider(shell_body, "WallWestShape", Vector3(-1.70, 1.96, 0.0), Vector3(0.18, 3.92, 2.24), 0.0)

	# 4 solid 45-degree diagonal octagonal facets.
	_ensure_box_collider(shell_body, "WallDiagNEShape", Vector3(1.41, 1.96, -1.41), Vector3(0.86, 3.92, 0.18), -PI * 0.25)
	_ensure_box_collider(shell_body, "WallDiagNWShape", Vector3(-1.41, 1.96, -1.41), Vector3(0.86, 3.92, 0.18), PI * 0.25)
	_ensure_box_collider(shell_body, "WallDiagSEShape", Vector3(1.41, 1.96, 1.41), Vector3(0.86, 3.92, 0.18), PI * 0.25)
	_ensure_box_collider(shell_body, "WallDiagSWShape", Vector3(-1.41, 1.96, 1.41), Vector3(0.86, 3.92, 0.18), -PI * 0.25)

	# -Z Front Entrance Doorway jambs (|X| > 0.95) & header transom (Y: 2.70..3.98).
	_ensure_box_collider(shell_body, "FrontJambLeftShape", Vector3(-1.065, 1.96, -1.70), Vector3(0.23, 3.92, 0.18), 0.0)
	_ensure_box_collider(shell_body, "FrontJambRightShape", Vector3(1.065, 1.96, -1.70), Vector3(0.23, 3.92, 0.18), 0.0)
	_ensure_box_collider(shell_body, "FrontHeaderShape", Vector3(0.0, 3.34, -1.70), Vector3(2.24, 1.28, 0.18), 0.0)

	# +Z Rear Arrival Doorway jambs (|X| > 0.95) & header transom (Y: 2.70..3.98).
	_ensure_box_collider(shell_body, "RearJambLeftShape", Vector3(-1.065, 1.96, 1.70), Vector3(0.23, 3.92, 0.18), 0.0)
	_ensure_box_collider(shell_body, "RearJambRightShape", Vector3(1.065, 1.96, 1.70), Vector3(0.23, 3.92, 0.18), 0.0)
	_ensure_box_collider(shell_body, "RearHeaderShape", Vector3(0.0, 3.34, 1.70), Vector3(2.24, 1.28, 0.18), 0.0)


func _ensure_box_collider(
	parent_body: StaticBody3D,
	shape_name: String,
	pos: Vector3,
	box_size: Vector3,
	yaw_rad: float
) -> CollisionShape3D:
	var col: CollisionShape3D = parent_body.get_node_or_null(shape_name) as CollisionShape3D
	if col == null:
		col = CollisionShape3D.new()
		col.name = shape_name
		var box: BoxShape3D = BoxShape3D.new()
		box.size = box_size
		col.shape = box
		parent_body.add_child(col)
	col.position = pos
	col.rotation = Vector3(0.0, yaw_rad, 0.0)
	return col


# ==============================================================================
# Procedural Multi-Surface Mesh Builders (ArchPrimitives)
# ==============================================================================

func _build_cab_shell_mesh() -> ArrayMesh:
	var vc_lo: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.12, 0.0, 0.0)
	var vc_hi: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.04, 0.0, 0.0)

	var st_obs: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cop: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_drk: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# 1. Walkable octagonal floor deck (Y = -0.18..0.00, top strictly flush at Y = 0.0).
	ArchPrimitivesScript.add_box(st_obs, Vector3(0.0, -0.09, 0.0), Vector3(2.28, 0.18, 3.56), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_obs, Vector3(0.0, -0.09, 0.0), Vector3(3.56, 0.18, 2.28), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(
		st_obs,
		Vector3(0.0, -0.09, 0.0),
		Vector3(2.96, 0.18, 2.96),
		vc_lo,
		vc_hi,
		1.0,
		Basis(Vector3.UP, PI * 0.25)
	)
	# Flush braided-copper floor rim & threshold inlay strips (top at Y = -0.001 so zero snag).
	ArchPrimitivesScript.add_box(st_cop, Vector3(0.0, -0.02, -1.73), Vector3(1.98, 0.038, 0.12), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_cop, Vector3(0.0, -0.02, 1.73), Vector3(1.98, 0.038, 0.12), vc_lo, vc_hi)
	ArchPrimitivesScript.add_cylinder(st_cop, Vector3(0.0, -0.18, 0.0), 1.78, 1.78, 0.178, 8, true, true, vc_lo, vc_hi)

	# 2. Octagonal ceiling crown (Y = 3.92..4.20) + Diagnostic Plenum Coffer.
	ArchPrimitivesScript.add_box(st_obs, Vector3(0.0, 4.06, 0.0), Vector3(2.30, 0.28, 3.58), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_obs, Vector3(0.0, 4.06, 0.0), Vector3(3.58, 0.28, 2.30), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(
		st_obs,
		Vector3(0.0, 4.06, 0.0),
		Vector3(2.98, 0.28, 2.98),
		vc_lo,
		vc_hi,
		1.0,
		Basis(Vector3.UP, PI * 0.25)
	)
	ArchPrimitivesScript.add_cylinder(st_cop, Vector3(0.0, 3.88, 0.0), 1.48, 1.56, 0.08, 8, true, true, vc_lo, vc_hi)

	# 3. +X and -X side facet wainscots, upper spandrels & mullions (glazing window Y: 0.90..3.32).
	for side_sign: float in [-1.0, 1.0]:
		var x_wall: float = side_sign * 1.70
		ArchPrimitivesScript.add_box(st_obs, Vector3(x_wall, 0.45, 0.0), Vector3(0.18, 0.90, 2.24), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_obs, Vector3(x_wall, 3.62, 0.0), Vector3(0.18, 0.60, 2.24), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_cop, Vector3(x_wall, 0.92, 0.0), Vector3(0.20, 0.05, 2.24), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_cop, Vector3(x_wall, 3.30, 0.0), Vector3(0.20, 0.05, 2.24), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_drk, Vector3(x_wall, 2.11, 0.0), Vector3(0.14, 2.40, 0.08), vc_lo, vc_hi)

	# 4. 4 diagonal 45-degree octagonal facets (glazing window Y: 0.90..3.32).
	var diag_specs: Array[Dictionary] = [
		{"pos": Vector3(1.41, 0.0, -1.41), "yaw": -PI * 0.25},
		{"pos": Vector3(-1.41, 0.0, -1.41), "yaw": PI * 0.25},
		{"pos": Vector3(1.41, 0.0, 1.41), "yaw": PI * 0.25},
		{"pos": Vector3(-1.41, 0.0, 1.41), "yaw": -PI * 0.25},
	]
	for dspec: Dictionary in diag_specs:
		var dpos: Vector3 = dspec["pos"] as Vector3
		var dyaw: float = float(dspec["yaw"])
		var dbasis: Basis = Basis(Vector3.UP, dyaw)
		ArchPrimitivesScript.add_box(st_obs, Vector3(dpos.x, 0.45, dpos.z), Vector3(0.86, 0.90, 0.18), vc_lo, vc_hi, 1.0, dbasis)
		ArchPrimitivesScript.add_box(st_obs, Vector3(dpos.x, 3.62, dpos.z), Vector3(0.86, 0.60, 0.18), vc_lo, vc_hi, 1.0, dbasis)
		ArchPrimitivesScript.add_box(st_cop, Vector3(dpos.x, 0.92, dpos.z), Vector3(0.86, 0.05, 0.20), vc_lo, vc_hi, 1.0, dbasis)
		ArchPrimitivesScript.add_box(st_cop, Vector3(dpos.x, 3.30, dpos.z), Vector3(0.86, 0.05, 0.20), vc_lo, vc_hi, 1.0, dbasis)

	# 5. 8 tall braided-copper & dark-metal octagonal corner pilasters.
	var pilaster_pts: Array[Vector3] = [
		Vector3(1.12, 0.0, -1.70),
		Vector3(-1.12, 0.0, -1.70),
		Vector3(1.70, 0.0, -1.12),
		Vector3(-1.70, 0.0, -1.12),
		Vector3(1.12, 0.0, 1.70),
		Vector3(-1.12, 0.0, 1.70),
		Vector3(1.70, 0.0, 1.12),
		Vector3(-1.70, 0.0, 1.12),
	]
	for ppt: Vector3 in pilaster_pts:
		ArchPrimitivesScript.add_cylinder(st_drk, ppt, 0.11, 0.11, 3.92, 8, true, true, vc_lo, vc_hi)
		ArchPrimitivesScript.add_cylinder(st_cop, Vector3(ppt.x, 0.0, ppt.z), 0.125, 0.12, 0.34, 8, true, true, vc_lo, vc_hi)
		ArchPrimitivesScript.add_cylinder(st_cop, Vector3(ppt.x, 1.92, ppt.z), 0.122, 0.122, 0.12, 8, true, true, vc_lo, vc_hi)
		ArchPrimitivesScript.add_cylinder(st_cop, Vector3(ppt.x, 3.58, ppt.z), 0.12, 0.128, 0.34, 8, true, true, vc_lo, vc_hi)

	# 6. -Z Front Entrance & +Z Rear Arrival Doorway Frames (1.90m x 2.70m clear opening).
	for z_sign: float in [-1.0, 1.0]:
		var z_door: float = z_sign * 1.70
		# Side jambs (X: -1.18..-0.95 and +0.95..+1.18).
		ArchPrimitivesScript.add_box(st_obs, Vector3(-1.065, 1.96, z_door), Vector3(0.23, 3.92, 0.22), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_obs, Vector3(1.065, 1.96, z_door), Vector3(0.23, 3.92, 0.22), vc_lo, vc_hi)
		# Header transom (Y: 2.70..3.94).
		ArchPrimitivesScript.add_box(st_obs, Vector3(0.0, 3.32, z_door), Vector3(2.36, 1.24, 0.22), vc_lo, vc_hi)
		# Braided-copper portal architrave trim framing the 1.90m x 2.70m clear doorway.
		ArchPrimitivesScript.add_box(st_cop, Vector3(-0.975, 1.36, z_door), Vector3(0.05, 2.72, 0.25), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_cop, Vector3(0.975, 1.36, z_door), Vector3(0.05, 2.72, 0.25), vc_lo, vc_hi)
		ArchPrimitivesScript.add_box(st_cop, Vector3(0.0, 2.73, z_door), Vector3(2.04, 0.06, 0.26), vc_lo, vc_hi)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_obs, _obsidian_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cop, _copper_mat, mesh, true, 42.0)
	mesh = ArchPrimitivesScript.commit_surface(st_drk, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	return mesh


func _build_cab_glass_mesh() -> ArrayMesh:
	var vc_glass: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	var st_gls: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# +X and -X tall atrium window panels (Y: 0.92..3.30).
	ArchPrimitivesScript.add_box(st_gls, Vector3(1.70, 2.11, 0.0), Vector3(0.04, 2.36, 2.16), vc_glass, vc_glass)
	ArchPrimitivesScript.add_box(st_gls, Vector3(-1.70, 2.11, 0.0), Vector3(0.04, 2.36, 2.16), vc_glass, vc_glass)

	# 4 diagonal 45-degree atrium window panels.
	var diag_specs: Array[Dictionary] = [
		{"pos": Vector3(1.41, 2.11, -1.41), "yaw": -PI * 0.25},
		{"pos": Vector3(-1.41, 2.11, -1.41), "yaw": PI * 0.25},
		{"pos": Vector3(1.41, 2.11, 1.41), "yaw": PI * 0.25},
		{"pos": Vector3(-1.41, 2.11, 1.41), "yaw": -PI * 0.25},
	]
	for dspec: Dictionary in diag_specs:
		var dpos: Vector3 = dspec["pos"] as Vector3
		var dyaw: float = float(dspec["yaw"])
		ArchPrimitivesScript.add_box(
			st_gls,
			dpos,
			Vector3(0.80, 2.36, 0.04),
			vc_glass,
			vc_glass,
			1.0,
			Basis(Vector3.UP, dyaw)
		)

	return ArchPrimitivesScript.commit_surface(st_gls, MaterialLibraryScript.get_glass_atrium(true), null, false)


func _build_door_leaf_mesh(is_left_leaf: bool) -> ArrayMesh:
	var vc_lo: Color = ArchPrimitivesScript.encode_vcolor(0.75, 0.10, 0.0, 0.0)
	var vc_hi: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.04, 0.0, 0.0)

	var st_obs: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cop: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gls: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var x_sign: float = -1.0 if is_left_leaf else 1.0
	var center_x: float = x_sign * 0.48
	var seam_x: float = x_sign * 0.025
	var window_x: float = x_sign * 0.26

	# Upper, lower, and outer stiles framing a vertical diagnostic glass slit.
	ArchPrimitivesScript.add_box(st_obs, Vector3(center_x, 0.52, 0.0), Vector3(0.96, 1.02, 0.10), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_obs, Vector3(center_x, 2.36, 0.0), Vector3(0.96, 0.68, 0.10), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_obs, Vector3(x_sign * 0.66, 1.52, 0.0), Vector3(0.60, 0.98, 0.10), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_obs, Vector3(x_sign * 0.09, 1.52, 0.0), Vector3(0.18, 0.98, 0.10), vc_lo, vc_hi)

	# Braided-copper interlocking center astragal & horizontal reinforcement bars.
	ArchPrimitivesScript.add_box(st_cop, Vector3(seam_x, 1.35, 0.0), Vector3(0.05, 2.68, 0.12), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_cop, Vector3(center_x, 1.02, 0.0), Vector3(0.92, 0.045, 0.115), vc_lo, vc_hi)
	ArchPrimitivesScript.add_box(st_cop, Vector3(center_x, 2.02, 0.0), Vector3(0.92, 0.045, 0.115), vc_lo, vc_hi)

	# Narrow vertical observation glass slit.
	ArchPrimitivesScript.add_box(st_gls, Vector3(window_x, 1.52, 0.0), Vector3(0.16, 0.96, 0.04), vc_hi, vc_hi)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_obs, _obsidian_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cop, _copper_mat, mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_gls, MaterialLibraryScript.get_glass_atrium(true), mesh, false)
	return mesh


func _build_diagnostic_ring_mesh() -> ArrayMesh:
	var vc_ring: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cop: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var seg_count: int = 16
	var radius: float = 1.42
	var seg_len: float = 2.0 * radius * tan(PI / float(seg_count)) + 0.02

	for i: int in range(seg_count):
		var angle: float = (TAU * float(i)) / float(seg_count)
		var cx: float = sin(angle) * radius
		var cz: float = cos(angle) * radius
		var basis_seg: Basis = Basis(Vector3.UP, angle)

		# Inner glowing HDR Purdue Gold emitter bar.
		ArchPrimitivesScript.add_box(
			st_gold,
			Vector3(cx * 0.97, 0.0, cz * 0.97),
			Vector3(seg_len, 0.055, 0.055),
			vc_ring,
			vc_ring,
			1.0,
			basis_seg
		)
		# Outer braided-copper induction ring shroud.
		ArchPrimitivesScript.add_box(
			st_cop,
			Vector3(cx * 1.02, 0.0, cz * 1.02),
			Vector3(seg_len * 1.02, 0.075, 0.045),
			vc_ring,
			vc_ring,
			1.0,
			basis_seg
		)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_gold, _ring_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cop, _copper_mat, mesh, false)
	return mesh


func _build_status_strip_mesh() -> ArrayMesh:
	var vc_strip: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	var st_led: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bezel: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# -Z entrance exterior & interior status light bars + side chevron pips.
	ArchPrimitivesScript.add_box(st_led, Vector3(0.0, 2.86, -1.82), Vector3(1.88, 0.085, 0.04), vc_strip, vc_strip)
	ArchPrimitivesScript.add_box(st_led, Vector3(0.0, 2.86, -1.58), Vector3(1.88, 0.085, 0.04), vc_strip, vc_strip)
	ArchPrimitivesScript.add_box(st_bezel, Vector3(0.0, 2.86, -1.70), Vector3(1.96, 0.13, 0.24), vc_strip, vc_strip)

	# +Z arrival interior & exterior status light bars.
	ArchPrimitivesScript.add_box(st_led, Vector3(0.0, 2.86, 1.58), Vector3(1.88, 0.085, 0.04), vc_strip, vc_strip)
	ArchPrimitivesScript.add_box(st_led, Vector3(0.0, 2.86, 1.82), Vector3(1.88, 0.085, 0.04), vc_strip, vc_strip)
	ArchPrimitivesScript.add_box(st_bezel, Vector3(0.0, 2.86, 1.70), Vector3(1.96, 0.13, 0.24), vc_strip, vc_strip)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_led, _status_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_bezel, _copper_mat, mesh, false)
	return mesh


func _build_interior_console_mesh() -> ArrayMesh:
	var vc_lo: Color = ArchPrimitivesScript.encode_vcolor(0.70, 0.14, 0.0, 0.0)
	var vc_hi: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.04, 0.0, 0.0)

	var st_obs: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cop: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_holo: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Tapered obsidian pedestal + braided-copper base collar & angled control deck.
	ArchPrimitivesScript.add_tapered_prism(
		st_obs,
		Vector3(0.0, 0.04, 0.0),
		Vector2(0.38, 0.30),
		Vector2(0.30, 0.24),
		0.96,
		vc_lo,
		vc_hi
	)
	ArchPrimitivesScript.add_box(st_cop, Vector3(0.0, 0.02, 0.0), Vector3(0.44, 0.04, 0.36), vc_lo, vc_hi)

	var deck_basis: Basis = Basis(Vector3.RIGHT, -0.46)
	ArchPrimitivesScript.add_box(st_obs, Vector3(0.0, 1.04, 0.02), Vector3(0.42, 0.08, 0.32), vc_lo, vc_hi, 1.0, deck_basis)
	ArchPrimitivesScript.add_box(st_cop, Vector3(0.0, 1.05, 0.02), Vector3(0.45, 0.05, 0.35), vc_lo, vc_hi, 1.0, deck_basis)
	ArchPrimitivesScript.add_box(st_holo, Vector3(0.0, 1.09, 0.02), Vector3(0.34, 0.015, 0.24), vc_hi, vc_hi, 1.0, deck_basis)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_obs, _obsidian_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cop, _copper_mat, mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_holo, MaterialLibraryScript.get_hologram_gold(), mesh, false)
	return mesh
