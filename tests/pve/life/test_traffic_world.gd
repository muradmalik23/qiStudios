extends SceneTree
## Ambient traffic inside the real world scene (PurdueOneToOneWorld.tscn, mounted by life_mount).
## godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_traffic_world.gd
## Prints PASS:/FAIL: lines and RESULT; exit 0 = all passed. Error lines in the engine log that mention
## TrafficManager / LaneGraph / TrafficMeshKit / CityBus are checked by the runner script (stderr is not visible here).

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const SIM_SECONDS := 10.0

var _fails: int = 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	var ps: PackedScene = load(WORLD_SCENE) as PackedScene
	_check(ps != null, "world scene loads")
	if ps == null:
		_finish(t0)
		return
	var world: Node3D = ps.instantiate() as Node3D
	root.add_child(world)
	# Wait for mounts (life_mount prints LIFE_MOUNTED at the end of its mount).
	var tm: Node = null
	for _i: int in range(900):
		await process_frame
		tm = world.get_node_or_null("NPCs/TrafficManager")
		if bool(world.get("mounts_complete")) and tm != null:
			break
	_check(bool(world.get("mounts_complete")), "world mounts_complete")
	_check(tm != null, "World/NPCs/TrafficManager exists")
	if tm == null:
		_finish(t0)
		return
	_check(tm.get_script() != null and str(tm.get_script().resource_path) == "res://world/TrafficManager.gd",
		"TrafficManager runs world/TrafficManager.gd")
	print("INFO: max_vehicles=%d  mounted after %d ms" % [int(tm.call("get_max_vehicles")), Time.get_ticks_msec() - t0])

	# >= 10 s of real frames (the manager's own _process); keep going up to 20 s until road vehicles exist.
	var frames: int = 0
	var t_start: int = Time.get_ticks_msec()
	var sim_from_frames: float = 0.0
	while frames < 6000:
		await process_frame
		frames += 1
		var el: int = Time.get_ticks_msec() - t_start
		if el >= int(SIM_SECONDS * 1000.0) and (int(tm.call("get_road_vehicle_count")) > 0 or el >= 20000):
			break
	sim_from_frames = float(Time.get_ticks_msec() - t_start) / 1000.0
	print("INFO: %d frames over %.1f s wall" % [frames, sim_from_frames])
	if frames < 300:
		tm.call("step_simulation", SIM_SECONDS)
		print("INFO: frames were slow; stepped an extra %.0f s of simulation" % SIM_SECONDS)

	var count: int = int(tm.call("get_active_vehicle_count"))
	print("INFO: diag sim_t=%.1f focus=%s enabled=%s tree_paused=%s can_process=%s process_mode=%d" % [float(tm.get("_t")),
		str(tm.get("_focus")), str(tm.call("is_traffic_enabled")), str(paused), str(tm.can_process()), tm.process_mode])
	var road_count: int = int(tm.call("get_road_vehicle_count"))
	var mt: Node = root.get_node_or_null("Match")
	print("INFO: road vehicles %d after %.1f s; Match loaded=%s sector_states=%s" % [road_count,
		float(Time.get_ticks_msec() - t_start) / 1000.0, mt != null, str(mt.get("sector_states")) if mt != null else "-"])
	_check(road_count > 0, "road vehicles present (%d)" % road_count)
	_check(count > 0, "ambient traffic active (%d vehicles)" % count)
	var loader: Script = load(LOADER_PATH)
	var snap: Array = tm.call("get_traffic_snapshot")
	var kinds := {}
	var off: Array = []
	var road_n: int = 0
	for v: Dictionary in snap:
		var k: String = str(v.kind)
		kinds[k] = int(kinds.get(k, 0)) + 1
		if k == "delivery_bot":
			continue
		road_n += 1
		var p: Vector3 = v.pos
		if loader != null and not bool(loader.call("is_point_on_any_road", Vector2(p.x, p.z), 1.5)):
			off.append("%s@(%.0f,%.0f)" % [k, p.x, p.z])
	print("INFO: kinds ", kinds)
	_check(road_n > 0 and off.is_empty(), "road vehicles on OSM roads (%d/%d off) %s" % [off.size(), road_n, str(off.slice(0, 5))])
	# Ground contact on the DEM.
	var worst_dy: float = 0.0
	if loader != null and loader.has_method("get_ground_height"):
		for v: Dictionary in snap:
			var p: Vector3 = v.pos
			worst_dy = maxf(worst_dy, absf(p.y - float(loader.call("get_ground_height", Vector2(p.x, p.z)))))
		_check(worst_dy < 0.6, "vehicles sit on DEM ground (worst |dy| %.2f m)" % worst_dy)
	print("INFO: stats ", tm.call("get_stats"))
	var buses: int = int(kinds.get("bus", 0))
	print("INFO: buses=%d" % buses)
	_finish(t0)


func _finish(t0: int) -> void:
	print("RESULT: %s (%d failures) in %d ms" % ["PASS" if _fails == 0 else "FAIL", _fails, Time.get_ticks_msec() - t0])
	quit(0 if _fails == 0 else 1)
