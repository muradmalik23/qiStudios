extends SceneTree
## Headless test: Scooter Swarmer (registry id `scooter`).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_scooter.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""
	var knock: Vector3 = Vector3.ZERO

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


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


func _kills_of(t: StringName) -> Array:
	var out: Array = []
	for k: Array in _kills:
		if k[0] == t:
			out.append(k)
	return out


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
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
	player.global_position = Vector3.ZERO
	MOUNT.mount(world)
	await _frames(2)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"enemy_killed"):
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, b: int, w: bool) -> void: _kills.append([t, k, p, b, w]))

	# --- stats (GDD §3)
	var e: Node = svc.call(&"spawn_enemy", &"scooter", Vector3(0, 0.5, -14), {})
	_check(e != null and is_instance_valid(e), "spawn_enemy(scooter) returns a node")
	if e == null:
		_finish()
		return
	_check(is_equal_approx(float(e.get("max_hp")), 30.0), "max_hp 30 (%.1f)" % float(e.get("max_hp")))
	_check(is_equal_approx(float(e.get("move_speed")), 11.0), "move_speed 11")
	_check(int(e.get("bounty_credits")) == 4, "bounty 4")
	_check(StringName(e.get("enemy_type")) == &"scooter", "enemy_type scooter")
	_check(String(e.get("enemy_display_name")) == "Scooter Swarmer", "display name")
	_check(StringName(e.get("taunt_pool")) == &"robot_scooter", "taunt_pool robot_scooter")
	var socket: Node3D = e.find_child("Socket_Weakpoint", true, false) as Node3D
	_check(socket != null, "Socket_Weakpoint (battery) present")
	_check(e.call(&"get_weakpoint_areas").size() >= 1, "weakpoint area registered")

	# --- ram: 12 dmg then bounce back
	var rammed: bool = false
	var saw_bounce: bool = false
	for i in 360:
		await physics_frame
		if not is_instance_valid(e):
			break
		if player.damage_taken >= 11.9 and not rammed:
			rammed = true
		if rammed and (int(e.get("net_aux")) & 8) != 0:
			saw_bounce = true
		if saw_bounce:
			break
	_check(rammed, "ram damages player (%.1f)" % player.damage_taken)
	_check(is_equal_approx(player.damage_taken, 12.0) or player.damage_taken >= 12.0, "ram dmg = 12 per hit")
	_check(player.last_type == &"impact", "ram damage type impact (%s)" % player.last_type)
	_check(saw_bounce, "bounce-back mode after ram (net_aux BOUNCE)")
	_check(player.knock.length() > 1.0, "ram pushes the player")

	# --- weakpoint 2x
	var hp0: float = _pool(e)
	e.call(&"apply_damage", 5.0, socket.global_position if socket else Vector3.ZERO, null, &"kinetic", true)
	_check(is_equal_approx(hp0 - _pool(e), 10.0), "battery weakpoint 2x (%.1f)" % (hp0 - _pool(e)))

	# --- normal lethal hit (no kick: ranged source = null)
	e.call(&"apply_damage", 999.0, Vector3(0, 1, -10), null, &"kinetic", false)
	await _frames(2)
	_check(bool(e.get("is_dead")), "lethal ranged hit kills instantly")
	var sk: Array = _kills_of(&"scooter")
	_check(sk.size() == 1, "enemy_killed once (got %d)" % sk.size())
	if sk.size() == 1:
		_check(int(sk[0][3]) == 4, "enemy_killed bounty 4 (%d)" % int(sk[0][3]))
	await _frames(70)

	# --- kick: melee-range hit launches, then it explodes on landing (40 AoE to robots)
	_kills.clear()
	var victim: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -13), {})
	var s2: Node = svc.call(&"spawn_enemy", &"scooter", Vector3(0, 0.5, -2), {})
	await _frames(2)
	if victim:
		victim.set_physics_process(false)
	var v0: float = _pool(victim) if victim else 0.0
	s2.call(&"apply_damage", 95.0, s2.global_position + Vector3(0, 0.5, 0), player, &"kinetic", false)
	_check(not bool(s2.get("is_dead")), "kicked scooter survives the kick itself")
	await _frames(1)
	_check((int(s2.get("net_aux")) & 4) != 0, "kicked scooter is LAUNCHED (net_aux)")
	var max_y: float = 0.0
	var last_p: Vector3 = Vector3.ZERO
	for i in 240:
		await physics_frame
		if not is_instance_valid(s2) or bool(s2.get("is_dead")):
			break
		last_p = (s2 as Node3D).global_position
		max_y = maxf(max_y, last_p.y)
	print("INFO: kicked scooter last pos %s, victim at %s" % [str(last_p), str((victim as Node3D).global_position) if victim else "-"])
	_check(max_y > 2.0, "launch arc goes airborne (peak %.1f m)" % max_y)
	_check(not is_instance_valid(s2) or bool(s2.get("is_dead")), "launched scooter detonates on landing")
	sk = _kills_of(&"scooter")
	_check(sk.size() == 1 and int(sk[0][1]) == 7, "detonation credited to kicker peer 7 (%s)" % str(sk))
	if victim and is_instance_valid(victim):
		var lost: float = v0 - _pool(victim)
		_check(lost >= 19.9 or bool(victim.get("is_dead")), "landing AoE damages nearby robot (%.1f lost)" % lost)
	await _frames(70)

	# --- melee damage type always kicks; strong knockback kicks
	var s3: Node = svc.call(&"spawn_enemy", &"scooter", Vector3(10, 0.5, -10), {})
	await _frames(2)
	s3.call(&"apply_damage", 5.0, &"melee", null, s3.global_position)
	_check((int(s3.get("net_aux")) & 4) != 0 or bool(s3.get("_launched")), "damage_type melee launches")
	var s4: Node = svc.call(&"spawn_enemy", &"scooter", Vector3(-10, 0.5, -10), {})
	await _frames(2)
	s4.call(&"apply_knockback", Vector3(0, 3, -8))
	_check(bool(s4.get("_launched")), "big knockback (>=6.5) launches")
	var s5: Node = svc.call(&"spawn_enemy", &"scooter", Vector3(-10, 0.5, -30), {})
	await _frames(2)
	s5.call(&"apply_knockback", Vector3(0, 0, -3))
	_check(not bool(s5.get("_launched")), "small knockback does not launch")
	s5.call(&"debug_showcase")
	await _frames(2)
	_check(is_instance_valid(s5), "debug_showcase runs")
	await _frames(200)
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
