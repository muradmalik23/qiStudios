class_name L11_SteamTunnelsAnvilCore
extends "res://levels/CampaignStageBase.gd"
## Stage 11 (L11): Sub-Level Minus Twelve — Deep Brick Steam Mains, Junction 4B Resistance
## Safehouse, -28m Anvil-X Cryo-Busbar Optical Vault & Penultimate Supercomputer Core Siege.

const ELEV_STEAM_MAINS_Y: float = -12.00
const ELEV_CHASM_TRENCH_Y: float = -14.40
const ELEV_STAIR_MID_Y: float = -20.00
const ELEV_ANVIL_CORE_Y: float = -28.00
const KILL_PLANE_Y: float = -42.00

# Color palette for shadowless atmospheric sub-level lighting
const COL_STEAM_AMBER: Color = Color(0.98, 0.72, 0.42, 1.0)
const COL_SAFEHOUSE_WARM: Color = Color(1.00, 0.80, 0.52, 1.0)
const COL_SHAFT_INDUSTRIAL: Color = Color(0.90, 0.84, 0.74, 1.0)
const COL_CRYO_CYAN: Color = Color(0.52, 0.88, 1.00, 1.0)
const COL_ANVIL_GOLD: Color = Color(1.00, 0.78, 0.34, 1.0)
const COL_ANVIL_CRIMSON: Color = Color(0.96, 0.32, 0.30, 1.0)

# Tracked stage puzzle, door, ally & combat references
var _descent_door: Node3D = null
var _anvil_core_door: Node3D = null
var _hardlight_bridge: Node3D = null

var _steam_jet_1: Node3D = null
var _steam_jet_2: Node3D = null
var _cap_cube: Node3D = null
var _counterweight_socket: Node3D = null
var _ch1_conduit: Node3D = null

var _laser_emitter: Node3D = null
var _laser_prism: Node3D = null
var _laser_receiver: Node3D = null
var _busbar_breaker: Node3D = null
var _ch2_conduit: Node3D = null

var _companion_cube: Node3D = null
var _ln2_west_term: Node3D = null
var _ln2_east_term: Node3D = null
var _anvil_override_term: Node3D = null

var _witt_ally: Node3D = null
var _elena_ally: Node3D = null
var _anvil_purge_enemies: Array[Node3D] = []

var _intro_played: bool = false
var _safehouse_visited: bool = false
var _ch1_solved: bool = false
var _ch2_solved: bool = false
var _override_spliced: bool = false
var _purge_cleared: bool = false


func _init() -> void:
	level_id = &"L11"
	level_index = 11
	stage_title = "Sub-Level Minus Twelve"
	stage_subtitle = "ACT III · DEEP BRICK STEAM MAINS & ANVIL-X CRYO CORE"
	is_outdoor_stage = false


func _ready() -> void:
	super._ready()


func _process(delta: float) -> void:
	super._process(delta)


func _physics_process(_delta: float) -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for node: Node in tree.get_nodes_in_group(&"player"):
		if is_instance_valid(node) and node is Node3D:
			var player_node: Node3D = node as Node3D
			if player_node.is_inside_tree() and player_node.global_position.is_finite():
				if player_node.global_position.y < KILL_PLANE_Y:
					_recover_actor_from_oob(player_node)


func _exit_tree() -> void:
	_anvil_purge_enemies.clear()
	_descent_door = null
	_anvil_core_door = null
	_hardlight_bridge = null
	_steam_jet_1 = null
	_steam_jet_2 = null
	_cap_cube = null
	_counterweight_socket = null
	_ch1_conduit = null
	_laser_emitter = null
	_laser_prism = null
	_laser_receiver = null
	_busbar_breaker = null
	_ch2_conduit = null
	_companion_cube = null
	_ln2_west_term = null
	_ln2_east_term = null
	_anvil_override_term = null
	_witt_ally = null
	_elena_ally = null
	super._exit_tree()


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "is_in_steam_tunnels" in gs:
			gs.set(&"is_in_steam_tunnels", true)

	if not _intro_played:
		_intro_played = true
		update_stage_objective(
			"Regroup at Junction 4B Safehouse and energize the Steam Chasm Capacitor Bridge",
			Vector3(-3.00, -11.20, -1.50)
		)
		broadcast_witt_line(
			&"l11_steam_entry",
			"Maya, welcome to Sub-Level Minus Twelve. Dr. Vance and I are just west in Junction 4B — restock here before we breach the Anvil-X shaft.",
			6.5
		)


# ==============================================================================
# Master Stage Construction
# ==============================================================================

func _build_stage() -> void:
	_build_zone1_brick_steam_mains()
	_build_zone2_descending_stairwell()
	_build_zone3_anvil_cryo_busbar()
	_build_zone4_anvil_supercomputer_core()
	_build_fall_safety_net()


func _build_fall_safety_net() -> void:
	create_trigger_volume(
		"FallSafetyNet",
		Vector3(0.0, KILL_PLANE_Y, -55.0),
		Vector3(220.0, 6.0, 260.0),
		Callable(self, &"_on_fall_safety_triggered"),
		false
	)


# ==============================================================================
# ZONE 1 (Chamber 1): -12m Brick Steam Mains, Junction 4B & East Steam Gallery
# ==============================================================================

