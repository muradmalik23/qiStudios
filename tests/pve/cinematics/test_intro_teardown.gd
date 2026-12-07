extends SceneTree
## Cinematics: real-director MID-SHOT skip teardown via IntroSync (review item).
## Asserts that after a hold-skip at shot >= 2: CutsceneStage freed, no leftover playing AudioStreamPlayers,
## gameplay camera / HUD / Label3D / avatar / input restored, environment + sun restored, no cinematic_playing nodes.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_intro_teardown.gd

const MOUNT_PATH := "res://gameplay/mounts/cinematic_mount.gd"
const INTRO_ID := &"intro_boiler_down"

const FAKE_PLAYER_SRC := """
extends Node3D
func is_local() -> bool:
	return true
"""

const FAKE_MATCH_SRC := """
extends Node
var calls: Array = []
func intro_finished() -> void:
	calls.append(\"intro_finished\")
"""

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _make_script(src: String) -> GDScript:
	var g := GDScript.new()
	g.source_code = src
	g.reload()
	return g


func _playing_audio_players() -> int:
	var n := 0
	for p: Node in root.find_children("*", "AudioStreamPlayer", true, false):
		if (p as AudioStreamPlayer).playing:
			n += 1
	for p: Node in root.find_children("*", "AudioStreamPlayer3D", true, false):
		if (p as AudioStreamPlayer3D).playing:
			n += 1
	return n


