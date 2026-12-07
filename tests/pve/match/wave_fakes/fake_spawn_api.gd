extends Node
## Test-only fake Enemies-team spawn API (group "enemy_spawn_api").

const FakeEnemy := preload("res://tests/pve/match/wave_fakes/fake_enemy.gd")

var parent: Node = null
var spawn_log: Array = []   # [{type, pos, opts}]


func _ready() -> void:
	add_to_group(&"enemy_spawn_api")


func spawn_enemy(type: StringName, pos: Vector3, opts: Dictionary) -> Node:
	var n: Node3D = FakeEnemy.new()
	n.name = "%s_%d" % [String(type), spawn_log.size()]
	n.set("enemy_type", type)
	n.add_to_group(&"enemies")
	parent.add_child(n)
	n.global_position = pos
	spawn_log.append({type = type, pos = pos, opts = opts})
	return n


## Mirrors EnemyService.ground_at: when it cannot resolve a height it returns `pos` unchanged
## (so WaveDirector must not trust it as proof of ground). Counts calls for the tests.
var ground_at_calls: int = 0

func ground_at(pos: Vector3) -> Vector3:
	ground_at_calls += 1
	return pos
