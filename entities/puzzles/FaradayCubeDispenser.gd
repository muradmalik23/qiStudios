class_name FaradayCubeDispenser
extends Node3D
## Ceiling Pneumatic Faraday Cube Chute & Auto-Recycling Dispenser (Division 3A-1).
## Spawns and tracks a single active FaradayCube per dispenser (zero duplicate spam,
## zero soft-locks), animates a 6-blade radial iris shutter + pneumatic spark flash,
## and automatically replaces lost/vaporized cubes when powered.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const FaradayCubeScript = preload("res://entities/puzzles/FaradayCube.gd")

const SHUTTER_BLADE_COUNT: int = 6
const OOB_FALL_Y: float = -40.0

const COL_POWERED_GOLD: Color = Color(1.0, 0.76, 0.18, 1.0)
const COL_DISPENSE_CYAN: Color = Color(0.38, 0.92, 1.0, 1.0)
const COL_UNPOWERED_CRIMSON: Color = Color(0.62, 0.14, 0.08, 1.0)

static var _mesh_cache: Dictionary = {}
static var _live_tree_instances: int = 0

# ==============================================================================
# Signals
# ==============================================================================
signal cube_dispensed(cube: Node3D)
signal cube_lost_respawning(dispenser_id: StringName)

# ==============================================================================
# Exports
# ==============================================================================
@export var dispenser_id: StringName = &"DISPENSER_01"

var _cube_variant: StringName = &"standard"
@export var cube_variant: StringName = &"standard":
	get:
		return _cube_variant
	set(value):
		var norm: StringName = FaradayCubeScript._normalize_variant(value)
		if norm == &"":
			return
		_cube_variant = norm

@export var auto_dispense_on_ready: bool = true
@export var drop_offset: Vector3 = Vector3(0.0, -1.15, 0.0)
@export var respawn_delay_sec: float = 0.35

# ==============================================================================
# Internal Nodes & Per-Instance Materials
# ==============================================================================
var _chute_static_body: StaticBody3D = null
var _visual_root: Node3D = null
var _chute_housing_mesh: MeshInstance3D = null
var _status_ring_mesh: MeshInstance3D = null
var _iris_shutter_root: Node3D = null
var _shutter_blades: Array[MeshInstance3D] = []
var _dispense_flash_light: OmniLight3D = null

var _status_ring_mat: StandardMaterial3D = null

# ==============================================================================
# Runtime State
# ==============================================================================
var _is_powered: bool = true
var _active_cube: Node3D = null
var _has_active_cube: bool = false
var _pending_deferred_attach: bool = false
var _respawn_pending: bool = false
var _respawn_timer: float = 0.0
var _shutting_down: bool = false

var _shutter_open_amount: float = 0.0
var _shutter_hold_timer: float = 0.0
var _flash_timer: float = 0.0
var _anim_time: float = 0.0


# ==============================================================================
# Static Cache Helpers
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()


static func _vc(ao: float, weather: float = 0.08, corruption: float = 0.0, sub_id: float = 0.0) -> Color:
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, sub_id)


# ==============================================================================
# Lifecycle
# ==============================================================================

func _enter_tree() -> void:
	_live_tree_instances += 1


func _ready() -> void:
	_shutting_down = false
	for grp: StringName in [&"cube_dispensers", &"puzzle_elements"]:
		if not is_in_group(grp):
			add_to_group(grp)

	_ensure_chute_collider()
	_ensure_visual_nodes()
	_apply_shutter_pose()
	_update_status_visuals()

	if auto_dispense_on_ready and _is_powered:
		request_dispense()


