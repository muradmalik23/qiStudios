extends RefCounted
## BOILER DOWN front-end style kit (shared by every front-end / lobby / pause / results screen).
## Usage:  const FeStyle := preload("res://ui/frontend/FeStyle.gd")
## No class_name on purpose (see ARCHITECTURE §0.4).
##
## Visual language: near-black translucent panels with chamfered (45°) corners, thin 1–2 px
## lines, Purdue Old Gold (#CFB991) as the brand accent, Rush Gold (#DAAA00) for the
## "hot" state (hover/press/ready-to-go), off-white primary text, ChakraPetch type with wide
## tracking on uppercase labels. All state animations are < 150 ms.

# ---------------------------------------------------------------- palette
const GOLD := Color("#CFB991")          # Old Gold (brand)
const GOLD_HOT := Color("#DAAA00")      # Rush Gold (hover / press / primary CTA)
const GOLD_DIM := Color(0.81, 0.725, 0.569, 0.35)
const BLACK := Color("#0A0A0B")
const INK := Color("#121214")           # solid panel base
const PANEL := Color(0.055, 0.055, 0.063, 0.93)     # panel (near-opaque; backdrop must not bleed through text)
const PANEL_SOFT := Color(0.07, 0.07, 0.08, 0.80)
const MIN_FONT := 20          # min font px in 2560x1440 design space (~10 px at 720p, 15 px at 1080p)
const PANEL_HOVER := Color(0.11, 0.105, 0.09, 0.90)
const LINE := Color(1, 1, 1, 0.10)      # hairlines
const LINE_STRONG := Color(1, 1, 1, 0.22)
const TEXT := Color("#ECE8E1")          # primary text
const TEXT_DIM := Color("#9A968E")      # secondary text
const TEXT_MUTED := Color("#5E5B56")    # disabled / placeholder
const READY := Color("#5BE3A8")         # ready / connected / ally
const WARN := Color("#F2B33D")          # warning / mid ping
const ALERT := Color("#FF5A5F")         # error / disconnect / high ping
const INFO := Color("#7FB8FF")          # neutral info

## Player slot colors (Net.players[id].color is an index into this).
## MIRRORS ui/hud/HudStyle.gd PLAYER_COLORS (HUD is the source of truth; see
## docs/pve/requests/hud_to_frontend_cinematics_player_palette.md). Keep in sync.
const PLAYER_COLORS: Array[Color] = [
	Color("#4FFFD0"),  # 0 teal
	Color("#B98CFF"),  # 1 violet
	Color("#4FC3FF"),  # 2 sky
	Color("#B6FF4F"),  # 3 lime
	Color("#FFF3D6"),  # 4 warm white
]

# ---------------------------------------------------------------- metrics (2560x1440 design space)
const CHAMFER := 14          # px corner cut for panels
const CHAMFER_SMALL := 8
const ANIM_FAST := 0.08      # hover
const ANIM := 0.12           # press / state change (keep < 0.15)
const SAFE_MARGIN := 64

# ---------------------------------------------------------------- fonts
const FONT_DIR := "res://ui/frontend/fonts/"
const _WEIGHTS := {
	&"regular": "ChakraPetch-Regular.ttf",
	&"medium": "ChakraPetch-Medium.ttf",
	&"semibold": "ChakraPetch-SemiBold.ttf",
	&"bold": "ChakraPetch-Bold.ttf",
}
static var _font_cache: Dictionary = {}
static var _theme_cache: Theme = null


## Returns a ChakraPetch Font for weight (&"regular", &"medium", &"semibold", &"bold").
## Works both when the .ttf has been imported (load()) and when it has not (raw dynamic load),
## so a freshly-added font never breaks a run that happened before `--import`.
static func font(weight: StringName = &"semibold") -> Font:
	if _font_cache.has(weight):
		return _font_cache[weight]
	var file_name: String = _WEIGHTS.get(weight, _WEIGHTS[&"semibold"])
	var path := FONT_DIR + file_name
	var f: Font = null
	if ResourceLoader.exists(path):
		f = load(path) as Font
	if f == null and FileAccess.file_exists(path):
		var ff := FontFile.new()
		if ff.load_dynamic_font(path) == OK:
			f = ff
	if f == null:
		f = ThemeDB.fallback_font
	if f is FontFile:
		(f as FontFile).antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		(f as FontFile).hinting = TextServer.HINTING_LIGHT
		(f as FontFile).subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_font_cache[weight] = f
	return f


