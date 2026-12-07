extends RefCounted
## PMU Atlas Family Marketplace — the mega food-hall rest stop (REST STOPS team, art-retail).
## API (CONTRACT §5): static func build(parent: Node3D, stop: Dictionary) -> Dictionary (local anchors).
## Wider footprint x in [-14,14]. Limestone collegiate-gothic portal, gold+black marquee with chaser bulbs,
## a "food street" of mini stall kiosks built from stop.stalls, long communal tables and string lights.

const Kit := preload("res://gameplay/reststops/storefronts/StorefrontKit.gd")
const Hfs := preload("res://gameplay/reststops/storefronts/HfsRetailFront.gd")

const GOLD := Color(0.81, 0.73, 0.57)      # Purdue "Boilermaker gold"-ish
const RUSH := Color(0.86, 0.67, 0.22)
const LIMESTONE := Color(0.84, 0.8, 0.71)
const BRICK := Color(0.5, 0.27, 0.2)

const DEFAULTS := {
	"pmu_food_hall": {"title": "ATLAS FAMILY MARKETPLACE", "subtitle": "PURDUE MEMORIAL UNION", "primary": "#CFB991",
		"secondary": "#111111", "accent": "#DAAA00", "neon": "#FFD54A",
		"lines": ["Chef's Sampler (any stall) ..... 150 BB", "Union Med-Kit ..... 200 BB", "Food Court Frenzy (meal) ..... 225 BB",
			"Ammo Variety Pack ..... 90 BB", "Boilermaker Market Snacks ..... 25 BB"]},
}

## Fallback stall list (real PMU Atlas Family Marketplace lineup, Dec 2026) with original color identities.
const DEFAULT_STALLS := [
	{"name": "Walk On's", "color": "#5B2A86", "accent": "#F2C230", "font": "slab"},
	{"name": "Pizza and Parm", "color": "#B22222", "accent": "#F5EBDC", "font": "round"},
	{"name": "BBQ District", "color": "#3B2416", "accent": "#E8812C", "font": "impact"},
	{"name": "Sol Torro", "color": "#E2572B", "accent": "#FFD23F", "font": "black"},
	{"name": "Main Street Poke", "color": "#1F8A8A", "accent": "#FF8C69", "font": "round"},
	{"name": "Sushi Boss", "color": "#121212", "accent": "#D0021B", "font": "impact"},
	{"name": "Aatish", "color": "#C2185B", "accent": "#FFB300", "font": "serif"},
	{"name": "Chef Bill Kim", "color": "#2E2E2E", "accent": "#7BC043", "font": "clean"},
]


