extends SceneTree
## REAL-WORLD Vulkan capture for enemies & bosses (NOT headless). Run via tests/pve/enemies/capture_world.ps1
## (holds .tools/capture.lock). Loads res://world/PurdueOneToOneWorld.tscn under "VisualCaptureHarness"
## (patrol spawning off), streams the spot, spawns each unit on real ground and shoots it from a player's
## eye height (1.7 m) with an optional 1.8 m player-size reference mannequin next to it.
## Args after "--":
##   units=<id[:phase],id2,...>   registry ids (bosses spawn at their arena unless pos= given)
##   tag=<name>                   out dir build/screens/enemies/world/<tag>/<unit>[_p<phase>].png
##   pos=x,z                      override spawn XZ for all units (default robots: near Bell Tower lawn)
##   dist=<m> (robots 7, bosses 26)  yaw_deg=<deg> (default 215 = facing camera)  eye=1.7  fov=60
##   look_y=<m> (default: half unit height)  ref=1 (mannequin)  night=0  settle=40  showcase=0  freeze=1
##   aerial=1  extra camera: high 3/4 view of the arena (bosses) saved as <unit>_aerial.png

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const TERRAIN_DATA_PATH := "res://procgen/terrain/TerrainData.gd"
const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const ROBOT_DEFAULT_XZ := Vector2(18.0, 42.0)
const MAX_STREAM_WAIT_FRAMES := 600

var args: Dictionary = {}
var _harness: Node3D
var _world: Node3D
var _cam: Camera3D
var _focus: Node3D
var _sun: DirectionalLight3D
var _terrain_data: Script
var _service: Node
var _failures: int = 0
var _next_id: int = 9000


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
	print("[capture_world] ", s)


func _ground_td(x: float, z: float) -> float:
	if _terrain_data != null:
		return float(_terrain_data.call(&"height_at", x, z))
	return 0.0


func _ground_ray(x: float, z: float) -> float:
	var base: float = _ground_td(x, z)
	# Same path as the real spawn: EnemyService.ground_at (walkable surface near terrain, never roofs).
	if _service != null and _service.has_method(&"ground_at"):
		var g: Variant = _service.call(&"ground_at", Vector3(x, base, z))
		if g is Vector3 and (g as Vector3).is_finite():
			return (g as Vector3).y
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, base + 3.0, z), Vector3(x, base - 60.0, z), 1)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return base
	return (hit["position"] as Vector3).y


func _run() -> void:
	var tag: String = String(args.get("tag", "default"))
	var out_dir: String = ProjectSettings.globalize_path("res://build/screens/enemies/world/%s" % tag)
	DirAccess.make_dir_recursive_absolute(out_dir)
	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		_terrain_data = load(TERRAIN_DATA_PATH)
		if _terrain_data != null and not bool(_terrain_data.call(&"ensure_loaded")):
			_terrain_data = null
	_harness = Node3D.new()
	_harness.name = "VisualCaptureHarness"
	root.add_child(_harness)
	var ps: PackedScene = load(WORLD_SCENE)
	if ps == null:
		_log("FAIL cannot load world")
		quit(1)
		return
	_world = ps.instantiate() as Node3D
	_harness.add_child(_world)
	await _frames(10)
	if _world.get_node_or_null("Enemies") == null:
		var en := Node3D.new()
		en.name = "Enemies"
		_world.add_child(en)
	MOUNT.mount(_world)
	await _frames(2)
	for n in root.find_children("*", "Node", true, false):
		if n.has_method(&"get_arena") and n.has_method(&"spawn_enemy"):
			_service = n
			break
	_focus = Node3D.new()
	_focus.name = "CaptureFocus"
	_world.add_child(_focus)
	_cam = Camera3D.new()
	_cam.near = 0.1
	_cam.far = 6000.0
	_world.add_child(_cam)
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-35.0), 0.0)
	_sun.light_energy = 1.5
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 300.0
	_world.add_child(_sun)
	var w: int = int(_f("width", 1600)); var h: int = int(_f("height_px", 900))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(w, h))
	await _frames(3)
	var units: PackedStringArray = String(args.get("units", "delivery_bot")).split(",", false)
	for u: String in units:
		await _capture_unit(u.strip_edges(), out_dir)
	_log("done %d units, %d failures" % [units.size(), _failures])
	quit(1 if _failures > 0 else 0)