## A FontVariation with extra letter spacing (Valorant-like tracking for uppercase labels).
static func tracked(weight: StringName = &"semibold", spacing_px: int = 3) -> Font:
	var key := StringName("%s_t%d" % [weight, spacing_px])
	if _font_cache.has(key):
		return _font_cache[key]
	var fv := FontVariation.new()
	fv.base_font = font(weight)
	fv.spacing_glyph = spacing_px
	_font_cache[key] = fv
	return fv


# ---------------------------------------------------------------- style boxes
## Chamfered flat box. `cuts` = [tl, tr, br, bl] chamfer sizes (0 = square corner).
## StyleBoxFlat with corner_detail = 1 renders corners as straight 45° cuts.
static func box(bg: Color, border: Color = Color(0, 0, 0, 0), border_w: int = 0,
		cuts: Array = [CHAMFER, 0, CHAMFER, 0], pad: Vector4 = Vector4(16, 10, 16, 10)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.corner_detail = 1
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 1.0
	sb.corner_radius_top_left = int(cuts[0])
	sb.corner_radius_top_right = int(cuts[1])
	sb.corner_radius_bottom_right = int(cuts[2])
	sb.corner_radius_bottom_left = int(cuts[3])
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


static func panel_box(alpha: float = 0.93, border: Color = LINE) -> StyleBoxFlat:
	var c := PANEL
	c.a = alpha
	return box(c, border, 1, [CHAMFER, 0, CHAMFER, 0], Vector4(28, 24, 28, 24))


static func empty_box() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()


# ---------------------------------------------------------------- theme
## Project-wide front-end Theme (fonts + default controls). Apply to a root Control:
##   root.theme = FeStyle.theme()
static func theme() -> Theme:
	if _theme_cache != null:
		return _theme_cache
	var t := Theme.new()
	t.default_font = font(&"medium")
	t.default_font_size = 26

	# Label
	t.set_color("font_color", "Label", TEXT)
	t.set_font("font", "Label", font(&"medium"))
	t.set_font_size("font_size", "Label", 26)

	# Button (base look; FeButton adds animation on top)
	t.set_font("font", "Button", tracked(&"semibold", 3))
	t.set_font_size("font_size", "Button", 28)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", BLACK)
	t.set_color("font_pressed_color", "Button", BLACK)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_hover_pressed_color", "Button", BLACK)
	t.set_color("font_disabled_color", "Button", TEXT_MUTED)
	var pad := Vector4(28, 14, 28, 14)
	t.set_stylebox("normal", "Button", box(PANEL_SOFT, LINE_STRONG, 1, [CHAMFER_SMALL, 0, CHAMFER_SMALL, 0], pad))
	t.set_stylebox("hover", "Button", box(GOLD, GOLD, 1, [CHAMFER_SMALL, 0, CHAMFER_SMALL, 0], pad))
	t.set_stylebox("pressed", "Button", box(GOLD_HOT, GOLD_HOT, 1, [CHAMFER_SMALL, 0, CHAMFER_SMALL, 0], pad))
	t.set_stylebox("hover_pressed", "Button", box(GOLD_HOT, GOLD_HOT, 1, [CHAMFER_SMALL, 0, CHAMFER_SMALL, 0], pad))
	t.set_stylebox("disabled", "Button", box(Color(0.06, 0.06, 0.07, 0.5), LINE, 1, [CHAMFER_SMALL, 0, CHAMFER_SMALL, 0], pad))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), GOLD_HOT, 2, [CHAMFER_SMALL, 0, CHAMFER_SMALL, 0], pad))

	# LineEdit
	t.set_font("font", "LineEdit", font(&"medium"))
	t.set_font_size("font_size", "LineEdit", 28)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_MUTED)
	t.set_color("caret_color", "LineEdit", GOLD_HOT)
	t.set_color("selection_color", "LineEdit", Color(GOLD_HOT, 0.35))
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.55), LINE_STRONG, 1, [0, CHAMFER_SMALL, 0, CHAMFER_SMALL], Vector4(18, 12, 18, 12)))
	t.set_stylebox("focus", "LineEdit", box(Color(0, 0, 0, 0), GOLD, 2, [0, CHAMFER_SMALL, 0, CHAMFER_SMALL], Vector4(18, 12, 18, 12)))
	t.set_stylebox("read_only", "LineEdit", box(Color(0, 0, 0, 0.35), LINE, 1, [0, CHAMFER_SMALL, 0, CHAMFER_SMALL], Vector4(18, 12, 18, 12)))

	# OptionButton / PopupMenu
	t.set_font("font", "OptionButton", tracked(&"semibold", 2))
	t.set_font_size("font_size", "OptionButton", 26)
	t.set_font("font", "PopupMenu", font(&"medium"))
	t.set_font_size("font_size", "PopupMenu", 26)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", BLACK)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.05, 0.05, 0.06, 0.97), GOLD_DIM, 1, [0, 0, CHAMFER_SMALL, 0], Vector4(6, 6, 6, 6)))
	t.set_stylebox("hover", "PopupMenu", box(GOLD, Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(10, 6, 10, 6)))

	# Panels
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())

	# Tooltip
	t.set_font("font", "TooltipLabel", font(&"medium"))
	t.set_font_size("font_size", "TooltipLabel", 22)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.03, 0.03, 0.035, 0.96), GOLD, 1, [0, 0, CHAMFER_SMALL, 0], Vector4(14, 10, 14, 10)))

	# Scrollbars (thin, gold grabber)
	var sb_bg := box(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(3, 3, 3, 3))
	var sb_grab := box(GOLD_DIM, Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(3, 3, 3, 3))
	var sb_grab_h := box(GOLD, Color(0, 0, 0, 0), 0, [0, 0, 0, 0], Vector4(3, 3, 3, 3))
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, sb_bg)
		t.set_stylebox("grabber", sb_type, sb_grab)
		t.set_stylebox("grabber_highlight", sb_type, sb_grab_h)
		t.set_stylebox("grabber_pressed", sb_type, sb_grab_h)

	# CheckBox / CheckButton text
	t.set_font("font", "CheckBox", font(&"medium"))
	t.set_font_size("font_size", "CheckBox", 26)
	t.set_color("font_color", "CheckBox", TEXT)

	_theme_cache = t
	return t


