class_name L04_FountainCryoSubstation
extends "res://levels/CampaignStageBase.gd"
## Level L04 · Minus One-Ninety-Six (ACT I · Wade Chiller & Engineering Fountain Rim).
## Three-zone sub-zero cryogenic engineering puzzle & mini-boss arena along the X = 35.00m spine:
##   - Zone 1: Wade Sub-Surface Chiller Manifold (Y = -6.00m, Z = -92.00m .. -114.40m) —
##     Cryo-Scatter 12 workbench acquisition and 75 C high-pressure steam rupture thermal seal.
##   - Zone 2: Runaway 4.2m Exhaust Fan & Optical Latch Shaft (Y = -6.00m .. 0.00m, Z = -114.40m .. -140.00m) —
##     Prof. Witt cryo observation booth, sub-vault LN2 resupply valve, Portal x Cryo optical
##     laser rotor latch, and hermetically sealed limestone surface ascent stairwell.
##   - Zone 3: Frosted 1:1 Engineering Fountain Rim (Y = 0.00m, X in [0.00m, 70.00m], Z = -140.00m .. -212.00m) —
##     cs_04_fountain_warden_glimpse cutscene arrival, 4 perimeter LN2 geyser valves, field safehouse,
##     Boiler-Hound + 2 Star-Stalker mini-boss clash, and Hovde Substation Exit Airlock to L05.

const StageVistaBuilderScript = preload("res://levels/components/StageVistaBuilder.gd")

const SPINE_X: float = 35.00
const SUB_FLOOR_Y: float = -6.00
const PLAZA_FLOOR_Y: float = 0.00

const WORKBENCH_POS: Vector3 = Vector3(31.80, -6.00, -98.50)
const WORKBENCH_MARKER_POS: Vector3 = Vector3(31.80, -5.00, -98.50)
const STEAM_JET_POS: Vector3 = Vector3(35.00, -4.02, -109.20)
const TURBINE_POS: Vector3 = Vector3(39.20, -3.95, -121.20)
const LASER_EMITTER_POS: Vector3 = Vector3(39.20, -6.00, -117.00)
const LASER_RECEIVER_POS: Vector3 = Vector3(39.20, -6.00, -125.40)
const OPTICAL_BEAM_HEIGHT_M: float = 1.05
const FOUNTAIN_CENTER_POS: Vector3 = Vector3(35.00, 0.00, -175.00)
const EXIT_AIRLOCK_WALL_POS: Vector3 = Vector3(35.00, 0.00, -211.80)
const EXIT_OBJECTIVE_MARKER_POS: Vector3 = Vector3(35.00, 1.40, -210.20)


## Lightweight boolean-signal relay node tracking the Fountain mini-boss wave for PowerConduitLine.
class _WaveClearRelayNode extends Node3D:
	signal conduit_state_changed(node_id: StringName, is_active: bool)

	var node_id: StringName = &"L04_FOUNTAIN_WAVE_RELAY"
	var _powered: bool = false

	func set_powered(active: bool) -> void:
		if _powered == active:
			return
		_powered = active
		conduit_state_changed.emit(node_id, _powered)

	func is_powered() -> bool:
		return _powered

	func is_active() -> bool:
		return _powered


# ==============================================================================
# Stage Puzzle, Combat & Narrative Node References
# ==============================================================================
var _cryo_workbench: Node3D = null
var _steam_jet_node: Node3D = null
var _door_z1: Node3D = null
var _conduit_z1: Node3D = null

var _witt_booth: Node3D = null
var _exhaust_ln2_valve: Node3D = null
var _laser_emitter: Node3D = null
var _cryo_turbine_node: Node3D = null
var _laser_receiver: Node3D = null
var _door_z2: Node3D = null
var _conduit_z2: Node3D = null

var _fountain_landmark: Node3D = null
var _field_med_station: Node3D = null
var _fountain_ln2_valves: Array[Node3D] = []
var _fountain_wave_enemies: Array[Node3D] = []
var _fountain_wave_relay: _WaveClearRelayNode = null
var _exit_conduit: Node3D = null

var _cryo_pickup_announced: bool = false
var _z1_seal_opened_announced: bool = false
var _z2_witt_briefing_played: bool = false
var _z2_optical_latched_announced: bool = false
var _fountain_arrival_triggered: bool = false
var _fountain_wave_cleared_handled: bool = false


# ==============================================================================
# Lifecycle & Configuration
# ==============================================================================

func _init() -> void:
	_configure_stage()


func _configure_stage() -> void:
	level_id = &"L04"
	level_index = 4
	stage_title = "Minus One-Ninety-Six"
	stage_subtitle = "ACT I · WADE CHILLER & ENGINEERING FOUNTAIN RIM"
	is_outdoor_stage = true


func _exit_tree() -> void:
	_cryo_workbench = null
	_steam_jet_node = null
	_door_z1 = null
	_conduit_z1 = null
	_witt_booth = null
	_exhaust_ln2_valve = null
	_laser_emitter = null
	_cryo_turbine_node = null
	_laser_receiver = null
	_door_z2 = null
	_conduit_z2 = null
	_fountain_landmark = null
	_field_med_station = null
	_fountain_ln2_valves.clear()
	_fountain_wave_enemies.clear()
	_fountain_wave_relay = null
	_exit_conduit = null
	super._exit_tree()


func _build_stage() -> void:
	_configure_stage()

	_build_zone_1_wade_chiller_manifold()
	_build_zone_2_exhaust_optical_shaft()
	_build_zone_3_engineering_fountain_rim()

	_enforce_shadowless_local_lights(self)


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	update_stage_objective(
		"Acquire the Cryo-Scatter 12 at the Wade Chiller Workbench and freeze the ruptured steam main",
		WORKBENCH_MARKER_POS
	)
	broadcast_aurelius_pa(
		"AURELIUS THERMAL ADVISORY · Sub-surface Wade LN2 manifold pressure nominal · unauthorized personnel detected in Chiller Vault Four.",
		6.5,
		2
	)


func on_checkpoint_restored(checkpoint_id: StringName, _player: Node3D = null) -> void:
	if checkpoint_id == &"cp_exhaust_fan" or checkpoint_id == &"cp_fountain_rim":
		_grant_cryo_scatter_in_game_state()
		_permanently_freeze_conduit_node(_steam_jet_node)
		if is_instance_valid(_conduit_z1) and _conduit_z1 is Node3D and _conduit_z1.has_method(&"evaluate_logic"):
			_conduit_z1.call(&"evaluate_logic")
		if is_instance_valid(_door_z1) and _door_z1 is Node3D:
			set_puzzle_target_powered(_door_z1, true)

	if checkpoint_id == &"cp_fountain_rim":
		_permanently_freeze_conduit_node(_cryo_turbine_node)
		if is_instance_valid(_laser_receiver) and _laser_receiver is Node3D:
			if _laser_receiver.has_method(&"force_instant_charge"):
				_laser_receiver.call(&"force_instant_charge")
			elif _laser_receiver.has_method(&"set_powered"):
				_laser_receiver.call(&"set_powered", true)
		if is_instance_valid(_conduit_z2) and _conduit_z2 is Node3D and _conduit_z2.has_method(&"evaluate_logic"):
			_conduit_z2.call(&"evaluate_logic")
		if is_instance_valid(_door_z2) and _door_z2 is Node3D:
			set_puzzle_target_powered(_door_z2, true)

	_poll_enemy_waves()


# ==============================================================================
# Zone 1 — Wade Sub-Surface Chiller Manifold (Y = -6.00m, Z = -92.00m .. -114.40m)
# ==============================================================================

