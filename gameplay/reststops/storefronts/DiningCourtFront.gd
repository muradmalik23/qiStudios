extends RefCounted
## Dining-court storefront builder (REST STOPS team, art-courts).
## Styles: ford, wiley, earhart, hillenbrand, windsor (+ generic fallback for unknown styles).
## API (CONTRACT §5): static func build(parent: Node3D, stop: Dictionary) -> Dictionary (local anchors).
## Local frame: origin = entrance at ground, facade plane z=0, interior -Z, patio +Z.
## We never build the building itself: only facade dressing (z in [0, 0.6]) + the outdoor service
## area (x in [-10, 10], z in [0.6, 14]); roof / blade signs may rise to ~9.5 m.
## Budget: <= 3 OmniLight3D (neon OPEN + patio warm + one signature light), no omni shadows,
## repeated small props are MultiMeshes so each court stays well under ~350 nodes.

const Kit := preload("res://gameplay/reststops/storefronts/StorefrontKit.gd")

const GOLD := Color(0.812, 0.725, 0.569)        # Purdue old gold #CFB991
const GOLD_DEEP := Color(0.557, 0.435, 0.243)   # #8E6F3E
const BLACK := Color(0.055, 0.055, 0.06)
const STEEL := Color(0.2, 0.21, 0.23)
const WARM := Color(1.0, 0.8, 0.52)

const SIGN_Y := 5.9
const COUNTER_POS := Vector3(4.5, 0.0, 3.6)
const MENU_POS := Vector3(4.5, 2.55, 0.2)
const AWN_TOP := 4.3

static var _fonts: Dictionary = {}
static var _vc_mats: Dictionary = {}
static var _unit_box: BoxMesh = null


# =================================================================== entry
static func build(parent: Node3D, stop: Dictionary) -> Dictionary:
	var signage: Dictionary = _dict(stop.get("signage", {}))
	var style: String = str(signage.get("style", stop.get("id", ""))).to_lower()
	var ctx: Dictionary = _make_ctx(stop, style)
	var root := Node3D.new()
	root.name = "DiningCourt_" + (style if not style.is_empty() else "generic")
	parent.add_child(root)
	var anchors: Dictionary = Kit.default_anchors()
	anchors["counter"] = Transform3D(Basis(), COUNTER_POS)
	anchors["clerk"] = Transform3D(Basis(Vector3.UP, PI), COUNTER_POS + Vector3(0, 0, -0.75))
	anchors["heal"] = Transform3D(Basis(), Vector3(-3.0, 0, 5.4))
	anchors["workbench"] = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(8.5, 0, 5.4))
	anchors["terminal"] = Transform3D(Basis(), Vector3(-8.7, 0, 9.6))
	anchors["bus"] = Transform3D(Basis(), Vector3(8.1, 0, 12.7))
	anchors["respawn"] = Transform3D(Basis(), Vector3(0, 0, 9.0))
	anchors["shop_menu_board"] = Transform3D(Basis(), MENU_POS + Vector3(0, 0, 0.1))
	anchors["icon_height"] = 13.0
	match style:
		"ford":
			_ford(root, ctx)
		"wiley":
			_wiley(root, ctx)
		"earhart":
			_earhart(root, ctx)
		"hillenbrand":
			_hillenbrand(root, ctx)
		"windsor":
			_windsor(root, ctx)
		_:
			_generic(root, ctx)
	if bool(stop.get("closed_sundays", false)):
		_shutter(root, ctx)
	return anchors


# =================================================================== context
static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _style_defaults(style: String) -> Dictionary:
	match style:
		"ford":
			return {"primary": GOLD, "secondary": Color("#141414"), "accent": GOLD_DEEP, "neon": Color("#FFD54A"),
				"title_font": ["Impact", "Haettenschweiler", "Arial Black"], "sub_font": ["Arial Black", "Arial"],
				"banner": "FAST LANE", "counter_label": "MED BAY  •  ORDER HERE", "menu_title": "FORD MED BAY",
				"lintel": "EAT  •  HEAL  •  RELOAD", "window_decal": "BIGGEST KITCHEN ON CAMPUS",
				"valance_l": "BoilerQ SMOKEHOUSE", "valance_r": "EXPRESS SERVICE",
				"lines": ["Med-Kit ............ 200 BB", "Dining Dollar (self-revive) ... 1200",
					"Ford Fast-Lane meal ...... 150", "BoilerQ Brisket ........ 150"]}
		"wiley":
			return {"primary": Color("#00A3AD"), "secondary": Color("#1B2A34"), "accent": Color("#F2F2F2"), "neon": Color("#3FF5FF"),
				"title_font": ["Segoe UI Semibold", "Segoe UI", "Helvetica Neue", "Arial"],
				"sub_font": ["Segoe UI Light", "Segoe UI", "Arial"],
				"banner": "CHEF'S CHOICE", "counter_label": "CHEF'S CHOICE ARMORY", "menu_title": "TODAY @ WILEY",
				"lintel": "FRESH  •  OPEN  •  ARMED", "window_decal": "OPEN FLOOR PLAN  •  OPEN FIRE PLAN",
				"valance_l": "LA FONDA  •  FRESH TASTES", "valance_r": "ROMEO & PARMESAN",
				"lines": ["Chef's Choice weapon ... -25%", "Wiley Variety meal ....... 200",
					"Overheal snack .......... 120", "Reroll the special ....... free"]}
		"earhart":
			return {"primary": Color("#7DA7D9"), "secondary": Color("#1F3A5F"), "accent": Color("#E8E2D0"), "neon": Color("#7FE3FF"),
				"title_font": ["Bahnschrift SemiBold", "Bahnschrift", "Futura", "Arial Black"],
				"sub_font": ["Bahnschrift", "Arial"],
				"banner": "CLEARED TO LAND", "counter_label": "FLIGHT GEAR  •  CHECK-IN", "menu_title": "DEPARTURES",
				"lintel": "GATE E  •  NOW BOARDING", "window_decal": "AVIATOR SNACKS INSIDE",
				"valance_l": "AVIATOR SNACKS", "valance_r": "GRANITE GRILL",
				"lines": ["Jetpack Tray ........... 350", "Detour Wall ............ 280",
					"Flight Plan meal ........ 175", "Aviator Snack pack ...... 90"]}
		"hillenbrand":
			return {"primary": Color("#6B8E23"), "secondary": Color("#2A2A2A"), "accent": Color("#D9C27A"), "neon": Color("#B6FF4A"),
				"title_font": ["Consolas", "Cascadia Mono", "Lucida Console", "Courier New"],
				"sub_font": ["Consolas", "Lucida Console", "Courier New"],
				"banner": "LAST STOP WEST", "counter_label": "HEAVY AMMO  -20%", "menu_title": "> MENU.EXE",
				"lintel": "> SAFE_MODE ENABLED", "window_decal": "SAFEBYTES  •  TOP 9 FREE",
				"valance_l": "BIG BYTES", "valance_r": "COOKIE CACHE",
				"lines": ["Heavy ammo crate ....... -20%", "Drum Mortar ............ 900",
					"Long Walk Home meal .... 175", "Shield restore ......... 140"]}
		"windsor":
			return {"primary": Color("#7A3E1D"), "secondary": Color("#F3E5C8"), "accent": Color("#2F4F2F"), "neon": Color("#FFB347"),
				"title_font": ["Georgia", "Palatino Linotype", "Times New Roman"],
				"sub_font": ["Georgia", "Times New Roman"],
				"banner": "MIND THE GAP", "counter_label": "SUPPORT & SUNDRIES", "menu_title": "TODAY'S FARE",
				"lintel": "KEEP CALM & RELOAD", "window_decal": "REGENT GRILL  •  CHELSEA GARDEN",
				"valance_l": "ABBEY ROAD DELI", "valance_r": "REGENT GRILL",
				"lines": ["Pete-Bot drone ......... 650", "Revive gadget .......... 300",
					"Windsor Cozy meal ...... 200", "Tea & biscuits (heal) .... 60"]}
	return {"primary": GOLD, "secondary": BLACK, "accent": GOLD_DEEP, "neon": Color("#FF4040"),
		"title_font": ["Arial Black", "Arial"], "sub_font": ["Arial"],
		"banner": "SAFE ZONE", "counter_label": "ORDER HERE", "menu_title": "MENU",
		"lintel": "EAT  •  HEAL  •  RELOAD", "window_decal": "ALL YOU CARE TO EAT",
		"valance_l": "DINING COURT", "valance_r": "ORDER HERE",
		"lines": ["Med-Kit ............ 200 BB", "Ammo refill ........ 150 BB"]}


static func _make_ctx(stop: Dictionary, style: String) -> Dictionary:
	var signage: Dictionary = _dict(stop.get("signage", {}))
	var cols: Dictionary = _dict(signage.get("colors", {}))
	var d: Dictionary = _style_defaults(style)
	var ctx: Dictionary = d.duplicate()
	ctx["style"] = style
	ctx["primary"] = Kit.color(cols.get("primary", ""), d["primary"])
	ctx["secondary"] = Kit.color(cols.get("secondary", ""), d["secondary"])
	ctx["accent"] = Kit.color(cols.get("accent", ""), d["accent"])
	ctx["neon"] = Kit.color(cols.get("neon", ""), d["neon"])
	var title: String = str(signage.get("title", ""))
	if title.is_empty():
		title = str(stop.get("display_name", "Dining Court")).replace(" Dining Court", "").to_upper()
	ctx["title"] = title
	var sub: String = str(signage.get("subtitle", ""))
	ctx["subtitle"] = sub if not sub.is_empty() else "DINING COURT"
	ctx["awning"] = str(signage.get("awning", "stripes"))
	var lines: Array = stop.get("menu_board", []) if stop.get("menu_board", []) is Array else []
	ctx["menu_lines"] = (lines if not lines.is_empty() else d["lines"]).slice(0, 6)
	ctx["tfont"] = _font(d["title_font"], 700)
	ctx["sfont"] = _font(d["sub_font"], 600)
	ctx["paint_font"] = _font(["Ink Free", "Segoe Print", "Comic Sans MS"], 700)
	ctx["closed_sundays"] = bool(stop.get("closed_sundays", false))
	return ctx


# =================================================================== small helpers
static func _font(names: Array, weight: int = 400) -> Font:
	var key: String = ",".join(PackedStringArray(names)) + "|" + str(weight)
	if _fonts.has(key):
		return _fonts[key]
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.allow_system_fallback = true
	_fonts[key] = f
	return f


static func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


## Picks `pref` if it reads well on `bg`, otherwise near-white / near-black.
static func _ink(bg: Color, pref: Color) -> Color:
	if absf(_lum(pref) - _lum(bg)) > 0.38:
		return pref
	return Color(0.98, 0.97, 0.93) if _lum(bg) < 0.5 else Color(0.06, 0.06, 0.07)


static func _ubox() -> BoxMesh:
	if _unit_box == null:
		_unit_box = BoxMesh.new()
		_unit_box.size = Vector3.ONE
	return _unit_box


static func _vc_mat(roughness: float = 0.8, emission: float = 0.0, metallic: float = 0.0) -> StandardMaterial3D:
	var key: String = "%.2f|%.2f|%.2f" % [roughness, emission, metallic]
	if _vc_mats.has(key):
		return _vc_mats[key]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color.WHITE
	m.roughness = roughness
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = Color(1.0, 0.85, 0.6)
		m.emission_energy_multiplier = emission
	_vc_mats[key] = m
	return m


static func _xf(pos: Vector3, size: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Transform3D:
	var r := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	return Transform3D(r * Basis.from_scale(size), pos)


## One MultiMeshInstance3D for many copies of `mesh` (optional per-instance colors).
static func _mm(parent: Node3D, mesh: Mesh, xforms: Array, material: Material, colors: Array = [],
		node_name: String = "") -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i % colors.size()])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if not node_name.is_empty():
		mmi.name = node_name
	parent.add_child(mmi)
	return mmi


