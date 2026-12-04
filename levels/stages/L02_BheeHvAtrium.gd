class_name L02_BheeHvAtrium
extends "res://levels/CampaignStageBase.gd"
## Level L02 · Kirchhoff's Cage (Act I · BHEE 3-Story High-Voltage Atrium).
## Three-chamber vertical electrical engineering puzzle & catwalk combat stage:
##   - Chamber 1: 13.6m 3-Story BHEE Atrium with rain-streaked Engineering Mall curtain
##     window and selective-permeability Emancipation vs. Amber Drone-Screen divider.
##   - Stairwell & Chamber 2: Sealed 2F Capacitor Mezzanine (y = 4.20m) with Prof. Witt
##     observation booth, Coil-Nailer workbench, and 14.0s decaying Capacitor Cube sprint.
##   - Chamber 3: 30m x 14m x 34m HV Transformer Catwalk Arena with 4 sculpted copper
##     Marx-generator towers, lower-deck recovery stairs, Stalker + Valkyrie combat wave,
##     and permanent Arc-Bridge + Wave-Clear dual latch unlocking Exit Airlock to L03.

const StageVistaBuilderScript = preload("res://levels/components/StageVistaBuilder.gd")

const CAPACITOR_DECAY_SEC: float = 14.0


## Lightweight boolean-signal relay node tracking enemy wave elimination for PowerConduitLine.
class _WaveClearRelayNode extends Node3D:
	signal conduit_state_changed(node_id: StringName, is_active: bool)

	var node_id: StringName = &"L02_WAVE_CLEAR_RELAY"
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
# Stage Puzzle & Narrative References
# ==============================================================================
var _ch1_dispenser: Node3D = null
var _ch1_cube: Node3D = null
var _ch1_emancipation_gate: Node3D = null
var _ch1_dronescreen_gate: Node3D = null
var _ch1_pressure_pad: Node3D = null
var _ch1_conduit: Node3D = null
var _door_ch1_to_ch2: Node3D = null

var _ch2_workbench: Node3D = null
var _ch2_dispenser: Node3D = null
var _ch2_capacitor_cube: Node3D = null
var _ch2_charger_socket: Node3D = null
var _ch2_target_socket: Node3D = null
var _ch2_conduit: Node3D = null
var _door_ch2_to_ch3: Node3D = null
var _last_charger_cube_ref: WeakRef = null

var _ch3_arc_bridge: Node3D = null
var _ch3_wave_relay: _WaveClearRelayNode = null
var _ch3_conduit: Node3D = null

var _intro_pa_played: bool = false
var _ch3_combat_pa_played: bool = false


func _init() -> void:
	level_id = &"L02"
	level_index = 2
	stage_title = "Kirchhoff's Cage"
	stage_subtitle = "ACT I · BHEE 3-STORY HIGH-VOLTAGE ATRIUM"
	is_outdoor_stage = false


func _exit_tree() -> void:
	_last_charger_cube_ref = null
	super._exit_tree()


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	_trigger_atrium_intro_pa()


func _build_stage() -> void:
	_build_chamber_01_hv_atrium()
	_build_sealed_stairwell_connector()
	_build_chamber_02_capacitor_mezzanine()
	_build_chamber_03_transformer_arena()


# ==============================================================================
# Chamber 1: BHEE 3-Story HV Atrium (z in [-13.00, +13.00], height = 13.60m)
# ==============================================================================

