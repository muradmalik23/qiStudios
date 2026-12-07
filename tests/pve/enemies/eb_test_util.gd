extends RefCounted
## Shared helpers for the EnemyBase polish tests (separation / stun scheduler / AoE LOS / repath / damage states).
## Not a test itself (no test_ prefix). Usage: const U = preload("res://tests/pve/enemies/eb_test_util.gd")

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var hits: int = 0

	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		collision_mask = 1
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)

	func is_alive() -> bool:
		return true

	func apply_damage(amount: float, _arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		hits += 1
		return amount

	func apply_knockback(_impulse: Vector3) -> void:
		pass

	func apply_status(_id: StringName, _opts: Dictionary = {}) -> void:
		pass


## A damageable non-player target (vehicle-like / decoy-like) for AoE extras tests.
class FakeTarget extends StaticBody3D:
	var damage_taken: float = 0.0

	func setup(layer: int, group: StringName) -> void:
		collision_layer = layer
		add_to_group(group)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.0, 1.4, 3.0)
		cs.shape = bs
		cs.position.y = 0.7
		add_child(cs)

	func apply_damage(amount: float, _a2: Variant = null, _a3: Variant = null, _a4: Variant = null, _a5: Variant = null) -> float:
		damage_taken += amount
		return amount


static func make_world(root: Node, floor_size: float = 400.0) -> Node3D:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(floor_size, 1, floor_size)
	fcs.shape = box
	fcs.position.y = -0.5
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	return world


static func add_wall(world: Node3D, center: Vector3, size: Vector3) -> StaticBody3D:
	var w := StaticBody3D.new()
	w.name = "Wall"
	w.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	w.add_child(cs)
	world.add_child(w)
	w.global_position = center
	return w


static func mount(world: Node3D) -> Node:
	MOUNT.mount(world)
	return world.get_node_or_null("EnemyService")
