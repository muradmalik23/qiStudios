class_name L10_PmuBroadcastTower
extends "res://levels/CampaignStageBase.gd"
## Level L10 — 99.9 FM Carrier Wave (Purdue Memorial Union Great Hall & Copper Spire).
##
## Act III collegiate-gothic mastery & aerial-defense stage ascending 48.5m from the
## vaulted 1924 Purdue Memorial Union Great Hall (Y = 0.00m) onto the rain-slicked
## Copper Roof Terrace (Y = 16.00m, safe recovery court Y = 12.50m) and crowning at
## Sable's 32.50m 99.9 FM Broadcast Spire Deck (mast peak Y = 48.50m).
##
## Strictly zero non-M1 parse-time preloads; all lights non-shadow-casting; 0.00mm
## flush architectural seams; full 4-side containment colliders preventing void falls.

const WAVE_ID_SPIRE_SIEGE: StringName = &"l10_spire_aerial_wave"
const CUTSCENE_ID_SPIRE_SIGNAL: StringName = &"cs_10_sable_spire_signal"
const TERMINAL_ID_SPIRE_RELAY: StringName = &"l10_pmu_999fm_transmitter"
const LOG_ALIAS_SABLE_PIRATE: StringName = &"log_05_sable_pirate"
const CANONICAL_LOG_ID_SABLE: StringName = &"LOG_BS_05"


class _StageBoolLatch extends Node3D:
	signal state_changed(node_id: StringName, is_active: bool)

	var node_id: StringName = &"STAGE_LATCH"
	var _active: bool = false

	func set_powered(active: bool) -> void:
		if _active == active:
			return
		_active = active
		state_changed.emit(node_id, _active)

	func is_powered() -> bool:
		return _active

	func is_active() -> bool:
		return _active


# ==============================================================================
# Chamber 1 — PMU 1924 Great Hall Puzzle & Arsenal References
# ==============================================================================
var _workbench_c1: Node3D = null
var _cnode_arc: Node3D = null
var _cnode_cryo: Node3D = null
var _cnode_plasma: Node3D = null
var _cnode_rail: Node3D = null
var _laser_c1_emitter: Node3D = null
var _laser_c1_splitter: Node3D = null
var _laser_c1_recv_nw: Node3D = null
var _laser_c1_recv_ne: Node3D = null
var _door_c1_exit: Node3D = null
var _conduit_c1: Node3D = null
var _c1_lock_announced: bool = false

# ==============================================================================
# Chamber 2 — Rain-Slicked Copper Roof Parapet & Hard-Light Bridge References
# ==============================================================================
var _disp_c2: Node3D = null
var _pad_c2_cap: Node3D = null
var _bridge_c2_south: Node3D = null
var _bridge_c2_north: Node3D = null
var _laser_c2_emitter: Node3D = null
var _laser_c2_prism: Node3D = null
var _laser_c2_recv: Node3D = null
var _door_c2_exit: Node3D = null
var _conduit_c2_bridge1: Node3D = null
var _conduit_c2_bridge2: Node3D = null
var _c2_bridge2_announced: bool = false

# ==============================================================================
# Chamber 3 — 32.5m PMU Broadcast Spire Defense & Sable References
# ==============================================================================
var _sable_ally: Node3D = null
var _sable_audio_log: Node3D = null
var _spire_relay_terminal: Node3D = null
var _spire_enemies: Array[Node3D] = []
var _latch_spire_wave: _StageBoolLatch = null
var _latch_spire_relay: _StageBoolLatch = null
var _conduit_c3_spire: Node3D = null

var _spire_engaged: bool = false
var _spire_wave_cleared: bool = false
var _spire_relay_hacked: bool = false
var _spire_finale_completed: bool = false

# Custom stained-glass & beacon emissive material cache (cleaned on _exit_tree)
var _stage_custom_materials: Dictionary = {}


func _init() -> void:
	level_id = &"L10"
	level_index = 10
	stage_title = "99.9 FM Carrier Wave"
	stage_subtitle = "ACT III · PURDUE MEMORIAL UNION GREAT HALL & COPPER SPIRE"
	is_outdoor_stage = true


func _exit_tree() -> void:
	_workbench_c1 = null
	_cnode_arc = null
	_cnode_cryo = null
	_cnode_plasma = null
	_cnode_rail = null
	_laser_c1_emitter = null
	_laser_c1_splitter = null
	_laser_c1_recv_nw = null
	_laser_c1_recv_ne = null
	_door_c1_exit = null
	_conduit_c1 = null

	_disp_c2 = null
	_pad_c2_cap = null
	_bridge_c2_south = null
	_bridge_c2_north = null
	_laser_c2_emitter = null
	_laser_c2_prism = null
	_laser_c2_recv = null
	_door_c2_exit = null
	_conduit_c2_bridge1 = null
	_conduit_c2_bridge2 = null

	_sable_ally = null
	_sable_audio_log = null
	_spire_relay_terminal = null
	_spire_enemies.clear()
	_latch_spire_wave = null
	_latch_spire_relay = null
	_conduit_c3_spire = null
	_stage_custom_materials.clear()

	super._exit_tree()


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	_ensure_full_l10_arsenal(true)
	update_stage_objective(
		"Unlock the PMU Great Hall Quad-Arsenal Lock & Stained-Glass Beam Splitter",
		Vector3(0.0, 1.40, -18.00)
	)


func _build_stage() -> void:
	_c1_lock_announced = false
	_c2_bridge2_announced = false
	_spire_engaged = false
	_spire_wave_cleared = false
	_spire_relay_hacked = false
	_spire_finale_completed = false
	_spire_enemies.clear()

	_ensure_full_l10_arsenal(false)

	_build_chamber_1_pmu_great_hall()
	_build_stairwell_1_gothic_ascent()
	_build_chamber_2_copper_roof_parapet()
	_build_stairwell_2_belfry_ascent()
	_build_chamber_3_broadcast_spire()
	_build_pmu_campus_skyline_vista()

	_enforce_shadowless_local_lights(self)


# ==============================================================================
# Full Act III 4-Weapon, 4-Quickhack & Grenade Loadout Guarantee
# ==============================================================================

func _ensure_full_l10_arsenal(restore_vitals_and_ammo: bool = true) -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not (is_instance_valid(gs) and gs is Node):
		return

	var default_specs: Dictionary = SchemasScript.get_default_weapon_specs()
	for weapon_id: StringName in SchemasScript.ALL_WEAPON_IDS:
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", weapon_id)
		if restore_vitals_and_ammo and gs.has_method(&"set_weapon_ammo"):
			var mag_cap: int = 18
			var res_cap: int = 90
			if default_specs.has(weapon_id):
				var spec_var: Variant = default_specs[weapon_id]
				if is_instance_valid(spec_var) and spec_var is SchemasScript.WeaponSpec:
					var wspec: SchemasScript.WeaponSpec = spec_var as SchemasScript.WeaponSpec
					mag_cap = maxi(1, wspec.mag_size)
					res_cap = maxi(mag_cap * 3, wspec.max_reserve)
			gs.call(&"set_weapon_ammo", weapon_id, mag_cap, res_cap)

	for hack_id: StringName in SchemasScript.ALL_QUICKHACK_IDS:
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", hack_id)

	if "max_grenade_count" in gs and "grenade_count" in gs:
		var max_grenades: int = maxi(4, int(gs.get(&"max_grenade_count")))
		gs.set(&"max_grenade_count", max_grenades)
		if restore_vitals_and_ammo or int(gs.get(&"grenade_count")) < 2:
			gs.set(&"grenade_count", max_grenades)

	if restore_vitals_and_ammo:
		if gs.has_method(&"heal_player"):
			gs.call(&"heal_player", 100.0, 100.0)
		if "max_cyber_ram" in gs and gs.has_method(&"set_cyber_ram"):
			var max_ram: float = maxf(8.0, float(gs.get(&"max_cyber_ram")))
			gs.call(&"set_cyber_ram", max_ram)


# ==============================================================================
# Chamber 1 — PMU 1924 Collegiate Gothic Great Hall (Y = 0.00m, Z in [-32.0, 0.0])
# ==============================================================================

