extends SceneTree
## Vulkan screenshot harness for enemies & bosses (NOT headless). Use tests/pve/enemies/capture.ps1 (holds .tools\capture.lock).
## Args after "--":  type=<registry id>  [out=build/screens/enemies/<type>.png] [dist=8] [height=2.5] [yaw_deg=35]
##                   [frames=45] [phase=N] [showcase=1] [freeze=1] [night=0] [fov=55] [look_y=1.2] [kill=1]
## The enemy is spawned at the origin on a studio floor. If the script has debug_set_phase(n) / debug_showcase(),
## they are called (bosses: show phase visuals; enemies: show telegraph/attack FX). kill=1 kills it to capture death FX.

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var args: Dictionary = {}


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	call_deferred("_run")


func _f(key: String, d: float) -> float:
	return float(args.get(key, d))


func _run() -> void:
	var type_id: StringName = StringName(args.get("type", "delivery_bot"))
	var out: String = String(args.get("out", "build/screens/enemies/%s.png" % type_id))
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	_build_studio(world, args.get("night", "0") == "1")
	MOUNT.mount(world)
	await process_frame

	var e: Node = EnemyRegistry.instantiate(type_id)
	if e == null:
		printerr("CAPTURE FAIL: cannot instance ", type_id)
		quit(1)
		return
	if e.has_method(&"apply_spawn_data"):
		e.call(&"apply_spawn_data", {"t": String(type_id), "p": Vector3.ZERO, "id": 1, "y": 0.0,
			"x": {"arena_center": Vector3.ZERO, "arena_radius": 35.0, "capture": true}})
	enemies.add_child(e)
	(e as Node3D).global_position = Vector3(0, float(args.get("spawn_y", "0.05")), 0)
	for i in 3:
		await physics_frame
	if args.has("phase") and e.has_method(&"debug_set_phase"):
		e.call(&"debug_set_phase", int(args["phase"]))
	if args.get("showcase", "0") == "1" and e.has_method(&"debug_showcase"):
		e.call(&"debug_showcase")
	if args.get("kill", "0") == "1" and e.has_method(&"apply_damage"):
		e.call(&"apply_damage", 1.0e7, Vector3(0, 1, 0), null, &"kinetic", false)
	if args.has("hp") and "hp" in e and "max_hp" in e:
		# hp=<ratio 0..1>: show generic damage states (sparks/flicker/smoke/jitter) before freezing.
		e.set(&"hp", float(e.get(&"max_hp")) * clampf(float(args["hp"]), 0.01, 1.0))
		for i in 90:
			await physics_frame
	if args.get("freeze", "1") == "1" and args.get("kill", "0") != "1":
		e.set_physics_process(false)

	var cam := Camera3D.new()
	cam.fov = _f("fov", 55.0)
	world.add_child(cam)
	var dist: float = _f("dist", 8.0)
	var yaw: float = deg_to_rad(_f("yaw_deg", 35.0))
	cam.global_position = Vector3(sin(yaw) * dist, _f("height", 2.5), cos(yaw) * dist)
	cam.look_at(Vector3(0, _f("look_y", 1.2), 0), Vector3.UP)
	cam.make_current()

	var frames: int = int(_f("frames", 45))
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out.get_base_dir()))
	var err: Error = img.save_png(ProjectSettings.globalize_path("res://" + out))
	print("CAPTURE ", "OK " if err == OK else "FAIL ", out, " ", img.get_size())
	quit(0 if err == OK else 1)


func _build_studio(world: Node3D, night: bool) -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.06, 0.14) if night else Color(0.32, 0.45, 0.68)
	sm.sky_horizon_color = Color(0.35, 0.12, 0.4) if night else Color(0.7, 0.72, 0.78)
	sm.ground_bottom_color = Color(0.05, 0.05, 0.06)
	sm.ground_horizon_color = sm.sky_horizon_color
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.5 if night else 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_bloom = 0.08
	e.ssao_enabled = true
	env.environment = e
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_energy = 0.35 if night else 1.4
	sun.shadow_enabled = true
	world.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-4, 4, 5)
	fill.omni_range = 18.0
	fill.light_energy = 0.8
	fill.light_color = Color(0.6, 0.75, 1.0)
	world.add_child(fill)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.22, 0.24)
	mat.roughness = 0.85
	mi.material_override = mat
	floor_body.add_child(mi)
	world.add_child(floor_body)
	# Purdue-ish brick backdrop wall so silhouettes read.
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(40, 10, 0.5)
	wall.mesh = bm
	wall.position = Vector3(0, 5, -14)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.45, 0.2, 0.14)
	wm.roughness = 0.9
	wall.material_override = wm
	world.add_child(wall)
