class_name L07_WalcRotundaAcoustics
extends "res://levels/CampaignStageBase.gd"
## Level L07 · "Quiet Hours" (Act II · WALC Grand Rotunda & 2F Reading Room).
##
## Three 0.00mm-sealed collegiate chambers anchored at WALC canonical campus
## coordinates (105.0, 0.0, 55.0):
##   1. Chamber 1 — WALC Grand Rotunda & 30.00m Acoustic Staircase:
##      ECE CyberDeck Workbench ([Q] IFF Frenzy + [G] EMP restock), ornate
##      Companion Boiler Cube cradle, 30.00m 3-flight terrazzo/oak grand stair
##      guarded by 3 AURELIUS 110 dB sonic hazard zones + acoustic_box relays,
##      and LATCH_ONCE mezzanine socket unsealing Chamber 2.
##   2. Chamber 2 — 2F Historic Reading Room Hard-Light Logic Bridge:
##      Memorial Mall rain window vista, Prof. Witt mezzanine observation booth,
##      Brightspace log LOG_BS_01, 9.00m sunken archive chasm with pit recovery
##      stair, amber_dronescreen cube-pass capacitor alcove, chasm arc_bridge
##      node, and permanently latched AND hard-light bridge.
##   3. Chamber 3 — Upper Rotunda Sanctuary ([Q] IFF Frenzy Pack Battle):
##      Tightly clustered 5-unit Quiet-Hours patrol (1 Boiler-Hound, 3 Star-
##      Stalkers, 1 Valkyrie Drone), Honor Socket companion escort finale,
##      cutscene cs_07_walc_companion, and North Exit Airlock to L08.

# ==============================================================================
# Canonical WALC Spatial Anchor & Architectural Constants
# ==============================================================================
const ROTUNDA_ANCHOR: Vector3 = Vector3(105.0, 0.0, 55.0)

# Chamber 1: WALC Grand Rotunda (encloses all cs_07_walc_companion camera/actor splines)
const CH1_FLOOR_Y: float = 0.0
const CH1_HEIGHT_M: float = 16.0
const CH1_WIDTH_M: float = 36.0
const CH1_LENGTH_M: float = 44.0
const CH1_CENTER_Z: float = -4.0
const CH1_SOUTH_Z: float = 18.0
const CH1_NORTH_Z: float = -26.0
const MEZZANINE_Y: float = 6.0

# 30.00m Exact WALC Grand Staircase (8.00 + 3.00 + 8.00 + 3.00 + 8.00 = 30.00m)
const STAIR_CENTER_X: float = 13.40
const STAIR_WIDTH_M: float = 4.80
const STAIR_START_Z: float = 10.00
const STAIR_F1_TOP_Z: float = 2.00
const STAIR_L1_END_Z: float = -1.00
const STAIR_F2_TOP_Z: float = -9.00
const STAIR_L2_END_Z: float = -12.00
const STAIR_END_Z: float = -20.00

# Sonic Hazard Constants
const SONIC_PULSE_INTERVAL_SEC: float = 1.35
const SONIC_PULSE_DAMAGE: float = 18.0
const SONIC_KNOCKBACK_SPEED_MPS: float = 10.5
const SONIC_KNOCKBACK_UP_MPS: float = 3.4
const SONIC_HACK_SILENCE_SEC: float = 14.0
const COMPANION_SHIELD_RADIUS_M: float = 3.18

# Chamber 2: 2F Historic Reading Room & 9.00m Archive Chasm
const CH2_CHASM_FLOOR_Y: float = 3.20
const CH2_DECK_Y: float = 6.00
const CH2_CEIL_Y: float = 14.00
const CH2_WIDTH_M: float = 24.00
const CH2_LENGTH_M: float = 28.00
const CH2_SOUTH_Z: float = -26.40
const CH2_CENTER_Z: float = -40.40
const CH2_NORTH_Z: float = -54.40
const CHASM_SOUTH_Z: float = -35.90
const CHASM_NORTH_Z: float = -44.90
const CHASM_SPAN_M: float = 9.00

# Chamber 3: Upper Rotunda Sanctuary
const CH3_FLOOR_Y: float = 6.00
const CH3_HEIGHT_M: float = 8.00
const CH3_WIDTH_M: float = 26.00
const CH3_LENGTH_M: float = 28.00
const CH3_SOUTH_Z: float = -54.80
const CH3_CENTER_Z: float = -68.80
const CH3_NORTH_Z: float = -82.80

const WAVE_QUIET_ENFORCERS: StringName = &"l07_quiet_enforcers"
const CUTSCENE_WALC_COMPANION: StringName = &"cs_07_walc_companion"
const WITT_CUE_READING_ROOM: StringName = &"witt_walc_reading"

# ==============================================================================
# Stage Runtime References & Signal Tracking
# ==============================================================================
var _l07_signal_bindings: Array[Dictionary] = []

var _companion_cube: Node3D = null
var _cyberdeck_bench: Node3D = null
var _top_rotunda_socket: Node3D = null
var _rotunda_to_reading_door: Node3D = null
var _rotunda_latch_conduit: Node3D = null

var _sonic_zones: Array[Dictionary] = []
var _acoustic_terminals: Array[Node3D] = []

var _amber_screen: Node3D = null
var _chamber2_cap_dispenser: Node3D = null
var _chamber2_cap_socket: Node3D = null
var _chasm_arc_node: Node3D = null
var _reading_bridge: Node3D = null
var _reading_bridge_conduit: Node3D = null
var _emp_resupply_area: Area3D = null

var _honor_socket: Node3D = null
var _honor_conduit: Node3D = null
var _exit_airlock: Node3D = null

var _iff_frenzy_bench_claimed: bool = false
var _sonic_shield_praised: bool = false
var _sonic_pa_cooldown: float = 0.0
var _emp_resupply_cooldown: float = 0.0
var _witt_reading_cue_fired: bool = false
var _bridge_latched: bool = false
var _frenzy_pa_fired: bool = false
var _wave_quiet_enforcers_cleared: bool = false
var _finale_unlocked: bool = false
var _cutscene_cs07_triggered: bool = false


# ==============================================================================
# Lifecycle & Stage Identity
# ==============================================================================

func _init() -> void:
	level_id = &"L07"
	level_index = 7
	stage_title = "Quiet Hours"
	stage_subtitle = "ACT II · WALC GRAND ROTUNDA & 2F READING ROOM"
	is_outdoor_stage = false


func _exit_tree() -> void:
	_disconnect_l07_signals()
	_sonic_zones.clear()
	_acoustic_terminals.clear()
	super._exit_tree()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_disconnect_l07_signals()


func _pos(lx: float, ly: float, lz: float) -> Vector3:
	return ROTUNDA_ANCHOR + Vector3(lx, ly, lz)


func _to_local_rotunda(world_or_stage_pos: Vector3) -> Vector3:
	if is_inside_tree():
		var stage_local: Vector3 = to_local(world_or_stage_pos)
		return stage_local - ROTUNDA_ANCHOR
	return world_or_stage_pos - ROTUNDA_ANCHOR


func _bind_l07_signal(source: Object, signal_name: StringName, cb: Callable) -> void:
	if not is_instance_valid(source) or not cb.is_valid():
		return
	if not source.has_signal(signal_name):
		return
	if not source.is_connected(signal_name, cb):
		source.connect(signal_name, cb)
	_l07_signal_bindings.append({
		"source": source,
		"signal_name": signal_name,
		"callable": cb,
	})


func _disconnect_l07_signals() -> void:
	for entry: Dictionary in _l07_signal_bindings:
		var src_var: Variant = entry.get("source", null)
		var sig_var: Variant = entry.get("signal_name", &"")
		var cb_var: Variant = entry.get("callable", Callable())
		if is_instance_valid(src_var) and (cb_var is Callable):
			var src_obj: Object = src_var as Object
			var sig_name: StringName = StringName(str(sig_var))
			var cb: Callable = cb_var as Callable
			if not sig_name.is_empty() and src_obj.has_signal(sig_name) and src_obj.is_connected(sig_name, cb):
				src_obj.disconnect(sig_name, cb)
	_l07_signal_bindings.clear()


# ==============================================================================
# Stage Construction (_build_stage)
# ==============================================================================

func _build_stage() -> void:
	_sonic_zones.clear()
	_acoustic_terminals.clear()
	_bridge_latched = false
	_wave_quiet_enforcers_cleared = false
	_finale_unlocked = false
	_cutscene_cs07_triggered = false

	_build_chamber_1_walc_rotunda()
	_build_seam_1_to_2()
	_build_chamber_2_reading_room()
	_build_seam_2_to_3()
	_build_chamber_3_upper_rotunda()
	_connect_l07_event_listeners()

	_enforce_shadowless_local_lights(self)


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	broadcast_aurelius_pa(
		"WILMETH ACTIVE LEARNING CENTER · DEAD WEEK QUIET HOURS · EXCEEDING 40 DECIBELS AUTHORIZES 110 DB ACOUSTIC ENFORCEMENT",
		7.0,
		2
	)
	update_stage_objective(
		"SYNC [Q] IFF FRENZY AT WORKBENCH · ESCORT COMPANION CUBE UP THE 30M ROTUNDA STAIR",
		_pos(0.0, 1.0, 0.0)
	)
	if is_instance_valid(player) and player is Node3D:
		var p_loc: Vector3 = _to_local_rotunda(player.global_position if player.is_inside_tree() else player.position)
		if p_loc.distance_to(Vector3(-7.5, 0.0, 11.5)) <= 3.6:
			_grant_iff_frenzy_and_emp_loadout(true)


# ==============================================================================
# Chamber 1: WALC Grand Rotunda & 30.00m Acoustic Staircase
# ==============================================================================

