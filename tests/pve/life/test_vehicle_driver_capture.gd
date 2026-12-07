extends SceneTree
## Vulkan capture of a seated driver in each vehicle type (not headless).
## A real res://entities/player/Player.tscn named "2" (a remote peer, so its avatar is visible,
## i.e. the remote-view of a driver) is seated offline through the host seat path:
## vehicle._host_handle_enter_request(2, 0) -> player.on_vehicle_seat_changed(vehicle, 0).
## Saves build/captures/life/driver_<type>.png (+ driver_<type>_top.png) and prints
## CAPTURE diagnostics (seat vs player vs avatar positions).
## Run through tests/pve/life/test_vehicle_driver_capture.ps1 (takes .tools\capture.lock).

const OUT_DIR := "res://build/captures/life/"
const TYPES := [
	["scooter", "res://entities/vehicles/HoverMicro.tscn"],
	["gator", "res://entities/vehicles/StarshipCarrier.tscn"],
	["interceptor", "res://entities/vehicles/InterceptorEV.tscn"],
	["bms", "res://entities/vehicles/BoilermakerSpecial.tscn"],
]

var _world: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_build_world()
	_run.call_deferred()


func _build_world() -> void:
	_world = Node3D.new()
	_world.name = "World"
	root.add_child(_world)
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.45, 0.7)
	sky_mat.sky_horizon_color = Color(0.7, 0.72, 0.75)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	_world.add_child(sun)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	mi.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.3, 0.3, 0.31)
	gm.roughness = 0.95
	mi.material_override = gm
	ground.add_child(mi)
	_world.add_child(ground)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_world.add_child(_cam)
	_cam.make_current()


func _run() -> void:
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("type="):
			only = a.substr(5)
	var player_scene: PackedScene = load("res://entities/player/Player.tscn") as PackedScene
	for entry: Array in TYPES:
		if only != "" and String(entry[0]) != only:
			continue
		await _capture_one(String(entry[0]), String(entry[1]), player_scene)
	print("CAPTURE done")
	quit(0)


func _frames(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _capture_one(tag: String, path: String, player_scene: PackedScene) -> void:
	var v: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	v.position = Vector3(0.0, 0.6, 0.0)  # before add_child
	_world.add_child(v)
	var p: Node3D = null
	if player_scene != null:
		p = player_scene.instantiate() as Node3D
		p.name = "2"
		p.position = Vector3(2.4, 0.1, 0.0)
		_world.add_child(p)
	await _frames(60)
	var ok: bool = false
	if p != null:
		ok = bool(v.call(&"_host_handle_enter_request", 2, 0))
	await _frames(45)
	var seat_xf: Transform3D = v.call(&"get_seat_transform", 0)
	var av: Node3D = p.call(&"get_avatar") as Node3D if p != null and p.has_method(&"get_avatar") else null
	var seat_local: Vector3 = v.to_local(seat_xf.origin)
	print("CAPTURE %s enter_ok=%s seats=%s in_vehicle=%s veh_pos=%s seat_local=%s player_local=%s avatar_local=%s avatar_visible=%s player_visible=%s" % [
		tag, str(ok), str(v.get(&"seat_peers")),
		str(p.call(&"is_in_vehicle")) if p != null and p.has_method(&"is_in_vehicle") else "n/a",
		str(v.global_position), str(seat_local),
		str(v.to_local(p.global_position)) if p != null else "n/a",
		str(v.to_local(av.global_position)) if av != null else "n/a",
		str(av.is_visible_in_tree()) if av != null else "n/a",
		str(p.is_visible_in_tree()) if p != null else "n/a",
	])
	var side: float = 1.0 if seat_local.x >= 0.0 else -1.0
	var target: Vector3 = seat_xf.origin + Vector3.UP * 0.7
	var vb: Basis = v.global_transform.basis
	_aim(target + vb * Vector3(side * 3.0, 1.1, 3.0), target)
	await _frames(8)
	await _shot("driver_%s.png" % tag)
	_aim(target + vb * Vector3(side * 1.2, 3.4, 1.4), target)
	await _frames(8)
	await _shot("driver_%s_top.png" % tag)
	if p != null and p.has_node(^"Avatar/Body"):
		var body: Node3D = p.get_node(^"Avatar/Body") as Node3D
		var seated_vis: bool = body.visible
		if v.has_method(&"_host_handle_exit_request"):
			v.call(&"_host_handle_exit_request", 2)
		await _frames(10)
		print("CAPTURE %s body_visible_seated=%s body_visible_after_exit=%s in_vehicle_after_exit=%s" % [
			tag, str(seated_vis), str(body.visible),
			str(p.call(&"is_in_vehicle")) if p.has_method(&"is_in_vehicle") else "n/a"])
	if p != null:
		p.queue_free()
	v.queue_free()
	await _frames(10)


func _aim(pos: Vector3, target: Vector3) -> void:
	_cam.global_transform = Transform3D(Basis(), pos).looking_at(target, Vector3.UP)


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var out: String = ProjectSettings.globalize_path(OUT_DIR + file)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err: int = img.save_png(out)
	print("CAPTURE saved %s err=%d" % [out, err])
