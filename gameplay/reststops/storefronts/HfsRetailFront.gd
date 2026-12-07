extends RefCounted
## HFS retail rest-stop storefronts (REST STOPS team, art-retail).
## Styles: on_the_go, petes_za, onebowl, sushi_boss, burrow, famous_franks, scoops, harrison_grill (+ generic fallback).
## API (CONTRACT §5): static func build(parent: Node3D, stop: Dictionary) -> Dictionary (local anchors).
## Local frame: origin = entrance at ground, facade plane z=0, interior -Z, patio +Z.
## Only facade dressing (z in [0,0.6]) + outdoor service area (z in [0.6,14], x in [-10,10]) is built here.
## Also hosts shared art helpers (merged-mesh builder, measured Label3D fitting, fonts, apocalypse dressing)
## reused by FoodHallFront.gd / BusStopProp.gd.

const Kit := preload("res://gameplay/reststops/storefronts/StorefrontKit.gd")

const METAL := Color(0.16, 0.16, 0.18)
const STEEL := Color(0.62, 0.64, 0.67)
const SANDBAG := Color(0.55, 0.49, 0.36)
const PLYWOOD := Color(0.72, 0.58, 0.38)
const SPRAY_RED := Color(0.86, 0.1, 0.08)

static var _mesh_cache: Dictionary = {}
static var _font_cache: Dictionary = {}

const FONT_SPECS := {
	"black": {"names": ["Segoe UI Black", "Arial Black", "Impact", "sans-serif"], "weight": 900, "italic": false},
	"black_italic": {"names": ["Segoe UI Black", "Arial Black", "sans-serif"], "weight": 900, "italic": true},
	"impact": {"names": ["Impact", "Haettenschweiler", "Arial Black", "sans-serif"], "weight": 700, "italic": false},
	"round": {"names": ["Cooper Black", "Segoe UI Black", "Arial Rounded MT Bold", "sans-serif"], "weight": 800, "italic": false},
	"serif": {"names": ["Georgia", "Cambria", "Times New Roman", "serif"], "weight": 700, "italic": false},
	"serif_caps": {"names": ["Palatino Linotype", "Book Antiqua", "Georgia", "serif"], "weight": 700, "italic": false},
	"slab": {"names": ["Rockwell Extra Bold", "Rockwell", "Georgia", "serif"], "weight": 800, "italic": false},
	"hand": {"names": ["Ink Free", "Segoe Print", "Comic Sans MS", "sans-serif"], "weight": 700, "italic": false},
	"script": {"names": ["Segoe Script", "Gabriola", "Brush Script MT", "cursive"], "weight": 700, "italic": false},
	"clean": {"names": ["Bahnschrift", "Segoe UI", "Arial", "sans-serif"], "weight": 600, "italic": false},
	"thin": {"names": ["Segoe UI Light", "Segoe UI", "Arial", "sans-serif"], "weight": 300, "italic": false},
	"bold": {"names": ["Segoe UI", "Arial", "sans-serif"], "weight": 700, "italic": false},
}

const STYLE_DEFAULTS := {
	"on_the_go": {"title": "On-the-GO!", "subtitle": "LAWSON MARKET", "primary": "#7AC143", "secondary": "#1F2326",
		"accent": "#F58220", "neon": "#3DFF7A",
		"lines": ["Grenade 6-pack ..... 85 BB", "Rifle Ammo Crate ..... 60 BB", "Snack Stack (To-Go) ..... 120 BB",
			"Granola Bar (+40 HP) ..... 25 BB", "Energy Drink ..... 30 BB"]},
	"petes_za": {"title": "PETE'S ZA", "subtitle": "TARKINGTON HALL", "primary": "#C8102E", "secondary": "#FFF3DC",
		"accent": "#2E7D32", "neon": "#FFB020",
		"lines": ["Za Party (whole pie) ..... 300 BB", "Hot Slice (+35 HP) ..... 40 BB", "Grill Flamethrower ..... 900 BB",
			"Sledge Upgrade ..... 450 BB"]},
	"onebowl": {"title": "1bowl", "subtitle": "MEREDITH HALL", "primary": "#C0392B", "secondary": "#F3EBDD",
		"accent": "#7FA36B", "neon": "#9CFFB0",
		"lines": ["Balanced Bowl (To-Go) ..... 200 BB", "Cleanse + Heal 60 ..... 50 BB", "Mod Reroll ..... 150 BB",
			"Extra Hot Sauce ..... free"]},
	"sushi_boss": {"title": "SUSHI BOSS", "subtitle": "SOUTH HALL", "primary": "#D0021B", "secondary": "#121212",
		"accent": "#F2C14E", "neon": "#FF3355",
		"lines": ["Boss Roll ..... 180 BB", "Wasabi Grenade ..... 90 BB", "Salmon Nigiri (+40 HP) ..... 45 BB",
			"Ginger Cleanse ..... 60 BB"]},
	"burrow": {"title": "THE BURROW", "subtitle": "CARY QUAD", "primary": "#6B4226", "secondary": "#F1E3C8",
		"accent": "#5E8C3A", "neon": "#FFB347",
		"lines": ["Burrow Brew ..... 40 BB", "Late-Night Nachos ..... 60 BB", "Hidey-Hole Armor ..... 300 BB",
			"Study Snack Box ..... 45 BB"]},
	"famous_franks": {"title": "FAMOUS FRANK'S", "subtitle": "CARY KNIGHT SPOT", "primary": "#FFC72C", "secondary": "#16233F",
		"accent": "#C8102E", "neon": "#FF4436",
		"lines": ["Knight Dog ..... 50 BB", "Chili Cheese Shield ..... 220 BB", "Mustard Molotov ..... 110 BB",
			"Frank's Fries ..... 30 BB"]},
	"scoops": {"title": "SCOOPS + SWEETS", "subtitle": "HONORS NORTH", "primary": "#F48FB1", "secondary": "#B9F0DA",
		"accent": "#6D4C41", "neon": "#FF7BC8",
		"lines": ["Brain Freeze Grenade ..... 95 BB", "Double Scoop (+50 HP) ..... 45 BB", "Sprinkle Shrapnel ..... 70 BB",
			"Honors Sundae ..... 120 BB"]},
	"harrison_grill": {"title": "SHEN YE", "subtitle": "@ HARRISON GRILL", "primary": "#B71C1C", "secondary": "#141414",
		"accent": "#F5B800", "neon": "#FF6A1A",
		"lines": ["Wok-Fired Combo ..... 120 BB", "Flame Wok Grenade ..... 110 BB", "Late-Night Noodles ..... 55 BB",
			"Chili Oil Ammo ..... 70 BB"]},
}


# =====================================================================================================
# Entry point
# =====================================================================================================
static func build(parent: Node3D, stop: Dictionary) -> Dictionary:
	var c: Dictionary = ctx(stop, STYLE_DEFAULTS)
	var root := Node3D.new()
	root.name = "HfsRetail_" + str(c["style"])
	parent.add_child(root)
	var a: Dictionary = Kit.default_anchors()
	match str(c["style"]):
		"on_the_go":
			_on_the_go(root, c, a)
		"petes_za":
			_petes_za(root, c, a)
		"onebowl":
			_onebowl(root, c, a)
		"sushi_boss":
			_sushi_boss(root, c, a)
		"burrow":
			_burrow(root, c, a)
		"famous_franks":
			_famous_franks(root, c, a)
		"scoops":
			_scoops(root, c, a)
		"harrison_grill":
			_harrison_grill(root, c, a)
		_:
			_generic(root, c, a)
	if bool(c["closed_sundays"]):
		var cx: Transform3D = a["counter"]
		shutter(parent, c, cx.origin, float(c.get("_counter_w", 3.8)))
		var pm := mb_new()
		sunday_plaque(root, pm, Vector3(cx.origin.x, 3.95, 0.45))
		mb_commit(root, pm, "SundayPlaque")
	return a


## Normalizes stop data + style defaults into a context dictionary.
static func ctx(stop: Dictionary, defaults_table: Dictionary) -> Dictionary:
	var sg: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var cols: Dictionary = sg.get("colors", {}) if sg.get("colors", {}) is Dictionary else {}
	var style: String = str(sg.get("style", ""))
	var d: Dictionary = defaults_table.get(style, {}) if defaults_table.get(style, {}) is Dictionary else {}
	var c := {}
	c["style"] = style
	c["id"] = str(stop.get("id", style))
	c["title"] = str(sg.get("title", d.get("title", stop.get("display_name", "Rest Stop"))))
	c["subtitle"] = str(sg.get("subtitle", d.get("subtitle", "")))
	c["primary"] = Kit.color(cols.get("primary", ""), Kit.color(d.get("primary", ""), Color(0.81, 0.73, 0.57)))
	c["secondary"] = Kit.color(cols.get("secondary", ""), Kit.color(d.get("secondary", ""), Color(0.1, 0.1, 0.1)))
	c["accent"] = Kit.color(cols.get("accent", ""), Kit.color(d.get("accent", ""), Color(1, 1, 1)))
	c["neon"] = Kit.color(cols.get("neon", ""), Kit.color(d.get("neon", ""), Color(1.0, 0.3, 0.3)))
	var lines: Array = []
	var raw: Variant = stop.get("menu_board", [])
	if raw is Array:
		for ln: Variant in raw:
			if ln is Dictionary:
				lines.append("%s ..... %s" % [str(ln.get("name", ln.get("item", "?"))), str(ln.get("price", ""))])
			else:
				lines.append(str(ln))
	if lines.is_empty():
		lines = (d.get("lines", ["Ammo ..... 50 BB", "Med-Kit ..... 200 BB"]) as Array).duplicate()
	c["lines"] = lines.slice(0, 6)
	c["closed_sundays"] = bool(stop.get("closed_sundays", false))
	c["stop"] = stop
	return c


# =====================================================================================================
# Shared helpers (public: reused by FoodHallFront / BusStopProp)
# =====================================================================================================
static func rnd(i: int, salt: float = 0.0) -> float:
	return fposmod(sin(float(i) * 12.9898 + salt * 78.233) * 43758.5453, 1.0)


static func font(key: String) -> Font:
	if key.is_empty() or not FONT_SPECS.has(key):
		return null
	if _font_cache.has(key):
		return _font_cache[key]
	var spec: Dictionary = FONT_SPECS[key]
	var f := SystemFont.new()
	f.font_names = PackedStringArray(spec["names"])
	f.font_weight = int(spec["weight"])
	f.font_italic = bool(spec["italic"])
	f.generate_mipmaps = true
	_font_cache[key] = f
	return f


## Label3D fitted into a max_w x max_h box using the real font metrics. Faces +Z unless rotated.
static func label(parent: Node3D, txt: String, pos: Vector3, max_w: float, max_h: float, col: Color,
		font_key: String = "", outline_col: Color = Color(0, 0, 0, 0.85), outline: int = 10,
		emissive: bool = true, rot_deg: Vector3 = Vector3.ZERO, font_size: int = 128) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	var f: Font = font(font_key)
	if f != null:
		l.font = f
	l.font_size = font_size
	l.outline_size = outline
	l.modulate = col
	l.outline_modulate = outline_col
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.double_sided = false
	l.shaded = not emissive
	var mf: Font = f if f != null else ThemeDB.fallback_font
	var sz := Vector2.ZERO
	if mf != null:
		sz = mf.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = Vector2(float(txt.length()) * float(font_size) * 0.6, float(font_size) * 1.25)
	sz.x += float(outline) * 2.0
	l.pixel_size = minf(max_w / sz.x, max_h / sz.y)
	l.position = pos
	l.rotation_degrees = rot_deg
	parent.add_child(l)
	return l


# ---- merged mesh builder: one MeshInstance3D per material -------------------------------------------
static func mb_new() -> Dictionary:
	return {"__xf": Transform3D.IDENTITY}


static func mb_frame(mb: Dictionary, xf: Transform3D) -> void:
	mb["__xf"] = xf


