class_name FloorPedestalPad
extends StaticBody3D
## Heavy architectural floor pressure plate and Faraday capacitor socket pedestal.
## Self-constructs Indiana limestone & dark steel collar geometry, depressing bronze
## plunger plate, per-instance emissive status rim, status OmniLight3D, and Jolt 3D
## trigger Area3D supporting pressure_plate, capacitor_socket, and player_only modes.

signal pad_state_changed(pad_id: StringName, is_active: bool)

const MODE_PRESSURE_PLATE: StringName = &"pressure_plate"
const MODE_CAPACITOR_SOCKET: StringName = &"capacitor_socket"
const MODE_PLAYER_ONLY: StringName = &"player_only"

const GROUP_PUZZLE_PADS: StringName = &"puzzle_pads"
const GROUP_PLAYER: StringName = &"player"
const GROUP_FARADAY_CUBES: StringName = &"faraday_cubes"
const GROUP_PUZZLE_CUBES: StringName = &"puzzle_cubes"

const DEFAULT_MIN_ACTIVATION_MASS_KG: float = 10.0
const PLUNGER_REST_Y: float = 0.0
const PLUNGER_DEPRESSED_Y: float = -0.055
const PLUNGER_SPEED_MPS: float = 0.45
const SOCKET_CENTER_EPSILON_M: float = 0.006
const SOCKET_PULL_GAIN: float = 6.5
const SOCKET_MAX_PULL_SPEED_MPS: float = 2.2
const SOCKET_MIN_CREEP_SPEED_MPS: float = 0.18
const MIN_RESTING_GRAVITY_SCALE: float = 0.05

const COLOR_INACTIVE_CRIMSON: Color = Color(0.62, 0.12, 0.16, 1.0)
const ENERGY_INACTIVE: float = 0.9
const COLOR_ACTIVE_GOLD: Color = Color(1.0, 0.74, 0.14, 1.0)
const ENERGY_ACTIVE: float = 3.6

const AUDIO_AUTOLOAD_PATH: String = "/root/AudioSynthesizer"
const SFX_PAD_CLICK: StringName = &"sfx_ui_click"
const SFX_VOLUME_DB: float = -2.0
const SFX_PITCH_ACTIVATE: float = 1.28
const SFX_PITCH_DEACTIVATE: float = 0.84

@export var pad_id: StringName = &"PAD_01"

@export var pad_mode: StringName = &"pressure_plate":
	set(value):
		pad_mode = _sanitize_pad_mode(value)
		if _ready_done:
			_refresh_pad_state_and_energization(true)

@export var requires_charged_cube: bool = false:
	set(value):
		requires_charged_cube = value
		if _ready_done:
			_refresh_pad_state_and_energization(true)

@export var energizes_resting_cube: bool = false:
	set(value):
		energizes_resting_cube = value
		if _ready_done:
			_refresh_pad_state_and_energization(true)

@export var min_activation_mass_kg: float = DEFAULT_MIN_ACTIVATION_MASS_KG:
	set(value):
		if is_finite(value) and value >= 0.0:
			min_activation_mass_kg = value
		else:
			min_activation_mass_kg = DEFAULT_MIN_ACTIVATION_MASS_KG
		if _ready_done:
			_refresh_pad_state_and_energization(true)

var _constructed: bool = false
var _ready_done: bool = false
var _is_active: bool = false

var _base_collar_mesh: MeshInstance3D = null
var _pad_collider: CollisionShape3D = null
var _plunger_pivot: Node3D = null
var _plunger_mesh: MeshInstance3D = null
var _status_rim_mesh: MeshInstance3D = null
var _status_rim_mat: StandardMaterial3D = null
var _status_light: OmniLight3D = null
var _trigger_area: Area3D = null
var _trigger_shape: CollisionShape3D = null

## Keyed by int instance_id -> WeakRef so freed nodes never trigger invalid Variant comparisons.
var _tracked_bodies: Dictionary = {}
var _energized_cubes: Dictionary = {}


func _ready() -> void:
	if not _constructed:
		_build_pedestal_hierarchy()

	PhysicsLayers.configure_static(self)
	if not is_in_group(GROUP_PUZZLE_PADS):
		add_to_group(GROUP_PUZZLE_PADS)

	_connect_trigger_signals()
	_merge_overlapping_bodies()
	_refresh_pad_state_and_energization(false)

	if _plunger_pivot != null and is_instance_valid(_plunger_pivot):
		var start_y: float = PLUNGER_DEPRESSED_Y if _is_active else PLUNGER_REST_Y
		_plunger_pivot.position = Vector3(0.0, start_y, 0.0)

	_apply_status_visuals()
	_ready_done = true