func _build_chamber_01_hv_atrium() -> void:
	var west_window_spec: Dictionary = {
		"width": 11.00,
		"height": 8.60,
		"sill_y": 1.40,
		"offset": 4.50,
		"trim_mat": &"old_gold",
	}
	var ch1_root: Node3D = build_sealed_chamber(
		"Chamber01_BheeHvAtrium",
		Vector3(0.0, 0.0, 0.0),
		Vector3(22.0, 13.6, 26.0),
		&"terrazzo",
		&"limestone",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": true,
			"west": west_window_spec,
		}
	)

	# 1. South Wall Entry Airlock (z = +13.20, yaw = 180.0) + exact 0.32m floor threshold seal & ceiling cap
	mount_flush_airlock_elevator(
		ch1_root,
		Vector3(0.0, 0.0, 13.20),
		22.80,
		13.60,
		180.0,
		&"L02",
		true,
		&"limestone"
	)
	# Exact 0.32m floor threshold bridging Chamber 1 Floor (z <= 13.00) to Cab FloorSlabShape (z >= 13.32)
	build_slab(
		ch1_root,
		"EntryThresholdSeal",
		Vector3(0.0, -0.09, 13.16),
		Vector3(1.90, 0.18, 0.32),
		&"terrazzo",
		true
	)
	build_slab(
		ch1_root,
		"EntryWallFoundationWest",
		Vector3(-6.74, -0.25, 13.20),
		Vector3(9.32, 0.50, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch1_root,
		"EntryWallFoundationEast",
		Vector3(6.74, -0.25, 13.20),
		Vector3(9.32, 0.50, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch1_root,
		"EntryWallCeilingCap",
		Vector3(0.0, 13.80, 13.20),
		Vector3(22.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	register_checkpoint(&"spawn", Vector3(0.0, 0.05, 10.80), 0.0)

	# 2. Rain-streaked 2-story Engineering Mall curtain window in West wall cutout (11.00m x 8.60m)
	var vista_node: Node3D = StageVistaBuilderScript.build_rain_window_vista(
		ch1_root,
		Vector3(-11.20, 5.70, 4.50),
		Vector2(11.00, 8.60),
		Vector3.LEFT,
		&"engineering_mall"
	)
	_enforce_shadowless_local_lights(vista_node)

	# 3. 3-Story BHEE Architectural Detailing (2F y = 4.2m & 3F y = 8.4m balconies, HV trusses, ECE bench)
	_build_chamber_01_architectural_details(ch1_root)

	# 4. Selective-Permeability Phase Field Sub-Divider Wall (z = -2.50, full 13.60m sealed height)
	_build_chamber_01_phase_divider(ch1_root)

	# 5. South Side Overhead Pneumatic Dispenser Gantry + Standard Faraday Cube
	_build_dispenser_gantry(ch1_root, "Ch1_DispenserGantry", Vector3(4.50, 3.60, 4.40), 13.60)
	_ch1_dispenser = spawn_cube_dispenser(&"standard", Vector3(4.50, 3.60, 4.40))
	_ch1_cube = spawn_faraday_cube(&"standard", Vector3(2.10, 0.45, 3.60))

	# Catcher floor marker under dispenser drop zone
	build_slab(
		ch1_root,
		"Ch1_DispenserDropPad",
		Vector3(4.50, 0.015, 4.40),
		Vector3(1.40, 0.03, 1.40),
		&"copper_faraday",
		false
	)

	# 6. North Side Pressure Plate + Flush Boiler Door + Conduit Line + Signboard
	_door_ch1_to_ch2 = mount_flush_boiler_door(
		ch1_root,
		Vector3(0.0, 0.0, -13.20),
		22.80,
		13.60,
		0.0,
		&"DOOR_L02_CH1_EXIT",
		"BHEE 2F CAPACITOR MEZZANINE",
		true,
		&"limestone"
	)
	# Flush floor threshold & ceiling cap across North door wall (z in [-13.40, -13.00])
	build_slab(
		ch1_root,
		"Ch1NorthDoorThreshold",
		Vector3(0.0, -0.25, -13.20),
		Vector3(22.80, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		ch1_root,
		"Ch1NorthCeilingCap",
		Vector3(0.0, 13.80, -13.20),
		Vector3(22.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	_ch1_pressure_pad = spawn_pedestal_pad(&"pressure_plate", false, Vector3(0.0, 0.0, -8.20))

	var ch1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(0.90, 0.02, -8.20),
		Vector3(2.35, 0.02, -8.20),
		Vector3(2.35, 0.02, -12.985),
		Vector3(2.35, 1.225, -12.985),
	])
	_ch1_conduit = spawn_conduit_line(
		ch1_waypoints,
		[_ch1_pressure_pad],
		[_door_ch1_to_ch2],
		&"AND"
	)
	spawn_signboard(
		"KIRCHHOFF NODE · PHASE DIVIDER",
		_ch1_conduit,
		Vector3(2.35, 2.15, -12.96),
		0.0
	)

	# 7. Narrative Triggers & Warm/Cool HV Atrium Lighting
	create_trigger_volume(
		"Trigger_Ch1_IntroPA",
		Vector3(0.0, 1.60, 8.80),
		Vector3(14.0, 3.20, 3.60),
		Callable(self, &"_on_ch1_intro_trigger_entered"),
		true
	)
	create_trigger_volume(
		"Trigger_Ch1_NorthCrossingPA",
		Vector3(-4.50, 1.60, -5.20),
		Vector3(8.50, 3.20, 3.00),
		Callable(self, &"_on_ch1_divider_crossed"),
		true
	)

	spawn_chamber_light(ch1_root, Vector3(-5.50, 11.40, 6.20), Color(0.76, 0.88, 1.0), 1.65, 20.0)
	spawn_chamber_light(ch1_root, Vector3(5.50, 11.40, 6.20), Color(1.0, 0.88, 0.68), 1.65, 20.0)
	spawn_chamber_light(ch1_root, Vector3(-5.00, 11.40, -7.80), Color(0.74, 0.90, 1.0), 1.55, 19.0)
	spawn_chamber_light(ch1_root, Vector3(5.00, 11.40, -7.80), Color(1.0, 0.86, 0.64), 1.55, 19.0)
	spawn_chamber_light(ch1_root, Vector3(0.0, 3.40, 9.60), Color(1.0, 0.90, 0.74), 1.20, 12.0)


func _build_chamber_01_architectural_details(ch1_root: Node3D) -> void:
	var detail_group: Node3D = Node3D.new()
	detail_group.name = "BheeAtriumDetailing"
	ch1_root.add_child(detail_group)

	# Upper 2F (y = 4.20m) & 3F (y = 8.40m) East & South Atrium Balconies (split cleanly around z = -2.50 transom)
	var floor_heights: Array[float] = [4.20, 8.40]
	for level_idx: int in range(floor_heights.size()):
		var by: float = floor_heights[level_idx]
		var tag: String = "%dF" % (level_idx + 2)

		# East South-Bay Gallery (z in [-2.26, +12.96], x in [9.10, 10.98])
		build_slab(
			detail_group,
			"EastGallerySouth_%s" % tag,
			Vector3(10.04, by - 0.14, 5.35),
			Vector3(1.88, 0.28, 15.22),
			&"limestone",
			true
		)
		build_slab(
			detail_group,
			"EastTrimSouth_%s" % tag,
			Vector3(9.07, by - 0.14, 5.35),
			Vector3(0.05, 0.12, 15.20),
			&"old_gold",
			false
		)
		_build_horizontal_guardrail_run(
			detail_group,
			"EastRailSouth_%s" % tag,
			Vector3(9.16, by, -2.20),
			Vector3(9.16, by, 12.90)
		)

		# East North-Bay Gallery (z in [-12.96, -2.74], x in [9.10, 10.98])
		build_slab(
			detail_group,
			"EastGalleryNorth_%s" % tag,
			Vector3(10.04, by - 0.14, -7.85),
			Vector3(1.88, 0.28, 10.22),
			&"limestone",
			true
		)
		build_slab(
			detail_group,
			"EastTrimNorth_%s" % tag,
			Vector3(9.07, by - 0.14, -7.85),
			Vector3(0.05, 0.12, 10.20),
			&"old_gold",
			false
		)
		_build_horizontal_guardrail_run(
			detail_group,
			"EastRailNorth_%s" % tag,
			Vector3(9.16, by, -12.90),
			Vector3(9.16, by, -2.80)
		)

		# South Over-Airlock Balcony (z in [11.20, 12.98], x in [-9.00, +9.08])
		build_slab(
			detail_group,
			"SouthGallery_%s" % tag,
			Vector3(0.04, by - 0.14, 12.09),
			Vector3(18.08, 0.28, 1.78),
			&"limestone",
			true
		)
		_build_horizontal_guardrail_run(
			detail_group,
			"SouthRail_%s" % tag,
			Vector3(-8.96, by, 11.26),
			Vector3(9.04, by, 11.26)
		)

	# Overhead Steel HV Roof Trusses & Copper Busbars anchored 0.00mm flush to y = 13.60m ceiling
	var truss_zs: Array[float] = [-10.20, -6.20, 1.40, 5.80, 10.20]
	for t_idx: int in range(truss_zs.size()):
		var tz: float = truss_zs[t_idx]
		build_slab(
			detail_group,
			"HvRoofTruss_%d" % t_idx,
			Vector3(0.0, 12.90, tz),
			Vector3(21.88, 0.34, 0.28),
			&"brushed_steel",
			false
		)
		build_slab(
			detail_group,
			"HvBusbarInsulator_%d" % t_idx,
			Vector3(0.0, 12.68, tz),
			Vector3(16.40, 0.10, 0.12),
			&"copper_faraday",
			false
		)
		for hx: float in [-8.20, 0.0, 8.20]:
			build_slab(
				detail_group,
				"HvTrussCeilingHanger_%d_%d" % [t_idx, int(hx)],
				Vector3(hx, 13.335, tz),
				Vector3(0.18, 0.53, 0.18),
				&"brushed_steel",
				false
			)

	# Purdue ECE High-Voltage Bench + Brightspace Audio Log (LOG_BS_02 · ECE-20001 BHEE)
	var bench_pos: Vector3 = Vector3(-7.80, 0.0, 8.20)
	build_slab(
		detail_group,
		"EceLabBenchCounter",
		bench_pos + Vector3(0.0, 0.44, 0.0),
		Vector3(2.80, 0.88, 0.96),
		&"acoustic_oak",
		true
	)
	build_slab(
		detail_group,
		"EceLabBenchTopPlate",
		bench_pos + Vector3(0.0, 0.90, 0.0),
		Vector3(2.88, 0.04, 1.02),
		&"brushed_steel",
		false
	)
	build_slab(
		detail_group,
		"EceOscilloscopeChassis",
		bench_pos + Vector3(-0.78, 1.12, -0.18),
		Vector3(0.56, 0.40, 0.38),
		&"copper_faraday",
		false
	)
	build_slab(
		detail_group,
		"EceOscilloscopeScreen",
		bench_pos + Vector3(-0.78, 1.14, 0.025),
		Vector3(0.38, 0.24, 0.03),
		&"cryo_ice",
		false
	)
	spawn_audio_log(SchemasScript.LOG_BS_02, bench_pos + Vector3(0.55, 0.93, 0.05), -25.0)


func _build_chamber_01_phase_divider(ch1_root: Node3D) -> void:
	var div_root: Node3D = Node3D.new()
	div_root.name = "SelectivePermeabilityDivider"
	div_root.position = Vector3(0.0, 0.0, -2.50)
	ch1_root.add_child(div_root)

	# Lower structural piers & lintels (y in [0.00, 3.60]) framing exact 3.64m x 3.20m gate openings:
	#   Left gate opening:  x in [-6.32, -2.68], y in [0.00, 3.20]
	#   Right gate opening: x in [+2.68, +6.32], y in [0.00, 3.20]
	build_slab(
		div_root,
		"DividerWestPier",
		Vector3(-8.66, 1.80, 0.0),
		Vector3(4.68, 3.60, 0.40),
		&"limestone",
		true
	)
	build_slab(
		div_root,
		"DividerLeftLintel",
		Vector3(-4.50, 3.40, 0.0),
		Vector3(3.64, 0.40, 0.40),
		&"copper_faraday",
		true
	)
	build_slab(
		div_root,
		"DividerRightLintel",
		Vector3(4.50, 3.40, 0.0),
		Vector3(3.64, 0.40, 0.40),
		&"copper_faraday",
		true
	)
	build_slab(
		div_root,
		"DividerEastPier",
		Vector3(8.66, 1.80, 0.0),
		Vector3(4.68, 3.60, 0.40),
		&"limestone",
		true
	)

	# Center Pier (x in [-2.68, +2.68], width = 5.36m) with framed safety-glass sightline window
	# so player sees the North pressure plate straight ahead between the two selective gates.
	build_partition_wall_with_opening(
		div_root,
		"DividerCenterPier",
		Vector3(0.0, 0.0, 0.0),
		5.36,
		3.60,
		0.40,
		0.0,
		2.60,
		1.50,
		0.0,
		1.05,
		&"limestone",
		&"old_gold"
	)
	build_slab(
		div_root,
		"DividerCenterWindowGlass",
		Vector3(0.0, 1.80, 0.0),
		Vector3(2.60, 1.50, 0.08),
		&"safety_glass",
		true
	)

	# Upper 10.0m Safety-Glass Atrium Transom (y in [3.60, 13.60]) + Copper Faraday Mullions
	# Preserves 3-story atrium sightlines while physically sealing cubes from being lobbed over.
	build_slab(
		div_root,
		"TransomLowerBeam",
		Vector3(0.0, 3.78, 0.0),
		Vector3(22.00, 0.36, 0.40),
		&"brushed_steel",
		true
	)
	build_slab(
		div_root,
		"TransomUpperBeam",
		Vector3(0.0, 13.42, 0.0),
		Vector3(22.00, 0.36, 0.40),
		&"brushed_steel",
		true
	)
	build_slab(
		div_root,
		"TransomSafetyGlassSeal",
		Vector3(0.0, 8.60, 0.0),
		Vector3(22.00, 9.28, 0.10),
		&"safety_glass",
		true
	)
	build_slab(
		div_root,
		"TransomMidGoldBar",
		Vector3(0.0, 8.40, 0.0),
		Vector3(21.96, 0.20, 0.26),
		&"old_gold",
		false
	)

	var mullion_xs: Array[float] = [-6.32, -2.68, 0.0, 2.68, 6.32]
	for m_idx: int in range(mullion_xs.size()):
		var mx: float = mullion_xs[m_idx]
		build_slab(
			div_root,
			"TransomCopperMullion_%d" % m_idx,
			Vector3(mx, 8.60, 0.0),
			Vector3(0.22, 9.24, 0.24),
			&"copper_faraday",
			false
		)

	# Selective-Permeability Phase Field Gates (hardwired: allow_hack = false)
	# Left: Emancipation Grid (player walks through, carried cubes vaporize)
	_ch1_emancipation_gate = spawn_phase_gate(
		&"emancipation",
		Vector3(3.00, 3.20, 0.20),
		Vector3(-4.50, 0.0, -2.50),
		0.0,
		false
	)
	# Right: Amber Drone-Screen (blocks player body, lets FaradayCube punt/toss right through)
	_ch1_dronescreen_gate = spawn_phase_gate(
		&"amber_dronescreen",
		Vector3(3.00, 3.20, 0.20),
		Vector3(4.50, 0.0, -2.50),
		0.0,
		false
	)


# ==============================================================================
# Sealed Stairwell Connector (z in [-26.40, -13.40], ascending y = 0.00m -> 4.20m)
# ==============================================================================

func _build_sealed_stairwell_connector() -> void:
	var stair_enc: Node3D = Node3D.new()
	stair_enc.name = "StairwellConnector_Ch1ToCh2"
	get_geometry_root().add_child(stair_enc)

	# South Lower Landing (z in [-15.80, -13.40], top y = 0.00m, flush with Ch1NorthDoorThreshold)
	build_slab(
		stair_enc,
		"SouthLowerLanding",
		Vector3(0.0, -0.25, -14.60),
		Vector3(6.00, 0.50, 2.40),
		&"terrazzo",
		true
	)

	# Ascending Staircase (z = -15.80 -> -24.20, y = 0.00m -> 4.20m, full 5.20m interior width)
	build_staircase(
		"Stair_Ch1ToCh2",
		Vector3(0.0, 0.0, -15.80),
		Vector3(0.0, 4.20, -24.20),
		5.20,
		24,
		&"terrazzo",
		true
	)

	# North Upper Landing (z in [-26.40, -24.20], top y = 4.20m, flush with Chamber 2 Floor at z = -26.40)
	build_slab(
		stair_enc,
		"NorthUpperLanding",
		Vector3(0.0, 3.95, -25.30),
		Vector3(6.00, 0.50, 2.20),
		&"terrazzo",
		true
	)

	# Under-Stair Sub-Floor & North Riser Bulkhead (100% sealed underneath)
	build_slab(
		stair_enc,
		"StairwellSubFloor",
		Vector3(0.0, -0.25, -21.10),
		Vector3(6.00, 0.50, 10.60),
		&"concrete",
		true
	)
	build_slab(
		stair_enc,
		"UnderLandingNorthBulkhead",
		Vector3(0.0, 1.85, -25.30),
		Vector3(6.00, 3.70, 2.20),
		&"concrete",
		true
	)

	# Sealed Side Walls (x = +-2.80, wt = 0.40) & Ceiling (y = 10.20..10.60 -> >= 6.0m headroom everywhere)
	build_slab(
		stair_enc,
		"StairwellWestWall",
		Vector3(-2.80, 5.10, -19.90),
		Vector3(0.40, 10.20, 13.00),
		&"limestone",
		true
	)
	build_slab(
		stair_enc,
		"StairwellEastWall",
		Vector3(2.80, 5.10, -19.90),
		Vector3(0.40, 10.20, 13.00),
		&"limestone",
		true
	)
	build_slab(
		stair_enc,
		"StairwellCeiling",
		Vector3(0.0, 10.40, -19.90),
		Vector3(6.00, 0.40, 13.00),
		&"dark_ceiling",
		true
	)

	# Old Gold dado trim & shadowless stairwell lights
	build_slab(
		stair_enc,
		"StairwellDadoWest",
		Vector3(-2.58, 2.40, -19.90),
		Vector3(0.04, 0.12, 12.80),
		&"old_gold",
		false
	)
	build_slab(
		stair_enc,
		"StairwellDadoEast",
		Vector3(2.58, 2.40, -19.90),
		Vector3(0.04, 0.12, 12.80),
		&"old_gold",
		false
	)
	spawn_chamber_light(stair_enc, Vector3(0.0, 8.60, -16.80), Color(1.0, 0.90, 0.72), 1.35, 14.0)
	spawn_chamber_light(stair_enc, Vector3(0.0, 8.80, -23.40), Color(0.82, 0.92, 1.0), 1.35, 14.0)


# ==============================================================================
# Chamber 2: 2F Capacitor Mezzanine (y = 4.20m, z in [-46.80, -26.80])
# ==============================================================================

func _build_chamber_02_capacitor_mezzanine() -> void:
	# South archway meets StairwellConnector (width 5.20m); East window meets Witt booth glass (5.12m x 2.20m)
	var ch2_root: Node3D = build_sealed_chamber(
		"Chamber02_CapacitorMezzanine",
		Vector3(0.0, 4.20, -36.80),
		Vector3(22.0, 6.0, 20.0),
		&"terrazzo",
		&"limestone",
		&"dark_ceiling",
		0.40,
		{
			"south": {
				"width": 5.20,
				"height": 4.80,
				"sill_y": 0.0,
				"offset": 0.0,
				"trim_mat": &"old_gold",
			},
			"east": {
				"width": 5.12,
				"height": 2.20,
				"sill_y": 2.06,
				"offset": 0.0,
				"trim_mat": &"old_gold",
			},
			"north": true,
		}
	)

	register_checkpoint(
		&"cp_mezzanine",
		Vector3(0.0, 4.25, -28.20),
		0.0,
		Vector3(6.0, 3.2, 3.2)
	)

	# 1. Prof. Witt Elevated Observation Booth flush against East wall window (world_x = 11.40)
	build_observation_booth(
		"Chamber02_WittBooth",
		Vector3(13.38, 5.40, -36.80),
		Vector3(5.60, 3.40, 3.40),
		-90.0,
		true,
		&"witt_hv_atrium"
	)
	create_trigger_volume(
		"Trigger_Ch2_WittBriefing",
		Vector3(0.0, 5.80, -31.40),
		Vector3(16.0, 3.20, 4.80),
		Callable(self, &"_on_ch2_witt_briefing_entered"),
		true
	)

	# 2. Copper Faraday Mezzanine Wall Ribs & Dielectric Busbar Detailing
	var rib_zs: Array[float] = [-30.20, -34.00, -39.60, -43.40]
	for r_idx: int in range(rib_zs.size()):
		var rz: float = rib_zs[r_idx]
		build_slab(
			ch2_root,
			"MezzFaradayRibWest_%d" % r_idx,
			Vector3(-10.88, 7.20, rz),
			Vector3(0.24, 5.96, 0.28),
			&"copper_faraday",
			false
		)
		build_slab(
			ch2_root,
			"MezzCeilingBusbar_%d" % r_idx,
			Vector3(0.11, 10.09, rz),
			Vector3(21.74, 0.22, 0.24),
			&"brushed_steel",
			false
		)

	# 3. Circuit Workbench granting Coil-Nailer (EMP alt-fire energizes capacitor cubes & arc bridges)
	_ch2_workbench = spawn_workbench(
		Vector3(-6.80, 4.20, -31.20),
		32.0,
		SchemasScript.WEAPON_COIL_NAILER
	)

	# 4. Overhead Capacitor Cube Dispenser + Capacitor Faraday Cube + Charger Socket
	_build_dispenser_gantry(ch2_root, "Ch2_DispenserGantry", Vector3(-4.20, 7.80, -33.00), 10.20)
	_ch2_dispenser = spawn_cube_dispenser(&"capacitor", Vector3(-4.20, 7.80, -33.00))
	_ch2_capacitor_cube = spawn_faraday_cube(&"capacitor", Vector3(-1.60, 4.65, -33.60))

	build_slab(
		ch2_root,
		"Ch2_DispenserDropPad",
		Vector3(-4.20, 4.215, -33.00),
		Vector3(1.40, 0.03, 1.40),
		&"copper_faraday",
		false
	)

	# Charger Socket wired via _track_and_connect_signal on pad_state_changed to stamp 14.0s EMP charge
	# both on contact AND on lift-off so the 14s countdown runs reliably in every play method.
	_ch2_charger_socket = spawn_pedestal_pad(&"charger_socket", false, Vector3(-4.20, 4.20, -36.80))
	if is_instance_valid(_ch2_charger_socket) and _ch2_charger_socket.has_signal(&"pad_state_changed"):
		_track_and_connect_signal(
			_ch2_charger_socket,
			&"pad_state_changed",
			Callable(self, &"_on_ch2_charger_socket_state_changed")
		)

	# Visual HV feeder busbar into the West Charger Socket
	build_slab(
		ch2_root,
		"ChargerFeederConduit",
		Vector3(-7.60, 4.23, -36.80),
		Vector3(5.00, 0.06, 0.22),
		&"copper_faraday",
		false
	)
	build_slab(
		ch2_root,
		"SprintGuideStripe",
		Vector3(-0.70, 4.21, -39.00),
		Vector3(5.20, 0.02, 0.18),
		&"hazard_stripe",
		false
	)

	# 5. Target Capacitor Latch Socket (~8.3m sprint from charger) + Conduit + Signboard + Boiler Door
	_ch2_target_socket = spawn_pedestal_pad(&"capacitor_socket", true, Vector3(2.80, 4.20, -41.20))

	_door_ch2_to_ch3 = mount_flush_boiler_door(
		ch2_root,
		Vector3(0.0, 4.20, -47.00),
		22.80,
		6.00,
		0.0,
		&"DOOR_L02_CH2_EXIT",
		"HV TRANSFORMER CATWALK ARENA",
		true,
		&"limestone"
	)

	var ch2_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(2.80, 4.22, -42.10),
		Vector3(2.35, 4.22, -42.10),
		Vector3(2.35, 4.22, -46.785),
		Vector3(2.35, 5.325, -46.785),
	])
	_ch2_conduit = spawn_conduit_line(
		ch2_waypoints,
		[_ch2_target_socket],
		[_door_ch2_to_ch3],
		&"LATCH_ONCE"
	)
	spawn_signboard(
		"KIRCHHOFF NODE · CAPACITOR LATCH",
		_ch2_conduit,
		Vector3(2.35, 6.25, -46.76),
		0.0
	)

	spawn_chamber_light(ch2_root, Vector3(-5.00, 9.20, -32.80), Color(0.76, 0.90, 1.0), 1.55, 16.0)
	spawn_chamber_light(ch2_root, Vector3(5.00, 9.20, -36.80), Color(1.0, 0.88, 0.68), 1.55, 16.0)
	spawn_chamber_light(ch2_root, Vector3(0.0, 9.20, -43.20), Color(0.84, 0.92, 1.0), 1.45, 15.0)


# ==============================================================================
# Chamber 3: Transformer Catwalk Arena (z in [-81.20, -47.20], 30m x 14m x 34m)
# ==============================================================================

func _build_chamber_03_transformer_arena() -> void:
	var ch3_root: Node3D = build_sealed_chamber(
		"Chamber03_TransformerCatwalkArena",
		Vector3(0.0, 0.0, -64.20),
		Vector3(30.0, 14.0, 34.0),
		&"concrete",
		&"purdue_brick",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": true,
		}
	)

	# 1. Airtight Multi-Slab South Transition Bulkhead (z in [-47.20, -46.80], 0.00mm seams)
	# Seals Chamber 2 (22m wide, y = 4.20..10.20) to Chamber 3 (30m wide, y = 0.00..14.00).
	build_slab(
		ch3_root,
		"BulkheadSouth_SubFloor",
		Vector3(0.0, -0.25, -47.00),
		Vector3(30.80, 0.50, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadSouth_LowerDeckWall",
		Vector3(0.0, 2.10, -47.00),
		Vector3(30.80, 4.20, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadSouth_WestWing",
		Vector3(-13.40, 7.20, -47.00),
		Vector3(4.00, 6.00, 0.40),
		&"limestone",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadSouth_EastWing",
		Vector3(13.40, 7.20, -47.00),
		Vector3(4.00, 6.00, 0.40),
		&"limestone",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadSouth_UpperCrown",
		Vector3(0.0, 12.10, -47.00),
		Vector3(30.80, 3.80, 0.40),
		&"limestone",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadSouth_CeilingCap",
		Vector3(0.0, 14.20, -47.00),
		Vector3(30.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 2. Airtight Multi-Slab North Bulkhead + Exit Airlock Elevator to L03 (z = -81.40, y = 4.20m)
	mount_flush_airlock_elevator(
		ch3_root,
		Vector3(0.0, 4.20, -81.40),
		30.80,
		9.80,
		0.0,
		&"L03",
		false,
		&"limestone"
	)
	# Exact 0.32m exit floor threshold bridging P_North (z >= -81.20) to Exit Cab FloorSlabShape (z <= -81.52)
	build_slab(
		ch3_root,
		"ExitThresholdSeal",
		Vector3(0.0, 4.11, -81.36),
		Vector3(1.90, 0.18, 0.32),
		&"brushed_steel",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_LowerWest",
		Vector3(-8.74, 1.85, -81.40),
		Vector3(13.32, 4.70, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_LowerEast",
		Vector3(8.74, 1.85, -81.40),
		Vector3(13.32, 4.70, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_LowerCenterBase",
		Vector3(0.0, 1.665, -81.40),
		Vector3(4.16, 4.33, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_LowerCenterLip",
		Vector3(0.0, 3.925, -81.33),
		Vector3(4.16, 0.19, 0.26),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_ThresholdShoulderWest",
		Vector3(-1.515, 4.11, -81.33),
		Vector3(1.13, 0.18, 0.26),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_ThresholdShoulderEast",
		Vector3(1.515, 4.11, -81.33),
		Vector3(1.13, 0.18, 0.26),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"BulkheadNorth_CeilingCap",
		Vector3(0.0, 14.20, -81.40),
		Vector3(30.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 3. Elevated y = 4.20m Steel Platforms, Catwalks, Selective Guardrails & Lower-Deck Recovery Stairs
	_build_chamber_03_catwalks_and_stairs(ch3_root)

	register_checkpoint(
		&"cp_catwalks",
		Vector3(0.0, 4.25, -49.20),
		0.0,
		Vector3(6.0, 3.2, 3.2)
	)

	# 4. Four Sculpted Copper Marx-Generator Towers + Lower Transformer Deck Plinths
	_build_marx_generator_tower(ch3_root, "MarxTower_SW", Vector3(-6.60, 0.0, -56.20))
	_build_marx_generator_tower(ch3_root, "MarxTower_SE", Vector3(6.60, 0.0, -56.20))
	_build_marx_generator_tower(ch3_root, "MarxTower_NW", Vector3(-6.80, 0.0, -72.20))
	_build_marx_generator_tower(ch3_root, "MarxTower_NE", Vector3(6.80, 0.0, -72.20))
	_build_lower_transformer_deck_cover(ch3_root)

	# 5. Curated Combat + Puzzle Climax (3 StarshipEnforcers + 1 PanopticonDrone + Permanent Arc-Bridge)
	_ch3_arc_bridge = spawn_conduit_node(
		&"arc_bridge",
		Vector3(2.60, 5.76, -64.20),
		-90.0,
		0.0
	)
	if is_instance_valid(_ch3_arc_bridge) and ("latch_permanent" in _ch3_arc_bridge):
		_ch3_arc_bridge.set(&"latch_permanent", true)

	_ch3_wave_relay = _WaveClearRelayNode.new()
	_ch3_wave_relay.name = "L02_WaveClearRelay"
	get_puzzles_root().add_child(_ch3_wave_relay)

	var ch3_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(2.255, 5.26, -64.20),
		Vector3(2.255, 4.22, -64.20),
		Vector3(0.85, 4.22, -64.20),
		Vector3(0.85, 4.22, -68.70),
		Vector3(0.85, 4.22, -76.20),
		Vector3(2.45, 4.22, -76.20),
		Vector3(2.45, 4.22, -81.185),
		Vector3(2.45, 5.325, -81.185),
	])
	_ch3_conduit = spawn_conduit_line(
		ch3_waypoints,
		[_ch3_arc_bridge, _ch3_wave_relay],
		[exit_airlock],
		&"LATCH_ONCE"
	)
	spawn_signboard(
		"TRANSFORMER BUS · ARC + CLEARANCE",
		_ch3_conduit,
		Vector3(2.45, 6.25, -81.16),
		0.0
	)

	var wave_specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(-2.10, 4.25, -64.20),
			"yaw_deg": 0.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(-11.20, 4.25, -64.20),
			"yaw_deg": 45.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(0.0, 4.25, -76.80),
			"yaw_deg": 0.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": Vector3(6.20, 7.60, -64.20),
			"yaw_deg": -45.0,
		},
	]
	spawn_enemy_wave(
		&"l02_transformer_guard",
		wave_specs,
		Callable(self, &"_on_transformer_wave_cleared")
	)

	if is_instance_valid(_ch3_arc_bridge) and _ch3_arc_bridge.has_signal(&"conduit_state_changed"):
		_track_and_connect_signal(
			_ch3_arc_bridge,
			&"conduit_state_changed",
			Callable(self, &"_on_ch3_arc_bridge_state_changed")
		)

	create_trigger_volume(
		"Trigger_Ch3_ArenaEntryPA",
		Vector3(0.0, 5.80, -50.20),
		Vector3(8.50, 3.20, 4.80),
		Callable(self, &"_on_ch3_arena_entered"),
		true
	)

	# Shadowless overhead arena illumination
	spawn_chamber_light(ch3_root, Vector3(0.0, 12.60, -52.00), Color(0.80, 0.90, 1.0), 1.65, 22.0)
	spawn_chamber_light(ch3_root, Vector3(0.0, 12.60, -64.20), Color(1.0, 0.86, 0.62), 1.75, 24.0)
	spawn_chamber_light(ch3_root, Vector3(0.0, 12.60, -76.50), Color(0.80, 0.92, 1.0), 1.65, 22.0)


func _build_chamber_03_catwalks_and_stairs(ch3_root: Node3D) -> void:
	var catwalk_group: Node3D = Node3D.new()
	catwalk_group.name = "ArenaPlatformsAndRails"
	ch3_root.add_child(catwalk_group)

	# 5 Walkable Steel Platforms with top surface at y = 4.20m
	build_slab(
		catwalk_group,
		"P_South",
		Vector3(0.0, 4.08, -50.20),
		Vector3(9.00, 0.24, 6.00),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"P_Center",
		Vector3(0.0, 4.08, -64.20),
		Vector3(9.00, 0.24, 9.00),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"P_North",
		Vector3(0.0, 4.08, -78.20),
		Vector3(9.00, 0.24, 6.00),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"P_West",
		Vector3(-11.20, 4.08, -64.20),
		Vector3(5.20, 0.24, 7.20),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"P_East",
		Vector3(11.20, 4.08, -64.20),
		Vector3(5.20, 0.24, 7.20),
		&"brushed_steel",
		true
	)

	# Structural Steel Support Stanchions down to y = 0.00m
	var column_coords: Array[Vector2] = [
		Vector2(-4.10, -52.80),
		Vector2(4.10, -52.80),
		Vector2(-4.10, -60.10),
		Vector2(4.10, -60.10),
		Vector2(-4.10, -68.30),
		Vector2(4.10, -68.30),
		Vector2(-4.10, -75.60),
		Vector2(4.10, -75.60),
		Vector2(-11.20, -67.20),
		Vector2(11.20, -67.20),
	]
	for c_idx: int in range(column_coords.size()):
		var pt: Vector2 = column_coords[c_idx]
		build_slab(
			catwalk_group,
			"PlatformStanchion_%02d" % c_idx,
			Vector3(pt.x, 1.98, pt.y),
			Vector3(0.38, 3.96, 0.38),
			&"brushed_steel",
			true
		)

	# Pedestal on P_Center rising cleanly from y = 4.20m to y = 5.30m flush beneath ConduitNode (y = 5.76m)
	build_slab(
		catwalk_group,
		"ArcBridgePedestal",
		Vector3(2.60, 4.75, -64.20),
		Vector3(0.66, 1.10, 1.08),
		&"copper_faraday",
		true
	)
	build_slab(
		catwalk_group,
		"ArcBridgePedestalCollar",
		Vector3(2.60, 4.24, -64.20),
		Vector3(0.84, 0.08, 1.24),
		&"old_gold",
		false
	)

	# Waist-high ballistic steel tactical cover barriers on platforms
	build_slab(
		catwalk_group,
		"Cover_PSouth_West",
		Vector3(-2.70, 4.75, -51.80),
		Vector3(1.80, 1.10, 0.24),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"Cover_PSouth_East",
		Vector3(2.70, 4.75, -51.80),
		Vector3(1.80, 1.10, 0.24),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"Cover_PCenter_SouthWest",
		Vector3(-2.60, 4.75, -61.40),
		Vector3(1.70, 1.10, 0.24),
		&"brushed_steel",
		true
	)
	build_slab(
		catwalk_group,
		"Cover_PCenter_NorthWest",
		Vector3(-2.60, 4.75, -67.00),
		Vector3(1.70, 1.10, 0.24),
		&"brushed_steel",
		true
	)

	# 4 Connecting Catwalk Bridges (width = 2.80m -> [-1.40, +1.40] around centerlines)
	build_catwalk(
		"Catwalk_SouthToCenter",
		Vector3(0.0, 4.20, -53.20),
		Vector3(0.0, 4.20, -59.70),
		2.80,
		true,
		true,
		&"brushed_steel"
	)
	build_catwalk(
		"Catwalk_CenterToNorth",
		Vector3(0.0, 4.20, -68.70),
		Vector3(0.0, 4.20, -75.20),
		2.80,
		true,
		true,
		&"brushed_steel"
	)
	build_catwalk(
		"Catwalk_WestCross",
		Vector3(-4.50, 4.20, -64.20),
		Vector3(-8.60, 4.20, -64.20),
		2.80,
		true,
		true,
		&"brushed_steel"
	)
	build_catwalk(
		"Catwalk_EastCross",
		Vector3(4.50, 4.20, -64.20),
		Vector3(8.60, 4.20, -64.20),
		2.80,
		true,
		true,
		&"brushed_steel"
	)

	# 2 Lower-Deck Recovery Staircases ascending y = 0.00m -> y = 4.20m into P_West and P_East
	build_staircase(
		"Stair_WestRecovery",
		Vector3(-11.20, 0.0, -52.20),
		Vector3(-11.20, 4.20, -60.60),
		2.60,
		24,
		&"brushed_steel",
		true
	)
	build_staircase(
		"Stair_EastRecovery",
		Vector3(11.20, 0.0, -52.20),
		Vector3(11.20, 4.20, -60.60),
		2.60,
		24,
		&"brushed_steel",
		true
	)

	# Selective Perimeter Guardrails (leaving every door, airlock, catwalk, and stair mouth 100% open)
	# P_South rails
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PSouth_W", Vector3(-4.46, 4.20, -53.20), Vector3(-4.46, 4.20, -47.24))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PSouth_E", Vector3(4.46, 4.20, -53.20), Vector3(4.46, 4.20, -47.24))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PSouth_NL", Vector3(-4.46, 4.20, -53.16), Vector3(-1.42, 4.20, -53.16))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PSouth_NR", Vector3(1.42, 4.20, -53.16), Vector3(4.46, 4.20, -53.16))

	# P_Center rails
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_SL", Vector3(-4.46, 4.20, -59.74), Vector3(-1.42, 4.20, -59.74))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_SR", Vector3(1.42, 4.20, -59.74), Vector3(4.46, 4.20, -59.74))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_NL", Vector3(-4.46, 4.20, -68.66), Vector3(-1.42, 4.20, -68.66))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_NR", Vector3(1.42, 4.20, -68.66), Vector3(4.46, 4.20, -68.66))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_WS", Vector3(-4.46, 4.20, -62.78), Vector3(-4.46, 4.20, -59.74))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_WN", Vector3(-4.46, 4.20, -68.66), Vector3(-4.46, 4.20, -65.62))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_ES", Vector3(4.46, 4.20, -62.78), Vector3(4.46, 4.20, -59.74))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PCenter_EN", Vector3(4.46, 4.20, -68.66), Vector3(4.46, 4.20, -65.62))

	# P_North rails
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PNorth_W", Vector3(-4.46, 4.20, -81.16), Vector3(-4.46, 4.20, -75.20))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PNorth_E", Vector3(4.46, 4.20, -81.16), Vector3(4.46, 4.20, -75.20))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PNorth_SL", Vector3(-4.46, 4.20, -75.24), Vector3(-1.42, 4.20, -75.24))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PNorth_SR", Vector3(1.42, 4.20, -75.24), Vector3(4.46, 4.20, -75.24))

	# P_West rails (open at East cross-bridge z in [-65.60, -62.80] & South recovery stair x in [-12.50, -9.90])
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PWest_W", Vector3(-13.76, 4.20, -67.76), Vector3(-13.76, 4.20, -60.64))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PWest_N", Vector3(-13.76, 4.20, -67.76), Vector3(-8.64, 4.20, -67.76))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PWest_ES", Vector3(-8.64, 4.20, -62.78), Vector3(-8.64, 4.20, -60.64))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PWest_EN", Vector3(-8.64, 4.20, -67.76), Vector3(-8.64, 4.20, -65.62))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PWest_SL", Vector3(-13.76, 4.20, -60.64), Vector3(-12.52, 4.20, -60.64))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PWest_SR", Vector3(-9.88, 4.20, -60.64), Vector3(-8.64, 4.20, -60.64))

	# P_East rails (open at West cross-bridge z in [-65.60, -62.80] & South recovery stair x in [9.90, 12.50])
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PEast_E", Vector3(13.76, 4.20, -67.76), Vector3(13.76, 4.20, -60.64))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PEast_N", Vector3(8.64, 4.20, -67.76), Vector3(13.76, 4.20, -67.76))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PEast_WS", Vector3(8.64, 4.20, -62.78), Vector3(8.64, 4.20, -60.64))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PEast_WN", Vector3(8.64, 4.20, -67.76), Vector3(8.64, 4.20, -65.62))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PEast_SL", Vector3(8.64, 4.20, -60.64), Vector3(9.88, 4.20, -60.64))
	_build_horizontal_guardrail_run(catwalk_group, "Rail_PEast_SR", Vector3(12.52, 4.20, -60.64), Vector3(13.76, 4.20, -60.64))


