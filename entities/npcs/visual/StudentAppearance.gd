extends RefCounted
## Procedural present-day Purdue students (contract §1, life team). Static functions only.
##   random_profile(seed) -> Dictionary
##   build_student(profile) -> Node3D  (root runs StudentRig.gd; Skeleton3D + one skinned mesh + optional mount)
##   build_lod_mesh(variant, frame) -> ArrayMesh  (<= 400 tris, vertex colours, baked walk frames 0/1)
##   lod_variant_for_profile(profile) -> int
##   shared_material() -> Material  (single vertex-colour StandardMaterial3D for every student + mount)
## Feet at y=0, faces -Z. All geometry is authored at a 1.75 m baseline and scaled by height/1.75.

const RIG := preload("res://entities/npcs/visual/StudentRig.gd")

const LOD_VARIANTS := 16
## build_lod_mesh(variant, frame) frames: 0/1 walk flipbook, 2 sit_bench, 3 sit_ground, 4 lie_lawn.
const LOD_FRAMES := 5
const LOD_FRAME_WALK_A := 0
const LOD_FRAME_WALK_B := 1
const LOD_FRAME_SIT_BENCH := 2
const LOD_FRAME_SIT_GROUND := 3
const LOD_FRAME_LIE := 4
const BUILDS := ["slim", "average", "broad", "heavy"]
const BASE_H := 1.75

const C_GOLD := Color("#CFB991")
const C_OLD_GOLD := Color("#C28E0E")
const C_BLACK := Color("#1d1d1f")
const C_WHITE := Color("#ecebe6")
const C_GREY := Color("#8f9195")
const C_CHARCOAL := Color("#3d4045")
const C_NAVY := Color("#27354d")
const C_DENIM := Color("#3e5878")

const SKIN_TONES := ["#f5d5c0", "#efc6a5", "#e8b48f", "#d9a37a", "#c68a5d", "#ad7447", "#8d5a36", "#6e4429", "#553220", "#3e2418"]
const HAIR_COLORS := ["#16110e", "#16110e", "#2a1d15", "#2a1d15", "#3e2a1c", "#5a3b24", "#7b5232", "#a5784a", "#c9a565", "#e0cfa0", "#7a2f1c", "#8e8a86"]
const HAIR_DYED := ["#d4589b", "#3d6fd6", "#5fae8c", "#8e5bd0"]

const TOP_COLORS := [
	[C_GOLD, 3.0], [C_OLD_GOLD, 2.0], [C_BLACK, 4.0], [C_WHITE, 2.0], [C_GREY, 3.0], [C_CHARCOAL, 2.0],
	[C_NAVY, 2.0], [C_DENIM, 1.0], [Color("#6b1e2b"), 1.0], [Color("#2f4a35"), 1.0], [Color("#e5d9bf"), 1.0],
	[Color("#9db7d5"), 1.0], [Color("#a3262a"), 0.7], [Color("#5c4b3b"), 0.8], [Color("#b9a0c9"), 0.5],
]
const FLANNEL_COLORS := [["#8e2323", "#1e1e22"], ["#2a4a7a", "#1b1b20"], ["#2f5a3a", "#151a16"], ["#c28e0e", "#222"], ["#6d6d70", "#242428"]]
const BACKPACK_COLORS := [[C_BLACK, 5.0], [C_CHARCOAL, 2.0], [C_NAVY, 1.5], [C_GREY, 1.5], [C_OLD_GOLD, 1.0],
	[Color("#4b5236"), 1.0], [Color("#6b1e2b"), 0.8], [Color("#2b6f8f"), 0.6], [Color("#d9d2c0"), 0.6]]
const SHOE_COLORS := [[Color("#f0efea"), 4.0], [C_BLACK, 3.0], [Color("#8a8d92"), 1.2], [Color("#c9b48a"), 0.8],
	[Color("#b3312c"), 0.6], [Color("#2f57a8"), 0.6], [Color("#c28e0e"), 0.6], [Color("#6b4a32"), 0.6]]
const MOUNT_COLORS := ["#1d1d1f", "#c28e0e", "#cfb991", "#2f6db0", "#b7312c", "#e8e6df", "#3b6e4a", "#7d8186", "#22a39a", "#e57a2a"]

static var _mat: StandardMaterial3D = null
static var _lod_cache: Dictionary = {}
static var _lod_profiles: Array = []


# =============================================================================================
# Mesh buffer (vertex colours, one bone per vertex)
# =============================================================================================
class MeshBuf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var b := PackedInt32Array()
	var idx := PackedInt32Array()
	var bone := 0

	func vert(p: Vector3, nn: Vector3, col: Color) -> int:
		v.append(p)
		n.append(nn)
		c.append(col)
		b.append(bone)
		return v.size() - 1

	func tri(i0: int, i1: int, i2: int) -> void:
		var a := v[i0]
		var fn := (v[i2] - a).cross(v[i1] - a)
		if fn.length_squared() < 1e-14:
			return
		if fn.dot(n[i0] + n[i1] + n[i2]) < 0.0:
			idx.append(i0); idx.append(i2); idx.append(i1)
		else:
			idx.append(i0); idx.append(i1); idx.append(i2)

	func quad(i0: int, i1: int, i2: int, i3: int) -> void:
		tri(i0, i1, i2)
		tri(i0, i2, i3)

	func tri_count() -> int:
		return idx.size() / 3

	func box(center: Vector3, size: Vector3, col: Color, basis: Basis = Basis()) -> void:
		var h := size * 0.5
		var axes := [basis.x, basis.y, basis.z]
		var hs := [h.x, h.y, h.z]
		for ax in 3:
			for sg in [-1.0, 1.0]:
				var nrm: Vector3 = axes[ax] * sg
				var u: Vector3 = axes[(ax + 1) % 3]
				var w: Vector3 = axes[(ax + 2) % 3]
				var hu: float = hs[(ax + 1) % 3]
				var hw: float = hs[(ax + 2) % 3]
				var cc: Vector3 = center + nrm * float(hs[ax])
				var i0 := vert(cc - u * hu - w * hw, nrm, col)
				var i1 := vert(cc + u * hu - w * hw, nrm, col)
				var i2 := vert(cc + u * hu + w * hw, nrm, col)
				var i3 := vert(cc - u * hu + w * hw, nrm, col)
				quad(i0, i1, i2, i3)

	func beam(a: Vector3, bb: Vector3, w: float, th: float, col: Color, side: Vector3 = Vector3.RIGHT) -> void:
		var y := bb - a
		var ln := y.length()
		if ln < 1e-5:
			return
		y /= ln
		var x := side - y * y.dot(side)
		if x.length() < 0.05:
			x = Vector3.BACK - y * y.dot(Vector3.BACK)
		x = x.normalized()
		var z := x.cross(y).normalized()
		box((a + bb) * 0.5, Vector3(w, ln, th), col, Basis(x, y, z))

	func ellipsoid(center: Vector3, r: Vector3, col: Color, seg: int, rings: int, basis: Basis = Basis(),
			lat0: float = -PI * 0.5, lat1: float = PI * 0.5) -> void:
		var start := v.size()
		for i in rings + 1:
			var lat := lerpf(lat0, lat1, float(i) / float(rings))
			var cl := cos(lat)
			var sl := sin(lat)
			for j in seg:
				var lon := TAU * float(j) / float(seg)
				var u := Vector3(cl * cos(lon), sl, cl * sin(lon))
				var p := center + basis * (u * r)
				var nn := (basis * Vector3(u.x / r.x, u.y / r.y, u.z / r.z)).normalized()
				vert(p, nn, col)
		for i in rings:
			for j in seg:
				var j2 := (j + 1) % seg
				quad(start + i * seg + j, start + i * seg + j2, start + (i + 1) * seg + j2, start + (i + 1) * seg + j)

	## rings: Array of {c, ax, az, rx, rz, col, bone}; band i (between ring i and i+1) uses ring i colour.
	func loft(rings: Array, sides: int, sq: float = 2.0, cap0: bool = false, cap1: bool = false, plaid: Array = []) -> void:
		var e := 2.0 / sq
		var pts: Array = []
		var nrms: Array = []
		for r in rings:
			var rp := PackedVector3Array()
			var rn := PackedVector3Array()
			for j in sides:
				var th := TAU * float(j) / float(sides) + PI * 0.5
				var cx := cos(th)
				var sz := sin(th)
				var px := signf(cx) * pow(absf(cx), e)
				var pz := signf(sz) * pow(absf(sz), e)
				var ax: Vector3 = r["ax"]
				var az: Vector3 = r["az"]
				rp.append((r["c"] as Vector3) + ax * px * float(r["rx"]) + az * pz * float(r["rz"]))
				var gx := signf(px) * pow(absf(px), sq - 1.0) / float(r["rx"])
				var gz := signf(pz) * pow(absf(pz), sq - 1.0) / float(r["rz"])
				rn.append((ax * gx + az * gz).normalized())
			pts.append(rp)
			nrms.append(rn)
		for i in rings.size() - 1:
			var r0: Dictionary = rings[i]
			var r1: Dictionary = rings[i + 1]
			var col: Color = r0["col"]
			if plaid.is_empty():
				var s0 := v.size()
				for j in sides:
					bone = int(r0["bone"])
					vert(pts[i][j], nrms[i][j], col)
				var s1 := v.size()
				for j in sides:
					bone = int(r1["bone"])
					vert(pts[i + 1][j], nrms[i + 1][j], col)
				for j in sides:
					var j2 := (j + 1) % sides
					quad(s0 + j, s0 + j2, s1 + j2, s1 + j)
			else:
				for j in sides:
					var j2 := (j + 1) % sides
					var sv := (j % 3) == 0
					var sh := (i % 2) == 0
					var qc: Color = plaid[0]
					if sv and sh:
						qc = plaid[1]
					elif sv or sh:
						qc = (plaid[0] as Color).lerp(plaid[1], 0.55)
					bone = int(r0["bone"])
					var a0 := vert(pts[i][j], nrms[i][j], qc)
					var a1 := vert(pts[i][j2], nrms[i][j2], qc)
					bone = int(r1["bone"])
					var a2 := vert(pts[i + 1][j2], nrms[i + 1][j2], qc)
					var a3 := vert(pts[i + 1][j], nrms[i + 1][j], qc)
					quad(a0, a1, a2, a3)
		if cap0:
			_cap(rings[0], pts[0], true)
		if cap1:
			_cap(rings[rings.size() - 1], pts[rings.size() - 1], false)

	func _cap(r: Dictionary, rp: PackedVector3Array, bottom: bool) -> void:
		bone = int(r["bone"])
		var ax: Vector3 = r["ax"]
		var az: Vector3 = r["az"]
		var axis := az.cross(ax).normalized()
		if bottom:
			axis = -axis
		var col: Color = r["col"]
		var ci := vert(r["c"], axis, col)
		var s0 := v.size()
		for p in rp:
			vert(p, axis, col)
		for j in rp.size():
			tri(ci, s0 + j, s0 + (j + 1) % rp.size())

	## Tapered elliptical tube from a to b (rest-pose space). ra/rb = (rx, rz) radii.
	func limb(a: Vector3, bb: Vector3, ra: Vector2, rb: Vector2, col: Color, sides: int,
			cap0: bool = false, cap1: bool = false, sq: float = 2.0, bone_b: int = -1) -> void:
		var axis := bb - a
		if axis.length() < 1e-5:
			return
		axis = axis.normalized()
		var ax := Vector3.RIGHT - axis * axis.dot(Vector3.RIGHT)
		if ax.length() < 0.2:
			ax = Vector3.UP - axis * axis.dot(Vector3.UP)
		ax = ax.normalized()
		var az := axis.cross(ax).normalized()
		if az.dot(Vector3.BACK) < 0.0 and absf(axis.dot(Vector3.UP)) > 0.5:
			az = -az
		var b1 := bone if bone_b < 0 else bone_b
		loft([
			{"c": a, "ax": ax, "az": az, "rx": ra.x, "rz": ra.y, "col": col, "bone": bone},
			{"c": bb, "ax": ax, "az": az, "rx": rb.x, "rz": rb.y, "col": col, "bone": b1},
		], sides, sq, cap0, cap1)

	## Torus around the local X axis (wheels).
	func torus(center: Vector3, big_r: float, small_r: float, col: Color, seg: int, sides: int) -> void:
		var start := v.size()
		for i in seg:
			var a := TAU * float(i) / float(seg)
			var dir := Vector3(0.0, cos(a), sin(a))
			for j in sides:
				var t := TAU * float(j) / float(sides)
				var nn := dir * cos(t) + Vector3.RIGHT * sin(t)
				vert(center + dir * big_r + nn * small_r, nn, col)
		for i in seg:
			var i2 := (i + 1) % seg
			for j in sides:
				var j2 := (j + 1) % sides
				quad(start + i * sides + j, start + i * sides + j2, start + i2 * sides + j2, start + i2 * sides + j)

	func scale_all(s: float) -> void:
		for i in v.size():
			v[i] *= s

	func to_mesh(mat: Material, skinned: bool) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_COLOR] = c
		arrays[Mesh.ARRAY_INDEX] = idx
		if skinned:
			var bones := PackedInt32Array()
			var weights := PackedFloat32Array()
			bones.resize(v.size() * 4)
			weights.resize(v.size() * 4)
			for i in v.size():
				bones[i * 4] = b[i]
				weights[i * 4] = 1.0
			arrays[Mesh.ARRAY_BONES] = bones
			arrays[Mesh.ARRAY_WEIGHTS] = weights
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		m.surface_set_material(0, mat)
		return m


