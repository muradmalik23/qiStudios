extends SceneTree
## Headless test for cinematics actors (Worker B).
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/cinematics/test_witt_actor.gd

const WITT := "res://gameplay/cinematics/WittActor.gd"
const SQUAD := "res://gameplay/cinematics/SquadStandIn.gd"
const LINES := "res://gameplay/cinematics/IntroLines.gd"

var _fails: Array[String] = []
var _checks := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails.append(msg)
		print("  FAIL: ", msg)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lines_s: Script = load(LINES)
	var witt_s: Script = load(WITT)
	var squad_s: Script = load(SQUAD)
	_check(lines_s != null and lines_s.can_instantiate(), "IntroLines loads")
	_check(witt_s != null and witt_s.can_instantiate(), "WittActor loads")
	_check(squad_s != null and squad_s.can_instantiate(), "SquadStandIn loads")
	if not _fails.is_empty():
		_done()
		return

	# ---- IntroLines ----
	for pc in range(1, 6):
		var lines: Array = lines_s.get_lines(pc)
		var ids: Array = lines.map(func(l): return String(l["id"]))
		_check(ids.has("witt_intro_solo_petebot") == (pc == 1), "solo line only for pc=1 (pc=%d)" % pc)
		_check(ids.has("aurelius_count_%d" % pc), "aurelius count id for pc=%d" % pc)
		_check(lines.size() == (12 if pc == 1 else 11), "line count pc=%d got %d" % [pc, lines.size()])
		for l: Dictionary in lines:
			for k in ["id", "speaker", "speaker_name", "text", "dur", "stream_path", "env", "radio"]:
				_check(l.has(k), "line %s has key %s" % [l.get("id"), k])
			_check(float(l["dur"]) > 0.5, "dur > 0.5 for %s" % l["id"])
			_check(String(l["stream_path"]) != "" and ResourceLoader.exists(l["stream_path"]),
					"stream exists for %s" % l["id"])
			if l["speaker"] == &"witt":
				var env: PackedFloat32Array = l["env"]
				_check(env.size() > int(float(l["dur"]) * 30.0 * 0.8), "env length for %s (%d)" % [l["id"], env.size()])
			var st: AudioStream = load(l["stream_path"]) if l["stream_path"] != "" else null
			if st:
				_check(absf(st.get_length() - float(l["dur"])) < 0.15,
						"stream length %.2f ~ dur %.2f for %s" % [st.get_length(), l["dur"], l["id"]])
		var radio_ids: Array = lines.filter(func(l): return l["radio"]).map(func(l): return String(l["id"]))
		_check(radio_ids == ["witt_intro_02_radio"], "only line 02 is radio (pc=%d)" % pc)
		print("pc=%d lines=%d total=%.1fs" % [pc, lines.size(), lines_s.get_total_duration(pc)])

	# ---- WittActor ----
	var witt: Node3D = witt_s.new()
	root.add_child(witt)
	witt.build()
	witt.set_auto_advance(false)
	print("witt is_glb=", witt.is_glb, " face=", witt.get_face_metrics())
	_check(witt.is_glb, "Witt uses the GLB model")
	for p in [&"slide_rule", &"radio", &"chalk_bag"]:
		_check(witt.get_prop(p) != null, "prop %s exists" % p)
	var hp: Vector3 = witt.get_head_position()
	_check(hp.y > 1.4 and hp.y < 2.0, "head height sane (%.2f)" % hp.y)
	witt.set_look_target(Vector3(0, 30, 10))

	var line: Dictionary = lines_s.get_lines(4)[1]
	witt.play_line(line)
	var max_open := 0.0
	for i in 90:
		witt.advance(1.0 / 30.0)
		max_open = maxf(max_open, witt.get_mouth_open())
	_check(witt.is_talking(), "talking mid-line")
	_check(max_open > 0.2, "mouth opened (max %.2f)" % max_open)
	witt.stop_talking()
	witt.advance(0.5)
	_check(witt.get_mouth_open() < 0.1, "mouth closes after stop (%.2f)" % witt.get_mouth_open())

	var finished: Array = []
	witt.gesture_finished.connect(func(g): finished.append(g))
	for g: StringName in witt_s.GESTURES:
		witt.play_gesture(g)
		var d: float = witt.get_gesture_duration(g)
		var t := 0.0
		while t < d + 0.3:
			witt.advance(1.0 / 30.0)
			t += 1.0 / 30.0
	print("gestures finished: ", finished)
	_check(finished.size() >= witt_s.GESTURES.size() - 1, "gestures finish (%d)" % finished.size())

	# fallback (procedural) path
	var line_env: PackedFloat32Array = witt_s.text_to_envelope("Hello there, students.", 2.0)
	_check(line_env.size() >= 55, "text_to_envelope size")
	var sr: Node3D = witt.release_prop(&"slide_rule", root)
	_check(sr != null and sr.get_parent() == root, "release_prop reparents")

	# ---- SquadStandIn ----
	for i in 5:
		var s: Node3D = squad_s.new()
		root.add_child(s)
		s.position = Vector3(i * 1.2, 0, 3)
		s.build(i)
		s.set_auto_advance(false)
		for pose in [&"idle", &"look_up", &"draw_weapon"]:
			s.play_pose(pose)
			for f in 30:
				s.advance(1.0 / 30.0)
		_check(s.get_weapon() != null, "squad %d weapon" % i)
		var sh: Vector3 = s.get_head_position()
		_check(sh.y > 1.3 and sh.y < 2.0, "squad %d head height (%.2f)" % [i, sh.y])
	_done()


func _done() -> void:
	if _fails.is_empty():
		print("TEST_WITT_ACTOR PASS (%d checks)" % _checks)
		quit(0)
	else:
		print("TEST_WITT_ACTOR FAIL (%d/%d failed)" % [_fails.size(), _checks])
		quit(1)
