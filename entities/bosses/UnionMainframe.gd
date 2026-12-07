extends "res://entities/bosses/BossBase.gd"
## UNION MAINFRAME: landmark boss @ Purdue Memorial Union (GDD §4 boss 5). Registry id: union_mainframe.
## Script-only, procedural. A monolith server core with a giant cyan "eye" screen, fed by 3 server stacks.
## 7000 HP total = 3 server stacks x 1500 (routed into the boss HP bar) + core 2500.
##
## Phases are MECHANIC-driven (_check_phase is overridden; phase_thresholds are informational only):
##  P1 "Server Stacks": 3 separate stack hitboxes (StaticBody3D, ENEMIES_NPCS layer, apply_damage -> boss HP).
##     Each stack runs a robot buff while alive for every robot in the arena: SHIELDS (+60 max shield, regen),
##     HASTE (move_speed x1.35), REGEN (4% max HP/s). Destroying a stack strips its buff + sparking death.
##     The core is invulnerable ("ACCESS DENIED"). Pop-Up Ad Barrage: 5-bolt fan (line telegraph first).
##  P2 "Firewall" (all stacks dead): laser grid ring + blocking collider around the core. Two hack terminals
##     (interact / interact_hold) must be held at the same time for HACK_TIME_SEC; solo: "Pete-Bot" auto-holds
##     the other one. "Chick-fil-A Queue": a conveyor delivers delivery_bot adds periodically. Firewall Ping.
##  P3 "Blue Screen" (firewall hacked): the core hovers and chases. Eye weakpoint 2.5x. Blue Screen nova every
##     NOVA_INTERVAL_SEC: telegraphed 2.2 s charge; players LOOKING at it (dot(aim, dir to core) >= 0.3) get
##     apply_screen_effect(&"blue_screen", 2.0). Look away to dodge. EMP / any quickhack interrupts the charge.
## net_aux bits: 0-2 stack alive mask, 3 terminal A held, 4 terminal B held, 5-11 hack progress 0..100,
##     12 nova charging, 13 firewall down, 14 solo Pete-Bot auto-hold.
## Host test/debug API: damage_stack(i, ...), terminal_interact(i, actor, holding), get_terminal_position(i),
##     get_stack_body(i), stacks_alive(), is_firewall_down(), get_hack_progress(), is_nova_charging(),
##     debug_start_nova(), debug_set_phase(n), debug_showcase().

# ---- GDD tuning --------------------------------------------------------------------------
const UM_MAX_HP: float = 7000.0
const UM_BOUNTY: int = 500   # kill bounty (same convention as Carillon); 1,500 BB/player boss payout is Match's
const STACK_SHARE: float = 1500.0 / 7000.0
const CORE_SHARE: float = 2500.0 / 7000.0
const STACK_COUNT: int = 3
const STACK_RADIUS: float = 9.0
const STACK_WP_MULT: float = 2.0
const CORE_WP_MULT: float = 2.5
const BUFF_TICK_SEC: float = 0.5
const BUFF_SHIELD_BONUS: float = 60.0
const BUFF_SHIELD_REGEN: float = 20.0
const BUFF_HASTE_MULT: float = 1.35
const BUFF_REGEN_FRAC: float = 0.04
const TERM_OFFSET: float = 14.0
const TERM_RANGE: float = 3.5
const HACK_TIME_SEC: float = 4.0
const HACK_DECAY_PER_SEC: float = 0.15
const GRID_RADIUS: float = 5.6   # clears the colossus (pods + tentacles, UM_HALF_W 3.9)
const GRID_HEIGHT: float = 5.6
const QUEUE_INTERVAL_SEC: float = 10.0
const QUEUE_MAX_ALIVE: int = 8
const P1_ADDS_INTERVAL_SEC: float = 25.0
const P1_ADDS_MAX_ALIVE: int = 6
const BARRAGE_INTERVAL_SEC: float = 4.5
const BARRAGE_WARN_SEC: float = 0.6
const BARRAGE_DAMAGE: float = 15.0
const BARRAGE_SPEED: float = 24.0
const PING_INTERVAL_SEC: float = 5.0
const PING_WARN_SEC: float = 1.0
const PING_DAMAGE: float = 24.0
const P3_SPEED: float = 5.0
const P3_BOLT_INTERVAL_SEC: float = 1.6
const P3_BOLT_DAMAGE: float = 18.0
const NOVA_INTERVAL_SEC: float = 14.0
const NOVA_FIRST_SEC: float = 6.0
const NOVA_WARN_SEC: float = 2.2
const NOVA_RANGE: float = 45.0
const NOVA_LOOK_DOT: float = 0.3
const NOVA_BLIND_SEC: float = 2.0
const EYE_Y: float = 6.0

# ---- net_aux bits -------------------------------------------------------------------------
const AUX_STACK_MASK: int = 0x7
const AUX_TERM_A: int = 1 << 3
const AUX_TERM_B: int = 1 << 4
const AUX_PROG_SHIFT: int = 5
const AUX_PROG_MASK: int = 0x7F
const AUX_NOVA: int = 1 << 12
const AUX_FW_DOWN: int = 1 << 13
const AUX_SOLO: int = 1 << 14

const CYAN: Color = Color(0.1, 0.9, 1.0)
const MAGENTA: Color = Color(1.0, 0.18, 0.75)
const LIME: Color = Color(0.35, 1.0, 0.35)
const BSOD_BLUE: Color = Color(0.1, 0.35, 1.0)
const ALERT_RED: Color = Color(1.0, 0.15, 0.1)
const GOLD: Color = Color(1.0, 0.75, 0.15)
const STACK_COLORS: Array[Color] = [Color(0.1, 0.9, 1.0), Color(1.0, 0.18, 0.75), Color(0.35, 1.0, 0.35)]
const STACK_NAMES: Array[String] = ["SHIELDS.SYS", "HASTE.EXE", "REGEN.DLL"]
const STACK_BUFFS: Array[StringName] = [&"shields", &"haste", &"regen"]