# =============================================================================================
# Public API
# =============================================================================================

static func shared_material() -> Material:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.resource_name = "StudentVertexColor"
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.albedo_color = Color.WHITE
		_mat.roughness = 0.8
		_mat.metallic = 0.0
		_mat.metallic_specular = 0.35
	return _mat


static func random_profile(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed) ^ 0x5eed5
	var frame := "a" if rng.randf() < 0.5 else "b"
	var p := {"seed": seed, "frame": frame}
	if frame == "a":
		p["height"] = clampf(rng.randfn(1.775, 0.075), 1.6, 1.95)
		p["shoulder_w"] = rng.randf_range(0.98, 1.1)
		p["hip_w"] = rng.randf_range(0.94, 1.0)
	else:
		p["height"] = clampf(rng.randfn(1.645, 0.07), 1.5, 1.84)
		p["shoulder_w"] = rng.randf_range(0.86, 0.95)
		p["hip_w"] = rng.randf_range(1.02, 1.1)
	p["girth"] = clampf(rng.randfn(1.0, 0.06), 0.9, 1.12)
	_apply_build(p, String(_pick_w(rng, BUILDS, [26.0, 42.0, 16.0, 16.0])), rng)
	p["skin"] = Color(SKIN_TONES[rng.randi() % SKIN_TONES.size()]).lerp(Color("#c08a64"), rng.randf_range(-0.05, 0.08))
	# hair
	var styles := ["short", "long", "ponytail", "bun", "curly", "afro", "buzz", "locs", "wavy"]
	var sw := [30.0, 8.0, 4.0, 2.0, 8.0, 3.0, 12.0, 3.0, 6.0] if frame == "a" else [6.0, 30.0, 18.0, 10.0, 9.0, 4.0, 2.0, 5.0, 10.0]
	p["hair_style"] = _pick_w(rng, styles, sw)
	var hc := Color(HAIR_COLORS[rng.randi() % HAIR_COLORS.size()])
	if rng.randf() < 0.05:
		hc = Color(HAIR_DYED[rng.randi() % HAIR_DYED.size()])
	var skin_l: float = (p["skin"] as Color).get_luminance()
	if skin_l < 0.35 and rng.randf() < 0.8:
		hc = Color(HAIR_COLORS[rng.randi() % 4])
	p["hair_color"] = hc
	# top
	var top: String = _pick_w(rng, ["hoodie", "tee", "crewneck", "puffer", "flannel", "jersey"], [34.0, 22.0, 14.0, 10.0, 10.0, 10.0])
	p["top"] = top
	var tc: Color = _pick_wc(rng, TOP_COLORS)
	if top == "jersey":
		tc = [C_GOLD, C_OLD_GOLD, C_BLACK, C_WHITE][rng.randi() % 4]
	p["top_color"] = tc.lerp(Color(0.5, 0.5, 0.5), rng.randf_range(-0.04, 0.04))
	p["top_color2"] = C_WHITE
	if top == "flannel":
		var fc: Array = FLANNEL_COLORS[rng.randi() % FLANNEL_COLORS.size()]
		p["top_color"] = Color(fc[0])
		p["top_color2"] = Color(fc[1])
		p["undershirt"] = [C_WHITE, C_BLACK, C_GREY][rng.randi() % 3]
	elif top == "jersey":
		p["top_color2"] = C_BLACK if tc in [C_GOLD, C_OLD_GOLD, C_WHITE] else C_OLD_GOLD
	var motif := "none"
	if top in ["hoodie", "crewneck", "tee", "jersey"] and rng.randf() < (0.62 if tc in [C_GOLD, C_OLD_GOLD, C_BLACK] else 0.2):
		motif = "p"
	p["motif"] = motif
	if tc == C_BLACK or tc == C_CHARCOAL or tc == C_NAVY:
		p["motif_color"] = C_OLD_GOLD if rng.randf() < 0.6 else C_GOLD
	elif tc == C_GOLD or tc == C_OLD_GOLD:
		p["motif_color"] = C_BLACK
	else:
		p["motif_color"] = [C_OLD_GOLD, C_BLACK, C_WHITE][rng.randi() % 3]
	# pants
	var pants: String = _pick_w(rng, ["jeans", "joggers", "shorts", "leggings", "chinos"],
		[40.0, 28.0, 0.0 if top == "puffer" else 17.0, 16.0 if frame == "b" else 0.0, 6.0])
	p["pants"] = pants
	match pants:
		"jeans":
			p["pants_color"] = Color(["#3b5675", "#2b3a55", "#5d7899", "#1f2124", "#46607e", "#7b93ad"][rng.randi() % 6])
		"joggers":
			p["pants_color"] = Color(["#6f7175", "#1e1e20", "#23304a", "#4b5236", "#9a9ca0", "#5a4636"][rng.randi() % 6])
		"shorts":
			p["pants_color"] = Color(["#b9a57e", "#1e1e20", "#6f7175", "#23304a", "#8a6f4d", "#3e5878"][rng.randi() % 6])
		"leggings":
			p["pants_color"] = Color(["#141416", "#141416", "#2b2d33", "#3a2f3a"][rng.randi() % 4])
		_:
			p["pants_color"] = Color(["#b9a57e", "#8c7a5b", "#4b5236", "#2b2d33"][rng.randi() % 4])
	var shoe: Color = _pick_wc(rng, SHOE_COLORS)
	p["shoe_color"] = shoe
	p["sole_color"] = Color("#f2f1ec") if rng.randf() < 0.8 or shoe == C_BLACK and rng.randf() < 0.5 else Color("#1b1b1b")
	p["sock_color"] = Color("#f2f1ec") if rng.randf() < 0.75 else Color("#1b1b1b")
	p["backpack"] = rng.randf() < 0.7
	p["backpack_color"] = _pick_wc(rng, BACKPACK_COLORS)
	p["accessory"] = _pick_w(rng, ["headphones", "beanie", "cap", "phone", "lanyard", "none"], [18.0, 12.0, 14.0, 22.0, 8.0, 26.0])
	p["accessory_color"] = [C_BLACK, C_WHITE, C_OLD_GOLD, C_GREY, C_NAVY, Color("#a3262a"), C_GOLD][rng.randi() % 7]
	p["cap_backwards"] = rng.randf() < 0.3
	p["phone_color"] = [C_BLACK, Color("#e8e2d8"), Color("#3f5f8a"), Color("#c9a7b0"), Color("#2d4f3a")][rng.randi() % 5]
	p["mount"] = _pick_w(rng, ["none", "bike", "scooter", "skateboard"], [78.0, 10.0, 8.0, 4.0])
	p["mount_color"] = Color(MOUNT_COLORS[rng.randi() % MOUNT_COLORS.size()])
	p["bike_basket"] = rng.randf() < 0.3
	p["helmet"] = p["mount"] == "bike" and rng.randf() < 0.35
	return p