func _build_chamber_1_walc_rotunda() -> void:
	var ch1_root: Node3D = build_sealed_chamber(
		"Chamber1_WalcGrandRotunda",
		_pos(0.0, CH1_FLOOR_Y, CH1_CENTER_Z),
		Vector3(CH1_WIDTH_M, CH1_HEIGHT_M, CH1_LENGTH_M),
		&"terrazzo",
		&"limestone",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		{
			"south": true,
			"north": true,
		}
	)

	var outer_w: float = CH1_WIDTH_M + DEFAULT_WALL_THICKNESS_M * 2.0

	# Seal South 0.40m portal throat floor & ceiling slabs at 0.00mm before mounting flush entry airlock
	build_slab(
		ch1_root,
		"SouthEntryThresholdFloor",
		_pos(0.0, CH1_FLOOR_Y - FLOOR_SLAB_THICKNESS_M * 0.5, CH1_SOUTH_Z + DEFAULT_WALL_THICKNESS_M * 0.5),
		Vector3(outer_w, FLOOR_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"terrazzo",
		true
	)
	build_slab(
		ch1_root,
		"SouthEntryCeilingCap",
		_pos(0.0, CH1_FLOOR_Y + CH1_HEIGHT_M + CEILING_SLAB_THICKNESS_M * 0.5, CH1_SOUTH_Z + DEFAULT_WALL_THICKNESS_M * 0.5),
		Vector3(outer_w, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)

	entry_airlock = mount_flush_airlock_elevator(
		ch1_root,
		_pos(0.0, CH1_FLOOR_Y, CH1_SOUTH_Z + DEFAULT_WALL_THICKNESS_M * 0.5),
		outer_w,
		CH1_HEIGHT_M,
		180.0,
		&"",
		true,
		&"limestone"
	)

	register_checkpoint(&"spawn", _pos(0.0, 0.05, 14.80), 0.0)

	# Flush non-colliding rotunda compass medallion & Companion Boiler Cube cradle (keeps cutscene splines 100% clear)
	build_slab(
		ch1_root,
		"RotundaOuterMarbleMedallion",
		_pos(0.0, 0.008, 0.0),
		Vector3(5.60, 0.015, 5.60),
		&"georgian_marble",
		false
	)
	build_slab(
		ch1_root,
		"RotundaGoldCompassRing",
		_pos(0.0, 0.012, 0.0),
		Vector3(3.40, 0.015, 3.40),
		&"old_gold",
		false
	)
	build_slab(
		ch1_root,
		"CompanionCradleOakInlay",
		_pos(0.0, 0.018, 0.0),
		Vector3(1.52, 0.020, 1.52),
		&"acoustic_oak",
		false
	)
	build_slab(
		ch1_root,
		"CompanionCradleBrassTrim",
		_pos(0.0, 0.026, 0.0),
		Vector3(1.06, 0.024, 1.06),
		&"copper_faraday",
		false
	)

	_companion_cube = spawn_faraday_cube(&"companion_boiler", _pos(0.0, 0.44, 0.0))

	spawn_signboard(
		"COMPANION BOILER CUBE · 2.8M SHIELD DOME",
		null,
		_pos(5.20, 1.85, 2.80),
		-35.0
	)

	# Monumental WALC Colonnade Pilasters, Acoustic Oak Coffered Baffles & Old Gold Oculus Ring
	_build_rotunda_architectural_dressings(ch1_root)

	# ECE CyberDeck Workbench ([Q] IFF Frenzy + [G] EMP Grenade Restock) in South-West Arcade
	_build_chamber_1_cyberdeck_workbench(ch1_root)

	# Monumental 30.00m WALC Grand Staircase (East Gallery) + 2F Rotunda Mezzanine
	_build_grand_30m_staircase_and_mezzanine(ch1_root)

	# 3 AURELIUS 110 dB Quiet-Hours Sonic Enforcement Hazard Zones + Acoustic Box Relays
	_build_chamber_1_sonic_enforcement_zones(ch1_root)


func _build_rotunda_architectural_dressings(ch1_root: Node3D) -> void:
	var pilaster_zs: Array[float] = [-18.0, -10.0, -2.0, 6.0, 14.0]
	for pz: float in pilaster_zs:
		for x_sign: float in [-1.0, 1.0]:
			var px: float = x_sign * (CH1_WIDTH_M * 0.5 - 0.32)
			build_slab(
				ch1_root,
				"ColonnadePilaster_%s_%d" % [("W" if x_sign < 0.0 else "E"), int(pz)],
				_pos(px, CH1_HEIGHT_M * 0.5, pz),
				Vector3(0.64, CH1_HEIGHT_M, 0.92),
				&"limestone",
				true
			)
			build_slab(
				ch1_root,
				"ColonnadeCapital_%s_%d" % [("W" if x_sign < 0.0 else "E"), int(pz)],
				_pos(px, CH1_HEIGHT_M - 0.35, pz),
				Vector3(0.78, 0.24, 1.08),
				&"old_gold",
				false
			)
			build_slab(
				ch1_root,
				"ColonnadePlinth_%s_%d" % [("W" if x_sign < 0.0 else "E"), int(pz)],
				_pos(px, 0.30, pz),
				Vector3(0.76, 0.60, 1.06),
				&"georgian_marble",
				false
			)

	# Acoustic oak perimeter frieze band & coffered ceiling baffles
	build_slab(
		ch1_root,
		"WestAcousticFrieze",
		_pos(-(CH1_WIDTH_M * 0.5 - 0.06), 11.40, CH1_CENTER_Z),
		Vector3(0.12, 1.80, CH1_LENGTH_M - 1.20),
		&"acoustic_oak",
		false
	)
	build_slab(
		ch1_root,
		"EastAcousticFrieze",
		_pos(CH1_WIDTH_M * 0.5 - 0.06, 11.40, CH1_CENTER_Z),
		Vector3(0.12, 1.80, CH1_LENGTH_M - 1.20),
		&"acoustic_oak",
		false
	)

	var baffle_zs: Array[float] = [-22.0, -14.0, 8.0, 14.0]
	for bz: float in baffle_zs:
		build_slab(
			ch1_root,
			"CeilingOakBaffle_%d" % int(bz),
			_pos(0.0, CH1_HEIGHT_M - 0.32, bz),
			Vector3(CH1_WIDTH_M - 1.60, 0.44, 0.36),
			&"acoustic_oak",
			false
		)

	# Central Grand Rotunda Oculus Ring (ly = 15.55m, looked at in cs_07_walc_companion Shot 5!)
	build_slab(
		ch1_root,
		"OculusOuterOakCoffer",
		_pos(0.0, CH1_HEIGHT_M - 0.22, -2.0),
		Vector3(13.60, 0.36, 13.60),
		&"acoustic_oak",
		false
	)
	build_slab(
		ch1_root,
		"OculusOldGoldRing",
		_pos(0.0, CH1_HEIGHT_M - 0.38, -2.0),
		Vector3(10.40, 0.22, 10.40),
		&"old_gold",
		false
	)
	build_slab(
		ch1_root,
		"OculusSkylightDiffuser",
		_pos(0.0, CH1_HEIGHT_M - 0.46, -2.0),
		Vector3(8.80, 0.08, 8.80),
		&"safety_glass",
		false
	)

	# Warm shadowless rotunda illumination
	spawn_chamber_light(ch1_root, _pos(0.0, 14.20, 0.0), Color(1.0, 0.93, 0.80), 2.45, 28.0)
	spawn_chamber_light(ch1_root, _pos(-9.5, 11.50, 8.0), Color(0.98, 0.91, 0.78), 1.65, 22.0)
	spawn_chamber_light(ch1_root, _pos(-9.5, 11.50, -12.0), Color(0.98, 0.91, 0.78), 1.65, 22.0)
	spawn_chamber_light(ch1_root, _pos(12.5, 11.80, -4.0), Color(0.98, 0.91, 0.78), 1.75, 24.0)
	spawn_chamber_light(ch1_root, _pos(0.0, 10.80, -22.5), Color(1.0, 0.90, 0.74), 1.70, 20.0)


func _build_chamber_1_cyberdeck_workbench(ch1_root: Node3D) -> void:
	var bench_pos: Vector3 = _pos(-8.20, CH1_FLOOR_Y, 12.20)
	_cyberdeck_bench = spawn_workbench(bench_pos, 35.0, &"")
	if is_instance_valid(_cyberdeck_bench) and _cyberdeck_bench is Node:
		if _cyberdeck_bench.has_signal(&"workbench_interacted"):
			_bind_l07_signal(_cyberdeck_bench, &"workbench_interacted", Callable(self, &"_on_workbench_interacted"))
		elif _cyberdeck_bench.has_signal(&"interacted"):
			_bind_l07_signal(_cyberdeck_bench, &"interacted", Callable(self, &"_on_workbench_interacted"))

	# Purdue Brick & Oak CyberDeck Calibration Alcove backdrop behind bench
	build_slab(
		ch1_root,
		"WorkbenchBackdropPier",
		_pos(-9.50, 1.65, 13.10),
		Vector3(3.20, 3.30, 0.36),
		&"purdue_brick",
		true
	)
	build_slab(
		ch1_root,
		"WorkbenchGoldHeader",
		_pos(-9.50, 3.36, 13.10),
		Vector3(3.36, 0.14, 0.44),
		&"old_gold",
		false
	)
	build_slab(
		ch1_root,
		"EmpCrateSideRack",
		_pos(-6.40, 0.48, 12.80),
		Vector3(1.10, 0.96, 0.76),
		&"copper_faraday",
		true
	)

	spawn_signboard(
		"ECE CYBERDECK BENCH · [Q] IFF FRENZY",
		null,
		_pos(-9.40, 2.05, 12.82),
		35.0
	)

	var sub_plaque: Label3D = Label3D.new()
	sub_plaque.name = "WorkbenchLoadoutSubPlaque"
	sub_plaque.position = _pos(-8.20, 1.55, 12.20)
	sub_plaque.rotation.y = deg_to_rad(35.0)
	sub_plaque.font_size = 22
	sub_plaque.modulate = Color(1.0, 0.84, 0.38, 1.0)
	sub_plaque.text = "UNLOCKS IFF FRENZY SPOOFING & RESTOCKS [G] EMP GRENADES"
	ch1_root.add_child(sub_plaque)

	spawn_chamber_light(ch1_root, _pos(-8.00, 3.10, 11.80), Color(1.0, 0.82, 0.42), 1.45, 9.5)

	create_trigger_volume(
		"CyberdeckWorkbenchFrenzyTrigger",
		_pos(-8.20, 1.40, 12.20),
		Vector3(5.40, 3.00, 5.40),
		Callable(self, &"_on_cyberdeck_workbench_approached"),
		false
	)


func _build_grand_30m_staircase_and_mezzanine(ch1_root: Node3D) -> void:
	# 3-Flight 30.00m WALC Grand Staircase:
	# Flight 1 (8.00m) + Landing 1 (3.00m) + Flight 2 (8.00m) + Landing 2 (3.00m) + Flight 3 (8.00m) = 30.00m exact!
	build_staircase(
		"WalcGrandStair_Flight01",
		_pos(STAIR_CENTER_X, 0.00, STAIR_START_Z),
		_pos(STAIR_CENTER_X, 2.00, STAIR_F1_TOP_Z),
		STAIR_WIDTH_M,
		16,
		&"terrazzo",
		true
	)

	# Intermediate Landing 1 (3.00m run, z = +2.00 .. -1.00, top flush at y = 2.00m)
	build_slab(
		ch1_root,
		"WalcGrandStair_Landing01",
		_pos(STAIR_CENTER_X, 1.80, 0.50),
		Vector3(STAIR_WIDTH_M, 0.40, 3.00),
		&"acoustic_oak",
		true
	)
	_build_landing_balustrades(ch1_root, "Landing01", STAIR_CENTER_X, 2.00, 0.50, STAIR_WIDTH_M, 3.00)
	build_slab(
		ch1_root,
		"Landing01SupportPier",
		_pos(STAIR_CENTER_X, 0.80, 0.50),
		Vector3(STAIR_WIDTH_M - 0.60, 1.60, 1.40),
		&"limestone",
		true
	)

	build_staircase(
		"WalcGrandStair_Flight02",
		_pos(STAIR_CENTER_X, 2.00, STAIR_L1_END_Z),
		_pos(STAIR_CENTER_X, 4.00, STAIR_F2_TOP_Z),
		STAIR_WIDTH_M,
		16,
		&"terrazzo",
		true
	)

	# Intermediate Landing 2 (3.00m run, z = -9.00 .. -12.00, top flush at y = 4.00m)
	build_slab(
		ch1_root,
		"WalcGrandStair_Landing02",
		_pos(STAIR_CENTER_X, 3.80, -10.50),
		Vector3(STAIR_WIDTH_M, 0.40, 3.00),
		&"acoustic_oak",
		true
	)
	_build_landing_balustrades(ch1_root, "Landing02", STAIR_CENTER_X, 4.00, -10.50, STAIR_WIDTH_M, 3.00)
	build_slab(
		ch1_root,
		"Landing02SupportPier",
		_pos(STAIR_CENTER_X, 1.80, -10.50),
		Vector3(STAIR_WIDTH_M - 0.60, 3.60, 1.40),
		&"limestone",
		true
	)

	build_staircase(
		"WalcGrandStair_Flight03",
		_pos(STAIR_CENTER_X, 4.00, STAIR_L2_END_Z),
		_pos(STAIR_CENTER_X, MEZZANINE_Y, STAIR_END_Z),
		STAIR_WIDTH_M,
		16,
		&"terrazzo",
		true
	)

	# 2F North Rotunda Mezzanine Gallery (z = -26.00 .. -20.00, top flush at y = 6.00m)
	build_slab(
		ch1_root,
		"Rotunda2FMezzanineDeck",
		_pos(0.0, MEZZANINE_Y - FLOOR_SLAB_THICKNESS_M * 0.5, -23.00),
		Vector3(CH1_WIDTH_M, FLOOR_SLAB_THICKNESS_M, 6.00),
		&"terrazzo",
		true
	)
	build_slab(
		ch1_root,
		"Rotunda2FMezzanineFascia",
		_pos(0.0, MEZZANINE_Y - 0.30, STAIR_END_Z + 0.04),
		Vector3(CH1_WIDTH_M, 0.60, 0.08),
		&"acoustic_oak",
		false
	)

	# Support columns under 2F Mezzanine
	for col_x: float in [-12.0, -4.5, 4.5, 11.0]:
		build_slab(
			ch1_root,
			"MezzanineColumn_%d" % int(col_x),
			_pos(col_x, (MEZZANINE_Y - FLOOR_SLAB_THICKNESS_M) * 0.5, -20.60),
			Vector3(0.68, MEZZANINE_Y - FLOOR_SLAB_THICKNESS_M, 0.68),
			&"limestone",
			true
		)

	# Mezzanine south overlook balustrade leaving exact 4.80m stair arrival throat [11.00 .. 15.80] open
	var stair_min_x: float = STAIR_CENTER_X - STAIR_WIDTH_M * 0.5
	var stair_max_x: float = STAIR_CENTER_X + STAIR_WIDTH_M * 0.5
	var west_rail_w: float = stair_min_x - (-CH1_WIDTH_M * 0.5)
	var east_rail_w: float = (CH1_WIDTH_M * 0.5) - stair_max_x

	_build_balustrade_span(
		ch1_root,
		"MezzanineWestBalustrade",
		_pos(-CH1_WIDTH_M * 0.5 + west_rail_w * 0.5, MEZZANINE_Y, STAIR_END_Z + 0.08),
		west_rail_w,
		1.08
	)
	_build_balustrade_span(
		ch1_root,
		"MezzanineEastBalustrade",
		_pos(stair_max_x + east_rail_w * 0.5, MEZZANINE_Y, STAIR_END_Z + 0.08),
		east_rail_w,
		1.08
	)


func _build_landing_balustrades(
	parent: Node3D,
	tag: String,
	cx: float,
	top_y: float,
	cz: float,
	width: float,
	depth: float
) -> void:
	var rail_h: float = 1.02
	for side_sign: float in [-1.0, 1.0]:
		var rx: float = cx + side_sign * (width * 0.5 - 0.05)
		var suffix: String = "L" if side_sign < 0.0 else "R"
		build_slab(
			parent,
			"%s_RailCollider_%s" % [tag, suffix],
			_pos(rx, top_y + rail_h * 0.5, cz),
			Vector3(0.10, rail_h, depth),
			&"acoustic_oak",
			true
		)
		build_slab(
			parent,
			"%s_RailCap_%s" % [tag, suffix],
			_pos(rx, top_y + rail_h + 0.025, cz),
			Vector3(0.14, 0.05, depth),
			&"old_gold",
			false
		)


func _build_balustrade_span(
	parent: Node3D,
	rail_name: String,
	base_center: Vector3,
	span_x: float,
	rail_h: float
) -> void:
	if span_x <= 0.12:
		return
	build_slab(
		parent,
		"%s_Curb" % rail_name,
		base_center + Vector3(0.0, 0.14, 0.0),
		Vector3(span_x, 0.28, 0.18),
		&"acoustic_oak",
		true
	)
	build_slab(
		parent,
		"%s_GlassPanel" % rail_name,
		base_center + Vector3(0.0, 0.28 + (rail_h - 0.34) * 0.5, 0.0),
		Vector3(maxf(0.10, span_x - 0.08), maxf(0.20, rail_h - 0.34), 0.10),
		&"safety_glass",
		true
	)
	build_slab(
		parent,
		"%s_GoldTopRail" % rail_name,
		base_center + Vector3(0.0, rail_h - 0.03, 0.0),
		Vector3(span_x, 0.06, 0.16),
		&"old_gold",
		false
	)


func _build_chamber_1_sonic_enforcement_zones(ch1_root: Node3D) -> void:
	var zone_specs: Array[Dictionary] = [
		{
			"index": 0,
			"zone_center": _pos(STAIR_CENTER_X, 2.10, 6.00),
			"zone_size": Vector3(STAIR_WIDTH_M - 0.20, 3.20, 6.80),
			"horn_pos": _pos(17.15, 3.15, 6.00),
			"term_id": &"l07_acoustic_box_01",
			"term_pos": _pos(15.30, 0.00, 10.85),
			"term_yaw": -35.0,
			"term_label": "Disable 1F Quiet-Hours Acoustic Horn 01",
			"phase_offset": 0.0,
		},
		{
			"index": 1,
			"zone_center": _pos(STAIR_CENTER_X, 4.10, -5.00),
			"zone_size": Vector3(STAIR_WIDTH_M - 0.20, 3.20, 6.80),
			"horn_pos": _pos(17.15, 5.15, -5.00),
			"term_id": &"l07_acoustic_box_02",
			"term_pos": _pos(15.10, 2.00, 0.50),
			"term_yaw": -90.0,
			"term_label": "Disable Mid-Tier Quiet-Hours Acoustic Horn 02",
			"term_plinth": false,
			"phase_offset": 0.45,
		},
		{
			"index": 2,
			"zone_center": _pos(STAIR_CENTER_X, 6.10, -16.00),
			"zone_size": Vector3(STAIR_WIDTH_M - 0.20, 3.20, 6.80),
			"horn_pos": _pos(17.15, 7.15, -16.00),
			"term_id": &"l07_acoustic_box_03",
			"term_pos": _pos(15.10, 4.00, -10.50),
			"term_yaw": -90.0,
			"term_label": "Disable Mezzanine Quiet-Hours Acoustic Horn 03",
			"phase_offset": 0.90,
		},
	]

	for spec: Dictionary in zone_specs:
		var idx: int = int(spec["index"])
		var z_center: Vector3 = spec["zone_center"] as Vector3
		var z_size: Vector3 = spec["zone_size"] as Vector3
		var horn_pos: Vector3 = spec["horn_pos"] as Vector3
		var term_id: StringName = spec["term_id"] as StringName
		var term_pos: Vector3 = spec["term_pos"] as Vector3
		var term_yaw: float = float(spec["term_yaw"])
		var term_lbl: String = String(spec["term_label"])
		var phase_off: float = float(spec["phase_offset"])

		# Visual Acoustic Horn Array on East Rotunda Wall
		var horn_group: Node3D = Node3D.new()
		horn_group.name = "SonicHornEmitter_%02d" % (idx + 1)
		horn_group.position = horn_pos
		ch1_root.add_child(horn_group)

		build_slab(horn_group, "HornBackplate", Vector3(0.32, 0.0, 0.0), Vector3(0.28, 1.35, 1.85), &"brushed_steel", false)
		build_slab(horn_group, "HornCopperDriver", Vector3(0.06, 0.0, 0.0), Vector3(0.36, 0.78, 1.24), &"copper_faraday", false)
		build_slab(horn_group, "HornBaffleTop", Vector3(-0.22, 0.42, 0.0), Vector3(0.42, 0.08, 1.48), &"crimson_trim", false)
		build_slab(horn_group, "HornBaffleBot", Vector3(-0.22, -0.42, 0.0), Vector3(0.42, 0.08, 1.48), &"crimson_trim", false)

		var horn_light: OmniLight3D = OmniLight3D.new()
		horn_light.name = "SonicHornLight_%02d" % (idx + 1)
		horn_light.position = Vector3(-0.45, 0.0, 0.0)
		horn_light.light_color = Color(1.0, 0.22, 0.18, 1.0)
		horn_light.light_energy = 1.95
		horn_light.omni_range = 8.5
		horn_light.omni_attenuation = 1.35
		horn_light.shadow_enabled = false
		horn_group.add_child(horn_light)

		# Expanding translucent pulse telegraph wave mesh across stair flight
		var wave_mat: StandardMaterial3D = StandardMaterial3D.new()
		wave_mat.vertex_color_use_as_albedo = false
		wave_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wave_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		wave_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wave_mat.albedo_color = Color(1.0, 0.24, 0.16, 0.22)

		var wave_mesh_inst: MeshInstance3D = MeshInstance3D.new()
		wave_mesh_inst.name = "SonicPulseTelegraph_%02d" % (idx + 1)
		var wave_box: BoxMesh = BoxMesh.new()
		wave_box.size = Vector3(0.18, 1.65, z_size.z - 0.60)
		wave_box.material = wave_mat
		wave_mesh_inst.mesh = wave_box
		wave_mesh_inst.material_override = wave_mat
		wave_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wave_mesh_inst.position = z_center + Vector3(1.6, 0.0, 0.0)
		ch1_root.add_child(wave_mesh_inst)

		# Hazard Area3D volume
		var area: Area3D = Area3D.new()
		area.name = "SonicEnforcementZone_%02d" % (idx + 1)
		area.position = z_center
		area.collision_layer = 0
		area.collision_mask = PhysicsLayersScript.PLAYER_BODY
		area.monitoring = true
		area.monitorable = false

		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.name = "SonicZoneShape"
		var bx: BoxShape3D = BoxShape3D.new()
		bx.size = z_size
		cs.shape = bx
		area.add_child(cs)
		get_triggers_root().add_child(area)

		# Paired interactive &"acoustic_box" HackableTerminal
		var term: Node3D = spawn_hackable_terminal(&"acoustic_box", term_id, term_pos, term_yaw, term_lbl)
		_acoustic_terminals.append(term)

		if is_instance_valid(term) and term is Node:
			if term.has_signal(&"acoustic_box_neutralized"):
				_bind_l07_signal(
					term,
					&"acoustic_box_neutralized",
					Callable(self, &"_on_acoustic_box_neutralized").bind(idx)
				)
			if term.has_signal(&"terminal_hacked"):
				_bind_l07_signal(
					term,
					&"terminal_hacked",
					Callable(self, &"_on_acoustic_box_hacked").bind(idx)
				)

		_sonic_zones.append({
			"index": idx,
			"area": area,
			"terminal": term,
			"light": horn_light,
			"wave_mesh": wave_mesh_inst,
			"wave_mat": wave_mat,
			"zone_center": z_center,
			"horn_pos": horn_pos,
			"pulse_timer": phase_off,
			"flash_timer": 0.0,
			"disrupt_timer": 0.0,
			"permanently_silenced": false,
		})


# ==============================================================================
# Seam 1 -> 2: 0.00mm Partition Wall, Top Rotunda Socket (LATCH_ONCE) & Door
# ==============================================================================

func _build_seam_1_to_2() -> void:
	var seam_root: Node3D = Node3D.new()
	seam_root.name = "Seam1To2_RotundaToReading"
	get_geometry_root().add_child(seam_root)

	var seam_z: float = CH1_NORTH_Z - DEFAULT_WALL_THICKNESS_M * 0.5
	var full_span_x: float = CH1_WIDTH_M + DEFAULT_WALL_THICKNESS_M * 2.0

	# 1. Lower bulkhead sealing y = -0.50 .. +6.00 across full 36.80m width (forms 0.00mm door threshold at y = 6.00)
	build_slab(
		seam_root,
		"Seam12_LowerSpandrelThreshold",
		_pos(0.0, 2.75, seam_z),
		Vector3(full_span_x, 6.50, DEFAULT_WALL_THICKNESS_M),
		&"limestone",
		true
	)

	# 2. Flush BoilerKeyDoor partition wall spanning y = 6.00 .. 14.00 across full 36.80m width
	_rotunda_to_reading_door = mount_flush_boiler_door(
		seam_root,
		_pos(0.0, MEZZANINE_Y, seam_z),
		full_span_x,
		CH2_CEIL_Y - MEZZANINE_Y,
		0.0,
		&"l07_rotunda_to_reading_door",
		"2F HISTORIC READING ROOM · COMPANION SEAL",
		true,
		&"limestone"
	)
	if is_instance_valid(_rotunda_to_reading_door) and ("allow_quickhack_unlock" in _rotunda_to_reading_door):
		_rotunda_to_reading_door.set(&"allow_quickhack_unlock", false)

	# 3. Upper spandrel bulkhead sealing y = 14.00 .. 16.40 up to Chamber 1 ceiling top
	build_slab(
		seam_root,
		"Seam12_UpperSpandrelCap",
		_pos(0.0, 15.20, seam_z),
		Vector3(full_span_x, 2.40, DEFAULT_WALL_THICKNESS_M),
		&"limestone",
		true
	)

	# Top Rotunda Mezzanine Pedestal Socket + LATCH_ONCE Conduit (softlock-proof!)
	var socket_pos: Vector3 = _pos(4.40, MEZZANINE_Y, -23.10)
	_top_rotunda_socket = spawn_pedestal_pad(&"capacitor_socket", false, socket_pos)

	var latch_pts: PackedVector3Array = PackedVector3Array([
		socket_pos + Vector3(0.0, 0.06, 0.0),
		_pos(4.40, MEZZANINE_Y + 0.03, -25.85),
		_pos(1.65, MEZZANINE_Y + 0.03, -25.85),
		_pos(1.65, MEZZANINE_Y + 1.50, -25.96),
	])
	_rotunda_latch_conduit = spawn_conduit_line(
		latch_pts,
		[_top_rotunda_socket],
		[_rotunda_to_reading_door],
		&"LATCH_ONCE"
	)

	spawn_signboard(
		"WALC ROTUNDA · COMPANION SHIELD",
		_rotunda_latch_conduit,
		_pos(4.40, MEZZANINE_Y + 2.05, -25.88),
		0.0
	)


# ==============================================================================
# Chamber 2: 2F Historic Reading Room & Hard-Light Logic Bridge
# ==============================================================================

func _build_chamber_2_reading_room() -> void:
	# West wall rain window opening: sill_y = 3.90 above chasm floor (3.20 + 3.90 = 7.10m, 1.10m above 6.00m decks),
	# width = 14.00m, height = 4.20m (y = 7.10 .. 11.30 -> center y = 9.20m, center z = -40.40m).
	var ch2_root: Node3D = build_sealed_chamber(
		"Chamber2_HistoricReadingRoom",
		_pos(0.0, CH2_CHASM_FLOOR_Y, CH2_CENTER_Z),
		Vector3(CH2_WIDTH_M, CH2_CEIL_Y - CH2_CHASM_FLOOR_Y, CH2_LENGTH_M),
		&"concrete",
		&"limestone",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		{
			"south": true,
			"north": true,
			"west": {
				"width": 14.00,
				"height": 4.20,
				"offset": 0.0,
				"sill_y": 3.90,
				"wall_mat": &"limestone",
				"trim_mat": &"old_gold",
			},
		}
	)

	# Mount WALC Memorial Mall Storm Rain Window Vista at exact 0.00mm opening center
	_mount_reading_room_rain_window(
		ch2_root,
		_pos(-(CH2_WIDTH_M * 0.5 + DEFAULT_WALL_THICKNESS_M * 0.5), 9.20, CH2_CENTER_Z),
		Vector2(14.00, 4.20),
		Vector3(-1.0, 0.0, 0.0)
	)

	# South Reading Deck (lz = -35.90 .. -26.40, top = 6.00m) carved cleanly for Chasm Recovery Stairwell
	# Stairwell occupies lx = [8.30 .. 10.90] (width 2.60m, center 9.60), lz = [-35.90 .. -30.30] (run 5.60m).
	var deck_h: float = CH2_DECK_Y - CH2_CHASM_FLOOR_Y
	var deck_mid_y: float = CH2_CHASM_FLOOR_Y + deck_h * 0.5

	build_slab(
		ch2_root,
		"SouthReadingDeckMain",
		_pos(-1.85, deck_mid_y, -31.15),
		Vector3(20.30, deck_h, 9.50),
		&"acoustic_oak",
		true
	)
	build_slab(
		ch2_root,
		"SouthReadingDeckEastLanding",
		_pos(10.15, deck_mid_y, -28.35),
		Vector3(3.70, deck_h, 3.90),
		&"acoustic_oak",
		true
	)
	build_slab(
		ch2_root,
		"SouthReadingDeckEastWallCurb",
		_pos(11.45, deck_mid_y, -33.10),
		Vector3(1.10, deck_h, 5.60),
		&"acoustic_oak",
		true
	)

	# Chasm Pit Recovery Staircase (guaranteed zero softlock if player or cube falls into chasm!)
	build_staircase(
		"ChasmPitRecoveryStair",
		_pos(9.60, CH2_CHASM_FLOOR_Y, CHASM_SOUTH_Z),
		_pos(9.60, CH2_DECK_Y, -30.30),
		2.60,
		16,
		&"acoustic_oak",
		true
	)

	# North Reading Deck (lz = -54.40 .. -44.90, sheer 2.80m face at lz = -44.90 prevents skipping bridge)
	build_slab(
		ch2_root,
		"NorthReadingDeck",
		_pos(0.0, deck_mid_y, -49.65),
		Vector3(CH2_WIDTH_M, deck_h, 9.50),
		&"acoustic_oak",
		true
	)
	build_slab(
		ch2_root,
		"NorthChasmGoldCoping",
		_pos(0.0, CH2_DECK_Y - 0.04, CHASM_NORTH_Z + 0.04),
		Vector3(CH2_WIDTH_M, 0.08, 0.08),
		&"old_gold",
		false
	)
	build_slab(
		ch2_root,
		"SouthChasmGoldCoping",
		_pos(-1.85, CH2_DECK_Y - 0.04, CHASM_SOUTH_Z - 0.04),
		Vector3(20.30, 0.08, 0.08),
		&"old_gold",
		false
	)

	# Chasm rim guard balustrades (leaving central 3.80m bridge portal & 2.60m recovery stair open)
	_build_balustrade_span(ch2_root, "SouthChasmWestRail", _pos(-6.95, CH2_DECK_Y, CHASM_SOUTH_Z + 0.12), 10.10, 1.04)
	_build_balustrade_span(ch2_root, "SouthChasmMidRail", _pos(5.10, CH2_DECK_Y, CHASM_SOUTH_Z + 0.12), 6.40, 1.04)
	_build_balustrade_span(ch2_root, "NorthChasmWestRail", _pos(-6.95, CH2_DECK_Y, CHASM_NORTH_Z - 0.12), 10.10, 1.04)
	_build_balustrade_span(ch2_root, "NorthChasmEastRail", _pos(6.95, CH2_DECK_Y, CHASM_NORTH_Z - 0.12), 10.10, 1.04)

	# Checkpoint & Brightspace Audio Log (LOG_BS_01) & Witt Observation Booth
	register_checkpoint(&"cp_reading_room", _pos(0.0, CH2_DECK_Y + 0.05, -28.40), 0.0, Vector3(6.8, 3.2, 3.6))

	create_trigger_volume(
		"WittReadingRoomCueTrigger",
		_pos(0.0, CH2_DECK_Y + 1.50, -29.20),
		Vector3(9.0, 3.2, 4.4),
		Callable(self, &"_on_reading_room_entered"),
		true
	)

	# Prof. Witt Elevated Mezzanine Observation Booth on East Wall overlooking Reading Room & Chasm
	build_slab(
		ch2_root,
		"WittBoothCorbelLedge",
		_pos(9.10, 8.95, -31.80),
		Vector3(5.80, 0.36, 4.20),
		&"limestone",
		true
	)
	build_observation_booth(
		"WittWalcReadingBooth",
		_pos(9.10, 9.20, -31.80),
		Vector3(5.20, 3.10, 3.40),
		-125.0,
		true,
		WITT_CUE_READING_ROOM
	)

	# Heritage Oak Reading Tables, Brass Bankers' Lamps, Bookshelves & LOG_BS_01
	_build_reading_room_furniture_and_lamps(ch2_root)
	spawn_audio_log(SchemasScript.LOG_BS_01, _pos(-4.40, CH2_DECK_Y + 0.84, -33.20), 22.0)

	# Sunken Archive Chasm Shelving Props (away from recovery stair path)
	_build_sunken_chasm_archive_props(ch2_root)

	# Multi-Step Hard-Light Logic Bridge Puzzle
	_build_chamber_2_logic_bridge_puzzle(ch2_root)


func _mount_reading_room_rain_window(
	parent: Node3D,
	win_center: Vector3,
	win_size: Vector2,
	outward_normal: Vector3
) -> void:
	if ResourceLoader.exists(PATH_VISTA_BUILDER):
		var vista_res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
		if is_instance_valid(vista_res) and vista_res.has_method(&"build_rain_window_vista"):
			var built: Variant = vista_res.call(
				&"build_rain_window_vista",
				parent,
				win_center,
				win_size,
				outward_normal,
				&"walc"
			)
			if is_instance_valid(built) and built is Node:
				_enforce_shadowless_local_lights(built as Node)
				return
	# Fallback sealed safety-glass pane if dynamic builder unavailable
	build_slab(
		parent,
		"FallbackWalcRainWindowGlass",
		win_center,
		Vector3(0.16, win_size.y, win_size.x),
		&"safety_glass",
		true
	)


func _build_reading_room_furniture_and_lamps(ch2_root: Node3D) -> void:
	var table_positions: Array[Vector3] = [
		_pos(-4.80, CH2_DECK_Y, -33.40),
		_pos(4.20, CH2_DECK_Y, -32.60),
		_pos(-5.40, CH2_DECK_Y, -48.60),
		_pos(5.40, CH2_DECK_Y, -48.60),
	]

	for idx: int in range(table_positions.size()):
		var tpos: Vector3 = table_positions[idx]
		var tbl_group: Node3D = Node3D.new()
		tbl_group.name = "HeritageReadingTable_%02d" % (idx + 1)
		tbl_group.position = tpos
		ch2_root.add_child(tbl_group)

		build_slab(tbl_group, "TableTop", Vector3(0.0, 0.78, 0.0), Vector3(3.10, 0.08, 1.36), &"acoustic_oak", true)
		build_slab(tbl_group, "TablePedestalL", Vector3(-1.15, 0.37, 0.0), Vector3(0.22, 0.74, 0.96), &"acoustic_oak", true)
		build_slab(tbl_group, "TablePedestalR", Vector3(1.15, 0.37, 0.0), Vector3(0.22, 0.74, 0.96), &"acoustic_oak", true)
		build_slab(tbl_group, "TableStretcher", Vector3(0.0, 0.18, 0.0), Vector3(2.10, 0.10, 0.16), &"old_gold", false)

		# Iconic WALC Brass Bankers' Study Lamp + Shadowless Warm OmniLight3D
		for lx_off: float in [-0.82, 0.82]:
			var side_tag: String = "L" if lx_off < 0.0 else "R"
			build_slab(tbl_group, "LampBase_%s" % side_tag, Vector3(lx_off, 0.84, 0.0), Vector3(0.20, 0.04, 0.20), &"old_gold", false)
			build_slab(tbl_group, "LampStem_%s" % side_tag, Vector3(lx_off, 0.98, 0.0), Vector3(0.05, 0.26, 0.05), &"old_gold", false)
			build_slab(tbl_group, "LampShade_%s" % side_tag, Vector3(lx_off, 1.13, 0.0), Vector3(0.34, 0.10, 0.20), &"copper_faraday", false)

		var lamp_light: OmniLight3D = OmniLight3D.new()
		lamp_light.name = "BankerLampGlow_%02d" % (idx + 1)
		lamp_light.position = Vector3(0.0, 1.32, 0.0)
		lamp_light.light_color = Color(1.0, 0.84, 0.56, 1.0)
		lamp_light.light_energy = 1.25
		lamp_light.omni_range = 7.2
		lamp_light.omni_attenuation = 1.45
		lamp_light.shadow_enabled = false
		tbl_group.add_child(lamp_light)

	# Perimeter Heritage Oak Bookcases along East & North-West walls
	var shelf_positions: Array[Vector3] = [
		_pos(11.55, CH2_DECK_Y, -47.20),
		_pos(11.55, CH2_DECK_Y, -51.60),
		_pos(-11.55, CH2_DECK_Y, -51.60),
	]
	for s_idx: int in range(shelf_positions.size()):
		var spos: Vector3 = shelf_positions[s_idx]
		build_slab(
			ch2_root,
			"HeritageBookcase_%02d" % (s_idx + 1),
			spos + Vector3(0.0, 1.65, 0.0),
			Vector3(0.68, 3.30, 3.40),
			&"acoustic_oak",
			true
		)
		build_slab(
			ch2_root,
			"BookcaseCornice_%02d" % (s_idx + 1),
			spos + Vector3(0.0, 3.35, 0.0),
			Vector3(0.76, 0.10, 3.52),
			&"old_gold",
			false
		)

	# Overhead ceiling coffers & chandeliers
	for cz: float in [-31.0, -40.4, -50.0]:
		build_slab(
			ch2_root,
			"ReadingCeilingOakBeam_%d" % int(absf(cz)),
			_pos(0.0, CH2_CEIL_Y - 0.24, cz),
			Vector3(CH2_WIDTH_M - 0.80, 0.42, 0.36),
			&"acoustic_oak",
			false
		)
		spawn_chamber_light(ch2_root, _pos(0.0, CH2_CEIL_Y - 0.85, cz), Color(0.98, 0.90, 0.76), 1.85, 20.0)


func _build_sunken_chasm_archive_props(ch2_root: Node3D) -> void:
	for sx: float in [-7.50, -3.80, 4.20]:
		build_slab(
			ch2_root,
			"ChasmArchiveStack_%d" % int(sx * 10.0),
			_pos(sx, CH2_CHASM_FLOOR_Y + 0.95, CH2_CENTER_Z),
			Vector3(0.72, 1.90, 4.80),
			&"brushed_steel",
			true
		)
	spawn_chamber_light(ch2_root, _pos(-2.5, CH2_CHASM_FLOOR_Y + 1.8, CH2_CENTER_Z), Color(0.76, 0.86, 1.0), 1.15, 14.0)
	spawn_chamber_light(ch2_root, _pos(7.5, CH2_CHASM_FLOOR_Y + 1.8, -38.5), Color(1.0, 0.84, 0.56), 1.25, 12.0)


func _build_chamber_2_logic_bridge_puzzle(ch2_root: Node3D) -> void:
	# 1. Sealed &"amber_dronescreen" Cube-Pass Alcove in South-West corner (south of West Rain Window):
	# Rear backstop seals lx = [-12.00 .. -10.55] so clear interior spans lx = [-10.55 .. -8.20] (2.35m deep,
	# 100% within PlayerController's 3.50m InteractRay reach!) and lz = [-31.90 .. -28.50] (width 3.40m).
	build_slab(
		ch2_root,
		"CubeAlcoveSouthWall",
		_pos(-10.10, CH2_DECK_Y + 1.75, -28.32),
		Vector3(3.80, 3.50, 0.36),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"CubeAlcoveNorthWall",
		_pos(-10.10, CH2_DECK_Y + 1.75, -32.08),
		Vector3(3.80, 3.50, 0.36),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"CubeAlcoveBackWall",
		_pos(-11.275, CH2_DECK_Y + 1.75, -30.20),
		Vector3(1.45, 3.50, 3.40),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"CubeAlcoveCeilingCap",
		_pos(-10.00, CH2_DECK_Y + 3.68, -30.20),
		Vector3(4.00, 0.36, 4.12),
		&"acoustic_oak",
		true
	)
	build_slab(
		ch2_root,
		"CubeAlcoveFrontLintel",
		_pos(-8.20, CH2_DECK_Y + 3.35, -30.20),
		Vector3(0.32, 0.30, 3.40),
		&"old_gold",
		false
	)

	_amber_screen = spawn_phase_gate(
		&"amber_dronescreen",
		Vector3(3.40, 3.20, 0.20),
		_pos(-8.20, CH2_DECK_Y, -30.20),
		90.0,
		false
	)

	_chamber2_cap_socket = spawn_pedestal_pad(
		&"capacitor_socket",
		true,
		_pos(-9.45, CH2_DECK_Y, -30.20)
	)
	if is_instance_valid(_chamber2_cap_socket) and _chamber2_cap_socket is Node:
		if _chamber2_cap_socket.has_signal(&"pad_state_changed"):
			_bind_l07_signal(
				_chamber2_cap_socket,
				&"pad_state_changed",
				Callable(self, &"_on_chamber2_cap_socket_changed")
			)

	# Capacitor Cube Dispenser & Renewable [G] EMP Grenade Resupply Station
	_chamber2_cap_dispenser = spawn_cube_dispenser(
		&"capacitor",
		_pos(-5.80, CH2_DECK_Y + 2.85, -28.10)
	)

	build_slab(
		ch2_root,
		"EmpSupplyStationBench",
		_pos(-6.20, CH2_DECK_Y + 0.46, -27.20),
		Vector3(1.50, 0.92, 0.78),
		&"copper_faraday",
		true
	)
	spawn_signboard(
		"CAPACITOR ALCOVE · TOSS CUBE & [G] EMP THROUGH AMBER SCREEN",
		null,
		_pos(-7.95, CH2_DECK_Y + 2.15, -27.70),
		45.0
	)

	_emp_resupply_area = create_trigger_volume(
		"ReadingRoomEmpResupplyTrigger",
		_pos(-6.20, CH2_DECK_Y + 1.30, -27.80),
		Vector3(4.20, 2.80, 3.80),
		Callable(self, &"_on_reading_emp_resupply_entered"),
		false
	)

	# 2. Chasm-Rim EMP-Charged Capacitor Relay Node (&"arc_bridge") on 0.72m Limestone Plinth
	# ConduitNode &"arc_bridge" baseplate sits at local y = -0.430m -> 0.720 + 0.430 = 1.150m (0.00mm flush!)
	build_slab(
		ch2_root,
		"ChasmArcNodePlinth",
		_pos(2.85, CH2_DECK_Y + 0.36, -35.20),
		Vector3(1.06, 0.72, 0.68),
		&"limestone",
		true
	)
	build_slab(
		ch2_root,
		"ChasmArcNodePlinthTrim",
		_pos(2.85, CH2_DECK_Y + 0.70, -35.20),
		Vector3(1.12, 0.04, 0.74),
		&"old_gold",
		false
	)
	_chasm_arc_node = spawn_conduit_node(
		&"arc_bridge",
		_pos(2.85, CH2_DECK_Y + 1.15, -35.20),
		0.0,
		0.0
	)

	# 3. Walkable Horizontal 9.00m Hard-Light Bridge (0.00mm flush with South & North Reading Decks!)
	# PhaseFieldGate horizontal blocker is 0.10m thick centered at gate.position.y -> y = 5.95 puts top at 6.000m!
	_reading_bridge = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.40, 0.20, CHASM_SPAN_M),
		_pos(0.0, CH2_DECK_Y - 0.05, CH2_CENTER_Z),
		0.0,
		false
	)
	if is_instance_valid(_reading_bridge) and _reading_bridge is Node:
		if "starts_powered" in _reading_bridge:
			_reading_bridge.set(&"starts_powered", false)
		set_puzzle_target_powered(_reading_bridge, false)

	var bridge_conduit_pts: PackedVector3Array = PackedVector3Array([
		_pos(-9.45, CH2_DECK_Y + 0.05, -30.20),
		_pos(-7.20, CH2_DECK_Y + 0.03, -30.20),
		_pos(-2.20, CH2_DECK_Y + 0.03, -35.20),
		_pos(2.26, CH2_DECK_Y + 0.03, -35.20),
		_pos(2.26, CH2_DECK_Y + 0.74, -35.20),
		_pos(2.85, CH2_DECK_Y + 0.74, -35.20),
		_pos(2.85, CH2_DECK_Y + 0.74, -35.58),
		_pos(2.85, CH2_DECK_Y + 0.03, -35.58),
		_pos(1.75, CH2_DECK_Y + 0.03, -35.85),
	])
	_reading_bridge_conduit = spawn_conduit_line(
		bridge_conduit_pts,
		[_chamber2_cap_socket, _chasm_arc_node],
		[_reading_bridge],
		&"AND"
	)
	if is_instance_valid(_reading_bridge_conduit) and _reading_bridge_conduit is Node:
		if _reading_bridge_conduit.has_signal(&"conduit_power_changed"):
			_bind_l07_signal(
				_reading_bridge_conduit,
				&"conduit_power_changed",
				Callable(self, &"_on_reading_bridge_conduit_changed")
			)

	spawn_signboard(
		"ARCHIVE BRIDGE · CHARGE ALCOVE SOCKET & CHASM ARC RELAY",
		_reading_bridge_conduit,
		_pos(2.85, CH2_DECK_Y + 2.85, -35.55),
		0.0
	)


