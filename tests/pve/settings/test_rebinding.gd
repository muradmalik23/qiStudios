extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## Key rebinding: persistence across a simulated restart, InputBootstrap not re-adding
## defaults, conflicts/steal, mouse + gamepad serialization, reset, and the CONTROLS tab UI
## (capture mode fed through Viewport.push_input and the tab's handler).
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_rebinding.gd

const IB_PATH: String = "res://core/InputBootstrap.gd"

var IB: GDScript = null


func _init() -> void:
	test_name = "rebinding"


func run_tests() -> void:
	IB = load(IB_PATH) as GDScript
	check(IB != null, "InputBootstrap loads")
	use_temp_config("main")
	_test_persist_restart()
	_test_conflicts_and_steal()
	_test_serialization_round_trip()
	_test_reset()
	await _test_ui()
	S.call(&"reset_bindings")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func key(code: Key) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	k.keycode = code
	k.pressed = true
	return k


func mouse(b: MouseButton) -> InputEventMouseButton:
	var m := InputEventMouseButton.new()
	m.button_index = b
	m.pressed = true
	return m


func joy_button(b: JoyButton) -> InputEventJoypadButton:
	var j := InputEventJoypadButton.new()
	j.button_index = b
	j.pressed = true
	return j


func joy_axis(a: JoyAxis, v: float) -> InputEventJoypadMotion:
	var j := InputEventJoypadMotion.new()
	j.axis = a
	j.axis_value = v
	return j


func has_key(action: StringName, code: Key) -> bool:
	for ev: InputEvent in InputMap.action_get_events(action):
		if ev is InputEventKey:
			var k: InputEventKey = ev
			if k.physical_keycode == code or k.keycode == code:
				return true
	return false


func slot_text(action: StringName, slot: int) -> String:
	var slots: Array = S.call(&"get_binding_slots", action)
	return String(S.call(&"event_to_text", slots[slot]))


