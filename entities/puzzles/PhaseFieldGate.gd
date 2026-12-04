class_name PhaseFieldGate
extends Node3D
## Multi-mode systemic energy barrier and walkable hard-light bridge for puzzle chambers.
## Supports three distinct Jolt 3D selective-permeability field modes:
##   - &"emancipation": Cyan fizzler; Player, Player weapons & lasers pass; vaporizes FaradayCubes & stops enemy fire.
##   - &"crimson_hardlight": Crimson barrier/bridge; blocks Player, Enemies, Cubes & standard weapons; Railgun & lasers pierce.
##   - &"amber_dronescreen": Purdue Amber security screen; blocks Player & Enemies; FaradayCubes, ranged weapons & lasers pass.

signal gate_state_changed(gate_id: StringName, is_active: bool)

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const FIELD_EMANCIPATION: StringName = &"emancipation"
const FIELD_CRIMSON_HARDLIGHT: StringName = &"crimson_hardlight"
const FIELD_AMBER_DRONESCREEN: StringName = &"amber_dronescreen"

const MIN_GATE_WIDTH: float = 0.8
const MIN_GATE_HEIGHT: float = 1.2
const PYLON_HALF_X_OFFSET: float = 0.16
const PYLON_COLLIDER_W: float = 0.32
const PYLON_COLLIDER_D: float = 0.38
const WINDOW_LOWER_TOP_Y: float = 0.82
const WINDOW_UPPER_BOT_Y: float = 1.82
const VAPORIZE_COOLDOWN_SEC: float = 0.35


class _RailPassProxy extends Node:
	var is_damageable: bool = true

	func apply_damage(
		_amount: float,
		_hit_pos: Vector3 = Vector3.ZERO,
		_source: Node = null,
		damage_type: StringName = &"kinetic",
		_is_wp: bool = false
	) -> float:
		if not is_finite(_amount):
			return 0.0
		if damage_type == &"railgun":
			return 0.01
		return 0.0


@export var gate_id: StringName = &"GATE_01":
	set(value):
		gate_id = value if value != &"" else &"GATE_01"

@export var field_type: StringName = FIELD_EMANCIPATION:
	set(value):
		var sanitized: StringName = _sanitize_field_type(value)
		if field_type == sanitized:
			return
		field_type = sanitized
		if _is_built:
			_refresh_field_materials()
			_refresh_colliders_and_visuals()

@export var gate_size: Vector2 = Vector2(3.6, 3.2):
	set(value):
		var safe_x: float = maxf(MIN_GATE_WIDTH, value.x) if is_finite(value.x) else 3.6
		var safe_y: float = maxf(MIN_GATE_HEIGHT, value.y) if is_finite(value.y) else 3.2
		var next_size := Vector2(safe_x, safe_y)
		if gate_size.is_equal_approx(next_size):
			return
		gate_size = next_size
		if _is_built:
			_rebuild_geometry_and_shapes()
			_refresh_colliders_and_visuals()

@export var is_horizontal_bridge: bool = false:
	set(value):
		if is_horizontal_bridge == value:
			return
		is_horizontal_bridge = value
		if _is_built:
			_apply_assembly_orientation()
			_refresh_colliders_and_visuals()

@export var starts_powered: bool = true:
	set(value):
		starts_powered = value
		if not _explicit_powered_set:
			_raw_powered = starts_powered
			if _is_built:
				_update_active_state_and_emit()
			else:
				_last_emitted_active = is_field_active()

@export var invert_power: bool = false:
	set(value):
		if invert_power == value:
			return
		invert_power = value
		if _is_built:
			_update_active_state_and_emit()
		else:
			_last_emitted_active = is_field_active()

@export var allow_quickhack_disrupt: bool = true:
	set(value):
		if allow_quickhack_disrupt == value:
			return
		allow_quickhack_disrupt = value
		if _is_built:
			_sync_hackable_groups()

@export var quickhack_disrupt_sec: float = 6.0:
	set(value):
		if is_finite(value) and value > 0.0:
			quickhack_disrupt_sec = value
		else:
			quickhack_disrupt_sec = 6.0

var _is_built: bool = false
var _raw_powered: bool = true
var _explicit_powered_set: bool = false
var _disrupt_timer: float = 0.0
var _last_emitted_active: bool = true
var _pulse_phase: float = 0.0
var _curtain_flash_timer: float = 0.0
var _cur_w: float = 3.6
var _cur_h: float = 3.2
var _event_bus_connected: bool = false

# Per-cube tracking (stores WeakRef -> PhysicsBody3D for exceptions; float seconds for vaporize guard)
var _registered_cube_ids: Dictionary = {}
var _vaporize_cooldown_by_id: Dictionary = {}

# Scene subtree references (all owned children of PhaseFieldGate)
var _gate_assembly: Node3D = null
var _visual_root: Node3D = null
var _left_pylon_mesh: MeshInstance3D = null
var _right_pylon_mesh: MeshInstance3D = null
var _left_status_mesh: MeshInstance3D = null
var _right_status_mesh: MeshInstance3D = null
var _curtain_mesh: MeshInstance3D = null
var _scanline_mesh: MeshInstance3D = null
var _left_field_light: OmniLight3D = null
var _right_field_light: OmniLight3D = null

var _left_pylon_body: StaticBody3D = null
var _left_pylon_shape: CollisionShape3D = null
var _right_pylon_body: StaticBody3D = null
var _right_pylon_shape: CollisionShape3D = null

var _pylon_hack_area: Area3D = null
var _left_hack_shape: CollisionShape3D = null
var _right_hack_shape: CollisionShape3D = null

var _enemy_shot_blocker_body: StaticBody3D = null
var _enemy_shot_blocker_shape: CollisionShape3D = null
var _emancipation_area: Area3D = null
var _emancipation_shape: CollisionShape3D = null

var _hardlight_blocker_body: StaticBody3D = null
var _hardlight_blocker_shape: CollisionShape3D = null
var _rail_pass_proxy: _RailPassProxy = null

var _dronescreen_lower_body: StaticBody3D = null
var _dronescreen_lower_shape: CollisionShape3D = null
var _dronescreen_middle_body: StaticBody3D = null
var _dronescreen_middle_shape: CollisionShape3D = null
var _dronescreen_upper_body: StaticBody3D = null
var _dronescreen_upper_shape: CollisionShape3D = null
var _proximity_barrier_area: Area3D = null
var _proximity_barrier_shape: CollisionShape3D = null
var _cube_pass_area: Area3D = null
var _cube_pass_shape: CollisionShape3D = null

# Per-instance materials so pulsing/disruption never mutates shared global caches
var _curtain_mat: StandardMaterial3D = null
var _scanline_mat: StandardMaterial3D = null
var _status_mat: StandardMaterial3D = null


static func _sanitize_field_type(raw_type: StringName) -> StringName:
	match raw_type:
		FIELD_EMANCIPATION, FIELD_CRIMSON_HARDLIGHT, FIELD_AMBER_DRONESCREEN:
			return raw_type
		_:
			var norm: String = String(raw_type).strip_edges().to_lower()
			if norm == "crimson_hardlight":
				return FIELD_CRIMSON_HARDLIGHT
			if norm == "amber_dronescreen":
				return FIELD_AMBER_DRONESCREEN
			return FIELD_EMANCIPATION