# ==============================================================================
# Seam 2 -> 3: 0.00mm Monumental Archway Partition (Reading Room -> Upper Rotunda)
# ==============================================================================

func _build_seam_2_to_3() -> void:
	var seam_root: Node3D = Node3D.new()
	seam_root.name = "Seam2To3_ReadingToUpperRotunda"
	get_geometry_root().add_child(seam_root)

	var seam_z: float = CH2_NORTH_Z - DEFAULT_WALL_THICKNESS_M * 0.5
	var full_span_x: float = CH3_WIDTH_M + DEFAULT_WALL_THICKNESS_M * 2.0

	# Lower foundation sealing y = 2.70 .. 6.00 (0.00mm flush threshold at y = 6.00m)
	build_slab(
		seam_root,
		"Seam23_LowerFoundationThreshold",
		_pos(0.0, 4.35, seam_z),
		Vector3(full_span_x, 3.30, DEFAULT_WALL_THICKNESS_M),
		&"acoustic_oak",
		true
	)

	# Monumental 3.80m x 3.50m Limestone & Old Gold Portal Archway (effortless cube escort passage)
	build_partition_wall_with_opening(
		seam_root,
		"Seam23_MonumentalArchWall",
		_pos(0.0, CH3_FLOOR_Y, seam_z),
		full_span_x,
		CH3_HEIGHT_M,
		DEFAULT_WALL_THICKNESS_M,
		0.0,
		3.80,
		3.50,
		0.0,
		0.0,
		&"limestone",
		&"old_gold"
	)

	# Ceiling cap sealing y = 14.00 .. 14.40
	build_slab(
		seam_root,
		"Seam23_CeilingCap",
		_pos(0.0, CH2_CEIL_Y + CEILING_SLAB_THICKNESS_M * 0.5, seam_z),
		Vector3(full_span_x, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)


# ==============================================================================
# Chamber 3: Upper Rotunda Sanctuary ([Q] IFF Frenzy Pack Battle & Finale)
# ==============================================================================

func _build_chamber_3_upper_rotunda() -> void:
	var ch3_root: Node3D = build_sealed_chamber(
		"Chamber3_UpperRotundaSanctuary",
		_pos(0.0, CH3_FLOOR_Y, CH3_CENTER_Z),
		Vector3(CH3_WIDTH_M, CH3_HEIGHT_M, CH3_LENGTH_M),
		&"terrazzo",
		&"limestone",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		{
			"south": true,
			"north": true,
		}
	)

	var outer_w: float = CH3_WIDTH_M + DEFAULT_WALL_THICKNESS_M * 2.0
	var exit_wall_z: float = CH3_NORTH_Z - DEFAULT_WALL_THICKNESS_M * 0.5

	# Seal North Exit Airlock 0.40m portal throat floor & ceiling slabs at 0.00mm
	build_slab(
		ch3_root,
		"NorthExitThresholdFloor",
		_pos(0.0, CH3_FLOOR_Y - FLOOR_SLAB_THICKNESS_M * 0.5, exit_wall_z),
		Vector3(outer_w, FLOOR_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"terrazzo",
		true
	)
	build_slab(
		ch3_root,
		"NorthExitCeilingCap",
		_pos(0.0, CH3_FLOOR_Y + CH3_HEIGHT_M + CEILING_SLAB_THICKNESS_M * 0.5, exit_wall_z),
		Vector3(outer_w, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)

	_exit_airlock = mount_flush_airlock_elevator(
		ch3_root,
		_pos(0.0, CH3_FLOOR_Y, exit_wall_z),
		outer_w,
		CH3_HEIGHT_M,
		0.0,
		&"L08",
		false,
		&"limestone"
	)

	register_checkpoint(&"cp_upper_rotunda", _pos(0.0, CH3_FLOOR_Y + 0.05, -57.20), 0.0, Vector3(6.8, 3.2, 3.6))

	create_trigger_volume(
		"UpperRotundaEntryTrigger",
		_pos(0.0, CH3_FLOOR_Y + 1.50, -58.00),
		Vector3(9.0, 3.2, 4.2),
		Callable(self, &"_on_upper_rotunda_entered"),
		true
	)

	# Protected Companion Cube Cradle Alcove near entry (so player can safely park Companion Cube during combat)
	build_slab(
		ch3_root,
		"SanctuaryCradleBaffleNorth",
		_pos(-6.40, CH3_FLOOR_Y + 1.15, -59.80),
		Vector3(2.80, 2.30, 0.34),
		&"limestone",
		true
	)
	build_slab(
		ch3_root,
		"SanctuaryCradleBaffleEast",
		_pos(-4.85, CH3_FLOOR_Y + 1.15, -57.60),
		Vector3(0.34, 2.30, 1.80),
		&"acoustic_oak",
		true
	)
	build_slab(
		ch3_root,
		"SanctuaryCradleInlay",
		_pos(-6.40, CH3_FLOOR_Y + 0.015, -58.30),
		Vector3(1.60, 0.025, 1.60),
		&"old_gold",
		false
	)
	spawn_signboard(
		"COMPANION CRADLE · CAST [Q] IFF FRENZY ON PATROL PACK",
		null,
		_pos(-6.40, CH3_FLOOR_Y + 1.85, -59.55),
		0.0
	)

	# Collegiate Study Carrel Tactical Cover Banks with clear sightlines onto the central patrol cluster
	var cover_specs: Array[Vector3] = [
		_pos(-3.80, CH3_FLOOR_Y, -62.20),
		_pos(3.80, CH3_FLOOR_Y, -62.20),
		_pos(-6.80, CH3_FLOOR_Y, -68.80),
		_pos(6.80, CH3_FLOOR_Y, -68.80),
	]
	for c_idx: int in range(cover_specs.size()):
		var cpos: Vector3 = cover_specs[c_idx]
		build_slab(
			ch3_root,
			"StudyCarrelCover_%02d" % (c_idx + 1),
			cpos + Vector3(0.0, 0.58, 0.0),
			Vector3(2.80, 1.16, 0.72),
			&"acoustic_oak",
			true
		)
		build_slab(
			ch3_root,
			"StudyCarrelCap_%02d" % (c_idx + 1),
			cpos + Vector3(0.0, 1.19, 0.0),
			Vector3(2.88, 0.06, 0.78),
			&"old_gold",
			false
		)

	# Upper Rotunda Architectural Columns, Purdue Brick Panels & Chandelier Lighting
	for pz: float in [-60.0, -68.8, -77.6]:
		for side: float in [-1.0, 1.0]:
			var wx: float = side * (CH3_WIDTH_M * 0.5 - 0.28)
			build_slab(
				ch3_root,
				"UpperPilaster_%s_%d" % [("W" if side < 0.0 else "E"), int(absf(pz))],
				_pos(wx, CH3_FLOOR_Y + CH3_HEIGHT_M * 0.5, pz),
				Vector3(0.56, CH3_HEIGHT_M, 0.84),
				&"limestone",
				true
			)
	build_slab(
		ch3_root,
		"UpperSanctuaryCenterMedallion",
		_pos(0.0, CH3_FLOOR_Y + 0.012, -69.60),
		Vector3(6.20, 0.020, 6.20),
		&"georgian_marble",
		false
	)
	spawn_chamber_light(ch3_root, _pos(0.0, CH3_FLOOR_Y + 6.90, -62.00), Color(0.98, 0.91, 0.78), 1.80, 20.0)
	spawn_chamber_light(ch3_root, _pos(0.0, CH3_FLOOR_Y + 6.90, -70.00), Color(1.0, 0.88, 0.72), 2.10, 22.0)
	spawn_chamber_light(ch3_root, _pos(0.0, CH3_FLOOR_Y + 6.90, -78.50), Color(1.0, 0.92, 0.78), 1.85, 20.0)

	# Tightly Grouped 5-Unit [Q] IFF Frenzy Security Patrol (~2.5m - 3.2m cluster)
	var patrol_specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_BOILER_HOUND,
			"pos": _pos(0.0, CH3_FLOOR_Y + 0.05, -69.60),
			"yaw_deg": 0.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": _pos(-2.35, CH3_FLOOR_Y + 0.05, -68.45),
			"yaw_deg": 18.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": _pos(2.35, CH3_FLOOR_Y + 0.05, -68.45),
			"yaw_deg": -18.0,
		},
		{
			"type": SchemasScript.ENEMY_STAR_STALKER,
			"pos": _pos(0.0, CH3_FLOOR_Y + 0.05, -72.15),
			"yaw_deg": 0.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": _pos(1.55, CH3_FLOOR_Y + 1.85, -70.75),
			"yaw_deg": -12.0,
		},
	]
	spawn_enemy_wave(
		WAVE_QUIET_ENFORCERS,
		patrol_specs,
		Callable(self, &"_on_quiet_enforcers_wave_cleared")
	)

	# Honor Socket Pedestal + Conduit + Signboard near North Exit Airlock
	var honor_pos: Vector3 = _pos(4.40, CH3_FLOOR_Y, -78.40)
	_honor_socket = spawn_pedestal_pad(&"capacitor_socket", false, honor_pos)
	if is_instance_valid(_honor_socket) and _honor_socket is Node:
		if _honor_socket.has_signal(&"pad_state_changed"):
			_bind_l07_signal(
				_honor_socket,
				&"pad_state_changed",
				Callable(self, &"_on_honor_socket_state_changed")
			)

	var honor_pts: PackedVector3Array = PackedVector3Array([
		honor_pos + Vector3(0.0, 0.05, 0.0),
		_pos(4.40, CH3_FLOOR_Y + 0.03, -82.40),
		_pos(1.60, CH3_FLOOR_Y + 0.03, -82.40),
		_pos(1.60, CH3_FLOOR_Y + 1.40, -82.72),
	])
	# Visual conduit bound to Honor Signboard; _exit_airlock unlocks ONLY when BOTH wave cleared & Companion seated!
	_honor_conduit = spawn_conduit_line(
		honor_pts,
		[_honor_socket],
		[],
		&"AND"
	)

	spawn_signboard(
		"HONOR SOCKET · COMPANION ESCORT",
		_honor_conduit,
		_pos(4.40, CH3_FLOOR_Y + 2.05, -82.55),
		0.0
	)


func _connect_l07_event_listeners() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node:
		if bus.has_signal(&"hack_executed"):
			_bind_l07_signal(bus, &"hack_executed", Callable(self, &"_on_event_bus_hack_executed"))


# ==============================================================================
# Physics Loop: Sonic Enforcement Pulses, Anti-Trap & Latched Bridge Safeguards
# ==============================================================================

func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if _sonic_pa_cooldown > 0.0:
		_sonic_pa_cooldown = maxf(0.0, _sonic_pa_cooldown - delta)
	if _emp_resupply_cooldown > 0.0:
		_emp_resupply_cooldown = maxf(0.0, _emp_resupply_cooldown - delta)

	_step_sonic_enforcement_zones(delta)
	_step_reading_room_safeguards()

	if not _finale_unlocked and _wave_quiet_enforcers_cleared:
		_evaluate_finale_unlock()


func _step_sonic_enforcement_zones(delta: float) -> void:
	for zone: Dictionary in _sonic_zones:
		var disrupt_rem: float = float(zone.get("disrupt_timer", 0.0))
		if disrupt_rem > 0.0:
			disrupt_rem = maxf(0.0, disrupt_rem - delta)
			zone["disrupt_timer"] = disrupt_rem

		var active: bool = _is_sonic_zone_active(zone)
		var light_var: Variant = zone.get("light", null)
		var wave_var: Variant = zone.get("wave_mesh", null)
		var mat_var: Variant = zone.get("wave_mat", null)

		if not active:
			if is_instance_valid(light_var) and light_var is OmniLight3D:
				var inactive_light: OmniLight3D = light_var as OmniLight3D
				inactive_light.light_color = Color(0.95, 0.74, 0.22, 1.0)
				inactive_light.light_energy = 0.45
			if is_instance_valid(wave_var) and wave_var is MeshInstance3D:
				(wave_var as MeshInstance3D).visible = false
			continue

		var flash_rem: float = float(zone.get("flash_timer", 0.0))
		if flash_rem > 0.0:
			flash_rem = maxf(0.0, flash_rem - delta)
			zone["flash_timer"] = flash_rem

		var timer_val: float = float(zone.get("pulse_timer", 0.0)) + delta
		if timer_val >= SONIC_PULSE_INTERVAL_SEC:
			timer_val = fmod(timer_val, SONIC_PULSE_INTERVAL_SEC)
			zone["flash_timer"] = 0.36
			_fire_sonic_zone_pulse(zone)
		zone["pulse_timer"] = timer_val

		# Update telegraph visuals
		var z_center: Vector3 = zone.get("zone_center", Vector3.ZERO) as Vector3
		if is_instance_valid(light_var) and light_var is OmniLight3D:
			var active_light: OmniLight3D = light_var as OmniLight3D
			active_light.light_color = Color(1.0, 0.18, 0.14, 1.0)
			active_light.light_energy = 2.85 if flash_rem > 0.0 else 1.35

		if is_instance_valid(wave_var) and wave_var is MeshInstance3D:
			var w_mesh: MeshInstance3D = wave_var as MeshInstance3D
			w_mesh.visible = true
			var sweep_t: float = clampf(1.0 - (flash_rem / 0.36), 0.0, 1.0) if flash_rem > 0.0 else 0.0
			var x_sweep: float = lerpf(2.1, -2.1, sweep_t)
			w_mesh.position = z_center + Vector3(x_sweep, 0.0, 0.0)
			if is_instance_valid(mat_var) and mat_var is StandardMaterial3D:
				var w_mat: StandardMaterial3D = mat_var as StandardMaterial3D
				var alpha: float = lerpf(0.42, 0.08, sweep_t) if flash_rem > 0.0 else 0.10
				w_mat.albedo_color = Color(1.0, 0.22, 0.16, alpha)


func _is_sonic_zone_active(zone: Dictionary) -> bool:
	if bool(zone.get("permanently_silenced", false)):
		return false
	if float(zone.get("disrupt_timer", 0.0)) > 0.0:
		return false
	var term_var: Variant = zone.get("terminal", null)
	if is_instance_valid(term_var) and term_var is Node:
		var term_node: Node = term_var as Node
		if ("is_disabled" in term_node) and bool(term_node.get(&"is_disabled")):
			return false
		if ("is_destroyed" in term_node) and bool(term_node.get(&"is_destroyed")):
			return false
	var area_var: Variant = zone.get("area", null)
	if not (is_instance_valid(area_var) and area_var is Area3D):
		return false
	return (area_var as Area3D).monitoring


func _fire_sonic_zone_pulse(zone: Dictionary) -> void:
	var area_var: Variant = zone.get("area", null)
	if not (is_instance_valid(area_var) and area_var is Area3D):
		return
	var area: Area3D = area_var as Area3D
	if not area.is_inside_tree() or not area.monitoring:
		return

	var horn_pos: Vector3 = zone.get("horn_pos", area.global_position) as Vector3
	var emitter_world: Vector3 = to_global(horn_pos) if is_inside_tree() else horn_pos

	for body: Node3D in area.get_overlapping_bodies():
		if not _is_player_or_player_vehicle(body):
			continue
		if _is_player_sonic_shielded(body):
			if not _sonic_shield_praised:
				_sonic_shield_praised = true
				broadcast_witt_line(
					SchemasScript.WITT_CUE_M03_WALC_STEALTH,
					"Beautifully attenuated! That Companion Cube's copper Faraday weave shunts all 110 decibels straight to ground.",
					6.0
				)
			continue

		_apply_sonic_deterrent_to_player(body, emitter_world)


## Exact 4-way Faraday Dome Shielding Check required by L07 specification.
func _is_player_sonic_shielded(player: Node3D) -> bool:
	if not (is_instance_valid(player) and player is Node3D):
		return false

	# 1. Method check: is_faraday_shielded()
	if player.has_method(&"is_faraday_shielded") and bool(player.call(&"is_faraday_shielded")):
		return true

	# 2. Metadata check: &"faraday_shielded"
	if player.has_meta(&"faraday_shielded") and bool(player.get_meta(&"faraday_shielded")):
		return true

	# 3. Carried prop check: get_carried_prop() == _companion_cube or companion_boiler variant
	if player.has_method(&"get_carried_prop"):
		var carried_var: Variant = player.call(&"get_carried_prop")
		if is_instance_valid(carried_var) and carried_var is Node3D:
			var carried_node: Node3D = carried_var as Node3D
			if is_instance_valid(_companion_cube) and carried_node == _companion_cube:
				return true
			if ("cube_variant" in carried_node) and StringName(str(carried_node.get(&"cube_variant"))) == &"companion_boiler":
				return true

	# 4. World/local proximity check within 3.18m (2.80m Faraday dome + 0.38m player capsule radius)
	if is_instance_valid(_companion_cube) and _companion_cube is Node3D:
		var p_pos: Vector3 = player.global_position if player.is_inside_tree() else player.position
		var c_pos: Vector3 = _companion_cube.global_position if _companion_cube.is_inside_tree() else _companion_cube.position
		if p_pos.is_finite() and c_pos.is_finite() and p_pos.distance_to(c_pos) <= COMPANION_SHIELD_RADIUS_M:
			return true

	return false


func _apply_sonic_deterrent_to_player(player: Node3D, emitter_world_pos: Vector3) -> void:
	if not (is_instance_valid(player) and player is Node3D):
		return

	# Down-stair (+Z in stage space) acoustic knockback impulse
	var down_stair_dir: Vector3 = Vector3(0.0, 0.0, 1.0)
	if is_inside_tree():
		down_stair_dir = (global_transform.basis * Vector3(0.0, 0.0, 1.0)).normalized()
	if is_instance_valid(player) and player is CharacterBody3D:
		var cb: CharacterBody3D = player as CharacterBody3D
		var next_vel: Vector3 = down_stair_dir * SONIC_KNOCKBACK_SPEED_MPS + Vector3(0.0, SONIC_KNOCKBACK_UP_MPS, 0.0)
		if next_vel.is_finite():
			cb.velocity = next_vel

	# Synced HP/Armor damage via PlayerController.apply_damage or direct GameState fallback
	if player.has_method(&"apply_damage"):
		player.call(&"apply_damage", SONIC_PULSE_DAMAGE, emitter_world_pos, self, &"sonic", false)
	else:
		var gs: Node = _get_autoload(&"GameState")
		if is_instance_valid(gs) and gs is Node and gs.has_method(&"apply_player_damage"):
			gs.call(&"apply_player_damage", SONIC_PULSE_DAMAGE, emitter_world_pos, true)

	if _sonic_pa_cooldown <= 0.0:
		_sonic_pa_cooldown = 7.5
		broadcast_aurelius_pa(
			"QUIET HOURS VIOLATION · 110 DB ACOUSTIC DETERRENT ENGAGED · CARRY FARADAY SHIELDING OR SILENCE RELAY",
			5.5,
			2
		)


func _step_reading_room_safeguards() -> void:
	# 1. Latch _reading_bridge permanently once energized so carrying Companion Cube across never drops!
	if _bridge_latched:
		if is_instance_valid(_reading_bridge) and _reading_bridge is Node3D:
			var bridge_on: bool = false
			if _reading_bridge.has_method(&"is_powered"):
				bridge_on = bool(_reading_bridge.call(&"is_powered"))
			if not bridge_on:
				set_puzzle_target_powered(_reading_bridge, true)
	else:
		var sock_on: bool = (
			is_instance_valid(_chamber2_cap_socket)
			and _chamber2_cap_socket is Node
			and _chamber2_cap_socket.has_method(&"is_powered")
			and bool(_chamber2_cap_socket.call(&"is_powered"))
		)
		var arc_on: bool = (
			is_instance_valid(_chasm_arc_node)
			and _chasm_arc_node is Node
			and _chasm_arc_node.has_method(&"is_powered")
			and bool(_chasm_arc_node.call(&"is_powered"))
		)
		if sock_on and arc_on:
			_latch_reading_room_bridge()

	# 2. Power down _amber_screen once _chamber2_cap_socket activates
	if (
		is_instance_valid(_chamber2_cap_socket)
		and _chamber2_cap_socket is Node
		and _chamber2_cap_socket.has_method(&"is_powered")
		and bool(_chamber2_cap_socket.call(&"is_powered"))
	):
		if is_instance_valid(_amber_screen) and _amber_screen is Node3D:
			if _is_phase_gate_blocking(_amber_screen):
				set_puzzle_target_powered(_amber_screen, false)

	# 3. Anti-trap safeguard: if _companion_cube is punted inside the amber_dronescreen alcove while screen is active,
	#    immediately return _companion_cube outside onto the South Reading Deck so it is never trapped!
	if (
		is_instance_valid(_amber_screen)
		and _amber_screen is Node3D
		and _is_phase_gate_blocking(_amber_screen)
	):
		if is_instance_valid(_companion_cube) and _companion_cube is Node3D:
			var c_world: Vector3 = _companion_cube.global_position if _companion_cube.is_inside_tree() else _companion_cube.position
			var c_loc: Vector3 = _to_local_rotunda(c_world)
			if (
				c_loc.x < -8.30
				and c_loc.x > -12.30
				and c_loc.z > -32.25
				and c_loc.z < -28.15
				and c_loc.y >= CH2_DECK_Y - 0.50
				and c_loc.y <= CH2_DECK_Y + 3.60
			):
				_reposition_cube_safely(_companion_cube, _pos(-6.40, CH2_DECK_Y + 0.52, -30.20))

		# 3b. Alcove capture assist: ensure any uncarried &"capacitor" cube tossed into the alcove settles
		#     cleanly onto _chamber2_cap_socket (-9.45, CH2_DECK_Y, -30.20) with zero corner dead zones.
		if is_inside_tree() and get_tree() != null:
			for node: Node in get_tree().get_nodes_in_group(&"faraday_cubes"):
				if not (is_instance_valid(node) and node is RigidBody3D):
					continue
				var cap_rb: RigidBody3D = node as RigidBody3D
				if is_instance_valid(_companion_cube) and cap_rb == _companion_cube:
					continue
				var variant_id: StringName = StringName(str(cap_rb.get(&"cube_variant"))) if ("cube_variant" in cap_rb) else &""
				if variant_id != &"capacitor":
					continue
				if cap_rb.has_method(&"is_carried") and bool(cap_rb.call(&"is_carried")):
					continue
				var cap_loc: Vector3 = _to_local_rotunda(cap_rb.global_position)
				if (
					cap_loc.x >= -12.00
					and cap_loc.x <= -8.35
					and cap_loc.z >= -31.90
					and cap_loc.z <= -28.50
					and cap_loc.y >= CH2_DECK_Y - 0.20
					and cap_loc.y <= CH2_DECK_Y + 1.60
				):
					var horiz_off: float = Vector2(cap_loc.x - (-9.45), cap_loc.z - (-30.20)).length()
					if horiz_off > 0.50 and cap_rb.linear_velocity.length() < 1.20:
						_reposition_cube_safely(cap_rb, _pos(-9.45, CH2_DECK_Y + 0.44, -30.20))

	# 4. Renewable EMP grenade resupply while standing in the Reading Room EMP Supply zone
	if _emp_resupply_cooldown <= 0.0 and is_instance_valid(_emp_resupply_area) and _emp_resupply_area is Area3D:
		if _emp_resupply_area.is_inside_tree() and _emp_resupply_area.monitoring:
			for ov: Node3D in _emp_resupply_area.get_overlapping_bodies():
				if _is_player_or_player_vehicle(ov):
					_top_up_emp_grenades(false)
					_emp_resupply_cooldown = 1.5
					break


func _is_phase_gate_blocking(gate: Node3D) -> bool:
	if not (is_instance_valid(gate) and gate is Node3D):
		return false
	if gate.has_method(&"is_field_active"):
		return bool(gate.call(&"is_field_active"))
	if gate.has_method(&"is_powered"):
		return bool(gate.call(&"is_powered"))
	return false


# ==============================================================================
# Puzzle, Terminal, Workbench & Combat Callbacks
# ==============================================================================

func _on_stage_conduit_power_changed(
	conduit_id: StringName,
	is_powered: bool,
	bound_conduit: Node
) -> void:
	if is_instance_valid(_reading_bridge_conduit) and bound_conduit == _reading_bridge_conduit:
		if is_powered:
			_bridge_latched = true
		elif _bridge_latched:
			set_puzzle_target_powered(_reading_bridge, true)
			return
	super._on_stage_conduit_power_changed(conduit_id, is_powered, bound_conduit)


func _on_cyberdeck_workbench_approached(_body: Node3D = null) -> void:
	_grant_iff_frenzy_and_emp_loadout(true)


func _on_workbench_interacted(_actor: Variant = null) -> void:
	_grant_iff_frenzy_and_emp_loadout(true)


func _grant_iff_frenzy_and_emp_loadout(announce: bool) -> void:
	var first_claim: bool = not _iff_frenzy_bench_claimed
	_iff_frenzy_bench_claimed = true

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_quickhack"):
			gs.call(&"unlock_quickhack", SchemasScript.HACK_IFF_FRENZY)
		var cur_hack: StringName = StringName(str(gs.get(&"active_quickhack_id"))) if ("active_quickhack_id" in gs) else &""
		if (cur_hack == &"" or first_claim) and gs.has_method(&"set_active_quickhack"):
			gs.call(&"set_active_quickhack", SchemasScript.HACK_IFF_FRENZY)
		if "active_grenade_id" in gs:
			gs.set(&"active_grenade_id", SchemasScript.GRENADE_EMP)
		if "max_grenade_count" in gs:
			var cur_max: int = int(gs.get(&"max_grenade_count"))
			if cur_max < 4:
				gs.set(&"max_grenade_count", 4)
		if "grenade_count" in gs:
			var cur_cnt: int = int(gs.get(&"grenade_count"))
			if cur_cnt < 4:
				gs.set(&"grenade_count", 4)
		if gs.has_method(&"restore_cyber_ram"):
			gs.call(&"restore_cyber_ram", 8.0)

	if announce and first_claim:
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M03_WALC_STEALTH,
			"IFF Frenzy daemon flashed to your CyberDeck, Maya! Now grab that Companion Boiler Cube — its 2.8-meter Faraday dome blocks the 110 dB stair horns!",
			6.5
		)
		update_stage_objective(
			"ESCORT COMPANION BOILER CUBE UP THE 30M GRAND STAIR · SEAT ON MEZZANINE SOCKET",
			_pos(4.40, MEZZANINE_Y + 0.5, -23.10)
		)


