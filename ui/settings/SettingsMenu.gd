extends Control
## BOILER DOWN settings menu shell. Owner: Settings team.
## Opened via `Settings.open_menu(parent)`. Hosts one tab script per category
## (ui/settings/tabs/*Tab.gd). Never pauses the tree (safe in LAN matches).
##
## Tab script contract (all methods optional except setup):
##   func setup(settings: Node, menu: Control) -> void   # build UI here
##   func refresh() -> void                              # re-read every widget from Settings
##   func reset_to_defaults() -> void                    # default: Settings.reset_section(section)
##   func handle_back() -> bool                          # true = consumed Esc (e.g. cancel key capture)
##   func first_focus() -> Control                       # control to focus when tab opens
##   func on_menu_closing() -> void                      # e.g. revert unconfirmed display change
##   func on_tab_shown() / on_tab_hidden()

signal closed()
signal tab_changed(tab_id: StringName)

const ST := preload("res://ui/settings/SettingsTheme.gd")

const TABS: Array = [
	[&"audio", "AUDIO", "res://ui/settings/tabs/AudioTab.gd", "audio"],
	[&"video", "VIDEO", "res://ui/settings/tabs/VideoTab.gd", "video"],
	[&"controls", "CONTROLS", "res://ui/settings/tabs/ControlsTab.gd", "controls"],
	[&"gameplay", "GAMEPLAY", "res://ui/settings/tabs/GameplayTab.gd", "gameplay"],
	[&"accessibility", "ACCESSIBILITY", "res://ui/settings/tabs/AccessibilityTab.gd", "accessibility"],
	[&"network", "NETWORK", "res://ui/settings/tabs/NetworkTab.gd", "network"],
]

var _settings: Node = null
var _scrim: ColorRect = null
var _panel: PanelContainer = null
var _tab_bar: HBoxContainer = null
var _content: Control = null
var _status: Label = null
var _reset_btn: Button = null
var _close_btn: Button = null
var _tab_buttons: Dictionary = {}   # id -> Button
var _tab_nodes: Dictionary = {}     # id -> Control
var _tab_sections: Dictionary = {}  # id -> section String
var _current: StringName = &""
var _confirm_layer: Control = null
var _closing: bool = false
var _status_tween: Tween = null
static var _last_tab: StringName = &"audio"


func _init() -> void:
	name = "SettingsMenu"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	focus_mode = Control.FOCUS_NONE


func _ready() -> void:
	_settings = get_node_or_null(^"/root/Settings")
	theme = ST.build_theme()
	_build()
	var start: StringName = _last_tab if _tab_nodes.has(_last_tab) else &"audio"
	open_tab(start)
	get_viewport().size_changed.connect(_layout)
	_layout()
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.12)


