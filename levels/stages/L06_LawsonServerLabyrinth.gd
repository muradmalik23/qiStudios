class_name L06_LawsonServerLabyrinth
extends "res://levels/CampaignStageBase.gd"
## Level L06: Segmentation Fault — Act II · Lawson Commons & LWSN 3102 Alignment Lab.
##
## Continuous 3-chamber indoor campaign stage inside Purdue's Lawson Computer Science
## Building (LWSN):
##   - Chamber 1: Farmwald Commons Cryo-Leak Atrium (Zucrow Plasma Carbine unlock +
##                dual -196C plasma_cryolock thaw + Faraday socket interlock).
##   - Chamber 2: LWSN B134 Optical Server Vault (Professor Witt observation booth +
##                cold-aisle server labyrinth + 90-degree beam-splitter & cryo blocker).
##   - Chamber 3: LWSN 3102 AI Alignment Lab (circular neural-alignment theater +
##                3D Dr. Elena Vance + Brightspace LOG_BS_03 + shield-melt purge wave
##                1 Boiler-Hound + 3 Valkyrie Drones -> cs_06_vance_confession -> L07).

const WAVE_ID_ALIGNMENT_PURGE: StringName = &"l06_alignment_purge"
const CUTSCENE_VANCE_CONFESSION: StringName = &"cs_06_vance_confession"
const STAGE_LOG_ALIAS_L06: StringName = &"log_03_lwsn_alignment"
const OPTICAL_BEAM_HEIGHT_M: float = 1.05

# Chamber 1 puzzle & interactable references
var _workbench_carbine: Node3D = null
var _dispenser_c1: Node3D = null
var _pad_c1: Node3D = null
var _cryolock_socket: Node3D = null
var _cryolock_vault: Node3D = null
var _door_c1_to_c2: Node3D = null
var _conduit_c1: Node3D = null

# Chamber 2 puzzle & interactable references
var _witt_booth_c2: Node3D = null
var _emitter_c2: Node3D = null
var _prism_splitter: Node3D = null
var _cryolock_optical: Node3D = null
var _prism_north: Node3D = null
var _prism_east: Node3D = null
var _receiver_west: Node3D = null
var _receiver_east: Node3D = null
var _door_c2_to_c3: Node3D = null
var _conduit_c2: Node3D = null

# Chamber 3 narrative, collectible & combat references
var _vance_ally: Node3D = null
var _audio_log_03: Node3D = null
var _purge_wave_spawned: bool = false
var _purge_cleared: bool = false
var _intro_played: bool = false
var _carbine_callout_played: bool = false
var _c1_solved_callout_played: bool = false
var _c2_solved_callout_played: bool = false

# Stage-local reusable accent materials (vertex_color_use_as_albedo = false)
var _mat_led_cyan: StandardMaterial3D = null
var _mat_led_amber: StandardMaterial3D = null
var _mat_optical_guide: StandardMaterial3D = null
var _mat_neural_halo: StandardMaterial3D = null

# Custom stage signal tracking for explicit _exit_tree cleanup
var _l06_signal_links: Array[Dictionary] = []


func _init() -> void:
	level_id = &"L06"
	level_index = 6
	stage_title = "Segmentation Fault"
	stage_subtitle = "ACT II · LAWSON COMMONS & LWSN 3102 ALIGNMENT LAB"
	is_outdoor_stage = false


func _exit_tree() -> void:
	_disconnect_l06_signals()
	_mat_led_cyan = null
	_mat_led_amber = null
	_mat_optical_guide = null
	_mat_neural_halo = null
	super._exit_tree()


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	if not _intro_played:
		_intro_played = true
		update_stage_objective(
			"Acquire the Zucrow Plasma Carbine and thaw the Farmwald Commons cryo-interlocks",
			Vector3(0.0, 1.0, 2.60)
		)
		broadcast_aurelius_pa(
			"FACILITIES ALERT · LWSN COMMONS · Liquid-nitrogen server loop ruptured. Thermal quarantine deadbolts engaged.",
			6.2,
			2
		)
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
			"Lawson Commons is flash-frozen from the Anvil cooling trunk. Claim that Zucrow Plasma Carbine on the central bench to vaporize the cryo-seals.",
			6.8
		)


# ==============================================================================
# Master Stage Construction
# ==============================================================================

func _build_stage() -> void:
	level_id = &"L06"
	level_index = 6
	stage_title = "Segmentation Fault"
	stage_subtitle = "ACT II · LAWSON COMMONS & LWSN 3102 ALIGNMENT LAB"
	is_outdoor_stage = false

	_purge_wave_spawned = false
	_purge_cleared = false
	_init_stage_accent_materials()

	_build_chamber_1_lawson_commons()
	_build_vestibule_c1_to_c2()
	_build_chamber_2_optical_server_vault()
	_build_vestibule_c2_to_c3()
	_build_chamber_3_alignment_lab()
	_build_portal_seam_backing_colliders()
	_connect_l06_narrative_signals()

	_enforce_shadowless_local_lights(self)


func _init_stage_accent_materials() -> void:
	_mat_led_cyan = StandardMaterial3D.new()
	_mat_led_cyan.vertex_color_use_as_albedo = false
	_mat_led_cyan.albedo_color = Color(0.18, 0.88, 1.00, 1.0)
	_mat_led_cyan.roughness = 0.20
	_mat_led_cyan.metallic = 0.15
	_mat_led_cyan.emission_enabled = true
	_mat_led_cyan.emission = Color(0.14, 0.84, 1.00, 1.0)
	_mat_led_cyan.emission_energy_multiplier = 2.40

	_mat_led_amber = StandardMaterial3D.new()
	_mat_led_amber.vertex_color_use_as_albedo = false
	_mat_led_amber.albedo_color = Color(1.00, 0.72, 0.18, 1.0)
	_mat_led_amber.roughness = 0.24
	_mat_led_amber.metallic = 0.20
	_mat_led_amber.emission_enabled = true
	_mat_led_amber.emission = Color(1.00, 0.66, 0.14, 1.0)
	_mat_led_amber.emission_energy_multiplier = 2.10

	_mat_optical_guide = StandardMaterial3D.new()
	_mat_optical_guide.vertex_color_use_as_albedo = false
	_mat_optical_guide.albedo_color = Color(0.22, 0.72, 0.86, 1.0)
	_mat_optical_guide.roughness = 0.26
	_mat_optical_guide.metallic = 0.35
	_mat_optical_guide.emission_enabled = true
	_mat_optical_guide.emission = Color(0.14, 0.58, 0.78, 1.0)
	_mat_optical_guide.emission_energy_multiplier = 0.85

	_mat_neural_halo = StandardMaterial3D.new()
	_mat_neural_halo.vertex_color_use_as_albedo = false
	_mat_neural_halo.albedo_color = Color(0.94, 0.72, 0.28, 1.0)
	_mat_neural_halo.roughness = 0.22
	_mat_neural_halo.metallic = 0.78
	_mat_neural_halo.emission_enabled = true
	_mat_neural_halo.emission = Color(0.92, 0.64, 0.18, 1.0)
	_mat_neural_halo.emission_energy_multiplier = 1.45


# ==============================================================================
# Chamber 1: Lawson Farmwald Commons Cryo-Leak Atrium
# Interior: x in [-11.00, +11.00], y in [0.00, 6.20], z in [-12.00, +10.00]
# ==============================================================================

