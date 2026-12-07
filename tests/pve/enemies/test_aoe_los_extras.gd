extends SceneTree
## Headless test: EnemyBase.damage_players_in_radius applies the same line-of-sight rule to AoE extras
## (robot_target vehicles on VEHICLES, player_faction_decoy on PLAYER_BODY, static targets on WORLD_STATIC)
## as to players: a wall between blast and target blocks damage; the target's own body never blocks itself.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_aoe_los_extras.gd

const U = preload("res://tests/pve/enemies/eb_test_util.gd")

var _fails: int = 0


class StubEnemy extends "res://entities/enemies/EnemyBase.gd":
	func _init() -> void:
		enemy_type = &"stub_aoe"
		max_hp = 100.0
		move_speed = 0.0

	func _ai_tick(_delta: float, _target: Node3D) -> void:
		velocity = Vector3.ZERO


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


func _target(world: Node3D, layer: int, group: StringName, pos: Vector3) -> Node:
	var t := U.FakeTarget.new()
	t.setup(layer, group)
	world.add_child(t)
	t.global_position = pos
	return t


func _run() -> void:
	var world: Node3D = U.make_world(root)
	var e := StubEnemy.new()
	world.add_child(e)
	e.global_position = Vector3(0, 0.5, 0)
	var veh_open: Node = _target(world, 4, &"robot_target", Vector3(5, 0, 0))
	var veh_wall: Node = _target(world, 4, &"robot_target", Vector3(-5, 0, 0))
	var dec_open: Node = _target(world, 2, &"player_faction_decoy", Vector3(0, 0, 5))
	var dec_wall: Node = _target(world, 2, &"player_faction_decoy", Vector3(0, 0, -5))
	var static_open: Node = _target(world, 1, &"robot_target", Vector3(4, 0, 4))   # target ON WORLD_STATIC
	var pl_wall := U.FakePlayer.new()
	pl_wall.name = "7"
	world.add_child(pl_wall)
	pl_wall.global_position = Vector3(-4, 0, -4)
	U.add_wall(world, Vector3(-2.5, 2.0, 0.0), Vector3(0.5, 4.0, 3.0))      # between e and veh_wall
	U.add_wall(world, Vector3(0.0, 2.0, -2.5), Vector3(3.0, 4.0, 0.5))      # between e and dec_wall
	U.add_wall(world, Vector3(-2.2, 2.0, -2.2), Vector3(2.0, 4.0, 0.5))     # between e and player
	(world.get_children().back() as Node3D).rotation.y = PI * 0.25
	await _frames(4)

	e.damage_players_in_radius(e.global_position, 9.0, 50.0)
	_check(float(veh_open.get(&"damage_taken")) > 0.0, "open vehicle (VEHICLES layer) takes AoE")
	_check(float(veh_wall.get(&"damage_taken")) == 0.0, "vehicle behind wall takes no AoE (%.1f)" % float(veh_wall.get(&"damage_taken")))
	_check(float(dec_open.get(&"damage_taken")) > 0.0, "open decoy takes AoE")
	_check(float(dec_wall.get(&"damage_taken")) == 0.0, "decoy behind wall takes no AoE (%.1f)" % float(dec_wall.get(&"damage_taken")))
	_check(float(static_open.get(&"damage_taken")) > 0.0, "target on WORLD_STATIC is not blocked by its own body")
	_check(pl_wall.damage_taken == 0.0, "player behind wall takes no AoE (existing rule, %.1f)" % pl_wall.damage_taken)

	# require_los = false still hits everything in range.
	e.damage_players_in_radius(e.global_position, 9.0, 50.0, &"kinetic", 0.35, false)
	_check(float(veh_wall.get(&"damage_taken")) > 0.0 and float(dec_wall.get(&"damage_taken")) > 0.0, "require_los=false ignores walls for extras")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
