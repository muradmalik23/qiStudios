extends SceneTree
## Vulkan capture of the whole life team in the real match world (NOT a headless test).
##   Godot --audio-driver Dummy --path . --resolution 1600x900 -s res://tests/pve/life/test_npc_life_world_capture.gd
## Loads res://world/PurdueOneToOneWorld.tscn, which runs life_mount normally (World/NPCs/PedestrianCrowdManager,
## World/NPCs/TrafficManager, World/Systems/VehicleSpawnDirector). Nothing is instanced by this script except a
## camera. Writes build/captures/life/life_world_{road,drivable,liberated}.png. Run under .tools\capture.lock.

const WORLD_PATH := "res://world/PurdueOneToOneWorld.tscn"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const OUT_DIR := "res://build/captures/life/"
const KIND_SEDAN := 0
const KIND_BUS := 4

var _loader: Script
var _world: Node3D
var _cam: Camera3D
var _crowd: Node
var _traffic: Node
var _director: Node
var _player_pos := Vector3(0, 0, 42)
var _only: String = ""
var _lib_spot := Vector3(0, 0, 42)


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: life world capture needs a Vulkan display")
		quit(0)
		return
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.substr(7)
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _gh(x: float, z: float) -> float:
	if _loader == null or not _has_static(_loader, "get_ground_height"):
		return 0.0
	return float(_loader.call(&"get_ground_height", Vector2(x, z)))


static func _has_static(scr: Script, fn: String) -> bool:
	for m: Dictionary in scr.get_script_method_list():
		if String(m.get("name", "")) == fn:
			return true
	return false


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	root.size = Vector2i(1600, 900)
	_loader = load(LOADER_PATH)
	if _loader != null and _has_static(_loader, "ensure_loaded"):
		_loader.call(&"ensure_loaded")
	var t0: int = Time.get_ticks_msec()
	var ps: Variant = load(WORLD_PATH)
	if ps is PackedScene:
		_world = (ps as PackedScene).instantiate() as Node3D
	if _world == null:
		print("ERROR: world failed to load")
		quit(1)
		return
	root.add_child(_world)
	print("INFO: world ready in %d ms" % [Time.get_ticks_msec() - t0])
	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.far = 3000.0
	_world.add_child(_cam)
	_cam.make_current()
	for i: int in range(240):
		if bool(_world.get(&"mounts_complete")):
			break
		await _frames(1)
	_crowd = _world.get_node_or_null(^"NPCs/PedestrianCrowdManager")
	_traffic = _world.get_node_or_null(^"NPCs/TrafficManager")
	_director = _world.get_node_or_null(^"Systems/VehicleSpawnDirector")
	print("INFO: mounts_complete=%s crowd=%s traffic=%s director=%s" % [_world.get(&"mounts_complete"), _crowd != null, _traffic != null, _director != null])
	var npcs: Node = _world.get_node_or_null(^"NPCs")
	if npcs != null:
		print("INFO: NPCs children: ", npcs.get_children().map(func(n: Node) -> String: return n.name))
	for p: Node in get_nodes_in_group(&"player"):
		if p is Node3D:
			_player_pos = (p as Node3D).global_position
			break
	print("INFO: player at ", _player_pos)
	# Let the director pass its START_DELAY and spawn drivables (host = offline peer).
	for i: int in range(400):
		if _director != null and _director.has_method(&"count_alive") and int(_director.call(&"count_alive")) > 0:
			break
		await _frames(1)
	if _director != null:
		print("INFO: drivables alive=%d" % int(_director.call(&"count_alive")))
	if _only == "" or _only == "drivable":
		await _shot_drivable()
	# The road shot runs after liberation: locked sectors are thinner (density 0.4, safe zones excepted).
	if _only == "" or _only == "liberated" or _only == "road":
		await _shot_liberated()
	if _only == "" or _only == "road":
		await _shot_road()
	print("CAPTURE DONE")
	quit(0)