func _ready() -> void:
	field_type = _sanitize_field_type(field_type)
	var safe_w: float = maxf(MIN_GATE_WIDTH, gate_size.x) if is_finite(gate_size.x) else 3.6
	var safe_h: float = maxf(MIN_GATE_HEIGHT, gate_size.y) if is_finite(gate_size.y) else 3.2
	gate_size = Vector2(safe_w, safe_h)
	if not is_finite(quickhack_disrupt_sec) or quickhack_disrupt_sec <= 0.0:
		quickhack_disrupt_sec = 6.0

	if not _explicit_powered_set:
		_raw_powered = starts_powered

	add_to_group(&"phase_field_gates")

	_build_node_hierarchy()
	_is_built = true
	_sync_hackable_groups()
	_rebuild_geometry_and_shapes()
	_refresh_field_materials()
	_apply_assembly_orientation()

	_last_emitted_active = is_field_active()
	_sync_faraday_cube_exceptions()
	_refresh_colliders_and_visuals()
	_connect_event_bus()
	set_physics_process(true)


func _exit_tree() -> void:
	_disconnect_event_bus()
	if is_instance_valid(_emancipation_area):
		var em_cb := Callable(self, &"_on_emancipation_body_entered")
		if _emancipation_area.body_entered.is_connected(em_cb):
			_emancipation_area.body_entered.disconnect(em_cb)
	if is_instance_valid(_cube_pass_area):
		var cp_cb := Callable(self, &"_on_cube_pass_body_entered")
		if _cube_pass_area.body_entered.is_connected(cp_cb):
			_cube_pass_area.body_entered.disconnect(cp_cb)

	_clear_faraday_cube_exceptions()
	_vaporize_cooldown_by_id.clear()

	if is_instance_valid(_hardlight_blocker_body) and _hardlight_blocker_body.has_meta(&"damage_owner"):
		_hardlight_blocker_body.remove_meta(&"damage_owner")
	if is_instance_valid(_pylon_hack_area) and _pylon_hack_area.has_meta(&"damage_owner"):
		_pylon_hack_area.remove_meta(&"damage_owner")


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	_pulse_phase = fmod(_pulse_phase + dt * 3.4, TAU * 64.0)
	if _curtain_flash_timer > 0.0:
		_curtain_flash_timer = maxf(0.0, _curtain_flash_timer - dt)

	if _disrupt_timer > 0.0:
		_disrupt_timer = maxf(0.0, _disrupt_timer - dt)
		if _disrupt_timer <= 0.0:
			_play_gate_sfx(&"hack_visor", -5.0, 1.18)
			_update_active_state_and_emit()

	if not _vaporize_cooldown_by_id.is_empty():
		var expired_ids: Array[int] = []
		for cid_var: Variant in _vaporize_cooldown_by_id.keys():
			var cid: int = int(cid_var)
			var rem: float = float(_vaporize_cooldown_by_id[cid]) - dt
			if rem <= 0.0:
				expired_ids.append(cid)
			else:
				_vaporize_cooldown_by_id[cid] = rem
		for cid_exp: int in expired_ids:
			_vaporize_cooldown_by_id.erase(cid_exp)

	if not _is_built:
		return

	var active_now: bool = is_field_active()
	if active_now:
		if field_type == FIELD_AMBER_DRONESCREEN:
			_sync_faraday_cube_exceptions()
			_evaluate_dronescreen_blockers()
		elif field_type == FIELD_EMANCIPATION:
			_sync_faraday_cube_exceptions()
			_poll_emancipation_vaporize()

	_animate_field_materials(active_now)


# ==============================================================================
# Public Systemic Puzzle & Combat API
# ==============================================================================

func set_powered(active: bool) -> void:
	_explicit_powered_set = true
	_raw_powered = active
	if _is_built:
		_update_active_state_and_emit()
	else:
		var next_active: bool = is_field_active()
		if next_active != _last_emitted_active:
			_last_emitted_active = next_active
			gate_state_changed.emit(gate_id, next_active)


func is_powered() -> bool:
	return (not _raw_powered) if invert_power else _raw_powered


func get_raw_powered() -> bool:
	return _raw_powered


func is_field_active() -> bool:
	return is_powered() and _disrupt_timer <= 0.0


func get_disrupt_remaining() -> float:
	return maxf(0.0, _disrupt_timer)


func disrupt_field(duration_sec: float = 6.0) -> void:
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return
	var was_active: bool = is_field_active()
	_disrupt_timer = maxf(_disrupt_timer, duration_sec)
	if was_active:
		_play_gate_sfx(&"emp_blast", -4.0, 1.28)
	if _is_built:
		_update_active_state_and_emit()
	else:
		var next_active: bool = is_field_active()
		if next_active != _last_emitted_active:
			_last_emitted_active = next_active
			gate_state_changed.emit(gate_id, next_active)


func apply_quickhack(hack_id: StringName, _hacker: Node = null, _params: Dictionary = {}) -> bool:
	if not allow_quickhack_disrupt:
		return false
	if hack_id == &"hack_short_circuit" or hack_id == &"hack_optic_blind":
		disrupt_field(quickhack_disrupt_sec)
		return true
	return false


func apply_emp(duration_sec: float = 6.0, _damage: float = 0.0, _source: Node = null) -> void:
	if not allow_quickhack_disrupt:
		return
	var dur: float = duration_sec if (is_finite(duration_sec) and duration_sec > 0.0) else quickhack_disrupt_sec
	disrupt_field(dur)


func get_interaction_prompt() -> String:
	if allow_quickhack_disrupt:
		return "Phase-Field Pylon · [Q] Disrupt Field"
	return "Phase-Field Pylon · Hardwired"


func interact(_interactor: Node = null) -> bool:
	if allow_quickhack_disrupt:
		_play_gate_sfx(&"sfx_ui_click", -5.0, 1.05)
	else:
		_play_gate_sfx(&"hack_error", -4.0, 0.95)
	return false


# ==============================================================================
# Subtree Construction & Procedural Obsidian/Copper Pylons + Energy Curtain
# ==============================================================================

