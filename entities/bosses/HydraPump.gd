extends "res://entities/bosses/BossBase.gd"
## HYDRA PUMP @ Engineering Fountain (GDD §4 boss 1). 5000 HP / 1000 shield, phases at 66% / 33%.
## A giant municipal water pump that went rogue. It has three serpentine pressure hoses and a cryo-cooled core.
##  P1: three hose heads (each 600 HP, emissive nozzle weakpoint 2x) fire telegraphed pressure jets
##      (25 dmg/s plus a push). The flooded basin slows grounded players by 20%.
##  P2: severed heads regrow after 20 s unless the stump takes 2 cryo stacks. Scooter adds spawn, and a
##      "Fountain Run" splash ring pulses every 12 s (telegraphed; jump it, since it only hits grounded players).
##  P3: the core rises and the flood is electrified (shock DoT in the water; the dry ledges are safe).
##      Tesla/shock hits deal +50%. 400 damage to the core shatters it: 3x damage taken for 6 s.
## Server-authoritative. Clients render from net_aux bits plus the hydra_jet / hydra_ring FX events.
## Visuals animate in _process, so they are cosmetic and still run while capture freezes physics.

const BASE_HP: float = 5000.0
const HEAD_COUNT: int = 3
const HEAD_HP: float = 600.0
const NOZZLE_MULT: float = 2.0
const CORE_MULT: float = 2.0
const HOUSING_ARMOR: float = 0.5

const JET_DPS: float = 25.0
const JET_RANGE: float = 30.0
const JET_HIT_RADIUS: float = 1.15
const JET_TELEGRAPH: float = 1.0
const JET_FIRE: float = 2.2
const JET_TICK: float = 0.2
const JET_PUSH: float = 3.5
const JET_TRACK: float = 0.35          # rad/s while firing
const JET_COOLDOWN: Array[float] = [2.6, 2.2, 1.8]

const REGROW_SEC: float = 20.0
const STUMP_FREEZE_STACKS: float = 2.0

const RING_PERIOD: float = 12.0
const RING_TELEGRAPH: float = 1.5
const RING_TRAVEL: float = 2.2
const RING_START_R: float = 3.6
const RING_DAMAGE: float = 35.0
const RING_BAND: float = 1.6
const JUMP_CLEAR_H: float = 0.7

const FLOOD_SLOW_MULT: float = 0.8
const FLOOD_TICK: float = 0.5
const SHOCK_DPS: float = 20.0
const SHOCK_TICK: float = 0.5
const SHOCK_ARM_SEC: float = 3.0
const PAD_R: float = 2.2

const TESLA_MULT: float = 1.5
const CORE_INTEGRITY: float = 400.0
const SHATTER_MULT: float = 3.0
const SHATTER_SEC: float = 6.0
const CORE_REFREEZE_SEC: float = 8.0
const CORE_Y_LOW: float = 5.0
const CORE_Y_HIGH: float = 9.8

const ADD_BASE: int = 4
const ADD_PERIOD: float = 30.0

const AUX_CORE_SHATTER: int = 64
const AUX_RING: int = 128
const AUX_AIM_SHIFT: int = 8
const AUX_FIRE_SHIFT: int = 11
const AUX_SHOCK_LIVE: int = 1 << 14
const AUX_SHOCK_ARM: int = 1 << 15

const C_HULL := Color(0.09, 0.13, 0.16)
const C_HULL_DARK := Color(0.05, 0.06, 0.08)
const C_BRASS := Color(0.86, 0.62, 0.22)
const C_HOSE := Color(0.62, 0.07, 0.06)
const C_WATER := Color(0.15, 0.72, 1.0)
const C_NEON := Color(0.1, 0.95, 1.0)
const C_MAGENTA := Color(1.0, 0.2, 0.75)
const C_EYE := Color(1.0, 0.12, 0.08)
const C_ICE := Color(0.72, 0.93, 1.0)
const C_SHOCK := Color(1.0, 0.93, 0.3)
const C_DRY := Color(0.3, 1.0, 0.45)

const HEAD_ANGLES_DEG: Array[float] = [55.0, 175.0, 295.0]
const HEAD_LIFT: Array[float] = [0.0, 0.8, 0.4]
const HOSE_SEGS: int = 10
const STUMP_T: float = 0.55
# AAA scale pass: big serpentine necks (~9 m along the curve), heads built at final size.
const Kit := preload("res://entities/enemies/EnemyMeshKit.gd")
const HEAD_REST_R: float = 8.8   # splayed out over the open pool, clear of the plaza tree ring
const HEAD_REST_Y: float = 12.6  # heads ride above the ~8-11 m plaza canopy
const HEAD_CENTER_Z: float = -2.0          # head hitbox centre along the head's -Z
const HEAD_HIT_R: float = 2.0
const NOZZLE_POS := Vector3(0.0, -0.4, -5.0)
const GAUGE_WP_POS := Vector3(0.0, 0.5, -3.3)   # covers the crown pressure gauge + the jaw core
const GAUGE_WP_R: float = 1.5
const FAR_ANIM_DIST_SQ: float = 150.0 * 150.0

# ---- tuning switches ------------------------------------------------------------------
var auto_attacks: bool = true        # tests turn this off and drive attacks through debug_* helpers
var flood_radius: float = 18.0

# ---- host state -----------------------------------------------------------------------
var head_alive: Array[bool] = [true, true, true]
var head_dmg: Array[float] = [0.0, 0.0, 0.0]
var head_regrow: Array[float] = [-1.0, -1.0, -1.0]   # < 0 means no regrow is pending
var stump_frozen: Array[bool] = [false, false, false]
var stump_cryo: Array[float] = [0.0, 0.0, 0.0]
var _stump_cryo_frame: Array[int] = [-1, -1, -1]
var jet_state: Array[int] = [0, 0, 0]                 # 0 idle, 1 aiming, 2 firing
var jet_t: Array[float] = [0.0, 0.0, 0.0]
var jet_tick: Array[float] = [0.0, 0.0, 0.0]
var jet_dir: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN]
var _jet_target: Array = [null, null, null]
var _next_head: int = 0
var ring_state: int = 0                               # 0 idle, 1 charging, 2 travelling
var ring_t: float = 0.0
var ring_radius_now: float = 0.0
var _ring_hit: Dictionary = {}
var shock_state: int = 0                              # 0 off, 1 arming, 2 live
var shock_t: float = 0.0
var _shock_tick: float = 0.0
var _flood_tick: float = 0.0
var core_dmg: float = 0.0
var core_shatter_t: float = 0.0
var core_refreeze_t: float = 0.0
var _capture: bool = false
var _showcase: bool = false
var _pad_offsets: Array[Vector3] = []

# ---- visuals (all peers) -----------------------------------------------------------------
var _vis: Node3D = null
var _anim_t: float = 0.0
var _prev_aux: int = 0b111
var _grow: Array[float] = [1.0, 1.0, 1.0]
var _head_dir_cur: Array[Vector3] = [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN]
var _core_rise: float = 0.0
var _ring_vis_t: float = -1.0
var _ring_vis_from: float = RING_START_R
var _ring_vis_to: float = 20.0
var _ring_vis_dur: float = RING_TRAVEL
var _ring_hold: float = -1.0
var _arc_timer: float = 0.0

var _unit_cyl: CylinderMesh = null
var _heads: Array[Node3D] = []
var _nozzle_socks: Array[Node3D] = []
var _nozzle_mats: Array[StandardMaterial3D] = []
var _beams: Array[Node3D] = []
var _splashes: Array[Node3D] = []
var _stumps: Array[Node3D] = []
var _stump_ice: Array[Node3D] = []
var _stump_sparks: Array[Node3D] = []
var _hose_segs: Array = []        # Array[Array[MeshInstance3D]]
var _head_shapes: Array[CollisionShape3D] = []
var _nozzle_wps: Array[Area3D] = []
var _core_root: Node3D = null
var _core_mat: StandardMaterial3D = null
var _core_cage: Node3D = null
var _core_shards: Node3D = null
var _core_column: MeshInstance3D = null
var _core_wp: Area3D = null
var _petals: Array[Node3D] = []
var _pistons: Array[Node3D] = []
var _needles: Array[Node3D] = []
var _eye_mat: StandardMaterial3D = null
var _flood: MeshInstance3D = null
var _flood_mat: StandardMaterial3D = null
var _ring_wall: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _arcs: Node3D = null
var _sign: Label3D = null
var _ledge_labels: Array[Label3D] = []
var _head_needles: Array[Node3D] = []
var _far_accum: float = 0.0
static var _neck_meshes: Array = [null, null]
static var _holo_mats: Dictionary = {}

const HOLO_SHADER := "shader_type spatial;\nrender_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;\nuniform vec4 tint : source_color = vec4(0.2, 0.9, 1.0, 1.0);\nvoid fragment() {\n\tfloat fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);\n\tfloat v = UV.y;\n\tfloat band = smoothstep(0.9, 1.0, v) * 0.9 + smoothstep(0.08, 0.0, v) * 0.6;\n\tfloat grid = step(0.96, fract(UV.x * 14.0)) * 0.25;\n\tfloat scan = smoothstep(0.97, 1.0, fract(v * 3.0 - TIME * 0.35)) * 0.12;\n\tALBEDO = tint.rgb * 1.6;\n\tALPHA = clamp(0.02 + fres * 0.5 + band + grid * (0.2 + fres) + scan, 0.0, 1.0) * tint.a;\n}\n"


func _init() -> void:
	super._init()
	enemy_type = &"hydra_pump"
	enemy_display_name = "Hydra Pump"
	boss_display_name = "HYDRA PUMP"
	max_hp = BASE_HP
	hp = BASE_HP
	max_shield = 1000.0
	shield = 1000.0
	bounty_credits = 1500
	move_speed = 0.0
	preferred_range = 30.0
	use_gravity = false
	default_weakpoint_multiplier = NOZZLE_MULT
	phase_thresholds = [0.66, 0.33]
	taunt_pool = &"boss_hydra"
	arena_neon_color = Color(1.0, 0.75, 0.15)
	arena_accent_color = C_NEON
	net_aux = 0b111


func _boss_spawn_options(opts: Dictionary) -> void:
	if bool(opts.get("capture", false)):
		_capture = true
		auto_attacks = false


func _ready() -> void:
	flood_radius = clampf(arena_radius * 0.55, 12.0, 22.0)
	_pad_offsets.clear()
	for k in 4:
		var a: float = deg_to_rad(45.0 + 90.0 * float(k))
		_pad_offsets.append(Vector3(cos(a), 0.0, sin(a)) * flood_radius * 0.72)
	_build_body_shapes()
	super._ready()
	use_gravity = false
	velocity = Vector3.ZERO
	if is_net_authority():
		net_aux = _compute_aux()
	_prev_aux = net_aux


func knockback_scale() -> float:
	return 0.0


func _death_scrap_color() -> Color:
	return C_WATER


# ======================================================================================
# helpers
# ======================================================================================

