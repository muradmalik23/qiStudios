extends "res://entities/bosses/BossBase.gd"
## GRIDIRON JUGGERNAUT "WARDEN-1869" - Ross-Ade Stadium landmark boss (GDD §4 boss 3).
## Ported from the legacy PETE-OMEGA (entities/enemies/PeteOmegaBoss.gd is now a thin shim over this).
##   P1 (100-65%)  Hammer Slam (jumpable shockwave) + 15 m/s Bull Charge
##   P2 (65-30%)   + Slag Mortar barrage + Eye Laser sweep + delivery_bot "special teams" adds (EnemyService)
##   P3 (<30%)     THERMAL OVERDRIVE: crimson reactor, +20% speed, faster cadence, heat vents
##   Enrage        "TWO-MINUTE WARNING" at fight_time >= 600 s (+speed, +cadence, red floodlights)
## Unstaggerable except while BRITTLE (cryo) or during an EMP OVERLOAD (meter fills from EMP hits).
## Network: host-only AI (BossBase._physics_process guard). Clients animate from ai_state / net_phase /
## net_aux (bits 0-3 attack sub-state, 4 enrage, 5 overdrive, 6 EMP overload, 8-15 laser pitch*4).
## Arena (over the real Ross-Ade turf, no overlay): axis-aligned gold 50-yard line, floodlight towers and a Jumbotron ("IU FAN CAM" when a player is downed).

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")

# ---- attack sub-states (net_aux bits 0-3) -------------------------------------------
const ATK_NONE: int = 0
const ATK_HAMMER_WINDUP: int = 1
const ATK_HAMMER_SLAM: int = 2
const ATK_CHARGE_WINDUP: int = 3
const ATK_CHARGING: int = 4
const ATK_CHARGE_RECOVER: int = 5
const ATK_MORTAR: int = 6
const ATK_LASER_CHARGE: int = 7
const ATK_LASER_SWEEP: int = 8
const ATK_SUMMON: int = 9
const ATK_VENT: int = 10
const ATK_RECOVER: int = 11

const AUX_ATK_MASK: int = 0xF
const AUX_ENRAGE: int = 16
const AUX_OVERDRIVE: int = 32
const AUX_OVERLOAD: int = 64
const AUX_PITCH_SHIFT: int = 8

# ---- tuning (ported from PETE-OMEGA) ------------------------------------------------
const HAMMER_WINDUP_SEC: float = 0.65
const HAMMER_ACTIVE_SEC: float = 0.22
const HAMMER_RECOVER_SEC: float = 0.55
const HAMMER_COOLDOWN_SEC: float = 3.2
## Scale pass: the Ross-Ade juggernaut is an ~8.2 m lineman mech (2x the 4.1 m PeteOmega rig). The rig, its
## sockets and weakpoint areas are scaled via VisualRoot.scale; collision + attack geometry use GJ_SCALE.
const GJ_SCALE: float = 2.0
const Kit = preload("res://entities/enemies/EnemyMeshKit.gd")
const STACK_LOCAL: Vector3 = Vector3(0.0, 8.8, 1.32)   # exhaust stack mouths (local, scaled)
const HAMMER_RADIUS: float = 9.0
const HAMMER_RADIUS_P3: float = 10.0
const HAMMER_DAMAGE: float = 45.0
const HAMMER_DAMAGE_P3: float = 55.0
const HAMMER_JUMP_CLEARANCE_M: float = 0.95
const HAMMER_ENGAGE_RANGE: float = 12.0
const HAMMER_FORWARD_OFFSET: float = 3.6   # hammer head lands ~3.6 m ahead of the (scaled) feet

const CHARGE_WINDUP_SEC: float = 0.55
const CHARGE_LANE_VIS_WIDTH: float = 0.3   # telegraph_line draws a 3D beam; keep it a readable lane, not a wall
const CHARGE_MAX_SEC: float = 1.8
const CHARGE_RECOVER_SEC: float = 0.65
const CHARGE_COOLDOWN_SEC: float = 7.5
const CHARGE_MIN_RANGE: float = 11.0
const CHARGE_MAX_RANGE: float = 34.0
const CHARGE_SPEED: float = 15.0
const CHARGE_RAM_RADIUS: float = 3.2
const CHARGE_DAMAGE: float = 55.0
const CHARGE_KNOCKBACK: float = 14.0
const CHARGE_STEER: float = 0.0   # charge is locked to the telegraphed lane (no homing)

const MORTAR_VENT_SEC: float = 0.5
const MORTAR_SHELL_INTERVAL: float = 0.24
const MORTAR_RECOVER_SEC: float = 0.45
const MORTAR_COOLDOWN_SEC: float = 8.5
const MORTAR_GRAVITY: float = 18.0
const MORTAR_DAMAGE: float = 42.0
const MORTAR_AOE: float = 5.0
const MORTAR_SPREAD: float = 3.2
const MORTAR_MIN_RANGE: float = 9.0
const MORTAR_MAX_RANGE: float = 45.0
const SLAG_COLOR := Color(1.0, 0.36, 0.05)

const LASER_CHARGE_SEC: float = 0.6
const LASER_HIT_RADIUS: float = 0.9   # beam half-width + player capsule radius (beam drawn thicker at 8 m scale)
const LASER_SWEEP_SEC: float = 2.2
const LASER_SWEEP_SEC_P3: float = 1.65
const LASER_COOLDOWN_SEC: float = 10.5
const LASER_HALF_ARC_DEG: float = 32.0
const LASER_RANGE: float = 42.0
const LASER_TICK_SEC: float = 0.2
const LASER_TICK_DAMAGE: float = 9.6   # 48 DPS while standing in the beam
const LASER_MIN_RANGE: float = 10.0
const LASER_MAX_RANGE: float = 38.0
const LASER_COLOR := Color(1.0, 0.08, 0.04)

const SUMMON_COOLDOWN_SEC: float = 18.0
const SUMMON_BATCH: int = 2
const SUMMON_RADIUS: float = 12.0
const SUMMON_MAX_ALIVE: int = 6
const SUMMON_SEC: float = 1.0

const VENT_COOLDOWN_SEC: float = 6.5
const VENT_WINDUP_SEC: float = 0.8
const VENT_RADIUS: float = 7.5
const VENT_DAMAGE: float = 22.0

const ENRAGE_TIME_SEC: float = 600.0
const ENRAGE_CADENCE: float = 1.25
const ENRAGE_SPEED: float = 1.15
const OVERDRIVE_SPEED: float = 1.2
const PHASE_CADENCE: Array[float] = [1.0, 1.12, 1.35]

const EMP_METER_MAX: float = 100.0
const EMP_METER_DECAY: float = 12.0
const EMP_METER_DECAY_DELAY: float = 4.0
const EMP_OVERLOAD_MIN: float = 3.5
const EMP_OVERLOAD_MAX: float = 5.0
const EMP_OVERLOAD_POST_CD: float = 6.0
const BRITTLE_SHATTER_STAGGER: float = 3.0
const OPTIC_BLIND_CAP: float = 5.0
const IFF_FRENZY_CAP: float = 6.0

const JUMBO_FLASH_SEC: float = 4.0
const GOLD := Color(1.0, 0.76, 0.12)
const CRIMSON := Color(1.0, 0.14, 0.04)
const CYAN := Color(0.1, 0.9, 1.0)

## AURELIUS stadium-PA lines (subtitle fallback; voiced pool = boss_gridiron, see bark-pool request doc).
const PA_LINES: Array[String] = [
	"AURELIUS PA: AND THE JUGGERNAUT TAKES THE FIELD. THE CROWD IS... MOSTLY SCRAP.",
	"AURELIUS PA: FIRST AND TEN, AND THE TEN IS YOUR REMAINING HIT POINTS.",
	"AURELIUS PA: HE CHARGES! THAT IS A FIFTEEN-METER-PER-SECOND PENALTY FOR EXISTING.",
	"AURELIUS PA: FLAG ON THE PLAY. UNNECESSARY ROUGHNESS. ACCEPTED. REPEATEDLY.",
	"AURELIUS PA: SLAG MORTAR, DEEP DOWNFIELD... AND THAT IS A TOUCHDOWN ON YOUR HEAD.",
	"AURELIUS PA: THE EYE OF WARDEN-1869 IS REVIEWING THE PLAY. RULING: YOU ARE ON FIRE.",
	"AURELIUS PA: SPECIAL TEAMS ON THE FIELD. DELIVERY BOTS. NO TIP REQUIRED.",
	"AURELIUS PA: THERMAL OVERDRIVE! HIS REACTOR IS HOTTER THAN THE TAILGATE GRILLS.",
	"AURELIUS PA: HE'S SPIKING THE HAMMER. THAT'S A CELEBRATION PENALTY. ON YOU.",
	"AURELIUS PA: STILL A BETTER OFFENSE THAN INDIANA.",
]
const PA_FAN_CAM: Array[String] = [
	"AURELIUS PA: LET'S GO TO THE IU FAN CAM! ...OH. THAT'S JUST YOUR TEAMMATE ON THE GROUND.",
	"AURELIUS PA: ON THE JUMBOTRON: IU FAN CAM. SAME POSTURE. SAME RESULT.",
	"AURELIUS PA: PLAYER DOWN. TRAINERS ARE NOT COMING. TRAINERS WERE AUTOMATED.",
]
const PA_ENRAGE: String = "AURELIUS PA: THAT'S THE TWO-MINUTE WARNING. THE JUGGERNAUT HAS STOPPED PULLING PUNCHES."
const PA_OVERDRIVE: String = "AURELIUS PA: THERMAL OVERDRIVE! SOMEBODY CHECK THE COOLANT. NOBODY? GREAT."
const PA_PHASE2: String = "AURELIUS PA: SECOND HALF! HE'S OPENING UP THE PLAYBOOK. THE PLAYBOOK IS ON FIRE."
const PA_OVERLOAD: String = "AURELIUS PA: EMP OVERLOAD! THE JUGGERNAUT IS DOWN AT THE ONE! PILE ON!"
const PA_FINAL: String = "AURELIUS PA: FINAL WHISTLE! BOILERS WIN! WARDEN-1869 IS BEING CARTED OFF FOR PARTS."

# ---- host state ---------------------------------------------------------------------
var _atk: int = ATK_NONE
var _atk_t: float = 0.0
var _atk_dur: float = 0.0
var _hammer_center: Vector3 = Vector3.ZERO
var _charge_dir: Vector3 = Vector3.FORWARD
var _charge_hit: Dictionary = {}
var _mortar_left: int = 0
var _mortar_total: int = 0
var _mortar_next: float = 0.0
var _mortar_target: Vector3 = Vector3.ZERO
var _laser_yaw0: float = 0.0
var _laser_sign: float = 1.0
var _laser_next_tick: float = 0.0
var _laser_pitch: float = 0.15
var _laser_hit_cd: Dictionary = {}
var _summoned: bool = false
var _vent_center: Vector3 = Vector3.ZERO
var _enraged: bool = false
var _overdrive: bool = false
var _emp_meter: float = 0.0
var _emp_decay_delay: float = 0.0
var _emp_overload_t: float = 0.0
var _emp_overload_cd: float = 0.0
var _adds_spawned_total: int = 0

