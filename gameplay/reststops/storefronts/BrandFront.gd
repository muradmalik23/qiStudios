extends RefCounted
## Brand / cafe storefront builder (REST STOPS team, art-brands).
## Styles: chickfila, starbucks, panera, qdoba, aubonpain + generic (walkons, jerseymikes, unknown brand/cafe).
## API (CONTRACT §5): static func build(parent: Node3D, stop: Dictionary) -> Dictionary (anchors, local frame).
## Local frame: origin = entrance at ground, facade plane z=0, interior -Z, patio +Z. We never build the building:
## facade dressing lives on z∈[0,0.6]; the outdoor service area on z∈[0.6,14], x∈[-10,10].
## Performance: all static dressing is merged into ONE MeshInstance3D (one surface per material) and all
## collision lives on ONE StaticBody3D, so a storefront is ~40-90 nodes (mostly Label3D) and builds in a few ms.
## Original art only: brands are evoked with colors/typography/shapes — no logos, no trademarked slogans.

const Kit := preload("res://gameplay/reststops/storefronts/StorefrontKit.gd")

const MAX_OMNI: int = 3
## Common facade layout: title board centered at TITLE_Y (spans ~4.2..6.5 m), OPEN neon above the door.
const TITLE_Y: float = 5.35
const TITLE_H: float = 2.3
const OPEN_POS: Vector3 = Vector3(0, 3.64, 0.12)


## Big OPEN neon above the entrance (between the awnings, above the door frame). Uses 1 omni light.
static func _open_sign(ctx: Dictionary, col: Color, font_kind: String = "black", txt: String = "OPEN", w: float = 1.35) -> void:
	_neon(ctx, txt, OPEN_POS, w, 0.46, col, font_kind, true)

static var _prims: Dictionary = {}
static var _font_cache: Dictionary = {}


# =================================================================== entry
static func build(parent: Node3D, stop: Dictionary) -> Dictionary:
	var signage: Dictionary = _dict(stop.get("signage", {}))
	var style: String = str(signage.get("style", "")).to_lower()
	var root := Node3D.new()
	root.name = "BrandFront_" + (style if not style.is_empty() else "generic")
	parent.add_child(root)
	var ctx: Dictionary = _new_ctx(root, true)
	ctx["parent"] = parent
	ctx["stop"] = stop
	ctx["signage"] = signage
	ctx["style"] = style
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(stop.get("id", style)))
	ctx["rng"] = rng
	var anchors: Dictionary = Kit.default_anchors()
	match style:
		"chickfila":
			_build_chickfila(ctx, anchors)
		"starbucks":
			_build_starbucks(ctx, anchors)
		"panera":
			_build_panera(ctx, anchors)
		"qdoba":
			_build_qdoba(ctx, anchors)
		"aubonpain":
			_build_aubonpain(ctx, anchors)
		_:
			_build_generic(ctx, anchors)
	_commit(ctx)
	return anchors


# =================================================================== data helpers
static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}


static func _col(ctx: Dictionary, key: String, fallback: String) -> Color:
	var cols: Dictionary = _dict(_dict(ctx.get("signage", {})).get("colors", {}))
	return Kit.color(cols.get(key, ""), Color.html(fallback))


static func _title(ctx: Dictionary, fallback: String) -> String:
	var s: Dictionary = ctx.get("signage", {})
	var t: String = str(s.get("title", ""))
	if t.is_empty():
		t = str(_dict(ctx.get("stop", {})).get("display_name", fallback))
	return t if not t.is_empty() else fallback


static func _subtitle(ctx: Dictionary, fallback: String = "") -> String:
	var s: Dictionary = ctx.get("signage", {})
	var t: String = str(s.get("subtitle", ""))
	if t.is_empty():
		t = str(_dict(ctx.get("stop", {})).get("building", fallback))
	return t


static func _menu_lines(ctx: Dictionary, fallback: Array) -> Array:
	var v: Variant = _dict(ctx.get("stop", {})).get("menu_board", [])
	var out: Array = []
	if v is Array:
		for l: Variant in v:
			out.append(str(l))
	if out.is_empty():
		out = fallback.duplicate()
	return out.slice(0, 7)


static func _closed_sundays(ctx: Dictionary) -> bool:
	return bool(_dict(ctx.get("stop", {})).get("closed_sundays", false))


static func _awning_kind(ctx: Dictionary, fallback: String) -> String:
	var a: String = str(_dict(ctx.get("signage", {})).get("awning", ""))
	return a if a in ["stripes", "solid", "none"] else fallback


## Data color for a role, rejected (-> fallback) when its luminance is outside [lo, hi] (keeps contrast sane
## when stops.json assigns a role differently than this style expects).
static func _col_lum(ctx: Dictionary, key: String, fallback: String, lo: float, hi: float) -> Color:
	var c: Color = _col(ctx, key, fallback)
	var l: float = c.get_luminance()
	return c if (l >= lo and l <= hi) else Color.html(fallback)


## "CHICK-FIL-A" -> "Chick-fil-A" style casing for script/serif wordmarks (all-caps data titles).
static func _nice_case(t: String, special: Dictionary = {}) -> String:
	if special.has(t.to_lower()):
		return special[t.to_lower()]
	if t != t.to_upper():
		return t
	var words: PackedStringArray = t.to_lower().split(" ")
	for i in words.size():
		if not words[i].is_empty():
			words[i] = words[i].left(1).to_upper() + words[i].substr(1)
	return " ".join(words)


# =================================================================== batching core
static func _new_ctx(root: Node3D, with_body: bool) -> Dictionary:
	var ctx: Dictionary = {"root": root, "batch": {}, "frame": Transform3D.IDENTITY, "lights": 0, "body": null}
	if with_body:
		var body := StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = Kit.LAYER_WORLD_STATIC
		body.collision_mask = 0
		root.add_child(body)
		ctx["body"] = body
	return ctx


static func _prim(kind: String, a: float = 1.0, sides: int = 12) -> Array:
	var key: String = "%s|%.3f|%d" % [kind, a, sides]
	if _prims.has(key):
		return _prims[key]
	var pm: PrimitiveMesh
	if kind == "cyl":
		var c := CylinderMesh.new()
		c.bottom_radius = 1.0
		c.top_radius = a
		c.height = 1.0
		c.radial_segments = sides
		c.rings = 0
		pm = c
	elif kind == "sph":
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = sides
		s.rings = maxi(3, sides / 2)
		pm = s
	else:
		var b := BoxMesh.new()
		b.size = Vector3.ONE
		pm = b
	var arr: Array = pm.get_mesh_arrays()
	var out: Array = [arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX]]
	_prims[key] = out
	return out


static func _rot(rot_deg: Vector3) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))


static func _add(ctx: Dictionary, m: Material, prim: Array, scale: Vector3, pos: Vector3, rot_deg: Vector3) -> void:
	var xf := Transform3D(_rot(rot_deg) * Basis.from_scale(scale), pos)
	xf = (ctx["frame"] as Transform3D) * xf
	var b: Dictionary = ctx["batch"]
	if not b.has(m):
		b[m] = []
	(b[m] as Array).append([prim, xf])


static func _bx(ctx: Dictionary, size: Vector3, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	_add(ctx, m, _prim("box"), size, pos, rot_deg)


static func _cy(ctx: Dictionary, r: float, h: float, pos: Vector3, m: Material, top_ratio: float = 1.0,
		sides: int = 12, rot_deg: Vector3 = Vector3.ZERO) -> void:
	_add(ctx, m, _prim("cyl", top_ratio, sides), Vector3(r, h, r), pos, rot_deg)


static func _sp(ctx: Dictionary, r: float, pos: Vector3, m: Material, scale: Vector3 = Vector3.ONE,
		sides: int = 10, rot_deg: Vector3 = Vector3.ZERO) -> void:
	_add(ctx, m, _prim("sph", 1.0, sides), scale * r, pos, rot_deg)


## Collision box on the storefront's single StaticBody3D.
static func _coll(ctx: Dictionary, size: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var body: Variant = ctx.get("body", null)
	if body == null:
		return
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = (ctx["frame"] as Transform3D) * Transform3D(_rot(rot_deg), pos)
	(body as StaticBody3D).add_child(cs)


static func _solid(ctx: Dictionary, size: Vector3, pos: Vector3, m: Material, rot_deg: Vector3 = Vector3.ZERO) -> void:
	_coll(ctx, size, pos, rot_deg)
	_bx(ctx, size, pos, m, rot_deg)


static func _push(ctx: Dictionary, pos: Vector3, yaw_deg: float = 0.0) -> Transform3D:
	var old: Transform3D = ctx["frame"]
	ctx["frame"] = old * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos)
	return old


static func _commit(ctx: Dictionary) -> MeshInstance3D:
	var batch: Dictionary = ctx["batch"]
	if batch.is_empty():
		return null
	var am := ArrayMesh.new()
	for m: Variant in batch.keys():
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var idx := PackedInt32Array()
		for e: Array in batch[m]:
			var prim: Array = e[0]
			var xf: Transform3D = e[1]
			var base: int = v.size()
			v.append_array(xf * (prim[0] as PackedVector3Array))
			var nxf := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
			n.append_array(nxf * (prim[1] as PackedVector3Array))
			var pi: PackedInt32Array = prim[2]
			var start: int = idx.size()
			idx.resize(start + pi.size())
			for i in pi.size():
				idx[start + i] = pi[i] + base
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_INDEX] = idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(am.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = "Dressing"
	mi.mesh = am
	(ctx["root"] as Node3D).add_child(mi)
	batch.clear()
	return mi


static func _light(ctx: Dictionary, pos: Vector3, col: Color, energy: float, rng: float) -> OmniLight3D:
	if int(ctx["lights"]) >= MAX_OMNI:
		return null
	ctx["lights"] = int(ctx["lights"]) + 1
	var om := OmniLight3D.new()
	om.light_color = col
	om.light_energy = energy
	om.omni_range = rng
	om.shadow_enabled = false
	om.position = (ctx["frame"] as Transform3D) * pos
	(ctx["root"] as Node3D).add_child(om)
	return om


# =================================================================== text
static func _font(kind: String) -> Font:
	if kind.is_empty():
		return ThemeDB.fallback_font
	if _font_cache.has(kind):
		return _font_cache[kind]
	var f := SystemFont.new()
	var names: Array = []
	var weight: int = 400
	match kind:
		"script":
			names = ["Segoe Script", "Brush Script MT", "Lucida Handwriting", "URW Chancery L", "Z003"]
			weight = 700
		"hand":
			names = ["Segoe Print", "Ink Free", "Comic Sans MS", "Chalkboard", "Comic Neue"]
			weight = 700
		"serif":
			names = ["Georgia", "Palatino Linotype", "Book Antiqua", "Times New Roman", "DejaVu Serif"]
			weight = 700
		"serif_light":
			names = ["Georgia", "Palatino Linotype", "Times New Roman", "DejaVu Serif"]
			weight = 400
		"black":
			names = ["Arial Black", "Segoe UI Black", "Impact", "Helvetica Neue", "DejaVu Sans"]
			weight = 900
		"cond":
			names = ["Bahnschrift", "Arial Narrow", "Roboto Condensed", "DejaVu Sans Condensed"]
			weight = 700
		_:
			names = ["Segoe UI", "Helvetica", "Arial", "DejaVu Sans"]
			weight = 600
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.fallbacks = [ThemeDB.fallback_font]
	_font_cache[kind] = f
	return f


## Label fitted to a max box (meters). Faces +Z in the current frame unless rot_deg says otherwise.
static func _label(ctx: Dictionary, txt: String, pos: Vector3, max_w: float, max_h: float, col: Color,
		font_kind: String = "", emissive: bool = false, outline_col: Color = Color(0, 0, 0, 0.55),
		outline: int = 8, rot_deg: Vector3 = Vector3.ZERO, fsize: int = 96) -> Label3D:
	var f: Font = _font(font_kind)
	var sz: Vector2 = f.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1.0, fsize)
	sz.x += float(outline) * 2.0
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = Vector2(float(txt.length()) * float(fsize) * 0.55, float(fsize))
	var px: float = minf(max_w / sz.x, max_h / sz.y)
	var l := Kit.text(ctx["root"], txt, Vector3.ZERO, px, col, outline_col, outline, false, emissive, fsize)
	l.font = f
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS if outline == 0 else Label3D.ALPHA_CUT_DISABLED
	l.transform = (ctx["frame"] as Transform3D) * Transform3D(_rot(rot_deg), pos)
	return l


## Neon tube text on a dark backer; optional light (counts toward the omni budget).
static func _neon(ctx: Dictionary, txt: String, pos: Vector3, max_w: float, h: float, col: Color,
		font_kind: String = "black", with_light: bool = true, backer: bool = true) -> Label3D:
	if backer:
		_bx(ctx, Vector3(max_w + 0.3, h + 0.3, 0.05), pos + Vector3(0, 0, -0.04), Kit.mat(Color(0.05, 0.05, 0.06), 0.6))
		var tube: Material = Kit.mat(col, 0.3, 0.0, 4.0)
		var w: float = max_w + 0.18
		var hh: float = h + 0.18
		_bx(ctx, Vector3(w, 0.03, 0.03), pos + Vector3(0, hh * 0.5, 0), tube)
		_bx(ctx, Vector3(w, 0.03, 0.03), pos + Vector3(0, -hh * 0.5, 0), tube)
		_bx(ctx, Vector3(0.03, hh, 0.03), pos + Vector3(-w * 0.5, 0, 0), tube)
		_bx(ctx, Vector3(0.03, hh, 0.03), pos + Vector3(w * 0.5, 0, 0), tube)
	var l := _label(ctx, txt, pos + Vector3(0, 0, 0.03), max_w, h, col.lightened(0.55), font_kind, true, col, 12)
	l.name = "Neon_" + txt.replace(" ", "_").left(16)
	if with_light:
		_light(ctx, pos + Vector3(0, 0, 0.7), col, 1.1, 4.5)
	return l


# =================================================================== composite props (batched)
## Flat sign panel facing +Z (center = face center). rounded=true gives pill ends.
static func _panel(ctx: Dictionary, center: Vector3, w: float, h: float, face: Color, frame_col: Color,
		depth: float = 0.2, rounded: bool = false, frame_w: float = 0.12) -> void:
	var fm: Material = Kit.mat(face, 0.45, 0.1)
	var bm: Material = Kit.mat(frame_col, 0.4, 0.4)
	if rounded:
		var core_w: float = maxf(0.01, w - h)
		_bx(ctx, Vector3(core_w, h, depth), center, fm)
		for sx: float in [-1.0, 1.0]:
			_cy(ctx, h * 0.5, depth, center + Vector3(sx * core_w * 0.5, 0, 0), fm, 1.0, 20, Vector3(90, 0, 0))
		var bw: float = maxf(0.01, w - h)
		_bx(ctx, Vector3(bw, h + frame_w * 2.0, depth * 0.6), center + Vector3(0, 0, -depth * 0.35), bm)
		for sx: float in [-1.0, 1.0]:
			_cy(ctx, h * 0.5 + frame_w, depth * 0.6, center + Vector3(sx * bw * 0.5, 0, -depth * 0.35), bm, 1.0, 20,
				Vector3(90, 0, 0))
	else:
		_bx(ctx, Vector3(w, h, depth), center, fm)
		_bx(ctx, Vector3(w + frame_w * 2.0, frame_w, depth + 0.04), center + Vector3(0, h * 0.5 + frame_w * 0.5, 0), bm)
		_bx(ctx, Vector3(w + frame_w * 2.0, frame_w, depth + 0.04), center + Vector3(0, -h * 0.5 - frame_w * 0.5, 0), bm)
		_bx(ctx, Vector3(frame_w, h, depth + 0.04), center + Vector3(-w * 0.5 - frame_w * 0.5, 0, 0), bm)
		_bx(ctx, Vector3(frame_w, h, depth + 0.04), center + Vector3(w * 0.5 + frame_w * 0.5, 0, 0), bm)