func _pin_world(night: bool) -> void:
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
			wt.call(&"set_time_of_day", 21.5 if night else 14.0)
	_sun.visible = not night
	if not night:
		for l in _world.find_children("*", "DirectionalLight3D", true, false):
			if l != _sun:
				(l as DirectionalLight3D).visible = false
	for p in _world.get_tree().get_nodes_in_group("player"):
		if p is Node3D:
			(p as Node3D).visible = false
			p.process_mode = Node.PROCESS_MODE_DISABLED
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	if &"disable_2d" in root:
		root.set(&"disable_2d", true)
	for c in _world.find_children("*", "Camera3D", true, false):
		if c != _cam and (c as Camera3D).current:
			(c as Camera3D).current = false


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
		if pend == 0 and waited >= 12:
			break


func _unit_height(e: Node3D) -> float:
	var top: float = 0.0
	for mi in e.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.visible or m.mesh == null:
			continue
		var ab: AABB = m.global_transform * m.get_aabb()
		# body only: skip arena dressing / holo walls / telegraph rings
		var c: Vector3 = ab.get_center() - e.global_position
		if Vector2(c.x, c.z).length() > float(args.get("body_r", "7")) or maxf(ab.size.x, ab.size.z) > 24.0:
			continue
		top = maxf(top, ab.end.y - e.global_position.y)
	return clampf(top, 0.5, 60.0)


func _make_mannequin(pos: Vector3) -> Node3D:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.8
	mi.mesh = cap
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.72, 0.25)
	mat.roughness = 0.6
	mi.material_override = mat
	_world.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.9, 0)
	return mi