# ---- visuals (all peers) ------------------------------------------------------------
var _arm_r: Node3D = null
var _arm_l: Node3D = null
var _leg_l: Node3D = null
var _leg_r: Node3D = null
var _arm_r_base: Vector3 = Vector3.ZERO
var _arm_l_base: Vector3 = Vector3.ZERO
var _leg_l_base: Vector3 = Vector3.ZERO
var _leg_r_base: Vector3 = Vector3.ZERO
var _walk_t: float = 0.0
var _eye_glow_mat: StandardMaterial3D = null
var _stack_glow_mat: StandardMaterial3D = null
var _reactor_mat: StandardMaterial3D = null
var _stripe_mat: StandardMaterial3D = null
var _laser_beam: Node3D = null
var _steam_t: float = 0.0
var _jumbo_root: Node3D = null
var _jumbo_label: Label3D = null
var _jumbo_sub: Label3D = null
var _jumbo_override_t: float = 0.0
var _jumbo_override_text: String = ""
var _flood_lights: Array[SpotLight3D] = []
var _flood_heads: Array[MeshInstance3D] = []
var _flood_red: bool = false
var _overdrive_visual: bool = false
var _bus_connected: bool = false
# Scale-pass flair (local visuals on every peer)
var _cyan_mat: StandardMaterial3D = null
var _scan_mat: StandardMaterial3D = null
var _flood_face_mat: StandardMaterial3D = null
var _flood_pivots: Array[Node3D] = []
var _flood_tilts: Array[Node3D] = []
var _sh_spots: Array[SpotLight3D] = []
var _visor_scan: Node3D = null
var _core_mat: StandardMaterial3D = null
static var _gj_mesh_cache: Dictionary = {}
var _piston_rods: Array[Node3D] = []
var _vr_base_y: float = 0.0
var _gj_far_acc: float = 0.0
var _idle_steam_t: float = 1.0
var _idle_steam_side: float = 1.0


func _init() -> void:
	super._init()
	enemy_type = &"gridiron_juggernaut"
	registry_id = &"gridiron_juggernaut"
	enemy_display_name = "GRIDIRON JUGGERNAUT"
	boss_display_name = "GRIDIRON JUGGERNAUT"
	max_hp = 4200.0
	max_shield = 800.0
	move_speed = 7.0
	preferred_range = 10.0
	detection_range = 120.0
	bounty_credits = 1500
	can_be_staggered = false
	brittle_frozen_speed_scale = 0.4
	death_despawn_delay_sec = 3.0
	phase_thresholds = [0.65, 0.30]
	taunt_pool = &"boss_gridiron"
	arena_radius = 45.0
	arena_neon_color = GOLD
	arena_accent_color = CYAN


func _ready() -> void:
	var has_shape: bool = false
	for c: Node in get_children():
		if c is CollisionShape3D:
			has_shape = true
			break
	if not has_shape:
		var body := CollisionShape3D.new()
		body.name = "BodyCollisionShape"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.75
		cap.height = 4.1
		body.shape = cap
		body.position = Vector3(0.0, 2.05, 0.0)
		add_child(body)
		var torso := CollisionShape3D.new()
		torso.name = "TorsoCollisionShape"
		var bx := BoxShape3D.new()
		bx.size = Vector3(2.4, 1.85, 1.3)
		torso.shape = bx
		torso.position = Vector3(0.0, 2.35, 0.0)
		add_child(torso)
	_gj_fit_collision()
	if (visual_root == null or not is_instance_valid(visual_root)) and get_node_or_null("VisualRoot") == null:
		visual_root = RobotMeshBuilderScript.build_pete_omega()
		visual_root.name = "VisualRoot"
		_add_football_flair(visual_root)
	var vr: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else get_node_or_null("VisualRoot") as Node3D
	if vr != null:
		vr.scale = Vector3.ONE * GJ_SCALE   # before super._ready so death anim captures the scaled base
	super._ready()
	if visual_root != null and is_instance_valid(visual_root):
		_vr_base_y = visual_root.position.y
	_cache_rig()
	_build_laser_beam()
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"player_downed") and not bus.is_connected(&"player_downed", _on_player_downed):
		bus.connect(&"player_downed", _on_player_downed)
		_bus_connected = true


func _exit_tree() -> void:
	if _bus_connected:
		var bus: Node = _event_bus()
		if bus != null and bus.is_connected(&"player_downed", _on_player_downed):
			bus.disconnect(&"player_downed", _on_player_downed)
		_bus_connected = false
	super._exit_tree()


# ==============================================================================
# Visual construction
# ==============================================================================

## Collision sized to the 2x rig. Re-assigns fresh shape resources (never mutates a .tscn sub-resource) and
## keeps the node count at exactly two (body capsule + torso box) for both registry and legacy spawns.
func _gj_fit_collision() -> void:
	for c: Node in get_children():
		var cs := c as CollisionShape3D
		if cs == null:
			continue
		if cs.shape is CapsuleShape3D:
			var cap := CapsuleShape3D.new()
			cap.radius = 0.75 * GJ_SCALE
			cap.height = 4.1 * GJ_SCALE
			cs.shape = cap
			cs.position = Vector3(0.0, 2.05 * GJ_SCALE, 0.0)
		elif cs.shape is BoxShape3D:
			var bx := BoxShape3D.new()
			bx.size = Vector3(2.4, 1.85, 1.3) * GJ_SCALE
			cs.shape = bx
			cs.position = Vector3(0.0, 2.35 * GJ_SCALE, 0.0)


func _stack_pos() -> Vector3:
	if is_inside_tree():
		return global_transform * STACK_LOCAL
	return global_position + STACK_LOCAL


