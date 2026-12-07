extends SceneTree
## Weapons worker F — Vulkan capture of the 4 gadgets in action (NOT a headless test).
## Run ONLY while holding .tools\capture.lock:
##   Godot --audio-driver Dummy --path . --resolution 1600x900 -s res://tests/pve/weapons/capture_f_gadgets.gd
## Output: build/captures/weapons/F/*.png

const H := preload("res://tests/pve/weapons/_harness.gd")
const DRONE_BEH := "res://entities/weapons/behaviors/deploy_drone.gd"
const THROW_BEH := "res://entities/weapons/behaviors/throwable.gd"
const WALL_BEH := "res://entities/weapons/behaviors/deploy_wall.gd"
const OUT := "res://build/captures/weapons/F/"

var w: Dictionary = {}
var cam: Camera3D = null
var saved: int = 0
var only: String = ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var p: String = ProjectSettings.globalize_path(OUT + name + ".png")
	var err: int = img.save_png(p)
	print("saved " if err == OK else "FAILED ", p)
	if err == OK:
		saved += 1


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


# Wait (max ~0.5 s) until the slot drone has just fired, so its tracer is on screen.
func _shot_when_firing(name: String) -> void:
	var ds: Array = (load(DRONE_BEH) as Script).call(&"get_slot_drones", 1)
	if not ds.is_empty() and is_instance_valid(ds[0]):
		var d: Object = ds[0]
		var s0: int = int(d.get(&"shots_fired"))
		for _i in 60:
			await process_frame
			if int(d.get(&"shots_fired")) != s0:
				break
		print(name, ": shots_fired=", d.get(&"shots_fired"), " target=", d.get(&"current_target"))
	await _shot(name)


func _sec(s: float) -> void:
	await create_timer(s).timeout


func _look(from: Vector3, at: Vector3, fov: float = 60.0) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.fov = fov
	cam.current = true


func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.18, 0.24, 0.42)
	sm.sky_horizon_color = Color(0.85, 0.55, 0.38)
	sm.ground_bottom_color = Color(0.1, 0.1, 0.12)
	sm.ground_horizon_color = Color(0.5, 0.38, 0.3)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	we.environment = env
	w["root"].add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.62)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-28, -40, 0)
	w["root"].add_child(sun)
	# Asphalt floor + a concrete wall + a few lane stripes.
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.17, 0.17, 0.19)
	fm.roughness = 0.95
	for c in (w["floor"] as Node).get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = fm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.55, 0.5, 0.45)
	for c in (w["wall"] as Node).get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = wm
	var sm2 := StandardMaterial3D.new()
	sm2.albedo_color = Color(0.9, 0.8, 0.3)
	for i in 8:
		var s := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.15, 0.01, 1.6)
		s.mesh = bm
		s.material_override = sm2
		w["root"].add_child(s)
		s.global_position = Vector3(-4.5, 0.005, 4.0 - i * 3.2)
	# A visible stand-in body for the (invisible) FakePlayer.
	var pm := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.35
	cm.height = 1.8
	pm.mesh = cm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.81, 0.72, 0.57)
	pm.material_override = pmat
	pm.position = Vector3(0, 0.9, 0)
	(w["player"] as Node3D).add_child(pm)


func _robot(pos: Vector3, boss: bool = false) -> Node:
	return H.spawn_dummy(w, pos, 100000.0, 0.0, {"boss": boss, "color": Color(0.35, 0.38, 0.45) if not boss else Color(0.6, 0.2, 0.2), "radius": 0.5 if not boss else 0.9, "height": 1.9 if not boss else 3.0})


func _clear() -> void:
	for d in w["dummies"]:
		if is_instance_valid(d):
			d.queue_free()
	(w["dummies"] as Array).clear()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	w = H.build(self, {"rig": false})
	_env()
	cam = Camera3D.new()
	w["root"].add_child(cam)
	await _frames(5)
	if only == "" or only.contains("drone"):
		await _drone()
	if only == "" or only.contains("textbook"):
		await _textbook()
	if only == "" or only.contains("emp"):
		await _emp()
	if only == "" or only.contains("wall"):
		await _wall()
	print("CAPTURE DONE: saved=%d" % saved)
	quit(0)


func _drone() -> void:
	var B: Script = load(DRONE_BEH)
	B.call(&"reset_state")
	var a: Node = _robot(Vector3(-2.0, 0, -9))
	var b: Node = _robot(Vector3(2.5, 0, -11))
	await _frames(3)
	H.server_fire_behavior(w, &"pete_bot_drone", Vector3(0, 0, -1))
	_look(Vector3(4.0, 3.2, 5.0), Vector3(-0.5, 1.4, -5.0), 62.0)
	await _sec(1.6)
	await _shot_when_firing("petebot_hover_fire_a")
	await _sec(0.37)
	await _shot_when_firing("petebot_hover_fire_b")
	var ds: Array = B.call(&"get_slot_drones", 1)
	if not ds.is_empty():
		var dp: Vector3 = (ds[0] as Node3D).global_position
		_look(dp + Vector3(1.6, 0.5, 1.4), dp + Vector3(-0.6, -0.4, -2.0), 55.0)
		print("drone pos=", dp, " shots=", ds[0].get(&"shots_fired"), " target=", ds[0].get(&"current_target"))
	await _sec(0.3)
	await _shot_when_firing("petebot_closeup")
	for d in B.call(&"get_slot_drones", 1):
		d.call(&"expire", &"capture")
	_clear()
	B.call(&"reset_state")
	await _sec(0.5)


