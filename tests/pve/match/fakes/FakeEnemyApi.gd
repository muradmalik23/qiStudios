extends Node
## Test-only enemy spawn path (group "enemy_spawn_api"). Records spawns; returns simple enemy nodes.

var spawned: Array = []   # [{type, pos, opts, node}]
var parent_node: Node = null


func _init() -> void:
	name = "FakeEnemyApi"
	add_to_group(&"enemy_spawn_api")


func spawn_enemy(type: StringName, pos: Vector3, opts: Dictionary = {}) -> Node:
	var e := FakeEnemy.new()
	e.enemy_type = type
	e.name = "%s_%d" % [type, spawned.size()]
	e.add_to_group(&"enemy")
	if bool(opts.get("boss", false)):
		e.max_hp = 10000.0
		e.hp = 10000.0
	var host: Node = parent_node if parent_node != null else self
	host.add_child(e)
	e.global_position = pos
	spawned.append({"type": type, "pos": pos, "opts": opts, "node": e})
	return e


func count_type(type: StringName) -> int:
	var c: int = 0
	for s: Dictionary in spawned:
		if s["type"] == type:
			c += 1
	return c


class FakeEnemy extends Node3D:
	var enemy_type: StringName = &""
	var hp: float = 100.0
	var max_hp: float = 100.0
	var heals: Array = []

	func take_damage(amount: float) -> void:
		hp = maxf(0.0, hp - amount)

	func heal(amount: float) -> void:
		heals.append(amount)
		hp = minf(max_hp, hp + amount)
