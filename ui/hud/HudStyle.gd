extends RefCounted
## BOILER DOWN HUD — shared visual language (original art).
## Usage (no class_name):  const HS := preload("res://ui/hud/HudStyle.gd")
## All sizes are authored in the 2560x1440 reference canvas (project stretch = canvas_items/expand),
## so 1080p is an automatic 0.75x scale. Keep numbers >= 36 px and labels >= 18 px at 1440p.

# ---------------------------------------------------------------- palette
const C_TEXT := Color("#ECE8E1")          # off-white primary text
const C_TEXT_DIM := Color(0.925, 0.91, 0.88, 0.8)
const C_PANEL := Color(0.035, 0.045, 0.06, 0.76)   # translucent dark panel
const C_PANEL_SOLID := Color(0.035, 0.045, 0.06, 0.86)
const C_PANEL_EDGE := Color(1, 1, 1, 0.14)
const C_ACCENT := Color("#CFB991")        # Purdue "Boilermaker gold" (brand accent)
const C_ACCENT_HOT := Color("#FFC94A")
const C_ALLY := Color("#4FFFD0")          # ally teal
const C_ENEMY := Color("#FF4655")         # enemy / damage red
const C_HEALTH := Color("#F2F2EE")        # hp bar (near white, Apex-style)
const C_HEALTH_LOW := Color("#FF4655")
const C_HEAL := Color("#5CFF8A")
const C_SHIELD := Color("#46B4FF")
const C_WARN := Color("#FFB020")
const C_CRIT := Color("#FFD23F")
const C_DOWNED := Color("#FF6A3D")
const C_DEAD := Color(0.55, 0.55, 0.58, 1.0)
const C_LIBERATED := Color("#CFB991")
const C_CONTESTED := Color("#FF8A3D")
const C_LOCKED := Color("#D23C4B")

## Shield / rarity tiers (Freshman..Grad Student) — white/green/blue/purple/gold (GDD rarity table).
const TIER_COLORS := [Color("#E6E6E6"), Color("#5CD65C"), Color("#3FA2FF"), Color("#B65CFF"), Color("#FFC233")]
const TIER_NAMES := ["FRESHMAN", "SOPHOMORE", "JUNIOR", "SENIOR", "GRAD STUDENT"]

## 5 player colors (lobby color index) — distinct under all three colorblind modes.
## Avoids red/orange/gold/pink, which mean damage, enemies, rarity and low health.
const PLAYER_COLORS := [Color("#4FFFD0"), Color("#B98CFF"), Color("#4FC3FF"), Color("#B6FF4F"), Color("#FFF3D6")]

const SAFE_MARGIN := 32.0                  # px at 1440p
const CHAMFER := 10.0

# ---------------------------------------------------------------- accessibility state
static var colorblind: String = "none"     # none|protan|deutan|tritan
static var high_contrast: bool = false
static var draw_count: int = 0             # perf probe: widget redraws (incremented by HudWidget on NOTIFICATION_DRAW)

static func tier_color(tier: int) -> Color:
	var t := clampi(tier, 0, TIER_COLORS.size() - 1)
	var c: Color = TIER_COLORS[t]
	if colorblind == "tritan" and t == 2:
		c = Color("#2FD3FF")
	elif (colorblind == "protan" or colorblind == "deutan") and t == 1:
		c = Color("#48E0C8")  # green -> teal so it separates from gold/white
	return c

static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, TIER_NAMES.size() - 1)]

static func player_color(idx: int) -> Color:
	return PLAYER_COLORS[posmod(idx, PLAYER_COLORS.size())]