func _build_marx_generator_tower(parent: Node3D, tower_name: String, base_pos: Vector3) -> void:
	var tower: Node3D = Node3D.new()
	tower.name = tower_name
	tower.position = base_pos
	parent.add_child(tower)

	# Heavy Concrete & Brushed Steel Foundation Plinth (y = 0.00..1.30m)
	build_slab(
		tower,
		"PlinthBase",
		Vector3(0.0, 0.45, 0.0),
		Vector3(3.10, 0.90, 3.10),
		&"concrete",
		true
	)
	build_slab(
		tower,
		"PlinthSteelCollar",
		Vector3(0.0, 1.10, 0.0),
		Vector3(2.60, 0.40, 2.60),
		&"brushed_steel",
		true
	)

	# 5 Stacked Marx High-Voltage Capacitor Stages (0.00mm flush stack: 1.30m -> 11.50m)
	var stage_count: int = 5
	var base_y: float = 1.30
	var stage_pitch: float = 2.04
	for s_idx: int in range(stage_count):
		var sy: float = base_y + float(s_idx) * stage_pitch
		var scale_t: float = 1.0 - float(s_idx) * 0.07

		# 4 Corner Ceramic Standoff Insulators spanning [sy, sy + 1.16] (0.00mm contact top & bottom)
		var post_off: float = 0.62 * scale_t
		for px_sign: float in [-1.0, 1.0]:
			for pz_sign: float in [-1.0, 1.0]:
				build_slab(
					tower,
					"CeramicInsulator_%d_%d_%d" % [s_idx, int(px_sign), int(pz_sign)],
					Vector3(px_sign * post_off, sy + 0.58, pz_sign * post_off),
					Vector3(0.24, 1.16, 0.24),
					&"limestone",
					false
				)

		# Copper Faraday Induction Capacitor Drum spanning [sy + 1.16, sy + 2.04]
		var drum_w: float = 1.92 * scale_t
		var half_drum: float = drum_w * 0.5
		build_slab(
			tower,
			"CopperInductionStage_%d" % s_idx,
			Vector3(0.0, sy + 1.60, 0.0),
			Vector3(drum_w, 0.88, drum_w),
			&"copper_faraday",
			true
		)

		# 4 Non-Overlapping Old Gold Corona Equipotential Arms butt-jointed 0.00mm flush to drum faces
		var arm_len: float = 0.28 * scale_t
		var arm_chord: float = 0.56 * scale_t
		var arm_mid: float = half_drum + arm_len * 0.5
		build_slab(
			tower,
			"CoronaArmWest_%d" % s_idx,
			Vector3(-arm_mid, sy + 1.60, 0.0),
			Vector3(arm_len, 0.12, arm_chord),
			&"old_gold",
			false
		)
		build_slab(
			tower,
			"CoronaArmEast_%d" % s_idx,
			Vector3(arm_mid, sy + 1.60, 0.0),
			Vector3(arm_len, 0.12, arm_chord),
			&"old_gold",
			false
		)
		build_slab(
			tower,
			"CoronaArmNorth_%d" % s_idx,
			Vector3(0.0, sy + 1.60, -arm_mid),
			Vector3(arm_chord, 0.12, arm_len),
			&"old_gold",
			false
		)
		build_slab(
			tower,
			"CoronaArmSouth_%d" % s_idx,
			Vector3(0.0, sy + 1.60, arm_mid),
			Vector3(arm_chord, 0.12, arm_len),
			&"old_gold",
			false
		)

	# Crown Spark-Gap Terminal [11.50..12.60m] & Ceiling Busbar Tie [12.60..14.00m] (0.00mm flush)
	build_slab(
		tower,
		"CrownTerminalCore",
		Vector3(0.0, 12.05, 0.0),
		Vector3(1.20, 1.10, 1.20),
		&"copper_faraday",
		false
	)
	build_slab(
		tower,
		"CrownCeilingBusTie",
		Vector3(0.0, 13.30, 0.0),
		Vector3(0.32, 1.40, 0.32),
		&"brushed_steel",
		false
	)

	# Shadowless HV Corona OmniLight3D
	var hv_light: OmniLight3D = OmniLight3D.new()
	hv_light.name = "MarxCoronaLight"
	hv_light.position = Vector3(0.0, 6.20, 0.0)
	hv_light.light_color = Color(0.45, 0.82, 1.0, 1.0)
	hv_light.light_energy = 1.35
	hv_light.omni_range = 13.5
	hv_light.omni_attenuation = 1.35
	hv_light.shadow_enabled = false
	tower.add_child(hv_light)


