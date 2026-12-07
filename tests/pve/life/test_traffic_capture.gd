extends SceneTree
## Vulkan capture scene for ambient traffic + CityBus close-ups (NOT a headless test).
## godot --audio-driver Dummy --path . -s res://tests/pve/life/test_traffic_capture.gd
## Writes PNGs to build/captures/life/.

const TM_PATH := "res://world/TrafficManager.gd"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const BUS_PATH := "res://entities/vehicles/CityBus.tscn"
const OUT_DIR := "res://build/captures/life/"
const SCENE_R := 380.0

var _loader: Script
var _world: Node3D
var _cam: Camera3D
var _tm: Node3D
var _focus := Vector3.ZERO
var _road_dir := Vector2(1, 0)
var _road_w: float = 10.0
var _has_h: bool = false
var _sts: Dictionary = {}


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: test_traffic_capture needs a Vulkan display (not headless)")
		quit(0)
		return
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	root.size = Vector2i(1600, 900)
	_loader = load(LOADER_PATH)
	_loader.call("ensure_loaded")
	for m: Dictionary in _loader.get_script_method_list():
		if str(m.name) == "get_ground_height":
			_has_h = true
	print("GROUND_HEIGHT_API ", _has_h)
	_pick_focus()
	_world = Node3D.new()
	_world.name = "World"
	root.add_child(_world)
	_build_env()
	_build_ground()
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 1500.0
	_world.add_child(_cam)
	_cam.make_current()
	_place_cam_street_high()
	var npcs := Node3D.new()
	npcs.name = "NPCs"
	_world.add_child(npcs)
	_tm = (load(TM_PATH) as Script).new()
	_tm.name = "TrafficManager"
	npcs.add_child(_tm)
	_tm.call("setup", _world, {"seed": 77, "max_vehicles": 40, "max_bots": 10,
		"focus_provider": func() -> Vector3: return _focus})
	# warm up so lanes fill
	_tm.call("step_simulation", 25.0)
	# a few guaranteed close vehicles for the shots
	for k: int in [4, 0, 2, 1, 3, 5]:
		_tm.call("debug_spawn_near", k, _focus + Vector3(_road_dir.x, 0, _road_dir.y) * (randf_range(-40, 40)), 6.0)
	for i: int in range(4):
		_tm.call("debug_spawn_near", 6, _focus + Vector3(randf_range(-15, 15), 0, randf_range(-15, 15)), 1.5)
	_tm.call("step_simulation", 2.0)

	await _frames(20)
	_place_cam_street_high()
	await _shot("traffic_street_high")
	_place_cam_street_eye()
	await _frames(12)
	await _shot("traffic_street_eye")

	# hazards: fake robot in the street
	var enemy := Node3D.new()
	enemy.name = "FakeRobot"
	_world.add_child(enemy)
	var robo := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.height = 2.2
	cm.radius = 0.45
	robo.mesh = cm
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.8, 0.1, 0.1)
	rm.emission_enabled = true
	rm.emission = Color(1, 0.1, 0.05)
	robo.material_override = rm
	robo.position.y = 1.1
	enemy.add_child(robo)
	enemy.global_position = _gh3(_focus + Vector3(_road_dir.x, 0, _road_dir.y) * 8.0 + Vector3(-_road_dir.y, 0, _road_dir.x) * (_road_w * 0.5 + 2.0))
	enemy.add_to_group("enemies")
	for i: int in range(150):
		await process_frame
	_place_cam_street_eye()
	await _frames(4)
	await _shot("traffic_combat_hazards")
	enemy.queue_free()

	# delivery bots / cart close-up
	await _bot_shot()

	# CityBus close-ups (ambient traffic hidden so nothing drives through the parked bus)
	_tm.call("set_traffic_enabled", false)
	var bus: Node3D = (load(BUS_PATH) as PackedScene).instantiate()
	_world.add_child(bus)
	var lp: Array = _tm.call("get_lane_points_near", _focus, 80.0)
	var bpos: Vector3 = _focus
	var byaw: float = atan2(-_road_dir.x, -_road_dir.y)
	if lp.size() > 0:
		bpos = lp[0].curb_pos
		byaw = float(lp[0].yaw)
	bus.global_transform = Transform3D(Basis(Vector3.UP, byaw), bpos + Vector3(0, 0.02, 0))
	bus.call("set_destination_sign", "12 CAMPUS LOOP")
	bus.call("set_doors_open", true)
	await _frames(70)
	var bx: Basis = bus.global_transform.basis
	var fwd: Vector3 = -bx.z
	var rgt: Vector3 = bx.x
	# 3/4 front view from the curb side, doors open
	_cam.global_position = bpos + rgt * 7.5 + fwd * 9.0 + Vector3.UP * 2.0
	_cam.look_at(bpos + fwd * 1.5 + Vector3.UP * 1.4)
	await _frames(6)
	await _shot("citybus_doors_open")
	# close-up into the front door: seats/interior visible
	_cam.global_position = bpos + rgt * 4.2 + fwd * 3.0 + Vector3.UP * 1.7
	_cam.look_at(bpos + fwd * 4.6 + Vector3.UP * 1.3)
	await _frames(6)
	await _shot("citybus_door_closeup")
	# side through windows
	_cam.global_position = bpos + rgt * 5.0 + fwd * -1.0 + Vector3.UP * 2.3
	_cam.look_at(bpos + fwd * -1.0 + Vector3.UP * 1.4)
	await _frames(6)
	await _shot("citybus_side_windows")
	# rear 3/4
	bus.call("set_doors_open", false)
	bus.call("set_hazards", true)
	await _frames(60)
	_cam.global_position = bpos - rgt * 6.0 - fwd * 11.0 + Vector3.UP * 2.2
	_cam.look_at(bpos + Vector3.UP * 1.3)
	await _frames(6)
	await _shot("citybus_rear")
	# ride camera
	var cr: Node3D = bus.get_node("CameraRide")
	_cam.global_transform = cr.global_transform
	await _frames(6)
	await _shot("citybus_ride_cam")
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


