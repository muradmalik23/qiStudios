extends Control
## ACCESSIBILITY tab. Owner: Settings team.
## Colorblind mode + strength apply live through Settings' global post filter (it sits
## above the menu, so this very panel is filtered while you tweak it) and swap the semantic
## HUD palette. A preview strip shows every HUD color; a sample subtitle line follows the
## chosen size/background exactly as the in-game subtitles will.

const ST := preload("res://ui/settings/SettingsTheme.gd")
const PreviewScript := preload("res://ui/settings/widgets/ColorblindPreview.gd")

const SECTION: String = "accessibility"
const CB_ITEMS: Array = [
	["none", "Off"], ["protan", "Protanopia (red-weak)"],
	["deutan", "Deuteranopia (green-weak)"], ["tritan", "Tritanopia (blue-weak)"],
]
const SUB_ITEMS: Array = [["small", "Small"], ["medium", "Medium"], ["large", "Large"], ["huge", "Huge"]]
const SAMPLE_SPEAKER: String = "CAMPUS PA:"
const SAMPLE_LINE: String = "Attention students: the robots have occupied the Union. Finals are, regrettably, still on."

var _settings: Node = null
var _menu: Control = null
var _rows: Dictionary = {}
var _first: Control = null
var _preview: PanelContainer = null
var _sample_panel: PanelContainer = null
var _sample_style: StyleBoxFlat = null
var _sample_speaker: Label = null
var _sample_line: Label = null
var _syncing: bool = false


func setup(settings: Node, menu: Control) -> void:
	_settings = settings
	_menu = menu
	var body: Dictionary = ST.make_tab_body(self)
	var list: VBoxContainer = body["list"]

	# --- Color vision -------------------------------------------------------
	ST.section_header(list, "Color Vision")
	var cb_row: Dictionary = ST.option_row(list, "Colorblind Mode", CB_ITEMS, String(_sv_get("colorblind", "none")),
		func(id: Variant) -> void:
			_sv_set("colorblind", String(id))
			_update_strength_state()
			_status("Colorblind mode: %s" % _item_text(CB_ITEMS, String(id))),
		"Re-tints the whole screen to separate colors you have trouble telling apart, and switches HUD markers to a safe palette.")
	_rows["colorblind"] = cb_row
	_first = cb_row["control"]

	var st_row: Dictionary = ST.slider_row(list, "Filter Strength", 0.0, 1.0, 0.05,
		float(_sv_get("colorblind_strength", 1.0)), ST.fmt_percent,
		func(v: float) -> void: _sv_set("colorblind_strength", v, false),
		"How strongly the screen filter shifts colors. 0% keeps only the safe HUD palette.",
		func(v: float) -> void: _sv_set("colorblind_strength", v, true))
	(st_row["slider"] as HSlider).focus_exited.connect(func() -> void: _commit_slider("colorblind_strength"))
	_rows["colorblind_strength"] = st_row

	_preview = PreviewScript.new()
	list.add_child(_preview)
	_preview.call(&"setup", _settings)

	# --- Subtitles ----------------------------------------------------------
	ST.section_header(list, "Subtitles")
	_rows["subtitles"] = ST.toggle_row(list, "Subtitles", bool(_audio_get("subtitles", true)),
		func(on: bool) -> void:
			if _settings != null:
				_settings.call(&"set_value", "audio", "subtitles", on)
			_update_sample(),
		"Show text for announcer lines, barks and the intro. Same switch as on the Audio tab.")
	_rows["subtitle_size"] = ST.option_row(list, "Subtitle Size", SUB_ITEMS, String(_sv_get("subtitle_size", "medium")),
		func(id: Variant) -> void:
			_sv_set("subtitle_size", String(id))
			_update_sample(),
		"Text size for subtitles and captions.")
	_rows["subtitle_background"] = ST.toggle_row(list, "Subtitle Background", bool(_sv_get("subtitle_background", true)),
		func(on: bool) -> void:
			_sv_set("subtitle_background", on)
			_update_sample(),
		"Dark box behind subtitles so they stay readable over snow, sky and explosions.")
	_build_sample(list)

	# --- Comfort & HUD ------------------------------------------------------
	ST.section_header(list, "Comfort & HUD")
	_rows["reduce_shake"] = ST.toggle_row(list, "Reduce Camera Shake", bool(_sv_get("reduce_shake", false)),
		func(on: bool) -> void: _sv_set("reduce_shake", on),
		"Cuts screen shake from explosions, boss stomps and recoil kick to 25%. Helps with motion sickness.")
	_rows["high_contrast_hud"] = ST.toggle_row(list, "High-Contrast HUD", bool(_sv_get("high_contrast_hud", false)),
		func(on: bool) -> void: _sv_set("high_contrast_hud", on),
		"Solid dark backing and thicker outlines on HUD text, bars and markers.")

	if _settings != null and _settings.has_signal(&"changed"):
		_settings.connect(&"changed", _on_settings_changed)
	_update_strength_state()
	_update_sample()


