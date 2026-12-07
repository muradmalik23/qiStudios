extends Node3D
## Test-only world: Players/Enemies/Systems containers + a flat ground plane on layer 1.

func _init() -> void:
	name = "World"
	for n: String in ["Players", "Enemies", "Systems"]:
		var c := Node3D.new()
		c.name = n
		add_child(c)
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	cs.shape = box
	cs.position = Vector3(0.0, -1.0, 0.0)
	body.add_child(cs)
	add_child(body)


func get_terrain_height(_xz: Vector2) -> float:
	return 0.0


func add_player(peer: int) -> Node3D:
	var p: Node3D = load("res://tests/pve/match/fakes/FakePlayer.gd").new(peer)
	get_node("Players").add_child(p)
	p.global_position = Vector3(float(peer) * 2.0, 0.0, 10.0)
	return p
