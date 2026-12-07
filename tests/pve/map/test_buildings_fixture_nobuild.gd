extends RefCounted
## Test fixture: registered landmark builder WITHOUT a static build() -> extruder must fall back.

func build_instance(_bldg: Dictionary) -> Node3D:
	return Node3D.new()
