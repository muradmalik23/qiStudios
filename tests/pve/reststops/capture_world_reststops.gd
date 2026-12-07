extends SceneTree
## REAL-WORLD Vulkan capture of rest stop storefronts in the actual 1:1 campus (NOT headless).
## Run via tests/pve/reststops/capture_world_reststops.ps1 (holds .tools/capture.lock).
## Loads res://world/PurdueOneToOneWorld.tscn under "VisualCaptureHarness", makes sure the rest stop mount
## ran (World/Systems/RestStops/Stops/<id>), waits for each stop's reground schedule (1/3/8/20 s), streams
## the area around each stop and takes:
##   world_<id>_front.png   16 m out along the stop's local +Z, 1.7 m eye height above ground
##   world_<id>_aerial.png  high 3/4 view (30 m out, rotated 40 deg, 18 m up)
## Also logs a placement probe per stop: stop xyz, DEM ground vs physics ground, distance from the stop
## origin to the first collider behind it (the facade), what is in front of it, and the nearest OSM building.
## Args after "--":
##   ids=<id,id2,...>  (default ford,chickfila_frieda_parker,pmu_food_hall,windsor,petes_za,earhart)
##   out=<res dir>     (default res://build/logs/reststops/shots)  width=1920 height_px=1080
##   front_dist=16 eye=1.7 aerial_dist=30 aerial_h=18 aerial_yaw=40 fov=60 settle=45

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const MOUNT_PATH := "res://gameplay/mounts/reststop_mount.gd"
const GEO_PATH := "res://gameplay/reststops/RestStopGeo.gd"
const DEFAULT_IDS := "ford,chickfila_frieda_parker,pmu_food_hall,windsor,petes_za,earhart"
const MAX_STREAM_WAIT_FRAMES := 900

var args: Dictionary = {}
var _harness: Node3D
var _world: Node3D
var _cam: Camera3D
var _focus: Node3D
var _sun: DirectionalLight3D
var _geo: Script
var _failures: int = 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _f(key: String, d: float) -> float:
	return float(args.get(key, d))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _log(s: String) -> void:
	print("[capture_rs] ", s)


func _run() -> void:
	var out_dir: String = ProjectSettings.globalize_path(String(args.get("out", "res://build/logs/reststops/shots")))
	DirAccess.make_dir_recursive_absolute(out_dir)
	_geo = load(GEO_PATH)
	_harness = Node3D.new()
	_harness.name = "VisualCaptureHarness"
	root.add_child(_harness)
	var t0: int = Time.get_ticks_msec()
	var ps: PackedScene = load(WORLD_SCENE)
	if ps == null:
		_log("FAIL cannot load world scene")
		quit(1)
		return
	_world = ps.instantiate() as Node3D
	_harness.add_child(_world)
	await _frames(10)
	_log("world in tree after %d ms" % (Time.get_ticks_msec() - t0))
	var sys: Node = _world.get_node_or_null("Systems/RestStops")
	if sys == null:
		_log("RestStops not mounted by world, mounting manually")
		var m: Script = load(MOUNT_PATH)
		sys = m.call(&"mount", _world) if m != null else null
	else:
		_log("RestStops mounted by world MATCH_MOUNTS: %s" % sys.get_path())
	if sys == null:
		_log("FAIL rest stop system missing")
		quit(1)
		return
	var stops_root: Node = sys.get_node_or_null("Stops")
	_log("stops mounted: %d" % (stops_root.get_child_count() if stops_root != null else -1))

	_focus = Node3D.new()
	_focus.name = "CaptureFocus"
	_world.add_child(_focus)
	_cam = Camera3D.new()
	_cam.name = "RestStopCaptureCam"
	_cam.near = 0.1
	_cam.far = 6000.0
	_world.add_child(_cam)
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
	_sun.light_energy = 1.5
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 300.0
	_world.add_child(_sun)
	var w: int = int(_f("width", 1920)); var h: int = int(_f("height_px", 1080))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(w, h))
		root.size = Vector2i(w, h)
	await _frames(3)
	_log("window=%s viewport=%s" % [DisplayServer.window_get_size(), root.get_visible_rect().size])

	var ids: PackedStringArray = String(args.get("ids", DEFAULT_IDS)).split(",", false)
	for id: String in ids:
		var stop: Node3D = stops_root.get_node_or_null(NodePath(id.strip_edges())) as Node3D if stops_root != null else null
		if stop == null:
			_log("FAIL stop '%s' not found under %s" % [id, stops_root.get_path() if stops_root != null else "?"])
			_failures += 1
			continue
		await _capture_stop(stop, out_dir)
	_log("done %d stops, %d failures, %d ms" % [ids.size(), _failures, Time.get_ticks_msec() - t0])
	quit(1 if _failures > 0 else 0)


