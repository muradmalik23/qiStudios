extends RefCounted
## ViewmodelKit: the shared style anchor for every BOILER DOWN weapon viewmodel and world prop.
## Static helpers only. No class_name. Use it via:
##   const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
## Conventions: the root faces -Z (barrel forward) and +Y is up. The origin sits roughly at the grip/trigger.
## Units are metres, at real-world-ish scale. Artists may APPEND helpers (tell H1). Never change existing signatures.

const VIEWMODEL_LAYER_MASK: int = 1 << 19   # render layer 20 (viewmodel camera)

# --- Palette (Purdue old-gold + black, with cyber accents) --------------------
const COL_OBSIDIAN := Color(0.105, 0.112, 0.130)
const COL_GUNMETAL := Color(0.265, 0.285, 0.320)
const COL_STEEL := Color(0.560, 0.585, 0.620)
const COL_OLD_GOLD := Color(0.812, 0.725, 0.569)   # Purdue Old Gold (#CFB991)
const COL_RUSH_GOLD := Color(0.855, 0.667, 0.000)  # Purdue Rush (#DAAA00)
const COL_BOILER_BLACK := Color(0.040, 0.040, 0.045)
const COL_COPPER := Color(0.722, 0.420, 0.208)
const COL_BRASS := Color(0.780, 0.620, 0.300)
const COL_LIMESTONE := Color(0.900, 0.880, 0.820)
const COL_RUBBER := Color(0.070, 0.070, 0.075)
const COL_WOOD := Color(0.420, 0.260, 0.140)
const COL_SAFETY_ORANGE := Color(1.000, 0.420, 0.050)
const COL_CRYO := Color(0.150, 0.880, 1.000)
const COL_PLASMA := Color(1.000, 0.760, 0.180)
const COL_TESLA := Color(0.640, 0.380, 1.000)
const COL_THERMITE := Color(1.000, 0.360, 0.080)
const COL_EMP_BLUE := Color(0.200, 0.450, 1.000)
const COL_INK_RED := Color(0.850, 0.080, 0.120)

# --- Rarity tiers: Freshman, Sophomore, Junior, Senior, Grad Student ---------------
const TIER_COLORS: Array[Color] = [
	Color(0.92, 0.92, 0.95),  # Freshman  (Common, white)
	Color(0.30, 0.95, 0.40),  # Sophomore (Uncommon, green)
	Color(0.25, 0.60, 1.00),  # Junior    (Rare, blue)
	Color(0.72, 0.35, 1.00),  # Senior    (Epic, purple)
	Color(0.878, 0.659, 0.0), # Grad      (Legendary, saturated gold #e0a800)
]
const TIER_GLOW_ENERGY: Array[float] = [0.6, 1.4, 1.9, 2.5, 0.5]


static func tier_color(tier: int) -> Color:
	return TIER_COLORS[clampi(tier, 0, TIER_COLORS.size() - 1)]


# --- Materials ----------------------------------------------------------------
static func mat(albedo: Color, metallic: float = 0.5, roughness: float = 0.45) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = clampf(metallic, 0.0, 1.0)
	m.roughness = clampf(roughness, 0.03, 1.0)
	m.metallic_specular = 0.6
	return m


static func emissive(color: Color, energy: float = 2.0, albedo_mix: float = 0.35) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color.darkened(1.0 - albedo_mix)
	m.metallic = 0.1
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