func _top_up_emp_grenades(announce: bool) -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not (is_instance_valid(gs) and gs is Node):
		return
	var refilled: bool = false
	if "active_grenade_id" in gs:
		if StringName(str(gs.get(&"active_grenade_id"))) != SchemasScript.GRENADE_EMP:
			gs.set(&"active_grenade_id", SchemasScript.GRENADE_EMP)
			refilled = true
	if "max_grenade_count" in gs and int(gs.get(&"max_grenade_count")) < 4:
		gs.set(&"max_grenade_count", 4)
	if "grenade_count" in gs:
		var cnt: int = int(gs.get(&"grenade_count"))
		if cnt < 4:
			gs.set(&"grenade_count", 4)
			refilled = true
	if announce and refilled:
		broadcast_ally_radio(
			"ECE SUPPLY RACK",
			"[G] EMP GRENADES RESTOCKED TO 4 · TOSS CAPACITOR CUBE & EMP THROUGH AMBER DRONESCREEN",
			4.5
		)


func _on_reading_emp_resupply_entered(_body: Node3D = null) -> void:
	_top_up_emp_grenades(true)


func _on_acoustic_box_neutralized(_terminal_id: StringName, _stealth: bool, zone_index: int) -> void:
	if zone_index < 0 or zone_index >= _sonic_zones.size():
		return
	var zone: Dictionary = _sonic_zones[zone_index]
	zone["permanently_silenced"] = true
	_sonic_zones[zone_index] = zone
	var area_var: Variant = zone.get("area", null)
	if is_instance_valid(area_var) and area_var is Area3D:
		(area_var as Area3D).set_deferred(&"monitoring", false)


