extends RefCounted
## PedestrianSurfaceBuilder — draped walkways, plazas, parking lots and sports pitches (MAP walkways worker).
##
## Static only, no class_name:  `preload("res://procgen/roads/PedestrianSurfaceBuilder.gd").build(parent)`.
## Data: res://data/purdue/paths/ (baked by tools/map/bake_paths.py). Every pedestrian polygon in the bbox is
## unioned offline (footways/sidewalks/paths/cycleways/steps + pedestrian areas + plazas), road surfaces and building
## footprints are subtracted, and the union is split into DISJOINT material regions, so nothing here overlaps:
##   paving_concrete / paving_brick / paving_asphalt / paving_dirt / paving_steps / edging   (layer 2, lift 0.04)
##   parking / pitch                                                                       (layer 1, lift 0.03)
##   parking_lines / pitch_lines                                                           (layer 4, lift 0.06)
## Edging (limestone / brick band) exists only on the outer boundary of the union, never across joins or plazas.
## Meshes are pre-draped onto data/purdue/terrain_h2m.bin (= TerrainData.height_at) and clipped to its 2 m cells.
## One MeshInstance3D per (draped group, 160 m chunk) from the merged bake (fallback: per layer), with visibility ranges; no collision (terrain collision is the floor).

const DATA_DIR: String = "res://data/purdue/paths/"
const INDEX_PATH: String = "res://data/purdue/paths/index.json"
const SHADER_PATH: String = "res://shaders/paving_surface.gdshader"

## layer -> [kind, draped layer, vis_end_m, vis_margin_m, base_color, alt_color]
const LAYER_STYLE: Dictionary = {
	"paving_concrete": [0, 2.0, 750.0, 120.0, Color(0.76, 0.74, 0.70), Color(0.66, 0.64, 0.60)],
	"paving_brick": [1, 2.0, 650.0, 100.0, Color(0.58, 0.27, 0.19), Color(0.44, 0.20, 0.15)],
	"paving_asphalt": [2, 2.0, 750.0, 120.0, Color(0.27, 0.27, 0.28), Color(0.22, 0.22, 0.23)],
	"paving_dirt": [3, 2.0, 500.0, 80.0, Color(0.47, 0.39, 0.29), Color(0.38, 0.32, 0.24)],
	"paving_steps": [4, 2.0, 450.0, 80.0, Color(0.72, 0.70, 0.66), Color(0.64, 0.62, 0.58)],
	"edging": [5, 2.0, 400.0, 80.0, Color(1, 1, 1), Color(1, 1, 1)],
	"parking": [6, 1.0, 1000.0, 150.0, Color(0.25, 0.25, 0.26), Color(0.19, 0.19, 0.20)],
	"pitch": [8, 1.0, 1200.0, 150.0, Color(1, 1, 1), Color(1, 1, 1)],
	"parking_lines": [7, 2.5, 320.0, 60.0, Color(0.92, 0.92, 0.88), Color(0.70, 0.70, 0.66)],
	"pitch_lines": [7, 2.5, 450.0, 80.0, Color(0.95, 0.95, 0.93), Color(0.80, 0.80, 0.78)],
}

static var _index: Dictionary = {}
static var _materials: Dictionary = {}
static var _last_stats: Dictionary = {}


static func clear_cache() -> void:
	_index = {}
	_materials = {}


static func get_last_stats() -> Dictionary:
	return _last_stats.duplicate(true)


static func load_index() -> Dictionary:
	if not _index.is_empty():
		return _index
	if not FileAccess.file_exists(INDEX_PATH):
		push_warning("[PedestrianSurfaceBuilder] missing %s (run tools/map/bake_paths.py)" % INDEX_PATH)
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
	if v is Dictionary:
		_index = v
	return _index


## Reads one PSB1 mesh file. Returns {pos:PackedVector3Array, nrm:PackedVector3Array, col:PackedByteArray, idx:PackedInt32Array}.
static func read_mesh_file(path: String) -> Dictionary:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var buf: PackedByteArray = f.get_buffer(f.get_length())
	f.close()
	if buf.size() < 16 or buf.slice(0, 4).get_string_from_ascii() != "PSB1":
		push_warning("[PedestrianSurfaceBuilder] bad mesh file " + path)
		return {}
	var vc: int = buf.decode_u32(4)
	var ic: int = buf.decode_u32(8)
	var flags: int = buf.decode_u32(12)
	var o: int = 16
	var out: Dictionary = {}
	out["pos"] = buf.slice(o, o + vc * 12).to_vector3_array()
	o += vc * 12
	out["nrm"] = buf.slice(o, o + vc * 12).to_vector3_array()
	o += vc * 12
	if (flags & 1) != 0:
		out["col"] = buf.slice(o, o + vc * 4)
		o += vc * 4
	out["idx"] = buf.slice(o, o + ic * 4).to_int32_array()
	return out


