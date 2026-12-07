extends SceneTree
## Exit-crash regression: quit while the Hail Purdue background render (6-11 s) and the boss music generator
## decks are live. MusicDirector.shutdown() (via AudioDirector tree exit) must cancel + join the render thread
## quickly and drain the generator playbacks; the process must exit 0 (no 0xC0000005, no
## "Thread object is being destroyed without its completion"). Soak: build/logs/audio/exit_soak.ps1 -Mode midrender.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_exit_midrender.gd

const Arr := preload("res://audio/music/HailPurdueArrangement.gd")

var fails := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if cond:
		passes += 1
	else:
		fails += 1


func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var ad: Node = root.get_node_or_null("AudioDirector")
	check(ad != null, "AudioDirector autoload present")
	if ad == null:
		quit(1)
		return
	for i in 3:
		await process_frame
	ad.call(&"set_music_state", &"boss", true)
	ad.call(&"set_boss_theme", &"carillon")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 600:
		await process_frame
	check(Arr.is_rendering(), "Hail Purdue render thread is in flight at quit time")
	var music: Node = ad.get("music")
	var res: Dictionary = music.call(&"debug_resources") if music != null else {}
	check(int(res.get("generators", 0)) > 0, "boss music generator deck is live at quit time (%s)" % [res])
	if OS.get_cmdline_user_args().has("--natural"):
		# soak mode: plain quit() with the render + decks live; teardown happens via tree exit only
		print("RESULT: %s (%d failures) natural quit" % ["PASS" if fails == 0 else "FAIL", fails])
		quit(1 if fails > 0 else 0)
		return
	var tq := Time.get_ticks_msec()
	if music != null and music.has_method(&"shutdown"):
		music.call(&"shutdown")   # the same call AudioDirector._exit_tree makes; timed here
	var dt := Time.get_ticks_msec() - tq
	check(not Arr.is_rendering(), "render thread joined by shutdown()")
	check(dt < 1500, "shutdown() returned in %d ms (< 1500: render cancelled, not waited out)" % dt)
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
