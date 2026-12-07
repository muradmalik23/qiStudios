extends RefCounted
## Shared look + row builders for the BOILER DOWN settings menu. Owner: Settings team.
## All tabs build their rows through these helpers so spacing, fonts, focus rings and
## UI sounds stay identical. Coordinates are in the 2560x1440 base viewport
## (project uses stretch mode canvas_items), so sizes look large here on purpose.
##
## Usage (no class_name; preload it):
##   const ST := preload("res://ui/settings/SettingsTheme.gd")
##   var r := ST.slider_row(parent, "Music", 0.0, 1.0, 0.01, value, ST.fmt_percent, func(v): ...)

const BG_SCRIM: Color = Color(0.02, 0.025, 0.04, 0.72)
const BG_PANEL: Color = Color(0.045, 0.055, 0.075, 0.97)
const BG_ROW: Color = Color(1, 1, 1, 0.025)
const BG_ROW_HOVER: Color = Color(0.81, 0.66, 0.32, 0.08)
const BG_WELL: Color = Color(0.025, 0.03, 0.045, 1.0)
const GOLD: Color = Color(0.812, 0.655, 0.322, 1.0)
const GOLD_BRIGHT: Color = Color(0.93, 0.79, 0.47, 1.0)
const CYAN: Color = Color(0.32, 0.86, 1.0, 1.0)
const TEXT: Color = Color(0.953, 0.941, 0.918, 1.0)
const TEXT_MUTED: Color = Color(0.62, 0.65, 0.70, 1.0)
const TEXT_DIM: Color = Color(0.45, 0.48, 0.53, 1.0)
const DANGER: Color = Color(0.93, 0.36, 0.33, 1.0)
const OK: Color = Color(0.42, 0.86, 0.6, 1.0)
const HAIRLINE: Color = Color(1, 1, 1, 0.10)

const FONT_TITLE: int = 44
const FONT_TAB: int = 26
const FONT_HEADER: int = 22
const FONT_LABEL: int = 26
const FONT_VALUE: int = 24
const FONT_DESC: int = 21  # >= 10.5 px at 1280x720 (0.5x of the 2560x1440 base)
const LABEL_WIDTH: float = 560.0
const ROW_HEIGHT: float = 64.0
const CONTROL_WIDTH: float = 620.0

static var _theme_cache: Theme = null


