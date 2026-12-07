extends SceneTree
## Vulkan screenshot capture for WeaponFX (owner: weapons worker G).
## Run ONLY while holding .tools\capture.lock (see build/logs/weapons/G/capture.ps1):
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . -s res://tests/pve/weapons/capture_vfx.gd
## Optional user args after `--`:  only=<family,family>   noglow=1
## Output: build/captures/weapons/G/<effect>_<n>.png

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const OUT_DIR := "res://build/captures/weapons/G/"

var cam: Camera3D
var world: Node3D
var holder: Node
var robots: Array[Node3D] = []
var env: Environment
var cover: MeshInstance3D
var only: PackedStringArray = PackedStringArray()
var suffix: String = ""


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5).split(",")
		elif a == "noglow=1":
			suffix = "_noglow"
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_build_scene()
	_run()


func _want(fam: String) -> bool:
	return only.is_empty() or only.has(fam)


func _mat(c: Color, rough: float = 0.8, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_scene() -> void:
	world = Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.07, 0.15)
	sm.sky_horizon_color = Color(0.32, 0.2, 0.22)
	sm.ground_bottom_color = Color(0.03, 0.03, 0.04)
	sm.ground_horizon_color = Color(0.2, 0.14, 0.15)
	sm.sun_angle_max = 5.0
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = suffix == ""
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.7, 0.55)
	sun.light_energy = 0.35
	sun.rotation_degrees = Vector3(-18, -35, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	floor_mi.mesh = pm
	floor_mi.material_override = _mat(Color(0.22, 0.22, 0.24), 0.85)
	world.add_child(floor_mi)
	var floor_body := StaticBody3D.new()
	var floor_cs := CollisionShape3D.new()
	floor_cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_cs)
	world.add_child(floor_body)
	# Wall with lines (concrete panels).
	var wall_m := _mat(Color(0.42, 0.41, 0.4), 0.9)
	_box(world, Vector3(24, 6, 0.6), Vector3(0, 3, -14), wall_m)
	for i: int in range(-5, 6):
		_box(world, Vector3(0.06, 6, 0.05), Vector3(i * 2.2, 3, -13.69), _mat(Color(0.3, 0.3, 0.3), 0.9))
	# Pillars.
	for x: float in [-7.0, 7.0]:
		var pil := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.55
		cm.height = 6.0
		pil.mesh = cm
		pil.material_override = _mat(Color(0.5, 0.48, 0.45), 0.8)
		pil.position = Vector3(x, 3, -9)
		world.add_child(pil)
	# Low cover wall for the reveal shot.
	cover = _box(world, Vector3(6, 2.4, 0.4), Vector3(-1, 1.2, -7), _mat(Color(0.35, 0.34, 0.33), 0.9))
	cover.visible = false
	# Grey dummy robots.
	var body_m := _mat(Color(0.45, 0.47, 0.5), 0.5, 0.6)
	var eye_m := StandardMaterial3D.new()
	eye_m.albedo_color = Color(1, 0.2, 0.15)
	eye_m.emission_enabled = true
	eye_m.emission = Color(1, 0.15, 0.1)
	eye_m.emission_energy_multiplier = 2.0
	for pos: Vector3 in [Vector3(-3.5, 0, -10), Vector3(0.5, 0, -11), Vector3(4, 0, -9.5), Vector3(-1, 0, -9.2)]:
		var r := Node3D.new()
		r.position = pos
		world.add_child(r)
		var cap := MeshInstance3D.new()
		var capm := CapsuleMesh.new()
		capm.radius = 0.45
		capm.height = 1.7
		cap.mesh = capm
		cap.material_override = body_m
		cap.position = Vector3(0, 0.85, 0)
		r.add_child(cap)
		_box(r, Vector3(0.55, 0.42, 0.5), Vector3(0, 1.95, 0), body_m)
		_box(r, Vector3(0.38, 0.07, 0.05), Vector3(0, 1.98, 0.26), eye_m)
		robots.append(r)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.cull_mask = 0xFFFFF
	world.add_child(cam)
	cam.current = true