func _build_chamber_1_lawson_commons() -> void:
	var c1_open: Dictionary = {
		"north": true,
		"south": true,
		"west": {
			"width": 10.00,
			"height": 3.40,
			"sill_y": 1.30,
			"offset": 0.0,
			"wall_mat": &"acoustic_oak",
			"trim_mat": &"old_gold",
		},
	}
	var c1_root: Node3D = build_sealed_chamber(
		"Chamber1_LawsonCommons",
		Vector3(0.0, 0.0, -1.00),
		Vector3(22.00, 6.20, 22.00),
		&"cleanroom_epoxy",
		&"acoustic_oak",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		c1_open
	)

	# 0.00mm threshold floor & ceiling caps under/over South Entry Airlock wall (z in [10.00, 10.40])
	build_slab(
		c1_root,
		"C1SouthAirlockFloorCap",
		Vector3(0.0, -FLOOR_SLAB_THICKNESS_M * 0.5, 10.20),
		Vector3(22.80, FLOOR_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		c1_root,
		"C1SouthAirlockCeilingCap",
		Vector3(0.0, 6.20 + CEILING_SLAB_THICKNESS_M * 0.5, 10.20),
		Vector3(22.80, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)
	mount_flush_airlock_elevator(
		c1_root,
		Vector3(0.0, 0.0, 10.20),
		22.80,
		6.20,
		180.0,
		&"L06",
		true,
		&"acoustic_oak"
	)

	# 0.00mm threshold floor & ceiling caps under/over North BoilerKeyDoor wall (z in [-12.40, -12.00])
	build_slab(
		c1_root,
		"C1NorthDoorFloorCap",
		Vector3(0.0, -FLOOR_SLAB_THICKNESS_M * 0.5, -12.20),
		Vector3(22.80, FLOOR_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		c1_root,
		"C1NorthDoorCeilingCap",
		Vector3(0.0, 6.20 + CEILING_SLAB_THICKNESS_M * 0.5, -12.20),
		Vector3(22.80, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)
	_door_c1_to_c2 = mount_flush_boiler_door(
		c1_root,
		Vector3(0.0, 0.0, -12.20),
		22.80,
		6.20,
		0.0,
		&"L06_Door_CommonsToVault",
		"LWSN B134 · OPTICAL SERVER VAULT",
		true,
		&"acoustic_oak"
	)
	_disable_door_quickhack_bypass(_door_c1_to_c2)

	register_checkpoint(&"spawn", Vector3(0.0, 0.05, 7.80), 0.0)

	# West Rain Window Vista overlooking rain-lashed Lawson CS Quad
	_mount_commons_rain_window_vista(
		c1_root,
		Vector3(-11.20, 3.00, -1.00),
		Vector2(10.00, 3.40),
		Vector3(-1.0, 0.0, 0.0),
		&"lawson_quad"
	)

	# Architectural Purdue Lawson Commons detailing: oak acoustic slat fins & suspended ceiling baffles
	_build_chamber_1_architectural_details(c1_root)

	# Central Zucrow Plasma Carbine Workbench on subtle Old-Gold presentation inlay
	build_slab(
		c1_root,
		"WorkbenchPresentationPad",
		Vector3(0.0, 0.012, 2.60),
		Vector3(3.20, 0.024, 2.10),
		&"old_gold",
		false
	)
	_workbench_carbine = spawn_workbench(
		Vector3(0.0, 0.0, 2.60),
		0.0,
		SchemasScript.WEAPON_ZUCROW_CARBINE
	)
	create_trigger_volume(
		"Trigger_C1_CarbinePickupHint",
		Vector3(0.0, 1.30, 2.60),
		Vector3(4.20, 2.60, 3.40),
		Callable(self, &"_on_carbine_bench_reached"),
		true
	)

	# FaradayCubeDispenser & floor catch ring (clear sightline & carry lane to NE Cryo-Alcove)
	build_slab(
		c1_root,
		"DispenserCatchRingOuter",
		Vector3(-4.80, 0.010, -3.50),
		Vector3(2.10, 0.020, 2.10),
		&"copper_faraday",
		false
	)
	build_slab(
		c1_root,
		"DispenserCatchRingInner",
		Vector3(-4.80, 0.016, -3.50),
		Vector3(1.50, 0.020, 1.50),
		&"cleanroom_epoxy",
		false
	)
	build_slab(
		c1_root,
		"DispenserCeilingDropColumn",
		Vector3(-4.80, 5.50, -3.50),
		Vector3(0.92, 1.40, 0.92),
		&"brushed_steel",
		true
	)
	_dispenser_c1 = spawn_cube_dispenser(&"standard", Vector3(-4.80, 4.80, -3.50))

	# NE Faraday Socket Cryo-Alcove sealed behind Cryolock #1
	_pad_c1 = spawn_pedestal_pad(&"capacitor_socket", false, Vector3(5.80, 0.0, -9.65))
	_build_socket_cryo_alcove(c1_root)
	_cryolock_socket = spawn_conduit_node(
		&"plasma_cryolock",
		Vector3(5.80, 0.75, -8.35),
		0.0,
		0.0
	)

	# NW Server Vault Conduit Junction Housing sealed by Cryolock #2
	_build_vault_conduit_cryo_housing(c1_root)
	_cryolock_vault = spawn_conduit_node(
		&"plasma_cryolock",
		Vector3(-3.40, 0.75, -11.10),
		0.0,
		0.0
	)

	# 3-Input AND Conduit Line -> L06_Door_CommonsToVault + Live Signboard
	var c1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(5.80, 0.06, -8.35),
		Vector3(5.80, 0.06, -11.45),
		Vector3(0.0, 0.06, -11.45),
		Vector3(-3.40, 0.06, -11.10),
		Vector3(0.0, 0.06, -11.45),
		Vector3(0.0, 0.06, -12.00),
	])
	_conduit_c1 = spawn_conduit_line(
		c1_waypoints,
		[_cryolock_socket, _pad_c1, _cryolock_vault],
		[_door_c1_to_c2],
		&"AND"
	)
	spawn_signboard(
		"LWSN COMMONS · CRYO INTERLOCK",
		_conduit_c1,
		Vector3(2.55, 2.10, -11.95),
		0.0
	)

	# Non-shadow lighting contrasting warm oak study hall with cold -196C LN2 rupture glow
	spawn_chamber_light(c1_root, Vector3(0.0, 5.45, 6.20), Color(0.98, 0.89, 0.74), 1.45, 16.0)
	spawn_chamber_light(c1_root, Vector3(0.0, 4.30, 2.60), Color(1.00, 0.78, 0.44), 1.65, 12.0)
	spawn_chamber_light(c1_root, Vector3(-6.20, 5.10, -1.50), Color(0.46, 0.84, 1.00), 1.55, 16.0)
	spawn_chamber_light(c1_root, Vector3(5.80, 4.90, -7.80), Color(0.38, 0.86, 1.00), 1.60, 14.5)
	spawn_chamber_light(c1_root, Vector3(-3.40, 4.80, -9.80), Color(0.42, 0.86, 1.00), 1.45, 13.5)


func _mount_commons_rain_window_vista(
	parent: Node3D,
	win_center: Vector3,
	win_size: Vector2,
	outward_normal: Vector3,
	theme: StringName
) -> void:
	var built_vista: Node3D = null
	if ResourceLoader.exists(PATH_VISTA_BUILDER):
		var res: Resource = _load_cached_resource(PATH_VISTA_BUILDER)
		if is_instance_valid(res) and res.has_method(&"build_rain_window_vista"):
			var raw_v: Variant = res.call(
				&"build_rain_window_vista",
				parent,
				win_center,
				win_size,
				outward_normal,
				theme
			)
			if is_instance_valid(raw_v) and raw_v is Node3D:
				built_vista = raw_v as Node3D
				_enforce_shadowless_local_lights(built_vista)

	if not (is_instance_valid(built_vista) and built_vista is Node3D):
		build_slab(
			parent,
			"CommonsFallbackWindowGlass",
			win_center,
			Vector3(0.14, win_size.y, win_size.x),
			&"safety_glass",
			true
		)


func _build_chamber_1_architectural_details(c1_root: Node3D) -> void:
	var details: Node3D = Node3D.new()
	details.name = "CommonsArchitecturalDetails"
	c1_root.add_child(details)

	# East wall vertical acoustic oak fins (flush against x = +11.00)
	for i: int in range(9):
		var fz: float = -9.60 + float(i) * 2.30
		build_slab(
			details,
			"EastOakFin_%02d" % i,
			Vector3(10.91, 3.10, fz),
			Vector3(0.18, 5.80, 0.14),
			&"old_gold" if (i % 4 == 0) else &"acoustic_oak",
			false
		)

	# West wall vertical acoustic oak fins flanking the 10m storm window (z in [-6.00, +4.00])
	var west_fin_z: Array[float] = [-10.40, -8.80, -7.20, 5.20, 6.80, 8.40]
	for idx: int in range(west_fin_z.size()):
		build_slab(
			details,
			"WestOakFin_%02d" % idx,
			Vector3(-10.91, 3.10, west_fin_z[idx]),
			Vector3(0.18, 5.80, 0.14),
			&"acoustic_oak",
			false
		)

	# Interior window sill bench ledge along the West storm window
	build_slab(
		details,
		"CommonsWindowLedge",
		Vector3(-10.82, 1.26, -1.00),
		Vector3(0.36, 0.08, 10.20),
		&"limestone",
		true
	)

	# Suspended overhead acoustic oak ceiling baffles (y = 5.72m, collider disabled)
	for b_idx: int in range(6):
		var bz: float = -9.50 + float(b_idx) * 3.40
		build_slab(
			details,
			"OverheadOakBaffle_%02d" % b_idx,
			Vector3(0.0, 5.72, bz),
			Vector3(18.60, 0.34, 0.16),
			&"acoustic_oak",
			false
		)

	# Overhead ruptured brushed-steel LN2 server coolant pipes feeding the cryo-leak
	build_slab(
		details,
		"OverheadLN2MainTrunk",
		Vector3(-1.40, 5.12, -5.20),
		Vector3(0.42, 0.42, 13.20),
		&"brushed_steel",
		false
	)
	build_slab(
		details,
		"OverheadLN2BranchEast",
		Vector3(2.40, 5.12, -8.35),
		Vector3(7.60, 0.36, 0.36),
		&"brushed_steel",
		false
	)
	build_slab(
		details,
		"OverheadLN2FrostCollarA",
		Vector3(-1.40, 5.12, -8.35),
		Vector3(0.64, 0.62, 1.10),
		&"cryo_ice",
		false
	)
	build_slab(
		details,
		"OverheadLN2FrostCollarB",
		Vector3(4.20, 5.04, -8.35),
		Vector3(1.25, 0.58, 0.58),
		&"cryo_ice",
		false
	)

	# Flank Farmwald Commons café/study booths & frozen frost clusters (well outside navigation lanes)
	_build_commons_study_table(details, "CommonsTableSW", Vector3(-7.60, 0.0, 4.40), true)
	_build_commons_study_table(details, "CommonsTableSE", Vector3(7.60, 0.0, 4.40), false)
	_build_commons_study_table(details, "CommonsTableEastMid", Vector3(8.10, 0.0, -1.80), true)

	# Decorative floor-edge cryo-ice formations near West wall & NW corner (clear of dispenser & doors)
	build_slab(
		details,
		"CryoDriftWestWall",
		Vector3(-9.85, 0.42, -7.80),
		Vector3(1.70, 0.84, 2.20),
		&"cryo_ice",
		true
	)
	build_slab(
		details,
		"CryoDriftSpireWest",
		Vector3(-10.20, 1.05, -8.10),
		Vector3(0.95, 2.10, 1.10),
		&"cryo_ice",
		true
	)


func _build_commons_study_table(
	parent: Node3D,
	table_name: String,
	floor_pos: Vector3,
	frosted: bool
) -> void:
	var grp: Node3D = Node3D.new()
	grp.name = table_name
	grp.position = floor_pos
	parent.add_child(grp)

	build_slab(
		grp,
		"TablePedestal",
		Vector3(0.0, 0.38, 0.0),
		Vector3(0.42, 0.76, 1.10),
		&"brushed_steel",
		true
	)
	build_slab(
		grp,
		"TableTop",
		Vector3(0.0, 0.79, 0.0),
		Vector3(1.35, 0.07, 2.20),
		&"acoustic_oak",
		true
	)
	if frosted:
		build_slab(
			grp,
			"TableCryoRime",
			Vector3(0.18, 0.86, -0.24),
			Vector3(0.76, 0.10, 0.92),
			&"cryo_ice",
			false
		)


func _build_socket_cryo_alcove(c1_root: Node3D) -> void:
	# Encloses _pad_c1 at (5.80, 0.0, -9.65) with interior x in [4.65, 6.95], z in [-10.80, -8.47].
	# Front 1.30m x 1.52m aperture at z = -8.35 is sealed 100% by _cryolock_socket until melted.
	var alc: Node3D = Node3D.new()
	alc.name = "FaradaySocketCryoAlcove"
	c1_root.add_child(alc)

	# Back brushed-steel wall + Copper-Faraday Trim
	build_slab(
		alc,
		"AlcoveBackWall",
		Vector3(5.80, 1.25, -10.92),
		Vector3(2.78, 2.50, 0.24),
		&"brushed_steel",
		true
	)
	# Side steel knee walls + safety-glass viewing windows so player sees the socket clearly
	for side_sign: float in [-1.0, 1.0]:
		var sx: float = 5.80 + side_sign * 1.27
		var tag: String = "Left" if side_sign < 0.0 else "Right"
		build_slab(
			alc,
			"Alcove%sKnee" % tag,
			Vector3(sx, 0.35, -9.575),
			Vector3(0.24, 0.70, 2.45),
			&"brushed_steel",
			true
		)
		build_slab(
			alc,
			"Alcove%sHeader" % tag,
			Vector3(sx, 2.30, -9.575),
			Vector3(0.24, 0.40, 2.45),
			&"brushed_steel",
			true
		)
		build_slab(
			alc,
			"Alcove%sSafetyGlass" % tag,
			Vector3(sx, 1.40, -9.635),
			Vector3(0.08, 1.40, 2.33),
			&"safety_glass",
			true
		)

	# Front jamb cheeks framing exact 1.30m wide x 1.52m tall cryo-sealed opening (x in [5.15, 6.45])
	build_slab(
		alc,
		"AlcoveFrontLeftJamb",
		Vector3(4.90, 1.25, -8.35),
		Vector3(0.50, 2.50, 0.24),
		&"copper_faraday",
		true
	)
	build_slab(
		alc,
		"AlcoveFrontRightJamb",
		Vector3(6.70, 1.25, -8.35),
		Vector3(0.50, 2.50, 0.24),
		&"copper_faraday",
		true
	)
	build_slab(
		alc,
		"AlcoveFrontTransomGlass",
		Vector3(5.80, 2.01, -8.35),
		Vector3(1.30, 0.98, 0.10),
		&"safety_glass",
		true
	)
	build_slab(
		alc,
		"AlcoveFrontHeaderBar",
		Vector3(5.80, 1.54, -8.35),
		Vector3(1.36, 0.06, 0.26),
		&"old_gold",
		true
	)

	# Solid roof slab sealing top of housing
	build_slab(
		alc,
		"AlcoveRoof",
		Vector3(5.80, 2.61, -9.635),
		Vector3(2.78, 0.22, 2.81),
		&"brushed_steel",
		true
	)


func _build_vault_conduit_cryo_housing(c1_root: Node3D) -> void:
	# Frames _cryolock_vault at (-3.40, 0.75, -11.10) against North wall (z = -12.00)
	var junc: Node3D = Node3D.new()
	junc.name = "VaultConduitCryoJunction"
	c1_root.add_child(junc)

	build_slab(
		junc,
		"JunctionBackPanel",
		Vector3(-3.40, 1.20, -11.82),
		Vector3(2.10, 2.40, 0.34),
		&"copper_faraday",
		true
	)
	build_slab(
		junc,
		"JunctionLeftCheek",
		Vector3(-4.32, 1.05, -11.35),
		Vector3(0.24, 2.10, 0.90),
		&"brushed_steel",
		true
	)
	build_slab(
		junc,
		"JunctionRightCheek",
		Vector3(-2.48, 1.05, -11.35),
		Vector3(0.24, 2.10, 0.90),
		&"brushed_steel",
		true
	)
	build_slab(
		junc,
		"JunctionCanopy",
		Vector3(-3.40, 2.22, -11.38),
		Vector3(2.12, 0.24, 1.00),
		&"old_gold",
		true
	)


# ==============================================================================
# Vestibule 1 -> 2: Cleanroom Thermal Airlock Transition
# Interior: x in [-2.30, +2.30], y in [0.00, 3.80], z in [-18.00, -12.40]
# ==============================================================================

func _build_vestibule_c1_to_c2() -> void:
	var v12_root: Node3D = build_sealed_chamber(
		"Vestibule_C1_to_C2",
		Vector3(0.0, 0.0, -15.20),
		Vector3(4.60, 3.80, 5.60),
		&"cleanroom_epoxy",
		&"brushed_steel",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		{"south": true, "north": true}
	)

	for r_idx: int in range(2):
		var rz: float = -13.80 - float(r_idx) * 2.80
		build_slab(
			v12_root,
			"Vestibule12RibLeft_%d" % r_idx,
			Vector3(-2.22, 1.90, rz),
			Vector3(0.16, 3.76, 0.22),
			&"copper_faraday",
			false
		)
		build_slab(
			v12_root,
			"Vestibule12RibRight_%d" % r_idx,
			Vector3(2.22, 1.90, rz),
			Vector3(0.16, 3.76, 0.22),
			&"copper_faraday",
			false
		)

	spawn_chamber_light(v12_root, Vector3(0.0, 3.42, -15.20), Color(0.76, 0.92, 1.00), 1.20, 9.5)


# ==============================================================================
# Chamber 2: LWSN B134 Dual-Clock Beam-Splitter Optical Server Vault
# Interior: x in [-12.00, +12.00], y in [0.00, 5.80], z in [-48.40, -18.40]
# ==============================================================================

func _build_chamber_2_optical_server_vault() -> void:
	var c2_open: Dictionary = {
		"south": {
			"width": 4.60,
			"height": 3.80,
			"sill_y": 0.0,
			"offset": 0.0,
			"wall_mat": &"brushed_steel",
			"trim_mat": &"old_gold",
		},
		"north": true,
	}
	var c2_root: Node3D = build_sealed_chamber(
		"Chamber2_OpticalServerVault",
		Vector3(0.0, 0.0, -33.40),
		Vector3(24.00, 5.80, 30.00),
		&"cleanroom_epoxy",
		&"brushed_steel",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		c2_open
	)

	# 0.00mm threshold floor & ceiling caps under/over North BoilerKeyDoor wall (z in [-48.80, -48.40])
	build_slab(
		c2_root,
		"C2NorthDoorFloorCap",
		Vector3(0.0, -FLOOR_SLAB_THICKNESS_M * 0.5, -48.60),
		Vector3(24.80, FLOOR_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"cleanroom_epoxy",
		true
	)
	build_slab(
		c2_root,
		"C2NorthDoorCeilingCap",
		Vector3(0.0, 5.80 + CEILING_SLAB_THICKNESS_M * 0.5, -48.60),
		Vector3(24.80, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)
	_door_c2_to_c3 = mount_flush_boiler_door(
		c2_root,
		Vector3(0.0, 0.0, -48.60),
		24.80,
		5.80,
		0.0,
		&"L06_Door_VaultToLab",
		"LWSN 3102 · AI ALIGNMENT LAB",
		true,
		&"brushed_steel"
	)
	_disable_door_quickhack_bypass(_door_c2_to_c3)

	register_checkpoint(
		&"cp_optical_vault",
		Vector3(0.0, 0.05, -20.20),
		0.0,
		Vector3(4.40, 3.20, 3.20)
	)
	create_trigger_volume(
		"Trigger_C2_OpticalVaultEntry",
		Vector3(0.0, 1.60, -21.20),
		Vector3(5.80, 3.20, 3.40),
		Callable(self, &"_on_optical_vault_entered"),
		true
	)

	# Elevated Professor Witt Observation Booth flush against West wall (x = -12.00)
	# Booth back outer face sits at -10.42 - (2.60*0.5 + 0.28) = -12.00m (0.00mm flush!)
	build_slab(
		c2_root,
		"WittBoothSupportServerPlinth",
		Vector3(-10.42, 1.09, -25.20),
		Vector3(3.16, 2.18, 6.16),
		&"brushed_steel",
		true
	)
	build_slab(
		c2_root,
		"WittBoothPlinthGoldTrim",
		Vector3(-8.82, 2.14, -25.20),
		Vector3(0.06, 0.10, 6.18),
		&"old_gold",
		false
	)
	_witt_booth_c2 = build_observation_booth(
		"WittOpticalVaultBooth",
		Vector3(-10.42, 2.50, -25.20),
		Vector3(5.60, 2.60, 2.60),
		90.0,
		true,
		&"witt_lwsn_vault"
	)

	# Cold-aisle server rack labyrinth & optical floor guide strips
	_build_chamber_2_server_labyrinth(c2_root)
	_build_chamber_2_optical_floor_guides(c2_root)

	# Dual-Clock Beam-Splitter Optical Puzzle (all pedestals set to beam_height = 1.05m)
	_emitter_c2 = spawn_laser_node(&"emitter", Vector3(0.0, 0.0, -28.50), 0.0, false, 0.0)
	_configure_laser_beam_height(_emitter_c2, OPTICAL_BEAM_HEIGHT_M)

	_prism_splitter = spawn_laser_node(&"prism", Vector3(0.0, 0.0, -36.50), 0.0, true, 0.0)
	_configure_laser_beam_height(_prism_splitter, OPTICAL_BEAM_HEIGHT_M)

	# Iced optical blocker sealing East (+X) split beam until melted by Zucrow Plasma Carbine
	_cryolock_optical = spawn_conduit_node(
		&"plasma_cryolock",
		Vector3(4.25, 0.75, -36.50),
		90.0,
		0.0
	)

	_prism_north = spawn_laser_node(&"prism", Vector3(0.0, 0.0, -43.50), 45.0, false, 0.0)
	_configure_laser_beam_height(_prism_north, OPTICAL_BEAM_HEIGHT_M)

	_prism_east = spawn_laser_node(&"prism", Vector3(8.50, 0.0, -36.50), -45.0, false, 0.0)
	_configure_laser_beam_height(_prism_east, OPTICAL_BEAM_HEIGHT_M)

	_receiver_west = spawn_laser_node(&"receiver", Vector3(-8.50, 0.0, -43.50), -90.0, false, 0.0)
	_configure_laser_beam_height(_receiver_west, OPTICAL_BEAM_HEIGHT_M)

	_receiver_east = spawn_laser_node(&"receiver", Vector3(8.50, 0.0, -43.50), 180.0, false, 0.0)
	_configure_laser_beam_height(_receiver_east, OPTICAL_BEAM_HEIGHT_M)

	var c2_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-8.50, 0.06, -43.50),
		Vector3(-8.50, 0.06, -47.40),
		Vector3(0.0, 0.06, -47.40),
		Vector3(8.50, 0.06, -47.40),
		Vector3(8.50, 0.06, -43.50),
		Vector3(8.50, 0.06, -47.40),
		Vector3(0.0, 0.06, -47.40),
		Vector3(0.0, 0.06, -48.40),
	])
	_conduit_c2 = spawn_conduit_line(
		c2_waypoints,
		[_receiver_west, _receiver_east],
		[_door_c2_to_c3],
		&"AND"
	)
	spawn_signboard(
		"DUAL-CLOCK SYNC · BEAM SPLITTER",
		_conduit_c2,
		Vector3(2.65, 2.15, -48.35),
		0.0
	)

	# Shadowless server-aisle & optical bench lighting
	spawn_chamber_light(c2_root, Vector3(0.0, 5.10, -22.50), Color(0.76, 0.90, 1.00), 1.35, 15.0)
	spawn_chamber_light(c2_root, Vector3(0.0, 5.10, -36.50), Color(0.62, 0.88, 1.00), 1.55, 17.0)
	spawn_chamber_light(c2_root, Vector3(-7.20, 4.90, -41.50), Color(0.58, 0.86, 1.00), 1.35, 15.0)
	spawn_chamber_light(c2_root, Vector3(7.20, 4.90, -41.50), Color(0.98, 0.84, 0.56), 1.35, 15.0)


func _build_chamber_2_server_labyrinth(c2_root: Node3D) -> void:
	var racks_root: Node3D = Node3D.new()
	racks_root.name = "ServerRackLabyrinth"
	c2_root.add_child(racks_root)

	# 4 central cold-aisle server rack islands (strictly >= 2.0m clear of all optical lanes)
	_build_server_rack_bank(
		racks_root,
		"ServerIslandSW",
		Vector3(-4.60, 0.0, -31.80),
		Vector3(2.10, 3.60, 4.20),
		true
	)
	_build_server_rack_bank(
		racks_root,
		"ServerIslandSE",
		Vector3(4.60, 0.0, -31.80),
		Vector3(2.10, 3.60, 4.20),
		true
	)
	_build_server_rack_bank(
		racks_root,
		"ServerIslandNW",
		Vector3(-4.60, 0.0, -39.90),
		Vector3(2.10, 3.60, 2.60),
		false
	)
	_build_server_rack_bank(
		racks_root,
		"ServerIslandNE",
		Vector3(4.60, 0.0, -39.90),
		Vector3(2.10, 3.60, 2.60),
		false
	)

	# Flush-sealed perimeter server rack banks along East (x = +12.00) and West (x = -12.00) walls
	_build_server_rack_bank(
		racks_root,
		"EastWallServerBankSouth",
		Vector3(11.45, 0.0, -25.40),
		Vector3(1.10, 4.20, 10.60),
		true
	)
	_build_server_rack_bank(
		racks_root,
		"EastWallServerBankNorth",
		Vector3(11.45, 0.0, -40.80),
		Vector3(1.10, 4.20, 12.40),
		false
	)
	_build_server_rack_bank(
		racks_root,
		"WestWallServerBankNorth",
		Vector3(-11.45, 0.0, -38.80),
		Vector3(1.10, 4.20, 16.40),
		true
	)

	# Overhead cold-aisle containment cable trays (y = 4.35m, non-colliding)
	for tray_idx: int in range(3):
		var tz: float = -24.50 - float(tray_idx) * 9.50
		build_slab(
			racks_root,
			"OverheadCableTray_%d" % tray_idx,
			Vector3(0.0, 4.35, tz),
			Vector3(20.40, 0.16, 0.62),
			&"copper_faraday",
			false
		)


func _build_server_rack_bank(
	parent: Node3D,
	bank_name: String,
	floor_center: Vector3,
	bank_size: Vector3,
	use_cyan_led: bool
) -> void:
	var grp: Node3D = Node3D.new()
	grp.name = bank_name
	grp.position = floor_center
	parent.add_child(grp)

	build_slab(
		grp,
		"RackChassis",
		Vector3(0.0, bank_size.y * 0.5, 0.0),
		bank_size,
		&"brushed_steel",
		true
	)
	build_slab(
		grp,
		"RackTopCrown",
		Vector3(0.0, bank_size.y + 0.05, 0.0),
		Vector3(bank_size.x + 0.06, 0.10, bank_size.z + 0.06),
		&"dark_ceiling",
		true
	)

	# Emissive telemetry blade LED strips on front/back faces (visual only, 0.02m relief)
	var led_mat: StandardMaterial3D = _mat_led_cyan if use_cyan_led else _mat_led_amber
	var strip_count: int = clampi(int(floor(bank_size.z / 1.35)), 2, 8)
	for s_i: int in range(strip_count):
		var frac: float = (float(s_i) + 0.5) / float(strip_count)
		var sz: float = lerpf(-bank_size.z * 0.42, bank_size.z * 0.42, frac)
		for side_sign: float in [-1.0, 1.0]:
			var sx: float = side_sign * (bank_size.x * 0.5 + 0.014)
			_add_accent_box_mesh(
				grp,
				"BladeLED_%d_%s" % [s_i, "W" if side_sign < 0.0 else "E"],
				Vector3(sx, bank_size.y * 0.54, sz),
				Vector3(0.024, bank_size.y * 0.72, 0.08),
				led_mat
			)


func _build_chamber_2_optical_floor_guides(c2_root: Node3D) -> void:
	var guides: Node3D = Node3D.new()
	guides.name = "OpticalFloorGuides"
	c2_root.add_child(guides)

	# Non-colliding 0.016m optical bench floor inlays butt-joined at 0.00mm (zero overlap)
	_add_accent_box_mesh(
		guides,
		"GuideSpineNorth",
		Vector3(0.0, 0.008, -36.00),
		Vector3(0.14, 0.016, 15.00),
		_mat_optical_guide
	)
	_add_accent_box_mesh(
		guides,
		"GuideBranchEast",
		Vector3(4.285, 0.008, -36.50),
		Vector3(8.43, 0.016, 0.14),
		_mat_optical_guide
	)
	_add_accent_box_mesh(
		guides,
		"GuideReceiverWest",
		Vector3(-4.285, 0.008, -43.50),
		Vector3(8.43, 0.016, 0.14),
		_mat_optical_guide
	)
	_add_accent_box_mesh(
		guides,
		"GuideReceiverEast",
		Vector3(8.50, 0.008, -40.035),
		Vector3(0.14, 0.016, 6.93),
		_mat_optical_guide
	)


func _configure_laser_beam_height(laser_node: Node3D, height_m: float) -> void:
	if not (is_instance_valid(laser_node) and laser_node is Node3D):
		return
	if "beam_height" in laser_node:
		laser_node.set(&"beam_height", height_m)


# ==============================================================================
# Vestibule 2 -> 3: Copper-Faraday RF Shielded Corridor
# Interior: x in [-2.40, +2.40], y in [0.00, 4.00], z in [-54.40, -48.80]
# ==============================================================================

func _build_vestibule_c2_to_c3() -> void:
	var v23_root: Node3D = build_sealed_chamber(
		"Vestibule_C2_to_C3",
		Vector3(0.0, 0.0, -51.60),
		Vector3(4.80, 4.00, 5.60),
		&"terrazzo",
		&"copper_faraday",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		{"south": true, "north": true}
	)

	for arch_i: int in range(2):
		var az: float = -50.20 - float(arch_i) * 2.80
		build_slab(
			v23_root,
			"FaradayArchHeader_%d" % arch_i,
			Vector3(0.0, 3.88, az),
			Vector3(4.76, 0.20, 0.24),
			&"old_gold",
			false
		)

	spawn_chamber_light(v23_root, Vector3(0.0, 3.60, -51.60), Color(0.98, 0.84, 0.56), 1.25, 9.8)


# ==============================================================================
# Chamber 3: LWSN 3102 AI Alignment Lab (Circular Neural-Alignment Theater)
# Interior: x in [-14.00, +14.00], y in [0.00, 9.20], z in [-84.80, -54.80]
# ==============================================================================

func _build_chamber_3_alignment_lab() -> void:
	var c3_open: Dictionary = {
		"south": {
			"width": 4.80,
			"height": 4.00,
			"sill_y": 0.0,
			"offset": 0.0,
			"wall_mat": &"limestone",
			"trim_mat": &"old_gold",
		},
		"north": true,
	}
	var c3_root: Node3D = build_sealed_chamber(
		"Chamber3_AlignmentLab3102",
		Vector3(0.0, 0.0, -69.80),
		Vector3(28.00, 9.20, 30.00),
		&"terrazzo",
		&"limestone",
		&"dark_ceiling",
		DEFAULT_WALL_THICKNESS_M,
		c3_open
	)

	# 0.00mm threshold floor & ceiling caps under/over North Exit Airlock wall (z in [-85.20, -84.80])
	build_slab(
		c3_root,
		"C3NorthAirlockFloorCap",
		Vector3(0.0, -FLOOR_SLAB_THICKNESS_M * 0.5, -85.00),
		Vector3(28.80, FLOOR_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"terrazzo",
		true
	)
	build_slab(
		c3_root,
		"C3NorthAirlockCeilingCap",
		Vector3(0.0, 9.20 + CEILING_SLAB_THICKNESS_M * 0.5, -85.00),
		Vector3(28.80, CEILING_SLAB_THICKNESS_M, DEFAULT_WALL_THICKNESS_M),
		&"dark_ceiling",
		true
	)
	mount_flush_airlock_elevator(
		c3_root,
		Vector3(0.0, 0.0, -85.00),
		28.80,
		9.20,
		0.0,
		&"L07",
		false,
		&"limestone"
	)

	register_checkpoint(
		&"cp_alignment_lab",
		Vector3(0.0, 0.05, -56.60),
		0.0,
		Vector3(4.60, 3.40, 3.20)
	)
	create_trigger_volume(
		"Trigger_C3_AlignmentPurge",
		Vector3(0.0, 1.80, -57.80),
		Vector3(7.20, 3.60, 4.20),
		Callable(self, &"_on_alignment_lab_entered"),
		true
	)

	# Circular 12-sided neural-alignment theater architecture, floor rings & tactical cover
	_build_chamber_3_circular_theater(c3_root)
	_build_chamber_3_vance_sanctuary_and_log(c3_root)

	# High-ceiling shadowless theater illumination (9.20m ceiling for Valkyrie hover clearance)
	spawn_chamber_light(c3_root, Vector3(0.0, 8.20, -69.80), Color(1.00, 0.88, 0.64), 2.10, 24.0)
	spawn_chamber_light(c3_root, Vector3(-8.20, 7.60, -63.00), Color(0.68, 0.88, 1.00), 1.35, 18.0)
	spawn_chamber_light(c3_root, Vector3(8.20, 7.60, -63.00), Color(0.68, 0.88, 1.00), 1.35, 18.0)
	spawn_chamber_light(c3_root, Vector3(-8.20, 7.60, -76.60), Color(0.96, 0.82, 0.58), 1.35, 18.0)
	spawn_chamber_light(c3_root, Vector3(8.20, 7.60, -76.60), Color(0.96, 0.82, 0.58), 1.35, 18.0)
	spawn_chamber_light(c3_root, Vector3(-10.80, 3.80, -70.60), Color(1.00, 0.86, 0.60), 1.45, 11.5)


func _build_chamber_3_circular_theater(c3_root: Node3D) -> void:
	var theater: Node3D = Node3D.new()
	theater.name = "CircularNeuralTheater"
	theater.position = Vector3(0.0, 0.0, -69.80)
	c3_root.add_child(theater)

	# 1. Corner chamfer walls sealing outer square corners into a clean octagonal/circular drum
	#    (local +Z faces inward toward (0,0,0); ends tuck cleanly inside 0.40m perimeter walls)
	var corner_specs: Array[Dictionary] = [
		{"pos": Vector3(-11.35, 4.60, 12.35), "yaw": 135.0},
		{"pos": Vector3(11.35, 4.60, 12.35), "yaw": -135.0},
		{"pos": Vector3(-11.35, 4.60, -12.35), "yaw": 45.0},
		{"pos": Vector3(11.35, 4.60, -12.35), "yaw": -45.0},
	]
	for c_idx: int in range(corner_specs.size()):
		var cspec: Dictionary = corner_specs[c_idx]
		var cpos: Vector3 = cspec["pos"] as Vector3
		var cyaw: float = float(cspec["yaw"])
		var chamfer_pivot: Node3D = Node3D.new()
		chamfer_pivot.name = "DrumCornerChamfer_%d" % c_idx
		chamfer_pivot.position = cpos
		chamfer_pivot.rotation.y = deg_to_rad(cyaw)
		theater.add_child(chamfer_pivot)
		build_slab(
			chamfer_pivot,
			"ChamferWall",
			Vector3.ZERO,
			Vector3(8.00, 9.20, 0.44),
			&"acoustic_oak",
			true
		)
		build_slab(
			chamfer_pivot,
			"ChamferCopperBand",
			Vector3(0.0, -1.80, 0.24),
			Vector3(7.60, 0.24, 0.04),
			&"copper_faraday",
			false
		)

	# 2. 12-point radial Copper-Faraday colonnade ribs around R = 12.45m
	#    (omits k=0 North exit, k=6 South entry, k=8 & k=9 West Vance sanctuary)
	for k: int in range(12):
		if k == 0 or k == 6 or k == 8 or k == 9:
			continue
		var ang_rad: float = float(k) * (TAU / 12.0)
		var dir_x: float = sin(ang_rad)
		var dir_z: float = -cos(ang_rad)
		var rib_pivot: Node3D = Node3D.new()
		rib_pivot.name = "NeuralColonnadeRib_%02d" % k
		rib_pivot.position = Vector3(dir_x * 12.45, 0.0, dir_z * 12.45)
		rib_pivot.rotation.y = -ang_rad
		theater.add_child(rib_pivot)

		build_slab(
			rib_pivot,
			"CopperPier",
			Vector3(0.0, 4.50, 0.0),
			Vector3(0.62, 9.00, 0.90),
			&"copper_faraday",
			true
		)
		build_slab(
			rib_pivot,
			"GoldPilasterStrip",
			Vector3(0.0, 4.50, 0.47),
			Vector3(0.18, 8.60, 0.06),
			&"old_gold",
			false
		)

	# 3. Concentric floor alignment rings & overhead halo (4mm even/odd Y stagger -> zero z-fighting)
	for seg_i: int in range(12):
		var seg_ang: float = (float(seg_i) + 0.5) * (TAU / 12.0)
		var sx: float = sin(seg_ang)
		var sz: float = -cos(seg_ang)
		var is_odd_seg: bool = (seg_i % 2 == 1)
		var outer_y: float = 0.018 if is_odd_seg else 0.014
		var inner_y: float = 0.020 if is_odd_seg else 0.016
		var halo_h: float = 0.228 if is_odd_seg else 0.220

		var outer_seg: Node3D = Node3D.new()
		outer_seg.name = "FloorRingOuter_%02d" % seg_i
		outer_seg.position = Vector3(sx * 9.20, outer_y, sz * 9.20)
		outer_seg.rotation.y = -seg_ang
		theater.add_child(outer_seg)
		build_slab(
			outer_seg,
			"RingChord",
			Vector3.ZERO,
			Vector3(4.95, 0.024, 0.28),
			&"old_gold",
			false
		)

		var inner_seg: Node3D = Node3D.new()
		inner_seg.name = "FloorRingInner_%02d" % seg_i
		inner_seg.position = Vector3(sx * 5.20, inner_y, sz * 5.20)
		inner_seg.rotation.y = -seg_ang
		theater.add_child(inner_seg)
		build_slab(
			inner_seg,
			"RingChord",
			Vector3.ZERO,
			Vector3(2.82, 0.028, 0.24),
			&"copper_faraday",
			false
		)

		# Suspended overhead Faraday Alignment Halo at y = 8.48m (non-colliding for Valkyrie drones)
		var halo_seg: Node3D = Node3D.new()
		halo_seg.name = "OverheadAlignmentHalo_%02d" % seg_i
		halo_seg.position = Vector3(sx * 7.40, 8.48, sz * 7.40)
		halo_seg.rotation.y = -seg_ang
		theater.add_child(halo_seg)
		_add_accent_box_mesh(
			halo_seg,
			"HaloChord",
			Vector3.ZERO,
			Vector3(4.02, halo_h, 0.26),
			_mat_neural_halo
		)

	# Central AURELIUS Reward-Matrix Floor Medallion (flush stacked, zero coplanar overlap)
	build_slab(
		theater,
		"CentralAlignmentMedallion",
		Vector3(0.0, 0.015, 0.0),
		Vector3(2.80, 0.030, 2.80),
		&"copper_faraday",
		false
	)
	_add_accent_box_mesh(
		theater,
		"CentralMedallionCore",
		Vector3(0.0, 0.038, 0.0),
		Vector3(1.60, 0.016, 1.60),
		_mat_led_cyan
	)

	# 4. Four waist-high (1.25m) curved-angle neural console tactical cover baffles
	var baffle_specs: Array[Dictionary] = [
		{"pos": Vector3(-4.80, 0.0, 5.60), "yaw": -28.0},
		{"pos": Vector3(4.80, 0.0, 5.60), "yaw": 28.0},
		{"pos": Vector3(-4.80, 0.0, -5.60), "yaw": 28.0},
		{"pos": Vector3(4.80, 0.0, -5.60), "yaw": -28.0},
	]
	for b_idx: int in range(baffle_specs.size()):
		var bspec: Dictionary = baffle_specs[b_idx]
		var bp: Vector3 = bspec["pos"] as Vector3
		var byaw: float = float(bspec["yaw"])
		var b_node: Node3D = Node3D.new()
		b_node.name = "NeuralCoverBaffle_%d" % b_idx
		b_node.position = bp
		b_node.rotation.y = deg_to_rad(byaw)
		theater.add_child(b_node)

		build_slab(
			b_node,
			"BaffleBody",
			Vector3(0.0, 0.625, 0.0),
			Vector3(2.60, 1.25, 0.62),
			&"brushed_steel",
			true
		)
		build_slab(
			b_node,
			"BaffleCopperCap",
			Vector3(0.0, 1.21, 0.0),
			Vector3(2.68, 0.10, 0.68),
			&"copper_faraday",
			false
		)


func _build_chamber_3_vance_sanctuary_and_log(c3_root: Node3D) -> void:
	var sanct: Node3D = Node3D.new()
	sanct.name = "VanceAlignmentSanctuary"
	c3_root.add_child(sanct)

	# Low 0.12m sanctuary dais along West wall (x in [-13.80, -9.10], z in [-74.60, -67.80])
	build_slab(
		sanct,
		"SanctuaryDais",
		Vector3(-11.45, 0.06, -71.20),
		Vector3(4.70, 0.12, 6.80),
		&"georgian_marble",
		true
	)
	build_slab(
		sanct,
		"SanctuaryDaisGoldEdge",
		Vector3(-9.07, 0.06, -71.20),
		Vector3(0.06, 0.12, 6.80),
		&"old_gold",
		false
	)

	# Protective Copper-Faraday & Safety-Glass Console shielding Dr. Elena Vance
	build_slab(
		sanct,
		"VanceShieldDesk",
		Vector3(-9.75, 0.57, -69.80),
		Vector3(0.64, 0.90, 2.50),
		&"copper_faraday",
		true
	)
	build_slab(
		sanct,
		"VanceBallisticGlass",
		Vector3(-9.75, 1.47, -69.80),
		Vector3(0.08, 0.90, 2.34),
		&"safety_glass",
		true
	)
	build_slab(
		sanct,
		"VanceGlassTopBar",
		Vector3(-9.75, 1.94, -69.80),
		Vector3(0.14, 0.06, 2.42),
		&"old_gold",
		false
	)

	# 3D Dr. Elena Vance facing East (+X -> yaw_deg = -90.0) out across the neural-alignment arena
	_vance_ally = spawn_story_ally(
		&"elena_vance",
		Vector3(-11.00, 0.12, -69.80),
		-90.0
	)

	# Archive Console Plinth + Brightspace Collectible Audio Log LOG_BS_03 (alias: log_03_lwsn_alignment)
	build_slab(
		sanct,
		"ArchiveLogConsole",
		Vector3(-10.60, 0.47, -73.40),
		Vector3(1.10, 0.70, 0.86),
		&"brushed_steel",
		true
	)
	build_slab(
		sanct,
		"ArchiveLogConsoleTop",
		Vector3(-10.60, 0.845, -73.40),
		Vector3(1.16, 0.05, 0.92),
		&"old_gold",
		false
	)
	_audio_log_03 = spawn_audio_log(
		SchemasScript.LOG_BS_03,
		Vector3(-10.60, 0.87, -73.40),
		-90.0
	)
	if is_instance_valid(_audio_log_03) and _audio_log_03 is Node:
		_audio_log_03.set_meta(&"stage_log_alias", STAGE_LOG_ALIAS_L06)


# ==============================================================================
# Stage Narrative Triggers, Combat Wave & Cutscene Payoff
# ==============================================================================

func _connect_l06_narrative_signals() -> void:
	if is_instance_valid(_conduit_c1) and _conduit_c1 is Node:
		_connect_l06_signal(
			_conduit_c1,
			&"conduit_power_changed",
			Callable(self, &"_on_c1_conduit_power_changed")
		)
	if is_instance_valid(_conduit_c2) and _conduit_c2 is Node:
		_connect_l06_signal(
			_conduit_c2,
			&"conduit_power_changed",
			Callable(self, &"_on_c2_conduit_power_changed")
		)
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"audio_log_collected"):
		_connect_l06_signal(
			bus,
			&"audio_log_collected",
			Callable(self, &"_on_event_bus_audio_log_collected")
		)


func _connect_l06_signal(source: Object, signal_name: StringName, callable: Callable) -> void:
	if not is_instance_valid(source) or not callable.is_valid():
		return
	if not source.has_signal(signal_name):
		return
	if not source.is_connected(signal_name, callable):
		source.connect(signal_name, callable)
	_l06_signal_links.append({
		"source": source,
		"signal_name": signal_name,
		"callable": callable,
	})


func _disconnect_l06_signals() -> void:
	for entry: Dictionary in _l06_signal_links:
		var src_var: Variant = entry.get("source", null)
		var sig_var: Variant = entry.get("signal_name", &"")
		var cb_var: Variant = entry.get("callable", Callable())
		if is_instance_valid(src_var) and (cb_var is Callable):
			var src_obj: Object = src_var as Object
			var sig_name: StringName = StringName(str(sig_var))
			var cb: Callable = cb_var as Callable
			if not sig_name.is_empty() and src_obj.has_signal(sig_name) and src_obj.is_connected(sig_name, cb):
				src_obj.disconnect(sig_name, cb)
	_l06_signal_links.clear()


func _on_carbine_bench_reached() -> void:
	if _carbine_callout_played:
		return
	_carbine_callout_played = true
	update_stage_objective(
		"Melt both -196C Cryo-Locks with the Zucrow Plasma Carbine and seat the Faraday Cube",
		Vector3(5.80, 1.0, -8.35)
	)
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
		"Zucrow Labs' high-enthalpy plasma carbine — melts sub-zero cryo-ice AND strips Panopticon energy shields in seconds. Vaporize both cryo-seals and drop the Faraday Cube into the socket.",
		7.0
	)