## Semantic colors routed through the colorblind setting.
static func sem(name: StringName) -> Color:
	var red_green := colorblind == "protan" or colorblind == "deutan"
	match name:
		&"enemy", &"damage":
			return Color("#FF8C1A") if red_green else C_ENEMY
		&"heal", &"good":
			return Color("#3FA2FF") if red_green else C_HEAL
		&"shield":
			return Color("#46B4FF") if colorblind != "tritan" else Color("#E0E0FF")
		&"crit":
			return C_CRIT
		&"ally":
			return C_ALLY
		&"warn":
			return C_WARN
		&"downed":
			return Color("#FFD23F") if red_green else C_DOWNED
		&"liberated":
			return C_LIBERATED
		&"contested":
			return Color("#FF5FA2") if red_green else C_CONTESTED
		&"locked":
			return Color("#8C5CFF") if red_green else C_LOCKED
	return C_TEXT

static func panel_color() -> Color:
	return C_PANEL_SOLID if high_contrast else C_PANEL

static func text_color() -> Color:
	return Color.WHITE if high_contrast else C_TEXT

static func dim_color() -> Color:
	return Color(1, 1, 1, 0.85) if high_contrast else C_TEXT_DIM

# ---------------------------------------------------------------- fonts
static var _fonts: Dictionary = {}

## weight: &"bold" | &"semibold" | &"medium" | &"regular" | &"mono"
static func font(weight: StringName = &"semibold") -> Font:
	if _fonts.has(weight):
		return _fonts[weight]
	var file := "ChakraPetch-SemiBold.ttf"
	match weight:
		&"bold": file = "ChakraPetch-Bold.ttf"
		&"medium": file = "ChakraPetch-Medium.ttf"
		&"regular": file = "ChakraPetch-Regular.ttf"
		&"mono": file = "ChakraPetch-SemiBold.ttf"
	# One typographic identity: use the front-end's FeStyle Chakra Petch (shared cache/settings) when
	# available; fall back to the HUD's own copy of the same files, then Godot's default.
	var f: Font = _fe_font(weight)
	if f == null:
		f = _load_font("res://ui/hud/fonts/" + file)
	if f == null:
		f = ThemeDB.fallback_font
	_fonts[weight] = f
	return f

const _FE_STYLE_PATH := "res://ui/frontend/FeStyle.gd"

static func _fe_font(weight: StringName) -> Font:
	if weight == &"mono":
		weight = &"semibold"
	if not ResourceLoader.exists(_FE_STYLE_PATH):
		return null
	var fs = load(_FE_STYLE_PATH)
	if fs == null or not (fs is GDScript) or not (fs as GDScript).can_instantiate():
		return null
	var f = fs.font(weight)
	if f is Font and f != ThemeDB.fallback_font:
		return f
	return null

static func _load_font(path: String) -> Font:
	var ff: FontFile = null
	if ResourceLoader.exists(path):
		var r = ResourceLoader.load(path)
		if r is FontFile:
			ff = r
	if ff == null and FileAccess.file_exists(path):
		ff = FontFile.new()
		if ff.load_dynamic_font(path) != OK:
			ff = null
	if ff == null:
		return null
	ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	ff.hinting = TextServer.HINTING_LIGHT
	ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	ff.generate_mipmaps = true
	return ff

# ---------------------------------------------------------------- drawing helpers (call from _draw)
## Chamfered rect polygon. cuts = [tl, tr, br, bl] chamfer sizes.
static func chamfer_poly(r: Rect2, cuts: Array = [0.0, CHAMFER, 0.0, CHAMFER]) -> PackedVector2Array:
	var p := PackedVector2Array()
	var tl: float = cuts[0]; var tr: float = cuts[1]; var br: float = cuts[2]; var bl: float = cuts[3]
	var a := r.position; var b := r.end
	p.append(Vector2(a.x + tl, a.y))
	p.append(Vector2(b.x - tr, a.y))
	if tr > 0.0: p.append(Vector2(b.x, a.y + tr))
	p.append(Vector2(b.x, b.y - br))
	if br > 0.0: p.append(Vector2(b.x - br, b.y))
	p.append(Vector2(a.x + bl, b.y))
	if bl > 0.0: p.append(Vector2(a.x, b.y - bl))
	p.append(Vector2(a.x, a.y + tl))
	return p