func _throw_at(wid: StringName, tier: int, center: Vector3) -> Node:
	var B: Script = load(THROW_BEH)
	var stats: Dictionary = H.stats_for(wid, tier)
	var entry: Dictionary = H.fresh_entry(wid, stats, tier)
	var ctx: RefCounted = H.make_ctx(w, wid, stats, entry)
	return B.call(&"spawn_throw", ctx, wid, stats, center + Vector3(0, 1.2, 1.5), Vector3(0, 0, -1), {"pos": center + Vector3(0, 1.2, 1.5), "vel": Vector3(0, 2.0, -2.2)})


func _textbook() -> void:
	_robot(Vector3(-2, 0, -9))
	_robot(Vector3(2, 0, -10))
	_robot(Vector3(4.5, 0, -7), true)
	await _frames(3)
	_look(Vector3(7.5, 4.2, -1.0), Vector3(0, 0.8, -8.5), 58.0)
	var g: Node = _throw_at(&"textbook_grenade", 0, Vector3(0, 0, -8.5))
	await _sec(0.5)
	await _shot("textbook_inflight")
	var done: Array = []
	if is_instance_valid(g):
		g.connect(&"detonated", func(_p: Vector3, _h: Array) -> void: done.append(true))
	while done.is_empty() and is_instance_valid(g):
		await process_frame
	await _sec(0.12)
	await _shot("textbook_formula_burst_a")
	await _sec(0.3)
	await _shot("textbook_formula_burst_b")
	await _sec(1.2)
	# Grad Required Reading zone.
	var gz: Node = _throw_at(&"textbook_grenade", 4, Vector3(0, 0, -8.5))
	var dz: Array = []
	if is_instance_valid(gz):
		gz.connect(&"detonated", func(_p: Vector3, _h: Array) -> void: dz.append(true))
	while dz.is_empty() and is_instance_valid(gz):
		await process_frame
	await _sec(1.3)
	await _shot("textbook_required_reading_zone")
	_clear()
	await _sec(3.0)


func _emp() -> void:
	_robot(Vector3(-4, 0, -10))
	_robot(Vector3(3, 0, -12))
	_robot(Vector3(6, 0, -6))
	await _frames(3)
	_look(Vector3(0, 9.0, 6.0), Vector3(0, 0, -9), 66.0)
	var g: Node = _throw_at(&"bluelight_emp", 0, Vector3(0, 0, -9))
	var done: Array = []
	if is_instance_valid(g):
		g.connect(&"detonated", func(_p: Vector3, _h: Array) -> void: done.append(true))
	await _sec(0.6)
	await _shot("emp_puck_armed")
	while done.is_empty() and is_instance_valid(g):
		await process_frame
	await _sec(0.1)
	await _shot("emp_ring_a")
	await _sec(0.25)
	await _shot("emp_ring_b")
	_clear()
	await _sec(1.5)


func _wall() -> void:
	var B: Script = load(WALL_BEH)
	B.call(&"reset_state")
	var stats: Dictionary = H.stats_for(&"detour_wall", 0)
	var entry: Dictionary = H.fresh_entry(&"detour_wall", stats, 0)
	H.server_fire_behavior(w, &"detour_wall", Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})
	_robot(Vector3(-1.5, 0, -7.5))
	_robot(Vector3(2.0, 0, -9))
	_look(Vector3(0.6, 1.7, -7.0), Vector3(0.0, 1.0, -3.0), 62.0)   # robot side, sign readable
	await _sec(0.25)
	await _shot("detour_wall_dropping")
	await _sec(1.4)
	await _shot("detour_wall_sign_robot_side")
	_look(Vector3(4.5, 2.6, 2.5), Vector3(0, 0.7, -3.0), 60.0)
	await _sec(0.3)
	await _shot("detour_wall_player_side")
	# Senior Lane Closure (7 barrels, 9 m).
	B.call(&"reset_state")
	var s3: Dictionary = H.stats_for(&"detour_wall", 3)
	var e3: Dictionary = H.fresh_entry(&"detour_wall", s3, 3)
	(w["player"] as Node3D).global_position = Vector3(0, 0, 8)
	H.server_fire_behavior(w, &"detour_wall", Vector3(0, 0, -1), {}, {"entry": e3, "stats": s3})
	_look(Vector3(0.5, 3.2, 11.5), Vector3(0, 0.7, 5.0), 62.0)
	await _sec(1.6)
	await _shot("detour_wall_lane_closure")
	(w["player"] as Node3D).global_position = Vector3.ZERO
	_clear()