func _build_lower_transformer_deck_cover(ch3_root: Node3D) -> void:
	var deck_group: Node3D = Node3D.new()
	deck_group.name = "LowerTransformerDeckCover"
	ch3_root.add_child(deck_group)

	var bank_positions: Array[Vector3] = [
		Vector3(-6.60, 0.75, -64.20),
		Vector3(6.60, 0.75, -64.20),
		Vector3(0.0, 0.75, -56.40),
		Vector3(0.0, 0.75, -72.00),
	]
	for b_idx: int in range(bank_positions.size()):
		var bpos: Vector3 = bank_positions[b_idx]
		build_slab(
			deck_group,
			"TransformerBank_%d" % b_idx,
			bpos,
			Vector3(2.60, 1.50, 1.60),
			&"brushed_steel",
			true
		)
		build_slab(
			deck_group,
			"TransformerCopperCoil_%d" % b_idx,
			bpos + Vector3(0.0, 0.86, 0.0),
			Vector3(2.10, 0.22, 1.10),
			&"copper_faraday",
			false
		)

	# Directional hazard floor arrows guiding fallen players south toward West/East recovery stairs
	build_slab(
		deck_group,
		"RecoveryGuideWest",
		Vector3(-11.20, 0.015, -50.20),
		Vector3(2.20, 0.03, 2.80),
		&"hazard_stripe",
		false
	)
	build_slab(
		deck_group,
		"RecoveryGuideEast",
		Vector3(11.20, 0.015, -50.20),
		Vector3(2.20, 0.03, 2.80),
		&"hazard_stripe",
		false
	)