func _exit_tree() -> void:
	_disconnect_trigger_signals()
	_deenergize_all_cubes()
	_tracked_bodies.clear()
	_ready_done = false
	request_ready()


func _physics_process(delta: float) -> void:
	if not position.is_finite():
		position = Vector3.ZERO

	var dt: float = 0.0
	if is_finite(delta) and delta > 0.0:
		dt = minf(delta, 0.1)

	_merge_overlapping_bodies()
	_refresh_pad_state_and_energization(true)

	if dt > 0.0:
		_animate_plunger(dt)
		if pad_mode == MODE_CAPACITOR_SOCKET:
			_apply_socket_magnetic_centering(dt)


# ==============================================================================
# Public Contract
# ==============================================================================

func is_powered() -> bool:
	return _is_active


func is_active() -> bool:
	return _is_active


func get_occupying_cube() -> Node3D:
	_merge_overlapping_bodies()
	var valid_bodies: Array[Node3D] = _collect_valid_tracked_bodies()
	var safe_min_mass: float = _get_safe_min_mass()

	# First pass: explicit puzzle / Faraday cube group members not currently carried.
	for body_node: Node3D in valid_bodies:
		if body_node.is_in_group(GROUP_PLAYER):
			continue
		if _is_body_carried(body_node):
			continue
		if _is_in_cube_groups(body_node):
			return body_node

	# Second pass: uncarried RigidBody3D props meeting mass validity.
	for body_node: Node3D in valid_bodies:
		if body_node.is_in_group(GROUP_PLAYER):
			continue
		if _is_body_carried(body_node):
			continue
		if body_node is RigidBody3D:
			var rb: RigidBody3D = body_node as RigidBody3D
			var rb_mass: float = rb.mass
			if not is_finite(rb_mass) or rb_mass <= 0.0:
				continue
			if pad_mode == MODE_PRESSURE_PLATE and rb_mass < safe_min_mass:
				continue
			return body_node

	return null


# ==============================================================================
# Procedural Hierarchy, Multi-Surface Geometry & Per-Instance Materials
# ==============================================================================

func _build_pedestal_hierarchy() -> void:
	_constructed = true

	_base_collar_mesh = get_node_or_null("BaseCollarMesh") as MeshInstance3D
	if _base_collar_mesh == null:
		_base_collar_mesh = MeshInstance3D.new()
		_base_collar_mesh.name = "BaseCollarMesh"
		add_child(_base_collar_mesh)
	_base_collar_mesh.mesh = _build_base_collar_array_mesh()

	_pad_collider = get_node_or_null("PadCollider") as CollisionShape3D
	if _pad_collider == null:
		_pad_collider = CollisionShape3D.new()
		_pad_collider.name = "PadCollider"
		add_child(_pad_collider)
	var base_box := BoxShape3D.new()
	base_box.size = Vector3(1.8, 0.14, 1.8)
	_pad_collider.shape = base_box
	_pad_collider.position = Vector3(0.0, 0.07, 0.0)

	_plunger_pivot = get_node_or_null("PlungerPivot") as Node3D
	if _plunger_pivot == null:
		_plunger_pivot = Node3D.new()
		_plunger_pivot.name = "PlungerPivot"
		_plunger_pivot.position = Vector3.ZERO
		add_child(_plunger_pivot)

	_plunger_mesh = _plunger_pivot.get_node_or_null("PlungerMesh") as MeshInstance3D
	if _plunger_mesh == null:
		_plunger_mesh = MeshInstance3D.new()
		_plunger_mesh.name = "PlungerMesh"
		_plunger_pivot.add_child(_plunger_mesh)
	_plunger_mesh.mesh = _build_plunger_array_mesh()

	_status_rim_mat = _create_status_rim_material()
	_status_rim_mesh = _plunger_pivot.get_node_or_null("StatusRimMesh") as MeshInstance3D
	if _status_rim_mesh == null:
		_status_rim_mesh = MeshInstance3D.new()
		_status_rim_mesh.name = "StatusRimMesh"
		_plunger_pivot.add_child(_status_rim_mesh)
	_status_rim_mesh.mesh = _build_status_rim_array_mesh(_status_rim_mat)
	_status_rim_mesh.material_override = _status_rim_mat

	_status_light = get_node_or_null("PadStatusLight") as OmniLight3D
	if _status_light == null:
		_status_light = OmniLight3D.new()
		_status_light.name = "PadStatusLight"
		add_child(_status_light)
	_status_light.shadow_enabled = false
	_status_light.omni_range = 2.8
	_status_light.position = Vector3(0.0, 0.28, 0.0)
	_status_light.light_color = COLOR_INACTIVE_CRIMSON
	_status_light.light_energy = ENERGY_INACTIVE

	_trigger_area = get_node_or_null("PadTriggerArea") as Area3D
	if _trigger_area == null:
		_trigger_area = Area3D.new()
		_trigger_area.name = "PadTriggerArea"
		add_child(_trigger_area)
	_trigger_area.collision_layer = 0
	_trigger_area.collision_mask = (
		PhysicsLayers.PLAYER_BODY
		| PhysicsLayers.DYNAMIC_PROPS
		| PhysicsLayers.ENEMIES_NPCS
	)
	_trigger_area.monitoring = true
	_trigger_area.monitorable = false

	_trigger_shape = _trigger_area.get_node_or_null("PadTriggerShape") as CollisionShape3D
	if _trigger_shape == null:
		_trigger_shape = CollisionShape3D.new()
		_trigger_shape.name = "PadTriggerShape"
		_trigger_area.add_child(_trigger_shape)
	var trig_box := BoxShape3D.new()
	trig_box.size = Vector3(1.42, 0.56, 1.42)
	_trigger_shape.shape = trig_box
	_trigger_shape.position = Vector3(0.0, 0.35, 0.0)