func _build_chamber_1_pmu_great_hall() -> void:
	var c1_root: Node3D = build_sealed_chamber(
		"Chamber1_PmuGreatHall",
		Vector3(0.0, 0.0, -16.00),
		Vector3(26.00, 10.50, 32.00),
		&"terrazzo",
		&"purdue_brick",
		&"acoustic_oak",
		0.40,
		{"south": true, "north": true}
	)

	# 1. South Entry Airlock (Z in [0.00, +0.40]) + 0.00mm flush floor/ceiling caps & Gothic South Gable
	mount_flush_airlock_elevator(
		c1_root,
		Vector3(0.0, 0.0, 0.20),
		26.80,
		10.50,
		180.0,
		&"",
		true,
		&"purdue_brick"
	)
	build_slab(c1_root, "SouthAirlockLipFloor", Vector3(0.0, -0.25, 0.20), Vector3(26.80, 0.50, 0.40), &"terrazzo", true)
	build_slab(c1_root, "SouthAirlockLipCeiling", Vector3(0.0, 10.70, 0.20), Vector3(26.80, 0.40, 0.40), &"acoustic_oak", true)
	build_slab(c1_root, "SouthExteriorGableWall", Vector3(0.0, 12.35, 0.20), Vector3(26.80, 2.90, 0.40), &"purdue_brick", true)
	build_slab(c1_root, "SouthExteriorGableCoping", Vector3(0.0, 13.92, 0.20), Vector3(27.00, 0.24, 0.52), &"limestone", false)

	register_checkpoint(&"spawn", Vector3(0.0, 0.05, -2.40), 0.0)

	# 2. North Roof-Access BoilerKeyDoor (Z in [-32.40, -32.00]) + 0.00mm flush caps & Upper Tower Bulkhead
	_door_c1_exit = mount_flush_boiler_door(
		c1_root,
		Vector3(0.0, 0.0, -32.20),
		26.80,
		10.50,
		0.0,
		&"door_pmu_roof_access",
		"PMU COPPER ROOF TERRACE",
		true,
		&"purdue_brick"
	)
	build_slab(c1_root, "NorthDoorLipFloor", Vector3(0.0, -0.25, -32.20), Vector3(26.80, 0.50, 0.40), &"terrazzo", true)
	build_slab(c1_root, "NorthDoorLipCeiling", Vector3(0.0, 10.70, -32.20), Vector3(26.80, 0.40, 0.40), &"acoustic_oak", true)
	# Seals Stairwell 1's South upper face up to Y = 21.80m and forms the 1924 PMU tower exterior riser
	build_slab(c1_root, "NorthTowerUpperBulkhead", Vector3(0.0, 16.35, -32.20), Vector3(26.80, 10.90, 0.40), &"purdue_brick", true)
	build_slab(c1_root, "NorthTowerBeltcourse", Vector3(0.0, 21.92, -32.20), Vector3(27.04, 0.24, 0.56), &"limestone", false)

	# Exterior Great Hall pitched copper roof massing (visible when looking back South from Roof/Spire)
	build_slab(c1_root, "GreatHallCopperRoofDeck", Vector3(0.0, 12.10, -16.00), Vector3(26.80, 2.40, 31.60), &"copper_faraday", true)
	build_slab(c1_root, "GreatHallCopperRoofRidge", Vector3(0.0, 13.70, -16.00), Vector3(14.00, 0.80, 31.60), &"copper_faraday", false)

	# 3. 1924 Collegiate Gothic Great Hall Architectural Detailing
	_build_great_hall_gothic_detailing(c1_root)

	# 4. Prof. Witt Elevated Gothic Balcony Observation Booth on East Clerestory
	build_observation_booth(
		"WittGreatHallBooth",
		Vector3(10.60, 4.40, -8.50),
		Vector3(4.20, 3.00, 3.00),
		-90.0,
		true,
		&"witt_pmu_hall"
	)
	for corbel_z: float in [-6.80, -8.50, -10.20]:
		build_slab(
			c1_root,
			"WittBalconyCorbel_%d" % int(absf(corbel_z * 10.0)),
			Vector3(11.45, 3.82, corbel_z),
			Vector3(2.90, 0.84, 0.42),
			&"limestone",
			true
		)

	# 5. Restock CircuitWorkbench + Repeatable Full-Arsenal Resupply Trigger
	_workbench_c1 = spawn_workbench(Vector3(-8.80, 0.0, -5.20), 45.0, SchemasScript.WEAPON_LORENTZ_RAILGUN)
	build_slab(c1_root, "WorkbenchDaisTrim", Vector3(-8.80, 0.03, -5.20), Vector3(2.80, 0.06, 1.90), &"limestone", false)
	create_trigger_volume(
		"GreatHallWorkbenchResupplyTrigger",
		Vector3(-8.80, 1.40, -5.20),
		Vector3(4.20, 2.80, 4.20),
		Callable(self, &"_on_great_hall_workbench_entered"),
		false
	)
	create_trigger_volume(
		"GreatHallIntroCueTrigger",
		Vector3(0.0, 1.60, -4.80),
		Vector3(12.00, 3.20, 3.20),
		Callable(self, &"_on_great_hall_entry_triggered"),
		true
	)

	# 6. Mastery Puzzle — The Quad-Conduit Lock + Stained-Glass Beam Splitter
	# Station A (West-South): Arc Bridge (Coil-Nailer EMP Arc-Pin or [Q] Short-Circuit)
	build_slab(c1_root, "Plinth_ArcBridge", Vector3(-9.60, 0.45, -11.50), Vector3(1.44, 0.90, 1.44), &"limestone", true)
	build_slab(c1_root, "PlinthCap_ArcBridge", Vector3(-9.60, 0.92, -11.50), Vector3(1.54, 0.06, 1.54), &"old_gold", false)
	_cnode_arc = spawn_conduit_node(&"arc_bridge", Vector3(-9.60, 1.36, -11.50), 90.0, 0.0)
	_spawn_hint_plaque(
		c1_root,
		"Plaque_ArcBridge",
		Vector3(-9.60, 2.35, -11.50),
		90.0,
		"I · ARC BRIDGE · COIL ARC-PIN OR SHORT-CIRCUIT"
	)

	# Station B (West-North): Cryo-Turbine recessed in West Gothic Ventilation Arch (permanent latch!)
	# At X = -11.80 facing +X (yaw = 90 deg), the 2.20m turbine draft ends at X = -9.60,
	# leaving 100% safe clearance across the nave and West laser receiver (X = -6.00).
	build_slab(c1_root, "VentArch_Sill", Vector3(-12.00, 0.34, -20.50), Vector3(1.90, 0.68, 4.60), &"limestone", true)
	build_slab(c1_root, "VentArch_LeftPier", Vector3(-12.10, 2.55, -22.65), Vector3(1.70, 5.10, 0.46), &"limestone", true)
	build_slab(c1_root, "VentArch_RightPier", Vector3(-12.10, 2.55, -18.35), Vector3(1.70, 5.10, 0.46), &"limestone", true)
	build_slab(c1_root, "VentArch_Header", Vector3(-12.10, 4.86, -20.50), Vector3(1.70, 0.52, 4.76), &"copper_faraday", true)
	_cnode_cryo = spawn_conduit_node(&"cryo_turbine", Vector3(-11.80, 2.60, -20.50), 90.0, 0.0)
	_spawn_hint_plaque(
		c1_root,
		"Plaque_CryoTurbine",
		Vector3(-11.20, 4.86, -20.50),
		90.0,
		"II · VENT TURBINE · CRYO-SCATTER FREEZE"
	)

	# Station C (East-South): Plasma Cryo-Lock (-196C ice block -> Zucrow Plasma or Thermite)
	build_slab(c1_root, "Plinth_PlasmaCryo", Vector3(9.60, 0.35, -11.50), Vector3(1.50, 0.70, 1.50), &"limestone", true)
	build_slab(c1_root, "PlinthCap_PlasmaCryo", Vector3(9.60, 0.72, -11.50), Vector3(1.60, 0.06, 1.60), &"old_gold", false)
	_cnode_plasma = spawn_conduit_node(&"plasma_cryolock", Vector3(9.60, 1.45, -11.50), -90.0, 0.0)
	_spawn_hint_plaque(
		c1_root,
		"Plaque_PlasmaCryo",
		Vector3(9.60, 2.55, -11.50),
		-90.0,
		"III · CRYO-LOCK · ZUCROW PLASMA OR THERMITE"
	)

	# Station D (East-North): Rail Breaker (Armored Dielectric Fuse -> Lorentz Railgun Pierce)
	build_slab(c1_root, "Plinth_RailBreaker", Vector3(9.60, 0.55, -20.50), Vector3(1.36, 1.10, 1.36), &"limestone", true)
	build_slab(c1_root, "PlinthCap_RailBreaker", Vector3(9.60, 1.12, -20.50), Vector3(1.46, 0.06, 1.46), &"old_gold", false)
	_cnode_rail = spawn_conduit_node(&"rail_breaker", Vector3(9.60, 1.50, -20.50), -90.0, 0.0)
	_spawn_hint_plaque(
		c1_root,
		"Plaque_RailBreaker",
		Vector3(9.60, 2.55, -20.50),
		-90.0,
		"IV · DIELECTRIC FUSE · LORENTZ RAILGUN PIERCE"
	)

	# Station E (Central Nave): Stained-Glass Optical Beam Splitter
	# Emitter at (0, 0, -11) fires North (-Z) to Splitter Prism at (0, 0, -18).
	# Splitter starts at -45.0 deg (lighting NE only); rotating +90 deg (2x [E] to +45.0 deg)
	# splits primary_dir (-basis.z) to NW (-6, 0, -24) AND split_dir (+basis.x) to NE (+6, 0, -24)!
	_laser_c1_emitter = spawn_laser_node(&"emitter", Vector3(0.0, 0.0, -11.00), 0.0, false, 0.0)
	_laser_c1_splitter = spawn_laser_node(&"prism", Vector3(0.0, 0.0, -18.00), -45.0, true, 0.0)
	_laser_c1_recv_nw = spawn_laser_node(&"receiver", Vector3(-6.00, 0.0, -24.00), 135.0, false, 0.0)
	_laser_c1_recv_ne = spawn_laser_node(&"receiver", Vector3(6.00, 0.0, -24.00), -135.0, false, 0.0)

	# Ornate Gothic Stained-Glass Splitter Arch Frame (piers at X = +-1.90m -> 100% clear of all 3 beams!)
	build_slab(c1_root, "SplitterArchPierWest", Vector3(-1.90, 1.55, -18.00), Vector3(0.38, 3.10, 0.38), &"limestone", true)
	build_slab(c1_root, "SplitterArchPierEast", Vector3(1.90, 1.55, -18.00), Vector3(0.38, 3.10, 0.38), &"limestone", true)
	build_slab(c1_root, "SplitterArchLintel", Vector3(0.0, 3.22, -18.00), Vector3(4.28, 0.26, 0.44), &"limestone", true)
	build_slab(c1_root, "SplitterArchGoldCrest", Vector3(0.0, 3.44, -18.00), Vector3(2.80, 0.18, 0.48), &"old_gold", false)
	_add_emissive_stained_pane(
		c1_root,
		"SplitterArchTransomGold",
		Vector3(0.0, 2.86, -18.00),
		Vector3(3.36, 0.42, 0.06),
		Color(0.96, 0.74, 0.20, 1.0),
		2.60
	)
	_spawn_hint_plaque(
		c1_root,
		"Plaque_BeamSplitter",
		Vector3(0.0, 3.22, -17.74),
		0.0,
		"V · STAINED-GLASS SPLITTER · ROTATE PRISM TO TWIN RECEIVERS"
	)

	# 7. 6-Input AND PowerConduitLine + Chamber Signboard
	var c1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-9.60, 0.04, -11.50),
		Vector3(-9.60, 0.04, -20.50),
		Vector3(-6.00, 0.04, -24.00),
		Vector3(0.0, 0.04, -27.20),
		Vector3(6.00, 0.04, -24.00),
		Vector3(9.60, 0.04, -20.50),
		Vector3(9.60, 0.04, -11.50),
		Vector3(9.60, 0.04, -27.20),
		Vector3(0.0, 0.04, -27.20),
		Vector3(0.0, 0.04, -31.95),
	])
	_conduit_c1 = spawn_conduit_line(
		c1_waypoints,
		[_cnode_arc, _cnode_cryo, _cnode_plasma, _cnode_rail, _laser_c1_recv_nw, _laser_c1_recv_ne],
		[_door_c1_exit],
		&"AND"
	)
	if is_instance_valid(_conduit_c1) and _conduit_c1.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_conduit_c1,
			&"conduit_power_changed",
			Callable(self, &"_on_c1_quad_conduit_power_changed")
		)

	spawn_signboard(
		"PMU GREAT HALL · QUAD-ARSENAL LOCK",
		_conduit_c1,
		Vector3(2.85, 2.35, -31.94),
		0.0
	)


