extends Node3D
## TerrainStreamer — continuous real-elevation terrain for the whole Purdue map (MAP terrain worker).
##
##   static func build(parent: Node3D) -> Node3D    returns the "Terrain" node (caller adds it to the tree)
##   static func prime(root: Node, pos: Vector3)    synchronous visual + collision priming around pos
##   static func register_hole(poly_xz)             cut a world-XZ polygon out of the terrain (render discard +
##                                                  HeightMapShape NaN holes).  Nodes entering the tree with meta
##                                                  `terrain_hole_xz` (PackedVector2Array, world XZ) register automatically.
##
## Visuals (GPU-displaced CDLOD quadtree, nothing is meshed at runtime):
##   * The 2 m height grid (TerrainData) is uploaded once as an RF texture.  ONE shared 64x64-cell patch mesh is
##     instanced per quadtree leaf; the vertex shader texelFetch()es the exact grid sample for every vertex, so
##     shared border vertices of neighbouring patches are bit-identical (no seams).  Leaves: 128 m @2 m (LOD0,
##     within ~450 m of the camera), 256 m @4 m (~900 m), 512 m @8 m (~1.8 km), 1024 m @16 m beyond.  Every patch has
##     vertical skirts (depth = its spacing) so LOD transitions never show cracks.  LOD0 triangles use the diagonal
##     (i,j)->(i+1,j+1), identical to TerrainData.height_at and the roads' clipping.
##   * Far terrain: always-loaded CPU mesh from the 32 m far grid over the full 10 km DEM tile (hole = 2 m grid
##     rect; boundary samples coincide exactly) + a horizon apron out to 30 km, so there is never a void edge.
## Collision: HeightMapShape3D tiles (128 m, 65x65 samples, uniform scale 2) within COLLISION_RADIUS of EVERY member
## of group "player", children of the StaticBody3D "CampusApronStaticBody" (created under parent if missing).
## Budget: <= MAX_COLLISION_PER_FRAME tile builds per frame (~0.3 ms each); the visual quadtree reselect is ~0.1 ms.

const TerrainData := preload("res://procgen/terrain/TerrainData.gd")
const SELF_PATH := "res://procgen/terrain/TerrainStreamer.gd"
const SHADER_PATH := "res://shaders/terrain_campus.gdshader"
const SPLAT_PATH := "res://data/purdue/ground_splat.bin"
const TEX_DIR := "res://assets/textures/cc0_photogrammetry/"

const PATCH_CELLS := 64
const LOD_LEVELS := 4                 # 0..3 -> 2, 4, 8, 16 m spacing
const SPLIT_K := 1.75                 # node splits while camera distance < SPLIT_K * node size
const RESELECT_MOVE_M := 4.0
const COLLISION_RADIUS := 200.0
const COLLISION_KEEP_RADIUS := 280.0
const COL_TILE_CELLS := 64            # 128 m tiles
const MAX_COLLISION_PER_FRAME := 2
const FAR_CHUNK_CELLS := 64
const APRON_FLAT_M := 2500.0         # apron keeps the DEM edge height this far out (matches height_at's edge clamp)
const APRON_MID_M := 6000.0
const APRON_OUTER_M := 30000.0

static var _patch_mesh: ArrayMesh = null
static var _holes: Array = []          # PackedVector2Array (world XZ) per hole
static var _instances: Array = []      # WeakRef -> live streamers

const HOLE_META := &"terrain_hole_xz"
const MAX_HOLE_EDGES := 32

var _near_mat: ShaderMaterial
var _far_mat: ShaderMaterial
var _hole_mat: ShaderMaterial = null  # _near_mat variant compiled with TERRAIN_HOLES (patches over a hole only)
var _hole_rect := Rect2()             # union bounds of all holes (world XZ); size 0 = none
var _patch_root: Node3D
var _far_root: Node3D
var _apron_body: StaticBody3D
var _patches: Dictionary = {}         # Vector3i(ix, iz, level) -> MeshInstance3D
var _col_tiles: Dictionary = {}       # Vector2i -> CollisionShape3D
var _last_sel_pos: Vector3 = Vector3(INF, INF, INF)
var _extra_collision_points: Array = []  # primed positions kept until a player shows up near them

var _n_origin: Vector2
var _n_sp: float = 2.0
var _n_w: int = 0
var _n_h: int = 0
var _roots_x: int = 0
var _roots_z: int = 0
var _minmax: Array = []               # per level: [PackedFloat32Array mins, PackedFloat32Array maxs, nx, nz]
var _stats: Dictionary = {"patches": 0, "collision_tiles": 0, "select_us": 0, "collision_us": 0}


static func build(parent: Node3D) -> Node3D:
	TerrainData.ensure_loaded()
	var script: Script = load(SELF_PATH)
	var n: Node3D = script.new()
	n.name = "Terrain"
	n.call("_setup", parent)
	return n


