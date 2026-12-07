extends SceneTree
## Headless test: BRITTLE shatter cooldown, boss BRITTLE (x1.5, 0.5 speed), Library Mode aggro mult, kill plane.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_brittle_aggro.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0


class FakePlayer extends CharacterBody3D:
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

	func is_dead() -> bool:
		return false

	func apply_damage(amount: float, _a2: Variant = &"kinetic", _a3: Variant = null, _a4: Variant = Vector3.ZERO, _a5: Variant = false) -> float:
		return amount


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _secs(s: float) -> void:
	var n: int = int(ceil(s * float(Engine.physics_ticks_per_second)))
	for i in n:
		await physics_frame


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


func _hit(e: Node, amt: float) -> float:
	var before: float = _pool(e)
	e.call(&"apply_damage", amt, &"kinetic", null, (e as Node3D).global_position + Vector3.UP)
	return before - _pool(e)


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
	await _secs(0.05)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return

	# --- BRITTLE shatter cooldown (regular robot)
	var e: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -10), {"hp_mult": 20.0})
	await _secs(0.1)
	var normal: float = _hit(e, 4.0)
	e.call(&"apply_brittle_frozen", 6.0)
	_check(bool(e.call(&"can_shatter")), "can_shatter() true when BRITTLE and off cooldown")
	var shat: float = _hit(e, 4.0)
	_check(is_equal_approx(shat, normal * 3.0), "first kinetic hit on BRITTLE = x3 (%.2f vs %.2f)" % [shat, normal])
	_check(not bool(e.call(&"is_brittle_frozen")), "shatter consumes BRITTLE")
	e.call(&"apply_brittle_frozen", 6.0)
	_check(bool(e.call(&"is_brittle_frozen")) and not bool(e.call(&"can_shatter")), "refrozen but can_shatter() false during cooldown")
	var cd_hit: float = _hit(e, 4.0)
	_check(is_equal_approx(cd_hit, normal), "kinetic hit during cooldown = x1 (%.2f)" % cd_hit)
	_check(bool(e.call(&"is_brittle_frozen")), "cooldown hit does not consume BRITTLE")
	e.set("_shatter_ready_at_ms", 0)  # simulate 4 s elapsed
	var again: float = _hit(e, 4.0)
	_check(is_equal_approx(again, normal * 3.0), "after cooldown shatter is x3 again (%.2f)" % again)

	# --- boss BRITTLE: x1.5 and 0.5 speed (flag a robot as boss to isolate the base logic)
	var b: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(6, 0.5, -10), {"hp_mult": 20.0})
	await _secs(0.1)
	b.set("is_boss", true)
	var bn: float = _hit(b, 4.0)
	var spd0: float = float(b.call(&"get_effective_move_speed"))
	b.call(&"apply_brittle_frozen", 6.0)
	var spd1: float = float(b.call(&"get_effective_move_speed"))
	_check(spd0 > 0.0 and is_equal_approx(spd1, spd0 * 0.5), "boss BRITTLE speed = 0.5x (%.2f -> %.2f)" % [spd0, spd1])
	var bs: float = _hit(b, 4.0)
	_check(is_equal_approx(bs, bn * 1.5), "boss shatter = x1.5 (%.2f vs %.2f)" % [bs, bn])
	b.queue_free()
	e.queue_free()
	await _secs(0.05)

	# --- Library Mode aggro mult
	var det: float = 48.0
	var a: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -det * 0.75), {})
	await _secs(0.1)
	if a.get("detection_range") != null:
		det = float(a.get("detection_range"))
		(a as Node3D).global_position = Vector3(0, 0.5, -det * 0.75)
	(a as Node3D).look_at(Vector3(0, 0.5, 0), Vector3.UP)
	player.set_meta(&"pve_aggro_radius_mult", 0.5)
	a.set("_current_target", null)
	var t0: Variant = a.call(&"acquire_target")
	_check(t0 == null, "aggro mult 0.5: player at 0.75x range NOT acquired")
	player.remove_meta(&"pve_aggro_radius_mult")
	(a as Node3D).look_at(Vector3(0, 0.5, 0), Vector3.UP)
	var t1: Variant = a.call(&"acquire_target")
	_check(t1 == player, "no meta: player at 0.75x range acquired")
	player.set_meta(&"pve_aggro_radius_mult", 0.5)
	var t2: Variant = a.call(&"acquire_target")
	_check(t2 == player, "already-engaged robot keeps tracking a suppressed player")
	player.remove_meta(&"pve_aggro_radius_mult")

	# --- kill plane
	var f: Node = svc.call(&"spawn_enemy", &"scooter", Vector3(50, 0.5, 50), {})
	await _secs(0.1)
	(f as Node3D).global_position = Vector3(50, -500, 50)
	await _secs(0.1)
	_check(not is_instance_valid(f) or f.is_queued_for_deletion(), "robot below kill plane is despawned")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
