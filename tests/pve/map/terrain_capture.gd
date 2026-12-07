extends SceneTree
## Standalone terrain capture (terrain worker) — terrain only, no world. Vulkan run (NOT headless), hold
## .tools\capture.lock (see tests/pve/map/terrain_capture.ps1).
##   Godot --audio-driver Dummy --path . --resolution 1600x900 -s res://tests/pve/map/terrain_capture.gd -- --out=build/captures/map/terrain_solo [--night]

const TerrainData := preload("res://procgen/terrain/TerrainData.gd")
const Streamer := preload("res://procgen/terrain/TerrainStreamer.gd")

var _out := "build/captures/map/terrain_solo"
var _night := false
var _cam: Camera3D
var _root: Node3D

# name, eye (y = metres above ground), target (y above ground)
var VIEWS := [
	["t01_aerial_whole_campus", Vector3(-300, 1500, 2300), Vector3(-550, 0, -100)],
	["t02_slayter_hill", Vector3(-560, 25, -380), Vector3(-760, 8, -620)],
	["t03_wabash_slope_east", Vector3(850, 60, 150), Vector3(1450, -5, 250)],
	["t04_map_edge_east_outward", Vector3(1500, 120, 300), Vector3(4000, -60, 300)],
	["t05_map_edge_west_outward", Vector3(-2600, 150, 0), Vector3(-6000, -60, 0)],
	["t06_ground_bell_tower", Vector3(0, 1.7, 42), Vector3(0, 3, -60)],
	["t07_topdown_core", Vector3(0, 900, 100), Vector3(0, 0, 99)],
	["t08_ground_slayter_up", Vector3(-700, 1.7, -440), Vector3(-760, 12, -640)],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--night":
			_night = true
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out) if not _out.contains(":") else _out)
	_root = Node3D.new()
	_root.name = "CampusGround"
	get_root().add_child(_root)
	var body := StaticBody3D.new()
	body.name = "CampusApronStaticBody"
	_root.add_child(body)
	_setup_env()
	_cam = Camera3D.new()
	_cam.far = 40000.0
	_cam.near = 0.1
	_cam.fov = 60.0
	get_root().add_child(_cam)
	_cam.current = true
	var t0 := Time.get_ticks_msec()
	var terrain: Node3D = Streamer.build(_root)
	_root.add_child(terrain)
	terrain.call("set_capture_camera", _cam)
	print("terrain build ms ", Time.get_ticks_msec() - t0)
	for v in VIEWS:
		var eye: Vector3 = v[1]
		var tgt: Vector3 = v[2]
		eye.y += TerrainData.height_at(eye.x, eye.z)
		tgt.y += TerrainData.height_at(tgt.x, tgt.z)
		_cam.global_position = eye
		if absf((tgt - eye).normalized().y) > 0.99:
			_cam.look_at_from_position(eye, tgt, Vector3(0, 0, -1))
		else:
			_cam.look_at_from_position(eye, tgt, Vector3.UP)
		Streamer.prime(_root, eye)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := get_root().get_texture().get_image()
		var path := _out.path_join(str(v[0]) + ("_night" if _night else "") + ".png")
		img.save_png(path)
		print("saved ", path, " stats ", terrain.call("get_stats"))
	quit(0)


func _setup_env() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	if _night:
		psm.sky_top_color = Color(0.02, 0.03, 0.07)
		psm.sky_horizon_color = Color(0.08, 0.1, 0.16)
		psm.ground_horizon_color = Color(0.06, 0.07, 0.1)
		psm.ground_bottom_color = Color(0.01, 0.01, 0.02)
		psm.sky_energy_multiplier = 0.4
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.26, 0.32, 0.42) if _night else Color(0.62, 0.68, 0.76)
	env.fog_density = 0.00035
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.3
	env.ssao_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1500.0
	if _night:
		sun.light_color = Color(0.55, 0.62, 0.85)
		sun.light_energy = 0.12
		sun.rotation_degrees = Vector3(-35, 40, 0)
	else:
		sun.light_energy = 1.3
		sun.rotation_degrees = Vector3(-55, -35, 0)
	get_root().add_child(sun)
