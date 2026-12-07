extends Node3D
## CampusFarLod (lod worker) â€” always-loaded, merged, low-poly silhouette of EVERY campus building.
##
## Contract (docs/pve/map/PLAN.md Â§3): `static func build(parent: Node3D) -> Node3D` returns the "FarLod"
## node (added under `parent` when parent is valid).
##
## Cross-fade design: one logical far cell per 160 m streaming chunk (same owner-chunk rule as
## OsmCampusLoader: chunk containing the building centre); cells are merged into 4x4-chunk render
## groups (few draw calls) and each vertex carries its chunk id, so per-chunk fades come from a tiny
## R8 mask texture read in the vertex shader. ChunkStreamer3D calls
## `set_chunk_near(chunk, true)` right after it mounts a chunk's real buildings (far cell dithers out over
## FADE_OUT_S; the far shell is inset 0.3 m inside the real footprint and 0.3 m lower, so the overlap
## frames are hidden inside the real building) and `set_chunk_near(chunk, false)` when it evicts the
## chunk (far cell shown INSTANTLY, so nothing ever vanishes at any distance). No visibility_range is
## used: Godot measures it to the instance AABB centre, which would pop whole cells.
## Landmark silhouettes: Bell Tower spire, Mackey dome (dome roof), Ross-Ade bowl (extra proxy when the
## stadium is not an OSM building). Night windows: emissive speckle in the far shader.

const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const TERRAIN_DATA_PATH := "res://procgen/terrain/TerrainData.gd"
const EXTRUDER_PATH := "res://procgen/OsmBuildingExtruder.gd"
const SELF_PATH := "res://procgen/CampusFarLodBuilder.gd"

const CHUNK_SIZE_M: float = OsmCampusLoaderScript.CHUNK_SIZE_M
const INSET_M: float = 0.3
const TOP_DROP_M: float = 0.3
const FOUNDATION_SKIRT_M: float = 0.4
const SIMPLIFY_TOL_M: float = 1.2
const MAX_RING_VERTS: int = 40
const FADE_OUT_S: float = 0.45
const GROUP_NAME: StringName = &"campus_far_lod"

const ROSS_ADE_CENTER := Vector2(-372.0, -819.0)
const ROSS_ADE_BUILDER_PATH := "res://procgen/RossAdeBuilder.gd"
const ROSS_ADE_MAIN_ID := "8706157"
const ROSS_ADE_AUX_IDS: Array[String] = ["1193765873", "1122575972"]
const MACKEY_BUILDER_PATH := "res://procgen/MackeyArenaBuilder.gd"
const WALC_BUILDER_PATH := "res://procgen/WalcBuilder.gd"

## Static stats of the last build (read by tests / perf probe).
static var last_build_stats: Dictionary = {}

var _cells: Dictionary = {}        # Vector2i -> true (logical far cell per streaming chunk)
var _cell_counts: Dictionary = {}  # Vector2i -> int (buildings in the cell)
var _near: Dictionary = {}         # Vector2i -> true while the streamed chunk is mounted
var _fading: Dictionary = {}       # Vector2i -> current fade (1 = fully visible)
var _material: ShaderMaterial
# Perf: cells are merged into RENDER_GROUP_CHUNKS^2 render groups (few draw calls); per-chunk
# visibility comes from a tiny R8 mask texture (one texel per chunk) read in the vertex shader via
# the per-vertex chunk id in CUSTOM0 (fade 0 => vertices collapsed, no raster/shadow cost).
const RENDER_GROUP_CHUNKS: int = 4
var _cell_arrays: Dictionary = {}  # Vector2i -> Array of mesh arrays (build time only)
var _cell_fade: Dictionary = {}    # Vector2i -> float
var _mask_img: Image
var _mask_tex: ImageTexture
var _mask_origin: Vector2i = Vector2i.ZERO
var _mask_dirty: bool = false
var _group_count: int = 0


# ------------------------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------------------------