static func build(parent: Node3D, stop: Dictionary) -> Dictionary:
	var c: Dictionary = Hfs.ctx(stop, DEFAULTS)
	if str(c["style"]).is_empty():
		c["style"] = "pmu_food_hall"
	var root := Node3D.new()
	root.name = "FoodHall_PMU"
	parent.add_child(root)
	var a: Dictionary = Kit.default_anchors()
	var mb := Hfs.mb_new()
	var gold: Color = c["primary"]
	var black: Color = c["secondary"]
	var accent: Color = c["accent"]
	var stalls: Array = _stall_list(stop)
	_portal(root, mb, c, gold, black)
	var raw_stalls: Variant = stop.get("stalls", [])
	var n_total: int = (raw_stalls as Array).size() if raw_stalls is Array and not (raw_stalls as Array).is_empty() else stalls.size()
	_marquee(root, mb, c, gold, black, accent, n_total)
	# main market counter (Boilermaker Market) right of the portal; clerk behind facing +Z
	Hfs.service(root, mb, c, a, 5.0, 2.9, 3.6, black, gold, gold, "UNION SPECIALS", accent.lightened(0.2), 2.45, -1.0)
	var cb := Hfs.label(root, "BOILERMAKER MARKET", Vector3(5.0, 0.62, 3.29), 3.2, 0.32, gold, "serif_caps", Color(0, 0, 0, 0.8), 6, true)
	cb.name = "CounterName"
	# heal side: Union glow window + OPEN
	Hfs.glow_window(mb, Vector3(-5.0, 1.8, 0.06), Vector2(3.4, 2.1), black, Color(1.0, 0.86, 0.6), 0.9, 3)
	Hfs.open_sign(root, mb, Vector3(-5.0, 2.25, 0.2), c["neon"], 0.42)
	# stall street
	_stalls(root, mb, stalls)
	# communal tables (two long tables either side of the central aisle)
	for sx in [-1.0, 1.0]:
		_long_table(root, mb, Vector3(sx * 3.3, 0, 8.4), 5.2, gold, black)
	# string lights zig-zag over the food street + entrance
	Hfs.strands(root, mb, [
		[Vector3(-12.6, 3.6, 2.5), Vector3(12.6, 3.6, 5.0)],
		[Vector3(12.6, 3.6, 5.0), Vector3(-12.6, 3.6, 7.6)],
		[Vector3(-12.6, 3.6, 7.6), Vector3(12.6, 3.6, 10.2)],
		[Vector3(12.6, 3.6, 10.2), Vector3(-12.6, 3.6, 12.6)]], Color(1.0, 0.82, 0.5), Vector3(0, 3.0, 8.0), 14, 0.55, 1.0, 13.0)
	# apocalypse dressing: sandbags at the street mouth, painted sign, scorch
	Hfs.sandbags(root, mb, -6.0, -1.8, 13.6, 2.0)
	Hfs.sandbags(root, mb, 1.8, 6.0, 13.6, 5.0)
	Hfs.safe_zone_sign(root, mb, Vector3(-3.9, 0, 13.15), 5.0, "SAFE ZONE", "UNION RULES: NO ROBOTS, NO RUNNING")
	_barricade(root, mb, Vector3(-8.6, 0, 13.4), -12.0)
	Hfs.scorch(mb, [Vector3(-9.5, 12.4, 1.2), Vector3(2.5, 13.0, 0.8), Vector3(11.5, 2.0, 1.0)],
		[Vector3(-11.5, 5.2, 1.0), Vector3(9.8, 7.4, 0.8)])
	# planters flanking the portal (outside the door lane)
	Hfs.planter(root, mb, Vector3(-2.75, 0, 1.0), Vector3(1.1, 0.6, 0.9), LIMESTONE.darkened(0.1))
	Hfs.planter(root, mb, Vector3(2.75, 0, 1.0), Vector3(1.1, 0.6, 0.9), LIMESTONE.darkened(0.1))
	Hfs.mb_commit(root, mb, "PMU")
	a["heal"] = Transform3D(Basis(), Vector3(-5.0, 0, 3.4))
	a["respawn"] = Transform3D(Basis(), Vector3(0, 0, 9.0))
	a["workbench"] = Transform3D(Basis(), Vector3(4.6, 0, 12.6))
	a["terminal"] = Transform3D(Basis(), Vector3(-1.0, 0, 12.4))
	a["bus"] = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(11.8, 0, 13.0))
	a["icon_height"] = 16.0
	if bool(c["closed_sundays"]):
		Hfs.shutter(parent, c, (a["counter"] as Transform3D).origin, 3.6)
	return a


static func _stall_list(stop: Dictionary) -> Array:
	var out: Array = []
	var raw: Variant = stop.get("stalls", [])
	if raw is Array:
		for i in (raw as Array).size():
			var e: Variant = raw[i]
			var d: Dictionary = DEFAULT_STALLS[i % DEFAULT_STALLS.size()].duplicate()
			if e is String:
				d["name"] = e
				d.merge(_match_default(e), true)
			elif e is Dictionary:
				var nm: String = str(e.get("name", e.get("title", d["name"])))
				d["name"] = nm
				d.merge(_match_default(nm), true)
				var cols: Variant = e.get("colors", {})
				if e.has("color"):
					d["color"] = str(e["color"])
				elif cols is Dictionary and (cols as Dictionary).has("primary"):
					d["color"] = str(cols["primary"])
				if e.has("accent"):
					d["accent"] = str(e["accent"])
				elif cols is Dictionary and (cols as Dictionary).has("accent"):
					d["accent"] = str(cols["accent"])
			out.append(d)
	if out.is_empty():
		out = DEFAULT_STALLS.duplicate(true)
	return out.slice(0, 8)


