extends SceneTree
## Headless test for the title screen (ui/frontend/FrontEnd.tscn).
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/test_frontend.gd

var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> bool:
	print(("PASS: " if cond else "FAIL: ") + what)
	if not cond:
		_ok = false
	return cond


func _has_text(n: Node, needle: String) -> bool:
	if n is Label and String((n as Label).text).contains(needle):
		return true
	for ch in n.get_children():
		if _has_text(ch, needle):
			return true
	return false


func _run() -> void:
	var ps: PackedScene = load("res://ui/frontend/FrontEnd.tscn")
	if not _check(ps != null, "FrontEnd.tscn loads"):
		quit(1)
		return
	var fe: Control = ps.instantiate()
	if not _check(fe != null and fe.has_method(&"fe_demo"), "FrontEnd instantiates with script"):
		quit(1)
		return
	root.add_child(fe)
	await process_frame
	await process_frame

	# --- structure
	for n in ["Backdrop", "PlayButton", "SettingsButton", "QuitButton", "NameEdit", "PlayPanel", "Toasts", "HostPanel", "ServerBrowser", "IpEdit", "Connecting", "QuitConfirm"]:
		_check(fe.find_child(n, true, false) != null, "node %s exists" % n)
	var panel: Control = fe.find_child("PlayPanel", true, false)
	_check(panel != null and not panel.visible, "PlayPanel hidden at start")
	_check(fe.get("play_btn") is Button and (fe.get("play_btn") as Button).text.contains("PLAY"), "PLAY caption")
	var bd: Control = fe.find_child("Backdrop", true, false)
	if bd != null:
		_check(bd.get("show_moon") == true, "backdrop show_moon defaults true")
		bd.set("show_moon", false)
		var sky: ColorRect = bd.find_child("Sky", false, false)
		_check(sky != null and (sky.material as ShaderMaterial).get_shader_parameter("moon_on") == 0.0, "show_moon=false hides moon")
		bd.set("show_moon", true)

	# Static helpers
	var FE = fe.get_script()
	_check(FE.normalize_ip("192.168.1.42") == "192.168.1.42", "ip plain ok")
	_check(FE.normalize_ip(" 192.168.1.42:24565 ") == "192.168.1.42", "ip with game port ok")
	_check(FE.normalize_ip("localhost") == "localhost", "localhost ok")
	_check(FE.normalize_ip("999.1.1.1") == "", "999.x rejected")
	_check(FE.normalize_ip("abc") == "", "abc rejected")
	_check(FE.normalize_ip("1.2.3") == "", "3-octet rejected")
	_check(FE.normalize_ip("1.2.3.4:80") == "", "wrong port rejected")
	_check(FE.demo_servers().size() == 6, "6 demo servers")

	# Demo mode so nothing touches real networking / settings persistence
	fe.call(&"fe_demo", "title")
	await process_frame
	_check(not fe.call(&"is_play_open"), "fe_demo title: panel closed")

	# --- host tab
	fe.call(&"open_play", &"host", true)
	await process_frame
	_check(fe.call(&"is_play_open"), "open_play shows panel")
	_check(not (fe.get("menu_box") as Control).visible, "title menu hidden while play panel open")
	var hp: Node = fe.get("host_panel")
	_check((hp.get("mode_cards") as Dictionary).size() == 3, "3 mode cards")
	_check((hp.get("diff_cards") as Dictionary).size() == 3, "3 difficulty cards")
	hp.call(&"select_mode", &"dead")
	_check(hp.get("mode_id") == &"dead", "select_mode")
	_check(((hp.get("mode_cards") as Dictionary)[&"dead"] as Button).button_pressed, "mode card pressed")
	hp.call(&"select_difficulty", &"hard")
	_check(hp.get("difficulty_id") == &"hard", "select_difficulty")

	# --- browse tab
	fe.call(&"select_tab", &"browse")
	await process_frame
	var br: Node = fe.get("browser")
	_check((br as Control).is_visible_in_tree(), "browser visible")
	br.call(&"set_servers", FE.demo_servers())
	await process_frame
	_check(int(br.call(&"server_count")) == 6, "6 server rows")
	_check(int(br.call(&"enabled_row_count")) == 3, "3 joinable rows (full / in-game / incompatible disabled)")
	var rows: Array = br.get("row_buttons")
	_check(rows.size() == 6 and not (rows[0] as Button).disabled and (rows[5] as Button).disabled, "joinable sorted first")
	# LanDiscovery v2 rows: mode + age_ms, ping=-1 (no RTT) -> signal bars, never fake ms
	br.call(&"set_servers", [
		{"ip": "10.0.0.5", "port": 24565, "name": "Age Test", "n": 1, "max": 5, "state": "lobby", "ping": -1, "compatible": true, "mode": "dead", "age_ms": 800},
		{"ip": "10.0.0.6", "port": 24565, "name": "No Mode", "n": 1, "max": 5, "state": "lobby", "ping": -1, "compatible": true}])
	await process_frame
	var arows: Array = br.get("row_buttons")
	_check(arows.size() == 2 and str((arows[0] as Button).name).contains("10_0_0_5"), "age rows built, freshest first")
	var r0 := arows[0] as Button
	_check(r0.tooltip_text.contains("Last seen 0.8 s ago"), "age tooltip")
	_check(_has_text(r0, "Dead Week"), "advertised mode shown")
	_check(not _has_text(r0, " ms"), "no fake ms when ping < 0")
	var sg := r0.find_child("Signal", true, false)
	_check(sg != null and int(sg.get_meta(&"bars", 0)) == 3, "3 signal bars for fresh beacon")
	_check(_has_text(arows[1] as Node, "Lobby"), "missing mode handled")
	_check(int(br.call(&"signal_bars", 2000)) == 2 and int(br.call(&"signal_bars", 5000)) == 1 and int(br.call(&"signal_bars", -1)) == 0, "signal buckets")
	br.call(&"set_servers", [
		{"ip": "10.0.0.5", "port": 24565, "name": "Age Test", "n": 1, "max": 5, "state": "lobby", "ping": -1, "compatible": true, "mode": "dead", "age_ms": 1200},
		{"ip": "10.0.0.6", "port": 24565, "name": "No Mode", "n": 1, "max": 5, "state": "lobby", "ping": -1, "compatible": true}])
	_check(((br.get("row_buttons") as Array)[0] as Button) == r0 and r0.tooltip_text.contains("1.2 s"), "age-only change updates tooltip without rebuild")
	br.call(&"set_servers", [])
	await process_frame
	_check(int(br.call(&"server_count")) == 0 and (br.get("empty_state") as Control).visible, "empty state")
	br.call(&"set_listen_failed", true)
	_check((br.get("notice") as Control).visible and String((br.get("notice_label") as Label).text).contains("Join by IP"), "listen-fail notice")
	br.call(&"set_listen_failed", false)

	# --- join tab
	fe.call(&"select_tab", &"join")
	await process_frame
	fe.call(&"join_ip", "not an ip")
	var je: Label = fe.get("join_error")
	_check(je.text != "", "bad ip -> inline error")
	_check(not fe.call(&"is_connecting"), "bad ip does not connect")
	fe.call(&"join_ip", "192.168.1.42")
	await process_frame
	_check(je.text == "" and fe.call(&"is_connecting"), "good ip -> connecting overlay")
	_check((fe.get("connecting") as Control).visible, "connecting visible")
	_check(fe.call(&"handle_back") and not fe.call(&"is_connecting"), "Esc cancels connecting")
	fe.call(&"join_ip", "192.168.1.42")
	fe.call(&"_on_connection_failed", "Host is full")
	_check(not fe.call(&"is_connecting") and je.text.contains("full"), "connection_failed -> inline error")

	# --- back / quit
	_check(fe.call(&"handle_back") and not fe.call(&"is_play_open"), "Esc closes play panel")
	fe.call(&"_show_quit_confirm")
	_check((fe.get("quit_confirm") as Control).visible, "quit confirm shows")
	fe.call(&"handle_back")
	_check(not (fe.get("quit_confirm") as Control).visible, "Esc dismisses quit confirm")
	_check(not fe.call(&"handle_back"), "Esc on bare title does nothing")

	# --- every demo state
	for st in ["title", "play_host", "play_browse", "play_browse_empty", "play_join", "join_error", "connecting", "quit", "title"]:
		fe.call(&"fe_demo", st)
		await process_frame
		fe.call(&"handle_back") if st == "quit" or st == "connecting" else null
	_check(true, "all fe_demo states ran")

	# Settings button must not crash even when Settings is unavailable / headless
	fe.call(&"_on_settings")
	await process_frame
	var sm = root.get_node_or_null(^"Settings")
	if sm != null and sm.has_method(&"is_menu_open") and sm.call(&"is_menu_open"):
		sm.call(&"close_menu") if sm.has_method(&"close_menu") else null
	_check(true, "settings open did not crash")

	# Name persistence (real path, restore afterwards)
	var FeApi = load("res://ui/frontend/FeApi.gd")
	var orig: String = FeApi.player_name()
	FeApi.set_player_name("TestPete")
	_check(FeApi.player_name() == "TestPete", "player name persists")
	FeApi.set_player_name(orig)

	fe.queue_free()
	await process_frame
	print("PASS: frontend" if _ok else "FAIL: frontend")
	quit(0 if _ok else 1)
