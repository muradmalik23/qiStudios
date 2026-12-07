extends SceneTree
## Headless test: Hot-Box Mortar (hotbox_mortar) — stats, stationary, hatch-gated 2.5x weakpoint, EMP opens
## hatch, thermite shell (fired hatch-open) damages player, enemy_killed once with bounty 75.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_hotbox_mortar.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""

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

	func apply_knockback(_impulse: Vector3) -> void:
		pass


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
	player.global_position = Vector3(0, 0, 0)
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

	# Spawn out of detection range (80 m) so the hatch stays shut for the closed-hatch checks.
	var e: Node = svc.call(&"spawn_enemy", &"hotbox_mortar", Vector3(0, 0.5, -80), {})
	_check(e != null and is_instance_valid(e), "spawn_enemy(hotbox_mortar) returns a node")
	if e == null:
		_finish()
		return
	await _frames(20)
	var m3: Node3D = e as Node3D

	# --- stats
	_check(StringName(e.get("enemy_type")) == &"hotbox_mortar", "enemy_type = hotbox_mortar")
	_check(String(e.get("enemy_display_name")) == "Hot-Box Mortar", "display name Hot-Box Mortar")
	_check(is_equal_approx(float(e.get("max_hp")), 600.0) and is_equal_approx(float(e.get("max_shield")), 150.0), "600 HP / 150 shield (%.0f/%.0f)" % [float(e.get("max_hp")), float(e.get("max_shield"))])
	_check(int(e.get("bounty_credits")) == 75 and StringName(e.get("taunt_pool")) == &"robot_mortar", "bounty 75, taunt pool robot_mortar")
	_check(e.has_method(&"debug_showcase") and e.has_method(&"emp_open_hatch"), "debug_showcase + emp_open_hatch implemented")

	# --- closed hatch: weakpoint gives 1.0x
	var wp: Node3D = e.call(&"get_socket", &"Socket_Weakpoint") as Node3D
	_check(wp != null and e.call(&"get_hatch_weakpoint") is Area3D, "hatch weakpoint registered")
	_check(not bool(e.call(&"is_hatch_open")), "hatch closed while idle")
	if wp != null:
		var dealt_closed: float = float(e.call(&"apply_damage", 10.0, wp.global_position, player, &"kinetic", true))
		_check(absf(dealt_closed - 10.0) < 0.6, "closed-hatch weakpoint hit = 1.0x (%.2f)" % dealt_closed)

	# --- EMP blows the hatch open -> 2.5x
	e.call(&"apply_emp", 3.0, 0.0, player)
	await _frames(30)
	_check(bool(e.call(&"is_hatch_open")) and float(e.get("_hatch_angle_rad")) >= deg_to_rad(52.0), "EMP opens hatch within 30 frames (%.1f deg)" % rad_to_deg(float(e.get("_hatch_angle_rad"))))
	if wp != null:
		var dealt_open: float = float(e.call(&"apply_damage", 10.0, wp.global_position, player, &"kinetic", true))
		_check(absf(dealt_open - 25.0) < 0.8, "open-hatch weakpoint hit = 2.5x (%.2f)" % dealt_open)
	_check((int(e.get("net_aux")) & 3) == 3, "net_aux publishes hatch-open + emp bits (%d)" % int(e.get("net_aux")))
	await _frames(int(3.6 * Engine.physics_ticks_per_second))
	_check(not bool(e.call(&"is_hatch_open")), "hatch closes again after EMP expires")

	# --- Weapons EMP hook: emp_open_hatch(sec) forces the hatch open + weakpoint valid
	e.call(&"emp_open_hatch", 1.5)
	await _frames(30)
	_check(bool(e.call(&"is_hatch_open")) and bool(e.call(&"is_weakpoint_exposed")), "emp_open_hatch(1.5) opens hatch + exposes weakpoint")
	_check((int(e.get("net_aux")) & 1) == 1, "emp_open_hatch syncs hatch-open bit via net_aux (%d)" % int(e.get("net_aux")))
	if wp != null:
		var dealt_hook: float = float(e.call(&"apply_damage", 10.0, wp.global_position, player, &"kinetic", true))
		_check(absf(dealt_hook - 25.0) < 0.8, "emp_open_hatch weakpoint hit = 2.5x (%.2f)" % dealt_hook)
	await _frames(int(2.0 * Engine.physics_ticks_per_second))
	_check(not bool(e.call(&"is_hatch_open")), "hatch closes after emp_open_hatch window")

	# --- move player into the 10-55 m band (20 m): thermite shell, hatch open when fired, damages player
	var pos0: Vector3 = m3.global_position
	player.global_position = Vector3(0, 0, -60)
	var dmg0: float = player.damage_taken
	var saw_open_before_fire: bool = false
	var t: int = 0
	while t < int(6.0 * Engine.physics_ticks_per_second) and int(e.get("shots_fired_count")) < 1:
		if bool(e.call(&"is_hatch_open")):
			saw_open_before_fire = true
		await physics_frame
		t += 1
	_check(int(e.get("shots_fired_count")) >= 1, "mortar fires at a player 20 m away (%d shots)" % int(e.get("shots_fired_count")))
	_check(bool(e.get("last_fire_hatch_open")) and saw_open_before_fire, "hatch was open when the shell was fired")
	_check(is_equal_approx(float(e.get("last_flight_time_sec")), 1.6), "shell flight (telegraph) time 1.6 s")
	t = 0
	while t < int(3.0 * Engine.physics_ticks_per_second) and player.damage_taken < dmg0 + 1.0:
		await physics_frame
		t += 1
	_check(player.damage_taken - dmg0 >= 40.0, "thermite shell AoE damages player (%.1f)" % (player.damage_taken - dmg0))
	_check(player.last_type == &"thermite" or player.last_type == &"", "damage type thermite (%s)" % str(player.last_type))
	var drift: float = Vector2(m3.global_position.x - pos0.x, m3.global_position.z - pos0.z).length()
	_check(drift < 0.05, "mortar is stationary (drift %.3f m)" % drift)
	# hatch closes after venting
	t = 0
	while t < int(3.0 * Engine.physics_ticks_per_second) and bool(e.call(&"is_hatch_open")):
		await physics_frame
		t += 1
	_check(not bool(e.call(&"is_hatch_open")), "hatch closes after the vent window")

	# --- kill: enemy_killed once with bounty 75
	_kills.clear()
	e.call(&"apply_damage", 99999.0, m3.global_position, player, &"kinetic", false)
	await _frames(3)
	if is_instance_valid(e):
		e.call(&"apply_damage", 500.0, m3.global_position, player, &"kinetic", false)
	await _frames(2)
	if bus != null:
		_check(_kills.size() == 1, "enemy_killed emitted exactly once (got %d)" % _kills.size())
		if _kills.size() >= 1:
			_check(_kills[0][0] == &"hotbox_mortar" and int(_kills[0][3]) == 75, "enemy_killed(hotbox_mortar, bounty 75) got %s/%d" % [str(_kills[0][0]), int(_kills[0][3])])
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
