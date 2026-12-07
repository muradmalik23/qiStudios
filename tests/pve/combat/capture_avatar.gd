extends SceneTree
## Visual check for PlayerAvatar (non-headless, needs .tools\capture.lock).
## Saves build/logs/combat/avatar_near.png, avatar_back.png, avatar_far.png then quits.

const AvatarScript := preload("res://gameplay/revive/PlayerAvatar.gd")
const OUT_DIR := "res://build/logs/combat/"

var _avatars: Array = []
var _cam: Camera3D
var _t := 0.0
var _stage := 0
var _busy := false


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)

	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.2, 0.32)
	sky_mat.sky_horizon_color = Color(0.55, 0.5, 0.55)
	sky_mat.ground_horizon_color = Color(0.3, 0.28, 0.3)
	sky_mat.ground_bottom_color = Color(0.08, 0.08, 0.1)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.92, 0.82)
	sun.shadow_enabled = true
	world.add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.31, 0.3)
	gm.roughness = 0.9
	ground.material_override = gm
	world.add_child(ground)
	# a few reference blocks (brick-ish campus walls) for scale
	for i in 4:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3, 3.5, 1)
		b.mesh = bm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.45, 0.22, 0.16)
		b.material_override = mm
		b.position = Vector3(-6 + i * 4.0, 1.75, 9)
		world.add_child(b)

	var names := ["Boilermaker", "Pete", "Amelia", "Neil", "Drew"]
	for i in 5:
		var av: Node3D = AvatarScript.new()
		world.add_child(av)
		av.position = Vector3(-3.6 + i * 1.8, 0, 0)
		av.rotation.y = deg_to_rad(25.0)
		av.call("setup", names[i], AvatarScript.palette_color(i))
		_avatars.append(av)
		var wids := [&"zucrow_carbine", &"tesla_arc_rifle", &"cryo_scatter_12", &"slide_rule_sidearm", &"zucrow_carbine"]
		av.call("set_weapon", wids[i], i % 3)

	_cam = Camera3D.new()
	_cam.fov = 70.0
	world.add_child(_cam)
	_aim_cam(Vector3(0.5, 2.0, -6.0), Vector3(0, 0.9, 0))
	_cam.make_current()


func _process(delta: float) -> bool:
	_t += delta
	var dt := delta
	# 0 walking, 1 running, 2 crouch-walk, 3 downed (revive 40%), 4 dead (dies at t=0.9)
	_avatars[0].call("set_pose", 0, 3.0, false, 0.0, dt)
	_avatars[0].call("set_vitals", 1.0, 0.8, 0.0, 0.0)
	_avatars[1].call("set_pose", 0, 7.0, false, 0.15, dt)
	_avatars[1].call("set_vitals", 0.62, 0.3, 0.0, 0.0)
	_avatars[2].call("set_pose", 0, 2.0, true, -0.1, dt)
	_avatars[2].call("set_vitals", 0.25, 0.0, 0.0, 0.0)
	_avatars[3].call("set_pose", 1, 0.0, false, 0.0, dt)
	_avatars[3].call("set_vitals", 0.0, 0.0, 23.0, 0.4)
	_avatars[4].call("set_pose", 2 if _t > 0.9 else 0, 0.0, false, 0.0, dt)
	_avatars[4].call("set_vitals", 0.0 if _t > 0.9 else 0.5, 0.0, 0.0, 0.0)
	if _busy:
		return false
	if _stage == 0 and _t > 1.5:
		_shot("avatar_near.png", 1)
	elif _stage == 1 and _t > 1.8:
		_aim_cam(Vector3(-2.5, 1.9, 4.5), Vector3(-0.5, 0.9, 0))
		_stage = 2
	elif _stage == 2 and _t > 2.0:
		_shot("avatar_back.png", 3)
	elif _stage == 3 and _t > 2.1:
		_aim_cam(Vector3(6.0, 3.0, -40.0), Vector3(0, 1.0, 0))
		_stage = 4
	elif _stage == 4 and _t > 2.3:
		_shot("avatar_far.png", 5)
	elif _stage == 5:
		quit(0)
	return false


func _shot(file: String, next_stage: int) -> void:
	_busy = true
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR + file)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	print("saved ", path, " err=", err)
	_stage = next_stage
	_busy = false


func _aim_cam(pos: Vector3, target: Vector3) -> void:
	_cam.transform = Transform3D(Basis(), pos).looking_at(target, Vector3.UP)