static func prime(root: Node, pos: Vector3) -> void:
	if root == null:
		return
	var t: Node = null
	if root.has_method("_prime_at"):
		t = root
	else:
		t = root.find_child("Terrain", true, false)
	if t != null and t.has_method("_prime_at"):
		t.call("_prime_at", pos)


## Cut a world-XZ polygon out of the terrain: the render discards fragments inside it and the collision tiles
## get NaN (no-collision) samples so no terrain triangle overlapping it remains (removed region <= polygon + ~2.9 m;
## the owner is expected to provide its own floor/apron there).  Idempotent.
static func register_hole(poly: PackedVector2Array) -> void:
	if poly.size() < 3:
		return
	for h in _holes:
		if h == poly:
			return
	_holes.append(poly)
	var alive: Array = []
	for w in _instances:
		var t: Object = (w as WeakRef).get_ref()
		if t != null:
			alive.append(w)
			t.call("_apply_holes")
	_instances = alive


static func get_holes() -> Array:
	return _holes.duplicate()


func get_stats() -> Dictionary:
	_stats["patches"] = _patches.size()
	_stats["collision_tiles"] = _col_tiles.size()
	return _stats.duplicate()


## Capture-tool hooks (tools/map/capture_tour.gd): synchronous visual LOD selection around `pos`.
func prime_at_position(pos: Vector3) -> void:
	_update_visual(pos)


func force_update_streaming(pos: Vector3, _sync: bool = true) -> void:
	_update_visual(pos)


var _cam_override: Camera3D = null


func set_capture_camera(cam: Camera3D) -> void:
	_cam_override = cam


# ------------------------------------------------------------------------------------------------------- setup
func _setup(parent: Node3D) -> void:
	if not TerrainData.ensure_loaded():
		push_warning("TerrainStreamer: no terrain data — nothing built")
		return
	var g: Dictionary = TerrainData.get_near_grid()
	_n_origin = g["origin"]
	_n_sp = g["spacing"]
	_n_w = g["w"]
	_n_h = g["h"]
	var root_size := float(PATCH_CELLS) * _n_sp * float(1 << (LOD_LEVELS - 1))
	_roots_x = int(ceil(float(_n_w - 1) * _n_sp / root_size))
	_roots_z = int(ceil(float(_n_h - 1) * _n_sp / root_size))
	_build_minmax_pyramid()
	_apron_body = _find_or_make_apron(parent)
	_make_materials()
	if _patch_mesh == null:
		_patch_mesh = _make_patch_mesh()
	_patch_root = Node3D.new()
	_patch_root.name = "Patches"
	add_child(_patch_root)
	_far_root = Node3D.new()
	_far_root.name = "FarTerrain"
	add_child(_far_root)
	_build_far_terrain()
	_instances.append(weakref(self))
	if not _holes.is_empty():
		_apply_holes()


func _find_or_make_apron(parent: Node3D) -> StaticBody3D:
	if parent == null:
		return null
	var b := parent.get_node_or_null("CampusApronStaticBody") as StaticBody3D
	if b == null:
		b = StaticBody3D.new()
		b.name = "CampusApronStaticBody"
		b.collision_layer = 1
		b.collision_mask = 0
		parent.add_child(b)
	return b


func _build_minmax_pyramid() -> void:
	var meta: Dictionary = TerrainData.get_meta_dict()
	var t: Dictionary = meta.get("tiles", {})
	var nx := int(t.get("nx", 0))
	var nz := int(t.get("nz", 0))
	var mins := PackedFloat32Array(t.get("min", []))
	var maxs := PackedFloat32Array(t.get("max", []))
	if nx == 0 or mins.size() != nx * nz:
		# fallback: global min/max
		var nm: Dictionary = meta.get("near", {})
		nx = _roots_x << (LOD_LEVELS - 1)
		nz = _roots_z << (LOD_LEVELS - 1)
		mins = PackedFloat32Array(); mins.resize(nx * nz); mins.fill(float(nm.get("y_min", -50.0)))
		maxs = PackedFloat32Array(); maxs.resize(nx * nz); maxs.fill(float(nm.get("y_max", 50.0)))
	_minmax = [[mins, maxs, nx, nz]]
	for level in range(1, LOD_LEVELS):
		var prev: Array = _minmax[level - 1]
		var pnx: int = prev[2]
		var pnz: int = prev[3]
		var cnx := (pnx + 1) / 2
		var cnz := (pnz + 1) / 2
		var cmin := PackedFloat32Array(); cmin.resize(cnx * cnz); cmin.fill(INF)
		var cmax := PackedFloat32Array(); cmax.resize(cnx * cnz); cmax.fill(-INF)
		var pmin: PackedFloat32Array = prev[0]
		var pmax: PackedFloat32Array = prev[1]
		for j in pnz:
			for i in pnx:
				var ci := (j / 2) * cnx + (i / 2)
				cmin[ci] = minf(cmin[ci], pmin[j * pnx + i])
				cmax[ci] = maxf(cmax[ci], pmax[j * pnx + i])
		_minmax.append([cmin, cmax, cnx, cnz])


