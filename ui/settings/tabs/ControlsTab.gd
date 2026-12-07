extends Control
## CONTROLS tab. Owner: Settings team.
## Mouse / gamepad sensitivity + FULL rebinding of every rebindable InputMap action.
## Each action has 3 slots: [Primary KB/M] [Secondary KB/M] [Gamepad].
##
## Capture mode: click / Enter / A on a slot -> "Press a key...". The next key, mouse button
## (incl. wheel, Mouse 4/5) or (gamepad slot only) gamepad button / axis is bound.
## Esc cancels (gamepad: B on KB slots, Start on the gamepad slot), Backspace/Delete clears
## (right-click on a slot also clears). Capture runs in _input (children before the menu
## shell) and marks every event handled so it never reaches gameplay, GUI or the shell.
## A short arm delay ignores the click/Enter that started the capture.
##
## Conflicts (Settings.find_conflicts) open an in-menu dialog: Replace (steal), Swap
## (other action gets your old input), Keep Both, Cancel. Rows that share an input with
## another action in an overlapping context show a red CONFLICT badge.

const ST := preload("res://ui/settings/SettingsTheme.gd")

const ARM_MS: int = 150
const AXIS_THRESHOLD: float = 0.6
const SLOT_COUNT: int = 3
const SLOT_GAMEPAD: int = 2
const SLOT_W: float = 330.0
const SLOT_H: float = 48.0
const SLOT_TITLES: Array = ["PRIMARY", "SECONDARY", "GAMEPAD"]

## [id, title] in display order.
const CATEGORIES: Array = [
	["movement", "Movement"],
	["combat", "Combat"],
	["weapons", "Weapons"],
	["abilities", "Abilities & Hacking"],
	["interaction", "Interaction"],
	["vehicle", "Vehicle"],
	["interface", "Interface"],
	["other", "Other"],
]

## action -> [category, friendly name]
const ACTION_INFO: Dictionary = {
	&"move_forward": ["movement", "Move Forward"],
	&"move_back": ["movement", "Move Backward"],
	&"move_left": ["movement", "Strafe Left"],
	&"move_right": ["movement", "Strafe Right"],
	&"jump": ["movement", "Jump"],
	&"sprint": ["movement", "Sprint"],
	&"crouch": ["movement", "Crouch"],
	&"slide": ["movement", "Slide"],
	&"lean_left": ["movement", "Lean Left"],
	&"lean_right": ["movement", "Lean Right"],
	&"fire_primary": ["combat", "Fire"],
	&"fire_secondary": ["combat", "Aim Down Sights"],
	&"reload": ["combat", "Reload"],
	&"melee": ["combat", "Melee"],
	&"throw_grenade": ["combat", "Throw Grenade"],
	&"toggle_grenade": ["combat", "Switch Grenade Type"],
	&"gadget_1": ["combat", "Gadget 1"],
	&"gadget_2": ["combat", "Gadget 2"],
	&"weapon_1": ["weapons", "Weapon Slot 1"],
	&"weapon_2": ["weapons", "Weapon Slot 2"],
	&"weapon_3": ["weapons", "Weapon Slot 3"],
	&"weapon_4": ["weapons", "Weapon Slot 4"],
	&"weapon_next": ["weapons", "Next Weapon"],
	&"weapon_prev": ["weapons", "Previous Weapon"],
	&"hack_visor": ["abilities", "Cyber Visor"],
	&"hack_execute": ["abilities", "Execute Quickhack"],
	&"hack_cycle": ["abilities", "Cycle Quickhack"],
	&"ability_1": ["abilities", "Ability 1"],
	&"ability_2": ["abilities", "Ability 2"],
	&"ultimate": ["abilities", "Ultimate"],
	&"interact": ["interaction", "Interact / Revive"],
	&"vehicle_enter_exit": ["vehicle", "Enter / Exit Vehicle"],
	&"vehicle_handbrake": ["vehicle", "Handbrake"],
	&"vehicle_boost": ["vehicle", "Boost"],
	&"vehicle_camera_toggle": ["vehicle", "Toggle Camera View"],
	&"vehicle_horn": ["vehicle", "Horn"],
	&"map_toggle": ["interface", "Map"],
	&"radio_toggle": ["interface", "Radio"],
	&"scoreboard": ["interface", "Scoreboard"],
	&"chat": ["interface", "Chat"],
	&"push_to_talk": ["interface", "Push to Talk"],
	&"ping": ["interface", "Ping"],
	&"advisor_consult": ["interface", "Consult Advisor"],
	&"provost_wheel": ["interface", "Provost Wheel"],
}

## Actions never listed. advisor_consult / provost_wheel are still read by HUDController.gd
## and MenusOverlay.gd (rg-verified), so they stay visible + rebindable.
## `pause` (Esc / Start) is the canonical pause/back action, shown via the locked row.
## Legacy `pause_menu` has no events any more (kept so stale callers don't error): hidden.
const HIDDEN_ACTIONS: Array = [&"pause_menu"]

## Reserved (Settings.NON_REBINDABLE) actions shown read-only at the bottom: [action, name].
const RESERVED_ACTIONS: Array = [
	[&"pause", "Pause Menu / Back"],
	[&"graphics_menu", "Quick Graphics Menu"],
]

var _settings: Node = null
var _menu: Control = null
var _list: VBoxContainer = null
var _bind_box: VBoxContainer = null
var _first: Control = null
var _rows: Dictionary = {}        # controls key -> row dict (sliders/toggles)
var _bind_rows: Dictionary = {}   # action -> {row, style, name, badge, warn, slots:Array[Button], reset}
var _bind_order: Array[StringName] = []
var _reset_all_btn: Button = null

