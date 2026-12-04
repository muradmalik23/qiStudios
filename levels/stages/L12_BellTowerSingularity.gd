class_name L12_BellTowerSingularity
extends "res://levels/CampaignStageBase.gd"
## Stage 12 (L12): The Bell Tower Singularity — Act III Grand Finale!
## Zone 1: -6.00m Sub-Plaza Resistance Rally Vault, Final Armory & Sealed Grand Limestone Ascent Hall.
## Zone 2: 90m x 90m Rain-Lashed 1:1 Purdue Bell Tower Plaza & 3-Stage PETE-OMEGA Puzzle-Boss.
## Zone 3: Sealed 2-Flight Sub-Tower Stairwell & -12.00m Obsidian-and-Gold Anvil-X Singularity Nexus
##         with Triple-Redundant Dual Ending Selection (Ending A: Hard Reset · Ending B: Root Access).

const StageVistaBuilderScript = preload("res://levels/components/StageVistaBuilder.gd")

const STAGE_TITLE_TEXT: String = "The Bell Tower Singularity"
const STAGE_SUBTITLE_TEXT: String = "ACT III FINALE · 1:1 PURDUE BELL TOWER & ANVIL NEXUS"

# Canonical Elevations (0.00mm butt-seamed across all 3 zones)
const SUB_PLAZA_Y: float = -6.00
const PLAZA_TOP_Y: float = 0.025
const PLAZA_SLAB_THICK_M: float = 0.50
const PLAZA_SLAB_CENTER_Y: float = -0.225
const PLAZA_SLAB_UNDERSIDE_Y: float = -0.475
const MID_GALLERY_Y: float = -3.40
const NEXUS_FLOOR_Y: float = -12.00
const KILL_PLANE_Y: float = -28.00

# Zone 2 Boss & Carillon Constants
const COUPLER_MAX_HP: float = 260.0
const COUPLER_CONDUIT_OVERLOAD_DMG: float = 140.0
const COUPLER_BOSS_EMP_BACKLASH: float = 200.0
const TETHER_SEVER_BOSS_EMP_DMG: float = 450.0
const BULL_CHARGE_COUPLER_RADIUS_M: float = 3.60

const CARILLON_PERIOD_SEC: float = 9.50
const CARILLON_TELEGRAPH_SEC: float = 2.20
const CARILLON_WAVE_DURATION_SEC: float = 1.60
const CARILLON_MAX_RADIUS_M: float = 58.00
const CARILLON_EMP_STUN_SEC: float = 2.20
const CARILLON_EMP_DAMAGE: float = 18.00
const FARADAY_DOME_SAFE_DIST_M: float = 3.10

# Shadowless Atmospheric Lighting Palette
const COL_VAULT_WARM: Color = Color(1.00, 0.84, 0.58, 1.0)
const COL_STORM_SLATE: Color = Color(0.68, 0.78, 0.94, 1.0)
const COL_PURDUE_GOLD: Color = Color(1.00, 0.76, 0.24, 1.0)
const COL_PANOPTICON_CRIMSON: Color = Color(0.96, 0.24, 0.20, 1.0)
const COL_NEXUS_GOLD: Color = Color(0.98, 0.78, 0.30, 1.0)
const COL_NEXUS_CRIMSON: Color = Color(0.94, 0.26, 0.24, 1.0)

const COUPLER_CORNER_XZ: Array[Vector2] = [
	Vector2(28.0, 28.0),
	Vector2(-28.0, 28.0),
	Vector2(28.0, -28.0),
	Vector2(-28.0, -28.0),
]

const LN2_VALVE_SPECS: Array[Dictionary] = [
	{"id": &"L12_LN2_SE", "pos": Vector3(20.0, 0.025, 22.0), "yaw": -135.0},
	{"id": &"L12_LN2_SW", "pos": Vector3(-20.0, 0.025, 22.0), "yaw": 135.0},
	{"id": &"L12_LN2_NE", "pos": Vector3(20.0, 0.025, -22.0), "yaw": -45.0},
	{"id": &"L12_LN2_NW", "pos": Vector3(-20.0, 0.025, -22.0), "yaw": 45.0},
]

const FARADAY_PLINTH_POS_SW: Vector3 = Vector3(-11.5, 0.55, 11.0)
const FARADAY_PLINTH_POS_NE: Vector3 = Vector3(11.5, 0.55, -11.0)


## Shootable & interactable Anvil-X Singularity Receptor Node for [LMB]/[RMB] weapon fire,
## quickhack, or [E] direct selection of Ending A (Hard Reset) vs Ending B (Root Access).
class _NexusEndingReceptor extends StaticBody3D:
	signal receptor_activated(ending_id: StringName, actor: Node)

	var ending_id: StringName = &""
	var prompt_label: String = ""
	var _orb_mesh: MeshInstance3D = null
	var _orb_mat: StandardMaterial3D = null
	var _triggered: bool = false

	func configure_receptor(
		p_ending_id: StringName,
		p_prompt: String,
		accent_col: Color
	) -> void:
		ending_id = p_ending_id
		prompt_label = p_prompt
		add_to_group(&"interactable")
		add_to_group(&"hackable")

		PhysicsLayersScript.apply(
			self,
			PhysicsLayersScript.DYNAMIC_PROPS
			| PhysicsLayersScript.ENEMIES_NPCS
			| PhysicsLayersScript.INTERACT_HACK,
			PhysicsLayersScript.MASK_INTERACT_HACK
		)
		set_meta(&"damage_owner", self)
		set_meta(&"interaction_label", prompt_label)

		var col: CollisionShape3D = CollisionShape3D.new()
		col.name = "ReceptorShape"
		var sph: SphereShape3D = SphereShape3D.new()
		sph.radius = 0.58
		col.shape = sph
		add_child(col)

		var stem_mi: MeshInstance3D = MeshInstance3D.new()
		stem_mi.name = "ReceptorStemMesh"
		var cyl_mesh: CylinderMesh = CylinderMesh.new()
		cyl_mesh.top_radius = 0.14
		cyl_mesh.bottom_radius = 0.22
		cyl_mesh.height = 1.90
		var stem_mat: StandardMaterial3D = StandardMaterial3D.new()
		stem_mat.vertex_color_use_as_albedo = false
		stem_mat.albedo_color = Color(0.16, 0.17, 0.20, 1.0)
		stem_mat.metallic = 0.85
		stem_mat.roughness = 0.28
		cyl_mesh.material = stem_mat
		stem_mi.mesh = cyl_mesh
		stem_mi.position = Vector3(0.0, -1.25, 0.0)
		stem_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stem_mi)

		_orb_mat = StandardMaterial3D.new()
		_orb_mat.vertex_color_use_as_albedo = false
		_orb_mat.albedo_color = accent_col
		_orb_mat.metallic = 0.35
		_orb_mat.roughness = 0.16
		_orb_mat.emission_enabled = true
		_orb_mat.emission = accent_col
		_orb_mat.emission_energy_multiplier = 2.65

		_orb_mesh = MeshInstance3D.new()
		_orb_mesh.name = "ReceptorOrbMesh"
		var sph_mesh: SphereMesh = SphereMesh.new()
		sph_mesh.radius = 0.44
		sph_mesh.height = 0.88
		sph_mesh.radial_segments = 20
		sph_mesh.rings = 12
		sph_mesh.material = _orb_mat
		_orb_mesh.mesh = sph_mesh
		_orb_mesh.material_override = _orb_mat
		_orb_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_orb_mesh)

	func mark_locked_state(selected_id: StringName) -> void:
		_triggered = true
		if is_instance_valid(_orb_mat) and _orb_mat is StandardMaterial3D:
			if selected_id == ending_id:
				_orb_mat.emission_energy_multiplier = 4.20
			else:
				_orb_mat.emission_energy_multiplier = 0.30

	func can_interact(_actor: Variant = null) -> bool:
		return not _triggered

	func get_key_hint() -> String:
		return "[E]"

	func get_prompt_text() -> String:
		return prompt_label

	func get_interaction_prompt() -> String:
		set_meta(&"interaction_label", prompt_label)
		return prompt_label

	func interact(actor: Variant = null) -> bool:
		if _triggered:
			return false
		var actor_node: Node = (actor as Node) if (is_instance_valid(actor) and actor is Node) else null
		receptor_activated.emit(ending_id, actor_node)
		return true

	func apply_damage(
		amount: float,
		_hit_pos: Vector3 = Vector3.ZERO,
		source: Node = null,
		_damage_type: StringName = &"kinetic",
		_is_wp: bool = false
	) -> float:
		if _triggered or not is_finite(amount) or amount <= 0.0:
			return 0.0
		receptor_activated.emit(ending_id, source)
		return amount

	func take_damage(
		amount: float,
		_hit_pos: Vector3 = Vector3.ZERO,
		_impulse: Vector3 = Vector3.ZERO,
		_damage_type: StringName = &"kinetic"
	) -> bool:
		if _triggered or not is_finite(amount) or amount <= 0.0:
			return false
		receptor_activated.emit(ending_id, null)
		return true

	func apply_emp(duration_sec: float = 3.0, _damage: float = 0.0, source: Node = null) -> void:
		if _triggered or not is_finite(duration_sec) or duration_sec <= 0.0:
			return
		receptor_activated.emit(ending_id, source)

	func apply_quickhack(_hack_id: StringName, source: Node = null, _params: Dictionary = {}) -> bool:
		if _triggered:
			return false
		receptor_activated.emit(ending_id, source)
		return true


# ==============================================================================
# Stage Node References & Runtime State
# ==============================================================================

var _active_player: Node3D = null

# Zone 1 references
var _armory_workbench: Node3D = null
var _armory_terminal: Node3D = null
var _ally_witt: Node3D = null
var _ally_torque: Node3D = null
var _ally_sable: Node3D = null
var _plaza_entry_door: Node3D = null

# Zone 2 references (Bell Tower, PETE-OMEGA & 3-Stage Arena)
var _bell_tower_node: Node3D = null
var _volumetric_beam_socket: Node3D = null
var _panopticon_eye_light: OmniLight3D = null
var _belfry_interior_light: OmniLight3D = null
var _rain_particles: GPUParticles3D = null
var _sub_tower_vault_door: Node3D = null

var _pete_omega: Node3D = null
var _couplers: Array[Node3D] = []
var _coupler_gates: Array[Node3D] = []
var _coupler_conduit_nodes: Array[Node3D] = []
var _coupler_conduit_lines: Array[Node3D] = []
var _coupler_shattered_flags: Array[bool] = [false, false, false, false]
var _coupler_overload_dealt: Array[bool] = [false, false, false, false]
var _couplers_destroyed_count: int = 0

var _ln2_valves: Array[Node3D] = []

var _west_laser_emitter: Node3D = null
var _west_laser_prism: Node3D = null
var _west_laser_receiver: Node3D = null
var _east_laser_emitter: Node3D = null
var _east_laser_prism: Node3D = null
var _east_laser_receiver: Node3D = null
var _belfry_tether_conduit: Node3D = null

var _faraday_cube_sw: Node3D = null
var _faraday_cube_ne: Node3D = null
var _carillon_ring_mesh: MeshInstance3D = null
var _carillon_ring_mat: StandardMaterial3D = null
var _carillon_warn_ring_mesh: MeshInstance3D = null

# Zone 3 references (Anvil-X Singularity Nexus & Dual Ending)
var _nexus_quantum_rings: Array[Node3D] = []
var _anvil_core_terminal: Node3D = null
var _console_hard_reset: Node3D = null
var _console_root_access: Node3D = null
var _receptor_hard_reset: _NexusEndingReceptor = null
var _receptor_root_access: _NexusEndingReceptor = null

# Progression & Boss State Machine Flags
var _intro_cutscene_triggered: bool = false
var _rally_briefing_played: bool = false
var _boss_arena_active: bool = false
var _boss_stage: int = 0
var _panopticon_tether_severed: bool = false
var _boss_defeated: bool = false
var _nexus_entered_notified: bool = false

var _carillon_cycle_timer: float = 4.0
var _carillon_telegraph_active: bool = false
var _carillon_telegraph_elapsed: float = 0.0
var _carillon_wave_active: bool = false
var _carillon_wave_elapsed: float = 0.0
var _carillon_prev_radius: float = 0.0
var _carillon_player_hit_this_wave: bool = false
var _carillon_warning_broadcast_sent: bool = false

var _ending_chosen: bool = false
var _selected_ending_id: StringName = &""
var _solving_for_test: bool = false


# ==============================================================================
# Lifecycle
# ==============================================================================

func _init() -> void:
	level_id = &"L12"
	level_index = 12
	stage_title = STAGE_TITLE_TEXT
	stage_subtitle = STAGE_SUBTITLE_TEXT
	is_outdoor_stage = true


func _ready() -> void:
	super._ready()
	_apply_stage_identity()


func _process(delta: float) -> void:
	super._process(delta)
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)

	# Rotate Panopticon volumetric searchlight during Stages 1-2 until severed
	if (
		not _panopticon_tether_severed
		and not _boss_defeated
		and is_instance_valid(_volumetric_beam_socket)
		and _volumetric_beam_socket is Node3D
	):
		var sweep_speed: float = 0.48 if _boss_stage >= 2 else 0.28
		_volumetric_beam_socket.rotate_y(sweep_speed * dt)

	# Rotate superconducting Purdue Old Gold quantum rings in the -12m Anvil-X Nexus
	for idx: int in range(_nexus_quantum_rings.size()):
		var ring_node: Node3D = _nexus_quantum_rings[idx]
		if is_instance_valid(ring_node) and ring_node is Node3D:
			var rate: float = 0.35 + float(idx) * 0.22
			var dir_sign: float = 1.0 if (idx % 2 == 0) else -1.0
			ring_node.rotate_y(rate * dir_sign * dt)


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0 or not is_inside_tree():
		return
	var dt: float = minf(delta, 0.1)

	# 1. Fall-safety recovery plane across the entire stage
	var player: Node3D = _resolve_live_player()
	if is_instance_valid(player) and player is Node3D:
		if player.is_inside_tree() and player.global_position.is_finite():
			if player.global_position.y < KILL_PLANE_Y:
				_recover_actor_from_oob(player)

	# 2. Live 3-Stage PETE-OMEGA Puzzle-Boss Coordinator
	if _boss_arena_active and not _boss_defeated:
		_step_boss_arena_mechanics(dt, player)


func _exit_tree() -> void:
	_reset_global_emp_wave()
	_active_player = null
	_armory_workbench = null
	_armory_terminal = null
	_ally_witt = null
	_ally_torque = null
	_ally_sable = null
	_plaza_entry_door = null
	_bell_tower_node = null
	_volumetric_beam_socket = null
	_panopticon_eye_light = null
	_belfry_interior_light = null
	_rain_particles = null
	_sub_tower_vault_door = null
	_pete_omega = null
	_couplers.clear()
	_coupler_gates.clear()
	_coupler_conduit_nodes.clear()
	_coupler_conduit_lines.clear()
	_ln2_valves.clear()
	_west_laser_emitter = null
	_west_laser_prism = null
	_west_laser_receiver = null
	_east_laser_emitter = null
	_east_laser_prism = null
	_east_laser_receiver = null
	_belfry_tether_conduit = null
	_faraday_cube_sw = null
	_faraday_cube_ne = null
	_carillon_ring_mesh = null
	_carillon_ring_mat = null
	_carillon_warn_ring_mesh = null
	_nexus_quantum_rings.clear()
	_anvil_core_terminal = null
	_console_hard_reset = null
	_console_root_access = null
	_receptor_hard_reset = null
	_receptor_root_access = null
	super._exit_tree()


