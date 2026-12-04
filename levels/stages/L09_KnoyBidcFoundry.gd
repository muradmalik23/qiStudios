class_name L09_KnoyBidcFoundry
extends "res://levels/CampaignStageBase.gd"
## Level L09 — "Assembly Required" (ACT III · Knoy Robotics Line & BIDC High-Bay Foundry).
## Three-chamber industrial manufacturing & vehicular siege stage:
##   1. Knoy Automated Star-Stalker Conveyor Line — CyberDeck CAN-Bus Hijack & Thermite
##      ordnance requisition, Brightspace Log 04 (LOG_BS_04), conveyor emancipation rescue
##      puzzle (dual solution: direct quickhack/EMP disrupt OR arc_bridge NAND divert), and
##      latched optical calibration socket (LATCH_ONCE -> zero softlock).
##   2. 5-Axis CNC Industrial Laser Bay — Prof. Witt mezzanine observation booth + multi-modal
##      Y=1.050m precision laser puzzle combining Thermite/Plasma cryolock melt, Lorentz Railgun
##      overhead spindle clamp pierce, indexed Refractor cube chuck, and 45-degree prism relay.
##   3. BIDC High-Bay Foundry (34m x 38m x 11m) — Rain-streaked Engineering Mall clerestory
##      vista, 3D Marcus "Torque" Kowski & indoor drivable Turbo-Gator, and 6-unit heavy mech/
##      mortar/stalker foundry siege culminating in cs_09_torque_foundry_pact -> L10.

const CONVEYOR_Z_M: float = -2.20
const CONVEYOR_TOP_Y_M: float = 0.72
const CONVEYOR_MIN_X_M: float = -7.55
const CONVEYOR_MAX_X_M: float = 6.75
const CONVEYOR_TRAY_X_M: float = 5.50
const CONVEYOR_SPEED_MPS: float = 1.85

const CNC_BEAM_HEIGHT_M: float = 1.05
const CNC_CHUCK_POS: Vector3 = Vector3(0.0, 0.55, -25.40)
const CNC_CUBE_CENTER_POS: Vector3 = Vector3(0.0, 1.05, -25.40)

const COL_WARM_HALIDE: Color = Color(0.98, 0.91, 0.78, 1.0)
const COL_CLEAN_INDUSTRIAL: Color = Color(0.90, 0.94, 0.98, 1.0)
const COL_FOUNDRY_AMBER: Color = Color(1.00, 0.76, 0.42, 1.0)
const COL_STORM_RIM: Color = Color(0.66, 0.80, 0.96, 1.0)

# ==============================================================================
# Stage Node References & Runtime Progression State
# ==============================================================================
var _c1_workbench: Node3D = null
var _c1_ordnance_terminal: Node3D = null
var _c1_audio_log: Node3D = null
var _c1_cube_dispenser: Node3D = null
var _c1_conveyor_fizzler: Node3D = null
var _c1_divert_arc: Node3D = null
var _c1_divert_conduit: Node3D = null
var _c1_escape_socket: Node3D = null
var _c1_door_conduit: Node3D = null
var _c1_cnc_door: Node3D = null

var _cnc_cryolock: Node3D = null
var _cnc_rail_clamp: Node3D = null
var _cnc_gantry_conduit: Node3D = null
var _cnc_emitter: Node3D = null
var _cnc_cube_socket: Node3D = null
var _cnc_prism: Node3D = null
var _cnc_receiver: Node3D = null
var _cnc_door_conduit: Node3D = null
var _c2_foundry_door: Node3D = null

var _torque_ally: Node3D = null
var _foundry_gator: Node3D = null
var _foundry_siege_enemies: Array[Node3D] = []

var _ordnance_synced: bool = false
var _c1_door_latched: bool = false
var _witt_cnc_announced: bool = false
var _cnc_spindle_unlocked_announced: bool = false
var _c2_door_latched: bool = false
var _foundry_siege_started: bool = false
var _foundry_siege_cleared: bool = false
var _last_triggered_cutscene_id: StringName = &""


func _init() -> void:
	level_id = &"L09"
	level_index = 9
	stage_title = "Assembly Required"
	stage_subtitle = "ACT III · KNOY ROBOTICS LINE & BIDC HIGH-BAY FOUNDRY"
	is_outdoor_stage = false


func _exit_tree() -> void:
	_c1_workbench = null
	_c1_ordnance_terminal = null
	_c1_audio_log = null
	_c1_cube_dispenser = null
	_c1_conveyor_fizzler = null
	_c1_divert_arc = null
	_c1_divert_conduit = null
	_c1_escape_socket = null
	_c1_door_conduit = null
	_c1_cnc_door = null

	_cnc_cryolock = null
	_cnc_rail_clamp = null
	_cnc_gantry_conduit = null
	_cnc_emitter = null
	_cnc_cube_socket = null
	_cnc_prism = null
	_cnc_receiver = null
	_cnc_door_conduit = null
	_c2_foundry_door = null

	_torque_ally = null
	_foundry_gator = null
	_foundry_siege_enemies.clear()

	super._exit_tree()


# ==============================================================================
# Stage Construction, Physics Tick & Lifecycle Hooks
# ==============================================================================

func _build_stage() -> void:
	level_id = &"L09"
	level_index = 9
	stage_title = "Assembly Required"
	stage_subtitle = "ACT III · KNOY ROBOTICS LINE & BIDC HIGH-BAY FOUNDRY"
	is_outdoor_stage = false

	_build_chamber_1_knoy_conveyor_line()
	_build_chamber_2_cnc_laser_bay()
	_build_chamber_3_bidc_foundry()

	_enforce_shadowless_local_lights(self)


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	_step_conveyor_belt_cubes(dt)
	_step_cnc_indexing_chuck(dt)


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	broadcast_aurelius_pa(
		"AURELIUS MANUFACTURING · Bechtel Innovation Design Center gantry lines are running triple shift for campus pacification · keep clear of automated slag crucibles.",
		7.0,
		2
	)
	broadcast_ally_radio(
		"MARCUS \"TORQUE\" KOWSKI",
		"Maya, you made it into Knoy! Grab the CAN-Bus Hijack firmware and Thermite canisters off the west ordnance bench, then rescue an optical refractor block off AURELIUS's Stalker assembly belt.",
		6.8
	)
	if not _ordnance_synced:
		update_stage_objective(
			"Sync CAN-Bus Hijack & Thermite Ordnance at the Knoy CyberDeck Workbench, then rescue the Refractor Cube",
			Vector3(-6.80, 1.10, 6.40)
		)


func on_checkpoint_restored(checkpoint_id: StringName, _player: Node3D = null) -> void:
	if checkpoint_id == &"cp_cnc_bay" or checkpoint_id == &"cp_bidc_foundry":
		_grant_l09_ordnance_unlocks(true)
		if is_instance_valid(_c1_cnc_door) and _c1_cnc_door is Node3D:
			set_puzzle_target_powered(_c1_cnc_door, true)

	if checkpoint_id == &"cp_cnc_bay":
		_ensure_refractor_cube_in_cnc_bay()
		if not _c2_door_latched:
			update_stage_objective(
				"Melt the Cryo-Lock, pierce the overhead Rail Clamp, and route the 5-Axis CNC Laser into the Foundry Interlock",
				CNC_CUBE_CENTER_POS
			)

	if checkpoint_id == &"cp_bidc_foundry":
		_unlock_foundry_turbo_gator()
		if is_instance_valid(_c2_foundry_door) and _c2_foundry_door is Node3D:
			set_puzzle_target_powered(_c2_foundry_door, true)
		_start_foundry_siege(true)

	_poll_enemy_waves()


# ==============================================================================
# Chamber 1 — Knoy Automated Star-Stalker Conveyor Line (Z in [-12.00 .. +12.00])
# ==============================================================================