## Server stack hitbox: separate body, routes all damage into the boss (WeaponContext finds apply_damage here).
class ServerStack extends StaticBody3D:
	var boss: Node = null
	var index: int = 0
	var is_dead: bool = false

	func is_alive() -> bool:
		return not is_dead

	func apply_damage(amount: float, arg2: Variant = Vector3.ZERO, arg3: Variant = null, arg4: Variant = &"kinetic", is_weakpoint: bool = false) -> float:
		if is_dead or boss == null or not is_instance_valid(boss):
			return 0.0
		var hit_pos: Vector3 = global_position + Vector3(0.0, 2.0, 0.0)
		var dtype: StringName = &"kinetic"
		var src: Node = arg3 as Node if (arg3 is Node and is_instance_valid(arg3)) else null
		if arg2 is StringName or arg2 is String:
			dtype = StringName(arg2)
			if arg4 is Vector3:
				hit_pos = arg4
		else:
			if arg2 is Vector3 and arg2 != Vector3.ZERO:
				hit_pos = arg2
			if arg4 is StringName or arg4 is String:
				dtype = StringName(arg4)
		return float(boss.call(&"damage_stack", index, amount, hit_pos, src, dtype, is_weakpoint))

	func apply_weakpoint_damage(amount: float, _weakpoint_area: Variant = null, hit_pos: Vector3 = Vector3.ZERO, source: Node = null, damage_type: StringName = &"kinetic") -> float:
		if is_dead or boss == null or not is_instance_valid(boss):
			return 0.0
		var hp_pos: Vector3 = hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0.0, 2.4, 0.0)
		return float(boss.call(&"damage_stack", index, amount, hp_pos, source, damage_type, true))

	func apply_emp(_duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
		if damage > 0.0 and not is_dead and boss != null and is_instance_valid(boss):
			boss.call(&"damage_stack", index, damage, global_position + Vector3(0.0, 2.0, 0.0), source, &"emp", false)

	func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
		if is_dead or boss == null or not is_instance_valid(boss):
			return false
		return bool(boss.call(&"stack_quickhack", index, hack_id, source, params))


## Firewall override terminal (P2). PlayerController.try_interact resolves it via INTERACT_HACK + group interactable.
class HackTerminal extends StaticBody3D:
	var boss: Node = null
	var index: int = 0

	func interact(actor: Node = null) -> void:
		if boss != null and is_instance_valid(boss):
			boss.call(&"terminal_interact", index, actor, true)

	func interact_hold(actor: Node = null, _delta: float = 0.0) -> void:
		if boss != null and is_instance_valid(boss):
			boss.call(&"terminal_interact", index, actor, true)

	func interact_release(actor: Node = null) -> void:
		if boss != null and is_instance_valid(boss):
			boss.call(&"terminal_interact", index, actor, false)

	func on_interact_hold(peer_id: int, _sub_id: int = 0, holding: bool = true) -> void:
		if boss != null and is_instance_valid(boss):
			boss.call(&"terminal_interact_peer", index, peer_id, holding)

	func can_interact(_actor: Node = null) -> bool:
		return boss != null and is_instance_valid(boss) and int(boss.get(&"net_phase")) == 2

	func get_interaction_prompt() -> String:
		return "HOLD [E]  OVERRIDE FIREWALL NODE %s" % ("A" if index == 0 else "B")


# ---- public (tests / debug) ------------------------------------------------------------------
var adds_enabled: bool = true
var nova_casts: int = 0
var nova_interrupts: int = 0
var last_nova_blinded: Array = []
var last_nova_spared: Array = []
var phases_entered: Array[int] = []
var adds_spawned: int = 0

# ---- host state ----------------------------------------------------------------------------
var _um_capture: bool = false
var _stack_hp: Array[float] = [1.0, 1.0, 1.0]
var _firewall_down: bool = false
var _term_actor: Array = [null, null]
var _term_held: Array[bool] = [false, false]
var _solo_assist: bool = false
var _hack_progress: float = 0.0
var _nova_charging: bool = false
var _nova_t: float = 0.0
var _nova_timer: float = NOVA_FIRST_SEC
var _buff_timer: float = 0.0
var _buffed: Dictionary = {}   # instance_id -> enemy node
var _adds: Array = []
var _queue_timer: float = 3.0
var _p1_adds_timer: float = 8.0
var _um_routing: bool = false
var _deny_cd: float = 0.0

# ---- weakpoints ----------------------------------------------------------------------------
var _core_area: Area3D = null
var _core_wp_state: int = -1

# ---- visuals -------------------------------------------------------------------------------
var _stacks: Array = []          # ServerStack bodies
var _stack_vis: Array = []       # [{root, leds:Array[mat], label, icon, beam, dead:bool, spark_t}]
var _stack_vis_mask: int = 7
var _fw_root: Node3D = null
var _fw_body: StaticBody3D = null
var _fw_bars: Array = []
var _terminals: Array = []       # HackTerminal bodies
var _term_vis: Array = []        # [{lamp_mat, label, pete}]
var _conveyor_root: Node3D = null
var _conveyor_items: Array = []
var _v_core: Node3D = null
var _v_eye_mat: StandardMaterial3D = null
var _v_eye_label: Label3D = null
var _v_hover: Array = []
var _v_thruster: MeshInstance3D = null
var _v_light: OmniLight3D = null
var _v_nova_ring: MeshInstance3D = null
var _m_trim: StandardMaterial3D = null
var _um_fans: Array[Node3D] = []
var _led_mats: Array = []        # [StandardMaterial3D, base_energy, phase_offset]
var _um_rack_mats: Dictionary = {}   # colour html -> shared LED mats for arena racks
var _fx_root: Node3D = null
var _fx: Array = []              # [{node, t, dur, kind, r}]
var _sparks: Array = []          # [{node, t}]
var _vis_t: float = 0.0
var _vis_hover: float = 0.0


func _init() -> void:
	super._init()
	enemy_type = &"union_mainframe"
	registry_id = &"union_mainframe"
	enemy_display_name = "UNION MAINFRAME"
	boss_display_name = "UNION MAINFRAME"
	max_hp = UM_MAX_HP
	max_shield = 0.0
	bounty_credits = UM_BOUNTY
	phase_thresholds = [0.36, 0.18]   # informational: phases are mechanic-driven (see _check_phase)
	taunt_pool = &"boss_union"
	move_speed = P3_SPEED
	preferred_range = 13.0
	detection_range = 90.0
	default_weakpoint_multiplier = CORE_WP_MULT
	can_be_staggered = false
	death_despawn_delay_sec = 5.0
	arena_neon_color = GOLD
	arena_accent_color = CYAN


func _ready() -> void:
	if get_node_or_null("BodyCollisionShape") == null:
		var cs := CollisionShape3D.new()
		cs.name = "BodyCollisionShape"
		var box := BoxShape3D.new()
		box.size = Vector3(4.4, 8.2, 3.2)   # head unit 4.3 x 3.1, crown at 8.3 m
		cs.shape = box
		cs.position = Vector3(0.0, 4.1, 0.0)
		add_child(cs)
		# Shoulder rack pods + outboard blades are hittable too (x +-5.0, y 5.0..8.9).
		var cs2 := CollisionShape3D.new()
		cs2.name = "PodCollisionShape"
		var box2 := BoxShape3D.new()
		box2.size = Vector3(9.4, 3.8, 2.8)
		cs2.shape = box2
		cs2.position = Vector3(0.0, 6.9, 0.0)
		add_child(cs2)
	super._ready()
	_um_pack_aux()


func _boss_spawn_options(opts: Dictionary) -> void:
	_um_capture = bool(opts.get("capture", false))


func knockback_scale() -> float:
	return 0.05 if net_phase >= 3 else 0.0


func _death_scrap_color() -> Color:
	return CYAN


# =============================================================================================
# Public API
# =============================================================================================

func stacks_alive() -> int:
	var m: int = _stack_mask()
	return (m & 1) + ((m >> 1) & 1) + ((m >> 2) & 1)


func is_stack_alive(i: int) -> bool:
	return i >= 0 and i < STACK_COUNT and (_stack_mask() & (1 << i)) != 0


func get_stack_body(i: int) -> Node3D:
	return _stacks[i] as Node3D if i >= 0 and i < _stacks.size() else null


func get_stack_hp_ratio(i: int) -> float:
	return _stack_hp[i] if i >= 0 and i < STACK_COUNT else 0.0


func get_core_area() -> Area3D:
	return _core_area


func is_firewall_down() -> bool:
	if is_net_authority():
		return _firewall_down
	return (net_aux & AUX_FW_DOWN) != 0


func get_hack_progress() -> float:
	if is_net_authority():
		return _hack_progress
	return float((net_aux >> AUX_PROG_SHIFT) & AUX_PROG_MASK) / 100.0


func is_nova_charging() -> bool:
	if is_net_authority():
		return _nova_charging
	return (net_aux & AUX_NOVA) != 0


func get_terminal_position(i: int) -> Vector3:
	var c: Vector3 = _um_center()
	return c + Vector3(-TERM_OFFSET if i == 0 else TERM_OFFSET, 0.0, 0.0)


func get_terminal(i: int) -> Node3D:
	return _terminals[i] as Node3D if i >= 0 and i < _terminals.size() else null


func get_conveyor_end() -> Vector3:
	return _um_center() + Vector3(0.0, 0.0, -(GRID_RADIUS + 4.5))


func _stack_mask() -> int:
	if is_net_authority():
		var m: int = 0
		for i in STACK_COUNT:
			if _stack_hp[i] > 0.0:
				m |= 1 << i
		return m
	return net_aux & AUX_STACK_MASK


func _um_center() -> Vector3:
	var c: Vector3 = arena_center if arena_center.is_finite() else (global_position if is_inside_tree() else position)
	if is_inside_tree():
		c.y = global_position.y if net_phase < 3 else c.y
	return c


func _eye_pos() -> Vector3:
	return global_position + Vector3(0.0, EYE_Y + _vis_hover, 0.0)


# =============================================================================================
# Phases (mechanic-driven)
# =============================================================================================

func _check_phase() -> void:
	if is_dead or max_hp <= 0.0:
		return
	var want: int = 1
	if _stack_mask() == 0:
		want = 2
		if _firewall_down:
			want = 3
	while net_phase < want:
		net_phase += 1
		emit_boss_health(net_phase)
		_apply_phase_visuals(net_phase)
		try_taunt(&"phase", 1.0)


## Host: force the mechanics that lead to phase n (kills stacks, drops the firewall). Clients: base behaviour.
func debug_set_phase(n: int) -> void:
	n = clampi(n, 1, phase_count())
	if not is_net_authority():
		super.debug_set_phase(n)
		return
	if n >= 2:
		for i in STACK_COUNT:
			if _stack_hp[i] > 0.0:
				_stack_hp[i] = 0.0
				_um_on_stack_destroyed(i, false)
		hp = minf(hp, max_hp * CORE_SHARE)
	if n >= 3:
		_firewall_down = true
	_um_pack_aux()
	_check_phase()


func _on_phase_entered(phase: int) -> void:
	phases_entered.append(phase)
	match phase:
		1:
			_um_build_stacks()
		2:
			_um_sync_stack_visuals(true)
			_um_build_firewall()
			_um_build_terminals()
			_um_build_conveyor()
		3:
			_um_remove_firewall()
	_um_apply_wp()
	if not is_net_authority():
		return
	match phase:
		2:
			hp = minf(hp, max_hp * CORE_SHARE)
			_hack_progress = 0.0
			_queue_timer = 3.0
			_um_strip_all_buffs()
			net_sfx(&"boss_phase", _eye_pos(), 2.0)
		3:
			_nova_timer = NOVA_FIRST_SEC
			_nova_charging = false
			_term_actor = [null, null]
			_term_held = [false, false]
			set_ai_state(AIState.SPECIAL, 1.2)
			net_sfx(&"boss_phase", _eye_pos(), 3.0)
			net_fx(&"um_fwdown", _um_center())
	_um_pack_aux()


func _um_apply_wp() -> void:
	var on: bool = net_phase >= 3 and not is_dead
	var s: int = 1 if on else 0
	if s != _core_wp_state:
		_core_wp_state = s
		set_weakpoint_active(_core_area, on)


func _setup_archetype_visual_and_weakpoints() -> void:
	_core_area = register_weakpoint_area(&"Socket_Core", UM_CORE_R, CORE_WP_MULT, "Weakpoint_MainframeEye")
	_core_wp_state = -1
	_um_apply_wp()


# =============================================================================================
# Damage routing
# =============================================================================================

## P1/P2: the core itself is invulnerable (stacks take damage via damage_stack). P3: normal damage.
func _apply_damage_impl(amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if not is_net_authority() or is_dead or _um_routing or not is_finite(amount) or amount <= 0.0:
		return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)
	if net_phase < 3:
		_pending_weakpoint_area = null
		if _deny_cd <= 0.0:
			_deny_cd = 0.5
			net_fx(&"um_deny", hit_pos if hit_pos.is_finite() else _eye_pos())
		return 0.0
	return super._apply_damage_impl(amount, hit_pos, source, damage_type, is_weakpoint)


## Host: damage a server stack. Damage flows through the normal EnemyBase pipeline (hit flash, HUD numbers,
## overwhelmed/brittle) but is clamped to the stack's remaining share so overflow never reaches the core.
func damage_stack(i: int, amount: float, hit_pos: Vector3, source: Node, damage_type: StringName, is_weakpoint: bool) -> float:
	if not is_net_authority() or is_dead or i < 0 or i >= STACK_COUNT:
		return 0.0
	if _stack_hp[i] <= 0.0 or not is_finite(amount) or amount <= 0.0:
		return 0.0
	var amt: float = amount * (STACK_WP_MULT if is_weakpoint else 1.0)
	var stack_max: float = maxf(1.0, max_hp * STACK_SHARE)
	var left_abs: float = _stack_hp[i] * stack_max
	var floor_hp: float = maxf(1.0, hp - left_abs)
	var hp0: float = hp
	_um_routing = true
	super._apply_damage_impl(amt, hit_pos, source, damage_type, false)
	_um_routing = false
	if hp < floor_hp:
		hp = floor_hp
	var dealt: float = maxf(0.0, hp0 - hp)
	_stack_hp[i] = maxf(0.0, (left_abs - dealt) / stack_max)
	if _stack_hp[i] <= 0.0005:
		_stack_hp[i] = 0.0
		hp = floor_hp
		_um_on_stack_destroyed(i, true)
	emit_boss_health(net_phase)
	_um_pack_aux()
	_check_phase()
	return dealt


func stack_quickhack(i: int, hack_id: StringName, source: Node, params: Dictionary) -> bool:
	if hack_id == SchemasScript.HACK_SHORT_CIRCUIT:
		var dmg: float = _safe_param_float(params, "damage", SHORT_CIRCUIT_DAMAGE, 0.0)
		damage_stack(i, dmg, get_stack_body(i).global_position + Vector3(0, 2, 0) if get_stack_body(i) != null else _eye_pos(), source, &"emp", false)
		return true
	return false


## Never die while routing stack damage (the refund below restores the core share).
func _die(was_weakpoint_kill: bool, source: Node) -> void:
	if _um_routing:
		return
	super._die(was_weakpoint_kill, source)


func apply_emp(duration_sec: float, damage: float = 0.0, source: Node = null) -> void:
	var was_charging: bool = _nova_charging
	super.apply_emp(duration_sec, damage, source)
	if was_charging and is_net_authority() and not is_dead:
		_um_interrupt_nova(source)


func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	var was_charging: bool = _nova_charging
	var r: bool = super.apply_quickhack(hack_id, source, params)
	if was_charging and _nova_charging and is_net_authority() and not is_dead:
		_um_interrupt_nova(source)
		return true
	return r or was_charging


func _um_on_stack_destroyed(i: int, loud: bool) -> void:
	_um_strip_buff(STACK_BUFFS[i])
	var body: Node3D = get_stack_body(i)
	var p: Vector3 = body.global_position + Vector3(0, 2.5, 0) if body != null else _eye_pos()
	if loud:
		explode_at(p, 3.5, 0.0, &"emp", STACK_COLORS[i])
		net_sfx(&"boss_part_destroyed", p, 2.0)
		try_taunt(&"hurt", 1.0)
	_um_sync_stack_visuals(not loud)


# =============================================================================================
# Host tick
# =============================================================================================

func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)
		return
	super._physics_process(delta)
	if not is_dead and is_finite(delta) and delta > 0.0:
		_um_host_tick(minf(delta, 0.1))


## Host: work that keeps running even when the core is stunned: buffs, terminals, conveyor, nova charge.
func _um_host_tick(dt: float) -> void:
	_deny_cd = maxf(0.0, _deny_cd - dt)
	_buff_timer -= dt
	if _buff_timer <= 0.0:
		_buff_timer = BUFF_TICK_SEC
		_um_tick_buffs(BUFF_TICK_SEC)
	_um_prune_adds()
	# While stunned (EMP/stagger/brittle), the boss-driven add timers and nova charge freeze; they resume afterwards.
	var sched_frozen: bool = is_scheduler_frozen()
	match net_phase:
		1:
			if fight_active and adds_enabled and not sched_frozen:
				_p1_adds_timer -= dt
				if _p1_adds_timer <= 0.0:
					_p1_adds_timer = P1_ADDS_INTERVAL_SEC
					if _adds.size() < P1_ADDS_MAX_ALIVE:
						_um_spawn_adds(2, _um_center(), 14.0)
		2:
			_um_tick_terminals(dt)
			if fight_active and adds_enabled and not sched_frozen:
				_queue_timer -= dt
				if _queue_timer <= 0.0:
					_queue_timer = QUEUE_INTERVAL_SEC
					if _adds.size() < QUEUE_MAX_ALIVE:
						_um_spawn_adds(2, get_conveyor_end(), 2.5)
						net_fx(&"um_order", get_conveyor_end())
		3:
			if _nova_charging and not sched_frozen:
				_nova_t += dt
				if _nova_t >= NOVA_WARN_SEC:
					_um_nova_fire()
	_um_pack_aux()


func _um_spawn_adds(n: int, center: Vector3, radius: float) -> void:
	var got: Array = spawn_adds(&"delivery_bot", n, radius, center)
	for a: Variant in got:
		if a is Node and is_instance_valid(a):
			_adds.append(a)
			adds_spawned += 1


func _um_prune_adds() -> void:
	var i: int = _adds.size() - 1
	while i >= 0:
		var a: Variant = _adds[i]
		if not (a is Node) or not is_instance_valid(a) or _as_bool((a as Node).get(&"is_dead")):
			_adds.remove_at(i)
		i -= 1


func _boss_tick(delta: float, target: Node3D) -> void:
	if net_phase < 3:
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
		if target != null and is_instance_valid(target):
			safe_look_at_horizontal(target.global_position, delta, 1.2)
	if not fight_active or target == null or not is_instance_valid(target):
		return
	match net_phase:
		1:
			if cooldown_ready(&"barrage"):
				start_cooldown(&"barrage", BARRAGE_INTERVAL_SEC)
				_um_barrage(target)
		2:
			if cooldown_ready(&"ping"):
				start_cooldown(&"ping", PING_INTERVAL_SEC)
				_um_ping(target)
		3:
			_um_p3_move(delta, target)
			if not _nova_charging:
				_nova_timer -= delta
				if _nova_timer <= 0.0:
					_um_start_nova()
				elif cooldown_ready(&"bolt"):
					start_cooldown(&"bolt", P3_BOLT_INTERVAL_SEC)
					_um_packet_bolt(target)


func _um_aim_at(target: Node3D) -> Vector3:
	return target.global_position + Vector3(0.0, 1.1, 0.0)


## P1 "Pop-Up Ad Barrage": laser-pointer telegraph, then a 5-bolt magenta fan.
func _um_barrage(target: Node3D) -> void:
	var from: Vector3 = _eye_pos()
	var to: Vector3 = _um_aim_at(target)
	telegraph_line(from, to, BARRAGE_WARN_SEC, MAGENTA, 0.06)
	set_ai_state(AIState.TELEGRAPH, BARRAGE_WARN_SEC)
	net_sfx(&"enemy_charge", from, 0.0)
	try_taunt(&"attack", 0.25)
	after(BARRAGE_WARN_SEC, func() -> void: _um_fire_fan(from, to, 5, deg_to_rad(11.0), BARRAGE_DAMAGE, MAGENTA))


