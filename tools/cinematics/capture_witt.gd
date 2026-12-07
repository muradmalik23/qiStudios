extends SceneTree
## Visual capture of WittActor / SquadStandIn (Worker B). Run NON-headless (Vulkan):
## godot --audio-driver Dummy --resolution 1280x720 --path . -s res://tools/cinematics/capture_witt.gd

const OUT := "res://build/captures/cinematics/"

var cam: Camera3D
var witt: Node3D
var squads: Array = []


func _initialize() -> void:
	call_deferred("_run")


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _wait(4)
	var img: Image = root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT + name))
	print("CAPTURE ", OUT + name)


func _look(from: Vector3, at: Vector3, fov := 40.0) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.fov = fov


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var world := Node3D.new()
	root.add_child(world)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.38, 0.46)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 150, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.6, 1.8, -1.5)
	fill.omni_range = 4.0
	fill.light_energy = 0.6
	world.add_child(fill)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.42, 0.4, 0.37)
	ground.material_override = gm
	world.add_child(ground)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.current = true

	witt = load("res://gameplay/cinematics/WittActor.gd").new()
	world.add_child(witt)
	witt.build()
	witt.set_auto_advance(false)
	witt.advance(0.1)
	# Witt faces -Z (GLB forward); camera in front at -Z.
	var hp: Vector3 = witt.get_head_position()
	print("head=", hp, " mouth=", witt.get_mouth_position())

	_look(Vector3(0.0, 1.2, -3.4), Vector3(0, 1.0, 0), 40)
	await _shot("witt_front.png")
	_look(Vector3(-3.0, 1.2, -1.2), Vector3(0, 1.0, 0), 40)
	await _shot("witt_side_left.png")
	_look(Vector3(2.6, 1.3, 2.0), Vector3(0, 1.0, 0), 40)
	await _shot("witt_back_right.png")

	var mp: Vector3 = witt.get_mouth_position()
	witt.set_mouth_open(0.0)
	for i in 10: witt.advance(0.05)
	_look(mp + Vector3(0.12, 0.03, -0.6), mp + Vector3(0, 0.04, 0), 30)
	await _shot("witt_face_closed.png")
	witt.set_mouth_open(0.5)
	for i in 10: witt.advance(0.05)
	await _shot("witt_face_half.png")
	witt.set_mouth_open(1.0)
	witt.set_brow(0.8)
	for i in 10: witt.advance(0.05)
	await _shot("witt_face_open.png")
	_look(mp + Vector3(-0.55, 0.0, -0.25), mp, 30)
	await _shot("witt_face_open_side.png")
	witt.set_mouth_open(0.0)
	witt.set_brow(0.0)

	# props close
	_look(Vector3(0.0, 0.95, -1.4), Vector3(0, 0.9, 0), 45)
	await _shot("witt_props_front.png")

	# gestures snapshots
	witt.play_gesture(&"point")
	for i in 20: witt.advance(1.0 / 30.0)
	_look(Vector3(0.8, 1.3, -3.0), Vector3(0, 1.1, 0), 42)
	await _shot("witt_gesture_point.png")
	witt.play_gesture(&"hand_over")
	var hd: float = witt.get_gesture_duration(&"hand_over")
	for i in int(hd * 30.0 * 0.6): witt.advance(1.0 / 30.0)
	await _shot("witt_gesture_hand_over.png")
	for i in 60: witt.advance(1.0 / 30.0)
	witt.play_gesture(&"look_up")
	for i in 30: witt.advance(1.0 / 30.0)
	await _shot("witt_gesture_look_up.png")

	# squad lineup
	witt.visible = false
	var sq_s: Script = load("res://gameplay/cinematics/SquadStandIn.gd")
	for i in 5:
		var s: Node3D = sq_s.new()
		world.add_child(s)
		s.position = Vector3((i - 2) * 1.0, 0, 0)
		s.build(i)
		s.set_auto_advance(false)
		s.advance(0.1)
		squads.append(s)
	_look(Vector3(0, 1.3, -5.2), Vector3(0, 0.95, 0), 45)
	await _shot("squad_lineup_front.png")
	_look(Vector3(4.5, 1.4, 2.8), Vector3(0, 0.95, 0), 45)
	await _shot("squad_lineup_back.png")
	for s in squads:
		s.play_pose(&"draw_weapon")
		for f in 40: s.advance(1.0 / 30.0)
	_look(Vector3(-2.5, 1.4, -4.2), Vector3(0, 0.95, 0), 45)
	await _shot("squad_draw_weapon.png")
	for s in squads:
		s.play_pose(&"look_up")
		for f in 40: s.advance(1.0 / 30.0)
	await _shot("squad_look_up.png")
	print("CAPTURE_DONE")
	quit(0)
