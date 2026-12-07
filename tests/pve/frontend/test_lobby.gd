extends SceneTree
## Headless test for ui/frontend/Lobby.tscn (+ PlayerCard, LoadoutPicker).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/test_lobby.gd
## Prints PASS:/FAIL: lines, exits 0/1.

var _ok: bool = true


func _initialize() -> void:
	var ua := OS.get_cmdline_user_args()
	if ua.has("--net_ready_joiner"):
		_run_net_joiner.call_deferred()
		return
	if ua.has("--net_start_host"):
		_run_net_host.call_deferred()
		return
	_run.call_deferred()


const LOBBY_PATH := "res://ui/frontend/Lobby.tscn"
const FRONTEND_PATH := "res://ui/frontend/FrontEnd.tscn"


func _scene_path() -> String:
	var cs := current_scene
	return cs.scene_file_path if cs != null else "<null>"


func _net() -> Node:
	return root.get_node_or_null("Net")


## Port the session really uses: Net's --port= CLI arg, else the default game port.
func _cli_port() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port=") and a.substr(7).is_valid_int():
			return a.substr(7).to_int()
	return 24565


func _in_match() -> String:
	var n: Node = _net()
	return str(n.get("in_match")) if n != null else "no-net"


func _net_opts() -> Dictionary:
	var n: Node = _net()
	if n != null and n.has_method(&"get_match_options"):
		return n.call(&"get_match_options") as Dictionary
	return {}


func _match_cfg_diff() -> String:
	var n: Node = _net()
	if n == null:
		return "no-net"
	var mc: Variant = n.get("match_config")
	if mc is Dictionary:
		return str((mc as Dictionary).get("difficulty", "<missing>"))
	return "<unreadable>"


func _wait_for_scene(path: String, ms: int) -> Node:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame
		if _scene_path() == path:
			return current_scene
	return null


func _hook_toasts(tag: String) -> void:
	var n: Node = _net()
	if n != null and n.has_signal(&"toast"):
		n.connect(&"toast", func(text: String, kind: StringName) -> void: print("%s_NET_TOAST %s %s" % [tag, kind, text]))
	if n != null and n.has_signal(&"session_ended"):
		n.connect(&"session_ended", func(reason: String) -> void: print("%s_SESSION_ENDED '%s'" % [tag, reason]))
	if n != null and n.has_signal(&"match_options_changed"):
		n.connect(&"match_options_changed", func(o: Dictionary) -> void: print("%s_OPTIONS_CHANGED %s scene=%s" % [tag, str(o), _scene_path().get_file()]))


## Lobby UI state for the selectors + description lines (what the player actually sees).
func _ui_opts(lobby: Node) -> String:
	var ms: Node = lobby.find_child("ModeSelector", true, false)
	var ds: Node = lobby.find_child("DifficultySelector", true, false)
	var mi: Variant = lobby.get("_mode_info")
	var mode_i := int(ms.get("index")) if ms != null else -1
	var diff_i := int(ds.get("index")) if ds != null else -1
	return "mode_idx=%d diff_idx=%d editable=%s info='%s'" % [mode_i, diff_i,
		str(ms.get("editable")) if ms != null else "?", (mi as Label).text if mi is Label else "?"]


