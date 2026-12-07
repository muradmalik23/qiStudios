extends Node
## Test-only RestStopSystem (World/Systems/RestStops).

signal stop_state_changed(stop_id: StringName, state: StringName)
signal raid_ended(stop_id: StringName, defended: bool)

var stops: Array = []              # [FakeStop]
var respawn_point: Vector3 = Vector3(100.0, 0.0, 100.0)
var respawn_queries: Array = []    # [Vector3 hint]


func _init() -> void:
	name = "RestStops"


func add_stop(id: StringName, sector: StringName, pos: Vector3, st: StringName = &"occupied") -> Node:
	var s := FakeStop.new()
	s.name = String(id)
	s.stop_id = id
	s.state = st
	s.data = {"sector": String(sector), "pos": pos}
	add_child(s)
	stops.append(s)
	return s


func set_stop_state(id: StringName, st: StringName) -> void:
	for s: Node in stops:
		if s.get(&"stop_id") == id:
			s.set(&"state", st)
	stop_state_changed.emit(id, st)


func end_raid(id: StringName, defended: bool) -> void:
	set_stop_state(id, &"open")
	raid_ended.emit(id, defended)


func get_stops() -> Array:
	return stops


func get_respawn_transform(pos_hint: Vector3) -> Transform3D:
	respawn_queries.append(pos_hint)
	return Transform3D(Basis(), respawn_point)


class FakeStop extends Node3D:
	var stop_id: StringName = &""
	var state: StringName = &"occupied"
	var data: Dictionary = {}
