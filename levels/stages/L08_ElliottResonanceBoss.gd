class_name L08_ElliottResonanceBoss
extends "res://levels/CampaignStageBase.gd"
## Level L08 · Mandatory Attendance
## Act II · Elliott Hall of Music · MAESTRO-VI Auditorium
##
## Three-Zone Watertight Architecture & Systemic Puzzle-Boss Progression:
##   Zone 1: Elliott Art Deco Limestone & Brass Vestibule (z in [-18.00 .. +6.00])
##           Claim the Lorentz Railgun and pierce the sealed Proctor Booth dielectric window + breaker.
##   Zone 2: Stage Fly-Loft Double-Pierce Catwalks (z in [-48.00 .. -18.40])
##           Prof. Witt projection booth + twin enclosed crimson hardlight waveguide double-pierce lanes.
##   Zone 3: 6,005-Seat Elliott Auditorium & MAESTRO-VI Pipe-Organ Mid-Boss (z in [-104.40 .. -48.40])
##           Phase 1: Twin stage spotlight LaserRelayPuzzle chains + 2 Valkyrie drones collapse Harmonic Shield.
##           Phase 2: Twin armored stage lifts raise rail_breaker couplings + 2 Hot-Box Mortars + 2 Star-Stalkers
##                    + periodic 7.2s acoustic shockwaves blocked by 2 companion_boiler FaradayCube domes.

enum BossState {
	INACTIVE = 0,
	PHASE_1_SHIELD = 1,
	PHASE_2_EXPOSED = 2,
	DEFEATED = 3,
}

const BOSS_DISPLAY_NAME: String = "MAESTRO-VI · PIPE ORGAN"
const BOSS_MAX_HP: float = 1200.0
const BOSS_MAX_SHIELD: float = 400.0
const BOSS_SHIELD_STEP: float = 200.0
const BOSS_TARGET_HP_STEP: float = 300.0

const SHOCKWAVE_INTERVAL_SEC: float = 7.2
const SHOCKWAVE_TELEGRAPH_SEC: float = 1.8
const SHOCKWAVE_DAMAGE_EMP: float = 24.0
const FARADAY_DOME_PROTECT_RADIUS_M: float = 2.85
const AUDITORIUM_NORTH_ENTRY_Z: float = -48.40
const AUDITORIUM_MEZZANINE_SAFE_Z: float = -54.60

const WEST_FARADAY_HOME_POS: Vector3 = Vector3(-6.80, 0.40, -75.00)
const EAST_FARADAY_HOME_POS: Vector3 = Vector3(6.80, 0.40, -75.00)

const RAILGUN_FULL_MAG: int = 5
const RAILGUN_FULL_RESERVE: int = 25
const RAILGUN_EMERGENCY_MAG: int = 5
const RAILGUN_EMERGENCY_RESERVE: int = 10
const RAILGUN_EMPTY_GRACE_SEC: float = 1.5

const LIFT_ELEVATE_DURATION_SEC: float = 1.4
const COUPLING_HIDDEN_Y: float = 0.45
const COUPLING_RAISED_Y: float = 2.65
const LIFT_PLINTH_HEIGHT_M: float = 2.25
const LIFT_PLINTH_HIDDEN_CENTER_Y: float = -1.075
const LIFT_PLINTH_RAISED_CENTER_Y: float = 1.125

const SPOTLIGHT_NODE_BASE_Y: float = 1.60
const SPOTLIGHT_BEAM_LOCAL_H: float = 1.05


## Selective-permeability proxy for the Proctor Booth bullet-resistant dielectric window.
## Blocks player, enemies, and standard kinetic/plasma/cryo weapons while allowing
## Lorentz Railgun piercing shots (damage_type == &"railgun") to pass cleanly.
class _DielectricGlassProxy extends Node:
	var is_damageable: bool = true

	func apply_damage(
		amount: float,
		_hit_pos: Vector3 = Vector3.ZERO,
		_source: Node = null,
		damage_type: StringName = &"kinetic",
		_is_wp: bool = false
	) -> float:
		if not is_finite(amount) or amount <= 0.0:
			return 0.0
		if damage_type == &"railgun":
			return 0.01
		return 0.0


# ==============================================================================
# Stage Entity & Puzzle Handles
# ==============================================================================
var _railgun_workbench: Node3D = null
var _proctor_glass_body: StaticBody3D = null
var _proctor_glass_proxy: _DielectricGlassProxy = null
var _proctor_breaker: Node3D = null
var _vestibule_conduit: Node3D = null
var _door_z1_z2: Node3D = null

var _witt_booth: Node3D = null
var _west_fly_gate: Node3D = null
var _east_fly_gate: Node3D = null
var _west_fly_breaker: Node3D = null
var _east_fly_breaker: Node3D = null
var _fly_conduit: Node3D = null
var _door_z2_z3: Node3D = null

var _west_faraday_cube: Node3D = null
var _east_faraday_cube: Node3D = null

var _west_laser_emitter: Node3D = null
var _west_laser_prism: Node3D = null
var _west_laser_receiver: Node3D = null
var _east_laser_emitter: Node3D = null
var _east_laser_prism: Node3D = null
var _east_laser_receiver: Node3D = null
var _spotlight_conduit: Node3D = null

var _west_hatch_cap: StaticBody3D = null
var _east_hatch_cap: StaticBody3D = null
var _west_lift_plinth: StaticBody3D = null
var _east_lift_plinth: StaticBody3D = null
var _west_organ_coupling: Node3D = null
var _east_organ_coupling: Node3D = null

# ==============================================================================
# MAESTRO-VI Visuals, Lights & Boss State Machine
# ==============================================================================
var _organ_root: Node3D = null
var _organ_core_mesh: MeshInstance3D = null
var _organ_core_mat: StandardMaterial3D = null
var _organ_core_light: OmniLight3D = null
var _harmonic_shield_mesh: MeshInstance3D = null
var _harmonic_shield_mat: StandardMaterial3D = null
var _shockwave_ring_mesh: MeshInstance3D = null
var _shockwave_ring_mat: StandardMaterial3D = null

var _boss_state: int = BossState.INACTIVE
var _boss_bar_active: bool = false
var _boss_hp: float = BOSS_MAX_HP
var _boss_shield: float = BOSS_MAX_SHIELD

var _lift_progress: float = 0.0
var _shockwave_cycle_timer: float = 0.0
var _shockwave_timer: float:
	get:
		return _shockwave_cycle_timer
	set(value):
		_shockwave_cycle_timer = value
var _shockwave_flash_timer: float = 0.0
var _railgun_empty_timer: float = 0.0
var _organ_anim_time: float = 0.0
var _is_solving_for_test: bool = false

var _p2_west_coupling_done: bool = false
var _p2_east_coupling_done: bool = false
var _p2_west_mortar_done: bool = false
var _p2_east_mortar_done: bool = false

var _p1_valkyrie_enemies: Array[Node3D] = []
var _p2_mortar_enemies: Array[Node3D] = []
var _p2_stalker_enemies: Array[Node3D] = []
var _west_mortar_enemy: Node3D = null
var _east_mortar_enemy: Node3D = null


# ==============================================================================
# Identity & Lifecycle
# ==============================================================================

func _init() -> void:
	level_id = &"L08"
	level_index = 8
	stage_title = "Mandatory Attendance"
	stage_subtitle = "ACT II · ELLIOTT HALL OF MUSIC · MAESTRO-VI AUDITORIUM"
	is_outdoor_stage = false


func _process(delta: float) -> void:
	super._process(delta)
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	_organ_anim_time += dt

	if not _is_solving_for_test:
		_step_railgun_softlock_guard(dt)

	if _boss_state == BossState.PHASE_1_SHIELD:
		_animate_organ_phase_1()
	elif _boss_state == BossState.PHASE_2_EXPOSED:
		_step_phase_2_lifts(dt)
		_poll_phase_2_targets()
		if _boss_state == BossState.PHASE_2_EXPOSED:
			_step_phase_2_shockwaves(dt)
	elif _boss_state == BossState.INACTIVE:
		_animate_organ_idle()


func _exit_tree() -> void:
	if _boss_bar_active:
		_emit_boss_health(BOSS_DISPLAY_NAME, 0.0, BOSS_MAX_HP, 0.0, BOSS_MAX_SHIELD, 1)
		_boss_bar_active = false

	if is_instance_valid(_proctor_glass_body) and _proctor_glass_body is StaticBody3D:
		if _proctor_glass_body.has_meta(&"damage_owner"):
			_proctor_glass_body.remove_meta(&"damage_owner")

	_p1_valkyrie_enemies.clear()
	_p2_mortar_enemies.clear()
	_p2_stalker_enemies.clear()
	_west_mortar_enemy = null
	_east_mortar_enemy = null
	_proctor_glass_body = null
	_proctor_glass_proxy = null
	_organ_core_mat = null
	_harmonic_shield_mat = null
	_shockwave_ring_mat = null

	super._exit_tree()


# ==============================================================================
# Master Stage Construction
# ==============================================================================

func _build_stage() -> void:
	_build_zone1_elliott_vestibule()
	_build_zone2_stage_fly_loft()
	_build_zone3_elliott_auditorium()
	_enforce_shadowless_local_lights(self)


# ==============================================================================
# Zone 1 · Elliott Art Deco Limestone & Brass Vestibule
# Interior: x in [-9.00 .. +9.00], y in [0.00 .. +6.00], z in [-18.00 .. +6.00]
# ==============================================================================

