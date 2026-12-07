extends RefCounted
## GreenspaceBuilder — campus trees, ponds / Wabash water and small fountains (MAP walkways & greenspace worker).
##
## Static only, no class_name:  `load("res://procgen/terrain/GreenspaceBuilder.gd").build(parent)` -> "Greenspace".
## Data: res://data/purdue/paths/ baked by tools/map/bake_paths.py
##   trees.bin   float32 x6 per tree [x, y(terrain), z, scale, rot_y, kind + 4*is_fill]
##               (every OSM tree in data/purdue/campus_osm.json, nudged off roads/buildings, + procedural fill inside
##               natural=wood polygons). kind 0 oak, 1 maple, 2 honey locust, 3 conifer.
##   water_<cx>_<cz>.bin  PSB1 meshes (see PedestrianSurfaceBuilder.read_mesh_file), flat at the water level.
##
## Trees: procedural low-poly meshes per species, MultiMeshInstance3D per 160 m chunk and LOD:
##   LOD0  0 .. ~125 m     full mesh (~900 tris), ragged leafy silhouette, shadows
##   LOD1  ~120 .. ~355 m  simplified (~110 tris), shadows
##   LOD2  ~355 .. ~1800 m camera-facing impostor (2 tris), per 480 m super-chunk, no shadows
## LOD choice is per instance in the shaders (shaders/foliage_tree.gdshader, foliage_billboard.gdshader) with a
## complementary ordered dither, so nothing pops; node visibility ranges only cull whole chunks that are fully out.

const DATA_DIR: String = "res://data/purdue/paths/"
const INDEX_PATH: String = "res://data/purdue/paths/index.json"
const TREE_SHADER: String = "res://shaders/foliage_tree.gdshader"
const BILLBOARD_SHADER: String = "res://shaders/foliage_billboard.gdshader"
const WATER_SHADER: String = "res://shaders/foliage_water.gdshader"
const PSB_PATH: String = "res://procgen/roads/PedestrianSurfaceBuilder.gd"
const TERRAIN_DATA_PATH: String = "res://procgen/terrain/TerrainData.gd"

const CHUNK: float = 160.0
const SUPER_CHUNK: float = 480.0
const LOD0_GROUP: float = 320.0  # LOD0 MultiMesh grouping (lod: ~600 nodes; scene cull is per node)
const LOD0_OUT: Vector2 = Vector2(105.0, 128.0)
const LOD1_OUT: Vector2 = Vector2(320.0, 360.0)
const LOD2_OUT: Vector2 = Vector2(3300.0, 3600.0)  # far impostors to ~3.5 km so aerials do not read bare (lod: +~40 MMI nodes)

## per kind: [leaf sRGB, crown width m, total height m, crown bottom frac, crown centre frac]
const KIND_INFO: Array = [
	[Color(0.33, 0.45, 0.20), 12.0, 13.0, 0.36, 0.66],  # oak (broad; clear trunk ~4.5 m like mature campus trees)
	[Color(0.36, 0.49, 0.21), 9.0, 12.5, 0.32, 0.64],   # maple (round)
	[Color(0.47, 0.56, 0.25), 11.5, 12.0, 0.40, 0.72],  # honey locust (airy, light, high crown)
	[Color(0.18, 0.30, 0.17), 7.0, 14.0, 0.09, 0.50],   # conifer
]
const BARK_SRGB: Color = Color(0.33, 0.27, 0.22)

## De Bedout fountain (Purdue Memorial Union) — the only OSM fountain not owned by the landmark builders.
const OWN_FOUNTAINS: Array = [
	{"name": "De Bedout Fountain", "center": Vector2(264.34, 85.76), "radius": 4.0},
]

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}
static var _trees: PackedFloat32Array = PackedFloat32Array()
static var _last_stats: Dictionary = {}


## Rest-stop keep-out quads (patio / sign sight line / bus shelter) from gameplay/reststops/RestStopSystem.gd
## (docs/pve/requests/reststops_to_world_patio_keepout.md). Null-safe: empty if the script or method is missing.
## Each entry is [polygon: PackedVector2Array, aabb: Rect2] in world xz. Filled once; read-only afterwards.
const RESTSTOP_SYSTEM_PATH: String = "res://gameplay/reststops/RestStopSystem.gd"
const LANDMARK_REGISTRY_PATH: String = "res://procgen/CampusLandmarkRegistry.gd"
static var _keepout: Array = []
static var _keepout_loaded: bool = false