func _build_chamber_1_knoy_conveyor_line() -> void:
	var c1_root: Node3D = build_sealed_chamber(
		"Chamber1_KnoyConveyorLine",
		Vector3(0.0, 0.0, 0.0),
		Vector3(20.0, 6.40, 24.0),
		&"cleanroom_epoxy",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# 1. South Entry Airlock Wall Band (Z in [+12.00 .. +12.40], 0.00mm flush)
	mount_flush_airlock_elevator(
		c1_root,
		Vector3(0.0, 0.0, 12.20),
		20.80,
		6.40,
		180.0,
		&"L09",
		true,
		&"concrete"
	)
	build_slab(
		c1_root,
		"C1SouthAirlockThresholdFloor",
		Vector3(0.0, -0.25, 12.15),
		Vector3(1.90, 0.50, 0.30),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		c1_root,
		"C1SouthAirlockCeilingCap",
		Vector3(0.0, 6.60, 12.20),
		Vector3(20.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 2. Partition Wall 1->2 into CNC Laser Bay (Z in [-12.40 .. -12.00], 0.00mm flush)
	_c1_cnc_door = mount_flush_boiler_door(
		c1_root,
		Vector3(0.0, 0.0, -12.20),
		24.80,
		7.60,
		0.0,
		&"L09_DOOR_CNC_BAY",
		"KNOY CNC LASER BAY · OPTICAL LOCK",
		true,
		&"concrete"
	)
	if is_instance_valid(_c1_cnc_door) and ("allow_quickhack_unlock" in _c1_cnc_door):
		_c1_cnc_door.set(&"allow_quickhack_unlock", false)

	build_slab(
		c1_root,
		"Partition1To2FloorStrip",
		Vector3(0.0, -0.25, -12.20),
		Vector3(24.80, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		c1_root,
		"Partition1To2CeilingCap",
		Vector3(0.0, 7.80, -12.20),
		Vector3(24.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 3. Spawn Checkpoint
	register_checkpoint(&"spawn", Vector3(0.0, 0.10, 9.80), 0.0)

	# 4. Architectural Trim, Cleanroom Safety Lanes & Overhead Star-Stalker Gantry
	_build_c1_knoy_architecture_and_gantry(c1_root)

	# 5. West CyberDeck & Ordnance Workbench Station (CAN-Bus Hijack + Thermite Grenade)
	_c1_workbench = spawn_workbench(Vector3(-6.80, 0.0, 7.40), -90.0, &"")
	build_slab(
		c1_root,
		"OrdnanceRackSideTable",
		Vector3(-8.20, 0.44, 6.40),
		Vector3(1.10, 0.88, 3.60),
		&"brushed_steel",
		true
	)
	for c_idx: int in range(3):
		var cz: float = 5.45 + float(c_idx) * 0.62
		build_slab(
			c1_root,
			"ThermiteCanisterProp_%02d" % c_idx,
			Vector3(-8.10, 1.02, cz),
			Vector3(0.24, 0.28, 0.24),
			&"crimson_trim",
			false
		)
		build_slab(
			c1_root,
			"ThermiteCapProp_%02d" % c_idx,
			Vector3(-8.10, 1.18, cz),
			Vector3(0.26, 0.04, 0.26),
			&"old_gold",
			false
		)

	_c1_ordnance_terminal = spawn_hackable_terminal(
		&"relay",
		&"knoy_ordnance_uplink",
		Vector3(-6.80, 0.0, 5.40),
		90.0,
		"Knoy CyberDeck Uplink · Sync CAN-Bus Hijack & Thermite"
	)
	if is_instance_valid(_c1_ordnance_terminal) and _c1_ordnance_terminal is Node3D:
		_track_and_connect_signal(
			_c1_ordnance_terminal,
			&"terminal_interacted",
			Callable(self, &"_on_ordnance_terminal_interacted")
		)
		_track_and_connect_signal(
			_c1_ordnance_terminal,
			&"terminal_hacked",
			Callable(self, &"_on_ordnance_terminal_hacked")
		)

	create_trigger_volume(
		"KnoyOrdnanceBenchTrigger",
		Vector3(-6.20, 1.40, 6.40),
		Vector3(4.20, 2.80, 4.60),
		Callable(self, &"_on_ordnance_bench_proximity_entered"),
		true
	)

	# 6. East QA Inspection Console & Brightspace Audio Log (LOG_BS_04 / log_04_knoy_assembly)
	build_slab(
		c1_root,
		"KnoyQaInspectionConsole",
		Vector3(8.10, 0.45, 7.20),
		Vector3(1.20, 0.90, 2.80),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"KnoyQaInspectionMonitor",
		Vector3(8.22, 1.14, 7.20),
		Vector3(0.10, 0.48, 1.10),
		&"old_gold",
		false
	)
	build_slab(
		c1_root,
		"KnoyAudioLogFloorPlinth",
		Vector3(6.80, 0.010, 7.20),
		Vector3(0.92, 0.020, 0.92),
		&"old_gold",
		false
	)
	_c1_audio_log = spawn_audio_log(SchemasScript.LOG_BS_04, Vector3(6.80, 0.0, 7.20), -90.0)
	if is_instance_valid(_c1_audio_log) and _c1_audio_log is Node3D:
		_c1_audio_log.set_meta(&"log_alias", &"log_04_knoy_assembly")

	# 7. Conveyor Emancipation Rescue Puzzle (Z = -2.20, top Y = 0.72m)
	_c1_cube_dispenser = spawn_cube_dispenser(&"refractor", Vector3(-6.60, 3.10, -2.20))

	_c1_conveyor_fizzler = spawn_phase_gate(
		&"emancipation",
		Vector3(1.80, 2.10, 0.20),
		Vector3(2.40, CONVEYOR_TOP_Y_M, CONVEYOR_Z_M),
		90.0,
		true
	)
	if is_instance_valid(_c1_conveyor_fizzler) and ("quickhack_disrupt_sec" in _c1_conveyor_fizzler):
		_c1_conveyor_fizzler.set(&"quickhack_disrupt_sec", 8.0)

	# Operator stanchion supporting the conveyor divert Arc-Bridge node at (0.20, 1.30, 0.20)
	build_slab(
		c1_root,
		"ConveyorDivertStanchion",
		Vector3(0.20, 0.42, 0.20),
		Vector3(0.68, 0.84, 0.46),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"ConveyorDivertCollar",
		Vector3(0.20, 0.82, 0.20),
		Vector3(0.74, 0.04, 0.52),
		&"old_gold",
		false
	)
	_c1_divert_arc = spawn_conduit_node(&"arc_bridge", Vector3(0.20, 1.30, 0.20), 0.0, 0.0)

	var divert_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(0.20, 0.85, 0.20),
		Vector3(0.20, 0.03, 0.20),
		Vector3(2.40, 0.03, 0.20),
		Vector3(2.40, 0.03, -1.14),
		Vector3(2.40, 0.72, -1.14),
	])
	_c1_divert_conduit = spawn_conduit_line(
		divert_waypoints,
		[_c1_divert_arc],
		[_c1_conveyor_fizzler],
		&"NAND"
	)
	spawn_signboard(
		"CONVEYOR EMANCIPATION · DIVERT INTERLOCK",
		_c1_divert_conduit,
		Vector3(9.94, 2.35, -2.20),
		-90.0
	)

	# 8. Latched Calibration Socket (LATCH_ONCE -> _c1_cnc_door, Zero Softlock!)
	build_slab(
		c1_root,
		"CalibrationSocketApron",
		Vector3(-3.40, 0.008, -8.80),
		Vector3(2.36, 0.016, 2.36),
		&"old_gold",
		false
	)
	build_slab(
		c1_root,
		"CalibrationSensorPillar",
		Vector3(-5.10, 0.62, -8.80),
		Vector3(0.42, 1.24, 0.42),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"CalibrationSensorLens",
		Vector3(-4.87, 0.96, -8.80),
		Vector3(0.06, 0.22, 0.22),
		&"copper_faraday",
		false
	)
	_c1_escape_socket = spawn_pedestal_pad(&"capacitor_socket", false, Vector3(-3.40, 0.0, -8.80))

	var c1_door_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-3.40, 0.03, -8.80),
		Vector3(-3.40, 0.03, -11.85),
		Vector3(-1.45, 0.03, -11.85),
		Vector3(-1.45, 1.40, -11.98),
	])
	_c1_door_conduit = spawn_conduit_line(
		c1_door_waypoints,
		[_c1_escape_socket],
		[_c1_cnc_door],
		&"LATCH_ONCE"
	)
	if is_instance_valid(_c1_door_conduit) and _c1_door_conduit.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_c1_door_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_c1_door_conduit_power_changed")
		)

	spawn_signboard(
		"KNOY LINE · OPTICAL ESCAPE LATCH",
		_c1_door_conduit,
		Vector3(-3.40, 2.25, -11.95),
		0.0
	)

	# 9. Shadowless Chamber 1 Lighting
	spawn_chamber_light(c1_root, Vector3(-5.20, 5.60, 6.80), COL_CLEAN_INDUSTRIAL, 1.65, 16.0)
	spawn_chamber_light(c1_root, Vector3(5.20, 5.60, 6.80), COL_WARM_HALIDE, 1.55, 16.0)
	spawn_chamber_light(c1_root, Vector3(-4.80, 5.60, -2.20), COL_WARM_HALIDE, 1.75, 17.0)
	spawn_chamber_light(c1_root, Vector3(4.80, 5.60, -2.20), COL_CLEAN_INDUSTRIAL, 1.75, 17.0)
	spawn_chamber_light(c1_root, Vector3(0.0, 5.60, -8.80), COL_WARM_HALIDE, 1.65, 16.0)