func _build_zone_1_wade_chiller_manifold() -> void:
	var geo_root: Node3D = get_geometry_root()

	# 1. Sub-Chamber 1A: Entry & LN2 Dewar Workbench Bay (X in [28.60, 41.40], Z in [-104.40, -92.00])
	var north_portal_spec: Dictionary = {
		"width": 4.00,
		"height": 4.00,
		"offset": 0.0,
		"sill_y": 0.0,
		"trim_mat": &"copper_faraday",
	}
	var z1a_root: Node3D = build_sealed_chamber(
		"Zone1A_DewarWorkbenchBay",
		Vector3(SPINE_X, SUB_FLOOR_Y, -98.00),
		Vector3(12.00, 4.40, 12.00),
		&"concrete",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": north_portal_spec,
		}
	)

	# South Entry Airlock (Z in [-92.00, -91.60], 0.00mm flush with 1A East/West walls & Floor/Ceiling)
	mount_flush_airlock_elevator(
		geo_root,
		Vector3(SPINE_X, SUB_FLOOR_Y, -91.80),
		12.80,
		4.40,
		180.0,
		&"L03",
		true,
		&"concrete"
	)
	# EntryThresholdFloor bridges 1A Floor (Z <= -92.00) to CabEnclosureFloor (Z >= -91.74) with 0.00mm seam
	build_slab(
		z1a_root,
		"EntryThresholdFloor",
		Vector3(SPINE_X, -6.25, -91.87),
		Vector3(12.80, 0.50, 0.26),
		&"concrete",
		true
	)
	# EntryThresholdCeiling caps AirlockPortalWall_Entry across Z in [-92.00, -91.60]
	build_slab(
		z1a_root,
		"EntryThresholdCeiling",
		Vector3(SPINE_X, -1.40, -91.80),
		Vector3(12.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# Canonical Spawn Checkpoint
	register_checkpoint(&"spawn", Vector3(SPINE_X, -5.90, -93.80), 0.0)

	# Grounded LN2 Dewar Pressure Vessels, Frosted Copper Headers & Cryo-Scatter 12 Workbench
	_build_zone_1a_dewar_industrial_details(z1a_root)

	_cryo_workbench = spawn_workbench(
		WORKBENCH_POS,
		-55.0,
		SchemasScript.WEAPON_CRYO_SCATTER
	)
	create_trigger_volume(
		"Zone1A_CryoWorkbenchPickupTrigger",
		WORKBENCH_POS + Vector3(0.0, 1.10, 0.0),
		Vector3(3.80, 2.40, 3.80),
		Callable(self, &"_on_cryo_workbench_approached"),
		true
	)

	# 2. Sub-Chamber 1B: 75 C Steam Rupture Corridor (X in [32.60, 37.40], Z in [-114.00, -104.40])
	# Floor & Ceiling meet 1A's Floor (Z = -104.40) and NorthWall OverheadLintel (Y = -2.00, Z = -104.40) at 0.00mm!
	var z1b_root: Node3D = build_sealed_chamber(
		"Zone1B_SteamCorridor",
		Vector3(SPINE_X, SUB_FLOOR_Y, -109.20),
		Vector3(4.00, 4.00, 9.60),
		&"wet_tile",
		&"brushed_steel",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": true,
		}
	)
	_build_zone_1b_corridor_details(z1b_root)

	# Scalding 75 C High-Pressure Steam Rupture (-4.02 - 1.98 = -6.00m sits 0.00mm on wet-tile floor)
	_steam_jet_node = spawn_conduit_node(
		&"steam_jet",
		STEAM_JET_POS,
		0.0,
		14.0
	)

	# Flush BoilerKeyDoor between Zone 1B (Z = -114.00) and Zone 2A (Z = -114.40) + 0.00mm Thresholds
	build_slab(
		geo_root,
		"DoorZ1ThresholdFloor",
		Vector3(SPINE_X, -6.25, -114.20),
		Vector3(14.80, 0.50, 0.40),
		&"wet_tile",
		true
	)
	build_slab(
		geo_root,
		"DoorZ1ThresholdCeiling",
		Vector3(SPINE_X, -1.00, -114.20),
		Vector3(14.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)
	_door_z1 = mount_flush_boiler_door(
		geo_root,
		Vector3(SPINE_X, SUB_FLOOR_Y, -114.20),
		14.80,
		4.80,
		0.0,
		&"door_l04_thermal_seal",
		"Wade Exhaust Shaft · Thermal Interlock",
		true,
		&"brushed_steel"
	)

	var waypoints_z1: PackedVector3Array = PackedVector3Array([
		Vector3(SPINE_X, -5.98, -109.20),
		Vector3(36.75, -5.98, -109.20),
		Vector3(36.75, -5.98, -113.96),
		Vector3(36.45, -4.50, -113.96),
	])
	_conduit_z1 = spawn_conduit_line(
		waypoints_z1,
		[_steam_jet_node],
		[_door_z1],
		&"LATCH_ONCE"
	)
	if is_instance_valid(_conduit_z1) and _conduit_z1 is Node3D and _conduit_z1.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_conduit_z1,
			&"conduit_power_changed",
			Callable(self, &"_on_z1_conduit_power_changed")
		)

	spawn_signboard(
		"WADE LN2 MANIFOLD · THERMAL SEAL",
		_conduit_z1,
		Vector3(38.20, -3.55, -103.955),
		0.0
	)


func _build_zone_1a_dewar_industrial_details(z1a_root: Node3D) -> void:
	var details_root: Node3D = Node3D.new()
	details_root.name = "Zone1A_DewarDetails"
	z1a_root.add_child(details_root)

	# 4 Grounded Brushed-Steel LN2 Dewar Pressure Vessels on Concrete Plinths (East & West bays)
	var dewar_coords: Array[Vector3] = [
		Vector3(30.20, SUB_FLOOR_Y, -95.50),
		Vector3(39.80, SUB_FLOOR_Y, -95.50),
		Vector3(30.20, SUB_FLOOR_Y, -101.20),
		Vector3(39.80, SUB_FLOOR_Y, -101.20),
	]
	for idx: int in range(dewar_coords.size()):
		var base_p: Vector3 = dewar_coords[idx]
		var inward_sign: float = 1.0 if base_p.x < SPINE_X else -1.0
		# Concrete Anchor Plinth (Y in [-6.00, -5.72])
		build_slab(
			details_root,
			"DewarPlinth_%02d" % idx,
			base_p + Vector3(0.0, 0.14, 0.0),
			Vector3(1.68, 0.28, 1.68),
			&"concrete",
			true
		)
		# Old Gold Hazard Toe-Trim
		build_slab(
			details_root,
			"DewarHazardTrim_%02d" % idx,
			base_p + Vector3(0.0, 0.04, 0.0),
			Vector3(1.76, 0.08, 1.76),
			&"hazard_stripe",
			false
		)
		# Main Brushed-Steel Cryogenic Vessel Body (Y in [-5.72, -2.62])
		build_slab(
			details_root,
			"DewarVesselBody_%02d" % idx,
			base_p + Vector3(0.0, 1.83, 0.0),
			Vector3(1.24, 3.10, 1.24),
			&"brushed_steel",
			true
		)
		# Cryo-Ice Rime Accumulation Bands around lower & mid Dewar jacket
		build_slab(
			details_root,
			"DewarFrostBandLow_%02d" % idx,
			base_p + Vector3(0.0, 0.62, 0.0),
			Vector3(1.30, 0.36, 1.30),
			&"cryo_ice",
			false
		)
		build_slab(
			details_root,
			"DewarFrostBandMid_%02d" % idx,
			base_p + Vector3(0.0, 1.58, 0.0),
			Vector3(1.28, 0.24, 1.28),
			&"cryo_ice",
			false
		)
		# Copper Faraday Riser Neck & Overhead Manifold Elbow (Y in [-2.62, -1.96])
		build_slab(
			details_root,
			"DewarCopperRiser_%02d" % idx,
			base_p + Vector3(0.0, 3.71, 0.0),
			Vector3(0.36, 0.66, 0.36),
			&"copper_faraday",
			false
		)
		build_slab(
			details_root,
			"DewarHeaderBranch_%02d" % idx,
			base_p + Vector3(inward_sign * 0.72, 3.92, 0.0),
			Vector3(1.44, 0.22, 0.22),
			&"copper_faraday",
			false
		)

	# Overhead Twin Copper Faraday LN2 Header Pipes + Cryo-Ice Frost Collars routing North into 1B
	for side_x: float in [31.70, 38.30]:
		var side_tag: String = "West" if side_x < SPINE_X else "East"
		build_slab(
			details_root,
			"OverheadLN2Header_%s" % side_tag,
			Vector3(side_x, -2.08, -98.20),
			Vector3(0.24, 0.24, 11.20),
			&"copper_faraday",
			false
		)
		for fz: float in [-94.80, -98.00, -101.40]:
			build_slab(
				details_root,
				"HeaderFrostCollar_%s_%d" % [side_tag, int(absf(fz))],
				Vector3(side_x, -2.08, fz),
				Vector3(0.32, 0.32, 0.42),
				&"cryo_ice",
				false
			)

	# Cross-tie header feeding North corridor portal at Z = -103.65m
	build_slab(
		details_root,
		"OverheadLN2CrossHeader",
		Vector3(SPINE_X, -1.82, -103.65),
		Vector3(7.00, 0.22, 0.22),
		&"copper_faraday",
		false
	)

	# Workbench Floor Hazard Apron & Task Light
	build_slab(
		details_root,
		"WorkbenchHazardApron",
		Vector3(31.80, -5.985, -98.50),
		Vector3(2.80, 0.03, 2.20),
		&"old_gold",
		false
	)

	# Shadowless Vault Illumination (Crisp Cool-Cyan Cryo + Warm Purdue Task Key)
	spawn_chamber_light(z1a_root, Vector3(SPINE_X, -2.10, -95.20), Color(0.84, 0.93, 1.00), 1.45, 14.0)
	spawn_chamber_light(z1a_root, Vector3(31.80, -3.40, -98.50), Color(1.00, 0.86, 0.62), 1.65, 10.5)
	spawn_chamber_light(z1a_root, Vector3(SPINE_X, -2.10, -101.80), Color(0.76, 0.90, 1.00), 1.35, 13.0)


func _build_zone_1b_corridor_details(z1b_root: Node3D) -> void:
	# Overhead Copper Steam & LN2 Parallel Conduit Runs along 1B ceiling
	build_slab(
		z1b_root,
		"CorridorSteamPipeWest",
		Vector3(33.36, -2.32, -109.20),
		Vector3(0.22, 0.22, 9.40),
		&"copper_faraday",
		false
	)
	build_slab(
		z1b_root,
		"CorridorCryoPipeEast",
		Vector3(36.64, -2.32, -109.20),
		Vector3(0.20, 0.20, 9.40),
		&"cryo_ice",
		false
	)
	# Hazard Warning Threshold Strips South & North of the 75 C Steam Rupture
	build_slab(
		z1b_root,
		"SteamHazardStripSouth",
		Vector3(SPINE_X, -5.985, -106.40),
		Vector3(3.60, 0.03, 0.36),
		&"hazard_stripe",
		false
	)
	build_slab(
		z1b_root,
		"SteamHazardStripNorth",
		Vector3(SPINE_X, -5.985, -112.00),
		Vector3(3.60, 0.03, 0.36),
		&"hazard_stripe",
		false
	)

	spawn_chamber_light(z1b_root, Vector3(SPINE_X, -2.35, -106.40), Color(1.00, 0.76, 0.52), 1.25, 9.5)
	spawn_chamber_light(z1b_root, Vector3(SPINE_X, -2.35, -112.20), Color(0.76, 0.92, 1.00), 1.25, 9.5)


# ==============================================================================
# Zone 2 — Runaway 4.2m Exhaust Fan & Optical Latch Shaft (Y = -6.00m .. 0.00m)
# ==============================================================================

func _build_zone_2_exhaust_optical_shaft() -> void:
	var geo_root: Node3D = get_geometry_root()

	# 1. Zone 2A: Exhaust & Optical Latch Vault (X in [27.60, 42.40], Z in [-128.00, -114.40], H = 4.80m)
	var west_booth_window: Dictionary = {
		"width": 5.40,
		"height": 3.00,
		"offset": 0.0,
		"sill_y": 0.40,
		"trim_mat": &"old_gold",
	}
	var z2a_root: Node3D = build_sealed_chamber(
		"Zone2A_ExhaustOpticalVault",
		Vector3(SPINE_X, SUB_FLOOR_Y, -121.20),
		Vector3(14.00, 4.80, 13.60),
		&"terrazzo",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": true,
			"west": west_booth_window,
		}
	)

	# Checkpoint & One-Shot Prof. Witt Briefing Trigger
	register_checkpoint(
		&"cp_exhaust_fan",
		Vector3(SPINE_X, -5.90, -116.00),
		0.0,
		Vector3(6.0, 3.2, 3.0)
	)
	create_trigger_volume(
		"Zone2A_WittBriefingTrigger",
		Vector3(SPINE_X, -4.40, -116.60),
		Vector3(10.0, 3.2, 3.2),
		Callable(self, &"_on_zone_2a_entered"),
		true
	)

	# Prof. Witt Observation Booth (25.72 + 1.88 = 27.60m -> 0.00mm flush with WestWall outer face!)
	_witt_booth = build_observation_booth(
		"WittCryoObservationBooth",
		Vector3(25.72, -5.60, -121.20),
		Vector3(5.40, 3.00, 3.20),
		90.0,
		true,
		&"witt_cryo_substation"
	)

	# Sub-Vault LN2 Cell Resupply Valve (prevents any Cryo-12 ammo softlock during rotor timing!)
	_exhaust_ln2_valve = spawn_hackable_terminal(
		&"ln2_valve",
		&"term_l04_exhaust_ln2",
		Vector3(29.20, SUB_FLOOR_Y, -116.80),
		90.0,
		"Tap Sub-Vault LN2 Line · Recharge Cryo Cells"
	)

	# East Exhaust Duct Partition Collar (X in [36.40, 42.00], 0.00mm flush with EastWall X = 42.00 & Ceiling Y = -1.20)
	build_partition_wall_with_opening(
		z2a_root,
		"ExhaustTurbineDuctCollar",
		Vector3(39.20, SUB_FLOOR_Y, -121.20),
		5.60,
		4.80,
		0.48,
		0.0,
		4.00,
		4.00,
		0.0,
		0.03,
		&"brushed_steel",
		&"copper_faraday"
	)

	# Waist-High 1.05m Walkway Safety Curb & Rail along X = 36.40m (Z in [-126.20, -116.20], split cleanly around DuctCollar)
	_build_zone_2a_optical_channel_details(z2a_root)

	# Signature Portal x Cryo Optical Latch Puzzle along X = 39.20m (Beam at Y = -4.95m)
	_laser_emitter = spawn_laser_node(
		&"emitter",
		LASER_EMITTER_POS,
		0.0
	)
	if is_instance_valid(_laser_emitter) and _laser_emitter is Node3D and ("beam_height" in _laser_emitter):
		_laser_emitter.set(&"beam_height", OPTICAL_BEAM_HEIGHT_M)

	_cryo_turbine_node = spawn_conduit_node(
		&"cryo_turbine",
		TURBINE_POS,
		0.0,
		12.0
	)

	_laser_receiver = spawn_laser_node(
		&"receiver",
		LASER_RECEIVER_POS,
		180.0
	)
	if is_instance_valid(_laser_receiver) and _laser_receiver is Node3D and ("beam_height" in _laser_receiver):
		_laser_receiver.set(&"beam_height", OPTICAL_BEAM_HEIGHT_M)

	# North Exit BoilerKeyDoor (Z in [-128.40, -128.00]) + 0.00mm Floor/Ceiling Thresholds
	build_slab(
		geo_root,
		"DoorZ2ThresholdFloor",
		Vector3(SPINE_X, -6.25, -128.20),
		Vector3(14.80, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		geo_root,
		"DoorZ2ThresholdCeiling",
		Vector3(SPINE_X, -1.00, -128.20),
		Vector3(14.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)
	_door_z2 = mount_flush_boiler_door(
		geo_root,
		Vector3(SPINE_X, SUB_FLOOR_Y, -128.20),
		14.80,
		4.80,
		0.0,
		&"door_l04_optical_latch",
		"Engineering Fountain Rim · Ascent Stairwell",
		true,
		&"concrete"
	)

	var waypoints_z2: PackedVector3Array = PackedVector3Array([
		Vector3(39.20, -5.98, -125.40),
		Vector3(39.20, -5.98, -127.96),
		Vector3(36.45, -5.98, -127.96),
		Vector3(36.45, -4.50, -127.96),
	])
	_conduit_z2 = spawn_conduit_line(
		waypoints_z2,
		[_cryo_turbine_node, _laser_receiver],
		[_door_z2],
		&"LATCH_ONCE"
	)
	if is_instance_valid(_conduit_z2) and _conduit_z2 is Node3D and _conduit_z2.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_conduit_z2,
			&"conduit_power_changed",
			Callable(self, &"_on_z2_conduit_power_changed")
		)

	spawn_signboard(
		"EXHAUST TURBINE · OPTICAL LATCH",
		_conduit_z2,
		Vector3(32.10, -3.55, -127.955),
		0.0
	)

	# 2. Zone 2B: Hermetically Sealed Surface Ascent Stairwell (Y = -6.00m -> 0.00m, Z = -128.40m -> -140.00m)
	_build_zone_2b_surface_ascent_stairwell(geo_root)


func _build_zone_2a_optical_channel_details(z2a_root: Node3D) -> void:
	var chan_root: Node3D = Node3D.new()
	chan_root.name = "Zone2A_OpticalChannelDetails"
	z2a_root.add_child(chan_root)

	# Split waist-high 1.05m safety curb + guardrail cleanly around ExhaustTurbineDuctCollar (Z in [-121.44, -120.96])
	# South span: Z in [-120.96, -116.20] (len = 4.76m, mid_z = -118.58)
	# North span: Z in [-126.20, -121.44] (len = 4.76m, mid_z = -123.82)
	var span_centers_z: Array[float] = [-118.58, -123.82]
	var span_len: float = 4.76
	for idx: int in range(span_centers_z.size()):
		var mid_z: float = span_centers_z[idx]
		# Concrete safety curb (0.30m high)
		build_slab(
			chan_root,
			"WalkwaySafetyCurb_%02d" % idx,
			Vector3(36.48, -5.85, mid_z),
			Vector3(0.16, 0.30, span_len),
			&"concrete",
			false
		)
		# Hazard toe stripe
		build_slab(
			chan_root,
			"WalkwayHazardStripe_%02d" % idx,
			Vector3(36.38, -5.985, mid_z),
			Vector3(0.14, 0.03, span_len),
			&"hazard_stripe",
			false
		)
		# Old Gold Top Handrail at Y = -4.95m (1.05m above -6.00m floor -> 100% clear sightline to rotor!)
		build_slab(
			chan_root,
			"WalkwayTopRail_%02d" % idx,
			Vector3(36.48, -4.98, mid_z),
			Vector3(0.08, 0.06, span_len),
			&"old_gold",
			false
		)
		build_slab(
			chan_root,
			"WalkwayMidRail_%02d" % idx,
			Vector3(36.48, -5.36, mid_z),
			Vector3(0.05, 0.04, span_len),
			&"brushed_steel",
			false
		)
		for p_i: int in range(3):
			var pz: float = mid_z - 1.90 + float(p_i) * 1.90
			build_slab(
				chan_root,
				"WalkwayRailPost_%02d_%02d" % [idx, p_i],
				Vector3(36.48, -5.35, pz),
				Vector3(0.06, 0.70, 0.06),
				&"brushed_steel",
				false
			)
		# Full 1.05m WORLD_STATIC waist-high guardrail collider
		var rail_body: StaticBody3D = StaticBody3D.new()
		rail_body.name = "WalkwayGuardCollider_%02d" % idx
		PhysicsLayersScript.configure_static(rail_body)
		rail_body.position = Vector3(36.48, -5.475, mid_z)
		var rail_col: CollisionShape3D = CollisionShape3D.new()
		var rail_box: BoxShape3D = BoxShape3D.new()
		rail_box.size = Vector3(0.16, 1.05, span_len)
		rail_col.shape = rail_box
		rail_body.add_child(rail_col)
		chan_root.add_child(rail_body)

	# Copper Optical Bench Floor Track linking Emitter (Z = -117.00) -> Turbine -> Receiver (Z = -125.40)
	build_slab(
		chan_root,
		"OpticalBenchTrackSouth",
		Vector3(39.20, -5.985, -118.98),
		Vector3(0.28, 0.03, 3.96),
		&"copper_faraday",
		false
	)
	build_slab(
		chan_root,
		"OpticalBenchTrackNorth",
		Vector3(39.20, -5.985, -123.42),
		Vector3(0.28, 0.03, 3.96),
		&"copper_faraday",
		false
	)

	# Vault Overhead Structural Beams & Lighting
	for bz: float in [-117.60, -124.80]:
		build_slab(
			chan_root,
			"VaultCeilingBeam_%d" % int(absf(bz)),
			Vector3(SPINE_X, -1.34, bz),
			Vector3(13.96, 0.28, 0.34),
			&"concrete",
			false
		)

	spawn_chamber_light(z2a_root, Vector3(32.50, -1.75, -118.00), Color(0.92, 0.95, 1.00), 1.45, 14.5)
	spawn_chamber_light(z2a_root, Vector3(32.50, -1.75, -124.40), Color(0.92, 0.95, 1.00), 1.45, 14.5)
	spawn_chamber_light(z2a_root, Vector3(39.20, -2.05, -121.20), Color(0.55, 0.88, 1.00), 1.35, 11.0)


func _build_zone_2b_surface_ascent_stairwell(geo_root: Node3D) -> void:
	var z2b_root: Node3D = Node3D.new()
	z2b_root.name = "Zone2B_SurfaceAscentStairwell"
	geo_root.add_child(z2b_root)

	# 1. 2.00m Lower Landing (X in [33.00, 37.00], Y in [-6.50, -6.00], Z in [-130.40, -128.40])
	build_slab(
		z2b_root,
		"StairwellLowerLanding",
		Vector3(SPINE_X, -6.25, -129.40),
		Vector3(4.00, 0.50, 2.00),
		&"limestone",
		true
	)

	# 2. 24-Step Indiana Limestone Ascent Staircase (Y = -6.00m -> 0.00m, Z = -130.40m -> -140.00m)
	build_staircase(
		"WadeSurfaceAscentStairs",
		Vector3(SPINE_X, SUB_FLOOR_Y, -130.40),
		Vector3(SPINE_X, PLAZA_FLOOR_Y, -140.00),
		4.00,
		24,
		&"limestone",
		true
	)

	# 3. Sealed Subterranean Sub-Foundation & North Riser Closure (zero void under stairs)
	build_slab(
		z2b_root,
		"StairwellSubFoundation",
		Vector3(SPINE_X, -6.70, -134.20),
		Vector3(4.80, 0.40, 11.60),
		&"concrete",
		true
	)
	# North Riser Closure directly beneath EngineeringFountainPlazaSlab (Y in [-6.90, -0.50], Z in [-140.40, -140.00])
	build_slab(
		z2b_root,
		"StairwellNorthRiserClosure",
		Vector3(SPINE_X, -3.70, -140.20),
		Vector3(4.80, 6.40, 0.40),
		&"concrete",
		true
	)

	# 4. Hermetically Sealed West & East Limestone Stairwell/Headhouse Walls
	# Span X in [32.60, 33.00] and [37.00, 37.40], Y in [-6.50, +4.40] (height = 10.90m), Z in [-140.00, -128.40]
	build_slab(
		z2b_root,
		"StairwellWestWall",
		Vector3(32.80, -1.05, -134.20),
		Vector3(0.40, 10.90, 11.60),
		&"limestone",
		true
	)
	build_slab(
		z2b_root,
		"StairwellEastWall",
		Vector3(37.20, -1.05, -134.20),
		Vector3(0.40, 10.90, 11.60),
		&"limestone",
		true
	)

	# 5. South Upper Bulkhead sitting cleanly atop DoorZ2ThresholdCeiling (Y in [-0.80, +4.40], Z in [-128.40, -128.00])
	build_slab(
		z2b_root,
		"StairwellSouthUpperBulkhead",
		Vector3(SPINE_X, 1.80, -128.20),
		Vector3(4.80, 5.20, 0.40),
		&"limestone",
		true
	)

	# 6. Headhouse Roof Slab (Y in [4.40, 4.80], Z in [-140.00, -128.00]) & North Portal Lintel (Y in [3.60, 4.40])
	build_slab(
		z2b_root,
		"StairwellHeadhouseRoof",
		Vector3(SPINE_X, 4.60, -134.00),
		Vector3(4.80, 0.40, 12.00),
		&"limestone",
		true
	)
	# Leaves a crisp 4.00m x 3.60m surface portal onto the Y = 0.00m Engineering Fountain Plaza!
	build_slab(
		z2b_root,
		"HeadhousePortalLintel",
		Vector3(SPINE_X, 4.00, -139.80),
		Vector3(4.00, 0.80, 0.40),
		&"limestone",
		true
	)
	build_slab(
		z2b_root,
		"HeadhousePortalArchitrave",
		Vector3(SPINE_X, 3.64, -140.02),
		Vector3(4.24, 0.10, 0.06),
		&"old_gold",
		false
	)
	build_slab(
		z2b_root,
		"HeadhouseRoofCornice",
		Vector3(SPINE_X, 4.76, -134.00),
		Vector3(5.04, 0.12, 12.16),
		&"old_gold",
		false
	)

	# Invisible WORLD_STATIC upper anti-climb roof clip above the stairwell headhouse (Y in [4.80, 14.00])
	_build_invisible_static_clip(
		z2b_root,
		"HeadhouseAntiClimbClip",
		Vector3(SPINE_X, 9.40, -134.00),
		Vector3(4.80, 9.20, 12.00)
	)

	# Stairwell Guiding Sconces (Warm Limestone + Cool Surface Transition)
	spawn_chamber_light(z2b_root, Vector3(SPINE_X, -2.40, -130.00), Color(0.98, 0.90, 0.74), 1.30, 11.0)
	spawn_chamber_light(z2b_root, Vector3(SPINE_X, 0.60, -135.20), Color(0.90, 0.94, 1.00), 1.35, 12.0)
	spawn_chamber_light(z2b_root, Vector3(SPINE_X, 2.90, -139.20), Color(0.78, 0.92, 1.00), 1.45, 13.0)


# ==============================================================================
# Zone 3 — Frosted 1:1 Engineering Fountain Rim (Y = 0.00m, X in [0..70], Z = -140..-212)
# ==============================================================================

func _build_zone_3_engineering_fountain_rim() -> void:
	var z3_root: Node3D = Node3D.new()
	z3_root.name = "Zone3_EngineeringFountainRim"
	get_geometry_root().add_child(z3_root)

	# 1. Solid WORLD_STATIC Indiana Limestone Plaza Slab (X in [-0.40, 70.40], Y in [-0.50, 0.00], Z in [-211.86, -140.00])
	# Meets WadeSurfaceAscentStairs at Z = -140.00m AND Exit Airlock CabEnclosureFloor at Z = -211.86m with 0.00mm seams!
	build_slab(
		z3_root,
		"EngineeringFountainPlazaSlab",
		Vector3(SPINE_X, -0.25, -175.93),
		Vector3(70.80, 0.50, 71.86),
		&"limestone",
		true
	)

	# 2. Flush North Surface Substation Exit Airlock (-> L05, X in [29.00, 41.00], Z in [-212.00, -211.60])
	mount_flush_airlock_elevator(
		z3_root,
		EXIT_AIRLOCK_WALL_POS,
		12.00,
		4.40,
		0.0,
		&"L05",
		false,
		&"limestone"
	)
	_build_substation_exit_headhouse(z3_root)

	# 3. 100% Sealed 4-Sided Purdue Brick & Limestone Perimeter Walls + 14.0m WORLD_STATIC Containment Colliders
	_build_zone_3_sealed_perimeter_and_vistas(z3_root)

	# 4. Canonical 1:1 Purdue Engineering Fountain at (35.00, 0.00, -175.00) + Cryo-Ice Drift Accents
	_fountain_landmark = StageVistaBuilderScript.mount_outdoor_landmark(
		z3_root,
		&"engineering_fountain",
		FOUNTAIN_CENTER_POS
	)
	_enforce_shadowless_local_lights(_fountain_landmark)
	_build_fountain_apron_frost_and_cover(z3_root)

	# 5. Fountain Rim Checkpoint & Cutscene Arrival Trigger (cs_04_fountain_warden_glimpse)
	register_checkpoint(
		&"cp_fountain_rim",
		Vector3(SPINE_X, 0.10, -143.00),
		0.0,
		Vector3(8.0, 3.5, 4.0)
	)
	create_trigger_volume(
		"FountainRimArrivalTrigger",
		Vector3(SPINE_X, 1.80, -143.00),
		Vector3(9.6, 3.6, 4.2),
		Callable(self, &"_on_fountain_rim_arrival"),
		true
	)

	# 6. Field Med/Ammo Safehouse Station + 4 Perimeter LN2 Geyser Valves (for 3.0x Brittle-Freeze Shatter!)
	_field_med_station = spawn_hackable_terminal(
		&"safehouse",
		&"term_l04_field_med",
		Vector3(39.40, PLAZA_FLOOR_Y, -141.60),
		180.0,
		"Fountain Rim Field Station · Restore Vitals & Cryo Cells"
	)

	_fountain_ln2_valves.clear()
	var ln2_specs: Array[Dictionary] = [
		{
			"id": &"term_l04_ln2_sw",
			"pos": Vector3(17.50, PLAZA_FLOOR_Y, -159.50),
			"yaw": 135.0,
			"label": "Vent SW Fountain LN2 Manifold · Flash-Freeze & Refill Cryo",
		},
		{
			"id": &"term_l04_ln2_se",
			"pos": Vector3(52.50, PLAZA_FLOOR_Y, -159.50),
			"yaw": -135.0,
			"label": "Vent SE Fountain LN2 Manifold · Flash-Freeze & Refill Cryo",
		},
		{
			"id": &"term_l04_ln2_nw",
			"pos": Vector3(17.50, PLAZA_FLOOR_Y, -190.50),
			"yaw": 45.0,
			"label": "Vent NW Fountain LN2 Manifold · Flash-Freeze & Refill Cryo",
		},
		{
			"id": &"term_l04_ln2_ne",
			"pos": Vector3(52.50, PLAZA_FLOOR_Y, -190.50),
			"yaw": -45.0,
			"label": "Vent NE Fountain LN2 Manifold · Flash-Freeze & Refill Cryo",
		},
	]
	for v_spec: Dictionary in ln2_specs:
		var vid: StringName = v_spec["id"] as StringName
		var vpos: Vector3 = v_spec["pos"] as Vector3
		var vyaw: float = float(v_spec["yaw"])
		var vlbl: String = String(v_spec["label"])
		var valve_node: Node3D = spawn_hackable_terminal(&"ln2_valve", vid, vpos, vyaw, vlbl)
		_fountain_ln2_valves.append(valve_node)

	# 7. Destructible Campus Props (outside cs_04 sightline corridor X in [21.2, 62.0], Z in [-184.0, -148.0])
	_spawn_zone_3_destructible_props()

	# 8. Wave Relay + Exit Conduit + Signboard on Hovde Substation Portal Wall
	_fountain_wave_relay = _WaveClearRelayNode.new()
	_fountain_wave_relay.name = "L04_FountainWaveRelay"
	get_puzzles_root().add_child(_fountain_wave_relay)

	var exit_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(SPINE_X, 0.03, -195.00),
		Vector3(SPINE_X, 0.03, -211.56),
		Vector3(32.10, 0.03, -211.56),
		Vector3(32.10, 1.30, -211.56),
	])
	_exit_conduit = spawn_conduit_line(
		exit_waypoints,
		[_fountain_wave_relay],
		[exit_airlock],
		&"LATCH_ONCE"
	)
	spawn_signboard(
		"HOVDE SUBSTATION · SECTOR L05",
		_exit_conduit,
		Vector3(32.10, 2.25, -211.555),
		0.0
	)

	# 9. First Mini-Boss Combat Beat (&"l04_fountain_hound": 1 Boiler-Hound + 2 Star-Stalker escorts)
	var hound_wave_specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_BOILER_HOUND,
			"pos": Vector3(SPINE_X, 0.15, -198.00),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(21.00, 0.15, -193.00),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(49.00, 0.15, -193.00),
			"yaw_deg": 180.0,
		},
	]
	_fountain_wave_enemies = spawn_enemy_wave(
		&"l04_fountain_hound",
		hound_wave_specs,
		Callable(self, &"_on_fountain_wave_cleared")
	)


