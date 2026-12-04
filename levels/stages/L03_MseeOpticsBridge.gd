class_name L03_MseeOpticsBridge
extends "res://levels/CampaignStageBase.gd"
## Level L03: "Coherent Light" — ACT I · MSEE Optics Lab & Northwestern Skybridge.
## Three-chamber architectural & systemic optical puzzle-combat stage:
##   - Chamber 1: MSEE Cleanroom Optics Bench (2-prism coplanar LaserRelayPuzzle + Prof. Witt booth)
##   - Chamber 2: The Dielectric Glass Chasm (Refractor FaradayCube + selective PhaseFieldGates + hard-light bridge)
##   - Chamber 3: The MSEE Glass Skybridge Over Northwestern Ave (world-reveal vista + ambush + combat laser sweep)

const StageVistaBuilderScript = preload("res://levels/components/StageVistaBuilder.gd")

const LASER_BEAM_HEIGHT_M: float = 1.05
const DETENT_STEP_RAD: float = PI * 0.25

# Chamber 1 puzzle & bulkhead references
var _c1_audio_log: Node3D = null
var _c1_emitter: Node3D = null
var _c1_prism_a: Node3D = null
var _c1_prism_b: Node3D = null
var _c1_receiver: Node3D = null
var _c1_to_c2_door: Node3D = null
var _c1_conduit: Node3D = null

# Chamber 2 puzzle, barrier, bridge & bulkhead references
var _c2_west_crimson: Node3D = null
var _c2_center_portal_gate: Node3D = null
var _c2_east_dronescreen: Node3D = null
var _c2_hardlight_bridge: Node3D = null
var _c2_emitter: Node3D = null
var _c2_socket_pad: Node3D = null
var _c2_refractor_cube: Node3D = null
var _c2_cube_dispenser: Node3D = null
var _c2_west_relay_prism: Node3D = null
var _c2_east_target_prism: Node3D = null
var _c2_receiver: Node3D = null
var _c2_to_c3_door: Node3D = null
var _c2_latch_conduit: Node3D = null
var _c2_portal_drop_conduit: Node3D = null

# Chamber 3 puzzle, ambush & airlock references
var _c3_emitter: Node3D = null
var _c3_prism: Node3D = null
var _c3_receiver: Node3D = null
var _c3_conduit: Node3D = null

var _c1_solved_announced: bool = false
var _c2_solved_announced: bool = false
var _c3_ambush_triggered: bool = false
var _c3_ambush_cleared: bool = false
var _c3_exit_announced: bool = false


func _init() -> void:
	_configure_stage_identity()


func _ready() -> void:
	_configure_stage_identity()
	super._ready()
	set_physics_process(true)


func _exit_tree() -> void:
	_c1_audio_log = null
	_c1_emitter = null
	_c1_prism_a = null
	_c1_prism_b = null
	_c1_receiver = null
	_c1_to_c2_door = null
	_c1_conduit = null
	_c2_west_crimson = null
	_c2_center_portal_gate = null
	_c2_east_dronescreen = null
	_c2_hardlight_bridge = null
	_c2_emitter = null
	_c2_socket_pad = null
	_c2_refractor_cube = null
	_c2_cube_dispenser = null
	_c2_west_relay_prism = null
	_c2_east_target_prism = null
	_c2_receiver = null
	_c2_to_c3_door = null
	_c2_latch_conduit = null
	_c2_portal_drop_conduit = null
	_c3_emitter = null
	_c3_prism = null
	_c3_receiver = null
	_c3_conduit = null
	super._exit_tree()


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	if not _c1_solved_announced:
		update_stage_objective(
			"ALIGN MSEE CLEANROOM LASER RELAY · UNLOCK NORTH BULKHEAD",
			Vector3(-3.50, 1.20, -16.00)
		)


func _configure_stage_identity() -> void:
	level_id = &"L03"
	level_index = 3
	stage_title = "Coherent Light"
	stage_subtitle = "ACT I · MSEE OPTICS LAB & NORTHWESTERN SKYBRIDGE"
	is_outdoor_stage = false


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not is_inside_tree():
		return
	_assist_c2_socket_refractor_yaw(delta)


# ==============================================================================
# Stage Construction Spine (z in [+0.40 .. -91.40], 0.00mm Flush Seams)
# ==============================================================================

func _build_stage() -> void:
	_configure_stage_identity()
	_c1_solved_announced = false
	_c2_solved_announced = false
	_c3_ambush_triggered = false
	_c3_ambush_cleared = false
	_c3_exit_announced = false

	var geom: Node3D = get_geometry_root()
	_build_south_entry_airlock(geom)
	_build_chamber_1_cleanroom_optics(geom)
	_build_chamber_2_dielectric_chasm(geom)
	_build_chamber_3_northwestern_skybridge(geom)
	_build_stage_lighting_and_atmosphere()