static func _match_default(nm: String) -> Dictionary:
	for d: Dictionary in DEFAULT_STALLS:
		if str(d["name"]).to_lower() == nm.to_lower():
			return {"color": d["color"], "accent": d["accent"], "font": d["font"]}
	return {}


## Limestone collegiate-gothic portal around the door: buttress piers, pointed arch, glowing tracery window.
static func _portal(root: Node3D, mb: Dictionary, c: Dictionary, gold: Color, black: Color) -> void:
	var ls: Material = Kit.mat(LIMESTONE, 0.85)
	var ls2: Material = Kit.mat(LIMESTONE.darkened(0.12), 0.85)
	# piers
	for sx in [-1.0, 1.0]:
		Hfs.mb_box(mb, ls, Vector3(1.0, 8.4, 0.6), Vector3(sx * 2.1, 4.2, 0.3))
		Hfs.mb_box(mb, ls2, Vector3(1.2, 0.5, 0.7), Vector3(sx * 2.1, 0.25, 0.32))
		for k in 3:
			Hfs.mb_box(mb, ls2, Vector3(1.1, 0.12, 0.66), Vector3(sx * 2.1, 2.6 + 2.2 * float(k), 0.32))
		Hfs.mb_add(mb, Hfs.m_prism(Vector3(1.0, 0.9, 0.6)), Vector3(sx * 2.1, 8.85, 0.3), ls)
		Kit.collider(root, Vector3(1.0, 3.0, 0.6), Vector3(sx * 2.1, 1.5, 0.3))
		# gold+black hanging banners on the piers
		Kit.banner(root, Vector3(sx * 2.62, 7.0, 0.0), black if sx < 0 else gold, "BOILER UP" if sx < 0 else "PMU",
			gold if sx < 0 else black, Vector2(0.75, 2.4))
	# lintel + pointed arch over the door (door 2.4 x 2.8)
	Hfs.mb_box(mb, ls, Vector3(3.4, 0.4, 0.5), Vector3(0, 3.05, 0.25))
	for sx in [-1.0, 1.0]:
		Hfs.mb_box(mb, ls2, Vector3(1.75, 0.35, 0.45), Vector3(sx * 0.68, 3.65, 0.22), Vector3(0, 0, -sx * 38.0))
	# glowing tracery window above (like the PMU tower at night)
	var glow: Material = Kit.mat(Color(1.0, 0.85, 0.55), 0.4, 0.0, 1.3)
	Hfs.mb_box(mb, glow, Vector3(3.2, 3.6, 0.04), Vector3(0, 6.2, 0.06))
	Hfs.mb_sph(mb, glow, 1.6, Vector3(0, 8.0, 0.06), 0.08, false, Vector3(90, 0, 0), 20)
	var mull: Material = Kit.mat(LIMESTONE.darkened(0.2), 0.8)
	for i in 5:
		Hfs.mb_box(mb, mull, Vector3(0.08, 4.8, 0.1), Vector3(-1.28 + 0.64 * float(i), 6.6, 0.1))
	for j in 5:
		Hfs.mb_box(mb, mull, Vector3(3.2, 0.06, 0.1), Vector3(0, 4.6 + 0.8 * float(j), 0.1))
	Hfs.mb_add(mb, Hfs.m_torus(1.5, 1.7, 24, 6), Vector3(0, 8.0, 0.1), mull, Vector3(90, 0, 0))
	# carved title band on limestone
	Hfs.mb_box(mb, ls, Vector3(9.0, 0.9, 0.3), Vector3(0, 9.6, 0.2))
	Hfs.label(root, str(c["subtitle"]), Vector3(0, 9.6, 0.36), 8.4, 0.62, Color(0.25, 0.22, 0.18), "serif_caps",
		Color(0, 0, 0, 0), 0, false)


