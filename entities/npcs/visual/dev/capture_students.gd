extends SceneTree
## Vulkan capture of procedural students (life team, NPC visuals). NOT headless.
## Run (holding .tools\capture.lock): Godot --audio-driver Dummy --path . --resolution 1920x1080
##     -s res://entities/npcs/visual/dev/capture_students.gd -- --out=build/captures/life

const SA := preload("res://entities/npcs/visual/StudentAppearance.gd")
const RIG := preload("res://entities/npcs/visual/StudentRig.gd")

var _out := "build/captures/life"
var _cam: Camera3D
var _world: Node3D
var _rigs: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	call_deferred("_run")


func _run() -> void:
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	var abs_out := ProjectSettings.globalize_path("res://").path_join(_out)
	DirAccess.make_dir_recursive_absolute(abs_out)
	# hide anything autoloads may have put on screen
	for ch in root.get_children():
		if ch is CanvasLayer:
			(ch as CanvasLayer).visible = false
	_world = Node3D.new()
	_world.name = "StudentCaptureWorld"
	root.add_child(_world)
	_build_env()

	# --- lineup: 12 walkers in varied poses, 3 of each body build ---
	var states := [&"idle", &"walk", &"chat", &"phone", &"wave", &"run", &"idle", &"cheer", &"walk", &"cower", &"chat", &"idle"]
	var lineup_seeds := _seeds_by_build(2024, [3, 3, 3, 3])
	for i in 12:
		var p := SA.random_profile(lineup_seeds[i])
		p["mount"] = "none"
		print("LINEUP %d seed %d build %s h %.2f" % [i, lineup_seeds[i], p["build"], p["height"]])
		var st: Node3D = SA.build_student(p)
		_world.add_child(st)
		st.position = Vector3(-6.05 + i * 1.1, 0, 0.0 + (0.35 if i % 2 == 0 else -0.25))
		st.rotation.y = PI + (0.35 if i % 3 == 0 else (-0.3 if i % 3 == 1 else 0.0))
		st.set_anim(states[i], 1.4 if states[i] != &"run" else 3.8)
		st.set_auto_tick(true)
		_rigs.append(st)
	# --- riders ---
	var kinds := ["bike", "scooter", "skateboard"]
	for k in 3:
		var p2 := SA.random_profile(777 + k * 101)
		p2["mount"] = kinds[k]
		var r: Node3D = SA.build_student(p2)
		_world.add_child(r)
		r.position = Vector3(-3.2 + k * 3.0, 0, -4.2)
		r.rotation.y = PI * 0.5 + 0.35
		r.set_anim(r.get_ride_state(), 4.5)
		r.set_auto_tick(true)
		_rigs.append(r)
	# --- LOD flipbook samples (far right/back) ---
	for v in SA.LOD_VARIANTS:
		var mi := MeshInstance3D.new()
		mi.mesh = SA.build_lod_mesh(v, v % 2)
		_world.add_child(mi)
		mi.position = Vector3(-6.6 + v * 1.2, 0, -10.0)
		mi.rotation.y = PI + 0.4
	_build_sitting_area(Vector3(30, 0, 9))

	_cam = Camera3D.new()
	_world.add_child(_cam)
	_cam.current = true
	_cam.fov = 42.0

	await _settle(50)
	await _shot(Vector3(0, 1.55, 10.5), Vector3(0, 0.95, -0.5), "students_lineup.png", 40.0)
	await _shot(Vector3(-3.6, 1.45, 3.1), Vector3(-3.6, 1.05, 0.0), "students_closeup_left.png", 40.0)
	await _shot(Vector3(2.3, 1.45, 3.1), Vector3(2.3, 1.05, 0.0), "students_closeup_right.png", 40.0)
	await _shot(Vector3(-5.1, 1.62, 1.6), Vector3(-5.5, 1.5, 0.3), "students_face_closeup.png", 35.0)
	await _shot(Vector3(0, 1.4, 3.0), Vector3(0, 0.85, -4.2), "students_riders.png", 50.0)
	await _shot(Vector3(4.0, 1.5, -1.0), Vector3(-0.5, 0.8, -4.2), "students_riders_side.png", 45.0)
	await _shot(Vector3(0, 1.7, -14.5), Vector3(0, 1.0, 0.0), "students_back_view.png", 42.0)
	await _shot(Vector3(0, 1.4, -5.5), Vector3(0, 0.9, -10.0), "students_lod_variants.png", 55.0)
	await _shot(Vector3(31.2, 2.4, 15.6), Vector3(31.2, 0.45, 7.2), "students_sitting.png", 52.0)
	await _shot(Vector3(29.4, 1.25, 11.6), Vector3(29.9, 0.65, 9.0), "students_sitting_bench.png", 45.0)
	await _shot(Vector3(31.0, 1.6, 8.0), Vector3(31.0, 0.2, 4.8), "students_sitting_lawn.png", 55.0)
	await _shot(Vector3(36.2, 1.6, 11.8), Vector3(34.6, 1.0, 8.4), "students_chat_group.png", 45.0)
	print("CAPTURE_DONE")
	quit(0)