func _um_fire_fan(from: Vector3, to: Vector3, n: int, step: float, dmg: float, col: Color) -> void:
	if is_dead:
		return
	var dir: Vector3 = safe_direction_to(from, to)
	if dir == Vector3.ZERO:
		return
	set_ai_state(AIState.ATTACK, 0.4)
	for k in n:
		var a: float = (float(k) - float(n - 1) * 0.5) * step
		var d: Vector3 = dir.rotated(Vector3.UP, a)
		fire_projectile(from + d * 1.4, d * BARRAGE_SPEED, dmg, {"kind": &"bolt", "color": col, "size": 1.6})
	net_sfx(&"enemy_shoot", from, 0.0)


## P2 "Firewall Ping": a slow red laser lock over the grid, then a hitscan packet.
func _um_ping(target: Node3D) -> void:
	var from: Vector3 = global_position + Vector3(0.0, GRID_HEIGHT + 2.2, 0.0)
	var to: Vector3 = _um_aim_at(target)
	telegraph_line(from, to, PING_WARN_SEC, ALERT_RED, 0.05)
	set_ai_state(AIState.TELEGRAPH, PING_WARN_SEC)
	after(PING_WARN_SEC, func() -> void: _um_ping_fire(from, target))


func _um_ping_fire(from: Vector3, target: Node3D) -> void:
	if is_dead or target == null or not is_instance_valid(target):
		return
	var to: Vector3 = _um_aim_at(target)
	var dir: Vector3 = safe_direction_to(from, to)
	fire_hitscan(from, from + dir * (from.distance_to(to) + 6.0), PING_DAMAGE, {"color": ALERT_RED, "width": 0.08})
	set_ai_state(AIState.ATTACK, 0.3)


func _um_packet_bolt(target: Node3D) -> void:
	var from: Vector3 = _eye_pos()
	var to: Vector3 = _um_aim_at(target)
	var d: Vector3 = safe_direction_to(from, to)
	if d == Vector3.ZERO:
		return
	fire_projectile(from + d * 1.5, d * 26.0, P3_BOLT_DAMAGE, {"kind": &"orb", "color": BSOD_BLUE, "size": 1.8})
	net_sfx(&"enemy_shoot", from, 0.0)


func _um_p3_move(delta: float, target: Node3D) -> void:
	var my: Vector3 = global_position
	var tp: Vector3 = target.global_position
	var to := Vector3(tp.x - my.x, 0.0, tp.z - my.z)
	var dist: float = to.length()
	var want := Vector3.ZERO
	if dist > 16.0:
		want = to / maxf(dist, 0.01)
	elif dist < 10.0:
		want = -to / maxf(dist, 0.01)
	else:
		want = Vector3(-to.z, 0.0, to.x).normalized() * 0.5 * (1.0 if fmod(_boss_time, 12.0) < 6.0 else -1.0)
	if arena_center.is_finite():
		var from_c := Vector3(my.x - arena_center.x, 0.0, my.z - arena_center.z)
		var dc: float = from_c.length()
		if dc > arena_radius - 5.0 and dc > 0.01:
			var in_n: Vector3 = -from_c / dc
			var outward: float = want.dot(-in_n)
			if outward > 0.0:
				want += in_n * outward
			want += in_n * 0.5
	if want.length() > 1.0:
		want = want.normalized()
	var spd: float = get_effective_move_speed()
	velocity.x = move_toward(velocity.x, want.x * spd, 10.0 * delta)
	velocity.z = move_toward(velocity.z, want.z * spd, 10.0 * delta)
	safe_look_at_horizontal(tp, delta, 2.5)


# ---- Blue Screen nova ------------------------------------------------------------------------

func debug_start_nova() -> void:
	if is_net_authority() and not is_dead:
		_um_start_nova()


func _um_start_nova() -> void:
	_nova_charging = true
	_nova_t = 0.0
	_nova_timer = NOVA_INTERVAL_SEC
	var g: Vector3 = global_position
	telegraph_circle(g, 14.0, NOVA_WARN_SEC, BSOD_BLUE)
	set_ai_state(AIState.TELEGRAPH, NOVA_WARN_SEC)
	net_sfx(&"boss_charge", _eye_pos(), 3.0)
	net_fx(&"um_nova_warn", g, Vector3.ZERO, NOVA_WARN_SEC)
	try_taunt(&"attack", 1.0)
	_um_pack_aux()


func _um_nova_fire() -> void:
	_nova_charging = false
	nova_casts += 1
	last_nova_blinded.clear()
	last_nova_spared.clear()
	var c: Vector3 = _eye_pos()
	for p: Node3D in get_target_players():
		if p == null or not is_instance_valid(p):
			continue
		if p.global_position.distance_to(c) > NOVA_RANGE:
			continue
		if _um_is_looking_at(p, c):
			last_nova_blinded.append(p)
			if p.has_method(&"apply_screen_effect"):
				p.call(&"apply_screen_effect", &"blue_screen", NOVA_BLIND_SEC)
		else:
			last_nova_spared.append(p)
	set_ai_state(AIState.ATTACK, 0.6)
	net_fx(&"um_nova", global_position, Vector3.ZERO, NOVA_RANGE)
	net_sfx(&"boss_nova", c, 4.0)
	_um_pack_aux()


## True if the player is facing the core (dot(aim forward, dir to core) >= NOVA_LOOK_DOT).
## Uses PlayerController.get_aim_direction() when available (remote players: host-side estimate).
func _um_is_looking_at(p: Node3D, c: Vector3) -> bool:
	var fwd: Vector3 = Vector3.ZERO
	if p.has_method(&"get_aim_direction"):
		var v: Variant = p.call(&"get_aim_direction")
		if v is Vector3:
			fwd = v
	if fwd.length_squared() < 0.0001:
		fwd = -p.global_transform.basis.z
	fwd = fwd.normalized()
	var eye: Vector3 = p.global_position + Vector3(0.0, 1.6, 0.0)
	var dir: Vector3 = safe_direction_to(eye, c)
	return fwd.dot(dir) >= NOVA_LOOK_DOT


func _um_interrupt_nova(_source: Node) -> void:
	if not _nova_charging:
		return
	_nova_charging = false
	nova_interrupts += 1
	_nova_timer = NOVA_INTERVAL_SEC * 0.7
	set_ai_state(AIState.STUNNED, 1.5)
	net_fx(&"um_fizzle", _eye_pos())
	net_sfx(&"boss_stagger", _eye_pos(), 2.0)
	try_taunt(&"hurt", 1.0)
	_um_pack_aux()


# ---- terminals ---------------------------------------------------------------------------------

## Host: a player latches onto (holding = true) or releases a terminal. The latch persists while the actor
## stays alive within TERM_RANGE (works with tap-interact and hold-interact styles).
func terminal_interact(i: int, actor: Node, holding: bool = true) -> void:
	if not is_net_authority() or i < 0 or i > 1 or net_phase != 2:
		return
	if holding:
		if actor is Node3D and is_instance_valid(actor):
			_term_actor[i] = actor
			net_fx(&"um_term", get_terminal_position(i), Vector3.ZERO, float(i))
	elif _term_actor[i] == actor:
		_term_actor[i] = null


func terminal_interact_peer(i: int, peer_id: int, holding: bool) -> void:
	if not is_inside_tree():
		return
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if p is Node3D and (("peer_id" in p and int(p.get("peer_id")) == peer_id) or String(p.name).to_int() == peer_id):
			terminal_interact(i, p, holding)
			return


func _um_term_actor_valid(i: int) -> bool:
	var a: Variant = _term_actor[i]
	if not (a is Node3D) or not is_instance_valid(a):
		_term_actor[i] = null
		return false
	var n: Node3D = a as Node3D
	if not n.is_inside_tree() or (n.has_method(&"is_alive") and not _as_bool(n.call(&"is_alive"))):
		_term_actor[i] = null
		return false
	var tp: Vector3 = get_terminal_position(i)
	if Vector2(n.global_position.x - tp.x, n.global_position.z - tp.z).length() > TERM_RANGE:
		_term_actor[i] = null
		return false
	return true


func _um_tick_terminals(dt: float) -> void:
	if _firewall_down:
		return
	var a: bool = _um_term_actor_valid(0)
	var b: bool = _um_term_actor_valid(1)
	# Alive (targetable) players, not connected ones: 2 connected + 1 respawning must not softlock the terminals.
	_solo_assist = get_target_players().size() <= 1
	if _solo_assist:
		# "Pete-Bot" (a reprogrammed Purdue Pete unit) holds whichever terminal the solo player isn't on.
		if a and not b:
			b = true
		elif b and not a:
			a = true
	_term_held = [a, b]
	if a and b:
		_hack_progress = minf(1.0, _hack_progress + dt / HACK_TIME_SEC)
	else:
		_hack_progress = maxf(0.0, _hack_progress - dt * HACK_DECAY_PER_SEC)
	if _hack_progress >= 1.0:
		_firewall_down = true
		_um_pack_aux()
		_check_phase()


# ---- buffs -------------------------------------------------------------------------------------

func _um_tick_buffs(tick: float) -> void:
	if not is_inside_tree():
		return
	var mask: int = _stack_mask()
	if mask == 0 and _buffed.is_empty():
		return
	var c: Vector3 = _um_center()
	var r: float = arena_radius + 15.0
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if n == self or not (n is Node3D) or not is_instance_valid(n):
			continue
		if _as_bool(n.get(&"is_dead")) or _as_bool(n.get(&"is_boss")):
			continue
		if n.has_method(&"is_player_faction") and _as_bool(n.call(&"is_player_faction")):
			_um_unbuff(n, &"")
			continue
		var in_range: bool = (n as Node3D).global_position.distance_to(c) <= r
		if not in_range:
			_um_unbuff(n, &"")
			continue
		var touched: bool = false
		if (mask & 1) != 0 and "max_shield" in n:
			if not n.has_meta(&"um_shield_base"):
				n.set_meta(&"um_shield_base", float(n.get(&"max_shield")))
			var base_s: float = float(n.get_meta(&"um_shield_base"))
			n.set(&"max_shield", base_s + BUFF_SHIELD_BONUS)
			n.set(&"shield", minf(base_s + BUFF_SHIELD_BONUS, float(n.get(&"shield")) + BUFF_SHIELD_REGEN * tick))
			touched = true
		if (mask & 2) != 0 and "move_speed" in n:
			if not n.has_meta(&"um_haste_base"):
				n.set_meta(&"um_haste_base", float(n.get(&"move_speed")))
				n.set(&"move_speed", float(n.get_meta(&"um_haste_base")) * BUFF_HASTE_MULT)
			touched = true
		if (mask & 4) != 0 and n.has_method(&"heal") and "max_hp" in n:
			n.set_meta(&"um_regen", true)
			if float(n.get(&"hp")) < float(n.get(&"max_hp")):
				n.call(&"heal", float(n.get(&"max_hp")) * BUFF_REGEN_FRAC * tick)
			touched = true
		if touched:
			_buffed[n.get_instance_id()] = n
	# Drop freed nodes.
	for k: Variant in _buffed.keys():
		if not is_instance_valid(_buffed[k]):
			_buffed.erase(k)


func _um_unbuff(n: Node, which: StringName) -> void:
	if n == null or not is_instance_valid(n):
		return
	if (which == &"" or which == &"shields") and n.has_meta(&"um_shield_base"):
		var base_s: float = float(n.get_meta(&"um_shield_base"))
		n.set(&"max_shield", base_s)
		n.set(&"shield", minf(float(n.get(&"shield")), base_s))
		n.remove_meta(&"um_shield_base")
	if (which == &"" or which == &"haste") and n.has_meta(&"um_haste_base"):
		n.set(&"move_speed", float(n.get_meta(&"um_haste_base")))
		n.remove_meta(&"um_haste_base")
	if (which == &"" or which == &"regen") and n.has_meta(&"um_regen"):
		n.remove_meta(&"um_regen")
	if which == &"":
		_buffed.erase(n.get_instance_id())


func _um_strip_buff(which: StringName) -> void:
	for k: Variant in _buffed.keys():
		var n: Variant = _buffed[k]
		if n is Node and is_instance_valid(n):
			_um_unbuff(n as Node, which)
	if _stack_mask() == 0:
		_buffed.clear()


func _um_strip_all_buffs() -> void:
	for k: Variant in _buffed.keys():
		var n: Variant = _buffed[k]
		if n is Node and is_instance_valid(n):
			_um_unbuff(n as Node, &"")
	_buffed.clear()


func _um_pack_aux() -> void:
	if not is_net_authority():
		return
	var a: int = _stack_mask() & AUX_STACK_MASK
	if _term_held[0]:
		a |= AUX_TERM_A
	if _term_held[1]:
		a |= AUX_TERM_B
	a |= (clampi(int(round(_hack_progress * 100.0)), 0, 100) & AUX_PROG_MASK) << AUX_PROG_SHIFT
	if _nova_charging:
		a |= AUX_NOVA
	if _firewall_down:
		a |= AUX_FW_DOWN
	if _solo_assist:
		a |= AUX_SOLO
	if a != net_aux:
		net_aux = a


func _boss_on_death(_was_weakpoint_kill: bool, _source: Node) -> void:
	_nova_charging = false
	_um_strip_all_buffs()
	_term_actor = [null, null]
	_um_pack_aux()


func _on_death_presented(_was_weakpoint_kill: bool) -> void:
	if _v_eye_label != null:
		_v_eye_label.text = "SHUTTING DOWN..."
	if _v_eye_mat != null:
		_v_eye_mat.albedo_color = Color(0.05, 0.05, 0.08)
		_v_eye_mat.emission_energy_multiplier = 0.3
	_um_spawn_sparks(_eye_pos(), CYAN, 60)
	_um_remove_firewall()