func _build_sample(list: VBoxContainer) -> void:
	# Full-width labelled preview box (snowy backdrop) so the sample never
	# overhangs the content column at 1280x720.
	var frame := PanelContainer.new()
	frame.name = "SubtitlePreview"
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override(&"panel", ST._sb(Color(0, 0, 0, 0), Color(ST.GOLD, 0.55), 2, 6, 0, 0))
	list.add_child(frame)
	var sky := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.55, 0.68, 0.82))
	grad.set_color(1, Color(0.88, 0.9, 0.93))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0, 0)
	gtex.fill_to = Vector2(0, 1)
	sky.texture = gtex
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(sky)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(vb)
	var hdr_m := MarginContainer.new()
	hdr_m.add_theme_constant_override(&"margin_left", 12)
	hdr_m.add_theme_constant_override(&"margin_top", 6)
	vb.add_child(hdr_m)
	hdr_m.add_child(ST.make_label("SUBTITLE PREVIEW", 18, Color(0.12, 0.14, 0.2)))
	var holder := MarginContainer.new()
	holder.custom_minimum_size = Vector2(0, 110)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		holder.add_theme_constant_override(StringName("margin_" + side), 24)
	holder.add_theme_constant_override(&"margin_bottom", 14)
	vb.add_child(holder)
	_sample_panel = PanelContainer.new()
	_sample_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sample_panel.name = "SubtitleSample"
	_sample_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sample_style = ST._sb(Color(0, 0, 0, 0.62), Color(0, 0, 0, 0), 0, 6, 22, 10)
	_sample_panel.add_theme_stylebox_override(&"panel", _sample_style)
	holder.add_child(_sample_panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override(&"separation", 12)
	_sample_panel.add_child(hb)
	_sample_speaker = ST.make_label(SAMPLE_SPEAKER, 28, ST.GOLD_BRIGHT)
	_sample_line = ST.make_label(SAMPLE_LINE, 28, ST.TEXT)
	for l: Label in [_sample_speaker, _sample_line]:
		l.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.95))
		hb.add_child(l)
	_sample_speaker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_sample_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sample_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sample_line.custom_minimum_size = Vector2(200, 0)


func _update_sample() -> void:
	if _sample_panel == null:
		return
	var px: int = get_sample_font_px_expected()
	var bg: bool = bool(_sv_get("subtitle_background", true))
	var on: bool = bool(_audio_get("subtitles", true))
	for l: Label in [_sample_speaker, _sample_line]:
		l.add_theme_font_size_override(&"font_size", px)
		l.add_theme_constant_override(&"outline_size", 0 if bg else maxi(4, px / 6))
	_sample_speaker.add_theme_color_override(&"font_color", _palette("objective"))
	_sample_style.bg_color = Color(0, 0, 0, 0.62) if bg else Color(0, 0, 0, 0)
	_sample_panel.modulate.a = 1.0 if on else 0.35
	_sample_panel.tooltip_text = "" if on else "Subtitles are off"


## Font size the sample *should* use (from Settings).
func get_sample_font_px_expected() -> int:
	if _settings != null and _settings.has_method(&"get_subtitle_font_px"):
		return int(_settings.call(&"get_subtitle_font_px"))
	return 28


