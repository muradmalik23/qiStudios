extends Control
## GAMEPLAY tab: live crosshair editor + HUD + match options. Owner: Settings team.
## Top: two columns. Left = crosshair controls (style, color presets + custom picker + hex, size,
## gap, thickness, outline, outline thickness, opacity, center dot, reset). Right = live preview
## (CrosshairPreview) that redraws on every change, over dark / bright-sky / busy-campus backdrops.
## Sliders write with persist=false while dragging and commit on drag end / focus loss (AudioTab
## pattern). Crosshair fields go through Settings.set_subvalue("gameplay", "crosshair", field, v).

const ST := preload("res://ui/settings/SettingsTheme.gd")
const CR := preload("res://ui/settings/widgets/CrosshairRenderer.gd")
const PreviewScript := preload("res://ui/settings/widgets/CrosshairPreview.gd")

const STYLE_ITEMS: Array = [
	["cross", "Cross"], ["dot", "Dot"], ["cross_dot", "Cross + Dot"], ["circle", "Circle"],
	["circle_dot", "Circle + Dot"], ["t_shape", "T-Shape"], ["chevron", "Chevron"],
]
const COLOR_PRESETS: Array = [
	["6cff5a", "Green"], ["00e5ff", "Cyan"], ["ffee00", "Yellow"], ["ff3df2", "Magenta"],
	["ffffff", "White"], ["ff3b30", "Red"], ["cfb991", "Purdue Gold"],
]
const CH_SLIDER_FIELDS: Array = ["size", "gap", "thickness", "outline_thickness", "opacity"]
const HUD_TOGGLES: Array = ["damage_numbers", "hit_markers", "show_fps", "skip_intro"]

var _settings: Node = null
var _menu: Control = null
var _rows: Dictionary = {}       # key -> row dict (crosshair fields + gameplay keys)
var _swatches: Array = []        # Array[Button] (meta "hex")
var _picker: ColorPickerButton = null
var _hex_edit: LineEdit = null
var _preview: Control = null
var _first: Control = null