func _build_south_entry_airlock(geom: Node3D) -> void:
	# South Entry Airlock spanning z in [0.00, +0.40] facing North (-Z) into Chamber 1
	mount_flush_airlock_elevator(
		geom,
		Vector3(0.0, 0.0, 0.20),
		18.80,
		5.60,
		180.0,
		&"L02",
		true,
		&"cleanroom_wall"
	)
	build_slab(
		geom,
		"EntryThresholdFloor",
		Vector3(0.0, -0.25, 0.20),
		Vector3(18.80, 0.50, 0.40),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		geom,
		"EntryThresholdCeiling",
		Vector3(0.0, 5.80, 0.20),
		Vector3(18.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)
	register_checkpoint(&"spawn", Vector3(0.0, 0.0, -2.50), 0.0, Vector3(4.0, 3.0, 4.0))


# ==============================================================================
# Chamber 1: MSEE Cleanroom Optics Bench (z in [-22.00, 0.00])
# ==============================================================================

func _build_chamber_1_cleanroom_optics(geom: Node3D) -> void:
	var c1_root: Node3D = build_sealed_chamber(
		"Chamber1_CleanroomOptics",
		Vector3(0.0, 0.0, -11.00),
		Vector3(18.0, 5.60, 22.0),
		&"cleanroom_epoxy",
		&"cleanroom_wall",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	_build_c1_cleanroom_detailing(c1_root)

	# Elevated Prof. Witt Cleanroom Observation Booth along East Wall
	build_slab(
		c1_root,
		"WittBoothSupportPlinth",
		Vector3(7.26, 1.03, -11.00),
		Vector3(3.48, 2.06, 6.68),
		&"cleanroom_wall",
		true
	)
	build_slab(
		c1_root,
		"WittBoothPlinthGoldBand",
		Vector3(5.50, 2.02, -11.00),
		Vector3(0.06, 0.08, 6.72),
		&"old_gold",
		false
	)
	build_slab(
		c1_root,
		"WittBoothPlinthBaseTrim",
		Vector3(5.50, 0.08, -11.00),
		Vector3(0.06, 0.16, 6.72),
		&"brushed_steel",
		false
	)
	build_observation_booth(
		"WittOpticsBooth",
		Vector3(7.26, 2.20, -11.00),
		Vector3(6.40, 2.80, 3.20),
		-90.0,
		true,
		&"witt_msee_optics"
	)

	# West Wall Loadout & Lore Alcove (Coil-Nailer guarantee + Brightspace Audio Log)
	spawn_workbench(Vector3(-7.20, 0.00, -5.50), -90.0, &"coil_nailer_2k1")
	build_slab(
		c1_root,
		"CleanroomLoreDesk",
		Vector3(-7.20, 0.45, -9.20),
		Vector3(1.20, 0.90, 1.80),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"CleanroomLoreDeskTopTrim",
		Vector3(-7.20, 0.905, -9.20),
		Vector3(1.24, 0.03, 1.84),
		&"old_gold",
		false
	)
	_c1_audio_log = spawn_audio_log(&"LOG_BS_04", Vector3(-7.20, 0.92, -9.20), -90.0)
	if is_instance_valid(_c1_audio_log) and _c1_audio_log is Node3D:
		_c1_audio_log.set_meta(&"stage_log_alias", &"log_03_msee_optics")
		if _c1_audio_log.has_method(&"configure"):
			_c1_audio_log.call(
				&"configure",
				&"LOG_BS_04",
				"ECE-41400 · MSEE Cleanroom Photonics — Coherent_Relay_03.wav",
				"Sealed behind yellow UV cleanroom glass in MSEE Bay 03 while AURELIUS reroutes our Class-100 laser benches into the Northwestern Skybridge containment grid. Keep clear of the 1.05-meter beam plane — one 22 DPS coherent sweep melts straight through a Valkyrie phase shield, and the delivery bots rolling down Northwestern Ave just had tungsten flechette hoppers welded onto their chassis!"
			)

	# Chamber 1 Intro Trigger (z = -4.80)
	create_trigger_volume(
		"Chamber1_IntroTrigger",
		Vector3(0.0, 1.60, -4.80),
		Vector3(16.0, 3.20, 2.20),
		Callable(self, &"_on_c1_intro_triggered"),
		true
	)

	# Coplanar 4-node LaserRelayPuzzle (all nodes at y = 0.00m, optical plane y = 1.05m)
	_c1_emitter = _spawn_optics_laser_node(&"emitter", Vector3(-4.50, 0.00, -7.00), -90.0)
	_c1_prism_a = _spawn_optics_laser_node(&"prism", Vector3(3.50, 0.00, -7.00), -90.0)
	_c1_prism_b = _spawn_optics_laser_node(&"prism", Vector3(3.50, 0.00, -16.00), 45.0)
	_c1_receiver = _spawn_optics_laser_node(&"receiver", Vector3(-3.50, 0.00, -16.00), -90.0)

	# Doorway 1 -> 2 spanning z in [-22.40, -22.00]
	_c1_to_c2_door = mount_flush_boiler_door(
		geom,
		Vector3(0.0, 0.0, -22.20),
		18.80,
		5.60,
		0.0,
		&"l03_c1_to_c2_door",
		"DIELECTRIC CHASM · SECTOR 02",
		true,
		&"cleanroom_wall"
	)
	_lock_door_quickhack(_c1_to_c2_door)

	build_slab(
		geom,
		"Doorway1To2Floor",
		Vector3(0.0, -0.25, -22.20),
		Vector3(18.80, 0.50, 0.40),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		geom,
		"Doorway1To2Ceiling",
		Vector3(0.0, 5.80, -22.20),
		Vector3(18.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	var c1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-3.50, 0.02, -16.00),
		Vector3(-3.50, 0.02, -21.95),
		Vector3(-1.48, 0.02, -21.95),
		Vector3(-1.48, 1.45, -21.95),
	])
	_c1_conduit = spawn_conduit_line(c1_waypoints, [_c1_receiver], [_c1_to_c2_door], &"AND")
	_track_and_connect_signal(
		_c1_conduit,
		&"conduit_power_changed",
		Callable(self, &"_on_c1_conduit_power_changed")
	)
	spawn_signboard(
		"MSEE PHOTONICS · COHERENT RELAY",
		_c1_conduit,
		Vector3(-2.45, 1.95, -21.94),
		0.0
	)


func _build_c1_cleanroom_detailing(c1_root: Node3D) -> void:
	# Purdue Old Gold & Brushed Steel cleanroom wainscoting along West and East walls
	build_slab(
		c1_root,
		"WestWallWainscotSteel",
		Vector3(-8.97, 0.55, -11.00),
		Vector3(0.04, 1.10, 21.80),
		&"brushed_steel",
		false
	)
	build_slab(
		c1_root,
		"WestWallGoldChairRail",
		Vector3(-8.96, 1.13, -11.00),
		Vector3(0.05, 0.06, 21.80),
		&"old_gold",
		false
	)
	build_slab(
		c1_root,
		"EastWallGoldChairRailSouth",
		Vector3(8.96, 1.13, -3.60),
		Vector3(0.05, 0.06, 6.80),
		&"old_gold",
		false
	)
	build_slab(
		c1_root,
		"EastWallGoldChairRailNorth",
		Vector3(8.96, 1.13, -18.20),
		Vector3(0.05, 0.06, 7.20),
		&"old_gold",
		false
	)

	# East wall optical beam-stop target plate at (8.94, 1.05, -7.00) catching initial Prism A beam
	build_slab(
		c1_root,
		"EastWallBeamStopBacking",
		Vector3(8.96, 1.05, -7.00),
		Vector3(0.06, 0.76, 0.76),
		&"brushed_steel",
		false
	)
	build_slab(
		c1_root,
		"EastWallBeamStopTargetPlate",
		Vector3(8.94, 1.05, -7.00),
		Vector3(0.04, 0.48, 0.48),
		&"copper_faraday",
		false
	)

	# Flush optical bench floor inlays tracing the solved relay path (non-colliding, 12mm proud)
	build_slab(
		c1_root,
		"OpticsTrackFloorEastWestSouth",
		Vector3(-0.50, 0.006, -7.00),
		Vector3(8.20, 0.012, 0.24),
		&"brushed_steel",
		false
	)
	build_slab(
		c1_root,
		"OpticsTrackFloorNorthSouth",
		Vector3(3.50, 0.006, -11.50),
		Vector3(0.24, 0.012, 9.20),
		&"brushed_steel",
		false
	)
	build_slab(
		c1_root,
		"OpticsTrackFloorEastWestNorth",
		Vector3(0.00, 0.006, -16.00),
		Vector3(7.20, 0.012, 0.24),
		&"brushed_steel",
		false
	)

	# Non-blocking cleanroom laminar-flow equipment cabinets along far perimeter corners
	build_slab(
		c1_root,
		"CleanroomCabinetNW",
		Vector3(-8.25, 1.25, -19.20),
		Vector3(1.30, 2.50, 2.80),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"CleanroomCabinetNE",
		Vector3(8.25, 1.25, -19.20),
		Vector3(1.30, 2.50, 2.80),
		&"brushed_steel",
		true
	)
	build_slab(
		c1_root,
		"CleanroomCabinetSE",
		Vector3(8.25, 1.25, -2.60),
		Vector3(1.30, 2.50, 2.40),
		&"brushed_steel",
		true
	)

	# Ceiling HEPA laminar-flow light-troffer trims
	var troffer_zs: Array[float] = [-4.50, -11.00, -17.50]
	var troffer_xs: Array[float] = [-4.40, 4.40]
	for tz_idx: int in range(troffer_zs.size()):
		var tz: float = troffer_zs[tz_idx]
		for tx_idx: int in range(troffer_xs.size()):
			var tx: float = troffer_xs[tx_idx]
			build_slab(
				c1_root,
				"HepaTrofferFrame_%d_%d" % [tz_idx, tx_idx],
				Vector3(tx, 5.56, tz),
				Vector3(2.40, 0.08, 1.20),
				&"brushed_steel",
				false
			)
			build_slab(
				c1_root,
				"HepaTrofferGoldTrim_%d_%d" % [tz_idx, tx_idx],
				Vector3(tx, 5.51, tz),
				Vector3(2.10, 0.02, 0.90),
				&"old_gold",
				false
			)


# ==============================================================================
# Chamber 2: The Dielectric Glass Chasm (z in [-50.40, -22.40])
# ==============================================================================

func _build_chamber_2_dielectric_chasm(geom: Node3D) -> void:
	var c2_root: Node3D = Node3D.new()
	c2_root.name = "Chamber2_DielectricChasm"
	geom.add_child(c2_root)

	# Near Deck solid floor/retaining slab (top y = 0.00m, z in [-31.40, -22.40])
	build_slab(
		c2_root,
		"NearDeckSlab",
		Vector3(0.0, -1.45, -26.90),
		Vector3(18.00, 2.90, 9.00),
		&"cleanroom_epoxy",
		true
	)
	# Shallow Chasm Pit floor (top y = -2.40m, z in [-39.40, -31.40])
	build_slab(
		c2_root,
		"ChasmPitFloor",
		Vector3(0.0, -2.65, -35.40),
		Vector3(18.00, 0.50, 8.00),
		&"concrete",
		true
	)
	# Far Deck solid floor/retaining slab (top y = 0.00m, z in [-50.40, -39.40])
	build_slab(
		c2_root,
		"FarDeckSlab",
		Vector3(0.0, -1.45, -44.90),
		Vector3(18.00, 2.90, 11.00),
		&"cleanroom_epoxy",
		true
	)

	# Continuous East & West perimeter walls (y in [-2.90, +5.60], z in [-50.40, -22.40])
	build_slab(
		c2_root,
		"ChasmWestWall",
		Vector3(-9.20, 1.35, -36.40),
		Vector3(0.40, 8.50, 28.00),
		&"cleanroom_wall",
		true
	)
	build_slab(
		c2_root,
		"ChasmEastWall",
		Vector3(9.20, 1.35, -36.40),
		Vector3(0.40, 8.50, 28.00),
		&"cleanroom_wall",
		true
	)
	# Continuous ceiling (x in [-9.40, +9.40], y in [5.60, 6.00], z in [-50.40, -22.40])
	build_slab(
		c2_root,
		"ChasmCeiling",
		Vector3(0.0, 5.80, -36.40),
		Vector3(18.80, 0.40, 28.00),
		&"dark_ceiling",
		true
	)

	_build_c2_pit_and_guardrail_detailing(c2_root)

	# Non-softlock Pit Escape Stairs (climbs from pit y = -2.40m up to Near Deck y = 0.00m)
	build_staircase(
		"ChasmEscapeStairs",
		Vector3(-6.20, -2.40, -36.60),
		Vector3(-6.20, 0.00, -31.40),
		2.80,
		14,
		&"steel_grate",
		true
	)

	# Zero-Gap Dielectric Barrier + Amber Dronescreen Firing Window at z = -39.60
	build_slab(
		c2_root,
		"BarrierWestPier",
		Vector3(-8.36, 1.80, -39.60),
		Vector3(1.28, 3.60, 0.40),
		&"cleanroom_wall",
		true
	)
	_c2_west_crimson = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(5.08, 3.60, 0.20),
		Vector3(-4.86, 0.00, -39.60),
		0.0,
		false
	)
	_c2_center_portal_gate = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.36, 3.60, 0.20),
		Vector3(0.00, 0.00, -39.60),
		0.0,
		false
	)
	_c2_east_dronescreen = spawn_phase_gate(
		&"amber_dronescreen",
		Vector3(5.08, 3.60, 0.20),
		Vector3(4.86, 0.00, -39.60),
		0.0,
		false
	)
	build_slab(
		c2_root,
		"BarrierEastPier",
		Vector3(8.36, 1.80, -39.60),
		Vector3(1.28, 3.60, 0.40),
		&"cleanroom_wall",
		true
	)
	build_slab(
		c2_root,
		"BarrierUpperLintel",
		Vector3(0.00, 4.60, -39.60),
		Vector3(18.00, 2.00, 0.40),
		&"cleanroom_wall",
		true
	)
	build_slab(
		c2_root,
		"BarrierLintelGoldTrim",
		Vector3(0.00, 3.64, -39.38),
		Vector3(17.90, 0.08, 0.05),
		&"old_gold",
		false
	)

	# Walkable Horizontal Hard-Light Bridge (starts unpowered; top surface flush at y = 0.00m)
	_c2_hardlight_bridge = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.40, 0.20, 8.00),
		Vector3(0.00, -0.05, -35.40),
		0.0,
		false
	)
	set_puzzle_target_powered(_c2_hardlight_bridge, false)

	# Photonics Plinth (top y = 0.55m) + FloorPedestalPad (collider top y = 0.69m -> cube center y = 1.05m!)
	build_slab(
		c2_root,
		"PhotonicsSocketPlinth",
		Vector3(-4.86, 0.275, -27.60),
		Vector3(1.90, 0.55, 1.90),
		&"limestone",
		true
	)
	build_slab(
		c2_root,
		"PhotonicsPlinthGoldCollar",
		Vector3(-4.86, 0.52, -27.60),
		Vector3(1.96, 0.05, 1.96),
		&"old_gold",
		false
	)
	_c2_socket_pad = spawn_pedestal_pad(&"capacitor_socket", false, Vector3(-4.86, 0.55, -27.60))

	# Refractor FaradayCube + Backup Dispenser (auto_dispense_on_ready = false)
	_c2_refractor_cube = spawn_faraday_cube(&"refractor", Vector3(-1.80, 0.40, -25.40))
	_c2_cube_dispenser = spawn_cube_dispenser(&"refractor", Vector3(-7.40, 0.00, -24.60))
	_configure_backup_cube_dispenser(_c2_cube_dispenser)

	# Chamber 2 Optical Relay (all LaserRelayPuzzle nodes strictly at y = 0.00m, beam at y = 1.05m)
	_c2_emitter = _spawn_optics_laser_node(&"emitter", Vector3(-7.60, 0.00, -27.60), -90.0)
	_c2_west_relay_prism = _spawn_optics_laser_node(&"prism", Vector3(-4.86, 0.00, -44.00), -90.0)
	_c2_east_target_prism = _spawn_optics_laser_node(&"prism", Vector3(4.86, 0.00, -44.00), -90.0)
	_c2_receiver = _spawn_optics_laser_node(&"receiver", Vector3(4.86, 0.00, -48.20), 180.0)

	# Checkpoint & Chamber 2 entry hint trigger
	register_checkpoint(&"dielectric_chasm", Vector3(0.0, 0.0, -24.20), 0.0, Vector3(6.0, 3.0, 3.0))
	create_trigger_volume(
		"Chamber2_EntryTrigger",
		Vector3(0.0, 1.60, -24.80),
		Vector3(14.0, 3.20, 2.40),
		Callable(self, &"_on_c2_entry_triggered"),
		true
	)

	# Doorway 2 -> 3 spanning z in [-50.80, -50.40]
	_c2_to_c3_door = mount_flush_boiler_door(
		geom,
		Vector3(0.0, 0.0, -50.60),
		18.80,
		5.60,
		0.0,
		&"l03_c2_to_c3_door",
		"NORTHWESTERN AVE · SKYBRIDGE",
		true,
		&"cleanroom_wall"
	)
	_lock_door_quickhack(_c2_to_c3_door)

	build_slab(
		geom,
		"Doorway2To3Floor",
		Vector3(0.0, -0.25, -50.60),
		Vector3(18.80, 0.50, 0.40),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		geom,
		"Doorway2To3Ceiling",
		Vector3(0.0, 5.80, -50.60),
		Vector3(18.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	var c2_latch_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(4.86, 0.02, -48.20),
		Vector3(4.86, 0.02, -50.35),
		Vector3(1.84, 0.02, -50.35),
		Vector3(1.84, 0.02, -39.50),
		Vector3(0.00, 0.02, -39.50),
	])
	_c2_latch_conduit = spawn_conduit_line(
		c2_latch_waypoints,
		[_c2_receiver],
		[_c2_hardlight_bridge, _c2_to_c3_door],
		&"LATCH_ONCE"
	)
	_track_and_connect_signal(
		_c2_latch_conduit,
		&"conduit_power_changed",
		Callable(self, &"_on_c2_latch_conduit_power_changed")
	)

	var c2_portal_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(0.00, 0.02, -39.50),
		Vector3(1.84, 0.02, -39.50),
		Vector3(1.84, 1.80, -39.42),
	])
	_c2_portal_drop_conduit = spawn_conduit_line(
		c2_portal_waypoints,
		[_c2_latch_conduit],
		[_c2_center_portal_gate],
		&"NAND"
	)

	spawn_signboard(
		"DIELECTRIC BRIDGE · PHASE LOCK",
		_c2_latch_conduit,
		Vector3(-2.45, 1.95, -50.34),
		0.0
	)


