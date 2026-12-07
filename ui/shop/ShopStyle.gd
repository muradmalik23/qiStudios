extends RefCounted
## Visual language for the rest-stop shop (REST STOPS team, ui worker).
## Dark translucent glass, Purdue old gold + black, per-stop accent colour.
## All helpers are static; no class_name (use preload).

const GOLD := Color("#CFB991")
const GOLD_BRIGHT := Color("#EBD99F")
const GOLD_DEEP := Color("#8E6F3E")
const INK := Color("#0B0B0D")
const GLASS := Color(0.055, 0.057, 0.066, 0.90)
const GLASS_LIGHT := Color(0.11, 0.115, 0.13, 0.86)
const GLASS_HOVER := Color(0.16, 0.16, 0.18, 0.92)
const LINE := Color(1, 1, 1, 0.08)
const TEXT := Color("#F2EFE8")
const TEXT_DIM := Color(0.74, 0.73, 0.70)
const TEXT_MUTED := Color(0.52, 0.52, 0.52)
const GOOD := Color("#5BE38A")
const BAD := Color("#FF5A5F")
const WARN := Color("#FFB547")

const TIER_NAMES := ["Freshman", "Sophomore", "Junior", "Senior", "Grad Student"]
const TIER_RARITY := ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
const TIER_COLORS := [Color("#E9E9EC"), Color("#5BD86A"), Color("#46A8FF"), Color("#B966FF"), Color("#FFC53D")]

const FS_HUGE := 44
const FS_TITLE := 30
const FS_H2 := 23
const FS_BODY := 18
const FS_SMALL := 15
const FS_TINY := 13

static var _fonts: Dictionary = {}


static func tier_color(tier: int) -> Color:
	return TIER_COLORS[clampi(tier, 0, TIER_COLORS.size() - 1)]


static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, TIER_NAMES.size() - 1)]


static func hex(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback


## Picks a readable accent from stop colours (avoid near-black / near-white accents on glass).
static func readable_accent(c: Color) -> Color:
	var l := c.get_luminance()
	if l < 0.18:
		return c.lightened(0.45)
	return c


static func font(weight: int = 400, condensed: bool = false, italic: bool = false) -> Font:
	var key := "%d|%s|%s" % [weight, condensed, italic]
	if _fonts.has(key):
		return _fonts[key]
	# Project-wide typography (frontend_to_shop_chakra_font.md): Chakra Petch via FeStyle.
	const FE_PATH := "res://ui/frontend/FeStyle.gd"
	if ResourceLoader.exists(FE_PATH):
		var fe: Script = load(FE_PATH)
		if fe != null and fe.has_method(&"font"):
			var wname: StringName = &"bold" if weight >= 700 else (&"semibold" if weight >= 600 else (&"medium" if weight >= 500 else &"regular"))
			var base: Variant = fe.call(&"font", wname)
			if base is Font:
				var out: Font = base
				if italic:
					var fv := FontVariation.new()
					fv.base_font = base
					fv.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.2, 1), Vector2.ZERO)
					out = fv
				_fonts[key] = out
				return out
	var f := SystemFont.new()
	if condensed:
		f.font_names = PackedStringArray(["Bahnschrift", "Arial Narrow", "Roboto Condensed", "DejaVu Sans Condensed", "Segoe UI", "Arial"])
		f.font_stretch = 75
	else:
		f.font_names = PackedStringArray(["Segoe UI", "Bahnschrift", "Roboto", "Helvetica Neue", "DejaVu Sans", "Arial"])
	f.font_weight = weight
	f.font_italic = italic
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	f.hinting = TextServer.HINTING_LIGHT
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	f.multichannel_signed_distance_field = false
	f.allow_system_fallback = true
	_fonts[key] = f
	return f


static func display_font() -> Font:
	return font(700, true)


static func panel(bg: Color = GLASS, radius: int = 10, border: Color = LINE, border_w: int = 1, pad: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.anti_aliasing = true
	s.anti_aliasing_size = 1.0
	if pad > 0:
		s.set_content_margin_all(pad)
	return s


static func shadowed(s: StyleBoxFlat, size: int = 18, a: float = 0.55) -> StyleBoxFlat:
	s.shadow_color = Color(0, 0, 0, a)
	s.shadow_size = size
	s.shadow_offset = Vector2(0, 6)
	return s


static func label(text: String, size: int = FS_BODY, col: Color = TEXT, weight: int = 400, condensed: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight, condensed))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func outline(l: Control, size: int = 4, col: Color = Color(0, 0, 0, 0.8)) -> void:
	l.add_theme_constant_override("outline_size", size)
	l.add_theme_color_override("font_outline_color", col)


static func rich(size: int = FS_BODY, col: Color = TEXT) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("normal_font", font(400))
	r.add_theme_font_override("bold_font", font(700))
	r.add_theme_font_override("italics_font", font(400, false, true))
	r.add_theme_font_override("bold_italics_font", font(700, false, true))
	for k in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
		r.add_theme_font_size_override(k, size)
	r.add_theme_color_override("default_color", col)
	return r


static func fmt_int(n: int) -> String:
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" if neg else "") + out


## Base theme: fonts, buttons, scrollbars, focus ring.
static func build_theme(accent: Color) -> Theme:
	var t := Theme.new()
	t.default_font = font(400)
	t.default_font_size = FS_BODY
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.5, 0.5))
	t.set_font("font", "Button", font(700, true))
	t.set_font_size("font_size", "Button", FS_BODY)
	var normal := panel(GLASS_LIGHT, 6, LINE, 1, 10)
	var hover := panel(GLASS_HOVER, 6, Color(GOLD, 0.55), 1, 10)
	var pressed := panel(GOLD, 6, GOLD_BRIGHT, 1, 10)
	var disabled := panel(Color(0.08, 0.08, 0.09, 0.8), 6, Color(1, 1, 1, 0.04), 1, 10)
	var focus := panel(Color(0, 0, 0, 0), 7, GOLD_BRIGHT, 2)
	focus.draw_center = false
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", focus)
	# scrollbars: slim gold thumb
	var sb_bg := panel(Color(1, 1, 1, 0.04), 3)
	sb_bg.content_margin_left = 3
	sb_bg.content_margin_right = 3
	var grab := panel(Color(GOLD, 0.45), 3)
	var grab_h := panel(Color(GOLD, 0.8), 3)
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, sb_bg)
		t.set_stylebox("grabber", cls, grab)
		t.set_stylebox("grabber_highlight", cls, grab_h)
		t.set_stylebox("grabber_pressed", cls, grab_h)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_stylebox("panel", "TooltipPanel", panel(Color(0.04, 0.04, 0.05, 0.96), 6, Color(accent, 0.5), 1, 8))
	return t