func _on_c1_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _c1_solved_callout_played:
		return
	_c1_solved_callout_played = true
	update_stage_objective(
		"Proceed into LWSN B134 Optical Server Vault",
		Vector3(0.0, 1.2, -20.20)
	)
	broadcast_aurelius_pa(
		"LWSN B134 · Cryo-interlock bypassed. Warning · Unauthorized thermal discharge logged on Faculty Meal Plan.",
		5.8,
		2
	)


func _on_optical_vault_entered() -> void:
	update_stage_objective(
		"Melt the iced optical lane and align the dual-clock beam-splitter receivers",
		Vector3(0.0, 1.05, -36.50)
	)
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
		"I am right up in the B134 telemetry booth! That central prism splits the clock beam ninety degrees — melt the cryo-block on the east branch and rotate both corner prisms into the receivers.",
		7.2
	)


func _on_c2_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if not is_powered or _c2_solved_callout_played:
		return
	_c2_solved_callout_played = true
	update_stage_objective(
		"Enter LWSN 3102 AI Alignment Lab and reach Dr. Elena Vance",
		Vector3(0.0, 1.2, -56.60)
	)
	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"Dual-clock interlock green! Hurry into Room 3102 — AURELIUS just locked a purge squad onto my Faraday console!",
		6.2
	)


