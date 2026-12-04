class_name CampaignStageBase
extends Node3D
## Shared Architectural Chamber Builder, Systemic Puzzle Spawner, Combat Wave
## Coordinator, Checkpoint Manager & Narrative Spine for Campaign Stages L01..L12.
##
## Strictly preloads ONLY frozen M1 core contracts (PhysicsLayers, Schemas) and
## dynamically resolves puzzle/interactable/enemy/vehicle/vista resources at runtime
## so all stage scripts compile in parallel with zero circular parse dependencies.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const _SLASH_PAIR: String = "/" + "/"

const PATH_MATERIAL_LIBRARY: String = "res://materials/MaterialLibrary.gd"
const PATH_VISTA_BUILDER: String = "res://levels/components/StageVistaBuilder.gd"

# Puzzle entity script/scene paths (loaded dynamically at runtime)
const PATH_FARADAY_CUBE_GD: String = "res://entities/puzzles/FaradayCube.gd"
const PATH_FARADAY_CUBE_TSCN: String = "res://entities/puzzles/FaradayCube.tscn"
const PATH_CUBE_DISPENSER_GD: String = "res://entities/puzzles/FaradayCubeDispenser.gd"
const PATH_CUBE_DISPENSER_TSCN: String = "res://entities/puzzles/FaradayCubeDispenser.tscn"
const PATH_PEDESTAL_PAD_GD: String = "res://entities/puzzles/FloorPedestalPad.gd"
const PATH_PEDESTAL_PAD_TSCN: String = "res://entities/puzzles/FloorPedestalPad.tscn"
const PATH_CONDUIT_LINE_GD: String = "res://entities/puzzles/PowerConduitLine.gd"
const PATH_CONDUIT_LINE_TSCN: String = "res://entities/puzzles/PowerConduitLine.tscn"
const PATH_SIGNBOARD_GD: String = "res://entities/puzzles/PuzzleSignboard3D.gd"
const PATH_SIGNBOARD_TSCN: String = "res://entities/puzzles/PuzzleSignboard3D.tscn"
const PATH_LASER_RELAY_GD: String = "res://entities/puzzles/LaserRelayPuzzle.gd"
const PATH_LASER_RELAY_TSCN: String = "res://entities/puzzles/LaserRelayPuzzle.tscn"
const PATH_PHASE_GATE_GD: String = "res://entities/puzzles/PhaseFieldGate.gd"
const PATH_PHASE_GATE_TSCN: String = "res://entities/puzzles/PhaseFieldGate.tscn"
const PATH_CONDUIT_NODE_GD: String = "res://entities/puzzles/ConduitNode.gd"
const PATH_CONDUIT_NODE_TSCN: String = "res://entities/puzzles/ConduitNode.tscn"
const PATH_AIRLOCK_ELEVATOR_GD: String = "res://entities/puzzles/LevelAirlockElevator.gd"
const PATH_AIRLOCK_ELEVATOR_TSCN: String = "res://entities/puzzles/LevelAirlockElevator.tscn"

# Interactable & NPC scene paths (loaded dynamically at runtime)
const PATH_BOILER_KEY_DOOR_TSCN: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const PATH_BOILER_KEY_DOOR_GD: String = "res://entities/interactables/BoilerKeyDoor.gd"
const PATH_CIRCUIT_WORKBENCH_TSCN: String = "res://entities/interactables/CircuitWorkbench.tscn"
const PATH_CIRCUIT_WORKBENCH_GD: String = "res://entities/interactables/CircuitWorkbench.gd"
const PATH_HACKABLE_TERMINAL_TSCN: String = "res://entities/interactables/HackableTerminal.tscn"
const PATH_HACKABLE_TERMINAL_GD: String = "res://entities/interactables/HackableTerminal.gd"
const PATH_DESTRUCTIBLE_PROP_TSCN: String = "res://entities/interactables/DestructibleProp.tscn"
const PATH_DESTRUCTIBLE_PROP_GD: String = "res://entities/interactables/DestructibleProp.gd"
const PATH_AUDIO_LOG_TSCN: String = "res://entities/interactables/BrightspaceAudioLog.tscn"
const PATH_AUDIO_LOG_GD: String = "res://entities/interactables/BrightspaceAudioLog.gd"
const PATH_STORY_ALLY_TSCN: String = "res://entities/interactables/StoryAllyNPC.tscn"
const PATH_STORY_ALLY_GD: String = "res://entities/interactables/StoryAllyNPC.gd"
const PATH_PROFESSOR_WITT_TSCN: String = "res://entities/interactables/ProfessorWittNPC.tscn"
const PATH_PROFESSOR_WITT_GD: String = "res://entities/interactables/ProfessorWittNPC.gd"

# Canonical architectural dimensions
const FLOOR_SLAB_THICKNESS_M: float = 0.50
const CEILING_SLAB_THICKNESS_M: float = 0.40
const DEFAULT_WALL_THICKNESS_M: float = 0.40

const BOILER_DOOR_OPENING_W_M: float = 2.80
const BOILER_DOOR_OPENING_H_M: float = 3.00
const BOILER_DOOR_FRAME_W_M: float = 2.60

const AIRLOCK_PORTAL_OPENING_W_M: float = 2.24
const AIRLOCK_PORTAL_OPENING_H_M: float = 2.75
const AIRLOCK_CLEAR_DOOR_W_M: float = 1.90
const AIRLOCK_CLEAR_DOOR_H_M: float = 2.70
const AIRLOCK_CAB_WIDTH_M: float = 3.60
const AIRLOCK_CAB_DEPTH_M: float = 3.60
const AIRLOCK_CAB_HEIGHT_M: float = 4.20

# ==============================================================================
# Signals
# ==============================================================================
signal stage_completed(next_level_id: StringName)
signal checkpoint_reached(checkpoint_id: StringName, spawn_transform: Transform3D)
signal objective_updated(objective_text: String, marker_pos: Vector3)

# ==============================================================================
# Exported & Public Stage Properties
# ==============================================================================
@export var level_id: StringName = &"L01"
@export var level_index: int = 1
@export var stage_title: String = ""
@export var stage_subtitle: String = ""
@export var is_outdoor_stage: bool = false

var entry_airlock: Node3D = null
var exit_airlock: Node3D = null
var spawn_marker: Marker3D = null
var active_checkpoint_id: StringName = &"spawn"
var stage_elapsed_sec: float = 0.0
var enemies_root_override: Node3D = null
var vehicles_root_override: Node3D = null

# ==============================================================================
# Internal Container Nodes & Runtime Tracking
# ==============================================================================
var _stage_built: bool = false
var _entity_seq: int = 0

var _geometry_root: Node3D = null
var _puzzles_root: Node3D = null
var _interactables_root: Node3D = null
var _lights_root: Node3D = null
var _triggers_root: Node3D = null
var _checkpoints_root: Node3D = null
var _local_enemies_root: Node3D = null
var _local_vehicles_root: Node3D = null

var _indoor_material_cache: Dictionary = {}
var _loaded_resource_cache: Dictionary = {}
var _material_library_checked: bool = false
var _material_library_res: Resource = null

var _checkpoint_markers: Dictionary = {}
var _fired_one_shot_triggers: Dictionary = {}
var _workbench_granted_flags: Dictionary = {}
var _conduit_target_bindings: Dictionary = {}
var _active_waves: Dictionary = {}
var _signal_connections: Array[Dictionary] = []

var _tracked_cubes: Array[Node3D] = []
var _tracked_dispensers: Array[Node3D] = []
var _tracked_pads: Array[Node3D] = []
var _tracked_conduit_nodes: Array[Node3D] = []
var _tracked_laser_nodes: Array[Node3D] = []
var _tracked_conduit_lines: Array[Node3D] = []
var _tracked_doors: Array[Node3D] = []
var _tracked_phase_gates: Array[Node3D] = []


# ==============================================================================
# Interactive Jolt 3D Fallback Classes (Zero-Soft-Lock Headless / Partial Load)
# ==============================================================================

class _FallbackFaradayCube extends RigidBody3D:
	signal cube_charged_changed(cube: Node3D, is_charged: bool)
	signal cube_vaporized(cube: Node3D)

	var cube_id: StringName = &"CUBE_FALLBACK"
	var cube_variant: StringName = &"standard"
	var _charged: bool = false
	var _pad_energized: bool = false
	var _carried: bool = false

	func _ready() -> void:
		PhysicsLayersScript.configure_prop(self)
		mass = 18.0
		add_to_group(&"faraday_cubes")
		add_to_group(&"puzzle_cubes")
		add_to_group(&"interactable")
		var col: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(0.72, 0.72, 0.72)
		col.shape = box
		add_child(col)
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(0.72, 0.72, 0.72)
		mi.mesh = bm
		add_child(mi)

	func is_charged() -> bool:
		return _charged or _pad_energized

	func is_carried() -> bool:
		return _carried

	func set_pad_energized(energized: bool) -> void:
		var prev: bool = is_charged()
		_pad_energized = energized
		if energized:
			_charged = true
		if prev != is_charged():
			cube_charged_changed.emit(self, is_charged())

	func apply_emp(_dur: float = 6.0, _dmg: float = 0.0, _src: Node = null) -> void:
		if cube_variant == &"capacitor":
			_charged = true
			cube_charged_changed.emit(self, true)

	func fizzle() -> void:
		cube_vaporized.emit(self)


class _FallbackCubeDispenser extends Node3D:
	signal cube_dispensed(cube: Node3D)

	var dispenser_id: StringName = &"DISPENSER_FALLBACK"
	var cube_variant: StringName = &"standard"
	var auto_dispense_on_ready: bool = true
	var _powered: bool = true
	var _spawned_cube: Node3D = null

	func _ready() -> void:
		add_to_group(&"cube_dispensers")
		var sb: StaticBody3D = StaticBody3D.new()
		PhysicsLayersScript.configure_static(sb)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = Vector3(1.1, 0.5, 1.1)
		cs.shape = bx
		sb.add_child(cs)
		add_child(sb)
		if auto_dispense_on_ready and _powered:
			request_dispense()

	func set_powered(active: bool) -> void:
		_powered = active
		if _powered and not (is_instance_valid(_spawned_cube) and _spawned_cube is Node3D):
			request_dispense()

	func request_dispense() -> Node3D:
		if is_instance_valid(_spawned_cube) and _spawned_cube is Node3D:
			return _spawned_cube
		var cube: _FallbackFaradayCube = _FallbackFaradayCube.new()
		cube.cube_variant = cube_variant
		cube.position = Vector3(0.0, -1.15, 0.0)
		add_child(cube)
		_spawned_cube = cube
		cube_dispensed.emit(cube)
		return cube


class _FallbackPedestalPad extends StaticBody3D:
	signal pad_state_changed(pad_id: StringName, is_active: bool)

	var pad_id: StringName = &"PAD_FALLBACK"
	var pad_mode: StringName = &"pressure_plate"
	var requires_charged_cube: bool = false
	var energizes_resting_cube: bool = false
	var _is_active: bool = false
	var _area: Area3D = null

	func _ready() -> void:
		PhysicsLayersScript.configure_static(self)
		add_to_group(&"puzzle_pads")
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = Vector3(1.8, 0.14, 1.8)
		cs.shape = bx
		cs.position = Vector3(0.0, 0.07, 0.0)
		add_child(cs)

		_area = Area3D.new()
		_area.collision_layer = 0
		_area.collision_mask = (
			PhysicsLayersScript.PLAYER_BODY
			| PhysicsLayersScript.DYNAMIC_PROPS
			| PhysicsLayersScript.ENEMIES_NPCS
		)
		_area.monitoring = true
		_area.monitorable = false
		var tcs: CollisionShape3D = CollisionShape3D.new()
		var tbx: BoxShape3D = BoxShape3D.new()
		tbx.size = Vector3(1.42, 0.56, 1.42)
		tcs.shape = tbx
		tcs.position = Vector3(0.0, 0.35, 0.0)
		_area.add_child(tcs)
		add_child(_area)
		_area.body_entered.connect(_on_body_changed)
		_area.body_exited.connect(_on_body_changed)

	func _exit_tree() -> void:
		if is_instance_valid(_area) and _area is Area3D:
			if _area.body_entered.is_connected(_on_body_changed):
				_area.body_entered.disconnect(_on_body_changed)
			if _area.body_exited.is_connected(_on_body_changed):
				_area.body_exited.disconnect(_on_body_changed)

	func _on_body_changed(_body: Node3D) -> void:
		if not (is_instance_valid(_area) and _area is Area3D and _area.is_inside_tree()):
			return
		var next_state: bool = false
		for ov: Node3D in _area.get_overlapping_bodies():
			if not (is_instance_valid(ov) and ov is Node3D) or ov == self:
				continue
			if pad_mode == &"player_only":
				if ov.is_in_group(&"player"):
					next_state = true
					break
			elif requires_charged_cube:
				if ov.has_method(&"is_charged") and bool(ov.call(&"is_charged")):
					next_state = true
					break
			else:
				if ov.is_in_group(&"player") or ov.is_in_group(&"faraday_cubes") or ov is RigidBody3D:
					next_state = true
					break
		set_powered(next_state)

	func set_powered(active: bool) -> void:
		if _is_active == active:
			return
		_is_active = active
		pad_state_changed.emit(pad_id, _is_active)

	func is_powered() -> bool:
		return _is_active

	func is_active() -> bool:
		return _is_active


class _FallbackConduitLine extends Node3D:
	signal conduit_power_changed(conduit_id: StringName, is_powered: bool)

	var conduit_id: StringName = &"CONDUIT_FALLBACK"
	var logic_gate: StringName = &"AND"
	var invert_output: bool = false
	var waypoints: PackedVector3Array = PackedVector3Array()
	var _inputs: Array[Node] = []
	var _targets: Array[Node] = []
	var _is_powered: bool = false
	var _latched: bool = false

	func set_waypoints(pts: PackedVector3Array) -> void:
		waypoints = pts

	func add_input_node(node: Node) -> void:
		if is_instance_valid(node) and node is Node and not _inputs.has(node):
			_inputs.append(node)
			for sig: StringName in [
				&"pad_state_changed",
				&"receiver_state_changed",
				&"conduit_state_changed",
				&"conduit_power_changed",
			]:
				if node.has_signal(sig) and not node.is_connected(sig, _on_upstream_signal):
					node.connect(sig, _on_upstream_signal)
			evaluate_logic()

	func add_target_node(node: Node) -> void:
		if is_instance_valid(node) and node is Node and not _targets.has(node):
			_targets.append(node)
			_push_target(node)

	func _exit_tree() -> void:
		for inp: Node in _inputs:
			if is_instance_valid(inp) and inp is Node:
				for sig: StringName in [
					&"pad_state_changed",
					&"receiver_state_changed",
					&"conduit_state_changed",
					&"conduit_power_changed",
				]:
					if inp.has_signal(sig) and inp.is_connected(sig, _on_upstream_signal):
						inp.disconnect(sig, _on_upstream_signal)
		_inputs.clear()
		_targets.clear()

	func _on_upstream_signal(_a: Variant = null, _b: Variant = null) -> void:
		evaluate_logic()

	func get_input_states() -> Array[bool]:
		var res: Array[bool] = []
		for inp: Node in _inputs:
			if is_instance_valid(inp) and inp is Node:
				if inp.has_method(&"is_powered"):
					res.append(bool(inp.call(&"is_powered")))
				elif inp.has_method(&"is_active"):
					res.append(bool(inp.call(&"is_active")))
				else:
					res.append(false)
		return res

	func evaluate_logic() -> bool:
		var states: Array[bool] = get_input_states()
		var total: int = states.size()
		var active_cnt: int = 0
		for st: bool in states:
			if st:
				active_cnt += 1
		var gate_upper: String = String(logic_gate).to_upper()
		var raw: bool = false
		if gate_upper == "OR":
			raw = total > 0 and active_cnt > 0
		elif gate_upper == "XOR":
			raw = total > 0 and (active_cnt % 2) == 1
		elif gate_upper == "NAND":
			raw = total > 0 and active_cnt < total
		elif gate_upper == "LATCH_ONCE":
			if total > 0 and active_cnt == total:
				_latched = true
			raw = _latched
		else:
			raw = total > 0 and active_cnt == total
		var next_pow: bool = (not raw) if invert_output else raw
		if next_pow != _is_powered:
			_is_powered = next_pow
			for t: Node in _targets:
				_push_target(t)
			conduit_power_changed.emit(conduit_id, _is_powered)
		return _is_powered

	func _push_target(t: Node) -> void:
		if not (is_instance_valid(t) and t is Node):
			return
		if t.has_method(&"set_powered"):
			t.call(&"set_powered", _is_powered)
		elif _is_powered and t.has_method(&"unlock"):
			t.call(&"unlock")
		elif (not _is_powered) and t.has_method(&"lock"):
			t.call(&"lock")

	func set_powered(active: bool) -> void:
		if _is_powered == active:
			return
		_is_powered = active
		for t: Node in _targets:
			_push_target(t)
		conduit_power_changed.emit(conduit_id, _is_powered)

	func is_powered() -> bool:
		return _is_powered

	func is_active() -> bool:
		return _is_powered


class _FallbackSignboard extends Node3D:
	var chamber_number: int = 1
	var chamber_title: String = ""
	var _bound_conduit: Node = null
	var _label: Label3D = null

	func _ready() -> void:
		add_to_group(&"puzzle_signboards")
		var mi: MeshInstance3D = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(1.35, 1.85, 0.08)
		mi.mesh = bm
		add_child(mi)
		_label = Label3D.new()
		_label.position = Vector3(0.0, 0.25, 0.05)
		_label.font_size = 28
		_label.text = "CHAMBER %02d · %s" % [chamber_number, chamber_title]
		add_child(_label)

	func bind_conduit_line(conduit: Node) -> void:
		_bound_conduit = conduit if (is_instance_valid(conduit) and conduit is Node) else null