func _node_minmax(level: int, ix: int, iz: int) -> Vector2:
	var m: Array = _minmax[level]
	if ix < 0 or iz < 0 or ix >= int(m[2]) or iz >= int(m[3]):
		return Vector2(-40.0, 40.0)
	var k := iz * int(m[2]) + ix
	return Vector2((m[0] as PackedFloat32Array)[k], (m[1] as PackedFloat32Array)[k])


func _make_materials() -> void:
	var shader: Shader = load(SHADER_PATH)
	_near_mat = ShaderMaterial.new()
	_near_mat.shader = shader
	var ng: Dictionary = TerrainData.get_near_grid()
	var fg: Dictionary = TerrainData.get_far_grid()
	var near_img := Image.create_from_data(int(ng["w"]), int(ng["h"]), false, Image.FORMAT_RF,
		(ng["data"] as PackedFloat32Array).to_byte_array())
	var near_tex := ImageTexture.create_from_image(near_img)
	_near_mat.set_shader_parameter("height_near", near_tex)
	_near_mat.set_shader_parameter("near_origin", ng["origin"])
	_near_mat.set_shader_parameter("near_spacing", float(ng["spacing"]))
	_near_mat.set_shader_parameter("near_size", Vector2(float(ng["w"]), float(ng["h"])))
	if int(fg["w"]) > 1:
		var far_img := Image.create_from_data(int(fg["w"]), int(fg["h"]), false, Image.FORMAT_RF,
			(fg["data"] as PackedFloat32Array).to_byte_array())
		_near_mat.set_shader_parameter("height_far", ImageTexture.create_from_image(far_img))
		_near_mat.set_shader_parameter("far_origin", fg["origin"])
		_near_mat.set_shader_parameter("far_spacing", float(fg["spacing"]))
		_near_mat.set_shader_parameter("far_size", Vector2(float(fg["w"]), float(fg["h"])))
	var splat_meta: Dictionary = TerrainData.get_meta_dict().get("splat", {})
	_bind_lod_textures()
	if not splat_meta.is_empty() and FileAccess.file_exists(SPLAT_PATH):
		var sw := int(splat_meta.get("w", 0))
		var sh := int(splat_meta.get("h", 0))
		var bytes := FileAccess.get_file_as_bytes(SPLAT_PATH)
		if sw > 0 and bytes.size() == sw * sh * 4:
			var simg := Image.create_from_data(sw, sh, false, Image.FORMAT_RGBA8, bytes)
			simg.generate_mipmaps()
			_near_mat.set_shader_parameter("splat_map", ImageTexture.create_from_image(simg))
			_near_mat.set_shader_parameter("splat_origin", Vector2(float(splat_meta["origin_x"]), float(splat_meta["origin_z"])))
			var px := float(splat_meta.get("px_m", 2.0))
			_near_mat.set_shader_parameter("splat_extent", Vector2(float(sw) * px, float(sh) * px))
			_near_mat.set_shader_parameter("has_splat", true)
			# vector road/walk mesh coverage (R8, same grid): grass under the meshes near the camera
			var lines_path := SPLAT_PATH.get_base_dir().path_join(str(splat_meta.get("lines", "")))
			if splat_meta.has("lines") and FileAccess.file_exists(lines_path):
				var lbytes := FileAccess.get_file_as_bytes(lines_path)
				if lbytes.size() == sw * sh:
					var limg := Image.create_from_data(sw, sh, false, Image.FORMAT_R8, lbytes)
					_near_mat.set_shader_parameter("splat_lines", ImageTexture.create_from_image(limg))
					_near_mat.set_shader_parameter("has_lines", true)
	var tex_ok := true
	for pair in [["grass_albedo", "campus_turf/campus_turf_albedo.png"], ["grass_normal", "campus_turf/campus_turf_normal_gl.png"],
			["paving_albedo", "campus_concrete_paver/campus_concrete_paver_albedo.png"],
			["asphalt_albedo", "wet_asphalt/wet_asphalt_albedo.png"]]:
		var p: String = TEX_DIR + str(pair[1])
		if ResourceLoader.exists(p):
			_near_mat.set_shader_parameter(str(pair[0]), load(p))
		else:
			tex_ok = false
	_near_mat.set_shader_parameter("has_textures", tex_ok)
	_near_mat.set_shader_parameter("displace", true)
	_far_mat = _near_mat.duplicate() as ShaderMaterial
	_far_mat.set_shader_parameter("displace", false)


