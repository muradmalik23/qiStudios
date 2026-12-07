extends SceneTree
## Vulkan capture of the student crowd on campus (NOT a headless test).
##   Godot --audio-driver Dummy --path . --resolution 1600x900 -s res://tests/pve/life/test_npc_crowd_capture.gd [-- --light]
## Loads res://world/PurdueOneToOneWorld.tscn (or a light OSM scene with --light / when the world fails to load)
## and writes PNGs to build/captures/life/crowd_*.png. Run under .tools\capture.lock.

const CROWD_PATH := "res://world/PedestrianCrowdManager.gd"
const WORLD_PATH := "res://world/PurdueOneToOneWorld.tscn"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const OUT_DIR := "res://build/captures/life/"

var _loader: Script
var _world: Node3D
var _cam: Camera3D
var _crowd: Node3D
var _light: bool = false
var _focus := Vector3(30.0, 0.0, 10.0)   # WALC / Hovde / Bell Tower walks (S2)


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: crowd capture needs a Vulkan display")
		quit(0)
		return
	for a: String in OS.get_cmdline_user_args():
		if a == "--light":
			_light = true
		elif a.begins_with("--focus="):
			var p: PackedStringArray = a.substr(8).split(",")
			if p.size() == 2:
				_focus = Vector3(float(p[0]), 0.0, float(p[1]))
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _gh(x: float, z: float) -> float:
	if _light or _loader == null or not _has_static(_loader, "get_ground_height"):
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
	if not _light:
		var ps: Variant = load(WORLD_PATH)
		if ps is PackedScene:
			_world = (ps as PackedScene).instantiate() as Node3D
		if _world == null:
			print("WARN: world failed to load; using light scene")
			_light = true
	if _light:
		_world = Node3D.new()
		_world.name = "World"
		root.add_child(_world)
		_build_light_scene()
	else:
		root.add_child(_world)
	print("INFO: world ready in %d ms (light=%s)" % [Time.get_ticks_msec() - t0, _light])
	_cam = Camera3D.new()
	_cam.fov = 58.0
	_cam.far = 3000.0
	_world.add_child(_cam)
	_cam.make_current()
	_cam.global_position = _focus + Vector3(0, _gh(_focus.x, _focus.z) + 12.0, 25.0)
	_cam.look_at(_focus + Vector3(0, _gh(_focus.x, _focus.z), 0))
	# Reuse the crowd that life_mount created (World/NPCs/PedestrianCrowdManager); only the light scene
	# (no life_mount) builds its own. Never run two managers side by side.
	if not _light:
		for _w: int in range(240):
			if bool(_world.get(&"mounts_complete")):
				break
			await _frames(1)
	var npcs: Node = _world.get_node_or_null(^"NPCs")
	_crowd = (npcs.get_node_or_null(^"PedestrianCrowdManager") as Node3D) if npcs != null else null
	if _crowd != null:
		print("INFO: reusing mounted crowd manager ", _crowd.get_path())
		if int(_crowd.call(&"get_max_agents")) < 320:
			_crowd.call(&"set_max_agents", 320)
		_crowd.call(&"set_focus_positions", PackedVector3Array([_focus]))
	else:
		if npcs == null:
			npcs = Node3D.new()
			npcs.name = "NPCs"
			_world.add_child(npcs)
		_crowd = (load(CROWD_PATH) as Script).new()
		_crowd.name = "PedestrianCrowdManager"
		npcs.add_child(_crowd)
		var opts: Dictionary = {"seed": 7, "max_agents": 320, "focus_provider": func() -> PackedVector3Array: return PackedVector3Array([_focus])}
		if _light:
			opts["ground"] = "flat"
		_crowd.call(&"setup", _world, opts)
		print("INFO: created own crowd manager (no life_mount in this scene)")
	# The capture shows a liberated sector (full density). Locked sectors are intentionally sparse.
	var sid: StringName = &"S2"
	for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
		if (e["pos"] as Vector3).distance_to(_focus) < 60.0 and StringName(e["sector"]) != &"":
			sid = e["sector"]
			break
	_crowd.call(&"notify_sector_state", sid, &"liberated")
	for i: int in range(420):   # 14 s warm-up (cheer finishes, walkers spread over the graph)
		_crowd.call(&"step_simulation", 1.0 / 30.0)
	print("INFO: agents=%d states=%s" % [_crowd.call(&"get_agent_count"), _crowd.call(&"get_state_counts")])
	var spot: Vector3 = _densest_spot()
	print("INFO: densest spot ", spot)
	# 1) elevated overview of the walk
	_place(spot, Vector3(1.0, 0.0, 0.8).normalized(), 22.0, 26.0)
	await _frames(30)
	await _shot("crowd_overview")
	# 2) street-level, near LOD rigs
	_place(spot, Vector3(-0.6, 0.0, 1.0).normalized(), 12.0, 2.2)
	await _frames(30)
	print("INFO: render ", _crowd.call(&"get_render_stats"))
	await _shot("crowd_street")
	# 3) robot appears: flee / cower
	var enemy := Node3D.new()
	enemy.name = "FakeRobot"
	_world.add_child(enemy)
	var robo := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.height = 2.4
	cm.radius = 0.5
	robo.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.75, 0.1, 0.08)
	rm.emission_enabled = true
	rm.emission = Color(1, 0.15, 0.05)
	robo.material_override = rm
	robo.position.y = 1.2
	enemy.add_child(robo)
	enemy.global_position = spot + Vector3(0, _gh(spot.x, spot.z), 0)
	enemy.add_to_group(&"enemies")
	for i: int in range(45):   # 1.5 s of sim so the reaction is visible without waiting on slow frames
		_crowd.call(&"step_simulation", 1.0 / 30.0)
	await _frames(8)
	print("INFO: after robot states=%s" % [_crowd.call(&"get_state_counts")])
	_place(spot, Vector3(-0.6, 0.0, 1.0).normalized(), 16.0, 3.5)
	await _frames(6)
	await _shot("crowd_flee")
	print("CAPTURE DONE")
	quit(0)