var _capturing: bool = false
var _cap_action: StringName = &""
var _cap_slot: int = -1
var _cap_armed_at: int = 0
var _swallow: InputEvent = null     # release of the just-bound input is eaten too
var _dialog: Control = null
var _rows_refresh_queued: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_NONE


func setup(settings: Node, menu: Control) -> void:
	_settings = settings
	_menu = menu
	var body: Dictionary = ST.make_tab_body(self)
	_list = body["list"]

	# --- Mouse --------------------------------------------------------------
	ST.section_header(_list, "Mouse")
	_add_slider("sens", "Mouse Sensitivity", 0.05, 5.0, 0.01, _fmt2,
		"Camera speed when hip-firing.")
	_first = (_rows["sens"] as Dictionary)["slider"]
	_add_slider("ads_sens", "ADS Sensitivity Multiplier", 0.1, 2.0, 0.01, ST.fmt_mult,
		"Multiplies mouse sensitivity while aiming down sights.")
	_add_toggle("invert_y", "Invert Y Axis", "Push the mouse / stick up to look down.", "ON", "OFF")
	_add_toggle("toggle_ads", "Aim Down Sights Mode", "Toggle: press once to aim. Hold: aim while held.", "TOGGLE", "HOLD")
	_add_toggle("toggle_crouch", "Crouch Mode", "Toggle: press once to crouch. Hold: crouch while held.", "TOGGLE", "HOLD")

	# --- Gamepad ------------------------------------------------------------
	ST.section_header(_list, "Gamepad")
	_add_slider("gamepad_sens", "Stick Look Sensitivity", 0.1, 3.0, 0.01, ST.fmt_mult,
		"Right-stick camera speed.")
	_add_slider("stick_deadzone", "Stick Deadzone", 0.05, 0.6, 0.01, ST.fmt_percent,
		"Ignore small stick movements (raise this if your view drifts).")

	# --- Key bindings -------------------------------------------------------
	ST.section_header(_list, "Key Bindings")
	var hint := ST.make_label("Select a slot and press the new key, mouse button or gamepad button.  "
		+ "Esc cancels, Backspace / Delete (or right-click) clears.", ST.FONT_DESC, ST.TEXT_MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(hint)
	_list.add_child(_make_column_header())
	_bind_box = VBoxContainer.new()
	_bind_box.name = "Bindings"
	_bind_box.add_theme_constant_override(&"separation", 6)
	_list.add_child(_bind_box)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 10)
	_list.add_child(spacer)
	var rr: Dictionary = ST.button_row(_list, "Reset All Bindings", "Reset All", _on_reset_all_pressed,
		"Restore every keyboard, mouse and gamepad binding to its default.")
	_reset_all_btn = rr["button"]
	_reset_all_btn.name = "ResetAllBindings"
	_reset_all_btn.add_theme_color_override(&"font_color", ST.DANGER)
	_build_bind_rows()

	if _settings != null and _settings.has_signal(&"bindings_changed"):
		_settings.connect(&"bindings_changed", _on_bindings_changed)


# ---------------------------------------------------------------------------
# Mouse / gamepad rows
# ---------------------------------------------------------------------------

static func _fmt2(v: float) -> String:
	return "%.2f" % v


func _val(key: String, fallback: Variant = null) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", "controls", key, fallback)


func _put(key: String, value: Variant, persist: bool = true) -> void:
	if _settings != null:
		_settings.call(&"set_value", "controls", key, value, persist)


func _add_slider(key: String, label: String, mn: float, mx: float, step: float, fmt: Callable, desc: String) -> void:
	var r: Dictionary = ST.slider_row(_list, label, mn, mx, step, float(_val(key, mn)), fmt,
		func(v: float) -> void: _put(key, v, false),
		desc,
		func(v: float) -> void: _put(key, v, true))
	var s: HSlider = r["slider"]
	s.name = "Slider_%s" % key
	# Keyboard/gamepad steps don't emit drag_ended: persist on focus loss too.
	s.focus_exited.connect(func() -> void: _commit_slider(key))
	_rows[key] = r


func _commit_slider(key: String) -> void:
	var r: Dictionary = _rows.get(key, {})
	if r.is_empty() or _settings == null:
		return
	_put(key, (r["slider"] as HSlider).value, true)
	if _settings.has_method(&"has_unsaved_changes") and bool(_settings.call(&"has_unsaved_changes")):
		_settings.call(&"save_now")


func _add_toggle(key: String, label: String, desc: String, on_t: String, off_t: String) -> void:
	var r: Dictionary = ST.toggle_row(_list, label, bool(_val(key, false)),
		func(on: bool) -> void: _put(key, on), desc, on_t, off_t)
	(r["button"] as Button).name = "Toggle_%s" % key
	_rows[key] = r


# ---------------------------------------------------------------------------
# Action metadata
# ---------------------------------------------------------------------------

static func get_action_category(action: StringName) -> String:
	if ACTION_INFO.has(action):
		return String((ACTION_INFO[action] as Array)[0])
	var s := String(action)
	if s.begins_with("vehicle_"):
		return "vehicle"
	if s.begins_with("move_") or s.begins_with("lean_"):
		return "movement"
	if s.begins_with("weapon_"):
		return "weapons"
	if s.begins_with("hack_") or s.begins_with("ability"):
		return "abilities"
	if s.begins_with("fire_") or s.contains("grenade"):
		return "combat"
	return "other"


static func get_action_display_name(action: StringName) -> String:
	if ACTION_INFO.has(action):
		return String((ACTION_INFO[action] as Array)[1])
	var s := String(action)
	if s.begins_with("vehicle_"):
		s = s.trim_prefix("vehicle_")
	return s.capitalize()