func _build_node_hierarchy() -> void:
	_gate_assembly = Node3D.new()
	_gate_assembly.name = "GateAssembly"
	add_child(_gate_assembly)

	_visual_root = Node3D.new()
	_visual_root.name = "VisualRoot"
	_gate_assembly.add_child(_visual_root)

	_curtain_mat = _create_curtain_material()
	_scanline_mat = _create_scanline_material()
	_status_mat = _create_status_material()

	_left_pylon_mesh = MeshInstance3D.new()
	_left_pylon_mesh.name = "LeftPylonMesh"
	_visual_root.add_child(_left_pylon_mesh)

	_right_pylon_mesh = MeshInstance3D.new()
	_right_pylon_mesh.name = "RightPylonMesh"
	_visual_root.add_child(_right_pylon_mesh)

	_left_status_mesh = MeshInstance3D.new()
	_left_status_mesh.name = "LeftStatusMesh"
	_left_status_mesh.material_override = _status_mat
	_left_status_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_left_status_mesh)

	_right_status_mesh = MeshInstance3D.new()
	_right_status_mesh.name = "RightStatusMesh"
	_right_status_mesh.material_override = _status_mat
	_right_status_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_right_status_mesh)

	_curtain_mesh = MeshInstance3D.new()
	_curtain_mesh.name = "CurtainMesh"
	_curtain_mesh.material_override = _curtain_mat
	_curtain_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_curtain_mesh)

	_scanline_mesh = MeshInstance3D.new()
	_scanline_mesh.name = "ScanlineOverlayMesh"
	_scanline_mesh.material_override = _scanline_mat
	_scanline_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual_root.add_child(_scanline_mesh)

	_left_field_light = OmniLight3D.new()
	_left_field_light.name = "LeftFieldLight"
	_left_field_light.shadow_enabled = false
	_left_field_light.omni_attenuation = 1.4
	_visual_root.add_child(_left_field_light)

	_right_field_light = OmniLight3D.new()
	_right_field_light.name = "RightFieldLight"
	_right_field_light.shadow_enabled = false
	_right_field_light.omni_attenuation = 1.4
	_visual_root.add_child(_right_field_light)

	# Solid outer metal emitter pylon colliders (0x01 WORLD_STATIC — NOT laser-permeable!)
	_left_pylon_body = StaticBody3D.new()
	_left_pylon_body.name = "LeftPylonBody"
	PhysicsLayersScript.configure_static(_left_pylon_body)
	_gate_assembly.add_child(_left_pylon_body)
	_left_pylon_shape = CollisionShape3D.new()
	_left_pylon_shape.name = "LeftPylonShape"
	_left_pylon_shape.shape = BoxShape3D.new()
	_left_pylon_body.add_child(_left_pylon_shape)

	_right_pylon_body = StaticBody3D.new()
	_right_pylon_body.name = "RightPylonBody"
	PhysicsLayersScript.configure_static(_right_pylon_body)
	_gate_assembly.add_child(_right_pylon_body)
	_right_pylon_shape = CollisionShape3D.new()
	_right_pylon_shape.name = "RightPylonShape"
	_right_pylon_shape.shape = BoxShape3D.new()
	_right_pylon_body.add_child(_right_pylon_shape)

	# Side Pylon [Q] Quickhack / Interact Area3D (twin side shapes keep center curtain raycast-clear)
	_pylon_hack_area = Area3D.new()
	_pylon_hack_area.name = "PylonHackArea"
	PhysicsLayersScript.configure_interactable(_pylon_hack_area)
	_pylon_hack_area.monitoring = true
	_pylon_hack_area.monitorable = true
	_pylon_hack_area.add_to_group(&"interactable")
	_pylon_hack_area.set_meta(&"damage_owner", self)
	_gate_assembly.add_child(_pylon_hack_area)

	_left_hack_shape = CollisionShape3D.new()
	_left_hack_shape.name = "LeftHackShape"
	_left_hack_shape.shape = BoxShape3D.new()
	_pylon_hack_area.add_child(_left_hack_shape)

	_right_hack_shape = CollisionShape3D.new()
	_right_hack_shape.name = "RightHackShape"
	_right_hack_shape.shape = BoxShape3D.new()
	_pylon_hack_area.add_child(_right_hack_shape)

	# Mode 1 (&"emancipation"): EnemyShotBlockerBody + EmancipationArea
	var enemy_shot_pair: Array = _create_laser_permeable_body("EnemyShotBlockerBody", "EnemyShotBlockerShape")
	_enemy_shot_blocker_body = enemy_shot_pair[0] as StaticBody3D
	_enemy_shot_blocker_shape = enemy_shot_pair[1] as CollisionShape3D

	_emancipation_area = Area3D.new()
	_emancipation_area.name = "EmancipationArea"
	_emancipation_area.collision_layer = 0
	_emancipation_area.collision_mask = 0
	_emancipation_area.monitoring = false
	_emancipation_area.monitorable = false
	_gate_assembly.add_child(_emancipation_area)
	_emancipation_shape = CollisionShape3D.new()
	_emancipation_shape.name = "EmancipationShape"
	_emancipation_shape.shape = BoxShape3D.new()
	_emancipation_area.add_child(_emancipation_shape)
	_emancipation_area.body_entered.connect(_on_emancipation_body_entered)

	# Mode 2 (&"crimson_hardlight"): HardlightBlockerBody + _RailPassProxy
	var hardlight_pair: Array = _create_laser_permeable_body("HardlightBlockerBody", "HardlightBlockerShape")
	_hardlight_blocker_body = hardlight_pair[0] as StaticBody3D
	_hardlight_blocker_shape = hardlight_pair[1] as CollisionShape3D
	_rail_pass_proxy = _RailPassProxy.new()
	_rail_pass_proxy.name = "RailPassProxy"
	_hardlight_blocker_body.add_child(_rail_pass_proxy)
	_hardlight_blocker_body.set_meta(&"damage_owner", _rail_pass_proxy)

	# Mode 3 (&"amber_dronescreen"): Lower / Middle / Upper split blockers + Proximity & CubePass areas
	var ds_lower_pair: Array = _create_laser_permeable_body("DronescreenLowerBody", "DronescreenLowerShape")
	_dronescreen_lower_body = ds_lower_pair[0] as StaticBody3D
	_dronescreen_lower_shape = ds_lower_pair[1] as CollisionShape3D

	var ds_mid_pair: Array = _create_laser_permeable_body("DronescreenMiddleBody", "DronescreenMiddleShape")
	_dronescreen_middle_body = ds_mid_pair[0] as StaticBody3D
	_dronescreen_middle_shape = ds_mid_pair[1] as CollisionShape3D

	var ds_upper_pair: Array = _create_laser_permeable_body("DronescreenUpperBody", "DronescreenUpperShape")
	_dronescreen_upper_body = ds_upper_pair[0] as StaticBody3D
	_dronescreen_upper_shape = ds_upper_pair[1] as CollisionShape3D

	_proximity_barrier_area = Area3D.new()
	_proximity_barrier_area.name = "ProximityBarrierArea"
	_proximity_barrier_area.collision_layer = 0
	_proximity_barrier_area.collision_mask = 0
	_proximity_barrier_area.monitoring = false
	_proximity_barrier_area.monitorable = false
	_gate_assembly.add_child(_proximity_barrier_area)
	_proximity_barrier_shape = CollisionShape3D.new()
	_proximity_barrier_shape.name = "ProximityBarrierShape"
	_proximity_barrier_shape.shape = BoxShape3D.new()
	_proximity_barrier_area.add_child(_proximity_barrier_shape)

	_cube_pass_area = Area3D.new()
	_cube_pass_area.name = "CubePassArea"
	_cube_pass_area.collision_layer = 0
	_cube_pass_area.collision_mask = 0
	_cube_pass_area.monitoring = false
	_cube_pass_area.monitorable = false
	_gate_assembly.add_child(_cube_pass_area)
	_cube_pass_shape = CollisionShape3D.new()
	_cube_pass_shape.name = "CubePassShape"
	_cube_pass_shape.shape = BoxShape3D.new()
	_cube_pass_area.add_child(_cube_pass_shape)
	_cube_pass_area.body_entered.connect(_on_cube_pass_body_entered)