func _build_substation_exit_headhouse(z3_root: Node3D) -> void:
	var sub_root: Node3D = Node3D.new()
	sub_root.name = "HovdeSubstationHeadhouse"
	z3_root.add_child(sub_root)

	# Sealed Limestone Frieze (Y in [4.40, 4.50]) + Roof (Y in [4.50, 4.90], Z in [-216.50, -211.60])
	build_slab(
		sub_root,
		"SubstationFrontFrieze",
		Vector3(SPINE_X, 4.45, -211.80),
		Vector3(12.00, 0.10, 0.40),
		&"limestone",
		true
	)
	build_slab(
		sub_root,
		"SubstationHeadhouseRoof",
		Vector3(SPINE_X, 4.70, -214.05),
		Vector3(12.40, 0.40, 4.90),
		&"limestone",
		true
	)
	build_slab(
		sub_root,
		"SubstationEntablatureTrim",
		Vector3(SPINE_X, 4.45, -211.54),
		Vector3(12.24, 0.10, 0.12),
		&"old_gold",
		false
	)
	# Flanking Limestone Wing Walls (Z in [-216.10, -212.00]) & Rear Masonry Wall (Z in [-216.50, -216.10])
	build_slab(
		sub_root,
		"SubstationWestWingWall",
		Vector3(29.20, 2.25, -214.05),
		Vector3(0.40, 4.50, 4.10),
		&"purdue_brick",
		true
	)
	build_slab(
		sub_root,
		"SubstationEastWingWall",
		Vector3(40.80, 2.25, -214.05),
		Vector3(0.40, 4.50, 4.10),
		&"purdue_brick",
		true
	)
	build_slab(
		sub_root,
		"SubstationRearWall",
		Vector3(SPINE_X, 2.25, -216.30),
		Vector3(12.00, 4.50, 0.40),
		&"purdue_brick",
		true
	)
	# Classical Limestone Pilasters flanking the Sector L05 Airlock Portal
	for px: float in [30.20, 33.20, 36.80, 39.80]:
		build_slab(
			sub_root,
			"SubstationPilaster_%d" % int(px * 10.0),
			Vector3(px, 2.20, -211.54),
			Vector3(0.44, 4.40, 0.12),
			&"limestone",
			false
		)

	spawn_chamber_light(sub_root, Vector3(SPINE_X, 3.60, -210.40), Color(1.00, 0.84, 0.56), 1.55, 14.0)


