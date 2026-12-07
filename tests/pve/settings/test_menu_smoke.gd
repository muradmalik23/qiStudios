extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Settings menu shell smoke test: open, 6 tabs, tab contract, never pauses, Esc/confirm
## handling, Q/E cycling, close restores state.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_menu_smoke.gd

## Flip to true (lead) once every tab script exists: placeholders then FAIL instead of INFO.
const REQUIRE_ALL_TABS: bool = true
const EXPECTED_TABS: Array = [&"audio", &"video", &"controls", &"gameplay", &"accessibility", &"network"]

var _closed_count: int = 0


func _init() -> void:
	test_name = "menu_smoke"


func _key(code: Key, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	return ev


func _send_key(code: Key) -> void:
	root.push_input(_key(code, true))
	root.push_input(_key(code, false))


func run_tests() -> void:
	use_temp_config("main")
	S.connect(&"menu_closed", func() -> void: _closed_count += 1)
	var prev_mouse: int = Input.mouse_mode
	check(not S.call(&"is_menu_open"), "menu closed at start")
	check(not paused, "tree not paused at start")

	var menu: Control = S.call(&"open_menu", null)
	check(menu != null, "open_menu(null) returns a Control")
	if menu == null:
		return
	await wait_frames(3)
	check(menu.is_inside_tree(), "menu is in the tree")
	check(S.call(&"is_menu_open"), "is_menu_open() true after open")
	check(menu.is_in_group(&"modal_ui") and menu.is_in_group(&"settings_menu"), "menu in groups modal_ui + settings_menu")
	check_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE, "mouse visible while menu open")
	check(not paused, "opening menu does not pause the tree")
	check(S.call(&"open_menu", null) == menu, "second open_menu returns the same instance")

	var ids: Array = menu.call(&"get_tab_ids")
	check_eq(ids.size(), 6, "menu has 6 tabs")
	check(ids == EXPECTED_TABS, "tab order %s" % str(ids))
	var placeholders: Array = []
	for id: Variant in ids:
		menu.call(&"open_tab", id)
		await process_frame
		var node: Control = menu.call(&"get_tab_node", id)
		check(node != null and node.visible, "tab %s opens and is visible" % id)
		check(menu.call(&"get_current_tab") == id, "current tab == %s" % id)
		if node == null:
			continue
		var is_placeholder: bool = node.get_script() == null
		if is_placeholder:
			placeholders.append(id)
			if REQUIRE_ALL_TABS:
				check(false, "tab %s is a placeholder (script missing or failed to parse)" % id)
			else:
				info("tab %s is a PLACEHOLDER (script missing or failed to parse)" % id)
			continue
		check(node.has_method(&"setup") and node.has_method(&"refresh"), "tab %s implements setup + refresh" % id)
		node.call(&"refresh")
		var opt: Array = []
		for m: StringName in [&"reset_to_defaults", &"first_focus", &"handle_back", &"on_menu_closing"]:
			if node.has_method(m):
				opt.append(String(m))
		info("tab %s optional methods: %s" % [id, ", ".join(opt)])
		if node.has_method(&"first_focus"):
			var ff: Variant = node.call(&"first_focus")
			check(ff == null or (ff is Control and (ff as Control).focus_mode != Control.FOCUS_NONE), "tab %s first_focus is focusable" % id)
		check(not paused, "tab %s does not pause the tree" % id)
	info("placeholder tabs: %s" % (str(placeholders) if not placeholders.is_empty() else "none"))
	check(not placeholders.has(&"audio"), "AUDIO tab is real (music toggle reachable)")

	# Audio tab music toggle drives Settings (if the tab is real).
	var audio_tab: Control = menu.call(&"get_tab_node", &"audio")
	if audio_tab != null and audio_tab.has_method(&"get_row"):
		var row: Dictionary = audio_tab.call(&"get_row", "music_enabled")
		if not row.is_empty() and row.get("button") is BaseButton:
			var b: BaseButton = row["button"]
			var before: bool = bool(S.call(&"get_value", "audio", "music_enabled"))
			b.button_pressed = not before
			check_eq(S.call(&"get_value", "audio", "music_enabled"), not before, "AUDIO tab Music button toggles audio/music_enabled")
			b.button_pressed = before
			check_eq(S.call(&"get_value", "audio", "music_enabled"), before, "AUDIO tab Music button toggles back")

	# Q/E tab cycling.
	menu.call(&"open_tab", &"audio")
	await process_frame
	_send_key(KEY_E)
	await process_frame
	check_eq(menu.call(&"get_current_tab"), &"video", "E cycles to next tab")
	_send_key(KEY_Q)
	await process_frame
	check_eq(menu.call(&"get_current_tab"), &"audio", "Q cycles to previous tab")

	# Reset confirm: Esc closes the confirm first, not the menu.
	menu.call(&"_on_reset_pressed")
	await process_frame
	check(menu.call(&"is_confirm_open"), "Reset button opens confirm dialog")
	await _check_confirm_focus_trap(menu)
	_send_key(KEY_ESCAPE)
	await wait_frames(2)
	check(is_instance_valid(menu) and S.call(&"is_menu_open"), "Esc with confirm open keeps menu open")
	check(is_instance_valid(menu) and not menu.call(&"is_confirm_open"), "Esc closes the confirm dialog")

	# Esc closes the menu.
	var closed_before: int = _closed_count
	_send_key(KEY_ESCAPE)
	await wait_frames(3)
	if is_instance_valid(menu) and menu.is_inside_tree():
		info("root.push_input(Esc) did not close the menu; falling back to menu._input()")
		menu.call(&"_input", _key(KEY_ESCAPE))
		await wait_frames(3)
	check(not is_instance_valid(menu) or not menu.is_inside_tree(), "Esc closes and frees the menu")
	check(not S.call(&"is_menu_open"), "is_menu_open() false after close")
	check(_closed_count == closed_before + 1, "menu_closed emitted once")
	check_eq(Input.mouse_mode, prev_mouse, "mouse mode restored after close")
	check(not paused, "tree still not paused after close")
	check(not S.call(&"has_unsaved_changes"), "closing the menu flushes pending saves")

	# Re-open (last tab remembered) and close via API.
	var m2: Control = S.call(&"open_menu", null)
	await wait_frames(2)
	check(m2 != null and m2 != menu, "menu re-opens as a fresh instance")
	if m2 != null:
		check_eq(m2.call(&"get_current_tab"), &"audio", "re-opened menu starts on last tab")
		S.call(&"close_menu")
		await wait_frames(2)
		check(not S.call(&"is_menu_open"), "close_menu() closes it")

	# Hosting under a caller-provided Control (pause menu style).
	var host := Control.new()
	host.name = "FakePauseMenu"
	root.add_child(host)
	track_node(host)
	var m3: Control = S.call(&"open_menu", host)
	await wait_frames(2)
	check(m3 != null and m3.get_parent() == host, "open_menu(parent Control) hosts the menu under that parent")
	host.queue_free()
	_extra_nodes.erase(host)
	await wait_frames(2)
	check(not S.call(&"is_menu_open"), "freeing the host closes the menu cleanly")
	check_eq(Input.mouse_mode, prev_mouse, "mouse mode restored after host freed")

	await _test_input_swallow()