## Optional real-window screenshot (non-headless runs): --shot=res://... or absolute path.
func _maybe_shot(tag: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			if DisplayServer.get_name() == "headless":
				print("%s_SHOT skipped (headless)" % tag)
				return
			root.mode = Window.MODE_WINDOWED
			root.size = Vector2i(1920, 1080)
			for _i in 12:
				await process_frame
			var img := root.get_texture().get_image()
			var path := a.substr(7)
			var err := img.save_png(ProjectSettings.globalize_path(path) if path.begins_with("res://") else path)
			print("%s_SHOT %s %dx%d err=%d" % [tag, path, img.get_width(), img.get_height(), err])


## Real-net helper: run together with Net's own CLI, e.g.
##   ... -s res://tests/pve/frontend/test_lobby.gd -- --join=127.0.0.1 --name=JoinB --net_ready_joiner
## Waits for Lobby.tscn, waits to see the host's options (full/hard, set by --net_start_host),
## presses the real READY button, then follows the match start and the host leaving
## (expects to land back on FrontEnd.tscn).
func _run_net_joiner() -> void:
	_hook_toasts("JOINER")
	if "--shot=" in " ".join(OS.get_cmdline_user_args()):
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1920, 1080)
	var lobby: Node = await _wait_for_scene(LOBBY_PATH, 15000)
	if not _check(lobby != null, "joiner landed in Lobby.tscn"):
		quit(1)
		return
	print("JOINER_OPTIONS_ON_JOIN net=%s ui: %s" % [str(_net_opts()), _ui_opts(lobby)])
	await create_timer(0.5).timeout
	var jaddr := str(lobby.call(&"_share_address"))
	var hl: Variant = lobby.get(&"_host_lbl")
	print("JOINER_ADDR share='%s' header='%s'" % [jaddr, (hl as Label).text if hl is Label else "?"])
	var jip := "127.0.0.1"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--join="):
			jip = a.substr(7).split(":")[0]
	_check(jaddr == "%s:%d" % [jip, _cli_port()], "joiner shows the address it actually joined (%s)" % jaddr)
	var ms: Node = lobby.find_child("ModeSelector", true, false)
	var ds: Node = lobby.find_child("DifficultySelector", true, false)
	var rb: Button = lobby.find_child("ReadyButton", true, false) as Button
	var o0 := _net_opts()
	_check(not (str(o0.get("mode", "")) == "full" and str(o0.get("difficulty", "")) == "hard"), "joiner starts from pre-change options %s" % str(o0))
	# Phase 1: READY = "I'm sitting in Lobby.tscn" signal for the host.
	_check(rb != null and rb.visible and not rb.disabled, "joiner READY button usable")
	if rb != null:
		rb.pressed.emit()
	print("JOINER_READY_SIGNAL in_lobby ui: %s" % _ui_opts(lobby))
	# Phase 2: the host changes options while we sit here; the selectors must follow live.
	var t0 := Time.get_ticks_msec()
	var live := false
	while Time.get_ticks_msec() - t0 < 20000:
		await create_timer(0.1).timeout
		if ms != null and ds != null and int(ms.get("index")) == 1 and int(ds.get("index")) == 2:
			live = true
			break
	await create_timer(0.3).timeout
	var o2 := _net_opts()
	print("JOINER_LIVE_UPDATE scene=%s net=%s ui: %s" % [_scene_path().get_file(), str(o2), _ui_opts(lobby)])
	_check(live and _scene_path() == LOBBY_PATH, "joiner selectors updated live while sitting in the lobby")
	_check(str(o2.get("mode", "")) == "full" and str(o2.get("difficulty", "")) == "hard", "joiner sees host options full/hard")
	_check(ms != null and int(ms.get("index")) == 1 and ms.get("editable") == false, "joiner mode selector shows FULL, read-only")
	_check(ds != null and int(ds.get("index")) == 2 and ds.get("editable") == false, "joiner difficulty selector shows HARD, read-only")
	await create_timer(2.5).timeout
	print("JOINER_PING host=%d self=%d" % [int(lobby.call(&"_ping", 1)), int(lobby.call(&"_ping", int(lobby.call(&"_local_id"))))])
	await _maybe_shot("JOINER")
	# Toast: one "Host changed … ready up again" per change batch.
	var tw0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tw0 < 3000 and (lobby.get(&"opt_toasts") as Array).is_empty():
		await create_timer(0.1).timeout
	var toasts: Array = lobby.get(&"opt_toasts") as Array
	print("JOINER_OPTION_TOASTS %s" % str(toasts))
	# Host makes 2 changes 0.8 s apart: 1 merged toast or 2 (one per batch); a 3rd = join-snapshot toast bug.
	_check(toasts.size() >= 1 and toasts.size() <= 2 and str(toasts[0]).contains("ready up again"), "joiner got 'Host changed … ready up again' toast(s) for the live change, none for the join snapshot")
	# Phase 3: re-ready. New Net rule: a host option change un-readies everyone (Net does it,
	# not us: we haven't touched READY since the signal press). Gated so it passes before and after.
	var lid := int(lobby.call(&"_local_id"))
	var me: Variant = (lobby.call(&"_players") as Dictionary).get(lid, {})
	var still_ready := me is Dictionary and bool((me as Dictionary).get("ready", false))
	var n_new := _net() != null and _net().has_method(&"get_join_address")
	print("JOINER_READY_AFTER_CHANGE %s (net has get_join_address=%s) button='%s'" % [str(still_ready), str(n_new), rb.text if rb != null else "?"])
	if n_new or not still_ready:
		_check(not still_ready, "joiner was un-readied by Net after the host's option change")
		_check(rb != null and rb.text.begins_with("READY"), "joiner READY button refreshed to READY")
	else:
		print("JOINER_NOTE Net auto-unready not shipped yet (old behaviour): un-readying manually")
	if rb != null and still_ready:
		rb.pressed.emit()
		print("JOINER_UNREADY (manual)")
		await create_timer(1.0).timeout
	if rb != null:
		rb.pressed.emit()
	print("JOINER_READY_PRESSED (re-ready)")
	await create_timer(1.0).timeout
	var rl: Label = lobby.find_child("ReasonLabel", true, false) as Label
	print("JOINER_REASON '%s' button='%s'" % [rl.text if rl != null else "?", rb.text if rb != null else "?"])
	# Follow scene changes: lobby -> match -> (host leaves) -> front end.
	var last := _scene_path()
	var saw_match := false
	t0 = Time.get_ticks_msec()
	# Window covers world load + EnemyPrewarm (~20-25 s under load) + host's in-match time + teardown.
	while Time.get_ticks_msec() - t0 < 180000:
		await process_frame
		var sp := _scene_path()
		if sp != last:
			last = sp
			print("JOINER_SCENE %s in_match=%s match_config.difficulty=%s" % [sp, _in_match(), _match_cfg_diff()])
			if sp != LOBBY_PATH and sp != FRONTEND_PATH and sp != "<null>":
				saw_match = true
				_check(_match_cfg_diff() == "hard", "joiner match_config.difficulty == hard")
			if sp == FRONTEND_PATH and saw_match:
				print("JOINER_BACK_TO_FRONTEND")
				break
	_check(saw_match, "joiner reached the match scene")
	_check(last == FRONTEND_PATH, "joiner returned to FrontEnd.tscn after host left")
	await create_timer(2.0).timeout
	print("JOINER_RESULT " + ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)


