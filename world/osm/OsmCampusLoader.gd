class_name OsmCampusLoader
extends RefCounted

const OSM_JSON_PATH: String = "res://data/purdue/campus_osm.json"
## Pre-2026 456-building core-campus file, used only if the full bake is missing.
const LEGACY_OSM_JSON_PATH: String = "res://world/osm/purdue_osm_1to1.json"
const TERRAIN_DATA_PATH: String = "res://procgen/terrain/TerrainData.gd"
const CHUNK_SIZE_M: float = 160.0
const FLAGSHIP_WALKABLE_CODES: Array[String] = ["BHEE", "MSEE", "KNOY", "WALC", "LWSN", "HOVD", "ELLT", "PMU", "BELL"]
const CODE_ALIASES: Dictionary = {"UH": "UNIV", "LMBS": "DUDL", "COREC": "CREC"}

const _NEARBY_BUILDING_MARGIN_M: float = 8.0
const _ROAD_CHUNK_EXTRA_MARGIN_M: float = 4.0
const _WALKWAY_CHUNK_EXTRA_MARGIN_M: float = 2.0
const _PORTAL_TARGET_WIDTH_M: float = 2.80
const _PORTAL_MIN_WIDTH_M: float = 1.80
const _PORTAL_BELL_WIDTH_M: float = 2.60
const _PORTAL_HEIGHT_M: float = 3.20
const _PORTAL_DEPTH_M: float = 0.45
const _PORTAL_END_PIER_M: float = 0.25
const _PORTAL_MIN_GAP_M: float = 0.60

static var _loaded: bool = false
static var _origin_info: Dictionary = {}
static var _bounds_rect: Rect2 = Rect2()
static var _summary_counts: Dictionary = {}
static var _buildings: Array[Dictionary] = []
static var _buildings_by_code: Dictionary = {}
static var _buildings_by_id: Dictionary = {}
static var _flagship_buildings: Array[Dictionary] = []
static var _all_flagship_portals: Array[Dictionary] = []
static var _portals_by_code: Dictionary = {}
static var _roads: Array[Dictionary] = []
static var _walkways: Array[Dictionary] = []
static var _plazas: Array[Dictionary] = []
static var _chunks: Dictionary = {}
static var _non_empty_chunks: Array[Vector2i] = []
static var _areas: Array[Dictionary] = []
static var _trees: PackedVector2Array = PackedVector2Array()
static var _water_lines: Array[Dictionary] = []
static var _aeroway_lines: Array[Dictionary] = []
static var _residence_halls: Array[Dictionary] = []
static var _loaded_path: String = ""
static var _load_time_ms: float = 0.0
static var _terrain_script: Variant = null
static var _terrain_checked: bool = false


# ==============================================================================
# 1. Lifecycle & Metadata
# ==============================================================================

static func ensure_loaded() -> bool:
	if _loaded:
		return true

	clear_cache()
	var t0_us: int = Time.get_ticks_usec()

	var path: String = OSM_JSON_PATH
	if not FileAccess.file_exists(path):
		push_warning("OsmCampusLoader: %s missing, falling back to legacy %s" % [OSM_JSON_PATH, LEGACY_OSM_JSON_PATH])
		path = LEGACY_OSM_JSON_PATH
	if not FileAccess.file_exists(path):
		push_error("OsmCampusLoader: Missing OSM JSON at %s" % path)
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("OsmCampusLoader: Failed to open %s" % path)
		return false

	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("OsmCampusLoader: Invalid JSON root in %s" % path)
		return false

	var root: Dictionary = parsed as Dictionary
	_parse_origin_and_bounds(root)
	_parse_summary_counts(root)
	_parse_buildings(root)
	_parse_roads(root)
	_parse_walkways(root)
	_parse_plazas(root)
	_parse_areas_trees_lines(root)
	_finalize_chunks()

	_loaded_path = path
	_load_time_ms = float(Time.get_ticks_usec() - t0_us) / 1000.0
	_loaded = true
	return true


static func is_loaded() -> bool:
	return _loaded


static func clear_cache() -> void:
	_loaded = false
	_origin_info = {}
	_bounds_rect = Rect2()
	_summary_counts = {}
	_buildings.clear()
	_buildings_by_code.clear()
	_buildings_by_id.clear()
	_flagship_buildings.clear()
	_all_flagship_portals.clear()
	_portals_by_code.clear()
	_roads.clear()
	_walkways.clear()
	_plazas.clear()
	_chunks.clear()
	_non_empty_chunks.clear()
	_areas.clear()
	_trees = PackedVector2Array()
	_water_lines.clear()
	_aeroway_lines.clear()
	_residence_halls.clear()
	_loaded_path = ""
	_load_time_ms = 0.0


## Path of the JSON actually loaded (campus_osm.json, or the legacy file as fallback).
static func get_loaded_path() -> String:
	ensure_loaded()
	return _loaded_path


## Wall time of the last ensure_loaded() parse, in milliseconds.
static func get_load_time_ms() -> float:
	return _load_time_ms


## Terrain height (world Y, metres) at a world XZ point. Delegates to
## res://procgen/terrain/TerrainData.gd height_at(x, z) (the baked game heightfield);
## returns 0.0 if the terrain data is unavailable.
static func get_ground_height(xz: Vector2) -> float:
	if not _terrain_checked:
		_terrain_checked = true
		if ResourceLoader.exists(TERRAIN_DATA_PATH):
			var scr: Script = load(TERRAIN_DATA_PATH) as Script
			if scr != null and bool(scr.call(&"ensure_loaded")):
				_terrain_script = scr
	if _terrain_script == null:
		return 0.0
	var ts: Script = _terrain_script as Script
	return float(ts.call(&"height_at", xz.x, xz.y))


## Ground-floor Y of a building (bake: ground_min_y + clamp(ground_max_y - ground_min_y, 0, 0.6)).
static func get_building_base_y(short_code_or_id: String) -> float:
	ensure_loaded()
	var b: Dictionary = get_building_by_code(short_code_or_id)
	if b.is_empty():
		b = get_building_by_id(short_code_or_id)
	if b.is_empty():
		return 0.0
	return _to_float(b.get("base_y", 0.0), 0.0)


## Land-cover polygons: {id, class (grass/parking/scrub/garden/pitch/wood/water/park/...), class_raw,
## name, area_m2, center_vec2, outer_ring (CCW), hole_rings (CW), aabb_xz, parking?, capacity?}
static func get_areas(area_class: String = "") -> Array[Dictionary]:
	ensure_loaded()
	if area_class.is_empty():
		return _areas
	var out: Array[Dictionary] = []
	for a: Dictionary in _areas:
		if _to_str(a.get("class", ""), "") == area_class:
			out.append(a)
	return out


## OSM natural=tree positions (+ tree_row samples), world XZ.
static func get_trees() -> PackedVector2Array:
	ensure_loaded()
	return _trees


## Waterway centrelines: {id, class (river/stream/drain/track_line), name, width_m, points}
static func get_water_lines() -> Array[Dictionary]:
	ensure_loaded()
	return _water_lines


## Airport taxiway/runway centrelines: {id, class, name, width_m, points}
static func get_aeroway_lines() -> Array[Dictionary]:
	ensure_loaded()
	return _aeroway_lines


## Every university residence-hall building dict (is_residence_hall == true): same dicts as
## get_all_buildings(), so they carry name, residence_group, outer_ring, center_vec2, base_y, entrances...
static func get_residence_halls() -> Array[Dictionary]:
	ensure_loaded()
	return _residence_halls


static func get_origin_info() -> Dictionary:
	ensure_loaded()
	return _origin_info


static func get_bounds_rect() -> Rect2:
	ensure_loaded()
	return _bounds_rect


static func get_summary_counts() -> Dictionary:
	ensure_loaded()
	return _summary_counts


# ==============================================================================
# 2. 160m x 160m Chunk Grid Indexing
# ==============================================================================

static func world_to_chunk(xz: Vector2) -> Vector2i:
	return Vector2i(floori(xz.x / CHUNK_SIZE_M), floori(xz.y / CHUNK_SIZE_M))


static func world3_to_chunk(pos: Vector3) -> Vector2i:
	return world_to_chunk(Vector2(pos.x, pos.z))


static func chunk_to_world_rect(chunk: Vector2i) -> Rect2:
	return Rect2(
		Vector2(float(chunk.x) * CHUNK_SIZE_M, float(chunk.y) * CHUNK_SIZE_M),
		Vector2(CHUNK_SIZE_M, CHUNK_SIZE_M)
	)


static func chunk_to_world_center(chunk: Vector2i) -> Vector3:
	return Vector3(
		(float(chunk.x) + 0.5) * CHUNK_SIZE_M,
		0.0,
		(float(chunk.y) + 0.5) * CHUNK_SIZE_M
	)


static func get_all_non_empty_chunks() -> Array[Vector2i]:
	ensure_loaded()
	return _non_empty_chunks