func _exit_tree() -> void:
	_shutting_down = true
	_respawn_pending = false
	_respawn_timer = 0.0
	_pending_deferred_attach = false

	if _has_active_cube and is_instance_valid(_active_cube):
		_disconnect_cube_signals(_active_cube)
		if _active_cube.has_method(&"bind_dispenser"):
			_active_cube.call(&"bind_dispenser", null)
		if _active_cube.get_parent() == null and not _active_cube.is_inside_tree():
			_active_cube.free()
	_active_cube = null
	_has_active_cube = false
	_live_tree_instances = maxi(0, _live_tree_instances - 1)
	if _live_tree_instances == 0:
		clear_cache()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or _shutting_down:
		return

	_anim_time += delta

	# Animate iris shutter & dispense spark flash
	var visual_dirty: bool = false
	if _shutter_hold_timer > 0.0:
		_shutter_hold_timer = maxf(0.0, _shutter_hold_timer - delta)
		_shutter_open_amount = move_toward(_shutter_open_amount, 1.0, delta * 9.0)
		_apply_shutter_pose()
	elif _shutter_open_amount > 0.0:
		_shutter_open_amount = move_toward(_shutter_open_amount, 0.0, delta * 3.8)
		_apply_shutter_pose()

	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - delta)
		visual_dirty = true

	if visual_dirty:
		_update_status_visuals()

	# Monitor active cube validity & out-of-bounds safety (gated on explicit _has_active_cube
	# because in Godot 4.6 `<Freed Object> != null` evaluates false after synchronous .free()!)
	if not _respawn_pending and _has_active_cube:
		if not is_instance_valid(_active_cube) or _active_cube.is_queued_for_deletion():
			_handle_active_cube_lost()
		elif _active_cube.is_inside_tree():
			if not _active_cube.global_position.is_finite() or _active_cube.global_position.y < OOB_FALL_Y:
				if _active_cube.has_method(&"vaporize_and_respawn"):
					_active_cube.call(&"vaporize_and_respawn")
				else:
					_disconnect_cube_signals(_active_cube)
					_active_cube.queue_free()
					_handle_active_cube_lost()
		elif not _pending_deferred_attach:
			_handle_active_cube_lost()

	# Tick pending auto-respawn timer
	if _respawn_pending and _is_powered and not _shutting_down and is_inside_tree() and not is_queued_for_deletion():
		_respawn_timer = maxf(0.0, _respawn_timer - delta)
		if _respawn_timer <= 0.0:
			_respawn_pending = false
			request_dispense()


# ==============================================================================
# Public Dispenser API
# ==============================================================================

func request_dispense() -> Node3D:
	if _shutting_down:
		return null

	_respawn_pending = false
	_respawn_timer = 0.0
	_pending_deferred_attach = false

	# Cleanly recycle existing active cube so zero duplicate spam or carrier soft-locks occur.
	if _has_active_cube and is_instance_valid(_active_cube):
		var old_cube: Node3D = _active_cube
		_active_cube = null
		_has_active_cube = false
		_disconnect_cube_signals(old_cube)

		if old_cube.is_inside_tree():
			# Keep old_cube bound to self during vaporize_and_respawn() so it takes the
			# dispenser-bound vaporization exit (_is_vaporizing = true, conducts_pad_power() = false,
			# aura revoked without teleporting back to spawn_pos, collision zeroed, queue_free()).
			if old_cube.has_method(&"vaporize_and_respawn"):
				old_cube.call(&"vaporize_and_respawn")
			elif old_cube.has_method(&"is_carried") and bool(old_cube.call(&"is_carried")):
				var carrier_var: Variant = old_cube.get(&"_carrier")
				if typeof(carrier_var) == TYPE_OBJECT and carrier_var != null and is_instance_valid(carrier_var) and carrier_var is Node:
					var carrier_node: Node = carrier_var as Node
					if carrier_node.has_method(&"drop_prop"):
						carrier_node.call(&"drop_prop", 0.0)

			if old_cube != null and is_instance_valid(old_cube):
				if old_cube.has_method(&"bind_dispenser"):
					old_cube.call(&"bind_dispenser", null)
			if old_cube != null and is_instance_valid(old_cube):
				if old_cube is CollisionObject3D:
					var old_col: CollisionObject3D = old_cube as CollisionObject3D
					old_col.collision_layer = 0
					old_col.collision_mask = 0
				var old_iarea: Area3D = old_cube.get_node_or_null("InteractArea") as Area3D
				if old_iarea != null and is_instance_valid(old_iarea):
					old_iarea.collision_layer = 0
					old_iarea.collision_mask = 0
					old_iarea.monitoring = false
					old_iarea.monitorable = false
				if not old_cube.is_queued_for_deletion():
					old_cube.queue_free()
		else:
			if old_cube.has_method(&"bind_dispenser"):
				old_cube.call(&"bind_dispenser", null)
			if old_cube != null and is_instance_valid(old_cube):
				var old_parent: Node = old_cube.get_parent()
				if old_parent != null and is_instance_valid(old_parent):
					old_parent.remove_child(old_cube)
				old_cube.free()
	else:
		_active_cube = null
		_has_active_cube = false

	var cube: FaradayCubeScript = FaradayCubeScript.new()
	cube.name = "DispensedFaradayCube"
	cube.cube_variant = _cube_variant
	cube.cube_id = StringName(String(dispenser_id) + "_CUBE")
	cube.bind_dispenser(self)

	_active_cube = cube
	_has_active_cube = true
	_connect_cube_signals(cube)

	var safe_offset: Vector3 = _get_safe_drop_offset()
	var spawn_pos: Vector3 = to_global(safe_offset) if is_inside_tree() else (position + safe_offset)
	if not spawn_pos.is_finite():
		spawn_pos = safe_offset

	var spawn_xform := Transform3D(Basis.IDENTITY, spawn_pos)
	cube.set_initial_spawn_transform(spawn_xform)

	if is_inside_tree() and get_parent() != null:
		var parent_node: Node = get_parent()
		if parent_node.is_node_ready():
			parent_node.add_child(cube)
			cube.global_transform = spawn_xform
			cube.set_initial_spawn_transform(cube.global_transform)
			_sync_cube_jolt_transform(cube, cube.global_transform)
		else:
			_pending_deferred_attach = true
			if parent_node is Node3D:
				var p3d: Node3D = parent_node as Node3D
				var local_pos: Vector3 = p3d.to_local(spawn_pos)
				if local_pos.is_finite():
					cube.transform = Transform3D(Basis.IDENTITY, local_pos)
				else:
					cube.transform = spawn_xform
			else:
				cube.transform = spawn_xform
			call_deferred(
				&"_attach_pending_cube",
				cube.get_instance_id(),
				parent_node.get_instance_id(),
				spawn_pos
			)
	else:
		cube.transform = Transform3D(Basis.IDENTITY, safe_offset)
		add_child(cube)
		cube.position = safe_offset
		if cube.is_inside_tree():
			cube.set_initial_spawn_transform(cube.global_transform)
			_sync_cube_jolt_transform(cube, cube.global_transform)

	# Trigger pneumatic iris shutter open + spark flash + SFX
	_shutter_hold_timer = 0.55
	_shutter_open_amount = maxf(_shutter_open_amount, 0.85)
	_flash_timer = 0.28
	_apply_shutter_pose()
	_update_status_visuals()
	_play_dispenser_sfx(&"sfx_weapon_switch", -3.5, 0.78)

	cube_dispensed.emit(cube)
	return cube


