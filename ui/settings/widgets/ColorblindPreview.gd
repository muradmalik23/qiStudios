extends PanelContainer
## Colorblind preview strip for the ACCESSIBILITY tab. Owner: Settings team.
## Shows every semantic HUD color (Settings.get_palette_color(role)) as a labelled swatch,
## plus a mock health/shield bar and an enemy-vs-ally marker pair, so players can judge
## whether the colors stay distinguishable with their mode + strength. The global
## post filter (Settings overlay CanvasLayer) is drawn on top of this widget too, so what
## you see here is exactly what the HUD will look like.
##
## Usage: var p = preload(".../ColorblindPreview.gd").new(); parent.add_child(p); p.setup(Settings)
## Refreshes itself on Settings.changed(accessibility/*); refresh() can also be called directly.

const ST := preload("res://ui/settings/SettingsTheme.gd")

const ROLES: Array = [
	["enemy", "Enemy"], ["ally", "Ally"], ["good", "Good"], ["bad", "Bad"], ["warning", "Warning"],
	["crit", "Crit"], ["shield", "Shield"], ["health", "Health"], ["objective", "Objective"],
]

var _settings: Node = null
var _swatches: Dictionary = {}   # role -> ColorRect
var _mock: Control = null
var _mode_label: Label = null


func _init() -> void:
	name = "ColorblindPreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override(&"panel", ST._sb(ST.BG_WELL, Color(1, 1, 1, 0.10), 1, 8, 20, 14))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override(&"separation", 12)
	add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	head.add_child(ST.make_label("PREVIEW", ST.FONT_HEADER, ST.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	_mode_label = ST.make_label("", ST.FONT_DESC, ST.TEXT_MUTED)
	head.add_child(_mode_label)

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override(&"separation", 10)
	vb.add_child(strip)
	for r: Array in ROLES:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override(&"separation", 4)
		var sw := ColorRect.new()
		sw.name = "Swatch_%s" % String(r[0])
		sw.custom_minimum_size = Vector2(0, 54)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(sw)
		var l := ST.make_label(String(r[1]), ST.FONT_DESC, ST.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(l)
		strip.add_child(cell)
		_swatches[String(r[0])] = sw

	_mock = Control.new()
	_mock.name = "HudMock"
	_mock.custom_minimum_size = Vector2(0, 120)
	_mock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mock.draw.connect(_draw_mock)
	vb.add_child(_mock)


func setup(settings: Node) -> void:
	_settings = settings
	if _settings != null and _settings.has_signal(&"changed") and not _settings.is_connected(&"changed", _on_settings_changed):
		_settings.connect(&"changed", _on_settings_changed)
	refresh()


func _on_settings_changed(section: StringName, _key: StringName, _value: Variant) -> void:
	if section == &"accessibility":
		refresh()


func color_for(role: String) -> Color:
	if _settings != null and _settings.has_method(&"get_palette_color"):
		return _settings.call(&"get_palette_color", StringName(role))
	return Color.WHITE


func get_swatch_color(role: String) -> Color:
	var sw: ColorRect = _swatches.get(role)
	return sw.color if sw != null else Color(0, 0, 0, 0)


func refresh() -> void:
	for role: String in _swatches.keys():
		(_swatches[role] as ColorRect).color = color_for(role)
	if _mode_label != null:
		var mode: String = "none"
		var strength: float = 1.0
		if _settings != null:
			mode = String(_settings.call(&"get_value", "accessibility", "colorblind"))
			strength = float(_settings.call(&"get_value", "accessibility", "colorblind_strength"))
		var names: Dictionary = {"none": "Standard palette", "protan": "Protanopia palette",
			"deutan": "Deuteranopia palette", "tritan": "Tritanopia palette"}
		_mode_label.text = String(names.get(mode, mode)) if mode == "none" else \
			"%s + filter %d%%" % [String(names.get(mode, mode)), roundi(strength * 100.0)]
	if _mock != null:
		_mock.queue_redraw()


func _draw_mock() -> void:
	var font: Font = _mock.get_theme_default_font()
	if font == null:
		font = ThemeDB.fallback_font
	var fs: int = ST.FONT_DESC
	var h: float = _mock.size.y
	# --- Health / shield bar (left) ---
	var x0: float = 0.0
	var bar_w: float = minf(520.0, _mock.size.x * 0.45)
	var y_sh: float = 22.0
	var y_hp: float = 62.0
	_mock.draw_string(font, Vector2(x0, y_sh - 4.0), "SHIELD", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ST.TEXT_MUTED)
	_mock.draw_rect(Rect2(x0 + 100.0, y_sh - 18.0, bar_w, 16.0), Color(1, 1, 1, 0.08))
	_mock.draw_rect(Rect2(x0 + 100.0, y_sh - 18.0, bar_w * 0.55, 16.0), color_for("shield"))
	_mock.draw_string(font, Vector2(x0, y_hp - 4.0), "HEALTH", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ST.TEXT_MUTED)
	_mock.draw_rect(Rect2(x0 + 100.0, y_hp - 22.0, bar_w, 22.0), Color(1, 1, 1, 0.08))
	_mock.draw_rect(Rect2(x0 + 100.0, y_hp - 22.0, bar_w * 0.72, 22.0), color_for("health"))
	# Low-health chunk + damage flash segment
	_mock.draw_rect(Rect2(x0 + 100.0 + bar_w * 0.72, y_hp - 22.0, bar_w * 0.10, 22.0), color_for("bad") * Color(1, 1, 1, 0.85))
	_mock.draw_string(font, Vector2(x0 + 100.0, h - 12.0), "-38  CRIT", HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 4, color_for("crit"))
	_mock.draw_string(font, Vector2(x0 + 260.0, h - 12.0), "+25 REPAIRED", HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 4, color_for("good"))
	# --- Enemy vs ally markers (right) ---
	var cx: float = x0 + 100.0 + bar_w + 120.0
	var cy: float = h * 0.42
	var enemy: Color = color_for("enemy")
	var ally: Color = color_for("ally")
	# Enemy: red(ish) diamond, ally: chevron. Shapes differ too (never rely on color alone).
	var d: float = 26.0
	var diamond := PackedVector2Array([Vector2(cx, cy - d), Vector2(cx + d, cy), Vector2(cx, cy + d), Vector2(cx - d, cy)])
	_mock.draw_colored_polygon(diamond, enemy)
	_mock.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(0, 0, 0, 0.8), 2.0, true)
	_mock.draw_string(font, Vector2(cx - 40.0, cy + d + 30.0), "ROBOT", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, enemy)
	var ax: float = cx + 170.0
	var chev := PackedVector2Array([Vector2(ax - d, cy - d * 0.6), Vector2(ax, cy + d * 0.7), Vector2(ax + d, cy - d * 0.6), Vector2(ax, cy - d * 0.05)])
	_mock.draw_colored_polygon(chev, ally)
	_mock.draw_polyline(PackedVector2Array([chev[0], chev[1], chev[2], chev[3], chev[0]]), Color(0, 0, 0, 0.8), 2.0, true)
	_mock.draw_string(font, Vector2(ax - 30.0, cy + d + 30.0), "SQUAD", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ally)
	# Objective + warning pips
	var ox: float = ax + 170.0
	_mock.draw_circle(Vector2(ox, cy), 18.0, color_for("objective"))
	_mock.draw_string(font, Vector2(ox - 36.0, cy + d + 30.0), "OBJECTIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color_for("objective"))
	var wx: float = ox + 170.0
	var tri := PackedVector2Array([Vector2(wx, cy - 22.0), Vector2(wx + 24.0, cy + 18.0), Vector2(wx - 24.0, cy + 18.0)])
	_mock.draw_colored_polygon(tri, color_for("warning"))
	_mock.draw_string(font, Vector2(wx - 40.0, cy + d + 30.0), "WARNING", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color_for("warning"))
