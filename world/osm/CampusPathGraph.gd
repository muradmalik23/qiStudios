extends RefCounted
## Campus pedestrian walk graph for NPC / life systems (docs/pve/requests/life_to_map_walk_graph.md).
##
## Baked offline by tools/map/bake_walk_graph.py from the same footway / sidewalk / crossing / steps lines and plaza
## surfaces that PedestrianSurfaceBuilder renders (data/purdue/paths/*). Files:
##   res://data/purdue/walk_graph.bin   "QWG1", u32 version, u32 node_count, u32 edge_count,
##                                      node_count * f32[3] (x, y=terrain, z), node_count * u8 kind, edge_count * i32[2]
##   res://data/purdue/walk_graph.json  {node_count, edge_count, poi: {id: {node, kind, name, building_code}}}
## No node lies inside a building footprint (elevated skywalk footprints included); footbridge nodes carry the deck
## height interpolated between the bridge ends. Static + cached: load once per process.

const BIN_PATH := "res://data/purdue/walk_graph.bin"
const META_PATH := "res://data/purdue/walk_graph.json"
const TERRAIN_DATA_PATH := "res://procgen/terrain/TerrainData.gd"

const KIND_FOOTWAY := 0
const KIND_SIDEWALK := 1
const KIND_CROSSWALK := 2
const KIND_PLAZA := 3
const KIND_STAIRS := 4

static var _graph: Dictionary = {}
static var _terrain: Script = null
static var _terrain_checked: bool = false
static var _last_build_ms: float = 0.0


## {nodes: PackedVector3Array, adj: Array[PackedInt32Array], kind: PackedByteArray, poi: Dictionary}
## Returns an empty-array graph (never null) when the baked files are missing.
static func get_walk_graph() -> Dictionary:
	if not _graph.is_empty():
		return _graph
	var t0: int = Time.get_ticks_usec()
	_graph = _load()
	_last_build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	return _graph


static func get_last_build_ms() -> float:
	return _last_build_ms


static func clear_cache() -> void:
	_graph = {}


## Terrain height (same planar-per-triangle surface the terrain mesh renders); 0.0 when TerrainData is unavailable.
static func get_ground_height(xz: Vector2) -> float:
	if not _terrain_checked:
		_terrain_checked = true
		if ResourceLoader.exists(TERRAIN_DATA_PATH):
			var scr: Script = load(TERRAIN_DATA_PATH) as Script
			if scr != null:
				var ok: Variant = scr.call(&"ensure_loaded")
				if ok == null or bool(ok):
					_terrain = scr
	if _terrain == null:
		return 0.0
	return float(_terrain.call(&"height_at", xz.x, xz.y))


## Nearest graph node to a world position (brute force over a coarse grid; fine for spawn-time queries).
static func nearest_node(pos: Vector3) -> int:
	var g: Dictionary = get_walk_graph()
	var nodes: PackedVector3Array = g.get("nodes", PackedVector3Array())
	var best: int = -1
	var bd: float = INF
	for i: int in nodes.size():
		var d: float = Vector2(nodes[i].x - pos.x, nodes[i].z - pos.z).length_squared()
		if d < bd:
			bd = d
			best = i
	return best


static func _empty() -> Dictionary:
	var adj: Array[PackedInt32Array] = []
	return {"nodes": PackedVector3Array(), "adj": adj, "kind": PackedByteArray(), "poi": {}}


static func _load() -> Dictionary:
	if not FileAccess.file_exists(BIN_PATH):
		push_warning("[CampusPathGraph] missing %s (run tools/map/bake_walk_graph.py)" % BIN_PATH)
		return _empty()
	var buf: PackedByteArray = FileAccess.get_file_as_bytes(BIN_PATH)
	if buf.size() < 16 or buf.slice(0, 4).get_string_from_ascii() != "QWG1":
		push_warning("[CampusPathGraph] bad header in %s" % BIN_PATH)
		return _empty()
	var n: int = buf.decode_u32(8)
	var ne: int = buf.decode_u32(12)
	var off: int = 16
	if buf.size() < off + n * 13 + ne * 8:
		push_warning("[CampusPathGraph] truncated %s" % BIN_PATH)
		return _empty()
	var fl: PackedFloat32Array = buf.slice(off, off + n * 12).to_float32_array()
	off += n * 12
	var nodes := PackedVector3Array()
	nodes.resize(n)
	for i: int in n:
		nodes[i] = Vector3(fl[i * 3], fl[i * 3 + 1], fl[i * 3 + 2])
	var kind: PackedByteArray = buf.slice(off, off + n)
	off += n
	var ed: PackedInt32Array = buf.slice(off, off + ne * 8).to_int32_array()
	# adjacency: count degrees, then fill
	var deg := PackedInt32Array()
	deg.resize(n)
	for e: int in ne:
		deg[ed[e * 2]] += 1
		deg[ed[e * 2 + 1]] += 1
	var adj: Array[PackedInt32Array] = []
	adj.resize(n)
	var fillc := PackedInt32Array()
	fillc.resize(n)
	for i: int in n:
		var p := PackedInt32Array()
		p.resize(deg[i])
		adj[i] = p
	for e: int in ne:
		var a: int = ed[e * 2]
		var b: int = ed[e * 2 + 1]
		adj[a][fillc[a]] = b
		fillc[a] += 1
		adj[b][fillc[b]] = a
		fillc[b] += 1
	var poi: Dictionary = {}
	if FileAccess.file_exists(META_PATH):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
		if meta is Dictionary:
			var src: Dictionary = (meta as Dictionary).get("poi", {})
			for id: String in src.keys():
				var p: Dictionary = src[id]
				var node: int = int(p.get("node", -1))
				if node < 0 or node >= n:
					continue
				poi[StringName(id)] = {
					"node": node,
					"kind": StringName(String(p.get("kind", "academic"))),
					"name": String(p.get("name", "")),
					"building_code": String(p.get("building_code", "")),
				}
	return {"nodes": nodes, "adj": adj, "kind": kind, "poi": poi}