func _create_status_rim_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.roughness = 0.28
	mat.metallic = 0.15
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	mat.albedo_color = COLOR_INACTIVE_CRIMSON
	mat.emission = COLOR_INACTIVE_CRIMSON
	mat.emission_energy_multiplier = ENERGY_INACTIVE
	return mat


func _build_base_collar_array_mesh() -> ArrayMesh:
	# Surface 0: Beveled 1.8m x 1.8m Indiana limestone plinth tapering to 1.68m x 1.68m
	# over y = 0.0..0.11m, plus sculpted corner architectural accents.
	var st_lime: SurfaceTool = ArchPrimitives.begin_surface()
	var vc_lime_bot: Color = ArchPrimitives.encode_vcolor(0.68, 0.20, 0.0, 0.0)
	var vc_lime_mid: Color = ArchPrimitives.encode_vcolor(0.88, 0.10, 0.0, 0.0)
	var vc_lime_top: Color = ArchPrimitives.encode_vcolor(1.00, 0.05, 0.0, 0.0)

	ArchPrimitives.add_tapered_prism(
		st_lime,
		Vector3(0.0, 0.0, 0.0),
		Vector2(1.80, 1.80),
		Vector2(1.70, 1.70),
		0.066,
		vc_lime_bot,
		vc_lime_mid,
		1.0
	)

	# 4 perimeter coping rails rising to y = 0.110m (1.68m outer, 1.40m inner well).
	ArchPrimitives.add_tapered_prism(
		st_lime,
		Vector3(0.0, 0.066, -0.7725),
		Vector2(1.70, 0.155),
		Vector2(1.68, 0.140),
		0.044,
		vc_lime_mid,
		vc_lime_top,
		1.0
	)
	ArchPrimitives.add_tapered_prism(
		st_lime,
		Vector3(0.0, 0.066, 0.7725),
		Vector2(1.70, 0.155),
		Vector2(1.68, 0.140),
		0.044,
		vc_lime_mid,
		vc_lime_top,
		1.0
	)
	ArchPrimitives.add_tapered_prism(
		st_lime,
		Vector3(-0.7725, 0.066, 0.0),
		Vector2(0.155, 1.39),
		Vector2(0.140, 1.40),
		0.044,
		vc_lime_mid,
		vc_lime_top,
		1.0
	)
	ArchPrimitives.add_tapered_prism(
		st_lime,
		Vector3(0.7725, 0.066, 0.0),
		Vector2(0.155, 1.39),
		Vector2(0.140, 1.40),
		0.044,
		vc_lime_mid,
		vc_lime_top,
		1.0
	)

	# 4 corner architectural lug accents cleanly framing the outer steel collar corners.
	var corner_signs: Array[float] = [-1.0, 1.0]
	for sx: float in corner_signs:
		for sz: float in corner_signs:
			ArchPrimitives.add_tapered_prism(
				st_lime,
				Vector3(sx * 0.854, 0.066, sz * 0.854),
				Vector2(0.084, 0.084),
				Vector2(0.064, 0.064),
				0.062,
				vc_lime_mid,
				vc_lime_top,
				1.0
			)

	var lime_mat: Material = MaterialLibrary.get_indiana_limestone(&"trim")
	var mesh: ArrayMesh = ArchPrimitives.commit_surface(st_lime, lime_mat, null, false, 38.0)

	# Surface 1: Dark steel recessed collar frame reaching y = 0.14m (1.64m x 1.64m outer
	# rim framing 1.38m x 1.38m plunger well) + dark recessed floor plate at y = 0.08m.
	var st_steel: SurfaceTool = ArchPrimitives.begin_surface()
	var vc_well_bot: Color = ArchPrimitives.encode_vcolor(0.42, 0.18, 0.0, 0.1)
	var vc_well_top: Color = ArchPrimitives.encode_vcolor(0.56, 0.14, 0.0, 0.1)
	var vc_steel_bot: Color = ArchPrimitives.encode_vcolor(0.74, 0.12, 0.0, 0.1)
	var vc_steel_top: Color = ArchPrimitives.encode_vcolor(0.98, 0.06, 0.0, 0.1)

	# Recessed well floor plate with top face at y = 0.080m (strictly above 0.066m limestone slab).
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.0, 0.074, 0.0),
		Vector3(1.40, 0.012, 1.40),
		vc_well_bot,
		vc_well_top,
		1.0
	)

	# Inner well vertical steel liner walls (y = 0.080..0.111m).
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.0, 0.0955, -0.697),
		Vector3(1.408, 0.031, 0.014),
		vc_well_top,
		vc_steel_bot,
		1.0
	)
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.0, 0.0955, 0.697),
		Vector3(1.408, 0.031, 0.014),
		vc_well_top,
		vc_steel_bot,
		1.0
	)
	ArchPrimitives.add_box(
		st_steel,
		Vector3(-0.697, 0.0955, 0.0),
		Vector3(0.014, 0.031, 1.380),
		vc_well_top,
		vc_steel_bot,
		1.0
	)
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.697, 0.0955, 0.0),
		Vector3(0.014, 0.031, 1.380),
		vc_well_top,
		vc_steel_bot,
		1.0
	)

	# Upper dark steel collar frame reaching y = 0.140m (1.64m x 1.64m outer, 1.38m x 1.38m well).
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.0, 0.1255, -0.755),
		Vector3(1.64, 0.029, 0.130),
		vc_steel_bot,
		vc_steel_top,
		1.0
	)
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.0, 0.1255, 0.755),
		Vector3(1.64, 0.029, 0.130),
		vc_steel_bot,
		vc_steel_top,
		1.0
	)
	ArchPrimitives.add_box(
		st_steel,
		Vector3(-0.755, 0.1255, 0.0),
		Vector3(0.130, 0.029, 1.380),
		vc_steel_bot,
		vc_steel_top,
		1.0
	)
	ArchPrimitives.add_box(
		st_steel,
		Vector3(0.755, 0.1255, 0.0),
		Vector3(0.130, 0.029, 1.380),
		vc_steel_bot,
		vc_steel_top,
		1.0
	)

	var steel_mat: Material = MaterialLibrary.get_dark_metal()
	mesh = ArchPrimitives.commit_surface(st_steel, steel_mat, mesh, false, 38.0)
	return mesh