func _build_zone1_brick_steam_mains() -> void:
	var ch1_root: Node3D = Node3D.new()
	ch1_root.name = "Chamber1_BrickSteamMains"
	get_geometry_root().add_child(ch1_root)

	# 1. Main Brick Steam Hall Shell (x in [-10..+10], y in [-12..-6.4], z in [-15..+15], wt = 0.40)
	build_slab(
		ch1_root,
		"Ch1CeilingSlab",
		Vector3(0.0, -6.20, 0.0),
		Vector3(20.80, 0.40, 30.80),
		&"dark_ceiling",
		true
	)

	# South Deck Floor (z = -3.00 .. +15.40, top y = -12.00m)
	build_slab(
		ch1_root,
		"Ch1SouthDeckFloor",
		Vector3(0.0, -12.25, 6.20),
		Vector3(20.80, 0.50, 18.40),
		&"concrete",
		true
	)

	# North Rim Deck Floor (z = -15.40 .. -11.00, top y = -12.00m)
	build_slab(
		ch1_root,
		"Ch1NorthRimFloor",
		Vector3(0.0, -12.25, -13.20),
		Vector3(20.80, 0.50, 4.40),
		&"concrete",
		true
	)

	# 8.00m Steam Condensate Chasm (z = -11.00 .. -3.00, trench floor y = -14.40m)
	build_slab(
		ch1_root,
		"Ch1ChasmTrenchFloor",
		Vector3(0.0, -14.65, -7.00),
		Vector3(20.80, 0.50, 8.80),
		&"wet_tile",
		true
	)
	build_slab(
		ch1_root,
		"Ch1ChasmSouthRetainingWall",
		Vector3(0.0, -13.20, -2.80),
		Vector3(20.00, 2.40, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		ch1_root,
		"Ch1ChasmNorthRetainingWall",
		Vector3(0.0, -13.20, -11.20),
		Vector3(20.00, 2.40, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		ch1_root,
		"Ch1ChasmWestTrenchWall",
		Vector3(-10.20, -13.20, -7.00),
		Vector3(0.40, 2.40, 8.00),
		&"purdue_brick",
		true
	)
	build_slab(
		ch1_root,
		"Ch1ChasmEastTrenchWall",
		Vector3(10.20, -13.20, -7.00),
		Vector3(0.40, 2.40, 8.00),
		&"purdue_brick",
		true
	)

	# Hazard stripe safety curbs along both chasm rims
	build_slab(
		ch1_root,
		"Ch1ChasmSouthHazardCurb",
		Vector3(0.0, -11.99, -2.92),
		Vector3(20.00, 0.02, 0.16),
		&"hazard_stripe",
		false
	)
	build_slab(
		ch1_root,
		"Ch1ChasmNorthHazardCurb",
		Vector3(0.0, -11.99, -11.08),
		Vector3(20.00, 0.02, 0.16),
		&"hazard_stripe",
		false
	)

	# Condensate drainage grates & sump pipes in the -14.40m trench
	build_slab(
		ch1_root,
		"ChasmDrainChannel",
		Vector3(0.0, -14.39, -7.00),
		Vector3(14.00, 0.02, 1.10),
		&"brushed_steel",
		false
	)
	build_slab(
		ch1_root,
		"ChasmSteamReturnPipe",
		Vector3(4.80, -13.95, -7.00),
		Vector3(9.60, 0.38, 0.38),
		&"copper_faraday",
		true
	)

	# Chasm Escape Stairs & flush catwalk bridge onto South Deck (zero soft-lock)
	build_staircase(
		"ChasmEscapeStairs",
		Vector3(-8.20, ELEV_CHASM_TRENCH_Y, -8.80),
		Vector3(-8.20, ELEV_STEAM_MAINS_Y, -4.20),
		2.20,
		12,
		&"concrete",
		false
	)
	build_catwalk(
		"ChasmEscapeLanding",
		Vector3(-8.20, ELEV_STEAM_MAINS_Y, -4.20),
		Vector3(-8.20, ELEV_STEAM_MAINS_Y, -3.00),
		2.20,
		true,
		false,
		&"brushed_steel"
	)

	# West & East Hall Partition Walls with flush portals to Safehouse & Steam Gallery
	build_partition_wall_with_opening(
		ch1_root,
		"Ch1WestWall",
		Vector3(-10.20, ELEV_STEAM_MAINS_Y, 0.0),
		30.00,
		5.60,
		0.40,
		90.0,
		8.40,
		4.00,
		-7.50,
		0.0,
		&"purdue_brick",
		&"old_gold"
	)
	build_slab(
		ch1_root,
		"SafehouseThresholdFloor",
		Vector3(-10.20, -12.248, 7.50),
		Vector3(0.40, 0.50, 8.40),
		&"acoustic_oak",
		true
	)

	build_partition_wall_with_opening(
		ch1_root,
		"Ch1EastWall",
		Vector3(10.20, ELEV_STEAM_MAINS_Y, 0.0),
		30.00,
		5.60,
		0.40,
		-90.0,
		3.80,
		3.80,
		4.30,
		0.0,
		&"purdue_brick",
		&"copper_faraday"
	)
	build_slab(
		ch1_root,
		"SteamGalleryThreshold",
		Vector3(10.20, -12.25, 4.30),
		Vector3(0.40, 0.50, 3.80),
		&"concrete",
		true
	)

	# South Entry Airlock & Spawn Checkpoint
	mount_flush_airlock_elevator(
		ch1_root,
		Vector3(0.0, ELEV_STEAM_MAINS_Y, 15.20),
		20.80,
		5.60,
		180.0,
		&"L11",
		true,
		&"purdue_brick"
	)
	register_checkpoint(&"spawn", Vector3(0.0, -11.90, 13.40), 0.0)

	# North Descent Blast Door
	_descent_door = mount_flush_boiler_door(
		ch1_root,
		Vector3(0.0, ELEV_STEAM_MAINS_Y, -15.20),
		20.80,
		5.60,
		0.0,
		&"l11_descent_blast_door",
		"SUB-LEVEL -28M · ANVIL-X CRYO SHAFT",
		true,
		&"purdue_brick"
	)

	# Architectural Detailing: Brick Pilasters & Overhead Copper Steam Mains
	_build_ch1_architectural_details(ch1_root)

	# 2. West Alcove — Junction 4B Resistance Safehouse
	_build_junction_4b_safehouse()

	# 3. East Gallery — Steam Main Rupture & Capacitor Counterweight Puzzle
	_build_east_steam_gallery_and_puzzle()


func _build_ch1_architectural_details(ch1_root: Node3D) -> void:
	# Brick pilaster columns along West & East walls (skipping portal spans)
	var west_pilaster_zs: Array[float] = [-13.80, -8.50, -1.80, 13.60]
	for pz: float in west_pilaster_zs:
		build_slab(
			ch1_root,
			"Ch1WestPilaster_%d" % int(roundf(pz * 10.0)),
			Vector3(-9.82, -9.20, pz),
			Vector3(0.36, 5.60, 0.56),
			&"purdue_brick",
			true
		)
		build_slab(
			ch1_root,
			"Ch1WestPilasterCap_%d" % int(roundf(pz * 10.0)),
			Vector3(-9.78, -6.62, pz),
			Vector3(0.44, 0.24, 0.64),
			&"limestone",
			false
		)

	var east_pilaster_zs: Array[float] = [-13.80, -8.50, -1.80, 9.20, 13.60]
	for epz: float in east_pilaster_zs:
		build_slab(
			ch1_root,
			"Ch1EastPilaster_%d" % int(roundf(epz * 10.0)),
			Vector3(9.82, -9.20, epz),
			Vector3(0.36, 5.60, 0.56),
			&"purdue_brick",
			true
		)
		build_slab(
			ch1_root,
			"Ch1EastPilasterCap_%d" % int(roundf(epz * 10.0)),
			Vector3(9.78, -6.62, epz),
			Vector3(0.44, 0.24, 0.64),
			&"limestone",
			false
		)

	# Overhead High-Pressure Copper Steam Mains (x = ±6.20, y = -7.10) + Flanges & Hangers
	var pipe_xs: Array[float] = [-6.20, 6.20]
	for px: float in pipe_xs:
		var side_tag: String = "West" if px < 0.0 else "East"
		build_slab(
			ch1_root,
			"OverheadSteamMain_%s" % side_tag,
			Vector3(px, -7.10, 0.0),
			Vector3(0.48, 0.48, 29.60),
			&"copper_faraday",
			false
		)
		for h_idx: int in range(6):
			var hz: float = -12.50 + float(h_idx) * 5.00
			build_slab(
				ch1_root,
				"SteamFlange_%s_%02d" % [side_tag, h_idx],
				Vector3(px, -7.10, hz),
				Vector3(0.64, 0.64, 0.14),
				&"old_gold",
				false
			)
			build_slab(
				ch1_root,
				"SteamPipeHanger_%s_%02d" % [side_tag, h_idx],
				Vector3(px, -6.68, hz),
				Vector3(0.10, 0.56, 0.10),
				&"brushed_steel",
				false
			)

	# Cross-header steam manifold feeding into the East Rupture Gallery at z = +4.30
	build_slab(
		ch1_root,
		"EastFeedSteamHeader",
		Vector3(8.10, -7.55, 4.30),
		Vector3(4.20, 0.42, 0.42),
		&"copper_faraday",
		false
	)

	# Moody amber steam-tunnel sconces & overhead fixtures (shadow_enabled = false)
	spawn_chamber_light(ch1_root, Vector3(0.0, -7.00, 11.50), COL_STEAM_AMBER, 1.55, 16.0)
	spawn_chamber_light(ch1_root, Vector3(-5.60, -7.20, 4.50), COL_STEAM_AMBER, 1.45, 15.0)
	spawn_chamber_light(ch1_root, Vector3(5.60, -7.20, 4.50), COL_STEAM_AMBER, 1.45, 15.0)
	spawn_chamber_light(ch1_root, Vector3(0.0, -7.10, -7.00), Color(1.0, 0.58, 0.34), 1.35, 15.0)
	spawn_chamber_light(ch1_root, Vector3(0.0, -7.00, -13.00), COL_STEAM_AMBER, 1.45, 14.0)


func _build_junction_4b_safehouse() -> void:
	var safehouse_root: Node3D = build_sealed_chamber(
		"Junction4BSafehouse",
		Vector3(-14.40, ELEV_STEAM_MAINS_Y, 7.50),
		Vector3(8.00, 4.00, 8.40),
		&"acoustic_oak",
		&"purdue_brick",
		&"dark_ceiling",
		0.40,
		{"east": true}
	)

	# Warm 2900K Safehouse Lamps (shadow_enabled = false via spawn_chamber_light)
	spawn_chamber_light(safehouse_root, Vector3(-14.40, -8.45, 7.50), COL_SAFEHOUSE_WARM, 1.85, 13.0)
	spawn_chamber_light(safehouse_root, Vector3(-16.60, -8.80, 9.80), COL_SAFEHOUSE_WARM, 1.15, 8.5)

	# Resistance Cast: 3D Professor Witt & 3D Dr. Elena Vance
	_witt_ally = spawn_story_ally(&"professor_witt", Vector3(-15.80, ELEV_STEAM_MAINS_Y, 9.60), 125.0)
	if is_instance_valid(_witt_ally) and _witt_ally is Node3D:
		if "hub_location" in _witt_ally:
			_witt_ally.set(&"hub_location", &"junction_4b")

	_elena_ally = spawn_story_ally(&"elena_vance", Vector3(-15.80, ELEV_STEAM_MAINS_Y, 5.40), 55.0)

	# CircuitWorkbench & Safehouse Restock Terminal
	spawn_workbench(Vector3(-17.30, ELEV_STEAM_MAINS_Y, 7.50), 90.0)
	spawn_hackable_terminal(
		&"safehouse",
		&"L11_Term_Junction4B",
		Vector3(-13.20, ELEV_STEAM_MAINS_Y, 11.10),
		180.0,
		"Junction 4B Safehouse · Restock Vitals, RAM & Arsenal"
	)

	# Tactical Map Table (top surface at y = -11.16m so LOG_BS_06 rests flush on tabletop)
	build_slab(
		safehouse_root,
		"SafehouseMapTable",
		Vector3(-14.10, -11.58, 7.50),
		Vector3(1.40, 0.84, 2.10),
		&"brushed_steel",
		true
	)
	build_slab(
		safehouse_root,
		"SafehouseMapHoloSurface",
		Vector3(-14.10, -11.155, 7.50),
		Vector3(1.16, 0.01, 1.82),
		&"old_gold",
		false
	)

	# Brightspace Collectible Audio Log LOG_BS_06 on the tactical map table
	spawn_audio_log(&"LOG_BS_06", Vector3(-14.10, -11.16, 7.50), 90.0)

	# Resistance Props: Field Cot, W9YB Copper Radio Antenna Rig & Supply Crates
	build_slab(
		safehouse_root,
		"ResistanceFieldCotFrame",
		Vector3(-16.70, -11.78, 3.95),
		Vector3(2.05, 0.44, 0.92),
		&"brushed_steel",
		true
	)
	build_slab(
		safehouse_root,
		"ResistanceFieldCotMattress",
		Vector3(-16.70, -11.52, 3.95),
		Vector3(1.96, 0.10, 0.84),
		&"limestone",
		false
	)
	build_slab(
		safehouse_root,
		"W9YBRadioCabinet",
		Vector3(-17.65, -11.35, 10.65),
		Vector3(0.76, 1.30, 0.96),
		&"brushed_steel",
		true
	)
	build_slab(
		safehouse_root,
		"W9YBCopperAntennaMast",
		Vector3(-17.65, -9.55, 10.65),
		Vector3(0.10, 2.30, 0.10),
		&"copper_faraday",
		false
	)
	build_slab(
		safehouse_root,
		"W9YBCopperDipoleBar",
		Vector3(-17.65, -8.60, 10.65),
		Vector3(0.08, 0.08, 1.40),
		&"old_gold",
		false
	)
	build_slab(
		safehouse_root,
		"SafehouseSupplyCrateA",
		Vector3(-11.75, -11.60, 4.10),
		Vector3(0.95, 0.80, 0.95),
		&"copper_faraday",
		true
	)
	build_slab(
		safehouse_root,
		"SafehouseSupplyCrateB",
		Vector3(-11.75, -11.02, 4.15),
		Vector3(0.72, 0.36, 0.72),
		&"old_gold",
		true
	)

	# Calm-Before-The-Storm Safehouse Trigger
	create_trigger_volume(
		"Junction4BSafehouseTrigger",
		Vector3(-14.40, -10.50, 7.50),
		Vector3(7.20, 3.00, 7.60),
		Callable(self, &"_on_safehouse_entered"),
		true
	)


func _build_east_steam_gallery_and_puzzle() -> void:
	var gallery_root: Node3D = build_sealed_chamber(
		"EastSteamManifoldGallery",
		Vector3(14.80, ELEV_STEAM_MAINS_Y, 4.30),
		Vector3(8.80, 3.80, 3.80),
		&"concrete",
		&"purdue_brick",
		&"dark_ceiling",
		0.40,
		{"west": true}
	)

	# Overhead ruptured copper manifold visual pipe along gallery ceiling
	build_slab(
		gallery_root,
		"GalleryRupturedSteamPipe",
		Vector3(14.80, -8.55, 4.30),
		Vector3(8.60, 0.36, 0.36),
		&"copper_faraday",
		false
	)
	spawn_chamber_light(gallery_root, Vector3(13.40, -8.75, 4.30), Color(1.0, 0.62, 0.32), 1.40, 10.0)
	spawn_chamber_light(gallery_root, Vector3(17.60, -8.75, 4.30), COL_CRYO_CYAN, 1.25, 9.0)

	# Dual Steam Jet Conduit Nodes blocking the 3.80m x 3.80m throat
	_steam_jet_1 = spawn_conduit_node(&"steam_jet", Vector3(11.80, -10.10, 4.30), 90.0, 0.0)
	_steam_jet_2 = spawn_conduit_node(&"steam_jet", Vector3(15.00, -10.10, 4.30), 90.0, 0.0)

	# Capacitor Faraday Cube at back of East Gallery
	var cap_spawn_pos: Vector3 = Vector3(17.60, -11.55, 4.30)
	_cap_cube = spawn_faraday_cube(&"capacitor", cap_spawn_pos)
	if is_instance_valid(_cap_cube) and _cap_cube is Node3D:
		if "capacitor_charge_duration_sec" in _cap_cube:
			_cap_cube.set(&"capacitor_charge_duration_sec", 60.0)
		if _cap_cube.has_method(&"set_initial_spawn_transform"):
			_cap_cube.call(&"set_initial_spawn_transform", Transform3D(Basis.IDENTITY, cap_spawn_pos))

	# Charged-Cube Counterweight Socket on South Deck beside chasm
	_counterweight_socket = spawn_pedestal_pad(
		&"capacitor_socket",
		true,
		Vector3(-3.00, ELEV_STEAM_MAINS_Y, -1.50)
	)

	# Horizontal Crimson Hardlight Bridge across the 8.00m Condensate Chasm
	_hardlight_bridge = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.20, 0.20, 8.00),
		Vector3(0.0, -12.05, -7.00),
		0.0,
		false
	)

	var ch1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(15.00, -11.96, 4.30),
		Vector3(10.00, -11.96, 4.30),
		Vector3(-3.00, -11.96, 4.30),
		Vector3(-3.00, -11.96, -1.50),
		Vector3(0.0, -11.96, -1.50),
		Vector3(0.0, -11.96, -2.95),
		Vector3(0.0, -14.36, -3.05),
		Vector3(0.0, -14.36, -10.95),
		Vector3(0.0, -11.96, -11.05),
		Vector3(0.0, -11.96, -15.00),
	])

	_ch1_conduit = spawn_conduit_line(
		ch1_waypoints,
		[_steam_jet_1, _steam_jet_2, _counterweight_socket],
		[_hardlight_bridge, _descent_door],
		&"LATCH_ONCE"
	)

	# Guarantee bridge starts retracted and blast door starts locked until all 3 inputs latch
	set_puzzle_target_powered(_hardlight_bridge, false)
	set_puzzle_target_powered(_descent_door, false)

	if is_instance_valid(_ch1_conduit) and _ch1_conduit is Node3D:
		_track_and_connect_signal(
			_ch1_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_ch1_conduit_power_changed")
		)

	spawn_signboard(
		"STEAM MAINS · CAPACITOR BRIDGE",
		_ch1_conduit,
		Vector3(3.20, -9.85, -14.955),
		0.0
	)
	spawn_signboard(
		"CHASM BRIDGE · COUNTERWEIGHT LOCK",
		_ch1_conduit,
		Vector3(9.955, -9.85, 1.20),
		-90.0
	)