static func make_array_mesh(d: Dictionary) -> ArrayMesh:
	if d.is_empty() or (d["idx"] as PackedInt32Array).is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d["pos"]
	arrays[Mesh.ARRAY_NORMAL] = d["nrm"]
	arrays[Mesh.ARRAY_INDEX] = d["idx"]
	var fmt: int = 0
	if d.has("col"):
		arrays[Mesh.ARRAY_CUSTOM0] = d["col"]
		fmt = Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
	return m


static func get_material(layer_name: String) -> ShaderMaterial:
	if _materials.has(layer_name):
		return _materials[layer_name]
	var style: Array = LAYER_STYLE.get(layer_name, LAYER_STYLE["paving_concrete"])
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	mat.set_shader_parameter(&"kind", int(style[0]))
	mat.set_shader_parameter(&"draped_layer", float(style[1]))
	mat.set_shader_parameter(&"fade_start_m", float(style[2]) * 0.8)
	mat.set_shader_parameter(&"fade_end_m", float(style[2]))
	mat.set_shader_parameter(&"base_color", style[4])
	mat.set_shader_parameter(&"alt_color", style[5])
	mat.render_priority = int(style[1])
	_materials[layer_name] = mat
	return mat


## Merged chunk meshes (bake_paths.merge_chunk_layers): one mesh per (chunk x draped group), CUSTOM0.a = layer slot.
## group -> draped layer (render priority / depth pull); every layer in a group shares it.
const MERGED_GROUP_LAYER: Dictionary = {"ground": 1.0, "paving": 2.0, "lines": 2.5}


static func get_merged_material(group: String, slots: Array) -> ShaderMaterial:
	var key: String = "__merged_" + group
	if _materials.has(key):
		return _materials[key]
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(SHADER_PATH) as Shader
	var kinds: PackedInt32Array = PackedInt32Array()
	var base: PackedVector3Array = PackedVector3Array()
	var alt: PackedVector3Array = PackedVector3Array()
	var fade: PackedFloat32Array = PackedFloat32Array()
	for i: int in 10:
		var st: Array = LAYER_STYLE.get(String(slots[i]) if i < slots.size() else "", LAYER_STYLE["paving_concrete"])
		kinds.append(int(st[0]))
		var c0: Color = (st[4] as Color).srgb_to_linear()
		var c1: Color = (st[5] as Color).srgb_to_linear()
		base.append(Vector3(c0.r, c0.g, c0.b))
		alt.append(Vector3(c1.r, c1.g, c1.b))
		fade.append(float(st[2]))
	var dl: float = float(MERGED_GROUP_LAYER.get(group, 2.0))
	mat.set_shader_parameter(&"use_layer_tab", true)
	mat.set_shader_parameter(&"kind_tab", kinds)
	mat.set_shader_parameter(&"base_tab", base)
	mat.set_shader_parameter(&"alt_tab", alt)
	mat.set_shader_parameter(&"fade_end_tab", fade)
	mat.set_shader_parameter(&"draped_layer", dl)
	mat.render_priority = int(dl)
	_materials[key] = mat
	return mat


## Builds from the merged meshes (<= 3 MeshInstance3D per chunk). Returns [instances, tris].
static func _build_merged(root: Node3D, idx: Dictionary) -> Array:
	var merged: Dictionary = idx.get("merged", {})
	var slots: Array = idx.get("merged_slots", [])
	var n_inst: int = 0
	var n_tris: int = 0
	var group_nodes: Dictionary = {}
	for g: String in MERGED_GROUP_LAYER.keys():
		var gn: Node3D = Node3D.new()
		gn.name = g
		root.add_child(gn)
		group_nodes[g] = gn
	for key: String in merged.keys():
		var ent: Dictionary = merged[key]
		for g: String in ent.keys():
			if not group_nodes.has(g):
				continue
			var info: Dictionary = ent[g]
			var d: Dictionary = read_mesh_file(DATA_DIR + String(info.get("file", "")))
			var mesh: ArrayMesh = make_array_mesh(d)
			if mesh == null:
				continue
			var vis: float = 0.0
			for ln: Variant in info.get("layers", []):
				vis = maxf(vis, float((LAYER_STYLE.get(String(ln), [0, 0, 750.0]) as Array)[2]))
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = "%s_%s" % [g, key]
			mi.mesh = mesh
			mi.material_override = get_merged_material(g, slots)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visibility_range_end = vis + 130.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			(group_nodes[g] as Node3D).add_child(mi)
			n_inst += 1
			n_tris += (d["idx"] as PackedInt32Array).size() / 3
	return [n_inst, n_tris]