func _build_zone1_elliott_vestibule() -> void:
	var geo_root: Node3D = get_geometry_root()

	# 1. Sealed Chamber Shell (South & North open for flush airlock and bulkhead door)
	var z1_chamber: Node3D = build_sealed_chamber(
		"Zone1_ElliottVestibule",
		Vector3(0.0, 0.0, -6.00),
		Vector3(18.00, 6.00, 24.00),
		&"georgian_marble",
		&"limestone",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# 2. South Entry Airlock Wall at z = +6.20 (z in [+6.00 .. +6.40], 0.00mm flush seam)
	entry_airlock = mount_flush_airlock_elevator(
		geo_root,
		Vector3(0.0, 0.0, 6.20),
		18.80,
		6.00,
		180.0,
		&"L08",
		true,
		&"limestone"
	)
	build_slab(
		z1_chamber,
		"SouthEntryFloorCap",
		Vector3(0.0, -0.25, 6.20),
		Vector3(18.80, 0.50, 0.40),
		&"georgian_marble",
		true
	)
	build_slab(
		z1_chamber,
		"SouthEntryCeilingCap",
		Vector3(0.0, 6.20, 6.20),
		Vector3(18.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	# 3. Initial Spawn Checkpoint
	register_checkpoint(&"spawn", Vector3(0.0, 0.05, 3.40), 0.0)

	# 4. Art Deco Lobby Detailing (flush terrazzo & brass floor inlays, fluted pilasters, chandeliers)
	_build_zone1_art_deco_detailing(z1_chamber)

	# 5. Entry PA & Objective Trigger
	create_trigger_volume(
		"Trigger_Z1_VestibuleEntryPA",
		Vector3(0.0, 1.60, 1.90),
		Vector3(16.00, 3.20, 3.80),
		Callable(self, &"_on_vestibule_entry_triggered"),
		true
	)

	# 6. Lorentz Railgun Requisition Workbench on flush crimson & brass inlay
	build_slab(
		z1_chamber,
		"RailgunBenchCarpetTrim",
		Vector3(-4.20, 0.004, -4.50),
		Vector3(3.40, 0.008, 2.40),
		&"old_gold",
		false
	)
	build_slab(
		z1_chamber,
		"RailgunBenchCarpetInner",
		Vector3(-4.20, 0.007, -4.50),
		Vector3(3.16, 0.008, 2.16),
		&"crimson_trim",
		false
	)
	build_slab(
		z1_chamber,
		"RailgunDisplayStanchion",
		Vector3(-5.55, 1.15, -5.28),
		Vector3(2.20, 2.30, 0.24),
		&"acoustic_oak",
		true
	)
	build_slab(
		z1_chamber,
		"RailgunDisplayBrassFrame",
		Vector3(-5.50, 1.45, -5.15),
		Vector3(1.88, 1.10, 0.04),
		&"old_gold",
		false
	)
	_railgun_workbench = spawn_workbench(
		Vector3(-4.20, 0.0, -4.50),
		30.0,
		SchemasScript.WEAPON_LORENTZ_RAILGUN
	)
	spawn_chamber_light(
		get_lights_root(),
		Vector3(-4.20, 3.40, -4.50),
		Color(1.0, 0.86, 0.58),
		1.85,
		9.5
	)
	create_trigger_volume(
		"Trigger_Z1_RailgunClaimed",
		Vector3(-4.20, 1.30, -4.50),
		Vector3(4.20, 2.60, 4.20),
		Callable(self, &"_on_railgun_bench_approached"),
		true
	)

	# 7. Sealed Ticket Proctor Booth (x in [+4.20 .. +9.00], z in [-14.00 .. -7.00], y in [0.00 .. +6.00])
	_build_zone1_proctor_booth(z1_chamber)

	# 8. Flush Door into Zone 2 at z = -18.20 (seals Zone 1 North & Zone 2 South with 0.00mm seam)
	_door_z1_z2 = mount_flush_boiler_door(
		geo_root,
		Vector3(0.0, 0.0, -18.20),
		22.80,
		10.50,
		0.0,
		&"DOOR_L08_FLY_LOFT",
		"Fly-Loft Rigging Gallery",
		true,
		&"limestone"
	)
	if is_instance_valid(_door_z1_z2) and ("allow_quickhack_unlock" in _door_z1_z2):
		_door_z1_z2.set(&"allow_quickhack_unlock", false)
	if is_instance_valid(_door_z1_z2) and _door_z1_z2.has_signal(&"door_unlocked"):
		_track_and_connect_signal(
			_door_z1_z2,
			&"door_unlocked",
			Callable(self, &"_on_vestibule_door_unlocked")
		)

	build_slab(
		z1_chamber,
		"Z1Z2_FloorSeamCap",
		Vector3(0.0, -0.25, -18.20),
		Vector3(22.80, 0.50, 0.40),
		&"georgian_marble",
		true
	)
	build_slab(
		z1_chamber,
		"Z1Z2_UpperCeilingSeamCap",
		Vector3(0.0, 10.70, -18.20),
		Vector3(22.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	var z1_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(6.50, 1.25, -10.50),
		Vector3(6.50, 0.05, -10.50),
		Vector3(3.60, 0.05, -10.50),
		Vector3(3.60, 0.05, -17.86),
		Vector3(1.45, 0.05, -17.86),
		Vector3(1.45, 1.50, -17.98),
	])
	_vestibule_conduit = spawn_conduit_line(
		z1_waypoints,
		[_proctor_breaker],
		[_door_z1_z2],
		&"AND"
	)
	spawn_signboard(
		"ELLIOTT VESTIBULE · DIELECTRIC PIERCE",
		_vestibule_conduit,
		Vector3(-3.10, 2.10, -17.92),
		0.0
	)


func _build_zone1_art_deco_detailing(z1_chamber: Node3D) -> void:
	# Recessed/flush terrazzo & brass Art Deco aisle bands (with_collider = false for smooth footing)
	build_slab(
		z1_chamber,
		"LobbyCenterTerrazzoRunner",
		Vector3(0.0, 0.003, -6.00),
		Vector3(4.20, 0.006, 22.40),
		&"terrazzo",
		false
	)
	for side_sign: float in [-1.0, 1.0]:
		build_slab(
			z1_chamber,
			"LobbyBrassRunner_%s" % ("W" if side_sign < 0.0 else "E"),
			Vector3(side_sign * 2.16, 0.005, -6.00),
			Vector3(0.12, 0.008, 22.40),
			&"old_gold",
			false
		)

	for rib_idx: int in range(6):
		var z_rib: float = 3.50 - float(rib_idx) * 3.80
		build_slab(
			z1_chamber,
			"LobbyChevronBand_%02d" % rib_idx,
			Vector3(0.0, 0.005, z_rib),
			Vector3(4.08, 0.008, 0.14),
			&"old_gold",
			false
		)

	# Grounded Art Deco fluted pilasters along West wall (all 5 bays) & East wall (outside proctor booth)
	var west_pilaster_zs: Array[float] = [3.60, -1.20, -6.00, -10.80, -15.60]
	for i: int in range(west_pilaster_zs.size()):
		var pz: float = west_pilaster_zs[i]
		build_slab(
			z1_chamber,
			"WestPilasterCore_%02d" % i,
			Vector3(-8.82, 3.00, pz),
			Vector3(0.36, 6.00, 0.72),
			&"georgian_marble",
			true
		)
		build_slab(
			z1_chamber,
			"WestPilasterBrassFlute_%02d" % i,
			Vector3(-8.62, 3.00, pz),
			Vector3(0.05, 5.60, 0.22),
			&"old_gold",
			false
		)

	var east_pilaster_zs: Array[float] = [3.60, -1.20, -5.60, -15.60]
	for j: int in range(east_pilaster_zs.size()):
		var ez: float = east_pilaster_zs[j]
		build_slab(
			z1_chamber,
			"EastPilasterCore_%02d" % j,
			Vector3(8.82, 3.00, ez),
			Vector3(0.36, 6.00, 0.72),
			&"georgian_marble",
			true
		)
		build_slab(
			z1_chamber,
			"EastPilasterBrassFlute_%02d" % j,
			Vector3(8.62, 3.00, ez),
			Vector3(0.05, 5.60, 0.22),
			&"old_gold",
			false
		)

	# Perimeter Art Deco brass marquee cornice along ceiling
	build_slab(
		z1_chamber,
		"MarqueeCorniceWest",
		Vector3(-8.88, 5.86, -6.00),
		Vector3(0.24, 0.28, 24.00),
		&"old_gold",
		false
	)
	build_slab(
		z1_chamber,
		"MarqueeCorniceEast",
		Vector3(8.88, 5.86, -6.00),
		Vector3(0.24, 0.28, 24.00),
		&"old_gold",
		false
	)
	build_slab(
		z1_chamber,
		"NorthProsceniumMarqueePlaque",
		Vector3(0.0, 3.65, -17.94),
		Vector3(5.60, 0.56, 0.08),
		&"old_gold",
		false
	)

	# 3 Ceiling-mounted Art Deco brass & glass chandeliers + shadowless warm OmniLight3D nodes
	var chandelier_zs: Array[float] = [1.50, -6.00, -13.50]
	for c_idx: int in range(chandelier_zs.size()):
		var cz: float = chandelier_zs[c_idx]
		build_slab(
			z1_chamber,
			"ChandelierStem_%02d" % c_idx,
			Vector3(0.0, 5.65, cz),
			Vector3(0.14, 0.70, 0.14),
			&"old_gold",
			false
		)
		build_slab(
			z1_chamber,
			"ChandelierTierUpper_%02d" % c_idx,
			Vector3(0.0, 5.32, cz),
			Vector3(1.50, 0.18, 1.50),
			&"old_gold",
			false
		)
		build_slab(
			z1_chamber,
			"ChandelierTierGlass_%02d" % c_idx,
			Vector3(0.0, 5.12, cz),
			Vector3(1.05, 0.22, 1.05),
			&"safety_glass",
			false
		)
		spawn_chamber_light(
			get_lights_root(),
			Vector3(0.0, 4.75, cz),
			Color(1.0, 0.91, 0.74),
			1.55,
			15.0
		)


func _build_zone1_proctor_booth(z1_chamber: Node3D) -> void:
	var booth_group: Node3D = Node3D.new()
	booth_group.name = "SealedTicketProctorBooth"
	z1_chamber.add_child(booth_group)

	# Completely sealed perimeter walls: South z = -7.15, North z = -13.85, West x = +4.35, East = Zone 1 wall x = +9.00
	build_slab(
		booth_group,
		"ProctorSouthWall",
		Vector3(6.60, 3.00, -7.15),
		Vector3(4.80, 6.00, 0.30),
		&"limestone",
		true
	)
	build_slab(
		booth_group,
		"ProctorNorthWall",
		Vector3(6.60, 3.00, -13.85),
		Vector3(4.80, 6.00, 0.30),
		&"limestone",
		true
	)

	# West ticket wall up to y = 3.80 with 3.20m x 1.80m window opening (sill y = 1.00, center y = 1.90, z = -10.50)
	build_partition_wall_with_opening(
		booth_group,
		"ProctorWestTicketWall",
		Vector3(4.35, 0.0, -10.50),
		6.40,
		3.80,
		0.30,
		-90.0,
		3.20,
		1.80,
		0.0,
		1.00,
		&"limestone",
		&"old_gold"
	)
	# Upper solid spandrel y = 3.80 .. 6.00 sealing booth to Zone 1 ceiling
	build_slab(
		booth_group,
		"ProctorWestUpperSpandrel",
		Vector3(4.35, 4.90, -10.50),
		Vector3(0.30, 2.20, 6.40),
		&"limestone",
		true
	)
	# Brass ticket counter ledge
	build_slab(
		booth_group,
		"ProctorTicketCounterLedge",
		Vector3(4.28, 0.98, -10.50),
		Vector3(0.48, 0.06, 3.50),
		&"old_gold",
		true
	)

	# Bullet-resistant Dielectric Barrier sealing the 3.20m x 1.80m ticket window
	_proctor_glass_body = StaticBody3D.new()
	_proctor_glass_body.name = "ProctorDielectricBarrier"
	_proctor_glass_body.position = Vector3(4.35, 1.90, -10.50)
	_proctor_glass_body.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS
	_proctor_glass_body.collision_mask = 0

	var glass_col: CollisionShape3D = CollisionShape3D.new()
	glass_col.name = "DielectricBarrierShape"
	var glass_box: BoxShape3D = BoxShape3D.new()
	glass_box.size = Vector3(0.08, 1.80, 3.20)
	glass_col.shape = glass_box
	_proctor_glass_body.add_child(glass_col)

	_proctor_glass_proxy = _DielectricGlassProxy.new()
	_proctor_glass_proxy.name = "DielectricGlassProxy"
	_proctor_glass_body.add_child(_proctor_glass_proxy)
	_proctor_glass_body.set_meta(&"damage_owner", _proctor_glass_proxy)

	var glass_mi: MeshInstance3D = MeshInstance3D.new()
	glass_mi.name = "DielectricGlassMesh"
	var glass_bm: BoxMesh = BoxMesh.new()
	glass_bm.size = Vector3(0.06, 1.80, 3.20)
	var glass_mat: StandardMaterial3D = get_indoor_material(&"safety_glass")
	glass_bm.material = glass_mat
	glass_mi.mesh = glass_bm
	glass_mi.material_override = glass_mat
	glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_proctor_glass_body.add_child(glass_mi)

	booth_group.add_child(_proctor_glass_body)

	# Grounded brass plinth strictly y = 0.00 .. 1.25 below the 0.80m ConduitNode box (y = 1.25 .. 2.05)
	build_slab(
		booth_group,
		"ProctorBreakerPlinthBase",
		Vector3(6.50, 0.625, -10.50),
		Vector3(0.96, 1.25, 0.96),
		&"old_gold",
		true
	)
	build_slab(
		booth_group,
		"ProctorBackRegistryDesk",
		Vector3(8.25, 0.45, -10.50),
		Vector3(0.90, 0.90, 4.60),
		&"acoustic_oak",
		true
	)

	_proctor_breaker = spawn_conduit_node(
		&"rail_breaker",
		Vector3(6.50, 1.65, -10.50),
		-90.0,
		0.0
	)

	spawn_chamber_light(
		get_lights_root(),
		Vector3(6.20, 4.20, -10.50),
		Color(1.0, 0.85, 0.56),
		1.75,
		9.0
	)


# ==============================================================================
# Zone 2 · Stage Fly-Loft Double-Pierce Catwalks
# Interior: x in [-11.00 .. +11.00], y in [0.00 .. +10.50], z in [-48.00 .. -18.40]
# ==============================================================================

func _build_zone2_stage_fly_loft() -> void:
	var geo_root: Node3D = get_geometry_root()

	# 1. Sealed Chamber Shell
	var z2_chamber: Node3D = build_sealed_chamber(
		"Zone2_StageFlyLoft",
		Vector3(0.0, 0.0, -33.20),
		Vector3(22.00, 10.50, 29.60),
		&"concrete",
		&"purdue_brick",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# 2. Central Ascent Staircase (y = 0.00 -> 4.00, z = -20.80 -> -29.00) + grounded under-stair bents
	build_staircase(
		"FlyLoftAscentStairs",
		Vector3(0.0, 0.0, -20.80),
		Vector3(0.0, 4.00, -29.00),
		3.40,
		18,
		&"brushed_steel",
		true
	)
	build_slab(
		z2_chamber,
		"StairSupportBentSouth",
		Vector3(0.0, 0.50, -23.60),
		Vector3(3.10, 1.00, 0.36),
		&"brushed_steel",
		true
	)
	build_slab(
		z2_chamber,
		"StairSupportBentNorth",
		Vector3(0.0, 1.27, -26.80),
		Vector3(3.10, 2.54, 0.36),
		&"brushed_steel",
		true
	)

	# 3. Upper Rigging Cross-Gallery (y = 4.00, z in [-33.00 .. -29.00], x in [-7.62 .. +7.60])
	build_slab(
		z2_chamber,
		"UpperRiggingCrossGalleryDeck",
		Vector3(-0.01, 3.91, -31.00),
		Vector3(15.22, 0.18, 4.00),
		&"brushed_steel",
		true
	)

	# Grounded steel rigging columns under Cross-Gallery (y = 0.00 .. 3.82)
	for col_x: float in [-6.80, -2.40, 2.40, 6.80]:
		for col_z: float in [-29.35, -32.65]:
			build_slab(
				z2_chamber,
				"GalleryColumn_%s_%s" % [str(int(col_x * 10.0)), str(int(absf(col_z) * 10.0))],
				Vector3(col_x, 1.91, col_z),
				Vector3(0.36, 3.82, 0.36),
				&"brushed_steel",
				true
			)

	# Guardrails ONLY along open ledges of Cross-Gallery (stairs, spurs, central spine, and Witt glass left clear)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_SouthWest",
		Vector3(-4.685, 4.00, -29.04),
		5.87,
		1.02,
		false
	)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_SouthEast",
		Vector3(4.675, 4.00, -29.04),
		5.85,
		1.02,
		false
	)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_EastEnd",
		Vector3(7.56, 4.00, -31.00),
		4.00,
		1.02,
		true
	)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_NorthOuterWest",
		Vector3(-7.31, 4.00, -32.96),
		0.62,
		1.02,
		false
	)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_NorthInnerWest",
		Vector3(-2.75, 4.00, -32.96),
		2.10,
		1.02,
		false
	)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_NorthInnerEast",
		Vector3(2.75, 4.00, -32.96),
		2.10,
		1.02,
		false
	)
	_build_deck_guardrail(
		z2_chamber,
		"GalleryRail_NorthOuterEast",
		Vector3(7.30, 4.00, -32.96),
		0.60,
		1.02,
		false
	)

	# 4. Central Spine Catwalk (z = -33.00 -> -48.00) + grounded steel support columns
	build_catwalk(
		"FlyLoftCentralSpine",
		Vector3(0.0, 4.00, -33.00),
		Vector3(0.0, 4.00, -48.00),
		3.40,
		true,
		true,
		&"brushed_steel"
	)
	for spine_z: float in [-37.50, -42.50, -47.20]:
		for spine_x: float in [-1.45, 1.45]:
			build_slab(
				z2_chamber,
				"SpineColumn_%s_%d" % [("W" if spine_x < 0.0 else "E"), int(absf(spine_z))],
				Vector3(spine_x, 1.91, spine_z),
				Vector3(0.32, 3.82, 0.32),
				&"brushed_steel",
				true
			)

	# 5. Checkpoint & Prof. Witt Projection Booth on grounded brick/steel piers (y = 0.00 .. 3.68)
	register_checkpoint(&"cp_fly_loft", Vector3(0.0, 4.05, -30.80), 0.0, Vector3(5.0, 3.2, 3.8))

	build_slab(
		z2_chamber,
		"WittBoothGroundedSubstructure",
		Vector3(-9.31, 1.84, -31.00),
		Vector3(3.38, 3.68, 4.36),
		&"purdue_brick",
		true
	)
	build_slab(
		z2_chamber,
		"WittBoothSteelCornerTrim",
		Vector3(-7.68, 1.84, -31.00),
		Vector3(0.16, 3.68, 4.40),
		&"brushed_steel",
		false
	)
	_witt_booth = build_observation_booth(
		"WittProjectionBooth",
		Vector3(-9.30, 4.00, -31.00),
		Vector3(3.80, 3.20, 2.80),
		90.0,
		true,
		&"witt_elliott_booth"
	)
	create_trigger_volume(
		"Trigger_Z2_WittGuidance",
		Vector3(0.0, 5.50, -30.80),
		Vector3(14.50, 3.00, 4.20),
		Callable(self, &"_on_fly_loft_witt_triggered"),
		true
	)

	# 6. Overhead Fly-Loft Trusses & East/West Counterweight Fly-Rails (100% grounded)
	_build_zone2_rigging_and_lighting(z2_chamber)

	# 7. Double-Pierce Geometry Puzzle (West Lane x = -5.40, East Lane x = +5.40)
	_west_fly_breaker = _build_fly_loft_waveguide_lane(z2_chamber, -5.40, "West")
	_east_fly_breaker = _build_fly_loft_waveguide_lane(z2_chamber, 5.40, "East")

	# 8. Flush Auditorium Fire-Curtain Door at z = -48.20 (seals Zone 2 North & Zone 3 South)
	build_slab(
		z2_chamber,
		"Z2Z3_LowerPartitionWall",
		Vector3(0.0, 2.00, -48.20),
		Vector3(36.80, 4.00, 0.40),
		&"georgian_marble",
		true
	)
	_door_z2_z3 = mount_flush_boiler_door(
		geo_root,
		Vector3(0.0, 4.00, -48.20),
		36.80,
		10.00,
		0.0,
		&"DOOR_L08_AUDITORIUM_PROSCENIUM",
		"Elliott Auditorium · Fire Curtain",
		true,
		&"georgian_marble"
	)
	if is_instance_valid(_door_z2_z3) and ("allow_quickhack_unlock" in _door_z2_z3):
		_door_z2_z3.set(&"allow_quickhack_unlock", false)
	if is_instance_valid(_door_z2_z3) and _door_z2_z3.has_signal(&"door_unlocked"):
		_track_and_connect_signal(
			_door_z2_z3,
			&"door_unlocked",
			Callable(self, &"_on_auditorium_door_unlocked")
		)

	build_slab(
		z2_chamber,
		"Z2Z3_FloorSeamCap",
		Vector3(0.0, -0.25, -48.20),
		Vector3(36.80, 0.50, 0.40),
		&"georgian_marble",
		true
	)
	build_slab(
		z2_chamber,
		"Z2Z3_CeilingSeamCap",
		Vector3(0.0, 14.20, -48.20),
		Vector3(36.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)

	var z2_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-5.40, 5.20, -42.60),
		Vector3(-5.40, 4.05, -44.20),
		Vector3(-1.45, 4.05, -44.20),
		Vector3(-1.45, 4.05, -47.88),
		Vector3(0.0, 5.50, -47.98),
		Vector3(1.45, 4.05, -47.88),
		Vector3(1.45, 4.05, -44.20),
		Vector3(5.40, 4.05, -44.20),
		Vector3(5.40, 5.20, -42.60),
	])
	_fly_conduit = spawn_conduit_line(
		z2_waypoints,
		[_west_fly_breaker, _east_fly_breaker],
		[_door_z2_z3],
		&"AND"
	)
	spawn_signboard(
		"FLY-LOFT GALLERY · DOUBLE PIERCE",
		_fly_conduit,
		Vector3(-3.10, 6.10, -47.92),
		0.0
	)


