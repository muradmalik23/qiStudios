extends SceneTree
## Headless test: in-match pause menu (ui/MenusOverlay.gd) inside MatchOverlay.tscn.
## Key rule: ONLINE never pauses the tree; OFFLINE pauses it.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/frontend/test_pause.gd

const FeApi := preload("res://ui/frontend/FeApi.gd")

var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> bool:
	print(("PASS: " if cond else "FAIL: ") + what)
	if not cond:
		_ok = false
	return cond


func _esc() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	root.push_input(up)


func _run() -> void:
	var ps := load("res://ui/frontend/MatchOverlay.tscn") as PackedScene
	if not _check(ps != null, "MatchOverlay.tscn loads"):
		quit(1)
		return
	var ov: CanvasLayer = ps.instantiate()
	root.add_child(ov)
	await process_frame
	_check(ov.layer == 60, "overlay layer 60")
	_check(ov.is_in_group(&"match_overlay"), "overlay in group match_overlay")
	var pm: Control = ov.call("get_pause_menu")
	_check(pm != null and pm.is_in_group(&"pause_menu"), "pause menu in group pause_menu")
	_check(pm.process_mode == Node.PROCESS_MODE_ALWAYS, "pause menu PROCESS_MODE_ALWAYS")
	_check(bool(pm.get("primary")), "overlay pause menu is primary")
	_check(not pm.visible and not bool(pm.call("is_open")), "closed + hidden at start")
	for m in ["open_menu", "close_menu", "toggle_pause", "is_open", "is_any_open", "set_overlay_open", "return_to_title_screen"]:
		_check(pm.has_method(m), "legacy method %s" % m)
	_check(pm.has_signal(&"menu_opened") and pm.has_signal(&"menu_closed"), "legacy signals")
	_check(pm.call("resume_button") != null and pm.call("settings_button") != null and pm.call("leave_button") != null,
		"RESUME / SETTINGS / LEAVE buttons exist")
	var opened := [0]
	var closed := [0]
	pm.connect("menu_opened", func(_t: StringName) -> void: opened[0] += 1)
	pm.connect("menu_closed", func() -> void: closed[0] += 1)

	# ---------------- offline (auto-detected: no ENet peer)
	_check(not FeApi.is_online(), "precondition: FeApi.is_online() false")
	_check(not bool(pm.call("is_online_session")), "auto: offline detected")
	pm.call("open_menu")
	await process_frame
	_check(bool(pm.call("is_open")) and pm.visible, "offline: menu open + visible")
	_check(paused, "offline: get_tree().paused == true")
	_check(pm.is_in_group(&"ui_blocking_input"), "open: in ui_blocking_input")
	_check(pm.is_in_group(&"modal_ui"), "open: in modal_ui (gameplay input gate)")
	var rb: Button = pm.call("resume_button")
	_check(rb.has_focus(), "RESUME focused on open")
	_check(int(pm.call("squad_row_count")) >= 1, "squad list populated")
	rb.pressed.emit()
	await process_frame
	_check(not bool(pm.call("is_open")) and not paused, "RESUME closes + unpauses")
	_check(not pm.is_in_group(&"ui_blocking_input"), "closed: left ui_blocking_input")
	_check(not pm.is_in_group(&"modal_ui"), "closed: left modal_ui")
	_check(opened[0] == 1 and closed[0] == 1, "menu_opened/menu_closed emitted once each")

	# ---------------- Esc toggles (real input through the viewport)
	_esc()
	await process_frame
	_check(bool(pm.call("is_open")), "Esc opens")
	_check(paused, "Esc-opened offline menu pauses")
	_esc()
	await process_frame
	_check(not bool(pm.call("is_open")) and not paused, "Esc closes + unpauses")

	# ---------------- intro cinematic owns Esc (cinematics_to_frontend_pause_during_intro.md)
	var cine := Node.new()
	cine.add_to_group(&"cinematic_playing")
	root.add_child(cine)
	_esc()
	await process_frame
	_check(not bool(pm.call("is_open")) and not paused, "Esc ignored while a node is in cinematic_playing")
	cine.queue_free()
	await process_frame
	_esc()
	await process_frame
	_check(bool(pm.call("is_open")), "Esc opens again once the cinematic ends")
	pm.call("close_menu")
	await process_frame

	# ---------------- legacy (HUDController-mounted) instance stays passive
	var legacy: Control = (load("res://ui/MenusOverlay.gd") as Script).new()
	root.add_child(legacy)
	await process_frame
	_esc()
	await process_frame
	_check(bool(pm.call("is_open")) and not bool(legacy.call("is_open")), "only the primary menu reacts to Esc")
	pm.call("close_menu")
	legacy.queue_free()
	await process_frame

	# ---------------- online via test hook
	pm.set("force_online", 1)
	pm.call("open_menu")
	await process_frame
	_check(bool(pm.call("is_open")), "online(hook): menu open")
	_check(not paused, "online(hook): get_tree().paused stays false")
	await create_timer(1.2).timeout
	_check(not paused, "online(hook): still unpaused after ping tick")
	pm.call("close_menu")
	pm.set("force_online", -1)

	# ---------------- online via a REAL ENet server peer (auto-detected)
	var peer := ENetMultiplayerPeer.new()
	var port := 26000 + randi() % 2000
	var err := peer.create_server(port, 4)
	if _check(err == OK, "ENet server created on %d" % port):
		root.multiplayer.multiplayer_peer = peer
		await process_frame
		_check(FeApi.is_online(), "FeApi.is_online() true with ENet peer")
		_check(bool(pm.call("is_online_session")), "auto: online detected from ENet peer")
		pm.call("open_menu")
		await process_frame
		_check(bool(pm.call("is_open")) and not paused, "ENet online: open and NOT paused")
		await create_timer(1.2).timeout
		_check(not paused, "ENet online: still not paused after ping tick")
		pm.call("close_menu")
		# offline open, then going online mid-menu must unpause on the next tick
		root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		await process_frame
		pm.call("open_menu")
		await process_frame
		_check(paused, "offline again: paused")
		root.multiplayer.multiplayer_peer = peer
		await create_timer(1.2).timeout
		_check(not paused, "went online mid-menu: unpaused on tick")
		pm.call("close_menu")
		root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		peer.close()
	await process_frame
	_check(not paused, "tree unpaused after ENet section")

	# ---------------- leave confirm (host warning)
	pm.set("force_online", 1)
	pm.set("force_host", 1)
	pm.call("open_menu")
	await process_frame
	(pm.call("leave_button") as Button).pressed.emit()
	await process_frame
	_check(bool(pm.call("is_confirm_open")), "LEAVE MATCH opens confirm")
	_check(bool(pm.call("host_warning_visible")), "host sees 'Leaving ends the match for everyone'")
	_check((pm.call("confirm_stay_button") as Button).has_focus(), "confirm: STAY focused (safe default)")
	_esc()
	await process_frame
	_check(not bool(pm.call("is_confirm_open")) and bool(pm.call("is_open")), "Esc closes confirm, menu stays open")
	pm.set("force_host", 0)
	(pm.call("leave_button") as Button).pressed.emit()
	await process_frame
	_check(not bool(pm.call("host_warning_visible")), "client: no host warning")
	_check(str(pm.call("confirm_text")).contains("squad keeps fighting"), "client confirm copy")
	(pm.call("confirm_stay_button") as Button).pressed.emit()
	await process_frame
	_check(not bool(pm.call("is_confirm_open")), "STAY closes confirm")
	pm.call("close_menu")
	pm.set("force_online", -1)
	pm.set("force_host", -1)

	# ---------------- a pause set by someone else is never force-cleared
	paused = true
	pm.set("force_online", 1)
	pm.call("open_menu")
	await process_frame
	await create_timer(1.2, true).timeout
	_check(paused, "online: a pause set by someone else is left alone (even after ping tick)")
	pm.call("close_menu")
	_check(paused, "online close: foreign pause not cleared")
	pm.set("force_online", 0)
	pm.call("open_menu")
	pm.call("close_menu")
	_check(paused, "offline close: foreign pause not cleared (we didn't pause it)")
	paused = false
	pm.set("force_online", -1)

	# ---------------- HUD hidden while open (frontend_to_hud_pause_hide.md)
	var hud_layer := CanvasLayer.new()
	hud_layer.add_to_group(&"hud")
	root.add_child(hud_layer)
	var gs := GDScript.new()
	gs.source_code = "extends Node\nvar hidden_now := false\nfunc set_hud_hidden(b: bool) -> void:\n\thidden_now = b\n"
	gs.reload()
	var fake_hud := Node.new()
	fake_hud.set_script(gs)
	fake_hud.add_to_group(&"hud")
	root.add_child(fake_hud)
	await process_frame
	pm.call("open_menu")
	await process_frame
	_check(not hud_layer.visible, "open: plain CanvasLayer in group hud hidden")
	_check(bool(fake_hud.get("hidden_now")), "open: set_hud_hidden(true) called on HUD")
	pm.call("close_menu")
	await process_frame
	_check(hud_layer.visible, "close: CanvasLayer visibility restored")
	_check(not bool(fake_hud.get("hidden_now")), "close: set_hud_hidden(false) called")
	hud_layer.queue_free()
	fake_hud.queue_free()
	await process_frame

	# ---------------- solo squad row shows SOLO, no ping bars
	pm.set("force_online", 0)
	pm.call("open_menu")
	await process_frame
	_check(pm.find_child("SoloTag", true, false) != null, "solo: squad row shows SOLO tag")
	var solo_w := float((pm.get("_squad_panel") as Control).offset_left)
	pm.call("close_menu")
	pm.set("force_online", 1)
	pm.call("open_menu")
	await process_frame
	var online_w := float((pm.get("_squad_panel") as Control).offset_left)
	_check(-solo_w < -online_w, "solo: compact squad card (%.0f) narrower than online panel (%.0f)" % [-solo_w, -online_w])
	pm.call("close_menu")
	pm.set("force_online", -1)
	await process_frame

	# ---------------- overlay block
	pm.call("set_overlay_open", true)
	pm.call("open_menu")
	_check(not bool(pm.call("is_open")), "set_overlay_open(true) blocks the menu")
	pm.call("set_overlay_open", false)

	# ---------------- toasts + demo states
	ov.call("toast", "Test toast", &"ok")
	await process_frame
	var toasts: Control = ov.get_node("Toasts")
	_check(int(toasts.call("toast_count")) == 1, "overlay toast shown")
	for st in ["pause_online", "pause_solo", "toast"]:
		ov.call("fe_demo", st)
		await process_frame
		if bool(pm.call("is_open")):
			pm.call("close_menu")
	_check(not paused, "demo states leave the tree unpaused after close")

	# ---------------- freeing while open (offline) must not leave the tree paused
	pm.set("force_online", 0)
	pm.call("open_menu")
	_check(paused, "offline open before free")
	ov.queue_free()
	await process_frame
	_check(not paused, "freeing the overlay unpauses")

	print("PASS: pause" if _ok else "FAIL: pause")
	quit(0 if _ok else 1)
