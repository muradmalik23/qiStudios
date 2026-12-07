extends Node3D
## Test-only fake enemy (wave director tests).

var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 0.0
var max_shield: float = 0.0
var is_dead: bool = false
var enemy_type: StringName = &""
var move_target: Variant = null


func set_move_target(p: Vector3) -> void:
	move_target = p


func apply_damage(amount: float, _a: Variant = null, _b: Variant = null, _c: Variant = null) -> float:
	hp -= amount
	if hp <= 0.0 and not is_dead:
		is_dead = true
		queue_free()
	return amount
