extends SceneTree
## Headless smoke for world/CutsceneDirector.gd (Cinematics Worker A).
## Prints the shot table + line budget for pc=1 and pc=5, and checks seek/skip/teardown.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/capture_smoke.gd

const DIRECTOR := "res://world/CutsceneDirector.gd"
const LINES := "res://gameplay/cinematics/IntroLines.gd"

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	world.name = "SmokeWorld"
	root.add_child(world)
	var game_cam := Camera3D.new()
	game_cam.name = "GameCam"
	world.add_child(game_cam)
	game_cam.make_current()
	# Lighting + world furniture the director must restore (env/sun snapshot, labels, ambient, input).
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_energy = 0.9
	env.fog_density = 0.004
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.3
	sun.rotation_degrees = Vector3(-50.0, 20.0, 0.0)
	world.add_child(sun)
	var far_label := Label3D.new()
	far_label.text = "AU BON PAIN [OCCUPIED]"
	far_label.no_depth_test = true
	far_label.position = Vector3(400.0, 30.0, 400.0)
	world.add_child(far_label)
	var crowd := Node3D.new()
	crowd.name = "PedestrianCrowdManager"
	world.add_child(crowd)
	var pscr := GDScript.new()
	pscr.source_code = "extends Node3D\nfunc is_local() -> bool:\n\treturn true\n"
	pscr.reload()
	var fake_player := Node3D.new()
	fake_player.set_script(pscr)
	fake_player.name = "1"
	fake_player.add_to_group(&"player")
	world.add_child(fake_player)
	var inp := Node.new()
	inp.name = "Input"
	fake_player.add_child(inp)
	inp.set_process_input(true)
	var snap_env := _env_snapshot(env, sun)
	var dir: Node = (load(DIRECTOR) as Script).new()
	world.add_child(dir)
	dir.call("setup", world, null, null)
	await process_frame

	for pc: int in [1, 5]:
		var started: Array = []
		var finished: Array = []
		var on_s := func(id: StringName) -> void: started.append(id)
		var on_f := func(id: StringName, sk: bool) -> void: finished.append([id, sk])
		dir.connect("cutscene_started", on_s)
		dir.connect("cutscene_finished", on_f)
		var ok: bool = dir.call("play_cutscene", &"intro_boiler_down", {"player_count": pc})
		_check(ok, "pc=%d play returns true" % pc)
		var total: float = dir.call("get_total_duration")
		var tl: Dictionary = dir.get("_tl")
		var line_sum := 0.0
		if ResourceLoader.exists(LINES):
			line_sum = float((load(LINES) as Script).call("get_total_duration", pc))
		print("INFO: pc=%d total=%.2f shots=%d line_sum=%.2f" % [pc, total, int(dir.call("get_shot_count")), line_sum])
		for s: Dictionary in tl["shots"]:
			print("SHOT: %6.2f %5.2f  %-10s %s" % [float(s["start"]), float(s["dur"]), String(s["beat"]), String(s["name"])])
		var marks: Dictionary = tl["marks"]
		for k: String in ["gong", "clang"]:
			if marks.has(k):
				print("MARK: %s %.2f" % [k, float(marks[k])])
		_check(started.size() == 1, "pc=%d started emitted" % pc)
		_check((dir.call("get_cutscene_camera") as Camera3D).current, "pc=%d cutscene camera current" % pc)
		var stage: Node = dir.get("_stage")
		_check(stage != null and is_instance_valid(stage), "pc=%d stage built" % pc)
		# run a few seconds, then skip
		for i in 60:
			dir.call("step_cutscene", 1.0 / 20.0)
		_check(int(dir.call("get_current_shot_index")) >= 0, "pc=%d shot index advances" % pc)
		dir.call("skip_cutscene")
		await process_frame
		_check(finished.size() == 1 and finished[0][1] == true, "pc=%d finished(skipped) emitted %s" % [pc, finished])
		_check(not bool(dir.call("is_playing")), "pc=%d not playing after skip" % pc)
		_check(game_cam.current, "pc=%d gameplay cam restored" % pc)
		_check(stage == null or not is_instance_valid(stage) or stage.is_queued_for_deletion(), "pc=%d stage freed" % pc)
		dir.disconnect("cutscene_started", on_s)
		dir.disconnect("cutscene_finished", on_f)

	# seek (late join) + natural end
	var fin: Array = []
	var on_f2 := func(id: StringName, sk: bool) -> void: fin.append([id, sk])
	dir.connect("cutscene_finished", on_f2)
	var total2: float = dir.call("get_total_duration")
	dir.call("play_cutscene", &"intro_boiler_down", {"player_count": 3, "start_offset_sec": total2 - 6.0})
	var idx: int = dir.call("get_current_shot_index")
	_check(idx >= int(dir.call("get_shot_count")) - 6, "seek lands near the end (shot %d)" % idx)
	for i in 200:
		dir.call("step_cutscene", 0.05)
	await process_frame
	_check(fin.size() == 1 and fin[0][1] == false, "natural end emits finished(false) %s" % [fin])
	_check(game_cam.current, "gameplay cam restored after natural end")
	_check(not bool(dir.call("play_cutscene", &"some_old_story", {})), "unknown id returns false")
	# prepare(): builds a hidden stage without taking the camera; play reuses it.
	await process_frame
	dir.call("prepare", &"intro_boiler_down", {"player_count": 2})
	var pst: Node = dir.get("_stage")
	_check(pst != null and is_instance_valid(pst) and not (pst as Node3D).visible, "prepare builds a hidden stage")
	_check(game_cam.current and not bool(dir.call("is_playing")), "prepare leaves camera/playback alone")
	dir.call("play_cutscene", &"intro_boiler_down", {"player_count": 2})
	_check(dir.get("_stage") == pst and (pst as Node3D).visible, "play reuses the prepared stage")
	dir.call("skip_cutscene")
	await process_frame
	dir.call("prepare", &"intro_boiler_down", {"player_count": 2})
	var pst2: Node = dir.get("_stage")
	dir.call("play_cutscene", &"intro_boiler_down", {"player_count": 3})
	_check(dir.get("_stage") != pst2 and int(dir.call("get_shot_count")) > 0, "mismatched context rebuilds")
	dir.call("skip_cutscene")
	await process_frame
	# Teardown + restore checks after a mid-shot skip and after a natural end.
	for mode: String in ["skip", "natural"]:
		var ctx := {"player_count": 4}
		if mode == "natural":
			ctx["start_offset_sec"] = float(dir.call("get_total_duration")) - 4.0
		dir.call("play_cutscene", &"intro_boiler_down", ctx)
		var st: Node = dir.get("_stage")
		for i in 40:
			dir.call("step_cutscene", 0.05)
		if mode == "skip":
			_check(not far_label.visible and not crowd.visible and crowd.process_mode == Node.PROCESS_MODE_DISABLED,
					"%s: no_depth_test label + crowd hidden while playing" % mode)
			far_label.visible = true   # owner re-shows it (objective signs fade by distance every frame)
			_check(far_label.layers == 0, "%s: label culled by layers even if its owner re-shows it" % mode)
			far_label.visible = false
			_check(not inp.is_processing_input(), "%s: input locked while playing" % mode)
			dir.call("skip_cutscene")
		else:
			for i in 200:
				dir.call("step_cutscene", 0.05)
		await process_frame
		await process_frame
		_check(not bool(dir.call("is_playing")) and (st == null or not is_instance_valid(st)), "%s: stage freed" % mode)
		_check(_live_players(dir) == 0, "%s: no director AudioStreamPlayers remain (%d)" % [mode, _live_players(dir)])
		_check(game_cam.current, "%s: gameplay camera restored" % mode)
		_check(far_label.visible and far_label.layers == 1 and crowd.visible and crowd.process_mode == Node.PROCESS_MODE_INHERIT,
				"%s: label (visible + layers) + ambient restored" % mode)
		_check(inp.is_processing_input(), "%s: input restored" % mode)
		_check(not dir.is_in_group(&"cinematic_playing"), "%s: cinematic_playing group cleared" % mode)
		var now := _env_snapshot(env, sun)
		_check(_snap_equal(snap_env, now), "%s: env/sun back to snapshot %s vs %s" % [mode, snap_env, now])
	# Restore safety: a value another system changes mid-cinematic is left alone.
	dir.call("play_cutscene", &"intro_boiler_down", {"player_count": 2})
	for i in 10:
		dir.call("step_cutscene", 0.05)
	env.fog_density = 0.05
	crowd.visible = true
	dir.call("skip_cutscene")
	await process_frame
	_check(is_equal_approx(env.fog_density, 0.05), "restore leaves a value changed by another system (fog %.4f)" % env.fog_density)
	_check(is_equal_approx(env.ambient_light_energy, 0.9), "untouched values still restored (ambient %.3f)" % env.ambient_light_energy)
	env.fog_density = 0.004
	# discard_prepared() and skip-while-prepared free the hidden stage.
	dir.call("prepare", &"intro_boiler_down", {"player_count": 2})
	var dp: Node = dir.get("_stage")
	dir.call("discard_prepared")
	await process_frame
	_check(dir.get("_stage") == null and not is_instance_valid(dp) and String(dir.get("_prepared_key")) == "",
			"discard_prepared frees the prepared stage")
	dir.call("prepare", &"intro_boiler_down", {"player_count": 2})
	var dp2: Node = dir.get("_stage")
	dir.call("skip_cutscene")
	await process_frame
	_check(dir.get("_stage") == null and not is_instance_valid(dp2), "skip while prepared discards the stage")
	print("RESULT: %d failures" % _fails)
	quit(1 if _fails > 0 else 0)


func _env_snapshot(env: Environment, sun: DirectionalLight3D) -> Array:
	return [env.ambient_light_energy, env.ambient_light_color, env.fog_density, env.fog_light_color,
		(env.sky.sky_material as ProceduralSkyMaterial).sky_top_color, sun.light_energy, sun.light_color,
		sun.shadow_enabled, sun.global_basis]


func _snap_equal(a: Array, b: Array) -> bool:
	for i in a.size():
		var x: Variant = a[i]
		var y: Variant = b[i]
		if x is float and not is_equal_approx(x, y):
			return false
		if x is Color and not (x as Color).is_equal_approx(y):
			return false
		if x is Basis and not (x as Basis).is_equal_approx(y):
			return false
		if x is bool and x != y:
			return false
	return true


func _live_players(dir: Node) -> int:
	var n := 0
	var roots: Array[Node] = [dir]
	var ad: Node = root.get_node_or_null("AudioDirector")
	if ad != null:
		roots.append(ad)
	for r: Node in roots:
		for p: Node in r.find_children("*", "AudioStreamPlayer", true, false):
			if not p.is_queued_for_deletion() and (r == dir or (p as AudioStreamPlayer).playing):
				n += 1
	return n