func _build_plunger_array_mesh() -> ArrayMesh:
	# Beveled bronze pressure plate (~1.34m x 0.058m x 1.34m spanning y = 0.137..0.195m)
	# so depressing by -0.055m brings top flush to y = 0.140m and bottom to y = 0.082m
	# cleanly above the y = 0.080m recessed steel floor with zero Z-fighting.
	var st_bronze: SurfaceTool = ArchPrimitives.begin_surface()
	var vc_bot: Color = ArchPrimitives.encode_vcolor(0.72, 0.12, 0.0, 0.2)
	var vc_mid: Color = ArchPrimitives.encode_vcolor(0.90, 0.08, 0.0, 0.2)
	var vc_top: Color = ArchPrimitives.encode_vcolor(1.00, 0.04, 0.0, 0.2)

	ArchPrimitives.add_box(
		st_bronze,
		Vector3(0.0, 0.148, 0.0),
		Vector3(1.34, 0.022, 1.34),
		vc_bot,
		vc_mid,
		1.0
	)
	ArchPrimitives.add_tapered_prism(
		st_bronze,
		Vector3(0.0, 0.159, 0.0),
		Vector2(1.22, 1.22),
		Vector2(1.14, 1.14),
		0.036,
		vc_mid,
		vc_top,
		1.0
	)

	var bronze_mat: Material = MaterialLibrary.get_bronze_gold_metal()
	return ArchPrimitives.commit_surface(st_bronze, bronze_mat, null, false, 38.0)