func _build_zone2_rigging_and_lighting(z2_chamber: Node3D) -> void:
	var truss_zs: Array[float] = [-22.50, -28.50, -35.50, -43.50]
	for t_idx: int in range(truss_zs.size()):
		var tz: float = truss_zs[t_idx]
		for side_sign: float in [-1.0, 1.0]:
			var col_x: float = side_sign * 10.72
			build_slab(
				z2_chamber,
				"FlyWallStanchion_%s_%02d" % [("W" if side_sign < 0.0 else "E"), t_idx],
				Vector3(col_x, 5.25, tz),
				Vector3(0.44, 10.50, 0.44),
				&"brushed_steel",
				true
			)
			# Counterweight fly-rail arbor vertical tracks along perimeter walls (skip Witt booth bay on West)
			if not (side_sign < 0.0 and absf(tz - (-28.50)) < 1.0):
				build_slab(
					z2_chamber,
					"CounterweightArbor_%s_%02d" % [("W" if side_sign < 0.0 else "E"), t_idx],
					Vector3(side_sign * 10.42, 4.80, tz - 1.40),
					Vector3(0.22, 7.60, 0.65),
					&"copper_faraday",
					false
				)
		build_slab(
			z2_chamber,
			"OverheadFlyTruss_%02d" % t_idx,
			Vector3(0.0, 10.22, tz),
			Vector3(22.00, 0.56, 0.42),
			&"brushed_steel",
			true
		)

	spawn_chamber_light(get_lights_root(), Vector3(0.0, 8.80, -23.50), Color(0.95, 0.91, 0.82), 1.55, 16.0)
	spawn_chamber_light(get_lights_root(), Vector3(0.0, 8.80, -31.00), Color(0.98, 0.89, 0.72), 1.65, 17.0)
	spawn_chamber_light(get_lights_root(), Vector3(0.0, 8.80, -40.50), Color(0.95, 0.88, 0.76), 1.55, 17.0)
	spawn_chamber_light(get_lights_root(), Vector3(0.0, 2.80, -36.00), Color(0.86, 0.78, 0.64), 0.95, 14.0)


func _build_fly_loft_waveguide_lane(z2_chamber: Node3D, lane_x: float, tag: String) -> Node3D:
	# Firing Catwalk Spur (y = 4.00, z = -33.00 -> -38.30, width = 3.20, open North end)
	build_catwalk(
		"%sFiringSpur" % tag,
		Vector3(lane_x, 4.00, -33.00),
		Vector3(lane_x, 4.00, -38.30),
		3.20,
		true,
		true,
		&"brushed_steel"
	)
	build_slab(
		z2_chamber,
		"%sSpurSupportColumn" % tag,
		Vector3(lane_x, 1.91, -36.20),
		Vector3(0.36, 3.82, 0.36),
		&"brushed_steel",
		true
	)

	# Cheat-proof enclosed waveguide bay (z in [-44.50 .. -38.30], y in [4.00 .. 7.20]) on grounded steel columns
	build_slab(
		z2_chamber,
		"%sWaveguideFloorDeck" % tag,
		Vector3(lane_x, 3.88, -41.40),
		Vector3(4.24, 0.24, 6.20),
		&"concrete",
		true
	)
	for leg_x: float in [lane_x - 1.75, lane_x + 1.75]:
		for leg_z: float in [-39.00, -43.90]:
			build_slab(
				z2_chamber,
				"%sWaveguideLeg_%d_%d" % [tag, int(leg_x * 10.0), int(absf(leg_z) * 10.0)],
				Vector3(leg_x, 1.88, leg_z),
				Vector3(0.34, 3.76, 0.34),
				&"brushed_steel",
				true
			)

	build_slab(
		z2_chamber,
		"%sWaveguideCeiling" % tag,
		Vector3(lane_x, 7.32, -41.45),
		Vector3(4.24, 0.24, 6.10),
		&"dark_ceiling",
		true
	)
	build_slab(
		z2_chamber,
		"%sWaveguideLeftWall" % tag,
		Vector3(lane_x - 2.02, 5.60, -41.45),
		Vector3(0.20, 3.20, 6.10),
		&"brushed_steel",
		true
	)
	build_slab(
		z2_chamber,
		"%sWaveguideRightWall" % tag,
		Vector3(lane_x + 2.02, 5.60, -41.45),
		Vector3(0.20, 3.20, 6.10),
		&"brushed_steel",
		true
	)
	build_slab(
		z2_chamber,
		"%sWaveguideBackWall" % tag,
		Vector3(lane_x, 5.60, -44.40),
		Vector3(3.84, 3.20, 0.24),
		&"purdue_brick",
		true
	)

	# Crimson Hardlight PhaseFieldGate at z = -38.50 (allow_hack = false -> strictly requires Railgun pierce)
	var gate: Node3D = spawn_phase_gate(
		&"crimson_hardlight",
		Vector3(3.20, 3.20, 0.20),
		Vector3(lane_x, 4.00, -38.50),
		0.0,
		false
	)
	if lane_x < 0.0:
		_west_fly_gate = gate
	else:
		_east_fly_gate = gate

	# Decorative brass optical sight-ring frame (with_collider = false -> zero sightline obstruction)
	var ring_z: float = -40.40
	build_slab(
		z2_chamber,
		"%sSightRingTop" % tag,
		Vector3(lane_x, 6.38, ring_z),
		Vector3(1.64, 0.08, 0.08),
		&"old_gold",
		false
	)
	build_slab(
		z2_chamber,
		"%sSightRingBottom" % tag,
		Vector3(lane_x, 4.82, ring_z),
		Vector3(1.64, 0.08, 0.08),
		&"old_gold",
		false
	)
	build_slab(
		z2_chamber,
		"%sSightRingLeft" % tag,
		Vector3(lane_x - 0.78, 5.60, ring_z),
		Vector3(0.08, 1.48, 0.08),
		&"old_gold",
		false
	)
	build_slab(
		z2_chamber,
		"%sSightRingRight" % tag,
		Vector3(lane_x + 0.78, 5.60, ring_z),
		Vector3(0.08, 1.48, 0.08),
		&"old_gold",
		false
	)

	# Breaker plinth strictly y = 4.00 .. 5.20 below the 0.80m ConduitNode box (y = 5.20 .. 6.00)
	build_slab(
		z2_chamber,
		"%sWaveguideBreakerPlinth" % tag,
		Vector3(lane_x, 4.60, -42.60),
		Vector3(0.92, 1.20, 0.92),
		&"old_gold",
		true
	)

	spawn_chamber_light(
		get_lights_root(),
		Vector3(lane_x, 6.75, -41.50),
		Color(1.0, 0.80, 0.56),
		1.45,
		8.5
	)

	return spawn_conduit_node(
		&"rail_breaker",
		Vector3(lane_x, 5.60, -42.60),
		0.0,
		0.0
	)


# ==============================================================================
# Zone 3 · 6,005-Seat Elliott Auditorium & MAESTRO-VI Acoustic Organ Mid-Boss
# Interior: x in [-18.00 .. +18.00], y in [0.00 .. +14.00], z in [-104.40 .. -48.40]
# ==============================================================================