## Boss-specific armour built in rig units (1x, the 4.1 m PeteOmega frame) - VisualRoot is scaled 2x after.
## Layered black/brass pauldrons with neon lips, shoulder stadium floodlights, cyan visor cage with a scanning
## optic, jersey panel, leg pistons + knee armour, twin exhaust stacks. Shared kit meshes/materials; the
## few animated emissives are per-boss instances.
func _add_football_flair(root: Node3D) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stripe_mat = EnemyFX.neon_material(GOLD, 4.6)
	_cyan_mat = EnemyFX.neon_material(CYAN, 4.6)
	_scan_mat = EnemyFX.neon_material(Color(1.0, 0.16, 0.05), 7.0)
	# Per-boss copy of the kit emissive (recoloured red by _set_flood_red).
	_flood_face_mat = Kit.mat_emissive(Color(1.0, 0.9, 0.7), 4.0).duplicate() as StandardMaterial3D
	_core_mat = EnemyFX.neon_material(Color(0.35, 0.95, 1.0), 5.0)
	var blk: StandardMaterial3D = Kit.mat_paint(Color(0.055, 0.055, 0.065), 0.35, 0.45, 0.6)
	var brass: StandardMaterial3D = Kit.mat_brass()
	var gun: StandardMaterial3D = Kit.mat_gunmetal()
	var steel: StandardMaterial3D = Kit.mat_steel()
	for s: float in [-1.0, 1.0]:
		var tag: String = "L" if s < 0.0 else "R"
		# Curved pauldron: 3 overlapping shoulder shells (lames) stepping down the arm - black / brass / black -
		# each with a bevelled gold lip on its lower edge and recessed cyan neon seams near the front/back.
		var piv := Node3D.new()
		piv.name = "Pauldron_%s" % tag
		piv.position = Vector3(s * 1.2, 3.36, 0.02)
		piv.rotation.z = -s * 0.22
		root.add_child(piv)
		# [radius, arc start deg (lower/outer edge), arc end deg, length, thickness, centre]
		var lames: Array = [[0.86, 30.0, 158.0, 1.62, 0.1, Vector3(s * 0.04, -0.44, 0.0)],
				[0.82, -12.0, 52.0, 1.56, 0.1, Vector3(s * 0.1, -0.5, 0.0)],
				[0.78, -52.0, 6.0, 1.48, 0.1, Vector3(s * 0.15, -0.56, 0.0)]]
		var sh_blk: Array = [lames[0], lames[2]]
		var sh_brs: Array = [lames[1]]
		var sh_lip: Array = []
		var sh_seam: Array = []
		for lm: Array in lames:
			var lr: float = lm[0]
			var la0: float = lm[1]
			var la1: float = lm[2]
			var ll: float = lm[3]
			var lc: Vector3 = lm[5]
			sh_lip.append([lr + 0.025, la0 - 3.0, la0 + 7.0, ll + 0.05, 0.14, lc])
			for zs: float in [-1.0, 1.0]:
				sh_seam.append([lr + 0.006, la0 + 9.0, la1 - 5.0, 0.04, 0.03, lc + Vector3(0.0, 0.0, zs * (ll * 0.5 - 0.14))])
		Kit.mi(piv, _gj_shells("gj_sh_blk_" + tag, s, sh_blk), blk, Vector3.ZERO, Vector3.ZERO, "PauldronShell")
		Kit.mi(piv, _gj_shells("gj_sh_brs_" + tag, s, sh_brs), brass)
		var tm: MeshInstance3D = Kit.mi(piv, _gj_shells("gj_sh_lip_" + tag, s, sh_lip), _stripe_mat)
		tm.cast_shadow = off
		var cy: MeshInstance3D = Kit.mi(piv, _gj_shells("gj_sh_seam_" + tag, s, sh_seam), _cyan_mat)
		cy.cast_shadow = off
		# Shoulder-mounted stadium floodlight (yaw sweep + tilt animated; SpotLight, no shadows).
		var fl := Node3D.new()
		fl.name = "ShoulderFlood_%s" % tag
		fl.position = Vector3(s * 1.35, 3.86, 0.3)
		root.add_child(fl)
		Kit.mi(fl, Kit.bevel_boxes([[Vector3(0.14, 0.34, 0.14), Vector3.ZERO, 0.03], [Vector3(0.62, 0.08, 0.14), Vector3(0, 0.2, 0), 0.02],
				[Vector3(0.06, 0.4, 0.12), Vector3(-0.31, 0.38, 0), 0.015], [Vector3(0.06, 0.4, 0.12), Vector3(0.31, 0.38, 0), 0.015]], "gj_flood_yoke"), gun)
		var head := Node3D.new()
		head.position = Vector3(0, 0.46, 0)
		fl.add_child(head)
		# Bevelled housing + black visor hood (top brim, side blinders, rear fin), brass bezel, 3x2 lens grid.
		Kit.mi(head, Kit.bevel_boxes([[Vector3(0.62, 0.44, 0.34), Vector3.ZERO, 0.07],
				[Vector3(0.74, 0.05, 0.3), Vector3(0, 0.25, -0.24), 0.018],
				[Vector3(0.045, 0.42, 0.24), Vector3(-0.35, 0.03, -0.22), 0.012],
				[Vector3(0.045, 0.42, 0.24), Vector3(0.35, 0.03, -0.22), 0.012],
				[Vector3(0.5, 0.3, 0.1), Vector3(0, 0, 0.2), 0.03]], "gj_flood_housing"), blk)
		Kit.mi(head, Kit.bevel_boxes([[Vector3(0.6, 0.04, 0.03), Vector3(0, 0.2, -0.175), 0.008],
				[Vector3(0.6, 0.04, 0.03), Vector3(0, -0.2, -0.175), 0.008],
				[Vector3(0.04, 0.4, 0.03), Vector3(-0.28, 0, -0.175), 0.008],
				[Vector3(0.04, 0.4, 0.03), Vector3(0.28, 0, -0.175), 0.008],
				[Vector3(0.025, 0.36, 0.025), Vector3(-0.085, 0, -0.178), 0.006],
				[Vector3(0.025, 0.36, 0.025), Vector3(0.085, 0, -0.178), 0.006],
				[Vector3(0.52, 0.025, 0.025), Vector3(0, 0, -0.178), 0.006]], "gj_flood_bezel"), brass)
		var cells: Array = []
		for cx: float in [-0.17, 0.0, 0.17]:
			for cyy: float in [-0.092, 0.092]:
				cells.append([Vector3(0.14, 0.15, 0.03), Vector3(cx, cyy, -0.172), 0.02])
		var lens: MeshInstance3D = Kit.mi(head, Kit.bevel_boxes(cells, "gj_flood_cells"), _flood_face_mat)
		lens.cast_shadow = off
		var sp := SpotLight3D.new()
		sp.position = Vector3(0, 0, -0.2)
		sp.light_color = Color(1.0, 0.96, 0.82)
		sp.light_energy = 6.0
		sp.spot_range = 40.0
		sp.spot_angle = 22.0
		sp.shadow_enabled = false
		head.add_child(sp)
		_flood_pivots.append(fl)
		_flood_tilts.append(head)
		_sh_spots.append(sp)
		# Ear guard on the hard-hat helmet.
		Kit.cyl(root, 0.19, 0.1, brass, Vector3(s * 0.5, 3.52, -0.05), Vector3(0, 0, 90), 16, 0.02)
	# Helmet stripe + emissive cyan visor cage with a red scanning optic behind the bars.
	var hs: MeshInstance3D = Kit.mi(root, Kit.bevel_box(Vector3(0.18, 0.09, 1.08), 0.02), _stripe_mat, Vector3(0.0, 3.78, -0.05), Vector3.ZERO, "HelmetStripe")
	hs.cast_shadow = off
	var cage: Array = []
	for i in 3:
		cage.append([Vector3(0.8, 0.045, 0.05), Vector3(0.0, 3.32 + float(i) * 0.13, -0.63), 0.01])
	for vx: float in [-0.2, 0.2]:
		cage.append([Vector3(0.045, 0.42, 0.05), Vector3(vx, 3.45, -0.64), 0.01])
	var cg: MeshInstance3D = Kit.mi(root, Kit.bevel_boxes(cage, "gj_cage"), _cyan_mat, Vector3.ZERO, Vector3.ZERO, "FaceMask")
	cg.cast_shadow = off
	_visor_scan = Kit.mi(root, Kit.bevel_box(Vector3(0.16, 0.24, 0.03), 0.01), _scan_mat, Vector3(0.0, 3.45, -0.6), Vector3.ZERO, "VisorScan")
	(_visor_scan as MeshInstance3D).cast_shadow = off
	# Jersey: neon 1869 front, numbered back panel with gold frame.
	Kit.mi(root, Kit.bevel_box(Vector3(1.3, 0.78, 0.06), 0.02), blk, Vector3(0.0, 2.36, 0.7), Vector3.ZERO, "JerseyPanel")
	var fr: MeshInstance3D = Kit.mi(root, Kit.bevel_boxes([[Vector3(1.36, 0.05, 0.04), Vector3(0, 2.75, 0.73), 0.01], [Vector3(1.36, 0.05, 0.04), Vector3(0, 1.97, 0.73), 0.01],
			[Vector3(0.05, 0.78, 0.04), Vector3(-0.68, 2.36, 0.73), 0.01], [Vector3(0.05, 0.78, 0.04), Vector3(0.68, 2.36, 0.73), 0.01]], "gj_jersey_frame"), _stripe_mat)
	fr.cast_shadow = off
	for back: bool in [false, true]:
		var num: Label3D = EnemyFX.make_neon_sign("1869", GOLD, 0.62, false)
		num.name = "JerseyBack" if back else "JerseyFront"
		num.position = Vector3(0.0, 2.36 if back else 2.38, 0.75 if back else -0.69)
		num.rotation.y = 0.0 if back else PI
		root.add_child(num)
	# Chest: emissive cyan rim framing the breastplate + a pulsing reactor core (brass bezel) above the number.
	var rim: MeshInstance3D = Kit.mi(root, Kit.bevel_boxes([[Vector3(2.16, 0.06, 0.05), Vector3(0, 3.16, -0.69), 0.015],
			[Vector3(2.16, 0.06, 0.05), Vector3(0, 1.9, -0.69), 0.015],
			[Vector3(0.06, 1.32, 0.05), Vector3(-1.08, 2.53, -0.69), 0.015],
			[Vector3(0.06, 1.32, 0.05), Vector3(1.08, 2.53, -0.69), 0.015],
			[Vector3(0.5, 0.05, 0.05), Vector3(-0.62, 2.9, -0.7), 0.012],
			[Vector3(0.5, 0.05, 0.05), Vector3(0.62, 2.9, -0.7), 0.012]], "gj_chest_rim"), _cyan_mat, Vector3.ZERO, Vector3.ZERO, "ChestRim")
	rim.cast_shadow = off
	Kit.cyl(root, 0.27, 0.08, brass, Vector3(0, 2.88, -0.68), Vector3(90, 0, 0), 20, 0.02)
	var core: MeshInstance3D = Kit.cyl(root, 0.2, 0.05, _core_mat, Vector3(0, 2.88, -0.73), Vector3(90, 0, 0), 20, 0.015)
	core.name = "ChestCore"
	core.cast_shadow = off
	# Leg pistons (rod slides with the stride) + layered knee armour.
	for li in 2:
		var leg: Node3D = root.get_node_or_null("Leg_L" if li == 0 else "Leg_R") as Node3D
		if leg == null:
			continue
		var s2: float = -1.0 if li == 0 else 1.0
		Kit.cyl(leg, 0.1, 0.62, gun, Vector3(s2 * 0.3, -0.42, -0.2), Vector3.ZERO, 12, 0.02)
		var rod: MeshInstance3D = Kit.cyl(leg, 0.05, 0.6, steel, Vector3(s2 * 0.3, -0.92, -0.2), Vector3.ZERO, 10, 0.01)
		_piston_rods.append(rod)
		Kit.mi(leg, Kit.bevel_boxes([[Vector3(0.52, 0.42, 0.14), Vector3(0, -0.86, -0.32), 0.05], [Vector3(0.42, 0.3, 0.12), Vector3(0, -0.52, -0.3), 0.04]], "gj_knee"), blk)
		var kt: MeshInstance3D = Kit.mi(leg, Kit.bevel_box(Vector3(0.54, 0.05, 0.05), 0.012), _stripe_mat, Vector3(0, -1.08, -0.39))
		kt.cast_shadow = off
	# Twin exhaust stacks (vent idle steam) with gold bands.
	var p_st: Array = []
	var p_band: Array = []
	for sx: float in [-0.3, 0.3]:
		p_st.append([Vector3(0.2, 0.95, 0.2), Vector3(sx, 3.88, 0.66), 0.03])
		p_st.append([Vector3(0.27, 0.08, 0.27), Vector3(sx, 4.36, 0.66), 0.02])
		p_band.append([Vector3(0.23, 0.05, 0.23), Vector3(sx, 3.62, 0.66), 0.01])
		p_band.append([Vector3(0.23, 0.05, 0.23), Vector3(sx, 4.05, 0.66), 0.01])
	Kit.mi(root, Kit.bevel_boxes(p_st, "gj_stacks"), gun, Vector3.ZERO, Vector3.ZERO, "ExhaustStacks")
	var sb: MeshInstance3D = Kit.mi(root, Kit.bevel_boxes(p_band, "gj_stack_bands"), _stripe_mat)
	sb.cast_shadow = off
	# Waist belt stripes (gold / black)
	Kit.mi(root, Kit.bevel_box(Vector3(2.46, 0.07, 1.36), 0.02), _stripe_mat, Vector3(0.0, 1.62, 0.0), Vector3.ZERO, "BeltStripe_0")
	Kit.mi(root, Kit.bevel_box(Vector3(2.46, 0.07, 1.36), 0.02), blk, Vector3(0.0, 1.76, 0.0), Vector3.ZERO, "BeltStripe_1")


## Curved armour shells (axis front-back = Z) merged into one cached mesh. Spec: [r, a0_deg, a1_deg, length,
## thickness, centre]; angle 0 = outward (+X * side), 90 = up. Outer/inner skins + end and edge caps; Kit's
## winding-safe quad emitters keep faces front-facing for both sides.
static func _gj_shells(key: String, side: float, specs: Array) -> ArrayMesh:
	if _gj_mesh_cache.has(key):
		return _gj_mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sp: Array in specs:
		var r: float = sp[0]
		var a0: float = deg_to_rad(float(sp[1]))
		var a1: float = deg_to_rad(float(sp[2]))
		var hl: float = float(sp[3]) * 0.5
		var ri: float = r - float(sp[4])
		var c: Vector3 = sp[5]
		var segs: int = maxi(2, int(ceil(absf(a1 - a0) / deg_to_rad(9.0))))
		var zf := Vector3(0.0, 0.0, -hl)
		var zb := Vector3(0.0, 0.0, hl)
		for i in segs:
			var t0: float = lerpf(a0, a1, float(i) / float(segs))
			var t1: float = lerpf(a0, a1, float(i + 1) / float(segs))
			var d0 := Vector3(cos(t0) * side, sin(t0), 0.0)
			var d1 := Vector3(cos(t1) * side, sin(t1), 0.0)
			var o0: Vector3 = c + d0 * r
			var o1: Vector3 = c + d1 * r
			var i0: Vector3 = c + d0 * ri
			var i1: Vector3 = c + d1 * ri
			Kit._quad_n(st, [o0 + zf, o1 + zf, o1 + zb, o0 + zb], [d0, d1, d1, d0])
			Kit._quad_n(st, [i0 + zf, i1 + zf, i1 + zb, i0 + zb], [-d0, -d1, -d1, -d0])
			Kit._quad(st, o0 + zf, o1 + zf, i1 + zf, i0 + zf, Vector3.FORWARD)
			Kit._quad(st, o0 + zb, o1 + zb, i1 + zb, i0 + zb, Vector3.BACK)
		for e in 2:
			var ta: float = a0 if e == 0 else a1
			var d := Vector3(cos(ta) * side, sin(ta), 0.0)
			var tn := Vector3(-sin(ta) * side, cos(ta), 0.0) * (-1.0 if e == 0 else 1.0)
			Kit._quad(st, c + d * r + zf, c + d * r + zb, c + d * ri + zb, c + d * ri + zf, tn)
	var m: ArrayMesh = st.commit()
	_gj_mesh_cache[key] = m
	return m