func _build_status_rim_array_mesh(rim_mat: StandardMaterial3D) -> ArrayMesh:
	var st_rim: SurfaceTool = ArchPrimitives.begin_surface()
	var vc_rim: Color = ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.3)

	ArchPrimitives.add_box(
		st_rim,
		Vector3(0.0, 0.173, -0.642),
		Vector3(1.334, 0.026, 0.050),
		vc_rim,
		vc_rim,
		1.0
	)
	ArchPrimitives.add_box(
		st_rim,
		Vector3(0.0, 0.173, 0.642),
		Vector3(1.334, 0.026, 0.050),
		vc_rim,
		vc_rim,
		1.0
	)
	ArchPrimitives.add_box(
		st_rim,
		Vector3(-0.642, 0.173, 0.0),
		Vector3(0.050, 0.026, 1.234),
		vc_rim,
		vc_rim,
		1.0
	)
	ArchPrimitives.add_box(
		st_rim,
		Vector3(0.642, 0.173, 0.0),
		Vector3(0.050, 0.026, 1.234),
		vc_rim,
		vc_rim,
		1.0
	)

	return ArchPrimitives.commit_surface(st_rim, rim_mat, null, false, 38.0)


# ==============================================================================
# Trigger Signal Wiring & Tracked Body Management
# ==============================================================================

func _connect_trigger_signals() -> void:
	if _trigger_area == null or not is_instance_valid(_trigger_area):
		return
	if not _trigger_area.body_entered.is_connected(_on_trigger_body_entered):
		_trigger_area.body_entered.connect(_on_trigger_body_entered)
	if not _trigger_area.body_exited.is_connected(_on_trigger_body_exited):
		_trigger_area.body_exited.connect(_on_trigger_body_exited)


func _disconnect_trigger_signals() -> void:
	if _trigger_area == null or not is_instance_valid(_trigger_area):
		return
	if _trigger_area.body_entered.is_connected(_on_trigger_body_entered):
		_trigger_area.body_entered.disconnect(_on_trigger_body_entered)
	if _trigger_area.body_exited.is_connected(_on_trigger_body_exited):
		_trigger_area.body_exited.disconnect(_on_trigger_body_exited)


func _on_trigger_body_entered(body: Node3D) -> void:
	if body == null or not is_instance_valid(body):
		return
	if body == self or not body.is_inside_tree():
		return
	var inst_id: int = body.get_instance_id()
	_tracked_bodies[inst_id] = weakref(body)
	if _ready_done:
		_refresh_pad_state_and_energization(true)


func _on_trigger_body_exited(body: Node3D) -> void:
	if body != null and is_instance_valid(body):
		var inst_id: int = body.get_instance_id()
		_tracked_bodies.erase(inst_id)
	if _ready_done:
		_refresh_pad_state_and_energization(true)


func _merge_overlapping_bodies() -> void:
	if _trigger_area == null or not is_instance_valid(_trigger_area):
		return
	if not _trigger_area.is_inside_tree() or not _trigger_area.monitoring:
		return
	var overlaps: Array[Node3D] = _trigger_area.get_overlapping_bodies()
	for ov: Node3D in overlaps:
		if ov == null or not is_instance_valid(ov):
			continue
		if ov == self or not ov.is_inside_tree():
			continue
		var ov_id: int = ov.get_instance_id()
		if not _tracked_bodies.has(ov_id):
			_tracked_bodies[ov_id] = weakref(ov)


