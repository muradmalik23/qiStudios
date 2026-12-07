extends SceneTree
## landmarks-c preview: builds one landmark on a TerrainData patch and captures views.
## Run (Vulkan, hold .tools\capture.lock):
##   Godot --path . --rendering-driver vulkan --resolution 1600x900 -s res://tests/pve/map/landmark_preview_c.gd -- --which=ross
## --which = ross | mackey | walc ; --views = comma list (default all for that landmark) ; --tag = out subdir name
## Output: build/captures/map/landmarks/<tag>_<view>.png

const TERRAIN := "res://procgen/terrain/TerrainData.gd"

var _which := "ross"
var _tag := ""
var _only: PackedStringArray = []
var _root: Node3D
var _cam: Camera3D

# name -> [eye(x,y_abs,z), target(x,y_abs,z), fov]  (y relative to ground at eye/target xz added at runtime)
func _views() -> Dictionary:
	match _which:
		"ross":
			return {
				"aerial_n": [Vector3(-330, 150, -1010), Vector3(-370, 0, -790), 50.0],  # like ross_ade_2 (looking S)
				"east_stands": [Vector3(-300, 30, -790), Vector3(-430, 25, -805), 70.0],  # like ross_ade_1 (looking W at tower)
			"south_end": [Vector3(-370, 26, -800), Vector3(-347, 16, -714), 60.0],  # from midfield looking at the board end
				"field": [Vector3(-366, 1.7, -780), Vector3(-385, 12, -850), 75.0],
				"outside_ne": [Vector3(-250, 2.0, -900), Vector3(-350, 10, -830), 65.0],
				"south_board": [Vector3(-340, 2.0, -660), Vector3(-360, 10, -760), 65.0],
				"far_se": [Vector3(-100, 60, -500), Vector3(-370, 10, -800), 45.0],
			}
		"mackey":
			return {
				"aerial_sw": [Vector3(-290, 110, -560), Vector3(-160, 0, -700), 55.0],
				"sw_entrance": [Vector3(-250, 2.0, -610), Vector3(-185, 8, -660), 70.0],  # like mackey_arena_2
				"ne_wing": [Vector3(-80, 2.0, -640), Vector3(-140, 9, -700), 70.0],  # like mackey_arena_1 (Northwestern Ave)
				"east_wing_s": [Vector3(-90, 3.0, -850), Vector3(-140, 8, -760), 65.0],
				"far_e": [Vector3(80, 50, -650), Vector3(-170, 10, -700), 45.0],
				"se_corner": [Vector3(-75, 1.7, -575), Vector3(-130, 7, -650), 60.0],  # photo 1 angle (SE corner, sign + lobby)
			}
		"slayter":
			return {
				"front": [Vector3(-752, 1.7, -541), Vector3(-719, 6, -509), 65.0],  # like slayter_1 (from the hill)
				"front_l": [Vector3(-735, 1.7, -552), Vector3(-719, 7, -509), 65.0],
				"aerial": [Vector3(-800, 60, -600), Vector3(-719, 0, -509), 50.0],
				"back_ne": [Vector3(-690, 2.0, -460), Vector3(-719, 8, -509), 65.0],
			}
		"airport":
			return {
				"aerial": [Vector3(-1380, 40, 1160), Vector3(-1432, 4, 1226), 60.0],
				"apron": [Vector3(-1432, 1.7, 1300), Vector3(-1432, 8, 1226), 65.0],
			}
		"krannert":
			return {
				"north": [Vector3(262, 1.7, 322), Vector3(268, 15, 392), 65.0],  # like krannert_1 (from State St)
				"south": [Vector3(282, 1.7, 470), Vector3(268, 14, 400), 65.0],
				"aerial": [Vector3(200, 70, 320), Vector3(268, 10, 400), 50.0],
				"east": [Vector3(345, 1.7, 380), Vector3(290, 12, 395), 65.0],
			}
		"arch":
			return {
				"approach": [Vector3(-226, 1.7, -455), Vector3(-211, 4, -437), 60.0],
				"south": [Vector3(-195, 1.7, -418), Vector3(-211, 4, -437), 60.0],
				"aerial": [Vector3(-250, 40, -480), Vector3(-211, 0, -437), 50.0],
			}
		_:
			return {
				"aerial_sw": [Vector3(-20, 90, 110), Vector3(70, 0, -10), 55.0],
				"west_portal": [Vector3(15, 1.7, 5), Vector3(45, 5, 2), 70.0],
				"sw_glass": [Vector3(30, 2.0, 60), Vector3(60, 8, 20), 70.0],
				"ne": [Vector3(140, 20, -100), Vector3(70, 5, -10), 55.0],
			}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--which="):
			_which = a.substr(8)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--views="):
			_only = a.substr(8).split(",", false)
	if _tag == "":
		_tag = _which
	_run.call_deferred()