static func _sb(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 0, radius: int = 6, pad_h: float = 14.0, pad_v: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.anti_aliasing = true
	return sb


static func build_theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	var t := Theme.new()
	t.default_font_size = FONT_LABEL
	# Labels
	t.set_color(&"font_color", &"Label", TEXT)
	t.set_font_size(&"font_size", &"Label", FONT_LABEL)
	# Buttons
	var btn_normal := _sb(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.12), 1, 6, 22, 10)
	var btn_hover := _sb(Color(0.81, 0.66, 0.32, 0.18), GOLD, 1, 6, 22, 10)
	var btn_pressed := _sb(Color(0.81, 0.66, 0.32, 0.32), GOLD_BRIGHT, 2, 6, 22, 10)
	var btn_focus := _sb(Color(0, 0, 0, 0), CYAN, 3, 7, 22, 10)
	btn_focus.draw_center = false
	var btn_disabled := _sb(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.05), 1, 6, 22, 10)
	for cls: StringName in [&"Button", &"OptionButton", &"CheckButton", &"CheckBox"]:
		t.set_stylebox(&"normal", cls, btn_normal)
		t.set_stylebox(&"hover", cls, btn_hover)
		t.set_stylebox(&"pressed", cls, btn_pressed)
		t.set_stylebox(&"hover_pressed", cls, btn_pressed)
		t.set_stylebox(&"focus", cls, btn_focus)
		t.set_stylebox(&"disabled", cls, btn_disabled)
		t.set_color(&"font_color", cls, TEXT)
		t.set_color(&"font_hover_color", cls, GOLD_BRIGHT)
		t.set_color(&"font_pressed_color", cls, TEXT)
		t.set_color(&"font_hover_pressed_color", cls, TEXT)
		t.set_color(&"font_focus_color", cls, TEXT)
		t.set_color(&"font_disabled_color", cls, TEXT_DIM)
		t.set_font_size(&"font_size", cls, FONT_VALUE)
	# CheckButton: keep it compact (we draw it as a pill switch via default icons, tinted)
	var cb_plain := _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6, 8, 6)
	t.set_stylebox(&"normal", &"CheckButton", cb_plain)
	t.set_stylebox(&"hover", &"CheckButton", _sb(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 6, 8, 6))
	t.set_stylebox(&"pressed", &"CheckButton", cb_plain)
	t.set_stylebox(&"hover_pressed", &"CheckButton", _sb(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 6, 8, 6))
	# Sliders
	var slider_bg := _sb(Color(1, 1, 1, 0.10), Color(0, 0, 0, 0), 0, 4, 0, 4)
	var slider_fill := _sb(GOLD, Color(0, 0, 0, 0), 0, 4, 0, 4)
	var slider_fill_hl := _sb(GOLD_BRIGHT, Color(0, 0, 0, 0), 0, 4, 0, 4)
	t.set_stylebox(&"slider", &"HSlider", slider_bg)
	t.set_stylebox(&"grabber_area", &"HSlider", slider_fill)
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", slider_fill_hl)
	var slider_focus := _sb(Color(0, 0, 0, 0), CYAN, 2, 6, 4, 4)
	slider_focus.draw_center = false
	t.set_stylebox(&"focus", &"HSlider", slider_focus)
	t.set_icon(&"grabber", &"HSlider", _circle_tex(26, TEXT))
	t.set_icon(&"grabber_highlight", &"HSlider", _circle_tex(26, GOLD_BRIGHT))
	t.set_icon(&"grabber_disabled", &"HSlider", _circle_tex(26, TEXT_DIM))
	t.set_constant(&"center_grabber", &"HSlider", 0)
	# LineEdit
	t.set_stylebox(&"normal", &"LineEdit", _sb(BG_WELL, Color(1, 1, 1, 0.15), 1, 6, 16, 10))
	t.set_stylebox(&"focus", &"LineEdit", _sb(BG_WELL, CYAN, 2, 6, 16, 10))
	t.set_color(&"font_color", &"LineEdit", TEXT)
	t.set_color(&"caret_color", &"LineEdit", GOLD_BRIGHT)
	t.set_font_size(&"font_size", &"LineEdit", FONT_VALUE)
	# Popup menus (OptionButton dropdowns)
	t.set_stylebox(&"panel", &"PopupMenu", _sb(Color(0.06, 0.07, 0.095, 0.99), GOLD, 1, 6, 8, 8))
	t.set_stylebox(&"hover", &"PopupMenu", _sb(Color(0.81, 0.66, 0.32, 0.25), Color(0, 0, 0, 0), 0, 4, 8, 4))
	t.set_color(&"font_color", &"PopupMenu", TEXT)
	t.set_color(&"font_hover_color", &"PopupMenu", GOLD_BRIGHT)
	t.set_font_size(&"font_size", &"PopupMenu", FONT_VALUE)
	t.set_constant(&"v_separation", &"PopupMenu", 12)
	# Scrollbars
	t.set_stylebox(&"scroll", &"VScrollBar", _sb(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 4, 4, 4))
	t.set_stylebox(&"grabber", &"VScrollBar", _sb(Color(1, 1, 1, 0.22), Color(0, 0, 0, 0), 0, 4, 4, 4))
	t.set_stylebox(&"grabber_highlight", &"VScrollBar", _sb(GOLD, Color(0, 0, 0, 0), 0, 4, 4, 4))
	t.set_stylebox(&"grabber_pressed", &"VScrollBar", _sb(GOLD_BRIGHT, Color(0, 0, 0, 0), 0, 4, 4, 4))
	# Tooltip
	t.set_stylebox(&"panel", &"TooltipPanel", _sb(Color(0.05, 0.06, 0.08, 0.98), GOLD, 1, 4, 12, 8))
	t.set_color(&"font_color", &"TooltipLabel", TEXT)
	t.set_font_size(&"font_size", &"TooltipLabel", FONT_DESC)
	_theme_cache = t
	return t


static func _circle_tex(d: int, col: Color) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r: float = d * 0.5
	for y: int in d:
		for x: int in d:
			var dist: float = Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a: float = clampf(r - dist, 0.0, 1.0)
			var edge: float = clampf((r - 2.0) - dist, 0.0, 1.0)
			var c: Color = col.lerp(Color(0.05, 0.06, 0.08), 1.0 - edge)
			c.a = a
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------------------
# Formatters
# ---------------------------------------------------------------------------