# --- Regression: Reset confirm traps keyboard/gamepad focus (lead fix) -----------------

func _check_confirm_focus_trap(menu: Control) -> void:
	var yes: Control = menu.find_child("ConfirmYes", true, false) as Control
	var no: Control = menu.find_child("ConfirmNo", true, false) as Control
	check(yes != null and no != null, "confirm dialog has ConfirmYes + ConfirmNo")
	if yes == null or no == null:
		return
	for pair: Array in [[yes, no], [no, yes]]:
		var a: Control = pair[0]
		var other: Control = pair[1]
		for prop: StringName in [&"focus_neighbor_left", &"focus_neighbor_right", &"focus_next", &"focus_previous", &"focus_neighbor_top", &"focus_neighbor_bottom"]:
			var np: NodePath = a.get(prop)
			var target: Node = a.get_node_or_null(np) if not np.is_empty() else null
			check(target == other or target == a, "%s.%s -> %s (must be the other button or itself)" % [a.name, prop, target.name if target != null else "<empty/escapes dialog>"])
		for prop2: StringName in [&"focus_neighbor_left", &"focus_neighbor_right", &"focus_next", &"focus_previous"]:
			var np2: NodePath = a.get(prop2)
			check(a.get_node_or_null(np2) == other, "%s.%s points to %s" % [a.name, prop2, other.name])
	await process_frame
	var vp: Viewport = menu.get_viewport()
	check(vp.gui_get_focus_owner() == no, "confirm opens with Cancel focused (owner %s)" % str(vp.gui_get_focus_owner()))
	# Walk focus with Tab / arrows / Shift+Tab: must never leave the dialog.
	var seq: Array = [KEY_TAB, KEY_TAB, KEY_DOWN, KEY_UP, KEY_LEFT, KEY_RIGHT, KEY_TAB]
	var escaped: Array = []
	for code: Key in seq:
		_send_key(code)
		await process_frame
		var fo: Control = vp.gui_get_focus_owner()
		if fo != yes and fo != no:
			escaped.append("%s->%s" % [OS.get_keycode_string(code), str(fo)])
	check(escaped.is_empty(), "Tab/arrow navigation stays inside confirm dialog %s" % (str(escaped) if not escaped.is_empty() else ""))
	if no.has_focus() == false:
		no.grab_focus()