static func _ensure_keepout() -> void:
	if _keepout_loaded:
		return
	var out: Array = []
	if ResourceLoader.exists(RESTSTOP_SYSTEM_PATH):
		var scr: Variant = load(RESTSTOP_SYSTEM_PATH)
		if scr is Script and (scr as Script).can_instantiate():
			var rects: Variant = null
			for m: Dictionary in (scr as Script).get_script_method_list():
				if String(m.get("name", "")) == "get_keepout_rects":
					rects = (scr as Script).call("get_keepout_rects")
					break
			if rects is Array:
				for r: Variant in (rects as Array):
					if not (r is Dictionary):
						continue
					var poly_v: Variant = (r as Dictionary).get("polygon", null)
					if not (poly_v is PackedVector2Array) or (poly_v as PackedVector2Array).size() < 3:
						continue
					var poly: PackedVector2Array = poly_v
					var bb: Rect2 = Rect2(poly[0], Vector2.ZERO)
					for p: Vector2 in poly:
						bb = bb.expand(p)
					out.append([poly, bb])
	# landmark discs (fountain basins, statues, the P, the arch): landmarks_to_walkways_tree_keepout.md
	if ResourceLoader.exists(LANDMARK_REGISTRY_PATH):
		var reg: Variant = load(LANDMARK_REGISTRY_PATH)
		if reg is Script and (reg as Script).can_instantiate():
			var circles: Variant = null
			for m: Dictionary in (reg as Script).get_script_method_list():
				if String(m.get("name", "")) == "get_tree_keepout_circles":
					circles = (reg as Script).call("get_tree_keepout_circles")
					break
			if circles is Array:
				for c_v: Variant in (circles as Array):
					if not (c_v is Vector3) or (c_v as Vector3).z <= 0.0:
						continue
					var c: Vector3 = c_v
					var cpoly: PackedVector2Array = PackedVector2Array()
					for k: int in 20:
						var a: float = TAU * float(k) / 20.0
						# circumscribed 20-gon so the polygon fully covers the disc
						cpoly.append(Vector2(c.x, c.y) + Vector2(cos(a), sin(a)) * c.z / cos(PI / 20.0))
					out.append([cpoly, Rect2(c.x - c.z * 1.02, c.y - c.z * 1.02, c.z * 2.04, c.z * 2.04)])
	_keepout = out
	_keepout_loaded = true


static func _in_keepout(xz: Vector2) -> bool:
	if not _keepout_loaded:
		_ensure_keepout()
	for e_v: Variant in _keepout:
		var e: Array = e_v
		if (e[1] as Rect2).has_point(xz) and Geometry2D.is_point_in_polygon(xz, e[0] as PackedVector2Array):
			return true
	return false


static func clear_cache() -> void:
	_meshes = {}
	_materials = {}
	_trees = PackedFloat32Array()


static func get_last_stats() -> Dictionary:
	return _last_stats.duplicate(true)


## Raw tree table (stride 6, see header). Used by tests and street life (keep props off tree trunks).
static func get_tree_data() -> PackedFloat32Array:
	if _trees.is_empty():
		var f: FileAccess = FileAccess.open(DATA_DIR + "trees.bin", FileAccess.READ)
		if f != null:
			_trees = f.get_buffer(f.get_length()).to_float32_array()
			f.close()
	return _trees


static func get_tree_count() -> int:
	return get_tree_data().size() / 6


