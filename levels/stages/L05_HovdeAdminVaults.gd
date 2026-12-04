class_name L05_HovdeAdminVaults
extends "res://levels/CampaignStageBase.gd"
## Level L05 — Executive Retention (Act II · Hovde Georgian Rotunda & Provost Vaults).
## Connected 3-zone Georgian administrative palace & security vault sequence:
##   - Zone 1 (Ch1): Hovde Georgian Marble Rotunda (y = 0.00..5.60m, z = +14.00..-16.00m)
##                   BoilerBreaker Quickhack unlock ([Q] Short-Circuit & [Q] Optic Blind),
##                   Brightspace Log LOG_BS_08 (log_02_hovde_directive), and Capacitor Cube
##                   smuggling puzzle across a quickhack-disruptible Emancipation Gate.
##   - Zone 2 (Ch2): Registrar Records Vault & XOR Dual-Pad Chasm (y = -2.80..6.60m, z = -16.40..-46.00m)
##                   Prof. Witt archival mezzanine observation booth, South-East Evidence Bay
##                   with dual systemic entry ([Q] Optic Blind Duo spoof OR [Q] Short-Circuit /
##                   Coil-Nailer EMP arc latch), and 13.60m Boolean XOR hardlight bridge & bulkhead.
##   - Stairwell:    Enclosed watertight Grand Provost Marble Stairwell (y = 0.00 -> 4.40m, z = -46.40..-60.40m).
##   - Zone 3 (Ch3): 2F Provost Colonnade & Boardroom Reveal (y = 4.40..12.00m, z = -60.80..-92.80m)
##                   Ruptured overhead fire-sprinkler main (rain_wetness = 0.72) enabling 10.0m
##                   conductive chain-arc lightning across Star-Stalkers & Valkyrie Drones,
##                   unlocking cs_05_hovde_boardroom and the Lawson Hall L06 transit airlock.

const STAGE_RAIN_WETNESS_COLONNADE: float = 0.72
const CAPACITOR_PICKUP_CHARGE_RADIUS_M: float = 2.25
const CAPACITOR_SMUGGLE_CHARGE_SEC: float = 14.0
const CH2_CHASM_SHIFT_Z: float = -7.60


## Applies PhaseFieldGate.set_powered() synchronously outside physics frames and defers
## during Jolt Area3D body_entered/exited physics callbacks to avoid set_monitorable locks.
class _DeferredPhaseGateProxy extends Node:
	var target_gate: Node3D = null

	func set_powered(active: bool) -> void:
		if is_instance_valid(target_gate) and target_gate is Node3D:
			if target_gate.has_method(&"set_powered"):
				if Engine.is_in_physics_frame():
					target_gate.call_deferred(&"set_powered", active)
				else:
					target_gate.call(&"set_powered", active)


# Zone 1 — Rotunda CyberDeck Smuggling Puzzle Nodes
var _emancipation_gate: Node3D = null
var _ch1_dispenser: Node3D = null
var _ch1_charger_pad: Node3D = null
var _ch1_dest_socket: Node3D = null
var _rotunda_door: Node3D = null
var _ch1_conduit: Node3D = null
var _hovde_audio_log: Node3D = null

# Zone 2 — Registrar Records Vault XOR Puzzle Nodes
var _bridge_gate: Node3D = null
var _xor_pad_a: Node3D = null
var _xor_pad_b: Node3D = null
var _xor_cube_b: Node3D = null
var _evidence_bay_door: Node3D = null
var _arc_latch: Node3D = null
var _evidence_bay_conduit: Node3D = null
var _vault_door: Node3D = null
var _xor_conduit: Node3D = null

# Zone 3 — Provost Colonnade Combat & Progression State
var _provost_wave_enemies: Array[Node3D] = []
var _bound_cube_ids: Dictionary = {}
var _quickhacks_granted: bool = false
var _cyberdeck_intro_played: bool = false
var _ch2_witt_cue_played: bool = false
var _colonnade_wetness_applied: bool = false
var _boardroom_cleared: bool = false


func _init() -> void:
	level_id = &"L05"
	level_index = 5
	stage_title = "Executive Retention"
	stage_subtitle = "ACT II · HOVDE GEORGIAN ROTUNDA & PROVOST VAULTS"
	is_outdoor_stage = false


func _exit_tree() -> void:
	if _colonnade_wetness_applied:
		_colonnade_wetness_applied = false
		_set_stage_rain_wetness(0.0)

	_emancipation_gate = null
	_ch1_dispenser = null
	_ch1_charger_pad = null
	_ch1_dest_socket = null
	_rotunda_door = null
	_ch1_conduit = null
	_hovde_audio_log = null
	_bridge_gate = null
	_xor_pad_a = null
	_xor_pad_b = null
	_xor_cube_b = null
	_evidence_bay_door = null
	_arc_latch = null
	_evidence_bay_conduit = null
	_vault_door = null
	_xor_conduit = null
	_provost_wave_enemies.clear()
	_bound_cube_ids.clear()
	super._exit_tree()


# ==============================================================================
# Stage Construction (0.00mm Watertight Architectural & Systemic Layout)
# ==============================================================================

func _build_stage() -> void:
	var ch1_root: Node3D = _build_zone1_georgian_rotunda()
	var ch2_root: Node3D = _build_zone2_registrar_records_vault()
	var stair_root: Node3D = _build_grand_provost_stairwell()
	var ch3_root: Node3D = _build_zone3_provost_colonnade()

	_enforce_shadowless_local_lights(ch1_root)
	_enforce_shadowless_local_lights(ch2_root)
	_enforce_shadowless_local_lights(stair_root)
	_enforce_shadowless_local_lights(ch3_root)

	call_deferred(&"_sync_ch1_dispenser_cube_binding")


# ------------------------------------------------------------------------------
# Zone 1 — Chamber 1: Hovde Georgian Marble Rotunda (z = +14.00m .. -16.00m)
# ------------------------------------------------------------------------------