static func glass(tint: Color, alpha: float = 0.35, glow: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.0
	m.roughness = 0.05
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = tint
		m.emission_energy_multiplier = glow
	return m


## Emissive accent in the tier colour. Nodes using it get meta "rarity_accent" = true so the rig can pulse/retint them.
static func rarity_material(tier: int) -> StandardMaterial3D:
	var t: int = clampi(tier, 0, TIER_COLORS.size() - 1)
	var m := emissive(TIER_COLORS[t], TIER_GLOW_ENERGY[t], 0.5)
	if t == 4:
		# Grad gold: a saturated metallic albedo with low emission so the hue survives tonemapping (it doesn't wash out to cream).
		m.albedo_color = TIER_COLORS[t]
		m.metallic = 0.85
		m.roughness = 0.3
	m.resource_name = "rarity_accent_%d" % t
	return m


static func std_materials() -> Dictionary:
	return {
		"obsidian": mat(COL_OBSIDIAN, 0.25, 0.55),
		"gunmetal": mat(COL_GUNMETAL, 0.80, 0.32),
		"steel": mat(COL_STEEL, 0.90, 0.22),
		"gold": mat(COL_OLD_GOLD, 0.90, 0.25),
		"rush": mat(COL_RUSH_GOLD, 0.85, 0.30),
		"black": mat(COL_BOILER_BLACK, 0.20, 0.60),
		"copper": mat(COL_COPPER, 0.95, 0.22),
		"brass": mat(COL_BRASS, 0.95, 0.28),
		"rubber": mat(COL_RUBBER, 0.0, 0.90),
		"wood": mat(COL_WOOD, 0.0, 0.70),
		"limestone": mat(COL_LIMESTONE, 0.0, 0.85),
		"orange": mat(COL_SAFETY_ORANGE, 0.05, 0.55),
	}


# --- Primitive parts (MeshInstance3D children) -------------------------------
static func _attach(parent: Node3D, part_name: String, mesh: Mesh, pos: Vector3, rot_deg: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if material != null:
		mi.material_override = material
		if material.resource_name.begins_with("rarity_accent"):
			mi.set_meta(&"rarity_accent", true)
	if parent != null:
		parent.add_child(mi)
	return mi


static func box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _attach(parent, part_name, m, pos, rot_deg, material)


## A box with chamfered edges (chamfer is absolute, in metres). Use it for receivers and slides so silhouettes read as "machined".
static func bevel_box(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, material: Material, chamfer: float = 0.006, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return _attach(parent, part_name, chamfer_box_mesh(size, chamfer), pos, rot_deg, material)


## Cylinder along local axis: "z" (default, barrel), "y" or "x".
static func cyl(parent: Node3D, part_name: String, radius: float, length: float, pos: Vector3, material: Material, axis: String = "z", segments: int = 16, top_radius: float = -1.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_radius < 0.0 else top_radius
	m.height = length
	m.radial_segments = segments
	m.rings = 1
	var rot := Vector3.ZERO
	match axis:
		"z":
			rot = Vector3(90.0, 0.0, 0.0)  # +Y (top) -> -Z (forward)
		"x":
			rot = Vector3(0.0, 0.0, 90.0)
	return _attach(parent, part_name, m, pos, rot, material)


static func torus(parent: Node3D, part_name: String, inner_r: float, outer_r: float, pos: Vector3, material: Material, axis: String = "z", segments: int = 24) -> MeshInstance3D:
	var m := TorusMesh.new()
	m.inner_radius = inner_r
	m.outer_radius = outer_r
	m.rings = segments
	m.ring_segments = 10
	var rot := Vector3.ZERO
	match axis:
		"z":
			rot = Vector3(90.0, 0.0, 0.0)
		"x":
			rot = Vector3(0.0, 0.0, 90.0)
	return _attach(parent, part_name, m, pos, rot, material)


static func sphere(parent: Node3D, part_name: String, radius: float, pos: Vector3, material: Material, squash: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 20
	m.rings = 10
	var mi := _attach(parent, part_name, m, pos, Vector3.ZERO, material)
	mi.scale = squash
	return mi


static func prism(parent: Node3D, part_name: String, size: Vector3, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := PrismMesh.new()
	m.size = size
	return _attach(parent, part_name, m, pos, rot_deg, material)


static func capsule(parent: Node3D, part_name: String, radius: float, height: float, pos: Vector3, material: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = maxf(height, radius * 2.0)
	return _attach(parent, part_name, m, pos, rot_deg, material)


## Flat text label (TextMesh) for stamps such as "A+", "ECE 20001" or "DO NOT DELETE". Faces +Z by default (toward the camera when on a side panel use rot).
static func label(parent: Node3D, part_name: String, text: String, pos: Vector3, material: Material, pixel_size: float = 0.0012, depth: float = 0.001, rot_deg: Vector3 = Vector3.ZERO, font_size: int = 32) -> MeshInstance3D:
	var m := TextMesh.new()
	m.text = text
	m.pixel_size = pixel_size
	m.depth = depth
	m.font_size = font_size
	# The engine's default font has a self-intersecting Z/z outline ("Triangulation failed" engine ERROR on every
	# build). Labels containing Z/z use a project font whose Z triangulates cleanly; all other labels are unchanged.
	if text.containsn("z"):
		var f: Font = label_safe_font()
		if f != null:
			m.font = f
	return _attach(parent, part_name, m, pos, rot_deg, material)


const LABEL_SAFE_FONT_PATH := "res://assets/fonts/SpaceGrotesk-Bold.ttf"
static var _label_safe_font: Font = null


## Font used by label() for texts the default font cannot triangulate (Z/z). Cached; null if missing.
static func label_safe_font() -> Font:
	if _label_safe_font == null and ResourceLoader.exists(LABEL_SAFE_FONT_PATH):
		_label_safe_font = load(LABEL_SAFE_FONT_PATH) as Font
	return _label_safe_font


static func marker(parent: Node3D, marker_name: String, pos: Vector3) -> Marker3D:
	var mk := Marker3D.new()
	mk.name = marker_name
	mk.position = pos
	if parent != null:
		parent.add_child(mk)
	return mk


static func pivot(parent: Node3D, pivot_name: String, pos: Vector3 = Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = pivot_name
	n.position = pos
	if parent != null:
		parent.add_child(n)
	return n


## Standard rarity accent strip: a thin emissive bar. Every viewmodel should place 1–3 of these where they read from first person.
static func rarity_strip(parent: Node3D, tier: int, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return box(parent, "RarityStrip", size, pos, rarity_material(tier), rot_deg)


## Recolour all rarity accents under `root` (e.g. after an upgrade).
static func set_rarity(root: Node, tier: int) -> void:
	if root == null:
		return
	var m := rarity_material(tier)
	_set_rarity_rec(root, m)


static func _set_rarity_rec(n: Node, m: Material) -> void:
	if n is MeshInstance3D and n.has_meta(&"rarity_accent"):
		(n as MeshInstance3D).material_override = m
	for c: Node in n.get_children():
		_set_rarity_rec(c, m)


## Put every visual under `root` on the viewmodel layer with no shadow casting.
static func stamp_viewmodel(root: Node) -> void:
	if root == null:
		return
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers = VIEWMODEL_LAYER_MASK
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c: Node in root.get_children():
		stamp_viewmodel(c)


# --- Mesh builders -------------------------------------------------------------
## Chamfered box: 26-face polyhedron (cube with every edge and corner cut). Flat-shaded.
static func chamfer_box_mesh(size: Vector3, chamfer: float) -> ArrayMesh:
	var h: Vector3 = size * 0.5
	var c: float = clampf(chamfer, 0.0, minf(h.x, minf(h.y, h.z)) * 0.95)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Main faces (inset rectangles)
	_quad_face(st, Vector3(h.x, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0), h.z - c, h.y - c)
	_quad_face(st, Vector3(-h.x, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), h.z - c, h.y - c)
	_quad_face(st, Vector3(0, h.y, 0), Vector3(1, 0, 0), Vector3(0, 0, -1), h.x - c, h.z - c)
	_quad_face(st, Vector3(0, -h.y, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), h.x - c, h.z - c)
	_quad_face(st, Vector3(0, 0, h.z), Vector3(1, 0, 0), Vector3(0, 1, 0), h.x - c, h.y - c)
	_quad_face(st, Vector3(0, 0, -h.z), Vector3(-1, 0, 0), Vector3(0, 1, 0), h.x - c, h.y - c)
	if c > 0.0:
		# 12 edge bevels
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				_quad(st,
					Vector3(sx * h.x, sy * (h.y - c), -(h.z - c)), Vector3(sx * h.x, sy * (h.y - c), (h.z - c)),
					Vector3(sx * (h.x - c), sy * h.y, (h.z - c)), Vector3(sx * (h.x - c), sy * h.y, -(h.z - c)),
					Vector3(sx, sy, 0).normalized())
			for sz: float in [-1.0, 1.0]:
				_quad(st,
					Vector3(sx * h.x, -(h.y - c), sz * (h.z - c)), Vector3(sx * h.x, (h.y - c), sz * (h.z - c)),
					Vector3(sx * (h.x - c), (h.y - c), sz * h.z), Vector3(sx * (h.x - c), -(h.y - c), sz * h.z),
					Vector3(sx, 0, sz).normalized())
		for sy2: float in [-1.0, 1.0]:
			for sz2: float in [-1.0, 1.0]:
				_quad(st,
					Vector3(-(h.x - c), sy2 * h.y, sz2 * (h.z - c)), Vector3((h.x - c), sy2 * h.y, sz2 * (h.z - c)),
					Vector3((h.x - c), sy2 * (h.y - c), sz2 * h.z), Vector3(-(h.x - c), sy2 * (h.y - c), sz2 * h.z),
					Vector3(0, sy2, sz2).normalized())
		# 8 corner triangles
		for sx3: float in [-1.0, 1.0]:
			for sy3: float in [-1.0, 1.0]:
				for sz3: float in [-1.0, 1.0]:
					var a := Vector3(sx3 * h.x, sy3 * (h.y - c), sz3 * (h.z - c))
					var b := Vector3(sx3 * (h.x - c), sy3 * h.y, sz3 * (h.z - c))
					var d := Vector3(sx3 * (h.x - c), sy3 * (h.y - c), sz3 * h.z)
					_tri(st, a, b, d, Vector3(sx3, sy3, sz3).normalized())
	return st.commit()


static func _quad_face(st: SurfaceTool, center: Vector3, u: Vector3, v: Vector3, hu: float, hv: float) -> void:
	var n: Vector3 = u.cross(v).normalized()
	_quad(st, center - u * hu - v * hv, center + u * hu - v * hv, center + u * hu + v * hv, center - u * hu + v * hv, n)


## Adds a quad, choosing the winding so the face points along `n` (Godot front faces are clockwise).
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	var face_n: Vector3 = (b - a).cross(c - a)
	st.set_normal(n)
	if face_n.dot(n) > 0.0:
		# CCW relative to n: flip to clockwise for Godot's front face.
		st.add_vertex(a)
		st.add_vertex(c)
		st.add_vertex(b)
	else:
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)


# --- Appended by H3: capsule_between + glove (hand for melee/gadget viewmodels) ---
## Capsule from point a to point b (a limb/finger segment).
static func capsule_between(parent: Node3D, part_name: String, a: Vector3, b: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var d: Vector3 = b - a
	var seg_len: float = maxf(d.length(), 0.0001)
	var mi := capsule(parent, part_name, radius, seg_len + radius * 2.0, (a + b) * 0.5, material)
	var dn: Vector3 = d / seg_len
	var q := Quaternion(Vector3.UP, dn) if absf(dn.dot(Vector3.UP)) < 0.9999 else (Quaternion.IDENTITY if d.y > 0.0 else Quaternion(Vector3.RIGHT, PI))
	mi.basis = Basis(q)
	return mi


## Stylised right-hand glove gripping a vertical bar of radius `r` that runs along local Y through the origin.
## The back of the hand sits on +X, fingers wrap around the front (-Z), thumb hooks over from the back,
## the wrist/sleeve leaves toward +Z (camera). Rotate/position the returned "Glove" node to fit your object.
## curl: 1 = closed fist on the bar, 0 = open hand (fingers straight forward, for "just threw it").
static func glove(parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO, r: float = 0.02, curl: float = 1.0) -> Node3D:
	var g := pivot(parent, "Glove", pos)
	g.rotation_degrees = rot_deg
	var leather := mat(Color(0.075, 0.07, 0.07), 0.05, 0.75)
	var plate := mat(COL_OLD_GOLD, 0.85, 0.3)
	var sleeve := mat(Color(0.10, 0.10, 0.11), 0.0, 0.85)
	var stripe := mat(COL_RUSH_GOLD, 0.4, 0.45)
	var bx: float = r + 0.018
	bevel_box(g, "BackOfHand", Vector3(0.03, 0.088, 0.075), Vector3(bx, -0.004, 0.022), leather, 0.01, Vector3(0, -12, 0))
	bevel_box(g, "KnucklePlate", Vector3(0.006, 0.07, 0.03), Vector3(bx + 0.016, 0.0, -0.002), plate, 0.002, Vector3(0, -12, 0))
	var fingers := pivot(g, "Fingers")
	for i in 4:
		var y: float = 0.03 - float(i) * 0.021
		var fr: float = 0.0105 - float(i) * 0.0006
		var k := Vector3(bx - 0.002, y, -0.012)
		var c: float = clampf(curl, 0.0, 1.0)
		var mid := k.lerp(Vector3(bx * 0.25, y, -0.07), 1.0 - c).lerp(Vector3(r * 0.35, y, -(r + 0.016)), c)
		var tip := mid.lerp(Vector3(r * 0.2, y, -0.11), 1.0 - c).lerp(Vector3(-(r + 0.006), y, -(r * 0.35)), c)
		capsule_between(fingers, "Finger%d" % i, k, mid, fr, leather)
		capsule_between(fingers, "FingerTip%d" % i, mid, tip, fr * 0.95, leather)
	var thumb_a := Vector3(bx - 0.008, 0.045, 0.03)
	var thumb_b := Vector3(r * 0.2, 0.05 + 0.005 * curl, r + 0.012)
	var thumb_c := Vector3(-(r + 0.004), 0.048, -0.002).lerp(Vector3(-0.01, 0.06, -0.04), 1.0 - curl)
	capsule_between(g, "Thumb", thumb_a, thumb_b, 0.011, leather)
	capsule_between(g, "ThumbTip", thumb_b, thumb_c, 0.0105, leather)
	# Wrist, cuff and a SHORT sleeve heading back-and-down out of the bottom of the screen (never a long pipe
	# toward the camera: at viewmodel depths a horizontal forearm fills half the screen).
	cyl(g, "Wrist", 0.026, 0.05, Vector3(bx - 0.006, -0.012, 0.075), leather, "z", 14)
	cyl(g, "Cuff", 0.031, 0.02, Vector3(bx - 0.006, -0.012, 0.1), plate, "z", 16)
	# Real-camera fix: at viewmodel depth a life-size hand read oversized; shrink the hand about the grip centre.
	var hs := Transform3D(Basis.from_scale(Vector3.ONE * GLOVE_SCALE), Vector3.ZERO)
	for c: Node in g.get_children():
		if c is Node3D:
			(c as Node3D).transform = hs * (c as Node3D).transform
	var cuff_p := Vector3(bx - 0.006, -0.014, 0.105) * GLOVE_SCALE
	g.set_meta(&"cuff_local", cuff_p)
	_sleeve(g, cuff_p, cuff_p + Vector3(0.0, -0.62, 0.78) * FOREARM_LEN, sleeve, stripe)
	return g


const FOREARM_LEN: float = 0.36   # cuff -> exit; long enough to leave the bottom edge at 68° vm FOV, never a pipe.
const GLOVE_SCALE: float = 0.86   # hand size vs life-size (real 68° vm camera made 1.0 read oversized)


## Sleeve capsule + gold stripe from `cuff` to `exit` (both in g's local space).
static func _sleeve(g: Node3D, cuff: Vector3, exit: Vector3, sleeve_mat: Material, stripe_mat: Material) -> void:
	var sl := capsule_between(g, "Sleeve", cuff, exit, 0.033, sleeve_mat)
	var d: Vector3 = (exit - cuff).normalized()
	var st := cyl(g, "SleeveStripe", 0.0345, 0.016, cuff + d * 0.05, stripe_mat, "y", 16)
	st.basis = sl.basis


## Where a forearm that starts at `cuff` should end: steered steeply DOWN (toward the bottom screen edge) from the
## hint direction and capped at `length`, so the sleeve is clipped by the bottom / bottom-corner edge instead of
## running horizontally back toward the camera as a giant pipe. Model/body space (≈ camera: +Y up, +Z to camera).
static func forearm_exit(cuff: Vector3, dir_hint: Vector3, length: float = FOREARM_LEN) -> Vector3:
	var h: Vector3 = dir_hint.normalized() if dir_hint.length() > 0.0001 else Vector3(0, 0, 1)
	h.y = minf(h.y, 0.0)
	h.z = clampf(h.z, 0.0, 0.6)
	var d: Vector3 = (h + Vector3(0.0, -1.3, 0.0)).normalized()
	return cuff + d * length


## Rebuilds a placed glove's sleeve so, in the glove's PARENT space, it runs from the cuff to forearm_exit().
## Call after setting the glove's transform. Also removes the legacy "Forearm" extension.
static func reroute_sleeve(g: Node3D, dir_hint: Vector3, length: float = FOREARM_LEN) -> void:
	var old: MeshInstance3D = g.get_node_or_null(^"Sleeve") as MeshInstance3D
	if old == null or not g.has_meta(&"cuff_local"):
		return
	var sleeve_mat: Material = old.material_override
	var stripe_node: MeshInstance3D = g.get_node_or_null(^"SleeveStripe") as MeshInstance3D
	var stripe_mat: Material = stripe_node.material_override if stripe_node != null else sleeve_mat
	for n: String in ["Sleeve", "SleeveStripe", "Forearm"]:
		var s: Node = g.get_node_or_null(NodePath(n))
		if s != null:
			g.remove_child(s)
			s.free()
	var cuff_local: Vector3 = g.get_meta(&"cuff_local")
	var cuff: Vector3 = g.transform * cuff_local
	var inv: Transform3D = g.transform.affine_inverse()
	_sleeve(g, cuff_local, inv * forearm_exit(cuff, dir_hint, length), sleeve_mat, stripe_mat)



# --- Appended by H1: merge_meshes (draw-call reduction for static detail parts) ---
## Merges the DIRECT MeshInstance3D children of `parent` that share the same material_override (and vertex
## format) into one ArrayMesh per material. Children that have children of their own, have no material_override,
## carry meta "vm_keep", or whose name is in `skip` are left untouched; TextMesh labels are skipped unless
## `include_text`. Call it at the end of build() on pivots whose children never animate individually.
## Rarity-accent meta is preserved, so set_rarity() keeps working. Returns how many MeshInstance3D were removed.
static func merge_meshes(parent: Node3D, merged_name: String = "Merged", include_text: bool = false, skip: PackedStringArray = PackedStringArray()) -> int:
	if parent == null:
		return 0
	var fmt_mask: int = Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_COLOR
	var groups: Dictionary = {}
	var order: Array[String] = []
	for c: Node in parent.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or mi.material_override == null or mi.get_child_count() > 0:
			continue
		if mi.has_meta(&"vm_keep") or skip.has(String(mi.name)):
			continue
		if mi.mesh is TextMesh and not include_text:
			continue
		if mi.mesh.get_surface_count() < 1:
			continue
		# PrimitiveMeshes all emit normal+tangent+uv; ArrayMeshes (chamfer boxes) are grouped by their own format.
		var fmt: int = -1
		if mi.mesh is ArrayMesh:
			fmt = (mi.mesh as ArrayMesh).surface_get_format(0) & fmt_mask
		var key: String = "%d_%d" % [mi.material_override.get_instance_id(), fmt]
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		(groups[key] as Array).append(mi)
	var removed: int = 0
	var gi: int = 0
	for key: String in order:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for m: MeshInstance3D in list:
			for si: int in m.mesh.get_surface_count():
				st.append_from(m.mesh, si, m.transform)
		var first: MeshInstance3D = list[0]
		var out := MeshInstance3D.new()
		out.name = "%s%d" % [merged_name, gi]
		gi += 1
		out.mesh = st.commit()
		out.material_override = first.material_override
		out.layers = first.layers
		out.cast_shadow = first.cast_shadow
		if first.has_meta(&"rarity_accent"):
			out.set_meta(&"rarity_accent", true)
		parent.add_child(out)
		for m2: MeshInstance3D in list:
			parent.remove_child(m2)
			m2.free()
		removed += list.size() - 1
	return removed


# --- Appended by H1: glove_on (aim a Kit.glove along a grip axis, optional left-hand mirror, merged) ---
## Places a Kit.glove with its grip-bar axis along `axis` (the direction the hand's thumb side points) and the
## wrist/sleeve leaving roughly along `arm_dir`. left=true mirrors it into a left hand (back of hand flips side).
## The node is renamed `glove_name` (keep the "Glove" prefix) and its static parts are merged (glove ~16 ? ~5 meshes).
static func glove_on(parent: Node3D, glove_name: String, pos: Vector3, axis: Vector3, arm_dir: Vector3, r: float = 0.02, curl: float = 1.0, left: bool = false, _forearm: float = 0.0) -> Node3D:
	var g: Node3D = glove(parent, pos, Vector3.ZERO, r, curl)
	g.name = glove_name
	var y: Vector3 = axis.normalized()
	var z: Vector3 = (arm_dir - y * arm_dir.dot(y)).normalized()
	var x: Vector3 = y.cross(z)
	g.basis = Basis(-x if left else x, y, z)
	# Sleeve: short, steered down out of the bottom screen edge (H3 arm fix). `forearm` is kept for API
	# compatibility only; the old long horizontal extension rendered as a giant pipe in the real camera.
	reroute_sleeve(g, arm_dir)
	var fingers: Node3D = g.get_node_or_null(^"Fingers") as Node3D
	if fingers != null:
		merge_meshes(fingers, "FingersMerged")
	merge_meshes(g, "GloveMerged")
	return g