## Draws a translucent chamfered panel with a hairline edge and optional accent strip on the left.
static func draw_panel(ci: CanvasItem, r: Rect2, cuts: Array = [0.0, CHAMFER, 0.0, CHAMFER], accent: Color = Color(0, 0, 0, 0), fill: Color = Color(0, 0, 0, 0)) -> void:
	var poly := chamfer_poly(r, cuts)
	var f := fill if fill.a > 0.0 else panel_color()
	ci.draw_colored_polygon(poly, f)
	var edge := poly.duplicate()
	edge.append(poly[0])
	ci.draw_polyline(edge, Color(1, 1, 1, 0.32) if high_contrast else C_PANEL_EDGE, 1.5, true)
	if accent.a > 0.0:
		ci.draw_rect(Rect2(r.position.x, r.position.y + cuts[0], 4.0, r.size.y - cuts[0] - cuts[3]), accent)

## Parallelogram (slanted) bar fill — used for health/shield segments. skew in px (positive leans right).
static func slant_rect(r: Rect2, skew: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + skew, r.position.y), Vector2(r.end.x + skew, r.position.y),
		Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)])

## Text with a soft dark outline/shadow for readability over bright skies.
static func draw_text(ci: CanvasItem, pos: Vector2, text: String, size: int, color: Color = Color(0, 0, 0, 0), weight: StringName = &"semibold", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, outline: int = -1) -> void:
	var f := font(weight)
	var c := color if color.a > 0.0 else text_color()
	var o := outline if outline >= 0 else (6 if high_contrast else 4)
	if o > 0:
		ci.draw_string_outline(f, pos, text, align, width, size, o, Color(0, 0, 0, 0.55 * c.a))
	ci.draw_string(f, pos, text, align, width, size, c)

static func text_width(text: String, size: int, weight: StringName = &"semibold") -> float:
	return font(weight).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## Uppercase label with letter tracking (draws char by char).