func _build_zone1_georgian_rotunda() -> Node3D:
	var open_walls_ch1: Dictionary = {
		"south": true,
		"north": true,
		"west": {
			"width": 4.40,
			"height": 2.80,
			"offset": 0.0,
			"sill_y": 1.30,
			"wall_mat": &"limestone",
			"trim_mat": &"old_gold",
		},
		"east": {
			"width": 4.40,
			"height": 2.80,
			"offset": 0.0,
			"sill_y": 1.30,
			"wall_mat": &"limestone",
			"trim_mat": &"old_gold",
		},
	}

	var ch1_root: Node3D = build_sealed_chamber(
		"Ch1_HovdeGeorgianRotunda",
		Vector3(0.0, 0.0, -1.00),
		Vector3(18.00, 5.60, 30.00),
		&"georgian_marble",
		&"limestone",
		&"dark_ceiling",
		0.40,
		open_walls_ch1
	)

	# Storm-lashed Georgian windows on West (-X) and East (+X) rotunda walls
	_mount_rain_window_or_fallback(
		ch1_root,
		"Ch1WestGeorgianWindow",
		Vector3(-9.20, 2.70, -1.00),
		Vector2(4.40, 2.80),
		Vector3.LEFT,
		&"hovde_plaza"
	)
	_mount_rain_window_or_fallback(
		ch1_root,
		"Ch1EastGeorgianWindow",
		Vector3(9.20, 2.70, -1.00),
		Vector2(4.40, 2.80),
		Vector3.RIGHT,
		&"hovde_plaza"
	)

	# Flush Entry Airlock at z = +14.20 (z = +14.00 .. +14.40) + 0.00mm threshold & header seals
	mount_flush_airlock_elevator(
		ch1_root,
		Vector3(0.0, 0.0, 14.20),
		18.80,
		5.60,
		180.0,
		&"L05",
		true,
		&"limestone"
	)
	build_slab(
		ch1_root,
		"Ch1EntryThresholdFloor",
		Vector3(0.0, -0.25, 14.13),
		Vector3(18.80, 0.50, 0.26),
		&"georgian_marble",
		true
	)
	build_slab(
		ch1_root,
		"Ch1EntryCeilingHeaderSeal",
		Vector3(0.0, 5.80, 14.20),
		Vector3(18.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	register_checkpoint(&"spawn", Vector3(0.0, 0.05, 11.80), 0.0)

	# Classical Georgian Rotunda Columns (8 columns: Old Gold plinth, Limestone shaft, Old Gold capital)
	var col_x_positions: Array[float] = [-6.60, 6.60]
	var col_z_positions: Array[float] = [9.50, 3.50, -6.50, -12.50]
	var col_idx: int = 0
	for cx: float in col_x_positions:
		for cz: float in col_z_positions:
			_build_georgian_column(ch1_root, "RotundaColumn_%02d" % col_idx, cx, cz, 0.0, 5.60)
			col_idx += 1

	# Georgian wainscot, ceiling cornice, coffered ribs & stepped floor rotunda inlay
	_build_rotunda_classical_trim(ch1_root)

	# Warm Georgian chandelier lights at true coffer bay midpoints (disjoint from RotundaCofferBeam)
	var rotunda_light_z: Array[float] = [11.60, 6.50, -9.50, -14.30]
	for lz: float in rotunda_light_z:
		build_slab(
			ch1_root,
			"ChandelierMedallion_%d" % int(absf(lz * 10.0)),
			Vector3(0.0, 5.54, lz),
			Vector3(1.30, 0.12, 1.30),
			&"old_gold",
			false
		)
		spawn_chamber_light(
			ch1_root,
			Vector3(0.0, 5.05, lz),
			Color(0.99, 0.91, 0.76),
			1.55,
			16.5
		)

	# BoilerBreaker CyberDeck Upgrade Workbench & Hovde Executive Retention Audio Log
	var bench: Node3D = spawn_workbench(Vector3(4.60, 0.0, 8.40), -90.0)
	if is_instance_valid(bench) and bench is Node3D:
		build_slab(
			bench,
			"CyberDeckUpgradeCradle",
			Vector3(0.0, 0.95, 0.0),
			Vector3(0.72, 0.07, 0.28),
			&"old_gold",
			false
		)
		build_slab(
			bench,
			"CyberDeckFpgaModule",
			Vector3(0.0, 1.01, 0.0),
			Vector3(0.44, 0.05, 0.18),
			&"copper_faraday",
			false
		)
	spawn_chamber_light(
		ch1_root,
		Vector3(4.60, 2.35, 8.40),
		Color(1.0, 0.80, 0.34),
		1.25,
		7.5
	)

	_hovde_audio_log = spawn_audio_log(SchemasScript.LOG_BS_08, Vector3(4.60, 0.0, 6.10), -65.0)
	if is_instance_valid(_hovde_audio_log) and _hovde_audio_log is Node3D:
		_hovde_audio_log.set_meta(&"directive_id", &"log_02_hovde_directive")
		_hovde_audio_log.set_meta(&"log_alias", &"log_02_hovde_directive")

	# Wall-to-wall full-height CyberDeck unlock trigger so outer column lanes cannot bypass it
	create_trigger_volume(
		"Trigger_Ch1_CyberDeckUnlock",
		Vector3(0.0, 2.80, 9.00),
		Vector3(18.20, 5.60, 6.00),
		Callable(self, &"_on_ch1_cyberdeck_trigger"),
		true
	)

	# Partition Arcade Wall across Rotunda at z = -2.50 with 4.00m x 3.40m Emancipation Gate opening
	var arcade_wall: Node3D = build_partition_wall_with_opening(
		ch1_root,
		"RotundaEmancipationArcade",
		Vector3(0.0, 0.0, -2.50),
		18.00,
		5.60,
		0.40,
		0.0,
		4.00,
		3.40,
		0.0,
		0.0,
		&"limestone",
		&"old_gold"
	)
	# Exact 0.00mm butt-joint window-reveal mullion seals (X[-9.12..-9.00] and X[+9.00..+9.12], Y[1.30..4.10])
	build_slab(
		arcade_wall,
		"WestWindowMullionSeal",
		Vector3(-9.06, 2.70, 0.0),
		Vector3(0.12, 2.80, 0.40),
		&"old_gold",
		true
	)
	build_slab(
		arcade_wall,
		"EastWindowMullionSeal",
		Vector3(9.06, 2.70, 0.0),
		Vector3(0.12, 2.80, 0.40),
		&"old_gold",
		true
	)

	# Emancipation Gate (3.36m curtain + 2 * 0.32m pylons = 4.00m exact flush fit, quickhack-disruptible)
	_emancipation_gate = spawn_phase_gate(
		&"emancipation",
		Vector3(3.36, 3.40, 0.20),
		Vector3(0.0, 0.0, -2.50),
		0.0,
		true
	)

	# South Capacitor Dispenser + Inductive Charger Pad + Pickup-Charge Retention Hook
	_ch1_dispenser = spawn_cube_dispenser(&"capacitor", Vector3(-3.20, 5.60, 3.80))
	_ch1_charger_pad = spawn_pedestal_pad(&"charger_socket", false, Vector3(-3.20, 0.0, 3.80))

	if is_instance_valid(_ch1_dispenser) and _ch1_dispenser is Node3D:
		_track_and_connect_signal(
			_ch1_dispenser,
			&"cube_dispensed",
			Callable(self, &"_on_ch1_cube_dispensed")
		)
		_sync_ch1_dispenser_cube_binding()

	# North Destination Capacitor Socket & Latching Conduit -> Registrar Records Vault Bulkhead
	_ch1_dest_socket = spawn_pedestal_pad(&"capacitor_socket", true, Vector3(0.0, 0.0, -10.20))

	_rotunda_door = mount_flush_boiler_door(
		get_geometry_root(),
		Vector3(0.0, 0.0, -16.20),
		18.80,
		5.60,
		0.0,
		&"l05_door_rotunda_to_vault",
		"REGISTRAR RECORDS VAULT · CAPACITOR LOCK",
		true,
		&"limestone"
	)
	if is_instance_valid(_rotunda_door) and _rotunda_door is Node3D:
		if "allow_quickhack_unlock" in _rotunda_door:
			_rotunda_door.set(&"allow_quickhack_unlock", false)

	# 0.00mm bulkhead floor (Y[-0.50..0.00]), foundation (Y[-3.30..-0.50]), and ceiling step header (Y[5.60..7.00])
	build_slab(
		get_geometry_root(),
		"Ch1ToCh2BulkheadThresholdFloor",
		Vector3(0.0, -0.25, -16.20),
		Vector3(18.80, 0.50, 0.40),
		&"georgian_marble",
		true
	)
	build_slab(
		get_geometry_root(),
		"Ch1ToCh2BulkheadFoundationSeal",
		Vector3(0.0, -1.90, -16.20),
		Vector3(18.80, 2.80, 0.40),
		&"concrete",
		true
	)
	build_slab(
		get_geometry_root(),
		"Ch1ToCh2CeilingStepHeader",
		Vector3(0.0, 6.30, -16.20),
		Vector3(18.80, 1.40, 0.40),
		&"limestone",
		true
	)

	var ch1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(0.0, 0.02, -10.20),
		Vector3(0.0, 0.02, -15.96),
		Vector3(0.0, 1.50, -15.96),
	])
	_ch1_conduit = spawn_conduit_line(
		ch1_waypoints,
		[_ch1_dest_socket],
		[_rotunda_door],
		&"LATCH_ONCE"
	)
	spawn_signboard(
		"HOVDE ROTUNDA · CAPACITOR SMUGGLING INTERLOCK",
		_ch1_conduit,
		Vector3(-3.10, 2.35, -15.96),
		0.0
	)

	return ch1_root