static func fmt_percent(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


static func fmt_mult(v: float) -> String:
	return "%.2fx" % v


static func fmt_int(v: float) -> String:
	return "%d" % roundi(v)


static func fmt_deg(v: float) -> String:
	return "%d°" % roundi(v)


static func fmt_px(v: float) -> String:
	return "%.1f px" % v if absf(v - roundf(v)) > 0.05 else "%d px" % roundi(v)


# ---------------------------------------------------------------------------
# UI sound helpers (AudioDirector guarded)
# ---------------------------------------------------------------------------

static func play_ui(node: Node, id: StringName) -> void:
	if node == null or not node.is_inside_tree():
		return
	var ad: Node = node.get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_ui"):
		ad.call(&"play_ui", id)


static func wire_sounds(ctrl: Control) -> void:
	if ctrl.has_meta(&"_st_snd"):
		return
	ctrl.set_meta(&"_st_snd", true)
	ctrl.mouse_entered.connect(func() -> void: play_ui(ctrl, &"ui_hover"))
	ctrl.focus_entered.connect(func() -> void: play_ui(ctrl, &"ui_hover"))
	if ctrl is BaseButton:
		(ctrl as BaseButton).pressed.connect(func() -> void: play_ui(ctrl, &"ui_confirm"))


# ---------------------------------------------------------------------------
# Row builders. Every builder returns a Dictionary with at least {row, control}.
# ---------------------------------------------------------------------------

static func make_label(text: String, size: int = FONT_LABEL, col: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", col)
	return l


static func section_header(parent: Control, text: String) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 6)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	box.add_child(spacer)
	var l := make_label(text.to_upper(), FONT_HEADER, GOLD)
	box.add_child(l)
	var line := ColorRect.new()
	line.color = HAIRLINE
	line.custom_minimum_size = Vector2(0, 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	parent.add_child(box)
	return l


static func _row_shell(parent: Control, label_text: String, desc: String = "") -> Dictionary:
	var panel := PanelContainer.new()
	var sb := _sb(BG_ROW, Color(0, 0, 0, 0), 0, 6, 18, 6)
	panel.add_theme_stylebox_override(&"panel", sb)
	panel.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 18)
	panel.add_child(hb)
	var lv := VBoxContainer.new()
	lv.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	# Label/description column shares the row with the control column so long
	# descriptions use the free width instead of wrapping at LABEL_WIDTH.
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.size_flags_stretch_ratio = 1.15
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lv.add_theme_constant_override(&"separation", 0)
	hb.add_child(lv)
	var lbl := make_label(label_text)
	lv.add_child(lbl)
	var dl: Label = null
	if not desc.is_empty():
		dl = make_label(desc, FONT_DESC, TEXT_MUTED)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
		lv.add_child(dl)
		panel.tooltip_text = desc
	var right := HBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.alignment = BoxContainer.ALIGNMENT_END
	right.add_theme_constant_override(&"separation", 14)
	hb.add_child(right)
	panel.mouse_entered.connect(func() -> void: sb.bg_color = BG_ROW_HOVER)
	panel.mouse_exited.connect(func() -> void: sb.bg_color = BG_ROW)
	parent.add_child(panel)
	return {"row": panel, "label": lbl, "desc": dl, "right": right, "style": sb}


static func _highlight_on_focus(r: Dictionary, ctrl: Control) -> void:
	var sb: StyleBoxFlat = r["style"]
	ctrl.focus_entered.connect(func() -> void: sb.bg_color = BG_ROW_HOVER)
	ctrl.focus_exited.connect(func() -> void: sb.bg_color = BG_ROW)


## Slider with live value label. on_change(value) fires while dragging (live preview);
## on_commit(value) (optional) fires on drag end / keyboard step.
static func slider_row(parent: Control, label_text: String, min_v: float, max_v: float, step: float,
		value: float, fmt: Callable, on_change: Callable, desc: String = "", on_commit: Callable = Callable()) -> Dictionary:
	var r := _row_shell(parent, label_text, desc)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.custom_minimum_size = Vector2(CONTROL_WIDTH - 140.0, 40)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL
	s.value = value
	var vl := make_label(fmt.call(value), FONT_VALUE, GOLD_BRIGHT)
	vl.custom_minimum_size = Vector2(120, 0)
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(v: float) -> void:
		vl.text = fmt.call(v)
		if s.has_meta(&"_st_silent"):
			return
		on_change.call(v))
	if on_commit.is_valid():
		s.drag_ended.connect(func(changed: bool) -> void:
			if changed:
				on_commit.call(s.value))
	(r["right"] as HBoxContainer).add_child(s)
	(r["right"] as HBoxContainer).add_child(vl)
	wire_sounds(s)
	_highlight_on_focus(r, s)
	r["control"] = s
	r["slider"] = s
	r["value_label"] = vl
	return r


