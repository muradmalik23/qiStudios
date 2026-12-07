extends SceneTree
## landmarks-b preview: builds one landmark (Hovde / PMU / Elliott / Armstrong) on real
## DEM terrain in an isolated scene, renders photo-matched views to
## build/captures/map/landmarks/<which>_<view>.png and prints PASS/FAIL budget checks.
## Usage: godot --path . -s res://tests/pve/map/landmark_preview_b.gd -- --which=hovde [--views=a,b] [--nocapture]

const OUT_DIR := "res://build/captures/map/landmarks/"
const TERRAIN := "res://procgen/terrain/TerrainData.gd"
const OSM_JSON := "res://data/purdue/campus_osm.json"
const HKP := preload("res://procgen/HovdeHallBuilder.gd")

const SITES := {
	"hovde": {"builder": "res://procgen/HovdeHallBuilder.gd", "ids": ["way/75498146"], "c": Vector2(-30.2, -106.8)},
	"pmu": {"builder": "res://procgen/PmuBuilder.gd", "ids": ["way/117146490", "way/117146483"], "c": Vector2(250.0, 240.0)},
	"elliott": {"builder": "res://procgen/ElliottHallBuilder.gd", "ids": ["way/74151922"], "c": Vector2(-78.0, -65.4)},
	"armstrong": {"builder": "res://procgen/ArmstrongHallBuilder.gd", "ids": ["way/117146481"], "c": Vector2(-99.6, -404.2)},
}

# view: [cam_pos(x, y_above_ground, z), target(x, y_above_ground, z), fov]
const VIEWS := {
	"hovde": {
		"front": [Vector3(19.0, 1.7, -147.4), Vector3(-26.0, 8.5, -110.0), 50.0],
		"oblique": [Vector3(30.0, 1.7, -125.0), Vector3(-30.0, 7.0, -106.0), 55.0],
		"portico": [Vector3(-2.0, 1.7, -132.0), Vector3(-24.0, 9.0, -114.0), 55.0],
		"rear": [Vector3(-75.0, 1.7, -60.0), Vector3(-30.0, 8.0, -106.0), 55.0],
		"aerial": [Vector3(40.0, 70.0, -170.0), Vector3(-30.0, 5.0, -106.0), 50.0],
		"lmbfront": [Vector3(10.0, 1.7, -140.0), Vector3(-50.0, 10.0, -91.0), 60.0],
		"lmbport": [Vector3(-46.0, 1.7, -162.0), Vector3(-46.0, 9.0, -112.0), 60.0],
		"steps": [Vector3(-12.0, 1.7, -112.0), Vector3(-22.0, 3.0, -103.0), 60.0],
	},
	"pmu": {
		"west": [Vector3(140.0, 1.7, 239.0), Vector3(205.0, 15.0, 239.0), 55.0],
		"tower": [Vector3(165.0, 1.7, 222.0), Vector3(206.0, 18.0, 238.0), 55.0],
		"entrance": [Vector3(178.0, 1.7, 239.3), Vector3(198.0, 6.0, 239.3), 55.0],
		"south": [Vector3(250.0, 1.7, 345.0), Vector3(250.0, 10.0, 285.0), 60.0],
		"aerial": [Vector3(130.0, 110.0, 340.0), Vector3(245.0, 5.0, 240.0), 50.0],
	},
	"elliott": {
		"front": [Vector3(-6.9, 1.7, -123.7), Vector3(-45.5, 10.0, -92.0), 55.0],
		"oblique": [Vector3(-10.0, 1.7, -75.0), Vector3(-55.0, 10.0, -85.0), 60.0],
		"rear": [Vector3(-150.0, 1.7, -10.0), Vector3(-90.0, 12.0, -55.0), 55.0],
		"aerial": [Vector3(0.0, 90.0, -150.0), Vector3(-78.0, 5.0, -65.0), 50.0],
	},
	"armstrong": {
		"corner": [Vector3(-34.0, 1.7, -470.0), Vector3(-18.0, 14.0, -430.0), 60.0],
		"street": [Vector3(-48.0, 1.7, -462.0), Vector3(-16.0, 11.0, -428.0), 60.0],
		"statue": [Vector3(-22.0, 1.7, -447.0), Vector3(-25.5, 2.0, -433.0), 55.0],
		"east": [Vector3(30.0, 1.7, -445.0), Vector3(-6.0, 12.0, -415.0), 60.0],
		"aerial": [Vector3(60.0, 100.0, -520.0), Vector3(-70.0, 5.0, -410.0), 50.0],
	},
}

var _which := "hovde"
var _views: PackedStringArray = []
var _capture := true
var _td: Script = null

func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--which="):
			_which = a.substr(8)
		elif a.begins_with("--views="):
			_views = a.substr(8).split(",", false)
		elif a == "--nocapture":
			_capture = false
	_run.call_deferred()

func _gy(x: float, z: float) -> float:
	if _td != null:
		return float(_td.call(&"height_at", x, z))
	return 0.0

func _find_bldgs(ids: Array) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(OSM_JSON):
		return out
	var txt := FileAccess.get_file_as_string(OSM_JSON)
	var data: Variant = JSON.parse_string(txt)
	if data == null:
		return out
	var list: Array = []
	if data is Dictionary:
		list = (data as Dictionary).get("buildings", [])
	elif data is Array:
		list = data
	for b: Variant in list:
		if b is Dictionary and ids.has(str((b as Dictionary).get("id", ""))):
			out.append(b)
	return out

func _count_tris(n: Node) -> int:
	var t := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			if idx != null and (idx as PackedInt32Array).size() > 0:
				t += (idx as PackedInt32Array).size() / 3
			else:
				t += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for c in n.get_children():
		t += _count_tris(c)
	return t