func _setup_archetype_visual_and_weakpoints() -> void:
	if not _weakpoint_areas.is_empty():
		return
	register_weakpoint_area(&"Socket_Weakpoint_Eye", 0.48, 2.0, "Weakpoint_CrackedEye")
	register_weakpoint_area(&"Socket_Weakpoint_Stacks", 0.65, 2.0, "Weakpoint_SteamStacks")
	_eye_glow_mat = EnemyFX.neon_material(Color(1.0, 0.12, 0.05), 5.0)
	_stack_glow_mat = EnemyFX.neon_material(Color(1.0, 0.5, 0.08), 4.0)
	var eye: Node3D = get_socket(&"Socket_Weakpoint_Eye")
	if eye != null:
		eye.add_child(_glow_sphere("EyeGlow", 0.22, _eye_glow_mat))
	var stacks: Node3D = get_socket(&"Socket_Weakpoint_Stacks")
	if stacks != null:
		stacks.add_child(_glow_sphere("StacksGlow", 0.34, _stack_glow_mat))
	_reactor_mat = EnemyFX.neon_material(GOLD, 3.5)
	if visual_root != null:
		var core: Node = visual_root.find_child("ReactorCore", true, false)
		if core is MeshInstance3D:
			(core as MeshInstance3D).material_override = _reactor_mat


func _glow_sphere(n: String, r: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	mi.mesh = sm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _cache_rig() -> void:
	if visual_root == null:
		return
	_arm_r = visual_root.find_child("Arm_Right_Pivot", true, false) as Node3D
	_arm_l = visual_root.find_child("Arm_Left_Pivot", true, false) as Node3D
	_leg_l = visual_root.find_child("Leg_L", true, false) as Node3D
	_leg_r = visual_root.find_child("Leg_R", true, false) as Node3D
	if _arm_r != null:
		_arm_r_base = _arm_r.rotation
	if _arm_l != null:
		_arm_l_base = _arm_l.rotation
	if _leg_l != null:
		_leg_l_base = _leg_l.rotation
	if _leg_r != null:
		_leg_r_base = _leg_r.rotation


func _build_laser_beam() -> void:
	_laser_beam = EnemyFX.make_beam(LASER_COLOR, 0.35)
	_laser_beam.name = "EyeLaserBeam"
	_laser_beam.visible = false
	add_child(_laser_beam)


# ---- arena dressing -----------------------------------------------------------------

func _build_arena_dressing(root: Node3D) -> void:
	super._build_arena_dressing(root)
	var r: float = maxf(20.0, arena_radius)
	# Ross-Ade already has a real field: no opaque turf overlay, only cyberpunk add-ons.
	# A thin emissive gold 50-yard line laid across the real field axis (RossAdeBuilder
	# FIELD_D = (0.2584, 0.96604) -> yaw 0.2615; local X becomes the field's lateral).
	var half_w: float = 24.4
	var field := Node3D.new()
	field.name = "NeonField"
	field.rotation.y = atan2(0.25840, 0.96604)
	root.add_child(field)
	var fifty := MeshInstance3D.new()
	fifty.name = "FiftyLine"
	var fb := BoxMesh.new()
	fb.size = Vector3(half_w * 2.0, 0.03, 0.22)
	fifty.mesh = fb
	fifty.position.y = 0.06
	fifty.material_override = EnemyFX.neon_material(GOLD, 3.0)
	fifty.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.add_child(fifty)
	# Floodlight towers on the diagonals, beams aimed at midfield.
	_flood_lights.clear()
	_flood_heads.clear()
	for k in 4:
		var a: float = TAU * (float(k) + 0.5) / 4.0
		var base := Vector3(cos(a) * (r + 7.0), 0.0, sin(a) * (r + 7.0))
		_build_floodlight(root, base, 24.0)
	_build_jumbotron(root, Vector3(0.0, 0.0, -(r + 6.0)))


func _build_goalpost(parent: Node3D, at: Vector3) -> void:
	var gp := Node3D.new()
	gp.name = "HoloGoalpost_%d" % parent.get_child_count()
	gp.position = at
	parent.add_child(gp)
	var mat: StandardMaterial3D = EnemyFX.neon_material(GOLD, 4.0)
	var holo: StandardMaterial3D = EnemyFX.neon_material(Color(CYAN.r, CYAN.g, CYAN.b, 0.35), 2.0, true)
	var post := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.16
	pm.bottom_radius = 0.2
	pm.height = 3.2
	post.mesh = pm
	post.position.y = 1.6
	post.material_override = mat
	gp.add_child(post)
	var bar := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.22, 0.22, 5.6)
	bar.mesh = bb
	bar.position.y = 3.2
	bar.material_override = mat
	gp.add_child(bar)
	for zs: float in [-1.0, 1.0]:
		var up := MeshInstance3D.new()
		var um := CylinderMesh.new()
		um.top_radius = 0.1
		um.bottom_radius = 0.12
		um.height = 7.0
		up.mesh = um
		up.position = Vector3(0.0, 3.2 + 3.5, zs * 2.8)
		up.material_override = mat
		gp.add_child(up)
	# Holo "uprights field" between the posts.
	var plane := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(5.6, 7.0)
	plane.mesh = qm
	plane.position.y = 6.7
	plane.rotation.y = PI * 0.5
	plane.material_override = holo
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.add_child(plane)


func _build_floodlight(parent: Node3D, base: Vector3, height: float) -> void:
	var tower := Node3D.new()
	tower.name = "FloodTower_%d" % parent.get_child_count()
	tower.position = base
	parent.add_child(tower)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.35
	pm.bottom_radius = 0.6
	pm.height = height
	pole.mesh = pm
	pole.position.y = height * 0.5
	pole.material_override = EnemyFX.hull_material(Color(0.1, 0.1, 0.12), 0.8, 0.35)
	tower.add_child(pole)
	var strip := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.12, height * 0.9, 0.12)
	strip.mesh = sm
	strip.position = Vector3(0.0, height * 0.5, 0.0)
	var to_c: Vector3 = (-base).normalized()
	strip.position += to_c * 0.62
	strip.material_override = EnemyFX.neon_material(CYAN, 3.5)
	tower.add_child(strip)
	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(4.2, 2.4, 0.5)
	head.mesh = hb
	head.position = Vector3(0.0, height + 0.8, 0.0)
	head.rotation.y = atan2(to_c.x, to_c.z)
	head.material_override = EnemyFX.neon_material(Color(1.0, 0.97, 0.85), 4.5)
	tower.add_child(head)
	_flood_heads.append(head)
	var head_world: Vector3 = base + Vector3(0.0, height + 0.8, 0.0)
	var aim: Vector3 = Vector3(0.0, 0.0, 0.0) - head_world
	var cone: Node3D = EnemyFX.make_spotlight_cone(aim.length() * 0.9, 12.0, Color(1.0, 0.96, 0.82))
	cone.name = "FloodBeam"
	cone.position = Vector3(0.0, height + 0.8, 0.0)
	tower.add_child(cone)
	cone.basis = Basis.looking_at(aim.normalized(), Vector3.UP)
	var sl: Node = cone.get_node_or_null("SpotLight")
	if sl is SpotLight3D:
		(sl as SpotLight3D).light_energy = 2.2
		_flood_lights.append(sl as SpotLight3D)


func _build_jumbotron(parent: Node3D, at: Vector3) -> void:
	_jumbo_root = Node3D.new()
	_jumbo_root.name = "Jumbotron"
	_jumbo_root.position = at
	parent.add_child(_jumbo_root)
	var hull: StandardMaterial3D = EnemyFX.hull_material(Color(0.06, 0.06, 0.07), 0.8, 0.35)
	for xs: float in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.8, 9.0, 0.8)
		leg.mesh = lm
		leg.position = Vector3(xs * 5.5, 4.5, -0.4)
		leg.material_override = hull
		_jumbo_root.add_child(leg)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(16.0, 9.0, 0.7)
	frame.mesh = fm
	frame.position = Vector3(0.0, 13.0, -0.45)
	frame.material_override = hull
	_jumbo_root.add_child(frame)
	var trim := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(16.4, 0.2, 0.2)
	trim.mesh = tm
	trim.position = Vector3(0.0, 17.6, 0.0)
	trim.material_override = EnemyFX.neon_material(GOLD, 4.0)
	_jumbo_root.add_child(trim)
	var trim2 := trim.duplicate() as MeshInstance3D
	trim2.position = Vector3(0.0, 8.4, 0.0)
	_jumbo_root.add_child(trim2)
	var panel: Node3D = EnemyFX.make_holo_panel(Vector2(15.0, 8.2), CYAN)
	panel.name = "Screen"
	panel.position = Vector3(0.0, 13.0, 0.0)
	_jumbo_root.add_child(panel)
	var title: Label3D = EnemyFX.make_neon_sign("ROSS-ADE  //  WARDEN-1869", GOLD, 0.9, false)
	title.name = "JumboTitle"
	title.position = Vector3(0.0, 18.4, 0.0)
	_jumbo_root.add_child(title)
	_jumbo_label = EnemyFX.make_neon_sign("BOILER UP", Color(1.0, 0.9, 0.5), 2.0, false)
	_jumbo_label.name = "JumboText"
	_jumbo_label.position = Vector3(0.0, 14.0, 0.06)
	_jumbo_label.width = 900.0
	_jumbo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_jumbo_root.add_child(_jumbo_label)
	_jumbo_sub = EnemyFX.make_neon_sign("Q1  JUGGERNAUT 100", CYAN, 1.0, false)
	_jumbo_sub.name = "JumboSub"
	_jumbo_sub.position = Vector3(0.0, 10.6, 0.06)
	_jumbo_root.add_child(_jumbo_sub)


# ==============================================================================
# Host AI
# ==============================================================================

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not is_net_authority() or is_dead:
		return
	var dt: float = minf(delta, 0.1) if is_finite(delta) else 0.0
	_tick_host_status(dt)
	_publish_aux()