func _create_laser_permeable_body(body_name: String, shape_name: String) -> Array:
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = 0
	body.collision_mask = 0
	body.add_to_group(&"phase_field_laser_permeable")
	body.set_meta(&"laser_passthrough", true)
	_gate_assembly.add_child(body)

	var shape_node := CollisionShape3D.new()
	shape_node.name = shape_name
	shape_node.shape = BoxShape3D.new()
	shape_node.disabled = true
	body.add_child(shape_node)
	return [body, shape_node]


func _sync_hackable_groups() -> void:
	if allow_quickhack_disrupt:
		if not is_in_group(&"hackable"):
			add_to_group(&"hackable")
		if is_instance_valid(_pylon_hack_area) and not _pylon_hack_area.is_in_group(&"hackable"):
			_pylon_hack_area.add_to_group(&"hackable")
	else:
		if is_in_group(&"hackable"):
			remove_from_group(&"hackable")
		if is_instance_valid(_pylon_hack_area) and _pylon_hack_area.is_in_group(&"hackable"):
			_pylon_hack_area.remove_from_group(&"hackable")


func _apply_assembly_orientation() -> void:
	if not is_instance_valid(_gate_assembly):
		return
	var h: float = maxf(MIN_GATE_HEIGHT, gate_size.y) if is_finite(gate_size.y) else 3.2
	if is_horizontal_bridge:
		_gate_assembly.transform = Transform3D(
			Basis(Vector3.RIGHT, -PI * 0.5),
			Vector3(0.0, 0.0, h * 0.5)
		)
	else:
		_gate_assembly.transform = Transform3D.IDENTITY


func _rebuild_geometry_and_shapes() -> void:
	_cur_w = maxf(MIN_GATE_WIDTH, gate_size.x) if is_finite(gate_size.x) else 3.6
	_cur_h = maxf(MIN_GATE_HEIGHT, gate_size.y) if is_finite(gate_size.y) else 3.2
	var w: float = _cur_w
	var h: float = _cur_h
	var pylon_x: float = w * 0.5 + PYLON_HALF_X_OFFSET

	# 1. Procedural Twin Obsidian & Copper/Bronze Emitter Pylons
	_left_pylon_mesh.mesh = _build_pylon_mesh(h, 1.0)
	_left_pylon_mesh.position = Vector3(-pylon_x, 0.0, 0.0)

	_right_pylon_mesh.mesh = _build_pylon_mesh(h, -1.0)
	_right_pylon_mesh.position = Vector3(pylon_x, 0.0, 0.0)

	_left_status_mesh.mesh = _build_pylon_status_mesh(h, 1.0)
	_left_status_mesh.position = Vector3(-pylon_x, 0.0, 0.0)

	_right_status_mesh.mesh = _build_pylon_status_mesh(h, -1.0)
	_right_status_mesh.position = Vector3(pylon_x, 0.0, 0.0)

	# 2. Translucent Energy Curtain + Harmonic Scanline Lattice
	var curtain_box := BoxMesh.new()
	curtain_box.size = Vector3(w, h, 0.012)
	_curtain_mesh.mesh = curtain_box
	_curtain_mesh.position = Vector3(0.0, h * 0.5, 0.0)

	_scanline_mesh.mesh = _build_scanline_lattice_mesh(w, h)
	_scanline_mesh.position = Vector3.ZERO

	# 3. OmniLight3D pair
	var light_x: float = minf(w * 0.30, maxf(0.35, w * 0.5 - 0.25))
	var light_range: float = maxf(4.2, maxf(w, h) * 1.15)
	_left_field_light.position = Vector3(-light_x, h * 0.5, 0.0)
	_left_field_light.omni_range = light_range
	_right_field_light.position = Vector3(light_x, h * 0.5, 0.0)
	_right_field_light.omni_range = light_range

	# 4. Solid Pylon Colliders & Side Quickhack Shapes
	_set_box_shape(_left_pylon_shape, Vector3(PYLON_COLLIDER_W, h, PYLON_COLLIDER_D), Vector3(-pylon_x, h * 0.5, 0.0))
	_set_box_shape(_right_pylon_shape, Vector3(PYLON_COLLIDER_W, h, PYLON_COLLIDER_D), Vector3(pylon_x, h * 0.5, 0.0))

	var hack_box_size := Vector3(0.52, h + 0.20, 0.56)
	_set_box_shape(_left_hack_shape, hack_box_size, Vector3(-pylon_x, h * 0.5, 0.0))
	_set_box_shape(_right_hack_shape, hack_box_size, Vector3(pylon_x, h * 0.5, 0.0))

	# 5. Curtain Colliders & Trigger Areas across all 3 field types
	_set_box_shape(_enemy_shot_blocker_shape, Vector3(w, h, 0.05), Vector3(0.0, h * 0.5, 0.0))
	_set_box_shape(_emancipation_shape, Vector3(w, h, 0.38), Vector3(0.0, h * 0.5, 0.0))
	_set_box_shape(_hardlight_blocker_shape, Vector3(w, h, 0.10), Vector3(0.0, h * 0.5, 0.0))

	var lower_h: float = minf(WINDOW_LOWER_TOP_Y, h)
	_set_box_shape(
		_dronescreen_lower_shape,
		Vector3(w, maxf(0.10, lower_h), 0.10),
		Vector3(0.0, lower_h * 0.5, 0.0)
	)

	var mid_top: float = minf(WINDOW_UPPER_BOT_Y, maxf(WINDOW_LOWER_TOP_Y + 0.10, h))
	var mid_h: float = maxf(0.10, mid_top - WINDOW_LOWER_TOP_Y)
	_set_box_shape(
		_dronescreen_middle_shape,
		Vector3(w, mid_h, 0.10),
		Vector3(0.0, WINDOW_LOWER_TOP_Y + mid_h * 0.5, 0.0)
	)

	var upper_top: float = maxf(2.20, h)
	var upper_h: float = maxf(0.10, upper_top - WINDOW_UPPER_BOT_Y)
	_set_box_shape(
		_dronescreen_upper_shape,
		Vector3(w, upper_h, 0.10),
		Vector3(0.0, WINDOW_UPPER_BOT_Y + upper_h * 0.5, 0.0)
	)

	_set_box_shape(_proximity_barrier_shape, Vector3(w + 1.2, h + 1.0, 2.0), Vector3(0.0, h * 0.5, 0.0))
	_set_box_shape(_cube_pass_shape, Vector3(w + 1.6, h + 1.2, 2.8), Vector3(0.0, h * 0.5, 0.0))

	_apply_assembly_orientation()