## PERF: all outlines first, then all fills. Outline and fill glyphs live on different font-cache textures,
## so the old interleaved order broke the canvas batch twice per character (~2 draw calls per glyph).
static func draw_label(ci: CanvasItem, pos: Vector2, text: String, size: int = 18, color: Color = Color(0, 0, 0, 0), tracking: float = 0.08, weight: StringName = &"semibold") -> float:
	var f := font(weight)
	var c := color if color.a > 0.0 else dim_color()
	var x := pos.x
	var t := text.to_upper()
	var oc := Color(0, 0, 0, 0.45 * c.a)
	var xs := PackedFloat32Array()
	xs.resize(t.length())
	for i in t.length():
		var ch := t[i]
		xs[i] = x
		ci.draw_string_outline(f, Vector2(x, pos.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, oc)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * tracking
	for i in t.length():
		ci.draw_string(f, Vector2(xs[i], pos.y), t[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)
	return x - pos.x

static func label_width(text: String, size: int = 18, tracking: float = 0.08, weight: StringName = &"semibold") -> float:
	var f := font(weight)
	var w := 0.0
	var t := text.to_upper()
	for i in t.length():
		w += f.get_string_size(t[i], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + size * tracking
	return w

## Key-cap glyph (e.g. "E", "Q", "LMB") — small chamfered box with the key text.
static func draw_keycap(ci: CanvasItem, center: Vector2, key: String, size: int = 18, color: Color = Color(0, 0, 0, 0)) -> Rect2:
	var w := maxf(text_width(key, size, &"bold") + 14.0, size + 12.0)
	var h := size + 10.0
	var r := Rect2(center - Vector2(w, h) * 0.5, Vector2(w, h))
	var c := color if color.a > 0.0 else text_color()
	ci.draw_colored_polygon(chamfer_poly(r, [0.0, 4.0, 0.0, 4.0]), Color(c.r, c.g, c.b, 0.92))
	draw_text(ci, Vector2(r.position.x, r.position.y + h * 0.5 + size * 0.36), key, size, Color(0.04, 0.05, 0.06), &"bold", HORIZONTAL_ALIGNMENT_CENTER, w, 0)
	return r

## Ring/arc progress (0..1) clockwise from 12 o'clock.
static func draw_ring(ci: CanvasItem, center: Vector2, radius: float, progress: float, width: float, color: Color, bg: Color = Color(0, 0, 0, 0.45)) -> void:
	if bg.a > 0.0:
		ci.draw_arc(center, radius, 0.0, TAU, 64, bg, width, true)
	var p := clampf(progress, 0.0, 1.0)
	if p > 0.001:
		ci.draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * p, maxi(8, int(64 * p)), color, width, true)

## Pie "cooldown sweep" (filled wedge) covering the remaining fraction.
static func draw_sweep(ci: CanvasItem, center: Vector2, radius: float, remaining: float, color: Color) -> void:
	var p := clampf(remaining, 0.0, 1.0)
	if p <= 0.001:
		return
	var pts := PackedVector2Array([center])
	var n := maxi(6, int(48 * p))
	var a0 := -PI * 0.5
	for i in n + 1:
		var a := a0 + TAU * p * float(i) / float(n)
		pts.append(center + Vector2(cos(a), sin(a)) * radius)
	ci.draw_colored_polygon(pts, color)

## Accessor that tolerates Objects/Dictionaries/missing values.
static func g(src, key: String, def = null):
	if src == null:
		return def
	if src is Dictionary:
		return src.get(key, def)
	if src is Object:
		var v = src.get(key)
		return def if v == null else v
	return def

## Fork-and-knife glyph (rest stop / dining court icon). s = icon height in px. [map/compass team]
static func draw_fork_knife(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	var fx := c.x - s * 0.2
	var kx := c.x + s * 0.2
	var top := c.y - s * 0.5
	var w := maxf(1.2, s * 0.085)
	# fork: three tines, a yoke and a handle
	for i in 3:
		var tx := fx + (float(i) - 1.0) * s * 0.11
		ci.draw_rect(Rect2(tx - w * 0.45, top, w * 0.9, s * 0.34), color)
	ci.draw_colored_polygon(PackedVector2Array([
		Vector2(fx - s * 0.155, top + s * 0.3), Vector2(fx + s * 0.155, top + s * 0.3),
		Vector2(fx + s * 0.09, top + s * 0.46), Vector2(fx - s * 0.09, top + s * 0.46)]), color)
	ci.draw_rect(Rect2(fx - w * 0.6, top + s * 0.44, w * 1.2, s * 0.56), color)
	# knife: curved blade on the right side, straight spine, handle
	var blade := PackedVector2Array([Vector2(kx - w * 0.6, top + s * 0.02)])
	for i in 7:
		var a := float(i) / 6.0
		blade.append(Vector2(kx - w * 0.6 + sin(a * PI * 0.5 + 0.2) * s * 0.17, top + s * 0.02 + a * s * 0.5))
	blade.append(Vector2(kx - w * 0.6, top + s * 0.54))
	ci.draw_colored_polygon(blade, color)
	ci.draw_rect(Rect2(kx - w * 0.6, top + s * 0.5, w * 1.2, s * 0.5), color)

## Fill colour for a map/compass objective marker by kind. [map/compass team]
static func marker_kind_color(kind: String) -> Color:
	match kind.to_lower():
		"boss": return sem(&"enemy")
		"extraction", "extract": return sem(&"heal")
	return C_ACCENT_HOT

## Glyph inside an objective marker: short labels (<=2 chars) as text, else an icon per kind
## (train / extraction / boss), else the label's first letter. s = glyph height in px. [map/compass team]
static func draw_marker_glyph(ci: CanvasItem, c: Vector2, kind: String, label: String, s: float, color: Color) -> void:
	var k := kind.to_lower()
	var lbl := label.strip_edges()
	if lbl.length() <= 2 and lbl != "" and k != "boss" and k != "train" and not k.begins_with("extract"):
		draw_text(ci, Vector2(c.x - s, c.y + s * 0.36), lbl.to_upper(), int(round(s)), color, &"bold", HORIZONTAL_ALIGNMENT_CENTER, s * 2.0, 0)
		return
	var h := s * 0.5
	match k:
		"train":
			# boxy locomotive: body, chimney, two wheels
			ci.draw_rect(Rect2(c.x - h * 0.85, c.y - h * 0.62, h * 1.7, h * 0.95), color)
			ci.draw_rect(Rect2(c.x - h * 0.85, c.y - h * 0.95, h * 0.55, h * 0.4), color)
			ci.draw_circle(c + Vector2(-h * 0.45, h * 0.52), h * 0.26, color)
			ci.draw_circle(c + Vector2(h * 0.45, h * 0.52), h * 0.26, color)
			return
		"boss":
			var sk := PackedVector2Array([c + Vector2(-h, -h * 0.75), c + Vector2(-h * 0.45, -h * 0.3), c + Vector2(0, -h), c + Vector2(h * 0.45, -h * 0.3), c + Vector2(h, -h * 0.75), c + Vector2(h * 0.72, h * 0.6), c + Vector2(-h * 0.72, h * 0.6)])
			ci.draw_colored_polygon(sk, color)
			return
	if k.begins_with("extract"):
		# upward arrow over a landing bar
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -h), c + Vector2(h * 0.8, -h * 0.1), c + Vector2(h * 0.3, -h * 0.1), c + Vector2(h * 0.3, h * 0.35), c + Vector2(-h * 0.3, h * 0.35), c + Vector2(-h * 0.3, -h * 0.1), c + Vector2(-h * 0.8, -h * 0.1)]), color)
		ci.draw_rect(Rect2(c.x - h * 0.8, c.y + h * 0.55, h * 1.6, h * 0.3), color)
		return
	var first := lbl.left(1).to_upper() if lbl != "" else ""
	if first == "":
		ci.draw_circle(c, s * 0.18, color)
	else:
		draw_text(ci, Vector2(c.x - s, c.y + s * 0.36), first, int(round(s)), color, &"bold", HORIZONTAL_ALIGNMENT_CENTER, s * 2.0, 0)