## Real-net helper: run with Net's CLI as host, e.g.
##   ... -s res://tests/pve/frontend/test_lobby.gd -- --host --name=HostA --expect=2 --net_start_host
## In Lobby.tscn: sets mode=dead at once (sent on join), then full/hard through the real selector
## handlers once the joiner connects (live change), waits until START's reason is '' (joiner
## readied), presses the real START button, follows the match load, then leaves via
## FeApi.leave_game(). Note: leave_game() alone does not change scene (the host stays in the
## match scene with in_match=false); real UI (pause menu, Results) calls goto_scene(FrontEnd)
## after it, so this is expected for the test only.
func _run_net_host() -> void:
	_hook_toasts("HOST")
	var lobby: Node = await _wait_for_scene(LOBBY_PATH, 15000)
	if not _check(lobby != null, "host landed in Lobby.tscn"):
		quit(1)
		return
	var fe: GDScript = load("res://ui/frontend/FeApi.gd") as GDScript
	var modes: Array = fe.get_script_constant_map()["MODES"]
	var diffs: Array = fe.get_script_constant_map()["DIFFICULTIES"]
	var idx := func(list: Array, id: String) -> int:
		for i in list.size():
			if str((list[i] as Dictionary)["id"]) == id:
				return i
		return -1
	lobby.call(&"_on_mode_changed", idx.call(modes, "dead"))
	lobby.call(&"_on_diff_changed", idx.call(diffs, "easy"))
	print("HOST_SET_OPTIONS dead/easy (pre-join) -> net=%s" % str(_net_opts()))
	var hl: Variant = lobby.get(&"_host_lbl")
	var haddr := str(lobby.call(&"_share_address"))
	print("HOST_ADDR share='%s' header='%s' local_ips=%s" % [haddr, (hl as Label).text if hl is Label else "?", str(fe.call(&"local_ips"))])
	_check(haddr.ends_with(":%d" % _cli_port()), "host shows its actual port (%s)" % haddr)
	var lips: PackedStringArray = fe.call(&"local_ips")
	_check(lips.is_empty() or haddr.begins_with(lips[0] + ":"), "host shows its LAN IP (%s)" % haddr)
	var start: Button = lobby.find_child("StartButton", true, false) as Button
	var last_reason := "?"
	var t0 := Time.get_ticks_msec()
	var clear := false
	# Phase A: the joiner's first READY is its "I'm sitting in Lobby.tscn" signal.
	# Phase B: change options live (dead/easy -> full/hard) while it sits there.
	# Phase C: wait for the joiner to re-ready (it un-readies then readies), then START.
	var phase := "A"
	var phase_c_at := 0
	var saw_unready := false
	while Time.get_ticks_msec() - t0 < 60000:
		await create_timer(0.1).timeout
		if not is_instance_valid(lobby):
			break
		var np: int = (lobby.call(&"_players") as Dictionary).size()
		var r := str(lobby.call(&"start_reason"))
		if np < 2:
			r = "(test) waiting for joiner, players=%d" % np
		if r != last_reason:
			last_reason = r
			print("HOST_REASON[%s] '%s' start_disabled=%s tooltip='%s'" % [phase, r, str(start.disabled) if start != null else "?", start.tooltip_text if start != null else "?"])
		if phase == "A" and np >= 2 and r == "":
			print("HOST_JOINER_IN_LOBBY (joiner READY received) -> changing options live")
			await create_timer(0.8).timeout
			lobby.call(&"_on_mode_changed", idx.call(modes, "full"))
			print("HOST_SET_OPTIONS_LIVE mode=full -> net=%s" % str(_net_opts()))
			await create_timer(0.8).timeout
			lobby.call(&"_on_diff_changed", idx.call(diffs, "hard"))
			print("HOST_SET_OPTIONS_LIVE difficulty=hard -> net=%s ui: %s" % [str(_net_opts()), _ui_opts(lobby)])
			phase = "C"
			phase_c_at = Time.get_ticks_msec()
			continue
		if phase == "C":
			if r != "":
				saw_unready = true
			var waited := Time.get_ticks_msec() - phase_c_at
			if r == "" and start != null and not start.disabled and (saw_unready or waited > 20000):
				print("HOST_JOINER_REREADY saw_unready=%s" % str(saw_unready))
				clear = true
				break
	if not _check(clear, "host START enabled after joiner re-READY"):
		quit(1)
		return
	var jid := -1
	for k in (lobby.call(&"_players") as Dictionary).keys():
		if int(k) != 1:
			jid = int(k)
	print("HOST_REASON_CLEAR net.can_start_reason='%s' ping joiner=%d self=%d" % [str(_net().call(&"can_start_reason")), int(lobby.call(&"_ping", jid)), int(lobby.call(&"_ping", 1))])
	await create_timer(1.0).timeout
	start.pressed.emit()
	print("HOST_START_PRESSED")
	var last := _scene_path()
	var saw_match := false
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000:
		await process_frame
		var sp := _scene_path()
		if sp != last:
			last = sp
			print("HOST_SCENE %s in_match=%s match_config.difficulty=%s" % [sp, _in_match(), _match_cfg_diff()])
			if sp != LOBBY_PATH and sp != FRONTEND_PATH and sp != "<null>":
				saw_match = true
				_check(_match_cfg_diff() == "hard", "host match_config.difficulty == hard")
				break
	_check(saw_match, "host reached the match scene")
	# Give the joiner time to load too, then leave.
	await create_timer(8.0).timeout
	print("HOST_SCENE_BEFORE_LEAVE %s in_match=%s" % [_scene_path(), _in_match()])
	fe.call(&"leave_game")
	print("HOST_LEFT")
	await create_timer(3.0).timeout
	print("HOST_RESULT " + ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)