## Body build: scales shoulders / hips / girth (torso + limbs) and adds a belly for "heavy".
static func _apply_build(p: Dictionary, build: String, rng: RandomNumberGenerator) -> void:
	p["build"] = build
	p["belly"] = 0.0
	match build:
		"slim":
			p["girth"] = float(p["girth"]) * 0.87
			p["shoulder_w"] = float(p["shoulder_w"]) * 0.95
			p["hip_w"] = float(p["hip_w"]) * 0.95
		"broad":
			p["shoulder_w"] = float(p["shoulder_w"]) * 1.1
			p["girth"] = float(p["girth"]) * 1.05
		"heavy":
			p["girth"] = rng.randf_range(1.2, 1.34)
			p["hip_w"] = float(p["hip_w"]) * 1.05
			p["belly"] = rng.randf_range(0.022, 0.045)


static func build_student(profile: Dictionary) -> Node3D:
	return assemble_student(profile, build_student_mesh(profile))


## Thread-safe half of build_student: array/ArrayMesh data only (no Nodes, no
## tree access, no static writes). shared_material() must already be primed on
## the main thread (CrowdRigBuilder.prime does this).
static func build_student_mesh(profile: Dictionary) -> Dictionary:
	var p := profile
	var d := _dims(p)
	var buf := MeshBuf.new()
	_build_body(buf, p, d, 1)
	buf.scale_all(float(d["s"]))
	var mesh := buf.to_mesh(_mat if _mat != null else shared_material(), true)
	mesh.custom_aabb = AABB(Vector3(-1.0, -0.3, -1.2), Vector3(2.0, 2.7, 2.4))
	return {"mesh": mesh, "d": d}


## Main-thread half of build_student: builds the node tree from build_student_mesh parts.
static func assemble_student(profile: Dictionary, parts: Dictionary) -> Node3D:
	var p := profile
	if not parts.has("mesh") or not parts.has("d"):
		parts = build_student_mesh(p)
	var d: Dictionary = parts["d"]
	var mesh: ArrayMesh = parts["mesh"]

	var root: Node3D = RIG.new()
	root.name = "Student"
	var sk := Skeleton3D.new()
	sk.name = "Skeleton"
	var J: PackedVector3Array = d["joints"]
	for i in RIG.BONE_COUNT:
		sk.add_bone(String(RIG.BONE_NAMES[i]))
	for i in RIG.BONE_COUNT:
		var par: int = RIG.BONE_PARENTS[i]
		if par >= 0:
			sk.set_bone_parent(i, par)
		sk.set_bone_rest(i, Transform3D(Basis(), J[i] - (J[par] if par >= 0 else Vector3.ZERO)))
	sk.reset_bone_poses()
	root.add_child(sk)
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = mesh
	sk.add_child(mi)
	mi.skeleton = NodePath("..")

	var mount_node: Node3D = null
	var wheels: Array = []
	var crank: Node3D = null
	var mk := String(p.get("mount", "none"))
	if mk != "none":
		var res := _build_mount(mk, p, d)
		mount_node = res[0]
		wheels = res[1]
		crank = res[2]
		root.add_child(mount_node)
	root.setup_rig(sk, d, p, mount_node, wheels, crank)
	root.set_meta("tri_count", count_tris(root))
	return root


static func build_lod_mesh(variant: int, frame: int) -> ArrayMesh:
	variant = posmod(variant, LOD_VARIANTS)
	frame = posmod(frame, LOD_FRAMES)
	var key := variant * LOD_FRAMES + frame
	if _lod_cache.has(key):
		return _lod_cache[key]
	var p: Dictionary = _lod_profile(variant)
	var d := _dims(p)
	var buf := MeshBuf.new()
	_build_body(buf, p, d, 0)
	buf.scale_all(float(d["s"]))
	# bake a pose: walk frame (stride left / stride right) or a sitting / lying pose
	var pose: Dictionary
	match frame:
		LOD_FRAME_SIT_BENCH:
			pose = RIG.pose_for(&"sit_bench", 0.0, 0.0, 0.0, d, p)
		LOD_FRAME_SIT_GROUND:
			pose = RIG.pose_for(&"sit_ground", 0.0, 0.0, 0.0, d, p)
		LOD_FRAME_LIE:
			pose = RIG.pose_for(&"lie_lawn", 0.0, 0.0, 0.0, d, p)
		_:
			pose = RIG.pose_for(&"walk", PI * 0.5 if frame == 0 else PI * 1.5, 0.0, 1.4, d, p)
	pose["phone"] = 0.0
	var g := RIG.fk(pose, d)
	var J: PackedVector3Array = d["joints"]
	for i in buf.v.size():
		var bi := buf.b[i]
		var gt: Transform3D = g[bi]
		buf.v[i] = gt * (buf.v[i] - J[bi])
		buf.n[i] = (gt.basis * buf.n[i]).normalized()
	var m := buf.to_mesh(shared_material(), false)
	_lod_cache[key] = m
	return m


static func lod_variant_for_profile(p: Dictionary) -> int:
	var best := 0
	var best_d := INF
	var tc: Color = p.get("top_color", C_GREY)
	var sc: Color = p.get("skin", Color("#c68a5d"))
	var pc: Color = p.get("pants_color", C_DENIM)
	for v in LOD_VARIANTS:
		var lp: Dictionary = _lod_profile(v)
		var dd := _cdist(tc, lp["top_color"]) * 1.0 + _cdist(sc, lp["skin"]) * 0.6 + _cdist(pc, lp["pants_color"]) * 0.35
		if bool(p.get("backpack", false)) != bool(lp["backpack"]):
			dd += 0.02
		if String(p.get("build", "average")) != String(lp["build"]):
			dd += 0.12
		if dd < best_d:
			best_d = dd
			best = v
	return best


## Total triangles of every MeshInstance3D under a node (test/budget helper).
static func count_tris(node: Node) -> int:
	var total := 0
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var m: Mesh = (node as MeshInstance3D).mesh
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			total += ix.size() / 3 if ix.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	for ch in node.get_children():
		total += count_tris(ch)
	return total


# =============================================================================================
# Internals
# =============================================================================================

static func _pick_w(rng: RandomNumberGenerator, items: Array, weights: Array) -> Variant:
	var tot := 0.0
	for w in weights:
		tot += float(w)
	var r := rng.randf() * tot
	for i in items.size():
		r -= float(weights[i])
		if r <= 0.0:
			return items[i]
	return items[items.size() - 1]


static func _pick_wc(rng: RandomNumberGenerator, pairs: Array) -> Color:
	var items := []
	var ws := []
	for pr in pairs:
		items.append(pr[0])
		ws.append(pr[1])
	return _pick_w(rng, items, ws)


static func _cdist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