func _build_c1_knoy_architecture_and_gantry(c1_root: Node3D) -> void:
	# Raised Conveyor Bed (X in [-7.60 .. +6.80], Y in [0.00 .. 0.72], Z in [-3.00 .. -1.40])
	build_slab(
		c1_root,
		"ConveyorBedChassis",
		Vector3(-0.40, 0.34, CONVEYOR_Z_M),
		Vector3(14.40, 0.68, 1.60),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"ConveyorBeltTopDeck",
		Vector3(-0.40, 0.70, CONVEYOR_Z_M),
		Vector3(14.36, 0.04, 1.48),
		&"dark_ceiling",
		true
	)

	# Flush Pylon Support Plinths under the Emancipation Gate at X = 2.40 (0.00mm flush to Y=0.72)
	build_slab(
		c1_root,
		"FizzlerPylonPlinthNorth",
		Vector3(2.40, 0.36, CONVEYOR_Z_M - 1.06),
		Vector3(0.48, CONVEYOR_TOP_Y_M, 0.48),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"FizzlerPylonPlinthSouth",
		Vector3(2.40, 0.36, CONVEYOR_Z_M + 1.06),
		Vector3(0.48, CONVEYOR_TOP_Y_M, 0.48),
		&"brushed_steel",
		true
	)

	# Hazard-Stripe Safety Curbs Split Cleanly Around X = 2.40 Emancipation Pylons
	var west_curb_x: float = -2.78
	var west_curb_len: float = 9.64
	var east_curb_x: float = 4.78
	var east_curb_len: float = 4.04
	for side_sign: float in [-1.0, 1.0]:
		var curb_z: float = CONVEYOR_Z_M + side_sign * 0.80
		var tag: String = "North" if side_sign < 0.0 else "South"
		build_slab(
			c1_root,
			"ConveyorCurbWest_%s" % tag,
			Vector3(west_curb_x, 0.79, curb_z),
			Vector3(west_curb_len, 0.14, 0.12),
			&"hazard_stripe",
			true
		)
		build_slab(
			c1_root,
			"ConveyorCurbEast_%s" % tag,
			Vector3(east_curb_x, 0.79, curb_z),
			Vector3(east_curb_len, 0.14, 0.12),
			&"hazard_stripe",
			true
		)

	# West Backstop & East Rescue Tray Lip + Old Gold Tray Inlay
	build_slab(
		c1_root,
		"ConveyorWestBackstop",
		Vector3(-7.66, 0.88, CONVEYOR_Z_M),
		Vector3(0.12, 0.32, 1.72),
		&"hazard_stripe",
		true
	)
	build_slab(
		c1_root,
		"ConveyorEastRescueStop",
		Vector3(6.86, 0.86, CONVEYOR_Z_M),
		Vector3(0.12, 0.28, 1.72),
		&"old_gold",
		true
	)
	build_slab(
		c1_root,
		"ConveyorEastRescueTrayPad",
		Vector3(6.05, 0.728, CONVEYOR_Z_M),
		Vector3(1.36, 0.016, 1.32),
		&"old_gold",
		false
	)

	# Non-Coplanar Floor Hazard Striping Around Conveyor Perimeter (Y = 0.008, no collider)
	build_slab(
		c1_root,
		"ConveyorFloorStripeSouth",
		Vector3(-0.40, 0.008, -0.55),
		Vector3(15.20, 0.016, 0.18),
		&"hazard_stripe",
		false
	)
	build_slab(
		c1_root,
		"ConveyorFloorStripeNorth",
		Vector3(-0.40, 0.008, -3.85),
		Vector3(15.20, 0.016, 0.18),
		&"hazard_stripe",
		false
	)

	# Overhead Knoy Robotic Gantry Rails & Suspended Star-Stalker Assembly Frames
	build_slab(
		c1_root,
		"KnoyGantryRailSouth",
		Vector3(-0.40, 5.15, -1.25),
		Vector3(16.80, 0.32, 0.28),
		&"old_gold",
		false
	)
	build_slab(
		c1_root,
		"KnoyGantryRailNorth",
		Vector3(-0.40, 5.15, -3.15),
		Vector3(16.80, 0.32, 0.28),
		&"old_gold",
		false
	)
	# Dispenser Ceiling Mount Column at X = -6.60, Z = -2.20 (Y in [3.35 .. 6.40])
	build_slab(
		c1_root,
		"DispenserCeilingHanger",
		Vector3(-6.60, 4.875, CONVEYOR_Z_M),
		Vector3(0.86, 3.05, 0.86),
		&"brushed_steel",
		false
	)

	var hanger_xs: Array[float] = [-8.40, -3.20, 1.20, 6.40]
	for h_idx: int in range(hanger_xs.size()):
		var hx: float = hanger_xs[h_idx]
		build_slab(
			c1_root,
			"KnoyGantryCrossbeam_%02d" % h_idx,
			Vector3(hx, 5.42, CONVEYOR_Z_M),
			Vector3(0.30, 0.22, 2.40),
			&"brushed_steel",
			false
		)
		build_slab(
			c1_root,
			"KnoyGantryDropRodSouth_%02d" % h_idx,
			Vector3(hx, 5.96, -1.25),
			Vector3(0.18, 0.88, 0.18),
			&"brushed_steel",
			false
		)
		build_slab(
			c1_root,
			"KnoyGantryDropRodNorth_%02d" % h_idx,
			Vector3(hx, 5.96, -3.15),
			Vector3(0.18, 0.88, 0.18),
			&"brushed_steel",
			false
		)

	# Suspended Inactive Star-Stalker Hull Shells on Overhead Assembly Hooks (Y >= 3.45m)
	var hull_xs: Array[float] = [-4.20, -1.10, 4.30]
	for s_idx: int in range(hull_xs.size()):
		var sx: float = hull_xs[s_idx]
		build_slab(
			c1_root,
			"SuspendedStalkerHook_%02d" % s_idx,
			Vector3(sx, 4.45, CONVEYOR_Z_M),
			Vector3(0.14, 1.10, 0.14),
			&"old_gold",
			false
		)
		build_slab(
			c1_root,
			"SuspendedStalkerChassis_%02d" % s_idx,
			Vector3(sx, 3.68, CONVEYOR_Z_M),
			Vector3(0.86, 0.46, 0.68),
			&"cleanroom_epoxy",
			false
		)
		build_slab(
			c1_root,
			"SuspendedStalkerOpticBand_%02d" % s_idx,
			Vector3(sx + 0.44, 3.72, CONVEYOR_Z_M),
			Vector3(0.04, 0.12, 0.48),
			&"crimson_trim",
			false
		)

	# Wall Pilasters along Chamber 1 West & East Walls (X = +/- 9.82)
	var pilaster_zs: Array[float] = [8.50, 2.50, -5.50, -9.80]
	for p_idx: int in range(pilaster_zs.size()):
		var pz: float = pilaster_zs[p_idx]
		build_slab(
			c1_root,
			"C1PilasterWest_%02d" % p_idx,
			Vector3(-9.82, 3.20, pz),
			Vector3(0.36, 6.40, 0.48),
			&"brushed_steel",
			true
		)
		build_slab(
			c1_root,
			"C1PilasterEast_%02d" % p_idx,
			Vector3(9.82, 3.20, pz),
			Vector3(0.36, 6.40, 0.48),
			&"brushed_steel",
			true
		)