func _build_zone_3_sealed_perimeter_and_vistas(z3_root: Node3D) -> void:
	var perim_root: Node3D = Node3D.new()
	perim_root.name = "Zone3_SealedCampusPerimeter"
	z3_root.add_child(perim_root)

	# --- A. 4-Sided 4.40m Purdue Brick & Indiana Limestone Perimeter Walls (0.00mm corner & portal seams) ---
	# 1. South-West (X in [-0.40, 32.60], Z in [-140.00, -139.60]) & South-East (X in [37.40, 70.40])
	#    Meets StairwellWestWall (X = 32.60) and StairwellEastWall (X = 37.40) at exact 0.00mm!
	build_slab(
		perim_root,
		"PerimeterSouthWestFoundation",
		Vector3(16.10, -0.25, -139.80),
		Vector3(33.00, 0.50, 0.40),
		&"limestone",
		true
	)
	build_slab(
		perim_root,
		"PerimeterSouthWestWall",
		Vector3(16.10, 2.20, -139.80),
		Vector3(33.00, 4.40, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_root,
		"PerimeterSouthWestCoping",
		Vector3(16.10, 4.48, -139.80),
		Vector3(33.00, 0.16, 0.52),
		&"limestone",
		false
	)

	build_slab(
		perim_root,
		"PerimeterSouthEastFoundation",
		Vector3(53.90, -0.25, -139.80),
		Vector3(33.00, 0.50, 0.40),
		&"limestone",
		true
	)
	build_slab(
		perim_root,
		"PerimeterSouthEastWall",
		Vector3(53.90, 2.20, -139.80),
		Vector3(33.00, 4.40, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_root,
		"PerimeterSouthEastCoping",
		Vector3(53.90, 4.48, -139.80),
		Vector3(33.00, 0.16, 0.52),
		&"limestone",
		false
	)

	# 2. North-West (X in [-0.40, 29.00], Z in [-212.00, -211.60]) & North-East (X in [41.00, 70.40])
	#    Meets 12.00m Exit Airlock Portal Wall (X in [29.00, 41.00]) at exact 0.00mm!
	build_slab(
		perim_root,
		"PerimeterNorthWestWall",
		Vector3(14.30, 2.20, -211.80),
		Vector3(29.40, 4.40, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_root,
		"PerimeterNorthWestCoping",
		Vector3(14.30, 4.48, -211.80),
		Vector3(29.40, 0.16, 0.52),
		&"limestone",
		false
	)

	build_slab(
		perim_root,
		"PerimeterNorthEastWall",
		Vector3(55.70, 2.20, -211.80),
		Vector3(29.40, 4.40, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_root,
		"PerimeterNorthEastCoping",
		Vector3(55.70, 4.48, -211.80),
		Vector3(29.40, 0.16, 0.52),
		&"limestone",
		false
	)

	# 3. West (X in [-0.40, 0.00], Z in [-211.60, -140.00]) & East (X in [70.00, 70.40], Z in [-211.60, -140.00])
	build_slab(
		perim_root,
		"PerimeterWestWall",
		Vector3(-0.20, 2.20, -175.80),
		Vector3(0.40, 4.40, 71.60),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_root,
		"PerimeterWestCoping",
		Vector3(-0.20, 4.48, -175.80),
		Vector3(0.52, 0.16, 71.60),
		&"limestone",
		false
	)

	build_slab(
		perim_root,
		"PerimeterEastWall",
		Vector3(70.20, 2.20, -175.80),
		Vector3(0.40, 4.40, 71.60),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_root,
		"PerimeterEastCoping",
		Vector3(70.20, 4.48, -175.80),
		Vector3(0.52, 0.16, 71.60),
		&"limestone",
		false
	)

	# Limestone Pier Pilasters rhythmically framing the West & East Mall perimeter walls
	var pier_z_coords: Array[float] = [-148.0, -161.5, -175.0, -188.5, -202.0]
	for p_idx: int in range(pier_z_coords.size()):
		var pz: float = pier_z_coords[p_idx]
		build_slab(
			perim_root,
			"WestMallPilaster_%02d" % p_idx,
			Vector3(0.08, 2.20, pz),
			Vector3(0.16, 4.40, 0.64),
			&"limestone",
			false
		)
		build_slab(
			perim_root,
			"EastMallPilaster_%02d" % p_idx,
			Vector3(69.92, 2.20, pz),
			Vector3(0.16, 4.40, 0.64),
			&"limestone",
			false
		)

	# --- B. Tall 14.0m Invisible WORLD_STATIC Perimeter Containment Colliders (100% Out-of-Bounds Proof) ---
	_build_invisible_static_clip(
		perim_root,
		"ContainmentClipSouthWest",
		Vector3(16.10, 9.20, -139.80),
		Vector3(33.00, 9.60, 0.40)
	)
	_build_invisible_static_clip(
		perim_root,
		"ContainmentClipSouthEast",
		Vector3(53.90, 9.20, -139.80),
		Vector3(33.00, 9.60, 0.40)
	)
	_build_invisible_static_clip(
		perim_root,
		"ContainmentClipNorth",
		Vector3(SPINE_X, 9.45, -211.80),
		Vector3(70.80, 9.10, 0.40)
	)
	_build_invisible_static_clip(
		perim_root,
		"ContainmentClipWest",
		Vector3(-0.20, 9.20, -175.80),
		Vector3(0.40, 9.60, 71.60)
	)
	_build_invisible_static_clip(
		perim_root,
		"ContainmentClipEast",
		Vector3(70.20, 9.20, -175.80),
		Vector3(0.40, 9.60, 71.60)
	)

	# --- C. Non-Colliding Purdue Engineering Mall Campus Building Facades Outside the Perimeter ---
	var vista_root: Node3D = Node3D.new()
	vista_root.name = "PurdueMallExteriorFacades"
	perim_root.add_child(vista_root)

	# 1. Hovde Hall Monumental Georgian Brick & Limestone Colonnade North of Substation (Z = -224.0m)
	build_slab(
		vista_root,
		"HovdeHallNorthMass",
		Vector3(SPINE_X, 9.50, -224.00),
		Vector3(56.00, 19.00, 12.00),
		&"purdue_brick",
		false
	)
	build_slab(
		vista_root,
		"HovdeHallLimestoneCornice",
		Vector3(SPINE_X, 18.60, -217.80),
		Vector3(56.80, 0.90, 0.60),
		&"limestone",
		false
	)
	for col_i: int in range(6):
		var col_x: float = 22.50 + float(col_i) * 5.00
		build_slab(
			vista_root,
			"HovdePorticoColumn_%02d" % col_i,
			Vector3(col_x, 7.20, -217.60),
			Vector3(0.85, 14.40, 0.85),
			&"limestone",
			false
		)

	# 2. Armstrong Hall of Engineering Facade West of Plaza (X = -9.50m)
	build_slab(
		vista_root,
		"ArmstrongHallWestMass",
		Vector3(-9.50, 8.80, -175.00),
		Vector3(11.00, 17.60, 58.00),
		&"purdue_brick",
		false
	)
	build_slab(
		vista_root,
		"ArmstrongLimestoneBelt",
		Vector3(-3.85, 16.80, -175.00),
		Vector3(0.50, 0.80, 58.40),
		&"limestone",
		false
	)

	# 3. MSEE / BHEE Engineering Wing East of Plaza (X = 79.50m)
	build_slab(
		vista_root,
		"MseeEastWingMass",
		Vector3(79.50, 8.50, -175.00),
		Vector3(11.00, 17.00, 58.00),
		&"purdue_brick",
		false
	)
	build_slab(
		vista_root,
		"MseeLimestoneBelt",
		Vector3(73.85, 16.20, -175.00),
		Vector3(0.50, 0.80, 58.40),
		&"limestone",
		false
	)


func _build_fountain_apron_frost_and_cover(z3_root: Node3D) -> void:
	var apron_root: Node3D = Node3D.new()
	apron_root.name = "FountainApronFrostAndCover"
	z3_root.add_child(apron_root)

	# 1. Non-Colliding Cryo-Ice Frost Drift Accents ringing the 19.0m Fountain outer step (r = 20.4m)
	var drift_count: int = 8
	var drift_radius: float = 20.40
	for d_idx: int in range(drift_count):
		var ang: float = TAU * (float(d_idx) + 0.5) / float(drift_count)
		var dpos: Vector3 = FOUNTAIN_CENTER_POS + Vector3(cos(ang) * drift_radius, 0.04, sin(ang) * drift_radius)
		var drift_node: StaticBody3D = build_slab(
			apron_root,
			"CryoFrostDrift_%02d" % d_idx,
			dpos,
			Vector3(3.20, 0.08, 1.45),
			&"cryo_ice",
			false
		)
		drift_node.rotation.y = -ang + PI * 0.5

	# 2. Indiana Limestone Tactical Cover Bastions (100% clear of cs_04 camera & actor corridors!)
	var bastion_specs: Array[Dictionary] = [
		{"pos": Vector3(15.50, 0.0, -148.50), "yaw": 18.0},
		{"pos": Vector3(54.50, 0.0, -144.50), "yaw": -18.0},
		{"pos": Vector3(10.80, 0.0, -175.00), "yaw": 90.0},
		{"pos": Vector3(59.20, 0.0, -175.00), "yaw": -90.0},
		{"pos": Vector3(22.50, 0.0, -201.50), "yaw": 12.0},
		{"pos": Vector3(47.50, 0.0, -201.50), "yaw": -12.0},
	]
	for b_idx: int in range(bastion_specs.size()):
		var b_spec: Dictionary = bastion_specs[b_idx]
		var b_pos: Vector3 = b_spec["pos"] as Vector3
		var b_yaw: float = float(b_spec["yaw"])
		var bastion_pivot: Node3D = Node3D.new()
		bastion_pivot.name = "TacticalLimestoneBastion_%02d" % b_idx
		bastion_pivot.position = b_pos
		bastion_pivot.rotation.y = deg_to_rad(b_yaw)
		apron_root.add_child(bastion_pivot)

		build_slab(
			bastion_pivot,
			"BastionBody",
			Vector3(0.0, 0.62, 0.0),
			Vector3(3.40, 1.24, 0.72),
			&"limestone",
			true
		)
		build_slab(
			bastion_pivot,
			"BastionCapTrim",
			Vector3(0.0, 1.27, 0.0),
			Vector3(3.52, 0.06, 0.82),
			&"old_gold",
			false
		)
		build_slab(
			bastion_pivot,
			"BastionFrostBase",
			Vector3(0.0, 0.03, 0.42),
			Vector3(2.80, 0.06, 0.36),
			&"cryo_ice",
			false
		)

	# Plaza Perimeter Warm Sodium & Sub-Zero Rim Fill Lights (all shadow_enabled = false)
	spawn_chamber_light(apron_root, Vector3(SPINE_X, 3.80, -145.00), Color(1.00, 0.84, 0.58), 1.50, 22.0)
	spawn_chamber_light(apron_root, Vector3(13.50, 4.20, -175.00), Color(0.66, 0.88, 1.00), 1.45, 24.0)
	spawn_chamber_light(apron_root, Vector3(56.50, 4.20, -175.00), Color(0.66, 0.88, 1.00), 1.45, 24.0)
	spawn_chamber_light(apron_root, Vector3(SPINE_X, 4.20, -200.00), Color(0.88, 0.92, 1.00), 1.55, 24.0)


func _spawn_zone_3_destructible_props() -> void:
	# Barricades & Campus Streetlamps placed along outer Mall flanks (100% clear of cs_04 shots)
	spawn_destructible_prop(&"barricade", Vector3(20.20, PLAZA_FLOOR_Y, -145.50), 15.0)
	spawn_destructible_prop(&"barricade", Vector3(49.80, PLAZA_FLOOR_Y, -145.50), -15.0)
	spawn_destructible_prop(&"barricade", Vector3(14.00, PLAZA_FLOOR_Y, -195.50), 32.0)
	spawn_destructible_prop(&"barricade", Vector3(56.00, PLAZA_FLOOR_Y, -195.50), -32.0)

	spawn_destructible_prop(&"streetlamp", Vector3(8.50, PLAZA_FLOOR_Y, -154.00), 90.0)
	spawn_destructible_prop(&"streetlamp", Vector3(61.50, PLAZA_FLOOR_Y, -196.00), -90.0)
	spawn_destructible_prop(&"streetlamp", Vector3(8.50, PLAZA_FLOOR_Y, -196.00), 90.0)


func _build_invisible_static_clip(
	parent: Node3D,
	clip_name: String,
	center: Vector3,
	size: Vector3
) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = clip_name
	PhysicsLayersScript.configure_static(body)
	body.position = center
	var col: CollisionShape3D = CollisionShape3D.new()
	col.name = "ContainmentCollider"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	parent.add_child(body)
	return body


# ==============================================================================
# Puzzle, Cutscene & Combat Progression Callbacks
# ==============================================================================

func _on_cryo_workbench_approached() -> void:
	if _cryo_pickup_announced:
		return
	_cryo_pickup_announced = true
	_grant_cryo_scatter_in_game_state()
	if not _z1_seal_opened_announced:
		broadcast_witt_line(
			&"witt_l04_cryo_bench",
			"Cryo-Scatter 12 online! Put a sub-zero spread straight into that ruptured seventy-five-degree steam header to flash-freeze the plume and unseal Chiller Vault Four!",
			6.5
		)
		update_stage_objective(
			"Freeze the 75 C ruptured steam main in the North corridor to unlock the Thermal Interlock",
			STEAM_JET_POS
		)


func _on_z1_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _z1_seal_opened_announced:
		return
	_z1_seal_opened_announced = true
	if not _z2_witt_briefing_played:
		update_stage_objective(
			"Advance into the Wade Exhaust & Optical Latch Shaft",
			Vector3(SPINE_X, -5.00, -116.00)
		)


func _on_zone_2a_entered() -> void:
	if _z2_witt_briefing_played:
		return
	_z2_witt_briefing_played = true
	broadcast_witt_line(
		&"witt_l04_exhaust_optical",
		"Over here in the cryo observation booth! That runaway four-meter Wade exhaust rotor is chopping the optical latch beam. Freeze the blades solid with your Cryo-Scatter so the laser charges the North receiver — and tap the West LN2 valve if you run low on cells!",
		8.5
	)
	if not _z2_optical_latched_announced:
		update_stage_objective(
			"Freeze the runaway Wade exhaust turbine so the optical laser charges the North receiver",
			TURBINE_POS
		)


func _on_z2_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _z2_optical_latched_announced:
		return
	_z2_optical_latched_announced = true
	broadcast_aurelius_pa(
		"AURELIUS THERMAL TELEMETRY · Sub-surface optical interlock latched · surface pressure seal to Engineering Fountain Plaza disengaged.",
		6.0,
		2
	)
	if not _fountain_arrival_triggered:
		update_stage_objective(
			"Ascend the limestone stairwell to the Engineering Fountain Rim",
			Vector3(SPINE_X, 1.10, -143.00)
		)


func _on_fountain_rim_arrival() -> void:
	if _fountain_arrival_triggered:
		return
	_fountain_arrival_triggered = true
	trigger_stage_cutscene(&"cs_04_fountain_warden_glimpse")
	if not _fountain_wave_cleared_handled:
		broadcast_witt_line(
			&"witt_l04_fountain_hound",
			"Watch the cryo-fog, Maya! AURELIUS just unleashed a Boiler-Hound Enforcer pack on the Fountain rim! Vent the four LN2 manifold valves or hit it with Cryo-Scatter to freeze its armor brittle, then shatter it for triple damage!",
			8.0
		)
		update_stage_objective(
			"Shatter the Boiler-Hound Enforcer pack using the Fountain LN2 valves and Cryo-Scatter 12",
			Vector3(SPINE_X, 1.20, -193.00)
		)


func _on_fountain_wave_cleared() -> void:
	if is_instance_valid(_fountain_wave_relay) and _fountain_wave_relay is _WaveClearRelayNode:
		_fountain_wave_relay.set_powered(true)
	if is_instance_valid(_exit_conduit) and _exit_conduit is Node3D:
		if _exit_conduit.has_method(&"evaluate_logic"):
			_exit_conduit.call(&"evaluate_logic")
		if _exit_conduit.has_method(&"set_powered"):
			_exit_conduit.call(&"set_powered", true)
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	if _fountain_wave_cleared_handled:
		return
	_fountain_wave_cleared_handled = true

	broadcast_aurelius_pa(
		"AURELIUS CONTAINMENT ESCALATION · Engineering Fountain cryo-patrol offline · sealing Hovde Executive Substation · Sector L05 lockdown imminent.",
		7.0,
		2
	)
	update_stage_objective(
		"Enter the Hovde Substation Airlock to proceed to Sector L05",
		EXIT_OBJECTIVE_MARKER_POS
	)


# ==============================================================================
# Deterministic Automated Test Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()

	# 1. Deterministically unlock & equip Cryo-Scatter 12 in GameState
	_grant_cryo_scatter_in_game_state()

	# 2. Permanently freeze Zone 1 steam rupture & Zone 2 exhaust turbine
	_permanently_freeze_conduit_node(_steam_jet_node)
	_permanently_freeze_conduit_node(_cryo_turbine_node)

	# 3. Power optical emitter & force-charge optical receiver
	if is_instance_valid(_laser_emitter) and _laser_emitter is Node3D and _laser_emitter.has_method(&"set_powered"):
		_laser_emitter.call(&"set_powered", true)
	if is_instance_valid(_laser_receiver) and _laser_receiver is Node3D:
		if _laser_receiver.has_method(&"force_instant_charge"):
			_laser_receiver.call(&"force_instant_charge")
		elif _laser_receiver.has_method(&"set_powered"):
			_laser_receiver.call(&"set_powered", true)

	# 4. Run CampaignStageBase deterministic solver (doors, conduits, enemy waves, exit airlock)
	var base_ok: bool = super.solve_for_automated_test()

	# 5. Ensure Fountain wave relay, all conduits, and Sector L05 Exit Airlock are latched & powered
	_on_fountain_wave_cleared()
	for cline: Node3D in [_conduit_z1, _conduit_z2, _exit_conduit]:
		if is_instance_valid(cline) and cline is Node3D and cline.has_method(&"evaluate_logic"):
			cline.call(&"evaluate_logic")
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	return base_ok


func _grant_cryo_scatter_in_game_state() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_CRYO_SCATTER)
		if gs.has_method(&"set_active_weapon"):
			gs.call(&"set_active_weapon", SchemasScript.WEAPON_CRYO_SCATTER)


func _permanently_freeze_conduit_node(cnode: Node3D) -> void:
	if not (is_instance_valid(cnode) and cnode is Node3D):
		return
	if "latch_permanent" in cnode:
		cnode.set(&"latch_permanent", true)
	if cnode.has_method(&"apply_cryo"):
		cnode.call(&"apply_cryo", 4.0, self)
	if cnode.has_method(&"set_powered"):
		cnode.call(&"set_powered", true)