static func _lod_profile(v: int) -> Dictionary:
	if _lod_profiles.size() != LOD_VARIANTS:
		_lod_profiles.clear()
		var tops := [C_BLACK, C_GOLD, C_GREY, C_WHITE, C_OLD_GOLD, C_NAVY, C_CHARCOAL, C_BLACK, Color("#6b1e2b"), C_GOLD, Color("#9db7d5"), Color("#2f4a35"),
			C_GREY, C_WHITE, Color("#5a4636"), C_NAVY]
		var top_t := ["hoodie", "hoodie", "hoodie", "tee", "crewneck", "puffer", "hoodie", "tee", "crewneck", "tee", "hoodie", "flannel",
			"tee", "hoodie", "crewneck", "hoodie"]
		var builds := ["average", "slim", "broad", "heavy", "slim", "average", "heavy", "broad", "average", "slim", "average", "heavy",
			"broad", "average", "slim", "average"]
		for i in LOD_VARIANTS:
			var lp := random_profile(91001 + i * 7919)
			var brng := RandomNumberGenerator.new()
			brng.seed = 4242 + i
			lp["girth"] = 1.0
			lp["shoulder_w"] = 1.03 if lp["frame"] == "a" else 0.91
			lp["hip_w"] = 0.97 if lp["frame"] == "a" else 1.06
			_apply_build(lp, builds[i], brng)
			lp["mount"] = "none"
			lp["skin"] = Color(SKIN_TONES[(i * 3) % SKIN_TONES.size()])
			lp["top"] = top_t[i]
			lp["top_color"] = tops[i]
			if top_t[i] == "flannel":
				lp["top_color2"] = Color("#1b1b20")
			if lp["pants"] == "leggings" and lp["frame"] == "a":
				lp["pants"] = "jeans"
			_lod_profiles.append(lp)
	return _lod_profiles[v]


static func _dims(p: Dictionary) -> Dictionary:
	var h: float = p.get("height", BASE_H)
	var s := h / BASE_H
	var sw: float = p.get("shoulder_w", 1.0)
	var hw: float = p.get("hip_w", 1.0)
	var g: float = p.get("girth", 1.0)
	var shx := 0.176 * sw * lerpf(1.0, g, 0.6)
	var hx := 0.092 * hw * lerpf(1.0, g, 0.5)
	var base := [
		Vector3(0, 0.95, 0), Vector3(0, 1.05, 0), Vector3(0, 1.25, 0), Vector3(0, 1.50, 0),
		Vector3(-shx, 1.425, 0), Vector3(-shx, 1.13, 0), Vector3(shx, 1.425, 0), Vector3(shx, 1.13, 0),
		Vector3(-hx, 0.91, 0), Vector3(-hx, 0.50, 0), Vector3(hx, 0.91, 0), Vector3(hx, 0.50, 0),
		Vector3(shx, 0.82, -0.035),
	]
	var J := PackedVector3Array()
	for bp in base:
		J.append((bp as Vector3) * s)
	return {"s": s, "height": h, "joints": J, "ankle_y": 0.08 * s, "wrist_y": 0.885 * s,
		"shx": shx, "hx": hx, "sw": sw, "hw": hw, "g": g, "leg": (0.91 - 0.08) * s}


static func _torso_rings(p: Dictionary, d: Dictionary) -> Array:
	# [y, rx, rz, zc, bone]  (baseline metres)
	var top := String(p.get("top", "tee"))
	var g: float = d["g"]
	var sw: float = d["sw"]
	var hw: float = d["hw"]
	var fb := String(p.get("frame", "a")) == "b"
	var R := [
		[0.875, 0.170, 0.122, 0.0, 0],
		[0.925, 0.168, 0.120, 0.0, 0],
		[1.04, 0.156 - (0.012 if fb else 0.0), 0.112, 0.0, 1],
		[1.17, 0.168 - (0.008 if fb else 0.0), 0.118 + (0.006 if fb else 0.0), -0.004, 2],
		[1.30, 0.178, 0.122 + (0.016 if fb else 0.0), -0.008 - (0.008 if fb else 0.0), 2],
		[1.385, 0.18, 0.112, 0.0, 2],
		[1.44, 0.168, 0.096, 0.006, 2],
		[1.472, 0.105, 0.077, 0.01, 2],
		[1.492, 0.064, 0.058, 0.012, 2],
	]
	var puff := 1.0
	if top == "puffer":
		puff = 1.13
	elif top == "hoodie":
		puff = 1.025
	elif top == "tee" or top == "jersey":
		puff = 0.985
	var belly: float = p.get("belly", 0.0)
	var out := []
	for r in R:
		var y: float = r[0]
		var wf := lerpf(hw, sw, clampf((y - 1.0) / 0.38, 0.0, 1.0))
		var k := puff if y < 1.46 else lerpf(puff, 1.0, 0.5)
		var bw := clampf(1.0 - absf(y - 1.03) / 0.24, 0.0, 1.0)
		out.append([y, float(r[1]) * g * wf * k, float(r[2]) * lerpf(1.0, g, 0.85) * k + belly * bw, float(r[3]) - belly * bw * 0.85, r[4]])
	if top == "puffer":
		out[out.size() - 1] = [1.52, 0.078, 0.07, 0.008, 2]
	return out


static func _ring_at(rings: Array, y: float) -> Array:
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		if y >= float(a[0]) and y <= float(b[0]):
			var t := (y - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
			return [lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t)]
	var l: Array = rings[0] if y < float(rings[0][0]) else rings[rings.size() - 1]
	return [l[1], l[2], l[3]]


static func _front_z(rings: Array, y: float) -> float:
	var r := _ring_at(rings, y)
	return float(r[2]) - float(r[1])


static func _back_z(rings: Array, y: float) -> float:
	var r := _ring_at(rings, y)
	return float(r[2]) + float(r[1])


static func _ring(c: Vector3, rx: float, rz: float, col: Color, bone: int) -> Dictionary:
	return {"c": c, "ax": Vector3.RIGHT, "az": Vector3.BACK, "rx": rx, "rz": rz, "col": col, "bone": bone}