func get_visible_actions() -> Array[StringName]:
	var out: Array[StringName] = []
	if _settings == null:
		return out
	var all: Array = _settings.call(&"get_rebindable_actions")
	for a: Variant in all:
		var sa := StringName(a)
		if HIDDEN_ACTIONS.has(sa):
			continue
		out.append(sa)
	return out


# ---------------------------------------------------------------------------
# Binding rows
# ---------------------------------------------------------------------------

func _make_column_header() -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override(&"margin_left", 18)
	m.add_theme_constant_override(&"margin_right", 18)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 14)
	m.add_child(hb)
	var a := ST.make_label("ACTION", ST.FONT_DESC, ST.TEXT_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(a)
	for t: String in SLOT_TITLES:
		var l := ST.make_label(t, ST.FONT_DESC, ST.TEXT_DIM)
		l.custom_minimum_size = Vector2(SLOT_W, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hb.add_child(l)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(60, 0)
	hb.add_child(pad)
	return m


func _build_bind_rows() -> void:
	for c: Node in _bind_box.get_children():
		_bind_box.remove_child(c)
		c.queue_free()
	_bind_rows.clear()
	_bind_order.clear()
	var actions: Array[StringName] = get_visible_actions()
	var by_cat: Dictionary = {}
	for a: StringName in actions:
		var cat: String = get_action_category(a)
		if not by_cat.has(cat):
			by_cat[cat] = []
		(by_cat[cat] as Array).append(a)
	for cat_spec: Array in CATEGORIES:
		var cid: String = cat_spec[0]
		if not by_cat.has(cid):
			continue
		var cl := ST.make_label(String(cat_spec[1]).to_upper(), ST.FONT_DESC, ST.GOLD_BRIGHT)
		cl.name = "Cat_%s" % cid
		var cm := MarginContainer.new()
		cm.add_theme_constant_override(&"margin_top", 12)
		cm.add_theme_constant_override(&"margin_left", 4)
		cm.add_child(cl)
		_bind_box.add_child(cm)
		for a2: Variant in by_cat[cid]:
			_make_bind_row(_bind_box, a2)
	_build_reserved_rows()
	_wire_focus_grid()
	_update_all_rows()


## Read-only rows for reserved actions (no focusable slots, "LOCKED" badge + tooltip).
func _build_reserved_rows() -> void:
	var present: Array = []
	for spec: Array in RESERVED_ACTIONS:
		if InputMap.has_action(StringName(spec[0])):
			present.append(spec)
	if present.is_empty():
		return
	var cl := ST.make_label("RESERVED", ST.FONT_DESC, ST.TEXT_DIM)
	cl.name = "Cat_reserved"
	var cm := MarginContainer.new()
	cm.add_theme_constant_override(&"margin_top", 12)
	cm.add_theme_constant_override(&"margin_left", 4)
	cm.add_child(cl)
	_bind_box.add_child(cm)
	for spec2: Array in present:
		var action: StringName = StringName(spec2[0])
		var tip := "Reserved - %s can't be rebound." % String(spec2[1])
		var panel := PanelContainer.new()
		panel.name = "Locked_%s" % String(action)
		panel.add_theme_stylebox_override(&"panel", ST._sb(ST.BG_ROW, Color(0, 0, 0, 0), 0, 6, 18, 5))
		panel.custom_minimum_size = Vector2(0, 60)
		panel.tooltip_text = tip
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override(&"separation", 14)
		panel.add_child(hb)
		var top := HBoxContainer.new()
		top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_theme_constant_override(&"separation", 14)
		hb.add_child(top)
		var nl := ST.make_label(String(spec2[1]), ST.FONT_LABEL, ST.TEXT_MUTED)
		nl.tooltip_text = tip
		nl.mouse_filter = Control.MOUSE_FILTER_PASS
		top.add_child(nl)
		var badge := ST.make_label("LOCKED", ST.FONT_DESC, ST.GOLD)
		badge.name = "LockedBadge"
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.add_theme_stylebox_override(&"normal", ST._sb(Color(ST.GOLD, 0.10), Color(ST.GOLD, 0.6), 1, 4, 8, 1))
		badge.tooltip_text = tip
		badge.mouse_filter = Control.MOUSE_FILTER_PASS
		top.add_child(badge)
		var slots: Array = _slots(action)
		for i: int in SLOT_COUNT:
			var v := ST.make_label(_ev_text(slots[i]) if slots[i] != null else "—", ST.FONT_LABEL, ST.TEXT_MUTED)
			v.name = "LockedSlot%d" % i
			v.custom_minimum_size = Vector2(SLOT_W, SLOT_H)
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			v.tooltip_text = tip
			v.mouse_filter = Control.MOUSE_FILTER_PASS
			v.focus_mode = Control.FOCUS_NONE
			hb.add_child(v)
		var pad := Control.new()
		pad.custom_minimum_size = Vector2(60, SLOT_H)
		hb.add_child(pad)
		_bind_box.add_child(panel)


## Names of the reserved (locked) rows currently shown. For tests.
func get_locked_actions() -> Array[StringName]:
	var out: Array[StringName] = []
	if _bind_box == null:
		return out
	for c: Node in _bind_box.get_children():
		if String(c.name).begins_with("Locked_"):
			out.append(StringName(String(c.name).trim_prefix("Locked_")))
	return out


func _make_bind_row(parent: Control, action: StringName) -> void:
	var panel := PanelContainer.new()
	panel.name = "Bind_%s" % String(action)
	var sb := ST._sb(ST.BG_ROW, Color(0, 0, 0, 0), 0, 6, 18, 5)
	panel.add_theme_stylebox_override(&"panel", sb)
	panel.custom_minimum_size = Vector2(0, 60)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 14)
	panel.add_child(hb)

	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lv.add_theme_constant_override(&"separation", 0)
	hb.add_child(lv)
	var top := HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 14)
	lv.add_child(top)
	var name_l := ST.make_label(get_action_display_name(action), ST.FONT_LABEL, ST.TEXT)
	name_l.tooltip_text = String(action)
	name_l.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_child(name_l)
	var badge := ST.make_label("CONFLICT", ST.FONT_DESC, ST.DANGER)
	badge.name = "ConflictBadge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_PASS
	var bsb := ST._sb(Color(ST.DANGER, 0.14), ST.DANGER, 1, 4, 8, 1)
	badge.add_theme_stylebox_override(&"normal", bsb)
	badge.visible = false
	top.add_child(badge)
	var warn := ST.make_label("", ST.FONT_DESC, ST.DANGER)
	warn.name = "Warning"
	warn.visible = false
	lv.add_child(warn)

	var slots: Array = []
	for i: int in SLOT_COUNT:
		var b := Button.new()
		b.name = "Slot%d" % i
		b.custom_minimum_size = Vector2(SLOT_W, SLOT_H)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.focus_mode = Control.FOCUS_ALL
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.tooltip_text = "%s - %s slot. Click to rebind, right-click to clear." % [get_action_display_name(action), String(SLOT_TITLES[i]).capitalize()]
		b.pressed.connect(_on_slot_pressed.bind(action, i))
		b.gui_input.connect(_on_slot_gui_input.bind(action, i))
		b.focus_entered.connect(func() -> void: sb.bg_color = ST.BG_ROW_HOVER)
		b.focus_exited.connect(func() -> void: sb.bg_color = ST.BG_ROW)
		ST.wire_sounds(b)
		hb.add_child(b)
		slots.append(b)

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(60, SLOT_H)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(holder)
	var rb := Button.new()
	rb.name = "ResetRow"
	rb.text = "↺"
	rb.tooltip_text = "Reset %s to default" % get_action_display_name(action)
	rb.set_anchors_preset(Control.PRESET_FULL_RECT)
	rb.focus_mode = Control.FOCUS_ALL
	rb.visible = false
	rb.pressed.connect(_reset_action.bind(action))
	ST.wire_sounds(rb)
	holder.add_child(rb)

	panel.mouse_entered.connect(func() -> void: sb.bg_color = ST.BG_ROW_HOVER)
	panel.mouse_exited.connect(func() -> void: sb.bg_color = ST.BG_ROW)
	parent.add_child(panel)
	_bind_rows[action] = {"row": panel, "style": sb, "name": name_l, "badge": badge, "warn": warn,
		"slots": slots, "reset": rb}
	_bind_order.append(action)