func get_active_cube() -> Node3D:
	if _has_active_cube and is_instance_valid(_active_cube) and not _active_cube.is_queued_for_deletion():
		return _active_cube
	return null


func set_powered(active: bool) -> void:
	var was_powered: bool = _is_powered
	_is_powered = active
	if not _is_powered:
		_respawn_pending = false
		_respawn_timer = 0.0
	_update_status_visuals()
	if not was_powered and _is_powered and is_node_ready() and not _shutting_down:
		request_dispense()


func is_powered() -> bool:
	return _is_powered


# ==============================================================================
# Internal Deferred Attach & Cube Loss Tracking
# ==============================================================================

func _attach_pending_cube(cube_id: int, parent_id: int, spawn_pos: Vector3) -> void:
	var cube_obj: Object = instance_from_id(cube_id)
	if cube_obj == null or not is_instance_valid(cube_obj) or not (cube_obj is Node3D):
		return
	var cube_node: Node3D = cube_obj as Node3D

	var is_current_active: bool = _has_active_cube and is_instance_valid(_active_cube) and cube_node == _active_cube
	if is_current_active:
		_pending_deferred_attach = false

	if _shutting_down or not is_inside_tree() or is_queued_for_deletion() or not is_current_active:
		if cube_node.get_parent() == null and not cube_node.is_inside_tree():
			cube_node.free()
		return

	if cube_node.is_inside_tree():
		return

	var safe_pos: Vector3 = spawn_pos if spawn_pos.is_finite() else to_global(_get_safe_drop_offset())
	var target_xform := Transform3D(Basis.IDENTITY, safe_pos)

	var parent_obj: Object = instance_from_id(parent_id)
	if parent_obj != null and is_instance_valid(parent_obj) and parent_obj is Node:
		var parent_node: Node = parent_obj as Node
		if parent_node.is_inside_tree() and not parent_node.is_queued_for_deletion():
			parent_node.add_child(cube_node)
			cube_node.global_transform = target_xform
			if cube_node.has_method(&"set_initial_spawn_transform"):
				cube_node.call(&"set_initial_spawn_transform", cube_node.global_transform)
			_sync_cube_jolt_transform(cube_node, cube_node.global_transform)
			return

	add_child(cube_node)
	cube_node.position = _get_safe_drop_offset()
	if cube_node.has_method(&"set_initial_spawn_transform"):
		cube_node.call(&"set_initial_spawn_transform", cube_node.global_transform)
	_sync_cube_jolt_transform(cube_node, cube_node.global_transform)