func _build_zone3_elliott_auditorium() -> void:
	var geo_root: Node3D = get_geometry_root()

	# 1. Sealed Auditorium Shell
	var z3_chamber: Node3D = build_sealed_chamber(
		"Zone3_ElliottAuditorium",
		Vector3(0.0, 0.0, -76.40),
		Vector3(36.00, 14.00, 56.00),
		&"georgian_marble",
		&"acoustic_oak",
		&"dark_ceiling",
		0.40,
		{"south": true, "north": true}
	)

	# 2. South Balcony Mezzanine (y = 4.00, z in [-54.40 .. -48.40], x in [-18.00 .. +18.00])
	build_slab(
		z3_chamber,
		"SouthBalconyMezzanineDeck",
		Vector3(0.0, 3.84, -51.40),
		Vector3(36.00, 0.32, 6.00),
		&"georgian_marble",
		true
	)
	for col_x: float in [-15.20, -9.00, -3.20, 3.20, 9.00, 15.20]:
		build_slab(
			z3_chamber,
			"MezzanineColumn_%d" % int(col_x * 10.0),
			Vector3(col_x, 1.84, -53.80),
			Vector3(0.56, 3.68, 0.56),
			&"georgian_marble",
			true
		)
		build_slab(
			z3_chamber,
			"MezzanineColumnCollar_%d" % int(col_x * 10.0),
			Vector3(col_x, 3.56, -53.80),
			Vector3(0.66, 0.20, 0.66),
			&"old_gold",
			false
		)

	# Balcony front parapet rail leaving twin 3.60m openings at x = -12.20 and x = +12.20
	_build_deck_guardrail(
		z3_chamber,
		"BalconyParapet_OuterWest",
		Vector3(-16.00, 4.00, -54.32),
		4.00,
		1.02,
		false
	)
	_build_deck_guardrail(
		z3_chamber,
		"BalconyParapet_Center",
		Vector3(0.0, 4.00, -54.32),
		20.80,
		1.02,
		false
	)
	_build_deck_guardrail(
		z3_chamber,
		"BalconyParapet_OuterEast",
		Vector3(16.00, 4.00, -54.32),
		4.00,
		1.02,
		false
	)

	register_checkpoint(&"cp_auditorium_boss", Vector3(0.0, 4.05, -51.00), 0.0, Vector3(6.0, 3.4, 4.2))

	# 3. Twin Grand Staircases (x = +/-12.20, y = 4.00 -> 0.00, z = -54.40 -> -64.40) + grounded plinths
	build_staircase(
		"WestAuditoriumGrandStair",
		Vector3(-12.20, 4.00, -54.40),
		Vector3(-12.20, 0.0, -64.40),
		3.60,
		18,
		&"georgian_marble",
		true
	)
	build_staircase(
		"EastAuditoriumGrandStair",
		Vector3(12.20, 4.00, -54.40),
		Vector3(12.20, 0.0, -64.40),
		3.60,
		18,
		&"georgian_marble",
		true
	)
	for side_sign: float in [-1.0, 1.0]:
		var sx: float = side_sign * 12.20
		build_slab(
			z3_chamber,
			"GrandStairPierUpper_%s" % ("W" if side_sign < 0.0 else "E"),
			Vector3(sx, 1.38, -56.90),
			Vector3(3.20, 2.76, 0.44),
			&"georgian_marble",
			true
		)
		build_slab(
			z3_chamber,
			"GrandStairPierLower_%s" % ("W" if side_sign < 0.0 else "E"),
			Vector3(sx, 0.66, -60.50),
			Vector3(3.20, 1.32, 0.44),
			&"georgian_marble",
			true
		)

	# 4. Auditorium Side Acoustic Tiers, Low Crimson-Velvet Seating, Podium & Audio Log LOG_BS_09
	_build_zone3_auditorium_bowl_and_lighting(z3_chamber)

	# 5. Two &"companion_boiler" FaradayCubes (2.8m Faraday Domes) on brass floor inlays
	for side_sign: float in [-1.0, 1.0]:
		var fx: float = side_sign * 6.80
		build_slab(
			z3_chamber,
			"FaradayHomeRingOuter_%s" % ("W" if side_sign < 0.0 else "E"),
			Vector3(fx, 0.004, -75.00),
			Vector3(2.40, 0.008, 2.40),
			&"old_gold",
			false
		)
		build_slab(
			z3_chamber,
			"FaradayHomeRingInner_%s" % ("W" if side_sign < 0.0 else "E"),
			Vector3(fx, 0.007, -75.00),
			Vector3(2.04, 0.008, 2.04),
			&"georgian_marble",
			false
		)

	_west_faraday_cube = spawn_faraday_cube(&"companion_boiler", Vector3(-6.80, 0.40, -75.00))
	_east_faraday_cube = spawn_faraday_cube(&"companion_boiler", Vector3(6.80, 0.40, -75.00))

	# 6. Proscenium Stage Deck (y = 1.20, z in [-99.00 .. -88.00]) with twin concealed lift shafts,
	#    3 front stairs, Backstage Deck (z in [-104.80 .. -99.00]), Proscenium Arch & MAESTRO-VI Organ
	_build_zone3_proscenium_stage_and_lifts(z3_chamber)
	_build_maestro_pipe_organ(z3_chamber)

	# 7. Twin Stage Spotlight LaserRelayPuzzle Chains (world beam y = 2.65m across all 6 nodes)
	_build_zone3_spotlight_laser_chains(z3_chamber)

	# 8. Auditorium Boss Trigger Volume at z <= -56.00 (covers both twin stairs and balcony drop)
	create_trigger_volume(
		"Trigger_Z3_StartMaestroBoss",
		Vector3(0.0, 3.20, -59.50),
		Vector3(35.00, 6.40, 7.00),
		Callable(self, &"_on_auditorium_boss_trigger_entered"),
		true
	)

	# 9. Flush Backstage Exit Airlock at z = -104.60, y = 1.20 (starts locked until MAESTRO-VI defeated)
	exit_airlock = mount_flush_airlock_elevator(
		geo_root,
		Vector3(0.0, 1.20, -104.60),
		36.80,
		12.80,
		0.0,
		&"L09",
		false,
		&"georgian_marble"
	)
	build_slab(
		z3_chamber,
		"BackstageExitCeilingCap",
		Vector3(0.0, 14.20, -104.60),
		Vector3(36.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)


func _build_zone3_auditorium_bowl_and_lighting(z3_chamber: Node3D) -> void:
	# Sealed grounded side acoustic balcony tiers along x = +/-16.80 (x in [+/-15.60 .. +/-18.00])
	for side_sign: float in [-1.0, 1.0]:
		var tier_tag: String = "West" if side_sign < 0.0 else "East"
		build_slab(
			z3_chamber,
			"%sAcousticTierBase" % tier_tag,
			Vector3(side_sign * 16.80, 2.20, -70.20),
			Vector3(2.40, 4.40, 30.40),
			&"acoustic_oak",
			true
		)
		build_slab(
			z3_chamber,
			"%sAcousticTierUpper" % tier_tag,
			Vector3(side_sign * 17.10, 6.40, -70.20),
			Vector3(1.80, 4.00, 30.40),
			&"georgian_marble",
			true
		)
		build_slab(
			z3_chamber,
			"%sAcousticBalconyBrassFascia" % tier_tag,
			Vector3(side_sign * 15.56, 4.32, -70.20),
			Vector3(0.08, 0.28, 30.40),
			&"old_gold",
			false
		)
		build_slab(
			z3_chamber,
			"%sAcousticVelvetBand" % tier_tag,
			Vector3(side_sign * 15.57, 3.96, -70.20),
			Vector3(0.06, 0.36, 30.20),
			&"crimson_trim",
			false
		)

	# Art Deco curved-rib acoustic ceiling coves (y = 13.62 .. 14.00)
	var cove_zs: Array[float] = [-56.00, -66.00, -76.00, -85.00]
	for r_idx: int in range(cove_zs.size()):
		var rz: float = cove_zs[r_idx]
		build_slab(
			z3_chamber,
			"AuditoriumCeilingRib_%02d" % r_idx,
			Vector3(0.0, 13.78, rz),
			Vector3(35.60, 0.44, 0.56),
			&"old_gold",
			false
		)
		spawn_chamber_light(
			get_lights_root(),
			Vector3(-7.50, 12.60, rz),
			Color(1.0, 0.91, 0.74),
			1.55,
			22.0
		)
		spawn_chamber_light(
			get_lights_root(),
			Vector3(7.50, 12.60, rz),
			Color(1.0, 0.91, 0.74),
			1.55,
			22.0
		)

	spawn_chamber_light(get_lights_root(), Vector3(0.0, 7.60, -51.20), Color(1.0, 0.90, 0.72), 1.45, 16.0)
	spawn_chamber_light(get_lights_root(), Vector3(0.0, 9.50, -92.00), Color(1.0, 0.85, 0.62), 1.85, 24.0)
	spawn_chamber_light(get_lights_root(), Vector3(0.0, 6.20, -101.80), Color(0.95, 0.89, 0.76), 1.40, 16.0)

	# Low crimson-velvet auditorium seating rows (|x| in [1.30 .. 8.10], z in [-68.40 .. -58.00], height <= 0.76m)
	for row_idx: int in range(5):
		var row_z: float = -58.00 - float(row_idx) * 2.60
		for bank_sign: float in [-1.0, 1.0]:
			var bank_x: float = bank_sign * 4.70
			var bank_tag: String = "%s_%02d" % [("W" if bank_sign < 0.0 else "E"), row_idx]
			build_slab(
				z3_chamber,
				"SeatCushionBank_%s" % bank_tag,
				Vector3(bank_x, 0.24, row_z),
				Vector3(6.80, 0.48, 0.74),
				&"crimson_trim",
				true
			)
			build_slab(
				z3_chamber,
				"SeatBackrestBank_%s" % bank_tag,
				Vector3(bank_x, 0.38, row_z + 0.30),
				Vector3(6.80, 0.76, 0.16),
				&"acoustic_oak",
				true
			)
			build_slab(
				z3_chamber,
				"SeatAisleBrassCap_%s" % bank_tag,
				Vector3(bank_sign * 1.32, 0.38, row_z + 0.04),
				Vector3(0.08, 0.76, 0.82),
				&"old_gold",
				false
			)

	# Conductor Podium (Vector3(0.0, 0.96, -84.00)) & Collectible Brightspace Audio Log LOG_BS_09
	build_slab(
		z3_chamber,
		"ConductorPodiumBase",
		Vector3(0.0, 0.48, -84.00),
		Vector3(2.20, 0.96, 1.80),
		&"acoustic_oak",
		true
	)
	build_slab(
		z3_chamber,
		"ConductorPodiumBrassTrim",
		Vector3(0.0, 0.93, -84.00),
		Vector3(2.28, 0.06, 1.88),
		&"old_gold",
		false
	)
	spawn_audio_log(SchemasScript.LOG_BS_09, Vector3(0.0, 0.96, -84.00), 0.0)


func _build_zone3_proscenium_stage_and_lifts(z3_chamber: Node3D) -> void:
	# Stage Deck (y in [0.00 .. 1.20], x in [-18.00 .. +18.00], z in [-99.00 .. -88.00])
	# Split cleanly around twin 1.50m x 1.50m lift shafts at x = +/-5.60, z = -90.50 (x in [+/-4.85 .. +/-6.35], z in [-91.25 .. -89.75])
	build_slab(
		z3_chamber,
		"StageDeckFrontApron",
		Vector3(0.0, 0.60, -88.875),
		Vector3(36.00, 1.20, 1.75),
		&"acoustic_oak",
		true
	)
	build_slab(
		z3_chamber,
		"StageDeckRearMain",
		Vector3(0.0, 0.60, -95.125),
		Vector3(36.00, 1.20, 7.75),
		&"acoustic_oak",
		true
	)
	build_slab(
		z3_chamber,
		"StageDeckWestWing",
		Vector3(-12.175, 0.60, -90.50),
		Vector3(11.65, 1.20, 1.50),
		&"acoustic_oak",
		true
	)
	build_slab(
		z3_chamber,
		"StageDeckCenterBridge",
		Vector3(0.0, 0.60, -90.50),
		Vector3(9.70, 1.20, 1.50),
		&"acoustic_oak",
		true
	)
	build_slab(
		z3_chamber,
		"StageDeckEastWing",
		Vector3(12.175, 0.60, -90.50),
		Vector3(11.65, 1.20, 1.50),
		&"acoustic_oak",
		true
	)
	build_slab(
		z3_chamber,
		"StageFootlightBrassLip",
		Vector3(0.0, 1.17, -87.98),
		Vector3(36.00, 0.08, 0.08),
		&"old_gold",
		false
	)

	# 3 Front Stage Stairs (x = 0.0, +/-9.50, z = -86.00 -> -88.00)
	build_staircase(
		"StageFrontStair_Center",
		Vector3(0.0, 0.0, -86.00),
		Vector3(0.0, 1.20, -88.00),
		3.40,
		8,
		&"georgian_marble",
		false
	)
	build_staircase(
		"StageFrontStair_West",
		Vector3(-9.50, 0.0, -86.00),
		Vector3(-9.50, 1.20, -88.00),
		2.80,
		8,
		&"georgian_marble",
		false
	)
	build_staircase(
		"StageFrontStair_East",
		Vector3(9.50, 0.0, -86.00),
		Vector3(9.50, 1.20, -88.00),
		2.80,
		8,
		&"georgian_marble",
		false
	)

	# Backstage Deck (y in [0.00 .. 1.20], z in [-104.80 .. -99.00], x in [-18.40 .. +18.40])
	build_slab(
		z3_chamber,
		"BackstageCrossoverDeck",
		Vector3(0.0, 0.60, -101.90),
		Vector3(36.80, 1.20, 5.80),
		&"georgian_marble",
		true
	)

	# Art Deco Proscenium Arch framing the stage (piers at |x| in [15.80 .. 18.00], header y in [10.80 .. 14.00])
	for side_sign: float in [-1.0, 1.0]:
		var p_tag: String = "West" if side_sign < 0.0 else "East"
		build_slab(
			z3_chamber,
			"%sProsceniumPier" % p_tag,
			Vector3(side_sign * 16.90, 7.60, -88.20),
			Vector3(2.20, 12.80, 1.40),
			&"georgian_marble",
			true
		)
		build_slab(
			z3_chamber,
			"%sProsceniumGoldFlute" % p_tag,
			Vector3(side_sign * 15.76, 6.00, -88.20),
			Vector3(0.10, 9.60, 1.48),
			&"old_gold",
			false
		)

	build_slab(
		z3_chamber,
		"ProsceniumArchHeader",
		Vector3(0.0, 12.40, -88.20),
		Vector3(31.60, 3.20, 1.40),
		&"georgian_marble",
		true
	)
	build_slab(
		z3_chamber,
		"ProsceniumVelvetValance",
		Vector3(0.0, 10.42, -88.20),
		Vector3(31.40, 0.76, 0.42),
		&"crimson_trim",
		false
	)
	build_slab(
		z3_chamber,
		"ProsceniumArchGoldFascia",
		Vector3(0.0, 10.82, -87.48),
		Vector3(31.60, 0.18, 0.08),
		&"old_gold",
		false
	)

	# Twin Armored Stage Lifts & Phase 1 Flush Hatch Caps at x = +/-5.60, z = -90.50
	_west_hatch_cap = build_slab(
		z3_chamber,
		"WestStageLiftHatchCap",
		Vector3(-5.60, 1.18, -90.50),
		Vector3(1.56, 0.12, 1.56),
		&"brushed_steel",
		true
	)
	_east_hatch_cap = build_slab(
		z3_chamber,
		"EastStageLiftHatchCap",
		Vector3(5.60, 1.18, -90.50),
		Vector3(1.56, 0.12, 1.56),
		&"brushed_steel",
		true
	)

	_west_lift_plinth = build_slab(
		z3_chamber,
		"WestStageLiftPlinth",
		Vector3(-5.60, LIFT_PLINTH_HIDDEN_CENTER_Y, -90.50),
		Vector3(1.46, LIFT_PLINTH_HEIGHT_M, 1.46),
		&"old_gold",
		true
	)
	_east_lift_plinth = build_slab(
		z3_chamber,
		"EastStageLiftPlinth",
		Vector3(5.60, LIFT_PLINTH_HIDDEN_CENTER_Y, -90.50),
		Vector3(1.46, LIFT_PLINTH_HEIGHT_M, 1.46),
		&"old_gold",
		true
	)

	_west_organ_coupling = spawn_conduit_node(
		&"rail_breaker",
		Vector3(-5.60, COUPLING_HIDDEN_Y, -90.50),
		0.0,
		0.0
	)
	_east_organ_coupling = spawn_conduit_node(
		&"rail_breaker",
		Vector3(5.60, COUPLING_HIDDEN_Y, -90.50),
		0.0,
		0.0
	)

	if is_instance_valid(_west_organ_coupling) and _west_organ_coupling.has_signal(&"conduit_state_changed"):
		_track_and_connect_signal(
			_west_organ_coupling,
			&"conduit_state_changed",
			Callable(self, &"_on_west_coupling_state_changed")
		)
	if is_instance_valid(_east_organ_coupling) and _east_organ_coupling.has_signal(&"conduit_state_changed"):
		_track_and_connect_signal(
			_east_organ_coupling,
			&"conduit_state_changed",
			Callable(self, &"_on_east_coupling_state_changed")
		)


func _build_maestro_pipe_organ(z3_chamber: Node3D) -> void:
	_organ_root = Node3D.new()
	_organ_root.name = "MaestroVIPipeOrgan"
	z3_chamber.add_child(_organ_root)

	# Monumental Organ Windchest Base (y = 1.20 .. 3.80, x in [-9.40 .. +9.40], z in [-98.80 .. -96.20])
	# Leaves 6.40m wide backstage crossover wings at x = +/-12.80!
	build_slab(
		_organ_root,
		"OrganWindchestBase",
		Vector3(0.0, 2.50, -97.50),
		Vector3(18.80, 2.60, 2.60),
		&"georgian_marble",
		true
	)
	build_slab(
		_organ_root,
		"OrganConsoleOakCase",
		Vector3(0.0, 2.15, -96.02),
		Vector3(6.40, 1.90, 0.56),
		&"acoustic_oak",
		true
	)
	build_slab(
		_organ_root,
		"OrganCrimsonBaffleBand",
		Vector3(0.0, 3.66, -96.16),
		Vector3(19.00, 0.28, 0.14),
		&"crimson_trim",
		false
	)

	# 15 Graduated Art Deco Brass & Copper Organ Pipes rising y = 3.80 .. 12.80
	var pipe_xs: Array[float] = [
		-8.40, -7.20, -6.00, -4.80, -3.60, -2.40, -1.20,
		0.0,
		1.20, 2.40, 3.60, 4.80, 6.00, 7.20, 8.40,
	]
	var pipe_tops: Array[float] = [
		9.60, 10.60, 11.40, 10.20, 11.80, 12.30, 12.60,
		12.80,
		12.60, 12.30, 11.80, 10.20, 11.40, 10.60, 9.60,
	]
	for p_idx: int in range(pipe_xs.size()):
		var px: float = pipe_xs[p_idx]
		var p_top: float = pipe_tops[p_idx]
		var p_h: float = p_top - 3.80
		var p_mat: StringName = &"old_gold" if (p_idx % 2 == 0) else &"copper_faraday"
		var p_w: float = 0.72 if absf(px) < 0.5 else 0.56
		build_slab(
			_organ_root,
			"OrganPipe_%02d" % p_idx,
			Vector3(px, 3.80 + p_h * 0.5, -97.45),
			Vector3(p_w, p_h, p_w),
			p_mat,
			true
		)

	# Crown Cornice across Organ Pipe Array
	build_slab(
		_organ_root,
		"OrganCrownCornice",
		Vector3(0.0, 9.20, -96.95),
		Vector3(18.40, 0.34, 0.90),
		&"old_gold",
		false
	)

	# Glowing Central Resonant Core + Shadowless Organ Resonance Light
	_organ_core_mat = StandardMaterial3D.new()
	_organ_core_mat.vertex_color_use_as_albedo = false
	_organ_core_mat.albedo_color = Color(1.0, 0.74, 0.18, 1.0)
	_organ_core_mat.metallic = 0.30
	_organ_core_mat.roughness = 0.16
	_organ_core_mat.emission_enabled = true
	_organ_core_mat.emission = Color(1.0, 0.68, 0.14, 1.0)
	_organ_core_mat.emission_energy_multiplier = 3.2

	_organ_core_mesh = MeshInstance3D.new()
	_organ_core_mesh.name = "MaestroResonantCoreMesh"
	var core_sphere: SphereMesh = SphereMesh.new()
	core_sphere.radius = 1.05
	core_sphere.height = 2.10
	_organ_core_mesh.mesh = core_sphere
	_organ_core_mesh.material_override = _organ_core_mat
	_organ_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_organ_core_mesh.position = Vector3(0.0, 5.40, -95.95)
	_organ_root.add_child(_organ_core_mesh)

	_organ_core_light = OmniLight3D.new()
	_organ_core_light.name = "MaestroResonantCoreLight"
	_organ_core_light.position = Vector3(0.0, 5.40, -94.60)
	_organ_core_light.light_color = Color(1.0, 0.76, 0.24, 1.0)
	_organ_core_light.light_energy = 2.20
	_organ_core_light.omni_range = 24.0
	_organ_core_light.omni_attenuation = 1.25
	_organ_core_light.shadow_enabled = false
	_organ_root.add_child(_organ_core_light)

	# Phase 1 Harmonic Shield Shell
	_harmonic_shield_mat = StandardMaterial3D.new()
	_harmonic_shield_mat.vertex_color_use_as_albedo = false
	_harmonic_shield_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_harmonic_shield_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_harmonic_shield_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_harmonic_shield_mat.albedo_color = Color(0.24, 0.86, 1.0, 0.24)
	_harmonic_shield_mat.metallic = 0.12
	_harmonic_shield_mat.roughness = 0.12
	_harmonic_shield_mat.emission_enabled = true
	_harmonic_shield_mat.emission = Color(0.22, 0.84, 1.0, 1.0)
	_harmonic_shield_mat.emission_energy_multiplier = 2.4

	_harmonic_shield_mesh = MeshInstance3D.new()
	_harmonic_shield_mesh.name = "MaestroHarmonicShieldShell"
	var shield_box: BoxMesh = BoxMesh.new()
	shield_box.size = Vector3(19.40, 10.60, 0.18)
	_harmonic_shield_mesh.mesh = shield_box
	_harmonic_shield_mesh.material_override = _harmonic_shield_mat
	_harmonic_shield_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_harmonic_shield_mesh.position = Vector3(0.0, 6.50, -95.45)
	_harmonic_shield_mesh.visible = true
	_organ_root.add_child(_harmonic_shield_mesh)

	# Phase 2 Acoustic Shockwave Telegraph Ring across Orchestra Floor
	_shockwave_ring_mat = StandardMaterial3D.new()
	_shockwave_ring_mat.vertex_color_use_as_albedo = false
	_shockwave_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shockwave_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shockwave_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_shockwave_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shockwave_ring_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_shockwave_ring_mat.albedo_color = Color(1.0, 0.34, 0.16, 0.72)

	_shockwave_ring_mesh = MeshInstance3D.new()
	_shockwave_ring_mesh.name = "MaestroShockwaveTelegraphRing"
	var ring_torus: TorusMesh = TorusMesh.new()
	ring_torus.inner_radius = 0.90
	ring_torus.outer_radius = 1.06
	ring_torus.rings = 36
	ring_torus.ring_segments = 12
	_shockwave_ring_mesh.mesh = ring_torus
	_shockwave_ring_mesh.material_override = _shockwave_ring_mat
	_shockwave_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shockwave_ring_mesh.position = Vector3(0.0, 0.16, -77.00)
	_shockwave_ring_mesh.visible = false
	_organ_root.add_child(_shockwave_ring_mesh)


func _build_zone3_spotlight_laser_chains(z3_chamber: Node3D) -> void:
	# Grounded orchestra pedestals (y = 0.00 .. 1.60) & stage pedestals (y = 1.20 .. 1.60)
	for side_sign: float in [-1.0, 1.0]:
		var lx: float = side_sign * 11.20
		var tag: String = "West" if side_sign < 0.0 else "East"

		# Emitter pedestal at z = -68.00 (y = 0.00 .. 1.60)
		build_slab(
			z3_chamber,
			"%sSpotlightEmitterPedestal" % tag,
			Vector3(lx, 0.80, -68.00),
			Vector3(1.02, 1.60, 1.02),
			&"georgian_marble",
			true
		)
		build_slab(
			z3_chamber,
			"%sSpotlightEmitterBrassCap" % tag,
			Vector3(lx, 1.57, -68.00),
			Vector3(1.10, 0.06, 1.10),
			&"old_gold",
			false
		)

		# Rotatable Prism pedestal at z = -79.50 (y = 0.00 .. 1.60 + walkable step collar y = 0.00 .. 0.36)
		build_slab(
			z3_chamber,
			"%sSpotlightPrismStepCollar" % tag,
			Vector3(lx, 0.18, -79.50),
			Vector3(1.80, 0.36, 1.80),
			&"old_gold",
			true
		)
		build_slab(
			z3_chamber,
			"%sSpotlightPrismPedestal" % tag,
			Vector3(lx, 0.80, -79.50),
			Vector3(0.92, 1.60, 0.92),
			&"georgian_marble",
			true
		)

		# Organ Receiver pedestal on stage deck (y = 1.20 .. 1.60) at z = -95.20
		build_slab(
			z3_chamber,
			"%sSpotlightReceiverPlinth" % tag,
			Vector3(lx, 1.40, -95.20),
			Vector3(1.04, 0.40, 1.04),
			&"old_gold",
			true
		)

	# West Chain (x = -11.20): prism at yaw = -90.0 (2 steps of +45 deg to 0.0 deg)
	_west_laser_emitter = _spawn_spotlight_laser_node(&"emitter", Vector3(-11.20, SPOTLIGHT_NODE_BASE_Y, -68.00), 0.0)
	_west_laser_prism = _spawn_spotlight_laser_node(&"prism", Vector3(-11.20, SPOTLIGHT_NODE_BASE_Y, -79.50), -90.0)
	_west_laser_receiver = _spawn_spotlight_laser_node(&"receiver", Vector3(-11.20, SPOTLIGHT_NODE_BASE_Y, -95.20), 180.0)

	# East Chain (x = +11.20): prism at yaw = -45.0 (1 step of +45 deg to 0.0 deg)
	_east_laser_emitter = _spawn_spotlight_laser_node(&"emitter", Vector3(11.20, SPOTLIGHT_NODE_BASE_Y, -68.00), 0.0)
	_east_laser_prism = _spawn_spotlight_laser_node(&"prism", Vector3(11.20, SPOTLIGHT_NODE_BASE_Y, -79.50), -45.0)
	_east_laser_receiver = _spawn_spotlight_laser_node(&"receiver", Vector3(11.20, SPOTLIGHT_NODE_BASE_Y, -95.20), 180.0)

	if is_instance_valid(_west_laser_receiver) and _west_laser_receiver.has_signal(&"receiver_state_changed"):
		_track_and_connect_signal(
			_west_laser_receiver,
			&"receiver_state_changed",
			Callable(self, &"_on_spotlight_receiver_state_changed")
		)
	if is_instance_valid(_east_laser_receiver) and _east_laser_receiver.has_signal(&"receiver_state_changed"):
		_track_and_connect_signal(
			_east_laser_receiver,
			&"receiver_state_changed",
			Callable(self, &"_on_spotlight_receiver_state_changed")
		)

	var spotlight_waypoints: PackedVector3Array = PackedVector3Array([
		Vector3(-11.20, 1.24, -95.20),
		Vector3(-5.00, 1.24, -95.60),
		Vector3(0.0, 2.20, -95.80),
		Vector3(5.00, 1.24, -95.60),
		Vector3(11.20, 1.24, -95.20),
	])
	_spotlight_conduit = spawn_conduit_line(
		spotlight_waypoints,
		[_west_laser_receiver, _east_laser_receiver],
		[],
		&"AND"
	)
	if is_instance_valid(_spotlight_conduit) and _spotlight_conduit.has_signal(&"conduit_power_changed"):
		_track_and_connect_signal(
			_spotlight_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_spotlight_conduit_power_changed")
		)


func _spawn_spotlight_laser_node(role: StringName, pos: Vector3, yaw_deg: float) -> Node3D:
	var lnode: Node3D = spawn_laser_node(role, pos, yaw_deg, false, 0.0)
	if is_instance_valid(lnode) and ("beam_height" in lnode):
		lnode.set(&"beam_height", SPOTLIGHT_BEAM_LOCAL_H)
	return lnode


# ==============================================================================
# Deck Guardrail Helper (Grounded Jolt Blocker + Old Gold & Steel Rails)
# ==============================================================================

func _build_deck_guardrail(
	parent: Node3D,
	rail_name: String,
	base_center: Vector3,
	span_len: float,
	rail_height: float,
	along_z: bool
) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = rail_name
	group.position = base_center
	parent.add_child(group)

	var safe_len: float = maxf(0.16, span_len)
	var safe_h: float = maxf(0.50, rail_height)
	var col_size: Vector3 = (
		Vector3(0.08, safe_h, safe_len) if along_z else Vector3(safe_len, safe_h, 0.08)
	)
	var top_size: Vector3 = (
		Vector3(0.06, 0.05, safe_len) if along_z else Vector3(safe_len, 0.05, 0.06)
	)
	var mid_size: Vector3 = (
		Vector3(0.04, 0.035, safe_len) if along_z else Vector3(safe_len, 0.035, 0.04)
	)

	var guard_body: StaticBody3D = StaticBody3D.new()
	guard_body.name = "GuardrailColliderBody"
	PhysicsLayersScript.configure_static(guard_body)
	var guard_col: CollisionShape3D = CollisionShape3D.new()
	var guard_box: BoxShape3D = BoxShape3D.new()
	guard_box.size = col_size
	guard_col.shape = guard_box
	guard_col.position = Vector3(0.0, safe_h * 0.5, 0.0)
	guard_body.add_child(guard_col)
	group.add_child(guard_body)

	build_slab(
		group,
		"TopHandrail",
		Vector3(0.0, safe_h - 0.025, 0.0),
		top_size,
		&"old_gold",
		false
	)
	build_slab(
		group,
		"MidRail",
		Vector3(0.0, safe_h * 0.52, 0.0),
		mid_size,
		&"brushed_steel",
		false
	)

	var post_count: int = clampi(int(floor(safe_len / 2.4)) + 2, 2, 18)
	for p_idx: int in range(post_count):
		var frac: float = float(p_idx) / float(maxi(1, post_count - 1))
		var offset: float = lerpf(-safe_len * 0.5 + 0.04, safe_len * 0.5 - 0.04, frac)
		var post_pos: Vector3 = (
			Vector3(0.0, safe_h * 0.5, offset) if along_z else Vector3(offset, safe_h * 0.5, 0.0)
		)
		build_slab(
			group,
			"Post_%02d" % p_idx,
			post_pos,
			Vector3(0.05, safe_h, 0.05),
			&"brushed_steel",
			false
		)

	return group


# ==============================================================================
# Narrative & Zone Progression Callbacks
# ==============================================================================

func _on_vestibule_entry_triggered() -> void:
	if _is_solving_for_test:
		return
	broadcast_aurelius_pa(
		"AURELIUS CONVOCATIONS · Take your assigned seat in Elliott Hall of Music. iClicker attendance is mandatory · MAESTRO-VI will now conduct neural entrainment in B-flat minor.",
		7.0,
		2
	)
	update_stage_objective(
		"Claim the Lorentz Railgun and pierce the Proctor Booth dielectric circuit",
		Vector3(-4.20, 1.15, -4.50)
	)


func _on_railgun_bench_approached() -> void:
	if _is_solving_for_test:
		return
	if not _is_node_powered(_proctor_breaker):
		update_stage_objective(
			"Pierce the Proctor Booth dielectric window and shatter the breaker fuse",
			Vector3(6.50, 1.65, -10.50)
		)


func _on_vestibule_door_unlocked(_door_id: StringName, _source: StringName) -> void:
	if _is_solving_for_test:
		return
	update_stage_objective(
		"Ascend to the Stage Fly-Loft Rigging Gallery",
		Vector3(0.0, 4.20, -30.80)
	)


func _on_fly_loft_witt_triggered() -> void:
	if _is_solving_for_test:
		return
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M03_VANCE_REVEAL,
		"Maya, MAESTRO-VI has sealed the proscenium fire curtain behind twin fly-loft waveguides. Line up each lane straight-on · your Lorentz Railgun can punch cleanly through both the crimson hardlight gate and the armored fuse behind it.",
		7.5
	)
	if not (_is_node_powered(_west_fly_breaker) and _is_node_powered(_east_fly_breaker)):
		update_stage_objective(
			"Pierce both Fly-Loft waveguide fuses through the crimson hardlight gates",
			Vector3(0.0, 5.60, -42.60)
		)