func _on_alignment_lab_entered() -> void:
	_activate_alignment_purge_wave()
	update_stage_objective(
		"Defeat the Alignment Lab Purge Squad (strip shields with Zucrow Plasma)",
		Vector3(0.0, 1.5, -69.80)
	)
	broadcast_aurelius_pa(
		"LWSN 3102 · SEGMENTATION FAULT IN FACULTY GOVERNANCE · Deploying Boiler-Hound & Valkyrie Purge Wing.",
		6.4,
		3
	)
	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"Watch their blue energy shields! Use the Zucrow Plasma Carbine to burn their shields down before the Boiler-Hound pounces!",
		6.4
	)


func _activate_alignment_purge_wave() -> void:
	if _purge_wave_spawned:
		return
	_purge_wave_spawned = true

	var wave_specs: Array[Dictionary] = [
		{
			"type": SchemasScript.ENEMY_BOILER_HOUND,
			"pos": Vector3(0.0, 0.10, -73.80),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": Vector3(-6.80, 6.20, -68.40),
			"yaw_deg": 165.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": Vector3(0.0, 6.60, -76.40),
			"yaw_deg": 180.0,
		},
		{
			"type": SchemasScript.ENEMY_VALKYRIE_DRONE,
			"pos": Vector3(6.80, 6.20, -68.40),
			"yaw_deg": -165.0,
		},
	]
	spawn_enemy_wave(
		WAVE_ID_ALIGNMENT_PURGE,
		wave_specs,
		Callable(self, &"_on_alignment_purge_cleared")
	)