func _build_c2_pit_and_guardrail_detailing(c2_root: Node3D) -> void:
	# Low 0.90m brushed_steel guardrails along Near Deck chasm edge (z = -31.45, y in [0.00, 0.90])
	# Strictly below y = 1.05m laser plane; clear openings at x in [-7.60, -4.80] & x in [-1.86, +1.86]
	build_slab(
		c2_root,
		"NearChasmGuardrailWest",
		Vector3(-8.30, 0.45, -31.45),
		Vector3(1.40, 0.90, 0.08),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"NearChasmGuardrailWestCap",
		Vector3(-8.30, 0.88, -31.45),
		Vector3(1.40, 0.04, 0.10),
		&"old_gold",
		false
	)

	build_slab(
		c2_root,
		"NearChasmGuardrailMidWest",
		Vector3(-3.33, 0.45, -31.45),
		Vector3(2.94, 0.90, 0.08),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"NearChasmGuardrailMidWestCap",
		Vector3(-3.33, 0.88, -31.45),
		Vector3(2.94, 0.04, 0.10),
		&"old_gold",
		false
	)

	build_slab(
		c2_root,
		"NearChasmGuardrailEast",
		Vector3(5.43, 0.45, -31.45),
		Vector3(7.14, 0.90, 0.08),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"NearChasmGuardrailEastCap",
		Vector3(5.43, 0.88, -31.45),
		Vector3(7.14, 0.04, 0.10),
		&"old_gold",
		false
	)

	# Chasm edge hazard nosings on Near Deck & Far Deck
	build_slab(
		c2_root,
		"NearDeckEdgeHazard",
		Vector3(0.0, 0.008, -31.32),
		Vector3(17.90, 0.016, 0.16),
		&"hazard_stripe",
		false
	)
	build_slab(
		c2_root,
		"FarDeckEdgeHazard",
		Vector3(0.0, 0.008, -39.48),
		Vector3(17.90, 0.016, 0.16),
		&"hazard_stripe",
		false
	)

	# Dielectric pit floor capacitor busbars & hazard detailing (non-blocking visual trim)
	var busbar_xs: Array[float] = [-2.60, 0.00, 2.60, 5.40]
	for b_idx: int in range(busbar_xs.size()):
		var bx: float = busbar_xs[b_idx]
		build_slab(
			c2_root,
			"PitDielectricBusbar_%d" % b_idx,
			Vector3(bx, -2.38, -35.40),
			Vector3(0.28, 0.04, 7.60),
			&"copper_faraday",
			false
		)
	build_slab(
		c2_root,
		"PitEastWallCrimsonBand",
		Vector3(8.97, -1.40, -35.40),
		Vector3(0.04, 0.14, 7.80),
		&"crimson_trim",
		false
	)
	build_slab(
		c2_root,
		"PitWestWallCrimsonBand",
		Vector3(-8.97, -1.40, -35.40),
		Vector3(0.04, 0.14, 7.80),
		&"crimson_trim",
		false
	)