func _bot_shot() -> void:
	var wg: RefCounted = _tm.call("get_walk_graph")
	var snap: Array = _tm.call("get_traffic_snapshot")
	var bot: Dictionary = {}
	var cart: Dictionary = {}
	for v: Dictionary in snap:
		if StringName(v.kind) == &"delivery_bot" and ((bot.is_empty()) or (v.pos as Vector3).distance_to(_focus) < (bot.pos as Vector3).distance_to(_focus)):
			bot = v
		if StringName(v.kind) == &"cart" and ((cart.is_empty()) or (v.pos as Vector3).distance_to(_focus) < (cart.pos as Vector3).distance_to(_focus)):
			cart = v
	if not bot.is_empty():
		var p: Vector3 = bot.pos
		var d: Vector3 = bot.dir
		_focus = p
		_cam.global_position = p + d * 3.2 + Vector3(-d.z, 0, d.x) * 1.6 + Vector3.UP * 1.3
		_cam.look_at(p + Vector3.UP * 0.3)
		await _frames(10)
		await _shot("traffic_delivery_bot")
	if not cart.is_empty():
		var p2: Vector3 = cart.pos
		var d2: Vector3 = cart.dir
		_focus = p2
		_cam.global_position = p2 + d2 * 5.0 + Vector3(-d2.z, 0, d2.x) * 3.0 + Vector3.UP * 1.8
		_cam.look_at(p2 + Vector3.UP * 0.6)
		await _frames(10)
		await _shot("traffic_maintenance_cart")


func _pick_focus() -> void:
	var best: float = INF
	for r: Dictionary in _loader.call("get_all_roads"):
		var hw: String = str(r.get("highway", ""))
		if not (hw == "primary" or hw == "tertiary"):
			continue
		var pts: PackedVector2Array = r.points
		for i: int in range(pts.size() - 1):
			var seg: Vector2 = pts[i + 1] - pts[i]
			if seg.length() < 60.0:
				continue
			var m: Vector2 = (pts[i] + pts[i + 1]) * 0.5
			var d: float = m.length()
			if d < best:
				best = d
				_focus = Vector3(m.x, 0, m.y)
				_road_dir = seg.normalized()
				_road_w = float(r.get("width_m", 10.0))
	print("FOCUS ", _focus, " dir ", _road_dir, " w ", _road_w)