# ------------------------------------------------------------------------------------------------------- build
static func build(parent: Node3D) -> Node3D:
	var t0: int = Time.get_ticks_usec()
	var root: Node3D = Node3D.new()
	root.name = "Greenspace"
	var n_trees: int = _build_trees(root)
	var n_water: int = _build_water(root)
	var n_fountains: int = _build_fountains(root)
	_last_stats = {"trees": n_trees, "water_meshes": n_water, "fountains": n_fountains,
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[GreenspaceBuilder] ", JSON.stringify(_last_stats))
	if parent != null and root.get_parent() == null:
		parent.add_child(root)
	return root


static func _build_trees(root: Node3D) -> int:
	var data: PackedFloat32Array = get_tree_data()
	var n: int = data.size() / 6
	if n == 0:
		push_warning("[GreenspaceBuilder] no trees.bin (run tools/map/bake_paths.py)")
		return 0
	var trees_root: Node3D = Node3D.new()
	trees_root.name = "Trees"
	root.add_child(trees_root)
	# group: near/mid by (chunk, kind); far by super-chunk
	var near: Dictionary = {}  # Vector3i(cx, cz, kind) -> Array[int]
	var far: Dictionary = {}   # Vector2i -> Array[int]
	var mid: Dictionary = {}   # Vector3i(scx, scz, kind) -> Array[int]  (LOD1 by super-chunk: ~6x fewer nodes)
	_keepout_loaded = false
	_ensure_keepout()
	var n_keepout: int = 0
	for i: int in n:
		var x: float = data[i * 6]
		var z: float = data[i * 6 + 2]
		if not _keepout.is_empty() and _in_keepout(Vector2(x, z)):
			n_keepout += 1
			continue
		var kind: int = int(data[i * 6 + 5]) % 4
		var k3: Vector3i = Vector3i(floori(x / LOD0_GROUP), floori(z / LOD0_GROUP), kind)
		if not near.has(k3):
			near[k3] = PackedInt32Array()
		var a: PackedInt32Array = near[k3]
		a.append(i)
		near[k3] = a
		var k2: Vector2i = Vector2i(floori(x / SUPER_CHUNK), floori(z / SUPER_CHUNK))
		var km: Vector3i = Vector3i(k2.x, k2.y, kind)
		if not mid.has(km):
			mid[km] = PackedInt32Array()
		var mm_ids: PackedInt32Array = mid[km]
		mm_ids.append(i)
		mid[km] = mm_ids
		if not far.has(k2):
			far[k2] = PackedInt32Array()
		var b: PackedInt32Array = far[k2]
		b.append(i)
		far[k2] = b
	var lod_nodes: Array[Node3D] = []
	for nm: String in ["LOD0", "LOD1", "LOD2"]:
		var ln: Node3D = Node3D.new()
		ln.name = nm
		trees_root.add_child(ln)
		lod_nodes.append(ln)
	var half_diag: float = LOD0_GROUP * 0.7072
	# CPU cost (scene cull is per node): LOD0 per 320 m group x kind, LOD1 per 480 m super-chunk x kind (no shadows:
	# mostly beyond the directional shadow distance, and each caster costs cull + cascade passes on CPU), impostors
	# per super-chunk. Out-of-band instances inside a visible node collapse to a point in the vertex shader (GPU).
	var super_half: float = SUPER_CHUNK * 0.7072
	for k3: Vector3i in near.keys():
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = "t%d_%d_%d" % [k3.z, k3.x, k3.y]
		mmi.multimesh = _make_multimesh(get_tree_mesh(k3.z, 0), data, near[k3])
		mmi.material_override = _get_tree_material(0)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = LOD0_OUT.y + half_diag + 15.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		lod_nodes[0].add_child(mmi)
	for km2: Vector3i in mid.keys():
		var mmi1: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi1.name = "m%d_%d_%d" % [km2.z, km2.x, km2.y]
		mmi1.multimesh = _make_multimesh(get_tree_mesh(km2.z, 1), data, mid[km2])
		mmi1.material_override = _get_tree_material(1)
		mmi1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi1.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi1.visibility_range_begin = maxf(0.0, LOD0_OUT.x - super_half - 15.0)
		mmi1.visibility_range_end = LOD1_OUT.y + super_half + 15.0
		mmi1.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		lod_nodes[1].add_child(mmi1)
	var bb_mesh: Mesh = _billboard_mesh()
	for k2: Vector2i in far.keys():
		var mmi2: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi2.name = "bb_%d_%d" % [k2.x, k2.y]
		mmi2.multimesh = _make_multimesh(bb_mesh, data, far[k2])
		mmi2.material_override = _get_billboard_material()
		mmi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi2.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi2.visibility_range_begin = maxf(0.0, LOD1_OUT.x - super_half - 15.0)
		mmi2.visibility_range_end = LOD2_OUT.y + super_half + 15.0
		mmi2.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		lod_nodes[2].add_child(mmi2)
	if n_keepout > 0:
		print("[GreenspaceBuilder] rest-stop keep-out removed %d trees" % n_keepout)
	return n - n_keepout


static func _make_multimesh(mesh: Mesh, data: PackedFloat32Array, ids: PackedInt32Array) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = ids.size()
	for j: int in ids.size():
		var i: int = ids[j]
		var x: float = data[i * 6]
		var y: float = data[i * 6 + 1]
		var z: float = data[i * 6 + 2]
		var s: float = data[i * 6 + 3]
		var rot: float = data[i * 6 + 4]
		var kind: int = int(data[i * 6 + 5]) % 4
		var basis: Basis = Basis(Vector3.UP, rot).scaled(Vector3(s, s, s))
		# sink a little so trunks never float on slopes
		mm.set_instance_transform(j, Transform3D(basis, Vector3(x, y - 0.12 * s, z)))
		var h1: float = fposmod(sin(x * 12.9898 + z * 78.233) * 43758.5453, 1.0)
		var h2: float = fposmod(sin(x * 39.3468 + z * 11.135) * 24634.6345, 1.0)
		var h3: float = fposmod(sin(x * 73.156 + z * 52.235) * 13758.937, 1.0)
		mm.set_instance_custom_data(j, Color(h1, h2, h3, float(kind) / 4.0))
	return mm


static func _get_tree_material(lod: int) -> ShaderMaterial:
	var key: String = "tree%d" % lod
	if _materials.has(key):
		return _materials[key]
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(TREE_SHADER) as Shader
	if lod == 0:
		m.set_shader_parameter(&"lod_in_start", -2.0)
		m.set_shader_parameter(&"lod_in_end", -1.0)
		m.set_shader_parameter(&"lod_out_start", LOD0_OUT.x)
		m.set_shader_parameter(&"lod_out_end", LOD0_OUT.y)
		m.set_shader_parameter(&"leaf_breakup", 1.0)
	else:
		m.set_shader_parameter(&"lod_in_start", LOD0_OUT.x)
		m.set_shader_parameter(&"lod_in_end", LOD0_OUT.y)
		m.set_shader_parameter(&"lod_out_start", LOD1_OUT.x)
		m.set_shader_parameter(&"lod_out_end", LOD1_OUT.y)
		m.set_shader_parameter(&"leaf_breakup", 0.0)
		m.set_shader_parameter(&"wind_strength", 0.6)
	_materials[key] = m
	return m


static func _get_billboard_material() -> ShaderMaterial:
	if _materials.has("bb"):
		return _materials["bb"]
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(BILLBOARD_SHADER) as Shader
	m.set_shader_parameter(&"lod_in_start", LOD1_OUT.x)
	m.set_shader_parameter(&"lod_in_end", LOD1_OUT.y)
	m.set_shader_parameter(&"lod_out_start", LOD2_OUT.x)
	m.set_shader_parameter(&"lod_out_end", LOD2_OUT.y)
	var dims: PackedVector4Array = PackedVector4Array()
	var cols: PackedColorArray = PackedColorArray()
	for k: int in 4:
		var info: Array = KIND_INFO[k]
		dims.append(Vector4(float(info[1]), float(info[2]), float(info[3]), float(info[4])))
		cols.append(info[0])
	m.set_shader_parameter(&"kind_dims", dims)
	m.set_shader_parameter(&"kind_col", cols)
	m.set_shader_parameter(&"bark_col", BARK_SRGB)
	_materials["bb"] = m
	return m


static func _billboard_mesh() -> Mesh:
	if _meshes.has("bb"):
		return _meshes["bb"]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# the impostor is expanded in the vertex shader to the full crown size (<= 14 m * 1.45 scale)
	m.custom_aabb = AABB(Vector3(-12, -1, -12), Vector3(24, 24, 24))
	_meshes["bb"] = m
	return m


# ------------------------------------------------------------------------------------------- procedural trees
class _MeshAcc:
	var v: PackedVector3Array = PackedVector3Array()
	var nrm: PackedVector3Array = PackedVector3Array()
	var col: PackedColorArray = PackedColorArray()
	var uv2: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()

	func add_vertex(p: Vector3, n: Vector3, c: Color, canopy: float) -> int:
		v.append(p)
		nrm.append(n)
		col.append(c)
		uv2.append(Vector2(canopy, 0.0))
		return v.size() - 1

	func to_mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = nrm
		arrays[Mesh.ARRAY_COLOR] = col
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = idx
		var m: ArrayMesh = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return m


static var _ico_cache: Dictionary = {}


## Unit icosphere {v: PackedVector3Array, f: PackedInt32Array}
static func _icosphere(subdiv: int) -> Dictionary:
	if _ico_cache.has(subdiv):
		return _ico_cache[subdiv]
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	for i: int in verts.size():
		verts[i] = verts[i].normalized()
	var faces: Array[int] = [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6,
		7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for _s: int in subdiv:
		var mid: Dictionary = {}
		var nf: Array[int] = []
		for fi: int in range(0, faces.size(), 3):
			var a: int = faces[fi]
			var b: int = faces[fi + 1]
			var c: int = faces[fi + 2]
			var ab: int = _ico_mid(verts, mid, a, b)
			var bc: int = _ico_mid(verts, mid, b, c)
			var ca: int = _ico_mid(verts, mid, c, a)
			nf.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		faces = nf
	var out: Dictionary = {"v": PackedVector3Array(verts), "f": PackedInt32Array(faces)}
	_ico_cache[subdiv] = out
	return out


static func _ico_mid(verts: Array[Vector3], mid: Dictionary, a: int, b: int) -> int:
	var key: int = mini(a, b) * 100000 + maxi(a, b)
	if mid.has(key):
		return mid[key]
	verts.append(((verts[a] + verts[b]) * 0.5).normalized())
	mid[key] = verts.size() - 1
	return verts.size() - 1


static func _lin(c: Color) -> Color:
	return c.srgb_to_linear()


## Tapered cylinder from a to b (open ends), bark coloured, sway weight by height.
static func _add_branch(acc: _MeshAcc, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, total_h: float) -> void:
	var axis: Vector3 = (b - a).normalized()
	var ref: Vector3 = Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var u: Vector3 = axis.cross(ref).normalized()
	var w: Vector3 = axis.cross(u).normalized()
	var bark: Color = _lin(BARK_SRGB)
	var base: int = acc.v.size()
	for ring: int in 2:
		var c: Vector3 = a if ring == 0 else b
		var r: float = r0 if ring == 0 else r1
		var ao: float = clampf(0.55 + 0.45 * c.y / maxf(total_h * 0.35, 0.1), 0.55, 1.0)
		var sway: float = clampf(c.y / total_h, 0.0, 1.0)
		for s: int in sides:
			var ang: float = TAU * float(s) / float(sides)
			var d: Vector3 = u * cos(ang) + w * sin(ang)
			acc.add_vertex(c + d * r, d, Color(bark.r * ao, bark.g * ao, bark.b * ao, sway * 0.6), 0.0)
	for s: int in sides:
		var s1: int = (s + 1) % sides
		acc.idx.append_array([base + s, base + sides + s, base + s1, base + s1, base + sides + s, base + sides + s1])


## Displaced blob of leaves. crown_c: crown centre for the soft volumetric normal; ao by height in the crown.
static func _add_blob(acc: _MeshAcc, c: Vector3, radii: Vector3, subdiv: int, leaf: Color, crown_c: Vector3,
		crown_r: Vector3, total_h: float, seed: float, disp: float) -> void:
	var ico: Dictionary = _icosphere(subdiv)
	var iv: PackedVector3Array = ico["v"]
	var f: PackedInt32Array = ico["f"]
	var base: int = acc.v.size()
	for d: Vector3 in iv:
		var nz: float = sin(d.x * 5.1 + seed) * sin(d.y * 4.3 + seed * 1.7) * sin(d.z * 4.7 + seed * 0.6)
		var nz2: float = sin(d.x * 11.0 + d.z * 9.0 + seed * 3.0) * 0.5
		var p: Vector3 = c + Vector3(d.x * radii.x, d.y * radii.y, d.z * radii.z) * (1.0 + disp * (nz + nz2 * 0.4))
		var rel: Vector3 = (p - crown_c)
		var radial: Vector3 = Vector3(rel.x / crown_r.x, rel.y / crown_r.y, rel.z / crown_r.z).normalized()
		var n: Vector3 = (d * 0.5 + radial * 0.5).normalized()
		var hy: float = clampf((p.y - (crown_c.y - crown_r.y)) / (2.0 * crown_r.y), 0.0, 1.0)
		var outward: float = clampf(Vector3(rel.x / crown_r.x, rel.y / crown_r.y, rel.z / crown_r.z).length(), 0.0, 1.0)
		var ao: float = clampf(0.52 + 0.33 * hy + 0.25 * outward, 0.45, 1.08)
		var sway: float = clampf(0.55 + 0.45 * outward, 0.0, 1.0) * clampf(p.y / total_h + 0.3, 0.0, 1.0)
		acc.add_vertex(p, n, Color(leaf.r * ao, leaf.g * ao, leaf.b * ao, sway), 1.0)
	for i: int in range(0, f.size(), 3):
		acc.idx.append_array([base + f[i], base + f[i + 2], base + f[i + 1]])


## Cone (open bottom ring + skirt) for conifer tiers.
static func _add_cone(acc: _MeshAcc, y0: float, y1: float, r: float, sides: int, leaf: Color, total_h: float, seed: float) -> void:
	var base: int = acc.v.size()
	var tip: Vector3 = Vector3(0, y1, 0)
	var slope: float = r / maxf(y1 - y0, 0.01)
	for s: int in sides:
		var ang: float = TAU * float(s) / float(sides) + seed
		var rr: float = r * (0.88 + 0.24 * fposmod(sin(float(s) * 12.9898 + seed * 7.0) * 43758.5, 1.0))
		var d: Vector3 = Vector3(cos(ang), 0, sin(ang))
		var p: Vector3 = Vector3(d.x * rr, y0 - 0.25 * rr * 0.3, d.z * rr)
		var n: Vector3 = (d + Vector3(0, slope, 0)).normalized()
		var ao: float = clampf(0.6 + 0.4 * y0 / total_h, 0.5, 1.0)
		acc.add_vertex(p, n, Color(leaf.r * ao, leaf.g * ao, leaf.b * ao, clampf(y0 / total_h + 0.2, 0.0, 1.0)), 1.0)
	var ti: int = acc.add_vertex(tip, Vector3.UP, Color(leaf.r * 1.05, leaf.g * 1.05, leaf.b * 1.05, clampf(y1 / total_h, 0.0, 1.0)), 1.0)
	# underside centre (darker) closes the tier
	var ui: int = acc.add_vertex(Vector3(0, y0 + 0.2, 0), Vector3.DOWN, Color(leaf.r * 0.35, leaf.g * 0.35, leaf.b * 0.35, 0.3), 1.0)
	for s: int in sides:
		var s1: int = (s + 1) % sides
		acc.idx.append_array([base + s, ti, base + s1])
		acc.idx.append_array([base + s, base + s1, ui])


## Spruce: a dark core cone plus whorls of drooping branch sprays (closed jagged lozenges) whose tips hang below their
## base, so the silhouette is ragged and layered like a Norway / blue spruce. LOD0 ~560 tris, LOD1 ~150 tris.
static func _build_spruce(acc: _MeshAcc, lod: int, width: float, total_h: float, crown_bottom: float, leaf: Color,
		rng: RandomNumberGenerator) -> void:
	_add_branch(acc, Vector3.ZERO, Vector3(0, total_h * 0.92, 0), 0.28, 0.05, 6 if lod == 0 else 4, total_h)
	var crown_h: float = total_h - crown_bottom
	var r_base: float = width * 0.5
	# dense inner core so the gaps between sprays read as deep shade, never sky
	var core_leaf: Color = Color(leaf.r * 0.42, leaf.g * 0.45, leaf.b * 0.42)
	_add_cone(acc, crown_bottom + crown_h * 0.04, total_h, r_base * 0.5, 10 if lod == 0 else 6, core_leaf, total_h, 0.7)
	var whorls: int = 12 if lod == 0 else 6
	for t: int in whorls:
		var f: float = float(t) / float(whorls - 1)
		var y: float = crown_bottom + crown_h * (0.06 + 0.86 * pow(f, 0.92)) + rng.randf_range(-0.12, 0.12)
		var reach: float = r_base * pow(1.0 - f, 0.85) * rng.randf_range(0.9, 1.08) + 0.35
		var n_spr: int = int(round(lerpf(7.0, 3.0, f))) if lod == 0 else int(round(lerpf(5.0, 3.0, f)))
		var ph: float = rng.randf() * TAU
		for k: int in n_spr:
			var ang: float = ph + TAU * float(k) / float(n_spr) + rng.randf_range(-0.25, 0.25)
			var len_s: float = reach * rng.randf_range(0.85, 1.1)
			var droop: float = len_s * lerpf(0.42, 0.18, f) * rng.randf_range(0.8, 1.2)
			_add_spray(acc, Vector3(0, y, 0), ang, len_s, droop, maxf(len_s * 0.62, 0.5), leaf, total_h, f,
				rng.randf_range(0.88, 1.08))
	# leader
	_add_spray(acc, Vector3(0, total_h - 1.2, 0), 0.0, 0.01, -1.2, 0.35, leaf, total_h, 1.0, 1.05)


## One drooping branch spray from the trunk point a, azimuth ang: 8 triangles (upper ridge + lower keel), the tip
## hangs `droop` below a; the side points sag so the outline reads as a pointed, jagged fan.
static func _add_spray(acc: _MeshAcc, a: Vector3, ang: float, len_s: float, droop: float, w: float, leaf: Color,
		total_h: float, f: float, tint: float) -> void:
	var d: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
	var side: Vector3 = Vector3(-d.z, 0.0, d.x)
	var tip: Vector3 = a + d * len_s + Vector3(0, -droop, 0)
	var mid: Vector3 = a + d * (len_s * 0.5) + Vector3(0, -droop * 0.32, 0)
	var l1: Vector3 = mid + side * (w * 0.5) + Vector3(0, -w * 0.22, 0) - d * (len_s * 0.06)
	var r1: Vector3 = mid - side * (w * 0.5) + Vector3(0, -w * 0.22, 0) - d * (len_s * 0.06)
	var u1: Vector3 = mid + Vector3(0, w * 0.2, 0)
	var k1: Vector3 = mid + Vector3(0, -w * 0.3, 0)
	var sway: float = clampf(a.y / total_h + 0.15, 0.0, 1.0)
	var ao_in: float = clampf(0.45 + 0.25 * f, 0.4, 0.8)
	var ao_out: float = clampf(0.82 + 0.25 * f, 0.8, 1.1) * tint
	var up_n: Vector3 = (d * 0.6 + Vector3.UP * 0.8).normalized()
	var dn_n: Vector3 = (d * 0.6 + Vector3.DOWN * 0.7).normalized()
	var c_in: Color = Color(leaf.r * ao_in, leaf.g * ao_in, leaf.b * ao_in, sway * 0.6)
	var c_out: Color = Color(leaf.r * ao_out, leaf.g * ao_out, leaf.b * ao_out, sway)
	var c_dn: Color = Color(leaf.r * ao_out * 0.55, leaf.g * ao_out * 0.55, leaf.b * ao_out * 0.55, sway)
	var b: int = acc.v.size()
	acc.add_vertex(a, up_n, c_in, 1.0)                                            # 0
	acc.add_vertex(u1, up_n, c_out, 1.0)                                          # 1
	acc.add_vertex(l1, (side + up_n).normalized(), c_out, 1.0)                    # 2
	acc.add_vertex(r1, (-side + up_n).normalized(), c_out, 1.0)                   # 3
	acc.add_vertex(tip, (d + Vector3.UP * 0.2).normalized(), c_out * 1.04, 1.0)   # 4
	acc.add_vertex(a, dn_n, c_in, 1.0)                                            # 5
	acc.add_vertex(k1, dn_n, c_dn, 1.0)                                           # 6
	acc.add_vertex(l1, (side + dn_n).normalized(), c_dn, 1.0)                     # 7
	acc.add_vertex(r1, (-side + dn_n).normalized(), c_dn, 1.0)                    # 8
	acc.add_vertex(tip, (d + Vector3.DOWN * 0.2).normalized(), c_dn, 1.0)         # 9
	# winding: counter-clockwise seen from outside (Godot front faces = clockwise in screen space after the
	# _add_blob convention f[i], f[i+2], f[i+1]); the shader flips back-face normals so both read correctly.
	acc.idx.append_array([b + 0, b + 1, b + 2, b + 0, b + 3, b + 1, b + 1, b + 4, b + 2, b + 1, b + 3, b + 4])
	acc.idx.append_array([b + 5, b + 7, b + 6, b + 5, b + 6, b + 8, b + 6, b + 7, b + 9, b + 6, b + 9, b + 8])


## Procedural tree mesh. kind 0 oak, 1 maple, 2 honey locust, 3 conifer; lod 0 near, 1 mid.
static func get_tree_mesh(kind: int, lod: int) -> ArrayMesh:
	var key: String = "tree_%d_%d" % [kind, lod]
	if _meshes.has(key):
		return _meshes[key]
	var info: Array = KIND_INFO[kind]
	var leaf: Color = _lin(info[0])
	var width: float = float(info[1])
	var total_h: float = float(info[2])
	var crown_bottom: float = float(info[3]) * total_h
	var acc: _MeshAcc = _MeshAcc.new()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1869 + kind * 31
	if kind == 3:
		_build_spruce(acc, lod, width, total_h, crown_bottom, leaf, rng)
	else:
		var crown_c: Vector3 = Vector3(0, float(info[4]) * total_h, 0)
		var crown_r: Vector3 = Vector3(width * 0.5, (total_h - crown_bottom) * 0.5, width * 0.5)
		var trunk_top: Vector3 = Vector3(0, crown_bottom + 0.6, 0)
		var lean: Vector3 = Vector3(rng.randf_range(-0.25, 0.25), 0, rng.randf_range(-0.25, 0.25))
		_add_branch(acc, Vector3.ZERO, trunk_top + lean, 0.34 if kind == 0 else 0.27, 0.2, 7 if lod == 0 else 5, total_h)
		var nblob: int = [7, 6, 9][kind] if lod == 0 else [4, 3, 5][kind]
		var blob_scale: float = [0.5, 0.56, 0.38][kind] * (1.0 if lod == 0 else 1.18)
		var centres: Array[Vector3] = []
		# central mass + ring of lobes on an ellipsoid shell
		centres.append(crown_c + Vector3(0, crown_r.y * 0.12, 0))
		for b: int in nblob - 1:
			var ang: float = TAU * float(b) / float(nblob - 1) + rng.randf_range(-0.35, 0.35)
			var el: float = rng.randf_range(-0.25, 0.7)
			var shell: float = rng.randf_range(0.5, 0.68) if kind != 2 else rng.randf_range(0.6, 0.78)
			var dir: Vector3 = Vector3(cos(ang) * cos(el), sin(el), sin(ang) * cos(el))
			centres.append(crown_c + Vector3(dir.x * crown_r.x, dir.y * crown_r.y, dir.z * crown_r.z) * shell)
		var subdiv: int = 1 if lod == 0 else 0
		for bi: int in centres.size():
			var cc: Vector3 = centres[bi]
			var rr: float = blob_scale * rng.randf_range(0.85, 1.12)
			var radii: Vector3 = Vector3(crown_r.x * rr, crown_r.y * rr * 1.05, crown_r.z * rr)
			if bi == 0:
				radii *= 1.12
			if lod == 0 and bi > 0 and bi <= 5:
				# main limbs from the trunk top into the lobes (visible through the ragged silhouette)
				_add_branch(acc, trunk_top + lean * 0.8, trunk_top.lerp(cc, 0.75), 0.15, 0.07, 5, total_h)
			_add_blob(acc, cc, radii, subdiv, leaf, crown_c, crown_r, total_h, float(bi) * 2.17 + float(kind) * 5.0,
				0.16 if lod == 0 else 0.08)
	var mesh: ArrayMesh = acc.to_mesh()
	_meshes[key] = mesh
	return mesh


# ------------------------------------------------------------------------------------------------------- water
static func _build_water(root: Node3D) -> int:
	if not FileAccess.file_exists(INDEX_PATH):
		return 0
	var idx: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
	if not (idx is Dictionary):
		return 0
	var psb: GDScript = load(PSB_PATH) as GDScript
	var wn: Node3D = Node3D.new()
	wn.name = "Water"
	root.add_child(wn)
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(WATER_SHADER) as Shader
	var count: int = 0
	var chunks: Dictionary = (idx as Dictionary).get("chunks", {})
	for key: String in chunks.keys():
		var ent: Dictionary = chunks[key]
		if not ent.has("water"):
			continue
		var d: Dictionary = psb.call("read_mesh_file", DATA_DIR + String(ent["water"]["file"]))
		var mesh: ArrayMesh = psb.call("make_array_mesh", d)
		if mesh == null:
			continue
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "water_" + key
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 2600.0
		wn.add_child(mi)
		count += 1
	_build_pond_rims(wn, idx as Dictionary)
	return count


## Small landscaped ponds (e.g. Sinninger Pond at the Bell Tower, 45 m2): a ring of limestone boulders along the
## shoreline so the carved bed edge never reads as a raw hole. Boundary = water-mesh edges used by one triangle.
const POND_RIM_MAX_AREA: float = 1500.0


static func _build_pond_rims(wn: Node3D, idx: Dictionary) -> void:
	var small: Dictionary = {}  # water body index -> level_y
	for wb: Variant in idx.get("water", []):
		var w: Dictionary = wb
		if String(w.get("kind", "")) == "pond" and float(w.get("area_m2", 1e9)) <= POND_RIM_MAX_AREA:
			small[int(w.get("index", -1))] = float(w.get("level_y", 0.0))
	if small.is_empty():
		return
	var psb: GDScript = load(PSB_PATH) as GDScript
	var xf: Array[Transform3D] = []
	var cols: PackedColorArray = PackedColorArray()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 74331
	var chunks: Dictionary = idx.get("chunks", {})
	for key: String in chunks.keys():
		var ent: Dictionary = chunks[key]
		if not ent.has("water"):
			continue
		var d: Dictionary = psb.call("read_mesh_file", DATA_DIR + String(ent["water"]["file"]))
		if d.is_empty() or not d.has("col"):
			continue
		var pos: PackedVector3Array = d["pos"]
		var col: PackedByteArray = d["col"]
		var ind: PackedInt32Array = d["idx"]
		var edges: Dictionary = {}  # "a_b" (sorted rounded-position keys) -> [p, q, count]
		var keys: PackedStringArray = PackedStringArray()
		keys.resize(pos.size())
		for i: int in pos.size():
			keys[i] = "%d_%d" % [roundi(pos[i].x * 50.0), roundi(pos[i].z * 50.0)]
		for t: int in ind.size() / 3:
			var i0: int = ind[t * 3]
			if not small.has(int(col[i0 * 4])):
				continue
			for e: int in 3:
				var a_i: int = ind[t * 3 + e]
				var b_i: int = ind[t * 3 + (e + 1) % 3]
				var ka: String = keys[a_i]
				var kb: String = keys[b_i]
				var ek: String = ka + "|" + kb if ka < kb else kb + "|" + ka
				if edges.has(ek):
					(edges[ek] as Array)[2] = int((edges[ek] as Array)[2]) + 1
				else:
					edges[ek] = [pos[a_i], pos[b_i], 1]
		# the chunk border also yields single-use edges: skip edges lying on the 160 m chunk lines
		for ek: String in edges.keys():
			var e_a: Array = edges[ek]
			if int(e_a[2]) != 1:
				continue
			var p: Vector3 = e_a[0]
			var q: Vector3 = e_a[1]
			if _on_chunk_line(p, q):
				continue
			var seg: Vector3 = q - p
			var L: float = Vector2(seg.x, seg.z).length()
			var n_b: int = maxi(1, int(ceil(L / 0.75)))
			for k: int in n_b:
				var c: Vector3 = p + seg * ((float(k) + 0.5) / float(n_b))
				var sx: float = rng.randf_range(0.45, 0.85)
				var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(
					Vector3(sx, rng.randf_range(0.30, 0.55), sx * rng.randf_range(0.7, 1.2)))
				basis = Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.35)) * basis
				var gy: float = maxf(c.y, _terrain_h(c.x, c.z))
				xf.append(Transform3D(basis, Vector3(c.x + rng.randf_range(-0.15, 0.15), gy - 0.05, c.z + rng.randf_range(-0.15, 0.15))))
				var tone: float = rng.randf_range(0.82, 1.08)
				cols.append(Color(0.74 * tone, 0.70 * tone, 0.62 * tone))
	if xf.is_empty():
		return
	var rock: SphereMesh = SphereMesh.new()
	rock.radius = 0.5
	rock.height = 1.0
	rock.radial_segments = 7
	rock.rings = 4
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = rock
	mm.instance_count = xf.size()
	for i: int in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1)
	m.roughness = 0.92
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "PondRims"
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.visibility_range_end = 450.0
	wn.add_child(mmi)


