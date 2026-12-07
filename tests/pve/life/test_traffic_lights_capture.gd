extends SceneTree
## Vulkan capture: traffic lights at a signalized intersection in the REAL world (PurdueOneToOneWorld.tscn).
## godot --audio-driver Dummy --path . -s res://tests/pve/life/test_traffic_lights_capture.gd
## Writes build/captures/life/traffic_lights.png (+ traffic_lights_wide.png). Not a headless test.

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const OUT_DIR := "res://build/captures/life/"
const TARGET := Vector3(314.6, 0.0, 366.6)    # Grant / State / Mitch Daniels

var _loader: Script
var _cam: Camera3D
var _focus := TARGET


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: needs a Vulkan display (not headless)")
		quit(0)
		return
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _gh(x: float, z: float) -> float:
	if _loader != null and _loader.has_method("get_ground_height"):
		return float(_loader.call("get_ground_height", Vector2(x, z)))
	return 0.0


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	root.size = Vector2i(1600, 900)
	_loader = load(LOADER_PATH)
	var world: Node3D = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(world)
	var tm: Node = null
	for _i: int in range(1800):
		await process_frame
		tm = world.get_node_or_null("NPCs/TrafficManager")
		if bool(world.get("mounts_complete")) and tm != null:
			break
	if tm == null:
		print("FAIL: no TrafficManager in world")
		quit(1)
		return
	print("INFO: mounted; signals=%d" % int(tm.call("get_signal_count")))
	var c: int = int(tm.call("get_signal_cluster_near", TARGET, 60.0))
	var center := TARGET
	for s: Dictionary in tm.call("get_signals"):
		if int(s.cluster) == c:
			center = s.pos
			print("INFO: target cluster %d %s names %s" % [c, str(center), str(s.names)])
	_focus = center
	tm.set("_focus_provider", func() -> Vector3: return _focus)
	tm.call("set_max_vehicles", 40)
	# hide HUD canvases so the shot is clean
	for n: Node in world.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.far = 1500.0
	root.add_child(_cam)
	_cam.make_current()
	_cam.global_position = center + Vector3(-30, 25, -30)
	_cam.look_at(center)
	tm.call("step_simulation", 40.0)
	# find a moment with a queue at red
	var best_n: int = 0
	var best_dir := Vector3.ZERO
	var best_pos := Vector3.ZERO
	for k: int in range(240):
		tm.call("step_simulation", 0.5)
		var groups := {}
		for v: Dictionary in tm.call("get_traffic_snapshot"):
			if str(v.kind) == "delivery_bot":
				continue
			var p: Vector3 = v.pos
			var dist: float = Vector2(p.x - center.x, p.z - center.z).length()
			if dist > 55.0 or dist < 8.0 or float(v.speed) > 0.3:
				continue
			var d: Vector3 = v.dir
			var st: StringName = tm.call("get_signal_state", c, Vector2(d.x, d.z))
			if st != &"red":
				continue
			# heading toward the junction
			if d.dot((center - p).normalized()) < 0.5:
				continue
			var key: String = "%d,%d" % [roundi(d.x * 2), roundi(d.z * 2)]
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(v)
		for key: String in groups.keys():
			var arr: Array = groups[key]
			if arr.size() > best_n:
				best_n = arr.size()
				best_dir = arr[0].dir
				var far_v: Dictionary = arr[0]
				for v2: Dictionary in arr:
					if (v2.pos as Vector3).distance_to(center) > (far_v.pos as Vector3).distance_to(center):
						far_v = v2
				best_pos = far_v.pos
		if best_n >= 3:
			break
	print("INFO: queue at red: %d cars dir %s tail %s" % [best_n, str(best_dir), str(best_pos)])
	if best_n == 0:
		best_dir = Vector3(1, 0, 0)
		best_pos = center - best_dir * 25.0
	var side := Vector3(-best_dir.z, 0, best_dir.x)    # right of travel
	var cp: Vector3 = best_pos - best_dir * 9.0 - side * 1.5
	cp.y = _gh(cp.x, cp.z) + 4.2
	_cam.global_position = cp
	var look: Vector3 = center + best_dir * 6.0
	look.y = _gh(look.x, look.z) + 3.0
	_cam.look_at(look)
	await _frames(30)
	print("INFO: phase0 %s phase1 %s" % [str(tm.call("get_signal_phase", c, 0)), str(tm.call("get_signal_phase", c, 1))])
	await _shot("traffic_lights")
	var wp: Vector3 = center - best_dir * 55.0 - side * 3.0
	wp.y = _gh(wp.x, wp.z) + 15.0
	_cam.global_position = wp
	_cam.look_at(Vector3(center.x, _gh(center.x, center.z) + 2.0, center.z))
	await _frames(10)
	await _shot("traffic_lights_wide")
	print("CAPTURE DONE")
	quit(0)


func _frames(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = OUT_DIR + name + ".png"
	img.save_png(path)
	print("SAVED ", ProjectSettings.globalize_path(path))