func _center() -> Vector3:
	return arena_center if arena_center.is_finite() else global_position


func _ground_y() -> float:
	return _center().y


## Head HP scales with the boss's player-count / spawn hp_mult, exactly like the core HP.
## max_hp already includes any applied multiplier; _spawn_hp_mult covers the window before the
## first host tick applies it (it resets to 1.0 once applied, so the product never double-counts).
func head_max_hp() -> float:
	return HEAD_HP * maxf(0.01, (max_hp * maxf(_spawn_hp_mult, 0.01)) / BASE_HP)


func core_integrity() -> float:
	return CORE_INTEGRITY * maxf(0.01, max_hp / BASE_HP)


func heads_alive_count() -> int:
	var n: int = 0
	for b: bool in head_alive:
		if b:
			n += 1
	return n


func _is_electric(t: StringName) -> bool:
	return t == &"tesla" or t == &"shock" or t == &"electric" or t == &"lightning"


func _grounded(p: Node3D) -> bool:
	return p.global_position.y - _ground_y() < JUMP_CLEAR_H


func _on_dry_pad(pos: Vector3) -> bool:
	var c: Vector3 = _center()
	for off: Vector3 in _pad_offsets:
		var d: Vector2 = Vector2(pos.x - (c.x + off.x), pos.z - (c.z + off.z))
		if d.length() <= PAD_R:
			return true
	return false


## Grounded, inside the flood, and not on a dry ledge.
func _in_water(p: Node3D) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	var c: Vector3 = _center()
	var pos: Vector3 = p.global_position
	if Vector2(pos.x - c.x, pos.z - c.z).length() > flood_radius:
		return false
	if not _grounded(p):
		return false
	return not _on_dry_pad(pos)


func _nozzle_pos(i: int) -> Vector3:
	if i >= 0 and i < _nozzle_socks.size() and _nozzle_socks[i] != null and _nozzle_socks[i].is_inside_tree():
		return _nozzle_socks[i].global_position
	var a: float = deg_to_rad(HEAD_ANGLES_DEG[i % HEAD_COUNT])
	return global_position + Vector3(cos(a) * HEAD_REST_R, HEAD_REST_Y, sin(a) * HEAD_REST_R)


func _head_center(i: int) -> Vector3:
	if i >= 0 and i < _heads.size() and _heads[i] != null and _heads[i].is_inside_tree():
		return _heads[i].global_transform * Vector3(0.0, 0.0, HEAD_CENTER_Z)
	return _nozzle_pos(i)


func _stump_pos(i: int) -> Vector3:
	if i >= 0 and i < _stumps.size() and _stumps[i] != null and _stumps[i].is_inside_tree():
		return _stumps[i].global_position
	return _nozzle_pos(i)


func _core_pos() -> Vector3:
	if _core_root != null and _core_root.is_inside_tree():
		return _core_root.global_position
	return global_position + Vector3(0.0, CORE_Y_HIGH, 0.0)


func _jet_len(o: Vector3, d: Vector3) -> float:
	var gy: float = _ground_y() + 0.05
	if d.y < -0.02:
		return clampf((o.y - gy) / -d.y, 1.0, JET_RANGE)
	return JET_RANGE


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab: Vector3 = b - a
	var l2: float = ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _alive_players() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for p: Node3D in get_target_players():
		if p != null and is_instance_valid(p) and p.is_inside_tree():
			out.append(p)
	return out


func _nearest_player(from: Vector3) -> Node3D:
	var best: Node3D = null
	var bd: float = INF
	for p: Node3D in _alive_players():
		var d: float = p.global_position.distance_to(from)
		if d < bd:
			bd = d
			best = p
	return best


# ======================================================================================
# damage routing
# ======================================================================================

## Returns Vector2i(kind, idx): kind 0 = body/housing, 1 = hose head, 2 = severed stump, 3 = core.
func _resolve_part(explicit: Variant, hit_pos: Vector3) -> Vector2i:
	if typeof(explicit) != TYPE_NIL and is_instance_valid(explicit) and explicit is Area3D:
		var a: Area3D = explicit as Area3D
		if a.has_meta(&"hydra_head"):
			var hi: int = int(a.get_meta(&"hydra_head"))
			if hi >= 0 and hi < HEAD_COUNT and head_alive[hi]:
				return Vector2i(1, hi)
		if a.has_meta(&"hydra_core"):
			return Vector2i(3, 0)
	if not hit_pos.is_finite():
		return Vector2i(0, 0)
	if net_phase >= 3 and _core_pos().distance_to(hit_pos) < 1.6:
		return Vector2i(3, 0)
	var best: int = -1
	var bd: float = INF
	for i in HEAD_COUNT:
		if not head_alive[i]:
			continue
		var d: float = minf(_head_center(i).distance_to(hit_pos), _nozzle_pos(i).distance_to(hit_pos))
		if d < 2.8 and d < bd:
			bd = d
			best = i
	if best >= 0:
		return Vector2i(1, best)
	for i in HEAD_COUNT:
		if not head_alive[i] and _stump_pos(i).distance_to(hit_pos) < 2.8:
			return Vector2i(2, i)
	return Vector2i(0, 0)


func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if not is_net_authority() or is_dead or not is_finite(amount) or amount <= 0.0:
		return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)
	var part: Vector2i = _resolve_part(_pending_weakpoint_area, hit_pos)
	var mult: float = 1.0
	if net_phase >= 3 and _is_electric(damage_type):
		mult *= TESLA_MULT
	if core_shatter_t > 0.0:
		mult *= SHATTER_MULT
	if part.x == 0 and net_phase < 3 and heads_alive_count() > 0:
		mult *= HOUSING_ARMOR   # the pump housing is armored; go for the hoses
	if part.x == 2 and damage_type == &"cryo":
		_add_stump_cryo(part.y, 1.0)
	var dealt: float = super._apply_damage_impl(amount * mult, hit_pos, source, damage_type, is_weakpoint)
	if dealt <= 0.0 or is_dead:
		return dealt
	if part.x == 1 and head_alive[part.y]:
		head_dmg[part.y] += dealt
		if head_dmg[part.y] >= head_max_hp():
			_sever_head(part.y)
	elif part.x == 3 and net_phase >= 3 and core_shatter_t <= 0.0 and core_refreeze_t <= 0.0:
		core_dmg += dealt
		if core_dmg >= core_integrity():
			_shatter_core()
	return dealt


func apply_cryo(stacks: float = 1.0, _source: Node = null) -> void:
	if is_dead or not is_finite(stacks) or stacks <= 0.0:
		return
	var i: int = _most_urgent_stump()
	if i >= 0 and is_net_authority():
		_add_stump_cryo(i, stacks)   # cryo goes into the open stump, not the housing
		return
	super.apply_cryo(stacks, _source)


func _most_urgent_stump() -> int:
	var best: int = -1
	var bt: float = INF
	for i in HEAD_COUNT:
		if head_alive[i] or stump_frozen[i]:
			continue
		var t: float = head_regrow[i] if head_regrow[i] >= 0.0 else 1000.0
		if t < bt:
			bt = t
			best = i
	return best


func _add_stump_cryo(i: int, stacks: float) -> void:
	if i < 0 or i >= HEAD_COUNT or head_alive[i] or stump_frozen[i]:
		return
	var f: int = Engine.get_physics_frames()
	if _stump_cryo_frame[i] == f and stacks < STUMP_FREEZE_STACKS:
		return   # one projectile can call both apply_cryo and cryo damage; count it once
	_stump_cryo_frame[i] = f
	stump_cryo[i] += stacks
	if stump_cryo[i] >= STUMP_FREEZE_STACKS:
		stump_frozen[i] = true
		head_regrow[i] = -1.0
		explode_at(_stump_pos(i), 2.2, 0.0, &"cryo", C_ICE)
		try_taunt(&"hurt", 0.8)


func _sever_head(i: int) -> void:
	var p: Vector3 = _nozzle_pos(i)
	head_alive[i] = false
	head_dmg[i] = 0.0
	jet_state[i] = 0
	stump_frozen[i] = false
	stump_cryo[i] = 0.0
	head_regrow[i] = REGROW_SEC if net_phase >= 2 else -1.0
	if i < _nozzle_wps.size():
		set_weakpoint_active(_nozzle_wps[i], false)
	explode_at(p, 2.6, 0.0, &"explosive", C_WATER)
	net_sfx(&"enemy_explosion", p)
	try_taunt(&"hurt", 0.7)


func _regrow_head(i: int) -> void:
	head_alive[i] = true
	head_dmg[i] = 0.0
	head_regrow[i] = -1.0
	stump_cryo[i] = 0.0
	if i < _nozzle_wps.size():
		set_weakpoint_active(_nozzle_wps[i], true)
	explode_at(_stump_pos(i), 2.0, 0.0, &"kinetic", C_NEON)
	net_sfx(&"boss_phase", _stump_pos(i))


func _shatter_core() -> void:
	core_shatter_t = SHATTER_SEC
	core_dmg = 0.0
	explode_at(_core_pos(), 3.2, 0.0, &"cryo", C_ICE)
	net_sfx(&"shield_break", _core_pos())
	try_taunt(&"hurt", 1.0)


# ======================================================================================
# phases + AI
# ======================================================================================

func _on_phase_entered(phase: int) -> void:
	match phase:
		2:
			if is_net_authority():
				for i in HEAD_COUNT:
					if not head_alive[i] and not stump_frozen[i] and head_regrow[i] < 0.0:
						head_regrow[i] = REGROW_SEC
				start_cooldown(&"ring", 4.0)
				start_cooldown(&"adds", ADD_PERIOD)
				if not _capture:
					after(1.0, func() -> void: _spawn_hydra_adds())
				net_sfx(&"boss_phase")
		3:
			if _core_wp != null:
				set_weakpoint_active(_core_wp, true)
			if is_net_authority():
				shock_state = 1
				shock_t = SHOCK_ARM_SEC
				telegraph_circle(_center(), flood_radius, SHOCK_ARM_SEC, C_SHOCK)
				net_sfx(&"boss_phase")


func _boss_tick(_delta: float, target: Node3D) -> void:
	velocity = Vector3.ZERO
	if not auto_attacks or _showcase or is_dead:
		return
	if target == null or not is_instance_valid(target):
		return
	var ph: int = clampi(net_phase, 1, 3)
	if cooldown_ready(&"jet"):
		if _fire_next_jet():
			start_cooldown(&"jet", JET_COOLDOWN[ph - 1])
	if ph >= 2 and ring_state == 0 and cooldown_ready(&"ring"):
		start_ring()
		start_cooldown(&"ring", RING_PERIOD)
	if ph >= 2 and cooldown_ready(&"adds"):
		_spawn_hydra_adds()
		start_cooldown(&"adds", ADD_PERIOD)