func _set_box_shape(shape_node: CollisionShape3D, box_size: Vector3, local_pos: Vector3) -> void:
	if not is_instance_valid(shape_node):
		return
	var box: BoxShape3D = shape_node.shape as BoxShape3D
	if box == null:
		box = BoxShape3D.new()
		shape_node.shape = box
	box.size = Vector3(
		maxf(0.02, box_size.x),
		maxf(0.02, box_size.y),
		maxf(0.02, box_size.z)
	)
	shape_node.position = local_pos


func _build_pylon_mesh(height: float, inward_dir_x: float) -> ArrayMesh:
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.24, 0.0, 0.0)
	var vc_mid: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.10, 0.0, 0.0)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.06, 0.0, 0.0)

	# Surface 0: Heavy Obsidian-Steel Stanchion Housing
	var st_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var plinth_h: float = minf(0.18, height * 0.12)
	var crown_h: float = minf(0.18, height * 0.12)
	var shaft_h: float = maxf(0.20, height - plinth_h - crown_h)

	ArchPrimitivesScript.add_tapered_prism(
		st_dark,
		Vector3.ZERO,
		Vector2(0.36, 0.42),
		Vector2(0.30, 0.36),
		plinth_h,
		vc_bot,
		vc_mid
	)
	ArchPrimitivesScript.add_box(
		st_dark,
		Vector3(-inward_dir_x * 0.015, plinth_h + shaft_h * 0.5, 0.0),
		Vector3(0.25, shaft_h, 0.33),
		vc_bot,
		vc_top
	)
	# Outer armored spine fin
	ArchPrimitivesScript.add_box(
		st_dark,
		Vector3(-inward_dir_x * 0.135, height * 0.5, 0.0),
		Vector3(0.05, maxf(0.24, height - 0.22), 0.18),
		vc_bot,
		vc_top
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_dark,
		Vector3(0.0, height - crown_h, 0.0),
		Vector2(0.30, 0.36),
		Vector2(0.34, 0.40),
		crown_h,
		vc_mid,
		vc_top
	)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_dark,
		MaterialLibraryScript.get_dark_metal()
	)

	# Surface 1: Copper / Bronze-Gold Faraday Induction Coils & Emitter Rails
	var st_copper: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var rail_h: float = maxf(0.20, height - 0.24)
	# Twin inward-facing copper phase-aperture emitter rails
	for z_sign: float in [-1.0, 1.0]:
		ArchPrimitivesScript.add_box(
			st_copper,
			Vector3(inward_dir_x * 0.125, height * 0.5, z_sign * 0.055),
			Vector3(0.045, rail_h, 0.036),
			vc_mid,
			vc_top
		)

	# Spaced copper Faraday induction collars along pylon shaft
	var coil_count: int = clampi(int(roundf(height / 0.72)), 3, 6)
	for i: int in range(coil_count):
		var frac: float = (float(i) + 0.5) / float(coil_count)
		var cy: float = plinth_h + frac * shaft_h
		ArchPrimitivesScript.add_box(
			st_copper,
			Vector3(0.0, cy, 0.0),
			Vector3(0.295, 0.052, 0.365),
			vc_mid,
			vc_top
		)

	# Top and bottom capacitor terminal caps
	ArchPrimitivesScript.add_cylinder(
		st_copper,
		Vector3(0.0, height, 0.0),
		0.10,
		0.08,
		0.045,
		12,
		false,
		true,
		vc_top,
		vc_top
	)

	mesh = ArchPrimitivesScript.commit_surface(
		st_copper,
		MaterialLibraryScript.get_bronze_gold_metal(),
		mesh
	)
	return mesh


func _build_pylon_status_mesh(height: float, inward_dir_x: float) -> ArrayMesh:
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	var strip_h: float = maxf(0.24, height - 0.34)

	# Inward phase-emitter aperture core strip
	ArchPrimitivesScript.add_box(
		st,
		Vector3(inward_dir_x * 0.138, height * 0.5, 0.0),
		Vector3(0.022, strip_h, 0.048),
		vc,
		vc
	)
	# Front & back pylon telemetry LED bars
	for z_sign: float in [-1.0, 1.0]:
		ArchPrimitivesScript.add_box(
			st,
			Vector3(-inward_dir_x * 0.02, height * 0.5, z_sign * 0.172),
			Vector3(0.034, strip_h * 0.86, 0.014),
			vc,
			vc
		)
	return ArchPrimitivesScript.commit_surface(st, _status_mat)


func _build_scanline_lattice_mesh(width: float, height: float) -> ArrayMesh:
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	# Crisp upper and lower boundary emitter beams
	ArchPrimitivesScript.add_box(
		st,
		Vector3(0.0, 0.018, 0.0),
		Vector3(width, 0.032, 0.020),
		vc,
		vc
	)
	ArchPrimitivesScript.add_box(
		st,
		Vector3(0.0, height - 0.018, 0.0),
		Vector3(width, 0.032, 0.020),
		vc,
		vc
	)

	# Horizontal harmonic phase-interference scanlines
	var band_count: int = clampi(int(roundf(height / 0.34)), 4, 18)
	for i: int in range(1, band_count):
		var by: float = (float(i) / float(band_count)) * height
		var band_h: float = 0.014 if (i % 2 == 0) else 0.008
		ArchPrimitivesScript.add_box(
			st,
			Vector3(0.0, by, 0.0),
			Vector3(width, band_h, 0.018),
			vc,
			vc
		)

	return ArchPrimitivesScript.commit_surface(st, _scanline_mat)


# ==============================================================================
# Field Materials & Real-Time Pulse / Disrupted Visuals
# ==============================================================================

func _create_curtain_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	mat.metallic = 0.10
	mat.roughness = 0.14
	mat.emission_enabled = true
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	mat.rim_enabled = true
	mat.rim = 0.55
	mat.rim_tint = 0.35
	return mat


func _create_scanline_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.emission_enabled = true
	return mat


func _create_status_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.metallic = 0.15
	mat.roughness = 0.22
	mat.emission_enabled = true
	return mat


func _get_field_palette() -> Dictionary:
	match field_type:
		FIELD_CRIMSON_HARDLIGHT:
			return {
				"albedo": Color(0.96, 0.14, 0.18, 0.48),
				"emission": Color(1.0, 0.18, 0.22, 1.0),
				"energy": 2.8,
				"scan_alpha": 0.34,
			}
		FIELD_AMBER_DRONESCREEN:
			return {
				"albedo": Color(1.0, 0.72, 0.14, 0.34),
				"emission": Color(1.0, 0.74, 0.14, 1.0),
				"energy": 2.5,
				"scan_alpha": 0.28,
			}
		_:
			return {
				"albedo": Color(0.12, 0.78, 1.0, 0.28),
				"emission": Color(0.16, 0.85, 1.0, 1.0),
				"energy": 2.4,
				"scan_alpha": 0.26,
			}