func _place_cam_street_high() -> void:
	var d := Vector3(_road_dir.x, 0, _road_dir.y)
	var side := Vector3(-_road_dir.y, 0, _road_dir.x)
	_cam.global_position = _gh3(_focus - d * 30.0 + side * (_road_w * 0.5 + 6.0) + Vector3.UP * 9.0)
	_cam.look_at(_gh3(_focus + d * 25.0 + Vector3.UP * 0.5))


func _place_cam_street_eye() -> void:
	var d := Vector3(_road_dir.x, 0, _road_dir.y)
	var side := Vector3(-_road_dir.y, 0, _road_dir.x)
	_cam.global_position = _gh3(_focus - d * 12.0 + side * (_road_w * 0.5 + 2.5) + Vector3.UP * 1.7)
	_cam.look_at(_gh3(_focus + d * 20.0 + Vector3.UP * 1.2))


func _build_env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.5, 0.78)
	sm.sky_horizon_color = Color(0.72, 0.78, 0.86)
	sm.ground_horizon_color = Color(0.6, 0.62, 0.6)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_density = 0.0012
	env.fog_light_color = Color(0.7, 0.76, 0.85)
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	_world.add_child(sun)


func _build_ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(SCENE_R * 3, SCENE_R * 3)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.42, 0.22)
	gm.roughness = 1.0
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.material_override = gm
	g.position = _focus
	if _has_h:
		g.mesh = _height_mesh(Vector2(_focus.x, _focus.z), SCENE_R * 1.4, 4.0)
		g.position = Vector3.ZERO
	_world.add_child(g)
	var f2 := Vector2(_focus.x, _focus.z)
	# walkways (light concrete), roads (asphalt) with markings
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w: Dictionary in _loader.call("get_all_walkways"):
		var pts: PackedVector2Array = w.points
		if pts.is_empty() or pts[0].distance_to(f2) > SCENE_R:
			continue
		_strip(st, pts, float(w.get("width_m", 2.5)), 0.02, Color(0.62, 0.61, 0.58))
	for r: Dictionary in _loader.call("get_all_roads"):
		var pts2: PackedVector2Array = r.points
		if pts2.is_empty() or pts2[0].distance_to(f2) > SCENE_R + 300.0:
			continue
		var w2: float = float(r.get("width_m", 7.0))
		_strip(st, pts2, w2 + 3.2, 0.04, Color(0.55, 0.54, 0.52))   # curb/sidewalk band
	for r2: Dictionary in _loader.call("get_all_roads"):
		var pts3: PackedVector2Array = r2.points
		if pts3.is_empty() or pts3[0].distance_to(f2) > SCENE_R + 300.0:
			continue
		var w3: float = float(r2.get("width_m", 7.0))
		_strip(st, pts3, w3, 0.08, Color(0.16, 0.16, 0.17))
		var hw: String = str(r2.get("highway", ""))
		if hw != "service" and not bool(r2.get("oneway", false)) and w3 >= 6.0:
			_dashes(st, pts3, 0.11, Color(0.85, 0.7, 0.15), 0.0)
		if w3 >= 6.0:
			_dashes(st, pts3, 0.11, Color(0.82, 0.82, 0.8), w3 * 0.5 - 0.35, true)
			_dashes(st, pts3, 0.11, Color(0.82, 0.82, 0.8), -(w3 * 0.5 - 0.35), true)
	# buildings
	var bs := SurfaceTool.new()
	bs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: Array[Color] = [Color(0.62, 0.36, 0.28), Color(0.75, 0.7, 0.6), Color(0.55, 0.52, 0.5), Color(0.68, 0.5, 0.36)]
	var bi: int = 0
	for b: Dictionary in _loader.call("get_all_buildings"):
		var ring: PackedVector2Array = b.get("outer_ring", PackedVector2Array())
		if ring.size() < 3 or ring[0].distance_to(f2) > SCENE_R:
			continue
		bi += 1
		var base: float = INF
		for rp: Vector2 in ring:
			base = minf(base, _gh(rp))
		base -= 0.5
		var h: float = maxf(float(b.get("height_m", 8.0)), 5.0) + 0.5
		var c: Color = cols[bi % cols.size()]
		bs = _st_for(c)
		for i: int in range(ring.size()):
			var a: Vector2 = ring[i]
			var e: Vector2 = ring[(i + 1) % ring.size()]
			var v0 := Vector3(a.x, base, a.y)
			var v1 := Vector3(e.x, base, e.y)
			var v2 := v1 + Vector3.UP * h
			var v3 := v0 + Vector3.UP * h
			for v: Vector3 in [v0, v2, v1, v0, v3, v2]:
				bs.add_vertex(v)
		var tris: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
		bs = _st_for(c.darkened(0.25))
		for i2: int in range(0, tris.size(), 3):
			for j: int in [0, 2, 1]:
				var p: Vector2 = ring[tris[i2 + j]]
				bs.add_vertex(Vector3(p.x, base + h, p.y))
	_commit_all()