static func build(parent: Node3D) -> Node3D:
	var t0: int = Time.get_ticks_usec()
	var root: Node3D = Node3D.new()
	root.name = "PedestrianSurfaces"
	var idx: Dictionary = load_index()
	var chunks: Dictionary = idx.get("chunks", {})
	var n_inst: int = 0
	var n_tris: int = 0
	if idx.has("merged") and (idx.get("merged_slots", []) as Array).size() == 10:
		var r: Array = _build_merged(root, idx)
		n_inst = int(r[0])
		n_tris = int(r[1])
		chunks = {}  # per-layer path skipped (merged meshes cover every layer)
	var layer_nodes: Dictionary = {}
	for layer_name: String in (LAYER_STYLE.keys() if not chunks.is_empty() else []):
		var ln: Node3D = Node3D.new()
		ln.name = layer_name
		root.add_child(ln)
		layer_nodes[layer_name] = ln
	for key: String in chunks.keys():
		var ent: Dictionary = chunks[key]
		for layer_name: String in ent.keys():
			if not LAYER_STYLE.has(layer_name):
				continue  # water etc. are built by GreenspaceBuilder
			var info: Dictionary = ent[layer_name]
			var d: Dictionary = read_mesh_file(DATA_DIR + String(info.get("file", "")))
			var mesh: ArrayMesh = make_array_mesh(d)
			if mesh == null:
				continue
			var style: Array = LAYER_STYLE[layer_name]
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = "%s_%s" % [layer_name, key]
			mi.mesh = mesh
			mi.material_override = get_material(layer_name)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			# per-fragment ordered-dither fade in the shader (fade_end_m = style[2]); the node range only culls
			# whole chunks once every fragment is already gone (chunk half-diagonal 113 m + margin)
			mi.visibility_range_end = float(style[2]) + 130.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			(layer_nodes[layer_name] as Node3D).add_child(mi)
			n_inst += 1
			n_tris += (d["idx"] as PackedInt32Array).size() / 3
	var n_fb: int = _build_footbridges(root)
	_last_stats = {"instances": n_inst, "tris": n_tris, "footbridges": n_fb,
		"ms": float(Time.get_ticks_usec() - t0) / 1000.0}
	print("[PedestrianSurfaceBuilder] ", JSON.stringify(_last_stats))
	if parent != null and root.get_parent() == null:
		parent.add_child(root)
	return root


# --------------------------------------------------------------------------------------------- footbridges
const FOOTBRIDGE_PATH: String = "res://data/purdue/paths/footbridges.json"
const DECK_THICK: float = 0.4
const RAIL_H: float = 1.07


## Pedestrian bridge decks from footbridges.json (bake_paths.py): concrete deck slab with fascia, steel railings
## (posts <= 2 m, top + mid rail) and trimesh collision on layer 1. Returns the number of bridges built.
static func _build_footbridges(root: Node3D) -> int:
	if not FileAccess.file_exists(FOOTBRIDGE_PATH):
		return 0
	var js: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOOTBRIDGE_PATH))
	if typeof(js) != TYPE_DICTIONARY:
		return 0
	var bridges: Array = (js as Dictionary).get("bridges", [])
	if bridges.is_empty():
		return 0
	var node: Node3D = Node3D.new()
	node.name = "Footbridges"
	root.add_child(node)
	var deck_mat: StandardMaterial3D = StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.60, 0.58, 0.55)
	deck_mat.roughness = 0.9
	var rail_mat: StandardMaterial3D = StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.13, 0.14, 0.15)
	rail_mat.metallic = 0.6
	rail_mat.roughness = 0.45
	var n: int = 0
	for b: Variant in bridges:
		var bd: Dictionary = b
		var pts_a: Array = bd.get("pts", [])
		if pts_a.size() < 2:
			continue
		var pts: PackedVector3Array = PackedVector3Array()
		for q: Variant in pts_a:
			var qa: Array = q
			pts.append(Vector3(float(qa[0]), float(qa[1]), float(qa[2])))
		var c: Vector3 = (pts[0] + pts[pts.size() - 1]) * 0.5
		var mesh: ArrayMesh = _footbridge_mesh(pts, float(bd.get("width", 2.0)), c, deck_mat, rail_mat)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "fb_" + String(bd.get("id", str(n))).replace("/", "_")
		mi.mesh = mesh
		mi.position = c
		mi.visibility_range_end = 900.0
		var sb: StaticBody3D = StaticBody3D.new()
		sb.name = "Collision"
		sb.collision_layer = 0x01
		sb.collision_mask = 0x00
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.name = "CollisionShape3D"
		cs.shape = mesh.create_trimesh_shape()
		sb.add_child(cs)
		mi.add_child(sb)
		node.add_child(mi)
		n += 1
	return n