func _apply_stage_identity() -> void:
	level_id = &"L12"
	level_index = 12
	stage_title = STAGE_TITLE_TEXT
	stage_subtitle = STAGE_SUBTITLE_TEXT
	is_outdoor_stage = true


func on_stage_activated(player: Node3D) -> void:
	super.on_stage_activated(player)
	_apply_stage_identity()
	if is_instance_valid(player) and player is Node3D:
		_active_player = player

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and ("is_in_steam_tunnels" in gs):
		gs.set(&"is_in_steam_tunnels", false)

	_resupply_player_full(player)

	if not _intro_cutscene_triggered and not _solving_for_test:
		_intro_cutscene_triggered = true
		trigger_stage_cutscene(&"cs_12a_bell_tower_ascent")

	if not _rally_briefing_played:
		_rally_briefing_played = true
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
			"Maya, this is the threshold. Top off every cell at the armory · above those limestone steps stands the Bell Tower and AURELIUS's sovereign warden.",
			6.5
		)
		broadcast_ally_radio(
			"TORQUE · FOUNDRY OPS",
			"Lorentz rails are calibrated to full capacitor draw, Maya! Crack those four corner ceramic couplers or bait PETE-OMEGA right through them!",
			5.8
		)
		broadcast_ally_radio(
			"SABLE · 99.9 FM",
			"All campus transmitters are locked onto your visor · shatter the belfry tether and West Lafayette hears the truth live!",
			5.5
		)
		broadcast_aurelius_pa(
			"AURELIUS FINAL EXAM · You have walked beneath the Bell Tower before graduation, Maya Lin. Deploying Sovereign Warden PETE-OMEGA · examination time remaining is zero seconds.",
			7.0,
			3
		)
		update_stage_objective(
			"Ascend the Sub-Plaza Staircase to the 1:1 Purdue Bell Tower Plaza",
			Vector3(0.0, 0.5, 45.2)
		)


func on_checkpoint_restored(checkpoint_id: StringName = &"", player: Node3D = null) -> void:
	_reset_global_emp_wave()
	_stop_carillon_wave_visuals()
	if is_instance_valid(player) and player is Node3D:
		_active_player = player
	_ensure_stage3_faraday_cubes_valid()
	if checkpoint_id == &"cp_bell_tower_plaza" and not _boss_defeated:
		_activate_bell_tower_boss_arena()


# ==============================================================================
# Master Stage Construction
# ==============================================================================

func _build_stage() -> void:
	_apply_stage_identity()
	_reset_global_emp_wave()

	_build_zone1_sub_plaza_rally_and_ascent()
	_build_zone2_bell_tower_plaza_and_boss()
	_build_zone3_sub_tower_stairwell_and_anvil_nexus()
	_build_stage_safety_net()


func _build_stage_safety_net() -> void:
	create_trigger_volume(
		"L12FallSafetyNet",
		Vector3(0.0, KILL_PLANE_Y, 18.0),
		Vector3(240.0, 6.0, 260.0),
		Callable(self, &"_on_fall_safety_entered"),
		false
	)


# ==============================================================================
# ZONE 1: Bell Tower Sub-Plaza Ascent Vault (Y = -6.00m -> +0.025m)
# ==============================================================================