func _bind_lod_textures() -> void:
	# Conservative coarse-LOD heights (tools/map/bake_terrain.py write_lod): LOD1..3 triangles never rise above the
	# 2 m surface, so draped roads/walks stay visible at distance.  Missing file -> plain point-sampled LODs.
	var lod_meta: Dictionary = TerrainData.get_meta_dict().get("lod", {})
	var levels: Array = lod_meta.get("levels", [])
	var path := "res://data/purdue/" + str(lod_meta.get("file", "terrain_lod.bin"))
	if levels.size() < 3 or not FileAccess.file_exists(path):
		return
	var bytes := FileAccess.get_file_as_bytes(path)
	var names := ["height_lod1", "height_lod2", "height_lod3"]
	for k in 3:
		var lv: Dictionary = levels[k]
		var w := int(lv.get("w", 0))
		var h := int(lv.get("h", 0))
		var off := int(lv.get("offset_floats", 0)) * 4
		if w <= 0 or off + w * h * 4 > bytes.size():
			push_warning("TerrainStreamer: bad terrain_lod.bin")
			return
		var img := Image.create_from_data(w, h, false, Image.FORMAT_RF, bytes.slice(off, off + w * h * 4))
		_near_mat.set_shader_parameter(names[k], ImageTexture.create_from_image(img))
	_near_mat.set_shader_parameter("has_lod", true)


static func _make_patch_mesh() -> ArrayMesh:
	var n := PATCH_CELLS
	var row := n + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in row:
		for i in row:
			verts.append(Vector3(i, 0, j))
	for j in n:
		for i in n:
			var a := j * row + i
			var b := a + 1
			var c := a + row + 1
			var d := a + row
			# diagonal (i,j)->(i+1,j+1); clockwise seen from +Y (Godot front face)
			idx.append_array([a, b, c, a, c, d])
	# skirts: duplicate each border vertex 3 units (= 3x patch spacing after scaling) down; both windings.
	# Deep enough to hide the step against a neighbour whose conservative LOD heights are lowered (terrain_lod.bin).
	var edges: Array = []
	var e0 := PackedInt32Array(); var e1 := PackedInt32Array(); var e2 := PackedInt32Array(); var e3 := PackedInt32Array()
	for k in row:
		e0.append(k)                      # j = 0
		e1.append(n * row + k)            # j = n
		e2.append(k * row)                # i = 0
		e3.append(k * row + n)            # i = n
	edges = [e0, e1, e2, e3]
	for e in edges:
		var base := verts.size()
		for k in (e as PackedInt32Array).size():
			var v: Vector3 = verts[e[k]]
			verts.append(Vector3(v.x, -3.0, v.z))
		for k in (e as PackedInt32Array).size() - 1:
			var t0: int = e[k]
			var t1: int = e[k + 1]
			var s0 := base + k
			var s1 := base + k + 1
			idx.append_array([t0, t1, s1, t0, s1, s0, t0, s1, t1, t0, s0, s1])
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _build_far_terrain() -> void:
	var fg: Dictionary = TerrainData.get_far_grid()
	var fw: int = fg["w"]
	var fh: int = fg["h"]
	if fw < 2:
		return
	var data: PackedFloat32Array = fg["data"]
	var fo: Vector2 = fg["origin"]
	var fsp: float = fg["spacing"]
	var nb: Rect2 = TerrainData.get_bounds()
	# far cells fully inside the near rect are skipped (near patches cover them)
	var hole_i0 := int(round((nb.position.x - fo.x) / fsp))
	var hole_j0 := int(round((nb.position.y - fo.y) / fsp))
	var hole_i1 := int(round((nb.end.x - fo.x) / fsp))
	var hole_j1 := int(round((nb.end.y - fo.y) / fsp))
	var cj := 0
	while cj < fh - 1:
		var ci := 0
		while ci < fw - 1:
			var i_end := mini(ci + FAR_CHUNK_CELLS, fw - 1)
			var j_end := mini(cj + FAR_CHUNK_CELLS, fh - 1)
			var verts := PackedVector3Array()
			var idx := PackedInt32Array()
			var cols := i_end - ci + 1
			var mn := INF
			var mx := -INF
			for j in range(cj, j_end + 1):
				for i in range(ci, i_end + 1):
					var y := data[j * fw + i]
					mn = minf(mn, y)
					mx = maxf(mx, y)
					verts.append(Vector3(fo.x + float(i) * fsp, y, fo.y + float(j) * fsp))
			for j in range(cj, j_end):
				for i in range(ci, i_end):
					if i >= hole_i0 and i < hole_i1 and j >= hole_j0 and j < hole_j1:
						continue
					var a := (j - cj) * cols + (i - ci)
					idx.append_array([a, a + 1, a + cols + 1, a, a + cols + 1, a + cols])
			if idx.size() > 0:
				_add_static_mesh(verts, idx, "FarChunk_%d_%d" % [ci, cj])
			ci = i_end
		cj = mini(cj + FAR_CHUNK_CELLS, fh - 1)
		if cj >= fh - 1:
			break
	_build_apron(data, fw, fh, fo, fsp)