func _build() -> void:
	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.color = ST.BG_SCRIM
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_scrim)

	_panel = PanelContainer.new()
	_panel.name = "Panel"
	var psb := ST._sb(ST.BG_PANEL, Color(0.81, 0.66, 0.32, 0.55), 2, 10, 40, 30)
	psb.shadow_color = Color(0, 0, 0, 0.55)
	psb.shadow_size = 30
	_panel.add_theme_stylebox_override(&"panel", psb)
	add_child(_panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 16)
	_panel.add_child(root)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 24)
	root.add_child(header)
	var title := ST.make_label("SETTINGS", ST.FONT_TITLE, ST.TEXT)
	header.add_child(title)
	var accent := ColorRect.new()
	accent.color = ST.GOLD
	accent.custom_minimum_size = Vector2(6, 40)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(accent)
	var sub := ST.make_label("BOILER DOWN", ST.FONT_HEADER, ST.GOLD)
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(sub)
	var hspacer := Control.new()
	hspacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(hspacer)
	var hint := ST.make_label("Q / E or Ctrl+Tab: switch tab     Esc: back", ST.FONT_DESC, ST.TEXT_MUTED)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(hint)

	# Tab bar
	_tab_bar = HBoxContainer.new()
	_tab_bar.name = "TabBar"
	_tab_bar.add_theme_constant_override(&"separation", 6)
	root.add_child(_tab_bar)
	var group := ButtonGroup.new()
	for t: Array in TABS:
		var b := Button.new()
		b.name = "Tab_%s" % String(t[0])
		b.text = String(t[1])
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(250, 62)
		b.add_theme_font_size_override(&"font_size", ST.FONT_TAB)
		var tn := ST._sb(Color(1, 1, 1, 0.03), Color(0, 0, 0, 0), 0, 6, 18, 10)
		var th := ST._sb(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 6, 18, 10)
		var tp := ST._sb(Color(0.81, 0.66, 0.32, 0.20), ST.GOLD, 0, 6, 18, 10)
		tp.border_width_bottom = 4
		b.add_theme_stylebox_override(&"normal", tn)
		b.add_theme_stylebox_override(&"hover", th)
		b.add_theme_stylebox_override(&"pressed", tp)
		b.add_theme_stylebox_override(&"hover_pressed", tp)
		b.add_theme_color_override(&"font_pressed_color", ST.GOLD_BRIGHT)
		b.add_theme_color_override(&"font_hover_pressed_color", ST.GOLD_BRIGHT)
		b.add_theme_color_override(&"font_color", ST.TEXT_MUTED)
		var id: StringName = t[0]
		b.pressed.connect(func() -> void: open_tab(id))
		ST.wire_sounds(b)
		_tab_bar.add_child(b)
		_tab_buttons[id] = b

	var line := ColorRect.new()
	line.color = ST.HAIRLINE
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(line)

	# Content
	_content = Control.new()
	_content.name = "Content"
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.clip_contents = true
	root.add_child(_content)
	for t2: Array in TABS:
		_tab_sections[t2[0]] = String(t2[3])
		var node: Control = _make_tab(t2)
		node.name = "%sTab" % String(t2[1]).capitalize().replace(" ", "")
		node.visible = false
		node.set_anchors_preset(Control.PRESET_FULL_RECT)
		_content.add_child(node)
		_tab_nodes[t2[0]] = node
		if node.has_method(&"setup"):
			node.call(&"setup", _settings, self)

	# Footer
	var line2 := ColorRect.new()
	line2.color = ST.HAIRLINE
	line2.custom_minimum_size = Vector2(0, 2)
	line2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(line2)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override(&"separation", 16)
	root.add_child(footer)
	_reset_btn = Button.new()
	_reset_btn.name = "ResetTabButton"
	_reset_btn.text = "Reset Tab to Defaults"
	_reset_btn.custom_minimum_size = Vector2(340, 56)
	_reset_btn.pressed.connect(_on_reset_pressed)
	ST.wire_sounds(_reset_btn)
	footer.add_child(_reset_btn)
	_status = ST.make_label("", ST.FONT_DESC, ST.OK)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(_status)
	var saved_hint := ST.make_label("Changes save automatically", ST.FONT_DESC, ST.TEXT_DIM)
	saved_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(saved_hint)
	_close_btn = Button.new()
	_close_btn.name = "CloseButton"
	_close_btn.text = "Back  [Esc]"
	_close_btn.custom_minimum_size = Vector2(240, 56)
	_close_btn.pressed.connect(close)
	ST.wire_sounds(_close_btn)
	footer.add_child(_close_btn)


func _make_tab(t: Array) -> Control:
	var path: String = String(t[2])
	if ResourceLoader.exists(path):
		var scr: Script = load(path) as Script
		if scr != null and scr.can_instantiate():
			var inst: Variant = scr.new()
			if inst is Control:
				return inst
			if inst is Node:
				(inst as Node).free()
	var ph := Control.new()
	var body: Dictionary = ST.make_tab_body(ph)
	var l := ST.make_label("%s settings are unavailable (missing %s)." % [String(t[1]), path], ST.FONT_LABEL, ST.TEXT_MUTED)
	(body["list"] as VBoxContainer).add_child(l)
	return ph


func _layout() -> void:
	if _panel == null:
		return
	var vp: Vector2 = get_viewport_rect().size
	var w: float = minf(2080.0, vp.x * 0.92)
	var h: float = minf(1260.0, vp.y * 0.90)
	_panel.custom_minimum_size = Vector2(w, h)
	_panel.size = Vector2(w, h)
	_panel.position = ((vp - Vector2(w, h)) * 0.5).floor()
	# Tab buttons share the width.
	var n: int = maxi(1, _tab_buttons.size())
	var bw: float = floorf((w - 80.0 - 6.0 * (n - 1)) / n)
	for b: Variant in _tab_buttons.values():
		(b as Button).custom_minimum_size.x = bw


# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------

func get_tab_ids() -> Array:
	var out: Array = []
	for t: Array in TABS:
		out.append(t[0])
	return out


func get_current_tab() -> StringName:
	return _current


func get_tab_node(id: StringName) -> Control:
	return _tab_nodes.get(id)


func open_tab(id: StringName) -> void:
	if not _tab_nodes.has(id):
		return
	if _current == id and (_tab_nodes[id] as Control).visible:
		return
	if _current != &"" and _tab_nodes.has(_current):
		var old: Control = _tab_nodes[_current]
		old.visible = false
		if old.has_method(&"on_tab_hidden"):
			old.call(&"on_tab_hidden")
	# A status toast belongs to the tab that raised it.
	if _status != null:
		if _status_tween != null and _status_tween.is_valid():
			_status_tween.kill()
		_status.text = ""
	_current = id
	_last_tab = id
	var node: Control = _tab_nodes[id]
	node.visible = true
	if node.has_method(&"refresh"):
		node.call(&"refresh")
	if node.has_method(&"on_tab_shown"):
		node.call(&"on_tab_shown")
	# set_pressed_no_signal does not release other ButtonGroup members.
	for k: Variant in _tab_buttons.keys():
		var tb: Button = _tab_buttons[k]
		if tb != null:
			tb.set_pressed_no_signal(StringName(k) == id)
	_reset_btn.text = "Reset %s to Defaults" % String(_tab_title(id)).capitalize()
	tab_changed.emit(id)
	call_deferred(&"focus_first")


func focus_first() -> void:
	if not is_inside_tree():
		return
	var node: Control = _tab_nodes.get(_current)
	var target: Control = null
	if node != null and node.has_method(&"first_focus"):
		target = node.call(&"first_focus")
	if target == null:
		target = _tab_buttons.get(_current)
	if target != null and target.is_visible_in_tree():
		target.grab_focus()


func cycle_tab(dir: int) -> void:
	var ids: Array = get_tab_ids()
	var i: int = ids.find(_current)
	i = wrapi(i + dir, 0, ids.size())
	open_tab(ids[i])
	ST.play_ui(self, &"ui_hover")


func show_status(text: String, col: Color = ST.OK, seconds: float = 2.5) -> void:
	if _status == null:
		return
	_status.text = text
	_status.add_theme_color_override(&"font_color", col)
	_status.modulate.a = 1.0
	if _status_tween != null and _status_tween.is_valid():
		_status_tween.kill()
	_status_tween = create_tween()
	_status_tween.tween_interval(seconds)
	_status_tween.tween_property(_status, "modulate:a", 0.0, 0.4)