func _fire_next_jet() -> bool:
	var players: Array[Node3D] = _alive_players()
	if players.is_empty():
		return false
	for k in HEAD_COUNT:
		var i: int = (_next_head + k) % HEAD_COUNT
		if head_alive[i] and jet_state[i] == 0:
			_next_head = (i + 1) % HEAD_COUNT
			var tgt: Node3D = players[randi() % players.size()]
			if tgt.global_position.distance_to(_nozzle_pos(i)) > JET_RANGE + 4.0:
				tgt = _nearest_player(_nozzle_pos(i))
			return start_jet(i, tgt)
	return false


## Host: begin a telegraphed pressure jet from head i at target.
func start_jet(i: int, target: Node3D) -> bool:
	if not is_net_authority() or is_dead or i < 0 or i >= HEAD_COUNT:
		return false
	if not head_alive[i] or jet_state[i] != 0 or target == null or not is_instance_valid(target):
		return false
	var o: Vector3 = _nozzle_pos(i)
	var d: Vector3 = (target.global_position + Vector3(0.0, 0.8, 0.0) - o)
	if d.length_squared() < 0.01:
		d = Vector3.DOWN
	d = d.normalized()
	jet_dir[i] = d
	_jet_target[i] = target
	jet_state[i] = 1
	jet_t[i] = JET_TELEGRAPH
	jet_tick[i] = 0.0
	telegraph_line(o, o + d * _jet_len(o, d), JET_TELEGRAPH, Color(0.25, 0.85, 1.0), 0.14)
	net_fx_reliable(&"hydra_jet", o, d, JET_TELEGRAPH, StringName(str(i)))
	net_sfx(&"enemy_laser_charge", o)
	set_ai_state(AIState.TELEGRAPH, JET_TELEGRAPH)
	return true


## Host: start the Fountain Run splash ring (telegraphed; only grounded players get hit).
func start_ring() -> void:
	if not is_net_authority() or is_dead or ring_state != 0:
		return
	ring_state = 1
	ring_t = RING_TELEGRAPH
	_ring_hit.clear()
	telegraph_circle(_center(), RING_START_R + 1.4, RING_TELEGRAPH, C_WATER)
	net_sfx(&"enemy_laser_charge", _center())
	set_ai_state(AIState.SPECIAL, RING_TELEGRAPH + RING_TRAVEL)


func _ring_max_r() -> float:
	return flood_radius + 2.0


# ---- host per-frame mechanics (runs after the base tick, even while the boss is stunned) ----

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	velocity = Vector3.ZERO
	super._physics_process(delta)
	if is_dead or not is_inside_tree():
		return
	var dt: float = minf(delta, 0.1) if is_finite(delta) else 0.0
	_host_mechanics(dt)
	net_aux = _compute_aux()


func _host_mechanics(dt: float) -> void:
	var players: Array[Node3D] = _alive_players()
	# While stunned (EMP/stagger/brittle), the boss's own attack timers freeze and resume afterwards.
	var sched_frozen: bool = is_scheduler_frozen()
	# jets
	for i in HEAD_COUNT:
		if jet_state[i] == 0:
			continue
		if not head_alive[i]:
			jet_state[i] = 0
			continue
		if sched_frozen:
			continue
		jet_t[i] -= dt
		if jet_state[i] == 1:
			if jet_t[i] <= 0.0:
				jet_state[i] = 2
				jet_t[i] = JET_FIRE
				jet_tick[i] = 0.0
				# Re-aim from the posed nozzle (the head swings into its aim pose during the telegraph).
				var tg0: Variant = _jet_target[i]
				if tg0 is Node3D and is_instance_valid(tg0):
					var aim: Vector3 = (tg0 as Node3D).global_position + Vector3(0.0, 0.8, 0.0) - _nozzle_pos(i)
					if aim.length_squared() > 0.01:
						jet_dir[i] = aim.normalized()
				set_ai_state(AIState.ATTACK, JET_FIRE)
				try_taunt(&"attack", 0.12)
			continue
		var o: Vector3 = _nozzle_pos(i)
		var tgt: Variant = _jet_target[i]
		if tgt is Node3D and is_instance_valid(tgt):
			var want: Vector3 = ((tgt as Node3D).global_position + Vector3(0.0, 0.8, 0.0) - o)
			if want.length_squared() > 0.01:
				want = want.normalized()
				var ang: float = jet_dir[i].angle_to(want)
				if ang > 0.0001:
					jet_dir[i] = jet_dir[i].slerp(want, clampf(JET_TRACK * dt / ang, 0.0, 1.0)).normalized()
		jet_tick[i] -= dt
		if jet_tick[i] <= 0.0:
			jet_tick[i] += JET_TICK
			var d: Vector3 = jet_dir[i]
			var b: Vector3 = o + d * _jet_len(o, d)
			net_fx(&"hydra_jet", o, d, 0.0, StringName(str(i)))
			var flat: Vector3 = Vector3(d.x, 0.0, d.z)
			flat = flat.normalized() if flat.length_squared() > 1e-4 else Vector3.FORWARD
			for p: Node3D in players:
				var c: Vector3 = p.global_position + Vector3(0.0, 0.9, 0.0)
				if _seg_dist(c, o, b) <= JET_HIT_RADIUS:
					damage_player(p, JET_DPS * JET_TICK, &"kinetic", c)
					push_player(p, flat * JET_PUSH + Vector3(0.0, 1.0, 0.0))
		if jet_t[i] <= 0.0:
			jet_state[i] = 0
	# Fountain Run ring
	if sched_frozen:
		pass
	elif ring_state == 1:
		ring_t -= dt
		if ring_t <= 0.0:
			ring_state = 2
			ring_t = 0.0
			ring_radius_now = RING_START_R
			net_fx_reliable(&"hydra_ring", _center(), Vector3(RING_START_R, _ring_max_r(), 0.0), RING_TRAVEL)
			net_sfx(&"boss_slam", _center())
	elif ring_state == 2:
		ring_t += dt
		var k: float = clampf(ring_t / RING_TRAVEL, 0.0, 1.0)
		ring_radius_now = lerpf(RING_START_R, _ring_max_r(), k)
		var c0: Vector3 = _center()
		for p: Node3D in players:
			var id: int = p.get_instance_id()
			if _ring_hit.has(id) or not _grounded(p):
				continue
			var off: Vector3 = Vector3(p.global_position.x - c0.x, 0.0, p.global_position.z - c0.z)
			if absf(off.length() - ring_radius_now) <= RING_BAND:
				_ring_hit[id] = true
				damage_player(p, RING_DAMAGE, &"kinetic", p.global_position)
				var outv: Vector3 = off.normalized() if off.length_squared() > 1e-4 else Vector3.FORWARD
				push_player(p, outv * 6.0 + Vector3(0.0, 3.0, 0.0))
		if k >= 1.0:
			ring_state = 0
	# regrow
	for i in HEAD_COUNT:
		if not sched_frozen and not head_alive[i] and not stump_frozen[i] and head_regrow[i] >= 0.0:
			head_regrow[i] -= dt
			if head_regrow[i] <= 0.0:
				_regrow_head(i)
	# core
	if core_shatter_t > 0.0:
		core_shatter_t -= dt
		if core_shatter_t <= 0.0:
			core_shatter_t = 0.0
			core_refreeze_t = CORE_REFREEZE_SEC
	elif core_refreeze_t > 0.0:
		core_refreeze_t = maxf(0.0, core_refreeze_t - dt)
	# electrified flood
	if shock_state == 1:
		shock_t -= dt
		if shock_t <= 0.0:
			shock_state = 2
			_shock_tick = 0.0
			net_sfx(&"boss_slam", _center())
	elif shock_state == 2:
		_shock_tick -= dt
		if _shock_tick <= 0.0:
			_shock_tick += SHOCK_TICK
			for p: Node3D in players:
				if _in_water(p):
					damage_player(p, SHOCK_DPS * SHOCK_TICK, &"shock", p.global_position)
	# flood slow
	_flood_tick -= dt
	if _flood_tick <= 0.0:
		_flood_tick += FLOOD_TICK
		for p: Node3D in players:
			if _in_water(p) and p.has_method(&"apply_status"):
				p.call(&"apply_status", &"slow", {"mult": FLOOD_SLOW_MULT, "sec": FLOOD_TICK + 0.25, "source": self})


func _compute_aux() -> int:
	var a: int = 0
	for i in HEAD_COUNT:
		if head_alive[i]:
			a |= 1 << i
		elif stump_frozen[i]:
			a |= 1 << (3 + i)
		if jet_state[i] == 1:
			a |= 1 << (AUX_AIM_SHIFT + i)
		elif jet_state[i] == 2:
			a |= 1 << (AUX_FIRE_SHIFT + i)
	if core_shatter_t > 0.0:
		a |= AUX_CORE_SHATTER
	if ring_state == 1:
		a |= AUX_RING
	if shock_state == 2:
		a |= AUX_SHOCK_LIVE
	elif shock_state == 1:
		a |= AUX_SHOCK_ARM
	return a


func _boss_on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	for i in HEAD_COUNT:
		jet_state[i] = 0
	ring_state = 0
	shock_state = 0
	core_shatter_t = 0.0
	net_aux = _compute_aux()


func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"hydra_jet":
			var i: int = String(s).to_int()
			if i >= 0 and i < HEAD_COUNT and b.length_squared() > 0.01:
				jet_dir[i] = b.normalized()
		&"hydra_ring":
			_ring_vis_t = 0.0
			_ring_vis_from = b.x
			_ring_vis_to = b.y
			_ring_vis_dur = maxf(0.1, f)
		_:
			super._play_fx(kind, a, b, f, s)


# ======================================================================================
# debug / test hooks
# ======================================================================================

func debug_fire_jet(i: int, target: Node3D) -> bool:
	return start_jet(i, target)


func debug_ring() -> void:
	start_ring()


func debug_stump_pos(i: int) -> Vector3:
	return _stump_pos(i)


func debug_head_pos(i: int) -> Vector3:
	return _head_center(i)


func debug_core_pos() -> Vector3:
	return _core_pos()


func debug_pad_positions() -> Array:
	var out: Array = []
	var c: Vector3 = _center()
	for off: Vector3 in _pad_offsets:
		out.append(c + off)
	return out