func _configure_backup_cube_dispenser(dispenser: Node3D) -> void:
	if not (is_instance_valid(dispenser) and dispenser is Node3D):
		return
	if "auto_dispense_on_ready" in dispenser:
		dispenser.set(&"auto_dispense_on_ready", false)
	if "drop_offset" in dispenser:
		dispenser.set(&"drop_offset", Vector3(1.15, 0.65, 0.0))

	# If PuzzlesRoot was already inside the tree, _ready() ran during add_child; clean up any pre-dispensed duplicate
	if dispenser.has_method(&"get_active_cube"):
		var pre_cube_var: Variant = dispenser.call(&"get_active_cube")
		if is_instance_valid(pre_cube_var) and pre_cube_var is Node3D:
			var pre_cube: Node3D = pre_cube_var as Node3D
			if "_has_active_cube" in dispenser:
				dispenser.set(&"_has_active_cube", false)
			if "_active_cube" in dispenser:
				dispenser.set(&"_active_cube", null)
			if "_respawn_pending" in dispenser:
				dispenser.set(&"_respawn_pending", false)
			if pre_cube.has_method(&"bind_dispenser"):
				pre_cube.call(&"bind_dispenser", null)
			pre_cube.queue_free()


# ==============================================================================
# Chamber 3: MSEE Glass Skybridge Over Northwestern Ave (z in [-91.00, -50.80])
# ==============================================================================