func matches(a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return a == null and b == null
	return bool(S.call(&"events_match", a, b))


func user_bound() -> Dictionary:
	return IB.get(&"user_bound_actions") as Dictionary


## Simulates a fresh process: static user_bound cleared, InputMap rebuilt from project
## defaults by InputBootstrap, then Settings load + apply (exactly what Settings._ready does).
func simulate_restart(path: String) -> void:
	user_bound().clear()
	for a: Variant in S.call(&"get_rebindable_actions"):
		var sa := StringName(a)
		InputMap.action_erase_events(sa)
		for ev: Variant in S.call(&"get_default_binding_slots", sa):
			if ev != null:
				InputMap.action_add_event(sa, (ev as InputEvent).duplicate())
	IB.call(&"ensure_actions")
	S.call(&"load_settings", path)
	S.call(&"apply_all")


# ---------------------------------------------------------------------------
# API tests
# ---------------------------------------------------------------------------

func _test_persist_restart() -> void:
	var p: String = temp_path("main")
	check(has_key(&"jump", KEY_SPACE), "jump defaults to Space")
	S.call(&"set_binding_slot", &"jump", 0, key(KEY_J), false)
	check(has_key(&"jump", KEY_J) and not has_key(&"jump", KEY_SPACE), "jump rebound to J live")
	check(user_bound().has(&"jump"), "jump marked user-bound in InputBootstrap")
	S.call(&"save_now")
	var cfg := read_cfg(p)
	var b: Variant = cfg.get_value("controls", "bindings", {}) if cfg != null else {}
	check(b is Dictionary and (b as Dictionary).has("jump"), "controls/bindings on disk contains jump")
	simulate_restart(p)
	check(has_key(&"jump", KEY_J), "after restart jump has J")
	check(not has_key(&"jump", KEY_SPACE), "after restart jump does NOT have Space")
	IB.call(&"ensure_actions")
	check(not has_key(&"jump", KEY_SPACE), "InputBootstrap.ensure_actions() does not re-add Space")
	check(has_key(&"vehicle_handbrake", KEY_SPACE), "vehicle_handbrake (shares default Space) untouched")
	check_eq(slot_text(&"jump", 0), "J", "jump primary slot text")


func _test_conflicts_and_steal() -> void:
	var c: Array = S.call(&"find_conflicts", &"reload", key(KEY_E))
	check(c.has(&"interact"), "find_conflicts(reload, E) contains interact %s" % str(c))
	var c2: Array = S.call(&"find_conflicts", &"vehicle_handbrake", key(KEY_J))
	check(not c2.has(&"jump"), "vehicle context does not conflict with on-foot jump")
	var c3: Array = S.call(&"find_conflicts", &"map_toggle", key(KEY_W))
	check(c3.has(&"move_forward"), "global context (map) conflicts with on-foot W")
	var ret: Array = S.call(&"set_binding_slot", &"reload", 0, key(KEY_E), true)
	check(ret.has(&"interact"), "set_binding_slot(steal) reports interact")
	check(has_key(&"reload", KEY_E), "reload now has E")
	check(not has_key(&"interact", KEY_E), "steal removed E from interact")
	S.call(&"reset_bindings", &"reload")
	S.call(&"reset_bindings", &"interact")
	check(has_key(&"reload", KEY_R) and has_key(&"interact", KEY_E), "per-action reset restores R / E")


func _test_serialization_round_trip() -> void:
	var p: String = temp_path("main")
	var cases: Array = [
		[&"fire_primary", 1, mouse(MOUSE_BUTTON_XBUTTON1), "Mouse 4"],
		[&"weapon_next", 1, mouse(MOUSE_BUTTON_MIDDLE), "Mouse Middle"],
		[&"jump", 2, joy_button(JOY_BUTTON_A), "Pad A"],
		[&"crouch", 2, joy_axis(JOY_AXIS_TRIGGER_RIGHT, 0.9), "Pad RT"],
		[&"move_forward", 2, joy_axis(JOY_AXIS_LEFT_Y, -0.8), "Left Stick Y-"],
		[&"reload", 1, mouse(MOUSE_BUTTON_WHEEL_DOWN), "Wheel Down"],
	]
	# reload secondary = Wheel Down conflicts with weapon_prev; keep both (no steal) on purpose.
	for cs: Array in cases:
		if int(cs[1]) < 0:
			continue
		S.call(&"set_binding_slot", cs[0], cs[1], cs[2], false)
	S.call(&"save_now")
	simulate_restart(p)
	for cs2: Array in cases:
		if int(cs2[1]) < 0:
			continue
		var slots: Array = S.call(&"get_binding_slots", cs2[0])
		var norm: InputEvent = S.call(&"normalize_event", cs2[2])
		check(matches(slots[cs2[1]], norm), "%s slot %d survives restart" % [cs2[0], cs2[1]])
		check_eq(slot_text(cs2[0], cs2[1]), String(cs2[3]), "%s slot %d text" % [cs2[0], cs2[1]])
	check(has_key(&"jump", KEY_J), "jump primary J still there alongside Pad A")
	var sticks: Array = S.call(&"get_binding_slots", &"move_forward")
	check(sticks[2] is InputEventJoypadMotion and (sticks[2] as InputEventJoypadMotion).axis_value < 0.0,
		"stick direction (negative) preserved")
	for ev: InputEvent in [key(KEY_F13), mouse(MOUSE_BUTTON_XBUTTON2), mouse(MOUSE_BUTTON_WHEEL_UP),
			joy_button(JOY_BUTTON_DPAD_LEFT), joy_axis(JOY_AXIS_RIGHT_X, 1.0)]:
		var d: Dictionary = S.call(&"event_to_dict", ev)
		var back: Variant = S.call(&"dict_to_event", d)
		check(matches(back, ev), "event_to_dict/dict_to_event round trip %s" % str(d))


func _test_reset() -> void:
	S.call(&"reset_bindings")
	var bad: Array = []
	for a: Variant in S.call(&"get_rebindable_actions"):
		var cur: Array = S.call(&"get_binding_slots", a)
		var def: Array = S.call(&"get_default_binding_slots", a)
		for i: int in 3:
			if not matches(cur[i], def[i]):
				bad.append(String(a))
				break
	check(bad.is_empty(), "reset_bindings restores every action to defaults %s" % str(bad))
	var ov: Variant = S.call(&"get_value", "controls", "bindings")
	check(ov is Dictionary and (ov as Dictionary).is_empty(), "reset_bindings clears the override dict")
	check(user_bound().is_empty(), "reset_bindings clears InputBootstrap.user_bound_actions %s" % str(user_bound().keys()))
	check(has_key(&"jump", KEY_SPACE) and not has_key(&"jump", KEY_J), "jump back to Space")


# ---------------------------------------------------------------------------
# UI tests
# ---------------------------------------------------------------------------

func _test_ui() -> void:
	var menu: Control = S.call(&"open_menu")
	check(menu != null, "Settings.open_menu() returns the menu")
	if menu == null:
		return
	await wait_frames(2)
	menu.call(&"open_tab", &"controls")
	await wait_frames(2)
	var tab: Control = menu.call(&"get_tab_node", &"controls")
	check(tab != null and tab.has_method(&"start_capture"), "CONTROLS tab is the real ControlsTab (parsed, not placeholder)")
	if tab == null or not tab.has_method(&"start_capture"):
		return
	check_eq(menu.call(&"get_current_tab"), &"controls", "controls tab open")
	# Every visible action has a row with 3 slot buttons; categories present.
	var acts: Array = tab.call(&"get_visible_actions")
	var missing: Array = []
	for a: Variant in acts:
		if tab.call(&"get_slot_button", a, 2) == null:
			missing.append(a)
	check(missing.is_empty() and acts.size() >= 30, "row + 3 slots for each of %d actions %s" % [acts.size(), str(missing)])
	check_eq(String(tab.call(&"get_action_display_name", &"fire_secondary")), "Aim Down Sights", "friendly name fire_secondary")
	check_eq(String(tab.call(&"get_action_display_name", &"some_team_action")), "Some Team Action", "humanized unknown action")
	check_eq(String(tab.call(&"get_action_category", &"some_team_action")), "other", "unknown action -> Other")
	var jb: Button = tab.call(&"get_slot_button", &"jump", 0)
	check_eq(jb.text, "Space", "jump primary button shows Space")
	var badged: Array = []
	for a3: Variant in tab.call(&"get_bind_order"):
		if ((tab.call(&"get_bind_row", a3) as Dictionary)["badge"] as Label).visible:
			badged.append(a3)
	check(badged.is_empty(), "no CONFLICT badges with default bindings %s" % str(badged))
	# hack_visor moved off Tab (scoreboard) to Y.
	check(has_key(&"hack_visor", KEY_Y) and not has_key(&"hack_visor", KEY_TAB), "hack_visor default is Y, not Tab")
	check_eq((tab.call(&"get_slot_button", &"hack_visor", 0) as Button).text, "Y", "Cyber Visor row shows Y")
	# Alias whitelist: only listed pairs are exempt from the badge.
	check(bool(tab.call(&"is_default_alias", &"gadget_1", &"throw_grenade")) and bool(tab.call(&"is_default_alias", &"interact", &"vehicle_enter_exit")),
		"whitelisted default aliases recognised")
	check(not bool(tab.call(&"is_default_alias", &"scoreboard", &"hack_visor")), "scoreboard/hack_visor is NOT an alias")
	check(not bool(tab.call(&"is_default_alias", &"reload", &"interact")), "reload/interact is NOT an alias any more")
	# Pad X = reload only; interact/revive on D-Down; no un-whitelisted shared pad default.
	var rx: Array = S.call(&"find_conflicts", &"reload", joy_button(JOY_BUTTON_X))
	check(rx.is_empty(), "Pad X (reload) conflicts with nothing %s" % str(rx))
	for dd: Variant in S.call(&"find_conflicts", &"interact", joy_button(JOY_BUTTON_DPAD_DOWN)):
		check(bool(tab.call(&"is_default_alias", &"interact", StringName(dd))), "Pad D-Down share %s is whitelisted" % str(dd))
	check(not has_key(&"pause_menu", KEY_ESCAPE) and has_key(&"pause", KEY_ESCAPE), "Esc fires only canonical 'pause'")
	# A real (non-whitelisted) overlap between two shipped defaults must be badged.
	for dn: StringName in [&"zz_dup_a", &"zz_dup_b"]:
		InputMap.add_action(dn)
		InputMap.action_add_event(dn, key(KEY_F9))
	S.call(&"refresh_action_defaults")
	tab.call(&"refresh")
	await wait_frames(1)
	var dra: Dictionary = tab.call(&"get_bind_row", &"zz_dup_a")
	check(not dra.is_empty() and (dra["badge"] as Label).visible, "two DEFAULT bindings on F9 (not whitelisted) show CONFLICT badge")
	for dn2: StringName in [&"zz_dup_a", &"zz_dup_b"]:
		InputMap.erase_action(dn2)
	tab.call(&"refresh")
	await wait_frames(1)
	jb = tab.call(&"get_slot_button", &"jump", 0)  # rows were rebuilt
	check(tab.call(&"get_bind_row", &"zz_dup_a") == null or (tab.call(&"get_bind_row", &"zz_dup_a") as Dictionary).is_empty(), "removed actions disappear on refresh")
	# Reserved actions: canonical pause + graphics_menu shown locked; legacy pause_menu hidden.
	check(not (tab.call(&"get_visible_actions") as Array).has(&"pause_menu"), "legacy 'pause_menu' not listed")
	var locked: Array = tab.call(&"get_locked_actions")
	check(locked.has(&"pause") and locked.has(&"graphics_menu"), "reserved rows shown locked %s" % str(locked))
	for nr: StringName in [&"pause_menu", &"graphics_menu", &"pause"]:
		check(tab.call(&"get_slot_button", nr, 0) == null, "%s has no rebind buttons" % nr)
	# Default gamepad layout fills the Gamepad column.
	for pd: Array in [[&"jump", "Pad A"], [&"crouch", "Pad B"], [&"reload", "Pad X"], [&"weapon_next", "Pad Y"],
			[&"fire_primary", "Pad RT"], [&"fire_secondary", "Pad LT"], [&"sprint", "Pad L3"], [&"melee", "Pad R3"],
			[&"gadget_1", "Pad LB"], [&"hack_execute", "Pad RB"], [&"map_toggle", "Pad Back"], [&"interact", "D-Pad Down"]]:
		var pb: Button = tab.call(&"get_slot_button", pd[0], 2)
		check(pb != null and pb.text == String(pd[1]), "%s gamepad default = %s (got '%s')" % [pd[0], pd[1], pb.text if pb != null else "?"])
	var padded: int = 0
	for a4: Variant in tab.call(&"get_bind_order"):
		var gb: Button = tab.call(&"get_slot_button", a4, 2)
		if gb != null and gb.text != "Unbound":
			padded += 1
	check(padded >= 20, "at least 20 actions have a gamepad default (%d)" % padded)
	# ensure_actions must not re-add the pad default to a user-bound action.
	S.call(&"set_binding_slot", &"jump", 2, null, false)
	var IBs: GDScript = load("res://core/InputBootstrap.gd")
	IBs.call(&"ensure_actions")
	var jpad := false
	for je: InputEvent in InputMap.action_get_events(&"jump"):
		if je is InputEventJoypadButton or je is InputEventJoypadMotion:
			jpad = true
	check(not jpad, "cleared jump gamepad slot stays cleared after ensure_actions()")
	S.call(&"reset_bindings", &"jump")
	check_eq((tab.call(&"get_slot_button", &"jump", 2) as Button).text, "Pad A", "reset restores jump Pad A")
	for wa: Array in [[&"melee", KEY_V, "Melee"], [&"gadget_1", KEY_G, "Gadget 1"], [&"gadget_2", KEY_X, "Gadget 2"]]:
		check(InputMap.has_action(wa[0]) and has_key(wa[0], wa[1]), "%s exists with default %s" % [wa[0], OS.get_keycode_string(wa[1])])
		check(tab.call(&"get_slot_button", wa[0], 0) != null, "%s has a rebinding row" % wa[0])
		check_eq(String(tab.call(&"get_action_display_name", wa[0])), String(wa[2]), "%s label" % wa[0])
		check_eq(S.call(&"get_action_context", wa[0]), &"foot", "%s in foot context" % wa[0])

	# 1) Capture via the real input pipeline: K -> jump primary.
	tab.call(&"start_capture", &"jump", 0, 0)
	check(bool(tab.call(&"is_capturing")), "is_capturing() true during capture")
	check(jb.text.begins_with("Press"), "slot shows capture prompt")
	root.push_input(key(KEY_U))
	await wait_frames(1)
	check(has_key(&"jump", KEY_U) and not has_key(&"jump", KEY_SPACE), "viewport push_input(U) during capture rebinds jump to U (no conflict dialog: %s)" % str(tab.call(&"is_conflict_dialog_open")))
	check(not bool(tab.call(&"is_capturing")), "capture ended after a key")
	check_eq(jb.text, "U", "slot button text updated")
	check(((tab.call(&"get_bind_row", &"jump") as Dictionary)["reset"] as Button).visible, "row reset button visible when row differs from default")

	# 2) E during capture must NOT cycle the tab; it conflicts with interact -> dialog -> Swap.
	tab.call(&"start_capture", &"reload", 0, 0)
	root.push_input(key(KEY_E))
	await wait_frames(1)
	check_eq(menu.call(&"get_current_tab"), &"controls", "E during capture consumed (tab did not cycle)")
	check(bool(tab.call(&"is_conflict_dialog_open")), "conflict dialog opened for E (interact)")
	var warn: Label = (tab.call(&"get_bind_row", &"reload") as Dictionary)["warn"]
	check(warn.visible and warn.text.contains("Interact"), "inline row warning names Interact: '%s'" % warn.text)
	check(bool(tab.call(&"is_capturing")), "is_capturing() stays true while dialog open (shell won't cycle tabs)")
	# 2b) Focus trap inside the conflict dialog (reviewer P1).
	await wait_frames(2)  # deferred grab_focus on Replace
	var fname := func() -> String: return String(tab.call(&"get_dialog_focus_name"))
	check_eq(fname.call(), "ConflictReplace", "dialog focuses Replace on open")
	if InputMap.has_action(&"revive"):
		check(warn.text.contains("shared by default"), "default alias (revive) labelled 'shared by default': '%s'" % warn.text)
	var nbtn: int = (tab.call(&"_dialog_buttons") as Array).size()
	check_eq(nbtn, 4, "dialog has Replace/Swap/Keep Both/Cancel")
	for _i: int in nbtn:
		root.push_input(key(KEY_TAB))
		await wait_frames(1)
		check(int(tab.call(&"get_dialog_focus_index")) >= 0, "Tab keeps focus inside dialog (%s)" % fname.call())
	check_eq(fname.call(), "ConflictReplace", "Tab x%d wraps back to Replace" % nbtn)
	root.push_input(key(KEY_UP))
	await wait_frames(1)
	check_eq(fname.call(), "ConflictCancel", "Up from first button wraps to Cancel")
	root.push_input(key(KEY_DOWN))
	await wait_frames(1)
	check_eq(fname.call(), "ConflictReplace", "Down from Cancel wraps to Replace")
	var se := InputEventKey.new()
	se.keycode = KEY_TAB
	se.physical_keycode = KEY_TAB
	se.shift_pressed = true
	se.pressed = true
	root.push_input(se)
	await wait_frames(1)
	check(int(tab.call(&"get_dialog_focus_index")) >= 0, "Shift+Tab stays inside dialog (%s)" % fname.call())
	jb.grab_focus()  # something behind the dim tries to take focus
	await wait_frames(2)
	check(int(tab.call(&"get_dialog_focus_index")) >= 0, "focus forced back into dialog after a row grabbed it (%s)" % fname.call())
	check_eq(menu.call(&"get_current_tab"), &"controls", "navigation inside dialog did not cycle tabs")
	check(bool(tab.call(&"is_conflict_dialog_open")), "dialog still open after navigation")
	# Enter activates the focused DIALOG button: move to Swap and press Enter.
	var guard: int = 0
	while fname.call() != "ConflictSwap" and guard < 8:
		root.push_input(key(KEY_RIGHT))
		await wait_frames(1)
		guard += 1
	check_eq(fname.call(), "ConflictSwap", "Right arrow reaches Swap")
	root.push_input(key(KEY_ENTER))
	await wait_frames(2)
	check(not bool(tab.call(&"is_conflict_dialog_open")), "Enter on Swap closed the dialog")
	check(has_key(&"reload", KEY_E) and has_key(&"interact", KEY_R), "Swap: reload=E, interact=R")
	check(not has_key(&"interact", KEY_E) and not has_key(&"reload", KEY_R), "Swap removed the old inputs")

	# 3) Replace path.
	tab.call(&"start_capture", &"sprint", 0, 0)
	tab.call(&"handle_capture_event", key(KEY_W))
	check(bool(tab.call(&"is_conflict_dialog_open")), "W on sprint -> conflict dialog")
	tab.call(&"press_conflict_choice", "Replace")
	await wait_frames(1)
	check(has_key(&"sprint", KEY_W) and not has_key(&"move_forward", KEY_W), "Replace stole W from Move Forward")
	S.call(&"reset_bindings", &"sprint")
	S.call(&"reset_bindings", &"move_forward")

	# 3b) A share that both actions have by default (gadget_1 / throw_grenade on G) is not a conflict.
	if has_key(&"throw_grenade", KEY_G):
		tab.call(&"clear_slot", &"gadget_1", 0)
		tab.call(&"start_capture", &"gadget_1", 0, 0)
		tab.call(&"handle_capture_event", key(KEY_G))
		check(not bool(tab.call(&"is_conflict_dialog_open")), "default alias G (throw_grenade) opens no conflict dialog for gadget_1")
		check(has_key(&"gadget_1", KEY_G) and has_key(&"throw_grenade", KEY_G), "gadget_1 rebound to G, throw_grenade keeps G")
		S.call(&"reset_bindings", &"gadget_1")

	# 4) Esc cancels capture without closing the menu; handle_back during capture.
	tab.call(&"start_capture", &"jump", 1, 0)
	root.push_input(key(KEY_ESCAPE))
	await wait_frames(1)
	check(not bool(tab.call(&"is_capturing")), "Esc cancelled capture")
	check(bool(S.call(&"is_menu_open")), "Esc during capture did not close the menu")
	tab.call(&"start_capture", &"jump", 1, 0)
	check(bool(tab.call(&"handle_back")), "handle_back() during capture returns true")
	check(not bool(tab.call(&"is_capturing")), "handle_back() cancelled capture")
	check(not bool(tab.call(&"handle_back")), "handle_back() idle returns false")

	# 5) Arm delay ignores the starting click/key.
	tab.call(&"start_capture", &"jump", 1)
	tab.call(&"handle_capture_event", key(KEY_L))
	check(not has_key(&"jump", KEY_L) and bool(tab.call(&"is_capturing")), "input inside arm delay ignored")
	await wait_seconds(0.25)
	tab.call(&"handle_capture_event", key(KEY_L))
	check(has_key(&"jump", KEY_L), "input after arm delay binds (jump secondary = L)")

	# 6) Delete clears; mouse buttons on KB slot; gamepad slot rejects keys, takes pad input.
	tab.call(&"start_capture", &"jump", 1, 0)
	tab.call(&"handle_capture_event", key(KEY_DELETE))
	check((S.call(&"get_binding_slots", &"jump") as Array)[1] == null, "Delete clears the slot")
	tab.call(&"start_capture", &"fire_secondary", 1, 0)
	var rel := mouse(MOUSE_BUTTON_XBUTTON2)
	rel.pressed = false
	tab.call(&"handle_capture_event", rel)
	check(bool(tab.call(&"is_capturing")), "mouse release ignored (needs a press)")
	tab.call(&"handle_capture_event", mouse(MOUSE_BUTTON_XBUTTON2))
	check(matches((S.call(&"get_binding_slots", &"fire_secondary") as Array)[1], mouse(MOUSE_BUTTON_XBUTTON2)), "Mouse 5 bound to ADS secondary")
	tab.call(&"start_capture", &"weapon_1", 1, 0)
	tab.call(&"handle_capture_event", mouse(MOUSE_BUTTON_WHEEL_LEFT))
	check(matches((S.call(&"get_binding_slots", &"weapon_1") as Array)[1], mouse(MOUSE_BUTTON_WHEEL_LEFT)), "wheel input bindable")
	tab.call(&"start_capture", &"jump", 2, 0)
	tab.call(&"handle_capture_event", key(KEY_P))
	check(bool(tab.call(&"is_capturing")) and not has_key(&"jump", KEY_P), "gamepad slot rejects keyboard")
	tab.call(&"handle_capture_event", joy_axis(JOY_AXIS_LEFT_X, 0.3))
	check(bool(tab.call(&"is_capturing")), "small stick motion ignored")
	tab.call(&"handle_capture_event", joy_button(JOY_BUTTON_Y))
	check(bool(tab.call(&"is_conflict_dialog_open")), "Pad Y on jump conflicts with default Next Weapon (Pad Y)")
	tab.call(&"press_conflict_choice", "Cancel")
	tab.call(&"start_capture", &"jump", 2, 0)
	tab.call(&"handle_capture_event", joy_button(JOY_BUTTON_MISC1))
	check(matches((S.call(&"get_binding_slots", &"jump") as Array)[2], joy_button(JOY_BUTTON_MISC1)), "free pad button bound to jump gamepad slot")
	tab.call(&"start_capture", &"jump", 0, 0)
	tab.call(&"handle_capture_event", joy_button(JOY_BUTTON_X))
	check(bool(tab.call(&"is_capturing")), "KB slot ignores gamepad buttons")
	tab.call(&"handle_capture_event", joy_button(JOY_BUTTON_B))
	check(not bool(tab.call(&"is_capturing")), "Pad B cancels a KB-slot capture")

	# 7) Conflict badge via Keep Both.
	tab.call(&"start_capture", &"map_toggle", 1, 0)
	tab.call(&"handle_capture_event", key(KEY_W))
	tab.call(&"press_conflict_choice", "KeepBoth")
	await wait_frames(1)
	var mf: Dictionary = tab.call(&"get_bind_row", &"move_forward")
	check((mf["badge"] as Label).visible, "Keep Both -> Move Forward shows CONFLICT badge")
	check(((tab.call(&"get_bind_row", &"map_toggle") as Dictionary)["badge"] as Label).visible, "Map shows CONFLICT badge")
	check(not ((tab.call(&"get_bind_row", &"vehicle_handbrake") as Dictionary)["badge"] as Label).visible,
		"Handbrake/Jump-style cross-context share has no badge")

	# 8) Focus grid: slot 1 of jump -> down goes to slot 1 of the next row.
	var order: Array = tab.call(&"get_bind_order")
	var j_idx: int = order.find(&"jump")
	var s1: Button = tab.call(&"get_slot_button", &"jump", 1)
	var down: Node = s1.get_node_or_null(s1.focus_neighbor_bottom)
	check(down != null and down == tab.call(&"get_slot_button", order[j_idx + 1], 1) if j_idx >= 0 and j_idx + 1 < order.size() else false,
		"focus grid: down from a slot goes to the same column in the next row")

	# 9) Row reset + Reset tab (sens AND bindings).
	S.call(&"set_value", "controls", "sens", 2.5)
	((tab.call(&"get_bind_row", &"jump") as Dictionary)["reset"] as Button).pressed.emit()
	check(has_key(&"jump", KEY_SPACE) and not has_key(&"jump", KEY_U), "row reset button restores jump defaults")
	tab.call(&"reset_to_defaults")
	check_near(float(S.call(&"get_value", "controls", "sens")), 1.0, 0.0001, "tab reset_to_defaults resets sensitivity")
	var ov: Variant = S.call(&"get_value", "controls", "bindings")
	check(ov is Dictionary and (ov as Dictionary).is_empty(), "tab reset_to_defaults resets all bindings")
	check(has_key(&"reload", KEY_R) and has_key(&"interact", KEY_E), "reload/interact defaults back after tab reset")
	var sens_slider: HSlider = (tab.call(&"get_row", "sens") as Dictionary)["slider"]
	check_near(sens_slider.value, 1.0, 0.0001, "sens slider refreshed")
	menu.call(&"close")
	await wait_frames(2)