func debug_showcase() -> void:
	super.debug_showcase()
	_showcase = true
	auto_attacks = false
	var ph: int = clampi(net_phase, 1, 3)
	for i in HEAD_COUNT:
		head_alive[i] = true
		stump_frozen[i] = false
		jet_state[i] = 0
	var c: Vector3 = _center()
	var aim := func(i: int) -> void:
		var a: float = deg_to_rad(HEAD_ANGLES_DEG[i])
		var o: Vector3 = global_position + Vector3(cos(a) * HEAD_REST_R, HEAD_REST_Y + HEAD_LIFT[i], sin(a) * HEAD_REST_R)
		var tp: Vector3 = c + Vector3(cos(a + 0.25) * 13.0, 0.0, sin(a + 0.25) * 13.0)
		jet_dir[i] = (tp - o).normalized()
	match ph:
		1:
			for i in HEAD_COUNT:
				aim.call(i)
			jet_state[0] = 1
			jet_state[1] = 2
			jet_state[2] = 2
			var o0: Vector3 = _nozzle_pos(0)
			telegraph_line(o0, o0 + jet_dir[0] * _jet_len(o0, jet_dir[0]), 30.0, Color(0.25, 0.85, 1.0), 0.14)
		2:
			head_alive[0] = false
			stump_frozen[0] = true
			aim.call(1)
			aim.call(2)
			jet_state[1] = 2
			jet_state[2] = 1
			ring_state = 1
			_ring_hold = 0.55
		_:
			head_alive[1] = false
			head_regrow[1] = 12.0
			aim.call(0)
			aim.call(2)
			jet_state[0] = 2
			jet_state[2] = 2
			shock_state = 2
			_core_rise = 1.0
	if _core_wp != null:
		set_weakpoint_active(_core_wp, ph >= 3)
	for i in HEAD_COUNT:
		if i < _nozzle_wps.size():
			set_weakpoint_active(_nozzle_wps[i], head_alive[i])
		_grow[i] = 1.0
	net_aux = _compute_aux()
	_prev_aux = net_aux
	_animate(0.0, true)
	if ph == 2:
		ring_state = 0
		net_aux = _compute_aux() | AUX_RING


# ======================================================================================
# visual construction
# ======================================================================================

func _mi(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, nm: String = "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if nm != "":
		m.name = nm
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


static func _cyl(top: float, bottom: float, h: float, segs: int = 24) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c


static func _torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 32
	t.ring_segments = 10
	return t


static func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 10
	return s


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _dyn_mat(c: Color, energy: float, alpha: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Orient a unit cylinder (radius 1, height 1) instance so it spans a->b with radius r.
static func _place_segment(mi: MeshInstance3D, a: Vector3, b: Vector3, r: float) -> void:
	var y: Vector3 = b - a
	var l: float = y.length()
	if l < 0.001:
		mi.visible = false
		return
	mi.visible = true
	var yn: Vector3 = y / l
	var ref: Vector3 = Vector3.UP if absf(yn.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var xn: Vector3 = yn.cross(ref).normalized()
	var zn: Vector3 = xn.cross(yn).normalized()
	mi.transform = Transform3D(Basis(xn * r, yn * l, zn * r), (a + b) * 0.5)


static func _look_basis(dir: Vector3) -> Basis:
	var d: Vector3 = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var up: Vector3 = Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	return Basis.looking_at(d, up)


func _get_unit_cyl() -> CylinderMesh:
	if _unit_cyl == null:
		_unit_cyl = _cyl(1.0, 1.0, 1.0, 14)
	return _unit_cyl


func _build_body_shapes() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "PumpBodyShape"
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.9
	cyl.height = 8.0
	cs.shape = cyl
	cs.position = Vector3(0.0, 4.0, 0.0)
	add_child(cs)
	_head_shapes.clear()
	for i in HEAD_COUNT:
		var hs := CollisionShape3D.new()
		hs.name = "HoseHeadShape%d" % i
		var sp := SphereShape3D.new()
		sp.radius = HEAD_HIT_R
		hs.shape = sp
		var a: float = deg_to_rad(HEAD_ANGLES_DEG[i])
		hs.position = Vector3(cos(a) * HEAD_REST_R, HEAD_REST_Y + HEAD_LIFT[i], sin(a) * HEAD_REST_R)
		add_child(hs)
		_head_shapes.append(hs)


# ---- mesh batching ---------------------------------------------------------------------
# Rigid parts are merged into one MeshInstance (one surface per material) to stay inside the
# per-boss MeshInstance budget. A batch is { Material: [verts, normals, indices] }.

static func _mesh_arrays(mesh: Mesh) -> Array:
	if mesh == null:
		return []
	if mesh is PrimitiveMesh:
		return (mesh as PrimitiveMesh).get_mesh_arrays()
	if mesh.get_surface_count() > 0:
		return mesh.surface_get_arrays(0)
	return []


static func _bput(b: Dictionary, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
	_bput_xf(b, mesh, mat, Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), pos))


static func _bput_xf(b: Dictionary, mesh: Mesh, mat: Material, xf: Transform3D) -> void:
	var arr: Array = _mesh_arrays(mesh)
	if arr.size() <= Mesh.ARRAY_INDEX:
		return
	var raw_v: Variant = arr[Mesh.ARRAY_VERTEX]
	if not (raw_v is PackedVector3Array):
		return
	var sv: PackedVector3Array = raw_v
	if sv.is_empty():
		return
	var raw_n: Variant = arr[Mesh.ARRAY_NORMAL]
	var sn: PackedVector3Array = raw_n if raw_n is PackedVector3Array else PackedVector3Array()
	var raw_i: Variant = arr[Mesh.ARRAY_INDEX]
	var si: PackedInt32Array = raw_i if raw_i is PackedInt32Array else PackedInt32Array()
	var basis: Basis = xf.basis
	var pos: Vector3 = xf.origin
	var nb: Basis = basis.inverse().transposed()
	var flip: bool = basis.determinant() < 0.0
	if not b.has(mat):
		b[mat] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	var g: Array = b[mat]
	var dv: PackedVector3Array = g[0]
	var dn: PackedVector3Array = g[1]
	var di: PackedInt32Array = g[2]
	g[0] = PackedVector3Array()
	g[1] = PackedVector3Array()
	g[2] = PackedInt32Array()
	var base: int = dv.size()
	var has_n: bool = sn.size() == sv.size()
	for k in sv.size():
		dv.append(basis * sv[k] + pos)
		dn.append((nb * sn[k]).normalized() if has_n else Vector3.UP)
	var ni: int = si.size() if not si.is_empty() else sv.size()
	var t: int = 0
	while t + 2 < ni:
		var i0: int = si[t] if not si.is_empty() else t
		var i1: int = si[t + 1] if not si.is_empty() else t + 1
		var i2: int = si[t + 2] if not si.is_empty() else t + 2
		di.append(base + i0)
		if flip:
			di.append(base + i2)
			di.append(base + i1)
		else:
			di.append(base + i1)
			di.append(base + i2)
		t += 3
	g[0] = dv
	g[1] = dn
	g[2] = di


static func _bmesh(b: Dictionary) -> ArrayMesh:
	var am := ArrayMesh.new()
	for key: Variant in b.keys():
		var g: Array = b[key]
		var v: PackedVector3Array = g[0]
		if v.is_empty():
			continue
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = g[1]
		arr[Mesh.ARRAY_INDEX] = g[2]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		am.surface_set_material(am.get_surface_count() - 1, key as Material)
	b.clear()
	return am


static func _bcommit(b: Dictionary, parent: Node3D, node_name: String, shadows: bool = true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = node_name
	m.mesh = _bmesh(b)
	if not shadows:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


## Unit neck segment (radius 1, length 1 along +Y, +Z = dorsal): red pressure hose inside an
## armoured sleeve with a brass collar and a dorsal spine plate. valve=true adds a valve wheel.
## Shared by every Hydra instance (kit materials only, nothing per-instance).
static func _neck_mesh(valve: bool) -> ArrayMesh:
	var idx: int = 1 if valve else 0
	if _neck_meshes[idx] != null:
		return _neck_meshes[idx]
	var hose: StandardMaterial3D = Kit.mat_paint(C_HOSE, 0.55, 0.1)
	var armour: StandardMaterial3D = Kit.mat_paint(C_HULL, 0.38, 0.55, true)
	var brass: StandardMaterial3D = Kit.mat_brass()
	var gun: StandardMaterial3D = Kit.mat_gunmetal()
	var neon: StandardMaterial3D = Kit.mat_emissive(C_NEON, 4.0)
	var b: Dictionary = {}
	_bput(b, _cyl(0.82, 0.82, 1.06, 14), hose, Vector3.ZERO)
	_bput(b, Kit.bevel_cyl(1.0, 0.58, 14, 0.07), armour, Vector3(0.0, 0.1, 0.0))
	_bput(b, _cyl(1.1, 1.1, 0.12, 14), brass, Vector3(0.0, 0.44, 0.0))
	_bput(b, Kit.bevel_box(Vector3(0.44, 0.66, 0.42), 0.06), gun, Vector3(0.0, 0.1, 1.08))
	_bput(b, _box(Vector3(0.1, 0.52, 0.06)), neon, Vector3(0.0, 0.1, 1.31))
	for s: float in [-1.0, 1.0]:
		_bput(b, Kit.bevel_box(Vector3(0.3, 0.42, 0.34), 0.05), gun, Vector3(s * 1.02, 0.1, 0.0))
	if valve:
		_bput(b, _torus(1.34, 1.52), brass, Vector3(0.0, -0.18, 0.0))
		for k in 4:
			var a: float = TAU * float(k) / 4.0 + PI * 0.25
			_bput(b, _box(Vector3(0.5, 0.1, 0.12)), brass, Vector3(cos(a) * 1.18, -0.18, sin(a) * 1.18), Vector3(0.0, -a, 0.0))
		_bput(b, _sphere(0.16), Kit.mat_emissive(C_EYE, 5.0), Vector3(0.0, -0.18, 1.45))
	var m: ArrayMesh = _bmesh(b)
	_neck_meshes[idx] = m
	return m


func _build_visual_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	_vis = root
	var hull: StandardMaterial3D = Kit.mat_paint(C_HULL, 0.38, 0.55, true)
	var dark: StandardMaterial3D = Kit.mat_gunmetal()
	var brass: StandardMaterial3D = Kit.mat_brass()
	var steel: StandardMaterial3D = Kit.mat_steel()
	var neon: StandardMaterial3D = Kit.mat_emissive(C_NEON, 4.0)
	var magenta: StandardMaterial3D = Kit.mat_emissive(C_MAGENTA, 4.0)
	_eye_mat = _dyn_mat(C_EYE, 5.0)
	var half_pi: float = PI * 0.5
	var b: Dictionary = {}
	# stepped plinth with hazard band and neon lip
	_bput(b, Kit.bevel_cyl(3.85, 0.6, 32, 0.06), dark, Vector3(0.0, 0.3, 0.0))
	_bput(b, Kit.bevel_cyl(3.5, 0.45, 32, 0.05), hull, Vector3(0.0, 0.8, 0.0))
	var stripes_band := _cyl(3.88, 3.88, 0.28, 32)
	stripes_band.cap_top = false
	stripes_band.cap_bottom = false
	_bput(b, stripes_band, EnemyFX.make_warning_stripes_material(), Vector3(0.0, 0.32, 0.0))
	_bput(b, _torus(3.3, 3.5), Kit.mat_emissive(arena_neon_color, 3.5), Vector3(0.0, 1.04, 0.0), Vector3.ZERO, Vector3(1.0, 0.5, 1.0))
	# pressure tank: banded, ribbed, neon-striped
	_bput(b, _cyl(2.4, 2.4, 5.0, 32), hull, Vector3(0.0, 3.5, 0.0))
	for y: float in [1.4, 3.5, 5.6]:
		_bput(b, _torus(2.36, 2.66), brass, Vector3(0.0, y, 0.0))
	for k in 6:
		var a: float = deg_to_rad(25.0 + 60.0 * float(k))
		_bput(b, _box(Vector3(0.12, 3.6, 0.14)), neon, Vector3(cos(a) * 2.43, 3.5, sin(a) * 2.43), Vector3(0.0, -a, 0.0))
		var a2: float = a + deg_to_rad(30.0)
		_bput(b, Kit.bevel_box(Vector3(0.55, 4.3, 0.24), 0.05), dark, Vector3(cos(a2) * 2.48, 3.5, sin(a2) * 2.48), Vector3(0.0, half_pi - a2, 0.0))
	_bput(b, _torus(2.38, 2.6), _eye_mat, Vector3(0.0, 6.05, 0.0))
	_bput(b, _torus(2.15, 2.62), dark, Vector3(0.0, 6.2, 0.0), Vector3.ZERO, Vector3(1.0, 0.6, 1.0))
	# exhaust stacks
	for deg: float in [115.0, 235.0]:
		var a3: float = deg_to_rad(deg)
		var base := Vector3(cos(a3) * 2.85, 0.0, sin(a3) * 2.85)
		_bput(b, _cyl(0.3, 0.34, 4.6, 16), dark, base + Vector3(0.0, 6.3, 0.0))
		_bput(b, Kit.bevel_cyl(0.42, 0.3, 16, 0.04), brass, base + Vector3(0.0, 8.7, 0.0))
		_bput(b, _torus(0.26, 0.42), magenta, base + Vector3(0.0, 8.3, 0.0))
		_bput(b, _box(Vector3(0.7, 0.2, 0.2)), brass, Vector3(cos(a3) * 2.55, 5.0, sin(a3) * 2.55), Vector3(0.0, -a3, 0.0))
	# neck ports (one per head): flanged brass couplers
	for i in HEAD_COUNT:
		var a6: float = deg_to_rad(HEAD_ANGLES_DEG[i])
		var outv := Vector3(cos(a6), 0.0, sin(a6))
		var prot := Vector3(0.0, -a6, -half_pi)
		_bput(b, Kit.bevel_cyl(0.98, 1.0, 20, 0.06), brass, outv * 2.55 + Vector3(0.0, 4.72, 0.0), prot)
		_bput(b, Kit.bevel_cyl(1.25, 0.2, 20, 0.04), dark, outv * 2.95 + Vector3(0.0, 4.75, 0.0), prot)
		_bput(b, _torus(1.0, 1.12), neon, outv * 3.06 + Vector3(0.0, 4.75, 0.0), prot)
	# piston sleeves
	for deg: float in [115.0, 235.0, 355.0]:
		var a4: float = deg_to_rad(deg)
		_bput(b, Kit.bevel_cyl(0.42, 0.5, 14, 0.04), steel, Vector3(cos(a4) * 3.05, 1.05, sin(a4) * 3.05))
	# gauges (static housings go into this batch; only the needles are separate nodes)
	_needles.clear()
	for deg: float in [355.0, 115.0]:
		var a5: float = deg_to_rad(deg)
		var ov := Vector3(cos(a5), 0.0, sin(a5))
		_needles.append(_make_gauge(root, ov * 2.62 + Vector3(0.0, 3.5, 0.0), ov, 1.0, b))
	_bcommit(b, root, "Tank")
	# iris petals (closed dome; they open when the core rises in phase 3)
	_petals.clear()
	for k in 6:
		var a7: float = TAU * float(k) / 6.0
		var pivot := Node3D.new()
		pivot.position = Vector3(cos(a7) * 2.15, 6.1, sin(a7) * 2.15)
		pivot.set_meta(&"inward", -Vector3(cos(a7), 0.0, sin(a7)))
		root.add_child(pivot)
		_bput(b, Kit.bevel_box(Vector3(2.3, 2.35, 0.16), 0.04), hull, Vector3(0.0, 1.17, 0.0))
		_bput(b, _box(Vector3(0.1, 2.2, 0.2)), neon, Vector3(0.0, 1.1, 0.02))
		_bput(b, _cyl(0.12, 0.12, 1.6, 10), brass, Vector3.ZERO, Vector3(0.0, 0.0, half_pi))
		_bcommit(b, pivot, "Petal")
		_petals.append(pivot)
	# pistons on the plinth
	_pistons.clear()
	for deg: float in [115.0, 235.0, 355.0]:
		var a8: float = deg_to_rad(deg)
		var pp := Node3D.new()
		pp.position = Vector3(cos(a8) * 3.05, 1.0, sin(a8) * 3.05)
		root.add_child(pp)
		_bput(b, _cyl(0.28, 0.28, 1.0, 12), brass, Vector3(0.0, 0.5, 0.0))
		_bput(b, _cyl(0.38, 0.38, 0.18, 12), neon, Vector3(0.0, 1.05, 0.0))
		_bcommit(b, pp, "Piston")
		_pistons.append(pp)
	# core (icy sphere inside a gold cage, on a column)
	_core_column = _mi(root, _get_unit_cyl(), brass)
	_core_root = Node3D.new()
	_core_root.name = "CoreRoot"
	_core_root.position = Vector3(0.0, CORE_Y_LOW, 0.0)
	root.add_child(_core_root)
	_core_mat = _dyn_mat(C_ICE, 2.2)
	_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_core_mat.metallic = 0.2
	_core_mat.roughness = 0.08
	_mi(_core_root, _sphere(1.05), _core_mat)
	_core_cage = Node3D.new()
	_core_root.add_child(_core_cage)
	for k in 3:
		_bput(b, _torus(1.12, 1.26), brass, Vector3.ZERO, Vector3(half_pi, TAU * float(k) / 6.0, 0.0))
	_bcommit(b, _core_cage, "Cage")
	_core_shards = Node3D.new()
	_core_shards.visible = false
	_core_root.add_child(_core_shards)
	var shard_mat := _dyn_mat(Color(0.85, 0.97, 1.0), 4.0)
	for k in 8:
		var a9: float = TAU * float(k) / 8.0
		_bput(b, _box(Vector3(0.18, 0.7, 0.18)), shard_mat, Vector3(cos(a9) * 1.5, sin(float(k) * 1.7) * 0.6, sin(a9) * 1.5), Vector3(float(k) * 0.7, a9, float(k) * 0.4))
	_bcommit(b, _core_shards, "Shards", false)
	var core_sock := Marker3D.new()
	core_sock.name = "Socket_Core"
	_core_root.add_child(core_sock)
	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 8.0, 0.0)
	root.add_child(muzzle)
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, 6.05, 2.6)
	root.add_child(eye)
	# necks + heads
	_heads.clear()
	_nozzle_socks.clear()
	_nozzle_mats.clear()
	_beams.clear()
	_splashes.clear()
	_stumps.clear()
	_stump_ice.clear()
	_stump_sparks.clear()
	_hose_segs.clear()
	_head_needles.clear()
	for i in HEAD_COUNT:
		var segs: Array = []
		for s in HOSE_SEGS:
			var seg := _mi(root, _neck_mesh(s % 4 == 3), null)
			segs.append(seg)
		_hose_segs.append(segs)
		_build_head(root, i)
		_build_stump(root, i)
	return root


## Pressure gauge. Static housing goes into `into` (a batch Dictionary) when given, otherwise into
## its own MeshInstance; returns the needle pivot (rotate .z to move the needle).
func _make_gauge(parent: Node3D, pos: Vector3, outward: Vector3, k: float, into: Variant = null) -> Node3D:
	var outv: Vector3 = Vector3(outward.x, 0.0, outward.z)
	outv = outv.normalized() if outv.length_squared() > 1e-4 else Vector3.BACK
	var xf := Transform3D(Basis.looking_at(-outv, Vector3.UP).scaled(Vector3.ONE * k), pos)
	return _gauge_parts(parent, xf, into)


func _gauge_parts(parent: Node3D, xf: Transform3D, into: Variant) -> Node3D:
	var b: Dictionary = {}
	if into is Dictionary:
		b = into
	var half_pi: float = PI * 0.5
	var face_rot := Basis.from_euler(Vector3(half_pi, 0.0, 0.0))
	_bput_xf(b, _cyl(0.78, 0.78, 0.18, 24), Kit.mat_gunmetal(), xf * Transform3D(face_rot, Vector3.ZERO))
	_bput_xf(b, _cyl(0.66, 0.66, 0.02, 24), Kit.mat_emissive(Color(0.85, 0.95, 0.9), 0.9), xf * Transform3D(face_rot, Vector3(0.0, 0.0, 0.1)))
	_bput_xf(b, _torus(0.66, 0.82), Kit.mat_brass(), xf * Transform3D(face_rot, Vector3(0.0, 0.0, 0.1)))
	_bput_xf(b, _box(Vector3(0.34, 0.1, 0.02)), Kit.mat_emissive(C_EYE, 3.0), xf * Transform3D(Basis.from_euler(Vector3(0.0, 0.0, -0.75)), Vector3(0.36, 0.4, 0.115)))
	if not (into is Dictionary):
		var holder := Node3D.new()
		parent.add_child(holder)
		_bcommit(b, holder, "GaugeHousing")
	var pivot := Node3D.new()
	pivot.name = "GaugeNeedle"
	parent.add_child(pivot)
	pivot.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.13))
	var nb: Dictionary = {}
	_bput(nb, _box(Vector3(0.05, 0.56, 0.02)), Kit.mat_emissive(C_EYE, 4.0), Vector3(0.0, 0.25, 0.0))
	_bput(nb, _sphere(0.07), Kit.mat_brass(), Vector3.ZERO)
	_bcommit(nb, pivot, "Needle", false)
	return pivot


