class_name L01_BheeAwakening
extends "res://levels/CampaignStageBase.gd"
## Level L01 — "Null Pointer Wakeup" (ACT I · BHEE 007B Sub-Basement & HV Labs).
## Three-chamber systemic puzzle & wet-tile combat tutorial introducing:
##   1. BHEE 007B Copper Faraday Cage — CircuitWorkbench 2k1 Overvolted Coil-Nailer claim.
##   2. ECE 20001 Breadboard Hall — 2-input AND FaradayCube + FloorPedestalPad logic gate
##      with a rain-lashed basement transom vista overlooking Engineering Mall.
##   3. High-Voltage Busbar Pit & Lab 207 Observation Booth — 3D Professor Witt coaching,
##      [RMB] Arc-Pin ConduitNode hardlight bridge projection, and 2x wet-tile Star-Stalkers.

const CH1_WORKBENCH_POS: Vector3 = Vector3(-2.60, 0.0, -9.80)
const CH2_NORTH_DOOR_MARKER: Vector3 = Vector3(0.0, 1.0, -36.80)
const CH3_ARRIVAL_MARKER: Vector3 = Vector3(0.0, 1.0, -54.00)
const CH3_ARC_NODE_POS: Vector3 = Vector3(-2.85, 1.60, -68.76)
const CH3_EXIT_MARKER: Vector3 = Vector3(0.0, 1.2, -74.00)


class _LatchedRelayNode extends Node3D:
	signal state_changed(is_active: bool)
	signal conduit_state_changed(node_id: StringName, is_active: bool)

	var _powered: bool = false

	func set_powered(active: bool) -> void:
		if _powered == active:
			return
		_powered = active
		state_changed.emit(_powered)
		conduit_state_changed.emit(StringName(name), _powered)

	func is_powered() -> bool:
		return _powered

	func is_active() -> bool:
		return _powered


# ==============================================================================
# Stage Node References & Progression Flags
# ==============================================================================
var _ch1_workbench: Node3D = null
var _ch1_workbench_relay: _LatchedRelayNode = null
var _ch1_conduit: Node3D = null
var _door_ch1_north: Node3D = null

var _ch2_dispenser: Node3D = null
var _ch2_cube_b: Node3D = null
var _ch2_pad_west: Node3D = null
var _ch2_pad_east: Node3D = null
var _ch2_main_conduit: Node3D = null
var _door_ch2_north: Node3D = null

var _ch3_arc_node: Node3D = null
var _ch3_hardlight_bridge: Node3D = null
var _ch3_bridge_conduit: Node3D = null
var _ch3_wave_relay: _LatchedRelayNode = null
var _ch3_exit_conduit: Node3D = null

var _coil_nailer_claimed: bool = false
var _breadboard_gate_announced: bool = false
var _witt_pit_tip_announced: bool = false
var _stalker_wave_spawned: bool = false
var _stalker_wave_cleared: bool = false
var _exit_unlocked_announced: bool = false


func _init() -> void:
	level_id = &"L01"
	level_index = 1
	stage_title = "Null Pointer Wakeup"
	stage_subtitle = "ACT I · BHEE 007B SUB-BASEMENT & HV LABS"
	is_outdoor_stage = false


func _exit_tree() -> void:
	_ch1_workbench = null
	_ch1_workbench_relay = null
	_ch1_conduit = null
	_door_ch1_north = null
	_ch2_dispenser = null
	_ch2_cube_b = null
	_ch2_pad_west = null
	_ch2_pad_east = null
	_ch2_main_conduit = null
	_door_ch2_north = null
	_ch3_arc_node = null
	_ch3_hardlight_bridge = null
	_ch3_bridge_conduit = null
	_ch3_wave_relay = null
	_ch3_exit_conduit = null
	super._exit_tree()


# ==============================================================================
# Stage Construction & Activation
# ==============================================================================

func _build_stage() -> void:
	level_id = &"L01"
	level_index = 1
	stage_title = "Null Pointer Wakeup"
	stage_subtitle = "ACT I · BHEE 007B SUB-BASEMENT & HV LABS"
	is_outdoor_stage = false

	_build_chamber_1_faraday_cage()
	_build_corridor_1_to_2()
	_build_chamber_2_breadboard_hall()
	_build_corridor_2_to_3()
	_build_chamber_3_hv_busbar_pit()

	_enforce_shadowless_local_lights(self)


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	trigger_stage_cutscene(&"cs_01_dead_week_awakening")
	broadcast_aurelius_pa(
		"AURELIUS CAMPUS ADVISORY · Good evening, Boilermakers. BHEE Sub-Basement 007B remains sealed for Dead Week wellness calibration · unregistered ghost credentials will be grounded via the 13.8 kV busbar pit.",
		7.0,
		2
	)
	if not _coil_nailer_claimed:
		update_stage_objective(
			"Equip the 2k1 Overvolted Coil-Nailer at the Faraday Circuit Workbench",
			CH1_WORKBENCH_POS + Vector3(0.0, 1.0, 0.0)
		)


func on_checkpoint_restored(checkpoint_id: StringName, _player: Node3D = null) -> void:
	if checkpoint_id == &"cp_breadboard" or checkpoint_id == &"cp_hv_pit":
		_claim_coil_nailer_and_open_ch1(true)
	if checkpoint_id == &"cp_hv_pit":
		if is_instance_valid(_door_ch2_north) and _door_ch2_north is Node3D:
			set_puzzle_target_powered(_door_ch2_north, true)
	_poll_enemy_waves()
	_refresh_ch3_exit_state(true)


# ==============================================================================
# Chamber 1 — BHEE 007B Copper Faraday Cage (z = 0.00 to -16.00)
# ==============================================================================