func _wire_focus_grid() -> void:
	var n: int = _bind_order.size()
	for idx: int in n:
		var r: Dictionary = _bind_rows[_bind_order[idx]]
		var slots: Array = r["slots"]
		for i: int in SLOT_COUNT:
			var b: Button = slots[i]
			if idx > 0:
				b.focus_neighbor_top = b.get_path_to(((_bind_rows[_bind_order[idx - 1]] as Dictionary)["slots"] as Array)[i])
			if idx < n - 1:
				b.focus_neighbor_bottom = b.get_path_to(((_bind_rows[_bind_order[idx + 1]] as Dictionary)["slots"] as Array)[i])
			elif _reset_all_btn != null:
				b.focus_neighbor_bottom = b.get_path_to(_reset_all_btn)
		var rb: Button = r["reset"]
		rb.focus_neighbor_left = rb.get_path_to(slots[SLOT_COUNT - 1])
		if idx > 0:
			rb.focus_neighbor_top = rb.get_path_to(((_bind_rows[_bind_order[idx - 1]] as Dictionary)["slots"] as Array)[SLOT_COUNT - 1])
		if idx < n - 1:
			rb.focus_neighbor_bottom = rb.get_path_to(((_bind_rows[_bind_order[idx + 1]] as Dictionary)["slots"] as Array)[SLOT_COUNT - 1])
	if n > 0 and _reset_all_btn != null:
		_reset_all_btn.focus_neighbor_top = _reset_all_btn.get_path_to(((_bind_rows[_bind_order[n - 1]] as Dictionary)["slots"] as Array)[0])


func _slots(action: StringName) -> Array:
	if _settings == null:
		return [null, null, null]
	return _settings.call(&"get_binding_slots", action)


func _default_slots(action: StringName) -> Array:
	if _settings == null:
		return [null, null, null]
	return _settings.call(&"get_default_binding_slots", action)


func _ev_text(ev: Variant) -> String:
	if ev == null or _settings == null:
		return "Unbound"
	return String(_settings.call(&"event_to_text", ev))


func _events_match(a: Variant, b: Variant) -> bool:
	if a == null or b == null or _settings == null:
		return false
	return bool(_settings.call(&"events_match", a, b))


func _slots_equal(a: Array, b: Array) -> bool:
	for i: int in SLOT_COUNT:
		var x: Variant = a[i] if i < a.size() else null
		var y: Variant = b[i] if i < b.size() else null
		if x == null and y == null:
			continue
		if not _events_match(x, y):
			return false
	return true


func _conflicts(action: StringName, ev: Variant) -> Array:
	if ev == null or _settings == null:
		return []
	return _settings.call(&"find_conflicts", action, ev)


## Conflicts worth a red badge. Only explicitly whitelisted default aliases (DEFAULT_ALIASES,
## e.g. gadget_1/throw_grenade on G) are exempt, and only while BOTH still use the shared
## default input; any other overlap (even between two shipped defaults) is flagged.
func _badge_conflicts(action: StringName, ev: Variant) -> Array:
	var out: Array = []
	for c: Variant in _conflicts(action, ev):
		if is_default_alias(action, StringName(c)) and _default_has(action, ev) and _default_has(StringName(c), ev):
			continue
		out.append(c)
	return out