## Head: armoured serpent skull with a water-cannon nozzle in its jaws. -Z is forward.
func _build_head(root: Node3D, i: int) -> void:
	var head := Node3D.new()
	head.name = "HoseHead%d" % i
	root.add_child(head)
	var hull: StandardMaterial3D = Kit.mat_paint(C_HULL, 0.38, 0.55, true)
	var dark: StandardMaterial3D = Kit.mat_gunmetal()
	var brass: StandardMaterial3D = Kit.mat_brass()
	var steel: StandardMaterial3D = Kit.mat_steel()
	var neon: StandardMaterial3D = Kit.mat_emissive(C_NEON, 4.0)
	var eye: StandardMaterial3D = Kit.mat_emissive(C_EYE, 6.0)
	var nm := _dyn_mat(C_NEON, 5.0)
	_nozzle_mats.append(nm)
	var half_pi: float = PI * 0.5
	var b: Dictionary = {}
	# neck coupling
	_bput(b, Kit.bevel_cyl(0.8, 0.7, 18, 0.05), brass, Vector3(0.0, 0.0, -0.1), Vector3(half_pi, 0.0, 0.0))
	_bput(b, _torus(0.72, 0.98), dark, Vector3(0.0, 0.0, -0.45), Vector3(half_pi, 0.0, 0.0))
	# upper skull + crown armour
	_bput(b, Kit.bevel_box(Vector3(2.3, 1.2, 3.1), 0.14), hull, Vector3(0.0, 0.45, -1.95))
	_bput(b, Kit.bevel_box(Vector3(1.9, 0.3, 2.6), 0.08), dark, Vector3(0.0, 1.12, -1.75), Vector3(0.05, 0.0, 0.0))
	_bput(b, _box(Vector3(0.14, 0.1, 1.5)), neon, Vector3(0.0, 1.3, -1.2), Vector3(0.05, 0.0, 0.0))
	_bput(b, Kit.bevel_box(Vector3(2.4, 0.34, 0.5), 0.07), dark, Vector3(0.0, 0.95, -3.4))
	# throat (back of the open mouth) + lower jaw
	_bput(b, Kit.bevel_box(Vector3(1.6, 0.8, 1.8), 0.08), dark, Vector3(0.0, -0.4, -1.4))
	_bput(b, Kit.bevel_box(Vector3(1.9, 0.5, 2.7), 0.1), dark, Vector3(0.0, -0.98, -2.3), Vector3(-0.14, 0.0, 0.0))
	_bput(b, Kit.bevel_box(Vector3(2.0, 0.16, 2.3), 0.04), hull, Vector3(0.0, -1.24, -2.1), Vector3(-0.14, 0.0, 0.0))
	_bput(b, _box(Vector3(1.2, 0.06, 0.1)), neon, Vector3(0.0, -0.78, -3.62))
	for s: float in [-1.0, 1.0]:
		_bput(b, Kit.bevel_box(Vector3(0.24, 1.15, 2.5), 0.05), dark, Vector3(s * 1.22, 0.3, -2.0))
		_bput(b, _box(Vector3(0.06, 0.08, 2.0)), neon, Vector3(s * 1.36, 0.62, -2.0))
		_bput(b, _cyl(0.13, 0.13, 2.4, 10), steel, Vector3(s * 1.1, -0.55, -1.6), Vector3(half_pi, 0.0, 0.0))
		_bput(b, Kit.bevel_box(Vector3(0.45, 0.32, 0.9), 0.05), brass, Vector3(s * 0.85, 1.2, -3.2), Vector3(0.35, s * 0.2, 0.0))
		_bput(b, _sphere(0.2), eye, Vector3(s * 0.82, 0.62, -3.52))
		for k in 3:
			var z: float = -3.0 - float(k) * 0.3
			_bput(b, _cyl(0.0, 0.1, 0.38, 6), brass, Vector3(s * 0.72, -0.28, z), Vector3(PI, 0.0, 0.0))
			_bput(b, _cyl(0.0, 0.09, 0.32, 6), brass, Vector3(s * 0.68, -0.72, z + 0.12))
	# water cannon held in the jaws, emissive core in the throat
	_bput(b, _cyl(0.42, 0.62, 1.9, 20), brass, Vector3(0.0, -0.4, -3.95), Vector3(-half_pi, 0.0, 0.0))
	_bput(b, _torus(0.62, 0.74), dark, Vector3(0.0, -0.4, -3.4), Vector3(half_pi, 0.0, 0.0))
	_bput(b, _torus(0.42, 0.68), nm, Vector3(0.0, -0.4, -4.92), Vector3(half_pi, 0.0, 0.0))
	_bput(b, _sphere(0.5), nm, Vector3(0.0, -0.4, -2.75))
	# crown pressure gauge (the weakpoint) with a red-lined bezel
	var gxf := Transform3D(Basis.looking_at(Vector3(0.0, -0.75, 0.66), Vector3(0.0, 0.66, 0.75)).scaled(Vector3.ONE * 0.75), Vector3(0.0, 1.42, -2.7))
	_bput_xf(b, Kit.bevel_cyl(0.75, 0.4, 20, 0.04), dark, gxf * Transform3D(Basis.from_euler(Vector3(half_pi, 0.0, 0.0)), Vector3(0.0, 0.0, -0.25)))
	_bput_xf(b, _torus(0.86, 0.98), Kit.mat_emissive(C_EYE, 3.5), gxf * Transform3D(Basis.from_euler(Vector3(half_pi, 0.0, 0.0)), Vector3(0.0, 0.0, 0.05)))
	_head_needles.append(_gauge_parts(head, gxf, b))
	_bcommit(b, head, "HeadMesh")
	var sock := Marker3D.new()
	sock.name = "Socket_Nozzle_%d" % i
	sock.position = NOZZLE_POS
	head.add_child(sock)
	_nozzle_socks.append(sock)
	var gsock := Marker3D.new()
	gsock.name = "Socket_Gauge_%d" % i
	gsock.position = GAUGE_WP_POS
	head.add_child(gsock)
	# jet beam: unit length along -Z, scaled by z
	var beam := Node3D.new()
	beam.name = "JetBeam"
	beam.position = NOZZLE_POS
	beam.visible = false
	head.add_child(beam)
	_bput(b, _cyl(1.25, 0.38, 1.0, 16), _dyn_mat(C_WATER, 2.2, 0.45), Vector3(0.0, 0.0, -0.5), Vector3(-half_pi, 0.0, 0.0))
	_bput(b, _cyl(0.42, 0.17, 1.0, 10), _dyn_mat(Color(0.85, 0.97, 1.0), 4.0, 0.85), Vector3(0.0, 0.0, -0.5), Vector3(-half_pi, 0.0, 0.0))
	_bcommit(b, beam, "BeamMesh", false)
	_beams.append(beam)
	var splash := Node3D.new()
	splash.name = "JetSplash"
	splash.top_level = true
	splash.visible = false
	head.add_child(splash)
	var dome := _sphere(2.0)
	dome.is_hemisphere = true
	dome.height = 1.4
	_bput(b, dome, _dyn_mat(Color(0.8, 0.95, 1.0), 2.5, 0.55), Vector3.ZERO)
	_bput(b, _torus(2.1, 3.0), _dyn_mat(C_WATER, 2.0, 0.5), Vector3(0.0, 0.08, 0.0))
	_bcommit(b, splash, "SplashMesh", false)
	_splashes.append(splash)
	_heads.append(head)