func _build_chamber_3_northwestern_skybridge(geom: Node3D) -> void:
	# Chamber 3A: Skybridge Vestibule (z in [-63.00, -50.80], interior 6.20 x 4.00 x 12.20m)
	var vest_root: Node3D = build_sealed_chamber(
		"Chamber3A_SkybridgeVestibule",
		Vector3(0.0, 0.0, -56.90),
		Vector3(6.20, 4.00, 12.20),
		&"terrazzo",
		&"cleanroom_wall",
		&"dark_ceiling",
		0.25,
		{"south": true, "north": true}
	)
	build_slab(
		vest_root,
		"VestibuleWestGoldTrim",
		Vector3(-3.08, 1.05, -56.90),
		Vector3(0.04, 0.06, 12.00),
		&"old_gold",
		false
	)
	build_slab(
		vest_root,
		"VestibuleEastGoldTrim",
		Vector3(3.08, 1.05, -56.90),
		Vector3(0.04, 0.06, 12.00),
		&"old_gold",
		false
	)

	# Exterior Northwestern Ave Diorama Vista (28.0m span centered at z = -77.00)
	var vista_node: Node3D = StageVistaBuilderScript.build_skybridge_exterior_vista(
		geom,
		Vector3(0.0, 0.0, -77.00),
		28.0
	)
	_enforce_shadowless_local_lights(vista_node)

	# Chamber 3B: Enclosed Safety-Glass Skybridge (z in [-91.00, -63.00], interior 6.20m x 4.00m)
	var bridge_root: Node3D = Node3D.new()
	bridge_root.name = "Chamber3B_GlassSkybridge"
	geom.add_child(bridge_root)

	build_slab(
		bridge_root,
		"SkybridgeFloorSlab",
		Vector3(0.0, -0.25, -77.00),
		Vector3(6.70, 0.50, 28.00),
		&"terrazzo",
		true
	)
	build_slab(
		bridge_root,
		"SkybridgeWestGlassWall",
		Vector3(-3.225, 2.00, -77.00),
		Vector3(0.25, 4.00, 28.00),
		&"safety_glass",
		true
	)
	build_slab(
		bridge_root,
		"SkybridgeEastGlassWall",
		Vector3(3.225, 2.00, -77.00),
		Vector3(0.25, 4.00, 28.00),
		&"safety_glass",
		true
	)
	build_slab(
		bridge_root,
		"SkybridgeGlassSkylightRoof",
		Vector3(0.0, 4.20, -77.00),
		Vector3(6.70, 0.40, 28.00),
		&"safety_glass",
		true
	)

	_build_c3_skybridge_ribs_and_cover(bridge_root)

	# World-Reveal Checkpoint & One-Shot Cutscene/Ambush Trigger
	register_checkpoint(&"skybridge", Vector3(0.0, 0.0, -61.50), 0.0, Vector3(5.0, 3.0, 3.0))
	create_trigger_volume(
		"SkybridgeWorldRevealTrigger",
		Vector3(0.0, 1.80, -64.00),
		Vector3(6.00, 3.60, 2.00),
		Callable(self, &"_on_skybridge_world_reveal_triggered"),
		true
	)

	# Skybridge Combat Sweep LaserRelayPuzzle (all 3 nodes strictly at y = 0.00m, beam at y = 1.05m)
	_c3_emitter = _spawn_optics_laser_node(&"emitter", Vector3(-2.35, 0.00, -70.00), -90.0)
	_c3_prism = _spawn_optics_laser_node(&"prism", Vector3(0.00, 0.00, -70.00), -45.0)
	_c3_receiver = _spawn_optics_laser_node(&"receiver", Vector3(0.00, 0.00, -88.50), 180.0)

	# North Exit Airlock spanning z in [-91.40, -91.00] leading to L04
	mount_flush_airlock_elevator(
		geom,
		Vector3(0.0, 0.0, -91.20),
		6.70,
		4.00,
		0.0,
		&"L04",
		false,
		&"brushed_steel"
	)
	build_slab(
		geom,
		"ExitThresholdFloor",
		Vector3(0.0, -0.25, -91.20),
		Vector3(6.70, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		geom,
		"ExitThresholdRoof",
		Vector3(0.0, 4.20, -91.20),
		Vector3(6.70, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	var c3_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(0.00, 0.02, -88.50),
		Vector3(0.00, 0.02, -90.95),
		Vector3(-1.35, 0.02, -90.95),
		Vector3(-1.35, 1.35, -90.95),
	])
	_c3_conduit = spawn_conduit_line(c3_waypoints, [_c3_receiver], [], &"LATCH_ONCE")
	_track_and_connect_signal(
		_c3_conduit,
		&"conduit_power_changed",
		Callable(self, &"_on_c3_conduit_power_changed")
	)
	spawn_signboard(
		"MSEE SKYBRIDGE · SECTOR L04",
		_c3_conduit,
		Vector3(-1.95, 1.85, -90.94),
		0.0
	)


func _build_c3_skybridge_ribs_and_cover(bridge_root: Node3D) -> void:
	# Brushed-steel sill kickplates & Old Gold trim rails along both glass curtain walls (with_collider = false)
	build_slab(
		bridge_root,
		"SkybridgeWestKickplate",
		Vector3(-3.07, 0.14, -77.00),
		Vector3(0.05, 0.28, 27.96),
		&"brushed_steel",
		false
	)
	build_slab(
		bridge_root,
		"SkybridgeEastKickplate",
		Vector3(3.07, 0.14, -77.00),
		Vector3(0.05, 0.28, 27.96),
		&"brushed_steel",
		false
	)
	build_slab(
		bridge_root,
		"SkybridgeWestGoldSill",
		Vector3(-3.06, 0.30, -77.00),
		Vector3(0.04, 0.04, 27.96),
		&"old_gold",
		false
	)
	build_slab(
		bridge_root,
		"SkybridgeEastGoldSill",
		Vector3(3.06, 0.30, -77.00),
		Vector3(0.04, 0.04, 27.96),
		&"old_gold",
		false
	)
	build_slab(
		bridge_root,
		"SkybridgeCenterFloorRunner",
		Vector3(0.00, 0.006, -79.25),
		Vector3(0.26, 0.012, 18.60),
		&"copper_faraday",
		false
	)

	# 7 non-colliding steel portal arch ribs framing the 28m Purdue MSEE/BHEE skybridge span
	var rib_zs: Array[float] = [-65.00, -69.00, -73.00, -77.00, -81.00, -85.00, -89.00]
	for r_idx: int in range(rib_zs.size()):
		var rz: float = rib_zs[r_idx]
		build_slab(
			bridge_root,
			"PortalRibWestCol_%d" % r_idx,
			Vector3(-3.04, 2.00, rz),
			Vector3(0.12, 4.00, 0.22),
			&"brushed_steel",
			false
		)
		build_slab(
			bridge_root,
			"PortalRibEastCol_%d" % r_idx,
			Vector3(3.04, 2.00, rz),
			Vector3(0.12, 4.00, 0.22),
			&"brushed_steel",
			false
		)
		build_slab(
			bridge_root,
			"PortalRibTransom_%d" % r_idx,
			Vector3(0.00, 3.92, rz),
			Vector3(6.20, 0.16, 0.22),
			&"brushed_steel",
			false
		)
		build_slab(
			bridge_root,
			"PortalRibGoldAccent_%d" % r_idx,
			Vector3(0.00, 3.82, rz),
			Vector3(5.96, 0.04, 0.14),
			&"old_gold",
			false
		)

	# Low tactical side cover bollards (top y = 0.88m < 1.05m laser plane; clear of x = 0.00 beam & East walkway)
	var bollard_positions: Array[Vector3] = [
		Vector3(-1.90, 0.44, -66.80),
		Vector3(-1.90, 0.44, -74.80),
		Vector3(-1.90, 0.44, -82.40),
	]
	for b_idx: int in range(bollard_positions.size()):
		var bpos: Vector3 = bollard_positions[b_idx]
		build_slab(
			bridge_root,
			"SkybridgeCoverBollard_%d" % b_idx,
			bpos,
			Vector3(1.06, 0.88, 0.42),
			&"brushed_steel",
			true
		)
		build_slab(
			bridge_root,
			"SkybridgeCoverBollardCap_%d" % b_idx,
			bpos + Vector3(0.0, 0.42, 0.0),
			Vector3(1.10, 0.04, 0.46),
			&"old_gold",
			false
		)


# ==============================================================================
# Stage Lighting & Atmosphere (Strictly shadow_enabled = false on Every Light)
# ==============================================================================

func _build_stage_lighting_and_atmosphere() -> void:
	var lights_root: Node3D = get_lights_root()

	# 1. Chamber 1 MSEE Cleanroom White/Gold HEPA Troffer Lights + Optical Bench Spotlights
	var c1_clean_white: Color = Color(0.95, 0.96, 1.00, 1.0)
	var c1_warm_gold: Color = Color(1.00, 0.86, 0.58, 1.0)
	spawn_chamber_light(lights_root, Vector3(-4.40, 5.20, -5.00), c1_clean_white, 1.45, 15.0)
	spawn_chamber_light(lights_root, Vector3(4.40, 5.20, -5.00), c1_clean_white, 1.45, 15.0)
	spawn_chamber_light(lights_root, Vector3(-4.40, 5.20, -16.50), c1_clean_white, 1.45, 15.0)
	spawn_chamber_light(lights_root, Vector3(4.40, 5.20, -16.50), c1_clean_white, 1.45, 15.0)
	spawn_chamber_light(lights_root, Vector3(0.00, 4.90, -11.00), c1_warm_gold, 1.20, 14.0)

	_spawn_shadowless_spotlight(
		lights_root,
		"C1_WorkbenchSpot",
		Vector3(-6.40, 4.40, -5.50),
		Vector3(-7.20, 0.90, -5.50),
		c1_warm_gold,
		2.10,
		9.5,
		38.0
	)
	_spawn_shadowless_spotlight(
		lights_root,
		"C1_ReceiverAccentSpot",
		Vector3(-3.50, 4.80, -16.00),
		Vector3(-3.50, 0.80, -16.00),
		c1_warm_gold,
		1.85,
		8.5,
		34.0
	)

	# 2. Chamber 2 Dielectric Chasm Overhead Cleanroom Fixtures + Amber/Crimson Pit Underglow
	spawn_chamber_light(lights_root, Vector3(-4.60, 5.20, -26.80), c1_clean_white, 1.45, 15.5)
	spawn_chamber_light(lights_root, Vector3(4.60, 5.20, -26.80), c1_clean_white, 1.45, 15.5)
	spawn_chamber_light(lights_root, Vector3(-4.60, 5.20, -45.20), c1_clean_white, 1.40, 15.5)
	spawn_chamber_light(lights_root, Vector3(4.60, 5.20, -45.20), c1_clean_white, 1.40, 15.5)

	var pit_crimson: Color = Color(1.00, 0.22, 0.24, 1.0)
	var pit_amber: Color = Color(1.00, 0.68, 0.18, 1.0)
	spawn_chamber_light(lights_root, Vector3(-4.80, -1.55, -35.40), pit_crimson, 1.35, 11.5)
	spawn_chamber_light(lights_root, Vector3(0.00, -1.55, -35.40), pit_amber, 1.25, 11.0)
	spawn_chamber_light(lights_root, Vector3(4.80, -1.55, -35.40), pit_amber, 1.35, 11.5)

	_spawn_shadowless_spotlight(
		lights_root,
		"C2_SocketPlinthSpot",
		Vector3(-4.86, 4.90, -27.60),
		Vector3(-4.86, 0.85, -27.60),
		c1_warm_gold,
		2.20,
		8.5,
		34.0
	)

	# 3. Chamber 3 Vestibule + Rainy Sodium-Gold / Cool-Indigo Nocturnal Skybridge Bounce Lights
	var vest_cool: Color = Color(0.76, 0.84, 0.98, 1.0)
	var indigo_storm: Color = Color(0.38, 0.52, 0.92, 1.0)
	var sodium_bounce: Color = Color(1.00, 0.70, 0.30, 1.0)

	spawn_chamber_light(lights_root, Vector3(0.00, 3.60, -56.90), vest_cool, 1.25, 12.5)
	spawn_chamber_light(lights_root, Vector3(0.00, 3.55, -67.50), indigo_storm, 1.10, 12.0)
	spawn_chamber_light(lights_root, Vector3(-2.10, 0.95, -73.00), sodium_bounce, 1.15, 11.5)
	spawn_chamber_light(lights_root, Vector3(2.10, 0.95, -79.00), sodium_bounce, 1.15, 11.5)
	spawn_chamber_light(lights_root, Vector3(0.00, 3.55, -83.50), indigo_storm, 1.10, 12.0)
	spawn_chamber_light(lights_root, Vector3(0.00, 3.40, -89.50), c1_warm_gold, 1.20, 9.5)

	_enforce_shadowless_local_lights(lights_root)


func _spawn_shadowless_spotlight(
	parent: Node3D,
	spot_name: String,
	pos: Vector3,
	look_target: Vector3,
	color: Color,
	energy: float,
	spot_range_m: float,
	spot_angle_deg: float
) -> SpotLight3D:
	var spot: SpotLight3D = SpotLight3D.new()
	spot.name = spot_name
	spot.shadow_enabled = false
	spot.light_color = color
	spot.light_energy = energy
	spot.spot_range = spot_range_m
	spot.spot_angle = spot_angle_deg
	spot.spot_attenuation = 1.35
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 60.0
	spot.distance_fade_length = 25.0

	var dir: Vector3 = look_target - pos
	if dir.is_finite() and dir.length_squared() > 0.0001:
		var fwd: Vector3 = dir.normalized()
		var up_ref: Vector3 = Vector3.FORWARD if absf(fwd.dot(Vector3.UP)) > 0.98 else Vector3.UP
		var right_axis: Vector3 = fwd.cross(up_ref).normalized()
		var up_axis: Vector3 = right_axis.cross(fwd).normalized()
		spot.transform = Transform3D(Basis(right_axis, up_axis, -fwd).orthonormalized(), pos)
	else:
		spot.position = pos

	parent.add_child(spot)
	return spot


# ==============================================================================
# Systemic Optical Helpers, Triggers, Combat Wave & Detent Assist
# ==============================================================================

func _spawn_optics_laser_node(
	node_role: StringName,
	pos: Vector3,
	yaw_deg: float = 0.0,
	is_splitter: bool = false,
	oscillate_speed: float = 0.0
) -> Node3D:
	var lnode: Node3D = spawn_laser_node(node_role, pos, yaw_deg, is_splitter, oscillate_speed)
	if is_instance_valid(lnode) and lnode is Node3D:
		if "beam_height" in lnode:
			lnode.set(&"beam_height", LASER_BEAM_HEIGHT_M)
		_enforce_shadowless_local_lights(lnode)
	return lnode


func _lock_door_quickhack(door_node: Node3D) -> void:
	if is_instance_valid(door_node) and door_node is Node3D:
		if "allow_quickhack_unlock" in door_node:
			door_node.set(&"allow_quickhack_unlock", false)


func _assist_c2_socket_refractor_yaw(delta: float) -> void:
	if not (is_instance_valid(_c2_socket_pad) and _c2_socket_pad is Node3D):
		return

	var candidate: Node3D = null
	if _c2_socket_pad.has_method(&"get_occupying_cube"):
		var occ_var: Variant = _c2_socket_pad.call(&"get_occupying_cube")
		if is_instance_valid(occ_var) and occ_var is Node3D:
			candidate = occ_var as Node3D
	if not (is_instance_valid(candidate) and candidate is Node3D):
		if is_instance_valid(_c2_refractor_cube) and _c2_refractor_cube is Node3D:
			candidate = _c2_refractor_cube

	if not (is_instance_valid(candidate) and candidate is Node3D) or not candidate.is_inside_tree():
		return
	if candidate.has_method(&"is_carried") and bool(candidate.call(&"is_carried")):
		return

	var variant_name: StringName = &""
	if candidate.has_method(&"get_cube_variant"):
		variant_name = StringName(str(candidate.call(&"get_cube_variant")))
	elif "cube_variant" in candidate:
		variant_name = StringName(str(candidate.get(&"cube_variant")))
	if variant_name != &"refractor":
		return

	var pad_pos: Vector3 = _c2_socket_pad.global_position
	var cube_pos: Vector3 = candidate.global_position
	if not pad_pos.is_finite() or not cube_pos.is_finite():
		return

	var dist_xz: float = Vector2(cube_pos.x - pad_pos.x, cube_pos.z - pad_pos.z).length()
	var height_above_pad: float = cube_pos.y - pad_pos.y
	if dist_xz > 0.42 or absf(height_above_pad - 0.50) > 0.28:
		return

	var stage_basis: Basis = global_transform.basis.orthonormalized() if global_transform.basis.is_finite() else Basis.IDENTITY
	var cube_basis: Basis = candidate.global_transform.basis
	if not cube_basis.is_finite() or absf(cube_basis.determinant()) <= 1e-6:
		return

	var local_basis: Basis = stage_basis.inverse() * cube_basis.orthonormalized()
	if local_basis.y.y < 0.82:
		return

	var local_fwd: Vector3 = -local_basis.z
	var flat_len_sq: float = local_fwd.x * local_fwd.x + local_fwd.z * local_fwd.z
	if not is_finite(flat_len_sq) or flat_len_sq < 1e-6:
		return

	var cur_yaw: float = atan2(-local_fwd.x, -local_fwd.z)
	var snapped_yaw: float = roundf(cur_yaw / DETENT_STEP_RAD) * DETENT_STEP_RAD
	var yaw_err: float = wrapf(snapped_yaw - cur_yaw, -PI, PI)

	if candidate is RigidBody3D:
		var rb: RigidBody3D = candidate as RigidBody3D
		if rb.freeze:
			return
		if rb.linear_velocity.is_finite() and rb.linear_velocity.length() > 1.1:
			return
		if absf(yaw_err) <= 0.0015 and rb.angular_velocity.is_finite() and rb.angular_velocity.length_squared() < 0.005:
			return

		var blend: float = clampf(14.0 * minf(delta, 0.1), 0.0, 1.0)
		var next_yaw: float = snapped_yaw if absf(yaw_err) < 0.008 else lerp_angle(cur_yaw, snapped_yaw, blend)
		var next_world_basis: Basis = (stage_basis * Basis(Vector3.UP, next_yaw)).orthonormalized()
		var next_xform: Transform3D = Transform3D(next_world_basis, cube_pos)
		rb.angular_velocity = Vector3.ZERO
		rb.global_transform = next_xform
		var rid: RID = rb.get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, next_xform)