## Groups of actions that intentionally share default inputs.
const DEFAULT_ALIASES: Array = [
	# E / Pad D-Down: one contextual "use" input (enter/exit vehicle shares it on the pad only).
	[&"interact", &"revive", &"vehicle_enter_exit"],
	[&"gadget_1", &"throw_grenade"],   # G / Pad LB: legacy fallback of gadget 1
	[&"gadget_2", &"toggle_grenade"],  # X / Pad D-Left: legacy fallback of gadget 2
]


static func is_default_alias(a: StringName, b: StringName) -> bool:
	for g: Array in DEFAULT_ALIASES:
		if g.has(a) and g.has(b):
			return true
	return false


func _default_has(action: StringName, ev: Variant) -> bool:
	for d: Variant in _default_slots(action):
		if d != null and _events_match(d, ev):
			return true
	return false


func _names(actions: Array) -> String:
	var parts: PackedStringArray = []
	for a: Variant in actions:
		parts.append(get_action_display_name(StringName(a)))
	return ", ".join(parts)


## Names for a conflict list where actions that share `ev` with an earlier listed action
## in the shipped defaults (aliases such as interact/revive) are collapsed into a
## "(+ X, shared by default)" suffix instead of being listed as separate conflicts.
func _conflict_names(conf: Array, ev: Variant) -> String:
	var main: Array = []
	var aliases: Array = []
	for c: Variant in conf:
		var is_alias := false
		if _default_has(StringName(c), ev):
			for m: Variant in main:
				if is_default_alias(StringName(m), StringName(c)) and _default_has(StringName(m), ev):
					is_alias = true
					break
		if is_alias:
			aliases.append(c)
		else:
			main.append(c)
	var s := _names(main)
	if not aliases.is_empty():
		s += " (+ %s, shared by default)" % _names(aliases)
	return s


func _update_all_rows() -> void:
	for a: StringName in _bind_order:
		_update_row(a)


func _update_row(action: StringName) -> void:
	var r: Dictionary = _bind_rows.get(action, {})
	if r.is_empty():
		return
	var slots: Array = _slots(action)
	var all_conf: Array = []
	for i: int in SLOT_COUNT:
		var b: Button = (r["slots"] as Array)[i]
		var ev: Variant = slots[i] if i < slots.size() else null
		if _capturing and _cap_action == action and _cap_slot == i:
			b.text = "Press a button…" if i == SLOT_GAMEPAD else "Press a key…"
			_set_btn_color(b, ST.GOLD_BRIGHT)
			continue
		b.text = _ev_text(ev)
		var conf: Array = _badge_conflicts(action, ev)
		for c: Variant in conf:
			if not all_conf.has(c):
				all_conf.append(c)
		if not conf.is_empty():
			_set_btn_color(b, ST.DANGER)
		elif ev == null:
			_set_btn_color(b, ST.TEXT_DIM)
		else:
			_set_btn_color(b, ST.TEXT)
	var badge: Label = r["badge"]
	badge.visible = not all_conf.is_empty()
	badge.tooltip_text = "Shares an input with: %s" % _names(all_conf) if not all_conf.is_empty() else ""
	(r["reset"] as Button).visible = not _slots_equal(slots, _default_slots(action))


func _set_btn_color(b: Button, c: Color) -> void:
	b.add_theme_color_override(&"font_color", c)
	b.add_theme_color_override(&"font_focus_color", c)
	b.add_theme_color_override(&"font_hover_color", c if c != ST.TEXT else ST.GOLD_BRIGHT)


func _set_warning(action: StringName, text: String) -> void:
	var r: Dictionary = _bind_rows.get(action, {})
	if r.is_empty():
		return
	var w: Label = r["warn"]
	w.text = text
	w.visible = not text.is_empty()


func _clear_warnings() -> void:
	for a: StringName in _bind_order:
		_set_warning(a, "")


func _on_bindings_changed(_action: Variant = null) -> void:
	if _rows_refresh_queued:
		return
	_rows_refresh_queued = true
	call_deferred(&"_flush_rows")


func _flush_rows() -> void:
	_rows_refresh_queued = false
	if is_inside_tree():
		_update_all_rows()


func get_slot_button(action: StringName, slot: int) -> Button:
	var r: Dictionary = _bind_rows.get(action, {})
	if r.is_empty() or slot < 0 or slot >= SLOT_COUNT:
		return null
	return (r["slots"] as Array)[slot]


func get_bind_order() -> Array[StringName]:
	return _bind_order.duplicate()


func get_bind_row(action: StringName) -> Dictionary:
	return _bind_rows.get(action, {})


func get_row(key: String) -> Dictionary:
	return _rows.get(key, {})


# ---------------------------------------------------------------------------
# Capture
# ---------------------------------------------------------------------------

func _on_slot_pressed(action: StringName, slot: int) -> void:
	start_capture(action, slot)


func _on_slot_gui_input(event: InputEvent, action: StringName, slot: int) -> void:
	if _capturing or is_conflict_dialog_open():
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			clear_slot(action, slot)


func start_capture(action: StringName, slot: int, arm_ms: int = ARM_MS) -> void:
	if _capturing:
		cancel_capture()
	if not _bind_rows.has(action) or slot < 0 or slot >= SLOT_COUNT:
		return
	_clear_warnings()
	_capturing = true
	_cap_action = action
	_cap_slot = slot
	_cap_armed_at = Time.get_ticks_msec() + maxi(0, arm_ms)
	_update_row(action)
	var msg: String
	if slot == SLOT_GAMEPAD:
		msg = "%s: press a gamepad button or trigger…   Esc / Start cancel · Delete clear · right-click clears" % get_action_display_name(action)
	else:
		msg = "%s: press a key or mouse button…   Esc cancel · Backspace/Delete clear · right-click clears" % get_action_display_name(action)
	_status(msg, ST.GOLD_BRIGHT, 60.0)


