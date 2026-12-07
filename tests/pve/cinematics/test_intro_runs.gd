extends SceneTree
## Cinematics: the real CutsceneDirector plays &"intro_boiler_down" end-to-end (player_count 1 and 4).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_intro_runs.gd

const DIRECTOR_PATH := "res://world/CutsceneDirector.gd"
const OverlayScript := preload("res://ui/CutsceneOverlay.gd")
const INTRO_ID := &"intro_boiler_down"
const STEP := 1.0 / 30.0
const STEPS_PER_FRAME := 8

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


func _run() -> void:
	var overlay_ok := _test_overlay_api()
	_check(overlay_ok, "overlay: API self-test")
	await _play(1)
	await _play(4)
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


func _test_overlay_api() -> bool:
	var ov: CanvasLayer = OverlayScript.new()
	root.add_child(ov)
	var ok := true
	ov.show_letterbox(true, 0.5)
	ov.advance(0.25)
	var mid: float = ov.get_letterbox_amount()
	ov.advance(0.5)
	_check(mid > 0.3 and mid < 0.7 and is_equal_approx(ov.get_letterbox_amount(), 1.0), "overlay: letterbox animates in (mid %.2f)" % mid)
	_check(ov.get_letterbox_bar_height() > 1.0, "overlay: letterbox bars have height (%.1f px)" % ov.get_letterbox_bar_height())
	ov.show_subtitle("Prof. Witt", "Boiler up.", 1.0)
	_check(ov.get_subtitle_text() == "Boiler up." and ov.get_speaker_color("Prof. Witt") == ov.COL_GOLD, "overlay: Witt subtitle in gold")
	_check(ov.get_speaker_color("AURELIUS") == ov.COL_RED, "overlay: AURELIUS tag red")
	ov.advance(1.1)
	_check(ov.get_subtitle_text() == "", "overlay: timed subtitle auto-clears")
	var settings := root.get_node_or_null("Settings")
	if settings != null and settings.has_method(&"set_value"):
		settings.call(&"set_value", &"accessibility", &"subtitle_size", "large")
		ov.show_subtitle("Prof. Witt", "Bigger.", 0.0)
		var want_px: int = int(settings.call(&"get_subtitle_font_px")) if settings.has_method(&"get_subtitle_font_px") else int(round(ov.BASE_SUBTITLE_PX * 1.25))
		_check(ov.get_subtitle_font_size() == want_px, "overlay: subtitle_size=large uses Settings px (%d == %d)" % [ov.get_subtitle_font_size(), want_px])
		ov.advance(0.5)
		var bg: Control = ov.find_child("SubtitleBackground", true, false)
		settings.call(&"set_value", &"accessibility", &"subtitle_background", true)
		ov.advance(0.05)
		_check(bg != null and bg.visible and bg.size.x > 10.0, "overlay: subtitle_background=true draws a backing box")
		settings.call(&"set_value", &"accessibility", &"subtitle_background", false)
		ov.advance(0.05)
		_check(bg != null and not bg.visible, "overlay: subtitle_background=false hides the backing box")
		settings.call(&"set_value", &"accessibility", &"subtitle_background", true)
		settings.call(&"set_value", &"audio", &"subtitles", false)
		ov.show_subtitle("Prof. Witt", "Hidden.", 0.0)
		_check(not ov.is_subtitle_visible(), "overlay: audio.subtitles=false hides subtitles")
		settings.call(&"set_value", &"audio", &"subtitles", true)
		settings.call(&"set_value", &"accessibility", &"subtitle_size", "medium")
	ov.show_subtitle("AURELIUS PA", "Attention. Four unenrolled entities detected.", 0.0)
	ov.show_title_card("Boiler Down", "Take back campus", 2.5)
	ov.advance(0.1)
	_check(ov.is_title_card_visible() and ov.get_title_text() == "Boiler Down", "overlay: title card visible")
	for i in 10:
		ov.advance(1.0 / 60.0)   # t = 0.1 + 10/60 ~= 0.27 s
	ov.advance(0.12)             # t ~= 0.39 s
	_check(ov.get_title_alpha() >= 0.999, "overlay: title fully opaque within 0.4 s (alpha %.3f)" % ov.get_title_alpha())
	var tr: Rect2 = ov.get_title_rect()
	var sr: Rect2 = ov.get_subtitle_rect()
	_check(tr.size.y > 0.0 and (sr.size.y <= 0.0 or not tr.intersects(sr)), "overlay: subtitle does not overlap title (title %s, sub %s)" % [tr, sr])
	ov.advance(1.0)
	_check(ov.get_title_alpha() >= 0.999, "overlay: title holds fully opaque (alpha %.3f)" % ov.get_title_alpha())
	ov.advance(1.2)
	_check(not ov.is_title_card_visible(), "overlay: title card ends")
	ov.clear_subtitle()
	ov.set_skip_hint_visible(true)
	ov.set_skip_progress(0.5)
	ov.set_skip_votes(1, 3)
	_check(ov.is_skip_hint_visible() and ov.get_skip_progress() == 0.5 and ov.get_skip_votes_text() == "Skip votes 1/3", "overlay: skip hint/progress/votes")
	ov.fade_to_black(0.4)
	ov.advance(0.4)
	_check(is_equal_approx(ov.get_fade_alpha(), 1.0), "overlay: fade_to_black")
	ov.fade_from_black(0.4)
	ov.advance(0.4)
	_check(ov.get_fade_alpha() == 0.0, "overlay: fade_from_black")
	ov.show_letterbox(true, 0.0)
	ov.reset_overlay()
	var lb0: float = ov.get_letterbox_amount()
	ov.advance(0.25)
	var lb_mid: float = ov.get_letterbox_amount()
	ov.advance(0.3)
	_check(lb0 > 0.99 and lb_mid > 0.2 and lb_mid < 0.8 and ov.get_letterbox_amount() == 0.0 and not ov.is_skip_hint_visible(),
			"overlay: reset_overlay() tweens the letterbox off (%.2f -> %.2f -> %.2f), skip UI gone at once" % [lb0, lb_mid, ov.get_letterbox_amount()])
	_check(not ov.is_overlay_active(), "overlay: reset hides all after the bars tween off")
	ov.show_letterbox(true, 0.0)
	ov.show_subtitle("WITT", "x", 0.0)
	ov.reset_overlay(true)
	_check(not ov.is_overlay_active() and ov.get_letterbox_amount() == 0.0, "overlay: reset_overlay(true) hides all immediately")
	ov.queue_free()
	return ok