## Label3D with a real font, sized by line height `h` (m) and shrunk to fit `max_w` (m).
static func _txt(parent: Node3D, txt: String, pos: Vector3, h: float, col: Color, font: Font,
		max_w: float = 0.0, emissive: bool = true, outline_col: Color = Color(0, 0, 0, 0.75),
		outline: int = 10, rot_deg: Vector3 = Vector3.ZERO) -> Label3D:
	var fs: int = 128
	var px: float = h / float(fs)
	if max_w > 0.0:
		var w_px: float = 0.0
		if font != null:
			for ln: String in txt.split("\n"):
				w_px = maxf(w_px, font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if w_px <= 0.0:
			var longest: int = 0
			for ln: String in txt.split("\n"):
				longest = maxi(longest, ln.length())
			w_px = float(longest) * float(fs) * 0.62
		var w_m: float = w_px * px
		if w_m > max_w:
			px *= max_w / w_m
	var l: Label3D = Kit.text(parent, txt, pos, px, col, outline_col, outline, false, emissive, fs)
	if font != null:
		l.font = font
	l.rotation_degrees = rot_deg
	return l


static func _omni(parent: Node3D, pos: Vector3, col: Color, energy: float, rng: float, node_name: String) -> OmniLight3D:
	var om := OmniLight3D.new()
	om.name = node_name
	om.light_color = col
	om.light_energy = energy
	om.omni_range = rng
	om.shadow_enabled = false
	om.position = pos
	parent.add_child(om)
	return om


static func _node(parent: Node3D, node_name: String, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.position = pos
	n.rotation_degrees = rot_deg
	parent.add_child(n)
	return n


# =================================================================== shared pieces
static func _patio_floor(root: Node3D, ca: Color, cb: Color) -> void:
	var xf: Array = []
	var cols: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1869
	for ix in 10:
		for iz in 7:
			var x: float = -9.0 + 2.0 * float(ix)
			var z: float = 1.4 + 2.0 * float(iz)
			if z > 13.4:
				continue
			xf.append(_xf(Vector3(x, 0.012, z), Vector3(1.95, 0.02, 1.95)))
			var c: Color = ca if (ix + iz) % 2 == 0 else cb
			cols.append(c.darkened(rng.randf_range(0.0, 0.08)))
	_mm(root, _ubox(), xf, _vc_mat(0.92), cols, "PatioPavers")


static func _main_sign(root: Node3D, ctx: Dictionary, board: Color, title_col: Color, sub_col: Color,
		w: float = 10.0, h: float = 2.0, plate_col: Color = BLACK, trim_col: Color = GOLD) -> Node3D:
	var s := _node(root, "TitleSign", Vector3(0, SIGN_Y, 0))
	Kit.box(s, Vector3(w + 0.5, h + 0.42, 0.1), Vector3(0, 0, 0.06), Kit.mat(plate_col, 0.55, 0.25))
	Kit.box(s, Vector3(w, h, 0.16), Vector3(0, 0, 0.19), Kit.mat(board, 0.45, 0.1))
	var trim := Kit.mat(trim_col, 0.3, 0.75)
	Kit.box(s, Vector3(w + 0.3, 0.1, 0.07), Vector3(0, h * 0.5 + 0.09, 0.2), trim)
	Kit.box(s, Vector3(w + 0.3, 0.1, 0.07), Vector3(0, -h * 0.5 - 0.09, 0.2), trim)
	var title: String = str(ctx["title"])
	var second: String = ""
	if title.to_upper().ends_with(" DINING COURT"):
		second = "DINING COURT"
		title = title.substr(0, title.length() - 13).strip_edges()
	if second.is_empty():
		_txt(s, title, Vector3(0, 0, 0.285), h * 0.66, title_col, ctx["tfont"], w * 0.9, true, Color(0, 0, 0, 0.55), 12)
	else:
		_txt(s, title, Vector3(0, h * 0.14, 0.285), h * 0.6, title_col, ctx["tfont"], w * 0.9, true,
			Color(0, 0, 0, 0.55), 12)
		_txt(s, second, Vector3(0, -h * 0.32, 0.285), h * 0.2, _ink(board, sub_col), ctx["sfont"], w * 0.7, true,
			Color(0, 0, 0, 0.45), 6)
	# tagline strip under the sign plate
	var tag: String = str(ctx["subtitle"])
	if not tag.is_empty() and tag != second:
		var ty: float = -h * 0.5 - 0.62
		Kit.box(s, Vector3(4.3, 0.46, 0.08), Vector3(0, ty, 0.08), Kit.mat(BLACK, 0.5, 0.2))
		Kit.box(s, Vector3(4.3, 0.035, 0.09), Vector3(0, ty - 0.23, 0.09), trim)
		_txt(s, tag, Vector3(0, ty, 0.135), 0.28, _ink(BLACK, sub_col), ctx["sfont"], 4.05, true,
			Color(0, 0, 0, 0), 0)
	return s


## Two-colour striped awning built from 3 multimeshes (fabric A, fabric B, steel) + valance text.
static func _awning(root: Node3D, xc: float, width: float, ca: Color, cb: Color, valance_txt: String,
		ctx: Dictionary, stripes: int = 9, top_y: float = AWN_TOP, depth: float = 2.4, drop: float = 0.4) -> void:
	var a := _node(root, "Awning")
	var slope_len: float = sqrt(depth * depth + drop * drop)
	var ang: float = rad_to_deg(atan2(drop, depth))
	var sw: float = width / float(stripes)
	var xa: Array = []
	var xb: Array = []
	for i in stripes:
		var x: float = xc - width * 0.5 + sw * (float(i) + 0.5)
		var t: Transform3D = _xf(Vector3(x, top_y - drop * 0.5, depth * 0.5), Vector3(sw + 0.002, 0.05, slope_len), Vector3(ang, 0, 0))
		if i % 2 == 0 or ctx["awning"] == "solid":
			xa.append(t)
		else:
			xb.append(t)
	_mm(a, _ubox(), xa, Kit.mat(ca, 0.85))
	if not xb.is_empty():
		_mm(a, _ubox(), xb, Kit.mat(cb, 0.85))
	# valance band + lettering
	var vy: float = top_y - drop - 0.16
	Kit.box(a, Vector3(width + 0.04, 0.32, 0.04), Vector3(xc, vy, depth + 0.02), Kit.mat(cb if cb != ca else ca.darkened(0.3), 0.85))
	if not valance_txt.is_empty():
		var vcol: Color = _ink(cb if cb != ca else ca.darkened(0.3), GOLD)
		_txt(a, valance_txt, Vector3(xc, vy, depth + 0.05), 0.22, vcol, ctx["sfont"], width * 0.85, false,
			Color(0, 0, 0, 0.5), 4)
	var steel := Kit.mat(STEEL, 0.4, 0.8)
	var arms: Array = []
	for sx: float in [-width * 0.5 + 0.12, width * 0.5 - 0.12]:
		arms.append(_xf(Vector3(xc + sx, top_y - drop * 0.5 - 0.06, depth * 0.5), Vector3(0.05, 0.05, slope_len), Vector3(ang, 0, 0)))
		arms.append(_xf(Vector3(xc + sx, top_y - drop - 0.45, depth * 0.5 - 0.1), Vector3(0.04, 0.04, depth * 1.05), Vector3(-12, 0, 0)))
	_mm(a, _ubox(), arms, steel)


## Modern glass canopy (Wiley).
static func _glass_canopy(root: Node3D, xc: float, width: float, ctx: Dictionary, valance_txt: String,
		top_y: float = 3.6, depth: float = 2.6) -> void:
	var a := _node(root, "GlassCanopy")
	Kit.box(a, Vector3(width, 0.04, depth), Vector3(xc, top_y, depth * 0.5), Kit.glass_mat(Color(0.7, 0.9, 0.95, 0.35)), Vector3(-3, 0, 0))
	var fascia_col: Color = Color(0.93, 0.94, 0.95)
	Kit.box(a, Vector3(width + 0.06, 0.34, 0.1), Vector3(xc, top_y - 0.1, depth + 0.02), Kit.mat(fascia_col, 0.35, 0.3))
	Kit.box(a, Vector3(width + 0.06, 0.05, 0.11), Vector3(xc, top_y - 0.29, depth + 0.02), Kit.mat(ctx["neon"], 0.3, 0.0, 2.5))
	if not valance_txt.is_empty():
		_txt(a, valance_txt, Vector3(xc, top_y - 0.1, depth + 0.08), 0.24, Color(ctx["primary"]).darkened(0.2), ctx["sfont"],
			width * 0.85, false, Color(1, 1, 1, 0.0), 0)
	var rods: Array = []
	var rod_len: float = sqrt(depth * depth + 1.2 * 1.2)
	var rang: float = rad_to_deg(atan2(1.2, depth))
	for sx: float in [-width * 0.5 + 0.3, 0.0, width * 0.5 - 0.3]:
		rods.append(_xf(Vector3(xc + sx, top_y + 0.6, depth * 0.5), Vector3(0.035, 0.035, rod_len), Vector3(-rang, 0, 0)))
		rods.append(_xf(Vector3(xc + sx, top_y + 1.2, 0.08), Vector3(0.14, 0.2, 0.14)))
	_mm(a, _ubox(), rods, Kit.mat(Color(0.75, 0.77, 0.8), 0.25, 0.9))


static func _entrance_frame(root: Node3D, ctx: Dictionary, col: Color) -> void:
	var e := _node(root, "EntranceFrame")
	var m := Kit.mat(col, 0.35, 0.6)
	var xf: Array = [_xf(Vector3(-1.62, 1.75, 0.07), Vector3(0.24, 3.5, 0.14)),
		_xf(Vector3(1.62, 1.75, 0.07), Vector3(0.24, 3.5, 0.14)),
		_xf(Vector3(0, 3.62, 0.08), Vector3(3.5, 0.5, 0.16))]
	_mm(e, _ubox(), xf, m)
	_txt(e, str(ctx["lintel"]), Vector3(0, 3.62, 0.17), 0.26, _ink(col, BLACK), ctx["sfont"], 3.2, false,
		Color(0, 0, 0, 0), 0)


static func _window_and_open(root: Node3D, ctx: Dictionary, frame_col: Color, glow_col: Color) -> void:
	Kit.window(root, Vector3(-5.6, 1.6, 0.06), Vector2(5.0, 2.1), frame_col, glow_col.darkened(0.35), 0.25)
	Kit.box(root, Vector3(1.75, 0.78, 0.02), Vector3(-3.95, 1.95, 0.12), Kit.mat(Color(0.03, 0.03, 0.035), 0.6))
	Kit.neon(root, "OPEN", Vector3(-3.95, 1.95, 0.16), 0.55, ctx["neon"], 1.3, 5.5)
	_txt(root, str(ctx["window_decal"]), Vector3(-6.3, 0.82, 0.13), 0.17, Color(1, 1, 1, 0.9), ctx["sfont"], 3.0,
		false, Color(0, 0, 0, 0.4), 3)


static func _service(root: Node3D, ctx: Dictionary, body: Color, top: Color, frame_col: Color, title_col: Color,
		text_col: Color = Color(0.95, 0.93, 0.86)) -> void:
	Kit.counter(root, 3.6, COUNTER_POS, body, top)
	_txt(root, str(ctx["counter_label"]), COUNTER_POS + Vector3(0, 0.3, 0.37), 0.22, _ink(body, top), ctx["sfont"],
		3.2, false, Color(0, 0, 0, 0.4), 4)
	var props: Array = [
		_xf(COUNTER_POS + Vector3(1.15, 1.2, -0.05), Vector3(0.42, 0.3, 0.34)),   # register
		_xf(COUNTER_POS + Vector3(-1.2, 1.1, 0.0), Vector3(0.48, 0.1, 0.36)),     # tray stack
		_xf(COUNTER_POS + Vector3(-1.2, 1.2, 0.0), Vector3(0.48, 0.1, 0.36)),
		_xf(COUNTER_POS + Vector3(0.1, 1.17, 0.05), Vector3(0.3, 0.22, 0.3)),      # med-kit box
	]
	_mm(root, _ubox(), props, _vc_mat(0.5), [Color(0.12, 0.12, 0.13), top, top.darkened(0.2), Color(0.85, 0.12, 0.12)], "CounterProps")
	Kit.box(root, Vector3(0.36, 0.2, 0.02), COUNTER_POS + Vector3(1.15, 1.3, 0.13), Kit.mat(Color(0.3, 0.9, 0.6), 0.3, 0.0, 1.5), Vector3(-20, 0, 0))
	Kit.menu_board(root, str(ctx["menu_title"]), ctx["menu_lines"], MENU_POS, 3.4, 1.6, frame_col, title_col, text_col)


static func _picnic(root: Node3D, pos: Vector3, top_col: Color, frame_col: Color, umb_col: Color = Color(0, 0, 0, 0),
		length: float = 2.2) -> void:
	var t := _node(root, "PicnicTable", pos)
	var xf: Array = [
		_xf(Vector3(0, 0.76, 0), Vector3(length, 0.06, 0.8)),
		_xf(Vector3(0, 0.45, 0.66), Vector3(length, 0.05, 0.32)),
		_xf(Vector3(0, 0.45, -0.66), Vector3(length, 0.05, 0.32)),
	]
	_mm(t, _ubox(), xf, Kit.mat(top_col, 0.7))
	var fr: Array = []
	for sx: float in [-length * 0.5 + 0.25, length * 0.5 - 0.25]:
		fr.append(_xf(Vector3(sx, 0.38, 0.0), Vector3(0.07, 0.07, 1.62)))
		fr.append(_xf(Vector3(sx, 0.38, 0.2), Vector3(0.07, 0.86, 0.07), Vector3(-22, 0, 0)))
		fr.append(_xf(Vector3(sx, 0.38, -0.2), Vector3(0.07, 0.86, 0.07), Vector3(22, 0, 0)))
	_mm(t, _ubox(), fr, Kit.mat(frame_col, 0.45, 0.6))
	Kit.collider(t, Vector3(length, 0.8, 1.6), Vector3(0, 0.4, 0))
	if umb_col.a > 0.0:
		Kit.cylinder(t, 0.03, 2.5, Vector3(0, 1.25, 0), Kit.mat(STEEL, 0.4, 0.8), -1.0, 6)
		Kit.cylinder(t, 1.55, 0.42, Vector3(0, 2.38, 0), Kit.mat(umb_col, 0.85), 0.06, 8)


static func _bistro(root: Node3D, pos: Vector3, top_col: Color, chair_col: Color, umb_col: Color = Color(0, 0, 0, 0),
		square: bool = false) -> void:
	var t := _node(root, "BistroSet", pos)
	if square:
		Kit.box(t, Vector3(0.85, 0.05, 0.85), Vector3(0, 0.74, 0), Kit.mat(top_col, 0.5))
	else:
		Kit.cylinder(t, 0.45, 0.05, Vector3(0, 0.74, 0), Kit.mat(top_col, 0.5), -1.0, 16)
	var xf: Array = [_xf(Vector3(0, 0.37, 0), Vector3(0.07, 0.72, 0.07)), _xf(Vector3(0, 0.02, 0), Vector3(0.5, 0.04, 0.5))]
	for a: float in [0.0, PI * 0.5, PI, PI * 1.5]:
		var d := Vector3(cos(a), 0, sin(a)) * 0.75
		var yaw: float = rad_to_deg(-a) + 90.0
		var b := Basis(Vector3.UP, deg_to_rad(yaw))
		var side := b * Vector3(0.19, 0, 0)
		xf.append(Transform3D(b * Basis.from_scale(Vector3(0.44, 0.05, 0.42)), d + Vector3(0, 0.46, 0)))
		xf.append(Transform3D(b * Basis.from_scale(Vector3(0.44, 0.36, 0.04)), d * 1.27 + Vector3(0, 0.74, 0)))
		xf.append(Transform3D(b * Basis.from_scale(Vector3(0.04, 0.9, 0.04)), d * 1.12 - side + Vector3(0, 0.45, 0)))
		xf.append(Transform3D(b * Basis.from_scale(Vector3(0.04, 0.9, 0.04)), d * 1.12 + side + Vector3(0, 0.45, 0)))
		xf.append(Transform3D(b * Basis.from_scale(Vector3(0.38, 0.44, 0.04)), d * 0.86 + Vector3(0, 0.22, 0)))
	var cols: Array = [Color(0.15, 0.15, 0.17), Color(0.15, 0.15, 0.17)]
	for _i in 4:
		cols.append_array([chair_col, chair_col, chair_col.darkened(0.5), chair_col.darkened(0.5), chair_col.darkened(0.5)])
	_mm(t, _ubox(), xf, _vc_mat(0.6), cols)
	Kit.collider(t, Vector3(0.9, 0.78, 0.9), Vector3(0, 0.39, 0))
	if umb_col.a > 0.0:
		Kit.cylinder(t, 0.025, 2.4, Vector3(0, 1.2, 0), Kit.mat(STEEL, 0.4, 0.8), -1.0, 6)
		Kit.cylinder(t, 1.35, 0.38, Vector3(0, 2.3, 0), Kit.mat(umb_col, 0.85), 0.05, 8)


static func _planter_pair(root: Node3D, col: Color) -> void:
	Kit.planter(root, Vector3(-2.4, 0, 0.75), Vector3(0.9, 0.55, 0.6), col)
	Kit.planter(root, Vector3(2.4, 0, 0.75), Vector3(0.9, 0.55, 0.6), col)


## Sandbag wall from x0..x1 at depth z (one multimesh + one collider).
static func _sandbags(root: Node3D, x0: float, x1: float, z: float, rng: RandomNumberGenerator) -> void:
	var s := _node(root, "Sandbags")
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	var xf: Array = []
	var cols: Array = []
	var bag_l: float = 0.62
	for row in 3:
		var y: float = 0.13 + 0.22 * float(row)
		var off: float = 0.0 if row % 2 == 0 else bag_l * 0.5
		var x: float = x0 + bag_l * 0.5 + off
		while x < x1 - bag_l * 0.3:
			var yaw: float = rng.randf_range(-6.0, 6.0)
			xf.append(_xf(Vector3(x, y, z + rng.randf_range(-0.03, 0.03)), Vector3(bag_l * 1.05, 0.27, 0.42), Vector3(0, yaw, rng.randf_range(-3, 3))))
			cols.append(Color(0.42, 0.36, 0.25).darkened(rng.randf_range(0.0, 0.25)))
			x += bag_l
	_mm(s, sm, xf, _vc_mat(0.95), cols)
	Kit.collider(s, Vector3(x1 - x0, 0.8, 0.45), Vector3((x0 + x1) * 0.5, 0.4, z))


static func _safe_zone_sign(root: Node3D, ctx: Dictionary, pos: Vector3, yaw: float = 0.0) -> void:
	var p := _node(root, "SafeZoneSign", pos, Vector3(0, yaw, 0))
	var lean := _node(p, "Lean", Vector3(0, 0.0, 0), Vector3(-12, 0, 0))
	Kit.box(lean, Vector3(2.5, 1.15, 0.04), Vector3(0, 0.62, 0), Kit.mat(Color(0.74, 0.62, 0.44), 0.95))
	Kit.box(lean, Vector3(2.4, 0.06, 0.05), Vector3(0, 0.3, 0.005), Kit.mat(Color(0.85, 0.15, 0.1), 0.9))
	_txt(lean, "SAFE ZONE", Vector3(0, 0.78, 0.03), 0.5, Color(0.9, 0.12, 0.08), ctx["paint_font"], 2.3, false,
		Color(1, 1, 1, 0.0), 0)
	_txt(lean, "no bots past this line  •  humans eat", Vector3(0, 0.42, 0.03), 0.15, Color(0.08, 0.08, 0.08),
		ctx["paint_font"], 2.3, false, Color(1, 1, 1, 0.0), 0)


static func _scorch(root: Node3D, spots: Array) -> void:
	# spots: [Vector3 pos, float radius, bool on_wall]
	var m := Kit.mat(Color(0.03, 0.025, 0.02, 0.62), 1.0, 0.0, 0.0, true)
	var xf: Array = []
	for s: Array in spots:
		var p: Vector3 = s[0]
		var r: float = s[1]
		if bool(s[2]):
			xf.append(_xf(p, Vector3(r * 2.0, 0.004, r * 1.6), Vector3(90, 0, 17)))
		else:
			xf.append(_xf(p, Vector3(r * 2.0, 0.004, r * 1.5), Vector3(0, 23, 0)))
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 12
	cm.rings = 1
	var mmi := _mm(root, cm, xf, m, [], "ScorchMarks")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Festoon lights: poles + bulbs + wires (3 multimeshes, no extra lights).
static func _string_lights(root: Node3D, strands: Array, poles: Array, bulb_col: Color, pole_col: Color,
		lantern_heads: bool = false) -> void:
	var s := _node(root, "StringLights")
	var bulbs: Array = []
	var wires: Array = []
	for st: Array in strands:
		var a: Vector3 = st[0]
		var b: Vector3 = st[1]
		var sag: float = 0.45
		var n: int = maxi(4, int(a.distance_to(b) / 0.8))
		var prev: Vector3 = a
		for i in n + 1:
			var t: float = float(i) / float(n)
			var p: Vector3 = a.lerp(b, t)
			p.y -= sag * 4.0 * t * (1.0 - t)
			if i > 0:
				var mid: Vector3 = (prev + p) * 0.5
				var seg: Vector3 = p - prev
				var basis := Basis.looking_at(seg.normalized(), Vector3.UP if absf(seg.normalized().y) < 0.99 else Vector3.RIGHT)
				wires.append(Transform3D(basis * Basis.from_scale(Vector3(0.015, 0.015, seg.length())), mid))
			if i > 0 and i < n:
				bulbs.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.11), p - Vector3(0, 0.07, 0)))
			prev = p
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	var bm := _mm(s, sm, bulbs, Kit.mat(bulb_col, 0.3, 0.0, 3.5), [], "Bulbs")
	bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm(s, _ubox(), wires, Kit.mat(Color(0.08, 0.08, 0.08), 0.6), [], "Wires")
	var px: Array = []
	for p: Vector3 in poles:
		px.append(_xf(Vector3(p.x, p.y * 0.5, p.z), Vector3(0.12, p.y, 0.12)))
		px.append(_xf(Vector3(p.x, 0.06, p.z), Vector3(0.4, 0.12, 0.4)))
		Kit.collider(s, Vector3(0.3, p.y, 0.3), Vector3(p.x, p.y * 0.5, p.z))
	_mm(s, _ubox(), px, Kit.mat(pole_col, 0.4, 0.7), [], "Poles")
	if lantern_heads:
		var lx: Array = []
		for p: Vector3 in poles:
			lx.append(_xf(Vector3(p.x, p.y + 0.18, p.z), Vector3(0.22, 0.3, 0.22)))
		_mm(s, _ubox(), lx, Kit.mat(WARM, 0.3, 0.0, 1.3), [], "Lanterns")