static func mb_add(mb: Dictionary, mesh: Mesh, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(rot_deg * (PI / 180.0))
	var xf: Transform3D = (mb["__xf"] as Transform3D) * Transform3D(b, pos)
	if not mb.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		mb[m] = st
	(mb[m] as SurfaceTool).append_from(mesh, 0, xf)


static func mb_box(mb: Dictionary, m: Material, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	mb_add(mb, m_box(size), pos, m, rot_deg)


static func mb_cyl(mb: Dictionary, m: Material, r: float, h: float, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO,
		top_r: float = -1.0, sides: int = 12) -> void:
	mb_add(mb, m_cyl(r, r if top_r < 0.0 else top_r, h, sides), pos, m, rot_deg)


static func mb_sph(mb: Dictionary, m: Material, r: float, pos: Vector3, h: float = -1.0, hemi: bool = false,
		rot_deg: Vector3 = Vector3.ZERO, seg: int = 12) -> void:
	mb_add(mb, m_sph(r, r * 2.0 if h < 0.0 else h, hemi, seg), pos, m, rot_deg)


## Box spanning from a to b (thickness t) — wires, beams, struts.
static func mb_strut(mb: Dictionary, m: Material, a: Vector3, b: Vector3, t: float) -> void:
	var d: Vector3 = b - a
	var ln: float = d.length()
	if ln < 0.001:
		return
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var basis := Basis.looking_at(d / ln, up)
	var xf: Transform3D = (mb["__xf"] as Transform3D) * Transform3D(basis, (a + b) * 0.5)
	if not mb.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		mb[m] = st
	(mb[m] as SurfaceTool).append_from(m_box(Vector3(t, t, ln)), 0, xf)


static func mb_commit(parent: Node3D, mb: Dictionary, prefix: String = "Merged", cast_shadows: bool = true) -> void:
	var i: int = 0
	for k: Variant in mb.keys():
		if k is String:
			continue
		var st: SurfaceTool = mb[k]
		var mesh: ArrayMesh = st.commit()
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = k
		mi.name = "%s_%d" % [prefix, i]
		var mm: BaseMaterial3D = k as BaseMaterial3D
		if not cast_shadows or (mm != null and (mm.emission_enabled or mm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		i += 1
	mb.clear()
	mb["__xf"] = Transform3D.IDENTITY


static func m_box(size: Vector3) -> Mesh:
	var key: String = "b%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	if not _mesh_cache.has(key):
		var bm := BoxMesh.new()
		bm.size = size
		_mesh_cache[key] = bm
	return _mesh_cache[key]


static func m_cyl(r: float, top_r: float, h: float, sides: int = 12) -> Mesh:
	var key: String = "c%.3f,%.3f,%.3f,%d" % [r, top_r, h, sides]
	if not _mesh_cache.has(key):
		var cm := CylinderMesh.new()
		cm.bottom_radius = r
		cm.top_radius = top_r
		cm.height = h
		cm.radial_segments = sides
		cm.rings = 1
		_mesh_cache[key] = cm
	return _mesh_cache[key]


static func m_sph(r: float, h: float, hemi: bool = false, seg: int = 12) -> Mesh:
	var key: String = "s%.3f,%.3f,%s,%d" % [r, h, hemi, seg]
	if not _mesh_cache.has(key):
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = h * (0.5 if hemi else 1.0)
		sm.is_hemisphere = hemi
		sm.radial_segments = seg
		sm.rings = maxi(4, seg / 2)
		_mesh_cache[key] = sm
	return _mesh_cache[key]


static func m_prism(size: Vector3, ltr: float = 0.5) -> Mesh:
	var key: String = "p%.3f,%.3f,%.3f,%.2f" % [size.x, size.y, size.z, ltr]
	if not _mesh_cache.has(key):
		var pm := PrismMesh.new()
		pm.size = size
		pm.left_to_right = ltr
		_mesh_cache[key] = pm
	return _mesh_cache[key]


static func m_torus(inner: float, outer: float, rings: int = 24, ring_seg: int = 8) -> Mesh:
	var key: String = "t%.3f,%.3f,%d,%d" % [inner, outer, rings, ring_seg]
	if not _mesh_cache.has(key):
		var tm := TorusMesh.new()
		tm.inner_radius = inner
		tm.outer_radius = outer
		tm.rings = rings
		tm.ring_segments = ring_seg
		_mesh_cache[key] = tm
	return _mesh_cache[key]


static func m_capsule(r: float, h: float) -> Mesh:
	var key: String = "k%.3f,%.3f" % [r, h]
	if not _mesh_cache.has(key):
		var cm := CapsuleMesh.new()
		cm.radius = r
		cm.height = h
		cm.radial_segments = 12
		cm.rings = 4
		_mesh_cache[key] = cm
	return _mesh_cache[key]


static func omni(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float, node_name: String = "Glow") -> OmniLight3D:
	var om := OmniLight3D.new()
	om.name = node_name
	om.light_color = col
	om.light_energy = energy
	om.omni_range = rng
	om.shadow_enabled = false
	om.position = pos
	parent.add_child(om)
	return om


# ---- colour roles (stop data colour order varies; pick by role instead of by slot) ---------------------
static func _pal(c: Dictionary) -> Array:
	return [c["primary"], c["secondary"], c["accent"]]


static func lum(col: Color) -> float:
	return 0.2126 * col.r + 0.7152 * col.g + 0.0722 * col.b


## Most saturated/bright brand colour.
static func vivid(c: Dictionary) -> Color:
	var best: Color = c["primary"]
	var bs: float = -1.0
	for col: Color in _pal(c):
		var sc: float = col.s * col.v
		if sc > bs:
			bs = sc
			best = col
	return best


static func darkest(c: Dictionary) -> Color:
	var best: Color = c["primary"]
	for col: Color in _pal(c):
		if lum(col) < lum(best):
			best = col
	return best


static func lightest(c: Dictionary) -> Color:
	var best: Color = c["primary"]
	for col: Color in _pal(c):
		if lum(col) > lum(best):
			best = col
	return best


## Colour in the palette closest to `hue` (0..1) with decent saturation, else fallback.
static func pick_hue(c: Dictionary, hue: float, fallback: Color) -> Color:
	var best: Color = fallback
	var bd: float = 0.09
	for col: Color in _pal(c):
		if col.s < 0.35 or col.v < 0.3:
			continue
		var d: float = absf(col.h - hue)
		d = minf(d, 1.0 - d)
		if d < bd:
			bd = d
			best = col
	return best


## Black or white ink for a background.
static func ink(bg: Color) -> Color:
	return Color(0.06, 0.06, 0.06) if lum(bg) > 0.45 else Color(1, 1, 1)


## fg if it contrasts enough with bg, else ink(bg).
static func readable(fg: Color, bg: Color) -> Color:
	return fg if absf(lum(fg) - lum(bg)) >= 0.3 else ink(bg)


# ---- composite dressing -------------------------------------------------------------------------------
## Menu board (replaces Kit.menu_board, whose title overlaps the first line): frame + header band + fitted lines.
static func menu(parent: Node3D, mb: Dictionary, title: String, lines: Array, center: Vector3, w: float, h: float,
		frame: Color, header: Color) -> void:
	mb_box(mb, Kit.mat(frame, 0.5, 0.3), Vector3(w + 0.14, h + 0.14, 0.08), center + Vector3(0, 0, -0.02))
	mb_box(mb, Kit.mat(Color(0.07, 0.08, 0.08), 0.85), Vector3(w, h, 0.04), center + Vector3(0, 0, 0.02))
	var hh: float = h * 0.24
	mb_box(mb, Kit.mat(header, 0.5, 0.0, 0.25), Vector3(w, hh, 0.05), center + Vector3(0, h * 0.5 - hh * 0.5, 0.03))
	var tl := label(parent, title, center + Vector3(0, h * 0.5 - hh * 0.5, 0.065), w * 0.9, hh * 0.78, ink(header), "black",
		Color(0, 0, 0, 0), 0, true)
	tl.name = "MenuTitle"
	var txt: String = ""
	for ln: Variant in lines:
		var parts: PackedStringArray = str(ln).split(".....")
		var row: String = parts[0].strip_edges()
		if parts.size() > 1:
			row += "  —  " + parts[1].strip_edges()
		txt += ("\n" if not txt.is_empty() else "") + row
	var body_h: float = h - hh - 0.12
	var ml := label(parent, txt, center + Vector3(0, -hh * 0.5 - 0.02, 0.05), w * 0.92, body_h, Color(0.97, 0.95, 0.88),
		"clean", Color(0, 0, 0, 0), 0, true, Vector3.ZERO, 64)
	ml.name = "MenuLines"


## Title board with a measured, fitted title + optional subtitle; returns the board root.
static func title_board(parent: Node3D, mb: Dictionary, title: String, subtitle: String, center: Vector3,
		w: float, h: float, board: Color, text_col: Color, trim: Color, font_key: String,
		sub_col: Color = Color(0, 0, 0, 0), sub_font: String = "bold", outline_col: Color = Color(0, 0, 0, 0.7)) -> Node3D:
	var r := Node3D.new()
	r.name = "TitleSign"
	r.position = center
	parent.add_child(r)
	mb_box(mb, Kit.mat(board, 0.55, 0.15), Vector3(w, h, 0.2), center)
	var tm: Material = Kit.mat(trim, 0.35, 0.6)
	mb_box(mb, tm, Vector3(w + 0.16, 0.1, 0.26), center + Vector3(0, h * 0.5, 0))
	mb_box(mb, tm, Vector3(w + 0.16, 0.1, 0.26), center + Vector3(0, -h * 0.5, 0))
	mb_box(mb, tm, Vector3(0.1, h, 0.26), center + Vector3(-w * 0.5, 0, 0))
	mb_box(mb, tm, Vector3(0.1, h, 0.26), center + Vector3(w * 0.5, 0, 0))
	var has_sub: bool = not subtitle.is_empty()
	var th: float = h * (0.6 if has_sub else 0.82)
	var ty: float = h * 0.13 if has_sub else 0.0
	label(r, title, Vector3(0, ty, 0.115), w * 0.9, th, readable(text_col, board), font_key, outline_col, 12, true)
	if has_sub:
		var sc: Color = sub_col if sub_col.a > 0.0 else trim.lightened(0.25)
		sc = readable(sc, board)
		label(r, subtitle, Vector3(0, -h * 0.33, 0.115), w * 0.8, h * 0.22, sc, sub_font, Color(0, 0, 0, 0.6), 6, true)
	return r


## Neon OPEN sign in a dark frame with tube border. Uses 1 OmniLight3D.
static func open_sign(parent: Node3D, mb: Dictionary, pos: Vector3, col: Color, h: float = 0.55,
		txt: String = "OPEN") -> void:
	var w: float = h * 2.9
	mb_box(mb, Kit.mat(Color(0.04, 0.04, 0.05), 0.6), Vector3(w, h * 1.5, 0.05), pos + Vector3(0, 0, -0.03))
	var tube: Material = Kit.mat(col, 0.3, 0.0, 4.0)
	mb_box(mb, tube, Vector3(w - 0.06, 0.035, 0.035), pos + Vector3(0, h * 0.68, 0.01))
	mb_box(mb, tube, Vector3(w - 0.06, 0.035, 0.035), pos + Vector3(0, -h * 0.68, 0.01))
	mb_box(mb, tube, Vector3(0.035, h * 1.36, 0.035), pos + Vector3(-w * 0.5 + 0.03, 0, 0.01))
	mb_box(mb, tube, Vector3(0.035, h * 1.36, 0.035), pos + Vector3(w * 0.5 - 0.03, 0, 0.01))
	var l := label(parent, txt, pos + Vector3(0, 0, 0.03), w * 0.82, h * 1.05, col.lightened(0.45), "black", col, 18, true)
	l.name = "Neon_" + txt.replace(" ", "_")
	omni(parent, pos + Vector3(0, 0, 0.7), col, 1.1, 4.5, "OpenGlow")


## Glowing storefront window panel on the facade (z≈0.05).
static func glow_window(mb: Dictionary, center: Vector3, size: Vector2, frame: Color, glow: Color,
		energy: float = 0.7, mullions: int = 2) -> void:
	var fm: Material = Kit.mat(frame, 0.4, 0.6)
	mb_box(mb, Kit.mat(glow, 0.4, 0.0, energy), Vector3(size.x, size.y, 0.04), center)
	mb_box(mb, fm, Vector3(size.x + 0.16, 0.1, 0.12), center + Vector3(0, size.y * 0.5, 0.02))
	mb_box(mb, fm, Vector3(size.x + 0.16, 0.14, 0.16), center + Vector3(0, -size.y * 0.5, 0.03))
	mb_box(mb, fm, Vector3(0.1, size.y, 0.12), center + Vector3(-size.x * 0.5, 0, 0.02))
	mb_box(mb, fm, Vector3(0.1, size.y, 0.12), center + Vector3(size.x * 0.5, 0, 0.02))
	for i in mullions:
		var x: float = -size.x * 0.5 + size.x * float(i + 1) / float(mullions + 1)
		mb_box(mb, fm, Vector3(0.06, size.y, 0.08), center + Vector3(x, 0, 0.02))


## Counter + clerk anchor + menu board on the facade behind the clerk + A-frame (shop_menu_board anchor).
## The counter runs along X at (x, 0, z); clerk stands behind (−Z side) facing +Z.
static func service(parent: Node3D, mb: Dictionary, c: Dictionary, a: Dictionary, x: float, z: float, w: float,
		body: Color, top: Color, menu_frame: Color, menu_title: String, menu_title_col: Color,
		board_y: float = 2.55, aframe_side: float = 1.0) -> void:
	Kit.counter(parent, w, Vector3(x, 0, z), body, top, 0.75, 1.05)
	c["_counter_w"] = w
	a["counter"] = Transform3D(Basis(), Vector3(x, 0, z))
	a["clerk"] = Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0, z - 0.8))
	var mw: float = minf(3.4, w - 0.2)
	menu(parent, mb, menu_title, c["lines"], Vector3(x, board_y, 0.1), mw, 1.55, menu_frame, menu_title_col)
	# A-frame chalkboard next to the counter, player side
	var ax: float = x + aframe_side * (w * 0.5 + 0.75)
	var az: float = z + 0.35
	var wood: Material = Kit.mat(Color(0.35, 0.24, 0.15), 0.8)
	var slate: Material = Kit.mat(Color(0.08, 0.1, 0.09), 0.9)
	mb_box(mb, wood, Vector3(0.72, 1.1, 0.06), Vector3(ax, 0.55, az + 0.18), Vector3(-12, 0, 0))
	mb_box(mb, slate, Vector3(0.6, 0.85, 0.02), Vector3(ax, 0.58, az + 0.22), Vector3(-12, 0, 0))
	mb_box(mb, wood, Vector3(0.72, 1.1, 0.06), Vector3(ax, 0.55, az - 0.18), Vector3(12, 0, 0))
	var first: String = str((c["lines"] as Array)[0]) if not (c["lines"] as Array).is_empty() else "TODAY"
	var parts: PackedStringArray = first.split(".....")
	var l := label(parent, "TODAY:\n" + parts[0].strip_edges() + ("\n" + parts[1].strip_edges() if parts.size() > 1 else ""),
		Vector3(ax, 0.62, az + 0.245), 0.54, 0.7, Color(0.97, 0.95, 0.88), "hand", Color(0, 0, 0, 0), 0, false, Vector3(-12, 0, 0), 64)
	l.name = "AFrameText"
	a["shop_menu_board"] = Transform3D(Basis(), Vector3(ax, 0, az))


## Sandbag wall from x0 to x1 at z (2 staggered rows + partial top). One collider.
static func sandbags(parent: Node3D, mb: Dictionary, x0: float, x1: float, z: float, salt: float = 0.0) -> void:
	var a_m: Material = Kit.mat(SANDBAG, 0.95)
	var b_m: Material = Kit.mat(SANDBAG.darkened(0.18), 0.95)
	var lo: float = minf(x0, x1)
	var hi: float = maxf(x0, x1)
	var bw: float = 0.66
	var n: int = maxi(1, int((hi - lo) / bw))
	var step: float = (hi - lo) / float(n)
	for row in 3:
		var off: float = step * 0.5 if row % 2 == 1 else 0.0
		var cnt: int = n if row < 2 else maxi(1, n - 2)
		for i in cnt:
			var x: float = lo + step * (float(i) + 0.5) + off * (1.0 if row == 1 else 0.0) + (step if row == 2 else 0.0)
			if x > hi - 0.2:
				continue
			var k: int = i * 3 + row
			mb_box(mb, a_m if (k + int(salt)) % 3 != 0 else b_m, Vector3(step * 1.02, 0.25, 0.42),
				Vector3(x, 0.13 + 0.25 * float(row), z + (rnd(k, salt) - 0.5) * 0.06),
				Vector3(0, (rnd(k, salt + 1.0) - 0.5) * 9.0, (rnd(k, salt + 2.0) - 0.5) * 5.0))
	Kit.collider(parent, Vector3(hi - lo, 0.75, 0.45), Vector3((lo + hi) * 0.5, 0.375, z))


## Hand-painted plywood SAFE ZONE sign on posts, facing +Z.
static func safe_zone_sign(parent: Node3D, mb: Dictionary, pos: Vector3, rot_y: float = 0.0, txt: String = "SAFE ZONE",
		sub: String = "NO BOTS PAST THIS LINE") -> void:
	var r := Node3D.new()
	r.name = "SafeZoneSign"
	r.position = pos
	r.rotation_degrees = Vector3(0, rot_y, 0)
	parent.add_child(r)
	var post: Material = Kit.mat(Color(0.33, 0.24, 0.16), 0.9)
	var basis := Basis(Vector3.UP, deg_to_rad(rot_y))
	var tilt := Vector3(0, rot_y, -3.0)
	mb_box(mb, post, Vector3(0.1, 2.3, 0.1), pos + basis * Vector3(-0.85, 1.15, -0.06), Vector3(0, rot_y, 0))
	mb_box(mb, post, Vector3(0.1, 2.3, 0.1), pos + basis * Vector3(0.85, 1.15, -0.06), Vector3(0, rot_y, 0))
	mb_box(mb, Kit.mat(PLYWOOD, 0.9), Vector3(2.1, 1.0, 0.04), pos + basis * Vector3(0, 1.75, 0), tilt)
	label(r, txt, Vector3(0, 1.86, 0.03), 1.9, 0.5, SPRAY_RED, "hand", Color(0, 0, 0, 0), 0, false, Vector3(0, 0, -3.0))
	label(r, sub, Vector3(0, 1.45, 0.03), 1.8, 0.2, Color(0.08, 0.08, 0.08), "hand", Color(0, 0, 0, 0), 0, false, Vector3(0, 0, -3.0), 64)
	Kit.collider(r, Vector3(1.9, 0.6, 0.15), Vector3(0, 0.3, -0.06))


## Scorch marks on the ground and on the facade (dark translucent discs).
static func scorch(mb: Dictionary, ground: Array, wall: Array) -> void:
	var sm: Material = Kit.mat(Color(0.03, 0.025, 0.02, 0.62), 1.0)
	var sm2: Material = Kit.mat(Color(0.05, 0.04, 0.03, 0.4), 1.0)
	var i: int = 0
	for p: Vector3 in ground:
		mb_cyl(mb, sm2, p.z if p.z > 0.0 else 1.1, 0.01, Vector3(p.x, 0.012 + 0.001 * float(i), p.y), Vector3.ZERO, -1.0, 10)
		mb_cyl(mb, sm, (p.z if p.z > 0.0 else 1.1) * 0.55, 0.01, Vector3(p.x + 0.1, 0.016 + 0.001 * float(i), p.y - 0.05),
			Vector3(0, 20, 0), -1.0, 9)
		i += 1
	for p: Vector3 in wall:
		mb_cyl(mb, sm2, p.z, 0.01, Vector3(p.x, p.y, 0.014 + 0.001 * float(i)), Vector3(90, 0, 0), -1.0, 10)
		mb_cyl(mb, sm, p.z * 0.5, 0.01, Vector3(p.x - 0.08, p.y + 0.06, 0.02 + 0.001 * float(i)), Vector3(90, 0, 0), -1.0, 9)
		i += 1


## Light bistro table set merged into mb (table collider only).
static func table(parent: Node3D, mb: Dictionary, pos: Vector3, top: Color, chair: Color, chairs: int = 4,
		umbrella: Color = Color(0, 0, 0, 0), umbrella_b: Color = Color(0, 0, 0, 0), square: bool = false) -> void:
	var metal: Material = Kit.mat(METAL, 0.4, 0.8)
	var tm: Material = Kit.mat(top, 0.45, 0.1)
	var cm: Material = Kit.mat(chair, 0.6, 0.1)
	if square:
		mb_box(mb, tm, Vector3(0.85, 0.05, 0.85), pos + Vector3(0, 0.75, 0))
	else:
		mb_cyl(mb, tm, 0.45, 0.05, pos + Vector3(0, 0.75, 0), Vector3.ZERO, -1.0, 18)
	mb_cyl(mb, metal, 0.04, 0.72, pos + Vector3(0, 0.36, 0), Vector3.ZERO, -1.0, 6)
	mb_cyl(mb, metal, 0.26, 0.03, pos + Vector3(0, 0.015, 0), Vector3.ZERO, -1.0, 10)
	for i in chairs:
		var ang: float = TAU * float(i) / float(chairs) + PI * 0.25
		var cp: Vector3 = pos + Vector3(cos(ang) * 0.75, 0, sin(ang) * 0.75)
		var yaw: float = rad_to_deg(-ang - PI * 0.5)
		var bas := Basis(Vector3.UP, deg_to_rad(yaw))
		mb_box(mb, cm, Vector3(0.42, 0.05, 0.42), cp + Vector3(0, 0.46, 0), Vector3(0, yaw, 0))
		mb_box(mb, cm, Vector3(0.42, 0.4, 0.04), cp + bas * Vector3(0, 0.68, -0.2), Vector3(0, yaw, 0))
		mb_box(mb, metal, Vector3(0.36, 0.44, 0.03), cp + bas * Vector3(0, 0.22, 0.17), Vector3(0, yaw, 0))
		mb_box(mb, metal, Vector3(0.36, 0.44, 0.03), cp + bas * Vector3(0, 0.22, -0.17), Vector3(0, yaw, 0))
	if umbrella.a > 0.0:
		mb_cyl(mb, metal, 0.025, 2.35, pos + Vector3(0, 1.17, 0), Vector3.ZERO, -1.0, 6)
		if umbrella_b.a > 0.0:
			for k in 8:
				var um: Material = Kit.mat(umbrella if k % 2 == 0 else umbrella_b, 0.85)
				mb_add(mb, m_prism(Vector3(1.05, 0.4, 0.02)), pos + Vector3(0, 2.26, 0), um,
					Vector3(0, 22.5 + 45.0 * float(k), 0))
			mb_cyl(mb, Kit.mat(umbrella, 0.85), 1.38, 0.38, pos + Vector3(0, 2.24, 0), Vector3.ZERO, 0.06, 8)
		else:
			mb_cyl(mb, Kit.mat(umbrella, 0.85), 1.38, 0.38, pos + Vector3(0, 2.24, 0), Vector3.ZERO, 0.06, 8)
	Kit.collider(parent, Vector3(0.9, 0.78, 0.9), pos + Vector3(0, 0.39, 0))


## Warm string lights along strands [[a,b], ...] with poles at non-facade ends; 1 OmniLight3D.
static func strands(parent: Node3D, mb: Dictionary, segs: Array, col: Color, light_pos: Vector3,
		bulbs_per: int = 9, sag: float = 0.4, light_energy: float = 0.9, light_range: float = 11.0) -> void:
	var bulb: Material = Kit.mat(col, 0.3, 0.0, 3.5)
	var wire: Material = Kit.mat(Color(0.08, 0.08, 0.08), 0.6)
	var metal: Material = Kit.mat(METAL, 0.4, 0.8)
	for s: Array in segs:
		var pa: Vector3 = s[0]
		var pb: Vector3 = s[1]
		var prev: Vector3 = pa
		for i in bulbs_per + 1:
			var t: float = float(i) / float(bulbs_per)
			var p: Vector3 = pa.lerp(pb, t)
			p.y -= sag * 4.0 * t * (1.0 - t)
			if i > 0:
				mb_strut(mb, wire, prev, p, 0.015)
			if i > 0 and i < bulbs_per:
				mb_sph(mb, bulb, 0.06, p - Vector3(0, 0.07, 0), -1.0, false, Vector3.ZERO, 8)
			prev = p
		for p: Vector3 in [pa, pb]:
			if p.z > 0.8:
				mb_cyl(mb, metal, 0.05, p.y, Vector3(p.x, p.y * 0.5, p.z), Vector3.ZERO, -1.0, 6)
				mb_cyl(mb, metal, 0.16, 0.3, Vector3(p.x, 0.15, p.z), Vector3.ZERO, 0.08, 8)
	omni(parent, light_pos, col, light_energy, light_range, "StringGlow")


## Roll-down shutter (hidden by default) over a counter at local `at`. Named "Shutter" (gameplay toggles it).
static func shutter(parent: Node3D, c: Dictionary, at: Vector3, w: float) -> Node3D:
	var sh := Node3D.new()
	sh.name = "Shutter"
	sh.position = at
	sh.visible = false
	parent.add_child(sh)
	var sm := mb_new()
	var slat: Material = Kit.mat(Color(0.62, 0.63, 0.64), 0.45, 0.7)
	var slat2: Material = Kit.mat(Color(0.5, 0.51, 0.53), 0.45, 0.7)
	var hh: float = 2.4
	var n: int = 16
	for i in n:
		mb_box(sm, slat if i % 2 == 0 else slat2, Vector3(w + 0.3, hh / float(n), 0.05),
			Vector3(0, 0.05 + hh / float(n) * (float(i) + 0.5), 0.45))
	mb_box(sm, Kit.mat(Color(0.2, 0.2, 0.22), 0.5, 0.6), Vector3(w + 0.5, 0.3, 0.35), Vector3(0, hh + 0.2, 0.4))
	mb_commit(sh, sm, "ShutterMesh")
	label(sh, "SORRY, CLOSED SUNDAYS", Vector3(0, 1.4, 0.48), w * 0.85, 0.35, Color(0.9, 0.1, 0.1), "hand",
		Color(1, 1, 1, 0.8), 6, false)
	return sh


## Small hanging plaque ("CLOSED SUNDAYS") for stops that close on Sundays.
static func sunday_plaque(parent: Node3D, mb: Dictionary, pos: Vector3) -> void:
	mb_box(mb, Kit.mat(Color(0.96, 0.94, 0.9), 0.5), Vector3(1.3, 0.42, 0.04), pos)
	label(parent, "CLOSED SUNDAYS", pos + Vector3(0, 0, 0.03), 1.18, 0.3, Color(0.75, 0.05, 0.1), "serif",
		Color(0, 0, 0, 0), 0, false)


## Shared patio: tables, sandbags w/ gap, safe zone sign, string lights, scorch, anchors.
## s = side of the counter (+1 right / −1 left). opts may contain: tables (Array of [Vector3, umbrella:bool]),
## top, chair, umb, umb_b, bulb, no_lights.
static func patio(parent: Node3D, mb: Dictionary, c: Dictionary, a: Dictionary, s: float, opts: Dictionary) -> void:
	var top: Color = opts.get("top", Color(0.92, 0.9, 0.85))
	var chair: Color = opts.get("chair", (c["secondary"] as Color))
	var umb: Color = opts.get("umb", (c["primary"] as Color))
	var umb_b: Color = opts.get("umb_b", Color(0, 0, 0, 0))
	var tabs: Array = opts.get("tables", [
		[Vector3(-s * 4.0, 0, 7.4), true], [Vector3(-s * 4.6, 0, 10.6), false],
		[Vector3(s * 3.7, 0, 8.4), true], [Vector3(s * 4.3, 0, 11.3), false]])
	for t: Array in tabs:
		table(parent, mb, t[0], top, chair, 4, umb if bool(t[1]) else Color(0, 0, 0, 0), umb_b, bool(opts.get("square", false)))
	# patio edge: sandbags with a central gap for the walkway; bus side kept clear
	sandbags(parent, mb, -s * 7.6, -s * 2.0, 13.3, 1.0 + s)
	sandbags(parent, mb, s * 2.0, s * 5.4, 13.3, 4.0 + s)
	safe_zone_sign(parent, mb, Vector3(-s * 4.6, 0, 12.85), s * 6.0)
	if not bool(opts.get("no_lights", false)):
		var bc: Color = opts.get("bulb", Color(1.0, 0.8, 0.48))
		strands(parent, mb, [
			[Vector3(-7.6, 4.1, 0.35), Vector3(-6.9, 3.2, 13.75)],
			[Vector3(7.6, 4.1, 0.35), Vector3(6.9, 3.2, 13.75)],
			[Vector3(-6.9, 3.2, 13.75), Vector3(6.9, 3.2, 13.75)]], bc, Vector3(0, 3.0, 8.0), 9, 0.45)
	scorch(mb, opts.get("scorch_ground", [Vector3(-s * 6.5, 12.0, 1.0), Vector3(s * 1.2, 6.0, 0.7), Vector3(s * 8.6, 9.0, 1.3)]),
		opts.get("scorch_wall", [Vector3(-s * 8.8, 4.2, 0.9), Vector3(s * 9.2, 1.4, 0.7)]))
	a["heal"] = Transform3D(Basis(), opts.get("heal", Vector3(-s * 4.6, 0, 3.6)))
	a["workbench"] = Transform3D(Basis(Vector3.UP, -s * PI * 0.5), opts.get("workbench", Vector3(s * 8.2, 0, 6.2)))
	a["terminal"] = Transform3D(Basis(), opts.get("terminal", Vector3(-s * 8.3, 0, 8.8)))
	a["bus"] = Transform3D(Basis(Vector3.UP, -s * PI * 0.5), opts.get("bus", Vector3(s * 8.3, 0, 11.2)))
	a["respawn"] = Transform3D(Basis(), opts.get("respawn", Vector3(0, 0, 9.5)))


## Planter (merged visuals + collider) with shrubs.
static func planter(parent: Node3D, mb: Dictionary, pos: Vector3, size: Vector3, box_col: Color,
		leaf_col: Color = Color(0.22, 0.45, 0.2)) -> void:
	mb_box(mb, Kit.mat(box_col, 0.8), size, pos + Vector3(0, size.y * 0.5, 0))
	mb_box(mb, Kit.mat(Color(0.2, 0.14, 0.09), 1.0), Vector3(size.x - 0.1, 0.04, size.z - 0.1), pos + Vector3(0, size.y + 0.01, 0))
	var n: int = maxi(1, int(size.x / 0.42))
	var lm: Material = Kit.mat(leaf_col, 0.9)
	var lm2: Material = Kit.mat(leaf_col.darkened(0.2), 0.9)
	for i in n:
		var x: float = -size.x * 0.5 + size.x * (float(i) + 0.5) / float(n)
		mb_sph(mb, lm if i % 2 == 0 else lm2, 0.27 + rnd(i, pos.x) * 0.08, pos + Vector3(x, size.y + 0.2, (rnd(i, pos.z) - 0.5) * 0.1))
	Kit.collider(parent, size, pos + Vector3(0, size.y * 0.5, 0))


static func _std_planters(parent: Node3D, mb: Dictionary, s: float, col: Color) -> void:
	planter(parent, mb, Vector3(-s * 2.35, 0, 0.75), Vector3(1.3, 0.55, 0.6), col)
	planter(parent, mb, Vector3(s * 9.1, 0, 3.0), Vector3(0.6, 0.55, 2.4), col)


# =====================================================================================================
# Styles
# =====================================================================================================
## Lawson On-the-GO! — grab-and-go convenience: fridge glow wall, cheapest-ammo price tags, GO! disc.
static func _on_the_go(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = 1.0
	var green: Color = vivid(c)  # brand colour (orange in stop data)
	var dark: Color = darkest(c)
	var orange: Color = lightest(c)  # trim / swoosh / ring (white in stop data)
	# facade fascia band + title
	mb_box(mb, Kit.mat(dark, 0.6), Vector3(19.0, 0.35, 0.12), Vector3(0, 3.95, 0.06))
	mb_box(mb, Kit.mat(green, 0.5, 0.0, 0.25), Vector3(19.0, 0.12, 0.14), Vector3(0, 3.72, 0.07))
	title_board(root, mb, str(c["title"]), "", Vector3(0.6, 5.3, 0.3), 8.6, 1.9, dark, green, orange, "black_italic",
		Color(0, 0, 0, 0), "bold", Color(0.02, 0.05, 0.02, 0.9))
	# speed lines + orange swoosh
	var om: Material = Kit.mat(orange, 0.4, 0.0, 0.6)
	for i in 3:
		mb_box(mb, Kit.mat(green, 0.4, 0.0, 0.8), Vector3(1.1 - 0.25 * float(i), 0.12, 0.05), Vector3(-4.35 + 0.12 * float(i), 5.65 - 0.33 * float(i), 0.43))
	mb_box(mb, om, Vector3(7.6, 0.14, 0.05), Vector3(0.9, 4.62, 0.42), Vector3(0, 0, 2.0))
	label(root, str(c["subtitle"]), Vector3(0.6, 6.55, 0.3), 5.0, 0.55, Color(1, 1, 1), "clean", Color(0, 0, 0, 0.8), 8)
	mb_box(mb, Kit.mat(dark, 0.6), Vector3(5.2, 0.62, 0.12), Vector3(0.6, 6.55, 0.22))
	# GO! roof disc
	var gx: float = 6.6
	mb_cyl(mb, Kit.mat(green, 0.4, 0.1, 0.35), 1.25, 0.22, Vector3(gx, 7.6, 0.35), Vector3(90, 0, 0), -1.0, 28)
	mb_add(mb, m_torus(1.22, 1.4, 28, 8), Vector3(gx, 7.6, 0.35), Kit.mat(Color(1, 1, 1), 0.3, 0.2, 0.6), Vector3(90, 0, 0))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.14, 1.6, 0.14), Vector3(gx, 5.6, 0.3))
	label(root, "GO!", Vector3(gx, 7.62, 0.48), 2.0, 1.25, Color(1, 1, 1), "black_italic", dark, 14)
	# fridge glow wall (facade dressing, heal side)
	var fx0: float = -9.3
	var door_w: float = 1.38
	var cold: Color = Color(0.82, 0.95, 1.0)
	var frame: Material = Kit.mat(Color(0.75, 0.77, 0.8), 0.3, 0.8)
	var drink_cols: Array = [Color(0.9, 0.15, 0.1), Color(0.1, 0.45, 0.9), Color(0.95, 0.75, 0.1), Color(0.2, 0.75, 0.3),
		Color(0.95, 0.45, 0.1), Color(0.6, 0.2, 0.8), Color(0.95, 0.95, 0.95)]
	for d in 5:
		var cx: float = fx0 + door_w * (float(d) + 0.5)
		mb_box(mb, Kit.mat(cold, 0.3, 0.0, 1.1), Vector3(door_w - 0.08, 2.3, 0.04), Vector3(cx, 1.35, 0.06))
		mb_box(mb, frame, Vector3(0.08, 2.4, 0.16), Vector3(cx - door_w * 0.5, 1.35, 0.1))
		mb_box(mb, frame, Vector3(0.04, 0.6, 0.06), Vector3(cx + door_w * 0.5 - 0.16, 1.4, 0.2))
		for sh in 4:
			var y: float = 0.45 + 0.55 * float(sh)
			mb_box(mb, Kit.mat(Color(0.85, 0.87, 0.9), 0.3, 0.6), Vector3(door_w - 0.12, 0.03, 0.2), Vector3(cx, y, 0.12))
			for b in 5:
				var dc: Color = drink_cols[(d * 7 + sh * 3 + b) % drink_cols.size()]
				mb_cyl(mb, Kit.mat(dc, 0.35, 0.1, 0.25), 0.075, 0.34, Vector3(cx - 0.48 + 0.24 * float(b), y + 0.19, 0.14), Vector3.ZERO, -1.0, 8)
	mb_box(mb, frame, Vector3(door_w * 5.0 + 0.16, 0.1, 0.18), Vector3(fx0 + door_w * 2.5, 2.55, 0.1))
	mb_box(mb, frame, Vector3(door_w * 5.0 + 0.16, 0.2, 0.18), Vector3(fx0 + door_w * 2.5, 0.1, 0.1))
	mb_box(mb, frame, Vector3(0.08, 2.4, 0.16), Vector3(fx0 + door_w * 5.0, 1.35, 0.1))
	omni(root, Vector3(fx0 + door_w * 2.5, 1.5, 1.4), Color(0.75, 0.92, 1.0), 1.0, 5.5, "FridgeGlow")
	# "cheapest ammo" header strip + starburst price tags
	mb_box(mb, Kit.mat(Color(1.0, 0.85, 0.1), 0.5, 0.0, 0.2), Vector3(door_w * 5.0, 0.55, 0.06), Vector3(fx0 + door_w * 2.5, 3.0, 0.1))
	label(root, "CHEAPEST AMMO ON CAMPUS  -15%", Vector3(fx0 + door_w * 2.5, 3.0, 0.15), door_w * 4.8, 0.44,
		Color(0.75, 0.05, 0.05), "impact", Color(1, 1, 1, 0.0), 0, false)
	var tag_m: Material = Kit.mat(Color(1.0, 0.86, 0.05), 0.5, 0.0, 0.35)
	var tags: Array = [[Vector3(-8.6, 1.95, 0.3), "AMMO\n-15%"], [Vector3(-5.85, 0.95, 0.3), "NADES\n2 FOR 1"], [Vector3(-3.25, 1.95, 0.3), "SNACK\nSTACK"]]
	for t: Array in tags:
		var p: Vector3 = t[0]
		mb_box(mb, tag_m, Vector3(0.62, 0.62, 0.03), p)
		mb_box(mb, tag_m, Vector3(0.62, 0.62, 0.03), p + Vector3(0, 0, 0.005), Vector3(0, 0, 45))
		label(root, str(t[1]), p + Vector3(0, 0, 0.03), 0.62, 0.48, Color(0.8, 0.0, 0.0), "impact", Color(0, 0, 0, 0), 0, false, Vector3.ZERO, 64)
	open_sign(root, mb, Vector3(-5.8, 3.75, 0.25), c["neon"], 0.42)
	# checkout counter + impulse rack + register
	service(root, mb, c, a, s * 4.9, 3.0, 3.8, dark, green, green, "GRAB & GO", green, 2.5, -1.0)
	mb_box(mb, Kit.mat(Color(0.12, 0.12, 0.13), 0.4, 0.5), Vector3(0.45, 0.28, 0.35), Vector3(s * 6.0, 1.2, 2.95))
	mb_box(mb, Kit.mat(Color(0.3, 0.9, 0.5), 0.3, 0.0, 1.5), Vector3(0.3, 0.16, 0.02), Vector3(s * 6.0, 1.3, 3.13), Vector3(-15, 0, 0))
	for i in 4:
		mb_box(mb, Kit.mat(drink_cols[i], 0.5, 0.0, 0.15), Vector3(0.3, 0.12, 0.18), Vector3(s * 3.6 + 0.35 * float(i), 1.12, 3.15))
	# snack/ammo crates on a pallet
	var pal: Material = Kit.mat(Color(0.58, 0.45, 0.3), 0.9)
	var px: float = s * 7.9
	mb_box(mb, pal, Vector3(1.3, 0.14, 1.1), Vector3(px, 0.07, 3.0))
	var crate_c: Array = [Color(0.3, 0.38, 0.22), green.darkened(0.2), orange, Color(0.3, 0.38, 0.22)]
	for i in 4:
		mb_box(mb, Kit.mat(crate_c[i], 0.8), Vector3(0.6, 0.45, 0.5), Vector3(px - 0.31 + 0.62 * float(i % 2), 0.37 + 0.46 * float(i / 2), 3.0 + (0.1 if i == 3 else 0.0)))
	label(root, "GRANOLA", Vector3(px - 0.31, 0.37, 3.26), 0.55, 0.16, Color(1, 1, 1), "impact", Color(0, 0, 0, 0.7), 4, false, Vector3.ZERO, 64)
	label(root, "GRENADES", Vector3(px + 0.31, 0.37, 3.26), 0.55, 0.16, Color(1, 0.9, 0.2), "impact", Color(0, 0, 0, 0.7), 4, false, Vector3.ZERO, 64)
	label(root, "LOOKS THE SAME\nIN THE DARK", Vector3(px, 0.84, 3.37), 1.1, 0.3, Color(1, 1, 1), "hand", Color(0, 0, 0, 0.8), 6, false, Vector3.ZERO, 64)
	Kit.collider(root, Vector3(1.3, 1.1, 1.1), Vector3(px, 0.55, 3.0))
	# basket stack by the door (heal side)
	for i in 4:
		mb_box(mb, Kit.mat(Color(0.85, 0.15, 0.1), 0.6), Vector3(0.5, 0.12, 0.34), Vector3(-2.4, 0.06 + 0.11 * float(i), 1.2), Vector3(0, 6.0 * float(i), 0))
	patio(root, mb, c, a, s, {"top": Color(0.95, 0.95, 0.95), "chair": green.darkened(0.25), "umb": green, "umb_b": Color(1, 1, 1)})
	planter(root, mb, Vector3(s * 9.1, 0, 3.4), Vector3(0.6, 0.55, 2.2), Color(0.28, 0.28, 0.3))
	mb_commit(root, mb, "OTG")


## Pete's Za @ Tarkington — giant slice sign, stacked pizza boxes, delivery scooter, oven glow.
static func _petes_za(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = -1.0
	var red: Color = c["primary"]
	var cream: Color = c["secondary"]
	var basil: Color = c["accent"]
	title_board(root, mb, str(c["title"]), str(c["subtitle"]), Vector3(0, 5.3, 0.3), 8.4, 2.0, cream, red, basil, "round",
		basil.darkened(0.1), "bold", Color(0.25, 0.02, 0.02, 0.5))
	# giant slice on the roof (point down), tilted, on a bracket
	var sl := Transform3D(Basis(Vector3.BACK, deg_to_rad(-9.0)), Vector3(0.4, 8.25, 0.35))
	mb_frame(mb, sl)
	mb_add(mb, m_prism(Vector3(3.0, 3.3, 0.22)), Vector3.ZERO, Kit.mat(Color(1.0, 0.78, 0.25), 0.6, 0.0, 0.25), Vector3(0, 0, 180))
	mb_add(mb, m_prism(Vector3(2.7, 2.98, 0.24)), Vector3(0, 0.08, 0.005), Kit.mat(Color(1.0, 0.86, 0.35), 0.6, 0.0, 0.35), Vector3(0, 0, 180))
	mb_add(mb, m_capsule(0.24, 3.4), Vector3(0, 1.65, 0), Kit.mat(Color(0.78, 0.5, 0.22), 0.8), Vector3(0, 0, 90))
	var pep: Material = Kit.mat(Color(0.72, 0.1, 0.07), 0.6, 0.0, 0.2)
	for p: Vector2 in [Vector2(-0.6, 0.85), Vector2(0.55, 0.95), Vector2(0.0, 0.2), Vector2(-0.25, -0.6), Vector2(0.3, -0.25)]:
		mb_cyl(mb, pep, 0.24 if p.y > 0.0 else 0.18, 0.05, Vector3(p.x, p.y, 0.13), Vector3(90, 0, 0), -1.0, 14)
	for p: Vector2 in [Vector2(0.75, 0.3), Vector2(-0.55, 0.05), Vector2(0.15, -1.1)]:
		mb_box(mb, Kit.mat(basil.lightened(0.1), 0.7), Vector3(0.16, 0.09, 0.03), Vector3(p.x, p.y, 0.14), Vector3(0, 0, 30))
	for p: Vector2 in [Vector2(-1.1, 1.38), Vector2(0.9, 1.38), Vector2(0.2, 1.38)]:
		mb_box(mb, Kit.mat(Color(1.0, 0.86, 0.35), 0.6, 0.0, 0.35), Vector3(0.14, 0.42, 0.1), Vector3(p.x, p.y - 0.25 - (0.2 if p.x > 0.5 else 0.0), 0.08))
	mb_frame(mb, Transform3D.IDENTITY)
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.12, 1.6, 0.12), Vector3(-0.6, 6.7, 0.3))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.12, 1.6, 0.12), Vector3(1.4, 6.7, 0.3))
	label(root, "HOT SLICE", Vector3(-3.4, 7.6, 0.3), 2.6, 0.6, Color(1.0, 0.85, 0.3), "round", red, 14, true, Vector3(0, 0, 8))
	# red/white striped awning over the counter side + window side
	Kit.awning(root, 5.6, 3.3, 4.35, 0.6, red, Color(0.98, 0.97, 0.94), true, 0.56, s * 4.9)
	Kit.awning(root, 4.6, 1.6, 4.2, 0.45, red, Color(0.98, 0.97, 0.94), true, 0.575, -s * 4.8)
	# oven-glow window with OPEN neon (heal side)
	glow_window(mb, Vector3(-s * 4.8, 1.75, 0.06), Vector2(3.6, 2.0), Color(0.2, 0.08, 0.06), Color(1.0, 0.55, 0.2), 1.0, 2)
	mb_cyl(mb, Kit.mat(Color(0.35, 0.18, 0.1), 0.9), 0.75, 0.4, Vector3(-s * 5.4, 1.3, 0.15), Vector3(90, 0, 0), 0.55, 16)
	mb_cyl(mb, Kit.mat(Color(1.0, 0.45, 0.1), 0.4, 0.0, 3.0), 0.42, 0.42, Vector3(-s * 5.4, 1.18, 0.16), Vector3(90, 0, 0), -1.0, 16)
	omni(root, Vector3(-s * 5.0, 1.4, 1.3), Color(1.0, 0.55, 0.22), 1.2, 5.5, "OvenGlow")
	open_sign(root, mb, Vector3(-s * 3.95, 2.25, 0.2), c["neon"], 0.36)
	label(root, "WOOD-FIRED-ISH", Vector3(-s * 4.8, 0.6, 0.12), 3.0, 0.3, Color(1, 0.95, 0.85), "round", Color(0, 0, 0, 0.8), 6)
	# counter + menu
	service(root, mb, c, a, s * 4.9, 3.0, 3.8, red, cream, basil.darkened(0.3), "PIZZA & PAYLOAD", Color(1.0, 0.82, 0.3), 2.55, 1.0)
	# stacked pizza boxes (kraft + white), slightly askew, by the counter end
	var kraft: Material = Kit.mat(Color(0.74, 0.6, 0.42), 0.9)
	var white: Material = Kit.mat(Color(0.95, 0.94, 0.9), 0.85)
	var stamp: Material = Kit.mat(red, 0.7)
	for stack in 3:
		var base := Vector3(s * (7.4 + 0.65 * float(stack % 2)), 0, 2.2 + 0.75 * float(stack))
		var hgt: int = [9, 6, 11][stack]
		for i in hgt:
			var y: float = 0.05 + 0.1 * float(i)
			mb_box(mb, kraft if (i + stack) % 3 != 0 else white, Vector3(0.6, 0.09, 0.6), base + Vector3((rnd(i, stack) - 0.5) * 0.06, y, 0), Vector3(0, (rnd(i, stack + 3) - 0.5) * 14.0, 0))
		mb_cyl(mb, stamp, 0.18, 0.01, base + Vector3(0, 0.1 * float(hgt) + 0.01, 0), Vector3.ZERO, -1.0, 12)
		Kit.collider(root, Vector3(0.62, 0.1 * float(hgt), 0.62), base + Vector3(0, 0.05 * float(hgt), 0))
	# delivery scooter (patio, window side)
	var sc := Transform3D(Basis(Vector3.UP, deg_to_rad(-70.0 * s)), Vector3(-s * 7.6, 0, 5.4))
	mb_frame(mb, sc)
	var body: Material = Kit.mat(red, 0.35, 0.3)
	var tire: Material = Kit.mat(Color(0.05, 0.05, 0.05), 0.9)
	mb_cyl(mb, tire, 0.28, 0.12, Vector3(0, 0.28, 0.62), Vector3(0, 0, 90), -1.0, 14)
	mb_cyl(mb, tire, 0.28, 0.12, Vector3(0, 0.28, -0.62), Vector3(0, 0, 90), -1.0, 14)
	mb_box(mb, body, Vector3(0.42, 0.22, 1.0), Vector3(0, 0.42, -0.05))
	mb_box(mb, body, Vector3(0.48, 0.42, 0.6), Vector3(0, 0.62, -0.45))
	mb_box(mb, Kit.mat(Color(0.08, 0.08, 0.08), 0.6), Vector3(0.36, 0.08, 0.55), Vector3(0, 0.88, -0.42))
	mb_box(mb, body, Vector3(0.44, 0.9, 0.12), Vector3(0, 0.82, 0.5), Vector3(-15, 0, 0))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.7, 0.04, 0.04), Vector3(0, 1.3, 0.38))
	mb_sph(mb, Kit.mat(Color(1, 1, 0.85), 0.2, 0.0, 2.0), 0.08, Vector3(0, 1.08, 0.58))
	mb_box(mb, Kit.mat(cream, 0.6), Vector3(0.62, 0.5, 0.55), Vector3(0, 1.17, -0.78))
	mb_frame(mb, Transform3D.IDENTITY)
	label(root, "ZA", sc * Vector3(0, 1.2, -0.495), 0.4, 0.3, red, "round", Color(0, 0, 0, 0), 0, false, Vector3(0, -70.0 * s + 180.0, 0), 64)
	Kit.collider(root, Vector3(0.6, 1.3, 1.8), Vector3(-s * 7.6, 0.65, 5.4), Vector3(0, -70.0 * s, 0))
	# checkered table tops
	_std_planters(root, mb, s, Color(0.45, 0.2, 0.15))
	patio(root, mb, c, a, s, {"top": Color(0.85, 0.12, 0.12), "chair": Color(0.95, 0.94, 0.9), "umb": basil, "umb_b": cream,
		"heal": Vector3(-s * 4.3, 0, 3.4), "terminal": Vector3(-s * 8.3, 0, 9.4)})
	mb_commit(root, mb, "Za")