## Theater-style marquee canopy projecting from the portal: black body, gold title, chaser bulbs.
static func _marquee(root: Node3D, mb: Dictionary, c: Dictionary, gold: Color, black: Color, accent: Color,
		n_stalls: int = 8) -> void:
	var y0: float = 3.55
	var w: float = 12.0
	var d: float = 2.6
	var hh: float = 1.8
	var bm: Material = Kit.mat(black, 0.5, 0.2)
	var gm: Material = Kit.mat(gold, 0.35, 0.7)
	Hfs.mb_box(mb, bm, Vector3(w, hh, d), Vector3(0, y0 + hh * 0.5, d * 0.5))
	Hfs.mb_box(mb, gm, Vector3(w + 0.1, 0.12, d + 0.1), Vector3(0, y0 + hh + 0.06, d * 0.5))
	Hfs.mb_box(mb, gm, Vector3(w + 0.1, 0.1, d + 0.1), Vector3(0, y0 - 0.05, d * 0.5))
	# underside glow
	Hfs.mb_box(mb, Kit.mat(Color(1.0, 0.9, 0.7), 0.5, 0.0, 1.2), Vector3(w - 0.4, 0.02, d - 0.3), Vector3(0, y0 - 0.11, d * 0.5))
	# chaser bulbs around the front face
	var bulb: Material = Kit.mat(Color(1.0, 0.88, 0.55), 0.3, 0.0, 4.0)
	var n: int = 36
	for i in n:
		var x: float = -w * 0.5 + 0.2 + (w - 0.4) * float(i) / float(n - 1)
		Hfs.mb_sph(mb, bulb, 0.06, Vector3(x, y0 + hh - 0.12, d + 0.04), -1.0, false, Vector3.ZERO, 8)
		Hfs.mb_sph(mb, bulb, 0.06, Vector3(x, y0 + 0.12, d + 0.04), -1.0, false, Vector3.ZERO, 8)
	for k in 4:
		var xx: float = -w * 0.5 + 0.2 if k < 2 else w * 0.5 - 0.2
		Hfs.mb_sph(mb, bulb, 0.06, Vector3(xx, y0 + 0.45 + 0.45 * float(k % 2), d + 0.04), -1.0, false, Vector3.ZERO, 8)
	Hfs.label(root, str(c["title"]), Vector3(0, y0 + hh * 0.6, d + 0.06), w - 0.8, hh * 0.45, gold.lightened(0.2),
		"serif_caps", Color(0.15, 0.1, 0.0, 0.9), 10, true)
	Hfs.mb_box(mb, Kit.mat(gold, 0.35, 0.7), Vector3(w - 1.6, 0.03, 0.02), Vector3(0, y0 + 0.62, d + 0.05))
	Hfs.label(root, "FOOD HALL  ·  %d STALLS  ·  ONE SAFE ZONE" % n_stalls, Vector3(0, y0 + 0.42, d + 0.06), w - 3.0, 0.26,
		Color(0.96, 0.94, 0.88), "clean", Color(0, 0, 0, 0.8), 6, true)
	# side faces
	for sx in [-1.0, 1.0]:
		Hfs.label(root, "PMU", Vector3(sx * (w * 0.5 + 0.02), y0 + hh * 0.5, d * 0.5), d * 0.8, hh * 0.6, gold, "serif_caps",
			Color(0, 0, 0, 0.9), 8, true, Vector3(0, 90.0 * sx, 0))
	# tie-rods to the facade
	for sx in [-1.0, 1.0]:
		Hfs.mb_strut(mb, Kit.mat(Kit.color("#222222"), 0.4, 0.8), Vector3(sx * (w * 0.5 - 0.5), y0 + hh, d - 0.2), Vector3(sx * (w * 0.5 - 0.5), y0 + hh + 1.6, 0.05), 0.06)


