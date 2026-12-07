extends SceneTree
## landmarks-a preview + sanity test.
## Builds every landmarks-a builder at its real world position on a TerrainData-sampled ground
## patch, prints tri / light / collision checks (PASS/FAIL), and (when not headless) saves
## screenshots from photo-matched cameras to build/captures/map/landmarks/.
## Usage: Godot --audio-driver Dummy --path . -s res://tests/pve/map/landmark_preview_a.gd [-- only=bell,eng night]

const TerrainData := preload("res://procgen/terrain/TerrainData.gd")
const OUT_DIR := "res://build/captures/map/landmarks/"

const SITES := [
	{"key": "bell", "path": "res://procgen/BellTowerBuilder.gd",
		"bldg": {"id": "way/301837711", "name": "Purdue Bell Tower",
			"footprint_xz": [[3.81, 0.26], [-0.26, 3.8], [-3.81, -0.26], [0.26, -3.8]], "height_m": 48.8},
		"centre": Vector2(0, 0), "patch": 70.0},
	{"key": "eng", "path": "res://procgen/EngineeringFountainBuilder.gd",
		"bldg": {"id": "engineering_fountain", "name": "Engineering Fountain", "pos": Vector3(23.40, 0, -151.36)},
		"centre": Vector2(23.4, -151.36), "patch": 70.0},
	{"key": "loeb", "path": "res://procgen/LoebFountainBuilder.gd",
		"bldg": {"id": "loeb_fountain", "name": "Loeb Fountain", "pos": Vector3(-150.16, 0, 252.41)},
		"centre": Vector2(-150.16, 252.41), "patch": 50.0},
	{"key": "p", "path": "res://procgen/UnfinishedPBuilder.gd",
		"bldg": {"id": "unfinished_block_p", "name": "Unfinished Block P", "pos": Vector3(80.0, 0, 177.0)},
		"centre": Vector2(80, 177), "patch": 30.0},
	{"key": "jp", "path": "res://procgen/JohnPurdueStatueBuilder.gd",
		"bldg": {"id": "john_purdue_statue", "name": "John Purdue Statue", "pos": Vector3(-49.0, 0, 239.0)},
		"centre": Vector2(-49, 239), "patch": 30.0},
	{"key": "jpf", "path": "res://procgen/JohnPurdueStatueBuilder.gd",
		"bldg": {"id": "john_purdue_memorial_fountain", "name": "John Purdue Memorial Fountain", "pos": Vector3(-53.6, 0, 222.67)},
		"centre": Vector2(-53.6, 222.67), "patch": 30.0},
]

# camera views: [name, site key, eye offset (from site centre, y above ground), target offset, fov]
const VIEWS := [
	["bell_plaza_up", "bell", Vector3(-14, 1.7, 22), Vector3(0, 24, 0), 62.0],
	["bell_mid", "bell", Vector3(-40, 8, 55), Vector3(0, 24, 0), 50.0],
	["bell_belfry_close", "bell", Vector3(-9, 30, 12), Vector3(0, 40, 0), 55.0],
	["eng_from_north", "eng", Vector3(4, 2.0, -34), Vector3(0, 4.5, 0), 55.0],
	["eng_from_ne_high", "eng", Vector3(22, 14, -30), Vector3(0, 3, 0), 55.0],
	["eng_from_south", "eng", Vector3(-3, 1.8, 30), Vector3(0, 4.5, 0), 55.0],
	["eng_close_basin", "eng", Vector3(9, 3.0, -9), Vector3(0, 1.2, 0), 60.0],
	["loeb_view", "loeb", Vector3(-4, 3.0, 17), Vector3(0, 1.0, 0), 58.0],
	["loeb_high", "loeb", Vector3(10, 12, 14), Vector3(0, 0, 0), 55.0],
	["p_view", "p", Vector3(-3.5, 1.7, 5.5), Vector3(0, 1.3, 0), 50.0],
	["p_side", "p", Vector3(5.0, 1.9, 2.0), Vector3(0, 1.3, 0), 50.0],
	["jp_view", "jp", Vector3(0.5, 1.7, 7.0), Vector3(0, 2.4, 0), 50.0],
	["jpf_view", "jpf", Vector3(5, 2.6, 6), Vector3(0, 0.4, 0), 55.0],
]

var _fails := 0
var _env: Environment
var _sun: DirectionalLight3D
var _cam: Camera3D
var _sites_built := {}


func _initialize() -> void:
	call_deferred("_run")