## q = 1 near detail, 0 = LOD detail. Geometry in 1.75 m baseline space (scaled afterwards).
static func _build_body(buf: MeshBuf, p: Dictionary, d: Dictionary, q: int) -> void:
	var near := q >= 1
	var ls := 8 if near else 4         # limb sides
	var ts := 12 if near else 6        # torso sides
	var J: PackedVector3Array = d["joints"]
	var s: float = d["s"]
	var shx: float = d["shx"]
	var hx: float = d["hx"]
	var skin: Color = p.get("skin", Color("#c68a5d"))
	var top := String(p.get("top", "tee"))
	var tc: Color = p.get("top_color", C_GREY)
	var tc2: Color = p.get("top_color2", C_WHITE)
	var trim := tc.darkened(0.16)
	var pants := String(p.get("pants", "jeans"))
	var pc: Color = p.get("pants_color", C_DENIM)
	var hair := String(p.get("hair_style", "short"))
	var hcol: Color = p.get("hair_color", Color("#2a1d15"))
	var acc := String(p.get("accessory", "none"))
	var acol: Color = p.get("accessory_color", C_BLACK)
	var long_sleeve := top in ["hoodie", "crewneck", "puffer", "flannel"]
	var plaid: Array = [tc, tc2] if top == "flannel" and near else []
	var rings := _torso_rings(p, d)

	# ---------------- pelvis (pants) ----------------
	buf.bone = RIG.B_HIPS
	var pw: float = d["hw"] * d["g"]
	buf.loft([
		_ring(Vector3(0, 0.79, 0.006), 0.13 * pw, 0.095 * d["g"], pc, 0),
		_ring(Vector3(0, 0.86, 0.004), 0.155 * pw, 0.112 * d["g"], pc, 0),
		_ring(Vector3(0, 0.95, 0.0), 0.154 * pw, 0.108 * d["g"], pc, 0),
	], ts if near else 6, 2.3, true, false)

	# ---------------- torso (top) ----------------
	var tr := []
	var has_hem := top in ["hoodie", "crewneck", "puffer"]
	for i in rings.size():
		var r: Array = rings[i]
		var col := tc
		if i == 0 and has_hem:
			col = trim
		if top == "puffer" and i > 0 and i % 2 == 0:
			col = tc.darkened(0.1)
		tr.append(_ring(Vector3(0, r[0], r[3]), r[1], r[2], col, r[4]))
	if top == "puffer" and near:
		# quilted bulges between rings
		var tr2 := []
		for i in tr.size():
			tr2.append(tr[i])
			if i < tr.size() - 3 and i > 0:
				var a: Dictionary = tr[i]
				var b2: Dictionary = tr[i + 1]
				var mid := _ring(((a["c"] as Vector3) + (b2["c"] as Vector3)) * 0.5, (float(a["rx"]) + float(b2["rx"])) * 0.5 + 0.012,
					(float(a["rz"]) + float(b2["rz"])) * 0.5 + 0.012, a["col"], int(a["bone"]))
				tr2.append(mid)
		tr = tr2
	buf.loft(tr, ts, 2.6, false, false, plaid)
	buf.bone = RIG.B_CHEST

	var neck_top := 1.585
	# collar / neckline
	if near:
		if top == "puffer":
			buf.limb(Vector3(0, 1.49, 0.01), Vector3(0, 1.56, 0.012), Vector2(0.08, 0.072), Vector2(0.07, 0.064), trim, ts, false, false)
		elif top in ["tee", "crewneck", "jersey"]:
			buf.limb(Vector3(0, 1.468, 0.01), Vector3(0, 1.50, 0.012), Vector2(0.075, 0.064), Vector2(0.063, 0.057),
				tc2 if top == "jersey" else trim, ts, false, false)
		elif top == "flannel":
			var und: Color = p.get("undershirt", C_WHITE)
			buf.box(Vector3(0, 1.45, _front_z(rings, 1.45) - 0.001), Vector3(0.055, 0.045, 0.01), und, Basis(Vector3.RIGHT, 0.3))
			buf.limb(Vector3(0, 1.462, 0.01), Vector3(0, 1.50, 0.014), Vector2(0.078, 0.066), Vector2(0.066, 0.058), tc.darkened(0.12), ts, false, false)

	# hoodie details
	if top == "hoodie":
		buf.bone = RIG.B_CHEST
		var hood_c := tc.darkened(0.06)
		if near:
			buf.ellipsoid(Vector3(0, 1.455, 0.095 * d["g"]), Vector3(0.105, 0.06, 0.07) * Vector3(d["sw"], 1, d["g"]), hood_c, 12, 6)
			buf.limb(Vector3(0, 1.462, 0.015), Vector3(0, 1.505, 0.018), Vector2(0.088, 0.075), Vector2(0.07, 0.062), hood_c, ts)
			var dsc: Color = C_WHITE if tc.get_luminance() < 0.55 else tc.darkened(0.35)
			for sx in [-1.0, 1.0]:
				var fz0 := _front_z(rings, 1.46)
				var fz1 := _front_z(rings, 1.30)
				buf.beam(Vector3(0.028 * sx, 1.468, fz0 - 0.004), Vector3(0.036 * sx, 1.305, fz1 - 0.008), 0.008, 0.007, dsc, Vector3.RIGHT)
				buf.box(Vector3(0.036 * sx, 1.298, fz1 - 0.009), Vector3(0.011, 0.018, 0.011), dsc.darkened(0.2))
			buf.bone = RIG.B_SPINE
			var pz := _front_z(rings, 1.02)
			buf.box(Vector3(0, 1.025, pz - 0.006), Vector3(0.235 * d["g"], 0.125, 0.016), tc.darkened(0.1), Basis(Vector3.RIGHT, -0.05))
			buf.box(Vector3(0, 1.087, pz - 0.013), Vector3(0.16 * d["g"], 0.008, 0.008), tc.darkened(0.3))
		else:
			buf.ellipsoid(Vector3(0, 1.47, 0.10), Vector3(0.11, 0.07, 0.075), hood_c, 5, 2, Basis(), -0.4, PI * 0.5)

	# chest motif: an original block "P" (Purdue-gold flavoured, not the official logo)
	if String(p.get("motif", "none")) == "p":
		buf.bone = RIG.B_CHEST
		var mc: Color = p.get("motif_color", C_OLD_GOLD)
		var cy := 1.30
		var fz := _front_z(rings, cy) - 0.006
		var tilt := Basis(Vector3.RIGHT, 0.05)
		if near:
			# outline plate for contrast on light tops
			# model +X is the viewer's left when facing the student, so the stem sits at +X
			buf.box(Vector3(0.022, cy, fz), Vector3(0.028, 0.125, 0.008), mc, tilt)
			buf.box(Vector3(-0.006, cy + 0.049, fz), Vector3(0.058, 0.026, 0.008), mc, tilt)
			buf.box(Vector3(-0.026, cy + 0.025, fz), Vector3(0.024, 0.05, 0.008), mc, tilt)
			buf.box(Vector3(-0.006, cy + 0.004, fz), Vector3(0.058, 0.024, 0.008), mc, tilt)
			if top == "jersey" or top == "tee":
				buf.box(Vector3(0.0, cy - 0.09, fz + 0.002), Vector3(0.11, 0.012, 0.006), mc, tilt)
		else:
			buf.box(Vector3(0.0, cy + 0.01, fz), Vector3(0.06, 0.11, 0.01), mc, tilt)

	# lanyard
	if acc == "lanyard" and near:
		buf.bone = RIG.B_CHEST
		var lz := _front_z(rings, 1.24)
		buf.beam(Vector3(-0.055, 1.478, -0.03), Vector3(-0.006, 1.255, lz - 0.01), 0.012, 0.004, acol)
		buf.beam(Vector3(0.055, 1.478, -0.03), Vector3(0.006, 1.255, lz - 0.01), 0.012, 0.004, acol)
		buf.box(Vector3(0, 1.21, lz - 0.012), Vector3(0.056, 0.082, 0.005), Color("#f2f1ec"))
		buf.box(Vector3(0, 1.225, lz - 0.0148), Vector3(0.04, 0.02, 0.002), C_OLD_GOLD)

	# ---------------- arms ----------------
	for side in [-1, 1]:
		var sx := float(side)
		var ua := RIG.B_UA_L if side < 0 else RIG.B_UA_R
		var fa := ua + 1
		var sh := Vector3(shx * sx, 1.425, 0) 
		var el := Vector3(shx * sx, 1.13, 0)
		var wr := Vector3(shx * sx, 0.885, 0)
		var sl_g: float = lerpf(1.0, d["g"], 0.7) * (1.18 if top == "puffer" else 1.0)
		var slc: Color = tc
		buf.bone = ua
		if near:
			buf.ellipsoid(sh + Vector3(-0.012 * sx, -0.022, 0.0), Vector3(0.056, 0.06, 0.058) * sl_g, slc, 8, 4)
		if long_sleeve:
			if not plaid.is_empty():
				buf.loft([_ring(sh + Vector3(-0.008 * sx, -0.02, 0), 0.054 * sl_g, 0.058 * sl_g, tc, ua), _ring((sh + el) * 0.5, 0.05 * sl_g, 0.053 * sl_g, tc2, ua),
					_ring(el, 0.046 * sl_g, 0.048 * sl_g, tc, ua)], ls, 2.0, false, false, plaid)
			else:
				buf.limb(sh + Vector3(-0.008 * sx, -0.02, 0), el, Vector2(0.054, 0.058) * sl_g, Vector2(0.046, 0.048) * sl_g, slc, ls)
			buf.bone = fa
			if near:
				buf.ellipsoid(el, Vector3(0.046, 0.05, 0.048) * sl_g, slc, 8, 4)
			buf.limb(el, wr + Vector3(0, 0.025, 0), Vector2(0.046, 0.048) * sl_g, Vector2(0.040, 0.041) * sl_g, slc, ls)
			if near:
				var cuff := trim if top != "flannel" else tc2
				buf.limb(wr + Vector3(0, 0.05, 0), wr - Vector3(0, 0.005, 0), Vector2(0.037, 0.038) * sl_g, Vector2(0.034, 0.035) * sl_g, cuff, ls)
		else:
			# short sleeve + bare arm
			var sl_end := sh.lerp(el, 0.5)
			buf.limb(sh + Vector3(-0.008 * sx, -0.02, 0), sl_end, Vector2(0.058, 0.061) * sl_g, Vector2(0.056, 0.058) * sl_g, slc, ls, false, near)
			if top == "jersey" and near:
				buf.limb(sl_end + Vector3(0, 0.035, 0), sl_end + Vector3(0, 0.003, 0), Vector2(0.0575, 0.0595) * sl_g, Vector2(0.0565, 0.0585) * sl_g, tc2, ls)
			buf.limb(sh.lerp(el, 0.3), el, Vector2(0.044, 0.046), Vector2(0.037, 0.039), skin, ls)
			buf.bone = fa
			if near:
				buf.ellipsoid(el, Vector3(0.037, 0.04, 0.039), skin, 8, 4)
			buf.limb(el, wr, Vector2(0.037, 0.039), Vector2(0.029, 0.026), skin, ls)
		# hand
		buf.bone = fa
		if near:
			var hand_c := wr - Vector3(0.002 * sx, 0.068, 0.0)
			buf.ellipsoid(hand_c, Vector3(0.022, 0.054, 0.042), skin, 7, 4)
			buf.ellipsoid(wr + Vector3(-0.01 * sx, -0.04, -0.03), Vector3(0.012, 0.03, 0.012), skin, 6, 3, Basis(Vector3.RIGHT, 0.35))
		else:
			buf.box(wr - Vector3(0, 0.06, 0), Vector3(0.04, 0.1, 0.06), skin)

	# phone (bone scales to ~0 when not shown)
	if near:
		buf.bone = RIG.B_PHONE
		var pcen := Vector3(shx, 0.82, -0.035)
		var phc: Color = p.get("phone_color", C_BLACK)
		buf.box(pcen, Vector3(0.012, 0.15, 0.072), phc, Basis(Vector3.UP, 0.0))
		buf.box(pcen + Vector3(-0.0065, 0.0, 0.0), Vector3(0.002, 0.138, 0.064), Color("#1b2333"))

	# ---------------- legs ----------------
	for side in [-1, 1]:
		var sx := float(side)
		var th := RIG.B_TH_L if side < 0 else RIG.B_TH_R
		var shb := th + 1
		var hp := Vector3(hx * sx, 0.93, 0.0)
		var kn := Vector3(hx * sx, 0.50, 0.0)
		var an := Vector3(hx * sx, 0.08, 0.0)
		var lg: float = lerpf(1.0, d["g"], 0.8) * lerpf(1.0, d["hw"], 0.5)
		buf.bone = th
		match pants:
			"shorts":
				buf.limb(hp, kn + Vector3(0, 0.07, 0), Vector2(0.09, 0.094) * lg, Vector2(0.076, 0.078) * lg, pc, ls, false, near)
				buf.limb(kn + Vector3(0, 0.12, 0), kn, Vector2(0.06, 0.062), Vector2(0.05, 0.052), skin, ls)
			"leggings":
				buf.limb(hp, kn, Vector2(0.082, 0.086) * lg, Vector2(0.053, 0.055) * lg, pc, ls)
			_:
				buf.limb(hp, kn, Vector2(0.088, 0.092) * lg, Vector2(0.061, 0.064) * lg, pc, ls)
		buf.bone = shb
		var knc := skin if pants == "shorts" else pc
		if near:
			buf.ellipsoid(kn, Vector3(0.056, 0.06, 0.06) * (1.0 if pants == "shorts" else lg), knc, 8, 4)
		match pants:
			"shorts":
				buf.limb(kn, an + Vector3(0, 0.07, 0), Vector2(0.05, 0.056), Vector2(0.034, 0.038), skin, ls)
				buf.limb(an + Vector3(0, 0.12, 0), an - Vector3(0, 0.01, 0), Vector2(0.038, 0.042), Vector2(0.04, 0.045), p.get("sock_color", C_WHITE), ls)
			"joggers":
				buf.limb(kn, an + Vector3(0, 0.06, 0), Vector2(0.058, 0.061) * lg, Vector2(0.043, 0.046), pc, ls)
				buf.limb(an + Vector3(0, 0.075, 0), an + Vector3(0, 0.015, 0), Vector2(0.041, 0.044), Vector2(0.041, 0.044), pc.darkened(0.15), ls)
			"leggings":
				buf.limb(kn, an + Vector3(0, 0.02, 0), Vector2(0.052, 0.056) * lg, Vector2(0.033, 0.036), pc, ls)
				buf.limb(an + Vector3(0, 0.05, 0), an - Vector3(0, 0.01, 0), Vector2(0.036, 0.04), Vector2(0.04, 0.045), p.get("sock_color", C_WHITE), ls)
			_:
				buf.limb(kn, an + Vector3(0, 0.005, 0), Vector2(0.06, 0.063) * lg, Vector2(0.051, 0.054) * lg, pc, ls)
				if near:
					buf.limb(an + Vector3(0, 0.03, 0), an - Vector3(0, 0.006, 0), Vector2(0.053, 0.056) * lg, Vector2(0.054, 0.057) * lg, pc.darkened(0.12), ls)
		# sneaker
		var shc: Color = p.get("shoe_color", C_WHITE)
		var sole: Color = p.get("sole_color", C_WHITE)
		var fz := -0.045
		if near:
			buf.box(Vector3(an.x, 0.014, fz), Vector3(0.09, 0.028, 0.265), sole)
			buf.ellipsoid(Vector3(an.x, 0.026, fz - 0.005), Vector3(0.048, 0.08, 0.13), shc, 10, 4, Basis(), 0.0, PI * 0.5)
			buf.ellipsoid(Vector3(an.x, 0.03, fz - 0.085), Vector3(0.046, 0.032, 0.06), sole if shc.get_luminance() < 0.5 else shc.darkened(0.08), 8, 2, Basis(), 0.0, PI * 0.5)
			buf.box(Vector3(an.x + 0.049 * sx, 0.045, fz + 0.01), Vector3(0.004, 0.022, 0.1), shc.darkened(0.35) if shc.get_luminance() > 0.5 else C_WHITE)
		else:
			buf.box(Vector3(an.x, 0.035, fz), Vector3(0.09, 0.07, 0.25), shc)

	# ---------------- neck + head ----------------
	buf.bone = RIG.B_HEAD
	buf.limb(Vector3(0, 1.45, 0.012), Vector3(0, neck_top, 0.0), Vector2(0.05, 0.052), Vector2(0.046, 0.048), skin, ls)
	var hc := Vector3(0, 1.64, 0.004)
	var hr := Vector3(0.074, 0.106, 0.093)
	if near:
		buf.ellipsoid(hc, hr, skin, 12, 8)
		# jaw / chin
		buf.ellipsoid(Vector3(0, 1.588, -0.012), Vector3(0.052, 0.042, 0.056), skin, 10, 5)
		# nose
		buf.limb(Vector3(0, 1.638, -0.087), Vector3(0, 1.604, -0.106), Vector2(0.009, 0.007), Vector2(0.013, 0.012), skin.darkened(0.04), 5, false, true)
		# ears
		for sx2 in [-1.0, 1.0]:
			buf.ellipsoid(Vector3(0.073 * sx2, 1.632, 0.01), Vector3(0.013, 0.029, 0.02), skin.darkened(0.05), 6, 3)
		# eyes (white + iris), brows, mouth
		var brow := (hcol.darkened(0.15) if hcol.get_luminance() > 0.2 else hcol).lerp(skin, 0.2)
		for sx3 in [-1.0, 1.0]:
			buf.box(Vector3(0.03 * sx3, 1.645, -0.0875), Vector3(0.019, 0.009, 0.004), Color("#f0ece4"))
			buf.box(Vector3(0.029 * sx3, 1.645, -0.0897), Vector3(0.009, 0.009, 0.003), Color("#24180f"))
			buf.box(Vector3(0.031 * sx3, 1.665, -0.0875), Vector3(0.026, 0.0045, 0.006), brow, Basis(Vector3.BACK, -0.08 * sx3))
		buf.box(Vector3(0, 1.584, -0.0885), Vector3(0.032, 0.0055, 0.006), skin.darkened(0.3).lerp(Color("#a0504a"), 0.25))
	else:
		buf.ellipsoid(hc + Vector3(0, -0.01, -0.005), hr * Vector3(1, 1.08, 1.02), skin, 6, 3)

	# hats & hair
	var hat := ""
	if acc == "beanie" or acc == "cap":
		hat = acc
	if bool(p.get("helmet", false)):
		hat = "helmet"
	_build_hair(buf, hair, hcol, hat, near, hc, hr)
	if hat != "":
		_build_hat(buf, p, hat, near, hc, hr)
	if acc == "headphones" and near:
		buf.bone = RIG.B_HEAD
		var hpc: Color = acol
		var pts := []
		var bump := 0.03 if hair in ["afro", "curly", "bun"] else 0.012
		for i in 7:
			var a := lerpf(-PI * 0.5, PI * 0.5, float(i) / 6.0)
			pts.append(hc + Vector3(sin(a) * (hr.x + 0.022 + bump * 0.5), cos(a) * (hr.y + 0.012 + bump) + 0.0, 0.006))
		for i in 6:
			buf.beam(pts[i], pts[i + 1], 0.022, 0.012, hpc, Vector3.BACK)
		for sx4 in [-1.0, 1.0]:
			buf.ellipsoid(hc + Vector3((hr.x + 0.012) * sx4, -0.012, 0.006), Vector3(0.018, 0.04, 0.036), hpc, 8, 4)
			buf.ellipsoid(hc + Vector3((hr.x + 0.004) * sx4, -0.012, 0.006), Vector3(0.012, 0.034, 0.032), hpc.darkened(0.4), 6, 3)

	# ---------------- backpack ----------------
	if bool(p.get("backpack", false)):
		buf.bone = RIG.B_CHEST
		var bc: Color = p.get("backpack_color", C_BLACK)
		var bz := _back_z(rings, 1.22) + 0.07
		var bw := 0.145 * clampf(d["sw"], 0.9, 1.08)
		if near:
			buf.loft([
				_ring(Vector3(0, 0.99, bz + 0.005), bw * 0.92, 0.062, bc, RIG.B_CHEST),
				_ring(Vector3(0, 1.03, bz), bw, 0.074, bc, RIG.B_CHEST),
				_ring(Vector3(0, 1.32, bz - 0.004), bw, 0.074, bc, RIG.B_CHEST),
				_ring(Vector3(0, 1.405, bz - 0.012), bw * 0.88, 0.062, bc, RIG.B_CHEST),
				_ring(Vector3(0, 1.43, bz - 0.016), bw * 0.6, 0.045, bc, RIG.B_CHEST),
			], 8, 3.2, true, true)
			var pc2 := bc.darkened(0.12) if bc.get_luminance() > 0.12 else bc.lightened(0.08)
			buf.loft([
				_ring(Vector3(0, 1.02, bz + 0.07), bw * 0.72, 0.03, pc2, RIG.B_CHEST),
				_ring(Vector3(0, 1.17, bz + 0.065), bw * 0.72, 0.03, pc2, RIG.B_CHEST),
				_ring(Vector3(0, 1.19, bz + 0.058), bw * 0.6, 0.022, pc2, RIG.B_CHEST),
			], 8, 3.0, true, true)
			buf.box(Vector3(0, 1.255, bz - 0.0), Vector3(bw * 1.7, 0.008, 0.152), Color("#2a2a2a").lerp(bc, 0.5))
			buf.beam(Vector3(-0.03, 1.43, bz - 0.02), Vector3(0.03, 1.43, bz - 0.02), 0.012, 0.024, bc.darkened(0.3))
			var stc := bc.darkened(0.25) if bc.get_luminance() > 0.1 else Color("#2c2c2e")
			for sx5 in [-1.0, 1.0]:
				var x0 := 0.092 * float(sx5) * clampf(d["sw"], 0.9, 1.1)
				var spts := [
					Vector3(x0, 1.40, bz - 0.06),
					Vector3(x0 * 1.05, 1.478, 0.035),
					Vector3(x0 * 1.12, 1.38, _front_z(rings, 1.38) - 0.006),
					Vector3(x0 * 1.18, 1.22, _front_z(rings, 1.22) - 0.007),
					Vector3(x0 * 1.42, 1.12, _front_z(rings, 1.12) + 0.03),
				]
				for i in spts.size() - 1:
					buf.beam(spts[i], spts[i + 1], 0.044, 0.011, stc, Vector3.RIGHT)
				buf.box(Vector3(x0 * 1.16, 1.26, _front_z(rings, 1.26) - 0.016), Vector3(0.03, 0.03, 0.008), Color("#141414"))
		else:
			buf.box(Vector3(0, 1.2, bz), Vector3(bw * 2.0, 0.42, 0.14), bc)