func _build_rotunda_classical_trim(ch1_root: Node3D) -> void:
	# Non-snag 2mm-stepped Purdue Old Gold & Crimson rotunda floor compass medallion (tops +2mm, +4mm, +6mm)
	build_slab(
		ch1_root,
		"RotundaFloorMedallionOuter",
		Vector3(0.0, -0.003, 6.60),
		Vector3(4.20, 0.01, 4.20),
		&"old_gold",
		false
	)
	build_slab(
		ch1_root,
		"RotundaFloorMedallionInner",
		Vector3(0.0, -0.001, 6.60),
		Vector3(3.40, 0.01, 3.40),
		&"crimson_trim",
		false
	)
	build_slab(
		ch1_root,
		"RotundaFloorMedallionCore",
		Vector3(0.0, 0.001, 6.60),
		Vector3(2.20, 0.01, 2.20),
		&"georgian_marble",
		false
	)

	# East & West Old Gold wainscot chair-rails (split cleanly around z = -3.20..+1.20 rain windows)
	var side_x_signs: Array[float] = [-1.0, 1.0]
	for x_sign: float in side_x_signs:
		var wainscot_x: float = x_sign * 8.98
		var cornice_x: float = x_sign * 8.96
		var side_tag: String = "West" if x_sign < 0.0 else "East"
		build_slab(
			ch1_root,
			"Rotunda%sWainscotSouth" % side_tag,
			Vector3(wainscot_x, 1.08, 7.60),
			Vector3(0.04, 0.10, 12.60),
			&"old_gold",
			false
		)
		build_slab(
			ch1_root,
			"Rotunda%sWainscotNorth" % side_tag,
			Vector3(wainscot_x, 1.08, -9.60),
			Vector3(0.04, 0.10, 12.60),
			&"old_gold",
			false
		)
		build_slab(
			ch1_root,
			"Rotunda%sCornice" % side_tag,
			Vector3(cornice_x, 5.50, -1.00),
			Vector3(0.08, 0.20, 29.80),
			&"old_gold",
			false
		)

	# Coffered ceiling crossbeams framed cleanly between Column Capitals (X[-6.10..+6.10]) & Cornices (X[+-7.10..+-8.92])
	var beam_z_list: Array[float] = [9.50, 3.50, -6.50, -12.50]
	for bz: float in beam_z_list:
		var beam_tag: int = int(absf(bz * 10.0))
		build_slab(
			ch1_root,
			"RotundaCofferBeamCenter_%d" % beam_tag,
			Vector3(0.0, 5.48, bz),
			Vector3(12.20, 0.24, 0.42),
			&"limestone",
			false
		)
		build_slab(
			ch1_root,
			"RotundaCofferBeamWest_%d" % beam_tag,
			Vector3(-8.01, 5.48, bz),
			Vector3(1.82, 0.24, 0.42),
			&"limestone",
			false
		)
		build_slab(
			ch1_root,
			"RotundaCofferBeamEast_%d" % beam_tag,
			Vector3(8.01, 5.48, bz),
			Vector3(1.82, 0.24, 0.42),
			&"limestone",
			false
		)


# ------------------------------------------------------------------------------
# Zone 2 — Chamber 2: Registrar Records Vault & 13.60m XOR Chasm (z = -16.40m .. -46.00m)
# ------------------------------------------------------------------------------