func _settle(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(from: Vector3, at: Vector3, fname: String, fov: float) -> void:
	_cam.fov = fov
	_cam.global_position = from
	_cam.look_at(at, Vector3.UP)
	await _settle(12)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://").path_join(_out).path_join(fname)
	var err := img.save_png(path)
	print("SHOT ", fname, " ", img.get_size(), " err=", err)


func _build_env() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#5d8fd0")
	sm.sky_horizon_color = Color("#c9d8e8")
	sm.ground_horizon_color = Color("#b9b4a8")
	sm.ground_bottom_color = Color("#6f6a60")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 35, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	_world.add_child(sun)
	# plaza: concrete with a red-brick walk band
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#8a867e")
	gm.roughness = 0.95
	ground.material_override = gm
	_world.add_child(ground)
	var brick := MeshInstance3D.new()
	var bm := PlaneMesh.new()
	bm.size = Vector2(80, 3.2)
	brick.mesh = bm
	var brm := StandardMaterial3D.new()
	brm.albedo_color = Color("#8e4a37")
	brm.roughness = 0.9
	brick.material_override = brm
	brick.position = Vector3(0, 0.005, -4.2)
	_world.add_child(brick)



## Seeds (from `start`) whose profiles cover the builds in StudentAppearance.BUILDS order,
## counts[i] of build i, interleaved slim/average/broad/heavy.
func _seeds_by_build(start: int, counts: Array) -> Array:
	var buckets := []
	for b in SA.BUILDS.size():
		buckets.append([])
	var sd := start
	var need := 0
	for c in counts:
		need += int(c)
	var got := 0
	while got < need and sd < start + 20000:
		var p := SA.random_profile(sd)
		var bi := SA.BUILDS.find(String(p.get("build", "average")))
		if bi >= 0 and (buckets[bi] as Array).size() < int(counts[bi]) and String(p.get("mount", "none")) == "none":
			(buckets[bi] as Array).append(sd)
			got += 1
		sd += 7
	var out := []
	var k := 0
	while out.size() < need:
		var bk: Array = buckets[k % buckets.size()]
		var idx := k / buckets.size()
		if idx < bk.size():
			out.append(bk[idx])
		k += 1
	return out


func _style_of(seed: int, salt: int, n: int) -> int:
	return RIG._pick_style(float(seed % 997) * 0.37, salt, n)


## First seed >= start matching the predicate on (seed, profile).
func _find_seed(start: int, pred: Callable) -> int:
	var sd := start
	while sd < start + 50000:
		var p := SA.random_profile(sd)
		if String(p.get("mount", "none")) == "none" and pred.call(sd, p):
			return sd
		sd += 1
	return start


func _spawn(seed: int, state: StringName, pos: Vector3, yaw: float) -> Node3D:
	var p := SA.random_profile(seed)
	p["mount"] = "none"
	var st: Node3D = SA.build_student(p)
	_world.add_child(st)
	st.position = pos
	st.rotation.y = yaw
	st.set_anim(state, 0.0)
	st.set_auto_tick(true)
	_rigs.append(st)
	print("SPAWN %s seed %d build %s h %.2f pack %s" % [state, seed, p["build"], p["height"], p["backpack"]])
	return st


func _box(size: Vector3, pos: Vector3, col: Color, parent: Node3D) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)