class _FallbackLaserNode extends Node3D:
	signal receiver_state_changed(node_id: StringName, is_active: bool)

	var node_id: StringName = &"LASER_FALLBACK"
	var node_role: StringName = &"emitter"
	var is_beam_splitter: bool = false
	var oscillate_speed_deg: float = 0.0
	var _powered: bool = false

	func _ready() -> void:
		add_to_group(&"laser_relays")
		_powered = (node_role != &"receiver")
		var sb: StaticBody3D = StaticBody3D.new()
		PhysicsLayersScript.configure_static(sb)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var cyl: CylinderShape3D = CylinderShape3D.new()
		cyl.radius = 0.36
		cyl.height = 1.2
		cs.shape = cyl
		cs.position = Vector3(0.0, 0.6, 0.0)
		sb.add_child(cs)
		add_child(sb)

	func set_powered(active: bool) -> void:
		var changed: bool = (_powered != active)
		_powered = active
		if changed and node_role == &"receiver":
			receiver_state_changed.emit(node_id, _powered)

	func is_powered() -> bool:
		return _powered

	func is_active() -> bool:
		return _powered


class _FallbackPhaseGate extends Node3D:
	signal gate_state_changed(gate_id: StringName, is_active: bool)

	var gate_id: StringName = &"GATE_FALLBACK"
	var field_type: StringName = &"emancipation"
	var gate_size: Vector2 = Vector2(3.6, 3.2)
	var is_horizontal_bridge: bool = false
	var allow_quickhack_disrupt: bool = true
	var _powered: bool = true
	var _blocker: StaticBody3D = null
	var _blocker_shape: CollisionShape3D = null
	var _mesh_inst: MeshInstance3D = null

	func _ready() -> void:
		add_to_group(&"phase_field_gates")
		_blocker = StaticBody3D.new()
		_blocker_shape = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		if is_horizontal_bridge:
			bx.size = Vector3(maxf(0.8, gate_size.x), 0.16, maxf(1.2, gate_size.y))
			_blocker_shape.position = Vector3.ZERO
		else:
			bx.size = Vector3(maxf(0.8, gate_size.x), maxf(1.2, gate_size.y), 0.16)
			_blocker_shape.position = Vector3(0.0, bx.size.y * 0.5, 0.0)
		_blocker_shape.shape = bx
		_blocker.add_child(_blocker_shape)
		add_child(_blocker)

		_mesh_inst = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = bx.size
		_mesh_inst.mesh = bm
		_mesh_inst.position = _blocker_shape.position
		add_child(_mesh_inst)
		_sync_state()

	func _sync_state() -> void:
		var solid: bool = _powered and field_type != &"emancipation"
		if is_instance_valid(_blocker_shape) and _blocker_shape is CollisionShape3D:
			_blocker_shape.disabled = not solid
		if is_instance_valid(_blocker) and _blocker is StaticBody3D:
			if solid:
				PhysicsLayersScript.configure_static(_blocker)
			else:
				PhysicsLayersScript.apply(_blocker, 0, 0)
		if is_instance_valid(_mesh_inst) and _mesh_inst is MeshInstance3D:
			_mesh_inst.visible = _powered

	func set_powered(active: bool) -> void:
		if _powered == active:
			return
		_powered = active
		_sync_state()
		gate_state_changed.emit(gate_id, _powered)

	func is_powered() -> bool:
		return _powered

	func is_field_active() -> bool:
		return _powered


class _FallbackConduitNode extends StaticBody3D:
	signal conduit_state_changed(node_id: StringName, is_active: bool)

	var node_id: StringName = &"CNODE_FALLBACK"
	var conduit_type: StringName = &"arc_bridge"
	var turbine_submode: StringName = &"fan_blades"
	var active_duration_sec: float = 12.0
	var freeze_duration_sec: float = 12.0
	var latch_permanent: bool = false
	var is_damageable: bool = true
	var _powered: bool = false

	func _ready() -> void:
		PhysicsLayersScript.configure_static(self)
		add_to_group(&"interactable")
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = Vector3(1.0, 1.2, 1.0)
		cs.shape = bx
		cs.position = Vector3(0.0, 0.6, 0.0)
		add_child(cs)

	func set_powered(active: bool) -> void:
		if _powered == active:
			return
		_powered = active
		conduit_state_changed.emit(node_id, _powered)

	func is_powered() -> bool:
		return _powered

	func is_active() -> bool:
		return _powered

	func apply_emp(_dur: float = 4.0, _dmg: float = 0.0, _src: Node = null) -> void:
		if conduit_type == &"arc_bridge":
			set_powered(true)

	func apply_cryo(_stacks: float = 1.0, _src: Node = null) -> void:
		if conduit_type == &"cryo_turbine":
			set_powered(true)

	func apply_quickhack(hack_id: StringName, _hacker: Node = null, _params: Dictionary = {}) -> bool:
		if conduit_type == &"arc_bridge" and hack_id == SchemasScript.HACK_SHORT_CIRCUIT:
			set_powered(true)
			return true
		return false

	func apply_damage(
		amount: float,
		_hit_pos: Vector3 = Vector3.ZERO,
		_src: Node = null,
		damage_type: StringName = &"kinetic",
		_wp: bool = false
	) -> float:
		if not is_finite(amount) or amount <= 0.0:
			return 0.0
		if conduit_type == &"arc_bridge" and damage_type == &"emp":
			set_powered(true)
			return amount
		if conduit_type == &"cryo_turbine" and damage_type == &"cryo":
			set_powered(true)
			return amount
		if conduit_type == &"plasma_cryolock" and (damage_type == &"plasma" or damage_type == &"thermite"):
			set_powered(true)
			return amount
		if conduit_type == &"rail_breaker" and damage_type == &"railgun":
			set_powered(true)
			return amount
		return 0.0


class _FallbackBoilerDoor extends Node3D:
	signal door_unlocked(door_id: StringName, source: StringName)
	signal door_state_changed(door_id: StringName, is_open: bool)

	var door_id: StringName = &"DOOR_FALLBACK"
	var door_label: String = ""
	var is_tunnel_hatch: bool = false
	var is_locked: bool = true
	var is_open: bool = false
	var _blocker: StaticBody3D = null
	var _blocker_shape: CollisionShape3D = null
	var _leaf_mesh: MeshInstance3D = null

	func _ready() -> void:
		add_to_group(&"interactable")
		add_to_group(&"hackable")
		add_to_group(&"boilerkey_doors")
		_leaf_mesh = MeshInstance3D.new()
		var bm: BoxMesh = BoxMesh.new()
		bm.size = Vector3(2.2, 2.8, 0.18)
		_leaf_mesh.mesh = bm
		_leaf_mesh.position = Vector3(0.0, 1.4, 0.0)
		add_child(_leaf_mesh)

		_blocker = StaticBody3D.new()
		_blocker_shape = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = Vector3(2.2, 2.8, 0.24)
		_blocker_shape.shape = bx
		_blocker_shape.position = Vector3(0.0, 1.4, 0.0)
		_blocker.add_child(_blocker_shape)
		add_child(_blocker)
		is_open = not is_locked
		_sync_door()

	func _sync_door() -> void:
		var closed: bool = is_locked or (not is_open)
		if is_instance_valid(_blocker_shape) and _blocker_shape is CollisionShape3D:
			_blocker_shape.disabled = not closed
		if is_instance_valid(_blocker) and _blocker is StaticBody3D:
			if closed:
				PhysicsLayersScript.configure_static(_blocker)
			else:
				PhysicsLayersScript.apply(_blocker, 0, 0)
		if is_instance_valid(_leaf_mesh) and _leaf_mesh is MeshInstance3D:
			_leaf_mesh.position.x = 0.0 if closed else 2.05

	func unlock(source: StringName = &"") -> bool:
		var was_locked: bool = is_locked
		is_locked = false
		is_open = true
		_sync_door()
		if was_locked:
			door_unlocked.emit(door_id, source)
			door_state_changed.emit(door_id, true)
		return true

	func lock() -> void:
		is_locked = true
		is_open = false
		_sync_door()
		door_state_changed.emit(door_id, false)

	func set_open(open_flag: bool) -> void:
		if is_locked and open_flag:
			return
		is_open = open_flag
		_sync_door()
		door_state_changed.emit(door_id, is_open)


class _FallbackAirlockElevator extends Node3D:
	signal airlock_completed(next_level_id: StringName, cab_transform: Transform3D)
	signal airlock_unlocked(airlock_id: StringName)

	var airlock_id: StringName = &"AIRLOCK_FALLBACK"
	var next_level_id: StringName = &"L02"
	var starts_unlocked: bool = false
	var is_arrival_airlock: bool = false
	var _unlocked: bool = false
	var _powered: bool = false
	var _completed: bool = false
	var _outer_blocker: StaticBody3D = null
	var _outer_shape: CollisionShape3D = null
	var _inner_blocker: StaticBody3D = null
	var _inner_shape: CollisionShape3D = null
	var _interior_area: Area3D = null

	func _ready() -> void:
		add_to_group(&"airlock_elevators")
		add_to_group(&"interactable")
		_unlocked = starts_unlocked
		_powered = starts_unlocked

		_outer_blocker = StaticBody3D.new()
		_outer_blocker.position = Vector3(0.0, 1.36, -1.70)
		_outer_shape = CollisionShape3D.new()
		var obx: BoxShape3D = BoxShape3D.new()
		obx.size = Vector3(1.94, 2.72, 0.16)
		_outer_shape.shape = obx
		_outer_blocker.add_child(_outer_shape)
		add_child(_outer_blocker)

		_inner_blocker = StaticBody3D.new()
		_inner_blocker.position = Vector3(0.0, 1.36, 1.70)
		_inner_shape = CollisionShape3D.new()
		var ibx: BoxShape3D = BoxShape3D.new()
		ibx.size = Vector3(1.94, 2.72, 0.16)
		_inner_shape.shape = ibx
		_inner_blocker.add_child(_inner_shape)
		add_child(_inner_blocker)

		_interior_area = Area3D.new()
		_interior_area.collision_layer = 0
		_interior_area.collision_mask = PhysicsLayersScript.PLAYER_BODY
		_interior_area.monitoring = true
		_interior_area.monitorable = false
		var acs: CollisionShape3D = CollisionShape3D.new()
		var abx: BoxShape3D = BoxShape3D.new()
		abx.size = Vector3(2.4, 3.0, 2.4)
		acs.shape = abx
		acs.position = Vector3(0.0, 1.5, 0.0)
		_interior_area.add_child(acs)
		add_child(_interior_area)
		_interior_area.body_entered.connect(_on_body_entered)

		_sync_blockers((_unlocked and not is_arrival_airlock), false)

	func _exit_tree() -> void:
		if is_instance_valid(_interior_area) and _interior_area is Area3D:
			if _interior_area.body_entered.is_connected(_on_body_entered):
				_interior_area.body_entered.disconnect(_on_body_entered)

	func _sync_blockers(outer_open: bool, inner_open: bool) -> void:
		if is_instance_valid(_outer_shape) and _outer_shape is CollisionShape3D:
			_outer_shape.disabled = outer_open
		if is_instance_valid(_outer_blocker) and _outer_blocker is StaticBody3D:
			if outer_open:
				PhysicsLayersScript.apply(_outer_blocker, 0, 0)
			else:
				PhysicsLayersScript.configure_static(_outer_blocker)

		if is_instance_valid(_inner_shape) and _inner_shape is CollisionShape3D:
			_inner_shape.disabled = inner_open
		if is_instance_valid(_inner_blocker) and _inner_blocker is StaticBody3D:
			if inner_open:
				PhysicsLayersScript.apply(_inner_blocker, 0, 0)
			else:
				PhysicsLayersScript.configure_static(_inner_blocker)

	func _on_body_entered(body: Node3D) -> void:
		if is_arrival_airlock or (not _unlocked) or _completed:
			return
		if is_instance_valid(body) and (body.is_in_group(&"player") or body is CharacterBody3D):
			_completed = true
			_sync_blockers(false, false)
			var xform: Transform3D = global_transform if is_inside_tree() else transform
			airlock_completed.emit(next_level_id, xform)

	func set_powered(active: bool) -> void:
		_powered = active
		if active:
			unlock()
		elif not starts_unlocked and not _completed:
			lock()

	func unlock() -> bool:
		var was_unlocked: bool = _unlocked
		_unlocked = true
		if not is_arrival_airlock and not _completed:
			_sync_blockers(true, false)
		if not was_unlocked:
			airlock_unlocked.emit(airlock_id)
		return true

	func lock() -> void:
		if _completed:
			return
		_unlocked = false
		_powered = false
		_sync_blockers(false, false)

	func open_arrival_doors() -> void:
		_sync_blockers(false, true)

	func is_powered() -> bool:
		return _powered

	func is_unlocked() -> bool:
		return _unlocked


# ==============================================================================
# Lifecycle & Virtual Hooks
# ==============================================================================

func _ready() -> void:
	_ensure_containers()
	_connect_event_bus_signals()
	ensure_stage_built()
	_enforce_shadowless_local_lights(self)


func _process(delta: float) -> void:
	if is_finite(delta) and delta > 0.0:
		stage_elapsed_sec += delta
	if not _active_waves.is_empty():
		_poll_enemy_waves()


func _exit_tree() -> void:
	_disconnect_all_tracked_signals()
	_indoor_material_cache.clear()
	_loaded_resource_cache.clear()
	_material_library_res = null
	_material_library_checked = false
	_checkpoint_markers.clear()
	_fired_one_shot_triggers.clear()
	_workbench_granted_flags.clear()
	_conduit_target_bindings.clear()
	_active_waves.clear()
	_tracked_cubes.clear()
	_tracked_dispensers.clear()
	_tracked_pads.clear()
	_tracked_conduit_nodes.clear()
	_tracked_laser_nodes.clear()
	_tracked_conduit_lines.clear()
	_tracked_doors.clear()
	_tracked_phase_gates.clear()


func ensure_stage_built() -> void:
	_ensure_containers()
	if not _stage_built:
		_stage_built = true
		_build_stage()

	if not (is_instance_valid(spawn_marker) and spawn_marker is Marker3D):
		if _checkpoint_markers.has(&"spawn"):
			var existing_cp: Variant = _checkpoint_markers[&"spawn"]
			if is_instance_valid(existing_cp) and existing_cp is Marker3D:
				spawn_marker = existing_cp as Marker3D
		if not (is_instance_valid(spawn_marker) and spawn_marker is Marker3D):
			var default_marker: Marker3D = Marker3D.new()
			default_marker.name = "DefaultSpawnMarker"
			default_marker.position = Vector3(0.0, 0.1, 0.0)
			get_checkpoints_root().add_child(default_marker)
			spawn_marker = default_marker

	if not _checkpoint_markers.has(&"spawn") and is_instance_valid(spawn_marker) and spawn_marker is Marker3D:
		_checkpoint_markers[&"spawn"] = spawn_marker

	_enforce_shadowless_local_lights(self)


## Virtual stage construction hook implemented by L01..L12 subclasses.
func _build_stage() -> void:
	pass


## Virtual stage activation hook called when player enters or spawns into this stage.
func on_stage_activated(_player: Node3D) -> void:
	if is_instance_valid(entry_airlock) and entry_airlock is Node3D:
		if entry_airlock.has_method(&"open_arrival_doors"):
			entry_airlock.call(&"open_arrival_doors")
		elif entry_airlock.has_method(&"unlock"):
			entry_airlock.call(&"unlock")