func cancel_capture() -> void:
	if not _capturing:
		return
	var a: StringName = _cap_action
	var s: int = _cap_slot
	_end_capture()
	_update_row(a)
	_status("Rebind cancelled", ST.TEXT_MUTED, 1.5)
	_focus_slot(a, s)


func _end_capture() -> void:
	_capturing = false
	_cap_action = &""
	_cap_slot = -1


func is_capturing() -> bool:
	return _capturing or is_conflict_dialog_open()


func is_capture_active() -> bool:
	return _capturing


func handle_back() -> bool:
	if is_conflict_dialog_open():
		_cancel_dialog()
		return true
	if _capturing:
		cancel_capture()
		return true
	return false


func _input(event: InputEvent) -> void:
	if not is_inside_tree():
		return
	if is_conflict_dialog_open():
		if handle_dialog_event(event):
			get_viewport().set_input_as_handled()
		return
	if not _capturing:
		if _swallow != null and _is_release_of(event, _swallow):
			_swallow = null
			get_viewport().set_input_as_handled()
		return
	if handle_capture_event(event):
		get_viewport().set_input_as_handled()


func _is_cancel_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var k: InputEventKey = event
		return k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.physical_keycode == KEY_ESCAPE)
	if event is InputEventJoypadButton:
		var j: InputEventJoypadButton = event
		return j.pressed and j.button_index == JOY_BUTTON_B
	return false


func _is_release_of(event: InputEvent, ev: InputEvent) -> bool:
	if event.is_pressed():
		return false
	if event is InputEventKey and ev is InputEventKey:
		return _key_code(event) == _key_code(ev)
	if event is InputEventMouseButton and ev is InputEventMouseButton:
		return (event as InputEventMouseButton).button_index == (ev as InputEventMouseButton).button_index
	if event is InputEventJoypadButton and ev is InputEventJoypadButton:
		return (event as InputEventJoypadButton).button_index == (ev as InputEventJoypadButton).button_index
	return false


static func _key_code(k: InputEventKey) -> int:
	return int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode)


func _armed() -> bool:
	return Time.get_ticks_msec() >= _cap_armed_at


## Feeds one event to capture mode. Returns true if the event was consumed (always true
## while capturing, except mouse motion). Public so tests / other hosts can drive it.
func handle_capture_event(event: InputEvent) -> bool:
	if not _capturing:
		return false
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		return false
	var gp_slot: bool = _cap_slot == SLOT_GAMEPAD
	if event is InputEventKey:
		var k: InputEventKey = event
		if not k.pressed or k.echo:
			return true
		var code: int = _key_code(k)
		if code == KEY_ESCAPE or k.keycode == KEY_ESCAPE:
			cancel_capture()
			return true
		if code == KEY_BACKSPACE or code == KEY_DELETE:
			clear_slot(_cap_action, _cap_slot)
			return true
		if not _armed():
			return true
		if gp_slot:
			_status("The gamepad slot only accepts gamepad buttons. Esc to cancel.", ST.DANGER, 3.0)
			return true
		_accept(k)
		return true
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if not mb.pressed or not _armed():
			return true
		if gp_slot:
			_status("The gamepad slot only accepts gamepad buttons. Esc to cancel.", ST.DANGER, 3.0)
			return true
		_accept(mb)
		return true
	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event
		if not jb.pressed:
			return true
		if not gp_slot:
			if jb.button_index == JOY_BUTTON_B:
				cancel_capture()
			return true
		if jb.button_index == JOY_BUTTON_START:
			cancel_capture()
			return true
		if not _armed():
			return true
		_accept(jb)
		return true
	if event is InputEventJoypadMotion:
		var jm: InputEventJoypadMotion = event
		if not gp_slot or absf(jm.axis_value) < AXIS_THRESHOLD or not _armed():
			return true
		_accept(jm)
		return true
	return true


func _normalize(ev: InputEvent) -> InputEvent:
	if _settings != null and _settings.has_method(&"normalize_event"):
		return _settings.call(&"normalize_event", ev)
	return ev.duplicate()


func _accept(raw: InputEvent) -> void:
	var action: StringName = _cap_action
	var slot: int = _cap_slot
	_end_capture()
	var ev: InputEvent = _normalize(raw)
	if raw is InputEventKey or raw is InputEventMouseButton or raw is InputEventJoypadButton:
		_swallow = ev
	var cur: Variant = _slots(action)[slot]
	if cur != null and _events_match(cur, ev):
		_update_row(action)
		_status("%s is already bound to %s" % [get_action_display_name(action), _ev_text(ev)], ST.TEXT_MUTED, 2.0)
		_focus_slot(action, slot)
		return
	var conf: Array = _badge_conflicts(action, ev)  # ignores this action's own default aliases
	if conf.is_empty():
		_commit(action, slot, ev, false)
		return
	_update_row(action)
	_set_warning(action, "%s is already used by %s" % [_ev_text(ev), _conflict_names(conf, ev)])
	_open_conflict_dialog(action, slot, ev, conf)


func _commit(action: StringName, slot: int, ev: InputEvent, steal: bool) -> void:
	if _settings != null:
		_settings.call(&"set_binding_slot", action, slot, ev, steal)
	_clear_warnings()
	_update_all_rows()
	if ev == null:
		_status("%s: %s slot cleared" % [get_action_display_name(action), String(SLOT_TITLES[slot]).capitalize()], ST.OK)
	else:
		_status("%s bound to %s" % [get_action_display_name(action), _ev_text(ev)], ST.OK)
	_focus_slot(action, slot)