static func _build_hair(buf: MeshBuf, style: String, hcol: Color, hat: String, near: bool, hc: Vector3, hr: Vector3) -> void:
	buf.bone = RIG.B_HEAD
	var seg := 12 if near else 6
	var rg := 5 if near else 2
	var cap_hidden := hat == "beanie" or hat == "helmet"
	var dark := hcol.darkened(0.12)
	match style:
		"buzz":
			if not cap_hidden:
				buf.ellipsoid(hc + Vector3(0, 0.006, 0.006), hr * Vector3(1.03, 1.025, 1.035), hcol.lerp(Color(0.45, 0.35, 0.3), 0.05), seg, rg, Basis(Vector3.RIGHT, 0.5), -0.12, PI * 0.5)
		"afro":
			buf.ellipsoid(hc + Vector3(0, 0.03, 0.014), hr * Vector3(1.6, 1.32, 1.42), hcol, seg, rg + 1, Basis(Vector3.RIGHT, 0.55), -0.28, PI * 0.5)
		"curly":
			buf.ellipsoid(hc + Vector3(0, 0.018, 0.012), hr * Vector3(1.24, 1.16, 1.2), hcol, seg, rg, Basis(Vector3.RIGHT, 0.55), -0.22, PI * 0.5)
			if near:
				for i in 7:
					var a := TAU * float(i) / 7.0
					buf.ellipsoid(hc + Vector3(cos(a) * 0.08, 0.075 + 0.02 * sin(a * 2.0), sin(a) * 0.075 + 0.012), Vector3(0.03, 0.03, 0.03), dark, 5, 3)
		_:
			if not cap_hidden:
				buf.ellipsoid(hc + Vector3(0, 0.009, 0.008), hr * Vector3(1.1, 1.08, 1.1), hcol, seg, rg, Basis(Vector3.RIGHT, 0.6), -0.1, PI * 0.5)
				if near and style in ["short", "wavy"]:
					# fringe / quiff
					buf.ellipsoid(hc + Vector3(0.01, 0.075, -0.06), Vector3(0.065, 0.032, 0.04), hcol, 8, 3, Basis(Vector3.RIGHT, -0.3))
			match style:
				"long", "wavy":
					var ln := 0.24 if style == "long" else 0.15
					buf.limb(hc + Vector3(0, 0.03, 0.05), hc + Vector3(0, -ln, 0.055), Vector2(0.088, 0.055), Vector2(0.092, 0.03), hcol, seg if near else 4, false, true, 2.4)
					if near:
						for sx in [-1.0, 1.0]:
							buf.limb(hc + Vector3(0.074 * sx, 0.01, -0.012), hc + Vector3(0.082 * sx, -ln * 0.7, 0.02), Vector2(0.016, 0.04), Vector2(0.018, 0.032), dark, 6, false, true)
				"ponytail":
					buf.ellipsoid(hc + Vector3(0, 0.03, 0.1), Vector3(0.026, 0.026, 0.026), dark, 6, 3)
					buf.limb(hc + Vector3(0, 0.03, 0.115), hc + Vector3(0, -0.17, 0.125), Vector2(0.032, 0.028), Vector2(0.012, 0.01), hcol, 6 if near else 4, false, true)
				"bun":
					buf.ellipsoid(hc + Vector3(0, 0.1, 0.06), Vector3(0.046, 0.042, 0.046), hcol, 8 if near else 5, 4 if near else 3)
				"locs":
					var n_l := 9 if near else 3
					for i in n_l:
						var a := lerpf(-1.9, 1.9, float(i) / float(n_l - 1))
						var top := hc + Vector3(sin(a) * 0.07, 0.03, cos(a) * 0.07 + 0.01)
						var bot := hc + Vector3(sin(a) * 0.085, -0.19, cos(a) * 0.075 + 0.03)
						buf.limb(top, bot, Vector2(0.014, 0.014), Vector2(0.012, 0.012), hcol if i % 2 == 0 else dark, 4, false, near)


