extends SceneTree
## Cinematics: IntroSync <-> real Match (autoload/Match.gd) integration, single host (offline peer).
##  1. Match mounts, enters "intro" -> IntroSync auto-starts -> natural end -> Match.intro_finished() -> Match leaves intro.
##  2. Match.begin() mid-intro (e.g. INTRO_MAX_SEC safety) -> IntroSync ends locally as skipped (director stopped).
##  3. Match.skip_intro -> _enter_intro() emits intro then begin() -> IntroSync never plays.
## Uses the /root/Match autoload when present, else instantiates autoload/Match.gd. A stub director keeps it fast.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_intro_match.gd

const MATCH_PATH := "res://autoload/Match.gd"
const INTRO_SYNC_PATH := "res://gameplay/cinematics/IntroSync.gd"
const OVERLAY_PATH := "res://ui/CutsceneOverlay.gd"

const FAKE_DIRECTOR_SRC := """
extends Node
signal cutscene_started(cutscene_id: StringName)
signal cutscene_finished(cutscene_id: StringName, was_skipped: bool)
var playing := false
var plays := 0
var skips := 0
var cur: StringName = &\"\"
func play_cutscene(id: StringName, _ctx := {}) -> bool:
	playing = true
	plays += 1
	cur = id
	cutscene_started.emit(id)
	return true
func skip_cutscene() -> void:
	skips += 1
	if playing:
		playing = false
		cutscene_finished.emit(cur, true)
func is_playing() -> bool:
	return playing
func get_total_duration(_id := &\"\") -> float:
	return 60.0
func finish_naturally() -> void:
	playing = false
	cutscene_finished.emit(cur, false)
"""

const FAKE_PLAYER_SRC := """
extends Node3D
var peer_id := 1
func is_local() -> bool:
	return true
"""

var _fails: int = 0
var _passes: int = 0
var _m: Node
var _dir_script: GDScript
var _player_script: GDScript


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


func _run() -> void:
	_m = root.get_node_or_null("Match")
	if _m == null or not _m.has_method(&"mount_world"):
		var ms: Script = load(MATCH_PATH) if ResourceLoader.exists(MATCH_PATH) else null
		if ms == null:
			print("INFO: autoload/Match.gd not loadable; integration test skipped")
			print("RESULT: 0 passed, 0 failed")
			quit(0)
			return
		_m = ms.new()
		_m.name = "Match"
		root.add_child(_m)
		print("INFO: using a fresh autoload/Match.gd instance")
	else:
		print("INFO: using the /root/Match autoload")
	_m.manual_clock = true
	_m.expected_players_override = 1
	if &"auto_return_to_lobby" in _m:
		_m.auto_return_to_lobby = false
	_dir_script = _make_script(FAKE_DIRECTOR_SRC)
	_player_script = _make_script(FAKE_PLAYER_SRC)

	await _case_natural()
	await _case_begin_mid_intro()
	await _case_skip_intro()
	# Let Match finish unmounting the freed worlds before the engine shuts down.
	for i in 10:
		await process_frame
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


## World with a player, stub director, overlay and IntroSync (auto trigger, wired to the real Match).
func _rig(tag: String) -> Dictionary:
	var world := Node3D.new()
	world.name = "MatchWorld_" + tag
	root.add_child(world)
	var p: Node3D = _player_script.new()
	p.name = "1"
	p.add_to_group(&"player")
	world.add_child(p)
	var dir: Node = _dir_script.new()
	dir.name = "CutsceneDirector"
	world.add_child(dir)
	var ov: CanvasLayer = load(OVERLAY_PATH).new()
	world.add_child(ov)
	var sync: Node = load(INTRO_SYNC_PATH).new()
	sync.name = "IntroSync"
	sync.auto_trigger = true
	sync.poll_input = false
	sync.player_count_override = 1
	sync.match_override = _m
	sync.settings_override = {"skip_intro": false}
	sync.set_process(false)
	sync.setup(dir, ov)
	world.add_child(sync)
	var rec := {"finished": [], "hooks": []}
	sync.intro_finished.connect(func(s: bool) -> void: (rec["finished"] as Array).append(s))
	sync.match_hook_called.connect(func(m: StringName) -> void: (rec["hooks"] as Array).append(m))
	return {"world": world, "dir": dir, "sync": sync, "rec": rec}


func _mount_and_wait_intro(world: Node3D) -> void:
	_m.mount_world(world)
	var i := 0
	while _m.state == &"lobby" and i < 30:
		_m.step(1.0)
		i += 1
	await process_frame   # IntroSync's deferred start
	await process_frame


func _free(r: Dictionary) -> void:
	(r["world"] as Node).queue_free()
	await process_frame
	await process_frame


func _case_natural() -> void:
	var r := _rig("natural")
	await _mount_and_wait_intro(r["world"])
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	_check(_m.state == &"intro", "natural: Match entered 'intro' (state %s)" % _m.state)
	_check(sync.is_playing() and dir.plays == 1, "natural: IntroSync auto-started on Match.state_changed(intro)")
	_m.step(5.0)
	_check(_m.state == &"intro", "natural: Match holds 'intro' while the cinematic plays")
	dir.finish_naturally()
	await process_frame
	_check(r["rec"]["finished"] == [false], "natural: finished unskipped")
	_check(r["rec"]["hooks"] == [&"intro_finished"], "natural: Match.intro_finished() called (%s)" % [r["rec"]["hooks"]])
	_check(_m.state != &"intro" and _m.state != &"lobby", "natural: Match advanced past intro (state %s)" % _m.state)
	await _free(r)


func _case_begin_mid_intro() -> void:
	var r := _rig("begin")
	await _mount_and_wait_intro(r["world"])
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	_check(_m.state == &"intro" and sync.is_playing(), "begin-mid: intro playing")
	# Equivalent of INTRO_MAX_SEC safety / host forcing the match on.
	_m.step(float(_m.INTRO_MAX_SEC) + 1.0)
	await process_frame
	_check(_m.state != &"intro", "begin-mid: Match INTRO_MAX_SEC timeout advanced (state %s)" % _m.state)
	_check(sync.is_done() and r["rec"]["finished"] == [true], "begin-mid: IntroSync ended as skipped (%s)" % [r["rec"]["finished"]])
	_check(dir.skips >= 1 and not dir.playing, "begin-mid: director stopped (no intro over gameplay)")
	await _free(r)


func _case_skip_intro() -> void:
	var r := _rig("skip")
	_m.skip_intro = true
	await _mount_and_wait_intro(r["world"])
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	_check(_m.state != &"intro" and _m.state != &"lobby", "skip_intro: Match went intro -> begin() (state %s)" % _m.state)
	_check(dir.plays == 0 and not sync.is_playing(), "skip_intro: intro never played")
	_check(sync.is_done(), "skip_intro: IntroSync done (latched for this match)")
	_m.skip_intro = false
	await _free(r)