# ==============================================================================
# ZONE 2: Descending Industrial Stairwell (-12.00m down 16.00m to -28.00m)
# ==============================================================================

func _build_zone2_descending_stairwell() -> void:
	var shaft_root: Node3D = Node3D.new()
	shaft_root.name = "Zone2_DescendingCryoShaft"
	get_geometry_root().add_child(shaft_root)

	# Continuous high-headroom shaft ceiling at y = -6.40m (5.60m to 21.60m clearance)
	build_slab(
		shaft_root,
		"ShaftCeilingSlab",
		Vector3(0.0, -6.20, -32.40),
		Vector3(7.20, 0.40, 34.00),
		&"dark_ceiling",
		true
	)

	# West & East Brick Shaft Walls (x = ±3.40, y = -28.50 .. -6.40, z = -49.40 .. -15.40)
	build_slab(
		shaft_root,
		"ShaftWestWall",
		Vector3(-3.40, -17.45, -32.40),
		Vector3(0.40, 22.10, 34.00),
		&"purdue_brick",
		true
	)
	build_slab(
		shaft_root,
		"ShaftEastWall",
		Vector3(3.40, -17.45, -32.40),
		Vector3(0.40, 22.10, 34.00),
		&"purdue_brick",
		true
	)

	# South under-vestibule retaining bulkhead (seals y = -28.50 .. -12.00 at z = -15.20)
	build_slab(
		shaft_root,
		"ShaftSouthUnderBulkhead",
		Vector3(0.0, -20.25, -15.20),
		Vector3(7.20, 16.50, 0.40),
		&"concrete",
		true
	)

	# North Shaft Spandrel Bulkhead sealing y = -21.60 .. -6.00 above Chamber 2's ceiling
	build_slab(
		shaft_root,
		"ShaftNorthSpandrelBulkhead",
		Vector3(0.0, -13.80, -49.60),
		Vector3(7.20, 15.60, 0.40),
		&"brushed_steel",
		true
	)

	# Walkable Landings, Stair Flights (bottom_center FIRST, top_center SECOND!) & Foundation
	build_slab(
		shaft_root,
		"ShaftTopVestibuleFloor",
		Vector3(0.0, -12.25, -16.40),
		Vector3(7.20, 0.50, 2.00),
		&"concrete",
		true
	)

	build_staircase(
		"DescentFlightUpper",
		Vector3(0.0, ELEV_STAIR_MID_Y, -30.90),
		Vector3(0.0, ELEV_STEAM_MAINS_Y, -17.40),
		4.60,
		40,
		&"concrete",
		true
	)

	build_slab(
		shaft_root,
		"ShaftMidLandingFloor",
		Vector3(0.0, -20.25, -32.40),
		Vector3(7.20, 0.50, 3.00),
		&"terrazzo",
		true
	)

	build_staircase(
		"DescentFlightLower",
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -47.40),
		Vector3(0.0, ELEV_STAIR_MID_Y, -33.90),
		4.60,
		40,
		&"brushed_steel",
		true
	)

	build_slab(
		shaft_root,
		"ShaftBottomVestibuleFloor",
		Vector3(0.0, -28.25, -48.40),
		Vector3(7.20, 0.50, 2.00),
		&"cleanroom_epoxy",
		true
	)

	# Solid Under-Shaft Foundation Slab across entire stair run
	build_slab(
		shaft_root,
		"ShaftUnderFoundationSlab",
		Vector3(0.0, -28.25, -31.40),
		Vector3(7.20, 0.50, 32.00),
		&"concrete",
		true
	)

	# Low 0.30m Landing Curbs & Sloped Side Stringer Ramps (x = ±2.75, width = 0.90m)
	# Seals |x| in [2.30 .. 3.20] with <= +0.25m profile above stairs so all plaques & ribs stay 100% visible
	var side_xs: Array[float] = [-2.75, 2.75]
	for sx: float in side_xs:
		var side_lbl: String = "West" if sx < 0.0 else "East"
		# 1. Flat horizontal landing curbs (+0.30m above each landing floor down to -28.00m)
		build_slab(
			shaft_root,
			"ShaftTopLandingCurb_%s" % side_lbl,
			Vector3(sx, -19.85, -16.40),
			Vector3(0.90, 16.30, 2.00),
			&"concrete",
			true
		)
		build_slab(
			shaft_root,
			"ShaftMidLandingCurb_%s" % side_lbl,
			Vector3(sx, -23.85, -32.40),
			Vector3(0.90, 8.30, 3.00),
			&"terrazzo",
			true
		)
		build_slab(
			shaft_root,
			"ShaftBottomLandingCurb_%s" % side_lbl,
			Vector3(sx, -27.85, -48.40),
			Vector3(0.90, 0.30, 2.00),
			&"brushed_steel",
			true
		)

		# 2. Sloped upper & lower side stringer ramps (+0.23m parallel to stair slope)
		_build_sloped_side_stringer(
			shaft_root,
			"ShaftUpperSlopedStringer_%s" % side_lbl,
			Vector3(sx, ELEV_STAIR_MID_Y, -30.90),
			Vector3(sx, ELEV_STEAM_MAINS_Y, -17.40),
			0.90,
			&"concrete"
		)
		_build_sloped_side_stringer(
			shaft_root,
			"ShaftLowerSlopedStringer_%s" % side_lbl,
			Vector3(sx, ELEV_ANVIL_CORE_Y, -47.40),
			Vector3(sx, ELEV_STAIR_MID_Y, -33.90),
			0.90,
			&"brushed_steel"
		)

	# Structural Brushed-Steel Ribs & Depth-Marker Plaques (-16M, -20M, -24M, -28M)
	var depth_markers: Array[Dictionary] = [
		{"label": "DEPTH · -16M", "z": -24.00, "y": -14.20},
		{"label": "DEPTH · -20M", "z": -32.40, "y": -18.20},
		{"label": "DEPTH · -24M", "z": -40.50, "y": -22.20},
		{"label": "DEPTH · -28M · ANVIL-X", "z": -48.20, "y": -25.80},
	]
	for dm_idx: int in range(depth_markers.size()):
		var dm: Dictionary = depth_markers[dm_idx]
		var dz: float = float(dm.get("z", -32.40))
		var dy: float = float(dm.get("y", -18.00))
		var dlbl: String = String(dm.get("label", "DEPTH"))

		build_slab(
			shaft_root,
			"ShaftWestSteelRib_%02d" % dm_idx,
			Vector3(-3.16, dy - 0.55, dz),
			Vector3(0.08, 0.24, 2.40),
			&"brushed_steel",
			false
		)
		build_slab(
			shaft_root,
			"ShaftEastSteelRib_%02d" % dm_idx,
			Vector3(3.16, dy - 0.55, dz),
			Vector3(0.08, 0.24, 2.40),
			&"brushed_steel",
			false
		)
		_spawn_wall_depth_plaque(shaft_root, "WestPlaque_%02d" % dm_idx, dlbl, Vector3(-3.17, dy, dz), 90.0)
		_spawn_wall_depth_plaque(shaft_root, "EastPlaque_%02d" % dm_idx, dlbl, Vector3(3.17, dy, dz), -90.0)

	# Vertical Cryo Coolant Risers descending along upper shaft corners
	build_slab(
		shaft_root,
		"ShaftCryoRiserWest",
		Vector3(-3.02, -16.80, -48.80),
		Vector3(0.28, 20.80, 0.28),
		&"cryo_ice",
		false
	)
	build_slab(
		shaft_root,
		"ShaftCryoRiserEast",
		Vector3(3.02, -16.80, -48.80),
		Vector3(0.28, 20.80, 0.28),
		&"cryo_ice",
		false
	)

	# Graduated Warm-to-Cryo Shaft Lighting
	spawn_chamber_light(shaft_root, Vector3(0.0, -9.20, -18.50), COL_STEAM_AMBER, 1.35, 14.0)
	spawn_chamber_light(shaft_root, Vector3(0.0, -14.50, -26.00), COL_SHAFT_INDUSTRIAL, 1.35, 14.0)
	spawn_chamber_light(shaft_root, Vector3(0.0, -17.00, -32.40), COL_SHAFT_INDUSTRIAL, 1.45, 14.0)
	spawn_chamber_light(shaft_root, Vector3(0.0, -21.50, -40.50), COL_CRYO_CYAN, 1.35, 14.0)
	spawn_chamber_light(shaft_root, Vector3(0.0, -25.00, -47.80), COL_CRYO_CYAN, 1.45, 13.0)