## Label for the first key/mouse binding of an InputMap action (e.g. "E", "LMB", "SPACE").
## Fallback: `fallback`, then "E" for interact, then the action name upper-cased.
static func key_label_for_action(action: StringName, fallback := "") -> String:
	if InputMap.has_action(action):
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey:
				var k := ev as InputEventKey
				var code: int = k.keycode
				if code == 0 and k.physical_keycode != 0:
					code = k.physical_keycode
					if DisplayServer.get_name() != "headless":
						var mapped := DisplayServer.keyboard_get_keycode_from_physical(k.physical_keycode)
						if mapped != 0:
							code = mapped
				if code != 0:
					var s := OS.get_keycode_string(code)
					if s != "":
						return s.to_upper()
			elif ev is InputEventMouseButton:
				match (ev as InputEventMouseButton).button_index:
					MOUSE_BUTTON_LEFT:
						return "LMB"
					MOUSE_BUTTON_RIGHT:
						return "RMB"
					MOUSE_BUTTON_MIDDLE:
						return "MMB"
					MOUSE_BUTTON_XBUTTON1:
						return "M4"
					MOUSE_BUTTON_XBUTTON2:
						return "M5"
					MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
						return "WHEEL"
	if fallback != "":
		return fallback
	if action == &"interact":
		return "E"
	return String(action).to_upper()