func clear_slot(action: StringName, slot: int) -> void:
	if _capturing:
		_end_capture()
	_commit(action, slot, null, false)


## Binds `ev` to (action, slot) and gives `other` (one action or an Array of actions,
## e.g. default aliases such as interact + revive) the input `action` had in that slot.
func swap_binding(action: StringName, slot: int, ev: InputEvent, other: Variant) -> void:
	var others: Array = []
	if other is Array:
		others = (other as Array).duplicate()
	else:
		others = [StringName(other)]
	var old: Variant = _slots(action)[slot]
	var targets: Array = []  # [action, slot_index]
	for o: Variant in others:
		var oslots: Array = _slots(StringName(o))
		for i: int in oslots.size():
			if oslots[i] != null and _events_match(oslots[i], ev):
				targets.append([StringName(o), i])
				break
	if _settings != null:
		_settings.call(&"set_binding_slot", action, slot, ev, true)
		if old != null:
			for t: Array in targets:
				_settings.call(&"set_binding_slot", t[0], t[1], old, false)
	_clear_warnings()
	_update_all_rows()
	_status("Swapped: %s = %s, %s = %s" % [get_action_display_name(action), _ev_text(ev),
		_names(others), _ev_text(old)], ST.OK)
	_focus_slot(action, slot)


func _focus_slot(action: StringName, slot: int) -> void:
	var b: Button = get_slot_button(action, slot)
	if b != null and b.is_visible_in_tree():
		b.grab_focus.call_deferred()


func _status(text: String, col: Color, secs: float = 2.5) -> void:
	if _menu != null and _menu.has_method(&"show_status"):
		_menu.call(&"show_status", text, col, secs)


# ---------------------------------------------------------------------------
# Conflict dialog (Replace / Swap / Keep Both / Cancel)
# ---------------------------------------------------------------------------

func is_conflict_dialog_open() -> bool:
	return is_instance_valid(_dialog) and not _dialog.is_queued_for_deletion()