## Storefront window dressing on the facade: frame, mullions, warm interior glow panel, glass.
static func _window(ctx: Dictionary, center: Vector3, size: Vector2, frame_col: Color, glow_col: Color,
		glow: float = 0.9, mullions: int = 2) -> void:
	var fm: Material = Kit.mat(frame_col, 0.4, 0.5)
	var z: float = center.z
	_bx(ctx, Vector3(size.x + 0.16, 0.1, 0.12), Vector3(center.x, center.y + size.y * 0.5, z), fm)
	_bx(ctx, Vector3(size.x + 0.3, 0.12, 0.22), Vector3(center.x, center.y - size.y * 0.5, z + 0.04), fm)
	_bx(ctx, Vector3(0.1, size.y, 0.12), Vector3(center.x - size.x * 0.5, center.y, z), fm)
	_bx(ctx, Vector3(0.1, size.y, 0.12), Vector3(center.x + size.x * 0.5, center.y, z), fm)
	for i in mullions:
		var x: float = center.x - size.x * 0.5 + size.x * float(i + 1) / float(mullions + 1)
		_bx(ctx, Vector3(0.05, size.y, 0.08), Vector3(x, center.y, z), fm)
	_bx(ctx, Vector3(size.x, size.y, 0.02), Vector3(center.x, center.y, z - 0.05), Kit.mat(glow_col, 0.6, 0.0, glow))
	_bx(ctx, Vector3(size.x, size.y, 0.01), Vector3(center.x, center.y, z + 0.01), Kit.glass_mat(Color(0.6, 0.72, 0.8, 0.22)))


## Sloped awning from the facade between x0..x1. kind: stripes | solid | none.
static func _awning(ctx: Dictionary, x0: float, x1: float, top_y: float, depth: float, drop: float,
		col_a: Color, col_b: Color, kind: String = "stripes", stripe_w: float = 0.45) -> void:
	if kind == "none":
		return
	var width: float = x1 - x0
	var slope_len: float = sqrt(depth * depth + drop * drop)
	var angle: float = rad_to_deg(atan2(drop, depth))
	var striped: bool = kind == "stripes"
	var count: int = maxi(1, int(round(width / stripe_w))) if striped else 1
	var sw: float = width / float(count)
	var ma: Material = Kit.mat(col_a, 0.85)
	var mb: Material = Kit.mat(col_b, 0.85)
	for i in count:
		var m: Material = ma if (i % 2 == 0 or not striped) else mb
		var x: float = x0 + sw * (float(i) + 0.5)
		_bx(ctx, Vector3(sw + 0.002, 0.05, slope_len), Vector3(x, top_y - drop * 0.5, depth * 0.5 + 0.05), m, Vector3(angle, 0, 0))
	# valance with scallops
	var vm: Material = mb if striped else Kit.mat(col_a.darkened(0.15), 0.85)
	_bx(ctx, Vector3(width, 0.24, 0.03), Vector3((x0 + x1) * 0.5, top_y - drop - 0.12, depth + 0.06), vm)
	var sc: int = maxi(2, int(width / 0.5))
	for i in sc:
		var x: float = x0 + width * (float(i) + 0.5) / float(sc)
		_cy(ctx, width / float(sc) * 0.48, 0.03, Vector3(x, top_y - drop - 0.24, depth + 0.06), vm, 1.0, 10, Vector3(90, 0, 0))
	var metal: Material = Kit.mat(Color(0.14, 0.14, 0.15), 0.4, 0.8)
	for sx: float in [x0 + 0.1, x1 - 0.1]:
		_bx(ctx, Vector3(0.04, 0.04, slope_len), Vector3(sx, top_y - drop * 0.5 - 0.06, depth * 0.5 + 0.05), metal, Vector3(angle, 0, 0))
	_bx(ctx, Vector3(width, 0.08, 0.08), Vector3((x0 + x1) * 0.5, top_y + 0.02, 0.05), metal)


## Blade sign projecting from the facade (double sided), board in the YZ plane at x.
static func _blade(ctx: Dictionary, x: float, y: float, w: float, h: float, board: Color, frame_col: Color,
		txt: String, txt_col: Color, font_kind: String, emissive: bool = true) -> void:
	var metal: Material = Kit.mat(Color(0.12, 0.12, 0.13), 0.4, 0.8)
	_bx(ctx, Vector3(0.06, 0.06, w + 0.5), Vector3(x, y + h * 0.5 + 0.12, (w + 0.5) * 0.5), metal)
	_bx(ctx, Vector3(0.08, 0.3, 0.1), Vector3(x, y + h * 0.5 + 0.12, 0.05), metal)
	_bx(ctx, Vector3(0.14, h, w), Vector3(x, y, 0.35 + w * 0.5), Kit.mat(board, 0.45, 0.1))
	_bx(ctx, Vector3(0.18, h + 0.12, 0.08), Vector3(x, y, 0.35), Kit.mat(frame_col, 0.4, 0.4))
	_bx(ctx, Vector3(0.18, h + 0.12, 0.08), Vector3(x, y, 0.35 + w), Kit.mat(frame_col, 0.4, 0.4))
	for side: float in [1.0, -1.0]:
		_label(ctx, txt, Vector3(x + 0.08 * side, y, 0.35 + w * 0.5), w * 0.86, h * 0.8, txt_col, font_kind, emissive,
			Color(0, 0, 0, 0.5), 6, Vector3(0, 90.0 * side, 0))


## Pop-up service counter with canopy + header. Returns the clerk position.
static func _service_counter(ctx: Dictionary, cx: float, cz: float, w: float, body: Color, top: Color,
		trim: Color, header_txt: String, header_col: Color, header_txt_col: Color, header_font: String = "black",
		canopy_col: Color = Color(0, 0, 0, 0)) -> Vector3:
	var d: float = 0.8
	_solid(ctx, Vector3(w, 0.99, d), Vector3(cx, 0.495, cz), Kit.mat(body, 0.6))
	_bx(ctx, Vector3(w + 0.1, 0.06, d + 0.14), Vector3(cx, 1.02, cz + 0.02), Kit.mat(top, 0.25, 0.3))
	_bx(ctx, Vector3(w - 0.12, 0.06, 0.02), Vector3(cx, 0.62, cz + d * 0.5 + 0.005), Kit.mat(trim, 0.3, 0.4, 1.2))
	_bx(ctx, Vector3(w + 0.02, 0.1, d + 0.02), Vector3(cx, 0.05, cz), Kit.mat(body.darkened(0.5), 0.8))
	# back shelf for the clerk side
	_bx(ctx, Vector3(w - 0.2, 0.05, 0.3), Vector3(cx, 0.85, cz - 0.5), Kit.mat(top.darkened(0.2), 0.5))
	# canopy posts + header
	var metal: Material = Kit.mat(Color(0.16, 0.16, 0.17), 0.4, 0.7)
	var px: float = w * 0.5 + 0.1
	for sx: float in [-px, px]:
		_cy(ctx, 0.05, 2.95, Vector3(cx + sx, 1.475, cz - 0.3), metal, 1.0, 8)
		_coll(ctx, Vector3(0.12, 2.9, 0.12), Vector3(cx + sx, 1.45, cz - 0.3))
	var hc: Color = header_col
	_bx(ctx, Vector3(w + 0.5, 0.52, 0.14), Vector3(cx, 2.72, cz + 0.12), Kit.mat(hc, 0.5, 0.1))
	_bx(ctx, Vector3(w + 0.56, 0.05, 0.18), Vector3(cx, 2.99, cz + 0.12), Kit.mat(trim, 0.4, 0.4))
	_bx(ctx, Vector3(w + 0.56, 0.05, 0.18), Vector3(cx, 2.45, cz + 0.12), Kit.mat(trim, 0.4, 0.4))
	var cc: Color = canopy_col if canopy_col.a > 0.0 else hc.darkened(0.25)
	_bx(ctx, Vector3(w + 0.6, 0.06, 1.5), Vector3(cx, 3.03, cz - 0.45), Kit.mat(cc, 0.8), Vector3(-6, 0, 0))
	_label(ctx, header_txt, Vector3(cx, 2.72, cz + 0.2), w + 0.2, 0.36, header_txt_col, header_font, true,
		Color(0, 0, 0, 0.45), 6)
	return Vector3(cx, 0, cz - 0.85)


## Menu board (wall or freestanding with legs). Returns ground transform for the anchor.
static func _menu(ctx: Dictionary, title: String, lines: Array, center: Vector3, w: float, h: float,
		frame_col: Color, board_col: Color, title_col: Color, text_col: Color, title_font: String = "black",
		line_font: String = "", legs: bool = true, yaw_deg: float = 0.0, emissive: bool = true) -> Transform3D:
	var old: Transform3D = _push(ctx, Vector3(center.x, 0, center.z), yaw_deg)
	var cy: float = center.y
	_bx(ctx, Vector3(w + 0.16, h + 0.16, 0.08), Vector3(0, cy, -0.03), Kit.mat(frame_col, 0.5, 0.3))
	_bx(ctx, Vector3(w, h, 0.06), Vector3(0, cy, 0), Kit.mat(board_col, 0.9, 0.0, 0.05))
	if legs:
		for sx: float in [-w * 0.42, w * 0.42]:
			_bx(ctx, Vector3(0.08, cy - h * 0.5 + 0.05, 0.08), Vector3(sx, (cy - h * 0.5) * 0.5, -0.06), Kit.mat(frame_col.darkened(0.3), 0.6, 0.3))
		_coll(ctx, Vector3(w, cy + h * 0.5, 0.25), Vector3(0, (cy + h * 0.5) * 0.5, -0.05))
	var title_h: float = minf(0.36, h * 0.18)
	_label(ctx, title, Vector3(0, cy + h * 0.5 - title_h * 0.5 - 0.08, 0.045), w * 0.9, title_h, title_col, title_font,
		emissive, Color(0, 0, 0, 0.6), 6)
	_bx(ctx, Vector3(w * 0.86, 0.025, 0.01), Vector3(0, cy + h * 0.5 - title_h - 0.13, 0.035), Kit.mat(title_col, 0.5, 0.0, 0.6))
	var n: int = maxi(1, lines.size())
	var avail: float = h - title_h - 0.3
	var lh: float = minf(0.28, avail / float(n))
	var y0: float = cy + h * 0.5 - title_h - 0.2 - lh * 0.5
	var left_x: float = -w * 0.46
	var price_col: Color = title_col.lerp(Color(1, 1, 1), 0.25)
	for i in lines.size():
		var y: float = y0 - lh * float(i)
		var parts: Array = _split_price(str(lines[i]))
		if (parts[1] as String).is_empty():
			_label(ctx, parts[0], Vector3(0, y, 0.045), w * 0.92, lh * 0.74, text_col, line_font,
				emissive, Color(0, 0, 0, 0.5), 3, Vector3.ZERO, 64)
			continue
		# item name left-aligned, price right-aligned (reads far better than one long centered line)
		var nl := _label(ctx, parts[0], Vector3(left_x, y, 0.045), w * 0.68, lh * 0.74, text_col, line_font,
			emissive, Color(0, 0, 0, 0.5), 3, Vector3.ZERO, 64)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var pl := _label(ctx, parts[1], Vector3(-left_x, y, 0.045), w * 0.24, lh * 0.74, price_col, title_font,
			emissive, Color(0, 0, 0, 0.5), 3, Vector3.ZERO, 64)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ctx["frame"] = old
	return old * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(center.x, 0, center.z))


## "Item — 250 BB" / "Item ..... 250 BB" -> ["Item", "250 BB"]; no separator -> [line, ""].
static func _split_price(line: String) -> Array:
	for sep: String in [" — ", " – ", " ..... ", " .... ", " ... ", " - "]:
		var i: int = line.rfind(sep)
		if i > 0:
			var price: String = line.substr(i + sep.length()).strip_edges()
			if price.length() <= 14:
				return [line.left(i).strip_edges(), price]
	return [line, ""]


## Patio table: round/square top, n chairs, optional 2-tone umbrella. Table collision only.
static func _table(ctx: Dictionary, pos: Vector3, top_col: Color, chair_col: Color, chairs: int = 4,
		umb_a: Color = Color(0, 0, 0, 0), umb_b: Color = Color(0, 0, 0, 0), square: bool = false, chair_r: float = 0.74) -> void:
	var metal: Material = Kit.mat(Color(0.17, 0.17, 0.18), 0.4, 0.8)
	var tm: Material = Kit.mat(top_col, 0.4, 0.15)
	if square:
		_bx(ctx, Vector3(0.82, 0.05, 0.82), pos + Vector3(0, 0.74, 0), tm)
	else:
		_cy(ctx, 0.44, 0.05, pos + Vector3(0, 0.74, 0), tm, 1.0, 18)
	_cy(ctx, 0.04, 0.72, pos + Vector3(0, 0.36, 0), metal, 1.0, 8)
	_cy(ctx, 0.26, 0.04, pos + Vector3(0, 0.02, 0), metal, 1.0, 12)
	_coll(ctx, Vector3(0.84, 0.78, 0.84), pos + Vector3(0, 0.39, 0))
	var cm: Material = Kit.mat(chair_col, 0.6, 0.1)
	for i in chairs:
		var a: float = TAU * float(i) / float(chairs) + PI * 0.25
		var cp := pos + Vector3(cos(a) * chair_r, 0, sin(a) * chair_r)
		var yaw: float = rad_to_deg(atan2(cos(a), sin(a)))
		var old: Transform3D = _push(ctx, cp, yaw)
		_bx(ctx, Vector3(0.44, 0.05, 0.42), Vector3(0, 0.46, 0), cm)
		_bx(ctx, Vector3(0.44, 0.3, 0.04), Vector3(0, 0.78, 0.2), cm, Vector3(-8, 0, 0))
		for lx: float in [-0.19, 0.19]:
			for lz: float in [-0.17, 0.17]:
				_bx(ctx, Vector3(0.035, 0.46, 0.035), Vector3(lx, 0.23, lz), metal)
			_bx(ctx, Vector3(0.035, 0.42, 0.035), Vector3(lx, 0.66, 0.19), metal, Vector3(-8, 0, 0))
		ctx["frame"] = old
	if umb_a.a > 0.0:
		var ub: Color = umb_b if umb_b.a > 0.0 else umb_a.lightened(0.4)
		_cy(ctx, 0.025, 2.35, pos + Vector3(0, 1.175, 0), metal, 1.0, 6)
		_cy(ctx, 1.35, 0.4, pos + Vector3(0, 2.28, 0), Kit.mat(umb_a, 0.85), 0.05, 8)
		_cy(ctx, 1.36, 0.14, pos + Vector3(0, 2.03, 0), Kit.mat(ub, 0.85), 1.0, 8)
		_sp(ctx, 0.06, pos + Vector3(0, 2.5, 0), Kit.mat(ub, 0.6), Vector3.ONE, 6)


static func _planter(ctx: Dictionary, pos: Vector3, size: Vector3, box_col: Color, bloom: Color = Color(0, 0, 0, 0)) -> void:
	_solid(ctx, size, pos + Vector3(0, size.y * 0.5, 0), Kit.mat(box_col, 0.8))
	_bx(ctx, Vector3(size.x + 0.06, 0.05, size.z + 0.06), pos + Vector3(0, size.y + 0.02, 0), Kit.mat(box_col.lightened(0.2), 0.7))
	var leaf: Material = Kit.mat(Color(0.2, 0.4, 0.17), 0.9)
	var leaf2: Material = Kit.mat(Color(0.27, 0.48, 0.2), 0.9)
	var n: int = maxi(1, int(size.x / 0.42))
	var rng: RandomNumberGenerator = ctx["rng"]
	for i in n:
		var x: float = -size.x * 0.5 + size.x * (float(i) + 0.5) / float(n)
		var r: float = rng.randf_range(0.24, 0.32)
		_sp(ctx, r, pos + Vector3(x, size.y + r * 0.7, rng.randf_range(-0.05, 0.05)), leaf if i % 2 == 0 else leaf2, Vector3(1, 0.85, 1), 8)
		if bloom.a > 0.0 and i % 2 == 1:
			_sp(ctx, 0.07, pos + Vector3(x + 0.1, size.y + r * 1.3, 0.12), Kit.mat(bloom, 0.6), Vector3.ONE, 6)