static func _std_lights(root: Node3D, bulb_col: Color, pole_col: Color, lantern_heads: bool = false) -> void:
	var py: float = 3.8
	var poles: Array = [Vector3(-9.5, py, 12.55), Vector3(-2.6, py, 12.55), Vector3(2.6, py, 12.55), Vector3(9.5, py, 12.55)]
	var fy: float = 4.35
	var strands: Array = [
		[Vector3(-9.2, fy, 0.4), Vector3(-9.5, py, 12.55)],
		[Vector3(9.2, fy, 0.4), Vector3(9.5, py, 12.55)],
		[Vector3(-9.2, fy, 0.4), Vector3(-2.6, py, 12.55)],
		[Vector3(9.2, fy, 0.4), Vector3(2.6, py, 12.55)],
	]
	_string_lights(root, strands, poles, bulb_col, pole_col, lantern_heads)


static func _wall_banner(root: Node3D, x: float, txt: String, cloth: Color, trim: Color, font: Font) -> void:
	var b := _node(root, "WallBanner", Vector3(x, 6.25, 0))
	var xf: Array = [_xf(Vector3(0, 1.62, 0.1), Vector3(1.15, 0.07, 0.07))]
	_mm(b, _ubox(), xf, Kit.mat(Color(0.12, 0.12, 0.12), 0.4, 0.8))
	Kit.box(b, Vector3(0.95, 3.1, 0.03), Vector3(0, 0, 0.08), Kit.mat(cloth, 0.85))
	Kit.box(b, Vector3(0.95, 0.12, 0.035), Vector3(0, 1.38, 0.085), Kit.mat(trim, 0.5, 0.4))
	Kit.box(b, Vector3(0.95, 0.12, 0.035), Vector3(0, -1.38, 0.085), Kit.mat(trim, 0.5, 0.4))
	var tip := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.95, 0.4, 0.03)
	tip.mesh = pm
	tip.material_override = Kit.mat(cloth, 0.85)
	tip.position = Vector3(0, -1.75, 0.08)
	tip.rotation_degrees = Vector3(0, 0, 180)
	b.add_child(tip)
	_txt(b, txt, Vector3(0, 0, 0.11), 0.5, _ink(cloth, trim), font, 2.4, false, Color(0, 0, 0, 0.4), 4, Vector3(0, 0, 90))