func _build_apron(data: PackedFloat32Array, fw: int, fh: int, fo: Vector2, fsp: float) -> void:
	# perimeter of the far grid, clockwise-ish: north edge W->E, east edge N->S, south edge E->W, west edge S->N
	var pts := PackedVector3Array()
	for i in fw:
		pts.append(Vector3(fo.x + i * fsp, data[i], fo.y))
	for j in range(1, fh):
		pts.append(Vector3(fo.x + (fw - 1) * fsp, data[j * fw + fw - 1], fo.y + j * fsp))
	for i in range(fw - 2, -1, -1):
		pts.append(Vector3(fo.x + i * fsp, data[(fh - 1) * fw + i], fo.y + (fh - 1) * fsp))
	for j in range(fh - 2, 0, -1):
		pts.append(Vector3(fo.x, data[j * fw], fo.y + j * fsp))
	var n := pts.size()
	var mean := 0.0
	for p in pts:
		mean += p.y
	mean /= float(n)
	var center := Vector3(fo.x + (fw - 1) * fsp * 0.5, 0.0, fo.y + (fh - 1) * fsp * 0.5)
	var x_max := fo.x + (fw - 1) * fsp
	var z_max := fo.y + (fh - 1) * fsp
	var verts := PackedVector3Array()
	verts.resize(n * 4)
	for k in n:
		var p: Vector3 = pts[k]
		# extrude perpendicular to the DEM edge (corners diagonal): the first ring keeps the exact edge height, which is
		# what TerrainData.height_at() returns beyond the far grid (edge clamp) -> far-LOD content placed outside the DEM
		# tile (e.g. downtown Lafayette east of x=2656) sits on the rendered apron.
		var d := Vector3(0.0, 0.0, 0.0)
		if p.x <= fo.x + 0.5:
			d.x = -1.0
		elif p.x >= x_max - 0.5:
			d.x = 1.0
		if p.z <= fo.y + 0.5:
			d.z = -1.0
		elif p.z >= z_max - 0.5:
			d.z = 1.0
		if d.length_squared() < 0.5:
			d = Vector3(p.x - center.x, 0.0, p.z - center.z)
		d = d.normalized()
		# smooth the outer ring heights along the perimeter so the apron does not echo grid noise
		var acc := 0.0
		for o in range(-6, 7):
			acc += pts[(k + o + n) % n].y
		var smooth := acc / 13.0
		verts[k] = p
		verts[n + k] = Vector3(p.x + d.x * APRON_FLAT_M, p.y, p.z + d.z * APRON_FLAT_M)
		verts[2 * n + k] = Vector3(p.x + d.x * APRON_MID_M, lerpf(smooth, mean, 0.5) - 3.0, p.z + d.z * APRON_MID_M)
		verts[3 * n + k] = Vector3(p.x + d.x * APRON_OUTER_M, mean - 60.0, p.z + d.z * APRON_OUTER_M)
	var idx := PackedInt32Array()
	for ring in 3:
		for k in n:
			var a := ring * n + k
			var b := ring * n + (k + 1) % n
			var c := (ring + 1) * n + (k + 1) % n
			var d2 := (ring + 1) * n + k
			idx.append_array([a, b, c, a, c, d2, a, c, b, a, d2, c])
	var mi := _add_static_mesh(verts, idx, "HorizonApron")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_static_mesh(verts: PackedVector3Array, idx: PackedInt32Array, nm: String) -> MeshInstance3D:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = m
	mi.material_override = _far_mat
	_far_root.add_child(mi)
	return mi


# ---------------------------------------------------------------------------------------------- runtime update
func _ready() -> void:
	set_process(true)
	set_physics_process(true)
	var tree := get_tree()
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)
	# hole owners already in the tree (built before the terrain)
	var bt: Node = tree.root.find_child("BellTowerHero", true, false)
	if bt != null:
		_on_node_added(bt)


func _on_node_added(n: Node) -> void:
	if n.has_meta(HOLE_META):
		var v: Variant = n.get_meta(HOLE_META)
		if v is PackedVector2Array:
			register_hole(v)
		elif v is Array:
			register_hole(PackedVector2Array(v))