func _cam(pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _shot(name: String) -> void:
	print("  fx stats before ", name, ": ", FX.stats())
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = OUT_DIR + name + suffix + ".png"
	img.save_png(path)
	print("CAPTURED: ", ProjectSettings.globalize_path(path))


func _reset() -> void:
	FX.clear_all()
	await _wait(0.15)


func _run() -> void:
	await process_frame
	_cam(Vector3(0, 1.7, 2), Vector3(0, 1.4, -10))
	holder = FX.world_parent(world)
	if holder == null:
		push_error("capture_vfx: no FX holder")
		quit(1)
		return
	await _wait(0.6)
	var gun := Vector3(0.35, 1.45, 1.2)
	var gold := Color(1.0, 0.76, 0.18)
	var violet := Color(0.64, 0.38, 1.0)

	if _want("tracer"):
		await _reset()
		_cam(Vector3(-6, 2.6, -1), Vector3(0, 1.3, -9))
		for i: int in range(14):
			var tgt: Vector3 = robots[i % 3].global_position + Vector3(randf_range(-0.6, 0.6), randf_range(0.6, 2.0), 0.3)
			FX.tracer(holder, gun, tgt, gold, 0.02, 0.08)
			FX.muzzle_world(holder, gun, (tgt - gun).normalized(), gold, 1.0)
			FX.impact(holder, tgt, (gun - tgt).normalized(), gold, &"plasma", 0.7)
			await _wait(0.035)
			if i == 6:
				await _shot("tracer_1")
			if i == 11:
				await _shot("tracer_2")
		await _wait(0.03)
		await _shot("tracer_3")
		# long-range readability: camera far behind and to the side of a long firing line
		await _reset()
		_cam(Vector3(9, 3.0, 10), Vector3(0, 1.3, -8))
		var far_gun := Vector3(-2.0, 1.5, 6.0)
		for i2: int in range(10):
			var tg2: Vector3 = robots[i2 % 3].global_position + Vector3(randf_range(-0.5, 0.5), randf_range(0.6, 1.8), 0.3)
			FX.tracer(holder, far_gun, tg2, gold, 0.02, 0.08)
			FX.impact(holder, tg2, (far_gun - tg2).normalized(), gold, &"plasma", 0.7)
			await _wait(0.035)
		await _shot("tracer_far")

	if _want("tesla"):
		await _reset()
		_cam(Vector3(-4.5, 3.0, -2.0), Vector3(0, 1.2, -10))
		var t0: int = Time.get_ticks_msec()
		var shots: int = 0
		while Time.get_ticks_msec() - t0 < 900:
			var a: Vector3 = robots[0].global_position + Vector3(0, 1.3, 0)
			var b: Vector3 = robots[3].global_position + Vector3(0, 1.2, 0)
			var c: Vector3 = robots[1].global_position + Vector3(0, 1.3, 0)
			FX.beam_arc(holder, gun, a, violet, 0.25, 0.1, 0.03)
			FX.beam_arc(holder, a, b, violet, 0.3, 0.1, 0.022)
			FX.beam_arc(holder, b, c, violet, 0.3, 0.1, 0.018)
			FX.impact(holder, a, Vector3.BACK, violet, &"emp", 0.6)
			FX.screen_tint(holder, Color(0.6, 0.4, 1.0, 0.08), 0.3)
			await _wait(0.05)
			var el: int = Time.get_ticks_msec() - t0
			if (el > 300 and shots == 0) or (el > 550 and shots == 1) or (el > 800 and shots == 2):
				shots += 1
				await _shot("tesla_%d" % shots)

	if _want("impact"):
		await _reset()
		_cam(Vector3(0, 3.0, -8.0), Vector3(0, 2.0, -14))
		var kinds: Array = [[&"spark", Color(1.0, 0.55, 0.25)], [&"plasma", gold], [&"cryo", Color(0.5, 0.92, 1.0)], [&"emp", Color(0.25, 0.5, 1.0)], [&"thermite", Color(1.0, 0.42, 0.1)], [&"rail", Color(0.85, 0.95, 1.0)], [&"dust", Color(0.95, 0.9, 0.75)]]
		for i: int in range(kinds.size()):
			var p := Vector3(-6.6 + i * 2.2, 2.0, -13.68)
			FX.impact(holder, p, Vector3.BACK, kinds[i][1], kinds[i][0], 1.0)
		await _wait(0.03)
		await _shot("impact_1")
		await _wait(0.09)
		await _shot("impact_2")
		await _wait(0.25)
		await _shot("impact_3")

	if _want("ring"):
		await _reset()
		_cam(Vector3(0, 6, 4), Vector3(0, 0, -8))
		FX.ring(holder, Vector3(-5, 0, -8), 5.0, gold, 0.6, 0.6)
		FX.impact(holder, Vector3(-5, 0, -8), Vector3.UP, gold, &"thermite", 2.0)
		FX.ring(holder, Vector3(5, 0, -8), 6.0, Color(0.25, 0.5, 1.0), 0.6, 0.4)
		FX.ring(holder, Vector3(0, 0, -11), 6.0, Color(0.85, 0.75, 0.6), 0.5, 0.9)
		FX.smoke_puff(holder, Vector3(0, 0.3, -11), Color(0.55, 0.5, 0.42), 1.2, 1.2)
		await _wait(0.12)
		await _shot("ring_1")
		await _wait(0.18)
		await _shot("ring_2")

	if _want("drum"):
		await _reset()
		_cam(Vector3(0, 3, 3), Vector3(0, 1.5, -9))
		var p2 := Vector3(0, 0.2, -9)
		FX.impact(holder, p2, Vector3.UP, Color(1.0, 0.7, 0.2), &"thermite", 2.2)
		FX.ring(holder, p2, 5.0, gold, 0.55, 0.5)
		FX.burst(holder, p2 + Vector3(0, 0.6, 0), gold, 24, 9.0, 0.6, 0.07)
		FX.confetti(holder, p2 + Vector3(0, 0.5, 0))
		FX.light_flash(holder, p2 + Vector3(0, 1, 0), Color(1, 0.7, 0.3), 8.0, 12.0, 0.3)
		await _wait(0.1)
		await _shot("drum_1")
		await _wait(0.4)
		await _shot("drum_2")
		await _wait(0.6)
		await _shot("drum_3")

	if _want("muzzle"):
		await _reset()
		_cam(Vector3(0, 1.6, 0.5), Vector3(0, 1.5, -6))
		var cols: Array = [gold, Color(1.0, 0.55, 0.25), Color(0.85, 0.95, 1.0)]
		for i: int in range(3):
			var mp := Vector3(-1.6 + i * 1.6, 1.5, -3.5)
			FX.muzzle_world(holder, mp, Vector3(1, 0, -0.35).normalized() if i != 1 else Vector3(0.2, 0, 1).normalized(), cols[i], 1.0 + 0.3 * i)
		await _wait(0.016)
		await _shot("muzzle_1")

	if _want("viewmodel"):
		await _reset()
		_cam(Vector3(0, 1.6, 0.5), Vector3(0, 1.6, -6))
		var VMF: Script = load("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
		cam.fov = 75.0
		for vm_id: StringName in [&"zucrow_carbine", &"train_whistle_cannon"]:
			var model: Node3D = VMF.call(&"build_viewmodel", vm_id, 0)
			cam.add_child(model)
			var pz: Dictionary = VMF.call(&"pose", vm_id)
			model.position = pz.get("rest", Vector3(0.22, -0.2, -0.44))
			var mz: Node3D = model.get_node_or_null(^"Muzzle") as Node3D
			if mz == null:
				mz = model.find_child("Muzzle", true, false) as Node3D
			print("  viewmodel ", vm_id, " muzzle local=", mz.position if mz else "none")
			await _wait(0.1)
			var pre: Dictionary = FX.muzzle_preset(vm_id)
			var mc: Color = pre.get("color", gold)
			var msc: float = float(pre.get("scale", 1.0))
			print("  preset ", vm_id, " ", pre)
			FX.viewmodel_muzzle_flash(mz, mc, msc)
			if vm_id == &"train_whistle_cannon":
				var mzp: Vector3 = mz.global_position
				FX.cone_ripple(holder, mzp, -cam.global_transform.basis.z, 18.0, 40.0, mc, 0.35)
			await _wait(0.016)
			await _shot("viewmodel_flash_" + String(vm_id))
			if vm_id == &"train_whistle_cannon":
				await _wait(0.1)
				await _shot("viewmodel_flash_" + String(vm_id) + "_b")
			model.queue_free()
			await _wait(0.1)

	if _want("squirrel"):
		await _reset()
		var pl := Node3D.new()
		world.add_child(pl)
		pl.global_position = Vector3(0, 0, -3)
		var legs := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.3
		cm.height = 1.8
		legs.mesh = cm
		legs.material_override = _mat(Color(0.25, 0.3, 0.45))
		legs.position = Vector3(0, 0.9, 0)
		pl.add_child(legs)
		FX.sync_mod_effects(pl, {"squirrel_followers": 1})
		_cam(Vector3(1.6, 1.3, -0.6), Vector3(0, 0.2, -3.2))
		await _wait(1.0)
		pl.global_position = Vector3(0.6, 0, -3.4)
		await _wait(0.35)
		await _shot("squirrel_1")
		await _wait(1.2)
		await _shot("squirrel_2")
		FX.sync_mod_effects(pl, {})
		pl.queue_free()

	if _want("sonic"):
		await _reset()
		_cam(Vector3(-5, 3.2, 2.5), Vector3(0, 1.0, -8))
		FX.cone_ripple(holder, gun, Vector3(0, -0.03, -1).normalized(), 18.0, 40.0, Color(0.95, 0.88, 0.7), 0.35)
		await _wait(0.07)
		await _shot("sonic_1")
		await _wait(0.08)
		await _shot("sonic_2")
		await _wait(0.08)
		await _shot("sonic_3")

	if _want("flame"):
		await _reset()
		_cam(Vector3(-5, 2.4, -0.5), Vector3(0, 1.0, -6))
		var t1: int = Time.get_ticks_msec()
		var n: int = 0
		while Time.get_ticks_msec() - t1 < 1100:
			FX.flame_jet(holder, gun, Vector3(0, -0.05, -1).normalized(), 8.0, Color(1.0, 0.42, 0.1), 0.067)
			if n % 5 == 0:
				FX.smoke_puff(holder, Vector3(0.3, 0.6, -6.5 - randf() * 2.0), Color(0.62, 0.6, 0.58), 1.2, 2.0)
			n += 1
			await _wait(0.066)
			var el2: int = Time.get_ticks_msec() - t1
			if n == 9:
				await _shot("flame_1")
		await _shot("flame_2")

	if _want("text"):
		await _reset()
		_cam(Vector3(0, 2.0, 0), Vector3(0, 2.0, -9))
		FX.text_pop(holder, robots[0].global_position + Vector3(0, 2.6, 0), "A+", Color(0.9, 0.1, 0.12), 0.8, 1.2)
		FX.text_pop(holder, robots[1].global_position + Vector3(0, 2.6, 0), "DETOUR", Color(1.0, 0.45, 0.05), 0.6, 1.2)
		FX.text_pop(holder, robots[2].global_position + Vector3(0, 2.6, 0), "CAUGHT IT!", Color(1.0, 0.8, 0.2), 0.5, 1.2)
		FX.formula_flurry(holder, robots[3].global_position + Vector3(0, 1.2, 1.5), 3.0)
		await _wait(0.06)
		await _shot("text_1")
		await _wait(0.25)
		await _shot("text_2")
		await _wait(0.5)
		await _shot("text_3")

	if _want("reveal"):
		await _reset()
		cover.visible = true
		_cam(Vector3(-1, 1.6, -2), Vector3(-1, 1.3, -10))
		for r: Node3D in robots:
			FX.reveal_marker(holder, r, 4.0, Color(1.0, 0.32, 0.2))
		await _wait(0.35)
		await _shot("reveal_1")
		await _wait(0.4)
		await _shot("reveal_2")
		cover.visible = false

	if _want("decal"):
		await _reset()
		_cam(Vector3(0.6, 1.8, -12.0), Vector3(0.6, 1.7, -14))
		for i: int in range(6):
			FX.decal_stick(holder, Vector3(-1.2 + randf() * 1.2, 1.4 + randf() * 0.9, -13.69), Vector3.BACK, &"nail", 10.0)
		FX.decal_stick(holder, Vector3(1.0, 2.0, -13.69), Vector3.BACK, &"ink", 10.0)
		FX.decal_stick(holder, Vector3(2.2, 1.5, -13.69), Vector3.BACK, &"sticky", 10.0)
		FX.decal_stick(holder, Vector3(0.6, 1.0, -13.69), Vector3.BACK, &"scorch", 10.0)
		await _wait(0.5)
		await _shot("decal_1")

	if _want("rail"):
		await _reset()
		_cam(Vector3(-5, 2.6, 0.5), Vector3(1, 1.3, -8))
		var end := Vector3(1.5, 2.0, -13.68)
		FX.ion_trail(holder, gun, end, Color(0.85, 0.95, 1.0), 1.2, 0.05)
		FX.muzzle_world(holder, gun, (end - gun).normalized(), Color(0.85, 0.95, 1.0), 1.6)
		FX.impact(holder, end, Vector3.BACK, Color(0.85, 0.95, 1.0), &"rail", 1.4)
		await _wait(0.04)
		await _shot("rail_1")
		await _wait(0.35)
		await _shot("rail_2")

	if _want("smoke"):
		await _reset()
		_cam(Vector3(0, 2, -2), Vector3(0, 1, -9))
		FX.smoke_puff(holder, Vector3(-2, 0.4, -9), Color(0.62, 0.6, 0.58), 1.6, 3.0)
		FX.smoke_puff(holder, Vector3(2, 0.4, -9), Color(0.85, 0.95, 1.0), 1.0, 2.0)
		await _wait(0.6)
		await _shot("smoke_1")

	print("CAPTURE DONE")
	quit(0)