# ---------------------------------------------------------------------------------------------- (a) road
func _shot_road() -> void:
	if _crowd == null or _traffic == null:
		print("WARN: road shot skipped (crowd/traffic missing)")
		return
	# Find a road lane with the most students on the adjacent sidewalks.
	var snap: Array = _crowd.call(&"get_agent_snapshot")
	var best_lane: Dictionary = {}
	var best_n: int = -1
	var best_agent := Vector3.ZERO
	var tried: int = 0
	for e: Dictionary in snap:
		if tried >= 80:
			break
		var p: Vector3 = e["pos"]
		if p.distance_to(_lib_spot) > 90.0:
			continue
		tried += 1
		var lanes: Array = _traffic.call(&"get_lane_points_near", p, 16.0)
		if lanes.is_empty():
			continue
		var lp: Vector3 = (lanes[0] as Dictionary)["pos"]
		if float((lanes[0] as Dictionary)["dist"]) < 5.0:
			continue   # agent standing on the carriageway / crossing; prefer sidewalk walkers
		var n: int = 0
		for f: Dictionary in snap:
			if lp.distance_to(f["pos"]) < 28.0:
				n += 1
		if n > best_n:
			best_n = n
			best_lane = lanes[0]
			best_agent = p
	if best_lane.is_empty():
		print("WARN: no lane near any student; using the Oval Dr drivable spot")
		var l2: Array = _traffic.call(&"get_lane_points_near", Vector3(-54.93, 0, 158.34), 40.0)
		if l2.is_empty():
			return
		best_lane = l2[0]
		best_agent = Vector3(-54.93, 0, 158.34)
	var lp: Vector3 = best_lane["pos"]
	var yaw: float = float(best_lane["yaw"])
	var d := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var nrm := Vector3(d.z, 0.0, -d.x)
	if nrm.dot(best_agent - lp) < 0.0:
		nrm = -nrm
	print("INFO: road spot %s road='%s' students within 28 m=%d" % [lp, best_lane.get("road", ""), best_n])
	_crowd.call(&"set_focus_positions", PackedVector3Array([lp, _player_pos]))
	var bus_id: int = int(_traffic.call(&"debug_spawn_near", KIND_BUS, lp, 0.0))
	if bus_id < 0:
		bus_id = int(_traffic.call(&"debug_spawn_near", 2, lp, 0.0))   # SUV on minor/service roads
	var car_id: int = int(_traffic.call(&"debug_spawn_near", KIND_SEDAN, lp + d * 18.0, 1.0))
	var car2_id: int = int(_traffic.call(&"debug_spawn_near", KIND_SEDAN, lp - d * 22.0, 1.0))
	print("INFO: debug spawns bus=%d car=%d car2=%d" % [bus_id, car_id, car2_id])
	_road_cam(lp, d, nrm)
	await _frames(4)
	# Freeze traffic so the frame is stable at low capture fps (rigs stay as last updated).
	_traffic.set_process(false)
	_traffic.set_physics_process(false)
	var bus_pos: Vector3 = lp
	for t: Dictionary in _traffic.call(&"get_traffic_snapshot"):
		if int(t["id"]) == bus_id:
			bus_pos = t["pos"]
	for t: Dictionary in _traffic.call(&"get_traffic_snapshot"):
		if (t["pos"] as Vector3).distance_to(bus_pos) < 40.0:
			print("INFO:   vehicle %s pos=%s ground=%.2f near=%s speed=%.1f" % [t["kind"], t["pos"], _gh(t["pos"].x, t["pos"].z), t["near"], t["speed"]])
	# Frame the bus together with the nearest sidewalk students: eye behind the students, looking at the bus.
	var near: Array[Vector3] = []
	for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
		if (e["pos"] as Vector3).distance_to(bus_pos) < 35.0:
			near.append(e["pos"])
	near.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(bus_pos) < b.distance_to(bus_pos))
	if near.size() >= 1:
		var s := Vector3.ZERO
		var k: int = mini(3, near.size())
		for i: int in range(k):
			s += near[i]
		s /= float(k)
		var away := Vector3(s.x - bus_pos.x, 0.0, s.z - bus_pos.z)
		away = away.normalized() if away.length() > 0.5 else nrm
		away = _clear_dir(bus_pos, away, away.length() + s.distance_to(bus_pos) + 9.0)
		var eye: Vector3 = Vector3(bus_pos.x, 0, bus_pos.z) + away * (Vector2(s.x - bus_pos.x, s.z - bus_pos.z).length() + 9.0)
		eye.y = _gh(eye.x, eye.z) + 1.8
		_cam.global_position = eye
		var look: Vector3 = (bus_pos + s) * 0.5
		look.y = _gh(look.x, look.z) + 1.3
		_cam.look_at(look)
		print("INFO: road framing: %d students near bus, centroid %s, eye %s" % [near.size(), s, eye])
	else:
		_road_cam(bus_pos, d, nrm)
	_crowd.call(&"set_focus_positions", PackedVector3Array([bus_pos, _player_pos]))
	await _frames(12)
	_report_student_vehicle_overlap(bus_pos, 40.0)
	await _shot("life_world_road")
	_traffic.set_process(true)
	_traffic.set_physics_process(true)