## Shows a modal yes/no inside the menu. on_confirm() runs if accepted.
func confirm(text: String, confirm_text: String, on_confirm: Callable, danger: bool = true) -> void:
	_close_confirm()
	_confirm_layer = Control.new()
	_confirm_layer.name = "ConfirmLayer"
	_confirm_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_confirm_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm_layer.add_child(center)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override(&"panel", ST._sb(ST.BG_PANEL, ST.DANGER if danger else ST.GOLD, 2, 10, 40, 30))
	center.add_child(p)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 26)
	p.add_child(vb)
	var l := ST.make_label(text, ST.FONT_LABEL, ST.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(760, 0)
	vb.add_child(l)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override(&"separation", 24)
	vb.add_child(hb)
	var yes := Button.new()
	yes.name = "ConfirmYes"
	yes.text = confirm_text
	yes.custom_minimum_size = Vector2(260, 58)
	if danger:
		yes.add_theme_color_override(&"font_color", ST.DANGER)
	var no := Button.new()
	no.name = "ConfirmNo"
	no.text = "Cancel"
	no.custom_minimum_size = Vector2(260, 58)
	hb.add_child(yes)
	hb.add_child(no)
	ST.wire_sounds(yes)
	ST.wire_sounds(no)
	yes.pressed.connect(func() -> void:
		_close_confirm()
		on_confirm.call())
	no.pressed.connect(_close_confirm)
	# Trap keyboard/gamepad focus inside the dialog (mouse is blocked by the layer).
	for pair: Array in [[yes, no], [no, yes]]:
		var a: Button = pair[0]
		var other: NodePath = a.get_path_to(pair[1])
		var me: NodePath = a.get_path_to(a)
		a.focus_neighbor_left = other
		a.focus_neighbor_right = other
		a.focus_next = other
		a.focus_previous = other
		a.focus_neighbor_top = me
		a.focus_neighbor_bottom = me
	no.grab_focus.call_deferred()


func is_confirm_open() -> bool:
	return is_instance_valid(_confirm_layer)


func _close_confirm() -> void:
	if is_instance_valid(_confirm_layer):
		_confirm_layer.queue_free()
		_confirm_layer = null
		call_deferred(&"focus_first")


func reset_current_tab() -> void:
	var node: Control = _tab_nodes.get(_current)
	if node != null and node.has_method(&"reset_to_defaults"):
		node.call(&"reset_to_defaults")
	elif _settings != null and _settings.has_method(&"reset_section"):
		_settings.call(&"reset_section", _tab_sections.get(_current, String(_current)))
	if node != null and node.has_method(&"refresh"):
		node.call(&"refresh")
	show_status("%s reset to defaults" % String(_tab_title(_current)).capitalize())


func _on_reset_pressed() -> void:
	confirm("Reset all %s settings to their defaults?" % _tab_title(_current), "Reset", reset_current_tab)


func _tab_title(id: StringName) -> String:
	for t: Array in TABS:
		if t[0] == id:
			return String(t[1])
	return String(id)


func close() -> void:
	if _closing:
		return
	_closing = true
	for node: Variant in _tab_nodes.values():
		if (node as Node).has_method(&"on_menu_closing"):
			(node as Node).call(&"on_menu_closing")
	if _settings != null and _settings.has_method(&"save_now"):
		_settings.call(&"save_now")
	ST.play_ui(self, &"ui_back")
	closed.emit()
	queue_free()


# ---------------------------------------------------------------------------
# Input: Esc/back, tab cycling. _input runs before gameplay/pause-menu handlers.
# ---------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _closing:
		return
	if _is_back_event(event):
		get_viewport().set_input_as_handled()
		if is_confirm_open():
			_close_confirm()
			ST.play_ui(self, &"ui_back")
			return
		var node: Control = _tab_nodes.get(_current)
		if node != null and node.has_method(&"handle_back") and bool(node.call(&"handle_back")):
			return
		close()
		return
	if is_confirm_open():
		return
	if _tab_capturing_input():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: InputEventKey = event
		var fo: Control = get_viewport().gui_get_focus_owner()
		var typing: bool = fo is LineEdit or fo is TextEdit
		if k.keycode == KEY_TAB and k.ctrl_pressed:
			cycle_tab(-1 if k.shift_pressed else 1)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_PAGEDOWN or (not typing and k.keycode == KEY_E and not k.ctrl_pressed):
			cycle_tab(1)
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_PAGEUP or (not typing and k.keycode == KEY_Q and not k.ctrl_pressed):
			cycle_tab(-1)
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		var jb: InputEventJoypadButton = event
		if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			cycle_tab(1)
			get_viewport().set_input_as_handled()
		elif jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
			cycle_tab(-1)
			get_viewport().set_input_as_handled()


## The tree is never paused (LAN co-op), so swallow whatever the menu's GUI didn't use:
## otherwise R/1/G/wheel would reload/switch/throw in the world behind the menu.
## (Code that polls Input.is_action_* must check the "modal_ui" group itself.)
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion \
			or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


func _tab_capturing_input() -> bool:
	var node: Control = _tab_nodes.get(_current)
	return node != null and node.has_method(&"is_capturing") and bool(node.call(&"is_capturing"))


func _is_back_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var k: InputEventKey = event
		return k.pressed and not k.echo and k.keycode == KEY_ESCAPE
	if event is InputEventJoypadButton:
		var j: InputEventJoypadButton = event
		return j.pressed and j.button_index == JOY_BUTTON_B
	return false