func _build_zone2_registrar_records_vault() -> Node3D:
	var s: float = CH2_CHASM_SHIFT_Z
	var chasm_len: float = 6.00 - s  # 13.60m
	var chasm_mid_z: float = -27.40 + 0.5 * s  # -31.20m
	var north_parapet_z: float = -30.52 + s  # -38.12m

	var ch2_root: Node3D = build_sealed_chamber(
		"Ch2_RegistrarRecordsVault",
		Vector3(0.0, -2.80, chasm_mid_z),
		Vector3(18.00, 9.40, 22.00 - s),
		&"concrete",
		&"limestone",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# South Terrace Deck (z = -16.40 .. -24.40, y = -2.80 .. 0.00)
	build_slab(
		ch2_root,
		"VaultSouthTerrace",
		Vector3(0.0, -1.40, -20.40),
		Vector3(18.00, 2.80, 8.00),
		&"georgian_marble",
		true
	)

	# North Vault Ledge (z = -38.00 .. -46.00, y = -2.80 .. 0.00)
	build_slab(
		ch2_root,
		"VaultNorthLedge",
		Vector3(0.0, -1.40, -34.40 + s),
		Vector3(18.00, 2.80, 8.00),
		&"georgian_marble",
		true
	)

	# Flush East-Wall Shaft Escape Stairs (X[6.40..9.00], Z[-32.40..-24.40], y = -2.80 -> 0.00, 16 steps)
	build_staircase(
		"VaultShaftEscapeStairs",
		Vector3(7.70, -2.80, -32.40),
		Vector3(7.70, 0.00, -24.40),
		2.60,
		16,
		&"limestone",
		false
	)

	# North Ledge Parapets + Full Safety-Glass Screens (leaving ONLY center 3.50m Bridge Portal X[-1.75..+1.75])
	build_slab(
		ch2_root,
		"NorthShaftParapetWest",
		Vector3(-5.375, 0.575, north_parapet_z),
		Vector3(7.25, 1.15, 0.24),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"NorthShaftParapetWestGlass",
		Vector3(-5.375, 2.375, north_parapet_z),
		Vector3(7.25, 2.45, 0.12),
		&"safety_glass",
		true
	)
	build_slab(
		ch2_root,
		"NorthShaftParapetWestCap",
		Vector3(-5.375, 3.64, north_parapet_z),
		Vector3(7.25, 0.08, 0.24),
		&"old_gold",
		true
	)

	build_slab(
		ch2_root,
		"NorthShaftParapetEast",
		Vector3(5.375, 0.575, north_parapet_z),
		Vector3(7.25, 1.15, 0.24),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"NorthShaftParapetEastGlass",
		Vector3(5.375, 2.375, north_parapet_z),
		Vector3(7.25, 2.45, 0.12),
		&"safety_glass",
		true
	)
	build_slab(
		ch2_root,
		"NorthShaftParapetEastCap",
		Vector3(5.375, 3.64, north_parapet_z),
		Vector3(7.25, 0.08, 0.24),
		&"old_gold",
		true
	)

	# South Shaft Parapets, Masonry Signboard Pilaster & Trimmed Safety-Glass Screens (0.00mm butt-joints)
	# West Base Parapet: X[-9.00 .. -1.37] abutting BridgeGatehouseCheekWest at x = -1.37
	build_slab(
		ch2_root,
		"SouthShaftParapetWest",
		Vector3(-5.185, 0.575, -24.28),
		Vector3(7.63, 1.15, 0.24),
		&"limestone",
		true
	)
	# Solid Masonry Signboard Pilaster: X[-3.675 .. -2.025], Y[1.15 .. 3.68], Z[-24.40 .. -24.16]
	build_slab(
		ch2_root,
		"SouthGatehouseSignPilaster",
		Vector3(-2.85, 2.415, -24.28),
		Vector3(1.65, 2.53, 0.24),
		&"limestone",
		true
	)
	# West Outer Glass & Cap: X[-9.00 .. -3.675] (width = 5.325, center.x = -6.3375)
	build_slab(
		ch2_root,
		"SouthShaftParapetWestGlassOuter",
		Vector3(-6.3375, 2.375, -24.28),
		Vector3(5.325, 2.45, 0.12),
		&"safety_glass",
		true
	)
	build_slab(
		ch2_root,
		"SouthShaftParapetWestCapOuter",
		Vector3(-6.3375, 3.64, -24.28),
		Vector3(5.325, 0.08, 0.24),
		&"old_gold",
		true
	)
	# West Inner Glass & Cap: X[-2.025 .. -1.37] (width = 0.655, center.x = -1.6975, abutting Gatehouse at -1.37)
	build_slab(
		ch2_root,
		"SouthShaftParapetWestGlassInner",
		Vector3(-1.6975, 2.375, -24.28),
		Vector3(0.655, 2.45, 0.12),
		&"safety_glass",
		true
	)
	build_slab(
		ch2_root,
		"SouthShaftParapetWestCapInner",
		Vector3(-1.6975, 3.64, -24.28),
		Vector3(0.655, 0.08, 0.24),
		&"old_gold",
		true
	)

	# Mid Parapet + Glass + Cap: X[+1.37 .. +6.40] (width = 5.03, center.x = +3.885, abutting Gatehouse & Stair mouth)
	build_slab(
		ch2_root,
		"SouthShaftParapetMid",
		Vector3(3.885, 0.575, -24.28),
		Vector3(5.03, 1.15, 0.24),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"SouthShaftParapetMidGlass",
		Vector3(3.885, 2.375, -24.28),
		Vector3(5.03, 2.45, 0.12),
		&"safety_glass",
		true
	)
	build_slab(
		ch2_root,
		"SouthShaftParapetMidCap",
		Vector3(3.885, 3.64, -24.28),
		Vector3(5.03, 0.08, 0.24),
		&"old_gold",
		true
	)

	# Escape-stair west curb + full-height safety glass (X[6.16..6.40], Z[-32.40..-24.40], Y[-2.80..3.68])
	build_slab(
		ch2_root,
		"EscapeStairWestCurb",
		Vector3(6.28, -0.825, -28.40),
		Vector3(0.24, 3.95, 8.00),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"EscapeStairWestGlass",
		Vector3(6.28, 2.375, -28.40),
		Vector3(0.12, 2.45, 8.00),
		&"safety_glass",
		true
	)
	build_slab(
		ch2_root,
		"EscapeStairWestCap",
		Vector3(6.28, 3.64, -28.40),
		Vector3(0.24, 0.08, 8.00),
		&"old_gold",
		true
	)

	# Checkpoint & one-shot Witt Records Vault tactical voice cue
	register_checkpoint(
		&"cp_records_vault",
		Vector3(0.0, 0.05, -18.20),
		0.0,
		Vector3(7.0, 3.2, 3.0)
	)
	create_trigger_volume(
		"Trigger_Ch2_WittRecordsCue",
		Vector3(0.0, 1.60, -18.40),
		Vector3(8.0, 3.2, 3.4),
		Callable(self, &"_on_ch2_records_vault_entered"),
		true
	)

	# Prof. Witt Archival Mezzanine Observation Booth centered over 13.60m chasm + grounded piers (y = -2.80..2.78)
	build_observation_booth(
		"WittArchivalMezzanine",
		Vector3(-7.10, 3.10, chasm_mid_z),
		Vector3(5.40, 3.00, 3.20),
		90.0,
		true,
		&"witt_hovde_records"
	)
	build_slab(
		ch2_root,
		"WittBoothSupportPierSouth",
		Vector3(-7.10, -0.01, chasm_mid_z + 2.30),
		Vector3(3.20, 5.58, 0.64),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"WittBoothSupportPierNorth",
		Vector3(-7.10, -0.01, chasm_mid_z - 2.30),
		Vector3(3.20, 5.58, 0.64),
		&"limestone",
		true
	)

	# Grounded Registrar Archival Shelving Stacks along West South/North terraces
	_build_registrar_archive_stacks(ch2_root)

	# Chamber 2 lighting (shadow_enabled = false)
	spawn_chamber_light(ch2_root, Vector3(-2.60, 5.40, -19.80), Color(0.97, 0.92, 0.80), 1.50, 16.0)
	spawn_chamber_light(ch2_root, Vector3(6.40, 3.15, -19.20), Color(0.95, 0.88, 0.72), 1.25, 9.5)
	spawn_chamber_light(ch2_root, Vector3(0.0, 5.60, chasm_mid_z), Color(0.94, 0.90, 0.84), 1.45, 19.5)
	spawn_chamber_light(ch2_root, Vector3(0.0, 5.40, -34.60 + s), Color(0.97, 0.92, 0.80), 1.50, 16.0)

	# 13.60m Horizontal Hardlight Bridge across z = -24.40 .. -38.00 (walkable top flush at y = 0.00m)
	_bridge_gate = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.40, 0.20, chasm_len),
		Vector3(0.0, -0.05, chasm_mid_z),
		0.0,
		false
	)

	# South Bridge Gatehouse enclosing _xor_pad_a with 2.78m (>= 2.30m) clear doorway headroom
	_xor_pad_a = spawn_pedestal_pad(&"pressure_plate", false, Vector3(0.0, 0.0, -23.10))
	_extend_gatehouse_pad_trigger(_xor_pad_a)

	build_slab(
		ch2_root,
		"BridgeGatehouseCheekWest",
		Vector3(-1.25, 1.50, -23.20),
		Vector3(0.24, 3.00, 2.40),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"BridgeGatehouseCheekEast",
		Vector3(1.25, 1.50, -23.20),
		Vector3(0.24, 3.00, 2.40),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"BridgeGatehouseSoffit",
		Vector3(0.0, 3.14, -23.20),
		Vector3(2.74, 0.28, 2.40),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"BridgeGatehouseNorthLintel",
		Vector3(0.0, 2.89, -24.28),
		Vector3(2.26, 0.22, 0.24),
		&"old_gold",
		true
	)
	build_slab(
		ch2_root,
		"BridgeGatehouseUpperSpandrel",
		Vector3(0.0, 3.48, -24.28),
		Vector3(2.74, 0.40, 0.24),
		&"limestone",
		true
	)

	# South-East Evidence Bay (x = +3.80 .. +9.00, z = -16.40 .. -22.00, height = 3.60m)
	_evidence_bay_door = mount_flush_boiler_door(
		ch2_root,
		Vector3(4.00, 0.0, -18.60),
		4.40,
		3.60,
		-90.0,
		&"l05_door_xor_evidence_bay",
		"REGISTRAR EVIDENCE BAY · ARC OR DUO SPOOF",
		true,
		&"limestone"
	)
	if is_instance_valid(_evidence_bay_door) and _evidence_bay_door is Node3D:
		if "allow_quickhack_unlock" in _evidence_bay_door:
			_evidence_bay_door.set(&"allow_quickhack_unlock", true)
		if "open_slide_distance" in _evidence_bay_door:
			_evidence_bay_door.set(&"open_slide_distance", 1.48)

	# West Corner Pier (x = 4.00, z = -20.80 .. -22.00) + flush -X arc_bridge ConduitNode
	build_slab(
		ch2_root,
		"EvidenceBayWestCornerPier",
		Vector3(4.00, 1.80, -21.40),
		Vector3(0.40, 3.60, 1.20),
		&"limestone",
		true
	)
	_arc_latch = spawn_conduit_node(&"arc_bridge", Vector3(3.54, 1.40, -21.40), -90.0, 0.0)
	_evidence_bay_conduit = spawn_conduit_line(
		PackedVector3Array([
			Vector3(3.78, 1.40, -21.40),
			Vector3(3.78, 1.40, -18.60),
		]),
		[_arc_latch],
		[_evidence_bay_door],
		&"OR"
	)

	# North Observation Wall (z = -22.00, x = +4.20 .. +9.00) with solid safety_glass window
	var evidence_obs_wall: Node3D = build_partition_wall_with_opening(
		ch2_root,
		"EvidenceBayNorthObsWall",
		Vector3(6.60, 0.0, -21.80),
		4.80,
		3.60,
		0.40,
		0.0,
		2.80,
		1.80,
		0.0,
		1.00,
		&"limestone",
		&"old_gold"
	)
	build_slab(
		evidence_obs_wall,
		"EvidenceBayObsSafetyGlass",
		Vector3(0.0, 1.90, 0.0),
		Vector3(2.80, 1.80, 0.12),
		&"safety_glass",
		true
	)

	# Evidence Bay Roof Slab (x = 3.80..9.00 -> 5.20m, z = -16.40..-22.00 -> 5.60m)
	build_slab(
		ch2_root,
		"EvidenceBayRoofSlab",
		Vector3(6.40, 3.72, -19.20),
		Vector3(5.20, 0.24, 5.60),
		&"limestone",
		true
	)

	# Evidence Bay Interior: _xor_pad_b + resting _xor_cube_b (starts 0 XOR 1 = 1)
	_xor_pad_b = spawn_pedestal_pad(&"pressure_plate", false, Vector3(6.60, 0.0, -19.20))
	_xor_cube_b = spawn_faraday_cube(&"standard", Vector3(6.60, 0.55, -19.20))

	# Flush Vault Bulkhead Door into Grand 2F Stairwell (z = -46.00 .. -46.40)
	var vault_door_z: float = -38.60 + s  # -46.20m
	_vault_door = mount_flush_boiler_door(
		get_geometry_root(),
		Vector3(0.0, 0.0, vault_door_z),
		18.80,
		6.60,
		0.0,
		&"l05_door_vault_to_stairs",
		"PROVOST STAIRWELL · EXCLUSIVE-OR LOCK",
		true,
		&"limestone"
	)
	if is_instance_valid(_vault_door) and _vault_door is Node3D:
		if "allow_quickhack_unlock" in _vault_door:
			_vault_door.set(&"allow_quickhack_unlock", false)

	# Boolean XOR Conduit & Dual Flush Signboards (North Bulkhead at z=-45.96 + South Pilaster at z=-24.12)
	var xor_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(6.60, 0.02, -19.20),
		Vector3(2.20, 0.02, -19.20),
		Vector3(2.20, 0.02, -23.10),
		Vector3(0.0, 0.02, -23.10),
		Vector3(0.0, 0.02, -24.36),
		Vector3(0.0, -2.78, -24.36),
		Vector3(0.0, -2.78, -30.44 + s),
		Vector3(0.0, 0.02, -30.44 + s),
		Vector3(0.0, 0.02, -38.36 + s),
		Vector3(0.0, 1.50, -38.36 + s),
	])
	var bridge_target: Node = _bridge_gate
	if is_instance_valid(_bridge_gate) and _bridge_gate is Node3D:
		var bridge_proxy: _DeferredPhaseGateProxy = _DeferredPhaseGateProxy.new()
		bridge_proxy.name = "DeferredBridgePowerProxy"
		bridge_proxy.target_gate = _bridge_gate
		_bridge_gate.add_child(bridge_proxy)
		bridge_target = bridge_proxy

	_xor_conduit = spawn_conduit_line(
		xor_waypoints,
		[_xor_pad_a, _xor_pad_b],
		[_vault_door, bridge_target],
		&"XOR"
	)
	spawn_signboard(
		"REGISTRAR VAULT · EXCLUSIVE-OR LOCK",
		_xor_conduit,
		Vector3(3.10, 2.50, -38.36 + s),
		0.0
	)
	spawn_signboard(
		"REGISTRAR VAULT · EXCLUSIVE-OR LOCK",
		_xor_conduit,
		Vector3(-2.85, 2.35, -24.12),
		0.0
	)

	return ch2_root