func _refresh_field_materials() -> void:
	if _curtain_mat == null or _scanline_mat == null or _status_mat == null:
		return
	var pal: Dictionary = _get_field_palette()
	var alb: Color = pal["albedo"] as Color
	var emi: Color = pal["emission"] as Color
	var nrg: float = float(pal["energy"])
	var scan_a: float = float(pal["scan_alpha"])

	_curtain_mat.albedo_color = alb
	_curtain_mat.emission = emi
	_curtain_mat.emission_energy_multiplier = nrg

	_scanline_mat.albedo_color = Color(emi.r, emi.g, emi.b, scan_a)
	_scanline_mat.emission = emi
	_scanline_mat.emission_energy_multiplier = nrg * 0.75

	_status_mat.albedo_color = Color(emi.r * 0.75, emi.g * 0.75, emi.b * 0.75, 1.0)
	_status_mat.emission = emi
	_status_mat.emission_energy_multiplier = nrg * 1.1

	if is_instance_valid(_left_field_light):
		_left_field_light.light_color = emi
	if is_instance_valid(_right_field_light):
		_right_field_light.light_color = emi


func _animate_field_materials(active_now: bool) -> void:
	if _curtain_mat == null or _scanline_mat == null or _status_mat == null:
		return
	var pal: Dictionary = _get_field_palette()
	var alb: Color = pal["albedo"] as Color
	var emi: Color = pal["emission"] as Color
	var base_energy: float = float(pal["energy"])
	var scan_a: float = float(pal["scan_alpha"])

	if active_now:
		var wave: float = 0.5 + 0.5 * sin(_pulse_phase)
		var flash_boost: float = (_curtain_flash_timer / 0.22) * 2.2 if _curtain_flash_timer > 0.0 else 0.0
		var alpha_mod: float = clampf(alb.a + (wave - 0.5) * 0.045 + flash_boost * 0.10, 0.08, 0.85)
		_curtain_mat.albedo_color = Color(alb.r, alb.g, alb.b, alpha_mod)
		_curtain_mat.emission_energy_multiplier = base_energy * lerpf(0.90, 1.12, wave) + flash_boost

		var scan_wave: float = 0.5 + 0.5 * sin(_pulse_phase * 1.7 + 1.1)
		_scanline_mat.albedo_color = Color(emi.r, emi.g, emi.b, scan_a * lerpf(0.72, 1.22, scan_wave))
		_scanline_mat.emission_energy_multiplier = base_energy * lerpf(0.60, 0.95, scan_wave) + flash_boost * 0.8

		_status_mat.albedo_color = Color(emi.r * 0.8, emi.g * 0.8, emi.b * 0.8, 1.0)
		_status_mat.emission = emi
		_status_mat.emission_energy_multiplier = base_energy * lerpf(1.0, 1.2, wave)

		var l_energy: float = 1.15 * lerpf(0.92, 1.08, wave) + flash_boost * 0.6
		if is_instance_valid(_left_field_light):
			_left_field_light.visible = true
			_left_field_light.light_energy = l_energy
		if is_instance_valid(_right_field_light):
			_right_field_light.visible = true
			_right_field_light.light_energy = l_energy
	elif is_powered() and _disrupt_timer > 0.0:
		# EMP / Quickhack disrupted state: curtain hidden, pylon status strips sputter/flicker
		var sputter: float = 0.5 + 0.5 * sin(_pulse_phase * 7.5)
		var disrupt_col := Color(0.22, 0.68, 0.96, 1.0)
		_status_mat.albedo_color = Color(0.10, 0.14, 0.18, 1.0)
		_status_mat.emission = disrupt_col
		_status_mat.emission_energy_multiplier = lerpf(0.18, 0.62, sputter)

		if is_instance_valid(_left_field_light):
			_left_field_light.visible = true
			_left_field_light.light_color = disrupt_col
			_left_field_light.light_energy = lerpf(0.04, 0.18, sputter)
		if is_instance_valid(_right_field_light):
			_right_field_light.visible = true
			_right_field_light.light_color = disrupt_col
			_right_field_light.light_energy = lerpf(0.04, 0.18, sputter)
	else:
		# Unpowered standby: dark status strips and field lights off
		_status_mat.albedo_color = Color(0.08, 0.09, 0.11, 1.0)
		_status_mat.emission = emi
		_status_mat.emission_energy_multiplier = 0.06
		if is_instance_valid(_left_field_light):
			_left_field_light.visible = false
			_left_field_light.light_energy = 0.0
		if is_instance_valid(_right_field_light):
			_right_field_light.visible = false
			_right_field_light.light_energy = 0.0


# ==============================================================================
# Jolt 3D Collision State Machine, Emancipation Vaporizer & Dronescreen Logic
# ==============================================================================

func _update_active_state_and_emit() -> void:
	var now_active: bool = is_field_active()
	var transitioned_off: bool = (_last_emitted_active and not now_active)
	if _is_built:
		_refresh_colliders_and_visuals()
		if transitioned_off:
			_wake_nearby_faraday_cubes()
	if now_active != _last_emitted_active:
		_last_emitted_active = now_active
		gate_state_changed.emit(gate_id, now_active)


func _refresh_colliders_and_visuals() -> void:
	if not _is_built:
		return

	var active_now: bool = is_field_active()
	if is_instance_valid(_curtain_mesh):
		_curtain_mesh.visible = active_now
	if is_instance_valid(_scanline_mesh):
		_scanline_mesh.visible = active_now

	# Reset all curtain bodies & areas cleanly before enabling the active mode's subset
	_set_body_state(_enemy_shot_blocker_body, _enemy_shot_blocker_shape, 0, true)
	_set_area_state(_emancipation_area, _emancipation_shape, 0, false)
	_set_body_state(_hardlight_blocker_body, _hardlight_blocker_shape, 0, true)
	_set_body_state(_dronescreen_lower_body, _dronescreen_lower_shape, 0, true)
	_set_body_state(_dronescreen_middle_body, _dronescreen_middle_shape, 0, true)
	_set_body_state(_dronescreen_upper_body, _dronescreen_upper_shape, 0, true)
	_set_area_state(_proximity_barrier_area, _proximity_barrier_shape, 0, false)
	_set_area_state(_cube_pass_area, _cube_pass_shape, 0, false)

	if is_instance_valid(_left_field_light) or is_instance_valid(_right_field_light):
		var pal: Dictionary = _get_field_palette()
		var emi: Color = pal["emission"] as Color
		if is_instance_valid(_left_field_light):
			_left_field_light.light_color = emi
		if is_instance_valid(_right_field_light):
			_right_field_light.light_color = emi

	if active_now:
		match field_type:
			FIELD_EMANCIPATION:
				_sync_faraday_cube_exceptions()
				_set_body_state(
					_enemy_shot_blocker_body,
					_enemy_shot_blocker_shape,
					PhysicsLayersScript.PLAYER_BODY,
					false
				)
				_set_area_state(
					_emancipation_area,
					_emancipation_shape,
					PhysicsLayersScript.DYNAMIC_PROPS,
					true
				)
				_poll_emancipation_vaporize()
			FIELD_CRIMSON_HARDLIGHT:
				_set_body_state(
					_hardlight_blocker_body,
					_hardlight_blocker_shape,
					PhysicsLayersScript.DYNAMIC_PROPS,
					false
				)
			FIELD_AMBER_DRONESCREEN:
				_sync_faraday_cube_exceptions()
				_set_area_state(
					_proximity_barrier_area,
					_proximity_barrier_shape,
					PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.ENEMIES_NPCS,
					true
				)
				_set_area_state(
					_cube_pass_area,
					_cube_pass_shape,
					PhysicsLayersScript.DYNAMIC_PROPS,
					true
				)
				_evaluate_dronescreen_blockers()

	_animate_field_materials(active_now)