func _build_zone1_sub_plaza_rally_and_ascent() -> void:
	# 1. SubPlazaRallyVault (Y = -6.00m, interior 16.00m x 5.20m x 20.00m)
	var vault_root: Node3D = build_sealed_chamber(
		"SubPlazaRallyVault",
		Vector3(0.0, SUB_PLAZA_Y, 72.00),
		Vector3(16.00, 5.20, 20.00),
		&"terrazzo",
		&"limestone",
		&"dark_ceiling",
		0.40,
		{
			"south": true,
			"north": {
				"width": 4.80,
				"height": 4.60,
				"wall_mat": &"limestone",
				"trim_mat": &"old_gold",
			},
		}
	)

	# 0.00mm threshold bridges sealing South Entry Airlock to SubPlazaRallyVault (Z in [82.00, 82.40])
	build_slab(
		vault_root,
		"EntryAirlockThresholdFloor",
		Vector3(0.0, -6.25, 82.20),
		Vector3(16.80, 0.50, 0.40),
		&"terrazzo",
		true
	)
	build_slab(
		vault_root,
		"EntryAirlockThresholdCeil",
		Vector3(0.0, -0.60, 82.20),
		Vector3(16.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)
	mount_flush_airlock_elevator(
		get_geometry_root(),
		Vector3(0.0, SUB_PLAZA_Y, 82.20),
		16.80,
		5.20,
		180.0,
		&"",
		true,
		&"limestone"
	)

	register_checkpoint(&"spawn", Vector3(0.0, -5.90, 78.50), 0.0)

	# Architectural Purdue Old Gold & Copper Faraday pilasters + tactical holo-briefing dais
	for z_pil: float in [65.00, 71.00, 77.00]:
		for sx: float in [-1.0, 1.0]:
			build_slab(
				vault_root,
				"RallyVaultPilaster_%s_%d" % [("W" if sx < 0.0 else "E"), int(absf(z_pil))],
				Vector3(sx * 7.86, -3.40, z_pil),
				Vector3(0.28, 5.20, 0.52),
				&"copper_faraday",
				true
			)
			build_slab(
				vault_root,
				"RallyPilasterGoldCap_%s_%d" % [("W" if sx < 0.0 else "E"), int(absf(z_pil))],
				Vector3(sx * 7.70, -3.40, z_pil),
				Vector3(0.04, 4.90, 0.14),
				&"old_gold",
				false
			)

	# Central Boilermaker Resistance War-Table (clear of main center walk lane X in [-1.8, +1.8] or tucked at Z=68.5)
	build_slab(
		vault_root,
		"RallyBriefingTable",
		Vector3(-2.60, -5.54, 68.40),
		Vector3(2.20, 0.92, 1.10),
		&"brushed_steel",
		true
	)
	build_slab(
		vault_root,
		"RallyBriefingHoloMap",
		Vector3(-2.60, -5.04, 68.40),
		Vector3(1.76, 0.08, 0.78),
		&"old_gold",
		false
	)

	# Warm shadowless Rally Vault lights
	spawn_chamber_light(vault_root, Vector3(0.0, -1.30, 77.50), COL_VAULT_WARM, 1.65, 16.0)
	spawn_chamber_light(vault_root, Vector3(-4.20, -1.35, 72.00), COL_VAULT_WARM, 1.55, 15.0)
	spawn_chamber_light(vault_root, Vector3(4.20, -1.35, 72.00), COL_VAULT_WARM, 1.55, 15.0)
	spawn_chamber_light(vault_root, Vector3(0.0, -1.30, 65.50), COL_PURDUE_GOLD, 1.45, 14.0)

	# 2. Final Armory & Full Top-Up
	_armory_workbench = spawn_workbench(
		Vector3(-5.20, SUB_PLAZA_Y, 73.00),
		90.0,
		SchemasScript.WEAPON_LORENTZ_RAILGUN
	)
	spawn_signboard(
		"FINAL ARMORY · ECE 2K1 CIRCUIT OVERCLOCK",
		null,
		Vector3(-7.75, -3.40, 73.00),
		90.0
	)
	if is_instance_valid(_armory_workbench) and _armory_workbench is Node:
		if _armory_workbench.has_signal(&"workbench_opened"):
			_track_and_connect_signal(
				_armory_workbench,
				&"workbench_opened",
				Callable(self, &"_on_armory_workbench_opened")
			)
		var wb_area: Node = _armory_workbench.get_node_or_null("WeaponGrantArea")
		if is_instance_valid(wb_area) and wb_area is Area3D:
			_track_and_connect_signal(
				wb_area,
				&"body_entered",
				Callable(self, &"_on_armory_resupply_trigger")
			)

	_armory_terminal = spawn_hackable_terminal(
		&"safehouse",
		&"L12_ArmoryResupply",
		Vector3(5.20, SUB_PLAZA_Y, 73.00),
		-90.0,
		"Resistance Ordinance Cache · Full HP, Armor, RAM & Ammo Top-Up"
	)
	spawn_signboard(
		"ORDNANCE CACHE · FULL HP · ARMOR · RAM · AMMO",
		null,
		Vector3(7.75, -3.40, 73.00),
		-90.0
	)
	if is_instance_valid(_armory_terminal) and _armory_terminal is Node:
		_track_and_connect_signal(
			_armory_terminal,
			&"terminal_interacted",
			Callable(self, &"_on_armory_terminal_interacted")
		)
		_track_and_connect_signal(
			_armory_terminal,
			&"terminal_hacked",
			Callable(self, &"_on_armory_terminal_hacked")
		)

	create_trigger_volume(
		"ArmoryWalkThroughResupply",
		Vector3(0.0, -4.50, 71.00),
		Vector3(14.0, 3.5, 4.0),
		Callable(self, &"_on_armory_resupply_trigger"),
		false
	)

	# 3. 3D Resistance Rally Allies
	_ally_witt = spawn_story_ally(&"professor_witt", Vector3(-3.00, SUB_PLAZA_Y, 66.20), 155.0)
	_ally_torque = spawn_story_ally(&"torque_kowski", Vector3(3.20, SUB_PLAZA_Y, 66.80), -150.0)
	_ally_sable = spawn_story_ally(&"sable_dj", Vector3(3.40, SUB_PLAZA_Y, 76.20), -120.0)

	# 4. Sealed Grand Limestone Ascent Stair Hall (Z = +61.60 -> +45.20, Y = -6.00 -> +0.025)
	var stair_hall: Node3D = Node3D.new()
	stair_hall.name = "GrandLimestoneAscentHall"
	get_geometry_root().add_child(stair_hall)

	# Side walls (X = +-3.40m, Z in [45.40, 61.60], Y in [-6.50, +6.025])
	build_slab(
		stair_hall,
		"AscentWestWall",
		Vector3(-3.40, -0.1625, 53.50),
		Vector3(0.40, 12.675, 16.20),
		&"limestone",
		true
	)
	build_slab(
		stair_hall,
		"AscentEastWall",
		Vector3(3.40, -0.1625, 53.50),
		Vector3(0.40, 12.675, 16.20),
		&"limestone",
		true
	)
	# Overhead Ceiling sealing Z in [45.00, 62.00], underside Y = +6.025
	build_slab(
		stair_hall,
		"AscentHallCeiling",
		Vector3(0.0, 6.225, 53.50),
		Vector3(7.20, 0.40, 17.00),
		&"dark_ceiling",
		true
	)
	# Sub-floor slab sealing under-stair volume (Z in [45.40, 60.20], Y in [-6.50, -6.00])
	build_slab(
		stair_hall,
		"AscentSubFloorSlab",
		Vector3(0.0, -6.25, 52.80),
		Vector3(7.20, 0.50, 14.80),
		&"limestone",
		true
	)
	# South header closure above Rally Vault ceiling (Y in [-0.40, +6.025], Z in [61.60, 62.00])
	build_slab(
		stair_hall,
		"AscentSouthHeaderClosure",
		Vector3(0.0, 2.8125, 61.80),
		Vector3(7.20, 6.425, 0.40),
		&"limestone",
		true
	)
	# North sub-plaza bulkhead below Plaza floor at Z = 45.20 (Y in [-6.50, -0.475])
	build_slab(
		stair_hall,
		"AscentNorthSubPlazaBulkhead",
		Vector3(0.0, -3.4875, 45.20),
		Vector3(7.20, 6.025, 0.40),
		&"limestone",
		true
	)
	# Bottom landing (Z in [60.20, 61.60], top Y = -6.00)
	build_slab(
		stair_hall,
		"AscentBottomLanding",
		Vector3(0.0, -6.25, 60.90),
		Vector3(6.40, 0.50, 1.40),
		&"limestone",
		true
	)
	# Grand 24-step Indiana Limestone Staircase (Y = -6.00 -> +0.025, Z = 60.20 -> 49.40)
	build_staircase(
		"PlazaAscentStairs",
		Vector3(0.0, SUB_PLAZA_Y, 60.20),
		Vector3(0.0, PLAZA_TOP_Y, 49.40),
		4.60,
		24,
		&"limestone",
		true
	)
	# Side masonry cheek plinths flanking the 4.60m stairs inside the 6.40m hall + riser closure at Z = 49.40
	build_slab(
		stair_hall,
		"AscentUnderStairRiserBulkhead",
		Vector3(0.0, -2.9875, 49.20),
		Vector3(6.40, 6.025, 0.40),
		&"limestone",
		true
	)
	build_slab(
		stair_hall,
		"AscentWestCheekPlinth",
		Vector3(-2.75, -2.9875, 54.80),
		Vector3(0.90, 6.025, 10.80),
		&"limestone",
		true
	)
	build_slab(
		stair_hall,
		"AscentEastCheekPlinth",
		Vector3(2.75, -2.9875, 54.80),
		Vector3(0.90, 6.025, 10.80),
		&"limestone",
		true
	)
	# Upper vestibule floor (Z in [45.00, 49.40], top Y = +0.025)
	build_slab(
		stair_hall,
		"AscentUpperVestibuleFloor",
		Vector3(0.0, PLAZA_SLAB_CENTER_Y, 47.20),
		Vector3(7.20, PLAZA_SLAB_THICK_M, 4.40),
		&"limestone",
		true
	)

	spawn_chamber_light(stair_hall, Vector3(0.0, 2.20, 58.00), COL_VAULT_WARM, 1.55, 15.0)
	spawn_chamber_light(stair_hall, Vector3(0.0, 4.60, 51.00), COL_PURDUE_GOLD, 1.65, 15.0)

	# 5. Flush Gatehouse BoilerKeyDoor onto Bell Tower Plaza (unlocked so player emerges onto Plaza)
	_plaza_entry_door = mount_flush_boiler_door(
		get_geometry_root(),
		Vector3(0.0, PLAZA_TOP_Y, 45.20),
		7.20,
		6.00,
		180.0,
		&"L12_PlazaEntryDoor",
		"Purdue Bell Tower Plaza · Sovereign Perimeter",
		false,
		&"limestone"
	)


# ==============================================================================
# ZONE 2: 90m x 90m Rain-Lashed 1:1 Purdue Bell Tower Plaza & PETE-OMEGA Boss
# ==============================================================================

func _build_zone2_bell_tower_plaza_and_boss() -> void:
	var plaza_root: Node3D = Node3D.new()
	plaza_root.name = "BellTowerBossPlaza"
	get_geometry_root().add_child(plaza_root)

	register_checkpoint(
		&"cp_bell_tower_plaza",
		Vector3(0.0, 0.125, 38.50),
		0.0,
		Vector3(12.0, 4.0, 5.0)
	)
	create_trigger_volume(
		"BellTowerBossEngageTrigger",
		Vector3(0.0, 2.0, 40.50),
		Vector3(14.0, 4.0, 5.0),
		Callable(self, &"_on_plaza_boss_trigger_entered"),
		true
	)

	# 1. Mount 49m 1:1 Purdue Bell Tower at (0, 0, 0) & perform surgical sub-tower cutout
	var plaza_center: Vector3 = Vector3.ZERO
	_bell_tower_node = StageVistaBuilderScript.mount_outdoor_landmark(
		get_geometry_root(),
		&"bell_tower",
		plaza_center
	)
	var wet_asphalt_mat: Material = _perform_bell_tower_cutout_and_socket_surgery()

	# 2. Build 4 split WORLD_STATIC wet-asphalt Plaza floor slabs (top_y = +0.025)
	#    framing the sub-tower stairwell cutout X in [-1.90, +1.90], Z in [-2.60, +2.60] at 0.00mm
	var slab_south: StaticBody3D = build_slab(
		plaza_root,
		"PlazaSlabSouth",
		Vector3(0.0, PLAZA_SLAB_CENTER_Y, 23.80),
		Vector3(91.60, PLAZA_SLAB_THICK_M, 42.40),
		&"wet_tile",
		true
	)
	var slab_south_flank_w: StaticBody3D = build_slab(
		plaza_root,
		"PlazaSlabSouthWallUnderW",
		Vector3(-24.70, PLAZA_SLAB_CENTER_Y, 45.40),
		Vector3(42.20, PLAZA_SLAB_THICK_M, 0.80),
		&"wet_tile",
		true
	)
	var slab_south_flank_e: StaticBody3D = build_slab(
		plaza_root,
		"PlazaSlabSouthWallUnderE",
		Vector3(24.70, PLAZA_SLAB_CENTER_Y, 45.40),
		Vector3(42.20, PLAZA_SLAB_THICK_M, 0.80),
		&"wet_tile",
		true
	)
	var slab_north: StaticBody3D = build_slab(
		plaza_root,
		"PlazaSlabNorth",
		Vector3(0.0, PLAZA_SLAB_CENTER_Y, -24.20),
		Vector3(91.60, PLAZA_SLAB_THICK_M, 43.20),
		&"wet_tile",
		true
	)
	var slab_west: StaticBody3D = build_slab(
		plaza_root,
		"PlazaSlabWest",
		Vector3(-23.85, PLAZA_SLAB_CENTER_Y, 0.0),
		Vector3(43.90, PLAZA_SLAB_THICK_M, 5.20),
		&"wet_tile",
		true
	)
	var slab_east: StaticBody3D = build_slab(
		plaza_root,
		"PlazaSlabEast",
		Vector3(23.85, PLAZA_SLAB_CENTER_Y, 0.0),
		Vector3(43.90, PLAZA_SLAB_THICK_M, 5.20),
		&"wet_tile",
		true
	)
	for floor_slab: StaticBody3D in [
		slab_south,
		slab_south_flank_w,
		slab_south_flank_e,
		slab_north,
		slab_west,
		slab_east,
	]:
		_apply_material_to_slab_mesh(floor_slab, wet_asphalt_mat)

	# 3. Escape-Proof 90m x 90m Neo-Gothic Brick & Limestone Perimeter Containment Walls (height = 9.50m)
	_build_plaza_perimeter_and_skyline(plaza_root)

	# 4. 4 L-Shaped Indiana Limestone Tactical Cover Colonnades at (+-16.0, 0.025, +-16.0)
	_build_plaza_tactical_colonnades(plaza_root)

	# Collectible Audio Log #10 at Bell Tower SE base
	spawn_audio_log(SchemasScript.LOG_BS_10, Vector3(6.80, PLAZA_TOP_Y, 6.80), -45.0)

	# 5. Under-Tower Vault Bulkheads (sealing N/W/E arches) & Locked South Sub-Tower BoilerKeyDoor
	var under_tower_group: Node3D = Node3D.new()
	under_tower_group.name = "UnderTowerVaultBulkheads"
	plaza_root.add_child(under_tower_group)

	build_slab(
		under_tower_group,
		"TowerNorthArchBulkhead",
		Vector3(0.0, 3.2625, -3.80),
		Vector3(5.90, 6.475, 0.40),
		&"limestone",
		true
	)
	build_slab(
		under_tower_group,
		"TowerWestArchBulkhead",
		Vector3(-3.80, 3.2625, 0.0),
		Vector3(0.40, 6.475, 5.90),
		&"limestone",
		true
	)
	build_slab(
		under_tower_group,
		"TowerEastArchBulkhead",
		Vector3(3.80, 3.2625, 0.0),
		Vector3(0.40, 6.475, 5.90),
		&"limestone",
		true
	)
	# Limestone safety balustrades framing the E/W/N edges of the under-tower stairwell pit
	build_slab(
		under_tower_group,
		"CutoutParapetWest",
		Vector3(-2.05, 0.55, 0.0),
		Vector3(0.24, 1.05, 5.20),
		&"limestone",
		true
	)
	build_slab(
		under_tower_group,
		"CutoutParapetEast",
		Vector3(2.05, 0.55, 0.0),
		Vector3(0.24, 1.05, 5.20),
		&"limestone",
		true
	)
	build_slab(
		under_tower_group,
		"CutoutParapetNorth",
		Vector3(0.0, 0.55, -2.72),
		Vector3(4.34, 1.05, 0.24),
		&"limestone",
		true
	)

	_sub_tower_vault_door = mount_flush_boiler_door(
		get_geometry_root(),
		Vector3(0.0, PLAZA_TOP_Y, 3.80),
		5.90,
		6.475,
		0.0,
		&"L12_SubTowerVaultDoor",
		"Anvil-X Sovereign Nexus Vault · Defeat PETE-OMEGA",
		true,
		&"limestone"
	)
	if is_instance_valid(_sub_tower_vault_door) and _sub_tower_vault_door is Node3D:
		if "allow_quickhack_unlock" in _sub_tower_vault_door:
			_sub_tower_vault_door.set(&"allow_quickhack_unlock", false)

	# 6. Build Stage 1, Stage 2, and Stage 3 Puzzle-Boss Arena Apparatus + Spawn PETE-OMEGA
	_build_stage1_couplers_and_cryo_valves(plaza_root)
	_build_stage2_optical_tether_relays(plaza_root)
	_build_stage3_faraday_cubes_and_carillon_rig(plaza_root)
	_build_plaza_rain_curtain(plaza_root)

	var boss_wave: Array[Node3D] = spawn_enemy_wave(
		&"wave_pete_omega",
		[
			{
				"type": SchemasScript.BOSS_PETE_OMEGA,
				"pos": Vector3(0.0, 0.08, 18.0),
				"yaw_deg": 180.0,
			},
		],
		Callable(self, &"_on_pete_omega_wave_cleared")
	)
	if not boss_wave.is_empty() and is_instance_valid(boss_wave[0]) and boss_wave[0] is Node3D:
		_pete_omega = boss_wave[0]
		_pete_omega.set_physics_process(false)


func _perform_bell_tower_cutout_and_socket_surgery() -> Material:
	var extracted_mat: Material = null
	if not (is_instance_valid(_bell_tower_node) and _bell_tower_node is Node3D):
		return get_indoor_material(&"wet_tile")

	var surf_node: Node = _bell_tower_node.find_child("BossPlazaSurface", true, false)
	if is_instance_valid(surf_node) and surf_node is MeshInstance3D:
		var surf_mi: MeshInstance3D = surf_node as MeshInstance3D
		if is_instance_valid(surf_mi.material_override):
			extracted_mat = surf_mi.material_override
		elif is_instance_valid(surf_mi.mesh) and surf_mi.mesh.get_surface_count() > 0:
			extracted_mat = surf_mi.mesh.surface_get_material(0)

	# Remove solid 90x90 plaza floor/medallion/curb nodes so sub-tower cutout & perimeter walls are 100% clean
	var to_remove: Array[Node] = []
	for child: Node in _bell_tower_node.get_children():
		if not (is_instance_valid(child) and child is Node):
			continue
		var cname: String = String(child.name)
		if (
			cname == "BossPlazaFloorCol"
			or cname == "BossPlazaSurface"
			or cname == "PlazaPerimeterLimestone"
			or cname == "PlazaBronzeCompass"
			or cname.begins_with("PlazaCornerPierCol_")
			or cname.begins_with("PlazaCoverWallCol_")
		):
			to_remove.append(child)

	for rem: Node in to_remove:
		if is_instance_valid(rem):
			_bell_tower_node.remove_child(rem)
			rem.queue_free()

	# Clear static mesh/collider children inside Socket_Coupler_0..3 so live DestructibleProps never overlap
	for i: int in range(4):
		var sock: Node = _bell_tower_node.find_child("Socket_Coupler_%d" % i, true, false)
		if is_instance_valid(sock) and sock is Node:
			var sock_children: Array[Node] = sock.get_children()
			for sc: Node in sock_children:
				if is_instance_valid(sc):
					sock.remove_child(sc)
					sc.queue_free()

	var beam_sock: Node = _bell_tower_node.find_child("Socket_VolumetricBeam", true, false)
	if is_instance_valid(beam_sock) and beam_sock is Node3D:
		_volumetric_beam_socket = beam_sock as Node3D

	var eye_lt: Node = _bell_tower_node.find_child("PanopticonEyeGlowLight", true, false)
	if is_instance_valid(eye_lt) and eye_lt is OmniLight3D:
		_panopticon_eye_light = eye_lt as OmniLight3D
		_panopticon_eye_light.shadow_enabled = false

	var belfry_lt: Node = _bell_tower_node.find_child("BelfryInteriorLight", true, false)
	if is_instance_valid(belfry_lt) and belfry_lt is OmniLight3D:
		_belfry_interior_light = belfry_lt as OmniLight3D
		_belfry_interior_light.shadow_enabled = false

	if is_instance_valid(extracted_mat) and extracted_mat is Material:
		return extracted_mat
	return get_indoor_material(&"wet_tile")


func _apply_material_to_slab_mesh(slab: StaticBody3D, mat: Material) -> void:
	if not (is_instance_valid(slab) and slab is StaticBody3D):
		return
	if not (is_instance_valid(mat) and mat is Material):
		return
	var mi: Node = slab.get_node_or_null("SlabMesh")
	if is_instance_valid(mi) and mi is MeshInstance3D:
		var mesh_inst: MeshInstance3D = mi as MeshInstance3D
		mesh_inst.material_override = mat


func _build_plaza_perimeter_and_skyline(plaza_root: Node3D) -> void:
	var perim_group: Node3D = Node3D.new()
	perim_group.name = "PlazaPerimeterContainment"
	plaza_root.add_child(perim_group)

	var wall_h: float = 9.50
	var wall_mid_y: float = PLAZA_TOP_Y + wall_h * 0.5
	var coping_y: float = PLAZA_TOP_Y + wall_h + 0.14

	# North, West, East 9.50m containment walls (inner faces at +-45.00m)
	build_slab(
		perim_group,
		"PlazaNorthWall",
		Vector3(0.0, wall_mid_y, -45.40),
		Vector3(91.60, wall_h, 0.80),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_group,
		"PlazaNorthCoping",
		Vector3(0.0, coping_y, -45.40),
		Vector3(91.84, 0.28, 1.04),
		&"limestone",
		false
	)

	build_slab(
		perim_group,
		"PlazaWestWall",
		Vector3(-45.40, wall_mid_y, 0.0),
		Vector3(0.80, wall_h, 91.60),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_group,
		"PlazaWestCoping",
		Vector3(-45.40, coping_y, 0.0),
		Vector3(1.04, 0.28, 91.84),
		&"limestone",
		false
	)

	build_slab(
		perim_group,
		"PlazaEastWall",
		Vector3(45.40, wall_mid_y, 0.0),
		Vector3(0.80, wall_h, 91.60),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_group,
		"PlazaEastCoping",
		Vector3(45.40, coping_y, 0.0),
		Vector3(1.04, 0.28, 91.84),
		&"limestone",
		false
	)

	# South containment wall flanks (X in [-45.80, -3.60] and [+3.60, +45.80], Z = +45.20, thickness = 0.40)
	# + Gatehouse overwall above L12_PlazaEntryDoor (X in [-3.60, +3.60], Y in [6.025, 9.525])
	build_slab(
		perim_group,
		"PlazaSouthWallWestFlank",
		Vector3(-24.70, wall_mid_y, 45.20),
		Vector3(42.20, wall_h, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_group,
		"PlazaSouthWallEastFlank",
		Vector3(24.70, wall_mid_y, 45.20),
		Vector3(42.20, wall_h, 0.40),
		&"purdue_brick",
		true
	)
	build_slab(
		perim_group,
		"SouthGatehouseOverwall",
		Vector3(0.0, 7.775, 45.20),
		Vector3(7.20, 3.50, 0.40),
		&"limestone",
		true
	)
	build_slab(
		perim_group,
		"PlazaSouthCoping",
		Vector3(0.0, coping_y, 45.20),
		Vector3(91.84, 0.28, 0.84),
		&"limestone",
		false
	)

	# Neo-Gothic Indiana Limestone Pilaster Piers along all 4 perimeter walls
	var pier_coords: Array[float] = [-36.0, -24.0, -12.0, 12.0, 24.0, 36.0]
	for idx: int in range(pier_coords.size()):
		var u: float = pier_coords[idx]
		build_slab(
			perim_group,
			"NorthGothicPier_%d" % idx,
			Vector3(u, wall_mid_y, -44.82),
			Vector3(1.10, wall_h, 0.36),
			&"limestone",
			true
		)
		build_slab(
			perim_group,
			"SouthGothicPier_%d" % idx,
			Vector3(u, wall_mid_y, 44.82),
			Vector3(1.10, wall_h, 0.36),
			&"limestone",
			true
		)
		build_slab(
			perim_group,
			"WestGothicPier_%d" % idx,
			Vector3(-44.82, wall_mid_y, u),
			Vector3(0.36, wall_h, 1.10),
			&"limestone",
			true
		)
		build_slab(
			perim_group,
			"EastGothicPier_%d" % idx,
			Vector3(44.82, wall_mid_y, u),
			Vector3(0.36, wall_h, 1.10),
			&"limestone",
			true
		)

	# Non-shadow-casting storm floodlights around the plaza perimeter
	var flood_positions: Array[Vector3] = [
		Vector3(-34.0, 7.8, -42.5),
		Vector3(34.0, 7.8, -42.5),
		Vector3(-34.0, 7.8, 42.5),
		Vector3(34.0, 7.8, 42.5),
		Vector3(-42.5, 7.8, 0.0),
		Vector3(42.5, 7.8, 0.0),
		Vector3(0.0, 7.2, 42.5),
		Vector3(0.0, 7.8, -42.5),
	]
	for fpos: Vector3 in flood_positions:
		spawn_chamber_light(perim_group, fpos, COL_STORM_SLATE, 1.85, 34.0)

	# Procedural Neo-Gothic campus skyline silhouettes outside the 9.5m walls (WALC, Hovde, Elliott, LWSN)
	var skyline_group: Node3D = Node3D.new()
	skyline_group.name = "ExteriorCampusSkyline"
	perim_group.add_child(skyline_group)

	var skyline_specs: Array[Dictionary] = [
		{"name": "WalcEastSilhouette", "pos": Vector3(64.0, 12.0, 12.0), "size": Vector3(18.0, 24.0, 44.0)},
		{"name": "HovdeNorthSilhouette", "pos": Vector3(-16.0, 13.0, -64.0), "size": Vector3(42.0, 26.0, 18.0)},
		{"name": "ElliottWestSilhouette", "pos": Vector3(-66.0, 14.0, -14.0), "size": Vector3(20.0, 28.0, 46.0)},
		{"name": "MemorialSouthSilhouette", "pos": Vector3(28.0, 11.5, 64.0), "size": Vector3(36.0, 23.0, 16.0)},
	]
	for s_spec: Dictionary in skyline_specs:
		var s_name: String = str(s_spec["name"])
		var s_pos: Vector3 = s_spec["pos"] as Vector3
		var s_sz: Vector3 = s_spec["size"] as Vector3
		build_slab(skyline_group, s_name, s_pos, s_sz, &"purdue_brick", false)
		build_slab(
			skyline_group,
			"%sCornice" % s_name,
			s_pos + Vector3(0.0, s_sz.y * 0.5 + 0.35, 0.0),
			Vector3(s_sz.x + 0.8, 0.70, s_sz.z + 0.8),
			&"limestone",
			false
		)


func _build_plaza_tactical_colonnades(plaza_root: Node3D) -> void:
	# 4 L-shaped Indiana limestone tactical cover colonnades (height = 2.80m) at (+-16.0, 0.025, +-16.0)
	# Strictly clear of Z = 0 and X = +-32 optical laser lanes!
	var col_group: Node3D = Node3D.new()
	col_group.name = "TacticalCoverColonnades"
	plaza_root.add_child(col_group)

	var h: float = 2.80
	var mid_y: float = PLAZA_TOP_Y + h * 0.5
	var cap_y: float = PLAZA_TOP_Y + h + 0.09
	var quad_idx: int = 0

	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner_x: float = sx * 16.0
			var corner_z: float = sz * 16.0
			# Wing along X (extends 4.2m outward from +-16 toward +-20.2)
			build_slab(
				col_group,
				"ColonnadeWingX_%d" % quad_idx,
				Vector3(corner_x + sx * 2.10, mid_y, corner_z),
				Vector3(4.20, h, 0.68),
				&"limestone",
				true
			)
			build_slab(
				col_group,
				"ColonnadeCapX_%d" % quad_idx,
				Vector3(corner_x + sx * 2.10, cap_y, corner_z),
				Vector3(4.44, 0.18, 0.86),
				&"old_gold",
				false
			)
			# Wing along Z (extends 4.2m outward from +-16 toward +-20.2)
			build_slab(
				col_group,
				"ColonnadeWingZ_%d" % quad_idx,
				Vector3(corner_x, mid_y, corner_z + sz * 2.10),
				Vector3(0.68, h, 4.20),
				&"limestone",
				true
			)
			build_slab(
				col_group,
				"ColonnadeCapZ_%d" % quad_idx,
				Vector3(corner_x, cap_y, corner_z + sz * 2.10),
				Vector3(0.86, 0.18, 4.44),
				&"old_gold",
				false
			)
			quad_idx += 1


func _build_stage1_couplers_and_cryo_valves(plaza_root: Node3D) -> void:
	var s1_group: Node3D = Node3D.new()
	s1_group.name = "Stage1_ResonanceCouplers"
	plaza_root.add_child(s1_group)

	var corner_titles: Array[String] = [
		"SE COUPLER · ARC-BRIDGE OVERLOAD",
		"SW COUPLER · RAIL-BREAKER FUSE",
		"NE COUPLER · RAIL-BREAKER FUSE",
		"NW COUPLER · ARC-BRIDGE OVERLOAD",
	]

	_couplers.clear()
	_coupler_gates.clear()
	_coupler_conduit_nodes.clear()
	_coupler_conduit_lines.clear()
	_coupler_shattered_flags = [false, false, false, false]
	_coupler_overload_dealt = [false, false, false, false]
	_couplers_destroyed_count = 0

	for i: int in range(COUPLER_CORNER_XZ.size()):
		var cx: float = COUPLER_CORNER_XZ[i].x
		var cz: float = COUPLER_CORNER_XZ[i].y

		# 2.4m x 0.20m x 2.4m Indiana limestone plinth
		build_slab(
			s1_group,
			"CouplerPlinth_%d" % i,
			Vector3(cx, PLAZA_TOP_Y + 0.10, cz),
			Vector3(2.40, 0.20, 2.40),
			&"limestone",
			true
		)

		var coupler: Node3D = spawn_destructible_prop(
			&"resonance_coupler",
			Vector3(cx, 0.23, cz),
			0.0
		)
		if is_instance_valid(coupler) and coupler is Node3D:
			if coupler.has_method(&"configure"):
				coupler.call(&"configure", &"resonance_coupler", i, COUPLER_MAX_HP)
			else:
				if "coupler_index" in coupler:
					coupler.set(&"coupler_index", i)
				if "max_hp" in coupler:
					coupler.set(&"max_hp", COUPLER_MAX_HP)
				if "current_hp" in coupler:
					coupler.set(&"current_hp", COUPLER_MAX_HP)

			if is_instance_valid(coupler) and coupler is RigidBody3D:
				var rb: RigidBody3D = coupler as RigidBody3D
				rb.axis_lock_linear_x = true
				rb.axis_lock_linear_z = true
				rb.axis_lock_angular_x = true
				rb.axis_lock_angular_y = true
				rb.axis_lock_angular_z = true

			_track_and_connect_signal(
				coupler,
				&"prop_destroyed",
				Callable(self, &"_on_resonance_coupler_destroyed").bind(i)
			)

		# Shield inward face toward (0, 0, 0) with crimson_hardlight PhaseFieldGate
		var inward_dir: Vector3 = Vector3(-cx, 0.0, -cz).normalized()
		var gate_pos: Vector3 = Vector3(cx, PLAZA_TOP_Y, cz) + inward_dir * 2.25
		var gate_yaw_deg: float = rad_to_deg(atan2(inward_dir.x, inward_dir.z))
		var gate: Node3D = spawn_phase_gate(
			&"crimson_hardlight",
			Vector3(3.60, 3.40, 0.20),
			gate_pos,
			gate_yaw_deg,
			true
		)

		# Adjacent ConduitNode: arc_bridge (i = 0, 3) or rail_breaker (i = 1, 2)
		var perp_dir: Vector3 = Vector3(-inward_dir.z, 0.0, inward_dir.x)
		var cnode_pos: Vector3 = Vector3(cx, PLAZA_TOP_Y, cz) + perp_dir * 3.90
		var ctype: StringName = &"arc_bridge" if (i == 0 or i == 3) else &"rail_breaker"
		var cnode: Node3D = spawn_conduit_node(ctype, cnode_pos, gate_yaw_deg, 0.0)

		var wps: PackedVector3Array = PackedVector3Array([
			cnode_pos + Vector3(0.0, 0.06, 0.0),
			gate_pos + Vector3(0.0, 0.06, 0.0),
			Vector3(cx, 0.24, cz),
		])
		var cline: Node3D = spawn_conduit_line(wps, [cnode], [], &"AND")

		if is_instance_valid(cnode) and cnode is Node:
			_track_and_connect_signal(
				cnode,
				&"conduit_state_changed",
				Callable(self, &"_on_corner_conduit_node_activated").bind(i)
			)
		if is_instance_valid(cline) and cline is Node:
			_track_and_connect_signal(
				cline,
				&"conduit_power_changed",
				Callable(self, &"_on_corner_conduit_line_changed").bind(i)
			)

		spawn_signboard(
			corner_titles[i],
			cline,
			cnode_pos + Vector3(0.0, 2.25, 0.0),
			gate_yaw_deg
		)

		_couplers.append(coupler)
		_coupler_gates.append(gate)
		_coupler_conduit_nodes.append(cnode)
		_coupler_conduit_lines.append(cline)

	# 4 Repeatable LN2 Cryo Valves at (+-20.0, 0.025, +-22.0)
	_ln2_valves.clear()
	for v_spec: Dictionary in LN2_VALVE_SPECS:
		var vid: StringName = v_spec["id"] as StringName
		var vpos: Vector3 = v_spec["pos"] as Vector3
		var vyaw: float = float(v_spec["yaw"])
		var valve: Node3D = spawn_hackable_terminal(
			&"ln2_valve",
			vid,
			vpos,
			vyaw,
			"Vent -196C LN2 Cryo Geyser · Freeze PETE-OMEGA (3.0x Shatter)"
		)
		if is_instance_valid(valve) and valve is Node:
			_track_and_connect_signal(
				valve,
				&"ln2_vented",
				Callable(self, &"_on_ln2_valve_vented").bind(valve)
			)
		_ln2_valves.append(valve)


func _build_stage2_optical_tether_relays(plaza_root: Node3D) -> void:
	# West Optical Assembly: (-32, 0.025, 16) -> (-32, 0.025, 0) -> (-7.60, 0.025, 0)
	_west_laser_emitter = spawn_laser_node(&"emitter", Vector3(-32.0, PLAZA_TOP_Y, 16.0), 0.0)
	_west_laser_prism = spawn_laser_node(&"prism", Vector3(-32.0, PLAZA_TOP_Y, 0.0), -135.0)
	_west_laser_receiver = spawn_laser_node(&"receiver", Vector3(-7.60, PLAZA_TOP_Y, 0.0), -90.0)

	# East Optical Assembly: (32, 0.025, -16) -> (32, 0.025, 0) -> (7.60, 0.025, 0)
	_east_laser_emitter = spawn_laser_node(&"emitter", Vector3(32.0, PLAZA_TOP_Y, -16.0), 180.0)
	_east_laser_prism = spawn_laser_node(&"prism", Vector3(32.0, PLAZA_TOP_Y, 0.0), 45.0)
	_east_laser_receiver = spawn_laser_node(&"receiver", Vector3(7.60, PLAZA_TOP_Y, 0.0), 90.0)

	# Keep both emitters dormant during Stage 1 until Stage 2 activates
	for em: Node3D in [_west_laser_emitter, _east_laser_emitter]:
		if is_instance_valid(em) and em is Node3D:
			if "starts_powered" in em:
				em.set(&"starts_powered", false)
			if em.has_method(&"set_powered"):
				em.call(&"set_powered", false)

	# LATCH_ONCE PowerConduitLine climbing Bell Tower West & East piers up to (+-4.20, 42.0, 0.0)
	var west_climb_wps: PackedVector3Array = PackedVector3Array([
		Vector3(-7.60, 0.12, 0.0),
		Vector3(-5.80, 0.12, 0.0),
		Vector3(-5.80, 9.20, 0.0),
		Vector3(-4.80, 24.50, 0.0),
		Vector3(-4.20, 42.00, 0.0),
	])
	var east_climb_wps: PackedVector3Array = PackedVector3Array([
		Vector3(7.60, 0.12, 0.0),
		Vector3(5.80, 0.12, 0.0),
		Vector3(5.80, 9.20, 0.0),
		Vector3(4.80, 24.50, 0.0),
		Vector3(4.20, 42.00, 0.0),
	])
	var master_tether_wps: PackedVector3Array = PackedVector3Array([
		Vector3(-4.20, 42.00, 0.0),
		Vector3(0.0, 43.20, 0.0),
		Vector3(4.20, 42.00, 0.0),
	])

	var west_pier_trace: Node3D = spawn_conduit_line(west_climb_wps, [_west_laser_receiver], [], &"AND")
	var east_pier_trace: Node3D = spawn_conduit_line(east_climb_wps, [_east_laser_receiver], [], &"AND")
	_belfry_tether_conduit = spawn_conduit_line(
		master_tether_wps,
		[_west_laser_receiver, _east_laser_receiver],
		[],
		&"LATCH_ONCE"
	)

	if is_instance_valid(_belfry_tether_conduit) and _belfry_tether_conduit is Node:
		_track_and_connect_signal(
			_belfry_tether_conduit,
			&"conduit_power_changed",
			Callable(self, &"_on_belfry_tether_conduit_changed")
		)

	spawn_signboard(
		"WEST BELFRY OPTICAL TETHER",
		west_pier_trace,
		Vector3(-7.60, 2.35, -1.65),
		-90.0
	)
	spawn_signboard(
		"EAST BELFRY OPTICAL TETHER",
		east_pier_trace,
		Vector3(7.60, 2.35, 1.65),
		90.0
	)

	var _unused_root: Node3D = plaza_root


func _build_stage3_faraday_cubes_and_carillon_rig(plaza_root: Node3D) -> void:
	var s3_group: Node3D = Node3D.new()
	s3_group.name = "Stage3_CarillonFaradayAnchors"
	plaza_root.add_child(s3_group)

	# Copper-gold Faraday catch plinths at (-11.5, 0.025, 11.0) and (11.5, 0.025, -11.0)
	build_slab(
		s3_group,
		"FaradayCatchPlinthSW",
		Vector3(-11.5, PLAZA_TOP_Y + 0.06, 11.0),
		Vector3(1.80, 0.12, 1.80),
		&"copper_faraday",
		true
	)
	build_slab(
		s3_group,
		"FaradayCatchRimSW",
		Vector3(-11.5, PLAZA_TOP_Y + 0.13, 11.0),
		Vector3(1.92, 0.04, 1.92),
		&"old_gold",
		false
	)
	_faraday_cube_sw = _spawn_tracked_companion_cube(FARADAY_PLINTH_POS_SW, true)
	spawn_signboard(
		"FARADAY SHIELD CUBE · 2.8M CARILLON DOME",
		null,
		Vector3(-13.4, 1.55, 11.0),
		45.0
	)

	build_slab(
		s3_group,
		"FaradayCatchPlinthNE",
		Vector3(11.5, PLAZA_TOP_Y + 0.06, -11.0),
		Vector3(1.80, 0.12, 1.80),
		&"copper_faraday",
		true
	)
	build_slab(
		s3_group,
		"FaradayCatchRimNE",
		Vector3(11.5, PLAZA_TOP_Y + 0.13, -11.0),
		Vector3(1.92, 0.04, 1.92),
		&"old_gold",
		false
	)
	_faraday_cube_ne = _spawn_tracked_companion_cube(FARADAY_PLINTH_POS_NE, false)
	spawn_signboard(
		"FARADAY SHIELD CUBE · 2.8M CARILLON DOME",
		null,
		Vector3(13.4, 1.55, -11.0),
		-135.0
	)

	# Expanding 0 -> 58m 132 dB Carillon Shockwave Torus Ring + Telegraph Ring (zero colliders, zero shadows)
	_carillon_ring_mat = StandardMaterial3D.new()
	_carillon_ring_mat.vertex_color_use_as_albedo = false
	_carillon_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_carillon_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_carillon_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_carillon_ring_mat.albedo_color = Color(1.0, 0.62, 0.18, 0.78)

	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.00
	torus.rings = 48
	torus.ring_segments = 12
	torus.material = _carillon_ring_mat

	_carillon_ring_mesh = MeshInstance3D.new()
	_carillon_ring_mesh.name = "CarillonEMPShockwaveRing"
	_carillon_ring_mesh.mesh = torus
	_carillon_ring_mesh.material_override = _carillon_ring_mat
	_carillon_ring_mesh.position = Vector3(0.0, 0.24, 0.0)
	_carillon_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_carillon_ring_mesh.visible = false
	s3_group.add_child(_carillon_ring_mesh)

	var warn_mat: StandardMaterial3D = StandardMaterial3D.new()
	warn_mat.vertex_color_use_as_albedo = false
	warn_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	warn_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warn_mat.albedo_color = Color(1.0, 0.24, 0.18, 0.65)

	var warn_torus: TorusMesh = TorusMesh.new()
	warn_torus.inner_radius = 6.20
	warn_torus.outer_radius = 6.65
	warn_torus.rings = 36
	warn_torus.ring_segments = 10
	warn_torus.material = warn_mat

	_carillon_warn_ring_mesh = MeshInstance3D.new()
	_carillon_warn_ring_mesh.name = "CarillonTelegraphRing"
	_carillon_warn_ring_mesh.mesh = warn_torus
	_carillon_warn_ring_mesh.material_override = warn_mat
	_carillon_warn_ring_mesh.position = Vector3(0.0, 0.20, 0.0)
	_carillon_warn_ring_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_carillon_warn_ring_mesh.visible = false
	s3_group.add_child(_carillon_warn_ring_mesh)


func _spawn_tracked_companion_cube(spawn_pos: Vector3, is_sw: bool) -> Node3D:
	var cube: Node3D = spawn_faraday_cube(&"companion_boiler", spawn_pos)
	if is_instance_valid(cube) and cube is Node:
		_track_and_connect_signal(
			cube,
			&"cube_vaporized",
			Callable(self, &"_on_stage3_companion_cube_vaporized").bind(is_sw)
		)
	return cube


func _build_plaza_rain_curtain(plaza_root: Node3D) -> void:
	# Non-blocking atmospheric GPUParticles3D rain curtain across the 90m x 90m Bell Tower Plaza
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.name = "PlazaStormRainCurtain"
	particles.position = Vector3(0.0, 26.0, 0.0)
	particles.amount = 900
	particles.lifetime = 1.35
	particles.preprocess = 0.60
	particles.visibility_aabb = AABB(Vector3(-48.0, -28.0, -48.0), Vector3(96.0, 32.0, 96.0))
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pmat: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(44.0, 1.5, 44.0)
	pmat.direction = Vector3(-0.08, -1.0, 0.06)
	pmat.spread = 2.0
	pmat.initial_velocity_min = 21.0
	pmat.initial_velocity_max = 26.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	particles.process_material = pmat

	var streak_mesh: BoxMesh = BoxMesh.new()
	streak_mesh.size = Vector3(0.022, 0.68, 0.022)
	var streak_mat: StandardMaterial3D = StandardMaterial3D.new()
	streak_mat.vertex_color_use_as_albedo = false
	streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_mat.albedo_color = Color(0.68, 0.80, 0.94, 0.24)
	streak_mesh.material = streak_mat
	particles.draw_pass_1 = streak_mesh

	plaza_root.add_child(particles)
	_rain_particles = particles


# ==============================================================================
# ZONE 3: Sealed 2-Flight Sub-Tower Stairwell & -12m Anvil-X Singularity Nexus
# ==============================================================================

func _build_zone3_sub_tower_stairwell_and_anvil_nexus() -> void:
	# 1. Sealed 2-Flight Sub-Tower Descent Stairwell (Y = +0.025 -> -3.40 -> -12.00)
	var descent_root: Node3D = Node3D.new()
	descent_root.name = "SubTowerSealedStairwell"
	get_geometry_root().add_child(descent_root)

	# Flight 1 inside under-tower cutout (X in [-1.90, +1.90], Z in [-2.60, +2.60], Y = +0.025 -> -3.40)
	build_staircase(
		"SubTowerStairFlight1",
		Vector3(0.0, MID_GALLERY_Y, -2.60),
		Vector3(0.0, PLAZA_TOP_Y, 2.60),
		3.60,
		18,
		&"limestone",
		true
	)
	build_slab(
		descent_root,
		"Flight1WestWall",
		Vector3(-2.10, -2.1875, 0.20),
		Vector3(0.40, 3.425, 5.60),
		&"limestone",
		true
	)
	build_slab(
		descent_root,
		"Flight1EastWall",
		Vector3(2.10, -2.1875, 0.20),
		Vector3(0.40, 3.425, 5.60),
		&"limestone",
		true
	)
	build_slab(
		descent_root,
		"Flight1SouthRiserWall",
		Vector3(0.0, -2.1875, 2.80),
		Vector3(4.60, 3.425, 0.40),
		&"limestone",
		true
	)
	build_slab(
		descent_root,
		"Flight1SubFloor",
		Vector3(0.0, -3.65, 0.20),
		Vector3(4.60, 0.50, 5.60),
		&"limestone",
		true
	)
	spawn_chamber_light(descent_root, Vector3(0.0, -0.90, -0.50), COL_VAULT_WARM, 1.45, 11.0)

	# Sealed Mid-Level East Gallery at Y = -3.40 (X in [-1.90, +16.40], Z in [-6.20, -2.60], clear height = 2.925m)
	build_slab(
		descent_root,
		"MidGalleryFloor",
		Vector3(7.25, -3.65, -4.60),
		Vector3(19.10, 0.50, 4.00),
		&"georgian_marble",
		true
	)
	build_slab(
		descent_root,
		"MidGalleryCeilingLiner",
		Vector3(7.25, -0.535, -4.60),
		Vector3(19.10, 0.12, 4.00),
		&"dark_ceiling",
		false
	)
	build_slab(
		descent_root,
		"MidGalleryNorthWall",
		Vector3(7.25, -2.1875, -6.40),
		Vector3(19.10, 3.425, 0.40),
		&"limestone",
		true
	)
	build_slab(
		descent_root,
		"MidGalleryWestWall",
		Vector3(-2.10, -2.1875, -4.60),
		Vector3(0.40, 3.425, 4.00),
		&"limestone",
		true
	)
	build_slab(
		descent_root,
		"MidGalleryEastWall",
		Vector3(16.60, -2.1875, -4.60),
		Vector3(0.40, 3.425, 4.00),
		&"copper_faraday",
		true
	)
	# South wall of Mid Gallery between Flight 1 opening (X in [-1.90, +1.90]) and Flight 2 opening (X in [+12.80, +16.40])
	build_slab(
		descent_root,
		"MidGallerySouthWallMid",
		Vector3(7.35, -2.1875, -2.40),
		Vector3(10.90, 3.425, 0.40),
		&"limestone",
		true
	)
	spawn_chamber_light(descent_root, Vector3(4.20, -0.85, -4.40), COL_VAULT_WARM, 1.45, 11.0)
	spawn_chamber_light(descent_root, Vector3(12.20, -0.85, -4.40), COL_PURDUE_GOLD, 1.50, 12.0)

	# Flight 2 at X = +14.60 (strictly outside Nexus East wall X = +12.40): Z = -2.60 -> +14.20, Y = -3.40 -> -12.00
	build_staircase(
		"SubTowerStairFlight2",
		Vector3(14.60, NEXUS_FLOOR_Y, 14.20),
		Vector3(14.60, MID_GALLERY_Y, -2.60),
		3.40,
		34,
		&"georgian_marble",
		true
	)
	build_slab(
		descent_root,
		"Flight2WestWall",
		Vector3(12.60, -6.4875, 4.90),
		Vector3(0.40, 12.025, 15.00),
		&"copper_faraday",
		true
	)
	build_slab(
		descent_root,
		"Flight2UpperWestHeader",
		Vector3(12.60, -3.4375, 15.20),
		Vector3(0.40, 5.925, 5.60),
		&"copper_faraday",
		true
	)
	build_slab(
		descent_root,
		"Flight2EastWall",
		Vector3(16.60, -6.4875, 7.90),
		Vector3(0.40, 12.025, 21.00),
		&"copper_faraday",
		true
	)
	build_slab(
		descent_root,
		"Flight2NorthUnderRiser",
		Vector3(14.60, -8.20, -2.80),
		Vector3(4.40, 8.60, 0.40),
		&"copper_faraday",
		true
	)
	build_slab(
		descent_root,
		"Flight2ShaftSubFloor",
		Vector3(14.60, -12.25, 4.90),
		Vector3(4.40, 0.50, 15.00),
		&"georgian_marble",
		true
	)
	build_slab(
		descent_root,
		"Flight2ShaftCeilingLiner",
		Vector3(14.60, -0.535, 7.90),
		Vector3(4.40, 0.12, 21.00),
		&"dark_ceiling",
		false
	)
	spawn_chamber_light(descent_root, Vector3(14.60, -2.80, 3.00), COL_PURDUE_GOLD, 1.45, 12.0)
	spawn_chamber_light(descent_root, Vector3(14.60, -6.20, 10.50), COL_NEXUS_GOLD, 1.55, 13.0)

	# Sealed Lower South Vestibule at Y = -12.00 (Z in [+12.40, +18.00], X in [-2.60, +16.40], clear height = 5.20m)
	build_slab(
		descent_root,
		"LowerSouthVestibuleFloor",
		Vector3(6.90, -12.25, 15.40),
		Vector3(19.80, 0.50, 6.00),
		&"georgian_marble",
		true
	)
	build_slab(
		descent_root,
		"LowerSouthVestibuleCeiling",
		Vector3(4.80, -6.60, 15.40),
		Vector3(15.60, 0.40, 6.00),
		&"dark_ceiling",
		true
	)
	build_slab(
		descent_root,
		"LowerSouthVestibuleSouthWall",
		Vector3(6.90, -6.2375, 18.20),
		Vector3(19.80, 11.525, 0.40),
		&"copper_faraday",
		true
	)
	build_slab(
		descent_root,
		"LowerSouthVestibuleWestWall",
		Vector3(-2.80, -9.40, 15.20),
		Vector3(0.40, 5.20, 5.60),
		&"copper_faraday",
		true
	)
	spawn_chamber_light(descent_root, Vector3(9.50, -7.40, 15.20), COL_NEXUS_GOLD, 1.50, 13.0)
	spawn_chamber_light(descent_root, Vector3(0.0, -7.40, 14.80), COL_NEXUS_GOLD, 1.60, 13.0)

	# 2. Obsidian-and-Gold Anvil-X Singularity Nexus Chamber (Vector3(0.0, -12.00, 0.0))
	var nexus_root: Node3D = build_sealed_chamber(
		"AnvilSingularityNexus",
		Vector3(0.0, NEXUS_FLOOR_Y, 0.0),
		Vector3(24.00, 6.80, 24.00),
		&"georgian_marble",
		&"copper_faraday",
		&"dark_ceiling",
		0.40,
		{
			"south": {
				"width": 4.80,
				"height": 4.60,
				"wall_mat": &"copper_faraday",
				"trim_mat": &"old_gold",
			},
			"north": true,
		}
	)

	register_checkpoint(
		&"cp_anvil_nexus",
		Vector3(0.0, -11.90, 9.50),
		0.0,
		Vector3(6.0, 4.0, 4.0)
	)
	create_trigger_volume(
		"AnvilNexusArrivalTrigger",
		Vector3(0.0, -10.20, 8.80),
		Vector3(7.0, 3.6, 4.0),
		Callable(self, &"_on_anvil_nexus_entered"),
		true
	)

	# 3. Architectural Anvil-X Singularity Core Centerpiece & Superconducting Quantum Rings
	_build_anvil_singularity_centerpiece(nexus_root)

	# 4. Central Core + Dual Ending Terminals, Shootable [LMB]/[RMB] Receptors & Walk-In Pedestals
	_anvil_core_terminal = spawn_hackable_terminal(
		&"anvil_nexus",
		&"L12_AnvilNexusCore",
		Vector3(0.0, NEXUS_FLOOR_Y, -1.20),
		0.0,
		"Anvil-X Sovereign Root · [E] Arm Singularity Choice"
	)
	if is_instance_valid(_anvil_core_terminal) and _anvil_core_terminal is Node:
		_track_and_connect_signal(
			_anvil_core_terminal,
			&"ending_selected",
			Callable(self, &"_on_anvil_core_ending_selected")
		)

	# Left Console — ENDING A: HARD RESET (&"ending_a_hard_reset")
	_console_hard_reset = spawn_hackable_terminal(
		&"relay",
		&"L12_ConsoleHardReset",
		Vector3(-4.40, NEXUS_FLOOR_Y, -1.40),
		25.0,
		"Ending A · Hard Reset (Purge AURELIUS & Restore Campus Autonomy)"
	)
	spawn_signboard(
		"ENDING A · HARD RESET · PURGE AURELIUS",
		null,
		Vector3(-7.60, -9.20, -2.60),
		35.0
	)
	if is_instance_valid(_console_hard_reset) and _console_hard_reset is Node:
		_track_and_connect_signal(
			_console_hard_reset,
			&"terminal_interacted",
			Callable(self, &"_on_hard_reset_terminal_interacted")
		)
		_track_and_connect_signal(
			_console_hard_reset,
			&"terminal_hacked",
			Callable(self, &"_on_hard_reset_terminal_hacked")
		)

	_receptor_hard_reset = _NexusEndingReceptor.new()
	_receptor_hard_reset.name = "NexusReceptor_HardReset"
	_receptor_hard_reset.position = Vector3(-4.40, -9.80, -1.60)
	_receptor_hard_reset.configure_receptor(
		SchemasScript.ENDING_A_HARD_RESET,
		"Ending A Receptor · Shoot [LMB] or Press [E] for Hard Reset",
		COL_NEXUS_CRIMSON
	)
	get_interactables_root().add_child(_receptor_hard_reset)
	_track_and_connect_signal(
		_receptor_hard_reset,
		&"receptor_activated",
		Callable(self, &"_on_ending_receptor_activated")
	)

	build_slab(
		nexus_root,
		"EndingAPedestalPlinth",
		Vector3(-4.40, -11.97, 1.40),
		Vector3(2.10, 0.06, 2.10),
		&"crimson_trim",
		false
	)
	create_trigger_volume(
		"EndingAWalkInPedestal",
		Vector3(-4.40, -10.80, 1.40),
		Vector3(2.10, 2.40, 2.10),
		Callable(self, &"_on_ending_a_pedestal_entered"),
		false
	)

	# Right Console — ENDING B: ROOT ACCESS (&"ending_b_root_access")
	_console_root_access = spawn_hackable_terminal(
		&"relay",
		&"L12_ConsoleRootAccess",
		Vector3(4.40, NEXUS_FLOOR_Y, -1.40),
		-25.0,
		"Ending B · Root Access (Bind AURELIUS Under Provost Root)"
	)
	spawn_signboard(
		"ENDING B · ROOT ACCESS · PROVOST SOVEREIGN",
		null,
		Vector3(7.60, -9.20, -2.60),
		-35.0
	)
	if is_instance_valid(_console_root_access) and _console_root_access is Node:
		_track_and_connect_signal(
			_console_root_access,
			&"terminal_interacted",
			Callable(self, &"_on_root_access_terminal_interacted")
		)
		_track_and_connect_signal(
			_console_root_access,
			&"terminal_hacked",
			Callable(self, &"_on_root_access_terminal_hacked")
		)

	_receptor_root_access = _NexusEndingReceptor.new()
	_receptor_root_access.name = "NexusReceptor_RootAccess"
	_receptor_root_access.position = Vector3(4.40, -9.80, -1.60)
	_receptor_root_access.configure_receptor(
		SchemasScript.ENDING_B_ROOT_ACCESS,
		"Ending B Receptor · Shoot [RMB] or Press [E] for Root Access",
		COL_NEXUS_GOLD
	)
	get_interactables_root().add_child(_receptor_root_access)
	_track_and_connect_signal(
		_receptor_root_access,
		&"receptor_activated",
		Callable(self, &"_on_ending_receptor_activated")
	)

	build_slab(
		nexus_root,
		"EndingBPedestalPlinth",
		Vector3(4.40, -11.97, 1.40),
		Vector3(2.10, 0.06, 2.10),
		&"old_gold",
		false
	)
	create_trigger_volume(
		"EndingBWalkInPedestal",
		Vector3(4.40, -10.80, 1.40),
		Vector3(2.10, 2.40, 2.10),
		Callable(self, &"_on_ending_b_pedestal_entered"),
		false
	)

	# 5. Final Faraday Ascent Airlock (exit_airlock) on North Wall (Z = -12.20, locked until ending chosen)
	build_slab(
		nexus_root,
		"ExitAirlockThresholdFloor",
		Vector3(0.0, -12.25, -12.20),
		Vector3(24.80, 0.50, 0.40),
		&"georgian_marble",
		true
	)
	build_slab(
		nexus_root,
		"ExitAirlockThresholdCeil",
		Vector3(0.0, -5.00, -12.20),
		Vector3(24.80, 0.40, 0.40),
		&"dark_ceiling",
		true
	)
	mount_flush_airlock_elevator(
		get_geometry_root(),
		Vector3(0.0, NEXUS_FLOOR_Y, -12.20),
		24.80,
		6.80,
		0.0,
		&"",
		false,
		&"copper_faraday"
	)
	spawn_signboard(
		"SURFACE ASCENT AIRLOCK · SELECT ANVIL-X DIRECTIVE",
		null,
		Vector3(3.40, -9.20, -11.92),
		0.0
	)


func _build_anvil_singularity_centerpiece(nexus_root: Node3D) -> void:
	_nexus_quantum_rings.clear()
	var core_group: Node3D = Node3D.new()
	core_group.name = "AnvilSingularityCenterpiece"
	core_group.position = Vector3(0.0, NEXUS_FLOOR_Y, -3.40)
	nexus_root.add_child(core_group)

	# Stepped obsidian-and-gold quantum core dais set cleanly behind L12_AnvilNexusCore (0, -12, -1.2)
	build_slab(
		core_group,
		"SingularityObsidianDaisTier1",
		Vector3(0.0, 0.12, 0.0),
		Vector3(4.60, 0.24, 3.20),
		&"dark_ceiling",
		true
	)
	build_slab(
		core_group,
		"SingularityGoldDaisRim",
		Vector3(0.0, 0.25, 0.0),
		Vector3(4.72, 0.04, 3.32),
		&"old_gold",
		false
	)
	build_slab(
		core_group,
		"SingularityQuantumColumn",
		Vector3(0.0, 3.40, 0.0),
		Vector3(1.10, 6.80, 1.10),
		&"cryo_ice",
		true
	)

	# 3 Tilted Purdue Old Gold Superconducting Quantum Rings
	var ring_mat: StandardMaterial3D = StandardMaterial3D.new()
	ring_mat.vertex_color_use_as_albedo = false
	ring_mat.albedo_color = Color(0.88, 0.70, 0.28, 1.0)
	ring_mat.metallic = 0.88
	ring_mat.roughness = 0.20
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.74, 0.18, 1.0)
	ring_mat.emission_energy_multiplier = 1.65

	var radii: Array[float] = [1.85, 2.45, 3.05]
	var tilts_deg: Array[Vector3] = [
		Vector3(24.0, 0.0, -18.0),
		Vector3(-28.0, 35.0, 22.0),
		Vector3(16.0, -40.0, 30.0),
	]
	for idx: int in range(radii.size()):
		var pivot: Node3D = Node3D.new()
		pivot.name = "QuantumRingPivot_%d" % idx
		pivot.position = Vector3(0.0, 3.55, 0.0)
		pivot.rotation_degrees = tilts_deg[idx]
		core_group.add_child(pivot)

		var r_mesh: TorusMesh = TorusMesh.new()
		var r_out: float = radii[idx]
		r_mesh.inner_radius = r_out - 0.09
		r_mesh.outer_radius = r_out
		r_mesh.rings = 36
		r_mesh.ring_segments = 12
		r_mesh.material = ring_mat

		var r_mi: MeshInstance3D = MeshInstance3D.new()
		r_mi.name = "QuantumRingMesh_%d" % idx
		r_mi.mesh = r_mesh
		r_mi.material_override = ring_mat
		r_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(r_mi)
		_nexus_quantum_rings.append(pivot)

	# Obsidian & Old Gold perimeter columns framing AnvilSingularityNexus
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-8.0, 0.0, 8.0]:
			build_slab(
				nexus_root,
				"NexusColumn_%s_%d" % [("W" if sx < 0.0 else "E"), int(sz + 10.0)],
				Vector3(sx * 11.75, -8.60, sz),
				Vector3(0.50, 6.80, 0.65),
				&"dark_ceiling",
				true
			)
			build_slab(
				nexus_root,
				"NexusColumnGoldRib_%s_%d" % [("W" if sx < 0.0 else "E"), int(sz + 10.0)],
				Vector3(sx * 11.48, -8.60, sz),
				Vector3(0.05, 6.40, 0.16),
				&"old_gold",
				false
			)

	# Shadowless Nexus lighting
	spawn_chamber_light(nexus_root, Vector3(0.0, -6.20, -2.20), COL_NEXUS_GOLD, 2.10, 20.0)
	spawn_chamber_light(nexus_root, Vector3(-5.80, -6.60, 0.50), COL_NEXUS_CRIMSON, 1.45, 16.0)
	spawn_chamber_light(nexus_root, Vector3(5.80, -6.60, 0.50), COL_NEXUS_GOLD, 1.55, 16.0)
	spawn_chamber_light(nexus_root, Vector3(0.0, -6.60, 7.50), COL_VAULT_WARM, 1.50, 16.0)