# ==============================================================================
# Shared Architectural Helpers (Dispenser Gantry & Selective Guardrail Run)
# ==============================================================================

func _build_dispenser_gantry(
	parent: Node3D,
	gantry_name: String,
	dispenser_pos: Vector3,
	ceiling_y: float
) -> void:
	var gantry: Node3D = Node3D.new()
	gantry.name = gantry_name
	parent.add_child(gantry)

	var collar_mid_y: float = dispenser_pos.y + 0.10
	var hanger_bottom_y: float = dispenser_pos.y + 0.20
	var hanger_h: float = maxf(0.20, ceiling_y - hanger_bottom_y)
	var hanger_mid_y: float = hanger_bottom_y + hanger_h * 0.5

	build_slab(
		gantry,
		"DispenserCollarFrame",
		Vector3(dispenser_pos.x, collar_mid_y, dispenser_pos.z),
		Vector3(1.56, 0.20, 1.56),
		&"brushed_steel",
		false
	)
	for sx: float in [-0.62, 0.62]:
		for sz: float in [-0.62, 0.62]:
			build_slab(
				gantry,
				"HangerStrut_%d_%d" % [int(sx * 10.0), int(sz * 10.0)],
				Vector3(dispenser_pos.x + sx, hanger_mid_y, dispenser_pos.z + sz),
				Vector3(0.10, hanger_h, 0.10),
				&"brushed_steel",
				false
			)