func _set_body_state(
	body: StaticBody3D,
	shape_node: CollisionShape3D,
	layer_bits: int,
	disabled_flag: bool
) -> void:
	if is_instance_valid(body):
		body.collision_layer = 0 if disabled_flag else layer_bits
		body.collision_mask = 0
	if is_instance_valid(shape_node):
		shape_node.disabled = disabled_flag


func _set_area_state(
	area: Area3D,
	shape_node: CollisionShape3D,
	mask_bits: int,
	enabled_flag: bool
) -> void:
	if is_instance_valid(shape_node):
		shape_node.disabled = not enabled_flag
	if is_instance_valid(area):
		area.collision_layer = 0
		area.collision_mask = mask_bits if enabled_flag else 0
		area.monitoring = enabled_flag
		area.monitorable = false


func _evaluate_dronescreen_blockers() -> void:
	if not is_field_active() or field_type != FIELD_AMBER_DRONESCREEN:
		_set_body_state(_dronescreen_lower_body, _dronescreen_lower_shape, 0, true)
		_set_body_state(_dronescreen_middle_body, _dronescreen_middle_shape, 0, true)
		_set_body_state(_dronescreen_upper_body, _dronescreen_upper_shape, 0, true)
		return

	var player_near: bool = false
	var enemy_near: bool = false

	if is_instance_valid(_proximity_barrier_area) and _proximity_barrier_area.monitoring:
		for body: Node3D in _proximity_barrier_area.get_overlapping_bodies():
			if not is_instance_valid(body):
				continue
			if _is_player_or_vehicle_actor(body):
				player_near = true
			if _is_enemy_actor(body):
				enemy_near = true

	if is_inside_tree() and is_instance_valid(_gate_assembly):
		var tree: SceneTree = get_tree()
		if tree != null:
			var half_w_pad: float = _cur_w * 0.5 + 0.75
			var max_y_pad: float = _cur_h + 0.80
			var z_pad: float = 1.45 if is_horizontal_bridge else 1.15

			if not player_near:
				for grp_p: StringName in [&"player", &"vehicles"]:
					for p_node: Node in tree.get_nodes_in_group(grp_p):
						if is_instance_valid(p_node) and p_node is Node3D and (p_node as Node3D).is_inside_tree():
							var lp: Vector3 = _gate_assembly.to_local((p_node as Node3D).global_position)
							if lp.is_finite() and absf(lp.x) <= half_w_pad and lp.y >= -0.60 and lp.y <= max_y_pad and absf(lp.z) <= z_pad:
								player_near = true
								break
					if player_near:
						break

			if not enemy_near:
				for grp_e: StringName in [&"enemies", &"boss"]:
					for e_node: Node in tree.get_nodes_in_group(grp_e):
						if is_instance_valid(e_node) and e_node is Node3D and (e_node as Node3D).is_inside_tree():
							var le: Vector3 = _gate_assembly.to_local((e_node as Node3D).global_position)
							if le.is_finite() and absf(le.x) <= half_w_pad and le.y >= -0.60 and le.y <= max_y_pad and absf(le.z) <= z_pad:
								enemy_near = true
								break
					if enemy_near:
						break

	if not player_near and not enemy_near:
		_set_body_state(_dronescreen_lower_body, _dronescreen_lower_shape, 0, true)
		_set_body_state(_dronescreen_middle_body, _dronescreen_middle_shape, 0, true)
		_set_body_state(_dronescreen_upper_body, _dronescreen_upper_shape, 0, true)
		return

	_set_body_state(
		_dronescreen_lower_body,
		_dronescreen_lower_shape,
		PhysicsLayersScript.DYNAMIC_PROPS,
		false
	)
	_set_body_state(
		_dronescreen_upper_body,
		_dronescreen_upper_shape,
		PhysicsLayersScript.DYNAMIC_PROPS,
		false
	)

	if is_horizontal_bridge:
		_set_body_state(
			_dronescreen_middle_body,
			_dronescreen_middle_shape,
			PhysicsLayersScript.DYNAMIC_PROPS,
			false
		)
	elif enemy_near:
		_set_body_state(
			_dronescreen_middle_body,
			_dronescreen_middle_shape,
			PhysicsLayersScript.PLAYER_BODY,
			false
		)
	else:
		_set_body_state(_dronescreen_middle_body, _dronescreen_middle_shape, 0, true)


func _is_player_or_vehicle_actor(node: Node) -> bool:
	var cur: Node = node
	for _hop: int in range(4):
		if not is_instance_valid(cur):
			break
		if cur.is_in_group(&"player") or cur.is_in_group(&"vehicles"):
			return true
		cur = cur.get_parent()
	return false


func _is_enemy_actor(node: Node) -> bool:
	var cur: Node = node
	for _hop: int in range(4):
		if not is_instance_valid(cur):
			break
		if cur.is_in_group(&"enemies") or cur.is_in_group(&"boss"):
			return true
		cur = cur.get_parent()
	return false


func _on_emancipation_body_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	_try_vaporize_candidate(body)


func _poll_emancipation_vaporize() -> void:
	if not is_field_active() or field_type != FIELD_EMANCIPATION:
		return
	if is_instance_valid(_emancipation_area) and _emancipation_area.monitoring:
		for body: Node3D in _emancipation_area.get_overlapping_bodies():
			if is_instance_valid(body):
				_try_vaporize_candidate(body)

	if not is_inside_tree() or not is_instance_valid(_gate_assembly):
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var half_w_lim: float = _cur_w * 0.5 + 0.22
	var max_y_lim: float = _cur_h + 0.22
	for cube_node: Node in tree.get_nodes_in_group(&"faraday_cubes"):
		if not is_instance_valid(cube_node) or not (cube_node is Node3D):
			continue
		var c3d: Node3D = cube_node as Node3D
		if not c3d.is_inside_tree():
			continue
		var local_p: Vector3 = _gate_assembly.to_local(c3d.global_position)
		if not local_p.is_finite():
			continue
		var inside_curtain: bool = (
			absf(local_p.x) <= half_w_lim
			and local_p.y >= -0.22
			and local_p.y <= max_y_lim
			and absf(local_p.z) <= 0.25
		)
		if inside_curtain:
			_try_vaporize_candidate(c3d)
		else:
			var cid: int = c3d.get_instance_id()
			if _vaporize_cooldown_by_id.has(cid):
				_vaporize_cooldown_by_id.erase(cid)