## Deterministically solves all tracked stage puzzles, doors, barriers, waves, and unlocks exit airlock.
func solve_for_automated_test() -> bool:
	ensure_stage_built()

	# 1. Power/energize tracked Faraday cubes (for capacitor sockets).
	for cube: Node3D in _tracked_cubes:
		if not (is_instance_valid(cube) and cube is Node3D):
			continue
		if cube.has_method(&"set_pad_energized"):
			cube.call(&"set_pad_energized", true)
		elif cube.has_method(&"apply_emp"):
			cube.call(&"apply_emp", 30.0, 0.0, self)

	# 2. Deterministically activate all tracked floor pedestal pads.
	for pad: Node3D in _tracked_pads:
		if not (is_instance_valid(pad) and pad is Node3D):
			continue
		if pad.has_method(&"set_powered"):
			pad.call(&"set_powered", true)
		else:
			pad.set_physics_process(false)
			if "_is_active" in pad:
				pad.set(&"_is_active", true)
			if pad.has_method(&"_apply_status_visuals"):
				pad.call(&"_apply_status_visuals")
			if pad.has_signal(&"pad_state_changed"):
				var pid_var: Variant = pad.get(&"pad_id") if ("pad_id" in pad) else &"PAD_SOLVED"
				pad.emit_signal(&"pad_state_changed", StringName(str(pid_var)), true)

	# 3. Activate all weapon-reactive ConduitNodes permanently across all 4 modes.
	for cnode: Node3D in _tracked_conduit_nodes:
		if not (is_instance_valid(cnode) and cnode is Node3D):
			continue
		if "latch_permanent" in cnode:
			cnode.set(&"latch_permanent", true)
		if cnode.has_method(&"set_powered"):
			cnode.call(&"set_powered", true)
		else:
			var ctype: StringName = StringName(str(cnode.get(&"conduit_type"))) if ("conduit_type" in cnode) else &"arc_bridge"
			if ctype == &"arc_bridge" and cnode.has_method(&"apply_emp"):
				cnode.call(&"apply_emp", 30.0, 25.0, self)
			elif ctype == &"cryo_turbine" and cnode.has_method(&"apply_cryo"):
				cnode.call(&"apply_cryo", 4.0, self)
			elif ctype == &"plasma_cryolock" and cnode.has_method(&"apply_damage"):
				cnode.call(&"apply_damage", 500.0, Vector3.ZERO, self, &"plasma", false)
			elif ctype == &"rail_breaker" and cnode.has_method(&"apply_damage"):
				cnode.call(&"apply_damage", 500.0, Vector3.ZERO, self, &"railgun", false)

	# 4. Power all laser emitters and force-charge all laser receivers.
	for lnode: Node3D in _tracked_laser_nodes:
		if not (is_instance_valid(lnode) and lnode is Node3D):
			continue
		var lrole: StringName = StringName(str(lnode.get(&"node_role"))) if ("node_role" in lnode) else &"emitter"
		if lnode.has_method(&"set_powered"):
			lnode.call(&"set_powered", true)
		if lrole == &"receiver":
			if lnode.has_method(&"force_instant_charge"):
				lnode.call(&"force_instant_charge")
			lnode.set_physics_process(false)

	# 5. Evaluate and force-power all PowerConduitLines + downstream targets.
	for cline: Node3D in _tracked_conduit_lines:
		if not (is_instance_valid(cline) and cline is Node3D):
			continue
		if cline.has_method(&"evaluate_logic"):
			cline.call(&"evaluate_logic")
		var now_powered: bool = bool(cline.call(&"is_powered")) if cline.has_method(&"is_powered") else false
		if not now_powered:
			if cline.has_method(&"set_powered"):
				cline.call(&"set_powered", true)
			else:
				cline.set_physics_process(false)
				if "_is_powered" in cline:
					cline.set(&"_is_powered", true)
				if cline.has_method(&"_apply_trace_material_state"):
					cline.call(&"_apply_trace_material_state")
				if cline.has_method(&"_dispatch_to_targets"):
					cline.call(&"_dispatch_to_targets")
				if cline.has_signal(&"conduit_power_changed"):
					var cid_var: Variant = cline.get(&"conduit_id") if ("conduit_id" in cline) else &"CONDUIT_SOLVED"
					cline.emit_signal(&"conduit_power_changed", StringName(str(cid_var)), true)
		_drive_bound_conduit_targets(cline, true)

	# 6. Unlock & open all tracked BoilerKeyDoors.
	for door: Node3D in _tracked_doors:
		if is_instance_valid(door) and door is Node3D:
			set_puzzle_target_powered(door, true)

	# 7. Disable vertical blocking PhaseFieldGates while keeping horizontal hardlight bridges powered.
	for gate: Node3D in _tracked_phase_gates:
		if not (is_instance_valid(gate) and gate is Node3D):
			continue
		var is_bridge: bool = bool(gate.get(&"is_horizontal_bridge")) if ("is_horizontal_bridge" in gate) else false
		if is_bridge:
			set_puzzle_target_powered(gate, true)
		else:
			set_puzzle_target_powered(gate, false)

	# 8. Eliminate all tracked wave enemies and fire wave-cleared callbacks.
	for wave_key: Variant in _active_waves.keys():
		var wdata_var: Variant = _active_waves[wave_key]
		if not (wdata_var is Dictionary):
			continue
		var wdata: Dictionary = wdata_var as Dictionary
		var enemies_var: Variant = wdata.get("enemies", [])
		if enemies_var is Array:
			var enemy_list: Array = enemies_var as Array
			for item: Variant in enemy_list:
				if is_instance_valid(item) and item is Node3D:
					_eliminate_enemy_for_test(item as Node3D)
	_poll_enemy_waves()

	# 9. Power & unlock exit airlock elevator.
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	return true


# ==============================================================================
# Container Accessors
# ==============================================================================

func get_geometry_root() -> Node3D:
	_ensure_containers()
	return _geometry_root


func get_puzzles_root() -> Node3D:
	_ensure_containers()
	return _puzzles_root


func get_interactables_root() -> Node3D:
	_ensure_containers()
	return _interactables_root


func get_lights_root() -> Node3D:
	_ensure_containers()
	return _lights_root


func get_triggers_root() -> Node3D:
	_ensure_containers()
	return _triggers_root


func get_checkpoints_root() -> Node3D:
	_ensure_containers()
	return _checkpoints_root


func get_enemies_root() -> Node3D:
	if is_instance_valid(enemies_root_override) and enemies_root_override is Node3D:
		return enemies_root_override
	_ensure_containers()
	return _local_enemies_root


func get_vehicles_root() -> Node3D:
	if is_instance_valid(vehicles_root_override) and vehicles_root_override is Node3D:
		return vehicles_root_override
	_ensure_containers()
	return _local_vehicles_root


func _ensure_containers() -> void:
	_geometry_root = _ensure_child_container("GeometryRoot", _geometry_root)
	_puzzles_root = _ensure_child_container("PuzzlesRoot", _puzzles_root)
	_interactables_root = _ensure_child_container("InteractablesRoot", _interactables_root)
	_lights_root = _ensure_child_container("LightsRoot", _lights_root)
	_triggers_root = _ensure_child_container("TriggersRoot", _triggers_root)
	_checkpoints_root = _ensure_child_container("CheckpointsRoot", _checkpoints_root)
	_local_enemies_root = _ensure_child_container("LocalEnemiesRoot", _local_enemies_root)
	_local_vehicles_root = _ensure_child_container("LocalVehiclesRoot", _local_vehicles_root)


func _ensure_child_container(node_name: String, cached: Node3D) -> Node3D:
	if is_instance_valid(cached) and cached is Node3D and cached.get_parent() == self:
		return cached
	var found: Node = get_node_or_null(node_name)
	if is_instance_valid(found) and found is Node3D:
		return found as Node3D
	var created: Node3D = Node3D.new()
	created.name = node_name
	add_child(created)
	return created


# ==============================================================================
# Dry Indoor Architectural Material Palette (16 Presets, vertex_color_use_as_albedo = false)
# ==============================================================================

func get_indoor_material(preset: StringName) -> StandardMaterial3D:
	var norm_key: StringName = _normalize_material_preset_key(preset)
	if _indoor_material_cache.has(norm_key):
		var cached_var: Variant = _indoor_material_cache[norm_key]
		if is_instance_valid(cached_var) and cached_var is StandardMaterial3D:
			return cached_var as StandardMaterial3D

	var lib_mat: StandardMaterial3D = _try_get_material_library_indoor(norm_key)
	if is_instance_valid(lib_mat) and lib_mat is StandardMaterial3D:
		lib_mat.vertex_color_use_as_albedo = false
		_indoor_material_cache[norm_key] = lib_mat
		return lib_mat

	var mat: StandardMaterial3D = _create_dry_indoor_material(norm_key)
	mat.vertex_color_use_as_albedo = false
	_indoor_material_cache[norm_key] = mat
	return mat


func _normalize_material_preset_key(preset: StringName) -> StringName:
	match preset:
		&"terrazzo", &"concrete", &"copper_faraday", &"brushed_steel", &"old_gold", \
		&"purdue_brick", &"limestone", &"georgian_marble", &"acoustic_oak", \
		&"cleanroom_epoxy", &"dark_ceiling", &"hazard_stripe", &"safety_glass", \
		&"cryo_ice", &"wet_tile", &"crimson_trim":
			return preset
		_:
			var clean: String = String(preset).strip_edges().to_lower()
			var candidate: StringName = StringName(clean)
			match candidate:
				&"terrazzo", &"concrete", &"copper_faraday", &"brushed_steel", &"old_gold", \
				&"purdue_brick", &"limestone", &"georgian_marble", &"acoustic_oak", \
				&"cleanroom_epoxy", &"dark_ceiling", &"hazard_stripe", &"safety_glass", \
				&"cryo_ice", &"wet_tile", &"crimson_trim":
					return candidate
				_:
					return &"concrete"


func _try_get_material_library_indoor(preset: StringName) -> StandardMaterial3D:
	if not _material_library_checked:
		_material_library_checked = true
		if ResourceLoader.exists(PATH_MATERIAL_LIBRARY):
			_material_library_res = ResourceLoader.load(PATH_MATERIAL_LIBRARY)
	if is_instance_valid(_material_library_res) and _material_library_res.has_method(&"get_indoor_material"):
		var raw_mat: Variant = _material_library_res.call(&"get_indoor_material", preset)
		if is_instance_valid(raw_mat) and raw_mat is StandardMaterial3D:
			var dup_mat: StandardMaterial3D = (raw_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			if is_instance_valid(dup_mat):
				dup_mat.vertex_color_use_as_albedo = false
				return dup_mat
	return null


func _create_dry_indoor_material(preset: StringName) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.roughness = 0.72
	mat.metallic = 0.02

	match preset:
		&"terrazzo":
			mat.albedo_color = Color(0.75, 0.73, 0.68, 1.0)
			mat.roughness = 0.34
			mat.metallic = 0.04
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.20
			mat.clearcoat_roughness = 0.26
		&"concrete":
			mat.albedo_color = Color(0.53, 0.54, 0.56, 1.0)
			mat.roughness = 0.78
			mat.metallic = 0.02
		&"copper_faraday":
			mat.albedo_color = Color(0.77, 0.46, 0.24, 1.0)
			mat.metallic = 0.90
			mat.roughness = 0.27
			mat.metallic_specular = 0.66
		&"brushed_steel":
			mat.albedo_color = Color(0.62, 0.65, 0.69, 1.0)
			mat.metallic = 0.85
			mat.roughness = 0.32
			mat.metallic_specular = 0.62
		&"old_gold":
			mat.albedo_color = Color(0.82, 0.66, 0.31, 1.0)
			mat.metallic = 0.80
			mat.roughness = 0.28
			mat.metallic_specular = 0.65
		&"purdue_brick":
			mat.albedo_color = Color(0.52, 0.23, 0.17, 1.0)
			mat.roughness = 0.84
			mat.metallic = 0.0
		&"limestone":
			mat.albedo_color = Color(0.79, 0.76, 0.69, 1.0)
			mat.roughness = 0.70
			mat.metallic = 0.0
		&"georgian_marble":
			mat.albedo_color = Color(0.86, 0.84, 0.80, 1.0)
			mat.roughness = 0.22
			mat.metallic = 0.04
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.36
			mat.clearcoat_roughness = 0.16
		&"acoustic_oak":
			mat.albedo_color = Color(0.58, 0.41, 0.24, 1.0)
			mat.roughness = 0.55
			mat.metallic = 0.0
		&"cleanroom_epoxy":
			mat.albedo_color = Color(0.82, 0.85, 0.88, 1.0)
			mat.roughness = 0.24
			mat.metallic = 0.05
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.32
			mat.clearcoat_roughness = 0.18
		&"dark_ceiling":
			mat.albedo_color = Color(0.14, 0.15, 0.18, 1.0)
			mat.roughness = 0.88
			mat.metallic = 0.08
		&"hazard_stripe":
			mat.albedo_color = Color(0.89, 0.64, 0.14, 1.0)
			mat.roughness = 0.44
			mat.metallic = 0.18
		&"safety_glass":
			mat.albedo_color = Color(0.66, 0.81, 0.89, 0.28)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.08
			mat.metallic = 0.12
			mat.metallic_specular = 0.78
		&"cryo_ice":
			mat.albedo_color = Color(0.62, 0.88, 0.98, 1.0)
			mat.roughness = 0.14
			mat.metallic = 0.08
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.55
			mat.clearcoat_roughness = 0.10
			mat.emission_enabled = true
			mat.emission = Color(0.16, 0.48, 0.68, 1.0)
			mat.emission_energy_multiplier = 0.22
		&"wet_tile":
			mat.albedo_color = Color(0.32, 0.36, 0.40, 1.0)
			mat.roughness = 0.18
			mat.metallic = 0.06
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.58
			mat.clearcoat_roughness = 0.10
		&"crimson_trim":
			mat.albedo_color = Color(0.68, 0.15, 0.17, 1.0)
			mat.roughness = 0.36
			mat.metallic = 0.32
		_:
			mat.albedo_color = Color(0.53, 0.54, 0.56, 1.0)
			mat.roughness = 0.78
			mat.metallic = 0.02

	return mat


# ==============================================================================
# Sealed Architectural & Flush 3-Collider Portal Builders (0.00mm Gaps)
# ==============================================================================

func build_slab(
	parent: Node3D,
	slab_name: String,
	center: Vector3,
	size: Vector3,
	mat_preset: StringName = &"concrete",
	with_collider: bool = true
) -> StaticBody3D:
	var target_parent: Node3D = parent if (is_instance_valid(parent) and parent is Node3D) else get_geometry_root()
	var safe_size: Vector3 = Vector3(
		maxf(0.01, size.x) if is_finite(size.x) else 1.0,
		maxf(0.01, size.y) if is_finite(size.y) else 1.0,
		maxf(0.01, size.z) if is_finite(size.z) else 1.0
	)
	var safe_center: Vector3 = center if center.is_finite() else Vector3.ZERO

	var body: StaticBody3D = StaticBody3D.new()
	body.name = slab_name if not slab_name.is_empty() else "Slab"
	body.position = safe_center

	if with_collider:
		PhysicsLayersScript.configure_static(body)
		var col: CollisionShape3D = CollisionShape3D.new()
		col.name = "SlabCollider"
		var box_shape: BoxShape3D = BoxShape3D.new()
		box_shape.size = safe_size
		col.shape = box_shape
		body.add_child(col)
	else:
		body.collision_layer = 0
		body.collision_mask = 0

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.name = "SlabMesh"
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = safe_size
	var mat: StandardMaterial3D = get_indoor_material(mat_preset)
	box_mesh.material = mat
	mesh_inst.mesh = box_mesh
	mesh_inst.material_override = mat
	if mat_preset == &"safety_glass":
		mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mesh_inst)

	target_parent.add_child(body)
	return body


func build_sealed_chamber(
	chamber_name: String,
	floor_center: Vector3,
	interior_size: Vector3,
	floor_mat: StringName = &"terrazzo",
	wall_mat: StringName = &"concrete",
	ceiling_mat: StringName = &"dark_ceiling",
	wall_thickness: float = 0.40,
	open_walls: Dictionary = {}
) -> Node3D:
	var chamber_root: Node3D = Node3D.new()
	chamber_root.name = chamber_name if not chamber_name.is_empty() else "SealedChamber"
	get_geometry_root().add_child(chamber_root)

	var safe_fc: Vector3 = floor_center if floor_center.is_finite() else Vector3.ZERO
	var ix: float = maxf(1.2, interior_size.x) if is_finite(interior_size.x) else 8.0
	var iy: float = maxf(2.4, interior_size.y) if is_finite(interior_size.y) else 4.2
	var iz: float = maxf(1.2, interior_size.z) if is_finite(interior_size.z) else 8.0
	var wt: float = maxf(0.10, wall_thickness) if is_finite(wall_thickness) else DEFAULT_WALL_THICKNESS_M

	var north_spec: Variant = _lookup_open_wall_spec(open_walls, "north")
	var south_spec: Variant = _lookup_open_wall_spec(open_walls, "south")
	var east_spec: Variant = _lookup_open_wall_spec(open_walls, "east")
	var west_spec: Variant = _lookup_open_wall_spec(open_walls, "west")
	var ceiling_spec: Variant = _lookup_open_wall_spec(open_walls, "ceiling")

	var north_full_open: bool = (typeof(north_spec) == TYPE_BOOL and bool(north_spec))
	var south_full_open: bool = (typeof(south_spec) == TYPE_BOOL and bool(south_spec))
	var east_full_open: bool = (typeof(east_spec) == TYPE_BOOL and bool(east_spec))
	var west_full_open: bool = (typeof(west_spec) == TYPE_BOOL and bool(west_spec))
	var omit_ceiling: bool = (
		(typeof(ceiling_spec) == TYPE_BOOL and bool(ceiling_spec))
		or ceiling_mat == &"none"
	)

	# Trim overhang on any full-open wall face so adjacent chambers meet cleanly at 0.00mm without z-fighting.
	var min_x: float = safe_fc.x - ix * 0.5 - (0.0 if west_full_open else wt)
	var max_x: float = safe_fc.x + ix * 0.5 + (0.0 if east_full_open else wt)
	var min_z: float = safe_fc.z - iz * 0.5 - (0.0 if north_full_open else wt)
	var max_z: float = safe_fc.z + iz * 0.5 + (0.0 if south_full_open else wt)

	var slab_span_x: float = maxf(0.2, max_x - min_x)
	var slab_span_z: float = maxf(0.2, max_z - min_z)
	var slab_mid_x: float = 0.5 * (min_x + max_x)
	var slab_mid_z: float = 0.5 * (min_z + max_z)

	# 1. Floor slab: top surface sits EXACTLY at floor_center.y (0.50m thick centered at floor_center.y - 0.25).
	build_slab(
		chamber_root,
		"Floor",
		Vector3(slab_mid_x, safe_fc.y - FLOOR_SLAB_THICKNESS_M * 0.5, slab_mid_z),
		Vector3(slab_span_x, FLOOR_SLAB_THICKNESS_M, slab_span_z),
		floor_mat,
		true
	)

	# 2. Ceiling slab: bottom surface sits EXACTLY at floor_center.y + interior_size.y (0.40m thick centered +0.20).
	if not omit_ceiling:
		build_slab(
			chamber_root,
			"Ceiling",
			Vector3(slab_mid_x, safe_fc.y + iy + CEILING_SLAB_THICKNESS_M * 0.5, slab_mid_z),
			Vector3(slab_span_x, CEILING_SLAB_THICKNESS_M, slab_span_z),
			ceiling_mat,
			true
		)

	# 3. North (-Z), South (+Z), East (+X), West (-X) perimeter walls.
	# North & South span [min_x .. max_x] to seal corners; East & West span iz cleanly between them.
	if not north_full_open:
		var north_base: Vector3 = Vector3(slab_mid_x, safe_fc.y, safe_fc.z - iz * 0.5 - wt * 0.5)
		if north_spec is Dictionary:
			_build_chamber_wall_from_dict(
				chamber_root,
				"NorthWall",
				north_base,
				slab_span_x,
				iy,
				wt,
				0.0,
				1.0,
				safe_fc.x - slab_mid_x,
				north_spec as Dictionary,
				wall_mat
			)
		else:
			build_slab(
				chamber_root,
				"NorthWall",
				Vector3(slab_mid_x, safe_fc.y + iy * 0.5, north_base.z),
				Vector3(slab_span_x, iy, wt),
				wall_mat,
				true
			)

	if not south_full_open:
		var south_base: Vector3 = Vector3(slab_mid_x, safe_fc.y, safe_fc.z + iz * 0.5 + wt * 0.5)
		if south_spec is Dictionary:
			# yaw_deg = 180.0 makes local +Z face into chamber (-Z) and local +X point along world -X.
			_build_chamber_wall_from_dict(
				chamber_root,
				"SouthWall",
				south_base,
				slab_span_x,
				iy,
				wt,
				180.0,
				-1.0,
				slab_mid_x - safe_fc.x,
				south_spec as Dictionary,
				wall_mat
			)
		else:
			build_slab(
				chamber_root,
				"SouthWall",
				Vector3(slab_mid_x, safe_fc.y + iy * 0.5, south_base.z),
				Vector3(slab_span_x, iy, wt),
				wall_mat,
				true
			)

	if not east_full_open:
		var east_base: Vector3 = Vector3(safe_fc.x + ix * 0.5 + wt * 0.5, safe_fc.y, safe_fc.z)
		if east_spec is Dictionary:
			# yaw_deg = -90.0 makes local +Z face into chamber (-X) and local +X point along world +Z.
			_build_chamber_wall_from_dict(
				chamber_root,
				"EastWall",
				east_base,
				iz,
				iy,
				wt,
				-90.0,
				1.0,
				0.0,
				east_spec as Dictionary,
				wall_mat
			)
		else:
			build_slab(
				chamber_root,
				"EastWall",
				Vector3(east_base.x, safe_fc.y + iy * 0.5, safe_fc.z),
				Vector3(wt, iy, iz),
				wall_mat,
				true
			)

	if not west_full_open:
		var west_base: Vector3 = Vector3(safe_fc.x - ix * 0.5 - wt * 0.5, safe_fc.y, safe_fc.z)
		if west_spec is Dictionary:
			# yaw_deg = 90.0 makes local +Z face into chamber (+X) and local +X point along world -Z.
			_build_chamber_wall_from_dict(
				chamber_root,
				"WestWall",
				west_base,
				iz,
				iy,
				wt,
				90.0,
				-1.0,
				0.0,
				west_spec as Dictionary,
				wall_mat
			)
		else:
			build_slab(
				chamber_root,
				"WestWall",
				Vector3(west_base.x, safe_fc.y + iy * 0.5, safe_fc.z),
				Vector3(wt, iy, iz),
				wall_mat,
				true
			)

	return chamber_root