static func _sync_cube_jolt_transform(cube_node: Node3D, world_xform: Transform3D) -> void:
	if cube_node == null or not is_instance_valid(cube_node) or not (cube_node is RigidBody3D):
		return
	var rb: RigidBody3D = cube_node as RigidBody3D
	rb.linear_velocity = Vector3.ZERO
	rb.angular_velocity = Vector3.ZERO
	rb.sleeping = false
	var rid: RID = rb.get_rid()
	if rid.is_valid():
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, world_xform)
		PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)


func _connect_cube_signals(cube: Node3D) -> void:
	if cube == null or not is_instance_valid(cube):
		return
	if cube.has_signal(&"cube_vaporized"):
		var vap_cb := Callable(self, &"_on_tracked_cube_vaporized")
		if not cube.is_connected(&"cube_vaporized", vap_cb):
			cube.connect(&"cube_vaporized", vap_cb)
	var exit_cb := Callable(self, &"_on_tracked_cube_tree_exited")
	if not cube.tree_exited.is_connected(exit_cb):
		cube.tree_exited.connect(exit_cb)


func _disconnect_cube_signals(cube: Node3D) -> void:
	if cube == null or not is_instance_valid(cube):
		return
	if cube.has_signal(&"cube_vaporized"):
		var vap_cb := Callable(self, &"_on_tracked_cube_vaporized")
		if cube.is_connected(&"cube_vaporized", vap_cb):
			cube.disconnect(&"cube_vaporized", vap_cb)
	var exit_cb := Callable(self, &"_on_tracked_cube_tree_exited")
	if cube.tree_exited.is_connected(exit_cb):
		cube.tree_exited.disconnect(exit_cb)


func _on_tracked_cube_vaporized(cube: Node3D) -> void:
	if _shutting_down:
		return
	if is_instance_valid(cube) and _has_active_cube and is_instance_valid(_active_cube) and cube != _active_cube:
		return
	_handle_active_cube_lost()


func _on_tracked_cube_tree_exited() -> void:
	if _shutting_down or not is_inside_tree() or is_queued_for_deletion():
		return
	var p: Node = get_parent()
	if is_instance_valid(p) and p.is_queued_for_deletion():
		return
	if not _has_active_cube or not is_instance_valid(_active_cube) or _active_cube.is_queued_for_deletion():
		_handle_active_cube_lost()


func _handle_active_cube_lost() -> void:
	if _has_active_cube and is_instance_valid(_active_cube):
		_disconnect_cube_signals(_active_cube)
	_active_cube = null
	_has_active_cube = false
	_pending_deferred_attach = false

	if _shutting_down or not is_inside_tree() or is_queued_for_deletion() or not _is_powered:
		return
	if _respawn_pending:
		return

	_respawn_pending = true
	var safe_delay: float = maxf(0.0, respawn_delay_sec) if is_finite(respawn_delay_sec) else 0.35
	_respawn_timer = safe_delay
	cube_lost_respawning.emit(dispenser_id)


func _get_safe_drop_offset() -> Vector3:
	if drop_offset.is_finite():
		return drop_offset
	return Vector3(0.0, -1.15, 0.0)


# ==============================================================================
# Procedural Pneumatic Chute, 6-Blade Iris Shutter & Status Ring LED
# ==============================================================================