static func get_chunks_in_radius(center_xz: Vector2, radius_m: float) -> Array[Vector2i]:
	var r: float = maxf(0.0, radius_m)
	var r_sq: float = r * r
	var min_cx: int = floori((center_xz.x - r) / CHUNK_SIZE_M)
	var max_cx: int = floori((center_xz.x + r) / CHUNK_SIZE_M)
	var min_cy: int = floori((center_xz.y - r) / CHUNK_SIZE_M)
	var max_cy: int = floori((center_xz.y + r) / CHUNK_SIZE_M)

	var result: Array[Vector2i] = []
	for cy: int in range(min_cy, max_cy + 1):
		var rect_y0: float = float(cy) * CHUNK_SIZE_M
		var rect_y1: float = rect_y0 + CHUNK_SIZE_M
		var clamped_y: float = clampf(center_xz.y, rect_y0, rect_y1)
		var dy: float = center_xz.y - clamped_y
		var dy_sq: float = dy * dy
		for cx: int in range(min_cx, max_cx + 1):
			var rect_x0: float = float(cx) * CHUNK_SIZE_M
			var rect_x1: float = rect_x0 + CHUNK_SIZE_M
			var clamped_x: float = clampf(center_xz.x, rect_x0, rect_x1)
			var dx: float = center_xz.x - clamped_x
			if dx * dx + dy_sq <= r_sq + 1e-9:
				result.append(Vector2i(cx, cy))
	return result


static func get_chunk_data(chunk: Vector2i) -> Dictionary:
	ensure_loaded()
	if _chunks.has(chunk):
		return _chunks[chunk] as Dictionary
	return _make_empty_chunk_dict(chunk)


# ==============================================================================
# 3. Feature & Spatial Queries
# ==============================================================================

static func get_all_buildings() -> Array[Dictionary]:
	ensure_loaded()
	return _buildings


static func get_building_by_code(short_code: String) -> Dictionary:
	ensure_loaded()
	var code: String = _resolve_code_alias(short_code)
	if code.is_empty():
		return {}
	if _buildings_by_code.has(code):
		return _buildings_by_code[code] as Dictionary
	return {}


static func get_building_by_id(osm_id: String) -> Dictionary:
	ensure_loaded()
	var clean_id: String = osm_id.strip_edges()
	if clean_id.is_empty():
		return {}
	if _buildings_by_id.has(clean_id):
		return _buildings_by_id[clean_id] as Dictionary
	return {}


static func get_buildings_by_codes(codes: Array) -> Array[Dictionary]:
	ensure_loaded()
	var result: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	for raw_code: Variant in codes:
		var bldg: Dictionary = get_building_by_code(_to_str(raw_code, ""))
		if not bldg.is_empty():
			var bid: String = _to_str(bldg.get("id", ""), "")
			if not seen_ids.has(bid):
				seen_ids[bid] = true
				result.append(bldg)
	return result


static func get_flagship_walkable_buildings() -> Array[Dictionary]:
	ensure_loaded()
	return _flagship_buildings


static func get_flagship_portals(short_code: String = "") -> Array[Dictionary]:
	ensure_loaded()
	var trimmed: String = short_code.strip_edges()
	if trimmed.is_empty():
		return _all_flagship_portals
	var code: String = _resolve_code_alias(trimmed)
	if _portals_by_code.has(code):
		var stored_var: Variant = _portals_by_code[code]
		var out: Array[Dictionary] = []
		if typeof(stored_var) == TYPE_ARRAY:
			var raw_arr: Array = stored_var as Array
			for item: Variant in raw_arr:
				if typeof(item) == TYPE_DICTIONARY:
					out.append(item as Dictionary)
		return out
	var empty_portals: Array[Dictionary] = []
	return empty_portals


static func get_all_roads() -> Array[Dictionary]:
	ensure_loaded()
	return _roads


static func get_roads_by_name(name_substr: String) -> Array[Dictionary]:
	ensure_loaded()
	var needle: String = name_substr.strip_edges().to_lower()
	var result: Array[Dictionary] = []
	if needle.is_empty():
		return result
	for road: Dictionary in _roads:
		var road_name: String = _to_str(road.get("name", ""), "").to_lower()
		var alt_name: String = _to_str(road.get("alt_name", ""), "").to_lower()
		if road_name.contains(needle) or (not alt_name.is_empty() and alt_name.contains(needle)):
			result.append(road)
	return result


static func get_all_walkways() -> Array[Dictionary]:
	ensure_loaded()
	return _walkways


static func get_all_plazas_and_lawns() -> Array[Dictionary]:
	ensure_loaded()
	return _plazas


static func get_plaza_by_name(name_substr: String) -> Dictionary:
	ensure_loaded()
	var needle: String = name_substr.strip_edges().to_lower()
	if needle.is_empty():
		return {}

	var best_exact: Dictionary = {}
	var best_exact_area: float = -1.0
	var best_partial: Dictionary = {}
	var best_partial_area: float = -1.0

	for plaza: Dictionary in _plazas:
		var p_name: String = _to_str(plaza.get("name", ""), "").strip_edges().to_lower()
		if p_name.is_empty():
			continue
		var area_m2: float = _to_float(plaza.get("area_m2", 0.0), 0.0)
		if p_name == needle:
			if area_m2 > best_exact_area:
				best_exact_area = area_m2
				best_exact = plaza
		elif p_name.contains(needle):
			if area_m2 > best_partial_area:
				best_partial_area = area_m2
				best_partial = plaza

	if not best_exact.is_empty():
		return best_exact
	return best_partial


static func is_point_inside_polygon_xz(pt: Vector2, outer_ccw: PackedVector2Array, holes_cw: Array = []) -> bool:
	if outer_ccw.size() < 3:
		return false
	if not Geometry2D.is_point_in_polygon(pt, outer_ccw):
		return false
	for hole_var: Variant in holes_cw:
		var hole_ring: PackedVector2Array = _to_packed_vec2_array(hole_var)
		if hole_ring.size() >= 3 and Geometry2D.is_point_in_polygon(pt, hole_ring):
			return false
	return true


static func is_point_inside_any_building(xz: Vector2, margin_m: float = 0.0) -> bool:
	ensure_loaded()
	var eff_margin: float = maxf(0.0, margin_m)
	var eff_margin_sq: float = eff_margin * eff_margin

	if eff_margin <= _NEARBY_BUILDING_MARGIN_M:
		var chunk_dict: Dictionary = get_chunk_data(world_to_chunk(xz))
		var nearby_var: Variant = chunk_dict.get("nearby_buildings", [])
		if typeof(nearby_var) == TYPE_ARRAY:
			var nearby_arr: Array = nearby_var as Array
			for item: Variant in nearby_arr:
				if typeof(item) == TYPE_DICTIONARY:
					if _point_hits_building_with_margin(xz, item as Dictionary, eff_margin, eff_margin_sq):
						return true
		return false

	var search_chunks: Array[Vector2i] = get_chunks_in_radius(xz, eff_margin - _NEARBY_BUILDING_MARGIN_M)
	var checked_ids: Dictionary = {}
	for chunk: Vector2i in search_chunks:
		if not _chunks.has(chunk):
			continue
		var c_dict: Dictionary = _chunks[chunk] as Dictionary
		var nearby_var2: Variant = c_dict.get("nearby_buildings", [])
		if typeof(nearby_var2) != TYPE_ARRAY:
			continue
		var nearby_arr2: Array = nearby_var2 as Array
		for item2: Variant in nearby_arr2:
			if typeof(item2) != TYPE_DICTIONARY:
				continue
			var bldg: Dictionary = item2 as Dictionary
			var bid: String = _to_str(bldg.get("id", ""), "")
			if checked_ids.has(bid):
				continue
			checked_ids[bid] = true
			if _point_hits_building_with_margin(xz, bldg, eff_margin, eff_margin_sq):
				return true
	return false