func _apply_holes() -> void:
	if _near_mat == null:
		return
	var edges: Array = []
	var rect := Rect2()
	var first := true
	for h in _holes:
		var poly: PackedVector2Array = h
		for k in poly.size():
			var a: Vector2 = poly[k]
			var b: Vector2 = poly[(k + 1) % poly.size()]
			if edges.size() < MAX_HOLE_EDGES:
				edges.append(Vector4(a.x, a.y, b.x, b.y))
			if first:
				rect = Rect2(a, Vector2.ZERO)
				first = false
			else:
				rect = rect.expand(a)
	if edges.size() >= MAX_HOLE_EDGES:
		push_warning("TerrainStreamer: more than %d hole edges, extra holes are not rendered" % MAX_HOLE_EDGES)
	_hole_rect = rect
	if _hole_mat == null:
		var base: Shader = _near_mat.shader
		var variant := Shader.new()
		variant.code = base.code.replace("shader_type spatial;", "shader_type spatial;\n#define TERRAIN_HOLES")
		_hole_mat = ShaderMaterial.new()
		_hole_mat.shader = variant
		for u in base.get_shader_uniform_list():
			var un: StringName = StringName(u["name"])
			_hole_mat.set_shader_parameter(un, _near_mat.get_shader_parameter(un))
	var packed := PackedVector4Array()
	for k in MAX_HOLE_EDGES:
		packed.append(edges[k] if k < edges.size() else Vector4.ZERO)
	_hole_mat.set_shader_parameter("hole_edges", packed)
	_hole_mat.set_shader_parameter("hole_edge_count", edges.size())
	_hole_mat.set_shader_parameter("hole_bounds", Vector4(rect.position.x, rect.position.y, rect.end.x, rect.end.y))
	for key in _patches.keys():
		(_patches[key] as MeshInstance3D).material_override = _patch_material(key)
	# rebuild the collision tiles touching a hole now (no frame without terrain elsewhere in the tile)
	var tile_m := float(COL_TILE_CELLS) * _n_sp
	var grow := rect.grow(2.0 * _n_sp + 1.0)
	for key in _col_tiles.keys():
		var tr := Rect2(_n_origin.x + float(key.x) * tile_m, _n_origin.y + float(key.y) * tile_m, tile_m, tile_m)
		if tr.intersects(grow, true):
			(_col_tiles[key] as CollisionShape3D).queue_free()
			_col_tiles[key] = _make_collision_tile(key)


func _patch_material(key: Vector3i) -> ShaderMaterial:
	if _hole_mat == null or _holes.is_empty():
		return _near_mat
	var size := _n_sp * float(1 << key.z) * float(PATCH_CELLS)
	var pr := Rect2(_n_origin.x + float(key.x) * size, _n_origin.y + float(key.y) * size, size, size)
	return _hole_mat if pr.intersects(_hole_rect.grow(0.5), true) else _near_mat


## NaN (Jolt cNoCollisionValue) the samples needed so no triangle of this tile overlapping a hole survives:
## per overlapping triangle (cell diagonal (i,j)->(i+1,j+1), as everywhere else) the vertex nearest the hole centre.
func _cut_holes(md: PackedFloat32Array, i0: int, j0: int, n: int) -> void:
	var tile_rect := Rect2(_n_origin.x + float(i0) * _n_sp, _n_origin.y + float(j0) * _n_sp,
		float(n - 1) * _n_sp, float(n - 1) * _n_sp)
	for h in _holes:
		var poly: PackedVector2Array = h
		var hr := Rect2(poly[0], Vector2.ZERO)
		var c := Vector2.ZERO
		for q in poly:
			hr = hr.expand(q)
			c += q
		c /= float(poly.size())
		if not tile_rect.intersects(hr, true):
			continue
		var ci0 := maxi(int(floor((hr.position.x - tile_rect.position.x) / _n_sp)) - 1, 0)
		var ci1 := mini(int(floor((hr.end.x - tile_rect.position.x) / _n_sp)) + 1, n - 2)
		var cj0 := maxi(int(floor((hr.position.y - tile_rect.position.y) / _n_sp)) - 1, 0)
		var cj1 := mini(int(floor((hr.end.y - tile_rect.position.y) / _n_sp)) + 1, n - 2)
		for cj in range(cj0, cj1 + 1):
			for ci in range(ci0, ci1 + 1):
				var p00 := tile_rect.position + Vector2(float(ci), float(cj)) * _n_sp
				var p10 := p00 + Vector2(_n_sp, 0.0)
				var p11 := p00 + Vector2(_n_sp, _n_sp)
				var p01 := p00 + Vector2(0.0, _n_sp)
				var idx00 := cj * n + ci
				for tri in [[p00, p10, p11, idx00, idx00 + 1, idx00 + n + 1], [p00, p11, p01, idx00, idx00 + n + 1, idx00 + n]]:
					var tp := PackedVector2Array([tri[0], tri[1], tri[2]])
					var ov: Array = Geometry2D.intersect_polygons(tp, poly)
					var area := 0.0
					for op in ov:
						area += absf(_poly_area(op))
					if area < 1e-4:
						continue
					if is_nan(md[tri[3]]) or is_nan(md[tri[4]]) or is_nan(md[tri[5]]):
						continue
					var best := 0
					for v in range(1, 3):
						if (tri[v] as Vector2).distance_squared_to(c) < (tri[best] as Vector2).distance_squared_to(c):
							best = v
					md[tri[3 + best]] = NAN