func _build_horizontal_guardrail_run(
	parent: Node3D,
	rail_name: String,
	p0: Vector3,
	p1: Vector3,
	rail_height: float = 1.02
) -> void:
	var delta: Vector3 = p1 - p0
	var chord_len: float = delta.length()
	if chord_len < 0.12:
		return
	var pivot: Node3D = Node3D.new()
	pivot.name = rail_name
	pivot.position = 0.5 * (p0 + p1)
	pivot.basis = _build_aligned_span_basis(delta)
	parent.add_child(pivot)
	_build_angled_railing(pivot, "Guardrail", 0.0, chord_len, rail_height)


# ==============================================================================
# Systemic Puzzle & Narrative Signal Callbacks
# ==============================================================================

func _trigger_atrium_intro_pa() -> void:
	if _intro_pa_played:
		return
	_intro_pa_played = true
	broadcast_aurelius_pa(
		"ATTENTION TEST SUBJECT · Welcome to BHEE High-Voltage Atrium. Per Kirchhoff's Current Law, the algebraic sum of unauthorized students entering and exiting a node must equal zero. Mind the selective-permeability phase fields.",
		8.0,
		2
	)
	update_stage_objective(
		"Separate cube mass from carrier across the Phase Divider to unlock the 2F Stairwell",
		Vector3(0.0, 1.0, -8.20)
	)