static func distance_to_nearest_road_edge(xz: Vector2, search_radius_m: float = 40.0) -> float:
	ensure_loaded()
	var chunks: Array[Vector2i] = get_chunks_in_radius(xz, maxf(0.0, search_radius_m))
	var best_clearance: float = INF
	var checked_ids: Dictionary = {}

	for chunk: Vector2i in chunks:
		if not _chunks.has(chunk):
			continue
		var c_dict: Dictionary = _chunks[chunk] as Dictionary
		var roads_var: Variant = c_dict.get("roads", [])
		if typeof(roads_var) != TYPE_ARRAY:
			continue
		var roads_arr: Array = roads_var as Array
		for item: Variant in roads_arr:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var road: Dictionary = item as Dictionary
			var rid: String = _to_str(road.get("id", ""), "")
			if checked_ids.has(rid):
				continue
			checked_ids[rid] = true

			var pts_var: Variant = road.get("points", PackedVector2Array())
			if typeof(pts_var) != TYPE_PACKED_VECTOR2_ARRAY:
				continue
			var pts: PackedVector2Array = pts_var as PackedVector2Array
			var pt_count: int = pts.size()
			if pt_count < 2:
				continue

			var half_w: float = 0.5 * _to_float(road.get("width_m", 6.0), 6.0)
			if best_clearance < INF:
				var aabb_var: Variant = road.get("aabb_xz", Rect2())
				if typeof(aabb_var) == TYPE_RECT2:
					var aabb: Rect2 = aabb_var as Rect2
					var min_possible_dist: float = _point_to_rect_distance(xz, aabb) - half_w
					if min_possible_dist >= best_clearance:
						continue

			var min_seg_dist_sq: float = INF
			for i: int in range(pt_count - 1):
				var d_sq: float = _point_to_segment_dist_sq(xz, pts[i], pts[i + 1])
				if d_sq < min_seg_dist_sq:
					min_seg_dist_sq = d_sq
			var clearance: float = sqrt(min_seg_dist_sq) - half_w
			if clearance < best_clearance:
				best_clearance = clearance

	return best_clearance


static func is_point_on_any_road(xz: Vector2, extra_margin_m: float = 0.5) -> bool:
	return distance_to_nearest_road_edge(xz, maxf(16.0, extra_margin_m + 8.0)) <= extra_margin_m


static func get_nearest_buildings(xz: Vector2, max_count: int = 3, max_radius_m: float = 250.0, named_only: bool = true) -> Array[Dictionary]:
	ensure_loaded()
	var result: Array[Dictionary] = []
	if max_count <= 0 or max_radius_m < 0.0:
		return result

	var max_r_sq: float = max_radius_m * max_radius_m
	var chunks: Array[Vector2i] = get_chunks_in_radius(xz, max_radius_m)
	var scored: Array[Dictionary] = []

	for chunk: Vector2i in chunks:
		if not _chunks.has(chunk):
			continue
		var c_dict: Dictionary = _chunks[chunk] as Dictionary
		var bldgs_var: Variant = c_dict.get("buildings", [])
		if typeof(bldgs_var) != TYPE_ARRAY:
			continue
		var bldgs_arr: Array = bldgs_var as Array
		for item: Variant in bldgs_arr:
			if typeof(item) != TYPE_DICTIONARY:
				continue
			var bldg: Dictionary = item as Dictionary
			if named_only and _to_str(bldg.get("name", ""), "").strip_edges().is_empty():
				continue
			var center_var: Variant = bldg.get("center_vec2", Vector2.ZERO)
			var center: Vector2 = center_var as Vector2 if typeof(center_var) == TYPE_VECTOR2 else Vector2.ZERO
			var dist_sq: float = xz.distance_squared_to(center)
			if dist_sq <= max_r_sq:
				scored.append({
					"dist_sq": dist_sq,
					"id": _to_str(bldg.get("id", ""), ""),
					"bldg": bldg,
				})

	scored.sort_custom(_compare_scored_buildings)
	var limit: int = mini(max_count, scored.size())
	for i: int in range(limit):
		var entry: Dictionary = scored[i]
		result.append(entry["bldg"] as Dictionary)
	return result


# ==============================================================================
# 4. Polygon Winding & Eberly Multi-Hole Keyhole Bridging
# ==============================================================================

static func signed_area_xz(ring: PackedVector2Array) -> float:
	var n: int = ring.size()
	if n < 3:
		return 0.0
	var accum: float = 0.0
	for i: int in range(n):
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		accum += a.x * b.y - b.x * a.y
	return 0.5 * accum


static func bridge_holes_for_triangulation(outer_ccw: PackedVector2Array, holes_cw: Array) -> PackedVector2Array:
	var outer: PackedVector2Array = _clean_open_ring(outer_ccw)
	if outer.size() < 3:
		return outer
	if signed_area_xz(outer) < 0.0:
		outer.reverse()

	if holes_cw.is_empty():
		return outer

	var hole_entries: Array[Dictionary] = []
	for hole_var: Variant in holes_cw:
		var hole: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(hole_var))
		if hole.size() < 3:
			continue
		var h_area: float = signed_area_xz(hole)
		if absf(h_area) <= 1e-9:
			continue
		if h_area > 0.0:
			hole.reverse()

		var m_idx: int = 0
		var h_len: int = hole.size()
		for i: int in range(1, h_len):
			var dx: float = hole[i].x - hole[m_idx].x
			if dx > 1e-7 or (absf(dx) <= 1e-7 and hole[i].y < hole[m_idx].y):
				m_idx = i

		hole_entries.append({
			"max_x": hole[m_idx].x,
			"min_y": hole[m_idx].y,
			"m_idx": m_idx,
			"ring": hole,
		})

	if hole_entries.is_empty():
		return outer

	hole_entries.sort_custom(_compare_hole_entries_desc_x)

	var merged: PackedVector2Array = outer.duplicate()
	for entry: Dictionary in hole_entries:
		var hole: PackedVector2Array = entry["ring"] as PackedVector2Array
		var m_idx: int = entry["m_idx"] as int
		merged = _splice_single_hole_into_ring(merged, hole, m_idx)

	if Geometry2D.triangulate_polygon(merged).is_empty():
		push_warning("OsmCampusLoader: bridge_holes_for_triangulation produced non-triangulable ring; returning outer ring fallback.")
		return outer

	return merged


# ==============================================================================
# Internal Parsing & Chunk Indexing Helpers
# ==============================================================================

static func _parse_origin_and_bounds(root: Dictionary) -> void:
	var origin_var: Variant = root.get("origin", {})
	if typeof(origin_var) == TYPE_DICTIONARY:
		var raw_origin: Dictionary = origin_var as Dictionary
		_origin_info = {
			"lat": _to_float(raw_origin.get("lat", 40.4272802), 40.4272802),
			"lon": _to_float(raw_origin.get("lon", -86.9140682), -86.9140682),
			"osm_bell_tower_id": _to_str(raw_origin.get("osm_bell_tower_id", "way/301837711"), "way/301837711"),
			"meters_per_deg_lon": _to_float(raw_origin.get("meters_per_deg_lon", 84740.0827), 84740.0827),
			"meters_per_deg_lat": _to_float(raw_origin.get("meters_per_deg_lat", 111132.0), 111132.0),
			"polygon_winding": _to_str(raw_origin.get("polygon_winding", "ccw_xz_open_ring"), "ccw_xz_open_ring"),
			"note": _to_str(raw_origin.get("note", ""), ""),
		}

	var bounds_var: Variant = root.get("bounds_m", {})
	if typeof(bounds_var) == TYPE_DICTIONARY:
		var raw_bounds: Dictionary = bounds_var as Dictionary
		var min_x: float = _to_float(raw_bounds.get("min_x", -1000.0), -1000.0)
		var max_x: float = _to_float(raw_bounds.get("max_x", 500.0), 500.0)
		var min_z: float = _to_float(raw_bounds.get("min_z", -900.0), -900.0)
		var max_z: float = _to_float(raw_bounds.get("max_z", 700.0), 700.0)
		_bounds_rect = Rect2(Vector2(min_x, min_z), Vector2(max_x - min_x, max_z - min_z))


static func _parse_summary_counts(root: Dictionary) -> void:
	_summary_counts = {}
	var summary_var: Variant = root.get("summary_counts", {})
	if typeof(summary_var) == TYPE_DICTIONARY:
		var raw_summary: Dictionary = summary_var as Dictionary
		for key_var: Variant in raw_summary.keys():
			var key_str: String = _to_str(key_var, "")
			if not key_str.is_empty():
				_summary_counts[key_str] = _to_int(raw_summary[key_var], 0)