## 1bowl @ Meredith — zen: bamboo, raked gravel, stone lantern, big steaming bowl roof sign.
static func _onebowl(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = 1.0
	var red: Color = vivid(c)  # brand colour (lime in stop data)
	var cream: Color = lightest(c)
	var ink_dark: Color = darkest(c)
	var sage: Color = Color(0.5, 0.66, 0.4)
	var wood: Color = Color(0.36, 0.24, 0.15)
	# slatted wood fascia
	for i in 34:
		mb_box(mb, Kit.mat(wood if i % 2 == 0 else wood.lightened(0.08), 0.8), Vector3(0.22, 3.0, 0.08), Vector3(-8.6 + 0.52 * float(i), 5.3, 0.05))
	title_board(root, mb, str(c["title"]), "", Vector3(-1.4, 5.25, 0.25), 5.0, 2.0, ink_dark, red, wood, "black",
		Color(0, 0, 0, 0), "bold", Color(0, 0, 0, 0.15))
	label(root, str(c["subtitle"]) if str(c["subtitle"]).to_upper().contains("BOWL") else str(c["subtitle"]) + "  ·  BUILD YOUR BOWL", Vector3(3.6, 4.85, 0.18), 4.2, 0.4, cream, "clean", Color(0, 0, 0, 0.6), 6)
	label(root, "balance is everything", Vector3(3.6, 5.5, 0.18), 4.2, 0.5, sage.lightened(0.35), "script", Color(0, 0, 0, 0.6), 6)
	# big steaming bowl on the roof
	var bx: float = 4.6
	var by: float = 7.7
	var bowl_m: Material = Kit.mat(red, 0.35, 0.1, 0.2)
	mb_sph(mb, bowl_m, 1.7, Vector3(bx, by, 0.6), -1.0, true, Vector3(180, 0, 0), 24)
	mb_add(mb, m_torus(1.58, 1.8, 32, 8), Vector3(bx, by, 0.6), Kit.mat(cream, 0.4, 0.0, 0.25))
	mb_cyl(mb, Kit.mat(wood, 0.6), 0.7, 0.3, Vector3(bx, by - 1.75, 0.6), Vector3.ZERO, 0.85, 16)
	mb_sph(mb, Kit.mat(Color(0.97, 0.96, 0.92), 0.8), 1.5, Vector3(bx, by - 0.15, 0.6), 1.2, true, Vector3.ZERO, 20)
	var tops: Array = [[Color(0.95, 0.55, 0.2), Vector3(-0.6, 0.35, 0.5)], [sage, Vector3(0.5, 0.4, 0.55)], [Color(0.4, 0.2, 0.1), Vector3(0.0, 0.5, 0.0)],
		[Color(0.98, 0.85, 0.3), Vector3(-0.2, 0.3, 0.9)], [Color(0.85, 0.25, 0.3), Vector3(0.7, 0.25, 0.1)]]
	for t: Array in tops:
		mb_sph(mb, Kit.mat(t[0], 0.6), 0.32, Vector3(bx, by, 0.6) + (t[1] as Vector3), 0.4)
	var chop: Material = Kit.mat(Color(0.2, 0.12, 0.07), 0.5)
	mb_cyl(mb, chop, 0.045, 3.2, Vector3(bx + 0.7, by + 1.2, 0.5), Vector3(0, 0, -28), 0.03, 6)
	mb_cyl(mb, chop, 0.045, 3.2, Vector3(bx + 0.95, by + 1.15, 0.6), Vector3(0, 0, -36), 0.03, 6)
	var steam: Material = Kit.mat(Color(1, 1, 1, 0.85), 0.9, 0.0, 0.6, true)
	for k in 3:
		var prev: Vector3 = Vector3(bx - 0.6 + 0.6 * float(k), by + 0.9, 0.62)
		for j in range(1, 6):
			var sy: float = by + 0.9 + 0.42 * float(j)
			var sx: float = bx - 0.6 + 0.6 * float(k) + sin(float(j) * 1.6 + float(k) * 2.1) * 0.18
			var cur: Vector3 = Vector3(sx, sy, 0.62)
			mb_strut(mb, steam, prev, cur, 0.08 - 0.008 * float(j))
			prev = cur
	# counter (light wood) + noren-ish banner
	service(root, mb, c, a, s * 4.9, 3.0, 3.8, wood.lightened(0.15), cream, wood, "BUILD YOUR BOWL", sage.lightened(0.3), 2.5, -1.0)
	mb_box(mb, Kit.mat(wood, 0.8), Vector3(5.2, 0.16, 0.16), Vector3(s * 4.9, 3.65, 0.3))
	for i in 5:
		mb_box(mb, Kit.mat(red if i % 2 == 0 else red.darkened(0.15), 0.9), Vector3(0.95, 0.65, 0.03), Vector3(s * 4.9 - 2.0 + 1.0 * float(i), 3.25, 0.38))
	# shoji glow window + OPEN (heal side)
	glow_window(mb, Vector3(-s * 4.7, 1.7, 0.06), Vector2(3.4, 2.0), wood, Color(1.0, 0.9, 0.7), 0.8, 3)
	for y in [1.2, 1.7, 2.2]:
		mb_box(mb, Kit.mat(wood, 0.6), Vector3(3.4, 0.04, 0.06), Vector3(-s * 4.7, y, 0.1))
	open_sign(root, mb, Vector3(-s * 4.7, 3.15, 0.2), c["neon"], 0.36)
	# bamboo clumps
	var bam: Material = Kit.mat(Color(0.42, 0.62, 0.25), 0.55)
	var bam_n: Material = Kit.mat(Color(0.3, 0.45, 0.18), 0.6)
	var leaf: Material = Kit.mat(Color(0.3, 0.55, 0.22), 0.8)
	var clumps: Array = [Vector3(-s * 2.5, 0, 0.7), Vector3(-s * 9.0, 0, 1.2), Vector3(s * 9.0, 0, 1.4), Vector3(-s * 8.8, 0, 12.4)]
	for ci in clumps.size():
		var cp: Vector3 = clumps[ci]
		mb_cyl(mb, Kit.mat(Color(0.5, 0.48, 0.44), 0.9), 0.75, 0.45, cp + Vector3(0, 0.22, 0), Vector3.ZERO, 0.7, 10)
		for k in 6:
			var off := Vector3((rnd(k, ci) - 0.5) * 0.9, 0, (rnd(k, ci + 7.0) - 0.5) * 0.7)
			var hh: float = (2.0 + rnd(k, ci + 3.0) * 0.8) if ci == 0 else (3.4 + rnd(k, ci + 3.0) * 2.4)
			var lean := Vector3((rnd(k, ci + 9.0) - 0.5) * 8.0, 0, (rnd(k, ci + 11.0) - 0.5) * 8.0)
			mb_cyl(mb, bam, 0.055, hh, cp + off + Vector3(0, hh * 0.5, 0), lean, 0.05, 6)
			for n in int(hh / 0.7):
				mb_cyl(mb, bam_n, 0.07, 0.04, cp + off + Vector3(0, 0.6 + 0.7 * float(n), 0), lean, -1.0, 6)
			mb_sph(mb, leaf, 0.42, cp + off + Vector3(0, hh, 0), 0.3)
		Kit.collider(root, Vector3(1.4, 1.2, 1.4), cp + Vector3(0, 0.6, 0))
	# raked gravel garden with rocks (heal side patio)
	var gx: float = -s * 6.6
	mb_box(mb, Kit.mat(Color(0.78, 0.76, 0.72), 0.95), Vector3(3.6, 0.06, 3.0), Vector3(gx, 0.03, 6.2))
	for i in 9:
		mb_box(mb, Kit.mat(Color(0.68, 0.66, 0.62), 0.95), Vector3(3.5, 0.02, 0.05), Vector3(gx, 0.065, 4.9 + 0.32 * float(i)))
	mb_box(mb, Kit.mat(wood, 0.8), Vector3(3.8, 0.14, 0.12), Vector3(gx, 0.07, 4.65))
	mb_box(mb, Kit.mat(wood, 0.8), Vector3(3.8, 0.14, 0.12), Vector3(gx, 0.07, 7.75))
	mb_sph(mb, Kit.mat(Color(0.35, 0.34, 0.33), 0.9), 0.45, Vector3(gx - 0.8, 0.2, 5.9), 0.6)
	mb_sph(mb, Kit.mat(Color(0.3, 0.3, 0.29), 0.9), 0.3, Vector3(gx + 0.9, 0.15, 6.8), 0.4)
	# stone lantern (toro) with warm light
	var stone: Material = Kit.mat(Color(0.58, 0.57, 0.54), 0.95)
	var lx := Vector3(-s * 3.0, 0, 4.3)
	mb_box(mb, stone, Vector3(0.6, 0.2, 0.6), lx + Vector3(0, 0.1, 0))
	mb_cyl(mb, stone, 0.14, 0.8, lx + Vector3(0, 0.6, 0), Vector3.ZERO, -1.0, 8)
	mb_box(mb, stone, Vector3(0.55, 0.12, 0.55), lx + Vector3(0, 1.05, 0))
	mb_box(mb, Kit.mat(Color(1.0, 0.8, 0.45), 0.4, 0.0, 3.0), Vector3(0.34, 0.32, 0.34), lx + Vector3(0, 1.27, 0))
	mb_add(mb, m_prism(Vector3(0.85, 0.35, 0.85)), lx + Vector3(0, 1.6, 0), stone)
	Kit.collider(root, Vector3(0.6, 1.8, 0.6), lx + Vector3(0, 0.9, 0))
	omni(root, lx + Vector3(0, 1.3, 0.3), Color(1.0, 0.78, 0.45), 1.0, 5.0, "LanternGlow")
	patio(root, mb, c, a, s, {"top": wood.lightened(0.2), "chair": wood.darkened(0.2), "umb": red, "square": true,
		"tables": [[Vector3(-s * 3.6, 0, 9.6), true], [Vector3(s * 3.7, 0, 8.2), true], [Vector3(s * 4.4, 0, 11.3), false],
			[Vector3(-s * 5.0, 0, 11.4), false]],
		"heal": Vector3(-s * 4.7, 0, 3.0), "terminal": Vector3(-s * 8.4, 0, 9.4)})
	mb_commit(root, mb, "Bowl")


## Sushi Boss @ South Hall — conveyor-belt counter, red lanterns on a pergola beam, crowned giant nigiri.
static func _sushi_boss(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = -1.0
	var red: Color = pick_hue(c, 0.0, vivid(c))
	var black: Color = darkest(c)
	var gold: Color = Color(0.95, 0.76, 0.3)
	var wood: Color = Color(0.3, 0.18, 0.1)
	title_board(root, mb, str(c["title"]), str(c["subtitle"]), Vector3(0.7, 5.3, 0.3), 8.0, 1.9, red, Color(0.99, 0.98, 0.96), black, "impact",
		Color(0.99, 0.95, 0.85), "bold", Color(0.25, 0.0, 0.02, 0.9))
	mb_cyl(mb, Kit.mat(black, 0.5, 0.0, 0.0), 0.85, 0.12, Vector3(-4.3, 5.3, 0.35), Vector3(90, 0, 0), -1.0, 28)
	mb_add(mb, m_torus(0.85, 0.98, 28, 6), Vector3(-4.3, 5.3, 0.35), Kit.mat(gold, 0.3, 0.6), Vector3(90, 0, 0))
	label(root, "BOSS", Vector3(-4.3, 5.3, 0.43), 1.3, 0.55, Color(1, 1, 1), "impact", Color(0, 0, 0, 0.6), 6)
	# giant crowned nigiri on the roof
	var nx: float = 0.9
	var ny: float = 7.1
	mb_add(mb, m_capsule(0.55, 3.6), Vector3(nx, ny, 0.7), Kit.mat(Color(0.97, 0.96, 0.92), 0.85), Vector3(0, 0, 90))
	mb_box(mb, Kit.mat(Color(1.0, 0.5, 0.3), 0.35, 0.0, 0.25), Vector3(3.7, 0.36, 1.25), Vector3(nx, ny + 0.6, 0.7), Vector3(0, 0, 3))
	for i in 6:
		mb_box(mb, Kit.mat(Color(1.0, 0.85, 0.75), 0.4), Vector3(0.08, 0.37, 1.27), Vector3(nx - 1.5 + 0.6 * float(i), ny + 0.6 + 0.03 * float(i - 3) * 0.5, 0.7), Vector3(0, 0, 3 + 25))
	mb_box(mb, Kit.mat(Color(0.06, 0.1, 0.06), 0.8), Vector3(0.5, 1.3, 1.32), Vector3(nx, ny + 0.25, 0.7))
	var gm: Material = Kit.mat(gold, 0.25, 0.9, 0.3)
	mb_cyl(mb, gm, 0.55, 0.3, Vector3(nx + 0.2, ny + 1.05, 0.7), Vector3(0, 0, 3), -1.0, 12)
	for k in 5:
		var ang: float = TAU * float(k) / 5.0
		mb_add(mb, m_prism(Vector3(0.28, 0.4, 0.1)), Vector3(nx + 0.2 + cos(ang) * 0.5, ny + 1.38, 0.7 + sin(ang) * 0.5), gm, Vector3(0, -rad_to_deg(ang) + 90.0, 0))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(3.0, 0.2, 0.6), Vector3(nx, 6.35, 0.5))
	# pergola beam with red lanterns (replaces awning)
	var beam: Material = Kit.mat(wood, 0.8)
	mb_box(mb, beam, Vector3(17.0, 0.25, 0.3), Vector3(0, 3.5, 3.9))
	mb_box(mb, beam, Vector3(17.0, 0.2, 0.25), Vector3(0, 3.75, 3.9))
	for x in [-8.2, -2.0, 2.0, 8.2]:
		mb_box(mb, beam, Vector3(0.22, 3.5, 0.22), Vector3(x, 1.75, 3.9))
		mb_box(mb, beam, Vector3(0.16, 0.16, 3.6), Vector3(x, 3.55, 2.0))
		Kit.collider(root, Vector3(0.24, 3.5, 0.24), Vector3(x, 1.75, 3.9))
	var lan: Material = Kit.mat(red, 0.6, 0.0, 1.4)
	var cap: Material = Kit.mat(Color(0.06, 0.06, 0.06), 0.5)
	for i in 6:
		var x: float = [-7.4, -2.2, 0.0, 2.4, 5.0, 7.4][i]
		var ly: float = 2.8 if absf(x) > 1.5 else 3.0
		mb_sph(mb, lan, 0.36, Vector3(x, ly, 3.9), 0.86, false, Vector3.ZERO, 12)
		mb_cyl(mb, cap, 0.2, 0.08, Vector3(x, ly + 0.44, 3.9))
		mb_cyl(mb, cap, 0.2, 0.08, Vector3(x, ly - 0.44, 3.9))
		mb_box(mb, Kit.mat(gold, 0.6), Vector3(0.04, 0.3, 0.04), Vector3(x, ly - 0.62, 3.9))
		mb_box(mb, cap, Vector3(0.02, 3.37 - ly - 0.4, 0.02), Vector3(x, (3.37 + ly + 0.44) * 0.5, 3.9))
	omni(root, Vector3(0, 2.9, 4.4), Color(1.0, 0.35, 0.3), 1.2, 9.0, "LanternGlow")
	# noren curtain above the door
	for i in 4:
		mb_box(mb, Kit.mat(Color(0.1, 0.12, 0.25), 0.9), Vector3(0.6, 0.7, 0.03), Vector3(-0.96 + 0.64 * float(i), 2.55, 0.35))
	mb_box(mb, beam, Vector3(2.8, 0.06, 0.06), Vector3(0, 2.92, 0.35))
	label(root, "SUSHI", Vector3(0, 2.6, 0.38), 2.2, 0.4, Color(0.97, 0.97, 0.95), "black", Color(0, 0, 0, 0), 0, false)
	# conveyor counter
	var cx: float = s * 4.9
	service(root, mb, c, a, cx, 3.0, 4.4, black, wood.lightened(0.3), red, "TODAY'S BOSS MENU", gold, 2.5, 1.0)
	var belt: Material = Kit.mat(Color(0.22, 0.22, 0.24), 0.4, 0.5)
	var rail: Material = Kit.mat(STEEL, 0.25, 0.9)
	mb_box(mb, belt, Vector3(4.2, 0.05, 0.38), Vector3(cx, 1.1, 3.0))
	mb_box(mb, rail, Vector3(4.24, 0.07, 0.03), Vector3(cx, 1.12, 3.2))
	mb_box(mb, rail, Vector3(4.24, 0.07, 0.03), Vector3(cx, 1.12, 2.8))
	var plate_cols: Array = [Color(0.9, 0.2, 0.2), Color(0.2, 0.45, 0.9), gold, Color(0.95, 0.95, 0.95), Color(0.2, 0.7, 0.35)]
	for i in 9:
		var px: float = cx - 1.9 + 0.475 * float(i)
		mb_cyl(mb, Kit.mat(plate_cols[i % 5], 0.3, 0.1), 0.15, 0.02, Vector3(px, 1.14, 3.0), Vector3.ZERO, -1.0, 12)
		if i % 3 == 2:
			for m in 2:
				mb_cyl(mb, Kit.mat(Color(0.05, 0.08, 0.05), 0.7), 0.05, 0.07, Vector3(px - 0.05 + 0.1 * float(m), 1.19, 3.0), Vector3.ZERO, -1.0, 8)
		else:
			mb_box(mb, Kit.mat(Color(0.97, 0.96, 0.92), 0.8), Vector3(0.18, 0.06, 0.09), Vector3(px, 1.18, 3.0))
			mb_box(mb, Kit.mat(Color(1.0, 0.5, 0.3) if i % 2 == 0 else Color(0.8, 0.12, 0.15), 0.4), Vector3(0.2, 0.025, 0.1), Vector3(px, 1.225, 3.0))
	# glow window + OPEN (heal side)
	glow_window(mb, Vector3(-s * 4.8, 1.75, 0.06), Vector2(3.6, 2.0), Color(0.08, 0.06, 0.05), Color(1.0, 0.88, 0.7), 0.8, 2)
	open_sign(root, mb, Vector3(-s * 4.8, 2.1, 0.2), c["neon"], 0.42)
	_std_planters(root, mb, s, Color(0.12, 0.12, 0.12))
	patio(root, mb, c, a, s, {"top": Color(0.3, 0.18, 0.1), "chair": Color(0.08, 0.08, 0.08), "umb": red, "square": true,
		"tables": [[Vector3(-s * 4.0, 0, 7.6), true], [Vector3(-s * 4.6, 0, 10.8), false], [Vector3(s * 3.7, 0, 8.6), true], [Vector3(s * 4.3, 0, 11.4), false]],
		"bulb": Color(1.0, 0.6, 0.45)})
	mb_commit(root, mb, "Sushi")


## The Burrow @ Cary Quad — cozy underground hangout: rabbit-hole earthen arch, ears on the plank sign, fire pit.
static func _burrow(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = 1.0
	var earth: Color = c["primary"]
	var cream: Color = c["secondary"]
	var moss: Color = c["accent"]
	# rabbit-hole arch around the door (inner radius clears the 2.8 m door, legs outside |x| 1.4)
	var em: Material = Kit.mat(earth, 0.95)
	var em2: Material = Kit.mat(earth.darkened(0.25), 0.95)
	var dark: Material = Kit.mat(Color(0.06, 0.04, 0.03), 1.0)
	var ac := Vector3(0, 2.4, 0.3)
	var segs: int = 13
	for i in segs:
		var t: float = PI * float(i) / float(segs - 1)
		var p: Vector3 = ac + Vector3(cos(t) * 2.15, sin(t) * 2.05, 0)
		mb_box(mb, em if i % 2 == 0 else em2, Vector3(0.95, 0.7, 0.6), p, Vector3(0, 0, rad_to_deg(t) + 90.0))
		var pi_: Vector3 = ac + Vector3(cos(t) * 1.68, sin(t) * 1.6, -0.12)
		mb_box(mb, dark, Vector3(0.5, 0.45, 0.3), pi_, Vector3(0, 0, rad_to_deg(t) + 90.0))
	for sx in [-1.0, 1.0]:
		mb_box(mb, em, Vector3(0.95, 2.4, 0.6), Vector3(sx * 2.15, 1.2, 0.3))
		mb_box(mb, dark, Vector3(0.3, 2.4, 0.3), Vector3(sx * 1.6, 1.2, 0.18))
		Kit.collider(root, Vector3(0.9, 2.4, 0.6), Vector3(sx * 2.2, 1.2, 0.3))
	# roots + ivy dangling over the arch
	var root_m: Material = Kit.mat(Color(0.3, 0.2, 0.12), 0.9)
	var ivy: Material = Kit.mat(moss, 0.85)
	for i in 9:
		var t: float = PI * (0.12 + 0.76 * float(i) / 8.0)
		var p: Vector3 = ac + Vector3(cos(t) * 2.2, sin(t) * 2.1 + 0.3, 0.62)
		mb_cyl(mb, root_m, 0.04, 0.6 + rnd(i, 2.0) * 0.6, p - Vector3(0, 0.3, 0), Vector3(0, 0, (rnd(i) - 0.5) * 30.0), 0.015, 5)
		mb_sph(mb, ivy, 0.3 + rnd(i, 5.0) * 0.15, ac + Vector3(cos(t) * 2.3, sin(t) * 2.2, 0.55), 0.45)
	# wooden plank title sign with bunny ears
	var plank: Color = Color(0.32, 0.2, 0.11)
	for i in 3:
		mb_box(mb, Kit.mat(plank if i != 1 else plank.lightened(0.07), 0.9), Vector3(7.6 - 0.2 * float(i), 0.62, 0.14), Vector3(0, 6.55 - 0.6 * float(i), 0.3), Vector3(0, 0, (float(i) - 1.0) * 0.8))
	label(root, str(c["title"]), Vector3(0, 6.12, 0.4), 6.8, 1.15, cream, "serif", Color(0.1, 0.05, 0.02, 0.9), 10, true)
	label(root, str(c["subtitle"]) + " · EST. UNDERGROUND", Vector3(0, 5.42, 0.4), 5.4, 0.32, Color(1.0, 0.82, 0.55), "serif_caps", Color(0, 0, 0, 0.7), 6, true)
	var fur: Material = Kit.mat(Color(0.92, 0.9, 0.86), 0.9)
	var pink: Material = Kit.mat(Color(0.95, 0.65, 0.7), 0.8)
	for sx in [-1.0, 1.0]:
		var ep := Vector3(sx * 1.0, 8.05, 0.32)
		mb_add(mb, m_capsule(0.38, 2.2), ep, fur, Vector3(0, 0, -sx * 14.0))
		mb_add(mb, m_capsule(0.2, 1.6), ep + Vector3(sx * 0.03, 0.05, 0.25), pink, Vector3(0, 0, -sx * 14.0))
	mb_box(mb, Kit.mat(plank, 0.9), Vector3(1.6, 0.2, 0.3), Vector3(0, 6.95, 0.3))
	# lantern sconces + cozy glow windows
	glow_window(mb, Vector3(-s * 5.0, 1.7, 0.06), Vector2(3.0, 1.9), plank, Color(1.0, 0.7, 0.35), 0.9, 1)
	open_sign(root, mb, Vector3(-s * 5.0, 3.3, 0.2), c["neon"], 0.38)
	label(root, "HANGOUT BELOW", Vector3(-s * 5.0, 1.75, 0.14), 2.6, 0.45, Color(0.16, 0.07, 0.02), "slab", Color(0, 0, 0, 0), 0, false)
	# counter (log bar)
	service(root, mb, c, a, s * 5.0, 3.0, 3.8, plank, Color(0.55, 0.38, 0.22), plank, "BURROW BITES", Color(1.0, 0.8, 0.5), 2.5, -1.0)
	Kit.awning(root, 5.4, 3.3, 4.35, 0.6, moss.darkened(0.2), cream, true, 0.6, s * 5.0)
	# fire pit (cozy, 3rd light) + log seats + couch
	var fp := Vector3(-s * 4.4, 0, 7.6)
	var rock: Material = Kit.mat(Color(0.42, 0.4, 0.38), 0.95)
	for k in 10:
		var ang: float = TAU * float(k) / 10.0
		mb_sph(mb, rock, 0.22, fp + Vector3(cos(ang) * 0.75, 0.15, sin(ang) * 0.75), 0.32)
	mb_cyl(mb, Kit.mat(Color(1.0, 0.45, 0.1), 0.4, 0.0, 3.5), 0.45, 0.12, fp + Vector3(0, 0.08, 0), Vector3.ZERO, 0.3, 10)
	for k in 3:
		mb_cyl(mb, Kit.mat(Color(1.0, 0.65, 0.15), 0.4, 0.0, 4.0), 0.18 - 0.03 * float(k), 0.7, fp + Vector3(0.12 * float(k - 1), 0.45, 0.06 * float(k)), Vector3(0, 0, 8.0 * float(k - 1)), 0.0, 6)
	for k in 2:
		mb_cyl(mb, Kit.mat(Color(0.25, 0.15, 0.08), 0.9), 0.07, 0.9, fp + Vector3(0, 0.12, 0), Vector3(90, 50 + 80 * k, 0), -1.0, 6)
	Kit.collider(root, Vector3(1.7, 0.4, 1.7), fp + Vector3(0, 0.2, 0))
	omni(root, fp + Vector3(0, 0.8, 0), Color(1.0, 0.55, 0.2), 1.6, 6.0, "FireGlow")
	var logm: Material = Kit.mat(Color(0.4, 0.27, 0.15), 0.9)
	for k in 3:
		var ang: float = PI * 0.25 + float(k) * 2.1
		var lp: Vector3 = fp + Vector3(cos(ang) * 1.9, 0.25, sin(ang) * 1.9)
		mb_cyl(mb, logm, 0.25, 1.3, lp, Vector3(90, -rad_to_deg(ang) + 90.0, 0), -1.0, 10)
		Kit.collider(root, Vector3(1.3, 0.5, 0.5), lp, Vector3(0, -rad_to_deg(ang), 0))
	# mushroom stools around tables
	var cap: Material = Kit.mat(Color(0.8, 0.18, 0.12), 0.6)
	var dots: Material = Kit.mat(Color(0.98, 0.96, 0.9), 0.7)
	var stem: Material = Kit.mat(Color(0.93, 0.88, 0.78), 0.8)
	for p: Vector3 in [Vector3(s * 2.6, 0, 9.4), Vector3(s * 6.2, 0, 9.0), Vector3(-s * 7.6, 0, 5.2)]:
		mb_cyl(mb, stem, 0.16, 0.45, p + Vector3(0, 0.22, 0), Vector3.ZERO, 0.13, 8)
		mb_sph(mb, cap, 0.36, p + Vector3(0, 0.45, 0), 0.5, true)
		for d in 3:
			mb_sph(mb, dots, 0.05, p + Vector3(cos(float(d) * 2.1) * 0.2, 0.6, sin(float(d) * 2.1) * 0.2))
	# couch
	var cou := Vector3(s * 4.6, 0, 6.0)
	var fab: Material = Kit.mat(moss.darkened(0.15), 0.95)
	mb_box(mb, fab, Vector3(2.2, 0.45, 0.85), cou + Vector3(0, 0.25, 0))
	mb_box(mb, fab, Vector3(2.2, 0.55, 0.22), cou + Vector3(0, 0.7, -0.33))
	mb_box(mb, fab, Vector3(0.22, 0.35, 0.85), cou + Vector3(-1.1, 0.6, 0))
	mb_box(mb, fab, Vector3(0.22, 0.35, 0.85), cou + Vector3(1.1, 0.6, 0))
	mb_box(mb, Kit.mat(Color(0.95, 0.75, 0.3), 0.9), Vector3(0.4, 0.35, 0.12), cou + Vector3(-0.6, 0.65, -0.18), Vector3(-10, 10, 0))
	Kit.collider(root, Vector3(2.4, 0.95, 0.9), cou + Vector3(0, 0.47, 0))
	_std_planters(root, mb, s, Color(0.36, 0.22, 0.14))
	patio(root, mb, c, a, s, {"top": Color(0.55, 0.38, 0.22), "chair": Color(0.3, 0.2, 0.12), "umb": moss, "umb_b": cream,
		"tables": [[Vector3(s * 4.2, 0, 9.6), true], [Vector3(-s * 4.4, 0, 11.2), false], [Vector3(s * 3.6, 0, 12.0), false]],
		"bulb": Color(1.0, 0.72, 0.4), "heal": Vector3(-s * 4.8, 0, 3.2)})
	mb_commit(root, mb, "Burrow")


## Famous Frank's @ Cary Knight Spot — knight shield sign w/ crossed swords, hot-dog grill cart, pennants.
static func _famous_franks(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = -1.0
	var mustard: Color = pick_hue(c, 0.13, Color(1.0, 0.78, 0.17))
	var ketchup: Color = pick_hue(c, 0.0, Color(0.78, 0.06, 0.18))
	var navy: Color = darkest(c)
	title_board(root, mb, str(c["title"]), str(c["subtitle"]), Vector3(0, 5.2, 0.3), 8.8, 1.9, mustard, ketchup, navy, "slab",
		navy, "serif_caps", Color(0.12, 0.04, 0.02, 0.55))
	# knight shield with crossed swords on the roof
	var sh := Vector3(0, 8.0, 0.45)
	var steel: Material = Kit.mat(STEEL, 0.2, 0.95)
	var hilt: Material = Kit.mat(Color(0.85, 0.65, 0.2), 0.3, 0.9)
	for sd in [-1.0, 1.0]:
		mb_box(mb, steel, Vector3(0.16, 3.9, 0.06), sh + Vector3(0, 0.1, -0.18), Vector3(0, 0, sd * 38.0))
		var hp: Vector3 = sh + Basis(Vector3.BACK, deg_to_rad(sd * 38.0)) * Vector3(0, -2.0, -0.18)
		mb_box(mb, hilt, Vector3(0.7, 0.12, 0.1), hp, Vector3(0, 0, sd * 38.0))
		mb_box(mb, Kit.mat(Color(0.3, 0.15, 0.08), 0.8), Vector3(0.1, 0.5, 0.1), hp + Basis(Vector3.BACK, deg_to_rad(sd * 38.0)) * Vector3(0, -0.3, 0), Vector3(0, 0, sd * 38.0))
	mb_box(mb, steel, Vector3(2.9, 2.1, 0.16), sh + Vector3(0, 0.55, 0))
	mb_add(mb, m_prism(Vector3(2.9, 1.5, 0.16)), sh + Vector3(0, -1.25, 0), steel, Vector3(0, 0, 180))
	var ym: Material = Kit.mat(mustard, 0.5, 0.0, 0.25)
	var rm: Material = Kit.mat(ketchup, 0.5, 0.0, 0.25)
	mb_box(mb, ym, Vector3(1.28, 1.95, 0.2), sh + Vector3(-0.66, 0.55, 0))
	mb_box(mb, rm, Vector3(1.28, 1.95, 0.2), sh + Vector3(0.66, 0.55, 0))
	mb_add(mb, m_prism(Vector3(2.62, 1.36, 0.2), 0.5), sh + Vector3(0, -1.2, 0), ym, Vector3(0, 0, 180))
	mb_add(mb, m_prism(Vector3(1.31, 1.36, 0.21), 0.0), sh + Vector3(0.655, -1.2, 0), rm, Vector3(0, 0, 180))
	# hot dog emblem
	mb_add(mb, m_capsule(0.3, 2.2), sh + Vector3(0, 0.1, 0.22), Kit.mat(Color(0.86, 0.62, 0.32), 0.8), Vector3(0, 0, 60))
	mb_add(mb, m_capsule(0.17, 2.5), sh + Vector3(0, 0.1, 0.38), Kit.mat(Color(0.65, 0.2, 0.12), 0.5), Vector3(0, 0, 60))
	for k in 6:
		var t: float = -0.9 + 0.36 * float(k)
		var dir := Vector3(cos(deg_to_rad(60.0)), sin(deg_to_rad(60.0)), 0)
		mb_box(mb, Kit.mat(Color(1.0, 0.85, 0.1), 0.5, 0.0, 0.6), Vector3(0.24, 0.05, 0.04), sh + Vector3(0, 0.1, 0.55) + dir * t, Vector3(0, 0, 60 + (35 if k % 2 == 0 else -35)))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.14, 1.3, 0.14), Vector3(0, 6.45, 0.3))
	for px: float in [-3.9, 3.9]:
		mb_box(mb, Kit.mat(mustard, 0.4, 0.5), Vector3(2.75, 1.25, 0.08), Vector3(px, 7.6, 0.2))
		mb_box(mb, Kit.mat(navy, 0.6), Vector3(2.6, 1.1, 0.06), Vector3(px, 7.6, 0.25))
	label(root, "SIR FRANK'S\nFINEST", Vector3(-3.9, 7.6, 0.32), 2.3, 0.9, mustard, "serif_caps", navy, 10)
	label(root, "EST. LUNCHTIME", Vector3(3.9, 7.6, 0.32), 2.3, 0.4, Color(1, 1, 1), "serif_caps", navy, 10)
	# pennant banner line across the facade
	for i in 15:
		var x: float = -7.0 + 1.0 * float(i)
		var sag: float = 0.35 * (1.0 - pow((x / 7.0), 2.0))
		mb_add(mb, m_prism(Vector3(0.6, 0.75, 0.02)), Vector3(x, 4.05 - sag - 0.37, 0.55), Kit.mat(mustard if i % 2 == 0 else ketchup, 0.8), Vector3(0, 0, 180))
	mb_strut(mb, Kit.mat(Color(0.1, 0.1, 0.1), 0.6), Vector3(-7.3, 4.08, 0.55), Vector3(0, 3.7, 0.55), 0.02)
	mb_strut(mb, Kit.mat(Color(0.1, 0.1, 0.1), 0.6), Vector3(0, 3.7, 0.55), Vector3(7.3, 4.08, 0.55), 0.02)
	# counter + awning
	service(root, mb, c, a, s * 4.9, 3.0, 3.8, ketchup.darkened(0.15), mustard, navy, "KNIGHTLY MENU", mustard, 2.45, 1.0)
	Kit.awning(root, 5.2, 3.2, 3.95, 0.5, ketchup, mustard, true, 0.65, s * 4.9)
	# hot-dog grill cart with umbrella + smoke (window side)
	var gc := Vector3(-s * 5.4, 0, 5.6)
	var cart: Material = Kit.mat(Color(0.82, 0.83, 0.85), 0.25, 0.85)
	mb_box(mb, cart, Vector3(2.0, 0.85, 0.9), gc + Vector3(0, 0.6, 0))
	mb_box(mb, Kit.mat(ketchup, 0.5), Vector3(2.02, 0.3, 0.92), gc + Vector3(0, 0.45, 0))
	mb_box(mb, Kit.mat(Color(0.12, 0.12, 0.12), 0.5, 0.6), Vector3(1.4, 0.06, 0.7), gc + Vector3(0.2, 1.05, 0))
	for k in 6:
		mb_add(mb, m_capsule(0.045, 0.5), gc + Vector3(-0.3 + 0.18 * float(k), 1.11, 0), Kit.mat(Color(0.7, 0.25, 0.12), 0.5), Vector3(90, 0, 0))
	mb_cyl(mb, Kit.mat(Color(1.0, 0.4, 0.1), 0.4, 0.0, 2.5), 0.02, 0.02, gc + Vector3(0.2, 1.02, 0))
	for wx in [-0.8, 0.8]:
		mb_cyl(mb, Kit.mat(Color(0.05, 0.05, 0.05), 0.9), 0.22, 0.1, gc + Vector3(wx, 0.22, 0.5), Vector3(90, 0, 0), -1.0, 12)
	mb_cyl(mb, Kit.mat(METAL, 0.4, 0.8), 0.03, 2.5, gc + Vector3(-0.85, 1.6, -0.2), Vector3.ZERO, -1.0, 6)
	for k in 8:
		mb_add(mb, m_prism(Vector3(1.1, 0.42, 0.02)), gc + Vector3(-0.85, 2.75, -0.2), Kit.mat(mustard if k % 2 == 0 else ketchup, 0.85), Vector3(0, 22.5 + 45.0 * float(k), 0))
	mb_cyl(mb, Kit.mat(mustard, 0.85), 1.45, 0.42, gc + Vector3(-0.85, 2.73, -0.2), Vector3.ZERO, 0.06, 8)
	var smoke: Material = Kit.mat(Color(0.75, 0.75, 0.75, 0.3), 1.0, 0.0, 0.0, true)
	for k in 5:
		mb_sph(mb, smoke, 0.22 + 0.08 * float(k), gc + Vector3(0.3 + 0.12 * float(k), 1.35 + 0.42 * float(k), 0.1 * float(k)), -1.0, false, Vector3.ZERO, 10)
	label(root, "DOGS", gc + Vector3(0, 0.6, 0.47), 1.4, 0.3, mustard, "slab", Color(0, 0, 0, 0.8), 6, false)
	Kit.collider(root, Vector3(2.0, 1.1, 0.95), gc + Vector3(0, 0.55, 0))
	omni(root, gc + Vector3(0.2, 1.4, 0.6), Color(1.0, 0.55, 0.25), 1.1, 5.0, "GrillGlow")
	# window + OPEN
	glow_window(mb, Vector3(-s * 4.9, 1.95, 0.06), Vector2(3.4, 1.7), navy, Color(1.0, 0.85, 0.55), 0.7, 2)
	open_sign(root, mb, Vector3(-s * 4.9, 2.3, 0.2), c["neon"], 0.36)
	_std_planters(root, mb, s, Color(0.4, 0.38, 0.35))
	patio(root, mb, c, a, s, {"top": Color(0.9, 0.88, 0.82), "chair": navy, "umb": ketchup, "umb_b": mustard,
		"tables": [[Vector3(-s * 4.4, 0, 9.4), true], [Vector3(s * 3.7, 0, 8.4), true], [Vector3(s * 4.3, 0, 11.3), false]],
		"heal": Vector3(-s * 3.0, 0, 3.4), "terminal": Vector3(-s * 8.3, 0, 9.8)})
	mb_commit(root, mb, "Franks")


## Scoops + Sweets @ Honors North — pastel parlor, giant cone with sprinkles, checker floor, ice cream cart.
static func _scoops(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = 1.0
	var pink: Color = c["primary"]
	var mint: Color = c["secondary"]
	var choc: Color = c["accent"]
	var cream: Color = Color(1.0, 0.96, 0.86)
	title_board(root, mb, str(c["title"]), str(c["subtitle"]), Vector3(0, 5.25, 0.3), 9.0, 1.9, mint, Color(0.98, 0.42, 0.65), cream, "round",
		choc, "round", Color(1, 1, 1, 0.95))
	# scalloped trim under the sign
	for i in 18:
		mb_cyl(mb, Kit.mat(pink if i % 2 == 0 else cream, 0.6), 0.25, 0.1, Vector3(-4.25 + 0.5 * float(i), 4.25, 0.35), Vector3(90, 0, 0), -1.0, 12)
	# giant cone on the roof
	var gx: float = -s * 0.2
	var waffle: Material = Kit.mat(Color(0.86, 0.64, 0.36), 0.8)
	mb_cyl(mb, waffle, 0.08, 1.9, Vector3(gx, 7.15, 0.75), Vector3.ZERO, 0.92, 16)
	for k in 4:
		mb_add(mb, m_torus(0.2 + 0.18 * float(k), 0.24 + 0.18 * float(k), 16, 4), Vector3(gx, 6.5 + 0.4 * float(k), 0.75), Kit.mat(Color(0.7, 0.48, 0.25), 0.8))
	var sc1: Material = Kit.mat(pink, 0.6, 0.0, 0.2)
	var sc2: Material = Kit.mat(mint.darkened(0.05), 0.6, 0.0, 0.2)
	mb_sph(mb, sc1, 0.98, Vector3(gx, 8.45, 0.75), 1.75, false, Vector3.ZERO, 18)
	mb_sph(mb, sc2, 0.8, Vector3(gx + 0.05, 9.25, 0.75), 1.45, false, Vector3.ZERO, 16)
	mb_add(mb, m_torus(0.85, 1.08, 20, 6), Vector3(gx, 8.1, 0.75), sc1)
	mb_sph(mb, Kit.mat(Color(0.85, 0.05, 0.12), 0.25, 0.0, 0.3), 0.17, Vector3(gx + 0.05, 10.05, 0.75))
	var spr_cols: Array = [Color(1, 0.9, 0.2), Color(0.3, 0.6, 1), Color(1, 1, 1), Color(0.6, 0.3, 0.9), Color(0.2, 0.8, 0.4)]
	for k in 26:
		var th: float = rnd(k, 1.0) * TAU
		var ph: float = rnd(k, 2.0) * 1.2
		var r: float = 0.8 if k % 2 == 0 else 0.98
		var cy: float = 9.25 if k % 2 == 0 else 8.45
		var p := Vector3(gx + cos(th) * sin(ph) * r, cy + cos(ph) * r * 0.9, 0.75 + sin(th) * sin(ph) * r)
		mb_box(mb, Kit.mat(spr_cols[k % 5], 0.4, 0.0, 0.4), Vector3(0.06, 0.06, 0.18), p, Vector3(rnd(k, 3.0) * 180.0, rnd(k, 4.0) * 180.0, 0))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.6, 0.3, 0.6), Vector3(gx, 6.25, 0.6))
	# pastel striped awning + counter
	Kit.awning(root, 5.6, 3.3, 4.0, 0.55, pink, cream, true, 0.45, s * 4.9)
	service(root, mb, c, a, s * 4.9, 3.0, 3.8, mint, cream, choc, "SCOOP SHOP", pink.lightened(0.2), 2.45, -1.0)
	# dipping cabinet tubs on counter (glass case)
	var tub_cols: Array = [pink, mint, choc, cream, Color(1.0, 0.8, 0.4), Color(0.75, 0.6, 0.9)]
	for i in 6:
		mb_cyl(mb, Kit.mat(tub_cols[i], 0.7), 0.17, 0.12, Vector3(s * 4.9 - 1.25 + 0.5 * float(i), 1.12, 2.95), Vector3.ZERO, -1.0, 10)
	mb_box(mb, Kit.glass_mat(Color(0.8, 0.95, 1.0, 0.25)), Vector3(3.3, 0.35, 0.05), Vector3(s * 4.9, 1.3, 3.25), Vector3(-15, 0, 0))
	# ice cream cart (window side) with umbrella
	var ic := Vector3(-s * 5.6, 0, 5.4)
	mb_box(mb, Kit.mat(cream, 0.4, 0.1), Vector3(1.7, 0.85, 0.85), ic + Vector3(0, 0.62, 0))
	mb_box(mb, Kit.mat(pink, 0.5), Vector3(1.72, 0.2, 0.87), ic + Vector3(0, 0.95, 0))
	for wx in [-0.65, 0.65]:
		mb_cyl(mb, Kit.mat(Color(0.95, 0.95, 0.95), 0.4, 0.6), 0.25, 0.08, ic + Vector3(wx, 0.25, 0.45), Vector3(90, 0, 0), -1.0, 14)
	mb_cyl(mb, Kit.mat(METAL, 0.4, 0.8), 0.03, 2.3, ic + Vector3(0, 2.0, 0), Vector3.ZERO, -1.0, 6)
	for k in 8:
		mb_add(mb, m_prism(Vector3(1.0, 0.4, 0.02)), ic + Vector3(0, 3.1, 0), Kit.mat(mint if k % 2 == 0 else pink, 0.85), Vector3(0, 22.5 + 45.0 * float(k), 0))
	mb_cyl(mb, Kit.mat(mint, 0.85), 1.32, 0.4, ic + Vector3(0, 3.08, 0), Vector3.ZERO, 0.06, 8)
	label(root, "BRAIN FREEZE\nAT YOUR OWN RISK", ic + Vector3(0, 0.6, 0.44), 1.5, 0.4, choc, "round", Color(0, 0, 0, 0), 0, false)
	Kit.collider(root, Vector3(1.75, 1.1, 0.9), ic + Vector3(0, 0.55, 0))
	omni(root, ic + Vector3(0, 1.8, 1.2), Color(1.0, 0.55, 0.8), 1.0, 6.0, "PinkGlow")
	# pastel checker patio floor (between door and tables)
	for ix in 6:
		for iz in 4:
			if (ix + iz) % 2 == 0:
				mb_box(mb, Kit.mat(pink.darkened(0.15), 0.9), Vector3(1.5, 0.02, 1.5), Vector3(-3.75 + 1.5 * float(ix), 0.01, 5.0 + 1.5 * float(iz)))
	mb_box(mb, Kit.mat(mint.darkened(0.25), 0.9), Vector3(9.0, 0.015, 6.0), Vector3(0, 0.008, 7.25))
	# glow window + OPEN
	glow_window(mb, Vector3(-s * 4.8, 1.75, 0.06), Vector2(3.4, 2.0), cream, Color(1.0, 0.82, 0.9), 0.8, 2)
	open_sign(root, mb, Vector3(-s * 4.8, 2.0, 0.2), c["neon"], 0.42)
	_std_planters(root, mb, s, Color(0.95, 0.75, 0.82))
	patio(root, mb, c, a, s, {"top": Color(1, 1, 1), "chair": pink, "umb": mint, "umb_b": cream,
		"tables": [[Vector3(-s * 4.4, 0, 9.4), true], [Vector3(-s * 4.4, 0, 12.0), false], [Vector3(s * 3.7, 0, 8.6), true], [Vector3(s * 4.3, 0, 11.4), false]],
		"bulb": Color(1.0, 0.75, 0.85), "heal": Vector3(-s * 3.2, 0, 3.4)})
	mb_commit(root, mb, "Scoops")