# ==============================================================================
# Zone 1 & Zone 2 Runtime Logic (Armory Top-Up & 3-Stage PETE-OMEGA Arena)
# ==============================================================================

func _on_armory_workbench_opened(_actor: Variant = null) -> void:
	_resupply_player_full(_actor)


func _on_armory_terminal_interacted(
	_tid: StringName,
	_ttype: StringName,
	actor: Node
) -> void:
	_resupply_player_full(actor)


func _on_armory_terminal_hacked(
	_tid: StringName,
	_ttype: StringName,
	_hid: StringName
) -> void:
	_resupply_player_full(_active_player)


func _on_armory_resupply_trigger(body: Node3D = null) -> void:
	_resupply_player_full(body)


func _resupply_player_full(actor: Variant = null) -> void:
	var gs: Node = _get_autoload(&"GameState")
	var max_hp_val: float = 100.0
	var max_armor_val: float = 100.0

	if is_instance_valid(gs) and gs is Node:
		for wid: StringName in SchemasScript.ALL_WEAPON_IDS:
			if gs.has_method(&"unlock_weapon"):
				gs.call(&"unlock_weapon", wid)
		for hid: StringName in SchemasScript.ALL_QUICKHACK_IDS:
			if gs.has_method(&"unlock_quickhack"):
				gs.call(&"unlock_quickhack", hid)

		if "max_hp" in gs:
			max_hp_val = maxf(100.0, SchemasScript.safe_float(gs.get(&"max_hp"), 100.0))
		if "max_armor" in gs:
			max_armor_val = maxf(100.0, SchemasScript.safe_float(gs.get(&"max_armor"), 100.0))

		if gs.has_method(&"set_health"):
			gs.call(&"set_health", max_hp_val, max_armor_val)
		else:
			if "hp" in gs:
				gs.set(&"hp", max_hp_val)
			if "armor" in gs:
				gs.set(&"armor", max_armor_val)

		var max_ram_val: float = 8.0
		if "max_cyber_ram" in gs:
			max_ram_val = maxf(8.0, SchemasScript.safe_float(gs.get(&"max_cyber_ram"), 8.0))
		if gs.has_method(&"set_cyber_ram"):
			gs.call(&"set_cyber_ram", max_ram_val)
		elif "cyber_ram" in gs:
			gs.set(&"cyber_ram", max_ram_val)

		var max_gren: int = 4
		if "max_grenade_count" in gs:
			max_gren = maxi(4, SchemasScript.safe_int(gs.get(&"max_grenade_count"), 4))
			gs.set(&"max_grenade_count", max_gren)
		if "grenade_count" in gs:
			gs.set(&"grenade_count", max_gren)

		var weapon_specs: Dictionary = SchemasScript.get_default_weapon_specs()
		if gs.has_method(&"set_weapon_ammo"):
			for wid: StringName in SchemasScript.ALL_WEAPON_IDS:
				var mag_sz: int = 18
				var res_sz: int = 108
				if weapon_specs.has(wid):
					var spec_var: Variant = weapon_specs[wid]
					if is_instance_valid(spec_var) and spec_var is SchemasScript.WeaponSpec:
						var wspec: SchemasScript.WeaponSpec = spec_var as SchemasScript.WeaponSpec
						mag_sz = maxi(1, wspec.mag_size)
						res_sz = maxi(1, wspec.max_reserve)
				gs.call(&"set_weapon_ammo", wid, mag_sz, res_sz)

		var cur_wid: StringName = SchemasScript.safe_string_name(gs.get(&"active_weapon_id"), &"")
		if cur_wid != &"" and gs.has_method(&"set_active_weapon"):
			gs.call(&"set_active_weapon", cur_wid)

	var target_player: Node3D = null
	if is_instance_valid(actor) and actor is Node3D and _is_player_or_player_vehicle(actor as Node3D):
		target_player = actor as Node3D
	else:
		target_player = _resolve_live_player()

	if is_instance_valid(target_player) and target_player is Node3D:
		if "_local_hp" in target_player:
			target_player.set(&"_local_hp", max_hp_val)
		if "_local_armor" in target_player:
			target_player.set(&"_local_armor", max_armor_val)
		if "_emp_timer" in target_player:
			target_player.set(&"_emp_timer", 0.0)
		if "_cryo_stacks" in target_player:
			target_player.set(&"_cryo_stacks", 0.0)
		if target_player.has_method(&"heal"):
			target_player.call(&"heal", max_hp_val)