## Mini stall kiosks lining the food street, 4 per side facing the central aisle.
static func _stalls(root: Node3D, mb: Dictionary, stalls: Array) -> void:
	var metal: Material = Kit.mat(Hfs.METAL, 0.4, 0.8)
	var counter_top: Material = Kit.mat(Color(0.9, 0.88, 0.84), 0.3, 0.2)
	var n: int = stalls.size()
	var per_side: int = int(ceil(float(n) / 2.0))
	for i in n:
		var st: Dictionary = stalls[i]
		var side: float = -1.0 if i < per_side else 1.0
		var idx: int = i if i < per_side else i - per_side
		var z: float = 3.2 + 2.6 * float(idx)
		var x: float = side * 10.6
		var face: float = -side  # kiosk opens toward the aisle (x -> 0)
		var col: Color = Kit.color(st.get("color", ""), Color(0.4, 0.4, 0.4))
		var acc: Color = Kit.color(st.get("accent", ""), GOLD)
		var cm: Material = Kit.mat(col, 0.6, 0.1)
		var am: Material = Kit.mat(acc, 0.5, 0.2, 0.25)
		var base := Transform3D(Basis(Vector3.UP, face * PI * 0.5), Vector3(x, 0, z))
		Hfs.mb_frame(mb, base)
		# local kiosk frame: opening faces +Z (toward aisle), width along X = 2.4
		Hfs.mb_box(mb, cm, Vector3(2.4, 1.0, 0.7), Vector3(0, 0.5, 0.55))
		Hfs.mb_box(mb, counter_top, Vector3(2.5, 0.06, 0.82), Vector3(0, 1.03, 0.58))
		Hfs.mb_box(mb, am, Vector3(2.3, 0.08, 0.02), Vector3(0, 0.62, 0.91))
		Hfs.mb_box(mb, Kit.mat(Color(0.12, 0.12, 0.13), 0.7), Vector3(2.4, 2.6, 0.1), Vector3(0, 1.3, -0.9))
		Hfs.mb_box(mb, Kit.mat(col.lightened(0.25), 0.6, 0.0, 0.35), Vector3(2.0, 1.0, 0.03), Vector3(0, 1.8, -0.84))
		for px in [-1.15, 1.15]:
			Hfs.mb_box(mb, metal, Vector3(0.08, 2.75, 0.08), Vector3(px, 1.37, 0.85))
			Hfs.mb_box(mb, Kit.mat(col.darkened(0.2), 0.6), Vector3(0.08, 2.6, 1.75), Vector3(px, 1.3, 0.0))
		Hfs.mb_box(mb, cm, Vector3(2.7, 0.12, 2.1), Vector3(0, 2.8, 0.05), Vector3(-6, 0, 0))
		Hfs.mb_box(mb, Kit.mat(Color(0.06, 0.06, 0.06), 0.5), Vector3(2.5, 0.6, 0.14), Vector3(0, 3.25, 1.0))
		Hfs.mb_box(mb, am, Vector3(2.56, 0.06, 0.16), Vector3(0, 2.94, 1.0))
		Hfs.mb_box(mb, am, Vector3(2.56, 0.06, 0.16), Vector3(0, 3.56, 1.0))
		# a few food items / props on the counter
		for k in 3:
			Hfs.mb_cyl(mb, Kit.mat(acc.lightened(0.1 * float(k)), 0.5), 0.12, 0.12, Vector3(-0.6 + 0.6 * float(k), 1.12, 0.6), Vector3.ZERO, 0.15, 10)
		Hfs.mb_frame(mb, Transform3D.IDENTITY)
		var fk: String = str(st.get("font", "black"))
		var nm := Hfs.label(root, str(st.get("name", "Stall")).to_upper(), base * Vector3(0, 3.25, 1.08), 2.3, 0.42, acc.lightened(0.2),
			fk, Color(0, 0, 0, 0.9), 8, true, Vector3(0, rad_to_deg(face * PI * 0.5), 0))
		nm.name = "StallName_%d" % i
		Kit.collider(root, Vector3(2.5, 1.1, 0.8), base * Vector3(0, 0.55, 0.55), Vector3(0, rad_to_deg(face * PI * 0.5), 0))
		Kit.collider(root, Vector3(2.5, 2.6, 0.2), base * Vector3(0, 1.3, -0.9), Vector3(0, rad_to_deg(face * PI * 0.5), 0))