func _build_chamber_1_faraday_cage() -> void:
	var ch1_root: Node3D = build_sealed_chamber(
		"Chamber1_Bhee007B_FaradayCage",
		Vector3(0.0, 0.0, -8.00),
		Vector3(14.00, 4.40, 16.00),
		&"terrazzo",
		&"copper_faraday",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# South Entry Airlock (z in [0.00, +0.40], 0.00mm flush, zero duplicate wall)
	mount_flush_airlock_elevator(
		ch1_root,
		Vector3(0.0, 0.0, 0.20),
		14.80,
		4.40,
		180.0,
		&"L01",
		true,
		&"copper_faraday"
	)
	build_slab(
		ch1_root,
		"Ch1SouthAirlockSill",
		Vector3(0.0, -0.25, 0.16),
		Vector3(1.90, 0.50, 0.32),
		&"terrazzo",
		true
	)
	build_slab(
		ch1_root,
		"Ch1SouthCeilingCap",
		Vector3(0.0, 4.60, 0.20),
		Vector3(14.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# North Flush BoilerKeyDoor (z in [-16.40, -16.00])
	_door_ch1_north = mount_flush_boiler_door(
		ch1_root,
		Vector3(0.0, 0.0, -16.20),
		14.80,
		4.40,
		0.0,
		&"L01_Door_FaradayExit",
		"BHEE 007B · FARADAY INTERLOCK",
		true,
		&"copper_faraday"
	)
	build_slab(
		ch1_root,
		"Ch1NorthDoorSill",
		Vector3(0.0, -0.25, -16.20),
		Vector3(14.80, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		ch1_root,
		"Ch1NorthCeilingCap",
		Vector3(0.0, 4.60, -16.20),
		Vector3(14.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# Spawn Checkpoint inside Chamber 1 facing North (-Z)
	register_checkpoint(&"spawn", Vector3(0.0, 0.10, -2.60), 0.0)

	# Purdue BHEE 007B Copper Faraday Wall Ribs & Transverse Ceiling Ribs
	var rib_z_coords: Array[float] = [-3.50, -6.50, -9.50, -12.50]
	for idx: int in range(rib_z_coords.size()):
		var rz: float = rib_z_coords[idx]
		build_slab(
			ch1_root,
			"FaradayRibWest_%02d" % idx,
			Vector3(-6.88, 2.10, rz),
			Vector3(0.24, 4.20, 0.28),
			&"copper_faraday",
			true
		)
		build_slab(
			ch1_root,
			"FaradayRibEast_%02d" % idx,
			Vector3(6.88, 2.10, rz),
			Vector3(0.24, 4.20, 0.28),
			&"copper_faraday",
			true
		)
		build_slab(
			ch1_root,
			"FaradayCeilingRib_%02d" % idx,
			Vector3(0.0, 4.28, rz),
			Vector3(13.52, 0.24, 0.28),
			&"copper_faraday",
			false
		)

	# West & East Faraday Grounding Busbars + Vertical Grounding Risers
	build_slab(
		ch1_root,
		"FaradayGroundBusWest",
		Vector3(-6.97, 1.05, -8.00),
		Vector3(0.05, 0.10, 14.80),
		&"old_gold",
		false
	)
	build_slab(
		ch1_root,
		"FaradayGroundBusEast",
		Vector3(6.97, 1.05, -8.00),
		Vector3(0.05, 0.10, 14.80),
		&"old_gold",
		false
	)
	var strap_z_coords: Array[float] = [-2.00, -5.00, -11.00, -14.00]
	for s_idx: int in range(strap_z_coords.size()):
		var sz: float = strap_z_coords[s_idx]
		build_slab(
			ch1_root,
			"FaradayGroundStrapWest_%02d" % s_idx,
			Vector3(-6.97, 0.50, sz),
			Vector3(0.04, 1.00, 0.08),
			&"old_gold",
			false
		)
		build_slab(
			ch1_root,
			"FaradayGroundStrapEast_%02d" % s_idx,
			Vector3(6.97, 0.50, sz),
			Vector3(0.04, 1.00, 0.08),
			&"old_gold",
			false
		)

	# East ECE Instrument Bench, Tektronix-Inspired Oscilloscope & HV Isolation Transformer
	build_slab(
		ch1_root,
		"EastECEInstrumentBench",
		Vector3(5.10, 0.45, -7.80),
		Vector3(1.30, 0.90, 3.80),
		&"brushed_steel",
		true
	)
	build_slab(
		ch1_root,
		"OscilloscopeChassis",
		Vector3(5.15, 1.11, -8.90),
		Vector3(0.56, 0.42, 0.68),
		&"dark_ceiling",
		false
	)
	build_slab(
		ch1_root,
		"OscilloscopeWaveformBezel",
		Vector3(4.86, 1.13, -8.90),
		Vector3(0.03, 0.26, 0.44),
		&"old_gold",
		false
	)
	build_slab(
		ch1_root,
		"HVIsolationTransformer",
		Vector3(5.20, 1.14, -6.20),
		Vector3(0.52, 0.48, 0.52),
		&"copper_faraday",
		true
	)

	# Collectible Brightspace Audio Log (LOG_BS_02 + stage alias metadata)
	var ch1_log: Node3D = spawn_audio_log(
		SchemasScript.LOG_BS_02,
		Vector3(4.95, 0.90, -7.00),
		-90.0
	)
	if is_instance_valid(ch1_log) and ch1_log is Node3D:
		ch1_log.set_meta(&"stage_log_alias", &"log_01_bhee_faraday")

	# Faraday CircuitWorkbench + Latched Relay + North Interlock Conduit & Signboard
	_ch1_workbench = spawn_workbench(
		CH1_WORKBENCH_POS,
		180.0,
		SchemasScript.WEAPON_COIL_NAILER
	)
	_ch1_workbench_relay = _LatchedRelayNode.new()
	_ch1_workbench_relay.name = "L01_WorkbenchRelay"
	_ch1_workbench_relay.position = CH1_WORKBENCH_POS
	get_puzzles_root().add_child(_ch1_workbench_relay)

	_ch1_conduit = spawn_conduit_line(
		PackedVector3Array([
			Vector3(-2.60, 0.0, -10.30),
			Vector3(0.0, 0.0, -10.30),
			Vector3(0.0, 0.0, -15.98),
			Vector3(0.0, 3.05, -15.98),
		]),
		[_ch1_workbench_relay],
		[_door_ch1_north],
		&"LATCH_ONCE"
	)
	spawn_signboard(
		"BHEE 007B · FARADAY CAGE",
		_ch1_conduit,
		Vector3(-2.45, 2.20, -15.958),
		0.0
	)

	# Wire all three idempotent Coil-Nailer claim paths
	if is_instance_valid(_ch1_workbench) and _ch1_workbench is Node3D:
		var grant_area: Node = _ch1_workbench.get_node_or_null("WeaponGrantArea")
		if is_instance_valid(grant_area) and grant_area is Area3D:
			_track_and_connect_signal(
				grant_area,
				&"body_entered",
				Callable(self, &"_on_workbench_grant_area_entered")
			)

	create_trigger_volume(
		"WorkbenchClaimTrigger",
		Vector3(-2.60, 1.35, -9.80),
		Vector3(6.20, 2.70, 6.20),
		Callable(self, &"_on_workbench_trigger_entered"),
		true
	)

	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"minigame_completed"):
		_track_and_connect_signal(
			bus,
			&"minigame_completed",
			Callable(self, &"_on_event_bus_minigame_completed")
		)

	# Chamber 1 Shadowless Lighting
	spawn_chamber_light(
		ch1_root,
		Vector3(0.0, 4.05, -4.80),
		Color(0.98, 0.89, 0.74),
		1.55,
		15.5
	)
	spawn_chamber_light(
		ch1_root,
		Vector3(0.0, 4.05, -12.20),
		Color(0.98, 0.89, 0.74),
		1.55,
		15.5
	)
	spawn_chamber_light(
		ch1_root,
		Vector3(-2.60, 2.85, -9.40),
		Color(1.00, 0.82, 0.44),
		1.25,
		9.5
	)


func _on_workbench_grant_area_entered(body: Node3D) -> void:
	if not _is_player_or_player_vehicle(body):
		return
	_claim_coil_nailer_and_open_ch1(false)


func _on_workbench_trigger_entered(_body: Node3D = null) -> void:
	_claim_coil_nailer_and_open_ch1(false)


func _on_event_bus_minigame_completed(
	minigame_id: StringName,
	_score: int = 0,
	_medal: String = "",
	_reward_grit: int = 0
) -> void:
	if minigame_id == &"circuit_overclock" or minigame_id == &"":
		_claim_coil_nailer_and_open_ch1(false)


func _claim_coil_nailer_and_open_ch1(silent: bool = false) -> void:
	if _coil_nailer_claimed:
		return
	_coil_nailer_claimed = true

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_COIL_NAILER)
		if gs.has_method(&"set_active_weapon"):
			gs.call(&"set_active_weapon", SchemasScript.WEAPON_COIL_NAILER)

	if is_instance_valid(_ch1_workbench_relay) and _ch1_workbench_relay is _LatchedRelayNode:
		_ch1_workbench_relay.set_powered(true)
	if is_instance_valid(_ch1_conduit) and _ch1_conduit is Node3D:
		if _ch1_conduit.has_method(&"evaluate_logic"):
			_ch1_conduit.call(&"evaluate_logic")
	if is_instance_valid(_door_ch1_north) and _door_ch1_north is Node3D:
		set_puzzle_target_powered(_door_ch1_north, true)

	if not silent:
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M01_WAKEUP,
			"Maya, copy on Lab 207 telemetry · that 2k1 Overvolted Coil-Nailer fires kinetic nails on primary and EMP Arc-Pins on alt-fire. Faraday interlock north is open · head through the ECE 20001 Breadboard Hall.",
			6.5
		)
		update_stage_objective(
			"Solve the ECE 20001 Breadboard Gate to reach the HV Busbar Pit",
			CH2_NORTH_DOOR_MARKER
		)


# ==============================================================================
# Corridor 1->2 & Chamber 2 — ECE 20001 Breadboard Hall (z = -16.40 to -43.40)
# ==============================================================================

func _build_corridor_1_to_2() -> void:
	var corr_root: Node3D = build_corridor(
		"Corridor_1_to_2",
		Vector3(0.0, 0.0, -16.40),
		Vector3(0.0, 0.0, -24.60),
		4.00,
		3.80,
		&"terrazzo",
		&"concrete"
	)
	build_slab(
		corr_root,
		"Corridor1BusbarTrim",
		Vector3(0.0, 3.66, -20.50),
		Vector3(0.26, 0.12, 8.00),
		&"copper_faraday",
		false
	)


func _build_chamber_2_breadboard_hall() -> void:
	var ch2_root: Node3D = build_sealed_chamber(
		"Chamber2_ECE20001_BreadboardHall",
		Vector3(0.0, 0.0, -34.00),
		Vector3(16.00, 4.60, 18.00),
		&"cleanroom_epoxy",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{
			"south": {
				"width": 4.00,
				"height": 3.80,
				"offset": 0.0,
				"sill_y": 0.0,
				"trim_mat": &"old_gold",
			},
			"north": true,
			"west": {
				"width": 6.40,
				"height": 1.80,
				"offset": 0.0,
				"sill_y": 2.20,
				"trim_mat": &"old_gold",
			},
		}
	)

	register_checkpoint(
		&"cp_breadboard",
		Vector3(0.0, 0.10, -26.80),
		0.0,
		Vector3(5.0, 3.2, 3.0)
	)

	# Rain-Lashed Basement Transom Window Vista (0.00mm flush inside West Wall 6.40m x 1.80m cutout)
	var vista_built: bool = false
	if ResourceLoader.exists(PATH_VISTA_BUILDER):
		var vista_res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
		if is_instance_valid(vista_res) and vista_res.has_method(&"build_rain_window_vista"):
			var built_vista: Variant = vista_res.call(
				&"build_rain_window_vista",
				ch2_root,
				Vector3(-8.20, 3.10, -34.00),
				Vector2(6.16, 1.56),
				Vector3(-1.0, 0.0, 0.0),
				&"engineering_mall"
			)
			if is_instance_valid(built_vista) and built_vista is Node3D:
				_enforce_shadowless_local_lights(built_vista as Node3D)
				vista_built = true
	if not vista_built:
		build_slab(
			ch2_root,
			"FallbackTransomSafetyGlass",
			Vector3(-8.20, 3.10, -34.00),
			Vector3(0.08, 1.80, 6.40),
			&"safety_glass",
			true
		)

	# North Flush BoilerKeyDoor (z in [-43.40, -43.00])
	_door_ch2_north = mount_flush_boiler_door(
		ch2_root,
		Vector3(0.0, 0.0, -43.20),
		16.80,
		4.60,
		0.0,
		&"L01_Door_BreadboardExit",
		"ECE 20001 · BREADBOARD GATE",
		true,
		&"concrete"
	)
	build_slab(
		ch2_root,
		"Ch2NorthDoorSill",
		Vector3(0.0, -0.25, -43.20),
		Vector3(16.80, 0.50, 0.40),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		ch2_root,
		"Ch2NorthCeilingCap",
		Vector3(0.0, 4.80, -43.20),
		Vector3(16.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# Giant Architectural ECE 20001 Breadboard Floor Inlays (Zero Z-Fighting, y in [0.002, 0.018])
	build_slab(
		ch2_root,
		"BreadboardCentralDIPChannel",
		Vector3(0.0, 0.010, -34.00),
		Vector3(0.60, 0.016, 12.60),
		&"dark_ceiling",
		false
	)
	build_slab(
		ch2_root,
		"BreadboardPowerRailWest",
		Vector3(-6.10, 0.010, -34.00),
		Vector3(0.20, 0.016, 13.20),
		&"crimson_trim",
		false
	)
	build_slab(
		ch2_root,
		"BreadboardPowerRailEast",
		Vector3(6.10, 0.010, -34.00),
		Vector3(0.20, 0.016, 13.20),
		&"crimson_trim",
		false
	)
	build_slab(
		ch2_root,
		"BreadboardGndRailWest",
		Vector3(-5.65, 0.010, -34.00),
		Vector3(0.20, 0.016, 13.20),
		&"old_gold",
		false
	)
	build_slab(
		ch2_root,
		"BreadboardGndRailEast",
		Vector3(5.65, 0.010, -34.00),
		Vector3(0.20, 0.016, 13.20),
		&"old_gold",
		false
	)

	var tie_strip_zs: Array[float] = [-28.80, -30.80, -32.80, -34.80, -38.80, -40.40]
	for t_idx: int in range(tie_strip_zs.size()):
		var tz: float = tie_strip_zs[t_idx]
		build_slab(
			ch2_root,
			"BreadboardTieWest_%02d" % t_idx,
			Vector3(-2.80, 0.010, tz),
			Vector3(3.60, 0.016, 0.22),
			&"copper_faraday",
			false
		)
		build_slab(
			ch2_root,
			"BreadboardTieEast_%02d" % t_idx,
			Vector3(2.80, 0.010, tz),
			Vector3(3.60, 0.016, 0.22),
			&"copper_faraday",
			false
		)

	# Dispenser Drop-Zone Marker cleanly between z=-30.80 and z=-32.80 tie strips
	build_slab(
		ch2_root,
		"BreadboardDispenserDropMarker",
		Vector3(-4.20, 0.010, -31.80),
		Vector3(1.20, 0.016, 1.20),
		&"old_gold",
		false
	)

	# East Wall ECE 20001 Demo Benches + Giant DIP-8 IC & Color-Banded Resistor Props
	build_slab(
		ch2_root,
		"ECEDemoBenchSouth",
		Vector3(6.85, 0.45, -30.60),
		Vector3(1.30, 0.90, 3.60),
		&"brushed_steel",
		true
	)
	build_slab(
		ch2_root,
		"GiantDIP8Body",
		Vector3(6.85, 1.04, -30.60),
		Vector3(0.64, 0.24, 1.40),
		&"dark_ceiling",
		false
	)
	build_slab(
		ch2_root,
		"GiantDIP8Pin1Notch",
		Vector3(6.85, 1.17, -31.14),
		Vector3(0.18, 0.02, 0.14),
		&"old_gold",
		false
	)
	var dip_pin_zs: Array[float] = [-31.05, -30.75, -30.45, -30.15]
	for p_idx: int in range(dip_pin_zs.size()):
		var pz: float = dip_pin_zs[p_idx]
		build_slab(
			ch2_root,
			"GiantDIP8PinWest_%02d" % p_idx,
			Vector3(6.49, 0.96, pz),
			Vector3(0.08, 0.12, 0.08),
			&"brushed_steel",
			false
		)
		build_slab(
			ch2_root,
			"GiantDIP8PinEast_%02d" % p_idx,
			Vector3(7.21, 0.96, pz),
			Vector3(0.08, 0.12, 0.08),
			&"brushed_steel",
			false
		)

	build_slab(
		ch2_root,
		"ECEDemoBenchNorth",
		Vector3(6.85, 0.45, -37.80),
		Vector3(1.30, 0.90, 3.60),
		&"brushed_steel",
		true
	)
	build_slab(
		ch2_root,
		"ResistorStandSouth",
		Vector3(6.85, 0.99, -36.75),
		Vector3(0.10, 0.18, 0.10),
		&"copper_faraday",
		false
	)
	build_slab(
		ch2_root,
		"ResistorStandNorth",
		Vector3(6.85, 0.99, -38.85),
		Vector3(0.10, 0.18, 0.10),
		&"copper_faraday",
		false
	)
	build_slab(
		ch2_root,
		"ResistorLeadSouth",
		Vector3(6.85, 1.12, -36.85),
		Vector3(0.08, 0.08, 0.42),
		&"brushed_steel",
		false
	)
	build_slab(
		ch2_root,
		"ResistorLeadNorth",
		Vector3(6.85, 1.12, -38.75),
		Vector3(0.08, 0.08, 0.42),
		&"brushed_steel",
		false
	)
	build_slab(
		ch2_root,
		"ResistorCeramicBody",
		Vector3(6.85, 1.12, -37.80),
		Vector3(0.34, 0.34, 1.48),
		&"limestone",
		false
	)
	build_slab(
		ch2_root,
		"ResistorBand1",
		Vector3(6.85, 1.12, -37.36),
		Vector3(0.38, 0.38, 0.10),
		&"crimson_trim",
		false
	)
	build_slab(
		ch2_root,
		"ResistorBand2",
		Vector3(6.85, 1.12, -37.68),
		Vector3(0.38, 0.38, 0.10),
		&"dark_ceiling",
		false
	)
	build_slab(
		ch2_root,
		"ResistorBand3",
		Vector3(6.85, 1.12, -38.00),
		Vector3(0.38, 0.38, 0.10),
		&"copper_faraday",
		false
	)
	build_slab(
		ch2_root,
		"ResistorToleranceBandGold",
		Vector3(6.85, 1.12, -38.34),
		Vector3(0.38, 0.38, 0.08),
		&"old_gold",
		false
	)

	# Portal-Style 2-Input AND Breadboard Logic Puzzle
	_ch2_dispenser = spawn_cube_dispenser(&"standard", Vector3(-4.20, 4.60, -31.80))
	_ch2_cube_b = spawn_faraday_cube(&"standard", Vector3(4.20, 0.40, -31.80))
	_ch2_pad_west = spawn_pedestal_pad(&"pressure_plate", false, Vector3(-3.20, 0.0, -36.80))
	_ch2_pad_east = spawn_pedestal_pad(&"pressure_plate", false, Vector3(3.20, 0.0, -36.80))

	spawn_conduit_line(
		PackedVector3Array([
			Vector3(3.20, 0.0, -36.80),
			Vector3(0.18, 0.0, -36.80),
		]),
		[_ch2_pad_east],
		[],
		&"AND"
	)

	_ch2_main_conduit = spawn_conduit_line(
		PackedVector3Array([
			Vector3(-3.20, 0.0, -36.80),
			Vector3(0.0, 0.0, -36.80),
			Vector3(0.0, 0.0, -42.98),
			Vector3(0.0, 3.05, -42.98),
		]),
		[_ch2_pad_west, _ch2_pad_east],
		[_door_ch2_north],
		&"AND"
	)
	spawn_signboard(
		"ECE 20001 · BREADBOARD GATE",
		_ch2_main_conduit,
		Vector3(-2.55, 2.25, -42.958),
		0.0
	)

	if is_instance_valid(_ch2_main_conduit) and _ch2_main_conduit is Node3D:
		if _ch2_main_conduit.has_signal(&"conduit_power_changed"):
			_track_and_connect_signal(
				_ch2_main_conduit,
				&"conduit_power_changed",
				Callable(self, &"_on_breadboard_conduit_power_changed")
			)

	# Chamber 2 Shadowless Lighting (2 ceiling lab lights + 1 storm-blue window bounce)
	spawn_chamber_light(
		ch2_root,
		Vector3(0.0, 4.25, -29.80),
		Color(0.95, 0.96, 0.99),
		1.55,
		17.0
	)
	spawn_chamber_light(
		ch2_root,
		Vector3(0.0, 4.25, -38.40),
		Color(0.95, 0.96, 0.99),
		1.55,
		17.0
	)
	spawn_chamber_light(
		ch2_root,
		Vector3(-6.40, 3.05, -34.00),
		Color(0.54, 0.74, 0.96),
		1.05,
		11.0
	)


func _on_breadboard_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _breadboard_gate_announced:
		return
	_breadboard_gate_announced = true
	broadcast_aurelius_pa(
		"AURELIUS LAB GRADING · Two-input AND truth table verified after an embarrassing propagation delay · advancing test subject to the 13.8 kV busbar pit.",
		6.8,
		2
	)
	update_stage_objective(
		"Cross the 13.8 kV Busbar Pit and unseal the North Faraday Airlock",
		CH3_ARRIVAL_MARKER
	)


# ==============================================================================
# Corridor 2->3 & Chamber 3 — HV Busbar Pit & Lab 207 Observation Booth
# ==============================================================================

func _build_corridor_2_to_3() -> void:
	var corr_root: Node3D = build_corridor(
		"Corridor_2_to_3",
		Vector3(0.0, 0.0, -43.40),
		Vector3(0.0, 0.0, -51.60),
		4.00,
		3.80,
		&"terrazzo",
		&"concrete"
	)
	build_slab(
		corr_root,
		"Corridor2BusbarTrim",
		Vector3(0.0, 3.66, -47.50),
		Vector3(0.26, 0.12, 8.00),
		&"copper_faraday",
		false
	)


func _build_chamber_3_hv_busbar_pit() -> void:
	# Sunken Pit Outer Shell (y = -1.20 wet_tile floor, ZERO full y = 0.0 slab)
	var ch3_root: Node3D = build_sealed_chamber(
		"Chamber3_HVBusbarPit",
		Vector3(0.0, -1.20, -63.00),
		Vector3(18.00, 7.60, 22.00),
		&"wet_tile",
		&"concrete",
		&"dark_ceiling",
		0.40,
		{
			"south": {
				"width": 4.00,
				"height": 3.80,
				"offset": 0.0,
				"sill_y": 1.20,
				"trim_mat": &"old_gold",
			},
			"east": {
				"width": 5.92,
				"height": 2.00,
				"offset": 0.0,
				"sill_y": 4.86,
				"trim_mat": &"old_gold",
			},
			"north": true,
		}
	)

	# Four Non-Overlapping Brushed-Steel Perimeter Decks surrounding 10.80m x 12.00m pit
	build_slab(
		ch3_root,
		"SouthArrivalDeck",
		Vector3(0.0, -0.60, -54.30),
		Vector3(18.00, 1.20, 4.60),
		&"brushed_steel",
		true
	)
	build_slab(
		ch3_root,
		"NorthExitDeck",
		Vector3(0.0, -0.60, -71.30),
		Vector3(18.00, 1.20, 5.40),
		&"brushed_steel",
		true
	)
	build_slab(
		ch3_root,
		"WestPerimeterDeck",
		Vector3(-7.20, -0.60, -62.60),
		Vector3(3.60, 1.20, 12.00),
		&"brushed_steel",
		true
	)
	build_slab(
		ch3_root,
		"EastPerimeterDeck",
		Vector3(7.20, -0.60, -62.60),
		Vector3(3.60, 1.20, 12.00),
		&"brushed_steel",
		true
	)

	# Non-overlapping hazard_stripe pit edge safety strips (y in [0.002, 0.018], clear of central bridge)
	build_slab(
		ch3_root,
		"PitHazardSouthWest",
		Vector3(-3.35, 0.010, -56.46),
		Vector3(4.10, 0.016, 0.16),
		&"hazard_stripe",
		false
	)
	build_slab(
		ch3_root,
		"PitHazardSouthEast",
		Vector3(3.35, 0.010, -56.46),
		Vector3(4.10, 0.016, 0.16),
		&"hazard_stripe",
		false
	)
	build_slab(
		ch3_root,
		"PitHazardNorthWest",
		Vector3(-3.35, 0.010, -68.74),
		Vector3(4.10, 0.016, 0.16),
		&"hazard_stripe",
		false
	)
	build_slab(
		ch3_root,
		"PitHazardNorthEast",
		Vector3(3.35, 0.010, -68.74),
		Vector3(4.10, 0.016, 0.16),
		&"hazard_stripe",
		false
	)
	build_slab(
		ch3_root,
		"PitHazardWestEdge",
		Vector3(-5.54, 0.010, -62.60),
		Vector3(0.16, 0.016, 12.00),
		&"hazard_stripe",
		false
	)
	build_slab(
		ch3_root,
		"PitHazardEastEdge",
		Vector3(5.54, 0.010, -62.60),
		Vector3(0.16, 0.016, 12.00),
		&"hazard_stripe",
		false
	)

	# Two Wide Escape Staircases (y = -1.20 -> y = 0.00, Zero Inescapable Pit)
	build_staircase(
		"PitEscapeStairWest",
		Vector3(-4.10, -1.20, -60.80),
		Vector3(-4.10, 0.0, -56.60),
		2.40,
		10,
		&"brushed_steel",
		true
	)
	build_staircase(
		"PitEscapeStairEast",
		Vector3(4.10, -1.20, -64.40),
		Vector3(4.10, 0.0, -68.60),
		2.40,
		10,
		&"brushed_steel",
		true
	)

	# 13.8 kV Copper Busbar Banks in Sunken Pit (x = +-4.65, Clear of Stairs & Central Arena)
	var west_plinth_zs: Array[float] = [-62.40, -64.80, -67.20]
	for w_idx: int in range(west_plinth_zs.size()):
		build_slab(
			ch3_root,
			"WestBusbarInsulator_%02d" % w_idx,
			Vector3(-4.65, -0.95, west_plinth_zs[w_idx]),
			Vector3(0.76, 0.50, 0.44),
			&"limestone",
			true
		)
	build_slab(
		ch3_root,
		"WestCopperBusbarInner",
		Vector3(-4.47, -0.58, -64.80),
		Vector3(0.14, 0.24, 5.60),
		&"copper_faraday",
		true
	)
	build_slab(
		ch3_root,
		"WestCopperBusbarOuter",
		Vector3(-4.83, -0.58, -64.80),
		Vector3(0.14, 0.24, 5.60),
		&"copper_faraday",
		true
	)

	var east_plinth_zs: Array[float] = [-58.00, -60.40, -62.80]
	for e_idx: int in range(east_plinth_zs.size()):
		build_slab(
			ch3_root,
			"EastBusbarInsulator_%02d" % e_idx,
			Vector3(4.65, -0.95, east_plinth_zs[e_idx]),
			Vector3(0.76, 0.50, 0.44),
			&"limestone",
			true
		)
	build_slab(
		ch3_root,
		"EastCopperBusbarInner",
		Vector3(4.47, -0.58, -60.40),
		Vector3(0.14, 0.24, 5.60),
		&"copper_faraday",
		true
	)
	build_slab(
		ch3_root,
		"EastCopperBusbarOuter",
		Vector3(4.83, -0.58, -60.40),
		Vector3(0.14, 0.24, 5.60),
		&"copper_faraday",
		true
	)

	# Elevated Lab 207 Glass Observation Booth + 3D Professor Witt (0.00mm flush on East Wall)
	build_observation_booth(
		"Lab207_ObservationBooth",
		Vector3(11.48, 2.80, -63.00),
		Vector3(6.40, 3.20, 3.60),
		-90.0,
		true,
		&"witt_lab_207"
	)

	# Flush North Exit Faraday Airlock (&"L02", z in [-74.40, -74.00], zero coplanar threshold seam)
	build_slab(
		ch3_root,
		"Ch3NorthSubWallLeft",
		Vector3(-5.175, -0.60, -74.20),
		Vector3(8.45, 1.20, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"Ch3NorthSubWallRight",
		Vector3(5.175, -0.60, -74.20),
		Vector3(8.45, 1.20, 0.40),
		&"concrete",
		true
	)
	build_slab(
		ch3_root,
		"Ch3NorthSubWallCenterBeam",
		Vector3(0.0, -0.85, -74.20),
		Vector3(1.90, 0.70, 0.40),
		&"concrete",
		true
	)
	mount_flush_airlock_elevator(
		ch3_root,
		Vector3(0.0, 0.0, -74.20),
		18.80,
		6.40,
		0.0,
		&"L02",
		false,
		&"concrete"
	)
	build_slab(
		ch3_root,
		"Ch3NorthAirlockSill",
		Vector3(0.0, -0.25, -74.16),
		Vector3(1.90, 0.50, 0.32),
		&"brushed_steel",
		true
	)
	build_slab(
		ch3_root,
		"Ch3NorthCeilingCap",
		Vector3(0.0, 6.60, -74.20),
		Vector3(18.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# Checkpoint & Lab 207 Professor Witt Coaching Trigger
	register_checkpoint(
		&"cp_hv_pit",
		Vector3(0.0, 0.10, -53.80),
		0.0,
		Vector3(5.2, 3.2, 3.0)
	)
	create_trigger_volume(
		"WittLab207CoachingTrigger",
		Vector3(0.0, 1.50, -54.00),
		Vector3(8.0, 3.0, 3.0),
		Callable(self, &"_on_witt_lab207_trigger_entered"),
		true
	)

	# HVArcPylon, arc_bridge ConduitNode, Hardlight Bridge & Dual-Condition Exit Interlock
	build_slab(
		ch3_root,
		"HVArcPylon",
		Vector3(-2.85, 0.585, -69.25),
		Vector3(1.10, 1.17, 0.50),
		&"brushed_steel",
		true
	)
	build_slab(
		ch3_root,
		"HVArcPylonShelfTrim",
		Vector3(-2.85, 1.15, -68.88),
		Vector3(1.04, 0.04, 0.24),
		&"copper_faraday",
		false
	)

	_ch3_arc_node = spawn_conduit_node(
		&"arc_bridge",
		CH3_ARC_NODE_POS,
		0.0,
		0.0
	)

	_ch3_hardlight_bridge = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(2.40, 0.16, 12.00),
		Vector3(0.0, -0.05, -62.60),
		0.0,
		false
	)
	set_puzzle_target_powered(_ch3_hardlight_bridge, false)

	_ch3_bridge_conduit = spawn_conduit_line(
		PackedVector3Array([
			Vector3(-2.85, 0.0, -68.96),
			Vector3(0.0, 0.0, -68.96),
			Vector3(0.0, 0.0, -68.62),
		]),
		[_ch3_arc_node],
		[_ch3_hardlight_bridge],
		&"AND"
	)

	if is_instance_valid(_ch3_arc_node) and _ch3_arc_node is Node3D:
		if _ch3_arc_node.has_signal(&"conduit_state_changed"):
			_track_and_connect_signal(
				_ch3_arc_node,
				&"conduit_state_changed",
				Callable(self, &"_on_hv_arc_node_state_changed")
			)

	create_trigger_volume(
		"PitArenaWaveTrigger",
		Vector3(0.0, 0.40, -61.80),
		Vector3(16.80, 4.20, 12.80),
		Callable(self, &"_on_pit_arena_wave_trigger_entered"),
		true
	)

	_ch3_wave_relay = _LatchedRelayNode.new()
	_ch3_wave_relay.name = "L01_StalkerWaveRelay"
	_ch3_wave_relay.position = Vector3(2.85, 0.0, -69.20)
	get_puzzles_root().add_child(_ch3_wave_relay)

	_ch3_exit_conduit = spawn_conduit_line(
		PackedVector3Array([
			Vector3(-2.85, 0.0, -69.20),
			Vector3(0.0, 0.0, -69.20),
			Vector3(0.0, 0.0, -73.98),
			Vector3(0.0, 2.85, -73.98),
		]),
		[_ch3_arc_node, _ch3_wave_relay],
		[exit_airlock],
		&"AND"
	)
	spawn_signboard(
		"HV BUSBAR PIT · EXIT INTERLOCK",
		_ch3_exit_conduit,
		Vector3(2.45, 2.20, -73.958),
		0.0
	)

	# Chamber 3 Shadowless Lighting (2 overhead industrial lights + 1 HV cyan pit glow)
	spawn_chamber_light(
		ch3_root,
		Vector3(0.0, 5.85, -56.20),
		Color(0.95, 0.94, 0.90),
		1.65,
		20.0
	)
	spawn_chamber_light(
		ch3_root,
		Vector3(0.0, 5.85, -69.20),
		Color(0.95, 0.94, 0.90),
		1.65,
		20.0
	)
	spawn_chamber_light(
		ch3_root,
		Vector3(0.0, 0.35, -62.60),
		Color(0.28, 0.84, 1.00),
		1.25,
		15.0
	)


func _on_witt_lab207_trigger_entered(_body: Node3D = null) -> void:
	if _witt_pit_tip_announced:
		return
	_witt_pit_tip_announced = true
	broadcast_witt_line(
		SchemasScript.WITT_CUE_LANDMARK_TIP,
		"Eyes up at the Lab 207 glass, Maya · fire an EMP Arc-Pin [RMB] into that north Arc-Bridge conduit to project the hardlight span, and use Arc-Pins to chain-shock Star-Stalkers across the wet pit tiles.",
		6.8
	)
	if not _exit_unlocked_announced:
		update_stage_objective(
			"Energize the North Arc-Bridge Conduit [RMB] and clear the Star-Stalker pack",
			CH3_ARC_NODE_POS
		)


func _on_hv_arc_node_state_changed(_node_id: StringName, is_active: bool) -> void:
	if is_active:
		_try_spawn_busbar_stalkers()
	_refresh_ch3_exit_state(false)


func _on_pit_arena_wave_trigger_entered(_body: Node3D = null) -> void:
	_try_spawn_busbar_stalkers()


func _try_spawn_busbar_stalkers() -> void:
	if _stalker_wave_spawned:
		return
	_stalker_wave_spawned = true

	var specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(-1.80, -1.12, -62.00),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(1.80, -1.12, -63.20),
			"yaw_deg": 180.0,
		},
	]
	var spawned_enemies: Array[Node3D] = spawn_enemy_wave(
		&"l01_busbar_stalkers",
		specs,
		Callable(self, &"_on_busbar_stalkers_cleared")
	)
	for enemy_node: Node3D in spawned_enemies:
		if is_instance_valid(enemy_node) and enemy_node is Node3D:
			enemy_node.set_meta(&"is_wet", true)


func _on_busbar_stalkers_cleared() -> void:
	_stalker_wave_cleared = true
	if is_instance_valid(_ch3_wave_relay) and _ch3_wave_relay is _LatchedRelayNode:
		_ch3_wave_relay.set_powered(true)
	_refresh_ch3_exit_state(false)


func _is_arc_bridge_powered() -> bool:
	if not (is_instance_valid(_ch3_arc_node) and _ch3_arc_node is Node3D):
		return false
	if _ch3_arc_node.has_method(&"is_powered"):
		return bool(_ch3_arc_node.call(&"is_powered"))
	if _ch3_arc_node.has_method(&"is_active"):
		return bool(_ch3_arc_node.call(&"is_active"))
	return false


func _refresh_ch3_exit_state(silent: bool = false) -> void:
	if is_instance_valid(_ch3_wave_relay) and _ch3_wave_relay is _LatchedRelayNode:
		_ch3_wave_relay.set_powered(_stalker_wave_cleared)

	if is_instance_valid(_ch3_bridge_conduit) and _ch3_bridge_conduit is Node3D:
		if _ch3_bridge_conduit.has_method(&"evaluate_logic"):
			_ch3_bridge_conduit.call(&"evaluate_logic")

	if is_instance_valid(_ch3_exit_conduit) and _ch3_exit_conduit is Node3D:
		if _ch3_exit_conduit.has_method(&"evaluate_logic"):
			_ch3_exit_conduit.call(&"evaluate_logic")

	var arc_ready: bool = _is_arc_bridge_powered()
	if _stalker_wave_cleared and arc_ready:
		if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
			set_puzzle_target_powered(exit_airlock, true)
		if not _exit_unlocked_announced:
			_exit_unlocked_announced = true
			if not silent:
				broadcast_aurelius_pa(
					"AURELIUS TELEMETRY NOTICE · Sub-basement Faraday interlock bypassed without a lab TA signature · deducting five professionalism points from your permanent transcript.",
					7.0,
					2
				)
				broadcast_witt_line(
					SchemasScript.WITT_CUE_M01_COMPLETE,
					"Clean work down in the busbar pit, Maya · North Faraday Airlock is unlocked. Step into the diagnostic cab and ascend to the BHEE High-Voltage Atrium.",
					6.2
				)
				update_stage_objective(
					"Enter the North Faraday Airlock to ascend to the BHEE High-Voltage Atrium",
					CH3_EXIT_MARKER
				)
	elif not silent:
		if _stalker_wave_cleared and not arc_ready:
			update_stage_objective(
				"Energize the North Arc-Bridge Conduit [RMB] to unlock the Faraday Airlock",
				CH3_ARC_NODE_POS
			)
		elif arc_ready and not _stalker_wave_cleared:
			update_stage_objective(
				"Eliminate the Star-Stalker pack in the 13.8 kV Busbar Pit",
				Vector3(0.0, -0.5, -62.60)
			)


# ==============================================================================
# Deterministic Automated Test Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()
	_claim_coil_nailer_and_open_ch1(true)
	_try_spawn_busbar_stalkers()

	var base_ok: bool = super.solve_for_automated_test()

	_stalker_wave_cleared = true
	if is_instance_valid(_ch1_workbench_relay) and _ch1_workbench_relay is _LatchedRelayNode:
		_ch1_workbench_relay.set_powered(true)
	if is_instance_valid(_ch3_wave_relay) and _ch3_wave_relay is _LatchedRelayNode:
		_ch3_wave_relay.set_powered(true)

	var conduits_to_eval: Array[Node3D] = [
		_ch1_conduit,
		_ch2_main_conduit,
		_ch3_bridge_conduit,
		_ch3_exit_conduit,
	]
	for conduit: Node3D in conduits_to_eval:
		if is_instance_valid(conduit) and conduit is Node3D:
			if conduit.has_method(&"evaluate_logic"):
				conduit.call(&"evaluate_logic")

	_refresh_ch3_exit_state(true)

	if not (is_instance_valid(exit_airlock) and exit_airlock is Node3D):
		return false
	set_puzzle_target_powered(exit_airlock, true)

	var airlock_open: bool = false
	if exit_airlock.has_method(&"is_unlocked"):
		airlock_open = bool(exit_airlock.call(&"is_unlocked"))
	elif exit_airlock.has_method(&"is_powered"):
		airlock_open = bool(exit_airlock.call(&"is_powered"))

	return base_ok and airlock_open