func _lookup_open_wall_spec(open_walls: Dictionary, wall_key: String) -> Variant:
	if open_walls.is_empty():
		return null
	if open_walls.has(wall_key):
		return open_walls[wall_key]
	var sn_key: StringName = StringName(wall_key)
	if open_walls.has(sn_key):
		return open_walls[sn_key]
	var target_low: String = wall_key.to_lower()
	for k_var: Variant in open_walls.keys():
		if String(k_var).strip_edges().to_lower() == target_low:
			return open_walls[k_var]
	return null


func _build_chamber_wall_from_dict(
	parent: Node3D,
	wall_name: String,
	wall_base_center: Vector3,
	wall_width: float,
	wall_height: float,
	wall_thickness: float,
	yaw_deg: float,
	axis_sign: float,
	center_shift_local_x: float,
	spec: Dictionary,
	default_wall_mat: StringName
) -> Node3D:
	var open_w: float = _dict_float(spec, "width", _dict_float(spec, "opening_width", 2.80))
	var open_h: float = _dict_float(spec, "height", _dict_float(spec, "opening_height", 3.00))
	var raw_offset: float = _dict_float(spec, "offset", _dict_float(spec, "opening_offset_x", 0.0))
	var sill_y: float = _dict_float(spec, "sill_y", _dict_float(spec, "opening_sill_y", 0.0))
	var trim_mat_val: StringName = _dict_string_name(spec, "trim_mat", &"old_gold")
	var wall_mat_val: StringName = _dict_string_name(spec, "wall_mat", default_wall_mat)
	var local_offset_x: float = center_shift_local_x + raw_offset * axis_sign

	return build_partition_wall_with_opening(
		parent,
		wall_name,
		wall_base_center,
		wall_width,
		wall_height,
		wall_thickness,
		yaw_deg,
		open_w,
		open_h,
		local_offset_x,
		sill_y,
		wall_mat_val,
		trim_mat_val
	)


func build_partition_wall_with_opening(
	parent: Node3D,
	wall_name: String,
	wall_base_center: Vector3,
	wall_width: float,
	wall_height: float,
	wall_thickness: float,
	yaw_deg: float,
	opening_width: float,
	opening_height: float,
	opening_offset_x: float = 0.0,
	opening_sill_y: float = 0.0,
	wall_mat: StringName = &"concrete",
	trim_mat: StringName = &"old_gold"
) -> Node3D:
	var target_parent: Node3D = parent if (is_instance_valid(parent) and parent is Node3D) else get_geometry_root()
	var wall_root: Node3D = Node3D.new()
	wall_root.name = wall_name if not wall_name.is_empty() else "PartitionWall"
	wall_root.position = wall_base_center if wall_base_center.is_finite() else Vector3.ZERO
	wall_root.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	target_parent.add_child(wall_root)

	var safe_w: float = maxf(0.40, wall_width) if is_finite(wall_width) else 4.0
	var safe_h: float = maxf(0.50, wall_height) if is_finite(wall_height) else 4.0
	var safe_t: float = maxf(0.10, wall_thickness) if is_finite(wall_thickness) else DEFAULT_WALL_THICKNESS_M
	var safe_sill: float = clampf(opening_sill_y if is_finite(opening_sill_y) else 0.0, 0.0, maxf(0.0, safe_h - 0.25))
	var eff_open_w: float = clampf(opening_width if is_finite(opening_width) else 2.80, 0.20, safe_w)
	var eff_open_h: float = clampf(opening_height if is_finite(opening_height) else 3.00, 0.20, safe_h - safe_sill)

	var half_wall_w: float = safe_w * 0.5
	var max_offset: float = maxf(0.0, half_wall_w - eff_open_w * 0.5)
	var eff_off_x: float = clampf(opening_offset_x if is_finite(opening_offset_x) else 0.0, -max_offset, max_offset)

	var open_left_x: float = eff_off_x - eff_open_w * 0.5
	var open_right_x: float = eff_off_x + eff_open_w * 0.5
	var open_top_y: float = safe_sill + eff_open_h

	# 1. Left Flank Collider + Mesh (-half_wall_w .. open_left_x, full wall height -> 0.00mm vertical seam)
	var left_w: float = open_left_x - (-half_wall_w)
	if left_w > 0.005:
		build_slab(
			wall_root,
			"LeftFlank",
			Vector3(-half_wall_w + left_w * 0.5, safe_h * 0.5, 0.0),
			Vector3(left_w, safe_h, safe_t),
			wall_mat,
			true
		)

	# 2. Right Flank Collider + Mesh (open_right_x .. +half_wall_w, full wall height -> 0.00mm vertical seam)
	var right_w: float = half_wall_w - open_right_x
	if right_w > 0.005:
		build_slab(
			wall_root,
			"RightFlank",
			Vector3(open_right_x + right_w * 0.5, safe_h * 0.5, 0.0),
			Vector3(right_w, safe_h, safe_t),
			wall_mat,
			true
		)

	# 3. Overhead Lintel Collider + Mesh (open_left_x .. open_right_x, open_top_y .. safe_h -> 0.00mm header seal)
	var lintel_h: float = safe_h - open_top_y
	if lintel_h > 0.005:
		build_slab(
			wall_root,
			"OverheadLintel",
			Vector3(eff_off_x, open_top_y + lintel_h * 0.5, 0.0),
			Vector3(eff_open_w, lintel_h, safe_t),
			wall_mat,
			true
		)

	# 4. Optional Sill Collider + Mesh (for windows/hatches when opening_sill_y > 0)
	if safe_sill > 0.005:
		build_slab(
			wall_root,
			"OpeningSill",
			Vector3(eff_off_x, safe_sill * 0.5, 0.0),
			Vector3(eff_open_w, safe_sill, safe_t),
			wall_mat,
			true
		)

	# 5. Recessed Architectural Jamb & Soffit Reveal Trim Liners (visual framing, zero encroachment)
	var liner_thick: float = 0.035
	var liner_depth: float = safe_t + 0.016
	build_slab(
		wall_root,
		"LeftJambTrim",
		Vector3(open_left_x + liner_thick * 0.5, safe_sill + eff_open_h * 0.5, 0.0),
		Vector3(liner_thick, eff_open_h, liner_depth),
		trim_mat,
		false
	)
	build_slab(
		wall_root,
		"RightJambTrim",
		Vector3(open_right_x - liner_thick * 0.5, safe_sill + eff_open_h * 0.5, 0.0),
		Vector3(liner_thick, eff_open_h, liner_depth),
		trim_mat,
		false
	)
	build_slab(
		wall_root,
		"SoffitHeaderTrim",
		Vector3(eff_off_x, open_top_y - liner_thick * 0.5, 0.0),
		Vector3(eff_open_w, liner_thick, liner_depth),
		trim_mat,
		false
	)

	return wall_root


func mount_flush_boiler_door(
	parent: Node3D,
	wall_base_center: Vector3,
	wall_width: float,
	wall_height: float,
	yaw_deg: float,
	door_id: StringName,
	label_text: String,
	locked_default: bool = true,
	wall_mat: StringName = &"concrete"
) -> Node3D:
	var target_parent: Node3D = parent if (is_instance_valid(parent) and parent is Node3D) else get_geometry_root()
	var safe_center: Vector3 = wall_base_center if wall_base_center.is_finite() else Vector3.ZERO
	var safe_yaw: float = yaw_deg if is_finite(yaw_deg) else 0.0
	var safe_w: float = maxf(BOILER_DOOR_OPENING_W_M, wall_width) if is_finite(wall_width) else 4.0
	var safe_h: float = maxf(BOILER_DOOR_OPENING_H_M, wall_height) if is_finite(wall_height) else 3.8

	var wall_node: Node3D = build_partition_wall_with_opening(
		target_parent,
		"BoilerDoorWall_%s" % String(door_id),
		safe_center,
		safe_w,
		safe_h,
		DEFAULT_WALL_THICKNESS_M,
		safe_yaw,
		BOILER_DOOR_OPENING_W_M,
		BOILER_DOOR_OPENING_H_M,
		0.0,
		0.0,
		wall_mat,
		&"old_gold"
	)

	# Flush 0.105m brushed-steel & gold pocket jamb liners bridging 2.80m opening to BoilerKeyDoor's 2.60m frame
	# Split into front (+Z) and back (-Z) casings on the right (+X) side so the 0.18m door leaf slides into a true pocket slot!
	build_slab(
		wall_node,
		"DoorLeftSteelJamb",
		Vector3(-1.3475, 1.50, 0.0),
		Vector3(0.105, BOILER_DOOR_OPENING_H_M, DEFAULT_WALL_THICKNESS_M),
		&"brushed_steel",
		true
	)
	build_slab(
		wall_node,
		"DoorRightFrontCasing",
		Vector3(1.3475, 1.50, 0.145),
		Vector3(0.105, BOILER_DOOR_OPENING_H_M, 0.11),
		&"brushed_steel",
		true
	)
	build_slab(
		wall_node,
		"DoorRightBackCasing",
		Vector3(1.3475, 1.50, -0.145),
		Vector3(0.105, BOILER_DOOR_OPENING_H_M, 0.11),
		&"brushed_steel",
		true
	)
	build_slab(
		wall_node,
		"DoorHeaderFrontCasing",
		Vector3(0.0, 2.96, 0.17),
		Vector3(BOILER_DOOR_FRAME_W_M, 0.08, 0.06),
		&"old_gold",
		false
	)
	build_slab(
		wall_node,
		"DoorHeaderBackCasing",
		Vector3(0.0, 2.96, -0.17),
		Vector3(BOILER_DOOR_FRAME_W_M, 0.08, 0.06),
		&"old_gold",
		false
	)

	var clean_label: String = _sanitize_display_text(label_text)
	var raw_door: Node = _instantiate_scene_or_script(PATH_BOILER_KEY_DOOR_TSCN, PATH_BOILER_KEY_DOOR_GD)
	var door_node: Node3D = null
	if is_instance_valid(raw_door) and raw_door is Node3D:
		door_node = raw_door as Node3D
	else:
		door_node = _FallbackBoilerDoor.new()

	door_node.name = "BoilerKeyDoor_%s" % String(door_id)
	if door_node.has_method(&"configure_door"):
		door_node.call(&"configure_door", door_id, locked_default, &"", clean_label)
	else:
		door_node.set(&"door_id", door_id)
		door_node.set(&"door_label", clean_label)
		door_node.set(&"is_tunnel_hatch", false)
		door_node.set(&"is_locked", locked_default)

	door_node.position = safe_center
	door_node.rotation.y = deg_to_rad(safe_yaw)
	get_interactables_root().add_child(door_node)
	_enforce_shadowless_local_lights(door_node)
	_tracked_doors.append(door_node)
	return door_node


func mount_flush_airlock_elevator(
	parent: Node3D,
	wall_base_center: Vector3,
	wall_width: float,
	wall_height: float,
	yaw_deg: float,
	next_level_id: StringName,
	is_entry: bool = false,
	wall_mat: StringName = &"concrete"
) -> Node3D:
	var target_parent: Node3D = parent if (is_instance_valid(parent) and parent is Node3D) else get_geometry_root()
	var safe_center: Vector3 = wall_base_center if wall_base_center.is_finite() else Vector3.ZERO
	var safe_yaw: float = yaw_deg if is_finite(yaw_deg) else 0.0
	var safe_w: float = maxf(AIRLOCK_PORTAL_OPENING_W_M + 0.40, wall_width) if is_finite(wall_width) else 6.0
	var safe_h: float = maxf(AIRLOCK_PORTAL_OPENING_H_M + 0.45, wall_height) if is_finite(wall_height) else 4.2

	var wall_node: Node3D = build_partition_wall_with_opening(
		target_parent,
		"AirlockPortalWall_%s" % ("Entry" if is_entry else "Exit"),
		safe_center,
		safe_w,
		safe_h,
		DEFAULT_WALL_THICKNESS_M,
		safe_yaw,
		AIRLOCK_PORTAL_OPENING_W_M,
		AIRLOCK_PORTAL_OPENING_H_M,
		0.0,
		0.0,
		wall_mat,
		&"old_gold"
	)

	# Copper Faraday + Old Gold reveal frame bridging 2.24m x 2.75m split-wall opening cleanly to
	# LevelAirlockElevator's 1.90m x 2.70m clear doorway (0.17m side jambs, 0.05m top reveal, 0.00mm gap).
	build_slab(
		wall_node,
		"FaradayRevealLeft",
		Vector3(-(AIRLOCK_CLEAR_DOOR_W_M * 0.5 + 0.085), AIRLOCK_CLEAR_DOOR_H_M * 0.5, 0.0),
		Vector3(0.17, AIRLOCK_CLEAR_DOOR_H_M, DEFAULT_WALL_THICKNESS_M),
		&"copper_faraday",
		true
	)
	build_slab(
		wall_node,
		"FaradayRevealRight",
		Vector3(AIRLOCK_CLEAR_DOOR_W_M * 0.5 + 0.085, AIRLOCK_CLEAR_DOOR_H_M * 0.5, 0.0),
		Vector3(0.17, AIRLOCK_CLEAR_DOOR_H_M, DEFAULT_WALL_THICKNESS_M),
		&"copper_faraday",
		true
	)
	build_slab(
		wall_node,
		"FaradayRevealHeader",
		Vector3(0.0, AIRLOCK_CLEAR_DOOR_H_M + 0.025, 0.0),
		Vector3(AIRLOCK_PORTAL_OPENING_W_M, 0.05, DEFAULT_WALL_THICKNESS_M),
		&"copper_faraday",
		true
	)
	build_slab(
		wall_node,
		"PortalArchitraveTop",
		Vector3(0.0, AIRLOCK_PORTAL_OPENING_H_M + 0.06, DEFAULT_WALL_THICKNESS_M * 0.5 + 0.02),
		Vector3(AIRLOCK_PORTAL_OPENING_W_M + 0.24, 0.12, 0.04),
		&"old_gold",
		false
	)

	# Guaranteed solid 3.60m x 4.20m x 3.60m cab enclosure shell behind portal opening (wall local -Z)
	# so the player can NEVER fall into void under any physics step or scene state.
	var shell_t: float = 0.28
	build_slab(
		wall_node,
		"CabEnclosureFloor",
		Vector3(0.0, -0.185, -2.00),
		Vector3(AIRLOCK_CAB_WIDTH_M + shell_t * 2.0, 0.36, AIRLOCK_CAB_DEPTH_M + shell_t),
		&"dark_ceiling",
		true
	)
	build_slab(
		wall_node,
		"CabEnclosureCeiling",
		Vector3(0.0, AIRLOCK_CAB_HEIGHT_M + shell_t * 0.5 + 0.02, -2.00),
		Vector3(AIRLOCK_CAB_WIDTH_M + shell_t * 2.0, shell_t, AIRLOCK_CAB_DEPTH_M + shell_t),
		&"dark_ceiling",
		true
	)
	build_slab(
		wall_node,
		"CabEnclosureLeftWall",
		Vector3(-(AIRLOCK_CAB_WIDTH_M * 0.5 + shell_t * 0.5 + 0.02), AIRLOCK_CAB_HEIGHT_M * 0.5, -2.00),
		Vector3(shell_t, AIRLOCK_CAB_HEIGHT_M + 0.04, AIRLOCK_CAB_DEPTH_M),
		&"brushed_steel",
		true
	)
	build_slab(
		wall_node,
		"CabEnclosureRightWall",
		Vector3(AIRLOCK_CAB_WIDTH_M * 0.5 + shell_t * 0.5 + 0.02, AIRLOCK_CAB_HEIGHT_M * 0.5, -2.00),
		Vector3(shell_t, AIRLOCK_CAB_HEIGHT_M + 0.04, AIRLOCK_CAB_DEPTH_M),
		&"brushed_steel",
		true
	)
	build_slab(
		wall_node,
		"CabEnclosureBackWall",
		Vector3(0.0, AIRLOCK_CAB_HEIGHT_M * 0.5, -(0.20 + AIRLOCK_CAB_DEPTH_M + shell_t * 0.5)),
		Vector3(AIRLOCK_CAB_WIDTH_M + shell_t * 2.0 + 0.04, AIRLOCK_CAB_HEIGHT_M + 0.04, shell_t),
		&"brushed_steel",
		true
	)

	# Position LevelAirlockElevator flush behind the 0.40m wall:
	# Exit (is_entry == false): cab_yaw = yaw + 180 -> outer door at cab z=-1.70 sits at wall z=-0.20 facing +Z into chamber.
	# Entry (is_entry == true): cab_yaw = yaw       -> arrival door at cab z=+1.70 sits at wall z=-0.20 facing +Z into chamber.
	var wall_basis: Basis = Basis(Vector3.UP, deg_to_rad(safe_yaw))
	var cab_pos: Vector3 = safe_center + (wall_basis * Vector3(0.0, 0.0, -1.90))
	var cab_yaw_deg: float = safe_yaw if is_entry else (safe_yaw + 180.0)

	return spawn_airlock_elevator(next_level_id, cab_pos, cab_yaw_deg, is_entry)