static func _parse_buildings(root: Dictionary) -> void:
	var list_var: Variant = root.get("buildings", [])
	if typeof(list_var) != TYPE_ARRAY:
		return
	var raw_list: Array = list_var as Array

	for item_var: Variant in raw_list:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = item_var as Dictionary

		var outer_ring: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(raw.get("footprint_xz", [])))
		if outer_ring.size() < 3:
			continue
		if signed_area_xz(outer_ring) < 0.0:
			outer_ring.reverse()

		var hole_rings: Array[PackedVector2Array] = []
		var holes_var: Variant = raw.get("holes_xz", [])
		if typeof(holes_var) == TYPE_ARRAY:
			var raw_holes: Array = holes_var as Array
			for hole_item: Variant in raw_holes:
				var h_ring: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(hole_item))
				if h_ring.size() >= 3 and absf(signed_area_xz(h_ring)) > 1e-9:
					if signed_area_xz(h_ring) > 0.0:
						h_ring.reverse()
					hole_rings.append(h_ring)

		var aabb_xz: Rect2 = _compute_aabb_xz(outer_ring)
		var center_vec2: Vector2 = _to_vec2(raw.get("center_xz", null), aabb_xz.get_center())
		var size_vec2: Vector2 = _to_vec2(raw.get("size_xz", null), aabb_xz.size)
		var owner_chunk: Vector2i = world_to_chunk(center_vec2)

		var short_code: String = _to_str(raw.get("short_code", ""), "").strip_edges().to_upper()
		var is_flagship: bool = FLAGSHIP_WALKABLE_CODES.has(short_code)

		var entrances: Array[Dictionary] = []
		var ent_list_var: Variant = raw.get("entrances", [])
		if typeof(ent_list_var) == TYPE_ARRAY:
			var raw_ents: Array = ent_list_var as Array
			for ent_var: Variant in raw_ents:
				if typeof(ent_var) != TYPE_DICTIONARY:
					continue
				var raw_ent: Dictionary = ent_var as Dictionary
				var pos_vec2: Vector2 = _to_vec2(raw_ent.get("pos_xz", null), center_vec2)
				var normal_vec2: Vector2 = _to_vec2(raw_ent.get("normal_xz", null), Vector2(0.0, 1.0))
				if normal_vec2.length_squared() > 1e-8:
					normal_vec2 = normal_vec2.normalized()
				entrances.append({
					"id": _to_str(raw_ent.get("id", ""), ""),
					"type": _to_str(raw_ent.get("type", "yes"), "yes"),
					"pos_vec2": pos_vec2,
					"normal_vec2": normal_vec2,
				})

		var empty_portals: Array[Dictionary] = []
		var bldg_id: String = _to_str(raw.get("id", ""), "")
		var area_m2: float = _to_float(raw.get("area_m2", 0.0), 0.0)

		var bldg: Dictionary = {
			"id": bldg_id,
			"name": _to_str(raw.get("name", ""), ""),
			"alt_name": _to_str(raw.get("alt_name", ""), ""),
			"short_code": short_code,
			"category": _to_str(raw.get("category", ""), ""),
			"osm_building": _to_str(raw.get("osm_building", ""), ""),
			"levels": _to_int(raw.get("levels", 1), 1),
			"height_m": _to_float(raw.get("height_m", 4.0), 4.0),
			"roof_shape": _to_str(raw.get("roof_shape", "flat_parapet"), "flat_parapet"),
			"material_hint": _to_str(raw.get("material_hint", "red_brick_limestone"), "red_brick_limestone"),
			"area_m2": area_m2,
			"center_vec2": center_vec2,
			"size_vec2": size_vec2,
			"aabb_xz": aabb_xz,
			"owner_chunk": owner_chunk,
			"outer_ring": outer_ring,
			"hole_rings": hole_rings,
			"is_flagship_walkable": is_flagship,
			"entrances": entrances,
			"portals": empty_portals,
			"min_height_m": _to_float(raw.get("min_height_m", 0.0), 0.0),
			"ground_min_y": _to_float(raw.get("ground_min_y", 0.0), 0.0),
			"ground_max_y": _to_float(raw.get("ground_max_y", 0.0), 0.0),
			"base_y": _to_float(raw.get("base_y", 0.0), 0.0),
			"style": _to_str(raw.get("style", ""), ""),
			"style_detail": _to_str(raw.get("style_detail", ""), ""),
			"is_residence_hall": _to_bool(raw.get("is_residence_hall", false), false),
			"residence_group": _to_str(raw.get("residence_group", ""), ""),
			"residence_kind": _to_str(raw.get("residence_kind", ""), ""),
			"height_source": _to_str(raw.get("height_source", ""), ""),
			"tags_min": (raw.get("tags_min", {}) as Dictionary) if typeof(raw.get("tags_min", {})) == TYPE_DICTIONARY else {},
		}

		if is_flagship:
			var resolved_portals: Array[Dictionary] = _resolve_flagship_portals(bldg)
			var base_y: float = float(bldg["base_y"])
			for portal: Dictionary in resolved_portals:
				var wp: Vector3 = portal.get("world_pos", Vector3.ZERO)
				wp.y = base_y
				portal["world_pos"] = wp
			bldg["portals"] = resolved_portals
			_portals_by_code[short_code] = resolved_portals

		_buildings.append(bldg)
		if bool(bldg["is_residence_hall"]):
			_residence_halls.append(bldg)
		if not bldg_id.is_empty():
			_buildings_by_id[bldg_id] = bldg

		if not short_code.is_empty():
			if not _buildings_by_code.has(short_code):
				_buildings_by_code[short_code] = bldg
			else:
				var prev_bldg: Dictionary = _buildings_by_code[short_code] as Dictionary
				if area_m2 > _to_float(prev_bldg.get("area_m2", 0.0), 0.0):
					_buildings_by_code[short_code] = bldg

		_index_building_into_chunks(bldg)

	for f_code: String in FLAGSHIP_WALKABLE_CODES:
		if _buildings_by_code.has(f_code):
			var fb: Dictionary = _buildings_by_code[f_code] as Dictionary
			_flagship_buildings.append(fb)
			var p_var: Variant = fb.get("portals", [])
			if typeof(p_var) == TYPE_ARRAY:
				var p_arr: Array = p_var as Array
				for p_item: Variant in p_arr:
					if typeof(p_item) == TYPE_DICTIONARY:
						_all_flagship_portals.append(p_item as Dictionary)


static func _parse_roads(root: Dictionary) -> void:
	var list_var: Variant = root.get("roads", [])
	if typeof(list_var) != TYPE_ARRAY:
		return
	var raw_list: Array = list_var as Array

	for item_var: Variant in raw_list:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = item_var as Dictionary
		var points: PackedVector2Array = _to_packed_vec2_array(raw.get("points_xz", []))
		if points.size() < 2:
			continue

		var length_m: float = _compute_polyline_length(points)
		var midpoint_vec2: Vector2 = _compute_polyline_midpoint(points, length_m)
		var aabb_xz: Rect2 = _compute_aabb_xz(points)
		var owner_chunk: Vector2i = world_to_chunk(midpoint_vec2)
		var width_m: float = _to_float(raw.get("width_m", 6.0), 6.0)

		var road: Dictionary = {
			"id": _to_str(raw.get("id", ""), ""),
			"highway": _to_str(raw.get("highway", ""), ""),
			"name": _to_str(raw.get("name", ""), ""),
			"alt_name": _to_str(raw.get("alt_name", ""), ""),
			"service": _to_str(raw.get("service", ""), ""),
			"lanes": _to_int(raw.get("lanes", 2), 2),
			"oneway": _to_bool(raw.get("oneway", false), false),
			"surface": _to_str(raw.get("surface", "asphalt"), "asphalt"),
			"width_m": width_m,
			"points": points,
			"length_m": length_m,
			"midpoint_vec2": midpoint_vec2,
			"aabb_xz": aabb_xz,
			"owner_chunk": owner_chunk,
			"kind": _to_str(raw.get("kind", "road"), "road"),
			"layer": _to_int(raw.get("layer", 0), 0),
			"bridge": _to_bool(raw.get("bridge", false), false),
			"tunnel": _to_str(raw.get("tunnel", ""), ""),
			"sidewalk": _to_str(raw.get("sidewalk", ""), ""),
			"maxspeed": _to_str(raw.get("maxspeed", ""), ""),
		}

		_roads.append(road)
		_index_road_into_chunks(road)


static func _parse_walkways(root: Dictionary) -> void:
	var list_var: Variant = root.get("walkways", [])
	if typeof(list_var) != TYPE_ARRAY:
		return
	var raw_list: Array = list_var as Array

	for item_var: Variant in raw_list:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = item_var as Dictionary
		var points: PackedVector2Array = _to_packed_vec2_array(raw.get("points_xz", []))
		if points.size() < 2:
			continue

		var length_m: float = _compute_polyline_length(points)
		var midpoint_vec2: Vector2 = _compute_polyline_midpoint(points, length_m)
		var aabb_xz: Rect2 = _compute_aabb_xz(points)
		var owner_chunk: Vector2i = world_to_chunk(midpoint_vec2)
		var width_m: float = _to_float(raw.get("width_m", 2.0), 2.0)

		var walkway: Dictionary = {
			"id": _to_str(raw.get("id", ""), ""),
			"highway": _to_str(raw.get("highway", "footway"), "footway"),
			"name": _to_str(raw.get("name", ""), ""),
			"footway_type": _to_str(raw.get("footway_type", ""), ""),
			"surface": _to_str(raw.get("surface", "concrete"), "concrete"),
			"width_m": width_m,
			"points": points,
			"length_m": length_m,
			"midpoint_vec2": midpoint_vec2,
			"aabb_xz": aabb_xz,
			"owner_chunk": owner_chunk,
			"kind": _to_str(raw.get("kind", "footway"), "footway"),
			"layer": _to_int(raw.get("layer", 0), 0),
			"bridge": _to_bool(raw.get("bridge", false), false),
			"tunnel": _to_str(raw.get("tunnel", ""), ""),
		}

		_walkways.append(walkway)
		_index_walkway_into_chunks(walkway)