func _collect_valid_tracked_bodies() -> Array[Node3D]:
	var valid_list: Array[Node3D] = []
	var stale_keys: Array[int] = []

	for key_var: Variant in _tracked_bodies.keys():
		var inst_id: int = int(key_var)
		var wr_var: Variant = _tracked_bodies.get(inst_id, null)
		if wr_var == null or not (wr_var is WeakRef):
			stale_keys.append(inst_id)
			continue
		var ref_val: Variant = (wr_var as WeakRef).get_ref()
		if ref_val == null or not is_instance_valid(ref_val):
			stale_keys.append(inst_id)
			continue
		if not (ref_val is Node3D):
			stale_keys.append(inst_id)
			continue
		var body_node: Node3D = ref_val as Node3D
		if body_node == self or not body_node.is_inside_tree():
			stale_keys.append(inst_id)
			continue
		valid_list.append(body_node)

	for dead_id: int in stale_keys:
		_tracked_bodies.erase(dead_id)

	return valid_list


# ==============================================================================
# Mode Evaluation, Cube Energization, Visuals & Audio
# ==============================================================================

func _refresh_pad_state_and_energization(allow_audio: bool) -> void:
	var valid_bodies: Array[Node3D] = _collect_valid_tracked_bodies()
	_sync_cube_energization(valid_bodies)

	var next_active: bool = false
	for body_node: Node3D in valid_bodies:
		if _does_body_activate_pad(body_node):
			next_active = true
			break

	if next_active != _is_active:
		_is_active = next_active
		_apply_status_visuals()
		if allow_audio and _ready_done:
			_play_state_change_sfx(_is_active)
		pad_state_changed.emit(pad_id, _is_active)


func _does_body_activate_pad(body_node: Node3D) -> bool:
	if body_node == null or not is_instance_valid(body_node):
		return false
	if not body_node.is_inside_tree() or body_node == self:
		return false

	var is_player_body: bool = body_node.is_in_group(GROUP_PLAYER)
	var safe_min_mass: float = _get_safe_min_mass()

	match pad_mode:
		MODE_PLAYER_ONLY:
			return is_player_body

		MODE_CAPACITOR_SOCKET:
			if is_player_body:
				return false
			if _is_body_carried(body_node):
				return false
			var is_socket_cube: bool = _is_in_cube_groups(body_node)
			if not is_socket_cube and (body_node is RigidBody3D):
				var rb_sock: RigidBody3D = body_node as RigidBody3D
				is_socket_cube = is_finite(rb_sock.mass) and rb_sock.mass > 0.0
			if not is_socket_cube:
				return false
			if requires_charged_cube:
				return _is_body_charged(body_node)
			return true

		_:
			# MODE_PRESSURE_PLATE
			if requires_charged_cube:
				if is_player_body or _is_body_carried(body_node):
					return false
				var in_groups: bool = _is_in_cube_groups(body_node)
				if not in_groups:
					if not (body_node is RigidBody3D):
						return false
					var rb_req: RigidBody3D = body_node as RigidBody3D
					if not is_finite(rb_req.mass) or rb_req.mass < safe_min_mass:
						return false
				return _is_body_charged(body_node)
			else:
				if is_player_body:
					return true
				if _is_body_carried(body_node):
					return false
				if _is_in_cube_groups(body_node):
					return true
				if body_node is RigidBody3D:
					var rb_plate: RigidBody3D = body_node as RigidBody3D
					return is_finite(rb_plate.mass) and rb_plate.mass >= safe_min_mass
				return false


func _sync_cube_energization(valid_bodies: Array[Node3D]) -> void:
	var should_energize_mode: bool = (pad_mode == MODE_CAPACITOR_SOCKET and energizes_resting_cube)
	var eligible_ids: Dictionary = {}

	if should_energize_mode:
		for body_node: Node3D in valid_bodies:
			if body_node.is_in_group(GROUP_PLAYER):
				continue
			if not _is_cube_candidate_for_socket(body_node):
				continue
			if not _is_cube_resting_uncarried(body_node):
				continue
			if not body_node.has_method(&"set_pad_energized"):
				continue
			var cube_id: int = body_node.get_instance_id()
			eligible_ids[cube_id] = body_node
			var already_tracked: bool = _energized_cubes.has(cube_id)
			var needs_charge_refresh: bool = (
				body_node.has_method(&"is_charged")
				and not bool(body_node.call(&"is_charged"))
			)
			if not already_tracked or needs_charge_refresh:
				body_node.call(&"set_pad_energized", true)
			_energized_cubes[cube_id] = weakref(body_node)

	var remove_ids: Array[int] = []
	for key_var: Variant in _energized_cubes.keys():
		var tracked_id: int = int(key_var)
		if eligible_ids.has(tracked_id):
			continue
		remove_ids.append(tracked_id)
		var wr_var: Variant = _energized_cubes.get(tracked_id, null)
		if wr_var != null and (wr_var is WeakRef):
			var cube_ref: Variant = (wr_var as WeakRef).get_ref()
			if cube_ref != null and is_instance_valid(cube_ref):
				var cube_obj: Object = cube_ref as Object
				if cube_obj.has_method(&"set_pad_energized"):
					cube_obj.call(&"set_pad_energized", false)

	for rem_id: int in remove_ids:
		_energized_cubes.erase(rem_id)


