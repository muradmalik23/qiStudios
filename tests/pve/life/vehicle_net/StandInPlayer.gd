extends CharacterBody3D
## Minimal stand-in for PlayerController in vehicle tests (no on_vehicle_seat_changed hook,
## so VehicleController exercises its guarded fallback). Node name must be str(peer_id).

var hp: float = 100.0
var damage_taken: float = 0.0
var damage_events: int = 0
var physics_ticks: int = 0


func _physics_process(_delta: float) -> void:
	physics_ticks += 1  # makes is_physics_processing() meaningful for the fallback checks


func _init() -> void:
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)
	add_to_group(&"player")


func apply_damage(amount: float, _arg2: Variant = &"kinetic", _source: Variant = null, _arg4: Variant = Vector3.ZERO, _wp: bool = false) -> float:
	if amount <= 0.0:
		return 0.0
	hp = maxf(0.0, hp - amount)
	damage_taken += amount
	damage_events += 1
	return amount


func is_alive() -> bool:
	return hp > 0.0


func is_local() -> bool:
	return is_inside_tree() and String(name) == str(multiplayer.get_unique_id())
