extends RefCounted
## Test fixture: registered landmark builder WITH static build() -> extruder must use it.

static func build(bldg: Dictionary) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = "FixtureLandmark"
	n.set_meta("osm_id", str(bldg.get("id", "")))
	n.set_meta("base_y", float(bldg.get("base_y", -999.0)))
	return n