static func _long_table(root: Node3D, mb: Dictionary, pos: Vector3, length: float, gold: Color, black: Color) -> void:
	var wood: Material = Kit.mat(Color(0.52, 0.36, 0.22), 0.6)
	var metal: Material = Kit.mat(black, 0.4, 0.7)
	Hfs.mb_box(mb, wood, Vector3(1.0, 0.07, length), pos + Vector3(0, 0.76, 0))
	for zz in [-length * 0.4, length * 0.4]:
		Hfs.mb_box(mb, metal, Vector3(0.8, 0.72, 0.06), pos + Vector3(0, 0.37, zz))
	for sx in [-1.0, 1.0]:
		Hfs.mb_box(mb, wood, Vector3(0.36, 0.06, length), pos + Vector3(sx * 0.8, 0.46, 0))
		for zz in [-length * 0.4, length * 0.4]:
			Hfs.mb_box(mb, metal, Vector3(0.3, 0.44, 0.05), pos + Vector3(sx * 0.8, 0.22, zz))
	# gold runner + trays
	Hfs.mb_box(mb, Kit.mat(gold, 0.5), Vector3(0.3, 0.01, length - 0.2), pos + Vector3(0, 0.8, 0))
	for k in 3:
		Hfs.mb_box(mb, Kit.mat(Color(0.2, 0.2, 0.22), 0.4), Vector3(0.45, 0.03, 0.32), pos + Vector3(0.22 * (1.0 if k % 2 == 0 else -1.0), 0.81, -1.6 + 1.6 * float(k)))
	Kit.collider(root, Vector3(1.0, 0.8, length), pos + Vector3(0, 0.4, 0))
	Kit.collider(root, Vector3(2.0, 0.48, length), pos + Vector3(0, 0.24, 0))


## Wooden sawhorse barricade with red/white stripes.
static func _barricade(root: Node3D, mb: Dictionary, pos: Vector3, rot_y: float) -> void:
	var bs := Basis(Vector3.UP, deg_to_rad(rot_y))
	for k in 2:
		var y: float = 0.55 + 0.4 * float(k)
		for j in 5:
			var col: Color = Color(0.85, 0.12, 0.1) if (j + k) % 2 == 0 else Color(0.95, 0.95, 0.92)
			Hfs.mb_box(mb, Kit.mat(col, 0.8), Vector3(0.5, 0.2, 0.05), pos + bs * Vector3(-1.0 + 0.5 * float(j), y, 0), Vector3(0, rot_y, 0))
	for sx in [-1.1, 1.1]:
		for sz in [-0.3, 0.3]:
			Hfs.mb_box(mb, Kit.mat(Color(0.5, 0.38, 0.24), 0.9), Vector3(0.07, 1.1, 0.07), pos + bs * Vector3(sx, 0.55, sz * 0.6), Vector3(sz * 30.0, rot_y, 0))
	Kit.collider(root, Vector3(2.4, 1.1, 0.5), pos + Vector3(0, 0.55, 0), Vector3(0, rot_y, 0))


static func sample_stops() -> Array:
	var d: Dictionary = DEFAULTS["pmu_food_hall"]
	var stalls: Array = []
	for s: Dictionary in DEFAULT_STALLS:
		stalls.append({"name": s["name"]})
	return [{"id": "pmu_food_hall", "kind": "food_hall", "display_name": "PMU Atlas Family Marketplace",
		"signage": {"title": d["title"], "subtitle": d["subtitle"], "style": "pmu_food_hall",
			"colors": {"primary": d["primary"], "secondary": d["secondary"], "accent": d["accent"], "neon": d["neon"]}},
		"menu_board": d["lines"], "stalls": stalls, "closed_sundays": false}]
