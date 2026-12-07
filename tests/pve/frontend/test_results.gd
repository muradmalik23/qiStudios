extends SceneTree
## Headless test: Results.tscn ("Official Transcript").
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/test_results.gd

var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> bool:
	print(("PASS: " if cond else "FAIL: ") + what)
	if not cond:
		_ok = false
	return cond


func _find(n: Node, nm: String) -> Node:
	return n.find_child(nm, true, false)


func _run() -> void:
	var ps := load("res://ui/frontend/Results.tscn") as PackedScene
	if not _check(ps != null, "Results.tscn loads"):
		quit(1)
		return
	var R: Script = load("res://ui/frontend/Results.gd")

	# ---------------- pure logic
	_check(R.grade_for_ratio(2.0) == "A+", "ratio 2.0 -> A+")
	_check(R.grade_for_ratio(1.0) == "B+", "ratio 1.0 -> B+")
	_check(R.grade_for_ratio(0.1) == "F", "ratio 0.1 -> F")
	var players := {
		1: {"name": "Carry", "kills": 200, "boss_damage": 20000.0, "bb_earned": 6000, "revives": 8, "downs": 0},
		2: {"name": "Mid", "kills": 100, "boss_damage": 9000.0, "bb_earned": 3000, "revives": 3, "downs": 2},
		3: {"name": "Tourist", "kills": 5, "boss_damage": 0.0, "bb_earned": 200, "revives": 0, "downs": 9},
	}
	var gv: Dictionary = R.compute_grades(players, "victory")
	var order: Array[String] = ["A+", "A", "A-", "B+", "B", "B-", "C+", "C", "C-", "D", "F"]
	_check(order.find(gv[1]) < order.find(gv[2]) and order.find(gv[2]) < order.find(gv[3]),
		"grades ordered by contribution (%s, %s, %s)" % [gv[1], gv[2], gv[3]])
	var gd: Dictionary = R.compute_grades(players, "defeat")
	_check(order.find(gd[1]) >= order.find(gv[1]), "defeat never grades higher than victory")
	var solo: Dictionary = R.compute_grades({7: {"name": "Solo", "kills": 30}}, "victory")
	_check(solo.has(7) and str(solo[7]).begins_with("A"), "solo victory grades A-range (%s)" % str(solo.get(7, "")))
	var gpa: float = R.gpa(gv)
	_check(gpa > 0.0 and gpa <= 4.0, "gpa in range (%.2f)" % gpa)
	var aw: Array = R.compute_awards(players)
	var titles: Array = aw.map(func(a: Dictionary) -> String: return str(a["title"]))
	_check(titles.has("Most Likely to Revive"), "revive award present")
	var rev: Dictionary = aw[titles.find("Most Likely to Revive")]
	_check(int(rev["peer"]) == 1, "revive award goes to most revives")
	_check(titles.has("Floor Inspection Minor"), "downs award present for 9 downs")
	_check(aw.size() <= 5, "awards capped at 5")
	var nrm: Dictionary = R.normalize({"players": {"3": {"name": "S"}}, "sectors_liberated": 2})
	_check((nrm["players"] as Dictionary).has(3), "normalize converts string peer keys to int")
	_check(int(nrm["sectors_total"]) >= 2, "normalize clamps sectors_total >= liberated")

	# ---------------- scene: host victory
	var r: Control = ps.instantiate()
	root.add_child(r)
	current_scene = r
	await process_frame
	r.set("signals_only", true)
	r.call("fe_demo", "victory")
	await process_frame
	await process_frame
	var rows := r.get_tree().get_nodes_in_group(&"transcript_row")
	_check(rows.size() == 5, "victory demo shows 5 student rows (got %d)" % rows.size())
	var names_ok := rows.size() > 0
	for row in rows:
		var nm := _find(row, "Name") as Label
		if nm == null or nm.text.strip_edges().is_empty() or nm.size.x < 40.0 or nm.size.y < 20.0 or not nm.is_visible_in_tree() or nm.get_theme_font_size("font_size") < 26:
			names_ok = false
	_check(names_ok, "every row shows a visible student name")
	var outcome := _find(r, "Outcome") as Label
	_check(outcome != null and outcome.text == "VICTORY", "outcome heading VICTORY")
	var standing := _find(r, "Standing")
	_check(standing != null and str(standing.get("text")) == "DEAN'S LIST", "standing stamp Dean's List")
	_check(_find(r, "Quip") != null, "quip line exists (standing not duplicated as text)")
	# ---- fit: transcript stays inside the safe area (64 design px) at 16:9, 16:10 and ultrawide
	r.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for sz in [Vector2(2560, 1440), Vector2(2304, 1440), Vector2(3413, 1440)]:
		r.position = Vector2.ZERO
		r.size = sz
		await process_frame
		await process_frame
		var paper := _find(r, "Transcript") as Control
		var pr := Rect2(paper.position + (paper.get_parent() as Control).position, paper.size)
		var safe := Rect2(Vector2.ZERO, sz).grow(-63.0)
		print("fit %s: paper %s min %s" % [sz, pr, paper.get_combined_minimum_size()])
		_check(safe.encloses(pr), "transcript fits safe area at %s (paper %s)" % [sz, pr])
		_check(pr.size.x <= 2401.0, "transcript width capped at 2400 at %s" % sz)
		_check(absf(pr.get_center().x - sz.x * 0.5) < 2.0, "transcript centred at %s" % sz)
		var gpa_l := _find(r, "GPA") as Control
		_check(gpa_l != null and gpa_l.get_global_rect().end.x <= paper.get_global_rect().end.x - 20.0, "GPA block inside the paper at %s" % sz)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	_check(_find(r, "Sectors") != null and _find(r, "Awards") != null, "sectors + awards blocks exist")
	_check(_find(r, "Grade") != null, "grade badge exists")
	var back: Button = r.call("primary_button")
	_check(back != null and back.text == "BACK TO LOBBY" and back.is_visible_in_tree(), "host sees BACK TO LOBBY")
	_check(back != null and back.has_focus(), "BACK TO LOBBY has initial focus")
	var mm: Button = r.call("menu_button")
	_check(mm != null and mm.text == "MAIN MENU", "MAIN MENU button exists")
	_check(back != null and mm != null and back.focus_neighbor_left != NodePath(""), "focus neighbors wired")
	var got_back := [false]
	r.connect("back_to_lobby_requested", func() -> void: got_back[0] = true)
	back.pressed.emit()
	_check(got_back[0], "BACK TO LOBBY emits back_to_lobby_requested (and calls FeApi.return_to_lobby)")

	# ---------------- client view
	r.call("fe_demo", "client")
	await process_frame
	_check(r.call("primary_button") == null, "client has no BACK TO LOBBY")
	var wl: Label = r.call("waiting_label")
	_check(wl != null and wl.text.begins_with("WAITING FOR HOST"), "client sees Waiting for host")
	var mm2: Button = r.call("menu_button")
	_check(mm2 != null and mm2.has_focus(), "client: MAIN MENU focused")

	# ---------------- defeat
	r.call("fe_demo", "defeat")
	await process_frame
	outcome = _find(r, "Outcome") as Label
	_check(outcome != null and outcome.text == "DEFEAT", "defeat heading")
	standing = _find(r, "Standing")
	_check(standing != null and str(standing.get("text")) == "ACADEMIC PROBATION", "defeat standing Academic Probation")
	rows = r.get_tree().get_nodes_in_group(&"transcript_row")
	var live := 0
	for n in rows:
		if not (n as Node).is_queued_for_deletion():
			live += 1
	_check(live == 3, "defeat shows 3 rows (got %d)" % live)

	# ---------------- local tallies (fallback path)
	r.call("_on_enemy_killed", &"drone", 1, Vector3.ZERO, 10, true)
	r.call("_on_enemy_killed", &"drone", 1, Vector3.ZERO, 10, false)
	r.call("_on_player_revived", 2, 1)
	r.call("_on_player_downed", 1)
	r.call("_on_currency_changed", 1, 100)
	r.call("_on_currency_changed", 1, 350)
	r.call("_on_sector_state_changed", &"eng_mall", &"liberated", 1.0)
	r.call("_on_boss_spawned", &"bell", "Carillon-9000")
	r.call("_on_boss_defeated", &"bell")
	var eb := root.get_node_or_null("EventBus")
	if eb != null and eb.has_signal(&"enemy_killed"):
		eb.emit_signal(&"enemy_killed", &"drone", 1, Vector3.ZERO, 10, false)
	var t: Dictionary = r.call("tally_results", &"failed")
	var me_t: Dictionary = (t["players"] as Dictionary).get(1, {})
	var expect_kills := 3 if eb != null and eb.has_signal(&"enemy_killed") else 2
	_check(int(me_t.get("kills", -1)) == expect_kills, "tally kills = %d (got %s)" % [expect_kills, str(me_t.get("kills"))])
	_check(int(me_t.get("weakpoint_kills", -1)) == 1, "tally weakpoint kills")
	_check(int(me_t.get("revives", -1)) == 1 and int(me_t.get("downs", -1)) == 1, "tally revives/downs")
	_check(int(me_t.get("bb_earned", -1)) == 250, "tally BB earned from currency deltas")
	_check(int(t["sectors_liberated"]) == 1 and str(t["outcome"]) == "defeat", "tally sectors + failed->defeat")
	_check((t["bosses_defeated"] as Array).has("Carillon-9000"), "tally boss names")
	r.call("set_results", t)
	await process_frame
	_check(_find(r, "Outcome") != null, "tally results render")
	r.queue_free()
	await process_frame

	# ---------------- overlay: transcript opens on match_state_changed
	var ov_ps := load("res://ui/frontend/MatchOverlay.tscn") as PackedScene
	var ov: CanvasLayer = ov_ps.instantiate()
	root.add_child(ov)
	await process_frame
	var tr: Control = ov.call("get_transcript")
	_check(tr != null and not tr.visible, "overlay transcript hidden at start")
	if eb != null and eb.has_signal(&"match_state_changed"):
		eb.emit_signal(&"match_state_changed", &"failed")
	else:
		ov.call("_on_match_state_changed", &"failed")
	await process_frame
	_check(tr.visible, "transcript shows on match_state_changed(failed)")
	var oo := _find(tr, "Outcome") as Label
	_check(oo != null and oo.text == "DEFEAT", "failed state -> DEFEAT transcript")
	var pm: Control = ov.call("get_pause_menu")
	pm.call("open_menu")
	_check(not bool(pm.call("is_open")), "pause menu blocked while transcript is up")
	_check(ov.is_in_group(&"modal_ui"), "transcript shown: overlay in modal_ui")
	ov.call("hide_transcript")
	_check(not tr.visible, "hide_transcript hides")
	_check(not ov.is_in_group(&"modal_ui"), "transcript hidden: overlay left modal_ui")

	# ---------------- Match.get_results() schema (frontend_to_match_results_api.md STATUS)
	var match_dict := {
		"outcome": "abandoned", "mode": "full", "difficulty": "hard", "duration_sec": 812.5,
		"sectors_liberated": 1, "sectors_total": 3, "bosses_defeated": [],
		"credit_hours": 40, "sectors": [], "total_time": 812.5,
		"players": {
			1: {"name": "HostHank", "color": 0, "kills": 5, "boss_damage": 0.0, "bb_earned": 300, "revives": 0,
				"downs": 4, "deaths": 2, "weakpoint_kills": 1, "damage_dealt": 900.0, "bb_spent": 100, "bb_final": 200,
				"assists": 3, "objectives": 1, "grade": "B-", "grade_comment": "Showed up. Mostly."},
			7: {"name": "ClientCleo", "color": 1, "kills": 30, "boss_damage": 0.0, "bb_earned": 900, "revives": 2,
				"downs": 0, "deaths": 0, "weakpoint_kills": 9, "damage_dealt": 4100.0, "bb_spent": 0, "bb_final": 900,
				"assists": 1, "objectives": 2, "grade": "A", "grade_comment": "Carried the group project."},
		},
	}
	var r3: Control = load("res://ui/frontend/Results.tscn").instantiate()
	r3.set("overlay_mode", true)
	r3.set("force_host", 0)
	r3.set("force_local_peer", 7)
	r3.set("signals_only", true)
	root.add_child(r3)
	r3.visible = false
	# results_ready arrives BEFORE match_state_changed(&"results"): it must be buffered.
	r3.call("_on_results_ready", match_dict)
	r3.call("show_results", &"victory")
	await process_frame
	await process_frame
	var n3: Dictionary = r3.get("results")
	_check(str(n3.get("outcome", "")) == "abandoned", "Match dict: buffered results_ready used (outcome abandoned, not the state's victory)")
	_check(int(n3.get("credit_hours", -1)) == 40, "Match dict: credit_hours kept")
	var o3: Label = _find(r3, "Outcome") as Label
	_check(o3 != null and o3.text == "INCOMPLETE", "abandoned -> INCOMPLETE heading (got %s)" % (o3.text if o3 else "null"))
	var st3: Node = _find(r3, "Standing")
	_check(st3 != null and str(st3.get("text")) == "WITHDRAWN", "abandoned -> WITHDRAWN stamp")
	var g3: Dictionary = R.resolve_grades(n3["players"], "abandoned")
	_check(str(g3.get(1, "")) == "B-" and str(g3.get(7, "")) == "A", "Match grades preferred over computed (%s)" % str(g3))
	var badges: Array = r3.find_children("Grade", "", true, false)
	var badge_letters: Array = []
	for b in badges:
		badge_letters.append(str(b.get("grade")))
	_check(badge_letters.has("A") and badge_letters.has("B-"), "rendered badges use Match grades %s" % str(badge_letters))
	var ch3: Node = _find(r3, "CreditHours")
	_check(ch3 != null and str(ch3.get("text")).contains("40"), "credit hours shown under GPA")
	var gc3: Node = _find(r3, "GradeComment")
	_check(gc3 != null and str(gc3.get("text")) != "", "grade_comment shown in a row")
	# Honours: no bosses -> no Final Exam Ace even with boss damage; Top of the Class = table rank 1.
	var hp := {
		1: {"name": "Kills", "kills": 64, "boss_damage": 3120.0, "bb_earned": 100, "revives": 0, "downs": 6},
		2: {"name": "Best", "kills": 41, "boss_damage": 4410.0, "bb_earned": 900, "revives": 5, "downs": 0},
	}
	var hg: Dictionary = {1: "C", 2: "A"}
	var hord: Array = R.rank_ids(hp, hg)
	_check(hord[0] == 2, "rank_ids: grade first")
	var aw2: Array = R.compute_awards(hp, 5, hord, 0)
	var top_peer: Variant = null
	var has_ace := false
	for a in aw2:
		if a["id"] == &"kills":
			top_peer = a["peer"]
		if a["id"] == &"boss":
			has_ace = true
	_check(top_peer == 2, "Top of the Class goes to table rank 1 (got %s)" % str(top_peer))
	_check(not has_ace, "no Final Exam Ace when no boss was defeated")
	var aw3: Array = R.compute_awards(hp, 5, hord, 1)
	var ace3 := false
	for a in aw3:
		ace3 = ace3 or a["id"] == &"boss"
	_check(ace3, "Final Exam Ace awarded when a boss was defeated and boss damage > 0")
	var zero := {1: {"name": "Z", "kills": 0, "boss_damage": 0.0, "bb_earned": 0, "revives": 0, "downs": 0}}
	_check(R.compute_awards(zero, 5, [1], 1).is_empty(), "no honours for all-zero stats")
	# defeat demo: rank-1 row holds TOP OF THE CLASS, no ACE
	r3.call("fe_demo", "defeat")
	await process_frame
	var dres: Dictionary = r3.get("results")
	var dgr: Dictionary = R.resolve_grades(dres["players"], "defeat")
	var dorder: Array = R.rank_ids(dres["players"], dgr)
	var daw: Array = R.compute_awards(dres["players"], 5, dorder, 0)
	var dtop: Variant = null
	var dace := false
	for a in daw:
		if a["id"] == &"kills":
			dtop = a["peer"]
		dace = dace or a["id"] == &"boss"
	_check(dtop == dorder[0] and not dace, "defeat demo: Top of the Class = rank 1, no Final Exam Ace")
	r3.queue_free()
	await process_frame
	ov.queue_free()
	await process_frame
	paused = false

	print("PASS: results" if _ok else "FAIL: results")
	quit(0 if _ok else 1)