func _capture_unit(spec: String, out_dir: String) -> void:
	var parts: PackedStringArray = spec.split(":")
	var type_id := StringName(parts[0])
	var phase: int = int(parts[1]) if parts.size() > 1 else -1
	var boss: bool = EnemyRegistry.is_boss(type_id)
	var xz: Vector2 = ROBOT_DEFAULT_XZ
	var arena_c := Vector3.ZERO
	var arena_r: float = 35.0
	var arena_yaw: float = 0.0
	var arena_has_yaw: bool = false
	if boss:
		var ar: Dictionary = {}
		if _service != null:
			ar = _service.call(&"get_arena", type_id)
		if ar.is_empty():
			ar = (EnemyRegistry.ARENA_FALLBACK.get(type_id, {}) as Dictionary)
		arena_c = ar.get("center", Vector3.ZERO)
		arena_r = float(ar.get("radius", 35.0))
		# Boss stands at the arena "spawn" point when given (e.g. Carillon: beside the real tower).
		var sp: Variant = ar.get("spawn", arena_c)
		var spv: Vector3 = sp if sp is Vector3 else arena_c
		xz = Vector2(spv.x, spv.z)
		if ar.has("yaw"):
			arena_yaw = float(ar["yaw"])
			arena_has_yaw = true
	if args.has("pos"):
		var pp: PackedStringArray = String(args["pos"]).split(",")
		xz = Vector2(float(pp[0]), float(pp[1]))
	var night: bool = args.get("night", "0") == "1"
	_pin_world(night)
	var probe := Vector3(xz.x, _ground_td(xz.x, xz.y), xz.y)
	_cam.global_position = probe + Vector3(0, 2, 8)
	_cam.current = true
	await _stream_at(probe)
	await _frames(10)
	var gy: float = _ground_ray(xz.x, xz.y)
	var pos := Vector3(xz.x, gy, xz.y)
	if not boss:
		arena_c = pos
	var e: Node = EnemyRegistry.instantiate(type_id)
	if e == null:
		_log("FAIL cannot instance %s" % type_id)
		_failures += 1
		return
	_next_id += 1
	if e.has_method(&"apply_spawn_data"):
		e.call(&"apply_spawn_data", {"t": String(type_id), "p": pos, "id": _next_id, "y": 0.0,
			"x": {"arena_center": Vector3(arena_c.x, gy, arena_c.z), "arena_radius": arena_r, "capture": true}})
	var parent: Node = _world.get_node_or_null("Enemies")
	parent.add_child(e)
	var e3 := e as Node3D
	e3.global_position = pos + Vector3(0, 0.05, 0)
	e3.rotation.y = arena_yaw if arena_has_yaw else 0.0
	for i in 6:
		await physics_frame
	if phase >= 0 and e.has_method(&"debug_set_phase"):
		e.call(&"debug_set_phase", phase)
	if args.get("showcase", "0") == "1" and e.has_method(&"debug_showcase"):
		e.call(&"debug_showcase")
	await _frames(int(_f("settle", 40)))
	if args.get("freeze", "1") == "1":
		e.set_physics_process(false)
	var uh: float = _unit_height(e3)
	var dist: float = _f("dist", 26.0 if boss else 7.0)
	var yaw: float = deg_to_rad(_f("yaw_deg", 215.0))
	if arena_has_yaw and not args.has("yaw_deg"):
		# Camera in front of the boss (3/4), so the landmark behind it is in frame.
		yaw = arena_yaw + PI + deg_to_rad(25.0)
	var base: Vector3 = e3.global_position
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var right := fwd.cross(Vector3.UP).normalized()
	var man: Node3D = null
	if args.get("ref", "1") == "1":
		var mxz: Vector3 = base + right * (maxf(uh * 0.45, 1.2) + 0.8) + fwd * 1.0
		man = _make_mannequin(Vector3(mxz.x, _ground_ray(mxz.x, mxz.z), mxz.z))
	var cxz: Vector3 = base + fwd * dist
	var eye := Vector3(cxz.x, _ground_ray(cxz.x, cxz.z) + _f("eye", 1.7), cxz.z)
	if args.get("face", "0") == "1":
		# hero shot: turn the (frozen) unit so its front (-Z) faces the camera
		e.set_process(false)
		e3.look_at(Vector3(eye.x, base.y, eye.z), Vector3.UP)
		await _frames(2)
	_cam.fov = _f("fov", 60.0)
	_cam.global_position = eye
	_cam.look_at(base + Vector3(0, _f("look_y", uh * 0.5), 0), Vector3.UP)
	_cam.current = true
	await _frames(6)
	var name: String = String(type_id) + ("_p%d" % phase if phase >= 0 else "")
	await _save(out_dir.path_join(name + ".png"), "%s h=%.1fm pos=(%.0f,%.1f,%.0f) eye=(%.0f,%.1f,%.0f)" % [name, uh, base.x, base.y, base.z, eye.x, eye.y, eye.z])
	if args.get("aerial", "0") == "1":
		var a_eye: Vector3 = base + fwd * (arena_r * 1.3) + Vector3(0, arena_r * 0.9, 0)
		_cam.global_position = a_eye
		_cam.look_at(base, Vector3.UP)
		await _frames(6)
		await _save(out_dir.path_join(name + "_aerial.png"), name + " aerial")
	if man != null:
		man.queue_free()
	e.queue_free()
	await _frames(3)


func _save(path: String, info: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var err: int = ERR_CANT_CREATE
	if img != null and not img.is_empty():
		err = img.save_png(path)
	if err != OK:
		_failures += 1
	_log("%s %s -> %s" % ["OK  " if err == OK else "FAIL", info, path])
