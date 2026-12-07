extends SceneTree
## Cinematics: IntroSync skip / vote / skip_intro logic + mount + real-director solo skip.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_intro_skip.gd

const IntroSyncScript := preload("res://gameplay/cinematics/IntroSync.gd")
const OverlayScript := preload("res://ui/CutsceneOverlay.gd")
const MOUNT_PATH := "res://gameplay/mounts/cinematic_mount.gd"
const INTRO_ID := &"intro_boiler_down"

const FAKE_DIRECTOR_SRC := """
extends Node
signal cutscene_started(cutscene_id: StringName)
signal cutscene_finished(cutscene_id: StringName, was_skipped: bool)
var playing := false
var plays := 0
var skips := 0
var last_ctx := {}
var cur: StringName = &\"\"
var prepares := 0
var discards := 0
func prepare(_id: StringName, _ctx := {}) -> void:
	prepares += 1
func discard_prepared() -> void:
	discards += 1
func play_cutscene(id: StringName, ctx := {}) -> bool:
	playing = true
	plays += 1
	last_ctx = ctx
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

const FAKE_MATCH_SRC := """
extends Node
var calls: Array = []
func intro_finished() -> void:
	calls.append(\"intro_finished\")
func begin() -> void:
	calls.append(\"begin\")
"""

## Match stand-in with the real Match.gd surface: state_changed signal, state, skip_intro, intro_finished/begin.
const FAKE_MATCH2_SRC := """
extends Node
signal state_changed(state)
var state: StringName = &\"intro\"
var skip_intro := false
var calls: Array = []
func intro_finished() -> void:
	calls.append(\"intro_finished\")
	if state == &\"intro\":
		set_state(&\"sector\")
func begin() -> void:
	calls.append(\"begin\")
	set_state(&\"sector\")
func set_state(s: StringName) -> void:
	state = s
	state_changed.emit(s)
"""

var _fails: int = 0
var _passes: int = 0
var _fake_dir_script: GDScript
var _fake_match_script: GDScript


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
	var s := GDScript.new()
	s.source_code = src
	var err := s.reload()
	if err != OK:
		push_error("fake script reload failed: %d" % err)
	return s


func _run() -> void:
	_fake_dir_script = _make_script(FAKE_DIRECTOR_SRC)
	_fake_match_script = _make_script(FAKE_MATCH_SRC)
	await _test_solo_hold()
	await _test_votes_three()
	await _test_votes_disconnect()
	await _test_skip_intro_solo()
	await _test_skip_intro_mp_autovote()
	await _test_match_config_skip()
	await _test_natural_finish()
	await _test_pending_skip_discards()
	await _test_short_lead_begins_from_tick()
	await _test_match_past_intro()
	await _test_match_skip_intro_flag()
	await _test_match_leaves_intro_while_playing()
	await _test_lobby_resets_latch()
	await _test_auto_trigger_on_state()
	await _test_auto_trigger_skip_intro_begin()
	await _test_mount()
	await _test_real_director_solo_skip()
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


## Builds world + fake director + overlay + IntroSync (manual tick, no auto trigger).
func _rig(player_count: int, skip_pref: bool, match_skip := false) -> Dictionary:
	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	var dir: Node = _fake_dir_script.new()
	dir.name = "CutsceneDirector"
	world.add_child(dir)
	var ov: CanvasLayer = OverlayScript.new()
	world.add_child(ov)
	var fm: Node = _fake_match_script.new()
	world.add_child(fm)
	var sync: Node = IntroSyncScript.new()
	sync.name = "IntroSync"
	sync.auto_trigger = false
	sync.poll_input = false
	sync.player_count_override = player_count
	sync.match_override = fm
	sync.settings_override = {"skip_intro": skip_pref, "match_skip_intro": match_skip}
	sync.set_process(false)
	sync.setup(dir, ov)
	world.add_child(sync)
	var rec := {"finished": [], "votes": []}
	sync.intro_finished.connect(func(s: bool) -> void: (rec["finished"] as Array).append(s))
	sync.skip_votes_changed.connect(func(v: int, n: int) -> void: (rec["votes"] as Array).append([v, n]))
	return {"world": world, "dir": dir, "ov": ov, "match": fm, "sync": sync, "rec": rec}


func _free_rig(r: Dictionary) -> void:
	(r["world"] as Node).queue_free()
	await process_frame


func _test_solo_hold() -> void:
	var r := _rig(1, false)
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	var ov: CanvasLayer = r["ov"]
	sync.host_start_intro()
	_check(sync.is_playing() and dir.plays == 1, "solo: host_start_intro plays immediately offline")
	_check(int(dir.last_ctx.get("player_count", 0)) == 1, "solo: context player_count=1")
	_check(ov.is_skip_hint_visible(), "solo: skip hint shown")
	_check(sync.is_in_group(&"cinematic_playing"), "solo: IntroSync in group cinematic_playing while playing")
	for i in 5:
		sync.tick(0.1, true)
	_check(sync.is_playing() and absf(ov.get_skip_progress() - 0.625) < 0.02, "solo: 0.5 s hold -> progress ~0.62, still playing (got %.3f)" % ov.get_skip_progress())
	sync.tick(0.1, false)
	_check(ov.get_skip_progress() == 0.0 and not sync.has_voted(), "solo: release resets hold")
	for i in 9:
		sync.tick(0.1, true)
	var fin: Array = r["rec"]["finished"]
	_check(fin.size() == 1 and fin[0] == true, "solo: 0.9 s hold -> intro_finished(was_skipped=true) (got %s)" % [fin])
	_check(dir.skips == 1 and not dir.playing, "solo: director.skip_cutscene called once")
	_check((r["match"].calls as Array) == ["intro_finished"], "solo: host called Match.intro_finished() once (got %s)" % [r["match"].calls])
	_check(not ov.is_skip_hint_visible(), "solo: skip hint hidden after finish")
	_check(not sync.is_in_group(&"cinematic_playing"), "solo: left group cinematic_playing after finish")
	await _free_rig(r)


func _test_votes_three() -> void:
	var r := _rig(3, false)
	var sync: Node = r["sync"]
	sync.host_start_intro()
	_check(sync.is_playing(), "vote3: playing")
	var trig1: bool = sync.register_vote(2)
	_check(not trig1 and sync.get_skip_votes() == 1 and sync.get_votes_needed() == 2, "vote3: 1 vote of 3 -> no skip, needed=2")
	_check(r["ov"].get_skip_votes_text() == "Skip votes 1/2", "vote3: overlay shows 'Skip votes 1/2' (got '%s')" % r["ov"].get_skip_votes_text())
	sync.register_vote(2)
	_check(sync.get_skip_votes() == 1 and sync.is_playing(), "vote3: duplicate vote ignored")
	var trig2: bool = sync.register_vote(3)
	_check(trig2 and not sync.is_playing(), "vote3: 2 votes of 3 -> skip")
	var fin: Array = r["rec"]["finished"]
	_check(fin == [true], "vote3: finished was_skipped=true")
	_check((r["rec"]["votes"] as Array).size() >= 2, "vote3: vote counts broadcast (%s)" % [r["rec"]["votes"]])
	await _free_rig(r)


func _test_votes_disconnect() -> void:
	var r := _rig(4, false)
	var sync: Node = r["sync"]
	sync.host_start_intro()
	sync.register_vote(2)
	sync.register_vote(3)
	_check(sync.is_playing() and sync.get_votes_needed() == 3, "disc: 2 of 4 -> no skip, needed=3")
	sync.player_count_override = 3
	var trig: bool = sync.handle_peer_left(4)
	_check(trig and not sync.is_playing(), "disc: non-voter leaves (4->3) -> 2 of 3 skips")
	await _free_rig(r)
	var r2 := _rig(3, false)
	var s2: Node = r2["sync"]
	s2.host_start_intro()
	s2.register_vote(2)
	s2.player_count_override = 2
	s2.handle_peer_left(2)
	_check(s2.is_playing() and s2.get_skip_votes() == 0, "disc: voter leaves -> vote dropped, still playing")
	await _free_rig(r2)


func _test_skip_intro_solo() -> void:
	var r := _rig(1, true)
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	sync.host_start_intro()
	_check(dir.plays == 0, "skip_intro solo: director never played")
	_check(sync.is_done() and r["rec"]["finished"] == [true], "skip_intro solo: finished(skipped) immediately")
	_check((r["match"].calls as Array) == ["intro_finished"], "skip_intro solo: Match.intro_finished() called")
	await _free_rig(r)


func _test_skip_intro_mp_autovote() -> void:
	var r := _rig(3, true)
	var sync: Node = r["sync"]
	sync.host_start_intro()
	_check(r["dir"].plays == 1 and sync.is_playing(), "skip_intro MP: still plays for the squad")
	_check(sync.has_voted() and sync.get_skip_votes() == 1, "skip_intro MP: host auto-voted (1/2)")
	await _free_rig(r)


func _test_match_config_skip() -> void:
	var r := _rig(3, false, true)
	var sync: Node = r["sync"]
	sync.host_start_intro()
	_check(r["dir"].plays == 0 and sync.is_done(), "match_config.skip_intro: not played")
	_check((r["match"].calls as Array) == ["intro_finished"], "match_config.skip_intro: Match hook called")
	await _free_rig(r)


func _test_natural_finish() -> void:
	var r := _rig(2, false)
	var sync: Node = r["sync"]
	sync.host_start_intro()
	r["dir"].finish_naturally()
	_check(r["rec"]["finished"] == [false] and sync.is_done(), "natural: finished(was_skipped=false)")
	_check((r["match"].calls as Array) == ["intro_finished"], "natural: Match.intro_finished() once")
	sync.host_start_intro()
	_check(r["dir"].plays == 1, "natural: once per match (second start ignored)")
	await _free_rig(r)


func _test_mount() -> void:
	var world := Node3D.new()
	world.name = "MountWorld"
	root.add_child(world)
	var mount_script: Script = load(MOUNT_PATH)
	mount_script.mount(world)
	var sync := world.get_node_or_null("IntroSync")
	if sync != null:
		sync.auto_trigger = false
	_check(sync != null, "mount: world/IntroSync created")
	_check(world.get_node_or_null("CutsceneOverlay") is CanvasLayer, "mount: world/CutsceneOverlay created")
	_check(world.get_node_or_null("CutsceneDirector") != null, "mount: world/CutsceneDirector created")
	mount_script.mount(world)
	var n := 0
	for c in world.get_children():
		if String(c.name).begins_with("IntroSync"):
			n += 1
	_check(n == 1, "mount: idempotent (one IntroSync after 2 mounts)")
	if sync != null:
		_check(sync.director == world.get_node_or_null("CutsceneDirector"), "mount: IntroSync wired to director")
	world.queue_free()
	await process_frame


func _test_real_director_solo_skip() -> void:
	var world := Node3D.new()
	world.name = "RealWorld"
	root.add_child(world)
	var cam := Camera3D.new()
	cam.name = "GameplayCam"
	world.add_child(cam)
	cam.position = Vector3(0, 2, 5)
	cam.make_current()
	var mount_script: Script = load(MOUNT_PATH)
	mount_script.mount(world)
	var sync: Node = world.get_node_or_null("IntroSync")
	var dir: Node = world.get_node_or_null("CutsceneDirector")
	if sync == null or dir == null:
		_check(false, "real: mount produced IntroSync + director")
		world.queue_free()
		return
	sync.auto_trigger = false
	sync.poll_input = false
	sync.set_process(false)   # we drive tick() manually; _process would reset the hold with held=false
	sync.player_count_override = 1
	sync.settings_override = {"skip_intro": false, "match_skip_intro": false}
	var fm: Node = _fake_match_script.new()
	world.add_child(fm)
	sync.match_override = fm
	var fin: Array = []
	sync.intro_finished.connect(func(s: bool) -> void: fin.append(s))
	sync.host_start_intro()
	await process_frame
	var playing: bool = dir.has_method(&"is_playing") and bool(dir.call(&"is_playing"))
	_check(playing and sync.is_playing(), "real: CutsceneDirector plays intro_boiler_down via IntroSync")
	if not playing:
		print("INFO: real director did not start intro_boiler_down (Worker A rewrite pending?) - skipping dependent checks")
		world.queue_free()
		await process_frame
		return
	_check(get_root().get_viewport().get_camera_3d() != cam, "real: cutscene camera took over")
	# Play ~2 s, then hold skip 0.9 s.
	for i in 20:
		if dir.has_method(&"step_cutscene"):
			dir.call(&"step_cutscene", 0.1)
		sync.tick(0.1, false)
		await process_frame
	var t := 0.0
	while t < 1.5 and not sync.is_done():
		sync.tick(0.05, true)
		t += 0.05
		await process_frame
	for i in 10:
		await process_frame
	_check(fin == [true], "real: hold-skip -> finished(was_skipped=true) after %.2f s held (got %s)" % [t, fin])
	_check(t <= 1.0, "real: skip happened quickly (<=1.0 s held)")
	_check(not bool(dir.call(&"is_playing")), "real: director stopped")
	_check(get_root().get_viewport().get_camera_3d() == cam, "real: gameplay camera restored")
	_check((fm.calls as Array) == ["intro_finished"], "real: Match.intro_finished() called")
	world.queue_free()
	await process_frame


# ----------------------------------------------------------------------------------------------
# Review fixes (P1-1..P1-3, P2): Match state handling, prepare/discard, lobby reset, auto trigger.
# ----------------------------------------------------------------------------------------------

## Like _rig but with the Match2 stand-in (state_changed signal) assigned BEFORE add_child (connected in _ready).
func _rig2(player_count: int, match_state: StringName, auto: bool = false) -> Dictionary:
	var world := Node3D.new()
	world.name = "TestWorld2"
	root.add_child(world)
	var dir: Node = _fake_dir_script.new()
	dir.name = "CutsceneDirector"
	world.add_child(dir)
	var ov: CanvasLayer = OverlayScript.new()
	world.add_child(ov)
	var fm: Node = _make_script(FAKE_MATCH2_SRC).new()
	fm.state = match_state
	world.add_child(fm)
	var sync: Node = IntroSyncScript.new()
	sync.name = "IntroSync"
	sync.auto_trigger = auto
	sync.poll_input = false
	sync.verbose = false
	sync.player_count_override = player_count
	sync.match_override = fm
	sync.settings_override = {"skip_intro": false}   # Match.skip_intro is read from the Match node
	sync.set_process(false)
	sync.setup(dir, ov)
	world.add_child(sync)
	var rec := {"finished": [], "votes": []}
	sync.intro_finished.connect(func(s: bool) -> void: (rec["finished"] as Array).append(s))
	return {"world": world, "dir": dir, "ov": ov, "match": fm, "sync": sync, "rec": rec}


func _test_pending_skip_discards() -> void:
	var r := _rig2(2, &"intro")
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	sync._rpc_start_intro(1.0, 2, 0.0, 0)
	_check(sync.is_pending() and dir.prepares == 1 and dir.plays == 0, "pending: start with lead -> PENDING, prepare() once, not played")
	sync._rpc_skip()
	_check(sync.is_done() and r["rec"]["finished"] == [true], "pending: skip during PENDING -> finished(skipped)")
	_check(dir.discards == 1 and dir.plays == 0, "pending: discard_prepared() called once, never played (discards=%d)" % dir.discards)
	_check((r["match"].calls as Array) == ["intro_finished"], "pending: Match.intro_finished() once (%s)" % [r["match"].calls])
	await _free_rig(r)


func _test_short_lead_begins_from_tick() -> void:
	var r := _rig2(1, &"intro")
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	sync._rpc_start_intro(0.05, 1, 0.0, 0)
	_check(sync.is_pending(), "lead: PENDING right after start")
	sync.tick(0.016, false)
	_check(sync.is_pending() and dir.plays == 0, "lead: no begin in the prepare frame / before the deadline")
	await create_timer(0.1).timeout
	await process_frame
	sync.tick(0.016, false)
	_check(sync.is_playing() and dir.plays == 1 and dir.discards == 0, "lead: begins from tick() after the deadline, stage kept")
	var off := float(dir.last_ctx.get("start_offset_sec", 0.0))
	_check(off >= 0.0 and off < 0.25, "lead: lateness turned into start_offset_sec (%.3f)" % off)
	await _free_rig(r)


func _test_match_past_intro() -> void:
	var r := _rig2(2, &"sector")
	var sync: Node = r["sync"]
	sync.host_start_intro()
	_check(r["dir"].plays == 0 and sync.is_done() and r["rec"]["finished"] == [true], "P1-1: Match already in 'sector' -> intro not played")
	await _free_rig(r)


func _test_match_skip_intro_flag() -> void:
	var r := _rig2(3, &"intro")
	r["match"].skip_intro = true
	var sync: Node = r["sync"]
	sync.host_start_intro()
	_check(r["dir"].plays == 0 and sync.is_done(), "P1-1: Match.skip_intro (MP) -> intro not played")
	_check((r["match"].calls as Array) == ["intro_finished"], "P1-1: Match.skip_intro -> Match hook called once")
	await _free_rig(r)


func _test_match_leaves_intro_while_playing() -> void:
	var r := _rig2(2, &"intro")
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	sync.host_start_intro()
	_check(sync.is_playing(), "P1-1: playing")
	r["match"].set_state(&"sector")   # e.g. Match INTRO_MAX_SEC timeout -> begin()
	_check(sync.is_done() and r["rec"]["finished"] == [true], "P1-1: Match left intro mid-play -> finished(skipped)")
	_check(dir.skips == 1 and not dir.playing, "P1-1: director.skip_cutscene() called (camera restored)")
	await _free_rig(r)


func _test_lobby_resets_latch() -> void:
	var r := _rig2(1, &"intro")
	var sync: Node = r["sync"]
	var dir: Node = r["dir"]
	sync.host_start_intro()
	dir.finish_naturally()
	_check(sync.is_done(), "P2: first match intro done")
	r["match"].set_state(&"lobby")
	_check(not sync.is_done() and not sync.is_playing(), "P2: Match back to lobby -> latch reset (idle)")
	r["match"].state = &"intro"
	sync.host_start_intro()
	_check(sync.is_playing() and dir.plays == 2, "P2: next match plays the intro again (plays=%d)" % dir.plays)
	await _free_rig(r)


func _test_auto_trigger_on_state() -> void:
	var r := _rig2(1, &"lobby", true)
	var sync: Node = r["sync"]
	r["match"].set_state(&"intro")
	_check(not sync.is_playing(), "auto: start deferred (not in the emit call)")
	await process_frame
	_check(sync.is_playing() and r["dir"].plays == 1, "auto: Match.state_changed(intro) -> intro plays")
	await _free_rig(r)


func _test_auto_trigger_skip_intro_begin() -> void:
	# Match._enter_intro with skip_intro: emits intro, then begin() -> sector in the same call.
	var r := _rig2(1, &"lobby", true)
	var sync: Node = r["sync"]
	r["match"].set_state(&"intro")
	r["match"].set_state(&"sector")
	await process_frame
	_check(r["dir"].plays == 0 and not sync.is_playing(), "auto: intro immediately followed by sector -> not played")
	await _free_rig(r)