static func _poly_area(p: PackedVector2Array) -> float:
	var a := 0.0
	for k in p.size():
		var u: Vector2 = p[k]
		var w: Vector2 = p[(k + 1) % p.size()]
		a += u.x * w.y - w.x * u.y
	return a * 0.5


func _focus_position() -> Variant:
	if _cam_override != null and is_instance_valid(_cam_override) and _cam_override.is_inside_tree():
		return _cam_override.global_position
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null and cam.is_inside_tree():
			return cam.global_position
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node3D and (p as Node3D).is_inside_tree():
				return (p as Node3D).global_position
	return null


func _process(_dt: float) -> void:
	var fp: Variant = _focus_position()
	if fp == null:
		return
	var pos: Vector3 = fp
	if pos.distance_squared_to(_last_sel_pos) >= RESELECT_MOVE_M * RESELECT_MOVE_M:
		_update_visual(pos)


func _physics_process(_dt: float) -> void:
	_update_collision(_collision_points(), MAX_COLLISION_PER_FRAME)


func _prime_at(pos: Vector3) -> void:
	_update_visual(pos)
	_extra_collision_points.append(pos)
	_update_collision(_collision_points(), 1 << 20)


func _update_visual(cam: Vector3) -> void:
	if _patch_root == null:
		return
	var t0 := Time.get_ticks_usec()
	_last_sel_pos = cam
	var want := {}
	for rz in _roots_z:
		for rx in _roots_x:
			_visit(LOD_LEVELS - 1, rx, rz, cam, want)
	for key in _patches.keys():
		if not want.has(key):
			var mi: MeshInstance3D = _patches[key]
			mi.queue_free()
			_patches.erase(key)
	for key in want.keys():
		if not _patches.has(key):
			_patches[key] = _make_patch(key)
	_stats["select_us"] = Time.get_ticks_usec() - t0


func _visit(level: int, ix: int, iz: int, cam: Vector3, out: Dictionary) -> void:
	var size := float(PATCH_CELLS) * _n_sp * float(1 << level)
	var x0 := _n_origin.x + float(ix) * size
	var z0 := _n_origin.y + float(iz) * size
	# patches beyond the grid (only possible for partial roots) are skipped
	if x0 >= _n_origin.x + float(_n_w - 1) * _n_sp - 0.01 or z0 >= _n_origin.y + float(_n_h - 1) * _n_sp - 0.01:
		return
	var mm := _node_minmax(level, ix, iz)
	var dx := maxf(0.0, maxf(x0 - cam.x, cam.x - (x0 + size)))
	var dz := maxf(0.0, maxf(z0 - cam.z, cam.z - (z0 + size)))
	var dy := maxf(0.0, maxf(mm.x - cam.y, cam.y - mm.y))
	var d := sqrt(dx * dx + dy * dy + dz * dz)
	if level > 0 and d < SPLIT_K * size:
		for c in 4:
			_visit(level - 1, ix * 2 + (c & 1), iz * 2 + (c >> 1), cam, out)
	else:
		out[Vector3i(ix, iz, level)] = true


func _make_patch(key: Vector3i) -> MeshInstance3D:
	var level := key.z
	var s := _n_sp * float(1 << level)
	var size := s * float(PATCH_CELLS)
	var mm := _node_minmax(level, key.x, key.y)
	var mi := MeshInstance3D.new()
	mi.name = "P%d_%d_%d" % [level, key.x, key.y]
	mi.mesh = _patch_mesh
	mi.material_override = _patch_material(key)
	mi.position = Vector3(_n_origin.x + float(key.x) * size, 0.0, _n_origin.y + float(key.y) * size)
	mi.scale = Vector3(s, s, s)
	mi.custom_aabb = AABB(Vector3(0.0, mm.x / s - 3.5, 0.0), Vector3(float(PATCH_CELLS), (mm.y - mm.x) / s + 4.0, float(PATCH_CELLS)))
	_patch_root.add_child(mi)
	return mi


# ------------------------------------------------------------------------------------------------- collision
var _stream_cs_ref: WeakRef = null  # cached campus ChunkStreamer3D (temporary stream foci)