static func _parse_plazas(root: Dictionary) -> void:
	var list_var: Variant = root.get("plazas_and_lawns", [])
	if typeof(list_var) != TYPE_ARRAY:
		return
	var raw_list: Array = list_var as Array

	for item_var: Variant in raw_list:
		if typeof(item_var) != TYPE_DICTIONARY:
			continue
		var raw: Dictionary = item_var as Dictionary

		var outer_ring: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(raw.get("polygon_xz", [])))
		if outer_ring.size() < 3:
			continue
		if signed_area_xz(outer_ring) < 0.0:
			outer_ring.reverse()

		var hole_rings: Array[PackedVector2Array] = []
		var holes_var: Variant = raw.get("holes_xz", [])
		if typeof(holes_var) == TYPE_ARRAY:
			var raw_holes: Array = holes_var as Array
			for hole_item: Variant in raw_holes:
				var h_ring: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(hole_item))
				if h_ring.size() >= 3 and absf(signed_area_xz(h_ring)) > 1e-9:
					if signed_area_xz(h_ring) > 0.0:
						h_ring.reverse()
					hole_rings.append(h_ring)

		var aabb_xz: Rect2 = _compute_aabb_xz(outer_ring)
		var center_vec2: Vector2 = _to_vec2(raw.get("center_xz", null), aabb_xz.get_center())
		var owner_chunk: Vector2i = world_to_chunk(center_vec2)

		var plaza: Dictionary = {
			"id": _to_str(raw.get("id", ""), ""),
			"name": _to_str(raw.get("name", ""), ""),
			"kind": _to_str(raw.get("kind", "plaza"), "plaza"),
			"surface": _to_str(raw.get("surface", "concrete"), "concrete"),
			"area_m2": _to_float(raw.get("area_m2", 0.0), 0.0),
			"center_vec2": center_vec2,
			"outer_ring": outer_ring,
			"hole_rings": hole_rings,
			"aabb_xz": aabb_xz,
			"owner_chunk": owner_chunk,
		}

		_plazas.append(plaza)
		_index_plaza_into_chunks(plaza)


static func _parse_areas_trees_lines(root: Dictionary) -> void:
	var areas_var: Variant = root.get("areas", [])
	if typeof(areas_var) == TYPE_ARRAY:
		for item_var: Variant in (areas_var as Array):
			if typeof(item_var) != TYPE_DICTIONARY:
				continue
			var raw: Dictionary = item_var as Dictionary
			var outer_ring: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(raw.get("polygon_xz", [])))
			if outer_ring.size() < 3:
				continue
			if signed_area_xz(outer_ring) < 0.0:
				outer_ring.reverse()
			var hole_rings: Array[PackedVector2Array] = []
			var holes_var: Variant = raw.get("holes_xz", [])
			if typeof(holes_var) == TYPE_ARRAY:
				for hole_item: Variant in (holes_var as Array):
					var h_ring: PackedVector2Array = _clean_open_ring(_to_packed_vec2_array(hole_item))
					if h_ring.size() >= 3:
						if signed_area_xz(h_ring) > 0.0:
							h_ring.reverse()
						hole_rings.append(h_ring)
			var aabb_xz: Rect2 = _compute_aabb_xz(outer_ring)
			var area: Dictionary = {
				"id": _to_str(raw.get("id", ""), ""),
				"class": _to_str(raw.get("class", ""), ""),
				"class_raw": _to_str(raw.get("class_raw", ""), ""),
				"name": _to_str(raw.get("name", ""), ""),
				"area_m2": _to_float(raw.get("area_m2", 0.0), 0.0),
				"center_vec2": _to_vec2(raw.get("center_xz", null), aabb_xz.get_center()),
				"outer_ring": outer_ring,
				"hole_rings": hole_rings,
				"aabb_xz": aabb_xz,
			}
			for k: String in ["parking", "capacity", "surface", "levels"]:
				if raw.has(k):
					area[k] = raw[k]
			_areas.append(area)

	var trees_var: Variant = root.get("trees", [])
	if typeof(trees_var) == TYPE_ARRAY:
		_trees = _to_packed_vec2_array(trees_var)

	for key: String in ["water_lines", "aeroway_lines"]:
		var lines_var: Variant = root.get(key, [])
		if typeof(lines_var) != TYPE_ARRAY:
			continue
		for item_var: Variant in (lines_var as Array):
			if typeof(item_var) != TYPE_DICTIONARY:
				continue
			var raw_l: Dictionary = item_var as Dictionary
			var pts: PackedVector2Array = _to_packed_vec2_array(raw_l.get("points_xz", []))
			if pts.size() < 2:
				continue
			var line: Dictionary = {
				"id": _to_str(raw_l.get("id", ""), ""),
				"class": _to_str(raw_l.get("class", ""), ""),
				"name": _to_str(raw_l.get("name", ""), ""),
				"width_m": _to_float(raw_l.get("width_m", 2.0), 2.0),
				"points": pts,
				"aabb_xz": _compute_aabb_xz(pts),
			}
			if key == "water_lines":
				_water_lines.append(line)
			else:
				_aeroway_lines.append(line)


static func _make_empty_chunk_dict(chunk: Vector2i) -> Dictionary:
	var buildings_arr: Array[Dictionary] = []
	var nearby_buildings_arr: Array[Dictionary] = []
	var roads_arr: Array[Dictionary] = []
	var owned_roads_arr: Array[Dictionary] = []
	var walkways_arr: Array[Dictionary] = []
	var owned_walkways_arr: Array[Dictionary] = []
	var plazas_arr: Array[Dictionary] = []
	var owned_plazas_arr: Array[Dictionary] = []
	return {
		"chunk": chunk,
		"rect": chunk_to_world_rect(chunk),
		"buildings": buildings_arr,
		"nearby_buildings": nearby_buildings_arr,
		"roads": roads_arr,
		"owned_roads": owned_roads_arr,
		"walkways": walkways_arr,
		"owned_walkways": owned_walkways_arr,
		"plazas": plazas_arr,
		"owned_plazas": owned_plazas_arr,
	}


static func _get_or_create_chunk_dict(chunk: Vector2i) -> Dictionary:
	if _chunks.has(chunk):
		return _chunks[chunk] as Dictionary
	var created: Dictionary = _make_empty_chunk_dict(chunk)
	_chunks[chunk] = created
	return created


static func _append_to_chunk_list(chunk: Vector2i, list_key: String, record: Dictionary) -> void:
	var c_dict: Dictionary = _get_or_create_chunk_dict(chunk)
	var arr: Array[Dictionary] = c_dict[list_key] as Array[Dictionary]
	arr.append(record)


static func _index_rect_into_chunks(search_rect: Rect2, list_key: String, record: Dictionary) -> void:
	var min_cx: int = floori((search_rect.position.x - 1e-4) / CHUNK_SIZE_M)
	var max_cx: int = floori((search_rect.position.x + search_rect.size.x + 1e-4) / CHUNK_SIZE_M)
	var min_cy: int = floori((search_rect.position.y - 1e-4) / CHUNK_SIZE_M)
	var max_cy: int = floori((search_rect.position.y + search_rect.size.y + 1e-4) / CHUNK_SIZE_M)

	for cy: int in range(min_cy, max_cy + 1):
		for cx: int in range(min_cx, max_cx + 1):
			var chunk: Vector2i = Vector2i(cx, cy)
			var c_rect: Rect2 = chunk_to_world_rect(chunk)
			if search_rect.intersects(c_rect, true):
				_append_to_chunk_list(chunk, list_key, record)


static func _index_building_into_chunks(bldg: Dictionary) -> void:
	var owner_chunk: Vector2i = bldg["owner_chunk"] as Vector2i
	_append_to_chunk_list(owner_chunk, "buildings", bldg)
	var aabb: Rect2 = bldg["aabb_xz"] as Rect2
	_index_rect_into_chunks(aabb.grow(_NEARBY_BUILDING_MARGIN_M), "nearby_buildings", bldg)


static func _index_road_into_chunks(road: Dictionary) -> void:
	var owner_chunk: Vector2i = road["owner_chunk"] as Vector2i
	_append_to_chunk_list(owner_chunk, "owned_roads", road)
	var aabb: Rect2 = road["aabb_xz"] as Rect2
	var grow_m: float = 0.5 * _to_float(road.get("width_m", 6.0), 6.0) + _ROAD_CHUNK_EXTRA_MARGIN_M
	_index_rect_into_chunks(aabb.grow(grow_m), "roads", road)