func _build_stump(root: Node3D, i: int) -> void:
	var st := Node3D.new()
	st.name = "Stump%d" % i
	st.visible = false
	root.add_child(st)
	var half_pi: float = PI * 0.5
	var b: Dictionary = {}
	_bput(b, Kit.bevel_cyl(0.85, 0.55, 18, 0.05), Kit.mat_brass(), Vector3.ZERO, Vector3(half_pi, 0.0, 0.0))
	_bput(b, _torus(0.55, 0.8), Kit.mat_paint(Color(0.25, 0.03, 0.03), 0.8, 0.1), Vector3(0.0, 0.0, -0.28), Vector3(half_pi, 0.0, 0.0))
	_bcommit(b, st, "StumpMesh")
	var sparks := Node3D.new()
	st.add_child(sparks)
	var spm := _dyn_mat(Color(1.0, 0.7, 0.25), 6.0)
	for k in 5:
		_bput(b, _box(Vector3(0.07, 0.07, 0.6)), spm, Vector3(sin(float(k) * 2.3) * 0.4, cos(float(k) * 1.9) * 0.4, -0.5), Vector3(float(k) * 0.9, float(k) * 1.3, 0.0))
	_bcommit(b, sparks, "Sparks", false)
	var drip := _mi(sparks, _cyl(0.07, 0.32, 1.8, 10), _dyn_mat(C_WATER, 2.0, 0.5), Vector3(0.0, -1.0, -0.4))
	drip.name = "Drip"
	drip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stump_sparks.append(sparks)
	var ice := Node3D.new()
	ice.visible = false
	st.add_child(ice)
	var im := _dyn_mat(C_ICE, 1.6, 0.7)
	im.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	im.roughness = 0.05
	_bput(b, _sphere(1.3), im, Vector3(0.0, 0.0, -0.3))
	var crm := _dyn_mat(Color(0.85, 0.97, 1.0), 2.5, 0.85)
	for k in 6:
		var a: float = TAU * float(k) / 6.0
		_bput(b, _cyl(0.0, 0.28, 1.4, 6), crm, Vector3(cos(a) * 0.8, sin(a) * 0.8, -0.5), Vector3(cos(a) * 0.9, 0.0, -sin(a) * 0.9 + a))
	_bcommit(b, ice, "Ice")
	_stump_ice.append(ice)
	_stumps.append(st)


func _setup_archetype_visual_and_weakpoints() -> void:
	if not _weakpoint_areas.is_empty():
		return
	_nozzle_wps.clear()
	for i in HEAD_COUNT:
		# The pressure gauge on the head crown is the weak point; its sphere also covers the jaw core.
		var wp: Area3D = register_weakpoint_area(StringName("Socket_Gauge_%d" % i), GAUGE_WP_R, NOZZLE_MULT, "Weakpoint_Nozzle_%d" % i)
		if wp == null:
			wp = register_weakpoint_area(StringName("Socket_Nozzle_%d" % i), GAUGE_WP_R, NOZZLE_MULT, "Weakpoint_Nozzle_%d" % i)
		if wp != null:
			wp.set_meta(&"hydra_head", i)
		_nozzle_wps.append(wp)
	_core_wp = register_weakpoint_area(&"Socket_Core", 1.2, CORE_MULT, "Weakpoint_Core")
	if _core_wp != null:
		_core_wp.set_meta(&"hydra_core", true)
		set_weakpoint_active(_core_wp, net_phase >= 3)


# ---- arena dressing (local on every peer) ---------------------------------------------