## Shen Ye @ Harrison Grill — wok station with flames, vent hood + smoke plume, late-night red/black/gold.
static func _harrison_grill(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = -1.0
	var red: Color = pick_hue(c, 0.0, vivid(c))
	var black: Color = darkest(c)
	var gold: Color = pick_hue(c, 0.12, Color(0.96, 0.72, 0.0))
	title_board(root, mb, str(c["title"]), str(c["subtitle"]), Vector3(0.0, 5.3, 0.3), 7.6, 2.0, black, gold, red, "black",
		Color(0.95, 0.93, 0.88), "clean", Color(0.35, 0.02, 0.02, 0.9))
	label(root, "LATE NIGHT · WOK & GRILL", Vector3(0, 6.6, 0.3), 5.6, 0.45, gold, "clean", Color(0, 0, 0, 0.9), 8)
	mb_box(mb, Kit.mat(black, 0.6), Vector3(6.0, 0.6, 0.12), Vector3(0, 6.6, 0.22))
	# vertical blade sign (window side)
	var bx: float = -s * 7.4
	mb_box(mb, Kit.mat(red, 0.5, 0.0, 0.3), Vector3(0.25, 4.2, 1.3), Vector3(bx, 6.4, 0.75))
	mb_box(mb, Kit.mat(gold, 0.3, 0.7), Vector3(0.3, 4.3, 0.08), Vector3(bx, 6.4, 1.42))
	mb_box(mb, Kit.mat(METAL, 0.4, 0.8), Vector3(0.1, 0.1, 0.8), Vector3(bx, 8.3, 0.2))
	for side in [1.0, -1.0]:
		label(root, "G\nR\nI\nL\nL", Vector3(bx + 0.13 * side, 6.4, 0.75), 1.0, 3.8, gold, "black", Color(0.3, 0, 0, 1), 10, true, Vector3(0, 90.0 * side, 0))
	# vent hood + duct + smoke plume over the counter
	var cx: float = s * 4.9
	var steel: Material = Kit.mat(STEEL, 0.3, 0.85)
	mb_box(mb, steel, Vector3(4.0, 0.5, 1.6), Vector3(cx, 3.8, 0.8), Vector3(-12, 0, 0))
	mb_box(mb, steel, Vector3(0.7, 3.6, 0.7), Vector3(cx + s * 1.6, 5.9, 0.4))
	mb_cyl(mb, steel, 0.5, 0.3, Vector3(cx + s * 1.6, 7.8, 0.4), Vector3.ZERO, 0.3, 10)
	var smoke: Material = Kit.mat(Color(0.55, 0.55, 0.56, 0.32), 1.0, 0.0, 0.0, true)
	for k in 7:
		mb_sph(mb, smoke, 0.45 + 0.13 * float(k), Vector3(cx + s * 1.6 + sin(float(k)) * 0.35 - s * 0.25 * float(k), 8.3 + 0.55 * float(k), 0.4 + 0.15 * float(k)), -1.0, false, Vector3.ZERO, 10)
	service(root, mb, c, a, cx, 3.0, 3.8, black, gold.darkened(0.3), red, "SHEN YE MENU", gold, 2.4, 1.0)
	# outdoor wok station with flames (signature, window side)
	var ws := Vector3(-s * 5.0, 0, 5.4)
	mb_box(mb, steel, Vector3(2.4, 0.9, 1.0), ws + Vector3(0, 0.45, 0))
	mb_box(mb, Kit.mat(Color(0.1, 0.1, 0.1), 0.5, 0.5), Vector3(2.45, 0.08, 1.05), ws + Vector3(0, 0.92, 0))
	var wok: Material = Kit.mat(Color(0.1, 0.1, 0.11), 0.35, 0.8)
	var f1: Material = Kit.mat(Color(1.0, 0.45, 0.05, 0.85), 0.4, 0.0, 4.0, true)
	var f2: Material = Kit.mat(Color(1.0, 0.85, 0.2, 0.9), 0.4, 0.0, 5.0, true)
	for wx in [-0.6, 0.6]:
		var wp: Vector3 = ws + Vector3(wx, 1.18, 0)
		mb_sph(mb, wok, 0.42, wp, 0.5, true, Vector3(180, 0, 0), 14)
		mb_box(mb, Kit.mat(Color(0.3, 0.2, 0.12), 0.6), Vector3(0.5, 0.05, 0.05), wp + Vector3(wx * 0.9, 0.0, 0.25), Vector3(0, wx * 40.0, 0))
		for k in 5:
			var ang: float = TAU * float(k) / 5.0
			var fh: float = 0.6 + rnd(k, wx) * 0.5
			mb_cyl(mb, f1, 0.13, fh, wp + Vector3(cos(ang) * 0.33, 0.12 + fh * 0.5, sin(ang) * 0.33), Vector3(sin(ang) * 15.0, 0, -cos(ang) * 15.0), 0.0, 6)
		mb_cyl(mb, f2, 0.12, 0.55, wp + Vector3(0, 0.45, 0), Vector3.ZERO, 0.0, 6)
		for k in 3:
			mb_sph(mb, smoke, 0.25 + 0.1 * float(k), wp + Vector3(0.1 * float(k), 1.2 + 0.4 * float(k), -0.1), -1.0, false, Vector3.ZERO, 8)
	Kit.collider(root, Vector3(2.4, 1.0, 1.0), ws + Vector3(0, 0.5, 0))
	omni(root, ws + Vector3(0, 1.8, 0.4), Color(1.0, 0.5, 0.15), 1.6, 6.5, "WokFlame")
	label(root, "WOK HEI\nZONE", ws + Vector3(0, 0.5, 0.51), 1.6, 0.5, gold, "black", Color(0, 0, 0, 0.8), 6, false)
	# red paper lanterns on the counter awning line + gold trim
	Kit.awning(root, 5.0, 2.0, 3.0 + 1.6, 0.4, black, red, true, 0.5, cx)
	for i in 3:
		var lp := Vector3(cx - 1.6 + 1.6 * float(i), 3.55, 2.1)
		mb_sph(mb, Kit.mat(red, 0.6, 0.0, 1.2), 0.25, lp, 0.55)
		mb_cyl(mb, Kit.mat(gold, 0.4, 0.6), 0.13, 0.06, lp + Vector3(0, 0.29, 0))
	glow_window(mb, Vector3(-s * 4.9, 1.85, 0.06), Vector2(3.0, 1.8), Color(0.1, 0.05, 0.05), Color(1.0, 0.6, 0.35), 0.8, 2)
	open_sign(root, mb, Vector3(-s * 4.9, 3.35, 0.2), c["neon"], 0.38)
	_std_planters(root, mb, s, Color(0.15, 0.13, 0.13))
	patio(root, mb, c, a, s, {"top": Color(0.15, 0.12, 0.1), "chair": red.darkened(0.2), "umb": black, "umb_b": red,
		"tables": [[Vector3(-s * 4.4, 0, 9.0), true], [Vector3(-s * 4.4, 0, 11.6), false], [Vector3(s * 3.7, 0, 8.4), true], [Vector3(s * 4.3, 0, 11.3), false]],
		"heal": Vector3(-s * 2.6, 0, 3.6), "bulb": Color(1.0, 0.6, 0.35)})
	mb_commit(root, mb, "Shen")


## Generic HFS retail front for unknown styles in this group.
static func _generic(root: Node3D, c: Dictionary, a: Dictionary) -> void:
	var mb := mb_new()
	var s: float = 1.0
	var p: Color = c["primary"]
	var sec: Color = c["secondary"]
	var acc: Color = c["accent"]
	title_board(root, mb, str(c["title"]), str(c["subtitle"]), Vector3(0, 5.2, 0.3), 8.4, 1.9, sec, p, acc, "black")
	Kit.awning(root, 5.4, 3.3, 4.2, 0.6, p, acc, true, 0.6, s * 4.9)
	service(root, mb, c, a, s * 4.9, 3.0, 3.8, p.darkened(0.3), acc, p, "MENU", p, 2.5, -1.0)
	glow_window(mb, Vector3(-s * 4.8, 1.75, 0.06), Vector2(3.4, 2.0), sec, Color(1.0, 0.85, 0.6), 0.7, 2)
	open_sign(root, mb, Vector3(-s * 4.8, 2.1, 0.2), c["neon"], 0.42)
	_std_planters(root, mb, s, Color(0.3, 0.28, 0.26))
	patio(root, mb, c, a, s, {"umb": p, "umb_b": acc})
	mb_commit(root, mb, "Generic")


# =====================================================================================================
# Test helper — sample stop dicts (used by tests/pve/reststops/props_gallery.gd when stops.json is missing)
# =====================================================================================================
static func sample_stops() -> Array:
	var ids := {"on_the_go": "lawson_on_the_go", "petes_za": "petes_za", "onebowl": "onebowl", "sushi_boss": "sushi_boss_south",
		"burrow": "the_burrow", "famous_franks": "famous_franks", "scoops": "scoops_sweets", "harrison_grill": "harrison_grill"}
	var out: Array = []
	for style: String in ids.keys():
		var d: Dictionary = STYLE_DEFAULTS[style]
		out.append({"id": ids[style], "kind": "hfs_retail", "display_name": d["title"],
			"signage": {"title": d["title"], "subtitle": d["subtitle"], "style": style,
				"colors": {"primary": d["primary"], "secondary": d["secondary"], "accent": d["accent"], "neon": d["neon"]}},
			"menu_board": d["lines"], "closed_sundays": false})
	return out