func _on_ch1_intro_trigger_entered() -> void:
	_trigger_atrium_intro_pa()


func _on_ch1_divider_crossed() -> void:
	broadcast_aurelius_pa(
		"AURELIUS TELEMETRY · Mass separated from carrier and conserved across parallel branches. Your grasp of nodal analysis almost merits partial credit · almost.",
		7.0,
		2
	)


func _on_ch2_witt_briefing_entered() -> void:
	broadcast_witt_line(
		&"witt_hv_atrium",
		"Up here in the observation booth! Those BHEE Faraday capacitor blocks store an EMP charge, but dielectric leakage drains them in fourteen seconds. Grab the Coil-Nailer from the bench or use the West charger socket, then sprint the charged block into the North latch!",
		9.5
	)
	update_stage_objective(
		"Acquire the Coil-Nailer and seat an energized Capacitor Cube into the North latch within 14s",
		Vector3(2.80, 4.40, -41.20)
	)


func _on_ch2_charger_socket_state_changed(_pad_id: StringName, is_active: bool) -> void:
	var target_cube: Node3D = _resolve_charger_capacitor_cube(is_active)
	if is_instance_valid(target_cube) and target_cube is Node3D:
		_last_charger_cube_ref = weakref(target_cube)
		if target_cube.has_method(&"apply_emp"):
			target_cube.call(&"apply_emp", CAPACITOR_DECAY_SEC, 0.0, self)