func _road_cam(target: Vector3, d: Vector3, nrm: Vector3) -> void:
	var eye: Vector3 = target + nrm * 12.0 - d * 10.0
	eye.y = _gh(eye.x, eye.z) + 1.9
	_cam.global_position = eye
	var look: Vector3 = target + d * 4.0
	look.y = _gh(look.x, look.z) + 1.4
	_cam.look_at(look)


func _report_student_vehicle_overlap(center: Vector3, radius: float) -> void:
	var veh: Array = _traffic.call(&"get_traffic_snapshot")
	var hits: int = 0
	var n: int = 0
	for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
		var p: Vector3 = e["pos"]
		if p.distance_to(center) > radius:
			continue
		n += 1
		for t: Dictionary in veh:
			var tp: Vector3 = t["pos"]
			var dir: Vector3 = t["dir"]
			var rel := Vector2(p.x - tp.x, p.z - tp.z)
			var fwd := Vector2(dir.x, dir.z).normalized()
			var along: float = absf(rel.dot(fwd))
			var side: float = absf(rel.dot(Vector2(-fwd.y, fwd.x)))
			if along < float(t["length"]) * 0.5 and side < float(t["width"]) * 0.5:
				hits += 1
	print("INFO: students within %.0f m=%d, students inside a vehicle footprint=%d" % [radius, n, hits])


# ---------------------------------------------------------------------------------------------- (b) drivable
func _shot_drivable() -> void:
	if _director == null:
		print("WARN: drivable shot skipped (no VehicleSpawnDirector)")
		return
	var vehs: Array = _director.call(&"get_spawned_vehicles")
	print("INFO: spawned drivables=%d" % vehs.size())
	if vehs.is_empty():
		return
	for v: Node in vehs:
		_report_vehicle_ground(v as Node3D)
	var pick: Node3D = vehs[0] as Node3D
	for v: Node in vehs:
		var s: String = (String(v.name) + " " + String(v.scene_file_path)).to_lower()
		if s.contains("special") or s.contains("gator"):
			pick = v as Node3D
			break
	await _frames(30)   # let physics settle
	print("INFO: picked drivable ", pick.name, " ", pick.scene_file_path)
	_report_vehicle_ground(pick)
	var vp: Vector3 = pick.global_position
	var fwd: Vector3 = -pick.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var dir: Vector3 = (side * 0.8 + fwd * 0.6).normalized()
	dir = _clear_dir(vp, dir, 7.5)
	var eye: Vector3 = vp + dir * 7.5
	eye.y = maxf(_gh(eye.x, eye.z), _gh(vp.x, vp.z)) + 1.3
	_cam.global_position = eye
	_cam.look_at(Vector3(vp.x, _gh(vp.x, vp.z) + 0.6, vp.z))
	if _crowd != null:
		_crowd.call(&"set_focus_positions", PackedVector3Array([vp, _player_pos]))
	await _frames(14)
	await _shot("life_world_drivable")