func _build_great_hall_gothic_detailing(c1_root: Node3D) -> void:
	# Acoustic-oak wainscoting & limestone dado cap along West & East nave walls
	build_slab(c1_root, "WestNaveWainscot", Vector3(-12.88, 1.15, -16.00), Vector3(0.24, 2.30, 31.20), &"acoustic_oak", false)
	build_slab(c1_root, "WestNaveDadoCap", Vector3(-12.84, 2.34, -16.00), Vector3(0.30, 0.10, 31.20), &"limestone", false)
	build_slab(c1_root, "EastNaveWainscot", Vector3(12.88, 1.15, -16.00), Vector3(0.24, 2.30, 31.20), &"acoustic_oak", false)
	build_slab(c1_root, "EastNaveDadoCap", Vector3(12.84, 2.34, -16.00), Vector3(0.30, 0.10, 31.20), &"limestone", false)

	# Stepped limestone Gothic arcade pilasters & overhead acoustic-oak hammerbeam trusses
	var truss_z_positions: Array[float] = [-4.20, -14.80, -18.00, -24.80, -29.40]
	for idx: int in range(truss_z_positions.size()):
		var tz: float = truss_z_positions[idx]
		build_slab(c1_root, "GothicPilasterWest_%d" % idx, Vector3(-12.66, 5.25, tz), Vector3(0.68, 10.50, 0.72), &"limestone", true)
		build_slab(c1_root, "GothicPilasterEast_%d" % idx, Vector3(12.66, 5.25, tz), Vector3(0.68, 10.50, 0.72), &"limestone", true)
		# Overhead hammerbeam tie-beam + stepped Gothic arch ribs (Y >= 8.10m, well above Witt's booth)
		build_slab(c1_root, "HammerbeamTie_%d" % idx, Vector3(0.0, 8.35, tz), Vector3(25.20, 0.36, 0.44), &"acoustic_oak", false)
		build_slab(c1_root, "HammerbeamCollar_%d" % idx, Vector3(0.0, 9.55, tz), Vector3(15.60, 0.32, 0.40), &"acoustic_oak", false)
		build_slab(c1_root, "HammerbeamKingPost_%d" % idx, Vector3(0.0, 9.45, tz), Vector3(0.38, 1.90, 0.38), &"old_gold", false)
		build_slab(c1_root, "HammerbeamKneeWest_%d" % idx, Vector3(-10.60, 7.75, tz), Vector3(3.40, 0.85, 0.36), &"acoustic_oak", false)
		build_slab(c1_root, "HammerbeamKneeEast_%d" % idx, Vector3(10.60, 7.75, tz), Vector3(3.40, 0.85, 0.36), &"acoustic_oak", false)

	# Central ridge beam running full length of the Great Hall vault
	build_slab(c1_root, "VaultRidgeTimber", Vector3(0.0, 10.28, -16.00), Vector3(0.46, 0.42, 31.80), &"acoustic_oak", false)

	# Glowing Clerestory Stained-Glass Lancet Windows (West & East nave walls)
	var stained_palette: Array[Color] = [
		Color(0.95, 0.72, 0.18, 1.0),
		Color(0.86, 0.18, 0.24, 1.0),
		Color(0.20, 0.48, 0.94, 1.0),
		Color(0.95, 0.72, 0.18, 1.0),
	]
	var west_lancet_zs: Array[float] = [-6.80, -11.50, -21.50, -27.20]
	for w_idx: int in range(west_lancet_zs.size()):
		var wz: float = west_lancet_zs[w_idx]
		var wcol: Color = stained_palette[w_idx % stained_palette.size()]
		_build_stained_glass_lancet(c1_root, "WestLancet_%d" % w_idx, Vector3(-12.90, 6.80, wz), 90.0, 2.20, 3.60, wcol)

	var east_lancet_zs: Array[float] = [-4.00, -16.40, -21.50, -27.20]
	for e_idx: int in range(east_lancet_zs.size()):
		var ez: float = east_lancet_zs[e_idx]
		var ecol: Color = stained_palette[(e_idx + 1) % stained_palette.size()]
		_build_stained_glass_lancet(c1_root, "EastLancet_%d" % e_idx, Vector3(12.90, 6.80, ez), -90.0, 2.20, 3.60, ecol)

	# Monumental North Chancel Stained-Glass Triptych above the North BoilerKeyDoor
	_build_stained_glass_lancet(
		c1_root,
		"NorthChancelCenterLancet",
		Vector3(0.0, 6.95, -31.92),
		0.0,
		3.20,
		4.40,
		Color(0.96, 0.74, 0.18, 1.0)
	)
	_build_stained_glass_lancet(
		c1_root,
		"NorthChancelWestLancet",
		Vector3(-4.40, 6.55, -31.92),
		0.0,
		2.10,
		3.50,
		Color(0.86, 0.18, 0.24, 1.0)
	)
	_build_stained_glass_lancet(
		c1_root,
		"NorthChancelEastLancet",
		Vector3(4.40, 6.55, -31.92),
		0.0,
		2.10,
		3.50,
		Color(0.20, 0.48, 0.94, 1.0)
	)

	# Warm 1924 Great Hall Chandelier Wash Lights (all shadow_enabled = false via spawn_chamber_light)
	spawn_chamber_light(c1_root, Vector3(0.0, 7.60, -6.50), Color(1.0, 0.88, 0.68), 1.95, 20.0)
	spawn_chamber_light(c1_root, Vector3(0.0, 7.60, -16.00), Color(1.0, 0.86, 0.64), 2.10, 22.0)
	spawn_chamber_light(c1_root, Vector3(0.0, 7.60, -25.50), Color(1.0, 0.88, 0.68), 1.95, 20.0)


func _build_stained_glass_lancet(
	parent: Node3D,
	lancet_name: String,
	center: Vector3,
	yaw_deg: float,
	width: float,
	height: float,
	tint: Color
) -> void:
	var frame: Node3D = Node3D.new()
	frame.name = lancet_name
	frame.position = center
	frame.rotation.y = deg_to_rad(yaw_deg)
	parent.add_child(frame)

	var frame_t: float = 0.16
	build_slab(frame, "MullionLeft", Vector3(-(width * 0.5 + 0.08), 0.0, 0.0), Vector3(0.16, height, frame_t), &"limestone", false)
	build_slab(frame, "MullionRight", Vector3(width * 0.5 + 0.08, 0.0, 0.0), Vector3(0.16, height, frame_t), &"limestone", false)
	build_slab(frame, "MullionCenter", Vector3(0.0, -0.10, 0.02), Vector3(0.10, height - 0.24, frame_t), &"limestone", false)
	build_slab(frame, "LancetSill", Vector3(0.0, -(height * 0.5 + 0.09), 0.02), Vector3(width + 0.44, 0.18, frame_t + 0.08), &"limestone", false)
	build_slab(frame, "LancetArchHeader", Vector3(0.0, height * 0.5 + 0.10, 0.02), Vector3(width + 0.36, 0.20, frame_t + 0.04), &"limestone", false)
	build_slab(frame, "LancetArchApex", Vector3(0.0, height * 0.5 + 0.30, 0.02), Vector3(width * 0.56, 0.22, frame_t + 0.04), &"old_gold", false)

	_add_emissive_stained_pane(frame, "StainedPaneMain", Vector3(0.0, 0.0, -0.02), Vector3(width, height, 0.05), tint, 2.35)
	spawn_chamber_light(frame, Vector3(0.0, -0.20, 0.85), tint, 0.95, 11.5)


# ==============================================================================
# Enclosed Gothic Stairwell 1 (Z in [-68.40, -32.40], Y = 0.00m -> 16.00m)
# ==============================================================================

func _build_stairwell_1_gothic_ascent() -> void:
	var s1_root: Node3D = Node3D.new()
	s1_root.name = "Stairwell1_GreatHallToRoof"
	get_geometry_root().add_child(s1_root)

	# Solid sub-foundation & stepped masonry cores so zero void exists anywhere beneath Stairwell 1
	build_slab(s1_root, "Stair1_FoundationBase", Vector3(0.0, -0.25, -50.60), Vector3(6.80, 0.50, 36.40), &"purdue_brick", true)
	build_slab(s1_root, "Stair1_BottomLanding", Vector3(0.0, -0.25, -33.90), Vector3(6.00, 0.50, 3.00), &"terrazzo", true)
	build_slab(s1_root, "Stair1_MidSubCore", Vector3(0.0, 3.75, -50.40), Vector3(6.80, 7.50, 3.00), &"purdue_brick", true)
	build_slab(s1_root, "Stair1_MidLanding", Vector3(0.0, 7.75, -50.40), Vector3(6.00, 0.50, 3.00), &"terrazzo", true)
	build_slab(s1_root, "Stair1_TopSubCore", Vector3(0.0, 7.75, -67.10), Vector3(6.80, 15.50, 3.40), &"purdue_brick", true)
	build_slab(s1_root, "Stair1_TopLanding", Vector3(0.0, 15.75, -67.10), Vector3(6.00, 0.50, 3.40), &"terrazzo", true)
	build_slab(s1_root, "Stair1_Flight1SubMasonry", Vector3(0.0, 2.00, -42.15), Vector3(6.80, 4.00, 13.50), &"purdue_brick", true)
	build_slab(s1_root, "Stair1_Flight2SubMasonry", Vector3(0.0, 8.00, -58.65), Vector3(6.80, 16.00, 13.50), &"purdue_brick", true)

	# 0.00mm sealed West & East brick walls + copper stairwell roof (Y = 21.40m..21.80m)
	build_slab(s1_root, "Stair1_WestWall", Vector3(-3.20, 10.65, -50.40), Vector3(0.40, 22.30, 36.00), &"purdue_brick", true)
	build_slab(s1_root, "Stair1_EastWall", Vector3(3.20, 10.65, -50.40), Vector3(0.40, 22.30, 36.00), &"purdue_brick", true)
	build_slab(s1_root, "Stair1_RoofSlab", Vector3(0.0, 21.60, -50.60), Vector3(6.80, 0.40, 36.40), &"copper_faraday", true)

	# Twin 24-step Indiana limestone flights (6.00m wide, smooth Jolt ramp colliders)
	build_staircase(
		"Stair1A_GreatHallToMid",
		Vector3(0.0, 0.0, -35.40),
		Vector3(0.0, 8.0, -48.90),
		6.00,
		24,
		&"limestone",
		true
	)
	build_staircase(
		"Stair1B_MidToRoof",
		Vector3(0.0, 8.0, -51.90),
		Vector3(0.0, 16.0, -65.40),
		6.00,
		24,
		&"limestone",
		true
	)

	# Interior Gothic limestone wall ribs & warm stairwell sconces
	for rib_idx: int in range(4):
		var rz: float = -38.00 - float(rib_idx) * 8.20
		var ry: float = 4.50 + float(rib_idx) * 3.80
		build_slab(s1_root, "Stair1_RibWest_%d" % rib_idx, Vector3(-2.92, ry, rz), Vector3(0.16, 6.40, 0.36), &"limestone", false)
		build_slab(s1_root, "Stair1_RibEast_%d" % rib_idx, Vector3(2.92, ry, rz), Vector3(0.16, 6.40, 0.36), &"limestone", false)
		spawn_chamber_light(s1_root, Vector3(0.0, ry + 2.40, rz), Color(1.0, 0.87, 0.65), 1.35, 14.0)