func setup(settings: Node, menu: Control) -> void:
	_settings = settings
	_menu = menu
	var body: Dictionary = ST.make_tab_body(self)
	var list: VBoxContainer = body["list"]
	var ch: Dictionary = _crosshair()

	ST.section_header(list, "Crosshair")
	var cols := HBoxContainer.new()
	cols.name = "CrosshairColumns"
	cols.add_theme_constant_override(&"separation", 28)
	list.add_child(cols)
	var left := VBoxContainer.new()
	left.name = "CrosshairControls"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 8)
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.name = "PreviewColumn"
	right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cols.add_child(right)

	# Style
	var style_row: Dictionary = ST.option_row(left, "Style", STYLE_ITEMS, String(ch["style"]),
		func(id: Variant) -> void: _set_ch("style", String(id), true),
		"Cross, dot, circle, T or chevron.")
	_rows["style"] = style_row
	_first = style_row["control"]

	# Color: preset swatches + custom picker + hex field
	var crow: Dictionary = ST._row_shell(left, "Color", "Pick a preset, or any color with the picker / hex code.")
	var cright: HBoxContainer = crow["right"]
	cright.add_theme_constant_override(&"separation", 10)
	for p: Array in COLOR_PRESETS:
		var sw: Button = _make_swatch(String(p[0]), String(p[1]))
		cright.add_child(sw)
		ST._highlight_on_focus(crow, sw)
		_swatches.append(sw)
	_picker = ColorPickerButton.new()
	_picker.name = "CustomColor"
	_picker.edit_alpha = false
	_picker.custom_minimum_size = Vector2(72, 48)
	_picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_picker.focus_mode = Control.FOCUS_ALL
	_picker.tooltip_text = "Custom color"
	_picker.color = CR.parse_color(ch["color"])
	_picker.color_changed.connect(func(c: Color) -> void: _set_color(c.to_html(false), false))
	_picker.popup_closed.connect(func() -> void: _set_color(_picker.color.to_html(false), true))
	ST.wire_sounds(_picker)
	ST._highlight_on_focus(crow, _picker)
	cright.add_child(_picker)
	_hex_edit = LineEdit.new()
	_hex_edit.name = "HexEdit"
	_hex_edit.max_length = 7
	_hex_edit.placeholder_text = "hex"
	_hex_edit.custom_minimum_size = Vector2(150, 48)
	_hex_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hex_edit.tooltip_text = "Hex color, e.g. 6cff5a"
	_hex_edit.text = String(ch["color"])
	_hex_edit.text_submitted.connect(func(t: String) -> void:
		submit_hex(t)
		_hex_edit.release_focus())
	_hex_edit.focus_exited.connect(func() -> void: submit_hex(_hex_edit.text, true))
	ST._highlight_on_focus(crow, _hex_edit)
	cright.add_child(_hex_edit)
	crow["control"] = _picker
	_rows["color"] = crow

	# Geometry sliders
	_ch_slider(left, "size", "Size", 2.0, 40.0, 0.5, ST.fmt_px, "Arm length (circle: radius).")
	_ch_slider(left, "gap", "Gap", 0.0, 30.0, 0.5, ST.fmt_px, "Empty space between the center and the arms.")
	_ch_slider(left, "thickness", "Thickness", 1.0, 10.0, 0.5, ST.fmt_px, "")
	_rows["outline"] = ST.toggle_row(left, "Outline", bool(ch["outline"]),
		func(on: bool) -> void:
			_set_ch("outline", on, true)
			_update_outline_state(),
		"Dark border that keeps the crosshair readable on bright scenes.")
	_ch_slider(left, "outline_thickness", "Outline Thickness", 0.5, 4.0, 0.5, ST.fmt_px, "")
	_ch_slider(left, "opacity", "Opacity", 0.1, 1.0, 0.05, ST.fmt_percent, "")
	_rows["center_dot"] = ST.toggle_row(left, "Center Dot", bool(ch["center_dot"]),
		func(on: bool) -> void: _set_ch("center_dot", on, true),
		"Adds a dot in the middle of any style.")
	_rows["reset_crosshair"] = ST.button_row(left, "Reset Crosshair", "Reset", reset_crosshair,
		"Back to the default green cross.")

	_preview = PreviewScript.new()
	right.add_child(_preview)

	# HUD
	ST.section_header(list, "HUD")
	var hud_row: Dictionary = ST.slider_row(list, "HUD Scale", 0.75, 1.5, 0.05,
		float(_gp_get("hud_scale", 1.0)), ST.fmt_percent,
		func(v: float) -> void: _gp_set("hud_scale", v, false),
		"Size of health, ammo, minimap and other HUD elements.",
		func(v: float) -> void: _gp_set("hud_scale", v, true))
	(hud_row["slider"] as HSlider).focus_exited.connect(func() -> void: _commit_hud_scale())
	_rows["hud_scale"] = hud_row
	_rows["damage_numbers"] = ST.toggle_row(list, "Damage Numbers", bool(_gp_get("damage_numbers", true)),
		func(on: bool) -> void: _gp_set("damage_numbers", on),
		"Floating numbers when your shots land.")
	_rows["hit_markers"] = ST.toggle_row(list, "Hit Markers", bool(_gp_get("hit_markers", true)),
		func(on: bool) -> void: _gp_set("hit_markers", on),
		"Crosshair tick on every hit (gold on weak points).")
	_rows["show_fps"] = ST.toggle_row(list, "Show FPS Counter", bool(_gp_get("show_fps", false)),
		func(on: bool) -> void: _gp_set("show_fps", on),
		"Frame rate and frame time in the top-right corner.")

	# Match
	ST.section_header(list, "Match")
	_rows["skip_intro"] = ST.toggle_row(list, "Skip Intro Cutscene", bool(_gp_get("skip_intro", false)),
		func(on: bool) -> void: _gp_set("skip_intro", on),
		"Jump straight into the fight. (Prof. Witt will understand. Probably.)")

	if _settings != null and _settings.has_signal(&"changed"):
		_settings.connect(&"changed", _on_settings_changed)
	refresh()


# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

func _ch_slider(parent: Control, field: String, label: String, min_v: float, max_v: float, step: float,
		fmt: Callable, desc: String) -> void:
	var r: Dictionary = ST.slider_row(parent, label, min_v, max_v, step, float(_crosshair()[field]), fmt,
		func(v: float) -> void: _set_ch(field, v, false),
		desc,
		func(v: float) -> void: _set_ch(field, v, true))
	# Keyboard/gamepad steps don't emit drag_ended: persist on focus loss too.
	(r["slider"] as HSlider).focus_exited.connect(func() -> void: _commit_ch_slider(field))
	_rows[field] = r