func _on_auditorium_door_unlocked(_door_id: StringName, _source: StringName) -> void:
	if _is_solving_for_test:
		return
	update_stage_objective(
		"Enter Elliott Auditorium and confront MAESTRO-VI",
		Vector3(0.0, 4.20, -52.00)
	)


# ==============================================================================
# MAESTRO-VI Systemic Puzzle-Boss State Machine
# ==============================================================================

func _on_auditorium_boss_trigger_entered() -> void:
	if _is_solving_for_test:
		return
	if _boss_state == BossState.INACTIVE:
		_start_maestro_phase_1()


func _start_maestro_phase_1() -> void:
	if _boss_state != BossState.INACTIVE:
		return
	_boss_state = BossState.PHASE_1_SHIELD
	_boss_hp = BOSS_MAX_HP
	_boss_shield = _compute_current_phase1_shield()
	_boss_bar_active = true
	_emit_boss_health(BOSS_DISPLAY_NAME, _boss_hp, BOSS_MAX_HP, _boss_shield, BOSS_MAX_SHIELD, 1)

	if not _is_solving_for_test:
		var valkyrie_specs: Array[Dictionary] = [
			{"type": &"enemy_valkyrie", "pos": Vector3(-8.60, 5.40, -76.00), "yaw_deg": 180.0},
			{"type": &"enemy_valkyrie", "pos": Vector3(8.60, 5.40, -76.00), "yaw_deg": 180.0},
		]
		_p1_valkyrie_enemies = spawn_enemy_wave(&"maestro_p1_valkyries", valkyrie_specs)
		broadcast_aurelius_pa(
			"AURELIUS STAGE OPS · Harmonic Phase Shield engaged around MAESTRO-VI · stage spotlight prisms locked against unauthorized acoustic interference.",
			6.5,
			2
		)
		update_stage_objective(
			"Align both Stage Spotlight Laser Prisms to collapse MAESTRO-VI's Harmonic Shield",
			Vector3(0.0, 2.65, -79.50)
		)

	if _boss_shield <= 0.0:
		_start_maestro_phase_2()