# ==============================================================================
# Chamber 2 — Rain-Slicked Copper Roof Parapet & Hard-Light Bridges
# (Z in [-103.80, -68.80], Upper Terrace Y = 16.00m, Safe Lower Court Y = 12.50m)
# ==============================================================================

func _build_chamber_2_copper_roof_parapet() -> void:
	var c2_root: Node3D = Node3D.new()
	c2_root.name = "Chamber2_PmuCopperRoofParapet"
	get_geometry_root().add_child(c2_root)

	# 1. Solid PMU Exterior Masonry Trunk below Y = 12.00m + Safe Lower Copper Roof Court (Y = 12.50m)
	build_slab(c2_root, "RoofMasonrySubTrunk", Vector3(0.0, 6.00, -86.30), Vector3(30.80, 12.00, 35.80), &"purdue_brick", true)
	build_slab(c2_root, "LowerCopperCourtFloor", Vector3(0.0, 12.25, -86.30), Vector3(30.80, 0.50, 35.00), &"copper_faraday", true)

	# 2. South Stairwell Portal (Z in [-68.80, -68.40], Y in [16.00, 21.40]) + Flanking South Parapet Wings
	build_partition_wall_with_opening(
		c2_root,
		"RoofSouthStairPortal",
		Vector3(0.0, 16.00, -68.60),
		6.80,
		5.40,
		0.40,
		0.0,
		3.60,
		3.60,
		0.0,
		0.0,
		&"purdue_brick",
		&"limestone"
	)
	build_slab(c2_root, "RoofSouthWingWest_Parapet", Vector3(-9.40, 14.95, -68.60), Vector3(12.00, 4.90, 0.40), &"limestone", true)
	build_slab(c2_root, "RoofSouthWingEast_Parapet", Vector3(9.40, 14.95, -68.60), Vector3(12.00, 4.90, 0.40), &"limestone", true)
	build_slab(c2_root, "RoofSouthWingWest_FaradayCage", Vector3(-9.40, 18.50, -68.60), Vector3(12.00, 2.20, 0.24), &"copper_faraday", true)
	build_slab(c2_root, "RoofSouthWingEast_FaradayCage", Vector3(9.40, 18.50, -68.60), Vector3(12.00, 2.20, 0.24), &"copper_faraday", true)

	# 3. West & East Perimeter Limestone Parapets (1.40m above Y=16.0m) + 2.20m Copper Arrestor Balustrades
	build_slab(c2_root, "RoofWestParapet", Vector3(-15.20, 14.95, -86.30), Vector3(0.40, 4.90, 35.00), &"limestone", true)
	build_slab(c2_root, "RoofEastParapet", Vector3(15.20, 14.95, -86.30), Vector3(0.40, 4.90, 35.00), &"limestone", true)
	build_slab(c2_root, "RoofWestFaradayBalustrade", Vector3(-15.20, 18.50, -86.30), Vector3(0.24, 2.20, 35.00), &"copper_faraday", true)
	build_slab(c2_root, "RoofEastFaradayBalustrade", Vector3(15.20, 18.50, -86.30), Vector3(0.24, 2.20, 35.00), &"copper_faraday", true)

	for post_idx: int in range(6):
		var pz: float = -71.00 - float(post_idx) * 6.10
		build_slab(c2_root, "WestLightningFinial_%d" % post_idx, Vector3(-15.20, 20.15, pz), Vector3(0.32, 1.10, 0.32), &"old_gold", false)
		build_slab(c2_root, "EastLightningFinial_%d" % post_idx, Vector3(15.20, 20.15, pz), Vector3(0.32, 1.10, 0.32), &"old_gold", false)

	# 4. Solid Upper Terrace Plinths (Y in [12.50, 16.00] — zero hollow cavities underneath)
	# South Terrace: Z in [-75.80, -68.80]
	build_slab(c2_root, "RoofSouthTerracePlinth", Vector3(0.0, 14.25, -72.30), Vector3(30.00, 3.50, 7.00), &"wet_tile", true)
	build_slab(c2_root, "RoofSouthTerraceCoping", Vector3(0.0, 15.92, -75.72), Vector3(30.00, 0.16, 0.18), &"limestone", false)

	# Central Copper Island: X in [-9.00, +9.00], Z in [-89.30, -84.30]
	# Leaves 6.00m wide outer aisles (|X| in [9.00, 15.00]) on the Y = 12.50m recovery court!
	build_slab(c2_root, "RoofCentralIslandPlinth", Vector3(0.0, 14.25, -86.80), Vector3(18.00, 3.50, 5.00), &"wet_tile", true)
	build_slab(c2_root, "RoofCentralIslandTrimS", Vector3(0.0, 15.92, -84.38), Vector3(18.00, 0.16, 0.18), &"copper_faraday", false)
	build_slab(c2_root, "RoofCentralIslandTrimN", Vector3(0.0, 15.92, -89.22), Vector3(18.00, 0.16, 0.18), &"copper_faraday", false)

	# North Terrace: Z in [-103.80, -97.80]
	build_slab(c2_root, "RoofNorthTerracePlinth", Vector3(0.0, 14.25, -100.80), Vector3(30.00, 3.50, 6.00), &"wet_tile", true)
	build_slab(c2_root, "RoofNorthTerraceCoping", Vector3(0.0, 15.92, -97.88), Vector3(30.00, 0.16, 0.18), &"limestone", false)

	# Low safety curbs along terrace edges (strictly clear of X in [-1.85, +1.85] bridges,
	# |X| in [11.60, 14.80] recovery stairs, and X = 6.80 optical laser beam!)
	build_slab(c2_root, "SouthTerraceCurbW", Vector3(-6.75, 16.14, -75.68), Vector3(9.50, 0.28, 0.22), &"limestone", true)
	build_slab(c2_root, "SouthTerraceCurbE", Vector3(6.75, 16.14, -75.68), Vector3(9.50, 0.28, 0.22), &"limestone", true)
	build_slab(c2_root, "CentralIslandCurbSW", Vector3(-5.40, 16.14, -84.42), Vector3(6.90, 0.28, 0.22), &"limestone", true)
	build_slab(c2_root, "CentralIslandCurbSE", Vector3(5.40, 16.14, -84.42), Vector3(6.90, 0.28, 0.22), &"limestone", true)
	build_slab(c2_root, "CentralIslandCurbNW", Vector3(-5.40, 16.10, -89.18), Vector3(6.90, 0.20, 0.22), &"limestone", true)
	build_slab(c2_root, "CentralIslandCurbNE", Vector3(3.80, 16.10, -89.18), Vector3(3.70, 0.20, 0.22), &"limestone", true)
	build_slab(c2_root, "NorthTerraceCurbW", Vector3(-8.40, 16.10, -97.92), Vector3(12.90, 0.20, 0.22), &"limestone", true)
	build_slab(c2_root, "NorthTerraceCurbE_Inner", Vector3(3.80, 16.10, -97.92), Vector3(3.70, 0.20, 0.22), &"limestone", true)
	build_slab(c2_root, "NorthTerraceCurbE_Outer", Vector3(11.35, 16.10, -97.92), Vector3(7.10, 0.20, 0.22), &"limestone", true)

	# 5. Twin Anti-Soft-Lock Copper Recovery Stairs (Y = 12.50m -> 16.00m)
	build_staircase(
		"RoofRecoveryStair_West",
		Vector3(-13.20, 12.50, -83.80),
		Vector3(-13.20, 16.00, -75.80),
		2.80,
		12,
		&"copper_faraday",
		true
	)
	build_staircase(
		"RoofRecoveryStair_East",
		Vector3(13.20, 12.50, -83.80),
		Vector3(13.20, 16.00, -75.80),
		2.80,
		12,
		&"copper_faraday",
		true
	)

	# 6. North Spire-Base Door Wall (Z in [-104.20, -103.80]) + Full Parapet Wings & Upper Belfry Bulkhead
	_door_c2_exit = mount_flush_boiler_door(
		c2_root,
		Vector3(0.0, 16.00, -104.00),
		6.80,
		6.00,
		0.0,
		&"door_pmu_spire_ascent",
		"99.9 FM BROADCAST SPIRE BELFRY",
		true,
		&"purdue_brick"
	)
	build_slab(c2_root, "RoofNorthDoorSubPlinth", Vector3(0.0, 14.00, -104.00), Vector3(30.80, 4.00, 0.40), &"purdue_brick", true)
	build_slab(c2_root, "RoofNorthWingWest_Parapet", Vector3(-9.40, 16.70, -104.00), Vector3(12.00, 1.40, 0.40), &"limestone", true)
	build_slab(c2_root, "RoofNorthWingEast_Parapet", Vector3(9.40, 16.70, -104.00), Vector3(12.00, 1.40, 0.40), &"limestone", true)
	build_slab(c2_root, "RoofNorthWingWest_FaradayCage", Vector3(-9.40, 18.50, -104.00), Vector3(12.00, 2.20, 0.24), &"copper_faraday", true)
	build_slab(c2_root, "RoofNorthWingEast_FaradayCage", Vector3(9.40, 18.50, -104.00), Vector3(12.00, 2.20, 0.24), &"copper_faraday", true)
	# Seals Stairwell 2's South face above the 6.0m door wall up to Y = 38.80m
	build_slab(c2_root, "BelfrySouthTowerRiser", Vector3(0.0, 30.40, -104.00), Vector3(6.80, 16.80, 0.40), &"purdue_brick", true)
	build_slab(c2_root, "BelfrySouthCopperLouvers", Vector3(0.0, 30.40, -103.76), Vector3(3.80, 7.20, 0.10), &"copper_faraday", false)

	# 7. Invisible Full-Height Sky Containment Colliders (Y up to 27.00m) — 100% Zero Void Fall
	_add_invisible_static_wall(c2_root, "RoofContainmentWest", Vector3(-15.30, 22.80, -86.30), Vector3(0.40, 8.40, 36.20))
	_add_invisible_static_wall(c2_root, "RoofContainmentEast", Vector3(15.30, 22.80, -86.30), Vector3(0.40, 8.40, 36.20))
	_add_invisible_static_wall(c2_root, "RoofContainmentSouthW", Vector3(-9.40, 22.80, -68.60), Vector3(12.00, 8.40, 0.40))
	_add_invisible_static_wall(c2_root, "RoofContainmentSouthE", Vector3(9.40, 22.80, -68.60), Vector3(12.00, 8.40, 0.40))
	_add_invisible_static_wall(c2_root, "RoofContainmentSouthTop", Vector3(0.0, 24.20, -68.60), Vector3(6.80, 5.60, 0.40))
	_add_invisible_static_wall(c2_root, "RoofContainmentNorthW", Vector3(-9.40, 22.80, -104.00), Vector3(12.00, 8.40, 0.40))
	_add_invisible_static_wall(c2_root, "RoofContainmentNorthE", Vector3(9.40, 22.80, -104.00), Vector3(12.00, 8.40, 0.40))

	# 8. Checkpoint + Sable Radio Intro Trigger
	register_checkpoint(&"cp_pmu_parapet", Vector3(0.0, 16.05, -71.20), 0.0, Vector3(6.0, 3.5, 4.0))
	create_trigger_volume(
		"RoofParapetIntroTrigger",
		Vector3(0.0, 17.60, -71.20),
		Vector3(8.00, 3.40, 4.00),
		Callable(self, &"_on_roof_parapet_entered"),
		true
	)

	# 9. Toggleable Horizontal Hard-Light Bridges (Both strictly OFF until powered!)
	_bridge_c2_south = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.40, 0.20, 8.50),
		Vector3(0.0, 15.95, -80.05),
		0.0,
		false
	)
	if is_instance_valid(_bridge_c2_south) and ("starts_powered" in _bridge_c2_south):
		_bridge_c2_south.set(&"starts_powered", false)
	set_puzzle_target_powered(_bridge_c2_south, false)

	_bridge_c2_north = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.40, 0.20, 8.50),
		Vector3(0.0, 15.95, -93.55),
		0.0,
		false
	)
	if is_instance_valid(_bridge_c2_north) and ("starts_powered" in _bridge_c2_north):
		_bridge_c2_north.set(&"starts_powered", false)
	set_puzzle_target_powered(_bridge_c2_north, false)

	# Grounded copper/limestone pneumatic gantry framing the Capacitor Cube Dispenser at (-6.50, 18.50, -71.80)
	build_slab(c2_root, "DispenserGantryPierW", Vector3(-7.75, 17.45, -71.80), Vector3(0.32, 2.90, 0.36), &"limestone", true)
	build_slab(c2_root, "DispenserGantryPierE", Vector3(-5.25, 17.45, -71.80), Vector3(0.32, 2.90, 0.36), &"limestone", true)
	build_slab(c2_root, "DispenserGantryBeam", Vector3(-6.50, 19.02, -71.80), Vector3(2.90, 0.28, 0.56), &"copper_faraday", true)

	_disp_c2 = spawn_cube_dispenser(&"capacitor", Vector3(-6.50, 18.50, -71.80))
	_pad_c2_cap = spawn_pedestal_pad(&"charger_socket", true, Vector3(-4.20, 16.00, -73.80))

	# Bridge 1 Conduit: Capacitor Socket -> South Hard-Light Bridge
	var c2_b1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-4.20, 16.04, -73.80),
		Vector3(-4.20, 16.04, -75.40),
		Vector3(0.0, 16.04, -75.40),
		Vector3(0.0, 16.04, -75.80),
	])
	_conduit_c2_bridge1 = spawn_conduit_line(
		c2_b1_waypoints,
		[_pad_c2_cap],
		[_bridge_c2_south],
		&"AND"
	)

	# Central Island Optical Laser Relay -> North Terrace Receiver (100% clear line-of-sight along X = 6.80m!)
	_laser_c2_emitter = spawn_laser_node(&"emitter", Vector3(3.60, 16.00, -86.80), -90.0, false, 0.0)
	_laser_c2_prism = spawn_laser_node(&"prism", Vector3(6.80, 16.00, -86.80), -90.0, false, 0.0)
	_laser_c2_recv = spawn_laser_node(&"receiver", Vector3(6.80, 16.00, -99.80), 180.0, false, 0.0)

	# Bridge 2 + North Spire Belfry Door Conduit: Capacitor Socket AND North Laser Receiver
	var c2_b2_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(6.80, 16.04, -99.80),
		Vector3(6.80, 16.04, -98.20),
		Vector3(0.0, 16.04, -98.20),
		Vector3(0.0, 16.04, -103.75),
	])
	_conduit_c2_bridge2 = spawn_conduit_line(
		c2_b2_waypoints,
		[_pad_c2_cap, _laser_c2_recv],
		[_bridge_c2_north, _door_c2_exit],
		&"AND"
	)
	if is_instance_valid(_conduit_c2_bridge2) and _conduit_c2_bridge2.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_conduit_c2_bridge2,
			&"conduit_power_changed",
			Callable(self, &"_on_c2_parapet_conduit_power_changed")
		)

	spawn_signboard(
		"PMU ROOF PARAPET · HARD-LIGHT RELAY",
		_conduit_c2_bridge2,
		Vector3(2.85, 18.35, -103.74),
		0.0
	)

	# Warm exterior roof beacon lights (all shadowless)
	spawn_chamber_light(c2_root, Vector3(-8.50, 19.20, -72.50), Color(1.0, 0.82, 0.52), 1.45, 18.0)
	spawn_chamber_light(c2_root, Vector3(8.50, 19.20, -86.80), Color(1.0, 0.82, 0.52), 1.45, 18.0)
	spawn_chamber_light(c2_root, Vector3(0.0, 19.50, -101.00), Color(1.0, 0.84, 0.56), 1.55, 18.0)