func _make_swatch(hex: String, label: String) -> Button:
	var b := Button.new()
	b.name = "Swatch_%s" % label.replace(" ", "")
	b.custom_minimum_size = Vector2(48, 48)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_ALL
	b.tooltip_text = label
	b.set_meta(&"hex", hex)
	b.pressed.connect(func() -> void: _set_color(hex, true))
	ST.wire_sounds(b)
	_style_swatch(b, false)
	return b


func _style_swatch(b: Button, selected: bool) -> void:
	var col: Color = CR.parse_color(b.get_meta(&"hex"))
	var border: Color = ST.GOLD_BRIGHT if selected else Color(1, 1, 1, 0.22)
	var bw: int = 4 if selected else 2
	var n := ST._sb(col, border, bw, 6, 0, 0)
	var h := ST._sb(col.lightened(0.12), ST.GOLD if not selected else ST.GOLD_BRIGHT, bw, 6, 0, 0)
	for st: StringName in [&"normal", &"pressed", &"disabled"]:
		b.add_theme_stylebox_override(st, n)
	for st2: StringName in [&"hover", &"hover_pressed"]:
		b.add_theme_stylebox_override(st2, h)
	b.set_meta(&"selected", selected)


# ---------------------------------------------------------------------------
# Settings access
# ---------------------------------------------------------------------------

func _crosshair() -> Dictionary:
	var v: Variant = null
	if _settings != null:
		v = _settings.call(&"get_value", "gameplay", "crosshair")
	return CR.normalized(v if v is Dictionary else {})


func _gp_get(key: String, fallback: Variant) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", "gameplay", key, fallback)


func _gp_set(key: String, value: Variant, persist: bool = true) -> void:
	if _settings != null:
		_settings.call(&"set_value", "gameplay", key, value, persist)


func _set_ch(field: String, value: Variant, persist: bool) -> void:
	if _settings == null:
		return
	if _settings.has_method(&"set_subvalue"):
		_settings.call(&"set_subvalue", "gameplay", "crosshair", field, value, persist)
	else:
		var d: Dictionary = _crosshair()
		d[field] = value
		_settings.call(&"set_value", "gameplay", "crosshair", d, persist)
	_sync_preview()


func _commit_ch_slider(field: String) -> void:
	var r: Dictionary = _rows.get(field, {})
	if r.is_empty() or _settings == null:
		return
	_set_ch(field, (r["slider"] as HSlider).value, true)
	_flush_if_dirty()


func _commit_hud_scale() -> void:
	var r: Dictionary = _rows.get("hud_scale", {})
	if r.is_empty() or _settings == null:
		return
	_gp_set("hud_scale", (r["slider"] as HSlider).value, true)
	_flush_if_dirty()


func _flush_if_dirty() -> void:
	if _settings != null and _settings.has_method(&"has_unsaved_changes") and bool(_settings.call(&"has_unsaved_changes")):
		_settings.call(&"save_now")


## Normalizes and applies a color hex (no '#'). Returns false (and changes nothing) if invalid.
func _set_color(hex: String, persist: bool) -> bool:
	var s: String = hex.strip_edges().trim_prefix("#").to_lower()
	if s.is_empty() or not Color.html_is_valid(s) or not (s.length() in [3, 6, 8]):
		return false
	s = Color.html(s).to_html(false).to_lower()
	_set_ch("color", s, persist)
	_update_color_widgets()
	return true


## Hex-field entry point (also used by tests). Invalid input is rejected with a status message
## and the field reverts to the current color.
func submit_hex(text: String, quiet: bool = false) -> bool:
	var cur: String = String(_crosshair()["color"])
	var s: String = text.strip_edges().trim_prefix("#").to_lower()
	if s == cur:
		_hex_edit.text = cur
		return true
	if _set_color(s, true):
		if not quiet:
			_status("Crosshair color #%s" % String(_crosshair()["color"]))
		return true
	_hex_edit.text = cur
	if not quiet or not s.is_empty():
		_status("\"%s\" isn't a color. Use 6 hex digits, e.g. 6cff5a." % text.strip_edges().left(12), ST.DANGER)
	return false