static func _build_hat(buf: MeshBuf, p: Dictionary, hat: String, near: bool, hc: Vector3, hr: Vector3) -> void:
	buf.bone = RIG.B_HEAD
	var col: Color = p.get("accessory_color", C_BLACK)
	var seg := 12 if near else 6
	match hat:
		"beanie":
			buf.ellipsoid(hc + Vector3(0, 0.018, 0.006), hr * Vector3(1.12, 1.12, 1.1), col, seg, 6 if near else 3, Basis(Vector3.RIGHT, 0.5), 0.0, PI * 0.5)
			buf.limb(hc + Vector3(0, 0.0, 0.012), hc + Vector3(0, 0.045, 0.037), Vector2(hr.x * 1.17, hr.z * 1.18), Vector2(hr.x * 1.12, hr.z * 1.12), col.darkened(0.15), seg, false, false)
			if near and int(p.get("seed", 0)) % 3 == 0:
				buf.ellipsoid(hc + Vector3(0, 0.132, 0.0), Vector3(0.026, 0.024, 0.026), col.lightened(0.15), 6, 3)
		"cap":
			var back := bool(p.get("cap_backwards", false))
			buf.ellipsoid(hc + Vector3(0, 0.016, 0.004), hr * Vector3(1.1, 1.07, 1.08), col, seg, 5 if near else 3, Basis(Vector3.RIGHT, 0.12), 0.18, PI * 0.5)
			var bz := 0.12 if back else -0.12
			buf.box(hc + Vector3(0, 0.045, bz), Vector3(0.15, 0.008, 0.09), col.darkened(0.12), Basis(Vector3.RIGHT, (0.12 if back else -0.12)))
			if near:
				buf.box(hc + Vector3(0, 0.072, -0.095 if not back else 0.095), Vector3(0.04, 0.03, 0.006), C_OLD_GOLD if col != C_OLD_GOLD else C_BLACK, Basis(Vector3.RIGHT, -0.5 if not back else 0.5))
		"helmet":
			var mc: Color = p.get("mount_color", C_BLACK)
			buf.ellipsoid(hc + Vector3(0, 0.03, 0.01), hr * Vector3(1.2, 1.14, 1.22), mc, seg, 5 if near else 3, Basis(Vector3.RIGHT, 0.35), 0.05, PI * 0.5)
			if near:
				for i in 3:
					buf.box(hc + Vector3((float(i) - 1.0) * 0.035, 0.13, 0.0), Vector3(0.012, 0.01, 0.17), Color("#1b1b1b"))