func _resolve_charger_capacitor_cube(prefer_occupying: bool) -> Node3D:
	if prefer_occupying and is_instance_valid(_ch2_charger_socket) and _ch2_charger_socket is Node3D:
		if _ch2_charger_socket.has_method(&"get_occupying_cube"):
			var occ_var: Variant = _ch2_charger_socket.call(&"get_occupying_cube")
			if is_instance_valid(occ_var) and occ_var is Node3D:
				return occ_var as Node3D

	if _last_charger_cube_ref != null:
		var cached_var: Variant = _last_charger_cube_ref.get_ref()
		if is_instance_valid(cached_var) and cached_var is Node3D:
			return cached_var as Node3D

	if not (is_instance_valid(_ch2_charger_socket) and _ch2_charger_socket is Node3D):
		return null

	var pad_pos: Vector3 = _ch2_charger_socket.global_position if _ch2_charger_socket.is_inside_tree() else _ch2_charger_socket.position
	var best_cube: Node3D = null
	var best_dist_sq: float = 9.0

	var candidates: Array[Node3D] = []
	for tracked: Node3D in _tracked_cubes:
		if is_instance_valid(tracked) and tracked is Node3D:
			candidates.append(tracked)
	if is_instance_valid(_ch2_dispenser) and _ch2_dispenser is Node3D and _ch2_dispenser.has_method(&"get_active_cube"):
		var disp_cube_var: Variant = _ch2_dispenser.call(&"get_active_cube")
		if is_instance_valid(disp_cube_var) and disp_cube_var is Node3D:
			var disp_cube: Node3D = disp_cube_var as Node3D
			if not candidates.has(disp_cube):
				candidates.append(disp_cube)

	for cand: Node3D in candidates:
		if not (is_instance_valid(cand) and cand is Node3D):
			continue
		var variant_name: StringName = StringName(str(cand.get(&"cube_variant"))) if ("cube_variant" in cand) else &""
		if variant_name != &"capacitor":
			continue
		var cpos: Vector3 = cand.global_position if cand.is_inside_tree() else cand.position
		var d2: float = pad_pos.distance_squared_to(cpos)
		if d2 < best_dist_sq:
			best_dist_sq = d2
			best_cube = cand

	if best_cube == null and is_instance_valid(_ch2_capacitor_cube) and _ch2_capacitor_cube is Node3D:
		best_cube = _ch2_capacitor_cube

	return best_cube


func _on_ch3_arena_entered() -> void:
	if _ch3_combat_pa_played:
		return
	_ch3_combat_pa_played = true
	broadcast_aurelius_pa(
		"HIGH-VOLTAGE CONTAINMENT · Enforcer patrol and aerial Valkyrie telemetry deployed to Marx Transformer Bay. Do try not to become a grounding strap.",
		7.5,
		2
	)
	update_stage_objective(
		"Clear the Transformer Bay garrison and energize the central Arc-Bridge to unlock Exit Airlock L03",
		Vector3(2.60, 5.76, -64.20)
	)


func _on_transformer_wave_cleared() -> void:
	if is_instance_valid(_ch3_wave_relay) and _ch3_wave_relay is _WaveClearRelayNode:
		_ch3_wave_relay.set_powered(true)
	if is_instance_valid(_ch3_conduit) and _ch3_conduit is Node3D and _ch3_conduit.has_method(&"evaluate_logic"):
		_ch3_conduit.call(&"evaluate_logic")

	var arc_ready: bool = (
		is_instance_valid(_ch3_arc_bridge)
		and _ch3_arc_bridge is Node3D
		and _ch3_arc_bridge.has_method(&"is_powered")
		and bool(_ch3_arc_bridge.call(&"is_powered"))
	)
	if arc_ready:
		broadcast_witt_line(
			&"witt_hv_atrium",
			"Transformer bus latched and patrol neutralized! Step into the North diagnostic airlock toward Northwestern Skybridge!",
			6.5
		)
		update_stage_objective(
			"Enter the North Exit Airlock to proceed to L03",
			Vector3(0.0, 5.40, -81.40)
		)
	else:
		broadcast_witt_line(
			&"witt_hv_atrium",
			"Patrol cleared! Now hit that central Arc-Bridge node with an EMP burst or Short-Circuit quickhack to unlock the Exit Airlock!",
			6.5
		)


func _on_ch3_arc_bridge_state_changed(_node_id: StringName, is_active: bool) -> void:
	if not is_active:
		return
	if is_instance_valid(_ch3_conduit) and _ch3_conduit is Node3D and _ch3_conduit.has_method(&"evaluate_logic"):
		_ch3_conduit.call(&"evaluate_logic")
	var wave_done: bool = (
		is_instance_valid(_ch3_wave_relay)
		and _ch3_wave_relay is _WaveClearRelayNode
		and _ch3_wave_relay.is_powered()
	)
	if wave_done:
		update_stage_objective(
			"Enter the North Exit Airlock to proceed to L03",
			Vector3(0.0, 5.40, -81.40)
		)


# ==============================================================================
# Deterministic Automated Test Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()

	# 1. Chamber 1: Seat standard FaradayCube onto North pressure plate & activate door_ch1_to_ch2
	if is_instance_valid(_ch1_cube) and _ch1_cube is Node3D:
		_ch1_cube.position = Vector3(0.0, 0.56, -8.20)
	_force_activate_pedestal_pad(_ch1_pressure_pad)
	if is_instance_valid(_ch1_conduit) and _ch1_conduit is Node3D and _ch1_conduit.has_method(&"evaluate_logic"):
		_ch1_conduit.call(&"evaluate_logic")
	if is_instance_valid(_door_ch1_to_ch2) and _door_ch1_to_ch2 is Node3D:
		set_puzzle_target_powered(_door_ch1_to_ch2, true)

	# 2. Chamber 2: Energize Capacitor Cube (14s EMP + pad charge), seat in target latch, unlock door_ch2_to_ch3
	if is_instance_valid(_ch2_capacitor_cube) and _ch2_capacitor_cube is Node3D:
		_ch2_capacitor_cube.position = Vector3(2.80, 4.76, -41.20)
		if _ch2_capacitor_cube.has_method(&"apply_emp"):
			_ch2_capacitor_cube.call(&"apply_emp", CAPACITOR_DECAY_SEC, 0.0, self)
		if _ch2_capacitor_cube.has_method(&"set_pad_energized"):
			_ch2_capacitor_cube.call(&"set_pad_energized", true)
	_force_activate_pedestal_pad(_ch2_target_socket)
	if is_instance_valid(_ch2_conduit) and _ch2_conduit is Node3D and _ch2_conduit.has_method(&"evaluate_logic"):
		_ch2_conduit.call(&"evaluate_logic")
	if is_instance_valid(_door_ch2_to_ch3) and _door_ch2_to_ch3 is Node3D:
		set_puzzle_target_powered(_door_ch2_to_ch3, true)

	# 3. Chamber 3: Energize permanent Arc-Bridge + set Wave-Clear Relay + run base solver
	if is_instance_valid(_ch3_arc_bridge) and _ch3_arc_bridge is Node3D:
		if "latch_permanent" in _ch3_arc_bridge:
			_ch3_arc_bridge.set(&"latch_permanent", true)
		if _ch3_arc_bridge.has_method(&"apply_emp"):
			_ch3_arc_bridge.call(&"apply_emp", 30.0, 25.0, self)
		elif _ch3_arc_bridge.has_method(&"set_powered"):
			_ch3_arc_bridge.call(&"set_powered", true)

	if is_instance_valid(_ch3_wave_relay) and _ch3_wave_relay is _WaveClearRelayNode:
		_ch3_wave_relay.set_powered(true)

	var base_solved: bool = super.solve_for_automated_test()

	# Re-evaluate all stage conduits after enemy wave elimination & target bindings
	for cline: Node3D in [_ch1_conduit, _ch2_conduit, _ch3_conduit]:
		if is_instance_valid(cline) and cline is Node3D and cline.has_method(&"evaluate_logic"):
			cline.call(&"evaluate_logic")

	var exit_unlocked: bool = false
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		if exit_airlock.has_method(&"is_unlocked"):
			exit_unlocked = bool(exit_airlock.call(&"is_unlocked"))
		elif exit_airlock.has_method(&"is_powered"):
			exit_unlocked = bool(exit_airlock.call(&"is_powered"))

	return base_solved and exit_unlocked


func _force_activate_pedestal_pad(pad: Node3D) -> void:
	if not (is_instance_valid(pad) and pad is Node3D):
		return
	if pad.has_method(&"set_powered"):
		pad.call(&"set_powered", true)
		return
	pad.set_physics_process(false)
	if "_is_active" in pad:
		pad.set(&"_is_active", true)
	if pad.has_method(&"_apply_status_visuals"):
		pad.call(&"_apply_status_visuals")
	if pad.has_signal(&"pad_state_changed"):
		var pid_var: Variant = pad.get(&"pad_id") if ("pad_id" in pad) else &"PAD_SOLVED"
		pad.emit_signal(&"pad_state_changed", StringName(str(pid_var)), true)