func _densest_spot() -> Vector3:
	var snap: Array = _crowd.call(&"get_agent_snapshot")
	var best: Vector3 = _focus
	var best_n: int = -1
	for e: Dictionary in snap:
		var p: Vector3 = e["pos"]
		if p.distance_to(_focus) > 120.0:
			continue
		var n: int = 0
		for f: Dictionary in snap:
			if p.distance_to(f["pos"]) < 22.0:
				n += 1
		if n > best_n:
			best_n = n
			best = p
	print("INFO: densest spot has %d agents within 22 m" % best_n)
	return Vector3(best.x, 0.0, best.z)


func _place(target: Vector3, dir: Vector3, dist: float, height: float) -> void:
	dir = _clear_dir(target, dir, dist)
	var eye: Vector3 = target + dir * dist
	eye.y = _gh(eye.x, eye.z) + height
	var ty: float = _gh(target.x, target.z) + 1.0
	_cam.global_position = eye
	_cam.look_at(Vector3(target.x, ty, target.z))
	_crowd.call(&"set_focus_positions", PackedVector3Array([target]))


## Direction (from target to eye) with a building-free line of sight, closest to `pref`.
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


## The world may run its intro cinematic (own camera + letterbox/HUD). For crowd captures keep our camera
## current and hide 2D overlays (runtime-only; no scene files are modified).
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
	var path: String = OUT_DIR + name + ("_light" if _light else "") + ".png"
	img.save_png(path)
	print("SAVED ", ProjectSettings.globalize_path(path))


func _build_light_scene() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	_world.add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 1200)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.42, 0.22)
	g.material_override = gm
	g.position = _focus
	_world.add_child(g)
	if _loader == null:
		return
	var f2 := Vector2(_focus.x, _focus.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w: Dictionary in _loader.call(&"get_all_walkways"):
		var pts: PackedVector2Array = w.points
		if pts.is_empty() or pts[0].distance_to(f2) > 400.0:
			continue
		_strip(st, pts, float(w.get("width_m", 2.5)), 0.012, Color(0.64, 0.62, 0.58))
	for r: Dictionary in _loader.call(&"get_all_roads"):
		var pts2: PackedVector2Array = r.points
		if pts2.is_empty() or pts2[0].distance_to(f2) > 600.0:
			continue
		_strip(st, pts2, float(r.get("width_m", 7.0)), 0.02, Color(0.17, 0.17, 0.18))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	_world.add_child(mi)
	var bs := SurfaceTool.new()
	bs.begin(Mesh.PRIMITIVE_TRIANGLES)
	bs.set_color(Color(0.62, 0.38, 0.3))
	for b: Dictionary in _loader.call(&"get_all_buildings"):
		var ring: PackedVector2Array = b.get("outer_ring", PackedVector2Array())
		if ring.size() < 3 or ring[0].distance_to(f2) > 400.0:
			continue
		var h: float = maxf(float(b.get("height_m", 10.0)), 6.0)
		for i: int in range(ring.size()):
			var a: Vector2 = ring[i]
			var e: Vector2 = ring[(i + 1) % ring.size()]
			for v: Vector3 in [Vector3(a.x, 0, a.y), Vector3(e.x, h, e.y), Vector3(e.x, 0, e.y), Vector3(a.x, 0, a.y), Vector3(a.x, h, a.y), Vector3(e.x, h, e.y)]:
				bs.add_vertex(v)
		var tris: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
		for i2: int in range(0, tris.size(), 3):
			for j: int in [0, 2, 1]:
				var p: Vector2 = ring[tris[i2 + j]]
				bs.add_vertex(Vector3(p.x, h, p.y))
	bs.generate_normals()
	var bmi := MeshInstance3D.new()
	bmi.mesh = bs.commit()
	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bmi.material_override = bmat
	_world.add_child(bmi)


func _strip(st: SurfaceTool, pts: PackedVector2Array, w: float, y: float, c: Color) -> void:
	st.set_color(c)
	var hw: float = w * 0.5
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d: Vector2 = (b - a).normalized()
		var n := Vector2(-d.y, d.x) * hw
		var q: Array[Vector3] = [Vector3(a.x + n.x, y, a.y + n.y), Vector3(b.x + n.x, y, b.y + n.y),
			Vector3(b.x - n.x, y, b.y - n.y), Vector3(a.x - n.x, y, a.y - n.y)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