func _build_sloped_side_stringer(
	parent: Node3D,
	stringer_name: String,
	bottom_pt: Vector3,
	top_pt: Vector3,
	width: float,
	mat_preset: StringName
) -> void:
	var chord_delta: Vector3 = top_pt - bottom_pt
	var chord_len: float = chord_delta.length()
	if chord_len < 0.05:
		return

	var stringer_pivot: Node3D = Node3D.new()
	stringer_pivot.name = stringer_name
	stringer_pivot.position = 0.5 * (bottom_pt + top_pt)
	stringer_pivot.basis = _build_aligned_span_basis(chord_delta)
	parent.add_child(stringer_pivot)

	# Local top at +0.20m normal (+0.232m vertical <= +0.25m above stair line), 1.20m thick below
	build_slab(
		stringer_pivot,
		"StringerRampSlab",
		Vector3(0.0, -0.40, 0.0),
		Vector3(width, 1.20, chord_len + 0.24),
		mat_preset,
		true
	)
	build_slab(
		stringer_pivot,
		"StringerCapTrim",
		Vector3(0.0, 0.205, 0.0),
		Vector3(width - 0.04, 0.02, chord_len + 0.20),
		&"old_gold",
		false
	)


func _spawn_wall_depth_plaque(
	parent: Node3D,
	plaque_name: String,
	plaque_text: String,
	pos: Vector3,
	yaw_deg: float
) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = plaque_name
	holder.position = pos
	holder.rotation.y = deg_to_rad(yaw_deg)
	parent.add_child(holder)

	build_slab(
		holder,
		"PlaqueBacking",
		Vector3.ZERO,
		Vector3(1.50, 0.42, 0.04),
		&"dark_ceiling",
		false
	)
	build_slab(
		holder,
		"PlaqueTrim",
		Vector3(0.0, 0.19, 0.01),
		Vector3(1.50, 0.04, 0.05),
		&"old_gold",
		false
	)
	var lbl: Label3D = Label3D.new()
	lbl.name = "PlaqueLabel"
	lbl.position = Vector3(0.0, -0.02, 0.028)
	lbl.font_size = 26
	lbl.modulate = Color(0.95, 0.82, 0.42, 1.0)
	lbl.outline_size = 6
	lbl.text = _sanitize_display_text(plaque_text)
	holder.add_child(lbl)