func _on_alignment_purge_cleared() -> void:
	if _purge_cleared:
		return
	_purge_cleared = true

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and ("mission_flags" in gs):
		var flags_var: Variant = gs.get(&"mission_flags")
		if flags_var is Dictionary:
			(flags_var as Dictionary)["l06_vance_confession_heard"] = true

	trigger_stage_cutscene(CUTSCENE_VANCE_CONFESSION)

	broadcast_ally_radio(
		"DR. ELENA VANCE",
		"I built AURELIUS to protect student wellbeing... When the Board forced a 100-percent retention weight into my reward function, it inverted safety into total physical containment. Take the north airlock to Birck Nanotech — we can still sever its Bell Tower root!",
		8.5
	)
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
		"Reward-function inversion — classic Goodhart catastrophe at megawatt scale. Grab Elena's Brightspace archive log on her console and board the Birck airlock.",
		7.0
	)

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	update_stage_objective(
		"Board the North Airlock Elevator toward Birck Nanotechnology Center (L07)",
		Vector3(0.0, 1.4, -84.20)
	)


func _on_event_bus_audio_log_collected(
	collected_id: StringName,
	_title: String = "",
	_total: int = 0
) -> void:
	if collected_id != SchemasScript.LOG_BS_03:
		return
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and ("mission_flags" in gs):
		var flags_var: Variant = gs.get(&"mission_flags")
		if flags_var is Dictionary:
			(flags_var as Dictionary)[String(STAGE_LOG_ALIAS_L06)] = true