static func build(parent: Node3D) -> Node3D:
	var t0: int = Time.get_ticks_usec()
	var scr: Script = load(SELF_PATH)
	var node: Node3D = scr.new()
	node.name = "FarLod"
	node.call(&"_build_all")
	if is_instance_valid(parent) and node.get_parent() == null:
		parent.add_child(node)
	last_build_stats["build_ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return node


## Called by ChunkStreamer3D. near = true when the chunk's real buildings are mounted.
func set_chunk_near(chunk: Vector2i, near: bool) -> void:
	if near:
		_near[chunk] = true
		if _cells.has(chunk) and float(_cell_fade.get(chunk, 1.0)) > 0.0:
			_fading[chunk] = float(_cell_fade.get(chunk, 1.0))
			set_process(true)
	else:
		_near.erase(chunk)
		_fading.erase(chunk)
		if _cells.has(chunk):
			_set_cell_fade(chunk, 1.0)
			_flush_mask()


func is_chunk_far_visible(chunk: Vector2i) -> bool:
	return _cells.has(chunk) and float(_cell_fade.get(chunk, 1.0)) > 0.0


func get_render_group_count() -> int:
	return _group_count


func get_cell_chunks() -> Array:
	return _cells.keys()


func get_building_count() -> int:
	var n: int = 0
	for k in _cell_counts:
		n += int(_cell_counts[k])
	return n


func get_cell_building_count(chunk: Vector2i) -> int:
	return int(_cell_counts.get(chunk, 0))


func set_night_amount(v: float) -> void:
	_night_auto = false
	if _material:
		_material.set_shader_parameter(&"night_amount", v)


func sync_with_streamer(streamer: Node) -> void:
	if streamer == null or not streamer.has_method(&"get_loaded_chunks"):
		return
	for c in _near.keys():
		set_chunk_near(c, false)
	for c in streamer.call(&"get_loaded_chunks"):
		set_chunk_near(c, true)


# ------------------------------------------------------------------------------------------------
# Node lifecycle
# ------------------------------------------------------------------------------------------------

func _ready() -> void:
	add_to_group(GROUP_NAME)
	set_process(not _fading.is_empty())
	var st: Node = get_tree().get_first_node_in_group(&"campus_chunk_streamer")
	if st != null:
		sync_with_streamer(st)
	var tm := Timer.new()
	tm.name = "NightPoll"
	tm.wait_time = 1.0
	tm.autostart = true
	tm.timeout.connect(_poll_night)
	add_child(tm)
	_poll_night.call_deferred()


var _weather_ctrl: Node = null
var _night_auto: bool = true


## Night window speckle follows WeatherTimeController's clock (set_night_amount() overrides it).
func _poll_night() -> void:
	if not _night_auto or _material == null or not is_inside_tree():
		return
	if not is_instance_valid(_weather_ctrl):
		_weather_ctrl = get_tree().root.find_child("WeatherTimeController", true, false)
		if _weather_ctrl == null:
			return
	if not _weather_ctrl.has_method(&"get_time_of_day"):
		return
	var h: float = float(_weather_ctrl.call(&"get_time_of_day"))
	var night: float = clampf(1.0 - smoothstep(6.0, 7.5, h) + smoothstep(18.5, 20.0, h), 0.0, 1.0)
	_material.set_shader_parameter(&"night_amount", night)


func _process(delta: float) -> void:
	var done: Array = []
	for c in _fading:
		var f: float = float(_fading[c]) - delta / FADE_OUT_S
		if f <= 0.0:
			_set_cell_fade(c, 0.0)
			done.append(c)
		else:
			_fading[c] = f
			_set_cell_fade(c, f)
	for c in done:
		_fading.erase(c)
	_flush_mask()
	if _fading.is_empty():
		set_process(false)


func _set_cell_fade(c: Vector2i, f: float) -> void:
	_cell_fade[c] = f
	if _mask_img != null:
		var p: Vector2i = c - _mask_origin
		if p.x >= 0 and p.y >= 0 and p.x < _mask_img.get_width() and p.y < _mask_img.get_height():
			_mask_img.set_pixel(p.x, p.y, Color(f, 0.0, 0.0))
			_mask_dirty = true


func _flush_mask() -> void:
	if _mask_dirty and _mask_tex != null:
		_mask_tex.update(_mask_img)
	_mask_dirty = false


# ------------------------------------------------------------------------------------------------
# Build
# ------------------------------------------------------------------------------------------------

## Near/far seat parity (buildings 12-07): when the extruder exposes thread-safe
## `static func styled_seat_y(raw, gmin, gmax, base_y) -> float`, steep-site proxies use the same seat height as the
## near styled mesh. Set on the main thread before the FarLodCells group task; read-only in workers.
static var _seat_script: Script = null
## osm id -> styled height cap (OsmBuildingExtruder.ID_OVERRIDES[id]["h_cap"]), so proxies never poke above the near mesh.
static var _h_caps: Dictionary = {}


func _build_all() -> void:
	var t0: int = Time.get_ticks_usec()
	OsmCampusLoaderScript.ensure_loaded()
	var td: Script = null
	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		td = load(TERRAIN_DATA_PATH)
		if td != null and not bool(td.call(&"ensure_loaded")):
			td = null
	var color_hint_script: Script = null
	if ResourceLoader.exists(EXTRUDER_PATH):
		var ex: Script = load(EXTRUDER_PATH)
		if ex != null and _script_has_static(ex, &"get_building_color_hint"):
			color_hint_script = ex
		_seat_script = null
		_h_caps = {}
		if ex != null:
			var ov: Variant = ex.get_script_constant_map().get("ID_OVERRIDES", {})
			if ov is Dictionary:
				for oid: Variant in (ov as Dictionary):
					var od: Variant = (ov as Dictionary)[oid]
					if od is Dictionary and (od as Dictionary).has("h_cap"):
						_h_caps[String(oid)] = float((od as Dictionary)["h_cap"])
		if ex != null and td != null and _script_has_static(ex, &"styled_seat_y"):
			if _script_has_static(ex, &"prepare_threaded_build"):
				ex.call(&"prepare_threaded_build")  # sets the extruder's static terrain handle (main thread, idempotent)
			_seat_script = ex

	var buildings: Array = OsmCampusLoaderScript.get_all_buildings()
	var ross_info: Dictionary = _ross_ade_silhouette_info()
	var mackey_info: Dictionary = _landmark_info(MACKEY_BUILDER_PATH)
	var mackey_c: Vector2 = mackey_info.get("dome_center_xz", Vector2(-178.2, -671.5)) if not mackey_info.is_empty() else Vector2.ZERO
	var mackey_cell: Vector2i = _chunk_of(mackey_c)
	var walc_info: Dictionary = _landmark_info(WALC_BUILDER_PATH)
	var walc_ring: PackedVector2Array = _to_ring(walc_info.get("outline_xz", [])) if not walc_info.is_empty() else PackedVector2Array()
	var walc_c := Vector2.ZERO
	for wp in walc_ring:
		walc_c += wp
	if walc_ring.size() > 0:
		walc_c /= float(walc_ring.size())
	var walc_cell: Vector2i = _chunk_of(walc_c)
	var by_cell: Dictionary = {}
	var have_ross_ade: bool = false
	var ross_cell: Vector2i = _chunk_of(ROSS_ADE_CENTER)
	var counted_only: Dictionary = {}  # cell -> count of buildings covered by a landmark silhouette
	for b: Dictionary in buildings:
		var c: Vector2i = b.get("owner_chunk", Vector2i.ZERO) if b.has("owner_chunk") else _chunk_of(_center_of(b))
		var nm: String = String(b.get("name", "")).to_lower()
		var bid: String = String(b.get("id", ""))
		var is_ross_main: bool = bid.ends_with("/" + ROSS_ADE_MAIN_ID) or (nm.contains("ross") and nm.contains("ade"))
		if is_ross_main:
			have_ross_ade = true
			ross_cell = c
		if not ross_info.is_empty() and (is_ross_main or _is_ross_aux(bid)):
			counted_only[c] = int(counted_only.get(c, 0)) + 1
			continue
		if not mackey_info.is_empty() and nm.contains("mackey") and _center_of(b).distance_to(mackey_c) < 120.0:
			counted_only[c] = int(counted_only.get(c, 0)) + 1
			mackey_cell = c
			continue
		if walc_ring.size() >= 3 and (nm.contains("wilmeth") or nm.contains("active learning") or nm == "walc") \
				and _center_of(b).distance_to(walc_c) < 80.0:
			counted_only[c] = int(counted_only.get(c, 0)) + 1
			walc_cell = c
			continue
		if not by_cell.has(c):
			by_cell[c] = []
		(by_cell[c] as Array).append(b)

	# Build arrays per cell (threaded), meshes on this thread.
	var cells: Array = by_cell.keys()
	var results: Array = []
	results.resize(cells.size())
	var job := func(i: int) -> void:
		results[i] = _build_cell_arrays(by_cell[cells[i]], td, color_hint_script)
	var gid: int = WorkerThreadPool.add_group_task(job, cells.size(), -1, true, "FarLodCells")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	var t_arrays: int = Time.get_ticks_usec()

	_material = _make_material()
	var tris: int = 0
	var count: int = 0
	for i in cells.size():
		var arr: Array = results[i]
		var c: Vector2i = cells[i]
		var n_in: int = (by_cell[c] as Array).size()
		if arr.is_empty():
			continue
		_add_cell_mesh(c, arr)
		tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_cell_counts[c] = n_in
		count += n_in

	var bowl_source: String = ""
	if not ross_info.is_empty() or not have_ross_ade:
		var bowl: Array = _build_bowl_from_info(ross_info, td) if not ross_info.is_empty() else _build_ross_ade_bowl(td)
		bowl_source = "RossAdeBuilder.get_silhouette_info" if not ross_info.is_empty() else "proxy"
		var rc: Vector2i = ross_cell
		tris += (bowl[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		# The bowl shares the chunk visibility of its cell (merged with it into the cell's group).
		_add_cell_mesh(rc, bowl)
	for c2: Vector2i in counted_only:
		_cell_counts[c2] = int(_cell_counts.get(c2, 0)) + int(counted_only[c2])
		count += int(counted_only[c2])

	if not mackey_info.is_empty():
		var marr: Array = _build_mackey_from_info(mackey_info)
		tris += (marr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_add_cell_mesh(mackey_cell, marr)

	if walc_ring.size() >= 3:
		var warr: Array = _build_walc_from_info(walc_info, walc_ring)
		tris += (warr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_add_cell_mesh(walc_cell, warr)

	_finalize_groups()
	var ring_stats: Dictionary = _build_far_ring(td)
	var road_stats: Dictionary = _build_far_roads()
	var water_stats: Dictionary = _build_far_water()

	last_build_stats = {
		"buildings_total": buildings.size(),
		"buildings_in_far_lod": count,
		"cells": _cells.size(),
		"render_groups": _group_count,
		"triangles": tris,
		"arrays_ms": (t_arrays - t0) / 1000.0,
		"total_ms": (Time.get_ticks_usec() - t0) / 1000.0,
		"ross_ade_source": bowl_source if bowl_source != "" else "extruded",
		"color_hint_source": "OsmBuildingExtruder" if color_hint_script else "palette",
		"far_ring_buildings": int(ring_stats.get("buildings", 0)),
		"far_ring_triangles": int(ring_stats.get("triangles", 0)),
		"far_ring_meshes": int(ring_stats.get("meshes", 0)),
		"far_ring_ms": float(ring_stats.get("ms", 0.0)),
		"far_roads_polylines": int(road_stats.get("polylines", 0)),
		"far_roads_triangles": int(road_stats.get("triangles", 0)),
		"far_roads_bridges": int(road_stats.get("bridges", 0)),
		"far_roads_ms": float(road_stats.get("ms", 0.0)),
		"far_water_triangles": int(water_stats.get("triangles", 0)),
		"far_water_ms": float(water_stats.get("ms", 0.0)),
	}


# ------------------------------------------------------------------------------------------------
# Far ring: off-campus OSM buildings (Lafayette downtown, airport surroundings, West Lafayette
# residential) baked by tools/map/bake_far_ring.py into data/purdue/far_ring_buildings.bin.
# Render-only, always visible, no collision, no shadows, 2 merged meshes (west/east halves).
# ------------------------------------------------------------------------------------------------

const FAR_RING_PATH := "res://data/purdue/far_ring_buildings.bin"
const FAR_RING_SPLIT_X: float = -600.0
# sRGB wall palettes per kind (0 house, 1 apartment, 2 commercial, 3 industrial, 4 civic, 5 downtown)
const _RING_WALLS: Array = [
	[Color(0.86, 0.84, 0.78), Color(0.78, 0.76, 0.70), Color(0.70, 0.72, 0.74), Color(0.83, 0.79, 0.66), Color(0.66, 0.70, 0.76), Color(0.60, 0.33, 0.27), Color(0.90, 0.89, 0.86)],
	[Color(0.62, 0.38, 0.30), Color(0.78, 0.72, 0.62), Color(0.70, 0.66, 0.60), Color(0.55, 0.33, 0.27)],
	[Color(0.80, 0.78, 0.74), Color(0.72, 0.68, 0.60), Color(0.66, 0.66, 0.66), Color(0.58, 0.52, 0.46)],
	[Color(0.62, 0.64, 0.66), Color(0.56, 0.60, 0.64), Color(0.72, 0.72, 0.70)],
	[Color(0.62, 0.40, 0.32), Color(0.76, 0.72, 0.64)],
	[Color(0.58, 0.32, 0.25), Color(0.66, 0.40, 0.30), Color(0.76, 0.70, 0.60), Color(0.50, 0.30, 0.24), Color(0.70, 0.62, 0.50)],
]
const _RING_ROOFS: Array = [
	[Color(0.22, 0.22, 0.24), Color(0.30, 0.26, 0.22), Color(0.36, 0.34, 0.33), Color(0.18, 0.18, 0.19), Color(0.42, 0.30, 0.24)],
	[Color(0.30, 0.30, 0.31), Color(0.40, 0.40, 0.40)],
	[Color(0.66, 0.66, 0.65), Color(0.56, 0.56, 0.56), Color(0.74, 0.74, 0.72)],
	[Color(0.70, 0.71, 0.72), Color(0.60, 0.62, 0.64)],
	[Color(0.28, 0.30, 0.32), Color(0.36, 0.38, 0.40)],
	[Color(0.32, 0.31, 0.30), Color(0.44, 0.43, 0.42)],
]
const _RING_WINDOWS: PackedFloat32Array = [0.16, 0.45, 0.30, 0.05, 0.30, 0.42]


func _build_far_ring(td: Script) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	if not FileAccess.file_exists(FAR_RING_PATH):
		return {}
	var data: PackedByteArray = FileAccess.get_file_as_bytes(FAR_RING_PATH)
	if data.size() < 16 or data.slice(0, 4).get_string_from_ascii() != "FRB1":
		push_warning("FarLod: bad far ring file " + FAR_RING_PATH)
		return {}
	var nb: int = data.decode_u32(4)
	var nv: int = data.decode_u32(8)
	var q: float = data.decode_float(12)
	if data.size() < 16 + nb * 4 + nv * 4:
		push_warning("FarLod: truncated far ring file")
		return {}
	# Decode once, split per half.
	var halves: Array = [[], []]
	var voff: int = 16 + nb * 4
	for i in nb:
		var h0: int = 16 + i * 4
		var n: int = data[h0]
		var ring := PackedVector2Array()
		ring.resize(n)
		var cx: float = 0.0
		for k in n:
			var p := Vector2(data.decode_s16(voff) * q, data.decode_s16(voff + 2) * q)
			voff += 4
			ring[k] = p
			cx += p.x
		cx /= maxf(1.0, float(n))
		(halves[0 if cx < FAR_RING_SPLIT_X else 1] as Array).append([ring, data[h0 + 1] * 0.5, data[h0 + 2], data[h0 + 3]])
	var results: Array = [[], []]
	var job := func(hi: int) -> void:
		results[hi] = _build_ring_arrays(halves[hi], td)
	var gid: int = WorkerThreadPool.add_group_task(job, 2, -1, true, "FarRing")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	var root := Node3D.new()
	root.name = "FarRing"
	add_child(root)
	var tris: int = 0
	var meshes: int = 0
	for hi in 2:
		var arr: Array = results[hi]
		if arr.is_empty():
			continue
		# Sentinel chunk far outside the mask => always visible.
		arr = _merge_arrays([[arr, Vector2i(-100000, -100000)]])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		am.surface_set_material(0, _material)
		var mi := MeshInstance3D.new()
		mi.name = "FarRing_%s" % ("West" if hi == 0 else "East")
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(mi)
		tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		meshes += 1
	return {"buildings": nb, "triangles": tris, "meshes": meshes, "ms": (Time.get_ticks_usec() - t0) / 1000.0}


# ------------------------------------------------------------------------------------------------
# Far roads: off-campus OSM roads baked by tools/map/bake_far_roads.py (osm-data) into
# data/purdue/far_roads.bin (FRD1). Pre-clipped outside the near roads clip rect; Y is final (terrain
# + lift), so the ribbon is laid segment by segment without resampling. Tunnels skipped; bridges get a
# ~1 m deck slab with side skirts. One merged mesh, always visible, no shadows, no markings.
# ------------------------------------------------------------------------------------------------

const FAR_ROADS_PATH := "res://data/purdue/far_roads.bin"
const _ROAD_COLORS: Array = [
	Color(0.30, 0.30, 0.31), Color(0.30, 0.30, 0.31), Color(0.32, 0.32, 0.33), Color(0.33, 0.33, 0.34),
	Color(0.34, 0.34, 0.35), Color(0.36, 0.36, 0.36), Color(0.38, 0.38, 0.38), Color(0.31, 0.31, 0.32),
	Color(0.62, 0.60, 0.56),
]


func _build_far_roads() -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	if not FileAccess.file_exists(FAR_ROADS_PATH):
		return {}
	var b: PackedByteArray = FileAccess.get_file_as_bytes(FAR_ROADS_PATH)
	if b.size() < 68 or b.slice(0, 4).get_string_from_ascii() != "FRD1":
		push_warning("FarLod: bad far roads file " + FAR_ROADS_PATH)
		return {}
	var arr: Array = _build_far_roads_arrays(b)
	if arr.is_empty():
		return {}
	var stats: Dictionary = arr.pop_back()
	arr = _merge_arrays([[arr, Vector2i(-100000, -100000)]])
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	am.surface_set_material(0, _material)
	var mi := MeshInstance3D.new()
	mi.name = "FarRoads"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)
	stats["triangles"] = (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	stats["ms"] = (Time.get_ticks_usec() - t0) / 1000.0
	return stats


## Returns mesh arrays with a stats Dictionary appended as the last element (or [] on failure).
static func _build_far_roads_arrays(b: PackedByteArray) -> Array:
	var npl: int = b.decode_u32(4)
	var nvt: int = b.decode_u32(8)
	var qxz: float = b.decode_float(12)
	var qy: float = b.decode_float(16)
	if b.size() < 68 + npl * 8 + nvt * 6:
		push_warning("FarLod: truncated far roads file")
		return []
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var vo: int = 68 + npl * 8
	var bridges: int = 0
	var drawn: int = 0
	var pts := PackedVector3Array()
	for p in npl:
		var o: int = 68 + p * 8
		var n: int = b.decode_u16(o)
		var cls: int = clampi(b.decode_u8(o + 2), 0, _ROAD_COLORS.size() - 1)
		var fl: int = b.decode_u8(o + 3)
		var hw: float = maxf(1.0, b.decode_u16(o + 4) / 100.0 * 0.5)
		pts.resize(n)
		for k in n:
			pts[k] = Vector3(b.decode_s16(vo) * qxz, b.decode_s16(vo + 4) * qy, b.decode_s16(vo + 2) * qxz)
			vo += 6
		if (fl & 2) != 0 or n < 2:
			continue  # tunnel / degenerate
		var bridge: bool = (fl & 1) != 0
		var col: Color = _ROAD_COLORS[cls]
		drawn += 1
		if bridge:
			bridges += 1
		# Per-vertex side offsets (mitred, limited) so consecutive segments join without gaps.
		var sides := PackedVector3Array()
		sides.resize(n)
		for k in n:
			var d_in := Vector2.ZERO
			var d_out := Vector2.ZERO
			if k > 0:
				d_in = Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).normalized()
			if k < n - 1:
				d_out = Vector2(pts[k + 1].x - pts[k].x, pts[k + 1].z - pts[k].z).normalized()
			var d: Vector2 = (d_in + d_out)
			if d.length_squared() < 1e-6:
				d = d_out if d_out != Vector2.ZERO else d_in
			d = d.normalized()
			var perp := Vector2(-d.y, d.x)
			var ref: Vector2 = d_out if d_out != Vector2.ZERO else d_in
			var cosang: float = absf(perp.dot(Vector2(-ref.y, ref.x)))
			var scale: float = hw / maxf(cosang, 0.5)
			sides[k] = Vector3(perp.x * scale, 0.0, perp.y * scale)
		for k in n - 1:
			var a: Vector3 = pts[k]
			var c: Vector3 = pts[k + 1]
			var sa: Vector3 = sides[k]
			var sc: Vector3 = sides[k + 1]
			var v0: int = verts.size()
			verts.append(a + sa); verts.append(a - sa); verts.append(c - sc); verts.append(c + sc)
			for q in 4:
				norms.append(Vector3.UP); cols.append(col); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2.ZERO)
			idx.append_array([v0, v0 + 1, v0 + 2, v0, v0 + 2, v0 + 3])
			if bridge:
				var dn := Vector3(0.0, -1.0, 0.0)
				var deck := Color(0.55, 0.54, 0.52)
				for s in [1.0, -1.0]:
					var e0: Vector3 = a + sa * s
					var e1: Vector3 = c + sc * s
					var out_n := Vector3(sa.x * s, 0.0, sa.z * s).normalized()
					var v1: int = verts.size()
					verts.append(e0); verts.append(e1); verts.append(e1 + dn); verts.append(e0 + dn)
					for q in 4:
						norms.append(out_n); cols.append(deck); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2.ZERO)
					idx.append_array([v1, v1 + 1, v1 + 2, v1, v1 + 2, v1 + 3])
				var v2: int = verts.size()
				verts.append(a + sa + dn); verts.append(c + sc + dn); verts.append(c - sc + dn); verts.append(a - sa + dn)
				for q in 4:
					norms.append(Vector3.DOWN); cols.append(deck); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2.ZERO)
				idx.append_array([v2, v2 + 1, v2 + 2, v2, v2 + 2, v2 + 3])
	if idx.is_empty():
		return []
	idx = _fix_winding(verts, norms, idx)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = idx
	arr.append({"polylines": drawn, "bridges": bridges})
	return arr


# ------------------------------------------------------------------------------------------------
# Far water: the Wabash beyond the near water fade band (OSM relation/1603405), baked by
# tools/map/bake_far_water.py into data/purdue/far_water.bin (FWT1). Y is final (DEM river level +
# lift). Opaque and cheap; it dithers IN across walkways' near-water fade band (same rects and noise
# as shaders/foliage_water.gdshader, inverted), so the river never ends in a grass channel.
# ------------------------------------------------------------------------------------------------

const FAR_WATER_PATH := "res://data/purdue/far_water.bin"


func _build_far_water() -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	if not FileAccess.file_exists(FAR_WATER_PATH):
		return {}
	var b: PackedByteArray = FileAccess.get_file_as_bytes(FAR_WATER_PATH)
	if b.size() < 52 or b.slice(0, 4).get_string_from_ascii() != "FWT1":
		push_warning("FarLod: bad far water file " + FAR_WATER_PATH)
		return {}
	var nv: int = b.decode_u32(4)
	var nt: int = b.decode_u32(8)
	var qxz: float = b.decode_float(12)
	var qy: float = b.decode_float(16)
	if b.size() < 52 + nv * 6 + nt * 12:
		push_warning("FarLod: truncated far water file")
		return {}
	var inner := Vector4(b.decode_float(20), b.decode_float(24), b.decode_float(28), b.decode_float(32))
	var outer := Vector4(b.decode_float(36), b.decode_float(40), b.decode_float(44), b.decode_float(48))
	var verts := PackedVector3Array()
	verts.resize(nv)
	var norms := PackedVector3Array()
	norms.resize(nv)
	norms.fill(Vector3.UP)
	var o: int = 52
	for i in nv:
		verts[i] = Vector3(b.decode_s16(o) * qxz, b.decode_s16(o + 4) * qy, b.decode_s16(o + 2) * qxz)
		o += 6
	var idx: PackedInt32Array = b.slice(o, o + nt * 12).to_int32_array()
	if idx.is_empty():
		return {}
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := Shader.new()
	sh.code = FAR_WATER_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter(&"edge_inner", inner)
	m.set_shader_parameter(&"edge_outer", outer)
	am.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.name = "FarWater"
	mi.mesh = am
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(mi)
	return {"triangles": nt, "ms": (Time.get_ticks_usec() - t0) / 1000.0}


const FAR_WATER_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Same look as the near river (foliage_water.gdshader: silty river_color, deep = 0.55x), opaque.
uniform vec3 river_color : source_color = vec3(0.33, 0.31, 0.22);
uniform vec2 flow_dir = vec2(0.35, 0.94);
// Near-water fade band (alpha 1 at inner, 0 at outer); the far surface uses the complement.
uniform vec4 edge_inner = vec4(-2800.0, -2000.0, 1520.0, 2165.0);
uniform vec4 edge_outer = vec4(-3180.0, -2380.0, 1900.0, 2545.0);
varying vec3 v_world;

float hash12(vec2 p) {
\tvec3 p3 = fract(vec3(p.xyx) * 0.1031);
\tp3 += dot(p3, p3.yzx + 33.33);
\treturn fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
\tvec2 i = floor(p);
\tvec2 f = fract(p);
\tf = f * f * (3.0 - 2.0 * f);
\treturn mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
\tv_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
\tvec2 t_lo = (edge_inner.xy - v_world.xz) / max(edge_inner.xy - edge_outer.xy, vec2(1.0));
\tvec2 t_hi = (v_world.xz - edge_inner.zw) / max(edge_outer.zw - edge_inner.zw, vec2(1.0));
\tfloat t_edge = max(max(t_lo.x, t_lo.y), max(t_hi.x, t_hi.y));
\tt_edge = clamp(t_edge + (vnoise(v_world.xz * 0.012) - 0.5) * 0.35 * clamp(t_edge * 4.0, 0.0, 1.0) * clamp((1.0 - t_edge) * 4.0, 0.0, 1.0), 0.0, 1.0);
\t// reach full coverage early: it sits below the (still visible) near surface in the band
\tfloat cov = smoothstep(0.0, 0.55, t_edge);
\tif (cov < 0.999 && hash12(floor(FRAGCOORD.xy)) >= cov) {
\t\tdiscard;
\t}
\tvec2 p = v_world.xz * 0.05 - flow_dir * TIME * 0.04;
\tfloat n = vnoise(p) * 0.6 + vnoise(p * 2.7 + vec2(TIME * 0.03, 0.0)) * 0.4;
\tvec3 nw = normalize(vec3((n - 0.5) * 0.08, 1.0, (vnoise(p.yx * 1.9) - 0.5) * 0.08));
\tNORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
\tALBEDO = river_color * mix(0.5, 0.62, n);
\tROUGHNESS = 0.08;
\tMETALLIC = 0.0;
\tSPECULAR = 0.55;
}
"""


static func _build_ring_arrays(list: Array, td: Script) -> Array:
	if list.is_empty():
		return []
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for rec: Array in list:
		var ring: PackedVector2Array = rec[0]
		var h: float = maxf(3.0, float(rec[1]))
		var kind: int = clampi(int(rec[2]), 0, 5)
		var shade: int = int(rec[3])
		var n: int = ring.size()
		if n < 3:
			continue
		var base: float = 0.0
		if td != null:
			base = INF
			var step: int = maxi(1, n / 8)
			for k in range(0, n, step):
				base = minf(base, float(td.call(&"height_at", ring[k].x, ring[k].y)))
		base -= 0.6
		var walls: Array = _RING_WALLS[kind]
		var roofs: Array = _RING_ROOFS[kind]
		var wall: Color = walls[shade % walls.size()]
		wall = wall.darkened(float((shade >> 3) % 7) * 0.025)
		var roofc: Color = roofs[(shade >> 2) % roofs.size()]
		var seed: float = float(shade) / 255.0
		var win: float = _RING_WINDOWS[kind]
		var gable: bool = kind == 0 and n == 4
		var ridge_h: float = 0.0
		var r0 := Vector2.ZERO
		var r1 := Vector2.ZERO
		var long_first: bool = true
		if gable:
			var l01: float = ring[0].distance_to(ring[1])
			var l12: float = ring[1].distance_to(ring[2])
			long_first = l01 >= l12
			var short_len: float = l12 if long_first else l01
			ridge_h = clampf(short_len * 0.3, 1.4, 4.0)
		var eave: float = base + 0.6 + (maxf(h - ridge_h, 2.8) if gable else h)
		var perim: float = 0.0
		for i in n:
			var a: Vector2 = ring[i]
			var c: Vector2 = ring[(i + 1) % n]
			var e: Vector2 = c - a
			var el: float = e.length()
			if el < 0.01:
				continue
			var nrm := Vector3(e.y, 0.0, -e.x) / el
			var v0: int = verts.size()
			verts.append(Vector3(a.x, base, a.y)); verts.append(Vector3(c.x, base, c.y))
			verts.append(Vector3(c.x, eave, c.y)); verts.append(Vector3(a.x, eave, a.y))
			for k in 4:
				norms.append(nrm); cols.append(wall); uv2s.append(Vector2(seed, win))
			var wh: float = eave - base
			uvs.append(Vector2(perim, 0.0)); uvs.append(Vector2(perim + el, 0.0))
			uvs.append(Vector2(perim + el, wh)); uvs.append(Vector2(perim, wh))
			idx.append_array([v0, v0 + 2, v0 + 1, v0, v0 + 3, v0 + 2])
			perim += el
		if gable:
			var p0: Vector2 = ring[0]; var p1: Vector2 = ring[1]; var p2: Vector2 = ring[2]; var p3: Vector2 = ring[3]
			if not long_first:
				# rotate so p0-p1 is a long edge
				var t: Vector2 = p0
				p0 = p1; p1 = p2; p2 = p3; p3 = t
			r0 = (p3 + p0) * 0.5
			r1 = (p1 + p2) * 0.5
			var ry: float = eave + ridge_h
			var E0 := Vector3(p0.x, eave, p0.y); var E1 := Vector3(p1.x, eave, p1.y)
			var E2 := Vector3(p2.x, eave, p2.y); var E3 := Vector3(p3.x, eave, p3.y)
			var R0 := Vector3(r0.x, ry, r0.y); var R1 := Vector3(r1.x, ry, r1.y)
			for quad: Array in [[E0, E1, R1, R0], [E2, E3, R0, R1]]:
				var fn: Vector3 = ((quad[1] as Vector3) - (quad[0] as Vector3)).cross((quad[3] as Vector3) - (quad[0] as Vector3)).normalized()
				if fn.y < 0.0:
					fn = -fn
				var v1: int = verts.size()
				for pv: Vector3 in quad:
					verts.append(pv); norms.append(fn); cols.append(roofc); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2(seed, 0.0))
				idx.append_array([v1, v1 + 1, v1 + 2, v1, v1 + 2, v1 + 3])
			for tri: Array in [[E1, E2, R1], [E3, E0, R0]]:
				var ed: Vector3 = (tri[1] as Vector3) - (tri[0] as Vector3)
				var gn := Vector3(ed.z, 0.0, -ed.x).normalized()
				var v2: int = verts.size()
				for pv2: Vector3 in tri:
					verts.append(pv2); norms.append(gn); cols.append(wall); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2(seed, 0.0))
				idx.append_array([v2, v2 + 1, v2 + 2])
		else:
			var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
			if tri_idx.is_empty():
				continue
			var v3: int = verts.size()
			for p in ring:
				verts.append(Vector3(p.x, eave, p.y)); norms.append(Vector3.UP); cols.append(roofc); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2(seed, 0.0))
			for t2 in tri_idx:
				idx.append(v3 + t2)
	if idx.is_empty():
		return []
	idx = _fix_winding(verts, norms, idx)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


## Mackey Arena from MackeyArenaBuilder.get_silhouette_info(): brick drum, stone fascia,
## copper dome (4 bands), addition outline extruded to wrap height.
static func _build_mackey_from_info(info: Dictionary) -> Array:
	var B := _Buf.new()
	var C: Vector2 = info.get("dome_center_xz", Vector2(-178.2, -671.5))
	var by: float = float(info.get("base_y", 0.0)) - 0.6
	var rd: float = float(info.get("drum_radius", 46.9))
	var rf: float = maxf(float(info.get("fascia_radius", rd + 1.0)), rd)
	var dtop: float = float(info.get("drum_top_y", by + 14.0))
	var ftop: float = maxf(float(info.get("fascia_top_y", dtop + 4.0)), dtop)
	var apex: float = maxf(float(info.get("dome_apex_y", ftop + 10.0)), ftop + 1.0)
	var brick := Color(0.58, 0.33, 0.26)
	var stone := Color(0.80, 0.78, 0.72)
	var copper := Color(0.74, 0.56, 0.43)
	var roof := Color(0.74, 0.74, 0.72)
	var seg: int = 32
	for i in seg:
		var a0: float = TAU * float(i) / seg
		var a1: float = TAU * float(i + 1) / seg
		var d0 := Vector2(cos(a0), sin(a0)); var d1 := Vector2(cos(a1), sin(a1))
		var out := Vector3((d0.x + d1.x) * 0.5, 0.0, (d0.y + d1.y) * 0.5)
		var p0: Vector2 = C + d0 * rd; var p1: Vector2 = C + d1 * rd
		B.quad(Vector3(p0.x, by, p0.y), Vector3(p1.x, by, p1.y), Vector3(p1.x, dtop, p1.y), Vector3(p0.x, dtop, p0.y), brick, Rect2(0, 0, 1, dtop - by), 0.37, 0.25, out)
		var q0: Vector2 = C + d0 * rf; var q1: Vector2 = C + d1 * rf
		B.quad(Vector3(q0.x, dtop, q0.y), Vector3(q1.x, dtop, q1.y), Vector3(q1.x, ftop, q1.y), Vector3(q0.x, ftop, q0.y), stone, Rect2(-1, -1, 0, 0), 0.37, 0.0, out)
		if rf > rd + 0.05:
			B.quad(Vector3(p0.x, dtop, p0.y), Vector3(p1.x, dtop, p1.y), Vector3(q1.x, dtop, q1.y), Vector3(q0.x, dtop, q0.y), stone, Rect2(-1, -1, 0, 0), 0.37, 0.0, Vector3.DOWN)
		var bands: int = 4
		for k in bands:
			var t0: float = float(k) / bands * PI * 0.5
			var t1: float = float(k + 1) / bands * PI * 0.5
			var r0: float = rf * cos(t0)
			var r1: float = maxf(rf * cos(t1), 0.05)
			var y0: float = ftop + (apex - ftop) * sin(t0)
			var y1: float = ftop + (apex - ftop) * sin(t1)
			var hint := Vector3(out.x * cos(t0), sin(t0) + 0.2, out.z * cos(t0))
			B.quad(Vector3(C.x + d0.x * r0, y0, C.y + d0.y * r0), Vector3(C.x + d1.x * r0, y0, C.y + d1.y * r0),
				Vector3(C.x + d1.x * r1, y1, C.y + d1.y * r1), Vector3(C.x + d0.x * r1, y1, C.y + d0.y * r1),
				copper, Rect2(-1, -1, 0, 0), 0.37, 0.0, hint)
	var add: PackedVector2Array = _to_ring(info.get("addition_outline_xz", []))
	if add.size() >= 3:
		var wt: float = float(info.get("wrap_top_y", by + 12.0))
		var sa: float = _area(add)
		var n: int = add.size()
		var per: float = 0.0
		for i in n:
			var a: Vector2 = add[i]
			var c: Vector2 = add[(i + 1) % n]
			var e: Vector2 = c - a
			if e.length() < 0.01:
				continue
			var nrm := Vector3(e.y, 0.0, -e.x).normalized() * (1.0 if sa > 0.0 else -1.0)
			B.quad(Vector3(a.x, by, a.y), Vector3(c.x, by, c.y), Vector3(c.x, wt, c.y), Vector3(a.x, wt, a.y), brick,
				Rect2(per, 0.0, e.length(), wt - by), 0.61, 0.3, nrm)
			per += e.length()
		B.cap(add, wt, roof, 0.61)
	var arr: Array = B.to_arrays()
	arr[Mesh.ARRAY_INDEX] = _fix_winding(arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX])
	return arr


## WALC from WalcBuilder.get_silhouette_info(): brick/glass outline extruded to the roof, parapet
## band, flat roof and the atrium skylight box.
static func _build_walc_from_info(info: Dictionary, ring: PackedVector2Array) -> Array:
	var B := _Buf.new()
	var by: float = float(info.get("base_y", 0.0)) - 0.6
	var top: float = float(info.get("roof_y", by + 20.0))
	var ptop: float = maxf(float(info.get("parapet_top_y", top + 1.0)), top)
	var brick := Color(0.56, 0.35, 0.27)
	var stone := Color(0.78, 0.75, 0.68)
	var roof := Color(0.52, 0.53, 0.54)
	var glass := Color(0.45, 0.55, 0.62)
	var sa: float = _area(ring)
	var n: int = ring.size()
	var per: float = 0.0
	for i in n:
		var a: Vector2 = ring[i]
		var c: Vector2 = ring[(i + 1) % n]
		var e: Vector2 = c - a
		if e.length() < 0.01:
			continue
		var nrm := Vector3(e.y, 0.0, -e.x).normalized() * (1.0 if sa > 0.0 else -1.0)
		B.quad(Vector3(a.x, by, a.y), Vector3(c.x, by, c.y), Vector3(c.x, top, c.y), Vector3(a.x, top, a.y), brick,
			Rect2(per, 0.0, e.length(), top - by), 0.53, 0.55, nrm)
		if ptop > top + 0.05:
			B.quad(Vector3(a.x, top, a.y), Vector3(c.x, top, c.y), Vector3(c.x, ptop, c.y), Vector3(a.x, ptop, a.y), stone,
				Rect2(-1, -1, 0, 0), 0.53, 0.0, nrm)
		per += e.length()
	B.cap(ring, top, roof, 0.53)
	var sc: Vector2 = info.get("atrium_skylight_center_xz", Vector2.INF)
	if sc.is_finite():
		var sy: float = float(info.get("atrium_skylight_top_y", top + 3.0))
		var hs: float = 7.0
		var corners: Array[Vector2] = [sc + Vector2(-hs, -hs), sc + Vector2(hs, -hs), sc + Vector2(hs, hs), sc + Vector2(-hs, hs)]
		for k in 4:
			var p0: Vector2 = corners[k]
			var p1: Vector2 = corners[(k + 1) % 4]
			var mid: Vector2 = (p0 + p1) * 0.5 - sc
			B.quad(Vector3(p0.x, top, p0.y), Vector3(p1.x, top, p1.y), Vector3(p1.x, sy, p1.y), Vector3(p0.x, sy, p0.y), glass,
				Rect2(-1, -1, 0, 0), 0.53, 0.0, Vector3(mid.x, 0.0, mid.y))
		B.cap(PackedVector2Array(corners), sy, glass, 0.53)
	var arr: Array = B.to_arrays()
	arr[Mesh.ARRAY_INDEX] = _fix_winding(arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], arr[Mesh.ARRAY_INDEX])
	return arr


static func _landmark_info(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var s: Script = load(path)
	if s == null or not _script_has_static(s, &"get_silhouette_info"):
		return {}
	var v: Variant = s.call(&"get_silhouette_info")
	return v if v is Dictionary else {}


static func _is_ross_aux(bid: String) -> bool:
	for a: String in ROSS_ADE_AUX_IDS:
		if bid.ends_with("/" + a):
			return true
	return false


static func _ross_ade_silhouette_info() -> Dictionary:
	if not ResourceLoader.exists(ROSS_ADE_BUILDER_PATH):
		return {}
	var s: Script = load(ROSS_ADE_BUILDER_PATH)
	if s == null or not _script_has_static(s, &"get_silhouette_info"):
		return {}
	var v: Variant = s.call(&"get_silhouette_info")
	if v is Dictionary and _to_ring((v as Dictionary).get("bowl_outer_polygon_xz", [])).size() >= 8:
		return v
	return {}


static func _to_ring(v: Variant) -> PackedVector2Array:
	if v is PackedVector2Array:
		return v
	var out := PackedVector2Array()
	if v is Array:
		for p in v:
			if p is Vector2:
				out.append(p)
			elif p is Array and p.size() >= 2:
				out.append(Vector2(float(p[0]), float(p[1])))
	return out


func _add_cell_mesh(c: Vector2i, arr: Array) -> void:
	_cells[c] = true
	if not _cell_counts.has(c):
		_cell_counts[c] = 0
	(_cell_arrays.get_or_add(c, []) as Array).append(arr)


## Merges all logical cells into RENDER_GROUP_CHUNKS x RENDER_GROUP_CHUNKS render groups and creates
## the per-chunk fade mask texture.
func _finalize_groups() -> void:
	if _cells.is_empty():
		return
	var mn := Vector2i(1 << 30, 1 << 30)
	var mx := Vector2i(-(1 << 30), -(1 << 30))
	for c: Vector2i in _cells:
		mn = Vector2i(mini(mn.x, c.x), mini(mn.y, c.y))
		mx = Vector2i(maxi(mx.x, c.x), maxi(mx.y, c.y))
	_mask_origin = mn
	var sz: Vector2i = mx - mn + Vector2i.ONE
	_mask_img = Image.create(sz.x, sz.y, false, Image.FORMAT_R8)
	_mask_img.fill(Color(1, 0, 0))
	for c: Vector2i in _cell_fade:
		var p: Vector2i = c - mn
		_mask_img.set_pixel(p.x, p.y, Color(float(_cell_fade[c]), 0, 0))
	_mask_tex = ImageTexture.create_from_image(_mask_img)
	_mask_dirty = false
	_material.set_shader_parameter(&"chunk_mask", _mask_tex)
	_material.set_shader_parameter(&"mask_origin", Vector2(mn))
	_material.set_shader_parameter(&"mask_size", Vector2(sz))
	var groups: Dictionary = {}  # Vector2i -> Array of [arr, chunk]
	for c: Vector2i in _cell_arrays:
		var g := Vector2i(floori(float(c.x) / RENDER_GROUP_CHUNKS), floori(float(c.y) / RENDER_GROUP_CHUNKS))
		var lst: Array = groups.get_or_add(g, [])
		for arr: Array in _cell_arrays[c]:
			lst.append([arr, c])
	_group_count = 0
	for g: Vector2i in groups:
		var merged: Array = _merge_arrays(groups[g])
		if merged.is_empty():
			continue
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		am.surface_set_material(0, _material)
		var mi := MeshInstance3D.new()
		mi.name = "FarGroup_%d_%d" % [g.x, g.y]
		mi.mesh = am
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
		_group_count += 1
	_cell_arrays.clear()


## items: Array of [mesh_arrays, chunk: Vector2i]. Concatenates and tags every vertex with its chunk
## id in CUSTOM0 (RG float).
static func _merge_arrays(items: Array) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var cust := PackedFloat32Array()
	for it: Array in items:
		var a: Array = it[0]
		var ch: Vector2i = it[1]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nv: int = v.size()
		if nv == 0:
			continue
		var base: int = verts.size()
		verts.append_array(v)
		norms.append_array(a[Mesh.ARRAY_NORMAL])
		var ca: Variant = a[Mesh.ARRAY_COLOR]
		if ca is PackedColorArray and (ca as PackedColorArray).size() == nv:
			cols.append_array(ca)
		else:
			for k in nv:
				cols.append(Color(0.7, 0.7, 0.7))
		var ua: Variant = a[Mesh.ARRAY_TEX_UV]
		if ua is PackedVector2Array and (ua as PackedVector2Array).size() == nv:
			uvs.append_array(ua)
		else:
			for k in nv:
				uvs.append(Vector2(-1, -1))
		var u2: Variant = a[Mesh.ARRAY_TEX_UV2]
		if u2 is PackedVector2Array and (u2 as PackedVector2Array).size() == nv:
			uv2s.append_array(u2)
		else:
			for k in nv:
				uv2s.append(Vector2.ZERO)
		var ia: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var i0: int = idx.size()
		idx.append_array(ia)
		if base != 0:
			for k in range(i0, idx.size()):
				idx[k] += base
		var c0: int = cust.size()
		cust.resize(c0 + nv * 2)
		var fx: float = float(ch.x)
		var fy: float = float(ch.y)
		for k in nv:
			cust[c0 + k * 2] = fx
			cust[c0 + k * 2 + 1] = fy
	if idx.is_empty():
		return []
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_CUSTOM0] = cust
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


static func _script_has_static(s: Script, m: StringName) -> bool:
	for d: Dictionary in s.get_script_method_list():
		if StringName(d.get("name", "")) == m:
			return true
	return false


static func _chunk_of(xz: Vector2) -> Vector2i:
	return Vector2i(floori(xz.x / CHUNK_SIZE_M), floori(xz.y / CHUNK_SIZE_M))


static func _center_of(b: Dictionary) -> Vector2:
	var v: Variant = b.get("center_vec2", b.get("center_xz", null))
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	var ring: PackedVector2Array = _ring_of(b)
	var s := Vector2.ZERO
	for p in ring:
		s += p
	return s / maxf(1.0, float(ring.size()))


static func _ring_of(b: Dictionary) -> PackedVector2Array:
	var v: Variant = b.get("outer_ring", b.get("footprint_xz", PackedVector2Array()))
	if v is PackedVector2Array:
		return v
	var out := PackedVector2Array()
	if v is Array:
		for p in v:
			if p is Vector2:
				out.append(p)
			elif p is Array and p.size() >= 2:
				out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func _f(b: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = b.get(key, null)
	if v == null:
		return fallback
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
		return float(v)
	if typeof(v) == TYPE_STRING and String(v).is_valid_float():
		return float(v)
	return fallback


# ---- geometry ----------------------------------------------------------------------------------

static func _simplify(ring: PackedVector2Array) -> PackedVector2Array:
	# Drop near-duplicate and near-collinear vertices, then cap vertex count.
	var pts := PackedVector2Array()
	for p in ring:
		if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(p) > 0.25:
			pts.append(p)
	if pts.size() > 3 and pts[0].distance_squared_to(pts[pts.size() - 1]) <= 0.25:
		pts.remove_at(pts.size() - 1)
	var tol: float = SIMPLIFY_TOL_M
	var guard: int = 0
	while guard < 6:
		guard += 1
		var changed: bool = true
		while changed and pts.size() > 4:
			changed = false
			var i: int = 0
			while i < pts.size() and pts.size() > 4:
				var a: Vector2 = pts[(i - 1 + pts.size()) % pts.size()]
				var b: Vector2 = pts[i]
				var c: Vector2 = pts[(i + 1) % pts.size()]
				var ac: Vector2 = c - a
				var l: float = ac.length()
				var d: float = absf(ac.cross(b - a)) / maxf(l, 0.001) if l > 0.001 else 0.0
				if d < tol:
					pts.remove_at(i)
					changed = true
				else:
					i += 1
		if pts.size() <= MAX_RING_VERTS:
			break
		tol *= 1.8
	return pts


static func _inset(ring: PackedVector2Array, d: float) -> PackedVector2Array:
	var res: Array = Geometry2D.offset_polygon(ring, -d, Geometry2D.JOIN_MITER)
	var best := PackedVector2Array()
	var best_a: float = 0.0
	for r: PackedVector2Array in res:
		var a: float = absf(_area(r))
		if a > best_a:
			best_a = a
			best = r
	if best.size() < 3 or best_a < 0.6 * absf(_area(ring)):
		return ring
	if _area(best) < 0.0:
		best.reverse()
	return best


static func _area(r: PackedVector2Array) -> float:
	var s: float = 0.0
	for i in r.size():
		var a: Vector2 = r[i]
		var b: Vector2 = r[(i + 1) % r.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _is_convex(r: PackedVector2Array) -> bool:
	return Geometry2D.convex_hull(r).size() - 1 == r.size()


static func _hash01(s: String) -> float:
	return float(absi(s.hash()) % 10007) / 10007.0


static func _palette(b: Dictionary) -> Array:
	# returns [wall Color, roof Color, window_density]
	var style: String = (String(b.get("style", "")) + " " + String(b.get("material_hint", "")) + " " + String(b.get("osm_building", "")) + " " + String(b.get("category", ""))).to_lower()
	var roof_shape: String = String(b.get("roof_shape", "")).to_lower()
	var wall := Color(0.56, 0.29, 0.21)
	var roof := Color(0.36, 0.36, 0.37)
	var win: float = 0.35
	if style.contains("glass") or style.contains("modern"):
		wall = Color(0.36, 0.42, 0.47); win = 0.45
	elif style.contains("gothic"):
		wall = Color(0.60, 0.36, 0.26); roof = Color(0.42, 0.22, 0.16)
	elif style.contains("garage") or style.contains("parking"):
		wall = Color(0.60, 0.60, 0.58); roof = Color(0.46, 0.46, 0.46); win = 0.0
	elif style.contains("hangar") or style.contains("industrial") or style.contains("warehouse"):
		wall = Color(0.55, 0.57, 0.58); roof = Color(0.48, 0.49, 0.5); win = 0.05
	elif style.contains("greenhouse"):
		wall = Color(0.70, 0.80, 0.80); roof = Color(0.75, 0.84, 0.85); win = 0.0
	elif style.contains("church"):
		wall = Color(0.64, 0.58, 0.50); roof = Color(0.28, 0.29, 0.31); win = 0.1
	elif style.contains("athletic") or style.contains("stadium") or style.contains("sport"):
		wall = Color(0.62, 0.60, 0.58); roof = Color(0.55, 0.56, 0.58); win = 0.1
	elif style.contains("house") or style.contains("detached") or style.contains("residential_house"):
		wall = Color(0.74, 0.70, 0.63); roof = Color(0.27, 0.25, 0.24); win = 0.25
	elif style.contains("apartment"):
		wall = Color(0.62, 0.50, 0.42); roof = Color(0.33, 0.32, 0.32); win = 0.4
	elif style.contains("dorm") or bool(b.get("is_residence_hall", false)):
		wall = Color(0.58, 0.31, 0.23); win = 0.5
	elif style.contains("limestone") and not style.contains("brick"):
		wall = Color(0.78, 0.74, 0.66)
	if roof_shape in ["hipped", "gabled", "pyramidal", "mansard", "gambrel", "half-hipped", "skillion"] and not style.contains("glass"):
		if roof == Color(0.36, 0.36, 0.37):
			roof = Color(0.27, 0.29, 0.32)
	# per-building tint variation (+-6 %)
	var h: float = _hash01(String(b.get("id", b.get("name", ""))))
	wall = wall.lerp(wall * 1.12, h) if h > 0.5 else wall.lerp(wall * 0.9, 1.0 - h)
	return [wall, roof, win]


static func _build_cell_arrays(list: Array, td: Script, color_hint_script: Script) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	for b: Dictionary in list:
		var ring0: PackedVector2Array = _ring_of(b)
		if ring0.size() < 3:
			continue
		if _area(ring0) < 0.0:
			ring0 = ring0.duplicate()
			ring0.reverse()
		var ring: PackedVector2Array = _simplify(ring0)
		if ring.size() < 3:
			ring = ring0
		ring = _inset(ring, INSET_M)
		if ring.size() < 3 or absf(_area(ring)) < 1.0:
			continue
		# heights
		var gmin: float = _f(b, "ground_min_y", NAN)
		var gmax: float = _f(b, "ground_max_y", NAN)
		if is_nan(gmin) or is_nan(gmax):
			if td != null:
				gmin = INF; gmax = -INF
				for p in ring:
					var hy: float = float(td.call(&"height_at", p.x, p.y))
					gmin = minf(gmin, hy); gmax = maxf(gmax, hy)
			else:
				gmin = 0.0; gmax = 0.0
		var base_y: float = _f(b, "base_y", gmin + clampf(gmax - gmin, 0.0, 0.6))
		if _seat_script != null and gmax - gmin > 2.0:
			base_y = float(_seat_script.call(&"styled_seat_y", b, gmin, gmax, base_y))
		var height: float = maxf(2.5, _f(b, "height_m", 4.0 * maxf(1.0, _f(b, "levels", 2.0))))
		if not _h_caps.is_empty():
			var hid: String = String(b.get("id", ""))
			if _h_caps.has(hid):
				height = minf(height, float(_h_caps[hid]))
		var top: float = base_y + height - TOP_DROP_M
		var bottom: float = gmin - FOUNDATION_SKIRT_M
		var pal: Array = _palette(b)
		var wall: Color = pal[0]
		var roofc: Color = pal[1]
		var win: float = pal[2]
		if color_hint_script != null:
			var hint: Variant = color_hint_script.call(&"get_building_color_hint", b)
			if hint is Color:
				wall = hint
			elif hint is Dictionary:
				wall = (hint as Dictionary).get("wall", wall)
				roofc = (hint as Dictionary).get("roof", roofc)
		var seed: float = _hash01(String(b.get("id", "")) + "w")
		var nm: String = String(b.get("name", "")).to_lower()
		var roof_shape: String = String(b.get("roof_shape", "")).to_lower()
		var area: float = absf(_area(ring))
		# roof form
		var roof_kind: int = 0  # 0 flat, 1 pyramid-fan, 2 dome
		var rise: float = 0.0
		if nm.contains("bell tower"):
			roof_kind = 1
			rise = minf(8.0, height * 0.16)
			top -= rise
		elif nm.contains("mackey") or roof_shape == "dome" or roof_shape == "onion":
			roof_kind = 2
			rise = clampf(sqrt(area) * 0.16, 3.0, 18.0)
			if nm.contains("mackey"):
				top = minf(top, base_y + 12.0)
		elif roof_shape in ["hipped", "pyramidal", "gabled", "half-hipped", "mansard"] and area < 3000.0 and _is_convex(ring):
			roof_kind = 1
			rise = clampf(sqrt(area) * 0.18, 1.5, 6.0)
		var wall_h: float = top - base_y
		# walls (+ skirt). UV.x = perimeter metres, UV.y = metres above base (windows only above 0)
		var perim: float = 0.0
		var n: int = ring.size()
		for i in n:
			var a: Vector2 = ring[i]
			var c: Vector2 = ring[(i + 1) % n]
			var e: Vector2 = c - a
			var el: float = e.length()
			if el < 0.01:
				continue
			var nrm := Vector3(e.y, 0.0, -e.x) / el  # outward for CCW (x right, z down) rings
			var v0: int = verts.size()
			verts.append(Vector3(a.x, bottom, a.y)); verts.append(Vector3(c.x, bottom, c.y))
			verts.append(Vector3(c.x, top, c.y)); verts.append(Vector3(a.x, top, a.y))
			for k in 4:
				norms.append(nrm)
				cols.append(wall)
				uv2s.append(Vector2(seed, win))
			uvs.append(Vector2(perim, bottom - base_y)); uvs.append(Vector2(perim + el, bottom - base_y))
			uvs.append(Vector2(perim + el, wall_h)); uvs.append(Vector2(perim, wall_h))
			idx.append_array([v0, v0 + 2, v0 + 1, v0, v0 + 3, v0 + 2])
			perim += el
		# roof
		var ctr := Vector2.ZERO
		for p in ring:
			ctr += p
		ctr /= float(n)
		if roof_kind == 0:
			var tri: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
			if tri.is_empty():
				tri = Geometry2D.triangulate_polygon(Geometry2D.convex_hull(ring).slice(0, -1))
				ring = Geometry2D.convex_hull(ring).slice(0, -1)
			var r0: int = verts.size()
			for p in ring:
				verts.append(Vector3(p.x, top, p.y))
				norms.append(Vector3.UP)
				cols.append(roofc)
				uvs.append(Vector2(-1.0, -1.0))
				uv2s.append(Vector2(seed, 0.0))
			for t in range(0, tri.size(), 3):
				idx.append_array([r0 + tri[t], r0 + tri[t + 2], r0 + tri[t + 1]])
		elif roof_kind == 1:
			var apex := Vector3(ctr.x, top + rise, ctr.y)
			for i in n:
				var a2: Vector2 = ring[i]
				var c2: Vector2 = ring[(i + 1) % n]
				var pa := Vector3(a2.x, top, a2.y)
				var pc := Vector3(c2.x, top, c2.y)
				var fn: Vector3 = (pc - pa).cross(apex - pa).normalized() * -1.0
				if fn.y < 0.0:
					fn = -fn
				var t0: int = verts.size()
				verts.append(pa); verts.append(pc); verts.append(apex)
				for k in 3:
					norms.append(fn); cols.append(roofc); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2(seed, 0.0))
				idx.append_array([t0, t0 + 2, t0 + 1])
		else:
			var rings_n: int = 5
			var prev: PackedVector3Array = PackedVector3Array()
			for p in ring:
				prev.append(Vector3(p.x, top, p.y))
			for k in range(1, rings_n + 1):
				var th: float = float(k) / float(rings_n) * PI * 0.5
				var s: float = cos(th)
				var y: float = top + sin(th) * rise
				var cur := PackedVector3Array()
				for p in ring:
					var q: Vector2 = ctr + (p - ctr) * s
					cur.append(Vector3(q.x, y, q.y))
				for i in n:
					var j: int = (i + 1) % n
					var q0: int = verts.size()
					verts.append(prev[i]); verts.append(prev[j]); verts.append(cur[j]); verts.append(cur[i])
					var fn2: Vector3 = (prev[j] - prev[i]).cross(cur[i] - prev[i]).normalized() * -1.0
					if fn2.y < 0.0:
						fn2 = -fn2
					for m in 4:
						norms.append(fn2); cols.append(roofc); uvs.append(Vector2(-1, -1)); uv2s.append(Vector2(seed, 0.0))
					idx.append_array([q0, q0 + 2, q0 + 1, q0, q0 + 3, q0 + 2])
				prev = cur
	if verts.is_empty():
		return []
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_INDEX] = _fix_winding(verts, norms, idx)
	return arr


## Godot front faces are clockwise: front normal = -(p1-p0)x(p2-p0). Orient every triangle so its
## front face agrees with its (authored, outward) vertex normal.
static func _fix_winding(verts: PackedVector3Array, norms: PackedVector3Array, idx: PackedInt32Array) -> PackedInt32Array:
	for t in range(0, idx.size(), 3):
		var i0: int = idx[t]; var i1: int = idx[t + 1]; var i2: int = idx[t + 2]
		var cr: Vector3 = (verts[i1] - verts[i0]).cross(verts[i2] - verts[i0])
		if cr.dot(norms[i0] + norms[i1] + norms[i2]) > 0.0:
			idx[t + 1] = i2
			idx[t + 2] = i1
	return idx


class _Buf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()

	func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, r: Rect2, seed: float, win: float, hint: Vector3) -> void:
		var nrm: Vector3 = (p1 - p0).cross(p3 - p0).normalized()
		if nrm.dot(hint) < 0.0:
			nrm = -nrm
		var b0: int = v.size()
		v.append(p0); v.append(p1); v.append(p2); v.append(p3)
		uv.append(r.position); uv.append(Vector2(r.end.x, r.position.y)); uv.append(r.end); uv.append(Vector2(r.position.x, r.end.y))
		for k in 4:
			n.append(nrm); c.append(col); uv2.append(Vector2(seed, win))
		idx.append_array([b0, b0 + 1, b0 + 2, b0, b0 + 2, b0 + 3])

	func cap(ring: PackedVector2Array, y: float, col: Color, seed: float) -> void:
		var tri: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
		var r0: int = v.size()
		for p in ring:
			v.append(Vector3(p.x, y, p.y)); n.append(Vector3.UP); c.append(col); uv.append(Vector2(-1, -1)); uv2.append(Vector2(seed, 0.0))
		for t in range(0, tri.size(), 3):
			idx.append_array([r0 + tri[t], r0 + tri[t + 1], r0 + tri[t + 2]])

	func to_arrays() -> Array:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = n; arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = idx
		return arr


static func _build_bowl_from_info(info: Dictionary, td: Script) -> Array:
	# Ross-Ade from the landmark builder's silhouette numbers: outer wall to stand top, raked stands
	# down to the field edge, green field, west press tower block, south video board.
	var P: PackedVector2Array = _to_ring(info.get("bowl_outer_polygon_xz", []))
	if _area(P) < 0.0:
		P = P.duplicate()
		P.reverse()
	var field_y: float = float(info.get("field_y", 5.0))
	var top_y: float = float(info.get("stand_top_y", field_y + 24.0))
	var C := Vector2.ZERO
	for p in P:
		C += p
	C /= float(P.size())
	var concrete := Color(0.62, 0.60, 0.57)
	var stands := Color(0.50, 0.46, 0.40)
	var turf := Color(0.16, 0.34, 0.14)
	var dark := Color(0.08, 0.08, 0.09)
	var no_uv := Rect2(-1, -1, 0, 0)
	var buf := _Buf.new()
	var inner := PackedVector2Array()
	for p in P:
		inner.append(C + (p - C) * 0.56)
	var n: int = P.size()
	for i in n:
		var j: int = (i + 1) % n
		var a: Vector2 = P[i]; var b: Vector2 = P[j]
		var ia: Vector2 = inner[i]; var ib: Vector2 = inner[j]
		var ga: float = float(td.call(&"height_at", a.x, a.y)) if td != null else field_y - 1.0
		var gb: float = float(td.call(&"height_at", b.x, b.y)) if td != null else field_y - 1.0
		var gl: float = minf(ga, gb) - 0.5
		var mid: Vector2 = (a + b) * 0.5 - C
		buf.quad(Vector3(a.x, gl, a.y), Vector3(b.x, gl, b.y), Vector3(b.x, top_y, b.y), Vector3(a.x, top_y, a.y), concrete, no_uv, 0.37, 0.0, Vector3(mid.x, 0.0, mid.y))
		buf.quad(Vector3(a.x, top_y, a.y), Vector3(ia.x, field_y + 1.2, ia.y), Vector3(ib.x, field_y + 1.2, ib.y), Vector3(b.x, top_y, b.y), stands, no_uv, 0.37, 0.0, Vector3.UP)
	buf.cap(inner, field_y + 0.15, turf, 0.37)
	# press tower block (prism over its footprint) with lit windows
	var pb_v: Variant = info.get("press_box", {})
	var pb: Dictionary = pb_v if pb_v is Dictionary else {}
	var pfp: PackedVector2Array = _to_ring(pb.get("footprint_xz", []))
	if pfp.size() >= 3:
		if _area(pfp) < 0.0:
			pfp = pfp.duplicate(); pfp.reverse()
		var pc := Vector2.ZERO
		for p in pfp:
			pc += p
		pc /= float(pfp.size())
		var ptop: float = float(pb.get("top_y", field_y + 44.0))
		var per: float = 0.0
		for i in pfp.size():
			var a2: Vector2 = pfp[i]; var b2: Vector2 = pfp[(i + 1) % pfp.size()]
			var el: float = a2.distance_to(b2)
			var m2: Vector2 = (a2 + b2) * 0.5 - pc
			buf.quad(Vector3(a2.x, field_y, a2.y), Vector3(b2.x, field_y, b2.y), Vector3(b2.x, ptop, b2.y), Vector3(a2.x, ptop, a2.y), Color(0.55, 0.55, 0.56), Rect2(per, 0.0, el, ptop - field_y), 0.61, 0.55, Vector3(m2.x, 0.0, m2.y))
			per += el
		buf.cap(pfp, ptop, concrete, 0.37)
	# video board: two-sided slab facing the field centre
	var vb_v: Variant = info.get("video_board", {})
	var vb: Dictionary = vb_v if vb_v is Dictionary else {}
	if vb.has("center_xz"):
		var vcv: Variant = vb.get("center_xz")
		var vc: Vector2 = vcv if vcv is Vector2 else _to_ring([vcv])[0]
		var dir: Vector2 = (C - vc).normalized()
		var lat := Vector2(-dir.y, dir.x) * float(vb.get("width", 30.0)) * 0.5
		var y0: float = float(vb.get("bottom_y", field_y + 11.0))
		var y1: float = float(vb.get("top_y", field_y + 26.5))
		var p0: Vector2 = vc - lat; var p1: Vector2 = vc + lat
		var d3 := Vector3(dir.x, 0.0, dir.y)
		buf.quad(Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y), dark, no_uv, 0.37, 0.0, d3)
		buf.quad(Vector3(p0.x, y0, p0.y), Vector3(p1.x, y0, p1.y), Vector3(p1.x, y1, p1.y), Vector3(p0.x, y1, p0.y), dark, no_uv, 0.37, 0.0, -d3)
	var out: Array = buf.to_arrays()
	out[Mesh.ARRAY_INDEX] = _fix_winding(buf.v, buf.n, buf.idx)
	return out


static func _build_ross_ade_bowl(td: Script) -> Array:
	# Fallback elliptical bowl proxy (only when RossAdeBuilder is unavailable): ~210 x 270 m, rim +22 m.
	var g: float = float(td.call(&"height_at", ROSS_ADE_CENTER.x, ROSS_ADE_CENTER.y)) if td != null else 0.0
	var P := PackedVector2Array()
	for i in 48:
		var a: float = TAU * float(i) / 48.0
		P.append(ROSS_ADE_CENTER + Vector2(cos(a) * 105.0, sin(a) * 135.0))
	return _build_bowl_from_info({"bowl_outer_polygon_xz": P, "field_y": g + 0.1, "stand_top_y": g + 22.0}, null)


static func _make_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = FAR_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter(&"night_amount", 0.0)
	return m


const FAR_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform float night_amount = 0.0;
uniform vec3 window_light = vec3(1.0, 0.78, 0.50);
uniform float window_energy = 2.2;
uniform sampler2D chunk_mask : filter_nearest, repeat_disable;
uniform vec2 mask_origin = vec2(0.0);
uniform vec2 mask_size = vec2(0.0);
varying flat float v_fade;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	// CUSTOM0.xy = owning streaming chunk (sentinel far outside the mask => always visible).
	vec2 m = floor(CUSTOM0.xy - mask_origin + 0.5);
	v_fade = 1.0;
	if (m.x >= 0.0 && m.y >= 0.0 && m.x < mask_size.x && m.y < mask_size.y) {
		v_fade = texelFetch(chunk_mask, ivec2(m), 0).r;
	}
	if (v_fade <= 0.001) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	if (v_fade < 0.999) {
		float d = hash12(floor(FRAGCOORD.xy));
		if (d > v_fade) {
			discard;
		}
	}
	vec3 albedo = pow(COLOR.rgb, vec3(2.2)); // vertex colours are authored in sRGB
	vec3 emis = vec3(0.0);
	float win_density = UV2.y;
	if (UV.y > 1.0 && win_density > 0.0) {
		vec2 cellsz = vec2(3.3, 3.6);
		vec2 g = vec2(UV.x, UV.y - 1.0) / cellsz;
		vec2 cell = floor(g);
		vec2 f = fract(g);
		float inwin = step(0.22, f.x) * step(f.x, 0.78) * step(0.28, f.y) * step(f.y, 0.80);
		float lit = step(1.0 - win_density, hash12(cell + UV2.x * 913.0));
		// distance AA: fade the pattern to its average when a cell is under ~2 px
		vec2 fw = fwidth(g);
		float aa = clamp(1.0 - max(fw.x, fw.y) * 2.0, 0.0, 1.0);
		float avg_win = 0.56 * 0.52;
		float w = mix(avg_win, inwin, aa);
		float l = mix(avg_win * win_density, inwin * lit, aa);
		albedo = mix(albedo, vec3(0.10, 0.12, 0.14), w * 0.55);
		emis = window_light * l * window_energy * night_amount;
	}
	ALBEDO = albedo;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
	SPECULAR = 0.3;
	EMISSION = emis;
}
"""