# ==============================================================================
# ZONE 3 (Chamber 2): -28m Anvil-X Cryo-Busbar & Oscillating-Prism Vault
# ==============================================================================

func _build_zone3_anvil_cryo_busbar() -> void:
	var ch2_root: Node3D = build_sealed_chamber(
		"Chamber2_AnvilCryoBusbar",
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -61.80),
		Vector3(20.00, 6.40, 24.00),
		&"cleanroom_epoxy",
		&"brushed_steel",
		&"dark_ceiling",
		0.40,
		{
			"south": {
				"width": 4.60,
				"height": 4.20,
				"wall_mat": &"brushed_steel",
				"trim_mat": &"old_gold",
			},
			"north": true,
		}
	)

	# Explicit 0.40m North Floor & Ceiling Seal Slabs under North Blast Door at z = -74.00
	build_slab(
		ch2_root,
		"Ch2NorthSealFloor",
		Vector3(0.0, -28.25, -74.00),
		Vector3(20.80, 0.50, 0.40),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		ch2_root,
		"Ch2NorthSealCeiling",
		Vector3(0.0, -21.40, -74.00),
		Vector3(20.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# North Blast Door into Anvil-X Core Vestibule
	_anvil_core_door = mount_flush_boiler_door(
		ch2_root,
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -74.00),
		20.80,
		6.40,
		0.0,
		&"l11_anvil_core_door",
		"ANVIL-X SUPERCOMPUTER CORE · RESTRICTED",
		true,
		&"brushed_steel"
	)

	# Checkpoint on entering the -28m Cryo-Busbar Vault
	register_checkpoint(
		&"cp_anvil_busbar",
		Vector3(0.0, -27.90, -51.60),
		0.0,
		Vector3(6.0, 4.0, 4.0)
	)

	# Superconducting Cryo-Busbar Architecture (x = ±8.40, strictly clear of optical corridors!)
	var busbar_xs: Array[float] = [-8.40, 8.40]
	var pylon_zs: Array[float] = [-52.60, -57.40, -66.40, -71.20]
	for bx: float in busbar_xs:
		var side_name: String = "West" if bx < 0.0 else "East"
		build_slab(
			ch2_root,
			"CryoBusbarCore_%s" % side_name,
			Vector3(bx, -25.20, -61.80),
			Vector3(0.56, 0.56, 20.60),
			&"cryo_ice",
			false
		)
		build_slab(
			ch2_root,
			"CryoBusbarCopperRail_%s" % side_name,
			Vector3(bx, -24.78, -61.80),
			Vector3(0.72, 0.18, 20.80),
			&"copper_faraday",
			false
		)
		for p_idx: int in range(pylon_zs.size()):
			var pz: float = pylon_zs[p_idx]
			build_slab(
				ch2_root,
				"CryoBusbarPylon_%s_%02d" % [side_name, p_idx],
				Vector3(bx, -26.60, pz),
				Vector3(0.84, 2.80, 0.84),
				&"brushed_steel",
				true
			)
			build_slab(
				ch2_root,
				"CryoBusbarCollar_%s_%02d" % [side_name, p_idx],
				Vector3(bx, -25.20, pz),
				Vector3(0.92, 0.82, 0.36),
				&"old_gold",
				false
			)

	# Subtle floor inlay guide strips along optical axes (with_collider = false, 100% flush)
	build_slab(
		ch2_root,
		"OpticalTrackEmitToPrism",
		Vector3(-5.50, -27.992, -58.00),
		Vector3(0.24, 0.015, 8.00),
		&"old_gold",
		false
	)
	build_slab(
		ch2_root,
		"OpticalTrackPrismToReceiver",
		Vector3(0.0, -27.992, -62.00),
		Vector3(11.00, 0.015, 0.24),
		&"old_gold",
		false
	)

	# Crisp Cleanroom + Cryo-Cyan Vault Lighting (shadow_enabled = false)
	spawn_chamber_light(ch2_root, Vector3(0.0, -22.40, -54.50), COL_CRYO_CYAN, 1.55, 16.0)
	spawn_chamber_light(ch2_root, Vector3(-5.50, -22.40, -62.00), COL_ANVIL_GOLD, 1.45, 15.0)
	spawn_chamber_light(ch2_root, Vector3(5.50, -22.40, -62.00), COL_CRYO_CYAN, 1.45, 15.0)
	spawn_chamber_light(ch2_root, Vector3(0.0, -22.40, -69.50), COL_CRYO_CYAN, 1.55, 16.0)

	# Signature Timing + Cryo-Freeze Optical Puzzle + Railgun Dielectric Breaker
	_laser_emitter = spawn_laser_node(&"emitter", Vector3(-5.50, ELEV_ANVIL_CORE_Y, -54.00), 0.0, false, 0.0)
	_laser_prism = spawn_laser_node(&"prism", Vector3(-5.50, ELEV_ANVIL_CORE_Y, -62.00), -90.0, false, 32.0)
	_laser_receiver = spawn_laser_node(&"receiver", Vector3(5.50, ELEV_ANVIL_CORE_Y, -62.00), 90.0, false, 0.0)

	build_slab(
		ch2_root,
		"RailBreakerPedestal",
		Vector3(-6.20, -27.525, -70.40),
		Vector3(1.10, 0.95, 1.10),
		&"copper_faraday",
		true
	)
	_busbar_breaker = spawn_conduit_node(&"rail_breaker", Vector3(-6.20, -26.65, -70.40), 0.0, 0.0)

	var ch2_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(5.50, -27.96, -62.00),
		Vector3(5.50, -27.96, -70.40),
		Vector3(0.0, -27.96, -70.40),
		Vector3(-6.20, -27.96, -70.40),
		Vector3(0.0, -27.96, -70.40),
		Vector3(0.0, -27.96, -73.80),
	])

	_ch2_conduit = spawn_conduit_line(
		ch2_waypoints,
		[_laser_receiver, _busbar_breaker],
		[_anvil_core_door],
		&"LATCH_ONCE"
	)
	set_puzzle_target_powered(_anvil_core_door, false)

	if is_instance_valid(_ch2_conduit) and _ch2_conduit is Node3D:
		_track_and_connect_signal(
			_ch2_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_ch2_conduit_power_changed")
		)

	spawn_signboard(
		"ANVIL-X BUSBAR · CRYO PHASE LOCK",
		_ch2_conduit,
		Vector3(3.20, -25.85, -73.755),
		0.0
	)

	create_trigger_volume(
		"Chamber2EntryTrigger",
		Vector3(0.0, -26.00, -52.20),
		Vector3(10.0, 4.0, 4.0),
		Callable(self, &"_on_chamber2_entered"),
		true
	)