static func _index_walkway_into_chunks(walkway: Dictionary) -> void:
	var owner_chunk: Vector2i = walkway["owner_chunk"] as Vector2i
	_append_to_chunk_list(owner_chunk, "owned_walkways", walkway)
	var aabb: Rect2 = walkway["aabb_xz"] as Rect2
	var grow_m: float = 0.5 * _to_float(walkway.get("width_m", 2.0), 2.0) + _WALKWAY_CHUNK_EXTRA_MARGIN_M
	_index_rect_into_chunks(aabb.grow(grow_m), "walkways", walkway)


static func _index_plaza_into_chunks(plaza: Dictionary) -> void:
	var owner_chunk: Vector2i = plaza["owner_chunk"] as Vector2i
	_append_to_chunk_list(owner_chunk, "owned_plazas", plaza)
	var aabb: Rect2 = plaza["aabb_xz"] as Rect2
	_index_rect_into_chunks(aabb, "plazas", plaza)


static func _finalize_chunks() -> void:
	_non_empty_chunks.clear()
	for key_var: Variant in _chunks.keys():
		if typeof(key_var) == TYPE_VECTOR2I:
			_non_empty_chunks.append(key_var as Vector2i)
	_non_empty_chunks.sort_custom(_compare_chunks_yx)


# ==============================================================================
# Internal Flagship Portal Resolution
# ==============================================================================

static func _resolve_flagship_portals(bldg: Dictionary) -> Array[Dictionary]:
	var portals: Array[Dictionary] = []
	var short_code: String = _to_str(bldg.get("short_code", ""), "")
	var building_id: String = _to_str(bldg.get("id", ""), "")
	var outer_ring: PackedVector2Array = bldg["outer_ring"] as PackedVector2Array
	var edge_count: int = outer_ring.size()
	if edge_count < 3:
		return portals

	if short_code == "BELL":
		var arch_edges: int = mini(4, edge_count)
		for edge_idx: int in range(arch_edges):
			var edge_a: Vector2 = outer_ring[edge_idx]
			var edge_b: Vector2 = outer_ring[(edge_idx + 1) % edge_count]
			var edge_vec: Vector2 = edge_b - edge_a
			var edge_len: float = edge_vec.length()
			if edge_len <= 1e-4:
				continue
			var width_m: float = minf(_PORTAL_BELL_WIDTH_M, maxf(0.50, edge_len - 2.0 * _PORTAL_END_PIER_M))
			var s_center: float = 0.5 * edge_len
			portals.append(_build_portal_dict(
				"%s_portal_%d" % [short_code, portals.size()],
				short_code,
				building_id,
				-1,
				edge_idx,
				edge_a,
				edge_b,
				edge_len,
				s_center,
				width_m
			))
		return portals

	var entrances_arr: Array[Dictionary] = bldg["entrances"] as Array[Dictionary]
	if entrances_arr.is_empty():
		return portals

	var edge_infos: Array[Dictionary] = []
	for i: int in range(edge_count):
		var a: Vector2 = outer_ring[i]
		var b: Vector2 = outer_ring[(i + 1) % edge_count]
		var ab: Vector2 = b - a
		var e_len: float = ab.length()
		if e_len <= 1e-5:
			continue
		var dir: Vector2 = ab / e_len
		var out_n2: Vector2 = Vector2(dir.y, -dir.x)
		edge_infos.append({
			"edge_index": i,
			"a": a,
			"b": b,
			"len": e_len,
			"dir": dir,
			"out_n2": out_n2,
		})

	if edge_infos.is_empty():
		return portals

	var candidates: Array[Dictionary] = []
	var ent_count: int = entrances_arr.size()
	for ent_idx: int in range(ent_count):
		var ent: Dictionary = entrances_arr[ent_idx]
		var pos_vec2: Vector2 = ent["pos_vec2"] as Vector2
		var normal_vec2: Vector2 = ent["normal_vec2"] as Vector2
		var ent_type: String = _to_str(ent.get("type", "yes"), "yes")

		var projections: Array[Dictionary] = []
		var min_dist: float = INF
		for e_info: Dictionary in edge_infos:
			var a: Vector2 = e_info["a"] as Vector2
			var e_len: float = e_info["len"] as float
			var dir: Vector2 = e_info["dir"] as Vector2
			var out_n2: Vector2 = e_info["out_n2"] as Vector2
			var s_proj: float = clampf((pos_vec2 - a).dot(dir), 0.0, e_len)
			var closest_pt: Vector2 = a + dir * s_proj
			var dist: float = pos_vec2.distance_to(closest_pt)
			var n_dot: float = out_n2.dot(normal_vec2)
			if dist < min_dist:
				min_dist = dist
			projections.append({
				"edge_index": e_info["edge_index"] as int,
				"a": a,
				"b": e_info["b"] as Vector2,
				"len": e_len,
				"s_proj": s_proj,
				"dist": dist,
				"n_dot": n_dot,
			})

		var chosen: Dictionary = _pick_best_edge_projection(projections, min_dist)
		if (chosen["len"] as float) < 2.40:
			var long_aligned: Array[Dictionary] = []
			var long_any: Array[Dictionary] = []
			var min_long_aligned_dist: float = INF
			var min_long_any_dist: float = INF
			for proj: Dictionary in projections:
				if (proj["len"] as float) >= 3.40:
					var d_val: float = proj["dist"] as float
					long_any.append(proj)
					if d_val < min_long_any_dist:
						min_long_any_dist = d_val
					if (proj["n_dot"] as float) > -0.2:
						long_aligned.append(proj)
						if d_val < min_long_aligned_dist:
							min_long_aligned_dist = d_val
			if not long_aligned.is_empty():
				chosen = _pick_best_edge_projection(long_aligned, min_long_aligned_dist)
			elif not long_any.is_empty():
				chosen = _pick_best_edge_projection(long_any, min_long_any_dist)

		var matched_len: float = chosen["len"] as float
		var matched_s: float = chosen["s_proj"] as float
		var width_m: float = clampf(minf(_PORTAL_TARGET_WIDTH_M, matched_len - 2.0 * _PORTAL_END_PIER_M), _PORTAL_MIN_WIDTH_M, _PORTAL_TARGET_WIDTH_M)
		if matched_len < _PORTAL_MIN_WIDTH_M + 2.0 * _PORTAL_END_PIER_M:
			width_m = maxf(0.40, matched_len - 2.0 * _PORTAL_END_PIER_M)

		var min_s: float = 0.5 * width_m + _PORTAL_END_PIER_M
		var max_s: float = maxf(min_s, matched_len - 0.5 * width_m - _PORTAL_END_PIER_M)
		var s_center: float = clampf(matched_s, min_s, max_s)
		var s_start: float = s_center - 0.5 * width_m
		var s_end: float = s_center + 0.5 * width_m

		candidates.append({
			"priority": 0 if ent_type == "main" else 1,
			"ent_idx": ent_idx,
			"ring_index": -1,
			"edge_index": chosen["edge_index"] as int,
			"edge_a": chosen["a"] as Vector2,
			"edge_b": chosen["b"] as Vector2,
			"edge_len": matched_len,
			"s_center": s_center,
			"s_start": s_start,
			"s_end": s_end,
			"width_m": width_m,
		})

	candidates.sort_custom(_compare_portal_candidates_priority)

	var kept: Array[Dictionary] = []
	for cand: Dictionary in candidates:
		var cand_ring: int = cand["ring_index"] as int
		var cand_edge: int = cand["edge_index"] as int
		var cand_start: float = cand["s_start"] as float
		var cand_end: float = cand["s_end"] as float
		var overlaps: bool = false
		for existing: Dictionary in kept:
			if (existing["ring_index"] as int) == cand_ring and (existing["edge_index"] as int) == cand_edge:
				var ex_start: float = existing["s_start"] as float
				var ex_end: float = existing["s_end"] as float
				if cand_end + _PORTAL_MIN_GAP_M > ex_start and ex_end + _PORTAL_MIN_GAP_M > cand_start:
					overlaps = true
					break
		if not overlaps:
			kept.append(cand)

	kept.sort_custom(_compare_portals_by_edge_and_s)

	var kept_count: int = kept.size()
	for idx: int in range(kept_count):
		var k: Dictionary = kept[idx]
		portals.append(_build_portal_dict(
			"%s_portal_%d" % [short_code, idx],
			short_code,
			building_id,
			k["ring_index"] as int,
			k["edge_index"] as int,
			k["edge_a"] as Vector2,
			k["edge_b"] as Vector2,
			k["edge_len"] as float,
			k["s_center"] as float,
			k["width_m"] as float
		))

	return portals