func _gh(xz: Vector2) -> float:
	return float(_loader.call("get_ground_height", xz)) if _has_h else 0.0


func _gh3(p: Vector3) -> Vector3:
	return Vector3(p.x, p.y + _gh(Vector2(p.x, p.z)), p.z)


func _strip(_st0: SurfaceTool, pts: PackedVector2Array, w: float, y: float, c: Color) -> void:
	var st: SurfaceTool = _st_for(c)
	var hw: float = w * 0.5
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var d: Vector2 = (b - a).normalized()
		var n := Vector2(-d.y, d.x) * hw
		var q: Array[Vector3] = [Vector3(a.x + n.x, y, a.y + n.y), Vector3(b.x + n.x, y, b.y + n.y),
			Vector3(b.x - n.x, y, b.y - n.y), Vector3(a.x - n.x, y, a.y - n.y)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(_gh3(q[k]))
	for p: Vector2 in pts:   # round joins
		var yy: float = y + _gh(p)
		for k2: int in range(10):
			var a0: float = TAU * k2 / 10.0
			var a1: float = TAU * (k2 + 1) / 10.0
			st.add_vertex(Vector3(p.x, yy, p.y))
			st.add_vertex(Vector3(p.x + cos(a0) * hw, yy, p.y + sin(a0) * hw))
			st.add_vertex(Vector3(p.x + cos(a1) * hw, yy, p.y + sin(a1) * hw))


func _dashes(_st0: SurfaceTool, pts: PackedVector2Array, y: float, c: Color, off: float, solid: bool = false) -> void:
	var st: SurfaceTool = _st_for(c)
	var hw: float = 0.07
	for i: int in range(pts.size() - 1):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var L: float = a.distance_to(b)
		var d: Vector2 = (b - a) / maxf(L, 0.001)
		var n := Vector2(-d.y, d.x)
		var s: float = 1.0
		while s < L - 1.0:
			var e: float = minf(L - 1.0, s + (L if solid else 3.0))
			var p0: Vector2 = a + d * s + n * off
			var p1: Vector2 = a + d * e + n * off
			var q: Array[Vector3] = [Vector3(p0.x + n.x * hw, y, p0.y + n.y * hw), Vector3(p1.x + n.x * hw, y, p1.y + n.y * hw),
				Vector3(p1.x - n.x * hw, y, p1.y - n.y * hw), Vector3(p0.x - n.x * hw, y, p0.y - n.y * hw)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(_gh3(q[k]))
			s = e + (0.0 if solid else 6.0)
			if solid:
				break


func _height_mesh(c: Vector2, half: float, cell: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.3, 0.42, 0.22))
	var n: int = int(half * 2.0 / cell)
	for i: int in range(n):
		for j: int in range(n):
			var x0: float = c.x - half + i * cell
			var z0: float = c.y - half + j * cell
			var q: Array[Vector3] = []
			for o: Vector2 in [Vector2(0, 0), Vector2(cell, 0), Vector2(cell, cell), Vector2(0, cell)]:
				q.append(Vector3(x0 + o.x, _gh(Vector2(x0 + o.x, z0 + o.y)) - 0.03, z0 + o.y))
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.add_vertex(q[k])
	st.generate_normals()
	return st.commit()


func _st_for(c: Color) -> SurfaceTool:
	var key: String = c.to_html(false)
	if not _sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[key] = [st, c]
	return _sts[key][0]


func _commit_all() -> void:
	for key: String in _sts.keys():
		var st: SurfaceTool = _sts[key][0]
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = _sts[key][1]
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.material_override = m
		_world.add_child(mi)
	_sts.clear()