func _try_vaporize_candidate(candidate: Node) -> void:
	if not is_instance_valid(candidate) or not is_field_active() or field_type != FIELD_EMANCIPATION:
		return

	var cube_target: Node = _resolve_faraday_cube_node(candidate)
	if not is_instance_valid(cube_target) or not cube_target.has_method(&"vaporize_and_respawn"):
		return

	var cid: int = cube_target.get_instance_id()
	if _vaporize_cooldown_by_id.has(cid) and float(_vaporize_cooldown_by_id[cid]) > 0.0:
		return

	_vaporize_cooldown_by_id[cid] = VAPORIZE_COOLDOWN_SEC
	_curtain_flash_timer = 0.22
	_play_gate_sfx(&"emp_blast", -5.5, 1.42)
	cube_target.call(&"vaporize_and_respawn")


func _resolve_faraday_cube_node(node: Node) -> Node:
	var cur: Node = node
	for _hop: int in range(4):
		if not is_instance_valid(cur):
			break
		if cur.is_in_group(&"faraday_cubes") or cur.has_method(&"vaporize_and_respawn"):
			return cur
		cur = cur.get_parent()
	return null


func _on_cube_pass_body_entered(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	var cube_target: Node = _resolve_faraday_cube_node(body)
	if is_instance_valid(cube_target):
		_register_cube_exception_for_node(cube_target)


func _sync_faraday_cube_exceptions() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	# Prune stale WeakRefs
	if not _registered_cube_ids.is_empty():
		var stale_ids: Array[int] = []
		for cid_var: Variant in _registered_cube_ids.keys():
			var cid: int = int(cid_var)
			var wref_var: Variant = _registered_cube_ids[cid]
			if not (wref_var is WeakRef):
				stale_ids.append(cid)
				continue
			var ref_obj: Object = (wref_var as WeakRef).get_ref()
			if not is_instance_valid(ref_obj):
				stale_ids.append(cid)
		for stale_id: int in stale_ids:
			_registered_cube_ids.erase(stale_id)

	for cube_node: Node in tree.get_nodes_in_group(&"faraday_cubes"):
		if is_instance_valid(cube_node):
			_register_cube_exception_for_node(cube_node)


func _register_cube_exception_for_node(cube_node: Node) -> void:
	var phys_cube: PhysicsBody3D = _find_physics_body_on_cube(cube_node)
	if not is_instance_valid(phys_cube):
		return
	var cid: int = phys_cube.get_instance_id()
	if _registered_cube_ids.has(cid):
		return

	var curtain_bodies: Array[StaticBody3D] = [
		_dronescreen_lower_body,
		_dronescreen_middle_body,
		_dronescreen_upper_body,
		_enemy_shot_blocker_body,
	]
	for blocker: StaticBody3D in curtain_bodies:
		if is_instance_valid(blocker):
			blocker.add_collision_exception_with(phys_cube)
			phys_cube.add_collision_exception_with(blocker)

	_registered_cube_ids[cid] = weakref(phys_cube)


func _clear_faraday_cube_exceptions() -> void:
	var curtain_bodies: Array[StaticBody3D] = [
		_dronescreen_lower_body,
		_dronescreen_middle_body,
		_dronescreen_upper_body,
		_enemy_shot_blocker_body,
	]
	for cid_var: Variant in _registered_cube_ids.keys():
		var wref_var: Variant = _registered_cube_ids[cid_var]
		if not (wref_var is WeakRef):
			continue
		var ref_obj: Object = (wref_var as WeakRef).get_ref()
		if is_instance_valid(ref_obj) and ref_obj is PhysicsBody3D:
			var phys_cube: PhysicsBody3D = ref_obj as PhysicsBody3D
			for blocker: StaticBody3D in curtain_bodies:
				if is_instance_valid(blocker):
					blocker.remove_collision_exception_with(phys_cube)
					phys_cube.remove_collision_exception_with(blocker)
	_registered_cube_ids.clear()


func _find_physics_body_on_cube(cube_node: Node) -> PhysicsBody3D:
	if is_instance_valid(cube_node) and cube_node is PhysicsBody3D:
		return cube_node as PhysicsBody3D
	if not is_instance_valid(cube_node):
		return null
	for child: Node in cube_node.get_children():
		if is_instance_valid(child) and child is PhysicsBody3D:
			return child as PhysicsBody3D
	return null


func _wake_nearby_faraday_cubes() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var gate_origin: Vector3 = global_position
	if not gate_origin.is_finite():
		return
	var wake_radius: float = maxf(_cur_w, _cur_h) + 2.5
	var wake_radius_sq: float = wake_radius * wake_radius
	for cube_node: Node in tree.get_nodes_in_group(&"faraday_cubes"):
		var phys_cube: PhysicsBody3D = _find_physics_body_on_cube(cube_node)
		if is_instance_valid(phys_cube) and phys_cube is RigidBody3D and phys_cube.is_inside_tree():
			var rb: RigidBody3D = phys_cube as RigidBody3D
			if rb.global_position.is_finite() and rb.global_position.distance_squared_to(gate_origin) <= wake_radius_sq:
				rb.sleeping = false


# ==============================================================================
# Global EMP Blast Listener & Audio Helper
# ==============================================================================

func _connect_event_bus() -> void:
	if _event_bus_connected or not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if is_instance_valid(bus) and bus.has_signal(&"emp_detonated"):
		var cb := Callable(self, &"_on_global_emp_detonated")
		if not bus.is_connected(&"emp_detonated", cb):
			bus.connect(&"emp_detonated", cb)
		_event_bus_connected = true


func _disconnect_event_bus() -> void:
	if not _event_bus_connected:
		return
	_event_bus_connected = false
	if not is_inside_tree():
		return
	var bus: Node = get_node_or_null("/root/EventBus")
	if is_instance_valid(bus) and bus.has_signal(&"emp_detonated"):
		var cb := Callable(self, &"_on_global_emp_detonated")
		if bus.is_connected(&"emp_detonated", cb):
			bus.disconnect(&"emp_detonated", cb)


func _on_global_emp_detonated(world_pos: Vector3, radius: float) -> void:
	if not allow_quickhack_disrupt or not is_inside_tree():
		return
	if not world_pos.is_finite() or not is_finite(radius) or radius <= 0.0:
		return
	if not is_instance_valid(_gate_assembly):
		return
	var local_blast: Vector3 = _gate_assembly.to_local(world_pos)
	if not local_blast.is_finite():
		return
	var clamped_x: float = clampf(local_blast.x, -(_cur_w * 0.5 + 0.32), _cur_w * 0.5 + 0.32)
	var clamped_y: float = clampf(local_blast.y, 0.0, _cur_h)
	var nearest_local := Vector3(clamped_x, clamped_y, 0.0)
	var nearest_world: Vector3 = _gate_assembly.to_global(nearest_local)
	if nearest_world.is_finite() and nearest_world.distance_to(world_pos) <= radius:
		apply_emp(quickhack_disrupt_sec, 0.0, null)


func _play_gate_sfx(patch_id: StringName, volume_db: float = -4.0, pitch_scale: float = 1.0) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null("/root/AudioSynthesizer")
	if not is_instance_valid(audio):
		return
	var pos: Vector3 = global_position
	if pos.is_finite() and audio.has_method(&"play_sfx_3d"):
		audio.call(&"play_sfx_3d", patch_id, pos, volume_db, pitch_scale)
	elif audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id, volume_db, pitch_scale)