static func _pick_best_edge_projection(projections: Array[Dictionary], min_dist: float) -> Dictionary:
	var near_ties: Array[Dictionary] = []
	var max_ndot: float = -INF
	for proj: Dictionary in projections:
		if (proj["dist"] as float) <= min_dist + 0.05:
			near_ties.append(proj)
			var nd: float = proj["n_dot"] as float
			if nd > max_ndot:
				max_ndot = nd

	var best: Dictionary = near_ties[0]
	for i: int in range(1, near_ties.size()):
		var cand: Dictionary = near_ties[i]
		var best_aligned: bool = (best["n_dot"] as float) >= max_ndot - 0.05
		var cand_aligned: bool = (cand["n_dot"] as float) >= max_ndot - 0.05
		if cand_aligned and not best_aligned:
			best = cand
		elif cand_aligned == best_aligned:
			var cand_len: float = cand["len"] as float
			var best_len: float = best["len"] as float
			if cand_len > best_len + 1e-4:
				best = cand
			elif absf(cand_len - best_len) <= 1e-4 and (cand["n_dot"] as float) > (best["n_dot"] as float):
				best = cand
	return best


static func _build_portal_dict(
	portal_id: String,
	building_code: String,
	building_id: String,
	ring_index: int,
	edge_index: int,
	edge_a: Vector2,
	edge_b: Vector2,
	edge_len: float,
	s_center: float,
	width_m: float
) -> Dictionary:
	var d: Vector2 = (edge_b - edge_a) / maxf(1e-6, edge_len)
	var pos_2d: Vector2 = edge_a + d * s_center
	var outward_normal: Vector3 = Vector3(d.y, 0.0, -d.x)
	var yaw_rad: float = atan2(outward_normal.x, outward_normal.z)
	return {
		"portal_id": portal_id,
		"building_code": building_code,
		"building_id": building_id,
		"ring_index": ring_index,
		"edge_index": edge_index,
		"edge_a": edge_a,
		"edge_b": edge_b,
		"edge_len": edge_len,
		"s_center": s_center,
		"s_start": s_center - 0.5 * width_m,
		"s_end": s_center + 0.5 * width_m,
		"width_m": width_m,
		"height_m": _PORTAL_HEIGHT_M,
		"depth_m": _PORTAL_DEPTH_M,
		"world_pos": Vector3(pos_2d.x, 0.0, pos_2d.y),
		"outward_normal": outward_normal,
		"yaw_rad": yaw_rad,
	}


# ==============================================================================
# Internal Eberly Bridging & Geometry Math Helpers
# ==============================================================================

static func _splice_single_hole_into_ring(merged: PackedVector2Array, hole: PackedVector2Array, m_idx: int) -> PackedVector2Array:
	var n: int = merged.size()
	var hole_len: int = hole.size()
	if n < 3 or hole_len < 3:
		return merged

	var m_pt: Vector2 = hole[m_idx]
	var best_ix: float = INF
	var e_idx: int = -1

	for i: int in range(n):
		var a: Vector2 = merged[i]
		var b: Vector2 = merged[(i + 1) % n]
		if a.y <= m_pt.y and b.y > m_pt.y and (b.y - a.y) > 1e-9:
			var t: float = (m_pt.y - a.y) / (b.y - a.y)
			var ix: float = a.x + t * (b.x - a.x)
			if ix >= m_pt.x - 1e-7 and ix < best_ix:
				best_ix = ix
				e_idx = i

	var p_idx: int = -1
	if e_idx != -1:
		var hit_pt: Vector2 = Vector2(best_ix, m_pt.y)
		var edge_a: Vector2 = merged[e_idx]
		var edge_b: Vector2 = merged[(e_idx + 1) % n]
		var v_idx: int = e_idx
		if hit_pt.distance_squared_to(edge_a) <= 1e-10:
			v_idx = e_idx
		elif hit_pt.distance_squared_to(edge_b) <= 1e-10:
			v_idx = (e_idx + 1) % n
		else:
			v_idx = e_idx if edge_a.x >= edge_b.x else (e_idx + 1) % n

		var v_pt: Vector2 = merged[v_idx]
		p_idx = v_idx
		var best_ang: float = INF
		var best_d2: float = INF

		for i: int in range(n):
			if i == v_idx:
				continue
			var r_pt: Vector2 = merged[i]
			if r_pt.distance_squared_to(v_pt) <= 1e-12:
				continue
			if r_pt.x < m_pt.x - 1e-7:
				continue
			var prev_pt: Vector2 = merged[(i - 1 + n) % n]
			var next_pt: Vector2 = merged[(i + 1) % n]
			if (r_pt - prev_pt).cross(next_pt - r_pt) < 1e-9:
				if _is_point_in_or_on_triangle(r_pt, m_pt, hit_pt, v_pt):
					var ang: float = absf(atan2(r_pt.y - m_pt.y, r_pt.x - m_pt.x))
					var d2: float = m_pt.distance_squared_to(r_pt)
					if ang < best_ang - 1e-9 or (absf(ang - best_ang) <= 1e-9 and d2 < best_d2):
						best_ang = ang
						best_d2 = d2
						p_idx = i
	else:
		var best_fallback_d2: float = INF
		for i: int in range(n):
			if merged[i].x >= m_pt.x - 1e-4:
				var d2: float = m_pt.distance_squared_to(merged[i])
				if d2 < best_fallback_d2:
					best_fallback_d2 = d2
					p_idx = i
		if p_idx == -1:
			p_idx = 0
			best_fallback_d2 = m_pt.distance_squared_to(merged[0])
			for i: int in range(1, n):
				var d2: float = m_pt.distance_squared_to(merged[i])
				if d2 < best_fallback_d2:
					best_fallback_d2 = d2
					p_idx = i

	var p_pt: Vector2 = merged[p_idx]
	var next_p: Vector2 = merged[(p_idx + 1) % n]
	var h_prev: Vector2 = hole[(m_idx - 1 + hole_len) % hole_len]

	var pm_vec: Vector2 = p_pt - m_pt
	var d_pm: Vector2 = pm_vec.normalized() if pm_vec.length_squared() > 1e-12 else Vector2(1.0, 0.0)
	var perp_left: Vector2 = Vector2(-d_pm.y, d_pm.x)

	var d_hm: Vector2 = _safe_unit_dir(h_prev, m_pt, Vector2(0.0, -1.0))
	var d_pn: Vector2 = _safe_unit_dir(p_pt, next_p, Vector2(0.0, 1.0))
	var bis_m: Vector2 = _compute_inward_ccw_bisector(d_hm, d_pm, perp_left)
	var bis_p: Vector2 = _compute_inward_ccw_bisector(d_pm, d_pn, perp_left)

	var eps_candidates: PackedFloat64Array = PackedFloat64Array([0.002, 0.005, 0.01, 0.0005])
	for eps_idx: int in range(eps_candidates.size()):
		var eps: float = float(eps_candidates[eps_idx])
		var m_in: Vector2 = m_pt + bis_m * eps
		var p_in: Vector2 = p_pt + bis_p * eps

		var spliced: PackedVector2Array = PackedVector2Array()
		spliced.resize(n + hole_len + 2)
		var w_idx: int = 0
		for i: int in range(p_idx + 1):
			spliced[w_idx] = merged[i]
			w_idx += 1
		spliced[w_idx] = m_pt
		w_idx += 1
		for k: int in range(1, hole_len):
			spliced[w_idx] = hole[(m_idx + k) % hole_len]
			w_idx += 1
		spliced[w_idx] = m_in
		w_idx += 1
		spliced[w_idx] = p_in
		w_idx += 1
		for i: int in range(p_idx + 1, n):
			spliced[w_idx] = merged[i]
			w_idx += 1

		if not Geometry2D.triangulate_polygon(spliced).is_empty():
			return spliced

	return merged


static func _safe_unit_dir(from_pt: Vector2, to_pt: Vector2, fallback: Vector2) -> Vector2:
	var delta: Vector2 = to_pt - from_pt
	if delta.length_squared() <= 1e-12:
		return fallback
	return delta.normalized()


static func _compute_inward_ccw_bisector(d_in: Vector2, d_out: Vector2, fallback_perp_left: Vector2) -> Vector2:
	var n_in: Vector2 = Vector2(-d_in.y, d_in.x)
	var n_out: Vector2 = Vector2(-d_out.y, d_out.x)
	var sum_n: Vector2 = n_in + n_out
	if sum_n.length_squared() <= 1e-10:
		return fallback_perp_left
	return sum_n.normalized()