## Bench + lawn + chatting group, all facing +Z (toward the cameras).
func _build_sitting_area(o: Vector3) -> void:
	# --- bench: seat top at SIT_BENCH_SEAT_Y; students face +Z so the backrest is on -Z ---
	var bench := Node3D.new()
	_world.add_child(bench)
	bench.position = o
	var seat_y: float = RIG.SIT_BENCH_SEAT_Y
	var wood := Color("#7a5534")
	var iron := Color("#2c2f33")
	for i in 3:
		_box(Vector3(2.2, 0.03, 0.1), Vector3(0, seat_y - 0.015, -0.14 + i * 0.13), wood, bench)
	for i in 2:
		_box(Vector3(2.2, 0.09, 0.03), Vector3(0, seat_y + 0.17 + i * 0.13, -0.27), wood, bench)
	for lx in [-0.95, 0.95]:
		_box(Vector3(0.05, seat_y - 0.03, 0.05), Vector3(lx, (seat_y - 0.03) * 0.5, 0.1), iron, bench)
		_box(Vector3(0.05, seat_y + 0.42, 0.05), Vector3(lx, (seat_y + 0.42) * 0.5, -0.25), iron, bench)
		_box(Vector3(0.05, 0.04, 0.42), Vector3(lx, seat_y - 0.05, -0.06), iron, bench)
	var used := {}
	var bench_seeds := []
	for want in [0, 1, 2, 3]:
		var sd := _find_seed(5000 + want * 211, func(s: int, p: Dictionary) -> bool:
			var stl := _style_of(s, 1, 4)
			if stl == 3 and String(p.get("accessory", "")) != "phone":
				stl = 0
			return stl == want and not used.has(s))
		used[sd] = true
		bench_seeds.append(sd)
	# 3 on the bench (upright / lean-back / forearms-on-knees), phone sitter on the lawn edge bench end
	_spawn(bench_seeds[0], &"sit_bench", o + Vector3(-0.62, 0, 0), PI)
	_spawn(bench_seeds[1], &"sit_bench", o + Vector3(0.05, 0, 0), PI)
	_spawn(bench_seeds[2], &"sit_bench", o + Vector3(0.72, 0, 0), PI)
	# --- lawn patch ---
	var lawn := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(7.0, 4.0)
	lawn.mesh = pm
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color("#4f7a34")
	lm.roughness = 1.0
	lawn.material_override = lm
	lawn.position = o + Vector3(1.2, 0.004, -4.2)
	_world.add_child(lawn)
	var g0 := _find_seed(6100, func(s: int, p: Dictionary) -> bool: return _style_of(s, 2, 2) == 0)
	var g1 := _find_seed(6300, func(s: int, p: Dictionary) -> bool: return _style_of(s, 2, 2) == 1)
	var g2 := _find_seed(6500, func(s: int, p: Dictionary) -> bool: return _style_of(s, 2, 2) == 1 and String(p["build"]) == "heavy")
	_spawn(g0, &"sit_ground", o + Vector3(-1.2, 0, -3.4), PI + 0.3)
	_spawn(g1, &"sit_ground", o + Vector3(-0.1, 0, -4.0), PI - 0.25)
	_spawn(g2, &"sit_ground", o + Vector3(0.9, 0, -3.3), PI + 0.5)
	var l0 := _find_seed(6700, func(s: int, p: Dictionary) -> bool: return bool(p["backpack"]) and _style_of(s, 4, 3) == 0)
	var l1 := _find_seed(6900, func(s: int, p: Dictionary) -> bool: return not bool(p["backpack"]) and _style_of(s, 4, 3) == 2 and _style_of(s, 3, 2) == 1)
	_spawn(l0, &"lie_lawn", o + Vector3(2.4, 0, -4.6), PI * 0.5 + 0.2)
	_spawn(l1, &"lie_lawn", o + Vector3(2.9, 0, -3.3), PI * 0.5 - 0.15)
	_spawn(bench_seeds[3], &"phone", o + Vector3(3.9, 0, -3.9), PI - 0.4)
	# --- chatting group of 4 around a centre point ---
	var c := o + Vector3(4.6, 0, -0.6)
	var chat_seeds := _seeds_by_build(7100, [1, 1, 1, 1])
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		var r := 0.78 + 0.06 * float(i % 2)
		var pos := c + Vector3(cos(a) * r, 0, sin(a) * r)
		var dir := c - pos
		var rig := _spawn(chat_seeds[i], &"chat", pos, atan2(-dir.x, -dir.z))
		rig.tick(float(i) * 2.3)  # desync gestures/laughs