func build_corridor(
	corridor_name: String,
	start_floor: Vector3,
	end_floor: Vector3,
	width: float = 4.0,
	height: float = 3.8,
	floor_mat: StringName = &"terrazzo",
	wall_mat: StringName = &"concrete"
) -> Node3D:
	var corr_root: Node3D = Node3D.new()
	corr_root.name = corridor_name if not corridor_name.is_empty() else "Corridor"
	get_geometry_root().add_child(corr_root)

	var p0: Vector3 = start_floor if start_floor.is_finite() else Vector3.ZERO
	var p1: Vector3 = end_floor if end_floor.is_finite() else Vector3(0.0, 0.0, -4.0)
	var delta: Vector3 = p1 - p0
	var chord_len: float = delta.length()
	if chord_len < 0.05:
		return corr_root

	var safe_w: float = maxf(1.2, width) if is_finite(width) else 4.0
	var safe_h: float = maxf(2.2, height) if is_finite(height) else 3.8
	var wt: float = 0.36
	var ft: float = 0.42
	var ct: float = 0.36

	var span_pivot: Node3D = Node3D.new()
	span_pivot.name = "CorridorSpan"
	span_pivot.position = 0.5 * (p0 + p1)
	span_pivot.basis = _build_aligned_span_basis(delta)
	corr_root.add_child(span_pivot)

	build_slab(
		span_pivot,
		"Floor",
		Vector3(0.0, -ft * 0.5, 0.0),
		Vector3(safe_w + wt * 2.0, ft, chord_len),
		floor_mat,
		true
	)
	build_slab(
		span_pivot,
		"Ceiling",
		Vector3(0.0, safe_h + ct * 0.5, 0.0),
		Vector3(safe_w + wt * 2.0, ct, chord_len),
		&"dark_ceiling",
		true
	)
	build_slab(
		span_pivot,
		"LeftWall",
		Vector3(-(safe_w * 0.5 + wt * 0.5), safe_h * 0.5, 0.0),
		Vector3(wt, safe_h, chord_len),
		wall_mat,
		true
	)
	build_slab(
		span_pivot,
		"RightWall",
		Vector3(safe_w * 0.5 + wt * 0.5, safe_h * 0.5, 0.0),
		Vector3(wt, safe_h, chord_len),
		wall_mat,
		true
	)

	# Subtle Purdue Old Gold baseboard trim strips along both corridor walls
	build_slab(
		span_pivot,
		"LeftBaseboard",
		Vector3(-(safe_w * 0.5 - 0.012), 0.06, 0.0),
		Vector3(0.024, 0.12, chord_len),
		&"old_gold",
		false
	)
	build_slab(
		span_pivot,
		"RightBaseboard",
		Vector3(safe_w * 0.5 - 0.012, 0.06, 0.0),
		Vector3(0.024, 0.12, chord_len),
		&"old_gold",
		false
	)

	if chord_len >= 5.0:
		var light_count: int = clampi(int(floor(chord_len / 10.0)) + 1, 1, 6)
		for i: int in range(light_count):
			var frac: float = (float(i) + 0.5) / float(light_count)
			var lpos: Vector3 = p0.lerp(p1, frac) + Vector3(0.0, safe_h - 0.28, 0.0)
			spawn_chamber_light(corr_root, lpos, Color(0.95, 0.93, 0.87), 1.15, 11.0)

	return corr_root


func build_staircase(
	stair_name: String,
	bottom_center: Vector3,
	top_center: Vector3,
	width: float = 2.8,
	step_count: int = 12,
	mat_preset: StringName = &"concrete",
	with_handrails: bool = true
) -> Node3D:
	var stair_root: Node3D = Node3D.new()
	stair_root.name = stair_name if not stair_name.is_empty() else "Staircase"
	get_geometry_root().add_child(stair_root)

	var p0: Vector3 = bottom_center if bottom_center.is_finite() else Vector3.ZERO
	var p1: Vector3 = top_center if top_center.is_finite() else Vector3(0.0, 2.0, -4.0)
	var safe_w: float = maxf(0.8, width) if is_finite(width) else 2.8
	var n_steps: int = clampi(step_count, 2, 96)

	var horiz_delta: Vector3 = Vector3(p1.x - p0.x, 0.0, p1.z - p0.z)
	var run_len: float = horiz_delta.length()
	var rise_h: float = p1.y - p0.y
	if run_len < 0.15 and absf(rise_h) < 0.05:
		return stair_root

	var fwd_h: Vector3 = (horiz_delta / run_len) if run_len > 0.001 else Vector3.FORWARD
	var yaw_rad: float = atan2(-fwd_h.x, -fwd_h.z)

	# Visual steps (with Old Gold safety nosings) in horizontal stair frame
	var steps_pivot: Node3D = Node3D.new()
	steps_pivot.name = "VisualSteps"
	steps_pivot.position = p0
	steps_pivot.rotation.y = yaw_rad
	stair_root.add_child(steps_pivot)

	var step_depth: float = maxf(0.12, run_len / float(n_steps))
	var step_rise: float = rise_h / float(n_steps)
	for i: int in range(n_steps):
		var z_mid: float = -(float(i) + 0.5) * step_depth
		var top_y: float = float(i + 1) * step_rise
		var block_h: float = maxf(0.08, absf(step_rise) + 0.16)
		var y_mid: float = top_y - block_h * 0.5
		build_slab(
			steps_pivot,
			"Step_%02d" % i,
			Vector3(0.0, y_mid, z_mid),
			Vector3(safe_w, block_h, step_depth + 0.02),
			mat_preset,
			false
		)
		build_slab(
			steps_pivot,
			"StepNosing_%02d" % i,
			Vector3(0.0, top_y - 0.012, z_mid + step_depth * 0.5 - 0.018),
			Vector3(safe_w - 0.04, 0.024, 0.036),
			&"old_gold",
			false
		)

	# Smooth angled Jolt StaticBody3D ramp collider flush with step nosing line
	var chord_delta: Vector3 = p1 - p0
	var chord_len: float = chord_delta.length()
	if chord_len > 0.05:
		var ramp_pivot: Node3D = Node3D.new()
		ramp_pivot.name = "SmoothRampPivot"
		ramp_pivot.position = 0.5 * (p0 + p1)
		ramp_pivot.basis = _build_aligned_span_basis(chord_delta)
		stair_root.add_child(ramp_pivot)

		var ramp_thick: float = 0.24
		var ramp_body: StaticBody3D = StaticBody3D.new()
		ramp_body.name = "StairRampBody"
		PhysicsLayersScript.configure_static(ramp_body)
		var ramp_col: CollisionShape3D = CollisionShape3D.new()
		var ramp_box: BoxShape3D = BoxShape3D.new()
		ramp_box.size = Vector3(safe_w, ramp_thick, chord_len)
		ramp_col.shape = ramp_box
		ramp_col.position = Vector3(0.0, -ramp_thick * 0.5, 0.0)
		ramp_body.add_child(ramp_col)
		ramp_pivot.add_child(ramp_body)

		if with_handrails:
			_build_angled_railing(ramp_pivot, "LeftHandrail", -(safe_w * 0.5 - 0.05), chord_len, 0.96)
			_build_angled_railing(ramp_pivot, "RightHandrail", safe_w * 0.5 - 0.05, chord_len, 0.96)

	return stair_root


func build_catwalk(
	catwalk_name: String,
	start_pos: Vector3,
	end_pos: Vector3,
	width: float = 2.4,
	with_left_rail: bool = true,
	with_right_rail: bool = true,
	mat_preset: StringName = &"brushed_steel"
) -> Node3D:
	var cat_root: Node3D = Node3D.new()
	cat_root.name = catwalk_name if not catwalk_name.is_empty() else "Catwalk"
	get_geometry_root().add_child(cat_root)

	var p0: Vector3 = start_pos if start_pos.is_finite() else Vector3.ZERO
	var p1: Vector3 = end_pos if end_pos.is_finite() else Vector3(0.0, 0.0, -4.0)
	var delta: Vector3 = p1 - p0
	var chord_len: float = delta.length()
	if chord_len < 0.05:
		return cat_root

	var safe_w: float = maxf(0.8, width) if is_finite(width) else 2.4
	var deck_thick: float = 0.18

	var span_pivot: Node3D = Node3D.new()
	span_pivot.name = "CatwalkSpan"
	span_pivot.position = 0.5 * (p0 + p1)
	span_pivot.basis = _build_aligned_span_basis(delta)
	cat_root.add_child(span_pivot)

	# Walkable deck whose top surface sits EXACTLY along start_pos .. end_pos
	build_slab(
		span_pivot,
		"CatwalkDeck",
		Vector3(0.0, -deck_thick * 0.5, 0.0),
		Vector3(safe_w, deck_thick, chord_len),
		mat_preset,
		true
	)

	# Side hazard toe-kicks
	build_slab(
		span_pivot,
		"LeftToeKick",
		Vector3(-(safe_w * 0.5 - 0.02), 0.05, 0.0),
		Vector3(0.04, 0.10, chord_len),
		&"hazard_stripe",
		false
	)
	build_slab(
		span_pivot,
		"RightToeKick",
		Vector3(safe_w * 0.5 - 0.02, 0.05, 0.0),
		Vector3(0.04, 0.10, chord_len),
		&"hazard_stripe",
		false
	)

	if with_left_rail:
		_build_angled_railing(span_pivot, "LeftRail", -(safe_w * 0.5 - 0.04), chord_len, 1.02)
	if with_right_rail:
		_build_angled_railing(span_pivot, "RightRail", safe_w * 0.5 - 0.04, chord_len, 1.02)

	return cat_root


func _build_angled_railing(
	span_pivot: Node3D,
	rail_name: String,
	local_x: float,
	chord_len: float,
	rail_height: float
) -> void:
	var rail_group: Node3D = Node3D.new()
	rail_group.name = rail_name
	span_pivot.add_child(rail_group)

	# Guardrail Jolt collider (prevents accidental walk-off while allowing clear sightlines & jump-over)
	var guard_body: StaticBody3D = StaticBody3D.new()
	guard_body.name = "RailColliderBody"
	PhysicsLayersScript.configure_static(guard_body)
	var guard_col: CollisionShape3D = CollisionShape3D.new()
	var guard_box: BoxShape3D = BoxShape3D.new()
	guard_box.size = Vector3(0.08, rail_height, chord_len)
	guard_col.shape = guard_box
	guard_col.position = Vector3(local_x, rail_height * 0.5, 0.0)
	guard_body.add_child(guard_col)
	rail_group.add_child(guard_body)

	# Visual top rail (Old Gold) + mid rail (Brushed Steel) + stanchion posts
	build_slab(
		rail_group,
		"TopHandrail",
		Vector3(local_x, rail_height - 0.025, 0.0),
		Vector3(0.06, 0.05, chord_len),
		&"old_gold",
		false
	)
	build_slab(
		rail_group,
		"MidRail",
		Vector3(local_x, rail_height * 0.52, 0.0),
		Vector3(0.04, 0.035, chord_len),
		&"brushed_steel",
		false
	)
	var post_count: int = clampi(int(floor(chord_len / 2.2)) + 2, 2, 24)
	for p_idx: int in range(post_count):
		var t: float = float(p_idx) / float(maxi(1, post_count - 1))
		var z_off: float = lerpf(-chord_len * 0.5 + 0.04, chord_len * 0.5 - 0.04, t)
		build_slab(
			rail_group,
			"Post_%02d" % p_idx,
			Vector3(local_x, rail_height * 0.5, z_off),
			Vector3(0.05, rail_height, 0.05),
			&"brushed_steel",
			false
		)


func build_observation_booth(
	booth_name: String,
	booth_floor_center: Vector3,
	size: Vector3,
	yaw_deg: float,
	spawn_witt: bool = true,
	witt_id: StringName = &"witt_stage_observer"
) -> Node3D:
	var booth_root: Node3D = Node3D.new()
	booth_root.name = booth_name if not booth_name.is_empty() else "ObservationBooth"
	booth_root.position = booth_floor_center if booth_floor_center.is_finite() else Vector3.ZERO
	booth_root.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_geometry_root().add_child(booth_root)

	var bx: float = maxf(3.0, size.x) if is_finite(size.x) else 5.2
	var by: float = maxf(2.6, size.y) if is_finite(size.y) else 3.2
	var bz: float = maxf(2.4, size.z) if is_finite(size.z) else 3.4
	var wt: float = 0.28

	# Sealed booth shell (local +Z faces out through the safety-glass observation window)
	build_slab(
		booth_root,
		"BoothFloor",
		Vector3(0.0, -0.16, 0.0),
		Vector3(bx + wt * 2.0, 0.32, bz + wt * 2.0),
		&"acoustic_oak",
		true
	)
	build_slab(
		booth_root,
		"BoothCeiling",
		Vector3(0.0, by + 0.14, 0.0),
		Vector3(bx + wt * 2.0, 0.28, bz + wt * 2.0),
		&"dark_ceiling",
		true
	)
	build_slab(
		booth_root,
		"BoothBackWall",
		Vector3(0.0, by * 0.5, -(bz * 0.5 + wt * 0.5)),
		Vector3(bx + wt * 2.0, by, wt),
		&"acoustic_oak",
		true
	)
	build_slab(
		booth_root,
		"BoothLeftWall",
		Vector3(-(bx * 0.5 + wt * 0.5), by * 0.5, 0.0),
		Vector3(wt, by, bz),
		&"concrete",
		true
	)
	build_slab(
		booth_root,
		"BoothRightWall",
		Vector3(bx * 0.5 + wt * 0.5, by * 0.5, 0.0),
		Vector3(wt, by, bz),
		&"concrete",
		true
	)

	# Front (+Z) observation window wall: knee wall + header + mullions + safety_glass StaticBody3D
	var front_z: float = bz * 0.5 + wt * 0.5
	var knee_h: float = 0.86
	var header_h: float = 0.34
	var glass_h: float = maxf(0.9, by - knee_h - header_h)
	var mullion_w: float = 0.24
	var glass_w: float = maxf(1.2, bx - mullion_w * 2.0)

	build_slab(
		booth_root,
		"WindowKneeWall",
		Vector3(0.0, knee_h * 0.5, front_z),
		Vector3(bx + wt * 2.0, knee_h, wt),
		&"concrete",
		true
	)
	build_slab(
		booth_root,
		"WindowHeader",
		Vector3(0.0, by - header_h * 0.5, front_z),
		Vector3(bx + wt * 2.0, header_h, wt),
		&"concrete",
		true
	)
	build_slab(
		booth_root,
		"WindowMullionLeft",
		Vector3(-(bx * 0.5 - mullion_w * 0.5), knee_h + glass_h * 0.5, front_z),
		Vector3(mullion_w, glass_h, wt),
		&"brushed_steel",
		true
	)
	build_slab(
		booth_root,
		"WindowMullionRight",
		Vector3(bx * 0.5 - mullion_w * 0.5, knee_h + glass_h * 0.5, front_z),
		Vector3(mullion_w, glass_h, wt),
		&"brushed_steel",
		true
	)
	build_slab(
		booth_root,
		"WindowSillTrim",
		Vector3(0.0, knee_h + 0.02, front_z),
		Vector3(glass_w + 0.08, 0.04, wt + 0.06),
		&"old_gold",
		false
	)
	build_slab(
		booth_root,
		"ObservationSafetyGlass",
		Vector3(0.0, knee_h + glass_h * 0.5, front_z),
		Vector3(glass_w, glass_h, 0.06),
		&"safety_glass",
		true
	)

	# Interior Purdue ECE Telemetry Console Props
	var desk_z: float = bz * 0.5 - 0.42
	build_slab(
		booth_root,
		"ConsoleDesk",
		Vector3(0.0, 0.40, desk_z),
		Vector3(minf(bx - 0.6, 2.8), 0.80, 0.68),
		&"brushed_steel",
		true
	)
	build_slab(
		booth_root,
		"ConsoleMonitorLeft",
		Vector3(-0.55, 1.02, desk_z + 0.06),
		Vector3(0.62, 0.38, 0.06),
		&"old_gold",
		false
	)
	build_slab(
		booth_root,
		"ConsoleMonitorRight",
		Vector3(0.55, 1.02, desk_z + 0.06),
		Vector3(0.62, 0.38, 0.06),
		&"copper_faraday",
		false
	)

	# Warm 2900K shadowless booth lamp so silhouette reads crisply through glass
	var booth_light: OmniLight3D = OmniLight3D.new()
	booth_light.name = "BoothWarmLamp"
	booth_light.position = Vector3(0.0, by - 0.36, 0.0)
	booth_light.light_color = Color(1.0, 0.86, 0.64, 1.0)
	booth_light.light_energy = 1.45
	booth_light.omni_range = maxf(7.5, maxf(bx, bz) * 1.8)
	booth_light.omni_attenuation = 1.35
	booth_light.shadow_enabled = false
	booth_root.add_child(booth_light)

	# Optional 3D Professor Witt NPC facing out the observation glass (Witt forward is -Z -> rotate Y by PI)
	if spawn_witt:
		var raw_witt: Node = _instantiate_scene_or_script(PATH_PROFESSOR_WITT_TSCN, PATH_PROFESSOR_WITT_GD)
		if is_instance_valid(raw_witt) and raw_witt is Node3D:
			var witt_node: Node3D = raw_witt as Node3D
			witt_node.name = "ObserverWitt_%s" % String(witt_id)
			if "npc_id" in witt_node:
				witt_node.set(&"npc_id", witt_id)
			witt_node.position = Vector3(0.0, 0.0, maxf(-bz * 0.35, desk_z - 0.68))
			witt_node.rotation.y = PI
			booth_root.add_child(witt_node)
			_enforce_shadowless_local_lights(witt_node)
		else:
			build_slab(
				booth_root,
				"ObserverWittSilhouette",
				Vector3(0.0, 0.88, maxf(-bz * 0.35, desk_z - 0.68)),
				Vector3(0.52, 1.76, 0.32),
				&"old_gold",
				false
			)

	return booth_root