func _build_arena_dressing(root: Node3D) -> void:
	super._build_arena_dressing(root)
	var dark := EnemyFX.hull_material(C_HULL_DARK, 0.5, 0.5)
	var pipe_mat := EnemyFX.hull_material(Color(0.16, 0.2, 0.22), 0.8, 0.35)
	var brass := EnemyFX.hull_material(C_BRASS, 0.9, 0.25)
	var neon := EnemyFX.neon_material(C_NEON, 4.0)
	# flood water plane
	_flood_mat = StandardMaterial3D.new()
	_flood_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flood_mat.albedo_color = Color(0.03, 0.2, 0.38, 0.6)
	_flood_mat.metallic = 0.15
	_flood_mat.roughness = 0.06
	_flood_mat.emission_enabled = true
	_flood_mat.emission = C_WATER
	_flood_mat.emission_energy_multiplier = 0.12
	# Top face only: from below (low cameras, players in the basin) the water must not read as a blue dome.
	_flood_mat.cull_mode = BaseMaterial3D.CULL_BACK
	var flood_disc := _cyl(flood_radius, flood_radius, 0.04, 64)
	flood_disc.cap_bottom = false
	_flood = _mi(root, flood_disc, _flood_mat, Vector3(0.0, 0.1, 0.0), Vector3.ZERO, "FloodPlane")
	_flood.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi(root, _torus(flood_radius - 0.12, flood_radius + 0.12), EnemyFX.neon_material(C_WATER, 2.5), Vector3(0.0, 0.12, 0.0))
	# electric arcs (P3)
	_arcs = Node3D.new()
	_arcs.name = "ShockArcs"
	_arcs.visible = false
	root.add_child(_arcs)
	var arc_mat := _dyn_mat(Color(0.75, 0.9, 1.0), 7.0)
	for k in 14:
		_mi(_arcs, _box(Vector3(0.07, 0.07, 1.0)), arc_mat)
	# Fountain Run splash wall
	_ring_mat = _dyn_mat(C_WATER, 2.4, 0.5)
	var wall := _cyl(1.0, 1.0, 1.0, 64)
	wall.cap_top = false
	wall.cap_bottom = false
	_ring_wall = _mi(root, wall, _ring_mat, Vector3.ZERO, Vector3.ZERO, "SplashRing")
	_ring_wall.visible = false
	_ring_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# dry ledges (real collision so they read as raised safe zones)
	for off: Vector3 in _pad_offsets:
		var pad := StaticBody3D.new()
		pad.name = "DryLedge"
		pad.collision_layer = PhysicsLayersScript.WORLD_STATIC
		pad.collision_mask = 0
		pad.position = off
		root.add_child(pad)
		var pcs := CollisionShape3D.new()
		var pcyl := CylinderShape3D.new()
		pcyl.radius = PAD_R
		pcyl.height = 0.4
		pcs.shape = pcyl
		pcs.position.y = 0.2
		pad.add_child(pcs)
		_mi(pad, _cyl(PAD_R, PAD_R + 0.15, 0.4, 24), dark, Vector3(0.0, 0.2, 0.0))
		_mi(pad, _torus(PAD_R - 0.12, PAD_R + 0.08), EnemyFX.neon_material(C_DRY, 4.0), Vector3(0.0, 0.42, 0.0))
		for g in 3:
			_mi(pad, _box(Vector3(PAD_R * 1.5, 0.03, 0.12)), brass, Vector3(0.0, 0.41, (float(g) - 1.0) * 0.8))
		var lbl := EnemyFX.make_neon_sign("DRY LEDGE", C_DRY, 0.28, true)
		# softer, desaturated in-world label (not debug-loud); alpha pulsed in _process
		var soft: Color = C_DRY.lerp(Color(0.85, 0.95, 0.9), 0.45)
		lbl.modulate = Color(soft.r * 1.25, soft.g * 1.25, soft.b * 1.25, 0.8)
		lbl.outline_size = 8
		lbl.position = Vector3(0.0, 1.1, 0.0)
		pad.add_child(lbl)
		_ledge_labels.append(lbl)
	# radial neon pipes feeding the pump
	var r0: float = 10.6
	var r1: float = maxf(r0 + 4.0, arena_radius - 2.5)
	for k in 4:
		var a: float = deg_to_rad(20.0 + 90.0 * float(k))
		var dirv := Vector3(cos(a), 0.0, sin(a))
		var p := _mi(root, _get_unit_cyl(), pipe_mat)
		_place_segment(p, dirv * r0 + Vector3(0.0, 0.42, 0.0), dirv * r1 + Vector3(0.0, 0.42, 0.0), 0.4)
		var st := _mi(root, _get_unit_cyl(), neon)
		_place_segment(st, dirv * r0 + Vector3(0.0, 0.84, 0.0), dirv * r1 + Vector3(0.0, 0.84, 0.0), 0.06)
		var rr: float = r0 + 1.0
		while rr < r1:
			var fl := _mi(root, _get_unit_cyl(), brass)
			_place_segment(fl, dirv * rr + Vector3(0.0, 0.42, 0.0), dirv * (rr + 0.2) + Vector3(0.0, 0.42, 0.0), 0.5)
			rr += 4.0
	# pressure stacks with gauges and neon cables to the pump
	for k in 3:
		var a2: float = deg_to_rad(65.0 + 120.0 * float(k))
		var dirv2 := Vector3(cos(a2), 0.0, sin(a2))
		var base: Vector3 = dirv2 * arena_radius * 0.8
		_mi(root, _cyl(0.55, 0.62, 4.6, 16), pipe_mat, base + Vector3(0.0, 2.3, 0.0))
		_mi(root, _cyl(0.7, 0.7, 0.3, 16), brass, base + Vector3(0.0, 4.65, 0.0))
		_mi(root, _torus(0.55, 0.72), EnemyFX.neon_material(C_MAGENTA, 4.0), base + Vector3(0.0, 1.6, 0.0))
		_needles.append(_make_gauge(root, base + Vector3(0.0, 3.3, 0.0) - dirv2 * 0.6, -dirv2, 1.2))
		var psi := EnemyFX.make_neon_sign("PSI", C_EYE, 0.45, true)
		psi.position = base + Vector3(0.0, 5.3, 0.0)
		root.add_child(psi)
		var cable := EnemyFX.make_cable(base + Vector3(0.0, 4.4, 0.0), dirv2 * 2.8 + Vector3(0.0, 5.2, 0.0), C_NEON, 0.08, 1.6)
		root.add_child(cable)
	# holo marquee
	_sign = EnemyFX.make_neon_sign("HYDRA PUMP", C_MAGENTA, 2.2, true)
	_sign.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sign.position = Vector3(0.0, 18.6, 0.0)
	root.add_child(_sign)
	var sub := EnemyFX.make_neon_sign("PRESSURE: CRITICAL // STAY HYDRATED", C_NEON, 0.7, true)
	sub.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sub.position = Vector3(0.0, 17.1, 0.0)
	root.add_child(sub)


# ======================================================================================
# animation (all peers, cosmetic)
# ======================================================================================

func _process(delta: float) -> void:
	if _vis == null or not is_instance_valid(_vis) or not is_inside_tree():
		return
	var dt: float = minf(delta, 0.1) if is_finite(delta) else 0.0
	_anim_t += dt
	# far LOD: beyond 150 m from the camera the cosmetic rig updates at ~4 Hz
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and cam.global_position.distance_squared_to(global_position) > FAR_ANIM_DIST_SQ:
		_far_accum += dt
		if _far_accum < 0.25:
			return
		dt = minf(_far_accum, 0.5)
		_far_accum = 0.0
	else:
		_far_accum = 0.0
	_animate(dt, false)


# ---- holo barrier restyle: see-through from inside (fresnel edges + top/bottom bands only) ----

func _build_arena() -> void:
	super._build_arena()
	_restyle_holo()


static func _holo_material(c: Color) -> ShaderMaterial:
	var key: String = c.to_html()
	if _holo_mats.has(key):
		return _holo_mats[key]
	var sh := Shader.new()
	sh.code = HOLO_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter(&"tint", Color(c.r, c.g, c.b, 1.0))
	_holo_mats[key] = m
	return m


func _restyle_holo() -> void:
	if _holo_root == null or not is_instance_valid(_holo_root):
		return
	var mat: ShaderMaterial = _holo_material(arena_accent_color)
	for w: Node in _holo_root.get_children():
		var bar_i: int = 0
		for c: Node in w.get_children():
			var m: MeshInstance3D = c as MeshInstance3D
			if m == null:
				continue
			if m.mesh is QuadMesh:
				m.material_override = mat
			else:
				# keep the floor and top rails, drop the mid-height rail that cut across the view
				if bar_i == 1:
					m.visible = false
				bar_i += 1


