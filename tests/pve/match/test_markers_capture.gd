extends SceneTree
## Visual capture (Vulkan, NOT headless): every marker kind + the AURELIUS Eye. Saves PNGs to build/logs/match/.
## Godot --audio-driver Dummy --path . -s res://tests/pve/match/test_markers_capture.gd

const MatchMarker3D := preload("res://gameplay/match/MatchMarker3D.gd")
const EyeScript := preload("res://world/PanopticonEyeController.gd")

var _eye: Node3D = null


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var scene := Node3D.new()
	root.add_child(scene)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.10)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.37, 0.45)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.35
	scene.add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.20, 0.22, 0.20)
	ground.material_override = gm
	scene.add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 70.0
	scene.add_child(cam)
	cam.global_position = Vector3(0, 7, 26)
	cam.look_at(Vector3(0, 9, -30))
	cam.current = true

	var specs: Array = [
		[&"objective", Vector3(-16, 0, -6), "Hack the Sentry", 0.65],
		[&"rest_stop", Vector3(-9, 0, -14), "Wiley Dining Court", 0.0],
		[&"boss", Vector3(0, 0, -34), "Hydra Pump", 0.0],
		[&"extract", Vector3(14, 0, -40), "Extraction", 0.0],
		[&"raid", Vector3(9, 0, -12), "RAID: Ford", 0.8],
		[&"hub", Vector3(-24, 0, -28), "Bell Tower Hub", 0.0],
		[&"squirrel", Vector3(3, 0, 2), "Squirrel core", 0.0],
	]
	for s: Array in specs:
		var m := MatchMarker3D.new()
		scene.add_child(m)
		m.configure(StringName("cap_" + String(s[0])), s[0], s[1], s[2])
		m.set_progress(s[3])

	_eye = EyeScript.new()
	scene.add_child(_eye)
	_eye.position = Vector3(30, 0, -90)  # low root -> eye pivot at 52 m
	_eye.set_sweep_angle_deg(200.0)
	_eye.set_threat_override(0.0)

	await _frames(45)
	_save("build/logs/match/markers_eye_calm.png")

	_eye.set_threat_override(0.6)
	for i: int in 30:
		_eye.step_simulation(0.1)
	_eye.set_sweep_angle_deg(215.0)
	await _frames(10)
	_save("build/logs/match/markers_eye_threat.png")

	_eye.set_boss_alert(true)
	for i: int in 30:
		_eye.step_simulation(0.1)
	_eye.set_sweep_angle_deg(230.0)
	await _frames(10)
	_save("build/logs/match/markers_eye_boss.png")
	print("CAPTURE DONE")
	quit(0)


func _save(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/match"))
	var err: int = img.save_png(ProjectSettings.globalize_path("res://" + path))
	print("SAVED %s err=%d size=%s" % [path, err, str(img.get_size())])