# ==============================================================================
# Chamber 2 — 5-Axis CNC Industrial Laser Bay (Z in [-38.40 .. -12.40])
# ==============================================================================

func _build_chamber_2_cnc_laser_bay() -> void:
	var c2_root: Node3D = build_sealed_chamber(
		"Chamber2_CncLaserBay",
		Vector3(0.0, 0.0, -25.40),
		Vector3(24.0, 7.60, 26.0),
		&"terrazzo",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# 1. Partition Wall 2->3 into BIDC High-Bay Foundry (Z in [-38.80 .. -38.40], 0.00mm flush)
	_c2_foundry_door = mount_flush_boiler_door(
		c2_root,
		Vector3(0.0, 0.0, -38.60),
		34.80,
		11.00,
		0.0,
		&"L09_DOOR_BIDC_FOUNDRY",
		"BIDC HIGH-BAY FOUNDRY · MULTI-AXIS INTERLOCK",
		true,
		&"concrete"
	)
	if is_instance_valid(_c2_foundry_door) and ("allow_quickhack_unlock" in _c2_foundry_door):
		_c2_foundry_door.set(&"allow_quickhack_unlock", false)

	build_slab(
		c2_root,
		"Partition2To3FloorStrip",
		Vector3(0.0, -0.25, -38.60),
		Vector3(34.80, 0.50, 0.40),
		&"concrete",
		true
	)
	build_slab(
		c2_root,
		"Partition2To3CeilingCap",
		Vector3(0.0, 11.20, -38.60),
		Vector3(34.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 2. Checkpoint & Prof. Witt Observation Booth
	register_checkpoint(
		&"cp_cnc_bay",
		Vector3(0.0, 0.10, -14.80),
		0.0,
		Vector3(5.2, 3.2, 4.0)
	)

	build_observation_booth(
		"WittCncObservationBooth",
		Vector3(-9.60, 3.80, -25.40),
		Vector3(6.4, 3.1, 3.8),
		90.0,
		true,
		&"witt_knoy_cnc"
	)
	# Four 0.00mm-flush steel support columns from Y=0.00 to BoothFloor underside Y=3.48
	var booth_col_positions: Array[Vector3] = [
		Vector3(-11.40, 1.74, -22.50),
		Vector3(-7.80, 1.74, -22.50),
		Vector3(-11.40, 1.74, -28.30),
		Vector3(-7.80, 1.74, -28.30),
	]
	for col_idx: int in range(booth_col_positions.size()):
		build_slab(
			c2_root,
			"WittBoothSupportColumn_%02d" % col_idx,
			booth_col_positions[col_idx],
			Vector3(0.36, 3.48, 0.36),
			&"brushed_steel",
			true
		)

	create_trigger_volume(
		"CncBayEntryWittTrigger",
		Vector3(0.0, 1.60, -16.80),
		Vector3(10.0, 3.20, 4.00),
		Callable(self, &"_on_cnc_bay_entered"),
		true
	)

	# 3. Precision 5-Axis CNC Machining Architecture & Tool-Changer Cabinets
	_build_c2_cnc_architecture(c2_root)

	# 4. Multi-Modal 5-Axis CNC Laser Puzzle (Exact Y = 1.050m Optical Plane)
	_cnc_cryolock = spawn_conduit_node(&"plasma_cryolock", Vector3(-3.80, 0.75, -25.40), 0.0, 0.0)
	_cnc_rail_clamp = spawn_conduit_node(&"rail_breaker", Vector3(-6.40, 3.85, -25.40), -90.0, 0.0)

	_cnc_emitter = spawn_laser_node(&"emitter", Vector3(-6.40, 0.0, -25.40), -90.0, false, 0.0)
	if is_instance_valid(_cnc_emitter) and _cnc_emitter is Node3D:
		if "beam_height" in _cnc_emitter:
			_cnc_emitter.set(&"beam_height", CNC_BEAM_HEIGHT_M)
		if "starts_powered" in _cnc_emitter:
			_cnc_emitter.set(&"starts_powered", false)
		set_puzzle_target_powered(_cnc_emitter, false)

	var gantry_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-3.80, 0.03, -25.40),
		Vector3(-6.40, 0.03, -25.40),
		Vector3(-6.40, 3.85, -25.40),
	])
	_cnc_gantry_conduit = spawn_conduit_line(
		gantry_waypoints,
		[_cnc_cryolock, _cnc_rail_clamp],
		[_cnc_emitter],
		&"AND"
	)
	if is_instance_valid(_cnc_gantry_conduit) and _cnc_gantry_conduit.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_cnc_gantry_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_cnc_gantry_conduit_power_changed")
		)

	build_slab(
		c2_root,
		"CncSpindleSignBacking",
		Vector3(-6.40, 2.35, -20.60),
		Vector3(1.44, 1.94, 0.04),
		&"brushed_steel",
		false
	)
	spawn_signboard(
		"CNC LASER SPINDLE · CRYO & CLAMP LOCK",
		_cnc_gantry_conduit,
		Vector3(-6.40, 2.35, -20.54),
		0.0
	)

	# Raised CNC Indexing Chuck Plinth (Y in [0.00..0.55]) + Capacitor Socket (top Y=0.69 -> cube center Y=1.050m)
	build_slab(
		c2_root,
		"CncIndexingChuckPlinth",
		Vector3(0.0, 0.275, -25.40),
		Vector3(2.10, 0.55, 2.10),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"CncIndexingChuckGoldBevel",
		Vector3(0.0, 0.515, -25.40),
		Vector3(2.16, 0.04, 2.16),
		&"old_gold",
		false
	)
	_cnc_cube_socket = spawn_pedestal_pad(&"capacitor_socket", false, CNC_CHUCK_POS)

	# Rotatable 45-Degree Optical Prism (-135.0 deg -> +45 deg per [E] press -> -90.0 deg firing +X East)
	_cnc_prism = spawn_laser_node(&"prism", Vector3(0.0, 0.0, -32.40), -135.0, false, 0.0)
	if is_instance_valid(_cnc_prism) and ("beam_height" in _cnc_prism):
		_cnc_prism.set(&"beam_height", CNC_BEAM_HEIGHT_M)

	# Foundry Blast-Door Optical Receiver at (5.60, 0.0, -32.40) facing West (+90.0 deg)
	_cnc_receiver = spawn_laser_node(&"receiver", Vector3(5.60, 0.0, -32.40), 90.0, false, 0.0)
	if is_instance_valid(_cnc_receiver) and ("beam_height" in _cnc_receiver):
		_cnc_receiver.set(&"beam_height", CNC_BEAM_HEIGHT_M)

	var foundry_door_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(5.60, 0.03, -32.40),
		Vector3(5.60, 0.03, -38.25),
		Vector3(1.50, 0.03, -38.25),
		Vector3(1.50, 1.45, -38.38),
	])
	_cnc_door_conduit = spawn_conduit_line(
		foundry_door_waypoints,
		[_cnc_receiver],
		[_c2_foundry_door],
		&"LATCH_ONCE"
	)
	if is_instance_valid(_cnc_door_conduit) and _cnc_door_conduit.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_cnc_door_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_cnc_door_conduit_power_changed")
		)

	spawn_signboard(
		"BIDC CNC BAY · MULTI-AXIS INTERLOCK",
		_cnc_door_conduit,
		Vector3(3.30, 2.25, -38.35),
		0.0
	)

	# 5. Shadowless Chamber 2 Lighting
	spawn_chamber_light(c2_root, Vector3(0.0, 6.60, -17.50), COL_CLEAN_INDUSTRIAL, 1.65, 18.0)
	spawn_chamber_light(c2_root, Vector3(-4.80, 6.60, -25.40), COL_WARM_HALIDE, 1.80, 18.0)
	spawn_chamber_light(c2_root, Vector3(5.20, 6.60, -25.40), COL_CLEAN_INDUSTRIAL, 1.75, 18.0)
	spawn_chamber_light(c2_root, Vector3(0.0, 6.60, -33.20), COL_WARM_HALIDE, 1.75, 18.0)
	spawn_chamber_light(c2_root, Vector3(6.40, 6.60, -33.20), COL_CLEAN_INDUSTRIAL, 1.60, 16.0)