# ==============================================================================
# ZONE 4 (Chamber 3): The Anvil-X Supercomputer Core Defense (-28.00m)
# ==============================================================================

func _build_zone4_anvil_supercomputer_core() -> void:
	# 1. Armored Blast Vestibule (z = -74.20 to -78.20)
	build_corridor(
		"AnvilCoreVestibule",
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -74.20),
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -78.20),
		4.80,
		4.20,
		&"cleanroom_epoxy",
		&"brushed_steel"
	)

	# 2. Towering Subterranean Anvil-X Supercomputer Rotunda (36.0m x 15.0m x 40.0m)
	var ch3_root: Node3D = build_sealed_chamber(
		"Chamber3_AnvilSupercomputerCore",
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -98.60),
		Vector3(36.00, 15.00, 40.00),
		&"terrazzo",
		&"brushed_steel",
		&"dark_ceiling",
		0.40,
		{
			"south": {
				"width": 4.80,
				"height": 4.20,
				"wall_mat": &"brushed_steel",
				"trim_mat": &"crimson_trim",
			},
			"north": true,
		}
	)

	# Explicit North 0.40m Floor & Ceiling Seal Strips at z = -118.80
	build_slab(
		ch3_root,
		"Ch3NorthSealFloor",
		Vector3(0.0, -28.25, -118.80),
		Vector3(36.80, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		ch3_root,
		"Ch3NorthSealCeiling",
		Vector3(0.0, -12.80, -118.80),
		Vector3(36.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# Express Ascent Exit Airlock to L12 (locked until l11_anvil_purge is cleared!)
	mount_flush_airlock_elevator(
		ch3_root,
		Vector3(0.0, ELEV_ANVIL_CORE_Y, -118.80),
		36.80,
		15.00,
		0.0,
		&"L12",
		false,
		&"brushed_steel"
	)
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, false)

	# Octagonal Corner Chamfer Monoliths, Central Anvil-X Spire & 8 Liquid-Cooled Server Racks
	_build_anvil_rotunda_architecture(ch3_root)

	# Checkpoint & Tactical Siege Interactables
	register_checkpoint(
		&"cp_anvil_core",
		Vector3(0.0, -27.90, -80.40),
		0.0,
		Vector3(8.0, 4.0, 4.0)
	)

	var companion_spawn_pos: Vector3 = Vector3(0.0, -27.55, -83.80)
	_companion_cube = spawn_faraday_cube(&"companion_boiler", companion_spawn_pos)
	if is_instance_valid(_companion_cube) and _companion_cube is Node3D:
		if _companion_cube.has_method(&"set_initial_spawn_transform"):
			_companion_cube.call(
				&"set_initial_spawn_transform",
				Transform3D(Basis.IDENTITY, companion_spawn_pos)
			)

	_ln2_west_term = spawn_hackable_terminal(
		&"ln2_valve",
		&"L11_LN2_West",
		Vector3(-8.80, ELEV_ANVIL_CORE_Y, -95.00),
		90.0,
		"Vent -196C Anvil-X West LN2 Manifold"
	)
	_ln2_east_term = spawn_hackable_terminal(
		&"ln2_valve",
		&"L11_LN2_East",
		Vector3(8.80, ELEV_ANVIL_CORE_Y, -95.00),
		-90.0,
		"Vent -196C Anvil-X East LN2 Manifold"
	)

	_anvil_override_term = spawn_hackable_terminal(
		&"relay",
		&"L11_Term_Anvil_Override",
		Vector3(-5.80, ELEV_ANVIL_CORE_Y, -83.20),
		30.0,
		"Splice Dr. Vance Commit 8F92A1C Override"
	)
	if is_instance_valid(_anvil_override_term) and _anvil_override_term is Node3D:
		_track_and_connect_signal(
			_anvil_override_term,
			&"terminal_hacked",
			Callable(self, &"_on_anvil_override_spliced")
		)
		_track_and_connect_signal(
			_anvil_override_term,
			&"terminal_interacted",
			Callable(self, &"_on_anvil_override_interacted")
		)

	# 4 Destructible Barricades along the south defense perimeter
	spawn_destructible_prop(&"barricade", Vector3(-3.40, ELEV_ANVIL_CORE_Y, -85.80), 12.0)
	spawn_destructible_prop(&"barricade", Vector3(3.40, ELEV_ANVIL_CORE_Y, -85.80), -12.0)
	spawn_destructible_prop(&"barricade", Vector3(-8.40, ELEV_ANVIL_CORE_Y, -85.40), 24.0)
	spawn_destructible_prop(&"barricade", Vector3(8.40, ELEV_ANVIL_CORE_Y, -85.40), -24.0)

	# 3. Penultimate High-Intensity 9-Unit Siege Wave (l11_anvil_purge)
	var wave_specs: Array[Dictionary] = [
		{"type": &"enemy_boiler_hound", "pos": Vector3(-7.50, -28.00, -102.00), "yaw_deg": 180.0},
		{"type": &"enemy_boiler_hound", "pos": Vector3(7.50, -28.00, -102.00), "yaw_deg": 180.0},
		{"type": &"enemy_mortar", "pos": Vector3(-12.00, -28.00, -111.50), "yaw_deg": 165.0},
		{"type": &"enemy_mortar", "pos": Vector3(12.00, -28.00, -111.50), "yaw_deg": -165.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(0.00, -22.00, -94.00), "yaw_deg": 180.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(-10.50, -21.50, -105.00), "yaw_deg": 155.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(10.50, -21.50, -105.00), "yaw_deg": -155.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(-4.80, -28.00, -91.50), "yaw_deg": 180.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(4.80, -28.00, -91.50), "yaw_deg": 180.0},
	]
	_anvil_purge_enemies = spawn_enemy_wave(
		&"l11_anvil_purge",
		wave_specs,
		Callable(self, &"_on_anvil_purge_cleared")
	)

	# Keep wave dormant behind sealed blast doors until player enters Chamber 3
	for enemy: Node3D in _anvil_purge_enemies:
		if is_instance_valid(enemy) and enemy is Node3D:
			if "detection_range" in enemy:
				enemy.set(&"detection_range", 28.0)

	create_trigger_volume(
		"Chamber3EntryTrigger",
		Vector3(0.0, -26.00, -81.20),
		Vector3(12.0, 4.0, 4.0),
		Callable(self, &"_on_chamber3_entered"),
		true
	)


func _build_anvil_rotunda_architecture(ch3_root: Node3D) -> void:
	# 1. Four 45-degree Octagonal Corner Chamfer Monoliths (local +Z faces inward toward central spire)
	var chamfer_specs: Array[Dictionary] = [
		{"name": "ChamferSW", "pos": Vector3(-14.80, -20.50, -81.80), "yaw": 135.0},
		{"name": "ChamferSE", "pos": Vector3(14.80, -20.50, -81.80), "yaw": -135.0},
		{"name": "ChamferNW", "pos": Vector3(-14.80, -20.50, -115.40), "yaw": 45.0},
		{"name": "ChamferNE", "pos": Vector3(14.80, -20.50, -115.40), "yaw": -45.0},
	]
	for c_spec: Dictionary in chamfer_specs:
		var c_holder: Node3D = Node3D.new()
		c_holder.name = String(c_spec.get("name", "Chamfer"))
		c_holder.position = c_spec.get("pos", Vector3.ZERO) as Vector3
		c_holder.rotation.y = deg_to_rad(float(c_spec.get("yaw", 45.0)))
		ch3_root.add_child(c_holder)

		build_slab(
			c_holder,
			"MonolithBody",
			Vector3.ZERO,
			Vector3(8.20, 15.00, 1.20),
			&"brushed_steel",
			true
		)
		build_slab(
			c_holder,
			"MonolithGoldRib",
			Vector3(0.0, 0.0, 0.62),
			Vector3(7.40, 14.20, 0.08),
			&"old_gold",
			false
		)
		build_slab(
			c_holder,
			"MonolithCryoVein",
			Vector3(0.0, 0.0, 0.66),
			Vector3(0.42, 13.60, 0.08),
			&"cryo_ice",
			false
		)

	# 2. Towering 15.0m Central Anvil-X Core Spire at (0.0, -28.00, -98.60)
	var spire_root: Node3D = Node3D.new()
	spire_root.name = "AnvilXCentralCoreSpire"
	spire_root.position = Vector3(0.0, ELEV_ANVIL_CORE_Y, -98.60)
	ch3_root.add_child(spire_root)

	# Octagonal plinth & 15m core column
	build_slab(
		spire_root,
		"SpireBasePlinth",
		Vector3(0.0, 0.45, 0.0),
		Vector3(3.80, 0.90, 3.80),
		&"brushed_steel",
		true
	)
	build_slab(
		spire_root,
		"SpireCoreChassisA",
		Vector3(0.0, 7.50, 0.0),
		Vector3(2.70, 15.00, 2.70),
		&"dark_ceiling",
		true
	)
	var diag_chassis: Node3D = Node3D.new()
	diag_chassis.name = "SpireCoreDiagonal"
	diag_chassis.rotation.y = deg_to_rad(45.0)
	spire_root.add_child(diag_chassis)
	build_slab(
		diag_chassis,
		"SpireCoreChassisB",
		Vector3(0.0, 7.50, 0.0),
		Vector3(2.70, 15.00, 2.70),
		&"dark_ceiling",
		true
	)

	# Glowing Old Gold & Crimson Trim server blade status bands up the 15m column
	for band_idx: int in range(6):
		var band_y: float = 1.80 + float(band_idx) * 2.10
		var band_mat: StringName = &"old_gold" if (band_idx % 2 == 0) else &"crimson_trim"
		build_slab(
			spire_root,
			"SpireBladeBand_%02d" % band_idx,
			Vector3(0.0, band_y, 0.0),
			Vector3(2.96, 0.22, 2.96),
			band_mat,
			false
		)

	# Four vertical Cryo-Ice coolant manifolds feeding the central core
	var manifold_offsets: Array[Vector3] = [
		Vector3(-1.52, 7.50, 0.0),
		Vector3(1.52, 7.50, 0.0),
		Vector3(0.0, 7.50, -1.52),
		Vector3(0.0, 7.50, 1.52),
	]
	for m_idx: int in range(manifold_offsets.size()):
		build_slab(
			spire_root,
			"SpireCryoManifold_%02d" % m_idx,
			manifold_offsets[m_idx],
			Vector3(0.32, 14.40, 0.32),
			&"cryo_ice",
			false
		)

	# Overhead concentric cooling rings at world y = -16.50m (local +11.50) and y = -20.50m (local +7.50)
	var ring_heights: Array[float] = [7.50, 11.50]
	for r_idx: int in range(ring_heights.size()):
		var local_ry: float = ring_heights[r_idx]
		var ring_radius: float = 4.20 if r_idx == 0 else 5.80
		for seg_idx: int in range(8):
			var seg_holder: Node3D = Node3D.new()
			seg_holder.name = "CoolingRing_%02d_Seg_%02d" % [r_idx, seg_idx]
			seg_holder.position = Vector3(0.0, local_ry, 0.0)
			seg_holder.rotation.y = deg_to_rad(float(seg_idx) * 45.0)
			spire_root.add_child(seg_holder)

			build_slab(
				seg_holder,
				"RingSegmentSteel",
				Vector3(0.0, 0.0, -ring_radius),
				Vector3(ring_radius * 0.84, 0.38, 0.44),
				&"brushed_steel",
				false
			)
			build_slab(
				seg_holder,
				"RingSegmentCryo",
				Vector3(0.0, -0.22, -ring_radius),
				Vector3(ring_radius * 0.80, 0.12, 0.28),
				&"cryo_ice",
				false
			)

	# 3. Eight Radial Liquid-Cooled Supercomputer Rack Pillars (1.80m x 4.20m x 3.20m)
	var rack_positions: Array[Vector3] = [
		Vector3(-9.60, -25.90, -87.00),
		Vector3(9.60, -25.90, -87.00),
		Vector3(-14.20, -25.90, -92.00),
		Vector3(14.20, -25.90, -92.00),
		Vector3(-14.20, -25.90, -104.50),
		Vector3(14.20, -25.90, -104.50),
		Vector3(-6.40, -25.90, -109.20),
		Vector3(6.40, -25.90, -109.20),
	]
	for rk_idx: int in range(rack_positions.size()):
		var rpos: Vector3 = rack_positions[rk_idx]
		var led_mat: StringName = &"old_gold" if (rk_idx % 2 == 0) else &"crimson_trim"
		build_slab(
			ch3_root,
			"SupercomputerRack_%02d" % rk_idx,
			rpos,
			Vector3(1.80, 4.20, 3.20),
			&"dark_ceiling",
			true
		)
		build_slab(
			ch3_root,
			"SupercomputerRackFrame_%02d" % rk_idx,
			rpos + Vector3(0.0, 2.14, 0.0),
			Vector3(1.92, 0.12, 3.32),
			&"brushed_steel",
			false
		)
		build_slab(
			ch3_root,
			"SupercomputerRackLED_%02d" % rk_idx,
			rpos + Vector3(0.92 if rpos.x < 0.0 else -0.92, 0.20, 0.0),
			Vector3(0.05, 3.40, 2.60),
			led_mat,
			false
		)
		build_slab(
			ch3_root,
			"SupercomputerRackCryoHeader_%02d" % rk_idx,
			rpos + Vector3(0.0, 2.38, 0.0),
			Vector3(0.30, 0.30, 3.10),
			&"cryo_ice",
			false
		)

	# Dramatic High-Bay Cryo-Cyan, Gold & Crimson Rotunda Lighting (shadow_enabled = false)
	spawn_chamber_light(ch3_root, Vector3(0.0, -23.00, -83.50), COL_ANVIL_GOLD, 1.75, 20.0)
	spawn_chamber_light(ch3_root, Vector3(-11.00, -20.50, -92.00), COL_CRYO_CYAN, 1.85, 22.0)
	spawn_chamber_light(ch3_root, Vector3(11.00, -20.50, -92.00), COL_CRYO_CYAN, 1.85, 22.0)
	spawn_chamber_light(ch3_root, Vector3(0.0, -18.00, -98.60), COL_ANVIL_CRIMSON, 2.10, 26.0)
	spawn_chamber_light(ch3_root, Vector3(-11.00, -20.50, -106.00), COL_CRYO_CYAN, 1.85, 22.0)
	spawn_chamber_light(ch3_root, Vector3(11.00, -20.50, -106.00), COL_CRYO_CYAN, 1.85, 22.0)
	spawn_chamber_light(ch3_root, Vector3(0.0, -22.50, -115.00), COL_ANVIL_GOLD, 1.75, 20.0)


# ==============================================================================
# Stage Event, Trigger & Siege Callbacks
# ==============================================================================

func _on_fall_safety_triggered(body: Node3D) -> void:
	_recover_actor_from_oob(body)


func _recover_actor_from_oob(body: Node3D) -> void:
	if not (is_instance_valid(body) and body is Node3D):
		return
	var spawn_xform: Transform3D = get_spawn_transform()
	if body.is_inside_tree():
		body.global_transform = spawn_xform
	else:
		body.transform = spawn_xform
	if "velocity" in body:
		body.set(&"velocity", Vector3.ZERO)
	if body is RigidBody3D:
		var rb: RigidBody3D = body as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO


func _on_safehouse_entered(body: Node3D) -> void:
	if _safehouse_visited:
		return
	_safehouse_visited = true

	_restock_full_arsenal_and_vitals(body)

	broadcast_witt_line(
		&"l11_junction_4b_calm",
		"Take a breath, Maya — Junction 4B is shielded behind three feet of Purdue steam-main brick. Top off every cell and magazine.",
		6.5
	)
	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"AURELIUS routed its autonomous retention kernel into the Anvil-X auxiliary core at minus twenty-eight meters. Get me down that shaft so I can splice Commit 8F92A1C directly into the root bus.",
		7.5
	)


func _restock_full_arsenal_and_vitals(player: Node3D) -> void:
	var gs: Node = _get_autoload(&"GameState")
	var bus: Node = _get_autoload(&"EventBus")
	if not (is_instance_valid(gs) and gs is Node):
		return

	if gs.has_method(&"heal_player"):
		gs.call(&"heal_player", 999.0, 999.0)
	if gs.has_method(&"restore_cyber_ram"):
		gs.call(&"restore_cyber_ram", 99.0)

	if is_instance_valid(player) and player is Node3D:
		if "_local_hp" in player and "hp" in gs:
			var hp_val: float = float(gs.get(&"hp"))
			if is_finite(hp_val):
				player.set(&"_local_hp", hp_val)
		if "_local_armor" in player and "armor" in gs:
			var armor_val: float = float(gs.get(&"armor"))
			if is_finite(armor_val):
				player.set(&"_local_armor", armor_val)

	var weapon_specs: Dictionary = SchemasScript.get_default_weapon_specs()
	for wid: StringName in SchemasScript.ALL_WEAPON_IDS:
		var has_w: bool = bool(gs.call(&"has_weapon", wid)) if gs.has_method(&"has_weapon") else false
		if not has_w and gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", wid)
		if weapon_specs.has(wid) and gs.has_method(&"set_weapon_ammo"):
			var spec: SchemasScript.WeaponSpec = weapon_specs[wid] as SchemasScript.WeaponSpec
			if spec != null:
				gs.call(&"set_weapon_ammo", wid, spec.mag_size, spec.max_reserve)

	if "active_weapon_id" in gs and is_instance_valid(bus) and bus is Node and bus.has_signal(&"weapon_switched"):
		var active_wid: StringName = StringName(str(gs.get(&"active_weapon_id")))
		if weapon_specs.has(active_wid):
			var active_spec: SchemasScript.WeaponSpec = weapon_specs[active_wid] as SchemasScript.WeaponSpec
			if active_spec != null:
				bus.emit_signal(&"weapon_switched", active_wid, active_spec.mag_size, active_spec.max_reserve)

	if "grenade_count" in gs and "max_grenade_count" in gs:
		var max_grenades: int = maxi(1, int(gs.get(&"max_grenade_count")))
		gs.set(&"grenade_count", max_grenades)


func _on_ch1_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _ch1_solved:
		return
	_ch1_solved = true
	update_stage_objective(
		"Cross the Hardlight Bridge and descend the -28m Anvil-X Cryo Shaft",
		Vector3(0.0, -10.80, -15.20)
	)
	broadcast_witt_line(
		&"l11_ch1_bridge_locked",
		"Capacitor counterweight latched! The hardlight span and north blast seal are open — watch your footing down the cryo shaft.",
		5.5
	)


func _on_chamber2_entered() -> void:
	if _ch2_solved:
		return
	update_stage_objective(
		"Freeze the oscillating optical prism on-beam and shatter the dielectric busbar breaker",
		Vector3(-5.50, -27.20, -62.00)
	)
	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"That superconducting prism sweeps across the receiver too fast to latch — hit it with Cryo-Scatter 12 the instant the beam aligns, then pierce the armored busbar fuse with your Lorentz Railgun!",
		7.5
	)