func spawn_chamber_light(
	parent: Node3D,
	pos: Vector3,
	color: Color = Color(0.96, 0.94, 0.88),
	energy: float = 1.6,
	omni_range: float = 16.0
) -> OmniLight3D:
	var target_parent: Node3D = parent if (is_instance_valid(parent) and parent is Node3D) else get_lights_root()
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "ChamberLight_%02d" % _next_entity_seq()
	light.position = pos if pos.is_finite() else Vector3(0.0, 3.0, 0.0)
	light.light_color = color
	light.light_energy = maxf(0.0, energy) if is_finite(energy) else 1.6
	light.omni_range = maxf(0.5, omni_range) if is_finite(omni_range) else 16.0
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 65.0
	light.distance_fade_length = 30.0
	target_parent.add_child(light)
	return light


# ==============================================================================
# Centralized Systemic Puzzle Spawners (All 9 Archetypes + Target Power Driver)
# ==============================================================================

func spawn_faraday_cube(variant: StringName, pos: Vector3) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_FARADAY_CUBE_TSCN, PATH_FARADAY_CUBE_GD)
	var cube: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackFaradayCube.new()
	var seq: int = _next_entity_seq()
	var cid: StringName = StringName("%s_CUBE_%02d" % [String(level_id), seq])
	cube.name = String(cid)
	if "cube_id" in cube:
		cube.set(&"cube_id", cid)
	if "cube_variant" in cube:
		cube.set(&"cube_variant", variant)
	cube.position = pos if pos.is_finite() else Vector3.ZERO
	get_puzzles_root().add_child(cube)
	_enforce_shadowless_local_lights(cube)
	_tracked_cubes.append(cube)
	return cube


func spawn_cube_dispenser(variant: StringName, pos: Vector3) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_CUBE_DISPENSER_TSCN, PATH_CUBE_DISPENSER_GD)
	var disp: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackCubeDispenser.new()
	var seq: int = _next_entity_seq()
	var did: StringName = StringName("%s_DISPENSER_%02d" % [String(level_id), seq])
	disp.name = String(did)
	if "dispenser_id" in disp:
		disp.set(&"dispenser_id", did)
	if "cube_variant" in disp:
		disp.set(&"cube_variant", variant)
	if "auto_dispense_on_ready" in disp:
		disp.set(&"auto_dispense_on_ready", true)
	disp.position = pos if pos.is_finite() else Vector3(0.0, 3.5, 0.0)
	get_puzzles_root().add_child(disp)
	_enforce_shadowless_local_lights(disp)
	_tracked_dispensers.append(disp)
	return disp


func spawn_pedestal_pad(pad_mode: StringName, requires_charged: bool, pos: Vector3) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_PEDESTAL_PAD_TSCN, PATH_PEDESTAL_PAD_GD)
	var pad: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackPedestalPad.new()
	var seq: int = _next_entity_seq()
	var pid: StringName = StringName("%s_PAD_%02d" % [String(level_id), seq])
	pad.name = String(pid)
	var resolved_mode: StringName = pad_mode
	var auto_energize: bool = false
	if pad_mode == &"charger_socket":
		resolved_mode = &"capacitor_socket"
		auto_energize = true
	if "pad_id" in pad:
		pad.set(&"pad_id", pid)
	if "pad_mode" in pad:
		pad.set(&"pad_mode", resolved_mode)
	if "requires_charged_cube" in pad:
		pad.set(&"requires_charged_cube", requires_charged)
	if auto_energize and ("energizes_resting_cube" in pad):
		pad.set(&"energizes_resting_cube", true)
	pad.position = pos if pos.is_finite() else Vector3.ZERO
	get_puzzles_root().add_child(pad)
	_enforce_shadowless_local_lights(pad)
	_tracked_pads.append(pad)
	return pad


func spawn_conduit_line(
	waypoints: PackedVector3Array,
	inputs: Array,
	targets: Array,
	logic_gate: StringName = &"AND"
) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_CONDUIT_LINE_TSCN, PATH_CONDUIT_LINE_GD)
	var conduit: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackConduitLine.new()
	var seq: int = _next_entity_seq()
	var cid: StringName = StringName("%s_CONDUIT_%02d" % [String(level_id), seq])
	conduit.name = String(cid)
	if "conduit_id" in conduit:
		conduit.set(&"conduit_id", cid)
	if "logic_gate" in conduit:
		conduit.set(&"logic_gate", logic_gate)
	if conduit.has_method(&"set_waypoints"):
		conduit.call(&"set_waypoints", waypoints)
	elif "waypoints" in conduit:
		conduit.set(&"waypoints", waypoints)

	get_puzzles_root().add_child(conduit)

	for inp_var: Variant in inputs:
		if is_instance_valid(inp_var) and inp_var is Node:
			if conduit.has_method(&"add_input_node"):
				conduit.call(&"add_input_node", inp_var as Node)

	var valid_targets: Array[Node] = []
	for tgt_var: Variant in targets:
		if is_instance_valid(tgt_var) and tgt_var is Node:
			var tgt_node: Node = tgt_var as Node
			valid_targets.append(tgt_node)
			if conduit.has_method(&"add_target_node"):
				conduit.call(&"add_target_node", tgt_node)

	_conduit_target_bindings[conduit.get_instance_id()] = valid_targets

	if conduit.has_signal(&"conduit_power_changed"):
		var bridge_cb: Callable = Callable(self, &"_on_stage_conduit_power_changed").bind(conduit)
		_track_and_connect_signal(conduit, &"conduit_power_changed", bridge_cb)

	if conduit.has_method(&"evaluate_logic"):
		conduit.call(&"evaluate_logic")
	var initial_pow: bool = bool(conduit.call(&"is_powered")) if conduit.has_method(&"is_powered") else false
	_drive_bound_conduit_targets(conduit, initial_pow)

	_enforce_shadowless_local_lights(conduit)
	_tracked_conduit_lines.append(conduit)
	return conduit


func spawn_signboard(
	label_text: String,
	conduit: Node,
	pos: Vector3,
	yaw_deg: float = 0.0
) -> Node3D:
	var clean_label: String = _sanitize_display_text(label_text)
	var raw: Node = _instantiate_scene_or_script(PATH_SIGNBOARD_TSCN, PATH_SIGNBOARD_GD)
	var board: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackSignboard.new()
	board.name = "%s_SIGNBOARD_%02d" % [String(level_id), _next_entity_seq()]
	if "chamber_number" in board:
		board.set(&"chamber_number", maxi(1, level_index))
	if "chamber_title" in board:
		board.set(&"chamber_title", clean_label)
	board.position = pos if pos.is_finite() else Vector3.ZERO
	board.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_puzzles_root().add_child(board)

	if is_instance_valid(conduit) and conduit is Node and board.has_method(&"bind_conduit_line"):
		board.call(&"bind_conduit_line", conduit)

	_enforce_shadowless_local_lights(board)
	return board


func spawn_laser_node(
	node_role: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0,
	is_splitter: bool = false,
	oscillate_speed: float = 0.0
) -> Node3D:
	var mapped_role: StringName = &"emitter"
	var role_low: String = String(node_role).strip_edges().to_lower()
	if role_low == "relay" or role_low == "mirror" or role_low == "prism":
		mapped_role = &"prism"
	elif role_low == "catcher" or role_low == "receiver":
		mapped_role = &"receiver"
	else:
		mapped_role = &"emitter"

	var raw: Node = _instantiate_scene_or_script(PATH_LASER_RELAY_TSCN, PATH_LASER_RELAY_GD)
	var lnode: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackLaserNode.new()
	var seq: int = _next_entity_seq()
	var lid: StringName = StringName("%s_LASER_%02d" % [String(level_id), seq])
	lnode.name = String(lid)
	if "node_id" in lnode:
		lnode.set(&"node_id", lid)
	if "node_role" in lnode:
		lnode.set(&"node_role", mapped_role)
	if "is_beam_splitter" in lnode:
		lnode.set(&"is_beam_splitter", is_splitter)
	if "oscillate_speed_deg" in lnode:
		lnode.set(&"oscillate_speed_deg", oscillate_speed if is_finite(oscillate_speed) else 0.0)
	lnode.position = pos if pos.is_finite() else Vector3.ZERO
	lnode.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_puzzles_root().add_child(lnode)
	_enforce_shadowless_local_lights(lnode)
	_tracked_laser_nodes.append(lnode)
	return lnode


func spawn_phase_gate(
	field_type: StringName,
	size_vec: Vector3,
	pos: Vector3,
	yaw_deg: float = 0.0,
	allow_hack: bool = true
) -> Node3D:
	var safe_sv: Vector3 = size_vec if size_vec.is_finite() else Vector3(3.6, 3.2, 0.2)
	var horiz_bridge: bool = (safe_sv.y < 0.65 and maxf(safe_sv.x, safe_sv.z) >= 1.2)
	var gate_sz: Vector2 = Vector2(3.6, 3.2)
	if horiz_bridge:
		gate_sz = Vector2(maxf(0.8, safe_sv.x), maxf(1.2, safe_sv.z))
	else:
		var span_w: float = maxf(safe_sv.x, safe_sv.z) if minf(safe_sv.x, safe_sv.z) < 0.6 else safe_sv.x
		gate_sz = Vector2(maxf(0.8, span_w), maxf(1.2, safe_sv.y))

	var resolved_ft: StringName = field_type
	var ft_low: String = String(field_type).strip_edges().to_lower()
	if ft_low == "fizzler" or ft_low == "emancipation":
		resolved_ft = &"emancipation"
	elif ft_low == "hardlight" or ft_low == "hard_light" or ft_low == "crimson_hardlight":
		resolved_ft = &"crimson_hardlight"
	elif ft_low == "dronescreen" or ft_low == "drone_screen" or ft_low == "amber_dronescreen":
		resolved_ft = &"amber_dronescreen"

	var raw: Node = _instantiate_scene_or_script(PATH_PHASE_GATE_TSCN, PATH_PHASE_GATE_GD)
	var gate: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackPhaseGate.new()
	var seq: int = _next_entity_seq()
	var gid: StringName = StringName("%s_GATE_%02d" % [String(level_id), seq])
	gate.name = String(gid)
	if "gate_id" in gate:
		gate.set(&"gate_id", gid)
	if "field_type" in gate:
		gate.set(&"field_type", resolved_ft)
	if "gate_size" in gate:
		gate.set(&"gate_size", gate_sz)
	if "is_horizontal_bridge" in gate:
		gate.set(&"is_horizontal_bridge", horiz_bridge)
	if "allow_quickhack_disrupt" in gate:
		gate.set(&"allow_quickhack_disrupt", allow_hack)
	gate.position = pos if pos.is_finite() else Vector3.ZERO
	gate.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_puzzles_root().add_child(gate)
	_enforce_shadowless_local_lights(gate)
	_tracked_phase_gates.append(gate)
	return gate


func spawn_conduit_node(
	conduit_type: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0,
	active_duration: float = 0.0
) -> Node3D:
	var resolved_type: StringName = conduit_type
	var resolved_submode: StringName = &"fan_blades"
	if conduit_type == &"steam_jet":
		resolved_type = &"cryo_turbine"
		resolved_submode = &"steam_jet"

	var raw: Node = _instantiate_scene_or_script(PATH_CONDUIT_NODE_TSCN, PATH_CONDUIT_NODE_GD)
	var cnode: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackConduitNode.new()
	var seq: int = _next_entity_seq()
	var nid: StringName = StringName("%s_CNODE_%02d" % [String(level_id), seq])
	cnode.name = String(nid)
	if "node_id" in cnode:
		cnode.set(&"node_id", nid)
	if "conduit_type" in cnode:
		cnode.set(&"conduit_type", resolved_type)
	if "turbine_submode" in cnode:
		cnode.set(&"turbine_submode", resolved_submode)

	var safe_dur: float = active_duration if is_finite(active_duration) else 0.0
	if safe_dur <= 0.0:
		if "latch_permanent" in cnode:
			cnode.set(&"latch_permanent", true)
	else:
		if "latch_permanent" in cnode:
			cnode.set(&"latch_permanent", false)
		if "active_duration_sec" in cnode:
			cnode.set(&"active_duration_sec", safe_dur)
		if "freeze_duration_sec" in cnode:
			cnode.set(&"freeze_duration_sec", safe_dur)

	cnode.position = pos if pos.is_finite() else Vector3.ZERO
	cnode.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_puzzles_root().add_child(cnode)
	_enforce_shadowless_local_lights(cnode)
	_tracked_conduit_nodes.append(cnode)
	return cnode


func spawn_airlock_elevator(
	next_level_id: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0,
	is_entry: bool = false
) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_AIRLOCK_ELEVATOR_TSCN, PATH_AIRLOCK_ELEVATOR_GD)
	var airlock: Node3D = (raw as Node3D) if (is_instance_valid(raw) and raw is Node3D) else _FallbackAirlockElevator.new()
	var role_tag: String = "ENTRY" if is_entry else "EXIT"
	var aid: StringName = StringName("%s_AIRLOCK_%s" % [String(level_id), role_tag])
	airlock.name = String(aid)
	if "airlock_id" in airlock:
		airlock.set(&"airlock_id", aid)
	if "next_level_id" in airlock:
		airlock.set(&"next_level_id", next_level_id)
	if "is_arrival_airlock" in airlock:
		airlock.set(&"is_arrival_airlock", is_entry)
	if "starts_unlocked" in airlock:
		airlock.set(&"starts_unlocked", is_entry)
	airlock.position = pos if pos.is_finite() else Vector3.ZERO
	airlock.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_puzzles_root().add_child(airlock)
	_enforce_shadowless_local_lights(airlock)

	if is_entry:
		entry_airlock = airlock
	else:
		exit_airlock = airlock
		if airlock.has_signal(&"airlock_completed"):
			var cb: Callable = Callable(self, &"_on_exit_airlock_completed")
			_track_and_connect_signal(airlock, &"airlock_completed", cb)

	return airlock


func set_puzzle_target_powered(target: Node, powered: bool) -> void:
	if not (is_instance_valid(target) and target is Node):
		return

	# BoilerKeyDoor handling (unlock + slide open vs lock + close)
	var is_boiler_door: bool = (
		target.is_in_group(&"boilerkey_doors")
		or (("door_id" in target) and target.has_method(&"unlock"))
	)
	if is_boiler_door:
		if powered:
			if target.has_method(&"unlock_door"):
				target.call(&"unlock_door")
			elif target.has_method(&"unlock"):
				target.call(&"unlock", &"puzzle_circuit")
			if target.has_method(&"set_open"):
				target.call(&"set_open", true)
		else:
			if target.has_method(&"lock_door"):
				target.call(&"lock_door")
			elif target.has_method(&"lock"):
				target.call(&"lock")
		return

	# PhaseFieldGate, LevelAirlockElevator, LaserRelayPuzzle, PuzzleSignboard3D, Dispenser
	if target.has_method(&"set_powered"):
		target.call(&"set_powered", powered)
		return

	# Generic lock/unlock or active fallback
	if powered and target.has_method(&"unlock"):
		target.call(&"unlock")
	elif (not powered) and target.has_method(&"lock"):
		target.call(&"lock")
	elif target.has_method(&"set_active"):
		target.call(&"set_active", powered)


func _on_stage_conduit_power_changed(
	_conduit_id: StringName,
	is_powered: bool,
	bound_conduit: Node
) -> void:
	if is_instance_valid(bound_conduit) and bound_conduit is Node:
		_drive_bound_conduit_targets(bound_conduit, is_powered)


func _drive_bound_conduit_targets(conduit: Node, is_powered: bool) -> void:
	if not (is_instance_valid(conduit) and conduit is Node):
		return
	var cid_int: int = conduit.get_instance_id()
	if not _conduit_target_bindings.has(cid_int):
		return
	var targets_var: Variant = _conduit_target_bindings[cid_int]
	if not (targets_var is Array):
		return
	var target_arr: Array = targets_var as Array
	for tgt_var: Variant in target_arr:
		if is_instance_valid(tgt_var) and tgt_var is Node:
			set_puzzle_target_powered(tgt_var as Node, is_powered)


func _on_exit_airlock_completed(target_next_id: StringName, _cab_xform: Variant = null) -> void:
	stage_completed.emit(target_next_id)


# ==============================================================================
# Combat, Interactables, Vehicles, Checkpoints & Narrative Helpers
# ==============================================================================