## Common dining-court shell; style funcs pass in their palette & layout, then add a signature set-piece.
static func _common(root: Node3D, ctx: Dictionary, opt: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(ctx["style"]))
	_patio_floor(root, opt.get("floor_a", Color(0.45, 0.43, 0.4)), opt.get("floor_b", Color(0.38, 0.36, 0.34)))
	_entrance_frame(root, ctx, opt.get("frame_col", GOLD))
	_window_and_open(root, ctx, opt.get("window_frame", BLACK), opt.get("window_glow", WARM))
	_planter_pair(root, opt.get("planter_col", Color(0.18, 0.18, 0.19)))
	# barricade + post-apocalyptic dressing (gap at the aisle and at the bus stop)
	_sandbags(root, -9.8, -2.3, 13.25, rng)
	_sandbags(root, 2.3, 6.3, 13.25, rng)
	_safe_zone_sign(root, ctx, Vector3(-6.2, 0, 13.72))
	_scorch(root, opt.get("scorch", [
		[Vector3(-8.3, 0.035, 12.2), 0.9, false], [Vector3(3.6, 0.035, 12.1), 0.7, false],
		[Vector3(8.6, 0.035, 2.1), 0.6, false], [Vector3(-9.35, 1.2, 0.02), 0.75, true],
		[Vector3(8.4, 1.35, 0.02), 0.55, true]]))
	for t: Dictionary in opt.get("tables", []):
		if str(t.get("k", "picnic")) == "picnic":
			_picnic(root, t["p"], opt.get("table_top", Color(0.55, 0.38, 0.22)), opt.get("table_frame", STEEL),
				t.get("u", Color(0, 0, 0, 0)))
		else:
			_bistro(root, t["p"], opt.get("bistro_top", GOLD), opt.get("chair_col", BLACK), t.get("u", Color(0, 0, 0, 0)),
				bool(opt.get("square", false)))
	_std_lights(root, opt.get("bulb_col", WARM), opt.get("pole_col", BLACK), bool(opt.get("lanterns", false)))
	_omni(root, Vector3(0, 3.3, 7.2), opt.get("patio_light", WARM), 0.9, 12.0, "PatioLight")
	for bx: float in opt.get("banners", [-9.45, 9.45]):
		_wall_banner(root, bx, str(ctx["banner"]), opt.get("banner_cloth", BLACK), GOLD, ctx["sfont"])


# =================================================================== FORD
static func _ford(root: Node3D, ctx: Dictionary) -> void:
	var red := Color("#B5161E")
	var gold: Color = ctx["primary"]
	var blk: Color = ctx["secondary"]
	if _lum(blk) > 0.3:
		blk = BLACK
	var none := Color(0, 0, 0, 0)
	_common(root, ctx, {
		"floor_a": Color(0.46, 0.43, 0.4), "floor_b": Color(0.36, 0.34, 0.32),
		"frame_col": GOLD, "banner_cloth": red.darkened(0.15),
		"table_top": Color(0.15, 0.15, 0.16), "table_frame": GOLD_DEEP,
		"bistro_top": GOLD, "chair_col": red,
		"tables": [{"p": Vector3(-5.6, 0, 8.3), "u": red}, {"p": Vector3(-5.6, 0, 11.1), "u": GOLD},
			{"p": Vector3(5.6, 0, 8.6), "u": GOLD}, {"p": Vector3(5.6, 0, 11.2), "u": red},
			{"k": "bistro", "p": Vector3(-8.8, 0, 6.3), "u": none}, {"k": "bistro", "p": Vector3(8.8, 0, 9.3), "u": none}],
	})
	_main_sign(root, ctx, blk, _ink(blk, gold.lightened(0.1)), Color(1.0, 0.42, 0.32), 10.0, 2.0, red.darkened(0.25), gold)
	_awning(root, -5.7, 7.0, red, BLACK, str(ctx["valance_l"]), ctx)
	_awning(root, 5.7, 7.0, gold, BLACK, str(ctx["valance_r"]), ctx)
	_service(root, ctx, BLACK, GOLD, GOLD, Color(1.0, 0.45, 0.35))
	# "NOW SERVING" ticker over the clerk
	Kit.box(root, Vector3(1.9, 0.34, 0.06), Vector3(7.65, 2.95, 0.1), Kit.mat(BLACK, 0.5))
	_txt(root, "NOW SERVING  042", Vector3(7.65, 2.95, 0.14), 0.22, Color(1.0, 0.3, 0.2), ctx["sfont"], 1.75, true,
		Color(0, 0, 0, 0), 0)
	_ford_conveyor(root, ctx, red)
	_ford_stanchions(root, ctx, red)
	_ford_smoker(root, ctx, red)


## Signature 1: a giant tray-return conveyor riding on top of the title sign.
static func _ford_conveyor(root: Node3D, ctx: Dictionary, red: Color) -> void:
	var c := _node(root, "TrayConveyorSign", Vector3(0, 0, 0))
	var y0: float = SIGN_Y + 1.0 + 0.3     # top of sign plate
	var steel := Kit.mat(Color(0.62, 0.64, 0.66), 0.3, 0.85)
	# struts + belt bed + rails
	var xf: Array = [
		_xf(Vector3(-3.6, y0 + 0.25, 0.25), Vector3(0.16, 0.5, 0.16)), _xf(Vector3(3.6, y0 + 0.25, 0.25), Vector3(0.16, 0.5, 0.16)),
		_xf(Vector3(0, y0 + 0.62, 0.3), Vector3(9.4, 0.2, 0.55)),
	]
	_mm(c, _ubox(), xf, steel)
	Kit.box(c, Vector3(9.0, 0.06, 0.5), Vector3(0, y0 + 0.75, 0.3), Kit.mat(Color(0.09, 0.09, 0.1), 0.9))
	Kit.box(c, Vector3(9.4, 0.12, 0.05), Vector3(0, y0 + 0.82, 0.58), Kit.mat(GOLD, 0.3, 0.7))
	for sx: float in [-4.7, 4.7]:
		Kit.cylinder(c, 0.17, 0.6, Vector3(sx, y0 + 0.62, 0.3), steel, -1.0, 12, Vector3(90, 0, 0))
	# trays riding the belt, standing up like a dish-return rack
	var trays: Array = []
	var tcols: Array = []
	for i in 7:
		var x: float = -3.9 + 1.3 * float(i)
		trays.append(_xf(Vector3(x, y0 + 1.12, 0.3), Vector3(0.9, 0.66, 0.05), Vector3(0, 0, -12)))
		tcols.append([GOLD, Color(0.93, 0.9, 0.82), red][i % 3])
	_mm(c, _ubox(), trays, _vc_mat(0.45), tcols, "Trays")
	_txt(c, "TRAY RETURN  >>>", Vector3(0, y0 + 0.6, 0.6), 0.17, GOLD, ctx["sfont"], 3.5, true, Color(0, 0, 0, 0.6), 4)
	# lightbox headline above the trays
	var hy: float = y0 + 1.95
	Kit.box(c, Vector3(8.6, 0.95, 0.22), Vector3(0, hy, 0.25), Kit.mat(BLACK, 0.4, 0.3))
	Kit.box(c, Vector3(8.8, 0.07, 0.24), Vector3(0, hy + 0.5, 0.25), Kit.mat(GOLD, 0.3, 0.7))
	Kit.box(c, Vector3(0.12, 1.1, 0.12), Vector3(-2.5, hy - 0.8, 0.25), steel)
	Kit.box(c, Vector3(0.12, 1.1, 0.12), Vector3(2.5, hy - 0.8, 0.25), steel)
	_txt(c, "FASTEST LINE ON CAMPUS", Vector3(0, hy, 0.37), 0.62, GOLD.lightened(0.15), ctx["tfont"], 8.1, true,
		Color(0, 0, 0, 0.5), 8)