func _on_acoustic_box_hacked(
	_terminal_id: StringName,
	_terminal_type: StringName,
	_hack_id: StringName,
	zone_index: int
) -> void:
	if zone_index < 0 or zone_index >= _sonic_zones.size():
		return
	var zone: Dictionary = _sonic_zones[zone_index]
	zone["disrupt_timer"] = maxf(float(zone.get("disrupt_timer", 0.0)), SONIC_HACK_SILENCE_SEC)
	var term_var: Variant = zone.get("terminal", null)
	if is_instance_valid(term_var) and term_var is Node:
		var tnode: Node = term_var as Node
		if ("is_disabled" in tnode) and bool(tnode.get(&"is_disabled")):
			zone["permanently_silenced"] = true
	_sonic_zones[zone_index] = zone


func trigger_witt_cue(cue_id: StringName) -> void:
	var advisor: Node = _get_autoload(&"ProfessorWittAdvisor")
	if is_instance_valid(advisor) and advisor is Node and advisor.has_method(&"play_cue"):
		advisor.call(&"play_cue", cue_id)
	broadcast_witt_line(
		cue_id,
		"Mind the 9-meter archive chasm, Maya! Slide a Capacitor Cube through that amber dronescreen, zap it and the rim relay with [G] EMP, then carry your Companion Cube across!",
		7.0
	)


