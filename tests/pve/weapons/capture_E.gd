extends SceneTree
## Vulkan screenshot capture for weapons #10 Drum Mortar, #11 Boilermaker Sledge, #12 Unfinished-P Boomerang (owner: E).
## Drives the REAL behaviors / world entities (server_fire -> MortarShell / BoomerangProjectile; melee play_fx).
## Run ONLY while holding .tools\capture.lock (use build/logs/weapons/E/capture.ps1):
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . -s res://tests/pve/weapons/capture_E.gd
## Output: build/captures/weapons/E/<shot>.png

const H := preload("res://tests/pve/weapons/_harness.gd")
const L := preload("res://entities/weapons/behaviors/lob.gd")
const M := preload("res://entities/weapons/behaviors/melee.gd")
const BR := preload("res://entities/weapons/behaviors/boomerang.gd")
const OUT_DIR := "res://build/captures/weapons/E/"

var cam: Camera3D
var w: Dictionary


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_run.call_deferred()


func _mat(c: Color, rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _dress() -> void:
	var r: Node = w.root
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.07, 0.15)
	sm.sky_horizon_color = Color(0.32, 0.2, 0.22)
	sm.ground_bottom_color = Color(0.03, 0.03, 0.04)
	sm.ground_horizon_color = Color(0.2, 0.14, 0.15)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	we.environment = env
	r.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.72, 0.55)
	sun.light_energy = 0.45
	sun.rotation_degrees = Vector3(-25, -35, 0)
	sun.shadow_enabled = true
	r.add_child(sun)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	fl.mesh = pm
	fl.material_override = _mat(Color(0.24, 0.24, 0.26))
	fl.position = Vector3(10, 0.002, 0)
	r.add_child(fl)
	# a few campus-ish blocks for depth
	for b: Array in [[Vector3(4, 5, 4), Vector3(40, 2.5, -10)], [Vector3(3, 3, 3), Vector3(20, 1.5, -12)], [Vector3(6, 7, 3), Vector3(-6, 3.5, -14)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		mi.material_override = _mat(Color(0.55, 0.45, 0.38))
		mi.position = b[1]
		r.add_child(mi)
	cam = Camera3D.new()
	cam.fov = 70.0
	r.add_child(cam)
	cam.current = true


func _cam(pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	cam.current = true


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := OUT_DIR + n + ".png"
	img.save_png(path)
	print("CAPTURED: ", ProjectSettings.globalize_path(path))


func _ctx(id: StringName, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, id, stats, entry)
	c.set("deterministic", true)
	return c


func _clear_dummies() -> void:
	for d in (w.dummies as Array):
		if is_instance_valid(d):
			d.queue_free()
	(w.dummies as Array).clear()


func _run() -> void:
	w = H.build(self, {"rig": false})
	_dress()
	await H.await_physics(self, 5)
	await H.await_sec(self, 0.5)
	var origin := H.head_pos(w)

	# ---------------------------------------------------------------- #10 Drum Mortar: arc + boom
	var ms := H.stats_for(&"drum_mortar", 0)
	for p: Vector3 in [Vector3(31, 0, -2), Vector3(34, 0, 1.5), Vector3(30, 0, 3), Vector3(36, 0, -4)]:
		H.spawn_dummy(w, p, 5000.0)
	await H.await_physics(self, 3)
	_cam(Vector3(16, 4, 24), Vector3(16, 4, 0))
	var me := H.fresh_entry(&"drum_mortar", ms)
	var fx: Dictionary = L.server_fire(_ctx(&"drum_mortar", ms, me), ms, me, origin, Vector3(1, 0.15, 0).normalized(), {})
	print("mortar fire ok=", fx.get("ok"))
	L.play_fx(w.player, ms, fx, true)
	# Track the shell from the side (its real flight).
	for k in 2:
		await H.await_sec(self, 0.45)
		var sh: Node3D = (w.root as Node).find_child("MortarShell_*", true, false) as Node3D
		if sh != null:
			_cam(sh.global_position + Vector3(-5.0, 1.0, 8.0), sh.global_position + Vector3(2.0, -1.0, 0))
		await _shot("mortar_arc_%d" % (k + 1))
	_cam(Vector3(24, 5, 11), Vector3(32, 1, 0))
	var t0 := Time.get_ticks_msec()
	var shell: Node = null
	while Time.get_ticks_msec() - t0 < 3000:
		shell = (w.root as Node).find_child("MortarShell_*", true, false)
		if shell != null and shell.get(&"exploded") == true:
			break
		await physics_frame
	await H.await_sec(self, 0.06)
	await _shot("mortar_boom_1")
	await H.await_sec(self, 0.3)
	await _shot("mortar_boom_2")
	await H.await_sec(self, 0.6)
	await _shot("mortar_boom_3")
	_clear_dummies()
	await H.await_sec(self, 1.5)

	# ---------------------------------------------------------------- #11 Sledge slam ring
	var ss := H.stats_for(&"boilermaker_sledge", 0)
	for p2: Vector3 in [Vector3(1.8, 0, -1.2), Vector3(-2.5, 0, -3.0), Vector3(4.2, 0, 1.5), Vector3(-1.0, 0, 5.0)]:
		H.spawn_dummy(w, p2, 5000.0)
	await H.await_physics(self, 3)
	_cam(Vector3(7, 5, 8), Vector3(0, 0.5, 0))
	var se := H.fresh_entry(&"boilermaker_sledge", ss)
	var sf: Dictionary = M.server_fire(_ctx(&"boilermaker_sledge", ss, se), ss, se, origin, Vector3(0, 0, -1), {"hold_sec": 0.8})
	print("slam ok=", sf.get("ok"), " hits=", (sf.get("hits", []) as Array).size())
	M.play_fx(w.player, ss, sf, false)  # spectator view (the shooter's own slam ring comes from predict)
	await H.await_sec(self, 0.05)
	await _shot("sledge_slam_1")
	await H.await_sec(self, 0.2)
	await _shot("sledge_slam_2")
	# swing
	await H.await_sec(self, 1.0)
	var se2 := H.fresh_entry(&"boilermaker_sledge", ss)
	var swf: Dictionary = M.server_fire(_ctx(&"boilermaker_sledge", ss, se2), ss, se2, origin, Vector3(0.6, 0, -0.4).normalized(), {})
	M.play_fx(w.player, ss, swf, false)
	_cam(Vector3(3.5, 2.4, 2.5), Vector3(1.6, 1.0, -1.0))
	await H.await_sec(self, 0.04)
	await _shot("sledge_swing_1")
	_clear_dummies()
	await H.await_sec(self, 1.0)

	# ---------------------------------------------------------------- #12 Boomerang: out leg, return leg, Finished-P split
	var bs := H.stats_for(&"unfinished_p_boomerang", 0)
	for p3: Vector3 in [Vector3(7, 0, 0.1), Vector3(13, 0, 0.6), Vector3(19, 0, 2.0)]:
		H.spawn_dummy(w, p3, 5000.0)
	await H.await_physics(self, 3)
	_cam(Vector3(10, 9, 16), Vector3(11, 1.2, 1.5))
	var be := H.fresh_entry(&"unfinished_p_boomerang", bs)
	BR.server_fire(_ctx(&"unfinished_p_boomerang", bs, be), bs, be, origin, Vector3(1, 0, 0), {})
	await H.await_sec(self, 0.6)
	await _shot("boomerang_out")
	await H.await_sec(self, 0.75)
	await _shot("boomerang_back")
	await H.await_sec(self, 2.5)
	var b4 := H.stats_for(&"unfinished_p_boomerang", 4)
	var be4 := H.fresh_entry(&"unfinished_p_boomerang", b4)
	BR.server_fire(_ctx(&"unfinished_p_boomerang", b4, be4), b4, be4, origin, Vector3(1, 0, 0), {})
	await H.await_sec(self, 0.7)
	await _shot("boomerang_split")
	# close-up of the letter + trail
	await H.await_sec(self, 2.5)
	var be5 := H.fresh_entry(&"unfinished_p_boomerang", bs)
	BR.server_fire(_ctx(&"unfinished_p_boomerang", bs, be5), bs, be5, origin, Vector3(1, 0, 0), {})
	_cam(Vector3(6, 2.6, 3.5), Vector3(8, 1.6, 0))
	await H.await_sec(self, 0.33)
	await _shot("boomerang_close")
	await H.await_sec(self, 2.5)
	print("CAPTURE DONE")
	quit(0)