static func _on_chunk_line(p: Vector3, q: Vector3) -> bool:
	for ax: int in [0, 2]:
		var a_v: float = p[ax] / CHUNK
		var b_v: float = q[ax] / CHUNK
		if absf(a_v - roundf(a_v)) < 0.0005 and absf(b_v - roundf(b_v)) < 0.0005 and roundf(a_v) == roundf(b_v):
			return true
	return false


# --------------------------------------------------------------------------------------------------- fountains
static func _terrain_h(x: float, z: float) -> float:
	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		var td: GDScript = load(TERRAIN_DATA_PATH) as GDScript
		if td != null:
			return float(td.call("height_at", x, z))
	return 0.0


static func _build_fountains(root: Node3D) -> int:
	var fn: Node3D = Node3D.new()
	fn.name = "Fountains"
	root.add_child(fn)
	var stone: StandardMaterial3D = StandardMaterial3D.new()
	stone.albedo_color = Color(0.80, 0.77, 0.70)
	stone.roughness = 0.8
	var water_mat: ShaderMaterial = ShaderMaterial.new()
	water_mat.shader = load(WATER_SHADER) as Shader
	water_mat.set_shader_parameter(&"shallow_color", Color(0.36, 0.52, 0.55))
	water_mat.set_shader_parameter(&"deep_color", Color(0.12, 0.26, 0.30))
	water_mat.set_shader_parameter(&"clarity", 0.6)
	for f: Dictionary in OWN_FOUNTAINS:
		var c: Vector2 = f["center"]
		var r: float = float(f["radius"])
		var hmax: float = -INF
		for k: int in 12:
			var a: float = TAU * float(k) / 12.0
			hmax = maxf(hmax, _terrain_h(c.x + cos(a) * r, c.y + sin(a) * r))
		hmax = maxf(hmax, _terrain_h(c.x, c.y))
		var node: Node3D = Node3D.new()
		node.name = String(f["name"]).replace(" ", "_")
		node.position = Vector3(c.x, hmax, c.y)
		fn.add_child(node)
		# basin wall (ring), floor, water, centre pedestal + bowl
		var wall: MeshInstance3D = MeshInstance3D.new()
		var ring: CylinderMesh = CylinderMesh.new()
		ring.top_radius = r
		ring.bottom_radius = r + 0.05
		ring.height = 1.0
		ring.radial_segments = 40
		wall.mesh = ring
		wall.material_override = stone
		wall.position = Vector3(0, 0.45 - 0.5, 0)
		node.add_child(wall)
		# inner cut: dark water body sits 0.12 below the rim; the wall cylinder is capped, so the water disc covers it
		var water: MeshInstance3D = MeshInstance3D.new()
		var disc: CylinderMesh = CylinderMesh.new()
		disc.top_radius = r - 0.32
		disc.bottom_radius = r - 0.32
		disc.height = 0.02
		disc.radial_segments = 40
		water.mesh = disc
		water.material_override = water_mat
		water.position = Vector3(0, 0.36, 0)
		node.add_child(water)
		var ped: MeshInstance3D = MeshInstance3D.new()
		var pm: CylinderMesh = CylinderMesh.new()
		pm.top_radius = 0.28
		pm.bottom_radius = 0.42
		pm.height = 1.1
		pm.radial_segments = 16
		ped.mesh = pm
		ped.material_override = stone
		ped.position = Vector3(0, 0.9, 0)
		node.add_child(ped)
		var bowl: MeshInstance3D = MeshInstance3D.new()
		var bm: CylinderMesh = CylinderMesh.new()
		bm.top_radius = 1.0
		bm.bottom_radius = 0.35
		bm.height = 0.35
		bm.radial_segments = 24
		bowl.mesh = bm
		bowl.material_override = stone
		bowl.position = Vector3(0, 1.55, 0)
		node.add_child(bowl)
	return OWN_FOUNTAINS.size()
