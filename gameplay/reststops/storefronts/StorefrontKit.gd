extends RefCounted
## Shared procedural primitives for rest-stop storefronts (REST STOPS team).
## All helpers are static and return the created node (already parented).
## Local frame convention (CONTRACT §5): origin = entrance on ground, facade on plane z=0,
## building interior is -Z, street/patio is +Z, +Y up.

const LAYER_WORLD_STATIC: int = 1

static var _mat_cache: Dictionary = {}


# ------------------------------------------------------------------ materials
static func color(hex_or_color: Variant, fallback: Color = Color(0.8, 0.8, 0.8)) -> Color:
	if hex_or_color is Color:
		return hex_or_color
	if hex_or_color is String and not (hex_or_color as String).is_empty():
		var s: String = hex_or_color
		if Color.html_is_valid(s):
			return Color.html(s)
	return fallback


static func mat(col: Color, roughness: float = 0.7, metallic: float = 0.0, emission: float = 0.0,
		transparent: bool = false) -> StandardMaterial3D:
	var key: String = "%s|%.2f|%.2f|%.2f|%s" % [col.to_html(true), roughness, metallic, emission, transparent]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = roughness
	m.metallic = metallic
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	if transparent or col.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_cache[key] = m
	return m


static func glass_mat(tint: Color = Color(0.55, 0.7, 0.8, 0.35)) -> StandardMaterial3D:
	return mat(tint, 0.05, 0.3, 0.0, true)


# ------------------------------------------------------------------ primitives
static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material,
		rot_deg: Vector3 = Vector3.ZERO, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not node_name.is_empty():
		mi.name = node_name
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material,
		top_radius: float = -1.0, sides: int = 16, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