func _ensure_chute_collider() -> void:
	_chute_static_body = get_node_or_null("ChuteStaticBody") as StaticBody3D
	if _chute_static_body == null:
		_chute_static_body = StaticBody3D.new()
		_chute_static_body.name = "ChuteStaticBody"
		add_child(_chute_static_body)
	PhysicsLayersScript.configure_static(_chute_static_body)

	# Hollow 4-wall chute collar (0.98m clear internal bore so 0.72m cube drops freely)
	var wall_specs: Array[Dictionary] = [
		{"name": "WallNorthShape", "pos": Vector3(0.0, -0.27, -0.54), "size": Vector3(1.08, 0.54, 0.10)},
		{"name": "WallSouthShape", "pos": Vector3(0.0, -0.27, 0.54), "size": Vector3(1.08, 0.54, 0.10)},
		{"name": "WallEastShape", "pos": Vector3(0.54, -0.27, 0.0), "size": Vector3(0.10, 0.54, 0.98)},
		{"name": "WallWestShape", "pos": Vector3(-0.54, -0.27, 0.0), "size": Vector3(0.10, 0.54, 0.98)},
	]
	for spec: Dictionary in wall_specs:
		var wname: String = String(spec["name"])
		var wpos: Vector3 = spec["pos"] as Vector3
		var wsize: Vector3 = spec["size"] as Vector3
		var cshape: CollisionShape3D = _chute_static_body.get_node_or_null(wname) as CollisionShape3D
		if cshape == null:
			cshape = CollisionShape3D.new()
			cshape.name = wname
			_chute_static_body.add_child(cshape)
		cshape.position = wpos
		var box: BoxShape3D = cshape.shape as BoxShape3D
		if box == null:
			box = BoxShape3D.new()
			cshape.shape = box
		box.size = wsize


func _ensure_visual_nodes() -> void:
	_visual_root = get_node_or_null("VisualRoot") as Node3D
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)

	_status_ring_mat = StandardMaterial3D.new()
	_status_ring_mat.vertex_color_use_as_albedo = false
	_status_ring_mat.vertex_color_is_srgb = false
	_status_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_status_ring_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	_status_ring_mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_status_ring_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_status_ring_mat.albedo_color = COL_POWERED_GOLD
	_status_ring_mat.metallic = 0.20
	_status_ring_mat.roughness = 0.18
	_status_ring_mat.emission_enabled = true
	_status_ring_mat.emission = COL_POWERED_GOLD
	_status_ring_mat.emission_energy_multiplier = 2.8
	_status_ring_mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD

	_chute_housing_mesh = _visual_root.get_node_or_null("ChuteHousingMesh") as MeshInstance3D
	if _chute_housing_mesh == null:
		_chute_housing_mesh = MeshInstance3D.new()
		_chute_housing_mesh.name = "ChuteHousingMesh"
		_visual_root.add_child(_chute_housing_mesh)
	_chute_housing_mesh.mesh = _get_or_build_chute_housing_mesh()

	_status_ring_mesh = _visual_root.get_node_or_null("StatusRingMesh") as MeshInstance3D
	if _status_ring_mesh == null:
		_status_ring_mesh = MeshInstance3D.new()
		_status_ring_mesh.name = "StatusRingMesh"
		_visual_root.add_child(_status_ring_mesh)
	_status_ring_mesh.mesh = _get_or_build_status_ring_mesh()
	_status_ring_mesh.material_override = _status_ring_mat
	_status_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_iris_shutter_root = _visual_root.get_node_or_null("IrisShutterRoot") as Node3D
	if _iris_shutter_root == null:
		_iris_shutter_root = Node3D.new()
		_iris_shutter_root.name = "IrisShutterRoot"
		_visual_root.add_child(_iris_shutter_root)
	_iris_shutter_root.position = Vector3(0.0, -0.555, 0.0)

	_shutter_blades.clear()
	var blade_mesh: ArrayMesh = _get_or_build_shutter_blade_mesh()
	for i: int in range(SHUTTER_BLADE_COUNT):
		var b_name: String = "ShutterBlade%d" % i
		var blade: MeshInstance3D = _iris_shutter_root.get_node_or_null(b_name) as MeshInstance3D
		if blade == null:
			blade = MeshInstance3D.new()
			blade.name = b_name
			_iris_shutter_root.add_child(blade)
		blade.mesh = blade_mesh
		_shutter_blades.append(blade)

	_dispense_flash_light = _visual_root.get_node_or_null("DispenseFlashLight") as OmniLight3D
	if _dispense_flash_light == null:
		_dispense_flash_light = OmniLight3D.new()
		_dispense_flash_light.name = "DispenseFlashLight"
		_visual_root.add_child(_dispense_flash_light)
	_dispense_flash_light.position = Vector3(0.0, -0.68, 0.0)
	_dispense_flash_light.shadow_enabled = false
	_dispense_flash_light.omni_range = 4.6
	_dispense_flash_light.light_color = COL_DISPENSE_CYAN
	_dispense_flash_light.light_energy = 0.0
	_dispense_flash_light.visible = false