func _pin_world() -> void:
	var cd: Node = _world.find_child("CutsceneDirector", true, false)
	if cd != null:
		if cd.has_method(&"is_playing") and bool(cd.call(&"is_playing")) and cd.has_method(&"skip_cutscene"):
			cd.call(&"skip_cutscene")
		cd.process_mode = Node.PROCESS_MODE_DISABLED
	var wt: Node = _world.find_child("WeatherTimeController", true, false)
	if wt != null:
		for p in [&"auto_cycle_enabled", &"auto_weather_cycle_enabled"]:
			if p in wt:
				wt.set(p, false)
		if wt.has_method(&"set_time_of_day"):
			wt.call(&"set_time_of_day", 14.0)
	_sun.visible = true
	for l in _world.find_children("*", "DirectionalLight3D", true, false):
		if l != _sun:
			(l as DirectionalLight3D).visible = false
	for p in _world.get_tree().get_nodes_in_group("player"):
		if p is Node3D:
			(p as Node3D).visible = false
			p.process_mode = Node.PROCESS_MODE_DISABLED
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in _world.find_children("*", "Camera3D", true, false):
		if c != _cam and (c as Camera3D).current:
			(c as Camera3D).current = false
	_cam.current = true


func _stream_at(pos: Vector3) -> void:
	_focus.global_position = pos
	var cs: Node = _world.get(&"_chunk_streamer") as Node
	if cs == null:
		cs = _world.find_child("ChunkStreamer3D", true, false)
	var waited: int = 0
	while waited < MAX_STREAM_WAIT_FRAMES:
		if cs != null:
			if cs.has_method(&"set_focus_target"):
				cs.call(&"set_focus_target", _focus)
			if &"include_player_group_foci" in cs:
				cs.set(&"include_player_group_foci", false)
			if cs.has_method(&"force_update_streaming"):
				cs.call(&"force_update_streaming", pos, true)
		for tname in ["Terrain", "RoadNetwork", "PedestrianSurfaces", "Greenspace", "FarLod"]:
			var n: Node = _world.find_child(tname, true, false)
			if n != null:
				for m in ["set_capture_camera", "set_focus_camera"]:
					if n.has_method(m):
						n.call(m, _cam)
		await _frames(3)
		waited += 3
		var pend: int = int(cs.call(&"get_pending_queue_count")) if cs != null and cs.has_method(&"get_pending_queue_count") else 0
		if pend == 0 and waited >= 24:
			break
	_log("  streamed in %d frames" % waited)


func _rids(n: Node, out: Array[RID]) -> void:
	if n is CollisionObject3D:
		out.append((n as CollisionObject3D).get_rid())
	for c: Node in n.get_children():
		_rids(c, out)


func _ray(from: Vector3, to: Vector3, ex: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF)
	q.exclude = ex
	q.collide_with_areas = false
	return _world.get_world_3d().direct_space_state.intersect_ray(q)


func _hit_desc(hit: Dictionary, origin: Vector3) -> String:
	if hit.is_empty():
		return "none"
	var c: Object = hit.get("collider")
	var path: String = str((c as Node).get_path()) if c is Node else str(c)
	path = path.replace(str(_world.get_path()), "W")
	return "%.2fm @%s %s" % [origin.distance_to(hit["position"]), str(hit["position"]), path.right(90)]


func _ground_phys(x: float, z: float, ex: Array[RID]) -> float:
	var hit: Dictionary = _ray(Vector3(x, 400.0, z), Vector3(x, -200.0, z), ex)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN


func _probe(stop: Node3D) -> void:
	var ex: Array[RID] = []
	_rids(stop, ex)
	var p: Vector3 = stop.global_position
	var z: Vector3 = stop.global_transform.basis.z.normalized()
	var xz := Vector2(p.x, p.z)
	var dem: float = float(_geo.call(&"ground_y", null, xz)) if _geo != null else NAN
	var phys: float = _ground_phys(p.x, p.z, ex)
	var phys_front: float = _ground_phys(p.x + z.x * 8.0, p.z + z.z * 8.0, ex)
	_log("  PROBE %s pos=(%.2f, %.2f, %.2f) facing_deg=%.1f placement_meta=%s" % [stop.name, p.x, p.y, p.z,
		fposmod(rad_to_deg(atan2(z.x, z.z)), 360.0), str(stop.get_meta(&"placement", ""))])
	_log("  PROBE ground: dem=%.2f phys_at_origin=%.2f phys_8m_front=%.2f (stop.y - phys = %.2f)" % [dem, phys, phys_front, p.y - phys])
	for hgt: float in [1.0, 3.0, 6.0]:
		var o := p + Vector3(0, hgt, 0) + z * 6.0
		var back: Dictionary = _ray(o, o - z * 40.0, ex)
		var bd: String = "none"
		if not back.is_empty():
			var d_from_stop: float = ((back["position"] as Vector3) - p).dot(-z)
			bd = "facade %.2fm BEHIND stop origin (neg = in front) | %s" % [d_from_stop, _hit_desc(back, o)]
		_log("  PROBE back-ray y+%.0f: %s" % [hgt, bd])
	var fwd: Dictionary = _ray(p + Vector3(0, 1.5, 0) + z * 0.6, p + Vector3(0, 1.5, 0) + z * 20.0, ex)
	_log("  PROBE front-ray (0.6..20 m @1.5 m): %s" % _hit_desc(fwd, p + z * 0.6))
	if _geo != null:
		var data: Dictionary = stop.get("data") if "data" in stop else {}
		var snap: Dictionary = _geo.call(&"snap_to_entrance", xz, str(data.get("building", "")), {}, 120.0)
		if not snap.is_empty():
			_log("  PROBE nearest OSM entrance: '%s' id=%s dist=%.2f m" % [snap["building"], snap["id"], (snap["pos"] as Vector2).distance_to(xz)])
	var sf: Node3D = stop.get("storefront") as Node3D if "storefront" in stop else null
	if sf != null:
		var ab := AABB()
		var first := true
		for mi in sf.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null:
				continue
			var gab: AABB = m.global_transform * m.get_aabb()
			ab = gab if first else ab.merge(gab)
			first = false
		if not first:
			_log("  PROBE storefront world AABB pos=%s size=%s (min y rel stop %.2f)" % [ab.position, ab.size, ab.position.y - p.y])
		_log("  PROBE storefront visible=%s culled=%s" % [sf.is_visible_in_tree(), str(stop.call(&"is_culled")) if stop.has_method(&"is_culled") else "?"])
	var bs: Node3D = stop.get("bus_stop") as Node3D if "bus_stop" in stop else null
	if bs != null:
		var bp: Vector3 = bs.global_position
		_log("  PROBE bus_stop pos=(%.2f, %.2f, %.2f) local=%s phys_ground=%.2f" % [bp.x, bp.y, bp.z, str(bs.position), _ground_phys(bp.x, bp.z, ex)])


func _capture_stop(stop: Node3D, out_dir: String) -> void:
	var id: String = String(stop.name)
	_log("=== %s" % id)
	_pin_world()
	var p0: Vector3 = stop.global_position
	_cam.global_position = p0 + Vector3(0, 3, 12)
	await _stream_at(p0)
	# wait for RestStop reground schedule (1/3/8/20 s of stop age)
	var t_wait: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_wait < 40000:
		var gc: Variant = stop.get("_ground_checks")
		if not (gc is Array) or (gc as Array).is_empty():
			break
		await _frames(10)
	await _frames(int(_f("settle", 45)))
	_probe(stop)
	var p: Vector3 = stop.global_position
	var z: Vector3 = stop.global_transform.basis.z.normalized()
	var ex: Array[RID] = []
	_rids(stop, ex)
	# (a) front view
	var fd: float = _f("front_dist", 16.0)
	var cxz: Vector3 = p + z * fd
	var gy: float = _ground_phys(cxz.x, cxz.z, ex)
	if is_nan(gy):
		gy = float(_geo.call(&"ground_y", null, Vector2(cxz.x, cxz.z))) if _geo != null else p.y
	var eye := Vector3(cxz.x, gy + _f("eye", 1.7), cxz.z)
	_cam.fov = _f("fov", 60.0)
	_cam.global_position = eye
	_cam.look_at(p + Vector3(0, 3.0, 0), Vector3.UP)
	_cam.current = true
	await _stream_at(p)
	await _frames(20)
	await _save(out_dir.path_join("world_%s_front.png" % id), "%s front eye=(%.1f,%.1f,%.1f)" % [id, eye.x, eye.y, eye.z])
	# (b) aerial 3/4
	var yaw: float = deg_to_rad(_f("aerial_yaw", 40.0))
	var dir: Vector3 = z.rotated(Vector3.UP, yaw)
	var a_eye: Vector3 = p + dir * _f("aerial_dist", 30.0) + Vector3(0, _f("aerial_h", 18.0), 0)
	_cam.global_position = a_eye
	_cam.look_at(p + Vector3(0, 2.0, 0), Vector3.UP)
	await _frames(20)
	await _save(out_dir.path_join("world_%s_aerial.png" % id), "%s aerial eye=(%.1f,%.1f,%.1f)" % [id, a_eye.x, a_eye.y, a_eye.z])


func _save(path: String, info: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: int = ERR_CANT_CREATE
	if img != null and not img.is_empty():
		err = img.save_png(path)
	if err != OK:
		_failures += 1
	_log("%s %s size=%s -> %s" % ["OK  " if err == OK else "FAIL", info, str(img.get_size()) if img != null else "?", path])