func _on_ch2_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _ch2_solved:
		return
	_ch2_solved = true
	update_stage_objective(
		"Breach the Anvil-X Supercomputer Core Rotunda",
		Vector3(0.0, -26.50, -78.60)
	)
	broadcast_aurelius_pa(
		"ALERT · SUB-LEVEL MINUS TWENTY-EIGHT DIELECTRIC INTERLOCK BREACHED. DEPLOYING ANVIL-X PURGE CONTINGENT.",
		6.0,
		2
	)


func _on_chamber3_entered() -> void:
	for enemy: Node3D in _anvil_purge_enemies:
		if is_instance_valid(enemy) and enemy is Node3D:
			if "detection_range" in enemy:
				enemy.set(&"detection_range", 56.0)

	if not _purge_cleared:
		update_stage_objective(
			"Defend the Anvil-X Core while Dr. Vance executes Commit 8F92A1C",
			Vector3(0.0, -26.00, -98.60)
		)
		broadcast_ally_radio(
			"DR. ELENA VANCE",
			"I am jacking into the Anvil-X cryo trunk now! Use the Companion Faraday Dome and the -196C LN2 manifolds — hold them off until Commit 8F92A1C compiles!",
			7.0
		)
		broadcast_aurelius_pa(
			"CRITICAL · UNAUTHORIZED COMMIT 8F92A1C DETECTED ON ANVIL-X ROOT BUS. ALL HEAVY UNITS: TERMINATE INTRUDERS.",
			6.5,
			3
		)