func _tick_host_status(dt: float) -> void:
	if _emp_overload_t > 0.0:
		_emp_overload_t = maxf(0.0, _emp_overload_t - dt)
	if _emp_overload_cd > 0.0:
		_emp_overload_cd = maxf(0.0, _emp_overload_cd - dt)
	if _emp_decay_delay > 0.0:
		_emp_decay_delay = maxf(0.0, _emp_decay_delay - dt)
	elif _emp_meter > 0.0:
		_emp_meter = maxf(0.0, _emp_meter - EMP_METER_DECAY * dt)
	if not _enraged and fight_time >= ENRAGE_TIME_SEC:
		_enter_enrage()


func _publish_aux() -> void:
	var a: int = _atk & AUX_ATK_MASK
	if _enraged:
		a |= AUX_ENRAGE
	if _overdrive:
		a |= AUX_OVERDRIVE
	if _emp_overload_t > 0.0:
		a |= AUX_OVERLOAD
	if _atk == ATK_LASER_SWEEP or _atk == ATK_LASER_CHARGE:
		a |= (clampi(int(rad_to_deg(_laser_pitch) * 4.0), 0, 255) << AUX_PITCH_SHIFT)
	net_aux = a


func _cadence() -> float:
	var c: float = PHASE_CADENCE[clampi(net_phase, 1, 3) - 1]
	if _enraged:
		c *= ENRAGE_CADENCE
	return c


func _cd(key: StringName, base_sec: float) -> void:
	start_cooldown(key, base_sec / maxf(0.1, _cadence()))


func _windup(base_sec: float) -> float:
	return base_sec * (0.85 if _enraged else 1.0)


func get_effective_move_speed() -> float:
	var s: float = super.get_effective_move_speed()
	if _overdrive:
		s *= OVERDRIVE_SPEED
	if _enraged:
		s *= ENRAGE_SPEED
	return s


func _boss_tick(dt: float, target: Node3D) -> void:
	if _atk != ATK_NONE:
		_tick_attack(dt, target)
		return
	if target == null or not is_instance_valid(target):
		velocity.x = move_toward(velocity.x, 0.0, 12.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 12.0 * dt)
		return
	var my: Vector3 = sanitize_vec3(global_position)
	var tp: Vector3 = sanitize_vec3(target.global_position)
	var dist: float = Vector2(tp.x - my.x, tp.z - my.z).length()
	var p2: bool = net_phase >= 2
	if p2 and cooldown_ready(&"summon") and _adds_room() > 0:
		start_summon()
	elif _overdrive and cooldown_ready(&"vent") and dist <= VENT_RADIUS + 1.5:
		start_heat_vent()
	elif dist <= HAMMER_ENGAGE_RANGE and cooldown_ready(&"hammer"):
		start_hammer_slam()
	elif p2 and dist >= LASER_MIN_RANGE and dist <= LASER_MAX_RANGE and cooldown_ready(&"laser") and _has_target_los:
		start_eye_laser_sweep()
	elif p2 and dist >= MORTAR_MIN_RANGE and dist <= MORTAR_MAX_RANGE and cooldown_ready(&"mortar"):
		start_slag_mortar_barrage()
	elif dist >= CHARGE_MIN_RANGE and dist <= CHARGE_MAX_RANGE and cooldown_ready(&"charge"):
		start_bull_charge()
	else:
		_chase(dt, my, tp, dist)


func _chase(dt: float, my: Vector3, tp: Vector3, dist: float) -> void:
	safe_look_at_horizontal(tp, dt, 4.0)
	var stop: float = maxf(3.0, preferred_range * 0.72)
	var spd: float = get_effective_move_speed()
	if dist > stop:
		var dir: Vector3 = safe_direction_to(Vector3(my.x, 0.0, my.z), Vector3(tp.x, 0.0, tp.z))
		velocity.x = move_toward(velocity.x, dir.x * spd, 18.0 * dt)
		velocity.z = move_toward(velocity.z, dir.z * spd, 18.0 * dt)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 16.0 * dt)
		velocity.z = move_toward(velocity.z, 0.0, 16.0 * dt)


func _forward() -> Vector3:
	var f: Vector3 = -global_transform.basis.z
	f.y = 0.0
	return f.normalized() if f.length_squared() > 1e-6 else Vector3.FORWARD


func _face_target_now(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	var d: Vector3 = target.global_position - global_position
	d.y = 0.0
	if d.length_squared() > 1e-4:
		rotation.y = atan2(-d.x, -d.z)


func _begin(atk: int, dur: float, state: int) -> void:
	_atk = atk
	_atk_t = 0.0
	_atk_dur = dur
	set_ai_state(state)


func _end_attack() -> void:
	_atk = ATK_NONE
	_atk_t = 0.0
	set_ai_state(AIState.CHASE)


func _hammer_radius() -> float:
	return HAMMER_RADIUS_P3 if net_phase >= 3 else HAMMER_RADIUS


# ---- public attack starters (host; also used by tests) -------------------------------

func start_hammer_slam() -> void:
	if not is_net_authority() or is_dead:
		return
	_face_target_now(_current_target)
	var w: float = _windup(HAMMER_WINDUP_SEC)
	_hammer_center = global_position + _forward() * HAMMER_FORWARD_OFFSET
	_hammer_center.y = global_position.y
	_begin(ATK_HAMMER_WINDUP, w, AIState.TELEGRAPH)
	telegraph_circle(_hammer_center, _hammer_radius(), w, Color(1.0, 0.45, 0.05))
	net_sfx(&"sfx_pete_stomp", global_position + Vector3(0.0, 6.0, 0.0), -4.0)
	_cd(&"hammer", HAMMER_COOLDOWN_SEC)
	try_taunt(&"attack", 0.3, &"boss_gridiron")


func start_bull_charge() -> void:
	if not is_net_authority() or is_dead:
		return
	_face_target_now(_current_target)
	_charge_dir = _forward()
	_charge_hit.clear()
	var w: float = _windup(CHARGE_WINDUP_SEC)
	_begin(ATK_CHARGE_WINDUP, w, AIState.TELEGRAPH)
	var lane_len: float = CHARGE_SPEED * CHARGE_MAX_SEC * 0.75
	if _current_target != null and is_instance_valid(_current_target):
		lane_len = clampf(global_position.distance_to(_current_target.global_position) + 6.0, 10.0, CHARGE_SPEED * CHARGE_MAX_SEC)
	var a: Vector3 = global_position + Vector3(0.0, 0.25, 0.0)
	telegraph_line(a, a + _charge_dir * lane_len, w + 0.25, Color(1.0, 0.12, 0.05), CHARGE_LANE_VIS_WIDTH)
	net_fx(&"gj_steam", _stack_pos(), Vector3.ZERO, 1.0)
	_cd(&"charge", CHARGE_COOLDOWN_SEC)
	try_taunt(&"attack", 0.45, &"boss_gridiron")


func start_slag_mortar_barrage() -> void:
	if not is_net_authority() or is_dead:
		return
	_mortar_total = (4 if net_phase >= 3 else 3) + (1 if _enraged else 0)
	_mortar_left = _mortar_total
	_mortar_next = _windup(MORTAR_VENT_SEC)
	_mortar_target = _current_target.global_position if (_current_target != null and is_instance_valid(_current_target)) else global_position + _forward() * 15.0
	_begin(ATK_MORTAR, _mortar_next + MORTAR_SHELL_INTERVAL * float(_mortar_total) + MORTAR_RECOVER_SEC, AIState.SPECIAL)
	net_fx(&"gj_steam", _stack_pos(), Vector3.ZERO, 2.0)
	_cd(&"mortar", MORTAR_COOLDOWN_SEC)
	try_taunt(&"attack", 0.4, &"boss_gridiron")


func start_eye_laser_sweep() -> void:
	if not is_net_authority() or is_dead:
		return
	_face_target_now(_current_target)
	_laser_yaw0 = rotation.y
	_laser_sign = 1.0 if randf() < 0.5 else -1.0
	var eye: Vector3 = get_eye_position()
	_laser_aim_pitch(eye)
	rotation.y = _laser_yaw0 - _laser_sign * deg_to_rad(LASER_HALF_ARC_DEG)
	var w: float = _windup(LASER_CHARGE_SEC)
	_begin(ATK_LASER_CHARGE, w, AIState.TELEGRAPH)
	telegraph_line(eye, eye + _laser_dir() * LASER_RANGE, w, LASER_COLOR, 0.08)
	net_sfx(&"lorentz_railgun", eye, -6.0)
	_cd(&"laser", LASER_COOLDOWN_SEC)
	try_taunt(&"attack", 0.4, &"boss_gridiron")


func start_summon() -> void:
	if not is_net_authority() or is_dead:
		return
	_summoned = false
	_begin(ATK_SUMMON, SUMMON_SEC, AIState.SPECIAL)
	_cd(&"summon", SUMMON_COOLDOWN_SEC)
	net_sfx(&"train_horn", global_position + Vector3(0.0, 3.0, 0.0), -3.0)
	net_fx_reliable(&"gj_pa", global_position, Vector3.ZERO, 6.0, &"line")


func start_heat_vent() -> void:
	if not is_net_authority() or is_dead:
		return
	_vent_center = global_position
	var w: float = _windup(VENT_WINDUP_SEC)
	_begin(ATK_VENT, w + 0.35, AIState.TELEGRAPH)
	telegraph_circle(_vent_center, VENT_RADIUS, w, CRIMSON)
	_cd(&"vent", VENT_COOLDOWN_SEC)


## Pitch the (now ~7 m high) eye beam so it crosses the aimed player's mid-body at their range. Uses the
## current target if it is a player, else the nearest target player (adds must not steer the beam).
func _laser_aim_pitch(eye: Vector3) -> void:
	var tgt: Node3D = null
	var players: Array = get_target_players()
	if _current_target != null and is_instance_valid(_current_target) and players.has(_current_target):
		tgt = _current_target
	else:
		var best: float = INF
		for p: Node3D in players:
			var dd: float = eye.distance_squared_to(p.global_position)
			if dd < best:
				best = dd
				tgt = p
	var d: float = 18.0
	var ty: float = global_position.y + 0.9
	if tgt != null:
		d = clampf(Vector2(tgt.global_position.x - eye.x, tgt.global_position.z - eye.z).length(), 6.0, LASER_RANGE)
		ty = tgt.global_position.y + 0.9
	_laser_pitch = clampf(atan2(eye.y - ty, d), 0.0, deg_to_rad(60.0))


func _laser_dir() -> Vector3:
	var f: Vector3 = _forward()
	return (f * cos(_laser_pitch) + Vector3.DOWN * sin(_laser_pitch)).normalized()


func _tick_attack(dt: float, target: Node3D) -> void:
	_atk_t += dt
	match _atk:
		ATK_HAMMER_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
			if _atk_t >= _atk_dur:
				_do_hammer_impact()
				_begin(ATK_HAMMER_SLAM, HAMMER_ACTIVE_SEC + HAMMER_RECOVER_SEC, AIState.ATTACK)
		ATK_HAMMER_SLAM:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
			if _atk_t >= _atk_dur:
				_end_attack()
		ATK_CHARGE_WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
			if _atk_t >= _atk_dur:
				_begin(ATK_CHARGING, CHARGE_MAX_SEC, AIState.ATTACK)
				net_sfx(&"sfx_pete_stomp", global_position, 0.5)
		ATK_CHARGING:
			_tick_charge(dt, target)
		ATK_CHARGE_RECOVER, ATK_RECOVER:
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 22.0 * dt)
			if _atk_t >= _atk_dur:
				_end_attack()
		ATK_MORTAR:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
			if target != null and is_instance_valid(target):
				safe_look_at_horizontal(target.global_position, dt, 3.0)
				_mortar_target = target.global_position
			while _mortar_left > 0 and _atk_t >= _mortar_next:
				_fire_mortar_shell(_mortar_total - _mortar_left)
				_mortar_left -= 1
				_mortar_next += MORTAR_SHELL_INTERVAL
			if _atk_t >= _atk_dur:
				_end_attack()
		ATK_LASER_CHARGE:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
			if _atk_t >= _atk_dur:
				_laser_next_tick = 0.0
				_laser_hit_cd.clear()
				_laser_aim_pitch(get_eye_position())
				_begin(ATK_LASER_SWEEP, LASER_SWEEP_SEC_P3 if net_phase >= 3 else LASER_SWEEP_SEC, AIState.ATTACK)
		ATK_LASER_SWEEP:
			velocity.x = move_toward(velocity.x, 0.0, 24.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 24.0 * dt)
			var k: float = clampf(_atk_t / maxf(0.01, _atk_dur), 0.0, 1.0)
			rotation.y = _laser_yaw0 + _laser_sign * lerpf(-1.0, 1.0, k) * deg_to_rad(LASER_HALF_ARC_DEG)
			_tick_laser_hits()
			if _atk_t >= _atk_dur:
				_begin(ATK_RECOVER, 0.4, AIState.ATTACK)
		ATK_SUMMON:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
			if not _summoned and _atk_t >= SUMMON_SEC * 0.5:
				_summoned = true
				_do_summon()
			if _atk_t >= _atk_dur:
				_end_attack()
		ATK_VENT:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * dt)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * dt)
			if _atk_t >= _atk_dur - 0.35 and _atk_t - dt < _atk_dur - 0.35:
				damage_players_in_radius(_vent_center + Vector3(0.0, 0.5, 0.0), VENT_RADIUS, VENT_DAMAGE, &"thermite", 0.6)
				net_fx(&"gj_shock", _vent_center, Vector3(CRIMSON.r, CRIMSON.g, CRIMSON.b), VENT_RADIUS)
				net_fx(&"gj_steam", _stack_pos(), Vector3.ZERO, 3.0)
				net_sfx(&"thermite_blast", _vent_center, -3.0)
			if _atk_t >= _atk_dur:
				_end_attack()
		_:
			_end_attack()


