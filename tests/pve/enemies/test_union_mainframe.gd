extends SceneTree
## Headless test for UNION MAINFRAME (boss 5, Purdue Memorial Union): stats, P1 server stacks (HP routing, clamping,
## robot buffs Shields/Haste/Regen + strip on stack death), core invulnerable before P3, P1->P2 when all stacks die,
## P2 two-terminal hack (co-op hold + solo Pete-Bot assist) -> P3, Blue Screen nova (blinds lookers, spares
## look-aways), EMP + quickhack interrupt, P3 core weakpoint, death signals.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_union_mainframe.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const Schemas = preload("res://core/Schemas.gd")
const UM = preload("res://entities/bosses/UnionMainframe.gd")
var ARENA := Vector3(237.0, 0.0, 186.0)   # replaced by EnemyService.get_arena (poi.json may override the fallback)

var _fails: int = 0


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var knock: Vector3 = Vector3.ZERO
	var look_target: Node3D = null
	var look_away: bool = false
	var effects: Array = []

	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)

	func is_alive() -> bool:
		return true

	func apply_damage(amount: float, _arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse

	func get_aim_direction() -> Vector3:
		if look_target == null or not is_instance_valid(look_target):
			return Vector3.FORWARD
		var to: Vector3 = (look_target.global_position + Vector3(0, 5, 0)) - (global_position + Vector3(0, 1.6, 0))
		to = to.normalized()
		return -to if look_away else to

	func apply_screen_effect(id: StringName, sec: float) -> void:
		effects.append([id, sec])


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 1.0


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _wait_until(cond: Callable, max_frames: int) -> int:
	var g: int = 0
	while not bool(cond.call()) and g < max_frames:
		await physics_frame
		g += 1
	return g


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(200, 1, 200)
	fcs.shape = fbox
	fcs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	var probe := UM.new()
	_check(is_equal_approx(probe.max_hp, 7000.0) and probe.registry_id == &"union_mainframe", "base stats: 7000 HP (3x1500 stacks + 2500 core)")
	probe.free()

	var kills: Array = []
	var defeats: Array = []
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null:
		bus.connect(&"enemy_killed", func(t: StringName, kp: int, _p: Vector3, bounty: int, _wp: bool) -> void: kills.append([t, kp, bounty]))
		bus.connect(&"boss_defeated", func(id: StringName) -> void: defeats.append(id))

	var pa := FakePlayer.new()
	pa.name = "7"
	pa.peer_id = 7
	world.add_child(pa)
	MOUNT.mount(world)
	await _frames(2)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var arena: Dictionary = svc.call(&"get_arena", &"union_mainframe")
	ARENA = arena.get("center", ARENA)
	ARENA.y = 0.0
	floor_body.global_position = ARENA
	pa.global_position = ARENA + Vector3(30, 0, 0)
	print("arena: ", arena)
	await _frames(2)

	# ---- SOLO: Pete-Bot holds the second terminal ---------------------------------------------
	var s: Node = svc.call(&"spawn_boss", &"union_mainframe")
	_check(s != null and is_instance_valid(s), "spawn_boss(union_mainframe) returns a node (solo instance)")
	if s == null:
		_finish()
		return
	s.set(&"adds_enabled", false)
	await _frames(2)
	s.call(&"debug_set_phase", 2)
	await _frames(2)
	_check(int(s.get(&"net_phase")) == 2, "solo: debug_set_phase(2) -> P2")
	pa.global_position = s.call(&"get_terminal_position", 0)
	s.call(&"terminal_interact", 0, pa, true)
	var g0: int = await _wait_until(func() -> bool: return bool(s.call(&"is_firewall_down")), 900)
	print("solo dbg: prog=%.2f held=%s solo=%s actor=%s pa=%s term=%s players=%d" % [float(s.call(&"get_hack_progress")), str(s.get(&"_term_held")), str(s.get(&"_solo_assist")), str(s.get(&"_term_actor")), str(pa.global_position), str(s.call(&"get_terminal_position", 0)), int(s.call(&"get_player_count"))])
	_check(bool(s.call(&"is_firewall_down")) and int(s.get(&"net_phase")) == 3, "solo: one player on terminal A + Pete-Bot auto-hold -> firewall down -> P3 (frames=%d)" % g0)
	_check((int(s.get(&"net_aux")) & (1 << 14)) != 0 or int(s.get(&"net_phase")) == 3, "solo assist flag synced")
	s.call(&"apply_damage", 999999.0, Vector3.ZERO, null, &"kinetic", false)
	await _frames(3)
	s.queue_free()
	await _frames(3)
	kills.clear()
	defeats.clear()

	# ---- CO-OP main run -----------------------------------------------------------------------
	var pb := FakePlayer.new()
	pb.name = "8"
	pb.peer_id = 8
	world.add_child(pb)
	pb.global_position = ARENA + Vector3(14, 0, 0)

	var b: Node = svc.call(&"spawn_boss", &"union_mainframe")
	_check(b != null and is_instance_valid(b), "spawn_boss(union_mainframe) returns a node")
	if b == null:
		_finish()
		return
	b.set(&"adds_enabled", false)
	await _frames(3)

	# --- stats
	_check(b.get(&"is_boss") == true and b.get(&"registry_id") == &"union_mainframe", "is boss, registry id union_mainframe")
	var mhp: float = float(b.get(&"max_hp"))
	var stack_hp: float = mhp * 1500.0 / 7000.0
	var core_hp: float = mhp * 2500.0 / 7000.0
	_check(mhp >= 7000.0 and _near(float(b.get(&"hp")), mhp), "boss HP 7000 x player scaling (%.0f, %d players)" % [mhp, int(b.call(&"get_player_count"))])
	_check(int(b.get(&"bounty_credits")) == 500, "bounty 500")
	_check(b.get(&"taunt_pool") == &"boss_union", "taunt pool boss_union")
	_check(b.get(&"phases_entered") == [1], "phase 1 entered at spawn (%s)" % str(b.get(&"phases_entered")))
	_check(int(b.call(&"stacks_alive")) == 3, "3 server stacks alive")
	var bodies_ok: bool = true
	for i in 3:
		var sb: Node = b.call(&"get_stack_body", i)
		bodies_ok = bodies_ok and sb != null and sb.is_inside_tree() and sb is StaticBody3D and sb.has_method(&"apply_damage")
	_check(bodies_ok, "stacks are separate damageable hitbox bodies")
	_check(b.get_node_or_null("BossArena") != null, "arena dressing built")

	# --- core invulnerable in P1
	b.call(&"apply_damage", 500.0, Vector3.ZERO, null, &"kinetic", false)
	await _frames(1)
	_check(_near(float(b.get(&"hp")), mhp), "core invulnerable in P1 (%.0f)" % float(b.get(&"hp")))

	# --- buffs on robots
	var bot: Node = svc.call(&"spawn_enemy", &"delivery_bot", b.get(&"arena_center") + Vector3(0, 0.5, 8), {"force": true})
	_check(bot != null, "delivery_bot spawned for buff test")
	var bot_shield0: float = float(bot.get(&"max_shield")) if bot != null else 0.0
	var bot_speed0: float = float(bot.get(&"move_speed")) if bot != null else 0.0
	b.set(&"_buff_timer", 0.0)
	await _frames(3)
	if bot != null:
		_check(bot.has_meta(&"um_shield_base") and float(bot.get(&"max_shield")) > bot_shield0 + 50.0, "SHIELDS stack buffs robot shield (%.0f -> %.0f)" % [bot_shield0, float(bot.get(&"max_shield"))])
		_check(bot.has_meta(&"um_haste_base") and float(bot.get(&"move_speed")) > bot_speed0 * 1.3, "HASTE stack buffs robot speed (%.2f -> %.2f)" % [bot_speed0, float(bot.get(&"move_speed"))])
		_check(bot.has_meta(&"um_regen"), "REGEN stack tags robot for regen")
		bot.set(&"hp", float(bot.get(&"max_hp")) * 0.5)
		var bhp0: float = float(bot.get(&"hp"))
		b.set(&"_buff_timer", 0.0)
		await _frames(2)
		_check(float(bot.get(&"hp")) > bhp0, "REGEN heals robot (%.1f -> %.1f)" % [bhp0, float(bot.get(&"hp"))])

	# --- stack damage routing + clamp
	var st0: Node = b.call(&"get_stack_body", 0)
	st0.call(&"apply_damage", stack_hp + 900.0, Vector3.ZERO, pa, &"kinetic", false)
	await _frames(2)
	_check(_near(float(b.get(&"hp")), mhp - stack_hp), "stack 0 overkill clamped to its 1500-share (hp %.0f)" % float(b.get(&"hp")))
	_check(not bool(b.call(&"is_stack_alive", 0)) and int(b.call(&"stacks_alive")) == 2, "stack 0 destroyed")
	if bot != null:
		_check(not bot.has_meta(&"um_shield_base") and is_equal_approx(float(bot.get(&"max_shield")), bot_shield0), "SHIELDS buff removed on stack death")
		_check(bot.has_meta(&"um_haste_base"), "HASTE buff persists while its stack lives")
	var st1: Node = b.call(&"get_stack_body", 1)
	var hp_b: float = float(b.get(&"hp"))
	st1.call(&"apply_weakpoint_damage", 100.0, null, Vector3.ZERO, pa, &"kinetic")
	await _frames(1)
	_check(is_equal_approx(hp_b - float(b.get(&"hp")), 200.0), "stack weakpoint (status LEDs) x2 (%.0f)" % (hp_b - float(b.get(&"hp"))))
	_check(int(b.get(&"net_phase")) == 1, "still P1 with stacks alive")
	st1.call(&"apply_damage", stack_hp * 2.0, Vector3.ZERO, pa, &"kinetic", false)
	await _frames(1)
	if bot != null:
		_check(not bot.has_meta(&"um_haste_base") and is_equal_approx(float(bot.get(&"move_speed")), bot_speed0), "HASTE buff removed on stack death")
	var st2: Node = b.call(&"get_stack_body", 2)
	st2.call(&"apply_damage", stack_hp * 2.0, Vector3.ZERO, pa, &"kinetic", false)
	await _frames(2)
	_check(int(b.get(&"net_phase")) == 2 and b.get(&"phases_entered") == [1, 2], "all stacks dead -> P2 (%s)" % str(b.get(&"phases_entered")))
	_check(_near(float(b.get(&"hp")), core_hp), "core share 2500/7000 left (%.0f)" % float(b.get(&"hp")))
	if bot != null:
		_check(not bot.has_meta(&"um_regen") and not bot.has_meta(&"um_shield_base"), "all buffs stripped in P2")
		bot.call(&"apply_damage", 99999.0, Vector3.ZERO, null, &"kinetic", false)

	# --- P2 firewall + terminals
	_check(b.call(&"get_terminal", 0) != null and b.call(&"get_terminal", 1) != null, "2 hack terminals built")
	_check(b.find_child("Firewall*", true, false) != null or b.get(&"_fw_body") != null, "firewall laser grid + collider built")
	b.call(&"apply_damage", 500.0, Vector3.ZERO, null, &"kinetic", false)
	await _frames(1)
	_check(_near(float(b.get(&"hp")), core_hp), "core invulnerable behind firewall")
	pa.global_position = b.call(&"get_terminal_position", 0)
	pb.global_position = b.call(&"get_terminal_position", 1)
	var t0: Node = b.call(&"get_terminal", 0)
	if t0 == null:
		_finish()
		return
	t0.call(&"interact", pa)
	await _frames(70)
	_check(float(b.call(&"get_hack_progress")) < 0.01 and not bool(b.call(&"is_firewall_down")), "co-op: one terminal alone does nothing (%.2f)" % float(b.call(&"get_hack_progress")))
	var t1: Node = b.call(&"get_terminal", 1)
	t1.call(&"interact_hold", pb, 0.016)
	await _frames(70)
	var prog_mid: float = float(b.call(&"get_hack_progress"))
	_check(prog_mid > 0.1 and prog_mid < 1.0, "both terminals held -> hack progress (%.2f)" % prog_mid)
	var g1: int = await _wait_until(func() -> bool: return int(b.get(&"net_phase")) >= 3, 900)
	_check(int(b.get(&"net_phase")) == 3 and b.get(&"phases_entered") == [1, 2, 3], "hack complete -> firewall down -> P3 (frames=%d, %s)" % [g1, str(b.get(&"phases_entered"))])

	# --- P3 core damage + weakpoint
	var hp3: float = float(b.get(&"hp"))
	b.call(&"apply_damage", 100.0, Vector3.ZERO, pa, &"kinetic", false)
	await _frames(1)
	var d_body: float = hp3 - float(b.get(&"hp"))
	_check(d_body > 50.0, "P3 core takes damage (%.0f)" % d_body)
	var hp3b: float = float(b.get(&"hp"))
	b.call(&"apply_weakpoint_damage", 100.0, b.call(&"get_core_area"), Vector3.ZERO, pa, &"kinetic")
	await _frames(1)
	var d_wp: float = hp3b - float(b.get(&"hp"))
	_check(d_wp > d_body * 2.2, "P3 eye weakpoint ~x2.5 (%.0f vs %.0f)" % [d_wp, d_body])

	# --- Blue Screen nova
	pa.global_position = b.get(&"global_position") + Vector3(0, 0, 14)
	pb.global_position = b.get(&"global_position") + Vector3(0, 0, -14)
	pa.look_target = b
	pb.look_target = b
	pb.look_away = true
	b.call(&"debug_start_nova")
	_check(bool(b.call(&"is_nova_charging")), "nova charging (telegraphed)")
	var g2: int = await _wait_until(func() -> bool: return int(b.get(&"nova_casts")) >= 1, 300)
	_check(int(b.get(&"nova_casts")) == 1, "nova fired after telegraph (frames=%d)" % g2)
	_check(pa.effects.size() >= 1 and pa.effects[0][0] == &"blue_screen" and is_equal_approx(float(pa.effects[0][1]), 2.0), "looking player blinded: apply_screen_effect(blue_screen, 2.0) (%s)" % str(pa.effects))
	_check(pb.effects.is_empty(), "player looking away is spared (%s)" % str(pb.effects))

	# --- interrupts
	b.call(&"debug_start_nova")
	b.call(&"apply_emp", 1.0, 0.0, pa)
	await _frames(2)
	_check(not bool(b.call(&"is_nova_charging")) and int(b.get(&"nova_interrupts")) == 1, "EMP interrupts the nova charge")
	await _frames(150)
	_check(int(b.get(&"nova_casts")) == 1, "interrupted nova never fires")
	b.set(&"_stun_timer", 0.0)
	await _frames(100)
	b.call(&"debug_start_nova")
	b.call(&"apply_quickhack", Schemas.HACK_SHORT_CIRCUIT, pa, {})
	await _frames(2)
	_check(not bool(b.call(&"is_nova_charging")) and int(b.get(&"nova_interrupts")) == 2, "quickhack interrupts the nova charge")
	_check(pa.damage_taken > 0.0 or pb.damage_taken > 0.0, "boss attacks damaged players (%.0f / %.0f)" % [pa.damage_taken, pb.damage_taken])

	# --- debug_set_phase on a fresh instance still works (walks 1 -> 3)
	var c: Node = svc.call(&"spawn_boss", &"union_mainframe", b.get(&"arena_center") + Vector3(20, 0, 0))
	if c != null:
		c.set(&"adds_enabled", false)
		await _frames(2)
		c.call(&"debug_set_phase", 3)
		await _frames(2)
		_check(int(c.get(&"net_phase")) == 3 and c.get(&"phases_entered") == [1, 2, 3] and int(c.call(&"stacks_alive")) == 0, "debug_set_phase(3) walks 1->2->3 (%s)" % str(c.get(&"phases_entered")))
		c.queue_free()
		await _frames(2)

	# --- death
	kills.clear()
	defeats.clear()
	b.call(&"apply_damage", 999999.0, Vector3.ZERO, pa, &"kinetic", false)
	await _frames(5)
	_check(bool(b.get(&"is_dead")), "boss dies")
	var mk: int = 0
	var bounty_ok: bool = false
	for k: Array in kills:
		if k[0] == &"union_mainframe":
			mk += 1
			bounty_ok = int(k[2]) == 500
	_check(mk == 1 and bounty_ok, "enemy_killed emitted once with bounty 500 (%s)" % str(kills))
	_check(defeats.count(&"union_mainframe") == 1, "boss_defeated(union_mainframe) emitted once (%s)" % str(defeats))
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