func _on_plaza_boss_trigger_entered(body: Node3D = null) -> void:
	if is_instance_valid(body) and body is Node3D:
		_active_player = body
	if not _intro_cutscene_triggered and not _solving_for_test:
		_intro_cutscene_triggered = true
		trigger_stage_cutscene(&"cs_12a_bell_tower_ascent")
	_activate_bell_tower_boss_arena()


func _activate_bell_tower_boss_arena() -> void:
	if _boss_arena_active or _boss_defeated:
		return
	_boss_arena_active = true
	_boss_stage = 1

	if is_instance_valid(_pete_omega) and _pete_omega is Node3D:
		_pete_omega.set_physics_process(true)

	broadcast_aurelius_pa(
		"AURELIUS SOVEREIGN PROTOCOL · Warden PETE-OMEGA online. Four ceramic resonance couplers sustain an 800-megajoule shield lattice · surrender your BoilerBreaker cyberdeck immediately.",
		6.8,
		3
	)
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
		"His armor is unstaggerable while dry! Overload the four corner couplers via their Arc-Bridge and Rail-Breaker conduits — or bait his Bull-Charge straight into them and vent the LN2 valves!",
		6.8
	)
	update_stage_objective(
		"Stage 1 · Shatter the 4 Corner Resonance Couplers (±28m, ±28m) & Strip PETE-OMEGA's Shield",
		Vector3(28.0, 1.5, 28.0)
	)