func _apply_shutter_pose() -> void:
	if _shutter_blades.is_empty():
		return
	var open_t: float = clampf(_shutter_open_amount, 0.0, 1.0)
	var smooth_t: float = open_t * open_t * (3.0 - 2.0 * open_t)
	var radial_slide: float = smooth_t * 0.42
	var tilt_rad: float = deg_to_rad(-16.0 * smooth_t)

	for i: int in range(_shutter_blades.size()):
		var blade: MeshInstance3D = _shutter_blades[i]
		if blade == null or not is_instance_valid(blade):
			continue
		var yaw: float = TAU * float(i) / float(SHUTTER_BLADE_COUNT)
		var yaw_basis := Basis(Vector3.UP, yaw)
		var local_tilt := Basis(Vector3.RIGHT, tilt_rad)
		blade.basis = yaw_basis * local_tilt
		blade.position = yaw_basis * Vector3(0.0, 0.015 * smooth_t, 0.22 + radial_slide)


func _update_status_visuals() -> void:
	var flash_ratio: float = clampf(_flash_timer / 0.28, 0.0, 1.0)
	if _status_ring_mat != null:
		if _is_powered:
			var ring_col: Color = COL_POWERED_GOLD.lerp(COL_DISPENSE_CYAN, flash_ratio * 0.75)
			_status_ring_mat.albedo_color = ring_col
			_status_ring_mat.emission = ring_col
			_status_ring_mat.emission_energy_multiplier = 2.8 + flash_ratio * 3.0
		else:
			_status_ring_mat.albedo_color = COL_UNPOWERED_CRIMSON
			_status_ring_mat.emission = COL_UNPOWERED_CRIMSON
			_status_ring_mat.emission_energy_multiplier = 0.55

	if _dispense_flash_light != null and is_instance_valid(_dispense_flash_light):
		_dispense_flash_light.visible = flash_ratio > 0.01
		_dispense_flash_light.light_color = COL_POWERED_GOLD.lerp(COL_DISPENSE_CYAN, 0.55)
		_dispense_flash_light.light_energy = flash_ratio * 2.6