## Signature 2: express-lane stanchions snaking in front of the counter.
static func _ford_stanchions(root: Node3D, ctx: Dictionary, red: Color) -> void:
	var s := _node(root, "ExpressLane")
	var posts: Array = []
	var belts: Array = []
	var px: Array = [2.7, 4.1, 5.5, 6.9]
	for z: float in [4.85, 6.05]:
		for x: float in px:
			posts.append(_xf(Vector3(x, 0.5, z), Vector3(0.07, 1.0, 0.07)))
			posts.append(_xf(Vector3(x, 0.02, z), Vector3(0.34, 0.04, 0.34)))
			posts.append(_xf(Vector3(x, 1.02, z), Vector3(0.11, 0.06, 0.11)))
	# row A (z=4.85) open on the left (exit to counter); row B (z=6.05) open on the right (entry)
	for seg: Array in [[4.1, 6.9, 4.85], [2.7, 5.5, 6.05]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		belts.append(_xf(Vector3((x0 + x1) * 0.5, 0.92, seg[2]), Vector3(x1 - x0, 0.07, 0.02)))
	belts.append(_xf(Vector3(6.9, 0.92, 5.45), Vector3(0.02, 0.07, 1.2)))
	_mm(s, _ubox(), posts, Kit.mat(Color(0.75, 0.76, 0.78), 0.25, 0.9))
	_mm(s, _ubox(), belts, Kit.mat(red, 0.6))
	# lane sign on the entry post
	var sp := Vector3(6.9, 1.62, 6.05)
	Kit.box(s, Vector3(0.05, 0.6, 0.05), sp + Vector3(0, -0.32, 0), Kit.mat(STEEL, 0.4, 0.8))
	Kit.box(s, Vector3(1.4, 0.6, 0.05), sp + Vector3(0, 0.15, 0), Kit.mat(GOLD, 0.4, 0.3))
	_txt(s, "EXPRESS LANE", sp + Vector3(0, 0.27, 0.03), 0.2, BLACK, ctx["tfont"], 1.25, false, Color(0, 0, 0, 0), 0)
	_txt(s, "full heal in 3 sec", sp + Vector3(0, 0.03, 0.03), 0.13, BLACK, ctx["sfont"], 1.25, false, Color(0, 0, 0, 0), 0)


## Signature 3: the BoilerQ barrel smoker, puffing away.
static func _ford_smoker(root: Node3D, ctx: Dictionary, red: Color) -> void:
	var s := _node(root, "BoilerQSmoker", Vector3(-6.4, 0, 2.9))
	var iron := Kit.mat(Color(0.1, 0.1, 0.11), 0.55, 0.7)
	Kit.cylinder(s, 0.55, 2.1, Vector3(0, 1.05, 0), iron, -1.0, 16, Vector3(0, 0, 90))
	var xf: Array = [
		_xf(Vector3(-0.75, 0.42, 0), Vector3(0.08, 0.84, 0.9)), _xf(Vector3(0.75, 0.42, 0), Vector3(0.08, 0.84, 0.9)),
		_xf(Vector3(-1.45, 0.8, 0), Vector3(0.75, 0.75, 0.75)),                 # firebox
		_xf(Vector3(0, 1.62, 0.32), Vector3(1.2, 0.05, 0.05)),                   # lid handle
		_xf(Vector3(0, 0.15, 0), Vector3(1.6, 0.05, 0.85)),                      # lower shelf
	]
	_mm(s, _ubox(), xf, iron)
	Kit.cylinder(s, 0.11, 1.5, Vector3(0.8, 2.15, 0), iron, -1.0, 10)
	Kit.box(s, Vector3(0.5, 0.14, 0.02), Vector3(-1.45, 0.7, 0.38), Kit.mat(Color(1.0, 0.45, 0.1), 0.4, 0.0, 4.0))
	_txt(s, "BoilerQ", Vector3(0, 1.08, 0.57), 0.42, GOLD, ctx["tfont"], 1.6, true, Color(0.3, 0.02, 0.02, 0.9), 10)
	var smoke := Kit.mat(Color(0.75, 0.75, 0.75, 0.32), 1.0, 0.0, 0.0, true)
	var puffs: Array = []
	for i in 4:
		var f: float = float(i)
		puffs.append(Transform3D(Basis.from_scale(Vector3.ONE * (0.32 + 0.16 * f)), Vector3(0.8 + 0.15 * f, 3.05 + 0.42 * f, -0.05 * f)))
	var pm := _mm(s, SphereMesh.new(), puffs, smoke, [], "Smoke")
	pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# log pile
	var logs: Array = []
	for i in 6:
		var row: int = 0 if i < 3 else (1 if i < 5 else 2)
		var col: int = i - [0, 3, 5][row]
		logs.append(_xf(Vector3(-2.75 + 0.24 * float(col) + 0.12 * float(row), 0.12 + 0.21 * float(row), 0.15), Vector3(0.22, 0.9, 0.22), Vector3(90, 0, 0)))
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 8
	_mm(s, cm, logs, Kit.mat(Color(0.36, 0.24, 0.14), 0.95))
	Kit.collider(s, Vector3(3.4, 1.7, 1.2), Vector3(-0.65, 0.85, 0))
	# pit sign
	Kit.box(s, Vector3(1.3, 0.55, 0.04), Vector3(0.0, 2.15, -0.45), Kit.mat(Color(0.12, 0.13, 0.12), 0.9))
	_txt(s, "SMOKED SINCE 5 AM", Vector3(0.0, 2.15, -0.42), 0.15, Color(0.95, 0.92, 0.8), ctx["paint_font"], 1.2, false,
		Color(0, 0, 0, 0), 0)
	_omni(s, Vector3(-1.45, 0.75, 0.9), Color(1.0, 0.5, 0.18), 1.1, 4.5, "SmokerGlow")


# =================================================================== WILEY
static func _wiley(root: Node3D, ctx: Dictionary) -> void:
	var teal: Color = ctx["primary"]
	var dark: Color = ctx["secondary"]
	var white: Color = ctx["accent"]
	if _lum(white) < 0.5:
		white = Color(0.95, 0.96, 0.97)
	var umb := Color(0.96, 0.96, 0.95)
	_common(root, ctx, {
		"floor_a": Color(0.52, 0.53, 0.53), "floor_b": Color(0.44, 0.45, 0.46),
		"frame_col": Color(0.85, 0.87, 0.9), "window_frame": Color(0.75, 0.77, 0.8), "window_glow": Color(0.85, 0.95, 1.0),
		"planter_col": Color(0.82, 0.82, 0.8), "banner_cloth": teal,
		"table_top": Color(0.72, 0.55, 0.36), "table_frame": Color(0.85, 0.86, 0.88),
		"bistro_top": Color(0.95, 0.95, 0.95), "chair_col": teal, "square": true,
		"bulb_col": Color(0.95, 0.97, 1.0), "pole_col": Color(0.82, 0.84, 0.86),
		"patio_light": Color(0.95, 0.97, 1.0),
		"tables": [{"p": Vector3(-5.6, 0, 8.4)}, {"p": Vector3(5.6, 0, 8.7)},
			{"k": "bistro", "p": Vector3(-8.7, 0, 6.2), "u": umb}, {"k": "bistro", "p": Vector3(-4.6, 0, 11.3), "u": umb},
			{"k": "bistro", "p": Vector3(4.4, 0, 11.3), "u": teal}, {"k": "bistro", "p": Vector3(8.6, 0, 9.6), "u": umb}],
	})
	# modern sign: white light-box with a teal light line, slim brushed-steel plate
	var s := _main_sign(root, ctx, white, teal.darkened(0.15), Color(0.25, 0.28, 0.3), 10.0, 1.9,
		dark, teal)
	Kit.box(s, Vector3(10.0, 0.05, 0.05), Vector3(0, -1.22, 0.3), Kit.mat(ctx["neon"], 0.3, 0.0, 3.0))
	_glass_canopy(root, -5.7, 7.0, ctx, str(ctx["valance_l"]))
	_glass_canopy(root, 5.7, 7.0, ctx, str(ctx["valance_r"]))
	# slim vertical light fins on the facade
	var fins: Array = []
	for fx: float in [-8.6, -2.6, 2.6, 8.6]:
		fins.append(_xf(Vector3(fx, 6.4, 0.06), Vector3(0.08, 2.6, 0.1)))
	_mm(root, _ubox(), fins, Kit.mat(ctx["neon"], 0.3, 0.0, 2.0), [], "LightFins")
	_service(root, ctx, Color(0.93, 0.94, 0.95), teal, Color(0.8, 0.82, 0.85), teal.lightened(0.3))
	_wiley_wheel(root, ctx, teal)


## Signature: the "Chef's Choice" roulette wheel board.
static func _wiley_wheel(root: Node3D, ctx: Dictionary, teal: Color) -> void:
	var w := _node(root, "ChefsChoiceWheel", Vector3(-6.5, 0, 2.7))
	var frame := Kit.mat(Color(0.86, 0.87, 0.9), 0.25, 0.8)
	var xf: Array = [
		_xf(Vector3(0, 0.2, 0), Vector3(2.9, 0.4, 0.9)),
		_xf(Vector3(-1.3, 2.0, -0.1), Vector3(0.14, 3.6, 0.14)), _xf(Vector3(1.3, 2.0, -0.1), Vector3(0.14, 3.6, 0.14)),
		_xf(Vector3(0, 3.85, -0.1), Vector3(2.9, 0.14, 0.14)),
	]
	_mm(w, _ubox(), xf, frame)
	Kit.collider(w, Vector3(2.9, 3.9, 0.9), Vector3(0, 1.95, 0))
	var c := Vector3(0, 2.25, 0.0)
	var r: float = 1.18
	Kit.cylinder(w, r + 0.1, 0.08, c + Vector3(0, 0, -0.04), Kit.mat(GOLD, 0.3, 0.8), -1.0, 32, Vector3(90, 0, 0))
	var wheel := _node(w, "Wheel", c, Vector3(0, 0, 11))
	var wedge_cols: Array = [teal, GOLD, Color("#FF6B5A"), Color("#8BD650")]
	var labels: Array = ["+15% DMG", "+20% RELOAD", "+25% GADGET", "+30 HP"]
	var pm := PrismMesh.new()
	var seg_w: float = 2.0 * r * tan(PI / 8.0)
	pm.size = Vector3(seg_w, r, 0.06)
	var wx: Array = []
	var wc: Array = []
	for i in 8:
		var th: float = TAU * float(i) / 8.0 + PI / 8.0
		var dir := Vector3(cos(th), sin(th), 0)
		wx.append(Transform3D(Basis(Vector3.BACK, th + PI * 0.5), dir * (r * 0.5) + Vector3(0, 0, 0.02)))
		wc.append(wedge_cols[i % 4])
		var lth: float = rad_to_deg(th)
		if lth > 90.0 and lth < 270.0:
			lth += 180.0
		_txt(wheel, labels[i % 4], dir * (r * 0.6) + Vector3(0, 0, 0.07), 0.15, Color(1, 1, 1), ctx["tfont"], 0.68, true,
			Color(0, 0, 0, 0.8), 6, Vector3(0, 0, lth))
	_mm(wheel, pm, wx, _vc_mat(0.4, 0.0), wc, "Wedges")
	var pegs: Array = []
	for i in 16:
		var th2: float = TAU * float(i) / 16.0
		pegs.append(Transform3D(Basis.from_scale(Vector3.ONE * 0.07), Vector3(cos(th2), sin(th2), 0) * (r + 0.02) + Vector3(0, 0, 0.06)))
	_mm(wheel, SphereMesh.new(), pegs, Kit.mat(Color(0.95, 0.95, 0.95), 0.3, 0.6))
	Kit.cylinder(w, 0.2, 0.16, c + Vector3(0, 0, 0.08), Kit.mat(Color(0.9, 0.9, 0.92), 0.2, 0.9), -1.0, 16, Vector3(90, 0, 0))
	var ptr := MeshInstance3D.new()
	var ppm := PrismMesh.new()
	ppm.size = Vector3(0.3, 0.38, 0.1)
	ptr.mesh = ppm
	ptr.material_override = Kit.mat(Color(0.95, 0.2, 0.2), 0.3, 0.2, 0.6)
	ptr.position = c + Vector3(0, r + 0.2, 0.12)
	ptr.rotation_degrees = Vector3(0, 0, 180)
	w.add_child(ptr)
	Kit.box(w, Vector3(2.75, 0.5, 0.12), Vector3(0, 4.2, -0.05), Kit.mat(BLACK, 0.4))
	_txt(w, "CHEF'S CHOICE", Vector3(0, 4.2, 0.02), 0.34, teal.lightened(0.35), ctx["tfont"], 2.5, true, Color(0, 0, 0, 0.6), 6)
	_txt(w, "spin for today's buff", Vector3(0, 0.25, 0.46), 0.17, Color(0.15, 0.17, 0.2), ctx["sfont"], 2.6, false,
		Color(0, 0, 0, 0), 0)
	_omni(w, c + Vector3(0, 0.6, 1.6), Color(0.85, 1.0, 1.0), 0.9, 4.5, "WheelLight")


# =================================================================== EARHART
static func _earhart(root: Node3D, ctx: Dictionary) -> void:
	var sky: Color = ctx["primary"]
	var navy: Color = ctx["secondary"]
	var cream: Color = ctx["accent"]
	if _lum(cream) < 0.5:
		cream = Color(0.95, 0.9, 0.8)
	_common(root, ctx, {
		"floor_a": Color(0.46, 0.45, 0.43), "floor_b": Color(0.38, 0.37, 0.36),
		"frame_col": GOLD, "banner_cloth": navy, "window_glow": Color(1.0, 0.86, 0.62),
		"table_top": Color(0.6, 0.45, 0.28), "table_frame": navy,
		"bistro_top": cream, "chair_col": navy,
		"tables": [{"p": Vector3(-5.6, 0, 8.4), "u": navy}, {"p": Vector3(-5.6, 0, 11.2), "u": sky},
			{"p": Vector3(5.6, 0, 8.4), "u": sky}, {"p": Vector3(5.6, 0, 11.2), "u": navy},
			{"k": "bistro", "p": Vector3(-8.7, 0, 6.0)}],
		"scorch": [[Vector3(-8.0, 0.035, 12.4), 0.8, false], [Vector3(4.0, 0.035, 12.3), 0.6, false],
			[Vector3(8.7, 0.035, 2.2), 0.6, false], [Vector3(-9.35, 1.2, 0.02), 0.7, true]],
	})
	var s := _main_sign(root, ctx, navy, cream, GOLD, 10.0, 2.0, BLACK, GOLD)
	_earhart_wings(s)
	_awning(root, -5.7, 7.0, sky, cream, str(ctx["valance_l"]), ctx)
	_awning(root, 5.7, 7.0, sky, navy, str(ctx["valance_r"]), ctx)
	_service(root, ctx, navy, GOLD, GOLD, Color(1.0, 0.72, 0.25), Color(1.0, 0.78, 0.35))
	_earhart_propeller(root)
	_earhart_runway(root)
	_earhart_kiosk(root, ctx, navy, cream)
	_earhart_windsock(root)


static func _earhart_wings(sign: Node3D) -> void:
	var xf: Array = []
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var l: float = 1.6 - 0.35 * float(i)
			var y: float = 0.45 - 0.42 * float(i)
			xf.append(_xf(Vector3(side * (5.35 + l * 0.5), y, 0.12), Vector3(l, 0.24, 0.08), Vector3(0, 0, side * (8.0 + 4.0 * float(i)))))
	_mm(sign, _ubox(), xf, Kit.mat(GOLD, 0.25, 0.85), [], "Wings")


## Signature: a three-blade wooden propeller mounted over the title.
static func _earhart_propeller(root: Node3D) -> void:
	var y: float = SIGN_Y + 1.0 + 0.2 + 1.15
	var p := _node(root, "Propeller", Vector3(0, y, 0.35))
	Kit.box(p, Vector3(0.24, 1.3, 0.2), Vector3(0, -0.85, -0.15), Kit.mat(BLACK, 0.4, 0.6))
	Kit.cylinder(p, 0.95, 0.06, Vector3(0, 0, -0.22), Kit.mat(Color(0.12, 0.2, 0.32), 0.5, 0.3), -1.0, 28, Vector3(90, 0, 0))
	Kit.cylinder(p, 1.02, 0.04, Vector3(0, 0, -0.25), Kit.mat(GOLD, 0.3, 0.8), -1.0, 28, Vector3(90, 0, 0))
	var hub := _node(p, "Hub", Vector3.ZERO, Vector3(0, 0, 18))
	var blades: Array = []
	var tips: Array = []
	for i in 3:
		var a: float = TAU * float(i) / 3.0
		var d := Vector3(cos(a), sin(a), 0)
		var bas := Basis(Vector3.BACK, a - PI * 0.5) * Basis(Vector3.UP, deg_to_rad(18))
		blades.append(Transform3D(bas * Basis.from_scale(Vector3(0.26, 1.35, 0.06)), d * 0.82))
		tips.append(Transform3D(bas * Basis.from_scale(Vector3(0.27, 0.22, 0.07)), d * 1.4))
	_mm(hub, _ubox(), blades, Kit.mat(Color(0.5, 0.3, 0.15), 0.45, 0.1))
	_mm(hub, _ubox(), tips, Kit.mat(GOLD, 0.3, 0.8))
	Kit.cylinder(p, 0.24, 0.3, Vector3(0, 0, 0.05), Kit.mat(Color(0.8, 0.8, 0.82), 0.2, 0.9), -1.0, 16, Vector3(90, 0, 0))
	Kit.cylinder(p, 0.22, 0.32, Vector3(0, 0, 0.36), Kit.mat(Color(0.85, 0.15, 0.12), 0.3, 0.4), 0.0, 16, Vector3(90, 0, 0))


## Signature: runway along the center aisle (asphalt, dashes, edge lights, threshold, number).
static func _earhart_runway(root: Node3D) -> void:
	var r := _node(root, "Runway")
	Kit.box(r, Vector3(3.3, 0.012, 11.6), Vector3(0, 0.028, 7.1), Kit.mat(Color(0.17, 0.17, 0.18), 0.9))
	var paint: Array = []
	for i in 5:
		paint.append(_xf(Vector3(0, 0.037, 2.4 + 1.9 * float(i)), Vector3(0.16, 0.006, 1.0)))
	for i in 6:
		paint.append(_xf(Vector3(-1.25 + 0.5 * float(i), 0.037, 12.3), Vector3(0.28, 0.006, 0.9)))
	_mm(r, _ubox(), paint, Kit.mat(Color(0.95, 0.95, 0.92), 0.8))
	_txt(r, "27", Vector3(0, 0.045, 11.15), 0.9, Color(0.95, 0.95, 0.92), null, 0.0, false, Color(0, 0, 0, 0), 0,
		Vector3(-90, 0, 0))
	var lights_w: Array = []
	for i in 13:
		var z: float = 1.6 + 0.92 * float(i)
		for x: float in [-1.75, 1.75]:
			lights_w.append(_xf(Vector3(x, 0.07, z), Vector3(0.13, 0.12, 0.13)))
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 8
	var lw := _mm(r, cm, lights_w, Kit.mat(Color(1.0, 0.92, 0.7), 0.3, 0.0, 4.0), [], "EdgeLights")
	lw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lights_g: Array = []
	for i in 5:
		lights_g.append(_xf(Vector3(-1.5 + 0.75 * float(i), 0.07, 12.95), Vector3(0.14, 0.12, 0.14)))
	var lg := _mm(r, cm, lights_g, Kit.mat(Color(0.3, 1.0, 0.45), 0.3, 0.0, 4.0), [], "ThresholdLights")
	lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Signature: "Aviator Snacks" kiosk with a wing roof and nav lights.
static func _earhart_kiosk(root: Node3D, ctx: Dictionary, navy: Color, cream: Color) -> void:
	var k := _node(root, "AviatorSnacksKiosk", Vector3(-6.4, 0, 2.9))
	Kit.solid_box(k, Vector3(2.6, 1.05, 1.0), Vector3(0, 0.525, 0), Kit.mat(cream, 0.6))
	var xf: Array = [
		_xf(Vector3(0, 1.08, 0.05), Vector3(2.8, 0.06, 1.2)),                       # counter top
		_xf(Vector3(0, 0.55, 0.505), Vector3(2.6, 0.14, 0.02)),                     # stripe
		_xf(Vector3(-1.15, 1.85, -0.3), Vector3(0.1, 1.5, 0.1)), _xf(Vector3(1.15, 1.85, -0.3), Vector3(0.1, 1.5, 0.1)),
	]
	_mm(k, _ubox(), xf, _vc_mat(0.4, 0.0, 0.5), [GOLD, navy, BLACK, BLACK])
	# wing roof (tapered via two slabs) + fascia sign
	Kit.box(k, Vector3(4.2, 0.12, 1.5), Vector3(0, 2.65, 0.0), Kit.mat(Color(0.88, 0.88, 0.86), 0.35, 0.6), Vector3(4, 0, 0))
	Kit.box(k, Vector3(3.2, 0.36, 0.08), Vector3(0, 2.55, 0.78), Kit.mat(navy, 0.4))
	_txt(k, "AVIATOR SNACKS", Vector3(0, 2.55, 0.83), 0.27, GOLD.lightened(0.2), ctx["tfont"], 3.0, true, Color(0, 0, 0, 0.5), 6)
	Kit.sphere(k, 0.09, Vector3(-2.1, 2.68, 0.0), Kit.mat(Color(1.0, 0.1, 0.1), 0.3, 0.0, 4.0))
	Kit.sphere(k, 0.09, Vector3(2.1, 2.68, 0.0), Kit.mat(Color(0.1, 1.0, 0.3), 0.3, 0.0, 4.0))
	_txt(k, "pretzels  •  peanuts  •  plasma cells", Vector3(0, 0.82, 0.52), 0.13, navy.darkened(0.3), ctx["sfont"], 2.4,
		false, Color(0, 0, 0, 0), 0)
	_omni(k, Vector3(0, 2.2, 1.0), Color(1.0, 0.85, 0.55), 0.9, 4.5, "KioskLight")


static func _earhart_windsock(root: Node3D) -> void:
	var w := _node(root, "Windsock", Vector3(-9.35, 0, 11.9))
	Kit.cylinder(w, 0.05, 4.6, Vector3(0, 2.3, 0), Kit.mat(Color(0.85, 0.85, 0.85), 0.3, 0.7), -1.0, 8)
	Kit.collider(w, Vector3(0.25, 4.6, 0.25), Vector3(0, 2.3, 0))
	var sock := _node(w, "Sock", Vector3(0, 4.45, 0), Vector3(0, -28, -76))
	var segs: Array = []
	var cols: Array = []
	for i in 5:
		var r0: float = 0.34 - 0.045 * float(i)
		segs.append(_xf(Vector3(0, 0.25 + 0.5 * float(i), 0), Vector3(r0 * 2.0, 0.5, r0 * 2.0)))
		cols.append(Color(1.0, 0.42, 0.05) if i % 2 == 0 else Color(0.96, 0.96, 0.94))
	var cm := CylinderMesh.new()
	cm.top_radius = 0.44
	cm.bottom_radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 12
	_mm(sock, cm, segs, _vc_mat(0.8), cols)


# =================================================================== HILLENBRAND
static func _hillenbrand(root: Node3D, ctx: Dictionary) -> void:
	var olive: Color = ctx["primary"]
	var bg: Color = ctx["secondary"]
	var green: Color = ctx["neon"]
	if _lum(green) < 0.35:
		green = Color("#B6FF4A")
	_common(root, ctx, {
		"floor_a": Color(0.42, 0.42, 0.41), "floor_b": Color(0.34, 0.34, 0.34),
		"frame_col": GOLD, "banner_cloth": BLACK, "window_glow": Color(0.65, 1.0, 0.75),
		"table_top": Color(0.13, 0.14, 0.14), "table_frame": GOLD_DEEP,
		"bistro_top": GOLD, "chair_col": olive,
		"bulb_col": Color(0.85, 1.0, 0.7),
		"tables": [{"p": Vector3(-5.6, 0, 8.4), "u": BLACK}, {"p": Vector3(-5.6, 0, 11.1), "u": GOLD},
			{"p": Vector3(5.2, 0, 8.6), "u": GOLD}, {"p": Vector3(5.2, 0, 11.2), "u": BLACK},
			{"k": "bistro", "p": Vector3(-8.7, 0, 6.2)}],
	})
	var s := _main_sign(root, ctx, bg.darkened(0.2), green, GOLD, 10.0, 2.0, BLACK, olive.lightened(0.15))
	# terminal prompt + blinking-cursor block flanking the title
	Kit.box(s, Vector3(0.42, 0.11, 0.03), Vector3(4.4, -0.72, 0.29), Kit.mat(green, 0.3, 0.0, 3.0))
	var sub_ctx := ctx.duplicate()
	_awning(root, -5.7, 7.0, Color(0.16, 0.16, 0.16), olive, str(ctx["valance_l"]), sub_ctx)
	_awning(root, 5.7, 7.0, Color(0.16, 0.16, 0.16), olive, str(ctx["valance_r"]), sub_ctx)
	_service(root, ctx, Color(0.12, 0.14, 0.13), green, GOLD, green, Color(0.75, 1.0, 0.8))
	_hill_station_signs(root, ctx)
	_hill_crates(root, ctx, Vector3(-6.6, 0, 2.7), 0)
	_hill_crates(root, ctx, Vector3(8.7, 0, 9.0), 1)
	_hill_finish_line(root, ctx)
	_hill_mile_marker(root, ctx)
	_omni(root, Vector3(-5.6, 2.3, 2.8), Color(0.5, 1.0, 0.65), 0.8, 5.0, "TerminalGlow")


static func _hill_station_signs(root: Node3D, ctx: Dictionary) -> void:
	var st := _node(root, "StationSigns")
	var defs: Array = [["FIREWALL", Vector3(-7.4, 2.38, 2.15), Color("#FF6A2B")],
		["CLICKBAIT", Vector3(-3.9, 2.38, 2.15), Color("#FF3FD2")],
		["DATA CRUNCH", Vector3(7.35, 2.38, 2.15), Color("#3FE3FF")]]
	var chains: Array = []
	for d: Array in defs:
		var p: Vector3 = d[1]
		Kit.box(st, Vector3(1.7, 0.42, 0.06), p, Kit.mat(Color(0.03, 0.04, 0.04), 0.5))
		Kit.box(st, Vector3(1.76, 0.48, 0.04), p + Vector3(0, 0, -0.02), Kit.mat(d[2], 0.3, 0.0, 2.2))
		_txt(st, str(d[0]), p + Vector3(0, 0, 0.04), 0.27, d[2], ctx["tfont"], 1.55, true, Color(0, 0, 0, 0.6), 6)
		for sx: float in [-0.7, 0.7]:
			chains.append(_xf(p + Vector3(sx, 0.36, 0), Vector3(0.025, 0.3, 0.025)))
	_mm(st, _ubox(), chains, Kit.mat(STEEL, 0.4, 0.8))


static func _hill_crates(root: Node3D, ctx: Dictionary, pos: Vector3, variant: int) -> void:
	var c := _node(root, "HeavyAmmoCrates", pos, Vector3(0, -8.0 if variant == 0 else 14.0, 0))
	var olive := Color(0.3, 0.34, 0.17)
	var xf: Array = []
	var cols: Array = []
	var layout: Array = [Vector3(-0.55, 0.32, 0), Vector3(0.55, 0.32, 0), Vector3(-0.55, 0.32, -0.7), Vector3(0.55, 0.32, -0.7),
		Vector3(0.0, 0.96, -0.35), Vector3(0.0, 0.96, 0.25), Vector3(0.1, 1.6, -0.1)]
	if variant == 1:
		layout = [Vector3(-0.55, 0.32, 0), Vector3(0.55, 0.32, 0), Vector3(0, 0.96, -0.05), Vector3(0.05, 1.6, 0.05)]
	for i in layout.size():
		var p: Vector3 = layout[i]
		xf.append(_xf(p, Vector3(1.05, 0.62, 0.62), Vector3(0, float((i * 37) % 11) - 5.0, 0)))
		cols.append(olive.darkened(float((i * 53) % 7) * 0.03))
	_mm(c, _ubox(), xf, _vc_mat(0.85), cols, "Crates")
	var bands: Array = []
	for i in layout.size():
		var p2: Vector3 = layout[i]
		for sx: float in [-0.35, 0.35]:
			bands.append(_xf(p2 + Vector3(sx, 0, 0), Vector3(0.06, 0.64, 0.64), Vector3(0, float((i * 37) % 11) - 5.0, 0)))
	_mm(c, _ubox(), bands, Kit.mat(Color(0.14, 0.14, 0.12), 0.6, 0.6))
	var front: Vector3 = layout[0] if variant == 0 else layout[0]
	var yel := Color(0.98, 0.82, 0.2)
	_txt(c, "HEAVY AMMO", Vector3(front.x, front.y + 0.08, front.z + 0.33), 0.17, yel, ctx["tfont"], 0.95, false, Color(0, 0, 0, 0), 0)
	_txt(c, "-20%", Vector3(layout[1].x, layout[1].y, layout[1].z + 0.33), 0.32, yel, ctx["tfont"], 0.9, false, Color(0, 0, 0, 0), 0)
	var hmax: float = 2.0 if variant == 0 else 1.95
	Kit.collider(c, Vector3(2.2, hmax, 1.4 if variant == 0 else 0.8), Vector3(0, hmax * 0.5, -0.35 if variant == 0 else 0.0))


static func _hill_finish_line(root: Node3D, ctx: Dictionary) -> void:
	# Finish-line arch spanning the patio ENTRANCE (front edge): players walk through it,
	# and it stays out of the sign/menu keep-out cone (|x|<=6, z 0..10) in front of the facade.
	var hw := 4.6
	var ph := 3.9
	var f := _node(root, "FinishLineBanner", Vector3(0, 0, 15.0))
	var posts: Array = [_xf(Vector3(-hw, ph * 0.5, 0), Vector3(0.14, ph, 0.14)), _xf(Vector3(hw, ph * 0.5, 0), Vector3(0.14, ph, 0.14)),
		_xf(Vector3(-hw, 0.06, 0), Vector3(0.45, 0.12, 0.45)), _xf(Vector3(hw, 0.06, 0), Vector3(0.45, 0.12, 0.45)),
		_xf(Vector3(0, ph, 0), Vector3(hw * 2.0 + 0.25, 0.08, 0.08))]
	_mm(f, _ubox(), posts, Kit.mat(Color(0.12, 0.12, 0.12), 0.4, 0.8))
	Kit.collider(f, Vector3(0.3, ph, 0.3), Vector3(-hw, ph * 0.5, 0))
	Kit.collider(f, Vector3(0.3, ph, 0.3), Vector3(hw, ph * 0.5, 0))
	var bw := hw * 2.0 - 0.4
	var b := _node(f, "Banner", Vector3(0, ph - 0.5, 0))
	Kit.box(b, Vector3(bw, 0.82, 0.04), Vector3.ZERO, Kit.mat(Color(0.97, 0.97, 0.95), 0.8))
	var sq: Array = []
	var n := int(bw / 0.2)
	var x0 := -0.2 * float(n - 1) * 0.5
	for row in 2:
		for i in n:
			if (i + row) % 2 == 0:
				for y: float in [0.31, -0.31]:
					sq.append(_xf(Vector3(x0 + 0.2 * float(i), y + (0.05 if row == 0 else -0.05) * signf(y), 0.0), Vector3(0.2, 0.1, 0.06)))
	_mm(b, _ubox(), sq, Kit.mat(Color(0.05, 0.05, 0.05), 0.7))
	_txt(b, "YOU MADE IT!", Vector3(0, 0, 0.04), 0.4, Color(0.85, 0.1, 0.08), ctx["tfont"], bw - 0.4, false, Color(0, 0, 0, 0), 0)
	_txt(b, "COME BACK ALIVE", Vector3(0, 0, -0.04), 0.34, BLACK, ctx["tfont"], bw - 0.4, false, Color(0, 0, 0, 0), 0, Vector3(0, 180, 0))


static func _hill_mile_marker(root: Node3D, _ctx: Dictionary) -> void:
	var m := _node(root, "MileMarker", Vector3(-9.0, 0, 12.2))
	var xf: Array = [_xf(Vector3(-0.6, 1.2, -0.05), Vector3(0.09, 2.4, 0.09)), _xf(Vector3(0.6, 1.2, -0.05), Vector3(0.09, 2.4, 0.09))]
	_mm(m, _ubox(), xf, Kit.mat(Color(0.6, 0.62, 0.64), 0.3, 0.8))
	Kit.box(m, Vector3(1.75, 1.15, 0.05), Vector3(0, 2.15, 0), Kit.mat(Color(0.95, 0.95, 0.95), 0.5))
	Kit.box(m, Vector3(1.65, 1.05, 0.06), Vector3(0, 2.15, 0), Kit.mat(Color(0.0, 0.42, 0.25), 0.5))
	var hw := _font(["Arial", "Helvetica"], 700)
	_txt(m, "LAST STOP WEST", Vector3(0, 2.5, 0.04), 0.2, Color.WHITE, hw, 1.5, false, Color(0, 0, 0, 0), 0)
	_txt(m, "MILE 0", Vector3(0, 2.18, 0.04), 0.36, Color.WHITE, hw, 1.5, false, Color(0, 0, 0, 0), 0)
	_txt(m, "PMU  0.8 MI  >", Vector3(0, 1.84, 0.04), 0.18, Color.WHITE, hw, 1.5, false, Color(0, 0, 0, 0), 0)
	Kit.collider(m, Vector3(1.4, 2.6, 0.2), Vector3(0, 1.3, -0.05))


# =================================================================== WINDSOR
static func _windsor(root: Node3D, ctx: Dictionary) -> void:
	var brown: Color = ctx["primary"]
	var cream: Color = ctx["secondary"]
	var green: Color = ctx["accent"]
	var red := Color(0.72, 0.07, 0.07)
	_common(root, ctx, {
		"floor_a": Color(0.4, 0.24, 0.18), "floor_b": Color(0.32, 0.19, 0.15),
		"frame_col": Color(0.86, 0.82, 0.72), "banner_cloth": red, "window_frame": Color(0.18, 0.12, 0.08),
		"window_glow": Color(1.0, 0.78, 0.45),
		"planter_col": Color(0.3, 0.2, 0.14),
		"table_top": Color(0.45, 0.3, 0.18), "table_frame": Color(0.15, 0.15, 0.15),
		"bistro_top": Color(0.2, 0.2, 0.2), "chair_col": green, "lanterns": true,
		"pole_col": Color(0.1, 0.16, 0.12),
		"banners": [-9.45],
		"tables": [{"p": Vector3(-5.6, 0, 8.5), "u": green}, {"p": Vector3(-5.6, 0, 11.3), "u": red},
			{"p": Vector3(4.9, 0, 9.4), "u": red},
			{"k": "bistro", "p": Vector3(-8.7, 0, 6.2)}, {"k": "bistro", "p": Vector3(4.6, 0, 11.6)}],
	})
	var s := _main_sign(root, ctx, green, GOLD.lightened(0.1), Color(0.95, 0.9, 0.78), 10.0, 2.0,
		Color(0.84, 0.8, 0.7), Color(0.22, 0.14, 0.08))
	# half-timber braces beside the sign
	var tim: Array = []
	for side: float in [-1.0, 1.0]:
		tim.append(_xf(Vector3(side * 6.3, SIGN_Y, 0.06), Vector3(0.18, 2.4, 0.08)))
		tim.append(_xf(Vector3(side * 7.5, SIGN_Y, 0.06), Vector3(0.18, 2.4, 0.08)))
		tim.append(_xf(Vector3(side * 6.9, SIGN_Y, 0.07), Vector3(0.16, 2.65, 0.08), Vector3(0, 0, 27)))
		tim.append(_xf(Vector3(side * 6.9, SIGN_Y, 0.075), Vector3(0.16, 2.65, 0.08), Vector3(0, 0, -27)))
		tim.append(_xf(Vector3(side * 6.9, SIGN_Y + 1.2, 0.06), Vector3(1.4, 0.16, 0.08)))
		tim.append(_xf(Vector3(side * 6.9, SIGN_Y - 1.2, 0.06), Vector3(1.4, 0.16, 0.08)))
	Kit.box(root, Vector3(1.4, 2.4, 0.04), Vector3(-6.9, SIGN_Y, 0.03), Kit.mat(Color(0.88, 0.84, 0.74), 0.9))
	Kit.box(root, Vector3(1.4, 2.4, 0.04), Vector3(6.9, SIGN_Y, 0.03), Kit.mat(Color(0.88, 0.84, 0.74), 0.9))
	_mm(root, _ubox(), tim, Kit.mat(Color(0.2, 0.13, 0.08), 0.85), [], "HalfTimber")
	_awning(root, -5.7, 7.0, brown, cream, str(ctx["valance_l"]), ctx, 9)
	_awning(root, 5.7, 7.0, brown, cream, str(ctx["valance_r"]), ctx, 9)
	_service(root, ctx, Color(0.3, 0.19, 0.11), GOLD, GOLD_DEEP, GOLD.lightened(0.15))
	_windsor_ivy(root)
	_windsor_phone_box(root, ctx, red)
	_windsor_fireplace(root, ctx)
	_windsor_pub_sign(root, ctx, green)
	# wall lanterns flanking the door
	var lx: Array = [_xf(Vector3(-2.1, 2.75, 0.2), Vector3(0.2, 0.3, 0.2)), _xf(Vector3(2.1, 2.75, 0.2), Vector3(0.2, 0.3, 0.2))]
	_mm(root, _ubox(), lx, Kit.mat(WARM, 0.3, 0.0, 1.4), [], "WallLanterns")


static func _windsor_ivy(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1937
	var xf: Array = []
	var cols: Array = []
	var patches: Array = [[Vector2(-9.6, 0.4), Vector2(-8.4, 4.0), 40], [Vector2(8.6, 0.4), Vector2(9.8, 3.6), 30],
		[Vector2(-5.6, 6.9), Vector2(-4.2, 7.5), 12], [Vector2(3.8, 6.9), Vector2(5.6, 7.4), 12],
		[Vector2(-3.4, 2.75), Vector2(-2.0, 3.1), 8]]
	for p: Array in patches:
		var a: Vector2 = p[0]
		var b: Vector2 = p[1]
		for i in int(p[2]):
			var x: float = rng.randf_range(a.x, b.x)
			var y: float = rng.randf_range(a.y, b.y)
			var s: float = rng.randf_range(0.22, 0.42)
			xf.append(_xf(Vector3(x, y, 0.08), Vector3(s, s * 0.85, 0.12)))
			cols.append(Color(0.16, 0.36, 0.14).darkened(rng.randf_range(0.0, 0.35)))
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	_mm(root, sm, xf, _vc_mat(0.9), cols, "Ivy")


## Signature: red telephone-box style kiosk (original design, glowing panes).
static func _windsor_phone_box(root: Node3D, ctx: Dictionary, red: Color) -> void:
	var red_box := Color(0.78, 0.07, 0.07) if _lum(red) < 0.05 else red.lightened(0.15)
	var k := _node(root, "PhoneBoxKiosk", Vector3(-6.6, 0, 2.7), Vector3(0, 12, 0))
	Kit.solid_box(k, Vector3(1.2, 2.55, 1.2), Vector3(0, 1.275, 0), Kit.mat(red_box, 0.45, 0.1))
	var xf: Array = [
		_xf(Vector3(0, 0.08, 0), Vector3(1.32, 0.16, 1.32)),
		_xf(Vector3(0, 2.62, 0), Vector3(1.34, 0.14, 1.34)),
		_xf(Vector3(0, 2.95, 0), Vector3(0.7, 0.18, 0.7)),
	]
	_mm(k, _ubox(), xf, Kit.mat(red_box.darkened(0.1), 0.45, 0.1))
	Kit.cylinder(k, 0.68, 1.3, Vector3(0, 2.68, 0), Kit.mat(red_box.darkened(0.1), 0.45, 0.1), -1.0, 16, Vector3(0, 0, 90))
	# header strips (front + side) and glowing window panes
	var hdr := Kit.mat(Color(0.06, 0.06, 0.06), 0.5)
	Kit.box(k, Vector3(0.95, 0.2, 0.02), Vector3(0, 2.38, 0.61), hdr)
	Kit.box(k, Vector3(0.02, 0.2, 0.95), Vector3(0.61, 2.38, 0), hdr)
	_txt(k, "SHOP", Vector3(0, 2.38, 0.63), 0.16, Color(0.98, 0.98, 0.95), ctx["sfont"], 0.8, true, Color(0, 0, 0, 0), 0)
	_txt(k, "SHOP", Vector3(0.63, 2.38, 0), 0.16, Color(0.98, 0.98, 0.95), ctx["sfont"], 0.8, true, Color(0, 0, 0, 0), 0,
		Vector3(0, 90, 0))
	var panes: Array = []
	for row in 6:
		for col in 3:
			var py: float = 0.95 + 0.22 * float(row)
			var pxx: float = -0.28 + 0.28 * float(col)
			panes.append(_xf(Vector3(pxx, py, 0.605), Vector3(0.22, 0.17, 0.01)))
			panes.append(_xf(Vector3(0.605, py, pxx), Vector3(0.01, 0.17, 0.22)))
	var pm := _mm(k, _ubox(), panes, Kit.mat(Color(1.0, 0.88, 0.6), 0.3, 0.0, 1.6), [], "Panes")
	pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Kit.box(k, Vector3(0.04, 0.3, 0.04), Vector3(0.38, 1.15, 0.63), Kit.mat(Color(0.1, 0.1, 0.1), 0.4, 0.8))


## Signature: outdoor brick hearth (limestone surround, open firebox facing the patio, real fire glow).
static func _windsor_fireplace(root: Node3D, ctx: Dictionary) -> void:
	var f := _node(root, "Fireplace", Vector3(8.45, 0, 7.4), Vector3(0, -38, 0))
	var brick := Kit.mat(Color(0.36, 0.15, 0.1), 0.95)
	var stone := Kit.mat(Color(0.74, 0.7, 0.6), 0.85)
	Kit.collider(f, Vector3(2.3, 1.7, 1.1), Vector3(0, 0.85, -0.05))
	# brick mass: two piers, back wall, chimney breast + stack
	var xf: Array = [
		_xf(Vector3(-0.85, 0.75, 0), Vector3(0.6, 1.5, 1.0)), _xf(Vector3(0.85, 0.75, 0), Vector3(0.6, 1.5, 1.0)),
		_xf(Vector3(0, 0.8, -0.42), Vector3(1.1, 1.6, 0.16)),
		_xf(Vector3(0, 1.3, -0.05), Vector3(1.1, 0.4, 0.9)),
		_xf(Vector3(0, 2.3, -0.2), Vector3(1.5, 1.4, 0.6)),
		_xf(Vector3(0, 3.5, -0.25), Vector3(0.75, 1.1, 0.5)),
	]
	_mm(f, _ubox(), xf, brick)
	# mortar courses on the front faces (one multimesh)
	var mortar: Array = []
	for i in 6:
		var y: float = 0.22 + 0.22 * float(i)
		for sx: float in [-0.85, 0.85]:
			mortar.append(_xf(Vector3(sx, y, 0.505), Vector3(0.6, 0.025, 0.01)))
	for i in 5:
		mortar.append(_xf(Vector3(0, 1.75 + 0.24 * float(i), 0.105), Vector3(1.5, 0.025, 0.01)))
	_mm(f, _ubox(), mortar, Kit.mat(Color(0.62, 0.56, 0.48), 0.95), [], "Mortar")
	# limestone surround: hearth slab, lintel, mantel, chimney cap
	var st: Array = [
		_xf(Vector3(0, 0.06, 0.25), Vector3(2.4, 0.12, 1.5)),
		_xf(Vector3(0, 1.12, 0.52), Vector3(1.24, 0.22, 0.06)),
		_xf(Vector3(0, 1.55, 0.05), Vector3(2.45, 0.12, 1.15)),
		_xf(Vector3(0, 4.1, -0.25), Vector3(0.9, 0.12, 0.65)),
	]
	_mm(f, _ubox(), st, stone, [], "Limestone")
	# firebox (dark), log grate + flames visible from the front
	Kit.box(f, Vector3(1.1, 0.98, 0.04), Vector3(0, 0.6, -0.32), Kit.mat(Color(0.04, 0.025, 0.02), 1.0))
	var logs: Array = [_xf(Vector3(0, 0.22, 0.05), Vector3(0.85, 0.12, 0.12), Vector3(0, 12, 0)),
		_xf(Vector3(0, 0.3, -0.05), Vector3(0.8, 0.12, 0.12), Vector3(0, -15, 0))]
	_mm(f, _ubox(), logs, Kit.mat(Color(0.2, 0.12, 0.07), 0.95))
	var flame: Array = [
		Transform3D(Basis.from_scale(Vector3(0.26, 0.5, 0.2)), Vector3(-0.17, 0.55, 0.0)),
		Transform3D(Basis.from_scale(Vector3(0.24, 0.62, 0.2)), Vector3(0.12, 0.6, 0.02)),
		Transform3D(Basis.from_scale(Vector3(0.62, 0.16, 0.3)), Vector3(0, 0.36, 0.05)),
	]
	var fm := _mm(f, SphereMesh.new(), flame, Kit.mat(Color(1.0, 0.5, 0.1), 0.3, 0.0, 3.5), [], "Flames")
	fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# mantel lanterns + plaque
	var lan: Array = [_xf(Vector3(-0.95, 1.76, 0.25), Vector3(0.16, 0.3, 0.16)), _xf(Vector3(0.95, 1.76, 0.25), Vector3(0.16, 0.3, 0.16))]
	_mm(f, _ubox(), lan, Kit.mat(WARM, 0.3, 0.0, 1.4), [], "MantelLanterns")
	Kit.box(f, Vector3(1.2, 0.32, 0.03), Vector3(0, 2.25, 0.115), Kit.mat(Color(0.12, 0.2, 0.13), 0.6))
	_txt(f, "WARM HANDS, WARM HEARTS", Vector3(0, 2.25, 0.135), 0.13, GOLD.lightened(0.1), ctx["sfont"], 1.1, false,
		Color(0, 0, 0, 0), 0)
	_omni(f, Vector3(0, 0.9, 1.0), Color(1.0, 0.55, 0.2), 1.6, 6.5, "FireGlow")


## Signature: freestanding English pub sign on a gallows post, angled to read from the patio + street.
static func _windsor_pub_sign(root: Node3D, ctx: Dictionary, green: Color) -> void:
	var p := _node(root, "PubSign", Vector3(8.7, 0, 3.4), Vector3(0, -18, 0))
	var iron := Kit.mat(Color(0.08, 0.08, 0.08), 0.4, 0.8)
	var xf: Array = [
		_xf(Vector3(0.9, 1.75, 0), Vector3(0.14, 3.5, 0.14)),                       # post
		_xf(Vector3(0.9, 0.08, 0), Vector3(0.45, 0.16, 0.45)),                      # foot
		_xf(Vector3(0.0, 3.42, 0), Vector3(1.95, 0.08, 0.08)),                      # gallows arm
		_xf(Vector3(0.55, 3.1, 0), Vector3(0.05, 0.75, 0.05), Vector3(0, 0, -45)),   # brace
		_xf(Vector3(-0.55, 3.3, 0), Vector3(0.025, 0.16, 0.025)), _xf(Vector3(0.55 - 0.25, 3.3, 0), Vector3(0.025, 0.16, 0.025)),
	]
	_mm(p, _ubox(), xf, iron)
	Kit.collider(p, Vector3(0.3, 3.5, 0.3), Vector3(0.9, 1.75, 0))
	var pc := Vector3(-0.12, 2.55, 0)
	Kit.box(p, Vector3(1.5, 1.35, 0.08), pc, Kit.mat(GOLD_DEEP, 0.4, 0.6))
	Kit.box(p, Vector3(1.36, 1.21, 0.1), pc, Kit.mat(green, 0.6))
	var pub := _font(["Old English Text MT", "Georgia", "Times New Roman"], 700)
	for side: float in [1.0, -1.0]:
		var off := Vector3(0, 0, 0.056 * side)
		_txt(p, "The Windsor", pc + off + Vector3(0, 0.3, 0), 0.26, GOLD.lightened(0.2), pub, 1.22, false,
			Color(0, 0, 0, 0.6), 4, Vector3(0, 0.0 if side > 0.0 else 180.0, 0))
		_txt(p, "Arms", pc + off + Vector3(0, -0.05, 0), 0.4, GOLD.lightened(0.2), pub, 1.2, false,
			Color(0, 0, 0, 0.6), 4, Vector3(0, 0.0 if side > 0.0 else 180.0, 0))
		_txt(p, "FREE HOUSE  •  ALL WELCOME", pc + off + Vector3(0, -0.42, 0), 0.1, Color(0.95, 0.9, 0.78), ctx["sfont"],
			1.15, false, Color(0, 0, 0, 0), 0, Vector3(0, 0.0 if side > 0.0 else 180.0, 0))


# =================================================================== GENERIC
static func _generic(root: Node3D, ctx: Dictionary) -> void:
	var p: Color = ctx["primary"]
	var s2: Color = ctx["secondary"]
	_common(root, ctx, {
		"banner_cloth": BLACK, "table_top": Color(0.2, 0.2, 0.2), "table_frame": GOLD_DEEP,
		"tables": [{"p": Vector3(-5.6, 0, 8.4), "u": GOLD}, {"p": Vector3(5.6, 0, 8.6), "u": BLACK},
			{"p": Vector3(-5.6, 0, 11.2), "u": BLACK}, {"p": Vector3(5.6, 0, 11.2), "u": GOLD}],
	})
	_main_sign(root, ctx, s2, _ink(s2, p), GOLD, 10.0, 2.0, BLACK, GOLD)
	_awning(root, -5.7, 7.0, p, BLACK, str(ctx["valance_l"]), ctx)
	_awning(root, 5.7, 7.0, p, BLACK, str(ctx["valance_r"]), ctx)
	_service(root, ctx, BLACK, GOLD, GOLD, GOLD)
	Kit.planter(root, Vector3(-6.5, 0, 3.0), Vector3(2.4, 0.6, 0.8), Color(0.18, 0.18, 0.19))


# =================================================================== shutter (closed Sundays)
## Roll-down shutter over the counter; hidden by default, gameplay toggles `visible` on Sundays.
static func _shutter(root: Node3D, ctx: Dictionary) -> void:
	var sh := _node(root, "Shutter", COUNTER_POS + Vector3(0, 0, 0.42))
	sh.visible = false
	Kit.box(sh, Vector3(3.9, 2.2, 0.05), Vector3(0, 1.1, 0), Kit.mat(Color(0.55, 0.57, 0.6), 0.45, 0.8))
	var slats: Array = []
	for i in 14:
		slats.append(_xf(Vector3(0, 0.1 + 0.155 * float(i), 0.03), Vector3(3.9, 0.03, 0.02)))
	_mm(sh, _ubox(), slats, Kit.mat(Color(0.35, 0.37, 0.4), 0.5, 0.8))
	Kit.box(sh, Vector3(4.0, 0.3, 0.3), Vector3(0, 2.3, -0.05), Kit.mat(Color(0.3, 0.3, 0.32), 0.5, 0.7))
	_txt(sh, "CLOSED SUNDAYS", Vector3(0, 1.2, 0.05), 0.36, Color(0.9, 0.1, 0.1), ctx["tfont"], 3.4, false, Color(1, 1, 1, 0.8), 6)