func _collision_points() -> Array:
	var pts: Array = []
	if is_inside_tree():
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node3D and (p as Node3D).is_inside_tree():
				pts.append((p as Node3D).global_position)
	# primed points are honoured until a player is within range of them
	var keep: Array = []
	for e in _extra_collision_points:
		var covered := false
		for p in pts:
			if Vector2(p.x - e.x, p.z - e.z).length() < COLLISION_RADIUS * 0.5:
				covered = true
		if not covered:
			keep.append(e)
	_extra_collision_points = keep
	pts.append_array(keep)
	# temporary stream foci (ChunkStreamer3D.request_stream_focus, e.g. Match CityBus pre-stream)
	var cs: Object = _stream_cs_ref.get_ref() if _stream_cs_ref != null else null
	if (cs == null or not is_instance_valid(cs)) and is_inside_tree():
		cs = get_tree().get_first_node_in_group(&"campus_chunk_streamer")
		_stream_cs_ref = weakref(cs) if cs != null else null
	if cs != null and is_instance_valid(cs) and cs.has_method(&"get_stream_focus_points"):
		var fv: Variant = cs.call(&"get_stream_focus_points")
		if fv is PackedVector3Array:
			for f: Vector3 in (fv as PackedVector3Array):
				pts.append(Vector3(f.x, 0.0, f.y))
	return pts


func _update_collision(points: Array, budget: int) -> void:
	if _apron_body == null or points.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var tile_m := float(COL_TILE_CELLS) * _n_sp
	var ntx := (_n_w - 1) / COL_TILE_CELLS
	var ntz := (_n_h - 1) / COL_TILE_CELLS
	var want: Array = []          # [dist, Vector2i]
	var keep := {}
	for p in points:
		var pp: Vector3 = p
		var i0 := int(floor((pp.x - COLLISION_KEEP_RADIUS - _n_origin.x) / tile_m))
		var i1 := int(floor((pp.x + COLLISION_KEEP_RADIUS - _n_origin.x) / tile_m))
		var j0 := int(floor((pp.z - COLLISION_KEEP_RADIUS - _n_origin.y) / tile_m))
		var j1 := int(floor((pp.z + COLLISION_KEEP_RADIUS - _n_origin.y) / tile_m))
		for j in range(maxi(j0, 0), mini(j1, ntz - 1) + 1):
			for i in range(maxi(i0, 0), mini(i1, ntx - 1) + 1):
				var rx0 := _n_origin.x + float(i) * tile_m
				var rz0 := _n_origin.y + float(j) * tile_m
				var dx := maxf(0.0, maxf(rx0 - pp.x, pp.x - (rx0 + tile_m)))
				var dz := maxf(0.0, maxf(rz0 - pp.z, pp.z - (rz0 + tile_m)))
				var d := sqrt(dx * dx + dz * dz)
				var key := Vector2i(i, j)
				if d <= COLLISION_KEEP_RADIUS:
					keep[key] = true
				if d <= COLLISION_RADIUS and not _col_tiles.has(key):
					want.append([d, key])
	for key in _col_tiles.keys():
		if not keep.has(key):
			var cs: CollisionShape3D = _col_tiles[key]
			cs.queue_free()
			_col_tiles.erase(key)
	want.sort_custom(func(a, b): return a[0] < b[0])
	var built := 0
	for w in want:
		if built >= budget:
			break
		var key: Vector2i = w[1]
		if _col_tiles.has(key):
			continue
		_col_tiles[key] = _make_collision_tile(key)
		built += 1
	if built > 0:
		_stats["collision_us"] = Time.get_ticks_usec() - t0


func _make_collision_tile(key: Vector2i) -> CollisionShape3D:
	var g: Dictionary = TerrainData.get_near_grid()
	var data: PackedFloat32Array = g["data"]
	var n := COL_TILE_CELLS + 1
	var i0 := key.x * COL_TILE_CELLS
	var j0 := key.y * COL_TILE_CELLS
	var md := PackedFloat32Array()
	md.resize(n * n)
	var inv := 1.0 / _n_sp
	var k := 0
	for j in n:
		var row := (j0 + j) * _n_w + i0
		for i in n:
			md[k] = data[row + i] * inv
			k += 1
	if not _holes.is_empty():
		_cut_holes(md, i0, j0, n)
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = md
	var cs := CollisionShape3D.new()
	cs.name = "TerrainCol_%d_%d" % [key.x, key.y]
	cs.shape = shape
	var tile_m := float(COL_TILE_CELLS) * _n_sp
	var world_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(_n_sp, _n_sp, _n_sp)),
		Vector3(_n_origin.x + (float(key.x) + 0.5) * tile_m, 0.0, _n_origin.y + (float(key.y) + 0.5) * tile_m))
	if _apron_body.is_inside_tree():
		cs.transform = _apron_body.global_transform.affine_inverse() * world_xf
	else:
		cs.transform = _apron_body.transform.affine_inverse() * world_xf
	_apron_body.add_child(cs)
	return cs