static func _fb_box(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, hw: float, h0: float, h1: float) -> void:
	# prism from a to b: half-width hw along side, from a.y + h0 to a.y + h1 (all four long faces + end caps)
	var up: Vector3 = Vector3.UP
	var c: Array[Vector3] = [
		a + side * hw + up * h0, a - side * hw + up * h0, a - side * hw + up * h1, a + side * hw + up * h1,
		b + side * hw + up * h0, b - side * hw + up * h0, b - side * hw + up * h1, b + side * hw + up * h1]
	var faces: Array = [[3, 2, 6, 7], [0, 4, 5, 1], [0, 3, 7, 4], [1, 5, 6, 2], [0, 1, 2, 3], [4, 7, 6, 5]]
	for f: Variant in faces:
		var fa: Array = f
		var p0: Vector3 = c[fa[0]]
		var p1: Vector3 = c[fa[1]]
		var p2: Vector3 = c[fa[2]]
		var p3: Vector3 = c[fa[3]]
		var nrm: Vector3 = (p1 - p0).cross(p2 - p0).normalized()
		# outward normal = -nrm; Godot front faces are clockwise seen from outside -> p0, p1, p2 / p0, p2, p3
		# (the old p0, p2, p1 order rendered every slab inside-out: dark/light bands on the deck)
		st.set_normal(-nrm)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p2)
		st.add_vertex(p0)
		st.add_vertex(p2)
		st.add_vertex(p3)


static func _footbridge_mesh(pts: PackedVector3Array, width: float, origin: Vector3, deck_mat: Material,
		rail_mat: Material) -> ArrayMesh:
	var hw: float = width * 0.5
	var deck: SurfaceTool = SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail: SurfaceTool = SurfaceTool.new()
	rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last_post: float = -100.0
	var run: float = 0.0
	for i: int in pts.size() - 1:
		var a: Vector3 = pts[i] - origin
		var b: Vector3 = pts[i + 1] - origin
		var d: Vector3 = Vector3(b.x - a.x, 0.0, b.z - a.z)
		if d.length() < 0.01:
			continue
		var side: Vector3 = Vector3(-d.z, 0.0, d.x).normalized()
		# deck slab (top at the polyline Y), overlapping 2 cm to hide joints
		var dn: Vector3 = d.normalized() * 0.02
		_fb_box(deck, a - dn, b + dn, side, hw, -DECK_THICK, 0.0)
		for sgn: float in [-1.0, 1.0]:
			var off: Vector3 = side * (hw - 0.06) * sgn
			_fb_box(rail, a + off, b + off, side, 0.03, RAIL_H - 0.06, RAIL_H)   # top rail
			_fb_box(rail, a + off, b + off, side, 0.015, 0.48, 0.52)              # mid rail
			_fb_box(deck, a + side * (hw - 0.09) * sgn - dn, b + side * (hw - 0.09) * sgn + dn, side, 0.09, 0.0, 0.12)  # curb
		if run - last_post >= 1.9 or i == 0:
			for sgn2: float in [-1.0, 1.0]:
				var pp: Vector3 = a + side * (hw - 0.06) * sgn2
				var dd: Vector3 = d.normalized() * 0.035
				_fb_box(rail, pp - dd, pp + dd, side, 0.035, 0.0, RAIL_H)
			last_post = run
		run += d.length()
	var e: Vector3 = pts[pts.size() - 1] - origin
	var e0: Vector3 = pts[pts.size() - 2] - origin
	var de: Vector3 = Vector3(e.x - e0.x, 0.0, e.z - e0.z).normalized()
	var se: Vector3 = Vector3(-de.z, 0.0, de.x)
	for sgn3: float in [-1.0, 1.0]:
		var pe: Vector3 = e + se * (hw - 0.06) * sgn3
		_fb_box(rail, pe - de * 0.035, pe + de * 0.035, se, 0.035, 0.0, RAIL_H)
	var mesh: ArrayMesh = deck.commit()
	deck.clear()
	mesh.surface_set_material(0, deck_mat)
	mesh = rail.commit(mesh)
	mesh.surface_set_material(1, rail_mat)
	return mesh
