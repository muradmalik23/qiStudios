extends RefCounted
## CityBus stop shelter prop (REST STOPS team, art-retail).
## Usage (core / CityBus.gd): var shelter: Node3D = BusStopProp.build(parent, stop, anchors["bus"])
##   - opening faces local +Z (the street); footprint about x in [-1.9, 2.6], z in [-0.8, 0.8].
##   - update the route board at runtime with BusStopProp.set_routes(shelter, ["Ford Dining Court", ...]).
## Route names come from stop.bus_routes / stop.captured_stops (Array of String) when present.
## Gold-and-black "CityBus"-style signage; original art (no real transit logo). Static collision on solid parts.

const Kit := preload("res://gameplay/reststops/storefronts/StorefrontKit.gd")
const Hfs := preload("res://gameplay/reststops/storefronts/HfsRetailFront.gd")

const GOLD := Color(0.86, 0.7, 0.25)
const BLACK := Color(0.07, 0.07, 0.08)


static func build(parent: Node3D, stop: Dictionary = {}, xf: Transform3D = Transform3D.IDENTITY) -> Node3D:
	var root := Node3D.new()
	root.name = "BusStop"
	root.transform = xf
	parent.add_child(root)
	var mb := Hfs.mb_new()
	var black: Material = Kit.mat(BLACK, 0.45, 0.6)
	var gold: Material = Kit.mat(GOLD, 0.3, 0.8)
	var glass: Material = Kit.glass_mat(Color(0.6, 0.75, 0.85, 0.28))
	# posts
	for px in [-1.75, 1.75]:
		for pz in [-0.65, 0.6]:
			Hfs.mb_box(mb, black, Vector3(0.09, 2.6, 0.09), Vector3(px, 1.3, pz))
	# roof (slight forward slope) + gold fascia + under-glow strip
	Hfs.mb_box(mb, black, Vector3(3.9, 0.12, 1.75), Vector3(0, 2.66, -0.02), Vector3(-4, 0, 0))
	Hfs.mb_box(mb, gold, Vector3(3.95, 0.34, 0.06), Vector3(0, 2.62, 0.86))
	Hfs.mb_box(mb, Kit.mat(Color(1.0, 0.93, 0.75), 0.4, 0.0, 2.0), Vector3(3.4, 0.03, 0.12), Vector3(0, 2.57, 0.2))
	Hfs.label(root, "CityBus", Vector3(-0.9, 2.62, 0.9), 1.6, 0.3, BLACK, "black_italic", Color(0, 0, 0, 0), 0, false)
	Hfs.label(root, "FARE 100 BB", Vector3(1.0, 2.62, 0.9), 1.5, 0.24, BLACK, "clean", Color(0, 0, 0, 0), 0, false)
	# back glass + side glass with gold frame
	Hfs.mb_box(mb, glass, Vector3(3.5, 1.9, 0.03), Vector3(0, 1.35, -0.66))
	Hfs.mb_box(mb, black, Vector3(3.5, 0.06, 0.06), Vector3(0, 2.3, -0.66))
	Hfs.mb_box(mb, black, Vector3(3.5, 0.06, 0.06), Vector3(0, 0.4, -0.66))
	for sx in [-1.0, 1.0]:
		Hfs.mb_box(mb, glass, Vector3(0.03, 1.9, 0.75), Vector3(sx * 1.75, 1.35, -0.25))
		Hfs.mb_box(mb, gold, Vector3(0.04, 0.05, 0.8), Vector3(sx * 1.75, 2.3, -0.25))
	Kit.collider(root, Vector3(3.6, 2.6, 0.1), Vector3(0, 1.3, -0.66))
	for sx in [-1.0, 1.0]:
		Kit.collider(root, Vector3(0.1, 2.6, 0.85), Vector3(sx * 1.75, 1.3, -0.25))
	# bench
	var wood: Material = Kit.mat(Color(0.55, 0.38, 0.22), 0.7)
	for k in 3:
		Hfs.mb_box(mb, wood, Vector3(2.6, 0.04, 0.12), Vector3(0, 0.46, -0.48 + 0.14 * float(k)))
	Hfs.mb_box(mb, wood, Vector3(2.6, 0.12, 0.04), Vector3(0, 0.78, -0.6), Vector3(-10, 0, 0))
	for bx in [-1.1, 1.1]:
		Hfs.mb_box(mb, black, Vector3(0.06, 0.44, 0.4), Vector3(bx, 0.22, -0.34))
	Kit.collider(root, Vector3(2.6, 0.5, 0.45), Vector3(0, 0.25, -0.36))
	# route board (inside, on the back glass, left of center)
	Hfs.mb_box(mb, black, Vector3(1.3, 1.2, 0.05), Vector3(-1.0, 1.55, -0.6))
	Hfs.mb_box(mb, gold, Vector3(1.36, 0.06, 0.06), Vector3(-1.0, 2.17, -0.6))
	Hfs.mb_box(mb, Kit.mat(Color(0.12, 0.13, 0.14), 0.6, 0.0, 0.2), Vector3(1.2, 0.95, 0.02), Vector3(-1.0, 1.48, -0.57))
	Hfs.label(root, "ROUTES", Vector3(-1.0, 2.04, -0.565), 1.1, 0.16, GOLD, "black", Color(0, 0, 0, 0), 0, true)
	var rl := Hfs.label(root, "x", Vector3(-1.0, 1.48, -0.555), 1.1, 0.9, Color(0.95, 0.93, 0.85), "clean", Color(0, 0, 0, 0), 0, true, Vector3.ZERO, 64)
	rl.name = "RouteList"
	# map poster on the right
	Hfs.mb_box(mb, Kit.mat(Color(0.9, 0.88, 0.8), 0.7, 0.0, 0.15), Vector3(0.9, 1.1, 0.02), Vector3(0.9, 1.5, -0.62))
	for k in 4:
		Hfs.mb_box(mb, Kit.mat([GOLD, Color(0.2, 0.4, 0.8), Color(0.8, 0.2, 0.2), Color(0.2, 0.6, 0.3)][k], 0.6), Vector3(0.7, 0.03, 0.01),
			Vector3(0.9, 1.2 + 0.18 * float(k), -0.605), Vector3(0, 0, -20.0 + 13.0 * float(k)))
	# CityBus sign pole (outside, +X)
	var pole_x: float = 2.35
	Hfs.mb_cyl(mb, black, 0.05, 2.25, Vector3(pole_x, 1.125, 0.45), Vector3.ZERO, -1.0, 8)  # ends under the sign panel
	Hfs.mb_box(mb, black, Vector3(0.9, 1.15, 0.06), Vector3(pole_x, 2.85, 0.45))
	Hfs.mb_box(mb, gold, Vector3(0.96, 0.05, 0.08), Vector3(pole_x, 3.43, 0.45))
	Hfs.mb_box(mb, gold, Vector3(0.96, 0.05, 0.08), Vector3(pole_x, 2.27, 0.45))
	Hfs.mb_cyl(mb, Kit.mat(GOLD, 0.3, 0.6, 0.4), 0.3, 0.07, Vector3(pole_x, 3.05, 0.45), Vector3(90, 0, 0), -1.0, 20)
	for side in [1.0, -1.0]:
		var zz: float = 0.45 + 0.05 * side
		var ry: float = 0.0 if side > 0.0 else 180.0
		Hfs.label(root, "BUS", Vector3(pole_x, 3.05, zz), 0.45, 0.22, BLACK, "black", Color(0, 0, 0, 0), 0, false, Vector3(0, ry, 0), 64)
		Hfs.label(root, "CityBus", Vector3(pole_x, 2.6, zz), 0.82, 0.2, GOLD, "black_italic", Color(0, 0, 0, 0), 0, true, Vector3(0, ry, 0), 64)
		Hfs.label(root, "STOP", Vector3(pole_x, 2.4, zz), 0.6, 0.14, Color(1, 1, 1), "clean", Color(0, 0, 0, 0), 0, true, Vector3(0, ry, 0), 64)
	Kit.collider(root, Vector3(0.14, 3.3, 0.14), Vector3(pole_x, 1.65, 0.45))
	# curb + painted bus bay line
	Hfs.mb_box(mb, Kit.mat(Color(0.7, 0.7, 0.68), 0.9), Vector3(4.6, 0.12, 0.25), Vector3(0.3, 0.06, 1.0))
	Hfs.mb_box(mb, Kit.mat(Color(0.95, 0.8, 0.15), 0.8), Vector3(4.6, 0.01, 0.12), Vector3(0.3, 0.125, 1.0))
	Hfs.mb_commit(root, mb, "Bus")
	set_routes(root, _routes_from(stop))
	return root


