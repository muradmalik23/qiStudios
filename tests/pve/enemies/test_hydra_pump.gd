extends SceneTree
## Headless test: HYDRA PUMP boss (GDD §4 boss 1).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_hydra_pump.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []
var _defeated: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""
	var knock: Vector3 = Vector3.ZERO
	var statuses: Dictionary = {}

	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)

	func is_alive() -> bool:
		return true

	func apply_damage(amount: float, arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		if arg2 is StringName or arg2 is String:
			last_type = StringName(arg2)
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse

	func apply_status(id: StringName, params: Dictionary = {}) -> void:
		statuses[id] = params


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


## Wait simulated seconds (the project runs physics at 120 Hz).
func _secs(s: float) -> void:
	await _frames(int(ceil(s * float(Engine.physics_ticks_per_second))))


func _hp_sum(b: Node) -> float:
	return float(b.get("hp")) + float(b.get("shield"))


func _kill_adds(boss: Node) -> int:
	var n: int = 0
	for e: Node in root.get_tree().get_nodes_in_group(&"enemies"):
		if e != boss and is_instance_valid(e) and not bool(e.get("is_dead")):
			e.call(&"apply_damage", 999999.0, Vector3.ZERO, null, &"kinetic", false)
			n += 1
	return n


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	fcs.shape = box
	fcs.position.y = -0.5
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	var player := FakePlayer.new()
	player.name = "7"
	world.add_child(player)
	var p2 := FakePlayer.new()
	p2.name = "8"
	p2.peer_id = 8
	world.add_child(p2)
	p2.global_position = Vector3(150, 0, 150)   # parked outside the arena until needed
	MOUNT.mount(world)
	await _frames(2)

	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"enemy_killed"):
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, b: int, w: bool) -> void: _kills.append([t, k, p, b, w]))
	if bus != null and bus.has_signal(&"boss_defeated"):
		bus.connect(&"boss_defeated", func(id: Variant) -> void: _defeated.append(id))

	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var boss: Node = svc.call(&"spawn_boss", &"hydra_pump", Vector3.INF, {"hp_mult": 1.0})
	_check(boss != null and is_instance_valid(boss), "spawn_boss(hydra_pump) returns a node")
	if boss == null:
		_finish()
		return
	boss.set(&"auto_attacks", false)
	var center: Vector3 = boss.get("arena_center")
	player.global_position = center + Vector3(10, 0, 0)
	await _frames(3)

	# --- stats
	_check(is_equal_approx(float(boss.get("max_hp")), 5000.0), "max_hp 5000 (%.0f)" % float(boss.get("max_hp")))
	_check(is_equal_approx(float(boss.get("max_shield")), 1000.0), "max_shield 1000")
	_check(int(boss.get("bounty_credits")) == 1500, "bounty 1500")
	var th: Array = boss.get("phase_thresholds")
	_check(th.size() == 2 and is_equal_approx(float(th[0]), 0.66) and is_equal_approx(float(th[1]), 0.33), "phase thresholds [0.66, 0.33]")
	_check(int(boss.get("net_phase")) == 1, "starts in phase 1")
	_check(int(boss.call(&"heads_alive_count")) == 3, "3 hose heads alive")
	_check(StringName(boss.get("taunt_pool")) == &"boss_hydra", "taunt pool boss_hydra")
	_check(is_equal_approx(float(boss.call(&"head_max_hp")), 600.0), "head HP 600")
	_check(float(boss.call(&"knockback_scale")) == 0.0, "stationary: knockback_scale 0")

	# --- nozzle weakpoint 2x routed to head HP
	var wps: Array = boss.get("_nozzle_wps")
	_check(wps.size() == 3 and wps[0] != null, "3 nozzle weakpoint areas")
	var head_dmg: Array = boss.get("head_dmg")
	if wps.size() == 3 and wps[0] != null:
		var wp0: Area3D = wps[0]
		_check(is_equal_approx(float(wp0.get_meta(&"weakpoint_multiplier", 0.0)), 2.0), "nozzle weakpoint_multiplier 2.0")
		_check(wp0.get_meta(&"damage_owner", null) == boss, "nozzle damage_owner = boss")
		var dealt: float = float(boss.call(&"apply_weakpoint_damage", 100.0, wp0, wp0.global_position, player, &"kinetic"))
		_check(is_equal_approx(dealt, 200.0), "nozzle weakpoint doubles damage (%.1f)" % dealt)
		_check(is_equal_approx(float(head_dmg[0]), 200.0), "nozzle damage goes to head 0 HP (%.1f)" % float(head_dmg[0]))
	# housing armor while heads are up
	var body_pos: Vector3 = boss.global_position + Vector3(0, 3.0, 2.8)
	var d_body: float = float(boss.call(&"apply_damage", 100.0, body_pos, player, &"kinetic", false))
	_check(is_equal_approx(d_body, 50.0), "housing armored 50%% while heads alive (%.1f)" % d_body)

	# --- P1 signature: pressure jet (telegraph -> damage + push)
	var dmg0: float = player.damage_taken
	var ok_jet: bool = bool(boss.call(&"debug_fire_jet", 2, player))
	var js: Array = boss.get("jet_state")
	_check(ok_jet and int(js[2]) == 1, "jet starts with a telegraph (aiming state)")
	await _secs(0.5)
	_check(player.damage_taken == dmg0, "no damage during the telegraph")
	await _secs(0.5 + 2.2 + 0.1)
	var jet_dmg: float = player.damage_taken - dmg0
	_check(jet_dmg >= 20.0 and jet_dmg <= 70.0, "pressure jet deals ~25 dmg/s (%.1f over 2.2 s)" % jet_dmg)
	_check(player.knock.length() > 0.5, "pressure jet pushes the player (%s)" % str(player.knock))
	await _secs(0.3)
	_check(int(js[2]) == 0, "jet ends")
	# flood slow
	_check(player.statuses.has(&"slow") and is_equal_approx(float((player.statuses[&"slow"] as Dictionary).get("mult", 0.0)), 0.8), "flood applies -20%% move slow")

	# --- sever head 0 (P1: no regrow yet)
	var hmax: float = float(boss.call(&"head_max_hp"))
	var need: float = (hmax - float(head_dmg[0])) / 2.0 + 1.0
	boss.call(&"apply_weakpoint_damage", need, wps[0], (wps[0] as Area3D).global_position, player, &"kinetic")
	var alive: Array = boss.get("head_alive")
	var regrow: Array = boss.get("head_regrow")
	_check(not bool(alive[0]), "head 0 severed at 600 HP")
	_check(float(regrow[0]) < 0.0, "no regrow timer in phase 1")
	_check(not bool((wps[0] as Area3D).monitorable), "severed nozzle weakpoint disabled")
	boss.call(&"heal", 99999.0)

	# --- phase 2
	boss.call(&"debug_set_phase", 2)
	await _frames(2)
	_check(int(boss.get("net_phase")) == 2, "phase 1 -> 2 at 66%")
	_check(absf(float(regrow[0]) - 20.0) < 0.5, "phase 2 starts 20 s regrow on the severed head (%.2f)" % float(regrow[0]))
	regrow[0] = 0.1
	await _frames(15)
	_check(bool(alive[0]), "head 0 regrows when the timer expires")
	_check(bool((wps[0] as Area3D).monitorable), "regrown nozzle weakpoint re-enabled")
	var adds: int = 0
	for f in 30:
		await _frames(10)
		var cnt: int = root.get_tree().get_nodes_in_group(&"enemies").size() - 1
		if cnt > 0:
			await _frames(5)
			adds = _kill_adds(boss)
			break
	_check(adds >= 1, "phase 2 spawns scooter adds (%d)" % adds)
	await _frames(2)
	boss.call(&"heal", 99999.0)

	# --- cryo freezes a stump: no regrow
	var need1: float = (hmax - float(head_dmg[1])) / 2.0 + 1.0
	boss.call(&"apply_weakpoint_damage", need1, wps[1], (wps[1] as Area3D).global_position, player, &"kinetic")
	_check(not bool(alive[1]) and absf(float(regrow[1]) - 20.0) < 0.2, "head 1 severed in P2 -> 20 s regrow timer")
	await _frames(2)
	var spos: Vector3 = boss.call(&"debug_stump_pos", 1)
	boss.call(&"apply_damage", 10.0, spos, player, &"cryo", false)
	await _frames(2)
	var frozen: Array = boss.get("stump_frozen")
	_check(not bool(frozen[1]), "one cryo hit is not enough")
	boss.call(&"apply_damage", 10.0, spos, player, &"cryo", false)
	_check(bool(frozen[1]) and float(regrow[1]) < 0.0, "2 cryo hits freeze the stump and cancel regrow")
	await _frames(40)
	_check(not bool(alive[1]), "frozen stump stays severed")
	# apply_cryo path goes into the stump, not the housing
	var need2: float = (hmax - float(head_dmg[2])) / 2.0 + 1.0
	boss.call(&"apply_weakpoint_damage", need2, wps[2], (wps[2] as Area3D).global_position, player, &"kinetic")
	boss.call(&"apply_cryo", 2.0, player)
	_check(bool(frozen[2]) and float(boss.get("cryo_stacks")) == 0.0, "apply_cryo(2) freezes the open stump instead of the body")
	boss.call(&"heal", 99999.0)

	# --- P2 signature: Fountain Run ring (grounded hit, jump clears)
	await _frames(5)
	_kill_adds(boss)
	await _frames(2)
	var dr0: float = player.damage_taken
	boss.call(&"debug_ring")
	_check(int(boss.get("ring_state")) == 1, "ring telegraph (charging)")
	await _secs(1.5 + 2.2 + 0.3)
	var ring_dmg: float = player.damage_taken - dr0
	_check(ring_dmg >= 34.0 and ring_dmg <= 36.0, "ring hits a grounded player once (%.1f)" % ring_dmg)
	player.global_position = center + Vector3(10, 2.0, 0)
	var dr1: float = player.damage_taken
	boss.call(&"debug_ring")
	await _secs(1.5 + 2.2 + 0.3)
	_check(player.damage_taken == dr1, "jumping player clears the ring (%.1f, last=%s, y=%.2f)" % [player.damage_taken - dr1, str(player.last_type), player.global_position.y])
	player.global_position = center + Vector3(10, 0, 0)

	# --- phase 3
	boss.call(&"debug_set_phase", 3)
	await _frames(2)
	_check(int(boss.get("net_phase")) == 3, "phase 2 -> 3 at 33%")
	var core_wp: Area3D = boss.get("_core_wp")
	_check(core_wp != null and bool(core_wp.monitorable), "core weakpoint active in phase 3")
	boss.call(&"heal", 1200.0)
	var hk: float = float(boss.call(&"apply_damage", 100.0, body_pos, player, &"kinetic", false))
	var ht: float = float(boss.call(&"apply_damage", 100.0, body_pos, player, &"tesla", false))
	_check(is_equal_approx(hk, 100.0) and is_equal_approx(ht / hk, 1.5), "tesla +50%% in P3 (kinetic %.1f, tesla %.1f)" % [hk, ht])
	await _frames(5)
	var cpos: Vector3 = boss.call(&"debug_core_pos")
	var cd: float = float(boss.call(&"apply_weakpoint_damage", 210.0, core_wp, cpos, player, &"kinetic"))
	_check(cd >= 400.0 and float(boss.get("core_shatter_t")) > 5.0, "core shatters after 400 damage (%.1f dealt)" % cd)
	var hs: float = float(boss.call(&"apply_damage", 100.0, body_pos, player, &"kinetic", false))
	_check(is_equal_approx(hs, 300.0), "shattered core: 3x damage taken (%.1f)" % hs)
	boss.call(&"heal", 1500.0)

	# --- P3 signature: electrified water, dry ledge is safe
	var pads: Array = boss.call(&"debug_pad_positions")
	p2.global_position = (pads[0] as Vector3) + Vector3(0, 0.4, 0)
	var ds0: float = player.damage_taken
	var dp0: float = p2.damage_taken
	await _secs(3.0 + 2.0)
	_check(player.damage_taken - ds0 >= 15.0 and player.last_type == &"shock", "electrified flood shocks a grounded player in the water (%.1f)" % (player.damage_taken - ds0))
	_check(p2.damage_taken == dp0, "player on a dry ledge takes no shock")

	# --- head HP scales with the per-player-count hp multiplier (like the core)
	boss.call(&"apply_hp_multiplier", 2.0)
	_check(is_equal_approx(float(boss.call(&"head_max_hp")), 1200.0), "head HP scales with hp_mult x2 (%.0f)" % float(boss.call(&"head_max_hp")))

	# --- death
	boss.call(&"apply_damage", 999999.0, body_pos, player, &"kinetic", false)
	await _frames(2)
	_check(bool(boss.get("is_dead")), "boss dies on lethal damage")
	var mine: Array = []
	for k: Array in _kills:
		if StringName(k[0]) == &"hydra_pump":
			mine.append(k)
	_check(mine.size() == 1, "enemy_killed(hydra_pump) exactly once (got %d)" % mine.size())
	if mine.size() >= 1:
		_check(int(mine[0][3]) == 1500, "enemy_killed bounty 1500 (%d)" % int(mine[0][3]))
	_check(_defeated.size() == 1 and StringName(str(_defeated[0])) == &"hydra_pump", "boss_defeated(hydra_pump) once (%s)" % str(_defeated))
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	# Tear the world down before quitting so nothing touches freed physics/render state at exit.
	var w: Node = root.get_node_or_null("World")
	if w != null:
		w.queue_free()
	await _frames(4)
	quit(0 if _fails == 0 else 1)