func _bez(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u: float = 1.0 - t
	return p0 * (u * u * u) + p1 * (3.0 * u * u * t) + p2 * (3.0 * u * t * t) + p3 * (t * t * t)


func _animate(dt: float, snap: bool) -> void:
	var aux: int = net_aux
	var t: float = _anim_t
	# client weakpoint sync + regrow grow-out
	for i in HEAD_COUNT:
		var alive_now: bool = (aux & (1 << i)) != 0
		var alive_prev: bool = (_prev_aux & (1 << i)) != 0
		if alive_now and not alive_prev:
			_grow[i] = 0.0
		if alive_now != alive_prev and not is_net_authority() and i < _nozzle_wps.size():
			set_weakpoint_active(_nozzle_wps[i], alive_now)
		_grow[i] = 1.0 if snap else move_toward(_grow[i], 1.0, dt / 1.2)
	_prev_aux = aux
	var vis_inv: Basis = _vis.global_transform.basis.orthonormalized().inverse() if _vis.is_inside_tree() else Basis.IDENTITY
	# core rise / iris
	var want_rise: float = 1.0 if net_phase >= 3 else 0.0
	if not _showcase or snap:
		_core_rise = want_rise if snap else move_toward(_core_rise, want_rise, dt / 2.5)
	var cy: float = lerpf(CORE_Y_LOW, CORE_Y_HIGH, _core_rise)
	if _core_root != null:
		_core_root.position = Vector3(0.0, cy + sin(t * 1.4) * 0.15 * _core_rise, 0.0)
		_core_cage.rotation.y = t * 0.8
		var shattered: bool = (aux & AUX_CORE_SHATTER) != 0
		_core_shards.visible = shattered
		_core_shards.rotation.y = -t * 2.0
		_core_mat.emission = Color(1.0, 0.95, 0.9) if shattered else C_ICE
		_core_mat.emission_energy_multiplier = (2.6 + sin(t * 18.0) * 0.9) if shattered else (0.7 + sin(t * 3.0) * 0.25 + _core_rise * 0.5)
	if _core_column != null:
		_core_column.visible = _core_rise > 0.02
		_place_segment(_core_column, Vector3(0.0, 5.6, 0.0), Vector3(0.0, maxf(5.7, cy - 0.9), 0.0), 0.42)
	for p: Node3D in _petals:
		var inward: Vector3 = p.get_meta(&"inward", Vector3.FORWARD)
		var tilt: float = lerpf(-1.12, 0.55, _core_rise)
		p.basis = Basis.looking_at(inward, Vector3.UP) * Basis(Vector3.RIGHT, tilt)
	# body life
	for k in _pistons.size():
		_pistons[k].position.y = 1.0 + (0.5 + 0.5 * sin(t * 4.0 + float(k) * 2.1)) * 0.5
	var pressure: float = 0.3 + 0.17 * float(net_phase) + sin(t * 2.3) * 0.05 + sin(t * 13.0) * 0.015
	for n: Node3D in _needles:
		if n != null:
			n.rotation.z = lerpf(2.1, -2.1, clampf(pressure, 0.0, 1.0))
	if _eye_mat != null:
		var any_aim: bool = (aux & (0b111 << AUX_AIM_SHIFT)) != 0
		_eye_mat.emission_energy_multiplier = (6.0 + 3.0 * absf(sin(t * 12.0))) if any_aim else (3.5 + sin(t * 2.0))
	# hoses / heads
	for i in HEAD_COUNT:
		_animate_head(i, aux, t, dt, snap, vis_inv)
	_animate_arena(aux, t, dt)


func _animate_head(i: int, aux: int, t: float, dt: float, snap: bool, vis_inv: Basis) -> void:
	if i >= _heads.size():
		return
	var alive: bool = (aux & (1 << i)) != 0
	var frozen: bool = (aux & (1 << (3 + i))) != 0
	var aiming: bool = alive and (aux & (1 << (AUX_AIM_SHIFT + i))) != 0
	var firing: bool = alive and (aux & (1 << (AUX_FIRE_SHIFT + i))) != 0
	var a: float = deg_to_rad(HEAD_ANGLES_DEG[i])
	var outv := Vector3(cos(a), 0.0, sin(a))
	var fi: float = float(i)
	# desired local direction
	var want: Vector3
	if aiming or firing:
		want = (vis_inv * jet_dir[i]).normalized()
	else:
		want = (outv * 0.9 + Vector3(sin(t * 0.7 + fi * 2.0) * 0.35, -0.55 + sin(t * 1.1 + fi) * 0.15, cos(t * 0.6 + fi * 1.3) * 0.35)).normalized()
	if snap:
		_head_dir_cur[i] = want
	else:
		_head_dir_cur[i] = _head_dir_cur[i].slerp(want, clampf(dt * (9.0 if (aiming or firing) else 3.0), 0.0, 1.0)).normalized()
	var dir: Vector3 = _head_dir_cur[i]
	var rest := Vector3(outv.x * HEAD_REST_R, HEAD_REST_Y + HEAD_LIFT[i], outv.z * HEAD_REST_R)
	var sway := Vector3(sin(t * 0.9 + fi * 2.1) * 0.85, sin(t * 1.3 + fi) * 0.5, cos(t * 0.8 + fi * 1.7) * 0.85)
	if aiming:
		sway = sway * 0.3 - dir * 1.0   # coil back before the shot
	var head_pos: Vector3 = rest + sway
	if firing:
		head_pos -= dir * (0.4 + 0.18 * sin(t * 40.0))
	# swan-neck curve: rises from the tank port, arches over, and hangs the head toward its target
	var p0 := Vector3(outv.x * 3.0, 4.75, outv.z * 3.0)
	var p1: Vector3 = p0 + outv * 1.4 + Vector3(0.0, 5.2, 0.0)
	var p2: Vector3 = head_pos - dir * 3.6
	var p3: Vector3 = head_pos
	var t_end: float = lerpf(STUMP_T, 1.0, _grow[i]) if alive else STUMP_T
	var segs: Array = _hose_segs[i]
	var prev: Vector3 = p0
	for s in HOSE_SEGS:
		var tt: float = t_end * float(s + 1) / float(HOSE_SEGS)
		var pt: Vector3 = _bez(p0, p1, p2, p3, tt)
		pt += Vector3(sin(t * 1.7 + tt * 5.0 + fi), 0.0, cos(t * 1.3 + tt * 4.0 + fi)) * 0.45 * sin(tt * PI)
		var r: float = lerpf(0.92, 0.66, tt)
		var seg: MeshInstance3D = segs[s]
		_place_segment(seg, prev, pt, r)
		prev = pt
	var end_pt: Vector3 = prev
	var tangent: Vector3 = (end_pt - _bez(p0, p1, p2, p3, maxf(0.0, t_end - 0.06))).normalized()
	var head: Node3D = _heads[i]
	head.visible = alive
	if alive:
		var gk: float = lerpf(0.3, 1.0, _grow[i])
		var hd: Vector3 = dir if _grow[i] >= 0.99 else tangent.slerp(dir, _grow[i])
		head.transform = Transform3D(_look_basis(hd).scaled(Vector3.ONE * gk), end_pt)
	var st: Node3D = _stumps[i]
	st.visible = not alive
	if not alive:
		st.transform = Transform3D(_look_basis(tangent), end_pt)
		_stump_ice[i].visible = frozen
		_stump_sparks[i].visible = not frozen
		if not frozen:
			_stump_sparks[i].rotation.z = t * 9.0
	# nozzle glow: cyan idle, blinking hot red while aiming, white while firing
	var nm: StandardMaterial3D = _nozzle_mats[i]
	var psi: float = 0.35 + 0.08 * sin(t * 2.1 + fi)
	if aiming:
		var blink: float = absf(sin(t * 16.0))
		nm.emission = C_EYE.lerp(Color(1.0, 0.85, 0.6), blink)
		nm.emission_energy_multiplier = 6.0 + 6.0 * blink
		psi = 0.86 + 0.08 * sin(t * 31.0)
	elif firing:
		nm.emission = Color(0.85, 0.97, 1.0)
		nm.emission_energy_multiplier = 9.0
		psi = 1.0 + 0.04 * sin(t * 47.0)
	else:
		nm.emission = C_NEON
		nm.emission_energy_multiplier = 4.0 + sin(t * 3.0 + fi) * 1.2
	if alive and i < _head_needles.size() and _head_needles[i] != null:
		_head_needles[i].rotation.z = lerpf(2.1, -2.1, clampf(psi, 0.0, 1.0))
	# beam + splash
	var beam: Node3D = _beams[i]
	var splash: Node3D = _splashes[i]
	beam.visible = firing
	splash.visible = firing
	if firing and beam.is_inside_tree():
		var o: Vector3 = beam.global_position
		var gd: Vector3 = -beam.global_transform.basis.z.normalized()
		var l: float = _jet_len(o, gd)
		var wob: float = 1.0 + 0.08 * sin(t * 37.0 + fi)
		var parent_scale: float = maxf(0.05, head.global_transform.basis.get_scale().x)
		beam.scale = Vector3(wob, wob, l / parent_scale)
		splash.global_position = Vector3(o.x + gd.x * l, _ground_y() + 0.05, o.z + gd.z * l)
		var sk: float = 1.0 + 0.15 * sin(t * 23.0 + fi)
		splash.scale = Vector3(sk, 0.8 + 0.3 * absf(sin(t * 17.0)), sk)
	# host: keep the head hitbox glued to the animated head
	if i < _head_shapes.size() and _head_shapes[i] != null:
		var hs: CollisionShape3D = _head_shapes[i]
		if head.is_inside_tree() and is_inside_tree():
			hs.position = to_local(head.global_transform * Vector3(0.0, 0.0, HEAD_CENTER_Z))
		var want_disabled: bool = (not alive) or is_dead
		if hs.disabled != want_disabled:
			hs.disabled = want_disabled


func _animate_arena(aux: int, t: float, dt: float) -> void:
	if _flood == null or not is_instance_valid(_flood):
		return
	var live: bool = (aux & AUX_SHOCK_LIVE) != 0
	var arming: bool = (aux & AUX_SHOCK_ARM) != 0
	var charging: bool = (aux & AUX_RING) != 0
	_flood.visible = not is_dead
	if live:
		# Electrified: deep violet water with a flickering blue-white sheen; the arcs carry the read.
		_flood_mat.albedo_color = Color(0.1, 0.08, 0.32, 0.62)
		_flood_mat.emission = Color(0.45, 0.6, 1.0)
		_flood_mat.emission_energy_multiplier = 0.35 + randf() * 0.55
	elif arming:
		var fl: float = 1.0 if fmod(t * 9.0, 1.0) < 0.5 else 0.2
		_flood_mat.albedo_color = Color(0.3, 0.3, 0.1, 0.55)
		_flood_mat.emission = C_SHOCK
		_flood_mat.emission_energy_multiplier = 0.15 + 0.7 * fl
	else:
		_flood_mat.albedo_color = Color(0.03, 0.2, 0.38, 0.6)
		_flood_mat.emission = C_WATER
		_flood_mat.emission_energy_multiplier = (0.2 + 0.5 * absf(sin(t * 10.0))) if charging else (0.12 + 0.05 * sin(t * 1.5))
	# arcs
	_arcs.visible = live and not is_dead
	if _arcs.visible:
		_arc_timer -= dt
		if _arc_timer <= 0.0 or dt == 0.0:
			_arc_timer = 0.07
			for c: Node in _arcs.get_children():
				var m: MeshInstance3D = c as MeshInstance3D
				if m == null:
					continue
				var ang: float = randf() * TAU
				var rad: float = lerpf(3.8, flood_radius - 0.5, sqrt(randf()))
				var a0 := Vector3(cos(ang) * rad, 0.15, sin(ang) * rad)
				var a1: Vector3 = a0 + Vector3(randf_range(-2.5, 2.5), randf_range(0.2, 1.4), randf_range(-2.5, 2.5))
				if _on_dry_pad(_center() + a0):
					a0 += a0.normalized() * (PAD_R + 1.0)
				var l: float = a0.distance_to(a1)
				m.transform = Transform3D(_look_basis(a1 - a0).scaled(Vector3(1.0, 1.0, l)), (a0 + a1) * 0.5)
	# splash ring wall
	var show_ring: bool = false
	var rr: float = RING_START_R
	var rh: float = 1.0
	var ralpha: float = 0.5
	if _ring_hold >= 0.0 and _showcase:
		show_ring = true
		rr = lerpf(RING_START_R, _ring_max_r(), _ring_hold)
		rh = 1.4
	elif _ring_vis_t >= 0.0:
		_ring_vis_t += dt
		var k: float = _ring_vis_t / _ring_vis_dur
		if k >= 1.0:
			_ring_vis_t = -1.0
		else:
			show_ring = true
			rr = lerpf(_ring_vis_from, _ring_vis_to, k)
			rh = lerpf(1.5, 0.7, k)
			ralpha = lerpf(0.6, 0.25, k)
	elif charging:
		show_ring = true
		rr = RING_START_R + 0.2 * sin(t * 20.0)
		rh = 0.6 + 1.2 * absf(sin(t * 6.0))
	_ring_wall.visible = show_ring and not is_dead
	if _ring_wall.visible:
		_ring_wall.scale = Vector3(rr, rh, rr)
		_ring_wall.position.y = rh * 0.5
		_ring_mat.albedo_color = Color(C_WATER.r, C_WATER.g, C_WATER.b, ralpha)
	if _sign != null:
		_sign.modulate.a = 0.75 + 0.25 * (1.0 if fmod(t * 0.7, 1.0) > 0.06 else 0.0)
	for li in _ledge_labels.size():
		var ll: Label3D = _ledge_labels[li]
		if is_instance_valid(ll):
			ll.modulate.a = 0.62 + 0.28 * (0.5 + 0.5 * sin(t * 2.0 + float(li) * 2.1))


# ---- add cap (review P2): live scooter adds <= 4 + (players - 1) ----
var _hydra_adds: Array = []


func _spawn_hydra_adds() -> void:
	if is_dead or not is_net_authority():
		return
	var live: Array = []
	for n: Variant in _hydra_adds:
		if n is Node and is_instance_valid(n) and not _node_is_dead(n):
			live.append(n)
	_hydra_adds = live
	var cap: int = 4 + maxi(0, get_player_count() - 1)
	if _hydra_adds.size() >= cap:
		return
	var got: Variant = spawn_adds(&"scooter", mini(ADD_BASE, cap - _hydra_adds.size()), 14.0)
	if got is Array:
		_hydra_adds.append_array(got)