func _check(cond: bool, what: String) -> bool:
	print(("PASS: " if cond else "FAIL: ") + what)
	if not cond:
		_ok = false
	return cond


func _run() -> void:
	var ps := load("res://ui/frontend/Lobby.tscn") as PackedScene
	if not _check(ps != null, "Lobby.tscn loads"):
		quit(1)
		return
	var lobby: Control = ps.instantiate() as Control
	_check(lobby != null and lobby.has_method(&"fe_demo"), "Lobby instantiates with fe_demo")
	root.add_child(lobby)
	current_scene = lobby
	await process_frame
	await process_frame

	# ---- key nodes
	for n in ["StartButton", "ReadyButton", "LeaveButton", "LoadoutButton", "CopyButton", "ReasonLabel",
			"Cards", "ModeSelector", "DifficultySelector", "LoadoutPicker", "Toasts", "LeaveConfirm", "HostLabel", "SquadCount"]:
		_check(lobby.find_child(n, true, false) != null, "node %s exists" % n)
	var start: Button = lobby.find_child("StartButton", true, false) as Button
	var ready_b: Button = lobby.find_child("ReadyButton", true, false) as Button
	var reason: Label = lobby.find_child("ReasonLabel", true, false) as Label
	var mode_sel: Control = lobby.find_child("ModeSelector", true, false) as Control
	var cards: Array = lobby.call(&"get_cards")
	_check(cards.size() == 5, "5 player cards")

	# ---- pure START logic
	var S: GDScript = lobby.get_script() as GDScript
	var f2 := {1: {"name": "Host", "ready": false}, 2: {"name": "Bob", "ready": false}}
	_check(S.compute_start_reason({}, true, 1) == "", "pure: empty players (offline) -> start allowed")
	_check(S.compute_start_reason({1: {"name": "Me", "ready": false}}, true, 1) == "", "pure: solo host not ready -> allowed")
	_check(S.compute_start_reason(f2, true, 1).contains("Bob"), "pure: names the unready player")
	_check(S.compute_start_reason(f2, false, 2) != "", "pure: clients can't start")
	f2[2]["ready"] = true
	_check(S.compute_start_reason(f2, true, 1) == "", "pure: all non-host ready -> allowed")
	var f3 := {1: {"name": "H"}, 2: {"name": "A", "ready": false}, 3: {"name": "B", "ready": false}}
	_check(S.compute_start_reason(f3, true, 1).begins_with("Waiting for 2 players"), "pure: plural reason")

	# ---- host waiting (1 not ready)
	var players := {
		1: {"name": "Murad", "ready": false, "color": 0},
		2: {"name": "Kenji", "ready": true, "color": 1},
		3: {"name": "Priya", "ready": false, "color": 2},
	}
	lobby.call(&"set_fake_session", players, 1, true, false, {})
	await process_frame
	_check(start.visible and start.disabled, "host_waiting: START visible + disabled")
	_check(start.tooltip_text.contains("Priya"), "host_waiting: tooltip names Priya (%s)" % start.tooltip_text)
	_check(reason.visible and reason.text.contains("Priya"), "host_waiting: visible reason line")
	_check(not ready_b.visible, "host: READY hidden")
	_check(bool(cards[0].get("is_host")) and bool(cards[0].get("is_local")), "card 1 = host + you")
	_check(bool(cards[3].get("empty")) and bool(cards[4].get("empty")), "cards 4-5 empty slots")
	_check(str(cards[3].get("join_hint")).contains(":"), "empty slot shows join address")
	_check(mode_sel.get("editable") == true, "host: mode selector editable")

	# ---- everyone ready
	players[3]["ready"] = true
	lobby.call(&"set_fake_session", players, 1, true, false, {})
	await process_frame
	_check(not start.disabled and start.tooltip_text == "", "all ready: START enabled")
	_check(bool(cards[2].get("is_ready")), "card 3 shows READY")

	# ---- someone joins unready -> disabled again
	players[4] = {"name": "Late", "ready": false, "color": 3}
	lobby.call(&"set_fake_session", players, 1, true, false, {})
	await process_frame
	_check(start.disabled and start.tooltip_text.contains("Late"), "late joiner unready: START disabled again")

	# ---- mode change by host
	mode_sel.call(&"step", 1)
	await process_frame
	_check(str(lobby.get("_options")["mode"]) == "full", "host mode step -> full")

	# ---- client view
	var cp := {1: {"name": "Host", "ready": false, "color": 0}, 2: {"name": "Me", "ready": false, "color": 1}}
	lobby.call(&"set_fake_session", cp, 2, false, false, {"mode": "dead", "difficulty": "hard"})
	await process_frame
	_check(not start.visible and ready_b.visible, "client: START hidden, READY visible")
	_check(ready_b.text == "READY", "client: button says READY")
	_check(mode_sel.get("editable") == false and int(mode_sel.get("index")) == 2, "client: read-only mode shows host's Dead Week")
	ready_b.emit_signal(&"pressed")
	await process_frame
	_check(bool(cp[2]["ready"]) and ready_b.text == "CANCEL", "client: READY -> CANCEL")
	_check(reason.text.contains("Host"), "client: waiting-for-host reason")
	ready_b.emit_signal(&"pressed")
	await process_frame
	_check(not bool(cp[2]["ready"]) and ready_b.text == "READY", "client: CANCEL -> READY")

	# ---- solo
	lobby.call(&"set_fake_session", {1: {"name": "Solo", "ready": false, "color": 0}}, 1, true, true, {})
	await process_frame
	_check(start.visible and not start.disabled, "solo: START allowed")
	_check(bool(cards[1].get("solo_locked")), "solo: empty slots locked")

	# ---- demo states don't error
	for st in ["host_waiting", "host_all_ready", "client", "solo"]:
		lobby.call(&"fe_demo", st)
		await process_frame
	_check(true, "fe_demo states ran")

	# ---- loadout picker
	lobby.call(&"fe_demo", "host_waiting")
	await process_frame
	lobby.call(&"open_loadout")
	await process_frame
	_check(bool(lobby.call(&"is_loadout_open")), "loadout picker opens")
	var picker: Control = lobby.find_child("LoadoutPicker", true, false) as Control
	picker.call(&"select", "gadget1", "detour_wall")
	var lo: Dictionary = picker.call(&"current_loadout")
	_check(lo.size() == 4 and str(lo["gadget1"]["id"]) == "detour_wall" and str(lo["primary"]["id"]) == "zucrow_carbine",
		"picker loadout = 4 slots with chosen gadget")
	_check(start.focus_mode == Control.FOCUS_NONE, "lobby buttons not focusable behind picker")
	picker.call(&"confirm")
	await process_frame
	_check(not bool(lobby.call(&"is_loadout_open")), "picker closes on confirm")
	_check(start.focus_mode != Control.FOCUS_NONE, "lobby focus restored")
	var rows: Array = cards[0].get("loadout_rows")
	_check(rows.size() == 4 and str(rows[3][1]).contains("Detour"), "host card shows new gadget")
	var P: GDScript = picker.get_script() as GDScript
	var bad: Dictionary = P.sanitize({"primary": {"id": "nope"}, "gadget1": "bluelight_emp"})
	_check(str(bad["primary"]["id"]) == "zucrow_carbine" and str(bad["gadget1"]["id"]) == "bluelight_emp", "sanitize fixes bad ids")

	# ---- leave confirm (demo: no scene change)
	lobby.call(&"_ask_leave")
	await process_frame
	var conf: Control = lobby.find_child("LeaveConfirm", true, false) as Control
	_check(conf.visible, "ESC/LEAVE opens confirm")
	lobby.call(&"_close_confirm")
	await process_frame
	_check(not conf.visible, "STAY closes confirm")

	# ---- real-Net path smoke (Net autoload may exist): leave demo mode and refresh
	lobby.set("_demo", false)
	lobby.call(&"refresh")
	await process_frame
	_check(true, "real-mode refresh ran (Net %s)" % ("present" if root.get_node_or_null("Net") != null else "absent"))

	lobby.queue_free()
	await process_frame
	print("PASS: lobby" if _ok else "FAIL: lobby")
	quit(0 if _ok else 1)