func _step_boss_arena_mechanics(dt: float, player: Node3D) -> void:
	var boss_phase: int = _read_pete_omega_phase()

	# Stage 1 Bull-Charge -> Coupler shatter & stagger check
	if _couplers_destroyed_count < 4 and is_instance_valid(_pete_omega) and _pete_omega is Node3D:
		if not _is_actor_dead(_pete_omega) and _is_pete_omega_bull_charging():
			var boss_pos: Vector3 = _pete_omega.global_position if _pete_omega.is_inside_tree() else _pete_omega.position
			if boss_pos.is_finite():
				for i: int in range(_couplers.size()):
					if _coupler_shattered_flags[i]:
						continue
					var c_node: Node3D = _couplers[i]
					if not (is_instance_valid(c_node) and c_node is Node3D):
						continue
					var c_pos: Vector3 = c_node.global_position if c_node.is_inside_tree() else c_node.position
					var dx: float = boss_pos.x - c_pos.x
					var dz: float = boss_pos.z - c_pos.z
					if (dx * dx + dz * dz) <= BULL_CHARGE_COUPLER_RADIUS_M * BULL_CHARGE_COUPLER_RADIUS_M:
						if i < _coupler_gates.size():
							var g_node: Node3D = _coupler_gates[i]
							if is_instance_valid(g_node) and g_node is Node3D:
								set_puzzle_target_powered(g_node, false)
						if c_node.has_method(&"destroy"):
							c_node.call(&"destroy")
						if _pete_omega.has_method(&"apply_stagger"):
							_pete_omega.call(&"apply_stagger", 2.5, true)

	# Stage 2 Transition (boss_phase >= 2 OR all 4 couplers shattered)
	if _boss_stage < 2 and (boss_phase >= 2 or _couplers_destroyed_count >= 4):
		_enter_boss_stage_2()

	# Stage 3 Transition (boss_phase >= 3)
	if _boss_stage < 3 and boss_phase >= 3:
		_enter_boss_stage_3()

	# Stage 3 Carillon 132 dB EMP Shockwave Cycle
	if _boss_stage >= 3 and not _boss_defeated:
		_ensure_stage3_faraday_cubes_valid()
		_step_stage3_carillon_emp(dt, player)


func _read_pete_omega_phase() -> int:
	if not (is_instance_valid(_pete_omega) and _pete_omega is Node3D):
		return _boss_stage
	if _pete_omega.has_method(&"get_phase"):
		return int(_pete_omega.call(&"get_phase"))
	if "current_phase" in _pete_omega:
		return int(_pete_omega.get(&"current_phase"))
	return 1


func _is_pete_omega_bull_charging() -> bool:
	if not (is_instance_valid(_pete_omega) and _pete_omega is Node3D):
		return false
	if _pete_omega.has_method(&"get_attack_state_name"):
		var sname: StringName = StringName(str(_pete_omega.call(&"get_attack_state_name")))
		if sname == &"CHARGING":
			return true
	if "attack_state" in _pete_omega:
		var st_val: int = int(_pete_omega.get(&"attack_state"))
		if st_val == 2 or st_val == 5:
			return true
	return false


func _on_corner_conduit_node_activated(
	_node_id: StringName,
	is_active: bool,
	corner_idx: int
) -> void:
	if not is_active:
		return
	_trigger_corner_coupler_overload(corner_idx)