# --- Regression: open menu swallows world input; closed menu lets it through (lead fix) ---

const PROBE_SRC: String = """extends Node
var keys: int = 0
var wheels: int = 0
var joys: int = 0
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_R:
		keys += 1
	elif e is InputEventMouseButton and e.pressed and (e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		wheels += 1
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_Y:
		joys += 1
"""


func _make_probe(probe_name: String) -> Node:
	var gs := GDScript.new()
	gs.source_code = PROBE_SRC
	gs.reload()
	var n := Node.new()
	n.set_script(gs)
	n.name = probe_name
	root.add_child(n)
	track_node(n)
	return n


func _push_world_inputs() -> void:
	_send_key(KEY_R)
	var vs: Vector2 = Vector2(root.size)
	for b: MouseButton in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var mb := InputEventMouseButton.new()
		mb.button_index = b
		mb.pressed = true
		mb.factor = 1.0
		mb.position = vs * 0.5
		mb.global_position = mb.position
		root.push_input(mb)
		var mr: InputEventMouseButton = mb.duplicate()
		mr.pressed = false
		root.push_input(mr)
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_Y
	jb.pressed = true
	root.push_input(jb)
	var jr := InputEventJoypadButton.new()
	jr.button_index = JOY_BUTTON_Y
	jr.pressed = false
	root.push_input(jr)


func _probe_counts(p: Node) -> String:
	return "R=%d wheel=%d joyY=%d" % [int(p.get(&"keys")), int(p.get(&"wheels")), int(p.get(&"joys"))]


func _test_input_swallow() -> void:
	var probe: Node = _make_probe("WorldInputProbe")  # added BEFORE opening (like a level scene)
	await process_frame
	var menu: Control = S.call(&"open_menu", null)
	await wait_frames(3)
	check(menu != null and S.call(&"is_menu_open"), "menu open for input-swallow test")
	for id: Variant in [&"audio", &"controls", &"gameplay"]:
		menu.call(&"open_tab", id)
		await process_frame
		_push_world_inputs()
		await wait_frames(2)
	check_eq(int(probe.get(&"keys")), 0, "menu open: world _unhandled_input gets no key R")
	check_eq(int(probe.get(&"wheels")), 0, "menu open: world _unhandled_input gets no mouse wheel")
	check_eq(int(probe.get(&"joys")), 0, "menu open: world _unhandled_input gets no joy Y")
	# Probe added AFTER opening sits later in the tree -> earlier in _unhandled_input dispatch.
	var late: Node = _make_probe("LateWorldInputProbe")
	await wait_frames(2)  # Settings deferred-moves its menu layer back to last child
	check(root.get_child(root.get_child_count() - 1) != late, "menu layer moved back after a late root child was added")
	_push_world_inputs()
	await wait_frames(2)
	check(_probe_counts(late) == "R=0 wheel=0 joyY=0", "probe added AFTER menu opened is also blocked (%s)" % _probe_counts(late))
	S.call(&"close_menu")
	await wait_frames(3)
	check(not S.call(&"is_menu_open"), "menu closed for input-swallow test")
	_push_world_inputs()
	await wait_frames(2)
	check_eq(int(probe.get(&"keys")), 1, "menu closed: world _unhandled_input gets key R")
	check(int(probe.get(&"wheels")) >= 1, "menu closed: world _unhandled_input gets mouse wheel (%s)" % _probe_counts(probe))
	check_eq(int(probe.get(&"joys")), 1, "menu closed: world _unhandled_input gets joy Y")