func _play(player_count: int) -> void:
	var tag := "pc=%d" % player_count
	var world := Node3D.new()
	world.name = "IntroWorld%d" % player_count
	root.add_child(world)
	var cam := Camera3D.new()
	cam.name = "GameplayCam"
	world.add_child(cam)
	cam.position = Vector3(0, 2, 6)
	cam.make_current()
	var script: Script = load(DIRECTOR_PATH)
	if script == null:
		_check(false, "%s: load CutsceneDirector" % tag)
		return
	var dir: Node = script.new()
	dir.name = "CutsceneDirector"
	world.add_child(dir)
	if dir.has_method(&"setup"):
		dir.call(&"setup", world, null, null)
	var ov: CanvasLayer = OverlayScript.new()
	world.add_child(ov)
	if dir.has_method(&"set_overlay"):
		dir.call(&"set_overlay", ov)
	var started: Array = []
	var finished: Array = []
	if dir.has_signal(&"cutscene_started"):
		dir.connect(&"cutscene_started", func(id: StringName) -> void: started.append(id))
	if dir.has_signal(&"cutscene_finished"):
		dir.connect(&"cutscene_finished", func(id: StringName, s: bool) -> void: finished.append([id, s]))

	var total := 0.0
	if dir.has_method(&"get_total_duration"):
		total = float(dir.call(&"get_total_duration", INTRO_ID, player_count))
	var shots := int(dir.call(&"get_shot_count", INTRO_ID, player_count)) if dir.has_method(&"get_shot_count") else -1
	print("INFO: %s total_duration=%.2f shots=%d" % [tag, total, shots])
	var ok: bool = bool(dir.call(&"play_cutscene", INTRO_ID, {"player_count": player_count, "start_offset_sec": 0.0}))
	_check(ok, "%s: play_cutscene(intro_boiler_down) returned true" % tag)
	_check(started == [INTRO_ID], "%s: cutscene_started emitted" % tag)
	if not ok:
		print("INFO: %s director refused intro_boiler_down (Worker A rewrite pending?) - skipping dependent checks" % tag)
		world.queue_free()
		await process_frame
		return
	await process_frame
	_check(root.get_viewport().get_camera_3d() != cam, "%s: cutscene camera is current during playback" % tag)

	var t := 0.0
	var limit := (total if total > 0.0 else 180.0) + 30.0
	var saw_subtitle := false
	var saw_letterbox := false
	var max_shot := -1
	while finished.is_empty() and t < limit:
		for i in STEPS_PER_FRAME:
			if dir.has_method(&"step_cutscene"):
				dir.call(&"step_cutscene", STEP)
			t += STEP
			if ov.get_subtitle_text() != "":
				saw_subtitle = true
			if ov.get_letterbox_amount() > 0.5:
				saw_letterbox = true
			if dir.has_method(&"get_current_shot_index"):
				max_shot = maxi(max_shot, int(dir.call(&"get_current_shot_index")))
			if not finished.is_empty():
				break
		await process_frame
	for i in 10:
		await process_frame
	print("INFO: %s finished after %.2f s simulated, max shot index %d" % [tag, t, max_shot])
	_check(finished.size() == 1 and finished[0][0] == INTRO_ID and finished[0][1] == false, "%s: cutscene_finished(intro, was_skipped=false) (got %s)" % [tag, finished])
	_check(total <= 0.0 or absf(t - total) < maxf(3.0, total * 0.1), "%s: ran for ~total_duration (%.1f vs %.1f)" % [tag, t, total])
	_check(shots <= 0 or max_shot >= shots - 1, "%s: reached last shot (%d/%d)" % [tag, max_shot + 1, shots])
	_check(saw_letterbox, "%s: director drove overlay letterbox" % tag)
	_check(saw_subtitle, "%s: director showed subtitles on overlay" % tag)
	_check(not bool(dir.call(&"is_playing")), "%s: director not playing after finish" % tag)
	_check(root.get_viewport().get_camera_3d() == cam, "%s: gameplay camera restored" % tag)
	world.queue_free()
	await process_frame