## Font size the sample label actually renders at (test hook).
func get_sample_font_px() -> int:
	if _sample_line == null:
		return 0
	return _sample_line.get_theme_font_size(&"font_size")


func get_preview() -> PanelContainer:
	return _preview


func _palette(role: String) -> Color:
	if _settings != null and _settings.has_method(&"get_palette_color"):
		return _settings.call(&"get_palette_color", StringName(role))
	return ST.GOLD_BRIGHT


func _update_strength_state() -> void:
	var r: Dictionary = _rows.get("colorblind_strength", {})
	if r.is_empty():
		return
	var off: bool = String(_sv_get("colorblind", "none")) == "none"
	var sl: HSlider = r["slider"]
	(r["row"] as Control).modulate.a = 0.45 if off else 1.0
	sl.modulate.a = 0.4 if off else 1.0
	sl.editable = not off
	sl.focus_mode = Control.FOCUS_NONE if off else Control.FOCUS_ALL
	if off and sl.has_focus():
		sl.release_focus()
	(r["value_label"] as Label).text = "N/A" if off else ST.fmt_percent(sl.value)


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if _syncing:
		return
	# Keep mirrors in sync when other tabs (Audio: subtitles) or code change values.
	if section == &"audio" and key == &"subtitles":
		var r: Dictionary = _rows.get("subtitles", {})
		if not r.is_empty():
			ST.set_toggle_silent(r["button"], bool(_audio_get("subtitles", true)))
		_update_sample()
	elif section == &"accessibility":
		# External change (code, another menu instance, reset): re-sync every widget silently.
		refresh()


func _status(text: String) -> void:
	if _menu != null and _menu.has_method(&"show_status"):
		_menu.call(&"show_status", text)


func _item_text(items: Array, id: String) -> String:
	for it: Array in items:
		if String(it[0]) == id:
			return String(it[1])
	return id


func _sv_get(key: String, fallback: Variant) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", SECTION, key, fallback)


func _audio_get(key: String, fallback: Variant) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", "audio", key, fallback)


func _sv_set(key: String, value: Variant, persist: bool = true) -> void:
	if _settings != null:
		_syncing = true
		_settings.call(&"set_value", SECTION, key, value, persist)
		_syncing = false


func _commit_slider(key: String) -> void:
	if _settings == null:
		return
	var r: Dictionary = _rows.get(key, {})
	if r.is_empty():
		return
	_settings.call(&"set_value", SECTION, key, (r["slider"] as HSlider).value, true)
	if _settings.has_method(&"has_unsaved_changes") and bool(_settings.call(&"has_unsaved_changes")):
		_settings.call(&"save_now")


func refresh() -> void:
	for key: String in ["colorblind", "subtitle_size"]:
		var r: Dictionary = _rows.get(key, {})
		if not r.is_empty():
			ST.select_option_silent(r["option"], String(_sv_get(key, "")))
	var rs: Dictionary = _rows.get("colorblind_strength", {})
	if not rs.is_empty():
		ST.set_slider_silent(rs["slider"], float(_sv_get("colorblind_strength", 1.0)))
	for key2: String in ["subtitle_background", "reduce_shake", "high_contrast_hud"]:
		var r2: Dictionary = _rows.get(key2, {})
		if not r2.is_empty():
			ST.set_toggle_silent(r2["button"], bool(_sv_get(key2, false)))
	var rsub: Dictionary = _rows.get("subtitles", {})
	if not rsub.is_empty():
		ST.set_toggle_silent(rsub["button"], bool(_audio_get("subtitles", true)))
	_update_strength_state()
	_update_sample()
	if _preview != null:
		_preview.call(&"refresh")


## Resets the accessibility section only (the Subtitles mirror belongs to Audio and is left alone).
func reset_to_defaults() -> void:
	if _settings != null:
		_settings.call(&"reset_section", SECTION)
	refresh()


func first_focus() -> Control:
	return _first


func get_row(key: String) -> Dictionary:
	return _rows.get(key, {})