## Continuous beam (clients draw it from net_aux): per-frame segment test, each player hit at most every
## LASER_TICK_SEC. Static world geometry (cover) blocks the beam.
func _tick_laser_hits() -> void:
	var eye: Vector3 = get_eye_position()
	var end: Vector3 = eye + _laser_dir() * LASER_RANGE
	if is_inside_tree():
		var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(eye, end, PhysicsLayersScript.WORLD_STATIC, [get_rid()])
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				end = hit["position"]
	for p: Node3D in get_target_players():
		var id: int = p.get_instance_id()
		if float(_laser_hit_cd.get(id, -1.0)) > _atk_t:
			continue
		# Beam vs the player's body axis (feet..head), so a beam at shin or head height still connects.
		var foot: Vector3 = p.global_position + Vector3(0.0, 0.15, 0.0)
		var head: Vector3 = p.global_position + Vector3(0.0, 1.75, 0.0)
		var pair: PackedVector3Array = Geometry3D.get_closest_points_between_segments(eye, end, foot, head)
		if pair.size() < 2:
			continue
		var cp: Vector3 = pair[0]

		if cp.distance_to(pair[1]) <= LASER_HIT_RADIUS:
			_laser_hit_cd[id] = _atk_t + LASER_TICK_SEC
			damage_player(p, LASER_TICK_DAMAGE, &"plasma", cp)
			if _atk_t >= _laser_next_tick:
				_laser_next_tick = _atk_t + 0.5
				net_fx(&"gj_shock", cp - Vector3(0.0, 0.9, 0.0), Vector3(LASER_COLOR.r, LASER_COLOR.g, LASER_COLOR.b), 1.2)


func _do_hammer_impact() -> void:
	var r: float = _hammer_radius()
	var dmg: float = HAMMER_DAMAGE_P3 if net_phase >= 3 else HAMMER_DAMAGE
	for p: Node3D in get_target_players():
		var pp: Vector3 = p.global_position
		var flat: Vector2 = Vector2(pp.x - _hammer_center.x, pp.z - _hammer_center.z)
		if flat.length() > r:
			continue
		if pp.y - _hammer_center.y > HAMMER_JUMP_CLEARANCE_M:
			continue   # jumped the shockwave
		var k: float = lerpf(1.0, 0.5, clampf(flat.length() / r, 0.0, 1.0))
		damage_player(p, dmg * k, &"thermite", pp + Vector3(0.0, 0.9, 0.0))
		var out: Vector3 = Vector3(flat.x, 0.0, flat.y).normalized() if flat.length() > 0.05 else _forward()
		push_player(p, out * 10.0 + Vector3.UP * 5.0)
	net_fx(&"gj_shock", _hammer_center, Vector3(1.0, 0.45, 0.05), r)
	net_sfx(&"sfx_pete_stomp", _hammer_center, 1.0)
	net_sfx(&"thermite_blast", _hammer_center, -1.5)


func _tick_charge(_dt: float, _target: Node3D) -> void:
	# No steering: the charge runs exactly down the telegraphed lane (fair, dodgeable sideways).
	var spd: float = CHARGE_SPEED * get_status_speed_mult() * (ENRAGE_SPEED if _enraged else 1.0)
	if is_brittle_frozen():
		spd *= clampf(brittle_frozen_speed_scale, 0.0, 1.0)
	velocity.x = _charge_dir.x * spd
	velocity.z = _charge_dir.z * spd
	rotation.y = atan2(-_charge_dir.x, -_charge_dir.z)
	for p: Node3D in get_target_players():
		var id: int = p.get_instance_id()
		if _charge_hit.has(id):
			continue
		var d: Vector3 = p.global_position - global_position
		d.y = 0.0
		if d.length() <= CHARGE_RAM_RADIUS + 0.6:
			_charge_hit[id] = true
			damage_player(p, CHARGE_DAMAGE, &"kinetic", p.global_position + Vector3(0.0, 0.9, 0.0))
			var side: Vector3 = _charge_dir.cross(Vector3.UP) * (1.0 if _charge_dir.cross(Vector3.UP).dot(d) >= 0.0 else -1.0)
			push_player(p, (_charge_dir + side * 0.5).normalized() * CHARGE_KNOCKBACK + Vector3.UP * 4.5)
			net_sfx(&"sfx_pete_stomp", p.global_position, 0.0)
			try_taunt(&"attack", 0.6, &"boss_gridiron")
	var hit_wall: bool = false
	if _atk_t > 0.15:
		for i in get_slide_collision_count():
			var col: KinematicCollision3D = get_slide_collision(i)
			var other: Object = col.get_collider() if col != null else null
			if other is StaticBody3D and absf(col.get_normal().y) < 0.5:
				hit_wall = true
				break
	if hit_wall or _atk_t >= _atk_dur:
		if hit_wall:
			net_fx(&"gj_shock", global_position, Vector3(1.0, 0.7, 0.2), 3.5)
			net_sfx(&"sfx_pete_stomp", global_position, 1.0)
		velocity.x *= 0.3
		velocity.z *= 0.3
		_begin(ATK_CHARGE_RECOVER, CHARGE_RECOVER_SEC, AIState.ATTACK)


func _fire_mortar_shell(index: int) -> void:
	var from: Vector3 = _stack_pos()
	var stacks: Node3D = get_socket(&"Socket_Exhaust")
	if stacks != null and stacks.is_inside_tree():
		from = stacks.global_position
	var to: Vector3 = _mortar_target
	if index > 0:
		var a: float = TAU * float(index - 1) / float(maxi(1, _mortar_total - 1)) + randf() * 0.6
		to += Vector3(cos(a), 0.0, sin(a)) * MORTAR_SPREAD
	var flat: float = Vector2(to.x - from.x, to.z - from.z).length()
	var t: float = clampf(flat / 16.0, 0.75, 1.85)
	var vel: Vector3 = EnemyProjectilesScript.ballistic_velocity(from, to, MORTAR_GRAVITY, t)
	fire_projectile(from, vel, MORTAR_DAMAGE, {
		"gravity": MORTAR_GRAVITY, "radius": MORTAR_AOE, "life": t + 1.5, "color": SLAG_COLOR,
		"size": 1.6, "kind": &"shell", "dmg_type": &"thermite", "telegraph": true,
	})
	net_sfx(&"thermite_blast", from, -8.0)


func _adds_room() -> int:
	var svc: Node = get_enemy_service()
	if svc == null:
		return 0
	var alive: int = int(svc.call(&"alive_count", &"delivery_bot")) if svc.has_method(&"alive_count") else 0
	return maxi(0, SUMMON_MAX_ALIVE - alive)


func _do_summon() -> void:
	var got: Array = spawn_adds(&"delivery_bot", SUMMON_BATCH, SUMMON_RADIUS)
	_adds_spawned_total += got.size()
	net_fx(&"gj_shock", global_position, Vector3(CYAN.r, CYAN.g, CYAN.b), 4.0)


func _enter_enrage() -> void:
	if _enraged:
		return
	_enraged = true
	_publish_aux()
	net_fx_reliable(&"gj_enrage", global_position)
	net_sfx(&"train_horn", global_position + Vector3(0.0, 3.0, 0.0), 2.0)


# ==============================================================================
# Status: unstaggerable except BRITTLE / EMP OVERLOAD
# ==============================================================================

func apply_stagger(duration_sec: float, _bypass_immunity: bool = false) -> bool:
	if is_brittle_frozen() or is_emp_overloaded():
		var ok: bool = super.apply_stagger(duration_sec, true)
		if ok:
			_cancel_attack()
		return ok
	return false