static func _build_mount(kind: String, p: Dictionary, d: Dictionary) -> Array:
	var L: Dictionary = RIG.mount_layout(kind, d)
	var mat := shared_material()
	var node := Node3D.new()
	node.name = "Mount"
	var wheels: Array = []
	var crank: Node3D = null
	var mc: Color = p.get("mount_color", C_BLACK)
	var dark := Color("#1a1a1a")
	var metal := Color("#9a9ea4")
	var frame := MeshBuf.new()
	match kind:
		"bike":
			var bb: Vector3 = L["bb"]
			var ht: Vector3 = L["head_tube"]
			var sad: Vector3 = L["saddle"]
			var af: Vector3 = L["axle_f"]
			var ar: Vector3 = L["axle_r"]
			var sc := Vector3(0, sad.y - 0.1, sad.z - 0.035)
			var tr := 0.018
			var t2 := Vector2(tr, tr)
			frame.limb(bb, sc, t2, t2, mc, 6)
			frame.limb(sc + Vector3(0, -0.02, 0), ht + Vector3(0, -0.03, 0), t2, t2, mc, 6)
			frame.limb(bb, ht + Vector3(0, -0.13, 0), Vector2(0.022, 0.022), t2, mc, 6)
			frame.limb(ht + Vector3(0, -0.16, 0.01), ht + Vector3(0, 0.0, 0), Vector2(0.022, 0.022), Vector2(0.022, 0.022), mc, 6)
			for sx in [-1.0, 1.0]:
				frame.limb(bb + Vector3(0.02 * sx, 0, 0), ar + Vector3(0.05 * sx, 0, 0), Vector2(0.011, 0.011), Vector2(0.011, 0.011), mc, 4)
				frame.limb(sc + Vector3(0.02 * sx, 0, 0), ar + Vector3(0.05 * sx, 0, 0), Vector2(0.01, 0.01), Vector2(0.01, 0.01), mc, 4)
				frame.limb(ht + Vector3(0.03 * sx, -0.16, 0.01), af + Vector3(0.045 * sx, 0, 0), Vector2(0.012, 0.012), Vector2(0.01, 0.01), metal if mc.get_luminance() > 0.6 else mc, 4)
			frame.limb(sc, sad + Vector3(0, -0.02, 0.01), Vector2(0.013, 0.013), Vector2(0.013, 0.013), metal, 4)
			# saddle
			frame.box(sad + Vector3(0, 0.0, 0.03), Vector3(0.15, 0.045, 0.13), dark)
			frame.box(sad + Vector3(0, 0.005, -0.07), Vector3(0.06, 0.035, 0.12), dark)
			# stem + bars + grips
			var gl: Vector3 = L["grip_l"]
			var grr: Vector3 = L["grip_r"]
			var bar_c := Vector3(0, gl.y, gl.z + 0.02)
			frame.limb(ht, bar_c, Vector2(0.015, 0.015), Vector2(0.015, 0.015), dark, 4)
			frame.limb(gl + Vector3(0.06, 0, 0.02), grr + Vector3(-0.06, 0, 0.02), Vector2(0.012, 0.012), Vector2(0.012, 0.012), metal, 5)
			frame.limb(gl + Vector3(-0.04, 0, 0.0), gl + Vector3(0.07, 0, 0.02), Vector2(0.017, 0.017), Vector2(0.017, 0.017), dark, 5)
			frame.limb(grr + Vector3(0.04, 0, 0.0), grr + Vector3(-0.07, 0, 0.02), Vector2(0.017, 0.017), Vector2(0.017, 0.017), dark, 5)
			# fenders
			frame.box(ar + Vector3(0, 0.36, 0.02), Vector3(0.06, 0.008, 0.32), dark, Basis(Vector3.RIGHT, 0.25))
			frame.box(af + Vector3(0, 0.36, -0.03), Vector3(0.06, 0.008, 0.26), dark, Basis(Vector3.RIGHT, -0.25))
			if bool(p.get("bike_basket", false)):
				frame.box(af + Vector3(0, 0.5, -0.02), Vector3(0.3, 0.012, 0.24), Color("#2a2a2a"))
				for sx in [-1.0, 1.0]:
					frame.box(af + Vector3(0.15 * sx, 0.58, -0.02), Vector3(0.01, 0.16, 0.24), Color("#2a2a2a"))
				for sz in [-1.0, 1.0]:
					frame.box(af + Vector3(0, 0.58, -0.02 + 0.12 * sz), Vector3(0.3, 0.16, 0.01), Color("#2a2a2a"))
			# wheels
			for wi in 2:
				var wn := MeshInstance3D.new()
				wn.name = "Wheel%d" % wi
				var wb := MeshBuf.new()
				var wr: float = L["wheel_r"]
				wb.torus(Vector3.ZERO, wr - 0.02, 0.022, dark, 14, 4)
				wb.limb(Vector3(-0.03, 0, 0), Vector3(0.03, 0, 0), Vector2(0.03, 0.03), Vector2(0.03, 0.03), metal, 6, true, true)
				for k in 3:
					var a := PI * float(k) / 3.0
					var dir := Vector3(0, cos(a), sin(a)) * (wr - 0.035)
					wb.beam(-dir, dir, 0.006, 0.006, metal, Vector3.RIGHT)
				wn.mesh = wb.to_mesh(mat, false)
				wn.position = af if wi == 0 else ar
				node.add_child(wn)
				wheels.append([wn, wr])
			# crank
			var cn := MeshInstance3D.new()
			cn.name = "Crank"
			var cb := MeshBuf.new()
			var cr: float = L["crank_r"]
			var dx: float = L["pedal_dx"]
			cb.limb(Vector3(-0.07, 0, 0), Vector3(0.07, 0, 0), Vector2(0.05, 0.05), Vector2(0.05, 0.05), Color("#3a3a3c"), 8, true, true)
			cb.beam(Vector3(-0.075, 0, 0), Vector3(-0.075, 0, -cr), 0.014, 0.022, metal, Vector3.RIGHT)
			cb.beam(Vector3(0.075, 0, 0), Vector3(0.075, 0, cr), 0.014, 0.022, metal, Vector3.RIGHT)
			cb.box(Vector3(-dx, 0, -cr), Vector3(0.09, 0.02, 0.06), dark)
			cb.box(Vector3(dx, 0, cr), Vector3(0.09, 0.02, 0.06), dark)
			cn.mesh = cb.to_mesh(mat, false)
			cn.position = bb
			node.add_child(cn)
			crank = cn
		"scooter":
			var deck: float = L["deck"]
			var af2: Vector3 = L["axle_f"]
			var ar2: Vector3 = L["axle_r"]
			frame.loft([
				_ring(Vector3(0, deck - 0.05, 0.0), 0.08, 0.40, dark, 0),
				_ring(Vector3(0, deck - 0.012, 0.0), 0.085, 0.41, mc, 0),
				_ring(Vector3(0, deck, 0.0), 0.08, 0.40, Color("#2b2b2b"), 0),
			], 12, 4.0, true, true)
			frame.box(Vector3(0, deck - 0.02, ar2.z + 0.02), Vector3(0.06, 0.03, 0.14), mc.darkened(0.2), Basis(Vector3.RIGHT, 0.4))
			frame.limb(af2 + Vector3(0, 0.0, 0.0), L["stem_base"] + Vector3(0, 0.06, 0.0), Vector2(0.025, 0.025), Vector2(0.025, 0.025), mc, 6)
			frame.limb(L["stem_base"] + Vector3(0, 0.04, 0.02), Vector3(0, deck - 0.01, -0.36), Vector2(0.03, 0.04), Vector2(0.04, 0.03), mc, 6)
			frame.limb(L["stem_base"], L["stem_top"], Vector2(0.022, 0.022), Vector2(0.019, 0.019), mc, 6)
			var gl2: Vector3 = L["grip_l"]
			var gr2: Vector3 = L["grip_r"]
			frame.limb(gl2, gr2, Vector2(0.013, 0.013), Vector2(0.013, 0.013), dark, 5)
			frame.limb(gl2 + Vector3(-0.03, 0, 0), gl2 + Vector3(0.07, 0, 0), Vector2(0.018, 0.018), Vector2(0.018, 0.018), dark, 5)
			frame.limb(gr2 + Vector3(0.03, 0, 0), gr2 + Vector3(-0.07, 0, 0), Vector2(0.018, 0.018), Vector2(0.018, 0.018), dark, 5)
			frame.box((L["stem_top"] as Vector3) + Vector3(0, -0.02, -0.03), Vector3(0.06, 0.05, 0.04), Color("#e9e6dc"))
			frame.box((L["stem_top"] as Vector3) + Vector3(0, -0.04, -0.055), Vector3(0.04, 0.02, 0.006), Color("#fff6d5"))
			frame.box(af2 + Vector3(0, 0.1, -0.01), Vector3(0.05, 0.01, 0.16), mc.darkened(0.15), Basis(Vector3.RIGHT, -0.2))
			for wi in 2:
				var wn2 := MeshInstance3D.new()
				wn2.name = "Wheel%d" % wi
				var wb2 := MeshBuf.new()
				var wr2: float = L["wheel_r"]
				wb2.torus(Vector3.ZERO, wr2 - 0.03, 0.03, dark, 12, 4)
				wb2.limb(Vector3(-0.025, 0, 0), Vector3(0.025, 0, 0), Vector2(0.045, 0.045), Vector2(0.045, 0.045), metal, 6, true, true)
				wn2.mesh = wb2.to_mesh(mat, false)
				wn2.position = af2 if wi == 0 else ar2
				node.add_child(wn2)
				wheels.append([wn2, wr2])
		"skateboard":
			var dk: float = L["deck"]
			var tz: float = L["truck_z"]
			var deck_c := Color("#1a1a1a")
			frame.box(Vector3(0, dk - 0.008, 0), Vector3(0.205, 0.016, 0.6), mc)
			frame.box(Vector3(0, dk + 0.0005, 0), Vector3(0.2, 0.002, 0.58), deck_c)
			for sz in [-1.0, 1.0]:
				frame.box(Vector3(0, dk + 0.012, sz * 0.345), Vector3(0.2, 0.016, 0.11), mc, Basis(Vector3.RIGHT, 0.32 * sz))
				frame.box(Vector3(0, dk + 0.022, sz * 0.345), Vector3(0.195, 0.002, 0.108), deck_c, Basis(Vector3.RIGHT, 0.32 * sz))
				frame.box(Vector3(0, dk - 0.03, sz * tz), Vector3(0.16, 0.02, 0.04), metal)
			for wi in 2:
				var wn3 := MeshInstance3D.new()
				wn3.name = "Axle%d" % wi
				var wb3 := MeshBuf.new()
				for sx in [-1.0, 1.0]:
					wb3.limb(Vector3(0.065 * sx, 0, 0), Vector3(0.095 * sx, 0, 0), Vector2(0.028, 0.028), Vector2(0.028, 0.028), Color("#e8e2c8"), 8, true, true)
				wn3.mesh = wb3.to_mesh(mat, false)
				wn3.position = Vector3(0, 0.028, -tz if wi == 0 else tz)
				node.add_child(wn3)
				wheels.append([wn3, 0.028])
	var fm := MeshInstance3D.new()
	fm.name = "Frame"
	fm.mesh = frame.to_mesh(mat, false)
	node.add_child(fm)
	node.visible = false
	return [node, wheels, crank]