func reset_crosshair() -> void:
	if _settings != null and _settings.has_method(&"reset_key"):
		_settings.call(&"reset_key", "gameplay", "crosshair")
	refresh()
	_status("Crosshair reset")


func _status(text: String, col: Color = ST.OK) -> void:
	if _menu != null and _menu.has_method(&"show_status"):
		_menu.call(&"show_status", text, col)


# ---------------------------------------------------------------------------
# View sync
# ---------------------------------------------------------------------------

func _sync_preview() -> void:
	if _preview == null:
		return
	_preview.call(&"set_cfg", _crosshair())
	_preview.call(&"set_high_contrast", bool(_settings.call(&"get_value", "accessibility", "high_contrast_hud", false)) if _settings != null else false)


func _update_color_widgets() -> void:
	var hex: String = String(_crosshair()["color"])
	for b: Button in _swatches:
		var sel: bool = String(b.get_meta(&"hex")) == hex
		if bool(b.get_meta(&"selected", false)) != sel:
			_style_swatch(b, sel)
	if _picker != null and _picker.color.to_html(false).to_lower() != hex:
		_picker.color = CR.parse_color(hex)
	if _hex_edit != null and not _hex_edit.has_focus():
		_hex_edit.text = hex


func _update_outline_state() -> void:
	var r: Dictionary = _rows.get("outline_thickness", {})
	if r.is_empty():
		return
	var on: bool = bool(_crosshair()["outline"])
	(r["row"] as Control).modulate.a = 1.0 if on else 0.45


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"gameplay" and key == &"crosshair":
		_sync_preview()
		_update_color_widgets()
	elif section == &"accessibility" and key == &"high_contrast_hud":
		_sync_preview()


# ---------------------------------------------------------------------------
# Tab contract
# ---------------------------------------------------------------------------

func refresh() -> void:
	var ch: Dictionary = _crosshair()
	var sr: Dictionary = _rows.get("style", {})
	if not sr.is_empty():
		ST.select_option_silent(sr["option"], String(ch["style"]))
	for f: String in CH_SLIDER_FIELDS:
		var r: Dictionary = _rows.get(f, {})
		if not r.is_empty():
			ST.set_slider_silent(r["slider"], float(ch[f]))
	for f2: String in ["outline", "center_dot"]:
		var r2: Dictionary = _rows.get(f2, {})
		if not r2.is_empty():
			ST.set_toggle_silent(r2["button"], bool(ch[f2]))
	var hr: Dictionary = _rows.get("hud_scale", {})
	if not hr.is_empty():
		ST.set_slider_silent(hr["slider"], float(_gp_get("hud_scale", 1.0)))
	for k: String in HUD_TOGGLES:
		var r3: Dictionary = _rows.get(k, {})
		if not r3.is_empty():
			ST.set_toggle_silent(r3["button"], bool(_gp_get(k, false)))
	_update_color_widgets()
	_update_outline_state()
	_sync_preview()


func reset_to_defaults() -> void:
	if _settings != null and _settings.has_method(&"reset_section"):
		_settings.call(&"reset_section", "gameplay")
	refresh()


func first_focus() -> Control:
	return _first


func handle_back() -> bool:
	if _picker != null:
		var pop: PopupPanel = _picker.get_popup()
		if pop != null and pop.visible:
			pop.hide()
			return true
	return false


func on_menu_closing() -> void:
	for f: String in CH_SLIDER_FIELDS:
		var r: Dictionary = _rows.get(f, {})
		if not r.is_empty() and (r["slider"] as HSlider).has_focus():
			_commit_ch_slider(f)
	if _hex_edit != null and _hex_edit.has_focus():
		submit_hex(_hex_edit.text, true)


# ---------------------------------------------------------------------------
# Test / integration accessors
# ---------------------------------------------------------------------------

func get_row(key: String) -> Dictionary:
	return _rows.get(key, {})


func get_preview() -> Control:
	return _preview


func get_swatches() -> Array:
	return _swatches


func get_color_picker() -> ColorPickerButton:
	return _picker


func get_hex_edit() -> LineEdit:
	return _hex_edit
