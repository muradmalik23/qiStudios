extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Adversarial review scenarios (QA reviewer). Scratch; not part of the suite.

var probe_events: Array = []


class Probe extends Node:
	var sink: Array
	func _unhandled_input(e: InputEvent) -> void:
		if e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton:
			if e.is_pressed():
				sink.append(e.as_text())


func _key(code: Key, pressed: bool = true, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = pressed
	k.ctrl_pressed = ctrl
	k.shift_pressed = shift
	return k


func _tap(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	root.push_input(_key(code, true, ctrl, shift))
	root.push_input(_key(code, false, ctrl, shift))


func _joy(btn: JoyButton) -> void:
	var j := InputEventJoypadButton.new()
	j.button_index = btn
	j.pressed = true
	root.push_input(j)
	var j2 := InputEventJoypadButton.new()
	j2.button_index = btn
	j2.pressed = false
	root.push_input(j2)


func _focus_path() -> String:
	var f: Control = root.gui_get_focus_owner()
	return "<none>" if f == null else str(f.get_path())


func run_tests() -> void:
	test_name = "review_input_nav"
	use_temp_config("nav")
	ensure_buses()

	# ---- a. key leak to gameplay _unhandled_input while menu open
	var probe := Probe.new()
	probe.sink = probe_events
	root.add_child(probe)
	track_node(probe)
	var menu: Control = S.open_menu(null)
	await wait_frames(4)
	info("menu open=%s focus=%s" % [S.is_menu_open(), _focus_path()])
	var again: Control = S.open_menu(null)
	check(again == menu, "open_menu twice returns the same instance")
	_tap(KEY_R)
	_tap(KEY_G)
	_tap(KEY_1)
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_WHEEL_UP
	mb.pressed = true
	mb.position = Vector2(5, 5)
	root.push_input(mb)
	_joy(JOY_BUTTON_Y)
	await wait_frames(2)
	info("probe _unhandled_input received while menu open: %s" % str(probe_events))
	check(probe_events.is_empty(), "no gameplay key/joy events leak to _unhandled_input while Settings menu is open")

	# ---- c. Q/E tab cycling vs typing
	menu.call("open_tab", &"network")
	await wait_frames(3)
	var net: Control = menu.call("get_tab_node", &"network")
	var le: LineEdit = net.get("_name_edit")
	if le != null:
		le.grab_focus()
		if le.has_method("edit"):
			le.call("edit")
		await wait_frames(1)
		_tap(KEY_E)
		_tap(KEY_Q)
		await wait_frames(2)
		check_eq(menu.call("get_current_tab"), &"network", "Q/E while typing in LineEdit do not cycle tabs")
		info("name field text after typing E/Q: '%s'" % le.text)
		_tap(KEY_ESCAPE)
		await wait_frames(2)
		check(S.is_menu_open(), "Esc while editing LineEdit does not close menu")
		info("focus after Esc in LineEdit: %s" % _focus_path())
	# a SpinBox anywhere?
	var spin_count: int = 0
	var text_edits: int = 0
	for n: Node in menu.find_children("*", "SpinBox", true, false):
		spin_count += 1
	for n2: Node in menu.find_children("*", "TextEdit", true, false):
		text_edits += 1
	info("SpinBox count=%d TextEdit count=%d" % [spin_count, text_edits])

	# ---- b. focus trap in reset confirm
	menu.call("open_tab", &"audio")
	await wait_frames(3)
	(menu.get("_reset_btn") as Button).pressed.emit()
	await wait_frames(3)
	var layer: Control = menu.get("_confirm_layer")
	check(layer != null, "reset confirm opened")
	var escaped: Array = []
	for code: Key in [KEY_TAB, KEY_TAB, KEY_TAB, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_RIGHT]:
		_tap(code)
		await wait_frames(1)
		var f: Control = root.gui_get_focus_owner()
		if layer != null and is_instance_valid(layer) and (f == null or not layer.is_ancestor_of(f)):
			escaped.append("%s->%s" % [OS.get_keycode_string(code), _focus_path()])
	info("confirm focus escapes: %s" % str(escaped))
	check(escaped.is_empty(), "focus stays inside reset confirm dialog under Tab/arrow navigation")
	# Enter on escaped focus would act behind the dim
	_tap(KEY_ESCAPE)
	await wait_frames(2)
	check(not bool(menu.call("is_confirm_open")) and S.is_menu_open(), "Esc closes only the confirm")

	# ---- d. controls capture + Esc / LB-RB / conflict dialog focus
	menu.call("open_tab", &"controls")
	await wait_frames(3)
	var ct: Control = menu.call("get_tab_node", &"controls")
	ct.call("start_capture", &"jump", 0, 0)
	await wait_frames(1)
	_tap(KEY_ESCAPE)
	await wait_frames(2)
	check(S.is_menu_open() and not bool(ct.call("is_capturing")), "Esc during capture cancels capture only")
	ct.call("start_capture", &"jump", 1, 0)
	await wait_frames(1)
	_joy(JOY_BUTTON_RIGHT_SHOULDER)
	await wait_frames(2)
	check_eq(menu.call("get_current_tab"), &"controls", "RB during gamepad capture does not cycle tab")
	info("capturing after RB=%s" % str(ct.call("is_capturing")))
	if bool(ct.call("is_capturing")):
		ct.call("cancel_capture")
	# conflict: bind jump (kb slot 0) to the key of fire? use KEY_W (move_forward default)
	ct.call("start_capture", &"jump", 0, 0)
	await wait_frames(1)
	_tap(KEY_W)
	await wait_frames(3)
	var cdo: bool = bool(ct.call("is_conflict_dialog_open"))
	info("conflict dialog open after binding jump->W: %s focus=%s" % [cdo, _focus_path()])
	if cdo:
		var esc2: Array = []
		var focus0: Control = root.gui_get_focus_owner()
		var dlg: Node = focus0
		# climb to the top-most child of the tab/menu that holds the dialog
		while dlg != null and dlg.get_parent() != menu and dlg.get_parent() != ct and dlg.get_parent() != root:
			dlg = dlg.get_parent()
		info("conflict dialog root guess: %s" % (str(dlg.get_path()) if dlg != null else "null"))
		for code2: Key in [KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_TAB, KEY_UP, KEY_UP, KEY_DOWN]:
			_tap(code2)
			await wait_frames(1)
			var f2: Control = root.gui_get_focus_owner()
			if dlg != null and (f2 == null or not dlg.is_ancestor_of(f2)):
				esc2.append("%s->%s" % [OS.get_keycode_string(code2), _focus_path()])
		info("conflict dialog focus escapes: %s" % str(esc2))
		check(esc2.is_empty(), "focus stays inside conflict dialog")
		_tap(KEY_ESCAPE)
		await wait_frames(2)
		check(S.is_menu_open() and not bool(ct.call("is_conflict_dialog_open")), "Esc closes conflict dialog only")

	# ---- d2. close menu while capture pending
	ct.call("start_capture", &"jump", 0, 0)
	await wait_frames(1)
	S.close_menu()
	await wait_frames(3)
	check(not S.is_menu_open(), "menu closed while capture pending")

	# ---- e. host freed while menu open
	var host := Control.new()
	root.add_child(host)
	var closed_count: Array = [0]
	var cb := func() -> void: closed_count[0] += 1
	S.menu_closed.connect(cb)
	var m2: Control = S.open_menu(host)
	await wait_frames(3)
	host.free()
	await wait_frames(3)
	check(not S.is_menu_open(), "is_menu_open false after host freed")
	check_eq(closed_count[0], 1, "menu_closed emitted once after host freed")
	S.menu_closed.disconnect(cb)
	info("mouse mode after: %d" % Input.mouse_mode)

	# ---- f. mouse-mode restore across 'scene change' (self-hosted)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	S.open_menu(null)
	await wait_frames(2)
	info("mouse mode while open: %d" % Input.mouse_mode)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE  # simulate FrontEnd setting visible after match end
	S.close_menu()
	await wait_frames(3)
	info("mouse mode after close (front end wanted VISIBLE=0): %d" % Input.mouse_mode)
	check(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "closing a self-hosted menu after a scene change does not re-capture the mouse")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# ---- g. video countdown + close
	var m3: Control = S.open_menu(null)
	await wait_frames(3)
	m3.call("open_tab", &"video")
	await wait_frames(3)
	var vt: Control = m3.call("get_tab_node", &"video")
	var before: String = str(S.get_value("video", "window_mode"))
	var target_mode: String = "borderless" if before != "borderless" else "windowed"
	vt.call("stage_value", "window_mode", target_mode)
	var applied: bool = bool(vt.call("apply_display"))
	info("apply_display=%s pending=%s before=%s now=%s" % [applied, vt.call("is_confirm_pending"), before, str(S.get_value("video", "window_mode"))])
	_tap(KEY_E)
	await wait_frames(2)
	check_eq(m3.call("get_current_tab"), &"video", "E during display countdown does not leave video tab")
	S.close_menu()
	await wait_frames(3)
	check_eq(str(S.get_value("video", "window_mode")), before, "closing during countdown reverts display")