func _deenergize_all_cubes() -> void:
	for key_var: Variant in _energized_cubes.keys():
		var tracked_id: int = int(key_var)
		var wr_var: Variant = _energized_cubes.get(tracked_id, null)
		if wr_var != null and (wr_var is WeakRef):
			var cube_ref: Variant = (wr_var as WeakRef).get_ref()
			if cube_ref != null and is_instance_valid(cube_ref):
				var cube_obj: Object = cube_ref as Object
				if cube_obj.has_method(&"set_pad_energized"):
					cube_obj.call(&"set_pad_energized", false)
	_energized_cubes.clear()


func _animate_plunger(dt: float) -> void:
	if _plunger_pivot == null or not is_instance_valid(_plunger_pivot):
		return
	if not _plunger_pivot.position.is_finite():
		_plunger_pivot.position = Vector3.ZERO
	var target_y: float = PLUNGER_DEPRESSED_Y if _is_active else PLUNGER_REST_Y
	var next_y: float = move_toward(_plunger_pivot.position.y, target_y, PLUNGER_SPEED_MPS * dt)
	_plunger_pivot.position = Vector3(0.0, next_y, 0.0)


func _apply_socket_magnetic_centering(dt: float) -> void:
	if not is_inside_tree() or not global_position.is_finite():
		return

	var pad_gx: float = global_position.x
	var pad_gz: float = global_position.z
	var valid_bodies: Array[Node3D] = _collect_valid_tracked_bodies()

	for cube_node: Node3D in valid_bodies:
		if cube_node.is_in_group(GROUP_PLAYER):
			continue
		if not _is_cube_candidate_for_socket(cube_node):
			continue
		if not _is_cube_resting_uncarried(cube_node):
			continue
		if not cube_node.global_position.is_finite():
			continue

		var cur_pos: Vector3 = cube_node.global_position
		var dx: float = pad_gx - cur_pos.x
		var dz: float = pad_gz - cur_pos.z
		var dist_xz: float = sqrt(dx * dx + dz * dz)
		if not is_finite(dist_xz):
			continue

		if cube_node is RigidBody3D:
			var rb: RigidBody3D = cube_node as RigidBody3D
			var cur_vel: Vector3 = rb.linear_velocity
			if not cur_vel.is_finite():
				cur_vel = Vector3.ZERO

			if dist_xz > SOCKET_CENTER_EPSILON_M:
				rb.sleeping = false
				var raw_vx: float = clampf(dx * SOCKET_PULL_GAIN, -SOCKET_MAX_PULL_SPEED_MPS, SOCKET_MAX_PULL_SPEED_MPS)
				var raw_vz: float = clampf(dz * SOCKET_PULL_GAIN, -SOCKET_MAX_PULL_SPEED_MPS, SOCKET_MAX_PULL_SPEED_MPS)
				var target_spd: float = sqrt(raw_vx * raw_vx + raw_vz * raw_vz)
				var max_no_overshoot: float = (dist_xz / maxf(dt, 0.001)) + 0.085
				var desired_spd: float = clampf(target_spd + 0.12, SOCKET_MIN_CREEP_SPEED_MPS, SOCKET_MAX_PULL_SPEED_MPS)
				desired_spd = minf(desired_spd, max_no_overshoot)
				var inv_dist: float = 1.0 / dist_xz
				var target_vx: float = dx * inv_dist * desired_spd
				var target_vz: float = dz * inv_dist * desired_spd
				var blend: float = clampf(72.0 * dt, 0.75, 1.0)
				var next_vx: float = lerpf(cur_vel.x, target_vx, blend)
				var next_vz: float = lerpf(cur_vel.z, target_vz, blend)
				rb.linear_velocity = Vector3(next_vx, cur_vel.y, next_vz)
			else:
				var damp_step: float = 18.0 * dt
				var damped_vx: float = move_toward(cur_vel.x, 0.0, damp_step)
				var damped_vz: float = move_toward(cur_vel.z, 0.0, damp_step)
				rb.linear_velocity = Vector3(damped_vx, cur_vel.y, damped_vz)
		else:
			if dist_xz > SOCKET_CENTER_EPSILON_M:
				var mock_spd: float = clampf(dist_xz * SOCKET_PULL_GAIN + 0.18, 0.28, SOCKET_MAX_PULL_SPEED_MPS)
				var next_xz: Vector2 = Vector2(cur_pos.x, cur_pos.z).move_toward(
					Vector2(pad_gx, pad_gz),
					mock_spd * dt
				)
				cube_node.global_position = Vector3(next_xz.x, cur_pos.y, next_xz.y)