# ==============================================================================
# Enclosed Copper Belfry Stairwell 2 (Z in [-140.20, -104.20], Y = 16.00m -> 32.50m)
# ==============================================================================

func _build_stairwell_2_belfry_ascent() -> void:
	var s2_root: Node3D = Node3D.new()
	s2_root.name = "Stairwell2_RoofToSpireBelfry"
	get_geometry_root().add_child(s2_root)

	# Solid PMU tower shaft masonry from Y = 0.00m up to landings (zero void beneath belfry!)
	build_slab(s2_root, "Stair2_TowerMasonryTrunk", Vector3(0.0, 8.00, -122.40), Vector3(6.80, 16.00, 36.40), &"purdue_brick", true)
	build_slab(s2_root, "Stair2_BottomLanding", Vector3(0.0, 15.75, -105.70), Vector3(6.00, 0.50, 3.00), &"terrazzo", true)
	build_slab(s2_root, "Stair2_MidSubCore", Vector3(0.0, 19.875, -122.20), Vector3(6.80, 7.75, 3.00), &"purdue_brick", true)
	build_slab(s2_root, "Stair2_MidLanding", Vector3(0.0, 24.00, -122.20), Vector3(6.00, 0.50, 3.00), &"terrazzo", true)
	build_slab(s2_root, "Stair2_TopSubCore", Vector3(0.0, 24.00, -138.90), Vector3(6.80, 16.00, 3.40), &"purdue_brick", true)
	build_slab(s2_root, "Stair2_TopLanding", Vector3(0.0, 32.25, -138.90), Vector3(6.00, 0.50, 3.40), &"terrazzo", true)
	build_slab(s2_root, "Stair2_Flight1SubMasonry", Vector3(0.0, 18.00, -113.95), Vector3(6.80, 4.00, 13.50), &"purdue_brick", true)
	build_slab(s2_root, "Stair2_Flight2SubMasonry", Vector3(0.0, 24.25, -130.45), Vector3(6.80, 16.50, 13.50), &"purdue_brick", true)

	# 0.00mm sealed West & East belfry walls + copper belfry roof (Y = 38.40m..38.80m)
	build_slab(s2_root, "Stair2_WestWall", Vector3(-3.20, 27.15, -122.20), Vector3(0.40, 23.30, 36.00), &"purdue_brick", true)
	build_slab(s2_root, "Stair2_EastWall", Vector3(3.20, 27.15, -122.20), Vector3(0.40, 23.30, 36.00), &"purdue_brick", true)
	build_slab(s2_root, "Stair2_RoofSlab", Vector3(0.0, 38.60, -122.40), Vector3(6.80, 0.40, 36.40), &"copper_faraday", true)

	# Twin 24-step Copper Faraday flights (Y = 16.00 -> 24.25 -> 32.50)
	build_staircase(
		"Stair2A_RoofToBelfryMid",
		Vector3(0.0, 16.00, -107.20),
		Vector3(0.0, 24.25, -120.70),
		6.00,
		24,
		&"copper_faraday",
		true
	)
	build_staircase(
		"Stair2B_BelfryMidToSpire",
		Vector3(0.0, 24.25, -123.70),
		Vector3(0.0, 32.50, -137.20),
		6.00,
		24,
		&"copper_faraday",
		true
	)

	for b_idx: int in range(4):
		var bz: float = -109.50 - float(b_idx) * 8.20
		var by: float = 20.50 + float(b_idx) * 4.00
		build_slab(s2_root, "BelfryCopperRibW_%d" % b_idx, Vector3(-2.92, by, bz), Vector3(0.16, 6.40, 0.36), &"copper_faraday", false)
		build_slab(s2_root, "BelfryCopperRibE_%d" % b_idx, Vector3(2.92, by, bz), Vector3(0.16, 6.40, 0.36), &"copper_faraday", false)
		spawn_chamber_light(s2_root, Vector3(0.0, by + 2.40, bz), Color(1.0, 0.84, 0.56), 1.35, 14.0)