static func _routes_from(stop: Dictionary) -> Array:
	for k: String in ["bus_routes", "captured_stops", "routes"]:
		var v: Variant = stop.get(k, null)
		if v is Array and not (v as Array).is_empty():
			return v
	return []


## Updates the route board. names: Array of display names of captured (open) stops.
static func set_routes(shelter: Node, names: Array) -> void:
	if shelter == null:
		return
	var rl: Label3D = shelter.get_node_or_null("RouteList") as Label3D
	if rl == null:
		return
	var lines: PackedStringArray = []
	if names.is_empty():
		lines.append("NO STOPS CAPTURED")
		lines.append("— take one back! —")
	else:
		for i in mini(names.size(), 7):
			lines.append("%d  %s" % [i + 1, str(names[i])])
		if names.size() > 7:
			lines.append("+%d more" % (names.size() - 7))
	var txt: String = "\n".join(lines)
	rl.text = txt
	# refit into 1.1 x 0.9 m
	var f: Font = rl.font if rl.font != null else ThemeDB.fallback_font
	var sz: Vector2 = f.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, rl.font_size) if f != null else Vector2.ZERO
	if sz.x > 1.0 and sz.y > 1.0:
		rl.pixel_size = minf(minf(1.1 / sz.x, 0.9 / sz.y), 0.0028)