func _play_dispenser_sfx(patch_id: StringName, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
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
# Static Procedural Mesh Builders (Ceiling Pneumatic Chute & Iris Shutter)
# ==============================================================================

static func _get_or_build_chute_housing_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_dispenser_chute_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_dark_lo: Color = _vc(0.55, 0.16, 0.0, 0.0)
	var vc_dark_hi: Color = _vc(0.95, 0.06, 0.0, 0.0)
	var vc_bore: Color = _vc(0.22, 0.20, 0.0, 0.0)
	var vc_gold_lo: Color = _vc(0.72, 0.14, 0.0, 0.25)
	var vc_gold_hi: Color = _vc(1.0, 0.04, 0.0, 0.25)

	# Upper ceiling mounting flange (y = -0.05..0.00, r = 0.68)
	ArchPrimitivesScript.add_cylinder(
		st_dark, Vector3(0.0, -0.05, 0.0),
		0.66, 0.70, 0.05, 24, true, true, vc_dark_lo, vc_dark_hi
	)
	ArchPrimitivesScript.add_cylinder(
		st_gold, Vector3(0.0, -0.065, 0.0),
		0.63, 0.66, 0.022, 24, true, false, vc_gold_lo, vc_gold_hi
	)

	# 8 radial ceiling anchor bolt blocks
	for b_idx: int in range(8):
		var ang: float = TAU * float(b_idx) / 8.0
		var b_basis := Basis(Vector3.UP, ang)
		ArchPrimitivesScript.add_box(
			st_gold, b_basis * Vector3(0.0, -0.035, 0.62),
			Vector3(0.07, 0.05, 0.11), vc_gold_lo, vc_gold_hi, 1.5, b_basis
		)

	# Hollow cylindrical pneumatic barrel built from 16 radial wall segments (clear r = 0.46 bore!)
	var barrel_segs: int = 16
	var r_mid: float = 0.515
	var seg_arc_w: float = TAU * r_mid / float(barrel_segs) * 1.06
	for s_idx: int in range(barrel_segs):
		var s_ang: float = TAU * (float(s_idx) + 0.5) / float(barrel_segs)
		var s_basis := Basis(Vector3.UP, s_ang)
		# Main obsidian chute wall segment (y = -0.54..-0.05)
		ArchPrimitivesScript.add_box(
			st_dark, s_basis * Vector3(0.0, -0.295, r_mid),
			Vector3(seg_arc_w, 0.49, 0.09), vc_bore, vc_dark_hi, 1.4, s_basis
		)
		# Upper & lower braided-copper compression rings
		ArchPrimitivesScript.add_box(
			st_gold, s_basis * Vector3(0.0, -0.18, 0.555),
			Vector3(seg_arc_w * 1.06, 0.055, 0.045), vc_gold_lo, vc_gold_hi, 1.6, s_basis
		)
		ArchPrimitivesScript.add_box(
			st_gold, s_basis * Vector3(0.0, -0.43, 0.555),
			Vector3(seg_arc_w * 1.06, 0.055, 0.045), vc_gold_lo, vc_gold_hi, 1.6, s_basis
		)
		# Flared lower nozzle lip (y = -0.58..-0.52)
		ArchPrimitivesScript.add_box(
			st_dark, s_basis * Vector3(0.0, -0.55, 0.535),
			Vector3(seg_arc_w * 1.05, 0.065, 0.11), vc_dark_lo, vc_dark_hi, 1.4, s_basis
		)

	# Dark recessed ceiling cap deep inside the pneumatic bore (y = -0.06)
	ArchPrimitivesScript.add_cylinder(
		st_dark, Vector3(0.0, -0.07, 0.0),
		0.47, 0.47, 0.02, 16, true, false, vc_bore, vc_bore
	)

	# 4 heavy vertical pneumatic actuator pistons at 45-degree diagonals
	for p_idx: int in range(4):
		var p_ang: float = float(p_idx) * PI * 0.5 + PI * 0.25
		var p_basis := Basis(Vector3.UP, p_ang)
		ArchPrimitivesScript.add_cylinder(
			st_dark, p_basis * Vector3(0.0, -0.52, 0.60),
			0.042, 0.042, 0.45, 10, true, true, vc_dark_lo, vc_dark_hi, p_basis
		)
		ArchPrimitivesScript.add_cylinder(
			st_gold, p_basis * Vector3(0.0, -0.48, 0.60),
			0.052, 0.052, 0.08, 10, true, true, vc_gold_lo, vc_gold_hi, p_basis
		)

	var dark_mat: Material = MaterialLibraryScript.get_dark_metal()
	var gold_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_dark, dark_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, gold_mat, mesh, false)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_status_ring_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_dispenser_status_ring_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_glow: Color = _vc(1.0, 0.0, 0.0, 0.0)
	var ring_segs: int = 24
	var r_ring: float = 0.585
	var seg_w: float = TAU * r_ring / float(ring_segs) * 1.04
	for i: int in range(ring_segs):
		var ang: float = TAU * (float(i) + 0.5) / float(ring_segs)
		var r_basis := Basis(Vector3.UP, ang)
		ArchPrimitivesScript.add_box(
			st, r_basis * Vector3(0.0, -0.552, r_ring),
			Vector3(seg_w, 0.026, 0.024), vc_glow, vc_glow, 1.0, r_basis
		)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, null, null, false)
	_mesh_cache[cache_key] = mesh
	return mesh


static func _get_or_build_shutter_blade_mesh() -> ArrayMesh:
	var cache_key: StringName = &"faraday_dispenser_shutter_blade_v1"
	if _mesh_cache.has(cache_key):
		var cached: Variant = _mesh_cache[cache_key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_dark: Color = _vc(0.86, 0.08, 0.0, 0.0)
	var vc_gold: Color = _vc(1.0, 0.04, 0.0, 0.25)

	# Wedge-shaped iris shutter blade oriented from center (-Z) toward outer rim (+Z)
	var wedge_rot := Basis(Vector3.RIGHT, -PI * 0.5)
	ArchPrimitivesScript.add_tapered_prism(
		st_dark, Vector3(0.0, 0.0, 0.24),
		Vector2(0.50, 0.022), Vector2(0.05, 0.016), 0.45,
		vc_dark, vc_dark, 1.2, wedge_rot
	)
	ArchPrimitivesScript.add_box(
		st_gold, Vector3(0.0, -0.014, 0.02),
		Vector3(0.06, 0.012, 0.36), vc_gold, vc_gold, 1.4
	)

	var dark_mat: Material = MaterialLibraryScript.get_dark_metal()
	var gold_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_dark, dark_mat, null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, gold_mat, mesh, false)
	_mesh_cache[cache_key] = mesh
	return mesh
