extends RefCounted
## TerrainData â€” the ONE runtime height source for the Purdue map (MAP team contract, docs/pve/map/PLAN.md Â§1).
## Static only (no class_name): use `const TerrainData := preload("res://procgen/terrain/TerrainData.gd")`.
##
## Data (baked by tools/map/bake_terrain.py, raw little-endian float32 world-Y, row-major j=+Z, i=+X):
##   res://data/purdue/terrain_h2m.bin  2 m grid over the campus bbox (+margin)
##   res://data/purdue/terrain_far.bin  32 m grid over the whole 10 km DEM tile (coincides with the 2 m grid
##                                       at shared sample points, so the near/far boundary is continuous)
##   res://data/purdue/terrain_meta.json origins / spacing / sizes / per-tile min-max / water levels / splat meta
## Thread-safe after ensure_loaded() (read-only arrays); ensure_loaded itself is guarded by a mutex.

const META_PATH := "res://data/purdue/terrain_meta.json"
const DATA_DIR := "res://data/purdue/"

static var _loaded: bool = false
static var _tried: bool = false
static var _mutex: Mutex = Mutex.new()
static var _meta: Dictionary = {}

static var _near: PackedFloat32Array = PackedFloat32Array()
static var _nx0: float = 0.0
static var _nz0: float = 0.0
static var _nsp: float = 2.0
static var _nw: int = 0
static var _nh: int = 0

static var _far: PackedFloat32Array = PackedFloat32Array()
static var _fx0: float = 0.0
static var _fz0: float = 0.0
static var _fsp: float = 32.0
static var _fw: int = 0
static var _fh: int = 0


static func ensure_loaded() -> bool:
	if _loaded:
		return true
	_mutex.lock()
	if not _loaded and not _tried:
		_tried = true
		_loaded = _load_all()
	_mutex.unlock()
	return _loaded


static func _load_all() -> bool:
	if not FileAccess.file_exists(META_PATH):
		push_warning("TerrainData: missing %s â€” flat ground fallback (y=0)" % META_PATH)
		return false
	var meta_v: Variant = JSON.parse_string(FileAccess.get_file_as_string(META_PATH))
	if not (meta_v is Dictionary):
		push_warning("TerrainData: bad terrain_meta.json")
		return false
	var meta: Dictionary = meta_v
	var n: Dictionary = meta.get("near", {})
	var f: Dictionary = meta.get("far", {})
	var near := _read_f32(DATA_DIR + str(n.get("file", "terrain_h2m.bin")))
	var far := _read_f32(DATA_DIR + str(f.get("file", "terrain_far.bin")))
	var nw := int(n.get("w", 0))
	var nh := int(n.get("h", 0))
	var fw := int(f.get("w", 0))
	var fh := int(f.get("h", 0))
	if near.size() != nw * nh or nw < 2 or nh < 2:
		push_warning("TerrainData: near grid size mismatch (%d vs %dx%d)" % [near.size(), nw, nh])
		return false
	if far.size() != fw * fh or fw < 2 or fh < 2:
		push_warning("TerrainData: far grid size mismatch â€” far terrain disabled")
		far = PackedFloat32Array()
		fw = 0
		fh = 0
	_meta = meta
	_near = near
	_nx0 = float(n.get("origin_x", 0.0))
	_nz0 = float(n.get("origin_z", 0.0))
	_nsp = float(n.get("spacing", 2.0))
	_nw = nw
	_nh = nh
	_far = far
	_fx0 = float(f.get("origin_x", 0.0))
	_fz0 = float(f.get("origin_z", 0.0))
	_fsp = float(f.get("spacing", 32.0))
	_fw = fw
	_fh = fh
	return true


static func _read_f32(path: String) -> PackedFloat32Array:
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		push_warning("TerrainData: cannot open %s" % path)
		return PackedFloat32Array()
	var bytes := fa.get_buffer(fa.get_length())
	fa.close()
	return bytes.to_float32_array()


## Height on the 2 m grid (per-triangle, diagonal (i,j)->(i+1,j+1)); outside it, the 32 m far grid; clamped at the far edge.
static func height_at(x: float, z: float) -> float:
	if not _loaded and not ensure_loaded():
		return 0.0
	var fi := (x - _nx0) / _nsp
	var fj := (z - _nz0) / _nsp
	if fi >= 0.0 and fj >= 0.0 and fi <= float(_nw - 1) and fj <= float(_nh - 1):
		return _bilinear(_near, _nw, _nh, fi, fj)
	if _fw > 0:
		return _bilinear(_far, _fw, _fh, (x - _fx0) / _fsp, (z - _fz0) / _fsp)
	return _bilinear(_near, _nw, _nh, fi, fj)