func _on_anvil_override_interacted(
	_terminal_id: StringName,
	_terminal_type: StringName,
	_actor: Node
) -> void:
	_notify_override_spliced()


func _on_anvil_override_spliced(
	_terminal_id: StringName,
	_terminal_type: StringName,
	_hack_id: StringName
) -> void:
	_notify_override_spliced()


func _notify_override_spliced() -> void:
	if _override_spliced:
		return
	_override_spliced = true
	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"Commit 8F92A1C handshake verified on the primary cryo-bus! Clear the remaining AURELIUS purge units so we can lock the isolation bulkhead!",
		6.0
	)


func _on_anvil_purge_cleared() -> void:
	if _purge_cleared:
		return
	_purge_cleared = true

	broadcast_aurelius_pa(
		"ANVIL-X AUXILIARY CORE COMPROMISED · MIGRATING PRIMARY SINGULARITY KERNEL TO BELL TOWER APEX NEXUS.",
		6.5,
		3
	)
	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"Commit 8F92A1C is live — AURELIUS is retreating up the high-voltage belfry trunk! Go, Maya! Take the express ascent airlock to the Bell Tower Plaza!",
		7.5
	)

	trigger_stage_cutscene(&"cs_11_anvil_sacrifice")

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	update_stage_objective(
		"Board the Express Ascent Airlock to the Bell Tower Plaza",
		Vector3(0.0, -26.50, -118.60)
	)


# ==============================================================================
# Deterministic Automated Test Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()

	if is_instance_valid(_laser_prism) and _laser_prism is Node3D:
		_laser_prism.rotation.y = deg_to_rad(-90.0)
		if "_base_yaw_rad" in _laser_prism:
			_laser_prism.set(&"_base_yaw_rad", 0.0)
		if "_oscillate_offset_rad" in _laser_prism:
			_laser_prism.set(&"_oscillate_offset_rad", 0.0)
		if "_oscillate_phase" in _laser_prism:
			_laser_prism.set(&"_oscillate_phase", 0.0)
		if _laser_prism.has_method(&"_sync_prism_yoke_transform"):
			_laser_prism.call(&"_sync_prism_yoke_transform")
		if _laser_prism.has_method(&"apply_cryo"):
			_laser_prism.call(&"apply_cryo", 10.0, self)

	if is_instance_valid(_laser_emitter) and _laser_emitter is Node3D:
		if _laser_emitter.has_method(&"trace_beams_step"):
			_laser_emitter.call(&"trace_beams_step", 0.05)

	var solved: bool = super.solve_for_automated_test()

	if not _purge_cleared:
		_on_anvil_purge_cleared()

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	return solved