# ---------------------------------------------------------------- label helpers
## Uppercase tracked label ("kicker" / section header).
static func kicker(text: String, size: int = 20, color: Color = GOLD, spacing: int = 4) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", tracked(&"semibold", spacing))
	l.add_theme_font_size_override("font_size", maxi(size, MIN_FONT))
	l.add_theme_color_override("font_color", color)
	return l


static func label(text: String, size: int = 26, weight: StringName = &"medium", color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", maxi(size, MIN_FONT))
	l.add_theme_color_override("font_color", color)
	return l


## THE standard key hint (keycap + action), used by every screen's footer so hints look identical.
## e.g. FeStyle.keycap("ESC", "Back")
static func keycap(key: String, what: String = "") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Keycap"
	h.add_theme_constant_override("separation", 10)
	var kp := PanelContainer.new()
	kp.add_theme_stylebox_override("panel", box(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.30), 1,
		[0, 0, 0, 0], Vector4(10, 2, 10, 2)))
	kp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kp.add_child(kicker(key, MIN_FONT, TEXT, 2))
	h.add_child(kp)
	if what != "":
		var l := kicker(what, MIN_FONT, TEXT_DIM, 3)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(l)
	return h


static func heading(text: String, size: int = 64, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_font_override("font", tracked(&"bold", 2))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func ping_color(ms: int) -> Color:
	if ms < 0:
		return TEXT_MUTED
	if ms < 60:
		return READY
	if ms < 120:
		return WARN
	return ALERT


static func player_color(idx: int) -> Color:
	if idx < 0:
		return TEXT_MUTED
	return PLAYER_COLORS[idx % PLAYER_COLORS.size()]


## Thin horizontal hairline.
static func hairline(color: Color = LINE, height: int = 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