func _on_spotlight_receiver_state_changed(_node_id: StringName, _is_active: bool) -> void:
	if _is_solving_for_test or _boss_state == BossState.DEFEATED:
		return
	if _boss_state == BossState.INACTIVE and _is_active:
		_start_maestro_phase_1()
		return
	if _boss_state != BossState.PHASE_1_SHIELD:
		return

	_boss_shield = _compute_current_phase1_shield()
	if _boss_shield <= 0.0:
		_start_maestro_phase_2()
	else:
		_boss_bar_active = true
		_emit_boss_health(BOSS_DISPLAY_NAME, _boss_hp, BOSS_MAX_HP, _boss_shield, BOSS_MAX_SHIELD, 1)


func _on_spotlight_conduit_power_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if _is_solving_for_test or _boss_state == BossState.DEFEATED:
		return
	if not is_powered:
		return
	if _boss_state == BossState.INACTIVE:
		_start_maestro_phase_1()
	if _boss_state == BossState.PHASE_1_SHIELD:
		_start_maestro_phase_2()


func _compute_current_phase1_shield() -> float:
	var active_receivers: int = 0
	if _is_node_powered(_west_laser_receiver):
		active_receivers += 1
	if _is_node_powered(_east_laser_receiver):
		active_receivers += 1
	return clampf(BOSS_MAX_SHIELD - float(active_receivers) * BOSS_SHIELD_STEP, 0.0, BOSS_MAX_SHIELD)


func _start_maestro_phase_2() -> void:
	if _boss_state == BossState.PHASE_2_EXPOSED or _boss_state == BossState.DEFEATED:
		return

	_boss_state = BossState.PHASE_2_EXPOSED
	_boss_shield = 0.0
	_shockwave_timer = 0.0
	_shockwave_flash_timer = 0.0

	if is_instance_valid(_harmonic_shield_mesh) and _harmonic_shield_mesh is MeshInstance3D:
		_harmonic_shield_mesh.visible = false
	if _organ_core_mat != null:
		_organ_core_mat.albedo_color = Color(1.0, 0.34, 0.14, 1.0)
		_organ_core_mat.emission = Color(1.0, 0.28, 0.12, 1.0)
		_organ_core_mat.emission_energy_multiplier = 4.4
	if is_instance_valid(_organ_core_light) and _organ_core_light is OmniLight3D:
		_organ_core_light.light_color = Color(1.0, 0.42, 0.18, 1.0)
		_organ_core_light.light_energy = 2.85

	# Retract flush armored hatch caps so twin stage lifts can rise cleanly
	_set_hatch_cap_enabled(_west_hatch_cap, false)
	_set_hatch_cap_enabled(_east_hatch_cap, false)

	if not _is_solving_for_test:
		var mortar_specs: Array[Dictionary] = [
			{"type": &"enemy_mortar", "pos": Vector3(-14.20, 1.25, -91.50), "yaw_deg": 180.0},
			{"type": &"enemy_mortar", "pos": Vector3(14.20, 1.25, -91.50), "yaw_deg": 180.0},
		]
		_p2_mortar_enemies = spawn_enemy_wave(&"maestro_p2_mortars", mortar_specs)
		if _p2_mortar_enemies.size() >= 1:
			_west_mortar_enemy = _p2_mortar_enemies[0]
		if _p2_mortar_enemies.size() >= 2:
			_east_mortar_enemy = _p2_mortar_enemies[1]

		var stalker_specs: Array[Dictionary] = [
			{"type": &"enemy_star_stalker", "pos": Vector3(-4.80, 0.10, -82.50), "yaw_deg": 180.0},
			{"type": &"enemy_star_stalker", "pos": Vector3(4.80, 0.10, -82.50), "yaw_deg": 180.0},
		]
		_p2_stalker_enemies = spawn_enemy_wave(&"maestro_p2_stalkers", stalker_specs)

		broadcast_aurelius_pa(
			"AURELIUS RESONANCE OVERDRIVE · Harmonic Shield collapsed! Elevating primary organ couplings and initiating standing-wave acoustic shockwaves · shelter outside Faraday cages is prohibited.",
			7.2,
			3
		)
		update_stage_objective(
			"Shelter inside Companion Boiler Faraday Domes during shockwaves · pierce both raised Organ Couplings and destroy both Stage Mortars",
			Vector3(0.0, 2.65, -90.50)
		)

	_boss_bar_active = true
	_recalculate_and_sync_phase2_hp(true)


func _set_hatch_cap_enabled(hatch_body: StaticBody3D, enabled: bool) -> void:
	if not (is_instance_valid(hatch_body) and hatch_body is StaticBody3D):
		return
	hatch_body.visible = enabled
	if enabled:
		PhysicsLayersScript.configure_static(hatch_body)
	else:
		hatch_body.collision_layer = 0
		hatch_body.collision_mask = 0
	for child: Node in hatch_body.get_children():
		if is_instance_valid(child) and child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not enabled


func _step_phase_2_lifts(dt: float) -> void:
	if _lift_progress >= 1.0:
		return
	var next_prog: float = minf(1.0, _lift_progress + dt / maxf(0.1, LIFT_ELEVATE_DURATION_SEC))
	_set_stage_lifts_progress(next_prog)


func _set_stage_lifts_progress(progress: float) -> void:
	_lift_progress = clampf(progress, 0.0, 1.0)
	var eased: float = _lift_progress * _lift_progress * (3.0 - 2.0 * _lift_progress)
	var plinth_y: float = lerpf(LIFT_PLINTH_HIDDEN_CENTER_Y, LIFT_PLINTH_RAISED_CENTER_Y, eased)
	var coupling_y: float = lerpf(COUPLING_HIDDEN_Y, COUPLING_RAISED_Y, eased)

	if is_instance_valid(_west_lift_plinth) and _west_lift_plinth is StaticBody3D:
		_west_lift_plinth.position.y = plinth_y
		_sync_static_body_jolt(_west_lift_plinth)
	if is_instance_valid(_east_lift_plinth) and _east_lift_plinth is StaticBody3D:
		_east_lift_plinth.position.y = plinth_y
		_sync_static_body_jolt(_east_lift_plinth)

	if is_instance_valid(_west_organ_coupling) and _west_organ_coupling is Node3D:
		_west_organ_coupling.position.y = coupling_y
		if _west_organ_coupling.has_method(&"sync_jolt_transforms"):
			_west_organ_coupling.call(&"sync_jolt_transforms")
	if is_instance_valid(_east_organ_coupling) and _east_organ_coupling is Node3D:
		_east_organ_coupling.position.y = coupling_y
		if _east_organ_coupling.has_method(&"sync_jolt_transforms"):
			_east_organ_coupling.call(&"sync_jolt_transforms")