static func _is_point_in_or_on_triangle(pt: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var area2: float = (b - a).cross(c - a)
	if absf(area2) <= 1e-12:
		var min_x: float = minf(a.x, minf(b.x, c.x)) - 1e-7
		var max_x: float = maxf(a.x, maxf(b.x, c.x)) + 1e-7
		var min_y: float = minf(a.y, minf(b.y, c.y)) - 1e-7
		var max_y: float = maxf(a.y, maxf(b.y, c.y)) + 1e-7
		if pt.x < min_x or pt.x > max_x or pt.y < min_y or pt.y > max_y:
			return false
		return absf((b - a).cross(pt - a)) <= 1e-7

	var t_b: Vector2 = b
	var t_c: Vector2 = c
	if area2 < 0.0:
		t_b = c
		t_c = b
	var c1: float = (t_b - a).cross(pt - a)
	var c2: float = (t_c - t_b).cross(pt - t_b)
	var c3: float = (a - t_c).cross(pt - t_c)
	return c1 >= -1e-9 and c2 >= -1e-9 and c3 >= -1e-9


static func _clean_open_ring(raw_ring: PackedVector2Array) -> PackedVector2Array:
	var n: int = raw_ring.size()
	if n == 0:
		return PackedVector2Array()

	var temp: Array[Vector2] = []
	for i: int in range(n):
		var pt: Vector2 = raw_ring[i]
		if temp.is_empty() or pt.distance_squared_to(temp[temp.size() - 1]) > 1e-10:
			temp.append(pt)

	while temp.size() >= 2 and temp[0].distance_squared_to(temp[temp.size() - 1]) <= 1e-10:
		temp.pop_back()

	var out: PackedVector2Array = PackedVector2Array()
	out.resize(temp.size())
	for i: int in range(temp.size()):
		out[i] = temp[i]
	return out


static func _point_hits_building_with_margin(xz: Vector2, bldg: Dictionary, eff_margin: float, eff_margin_sq: float) -> bool:
	var aabb: Rect2 = bldg["aabb_xz"] as Rect2
	if xz.x < aabb.position.x - eff_margin or xz.x > aabb.position.x + aabb.size.x + eff_margin:
		return false
	if xz.y < aabb.position.y - eff_margin or xz.y > aabb.position.y + aabb.size.y + eff_margin:
		return false

	var outer_ring: PackedVector2Array = bldg["outer_ring"] as PackedVector2Array
	var hole_rings: Array[PackedVector2Array] = bldg["hole_rings"] as Array[PackedVector2Array]
	if is_point_inside_polygon_xz(xz, outer_ring, hole_rings):
		return true

	if eff_margin > 0.0:
		if _point_within_ring_edges_sq(xz, outer_ring, eff_margin_sq):
			return true
		for h_ring: PackedVector2Array in hole_rings:
			if _point_within_ring_edges_sq(xz, h_ring, eff_margin_sq):
				return true

	return false


static func _point_within_ring_edges_sq(pt: Vector2, ring: PackedVector2Array, max_dist_sq: float) -> bool:
	var n: int = ring.size()
	if n < 2:
		return false
	for i: int in range(n):
		if _point_to_segment_dist_sq(pt, ring[i], ring[(i + 1) % n]) <= max_dist_sq:
			return true
	return false


static func _point_to_segment_dist_sq(pt: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len_sq: float = ab.length_squared()
	if len_sq <= 1e-12:
		return pt.distance_squared_to(a)
	var t: float = clampf((pt - a).dot(ab) / len_sq, 0.0, 1.0)
	var proj: Vector2 = a + ab * t
	return pt.distance_squared_to(proj)


static func _point_to_rect_distance(pt: Vector2, rect: Rect2) -> float:
	var cx: float = clampf(pt.x, rect.position.x, rect.position.x + rect.size.x)
	var cy: float = clampf(pt.y, rect.position.y, rect.position.y + rect.size.y)
	return pt.distance_to(Vector2(cx, cy))


static func _compute_aabb_xz(pts: PackedVector2Array) -> Rect2:
	if pts.is_empty():
		return Rect2()
	var min_x: float = pts[0].x
	var max_x: float = pts[0].x
	var min_y: float = pts[0].y
	var max_y: float = pts[0].y
	var count: int = pts.size()
	for i: int in range(1, count):
		var p: Vector2 = pts[i]
		if p.x < min_x:
			min_x = p.x
		if p.x > max_x:
			max_x = p.x
		if p.y < min_y:
			min_y = p.y
		if p.y > max_y:
			max_y = p.y
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


static func _compute_polyline_length(pts: PackedVector2Array) -> float:
	var n: int = pts.size()
	if n < 2:
		return 0.0
	var total: float = 0.0
	for i: int in range(n - 1):
		total += pts[i].distance_to(pts[i + 1])
	return total


static func _compute_polyline_midpoint(pts: PackedVector2Array, total_length: float) -> Vector2:
	var n: int = pts.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1 or total_length <= 1e-6:
		return pts[0]
	var half_len: float = 0.5 * total_length
	var accum: float = 0.0
	for i: int in range(n - 1):
		var seg_len: float = pts[i].distance_to(pts[i + 1])
		if accum + seg_len >= half_len and seg_len > 1e-9:
			var t: float = clampf((half_len - accum) / seg_len, 0.0, 1.0)
			return pts[i].lerp(pts[i + 1], t)
		accum += seg_len
	return pts[n - 1]


static func _resolve_code_alias(short_code: String) -> String:
	var code: String = short_code.strip_edges().to_upper()
	if code.is_empty():
		return ""
	if CODE_ALIASES.has(code):
		return _to_str(CODE_ALIASES[code], code)
	return code


# ==============================================================================
# Internal Sort Comparators & Variant Conversion Helpers
# ==============================================================================

static func _compare_chunks_yx(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


static func _compare_scored_buildings(a: Dictionary, b: Dictionary) -> bool:
	var da: float = a["dist_sq"] as float
	var db: float = b["dist_sq"] as float
	if absf(da - db) > 1e-9:
		return da < db
	return (a["id"] as String) < (b["id"] as String)


static func _compare_hole_entries_desc_x(a: Dictionary, b: Dictionary) -> bool:
	var ax: float = a["max_x"] as float
	var bx: float = b["max_x"] as float
	if absf(ax - bx) > 1e-7:
		return ax > bx
	return (a["min_y"] as float) < (b["min_y"] as float)


static func _compare_portal_candidates_priority(a: Dictionary, b: Dictionary) -> bool:
	var pa: int = a["priority"] as int
	var pb: int = b["priority"] as int
	if pa != pb:
		return pa < pb
	return (a["ent_idx"] as int) < (b["ent_idx"] as int)


static func _compare_portals_by_edge_and_s(a: Dictionary, b: Dictionary) -> bool:
	var ea: int = a["edge_index"] as int
	var eb: int = b["edge_index"] as int
	if ea != eb:
		return ea < eb
	return (a["s_center"] as float) < (b["s_center"] as float)


static func _to_int(v: Variant, default_val: int = 0) -> int:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return v as int
	if t == TYPE_FLOAT:
		return roundi(v as float)
	if t == TYPE_BOOL:
		return 1 if (v as bool) else 0
	if t == TYPE_STRING:
		var s: String = (v as String).strip_edges()
		if s.is_valid_float():
			return roundi(s.to_float())
	return default_val


static func _to_float(v: Variant, default_val: float = 0.0) -> float:
	var t: int = typeof(v)
	if t == TYPE_FLOAT:
		return v as float
	if t == TYPE_INT:
		return float(v as int)
	if t == TYPE_STRING:
		var s: String = (v as String).strip_edges()
		if s.is_valid_float():
			return s.to_float()
	return default_val


static func _to_str(v: Variant, default_val: String = "") -> String:
	if v == null:
		return default_val
	if typeof(v) == TYPE_STRING:
		return v as String
	return str(v)


static func _to_bool(v: Variant, default_val: bool = false) -> bool:
	var t: int = typeof(v)
	if t == TYPE_BOOL:
		return v as bool
	if t == TYPE_INT:
		return (v as int) != 0
	if t == TYPE_FLOAT:
		return (v as float) != 0.0
	if t == TYPE_STRING:
		var s: String = (v as String).strip_edges().to_lower()
		return s == "true" or s == "yes" or s == "1"
	return default_val


static func _to_vec2(v: Variant, default_val: Vector2 = Vector2.ZERO) -> Vector2:
	var t: int = typeof(v)
	if t == TYPE_VECTOR2:
		return v as Vector2
	if t == TYPE_ARRAY:
		var arr: Array = v as Array
		if arr.size() >= 2:
			return Vector2(_to_float(arr[0], 0.0), _to_float(arr[1], 0.0))
	return default_val


static func _to_packed_vec2_array(v: Variant) -> PackedVector2Array:
	if typeof(v) == TYPE_PACKED_VECTOR2_ARRAY:
		return (v as PackedVector2Array).duplicate()
	var out: PackedVector2Array = PackedVector2Array()
	if typeof(v) == TYPE_ARRAY:
		var arr: Array = v as Array
		out.resize(arr.size())
		var w_idx: int = 0
		for item: Variant in arr:
			var it_type: int = typeof(item)
			if it_type == TYPE_VECTOR2:
				out[w_idx] = item as Vector2
				w_idx += 1
			elif it_type == TYPE_ARRAY:
				var pair: Array = item as Array
				if pair.size() >= 2:
					out[w_idx] = Vector2(_to_float(pair[0], 0.0), _to_float(pair[1], 0.0))
					w_idx += 1
		if w_idx < out.size():
			out.resize(w_idx)
	return out