# =============================================================================================
# Visual build (local on every peer)
# =============================================================================================

func _um_neon(c: Color, e: float, transparent: bool = false) -> StandardMaterial3D:
	return EnemyFX.neon_material(c, e, transparent)


func _um_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _um_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _um_torus(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 48
	tm.ring_segments = 8
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _um_sphere(parent: Node3D, r: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


## A blinking LED material (animated in _um_tick_leds).
func _um_led(c: Color, e: float = 4.0) -> StandardMaterial3D:
	var m: StandardMaterial3D = _um_neon(c, e).duplicate() as StandardMaterial3D   # never animate the shared cache
	_led_mats.append([m, e, randf() * TAU, randf_range(2.0, 7.0)])
	return m


## Rack face with rows of blinking LEDs. Faces local -Z. Merged: 1 body + 1 slot plate + 3 LED meshes
## (one per blink material) = 5 MeshInstances per rack. `share` reuses one LED material set per colour
## (arena dressing) so the blink tick does not scale with the number of racks.
func _um_led_rack(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rows: int, share: bool = false) -> Array:
	var mats: Array = []
	var mkey: String = col.to_html()
	if share and _um_rack_mats.has(mkey):
		mats = _um_rack_mats[mkey]
	else:
		mats = [_um_led(col, 5.0), _um_led(Color(1.0, 0.65, 0.1), 4.0), _um_led(col.lerp(Color.WHITE, 0.35), 6.0)]
		if share:
			_um_rack_mats[mkey] = mats
	var hull: Material = EnemyFX.hull_material(Color(0.07, 0.075, 0.09), 0.8, 0.35)
	var rack: MeshInstance3D = _um_box(parent, size, pos, hull)
	rack.name = "Rack"
	var key: String = "um_rack|%s|%d" % [str(size), rows]
	var slot_h: float = (size.y - 0.4) / float(rows)
	var slots: Array = []
	var led_parts: Array = [[], [], []]
	for r in rows:
		var y: float = -size.y * 0.5 + 0.2 + slot_h * (float(r) + 0.5)
		slots.append([Vector3(size.x * 0.9, slot_h * 0.72, 0.04), Vector3(0.0, y, -size.z * 0.5 - 0.01), 0.01])
		var led_count: int = 5
		for k in led_count:
			var lx: float = -size.x * 0.38 + size.x * 0.76 * float(k) / float(led_count - 1)
			var g: int = 0 if (k + r) % 3 == 0 else (1 if (k * 7 + r) % 5 == 0 else 2)
			(led_parts[g] as Array).append([Vector3(0.07, 0.07, 0.03), Vector3(lx, y, -size.z * 0.5 - 0.04), 0.01])
	var slot_mi := UmKit.mi(parent, UmKit.bevel_boxes(slots, key + "|slots"), EnemyFX.hull_material(Color(0.12, 0.13, 0.16), 0.6, 0.4), pos, Vector3.ZERO, "RackSlots")
	slot_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for g in 3:
		if (led_parts[g] as Array).is_empty():
			continue
		var lm := UmKit.mi(parent, UmKit.bevel_boxes(led_parts[g], key + "|led%d" % g), mats[g], pos, Vector3.ZERO, "RackLeds%d" % g)
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mats


## ---- AAA silhouette pass: ~9 m server-tower colossus (front = -Z) ----
## A stepped chassis built from kit trim boxes and bevels, flanked by layered server-rack armour pods.
## LED arrays are merged into 6 meshes (3 colours x 2 blink groups); 4 cooling fans spin.
## Cable tentacles are tube meshes with shader sway and travelling data pulses. Heat-shimmer vents
## distort the screen behind them. The face screen sits on the holo panel; the emissive CPU core shares
## the eye colour. ~55 MeshInstances.

const UM_TOP_Y: float = 8.3          # top of the crown cap (antennas rise above it)
const UM_HALF_W: float = 5.0         # half-width incl. shoulder pods + outboard blades (firewall GRID_RADIUS 5.6 must clear this)
const UM_CORE_R: float = 1.5         # face-screen weakpoint radius
const UmKit := preload("res://entities/enemies/EnemyMeshKit.gd")

static var _um_cache: Dictionary = {}

const UM_CABLE_SHADER := """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 base_col : source_color = vec4(0.03, 0.035, 0.045, 1.0);
uniform vec4 pulse_col : source_color = vec4(0.1, 0.9, 1.0, 1.0);
uniform float sway = 0.35;
uniform float speed = 1.0;
uniform float phase = 0.0;
uniform float energy = 4.0;
void vertex() {
	float w = UV.y * UV.y;
	VERTEX.x += sin(TIME * speed + phase + UV.y * 3.0) * sway * w;
	VERTEX.z += cos(TIME * speed * 0.7 + phase * 1.3 + UV.y * 2.0) * sway * 0.7 * w;
}
void fragment() {
	float ribs = step(0.82, fract(UV.y * 38.0));
	float pk = fract(UV.y * 3.0 - TIME * 0.9 + phase * 0.17);
	float pulse = smoothstep(0.0, 0.05, pk) * (1.0 - smoothstep(0.05, 0.16, pk));
	float stripe = step(0.92, fract(UV.x * 4.0));
	float tip = smoothstep(0.93, 0.99, UV.y);
	ALBEDO = base_col.rgb * (1.0 - 0.4 * ribs);
	ROUGHNESS = 0.45 + 0.3 * ribs;
	METALLIC = 0.2;
	EMISSION = pulse_col.rgb * energy * (pulse * 1.2 + stripe * 0.25 + tip * 1.5);
}
"""

const UM_SHIMMER_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.012;
uniform vec4 tint : source_color = vec4(1.0, 0.45, 0.15, 1.0);
void fragment() {
	float fade = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
	vec2 off = vec2(sin(UV.y * 30.0 - TIME * 6.0 + UV.x * 25.0), cos(UV.y * 22.0 - TIME * 5.0 + UV.x * 12.0)) * strength * fade;
	ALBEDO = texture(screen_tex, SCREEN_UV + off).rgb + tint.rgb * 0.05 * fade;
	ALPHA = fade * 0.85;
}
"""


static func _um_shader(id: String, code: String) -> Shader:
	var key := "shader|" + id
	if _um_cache.has(key):
		return _um_cache[key]
	var sh := Shader.new()
	sh.code = code
	_um_cache[key] = sh
	return sh


## Tapered tube along a Catmull-Rom path; UV.y = 0 at the root and 1 at the tip (drives sway and the tip glow).
static func _um_tube(key: String, path: PackedVector3Array, r0: float, r1: float, rings: int = 18, sides: int = 8) -> ArrayMesh:
	var k := "tube|" + key
	if _um_cache.has(k):
		return _um_cache[k]
	var curve := Curve3D.new()
	for i in path.size():
		var p: Vector3 = path[i]
		var prev: Vector3 = path[maxi(i - 1, 0)]
		var nxt: Vector3 = path[mini(i + 1, path.size() - 1)]
		var tg: Vector3 = (nxt - prev) * 0.25
		curve.add_point(p, -tg, tg)
	var length: float = curve.get_baked_length()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up_ref := Vector3.UP
	for ri in rings + 1:
		var v: float = float(ri) / float(rings)
		var c: Vector3 = curve.sample_baked(v * length)
		var c2: Vector3 = curve.sample_baked(minf(v * length + 0.05, length))
		var c0: Vector3 = curve.sample_baked(maxf(v * length - 0.05, 0.0))
		var t: Vector3 = (c2 - c0).normalized()
		var side: Vector3 = t.cross(up_ref)
		if side.length() < 0.01:
			side = t.cross(Vector3.RIGHT)
		side = side.normalized()
		var nrm: Vector3 = side.cross(t).normalized()
		var r: float = lerpf(r0, r1, v)
		for si in sides + 1:
			var a: float = TAU * float(si) / float(sides)
			var d: Vector3 = side * cos(a) + nrm * sin(a)
			st.set_uv(Vector2(float(si) / float(sides), v))
			st.set_normal(d)
			st.add_vertex(c + d * r)
	var cols: int = sides + 1
	for ri in rings:
		for si in sides:
			var i0: int = ri * cols + si
			var i1: int = i0 + 1
			var i2: int = i0 + cols
			var i3: int = i2 + 1
			st.add_index(i0)
			st.add_index(i1)
			st.add_index(i2)
			st.add_index(i1)
			st.add_index(i3)
			st.add_index(i2)
	var m := st.commit()
	_um_cache[k] = m
	return m


static func _um_vent_mesh() -> CylinderMesh:
	if _um_cache.has("vent"):
		return _um_cache["vent"]
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75
	cm.bottom_radius = 0.45
	cm.height = 2.4
	cm.radial_segments = 12
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	_um_cache["vent"] = cm
	return cm


## Blink-group LED material (duplicated so animating it never touches the shared neon cache).
func _um_led_mat(c: Color, e: float, freq: float, ph: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = _um_neon(c, e).duplicate() as StandardMaterial3D
	_led_mats.append([m, e, ph, freq])
	return m


func _build_visual_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "VisualRoot"
	var hull: Material = UmKit.mat_paint(Color(0.055, 0.06, 0.075), 0.38, 0.55, true)
	var hull2: Material = UmKit.mat_metal(Color(0.16, 0.17, 0.2), 0.3)
	var gunmetal: Material = UmKit.mat_gunmetal()
	var groove: Material = UmKit.mat_groove()
	var gold: Material = UmKit.mat_metal(Color(0.9, 0.68, 0.22), 0.25)
	_m_trim = _um_neon(CYAN, 4.0)
	var gold_n: StandardMaterial3D = _um_neon(GOLD, 3.5)
	var mag_n: StandardMaterial3D = _um_neon(MAGENTA, 4.0)
	_v_core = Node3D.new()
	_v_core.name = "Core"
	root.add_child(_v_core)

	# --- hex plinth + thruster (P3 hover)
	UmKit.mi(_v_core, UmKit.bevel_cyl(2.9, 0.9, 6, 0.08), hull2, Vector3(0, 0.45, 0), Vector3(0, 30, 0), "Plinth")
	_um_torus(_v_core, 2.75, 2.95, Vector3(0, 0.92, 0), gold_n)
	_um_torus(_v_core, 2.95, 3.12, Vector3(0, 0.08, 0), _m_trim)
	_v_thruster = _um_cyl(_v_core, 2.0, 2.0, 0.06, Vector3(0, -0.02, 0), _um_neon(BSOD_BLUE, 7.0), 24)
	_v_thruster.visible = false

	# --- stepped chassis: lower PSU block, waist, upper head unit, crown (kit bevels + neon trim bands)
	UmKit.mi(_v_core, UmKit.trim_box(Vector3(3.6, 2.3, 2.7), 0.14, hull, _m_trim, 2, 1, 0.05), null, Vector3(0, 2.05, 0), Vector3.ZERO, "Chassis")
	UmKit.mi(_v_core, UmKit.trim_box(Vector3(3.0, 0.36, 2.3), 0.06, gunmetal, gold_n, 1, 0, 0.04), null, Vector3(0, 3.38, 0), Vector3.ZERO, "Waist")
	UmKit.mi(_v_core, UmKit.trim_box(Vector3(4.3, 4.1, 3.1), 0.18, hull, groove, 4, 1, 0.04), null, Vector3(0, 5.6, 0), Vector3.ZERO, "HeadUnit")
	UmKit.mi(_v_core, UmKit.trim_box(Vector3(4.6, 0.5, 3.4), 0.12, hull2, mag_n, 1, 0, 0.05), null, Vector3(0, UM_TOP_Y - 0.25, 0), Vector3.ZERO, "Crown")
	# corner neon strips + front/back panel ribs (one draw call each)
	var corners: Array = []
	for cx: float in [-2.17, 2.17]:
		for cz: float in [-1.57, 1.57]:
			corners.append([Vector3(0.08, 3.9, 0.08), Vector3(cx, 5.6, cz), 0.02])
	for cx2: float in [-1.82, 1.82]:
		for cz2: float in [-1.37, 1.37]:
			corners.append([Vector3(0.07, 2.1, 0.07), Vector3(cx2, 2.05, cz2), 0.02])
	var cn := UmKit.mi(_v_core, UmKit.bevel_boxes(corners, "um_corners"), _m_trim, Vector3.ZERO, Vector3.ZERO, "CornerNeon")
	cn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- stacked server-rack armour: layered plates on sides + back (one hull mesh, one groove mesh)
	var racks: Array = []
	var slots: Array = []
	var leds: Array = [[], [], [], [], [], []]   # 3 colours x 2 blink groups
	for sx: float in [-1.0, 1.0]:
		for k in 2:
			var y: float = 4.15 + 0.85 * float(k)
			var dz: float = 0.12 * float(k % 2)
			racks.append([Vector3(0.32, 0.82, 2.7 - 0.12 * float(k)), Vector3(sx * 2.3, y, dz), 0.05])
			slots.append([Vector3(0.04, 0.5, 2.3 - 0.12 * float(k)), Vector3(sx * 2.47, y + 0.08, dz), 0.0])
			for li in 9:
				var lz: float = -1.0 + 0.25 * float(li) + dz
				var g: int = (li + k * 2 + (1 if sx > 0.0 else 0)) % 6
				leds[g].append([Vector3(0.05, 0.06, 0.1), Vector3(sx * 2.5, y - 0.2, lz), 0.0])
				if li % 2 == 0:
					leds[(g + 3) % 6].append([Vector3(0.05, 0.05, 0.05), Vector3(sx * 2.5, y + 0.3, lz), 0.0])
		for k2 in 3:   # lower chassis rack faces
			var y2: float = 1.4 + 0.6 * float(k2)
			slots.append([Vector3(0.04, 0.38, 2.1), Vector3(sx * 1.83, y2, 0.0), 0.0])
			for li2 in 7:
				leds[(li2 + k2) % 6].append([Vector3(0.05, 0.05, 0.08), Vector3(sx * 1.86, y2 - 0.12, -0.9 + 0.3 * float(li2)), 0.0])
	for k3 in 4:   # back rack bank
		var yb: float = 4.1 + 0.95 * float(k3)
		racks.append([Vector3(3.6, 0.8, 0.28), Vector3(0, yb, 1.68), 0.05])
		slots.append([Vector3(3.2, 0.45, 0.04), Vector3(0, yb + 0.08, 1.83), 0.0])
		for li3 in 12:
			leds[(li3 + k3) % 6].append([Vector3(0.1, 0.06, 0.05), Vector3(-1.5 + 0.27 * float(li3), yb - 0.22, 1.84), 0.0])
	UmKit.mi(_v_core, UmKit.bevel_boxes(racks, "um_racks"), hull2, Vector3.ZERO, Vector3.ZERO, "RackPlates")
	UmKit.mi(_v_core, UmKit.bevel_boxes(slots, "um_slots"), groove, Vector3.ZERO, Vector3.ZERO, "RackSlots")

	# --- shoulder rack pods with spinning fans on the outer faces
	var fan_ring: TorusMesh = TorusMesh.new()
	fan_ring.inner_radius = 0.47
	fan_ring.outer_radius = 0.56
	fan_ring.rings = 24
	fan_ring.ring_segments = 6
	var rotor_mesh: ArrayMesh = UmKit.bevel_boxes([
			[Vector3(0.9, 0.14, 0.04), Vector3.ZERO, 0.01],
			[Vector3(0.14, 0.9, 0.04), Vector3.ZERO, 0.01],
			[Vector3(0.24, 0.24, 0.08), Vector3.ZERO, 0.02]], "um_rotor")
	_um_fans.clear()
	for sx3: float in [-1.0, 1.0]:
		var pod := Node3D.new()
		pod.name = "ShoulderPod"
		pod.position = Vector3(sx3 * 3.55, 6.6, 0.0)
		pod.rotation = Vector3.ZERO
		_v_core.add_child(pod)
		UmKit.mi(pod, UmKit.trim_box(Vector3(1.9, 3.2, 2.8), 0.16, hull, _m_trim, 3, 1, 0.035), null, Vector3.ZERO, Vector3.ZERO, "Pod")
		# Outboard rack blade jutting sideways + a stepped cap: breaks the box outline.
		UmKit.mi(pod, UmKit.trim_box(Vector3(0.8, 2.4, 2.2), 0.1, hull2, _m_trim, 2, 1, 0.03), null,
				Vector3(sx3 * 1.25, -0.55, 0.15), Vector3(0, 0, sx3 * -9.0), "PodBlade")
		UmKit.mi(pod, UmKit.bevel_boxes([
				[Vector3(1.5, 0.35, 2.3), Vector3(0.0, 1.78, 0.1), 0.06],
				[Vector3(0.9, 0.3, 1.6), Vector3(sx3 * 0.2, 2.1, 0.25), 0.05]], "um_podcap"),
				hull2, Vector3.ZERO, Vector3.ZERO, "PodCap")
		for fz: float in [-0.62, 0.62]:
			var housing := UmKit.mi(pod, fan_ring, gunmetal, Vector3(sx3 * 0.96, 0.6, fz), Vector3(0, 0, 90), "FanHousing")
			housing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var spin := Node3D.new()
			spin.position = Vector3(sx3 * 0.98, 0.6, fz)
			spin.rotation = Vector3(0.0, PI * 0.5, 0.0)
			pod.add_child(spin)
			UmKit.mi(spin, rotor_mesh, hull2, Vector3.ZERO, Vector3.ZERO, "FanRotor")
			_um_fans.append(spin)
		for li4 in 6:
			for row in 4:
				leds[(li4 + row + (2 if sx3 > 0.0 else 0)) % 6].append([Vector3(0.14, 0.08, 0.05), Vector3(sx3 * 3.55 - 0.6 + 0.24 * float(li4), 5.6 + 0.5 * float(row), -1.43), 0.0])
	var led_cols: Array[Color] = [CYAN, Color(1.0, 0.62, 0.1), Color(0.75, 1.0, 1.0)]
	for gi in 6:
		var lm: StandardMaterial3D = _um_led_mat(led_cols[gi % 3], 5.0, 2.0 + 1.3 * float(gi), float(gi) * 1.7)
		var lmi := UmKit.mi(_v_core, UmKit.bevel_boxes(leds[gi], "um_leds%d" % gi), lm, Vector3.ZERO, Vector3.ZERO, "LEDs%d" % gi)
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- heat-shimmer vents (screen-space distortion; render peers only)
	if not EnemyFX.is_headless():
		var sm := ShaderMaterial.new()
		sm.shader = _um_shader("shimmer", UM_SHIMMER_SHADER)
		for vp: Vector3 in [Vector3(-3.75, 9.75, 0.25), Vector3(3.75, 9.75, 0.25), Vector3(0.0, UM_TOP_Y + 1.25, 1.0)]:
			var vent := UmKit.mi(_v_core, _um_vent_mesh(), sm, vp, Vector3.ZERO, "HeatShimmer")
			vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var grilles: Array = []
	for sx5: float in [-1.0, 1.0]:
		for g2 in 4:
			grilles.append([Vector3(0.7, 0.06, 0.12), Vector3(sx5 * 3.75, 8.87, -0.2 + 0.3 * float(g2)), 0.01])
	for g3 in 4:
		grilles.append([Vector3(1.6, 0.06, 0.12), Vector3(0.0, UM_TOP_Y + 0.02, 0.4 + 0.3 * float(g3)), 0.01])
	var gr := UmKit.mi(_v_core, UmKit.bevel_boxes(grilles, "um_grilles"), _um_neon(Color(1.0, 0.4, 0.1), 3.0), Vector3.ZERO, Vector3.ZERO, "VentGlow")
	gr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# --- cable tentacles from the back / shoulders (shader sway + data pulses)
	var cable_paths: Array = [
		[Vector3(-1.4, 7.0, 1.6), Vector3(-2.6, 7.6, 2.8), Vector3(-4.2, 6.2, 3.4), Vector3(-4.8, 3.6, 2.4), Vector3(-4.9, 1.2, 1.4), Vector3(-5.0, 0.3, 0.2)],
		[Vector3(1.4, 7.0, 1.6), Vector3(2.6, 7.6, 2.8), Vector3(4.2, 6.2, 3.4), Vector3(4.8, 3.6, 2.4), Vector3(4.9, 1.2, 1.4), Vector3(5.0, 0.3, 0.2)],
		[Vector3(-0.6, 5.0, 1.8), Vector3(-1.4, 4.6, 3.2), Vector3(-2.2, 2.6, 4.2), Vector3(-2.5, 0.6, 4.2), Vector3(-2.9, 0.25, 4.0)],
		[Vector3(0.6, 5.0, 1.8), Vector3(1.4, 4.6, 3.2), Vector3(2.2, 2.6, 4.2), Vector3(2.5, 0.6, 4.2), Vector3(2.9, 0.25, 4.0)],
	]
	var cable_cols: Array[Color] = [CYAN, MAGENTA, MAGENTA, CYAN]
	for ci in cable_paths.size():
		var cm := ShaderMaterial.new()
		cm.shader = _um_shader("cable", UM_CABLE_SHADER)
		cm.set_shader_parameter(&"pulse_col", cable_cols[ci])
		cm.set_shader_parameter(&"phase", float(ci) * 1.9)
		cm.set_shader_parameter(&"sway", 0.45 if ci < 2 else 0.3)
		cm.set_shader_parameter(&"speed", 0.9 + 0.15 * float(ci))
		var pts := PackedVector3Array()
		for p: Vector3 in cable_paths[ci]:
			pts.append(p)
		UmKit.mi(_v_core, _um_tube("um_cable%d" % ci, pts, 0.24 if ci < 2 else 0.18, 0.1, 22, 8), cm, Vector3.ZERO, Vector3.ZERO, "CableTentacle")
	var sockets: Array = []
	for sp: Vector3 in [Vector3(-1.4, 7.0, 1.6), Vector3(1.4, 7.0, 1.6), Vector3(-0.6, 5.0, 1.8), Vector3(0.6, 5.0, 1.8)]:
		sockets.append([Vector3(0.6, 0.6, 0.35), sp + Vector3(0, 0, -0.05), 0.06])
	UmKit.mi(_v_core, UmKit.bevel_boxes(sockets, "um_cable_sockets"), gold, Vector3.ZERO, Vector3.ZERO, "CableSockets")

	# --- the FACE: holographic screen = P3 weakpoint (2.5x)
	UmKit.mi(_v_core, UmKit.trim_box(Vector3(3.5, 2.6, 0.3), 0.08, hull2, mag_n, 2, 1, 0.05), null, Vector3(0, EYE_Y, -1.6), Vector3.ZERO, "FaceBezel")
	_v_eye_mat = _um_neon(CYAN, 3.0).duplicate() as StandardMaterial3D
	var eye: MeshInstance3D = _um_box(_v_core, Vector3(3.1, 2.2, 0.06), Vector3(0, EYE_Y, -1.76), _v_eye_mat)
	eye.name = "EyeScreen"
	var holo: Node3D = EnemyFX.make_holo_panel(Vector2(3.4, 2.5), CYAN)
	if holo != null:
		holo.position = Vector3(0, EYE_Y, -2.05)
		holo.rotation.y = PI
		_v_core.add_child(holo)
	var mk := Marker3D.new()
	mk.name = "Socket_Core"
	mk.position = Vector3(0, EYE_Y, -1.9)
	mk.set_meta(&"weakpoint_radius", UM_CORE_R)
	mk.set_meta(&"weakpoint_multiplier", CORE_WP_MULT)
	_v_core.add_child(mk)
	_v_eye_label = EnemyFX.make_neon_sign("ACCESS\nDENIED", ALERT_RED, 0.6, false)
	_v_eye_label.position = Vector3(0, EYE_Y, -1.82)
	_v_eye_label.rotation.y = PI   # Label3D faces +Z; the eye faces -Z
	_v_core.add_child(_v_eye_label)

	# --- emissive CPU core in the chassis front (shares the eye colour) + vent grille + PMU plate
	UmKit.mi(_v_core, UmKit.bevel_cyl(0.62, 0.3, 20, 0.05), gold, Vector3(0, 2.3, -1.35), Vector3(90, 0, 0), "CoreBezel")
	UmKit.mi(_v_core, UmKit.bevel_cyl(0.48, 0.2, 20, 0.04), _v_eye_mat, Vector3(0, 2.3, -1.45), Vector3(90, 0, 0), "CoreLens")
	var vents: Array = []
	for k4 in 4:
		vents.append([Vector3(2.8, 0.07, 0.06), Vector3(0, 3.85 + 0.17 * float(k4), -1.57), 0.01])
	for k5 in 5:
		vents.append([Vector3(0.9, 0.06, 0.06), Vector3(-1.1, 1.3 + 0.2 * float(k5), -1.37), 0.01])
		vents.append([Vector3(0.9, 0.06, 0.06), Vector3(1.1, 1.3 + 0.2 * float(k5), -1.37), 0.01])
	var vn := UmKit.mi(_v_core, UmKit.bevel_boxes(vents, "um_front_vents"), _um_neon(CYAN.darkened(0.3), 2.0), Vector3.ZERO, Vector3.ZERO, "FrontVents")
	vn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plate: Label3D = EnemyFX.make_neon_sign("P M U", GOLD, 0.5, false)
	plate.position = Vector3(0, 3.38, -1.18)
	plate.rotation.y = PI
	_v_core.add_child(plate)

	# --- crown: ASYMMETRIC antenna/dish cluster + Wi-Fi arcs (breaks the box silhouette)
	var top: float = UM_TOP_Y
	var ant: Array = [
		# tall lattice mast (left-front)
		[Vector3(0.16, 3.4, 0.16), Vector3(-1.25, top + 1.7, 0.45), 0.03],
		[Vector3(0.9, 0.08, 0.08), Vector3(-1.25, top + 1.2, 0.45), 0.02],
		[Vector3(0.7, 0.08, 0.08), Vector3(-1.25, top + 2.1, 0.45), 0.02],
		[Vector3(0.5, 0.08, 0.08), Vector3(-1.25, top + 2.9, 0.45), 0.02],
		[Vector3(0.08, 0.08, 0.6), Vector3(-1.25, top + 1.65, 0.45), 0.02],
		# stubby whip (centre-back)
		[Vector3(0.1, 1.5, 0.1), Vector3(0.35, top + 0.75, 1.0), 0.02],
		# dish struts (right)
		[Vector3(0.22, 0.9, 0.22), Vector3(1.75, top + 0.45, 0.35), 0.04],
		[Vector3(0.14, 0.5, 0.14), Vector3(-1.95, top + 0.25, 1.05), 0.03],
		# equipment boxes on the crown
		[Vector3(0.9, 0.5, 0.7), Vector3(0.9, top + 0.25, 1.05), 0.05],
		[Vector3(0.6, 0.35, 0.5), Vector3(-0.35, top + 0.18, 1.15), 0.04]]
	UmKit.mi(_v_core, UmKit.bevel_boxes(ant, "um_antennas2"), hull2, Vector3.ZERO, Vector3.ZERO, "Antennas")
	var tips := UmKit.mi(_v_core, UmKit.bevel_boxes([
			[Vector3(0.24, 0.24, 0.24), Vector3(-1.25, top + 3.45, 0.45), 0.03],
			[Vector3(0.14, 0.14, 0.14), Vector3(-1.7, top + 1.2, 0.45), 0.02],
			[Vector3(0.14, 0.14, 0.14), Vector3(-0.8, top + 1.2, 0.45), 0.02],
			[Vector3(0.16, 0.16, 0.16), Vector3(0.35, top + 1.55, 1.0), 0.02]], "um_ant_tips2"),
			_um_led_mat(ALERT_RED, 6.0, 3.0, 0.0), Vector3.ZERO, Vector3.ZERO, "AntennaTips")
	tips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Satellite dishes: big one aimed up-forward-right, small one aimed back-left.
	for di in 2:
		var dp := Node3D.new()
		dp.name = "Dish%d" % di
		if di == 0:
			dp.position = Vector3(1.75, top + 1.0, 0.35)
			dp.rotation = Vector3(deg_to_rad(-40.0), deg_to_rad(-35.0), deg_to_rad(-12.0))
		else:
			dp.position = Vector3(-1.95, top + 0.55, 1.05)
			dp.rotation = Vector3(deg_to_rad(45.0), deg_to_rad(30.0), deg_to_rad(20.0))
		_v_core.add_child(dp)
		var dr: float = 1.15 if di == 0 else 0.6
		var dish_mesh := CylinderMesh.new()
		dish_mesh.top_radius = dr
		dish_mesh.bottom_radius = dr * 0.12
		dish_mesh.height = dr * 0.42
		dish_mesh.radial_segments = 20
		dish_mesh.rings = 1
		UmKit.mi(dp, dish_mesh, hull2, Vector3(0, dr * 0.21, 0), Vector3.ZERO, "DishBowl")
		var feed := UmKit.mi(dp, UmKit.bevel_boxes([
				[Vector3(0.05, dr * 0.95, 0.05), Vector3(0, dr * 0.65, 0), 0.01],
				[Vector3(0.16, 0.16, 0.16), Vector3(0, dr * 1.15, 0), 0.03],
				[Vector3(dr * 1.7, 0.05, 0.05), Vector3(0, dr * 0.43, 0), 0.01]], "um_dish_feed%d" % di),
				gold, Vector3.ZERO, Vector3.ZERO, "DishFeed")
		feed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cable "mane": braided data cables spilling off the crown down the back (one merged mesh, shader sway).
	var mane_st := SurfaceTool.new()
	mane_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi2 in 7:
		var u: float = float(mi2 - 3) / 3.0
		var mx: float = u * 1.9
		var drop: float = 3.4 + 0.9 * absf(sin(float(mi2) * 1.7))
		var mp := PackedVector3Array([
				Vector3(mx, top - 0.1, 1.25),
				Vector3(mx * 1.08, top + 0.3, 1.85),
				Vector3(mx * 1.18, top - 0.5, 2.45),
				Vector3(mx * 1.28, top - drop * 0.6, 2.5),
				Vector3(mx * 1.34 + 0.15 * u, top - drop, 2.2)])
		mane_st.append_from(_um_tube("um_mane%d" % mi2, mp, 0.15, 0.07, 16, 6), 0, Transform3D.IDENTITY)
	var mane_mat := ShaderMaterial.new()
	mane_mat.shader = _um_shader("cable", UM_CABLE_SHADER)
	mane_mat.set_shader_parameter(&"pulse_col", MAGENTA)
	mane_mat.set_shader_parameter(&"phase", 0.7)
	mane_mat.set_shader_parameter(&"sway", 0.22)
	mane_mat.set_shader_parameter(&"speed", 0.8)
	UmKit.mi(_v_core, mane_st.commit(), mane_mat, Vector3.ZERO, Vector3.ZERO, "CableMane")
	var wifi := Node3D.new()
	wifi.position = Vector3(-0.2, UM_TOP_Y + 0.9, -0.6)
	_v_core.add_child(wifi)
	for k2 in 3:
		var arc: MeshInstance3D = _um_torus(wifi, 0.35 + 0.35 * float(k2), 0.45 + 0.35 * float(k2), Vector3.ZERO, _um_led_mat(MAGENTA, 5.0, 4.0, float(k2) * 0.9))
		arc.rotation.x = PI * 0.5
	_um_sphere(wifi, 0.14, Vector3(0, -0.15, 0), mag_n)
	var wsign: Label3D = EnemyFX.make_neon_sign("UNION WI-FI: CONNECTED (TO DOOM)", MAGENTA, 0.55, true)
	wsign.position = Vector3(0, UM_TOP_Y + 3.95, 0)
	_v_core.add_child(wsign)

	# --- hover rings (P3)
	for k3 in 2:
		var hr: MeshInstance3D = _um_torus(_v_core, 2.9 + 0.5 * float(k3), 3.05 + 0.5 * float(k3), Vector3(0, 0.4 + 0.5 * float(k3), 0), _um_neon(BSOD_BLUE, 5.0))
		hr.visible = false
		_v_hover.append(hr)
	# Nova charge sphere (grows during the Blue Screen charge).
	_v_nova_ring = _um_sphere(_v_core, 1.0, Vector3(0, EYE_Y, -2.0), _um_neon(Color(BSOD_BLUE.r, BSOD_BLUE.g, BSOD_BLUE.b, 0.35), 4.0, true))
	_v_nova_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_v_nova_ring.visible = false

	_v_light = OmniLight3D.new()
	_v_light.position = Vector3(0, EYE_Y, -3.2)
	_v_light.light_color = CYAN
	_v_light.light_energy = 2.5
	_v_light.omni_range = 14.0
	_v_light.shadow_enabled = false
	_v_core.add_child(_v_light)
	return root


# ---- stacks ----------------------------------------------------------------------------------

func _um_build_stacks() -> void:
	if not _stacks.is_empty() or not is_inside_tree():
		return
	var c: Vector3 = _um_center()
	for i in STACK_COUNT:
		var a: float = -PI * 0.5 + TAU * float(i) / float(STACK_COUNT) + PI / 3.0
		var pos: Vector3 = c + Vector3(cos(a), 0.0, sin(a)) * STACK_RADIUS
		var body := ServerStack.new()
		body.name = "ServerStack%d" % i
		body.boss = self
		body.index = i
		body.top_level = true
		body.collision_layer = PhysicsLayersScript.ENEMIES_NPCS
		body.collision_mask = 0
		body.add_to_group(&"boss_part")
		body.set_meta(&"damage_owner_boss", self)
		add_child(body)
		body.global_position = pos
		# Face the core (-Z toward the centre).
		var to_c: Vector3 = c - pos
		body.rotation.y = atan2(to_c.x, to_c.z) + PI
		add_collision_exception_with(body)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.0, 4.6, 1.5)
		cs.shape = bs
		cs.position = Vector3(0, 2.3, 0)
		body.add_child(cs)
		var vis: Dictionary = _um_build_stack_visual(body, i)
		# Weakpoint: the glowing coolant core on the front face.
		var wp := Area3D.new()
		wp.name = "Weakpoint_Stack%d" % i
		wp.collision_layer = PhysicsLayersScript.ENEMIES_NPCS
		wp.collision_mask = 0
		wp.monitoring = false
		wp.add_to_group(&"weakpoint")
		wp.set_meta(&"is_weakpoint", true)
		wp.set_meta(&"weakpoint_multiplier", STACK_WP_MULT)
		wp.set_meta(&"weakpoint_radius", 0.55)
		wp.set_meta(&"damage_owner", body)
		wp.position = Vector3(0, 2.7, -0.85)
		var wcs := CollisionShape3D.new()
		var ss := SphereShape3D.new()
		ss.radius = 0.55
		wcs.shape = ss
		wp.add_child(wcs)
		body.add_child(wp)
		vis["wp"] = wp
		_stacks.append(body)
		_stack_vis.append(vis)
	_stack_vis_mask = 7


func _um_build_stack_visual(body: Node3D, i: int) -> Dictionary:
	var col: Color = STACK_COLORS[i]
	var root := Node3D.new()
	root.name = "StackVis"
	body.add_child(root)
	var hull2: Material = EnemyFX.hull_material(Color(0.13, 0.14, 0.17), 0.7, 0.35)
	var leds: Array = _um_led_rack(root, Vector3(1.8, 4.2, 1.3), Vector3(0, 2.3, 0), col, 7)
	_um_box(root, Vector3(2.0, 0.25, 1.5), Vector3(0, 0.12, 0), hull2)
	_um_box(root, Vector3(2.0, 0.2, 1.5), Vector3(0, 4.5, 0), hull2)
	var trim: StandardMaterial3D = _um_neon(col, 4.0)
	for sx: float in [-0.92, 0.92]:
		_um_box(root, Vector3(0.08, 4.2, 0.08), Vector3(sx, 2.3, -0.68), trim)
	var coolant: StandardMaterial3D = _um_neon(col.lerp(Color.WHITE, 0.25), 6.0)
	_um_sphere(root, 0.42, Vector3(0, 2.7, -0.75), coolant)
	_um_torus(root, 0.45, 0.58, Vector3(0, 2.7, -0.72), trim).rotation.x = PI * 0.5
	var lbl: Label3D = EnemyFX.make_neon_sign(STACK_NAMES[i], col, 0.42, true)
	lbl.position = Vector3(0, 5.6, 0)
	root.add_child(lbl)
	var icon: Node3D = EnemyFX.make_holo_panel(Vector2(1.5, 0.8), col)
	icon.position = Vector3(0, 4.95, -0.2)
	icon.rotation.y = PI
	root.add_child(icon)
	# Uplink beam to the core.
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.05
	bm.bottom_radius = 0.05
	bm.height = 1.0
	bm.radial_segments = 6
	beam.mesh = bm
	beam.material_override = _um_neon(Color(col.r, col.g, col.b, 0.6), 4.0, true)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.top_level = true
	root.add_child(beam)
	return {"root": root, "leds": leds, "trim": trim, "coolant": coolant, "label": lbl, "icon": icon, "beam": beam, "dead": false, "spark_t": 0.0}


func _um_place_beam(beam: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d: Vector3 = b - a
	var l: float = d.length()
	if l < 0.01:
		return
	var y: Vector3 = d / l
	var x: Vector3 = y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z: Vector3 = x.cross(y).normalized()
	beam.global_transform = Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


## Bring stack bodies/visuals in line with the alive mask (host: _stack_hp, clients: net_aux).
func _um_sync_stack_visuals(instant: bool = false) -> void:
	var mask: int = _stack_mask()
	if mask == _stack_vis_mask and not instant:
		return
	for i in mini(_stacks.size(), _stack_vis.size()):
		var alive: bool = (mask & (1 << i)) != 0
		var vis: Dictionary = _stack_vis[i]
		if alive or bool(vis["dead"]):
			continue
		vis["dead"] = true
		var body: ServerStack = _stacks[i] as ServerStack
		if body != null and is_instance_valid(body):
			body.is_dead = true
			body.collision_layer = 0
			for ch: Node in body.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).set_deferred(&"disabled", true)
		var wp: Variant = vis.get("wp", null)
		if wp is Area3D and is_instance_valid(wp):
			(wp as Area3D).collision_layer = 0
			(wp as Area3D).monitorable = false
		var root: Node3D = vis["root"]
		root.rotation = Vector3(deg_to_rad(9.0), 0.0, deg_to_rad(-7.0))
		root.position = Vector3(0, -0.15, 0)
		for m: Variant in vis["leds"]:
			var sm: StandardMaterial3D = m as StandardMaterial3D
			if sm != null:
				sm.albedo_color = Color(0.1, 0.03, 0.02)
				sm.emission = Color(0.6, 0.1, 0.05)
				sm.emission_energy_multiplier = 0.4
				for e: Array in _led_mats:
					if e[0] == sm:
						e[1] = 0.4
		var trim: StandardMaterial3D = vis["trim"]
		trim.albedo_color = Color(0.25, 0.06, 0.04)
		trim.emission = Color(1.0, 0.3, 0.1)
		trim.emission_energy_multiplier = 0.8
		var coolant: StandardMaterial3D = vis["coolant"]
		coolant.albedo_color = Color(0.05, 0.05, 0.05)
		coolant.emission_energy_multiplier = 0.0
		var lbl: Label3D = vis["label"]
		lbl.text = "%s\nOFFLINE" % STACK_NAMES[i]
		lbl.modulate = Color(2.2, 0.4, 0.3, 1.0)
		var icon: Node3D = vis["icon"]
		icon.visible = false
		var beam: MeshInstance3D = vis["beam"]
		beam.visible = false
		var sp: Vector3 = body.global_position + Vector3(0, 3.0, 0) if body != null else _eye_pos()
		_um_spawn_sparks(sp, STACK_COLORS[i], 50)
		_um_spawn_smoke(sp)
	_stack_vis_mask = mask


func _um_spawn_sparks(pos: Vector3, col: Color, count: int) -> void:
	if not is_inside_tree():
		return
	var p: GeometryInstance3D = EnemyFX.make_spark_burst(count, col.lerp(Color(1.0, 0.8, 0.4), 0.5), 8.0)
	if p == null:
		return
	_um_get_fx_root().add_child(p)
	p.global_position = pos
	if p is GPUParticles3D:
		(p as GPUParticles3D).one_shot = true
		(p as GPUParticles3D).emitting = true
	elif p is CPUParticles3D:
		(p as CPUParticles3D).one_shot = true
		(p as CPUParticles3D).emitting = true
	_sparks.append({"node": p, "t": 0.0})


func _um_spawn_smoke(pos: Vector3) -> void:
	if not is_inside_tree():
		return
	var p: GeometryInstance3D = EnemyFX.make_smoke_puff(10, 1.0, 2.5)
	if p == null:
		return
	_um_get_fx_root().add_child(p)
	p.global_position = pos
	_sparks.append({"node": p, "t": -2.0})


# ---- firewall / terminals / conveyor ----------------------------------------------------------

func _um_build_firewall() -> void:
	if _fw_root != null or not is_inside_tree():
		return
	var c: Vector3 = global_position
	_fw_root = Node3D.new()
	_fw_root.name = "Firewall"
	_fw_root.top_level = true
	add_child(_fw_root)
	_fw_root.global_transform = Transform3D(Basis.IDENTITY, c)
	var segs: int = 12
	var seg_len: float = GRID_RADIUS * TAU / float(segs)
	var bar_mat: StandardMaterial3D = _um_neon(ALERT_RED, 6.0)
	var post_mat: Material = EnemyFX.hull_material(Color(0.08, 0.08, 0.1), 0.8, 0.3)
	_fw_body = StaticBody3D.new()
	_fw_body.name = "FirewallCollider"
	_fw_body.collision_layer = PhysicsLayersScript.WORLD_STATIC
	_fw_body.collision_mask = 0
	_fw_root.add_child(_fw_body)
	add_collision_exception_with(_fw_body)
	for i in segs:
		var a: float = TAU * (float(i) + 0.5) / float(segs)
		var p := Vector3(cos(a) * GRID_RADIUS, 0.0, sin(a) * GRID_RADIUS)
		var wall: Node3D = EnemyFX.make_holo_wall(seg_len * 0.98, GRID_HEIGHT, ALERT_RED)
		wall.position = p
		wall.rotation.y = -a + PI * 0.5
		_fw_root.add_child(wall)
		for k in 4:
			var bar: MeshInstance3D = _um_box(_fw_root, Vector3(seg_len, 0.05, 0.05), p + Vector3(0, 0.6 + 1.1 * float(k), 0), bar_mat, Vector3(0, -a + PI * 0.5, 0))
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fw_bars.append(bar)
		var a2: float = TAU * float(i) / float(segs)
		var pp := Vector3(cos(a2) * GRID_RADIUS, GRID_HEIGHT * 0.5, sin(a2) * GRID_RADIUS)
		_um_box(_fw_root, Vector3(0.22, GRID_HEIGHT, 0.22), pp, post_mat)
		_um_sphere(_fw_root, 0.16, pp + Vector3(0, GRID_HEIGHT * 0.5 + 0.1, 0), _um_led(ALERT_RED, 6.0))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(seg_len + 0.3, GRID_HEIGHT, 0.4)
		cs.shape = bs
		cs.position = p + Vector3(0, GRID_HEIGHT * 0.5, 0)
		cs.rotation.y = -a + PI * 0.5
		_fw_body.add_child(cs)
	var fw_lbl: Label3D = EnemyFX.make_neon_sign("FIREWALL ACTIVE", ALERT_RED, 0.9, true)
	fw_lbl.position = Vector3(0, UM_TOP_Y + 4.4, 0)   # ~1.5x tower top: billboarded above the cage, clear of the core
	_fw_root.add_child(fw_lbl)


func _um_remove_firewall() -> void:
	if _fw_root != null and is_instance_valid(_fw_root):
		_fw_root.queue_free()
	_fw_root = null
	_fw_body = null
	_fw_bars.clear()
	for t: Variant in _terminals:
		if t is Node and is_instance_valid(t):
			(t as Node).queue_free()
	_terminals.clear()
	_term_vis.clear()


func _um_build_terminals() -> void:
	if not _terminals.is_empty() or not is_inside_tree():
		return
	for i in 2:
		var t := HackTerminal.new()
		t.name = "FirewallTerminal%s" % ("A" if i == 0 else "B")
		t.boss = self
		t.index = i
		t.top_level = true
		t.collision_layer = PhysicsLayersScript.INTERACT_HACK | PhysicsLayersScript.WORLD_STATIC
		t.collision_mask = 0
		t.add_to_group(&"interactable")
		add_child(t)
		t.global_position = get_terminal_position(i)
		var to_c: Vector3 = _um_center() - t.global_position
		t.rotation.y = atan2(to_c.x, to_c.z) + PI
		add_collision_exception_with(t)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.2, 1.4, 0.8)
		cs.shape = bs
		cs.position = Vector3(0, 0.7, 0)
		t.add_child(cs)
		var hull: Material = EnemyFX.hull_material(Color(0.1, 0.1, 0.12), 0.8, 0.35)
		_um_box(t, Vector3(1.2, 1.1, 0.8), Vector3(0, 0.55, 0), hull)
		_um_box(t, Vector3(1.3, 0.12, 0.95), Vector3(0, 1.15, -0.1), hull, Vector3(deg_to_rad(-25.0), 0, 0))
		var lamp: StandardMaterial3D = _um_neon(ALERT_RED, 5.0)
		_um_box(t, Vector3(1.0, 0.06, 0.06), Vector3(0, 1.0, -0.43), lamp)
		var pillar: MeshInstance3D = _um_cyl(t, 0.06, 0.06, 3.2, Vector3(0, 2.2, 0.3), lamp, 6)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var panel: Node3D = EnemyFX.make_holo_panel(Vector2(1.6, 0.9), CYAN)
		panel.position = Vector3(0, 2.1, -0.2)
		panel.rotation.y = PI
		t.add_child(panel)
		var lbl: Label3D = EnemyFX.make_neon_sign("NODE %s\nHOLD [E] TO OVERRIDE" % ("A" if i == 0 else "B"), CYAN, 0.48, true)
		lbl.position = Vector3(0, 3.9, 0)
		t.add_child(lbl)
		# Pete-Bot (solo helper) hologram.
		var pete := Node3D.new()
		pete.name = "PeteBot"
		pete.position = Vector3(0.0, 0.0, -1.3)
		t.add_child(pete)
		var holo: StandardMaterial3D = _um_neon(Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 3.0, true)
		_um_cyl(pete, 0.3, 0.35, 1.1, Vector3(0, 0.55, 0), holo, 10)
		_um_sphere(pete, 0.28, Vector3(0, 1.35, 0), holo)
		_um_box(pete, Vector3(0.5, 0.08, 0.5), Vector3(0, 1.6, 0), holo)
		var pl: Label3D = EnemyFX.make_neon_sign("PETE-BOT: ON IT, BOSS", GOLD, 0.2, true)
		pl.position = Vector3(0, 2.0, 0)
		pete.add_child(pl)
		pete.visible = false
		_terminals.append(t)
		_term_vis.append({"lamp": lamp, "label": lbl, "pete": pete})


func _um_build_conveyor() -> void:
	if _conveyor_root != null or not is_inside_tree():
		return
	var c: Vector3 = _um_center()
	var start: Vector3 = c + Vector3(0.0, 0.0, -minf(arena_radius - 3.0, 24.0))
	var end_p: Vector3 = get_conveyor_end()
	_conveyor_root = Node3D.new()
	_conveyor_root.name = "ChickFilAQueue"
	_conveyor_root.top_level = true
	add_child(_conveyor_root)
	_conveyor_root.global_transform = Transform3D(Basis.IDENTITY, start)
	var length: float = start.distance_to(end_p)
	var belt_mat: Material = EnemyFX.hull_material(Color(0.05, 0.05, 0.06), 0.3, 0.8)
	var red: StandardMaterial3D = _um_neon(Color(0.95, 0.1, 0.12), 4.0)
	_um_box(_conveyor_root, Vector3(2.2, 0.35, length), Vector3(0, 0.18, length * 0.5), belt_mat)
	for sx: float in [-1.15, 1.15]:
		_um_box(_conveyor_root, Vector3(0.12, 0.5, length), Vector3(sx, 0.3, length * 0.5), red)
	for k in int(length / 2.0):
		_um_box(_conveyor_root, Vector3(1.6, 0.05, 0.12), Vector3(0, 0.37, 1.0 + 2.0 * float(k)), _um_neon(Color(1.0, 0.85, 0.7), 2.0))
	# Bagged orders riding the belt (animated).
	for k2 in 5:
		var bag := Node3D.new()
		_conveyor_root.add_child(bag)
		_um_box(bag, Vector3(0.6, 0.7, 0.45), Vector3(0, 0.72, 0), EnemyFX.hull_material(Color(0.85, 0.82, 0.75), 0.0, 0.8))
		_um_box(bag, Vector3(0.62, 0.12, 0.47), Vector3(0, 0.95, 0), red)
		bag.position = Vector3(0, 0, length * float(k2) / 5.0)
		_conveyor_items.append(bag)
	var sign: Label3D = EnemyFX.make_neon_sign("CHICK-FIL-A QUEUE\nMY PLEASURE. YOUR DOOM.", Color(1.0, 0.2, 0.2), 0.45, true)
	sign.position = Vector3(0, 3.6, 1.5)
	_conveyor_root.add_child(sign)
	_conveyor_root.set_meta(&"length", length)


# ---- arena dressing ----------------------------------------------------------------------------

## Default gold ring + pylons, then a ring of blinking server racks, cable bundles and holo signage.
func _build_arena_dressing(root: Node3D) -> void:
	super._build_arena_dressing(root)
	var racks: int = 10
	var rr: float = arena_radius - 3.0
	var cable_cols: Array[Color] = [CYAN, MAGENTA, GOLD, LIME]
	for i in racks:
		var a: float = TAU * (float(i) + 0.25) / float(racks)
		var p := Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		var holder := Node3D.new()
		holder.position = p
		holder.rotation.y = atan2(-p.x, -p.z) + PI
		root.add_child(holder)
		_um_led_rack(holder, Vector3(1.6, 3.6, 1.0), Vector3(-0.9, 1.8, 0), CYAN if i % 2 == 0 else MAGENTA, 6, true)
		_um_led_rack(holder, Vector3(1.6, 3.6, 1.0), Vector3(0.9, 1.8, 0), LIME if i % 3 == 0 else CYAN, 6, true)
		_um_box(holder, Vector3(3.6, 0.1, 1.1), Vector3(0, 3.65, 0), _um_neon(GOLD, 3.0))
		# Floor cable bundle from the rack toward the core plinth.
		var col: Color = cable_cols[i % cable_cols.size()]
		var to_in: Vector3 = Vector3(cos(a), 0.0, sin(a)) * 4.0
		for k in 3:
			var off := Vector3(-sin(a), 0.0, cos(a)) * (0.18 * float(k - 1))
			root.add_child(EnemyFX.make_cable(p + off + Vector3(0, 0.08, 0), to_in + off + Vector3(0, 0.08, 0), col, 0.09, 0.0))
		# Overhead sagging cables between neighbouring racks.
		var a2: float = TAU * (float(i + 1) + 0.25) / float(racks)
		var p2 := Vector3(cos(a2) * rr, 0.0, sin(a2) * rr)
		root.add_child(EnemyFX.make_cable(p + Vector3(0, 3.6, 0), p2 + Vector3(0, 3.6, 0), col, 0.07, 1.4))
	var sign: Label3D = EnemyFX.make_neon_sign("UNION WI-FI: CONNECTED (TO DOOM)", MAGENTA, 1.4, false)
	sign.position = Vector3(0, 7.5, -(arena_radius - 1.5))
	root.add_child(sign)
	var sign2: Label3D = EnemyFX.make_neon_sign("PURDUE MEMORIAL UNION // SERVER ROOM B", GOLD, 0.9, false)
	sign2.position = Vector3(0, 7.5, arena_radius - 1.5)
	sign2.rotation.y = PI
	root.add_child(sign2)
	var panel: Node3D = EnemyFX.make_holo_panel(Vector2(14.0, 2.4), MAGENTA)
	panel.position = Vector3(0, 7.5, -(arena_radius - 1.3))
	root.add_child(panel)


# =============================================================================================
# Visual tick (all peers)
# =============================================================================================

func _boss_visual_tick(delta: float) -> void:
	_um_apply_wp()
	_um_sync_stack_visuals()
	_um_update_visuals(delta)


func _um_update_visuals(delta: float) -> void:
	_vis_t += delta
	var aux: int = net_aux
	var phase: int = net_phase
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var near_cam: bool = cam == null or cam.global_position.distance_squared_to(global_position) < 22500.0
	if near_cam:
		_um_tick_leds()
		var fan_spd: float = (14.0 if phase >= 3 else 8.0) * delta
		for fan: Node3D in _um_fans:
			fan.rotation.z = fmod(fan.rotation.z + fan_spd, TAU)
	# Hover (P3).
	var tgt_h: float = 0.9 if phase >= 3 and not is_dead else 0.0
	_vis_hover = move_toward(_vis_hover, tgt_h, delta * 0.8) if delta > 0.0 else tgt_h
	if _v_core != null:
		_v_core.position.y = _vis_hover + (0.15 * sin(_vis_t * 2.2) if _vis_hover > 0.05 else 0.0)
	if _v_thruster != null:
		_v_thruster.visible = _vis_hover > 0.05
	for k in _v_hover.size():
		var hr: MeshInstance3D = _v_hover[k]
		hr.visible = _vis_hover > 0.05
		hr.rotation.y = _vis_t * (1.5 if k == 0 else -2.0)
	# Eye screen.
	var charging: bool = (aux & AUX_NOVA) != 0
	if _v_eye_mat != null and not is_dead:
		var ec: Color = CYAN
		var ee: float = 3.0 + 0.6 * sin(_vis_t * 3.0)
		match phase:
			1:
				ec = CYAN
			2:
				ec = Color(1.0, 0.35, 0.15)
			_:
				ec = BSOD_BLUE
				ee = 4.0
		if charging:
			ec = BSOD_BLUE.lerp(Color(0.8, 0.9, 1.0), 0.5 + 0.5 * sin(_vis_t * 20.0))
			ee = 8.0
		_v_eye_mat.albedo_color = ec
		_v_eye_mat.emission = ec
		_v_eye_mat.emission_energy_multiplier = ee
	if _v_eye_label != null and not is_dead:
		match phase:
			1:
				_v_eye_label.text = "ACCESS\nDENIED"
			2:
				_v_eye_label.text = "FIREWALL\n%d%%" % int(round(get_hack_progress() * 100.0))
			_:
				_v_eye_label.text = ":(\nLOOK AWAY" if charging else ":(\nFATAL_ERROR"
	if _v_light != null:
		_v_light.light_color = BSOD_BLUE if phase >= 3 else (Color(1.0, 0.35, 0.15) if phase == 2 else CYAN)
		_v_light.light_energy = 6.0 if charging else 2.5
	if _v_nova_ring != null:
		_v_nova_ring.visible = charging
		if charging:
			var s: float = 0.8 + 1.6 * fmod(_vis_t * 0.8, 1.0)
			_v_nova_ring.scale = Vector3.ONE * s
	# Stacks: uplink beams + bobbing labels.
	var core_pt: Vector3 = global_position + Vector3(0, EYE_Y + 1.6, 0)
	for i in _stack_vis.size():
		var vis: Dictionary = _stack_vis[i]
		var beam: MeshInstance3D = vis["beam"]
		if not bool(vis["dead"]) and beam != null and beam.is_inside_tree():
			var body: Node3D = _stacks[i] as Node3D
			_um_place_beam(beam, body.global_position + Vector3(0, 4.6, 0), core_pt)
			var bm: StandardMaterial3D = beam.material_override as StandardMaterial3D
			if bm != null:
				bm.emission_energy_multiplier = 3.0 + 2.0 * sin(_vis_t * 6.0 + float(i))
		elif bool(vis["dead"]):
			vis["spark_t"] = float(vis["spark_t"]) - delta
			if float(vis["spark_t"]) <= 0.0 and delta > 0.0:
				vis["spark_t"] = randf_range(0.9, 2.2)
				var b2: Node3D = _stacks[i] as Node3D
				if b2 != null and is_instance_valid(b2):
					_um_spawn_sparks(b2.global_position + Vector3(randf_range(-0.6, 0.6), randf_range(1.5, 4.2), 0.0), STACK_COLORS[i], 14)
	# Firewall shimmer.
	for j in _fw_bars.size():
		var bar: MeshInstance3D = _fw_bars[j]
		if bar != null and is_instance_valid(bar):
			bar.visible = fmod(_vis_t * 3.0 + float(j) * 0.37, 1.0) > 0.12
	# Terminals.
	var held: Array[bool] = [(aux & AUX_TERM_A) != 0, (aux & AUX_TERM_B) != 0]
	var solo: bool = (aux & AUX_SOLO) != 0
	var prog: int = int(round(get_hack_progress() * 100.0))
	for t in _term_vis.size():
		var tv: Dictionary = _term_vis[t]
		var lamp: StandardMaterial3D = tv["lamp"]
		var lc: Color = LIME if held[t] else ALERT_RED
		lamp.albedo_color = lc
		lamp.emission = lc
		var lbl: Label3D = tv["label"]
		lbl.text = "NODE %s  %s\nOVERRIDE %d%%" % ["A" if t == 0 else "B", "HELD" if held[t] else "HOLD [E]", prog]
		var pete: Node3D = tv["pete"]
		pete.visible = solo and held[t] and not held[1 - t] if false else (solo and held[t] and _um_pete_on(t, aux))
		if pete.visible:
			pete.rotation.y = sin(_vis_t * 2.0) * 0.4
	# Conveyor.
	if _conveyor_root != null and is_instance_valid(_conveyor_root):
		var length: float = float(_conveyor_root.get_meta(&"length", 10.0))
		var running: bool = phase == 2
		for k in _conveyor_items.size():
			var bag: Node3D = _conveyor_items[k]
			if running:
				bag.position.z = fmod(bag.position.z + delta * 1.6, length)
	_um_tick_fx(delta)


## Pete-Bot stands on the terminal the solo player is NOT latched to (host knows; clients: show on B).
func _um_pete_on(t: int, _aux: int) -> bool:
	if is_net_authority():
		return _term_actor[t] == null
	return t == 1


func _um_tick_leds() -> void:
	for e: Array in _led_mats:
		var m: StandardMaterial3D = e[0]
		if m == null:
			continue
		var base_e: float = float(e[1])
		if base_e < 1.0:
			m.emission_energy_multiplier = base_e * (0.3 + 0.7 * float(fmod(_vis_t * 13.0 + float(e[2]), 1.0) > 0.85))
			continue
		var on: bool = sin(_vis_t * float(e[3]) + float(e[2])) > -0.35
		m.emission_energy_multiplier = base_e if on else base_e * 0.12


func _um_get_fx_root() -> Node3D:
	if _fx_root != null and is_instance_valid(_fx_root):
		return _fx_root
	_fx_root = Node3D.new()
	_fx_root.name = "MainframeFX"
	_fx_root.top_level = true
	add_child(_fx_root)
	_fx_root.global_transform = Transform3D.IDENTITY
	return _fx_root


@warning_ignore("unused_parameter")
func _play_fx(kind: StringName, a: Vector3, b: Vector3, f: float, s: StringName) -> void:
	match kind:
		&"um_deny":
			_um_spawn_label(a, "ACCESS DENIED", ALERT_RED, 0.8)
		&"um_term":
			_um_spawn_label(a + Vector3(0, 2.6, 0), "OVERRIDE LINKED", LIME, 1.0)
		&"um_order":
			_um_spawn_label(a + Vector3(0, 2.2, 0), "ORDER UP!", Color(1.0, 0.3, 0.25), 1.2)
		&"um_fwdown":
			_um_spawn_ring(a, 3.0, 22.0, Color(1.0, 0.35, 0.15), 0.8)
			_um_spawn_label(a + Vector3(0, UM_TOP_Y + 3.0, 0), "FIREWALL DISABLED", LIME, 2.0)
		&"um_nova_warn":
			_um_spawn_label(a + Vector3(0, UM_TOP_Y + 2.2, 0), "BLUE SCREEN INCOMING - LOOK AWAY", BSOD_BLUE, maxf(0.5, f))
		&"um_nova":
			_um_spawn_ring(a + Vector3(0, EYE_Y, 0), 1.0, maxf(10.0, f), BSOD_BLUE, 0.7)
			_um_spawn_flash(a + Vector3(0, EYE_Y, 0), 6.0, BSOD_BLUE, 0.4)
		&"um_fizzle":
			_um_spawn_label(a + Vector3(0, 1.5, 0), "CHARGE INTERRUPTED", Color(1.0, 0.85, 0.3), 1.2)
			_um_spawn_sparks(a, BSOD_BLUE, 40)
		_:
			super._play_fx(kind, a, b, f, s)


func _um_spawn_label(pos: Vector3, text: String, col: Color, dur: float) -> void:
	if not is_inside_tree():
		return
	var l: Label3D = EnemyFX.make_neon_sign(text, col, 0.5, true)
	l.no_depth_test = true
	_um_get_fx_root().add_child(l)
	l.global_position = pos
	_fx.append({"node": l, "t": 0.0, "dur": dur, "kind": &"label", "r": 0.0})


func _um_spawn_ring(c: Vector3, r0: float, r1: float, col: Color, dur: float) -> void:
	if not is_inside_tree():
		return
	var mi: MeshInstance3D = EnemyFX.make_shock_ring(col, 0.08)
	_um_get_fx_root().add_child(mi)
	mi.global_position = c
	mi.scale = Vector3.ONE * r0
	_fx.append({"node": mi, "t": 0.0, "dur": dur, "kind": &"ring", "r": r0, "r1": r1})


func _um_spawn_flash(pos: Vector3, r: float, col: Color, dur: float) -> void:
	if not is_inside_tree():
		return
	var mi: MeshInstance3D = _um_sphere(_um_get_fx_root(), 1.0, Vector3.ZERO, _um_neon(Color(col.r, col.g, col.b, 0.5), 5.0, true))
	mi.global_position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.scale = Vector3.ONE * r * 0.3
	_fx.append({"node": mi, "t": 0.0, "dur": dur, "kind": &"flash", "r": r})


func _um_tick_fx(dt: float) -> void:
	var i: int = _fx.size() - 1
	while i >= 0:
		var e: Dictionary = _fx[i]
		var n: Node3D = e["node"]
		if n == null or not is_instance_valid(n):
			_fx.remove_at(i)
			i -= 1
			continue
		e["t"] = float(e["t"]) + dt
		var u: float = float(e["t"]) / maxf(0.01, float(e["dur"]))
		if u >= 1.0:
			n.queue_free()
			_fx.remove_at(i)
			i -= 1
			continue
		match e["kind"]:
			&"label":
				n.global_position.y += dt * 0.8
			&"ring":
				var r: float = lerpf(float(e["r"]), float(e["r1"]), 1.0 - pow(1.0 - u, 2.0))
				n.scale = Vector3.ONE * r
				var mi: MeshInstance3D = n as MeshInstance3D
				if mi != null and mi.material_override is ShaderMaterial:
					(mi.material_override as ShaderMaterial).set_shader_parameter(&"intensity", 1.0 - u)
			&"flash":
				n.scale = Vector3.ONE * float(e["r"]) * lerpf(0.3, 1.0, u)
		i -= 1
	var j: int = _sparks.size() - 1
	while j >= 0:
		var sp: Dictionary = _sparks[j]
		var sn: Node = sp["node"]
		sp["t"] = float(sp["t"]) + dt
		if sn == null or not is_instance_valid(sn) or float(sp["t"]) > 2.0:
			if sn != null and is_instance_valid(sn):
				sn.queue_free()
			_sparks.remove_at(j)
		j -= 1


# =============================================================================================
# Debug
# =============================================================================================

## Screenshots/tests: freeze the current phase in its signature moment (static; capture freezes physics).
func debug_showcase() -> void:
	super.debug_showcase()
	fight_active = true
	var g: Vector3 = global_position
	match net_phase:
		1:
			if is_net_authority():
				# One stack already blown to show the sparking death next to two live ones.
				if _stack_hp[1] > 0.0:
					_stack_hp[1] = 0.0
					hp = maxf(1.0, hp - max_hp * STACK_SHARE)
					_um_on_stack_destroyed(1, false)
			var fwd: Vector3 = -global_transform.basis.z
			telegraph_line(_eye_pos(), _eye_pos() + fwd.rotated(Vector3.UP, 0.5) * 16.0 + Vector3(0, -4.0, 0), 30.0, MAGENTA, 0.06)
		2:
			if is_net_authority():
				_term_held = [true, true]
				_solo_assist = true
				_hack_progress = 0.62
			telegraph_line(g + Vector3(0, GRID_HEIGHT + 2.2, 0), g + Vector3(10.0, 1.0, 9.0), 30.0, ALERT_RED, 0.05)
		3:
			if is_net_authority():
				_nova_charging = true
				_nova_t = 0.0
			telegraph_circle(g, 14.0, 30.0, BSOD_BLUE)
			_vis_hover = 0.9
			# Turn the BSOD eye toward the viewer so the P3 weakpoint is what the shot shows.
			var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
			var look_from: Vector3 = cam.global_position if cam != null else g + Vector3(0.0, 0.0, 10.0)
			var to_cam := Vector3(look_from.x - g.x, 0.0, look_from.z - g.z)
			if to_cam.length_squared() > 0.01:
				rotation.y = atan2(-to_cam.x, -to_cam.z)
	_um_pack_aux()
	_um_apply_wp()
	_um_sync_stack_visuals(true)
	_vis_t = 0.4
	_um_update_visuals(0.0)