func _sync_static_body_jolt(body: StaticBody3D) -> void:
	if not (is_instance_valid(body) and body is StaticBody3D):
		return
	if not body.is_inside_tree() or not body.global_transform.is_finite():
		return
	var b_rid: RID = body.get_rid()
	if b_rid.is_valid():
		PhysicsServer3D.body_set_state(
			b_rid,
			PhysicsServer3D.BODY_STATE_TRANSFORM,
			body.global_transform
		)


func _on_west_coupling_state_changed(_node_id: StringName, is_active: bool) -> void:
	if not is_active:
		return
	_p2_west_coupling_done = true
	if _boss_state == BossState.PHASE_2_EXPOSED and not _is_solving_for_test:
		_recalculate_and_sync_phase2_hp(false)


func _on_east_coupling_state_changed(_node_id: StringName, is_active: bool) -> void:
	if not is_active:
		return
	_p2_east_coupling_done = true
	if _boss_state == BossState.PHASE_2_EXPOSED and not _is_solving_for_test:
		_recalculate_and_sync_phase2_hp(false)


func _poll_phase_2_targets() -> void:
	if _boss_state != BossState.PHASE_2_EXPOSED or _is_solving_for_test:
		return

	var changed: bool = false
	if (not _p2_west_coupling_done) and _is_node_powered(_west_organ_coupling):
		_p2_west_coupling_done = true
		changed = true
	if (not _p2_east_coupling_done) and _is_node_powered(_east_organ_coupling):
		_p2_east_coupling_done = true
		changed = true
	if (not _p2_west_mortar_done) and _is_enemy_defeated(_west_mortar_enemy):
		_p2_west_mortar_done = true
		changed = true
	if (not _p2_east_mortar_done) and _is_enemy_defeated(_east_mortar_enemy):
		_p2_east_mortar_done = true
		changed = true

	if changed:
		_recalculate_and_sync_phase2_hp(false)


func _recalculate_and_sync_phase2_hp(force_emit: bool) -> void:
	var completed_targets: int = 0
	if _p2_west_coupling_done:
		completed_targets += 1
	if _p2_east_coupling_done:
		completed_targets += 1
	if _p2_west_mortar_done:
		completed_targets += 1
	if _p2_east_mortar_done:
		completed_targets += 1

	var next_hp: float = maxf(0.0, BOSS_MAX_HP - float(completed_targets) * BOSS_TARGET_HP_STEP)
	var hp_changed: bool = not is_equal_approx(_boss_hp, next_hp)
	_boss_hp = next_hp

	if _boss_hp <= 0.0:
		_complete_maestro_defeat(false)
		return

	if hp_changed or force_emit:
		_boss_bar_active = true
		_emit_boss_health(BOSS_DISPLAY_NAME, _boss_hp, BOSS_MAX_HP, 0.0, BOSS_MAX_SHIELD, 2)


func _step_phase_2_shockwaves(dt: float) -> void:
	_shockwave_timer += dt
	if _shockwave_flash_timer > 0.0:
		_shockwave_flash_timer = maxf(0.0, _shockwave_flash_timer - dt)

	var telegraph_start: float = SHOCKWAVE_INTERVAL_SEC - SHOCKWAVE_TELEGRAPH_SEC
	if _shockwave_timer >= SHOCKWAVE_INTERVAL_SEC:
		_shockwave_timer -= SHOCKWAVE_INTERVAL_SEC
		_shockwave_flash_timer = 0.32
		_fire_maestro_acoustic_shockwave()

	if _shockwave_timer >= telegraph_start:
		var t_prog: float = clampf(
			(_shockwave_timer - telegraph_start) / maxf(0.1, SHOCKWAVE_TELEGRAPH_SEC),
			0.0,
			1.0
		)
		if is_instance_valid(_shockwave_ring_mesh) and _shockwave_ring_mesh is MeshInstance3D:
			_shockwave_ring_mesh.visible = true
			var ring_scale: float = lerpf(1.4, 21.5, t_prog)
			_shockwave_ring_mesh.scale = Vector3(ring_scale, 1.0, ring_scale)
		if _shockwave_ring_mat != null:
			_shockwave_ring_mat.albedo_color = Color(1.0, 0.36, 0.16, lerpf(0.28, 0.86, t_prog))
		if is_instance_valid(_organ_core_light) and _organ_core_light is OmniLight3D:
			_organ_core_light.light_energy = lerpf(2.8, 5.4, t_prog)
		if _organ_core_mat != null:
			_organ_core_mat.emission_energy_multiplier = lerpf(4.2, 7.6, t_prog)
	elif _shockwave_flash_timer > 0.0:
		var f_ratio: float = clampf(_shockwave_flash_timer / 0.32, 0.0, 1.0)
		if is_instance_valid(_shockwave_ring_mesh) and _shockwave_ring_mesh is MeshInstance3D:
			_shockwave_ring_mesh.visible = true
			_shockwave_ring_mesh.scale = Vector3(23.5, 1.0, 23.5)
		if _shockwave_ring_mat != null:
			_shockwave_ring_mat.albedo_color = Color(1.0, 0.82, 0.34, 0.78 * f_ratio)
	else:
		if is_instance_valid(_shockwave_ring_mesh) and _shockwave_ring_mesh is MeshInstance3D:
			_shockwave_ring_mesh.visible = false
		if is_instance_valid(_organ_core_light) and _organ_core_light is OmniLight3D:
			_organ_core_light.light_energy = 2.65 + 0.35 * sin(_organ_anim_time * 7.5)
		if _organ_core_mat != null:
			_organ_core_mat.emission_energy_multiplier = 4.2 + 0.65 * sin(_organ_anim_time * 7.5)


func _fire_maestro_acoustic_shockwave() -> void:
	if not is_inside_tree():
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var shock_origin_world: Vector3 = to_global(Vector3(0.0, 3.20, -95.00))
	for node: Node in tree.get_nodes_in_group(&"player"):
		if not (is_instance_valid(node) and node is Node3D):
			continue
		var p3d: Node3D = node as Node3D
		if not p3d.is_inside_tree() or not p3d.global_position.is_finite():
			continue

		var local_p: Vector3 = to_local(p3d.global_position)
		if (
			not local_p.is_finite()
			or local_p.z > AUDITORIUM_NORTH_ENTRY_Z
			or local_p.z > AUDITORIUM_MEZZANINE_SAFE_Z
		):
			continue

		if _is_player_protected_by_faraday_dome(p3d):
			continue

		if p3d.has_method(&"apply_damage"):
			p3d.call(
				&"apply_damage",
				SHOCKWAVE_DAMAGE_EMP,
				shock_origin_world,
				self,
				&"emp",
				false
			)


func _is_player_protected_by_faraday_dome(player: Node3D) -> bool:
	if not (is_instance_valid(player) and player is Node3D):
		return false
	if player.has_method(&"is_faraday_shielded") and bool(player.call(&"is_faraday_shielded")):
		return true
	if player.has_meta(&"faraday_shielded") and bool(player.get_meta(&"faraday_shielded")):
		return true

	var p_pos: Vector3 = player.global_position
	if not p_pos.is_finite():
		return false

	var candidate_cubes: Array[Node3D] = []
	if is_instance_valid(_west_faraday_cube) and _west_faraday_cube is Node3D:
		candidate_cubes.append(_west_faraday_cube)
	if is_instance_valid(_east_faraday_cube) and _east_faraday_cube is Node3D:
		candidate_cubes.append(_east_faraday_cube)

	var tree: SceneTree = get_tree()
	if tree != null:
		for c_node: Node in tree.get_nodes_in_group(&"faraday_cubes"):
			if is_instance_valid(c_node) and c_node is Node3D:
				var c3d: Node3D = c_node as Node3D
				if not candidate_cubes.has(c3d):
					var c_var: StringName = &""
					if c3d.has_method(&"get_cube_variant"):
						c_var = StringName(str(c3d.call(&"get_cube_variant")))
					elif "cube_variant" in c3d:
						c_var = StringName(str(c3d.get(&"cube_variant")))
					if c_var == &"companion_boiler":
						candidate_cubes.append(c3d)

	for cube: Node3D in candidate_cubes:
		if not (is_instance_valid(cube) and cube is Node3D and cube.is_inside_tree()):
			continue
		var c_pos: Vector3 = cube.global_position
		if not c_pos.is_finite():
			continue
		if p_pos.distance_to(c_pos) <= FARADAY_DOME_PROTECT_RADIUS_M:
			return true
		var p_torso: Vector3 = p_pos + Vector3(0.0, 0.85, 0.0)
		if p_torso.distance_to(c_pos) <= FARADAY_DOME_PROTECT_RADIUS_M:
			return true

	return false


func _complete_maestro_defeat(silent_for_test: bool = false) -> void:
	var already_defeated: bool = (_boss_state == BossState.DEFEATED)
	_boss_state = BossState.DEFEATED
	_boss_hp = 0.0
	_boss_shield = 0.0
	_shockwave_timer = 0.0
	_shockwave_flash_timer = 0.0

	if is_instance_valid(_harmonic_shield_mesh) and _harmonic_shield_mesh is MeshInstance3D:
		_harmonic_shield_mesh.visible = false
	if is_instance_valid(_shockwave_ring_mesh) and _shockwave_ring_mesh is MeshInstance3D:
		_shockwave_ring_mesh.visible = false
	if _organ_core_mat != null:
		_organ_core_mat.albedo_color = Color(0.42, 0.34, 0.22, 1.0)
		_organ_core_mat.emission = Color(0.75, 0.56, 0.22, 1.0)
		_organ_core_mat.emission_energy_multiplier = 0.55
	if is_instance_valid(_organ_core_light) and _organ_core_light is OmniLight3D:
		_organ_core_light.light_color = Color(0.96, 0.82, 0.56, 1.0)
		_organ_core_light.light_energy = 0.75

	_cleanup_surviving_arena_minions()

	# Cleanly clear and hide HUD boss bar
	_emit_boss_health(BOSS_DISPLAY_NAME, 0.0, BOSS_MAX_HP, 0.0, BOSS_MAX_SHIELD, 2)
	_boss_bar_active = false

	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	if not already_defeated and not silent_for_test:
		broadcast_aurelius_pa(
			"AURELIUS STAGE CRITICAL · Auditorium standing-wave array shattered by Lorentz railgun penetration · unexcused early departure logged.",
			7.0,
			3
		)
		trigger_stage_cutscene(&"cs_08_elliott_horror")
		update_stage_objective(
			"Proceed backstage to the Exit Airlock Elevator",
			Vector3(0.0, 2.20, -104.20)
		)


func _cleanup_surviving_arena_minions() -> void:
	var all_minions: Array[Node3D] = []
	for v_enemy: Node3D in _p1_valkyrie_enemies:
		if is_instance_valid(v_enemy) and v_enemy is Node3D:
			all_minions.append(v_enemy)
	for s_enemy: Node3D in _p2_stalker_enemies:
		if is_instance_valid(s_enemy) and s_enemy is Node3D:
			all_minions.append(s_enemy)
	for m_enemy: Node3D in _p2_mortar_enemies:
		if is_instance_valid(m_enemy) and m_enemy is Node3D:
			all_minions.append(m_enemy)

	for minion: Node3D in all_minions:
		if not (is_instance_valid(minion) and minion is Node3D):
			continue
		if minion.is_queued_for_deletion():
			continue
		_eliminate_enemy_for_test(minion)

	_p1_valkyrie_enemies.clear()
	_p2_stalker_enemies.clear()
	_p2_mortar_enemies.clear()


# ==============================================================================
# Organ Idle & Phase 1 Ambient Animations
# ==============================================================================

func _animate_organ_idle() -> void:
	if _harmonic_shield_mat != null:
		_harmonic_shield_mat.emission_energy_multiplier = 1.9 + 0.35 * sin(_organ_anim_time * 2.4)
	if is_instance_valid(_organ_core_light) and _organ_core_light is OmniLight3D:
		_organ_core_light.light_energy = 1.95 + 0.25 * sin(_organ_anim_time * 2.4)


func _animate_organ_phase_1() -> void:
	if _harmonic_shield_mat != null:
		var shield_ratio: float = clampf(_boss_shield / maxf(1.0, BOSS_MAX_SHIELD), 0.25, 1.0)
		_harmonic_shield_mat.emission_energy_multiplier = (2.2 + 0.65 * sin(_organ_anim_time * 4.8)) * shield_ratio
		_harmonic_shield_mat.albedo_color.a = 0.14 + 0.14 * shield_ratio
	if is_instance_valid(_organ_core_light) and _organ_core_light is OmniLight3D:
		_organ_core_light.light_energy = 2.35 + 0.40 * sin(_organ_anim_time * 5.2)


# ==============================================================================
# Checkpoint Restore & Automated Test Solver Hooks
# ==============================================================================