static func _bilinear(a: PackedFloat32Array, w: int, h: int, fi: float, fj: float) -> float:
	fi = clampf(fi, 0.0, float(w - 1))
	fj = clampf(fj, 0.0, float(h - 1))
	var i0 := mini(int(fi), w - 2)
	var j0 := mini(int(fj), h - 2)
	var tx := fi - float(i0)
	var tz := fj - float(j0)
	var k := j0 * w + i0
	var h00 := a[k]
	var h11 := a[k + w + 1]
	# Per-triangle (matches the rendered LOD0 mesh, the collision and the roads' clipping): every cell (i,j) is
	# split along the diagonal (i,j)->(i+1,j+1).
	if tx >= tz:
		var h10 := a[k + 1]
		return h00 + tx * (h10 - h00) + tz * (h11 - h10)
	var h01 := a[k + w]
	return h00 + tz * (h01 - h00) + tx * (h11 - h01)


static func normal_at(x: float, z: float) -> Vector3:
	var e := _nsp
	var hl := height_at(x - e, z)
	var hr := height_at(x + e, z)
	var hd := height_at(x, z - e)
	var hu := height_at(x, z + e)
	return Vector3(hl - hr, 2.0 * e, hd - hu).normalized()


## (min, max) world-Y under a closed XZ polygon: samples every vertex, every 2 m along each edge, and every
## 2 m grid point inside the polygon.
static func min_max_under_polygon(poly_xz: PackedVector2Array) -> Vector2:
	if poly_xz.is_empty():
		return Vector2.ZERO
	var lo := INF
	var hi := -INF
	var n := poly_xz.size()
	var bmin := poly_xz[0]
	var bmax := poly_xz[0]
	for k in n:
		var p := poly_xz[k]
		bmin = bmin.min(p)
		bmax = bmax.max(p)
		var q := poly_xz[(k + 1) % n]
		var seg_len := p.distance_to(q)
		var steps := maxi(1, int(ceil(seg_len / _nsp)))
		for s in steps:
			var pt := p.lerp(q, float(s) / float(steps))
			var y := height_at(pt.x, pt.y)
			lo = minf(lo, y)
			hi = maxf(hi, y)
	if n >= 3 and _loaded:
		var sp := _nsp
		var i0 := int(ceil((bmin.x - _nx0) / sp))
		var i1 := int(floor((bmax.x - _nx0) / sp))
		var j0 := int(ceil((bmin.y - _nz0) / sp))
		var j1 := int(floor((bmax.y - _nz0) / sp))
		# huge polygons: stride so we never test more than ~250k points
		var stride := maxi(1, int(ceil(sqrt(float(maxi(1, (i1 - i0 + 1) * (j1 - j0 + 1))) / 250000.0))))
		var j := j0
		while j <= j1:
			var z := _nz0 + float(j) * sp
			var i := i0
			while i <= i1:
				var x := _nx0 + float(i) * sp
				if Geometry2D.is_point_in_polygon(Vector2(x, z), poly_xz):
					var y := height_at(x, z)
					lo = minf(lo, y)
					hi = maxf(hi, y)
				i += stride
			j += stride
	return Vector2(lo, hi)


## 2 m grid rect in world XZ (Rect2.position = (min_x, min_z)).
static func get_bounds() -> Rect2:
	if not ensure_loaded():
		return Rect2()
	return Rect2(_nx0, _nz0, float(_nw - 1) * _nsp, float(_nh - 1) * _nsp)


# ---------------------------------------------------------------------------------------------------------------
# Extra read-only accessors (used by TerrainStreamer / tests; safe for other workers to read).

static func is_loaded() -> bool:
	return _loaded


static func get_meta_dict() -> Dictionary:
	ensure_loaded()
	return _meta


## Rect of the far (32 m) grid in world XZ â€” terrain exists (no void) everywhere inside it.
static func get_far_bounds() -> Rect2:
	if not ensure_loaded() or _fw == 0:
		return get_bounds()
	return Rect2(_fx0, _fz0, float(_fw - 1) * _fsp, float(_fh - 1) * _fsp)


static func get_near_grid() -> Dictionary:
	ensure_loaded()
	return {"data": _near, "origin": Vector2(_nx0, _nz0), "spacing": _nsp, "w": _nw, "h": _nh}


static func get_far_grid() -> Dictionary:
	ensure_loaded()
	return {"data": _far, "origin": Vector2(_fx0, _fz0), "spacing": _fsp, "w": _fw, "h": _fh}


## Raw near-grid sample (clamped indices). For exact mesh/collision construction.
static func near_sample(i: int, j: int) -> float:
	if not _loaded:
		return 0.0
	return _near[clampi(j, 0, _nh - 1) * _nw + clampi(i, 0, _nw - 1)]


## Water level (world Y) recorded by the bake for an OSM water id ("way/â€¦"), or NAN if unknown.
static func water_level(osm_id: String) -> float:
	ensure_loaded()
	for w in _meta.get("water", []):
		if str(w.get("id", "")) == osm_id:
			return float(w.get("level_y", NAN))
	return NAN