func spawn_workbench(
	pos: Vector3,
	yaw_deg: float = 0.0,
	grant_weapon_id: StringName = &""
) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_CIRCUIT_WORKBENCH_TSCN, PATH_CIRCUIT_WORKBENCH_GD)
	var bench: Node3D = null
	if is_instance_valid(raw) and raw is Node3D:
		bench = raw as Node3D
	else:
		bench = build_slab(
			get_interactables_root(),
			"FallbackWorkbench",
			pos + Vector3(0.0, 0.45, 0.0),
			Vector3(1.8, 0.9, 0.85),
			&"brushed_steel",
			true
		)

	var safe_pos: Vector3 = pos if pos.is_finite() else Vector3.ZERO
	bench.name = "%s_Workbench_%02d" % [String(level_id), _next_entity_seq()]
	bench.position = safe_pos
	bench.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	if bench.get_parent() == null:
		get_interactables_root().add_child(bench)
	_enforce_shadowless_local_lights(bench)

	if grant_weapon_id != &"":
		# Mount Old Gold holo-cradle display bar on the bench surface
		build_slab(
			bench,
			"WeaponGrantCradle",
			Vector3(0.0, 0.96, 0.0),
			Vector3(0.76, 0.08, 0.24),
			&"old_gold",
			false
		)
		var grant_key: int = bench.get_instance_id()
		_workbench_granted_flags[grant_key] = false

		var grant_area: Area3D = Area3D.new()
		grant_area.name = "WeaponGrantArea"
		grant_area.collision_layer = 0
		grant_area.collision_mask = PhysicsLayersScript.PLAYER_BODY
		grant_area.monitoring = true
		grant_area.monitorable = false
		var gcs: CollisionShape3D = CollisionShape3D.new()
		var gsp: SphereShape3D = SphereShape3D.new()
		gsp.radius = 2.65
		gcs.shape = gsp
		gcs.position = Vector3(0.0, 1.0, 0.0)
		grant_area.add_child(gcs)
		bench.add_child(grant_area)

		var grant_cb: Callable = Callable(self, &"_on_workbench_grant_body_entered").bind(grant_weapon_id, grant_key)
		_track_and_connect_signal(grant_area, &"body_entered", grant_cb)

	return bench


func _on_workbench_grant_body_entered(
	body: Node3D,
	weapon_id: StringName,
	grant_key: int
) -> void:
	if not _is_player_or_player_vehicle(body):
		return
	if _workbench_granted_flags.get(grant_key, false) == true:
		return
	_workbench_granted_flags[grant_key] = true

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", weapon_id)
		if gs.has_method(&"set_active_weapon"):
			gs.call(&"set_active_weapon", weapon_id)


func spawn_hackable_terminal(
	terminal_type: StringName,
	terminal_id: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0,
	custom_label: String = ""
) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_HACKABLE_TERMINAL_TSCN, PATH_HACKABLE_TERMINAL_GD)
	var term: Node3D = null
	if is_instance_valid(raw) and raw is Node3D:
		term = raw as Node3D
	else:
		term = build_slab(
			get_interactables_root(),
			"FallbackTerminal",
			pos + Vector3(0.0, 0.7, 0.0),
			Vector3(0.75, 1.4, 0.55),
			&"brushed_steel",
			true
		)

	term.name = "Terminal_%s" % String(terminal_id)
	if "terminal_id" in term:
		term.set(&"terminal_id", terminal_id)
	if "terminal_type" in term:
		term.set(&"terminal_type", terminal_type)
	if not custom_label.is_empty():
		var clean_lbl: String = _sanitize_display_text(custom_label)
		if "display_name" in term:
			term.set(&"display_name", clean_lbl)
		if "custom_prompt" in term:
			term.set(&"custom_prompt", clean_lbl)

	term.position = pos if pos.is_finite() else Vector3.ZERO
	term.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	if term.get_parent() == null:
		get_interactables_root().add_child(term)
	_enforce_shadowless_local_lights(term)
	return term


func spawn_destructible_prop(
	prop_type: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0
) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_DESTRUCTIBLE_PROP_TSCN, PATH_DESTRUCTIBLE_PROP_GD)
	var prop: Node3D = null
	if is_instance_valid(raw) and raw is Node3D:
		prop = raw as Node3D
	else:
		var rb: RigidBody3D = RigidBody3D.new()
		PhysicsLayersScript.configure_prop(rb)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = Vector3(1.2, 1.0, 0.6)
		cs.shape = bx
		cs.position = Vector3(0.0, 0.5, 0.0)
		rb.add_child(cs)
		prop = rb

	prop.name = "%s_Prop_%s_%02d" % [String(level_id), String(prop_type), _next_entity_seq()]
	if "prop_type" in prop:
		prop.set(&"prop_type", prop_type)
	prop.position = pos if pos.is_finite() else Vector3.ZERO
	prop.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	get_interactables_root().add_child(prop)
	_enforce_shadowless_local_lights(prop)
	return prop


func spawn_audio_log(
	log_id: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0
) -> Node3D:
	var raw: Node = _instantiate_scene_or_script(PATH_AUDIO_LOG_TSCN, PATH_AUDIO_LOG_GD)
	var log_node: Node3D = null
	if is_instance_valid(raw) and raw is Node3D:
		log_node = raw as Node3D
	else:
		log_node = build_slab(
			get_interactables_root(),
			"FallbackAudioLog",
			pos + Vector3(0.0, 0.4, 0.0),
			Vector3(0.36, 0.08, 0.26),
			&"old_gold",
			false
		)

	log_node.name = "AudioLog_%s" % String(log_id)
	if "log_id" in log_node:
		log_node.set(&"log_id", log_id)
	log_node.position = pos if pos.is_finite() else Vector3.ZERO
	log_node.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	if log_node.get_parent() == null:
		get_interactables_root().add_child(log_node)
	_enforce_shadowless_local_lights(log_node)
	return log_node


func spawn_story_ally(
	ally_id: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0
) -> Node3D:
	var id_str: String = String(ally_id).strip_edges().to_lower()
	if id_str == "professor_witt" or id_str.begins_with("witt"):
		var raw_witt: Node = _instantiate_scene_or_script(PATH_PROFESSOR_WITT_TSCN, PATH_PROFESSOR_WITT_GD)
		if is_instance_valid(raw_witt) and raw_witt is Node3D:
			var witt_ally: Node3D = raw_witt as Node3D
			witt_ally.name = "StoryWitt_%s" % String(ally_id)
			if "npc_id" in witt_ally:
				witt_ally.set(&"npc_id", ally_id)
			witt_ally.position = pos if pos.is_finite() else Vector3.ZERO
			witt_ally.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
			get_interactables_root().add_child(witt_ally)
			_enforce_shadowless_local_lights(witt_ally)
			return witt_ally

	var raw: Node = _instantiate_scene_or_script(PATH_STORY_ALLY_TSCN, PATH_STORY_ALLY_GD)
	var ally: Node3D = null
	if is_instance_valid(raw) and raw is Node3D:
		ally = raw as Node3D
	else:
		ally = build_slab(
			get_interactables_root(),
			"FallbackStoryAlly",
			pos + Vector3(0.0, 0.88, 0.0),
			Vector3(0.54, 1.76, 0.34),
			&"copper_faraday",
			true
		)

	ally.name = "StoryAlly_%s" % String(ally_id)
	var ally_spec: Dictionary = _build_story_ally_spec(ally_id)
	if ally.has_method(&"configure_ally"):
		ally.call(&"configure_ally", ally_spec)
	elif "ally_id" in ally:
		ally.set(&"ally_id", ally_id)

	ally.position = pos if pos.is_finite() else Vector3.ZERO
	ally.rotation.y = deg_to_rad(yaw_deg if is_finite(yaw_deg) else 0.0)
	if ally.get_parent() == null:
		get_interactables_root().add_child(ally)
	_enforce_shadowless_local_lights(ally)
	return ally


func _build_story_ally_spec(ally_id: StringName) -> Dictionary:
	var underground: bool = not is_outdoor_stage
	match ally_id:
		&"torque_kowski":
			return {
				"ally_id": &"torque_kowski",
				"asset_id": &"npc_torque_kowski",
				"display_name": "Marcus \"Torque\" Kowski",
				"map_tag": "T",
				"is_major_ally": true,
				"is_underground": underground,
			}
		&"sable_dj":
			return {
				"ally_id": &"sable_dj",
				"asset_id": &"npc_sable_dj",
				"display_name": "Sable · 99.9 FM",
				"map_tag": "S",
				"is_major_ally": true,
				"is_underground": underground,
			}
		&"bhee_ta":
			return {
				"ally_id": &"bhee_ta",
				"asset_id": &"npc_bhee_ta",
				"display_name": "BHEE Lab TA",
				"map_tag": "A",
				"is_major_ally": false,
				"is_underground": underground,
			}
		&"walc_scout":
			return {
				"ally_id": &"walc_scout",
				"asset_id": &"npc_walc_scout",
				"display_name": "WALC Study Scout",
				"map_tag": "W",
				"is_major_ally": false,
				"is_underground": underground,
			}
		_:
			return {
				"ally_id": &"elena_vance",
				"asset_id": &"npc_elena_vance",
				"display_name": "Dr. Elena Vance",
				"map_tag": "V",
				"is_major_ally": true,
				"is_underground": underground,
			}


func spawn_stage_vehicle(
	vehicle_id: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0
) -> Node3D:
	var canonical_vid: StringName = _resolve_vehicle_id(vehicle_id)
	var scene_path: String = String(SchemasScript.VEHICLE_SCENE_PATHS.get(canonical_vid, ""))
	var raw_veh: Node = _instantiate_scene_or_script(scene_path, "")
	var veh: Node3D = null
	if is_instance_valid(raw_veh) and raw_veh is Node3D:
		veh = raw_veh as Node3D
	else:
		var fb_rb: RigidBody3D = RigidBody3D.new()
		PhysicsLayersScript.configure_vehicle(fb_rb)
		var cs: CollisionShape3D = CollisionShape3D.new()
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = Vector3(1.6, 1.2, 2.8)
		cs.shape = bx
		cs.position = Vector3(0.0, 0.6, 0.0)
		fb_rb.add_child(cs)
		veh = fb_rb

	veh.name = "%s_Vehicle_%s_%02d" % [String(level_id), String(canonical_vid), _next_entity_seq()]
	var target_root: Node3D = get_vehicles_root()
	_attach_stage_actor_to_root(veh, target_root, pos, yaw_deg)
	_enforce_shadowless_local_lights(veh)
	return veh


func _resolve_vehicle_id(vehicle_id: StringName) -> StringName:
	if SchemasScript.VEHICLE_SCENE_PATHS.has(vehicle_id):
		return vehicle_id
	var low: String = String(vehicle_id).strip_edges().to_lower()
	if low == "hover_micro" or low == "vehicle_hover_micro" or low == "spin_scooter":
		return SchemasScript.VEH_SPIN_SCOOTER
	if low == "starship_carrier" or low == "turbo_gator" or low == "vehicle_turbo_gator":
		return SchemasScript.VEH_TURBO_GATOR
	if low == "interceptor_ev" or low == "pupd_interceptor" or low == "vehicle_pupd_interceptor":
		return SchemasScript.VEH_PUPD_INTERCEPTOR
	if low == "boilermaker_special" or low == "vehicle_boilermaker_special":
		return SchemasScript.VEH_BOILERMAKER_SPECIAL
	return SchemasScript.VEH_SPIN_SCOOTER


func spawn_enemy_wave(
	wave_id: StringName,
	enemy_specs: Array[Dictionary],
	on_wave_cleared: Callable = Callable()
) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	var target_root: Node3D = get_enemies_root()
	var safe_wid: StringName = wave_id if wave_id != &"" else StringName("wave_%02d" % _next_entity_seq())

	for idx: int in range(enemy_specs.size()):
		var spec: Dictionary = enemy_specs[idx]
		var raw_type: StringName = _dict_string_name(
			spec,
			"type",
			_dict_string_name(spec, "enemy_type", SchemasScript.ENEMY_STAR_STALKER)
		)
		var scene_path: String = _resolve_enemy_scene_path(raw_type)
		var epos: Vector3 = _dict_vec3(spec, "pos", Vector3.ZERO)
		var eyaw: float = _dict_float(spec, "yaw_deg", 0.0)

		var raw_enemy: Node = _instantiate_scene_or_script(scene_path, "")
		var enemy_node: Node3D = null
		if is_instance_valid(raw_enemy) and raw_enemy is Node3D:
			enemy_node = raw_enemy as Node3D
		else:
			var fb_cb: CharacterBody3D = CharacterBody3D.new()
			PhysicsLayersScript.configure_enemy(fb_cb)
			fb_cb.add_to_group(&"enemies")
			var cs: CollisionShape3D = CollisionShape3D.new()
			var cap: CapsuleShape3D = CapsuleShape3D.new()
			cap.radius = 0.45
			cap.height = 1.6
			cs.shape = cap
			cs.position = Vector3(0.0, 0.8, 0.0)
			fb_cb.add_child(cs)
			enemy_node = fb_cb

		enemy_node.name = "%s_%s_%02d" % [String(safe_wid), String(raw_type), idx]
		_attach_stage_actor_to_root(enemy_node, target_root, epos, eyaw)
		_enforce_shadowless_local_lights(enemy_node)

		var exit_cb: Callable = Callable(self, &"_on_wave_enemy_tree_exited").bind(safe_wid)
		_track_and_connect_signal(enemy_node, &"tree_exited", exit_cb)
		spawned.append(enemy_node)

	_active_waves[safe_wid] = {
		"enemies": spawned,
		"callback": on_wave_cleared,
		"cleared": false,
	}

	if spawned.is_empty():
		_poll_enemy_waves()

	return spawned


func _resolve_enemy_scene_path(enemy_type: StringName) -> String:
	if SchemasScript.ENEMY_SCENE_PATHS.has(enemy_type):
		return String(SchemasScript.ENEMY_SCENE_PATHS[enemy_type])
	var low: String = String(enemy_type).strip_edges().to_lower()
	match low:
		"enemy_star_stalker", "star_stalker":
			return "res://entities/enemies/StarshipEnforcer.tscn"
		"enemy_valkyrie", "enemy_valkyrie_drone", "valkyrie", "valkyrie_drone":
			return "res://entities/enemies/PanopticonDrone.tscn"
		"enemy_boiler_hound", "boiler_hound":
			return "res://entities/enemies/HeavyQuadMech.tscn"
		"enemy_mortar", "enemy_hotbox_mortar", "hotbox_mortar", "mortar":
			return "res://entities/enemies/HotBoxMortar.tscn"
		"boss_pete_omega", "pete_omega":
			return "res://entities/enemies/PeteOmegaBoss.tscn"
		_:
			return "res://entities/enemies/StarshipEnforcer.tscn"


func _on_wave_enemy_tree_exited(_wave_id: StringName) -> void:
	if is_inside_tree():
		_poll_enemy_waves()


func _on_event_bus_enemy_eliminated(
	_enemy_type: StringName,
	_world_pos: Vector3,
	_bounty_credits: int
) -> void:
	_poll_enemy_waves()


func _poll_enemy_waves() -> void:
	if _active_waves.is_empty():
		return
	var wave_keys: Array = _active_waves.keys()
	for wkey_var: Variant in wave_keys:
		if not _active_waves.has(wkey_var):
			continue
		var entry_var: Variant = _active_waves[wkey_var]
		if not (entry_var is Dictionary):
			continue
		var entry: Dictionary = entry_var as Dictionary
		if bool(entry.get("cleared", false)):
			continue

		var all_defeated: bool = true
		var enemies_var: Variant = entry.get("enemies", [])
		if enemies_var is Array:
			var elist: Array = enemies_var as Array
			for item: Variant in elist:
				if not (is_instance_valid(item) and item is Node3D):
					continue
				var enode: Node3D = item as Node3D
				if enode.is_queued_for_deletion():
					continue
				if "is_dead" in enode and bool(enode.get(&"is_dead")):
					continue
				if "hp" in enode:
					var hp_val: float = float(enode.get(&"hp"))
					if is_finite(hp_val) and hp_val <= 0.0:
						continue
				all_defeated = false
				break

		if all_defeated:
			entry["cleared"] = true
			_active_waves[wkey_var] = entry
			var cb_var: Variant = entry.get("callback", Callable())
			if cb_var is Callable:
				var cb: Callable = cb_var as Callable
				if cb.is_valid():
					cb.call()


func _eliminate_enemy_for_test(enemy: Node3D) -> void:
	if not (is_instance_valid(enemy) and enemy is Node3D):
		return
	if "is_dead" in enemy and bool(enemy.get(&"is_dead")):
		return
	if "shield" in enemy:
		enemy.set(&"shield", 0.0)
	if enemy.has_method(&"apply_damage"):
		for _step: int in range(4):
			if not is_instance_valid(enemy):
				return
			if "is_dead" in enemy and bool(enemy.get(&"is_dead")):
				return
			enemy.call(&"apply_damage", 999999.0, enemy.position, self, &"railgun", false)
	if is_instance_valid(enemy):
		if "is_dead" in enemy:
			enemy.set(&"is_dead", true)
		enemy.queue_free()


# ==============================================================================
# Checkpoints & Trigger Volumes
# ==============================================================================