## Host: abort the current attack (stagger / overload). The next attack re-telegraphs from scratch.
## Already-broadcast telegraph decals have no cancel API; they are short and expire on their own.
func _cancel_attack() -> void:
	if _atk == ATK_NONE:
		return
	_atk = ATK_NONE
	_atk_t = 0.0
	_mortar_left = 0
	_laser_beam_hide()
	velocity.x *= 0.2
	velocity.z *= 0.2
	_publish_aux()


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	if is_dead:
		return
	var dur: float = duration_sec if (is_finite(duration_sec) and duration_sec > 0.0) else 0.0
	var dmg: float = damage if (is_finite(damage) and damage > 0.0) else 0.0
	if dmg > 0.0:
		apply_damage(dmg, sanitize_vec3(global_position) if is_inside_tree() else Vector3.ZERO, source, &"emp", false)
	if is_dead or _emp_overload_t > 0.0 or _emp_overload_cd > 0.0:
		return
	if dmg >= 80.0 or dur >= 3.0:
		apply_emp_overload(clampf(dur + 1.5, EMP_OVERLOAD_MIN, EMP_OVERLOAD_MAX), source)
		return
	_emp_meter += dmg + dur * 25.0
	_emp_decay_delay = EMP_METER_DECAY_DELAY
	if _emp_meter >= EMP_METER_MAX:
		apply_emp_overload(clampf(dur + 3.5, EMP_OVERLOAD_MIN, EMP_OVERLOAD_MAX), source)


## Host: force an EMP overload (stun + stagger window). Returns false while on post-overload cooldown.
func apply_emp_overload(duration_sec: float = 4.0, source: Node = null) -> bool:
	if is_dead or not is_net_authority():
		return false
	if _emp_overload_t > 0.0 or _emp_overload_cd > 0.0:
		return false
	var dur: float = clampf(duration_sec if is_finite(duration_sec) else 4.0, 0.5, 8.0)
	_emp_meter = 0.0
	_emp_overload_t = dur
	_emp_overload_cd = dur + EMP_OVERLOAD_POST_CD
	emp_stun_timer = maxf(emp_stun_timer, dur)
	super.apply_stagger(dur, true)
	_cancel_attack()
	_publish_aux()
	_on_emp_stunned(dur, source)
	net_fx(&"gj_overload", global_position + Vector3(0.0, 5.2, 0.0), Vector3.ZERO, dur)
	net_sfx(&"emp_blast", global_position + Vector3(0.0, 5.2, 0.0), 1.0)
	net_fx_reliable(&"gj_pa", global_position, Vector3.ZERO, 0.0, &"overload")
	return true


func is_emp_overloaded() -> bool:
	if is_net_authority():
		return _emp_overload_t > 0.0
	return (net_aux & AUX_OVERLOAD) != 0


func get_emp_meter() -> float:
	return _emp_meter


func _on_brittle_shatter() -> void:
	super._on_brittle_shatter()
	super.apply_stagger(BRITTLE_SHATTER_STAGGER, true)
	_atk = ATK_NONE


func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	if hack_id == SchemasScript.HACK_OPTIC_BLIND or hack_id == SchemasScript.HACK_IFF_FRENZY:
		var p: Dictionary = params.duplicate()
		var cap: float = OPTIC_BLIND_CAP if hack_id == SchemasScript.HACK_OPTIC_BLIND else IFF_FRENZY_CAP
		var dflt: float = OPTIC_BLIND_DURATION_SEC if hack_id == SchemasScript.HACK_OPTIC_BLIND else IFF_FRENZY_DURATION_SEC
		p["duration_sec"] = minf(_safe_param_float(params, "duration_sec", dflt, 0.1), cap)
		return super.apply_quickhack(hack_id, source, p)
	return super.apply_quickhack(hack_id, source, params)


func is_enraged() -> bool:
	return _enraged or (net_aux & AUX_ENRAGE) != 0


func is_overdrive_active() -> bool:
	return _overdrive or (net_aux & AUX_OVERDRIVE) != 0


func get_attack_state() -> int:
	return (_atk if is_net_authority() else (net_aux & AUX_ATK_MASK))


func get_adds_spawned_total() -> int:
	return _adds_spawned_total


# ==============================================================================
# Phases / death / events
# ==============================================================================

func _on_phase_entered(phase: int) -> void:
	match phase:
		2:
			if is_net_authority():
				start_cooldown(&"summon", 0.0)
				start_cooldown(&"laser", 1.5)
				start_cooldown(&"mortar", 3.0)
				net_fx_reliable(&"gj_pa", global_position, Vector3.ZERO, 0.0, &"phase2")
				net_fx(&"gj_steam", _stack_pos(), Vector3.ZERO, 3.0)
			_jumbo_flash("SECOND HALF", 3.0)
		3:
			_overdrive = true
			_apply_overdrive_visual()
			if is_net_authority():
				start_cooldown(&"vent", 1.0)
				net_fx_reliable(&"gj_pa", global_position, Vector3.ZERO, 0.0, &"overdrive")
				net_fx(&"gj_shock", global_position, Vector3(CRIMSON.r, CRIMSON.g, CRIMSON.b), 6.0)
				net_sfx(&"thermite_blast", global_position, 0.0)
				_publish_aux()
			_jumbo_flash("THERMAL OVERDRIVE", 3.5)


func _boss_on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_atk = ATK_NONE
	_laser_beam_hide()


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	_laser_beam_hide()
	_jumbo_flash("FINAL: BOILERS WIN", 999.0)
	_pa_local(PA_FINAL)


func _on_player_downed(peer_id: int) -> void:
	if is_dead or not is_inside_tree():
		return
	_jumbo_flash("IU FAN CAM", JUMBO_FLASH_SEC)
	_pa_local(PA_FAN_CAM[absi(peer_id) % PA_FAN_CAM.size()])
	if is_net_authority():
		try_taunt(&"player_down", 1.0, &"boss_gridiron")


func get_jumbotron_text() -> String:
	return _jumbo_label.text if _jumbo_label != null and is_instance_valid(_jumbo_label) else ""


func _jumbo_flash(text: String, sec: float) -> void:
	_jumbo_override_text = text
	_jumbo_override_t = sec
	if _jumbo_label != null and is_instance_valid(_jumbo_label):
		_jumbo_label.text = text


## Local subtitle line from the stadium PA (every peer calls this itself; not networked).
func _pa_local(line: String) -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"bark"):
		bus.emit_signal(&"bark", &"aurelius_pa", &"boss_gridiron_pa", line, global_position + Vector3(0.0, 8.5, 0.0) if is_inside_tree() else Vector3.ZERO)


func _play_bark_local(pool: StringName, pos: Vector3) -> void:
	if pool != &"boss_gridiron":
		super._play_bark_local(pool, pos)
		return
	var ad: Node = _audio_director()
	if ad != null and ad.has_method(&"bark"):
		var txt: Variant = ad.call(&"bark", pool, &"aurelius_pa", pos, {})
		if txt is String and not (txt as String).is_empty():
			return
	_pa_local(PA_LINES[randi() % PA_LINES.size()])


# ==============================================================================
# FX (every peer)
# ==============================================================================

func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"gj_shock":
			_spawn_shock(a, Color(b.x, b.y, b.z) if b != Vector3.ZERO else Color(1.0, 0.45, 0.05), f)
		&"gj_steam":
			_spawn_steam(a, f)
		&"gj_overload":
			_spawn_sparks(a)
		&"gj_enrage":
			_jumbo_flash("TWO-MINUTE WARNING", 6.0)
			_pa_local(PA_ENRAGE)
			_set_flood_red(true)
		&"gj_pa":
			match s:
				&"phase2":
					_pa_local(PA_PHASE2)
				&"overdrive":
					_pa_local(PA_OVERDRIVE)
				&"overload":
					_pa_local(PA_OVERLOAD)
					_jumbo_flash("FUMBLE!", 3.0)
				_:
					_pa_local(PA_LINES[clampi(int(f), 0, PA_LINES.size() - 1)])
		_:
			super._play_fx(kind, a, b, f, s)


func _fx_parent() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	return tree.current_scene if tree.current_scene != null else tree.root


func _spawn_shock(at: Vector3, color: Color, radius: float) -> void:
	var parent: Node = _fx_parent()
	if parent == null:
		return
	var ring: MeshInstance3D = EnemyFX.make_shock_ring(color, 0.12)
	parent.add_child(ring)
	ring.global_position = at + Vector3(0.0, 0.08, 0.0)
	var r: float = maxf(0.5, radius)
	ring.scale = Vector3.ONE * r * 0.2
	var tw: Tween = ring.create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * r, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ring.queue_free)
	if not EnemyFX.is_headless():
		var puff: GeometryInstance3D = EnemyFX.make_smoke_puff(10, r * 0.3, 1.8)
		parent.add_child(puff)
		puff.global_position = at
		get_tree().create_timer(2.5).timeout.connect(puff.queue_free)


func _spawn_steam(at: Vector3, k: float) -> void:
	if EnemyFX.is_headless():
		return
	var parent: Node = _fx_parent()
	if parent == null:
		return
	var puff: GeometryInstance3D = EnemyFX.make_smoke_puff(8 + int(k * 4.0), 0.6 + k * 0.3, 1.6)
	parent.add_child(puff)
	puff.global_position = at
	get_tree().create_timer(2.2).timeout.connect(puff.queue_free)


func _spawn_sparks(at: Vector3) -> void:
	if EnemyFX.is_headless():
		return
	var parent: Node = _fx_parent()
	if parent == null:
		return
	var sp: GeometryInstance3D = EnemyFX.make_spark_burst(28, Color(0.5, 0.85, 1.0), 10.0)
	parent.add_child(sp)
	sp.global_position = at
	get_tree().create_timer(2.0).timeout.connect(sp.queue_free)


# ==============================================================================
# Animation (every peer; driven by ai_state / net_phase / net_aux)
# ==============================================================================