## Sagging string of bulbs between point pairs + one shared warm light (budgeted).
static func _string_lights(ctx: Dictionary, segs: Array, col: Color = Color(1.0, 0.8, 0.48),
		light_pos: Vector3 = Vector3(0, 3.0, 7.0), energy: float = 0.9) -> void:
	var bulb: Material = Kit.mat(col, 0.3, 0.0, 4.0)
	var wire: Material = Kit.mat(Color(0.08, 0.08, 0.08), 0.8)
	for s: Array in segs:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var sag: float = 0.45
		var n: int = maxi(4, int(a.distance_to(b) / 0.9))
		var prev: Vector3 = a
		for i in n + 1:
			var t: float = float(i) / float(n)
			var p: Vector3 = a.lerp(b, t)
			p.y -= sag * 4.0 * t * (1.0 - t)
			if i > 0:
				var mid: Vector3 = (prev + p) * 0.5
				var seg: Vector3 = p - prev
				var xf_basis := Basis.looking_at(seg.normalized(), Vector3.UP if absf(seg.normalized().y) < 0.95 else Vector3.RIGHT)
				var xf := Transform3D(xf_basis * Basis.from_scale(Vector3(0.012, 0.012, seg.length())), mid)
				var b2: Dictionary = ctx["batch"]
				if not b2.has(wire):
					b2[wire] = []
				(b2[wire] as Array).append([_prim("box"), (ctx["frame"] as Transform3D) * xf])
			_sp(ctx, 0.055, p - Vector3(0, 0.06, 0), bulb, Vector3(1, 1.3, 1), 6)
			prev = p
	_light(ctx, light_pos, col, energy, 11.0)


static func _pole(ctx: Dictionary, pos: Vector3, h: float, col: Color = Color(0.15, 0.15, 0.16)) -> void:
	_cy(ctx, 0.06, h, pos + Vector3(0, h * 0.5, 0), Kit.mat(col, 0.4, 0.7), 1.0, 8)
	_cy(ctx, 0.2, 0.12, pos + Vector3(0, 0.06, 0), Kit.mat(Color(0.5, 0.5, 0.5), 0.8), 1.0, 10)
	_coll(ctx, Vector3(0.16, h, 0.16), pos + Vector3(0, h * 0.5, 0))


## Paved patio + door mat.
static func _patio(ctx: Dictionary, paver: Color, mat_col: Color) -> void:
	_bx(ctx, Vector3(19.6, 0.03, 13.0), Vector3(0, 0.015, 6.9), Kit.mat(paver, 0.95))
	# paver seams
	var seam: Material = Kit.mat(paver.darkened(0.25), 0.95)
	for i in 6:
		_bx(ctx, Vector3(19.6, 0.032, 0.04), Vector3(0, 0.016, 1.4 + float(i) * 2.2), seam)
	for i in 8:
		_bx(ctx, Vector3(0.04, 0.032, 13.0), Vector3(-8.4 + float(i) * 2.4, 0.016, 6.9), seam)
	_bx(ctx, Vector3(2.4, 0.04, 1.3), Vector3(0, 0.02, 0.9), Kit.mat(mat_col, 0.95))


