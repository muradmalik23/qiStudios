extends SceneTree
## Headless test: Leaf-Blower Groundskeeper (GDD stats, gust push + drift, wind FX, weakpoint, death bounty).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_groundskeeper.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""
	var knock: Vector3 = Vector3.ZERO
	var statuses: Array = []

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

	func apply_status(id: StringName, opts: Dictionary = {}) -> void:
		statuses.append([id, opts])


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

	var e: Node = svc.call(&"spawn_enemy", &"groundskeeper", Vector3(0, 0.5, -6), {"force": true})
	_check(e != null and is_instance_valid(e), "spawn_enemy(groundskeeper) returns a node")
	if e == null:
		_finish()
		return
	var gk: Node3D = e as Node3D
	gk.rotation.y = PI  # face +Z, toward the player
	await _frames(3)

	# --- GDD stats
	_check(is_equal_approx(float(e.get("max_hp")), 180.0), "max_hp = 180 (%.0f)" % float(e.get("max_hp")))
	_check(is_equal_approx(float(e.get("max_shield")), 60.0), "max_shield = 60 (%.0f)" % float(e.get("max_shield")))
	_check(is_equal_approx(float(e.get("move_speed")), 6.0), "move_speed = 6")
	_check(int(e.get("bounty_credits")) == 30, "bounty_credits = 30")
	_check(StringName(e.get("enemy_type")) == &"groundskeeper", "enemy_type = groundskeeper")
	_check(StringName(e.call(&"get_registry_id")) == &"groundskeeper", "registry id = groundskeeper")
	_check(StringName(e.get("taunt_pool")) == &"robot_groundskeeper", "taunt_pool = robot_groundskeeper")

	# --- Gust cone geometry
	var gp: Vector3 = gk.global_position
	_check(bool(e.call(&"is_in_gust_cone", gp + Vector3(0, 0, 10))), "point 10 m ahead is inside the 12 m cone")
	_check(not bool(e.call(&"is_in_gust_cone", gp + Vector3(0, 0, 13))), "point 13 m ahead is outside the cone")
	_check(not bool(e.call(&"is_in_gust_cone", gp + Vector3(0, 0, -5))), "point behind is outside the cone")

	# --- Gust: spin-up telegraph -> push + drift
	e.call(&"start_gust_telegraph")
	await _frames(3)
	_check((int(e.get("net_aux")) & 1) != 0, "net_aux SPINUP bit set during telegraph")
	var gust_seen: bool = false
	var streaks_on: bool = false
	for i in 120:
		await physics_frame
		if (int(e.get("net_aux")) & 2) != 0:
			gust_seen = true
			var st: Variant = e.get("_streaks")
			if is_instance_valid(st) and st is CPUParticles3D and (st as CPUParticles3D).emitting:
				streaks_on = true
		if gust_seen and player.knock.length() > 0.0 and streaks_on:
			break
	_check(gust_seen, "net_aux GUST bit seen")
	_check(streaks_on, "wind streak particles emitting during gust")
	var hk := Vector2(player.knock.x, player.knock.z)
	_check(hk.length() > 10.0, "gust pushes player hard (horizontal impulse %.1f)" % hk.length())
	_check(player.knock.z > 0.0, "gust pushes away from the blower")
	var drift_ok: bool = false
	for s: Array in player.statuses:
		if StringName(s[0]) == &"drift" and is_equal_approx(float((s[1] as Dictionary).get("sec", 0.0)), 3.0):
			drift_ok = true
	_check(drift_ok, "apply_status(&drift, {sec=3}) applied (%s)" % str(player.statuses))
	var k_after: float = player.knock.length()
	await _frames(40)
	_check(is_equal_approx(player.knock.length(), k_after), "one push per victim per gust")

	# --- Spin-up aim is frozen (telegraph == real cone) and walls block the gust
	await _frames(20)
	gk.rotation.y = PI
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(8, 4, 0.5)
	wcs.shape = wbox
	wall.add_child(wcs)
	world.add_child(wall)
	wall.global_position = Vector3(0, 2, -3)
	player.global_position = Vector3(0, 0, 0)
	await _frames(3)
	var knock0: Vector3 = player.knock
	var stat0: int = player.statuses.size()
	e.call(&"start_gust_telegraph")
	var dir0: Vector3 = e.get("_gust_dir")
	player.global_position = Vector3(4, 0, -2)  # sidestep during spin-up
	await _frames(20)
	var dir1: Vector3 = e.get("_gust_dir")
	_check(dir0.dot(dir1) > 0.999, "gust aim frozen during spin-up (dot %.3f)" % dir0.dot(dir1))
	player.global_position = Vector3(0, 0, 0)
	for i2 in 90:
		await physics_frame
	_check(player.knock.is_equal_approx(knock0) and player.statuses.size() == stat0, "wall blocks the gust (no push / drift through walls)")
	wall.queue_free()
	await _frames(2)

	# --- Weakpoint: fuel tank 2x
	var areas: Array = e.call(&"get_weakpoint_areas")
	_check(areas.size() >= 1, "weakpoint area registered (%d)" % areas.size())
	if areas.size() >= 1:
		var wp: Area3D = areas[0]
		var h2: float = _pool(e)
		e.call(&"apply_damage", 10.0, wp.global_position, null, &"kinetic", true)
		var wp_lost: float = h2 - _pool(e)
		_check(absf(wp_lost - 20.0) < 0.5, "weakpoint hit: 10 dmg -> %.1f lost (2x)" % wp_lost)

	# --- Death
	_kills.clear()
	e.call(&"apply_damage", 99999.0, gk.global_position + Vector3.UP, null, &"kinetic", false)
	await _frames(3)
	e.call(&"apply_damage", 100.0, gk.global_position + Vector3.UP, null, &"kinetic", false)
	await _frames(3)
	_check(bool(e.get("is_dead")), "groundskeeper is dead")
	_check(_kills.size() == 1, "enemy_killed emitted once (%d)" % _kills.size())
	if _kills.size() >= 1:
		_check(StringName(_kills[0][0]) == &"groundskeeper" and int(_kills[0][3]) == 30, "enemy_killed carries type + bounty 30 (%s)" % str(_kills[0]))
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
