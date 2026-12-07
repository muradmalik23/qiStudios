extends SceneTree
## Headless test: Detour Dozer (GDD stats, front blade block, charge, barrels, weakpoint, death bounty).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_detour_dozer.gd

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

	var e: Node = svc.call(&"spawn_enemy", &"detour_dozer", Vector3(0, 0.5, -12), {"force": true})
	_check(e != null and is_instance_valid(e), "spawn_enemy(detour_dozer) returns a node")
	if e == null:
		_finish()
		return
	var dz: Node3D = e as Node3D
	dz.rotation.y = PI  # face +Z, toward the player at the origin
	await _frames(3)

	# --- GDD stats
	_check(is_equal_approx(float(e.get("max_hp")), 900.0), "max_hp = 900 (%.0f)" % float(e.get("max_hp")))
	_check(is_equal_approx(float(e.get("move_speed")), 4.0), "move_speed = 4")
	_check(int(e.get("bounty_credits")) == 90, "bounty_credits = 90")
	_check(StringName(e.get("enemy_type")) == &"detour_dozer", "enemy_type = detour_dozer")
	_check(StringName(e.call(&"get_registry_id")) == &"detour_dozer", "registry id = detour_dozer")
	_check(StringName(e.get("taunt_pool")) == &"robot_dozer", "taunt_pool = robot_dozer")
	_check(e.get_node_or_null("BodyCollisionShape") is CollisionShape3D, "procedural body collision present")

	# --- Front blade blocks 90%
	var fwd: Vector3 = -dz.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_check(fwd.dot(Vector3(0, 0, 1)) > 0.95, "dozer faces the player (+Z)")
	var h0: float = _pool(e)
	e.call(&"apply_damage", 100.0, dz.global_position + fwd * 2.4 + Vector3.UP, player, &"kinetic", false)
	var front_lost: float = h0 - _pool(e)
	_check(absf(front_lost - 10.0) < 0.5, "front hit: 100 dmg -> %.1f lost (blade blocks 90%%)" % front_lost)
	var h1: float = _pool(e)
	e.call(&"apply_damage", 100.0, dz.global_position - fwd * 2.6 + Vector3.UP, null, &"kinetic", false)
	var rear_lost: float = h1 - _pool(e)
	_check(absf(rear_lost - 100.0) < 0.5, "rear hit: 100 dmg -> %.1f lost (unblocked)" % rear_lost)

	# --- Weakpoint: rear engine 3x
	var areas: Array = e.call(&"get_weakpoint_areas")
	_check(areas.size() >= 1, "weakpoint area registered (%d)" % areas.size())
	if areas.size() >= 1:
		var wp: Area3D = areas[0]
		var wp_local: Vector3 = dz.to_local(wp.global_position)
		_check(wp_local.z > 1.0, "weakpoint is at the rear (local z %.2f)" % wp_local.z)
		var h2: float = _pool(e)
		e.call(&"apply_damage", 10.0, wp.global_position, null, &"kinetic", true)
		var wp_lost: float = h2 - _pool(e)
		_check(absf(wp_lost - 30.0) < 0.5, "weakpoint hit: 10 dmg -> %.1f lost (3x)" % wp_lost)

	# --- Charge: telegraph -> 20 m ram, 90 dmg + knockback
	var dmg0: float = player.damage_taken
	e.call(&"start_charge_telegraph", Vector3(0, 0, 1))
	await _frames(5)
	_check((int(e.get("net_aux")) & 1) != 0, "net_aux REVVING bit set during telegraph")
	var charging_seen: bool = false
	for i in 300:
		await physics_frame
		if (int(e.get("net_aux")) & 2) != 0:
			charging_seen = true
		if player.damage_taken - dmg0 >= 89.0 and charging_seen:
			break
	_check(charging_seen, "net_aux CHARGING bit seen")
	var charge_dmg: float = player.damage_taken - dmg0
	_check(charge_dmg >= 89.0 and charge_dmg < 200.0, "charge hits player for 90 (%.1f)" % charge_dmg)
	_check(player.knock.length() > 5.0, "charge knockback applied (%.1f)" % player.knock.length())
	_check(player.knock.z > 0.0, "knockback pushes along the charge direction")

	# --- Barrels (local obstacles with colliders, capped)
	await _frames(150)
	var barrels: Array = e.call(&"get_local_barrels")
	_check(barrels.size() >= 1, "barrels dropped after charge (%d)" % barrels.size())
	var has_col: bool = false
	if barrels.size() >= 1:
		var b0: Node = barrels[0]
		has_col = b0.find_children("*", "CollisionShape3D", true, false).size() > 0 or b0 is CollisionShape3D
		_check(b0.is_in_group(&"detour_barrel"), "barrel in group detour_barrel")
	_check(has_col, "barrel has a CollisionShape3D")
	e.call(&"drop_barrel", 10)
	await _frames(2)
	var nb: int = (e.call(&"get_local_barrels") as Array).size()
	_check(nb <= 6, "barrel count capped at 6 (%d)" % nb)

	# --- Death: enemy_killed once with bounty 90
	_kills.clear()
	e.call(&"apply_damage", 99999.0, dz.global_position - fwd * 2.6 + Vector3.UP, null, &"kinetic", false)
	await _frames(3)
	e.call(&"apply_damage", 500.0, dz.global_position - fwd * 2.6 + Vector3.UP, null, &"kinetic", false)
	await _frames(3)
	_check(bool(e.get("is_dead")), "dozer is dead")
	_check(_kills.size() == 1, "enemy_killed emitted once (%d)" % _kills.size())
	if _kills.size() >= 1:
		_check(StringName(_kills[0][0]) == &"detour_dozer" and int(_kills[0][3]) == 90, "enemy_killed carries type + bounty 90 (%s)" % str(_kills[0]))
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
