extends Node
## Test-only fake RestStopSystem (World/Systems/RestStops): safe zones + the signals RaidResponder listens to.

signal stop_state_changed(stop_id: StringName, state: StringName)
signal raid_started(stop_id: StringName, pos: Vector3, budget: int)
signal raid_ended(stop_id: StringName, defended: bool)
signal capture_wave_requested(stop_id: StringName, pos: Vector3, duration: float, budget: int)

var zones: Array = []   # [{center:Vector3, radius:float}]


func is_point_safe(pos: Vector3) -> bool:
	for z: Dictionary in zones:
		if Vector2(pos.x - z.center.x, pos.z - z.center.z).length() <= float(z.radius):
			return true
	return false