func _build_c2_cnc_architecture(c2_root: Node3D) -> void:
	# Overhead 5-Axis CNC Bridge Frame spanning X in [-6.80 .. +6.80] at Z = -25.40 & Z = -20.80
	build_slab(
		c2_root,
		"CncPortalColumnWestSouth",
		Vector3(-6.40, 2.80, -20.90),
		Vector3(0.56, 5.60, 0.56),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"CncPortalColumnEastSouth",
		Vector3(6.40, 2.80, -20.90),
		Vector3(0.56, 5.60, 0.56),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"CncPortalColumnEastNorth",
		Vector3(6.40, 2.80, -29.90),
		Vector3(0.56, 5.60, 0.56),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"CncPortalColumnWestNorth",
		Vector3(-6.40, 2.80, -29.90),
		Vector3(0.56, 5.60, 0.56),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"CncSideRailWest",
		Vector3(-6.40, 5.45, -25.40),
		Vector3(0.48, 0.42, 9.56),
		&"old_gold",
		false
	)
	build_slab(
		c2_root,
		"CncSideRailEast",
		Vector3(6.40, 5.45, -25.40),
		Vector3(0.48, 0.42, 9.56),
		&"old_gold",
		false
	)
	build_slab(
		c2_root,
		"CncBridgeCrossbeamCenter",
		Vector3(0.0, 5.82, -25.40),
		Vector3(13.36, 0.48, 0.64),
		&"brushed_steel",
		false
	)
	# Overhead Spindle Drop Housing anchoring _cnc_rail_clamp at (-6.40, 3.85, -25.40) (Y in [4.25..5.66])
	build_slab(
		c2_root,
		"CncSpindleClampMount",
		Vector3(-6.40, 4.95, -25.40),
		Vector3(0.72, 1.40, 0.72),
		&"brushed_steel",
		false
	)

	# Non-Coplanar Optical Floor Calibration Strips (Y = 0.008, no collider)
	build_slab(
		c2_root,
		"CncOpticalFloorTrackEastWest",
		Vector3(-3.20, 0.008, -25.40),
		Vector3(6.20, 0.016, 0.24),
		&"hazard_stripe",
		false
	)
	build_slab(
		c2_root,
		"CncOpticalFloorTrackNorthSouth",
		Vector3(0.0, 0.008, -28.90),
		Vector3(0.24, 0.016, 6.80),
		&"hazard_stripe",
		false
	)
	build_slab(
		c2_root,
		"CncOpticalFloorTrackReceiver",
		Vector3(2.80, 0.008, -32.40),
		Vector3(5.40, 0.016, 0.24),
		&"hazard_stripe",
		false
	)

	# South Cube Staging Pedestal for Checkpoint Reload Safety
	build_slab(
		c2_root,
		"C2CubeStagingBench",
		Vector3(4.20, 0.30, -15.80),
		Vector3(1.40, 0.60, 1.40),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"C2CubeStagingTrim",
		Vector3(4.20, 0.608, -15.80),
		Vector3(1.24, 0.016, 1.24),
		&"old_gold",
		false
	)

	# East Wall 5-Axis CNC Tool-Changer Cabinets & Coolant Manifolds
	var cab_zs: Array[float] = [-19.20, -25.40, -31.60]
	for c_idx: int in range(cab_zs.size()):
		var cz: float = cab_zs[c_idx]
		build_slab(
			c2_root,
			"CncToolChangerCabinet_%02d" % c_idx,
			Vector3(11.10, 1.35, cz),
			Vector3(1.40, 2.70, 3.20),
			&"dark_ceiling",
			true
		)
		build_slab(
			c2_root,
			"CncToolChangerHeader_%02d" % c_idx,
			Vector3(11.08, 2.62, cz),
			Vector3(1.46, 0.14, 3.26),
			&"old_gold",
			false
		)
		build_slab(
			c2_root,
			"CncToolChangerGlass_%02d" % c_idx,
			Vector3(10.38, 1.42, cz),
			Vector3(0.04, 1.50, 2.50),
			&"safety_glass",
			false
		)


# ==============================================================================
# Chamber 3 — BIDC High-Bay Foundry (EXACT 34m x 38m x 11m, Z in [-76.80 .. -38.80])
# ==============================================================================