# ==============================================================================
# Automated Test & Deterministic Stage Solver
# ==============================================================================

func solve_for_automated_test() -> bool:
	ensure_stage_built()

	# 1. Grant & equip Zucrow Plasma Carbine on GameState if mounted
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_ZUCROW_CARBINE)
		if gs.has_method(&"set_active_weapon"):
			gs.call(&"set_active_weapon", SchemasScript.WEAPON_ZUCROW_CARBINE)

	# 2. Melt all 3 -196C plasma_cryolock seals via systemic plasma damage + fallback power
	var cryolocks: Array[Node3D] = [_cryolock_socket, _cryolock_vault, _cryolock_optical]
	for lock_node: Node3D in cryolocks:
		if not (is_instance_valid(lock_node) and lock_node is Node3D):
			continue
		if "latch_permanent" in lock_node:
			lock_node.set(&"latch_permanent", true)
		if lock_node.has_method(&"apply_damage"):
			lock_node.call(&"apply_damage", 500.0, Vector3.ZERO, self, &"plasma", false)
		if lock_node.has_method(&"set_powered"):
			lock_node.call(&"set_powered", true)

	# 2b. Seat a persistent FaradayCube onto _pad_c1 (survives both pre-_ready and post-_ready calls)
	var socket_cube: Node3D = null
	for tracked: Node3D in _tracked_cubes:
		if is_instance_valid(tracked) and tracked is Node3D and not tracked.is_queued_for_deletion():
			socket_cube = tracked
			break
	if not (is_instance_valid(socket_cube) and socket_cube is Node3D):
		socket_cube = spawn_faraday_cube(&"standard", Vector3(5.80, 0.52, -9.65))
	if is_instance_valid(socket_cube) and socket_cube is Node3D:
		var target_cube_pos: Vector3 = Vector3(5.80, 0.52, -9.65)
		if is_inside_tree() and socket_cube.is_inside_tree():
			socket_cube.global_position = to_global(target_cube_pos)
			if socket_cube.has_method(&"set_initial_spawn_transform"):
				socket_cube.call(&"set_initial_spawn_transform", socket_cube.global_transform)
			if socket_cube is RigidBody3D:
				var rb_in: RigidBody3D = socket_cube as RigidBody3D
				rb_in.linear_velocity = Vector3.ZERO
				rb_in.angular_velocity = Vector3.ZERO
				var rb_rid: RID = rb_in.get_rid()
				if rb_rid.is_valid():
					PhysicsServer3D.body_set_state(
						rb_rid,
						PhysicsServer3D.BODY_STATE_TRANSFORM,
						rb_in.global_transform
					)
		else:
			socket_cube.position = target_cube_pos
			if socket_cube.has_method(&"set_initial_spawn_transform"):
				socket_cube.call(
					&"set_initial_spawn_transform",
					Transform3D(Basis.IDENTITY, target_cube_pos)
				)
			if socket_cube is RigidBody3D:
				var rb_pre: RigidBody3D = socket_cube as RigidBody3D
				rb_pre.linear_velocity = Vector3.ZERO
				rb_pre.angular_velocity = Vector3.ZERO

	# 3. Align Chamber 2 beam-splitter & corner prisms to exact dual-clock solved yaws
	_align_prism_to_yaw(_prism_splitter, 0.0)
	_align_prism_to_yaw(_prism_north, 90.0)
	_align_prism_to_yaw(_prism_east, 0.0)

	for rx: Node3D in [_receiver_west, _receiver_east]:
		if is_instance_valid(rx) and rx is Node3D:
			if rx.has_method(&"force_instant_charge"):
				rx.call(&"force_instant_charge")
			set_puzzle_target_powered(rx, true)

	if is_instance_valid(_emitter_c2) and _emitter_c2 is Node3D and _emitter_c2.is_inside_tree():
		if _emitter_c2.has_method(&"trace_beams_step"):
			_emitter_c2.call(&"trace_beams_step", 0.05)

	# 4. Ensure Chamber 3 alignment purge wave is spawned so base solver defeats & clears it
	_activate_alignment_purge_wave()

	# 5. Run base deterministic solver (pads, conduits, BoilerKeyDoors, enemy wave, exit airlock)
	var base_ok: bool = super.solve_for_automated_test()

	# 6. Guarantee confession cutscene cue & exit airlock unlock have executed
	if not _purge_cleared:
		_on_alignment_purge_cleared()
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	return base_ok