func _on_reading_room_entered(_body: Node3D = null) -> void:
	if not _witt_reading_cue_fired:
		_witt_reading_cue_fired = true
		trigger_witt_cue(WITT_CUE_READING_ROOM)
	_top_up_emp_grenades(false)
	update_stage_objective(
		"ENERGIZE ALCOVE CAPACITOR SOCKET & CHASM ARC NODE · ESCORT COMPANION CUBE ACROSS",
		_pos(0.0, CH2_DECK_Y + 0.5, CH2_CENTER_Z)
	)


func _on_chamber2_cap_socket_changed(_pad_id: StringName, is_active: bool) -> void:
	if is_active:
		if is_instance_valid(_amber_screen) and _amber_screen is Node3D:
			set_puzzle_target_powered(_amber_screen, false)


func _on_reading_bridge_conduit_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if is_powered:
		_latch_reading_room_bridge()
	elif _bridge_latched and is_instance_valid(_reading_bridge) and _reading_bridge is Node3D:
		set_puzzle_target_powered(_reading_bridge, true)


func _latch_reading_room_bridge() -> void:
	var was_latched: bool = _bridge_latched
	_bridge_latched = true
	if is_instance_valid(_chamber2_cap_socket) and _chamber2_cap_socket is Node:
		if "energizes_resting_cube" in _chamber2_cap_socket:
			_chamber2_cap_socket.set(&"energizes_resting_cube", true)
	if is_instance_valid(_amber_screen) and _amber_screen is Node3D:
		set_puzzle_target_powered(_amber_screen, false)
	if is_instance_valid(_reading_bridge) and _reading_bridge is Node3D:
		set_puzzle_target_powered(_reading_bridge, true)
	if not was_latched:
		broadcast_witt_line(
			WITT_CUE_READING_ROOM,
			"Hard-light bridge latched solid! Pick up your Companion Boiler Cube and head north into the Upper Rotunda!",
			5.5
		)
		update_stage_objective(
			"CARRY COMPANION CUBE ACROSS HARD-LIGHT BRIDGE INTO UPPER ROTUNDA",
			_pos(0.0, CH3_FLOOR_Y + 0.5, -57.20)
		)