## Post-apocalyptic edge: sandbag walls with a central gap, saw-horse barricades, hand-painted SAFE ZONE sign,
## scorch marks and debris. Still inviting: the gap is wide and lit.
static func _apocalypse(ctx: Dictionary, sign_x: float = -5.6, scorch: Array = []) -> void:
	var rng: RandomNumberGenerator = ctx["rng"]
	var bag_a: Material = Kit.mat(Color(0.56, 0.5, 0.36), 0.95)
	var bag_b: Material = Kit.mat(Color(0.48, 0.43, 0.3), 0.95)
	var z: float = 13.25
	for seg: Array in [[-9.6, -2.4], [2.4, 9.6]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		for row in 3:
			var off: float = 0.31 if row % 2 == 1 else 0.0
			var bw: float = 0.62
			var count: int = int((x1 - x0 - off) / bw)
			if row == 2:
				count = int(count * 0.75)
			for i in count:
				var x: float = x0 + off + bw * (float(i) + 0.5)
				if row == 2 and seg[0] > 0.0:
					x = x1 - off - bw * (float(i) + 0.5)
				_sp(ctx, 1.0, Vector3(x, 0.13 + float(row) * 0.23, z + rng.randf_range(-0.04, 0.04)),
					bag_a if (i + row) % 3 != 0 else bag_b, Vector3(0.31, 0.13, 0.2), 8, Vector3(0, rng.randf_range(-6, 6), rng.randf_range(-3, 3)))
		_coll(ctx, Vector3(x1 - x0, 0.75, 0.5), Vector3((x0 + x1) * 0.5, 0.375, z))
	# saw-horse barricades flanking the gap (outside the walkway)
	var orange: Material = Kit.mat(Color(1.0, 0.45, 0.08), 0.6)
	var white: Material = Kit.mat(Color(0.95, 0.95, 0.92), 0.6)
	var wood: Material = Kit.mat(Color(0.35, 0.3, 0.25), 0.8)
	for sx: float in [-1.0, 1.0]:
		var old: Transform3D = _push(ctx, Vector3(sx * 3.2, 0, z + 0.6), sx * 12.0)
		for lx: float in [-0.6, 0.6]:
			_bx(ctx, Vector3(0.06, 1.0, 0.06), Vector3(lx, 0.48, 0.15), wood, Vector3(-12, 0, 0))
			_bx(ctx, Vector3(0.06, 1.0, 0.06), Vector3(lx, 0.48, -0.15), wood, Vector3(12, 0, 0))
		for k in 6:
			_bx(ctx, Vector3(0.24, 0.22, 0.04), Vector3(-0.6 + 0.24 * float(k), 0.86, 0.03), orange if k % 2 == 0 else white, Vector3(0, 0, -30))
		_bx(ctx, Vector3(1.5, 0.22, 0.02), Vector3(0, 0.86, 0.0), white)
		_coll(ctx, Vector3(1.4, 1.0, 0.4), Vector3(0, 0.5, 0))
		ctx["frame"] = old
	# hand-painted SAFE ZONE sign on posts behind the sandbags
	var old2: Transform3D = _push(ctx, Vector3(sign_x, 0, z - 0.35), 0.0)
	var post: Material = Kit.mat(Color(0.4, 0.31, 0.22), 0.85)
	for px: float in [-1.0, 1.0]:
		_bx(ctx, Vector3(0.1, 2.0, 0.1), Vector3(px, 1.0, -0.05), post)
	_bx(ctx, Vector3(2.7, 1.15, 0.05), Vector3(0, 1.6, 0.02), Kit.mat(Color(0.74, 0.6, 0.4), 0.9), Vector3(0, 0, 2.5))
	_bx(ctx, Vector3(2.5, 0.06, 0.02), Vector3(0, 1.08, 0.05), Kit.mat(Color(0.12, 0.62, 0.22), 0.9), Vector3(0, 0, 2.5))
	_label(ctx, "SAFE ZONE", Vector3(0, 1.78, 0.06), 2.45, 0.6, Color(0.82, 0.08, 0.06), "hand", false,
		Color(1, 1, 1, 0.75), 6, Vector3(0, 0, 2.5))
	_label(ctx, "no bots past the sandbags\nhumans & hungry welcome", Vector3(0.02, 1.33, 0.06), 2.3, 0.36,
		Color(0.1, 0.08, 0.06), "hand", false, Color(1, 1, 1, 0), 0, Vector3(0, 0, 2.5))
	_coll(ctx, Vector3(2.2, 0.2, 0.2), Vector3(0, 1.0, 0))
	ctx["frame"] = old2
	# scorch marks (irregular translucent soot splats, not discs) + debris
	var soots: Array = [Kit.mat(Color(0.1, 0.085, 0.07, 0.45), 1.0, 0.0, 0.0, true),
		Kit.mat(Color(0.05, 0.045, 0.04, 0.6), 1.0, 0.0, 0.0, true)]
	var spots: Array = scorch if not scorch.is_empty() else [Vector3(6.2, 0, 12.0), Vector3(-8.6, 0, 7.5), Vector3(3.0, 0, 13.9)]
	for s: Vector3 in spots:
		var r: float = rng.randf_range(0.55, 0.85)
		for k in 5:
			var off := Vector3(rng.randf_range(-r, r) * 0.6, 0, rng.randf_range(-r, r) * 0.6)
			var sc := Vector3(r * rng.randf_range(0.35, 0.8), 0.004, r * rng.randf_range(0.2, 0.5))
			_add(ctx, soots[0] if k < 3 else soots[1], _prim("cyl", 1.0, 14), sc,
				s + off + Vector3(0, 0.034 + float(k) * 0.003, 0), Vector3(0, rng.randf_range(0, 180), 0))
		for k in 3:
			_bx(ctx, Vector3(rng.randf_range(0.06, 0.16), 0.04, rng.randf_range(0.06, 0.2)),
				s + Vector3(rng.randf_range(-r, r), 0.05, rng.randf_range(-r, r)), Kit.mat(Color(0.2, 0.21, 0.22), 0.5, 0.7),
				Vector3(0, rng.randf_range(0, 90), 0))
	# scorch streak on the facade near the right edge (z just in front of the wall)
	_bx(ctx, Vector3(0.9, 1.6, 0.01), Vector3(7.6, 0.9, 0.012), Kit.mat(Color(0.06, 0.05, 0.05, 0.5), 1.0, 0.0, 0.0, true))
	_bx(ctx, Vector3(0.5, 2.3, 0.01), Vector3(7.75, 1.4, 0.014), Kit.mat(Color(0.06, 0.05, 0.05, 0.35), 1.0, 0.0, 0.0, true), Vector3(0, 0, 6))


## Door surround in brand color (facade only, never blocks the door opening x∈[-1.3,1.3]).
static func _door_frame(ctx: Dictionary, col: Color, trim: Color) -> void:
	var m: Material = Kit.mat(col, 0.5, 0.2)
	var t: Material = Kit.mat(trim, 0.4, 0.5)
	for sx: float in [-1.45, 1.45]:
		_bx(ctx, Vector3(0.22, 3.0, 0.14), Vector3(sx, 1.5, 0.07), m)
	_bx(ctx, Vector3(3.12, 0.26, 0.16), Vector3(0, 3.0, 0.08), m)
	_bx(ctx, Vector3(3.2, 0.05, 0.2), Vector3(0, 3.15, 0.1), t)


## Clerk + standard anchor dictionary update.
static func _set_anchors(anchors: Dictionary, counter_pos: Vector3, clerk_pos: Vector3, heal: Vector3,
		workbench: Vector3, terminal: Vector3, bus: Vector3, respawn: Vector3, menu_xf: Transform3D, icon_h: float = 9.5) -> void:
	anchors["counter"] = Transform3D(Basis(), counter_pos)
	anchors["clerk"] = Transform3D(Basis(Vector3.UP, PI), clerk_pos)
	anchors["heal"] = Transform3D(Basis(), heal)
	anchors["workbench"] = Transform3D(Basis(), workbench)
	anchors["terminal"] = Transform3D(Basis(), terminal)
	anchors["bus"] = Transform3D(Basis(), bus)
	anchors["respawn"] = Transform3D(Basis(), respawn)
	anchors["shop_menu_board"] = menu_xf
	anchors["icon_height"] = icon_h


## Roll-down shutter (hidden by default) over a service counter; gameplay toggles visible on Sundays.
static func _shutter(ctx: Dictionary, cx: float, cz: float, w: float, msg: String, sub: String, col: Color) -> Node3D:
	var sh := Node3D.new()
	sh.name = "Shutter"
	sh.visible = false
	(ctx.get("parent", ctx["root"]) as Node3D).add_child(sh)
	var sctx: Dictionary = _new_ctx(sh, false)
	sctx["rng"] = ctx["rng"]
	var steel: Material = Kit.mat(Color(0.62, 0.64, 0.66), 0.45, 0.75)
	var rib: Material = Kit.mat(Color(0.48, 0.5, 0.52), 0.5, 0.75)
	var z: float = cz + 0.5
	var top_y: float = 2.42
	_cy(sctx, 0.17, w + 0.3, Vector3(cx, top_y + 0.02, z), Kit.mat(col, 0.5, 0.2), 1.0, 12, Vector3(0, 0, 90))
	_bx(sctx, Vector3(w + 0.1, top_y - 0.05, 0.03), Vector3(cx, (top_y - 0.05) * 0.5 + 0.05, z), steel)
	var n: int = 16
	for i in n:
		var y: float = 0.1 + (top_y - 0.2) * (float(i) + 0.5) / float(n)
		_bx(sctx, Vector3(w + 0.1, 0.025, 0.05), Vector3(cx, y, z + 0.02), rib)
	for sx: float in [-1.0, 1.0]:
		_bx(sctx, Vector3(0.07, top_y, 0.09), Vector3(cx + sx * (w * 0.5 + 0.06), top_y * 0.5, z), Kit.mat(Color(0.25, 0.25, 0.27), 0.4, 0.8))
	_bx(sctx, Vector3(w * 0.8, 0.9, 0.02), Vector3(cx, 1.45, z + 0.055), Kit.mat(Color(0.97, 0.96, 0.92), 0.7))
	_label(sctx, msg, Vector3(cx, 1.62, z + 0.07), w * 0.74, 0.36, col, "black", false, Color(1, 1, 1, 0), 0)
	_label(sctx, sub, Vector3(cx, 1.24, z + 0.07), w * 0.74, 0.26, Color(0.15, 0.15, 0.15), "hand", false, Color(1, 1, 1, 0), 0)
	_commit(sctx)
	return sh


# =================================================================== CHICK-FIL-A
static func _build_chickfila(ctx: Dictionary, anchors: Dictionary) -> void:
	var red: Color = _col(ctx, "primary", "#E51636")
	var white: Color = _col(ctx, "secondary", "#FFFFFF")
	var deep: Color = _col(ctx, "accent", "#DD0031")
	var neon_c: Color = _col(ctx, "neon", "#FF2D4B")
	var dark_red: Color = red.darkened(0.35)
	_patio(ctx, Color(0.62, 0.58, 0.54), dark_red)
	_door_frame(ctx, white, red)
	# --- facade: windows, awnings, title
	_window(ctx, Vector3(-4.1, 1.62, 0.07), Vector2(3.6, 2.1), Color(0.18, 0.18, 0.2), Color(1.0, 0.86, 0.66), 1.0)
	_window(ctx, Vector3(4.1, 1.62, 0.07), Vector2(3.6, 2.1), Color(0.18, 0.18, 0.2), Color(1.0, 0.86, 0.66), 1.0)
	var awn: String = _awning_kind(ctx, "solid")
	_awning(ctx, -6.1, -1.9, 3.2, 1.3, 0.5, red, white, awn)
	# big rounded white title board, red frame, script wordmark (readable from 40 m+)
	_panel(ctx, Vector3(0, TITLE_Y, 0.34), 10.2, TITLE_H, white, red, 0.22, true, 0.16)
	_label(ctx, _nice_case(_title(ctx, "Chick-fil-A"), {"chick-fil-a": "Chick-fil-A"}), Vector3(0.05, TITLE_Y + 0.22, 0.47),
		8.4, 1.55, red, "script", false, Color(0.55, 0.0, 0.05, 0.6), 4)
	_label(ctx, _subtitle(ctx, "Frieda Parker Hall").to_upper(), Vector3(0, TITLE_Y - 0.8, 0.47), 7.4, 0.42, dark_red, "black",
		false, Color(1, 1, 1, 0), 0)
	# --- OPEN neon (light 1) above the door
	_open_sign(ctx, neon_c, "sans")
	# --- CLOSED SUNDAYS plaque: brass frame hung inside the right window, top-left
	var pq := Vector3(3.0, 2.05, 0.13)
	_bx(ctx, Vector3(1.06, 0.84, 0.04), pq, Kit.mat(Color(0.72, 0.58, 0.3), 0.3, 0.8))
	_bx(ctx, Vector3(0.94, 0.72, 0.02), pq + Vector3(0, 0, 0.025), Kit.mat(Color(0.97, 0.95, 0.9), 0.6))
	_label(ctx, "CLOSED\nSUNDAYS", pq + Vector3(0, 0.07, 0.04), 0.86, 0.46, red, "serif", false, Color(1, 1, 1, 0), 0)
	_label(ctx, "even the robots rest", pq + Vector3(0, -0.26, 0.04), 0.8, 0.1, Color(0.2, 0.2, 0.2), "hand", false, Color(1, 1, 1, 0), 0)
	# --- service counter (left) + shutter
	var cx: float = -4.6
	var cz: float = 3.4
	var clerk: Vector3 = _service_counter(ctx, cx, cz, 3.4, red, white, white, "ORDER HERE · MY PLEASURE", red, white, "sans", red.darkened(0.15))
	# trays + cups on the counter
	for i in 3:
		_bx(ctx, Vector3(0.42, 0.03, 0.3), Vector3(cx - 1.0 + float(i) * 1.0, 1.065, cz + 0.05), Kit.mat(Color(0.2, 0.2, 0.22), 0.5))
		_cy(ctx, 0.05, 0.16, Vector3(cx - 0.88 + float(i) * 1.0, 1.16, cz + 0.05), Kit.mat(white, 0.6), 1.18, 10)
		_cy(ctx, 0.052, 0.04, Vector3(cx - 0.88 + float(i) * 1.0, 1.15, cz + 0.05), Kit.mat(red, 0.6), 1.0, 10)
	if _closed_sundays(ctx):
		_shutter(ctx, cx, cz, 3.4, "CLOSED SUNDAYS", "back Monday, Boilermaker. stay crispy.", red)
	# --- signature 1: the legendary winding queue (stanchions + belts with collision)
	var post_m: Material = Kit.mat(Color(0.75, 0.76, 0.78), 0.25, 0.9)
	var belt_m: Material = Kit.mat(red, 0.6)
	var rows: Array = [[4.75, -6.6, -2.2], [5.85, -7.8, -3.4], [6.95, -6.6, -2.2], [8.05, -7.8, -2.2]]
	for r: Array in rows:
		var z: float = r[0]
		var xa: float = r[1]
		var xb: float = r[2]
		var n: int = int(round((xb - xa) / 1.1))
		for i in n + 1:
			var x: float = lerpf(xa, xb, float(i) / float(n))
			_cy(ctx, 0.035, 0.95, Vector3(x, 0.475, z), post_m, 1.0, 8)
			_cy(ctx, 0.17, 0.04, Vector3(x, 0.02, z), post_m, 1.0, 10)
			_sp(ctx, 0.05, Vector3(x, 0.97, z), post_m, Vector3.ONE, 6)
		_bx(ctx, Vector3(xb - xa, 0.06, 0.012), Vector3((xa + xb) * 0.5, 0.88, z), belt_m)
		_coll(ctx, Vector3(xb - xa, 1.0, 0.1), Vector3((xa + xb) * 0.5, 0.5, z))
	# end posts tying the serpentine together on the outer sides
	for e: Array in [[-7.8, 5.85, 8.05], [-2.2, 4.75, 6.95]]:
		_bx(ctx, Vector3(0.012, 0.06, e[2] - e[1]), Vector3(e[0], 0.88, (e[1] + e[2]) * 0.5), belt_m)
		_coll(ctx, Vector3(0.1, 1.0, e[2] - e[1]), Vector3(e[0], 0.5, (e[1] + e[2]) * 0.5))
	# "line starts here" sign at the queue entrance
	_bx(ctx, Vector3(0.05, 1.4, 0.05), Vector3(-1.95, 0.7, 8.6), post_m)
	_bx(ctx, Vector3(0.95, 0.6, 0.03), Vector3(-1.95, 1.5, 8.6), Kit.mat(white, 0.6))
	_bx(ctx, Vector3(0.95, 0.12, 0.035), Vector3(-1.95, 1.74, 8.6), Kit.mat(red, 0.6))
	_label(ctx, "LINE STARTS HERE\n(yes, really)\n~ 4 min wait ~", Vector3(-1.95, 1.43, 8.62), 0.85, 0.4, Color(0.15, 0.15, 0.15), "sans", false, Color(1, 1, 1, 0), 0)
	# --- signature 2: MOBILE ORDER PICKUP express window (right window, own flat canopy, no awning)
	_bx(ctx, Vector3(3.1, 0.08, 0.62), Vector3(4.6, 1.0, 0.36), Kit.mat(white, 0.3, 0.2))
	_solid(ctx, Vector3(3.0, 0.95, 0.5), Vector3(4.6, 0.475, 0.3), Kit.mat(red, 0.6))
	for i in 3:
		var bx: float = 3.9 + float(i) * 0.6
		_bx(ctx, Vector3(0.3, 0.36, 0.2), Vector3(bx, 1.22, 0.38), Kit.mat(white, 0.7))
		_bx(ctx, Vector3(0.31, 0.06, 0.21), Vector3(bx, 1.3, 0.38), Kit.mat(red, 0.7))
	var metal: Material = Kit.mat(Color(0.2, 0.2, 0.22), 0.4, 0.7)
	_bx(ctx, Vector3(4.2, 0.07, 0.9), Vector3(4.1, 2.84, 0.47), Kit.mat(red, 0.6))
	_bx(ctx, Vector3(4.2, 0.16, 0.04), Vector3(4.1, 2.78, 0.92), Kit.mat(white, 0.5))
	for sx: float in [-1.9, 1.9]:
		_bx(ctx, Vector3(0.04, 0.04, 0.95), Vector3(4.1 + sx, 3.1, 0.45), metal, Vector3(-28, 0, 0))
	_neon(ctx, "MOBILE ORDER PICKUP", Vector3(4.1, 3.3, 0.16), 3.5, 0.4, Color(1.0, 0.95, 0.9), "sans", false, true)
	_label(ctx, "skip the line. not the robots.", Vector3(4.1, 2.78, 0.95), 3.6, 0.12, red, "hand", false, Color(1, 1, 1, 0), 0)
	# --- signature 3: hand-painted parody billboard + cow-ish cutout
	_eat_mor_scrap(ctx, Vector3(-8.5, 0, 9.4), 34.0, red)
	# --- patio
	_table(ctx, Vector3(3.6, 0, 8.4), white, red, 4, red, white)
	_table(ctx, Vector3(7.1, 0, 8.0), white, red, 4, red, white)
	_table(ctx, Vector3(5.2, 0, 11.2), white, red, 2)
	_table(ctx, Vector3(-3.6, 0, 10.6), white, red, 2)
	_planter(ctx, Vector3(-2.3, 0, 0.75), Vector3(0.8, 0.55, 0.6), Color(0.85, 0.85, 0.83), Color(0.95, 0.2, 0.25))
	_planter(ctx, Vector3(8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), Color(0.85, 0.85, 0.83), Color(0.95, 0.2, 0.25))
	_planter(ctx, Vector3(-8.7, 0, 1.0), Vector3(1.6, 0.55, 0.7), Color(0.85, 0.85, 0.83), Color(0.95, 0.2, 0.25))
	_pole(ctx, Vector3(9.4, 0, 12.5), 4.8)
	_pole(ctx, Vector3(-3.0, 0, 12.5), 4.8)
	_string_lights(ctx, [[Vector3(6.6, 3.4, 0.4), Vector3(9.4, 4.7, 12.5)], [Vector3(-3.0, 4.7, 12.5), Vector3(9.4, 4.7, 12.5)]],
		Color(1.0, 0.85, 0.6), Vector3(2.5, 3.0, 8.0), 0.8)
	_apocalypse(ctx, 5.8, [Vector3(-8.6, 0, 9.6), Vector3(2.2, 0, 12.4), Vector3(8.4, 0, 5.6)])
	var menu_xf: Transform3D = _menu(ctx, "MENU", _menu_lines(ctx, ["Chicken Armor ..... 250 BB", "Nugget Launcher ..... 900 BB",
		"Waffle-Fry Ammo ..... 150 BB", "Lemonade Shield ..... 300 BB", "Sauce Packet (Med) ..... 200 BB"]),
		Vector3(-8.0, 2.05, 3.5), 2.3, 2.3, red, Color(0.08, 0.06, 0.06), white, Color(1.0, 0.95, 0.9), "sans", "", true, 18.0)
	_set_anchors(anchors, Vector3(cx, 0, cz), clerk, Vector3(2.9, 0, 4.6), Vector3(7.3, 0, 4.4), Vector3(-8.6, 0, 9.5),
		Vector3(8.0, 0, 12.0), Vector3(0, 0, 9.8), menu_xf)


static func _eat_mor_scrap(ctx: Dictionary, pos: Vector3, yaw: float, red: Color) -> void:
	var old: Transform3D = _push(ctx, pos, yaw)
	var wood: Material = Kit.mat(Color(0.42, 0.32, 0.22), 0.85)
	for px: float in [-1.5, 1.5]:
		_bx(ctx, Vector3(0.16, 4.2, 0.16), Vector3(px, 2.1, -0.1), wood)
		_coll(ctx, Vector3(0.2, 4.2, 0.2), Vector3(px, 2.1, -0.1))
	_bx(ctx, Vector3(3.6, 0.12, 0.12), Vector3(0, 2.55, -0.08), wood)
	# white board w/ cow spots
	_bx(ctx, Vector3(3.8, 1.75, 0.08), Vector3(0, 3.55, 0), Kit.mat(Color(0.97, 0.96, 0.92), 0.85))
	_bx(ctx, Vector3(3.95, 1.9, 0.05), Vector3(0, 3.55, -0.05), Kit.mat(Color(0.1, 0.1, 0.1), 0.8))
	var spot: Material = Kit.mat(Color(0.08, 0.08, 0.08), 0.85)
	for s: Vector3 in [Vector3(-1.66, 4.15, 0.2), Vector3(1.68, 2.98, 0.17), Vector3(-1.7, 2.95, 0.14), Vector3(1.72, 3.75, 0.1)]:
		_cy(ctx, s.z, 0.01, Vector3(s.x, s.y, 0.045), spot, 1.0, 9, Vector3(90, 0, 0))
	_label(ctx, "EAT MOR\nSCRAP", Vector3(-0.05, 3.62, 0.06), 2.6, 1.3, Color(0.08, 0.08, 0.08), "hand", false,
		Color(1, 1, 1, 0), 0, Vector3(0, 0, -3))
	_label(ctx, "(the robots, not the chikin)", Vector3(0.0, 2.85, 0.06), 2.3, 0.16, red, "hand", false, Color(1, 1, 1, 0), 0)
	# cow-ish plywood cutout peeking over the top-right, holding a paintbrush
	var cw: Material = Kit.mat(Color(0.97, 0.96, 0.93), 0.8)
	var ck: Material = Kit.mat(Color(0.1, 0.1, 0.1), 0.8)
	_bx(ctx, Vector3(0.9, 0.8, 0.06), Vector3(1.2, 4.75, 0.08), cw, Vector3(0, 0, -8))
	_bx(ctx, Vector3(0.62, 0.3, 0.07), Vector3(1.22, 4.47, 0.09), Kit.mat(Color(0.95, 0.68, 0.7), 0.7), Vector3(0, 0, -8))
	for ex: float in [-0.2, 0.2]:
		_sp(ctx, 0.07, Vector3(1.2 + ex, 4.86 + ex * -0.14, 0.13), ck, Vector3(1, 1, 0.4), 6)
		_bx(ctx, Vector3(0.3, 0.14, 0.05), Vector3(1.2 + ex * 2.6, 5.08 + ex * -0.35, 0.06), ck, Vector3(0, 0, ex * 80.0))
		_cy(ctx, 0.04, 0.22, Vector3(1.2 + ex * 1.6, 5.25 + ex * -0.25, 0.07), Kit.mat(Color(0.9, 0.85, 0.7), 0.6), 0.3, 6, Vector3(0, 0, -ex * 60.0))
	_sp(ctx, 0.13, Vector3(0.9, 4.95, 0.12), ck, Vector3(1.2, 1.0, 0.3), 8)
	# paint brush + drip
	_bx(ctx, Vector3(0.05, 0.6, 0.05), Vector3(1.85, 4.35, 0.14), wood, Vector3(0, 0, 35))
	_bx(ctx, Vector3(0.1, 0.14, 0.06), Vector3(1.66, 4.1, 0.14), ck, Vector3(0, 0, 35))
	ctx["frame"] = old


# =================================================================== shared layout helpers
## Freestanding menu board left of the counter, angled toward the patio (same spot for every brand).
static func _std_menu(ctx: Dictionary, title: String, lines: Array, frame_col: Color, board_col: Color, title_col: Color,
		text_col: Color, title_font: String = "black", line_font: String = "") -> Transform3D:
	return _menu(ctx, title, lines, Vector3(-8.0, 2.05, 3.5), 2.3, 2.3, frame_col, board_col, title_col, text_col,
		title_font, line_font, true, 18.0)


## Standard non-crossing string-light layout: facade corners -> same-side poles, plus a front pole-to-pole run.
static func _std_strings(ctx: Dictionary, col: Color, light_pos: Vector3 = Vector3(0, 3.0, 7.5), energy: float = 0.8) -> void:
	_pole(ctx, Vector3(9.4, 0, 12.5), 4.8)
	_pole(ctx, Vector3(-9.4, 0, 12.5), 4.8)
	_string_lights(ctx, [[Vector3(-6.6, 3.5, 0.4), Vector3(-9.4, 4.7, 12.5)], [Vector3(6.6, 3.5, 0.4), Vector3(9.4, 4.7, 12.5)],
		[Vector3(-9.4, 4.7, 12.5), Vector3(9.4, 4.7, 12.5)]], col, light_pos, energy)


# =================================================================== STARBUCKS
static func _build_starbucks(ctx: Dictionary, anchors: Dictionary) -> void:
	var green: Color = _col_lum(ctx, "primary", "#00704A", 0.0, 0.45)
	var cream: Color = _col_lum(ctx, "secondary", "#F2E8D5", 0.6, 1.0)
	var dark: Color = _col_lum(ctx, "accent", "#1E3932", 0.0, 0.3)
	var neon_c: Color = _col(ctx, "neon", "#7CFFB2")
	var sid: String = str(_dict(ctx.get("stop", {})).get("id", ""))
	var msee: bool = sid.contains("msee")
	var wood: Color = Color(0.42, 0.28, 0.17)
	_patio(ctx, Color(0.58, 0.56, 0.52), dark)
	_door_frame(ctx, dark, cream)
	_window(ctx, Vector3(-4.1, 1.62, 0.07), Vector2(3.6, 2.1), Color(0.12, 0.14, 0.13), Color(1.0, 0.8, 0.55), 1.1)
	_window(ctx, Vector3(4.1, 1.62, 0.07), Vector2(3.6, 2.1), Color(0.12, 0.14, 0.13), Color(1.0, 0.8, 0.55), 1.1)
	var awn: String = _awning_kind(ctx, "solid")
	_awning(ctx, -6.1, -1.9, 3.2, 1.2, 0.45, green, cream, awn)
	_awning(ctx, 1.9, 6.1, 3.2, 1.2, 0.45, green, cream, awn)
	# title board: dark green slab + cream wordmark, big abstract circle emblem overlapping its left end
	_panel(ctx, Vector3(0.75, TITLE_Y, 0.32), 8.4, TITLE_H - 0.3, dark, cream, 0.2, false, 0.08)
	_label(ctx, _title(ctx, "Starbucks").to_upper(), Vector3(1.05, TITLE_Y + 0.22, 0.44), 7.2, 1.15, cream, "sans", true,
		Color(0, 0, 0, 0.4), 4)
	_label(ctx, _subtitle(ctx, "Purdue Memorial Union").to_upper(), Vector3(1.05, TITLE_Y - 0.66, 0.44), 6.6, 0.3,
		cream.darkened(0.1), "sans", true, Color(0, 0, 0, 0.3), 3)
	_emblem(ctx, Vector3(-4.35, TITLE_Y, 0.36), 1.25, green, cream, dark)
	_blade_disc(ctx, 7.2, 4.3, 0.8, green, cream, dark)
	_open_sign(ctx, neon_c, "sans")
	# counter (left) w/ espresso machine
	var cx: float = -4.6
	var cz: float = 3.4
	var clerk: Vector3 = _service_counter(ctx, cx, cz, 3.4, dark, wood.lightened(0.15), cream, "ORDER  ·  PICK UP", green, cream, "sans", green.darkened(0.2))
	var chrome: Material = Kit.mat(Color(0.8, 0.82, 0.84), 0.2, 0.9)
	_bx(ctx, Vector3(0.8, 0.5, 0.5), Vector3(cx - 0.7, 1.3, cz - 0.05), chrome)
	_bx(ctx, Vector3(0.82, 0.08, 0.52), Vector3(cx - 0.7, 1.58, cz - 0.05), Kit.mat(Color(0.1, 0.1, 0.1), 0.4, 0.6))
	for k in 2:
		_cy(ctx, 0.04, 0.12, Vector3(cx - 0.9 + float(k) * 0.4, 1.0 + 0.12, cz + 0.22), Kit.mat(Color(0.12, 0.12, 0.12), 0.4, 0.6), 1.0, 8)
	for k in 5:
		_cy(ctx, 0.05, 0.15, Vector3(cx + 0.2 + float(k) * 0.16, 1.13, cz + 0.12), Kit.mat(cream.lightened(0.3), 0.6), 1.25, 10)
		_cy(ctx, 0.056, 0.035, Vector3(cx + 0.2 + float(k) * 0.16, 1.12, cz + 0.12), Kit.mat(Color(0.5, 0.35, 0.22), 0.8), 1.0, 10)
	_cy(ctx, 0.12, 0.25, Vector3(cx + 1.3, 1.17, cz), Kit.mat(Color(0.82, 0.82, 0.8), 0.3, 0.6), 1.0, 10)
	# signature 1: chalkboard of misspelled names (sidewalk A-frame by the aisle)
	var names: Array = ["MRAUD - venti oil change", "JAYSUN - triple-shot", "BOYLER MAKUR", "KATELYNNNE?",
		"PURDOO PEET", "R0B0T (we see you)"]
	if msee:
		names = ["MERAD - grad-school roast", "ENJINEER #4", "KIRCHOFF - iced", "OHMS-lee", "TA? T.A.? TAY", "R0B0T (no.)"]
	_chalk_aframe(ctx, Vector3(-2.6, 0, 5.8), -12.0, "FRESH OFF THE BAR:", names, green)
	# signature 2: laptop study bar along the right window
	_study_bar(ctx, Vector3(4.6, 0, 2.6), 5.0, wood, dark, green)
	# patio
	_table(ctx, Vector3(3.4, 0, 9.0), cream, dark, 4, green, cream)
	_table(ctx, Vector3(6.9, 0, 9.2), cream, dark, 4, green, cream)
	_table(ctx, Vector3(-4.2, 0, 9.0), cream, dark, 4, green, cream)
	_table(ctx, Vector3(-7.0, 0, 7.0), wood, dark, 2)
	_planter(ctx, Vector3(-8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), dark, Color(0.95, 0.9, 0.7))
	_planter(ctx, Vector3(8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), dark, Color(0.95, 0.9, 0.7))
	_planter(ctx, Vector3(-2.4, 0, 0.75), Vector3(0.8, 0.55, 0.6), dark, Color(0.95, 0.9, 0.7))
	_std_strings(ctx, Color(1.0, 0.82, 0.55), Vector3(0, 3.0, 7.0), 0.8)
	_apocalypse(ctx, -5.6, [Vector3(8.5, 0, 6.0), Vector3(2.6, 0, 12.0), Vector3(-8.8, 0, 10.4)])
	var lines: Array = _menu_lines(ctx, ["Caffeine Overclock ..... 300 BB", "Cold Brew Coolant ..... 200 BB",
		"Pumpkin Spice Grenade ..... 450 BB", "Venti Med-Kit ..... 250 BB", "Oat-Milk Armor ..... 350 BB"])
	var menu_xf: Transform3D = _std_menu(ctx, "MENU", lines, wood, Color(0.1, 0.12, 0.11), cream, cream, "sans", "")
	_set_anchors(anchors, Vector3(cx, 0, cz), clerk, Vector3(1.8, 0, 6.0), Vector3(8.2, 0, 5.6), Vector3(-8.6, 0, 9.6),
		Vector3(8.2, 0, 12.0), Vector3(0, 0, 9.6), menu_xf)


## Abstract round café emblem (rings + star + waves). Original, no mermaid. Faces +Z.
static func _emblem(ctx: Dictionary, c: Vector3, r: float, green: Color, cream: Color, dark: Color) -> void:
	var rot := Vector3(90, 0, 0)
	_cy(ctx, r + 0.06, 0.14, c + Vector3(0, 0, -0.04), Kit.mat(dark, 0.4, 0.3), 1.0, 28, rot)
	_cy(ctx, r, 0.16, c, Kit.mat(green, 0.4, 0.1), 1.0, 28, rot)
	_cy(ctx, r * 0.8, 0.165, c + Vector3(0, 0, 0.005), Kit.mat(cream, 0.5), 1.0, 28, rot)
	_cy(ctx, r * 0.72, 0.17, c + Vector3(0, 0, 0.008), Kit.mat(green, 0.4, 0.1), 1.0, 28, rot)
	var cm: Material = Kit.mat(cream, 0.5, 0.0, 0.3)
	# five-point star from rotated slats
	for k in 5:
		_bx(ctx, Vector3(0.07 * r / 0.75, r * 0.42, 0.02), c + Vector3(0, r * 0.22, 0.095), cm, Vector3(0, 0, float(k) * 72.0))
	_sp(ctx, r * 0.08, c + Vector3(0, r * 0.22, 0.095), cm, Vector3(1, 1, 0.2), 8)
	# two waves
	for row in 2:
		for k in 5:
			var x: float = -r * 0.42 + float(k) * r * 0.21
			var y: float = -r * 0.22 - float(row) * r * 0.16 + (0.04 if k % 2 == 0 else -0.04) * r
			_bx(ctx, Vector3(r * 0.22, 0.05 * r, 0.02), c + Vector3(x, y, 0.095), cm, Vector3(0, 0, 22.0 if k % 2 == 0 else -22.0))
	# cream dots in the ring
	for k in 12:
		var a: float = TAU * float(k) / 12.0
		_sp(ctx, 0.035 * maxf(1.0, r), c + Vector3(cos(a) * r * 0.9, sin(a) * r * 0.9, 0.08), cm, Vector3(1, 1, 0.3), 6)


## Projecting double-sided disc sign: two emblems back to back (each pushed outward so neither hides the other).
static func _blade_disc(ctx: Dictionary, x: float, y: float, r: float, green: Color, cream: Color, dark: Color) -> void:
	var metal: Material = Kit.mat(Color(0.12, 0.12, 0.13), 0.4, 0.8)
	_bx(ctx, Vector3(0.06, 0.06, r * 2.0 + 0.7), Vector3(x, y + r + 0.2, (r * 2.0 + 0.7) * 0.5), metal)
	_bx(ctx, Vector3(0.08, 0.36, 0.1), Vector3(x, y + r + 0.2, 0.05), metal)
	for hz: float in [0.45 + r * 0.45, 0.45 + r * 1.55]:
		_bx(ctx, Vector3(0.025, 0.2, 0.025), Vector3(x, y + r + 0.08, hz), metal)
	for yaw: float in [90.0, -90.0]:
		var old: Transform3D = _push(ctx, Vector3(x, 0, 0.45 + r), yaw)
		_emblem(ctx, Vector3(0, y, 0.12), r, green, cream, dark)
		ctx["frame"] = old


static func _chalk_aframe(ctx: Dictionary, pos: Vector3, yaw: float, title: String, lines: Array, accent: Color) -> void:
	var old: Transform3D = _push(ctx, pos, yaw)
	var wood: Material = Kit.mat(Color(0.38, 0.25, 0.15), 0.8)
	var slate: Material = Kit.mat(Color(0.09, 0.1, 0.1), 0.95)
	_bx(ctx, Vector3(1.4, 1.95, 0.06), Vector3(0, 1.0, 0.3), wood, Vector3(-10, 0, 0))
	_bx(ctx, Vector3(1.4, 1.95, 0.06), Vector3(0, 1.0, -0.3), wood, Vector3(10, 0, 0))
	_bx(ctx, Vector3(1.26, 1.78, 0.02), Vector3(0, 1.02, 0.34), slate, Vector3(-10, 0, 0))
	var sub: Transform3D = _push(ctx, Vector3(0, 1.02, 0.34), 0.0)
	ctx["frame"] = (ctx["frame"] as Transform3D) * Transform3D(_rot(Vector3(-10, 0, 0)), Vector3.ZERO)
	_label(ctx, title, Vector3(0, 0.7, 0.015), 1.16, 0.2, accent.lightened(0.55), "hand", false, Color(1, 1, 1, 0), 0)
	_bx(ctx, Vector3(1.0, 0.015, 0.004), Vector3(0, 0.57, 0.013), Kit.mat(Color(0.85, 0.85, 0.8), 0.9))
	for i in lines.size():
		_label(ctx, str(lines[i]), Vector3(0, 0.42 - float(i) * 0.22, 0.015), 1.14, 0.16, Color(0.95, 0.95, 0.9), "hand",
			false, Color(1, 1, 1, 0), 0)
	ctx["frame"] = sub
	_coll(ctx, Vector3(1.4, 1.9, 0.8), Vector3(0, 0.95, 0))
	ctx["frame"] = old


static func _study_bar(ctx: Dictionary, c: Vector3, w: float, wood: Color, dark: Color, green: Color) -> void:
	var tm: Material = Kit.mat(wood.lightened(0.1), 0.35, 0.1)
	var metal: Material = Kit.mat(Color(0.15, 0.15, 0.16), 0.4, 0.8)
	_bx(ctx, Vector3(w, 0.06, 0.6), c + Vector3(0, 1.05, 0), tm)
	for sx: float in [-w * 0.45, 0.0, w * 0.45]:
		_bx(ctx, Vector3(0.08, 1.03, 0.08), c + Vector3(sx, 0.515, -0.1), metal)
	_bx(ctx, Vector3(w, 0.04, 0.04), c + Vector3(0, 0.3, 0.15), metal)
	_coll(ctx, Vector3(w, 1.08, 0.6), c + Vector3(0, 0.54, 0))
	var screen: Material = Kit.mat(Color(0.6, 0.8, 1.0), 0.3, 0.0, 2.2)
	var shell: Material = Kit.mat(Color(0.72, 0.73, 0.75), 0.3, 0.8)
	var n: int = 5
	for i in n:
		var x: float = -w * 0.5 + w * (float(i) + 0.5) / float(n)
		# stool on the patio side
		_cy(ctx, 0.2, 0.06, c + Vector3(x, 0.76, 0.62), Kit.mat(dark, 0.6), 1.0, 12)
		_cy(ctx, 0.03, 0.74, c + Vector3(x, 0.37, 0.62), metal, 1.0, 6)
		_cy(ctx, 0.18, 0.03, c + Vector3(x, 0.015, 0.62), metal, 1.0, 10)
		if i == 2:
			continue
		# open laptop, screen faces the stool (+Z)
		_bx(ctx, Vector3(0.38, 0.02, 0.26), c + Vector3(x, 1.09, 0.06), shell)
		_bx(ctx, Vector3(0.38, 0.25, 0.015), c + Vector3(x, 1.22, -0.08), shell, Vector3(-12, 0, 0))
		_bx(ctx, Vector3(0.34, 0.21, 0.005), c + Vector3(x, 1.22, -0.07), screen, Vector3(-12, 0, 0))
		_cy(ctx, 0.04, 0.12, c + Vector3(x + 0.27, 1.14, 0.12), Kit.mat(Color(0.97, 0.95, 0.9), 0.6), 1.2, 8)
		_cy(ctx, 0.043, 0.035, c + Vector3(x + 0.27, 1.14, 0.12), Kit.mat(green, 0.6), 1.0, 8)
	# power strip & tangle + the sign
	_bx(ctx, Vector3(0.5, 0.04, 0.08), c + Vector3(0.0, 1.1, -0.2), Kit.mat(Color(0.9, 0.9, 0.9), 0.5))
	_bx(ctx, Vector3(1.1, 0.5, 0.03), c + Vector3(0, 1.4, -0.24), Kit.mat(Color(0.95, 0.92, 0.84), 0.7))
	_label(ctx, "OUTLETS: 0 OF 12 FREE\nstudy hard, robots hate it", c + Vector3(0, 1.4, -0.22), 1.0, 0.4, Color(0.1, 0.25, 0.18),
		"hand", false, Color(1, 1, 1, 0), 0)


# =================================================================== PANERA
static func _build_panera(ctx: Dictionary, anchors: Dictionary) -> void:
	var olive: Color = _col_lum(ctx, "primary", "#5B6B2E", 0.0, 0.5)
	var cream: Color = _col_lum(ctx, "secondary", "#F3EBD9", 0.6, 1.0)
	var brown: Color = _col_lum(ctx, "accent", "#7A4B2A", 0.0, 0.45)
	var neon_c: Color = _col(ctx, "neon", "#FFB347")
	var crust: Color = Color(0.78, 0.52, 0.24)
	_patio(ctx, Color(0.64, 0.6, 0.53), olive.darkened(0.3))
	_door_frame(ctx, olive, cream)
	_window(ctx, Vector3(-4.1, 1.62, 0.07), Vector2(3.6, 2.1), brown.darkened(0.3), Color(1.0, 0.78, 0.5), 1.1)
	_window(ctx, Vector3(4.1, 1.62, 0.07), Vector2(3.6, 2.1), brown.darkened(0.3), Color(1.0, 0.78, 0.5), 1.1)
	var awn: String = _awning_kind(ctx, "stripes")
	_awning(ctx, -6.1, -1.9, 3.2, 1.3, 0.5, olive, cream, awn, 0.6)
	_awning(ctx, 1.9, 6.1, 3.2, 1.3, 0.5, olive, cream, awn, 0.6)
	# title board: olive slab, loaf emblem in its left bay, warm serif wordmark to the right
	_panel(ctx, Vector3(0.4, TITLE_Y, 0.32), 9.6, TITLE_H - 0.2, olive, cream, 0.2, false, 0.09)
	_label(ctx, _nice_case(_title(ctx, "Panera Bread")), Vector3(1.35, TITLE_Y + 0.2, 0.44), 6.6, 1.2, cream, "serif", true,
		Color(0, 0, 0, 0.35), 4)
	_label(ctx, _subtitle(ctx, "Meredith South").to_upper(), Vector3(1.35, TITLE_Y - 0.68, 0.44), 6.0, 0.3, cream.darkened(0.08),
		"serif_light", true, Color(0, 0, 0, 0.3), 3)
	var e := Vector3(-2.95, TITLE_Y, 0.36)
	_cy(ctx, 0.88, 0.12, e, Kit.mat(cream, 0.5), 1.0, 24, Vector3(90, 0, 0))
	_cy(ctx, 0.78, 0.125, e + Vector3(0, 0, 0.003), Kit.mat(olive.lightened(0.15), 0.5), 1.0, 24, Vector3(90, 0, 0))
	_sp(ctx, 1.0, e + Vector3(0, -0.04, 0.1), Kit.mat(crust, 0.6), Vector3(0.6, 0.38, 0.16), 14)
	for k in 3:
		_bx(ctx, Vector3(0.06, 0.28, 0.02), e + Vector3(-0.26 + float(k) * 0.26, 0.0, 0.26), Kit.mat(cream.darkened(0.1), 0.6), Vector3(0, 0, 35))
	_open_sign(ctx, neon_c, "serif")
	var cx: float = -4.6
	var cz: float = 3.4
	var clerk: Vector3 = _service_counter(ctx, cx, cz, 3.4, brown, cream, olive, "FRESH · BAKED · DAILY", olive, cream, "serif", olive.darkened(0.15))
	for k in 4:
		_sp(ctx, 1.0, Vector3(cx - 1.1 + float(k) * 0.42, 1.13, cz + 0.1), Kit.mat(crust, 0.6), Vector3(0.17, 0.09, 0.11), 10)
	_bx(ctx, Vector3(1.1, 0.5, 0.5), Vector3(cx + 0.9, 1.3, cz - 0.05), Kit.glass_mat(Color(0.8, 0.9, 1.0, 0.25)))
	for k in 3:
		_sp(ctx, 0.11, Vector3(cx + 0.6 + float(k) * 0.3, 1.15, cz - 0.05), Kit.mat(Color(0.9, 0.7, 0.4), 0.6), Vector3(1, 0.6, 1), 8)
	# signature 1: bread basket market display (right)
	_bread_display(ctx, Vector3(4.3, 0, 2.5), crust, olive, cream, brown)
	# signature 2: fireplace lounge on the left patio edge, hearth facing the patio (+X) — 3rd light
	_fireplace_lounge(ctx, Vector3(-8.2, 0, 9.0), 90.0, olive, cream, brown)
	_table(ctx, Vector3(7.6, 0, 9.0), cream, olive, 4, olive, cream, true)
	_table(ctx, Vector3(4.2, 0, 11.2), cream, olive, 4, olive, cream, true)
	_table(ctx, Vector3(3.4, 0, 7.4), cream, olive, 2, Color(0, 0, 0, 0), Color(0, 0, 0, 0), true)
	_planter(ctx, Vector3(-8.6, 0, 1.0), Vector3(1.6, 0.6, 0.7), brown, Color(1.0, 0.85, 0.3))
	_planter(ctx, Vector3(8.6, 0, 1.0), Vector3(1.6, 0.6, 0.7), brown, Color(1.0, 0.85, 0.3))
	_planter(ctx, Vector3(-2.4, 0, 0.75), Vector3(0.8, 0.6, 0.6), brown, Color(1.0, 0.85, 0.3))
	_std_strings(ctx, Color(1.0, 0.8, 0.5), Vector3(3.0, 3.0, 7.5), 0.75)
	_apocalypse(ctx, 5.8, [Vector3(-1.9, 0, 12.4), Vector3(8.6, 0, 6.0), Vector3(-5.2, 0, 6.2)])
	var menu_xf: Transform3D = _std_menu(ctx, "TODAY'S BAKE", _menu_lines(ctx, ["Sourdough Shield ..... 300 BB",
		"Broccoli Cheddar Bowl ..... 250 BB", "Baguette Bat ..... 600 BB", "Bear Claw Gauntlet ..... 450 BB", "Free Refill Med-Kit ..... 200 BB"]),
		brown, Color(0.12, 0.13, 0.1), cream, cream, "serif", "")
	_set_anchors(anchors, Vector3(cx, 0, cz), clerk, Vector3(1.6, 0, 5.4), Vector3(8.0, 0, 5.2), Vector3(-2.6, 0, 11.0),
		Vector3(8.4, 0, 12.0), Vector3(0, 0, 9.8), menu_xf)


static func _bread_display(ctx: Dictionary, c: Vector3, crust: Color, olive: Color, cream: Color, brown: Color) -> void:
	var wood: Material = Kit.mat(brown.lightened(0.1), 0.75)
	var wicker: Material = Kit.mat(Color(0.62, 0.45, 0.24), 0.95)
	var cm: Material = Kit.mat(crust, 0.6)
	var dark_crust: Material = Kit.mat(crust.darkened(0.25), 0.6)
	# tiered stand: 3 steps
	for t in 3:
		var y: float = 0.55 + float(t) * 0.38
		var z: float = 0.35 - float(t) * 0.32
		_bx(ctx, Vector3(3.0, 0.06, 0.42), c + Vector3(0, y, z), wood)
		for k in 4:
			var x: float = -1.1 + float(k) * 0.73
			_cy(ctx, 0.3, 0.16, c + Vector3(x, y + 0.11, z), wicker, 1.15, 10)
			if (k + t) % 2 == 0:
				for b in 3:
					_sp(ctx, 1.0, c + Vector3(x - 0.13 + float(b) * 0.13, y + 0.24, z + (b % 2) * 0.05), cm if b != 1 else dark_crust, Vector3(0.1, 0.08, 0.08), 8)
			else:
				for b in 2:
					_cy(ctx, 0.04, 0.55, c + Vector3(x - 0.08 + float(b) * 0.16, y + 0.32, z - 0.05), cm, 0.8, 8, Vector3(0, 0, 18 - b * 36))
	_bx(ctx, Vector3(3.1, 0.55, 0.9), c + Vector3(0, 0.275, 0.1), wood)
	_coll(ctx, Vector3(3.1, 1.6, 1.1), c + Vector3(0, 0.8, 0.05))
	# little canopy with sign
	for sx: float in [-1.55, 1.55]:
		_bx(ctx, Vector3(0.07, 2.3, 0.07), c + Vector3(sx, 1.15, 0.5), wood)
	_bx(ctx, Vector3(3.3, 0.06, 1.2), c + Vector3(0, 2.33, 0.05), Kit.mat(olive, 0.8), Vector3(-10, 0, 0))
	_bx(ctx, Vector3(2.8, 0.44, 0.04), c + Vector3(0, 2.05, 0.56), Kit.mat(cream, 0.7))
	_label(ctx, "BAKED BEFORE THE APOCALYPSE", c + Vector3(0, 2.1, 0.585), 2.6, 0.2, olive.darkened(0.3), "serif", false, Color(1, 1, 1, 0), 0)
	_label(ctx, "(this morning, actually)", c + Vector3(0, 1.93, 0.585), 1.8, 0.1, brown, "hand", false, Color(1, 1, 1, 0), 0)


## Outdoor hearth + two armchairs + low table. Local frame: hearth at -Z, opening faces +Z; yaw turns the set.
static func _fireplace_lounge(ctx: Dictionary, c: Vector3, yaw: float, olive: Color, cream: Color, brown: Color) -> void:
	var old_f: Transform3D = _push(ctx, c, yaw)
	var brick: Material = Kit.mat(Color(0.55, 0.28, 0.2), 0.9)
	var stone: Material = Kit.mat(Color(0.62, 0.6, 0.56), 0.9)
	var soot: Material = Kit.mat(Color(0.05, 0.04, 0.04), 1.0)
	_bx(ctx, Vector3(2.0, 1.2, 0.9), Vector3(0, 0.6, -1.3), brick)
	_bx(ctx, Vector3(2.2, 0.12, 1.05), Vector3(0, 1.26, -1.28), stone)
	_bx(ctx, Vector3(1.1, 1.05, 0.7), Vector3(0, 1.84, -1.4), brick)
	_bx(ctx, Vector3(1.24, 0.1, 0.82), Vector3(0, 2.4, -1.4), stone)
	_bx(ctx, Vector3(1.2, 0.75, 0.05), Vector3(0, 0.55, -0.83), soot)
	_bx(ctx, Vector3(2.4, 0.18, 1.2), Vector3(0, 0.09, -1.1), stone)
	_coll(ctx, Vector3(2.4, 2.45, 1.2), Vector3(0, 1.22, -1.2))
	var flame_a: Material = Kit.mat(Color(1.0, 0.55, 0.12), 0.5, 0.0, 6.0)
	var flame_b: Material = Kit.mat(Color(1.0, 0.85, 0.3), 0.5, 0.0, 8.0)
	_cy(ctx, 0.07, 0.8, Vector3(0, 0.32, -0.85), Kit.mat(Color(0.3, 0.2, 0.12), 0.9), 1.0, 6, Vector3(0, 0, 90))
	for k in 3:
		_cy(ctx, 0.15 - float(k) * 0.03, 0.45 + float(k) * 0.08, Vector3(-0.25 + float(k) * 0.25, 0.6, -0.88), flame_a, 0.1, 6)
		_cy(ctx, 0.08, 0.28, Vector3(-0.25 + float(k) * 0.25, 0.55, -0.82), flame_b, 0.1, 6)
	_light(ctx, Vector3(0, 0.9, -0.2), Color(1.0, 0.55, 0.2), 1.6, 6.0)
	# rug, two armchairs, low table
	_bx(ctx, Vector3(3.2, 0.02, 2.2), Vector3(0, 0.04, 0.4), Kit.mat(Color(0.55, 0.2, 0.15), 0.95))
	_bx(ctx, Vector3(2.8, 0.022, 1.8), Vector3(0, 0.042, 0.4), Kit.mat(cream.darkened(0.1), 0.95))
	var fabric: Material = Kit.mat(olive.lightened(0.05), 0.9)
	for sx: float in [-1.0, 1.0]:
		var old: Transform3D = _push(ctx, Vector3(sx * 1.1, 0, 0.6), sx * 35.0 + 180.0)
		_bx(ctx, Vector3(0.85, 0.42, 0.8), Vector3(0, 0.25, 0), fabric)
		_bx(ctx, Vector3(0.85, 0.6, 0.18), Vector3(0, 0.7, 0.33), fabric)
		_bx(ctx, Vector3(0.16, 0.25, 0.8), Vector3(-0.38, 0.55, 0), fabric)
		_bx(ctx, Vector3(0.16, 0.25, 0.8), Vector3(0.38, 0.55, 0), fabric)
		_bx(ctx, Vector3(0.6, 0.1, 0.55), Vector3(0, 0.5, -0.05), Kit.mat(cream, 0.9))
		_coll(ctx, Vector3(0.9, 0.9, 0.85), Vector3(0, 0.45, 0))
		ctx["frame"] = old
	_cy(ctx, 0.4, 0.06, Vector3(0, 0.42, 1.1), Kit.mat(brown, 0.5), 1.0, 16)
	_cy(ctx, 0.06, 0.4, Vector3(0, 0.2, 1.1), Kit.mat(brown.darkened(0.3), 0.5), 1.0, 8)
	_cy(ctx, 0.06, 0.12, Vector3(0.1, 0.51, 1.1), Kit.mat(cream, 0.6), 1.0, 8)
	_coll(ctx, Vector3(0.8, 0.45, 0.8), Vector3(0, 0.22, 1.1))
	ctx["frame"] = old_f


# =================================================================== QDOBA
static func _build_qdoba(ctx: Dictionary, anchors: Dictionary) -> void:
	var burg: Color = _col_lum(ctx, "primary", "#7A1F2B", 0.0, 0.4)
	var orange: Color = _col_lum(ctx, "accent", "#F7A21B", 0.45, 1.0)
	var dark: Color = _col_lum(ctx, "secondary", "#2B1A12", 0.0, 0.25)
	var neon_c: Color = _col(ctx, "neon", "#FF5A1F")
	_patio(ctx, Color(0.66, 0.58, 0.5), burg.darkened(0.2))
	_door_frame(ctx, burg, orange)
	_window(ctx, Vector3(-4.1, 1.62, 0.07), Vector2(3.6, 2.1), dark, Color(1.0, 0.75, 0.45), 1.1)
	_window(ctx, Vector3(4.1, 1.62, 0.07), Vector2(3.6, 2.1), dark, Color(1.0, 0.75, 0.45), 1.1)
	var awn: String = _awning_kind(ctx, "stripes")
	_awning(ctx, -6.1, -1.9, 3.2, 1.3, 0.5, burg, orange, awn, 0.42)
	_awning(ctx, 1.9, 6.1, 3.2, 1.3, 0.5, burg, orange, awn, 0.42)
	_panel(ctx, Vector3(-1.3, TITLE_Y, 0.32), 7.6, TITLE_H, burg, orange, 0.22, false, 0.12)
	_label(ctx, _title(ctx, "QDOBA").to_upper(), Vector3(-1.3, TITLE_Y + 0.22, 0.45), 6.6, 1.45, Color(1, 0.97, 0.92), "black", true,
		orange.darkened(0.3), 10)
	_label(ctx, _subtitle(ctx, "Meredith South").to_upper(), Vector3(-1.3, TITLE_Y - 0.78, 0.45), 6.4, 0.34, orange, "cond", true,
		Color(0, 0, 0, 0.4), 3)
	# signature 1: big chili-pepper neon on the facade (light)
	_chili_neon(ctx, Vector3(5.3, TITLE_Y, 0.34), neon_c, 1.3)
	_open_sign(ctx, orange, "sans")
	var cx: float = -4.6
	var cz: float = 3.4
	var clerk: Vector3 = _service_counter(ctx, cx, cz, 3.4, burg, Color(0.75, 0.76, 0.78), orange, "BUILD YOUR BURRITO", orange, burg, "black", burg)
	_bx(ctx, Vector3(3.0, 0.03, 0.5), Vector3(cx, 1.4, cz), Kit.glass_mat(Color(0.8, 0.9, 1.0, 0.3)), Vector3(-25, 0, 0))
	var fills: Array = [Color(0.85, 0.65, 0.35), Color(0.35, 0.2, 0.12), Color(0.9, 0.9, 0.85), Color(0.4, 0.6, 0.2), Color(0.8, 0.2, 0.12), Color(0.95, 0.8, 0.3)]
	for k in 6:
		_bx(ctx, Vector3(0.42, 0.06, 0.3), Vector3(cx - 1.25 + float(k) * 0.5, 1.07, cz + 0.05), Kit.mat(fills[k], 0.7))
	# signature 2: salsa bar (right) under a sneeze guard
	_salsa_bar(ctx, Vector3(4.2, 0, 2.6), burg, orange)
	# papel picado over the patio + string lights along the front
	_pole(ctx, Vector3(9.4, 0, 12.5), 4.8)
	_pole(ctx, Vector3(-9.4, 0, 12.5), 4.8)
	_papel_picado(ctx, [[Vector3(-6.6, 3.7, 0.4), Vector3(-9.4, 4.7, 12.5)], [Vector3(6.6, 3.7, 0.4), Vector3(9.4, 4.7, 12.5)], [Vector3(-9.4, 4.75, 12.5), Vector3(9.4, 4.75, 12.5)]])
	_string_lights(ctx, [[Vector3(-9.4, 4.5, 12.5), Vector3(9.4, 4.5, 12.5)]], Color(1.0, 0.75, 0.45), Vector3(0, 3.0, 8.5), 0.8)
	_table(ctx, Vector3(3.4, 0, 8.6), orange, burg, 4, orange, burg)
	_table(ctx, Vector3(7.0, 0, 8.8), orange, burg, 4, burg, orange)
	_table(ctx, Vector3(-4.2, 0, 8.4), orange, burg, 4, orange, burg)
	_table(ctx, Vector3(-7.4, 0, 6.6), orange, burg, 2)
	_planter(ctx, Vector3(-8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), Color(0.75, 0.42, 0.25), Color(0.95, 0.3, 0.5))
	_planter(ctx, Vector3(8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), Color(0.75, 0.42, 0.25), Color(0.95, 0.3, 0.5))
	_planter(ctx, Vector3(-2.4, 0, 0.75), Vector3(0.8, 0.55, 0.6), Color(0.75, 0.42, 0.25), Color(0.95, 0.3, 0.5))
	# terracotta cactus pot
	_cy(ctx, 0.35, 0.5, Vector3(2.4, 0.25, 0.8), Kit.mat(Color(0.75, 0.38, 0.22), 0.8), 1.2, 10)
	_cy(ctx, 0.12, 1.1, Vector3(2.4, 0.95, 0.8), Kit.mat(Color(0.25, 0.5, 0.25), 0.85), 0.9, 8)
	_cy(ctx, 0.07, 0.4, Vector3(2.62, 1.1, 0.8), Kit.mat(Color(0.25, 0.5, 0.25), 0.85), 0.8, 8)
	_coll(ctx, Vector3(0.7, 1.0, 0.7), Vector3(2.4, 0.5, 0.8))
	_apocalypse(ctx, -5.6, [Vector3(8.6, 0, 5.4), Vector3(2.0, 0, 12.2), Vector3(-8.9, 0, 10.0)])
	var menu_xf: Transform3D = _std_menu(ctx, "MENU", _menu_lines(ctx, ["Burrito Bunker-Buster ..... 600 BB",
		"Queso Coolant ..... 200 BB", "Guac (yes, it's extra) ..... 150 BB", "Habanero Rounds ..... 350 BB", "3-Cheese Armor ..... 400 BB"]),
		orange, Color(0.1, 0.06, 0.06), orange, Color(1, 0.95, 0.88), "black", "")
	_set_anchors(anchors, Vector3(cx, 0, cz), clerk, Vector3(1.9, 0, 5.6), Vector3(8.0, 0, 5.2), Vector3(-8.6, 0, 9.8),
		Vector3(8.2, 0, 12.0), Vector3(0, 0, 9.6), menu_xf)


static func _chili_neon(ctx: Dictionary, c: Vector3, col: Color, s: float = 1.0) -> void:
	_bx(ctx, Vector3(2.6, 1.6, 0.06) * Vector3(s, s, 1), c + Vector3(0, 0, -0.1), Kit.mat(Color(0.05, 0.04, 0.04), 0.6))
	var body: Material = Kit.mat(col, 0.3, 0.0, 4.5)
	var hot: Material = Kit.mat(col.lightened(0.4), 0.3, 0.0, 6.0)
	var stem: Material = Kit.mat(Color(0.3, 1.0, 0.35), 0.3, 0.0, 4.0)
	var n: int = 11
	for i in n:
		var t: float = float(i) / float(n - 1)
		# a curved pepper: arc from upper-left to a hooked tip at lower-right
		var x: float = -0.85 + t * 1.75
		var y: float = 0.35 - t * t * 0.95 + sin(t * PI) * 0.25
		var r: float = lerpf(0.3, 0.06, pow(t, 1.3))
		_sp(ctx, r * s, c + Vector3(x, y, 0) * s, body, Vector3(1.15, 1, 0.35), 10)
	_sp(ctx, 0.09 * s, c + Vector3(-0.75, 0.47, 0.06) * s, hot, Vector3(1.6, 0.5, 0.3), 8)
	_cy(ctx, 0.06 * s, 0.4 * s, c + Vector3(-1.0, 0.62, 0) * s, stem, 0.7, 6, Vector3(0, 0, 50))
	_sp(ctx, 0.14 * s, c + Vector3(-0.92, 0.48, 0.02) * s, stem, Vector3(1.2, 0.7, 0.3), 8)
	_light(ctx, c + Vector3(0, 0, 0.8), col, 1.4, 6.0)


static func _salsa_bar(ctx: Dictionary, c: Vector3, burg: Color, orange: Color) -> void:
	var steel: Material = Kit.mat(Color(0.72, 0.74, 0.76), 0.25, 0.85)
	_solid(ctx, Vector3(3.2, 0.95, 0.7), c + Vector3(0, 0.475, 0), Kit.mat(burg.darkened(0.15), 0.6))
	_bx(ctx, Vector3(3.3, 0.05, 0.8), c + Vector3(0, 0.975, 0), steel)
	# tiles on the front
	for k in 8:
		_bx(ctx, Vector3(0.36, 0.36, 0.02), c + Vector3(-1.4 + float(k) * 0.4, 0.55, 0.36), Kit.mat(orange if k % 2 == 0 else Color(0.95, 0.9, 0.8), 0.5))
	var salsas: Array = [[Color(0.9, 0.15, 0.08), "HOT"], [Color(0.35, 0.65, 0.2), "VERDE"], [Color(0.95, 0.5, 0.1), "MEDIUM"],
		[Color(0.95, 0.9, 0.75), "QUESO"], [Color(0.55, 0.05, 0.05), "ROBOT\nTEARS"]]
	for k in salsas.size():
		var x: float = -1.24 + float(k) * 0.62
		_cy(ctx, 0.2, 0.12, c + Vector3(x, 1.06, 0.02), steel, 1.1, 12)
		_cy(ctx, 0.18, 0.02, c + Vector3(x, 1.12, 0.02), Kit.mat(salsas[k][0], 0.4), 1.0, 12)
		_label(ctx, salsas[k][1], c + Vector3(x, 0.88, 0.4), 0.5, 0.12, Color(1, 1, 1), "black", false, Color(0, 0, 0, 0.7), 4)
	# sneeze guard
	for sx: float in [-1.5, 1.5]:
		_bx(ctx, Vector3(0.04, 0.5, 0.04), c + Vector3(sx, 1.25, -0.2), steel)
	_bx(ctx, Vector3(3.1, 0.03, 0.55), c + Vector3(0, 1.5, 0.02), Kit.glass_mat(Color(0.8, 0.9, 1.0, 0.3)), Vector3(-15, 0, 0))
	_bx(ctx, Vector3(1.6, 0.36, 0.04), c + Vector3(0, 1.85, -0.2), Kit.mat(orange, 0.6))
	_label(ctx, "SALSA BAR", c + Vector3(0, 1.85, -0.17), 1.5, 0.28, burg, "black", false, Color(1, 1, 1, 0), 0)


static func _papel_picado(ctx: Dictionary, segs: Array) -> void:
	var cols: Array = [Color(0.95, 0.25, 0.45), Color(1.0, 0.65, 0.1), Color(0.2, 0.7, 0.85), Color(0.5, 0.85, 0.25), Color(0.75, 0.3, 0.85)]
	var mats: Array = []
	for cc: Color in cols:
		mats.append(Kit.mat(cc, 0.8))
	for s: Array in segs:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var n: int = int(a.distance_to(b) / 0.7)
		var dir: Vector3 = (b - a).normalized()
		var yaw: float = rad_to_deg(atan2(dir.x, dir.z)) + 90.0
		for i in n:
			var t: float = (float(i) + 0.5) / float(n)
			var p: Vector3 = a.lerp(b, t)
			p.y -= 0.5 * 4.0 * t * (1.0 - t) + 0.2
			_bx(ctx, Vector3(0.4, 0.36, 0.01), p, mats[i % mats.size()], Vector3(0, yaw, 0))


# =================================================================== AU BON PAIN
static func _build_aubonpain(ctx: Dictionary, anchors: Dictionary) -> void:
	var burg: Color = _col_lum(ctx, "primary", "#6E1A2B", 0.0, 0.4)
	var cream: Color = _col_lum(ctx, "secondary", "#F3E9D2", 0.6, 1.0)
	var gold: Color = Color.html("#C9A44C")
	var neon_c: Color = _col(ctx, "neon", "#FFD27A")
	_patio(ctx, Color(0.6, 0.58, 0.55), burg.darkened(0.2))
	_door_frame(ctx, burg, gold)
	_window(ctx, Vector3(-4.1, 1.62, 0.07), Vector2(3.6, 2.1), burg.darkened(0.3), Color(1.0, 0.82, 0.55), 1.1, 3)
	_window(ctx, Vector3(4.1, 1.62, 0.07), Vector2(3.6, 2.1), burg.darkened(0.3), Color(1.0, 0.82, 0.55), 1.1, 3)
	var awn: String = _awning_kind(ctx, "stripes")
	_awning(ctx, -6.1, -1.9, 3.2, 1.4, 0.55, burg, cream, awn, 0.35)
	_awning(ctx, 1.9, 6.1, 3.2, 1.4, 0.55, burg, cream, awn, 0.35)
	_panel(ctx, Vector3(0, TITLE_Y, 0.32), 9.6, TITLE_H - 0.1, burg, gold, 0.2, false, 0.12)
	# gold flourishes either side of the subtitle
	var gm: Material = Kit.mat(gold, 0.3, 0.8)
	for sx: float in [-1.0, 1.0]:
		_bx(ctx, Vector3(1.2, 0.045, 0.03), Vector3(sx * 3.75, TITLE_Y - 0.72, 0.44), gm)
		_sp(ctx, 0.08, Vector3(sx * 4.4, TITLE_Y - 0.72, 0.44), gm, Vector3(1, 1, 0.4), 8)
		_sp(ctx, 0.05, Vector3(sx * 3.1, TITLE_Y - 0.72, 0.44), gm, Vector3(1, 1, 0.4), 8)
	_label(ctx, _nice_case(_title(ctx, "Au Bon Pain")), Vector3(0, TITLE_Y + 0.22, 0.44), 8.0, 1.3, gold.lightened(0.3), "serif", true,
		Color(0.2, 0.05, 0.05, 0.6), 4)
	_label(ctx, _subtitle(ctx, "WALC · Boulangerie Café").to_upper(), Vector3(0, TITLE_Y - 0.72, 0.44), 5.0, 0.3, cream, "serif_light",
		true, Color(0, 0, 0, 0.3), 3)
	# gold lantern sconces flanking the door
	for sx: float in [-1.85, 1.85]:
		_bx(ctx, Vector3(0.06, 0.06, 0.3), Vector3(sx, 2.5, 0.15), gm)
		_bx(ctx, Vector3(0.22, 0.34, 0.22), Vector3(sx, 2.35, 0.32), Kit.mat(Color(1.0, 0.85, 0.55), 0.4, 0.0, 3.0))
		_cy(ctx, 0.17, 0.12, Vector3(sx, 2.58, 0.32), gm, 0.2, 4, Vector3(0, 45, 0))
	_open_sign(ctx, neon_c, "serif", "OUVERT · OPEN", 2.5)
	var cx: float = -4.6
	var cz: float = 3.4
	var clerk: Vector3 = _service_counter(ctx, cx, cz, 3.4, burg, Color(0.9, 0.88, 0.84), gold, "COMMANDEZ ICI", burg, gold.lightened(0.2), "serif", burg.darkened(0.1))
	var crust: Material = Kit.mat(Color(0.8, 0.55, 0.25), 0.6)
	for k in 5:
		_sp(ctx, 1.0, Vector3(cx - 1.2 + float(k) * 0.3, 1.11, cz + 0.12), crust, Vector3(0.12, 0.06, 0.07), 8, Vector3(0, 0, 0))
	# cake dome
	_cy(ctx, 0.25, 0.04, Vector3(cx + 1.0, 1.07, cz), Kit.mat(Color(0.95, 0.95, 0.95), 0.3), 1.0, 14)
	_sp(ctx, 0.22, Vector3(cx + 1.0, 1.1, cz), Kit.glass_mat(Color(0.85, 0.92, 1.0, 0.3)), Vector3(1, 1.1, 1), 12)
	_cy(ctx, 0.15, 0.12, Vector3(cx + 1.0, 1.15, cz), Kit.mat(Color(0.5, 0.25, 0.15), 0.6), 1.0, 12)
	# signature 1: baguette rack (right, in front of the window)
	_baguette_rack(ctx, Vector3(4.1, 0, 1.25), gold, burg, cream)
	# signature 2: café bistro sets (marble tops, rattan chairs)
	for p: Vector3 in [Vector3(3.0, 0, 6.2), Vector3(5.6, 0, 7.0), Vector3(8.0, 0, 6.0), Vector3(3.6, 0, 9.4), Vector3(6.6, 0, 10.0),
			Vector3(-3.4, 0, 7.6), Vector3(-6.0, 0, 8.4), Vector3(-3.6, 0, 10.6)]:
		_bistro(ctx, p, burg, gold)
	_planter(ctx, Vector3(-8.6, 0, 1.0), Vector3(1.6, 0.6, 0.7), Color(0.2, 0.22, 0.2), Color(0.95, 0.9, 0.95))
	_planter(ctx, Vector3(8.6, 0, 1.0), Vector3(1.6, 0.6, 0.7), Color(0.2, 0.22, 0.2), Color(0.95, 0.9, 0.95))
	# topiary pots flanking the door
	for sx: float in [-2.25, 2.25]:
		_cy(ctx, 0.28, 0.5, Vector3(sx, 0.25, 0.75), Kit.mat(Color(0.2, 0.22, 0.2), 0.6), 1.15, 10)
		_cy(ctx, 0.03, 0.6, Vector3(sx, 0.75, 0.75), Kit.mat(Color(0.3, 0.2, 0.12), 0.8), 1.0, 6)
		_sp(ctx, 0.35, Vector3(sx, 1.25, 0.75), Kit.mat(Color(0.2, 0.4, 0.18), 0.9), Vector3.ONE, 10)
		_coll(ctx, Vector3(0.6, 1.5, 0.6), Vector3(sx, 0.75, 0.75))
	_std_strings(ctx, Color(1.0, 0.85, 0.55), Vector3(0, 3.0, 7.5), 0.8)
	_apocalypse(ctx, -5.6, [Vector3(8.8, 0, 9.0), Vector3(2.0, 0, 12.4), Vector3(-8.6, 0, 5.8)])
	var menu_xf: Transform3D = _std_menu(ctx, "LA CARTE", _menu_lines(ctx, ["Croissant Kevlar ..... 350 BB",
		"Baguette (Structural) ..... 500 BB", "Soup du Jour Med-Kit ..... 200 BB", "Pain au Chocolat Ammo ..... 150 BB", "Espresso Overdrive ..... 300 BB"]),
		gold, Color(0.12, 0.05, 0.06), gold.lightened(0.2), cream, "serif", "serif_light")
	_set_anchors(anchors, Vector3(cx, 0, cz), clerk, Vector3(0.0, 0, 5.6), Vector3(8.4, 0, 3.4), Vector3(-8.6, 0, 10.6),
		Vector3(8.4, 0, 12.0), Vector3(0, 0, 9.8), menu_xf)


static func _baguette_rack(ctx: Dictionary, c: Vector3, gold: Color, burg: Color, cream: Color) -> void:
	var wood: Material = Kit.mat(Color(0.45, 0.3, 0.18), 0.75)
	var wicker: Material = Kit.mat(Color(0.65, 0.48, 0.26), 0.95)
	var crust: Material = Kit.mat(Color(0.82, 0.56, 0.26), 0.6)
	var crust2: Material = Kit.mat(Color(0.72, 0.46, 0.2), 0.6)
	# ladder-style rack leaning on the wall, 3 shelves with tall baskets of baguettes
	for sx: float in [-1.3, 1.3]:
		_bx(ctx, Vector3(0.08, 2.2, 0.08), c + Vector3(sx, 1.08, -0.35), wood, Vector3(-14, 0, 0))
		_bx(ctx, Vector3(0.08, 1.0, 0.08), c + Vector3(sx, 0.5, 0.35), wood)
	for t in 3:
		var y: float = 0.45 + float(t) * 0.55
		var z: float = 0.25 - float(t) * 0.18
		_bx(ctx, Vector3(2.7, 0.05, 0.4), c + Vector3(0, y, z), wood)
		for k in 3:
			var x: float = -0.9 + float(k) * 0.9
			_cy(ctx, 0.17, 0.3, c + Vector3(x, y + 0.17, z), wicker, 1.0, 10)
			for b in 4:
				var ang: float = -20.0 + float(b) * 13.0
				_cy(ctx, 0.035, 0.75, c + Vector3(x - 0.08 + float(b) * 0.05, y + 0.45, z + (b % 2) * 0.04 - 0.02), crust if b % 2 == 0 else crust2, 0.75, 6, Vector3(0, 0, ang))
	_coll(ctx, Vector3(2.8, 1.8, 0.9), c + Vector3(0, 0.9, 0))
	_bx(ctx, Vector3(1.8, 0.34, 0.03), c + Vector3(0, 0.2, 0.47), Kit.mat(Color(0.12, 0.1, 0.1), 0.9))
	_label(ctx, "BAGUETTES · STRUCTURAL GRADE", c + Vector3(0, 0.2, 0.49), 1.7, 0.16, cream, "hand", false, Color(1, 1, 1, 0), 0)


static func _bistro(ctx: Dictionary, p: Vector3, burg: Color, gold: Color) -> void:
	var metal: Material = Kit.mat(Color(0.12, 0.12, 0.13), 0.4, 0.8)
	_cy(ctx, 0.32, 0.04, p + Vector3(0, 0.74, 0), Kit.mat(Color(0.93, 0.92, 0.9), 0.15, 0.1), 1.0, 16)
	_cy(ctx, 0.03, 0.72, p + Vector3(0, 0.36, 0), metal, 1.0, 6)
	_cy(ctx, 0.2, 0.03, p + Vector3(0, 0.015, 0), metal, 1.0, 10)
	_coll(ctx, Vector3(0.62, 0.78, 0.62), p + Vector3(0, 0.39, 0))
	var rattan: Material = Kit.mat(Color(0.72, 0.55, 0.32), 0.9)
	var weave: Material = Kit.mat(burg, 0.85)
	for i in 2:
		var a: float = PI * float(i) + 0.4
		var cp := p + Vector3(cos(a) * 0.6, 0, sin(a) * 0.6)
		var yaw: float = rad_to_deg(atan2(cos(a), sin(a)))
		var old: Transform3D = _push(ctx, cp, yaw)
		_cy(ctx, 0.21, 0.05, Vector3(0, 0.46, 0), weave, 1.0, 12)
		for k in 5:
			var ba: float = PI * (0.15 + 0.7 * float(k) / 4.0)
			_cy(ctx, 0.02, 0.42, Vector3(cos(ba) * 0.2, 0.68, sin(ba) * 0.2), rattan, 1.0, 5)
		_bx(ctx, Vector3(0.44, 0.06, 0.06), Vector3(0, 0.9, 0.18), rattan)
		for lx: float in [-0.14, 0.14]:
			for lz: float in [-0.14, 0.14]:
				_cy(ctx, 0.016, 0.46, Vector3(lx, 0.23, lz), rattan, 1.0, 5)
		ctx["frame"] = old


# =================================================================== GENERIC (walkons, jerseymikes, unknown)
static func _build_generic(ctx: Dictionary, anchors: Dictionary) -> void:
	var style: String = str(ctx.get("style", ""))
	var p_def: String = "#4B2E83"
	var s_def: String = "#F1B82D"
	var a_def: String = "#FFFFFF"
	if style == "jerseymikes":
		p_def = "#0B3D91"
		s_def = "#FFFFFF"
		a_def = "#D2232A"
	var prim: Color = _col(ctx, "primary", p_def)
	var sec: Color = _col(ctx, "secondary", s_def)
	var acc: Color = _col(ctx, "accent", a_def)
	var neon_c: Color = _col(ctx, "neon", "#FF4040")
	# pick the brightest of sec/acc for text on the primary panel
	var txt_col: Color = sec if sec.get_luminance() >= acc.get_luminance() else acc
	var trim: Color = acc if txt_col == sec else sec
	_patio(ctx, Color(0.6, 0.58, 0.55), prim.darkened(0.3))
	_door_frame(ctx, prim, txt_col)
	_window(ctx, Vector3(-4.1, 1.62, 0.07), Vector2(3.6, 2.1), Color(0.15, 0.15, 0.17), Color(1.0, 0.82, 0.58), 1.0)
	_window(ctx, Vector3(4.1, 1.62, 0.07), Vector2(3.6, 2.1), Color(0.15, 0.15, 0.17), Color(1.0, 0.82, 0.58), 1.0)
	var awn: String = _awning_kind(ctx, "stripes")
	_awning(ctx, -6.1, -1.9, 3.2, 1.3, 0.5, prim, txt_col, awn)
	_awning(ctx, 1.9, 6.1, 3.2, 1.3, 0.5, prim, txt_col, awn)
	_panel(ctx, Vector3(0, TITLE_Y, 0.32), 9.6, TITLE_H, prim, txt_col, 0.2, false, 0.12)
	_bx(ctx, Vector3(9.6, 0.08, 0.03), Vector3(0, TITLE_Y - 0.42, 0.43), Kit.mat(trim, 0.5, 0.1))
	var tfont: String = "black" if style == "jerseymikes" else "cond"
	_label(ctx, _title(ctx, str(_dict(ctx.get("stop", {})).get("display_name", "Rest Stop"))), Vector3(0, TITLE_Y + 0.3, 0.44), 8.4, 1.3,
		txt_col, tfont, true, Color(0, 0, 0, 0.5), 6)
	var sub: String = _subtitle(ctx, "")
	if not sub.is_empty():
		_label(ctx, sub.to_upper(), Vector3(0, TITLE_Y - 0.75, 0.44), 7.0, 0.32, txt_col.darkened(0.05), "sans", true, Color(0, 0, 0, 0.4), 3)
	_open_sign(ctx, neon_c, "sans")
	var cx: float = -4.6
	var cz: float = 3.4
	var header: String = "ORDER HERE"
	if style == "jerseymikes":
		header = "SUBS · SLICED TO ORDER"
	elif style == "walkons":
		header = "GAME DAY GRUB"
	var clerk: Vector3 = _service_counter(ctx, cx, cz, 3.4, prim, Color(0.9, 0.9, 0.88), trim, header, txt_col, prim, "black", prim.darkened(0.2))
	if style == "jerseymikes":
		_blade(ctx, 7.0, 4.4, 1.4, 0.9, trim, txt_col, "SUBS", txt_col, "black")
		# giant sub riding the counter canopy
		var bread: Material = Kit.mat(Color(0.85, 0.62, 0.32), 0.6)
		_cy(ctx, 0.28, 2.6, Vector3(cx, 3.4, cz - 0.4), bread, 1.0, 12, Vector3(0, 0, 90))
		_cy(ctx, 0.3, 2.3, Vector3(cx, 3.32, cz - 0.38), Kit.mat(Color(0.35, 0.65, 0.25), 0.8), 1.0, 12, Vector3(0, 0, 90))
		_cy(ctx, 0.29, 2.4, Vector3(cx, 3.26, cz - 0.4), Kit.mat(Color(0.85, 0.25, 0.25), 0.8), 1.0, 12, Vector3(0, 0, 90))
		_cy(ctx, 0.27, 2.62, Vector3(cx, 3.2, cz - 0.4), bread, 1.0, 12, Vector3(0, 0, 90))
		# slicer station set-piece on the right
		var old_j: Transform3D = _push(ctx, Vector3(4.4, 0, 2.4), 0.0)
		_solid(ctx, Vector3(2.6, 0.95, 0.8), Vector3(0, 0.475, 0), Kit.mat(prim.darkened(0.2), 0.6))
		_bx(ctx, Vector3(2.7, 0.05, 0.9), Vector3(0, 0.975, 0), Kit.mat(Color(0.75, 0.76, 0.78), 0.25, 0.85))
		_cy(ctx, 0.3, 0.05, Vector3(-0.5, 1.35, 0.0), Kit.mat(Color(0.85, 0.86, 0.88), 0.2, 0.9), 1.0, 20, Vector3(90, 0, 0))
		_bx(ctx, Vector3(0.7, 0.35, 0.5), Vector3(-0.5, 1.17, -0.1), Kit.mat(Color(0.8, 0.8, 0.82), 0.3, 0.8))
		_cy(ctx, 0.12, 0.55, Vector3(-0.15, 1.15, 0.05), Kit.mat(Color(0.8, 0.35, 0.35), 0.7), 1.0, 10, Vector3(0, 0, 90))
		_bx(ctx, Vector3(1.0, 0.36, 0.04), Vector3(0.6, 1.4, -0.3), Kit.mat(txt_col, 0.6))
		_label(ctx, "SLICED TO ORDER\n(the bread. not you.)", Vector3(0.6, 1.4, -0.27), 0.92, 0.3, prim, "hand", false, Color(1, 1, 1, 0), 0)
		ctx["frame"] = old_j
	else:
		# scoreboard set-piece (sports bistro vibe / generic)
		var old: Transform3D = _push(ctx, Vector3(4.6, 0, 2.2), 0.0)
		for sx: float in [-1.1, 1.1]:
			_bx(ctx, Vector3(0.12, 2.4, 0.12), Vector3(sx, 1.2, 0), Kit.mat(Color(0.15, 0.15, 0.16), 0.4, 0.7))
		_solid(ctx, Vector3(2.8, 1.4, 0.2), Vector3(0, 2.6, 0), Kit.mat(Color(0.05, 0.05, 0.06), 0.5))
		_bx(ctx, Vector3(2.6, 1.2, 0.02), Vector3(0, 2.6, 0.11), Kit.mat(Color(0.05, 0.08, 0.12), 0.5, 0.0, 0.6))
		_label(ctx, "BOILERS  42\nBOTS        0", Vector3(0, 2.68, 0.13), 2.4, 0.8, Color(1.0, 0.8, 0.25), "black", true, Color(0.6, 0.3, 0, 0.6), 6)
		_label(ctx, "Q4 · 0:07 · HUMANS BALL", Vector3(0, 2.14, 0.13), 2.2, 0.16, Color(0.9, 0.9, 0.9), "sans", true, Color(0, 0, 0, 0), 0)
		_coll(ctx, Vector3(2.4, 2.0, 0.3), Vector3(0, 1.0, 0))
		ctx["frame"] = old
	_table(ctx, Vector3(3.4, 0, 8.8), Color(0.92, 0.92, 0.9), prim, 4, prim, txt_col)
	_table(ctx, Vector3(7.0, 0, 9.0), Color(0.92, 0.92, 0.9), prim, 4, trim, txt_col)
	_table(ctx, Vector3(-4.2, 0, 8.6), Color(0.92, 0.92, 0.9), prim, 4, prim, txt_col)
	_planter(ctx, Vector3(-8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), Color(0.3, 0.3, 0.3), trim)
	_planter(ctx, Vector3(8.6, 0, 1.0), Vector3(1.6, 0.55, 0.7), Color(0.3, 0.3, 0.3), trim)
	_std_strings(ctx, Color(1.0, 0.82, 0.55), Vector3(0, 3.0, 7.5), 0.8)
	_apocalypse(ctx, -5.6)
	var menu_xf: Transform3D = _std_menu(ctx, "MENU", _menu_lines(ctx, ["Med-Kit ..... 200 BB", "Ammo Refill ..... 150 BB"]),
		txt_col, Color(0.08, 0.08, 0.09), txt_col, Color(0.95, 0.93, 0.88), "black", "")
	_set_anchors(anchors, Vector3(cx, 0, cz), clerk, Vector3(1.9, 0, 5.6), Vector3(8.0, 0, 5.0), Vector3(-8.6, 0, 10.4),
		Vector3(8.2, 0, 12.0), Vector3(0, 0, 9.6), menu_xf)


# =================================================================== test helper
## Sample stops for local testing when data/reststops/stops.json does not (yet) list our ids.
## Gallery/data are owned by others; this is only consumed by our own scratch harness.
static func sample_stops() -> Array:
	return [
		{"id": "chickfila_frieda_parker", "kind": "brand", "display_name": "Chick-fil-A", "building": "Frieda Parker Hall",
			"closed_sundays": true, "signage": {"title": "Chick-fil-A", "subtitle": "Frieda Parker Hall", "style": "chickfila", "awning": "solid",
				"colors": {"primary": "#E51636", "secondary": "#FFFFFF", "accent": "#DD0031", "neon": "#FF2D4B"}},
			"menu_board": ["Chicken Armor ..... 250 BB", "Nugget Launcher ..... 900 BB", "Waffle-Fry Ammo ..... 150 BB", "Lemonade Shield ..... 300 BB"]},
		{"id": "starbucks_pmu", "kind": "cafe", "display_name": "Starbucks", "building": "Purdue Memorial Union",
			"signage": {"title": "Starbucks", "subtitle": "Purdue Memorial Union", "style": "starbucks", "awning": "solid",
				"colors": {"primary": "#00704A", "secondary": "#F2E8D5", "accent": "#1E3932", "neon": "#7CFFB2"}},
			"menu_board": ["Caffeine Overclock ..... 300 BB", "Cold Brew Coolant ..... 200 BB", "Venti Med-Kit ..... 250 BB"]},
		{"id": "starbucks_msee", "kind": "cafe", "display_name": "Starbucks", "building": "MSEE",
			"signage": {"title": "Starbucks", "subtitle": "MSEE Building", "style": "starbucks", "awning": "solid",
				"colors": {"primary": "#00704A", "secondary": "#F2E8D5", "accent": "#1E3932", "neon": "#7CFFB2"}},
			"menu_board": ["Caffeine Overclock ..... 300 BB", "Cold Brew Coolant ..... 200 BB", "Venti Med-Kit ..... 250 BB"]},
		{"id": "panera_meredith", "kind": "brand", "display_name": "Panera Bread", "building": "Meredith South",
			"signage": {"title": "Panera Bread", "subtitle": "Meredith South", "style": "panera", "awning": "stripes",
				"colors": {"primary": "#5B6B2E", "secondary": "#F3EBD9", "accent": "#7A4B2A", "neon": "#FFB347"}},
			"menu_board": ["Sourdough Shield ..... 300 BB", "Broccoli Cheddar Bowl ..... 250 BB", "Baguette Bat ..... 600 BB"]},
		{"id": "qdoba_meredith", "kind": "brand", "display_name": "Qdoba", "building": "Meredith South",
			"signage": {"title": "QDOBA", "subtitle": "Meredith South", "style": "qdoba", "awning": "stripes",
				"colors": {"primary": "#7A1F2B", "secondary": "#F7A21B", "accent": "#FFFFFF", "neon": "#FF5A1F"}},
			"menu_board": ["Burrito Bunker-Buster ..... 600 BB", "Queso Coolant ..... 200 BB", "Guac (yes, it's extra) ..... 150 BB"]},
		{"id": "au_bon_pain_walc", "kind": "brand", "display_name": "Au Bon Pain", "building": "WALC",
			"signage": {"title": "Au Bon Pain", "subtitle": "WALC", "style": "aubonpain", "awning": "stripes",
				"colors": {"primary": "#6E1A2B", "secondary": "#C9A44C", "accent": "#F3E9D2", "neon": "#FFD27A"}},
			"menu_board": ["Croissant Kevlar ..... 350 BB", "Baguette (Structural) ..... 500 BB", "Soup du Jour Med-Kit ..... 200 BB"]},
		{"id": "walkons_pmu", "kind": "brand", "display_name": "Walk-On's", "building": "PMU",
			"signage": {"title": "Walk-On's", "subtitle": "Sports Bistreaux", "style": "walkons",
				"colors": {"primary": "#4B2E83", "secondary": "#F1B82D", "accent": "#FFFFFF", "neon": "#FFCC33"}}},
		{"id": "jerseymikes_test", "kind": "brand", "display_name": "Jersey Mike's", "building": "Campus",
			"signage": {"title": "Jersey Mike's", "subtitle": "Subs", "style": "jerseymikes",
				"colors": {"primary": "#0B3D91", "secondary": "#D2232A", "accent": "#FFFFFF", "neon": "#FF4040"}}},
	]