func _count_type(n: Node, cls: String) -> int:
	var k := 1 if n.is_class(cls) else 0
	for c in n.get_children():
		k += _count_type(c, cls)
	return k

func _terrain_mesh(c: Vector2, half: float, step: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(half * 2.0 / step)
	var hs: PackedFloat32Array = []
	for j in n + 1:
		for i in n + 1:
			hs.append(_gy(c.x - half + i * step, c.y - half + j * step))
	for j in n:
		for i in n:
			var x0 := c.x - half + i * step
			var z0 := c.y - half + j * step
			var a := Vector3(x0, hs[j * (n + 1) + i], z0)
			var b := Vector3(x0 + step, hs[j * (n + 1) + i + 1], z0)
			var d := Vector3(x0, hs[(j + 1) * (n + 1) + i], z0 + step)
			var e := Vector3(x0 + step, hs[(j + 1) * (n + 1) + i + 1], z0 + step)
			for v: Vector3 in [a, b, e, a, e, d]:
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.30, 0.42, 0.20)
	m.roughness = 0.95
	mi.material_override = m
	return mi

func _run() -> void:
	if not SITES.has(_which):
		push_error("unknown --which=" + _which)
		quit(2)
		return
	var site: Dictionary = SITES[_which]
	if ResourceLoader.exists(TERRAIN):
		_td = load(TERRAIN)
		if not bool(_td.call(&"ensure_loaded")):
			_td = null
	print("[preview_b] terrain=", _td != null)
	var builder: Script = load(site["builder"])
	var bldgs := _find_bldgs(site["ids"])
	print("[preview_b] osm bldgs found: ", bldgs.size())
	var world := Node3D.new()
	root.add_child(world)
	var t0 := Time.get_ticks_msec()
	var built: Array[Node3D] = []
	if bldgs.is_empty():
		for id: String in site["ids"]:
			var n: Node3D = builder.call(&"build", {"id": id})
			if n != null:
				built.append(n)
	else:
		for b: Dictionary in bldgs:
			var n2: Node3D = builder.call(&"build", b)
			if n2 != null:
				built.append(n2)
	var tris := 0
	var bodies := 0
	var lights := 0
	for n3 in built:
		world.add_child(n3)
		tris += _count_tris(n3)
		bodies += _count_type(n3, "StaticBody3D")
		lights += _count_type(n3, "OmniLight3D")
	var ms := Time.get_ticks_msec() - t0
	var ok := tris <= 60000 * built.size() and bodies > 0 and lights <= 2 and built.size() > 0
	print("[preview_b] which=%s roots=%d tris=%d bodies=%d omni=%d build_ms=%d -> %s" % [_which, built.size(), tris, bodies, lights, ms, "PASS" if ok else "FAIL"])
	for n4 in built:
		for k in n4.get_meta_list():
			print("[preview_b] meta ", n4.name, ".", k, " = ", n4.get_meta(k))
	# ---- cache timing: warm duplicate, then threaded prewarm path ----
	var src: Array = bldgs if not bldgs.is_empty() else (site["ids"] as Array).map(func(i): return {"id": i})
	var tw := Time.get_ticks_usec()
	var dup_tris := 0
	for b2 in src:
		var d: Node3D = builder.call(&"build", b2)
		if d != null:
			dup_tris += _count_tris(d)
			d.free()
	print("[preview_b] cached_build_us=%d tris=%d" % [Time.get_ticks_usec() - tw, dup_tris])
	if true:
		HKP.Kit.clear_build_cache()
		var tp := Time.get_ticks_usec()
		builder.call(&"prewarm_async")
		var t_queue := Time.get_ticks_usec() - tp
		var tw0 := Time.get_ticks_msec()
		while not bool(builder.call(&"is_prewarm_done")) and Time.get_ticks_msec() - tw0 < 10000:
			OS.delay_msec(5)
		print("[preview_b] prewarm_async worker_wall_ms=%d" % (Time.get_ticks_msec() - tw0))
		var tm := Time.get_ticks_usec()
		var pw_tris := 0
		for b4 in src:
			var d2: Node3D = builder.call(&"build", b4)
			if d2 != null:
				pw_tris += _count_tris(d2)
				d2.free()
		print("[preview_b] prewarm_queue_us=%d post_prewarm_build_us=%d tris=%d" % [t_queue, Time.get_ticks_usec() - tm, pw_tris])
	if not _capture or DisplayServer.get_name() == "headless":
		quit(0 if ok else 1)
		return
	var c: Vector2 = site["c"]
	world.add_child(_terrain_mesh(c, 170.0, 2.5))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -150.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.90)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	world.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.32, 0.52, 0.85)
	psm.sky_horizon_color = Color(0.72, 0.80, 0.90)
	psm.ground_horizon_color = Color(0.6, 0.62, 0.6)
	psm.ground_bottom_color = Color(0.36, 0.40, 0.30)
	sky.sky_material = psm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var cam := Camera3D.new()
	cam.far = 2000.0
	world.add_child(cam)
	cam.make_current()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var views: Dictionary = VIEWS[_which]
	var names: Array = views.keys() if _views.is_empty() else Array(_views)
	for vn: String in names:
		if not views.has(vn):
			continue
		var v: Array = views[vn]
		var p: Vector3 = v[0]
		var tg: Vector3 = v[1]
		p.y += _gy(p.x, p.z)
		tg.y += _gy(tg.x, tg.z)
		cam.fov = float(v[2])
		cam.global_position = p
		cam.look_at(tg, Vector3.UP)
		for _f in 12:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var path := OUT_DIR + "%s_%s.png" % [_which, vn]
		img.save_png(path)
		print("[preview_b] saved ", ProjectSettings.globalize_path(path))
	quit(0 if ok else 1)
