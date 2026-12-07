extends SceneTree
## MAP: composer smoke test. Builds the campus ground and checks the contract nodes exist.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_ground_composer.gd

const Composer = preload("res://procgen/OsmGroundAndRoadsBuilder.gd")


func _initialize() -> void:
	var failures: int = 0
	var t0: int = Time.get_ticks_msec()
	var root: Node3D = Composer.build_campus_ground_and_roads()
	var ms: int = Time.get_ticks_msec() - t0
	if root == null:
		print("FAIL: composer returned null")
		quit(1)
		return
	get_root().add_child(root)
	var report: Dictionary = Composer.get_last_build_report()
	print("INFO: build %d ms, report=%s" % [ms, JSON.stringify(report)])
	var apron: Node = root.get_node_or_null("CampusApronStaticBody")
	if apron is StaticBody3D:
		print("PASS: CampusApronStaticBody present")
	else:
		print("FAIL: CampusApronStaticBody missing")
		failures += 1
	if String(report.get("mode", "")) == "terrain":
		for part_name: String in ["Terrain", "RoadNetwork", "PedestrianSurfaces", "Greenspace", "FarLod"]:
			var st: String = String((report.get("parts", {}) as Dictionary).get(part_name, "?"))
			print("INFO: part %s -> %s" % [part_name, st])
		if root.get_node_or_null("Terrain") == null:
			print("FAIL: Terrain node missing in terrain mode")
			failures += 1
		else:
			print("PASS: Terrain node present")
	else:
		print("INFO: legacy mode (terrain part not delivered yet)")
	var splines: Array = Composer.get_drivable_road_splines(35.0)
	if splines.size() > 0:
		print("PASS: drivable splines %d" % splines.size())
	else:
		print("FAIL: no drivable splines")
		failures += 1
	var h: float = Composer.ground_height(Vector2(0.0, 42.0))
	print("INFO: ground_height(0,42) = %.3f" % h)
	if absf(h) > 1.0:
		print("FAIL: spawn ground height out of range")
		failures += 1
	# Landmark prewarm runs on WorkerThreadPool; let it finish before quitting (quitting mid-task crashes).
	var reg: Script = load("res://procgen/CampusLandmarkRegistry.gd")
	var tw: int = Time.get_ticks_msec()
	while reg != null and not bool(reg.call(&"is_prewarm_done")) and Time.get_ticks_msec() - tw < 30000:
		await process_frame
	print("INFO: landmark prewarm settled after %d ms (done=%s)" % [Time.get_ticks_msec() - tw, str(reg != null and bool(reg.call(&"is_prewarm_done")))])
	root.queue_free()
	await process_frame
	quit(1 if failures > 0 else 0)