func _build_chamber_3_bidc_foundry() -> void:
	var c3_root: Node3D = build_sealed_chamber(
		"Chamber3_BidcFoundry",
		Vector3(0.0, 0.0, -57.80),
		Vector3(34.0, 11.00, 38.0),
		&"concrete",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": true,
			"east": {
				"width": 22.0,
				"height": 3.40,
				"offset": 0.0,
				"sill_y": 5.80,
				"wall_mat": &"concrete",
				"trim_mat": &"old_gold",
			},
		}
	)

	# 1. North Exit Airlock Wall Band (-> L10, Z in [-77.20 .. -76.80], locked until siege cleared)
	mount_flush_airlock_elevator(
		c3_root,
		Vector3(0.0, 0.0, -77.00),
		34.80,
		11.00,
		0.0,
		&"L10",
		false,
		&"concrete"
	)
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, false)

	build_slab(
		c3_root,
		"C3NorthAirlockThresholdFloor",
		Vector3(0.0, -0.25, -76.95),
		Vector3(1.90, 0.50, 0.30),
		&"concrete",
		true
	)
	build_slab(
		c3_root,
		"C3NorthAirlockCeilingCap",
		Vector3(0.0, 11.20, -77.00),
		Vector3(34.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 2. Checkpoint
	register_checkpoint(
		&"cp_bidc_foundry",
		Vector3(0.0, 0.10, -41.20),
		0.0,
		Vector3(6.0, 3.5, 4.0)
	)

	# 3. Rain-Streaked East Clerestory Vista (22.0m x 3.40m at X=17.20, Y=7.50, Z=-57.80)
	var vista_built: bool = false
	if ResourceLoader.exists(PATH_VISTA_BUILDER):
		var vista_res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
		if is_instance_valid(vista_res) and vista_res.has_method(&"build_rain_window_vista"):
			var built_vista: Variant = vista_res.call(
				&"build_rain_window_vista",
				c3_root,
				Vector3(17.20, 7.50, -57.80),
				Vector2(22.0, 3.40),
				Vector3.RIGHT,
				&"engineering_mall"
			)
			if is_instance_valid(built_vista) and built_vista is Node3D:
				_enforce_shadowless_local_lights(built_vista as Node3D)
				vista_built = true
	if not vista_built:
		build_slab(
			c3_root,
			"FallbackClerestorySafetyGlass",
			Vector3(17.20, 7.50, -57.80),
			Vector3(0.08, 3.40, 22.0),
			&"safety_glass",
			true
		)

	# 4. High-Bay Bridge Cranes, Wall Pilasters & Central Heavy Armor-Jig Island
	_build_c3_foundry_architecture(c3_root)

	# 5. 3D Marcus "Torque" Kowski & Indoor Drivable Turbo-Gator
	build_slab(
		c3_root,
		"TorqueWeldingRigCart",
		Vector3(-7.75, 0.52, -42.30),
		Vector3(1.10, 1.04, 1.50),
		&"brushed_steel",
		true
	)
	build_slab(
		c3_root,
		"TorqueShieldingGasTanks",
		Vector3(-8.15, 0.72, -43.35),
		Vector3(0.42, 1.44, 0.68),
		&"copper_faraday",
		true
	)
	_torque_ally = spawn_story_ally(&"torque_kowski", Vector3(-6.40, 0.0, -42.80), -135.0)
	_configure_high_bay_ally_visibility(_torque_ally, 85.0)

	_unlock_foundry_turbo_gator()
	_foundry_gator = spawn_stage_vehicle(&"turbo_gator", Vector3(3.60, 0.18, -44.20), 180.0)
	if is_instance_valid(_foundry_gator) and ("is_locked" in _foundry_gator):
		_foundry_gator.set(&"is_locked", false)

	# Perimeter Destructible Cover Barricades (strictly outside wide driving lanes!)
	spawn_destructible_prop(&"barricade", Vector3(-14.80, 0.0, -45.50), 18.0)
	spawn_destructible_prop(&"barricade", Vector3(14.80, 0.0, -45.50), -18.0)
	spawn_destructible_prop(&"barricade", Vector3(-14.80, 0.0, -70.20), -15.0)
	spawn_destructible_prop(&"barricade", Vector3(14.80, 0.0, -70.20), 15.0)

	# 6. Foundry Siege Trigger Volume
	create_trigger_volume(
		"BidcFoundrySiegeTrigger",
		Vector3(0.0, 2.00, -42.40),
		Vector3(18.0, 4.00, 5.20),
		Callable(self, &"_on_foundry_entered"),
		true
	)

	# 7. Shadowless High-Bay Foundry Lighting
	spawn_chamber_light(c3_root, Vector3(0.0, 9.20, -43.50), COL_FOUNDRY_AMBER, 1.85, 24.0)
	spawn_chamber_light(c3_root, Vector3(-11.00, 9.20, -51.50), COL_WARM_HALIDE, 1.90, 25.0)
	spawn_chamber_light(c3_root, Vector3(11.00, 9.20, -51.50), COL_STORM_RIM, 1.85, 25.0)
	spawn_chamber_light(c3_root, Vector3(0.0, 8.80, -57.80), COL_FOUNDRY_AMBER, 2.10, 26.0)
	spawn_chamber_light(c3_root, Vector3(-11.00, 9.20, -65.50), COL_WARM_HALIDE, 1.90, 25.0)
	spawn_chamber_light(c3_root, Vector3(11.00, 9.20, -65.50), COL_STORM_RIM, 1.85, 25.0)
	spawn_chamber_light(c3_root, Vector3(0.0, 9.20, -72.80), COL_FOUNDRY_AMBER, 1.85, 24.0)


func _build_c3_foundry_architecture(c3_root: Node3D) -> void:
	# 1. Central 9.0m x 1.35m x 8.0m Heavy Armor-Jig Island at (0.0, 0.675, -57.80)
	# Surrounded by 11.9m-15.0m unobstructed concrete driving lanes on all 4 sides!
	build_slab(
		c3_root,
		"CentralArmorJigIsland",
		Vector3(0.0, 0.675, -57.80),
		Vector3(9.00, 1.35, 8.00),
		&"brushed_steel",
		true
	)
	build_slab(
		c3_root,
		"ArmorJigHazardCollarSouth",
		Vector3(0.0, 1.26, -53.76),
		Vector3(9.08, 0.18, 0.08),
		&"hazard_stripe",
		false
	)
	build_slab(
		c3_root,
		"ArmorJigHazardCollarNorth",
		Vector3(0.0, 1.26, -61.84),
		Vector3(9.08, 0.18, 0.08),
		&"hazard_stripe",
		false
	)
	build_slab(
		c3_root,
		"ArmorJigHazardCollarWest",
		Vector3(-4.54, 1.26, -57.80),
		Vector3(0.08, 0.18, 8.08),
		&"hazard_stripe",
		false
	)
	build_slab(
		c3_root,
		"ArmorJigHazardCollarEast",
		Vector3(4.54, 1.26, -57.80),
		Vector3(0.08, 0.18, 8.08),
		&"hazard_stripe",
		false
	)

	# Torque's Counter-Singularity Breaker Assembly Mounted Atop the Central Jig (Y >= 1.35m)
	build_slab(
		c3_root,
		"CounterBreakerCradle",
		Vector3(0.0, 1.75, -57.80),
		Vector3(4.80, 0.80, 3.60),
		&"dark_ceiling",
		true
	)
	build_slab(
		c3_root,
		"CounterBreakerCopperCoilWest",
		Vector3(-1.55, 2.55, -57.80),
		Vector3(1.10, 1.20, 2.20),
		&"copper_faraday",
		true
	)
	build_slab(
		c3_root,
		"CounterBreakerCopperCoilEast",
		Vector3(1.55, 2.55, -57.80),
		Vector3(1.10, 1.20, 2.20),
		&"copper_faraday",
		true
	)
	build_slab(
		c3_root,
		"CounterBreakerGoldSpine",
		Vector3(0.0, 2.85, -57.80),
		Vector3(4.40, 0.44, 0.72),
		&"old_gold",
		false
	)

	# Non-Coplanar Vehicle Loop Markings on Y=0.000m Concrete Floor (Y=0.006m, no collider!)
	build_slab(
		c3_root,
		"FoundryDriveLaneWestLine",
		Vector3(-10.40, 0.006, -57.80),
		Vector3(0.22, 0.012, 26.00),
		&"hazard_stripe",
		false
	)
	build_slab(
		c3_root,
		"FoundryDriveLaneEastLine",
		Vector3(10.40, 0.006, -57.80),
		Vector3(0.22, 0.012, 26.00),
		&"hazard_stripe",
		false
	)
	build_slab(
		c3_root,
		"GatorStagingBayStripe",
		Vector3(3.60, 0.006, -44.20),
		Vector3(2.60, 0.012, 4.20),
		&"old_gold",
		false
	)

	# 2. Perimeter Wall Pilasters Outside Driving Lanes (X = +/- 16.72, clear of East Clerestory!)
	var pilaster_zs: Array[float] = [-42.50, -50.20, -57.80, -65.40, -73.10]
	for p_idx: int in range(pilaster_zs.size()):
		var pz: float = pilaster_zs[p_idx]
		build_slab(
			c3_root,
			"FoundryWestPilaster_%02d" % p_idx,
			Vector3(-16.72, 5.50, pz),
			Vector3(0.56, 11.00, 0.68),
			&"brushed_steel",
			true
		)
		# Under East Clerestory (Z in [-68.80..-46.80]), stop pilaster cleanly at sill_y = 5.80m!
		if pz >= -68.80 and pz <= -46.80:
			build_slab(
				c3_root,
				"FoundryEastLowerPilaster_%02d" % p_idx,
				Vector3(16.72, 2.90, pz),
				Vector3(0.56, 5.80, 0.68),
				&"brushed_steel",
				true
			)
		else:
			build_slab(
				c3_root,
				"FoundryEastFullPilaster_%02d" % p_idx,
				Vector3(16.72, 5.50, pz),
				Vector3(0.56, 11.00, 0.68),
				&"brushed_steel",
				true
			)

	# 3. High-Bay Overhead Bridge Crane Runways & Traversing Girders (Y = 9.50m .. 10.30m)
	build_slab(
		c3_root,
		"CraneRunwayWest",
		Vector3(-16.30, 9.58, -57.80),
		Vector3(0.52, 0.36, 37.20),
		&"brushed_steel",
		false
	)
	build_slab(
		c3_root,
		"CraneRunwayEast",
		Vector3(16.30, 9.58, -57.80),
		Vector3(0.52, 0.36, 37.20),
		&"brushed_steel",
		false
	)

	var bridge_crane_zs: Array[float] = [-49.60, -66.00]
	for cr_idx: int in range(bridge_crane_zs.size()):
		var cz: float = bridge_crane_zs[cr_idx]
		build_slab(
			c3_root,
			"BridgeCraneGirderSouth_%02d" % cr_idx,
			Vector3(0.0, 9.98, cz + 0.48),
			Vector3(32.80, 0.44, 0.36),
			&"old_gold",
			false
		)
		build_slab(
			c3_root,
			"BridgeCraneGirderNorth_%02d" % cr_idx,
			Vector3(0.0, 9.98, cz - 0.48),
			Vector3(32.80, 0.44, 0.36),
			&"old_gold",
			false
		)
		build_slab(
			c3_root,
			"BridgeCraneHazardBumper_%02d" % cr_idx,
			Vector3(0.0, 9.72, cz),
			Vector3(6.40, 0.14, 1.24),
			&"hazard_stripe",
			false
		)
		var trolley_x: float = -5.40 if cr_idx == 0 else 5.80
		build_slab(
			c3_root,
			"BridgeCraneHoistTrolley_%02d" % cr_idx,
			Vector3(trolley_x, 9.20, cz),
			Vector3(1.80, 0.72, 1.50),
			&"brushed_steel",
			false
		)
		build_slab(
			c3_root,
			"BridgeCraneCrucibleHook_%02d" % cr_idx,
			Vector3(trolley_x, 7.85, cz),
			Vector3(0.96, 1.20, 0.96),
			&"copper_faraday",
			false
		)


# ==============================================================================
# Conveyor Physics, CNC Indexing Chuck & Progression Event Handlers
# ==============================================================================

func _step_conveyor_belt_cubes(dt: float) -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var stage_basis: Basis = global_transform.basis if global_transform.basis.is_finite() else Basis.IDENTITY
	var belt_dir_world: Vector3 = (stage_basis * Vector3.RIGHT).normalized()
	var z_axis_world: Vector3 = (stage_basis * Vector3.BACK).normalized()

	var cubes: Array[Node] = tree.get_nodes_in_group(&"faraday_cubes")
	for c_node: Node in cubes:
		if not (is_instance_valid(c_node) and c_node is RigidBody3D):
			continue
		var rb: RigidBody3D = c_node as RigidBody3D
		if not rb.is_inside_tree() or rb.freeze:
			continue
		if "_is_vaporizing" in rb and bool(rb.get(&"_is_vaporizing")):
			continue
		if rb.has_method(&"is_carried") and bool(rb.call(&"is_carried")):
			continue

		var local_pos: Vector3 = to_local(rb.global_position)
		if not local_pos.is_finite():
			continue
		if (
			local_pos.x < CONVEYOR_MIN_X_M
			or local_pos.x > CONVEYOR_MAX_X_M
			or absf(local_pos.z - CONVEYOR_Z_M) > 0.76
			or local_pos.y < 0.70
			or local_pos.y > 1.65
		):
			continue

		var cur_vel: Vector3 = rb.linear_velocity if rb.linear_velocity.is_finite() else Vector3.ZERO
		if local_pos.x < CONVEYOR_TRAY_X_M:
			rb.sleeping = false
			var z_err: float = CONVEYOR_Z_M - local_pos.z
			var target_horiz: Vector3 = (
				belt_dir_world * CONVEYOR_SPEED_MPS
				+ z_axis_world * clampf(z_err * 3.2, -1.2, 1.2)
			)
			var cur_horiz: Vector3 = Vector3(cur_vel.x, 0.0, cur_vel.z)
			var next_horiz: Vector3 = cur_horiz.move_toward(target_horiz, dt * 11.0)
			rb.linear_velocity = Vector3(next_horiz.x, cur_vel.y, next_horiz.z)
			if rb.angular_velocity.is_finite():
				rb.angular_velocity = rb.angular_velocity.lerp(Vector3.ZERO, clampf(dt * 8.0, 0.0, 1.0))
		else:
			var tray_horiz: Vector3 = Vector3(cur_vel.x, 0.0, cur_vel.z).move_toward(Vector3.ZERO, dt * 9.0)
			rb.linear_velocity = Vector3(tray_horiz.x, cur_vel.y, tray_horiz.z)
			if rb.angular_velocity.is_finite():
				rb.angular_velocity = rb.angular_velocity.lerp(Vector3.ZERO, clampf(dt * 10.0, 0.0, 1.0))


func _step_cnc_indexing_chuck(dt: float) -> void:
	if not (is_instance_valid(_cnc_cube_socket) and _cnc_cube_socket is Node3D):
		return

	var occ_cube: Node3D = null
	if _cnc_cube_socket.has_method(&"get_occupying_cube"):
		var raw_occ: Variant = _cnc_cube_socket.call(&"get_occupying_cube")
		if is_instance_valid(raw_occ) and raw_occ is Node3D:
			occ_cube = raw_occ as Node3D

	if occ_cube == null and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			for c_node: Node in tree.get_nodes_in_group(&"faraday_cubes"):
				if not (is_instance_valid(c_node) and c_node is Node3D):
					continue
				var cand: Node3D = c_node as Node3D
				if cand.has_method(&"is_carried") and bool(cand.call(&"is_carried")):
					continue
				var lp: Vector3 = to_local(cand.global_position)
				if lp.is_finite() and lp.distance_to(CNC_CUBE_CENTER_POS) <= 0.72:
					occ_cube = cand
					break

	if not (is_instance_valid(occ_cube) and occ_cube is Node3D):
		return
	if occ_cube.has_method(&"is_carried") and bool(occ_cube.call(&"is_carried")):
		return

	if is_instance_valid(occ_cube) and occ_cube is RigidBody3D:
		var rb_chuck: RigidBody3D = occ_cube as RigidBody3D
		if rb_chuck.angular_velocity.is_finite():
			rb_chuck.angular_velocity = rb_chuck.angular_velocity.lerp(Vector3.ZERO, clampf(dt * 14.0, 0.0, 1.0))

	# Smoothly index resting Refractor Cube to stage Basis.IDENTITY (yaw = 0.0 deg -> fires -Z North into Prism!)
	var target_basis: Basis = (
		global_transform.basis.orthonormalized()
		if (is_inside_tree() and global_transform.basis.is_finite())
		else Basis.IDENTITY
	)
	var cur_basis: Basis = (
		occ_cube.global_transform.basis.orthonormalized()
		if (occ_cube.is_inside_tree() and occ_cube.global_transform.basis.is_finite())
		else Basis.IDENTITY
	)
	var blend_t: float = clampf(dt * 10.0, 0.0, 1.0)
	var next_quat: Quaternion = cur_basis.get_rotation_quaternion().slerp(
		target_basis.get_rotation_quaternion(),
		blend_t
	)
	if occ_cube.is_inside_tree():
		occ_cube.global_transform = Transform3D(Basis(next_quat).orthonormalized(), occ_cube.global_position)
	else:
		occ_cube.transform = Transform3D(Basis.IDENTITY, occ_cube.position)


func _on_ordnance_bench_proximity_entered(_body: Node3D = null) -> void:
	_grant_l09_ordnance_unlocks(false)


func _on_ordnance_terminal_interacted(
	_terminal_id: StringName,
	_terminal_type: StringName,
	_actor: Node
) -> void:
	_grant_l09_ordnance_unlocks(false)


func _on_ordnance_terminal_hacked(
	_terminal_id: StringName,
	_terminal_type: StringName,
	_hack_id: StringName
) -> void:
	_grant_l09_ordnance_unlocks(false)


func _grant_l09_ordnance_unlocks(silent: bool) -> void:
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", SchemasScript.HACK_CAN_HIJACK)
		if gs.has_method(&"set_active_quickhack"):
			gs.call(&"set_active_quickhack", SchemasScript.HACK_CAN_HIJACK)
		if gs.has_method(&"unlock_grenade"):
			gs.call(&"unlock_grenade", SchemasScript.GRENADE_THERMITE)
		if "max_grenade_count" in gs:
			var next_max: int = maxi(4, int(gs.get(&"max_grenade_count")))
			gs.set(&"max_grenade_count", next_max)
			if "grenade_count" in gs:
				gs.set(&"grenade_count", next_max)
		if "active_grenade_id" in gs:
			gs.set(&"active_grenade_id", SchemasScript.GRENADE_THERMITE)

	if _ordnance_synced:
		return
	_ordnance_synced = true

	if not silent:
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M01_COMPLETE,
			"CyberDeck synced, Maya · CAN-Bus Hijack [Q] and Thermite charges [G] are live. Disrupt the belt fizzler or trip the Arc-Bridge divert switch to rescue that optical refractor cube.",
			6.5
		)
		if not _c1_door_latched:
			update_stage_objective(
				"Disrupt or divert the Conveyor Emancipation Gate, rescue the Refractor Cube, and latch the Optical Socket",
				Vector3(2.40, 1.30, CONVEYOR_Z_M)
			)


func _unlock_foundry_turbo_gator() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_vehicle"):
			gs.call(&"unlock_vehicle", SchemasScript.VEH_TURBO_GATOR)


func _on_c1_door_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _c1_door_latched:
		return
	_c1_door_latched = true
	broadcast_ally_radio(
		"MARCUS \"TORQUE\" KOWSKI",
		"Optical escape latch locked open! Grab that Refractor Cube back off the socket and bring it into the 5-Axis CNC Laser Bay · you will need its crystal core on the indexing chuck!",
		6.8
	)
	update_stage_objective(
		"Carry the Rescued Refractor Cube into the 5-Axis CNC Industrial Laser Bay",
		Vector3(0.0, 1.20, -14.80)
	)


func _on_cnc_bay_entered(_body: Node3D = null) -> void:
	if _witt_cnc_announced:
		return
	_witt_cnc_announced = true
	_grant_l09_ordnance_unlocks(true)
	broadcast_witt_line(
		&"witt_knoy_cnc",
		"Look up at the Knoy mezzanine glass, Maya · melt that cryo-slag block with Thermite or Plasma, pierce the overhead spindle clamp with your Lorentz Railgun, and seat the Refractor Cube on the center chuck.",
		7.2
	)
	if not _c2_door_latched:
		update_stage_objective(
			"Melt the Cryo-Lock, pierce the overhead Rail Clamp, seat the Refractor Cube on the Chuck, and align the Prism",
			CNC_CUBE_CENTER_POS
		)


func _on_cnc_gantry_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _cnc_spindle_unlocked_announced:
		return
	_cnc_spindle_unlocked_announced = true
	if not _c2_door_latched:
		broadcast_witt_line(
			SchemasScript.WITT_CUE_LANDMARK_TIP,
			"Class-IV CNC spindle laser is hot · seat your Refractor Cube on the raised center chuck and rotate the north prism 45 degrees East into the Foundry receiver.",
			6.2
		)


func _on_cnc_door_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _c2_door_latched:
		return
	_c2_door_latched = true
	broadcast_aurelius_pa(
		"AURELIUS MANUFACTURING ALERT · Multi-axis CNC laser interlock overridden · deploying Heavy Boiler-Hounds and HotBox Mortar support to BIDC High-Bay Foundry.",
		6.5,
		3
	)
	update_stage_objective(
		"Enter the BIDC High-Bay Foundry, link up with Torque Kowski, and clear the Foundry Siege",
		Vector3(0.0, 1.40, -42.80)
	)


func _ensure_refractor_cube_in_cnc_bay() -> void:
	var candidate_cube: Node3D = null
	for cube: Node3D in _tracked_cubes:
		if not (is_instance_valid(cube) and cube is Node3D):
			continue
		var cvar: StringName = StringName(str(cube.get(&"cube_variant"))) if ("cube_variant" in cube) else &""
		if cvar != &"refractor":
			continue
		var lp: Vector3 = to_local(cube.global_position) if (is_inside_tree() and cube.is_inside_tree()) else cube.position
		if lp.z <= -12.40 and lp.z >= -38.40:
			return
		candidate_cube = cube

	if is_instance_valid(candidate_cube) and candidate_cube is Node3D:
		var stage_pos: Vector3 = Vector3(4.20, 1.10, -15.80)
		if is_inside_tree() and candidate_cube.is_inside_tree():
			candidate_cube.global_position = to_global(stage_pos)
		else:
			candidate_cube.position = stage_pos
		if is_instance_valid(candidate_cube) and candidate_cube is RigidBody3D:
			var rb: RigidBody3D = candidate_cube as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
		return

	spawn_faraday_cube(&"refractor", Vector3(4.20, 1.10, -15.80))


func _configure_high_bay_ally_visibility(ally: Node3D, min_range_m: float) -> void:
	if not (is_instance_valid(ally) and ally is Node3D):
		return
	if "is_underground" in ally:
		ally.set(&"is_underground", false)
	var stack: Array[Node] = [ally]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not (is_instance_valid(cur) and cur is Node):
			continue
		if is_instance_valid(cur) and cur is GeometryInstance3D:
			if not (is_instance_valid(cur) and cur is Label3D):
				var gi: GeometryInstance3D = cur as GeometryInstance3D
				if gi.visibility_range_end > 0.0 and gi.visibility_range_end < min_range_m:
					gi.visibility_range_end = min_range_m
		for child: Node in cur.get_children():
			if is_instance_valid(child) and child is Node:
				stack.append(child)


func _on_foundry_entered(_body: Node3D = null) -> void:
	_grant_l09_ordnance_unlocks(true)
	_unlock_foundry_turbo_gator()
	_start_foundry_siege(false)


func _start_foundry_siege(silent: bool = false) -> void:
	if _foundry_siege_started:
		return
	_foundry_siege_started = true

	var siege_specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_BOILER_HOUND,
			"pos": Vector3(-10.40, 0.15, -59.00),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_BOILER_HOUND,
			"pos": Vector3(10.40, 0.15, -59.00),
			"yaw_deg": 180.0,
		},
		{
			"type": &"enemy_mortar",
			"pos": Vector3(0.0, 0.15, -70.60),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(-8.80, 0.15, -51.40),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(8.80, 0.15, -51.40),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(0.0, 0.15, -66.20),
			"yaw_deg": 180.0,
		},
	]
	_foundry_siege_enemies = spawn_enemy_wave(
		&"l09_foundry_siege",
		siege_specs,
		Callable(self, &"_on_foundry_siege_cleared")
	)

	if not silent and not _foundry_siege_cleared:
		broadcast_ally_radio(
			"MARCUS \"TORQUE\" KOWSKI",
			"AURELIUS dropped Boiler-Hounds and a HotBox Mortar across the high-bay floor! Hop in my souped-up Turbo-Gator [F] or hit those mechs with CAN-Bus Hijack [Q] and Thermite [G]!",
			7.2
		)
		update_stage_objective(
			"Eliminate the BIDC Foundry Siege (2 Boiler-Hounds · 1 Mortar · 3 Star-Stalkers)",
			Vector3(0.0, 1.50, -59.00)
		)