func _on_c1_intro_triggered() -> void:
	broadcast_witt_line(
		&"l03_witt_cleanroom_intro",
		"Welcome to the MSEE Cleanroom Photonics Lab. Rotate the optical prisms in 45-degree detents — by hand or with a Coil-Nailer shot — to lock the coherent relay onto the north receiver.",
		7.0
	)
	update_stage_objective(
		"ALIGN MSEE CLEANROOM LASER RELAY · UNLOCK NORTH BULKHEAD",
		Vector3(-3.50, 1.20, -16.00)
	)


func _on_c1_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if is_powered and not _c1_solved_announced:
		_c1_solved_announced = true
		broadcast_witt_line(
			&"l03_witt_c1_relay_locked",
			"Clean phase lock! Proceed into Sector 02 — the Dielectric Glass Chasm.",
			5.2
		)
		update_stage_objective(
			"ENTER DIELECTRIC CHASM · BRIDGE PHASE LOCK",
			Vector3(0.0, 1.20, -24.20)
		)


func _on_c2_entry_triggered() -> void:
	broadcast_aurelius_pa(
		"MSEE DIELECTRIC CONTAINMENT ACTIVE · UNAUTHORIZED PHOTONIC COUPLING PROHIBITED.",
		5.5,
		2
	)
	broadcast_witt_line(
		&"l03_witt_chasm_hint",
		"Crimson hard-light blocks kinetics and bodies, but coherent light passes straight through — and that amber dronescreen lets Coil-Nailer rounds punch across to the far prism. Seat the Refractor Cube on the socket plinth!",
		7.5
	)
	update_stage_objective(
		"SEAT REFRACTOR CUBE & ALIGN FAR PRISM · ACTIVATE HARD-LIGHT BRIDGE",
		Vector3(-4.86, 1.05, -27.60)
	)