## Static collision box (layer 1, world static) — use for counters/kiosks players should not walk through.
static func collider(parent: Node3D, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = LAYER_WORLD_STATIC
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


## Solid box with collision in one call.
static func solid_box(parent: Node3D, size: Vector3, pos: Vector3, material: Material,
		rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	collider(parent, size, pos, rot_deg)
	return box(parent, size, pos, material, rot_deg)


# ------------------------------------------------------------------ text
## World-space text. Faces +Z (toward the street) unless billboard.
static func text(parent: Node3D, txt: String, pos: Vector3, pixel_size: float, col: Color,
		outline_col: Color = Color(0, 0, 0, 0.85), outline: int = 8, billboard: bool = false,
		emissive: bool = false, font_size: int = 96) -> Label3D:
	var l := Label3D.new()
	l.text = txt
	l.position = pos
	l.pixel_size = pixel_size
	l.font_size = font_size
	l.outline_size = outline
	l.modulate = col
	l.outline_modulate = outline_col
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.double_sided = false
	l.shaded = not emissive
	if billboard:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = false
	parent.add_child(l)
	return l


## Width in meters a single-line Label3D will roughly occupy (for auto-fitting boards).
static func estimate_text_width(txt: String, pixel_size: float, font_size: int = 96) -> float:
	return float(txt.length()) * float(font_size) * 0.55 * pixel_size


## Picks a pixel_size so txt fits within max_width meters (clamped to max_pixel).
static func fit_pixel_size(txt: String, max_width: float, max_pixel: float, font_size: int = 96) -> float:
	var w1: float = estimate_text_width(txt, 1.0, font_size)
	if w1 <= 0.0:
		return max_pixel
	return minf(max_pixel, max_width / w1)


# ------------------------------------------------------------------ composite props
## Big facade sign: backing board + raised title + optional subtitle. Returns the board root.
static func sign_board(parent: Node3D, title: String, subtitle: String, center: Vector3, width: float,
		height: float, board_col: Color, text_col: Color, accent_col: Color, emissive_text: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "SignBoard"
	root.position = center
	parent.add_child(root)
	box(root, Vector3(width, height, 0.18), Vector3.ZERO, mat(board_col, 0.5, 0.2))
	box(root, Vector3(width + 0.12, 0.08, 0.22), Vector3(0, height * 0.5, 0.0), mat(accent_col, 0.4, 0.5))
	box(root, Vector3(width + 0.12, 0.08, 0.22), Vector3(0, -height * 0.5, 0.0), mat(accent_col, 0.4, 0.5))
	var title_h: float = height * (0.62 if not subtitle.is_empty() else 0.8)
	var px: float = fit_pixel_size(title, width * 0.92, title_h / 96.0 * 0.95)
	var ty: float = height * 0.14 if not subtitle.is_empty() else 0.0
	text(root, title, Vector3(0, ty, 0.11), px, text_col, Color(0, 0, 0, 0.6), 10, false, emissive_text)
	if not subtitle.is_empty():
		var spx: float = fit_pixel_size(subtitle, width * 0.9, height * 0.22 / 96.0)
		text(root, subtitle, Vector3(0, -height * 0.3, 0.11), spx, accent_col.lightened(0.2), Color(0, 0, 0, 0.6), 6, false, emissive_text)
	return root


## Glowing neon text with a soft light (e.g. "OPEN"). Returns the label.
static func neon(parent: Node3D, txt: String, pos: Vector3, height_m: float, col: Color,
		light_energy: float = 1.2, light_range: float = 5.0) -> Label3D:
	var l := text(parent, txt, pos, height_m / 96.0, col.lightened(0.35), col, 14, false, true)
	l.name = "Neon_" + txt.replace(" ", "_")
	if light_energy <= 0.0:
		return l  # opt-out: caller manages the per-storefront omni budget
	var om := OmniLight3D.new()
	om.light_color = col
	om.light_energy = light_energy
	om.omni_range = light_range
	om.shadow_enabled = false
	om.position = pos + Vector3(0, 0, 0.5)
	parent.add_child(om)
	return l


## Sloped fabric awning projecting from the facade (z=0 → depth), striped or solid.
static func awning(parent: Node3D, width: float, depth: float, top_y: float, drop: float,
		col_a: Color, col_b: Color, striped: bool = true, stripe_w: float = 0.5, x_center: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Awning"
	parent.add_child(root)
	var slope_len: float = sqrt(depth * depth + drop * drop)
	var angle: float = rad_to_deg(atan2(drop, depth))
	var count: int = maxi(1, int(round(width / stripe_w))) if striped else 1
	var sw: float = width / float(count)
	for i in count:
		var c: Color = col_a if (i % 2 == 0 or not striped) else col_b
		var x: float = x_center - width * 0.5 + sw * (float(i) + 0.5)
		box(root, Vector3(sw, 0.05, slope_len), Vector3(x, top_y - drop * 0.5, depth * 0.5), mat(c, 0.85),
			Vector3(angle, 0, 0))
		# scalloped valance strip at the front edge
		box(root, Vector3(sw * 0.96, 0.32, 0.03), Vector3(x, top_y - drop - 0.16, depth + 0.01), mat(c, 0.85))
	# support arms
	for sx: float in [-width * 0.5 + 0.1, width * 0.5 - 0.1]:
		box(root, Vector3(0.04, 0.04, slope_len), Vector3(x_center + sx, top_y - drop * 0.5 - 0.06, depth * 0.5),
			mat(Color(0.15, 0.15, 0.16), 0.4, 0.8), Vector3(angle, 0, 0))
	return root


## Menu board on a stand or wall: dark slate with title + lines. Returns root.
static func menu_board(parent: Node3D, title: String, lines: Array, center: Vector3, width: float,
		height: float, frame_col: Color, title_col: Color, text_col: Color = Color(0.95, 0.93, 0.86),
		rot_y_deg: float = 0.0, emissive: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "MenuBoard"
	root.position = center
	root.rotation_degrees = Vector3(0, rot_y_deg, 0)
	parent.add_child(root)
	box(root, Vector3(width + 0.1, height + 0.1, 0.08), Vector3(0, 0, -0.02), mat(frame_col, 0.5, 0.4))
	box(root, Vector3(width, height, 0.06), Vector3.ZERO, mat(Color(0.06, 0.07, 0.08), 0.9, 0.0, 0.15))
	var tpx: float = fit_pixel_size(title, width * 0.9, 0.0045)
	text(root, title, Vector3(0, height * 0.5 - 0.16, 0.04), tpx, title_col, Color(0, 0, 0, 0.7), 6, false, emissive)
	var n: int = maxi(1, lines.size())
	var avail: float = height - 0.38
	var line_h: float = minf(0.17, avail / float(n))
	for i in lines.size():
		var ln: String = str(lines[i])
		var lpx: float = fit_pixel_size(ln, width * 0.92, line_h * 0.8 / 96.0 * 1.6, 64)
		var l := text(root, ln, Vector3(0, height * 0.5 - 0.36 - line_h * float(i), 0.04), lpx, text_col,
			Color(0, 0, 0, 0.5), 3, false, emissive, 64)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return root


## Service counter with top slab, front panel in brand color, and collision.
static func counter(parent: Node3D, width: float, pos: Vector3, body_col: Color, top_col: Color,
		depth: float = 0.7, height: float = 1.05, rot_y_deg: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Counter"
	root.position = pos
	root.rotation_degrees = Vector3(0, rot_y_deg, 0)
	parent.add_child(root)
	solid_box(root, Vector3(width, height - 0.06, depth), Vector3(0, (height - 0.06) * 0.5, 0), mat(body_col, 0.6))
	box(root, Vector3(width + 0.08, 0.06, depth + 0.12), Vector3(0, height - 0.03, 0.02), mat(top_col, 0.25, 0.3))
	box(root, Vector3(width - 0.1, 0.05, 0.02), Vector3(0, height * 0.55, depth * 0.5 + 0.005), mat(top_col, 0.3, 0.6, 0.6))
	return root


## Bistro table with chairs (count) and optional umbrella in col.
static func table_set(parent: Node3D, pos: Vector3, table_col: Color, chair_col: Color, chairs: int = 4,
		umbrella_col: Color = Color(0, 0, 0, 0), round_top: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "TableSet"
	root.position = pos
	parent.add_child(root)
	var metal := mat(Color(0.18, 0.18, 0.2), 0.4, 0.8)
	if round_top:
		cylinder(root, 0.42, 0.04, Vector3(0, 0.74, 0), mat(table_col, 0.4, 0.2), -1.0, 20)
	else:
		box(root, Vector3(0.8, 0.04, 0.8), Vector3(0, 0.74, 0), mat(table_col, 0.4, 0.2))
	cylinder(root, 0.04, 0.72, Vector3(0, 0.36, 0), metal, -1.0, 8)
	cylinder(root, 0.25, 0.03, Vector3(0, 0.015, 0), metal, -1.0, 12)
	collider(root, Vector3(0.8, 0.76, 0.8), Vector3(0, 0.38, 0))
	for i in chairs:
		var a: float = TAU * float(i) / float(chairs) + PI * 0.25
		var cp := Vector3(cos(a) * 0.72, 0, sin(a) * 0.72)
		var chair := Node3D.new()
		chair.position = cp
		chair.rotation.y = -a - PI * 0.5
		root.add_child(chair)
		box(chair, Vector3(0.42, 0.04, 0.42), Vector3(0, 0.45, 0), mat(chair_col, 0.6))
		box(chair, Vector3(0.42, 0.42, 0.04), Vector3(0, 0.68, -0.2), mat(chair_col, 0.6))
		for lx: float in [-0.18, 0.18]:
			for lz: float in [-0.18, 0.18]:
				box(chair, Vector3(0.03, 0.45, 0.03), Vector3(lx, 0.225, lz), metal)
	if umbrella_col.a > 0.0:
		cylinder(root, 0.025, 2.3, Vector3(0, 1.15, 0), metal, -1.0, 6)
		cylinder(root, 1.35, 0.35, Vector3(0, 2.25, 0), mat(umbrella_col, 0.85), 0.05, 8)
	return root


## Planter box with a simple shrub.
static func planter(parent: Node3D, pos: Vector3, size: Vector3 = Vector3(1.2, 0.5, 0.5),
		box_col: Color = Color(0.25, 0.22, 0.2)) -> Node3D:
	var root := Node3D.new()
	root.name = "Planter"
	root.position = pos
	parent.add_child(root)
	solid_box(root, size, Vector3(0, size.y * 0.5, 0), mat(box_col, 0.8))
	var leaf := mat(Color(0.2, 0.42, 0.18), 0.9)
	var n: int = maxi(1, int(size.x / 0.45))
	for i in n:
		var x: float = -size.x * 0.5 + size.x * (float(i) + 0.5) / float(n)
		sphere(root, 0.28, Vector3(x, size.y + 0.18, 0), leaf)
	return root


## String of warm bulbs between two points (catenary-ish sag).
static func string_lights(parent: Node3D, a: Vector3, b: Vector3, bulbs: int = 10,
		col: Color = Color(1.0, 0.82, 0.5), sag: float = 0.35, with_light: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "StringLights"
	parent.add_child(root)
	var bulb_mat := mat(col, 0.3, 0.0, 3.0)
	for i in bulbs + 1:
		var t: float = float(i) / float(bulbs)
		var p: Vector3 = a.lerp(b, t)
		p.y -= sag * 4.0 * t * (1.0 - t)
		sphere(root, 0.05, p, bulb_mat)
	if not with_light:
		return root
	var om := OmniLight3D.new()
	om.light_color = col
	om.light_energy = 0.6
	om.omni_range = a.distance_to(b) * 0.7
	om.position = a.lerp(b, 0.5) - Vector3(0, sag, 0)
	root.add_child(om)
	return root


## Vertical banner flag on a wall bracket.
static func banner(parent: Node3D, pos: Vector3, col: Color, txt: String = "", txt_col: Color = Color.WHITE,
		size: Vector2 = Vector2(0.7, 1.8)) -> Node3D:
	var root := Node3D.new()
	root.name = "Banner"
	root.position = pos
	parent.add_child(root)
	box(root, Vector3(0.05, 0.05, 0.9), Vector3(0, size.y * 0.5 + 0.05, 0.45), mat(Color(0.15, 0.15, 0.15), 0.4, 0.8))
	var flag := box(root, Vector3(0.03, size.y, size.x), Vector3(0, 0, 0.5), mat(col, 0.85))
	if not txt.is_empty():
		for side: float in [1.0, -1.0]:
			var l := text(root, txt, Vector3(0.02 * side, 0, 0.5), fit_pixel_size(txt, size.y * 0.9, 0.006),
				txt_col, Color(0, 0, 0, 0.5), 4, false, false)
			l.rotation_degrees = Vector3(0, 90.0 * side, 90.0 * side)
	return root


## Storefront window: frame + glass + optional inner glow.
static func window(parent: Node3D, center: Vector3, size: Vector2, frame_col: Color,
		glow_col: Color = Color(1.0, 0.85, 0.6), glow: float = 0.6) -> Node3D:
	var root := Node3D.new()
	root.name = "Window"
	root.position = center
	parent.add_child(root)
	var fm := mat(frame_col, 0.4, 0.6)
	box(root, Vector3(size.x + 0.12, 0.08, 0.1), Vector3(0, size.y * 0.5, 0), fm)
	box(root, Vector3(size.x + 0.12, 0.08, 0.1), Vector3(0, -size.y * 0.5, 0), fm)
	box(root, Vector3(0.08, size.y, 0.1), Vector3(-size.x * 0.5, 0, 0), fm)
	box(root, Vector3(0.08, size.y, 0.1), Vector3(size.x * 0.5, 0, 0), fm)
	box(root, Vector3(size.x, size.y, 0.02), Vector3(0, 0, -0.03), mat(glow_col.darkened(0.2), 0.3, 0.0, glow))
	box(root, Vector3(size.x, size.y, 0.01), Vector3(0, 0, 0.01), glass_mat())
	return root


## Ground decal-like mat/rug or painted patio area (thin box at y≈0.01).
static func ground_patch(parent: Node3D, size: Vector2, center_xz: Vector2, col: Color) -> MeshInstance3D:
	return box(parent, Vector3(size.x, 0.02, size.y), Vector3(center_xz.x, 0.01, center_xz.y), mat(col, 0.9))


## Returns a default anchor dictionary builders can start from and override.
static func default_anchors() -> Dictionary:
	return {
		"counter": Transform3D(Basis(), Vector3(0, 0, 4.0)),
		"clerk": Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 3.4)),  # clerk behind counter, facing +Z
		"heal": Transform3D(Basis(), Vector3(-4.0, 0, 4.5)),
		"workbench": Transform3D(Basis(), Vector3(4.5, 0, 4.5)),
		"terminal": Transform3D(Basis(), Vector3(-6.5, 0, 8.0)),
		"bus": Transform3D(Basis(), Vector3(7.5, 0, 11.0)),
		"respawn": Transform3D(Basis(), Vector3(0, 0, 9.0)),
		"shop_menu_board": Transform3D(Basis(), Vector3(2.2, 0, 3.6)),
		"icon_height": 12.0,
	}