func _on_upper_rotunda_entered(_body: Node3D = null) -> void:
	_grant_iff_frenzy_and_emp_loadout(false)
	broadcast_aurelius_pa(
		"QUIET HOURS SECURITY PATROL · UNIT SEVEN DEPLOYED · UNAUTHORIZED STUDY COLLABORATION WILL BE TERMINATED",
		6.5,
		2
	)
	update_stage_objective(
		"CAST [Q] IFF FRENZY ON SECURITY PACK · SEAT COMPANION CUBE ON HONOR SOCKET",
		_pos(0.0, CH3_FLOOR_Y + 1.0, -69.60)
	)


func _on_event_bus_hack_executed(_target_node: Variant, hack_id: StringName, _ram_cost: float = 0.0) -> void:
	if hack_id != SchemasScript.HACK_IFF_FRENZY or _frenzy_pa_fired:
		return
	_frenzy_pa_fired = true
	broadcast_aurelius_pa(
		"DISCIPLINARY CITATION · SECURITY UNIT SEVEN · STOP FIRING HEAVY ORDNANCE AT YOUR OWN SQUADMATES · THIS IS A QUIET FLOOR",
		7.0,
		2
	)


func _on_quiet_enforcers_wave_cleared() -> void:
	_wave_quiet_enforcers_cleared = true
	if not _is_companion_seated_on_honor_socket():
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M03_WALC_STEALTH,
			"Patrol neutralized! Now seat your Companion Boiler Cube onto the Honor Socket beside the north airlock!",
			5.5
		)
		update_stage_objective(
			"SEAT COMPANION BOILER CUBE ON HONOR SOCKET TO UNLOCK L08 AIRLOCK",
			_pos(4.40, CH3_FLOOR_Y + 0.5, -78.40)
		)
	_evaluate_finale_unlock()