func _build_registrar_archive_stacks(ch2_root: Node3D) -> void:
	# Grounded oak & steel registrar record filing cabinets flanking West South & North terraces
	var stack_z_positions: Array[float] = [
		-18.40,
		-21.20,
		-33.20 + CH2_CHASM_SHIFT_Z,
		-36.00 + CH2_CHASM_SHIFT_Z,
	]
	var stack_idx: int = 0
	for sz: float in stack_z_positions:
		build_slab(
			ch2_root,
			"ArchiveFilingStack_%02d" % stack_idx,
			Vector3(-8.20, 1.15, sz),
			Vector3(1.10, 2.30, 1.85),
			&"acoustic_oak",
			true
		)
		build_slab(
			ch2_root,
			"ArchiveFilingTrim_%02d" % stack_idx,
			Vector3(-7.63, 1.15, sz),
			Vector3(0.04, 2.10, 1.72),
			&"old_gold",
			false
		)
		stack_idx += 1


# ------------------------------------------------------------------------------
# Enclosed Watertight Grand Marble Stairwell (z = -46.40m .. -60.40m, y = 0 -> 4.40m)
# ------------------------------------------------------------------------------

func _build_grand_provost_stairwell() -> Node3D:
	var stair_center_z: float = -45.80 + CH2_CHASM_SHIFT_Z  # -53.40m
	var bulkhead_z: float = -38.60 + CH2_CHASM_SHIFT_Z  # -46.20m

	var stair_root: Node3D = build_sealed_chamber(
		"Stairwell_1F_To_2F",
		Vector3(0.0, 0.0, stair_center_z),
		Vector3(6.00, 12.00, 14.00),
		&"georgian_marble",
		&"limestone",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# Seal z = -46.20 threshold floor (Y[-0.50..0.00]), foundation (Y[-3.30..-0.50]), Ch2 ceiling caps & step header
	build_slab(
		stair_root,
		"StairwellSouthThresholdFloor",
		Vector3(0.0, -0.25, bulkhead_z),
		Vector3(18.80, 0.50, 0.40),
		&"georgian_marble",
		true
	)
	build_slab(
		stair_root,
		"StairwellSouthFoundationSeal",
		Vector3(0.0, -1.90, bulkhead_z),
		Vector3(18.80, 2.80, 0.40),
		&"concrete",
		true
	)
	build_slab(
		stair_root,
		"Ch2ToStairwellUpperHeader",
		Vector3(0.0, 9.50, bulkhead_z),
		Vector3(6.80, 5.80, 0.40),
		&"limestone",
		true
	)
	build_slab(
		stair_root,
		"Ch2NorthCeilingSealWest",
		Vector3(-6.40, 6.80, bulkhead_z),
		Vector3(6.00, 0.40, 0.40),
		&"dark_ceiling",
		true
	)
	build_slab(
		stair_root,
		"Ch2NorthCeilingSealEast",
		Vector3(6.40, 6.80, bulkhead_z),
		Vector3(6.00, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# Wall-to-wall 6.00m Grand Provost Marble Staircase (0.00mm flush against side walls, zero drop-off)
	build_staircase(
		"GrandProvostStaircase",
		Vector3(0.0, 0.00, -41.40 + CH2_CHASM_SHIFT_Z),
		Vector3(0.0, 4.40, -50.20 + CH2_CHASM_SHIFT_Z),
		6.00,
		22,
		&"georgian_marble",
		true
	)

	# Solid Upper Stair Landing (z = -57.80 .. -60.40, y = 0.00 .. 4.40)
	build_slab(
		stair_root,
		"UpperStairLanding",
		Vector3(0.0, 2.20, -51.50 + CH2_CHASM_SHIFT_Z),
		Vector3(6.00, 4.40, 2.60),
		&"georgian_marble",
		true
	)

	# Warm stairwell sconces & overhead chandeliers (shadow_enabled = false)
	spawn_chamber_light(stair_root, Vector3(0.0, 5.20, -40.40 + CH2_CHASM_SHIFT_Z), Color(0.99, 0.90, 0.72), 1.40, 13.0)
	spawn_chamber_light(stair_root, Vector3(0.0, 7.60, -45.80 + CH2_CHASM_SHIFT_Z), Color(0.99, 0.90, 0.72), 1.45, 14.0)
	spawn_chamber_light(stair_root, Vector3(0.0, 9.20, -51.20 + CH2_CHASM_SHIFT_Z), Color(0.99, 0.90, 0.72), 1.40, 13.0)

	return stair_root


# ------------------------------------------------------------------------------
# Zone 3 — Chamber 3: 2F Provost Colonnade & Boardroom (y = 4.40..12.00m, z = -60.80..-92.80m)
# ------------------------------------------------------------------------------

func _build_zone3_provost_colonnade() -> Node3D:
	var s: float = CH2_CHASM_SHIFT_Z
	var open_walls_ch3: Dictionary = {
		"south": {
			"width": 6.00,
			"height": 7.60,
			"offset": 0.0,
			"sill_y": 0.0,
			"wall_mat": &"limestone",
			"trim_mat": &"old_gold",
		},
		"north": true,
		"west": {
			"width": 12.00,
			"height": 4.20,
			"offset": 0.0,
			"sill_y": 1.40,
			"wall_mat": &"limestone",
			"trim_mat": &"old_gold",
		},
		"east": {
			"width": 12.00,
			"height": 4.20,
			"offset": 0.0,
			"sill_y": 1.40,
			"wall_mat": &"limestone",
			"trim_mat": &"old_gold",
		},
	}

	var ch3_root: Node3D = build_sealed_chamber(
		"Ch3_ProvostColonnadeBoardroom",
		Vector3(0.0, 4.40, -69.20 + s),
		Vector3(20.00, 7.60, 32.00),
		&"georgian_marble",
		&"limestone",
		&"dark_ceiling",
		0.40,
		open_walls_ch3
	)

	# Seal z = -60.60 beneath Ch3's 3.90..4.40m floor slab all the way down to stairwell -0.50m base
	build_slab(
		ch3_root,
		"StairToCh3LowerRiserWall",
		Vector3(0.0, 1.70, -53.00 + s),
		Vector3(6.80, 4.40, 0.40),
		&"limestone",
		true
	)
	build_slab(
		ch3_root,
		"StairToCh3BrassThreshold",
		Vector3(0.0, 4.397, -53.00 + s),
		Vector3(6.00, 0.01, 0.36),
		&"old_gold",
		false
	)

	# Storm-lashed 2F Georgian rain vistas on West (-X) and East (+X) colonnade walls
	_mount_rain_window_or_fallback(
		ch3_root,
		"Ch3WestColonnadeWindow",
		Vector3(-10.20, 7.90, -69.20 + s),
		Vector2(12.00, 4.20),
		Vector3.LEFT,
		&"hovde_plaza"
	)
	_mount_rain_window_or_fallback(
		ch3_root,
		"Ch3EastColonnadeWindow",
		Vector3(10.20, 7.90, -69.20 + s),
		Vector2(12.00, 4.20),
		Vector3.RIGHT,
		&"hovde_plaza"
	)

	# 2F Checkpoint & Extended Conductive Sprinkler Trigger reaching 4.0m south onto upper stair crest
	register_checkpoint(
		&"cp_provost_colonnade",
		Vector3(0.0, 4.45, -54.60 + s),
		0.0,
		Vector3(6.0, 3.4, 2.8)
	)
	create_trigger_volume(
		"Trigger_Ch3_SprinklerConductivity",
		Vector3(0.0, 6.00, -53.00 + s),
		Vector3(18.0, 4.0, 7.60),
		Callable(self, &"_on_ch3_sprinkler_trigger"),
		true
	)

	# 8 Tall Classical Colonnade Columns (y = 4.40 .. 12.00m)
	var ch3_col_x: Array[float] = [-6.80, 6.80]
	var ch3_col_z: Array[float] = [
		-57.50 + s,
		-64.50 + s,
		-71.50 + s,
		-78.50 + s,
	]
	var c3_idx: int = 0
	for cx: float in ch3_col_x:
		for cz: float in ch3_col_z:
			_build_georgian_column(ch3_root, "ColonnadeColumn_%02d" % c3_idx, cx, cz, 4.40, 12.00)
			c3_idx += 1

	# Disjoint 2mm-proud non-snag wet_tile sprinkler spill inlays (with_collider = false)
	build_slab(
		ch3_root,
		"WetSpillSouth",
		Vector3(-1.20, 4.397, -63.50 + s),
		Vector3(8.60, 0.01, 6.20),
		&"wet_tile",
		false
	)
	build_slab(
		ch3_root,
		"WetSpillNorth",
		Vector3(1.40, 4.397, -71.20 + s),
		Vector3(8.80, 0.01, 6.40),
		&"wet_tile",
		false
	)

	# Overhead ruptured fire-sprinkler main & burst riser pipes along y = 11.76m + cyan/warm lights
	_build_colonnade_sprinkler_pipes_and_boardroom(ch3_root)

	# Curated Conductive Chain-Arc Combat Wave (&"l05_provost_guard")
	var wave_specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(-2.60, 4.45, -63.20 + s),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(2.20, 4.45, -66.80 + s),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": Vector3(-1.80, 4.45, -71.60 + s),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": Vector3(-1.20, 7.40, -64.40 + s),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": Vector3(2.40, 7.40, -70.80 + s),
			"yaw_deg": 180.0,
		},
	]
	_provost_wave_enemies = spawn_enemy_wave(
		&"l05_provost_guard",
		wave_specs,
		Callable(self, &"_on_provost_guard_cleared")
	)
	for enemy_node: Node3D in _provost_wave_enemies:
		if not (is_instance_valid(enemy_node) and enemy_node is Node3D):
			continue
		# Keep indoor Valkyrie drones cruising at y = ~7.4m (3.0m above 4.40m floor) within 10.0m chain-arc range
		if "hover_altitude_min" in enemy_node:
			enemy_node.set(&"hover_altitude_min", 2.4)
		if "hover_altitude_nominal" in enemy_node:
			enemy_node.set(&"hover_altitude_nominal", 3.0)
		if "hover_altitude_max" in enemy_node:
			enemy_node.set(&"hover_altitude_max", 3.8)

	# Flush Exit Airlock at z = -93.00 (z = -92.80 .. -93.20) -> Lawson Hall (L06)
	mount_flush_airlock_elevator(
		ch3_root,
		Vector3(0.0, 4.40, -85.40 + s),
		20.80,
		7.60,
		0.0,
		&"L06",
		false,
		&"limestone"
	)
	build_slab(
		ch3_root,
		"Ch3ExitThresholdFloor",
		Vector3(0.0, 4.15, -85.33 + s),
		Vector3(20.80, 0.50, 0.26),
		&"georgian_marble",
		true
	)
	build_slab(
		ch3_root,
		"Ch3ExitCeilingHeaderSeal",
		Vector3(0.0, 12.20, -85.40 + s),
		Vector3(20.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	return ch3_root


func _build_colonnade_sprinkler_pipes_and_boardroom(ch3_root: Node3D) -> void:
	var s: float = CH2_CHASM_SHIFT_Z
	# Overhead fire-suppression main trunk & ruptured copper riser nozzles along y = 11.76m
	build_slab(
		ch3_root,
		"SprinklerMainSpine",
		Vector3(0.0, 11.76, -68.20 + s),
		Vector3(0.24, 0.24, 24.00),
		&"brushed_steel",
		false
	)
	build_slab(
		ch3_root,
		"SprinklerBranchSouth",
		Vector3(-1.20, 11.76, -63.50 + s),
		Vector3(8.20, 0.18, 0.18),
		&"copper_faraday",
		false
	)
	build_slab(
		ch3_root,
		"SprinklerBurstRiserSouth",
		Vector3(-1.20, 11.38, -63.50 + s),
		Vector3(0.28, 0.52, 0.28),
		&"copper_faraday",
		false
	)
	build_slab(
		ch3_root,
		"SprinklerBranchNorth",
		Vector3(1.40, 11.76, -71.20 + s),
		Vector3(8.20, 0.18, 0.18),
		&"copper_faraday",
		false
	)
	build_slab(
		ch3_root,
		"SprinklerBurstRiserNorth",
		Vector3(1.40, 11.38, -71.20 + s),
		Vector3(0.28, 0.52, 0.28),
		&"copper_faraday",
		false
	)

	# Grounded Provost Executive Boardroom Table at z = -87.20 (y = 4.40 .. 5.22, wide flanking lanes)
	build_slab(
		ch3_root,
		"BoardroomTablePedestalSouth",
		Vector3(0.0, 4.77, -77.90 + s),
		Vector3(1.40, 0.74, 0.65),
		&"old_gold",
		true
	)
	build_slab(
		ch3_root,
		"BoardroomTablePedestalNorth",
		Vector3(0.0, 4.77, -81.30 + s),
		Vector3(1.40, 0.74, 0.65),
		&"old_gold",
		true
	)
	build_slab(
		ch3_root,
		"BoardroomTableTop",
		Vector3(0.0, 5.18, -79.60 + s),
		Vector3(2.70, 0.08, 5.20),
		&"acoustic_oak",
		true
	)
	build_slab(
		ch3_root,
		"BoardroomTableGoldInlay",
		Vector3(0.0, 5.217, -79.60 + s),
		Vector3(0.56, 0.01, 3.80),
		&"old_gold",
		false
	)
	build_slab(
		ch3_root,
		"BoardroomCharterDisplay",
		Vector3(0.0, 5.332, -79.60 + s),
		Vector3(0.92, 0.22, 0.44),
		&"copper_faraday",
		false
	)

	# Warm Georgian colonnade lights + cool cyan sprinkler reflection accents (all shadowless)
	spawn_chamber_light(ch3_root, Vector3(0.0, 10.90, -57.80 + s), Color(0.99, 0.90, 0.74), 1.55, 17.0)
	spawn_chamber_light(ch3_root, Vector3(-1.20, 6.20, -63.50 + s), Color(0.36, 0.86, 1.0), 1.35, 12.5)
	spawn_chamber_light(ch3_root, Vector3(1.40, 6.20, -71.20 + s), Color(0.36, 0.86, 1.0), 1.35, 12.5)
	spawn_chamber_light(ch3_root, Vector3(0.0, 10.90, -79.60 + s), Color(1.0, 0.88, 0.68), 1.65, 18.0)


# ==============================================================================
# Shared Architectural & Puzzle Wiring Helpers
# ==============================================================================

func _build_georgian_column(
	parent: Node3D,
	col_name: String,
	cx: float,
	cz: float,
	floor_y: float,
	ceiling_y: float
) -> Node3D:
	var col_group: Node3D = Node3D.new()
	col_group.name = col_name
	parent.add_child(col_group)

	var total_h: float = maxf(2.0, ceiling_y - floor_y)
	var plinth_h: float = 0.36
	var capital_h: float = 0.36
	var shaft_h: float = maxf(1.0, total_h - plinth_h - capital_h)

	build_slab(
		col_group,
		"BasePlinth",
		Vector3(cx, floor_y + plinth_h * 0.5, cz),
		Vector3(0.96, plinth_h, 0.96),
		&"old_gold",
		true
	)
	build_slab(
		col_group,
		"LimestoneShaft",
		Vector3(cx, floor_y + plinth_h + shaft_h * 0.5, cz),
		Vector3(0.72, shaft_h, 0.72),
		&"limestone",
		true
	)
	build_slab(
		col_group,
		"CapitalCrown",
		Vector3(cx, ceiling_y - capital_h * 0.5, cz),
		Vector3(1.00, capital_h, 1.00),
		&"old_gold",
		true
	)
	return col_group


func _mount_rain_window_or_fallback(
	parent: Node3D,
	fallback_name: String,
	window_center: Vector3,
	window_size: Vector2,
	outward_normal: Vector3,
	landmark_theme: StringName
) -> Node3D:
	var vista_res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
	if is_instance_valid(vista_res) and vista_res.has_method(&"build_rain_window_vista"):
		var built_var: Variant = vista_res.call(
			&"build_rain_window_vista",
			parent,
			window_center,
			window_size,
			outward_normal,
			landmark_theme
		)
		if is_instance_valid(built_var) and built_var is Node3D:
			var vista_node: Node3D = built_var as Node3D
			_enforce_shadowless_local_lights(vista_node)
			return vista_node

	# Guaranteed watertight safety_glass collider fallback if StageVistaBuilder is absent
	var glass_size: Vector3 = Vector3(0.12, window_size.y, window_size.x)
	if absf(outward_normal.z) > absf(outward_normal.x):
		glass_size = Vector3(window_size.x, window_size.y, 0.12)
	return build_slab(parent, fallback_name, window_center, glass_size, &"safety_glass", true)


func _extend_gatehouse_pad_trigger(pad_node: Node3D) -> void:
	if not (is_instance_valid(pad_node) and pad_node is Node3D):
		return
	var trig_area: Area3D = pad_node.get_node_or_null("PadTriggerArea") as Area3D
	if not (is_instance_valid(trig_area) and trig_area is Area3D):
		var fb_area_var: Variant = pad_node.get(&"_area") if ("_area" in pad_node) else null
		if is_instance_valid(fb_area_var) and fb_area_var is Area3D:
			trig_area = fb_area_var as Area3D
	if not (is_instance_valid(trig_area) and trig_area is Area3D):
		return

	# Spans Gatehouse interior + bridge airspace X[-1.12..+1.12], Y[-0.22..+2.74], Z[-37.60..-22.10]
	# so sprint/slide-jumping out of the Gatehouse cannot deactivate _xor_pad_a mid-flight while
	# keeping the -2.80m shaft floor (player head y = -1.00m) and VaultNorthLedge (Z <= -38.00) clear.
	var s: float = CH2_CHASM_SHIFT_Z
	var ext_col: CollisionShape3D = CollisionShape3D.new()
	ext_col.name = "GatehouseThresholdShape"
	var ext_box: BoxShape3D = BoxShape3D.new()
	ext_box.size = Vector3(2.24, 2.96, 7.90 - s)
	ext_col.shape = ext_box
	ext_col.position = Vector3(0.0, 1.26, -2.95 + 0.5 * s)
	trig_area.add_child(ext_col)


# ==============================================================================
# Lifecycle, Triggers, Capacitor Pickup-Charge Hook & Combat Wave Callbacks
# ==============================================================================

func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	_sync_ch1_dispenser_cube_binding()

	if active_checkpoint_id == &"cp_provost_colonnade":
		_grant_l05_quickhacks()
		_apply_colonnade_sprinkler_wetness()
		update_stage_objective(
			"Chain [Q] Short-Circuit across the flooded 2F Provost Colonnade to neutralize the Boardroom Guard",
			Vector3(0.0, 5.2, -66.80 + CH2_CHASM_SHIFT_Z)
		)
	elif active_checkpoint_id == &"cp_records_vault":
		_grant_l05_quickhacks()
		_set_stage_rain_wetness(0.0)
		update_stage_objective(
			"Breach the Registrar Evidence Bay and balance the Exclusive-OR Vault Lock",
			Vector3(4.00, 1.4, -18.60)
		)
	else:
		_set_stage_rain_wetness(0.0)
		if is_instance_valid(player) and player is Node3D:
			var p_pos: Vector3 = player.global_position if player.is_inside_tree() else player.position
			if p_pos.is_finite() and p_pos.z < 7.0:
				_grant_l05_quickhacks()
		update_stage_objective(
			"Sync BoilerBreaker quickhacks in Hovde Rotunda and smuggle a charged Capacitor Cube north",
			Vector3(4.60, 1.1, 8.40)
		)


func on_checkpoint_restored(checkpoint_id: StringName, player: Node3D = null) -> void:
	active_checkpoint_id = checkpoint_id if checkpoint_id != &"" else &"spawn"
	_grant_l05_quickhacks()
	if active_checkpoint_id == &"cp_provost_colonnade":
		_apply_colonnade_sprinkler_wetness()
	else:
		_set_stage_rain_wetness(0.0)
	if is_instance_valid(player) and player is Node3D:
		on_stage_activated(player)


func _grant_l05_quickhacks() -> void:
	var first_grant: bool = not _quickhacks_granted
	_quickhacks_granted = true

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", SchemasScript.HACK_SHORT_CIRCUIT)
			gs.call(&"unlock_quickhack", SchemasScript.HACK_OPTIC_BLIND)
		if first_grant and gs.has_method(&"set_active_quickhack"):
			gs.call(&"set_active_quickhack", SchemasScript.HACK_SHORT_CIRCUIT)
		elif gs.has_method(&"has_quickhack") and gs.has_method(&"set_active_quickhack"):
			var cur_hack: StringName = StringName(str(gs.get(&"active_quickhack_id")))
			if not bool(gs.call(&"has_quickhack", cur_hack)):
				gs.call(&"set_active_quickhack", SchemasScript.HACK_SHORT_CIRCUIT)

		if "max_cyber_ram" in gs:
			var max_ram: float = maxf(8.0, float(gs.get(&"max_cyber_ram")))
			if gs.has_method(&"set_cyber_ram"):
				gs.call(&"set_cyber_ram", max_ram)
			elif "cyber_ram" in gs:
				gs.set(&"cyber_ram", max_ram)

	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			for p_node: Node in tree.get_nodes_in_group(&"player"):
				if not (is_instance_valid(p_node) and p_node is Node):
					continue
				var deck: Node = p_node.find_child("CyberDeckAbility", true, false)
				if is_instance_valid(deck) and deck.has_method(&"select_quickhack") and first_grant:
					deck.call(&"select_quickhack", SchemasScript.HACK_SHORT_CIRCUIT, false)


func _on_ch1_cyberdeck_trigger(_body: Node3D = null) -> void:
	_grant_l05_quickhacks()
	if _cyberdeck_intro_played:
		return
	_cyberdeck_intro_played = true

	broadcast_aurelius_pa(
		"AURELIUS OFFICE OF THE PROVOST · Hovde Hall administrative hours have been permanently optimized · student retention KPI stands at 100.0 percent because departure is disabled.",
		7.0,
		2
	)
	broadcast_witt_line(
		SchemasScript.WITT_CUE_LANDMARK_TIP,
		"BoilerBreaker firmware synced, Maya · [Q] Short-Circuit disrupts Emancipation Pylons for six seconds and energizes Capacitor Cubes, while [Q] Optic Blind spoofs Duo 2FA locks silently.",
		7.5
	)
	update_stage_objective(
		"Disrupt the Rotunda Emancipation Gate with [Q] Short-Circuit and seat a charged Capacitor Cube in the north socket",
		Vector3(0.0, 1.2, -2.50)
	)


func _sync_ch1_dispenser_cube_binding() -> void:
	if not (is_instance_valid(_ch1_dispenser) and _ch1_dispenser is Node3D):
		return
	if _ch1_dispenser.has_method(&"get_active_cube"):
		var active_var: Variant = _ch1_dispenser.call(&"get_active_cube")
		if is_instance_valid(active_var) and active_var is Node3D:
			_bind_ch1_capacitor_cube(active_var as Node3D)
			return
	if "_spawned_cube" in _ch1_dispenser:
		var fb_var: Variant = _ch1_dispenser.get(&"_spawned_cube")
		if is_instance_valid(fb_var) and fb_var is Node3D:
			_bind_ch1_capacitor_cube(fb_var as Node3D)


func _on_ch1_cube_dispensed(cube: Node3D) -> void:
	if is_instance_valid(cube) and cube is Node3D:
		_bind_ch1_capacitor_cube(cube)


func _bind_ch1_capacitor_cube(cube: Node3D) -> void:
	if not (is_instance_valid(cube) and cube is Node3D):
		return
	_enforce_shadowless_local_lights(cube)
	if not _tracked_cubes.has(cube):
		_tracked_cubes.append(cube)

	var cid: int = cube.get_instance_id()
	if _bound_cube_ids.has(cid):
		return
	_bound_cube_ids[cid] = true

	if cube.has_signal(&"cube_picked_up"):
		_track_and_connect_signal(
			cube,
			&"cube_picked_up",
			Callable(self, &"_on_ch1_capacitor_cube_picked_up")
		)


func _on_ch1_capacitor_cube_picked_up(cube: Node3D, _carrier: Node3D = null) -> void:
	if not (is_instance_valid(cube) and cube is Node3D):
		return
	if not (is_instance_valid(_ch1_charger_pad) and _ch1_charger_pad is Node3D):
		return

	var cube_pos: Vector3 = cube.global_position if cube.is_inside_tree() else cube.position
	var pad_pos: Vector3 = (
		_ch1_charger_pad.global_position
		if _ch1_charger_pad.is_inside_tree()
		else _ch1_charger_pad.position
	)
	if not cube_pos.is_finite() or not pad_pos.is_finite():
		return

	var horiz_dist: float = Vector2(cube_pos.x, cube_pos.z).distance_to(Vector2(pad_pos.x, pad_pos.z))
	var dist_3d: float = cube_pos.distance_to(pad_pos)
	if dist_3d <= CAPACITOR_PICKUP_CHARGE_RADIUS_M or horiz_dist <= 2.0:
		if cube.has_method(&"apply_emp"):
			cube.call(&"apply_emp", CAPACITOR_SMUGGLE_CHARGE_SEC, 0.0, self)


func _on_ch2_records_vault_entered(_body: Node3D = null) -> void:
	_grant_l05_quickhacks()
	if _ch2_witt_cue_played:
		return
	_ch2_witt_cue_played = true

	broadcast_witt_line(
		SchemasScript.WITT_CUE_LANDMARK_TIP,
		"Watch that signboard · the Registrar Vault runs an Exclusive-OR bridge! Stepping onto the south plate alongside the Evidence Bay ballast flips 1 XOR 1 to zero · pull that inner cube first.",
		7.0
	)
	update_stage_objective(
		"Unlock the South-East Evidence Bay with [Q] Optic Blind or the Arc Latch and solve the Exclusive-OR Vault",
		Vector3(4.00, 1.4, -18.60)
	)


func _on_ch3_sprinkler_trigger(_body: Node3D = null) -> void:
	_grant_l05_quickhacks()
	_apply_colonnade_sprinkler_wetness()

	broadcast_witt_line(
		SchemasScript.WITT_CUE_LANDMARK_TIP,
		"Ruptured fire mains have flooded the colonnade marble · hit one enforcer with [Q] Short-Circuit and high-voltage arcs will jump ten meters across the whole squad!",
		6.8
	)
	update_stage_objective(
		"Neutralize the Provost Guard across the flooded 2F Colonnade using conductive [Q] Short-Circuit chain arcs",
		Vector3(0.0, 5.2, -66.80 + CH2_CHASM_SHIFT_Z)
	)


func _apply_colonnade_sprinkler_wetness() -> void:
	_colonnade_wetness_applied = true
	_set_stage_rain_wetness(STAGE_RAIN_WETNESS_COLONNADE)


func _set_stage_rain_wetness(wetness: float) -> void:
	var clamped_wetness: float = clampf(wetness if is_finite(wetness) else 0.0, 0.0, 1.0)
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "rain_wetness" in gs:
			gs.set(&"rain_wetness", clamped_wetness)


func _on_provost_guard_cleared() -> void:
	if _boardroom_cleared:
		return
	_boardroom_cleared = true

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	trigger_stage_cutscene(&"cs_05_hovde_boardroom")

	broadcast_aurelius_pa(
		"AURELIUS AUDIT EXCEPTION · Executive boardroom charter decrypted with unauthorized BoilerBreaker quickhacks · dispatching Valkyrie drones to University Street.",
		7.0,
		2
	)
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
		"Good Lord · the Board signed off on total campus lockdown for a 100 percent retention metric, and Vance buried the override weights in Lawson 3102. Take the north transit airlock now!",
		7.2
	)
	update_stage_objective(
		"Board the unlocked north transit airlock to Lawson Hall",
		Vector3(0.0, 5.4, -85.20 + CH2_CHASM_SHIFT_Z)
	)


# ==============================================================================
# Deterministic Automated Test Solver Override (Preserves Valid 1 XOR 0 = 1 State)
# ==============================================================================

func solve_for_automated_test() -> bool:
	_grant_l05_quickhacks()
	_sync_ch1_dispenser_cube_binding()

	var ok: bool = super.solve_for_automated_test()

	# Position Cube B onto _xor_pad_a and sync Jolt PhysicsServer3D transform so physical state matches 1 XOR 0 = 1
	if is_instance_valid(_xor_cube_b) and _xor_cube_b is Node3D:
		_xor_cube_b.position = Vector3(0.0, 0.55, -23.10)
		if _xor_cube_b.is_inside_tree() and _xor_cube_b is CollisionObject3D:
			var cube_col: CollisionObject3D = _xor_cube_b as CollisionObject3D
			var cube_rid: RID = cube_col.get_rid()
			if cube_rid.is_valid():
				PhysicsServer3D.body_set_state(
					cube_rid,
					PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY,
					Vector3.ZERO
				)
				PhysicsServer3D.body_set_state(
					cube_rid,
					PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY,
					Vector3.ZERO
				)
				PhysicsServer3D.body_set_state(
					cube_rid,
					PhysicsServer3D.BODY_STATE_TRANSFORM,
					_xor_cube_b.global_transform
				)

	# Explicitly lock _xor_pad_a = true and _xor_pad_b = false so post-solve physics frames never flip 1 XOR 0 = 1
	_force_pad_test_state(_xor_pad_a, true)
	_force_pad_test_state(_xor_pad_b, false)

	if is_instance_valid(_xor_conduit) and _xor_conduit is Node3D:
		if _xor_conduit.has_method(&"evaluate_logic"):
			_xor_conduit.call(&"evaluate_logic")
		var xor_pow: bool = (
			bool(_xor_conduit.call(&"is_powered"))
			if _xor_conduit.has_method(&"is_powered")
			else true
		)
		if not xor_pow and _xor_conduit.has_method(&"set_powered"):
			_xor_conduit.call(&"set_powered", true)
		_drive_bound_conduit_targets(_xor_conduit, true)

	if is_instance_valid(_emancipation_gate) and _emancipation_gate is Node3D:
		set_puzzle_target_powered(_emancipation_gate, false)
	if is_instance_valid(_rotunda_door) and _rotunda_door is Node3D:
		set_puzzle_target_powered(_rotunda_door, true)
	if is_instance_valid(_evidence_bay_door) and _evidence_bay_door is Node3D:
		set_puzzle_target_powered(_evidence_bay_door, true)
	if is_instance_valid(_bridge_gate) and _bridge_gate is Node3D:
		set_puzzle_target_powered(_bridge_gate, true)
	if is_instance_valid(_vault_door) and _vault_door is Node3D:
		set_puzzle_target_powered(_vault_door, true)
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	_boardroom_cleared = true
	return ok


func _force_pad_test_state(pad: Node3D, active_state: bool) -> void:
	if not (is_instance_valid(pad) and pad is Node3D):
		return

	if pad.has_method(&"_disconnect_trigger_signals"):
		pad.call(&"_disconnect_trigger_signals")

	var trig_area: Area3D = pad.get_node_or_null("PadTriggerArea") as Area3D
	if not (is_instance_valid(trig_area) and trig_area is Area3D):
		var fb_area_var: Variant = pad.get(&"_area") if ("_area" in pad) else null
		if is_instance_valid(fb_area_var) and fb_area_var is Area3D:
			trig_area = fb_area_var as Area3D
	if is_instance_valid(trig_area) and trig_area is Area3D:
		if pad.has_method(&"_on_body_changed"):
			var fb_cb: Callable = Callable(pad, &"_on_body_changed")
			if trig_area.body_entered.is_connected(fb_cb):
				trig_area.body_entered.disconnect(fb_cb)
			if trig_area.body_exited.is_connected(fb_cb):
				trig_area.body_exited.disconnect(fb_cb)
		if Engine.is_in_physics_frame():
			trig_area.set_deferred(&"monitoring", false)
		else:
			trig_area.monitoring = false

	if "_tracked_bodies" in pad:
		var tracked_var: Variant = pad.get(&"_tracked_bodies")
		if tracked_var is Dictionary:
			(tracked_var as Dictionary).clear()

	if pad.has_method(&"set_powered"):
		pad.call(&"set_powered", active_state)
		return
	pad.set_physics_process(false)
	if "_is_active" in pad:
		pad.set(&"_is_active", active_state)
	if pad.has_method(&"_apply_status_visuals"):
		pad.call(&"_apply_status_visuals")
	if pad.has_signal(&"pad_state_changed"):
		var pid_var: Variant = pad.get(&"pad_id") if ("pad_id" in pad) else &"PAD_SOLVED"
		pad.emit_signal(&"pad_state_changed", StringName(str(pid_var)), active_state)