func register_checkpoint(
	checkpoint_id: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0,
	trigger_size: Vector3 = Vector3(4.0, 3.0, 4.0)
) -> Marker3D:
	var safe_id: StringName = checkpoint_id if checkpoint_id != &"" else &"spawn"
	var safe_pos: Vector3 = pos if pos.is_finite() else Vector3(0.0, 0.1, 0.0)
	var safe_yaw: float = yaw_deg if is_finite(yaw_deg) else 0.0

	var marker: Marker3D = null
	if _checkpoint_markers.has(safe_id):
		var existing: Variant = _checkpoint_markers[safe_id]
		if is_instance_valid(existing) and existing is Marker3D:
			marker = existing as Marker3D

	if marker == null:
		marker = Marker3D.new()
		marker.name = "Checkpoint_%s" % String(safe_id)
		get_checkpoints_root().add_child(marker)

	marker.position = safe_pos
	marker.rotation.y = deg_to_rad(safe_yaw)
	_checkpoint_markers[safe_id] = marker

	if safe_id == &"spawn" or not (is_instance_valid(spawn_marker) and spawn_marker is Marker3D):
		spawn_marker = marker

	if (
		safe_id != &"spawn"
		and trigger_size.is_finite()
		and trigger_size.x > 0.1
		and trigger_size.y > 0.1
		and trigger_size.z > 0.1
	):
		var trig_center: Vector3 = safe_pos + Vector3(0.0, trigger_size.y * 0.5, 0.0)
		create_trigger_volume(
			"CheckpointTrigger_%s" % String(safe_id),
			trig_center,
			trigger_size,
			Callable(self, &"_on_checkpoint_trigger_entered").bind(safe_id),
			false
		)

	return marker


func _on_checkpoint_trigger_entered(checkpoint_id: StringName) -> void:
	if active_checkpoint_id == checkpoint_id:
		return
	active_checkpoint_id = checkpoint_id
	checkpoint_reached.emit(checkpoint_id, get_spawn_transform(checkpoint_id))


func reset_displaced_cubes_for_checkpoint(checkpoint_id: StringName = &"") -> int:
	var is_stage_start: bool = (
		checkpoint_id == &""
		or checkpoint_id == &"spawn"
		or checkpoint_id == &"stage_start"
	)
	var seated_cube_ids: Dictionary = {}
	if not is_stage_start:
		for pad: Node3D in _tracked_pads:
			if not (is_instance_valid(pad) and pad is Node3D):
				continue
			var pad_active: bool = false
			if pad.has_method(&"is_powered"):
				pad_active = bool(pad.call(&"is_powered"))
			elif pad.has_method(&"is_active"):
				pad_active = bool(pad.call(&"is_active"))
			if not pad_active:
				continue
			if pad.has_method(&"get_occupying_cube"):
				var occ_var: Variant = pad.call(&"get_occupying_cube")
				if is_instance_valid(occ_var) and occ_var is Node3D:
					seated_cube_ids[(occ_var as Node3D).get_instance_id()] = true

	var candidate_cubes: Array[Node3D] = []
	var seen_cube_ids: Dictionary = {}
	for tracked_c: Node3D in _tracked_cubes:
		if is_instance_valid(tracked_c) and tracked_c is Node3D and not tracked_c.is_queued_for_deletion():
			var tid: int = tracked_c.get_instance_id()
			if not seen_cube_ids.has(tid):
				seen_cube_ids[tid] = true
				candidate_cubes.append(tracked_c)

	for disp: Node3D in _tracked_dispensers:
		if not (is_instance_valid(disp) and disp is Node3D):
			continue
		if disp.has_method(&"get_active_cube"):
			var active_c_var: Variant = disp.call(&"get_active_cube")
			if is_instance_valid(active_c_var) and active_c_var is Node3D and not (active_c_var as Node3D).is_queued_for_deletion():
				var act_c: Node3D = active_c_var as Node3D
				var aid: int = act_c.get_instance_id()
				if not seen_cube_ids.has(aid):
					seen_cube_ids[aid] = true
					candidate_cubes.append(act_c)

	var restored_count: int = 0
	for cube: Node3D in candidate_cubes:
		if seated_cube_ids.has(cube.get_instance_id()):
			continue
		if cube.has_method(&"reset_to_spawn_transform"):
			cube.call(&"reset_to_spawn_transform")
			restored_count += 1
		elif cube.has_method(&"vaporize_and_respawn") and is_stage_start:
			cube.call(&"vaporize_and_respawn")
			restored_count += 1
	return restored_count


func get_spawn_transform(checkpoint_id: StringName = &"") -> Transform3D:
	var target_id: StringName = checkpoint_id
	if target_id == &"":
		target_id = active_checkpoint_id if _checkpoint_markers.has(active_checkpoint_id) else &"spawn"

	var marker: Marker3D = null
	if _checkpoint_markers.has(target_id):
		var cand: Variant = _checkpoint_markers[target_id]
		if is_instance_valid(cand) and cand is Marker3D:
			marker = cand as Marker3D
	if marker == null and is_instance_valid(spawn_marker) and spawn_marker is Marker3D:
		marker = spawn_marker

	if is_instance_valid(marker) and marker is Marker3D:
		if marker.is_inside_tree():
			return marker.global_transform
		return transform * marker.transform

	var fallback_local: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0))
	return (global_transform * fallback_local) if is_inside_tree() else (transform * fallback_local)


func create_trigger_volume(
	trigger_name: String,
	center: Vector3,
	size: Vector3,
	on_player_entered: Callable,
	one_shot: bool = true
) -> Area3D:
	var area: Area3D = Area3D.new()
	area.name = trigger_name if not trigger_name.is_empty() else ("Trigger_%02d" % _next_entity_seq())
	area.position = center if center.is_finite() else Vector3.ZERO
	area.collision_layer = 0
	area.collision_mask = PhysicsLayersScript.PLAYER_BODY | PhysicsLayersScript.VEHICLES
	area.monitoring = true
	area.monitorable = false

	var col: CollisionShape3D = CollisionShape3D.new()
	col.name = "TriggerShape"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(
		maxf(0.2, size.x) if is_finite(size.x) else 2.0,
		maxf(0.2, size.y) if is_finite(size.y) else 2.0,
		maxf(0.2, size.z) if is_finite(size.z) else 2.0
	)
	col.shape = box
	area.add_child(col)
	get_triggers_root().add_child(area)

	var area_id: int = area.get_instance_id()
	var cb: Callable = Callable(self, &"_on_stage_trigger_body_entered").bind(
		area,
		area_id,
		on_player_entered,
		one_shot
	)
	_track_and_connect_signal(area, &"body_entered", cb)
	return area


func _on_stage_trigger_body_entered(
	body: Node3D,
	area: Area3D,
	area_id: int,
	callback: Callable,
	one_shot: bool
) -> void:
	if not _is_player_or_player_vehicle(body):
		return
	if one_shot:
		if _fired_one_shot_triggers.has(area_id):
			return
		_fired_one_shot_triggers[area_id] = true
		if is_instance_valid(area) and area is Area3D:
			area.set_deferred(&"monitoring", false)

	if callback.is_valid():
		if callback.get_argument_count() >= 1:
			callback.call(body)
		else:
			callback.call()


# ==============================================================================
# Narrative, PA Broadcasts, Cutscenes & Objectives
# ==============================================================================

func broadcast_aurelius_pa(
	text: String,
	duration_sec: float = 6.5,
	priority: int = 2
) -> void:
	var clean_text: String = _sanitize_display_text(text)
	if clean_text.is_empty():
		return
	var safe_dur: float = maxf(1.0, duration_sec) if is_finite(duration_sec) else 6.5
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", "AURELIUS", clean_text, priority, safe_dur)


func broadcast_witt_line(
	cue_id: StringName,
	text: String,
	duration_sec: float = 6.0
) -> void:
	var clean_text: String = _sanitize_display_text(text)
	if clean_text.is_empty():
		return
	var safe_dur: float = maxf(1.0, duration_sec) if is_finite(duration_sec) else 6.0
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"advisor_message"):
		bus.emit_signal(&"advisor_message", &"professor_witt", &"calm", clean_text, cue_id, safe_dur)


func broadcast_ally_radio(
	speaker: String,
	text: String,
	duration_sec: float = 5.5
) -> void:
	var clean_speaker: String = _sanitize_display_text(speaker)
	var clean_text: String = _sanitize_display_text(text)
	if clean_text.is_empty():
		return
	if clean_speaker.is_empty():
		clean_speaker = "RESISTANCE RADIO"
	var safe_dur: float = maxf(1.0, duration_sec) if is_finite(duration_sec) else 5.5
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", clean_speaker, clean_text, 1, safe_dur)


func trigger_stage_cutscene(cutscene_id: StringName) -> void:
	if cutscene_id == &"" or not is_inside_tree():
		return
	var director: Node = _find_cutscene_director()
	if not (is_instance_valid(director) and director is Node):
		return
	if director.has_method(&"is_auto_play_suppressed") and bool(director.call(&"is_auto_play_suppressed")):
		return
	if director.has_method(&"handle_mission_cutscene_cue"):
		var handled: bool = bool(director.call(&"handle_mission_cutscene_cue", cutscene_id))
		if handled:
			return
	if director.has_method(&"play_cutscene"):
		director.call(&"play_cutscene", cutscene_id)


func update_stage_objective(text: String, marker_pos: Vector3) -> void:
	var clean_text: String = _sanitize_display_text(text)
	var safe_pos: Vector3 = marker_pos if marker_pos.is_finite() else Vector3.ZERO
	objective_updated.emit(clean_text, safe_pos)
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"mission_objective_updated"):
		bus.emit_signal(&"mission_objective_updated", level_id, 0, clean_text, safe_pos)


# ==============================================================================
# Optional Stage Vista Helper (Dynamic Load Only — Zero Parse Coupling)
# ==============================================================================

func mount_stage_vista(vista_preset: StringName = &"") -> Node3D:
	if ResourceLoader.exists(PATH_VISTA_BUILDER):
		var res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
		if is_instance_valid(res) and res is GDScript:
			var gs_script: GDScript = res as GDScript
			if res.has_method(&"build_vista"):
				var built_var: Variant = res.call(&"build_vista", get_geometry_root(), vista_preset if vista_preset != &"" else level_id)
				if is_instance_valid(built_var) and built_var is Node3D:
					var vnode: Node3D = built_var as Node3D
					_enforce_shadowless_local_lights(vnode)
					return vnode
			else:
				var inst_var: Variant = gs_script.new()
				if is_instance_valid(inst_var) and inst_var is Node3D:
					var inst_3d: Node3D = inst_var as Node3D
					get_geometry_root().add_child(inst_3d)
					_enforce_shadowless_local_lights(inst_3d)
					return inst_3d
	return null


# ==============================================================================
# Internal Signal, Math, Lighting & Dynamic Resource Helpers
# ==============================================================================

func _connect_event_bus_signals() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"enemy_eliminated"):
		var cb: Callable = Callable(self, &"_on_event_bus_enemy_eliminated")
		_track_and_connect_signal(bus, &"enemy_eliminated", cb)


func _track_and_connect_signal(source: Object, signal_name: StringName, callable: Callable) -> void:
	if not is_instance_valid(source) or not callable.is_valid():
		return
	if not source.has_signal(signal_name):
		return
	if not source.is_connected(signal_name, callable):
		source.connect(signal_name, callable)
	_signal_connections.append({
		"source": source,
		"signal_name": signal_name,
		"callable": callable,
	})


func _disconnect_all_tracked_signals() -> void:
	for entry: Dictionary in _signal_connections:
		var src_var: Variant = entry.get("source", null)
		var sig_var: Variant = entry.get("signal_name", &"")
		var cb_var: Variant = entry.get("callable", Callable())
		if is_instance_valid(src_var) and (cb_var is Callable):
			var src_obj: Object = src_var as Object
			var sig_name: StringName = StringName(str(sig_var))
			var cb: Callable = cb_var as Callable
			if not sig_name.is_empty() and src_obj.has_signal(sig_name) and src_obj.is_connected(sig_name, cb):
				src_obj.disconnect(sig_name, cb)
	_signal_connections.clear()


func _enforce_shadowless_local_lights(root: Node) -> void:
	if not (is_instance_valid(root) and root is Node):
		return
	if root is OmniLight3D:
		(root as OmniLight3D).shadow_enabled = false
	elif root is SpotLight3D:
		(root as SpotLight3D).shadow_enabled = false
	for child: Node in root.get_children():
		_enforce_shadowless_local_lights(child)


func _instantiate_scene_or_script(scene_path: String, script_path: String) -> Node:
	if not scene_path.is_empty() and ResourceLoader.exists(scene_path):
		var packed_res: Resource = _load_cached_resource(scene_path)
		if is_instance_valid(packed_res) and packed_res is PackedScene:
			var inst: Node = (packed_res as PackedScene).instantiate()
			if is_instance_valid(inst):
				return inst
	if not script_path.is_empty() and ResourceLoader.exists(script_path):
		var script_res: Resource = _load_cached_resource(script_path)
		if is_instance_valid(script_res) and script_res is GDScript:
			var obj_var: Variant = (script_res as GDScript).new()
			if is_instance_valid(obj_var) and obj_var is Node:
				return obj_var as Node
	return null


func _load_cached_resource(path: String) -> Resource:
	if _loaded_resource_cache.has(path):
		var cached_var: Variant = _loaded_resource_cache[path]
		if is_instance_valid(cached_var) and cached_var is Resource:
			return cached_var as Resource
	if not ResourceLoader.exists(path):
		return null
	var loaded: Resource = ResourceLoader.load(path)
	if is_instance_valid(loaded):
		_loaded_resource_cache[path] = loaded
	return loaded


func _attach_stage_actor_to_root(
	actor: Node3D,
	target_root: Node3D,
	stage_local_pos: Vector3,
	stage_local_yaw_deg: float
) -> void:
	var safe_pos: Vector3 = stage_local_pos if stage_local_pos.is_finite() else Vector3.ZERO
	var safe_yaw_rad: float = deg_to_rad(stage_local_yaw_deg if is_finite(stage_local_yaw_deg) else 0.0)
	var local_xform: Transform3D = Transform3D(Basis(Vector3.UP, safe_yaw_rad), safe_pos)

	if target_root == _local_enemies_root or target_root == _local_vehicles_root:
		actor.transform = local_xform
		target_root.add_child(actor)
		return

	if is_inside_tree() and target_root.is_inside_tree():
		var world_xform: Transform3D = global_transform * local_xform
		target_root.add_child(actor)
		actor.global_transform = world_xform
	else:
		actor.transform = transform * local_xform
		target_root.add_child(actor)


func _build_aligned_span_basis(delta: Vector3) -> Basis:
	var chord_len: float = delta.length()
	if chord_len <= 0.0001:
		return Basis.IDENTITY
	var tangent: Vector3 = delta / chord_len
	var horiz: Vector3 = Vector3(delta.x, 0.0, delta.z)
	var horiz_len: float = horiz.length()
	var fwd_h: Vector3 = (horiz / horiz_len) if horiz_len > 0.0001 else Vector3.FORWARD
	var right_h: Vector3 = fwd_h.cross(Vector3.UP)
	if right_h.length_squared() <= 0.00001:
		right_h = Vector3.RIGHT
	else:
		right_h = right_h.normalized()
	var up_s: Vector3 = right_h.cross(tangent)
	if up_s.length_squared() <= 0.00001:
		up_s = Vector3.UP
	else:
		up_s = up_s.normalized()
	right_h = tangent.cross(up_s).normalized()
	return Basis(right_h, up_s, -tangent).orthonormalized()


func _is_player_or_player_vehicle(body: Node3D) -> bool:
	if not (is_instance_valid(body) and body is Node3D):
		return false
	if body.is_in_group(&"player"):
		return true
	if body is CharacterBody3D and (body.has_method(&"apply_damage") or ("_local_hp" in body)):
		return true
	if body.is_in_group(&"vehicles") or (body is RigidBody3D and ("is_occupied" in body)):
		if "is_occupied" in body and bool(body.get(&"is_occupied")):
			return true
		var gs: Node = _get_autoload(&"GameState")
		if is_instance_valid(gs) and gs is Node and ("is_in_vehicle" in gs) and bool(gs.get(&"is_in_vehicle")):
			return true
	return false


func _find_cutscene_director() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return null
	var by_name: Node = tree.root.find_child("CutsceneDirector", true, false)
	if is_instance_valid(by_name) and by_name is Node:
		return by_name
	for child: Node in tree.root.get_children():
		if is_instance_valid(child) and child.has_method(&"handle_mission_cutscene_cue"):
			return child
		if is_instance_valid(child):
			for sub: Node in child.get_children():
				if is_instance_valid(sub) and sub.has_method(&"handle_mission_cutscene_cue"):
					return sub
	return null


func _get_autoload(singleton_name: StringName) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/%s" % String(singleton_name))
	var main_loop: MainLoop = Engine.get_main_loop()
	if is_instance_valid(main_loop) and main_loop is SceneTree:
		var st: SceneTree = main_loop as SceneTree
		if is_instance_valid(st.root):
			return st.root.get_node_or_null(NodePath(String(singleton_name)))
	return null


func _sanitize_display_text(raw: String) -> String:
	var cleaned: String = raw.replace(_SLASH_PAIR, " · ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	return cleaned


func _next_entity_seq() -> int:
	_entity_seq += 1
	return _entity_seq


func _dict_float(d: Dictionary, key: String, fallback: float) -> float:
	if d.has(key):
		var v: Variant = d[key]
		if v is float or v is int:
			var fv: float = float(v)
			if is_finite(fv):
				return fv
	var sn: StringName = StringName(key)
	if d.has(sn):
		var vsn: Variant = d[sn]
		if vsn is float or vsn is int:
			var fv2: float = float(vsn)
			if is_finite(fv2):
				return fv2
	return fallback


func _dict_vec3(d: Dictionary, key: String, fallback: Vector3) -> Vector3:
	if d.has(key) and d[key] is Vector3:
		var v: Vector3 = d[key] as Vector3
		if v.is_finite():
			return v
	var sn: StringName = StringName(key)
	if d.has(sn) and d[sn] is Vector3:
		var vsn: Vector3 = d[sn] as Vector3
		if vsn.is_finite():
			return vsn
	return fallback


func _dict_string_name(d: Dictionary, key: String, fallback: StringName) -> StringName:
	if d.has(key):
		var s: String = str(d[key]).strip_edges()
		if not s.is_empty():
			return StringName(s)
	var sn: StringName = StringName(key)
	if d.has(sn):
		var s2: String = str(d[sn]).strip_edges()
		if not s2.is_empty():
			return StringName(s2)
	return fallback