func _boss_visual_tick(dt: float) -> void:
	if is_dead:
		return
	var aux: int = net_aux
	var atk: int = aux & AUX_ATK_MASK
	var overloaded: bool = (aux & AUX_OVERLOAD) != 0
	var stunned: bool = overloaded or ai_state == AIState.STUNNED
	if (aux & AUX_OVERDRIVE) != 0 and not _overdrive_visual:
		_apply_overdrive_visual()
	if (aux & AUX_ENRAGE) != 0 and not _flood_red:
		_set_flood_red(true)
	var k: float = clampf(dt * 10.0, 0.0, 1.0)
	# Walk cycle
	var hv: float = Vector2(velocity.x, velocity.z).length()
	_walk_t += dt * (2.0 + hv * 0.9)
	var walk_amp: float = clampf(hv / 7.0, 0.0, 1.0) * (0.25 if atk == ATK_CHARGING else 0.45)
	if _leg_l != null:
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, _leg_l_base.x + sin(_walk_t) * walk_amp, k)
	if _leg_r != null:
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, _leg_r_base.x - sin(_walk_t) * walk_amp, k)
	# Hammer arm
	var arm_target: float = _arm_r_base.x + sin(_walk_t * 0.5) * 0.12
	var arm_l_target: float = _arm_l_base.x - sin(_walk_t) * walk_amp * 0.5
	var lean: float = 0.0
	match atk:
		ATK_HAMMER_WINDUP:
			arm_target = _arm_r_base.x + 2.1
			arm_l_target = _arm_l_base.x + 0.6
			lean = 0.08
		ATK_HAMMER_SLAM:
			arm_target = _arm_r_base.x - 0.55
			lean = -0.18
		ATK_CHARGE_WINDUP:
			arm_target = _arm_r_base.x - 0.3
			arm_l_target = _arm_l_base.x - 0.3
			lean = -0.12
		ATK_CHARGING:
			arm_target = _arm_r_base.x - 0.9
			arm_l_target = _arm_l_base.x - 0.9
			lean = -0.28
		ATK_MORTAR, ATK_VENT:
			lean = 0.1
			arm_target = _arm_r_base.x + 0.4
			arm_l_target = _arm_l_base.x + 0.4
		ATK_SUMMON:
			arm_target = _arm_r_base.x + 2.4
			arm_l_target = _arm_l_base.x + 2.4
			lean = 0.12
	if stunned:
		arm_target = _arm_r_base.x - 0.7
		arm_l_target = _arm_l_base.x - 0.7
		lean = 0.16
	var arm_k: float = clampf(dt * (22.0 if atk == ATK_HAMMER_SLAM else 9.0), 0.0, 1.0)
	if _arm_r != null:
		_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_target, arm_k)
	if _arm_l != null:
		_arm_l.rotation.x = lerpf(_arm_l.rotation.x, arm_l_target, arm_k)
	if visual_root != null and is_instance_valid(visual_root):
		visual_root.rotation.x = lerpf(visual_root.rotation.x, lean, k)
	# Glows
	var t: float = _boss_time
	_gj_tick_flair(dt, t, hv, atk)
	if _eye_glow_mat != null:
		var e: float = 5.0
		if atk == ATK_LASER_CHARGE:
			e = 9.0 + sin(t * 40.0) * 3.0
		elif atk == ATK_LASER_SWEEP:
			e = 12.0
		if overloaded:
			e = 1.0 if sin(t * 31.0) > 0.0 else 7.0
		_eye_glow_mat.emission_energy_multiplier = e
	if _stack_glow_mat != null:
		var s: float = 4.0 + (4.0 if atk == ATK_MORTAR or atk == ATK_VENT else 0.0) + sin(t * 6.0) * 0.8
		_stack_glow_mat.emission_energy_multiplier = s
	if _reactor_mat != null:
		_reactor_mat.emission_energy_multiplier = (6.0 if _overdrive_visual else 3.5) + sin(t * (9.0 if _overdrive_visual else 3.0)) * 1.2
	# Eye laser beam
	if atk == ATK_LASER_SWEEP and not stunned:
		_laser_beam_update(float((aux >> AUX_PITCH_SHIFT) & 0xFF) / 4.0)
	else:
		_laser_beam_hide()
	# Overdrive steam (local cosmetic)
	if _overdrive_visual:
		_steam_t -= dt
		if _steam_t <= 0.0:
			_steam_t = 0.6
			_spawn_steam(_stack_pos(), 0.5)
	_tick_jumbotron(dt)


func _laser_beam_update(pitch_deg: float) -> void:
	if _laser_beam == null or not is_instance_valid(_laser_beam):
		return
	var eye: Node3D = get_socket(&"Socket_Eye")
	var lp: Vector3 = Vector3(0.0, 3.6, -0.4) * GJ_SCALE
	if eye != null and eye.is_inside_tree() and is_inside_tree():
		lp = to_local(eye.global_position)
	_laser_beam.position = lp
	_laser_beam.rotation = Vector3(-deg_to_rad(pitch_deg), 0.0, 0.0)
	_laser_beam.scale = Vector3(1.0, 1.0, LASER_RANGE)
	_laser_beam.visible = true


## Idle life: breathing bob + sway, sweeping shoulder floodlights, visor scan, leg pistons, stack steam.
## Throttled to ~4 Hz beyond 150 m from the camera; no allocations except the occasional steam puff.
func _gj_tick_flair(dt: float, t: float, hv: float, atk: int) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var far: bool = cam != null and cam.global_position.distance_squared_to(global_position) > 22500.0
	if far:
		_gj_far_acc += dt
		if _gj_far_acc < 0.25:
			return
		_gj_far_acc = 0.0
	var breath: float = sin(t * 1.4)
	if visual_root != null and is_instance_valid(visual_root):
		visual_root.position.y = _vr_base_y + breath * 0.05 * GJ_SCALE * (0.4 if hv > 1.0 else 1.0)
		visual_root.rotation.z = sin(t * 0.7) * 0.014
	var fast: bool = atk == ATK_LASER_CHARGE or atk == ATK_CHARGE_WINDUP or atk == ATK_CHARGING
	for i in _flood_pivots.size():
		var s: float = -1.0 if i == 0 else 1.0
		_flood_pivots[i].rotation.y = sin(t * (2.6 if fast else 0.6) + s * 1.3) * 0.55
		if i < _flood_tilts.size():
			_flood_tilts[i].rotation.x = -0.22 + sin(t * 0.9 + s) * 0.1
	if _visor_scan != null:
		_visor_scan.position.x = sin(t * (7.0 if atk == ATK_LASER_CHARGE else 2.2)) * 0.27
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = (6.5 if _overdrive_visual else 4.5) + sin(t * (5.5 if _overdrive_visual else 2.4)) * 2.5
	for j in _piston_rods.size():
		var leg: Node3D = _leg_l if j == 0 else _leg_r
		var bend: float = leg.rotation.x if leg != null else 0.0
		_piston_rods[j].position.y = -0.92 + clampf(bend, -0.6, 0.6) * 0.2 + breath * 0.015
	if far:
		return
	_idle_steam_t -= dt
	if _idle_steam_t <= 0.0:
		_idle_steam_t = 1.4 if not _overdrive_visual else 0.7
		_idle_steam_side = -_idle_steam_side
		var sp: Vector3 = global_transform * Vector3(0.3 * GJ_SCALE * _idle_steam_side, STACK_LOCAL.y, STACK_LOCAL.z) if is_inside_tree() else global_position
		_spawn_steam(sp, 0.4)


func _laser_beam_hide() -> void:
	if _laser_beam != null and is_instance_valid(_laser_beam):
		_laser_beam.visible = false


func _apply_overdrive_visual() -> void:
	_overdrive_visual = true
	if _reactor_mat != null:
		_reactor_mat.albedo_color = CRIMSON
		_reactor_mat.emission = CRIMSON
	if _stripe_mat != null:
		_stripe_mat.albedo_color = Color(1.0, 0.3, 0.08)
		_stripe_mat.emission = Color(1.0, 0.3, 0.08)
	if _stack_glow_mat != null:
		_stack_glow_mat.emission = CRIMSON
		_stack_glow_mat.albedo_color = CRIMSON
	if _core_mat != null:
		_core_mat.emission = CRIMSON
		_core_mat.albedo_color = CRIMSON


func _set_flood_red(on: bool) -> void:
	_flood_red = on
	var c: Color = Color(1.0, 0.18, 0.12) if on else Color(1.0, 0.96, 0.82)
	for sl: SpotLight3D in _flood_lights:
		if is_instance_valid(sl):
			sl.light_color = c
	for h: MeshInstance3D in _flood_heads:
		if is_instance_valid(h):
			h.material_override = EnemyFX.neon_material(c, 4.5)
	if _flood_face_mat != null:
		_flood_face_mat.albedo_color = c
		_flood_face_mat.emission = c
	for sl2: SpotLight3D in _sh_spots:
		if is_instance_valid(sl2):
			sl2.light_color = c


func _tick_jumbotron(dt: float) -> void:
	if _jumbo_label == null or not is_instance_valid(_jumbo_label):
		return
	if _jumbo_override_t > 0.0:
		_jumbo_override_t -= dt
		if _jumbo_label.text != _jumbo_override_text:
			_jumbo_label.text = _jumbo_override_text
	else:
		var main: String = "TWO-MINUTE WARNING" if is_enraged() else "BOILER UP"
		if _jumbo_label.text != main:
			_jumbo_label.text = main
	if _jumbo_sub != null and is_instance_valid(_jumbo_sub):
		var pct: int = int(ceil(get_hp_ratio() * 100.0))
		var sub: String = "Q%d   JUGGERNAUT %d%%" % [clampi(net_phase + (1 if is_enraged() else 0), 1, 4), pct]
		if _jumbo_sub.text != sub:
			_jumbo_sub.text = sub


# ==============================================================================
# Debug / showcase
# ==============================================================================

func debug_showcase() -> void:
	super.debug_showcase()
	var f: Vector3 = _forward()
	match clampi(net_phase, 1, 3):
		1:
			_atk = ATK_HAMMER_WINDUP
			_hammer_center = global_position + f * HAMMER_FORWARD_OFFSET
			telegraph_circle(_hammer_center, _hammer_radius(), 60.0, Color(1.0, 0.45, 0.05))
			var a: Vector3 = global_position + Vector3(0.0, 0.25, 0.0)
			telegraph_line(a + f.rotated(Vector3.UP, 0.9) * 3.0, a + f.rotated(Vector3.UP, 0.9) * 26.0, 60.0, Color(1.0, 0.12, 0.05), CHARGE_LANE_VIS_WIDTH)
		2:
			_atk = ATK_LASER_SWEEP
			_laser_pitch = deg_to_rad(9.0)
			for i in 3:
				var c: Vector3 = global_position + f.rotated(Vector3.UP, -0.6 + 0.6 * float(i)) * (14.0 + 3.0 * float(i))
				telegraph_circle(c, MORTAR_AOE, 60.0, Color(1.0, 0.12, 0.08))
		3:
			_atk = ATK_HAMMER_WINDUP
			telegraph_circle(global_position, VENT_RADIUS, 60.0, CRIMSON)
			_hammer_center = global_position + f * HAMMER_FORWARD_OFFSET
			telegraph_circle(_hammer_center, _hammer_radius(), 60.0, Color(1.0, 0.45, 0.05))
	_publish_aux()
	for i in 40:
		_boss_visual_tick(0.05)
	_jumbo_flash("IU FAN CAM", 999.0)
	if _jumbo_sub != null:
		_jumbo_sub.text = "Q%d   JUGGERNAUT %d%%" % [clampi(net_phase, 1, 4), int(ceil(get_hp_ratio() * 100.0))]
