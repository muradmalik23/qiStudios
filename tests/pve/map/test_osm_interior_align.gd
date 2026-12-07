extends SceneTree
## MAP team test: InteriorStreamer3D lifts interiors onto their building's terrain base_y.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_osm_interior_align.gd

const Loader := preload("res://world/osm/OsmCampusLoader.gd")
const StreamerScript := preload("res://world/streaming/InteriorStreamer3D.gd")

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_fails += 1


func _init() -> void:
	call_deferred(&"_run")


func _run() -> void:
	var pmu_y: float = Loader.get_building_base_y("PMU")
	var bell_y: float = Loader.get_building_base_y("BELL")
	print("INFO: PMU base_y=%.2f BELL base_y=%.2f" % [pmu_y, bell_y])
	_check(is_finite(pmu_y) and absf(pmu_y) > 0.5, "PMU has a non-zero terrain base_y")

	# open_world: mounted node sits at canonical XZ with Y = base_y
	var s: Node3D = StreamerScript.new()
	s.auto_stream_follow_target = false
	s.streaming_mode = &"open_world"
	root.add_child(s)
	var n: Node3D = s.set_building_tier(&"pmu", 0)
	_check(n != null, "open_world: pmu tier 0 mounted")
	if n != null:
		var cw: Vector3 = n.get_meta(&"canonical_world_pos", Vector3.ZERO)
		print("INFO: pmu node global=%s canonical=%s" % [n.global_position, cw])
		_check(absf(n.global_position.y - (cw.y + pmu_y)) < 0.01, "open_world: interior Y = canonical + base_y")
		_check(Vector2(n.global_position.x, n.global_position.z).distance_to(Vector2(cw.x, cw.z)) < 0.01, "open_world: XZ unchanged")
		var d_ground: float = s.compute_building_distance(&"pmu", n.global_position + Vector3(0, 1.7, 0))
		_check(is_finite(d_ground) and d_ground < 80.0, "open_world: distance from building origin finite (%.1f m)" % d_ground)
	s.unload_all()
	root.remove_child(s)
	s.free()

	# standalone + host-aligned: containment follows the mounted node's real transform
	var s2: Node3D = StreamerScript.new()
	s2.auto_stream_follow_target = false
	s2.streaming_mode = &"standalone"
	root.add_child(s2)
	var n2: Node3D = s2.set_building_tier(&"pmu", 2)
	_check(n2 != null, "standalone: pmu tier 2 mounted")
	if n2 != null:
		var t_al := Transform3D(Basis.from_euler(Vector3(0, deg_to_rad(30.0), 0)), Vector3(250.0, pmu_y, 260.0))
		n2.global_transform = t_al
		var meta_bounds: Variant = n2.get_meta(&"interior_bounds_local", null)
		if meta_bounds is AABB:
			var b: AABB = (meta_bounds as AABB).abs()
			var local_c: Vector3 = b.position + b.size * 0.5
			local_c.y = b.position.y + minf(1.5, b.size.y * 0.5)
			var world_c: Vector3 = t_al * local_c
			var d_in: float = s2.compute_building_distance(&"pmu", world_c)
			_check(d_in == 0.0, "standalone aligned: point inside interior bounds -> distance 0 (got %.2f)" % d_in)
			var d_far: float = s2.compute_building_distance(&"pmu", local_c)
			_check(d_far > 1.0, "standalone aligned: un-aligned local point is NOT inside (%.1f)" % d_far)
	s2.unload_all()
	root.remove_child(s2)
	s2.free()

	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