func _on_c2_latch_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if is_powered and not _c2_solved_announced:
		_c2_solved_announced = true
		broadcast_witt_line(
			&"l03_witt_c2_bridge_locked",
			"Hard-light bridge latched and center portal barrier dropped! Cross the chasm to the Northwestern Ave Skybridge.",
			6.0
		)
		update_stage_objective(
			"CROSS HARD-LIGHT BRIDGE · REACH NORTHWESTERN AVE SKYBRIDGE",
			Vector3(0.0, 1.40, -61.50)
		)


func _on_skybridge_world_reveal_triggered() -> void:
	_c3_ambush_triggered = true
	_c3_ambush_cleared = false

	trigger_stage_cutscene(&"cs_03_world_reveal_skybridge")
	broadcast_aurelius_pa(
		"PANOPTICON SKYBRIDGE INTERCEPT · DEPLOYING VALKYRIE & STAR-STALKER CONTAINMENT UNIT.",
		6.0,
		3
	)
	broadcast_witt_line(
		&"l03_witt_skybridge_reveal",
		"Look at the Bell Tower through the storm... AURELIUS has turned the whole campus into a Panopticon array! Rotate that central skybridge prism — sweep the 22 DPS plasma beam straight through their shields!",
		7.5
	)

	var wave_specs: Array[Dictionary] = [
		{"type": &"enemy_valkyrie", "pos": Vector3(-1.35, 1.85, -79.50), "yaw_deg": 180.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(1.35, 1.95, -83.50), "yaw_deg": 180.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(0.00, 0.05, -76.50), "yaw_deg": 180.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(-1.55, 0.05, -81.00), "yaw_deg": 180.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(1.55, 0.05, -84.50), "yaw_deg": 180.0},
	]
	var spawned_enemies: Array[Node3D] = spawn_enemy_wave(
		&"l03_skybridge_ambush",
		wave_specs,
		Callable(self, &"_on_skybridge_ambush_cleared")
	)

	# Clamp Valkyrie drone hover altitude cleanly inside the 4.0m enclosed glass skybridge (< 2.50m)
	for enemy_node: Node3D in spawned_enemies:
		if not (is_instance_valid(enemy_node) and enemy_node is Node3D):
			continue
		if "hover_altitude_min" in enemy_node:
			enemy_node.set(&"hover_altitude_min", 1.55)
		if "hover_altitude_nominal" in enemy_node:
			enemy_node.set(&"hover_altitude_nominal", 1.90)
		if "hover_altitude_max" in enemy_node:
			enemy_node.set(&"hover_altitude_max", 2.25)

	update_stage_objective(
		"SWEEP SKYBRIDGE LASER RELAY & CLEAR PANOPTICON AMBUSH",
		Vector3(0.0, 1.05, -70.00)
	)
	_evaluate_c3_exit_unlock()