func _apply_status_visuals() -> void:
	var target_col: Color = COLOR_ACTIVE_GOLD if _is_active else COLOR_INACTIVE_CRIMSON
	var target_energy: float = ENERGY_ACTIVE if _is_active else ENERGY_INACTIVE

	if _status_rim_mat != null:
		_status_rim_mat.albedo_color = target_col
		_status_rim_mat.emission = target_col
		_status_rim_mat.emission_energy_multiplier = target_energy

	if _status_light != null and is_instance_valid(_status_light):
		_status_light.light_color = target_col
		_status_light.light_energy = target_energy


func _play_state_change_sfx(activated: bool) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null(AUDIO_AUTOLOAD_PATH)
	if audio == null or not is_instance_valid(audio):
		return
	if not audio.has_method(&"play_sfx_3d"):
		return
	var sfx_pos: Vector3 = global_position if global_position.is_finite() else Vector3.ZERO
	var pitch: float = SFX_PITCH_ACTIVATE if activated else SFX_PITCH_DEACTIVATE
	audio.call(&"play_sfx_3d", SFX_PAD_CLICK, sfx_pos, SFX_VOLUME_DB, pitch)


# ==============================================================================
# Duck-Typed Cube State & Sanitization Helpers
# ==============================================================================

static func _sanitize_pad_mode(raw_mode: StringName) -> StringName:
	var norm: String = String(raw_mode).strip_edges().to_lower()
	match norm:
		"capacitor_socket":
			return MODE_CAPACITOR_SOCKET
		"player_only":
			return MODE_PLAYER_ONLY
		_:
			return MODE_PRESSURE_PLATE


func _get_safe_min_mass() -> float:
	if is_finite(min_activation_mass_kg) and min_activation_mass_kg >= 0.0:
		return min_activation_mass_kg
	return DEFAULT_MIN_ACTIVATION_MASS_KG


static func _is_in_cube_groups(body_node: Node3D) -> bool:
	return (
		body_node.is_in_group(GROUP_FARADAY_CUBES)
		or body_node.is_in_group(GROUP_PUZZLE_CUBES)
		or body_node.has_method(&"set_pad_energized")
	)


static func _is_cube_candidate_for_socket(body_node: Node3D) -> bool:
	if _is_in_cube_groups(body_node):
		return true
	if body_node is RigidBody3D:
		var rb: RigidBody3D = body_node as RigidBody3D
		return is_finite(rb.mass) and rb.mass > 0.0
	return false


static func _is_body_charged(body_node: Node3D) -> bool:
	if not body_node.has_method(&"is_charged"):
		return false
	var raw_res: Variant = body_node.call(&"is_charged")
	return bool(raw_res)


static func _is_body_carried(body_node: Node3D) -> bool:
	if not body_node.has_method(&"is_carried"):
		return false
	var raw_res: Variant = body_node.call(&"is_carried")
	return bool(raw_res)


static func _is_cube_resting_uncarried(cube_node: Node3D) -> bool:
	if _is_body_carried(cube_node):
		return false
	if cube_node is RigidBody3D:
		var rb: RigidBody3D = cube_node as RigidBody3D
		if rb.freeze:
			return false
		if not is_finite(rb.gravity_scale) or rb.gravity_scale <= MIN_RESTING_GRAVITY_SCALE:
			return false
		return true

	var raw_freeze: Variant = cube_node.get("freeze")
	if raw_freeze is bool and (raw_freeze as bool):
		return false
	var raw_gs: Variant = cube_node.get("gravity_scale")
	if raw_gs is float or raw_gs is int:
		var gs_val: float = float(raw_gs)
		if not is_finite(gs_val) or gs_val <= MIN_RESTING_GRAVITY_SCALE:
			return false
	return true