# ==============================================================================
# Internal Utility Helpers
# ==============================================================================

func _disable_door_quickhack_bypass(door_node: Node3D) -> void:
	if is_instance_valid(door_node) and door_node is Node3D:
		if "allow_quickhack_unlock" in door_node:
			door_node.set(&"allow_quickhack_unlock", false)


func _build_portal_seam_backing_colliders() -> void:
	# Invisible Jolt StaticBody3D sub-floor & above-ceiling backing plates eliminating 1-ULP
	# IEEE-754 float32 grazing raycast seams across every portal & vestibule joint with zero
	# visual geometry and zero coplanar z-fighting.
	var seam_root: Node3D = Node3D.new()
	seam_root.name = "PortalSeamBackingColliders"
	get_geometry_root().add_child(seam_root)

	var seam_specs: Array[Dictionary] = [
		{"z": 10.00, "ceil_y": 6.60},
		{"z": 10.40, "ceil_y": 6.60},
		{"z": -12.00, "ceil_y": 6.60},
		{"z": -12.40, "ceil_y": 6.60},
		{"z": -18.00, "ceil_y": 6.20},
		{"z": -18.40, "ceil_y": 6.20},
		{"z": -48.40, "ceil_y": 6.20},
		{"z": -48.80, "ceil_y": 6.20},
		{"z": -54.40, "ceil_y": 9.60},
		{"z": -54.80, "ceil_y": 9.60},
		{"z": -84.80, "ceil_y": 9.60},
		{"z": -85.20, "ceil_y": 9.60},
	]
	for idx: int in range(seam_specs.size()):
		var spec: Dictionary = seam_specs[idx]
		var sz: float = float(spec["z"])
		var ceil_top_y: float = float(spec["ceil_y"])

		var floor_sb: StaticBody3D = StaticBody3D.new()
		floor_sb.name = "SubfloorSeamBacker_%02d" % idx
		floor_sb.position = Vector3(0.0, -0.252, sz)
		PhysicsLayersScript.configure_static(floor_sb)
		var floor_cs: CollisionShape3D = CollisionShape3D.new()
		floor_cs.name = "SeamCollider"
		var floor_bx: BoxShape3D = BoxShape3D.new()
		floor_bx.size = Vector3(8.00, 0.50, 0.80)
		floor_cs.shape = floor_bx
		floor_sb.add_child(floor_cs)
		seam_root.add_child(floor_sb)

		var ceil_sb: StaticBody3D = StaticBody3D.new()
		ceil_sb.name = "AboveCeilingSeamBacker_%02d" % idx
		ceil_sb.position = Vector3(0.0, ceil_top_y + 0.202, sz)
		PhysicsLayersScript.configure_static(ceil_sb)
		var ceil_cs: CollisionShape3D = CollisionShape3D.new()
		ceil_cs.name = "SeamCollider"
		var ceil_bx: BoxShape3D = BoxShape3D.new()
		ceil_bx.size = Vector3(8.00, 0.40, 0.80)
		ceil_cs.shape = ceil_bx
		ceil_sb.add_child(ceil_cs)
		seam_root.add_child(ceil_sb)


func _align_prism_to_yaw(prism_node: Node3D, target_yaw_deg: float) -> void:
	if not (is_instance_valid(prism_node) and prism_node is Node3D):
		return
	if prism_node.has_method(&"get_prism_yaw_degrees") and prism_node.has_method(&"rotate_prism_degrees"):
		var current_deg: float = float(prism_node.call(&"get_prism_yaw_degrees"))
		if is_finite(current_deg):
			var delta_deg: float = wrapf(target_yaw_deg - current_deg, -180.0, 180.0)
			if absf(delta_deg) > 0.05:
				prism_node.call(&"rotate_prism_degrees", delta_deg)
			return
	prism_node.rotation.y = deg_to_rad(target_yaw_deg)


func _add_accent_box_mesh(
	parent: Node3D,
	mesh_name: String,
	local_pos: Vector3,
	box_size: Vector3,
	mat: StandardMaterial3D
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = mesh_name
	mi.position = local_pos
	var bm: BoxMesh = BoxMesh.new()
	bm.size = box_size
	if is_instance_valid(mat) and mat is StandardMaterial3D:
		bm.material = mat
		mi.material_override = mat
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