func on_checkpoint_restored(checkpoint_id: StringName = &"", player: Node3D = null) -> void:
	_railgun_empty_timer = 0.0
	_replenish_railgun_on_checkpoint_restore(checkpoint_id, player)

	if checkpoint_id == &"spawn" or checkpoint_id == &"stage_start" or checkpoint_id == &"cp_fly_loft":
		if _boss_bar_active:
			_emit_boss_health(BOSS_DISPLAY_NAME, 0.0, BOSS_MAX_HP, 0.0, BOSS_MAX_SHIELD, 1)
			_boss_bar_active = false
		return

	if checkpoint_id == &"cp_auditorium_boss" or _boss_state == BossState.PHASE_1_SHIELD or _boss_state == BossState.PHASE_2_EXPOSED:
		_ensure_auditorium_faraday_cubes_valid(checkpoint_id == &"cp_auditorium_boss")

	if checkpoint_id == &"cp_auditorium_boss":
		_shockwave_cycle_timer = 0.0
		_shockwave_flash_timer = 0.0
		if is_instance_valid(_shockwave_ring_mesh) and _shockwave_ring_mesh is MeshInstance3D:
			_shockwave_ring_mesh.visible = false

	if _boss_state == BossState.PHASE_1_SHIELD:
		_boss_shield = _compute_current_phase1_shield()
		_boss_bar_active = true
		_emit_boss_health(BOSS_DISPLAY_NAME, _boss_hp, BOSS_MAX_HP, _boss_shield, BOSS_MAX_SHIELD, 1)
	elif _boss_state == BossState.PHASE_2_EXPOSED:
		_shockwave_cycle_timer = 0.0
		_shockwave_flash_timer = 0.0
		if is_instance_valid(_shockwave_ring_mesh) and _shockwave_ring_mesh is MeshInstance3D:
			_shockwave_ring_mesh.visible = false
		_boss_bar_active = true
		_emit_boss_health(BOSS_DISPLAY_NAME, _boss_hp, BOSS_MAX_HP, 0.0, BOSS_MAX_SHIELD, 2)
	else:
		_boss_bar_active = false
		_emit_boss_health(BOSS_DISPLAY_NAME, 0.0, BOSS_MAX_HP, 0.0, BOSS_MAX_SHIELD, 1)


func _replenish_railgun_on_checkpoint_restore(checkpoint_id: StringName, player: Node3D = null) -> void:
	var wid: StringName = SchemasScript.WEAPON_LORENTZ_RAILGUN
	var gs: Node = _get_autoload(&"GameState")
	var non_spawn_cp: bool = (
		checkpoint_id != &""
		and checkpoint_id != &"spawn"
		and checkpoint_id != &"stage_start"
	)

	if is_instance_valid(gs) and gs is Node:
		var already_unlocked: bool = (
			bool(gs.call(&"has_weapon", wid)) if gs.has_method(&"has_weapon") else false
		)
		if non_spawn_cp or already_unlocked:
			if gs.has_method(&"unlock_weapon"):
				gs.call(&"unlock_weapon", wid)
			var cur_mag: int = 0
			var cur_res: int = 0
			if gs.has_method(&"get_weapon_ammo"):
				var ammo_var: Variant = gs.call(&"get_weapon_ammo", wid)
				if ammo_var is Dictionary:
					var ammo_d: Dictionary = ammo_var as Dictionary
					cur_mag = int(ammo_d.get("mag", 0))
					cur_res = int(ammo_d.get("reserve", 0))
			var next_mag: int = maxi(cur_mag, RAILGUN_FULL_MAG)
			var next_res: int = maxi(cur_res, RAILGUN_FULL_RESERVE)
			_set_and_broadcast_railgun_ammo(gs, next_mag, next_res, player)
		return

	if non_spawn_cp and is_instance_valid(player) and player is Node3D:
		_sync_standalone_weapon_rig_railgun_ammo(player, RAILGUN_FULL_MAG, RAILGUN_FULL_RESERVE)


func _step_railgun_softlock_guard(dt: float) -> void:
	if not _has_unpowered_rail_breakers():
		_railgun_empty_timer = 0.0
		return

	var wid: StringName = SchemasScript.WEAPON_LORENTZ_RAILGUN
	var gs: Node = _get_autoload(&"GameState")
	if not (is_instance_valid(gs) and gs is Node):
		_railgun_empty_timer = 0.0
		return

	var unlocked: bool = bool(gs.call(&"has_weapon", wid)) if gs.has_method(&"has_weapon") else false
	if not unlocked:
		_railgun_empty_timer = 0.0
		return

	var cur_mag: int = 0
	var cur_res: int = 0
	if gs.has_method(&"get_weapon_ammo"):
		var ammo_var: Variant = gs.call(&"get_weapon_ammo", wid)
		if ammo_var is Dictionary:
			var ammo_d: Dictionary = ammo_var as Dictionary
			cur_mag = int(ammo_d.get("mag", 0))
			cur_res = int(ammo_d.get("reserve", 0))

	if cur_mag <= 0 and cur_res <= 0:
		_railgun_empty_timer += dt
		if _railgun_empty_timer > RAILGUN_EMPTY_GRACE_SEC:
			_railgun_empty_timer = 0.0
			_set_and_broadcast_railgun_ammo(gs, RAILGUN_EMERGENCY_MAG, RAILGUN_EMERGENCY_RESERVE, null)
	else:
		_railgun_empty_timer = 0.0


func _has_unpowered_rail_breakers() -> bool:
	if _boss_state == BossState.DEFEATED:
		return false
	if not _is_node_powered(_proctor_breaker):
		return true
	if not _is_node_powered(_west_fly_breaker):
		return true
	if not _is_node_powered(_east_fly_breaker):
		return true
	if not _is_node_powered(_west_organ_coupling):
		return true
	if not _is_node_powered(_east_organ_coupling):
		return true
	return false


func _set_and_broadcast_railgun_ammo(
	gs: Node,
	mag_val: int,
	reserve_val: int,
	player_hint: Node3D = null
) -> void:
	var wid: StringName = SchemasScript.WEAPON_LORENTZ_RAILGUN
	var safe_mag: int = maxi(0, mag_val)
	var safe_res: int = maxi(0, reserve_val)

	if is_instance_valid(gs) and gs is Node and gs.has_method(&"set_weapon_ammo"):
		gs.call(&"set_weapon_ammo", wid, safe_mag, safe_res)

	if is_instance_valid(player_hint) and player_hint is Node3D:
		_sync_standalone_weapon_rig_railgun_ammo(player_hint, safe_mag, safe_res)

	var is_active_railgun: bool = false
	if is_instance_valid(gs) and gs is Node and ("active_weapon_id" in gs):
		var active_var: Variant = gs.get(&"active_weapon_id")
		if active_var is StringName and (active_var as StringName) == wid:
			is_active_railgun = true

	if is_active_railgun:
		var bus: Node = _get_autoload(&"EventBus")
		if is_instance_valid(bus) and bus is Node:
			if bus.has_signal(&"ammo_changed"):
				bus.emit_signal(&"ammo_changed", wid, safe_mag, safe_res)
			if bus.has_signal(&"weapon_switched"):
				bus.emit_signal(&"weapon_switched", wid, safe_mag, safe_res)


func _sync_standalone_weapon_rig_railgun_ammo(player: Node3D, mag_val: int, reserve_val: int) -> void:
	if not (is_instance_valid(player) and player is Node3D):
		return
	if not player.has_method(&"get_weapon_rig"):
		return
	var rig_var: Variant = player.call(&"get_weapon_rig")
	if not (is_instance_valid(rig_var) and rig_var is Node):
		return
	var rig: Node = rig_var as Node
	if "_fallback_ammo" in rig:
		var fb_var: Variant = rig.get(&"_fallback_ammo")
		if fb_var is Dictionary:
			var fb_dict: Dictionary = fb_var as Dictionary
			fb_dict[SchemasScript.WEAPON_LORENTZ_RAILGUN] = {
				"mag": maxi(0, mag_val),
				"reserve": maxi(0, reserve_val),
			}


func _ensure_auditorium_faraday_cubes_valid(force_rehome_if_displaced: bool) -> void:
	_west_faraday_cube = _recover_or_rehome_faraday_cube(
		_west_faraday_cube,
		WEST_FARADAY_HOME_POS,
		force_rehome_if_displaced
	)
	_east_faraday_cube = _recover_or_rehome_faraday_cube(
		_east_faraday_cube,
		EAST_FARADAY_HOME_POS,
		force_rehome_if_displaced
	)


func _recover_or_rehome_faraday_cube(
	cube_ref: Node3D,
	home_local_pos: Vector3,
	force_rehome_if_displaced: bool
) -> Node3D:
	if not (is_instance_valid(cube_ref) and cube_ref is Node3D) or cube_ref.is_queued_for_deletion():
		return spawn_faraday_cube(&"companion_boiler", home_local_pos)

	if not force_rehome_if_displaced:
		return cube_ref

	var local_pos: Vector3 = cube_ref.position
	if is_inside_tree() and cube_ref.is_inside_tree() and cube_ref.global_position.is_finite():
		local_pos = to_local(cube_ref.global_position)

	var displaced: bool = (
		not local_pos.is_finite()
		or local_pos.y > 2.2
		or local_pos.z > -56.0
		or absf(local_pos.x) > 17.2
		or local_pos.z < -98.5
		or local_pos.y < -0.5
	)
	if not displaced:
		return cube_ref

	var target_world_xform: Transform3D = Transform3D(Basis.IDENTITY, home_local_pos)
	if is_inside_tree() and cube_ref.is_inside_tree():
		var world_pos: Vector3 = to_global(home_local_pos)
		var stage_basis: Basis = Basis.IDENTITY
		if global_transform.basis.is_finite() and absf(global_transform.basis.determinant()) > 1e-6:
			stage_basis = global_transform.basis.orthonormalized()
		target_world_xform = Transform3D(stage_basis, world_pos)
		cube_ref.global_transform = target_world_xform
	else:
		cube_ref.transform = target_world_xform

	if is_instance_valid(cube_ref) and cube_ref is RigidBody3D:
		var rb: RigidBody3D = cube_ref as RigidBody3D
		rb.freeze = false
		rb.linear_velocity = Vector3.ZERO
		rb.angular_velocity = Vector3.ZERO
		rb.sleeping = false
		var b_rid: RID = rb.get_rid()
		if b_rid.is_valid():
			PhysicsServer3D.body_set_state(b_rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(b_rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(b_rid, PhysicsServer3D.BODY_STATE_TRANSFORM, target_world_xform)
			PhysicsServer3D.body_set_state(b_rid, PhysicsServer3D.BODY_STATE_SLEEPING, false)

	return cube_ref


func solve_for_automated_test() -> bool:
	ensure_stage_built()
	_is_solving_for_test = true

	# 1. Unlock and equip Lorentz Railgun if GameState is mounted
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if gs.has_method(&"unlock_weapon"):
			gs.call(&"unlock_weapon", SchemasScript.WEAPON_LORENTZ_RAILGUN)
		if gs.has_method(&"set_active_weapon"):
			gs.call(&"set_active_weapon", SchemasScript.WEAPON_LORENTZ_RAILGUN)

	# 2. Retract Phase 1 hatch caps and snap Phase 2 stage lifts to 1.0 with Jolt transforms synced
	_set_hatch_cap_enabled(_west_hatch_cap, false)
	_set_hatch_cap_enabled(_east_hatch_cap, false)
	_set_stage_lifts_progress(1.0)

	# 3. Deterministically solve all base stage puzzles, doors, gates, and waves
	var base_ok: bool = super.solve_for_automated_test()

	# 4. Mark all MAESTRO-VI Phase 2 targets complete, clear HUD boss bar, and unlock Exit Airlock
	_p2_west_coupling_done = true
	_p2_east_coupling_done = true
	_p2_west_mortar_done = true
	_p2_east_mortar_done = true
	_complete_maestro_defeat(true)

	_is_solving_for_test = false

	var exit_unlocked: bool = false
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)
		if exit_airlock.has_method(&"is_unlocked"):
			exit_unlocked = bool(exit_airlock.call(&"is_unlocked"))
		elif exit_airlock.has_method(&"is_powered"):
			exit_unlocked = bool(exit_airlock.call(&"is_powered"))
		elif "_is_unlocked" in exit_airlock:
			exit_unlocked = bool(exit_airlock.get(&"_is_unlocked"))
		elif "_unlocked" in exit_airlock:
			exit_unlocked = bool(exit_airlock.get(&"_unlocked"))
		else:
			exit_unlocked = true

	return base_ok and exit_unlocked


# ==============================================================================
# Internal State & EventBus Helpers
# ==============================================================================

func _emit_boss_health(
	b_name: String,
	hp_val: float,
	max_hp_val: float,
	shld_val: float,
	max_shld_val: float,
	phase_num: int
) -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node and bus.has_signal(&"boss_health_changed"):
		bus.emit_signal(
			&"boss_health_changed",
			_sanitize_display_text(b_name),
			hp_val,
			max_hp_val,
			shld_val,
			max_shld_val,
			phase_num
		)


func _is_node_powered(node: Node3D) -> bool:
	if not (is_instance_valid(node) and node is Node3D):
		return false
	if node.has_method(&"is_powered"):
		return bool(node.call(&"is_powered"))
	if node.has_method(&"is_active"):
		return bool(node.call(&"is_active"))
	if node.has_method(&"is_shattered"):
		return bool(node.call(&"is_shattered"))
	return false


func _is_enemy_defeated(enemy: Node3D) -> bool:
	if not (is_instance_valid(enemy) and enemy is Node3D):
		return true
	if enemy.is_queued_for_deletion():
		return true
	if "is_dead" in enemy and bool(enemy.get(&"is_dead")):
		return true
	if "hp" in enemy:
		var hp_val: float = float(enemy.get(&"hp"))
		if is_finite(hp_val) and hp_val <= 0.0:
			return true
	return false