# ==============================================================================
# Chamber 3 — 32.5m PMU Broadcast Spire Defense with Sable
# (X in [-16.00, +16.00], Z in [-172.60, -140.60], Deck Y = 32.50m, Mast Y = 48.50m)
# ==============================================================================

func _build_chamber_3_broadcast_spire() -> void:
	var c3_root: Node3D = Node3D.new()
	c3_root.name = "Chamber3_PmuBroadcastSpire"
	get_geometry_root().add_child(c3_root)

	# 1. Monumental Gothic Brick & Limestone Tower Base beneath Spire Deck (Y in [0.00, 32.00])
	build_slab(c3_root, "SpireTowerMasonryShaft", Vector3(0.0, 16.00, -158.70), Vector3(32.80, 32.00, 37.00), &"purdue_brick", true)
	build_slab(c3_root, "SpireTowerLimestoneCornice", Vector3(0.0, 31.70, -156.80), Vector3(33.40, 0.60, 33.40), &"limestone", false)

	# 32.50m Copper-Clad Spire Deck Slab (0.00mm flush with Stairwell 2 top landing & Exit Penthouse)
	build_slab(c3_root, "SpireCopperDeckSlab", Vector3(0.0, 32.25, -156.80), Vector3(32.80, 0.50, 32.40), &"copper_faraday", true)

	# 2. South Spire Belfry Portal (Z in [-140.60, -140.20], Y in [32.50, 38.40]) + South Parapet Wings
	build_partition_wall_with_opening(
		c3_root,
		"SpireSouthPortalWall",
		Vector3(0.0, 32.50, -140.40),
		6.80,
		5.90,
		0.40,
		0.0,
		3.60,
		3.60,
		0.0,
		0.0,
		&"purdue_brick",
		&"limestone"
	)
	build_slab(c3_root, "SpireSouthWingWest_Parapet", Vector3(-9.90, 33.20, -140.40), Vector3(13.00, 1.40, 0.40), &"limestone", true)
	build_slab(c3_root, "SpireSouthWingEast_Parapet", Vector3(9.90, 33.20, -140.40), Vector3(13.00, 1.40, 0.40), &"limestone", true)
	build_slab(c3_root, "SpireSouthWingWest_FaradayCage", Vector3(-9.90, 35.00, -140.40), Vector3(13.00, 2.20, 0.24), &"copper_faraday", true)
	build_slab(c3_root, "SpireSouthWingEast_FaradayCage", Vector3(9.90, 35.00, -140.40), Vector3(13.00, 2.20, 0.24), &"copper_faraday", true)

	# 3. West & East Crenellated Limestone Parapets (1.40m) + Copper Faraday Arrestor Cage (2.20m -> 3.60m total)
	build_slab(c3_root, "SpireWestParapet", Vector3(-16.20, 33.20, -156.60), Vector3(0.40, 1.40, 32.00), &"limestone", true)
	build_slab(c3_root, "SpireEastParapet", Vector3(16.20, 33.20, -156.60), Vector3(0.40, 1.40, 32.00), &"limestone", true)
	build_slab(c3_root, "SpireWestFaradayCage", Vector3(-16.20, 35.00, -156.60), Vector3(0.24, 2.20, 32.00), &"copper_faraday", true)
	build_slab(c3_root, "SpireEastFaradayCage", Vector3(16.20, 35.00, -156.60), Vector3(0.24, 2.20, 32.00), &"copper_faraday", true)

	var turret_corners: Array[Vector3] = [
		Vector3(-16.00, 35.20, -140.60),
		Vector3(16.00, 35.20, -140.60),
		Vector3(-16.00, 35.20, -172.60),
		Vector3(16.00, 35.20, -172.60),
	]
	for tc_idx: int in range(turret_corners.size()):
		var turret_corner: Vector3 = turret_corners[tc_idx]
		build_slab(c3_root, "GothicCornerPinnacle_%d" % tc_idx, turret_corner, Vector3(1.10, 5.40, 1.10), &"limestone", true)
		build_slab(c3_root, "GothicCornerSpireCap_%d" % tc_idx, turret_corner + Vector3(0.0, 3.30, 0.0), Vector3(0.68, 1.20, 0.68), &"copper_faraday", false)

	# 4. North Exit Spire Lift Penthouse (-> L11 Deep Steam Tunnels) + Flanking North Parapets
	mount_flush_airlock_elevator(
		c3_root,
		Vector3(0.0, 32.50, -172.80),
		8.40,
		5.50,
		0.0,
		&"L11",
		false,
		&"purdue_brick"
	)
	build_slab(c3_root, "SpirePenthouseFloor", Vector3(0.0, 32.25, -175.00), Vector3(9.20, 0.50, 4.80), &"terrazzo", true)
	build_slab(c3_root, "SpirePenthouseRoof", Vector3(0.0, 38.20, -174.90), Vector3(9.20, 0.40, 4.60), &"copper_faraday", true)
	build_slab(c3_root, "SpirePenthouseWestWall", Vector3(-4.40, 35.25, -175.00), Vector3(0.40, 5.50, 4.40), &"purdue_brick", true)
	build_slab(c3_root, "SpirePenthouseEastWall", Vector3(4.40, 35.25, -175.00), Vector3(0.40, 5.50, 4.40), &"purdue_brick", true)
	build_slab(c3_root, "SpirePenthouseBackWall", Vector3(0.0, 35.25, -177.00), Vector3(9.20, 5.50, 0.40), &"purdue_brick", true)
	build_slab(c3_root, "SpireNorthWingWest_Parapet", Vector3(-10.30, 33.20, -172.80), Vector3(12.20, 1.40, 0.40), &"limestone", true)
	build_slab(c3_root, "SpireNorthWingEast_Parapet", Vector3(10.30, 33.20, -172.80), Vector3(12.20, 1.40, 0.40), &"limestone", true)
	build_slab(c3_root, "SpireNorthWingWest_FaradayCage", Vector3(-10.30, 35.00, -172.80), Vector3(12.20, 2.20, 0.24), &"copper_faraday", true)
	build_slab(c3_root, "SpireNorthWingEast_FaradayCage", Vector3(10.30, 35.00, -172.80), Vector3(12.20, 2.20, 0.24), &"copper_faraday", true)

	# 5. Full 4-Side + Overhead Invisible WORLD_STATIC Arena Containment (Y up to 46.50m)
	# Guarantees neither the player nor Valkyrie drones nor Star-Stalkers can ever fall off the Spire!
	_add_invisible_static_wall(c3_root, "SpireSkyWallWest", Vector3(-16.30, 41.20, -156.60), Vector3(0.40, 10.60, 33.20))
	_add_invisible_static_wall(c3_root, "SpireSkyWallEast", Vector3(16.30, 41.20, -156.60), Vector3(0.40, 10.60, 33.20))
	_add_invisible_static_wall(c3_root, "SpireSkyWallSouth", Vector3(0.0, 42.40, -140.40), Vector3(33.00, 8.20, 0.40))
	_add_invisible_static_wall(c3_root, "SpireSkyWallSouthWingW", Vector3(-9.90, 39.20, -140.40), Vector3(13.00, 6.40, 0.40))
	_add_invisible_static_wall(c3_root, "SpireSkyWallSouthWingE", Vector3(9.90, 39.20, -140.40), Vector3(13.00, 6.40, 0.40))
	_add_invisible_static_wall(c3_root, "SpireSkyWallNorth", Vector3(0.0, 42.40, -172.80), Vector3(33.00, 8.20, 0.40))
	_add_invisible_static_wall(c3_root, "SpireSkyWallNorthWingW", Vector3(-10.30, 39.20, -172.80), Vector3(12.20, 6.40, 0.40))
	_add_invisible_static_wall(c3_root, "SpireSkyWallNorthWingE", Vector3(10.30, 39.20, -172.80), Vector3(12.20, 6.40, 0.40))
	_add_invisible_static_wall(c3_root, "SpireDroneSkyCeiling", Vector3(0.0, 46.50, -156.60), Vector3(33.20, 0.50, 33.20))

	# 6. Tactical Spire Cover Bastions + Central 99.9 FM Copper Broadcast Mast (Y = 32.50m -> 48.50m)
	var cover_positions: Array[Vector3] = [
		Vector3(-9.20, 33.20, -148.20),
		Vector3(9.20, 33.20, -148.20),
		Vector3(-9.20, 33.20, -163.80),
		Vector3(9.20, 33.20, -163.80),
	]
	for cov_idx: int in range(cover_positions.size()):
		var cover_pos: Vector3 = cover_positions[cov_idx]
		build_slab(c3_root, "SpireTacticalBastion_%d" % cov_idx, cover_pos, Vector3(2.60, 1.40, 1.10), &"limestone", true)
		build_slab(c3_root, "SpireBastionCopperCap_%d" % cov_idx, cover_pos + Vector3(0.0, 0.74, 0.0), Vector3(2.72, 0.08, 1.22), &"copper_faraday", false)

	_build_central_999fm_copper_mast(c3_root)

	# 7. Checkpoint, 3D Sable Ally, Pirate Radio Audio Log & 99.9 FM Relay Terminal
	register_checkpoint(&"cp_pmu_spire", Vector3(0.0, 32.55, -143.00), 0.0, Vector3(8.0, 3.5, 4.5))
	create_trigger_volume(
		"SpireArenaEngageTrigger",
		Vector3(0.0, 34.20, -143.20),
		Vector3(12.00, 3.80, 4.20),
		Callable(self, &"_on_spire_arena_entered"),
		true
	)

	_sable_ally = spawn_story_ally(&"sable_dj", Vector3(-2.10, 32.68, -155.40), 25.0)

	_sable_audio_log = spawn_audio_log(LOG_ALIAS_SABLE_PIRATE, Vector3(-3.40, 32.68, -154.80), 30.0)
	if is_instance_valid(_sable_audio_log) and _sable_audio_log is Node3D:
		_sable_audio_log.set_meta(&"stage_log_alias", LOG_ALIAS_SABLE_PIRATE)
		if _sable_audio_log.has_method(&"configure"):
			_sable_audio_log.call(
				&"configure",
				CANONICAL_LOG_ID_SABLE,
				"COMM-31800: Pirate Radio · Sable_99_9_FM_Manifesto.ogg",
				"AURELIUS locked down every fiber trunk on campus, but copper remembers. Tune to 99.9 FM — when this carrier wave hits the PMU mast, every drone cuff from Chauncey to Ross-Ade drops blind."
			)
		_sable_audio_log.name = "AudioLog_%s" % String(LOG_ALIAS_SABLE_PIRATE)

	_spire_relay_terminal = spawn_hackable_terminal(
		&"relay",
		TERMINAL_ID_SPIRE_RELAY,
		Vector3(0.0, 32.68, -154.40),
		0.0,
		"Transmit 99.9 FM Campus Override Carrier"
	)
	if is_instance_valid(_spire_relay_terminal) and _spire_relay_terminal is Node3D:
		if _spire_relay_terminal.has_signal(&"terminal_hacked"):
			_track_and_connect_signal(
				_spire_relay_terminal,
				&"terminal_hacked",
				Callable(self, &"_on_spire_relay_terminal_hacked")
			)

	# 8. 7-Unit Aerial Spire Siege Wave (4x Valkyrie Gunships, 1x Hot-Box Mortar, 2x Star-Stalkers)
	var spire_wave_specs: Array[Dictionary] = [
		{"type": &"enemy_valkyrie", "pos": Vector3(-9.50, 38.80, -150.00), "yaw_deg": 180.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(9.50, 38.80, -150.00), "yaw_deg": 180.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(-8.50, 39.40, -163.50), "yaw_deg": 180.0},
		{"type": &"enemy_valkyrie", "pos": Vector3(8.50, 39.40, -163.50), "yaw_deg": 180.0},
		{"type": &"enemy_mortar", "pos": Vector3(0.0, 32.55, -167.50), "yaw_deg": 180.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(-7.50, 32.55, -161.50), "yaw_deg": 180.0},
		{"type": &"enemy_star_stalker", "pos": Vector3(7.50, 32.55, -161.50), "yaw_deg": 180.0},
	]
	_spire_enemies = spawn_enemy_wave(
		WAVE_ID_SPIRE_SIEGE,
		spire_wave_specs,
		Callable(self, &"_on_spire_aerial_wave_cleared")
	)
	for enemy_node: Node3D in _spire_enemies:
		if not (is_instance_valid(enemy_node) and enemy_node is Node3D):
			continue
		if "detection_range" in enemy_node:
			enemy_node.set(&"detection_range", 26.0)
		if "leash_radius" in enemy_node:
			enemy_node.set(&"leash_radius", 15.0)

	# 9. Dual-Latch Spire Finale Conduit (Wave Cleared AND 99.9 FM Relay Hacked -> Unlocks Exit Airlock)
	_latch_spire_wave = _StageBoolLatch.new()
	_latch_spire_wave.name = "L10_Latch_SpireWave"
	_latch_spire_wave.node_id = &"L10_LATCH_SPIRE_WAVE"
	_latch_spire_wave.position = Vector3(0.0, 32.68, -156.80)
	get_puzzles_root().add_child(_latch_spire_wave)

	_latch_spire_relay = _StageBoolLatch.new()
	_latch_spire_relay.name = "L10_Latch_SpireRelay"
	_latch_spire_relay.node_id = &"L10_LATCH_SPIRE_RELAY"
	_latch_spire_relay.position = Vector3(0.0, 32.68, -154.40)
	get_puzzles_root().add_child(_latch_spire_relay)

	var c3_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, 32.70, -154.40),
		Vector3(1.80, 32.70, -154.40),
		Vector3(1.80, 32.54, -160.20),
		Vector3(0.0, 32.54, -160.20),
		Vector3(0.0, 32.54, -172.55),
	])
	var c3_targets: Array = []
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		c3_targets.append(exit_airlock)
	_conduit_c3_spire = spawn_conduit_line(
		c3_waypoints,
		[_latch_spire_wave, _latch_spire_relay],
		c3_targets,
		&"AND"
	)

	spawn_signboard(
		"99.9 FM CARRIER OVERRIDE · DEEP STEAM LIFT",
		_conduit_c3_spire,
		Vector3(2.85, 34.85, -172.54),
		0.0
	)