func _gy(x: float, z: float) -> float:
	var T = load(TERRAIN)
	if T == null:
		return 0.0
	return float(T.height_at(x, z))


func _run() -> void:
	_root = Node3D.new()
	get_root().add_child(_root)
	var T = load(TERRAIN)
	if T and T.has_method("ensure_loaded"):
		T.ensure_loaded()
	var path := ""
	var bid := ""
	var c := Vector2.ZERO
	match _which:
		"ross":
			path = "res://procgen/RossAdeBuilder.gd"; bid = "relation/8706157"; c = Vector2(-370, -800)
		"mackey":
			path = "res://procgen/MackeyArenaBuilder.gd"; bid = "way/74144839"; c = Vector2(-160, -710)
		"slayter":
			path = "res://procgen/SlayterBuilder.gd"; bid = "way/283275010"; c = Vector2(-719, -509)
		"airport":
			path = "res://procgen/AirportTerminalBuilder.gd"; bid = "way/301915050"; c = Vector2(-1432, 1226)
		"krannert":
			path = "res://procgen/KrannertBuilder.gd"; bid = "way/117396623"; c = Vector2(268, 400)
		"arch":
			path = "res://procgen/GatewayArchBuilder.gd"; bid = "extra/gateway_arch"; c = Vector2(-211, -437)
		_:
			path = "res://procgen/WalcBuilder.gd"; bid = "way/508846031"; c = Vector2(70, -10)
	var B = load(path)
	var t0 := Time.get_ticks_msec()
	var node: Node3D = B.build({"id": bid, "osm_id": bid, "code": "WALC", "pos": Vector3(c.x, 0, c.y)})
	print("[preview_c] build ms=", Time.get_ticks_msec() - t0)
	_root.add_child(node)
	for k in node.get_meta_list():
		print("[preview_c] meta ", k, " = ", node.get_meta(k))
	print("[preview_c] tris(counted)=", _count_tris(node))
	_add_terrain(c, 360.0)
	_add_env()
	_cam = Camera3D.new()
	_cam.far = 6000.0
	_cam.near = 0.1
	_root.add_child(_cam)
	_cam.current = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/captures/map/landmarks"))
	var views := _views()
	for vn in views.keys():
		if _only.size() > 0 and not _only.has(vn):
			continue
		var v: Array = views[vn]
		var e: Vector3 = v[0]
		var tg: Vector3 = v[1]
		e.y += _gy(e.x, e.z)
		tg.y += _gy(tg.x, tg.z)
		_cam.fov = v[2]
		_cam.global_position = e
		_cam.look_at(tg, Vector3.UP)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_texture().get_image()
		var out := "res://build/captures/map/landmarks/%s_%s.png" % [_tag, vn]
		img.save_png(ProjectSettings.globalize_path(out))
		print("[preview_c] saved ", out)
	quit(0)


func _count_tris(n: Node) -> int:
	var t := 0
	if n is MeshInstance3D and n.mesh:
		for s in n.mesh.get_surface_count():
			var arr = n.mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			if idx != null and idx.size() > 0:
				t += idx.size() / 3
			else:
				t += arr[Mesh.ARRAY_VERTEX].size() / 3
	for ch in n.get_children():
		t += _count_tris(ch)
	return t


func _add_terrain(c: Vector2, half: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 4.0
	var n := int(half * 2.0 / step)
	for j in n:
		for i in n:
			var x0 := c.x - half + i * step
			var z0 := c.y - half + j * step
			var p := [Vector3(x0, 0, z0), Vector3(x0 + step, 0, z0), Vector3(x0 + step, 0, z0 + step), Vector3(x0, 0, z0 + step)]
			for k in 4:
				p[k].y = _gy(p[k].x, p[k].z) - 0.08
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(Vector3.UP)
				st.add_vertex(p[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.33, 0.42, 0.22)
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	_root.add_child(mi)


func _add_env() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -140, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 900.0
	sun.light_energy = 1.25
	_root.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	we.environment = env
	_root.add_child(we)