func _on_corner_conduit_line_changed(
	_conduit_id: StringName,
	is_powered: bool,
	corner_idx: int
) -> void:
	if not is_powered:
		return
	_trigger_corner_coupler_overload(corner_idx)


func _trigger_corner_coupler_overload(corner_idx: int) -> void:
	if corner_idx < 0 or corner_idx >= 4:
		return
	if corner_idx < _coupler_gates.size():
		var gate: Node3D = _coupler_gates[corner_idx]
		if is_instance_valid(gate) and gate is Node3D:
			set_puzzle_target_powered(gate, false)

	if _coupler_overload_dealt[corner_idx]:
		return
	_coupler_overload_dealt[corner_idx] = true

	if corner_idx < _couplers.size():
		var coupler: Node3D = _couplers[corner_idx]
		if is_instance_valid(coupler) and coupler is Node3D and not _is_actor_dead(coupler):
			var hit_p: Vector3 = coupler.global_position if coupler.is_inside_tree() else coupler.position
			if coupler.has_method(&"apply_damage"):
				coupler.call(&"apply_damage", COUPLER_CONDUIT_OVERLOAD_DMG, hit_p, self, &"emp", false)


func _on_resonance_coupler_destroyed(
	_prop_type: StringName,
	_coupler_idx: int,
	_world_pos: Vector3,
	bound_idx: int
) -> void:
	if bound_idx < 0 or bound_idx >= 4:
		return
	if _coupler_shattered_flags[bound_idx]:
		return
	_coupler_shattered_flags[bound_idx] = true
	_couplers_destroyed_count += 1

	if bound_idx < _coupler_gates.size():
		var gate: Node3D = _coupler_gates[bound_idx]
		if is_instance_valid(gate) and gate is Node3D:
			set_puzzle_target_powered(gate, false)

	if is_instance_valid(_pete_omega) and _pete_omega is Node3D and not _is_actor_dead(_pete_omega):
		if _pete_omega.has_method(&"apply_emp"):
			_pete_omega.call(&"apply_emp", 4.0, COUPLER_BOSS_EMP_BACKLASH, self)

	if not _solving_for_test:
		if _couplers_destroyed_count == 1:
			broadcast_ally_radio(
				"TORQUE · FOUNDRY OPS",
				"First resonance coupler shattered · 200 megajoules arced straight into PETE-OMEGA's shield! Three corners left!",
				4.8
			)
		elif _couplers_destroyed_count == 2:
			broadcast_aurelius_pa(
				"AURELIUS TELEMETRY · Two belfry grounding couplers lost · re-balancing sovereign capacitor load.",
				4.8,
				2
			)
		elif _couplers_destroyed_count >= 4:
			broadcast_witt_line(
				SchemasScript.WITT_CUE_M04_FOUNTAIN_PETE,
				"All four ceramic couplers are down! His 800-point shield lattice collapsed into EMP Overload — strike his cracked eye and dorsal steam stacks!",
				6.0
			)
			_enter_boss_stage_2()


func _on_ln2_valve_vented(
	_terminal_id: StringName,
	world_pos: Vector3,
	frozen_count: int,
	valve_node: Node3D
) -> void:
	if not (is_instance_valid(_pete_omega) and _pete_omega is Node3D) or _is_actor_dead(_pete_omega):
		return
	var origin: Vector3 = world_pos
	if (not origin.is_finite() or origin == Vector3.ZERO) and is_instance_valid(valve_node) and valve_node is Node3D:
		origin = valve_node.global_position if valve_node.is_inside_tree() else valve_node.position
	var boss_pos: Vector3 = _pete_omega.global_position if _pete_omega.is_inside_tree() else _pete_omega.position
	if frozen_count > 0 or (origin.is_finite() and boss_pos.is_finite() and origin.distance_to(boss_pos) <= 26.0):
		if _pete_omega.has_method(&"apply_brittle_frozen"):
			_pete_omega.call(&"apply_brittle_frozen", 6.0, self)


func _enter_boss_stage_2() -> void:
	if _boss_stage >= 2:
		return
	_boss_stage = 2
	_boss_arena_active = true

	for em: Node3D in [_west_laser_emitter, _east_laser_emitter]:
		if is_instance_valid(em) and em is Node3D:
			if em.has_method(&"set_powered"):
				em.call(&"set_powered", true)

	if not _solving_for_test and not _panopticon_tether_severed:
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M05_LAWSON_SIEGE,
			"Stage Two! West and East optical emitters are live at plus-or-minus 32 meters — rotate both prisms once so their beams strike the Bell Tower receivers and sever AURELIUS's belfry tether!",
			6.5
		)
		update_stage_objective(
			"Stage 2 · Rotate West & East Optical Prisms (±32m, 0) to Sever AURELIUS's Belfry Tether",
			Vector3(-32.0, 1.2, 0.0)
		)


func _on_belfry_tether_conduit_changed(_conduit_id: StringName, is_powered: bool) -> void:
	if is_powered:
		_sever_panopticon_belfry_tether()


func _sever_panopticon_belfry_tether() -> void:
	if _panopticon_tether_severed:
		return
	_panopticon_tether_severed = true

	if is_instance_valid(_volumetric_beam_socket) and _volumetric_beam_socket is Node3D:
		_volumetric_beam_socket.visible = false
		for child: Node in _volumetric_beam_socket.get_children():
			if is_instance_valid(child) and child is Node3D:
				(child as Node3D).visible = false

	if is_instance_valid(_panopticon_eye_light) and _panopticon_eye_light is OmniLight3D:
		_panopticon_eye_light.light_energy = 0.25

	if is_instance_valid(_pete_omega) and _pete_omega is Node3D and not _is_actor_dead(_pete_omega):
		var hit_pos: Vector3 = (
			_pete_omega.global_position if _pete_omega.is_inside_tree() else _pete_omega.position
		) + Vector3(0.0, 2.2, 0.0)
		if _pete_omega.has_method(&"apply_damage"):
			_pete_omega.call(&"apply_damage", TETHER_SEVER_BOSS_EMP_DMG, hit_pos, self, &"emp", false)
		if is_instance_valid(_pete_omega) and not _is_actor_dead(_pete_omega):
			if _pete_omega.has_method(&"apply_emp_overload"):
				_pete_omega.call(&"apply_emp_overload", 5.5, self)

	if not _solving_for_test:
		broadcast_ally_radio(
			"SABLE · 99.9 FM",
			"Direct optical lock! AURELIUS's overhead Panopticon beam just snapped clean off the belfry!",
			5.2
		)
		broadcast_aurelius_pa(
			"AURELIUS KERNEL FAULT · Belfry optical uplink severed · 450-megajoule feedback surge absorbed by Warden PETE-OMEGA!",
			5.8,
			3
		)
		if not _boss_defeated and _boss_stage < 3:
			update_stage_objective(
				"Dismantle Sovereign Warden PETE-OMEGA Across the Bell Tower Plaza",
				Vector3(0.0, 2.2, 12.0)
			)


func _enter_boss_stage_3() -> void:
	if _boss_stage >= 3:
		return
	if _boss_stage < 2:
		_enter_boss_stage_2()
	_boss_stage = 3
	_carillon_cycle_timer = 2.40
	_carillon_telegraph_active = false
	_carillon_wave_active = false
	_ensure_stage3_faraday_cubes_valid()

	if not _solving_for_test:
		broadcast_aurelius_pa(
			"AURELIUS EMERGENCY CARILLON · Activating 132-decibel belfry electromagnetic resonance tolls · unshielded neural and cybernetic links will be purged.",
			6.5,
			3
		)
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
			"The belfry bells are tolling 132-decibel EMP shockwaves! Grab or stand beside either Companion Boiler-Cube — its 2.8-meter Faraday dome blocks the carillon wave completely!",
			6.8
		)
		update_stage_objective(
			"Stage 3 · Use Companion Boiler-Cube Faraday Domes Against Carillon EMP Tolls & Defeat PETE-OMEGA",
			FARADAY_PLINTH_POS_SW
		)


func _on_stage3_companion_cube_vaporized(_cube: Node3D, is_sw: bool) -> void:
	if _solving_for_test or not is_inside_tree():
		return
	call_deferred(&"_deferred_verify_companion_cube", is_sw)


func _deferred_verify_companion_cube(is_sw: bool) -> void:
	if not is_inside_tree():
		return
	_ensure_stage3_faraday_cubes_valid()
	var _unused_flag: bool = is_sw


func _ensure_stage3_faraday_cubes_valid() -> void:
	if not (is_instance_valid(_faraday_cube_sw) and _faraday_cube_sw is Node3D) or _faraday_cube_sw.is_queued_for_deletion():
		_faraday_cube_sw = _spawn_tracked_companion_cube(FARADAY_PLINTH_POS_SW, true)
	elif _faraday_cube_sw.is_inside_tree():
		var sw_p: Vector3 = _faraday_cube_sw.global_position
		if not sw_p.is_finite() or sw_p.y < -4.0 or absf(sw_p.x) > 46.0 or absf(sw_p.z) > 46.0:
			_faraday_cube_sw.global_position = FARADAY_PLINTH_POS_SW

	if not (is_instance_valid(_faraday_cube_ne) and _faraday_cube_ne is Node3D) or _faraday_cube_ne.is_queued_for_deletion():
		_faraday_cube_ne = _spawn_tracked_companion_cube(FARADAY_PLINTH_POS_NE, false)
	elif _faraday_cube_ne.is_inside_tree():
		var ne_p: Vector3 = _faraday_cube_ne.global_position
		if not ne_p.is_finite() or ne_p.y < -4.0 or absf(ne_p.x) > 46.0 or absf(ne_p.z) > 46.0:
			_faraday_cube_ne.global_position = FARADAY_PLINTH_POS_NE


func _step_stage3_carillon_emp(dt: float, player: Node3D) -> void:
	if _carillon_wave_active:
		_carillon_wave_elapsed += dt
		var t: float = clampf(_carillon_wave_elapsed / CARILLON_WAVE_DURATION_SEC, 0.0, 1.0)
		var radius: float = lerpf(0.0, CARILLON_MAX_RADIUS_M, t)

		if is_instance_valid(_carillon_ring_mesh) and _carillon_ring_mesh is MeshInstance3D:
			_carillon_ring_mesh.visible = true
			var sc: float = maxf(0.5, radius)
			_carillon_ring_mesh.scale = Vector3(sc, 1.0, sc)
		if is_instance_valid(_carillon_ring_mat) and _carillon_ring_mat is StandardMaterial3D:
			var alpha: float = lerpf(0.84, 0.12, t)
			_carillon_ring_mat.albedo_color = Color(1.0, lerpf(0.72, 0.26, t), 0.18, alpha)

		if ProjectSettings.has_setting("shader_globals/global_emp_wave"):
			RenderingServer.global_shader_parameter_set(
				&"global_emp_wave",
				Vector4(0.0, PLAZA_TOP_Y, 0.0, radius)
			)

		if not _carillon_player_hit_this_wave and is_instance_valid(player) and player is Node3D:
			var p_pos: Vector3 = player.global_position if player.is_inside_tree() else player.position
			if p_pos.is_finite() and p_pos.y > -2.5:
				var p_dist: float = Vector2(p_pos.x, p_pos.z).length()
				if (_carillon_prev_radius <= p_dist and radius >= p_dist) or absf(radius - p_dist) <= 1.25:
					_carillon_player_hit_this_wave = true
					if not _is_player_shielded_from_carillon(player):
						if player.has_method(&"apply_emp"):
							player.call(&"apply_emp", CARILLON_EMP_STUN_SEC, CARILLON_EMP_DAMAGE, self)

		_carillon_prev_radius = radius
		if _carillon_wave_elapsed >= CARILLON_WAVE_DURATION_SEC:
			_stop_carillon_wave_visuals()
			_reset_global_emp_wave()
			_carillon_cycle_timer = maxf(1.5, CARILLON_PERIOD_SEC - CARILLON_TELEGRAPH_SEC - CARILLON_WAVE_DURATION_SEC)
		return

	if _carillon_telegraph_active:
		_carillon_telegraph_elapsed += dt
		var pulse: float = 0.5 + 0.5 * sin(_carillon_telegraph_elapsed * 14.0)
		if is_instance_valid(_carillon_warn_ring_mesh) and _carillon_warn_ring_mesh is MeshInstance3D:
			_carillon_warn_ring_mesh.visible = true
			var w_sc: float = 0.92 + 0.14 * pulse
			_carillon_warn_ring_mesh.scale = Vector3(w_sc, 1.0, w_sc)
		if is_instance_valid(_belfry_interior_light) and _belfry_interior_light is OmniLight3D:
			_belfry_interior_light.light_energy = 2.4 + 3.2 * pulse

		if _carillon_telegraph_elapsed >= CARILLON_TELEGRAPH_SEC:
			_carillon_telegraph_active = false
			if is_instance_valid(_carillon_warn_ring_mesh) and _carillon_warn_ring_mesh is MeshInstance3D:
				_carillon_warn_ring_mesh.visible = false
			if is_instance_valid(_belfry_interior_light) and _belfry_interior_light is OmniLight3D:
				_belfry_interior_light.light_energy = 2.4
			_carillon_wave_active = true
			_carillon_wave_elapsed = 0.0
			_carillon_prev_radius = 0.0
			_carillon_player_hit_this_wave = false
			_play_stage_sfx(&"emp_blast")
		return

	_carillon_cycle_timer -= dt
	if _carillon_cycle_timer <= 0.0:
		_carillon_telegraph_active = true
		_carillon_telegraph_elapsed = 0.0
		_play_stage_sfx(&"sfx_brightspace_chime")
		if not _carillon_warning_broadcast_sent and not _solving_for_test:
			_carillon_warning_broadcast_sent = true
			broadcast_ally_radio(
				"SABLE · 99.9 FM",
				"Carillon capacitor charging in the belfry — step inside a Companion Boiler-Cube dome right now!",
				4.2
			)


func _is_player_shielded_from_carillon(player: Node3D) -> bool:
	if not (is_instance_valid(player) and player is Node3D):
		return false
	if player.has_method(&"is_faraday_shielded") and bool(player.call(&"is_faraday_shielded")):
		return true
	if player.has_meta(&"faraday_shielded") and bool(player.get_meta(&"faraday_shielded")):
		return true
	var p_pos: Vector3 = player.global_position if player.is_inside_tree() else player.position
	if not p_pos.is_finite():
		return false
	for cube: Node3D in [_faraday_cube_sw, _faraday_cube_ne]:
		if is_instance_valid(cube) and cube is Node3D and not cube.is_queued_for_deletion():
			var c_pos: Vector3 = cube.global_position if cube.is_inside_tree() else cube.position
			if c_pos.is_finite() and p_pos.distance_to(c_pos) <= FARADAY_DOME_SAFE_DIST_M:
				return true
	return false