func _build_central_999fm_copper_mast(c3_root: Node3D) -> void:
	# Walkable 0.18m stepped copper/gold dais supporting Sable, her Pirate Log, and the Relay Console
	build_slab(c3_root, "MastSteppedDais", Vector3(0.0, 32.59, -156.50), Vector3(8.60, 0.18, 6.80), &"copper_faraday", true)
	build_slab(c3_root, "MastDaisGoldRim", Vector3(0.0, 32.66, -156.50), Vector3(8.76, 0.05, 6.96), &"old_gold", false)

	# 16.0m Copper Broadcast Spire Mast (Y = 32.68m -> 48.68m) centered at (0.0, *, -156.90)
	build_slab(c3_root, "MastLowerPedestal", Vector3(0.0, 34.18, -156.90), Vector3(1.80, 3.00, 1.80), &"limestone", true)
	build_slab(c3_root, "MastCopperCore", Vector3(0.0, 41.68, -156.90), Vector3(0.92, 12.00, 0.92), &"copper_faraday", true)
	build_slab(c3_root, "MastUpperNeedle", Vector3(0.0, 48.05, -156.90), Vector3(0.28, 1.50, 0.28), &"old_gold", false)

	for ring_idx: int in range(4):
		var ry: float = 37.50 + float(ring_idx) * 2.65
		var span: float = 3.20 - float(ring_idx) * 0.45
		build_slab(c3_root, "MastDipoleCrossX_%d" % ring_idx, Vector3(0.0, ry, -156.90), Vector3(span, 0.14, 0.14), &"old_gold", false)
		build_slab(c3_root, "MastDipoleCrossZ_%d" % ring_idx, Vector3(0.0, ry, -156.90), Vector3(0.14, 0.14, span), &"old_gold", false)

	_add_emissive_stained_pane(
		c3_root,
		"MastCarrierBeaconCore",
		Vector3(0.0, 48.55, -156.90),
		Vector3(0.44, 0.56, 0.44),
		Color(1.0, 0.22, 0.26, 1.0),
		4.20
	)
	spawn_chamber_light(c3_root, Vector3(0.0, 36.20, -155.20), Color(1.0, 0.80, 0.46), 1.85, 22.0)
	spawn_chamber_light(c3_root, Vector3(0.0, 48.55, -156.90), Color(1.0, 0.26, 0.28), 2.20, 26.0)


func _build_pmu_campus_skyline_vista() -> void:
	var vista_res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
	if not (is_instance_valid(vista_res) and vista_res is GDScript):
		return
	var vista_script: GDScript = vista_res as GDScript
	if vista_script.has_method(&"mount_outdoor_landmark"):
		var bt_var: Variant = vista_script.call(
			&"mount_outdoor_landmark",
			get_geometry_root(),
			&"bell_tower",
			Vector3(92.0, 0.0, -285.0)
		)
		if is_instance_valid(bt_var) and bt_var is Node3D:
			_enforce_shadowless_local_lights(bt_var as Node3D)

		var walc_var: Variant = vista_script.call(
			&"mount_outdoor_landmark",
			get_geometry_root(),
			&"walc",
			Vector3(-88.0, 0.0, -245.0)
		)
		if is_instance_valid(walc_var) and walc_var is Node3D:
			_enforce_shadowless_local_lights(walc_var as Node3D)


# ==============================================================================
# Stage Trigger, Puzzle & Spire Defense Callbacks
# ==============================================================================

func _on_great_hall_workbench_entered() -> void:
	_ensure_full_l10_arsenal(true)


func _on_great_hall_entry_triggered() -> void:
	_ensure_full_l10_arsenal(true)
	broadcast_witt_line(
		&"witt_m02_spire",
		"Welcome to the 1924 Purdue Memorial Union Great Hall! AURELIUS wired the North roof hatch behind a Quad-Arsenal Lock — top off all four weapons at the West workbench and split the chancel beam across both receivers.",
		7.0
	)
	broadcast_aurelius_pa(
		"NOTICE · Unauthorized 99.9 FM pirate modulation detected above the Memorial Union Spire. Roof access has been sealed under Quad-Protocol containment.",
		6.2,
		2
	)


func _on_c1_quad_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _c1_lock_announced:
		return
	_c1_lock_announced = true
	broadcast_witt_line(
		&"witt_m01_complete",
		"Textbook Boilermaker engineering — all four weapon conduits and the Gothic splitter are locked in phase! Take the North stairwell up to the Copper Roof Terrace.",
		6.0
	)
	update_stage_objective(
		"Ascend the North Gothic Stairwell to the PMU Copper Roof Terrace",
		Vector3(0.0, 16.20, -68.60)
	)


func _on_roof_parapet_entered() -> void:
	broadcast_ally_radio(
		"SABLE · 99.9 FM",
		"Read you loud through the storm, Boilermaker! Slot a charged Capacitor Cube on the South Terrace to ignite the first hard-light span, then align the island optical prism to bridge the North gap up to my belfry!",
		6.8
	)
	update_stage_objective(
		"Power both Hard-Light Roof Bridges via the Capacitor Socket & Island Optical Relay",
		Vector3(6.80, 17.00, -86.80)
	)