func _run() -> void:
	var world := Node3D.new()
	world.name = "TeardownWorld"
	root.add_child(world)
	var cam := Camera3D.new()
	cam.name = "GameplayCam"
	world.add_child(cam)
	cam.position = Vector3(0, 2, 5)
	cam.make_current()

	# Lighting the director snapshots + animates.
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var psky := ProceduralSkyMaterial.new()
	psky.sky_top_color = Color(0.9, 0.1, 0.1)
	psky.sky_horizon_color = Color(0.1, 0.9, 0.1)
	sky.sky_material = psky
	env.sky = sky
	env.ambient_light_color = Color(0.0, 1.0, 0.0)
	env.ambient_light_energy = 0.37
	env.fog_density = 0.0123
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(0.0, 0.0, 1.0)
	sun.light_energy = 3.3
	sun.shadow_enabled = false
	world.add_child(sun)
	sun.rotation_degrees = Vector3(-33.0, 71.0, 0.0)
	var orig := {
		"amb_c": env.ambient_light_color, "amb_e": env.ambient_light_energy, "fog_d": env.fog_density,
		"sky_top": psky.sky_top_color, "sky_hor": psky.sky_horizon_color,
		"sun_c": sun.light_color, "sun_e": sun.light_energy, "sun_sh": sun.shadow_enabled, "sun_b": sun.global_basis,
	}

	# Local player with Input + Avatar, a HUD and a through-walls Label3D.
	var player: Node3D = _make_script(FAKE_PLAYER_SRC).new()
	player.name = "1"
	player.add_to_group(&"player")
	world.add_child(player)
	var inp := Node.new()
	inp.name = "Input"
	player.add_child(inp)
	inp.set_process(true)
	inp.set_process_input(true)
	var avatar := Node3D.new()
	avatar.name = "Avatar"
	player.add_child(avatar)
	var hud_layer := CanvasLayer.new()
	world.add_child(hud_layer)
	var hud := Control.new()
	hud.name = "FakeHUD"
	hud.add_to_group(&"hud")
	hud_layer.add_child(hud)
	var tag := Label3D.new()
	tag.text = "[REST STOP]"
	tag.no_depth_test = true
	world.add_child(tag)
	tag.position = Vector3(300, 5, 300)   # far away: hidden only because of no_depth_test

	load(MOUNT_PATH).mount(world)
	var sync: Node = world.get_node_or_null("IntroSync")
	var dir: Node = world.get_node_or_null("CutsceneDirector")
	var ov: Node = world.get_node_or_null("CutsceneOverlay")
	if sync == null or dir == null:
		_check(false, "mount produced IntroSync + CutsceneDirector")
		quit(1)
		return
	if ov != null and ov.has_method(&"_project_font"):
		var fb: Font = ov.call(&"_project_font", &"bold")
		var fm_: Font = ov.call(&"_project_font", &"medium")
		_check(fb != null and fb != ThemeDB.fallback_font and fm_ != ThemeDB.fallback_font, "overlay uses the project UI font via FeStyle.font() (bold=%s)" % (fb.resource_path if fb != null else "null"))
	if not dir.has_method(&"get_shot_count") or int(dir.call(&"get_shot_count", INTRO_ID)) <= 0:
		print("INFO: real director has no intro_boiler_down; teardown test skipped")
		print("RESULT: %d passed, %d failed" % [_passes, _fails])
		quit(0)
		return
	sync.auto_trigger = false
	sync.poll_input = false
	sync.set_process(false)
	sync.player_count_override = 1
	sync.settings_override = {"skip_intro": false, "match_skip_intro": false}
	var fm: Node = _make_script(FAKE_MATCH_SRC).new()
	world.add_child(fm)
	sync.match_override = fm
	var fin: Array = []
	sync.intro_finished.connect(func(s: bool) -> void: fin.append(s))

	await process_frame
	var audio_baseline := _playing_audio_players()
	sync.host_start_intro()
	await process_frame
	_check(sync.is_playing() and bool(dir.call(&"is_playing")), "intro playing via IntroSync")
	var shot := -1
	var steps := 0
	while steps < 900 and bool(dir.call(&"is_playing")):
		shot = int(dir.call(&"get_current_shot_index"))
		if shot >= 2:
			break
		if dir.has_method(&"step_cutscene"):
			dir.call(&"step_cutscene", 0.1)
		sync.tick(0.1, false)
		steps += 1
		await process_frame
	# A little further into the shot (mid-shot, lines/SFX running).
	for i in 5:
		dir.call(&"step_cutscene", 0.1)
		sync.tick(0.1, false)
		await process_frame
	shot = int(dir.call(&"get_current_shot_index"))
	_check(shot >= 2 and bool(dir.call(&"is_playing")), "reached shot %d mid-intro" % shot)

	# --- during playback ---
	_check(world.find_child("CutsceneStage", true, false) != null, "during: CutsceneStage exists")
	_check(root.get_viewport().get_camera_3d() != cam, "during: cutscene camera is current")
	_check(not hud.visible or hud.has_method(&"set_cutscene_mode"), "during: HUD hidden")
	_check(not tag.visible, "during: no_depth_test Label3D hidden")
	_check(not avatar.visible, "during: Avatar hidden")
	_check(not inp.is_processing() and not inp.is_processing_input(), "during: player Input disabled")
	_check(not env.ambient_light_color.is_equal_approx(orig["amb_c"]) or not sun.light_color.is_equal_approx(orig["sun_c"]), "during: dawn lighting applied")
	_check(not get_root().get_tree().get_nodes_in_group(&"cinematic_playing").is_empty(), "during: cinematic_playing group populated")
	print("INFO: playing audio players during intro: %d (baseline %d)" % [_playing_audio_players(), audio_baseline])

	# --- skip (hold 0.9 s -> solo skip) ---
	var t := 0.0
	while t < 1.5 and not sync.is_done():
		sync.tick(0.05, true)
		t += 0.05
		await process_frame
	for i in 3:
		await process_frame
	_check(fin == [true], "skip: finished(was_skipped=true) after %.2f s hold" % t)
	_check(not bool(dir.call(&"is_playing")), "after: director stopped")
	_check(world.find_child("CutsceneStage", true, false) == null, "after: CutsceneStage freed")
	var audio_after := _playing_audio_players()
	_check(audio_after <= audio_baseline, "after: no leftover playing AudioStreamPlayers (%d, baseline %d)" % [audio_after, audio_baseline])
	_check(root.get_viewport().get_camera_3d() == cam, "after: gameplay camera restored")
	_check(hud.visible, "after: HUD visible again")
	_check(tag.visible, "after: Label3D visible again")
	_check(avatar.visible, "after: Avatar visible again")
	_check(inp.is_processing() and inp.is_processing_input(), "after: player Input re-enabled")
	_check(env.ambient_light_color.is_equal_approx(orig["amb_c"]) and is_equal_approx(env.ambient_light_energy, orig["amb_e"]) \
		and is_equal_approx(env.fog_density, orig["fog_d"]), "after: environment ambient/fog restored")
	_check(psky.sky_top_color.is_equal_approx(orig["sky_top"]) and psky.sky_horizon_color.is_equal_approx(orig["sky_hor"]), "after: procedural sky colours restored")
	_check(sun.light_color.is_equal_approx(orig["sun_c"]) and is_equal_approx(sun.light_energy, orig["sun_e"]) \
		and sun.shadow_enabled == orig["sun_sh"], "after: sun colour/energy/shadow restored")
	_check(sun.global_basis.is_equal_approx(orig["sun_b"]), "after: sun orientation restored")
	_check(get_root().get_tree().get_nodes_in_group(&"cinematic_playing").is_empty(), "after: no node left in cinematic_playing")
	if ov != null and ov.has_method(&"is_skip_hint_visible"):
		_check(not bool(ov.call(&"is_skip_hint_visible")), "after: skip hint hidden")
	_check((fm.calls as Array) == ["intro_finished"], "after: Match.intro_finished() once")

	world.queue_free()
	await process_frame
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