func _on_skybridge_ambush_cleared() -> void:
	_c3_ambush_cleared = true
	_evaluate_c3_exit_unlock()


func _on_c3_conduit_power_changed(_conduit_id: StringName, _is_powered: bool) -> void:
	_evaluate_c3_exit_unlock()


func _evaluate_c3_exit_unlock() -> void:
	var relay_latched: bool = (
		is_instance_valid(_c3_conduit)
		and _c3_conduit is Node3D
		and _c3_conduit.has_method(&"is_powered")
		and bool(_c3_conduit.call(&"is_powered"))
	)
	var wave_ready: bool = (not _c3_ambush_triggered) or _c3_ambush_cleared

	if relay_latched and wave_ready:
		if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
			set_puzzle_target_powered(exit_airlock, true)
		if not _c3_exit_announced:
			_c3_exit_announced = true
			broadcast_witt_line(
				&"l03_witt_skybridge_clear",
				"Skybridge optical lock confirmed and interceptors down. Enter the north airlock toward BHEE!",
				5.8
			)
			update_stage_objective(
				"ENTER NORTH EXIT AIRLOCK · PROCEED TO SECTOR L04",
				Vector3(0.0, 1.40, -91.00)
			)
	else:
		if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
			set_puzzle_target_powered(exit_airlock, false)
		if relay_latched and _c3_ambush_triggered and not _c3_ambush_cleared:
			update_stage_objective(
				"NEUTRALIZE REMAINING SKYBRIDGE INTERCEPTORS",
				Vector3(0.0, 1.20, -80.00)
			)
		elif _c3_ambush_triggered and _c3_ambush_cleared and not relay_latched:
			update_stage_objective(
				"ALIGN CENTRAL SKYBRIDGE PRISM · LATCH EXIT AIRLOCK",
				Vector3(0.0, 1.05, -70.00)
			)


# ==============================================================================
# Deterministic Automated Test Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()

	# 1. Seat & align Chamber 2 Refractor FaradayCube at (-4.86, 1.05, -27.60) with yaw = 0.0° (-Z North)
	if is_instance_valid(_c2_refractor_cube) and _c2_refractor_cube is Node3D:
		var local_cube_xform: Transform3D = Transform3D(Basis.IDENTITY, Vector3(-4.86, 1.05, -27.60))
		if _c2_refractor_cube.is_inside_tree() and is_inside_tree():
			_c2_refractor_cube.global_transform = global_transform * local_cube_xform
		else:
			_c2_refractor_cube.transform = local_cube_xform
		if _c2_refractor_cube is RigidBody3D:
			var rb: RigidBody3D = _c2_refractor_cube as RigidBody3D
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO
			rb.sleeping = false
			var rid: RID = rb.get_rid()
			if rid.is_valid():
				var sync_xform: Transform3D = rb.global_transform if rb.is_inside_tree() else rb.transform
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
				PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, sync_xform)

	# 2. Rotate all optical prisms to their exact solved world yaws
	_set_prism_solved_yaw(_c1_prism_a, 0.0)
	_set_prism_solved_yaw(_c1_prism_b, 90.0)
	_set_prism_solved_yaw(_c2_west_relay_prism, -90.0)
	_set_prism_solved_yaw(_c2_east_target_prism, 0.0)
	_set_prism_solved_yaw(_c3_prism, 0.0)

	# 3. Step all laser emitters so raycasts & visual segments reflect the solved optical chain
	var emitters: Array[Node3D] = [_c1_emitter, _c2_emitter, _c3_emitter]
	for emitter: Node3D in emitters:
		if is_instance_valid(emitter) and emitter is Node3D:
			if emitter.has_method(&"set_powered"):
				emitter.call(&"set_powered", true)
			if emitter.has_method(&"trace_beams_step"):
				emitter.call(&"trace_beams_step", 1.0 / 60.0)

	# 4. Force-charge all laser receivers instantaneously
	var receivers: Array[Node3D] = [_c1_receiver, _c2_receiver, _c3_receiver]
	for receiver: Node3D in receivers:
		if is_instance_valid(receiver) and receiver is Node3D:
			if receiver.has_method(&"force_instant_charge"):
				receiver.call(&"force_instant_charge")
			elif receiver.has_method(&"set_powered"):
				receiver.call(&"set_powered", true)

	# 5. Run base stage solver (pads, waves, doors, gates, airlock)
	_c3_ambush_cleared = true
	var base_solved: bool = super.solve_for_automated_test()

	# 6. Re-evaluate conduits (including Chamber 2 NAND portal-drop conduit) & enforce final target states
	var primary_conduits: Array[Node3D] = [_c1_conduit, _c2_latch_conduit, _c3_conduit]
	for conduit: Node3D in primary_conduits:
		if is_instance_valid(conduit) and conduit is Node3D and conduit.has_method(&"evaluate_logic"):
			conduit.call(&"evaluate_logic")

	if (
		is_instance_valid(_c2_portal_drop_conduit)
		and _c2_portal_drop_conduit is Node3D
		and _c2_portal_drop_conduit.has_method(&"evaluate_logic")
	):
		_c2_portal_drop_conduit.call(&"evaluate_logic")

	if is_instance_valid(_c2_hardlight_bridge) and _c2_hardlight_bridge is Node3D:
		set_puzzle_target_powered(_c2_hardlight_bridge, true)
	if is_instance_valid(_c2_center_portal_gate) and _c2_center_portal_gate is Node3D:
		set_puzzle_target_powered(_c2_center_portal_gate, false)
	if is_instance_valid(_c1_to_c2_door) and _c1_to_c2_door is Node3D:
		set_puzzle_target_powered(_c1_to_c2_door, true)
	if is_instance_valid(_c2_to_c3_door) and _c2_to_c3_door is Node3D:
		set_puzzle_target_powered(_c2_to_c3_door, true)
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	return base_solved


func _set_prism_solved_yaw(prism: Node3D, target_world_yaw_deg: float) -> void:
	if not (is_instance_valid(prism) and prism is Node3D):
		return
	if prism.has_method(&"_sync_jolt_collider_transforms"):
		prism.call(&"_sync_jolt_collider_transforms")
	if prism.has_method(&"get_prism_yaw_degrees") and prism.has_method(&"rotate_prism_degrees"):
		var current_yaw: float = float(prism.call(&"get_prism_yaw_degrees"))
		var delta_deg: float = wrapf(target_world_yaw_deg - current_yaw, -180.0, 180.0)
		if absf(delta_deg) > 0.001:
			prism.call(&"rotate_prism_degrees", delta_deg)
	else:
		prism.rotation.y = deg_to_rad(target_world_yaw_deg)