func _on_c2_parapet_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _c2_bridge2_announced:
		return
	_c2_bridge2_announced = true
	broadcast_ally_radio(
		"SABLE · 99.9 FM",
		"Both hard-light spans are solid! Climb the Copper Belfry stairs — AURELIUS is vectoring Valkyrie gunships and a Hot-Box Mortar straight at the 99.9 FM mast!",
		6.0
	)
	update_stage_objective(
		"Ascend the Copper Belfry to defend Sable's 32.5m Broadcast Spire",
		Vector3(0.0, 32.60, -142.50)
	)


func _on_spire_arena_entered() -> void:
	if _spire_engaged:
		return
	_spire_engaged = true
	for enemy_node: Node3D in _spire_enemies:
		if is_instance_valid(enemy_node) and enemy_node is Node3D:
			if "detection_range" in enemy_node:
				enemy_node.set(&"detection_range", 58.0)

	broadcast_ally_radio(
		"SABLE · 99.9 FM",
		"Good evening, West Lafayette — you are live on Radio Free Chauncey 99.9 FM! Clear those Valkyrie gunships off my copper mast and splice the Relay Console so we drop every Panopticon cuff on campus!",
		7.2
	)
	update_stage_objective(
		"Defeat the Aerial Spire Siege & Splice the 99.9 FM Carrier Console",
		Vector3(0.0, 33.40, -154.40)
	)


func _on_spire_aerial_wave_cleared() -> void:
	if _spire_wave_cleared:
		return
	_spire_wave_cleared = true
	if is_instance_valid(_latch_spire_wave) and _latch_spire_wave is _StageBoolLatch:
		_latch_spire_wave.set_powered(true)

	if not _spire_relay_hacked:
		broadcast_ally_radio(
			"SABLE · 99.9 FM",
			"Skies are clear over Memorial Union! Hit the 99.9 FM Relay Console right beside me — let's punch this carrier wave across the entire Wabash valley!",
			6.2
		)
		update_stage_objective(
			"Transmit the 99.9 FM Campus Override at Sable's Spire Relay Console",
			Vector3(0.0, 33.40, -154.40)
		)

	_try_complete_spire_finale()


func _on_spire_relay_terminal_hacked(
	_terminal_id: StringName,
	_terminal_type: StringName,
	_hack_id: StringName
) -> void:
	if _spire_relay_hacked:
		return
	_spire_relay_hacked = true
	if is_instance_valid(_latch_spire_relay) and _latch_spire_relay is _StageBoolLatch:
		_latch_spire_relay.set_powered(true)

	if not _spire_wave_cleared:
		broadcast_ally_radio(
			"SABLE · 99.9 FM",
			"99.9 FM carrier bus is hot and primed! Scrap those remaining Panopticon gunships so the copper mast can lock full power!",
			6.0
		)
		update_stage_objective(
			"Eliminate the remaining Panopticon Spire Siege units",
			Vector3(0.0, 34.00, -160.00)
		)

	_try_complete_spire_finale()


func _try_complete_spire_finale() -> void:
	if _spire_finale_completed:
		return
	if not _spire_wave_cleared or not _spire_relay_hacked:
		return

	_spire_finale_completed = true

	if is_instance_valid(_latch_spire_wave) and _latch_spire_wave is _StageBoolLatch:
		_latch_spire_wave.set_powered(true)
	if is_instance_valid(_latch_spire_relay) and _latch_spire_relay is _StageBoolLatch:
		_latch_spire_relay.set_powered(true)
	if is_instance_valid(_conduit_c3_spire) and _conduit_c3_spire is Node3D:
		if _conduit_c3_spire.has_method(&"evaluate_logic"):
			_conduit_c3_spire.call(&"evaluate_logic")
		if _conduit_c3_spire.has_method(&"set_powered"):
			_conduit_c3_spire.call(&"set_powered", true)

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	trigger_stage_cutscene(CUTSCENE_ID_SPIRE_SIGNAL)

	broadcast_ally_radio(
		"SABLE · 99.9 FM",
		"99.9 FM CARRIER LOCKED AT FIFTY KILOWATTS! Every Panopticon repeater from Chauncey Hill to Ross-Ade just flatlined — take the North Spire Steam Lift straight down into the Deep Utility Tunnels!",
		7.2
	)
	broadcast_witt_line(
		&"witt_m02_spire",
		"Magnificent signal clarity! Sable's 99.9 FM harmonic has blinded the upper campus grid — board the Spire Lift down to the Deep Steam Tunnels before AURELIUS reroutes.",
		6.5
	)
	update_stage_objective(
		"Board the North Spire Steam Lift to descend into the Deep Steam Tunnels (L11)",
		Vector3(0.0, 33.80, -172.80)
	)


# ==============================================================================
# Deterministic Automated Test Solver Override
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()
	_ensure_full_l10_arsenal(true)

	# 1. Align Chamber 1 Stained-Glass Beam Splitter (+45.0 deg splits to NW and NE receivers)
	if is_instance_valid(_laser_c1_splitter) and _laser_c1_splitter is Node3D:
		if "_base_yaw_rad" in _laser_c1_splitter:
			_laser_c1_splitter.set(&"_base_yaw_rad", 0.0)
		_laser_c1_splitter.rotation.y = deg_to_rad(45.0)
		if _laser_c1_splitter.has_method(&"_sync_prism_yoke_transform"):
			_laser_c1_splitter.call(&"_sync_prism_yoke_transform")

	# 2. Align Chamber 2 Island Optical Prism (0.0 deg fires North to -99.80 receiver)
	if is_instance_valid(_laser_c2_prism) and _laser_c2_prism is Node3D:
		if "_base_yaw_rad" in _laser_c2_prism:
			_laser_c2_prism.set(&"_base_yaw_rad", 0.0)
		_laser_c2_prism.rotation.y = deg_to_rad(0.0)
		if _laser_c2_prism.has_method(&"_sync_prism_yoke_transform"):
			_laser_c2_prism.call(&"_sync_prism_yoke_transform")

	# 3. Splice Sable's 99.9 FM Spire Relay Terminal
	if is_instance_valid(_spire_relay_terminal) and _spire_relay_terminal is Node3D:
		if _spire_relay_terminal.has_method(&"interact"):
			_spire_relay_terminal.call(&"interact", self)
		elif _spire_relay_terminal.has_method(&"apply_quickhack"):
			_spire_relay_terminal.call(&"apply_quickhack", SchemasScript.HACK_SHORT_CIRCUIT, self)
	_spire_relay_hacked = true
	if is_instance_valid(_latch_spire_relay) and _latch_spire_relay is _StageBoolLatch:
		_latch_spire_relay.set_powered(true)

	# 4. Run base deterministic solver (cubes, pads, conduits, lasers, bridges, doors, wave clear)
	var base_ok: bool = super.solve_for_automated_test()

	# 5. Complete Spire Finale latches, cutscene cue, and Exit Airlock unlock
	_spire_wave_cleared = true
	if is_instance_valid(_latch_spire_wave) and _latch_spire_wave is _StageBoolLatch:
		_latch_spire_wave.set_powered(true)
	_try_complete_spire_finale()

	return base_ok and is_instance_valid(exit_airlock) and (exit_airlock is Node3D)


# ==============================================================================
# Internal Architectural & Material Helpers
# ==============================================================================

func _add_invisible_static_wall(
	parent: Node3D,
	wall_name: String,
	center: Vector3,
	size: Vector3
) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = wall_name
	body.position = center
	PhysicsLayersScript.configure_static(body)

	var col: CollisionShape3D = CollisionShape3D.new()
	col.name = "ContainmentShape"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(maxf(0.10, size.x), maxf(0.10, size.y), maxf(0.10, size.z))
	col.shape = box
	body.add_child(col)

	parent.add_child(body)
	return body


func _add_emissive_stained_pane(
	parent: Node3D,
	pane_name: String,
	local_pos: Vector3,
	size: Vector3,
	tint: Color,
	emission_energy: float
) -> MeshInstance3D:
	var mat_key: String = "%s_%.2f" % [tint.to_html(false), emission_energy]
	var mat: StandardMaterial3D = null
	if _stage_custom_materials.has(mat_key):
		var cached_var: Variant = _stage_custom_materials[mat_key]
		if is_instance_valid(cached_var) and cached_var is StandardMaterial3D:
			mat = cached_var as StandardMaterial3D

	if not (is_instance_valid(mat) and mat is StandardMaterial3D):
		mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = false
		mat.albedo_color = tint
		mat.roughness = 0.18
		mat.metallic = 0.08
		mat.emission_enabled = true
		mat.emission = tint
		mat.emission_energy_multiplier = maxf(0.1, emission_energy)
		_stage_custom_materials[mat_key] = mat

	var mesh_inst: MeshInstance3D = MeshInstance3D.new()
	mesh_inst.name = pane_name
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(maxf(0.04, size.x), maxf(0.04, size.y), maxf(0.04, size.z))
	bm.material = mat
	mesh_inst.mesh = bm
	mesh_inst.material_override = mat
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_inst.position = local_pos
	parent.add_child(mesh_inst)
	return mesh_inst


func _spawn_hint_plaque(
	parent: Node3D,
	plaque_name: String,
	pos: Vector3,
	yaw_deg: float,
	text_str: String
) -> Node3D:
	var clean_text: String = _sanitize_display_text(text_str)
	var holder: Node3D = Node3D.new()
	holder.name = plaque_name
	holder.position = pos
	holder.rotation.y = deg_to_rad(yaw_deg)
	parent.add_child(holder)

	build_slab(holder, "BrassPlate", Vector3.ZERO, Vector3(2.15, 0.34, 0.05), &"old_gold", false)

	var lbl: Label3D = Label3D.new()
	lbl.name = "PlaqueLabel"
	lbl.position = Vector3(0.0, 0.0, 0.032)
	lbl.pixel_size = 0.0028
	lbl.font_size = 24
	lbl.outline_size = 6
	lbl.modulate = Color(0.98, 0.95, 0.84, 1.0)
	lbl.outline_modulate = Color(0.08, 0.06, 0.04, 1.0)
	lbl.text = clean_text
	holder.add_child(lbl)

	return holder