func _arg(key: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
		if a == key:
			return "1"
	return ""


func _check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		_fails += 1


func _count_tris(n: Node) -> int:
	var t := 0
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m: Mesh = (n as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.size() > 0:
				t += idx.size() / 3
			else:
				t += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for c in n.get_children():
		t += _count_tris(c)
	return t


func _count_type(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _count_type(ch, cls)
	return c


func _ground_patch(cx: float, cz: float, size: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(size)
	var h0 := -size * 0.5
	for j in n:
		for i in n:
			var pts: Array[Vector3] = []
			for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := cx + h0 + (i + d.x) * size / n
				var z := cz + h0 + (j + d.y) * size / n
				pts.append(Vector3(x, TerrainData.height_at(x, z) - 0.04, z))
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				for k: int in [tri[0], tri[1], tri[2]]:
					st.set_normal(Vector3.UP)
					st.add_vertex(pts[k])
	var mi := MeshInstance3D.new()
	mi.name = "GroundPatch"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.34, 0.42, 0.24)
	m.roughness = 0.95
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


func _run() -> void:
	TerrainData.ensure_loaded()
	var only := _arg("only")
	var night := _arg("night") != ""
	var root3d := Node3D.new()
	root3d.name = "PreviewRoot"
	get_root().add_child(root3d)

	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	if night:
		psm.sky_top_color = Color(0.01, 0.015, 0.04)
		psm.sky_horizon_color = Color(0.05, 0.05, 0.08)
		psm.ground_horizon_color = Color(0.03, 0.03, 0.04)
		psm.ground_bottom_color = Color(0.01, 0.01, 0.01)
		psm.sky_energy_multiplier = 0.4
	sky.sky_material = psm
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.25 if night else 1.0
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.glow_enabled = true
	_env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = _env
	root3d.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-38, 140, 0)
	_sun.light_energy = 0.05 if night else 1.25
	_sun.light_color = Color(0.6, 0.7, 1.0) if night else Color(1.0, 0.96, 0.88)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 220.0
	root3d.add_child(_sun)
	if night:
		RenderingServer.global_shader_parameter_set("global_rain_wetness", 0.0)

	for site: Dictionary in SITES:
		if only != "" and not (site.key in only.split(",")):
			continue
		if not ResourceLoader.exists(site.path):
			_check(false, "%s builder missing (%s)" % [site.key, site.path])
			continue
		var scr: Script = load(site.path)
		if scr == null or not scr.can_instantiate():
			_check(false, "%s builder failed to load" % site.key)
			continue
		var t0 := Time.get_ticks_msec()
		var node: Node3D = scr.call("build", (site.bldg as Dictionary).duplicate(true))
		var ms := Time.get_ticks_msec() - t0
		if node == null:
			_check(false, "%s build() returned null" % site.key)
			continue
		root3d.add_child(node)
		var c: Vector2 = site.centre
		root3d.add_child(_ground_patch(c.x, c.y, site.patch))
		_sites_built[site.key] = node
		var tris := _count_tris(node)
		var omnis := _count_type(node, "OmniLight3D") + _count_type(node, "SpotLight3D")
		var bodies := _count_type(node, "StaticBody3D")
		var shapes := _count_type(node, "CollisionShape3D")
		print("INFO %s tris=%d omni=%d bodies=%d shapes=%d build_ms=%d" % [site.key, tris, omnis, bodies, shapes, ms])
		_check(tris > 500 and tris <= 60000, "%s tri budget (%d)" % [site.key, tris])
		_check(omnis <= 2, "%s <=2 lights (%d)" % [site.key, omnis])
		_check(bodies >= 1 and shapes >= 1, "%s has collision" % site.key)
		if site.key == "bell":
			var top: float = node.get_meta("finial_top_y", 0.0)
			print("INFO bell finial_top_y=%.2f ground=%.2f" % [top, TerrainData.height_at(0, 0)])
			_check(node.name == "BellTowerHero", "bell root named BellTowerHero")
			_check(node.find_child("PanopticonEyeGlowLight", true, false) != null, "bell has PanopticonEyeGlowLight")
		if site.key == "eng":
			_check(node.find_child("Socket_CryoFogCenter", true, false) != null, "eng has Socket_CryoFogCenter")

	# legacy (TitleScreen) path
	if only == "" or "legacy" in only.split(","):
		var bt: Script = load("res://procgen/BellTowerBuilder.gd")
		var legacy: Node3D = bt.call("build")
		_check(legacy.get_node_or_null("Socket_PanopticonEye/Socket_VolumetricBeam/VolumetricBeamMesh") != null, "legacy beam socket path")
		_check(legacy.find_child("BossPlazaSurface*", true, false) != null, "legacy plaza surface")
		legacy.free()

	var headless := DisplayServer.get_name() == "headless"
	if headless or _arg("nocap") != "":
		print("RESULT %s (%d fails)" % ["PASS" if _fails == 0 else "FAIL", _fails])
		quit(1 if _fails > 0 else 0)
		return

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_cam = Camera3D.new()
	_cam.far = 2000.0
	root3d.add_child(_cam)
	_cam.make_current()
	var suffix := "_night" if night else ""
	for v: Array in VIEWS:
		var key: String = v[1]
		if not _sites_built.has(key):
			continue
		var only_view := _arg("views")
		if only_view != "" and not (v[0] in only_view.split(",")):
			continue
		var site_c := Vector2.ZERO
		for s: Dictionary in SITES:
			if s.key == key:
				site_c = s.centre
		var eo: Vector3 = v[2]
		var to: Vector3 = v[3]
		var ex := site_c.x + eo.x
		var ez := site_c.y + eo.z
		var eye := Vector3(ex, TerrainData.height_at(ex, ez) + eo.y, ez)
		var tg := Vector3(site_c.x + to.x, TerrainData.height_at(site_c.x, site_c.y) + to.y, site_c.y + to.z)
		_cam.fov = v[4]
		_cam.look_at_from_position(eye, tg, Vector3.UP)
		for f in 14:
			await process_frame
		var img := get_root().get_texture().get_image()
		var p: String = OUT_DIR + "a_" + str(v[0]) + suffix + ".png"
		img.save_png(ProjectSettings.globalize_path(p))
		print("SHOT " + ProjectSettings.globalize_path(p))
	print("RESULT %s (%d fails)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(1 if _fails > 0 else 0)