## Sets a slider's value without firing on_change.
static func set_slider_silent(s: HSlider, v: float) -> void:
	s.set_meta(&"_st_silent", true)
	s.value = v
	s.remove_meta(&"_st_silent")


static func toggle_row(parent: Control, label_text: String, value: bool, on_toggle: Callable, desc: String = "",
		on_text: String = "ON", off_text: String = "OFF") -> Dictionary:
	var r := _row_shell(parent, label_text, desc)
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = value
	b.custom_minimum_size = Vector2(180, 48)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_ALL
	var refresh := func() -> void:
		b.text = on_text if b.button_pressed else off_text
		b.add_theme_color_override(&"font_color", OK if b.button_pressed else TEXT_MUTED)
		b.add_theme_color_override(&"font_focus_color", OK if b.button_pressed else TEXT_MUTED)
	refresh.call()
	b.toggled.connect(func(on: bool) -> void:
		refresh.call()
		if b.has_meta(&"_st_silent"):
			return
		on_toggle.call(on))
	(r["right"] as HBoxContainer).add_child(b)
	wire_sounds(b)
	_highlight_on_focus(r, b)
	r["control"] = b
	r["button"] = b
	return r


static func set_toggle_silent(b: BaseButton, on: bool) -> void:
	b.set_meta(&"_st_silent", true)
	b.button_pressed = on
	b.remove_meta(&"_st_silent")


## items: Array of [id:Variant, text:String]. on_select(id).
static func option_row(parent: Control, label_text: String, items: Array, selected_id: Variant, on_select: Callable,
		desc: String = "") -> Dictionary:
	var r := _row_shell(parent, label_text, desc)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(CONTROL_WIDTH * 0.62, 48)
	ob.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ob.focus_mode = Control.FOCUS_ALL
	ob.fit_to_longest_item = false
	var ids: Array = []
	for i: int in items.size():
		var it: Array = items[i]
		ob.add_item(String(it[1]), i)
		ids.append(it[0])
	ob.set_meta(&"_st_ids", ids)
	select_option_silent(ob, selected_id)
	ob.item_selected.connect(func(idx: int) -> void:
		if ob.has_meta(&"_st_silent"):
			return
		if idx >= 0 and idx < ids.size():
			on_select.call(ids[idx]))
	(r["right"] as HBoxContainer).add_child(ob)
	wire_sounds(ob)
	_highlight_on_focus(r, ob)
	r["control"] = ob
	r["option"] = ob
	return r


static func select_option_silent(ob: OptionButton, id: Variant) -> void:
	var ids: Array = ob.get_meta(&"_st_ids", [])
	var idx: int = -1
	for i: int in ids.size():
		if ids[i] == id or str(ids[i]) == str(id):
			idx = i
			break
	ob.set_meta(&"_st_silent", true)
	ob.select(idx if idx >= 0 else 0)
	ob.remove_meta(&"_st_silent")


static func button_row(parent: Control, label_text: String, button_text: String, on_press: Callable, desc: String = "") -> Dictionary:
	var r := _row_shell(parent, label_text, desc)
	var b := Button.new()
	b.text = button_text
	b.custom_minimum_size = Vector2(220, 48)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	(r["right"] as HBoxContainer).add_child(b)
	wire_sounds(b)
	_highlight_on_focus(r, b)
	r["control"] = b
	r["button"] = b
	return r


static func line_edit_row(parent: Control, label_text: String, value: String, max_len: int, on_commit: Callable,
		desc: String = "", placeholder: String = "") -> Dictionary:
	var r := _row_shell(parent, label_text, desc)
	var le := LineEdit.new()
	le.text = value
	le.max_length = max_len
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(CONTROL_WIDTH * 0.62, 50)
	le.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	le.text_submitted.connect(func(t: String) -> void: on_commit.call(t))
	le.focus_exited.connect(func() -> void: on_commit.call(le.text))
	(r["right"] as HBoxContainer).add_child(le)
	_highlight_on_focus(r, le)
	r["control"] = le
	r["line_edit"] = le
	return r


## Standard scrollable tab body: returns {scroll, list}. Add rows to `list`.
static func make_tab_body(tab_root: Control) -> Dictionary:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_root.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override(&"margin_left", 8)
	margin.add_theme_constant_override(&"margin_right", 26)
	margin.add_theme_constant_override(&"margin_bottom", 24)
	scroll.add_child(margin)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override(&"separation", 8)
	margin.add_child(list)
	return {"scroll": scroll, "list": list}