func _open_conflict_dialog(action: StringName, slot: int, ev: InputEvent, conf: Array) -> void:
	_close_dialog()
	var host: Control = _menu if _menu != null else self
	_dialog = Control.new()
	_dialog.name = "RebindConflictDialog"
	_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(_dialog)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(center)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(&"panel", ST._sb(ST.BG_PANEL, ST.DANGER, 2, 10, 40, 30))
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 22)
	p.add_child(vb)
	var title := ST.make_label("INPUT ALREADY IN USE", ST.FONT_HEADER, ST.DANGER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var l := ST.make_label("%s is already bound to %s. Rebind it to %s anyway?" % [_ev_text(ev), _conflict_names(conf, ev),
		get_action_display_name(action)], ST.FONT_LABEL, ST.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(900, 0)
	vb.add_child(l)
	var old: Variant = _slots(action)[slot]
	var can_swap: bool = not conf.is_empty() and old != null
	var detail := "Replace removes it from %s." % _conflict_names(conf, ev)
	if can_swap:
		detail += "  Swap gives %s your old input (%s)." % [_conflict_names(conf, ev), _ev_text(old)]
	detail += "  Keep Both leaves the input on both actions."
	var d := ST.make_label(detail, ST.FONT_DESC, ST.TEXT_MUTED)
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(900, 0)
	vb.add_child(d)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override(&"separation", 20)
	vb.add_child(hb)
	var replace := _dialog_button(hb, "ConflictReplace", "Replace", ST.DANGER)
	replace.pressed.connect(func() -> void:
		_close_dialog()
		_commit(action, slot, ev, true))
	if can_swap:
		var other: Array = conf.duplicate()
		var swap := _dialog_button(hb, "ConflictSwap", "Swap", ST.GOLD_BRIGHT)
		swap.pressed.connect(func() -> void:
			_close_dialog()
			swap_binding(action, slot, ev, other))
	var both := _dialog_button(hb, "ConflictKeepBoth", "Keep Both", ST.TEXT)
	both.pressed.connect(func() -> void:
		_close_dialog()
		_commit(action, slot, ev, false))
	var cancel := _dialog_button(hb, "ConflictCancel", "Cancel", ST.TEXT_MUTED)
	cancel.pressed.connect(_cancel_dialog)
	_dialog.set_meta(&"action", action)
	_dialog.set_meta(&"slot", slot)
	_trap_dialog_focus(hb)
	replace.grab_focus.call_deferred()


# --- Focus trap: focus can never leave the dialog buttons while it is open. ---

func _dialog_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if not is_conflict_dialog_open():
		return out
	for n: Node in _dialog.find_children("Conflict*", "Button", true, false):
		out.append(n as Button)
	return out


func _trap_dialog_focus(hb: Control) -> void:
	var btns: Array[Button] = []
	for c: Node in hb.get_children():
		if c is Button:
			btns.append(c as Button)
	var n := btns.size()
	for i: int in n:
		var b := btns[i]
		var nxt := b.get_path_to(btns[(i + 1) % n])
		var prv := b.get_path_to(btns[(i - 1 + n) % n])
		b.focus_neighbor_right = nxt
		b.focus_neighbor_left = prv
		b.focus_neighbor_bottom = nxt
		b.focus_neighbor_top = prv
		b.focus_next = nxt
		b.focus_previous = prv
	var vp := get_viewport()
	if vp != null and not vp.gui_focus_changed.is_connected(_on_gui_focus_changed):
		vp.gui_focus_changed.connect(_on_gui_focus_changed)


func _on_gui_focus_changed(node: Control) -> void:
	if not is_conflict_dialog_open():
		return
	if node != null and _dialog.is_ancestor_of(node):
		return
	var btns := _dialog_buttons()
	if not btns.is_empty():
		btns[0].grab_focus.call_deferred()


## Index of the focused dialog button, or -1.
func get_dialog_focus_index() -> int:
	var btns := _dialog_buttons()
	var f: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return btns.find(f) if f != null else -1


func get_dialog_focus_name() -> String:
	var f: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	return String(f.name) if f != null else ""


func _move_dialog_focus(step: int) -> void:
	var btns := _dialog_buttons()
	if btns.is_empty():
		return
	var i := get_dialog_focus_index()
	i = 0 if i < 0 else (i + step + btns.size()) % btns.size()
	btns[i].grab_focus()


## Handles keyboard/gamepad input while the conflict dialog is open: Esc/B cancel,
## arrows/Tab/D-pad cycle (wrapping) among the dialog buttons, Enter/A presses the
## focused one. Every non-mouse event is consumed so nothing behind the dim reacts.
## Returns true if consumed.
func handle_dialog_event(event: InputEvent) -> bool:
	if not is_conflict_dialog_open():
		return false
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return false  # the full-rect dim (MOUSE_FILTER_STOP) already blocks clicks behind it
	if _is_cancel_event(event):
		_cancel_dialog()
		return true
	if event.is_action_pressed(&"ui_focus_prev", true) or event.is_action_pressed(&"ui_left", true) \
			or event.is_action_pressed(&"ui_up", true):
		_move_dialog_focus(-1)
		return true
	if event.is_action_pressed(&"ui_focus_next", true) or event.is_action_pressed(&"ui_right", true) \
			or event.is_action_pressed(&"ui_down", true):
		_move_dialog_focus(1)
		return true
	if event.is_action_pressed(&"ui_accept", false):
		var btns := _dialog_buttons()
		var i := get_dialog_focus_index()
		if i < 0:
			_move_dialog_focus(1)
		else:
			btns[i].pressed.emit()
		return true
	return true


func _dialog_button(parent: Control, n: String, text: String, col: Color) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.custom_minimum_size = Vector2(220, 58)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_color_override(&"font_color", col)
	ST.wire_sounds(b)
	parent.add_child(b)
	return b


## Presses a dialog button by name ("Replace", "Swap", "KeepBoth", "Cancel"). For tests.
func press_conflict_choice(choice: String) -> bool:
	if not is_conflict_dialog_open():
		return false
	var b: Button = _dialog.find_child("Conflict%s" % choice, true, false) as Button
	if b == null:
		return false
	b.pressed.emit()
	return true


func _cancel_dialog() -> void:
	var a: StringName = _dialog.get_meta(&"action", &"") if is_conflict_dialog_open() else &""
	var s: int = int(_dialog.get_meta(&"slot", 0)) if is_conflict_dialog_open() else 0
	_close_dialog()
	_clear_warnings()
	_update_all_rows()
	_status("Rebind cancelled", ST.TEXT_MUTED, 1.5)
	if a != &"":
		_focus_slot(a, s)


func _close_dialog() -> void:
	if is_instance_valid(_dialog):
		_dialog.queue_free()
	_dialog = null


# ---------------------------------------------------------------------------
# Resets
# ---------------------------------------------------------------------------

func _reset_action(action: StringName) -> void:
	if _capturing:
		_end_capture()
	if _settings != null:
		_settings.call(&"reset_bindings", action)
	_clear_warnings()
	_update_all_rows()
	_status("%s reset to default" % get_action_display_name(action), ST.OK)
	_focus_slot(action, SLOT_COUNT - 1)


func _on_reset_all_pressed() -> void:
	if _menu != null and _menu.has_method(&"confirm"):
		_menu.call(&"confirm", "Reset ALL key, mouse and gamepad bindings to their defaults?", "Reset All", reset_all_bindings)
	else:
		reset_all_bindings()


func reset_all_bindings() -> void:
	cancel_capture()
	_close_dialog()
	if _settings != null:
		_settings.call(&"reset_bindings")
	_clear_warnings()
	_update_all_rows()
	_status("All bindings reset to defaults", ST.OK)


# ---------------------------------------------------------------------------
# Tab contract
# ---------------------------------------------------------------------------

func refresh() -> void:
	for key: String in ["sens", "ads_sens", "gamepad_sens", "stick_deadzone"]:
		var r: Dictionary = _rows.get(key, {})
		if not r.is_empty():
			ST.set_slider_silent(r["slider"], float(_val(key, 1.0)))
	for key2: String in ["invert_y", "toggle_ads", "toggle_crouch"]:
		var r2: Dictionary = _rows.get(key2, {})
		if not r2.is_empty():
			ST.set_toggle_silent(r2["button"], bool(_val(key2, false)))
	if _bind_box != null:
		var now: Array[StringName] = get_visible_actions()
		if now != _bind_order_sorted_like(now):
			_build_bind_rows()
		else:
			_update_all_rows()


## Returns _bind_order if it contains exactly the same actions as `now`, else [] (forces rebuild).
func _bind_order_sorted_like(now: Array[StringName]) -> Array[StringName]:
	if now.size() != _bind_order.size():
		return []
	for a: StringName in now:
		if not _bind_order.has(a):
			return []
	return now


func reset_to_defaults() -> void:
	cancel_capture()
	_close_dialog()
	if _settings != null:
		_settings.call(&"reset_section", "controls")  # sliders/toggles AND bindings
	refresh()


func first_focus() -> Control:
	return _first


func on_tab_hidden() -> void:
	cancel_capture()
	if is_conflict_dialog_open():
		_cancel_dialog()
	for key: String in ["sens", "ads_sens", "gamepad_sens", "stick_deadzone"]:
		if _settings != null and _rows.has(key):
			_put(key, ((_rows[key] as Dictionary)["slider"] as HSlider).value, true)


func on_menu_closing() -> void:
	on_tab_hidden()