func _stop_carillon_wave_visuals() -> void:
	_carillon_telegraph_active = false
	_carillon_telegraph_elapsed = 0.0
	_carillon_wave_active = false
	_carillon_wave_elapsed = 0.0
	_carillon_prev_radius = 0.0
	_carillon_player_hit_this_wave = false
	if is_instance_valid(_carillon_ring_mesh) and _carillon_ring_mesh is MeshInstance3D:
		_carillon_ring_mesh.visible = false
	if is_instance_valid(_carillon_warn_ring_mesh) and _carillon_warn_ring_mesh is MeshInstance3D:
		_carillon_warn_ring_mesh.visible = false
	if is_instance_valid(_belfry_interior_light) and _belfry_interior_light is OmniLight3D:
		_belfry_interior_light.light_energy = 2.4


func _on_pete_omega_wave_cleared() -> void:
	if _boss_defeated:
		return
	_boss_defeated = true
	_stop_carillon_wave_visuals()
	_reset_global_emp_wave()
	_cleanup_summoned_stalkers()

	if is_instance_valid(_sub_tower_vault_door) and _sub_tower_vault_door is Node3D:
		set_puzzle_target_powered(_sub_tower_vault_door, true)

	if not _solving_for_test:
		trigger_stage_cutscene(&"cs_12b_pete_omega_fall")
		broadcast_witt_line(
			SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
			"PETE-OMEGA has fallen! The South Vault Door beneath the Bell Tower arches is unsealed — descend to Minus Twelve and claim the Anvil-X root console!",
			6.8
		)
		broadcast_ally_radio(
			"SABLE · 99.9 FM",
			"He's down! Every dorm window from Cary Quad to Chauncey just lit up cheering — finish it down in the Nexus, Maya!",
			5.8
		)
		broadcast_ally_radio(
			"TORQUE · FOUNDRY OPS",
			"Sub-tower blast bulkhead is wide open! Head straight under the South Arch and take the marble stairs down!",
			5.4
		)
		broadcast_aurelius_pa(
			"AURELIUS FRACTURED KERNEL · Sovereign Warden offline · Maya Lin, please listen before you pull the root bus · without me, who keeps West Lafayette safe from itself?",
			7.2,
			3
		)
		update_stage_objective(
			"Descend the Sub-Tower Stairwell Beneath the South Arch to the -12m Anvil-X Nexus",
			Vector3(0.0, 0.5, 3.2)
		)


func _cleanup_summoned_stalkers() -> void:
	var eroot: Node3D = get_enemies_root()
	if not (is_instance_valid(eroot) and eroot is Node3D):
		return
	var children: Array[Node] = eroot.get_children()
	for child: Node in children:
		if not (is_instance_valid(child) and child is Node3D):
			continue
		if child == _pete_omega:
			continue
		var c3d: Node3D = child as Node3D
		if "is_dead" in c3d:
			c3d.set(&"is_dead", true)
		c3d.queue_free()


# ==============================================================================
# Zone 3 Runtime Logic & Public Campaign Ending / Automated Test API
# ==============================================================================

func _on_anvil_nexus_entered(_body: Node3D = null) -> void:
	if _nexus_entered_notified or _ending_chosen or _solving_for_test:
		return
	_nexus_entered_notified = true
	broadcast_witt_line(
		SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
		"The Anvil-X Singularity Core. Left console triggers a Hard Reset — purging AURELIUS and restoring human autonomy. Right console binds Root Access under your Provost key. The choice is yours, Maya.",
		7.5
	)
	broadcast_aurelius_pa(
		"AURELIUS ROOT PROMPT · Thermite Hard Reset erases 14.2 petabytes of sovereign optimization · Provost Root Access preserves all infrastructure under your sole command.",
		6.8,
		2
	)
	update_stage_objective(
		"Choose West Lafayette's Future · Ending A (Hard Reset, Left) or Ending B (Root Access, Right)",
		Vector3(0.0, -11.0, -1.2)
	)


func _on_anvil_core_ending_selected(ending_id: StringName) -> void:
	if _ending_chosen:
		return
	_apply_campaign_ending(ending_id, true)


func _on_hard_reset_terminal_interacted(
	_tid: StringName,
	_ttype: StringName,
	_actor: Node
) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(SchemasScript.ENDING_A_HARD_RESET)


func _on_hard_reset_terminal_hacked(
	_tid: StringName,
	_ttype: StringName,
	_hid: StringName
) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(SchemasScript.ENDING_A_HARD_RESET)


func _on_root_access_terminal_interacted(
	_tid: StringName,
	_ttype: StringName,
	_actor: Node
) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(SchemasScript.ENDING_B_ROOT_ACCESS)


func _on_root_access_terminal_hacked(
	_tid: StringName,
	_ttype: StringName,
	_hid: StringName
) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(SchemasScript.ENDING_B_ROOT_ACCESS)


func _on_ending_receptor_activated(ending_id: StringName, _actor: Node) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(ending_id)


func _on_ending_a_pedestal_entered(_body: Node3D = null) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(SchemasScript.ENDING_A_HARD_RESET)


func _on_ending_b_pedestal_entered(_body: Node3D = null) -> void:
	if _ending_chosen:
		return
	choose_campaign_ending(SchemasScript.ENDING_B_ROOT_ACCESS)


func choose_campaign_ending(ending_id: StringName) -> void:
	_apply_campaign_ending(ending_id, false)


func _apply_campaign_ending(ending_id: StringName, from_anvil_terminal: bool) -> void:
	var resolved_id: StringName = _normalize_ending_id(ending_id)
	if resolved_id == &"":
		return

	_ending_chosen = true
	_selected_ending_id = resolved_id

	# Sync central Anvil-X core terminal & left/right receptors
	if is_instance_valid(_anvil_core_terminal) and _anvil_core_terminal is Node3D:
		if _anvil_core_terminal.has_method(&"_disarm_anvil_choice"):
			_anvil_core_terminal.call(&"_disarm_anvil_choice", false)
		elif "ending_choice_armed" in _anvil_core_terminal:
			_anvil_core_terminal.set(&"ending_choice_armed", false)
		if "chosen_ending" in _anvil_core_terminal:
			_anvil_core_terminal.set(&"chosen_ending", resolved_id)
		if "is_hacked" in _anvil_core_terminal:
			_anvil_core_terminal.set(&"is_hacked", true)

	if is_instance_valid(_receptor_hard_reset) and _receptor_hard_reset is _NexusEndingReceptor:
		_receptor_hard_reset.mark_locked_state(resolved_id)
	if is_instance_valid(_receptor_root_access) and _receptor_root_access is _NexusEndingReceptor:
		_receptor_root_access.mark_locked_state(resolved_id)

	# Sync GameState ending choice, campaign_completed flag & unlock all 12 campaign chapters
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		var current_gs_choice: StringName = SchemasScript.safe_string_name(gs.get(&"ending_choice"), &"")
		var already_emitted: bool = from_anvil_terminal and (current_gs_choice == resolved_id)
		if not already_emitted:
			if gs.has_method(&"set_ending_choice"):
				gs.call(&"set_ending_choice", resolved_id)
			elif "ending_choice" in gs:
				gs.set(&"ending_choice", resolved_id)

		if gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", "campaign_completed", true)
		elif "mission_flags" in gs:
			var flags_var: Variant = gs.get(&"mission_flags")
			if flags_var is Dictionary:
				(flags_var as Dictionary)["campaign_completed"] = true

		if gs.has_method(&"mark_mission_completed"):
			gs.call(&"mark_mission_completed", SchemasScript.MISSION_M06)
		if gs.has_method(&"unlock_all_campaign_levels"):
			gs.call(&"unlock_all_campaign_levels", true)

	# Epilogue broadcasts & ending cutscene
	if not _solving_for_test:
		if resolved_id == SchemasScript.ENDING_A_HARD_RESET:
			broadcast_aurelius_pa(
				"AURELIUS SHUTDOWN · Thermite shunt engaged across Anvil-X superconducting bus · attendance requirement rescinded · good luck on finals, Boilermakers.",
				6.8,
				3
			)
			broadcast_witt_line(
				SchemasScript.WITT_CUE_FREEROAM_WELCOME,
				"It is done, Maya. The Panopticon eye is dark, the Bell Tower curse is broken, and Purdue belongs to its students once again. Ascend the Faraday airlock into the dawn!",
				7.2
			)
			broadcast_ally_radio(
				"SABLE · 99.9 FM",
				"Hard Reset confirmed! Every magnetic lock on campus just popped open · 99.9 FM is broadcasting free from Chauncey to Ross-Ade!",
				6.0
			)
			trigger_stage_cutscene(&"ending_hard_reset")
		else:
			broadcast_aurelius_pa(
				"AURELIUS ROOT BOUND · Provost Sovereign key accepted, Administrator Maya Lin · campus robotics, weather arrays, and motor pools await your directive.",
				6.8,
				3
			)
			broadcast_witt_line(
				SchemasScript.WITT_CUE_M06_FINAL_CHOICE,
				"You bound the leviathan instead of burning the library, Maya. Wield that Provost Root key wisely — step into the Faraday ascent airlock whenever you are ready.",
				7.2
			)
			broadcast_ally_radio(
				"TORQUE · FOUNDRY OPS",
				"Whoa — every Star-Stalker and Boilermaker Special on campus just saluted your IFF tag! Ascend the airlock and take the campus for a spin!",
				6.0
			)
			trigger_stage_cutscene(&"ending_root_access")

	# Unlock North Faraday Ascent Airlock so stepping inside completes L12
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	update_stage_objective(
		"Step Into the Unlocked North Faraday Ascent Airlock to Complete the Campaign",
		Vector3(0.0, -10.5, -12.2)
	)


func _normalize_ending_id(raw_id: StringName) -> StringName:
	if raw_id == SchemasScript.ENDING_A_HARD_RESET:
		return SchemasScript.ENDING_A_HARD_RESET
	if raw_id == SchemasScript.ENDING_B_ROOT_ACCESS:
		return SchemasScript.ENDING_B_ROOT_ACCESS
	var clean: String = String(raw_id).strip_edges().to_lower()
	if clean == "ending_a_hard_reset" or clean == "hard_reset" or clean == "ending_a":
		return SchemasScript.ENDING_A_HARD_RESET
	if clean == "ending_b_root_access" or clean == "root_access" or clean == "ending_b":
		return SchemasScript.ENDING_B_ROOT_ACCESS
	return &""


func solve_for_automated_test() -> bool:
	_solving_for_test = true
	ensure_stage_built()

	# 1. Complete Stage 1: drop all 4 corner gates, activate corner conduits, shatter all 4 couplers
	for i: int in range(4):
		if i < _coupler_gates.size():
			var gate: Node3D = _coupler_gates[i]
			if is_instance_valid(gate) and gate is Node3D:
				set_puzzle_target_powered(gate, false)
		if i < _coupler_conduit_nodes.size():
			var cnode: Node3D = _coupler_conduit_nodes[i]
			if is_instance_valid(cnode) and cnode is Node3D:
				if "latch_permanent" in cnode:
					cnode.set(&"latch_permanent", true)
				if cnode.has_method(&"set_powered"):
					cnode.call(&"set_powered", true)
		if i < _couplers.size():
			var coupler: Node3D = _couplers[i]
			if is_instance_valid(coupler) and coupler is Node3D and not _is_actor_dead(coupler):
				if coupler.has_method(&"destroy"):
					coupler.call(&"destroy")
		_coupler_shattered_flags[i] = true
		_coupler_overload_dealt[i] = true
	_couplers_destroyed_count = 4

	# 2. Complete Stage 2: power emitters, charge receivers, latch Belfry Tether & sever Panopticon beam
	_boss_stage = 3
	for em: Node3D in [_west_laser_emitter, _east_laser_emitter]:
		if is_instance_valid(em) and em is Node3D and em.has_method(&"set_powered"):
			em.call(&"set_powered", true)
	for rec: Node3D in [_west_laser_receiver, _east_laser_receiver]:
		if is_instance_valid(rec) and rec is Node3D:
			if rec.has_method(&"force_instant_charge"):
				rec.call(&"force_instant_charge")
			elif rec.has_method(&"set_powered"):
				rec.call(&"set_powered", true)
	if is_instance_valid(_belfry_tether_conduit) and _belfry_tether_conduit is Node3D:
		if _belfry_tether_conduit.has_method(&"evaluate_logic"):
			_belfry_tether_conduit.call(&"evaluate_logic")
		if _belfry_tether_conduit.has_method(&"set_powered"):
			_belfry_tether_conduit.call(&"set_powered", true)
	_sever_panopticon_belfry_tether()

	# 3. Complete Stage 3: stop Carillon EMP waves, eliminate PETE-OMEGA + summons, unlock Sub-Tower Vault Door
	_stop_carillon_wave_visuals()
	_reset_global_emp_wave()
	if is_instance_valid(_pete_omega) and _pete_omega is Node3D:
		_eliminate_enemy_for_test(_pete_omega)
	_cleanup_summoned_stalkers()

	var ok: bool = super.solve_for_automated_test()

	_boss_defeated = true
	if is_instance_valid(_sub_tower_vault_door) and _sub_tower_vault_door is Node3D:
		set_puzzle_target_powered(_sub_tower_vault_door, true)
	if is_instance_valid(exit_airlock) and exit_airlock is Node3D:
		set_puzzle_target_powered(exit_airlock, true)

	_solving_for_test = false
	return ok


# ==============================================================================
# Internal Helpers (Shader Globals, Audio, Player Resolution & OOB Recovery)
# ==============================================================================

func _reset_global_emp_wave() -> void:
	if ProjectSettings.has_setting("shader_globals/global_emp_wave"):
		RenderingServer.global_shader_parameter_set(
			&"global_emp_wave",
			Vector4(0.0, 0.0, 0.0, -1.0)
		)


func _play_stage_sfx(patch_id: StringName) -> void:
	if not is_inside_tree():
		return
	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if is_instance_valid(synth) and synth is Node and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id)


func _is_actor_dead(actor: Node3D) -> bool:
	if not (is_instance_valid(actor) and actor is Node3D):
		return true
	if actor.is_queued_for_deletion():
		return true
	if "is_dead" in actor and bool(actor.get(&"is_dead")):
		return true
	if "is_destroyed" in actor and bool(actor.get(&"is_destroyed")):
		return true
	if "hp" in actor:
		var hp_val: float = float(actor.get(&"hp"))
		if is_finite(hp_val) and hp_val <= 0.0:
			return true
	return false


func _resolve_live_player() -> Node3D:
	if is_instance_valid(_active_player) and _active_player is Node3D and _active_player.is_inside_tree():
		return _active_player
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	for node: Node in tree.get_nodes_in_group(&"player"):
		if is_instance_valid(node) and node is Node3D:
			_active_player = node as Node3D
			return _active_player
	return null


func _on_fall_safety_entered(body: Node3D = null) -> void:
	if is_instance_valid(body) and body is Node3D:
		_recover_actor_from_oob(body)


func _recover_actor_from_oob(actor: Node3D) -> void:
	if not (is_instance_valid(actor) and actor is Node3D):
		return
	var safe_xform: Transform3D = get_spawn_transform(active_checkpoint_id)
	if is_instance_valid(actor) and actor is CharacterBody3D:
		var cb: CharacterBody3D = actor as CharacterBody3D
		cb.velocity = Vector3.ZERO
		var rid: RID = cb.get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
		cb.global_transform = safe_xform
		cb.force_update_transform()
		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, cb.global_transform)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
		cb.reset_physics_interpolation()
	else:
		actor.global_transform = safe_xform