func _on_honor_socket_state_changed(_pad_id: StringName, _is_active: bool) -> void:
	_evaluate_finale_unlock()


func _is_companion_seated_on_honor_socket() -> bool:
	if not (is_instance_valid(_honor_socket) and _honor_socket is Node3D):
		return false

	var pad_powered: bool = false
	if _honor_socket.has_method(&"is_powered"):
		pad_powered = bool(_honor_socket.call(&"is_powered"))
	elif _honor_socket.has_method(&"is_active"):
		pad_powered = bool(_honor_socket.call(&"is_active"))

	if _honor_socket.has_method(&"get_occupying_cube"):
		var occ_var: Variant = _honor_socket.call(&"get_occupying_cube")
		if is_instance_valid(occ_var) and occ_var is Node3D:
			var occ_node: Node3D = occ_var as Node3D
			if is_instance_valid(_companion_cube) and occ_node == _companion_cube:
				return true
			if ("cube_variant" in occ_node) and StringName(str(occ_node.get(&"cube_variant"))) == &"companion_boiler":
				return true

	if is_instance_valid(_companion_cube) and _companion_cube is Node3D:
		var c_pos: Vector3 = _companion_cube.global_position if _companion_cube.is_inside_tree() else _companion_cube.position
		var s_pos: Vector3 = _honor_socket.global_position if _honor_socket.is_inside_tree() else _honor_socket.position
		var carried: bool = (
			_companion_cube.has_method(&"is_carried")
			and bool(_companion_cube.call(&"is_carried"))
		)
		if not carried and c_pos.is_finite() and s_pos.is_finite():
			var horiz_dist: float = Vector2(c_pos.x - s_pos.x, c_pos.z - s_pos.z).length()
			if horiz_dist <= 1.25 and absf(c_pos.y - s_pos.y) <= 1.35:
				return true

	return pad_powered and not (is_instance_valid(_companion_cube) and _companion_cube is Node3D)


func _evaluate_finale_unlock() -> void:
	if _finale_unlocked:
		return
	if not _wave_quiet_enforcers_cleared:
		return
	if not _is_companion_seated_on_honor_socket():
		return

	_finale_unlocked = true
	if is_instance_valid(_exit_airlock) and _exit_airlock is Node3D:
		set_puzzle_target_powered(_exit_airlock, true)

	update_stage_objective(
		"ENTER UNLOCKED NORTH AIRLOCK ELEVATOR · PROCEED TO L08",
		_pos(0.0, CH3_FLOOR_Y + 1.2, CH3_NORTH_Z)
	)

	if not _cutscene_cs07_triggered:
		_cutscene_cs07_triggered = true
		trigger_stage_cutscene(CUTSCENE_WALC_COMPANION)


# ==============================================================================
# Checkpoint Companion Recovery & Automated Test Solver
# ==============================================================================

func on_checkpoint_restored(checkpoint_id: StringName, player: Node3D) -> void:
	ensure_stage_built()

	if not (is_instance_valid(_companion_cube) and _companion_cube is Node3D):
		_companion_cube = spawn_faraday_cube(&"companion_boiler", _pos(0.0, 0.44, 0.0))

	var target_stage_pos: Vector3 = _pos(1.60, 0.48, 13.40)
	var needs_recovery: bool = false
	var cube_world: Vector3 = _companion_cube.global_position if _companion_cube.is_inside_tree() else _companion_cube.position
	var cube_loc: Vector3 = _to_local_rotunda(cube_world)

	match checkpoint_id:
		&"cp_reading_room":
			if is_instance_valid(_rotunda_to_reading_door) and _rotunda_to_reading_door is Node3D:
				set_puzzle_target_powered(_rotunda_to_reading_door, true)
			target_stage_pos = _pos(1.85, CH2_DECK_Y + 0.50, -28.40)
			if cube_loc.z > CH2_SOUTH_Z + 0.80 or cube_loc.y < CH2_CHASM_FLOOR_Y - 0.50 or cube_loc.z < CH2_NORTH_Z - 1.00:
				needs_recovery = true
		&"cp_upper_rotunda":
			if is_instance_valid(_rotunda_to_reading_door) and _rotunda_to_reading_door is Node3D:
				set_puzzle_target_powered(_rotunda_to_reading_door, true)
			_latch_reading_room_bridge()
			_grant_iff_frenzy_and_emp_loadout(false)
			target_stage_pos = _pos(-6.40, CH3_FLOOR_Y + 0.50, -58.30)
			if cube_loc.z > CH3_SOUTH_Z + 0.80 or cube_loc.y < CH3_FLOOR_Y - 0.50:
				needs_recovery = true
		_:
			target_stage_pos = _pos(0.0, 0.48, 0.0)
			if cube_loc.y < -0.50 or cube_loc.distance_to(Vector3.ZERO) > 26.0:
				needs_recovery = true

	if needs_recovery:
		if is_instance_valid(player) and player is Node3D:
			if player.has_method(&"get_carried_prop"):
				var held_var: Variant = player.call(&"get_carried_prop")
				if is_instance_valid(held_var) and held_var == _companion_cube and player.has_method(&"drop_prop"):
					player.call(&"drop_prop", 0.0)
		_reposition_cube_safely(_companion_cube, target_stage_pos)


func _reposition_cube_safely(cube: Node3D, stage_local_pos: Vector3) -> void:
	if not (is_instance_valid(cube) and cube is Node3D):
		return

	if is_inside_tree() and get_tree() != null:
		for p_node: Node in get_tree().get_nodes_in_group(&"player"):
			if is_instance_valid(p_node) and p_node.has_method(&"get_carried_prop"):
				var carried_var: Variant = p_node.call(&"get_carried_prop")
				if is_instance_valid(carried_var) and carried_var == cube and p_node.has_method(&"drop_prop"):
					p_node.call(&"drop_prop", 0.0)

	var target_world: Vector3 = to_global(stage_local_pos) if is_inside_tree() else stage_local_pos
	var safe_xform: Transform3D = Transform3D(Basis.IDENTITY, target_world)

	if cube.is_inside_tree():
		cube.global_transform = safe_xform
	else:
		cube.transform = Transform3D(Basis.IDENTITY, stage_local_pos)

	if is_instance_valid(cube) and cube is RigidBody3D:
		var rb: RigidBody3D = cube as RigidBody3D
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.sleeping = false
		var rid: RID = rb.get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, safe_xform)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)


func solve_for_automated_test() -> bool:
	ensure_stage_built()

	# 1. Permanently silence all 3 sonic enforcement zones & mark all 3 acoustic_box terminals disabled
	for zone: Dictionary in _sonic_zones:
		zone["permanently_silenced"] = true
		zone["disrupt_timer"] = 0.0
		var area_var: Variant = zone.get("area", null)
		if is_instance_valid(area_var) and area_var is Area3D:
			(area_var as Area3D).monitoring = false

	for term: Node3D in _acoustic_terminals:
		if is_instance_valid(term) and term is Node3D:
			if "is_disabled" in term:
				term.set(&"is_disabled", true)
			if "is_hacked" in term:
				term.set(&"is_hacked", true)

	# 2. Grant [Q] IFF Frenzy + EMP grenades, unseal Chamber 1->2 door, latch Chamber 2 bridge & disable amber_screen
	_grant_iff_frenzy_and_emp_loadout(false)
	if is_instance_valid(_rotunda_to_reading_door) and _rotunda_to_reading_door is Node3D:
		set_puzzle_target_powered(_rotunda_to_reading_door, true)
	_latch_reading_room_bridge()

	# 3. Detach Companion Cube if held and seat cleanly onto _honor_socket with zero velocity
	if not (is_instance_valid(_companion_cube) and _companion_cube is Node3D):
		_companion_cube = spawn_faraday_cube(&"companion_boiler", _pos(4.40, CH3_FLOOR_Y + 0.52, -78.40))
	if is_instance_valid(_honor_socket) and _honor_socket is Node3D:
		_reposition_cube_safely(_companion_cube, _honor_socket.position + Vector3(0.0, 0.52, 0.0))

	# 4. Run base solver (energizes pads/conduits, clears &"l07_quiet_enforcers", unlocks exit_airlock)
	var base_solved: bool = super.solve_for_automated_test()

	# 5. Enforce finale latch & cutscene state deterministically
	_wave_quiet_enforcers_cleared = true
	if is_instance_valid(_reading_bridge) and _reading_bridge is Node3D:
		set_puzzle_target_powered(_reading_bridge, true)
	if is_instance_valid(_amber_screen) and _amber_screen is Node3D:
		set_puzzle_target_powered(_amber_screen, false)
	_evaluate_finale_unlock()
	if is_instance_valid(_exit_airlock) and _exit_airlock is Node3D:
		set_puzzle_target_powered(_exit_airlock, true)

	return base_solved