func _on_foundry_siege_cleared() -> void:
	if _foundry_siege_cleared:
		return
	_foundry_siege_cleared = true

	_last_triggered_cutscene_id = &"cs_09_torque_foundry_pact"
	set_meta(&"triggered_cutscene_id", &"cs_09_torque_foundry_pact")
	trigger_stage_cutscene(&"cs_09_torque_foundry_pact")

	broadcast_aurelius_pa(
		"AURELIUS FOUNDRY BREACH · CAN-Bus Hijack detected on high-bay cranes and Thermite charges requisitioned without faculty approval · sealing Knoy motor pool.",
		6.8,
		2
	)
	broadcast_ally_radio(
		"MARCUS \"TORQUE\" KOWSKI",
		"Foundry floor is ours, Boilermaker! Counter-singularity breaker coils are welded · take the North Foundry Airlock to the Memorial Union Spire and lock in Sable's 99.9 FM carrier wave!",
		7.4
	)

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	update_stage_objective(
		"Board the North BIDC Foundry Airlock to the Purdue Memorial Union (L10)",
		Vector3(0.0, 1.40, -76.20)
	)


# ==============================================================================
# Deterministic Automated Test Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()
	_grant_l09_ordnance_unlocks(true)
	_unlock_foundry_turbo_gator()
	_start_foundry_siege(true)

	if is_instance_valid(_cnc_prism) and _cnc_prism is Node3D:
		_cnc_prism.rotation.y = deg_to_rad(-90.0)
		if "_base_yaw_rad" in _cnc_prism:
			_cnc_prism.set(&"_base_yaw_rad", 0.0)
		if "_oscillate_offset_rad" in _cnc_prism:
			_cnc_prism.set(&"_oscillate_offset_rad", 0.0)
		if _cnc_prism.has_method(&"_sync_prism_yoke_transform"):
			_cnc_prism.call(&"_sync_prism_yoke_transform")

	if is_instance_valid(_cnc_emitter) and _cnc_emitter is Node3D:
		set_puzzle_target_powered(_cnc_emitter, true)
		if _cnc_emitter.has_method(&"trace_beams_step"):
			_cnc_emitter.call(&"trace_beams_step", 0.05)

	var base_ok: bool = super.solve_for_automated_test()

	if is_instance_valid(_c1_conveyor_fizzler) and _c1_conveyor_fizzler is Node3D:
		set_puzzle_target_powered(_c1_conveyor_fizzler, false)
	if is_instance_valid(_c1_cnc_door) and _c1_cnc_door is Node3D:
		set_puzzle_target_powered(_c1_cnc_door, true)
	if is_instance_valid(_c2_foundry_door) and _c2_foundry_door is Node3D:
		set_puzzle_target_powered(_c2_foundry_door, true)

	if not _foundry_siege_cleared:
		_on_foundry_siege_cleared()

	if not (is_instance_valid(exit_airlock) and exit_airlock is Node3D):
		return false
	set_puzzle_target_powered(exit_airlock, true)

	var airlock_open: bool = false
	if exit_airlock.has_method(&"is_unlocked"):
		airlock_open = bool(exit_airlock.call(&"is_unlocked"))
	elif exit_airlock.has_method(&"is_powered"):
		airlock_open = bool(exit_airlock.call(&"is_powered"))

	return base_ok and airlock_open