func _report_vehicle_ground(v: Node3D) -> void:
	if v == null or not is_instance_valid(v):
		return
	var p: Vector3 = v.global_position
	var dem: float = _gh(p.x, p.z)
	var col_y: float = NAN
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 6, 0), p - Vector3(0, 12, 0))
	if v is CollisionObject3D:
		q.exclude = [(v as CollisionObject3D).get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		col_y = (hit["position"] as Vector3).y
	var wheel_txt: String = ""
	for w: Node in v.find_children("*", "VehicleWheel3D", true, false):
		var wh := w as VehicleWheel3D
		var bottom: float = wh.global_position.y - wh.wheel_radius
		wheel_txt += " %s:%+.2f" % [wh.name, bottom - _gh(wh.global_position.x, wh.global_position.z)]
	var lin: Vector3 = (v as RigidBody3D).linear_velocity if v is RigidBody3D else Vector3.ZERO
	print("INFO:   drivable %s pos=%s dem=%.2f collider_y=%.2f body-dem=%+.2f |v|=%.2f wheel_bottom-dem:%s" % [v.name, p, dem, col_y, p.y - dem, lin.length(), wheel_txt])


# ---------------------------------------------------------------------------------------------- (c) liberated
func _shot_liberated() -> void:
	if _crowd == null:
		print("WARN: liberated shot skipped (no crowd)")
		return
	var before: int = int(_crowd.call(&"get_agent_count"))
	var spot: Vector3 = _densest_spot(_player_pos, 220.0)
	var sid: StringName = &""
	for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
		if (e["pos"] as Vector3).distance_to(spot) < 40.0 and StringName(e["sector"]) != &"":
			sid = e["sector"]
			break
	if sid == &"":
		sid = &"S2"
	_crowd.call(&"set_focus_positions", PackedVector3Array([spot, _player_pos]))
	_crowd.call(&"notify_sector_state", sid, &"liberated")
	for i: int in range(20):   # ~0.7 s: density refill starts while cheering is still going on
		_crowd.call(&"step_simulation", 1.0 / 30.0)
	var spot2: Vector3 = _densest_spot(spot, 160.0, &"cheer")
	_lib_spot = spot2
	print("INFO: liberated %s: agents %d -> %d states=%s spot=%s" % [sid, before, int(_crowd.call(&"get_agent_count")), _crowd.call(&"get_state_counts"), spot2])
	var dir: Vector3 = _clear_dir(spot2, Vector3(-0.6, 0.0, 1.0).normalized(), 13.0)
	var eye: Vector3 = spot2 + dir * 13.0
	eye.y = _gh(eye.x, eye.z) + 2.6
	_cam.global_position = eye
	_cam.look_at(Vector3(spot2.x, _gh(spot2.x, spot2.z) + 1.1, spot2.z))
	_crowd.call(&"set_focus_positions", PackedVector3Array([spot2, _player_pos]))
	await _frames(16)
	print("INFO: render ", _crowd.call(&"get_render_stats"), " states=", _crowd.call(&"get_state_counts"), " last_bark=", _crowd.call(&"get_last_bark"))
	await _shot("life_world_liberated")


func _densest_spot(center: Vector3, max_d: float, state: StringName = &"") -> Vector3:
	var snap: Array = _crowd.call(&"get_agent_snapshot")
	if state != &"":
		snap = snap.filter(func(e: Dictionary) -> bool: return StringName(e.get("state", &"")) == state)
	var best: Vector3 = center
	var best_n: int = -1
	for e: Dictionary in snap:
		var p: Vector3 = e["pos"]
		if p.distance_to(center) > max_d:
			continue
		var n: int = 0
		for f: Dictionary in snap:
			if p.distance_to(f["pos"]) < 20.0:
				n += 1
		if n > best_n:
			best_n = n
			best = p
	print("INFO: densest spot %s has %d agents within 20 m" % [best, best_n])
	return Vector3(best.x, 0.0, best.z)


# ---------------------------------------------------------------------------------------------- helpers
func _clear_dir(target: Vector3, pref: Vector3, dist: float) -> Vector3:
	if _loader == null or not _has_static(_loader, "is_point_inside_any_building"):
		return pref
	var best: Vector3 = pref
	var best_score: float = INF
	var t2 := Vector2(target.x, target.z)
	for k: int in range(32):
		var ang: float = TAU * float(k) / 32.0
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var hits: int = 0
		for s: int in range(1, 15):
			var p: Vector2 = t2 + Vector2(d.x, d.z) * dist * float(s) / 14.0
			var m: float = 2.5 if s == 14 else 0.5
			if bool(_loader.call(&"is_point_inside_any_building", p, m)):
				hits += 1
		var score: float = float(hits) * 10.0 + (1.0 - d.dot(pref))
		if score < best_score:
			best_score = score
			best = d
	return best


func _frames(n: int) -> void:
	for i: int in range(n):
		_force_view()
		await process_frame
	_force_view()


## Keep our camera current over the intro cinematic / player camera, hide 2D overlays (runtime only).
func _force_view() -> void:
	if _cam != null and not _cam.current:
		_cam.make_current()
	for cl: Node in root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	for c: Node in root.find_children("*", "Control", true, false):
		if c.get_parent() == root or c.get_parent() is Window:
			(c as Control).visible = false


func _shot(name: String) -> void:
	_force_view()
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = OUT_DIR + name + ".png"
	img.save_png(path)
	print("SAVED ", ProjectSettings.globalize_path(path))
