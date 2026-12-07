class_name OsmBuildingExtruder
extends RefCounted
## Procedural 1:1 OpenStreetMap Purdue Campus Building Extruder & Hollow Landmark Builder.
##
## Extrudes all 456 real West Lafayette / Purdue University OSM footprints (including concave
## multi-wing buildings, courtyard holes, 7 roof shapes, Mackey Arena's 28.5m gold dome,
## the Armory & TREC barrel vaults, Purdue Bell Tower's 50.8m Neo-Gothic clock/belfry spire,
## and 9 hollow walk-through flagship buildings with 36 open portals) into batched chunk
## ArrayMeshes (<= 8 surfaces; <= 7 without BELL), consolidated Jolt WORLD_STATIC (0x01)
## ConcavePolygonShape3D colliders, ArrayOccluder3D shells, and RooftopHvacMultiMesh instances.

const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

# Merged surface slot indices (0..7; empty slots skipped on commit)
const SURF_BRICK: int = 0
const SURF_LIMESTONE: int = 1
const SURF_SLATE_METAL: int = 2
const SURF_GOLD_COPPER: int = 3
const SURF_WINDOW_WARM: int = 4
const SURF_WINDOW_COOL: int = 5
const SURF_LOBBY_GLASS: int = 6
const SURF_CLOCK_GLOW: int = 7
# Styled kit slots (procedural BuildingMaterials shaders; code byte in COLOR.a)
const SURF_S_BRICK: int = 8
const SURF_S_STONE: int = 9
const SURF_S_ROOF: int = 10
const SURF_S_METAL: int = 11
const SURF_S_WINDOW: int = 12
const SURF_S_CURTAIN: int = 13
const SURF_S_SIDING: int = 14
const SURF_COUNT: int = 15
const BuildingMaterialsScript = preload("res://materials/BuildingMaterials.gd")
const CampusLandmarkRegistryScript = preload("res://procgen/CampusLandmarkRegistry.gd")
const _TERRAIN_DATA_PATH: String = "res://procgen/terrain/TerrainData.gd"

# Vertex color sub-IDs (strictly <= 0.45 and B == 0.0 across all vertices)
const _SUB_BRICK: float = 0.05
const _SUB_LIMESTONE: float = 0.20
const _SUB_SLATE_METAL: float = 0.28
const _SUB_GOLD_COPPER: float = 0.30
const _SUB_WINDOW: float = 0.35
const _SUB_LOBBY_GLASS: float = 0.40
const _SUB_CLOCK_GLOW: float = 0.42

# Foundation skirt bottom in building-local Y (legacy path); per-building override set by
# _build_one_building so the skirt reaches ground_min_y - 0.4 on slopes.
static var _FOUNDATION_Y: float = -0.40
const _WINDOW_RECESS_M: float = 0.14
const _PORTAL_DEFAULT_H: float = 3.20
const _PORTAL_DEFAULT_DEPTH: float = 0.45
const _FLAGSHIP_FLOOR_Y: float = 0.02
const _FLAGSHIP_CEIL_Y: float = 4.80
const _BELL_CEIL_Y: float = 5.60
const _HVAC_GLB_PATH: String = "res://assets/models/hero_rooftop_hvac_array.glb"
const _BELL_CROWN_GLB_PATH: String = "res://assets/models/hero_bell_tower_crown.glb"
const _PMU_SPIRE_GLB_PATH: String = "res://assets/models/hero_pmu_spire_roost.glb"

# Static caches holding strictly Resource objects (Material, Shader, ArrayMesh — NEVER Nodes!)
static var _material_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}
static var _terrain_script: Script = null
static var _terrain_checked: bool = false
static var _threaded_ready: bool = false
## _build_one_building result codes (index into the per-call counts array).
const BUILD_SKIPPED: int = 0
const BUILD_STYLED: int = 1
const BUILD_LEGACY: int = 2
const BUILD_LANDMARK: int = 3
const BUILD_DEFERRED: int = 4
## Stats of the most recent build_buildings_list call: ms, buildings, styled, legacy, landmarks, extras, verts, tris.
static var last_build_stats: Dictionary = {}


# ==============================================================================
# 1. Public Static API
# ==============================================================================

static func clear_cache() -> void:
	# Registry first: it waits for in-flight background landmark builds before anything is freed.
	CampusLandmarkRegistryScript.clear_cache()
	clear_legacy_templates()
	_material_cache.clear()
	_shader_cache.clear()
	_mesh_cache.clear()
	_hvac_meshes.clear()
	_terrain_checked = false
	_terrain_script = null
	_threaded_ready = false
	BuildingMaterialsScript.clear_cache()


static func build_chunk_buildings(chunk: Vector2i, options: Dictionary = {}) -> Node3D:
	var chunk_data: Dictionary = OsmCampusLoaderScript.get_chunk_data(chunk)
	var buildings: Array[Dictionary] = _extract_dict_array(chunk_data.get("buildings", []))
	var local_origin_xz: Vector2 = Vector2.ZERO
	if options.has("local_origin_xz"):
		local_origin_xz = _to_vec2(options.get("local_origin_xz", Vector2.ZERO), Vector2.ZERO)
	var root_name: String = "ChunkBuildings_%d_%d" % [chunk.x, chunk.y]
	var root: Node3D = build_buildings_list(buildings, root_name, local_origin_xz, options)
	# Free-standing landmark extras (fountains, statues) owned by this 160 m cell.
	if _to_bool(options.get("include_extras", true), true):
		var n_extras: int = 0
		for e: Variant in CampusLandmarkRegistryScript.get_extras_in_chunk(chunk):
			if not (e is Dictionary):
				continue
			var ed: Dictionary = e as Dictionary
			var p: Vector3 = ed.get("pos", Vector3.ZERO) as Vector3
			var node: Node3D = CampusLandmarkRegistryScript.try_build_extra(ed, _terrain_height(p.x, p.z, 0.0))
			if node != null:
				node.position = Vector3(-local_origin_xz.x, 0.0, -local_origin_xz.y)
				root.add_child(node)
				n_extras += 1
		last_build_stats["extras"] = n_extras
	return root


static func build_landmark_cluster(
	codes: Array,
	local_origin_xz: Vector2 = Vector2.ZERO,
	options: Dictionary = {}
) -> Node3D:
	var selected: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var landmark_centers: Array[Vector2] = []

	var primary_list: Array[Dictionary] = OsmCampusLoaderScript.get_buildings_by_codes(codes)
	for bldg: Dictionary in primary_list:
		var bid: String = _get_building_unique_key(bldg, selected.size())
		if not seen_ids.has(bid):
			seen_ids[bid] = true
			selected.append(bldg)
			landmark_centers.append(_get_building_center_xz(bldg))

	var context_radius_m: float = _to_float(options.get("context_radius_m", 0.0), 0.0)
	if context_radius_m > 0.0:
		var r_sq: float = context_radius_m * context_radius_m
		var all_buildings: Array[Dictionary] = OsmCampusLoaderScript.get_all_buildings()
		for cand: Dictionary in all_buildings:
			var cid: String = _get_building_unique_key(cand, selected.size() + 10000)
			if seen_ids.has(cid):
				continue
			var c_xz: Vector2 = _get_building_center_xz(cand)
			var include_cand: bool = c_xz.distance_squared_to(local_origin_xz) <= r_sq
			if not include_cand:
				for lm_c: Vector2 in landmark_centers:
					if c_xz.distance_squared_to(lm_c) <= r_sq:
						include_cand = true
						break
			if include_cand:
				seen_ids[cid] = true
				selected.append(cand)

	var root_name: String = _to_str(options.get("root_name", "LandmarkCluster"), "LandmarkCluster")
	if root_name.strip_edges().is_empty():
		root_name = "LandmarkCluster"
	return build_buildings_list(selected, root_name, local_origin_xz, options)


static func build_buildings_list(
	buildings: Array[Dictionary],
	root_name: String = "OsmBuildingsBatch",
	local_origin_xz: Vector2 = Vector2.ZERO,
	options: Dictionary = {}
) -> Node3D:
	var safe_name: String = root_name.strip_edges()
	if safe_name.is_empty():
		safe_name = "OsmBuildingsBatch"

	var root: Node3D = Node3D.new()
	root.name = safe_name
	root.transform = Transform3D.IDENTITY
	root.position = Vector3.ZERO
	root.scale = Vector3.ONE

	if buildings.is_empty():
		return root

	var include_colliders: bool = _to_bool(options.get("include_colliders", true), true)
	var include_occluders: bool = _to_bool(options.get("include_occluders", true), true)
	var include_hvac: bool = _to_bool(options.get("include_hvac", true), true)

	var bufs: Array[_SurfBuf] = []
	bufs.resize(SURF_COUNT)
	for s_i: int in range(SURF_COUNT):
		bufs[s_i] = _SurfBuf.new()

	var col_faces: PackedVector3Array = PackedVector3Array()
	var occ_verts: PackedVector3Array = PackedVector3Array()
	var occ_indices: PackedInt32Array = PackedInt32Array()
	var hvac_lists: Array = [[], [], []]
	var t0_us: int = Time.get_ticks_usec()
	var counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0])

	for b_idx: int in range(buildings.size()):
		var raw_bldg: Dictionary = buildings[b_idx]
		if raw_bldg.is_empty():
			continue
		var code: int = _build_one_building(
			raw_bldg,
			b_idx,
			local_origin_xz,
			bufs,
			col_faces,
			occ_verts,
			occ_indices,
			hvac_lists,
			root,
			include_colliders,
			include_occluders,
			include_hvac
		)
		counts[code] += 1

	var surfaces: Array = _bufs_to_surface_arrays(bufs)
	var vt: Vector2i = _finalize_chunk_nodes(root, surfaces, col_faces, occ_verts, occ_indices, hvac_lists, include_colliders, include_occluders, include_hvac)
	var ms: float = float(Time.get_ticks_usec() - t0_us) / 1000.0
	last_build_stats = {
		"ms": ms, "buildings": buildings.size(), "styled": counts[BUILD_STYLED], "legacy": counts[BUILD_LEGACY],
		"landmarks": counts[BUILD_LANDMARK], "extras": 0, "verts": vt.x, "tris": vt.y,
	}
	return root


## Converts the per-slot surface buffers into ready-to-upload mesh arrays: [[slot, arrays, n_verts, n_tris], ...].
## Pure CPU (SurfaceTool tangents for the legacy slots); safe on a worker thread.
static func _bufs_to_surface_arrays(bufs: Array[_SurfBuf]) -> Array:
	var out: Array = []
	for slot_idx: int in range(bufs.size()):
		var buf: _SurfBuf = bufs[slot_idx]
		if buf.v.is_empty() or buf.i.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = buf.v
		arrays[Mesh.ARRAY_NORMAL] = buf.n
		arrays[Mesh.ARRAY_TEX_UV] = buf.uv
		arrays[Mesh.ARRAY_COLOR] = buf.c
		arrays[Mesh.ARRAY_INDEX] = buf.i
		if slot_idx >= SURF_S_BRICK:
			if not buf.uv2.is_empty():
				if buf.uv2.size() < buf.v.size():
					buf.uv2.resize(buf.v.size())
				arrays[Mesh.ARRAY_TEX_UV2] = buf.uv2
		else:
			var st: SurfaceTool = SurfaceTool.new()
			st.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
			st.generate_tangents()
			arrays = st.commit_to_arrays()
		out.append([slot_idx, arrays, buf.v.size(), buf.i.size() / 3])
	return out


## MAIN THREAD: uploads the merged mesh (one MeshInstance, one surface per material) and attaches the chunk
## collider, occluder and HVAC MultiMeshes under `root`. Returns (verts, tris).
static func _finalize_chunk_nodes(
	root: Node3D,
	surfaces: Array,
	col_faces: PackedVector3Array,
	occ_verts: PackedVector3Array,
	occ_indices: PackedInt32Array,
	hvac_lists: Array,
	include_colliders: bool,
	include_occluders: bool,
	include_hvac: bool
) -> Vector2i:
	# 1. Merged ArrayMesh ("BuildingsMesh")
	var batch_mesh: ArrayMesh = ArrayMesh.new()
	var n_verts: int = 0
	var n_tris: int = 0
	for s_var: Variant in surfaces:
		var s: Array = s_var as Array
		var slot_idx: int = int(s[0])
		batch_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s[1] as Array)
		var mat: Material = _get_surface_material(slot_idx)
		if mat != null:
			batch_mesh.surface_set_material(batch_mesh.get_surface_count() - 1, mat)
		n_verts += int(s[2])
		n_tris += int(s[3])
	if batch_mesh.get_surface_count() > 0:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "BuildingsMesh"
		mi.mesh = batch_mesh
		mi.visibility_range_end = 0.0
		mi.visibility_range_end_margin = 0.0
		root.add_child(mi)

	# 2. Consolidated Jolt StaticBody3D ("BuildingsStaticBody", WORLD_STATIC = 0x01 / 0x00)
	if include_colliders and col_faces.size() >= 3:
		var sb: StaticBody3D = StaticBody3D.new()
		sb.name = "BuildingsStaticBody"
		PhysicsLayersScript.configure_static(sb)
		sb.collision_layer = 0x01
		sb.collision_mask = 0x00
		var concave: ConcavePolygonShape3D = ConcavePolygonShape3D.new()
		concave.backface_collision = false
		concave.set_faces(col_faces)
		var col_node: CollisionShape3D = CollisionShape3D.new()
		col_node.name = "BuildingsCollisionShape"
		col_node.shape = concave
		sb.add_child(col_node)
		root.add_child(sb)

	# 3. Chunk OccluderInstance3D ("BuildingsOccluder" + ArrayOccluder3D)
	if include_occluders and occ_verts.size() >= 3 and occ_indices.size() >= 3:
		var arr_occ: ArrayOccluder3D = ArrayOccluder3D.new()
		arr_occ.set_arrays(occ_verts, occ_indices)
		var occ_inst: OccluderInstance3D = OccluderInstance3D.new()
		occ_inst.name = "BuildingsOccluder"
		occ_inst.occluder = arr_occ
		root.add_child(occ_inst)

	# 4. Rooftop HVAC: one MultiMesh per unit type (RTU / exhaust / chiller), faded instead of popping.
	if include_hvac:
		var hv_meshes: Array = _get_hvac_meshes()
		var hv_names: PackedStringArray = PackedStringArray(["RooftopHvacMultiMesh", "RooftopExhaustMultiMesh", "RooftopChillerMultiMesh"])
		for k: int in range(mini(hvac_lists.size(), hv_meshes.size())):
			var lst: Array = hvac_lists[k]
			if lst.is_empty():
				continue
			var mm: MultiMesh = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = hv_meshes[k] as Mesh
			mm.instance_count = lst.size()
			for hi: int in range(lst.size()):
				mm.set_instance_transform(hi, lst[hi] as Transform3D)
			var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
			mmi.name = hv_names[k]
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mmi.visibility_range_end = 700.0
			mmi.visibility_range_end_margin = 80.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			root.add_child(mmi)
	return Vector2i(n_verts, n_tris)


# ==============================================================================
# 1b. Threaded chunk build (ChunkStreamer3D + WorkerThreadPool)
# ==============================================================================
# 1) MAIN thread, once:      prepare_threaded_build()   (loads OSM/terrain, fills every material/HVAC cache)
# 2) ANY thread:             var payload := generate_chunk_payload(chunk, options)
#                            pure data (mesh arrays, collider faces, occluder, HVAC xforms); never touches nodes,
#                            the scene tree, or writes a shared cache. Landmark / legacy flagship buildings and
#                            EXTRAS are listed in payload["deferred"] / payload["extras"] instead.
# 3) MAIN thread:            var root := instantiate_chunk_payload(payload)    (mesh upload + collider + occluder)
# 4) MAIN thread, sliced:    while build_next_deferred(payload, root): ...      (one landmark / flagship / extra per call)
# build_chunk_buildings() stays the synchronous all-in-one path.

static func prepare_threaded_build() -> void:
	if _threaded_ready:
		return
	OsmCampusLoaderScript.ensure_loaded()
	_terrain()
	for s_i: int in range(SURF_COUNT):
		_get_surface_material(s_i)
	_get_hvac_meshes()
	_threaded_ready = true


static func generate_chunk_payload(chunk: Vector2i, options: Dictionary = {}) -> Dictionary:
	var t0_us: int = Time.get_ticks_usec()
	var chunk_data: Dictionary = OsmCampusLoaderScript.get_chunk_data(chunk)
	var buildings: Array[Dictionary] = _extract_dict_array(chunk_data.get("buildings", []))
	var local_origin_xz: Vector2 = Vector2.ZERO
	if options.has("local_origin_xz"):
		local_origin_xz = _to_vec2(options.get("local_origin_xz", Vector2.ZERO), Vector2.ZERO)
	var include_colliders: bool = _to_bool(options.get("include_colliders", true), true)
	var include_occluders: bool = _to_bool(options.get("include_occluders", true), true)
	var include_hvac: bool = _to_bool(options.get("include_hvac", true), true)
	var bufs: Array[_SurfBuf] = []
	bufs.resize(SURF_COUNT)
	for s_i: int in range(SURF_COUNT):
		bufs[s_i] = _SurfBuf.new()
	var col_faces: PackedVector3Array = PackedVector3Array()
	var occ_verts: PackedVector3Array = PackedVector3Array()
	var occ_indices: PackedInt32Array = PackedInt32Array()
	var hvac_lists: Array = [[], [], []]
	var deferred: Array = []
	var counts: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0])
	for b_idx: int in range(buildings.size()):
		var raw_bldg: Dictionary = buildings[b_idx]
		if raw_bldg.is_empty():
			continue
		var code: int = _build_one_building(
			raw_bldg, b_idx, local_origin_xz, bufs, col_faces, occ_verts, occ_indices, hvac_lists,
			null, include_colliders, include_occluders, include_hvac, true, deferred
		)
		counts[code] += 1
	var extras: Array = []
	if _to_bool(options.get("include_extras", true), true):
		for e: Variant in CampusLandmarkRegistryScript.get_extras_in_chunk(chunk):
			if e is Dictionary:
				extras.append(e)
	var surfaces: Array = _bufs_to_surface_arrays(bufs)
	var n_tris: int = 0
	for s_var: Variant in surfaces:
		n_tris += int((s_var as Array)[3])
	return {
		"chunk": chunk,
		"root_name": "ChunkBuildings_%d_%d" % [chunk.x, chunk.y],
		"local_origin_xz": local_origin_xz,
		"options": options,
		"surfaces": surfaces,
		"col_faces": col_faces,
		"occ_verts": occ_verts,
		"occ_indices": occ_indices,
		"hvac_lists": hvac_lists,
		"deferred": deferred,
		"extras": extras,
		"next_deferred": 0,
		"stats": {
			"gen_ms": float(Time.get_ticks_usec() - t0_us) / 1000.0,
			"buildings": buildings.size(), "styled": counts[BUILD_STYLED],
			"deferred": deferred.size(), "extras": extras.size(), "tris": n_tris,
		},
	}


static func instantiate_chunk_payload(payload: Dictionary) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = str(payload.get("root_name", "ChunkBuildings"))
	var opts: Dictionary = payload.get("options", {}) as Dictionary
	_finalize_chunk_nodes(
		root,
		payload.get("surfaces", []) as Array,
		payload.get("col_faces", PackedVector3Array()) as PackedVector3Array,
		payload.get("occ_verts", PackedVector3Array()) as PackedVector3Array,
		payload.get("occ_indices", PackedInt32Array()) as PackedInt32Array,
		payload.get("hvac_lists", []) as Array,
		_to_bool(opts.get("include_colliders", true), true),
		_to_bool(opts.get("include_occluders", true), true),
		_to_bool(opts.get("include_hvac", true), true)
	)
	return root


static func deferred_remaining(payload: Dictionary) -> int:
	if payload.has("dq"):
		return (payload["dq"] as Array).size()
	var total: int = (payload.get("deferred", []) as Array).size() + (payload.get("extras", []) as Array).size()
	return maxi(0, total - int(payload.get("next_deferred", 0)))


## Per-item main-thread timing of build_next_deferred (key -> {"ms": worst, "last": ms, "n": calls, "kind": str}).
static var _deferred_stats: Dictionary = {}
static var _deferred_worst_ms: float = 0.0
static var _deferred_worst_key: String = ""
const DEFERRED_SLOW_MS := 4.0
## A not-ready item is built anyway (blocking) after waiting this long, so nothing can go missing.
const DEFERRED_MAX_WAIT_MS := 20000


static func get_deferred_stats() -> Dictionary:
	return {"items": _deferred_stats.duplicate(true), "worst_ms": _deferred_worst_ms, "worst_key": _deferred_worst_key}


static func reset_deferred_stats() -> void:
	_deferred_stats.clear()
	_deferred_worst_ms = 0.0
	_deferred_worst_key = ""


## Landmark build() dict: the raw OSM building plus terrain ground fields (same as the synchronous path).
static func landmark_build_dict(raw: Dictionary) -> Dictionary:
	var g: Vector3 = _resolve_ground(raw)
	var d: Dictionary = raw.duplicate(false)
	d["ground_min_y"] = g.x
	d["ground_max_y"] = g.y
	d["base_y"] = g.z
	return d


static func terrain_height_at(x: float, z: float) -> float:
	return _terrain_height(x, z, 0.0)


static func _deferred_key(payload: Dictionary, idx: int) -> String:
	var deferred: Array = payload.get("deferred", []) as Array
	if idx < deferred.size():
		var raw: Dictionary = deferred[idx] as Dictionary
		return _to_str(raw.get("id", ""), "deferred_%d" % idx)
	var extras: Array = payload.get("extras", []) as Array
	return str((extras[idx - deferred.size()] as Dictionary).get("id", "extra_%d" % idx))


# ---- Legacy flagship templates -------------------------------------------------------------------
# Legacy walkable flagships (MSEE, BHEE, ...) are monolithic main-thread builds (10-17 ms each). They are
# prebuilt ONE PER FRAME at world load (prewarm_legacy_templates, hooked on SceneTree.process_frame) at origin
# zero and kept as detached templates; build_next_deferred then mounts tpl.duplicate() (~1 ms) shifted by
# -local_origin. A flagship whose template is still queued is requeued instead of built.
const SELF_SCRIPT_PATH := "res://procgen/OsmBuildingExtruder.gd"
static var _legacy_tpl: Dictionary = {}          # key -> Node3D (detached, origin zero)
static var _legacy_warm_queue: Array = []        # [key, raw, options]
static var _legacy_warm_hooked: bool = false


static func _legacy_key(raw: Dictionary, opts: Dictionary) -> String:
	return "%s|%d%d%d" % [_to_str(raw.get("id", ""), ""), int(_to_bool(opts.get("include_colliders", true), true)),
		int(_to_bool(opts.get("include_occluders", true), true)), int(_to_bool(opts.get("include_hvac", true), true))]


static func _is_legacy_raw(raw: Dictionary) -> bool:
	var osm_id: String = _to_str(raw.get("id", ""), "")
	if osm_id.is_empty() or CampusLandmarkRegistryScript.is_registered(osm_id) or CampusLandmarkRegistryScript.is_suppressed(osm_id):
		return false
	var spec: Dictionary = _normalize_building_spec(raw, Vector2.ZERO)
	if spec.is_empty():
		return false
	var roof_shape: String = spec["roof_shape"] as String
	return bool(spec["is_flagship_walkable"]) or roof_shape == "spired_tower" or spec["short_code"] == "BELL" or roof_shape == "dome"


## MAIN THREAD, non-blocking. Queues every legacy flagship for template prebuild, one per process frame.
## Returns the number queued. Safe to call repeatedly.
static func prewarm_legacy_templates(options: Dictionary = {}) -> int:
	OsmCampusLoaderScript.ensure_loaded()
	prepare_threaded_build()
	var n: int = 0
	for b: Dictionary in OsmCampusLoaderScript.get_flagship_walkable_buildings():
		if not _is_legacy_raw(b):
			continue
		var key: String = _legacy_key(b, options)
		var queued: bool = false
		for q: Variant in _legacy_warm_queue:
			if str((q as Array)[0]) == key:
				queued = true
				break
		if queued or _legacy_tpl.has(key):
			continue
		_legacy_warm_queue.append([key, b, options])
		n += 1
	_hook_legacy_warm()
	return n


static func _hook_legacy_warm() -> void:
	# Engine.get_main_loop() can be null this early (e.g. during a SceneTree script's _init); retried from
	# _legacy_ready() every pump until it succeeds.
	if _legacy_warm_queue.is_empty() or _legacy_warm_hooked:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var cb: Callable = Callable(load(SELF_SCRIPT_PATH), "_legacy_warm_step")
	if not tree.process_frame.is_connected(cb):
		tree.process_frame.connect(cb)
	_legacy_warm_hooked = true


static func is_legacy_prewarm_done() -> bool:
	_hook_legacy_warm()
	return _legacy_warm_queue.is_empty()


static func _legacy_warm_step() -> void:
	if not _legacy_warm_queue.is_empty():
		var job: Array = _legacy_warm_queue.pop_front()
		var key: String = job[0]
		if not _legacy_tpl.has(key):
			var one: Array[Dictionary] = [job[1] as Dictionary]
			_legacy_tpl[key] = build_buildings_list(one, "LegacyTpl", Vector2.ZERO, job[2] as Dictionary)
	if _legacy_warm_queue.is_empty():
		_unhook_legacy_warm()


static func _unhook_legacy_warm() -> void:
	if not _legacy_warm_hooked:
		return
	_legacy_warm_hooked = false
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var cb: Callable = Callable(load(SELF_SCRIPT_PATH), "_legacy_warm_step")
	if tree != null and tree.process_frame.is_connected(cb):
		tree.process_frame.disconnect(cb)


static func clear_legacy_templates() -> void:
	_legacy_warm_queue.clear()
	_unhook_legacy_warm()
	for n: Variant in _legacy_tpl.values():
		if n is Node and is_instance_valid(n):
			(n as Node).free()
	_legacy_tpl.clear()


static func _legacy_ready(raw: Dictionary, opts: Dictionary) -> bool:
	var key: String = _legacy_key(raw, opts)
	if _legacy_tpl.has(key):
		return true
	_hook_legacy_warm()
	for q: Variant in _legacy_warm_queue:
		if str((q as Array)[0]) == key:
			return false
	return true


## MAIN THREAD. Legacy flagship node for a chunk root at local_origin_xz: template duplicate when available,
## otherwise built now (at origin zero) and kept as the template for later reloads.
static func _build_legacy_instance(raw: Dictionary, node_name: String, origin: Vector2, opts: Dictionary) -> Node3D:
	var key: String = _legacy_key(raw, opts)
	var tpl: Node3D = _legacy_tpl.get(key, null) as Node3D
	if tpl == null or not is_instance_valid(tpl):
		var one: Array[Dictionary] = [raw]
		tpl = build_buildings_list(one, "LegacyTpl", Vector2.ZERO, opts)
		_legacy_tpl[key] = tpl
	var inst: Node3D = tpl.duplicate() as Node3D
	inst.name = node_name
	inst.position = Vector3(-origin.x, 0.0, -origin.y)
	return inst


static func _deferred_item_ready(payload: Dictionary, idx: int) -> bool:
	var deferred: Array = payload.get("deferred", []) as Array
	if idx < deferred.size():
		var raw: Dictionary = deferred[idx] as Dictionary
		var osm_id: String = _to_str(raw.get("id", ""), "")
		if osm_id.is_empty() or not CampusLandmarkRegistryScript.is_registered(osm_id):
			return _legacy_ready(raw, payload.get("options", {}) as Dictionary)
		return CampusLandmarkRegistryScript.is_landmark_ready(landmark_build_dict(raw))
	var ed: Dictionary = (payload.get("extras", []) as Array)[idx - deferred.size()] as Dictionary
	var p: Vector3 = ed.get("pos", Vector3.ZERO) as Vector3
	return CampusLandmarkRegistryScript.is_extra_ready(ed, _terrain_height(p.x, p.z, 0.0))


## MAIN THREAD. Builds the next READY queued landmark / legacy flagship / extra under `root`.
## Items whose builder is still prewarming in the background are rotated to the back of the queue instead of
## blocking (a call may then build nothing). A second call on the same payload in the same frame (a synchronous
## drain loop) builds the head item regardless. Returns true while items remain.
static func build_next_deferred(payload: Dictionary, root: Node3D) -> bool:
	var deferred: Array = payload.get("deferred", []) as Array
	var extras: Array = payload.get("extras", []) as Array
	var total: int = deferred.size() + extras.size()
	if not payload.has("dq"):
		var q: Array = []
		for i: int in range(int(payload.get("next_deferred", 0)), total):
			q.append(i)
		payload["dq"] = q
		payload["dq_wait"] = {}
	var dq: Array = payload["dq"] as Array
	if dq.is_empty():
		return false
	if root == null or not is_instance_valid(root):
		dq.pop_front()
		payload["next_deferred"] = total - dq.size()
		return not dq.is_empty()
	var frame: int = Engine.get_process_frames()
	var drain: bool = int(payload.get("dq_nr_frame", -1)) == frame
	var waits: Dictionary = payload["dq_wait"] as Dictionary
	var now_ms: int = Time.get_ticks_msec()
	var k: int = -1
	for _n: int in range(dq.size()):
		var cand: int = int(dq.pop_front())
		if _deferred_item_ready(payload, cand):
			k = cand
			break
		if not waits.has(cand):
			waits[cand] = now_ms
		if drain or now_ms - int(waits[cand]) > DEFERRED_MAX_WAIT_MS:
			k = cand
			break
		dq.push_back(cand)
	if k < 0:
		payload["dq_nr_frame"] = frame
		return true
	payload["dq_nr_frame"] = -1
	payload["next_deferred"] = total - dq.size()
	var t0: int = Time.get_ticks_usec()
	var origin: Vector2 = payload.get("local_origin_xz", Vector2.ZERO) as Vector2
	var opts: Dictionary = payload.get("options", {}) as Dictionary
	var kind: String = "extra"
	if k < deferred.size():
		var raw: Dictionary = deferred[k] as Dictionary
		var osm_id: String = _to_str(raw.get("id", ""), "")
		kind = "landmark" if (not osm_id.is_empty() and CampusLandmarkRegistryScript.is_registered(osm_id)) else "legacy"
		var sub: Node3D = null
		if kind == "legacy":
			sub = _build_legacy_instance(raw, "Deferred_%d" % k, origin, opts)
		else:
			var one: Array[Dictionary] = [raw]
			sub = build_buildings_list(one, "Deferred_%d" % k, origin, opts)
		root.add_child(sub)
	else:
		var ed: Dictionary = extras[k - deferred.size()] as Dictionary
		var p: Vector3 = ed.get("pos", Vector3.ZERO) as Vector3
		var node: Node3D = CampusLandmarkRegistryScript.try_build_extra(ed, _terrain_height(p.x, p.z, 0.0))
		if node != null:
			node.position = Vector3(-origin.x, 0.0, -origin.y)
			root.add_child(node)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var key: String = _deferred_key(payload, k)
	var st: Dictionary = _deferred_stats.get(key, {"ms": 0.0, "n": 0, "kind": kind}) as Dictionary
	st["ms"] = maxf(float(st["ms"]), ms)
	st["last"] = ms
	st["n"] = int(st["n"]) + 1
	st["forced"] = drain
	st["waited"] = waits.has(k)
	_deferred_stats[key] = st
	if ms > _deferred_worst_ms:
		_deferred_worst_ms = ms
		_deferred_worst_key = key
	if ms >= DEFERRED_SLOW_MS:
		print_verbose("[OsmBuildingExtruder] slow deferred %s %s: %.2f ms" % [kind, key, ms])
	return not dq.is_empty()


# ==============================================================================
# 2. Surface Buffers, Materials, No-SSR Window Shader & GLB Helpers
# ==============================================================================

class _SurfBuf extends RefCounted:
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var uv: PackedVector2Array = PackedVector2Array()
	var c: PackedColorArray = PackedColorArray()
	var i: PackedInt32Array = PackedInt32Array()
	var uv2: PackedVector2Array = PackedVector2Array()


static func _vc(ao: float, weather: float, sub_id: float) -> Color:
	return Color(
		clampf(ao, 0.0, 1.0),
		clampf(weather, 0.0, 1.0),
		0.0,
		clampf(sub_id, 0.0, 0.45)
	)


static func _commit_surf_buf(buf: _SurfBuf, material: Material, target_mesh: ArrayMesh) -> ArrayMesh:
	if buf == null or buf.v.is_empty() or buf.i.is_empty():
		return target_mesh

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buf.v
	arrays[Mesh.ARRAY_NORMAL] = buf.n
	arrays[Mesh.ARRAY_TEX_UV] = buf.uv
	arrays[Mesh.ARRAY_COLOR] = buf.c
	arrays[Mesh.ARRAY_INDEX] = buf.i

	var st: SurfaceTool = SurfaceTool.new()
	st.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	st.generate_tangents()
	var surf_idx: int = target_mesh.get_surface_count()
	if material != null:
		st.set_material(material)
	var out_mesh: ArrayMesh = st.commit(target_mesh)
	if material != null and out_mesh.get_surface_count() > surf_idx:
		out_mesh.surface_set_material(surf_idx, material)
	return out_mesh


static func _get_surface_material(slot_idx: int) -> Material:
	match slot_idx:
		# Legacy flagship walkables share the styled kit's brick / limestone shaders so they match their
		# neighbours (legacy vertex colours: COLOR.r = AO, COLOR.b = 0 -> palette 0 = campus red brick /
		# Indiana limestone ashlar, COLOR.a < 0.5 -> running bond; legacy UVs are metric like the styled kit).
		SURF_BRICK:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_BRICK)
		SURF_LIMESTONE:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_STONE)
		SURF_SLATE_METAL:
			return _get_or_build_slate_metal_material()
		SURF_GOLD_COPPER:
			return _get_or_build_gold_copper_material()
		SURF_WINDOW_WARM:
			return _get_or_build_osm_window_material(true)
		SURF_WINDOW_COOL:
			return _get_or_build_osm_window_material(false)
		SURF_LOBBY_GLASS:
			return MaterialLibraryScript.get_glass_atrium(true)
		SURF_CLOCK_GLOW:
			return MaterialLibraryScript.get_clock_face_glow()
		SURF_S_BRICK:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_BRICK)
		SURF_S_STONE:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_STONE)
		SURF_S_ROOF:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_ROOF)
		SURF_S_METAL:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_METAL)
		SURF_S_WINDOW:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_WINDOW)
		SURF_S_CURTAIN:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_CURTAIN)
		SURF_S_SIDING:
			return BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_SIDING)
		_:
			return MaterialLibraryScript.get_purdue_brick(&"default")


static func _get_or_build_slate_metal_material() -> StandardMaterial3D:
	var key: StringName = &"osm_slate_metal"
	if _material_cache.has(key):
		var cached_val: Variant = _material_cache[key]
		if cached_val is StandardMaterial3D:
			return cached_val as StandardMaterial3D

	var base_dark: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var mat: StandardMaterial3D
	if base_dark != null:
		mat = base_dark.duplicate(false) as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
	mat.resource_name = "Mat_osm_slate_metal"
	mat.albedo_texture = null
	mat.roughness_texture = null
	# neutral weathered roofing so legacy flagship roofs sit with the styled kit's membrane / slate roofs
	mat.albedo_color = Color(0.37, 0.37, 0.38, 1.0)
	mat.metallic = 0.18
	mat.roughness = 0.78
	mat.clearcoat_enabled = false
	mat.vertex_color_use_as_albedo = false
	_material_cache[key] = mat
	return mat


static func _get_or_build_gold_copper_material() -> StandardMaterial3D:
	var key: StringName = &"osm_gold_copper"
	if _material_cache.has(key):
		var cached_val: Variant = _material_cache[key]
		if cached_val is StandardMaterial3D:
			return cached_val as StandardMaterial3D

	var base_gold: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()
	var mat: StandardMaterial3D
	if base_gold != null:
		mat = base_gold.duplicate(false) as StandardMaterial3D
	else:
		mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.81, 0.72, 0.53, 1.0)
		mat.metallic = 0.88
	mat.resource_name = "Mat_osm_gold_copper"
	mat.roughness_texture = null
	mat.roughness = 0.56
	mat.clearcoat_enabled = false
	mat.vertex_color_use_as_albedo = false
	_material_cache[key] = mat
	return mat


static func _get_or_build_no_ssr_window_shader(base_shader: Shader) -> Shader:
	var key: StringName = &"osm_window_no_ssr"
	if _shader_cache.has(key):
		var cached_val: Variant = _shader_cache[key]
		if cached_val is Shader:
			return cached_val as Shader

	if base_shader == null:
		return null
	var src: String = base_shader.code
	if src.is_empty():
		return base_shader

	var target_a: String = "float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.03, 0.40);"
	var repl_a: String = "float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.56, 0.72);"
	var target_b: String = "ROUGHNESS = mix(mix(wet_rough, 0.36, mullion_mask), 0.24, flat_fallback);"
	var repl_b: String = "ROUGHNESS = mix(mix(wet_rough, 0.58, mullion_mask), 0.58, flat_fallback);"

	if src.contains(target_a) and src.contains(target_b):
		var patched: String = src.replace(target_a, repl_a).replace(target_b, repl_b)
		if patched != src:
			var sh: Shader = Shader.new()
			sh.code = patched
			_shader_cache[key] = sh
			return sh

	return base_shader


static func _get_or_build_osm_window_material(warm_gold: bool) -> Material:
	var key: StringName = &"osm_window_warm" if warm_gold else &"osm_window_cool"
	if _material_cache.has(key):
		var cached_val: Variant = _material_cache[key]
		if cached_val is Material:
			return cached_val as Material

	var base_mat: Material = MaterialLibraryScript.get_window_lit(warm_gold)
	if base_mat is ShaderMaterial:
		var smat: ShaderMaterial = (base_mat as ShaderMaterial).duplicate(false) as ShaderMaterial
		smat.shader = _get_or_build_no_ssr_window_shader(smat.shader)
		smat.set_shader_parameter(&"rain_streak_strength", 0.0)
		smat.set_shader_parameter(&"glass_roughness", 0.85)
		smat.set_shader_parameter(&"glass_reflection_boost", 0.82)
		smat.set_shader_parameter(&"sub_mullion_strength", 0.88)
		smat.set_shader_parameter(&"sub_mullion_grid", Vector2(2.0, 2.0))
		smat.set_shader_parameter(&"room_offset_m", Vector2(0.45, 0.18))
		# day/night: lit rooms only read at night (driven by WeatherTimeController -> BuildingMaterials)
		var em_v: Variant = smat.get_shader_parameter(&"emission_scale")
		var em_night: float = float(em_v) if (em_v is float or em_v is int) else (0.94 if warm_gold else 0.80)
		BuildingMaterialsScript.register_night_param(smat, &"emission_scale", em_night * 0.04, em_night)
		_material_cache[key] = smat
		return smat

	if base_mat is StandardMaterial3D:
		var std_dup: StandardMaterial3D = (base_mat as StandardMaterial3D).duplicate(false) as StandardMaterial3D
		std_dup.roughness = maxf(std_dup.roughness, 0.58)
		std_dup.clearcoat_enabled = false
		std_dup.vertex_color_use_as_albedo = false
		_material_cache[key] = std_dup
		return std_dup

	return base_mat


static func _has_valid_imported_glb(res_path: String) -> bool:
	if res_path.is_empty():
		return false
	if OS.has_feature("standalone"):
		return ResourceLoader.exists(res_path)
	var import_path: String = res_path + ".import"
	if not FileAccess.file_exists(import_path):
		return false
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(import_path) != OK:
		return false
	var dest_var: Variant = cfg.get_value("deps", "dest_files", [])
	if typeof(dest_var) == TYPE_ARRAY:
		var dest_arr: Array = dest_var as Array
		for item_var: Variant in dest_arr:
			var dpath: String = str(item_var)
			if not dpath.is_empty() and FileAccess.file_exists(dpath):
				return ResourceLoader.exists(res_path)
	if cfg.has_section("remap"):
		for rkey: String in cfg.get_section_keys("remap"):
			if rkey == "path" or rkey.begins_with("path."):
				var mpath: String = str(cfg.get_value("remap", rkey, ""))
				if not mpath.is_empty() and FileAccess.file_exists(mpath):
					return ResourceLoader.exists(res_path)
	return false


static func _clamp_glb_material_roughness(mat: Material, cache_prefix: String) -> Material:
	if mat == null:
		return null
	var mkey: StringName = StringName("%s_%d" % [cache_prefix, mat.get_instance_id()])
	if _material_cache.has(mkey):
		var cval: Variant = _material_cache[mkey]
		if cval is Material:
			return cval as Material
	if mat is StandardMaterial3D:
		var sm: StandardMaterial3D = mat as StandardMaterial3D
		if sm.roughness < 0.56 or sm.clearcoat_enabled or sm.roughness_texture != null:
			var dup: StandardMaterial3D = sm.duplicate(false) as StandardMaterial3D
			dup.roughness_texture = null
			dup.roughness = maxf(dup.roughness, 0.56)
			dup.clearcoat_enabled = false
			dup.vertex_color_use_as_albedo = false
			_material_cache[mkey] = dup
			return dup
	_material_cache[mkey] = mat
	return mat


static func _sanitize_hero_glb_tree(root_node: Node3D, is_bell_crown: bool) -> void:
	if not (is_instance_valid(root_node) and root_node is Node3D):
		return
	var to_strip: Array[Node] = []
	var stack: Array[Node] = []
	for ch: Node in root_node.get_children():
		stack.append(ch)

	var anchor_idx: int = 0
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is CollisionObject3D or cur is Light3D:
			to_strip.append(cur)
			continue
		for ch2: Node in cur.get_children():
			stack.append(ch2)

		if cur is GeometryInstance3D:
			var gi: GeometryInstance3D = cur as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null:
				var sc: int = mi.mesh.get_surface_count()
				for si: int in range(sc):
					var m_ov: Material = mi.get_surface_override_material(si)
					if m_ov == null:
						m_ov = mi.mesh.surface_get_material(si)
					if m_ov != null:
						mi.set_surface_override_material(si, _clamp_glb_material_roughness(m_ov, "hero_glb"))

		if is_bell_crown:
			var lower_n: String = String(cur.name).to_lower()
			if lower_n == "socket_panopticoneye":
				cur.name = "CrownEyeAnchor"
			elif lower_n == "socket_volumetricbeam":
				cur.name = "CrownBeamAnchor"
			elif lower_n.begins_with("socket_"):
				cur.name = "CrownAnchor_%d" % anchor_idx
				anchor_idx += 1

	for bad: Node in to_strip:
		if is_instance_valid(bad):
			var p: Node = bad.get_parent()
			if is_instance_valid(p):
				p.remove_child(bad)
			bad.free()


static func _instantiate_sanitized_hero_glb(res_path: String, is_bell_crown: bool) -> Node3D:
	if not _has_valid_imported_glb(res_path):
		return null
	var res: Resource = ResourceLoader.load(res_path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (is_instance_valid(inst) and inst is Node3D):
		if is_instance_valid(inst):
			inst.free()
		return null
	var n3: Node3D = inst as Node3D
	_sanitize_hero_glb_tree(n3, is_bell_crown)
	var has_mesh: bool = false
	var check_stack: Array[Node] = [n3]
	while not check_stack.is_empty():
		var cnode: Node = check_stack.pop_back()
		if is_instance_valid(cnode) and cnode is MeshInstance3D:
			var cmi: MeshInstance3D = cnode as MeshInstance3D
			if cmi.mesh != null and cmi.mesh.get_surface_count() > 0:
				has_mesh = true
				break
		if is_instance_valid(cnode):
			for ch: Node in cnode.get_children():
				check_stack.append(ch)
	if not has_mesh:
		n3.free()
		return null
	return n3


static func _collect_glb_mesh_entries(node: Node, parent_xf: Transform3D, out_entries: Array[Dictionary]) -> void:
	if not is_instance_valid(node):
		return
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			out_entries.append({"mesh": mi.mesh, "xform": cur_xf, "mi": mi})
	for ch: Node in node.get_children():
		_collect_glb_mesh_entries(ch, cur_xf, out_entries)


static func _get_or_build_hvac_mesh() -> ArrayMesh:
	var glb_key: StringName = &"osm_rooftop_hvac_glb"
	if _mesh_cache.has(glb_key):
		var c_glb: Variant = _mesh_cache[glb_key]
		if c_glb is ArrayMesh and (c_glb as ArrayMesh).get_surface_count() > 0:
			return c_glb as ArrayMesh

	if _has_valid_imported_glb(_HVAC_GLB_PATH):
		var packed: Resource = ResourceLoader.load(_HVAC_GLB_PATH)
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if is_instance_valid(inst):
				var entries: Array[Dictionary] = []
				for ch: Node in inst.get_children():
					_collect_glb_mesh_entries(ch, Transform3D.IDENTITY, entries)
				if entries.is_empty() and inst is MeshInstance3D:
					var rmi: MeshInstance3D = inst as MeshInstance3D
					if rmi.mesh != null and rmi.mesh.get_surface_count() > 0:
						entries.append({"mesh": rmi.mesh, "xform": Transform3D.IDENTITY, "mi": rmi})

				var tools_by_key: Dictionary = {}
				var mats_by_key: Dictionary = {}
				var key_order: Array[String] = []
				for entry: Dictionary in entries:
					var m: Mesh = entry["mesh"] as Mesh
					var xf: Transform3D = entry["xform"] as Transform3D
					var mi_ref: MeshInstance3D = entry["mi"] as MeshInstance3D
					for si: int in range(m.get_surface_count()):
						var raw_mat: Material = mi_ref.get_surface_override_material(si)
						if raw_mat == null:
							raw_mat = m.surface_get_material(si)
						var safe_mat: Material = _clamp_glb_material_roughness(raw_mat, "hvac_glb")
						var mat_id: int = safe_mat.get_instance_id() if safe_mat != null else 0
						var fmt_id: int = m.surface_get_format(si)
						var bkey: String = "%d_%d" % [mat_id, fmt_id]
						var st: SurfaceTool = tools_by_key.get(bkey, null) as SurfaceTool
						if st == null:
							st = SurfaceTool.new()
							st.begin(Mesh.PRIMITIVE_TRIANGLES)
							if safe_mat != null:
								st.set_material(safe_mat)
							tools_by_key[bkey] = st
							mats_by_key[bkey] = safe_mat
							key_order.append(bkey)
						st.append_from(m, si, xf)

				inst.free()
				var merged: ArrayMesh = ArrayMesh.new()
				for bkey2: String in key_order:
					var st2: SurfaceTool = tools_by_key[bkey2] as SurfaceTool
					var mat2: Material = mats_by_key[bkey2] as Material
					var s_idx: int = merged.get_surface_count()
					merged = st2.commit(merged)
					if mat2 != null and merged.get_surface_count() > s_idx:
						merged.surface_set_material(s_idx, mat2)
				if merged.get_surface_count() > 0:
					_mesh_cache[glb_key] = merged
					return merged

	var fb_key: StringName = &"osm_rooftop_hvac_fallback"
	if _mesh_cache.has(fb_key):
		var c_fb: Variant = _mesh_cache[fb_key]
		if c_fb is ArrayMesh and (c_fb as ArrayMesh).get_surface_count() > 0:
			return c_fb as ArrayMesh

	var b_slate: _SurfBuf = _SurfBuf.new()
	var b_stone: _SurfBuf = _SurfBuf.new()
	var c_sl_lo: Color = _vc(0.58, 0.30, _SUB_SLATE_METAL)
	var c_sl_hi: Color = _vc(0.90, 0.12, _SUB_SLATE_METAL)
	var c_st_lo: Color = _vc(0.68, 0.26, _SUB_LIMESTONE)
	var c_st_hi: Color = _vc(0.94, 0.10, _SUB_LIMESTONE)

	# Concrete equipment pad + twin chiller cabinets + fan cowls + supply duct
	_emit_oriented_box(b_stone, Vector3(0.0, 0.10, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 4.2, 0.20, 2.6, c_st_lo, c_st_hi, 31)
	_emit_oriented_box(b_slate, Vector3(-0.95, 1.05, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 1.85, 1.70, 2.10, c_sl_lo, c_sl_hi, 31)
	_emit_oriented_box(b_slate, Vector3(1.10, 0.90, -0.10), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 1.65, 1.40, 1.80, c_sl_lo, c_sl_hi, 31)
	_emit_oriented_box(b_slate, Vector3(-0.95, 2.02, 0.0), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 1.10, 0.24, 1.10, c_sl_lo, c_sl_hi, 31)
	_emit_oriented_box(b_slate, Vector3(0.10, 0.65, 1.08), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 3.40, 0.45, 0.45, c_sl_lo, c_sl_hi, 31)

	var fb_mesh: ArrayMesh = ArrayMesh.new()
	fb_mesh = _commit_surf_buf(b_stone, _get_surface_material(SURF_LIMESTONE), fb_mesh)
	fb_mesh = _commit_surf_buf(b_slate, _get_surface_material(SURF_SLATE_METAL), fb_mesh)
	_mesh_cache[fb_key] = fb_mesh
	return fb_mesh


# ==============================================================================
# 3. CW Winding Geometry, Metric Window UVs, Collider & Occluder Primitives
# ==============================================================================

static func _emit_tri_safe(
	buf: _SurfBuf,
	v0: Vector3, uv0: Vector2, c0: Color,
	v1: Vector3, uv1: Vector2, c1: Color,
	v2: Vector3, uv2: Vector2, c2: Color,
	expected_normal: Vector3 = Vector3.ZERO
) -> void:
	if buf == null or not v0.is_finite() or not v1.is_finite() or not v2.is_finite():
		return
	var cross_v: Vector3 = (v2 - v0).cross(v1 - v0)
	var len_sq: float = cross_v.length_squared()
	if not is_finite(len_sq) or len_sq <= 1e-10:
		return
	var fn: Vector3 = cross_v / sqrt(len_sq)

	var p1: Vector3 = v1
	var t1: Vector2 = uv1
	var col1: Color = c1
	var p2: Vector3 = v2
	var t2: Vector2 = uv2
	var col2: Color = c2

	if expected_normal.length_squared() > 1e-6 and fn.dot(expected_normal) < 0.0:
		p1 = v2
		t1 = uv2
		col1 = c2
		p2 = v1
		t2 = uv1
		col2 = c1
		fn = -fn

	var base: int = buf.v.size()
	buf.v.append(v0)
	buf.v.append(p1)
	buf.v.append(p2)
	buf.n.append(fn)
	buf.n.append(fn)
	buf.n.append(fn)
	buf.uv.append(uv0)
	buf.uv.append(t1)
	buf.uv.append(t2)
	buf.c.append(c0)
	buf.c.append(col1)
	buf.c.append(col2)
	buf.i.append(base)
	buf.i.append(base + 1)
	buf.i.append(base + 2)


static func _emit_quad_safe(
	buf: _SurfBuf,
	p00: Vector3, uv00: Vector2, c00: Color,
	p10: Vector3, uv10: Vector2, c10: Color,
	p11: Vector3, uv11: Vector2, c11: Color,
	p01: Vector3, uv01: Vector2, c01: Color,
	expected_normal: Vector3
) -> void:
	if buf == null:
		return
	var c_a: Vector3 = (p11 - p00).cross(p10 - p00)
	var c_b: Vector3 = (p01 - p00).cross(p11 - p00)
	var la_sq: float = c_a.length_squared()
	var lb_sq: float = c_b.length_squared()
	if la_sq > 1e-10 and lb_sq > 1e-10:
		var na: Vector3 = c_a / sqrt(la_sq)
		var nb: Vector3 = c_b / sqrt(lb_sq)
		if na.dot(nb) > 0.9995:
			if expected_normal.length_squared() > 1e-6 and na.dot(expected_normal) < 0.0:
				var fn_rev: Vector3 = -na
				var base_r: int = buf.v.size()
				buf.v.append(p00)
				buf.v.append(p01)
				buf.v.append(p11)
				buf.v.append(p10)
				buf.n.append(fn_rev)
				buf.n.append(fn_rev)
				buf.n.append(fn_rev)
				buf.n.append(fn_rev)
				buf.uv.append(uv00)
				buf.uv.append(uv01)
				buf.uv.append(uv11)
				buf.uv.append(uv10)
				buf.c.append(c00)
				buf.c.append(c01)
				buf.c.append(c11)
				buf.c.append(c10)
				buf.i.append(base_r)
				buf.i.append(base_r + 1)
				buf.i.append(base_r + 2)
				buf.i.append(base_r)
				buf.i.append(base_r + 2)
				buf.i.append(base_r + 3)
				return
			else:
				var base_f: int = buf.v.size()
				buf.v.append(p00)
				buf.v.append(p10)
				buf.v.append(p11)
				buf.v.append(p01)
				buf.n.append(na)
				buf.n.append(na)
				buf.n.append(na)
				buf.n.append(na)
				buf.uv.append(uv00)
				buf.uv.append(uv10)
				buf.uv.append(uv11)
				buf.uv.append(uv01)
				buf.c.append(c00)
				buf.c.append(c10)
				buf.c.append(c11)
				buf.c.append(c01)
				buf.i.append(base_f)
				buf.i.append(base_f + 1)
				buf.i.append(base_f + 2)
				buf.i.append(base_f)
				buf.i.append(base_f + 2)
				buf.i.append(base_f + 3)
				return

	_emit_tri_safe(buf, p00, uv00, c00, p10, uv10, c10, p11, uv11, c11, expected_normal)
	_emit_tri_safe(buf, p00, uv00, c00, p11, uv11, c11, p01, uv01, c01, expected_normal)


## Emits a wall quad along 2D segment p0 -> p1 spanning [y0, y1] with outward normal N_out = (d.y, 0, -d.x).
static func _emit_wall_quad(
	buf: _SurfBuf,
	p0: Vector2,
	p1: Vector2,
	y0: float,
	y1: float,
	n_out: Vector3,
	c_bot: Color,
	c_top: Color,
	u_offset: float = 0.0
) -> void:
	if y1 - y0 <= 0.005:
		return
	var seg_len: float = p0.distance_to(p1)
	if seg_len <= 0.005:
		return
	var h: float = y1 - y0
	var v00: Vector3 = Vector3(p0.x, y0, p0.y)
	var v10: Vector3 = Vector3(p1.x, y0, p1.y)
	var v11: Vector3 = Vector3(p1.x, y1, p1.y)
	var v01: Vector3 = Vector3(p0.x, y1, p0.y)
	var u0: float = u_offset
	var u1: float = u_offset + seg_len
	_emit_quad_safe(
		buf,
		v00, Vector2(u0, y0), c_bot,
		v10, Vector2(u1, y0), c_bot,
		v11, Vector2(u1, y0 + h), c_top,
		v01, Vector2(u0, y0 + h), c_top,
		n_out
	)


## Emits an oriented box in orthonormal (right, up, fwd) basis.
## face_mask bitmask: 1=+fwd, 2=-fwd, 4=+right, 8=-right, 16=+up, 32=-up (31 = omit bottom, 63 = all 6).
static func _emit_oriented_box(
	buf: _SurfBuf,
	center: Vector3,
	right: Vector3,
	up: Vector3,
	fwd: Vector3,
	sx: float,
	sy: float,
	sz: float,
	c_bot: Color,
	c_top: Color,
	face_mask: int = 63
) -> void:
	if sx <= 0.004 or sy <= 0.004 or sz <= 0.004:
		return
	var rx: Vector3 = right * (0.5 * sx)
	var uy: Vector3 = up * (0.5 * sy)
	var fz: Vector3 = fwd * (0.5 * sz)

	var b00: Vector3 = center - rx - uy - fz
	var b10: Vector3 = center + rx - uy - fz
	var b11: Vector3 = center + rx - uy + fz
	var b01: Vector3 = center - rx - uy + fz

	var t00: Vector3 = center - rx + uy - fz
	var t10: Vector3 = center + rx + uy - fz
	var t11: Vector3 = center + rx + uy + fz
	var t01: Vector3 = center - rx + uy + fz

	if (face_mask & 1) != 0:
		_emit_quad_safe(buf, b01, Vector2(0.0, 0.0), c_bot, b11, Vector2(sx, 0.0), c_bot, t11, Vector2(sx, sy), c_top, t01, Vector2(0.0, sy), c_top, fwd)
	if (face_mask & 2) != 0:
		_emit_quad_safe(buf, b10, Vector2(0.0, 0.0), c_bot, b00, Vector2(sx, 0.0), c_bot, t00, Vector2(sx, sy), c_top, t10, Vector2(0.0, sy), c_top, -fwd)
	if (face_mask & 4) != 0:
		_emit_quad_safe(buf, b11, Vector2(0.0, 0.0), c_bot, b10, Vector2(sz, 0.0), c_bot, t10, Vector2(sz, sy), c_top, t11, Vector2(0.0, sy), c_top, right)
	if (face_mask & 8) != 0:
		_emit_quad_safe(buf, b00, Vector2(0.0, 0.0), c_bot, b01, Vector2(sz, 0.0), c_bot, t01, Vector2(sz, sy), c_top, t00, Vector2(0.0, sy), c_top, -right)
	if (face_mask & 16) != 0:
		_emit_quad_safe(buf, t01, Vector2(0.0, 0.0), c_top, t11, Vector2(sx, 0.0), c_top, t10, Vector2(sx, sz), c_top, t00, Vector2(0.0, sz), c_top, up)
	if (face_mask & 32) != 0:
		_emit_quad_safe(buf, b00, Vector2(0.0, 0.0), c_bot, b10, Vector2(sx, 0.0), c_bot, b11, Vector2(sx, sz), c_bot, b01, Vector2(0.0, sz), c_bot, -up)


## Emits a recessed parallax window pane (recessed 0.14m along -N_out) with ZERO-DRIFT metric UVs:
##   T_w = cross(UP, N_out) = (-d.x, 0, -d.y) points from P1 -> P0!
##   v00 -> (W, 0), v10 -> (0, 0), v11 -> (0, H), v01 -> (W, H)
## Plus the 4-sided 0.14m-deep masonry/metal window reveal frame + optional projecting stone sill.
static func _emit_recessed_window_with_reveal(
	win_buf: _SurfBuf,
	reveal_buf: _SurfBuf,
	sill_buf: _SurfBuf,
	edge_a: Vector2,
	dir_2d: Vector2,
	n_out: Vector3,
	s0: float,
	s1: float,
	y_bot: float,
	y_top: float,
	recess_m: float,
	win_col: Color,
	rev_col_bot: Color,
	rev_col_top: Color,
	add_stone_sill: bool = true
) -> void:
	var w: float = s1 - s0
	var h: float = y_top - y_bot
	if w <= 0.08 or h <= 0.08:
		return

	var p1: Vector2 = edge_a + dir_2d * s1
	var p0: Vector2 = p1 - dir_2d * w
	var d3: Vector3 = Vector3(dir_2d.x, 0.0, dir_2d.y)
	var in_shift: Vector3 = -n_out * recess_m

	var o00: Vector3 = Vector3(p0.x, y_bot, p0.y)
	var o10: Vector3 = Vector3(p1.x, y_bot, p1.y)
	var o11: Vector3 = Vector3(p1.x, y_top, p1.y)
	var o01: Vector3 = Vector3(p0.x, y_top, p0.y)

	var v00: Vector3 = o00 + in_shift
	var v10: Vector3 = o10 + in_shift
	var v11: Vector3 = o11 + in_shift
	var v01: Vector3 = o01 + in_shift

	# Exact CW outward window quad: (v11 - v00).cross(v10 - v00) == +(W * H) * n_out
	# Exact metric UV invariant: v - UV.x * T_w - UV.y * UP == v10 to < 1e-6m at all 4 corners!
	var base_w: int = win_buf.v.size()
	win_buf.v.append(v00)
	win_buf.v.append(v10)
	win_buf.v.append(v11)
	win_buf.v.append(v01)
	win_buf.n.append(n_out)
	win_buf.n.append(n_out)
	win_buf.n.append(n_out)
	win_buf.n.append(n_out)
	win_buf.uv.append(Vector2(w, 0.0))
	win_buf.uv.append(Vector2(0.0, 0.0))
	win_buf.uv.append(Vector2(0.0, h))
	win_buf.uv.append(Vector2(w, h))
	win_buf.c.append(win_col)
	win_buf.c.append(win_col)
	win_buf.c.append(win_col)
	win_buf.c.append(win_col)
	win_buf.i.append(base_w)
	win_buf.i.append(base_w + 1)
	win_buf.i.append(base_w + 2)
	win_buf.i.append(base_w)
	win_buf.i.append(base_w + 2)
	win_buf.i.append(base_w + 3)

	if recess_m > 0.005 and reveal_buf != null:
		# Left jamb (at s0, faces +d3)
		_emit_quad_safe(
			reveal_buf,
			o00, Vector2(0.0, 0.0), rev_col_bot,
			v00, Vector2(recess_m, 0.0), rev_col_bot,
			v01, Vector2(recess_m, h), rev_col_top,
			o01, Vector2(0.0, h), rev_col_top,
			d3
		)
		# Right jamb (at s1, faces -d3)
		_emit_quad_safe(
			reveal_buf,
			v10, Vector2(0.0, 0.0), rev_col_bot,
			o10, Vector2(recess_m, 0.0), rev_col_bot,
			o11, Vector2(recess_m, h), rev_col_top,
			v11, Vector2(0.0, h), rev_col_top,
			-d3
		)
		# Bottom sill reveal (at y_bot, faces +Y)
		_emit_quad_safe(
			reveal_buf,
			o00, Vector2(0.0, 0.0), rev_col_bot,
			o10, Vector2(w, 0.0), rev_col_bot,
			v10, Vector2(w, recess_m), rev_col_bot,
			v00, Vector2(0.0, recess_m), rev_col_bot,
			Vector3.UP
		)
		# Top lintel soffit (at y_top, faces -Y)
		_emit_quad_safe(
			reveal_buf,
			v01, Vector2(0.0, 0.0), rev_col_top,
			v11, Vector2(w, 0.0), rev_col_top,
			o11, Vector2(w, recess_m), rev_col_top,
			o01, Vector2(0.0, recess_m), rev_col_top,
			Vector3.DOWN
		)

	if add_stone_sill and sill_buf != null and w >= 0.45:
		var sill_center: Vector3 = 0.5 * (o00 + o10) + Vector3(0.0, -0.055, 0.0) + n_out * 0.035
		_emit_oriented_box(
			sill_buf,
			sill_center,
			d3,
			Vector3.UP,
			n_out,
			w + 0.12,
			0.11,
			0.09,
			_vc(0.68, 0.28, _SUB_LIMESTONE),
			_vc(0.92, 0.12, _SUB_LIMESTONE),
			61
		)


## Emits horizontal polygon cap (+Y upward or -Y downward) across (outer_ccw, holes_cw).
static func _emit_polygon_cap(
	buf: _SurfBuf,
	outer_ccw: PackedVector2Array,
	holes_cw: Array[PackedVector2Array],
	y_val: float,
	upward: bool,
	col: Color,
	uv_scale: float = 0.25
) -> void:
	if buf == null or outer_ccw.size() < 3:
		return
	var bridged: PackedVector2Array = OsmCampusLoaderScript.bridge_holes_for_triangulation(outer_ccw, holes_cw)
	var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(bridged)
	if tri_idx.is_empty() and not holes_cw.is_empty():
		bridged = outer_ccw
		tri_idx = Geometry2D.triangulate_polygon(bridged)
	if tri_idx.size() < 3:
		return

	var exp_n: Vector3 = Vector3.UP if upward else Vector3.DOWN
	var tc: int = tri_idx.size()
	for t: int in range(0, tc - 2, 3):
		var p0: Vector2 = bridged[tri_idx[t]]
		var p1: Vector2 = bridged[tri_idx[t + 1]]
		var p2: Vector2 = bridged[tri_idx[t + 2]]
		var v0: Vector3 = Vector3(p0.x, y_val, p0.y)
		var v1: Vector3 = Vector3(p1.x, y_val, p1.y)
		var v2: Vector3 = Vector3(p2.x, y_val, p2.y)
		var uv0: Vector2 = Vector2(p0.x * uv_scale, p0.y * uv_scale)
		var uv1: Vector2 = Vector2(p1.x * uv_scale, p1.y * uv_scale)
		var uv2: Vector2 = Vector2(p2.x * uv_scale, p2.y * uv_scale)
		_emit_tri_safe(buf, v0, uv0, col, v1, uv1, col, v2, uv2, col, exp_n)


## Appends a non-degenerate CW collider triangle to col_faces.
static func _emit_col_tri(
	col_faces: PackedVector3Array,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	expected_normal: Vector3 = Vector3.ZERO
) -> void:
	if not v0.is_finite() or not v1.is_finite() or not v2.is_finite():
		return
	var fn: Vector3 = (v2 - v0).cross(v1 - v0)
	if fn.length_squared() <= 1e-8:
		return
	if expected_normal.length_squared() > 1e-6 and fn.dot(expected_normal) < 0.0:
		col_faces.append(v0)
		col_faces.append(v2)
		col_faces.append(v1)
	else:
		col_faces.append(v0)
		col_faces.append(v1)
		col_faces.append(v2)


static func _emit_col_quad(
	col_faces: PackedVector3Array,
	p00: Vector3,
	p10: Vector3,
	p11: Vector3,
	p01: Vector3,
	expected_normal: Vector3
) -> void:
	_emit_col_tri(col_faces, p00, p10, p11, expected_normal)
	_emit_col_tri(col_faces, p00, p11, p01, expected_normal)


static func _emit_col_wall_quad(
	col_faces: PackedVector3Array,
	p0: Vector2,
	p1: Vector2,
	y0: float,
	y1: float,
	n_out: Vector3
) -> void:
	if y1 - y0 <= 0.005 or p0.distance_to(p1) <= 0.005:
		return
	_emit_col_quad(
		col_faces,
		Vector3(p0.x, y0, p0.y),
		Vector3(p1.x, y0, p1.y),
		Vector3(p1.x, y1, p1.y),
		Vector3(p0.x, y1, p0.y),
		n_out
	)


static func _emit_col_polygon_cap(
	col_faces: PackedVector3Array,
	outer_ccw: PackedVector2Array,
	holes_cw: Array[PackedVector2Array],
	y_val: float,
	upward: bool
) -> void:
	if outer_ccw.size() < 3:
		return
	var bridged: PackedVector2Array = OsmCampusLoaderScript.bridge_holes_for_triangulation(outer_ccw, holes_cw)
	var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(bridged)
	if tri_idx.is_empty() and not holes_cw.is_empty():
		bridged = outer_ccw
		tri_idx = Geometry2D.triangulate_polygon(bridged)
	if tri_idx.size() < 3:
		return
	var exp_n: Vector3 = Vector3.UP if upward else Vector3.DOWN
	var tc: int = tri_idx.size()
	for t: int in range(0, tc - 2, 3):
		var p0: Vector2 = bridged[tri_idx[t]]
		var p1: Vector2 = bridged[tri_idx[t + 1]]
		var p2: Vector2 = bridged[tri_idx[t + 2]]
		_emit_col_tri(
			col_faces,
			Vector3(p0.x, y_val, p0.y),
			Vector3(p1.x, y_val, p1.y),
			Vector3(p2.x, y_val, p2.y),
			exp_n
		)


static func _emit_occ_tri(
	occ_verts: PackedVector3Array,
	occ_indices: PackedInt32Array,
	v0: Vector3,
	v1: Vector3,
	v2: Vector3,
	expected_normal: Vector3
) -> void:
	var fn: Vector3 = (v2 - v0).cross(v1 - v0)
	if fn.length_squared() <= 1e-8:
		return
	var base: int = occ_verts.size()
	if fn.dot(expected_normal) < 0.0:
		occ_verts.append(v0)
		occ_verts.append(v2)
		occ_verts.append(v1)
	else:
		occ_verts.append(v0)
		occ_verts.append(v1)
		occ_verts.append(v2)
	occ_indices.append(base)
	occ_indices.append(base + 1)
	occ_indices.append(base + 2)


# ==============================================================================
# 4. 2D Portal Corridor Clipping & Concave / Courtyard Polygon Algebra
# ==============================================================================

## Clips 2D segment [q0, q1] by subtracting all 2D portal corridor boxes in portal_corridors
## ( skipping portal_idx == skip_portal_idx so a portal's own jambs/piers remain flush ).
static func _clip_segment_outside_portal_corridors(
	q0: Vector2,
	q1: Vector2,
	portal_corridors: Array[Dictionary],
	skip_portal_idx: int = -1,
	extra_pad_u: float = 0.05
) -> Array[Vector2]:
	var intervals: Array[Vector2] = [Vector2(0.0, 1.0)]
	var dq: Vector2 = q1 - q0
	if dq.length_squared() <= 1e-8:
		var empty_res: Array[Vector2] = []
		return empty_res

	for p_i: int in range(portal_corridors.size()):
		if p_i == skip_portal_idx:
			continue
		var pc: Dictionary = portal_corridors[p_i]
		var center_2d: Vector2 = pc["center"] as Vector2
		var t_ax: Vector2 = pc["t_axis"] as Vector2
		var n_ax: Vector2 = pc["n_axis"] as Vector2
		var half_u: float = float(pc["half_w"]) + extra_pad_u
		var half_v: float = float(pc["half_d"])

		var rel0: Vector2 = q0 - center_2d
		var u0: float = rel0.dot(t_ax)
		var v0: float = rel0.dot(n_ax)
		var du: float = dq.dot(t_ax)
		var dv: float = dq.dot(n_ax)

		# Liang-Barsky [t_min, t_max] inside [-half_u, +half_u] x [-half_v, +half_v]
		var t_enter: float = 0.0
		var t_exit: float = 1.0
		var hit_box: bool = true

		for axis_k: int in range(2):
			var pos_val: float = u0 if axis_k == 0 else v0
			var dir_val: float = du if axis_k == 0 else dv
			var bound_val: float = half_u if axis_k == 0 else half_v
			if absf(dir_val) <= 1e-8:
				if absf(pos_val) >= bound_val:
					hit_box = false
					break
			else:
				var ta: float = (-bound_val - pos_val) / dir_val
				var tb: float = (bound_val - pos_val) / dir_val
				if ta > tb:
					var tmp_t: float = ta
					ta = tb
					tb = tmp_t
				t_enter = maxf(t_enter, ta)
				t_exit = minf(t_exit, tb)
				if t_enter >= t_exit:
					hit_box = false
					break

		if hit_box and t_exit > t_enter + 1e-5:
			var next_iv: Array[Vector2] = []
			for iv: Vector2 in intervals:
				var a: float = iv.x
				var b: float = iv.y
				if t_exit <= a + 1e-5 or t_enter >= b - 1e-5:
					next_iv.append(iv)
				else:
					if t_enter > a + 1e-4:
						next_iv.append(Vector2(a, t_enter))
					if t_exit < b - 1e-4:
						next_iv.append(Vector2(t_exit, b))
			intervals = next_iv
			if intervals.is_empty():
				break

	var out_pts: Array[Vector2] = []
	for iv2: Vector2 in intervals:
		var pa: Vector2 = q0 + dq * iv2.x
		var pb: Vector2 = q0 + dq * iv2.y
		if pa.distance_to(pb) > 0.015:
			out_pts.append(pa)
			out_pts.append(pb)
	return out_pts


## Exact 2D SAT test: returns true if 2D triangle (a, b, c) intersects oriented portal corridor box.
static func _tri2d_intersects_portal_box(
	a: Vector2,
	b: Vector2,
	c: Vector2,
	center_2d: Vector2,
	t_ax: Vector2,
	n_ax: Vector2,
	half_u: float,
	half_v: float
) -> bool:
	var ra: Vector2 = a - center_2d
	var rb: Vector2 = b - center_2d
	var rc: Vector2 = c - center_2d
	var p0: Vector2 = Vector2(ra.dot(t_ax), ra.dot(n_ax))
	var p1: Vector2 = Vector2(rb.dot(t_ax), rb.dot(n_ax))
	var p2: Vector2 = Vector2(rc.dot(t_ax), rc.dot(n_ax))

	# 1. Test box axes U and V
	var min_u: float = minf(p0.x, minf(p1.x, p2.x))
	var max_u: float = maxf(p0.x, maxf(p1.x, p2.x))
	if min_u >= half_u or max_u <= -half_u:
		return false
	var min_v: float = minf(p0.y, minf(p1.y, p2.y))
	var max_v: float = maxf(p0.y, maxf(p1.y, p2.y))
	if min_v >= half_v or max_v <= -half_v:
		return false

	# 2. Test 3 triangle edge normals in (u, v) space
	var tri_pts: Array[Vector2] = [p0, p1, p2]
	for ei: int in range(3):
		var e: Vector2 = tri_pts[(ei + 1) % 3] - tri_pts[ei]
		if e.length_squared() <= 1e-10:
			continue
		var axis: Vector2 = Vector2(-e.y, e.x)
		var box_r: float = absf(axis.x) * half_u + absf(axis.y) * half_v
		var d0: float = tri_pts[0].dot(axis)
		var d1: float = tri_pts[1].dot(axis)
		var d2: float = tri_pts[2].dot(axis)
		var t_min: float = minf(d0, minf(d1, d2))
		var t_max: float = maxf(d0, maxf(d1, d2))
		if t_min >= box_r - 1e-5 or t_max <= -box_r + 1e-5:
			return false

	return true


## Appends flagship collider triangles while strictly guaranteeing NO wall/pier triangle
## overlapping y in (0.05, 3.25) ever intersects any portal's open walkthrough corridor!
static func _append_filtered_flagship_col_faces(
	dst_faces: PackedVector3Array,
	candidate_faces: PackedVector3Array,
	portal_corridors: Array[Dictionary]
) -> void:
	var n: int = candidate_faces.size()
	for idx: int in range(0, n - 2, 3):
		var v0: Vector3 = candidate_faces[idx]
		var v1: Vector3 = candidate_faces[idx + 1]
		var v2: Vector3 = candidate_faces[idx + 2]
		var y_min: float = minf(v0.y, minf(v1.y, v2.y))
		var y_max: float = maxf(v0.y, maxf(v1.y, v2.y))

		var blocked: bool = false
		# Keep floor at y <= 0.04m and lintels/upper walls at y >= 3.19m; filter low wall tris
		if y_max > 0.05 and y_min < 3.19 and not portal_corridors.is_empty():
			var a2: Vector2 = Vector2(v0.x, v0.z)
			var b2: Vector2 = Vector2(v1.x, v1.z)
			var c2: Vector2 = Vector2(v2.x, v2.z)
			for pc: Dictionary in portal_corridors:
				var center_2d: Vector2 = pc["center"] as Vector2
				var t_ax: Vector2 = pc["t_axis"] as Vector2
				var n_ax: Vector2 = pc["n_axis"] as Vector2
				# Allow exact jamb plane at |u| == half_w while rejecting anything inside |u| < half_w - 0.015
				var clear_half_u: float = maxf(0.20, float(pc["half_w"]) - 0.015)
				var clear_half_v: float = float(pc["half_d"])
				if _tri2d_intersects_portal_box(a2, b2, c2, center_2d, t_ax, n_ax, clear_half_u, clear_half_v):
					blocked = true
					break

		if not blocked:
			dst_faces.append(v0)
			dst_faces.append(v1)
			dst_faces.append(v2)


static func _clean_ring_2d(raw: PackedVector2Array, min_edge_m: float = 0.02) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: int = raw.size()
	if n < 3:
		return out
	var min_sq: float = min_edge_m * min_edge_m
	for i: int in range(n):
		var pt: Vector2 = raw[i]
		if not pt.is_finite():
			continue
		if out.is_empty() or out[out.size() - 1].distance_squared_to(pt) > min_sq:
			out.append(pt)
	while out.size() >= 3 and out[0].distance_squared_to(out[out.size() - 1]) <= min_sq:
		out.remove_at(out.size() - 1)
	return out


static func _subdivide_ring_max_seg(ring: PackedVector2Array, max_seg_m: float) -> PackedVector2Array:
	var n: int = ring.size()
	if n < 3 or max_seg_m <= 0.25:
		return ring
	var out: PackedVector2Array = PackedVector2Array()
	for i: int in range(n):
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		out.append(a)
		var d: float = a.distance_to(b)
		if d > max_seg_m:
			var steps: int = int(ceilf(d / max_seg_m))
			for s: int in range(1, steps):
				out.append(a.lerp(b, float(s) / float(steps)))
	return out


## Deflates (outer_ccw, holes_cw) inward by inset_d > 0 using Geometry2D.offset_polygon & clip_polygons.
## Returns Array[Dictionary] of {"outer": PackedVector2Array (area > 0), "holes": Array[PackedVector2Array] (area < 0)}.
static func _deflate_polygon_with_holes(
	outer_ccw: PackedVector2Array,
	holes_cw: Array[PackedVector2Array],
	inset_d: float,
	min_island_area: float = 0.35
) -> Array[Dictionary]:
	var islands: Array[Dictionary] = []
	if outer_ccw.size() < 3 or inset_d <= 0.001:
		return islands

	var base_outer: PackedVector2Array = outer_ccw.duplicate()
	if OsmCampusLoaderScript.signed_area_xz(base_outer) < 0.0:
		base_outer.reverse()
	var orig_area: float = absf(OsmCampusLoaderScript.signed_area_xz(base_outer))

	var raw_shrunk: Array[PackedVector2Array] = Geometry2D.offset_polygon(base_outer, -inset_d, Geometry2D.JOIN_MITER)
	# Orientation safety check: if Clipper inflated instead of deflating, flip delta sign
	var shrunk_sum: float = 0.0
	for sr: PackedVector2Array in raw_shrunk:
		shrunk_sum += absf(OsmCampusLoaderScript.signed_area_xz(sr))
	if shrunk_sum > orig_area + 0.05:
		raw_shrunk = Geometry2D.offset_polygon(base_outer, inset_d, Geometry2D.JOIN_MITER)

	var current_rings: Array[PackedVector2Array] = []
	for r0: PackedVector2Array in raw_shrunk:
		var cleaned: PackedVector2Array = _clean_ring_2d(r0, 0.02)
		if cleaned.size() >= 3 and absf(OsmCampusLoaderScript.signed_area_xz(cleaned)) >= min_island_area:
			if OsmCampusLoaderScript.signed_area_xz(cleaned) < 0.0:
				cleaned.reverse()
			current_rings.append(cleaned)

	if current_rings.is_empty():
		return islands

	if holes_cw.is_empty():
		for cr: PackedVector2Array in current_rings:
			var empty_h: Array[PackedVector2Array] = []
			islands.append({"outer": cr, "holes": empty_h})
		return islands

	# Expand each courtyard hole outward by +inset_d and subtract from current_rings
	var expanded_holes: Array[PackedVector2Array] = []
	for h_raw: PackedVector2Array in holes_cw:
		if h_raw.size() < 3:
			continue
		var h_pos: PackedVector2Array = h_raw.duplicate()
		if OsmCampusLoaderScript.signed_area_xz(h_pos) < 0.0:
			h_pos.reverse()
		var h_orig_a: float = absf(OsmCampusLoaderScript.signed_area_xz(h_pos))
		var h_off: Array[PackedVector2Array] = Geometry2D.offset_polygon(h_pos, inset_d, Geometry2D.JOIN_MITER)
		var h_off_sum: float = 0.0
		for hr: PackedVector2Array in h_off:
			h_off_sum += absf(OsmCampusLoaderScript.signed_area_xz(hr))
		if h_off_sum < h_orig_a - 0.05:
			h_off = Geometry2D.offset_polygon(h_pos, -inset_d, Geometry2D.JOIN_MITER)
		for hr2: PackedVector2Array in h_off:
			var hc: PackedVector2Array = _clean_ring_2d(hr2, 0.02)
			if hc.size() >= 3 and absf(OsmCampusLoaderScript.signed_area_xz(hc)) >= 0.05:
				if OsmCampusLoaderScript.signed_area_xz(hc) < 0.0:
					hc.reverse()
				expanded_holes.append(hc)

	var pool: Array[PackedVector2Array] = current_rings
	for eh: PackedVector2Array in expanded_holes:
		var next_pool: Array[PackedVector2Array] = []
		for piece: PackedVector2Array in pool:
			var clipped: Array[PackedVector2Array] = Geometry2D.clip_polygons(piece, eh)
			for cp: PackedVector2Array in clipped:
				var c_clean: PackedVector2Array = _clean_ring_2d(cp, 0.02)
				if c_clean.size() >= 3 and absf(OsmCampusLoaderScript.signed_area_xz(c_clean)) >= min_island_area:
					next_pool.append(c_clean)
		pool = next_pool
		if pool.is_empty():
			return islands

	# Classify pool rings into outer islands (even containment depth) and inner holes (odd depth)
	var ring_Count: int = pool.size()
	var abs_areas: PackedFloat32Array = PackedFloat32Array()
	abs_areas.resize(ring_Count)
	for i: int in range(ring_Count):
		abs_areas[i] = absf(OsmCampusLoaderScript.signed_area_xz(pool[i]))

	var parent_idx: PackedInt32Array = PackedInt32Array()
	parent_idx.resize(ring_Count)
	var depth_arr: PackedInt32Array = PackedInt32Array()
	depth_arr.resize(ring_Count)

	for i: int in range(ring_Count):
		var depth_i: int = 0
		var best_p: int = -1
		var best_p_area: float = INF
		var test_pt: Vector2 = pool[i][0]
		for j: int in range(ring_Count):
			if i == j or abs_areas[j] <= abs_areas[i] + 1e-4:
				continue
			if Geometry2D.is_point_in_polygon(test_pt, pool[j]):
				depth_i += 1
				if abs_areas[j] < best_p_area:
					best_p_area = abs_areas[j]
					best_p = j
		depth_arr[i] = depth_i
		parent_idx[i] = best_p

	var island_map: Dictionary = {}
	for i: int in range(ring_Count):
		if (depth_arr[i] % 2) == 0:
			var out_r: PackedVector2Array = pool[i].duplicate()
			if OsmCampusLoaderScript.signed_area_xz(out_r) < 0.0:
				out_r.reverse()
			var h_list: Array[PackedVector2Array] = []
			var rec: Dictionary = {"outer": out_r, "holes": h_list}
			island_map[i] = rec
			islands.append(rec)

	for i: int in range(ring_Count):
		if (depth_arr[i] % 2) == 1:
			var pid: int = parent_idx[i]
			if island_map.has(pid):
				var h_r: PackedVector2Array = pool[i].duplicate()
				if OsmCampusLoaderScript.signed_area_xz(h_r) > 0.0:
					h_r.reverse()
				var irec: Dictionary = island_map[pid] as Dictionary
				var ih: Array[PackedVector2Array] = irec["holes"] as Array[PackedVector2Array]
				ih.append(h_r)

	return islands


## Computes edge-length-weighted principal long/short axes & spans of outer_ccw.
static func _compute_principal_axes(outer_ccw: PackedVector2Array) -> Dictionary:
	var n: int = outer_ccw.size()
	var sum_c2: float = 0.0
	var sum_s2: float = 0.0
	for i: int in range(n):
		var d: Vector2 = outer_ccw[(i + 1) % n] - outer_ccw[i]
		var l: float = d.length()
		if l > 1e-4:
			var ang: float = atan2(d.y, d.x)
			sum_c2 += l * cos(2.0 * ang)
			sum_s2 += l * sin(2.0 * ang)

	var base_ang: float = 0.5 * atan2(sum_s2, sum_c2) if (absf(sum_c2) + absf(sum_s2) > 1e-5) else 0.0
	var ax_a: Vector2 = Vector2(cos(base_ang), sin(base_ang))
	var ax_b: Vector2 = Vector2(-ax_a.y, ax_a.x)

	var min_a: float = INF
	var max_a: float = -INF
	var min_b: float = INF
	var max_b: float = -INF
	for p: Vector2 in outer_ccw:
		var pa: float = p.dot(ax_a)
		var pb: float = p.dot(ax_b)
		min_a = minf(min_a, pa)
		max_a = maxf(max_a, pa)
		min_b = minf(min_b, pb)
		max_b = maxf(max_b, pb)

	var span_a: float = maxf(0.5, max_a - min_a)
	var span_b: float = maxf(0.5, max_b - min_b)

	if span_a >= span_b:
		var mid_pt: Vector2 = ax_a * (0.5 * (min_a + max_a)) + ax_b * (0.5 * (min_b + max_b))
		return {
			"dir_long": ax_a,
			"dir_short": ax_b,
			"half_L": 0.5 * span_a,
			"half_W": 0.5 * span_b,
			"mid_2d": mid_pt,
		}
	else:
		var mid_pt2: Vector2 = ax_b * (0.5 * (min_b + max_b)) + ax_a * (0.5 * (min_a + max_a))
		return {
			"dir_long": ax_b,
			"dir_short": ax_a,
			"half_L": 0.5 * span_b,
			"half_W": 0.5 * span_a,
			"mid_2d": mid_pt2,
		}


static func _min_distance_to_rings(pt: Vector2, outer_ccw: PackedVector2Array, holes_cw: Array[PackedVector2Array]) -> float:
	var min_sq: float = INF
	var n: int = outer_ccw.size()
	for i: int in range(n):
		var seg_pt: Vector2 = Geometry2D.get_closest_point_to_segment(pt, outer_ccw[i], outer_ccw[(i + 1) % n])
		var dsq: float = pt.distance_squared_to(seg_pt)
		if dsq < min_sq:
			min_sq = dsq
	for h: PackedVector2Array in holes_cw:
		var hn: int = h.size()
		for j: int in range(hn):
			var seg_pt2: Vector2 = Geometry2D.get_closest_point_to_segment(pt, h[j], h[(j + 1) % hn])
			var dsq2: float = pt.distance_squared_to(seg_pt2)
			if dsq2 < min_sq:
				min_sq = dsq2
	return sqrt(min_sq) if is_finite(min_sq) else 0.0


# ==============================================================================
# 5. Per-Building Normalization, Facade Styling & Hollow Flagship Shells
# ==============================================================================

static func _extrude_single_building(
	raw_bldg: Dictionary,
	b_idx: int,
	local_origin_xz: Vector2,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	occ_verts: PackedVector3Array,
	occ_indices: PackedInt32Array,
	hvac_xforms: Array[Transform3D],
	root: Node3D,
	include_colliders: bool,
	include_occluders: bool,
	include_hvac: bool
) -> void:
	var spec: Dictionary = _normalize_building_spec(raw_bldg, local_origin_xz)
	if spec.is_empty():
		return

	var short_code: String = spec["short_code"] as String
	var roof_shape: String = spec["roof_shape"] as String

	# Dedicated hero landmark builders
	if roof_shape == "spired_tower" or short_code == "BELL":
		_build_bell_tower_landmark(spec, bufs, col_faces, root, include_colliders)
		return

	if roof_shape == "dome":
		_build_dome_landmark(spec, b_idx, bufs, col_faces, occ_verts, occ_indices, include_colliders, include_occluders)
		return

	var outer_ring: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var hole_rings: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var height_m: float = float(spec["height_m"])
	var min_height_m: float = float(spec["min_height_m"])
	var levels: int = int(spec["levels"])
	var category: String = spec["category"] as String
	var material_hint: String = spec["material_hint"] as String
	var area_m2: float = float(spec["area_m2"])
	var center_xz: Vector2 = spec["center_xz"] as Vector2
	var aabb_xz: Rect2 = spec["aabb_xz"] as Rect2
	var is_flagship: bool = bool(spec["is_flagship_walkable"])
	var portals: Array[Dictionary] = spec["portals"] as Array[Dictionary]

	# Compute eave_y where vertical exterior facade walls terminate and roof begins
	var eave_y: float = height_m
	var axes_info: Dictionary = {}
	if roof_shape == "flat":
		eave_y = maxf(min_height_m + 2.2, height_m - 0.20)
	elif roof_shape == "gabled_slate" or roof_shape == "gabled":
		var max_eave: float = maxf(3.60, height_m * 0.82)
		eave_y = clampf(height_m - 3.4, 3.60, max_eave)
		if is_flagship:
			eave_y = maxf(eave_y, 4.95)
	elif roof_shape == "barrel":
		axes_info = _compute_principal_axes(outer_ring)
		var half_w: float = float(axes_info["half_W"])
		var vault_rise: float = clampf(half_w * 0.24, 3.0, 4.8)
		eave_y = maxf(3.80, height_m - vault_rise)

	var base_y: float = min_height_m if min_height_m > 0.05 else _FOUNDATION_Y
	if min_height_m > 0.05:
		# Elevated bridge/overpass building: emit -Y underside soffit cap
		_emit_polygon_cap(
			bufs[SURF_LIMESTONE],
			outer_ring,
			hole_rings,
			min_height_m,
			false,
			_vc(0.62, 0.26, _SUB_LIMESTONE),
			0.30
		)
		if include_colliders:
			_emit_col_polygon_cap(col_faces, outer_ring, hole_rings, min_height_m, false)

	var is_garage: bool = (category == "parking_garage" or material_hint == "concrete_open_deck")
	var bldg_col_faces: PackedVector3Array = PackedVector3Array()

	if is_flagship:
		_extrude_flagship_hollow_walls_and_shell(
			spec,
			b_idx,
			eave_y,
			bufs,
			bldg_col_faces,
			include_colliders
		)
	elif is_garage:
		_extrude_parking_garage_walls(
			outer_ring,
			hole_rings,
			base_y,
			eave_y,
			levels,
			b_idx,
			bufs,
			bldg_col_faces,
			include_colliders
		)
	else:
		_extrude_standard_building_walls(
			outer_ring,
			hole_rings,
			base_y,
			min_height_m,
			eave_y,
			height_m,
			levels,
			category,
			material_hint,
			roof_shape,
			b_idx,
			bufs,
			bldg_col_faces,
			include_colliders
		)

	# Build roof geometry + roof collider cap
	_build_roof_for_shape(
		roof_shape,
		short_code,
		outer_ring,
		hole_rings,
		center_xz,
		aabb_xz,
		area_m2,
		eave_y,
		height_m,
		axes_info,
		bufs,
		bldg_col_faces,
		root,
		include_colliders
	)

	if include_colliders and not bldg_col_faces.is_empty():
		if is_flagship:
			var corridors: Array[Dictionary] = _build_portal_corridors(portals)
			_append_filtered_flagship_col_faces(col_faces, bldg_col_faces, corridors)
		else:
			col_faces.append_array(bldg_col_faces)

	# Chunk ArrayOccluder3D shell
	if include_occluders:
		_emit_building_occluder(
			outer_ring,
			hole_rings,
			material_hint,
			short_code,
			height_m,
			eave_y,
			min_height_m,
			is_flagship,
			is_garage,
			occ_verts,
			occ_indices
		)

	# Deterministic Rooftop HVAC scatter on flat_parapet roofs (area >= 280m2, height >= 8.0m)
	if include_hvac and roof_shape == "flat_parapet" and area_m2 >= 280.0 and height_m >= 8.0 and not is_garage:
		var parapet_h: float = 0.65 if height_m >= 6.0 else 0.30
		var y_roof: float = height_m - parapet_h
		_scatter_rooftop_hvac(
			outer_ring,
			hole_rings,
			aabb_xz,
			center_xz,
			area_m2,
			y_roof,
			b_idx,
			hvac_xforms
		)


static func _build_portal_corridors(portals: Array[Dictionary]) -> Array[Dictionary]:
	var corridors: Array[Dictionary] = []
	for p: Dictionary in portals:
		var w_pos: Vector3 = p["world_pos"] as Vector3
		var out_n: Vector3 = p["outward_normal"] as Vector3
		var n2: Vector2 = Vector2(out_n.x, out_n.z)
		if n2.length_squared() <= 1e-6:
			n2 = Vector2(0.0, 1.0)
		else:
			n2 = n2.normalized()
		var t2: Vector2 = Vector2(-n2.y, n2.x)
		var w_m: float = maxf(1.20, _to_float(p.get("width_m", 2.60), 2.60))
		corridors.append({
			"center": Vector2(w_pos.x, w_pos.z),
			"t_axis": t2,
			"n_axis": n2,
			"half_w": 0.5 * w_m,
			"half_d": 2.50,
			"edge_index": _to_int(p.get("edge_index", -1), -1),
		})
	return corridors


static func _extrude_standard_building_walls(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	base_y: float,
	min_height_m: float,
	eave_y: float,
	height_m: float,
	levels: int,
	category: String,
	material_hint: String,
	roof_shape: String,
	b_idx: int,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool
) -> void:
	var is_curtain: bool = (material_hint == "brick_glass_curtain")
	var is_limestone_dom: bool = (material_hint == "limestone_brick" or material_hint == "precast_concrete_brick")
	var is_metal_ind: bool = (material_hint == "metal_industrial")
	var is_storefront: bool = (material_hint == "brick_storefront" or category == "commercial")
	var is_small_house: bool = (category == "residential" and height_m <= 7.5 and material_hint == "residential_brick_siding")

	var primary_slot: int = SURF_BRICK
	var primary_sub: float = _SUB_BRICK
	if is_limestone_dom:
		primary_slot = SURF_LIMESTONE
		primary_sub = _SUB_LIMESTONE
	elif is_metal_ind:
		primary_slot = SURF_SLATE_METAL
		primary_sub = _SUB_SLATE_METAL

	var plinth_slot: int = SURF_BRICK if is_small_house else SURF_LIMESTONE
	var plinth_sub: float = _SUB_BRICK if is_small_house else _SUB_LIMESTONE
	var floor_base_y: float = maxf(0.0, min_height_m)
	var plinth_top_y: float = floor_base_y + clampf(minf(1.20, (eave_y - floor_base_y) * 0.22), 0.45, 1.20)
	if plinth_top_y > eave_y - 0.40:
		plinth_top_y = floor_base_y + 0.35 * maxf(0.5, eave_y - floor_base_y)

	var cornice_h: float = clampf((eave_y - floor_base_y) * 0.045, 0.24, 0.52)
	var cornice_bot_y: float = maxf(plinth_top_y + 0.20, eave_y - cornice_h)

	var all_rings: Array[PackedVector2Array] = [outer_ring]
	for hr: PackedVector2Array in hole_rings:
		all_rings.append(hr)

	for r_idx: int in range(all_rings.size()):
		var ring: PackedVector2Array = all_rings[r_idx]
		var n_verts: int = ring.size()
		for e_i: int in range(n_verts):
			var a: Vector2 = ring[e_i]
			var b: Vector2 = ring[(e_i + 1) % n_verts]
			var ab: Vector2 = b - a
			var e_len: float = ab.length()
			if e_len <= 0.02:
				continue
			var dir: Vector2 = ab / e_len
			var n2: Vector2 = Vector2(dir.y, -dir.x)
			var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
			var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)

			# Fast watertight collider quad on outer/hole wall
			if include_colliders:
				var col_top: float = height_m if roof_shape == "flat_parapet" else eave_y
				_emit_col_wall_quad(col_faces, a, b, base_y, col_top, n_out)

			# 1. Proud base plinth (proud by 0.05m with +Y beveled top ledge)
			var p_proud: float = 0.05 if min_height_m <= 0.05 else 0.0
			var pa_pl: Vector2 = a + n2 * p_proud
			var pb_pl: Vector2 = b + n2 * p_proud
			_emit_wall_quad(
				bufs[plinth_slot],
				pa_pl,
				pb_pl,
				base_y,
				plinth_top_y,
				n_out,
				_vc(0.54, 0.44, plinth_sub),
				_vc(0.80, 0.24, plinth_sub)
			)
			if p_proud > 0.005:
				# +Y top watertable ledge sealing proud plinth back to main wall plane
				_emit_quad_safe(
					bufs[plinth_slot],
					Vector3(a.x, plinth_top_y, a.y), Vector2(0.0, 0.0), _vc(0.82, 0.22, plinth_sub),
					Vector3(b.x, plinth_top_y, b.y), Vector2(e_len, 0.0), _vc(0.82, 0.22, plinth_sub),
					Vector3(pb_pl.x, plinth_top_y, pb_pl.y), Vector2(e_len, p_proud), _vc(0.86, 0.18, plinth_sub),
					Vector3(pa_pl.x, plinth_top_y, pa_pl.y), Vector2(0.0, p_proud), _vc(0.86, 0.18, plinth_sub),
					Vector3.UP
				)

			# 2. Facade body between plinth_top_y and cornice_bot_y
			_emit_facade_body_on_span(
				bufs,
				a,
				dir,
				n2,
				n_out,
				d3,
				0.0,
				e_len,
				plinth_top_y,
				cornice_bot_y,
				levels,
				primary_slot,
				primary_sub,
				is_curtain,
				is_storefront and r_idx == 0,
				is_metal_ind,
				b_idx,
				e_i
			)

			# 3. Upper cornice band (cornice_bot_y .. eave_y)
			var corn_slot: int = SURF_SLATE_METAL if (is_curtain or is_metal_ind) else SURF_LIMESTONE
			var corn_sub: float = _SUB_SLATE_METAL if (is_curtain or is_metal_ind) else _SUB_LIMESTONE
			_emit_wall_quad(
				bufs[corn_slot],
				a,
				b,
				cornice_bot_y,
				eave_y,
				n_out,
				_vc(0.76, 0.20, corn_sub),
				_vc(0.94, 0.10, corn_sub)
			)
			if e_len >= 1.20:
				var c_mid: Vector3 = Vector3(0.5 * (a.x + b.x), 0.5 * (cornice_bot_y + eave_y), 0.5 * (a.y + b.y)) + n_out * 0.07
				_emit_oriented_box(
					bufs[corn_slot],
					c_mid,
					d3,
					Vector3.UP,
					n_out,
					e_len + 0.10,
					eave_y - cornice_bot_y,
					0.14,
					_vc(0.74, 0.22, corn_sub),
					_vc(0.95, 0.10, corn_sub),
					61
				)


## Emits subdivided architectural bays (piers, spandrels, belt courses, recessed metric windows)
## across horizontal span [span_s0, span_s1] and vertical range [y_bot, y_top].
static func _emit_facade_body_on_span(
	bufs: Array[_SurfBuf],
	edge_a: Vector2,
	dir_2d: Vector2,
	n2: Vector2,
	n_out: Vector3,
	d3: Vector3,
	span_s0: float,
	span_s1: float,
	y_bot: float,
	y_top: float,
	levels: int,
	primary_slot: int,
	primary_sub: float,
	is_curtain: bool,
	is_storefront: bool,
	is_metal_ind: bool,
	b_idx: int,
	edge_idx: int,
	punch_wf: float = 0.0
) -> void:
	var span_len: float = span_s1 - span_s0
	var total_h: float = y_top - y_bot
	if span_len <= 0.02 or total_h <= 0.05:
		return

	var p_start: Vector2 = edge_a + dir_2d * span_s0
	var p_end: Vector2 = edge_a + dir_2d * span_s1

	# Short edges (< 2.20m) or windowless industrial spans -> clean solid masonry/metal wall
	if span_len < 2.20 or total_h < 1.35 or is_metal_ind:
		_emit_wall_quad(
			bufs[primary_slot],
			p_start,
			p_end,
			y_bot,
			y_top,
			n_out,
			_vc(0.68, 0.28, primary_sub),
			_vc(0.92, 0.12, primary_sub),
			span_s0
		)
		return

	var eff_levels: int = maxi(1, levels)
	var raw_story_h: float = total_h / float(eff_levels)
	while eff_levels > 1 and raw_story_h < 2.15:
		eff_levels -= 1
		raw_story_h = total_h / float(eff_levels)
	while raw_story_h > 4.40:
		eff_levels += 1
		raw_story_h = total_h / float(eff_levels)
	var story_h: float = total_h / float(eff_levels)

	# Corner piers framing this span
	var corner_pier: float = clampf(span_len * 0.08, 0.42, 0.95) if is_curtain else clampf(span_len * 0.09, 0.48, 1.05)
	var inner_len: float = span_len - 2.0 * corner_pier
	if inner_len < 1.10:
		_emit_wall_quad(
			bufs[primary_slot],
			p_start,
			p_end,
			y_bot,
			y_top,
			n_out,
			_vc(0.68, 0.28, primary_sub),
			_vc(0.92, 0.12, primary_sub),
			span_s0
		)
		return

	var target_bay_w: float = 2.95 if is_curtain else 3.05
	var bay_count: int = maxi(1, int(roundf(inner_len / target_bay_w)))
	var bay_step: float = inner_len / float(bay_count)
	while bay_step > 3.55:
		bay_count += 1
		bay_step = inner_len / float(bay_count)

	var mullion_w: float = 0.16 if is_curtain else clampf(bay_step * 0.22, 0.44, 0.72)
	var pane_w: float = bay_step - mullion_w
	if pane_w > 3.35:
		mullion_w = bay_step - 3.35
		pane_w = 3.35
	# punched masonry windows (ID_OVERRIDES academic_brick on legacy flagships): narrow panes, wide brick piers
	var punched: bool = punch_wf > 0.0 and not is_curtain
	if punched:
		pane_w = clampf(bay_step * punch_wf, 0.75, 2.2)
		mullion_w = bay_step - pane_w
	if pane_w < 0.75:
		_emit_wall_quad(
			bufs[primary_slot],
			p_start,
			p_end,
			y_bot,
			y_top,
			n_out,
			_vc(0.68, 0.28, primary_sub),
			_vc(0.92, 0.12, primary_sub),
			span_s0
		)
		return

	var c_wall_lo: Color = _vc(0.66, 0.30, primary_sub)
	var c_wall_hi: Color = _vc(0.92, 0.12, primary_sub)
	var mullion_slot: int = SURF_SLATE_METAL if is_curtain else primary_slot
	var mullion_sub: float = _SUB_SLATE_METAL if is_curtain else primary_sub

	# Emit left & right full-height corner piers
	var s_inner_0: float = span_s0 + corner_pier
	var s_inner_1: float = span_s1 - corner_pier
	_emit_wall_quad(bufs[primary_slot], p_start, edge_a + dir_2d * s_inner_0, y_bot, y_top, n_out, c_wall_lo, c_wall_hi, span_s0)
	_emit_wall_quad(bufs[primary_slot], edge_a + dir_2d * s_inner_1, p_end, y_bot, y_top, n_out, c_wall_lo, c_wall_hi, s_inner_1)

	# Emit intermediate vertical piers / curtain mullions across [s_inner_0, s_inner_1]
	var half_m: float = 0.5 * mullion_w
	# Left half-mullion at s_inner_0 and right half-mullion at s_inner_1
	_emit_wall_quad(
		bufs[mullion_slot],
		edge_a + dir_2d * s_inner_0,
		edge_a + dir_2d * (s_inner_0 + half_m),
		y_bot,
		y_top,
		n_out,
		_vc(0.68, 0.26, mullion_sub),
		_vc(0.90, 0.12, mullion_sub),
		s_inner_0
	)
	_emit_wall_quad(
		bufs[mullion_slot],
		edge_a + dir_2d * (s_inner_1 - half_m),
		edge_a + dir_2d * s_inner_1,
		y_bot,
		y_top,
		n_out,
		_vc(0.68, 0.26, mullion_sub),
		_vc(0.90, 0.12, mullion_sub),
		s_inner_1 - half_m
	)
	for bi: int in range(1, bay_count):
		var m_center: float = s_inner_0 + float(bi) * bay_step
		_emit_wall_quad(
			bufs[mullion_slot],
			edge_a + dir_2d * (m_center - half_m),
			edge_a + dir_2d * (m_center + half_m),
			y_bot,
			y_top,
			n_out,
			_vc(0.68, 0.26, mullion_sub),
			_vc(0.90, 0.12, mullion_sub),
			m_center - half_m
		)

	var win_col: Color = _vc(0.92, 0.05, _SUB_WINDOW)
	var rev_slot: int = SURF_SLATE_METAL if is_curtain else SURF_LIMESTONE
	var rev_sub: float = _SUB_SLATE_METAL if is_curtain else _SUB_LIMESTONE
	var rev_lo: Color = _vc(0.58, 0.24, rev_sub)
	var rev_hi: Color = _vc(0.78, 0.14, rev_sub)

	# Per-floor spandrels, belt courses & recessed windows inside each bay
	for lv: int in range(eff_levels):
		var fy0: float = y_bot + float(lv) * story_h
		var fy1: float = y_bot + float(lv + 1) * story_h

		var bot_spandrel: float = 0.18 if is_curtain else (0.14 if (lv == 0 and is_storefront) else clampf(story_h * 0.22, 0.42, 0.82))
		var top_spandrel: float = 0.18 if is_curtain else clampf(story_h * 0.18, 0.34, 0.65)
		var wy0: float = fy0 + bot_spandrel
		var wy1: float = fy1 - top_spandrel
		if wy1 - wy0 > 3.30:
			var excess: float = (wy1 - wy0) - 3.30
			wy0 += 0.5 * excess
			wy1 -= 0.5 * excess
		if punched:
			wy0 = fy0 + clampf(story_h * 0.26, 0.8, 1.1)
			wy1 = minf(fy1 - 0.45, wy0 + story_h * 0.52)

		var spandrel_slot: int = SURF_SLATE_METAL if is_curtain else primary_slot
		var spandrel_sub: float = _SUB_SLATE_METAL if is_curtain else primary_sub

		# Optional limestone belt course between floor 0 and floor 1 on multi-story masonry buildings
		if not is_curtain and lv == 1 and eff_levels >= 3 and span_len >= 4.0:
			var belt_p0: Vector2 = p_start + n2 * 0.03
			var belt_p1: Vector2 = p_end + n2 * 0.03
			_emit_wall_quad(
				bufs[SURF_LIMESTONE],
				belt_p0,
				belt_p1,
				fy0 - 0.12,
				fy0 + 0.14,
				n_out,
				_vc(0.74, 0.22, _SUB_LIMESTONE),
				_vc(0.92, 0.12, _SUB_LIMESTONE),
				span_s0
			)
			_emit_oriented_box(
				bufs[SURF_LIMESTONE],
				Vector3(0.5 * (p_start.x + p_end.x), fy0 + 0.01, 0.5 * (p_start.y + p_end.y)) + n_out * 0.035,
				d3,
				Vector3.UP,
				n_out,
				span_len,
				0.24,
				0.07,
				_vc(0.74, 0.22, _SUB_LIMESTONE),
				_vc(0.93, 0.12, _SUB_LIMESTONE),
				49
			)

		for bi2: int in range(bay_count):
			var ws0: float = s_inner_0 + float(bi2) * bay_step + half_m
			var ws1: float = ws0 + pane_w
			var wp0: Vector2 = edge_a + dir_2d * ws0
			var wp1: Vector2 = edge_a + dir_2d * ws1

			if wy1 - wy0 < 0.45:
				_emit_wall_quad(bufs[spandrel_slot], wp0, wp1, fy0, fy1, n_out, _vc(0.68, 0.28, spandrel_sub), _vc(0.90, 0.14, spandrel_sub), ws0)
				continue

			# Bottom spandrel below window
			if wy0 > fy0 + 0.008:
				_emit_wall_quad(
					bufs[spandrel_slot],
					wp0,
					wp1,
					fy0,
					wy0,
					n_out,
					_vc(0.66, 0.30, spandrel_sub),
					_vc(0.84, 0.18, spandrel_sub),
					ws0
				)
			# Top spandrel above window
			if fy1 > wy1 + 0.008:
				_emit_wall_quad(
					bufs[spandrel_slot],
					wp0,
					wp1,
					wy1,
					fy1,
					n_out,
					_vc(0.78, 0.20, spandrel_sub),
					_vc(0.92, 0.12, spandrel_sub),
					ws0
				)

			var use_warm: bool = false if is_curtain else _is_bay_window_warm(b_idx, edge_idx, lv, bi2, is_storefront and lv == 0)
			var w_slot: int = SURF_WINDOW_WARM if use_warm else SURF_WINDOW_COOL
			_emit_recessed_window_with_reveal(
				bufs[w_slot],
				bufs[rev_slot],
				null,
				edge_a,
				dir_2d,
				n_out,
				ws0,
				ws1,
				wy0,
				wy1,
				_WINDOW_RECESS_M,
				win_col,
				rev_lo,
				rev_hi,
				false
			)
			if punched:
				var wc: Vector2 = edge_a + dir_2d * (0.5 * (ws0 + ws1))
				var c_ls_lo: Color = _vc(0.76, 0.20, _SUB_LIMESTONE)
				var c_ls_hi: Color = _vc(0.92, 0.12, _SUB_LIMESTONE)
				_emit_oriented_box(bufs[SURF_LIMESTONE], Vector3(wc.x, wy1 + 0.12, wc.y) + n_out * 0.03, d3, Vector3.UP, n_out, pane_w + 0.22, 0.24, 0.06, c_ls_lo, c_ls_hi, 61)
				_emit_oriented_box(bufs[SURF_LIMESTONE], Vector3(wc.x, wy0 - 0.05, wc.y) + n_out * 0.045, d3, Vector3.UP, n_out, pane_w + 0.14, 0.10, 0.09, c_ls_lo, c_ls_hi, 61)


static func _is_bay_window_warm(b_idx: int, edge_idx: int, lv_idx: int, bay_idx: int, force_warm: bool) -> bool:
	if force_warm:
		return true
	var h: int = (b_idx * 19 + edge_idx * 31 + lv_idx * 13 + bay_idx * 7 + (lv_idx * bay_idx) * 3) % 20
	if h < 0:
		h += 20
	return h < 13


## Open-Deck Parking Garages (category == "parking_garage" or material_hint == "concrete_open_deck").
static func _extrude_parking_garage_walls(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	base_y: float,
	eave_y: float,
	levels: int,
	_b_idx: int,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool
) -> void:
	var eff_levels: int = maxi(2, levels)
	var total_h: float = maxf(3.2, eave_y - maxf(0.0, base_y))
	var deck_h: float = total_h / float(eff_levels)
	var rail_h: float = minf(1.15, deck_h * 0.44)
	var recess_shadow: float = 0.60

	var all_rings: Array[PackedVector2Array] = [outer_ring]
	for hr: PackedVector2Array in hole_rings:
		all_rings.append(hr)

	for ring: PackedVector2Array in all_rings:
		var nv: int = ring.size()
		for e_i: int in range(nv):
			var a: Vector2 = ring[e_i]
			var b: Vector2 = ring[(e_i + 1) % nv]
			var ab: Vector2 = b - a
			var e_len: float = ab.length()
			if e_len <= 0.03:
				continue
			var dir: Vector2 = ab / e_len
			var n2: Vector2 = Vector2(dir.y, -dir.x)
			var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
			var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)

			if include_colliders:
				_emit_col_wall_quad(col_faces, a, b, base_y, eave_y, n_out)

			# Solid brick stair/elevator cores at ends of long edges
			var core_w: float = clampf(e_len * 0.11, 1.4, 3.8) if e_len >= 12.0 else 0.0
			if core_w > 0.0:
				_emit_wall_quad(
					bufs[SURF_BRICK],
					a,
					a + dir * core_w,
					base_y,
					eave_y,
					n_out,
					_vc(0.60, 0.36, _SUB_BRICK),
					_vc(0.92, 0.14, _SUB_BRICK),
					0.0
				)
				_emit_wall_quad(
					bufs[SURF_BRICK],
					b - dir * core_w,
					b,
					base_y,
					eave_y,
					n_out,
					_vc(0.60, 0.36, _SUB_BRICK),
					_vc(0.92, 0.14, _SUB_BRICK),
					e_len - core_w
				)

			var open_s0: float = core_w
			var open_s1: float = e_len - core_w
			var open_len: float = open_s1 - open_s0
			if open_len <= 0.05:
				continue

			var op_a: Vector2 = a + dir * open_s0
			var op_b: Vector2 = a + dir * open_s1

			# Base curb below deck 0
			_emit_wall_quad(
				bufs[SURF_LIMESTONE],
				op_a,
				op_b,
				base_y,
				rail_h,
				n_out,
				_vc(0.58, 0.38, _SUB_LIMESTONE),
				_vc(0.84, 0.20, _SUB_LIMESTONE),
				open_s0
			)

			# Perimeter structural columns every ~7.5m
			if open_len >= 6.0:
				var col_spans: int = maxi(1, int(roundf(open_len / 7.5)))
				for ci: int in range(1, col_spans):
					var cs: float = open_s0 + (float(ci) / float(col_spans)) * open_len
					var cp2: Vector2 = a + dir * cs
					_emit_oriented_box(
						bufs[SURF_LIMESTONE],
						Vector3(cp2.x, 0.5 * eave_y, cp2.y) - n_out * 0.18,
						d3,
						Vector3.UP,
						n_out,
						0.62,
						eave_y,
						0.48,
						_vc(0.62, 0.32, _SUB_LIMESTONE),
						_vc(0.90, 0.14, _SUB_LIMESTONE),
						15
					)

			# Per-level horizontal precast spandrel guardrails + deeply recessed 0.60m dark shadow bands
			for lv: int in range(eff_levels):
				var dy0: float = float(lv) * deck_h
				var rail_top: float = minf(eave_y, dy0 + rail_h)
				var open_top: float = minf(eave_y - 0.55, float(lv + 1) * deck_h)
				if lv > 0 and rail_top > dy0 + 0.05:
					_emit_wall_quad(
						bufs[SURF_LIMESTONE],
						op_a,
						op_b,
						dy0,
						rail_top,
						n_out,
						_vc(0.70, 0.24, _SUB_LIMESTONE),
						_vc(0.90, 0.14, _SUB_LIMESTONE),
						open_s0
					)
				if open_top > rail_top + 0.08:
					# Deeply recessed 0.60m dark shadow band + reveal soffits
					_emit_recessed_shadow_band(
						bufs[SURF_SLATE_METAL],
						bufs[SURF_LIMESTONE],
						op_a,
						op_b,
						dir,
						n_out,
						rail_top,
						open_top,
						recess_shadow
					)

			# Top deck parapet band
			_emit_wall_quad(
				bufs[SURF_LIMESTONE],
				op_a,
				op_b,
				maxf(0.0, eave_y - 0.60),
				eave_y,
				n_out,
				_vc(0.76, 0.20, _SUB_LIMESTONE),
				_vc(0.94, 0.10, _SUB_LIMESTONE),
				open_s0
			)


static func _emit_recessed_shadow_band(
	back_buf: _SurfBuf,
	rev_buf: _SurfBuf,
	p0: Vector2,
	p1: Vector2,
	dir: Vector2,
	n_out: Vector3,
	y0: float,
	y1: float,
	depth_m: float
) -> void:
	var w: float = p0.distance_to(p1)
	var h: float = y1 - y0
	if w <= 0.04 or h <= 0.04:
		return
	var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)
	var sh: Vector3 = -n_out * depth_m
	var o00: Vector3 = Vector3(p0.x, y0, p0.y)
	var o10: Vector3 = Vector3(p1.x, y0, p1.y)
	var o11: Vector3 = Vector3(p1.x, y1, p1.y)
	var o01: Vector3 = Vector3(p0.x, y1, p0.y)
	var i00: Vector3 = o00 + sh
	var i10: Vector3 = o10 + sh
	var i11: Vector3 = o11 + sh
	var i01: Vector3 = o01 + sh

	var c_dark: Color = _vc(0.32, 0.42, _SUB_SLATE_METAL)
	_emit_quad_safe(back_buf, i00, Vector2(0.0, 0.0), c_dark, i10, Vector2(w, 0.0), c_dark, i11, Vector2(w, h), c_dark, i01, Vector2(0.0, h), c_dark, n_out)

	var c_rev: Color = _vc(0.54, 0.28, _SUB_LIMESTONE)
	_emit_quad_safe(rev_buf, o00, Vector2(0.0, 0.0), c_rev, o10, Vector2(w, 0.0), c_rev, i10, Vector2(w, depth_m), c_rev, i00, Vector2(0.0, depth_m), c_rev, Vector3.UP)
	_emit_quad_safe(rev_buf, i01, Vector2(0.0, 0.0), c_rev, i11, Vector2(w, 0.0), c_rev, o11, Vector2(w, depth_m), c_rev, o01, Vector2(0.0, depth_m), c_rev, Vector3.DOWN)
	_emit_quad_safe(rev_buf, o00, Vector2(0.0, 0.0), c_rev, i00, Vector2(depth_m, 0.0), c_rev, i01, Vector2(depth_m, h), c_rev, o01, Vector2(0.0, h), c_rev, d3)
	_emit_quad_safe(rev_buf, i10, Vector2(0.0, 0.0), c_rev, o10, Vector2(depth_m, 0.0), c_rev, o11, Vector2(depth_m, h), c_rev, i11, Vector2(0.0, h), c_rev, -d3)


## Hollow Flagship Walkable Building Extruder (BHEE, MSEE, KNOY, WALC, LWSN, HOVD, ELLT, PMU).
static func _extrude_flagship_hollow_walls_and_shell(
	spec: Dictionary,
	b_idx: int,
	eave_y: float,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool
) -> void:
	var outer_ring: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var hole_rings: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var height_m: float = float(spec["height_m"])
	var levels: int = int(spec["levels"])
	var material_hint: String = spec["material_hint"] as String
	var roof_shape: String = spec["roof_shape"] as String
	var portals: Array[Dictionary] = spec["portals"] as Array[Dictionary]

	var is_curtain: bool = (material_hint == "brick_glass_curtain")
	var is_limestone_dom: bool = (material_hint == "limestone_brick" or material_hint == "precast_concrete_brick")
	# ID_OVERRIDES masonry styles (academic_brick / collegiate_gothic / explicit win_wf) -> punched brick windows
	var punch_wf: float = 0.0
	var fl_ov: Variant = ID_OVERRIDES.get(_to_str(spec.get("id", ""), ""))
	if fl_ov is Dictionary:
		var fl_d: Dictionary = fl_ov as Dictionary
		var fl_st: String = _to_str(fl_d.get("style", ""), "")
		if (fl_d.has("win_wf") or fl_st == "academic_brick" or fl_st == "collegiate_gothic") and float(fl_d.get("curtain_frac", 0.0)) < 0.5:
			punch_wf = float(fl_d.get("win_wf", 0.45))
			is_curtain = false
	var primary_slot: int = SURF_LIMESTONE if is_limestone_dom else SURF_BRICK
	var primary_sub: float = _SUB_LIMESTONE if is_limestone_dom else _SUB_BRICK

	var portal_h: float = _PORTAL_DEFAULT_H
	var wall_t: float = _PORTAL_DEFAULT_DEPTH
	var ceil_y: float = minf(_FLAGSHIP_CEIL_Y, maxf(portal_h + 0.45, eave_y - 0.20))
	var cornice_h: float = clampf(eave_y * 0.045, 0.28, 0.54)
	var cornice_bot_y: float = maxf(portal_h + 0.35, eave_y - cornice_h)

	# 1. Walkable interior limestone floor at y = 0.02m (+Y normal) & lobby ceiling soffit at y = 4.80m (-Y normal)
	_emit_polygon_cap(
		bufs[SURF_LIMESTONE],
		outer_ring,
		hole_rings,
		_FLAGSHIP_FLOOR_Y,
		true,
		_vc(0.88, 0.08, _SUB_LIMESTONE),
		0.35
	)
	_emit_polygon_cap(
		bufs[SURF_LIMESTONE],
		outer_ring,
		hole_rings,
		ceil_y,
		false,
		_vc(0.76, 0.10, _SUB_LIMESTONE),
		0.35
	)
	if include_colliders:
		_emit_col_polygon_cap(col_faces, outer_ring, hole_rings, _FLAGSHIP_FLOOR_Y, true)

	# 2. Group outer-ring portals by edge_index and sort by s_center ASC
	var portals_by_edge: Dictionary = {}
	for p_idx: int in range(portals.size()):
		var p: Dictionary = portals[p_idx]
		var r_i: int = _to_int(p.get("ring_index", -1), -1)
		if r_i > 0:
			continue
		var e_i: int = _to_int(p.get("edge_index", -1), -1)
		if e_i < 0:
			continue
		var p_copy: Dictionary = p.duplicate(false)
		p_copy["_global_portal_idx"] = p_idx
		if not portals_by_edge.has(e_i):
			var new_arr: Array[Dictionary] = [p_copy]
			portals_by_edge[e_i] = new_arr
		else:
			var ex_arr: Array[Dictionary] = portals_by_edge[e_i] as Array[Dictionary]
			ex_arr.append(p_copy)

	for edge_key_var: Variant in portals_by_edge.keys():
		var plist: Array[Dictionary] = portals_by_edge[edge_key_var] as Array[Dictionary]
		if plist.size() > 1:
			plist.sort_custom(_compare_portal_s_center)

	var portal_corridors: Array[Dictionary] = _build_portal_corridors(portals)
	var upper_levels: int = maxi(1, levels - 1)
	var nv: int = outer_ring.size()

	for e_i: int in range(nv):
		var a: Vector2 = outer_ring[e_i]
		var b: Vector2 = outer_ring[(e_i + 1) % nv]
		var ab: Vector2 = b - a
		var e_len: float = ab.length()
		if e_len <= 0.02:
			continue
		var dir: Vector2 = ab / e_len
		var n2: Vector2 = Vector2(dir.y, -dir.x)
		var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
		var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)

		# Build clean sorted portal intervals on this edge
		var edge_p_list: Array[Dictionary] = []
		if portals_by_edge.has(e_i):
			edge_p_list = portals_by_edge[e_i] as Array[Dictionary]

		var pier_spans: Array[Vector2] = []
		var cursor_s: float = 0.0
		for p_dict: Dictionary in edge_p_list:
			var s_st: float = clampf(_to_float(p_dict.get("s_start", 0.0), 0.0), 0.0, e_len)
			var s_en: float = clampf(_to_float(p_dict.get("s_end", 0.0), 0.0), s_st, e_len)
			if s_st > cursor_s + 0.02:
				pier_spans.append(Vector2(cursor_s, s_st))
			cursor_s = maxf(cursor_s, s_en)

			# Emit 0.45m-deep Indiana limestone portal doorway frame, threshold, pilasters & 1.30m canopy
			_emit_flagship_portal_opening(
				bufs,
				col_faces,
				include_colliders,
				a,
				dir,
				n2,
				n_out,
				d3,
				s_st,
				s_en,
				portal_h,
				wall_t
			)

		if e_len > cursor_s + 0.02:
			pier_spans.append(Vector2(cursor_s, e_len))

		# Emit ground-floor solid pier intervals [a_s, b_s] (with transparent 1F lobby glass when >= 2.50m)
		for sp: Vector2 in pier_spans:
			_emit_flagship_ground_pier_interval(
				bufs,
				col_faces,
				include_colliders,
				a,
				dir,
				n2,
				n_out,
				d3,
				sp.x,
				sp.y,
				portal_h,
				wall_t,
				primary_slot,
				primary_sub,
				portal_corridors
			)

		# Upper interior lobby wall lining (y = portal_h .. ceil_y) facing -N_out into hollow interior
		if ceil_y > portal_h + 0.02:
			var in_a: Vector2 = a - n2 * wall_t
			var in_b: Vector2 = b - n2 * wall_t
			_emit_wall_quad(
				bufs[SURF_LIMESTONE],
				in_b,
				in_a,
				portal_h,
				ceil_y,
				-n_out,
				_vc(0.72, 0.14, _SUB_LIMESTONE),
				_vc(0.84, 0.10, _SUB_LIMESTONE),
				0.0
			)

		# Limestone belt course right above ground-floor portal tier (y = 3.20 .. 3.44m)
		var belt_top: float = minf(cornice_bot_y, portal_h + 0.24)
		if belt_top > portal_h + 0.02:
			_emit_wall_quad(
				bufs[SURF_LIMESTONE],
				a,
				b,
				portal_h,
				belt_top,
				n_out,
				_vc(0.76, 0.20, _SUB_LIMESTONE),
				_vc(0.90, 0.12, _SUB_LIMESTONE),
				0.0
			)

		# Upper exterior stories (y = belt_top .. cornice_bot_y)
		if cornice_bot_y > belt_top + 0.10:
			_emit_facade_body_on_span(
				bufs,
				a,
				dir,
				n2,
				n_out,
				d3,
				0.0,
				e_len,
				belt_top,
				cornice_bot_y,
				upper_levels,
				primary_slot,
				primary_sub,
				is_curtain,
				false,
				false,
				b_idx,
				e_i,
				punch_wf
			)

		# Top cornice band (cornice_bot_y .. eave_y)
		var corn_slot: int = SURF_SLATE_METAL if is_curtain else SURF_LIMESTONE
		var corn_sub: float = _SUB_SLATE_METAL if is_curtain else _SUB_LIMESTONE
		_emit_wall_quad(
			bufs[corn_slot],
			a,
			b,
			cornice_bot_y,
			eave_y,
			n_out,
			_vc(0.78, 0.18, corn_sub),
			_vc(0.95, 0.08, corn_sub),
			0.0
		)
		if e_len >= 1.20:
			var c_mid: Vector3 = Vector3(0.5 * (a.x + b.x), 0.5 * (cornice_bot_y + eave_y), 0.5 * (a.y + b.y)) + n_out * 0.08
			_emit_oriented_box(
				bufs[corn_slot],
				c_mid,
				d3,
				Vector3.UP,
				n_out,
				e_len + 0.12,
				eave_y - cornice_bot_y,
				0.16,
				_vc(0.76, 0.20, corn_sub),
				_vc(0.96, 0.08, corn_sub),
				61
			)

		# Upper perimeter collider wall (strictly >= portal_h = 3.20m)
		if include_colliders:
			var upper_col_top: float = height_m if roof_shape == "flat_parapet" else eave_y
			_emit_col_wall_quad(col_faces, a, b, portal_h, upper_col_top, n_out)

	# Courtyard hole rings on flagships (if any synthetic flagship has holes)
	for hr: PackedVector2Array in hole_rings:
		var hnv: int = hr.size()
		for hi: int in range(hnv):
			var ha: Vector2 = hr[hi]
			var hb: Vector2 = hr[(hi + 1) % hnv]
			var hab: Vector2 = hb - ha
			var hlen: float = hab.length()
			if hlen <= 0.02:
				continue
			var hdir: Vector2 = hab / hlen
			var hn2: Vector2 = Vector2(hdir.y, -hdir.x)
			var hnout: Vector3 = Vector3(hn2.x, 0.0, hn2.y)
			var hd3: Vector3 = Vector3(hdir.x, 0.0, hdir.y)
			_emit_wall_quad(bufs[SURF_LIMESTONE], ha, hb, _FOUNDATION_Y, 1.05, hnout, _vc(0.58, 0.38, _SUB_LIMESTONE), _vc(0.84, 0.20, _SUB_LIMESTONE))
			_emit_facade_body_on_span(bufs, ha, hdir, hn2, hnout, hd3, 0.0, hlen, 1.05, eave_y, levels, primary_slot, primary_sub, is_curtain, false, false, b_idx, hi + 100, punch_wf)
			var hin_a: Vector2 = ha - hn2 * wall_t
			var hin_b: Vector2 = hb - hn2 * wall_t
			_emit_wall_quad(bufs[SURF_LIMESTONE], hin_b, hin_a, _FLAGSHIP_FLOOR_Y, ceil_y, -hnout, _vc(0.70, 0.16, _SUB_LIMESTONE), _vc(0.84, 0.10, _SUB_LIMESTONE))
			if include_colliders:
				_emit_col_wall_quad(col_faces, ha, hb, _FOUNDATION_Y, eave_y, hnout)


static func _emit_flagship_portal_opening(
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool,
	edge_a: Vector2,
	dir: Vector2,
	n2: Vector2,
	n_out: Vector3,
	d3: Vector3,
	s_start: float,
	s_end: float,
	portal_h: float,
	wall_t: float
) -> void:
	var pw: float = s_end - s_start
	if pw <= 0.20:
		return
	var p0: Vector2 = edge_a + dir * s_start
	var p1: Vector2 = edge_a + dir * s_end
	var p0_in: Vector2 = p0 - n2 * wall_t
	var p1_in: Vector2 = p1 - n2 * wall_t

	var c_st_lo: Color = _vc(0.68, 0.26, _SUB_LIMESTONE)
	var c_st_hi: Color = _vc(0.92, 0.10, _SUB_LIMESTONE)

	# 1. 0.45m-deep Indiana limestone left jamb (+d3), right jamb (-d3), and -Y lintel soffit at y = 3.20m
	_emit_wall_quad(bufs[SURF_LIMESTONE], p0, p0_in, _FLAGSHIP_FLOOR_Y, portal_h, d3, c_st_lo, c_st_hi, 0.0)
	_emit_wall_quad(bufs[SURF_LIMESTONE], p1_in, p1, _FLAGSHIP_FLOOR_Y, portal_h, -d3, c_st_lo, c_st_hi, 0.0)
	_emit_quad_safe(
		bufs[SURF_LIMESTONE],
		Vector3(p0_in.x, portal_h, p0_in.y), Vector2(0.0, 0.0), c_st_hi,
		Vector3(p1_in.x, portal_h, p1_in.y), Vector2(pw, 0.0), c_st_hi,
		Vector3(p1.x, portal_h, p1.y), Vector2(pw, wall_t), c_st_hi,
		Vector3(p0.x, portal_h, p0.y), Vector2(0.0, wall_t), c_st_hi,
		Vector3.DOWN
	)

	# Matching Jolt doorway reveal colliders (left jamb, right jamb, lintel soffit at y = 3.20m)
	if include_colliders:
		_emit_col_wall_quad(col_faces, p0, p0_in, _FLAGSHIP_FLOOR_Y, portal_h, d3)
		_emit_col_wall_quad(col_faces, p1_in, p1, _FLAGSHIP_FLOOR_Y, portal_h, -d3)
		_emit_col_quad(
			col_faces,
			Vector3(p0_in.x, portal_h, p0_in.y),
			Vector3(p1_in.x, portal_h, p1_in.y),
			Vector3(p1.x, portal_h, p1.y),
			Vector3(p0.x, portal_h, p0.y),
			Vector3.DOWN
		)

	# 2. Limestone threshold slab (y = -0.30 .. 0.02m)
	var mid_2d: Vector2 = 0.5 * (p0 + p1)
	var thresh_center: Vector3 = Vector3(mid_2d.x, 0.5 * (_FOUNDATION_Y + _FLAGSHIP_FLOOR_Y), mid_2d.y) - n_out * (0.5 * wall_t - 0.06)
	_emit_oriented_box(
		bufs[SURF_LIMESTONE],
		thresh_center,
		d3,
		Vector3.UP,
		n_out,
		pw + 0.36,
		_FLAGSHIP_FLOOR_Y - _FOUNDATION_Y,
		wall_t + 0.16,
		_vc(0.62, 0.34, _SUB_LIMESTONE),
		_vc(0.90, 0.10, _SUB_LIMESTONE),
		31
	)

	# 3. Exterior limestone surround pilasters + carved lintel entablature
	var pil_w: float = 0.24
	_emit_oriented_box(
		bufs[SURF_LIMESTONE],
		Vector3(p0.x, 0.5 * (portal_h + 0.24), p0.y) - d3 * (0.5 * pil_w + 0.01) + n_out * 0.06,
		d3,
		Vector3.UP,
		n_out,
		pil_w,
		portal_h + 0.24,
		0.12,
		c_st_lo,
		c_st_hi,
		61
	)
	_emit_oriented_box(
		bufs[SURF_LIMESTONE],
		Vector3(p1.x, 0.5 * (portal_h + 0.24), p1.y) + d3 * (0.5 * pil_w + 0.01) + n_out * 0.06,
		d3,
		Vector3.UP,
		n_out,
		pil_w,
		portal_h + 0.24,
		0.12,
		c_st_lo,
		c_st_hi,
		61
	)
	_emit_oriented_box(
		bufs[SURF_LIMESTONE],
		Vector3(mid_2d.x, portal_h + 0.14, mid_2d.y) + n_out * 0.08,
		d3,
		Vector3.UP,
		n_out,
		pw + 2.0 * pil_w + 0.08,
		0.24,
		0.16,
		c_st_lo,
		c_st_hi,
		61
	)

	# 4. Overhead cantilevered entrance canopy (y = 3.42 .. 3.62m, projecting 1.30m outward)
	var canopy_proj: float = 1.30
	var canopy_center: Vector3 = Vector3(mid_2d.x, 3.52, mid_2d.y) + n_out * (0.5 * canopy_proj)
	_emit_oriented_box(
		bufs[SURF_SLATE_METAL],
		canopy_center,
		d3,
		Vector3.UP,
		n_out,
		pw + 0.56,
		0.20,
		canopy_proj,
		_vc(0.54, 0.28, _SUB_SLATE_METAL),
		_vc(0.88, 0.10, _SUB_SLATE_METAL),
		61
	)
	# Limestone canopy fascia trim band
	_emit_oriented_box(
		bufs[SURF_LIMESTONE],
		Vector3(mid_2d.x, 3.56, mid_2d.y) + n_out * (canopy_proj + 0.02),
		d3,
		Vector3.UP,
		n_out,
		pw + 0.62,
		0.10,
		0.05,
		c_st_lo,
		c_st_hi,
		61
	)


static func _emit_flagship_ground_pier_interval(
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool,
	edge_a: Vector2,
	dir: Vector2,
	n2: Vector2,
	n_out: Vector3,
	d3: Vector3,
	a_s: float,
	b_s: float,
	portal_h: float,
	wall_t: float,
	primary_slot: int,
	primary_sub: float,
	portal_corridors: Array[Dictionary]
) -> void:
	var span: float = b_s - a_s
	if span <= 0.02:
		return

	var pa: Vector2 = edge_a + dir * a_s
	var pb: Vector2 = edge_a + dir * b_s

	# Clip ground-floor collider & inner wall segments against all portal 2D corridors!
	var safe_outer_segs: Array[Vector2] = _clip_segment_outside_portal_corridors(pa, pb, portal_corridors, -1, 0.02)
	var pa_in_raw: Vector2 = pa - n2 * wall_t
	var pb_in_raw: Vector2 = pb - n2 * wall_t
	var safe_inner_segs: Array[Vector2] = _clip_segment_outside_portal_corridors(pa_in_raw, pb_in_raw, portal_corridors, -1, 0.05)

	if include_colliders:
		for si: int in range(0, safe_outer_segs.size() - 1, 2):
			_emit_col_wall_quad(col_faces, safe_outer_segs[si], safe_outer_segs[si + 1], _FOUNDATION_Y, portal_h, n_out)
		for si2: int in range(0, safe_inner_segs.size() - 1, 2):
			_emit_col_wall_quad(col_faces, safe_inner_segs[si2 + 1], safe_inner_segs[si2], _FLAGSHIP_FLOOR_Y, portal_h, -n_out)

	var c_st_lo: Color = _vc(0.56, 0.40, _SUB_LIMESTONE)
	var c_st_hi: Color = _vc(0.84, 0.18, _SUB_LIMESTONE)
	var c_pr_lo: Color = _vc(0.66, 0.30, primary_sub)
	var c_pr_hi: Color = _vc(0.90, 0.14, primary_sub)

	if span < 2.50:
		# Solid masonry pier (< 2.50m)
		_emit_wall_quad(bufs[SURF_LIMESTONE], pa, pb, _FOUNDATION_Y, 0.85, n_out, c_st_lo, c_st_hi, a_s)
		_emit_wall_quad(bufs[primary_slot], pa, pb, 0.85, portal_h, n_out, c_pr_lo, c_pr_hi, a_s)
		for si3: int in range(0, safe_inner_segs.size() - 1, 2):
			_emit_wall_quad(bufs[SURF_LIMESTONE], safe_inner_segs[si3 + 1], safe_inner_segs[si3], _FLAGSHIP_FLOOR_Y, portal_h, -n_out, c_st_lo, c_st_hi)
		return

	# Solid pier interval >= 2.50m: emit transparent 1F lobby glass (y = 0.85 .. 3.00m, SURF_LOBBY_GLASS)
	# with open through-wall reveal so players see straight into the hollow flagship interior!
	var end_pier: float = clampf(span * 0.10, 0.40, 0.85)
	var g_start: float = a_s + end_pier
	var g_end: float = b_s - end_pier
	var g_total: float = g_end - g_start
	if g_total < 1.20:
		end_pier = 0.35 * (span - 1.20)
		g_start = a_s + end_pier
		g_end = b_s - end_pier
		g_total = g_end - g_start

	var glass_y0: float = 0.85
	var glass_y1: float = 3.00

	# Continuous limestone plinth below y = 0.85m (outer + inner) & header spandrel 3.00 .. 3.20m
	_emit_wall_quad(bufs[SURF_LIMESTONE], pa, pb, _FOUNDATION_Y, glass_y0, n_out, c_st_lo, c_st_hi, a_s)
	_emit_wall_quad(bufs[primary_slot], pa, pb, glass_y1, portal_h, n_out, c_pr_lo, c_pr_hi, a_s)
	for si4: int in range(0, safe_inner_segs.size() - 1, 2):
		_emit_wall_quad(bufs[SURF_LIMESTONE], safe_inner_segs[si4 + 1], safe_inner_segs[si4], _FLAGSHIP_FLOOR_Y, glass_y0, -n_out, c_st_lo, c_st_hi)
		_emit_wall_quad(bufs[SURF_LIMESTONE], safe_inner_segs[si4 + 1], safe_inner_segs[si4], glass_y1, portal_h, -n_out, c_st_lo, c_st_hi)

	# Flanking solid end piers [a_s, g_start] and [g_end, b_s] across y = 0.85 .. 3.00m
	var pg0: Vector2 = edge_a + dir * g_start
	var pg1: Vector2 = edge_a + dir * g_end
	_emit_wall_quad(bufs[primary_slot], pa, pg0, glass_y0, glass_y1, n_out, c_pr_lo, c_pr_hi, a_s)
	_emit_wall_quad(bufs[primary_slot], pg1, pb, glass_y0, glass_y1, n_out, c_pr_lo, c_pr_hi, g_end)

	var left_in_segs: Array[Vector2] = _clip_segment_outside_portal_corridors(pa - n2 * wall_t, pg0 - n2 * wall_t, portal_corridors, -1, 0.05)
	for sl_i: int in range(0, left_in_segs.size() - 1, 2):
		_emit_wall_quad(bufs[SURF_LIMESTONE], left_in_segs[sl_i + 1], left_in_segs[sl_i], glass_y0, glass_y1, -n_out, c_st_lo, c_st_hi)

	var right_in_segs: Array[Vector2] = _clip_segment_outside_portal_corridors(pg1 - n2 * wall_t, pb - n2 * wall_t, portal_corridors, -1, 0.05)
	for sr_i: int in range(0, right_in_segs.size() - 1, 2):
		_emit_wall_quad(bufs[SURF_LIMESTONE], right_in_segs[sr_i + 1], right_in_segs[sr_i], glass_y0, glass_y1, -n_out, c_st_lo, c_st_hi)

	# Subdivide wide 1F lobby glass runs into <= 3.30m bays separated by 0.18m dark-metal mullions
	var bay_cnt: int = maxi(1, int(ceilf(g_total / 3.30)))
	var mull_w: float = 0.18 if bay_cnt > 1 else 0.0
	var bay_w: float = (g_total - float(bay_cnt - 1) * mull_w) / float(bay_cnt)
	var lobby_col: Color = _vc(0.95, 0.02, _SUB_LOBBY_GLASS)

	for bi: int in range(bay_cnt):
		var bs0: float = g_start + float(bi) * (bay_w + mull_w)
		var bs1: float = bs0 + bay_w
		var bp0: Vector2 = edge_a + dir * bs0
		var bp1: Vector2 = edge_a + dir * bs1
		var bp0_in: Vector2 = bp0 - n2 * wall_t
		var bp1_in: Vector2 = bp1 - n2 * wall_t

		# Recessed 0.14m transparent 1F lobby glass pane (CULL_DISABLED material, CW +N_out normal)
		var gl_p0: Vector2 = bp0 - n2 * _WINDOW_RECESS_M
		var gl_p1: Vector2 = bp1 - n2 * _WINDOW_RECESS_M
		_emit_wall_quad(bufs[SURF_LOBBY_GLASS], gl_p0, gl_p1, glass_y0, glass_y1, n_out, lobby_col, lobby_col, 0.0)

		# Full 0.45m through-wall limestone window reveal (sill +Y, lintel -Y, jambs +-d3)
		_emit_quad_safe(
			bufs[SURF_LIMESTONE],
			Vector3(bp0.x, glass_y0, bp0.y), Vector2(0.0, 0.0), c_st_hi,
			Vector3(bp1.x, glass_y0, bp1.y), Vector2(bay_w, 0.0), c_st_hi,
			Vector3(bp1_in.x, glass_y0, bp1_in.y), Vector2(bay_w, wall_t), c_st_hi,
			Vector3(bp0_in.x, glass_y0, bp0_in.y), Vector2(0.0, wall_t), c_st_hi,
			Vector3.UP
		)
		_emit_quad_safe(
			bufs[SURF_LIMESTONE],
			Vector3(bp0_in.x, glass_y1, bp0_in.y), Vector2(0.0, 0.0), c_st_hi,
			Vector3(bp1_in.x, glass_y1, bp1_in.y), Vector2(bay_w, 0.0), c_st_hi,
			Vector3(bp1.x, glass_y1, bp1.y), Vector2(bay_w, wall_t), c_st_hi,
			Vector3(bp0.x, glass_y1, bp0.y), Vector2(0.0, wall_t), c_st_hi,
			Vector3.DOWN
		)
		_emit_wall_quad(bufs[SURF_LIMESTONE], bp0, bp0_in, glass_y0, glass_y1, d3, c_st_lo, c_st_hi, 0.0)
		_emit_wall_quad(bufs[SURF_LIMESTONE], bp1_in, bp1, glass_y0, glass_y1, -d3, c_st_lo, c_st_hi, 0.0)

		if bi < bay_cnt - 1 and mull_w > 0.01:
			var m_mid2: Vector2 = edge_a + dir * (bs1 + 0.5 * mull_w)
			_emit_oriented_box(
				bufs[SURF_SLATE_METAL],
				Vector3(m_mid2.x, 0.5 * (glass_y0 + glass_y1), m_mid2.y) - n_out * (0.5 * wall_t),
				d3,
				Vector3.UP,
				n_out,
				mull_w,
				glass_y1 - glass_y0,
				wall_t,
				_vc(0.56, 0.26, _SUB_SLATE_METAL),
				_vc(0.84, 0.12, _SUB_SLATE_METAL),
				15
			)


# ==============================================================================
# 6. Roof Shape Builders (flat_parapet, flat, gabled_slate, gabled, barrel)
# ==============================================================================

static func _build_roof_for_shape(
	roof_shape: String,
	short_code: String,
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	center_xz: Vector2,
	aabb_xz: Rect2,
	area_m2: float,
	eave_y: float,
	height_m: float,
	axes_info: Dictionary,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	root: Node3D,
	include_colliders: bool
) -> void:
	match roof_shape:
		"flat":
			_build_flat_overhang_roof(outer_ring, hole_rings, eave_y, height_m, bufs, col_faces, include_colliders)
		"gabled_slate", "gabled":
			_build_multi_wing_gabled_roof(
				roof_shape == "gabled_slate",
				short_code,
				outer_ring,
				hole_rings,
				center_xz,
				aabb_xz,
				area_m2,
				eave_y,
				height_m,
				bufs,
				col_faces,
				root,
				include_colliders
			)
		"barrel":
			_build_barrel_vault_roof(
				outer_ring,
				hole_rings,
				eave_y,
				height_m,
				axes_info,
				bufs,
				col_faces,
				include_colliders
			)
		_:
			_build_flat_parapet_roof(outer_ring, hole_rings, height_m, bufs, col_faces, include_colliders)


static func _build_flat_parapet_roof(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	height_m: float,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool
) -> void:
	var parapet_h: float = 0.65 if height_m >= 6.0 else 0.30
	var y_roof: float = maxf(1.20, height_m - parapet_h)
	var parapet_t: float = 0.38

	var inset_islands: Array[Dictionary] = _deflate_polygon_with_holes(outer_ring, hole_rings, parapet_t, 0.40)
	if inset_islands.is_empty():
		_emit_polygon_cap(bufs[SURF_SLATE_METAL], outer_ring, hole_rings, y_roof, true, _vc(0.84, 0.24, _SUB_SLATE_METAL), 0.22)
	else:
		for isl: Dictionary in inset_islands:
			var in_outer: PackedVector2Array = isl["outer"] as PackedVector2Array
			var in_holes: Array[PackedVector2Array] = isl["holes"] as Array[PackedVector2Array]
			# Flat roof deck (+Y normal) at y_roof
			_emit_polygon_cap(bufs[SURF_SLATE_METAL], in_outer, in_holes, y_roof, true, _vc(0.82, 0.26, _SUB_SLATE_METAL), 0.22)

			# Inner parapet wall faces facing INWARD toward the roof deck
			var inner_rings: Array[PackedVector2Array] = [in_outer]
			for ih: PackedVector2Array in in_holes:
				inner_rings.append(ih)
			for ir: PackedVector2Array in inner_rings:
				var inv: int = ir.size()
				for k: int in range(inv):
					var p0: Vector2 = ir[k]
					var p1: Vector2 = ir[(k + 1) % inv]
					var dp: Vector2 = p1 - p0
					var plen: float = dp.length()
					if plen <= 0.02:
						continue
					var dir_p: Vector2 = dp / plen
					# Normal pointing INTO the roof deck interior is (-dir.y, 0, +dir.x)
					var n_in: Vector3 = Vector3(-dir_p.y, 0.0, dir_p.x)
					_emit_wall_quad(
						bufs[SURF_BRICK],
						p1,
						p0,
						y_roof,
						height_m - 0.10,
						n_in,
						_vc(0.64, 0.34, _SUB_BRICK),
						_vc(0.88, 0.16, _SUB_BRICK)
					)

	# Continuous Indiana limestone parapet coping cap (+Y normal at y = height_m)
	var all_perim: Array[PackedVector2Array] = [outer_ring]
	for hr: PackedVector2Array in hole_rings:
		all_perim.append(hr)

	var c_cope_lo: Color = _vc(0.76, 0.22, _SUB_LIMESTONE)
	var c_cope_hi: Color = _vc(0.96, 0.08, _SUB_LIMESTONE)
	for pr: PackedVector2Array in all_perim:
		var pnv: int = pr.size()
		for pi: int in range(pnv):
			var a: Vector2 = pr[pi]
			var b: Vector2 = pr[(pi + 1) % pnv]
			var ab: Vector2 = b - a
			var el: float = ab.length()
			if el <= 0.02:
				continue
			var dir: Vector2 = ab / el
			var n2: Vector2 = Vector2(dir.y, -dir.x)
			var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
			var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)
			var cope_mid2: Vector2 = 0.5 * (a + b) - n2 * 0.17
			_emit_oriented_box(
				bufs[SURF_LIMESTONE],
				Vector3(cope_mid2.x, height_m - 0.055, cope_mid2.y),
				d3,
				Vector3.UP,
				n_out,
				el + 0.44,
				0.11,
				0.46,
				c_cope_lo,
				c_cope_hi,
				63
			)

	if include_colliders:
		_emit_col_polygon_cap(col_faces, outer_ring, hole_rings, y_roof, true)


static func _build_flat_overhang_roof(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	eave_y: float,
	height_m: float,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool
) -> void:
	var fascia_h: float = maxf(0.16, height_m - eave_y)
	var overhang: float = 0.22

	_emit_polygon_cap(bufs[SURF_SLATE_METAL], outer_ring, hole_rings, height_m, true, _vc(0.88, 0.20, _SUB_SLATE_METAL), 0.24)

	var all_rings: Array[PackedVector2Array] = [outer_ring]
	for hr: PackedVector2Array in hole_rings:
		all_rings.append(hr)

	for r: PackedVector2Array in all_rings:
		var nv: int = r.size()
		for i: int in range(nv):
			var a: Vector2 = r[i]
			var b: Vector2 = r[(i + 1) % nv]
			var ab: Vector2 = b - a
			var el: float = ab.length()
			if el <= 0.02:
				continue
			var dir: Vector2 = ab / el
			var n2: Vector2 = Vector2(dir.y, -dir.x)
			var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
			var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)
			var mid2: Vector2 = 0.5 * (a + b) + n2 * (0.5 * overhang)
			_emit_oriented_box(
				bufs[SURF_SLATE_METAL],
				Vector3(mid2.x, eave_y + 0.5 * fascia_h, mid2.y),
				d3,
				Vector3.UP,
				n_out,
				el + 2.0 * overhang,
				fascia_h,
				overhang + 0.06,
				_vc(0.66, 0.24, _SUB_SLATE_METAL),
				_vc(0.90, 0.14, _SUB_SLATE_METAL),
				61
			)

	if include_colliders:
		_emit_col_polygon_cap(col_faces, outer_ring, hole_rings, height_m, true)


## Concave- & Courtyard-Safe Multi-Wing Hip/Gable Roof ("gabled_slate" & "gabled") + PMU Spire Roost.
static func _build_multi_wing_gabled_roof(
	is_collegiate_slate: bool,
	short_code: String,
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	center_xz: Vector2,
	aabb_xz: Rect2,
	area_m2: float,
	eave_y: float,
	height_m: float,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	root: Node3D,
	include_colliders: bool,
	max_half_w: float = 0.0
) -> void:
	# 1. Projecting limestone/slate eaves cornice around outer_ring and hole_rings at eave_y
	var eave_slot: int = SURF_LIMESTONE if is_collegiate_slate else SURF_SLATE_METAL
	var eave_sub: float = _SUB_LIMESTONE if is_collegiate_slate else _SUB_SLATE_METAL
	var all_eave_rings: Array[PackedVector2Array] = [outer_ring]
	for hr: PackedVector2Array in hole_rings:
		all_eave_rings.append(hr)

	var total_perim: float = 0.0
	for er: PackedVector2Array in all_eave_rings:
		var env: int = er.size()
		for ei: int in range(env):
			var ea: Vector2 = er[ei]
			var eb: Vector2 = er[(ei + 1) % env]
			var el: float = ea.distance_to(eb)
			total_perim += el
			if el > 0.04:
				var edir: Vector2 = (eb - ea) / el
				var en2: Vector2 = Vector2(edir.y, -edir.x)
				var enout: Vector3 = Vector3(en2.x, 0.0, en2.y)
				var ed3: Vector3 = Vector3(edir.x, 0.0, edir.y)
				var emid: Vector2 = 0.5 * (ea + eb) + en2 * 0.11
				_emit_oriented_box(
					bufs[eave_slot],
					Vector3(emid.x, eave_y - 0.09, emid.y),
					ed3,
					Vector3.UP,
					enout,
					el + 0.30,
					0.22,
					0.26,
					_vc(0.68, 0.24, eave_sub),
					_vc(0.92, 0.10, eave_sub),
					61
				)

	# 2. Compute wing half-width & medial ridge polygon(s) R_ridge via miter offset + hole clipping
	var min_span: float = maxf(2.0, minf(aabb_xz.size.x, aabb_xz.size.y))
	var hydraulic_hw: float = 1.45 * maxf(10.0, area_m2) / maxf(4.0, total_perim)
	var wing_half_w: float = clampf(minf(hydraulic_hw, 0.46 * min_span), 2.0, 11.5)
	if max_half_w > 0.0:
		# profile override (narrow ranges in a big multi-wing footprint, e.g. Cary CQS): keeps the medial ridge alive
		wing_half_w = clampf(minf(wing_half_w, max_half_w), 2.0, 11.5)
	var pitch_h: float = clampf(wing_half_w * 0.42, 2.2, 4.6)
	var ridge_y: float = maxf(height_m + 0.6, eave_y + pitch_h)

	var target_inset: float = clampf(wing_half_w * 0.80, 1.2, 9.2)
	var ridge_islands: Array[Dictionary] = _deflate_polygon_with_holes(outer_ring, hole_rings, target_inset, 0.50)
	if ridge_islands.is_empty():
		ridge_islands = _deflate_polygon_with_holes(outer_ring, hole_rings, target_inset * 0.60, 0.35)
	if ridge_islands.is_empty():
		ridge_islands = _deflate_polygon_with_holes(outer_ring, hole_rings, target_inset * 0.35, 0.20)

	var c_roof_eave: Color = _vc(0.74, 0.26, _SUB_SLATE_METAL)
	var c_roof_peak: Color = _vc(0.95, 0.10, _SUB_SLATE_METAL)

	if not ridge_islands.is_empty():
		var outer_sub: PackedVector2Array = _subdivide_ring_max_seg(outer_ring, 5.5)
		var ridge_pts_ref: PackedVector2Array = PackedVector2Array()

		# Collect reversed r_outer rings as holes inside outer_sub + classify courtyard holes
		var slope_holes_main: Array[PackedVector2Array] = []
		var r_outers_sub: Array[PackedVector2Array] = []

		for r_isl: Dictionary in ridge_islands:
			var r_out_raw: PackedVector2Array = r_isl["outer"] as PackedVector2Array
			var r_out_sub: PackedVector2Array = _subdivide_ring_max_seg(r_out_raw, 5.5)
			if OsmCampusLoaderScript.signed_area_xz(r_out_sub) < 0.0:
				r_out_sub.reverse()
			r_outers_sub.append(r_out_sub)
			for rp: Vector2 in r_out_sub:
				ridge_pts_ref.append(rp)

			var r_out_hole: PackedVector2Array = r_out_sub.duplicate()
			r_out_hole.reverse()
			slope_holes_main.append(r_out_hole)

			var r_inner_holes: Array[PackedVector2Array] = r_isl["holes"] as Array[PackedVector2Array]
			var r_inner_sub_list: Array[PackedVector2Array] = []
			for r_ih: PackedVector2Array in r_inner_holes:
				var rih_sub: PackedVector2Array = _subdivide_ring_max_seg(r_ih, 5.5)
				if OsmCampusLoaderScript.signed_area_xz(rih_sub) > 0.0:
					rih_sub.reverse()
				r_inner_sub_list.append(rih_sub)
				for rp2: Vector2 in rih_sub:
					ridge_pts_ref.append(rp2)

			# Cap the medial ridge crest plateau at ridge_y (+Y normal)
			_emit_polygon_cap(bufs[SURF_SLATE_METAL], r_out_sub, r_inner_sub_list, ridge_y, true, c_roof_peak, 0.25)

			# Emit Indiana limestone ridge coping beams along r_out_sub and r_inner_sub_list
			_emit_ridge_coping_ring(bufs[SURF_LIMESTONE], r_out_sub, ridge_y)
			for rih_cope: PackedVector2Array in r_inner_sub_list:
				_emit_ridge_coping_ring(bufs[SURF_LIMESTONE], rih_cope, ridge_y)

			# For any closed loop ridge hole (surrounding a courtyard hole), emit inner courtyard slope!
			for rih_s: PackedVector2Array in r_inner_sub_list:
				var rih_ccw: PackedVector2Array = rih_s.duplicate()
				rih_ccw.reverse()
				var enclosed_courtyards: Array[PackedVector2Array] = []
				for orig_h: PackedVector2Array in hole_rings:
					if not orig_h.is_empty() and Geometry2D.is_point_in_polygon(orig_h[0], rih_ccw):
						var oh_sub: PackedVector2Array = _subdivide_ring_max_seg(orig_h, 5.5)
						if OsmCampusLoaderScript.signed_area_xz(oh_sub) > 0.0:
							oh_sub.reverse()
						enclosed_courtyards.append(oh_sub)
				_emit_sloped_bridged_region(
					bufs[SURF_SLATE_METAL],
					rih_ccw,
					enclosed_courtyards,
					ridge_pts_ref,
					eave_y,
					ridge_y,
					c_roof_eave,
					c_roof_peak
				)

		# Any courtyard hole NOT enclosed inside a closed ridge loop stays a hole of outer_sub
		for orig_h2: PackedVector2Array in hole_rings:
			if orig_h2.is_empty():
				continue
			var inside_r_outer: bool = false
			for ro_chk: PackedVector2Array in r_outers_sub:
				if Geometry2D.is_point_in_polygon(orig_h2[0], ro_chk):
					inside_r_outer = true
					break
			if not inside_r_outer:
				var oh2_sub: PackedVector2Array = _subdivide_ring_max_seg(orig_h2, 5.5)
				if OsmCampusLoaderScript.signed_area_xz(oh2_sub) > 0.0:
					oh2_sub.reverse()
				slope_holes_main.append(oh2_sub)

		# Emit main exterior sloped slate skirt between outer_sub (eave_y) and ridge holes (ridge_y)
		_emit_sloped_bridged_region(
			bufs[SURF_SLATE_METAL],
			outer_sub,
			slope_holes_main,
			ridge_pts_ref,
			eave_y,
			ridge_y,
			c_roof_eave,
			c_roof_peak
		)
	else:
		# Tiny footprint fallback: clean hip pyramid to center_xz at ridge_y
		var nv_f: int = outer_ring.size()
		var peak_v: Vector3 = Vector3(center_xz.x, ridge_y, center_xz.y)
		for fi: int in range(nv_f):
			var pa: Vector2 = outer_ring[fi]
			var pb: Vector2 = outer_ring[(fi + 1) % nv_f]
			var v0: Vector3 = Vector3(pa.x, eave_y, pa.y)
			var v1: Vector3 = Vector3(pb.x, eave_y, pb.y)
			_emit_tri_safe(
				bufs[SURF_SLATE_METAL],
				v0, Vector2(0.0, 0.0), c_roof_eave,
				v1, Vector2(pa.distance_to(pb) * 0.3, 0.0), c_roof_eave,
				peak_v, Vector2(0.5, 1.0), c_roof_peak,
				Vector3.UP
			)

	if include_colliders:
		_emit_col_polygon_cap(col_faces, outer_ring, hole_rings, eave_y, true)

	# Hero PMU Spire Roost attachment (short_code == "PMU")
	if short_code == "PMU" and is_instance_valid(root):
		var pmu_hero: Node3D = _instantiate_sanitized_hero_glb(_PMU_SPIRE_GLB_PATH, false)
		if is_instance_valid(pmu_hero) and pmu_hero is Node3D:
			pmu_hero.name = "PmuSpireRoostHero"
			pmu_hero.position = Vector3(center_xz.x, eave_y, center_xz.y)
			pmu_hero.rotation = Vector3.ZERO
			pmu_hero.scale = Vector3.ONE
			root.add_child(pmu_hero)
		else:
			# Procedural Collegiate Gothic copper/limestone fleche spirelet on PMU ridge
			_emit_pmu_procedural_fleche(bufs, center_xz, ridge_y)


static func _emit_sloped_bridged_region(
	buf: _SurfBuf,
	outer_ccw: PackedVector2Array,
	holes_cw: Array[PackedVector2Array],
	ridge_pts_ref: PackedVector2Array,
	eave_y: float,
	ridge_y: float,
	c_eave: Color,
	c_peak: Color
) -> void:
	var bridged: PackedVector2Array = OsmCampusLoaderScript.bridge_holes_for_triangulation(outer_ccw, holes_cw)
	var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(bridged)
	if tri_idx.size() < 3:
		# Fallback if complex multi-wing keyhole bridging failed: cap at eave_y so roof is never open
		var empty_h: Array[PackedVector2Array] = []
		_emit_polygon_cap(buf, outer_ccw, empty_h, eave_y, true, c_eave, 0.25)
		return

	var n_b: int = bridged.size()
	var is_ridge_v: PackedByteArray = PackedByteArray()
	is_ridge_v.resize(n_b)
	for vi: int in range(n_b):
		var pt: Vector2 = bridged[vi]
		var on_ridge: int = 0
		for rp: Vector2 in ridge_pts_ref:
			if pt.distance_squared_to(rp) <= 1e-3:
				on_ridge = 1
				break
		is_ridge_v[vi] = on_ridge

	var tc: int = tri_idx.size()
	for t: int in range(0, tc - 2, 3):
		var i0: int = tri_idx[t]
		var i1: int = tri_idx[t + 1]
		var i2: int = tri_idx[t + 2]
		var p0: Vector2 = bridged[i0]
		var p1: Vector2 = bridged[i1]
		var p2: Vector2 = bridged[i2]
		var r0: bool = (is_ridge_v[i0] == 1)
		var r1: bool = (is_ridge_v[i1] == 1)
		var r2: bool = (is_ridge_v[i2] == 1)

		var v0: Vector3 = Vector3(p0.x, ridge_y if r0 else eave_y, p0.y)
		var v1: Vector3 = Vector3(p1.x, ridge_y if r1 else eave_y, p1.y)
		var v2: Vector3 = Vector3(p2.x, ridge_y if r2 else eave_y, p2.y)
		var col0: Color = c_peak if r0 else c_eave
		var col1: Color = c_peak if r1 else c_eave
		var col2: Color = c_peak if r2 else c_eave

		# Enforce fn.y > 0 (guaranteed upward/outward CW normal on every sloped slate triangle!)
		_emit_tri_safe(
			buf,
			v0, Vector2(p0.x * 0.28, p0.y * 0.28), col0,
			v1, Vector2(p1.x * 0.28, p1.y * 0.28), col1,
			v2, Vector2(p2.x * 0.28, p2.y * 0.28), col2,
			Vector3.UP
		)


static func _emit_ridge_coping_ring(buf: _SurfBuf, ring: PackedVector2Array, ridge_y: float) -> void:
	var n: int = ring.size()
	if n < 2:
		return
	var c_lo: Color = _vc(0.78, 0.20, _SUB_LIMESTONE)
	var c_hi: Color = _vc(0.96, 0.08, _SUB_LIMESTONE)
	for i: int in range(n):
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		var el: float = a.distance_to(b)
		if el <= 0.05:
			continue
		var dir: Vector2 = (b - a) / el
		var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)
		var n3: Vector3 = Vector3(dir.y, 0.0, -dir.x)
		var mid: Vector2 = 0.5 * (a + b)
		_emit_oriented_box(
			buf,
			Vector3(mid.x, ridge_y + 0.07, mid.y),
			d3,
			Vector3.UP,
			n3,
			el + 0.16,
			0.14,
			0.28,
			c_lo,
			c_hi,
			31
		)


static func _emit_pmu_procedural_fleche(bufs: Array[_SurfBuf], center_xz: Vector2, base_y: float) -> void:
	var cx: float = center_xz.x
	var cz: float = center_xz.y
	var c_st_lo: Color = _vc(0.76, 0.20, _SUB_LIMESTONE)
	var c_st_hi: Color = _vc(0.96, 0.08, _SUB_LIMESTONE)
	var c_gd_lo: Color = _vc(0.80, 0.18, _SUB_GOLD_COPPER)
	var c_gd_hi: Color = _vc(0.98, 0.06, _SUB_GOLD_COPPER)

	# Octagonal limestone lantern base + tapered copper/gold Collegiate Gothic fleche spire
	_emit_tapered_prism_y(bufs[SURF_LIMESTONE], center_xz, 1.45, 1.32, base_y - 0.30, base_y + 2.10, 8, 0.0, c_st_lo, c_st_hi, true)
	_emit_tapered_prism_y(bufs[SURF_GOLD_COPPER], center_xz, 1.28, 0.08, base_y + 2.10, base_y + 5.80, 8, 0.0, c_gd_lo, c_gd_hi, true)
	_emit_oriented_box(bufs[SURF_GOLD_COPPER], Vector3(cx, base_y + 6.05, cz), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.22, 0.55, 0.22, c_gd_lo, c_gd_hi, 63)


## Smooth 12-Strip Curved Barrel Vault Roof ("barrel": AR Armory & TREC) + Arched End Tympanums.
static func _build_barrel_vault_roof(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	eave_y: float,
	height_m: float,
	axes_info: Dictionary,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	include_colliders: bool
) -> void:
	var axes: Dictionary = axes_info if not axes_info.is_empty() else _compute_principal_axes(outer_ring)
	var dir_long: Vector2 = axes["dir_long"] as Vector2
	var dir_short: Vector2 = axes["dir_short"] as Vector2
	var half_l: float = maxf(2.0, float(axes["half_L"]))
	var half_w: float = maxf(2.0, float(axes["half_W"]))
	var mid_2d: Vector2 = axes["mid_2d"] as Vector2
	var vault_rise: float = maxf(0.5, height_m - eave_y)
	var r_arc: float = (half_w * half_w + vault_rise * vault_rise) / (2.0 * vault_rise)
	var arc_cy: float = height_m - r_arc

	var outer_pos: PackedVector2Array = outer_ring.duplicate()
	if OsmCampusLoaderScript.signed_area_xz(outer_pos) < 0.0:
		outer_pos.reverse()

	var strips: int = 12
	var pad_l: float = half_l + 4.0
	var pad_w: float = half_w + 0.35

	for s_i: int in range(strips):
		var f0: float = -1.0 + 2.0 * float(s_i) / float(strips)
		var f1: float = -1.0 + 2.0 * float(s_i + 1) / float(strips)
		var w0: float = f0 * pad_w
		var w1: float = f1 * pad_w

		var strip_quad: PackedVector2Array = PackedVector2Array([
			mid_2d - dir_long * pad_l + dir_short * w0,
			mid_2d + dir_long * pad_l + dir_short * w0,
			mid_2d + dir_long * pad_l + dir_short * w1,
			mid_2d - dir_long * pad_l + dir_short * w1,
		])
		if OsmCampusLoaderScript.signed_area_xz(strip_quad) < 0.0:
			strip_quad.reverse()

		var clipped_pieces: Array[PackedVector2Array] = Geometry2D.intersect_polygons(outer_pos, strip_quad)
		for piece: PackedVector2Array in clipped_pieces:
			var sub_piece: PackedVector2Array = _subdivide_ring_max_seg(_clean_ring_2d(piece, 0.02), 6.0)
			if sub_piece.size() < 3:
				continue
			var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(sub_piece)
			var tc: int = tri_idx.size()
			for t: int in range(0, tc - 2, 3):
				var p0: Vector2 = sub_piece[tri_idx[t]]
				var p1: Vector2 = sub_piece[tri_idx[t + 1]]
				var p2: Vector2 = sub_piece[tri_idx[t + 2]]
				var y0: float = _eval_barrel_y(p0, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy)
				var y1: float = _eval_barrel_y(p1, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy)
				var y2: float = _eval_barrel_y(p2, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy)
				var c0: Color = _vc(lerpf(0.74, 0.96, (y0 - eave_y) / vault_rise), 0.16, _SUB_SLATE_METAL)
				var c1: Color = _vc(lerpf(0.74, 0.96, (y1 - eave_y) / vault_rise), 0.16, _SUB_SLATE_METAL)
				var c2: Color = _vc(lerpf(0.74, 0.96, (y2 - eave_y) / vault_rise), 0.16, _SUB_SLATE_METAL)
				var v0: Vector3 = Vector3(p0.x, y0, p0.y)
				var v1: Vector3 = Vector3(p1.x, y1, p1.y)
				var v2: Vector3 = Vector3(p2.x, y2, p2.y)
				_emit_tri_safe(
					bufs[SURF_SLATE_METAL],
					v0, Vector2(p0.dot(dir_long) * 0.25, p0.dot(dir_short) * 0.25), c0,
					v1, Vector2(p1.dot(dir_long) * 0.25, p1.dot(dir_short) * 0.25), c1,
					v2, Vector2(p2.dot(dir_long) * 0.25, p2.dot(dir_short) * 0.25), c2,
					Vector3.UP
				)
				if include_colliders:
					_emit_col_tri(col_faces, v0, v1, v2, Vector3.UP)

	# Arched brick & Indiana limestone end-wall tympanums sealing every perimeter edge up to vault curve!
	var nv: int = outer_ring.size()
	for ei: int in range(nv):
		var ea: Vector2 = outer_ring[ei]
		var eb: Vector2 = outer_ring[(ei + 1) % nv]
		var el: float = ea.distance_to(eb)
		if el <= 0.04:
			continue
		var edir: Vector2 = (eb - ea) / el
		var en2: Vector2 = Vector2(edir.y, -edir.x)
		var enout: Vector3 = Vector3(en2.x, 0.0, en2.y)
		var ed3: Vector3 = Vector3(edir.x, 0.0, edir.y)

		var sub_n: int = maxi(4, int(ceilf(el / 3.2)))
		for si: int in range(sub_n):
			var t0: float = float(si) / float(sub_n)
			var t1: float = float(si + 1) / float(sub_n)
			var qa: Vector2 = ea.lerp(eb, t0)
			var qb: Vector2 = ea.lerp(eb, t1)
			var ya: float = _eval_barrel_y(qa, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy)
			var yb: float = _eval_barrel_y(qb, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy)
			if maxf(ya, yb) <= eave_y + 0.015:
				continue

			var b00: Vector3 = Vector3(qa.x, eave_y, qa.y)
			var b10: Vector3 = Vector3(qb.x, eave_y, qb.y)
			var b11: Vector3 = Vector3(qb.x, yb, qb.y)
			var b01: Vector3 = Vector3(qa.x, ya, qa.y)
			var u0: float = t0 * el
			var u1: float = t1 * el
			_emit_quad_safe(
				bufs[SURF_BRICK],
				b00, Vector2(u0, eave_y), _vc(0.76, 0.22, _SUB_BRICK),
				b10, Vector2(u1, eave_y), _vc(0.76, 0.22, _SUB_BRICK),
				b11, Vector2(u1, yb), _vc(0.94, 0.10, _SUB_BRICK),
				b01, Vector2(u0, ya), _vc(0.94, 0.10, _SUB_BRICK),
				enout
			)
			if include_colliders:
				_emit_col_quad(col_faces, b00, b10, b11, b01, enout)

			# Stepped Indiana limestone arch coping trim along the curved tympanum crest
			var chord3: Vector3 = b11 - b01
			var clen: float = chord3.length()
			if clen > 0.05:
				var c_tan: Vector3 = chord3 / clen
				var c_up: Vector3 = enout.cross(c_tan).normalized()
				if c_up.y < 0.0:
					c_up = -c_up
				_emit_oriented_box(
					bufs[SURF_LIMESTONE],
					0.5 * (b01 + b11) + enout * 0.05,
					c_tan,
					c_up,
					enout,
					clen + 0.08,
					0.22,
					0.24,
					_vc(0.78, 0.18, _SUB_LIMESTONE),
					_vc(0.96, 0.08, _SUB_LIMESTONE),
					61
				)

		# Arched clerestory glazing in the center of major end-wall tympanums (Armory signature!)
		var align_short: float = absf(edir.dot(dir_short))
		if align_short > 0.80 and el >= 18.0 and vault_rise >= 2.6:
			for ci: int in range(-2, 3):
				var cs_mid: float = 0.5 * el + float(ci) * 3.10
				var cw: float = 2.10
				var cs0: float = cs_mid - 0.5 * cw
				var cs1: float = cs_mid + 0.5 * cw
				if cs0 > 2.5 and cs1 < el - 2.5:
					var y_arch_lim: float = minf(
						_eval_barrel_y(ea + edir * cs0, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy),
						_eval_barrel_y(ea + edir * cs1, mid_2d, dir_short, half_w, eave_y, r_arc, arc_cy)
					) - 0.65
					var wy0: float = eave_y + 0.45
					if y_arch_lim - wy0 >= 0.85:
						_emit_recessed_window_with_reveal(
							bufs[SURF_WINDOW_WARM],
							bufs[SURF_LIMESTONE],
							bufs[SURF_LIMESTONE],
							ea,
							edir,
							enout,
							cs0,
							cs1,
							wy0,
							minf(y_arch_lim, wy0 + 3.20),
							0.10,
							_vc(0.92, 0.05, _SUB_WINDOW),
							_vc(0.68, 0.20, _SUB_LIMESTONE),
							_vc(0.88, 0.12, _SUB_LIMESTONE),
							true
						)

	if hole_rings.size() > 0 and include_colliders:
		_emit_col_polygon_cap(col_faces, outer_ring, hole_rings, eave_y, true)


static func _eval_barrel_y(
	pt: Vector2,
	mid_2d: Vector2,
	dir_short: Vector2,
	half_w: float,
	eave_y: float,
	r_arc: float,
	arc_cy: float
) -> float:
	var w: float = clampf((pt - mid_2d).dot(dir_short), -half_w, half_w)
	var inside_sq: float = maxf(0.0, r_arc * r_arc - w * w)
	return maxf(eave_y, arc_cy + sqrt(inside_sq))


# ==============================================================================
# 7. Hero Landmarks: Mackey Arena ("dome") & Purdue Bell Tower ("spired_tower")
# ==============================================================================

## Mackey Arena ("dome"): 33-vertex brick & limestone-pilaster drum (0..18.2m), projecting
## Indiana limestone tension-ring cornice (18.2..19.0m), and 8-ring circular ribbed gold-metallic
## dome (SURF_GOLD_COPPER) from exact outer_ring at 19.0m (0.00mm gap!) to cupola apex at 28.5m.
static func _build_dome_landmark(
	spec: Dictionary,
	b_idx: int,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	occ_verts: PackedVector3Array,
	occ_indices: PackedInt32Array,
	include_colliders: bool,
	include_occluders: bool
) -> void:
	var outer_ring: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var hole_rings: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var center_xz: Vector2 = spec["center_xz"] as Vector2
	var height_m: float = maxf(12.0, float(spec["height_m"]))
	var nv: int = outer_ring.size()
	if nv < 3:
		return

	var drum_y: float = 18.2 if height_m >= 24.0 else height_m * 0.64
	var cornice_top_y: float = drum_y + 0.80

	# 1. Drum walls (y = -0.30 .. drum_y) + 33 radial Indiana limestone structural pilasters
	for ei: int in range(nv):
		var a: Vector2 = outer_ring[ei]
		var b: Vector2 = outer_ring[(ei + 1) % nv]
		var ab: Vector2 = b - a
		var el: float = ab.length()
		if el <= 0.02:
			continue
		var dir: Vector2 = ab / el
		var n2: Vector2 = Vector2(dir.y, -dir.x)
		var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
		var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)

		if include_colliders:
			_emit_col_wall_quad(col_faces, a, b, _FOUNDATION_Y, cornice_top_y, n_out)

		# Limestone plinth (-0.30 .. 1.35m)
		var pa_p: Vector2 = a + n2 * 0.06
		var pb_p: Vector2 = b + n2 * 0.06
		_emit_wall_quad(bufs[SURF_LIMESTONE], pa_p, pb_p, _FOUNDATION_Y, 1.35, n_out, _vc(0.56, 0.40, _SUB_LIMESTONE), _vc(0.84, 0.18, _SUB_LIMESTONE))
		_emit_quad_safe(
			bufs[SURF_LIMESTONE],
			Vector3(a.x, 1.35, a.y), Vector2(0.0, 0.0), _vc(0.84, 0.18, _SUB_LIMESTONE),
			Vector3(b.x, 1.35, b.y), Vector2(el, 0.0), _vc(0.84, 0.18, _SUB_LIMESTONE),
			Vector3(pb_p.x, 1.35, pb_p.y), Vector2(el, 0.06), _vc(0.88, 0.14, _SUB_LIMESTONE),
			Vector3(pa_p.x, 1.35, pa_p.y), Vector2(0.0, 0.06), _vc(0.88, 0.14, _SUB_LIMESTONE),
			Vector3.UP
		)

		# Concourse & club level drum bays (brick spandrels + cool concourse & warm club glazing)
		_emit_facade_body_on_span(bufs, a, dir, n2, n_out, d3, 0.0, el, 1.35, drum_y, 3, SURF_BRICK, _SUB_BRICK, false, false, false, b_idx, ei)

		# Radial projecting Indiana limestone structural buttress pilaster at vertex a
		var rad_dir2: Vector2 = (a - center_xz)
		var rad_len: float = rad_dir2.length()
		var rad_u: Vector2 = (rad_dir2 / rad_len) if rad_len > 1e-4 else n2
		var rad_fwd: Vector3 = Vector3(rad_u.x, 0.0, rad_u.y)
		var rad_right: Vector3 = Vector3(-rad_u.y, 0.0, rad_u.x)
		_emit_oriented_box(
			bufs[SURF_LIMESTONE],
			Vector3(a.x, 0.5 * drum_y, a.y) + rad_fwd * 0.22,
			rad_right,
			Vector3.UP,
			rad_fwd,
			0.78,
			drum_y + 0.30,
			0.56,
			_vc(0.62, 0.32, _SUB_LIMESTONE),
			_vc(0.94, 0.10, _SUB_LIMESTONE),
			31
		)

		# Projecting Indiana limestone tension-ring cornice (drum_y .. cornice_top_y = 18.2 .. 19.0m)
		var a_out: Vector2 = a + rad_u * 0.45
		var b_out: Vector2 = b + ((b - center_xz).normalized() if b.distance_to(center_xz) > 1e-4 else n2) * 0.45
		var c_ring_lo: Color = _vc(0.74, 0.22, _SUB_LIMESTONE)
		var c_ring_hi: Color = _vc(0.96, 0.08, _SUB_LIMESTONE)
		# -Y soffit
		_emit_quad_safe(
			bufs[SURF_LIMESTONE],
			Vector3(a.x, drum_y, a.y), Vector2(0.0, 0.0), c_ring_lo,
			Vector3(b.x, drum_y, b.y), Vector2(el, 0.0), c_ring_lo,
			Vector3(b_out.x, drum_y, b_out.y), Vector2(el, 0.45), c_ring_lo,
			Vector3(a_out.x, drum_y, a_out.y), Vector2(0.0, 0.45), c_ring_lo,
			Vector3.DOWN
		)
		# +N_out fascia
		_emit_wall_quad(bufs[SURF_LIMESTONE], a_out, b_out, drum_y, cornice_top_y, n_out, c_ring_lo, c_ring_hi)
		# +Y top ledge sealing cornice_top_y back to exact outer_ring at 19.0m (0.00mm watertight meet!)
		_emit_quad_safe(
			bufs[SURF_LIMESTONE],
			Vector3(a.x, cornice_top_y, a.y), Vector2(0.0, 0.0), c_ring_hi,
			Vector3(b.x, cornice_top_y, b.y), Vector2(el, 0.0), c_ring_hi,
			Vector3(b_out.x, cornice_top_y, b_out.y), Vector2(el, 0.45), c_ring_hi,
			Vector3(a_out.x, cornice_top_y, a_out.y), Vector2(0.0, 0.45), c_ring_hi,
			Vector3.UP
		)

	# 2. 8 Concentric Latitude Rings Gold-Metallic Dome (y = 19.0m -> apex cupola at exact height_m = 28.5m!)
	var lat_rings: int = 8
	var dome_shell_top_y: float = height_m - 0.75
	var dome_span_y: float = maxf(1.0, dome_shell_top_y - cornice_top_y)
	var max_theta: float = PI * 0.45
	var sin_max: float = sin(max_theta)

	var ring_scales: PackedFloat32Array = PackedFloat32Array()
	var ring_ys: PackedFloat32Array = PackedFloat32Array()
	ring_scales.resize(lat_rings + 1)
	ring_ys.resize(lat_rings + 1)

	ring_scales[0] = 1.0
	ring_ys[0] = cornice_top_y
	for kr: int in range(1, lat_rings):
		var frac: float = float(kr) / float(lat_rings)
		var th: float = frac * max_theta
		ring_scales[kr] = cos(th)
		ring_ys[kr] = cornice_top_y + dome_span_y * (sin(th) / sin_max)
	# Ring 8 converges to apex lantern cap at exact y = height_m (28.5m)!
	ring_scales[lat_rings] = 0.0
	ring_ys[lat_rings] = height_m

	for kr2: int in range(lat_rings):
		var s0: float = ring_scales[kr2]
		var s1: float = ring_scales[kr2 + 1]
		var y0: float = ring_ys[kr2]
		var y1: float = ring_ys[kr2 + 1]
		var ao0: float = lerpf(0.76, 0.98, float(kr2) / float(lat_rings))
		var ao1: float = lerpf(0.76, 1.00, float(kr2 + 1) / float(lat_rings))
		var c0: Color = _vc(ao0, 0.14 * (1.0 - float(kr2) / float(lat_rings)), _SUB_GOLD_COPPER)
		var c1: Color = _vc(ao1, 0.08 * (1.0 - float(kr2 + 1) / float(lat_rings)), _SUB_GOLD_COPPER)

		for i: int in range(nv):
			var ni: int = (i + 1) % nv
			var r_i: Vector2 = outer_ring[i] - center_xz
			var r_ni: Vector2 = outer_ring[ni] - center_xz

			var p00_2: Vector2 = outer_ring[i] if kr2 == 0 else (center_xz + r_i * s0)
			var p10_2: Vector2 = outer_ring[ni] if kr2 == 0 else (center_xz + r_ni * s0)
			var v00: Vector3 = Vector3(p00_2.x, y0, p00_2.y)
			var v10: Vector3 = Vector3(p10_2.x, y0, p10_2.y)

			var mid_r: Vector2 = 0.5 * (r_i + r_ni)
			var exp_n: Vector3 = Vector3(mid_r.x * 0.35, 1.0, mid_r.y * 0.35).normalized()

			if kr2 == lat_rings - 1:
				var apex_v: Vector3 = Vector3(center_xz.x, height_m, center_xz.y)
				_emit_tri_safe(
					bufs[SURF_GOLD_COPPER],
					v00, Vector2(float(i), float(kr2)), c0,
					v10, Vector2(float(i + 1), float(kr2)), c0,
					apex_v, Vector2(float(i) + 0.5, float(kr2 + 1)), c1,
					exp_n
				)
				if include_colliders:
					_emit_col_tri(col_faces, v00, v10, apex_v, exp_n)
			else:
				var p11_2: Vector2 = center_xz + r_ni * s1
				var p01_2: Vector2 = center_xz + r_i * s1
				var v11: Vector3 = Vector3(p11_2.x, y1, p11_2.y)
				var v01: Vector3 = Vector3(p01_2.x, y1, p01_2.y)
				_emit_quad_safe(
					bufs[SURF_GOLD_COPPER],
					v00, Vector2(float(i), float(kr2)), c0,
					v10, Vector2(float(i + 1), float(kr2)), c0,
					v11, Vector2(float(i + 1), float(kr2 + 1)), c1,
					v01, Vector2(float(i), float(kr2 + 1)), c1,
					exp_n
				)
				if include_colliders:
					_emit_col_quad(col_faces, v00, v10, v11, v01, exp_n)

				# Radial dark-metal meridian rib along vertex ray i
				var seg3: Vector3 = v01 - v00
				var slen: float = seg3.length()
				if slen > 0.10:
					var rib_tan: Vector3 = seg3 / slen
					var rad_n3: Vector3 = Vector3(r_i.x, 0.0, r_i.y).normalized()
					var rib_side: Vector3 = Vector3.UP.cross(rad_n3).normalized()
					var rib_up: Vector3 = rib_tan.cross(rib_side).normalized()
					if rib_up.y < 0.0:
						rib_up = -rib_up
					_emit_oriented_box(
						bufs[SURF_SLATE_METAL],
						0.5 * (v00 + v01) + rib_up * 0.08,
						rib_tan,
						rib_up,
						rib_side,
						slen + 0.04,
						0.16,
						0.24,
						_vc(0.68, 0.22, _SUB_SLATE_METAL),
						_vc(0.92, 0.10, _SUB_SLATE_METAL),
						31
					)

	# Raised cupola lantern collar ring at ring 7 (SURF_LIMESTONE + SURF_SLATE_METAL)
	var cup_r: float = maxf(2.2, (outer_ring[0] - center_xz).length() * ring_scales[lat_rings - 1])
	_emit_tapered_prism_y(
		bufs[SURF_LIMESTONE],
		center_xz,
		cup_r * 1.02,
		cup_r * 0.92,
		ring_ys[lat_rings - 1] - 0.15,
		height_m - 0.25,
		16,
		0.0,
		_vc(0.78, 0.18, _SUB_LIMESTONE),
		_vc(0.96, 0.08, _SUB_LIMESTONE),
		false
	)

	if include_occluders:
		_emit_building_occluder(
			outer_ring,
			hole_rings,
			"metal_dome_brick",
			"MACK",
			height_m,
			drum_y,
			0.0,
			false,
			false,
			occ_verts,
			occ_indices
		)


## Purdue Bell Tower ("BELL", roof_shape == "spired_tower"):
##   - Base (0.0 .. 9.0m): Hollow 4-portal walk-through Gothic archway base on exact outer_ring
##     with walkable y=0.02m limestone floor, y=5.60m vaulted ceiling, and 4 corner pier colliders.
##   - Mid-shaft (9.0 .. 33.4m): Tapered brick & limestone pilaster shaft aligned to BELL's yaw.
##   - Clock Tier (33.4 .. 39.2m): 4 glowing clockfaces (SURF_CLOCK_GLOW r=1.35m + bezel & hands at 11:58).
##   - Gothic Belfry (39.2 .. 45.2m): Open 4-pier belfry housing 4 bronze carillon bells (SURF_GOLD_COPPER).
##   - Spire & Panopticon Crown (45.2 .. 50.8m + Singularity Eye ring at 51.0m).
##   - Attaches child Node3D "BellTowerHero" with "Socket_PanopticonEye" at local (0.0, 51.0, 0.0)
##     and optional sanitized "TowerCrownHeroVisual" at local (0.0, 33.40, 0.0).
static func _build_bell_tower_landmark(
	spec: Dictionary,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	root: Node3D,
	include_colliders: bool
) -> void:
	var outer_ring: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var hole_rings: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var center_xz: Vector2 = spec["center_xz"] as Vector2
	var portals: Array[Dictionary] = spec["portals"] as Array[Dictionary]
	var nv: int = outer_ring.size()
	if nv < 3:
		return

	var portal_h: float = _PORTAL_DEFAULT_H
	var wall_t: float = _PORTAL_DEFAULT_DEPTH
	var ceil_y: float = _BELL_CEIL_Y
	var base_top_y: float = 9.0

	var bell_col_faces: PackedVector3Array = PackedVector3Array()

	# 1. Walkable base floor at y = 0.02m (+Y normal) & interior vaulted ceiling soffit at y = 5.60m (-Y normal)
	_emit_polygon_cap(
		bufs[SURF_LIMESTONE],
		outer_ring,
		hole_rings,
		_FLAGSHIP_FLOOR_Y,
		true,
		_vc(0.90, 0.08, _SUB_LIMESTONE),
		0.40
	)
	_emit_polygon_cap(
		bufs[SURF_LIMESTONE],
		outer_ring,
		hole_rings,
		ceil_y,
		false,
		_vc(0.78, 0.12, _SUB_LIMESTONE),
		0.40
	)
	if include_colliders:
		_emit_col_polygon_cap(bell_col_faces, outer_ring, hole_rings, _FLAGSHIP_FLOOR_Y, true)

	# Group BELL's 4 portals by edge_index
	var portals_by_edge: Dictionary = {}
	for p: Dictionary in portals:
		var ei: int = _to_int(p.get("edge_index", -1), -1)
		if ei < 0:
			continue
		if not portals_by_edge.has(ei):
			var narr: Array[Dictionary] = [p]
			portals_by_edge[ei] = narr
		else:
			var earr: Array[Dictionary] = portals_by_edge[ei] as Array[Dictionary]
			earr.append(p)

	var portal_corridors: Array[Dictionary] = _build_portal_corridors(portals)

	var c_br_lo: Color = _vc(0.64, 0.32, _SUB_BRICK)
	var c_br_hi: Color = _vc(0.92, 0.12, _SUB_BRICK)
	var c_st_lo: Color = _vc(0.68, 0.26, _SUB_LIMESTONE)
	var c_st_hi: Color = _vc(0.95, 0.08, _SUB_LIMESTONE)

	# 2. Hollow 4-portal Neo-Gothic base (y = 0.0 .. 9.0m) on exact outer_ring
	for ei2: int in range(nv):
		var a: Vector2 = outer_ring[ei2]
		var b: Vector2 = outer_ring[(ei2 + 1) % nv]
		var ab: Vector2 = b - a
		var el: float = ab.length()
		if el <= 0.02:
			continue
		var dir: Vector2 = ab / el
		var n2: Vector2 = Vector2(dir.y, -dir.x)
		var n_out: Vector3 = Vector3(n2.x, 0.0, n2.y)
		var d3: Vector3 = Vector3(dir.x, 0.0, dir.y)

		var edge_plist: Array[Dictionary] = []
		if portals_by_edge.has(ei2):
			edge_plist = portals_by_edge[ei2] as Array[Dictionary]
			if edge_plist.size() > 1:
				edge_plist.sort_custom(_compare_portal_s_center)

		var pier_spans: Array[Vector2] = []
		var cur_s: float = 0.0
		for pd: Dictionary in edge_plist:
			var s0: float = clampf(_to_float(pd.get("s_start", 0.0), 0.0), 0.0, el)
			var s1: float = clampf(_to_float(pd.get("s_end", 0.0), 0.0), s0, el)
			if s0 > cur_s + 0.02:
				pier_spans.append(Vector2(cur_s, s0))
			cur_s = maxf(cur_s, s1)

			var p0: Vector2 = a + dir * s0
			var p1: Vector2 = a + dir * s1
			var p0_in: Vector2 = p0 - n2 * wall_t
			var p1_in: Vector2 = p1 - n2 * wall_t
			var pw: float = s1 - s0

			# Limestone archway jambs (+-d3), -Y lintel soffit at 3.20m, threshold, and Gothic hood mold
			_emit_wall_quad(bufs[SURF_LIMESTONE], p0, p0_in, _FLAGSHIP_FLOOR_Y, portal_h, d3, c_st_lo, c_st_hi)
			_emit_wall_quad(bufs[SURF_LIMESTONE], p1_in, p1, _FLAGSHIP_FLOOR_Y, portal_h, -d3, c_st_lo, c_st_hi)
			_emit_quad_safe(
				bufs[SURF_LIMESTONE],
				Vector3(p0_in.x, portal_h, p0_in.y), Vector2(0.0, 0.0), c_st_hi,
				Vector3(p1_in.x, portal_h, p1_in.y), Vector2(pw, 0.0), c_st_hi,
				Vector3(p1.x, portal_h, p1.y), Vector2(pw, wall_t), c_st_hi,
				Vector3(p0.x, portal_h, p0.y), Vector2(0.0, wall_t), c_st_hi,
				Vector3.DOWN
			)
			var mid_p: Vector2 = 0.5 * (p0 + p1)
			_emit_oriented_box(
				bufs[SURF_LIMESTONE],
				Vector3(mid_p.x, 0.5 * (_FOUNDATION_Y + _FLAGSHIP_FLOOR_Y), mid_p.y) - n_out * (0.5 * wall_t - 0.05),
				d3,
				Vector3.UP,
				n_out,
				pw + 0.30,
				_FLAGSHIP_FLOOR_Y - _FOUNDATION_Y,
				wall_t + 0.14,
				c_st_lo,
				c_st_hi,
				31
			)
			# Stepped Gothic pointed-arch tympanum relief above portal_h (3.20 .. 4.35m)
			_emit_oriented_box(
				bufs[SURF_LIMESTONE],
				Vector3(mid_p.x, portal_h + 0.28, mid_p.y) + n_out * 0.08,
				d3,
				Vector3.UP,
				n_out,
				pw + 0.44,
				0.56,
				0.16,
				c_st_lo,
				c_st_hi,
				61
			)
			_emit_oriented_box(
				bufs[SURF_LIMESTONE],
				Vector3(mid_p.x, portal_h + 0.78, mid_p.y) + n_out * 0.10,
				d3,
				Vector3.UP,
				n_out,
				pw * 0.62,
				0.44,
				0.18,
				c_st_lo,
				c_st_hi,
				61
			)

			if include_colliders:
				_emit_col_wall_quad(bell_col_faces, p0, p0_in, _FLAGSHIP_FLOOR_Y, portal_h, d3)
				_emit_col_wall_quad(bell_col_faces, p1_in, p1, _FLAGSHIP_FLOOR_Y, portal_h, -d3)
				_emit_col_quad(
					bell_col_faces,
					Vector3(p0_in.x, portal_h, p0_in.y),
					Vector3(p1_in.x, portal_h, p1_in.y),
					Vector3(p1.x, portal_h, p1.y),
					Vector3(p0.x, portal_h, p0.y),
					Vector3.DOWN
				)

		if el > cur_s + 0.02:
			pier_spans.append(Vector2(cur_s, el))

		# Solid corner piers [0, s_start] and [s_end, edge_len] below y = 3.20m
		for sp: Vector2 in pier_spans:
			var pa: Vector2 = a + dir * sp.x
			var pb: Vector2 = a + dir * sp.y
			var pa_in: Vector2 = pa - n2 * wall_t
			var pb_in: Vector2 = pb - n2 * wall_t
			_emit_wall_quad(bufs[SURF_LIMESTONE], pa, pb, _FOUNDATION_Y, 1.15, n_out, c_st_lo, c_st_hi)
			_emit_wall_quad(bufs[SURF_BRICK], pa, pb, 1.15, portal_h, n_out, c_br_lo, c_br_hi)

			var safe_in: Array[Vector2] = _clip_segment_outside_portal_corridors(pa_in, pb_in, portal_corridors, -1, 0.04)
			for si: int in range(0, safe_in.size() - 1, 2):
				_emit_wall_quad(bufs[SURF_LIMESTONE], safe_in[si + 1], safe_in[si], _FLAGSHIP_FLOOR_Y, portal_h, -n_out, c_st_lo, c_st_hi)

			if include_colliders:
				var safe_out: Array[Vector2] = _clip_segment_outside_portal_corridors(pa, pb, portal_corridors, -1, 0.02)
				for so_i: int in range(0, safe_out.size() - 1, 2):
					_emit_col_wall_quad(bell_col_faces, safe_out[so_i], safe_out[so_i + 1], _FOUNDATION_Y, portal_h, n_out)
				for si2: int in range(0, safe_in.size() - 1, 2):
					_emit_col_wall_quad(bell_col_faces, safe_in[si2 + 1], safe_in[si2], _FLAGSHIP_FLOOR_Y, portal_h, -n_out)

		# Inner upper chamber wall (3.20 .. 5.60m) + outer upper base wall (3.20 .. 8.50m) + limestone cornice (8.50 .. 9.00m)
		var in_ea: Vector2 = a - n2 * wall_t
		var in_eb: Vector2 = b - n2 * wall_t
		_emit_wall_quad(bufs[SURF_LIMESTONE], in_eb, in_ea, portal_h, ceil_y, -n_out, c_st_lo, c_st_hi)
		_emit_wall_quad(bufs[SURF_BRICK], a, b, portal_h, 8.45, n_out, c_br_lo, c_br_hi)
		_emit_oriented_box(
			bufs[SURF_LIMESTONE],
			Vector3(0.5 * (a.x + b.x), 8.725, 0.5 * (a.y + b.y)) + n_out * 0.09,
			d3,
			Vector3.UP,
			n_out,
			el + 0.34,
			0.55,
			0.26,
			c_st_lo,
			c_st_hi,
			63
		)
		# Corner limestone buttress quoins on base (0.0 .. 9.0m)
		var c_rad: Vector2 = (a - center_xz).normalized()
		var c_fwd: Vector3 = Vector3(c_rad.x, 0.0, c_rad.y)
		var c_right: Vector3 = Vector3(-c_rad.y, 0.0, c_rad.x)
		_emit_oriented_box(
			bufs[SURF_LIMESTONE],
			Vector3(a.x, 4.35, a.y) + c_fwd * 0.08,
			c_right,
			Vector3.UP,
			c_fwd,
			0.48,
			8.70,
			0.48,
			c_st_lo,
			c_st_hi,
			31
		)

		if include_colliders:
			_emit_col_wall_quad(bell_col_faces, a, b, portal_h, base_top_y, n_out)

	# Cap base top ledge at y = 9.0m
	_emit_polygon_cap(bufs[SURF_LIMESTONE], outer_ring, hole_rings, base_top_y, true, c_st_hi, 0.40)

	# Derive BELL's exact rotated yaw axes from Edge 0 of outer_ring
	var e0_vec: Vector2 = (outer_ring[1] - outer_ring[0]).normalized()
	var base_yaw: float = atan2(e0_vec.y, e0_vec.x)

	# 3. Tapered Neo-Gothic Mid-Shaft (y = 9.0 .. 33.4m) aligned with BELL's base yaw
	_emit_scaled_ring_frustum(bufs[SURF_BRICK], outer_ring, center_xz, 0.86, 0.78, 9.0, 21.0, c_br_lo, c_br_hi)
	_emit_scaled_ring_frustum(bufs[SURF_LIMESTONE], outer_ring, center_xz, 0.83, 0.83, 14.85, 15.20, c_st_lo, c_st_hi)
	_emit_scaled_ring_frustum(bufs[SURF_LIMESTONE], outer_ring, center_xz, 0.81, 0.81, 20.80, 21.25, c_st_lo, c_st_hi)
	_emit_scaled_ring_frustum(bufs[SURF_BRICK], outer_ring, center_xz, 0.78, 0.72, 21.25, 32.80, c_br_lo, c_br_hi)
	_emit_scaled_ring_frustum(bufs[SURF_LIMESTONE], outer_ring, center_xz, 0.77, 0.77, 26.85, 27.20, c_st_lo, c_st_hi)
	# Projecting clock-tier support cornice (32.80 .. 33.40m)
	_emit_scaled_ring_frustum(bufs[SURF_LIMESTONE], outer_ring, center_xz, 0.74, 0.82, 32.80, 33.40, c_st_lo, c_st_hi)
	_emit_polygon_cap(bufs[SURF_LIMESTONE], _scale_ring_around(outer_ring, center_xz, 0.82), hole_rings, 33.40, true, c_st_hi, 0.40)

	# Vertical limestone corner pilasters & recessed dark-slate lancet slits on all 4 mid-shaft faces
	for fi: int in range(4):
		var fa: Vector2 = outer_ring[fi % nv]
		var fb: Vector2 = outer_ring[(fi + 1) % nv]
		var fdir: Vector2 = (fb - fa).normalized()
		var fn2: Vector2 = Vector2(fdir.y, -fdir.x)
		var fn_out: Vector3 = Vector3(fn2.x, 0.0, fn2.y)
		var fd3: Vector3 = Vector3(fdir.x, 0.0, fdir.y)
		var fmid_base: Vector2 = 0.5 * (fa + fb)
		var face_dist_0: float = (fmid_base - center_xz).dot(fn2)

		# Corner pilaster strip along vertex fi
		var vc_dir: Vector2 = fa - center_xz
		_emit_oriented_box(
			bufs[SURF_LIMESTONE],
			Vector3(center_xz.x + vc_dir.x * 0.79, 21.0, center_xz.y + vc_dir.y * 0.79),
			fd3,
			Vector3.UP,
			fn_out,
			0.38,
			23.8,
			0.38,
			c_st_lo,
			c_st_hi,
			15
		)
		# Twin Neo-Gothic vertical lancet slits on upper mid-shaft (y = 22.0 .. 31.6m)
		for slit_s: float in [-0.52, 0.52]:
			var slit_pos2: Vector2 = center_xz + fn2 * (face_dist_0 * 0.75 + 0.02) + fdir * slit_s
			_emit_oriented_box(
				bufs[SURF_SLATE_METAL],
				Vector3(slit_pos2.x, 26.8, slit_pos2.y),
				fd3,
				Vector3.UP,
				fn_out,
				0.34,
				9.2,
				0.08,
				_vc(0.42, 0.34, _SUB_SLATE_METAL),
				_vc(0.68, 0.20, _SUB_SLATE_METAL),
				1
			)

	# 4. 4-Sided Clock Tier (y = 33.4 .. 39.2m) with 4 Glowing Clockfaces (r = 1.35m, 11:58 hands!)
	_emit_scaled_ring_frustum(bufs[SURF_BRICK], outer_ring, center_xz, 0.74, 0.73, 33.40, 38.65, c_br_lo, c_br_hi)
	_emit_scaled_ring_frustum(bufs[SURF_LIMESTONE], outer_ring, center_xz, 0.73, 0.80, 38.65, 39.20, c_st_lo, c_st_hi)
	var ring_39: PackedVector2Array = _scale_ring_around(outer_ring, center_xz, 0.80)
	_emit_polygon_cap(bufs[SURF_LIMESTONE], ring_39, hole_rings, 39.20, true, c_st_hi, 0.40)

	var clock_glow_col: Color = Color(1.0, 0.0, 0.0, _SUB_CLOCK_GLOW)
	var gold_col: Color = _vc(0.94, 0.08, _SUB_GOLD_COPPER)
	for cf_i: int in range(4):
		var ca: Vector2 = outer_ring[cf_i % nv]
		var cb: Vector2 = outer_ring[(cf_i + 1) % nv]
		var cdir: Vector2 = (cb - ca).normalized()
		var cn2: Vector2 = Vector2(cdir.y, -cdir.x)
		var cn_out: Vector3 = Vector3(cn2.x, 0.0, cn2.y)
		var cd3: Vector3 = Vector3(cdir.x, 0.0, cdir.y)
		var face_r: float = (0.5 * (ca + cb) - center_xz).dot(cn2) * 0.735
		var dial_center: Vector3 = Vector3(center_xz.x, 36.30, center_xz.y) + cn_out * face_r

		# Limestone surround ring (r = 1.54m) + glowing dial disc (r = 1.35m, SURF_CLOCK_GLOW) + gold bezel & 11:58 hands
		_emit_vertical_disc(bufs[SURF_LIMESTONE], dial_center + cn_out * 0.06, cd3, Vector3.UP, cn_out, 1.54, 16, c_st_hi)
		_emit_vertical_disc(bufs[SURF_CLOCK_GLOW], dial_center + cn_out * 0.10, cd3, Vector3.UP, cn_out, 1.35, 16, clock_glow_col)
		_emit_vertical_annulus(bufs[SURF_GOLD_COPPER], dial_center + cn_out * 0.12, cd3, Vector3.UP, cn_out, 1.30, 1.42, 16, gold_col)

		# Center boss + Hour hand (~11:58 -> -5 deg from +UP) + Minute hand (~58m -> -12 deg from +UP)
		_emit_oriented_box(bufs[SURF_GOLD_COPPER], dial_center + cn_out * 0.14, cd3, Vector3.UP, cn_out, 0.18, 0.18, 0.06, gold_col, gold_col, 31)
		var h_ang: float = deg_to_rad(6.0)
		var h_dir: Vector3 = (Vector3.UP * cos(h_ang) - cd3 * sin(h_ang)).normalized()
		var h_perp: Vector3 = cn_out.cross(h_dir).normalized()
		_emit_oriented_box(bufs[SURF_GOLD_COPPER], dial_center + cn_out * 0.14 + h_dir * 0.36, h_perp, h_dir, cn_out, 0.09, 0.78, 0.05, gold_col, gold_col, 31)

		var m_ang: float = deg_to_rad(12.0)
		var m_dir: Vector3 = (Vector3.UP * cos(m_ang) - cd3 * sin(m_ang)).normalized()
		var m_perp: Vector3 = cn_out.cross(m_dir).normalized()
		_emit_oriented_box(bufs[SURF_GOLD_COPPER], dial_center + cn_out * 0.15 + m_dir * 0.50, m_perp, m_dir, cn_out, 0.065, 1.08, 0.05, gold_col, gold_col, 31)

	# 5. Open 4-Pier Gothic Belfry (y = 39.2 .. 45.2m) housing 4 Bronze Carillon Bells (SURF_GOLD_COPPER)
	var belfry_e0: Vector3 = Vector3(e0_vec.x, 0.0, e0_vec.y)
	var belfry_n0: Vector3 = Vector3(e0_vec.y, 0.0, -e0_vec.x)
	for pi: int in range(4):
		var corner_v2: Vector2 = center_xz + (outer_ring[pi % nv] - center_xz) * 0.64
		_emit_oriented_box(
			bufs[SURF_BRICK],
			Vector3(corner_v2.x, 41.70, corner_v2.y),
			belfry_e0,
			Vector3.UP,
			belfry_n0,
			0.78,
			5.00,
			0.78,
			c_br_lo,
			c_br_hi,
			15
		)
		_emit_oriented_box(
			bufs[SURF_LIMESTONE],
			Vector3(corner_v2.x, 44.35, corner_v2.y),
			belfry_e0,
			Vector3.UP,
			belfry_n0,
			0.88,
			0.50,
			0.88,
			c_st_lo,
			c_st_hi,
			63
		)

		# Bronze carillon bell #pi suspended inside open belfry
		var bell_off2: Vector2 = center_xz + (outer_ring[pi % nv] - center_xz) * 0.24
		_emit_tapered_prism_y(bufs[SURF_GOLD_COPPER], bell_off2, 0.46, 0.24, 40.35, 41.35, 8, base_yaw, _vc(0.76, 0.18, _SUB_GOLD_COPPER), gold_col, true)
		_emit_tapered_prism_y(bufs[SURF_GOLD_COPPER], bell_off2, 0.62, 0.46, 40.05, 40.35, 8, base_yaw, _vc(0.72, 0.20, _SUB_GOLD_COPPER), gold_col, false)
		_emit_oriented_box(bufs[SURF_SLATE_METAL], Vector3(bell_off2.x, 42.35, bell_off2.y), belfry_e0, Vector3.UP, belfry_n0, 0.14, 2.0, 0.14, _vc(0.60, 0.26, _SUB_SLATE_METAL), _vc(0.84, 0.14, _SUB_SLATE_METAL), 15)

	# Belfry Gothic arch lintel entablature (44.50 .. 45.20m)
	_emit_scaled_ring_frustum(bufs[SURF_LIMESTONE], outer_ring, center_xz, 0.72, 0.76, 44.50, 45.20, c_st_lo, c_st_hi)
	_emit_polygon_cap(bufs[SURF_LIMESTONE], _scale_ring_around(outer_ring, center_xz, 0.76), hole_rings, 45.20, true, c_st_hi, 0.40)

	# 6. Stepped Neo-Gothic Limestone & Copper/Gold Spire (45.2 .. 50.8m) + Singularity Eye Ring (51.0m)
	_emit_tapered_prism_y(bufs[SURF_LIMESTONE], center_xz, 1.85, 1.42, 45.20, 46.80, 8, base_yaw, c_st_lo, c_st_hi, true)
	_emit_tapered_prism_y(bufs[SURF_GOLD_COPPER], center_xz, 1.38, 0.28, 46.80, 50.80, 8, base_yaw, _vc(0.80, 0.16, _SUB_GOLD_COPPER), gold_col, true)

	# Panopticon Singularity Eye ring & glowing iris core centered at y = 51.0m!
	_emit_tapered_prism_y(bufs[SURF_GOLD_COPPER], center_xz, 0.62, 0.62, 50.65, 51.35, 8, base_yaw, gold_col, gold_col, true)
	_emit_tapered_prism_y(bufs[SURF_CLOCK_GLOW], center_xz, 0.42, 0.16, 50.70, 51.32, 8, base_yaw, clock_glow_col, clock_glow_col, true)

	# 7. Solid upper-shaft Jolt collider (y = 5.60 .. 50.8m) keeping y = 0.02 .. 3.20m 100% open!
	if include_colliders:
		var col_shaft_bot: PackedVector2Array = _scale_ring_around(outer_ring, center_xz, 0.84)
		var col_shaft_top: PackedVector2Array = _scale_ring_around(outer_ring, center_xz, 0.72)
		_emit_col_polygon_cap(bell_col_faces, col_shaft_bot, hole_rings, ceil_y, false)
		_emit_col_ring_frustum(bell_col_faces, outer_ring, center_xz, 0.84, 0.72, ceil_y, 45.20)
		_emit_col_ring_frustum(bell_col_faces, outer_ring, center_xz, 0.56, 0.12, 45.20, 50.80)
		_emit_col_polygon_cap(bell_col_faces, col_shaft_top, hole_rings, 45.20, true)
		_append_filtered_flagship_col_faces(col_faces, bell_col_faces, portal_corridors)

	# 8. Attach child Node3D "BellTowerHero" with "Socket_PanopticonEye" at local (0.0, 51.0, 0.0)
	if is_instance_valid(root):
		var hero_root: Node3D = Node3D.new()
		hero_root.name = "BellTowerHero"
		hero_root.position = Vector3(center_xz.x, 0.0, center_xz.y)
		hero_root.rotation = Vector3.ZERO
		hero_root.scale = Vector3.ONE

		var eye_socket: Marker3D = Marker3D.new()
		eye_socket.name = "Socket_PanopticonEye"
		eye_socket.position = Vector3(0.0, 51.0, 0.0)
		eye_socket.scale = Vector3.ONE
		hero_root.add_child(eye_socket)

		var crown_glb: Node3D = _instantiate_sanitized_hero_glb(_BELL_CROWN_GLB_PATH, true)
		if is_instance_valid(crown_glb) and crown_glb is Node3D:
			crown_glb.name = "TowerCrownHeroVisual"
			crown_glb.position = Vector3(0.0, 33.40, 0.0)
			crown_glb.rotation = Vector3.ZERO
			crown_glb.scale = Vector3.ONE
			hero_root.add_child(crown_glb)

		root.add_child(hero_root)


static func _scale_ring_around(ring: PackedVector2Array, center: Vector2, scale_f: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	out.resize(ring.size())
	for i: int in range(ring.size()):
		out[i] = center + (ring[i] - center) * scale_f
	return out


static func _emit_scaled_ring_frustum(
	buf: _SurfBuf,
	base_ring: PackedVector2Array,
	center: Vector2,
	s_bot: float,
	s_top: float,
	y_bot: float,
	y_top: float,
	c_bot: Color,
	c_top: Color
) -> void:
	var n: int = base_ring.size()
	if n < 3 or y_top - y_bot <= 0.005:
		return
	for i: int in range(n):
		var ni: int = (i + 1) % n
		var b0: Vector2 = center + (base_ring[i] - center) * s_bot
		var b1: Vector2 = center + (base_ring[ni] - center) * s_bot
		var t1: Vector2 = center + (base_ring[ni] - center) * s_top
		var t0: Vector2 = center + (base_ring[i] - center) * s_top
		var ed: Vector2 = (base_ring[ni] - base_ring[i]).normalized()
		var n_out: Vector3 = Vector3(ed.y, 0.0, -ed.x)
		var w: float = b0.distance_to(b1)
		var h: float = y_top - y_bot
		_emit_quad_safe(
			buf,
			Vector3(b0.x, y_bot, b0.y), Vector2(0.0, 0.0), c_bot,
			Vector3(b1.x, y_bot, b1.y), Vector2(w, 0.0), c_bot,
			Vector3(t1.x, y_top, t1.y), Vector2(w, h), c_top,
			Vector3(t0.x, y_top, t0.y), Vector2(0.0, h), c_top,
			n_out
		)


static func _emit_col_ring_frustum(
	col_faces: PackedVector3Array,
	base_ring: PackedVector2Array,
	center: Vector2,
	s_bot: float,
	s_top: float,
	y_bot: float,
	y_top: float
) -> void:
	var n: int = base_ring.size()
	for i: int in range(n):
		var ni: int = (i + 1) % n
		var b0: Vector2 = center + (base_ring[i] - center) * s_bot
		var b1: Vector2 = center + (base_ring[ni] - center) * s_bot
		var t1: Vector2 = center + (base_ring[ni] - center) * s_top
		var t0: Vector2 = center + (base_ring[i] - center) * s_top
		var ed: Vector2 = (base_ring[ni] - base_ring[i]).normalized()
		var n_out: Vector3 = Vector3(ed.y, 0.0, -ed.x)
		_emit_col_quad(
			col_faces,
			Vector3(b0.x, y_bot, b0.y),
			Vector3(b1.x, y_bot, b1.y),
			Vector3(t1.x, y_top, t1.y),
			Vector3(t0.x, y_top, t0.y),
			n_out
		)


static func _emit_tapered_prism_y(
	buf: _SurfBuf,
	center_xz: Vector2,
	r_bot: float,
	r_top: float,
	y_bot: float,
	y_top: float,
	sides: int,
	yaw_offset: float,
	c_bot: Color,
	c_top: Color,
	cap_top: bool
) -> void:
	if sides < 3 or y_top - y_bot <= 0.005:
		return
	var top_ring: PackedVector2Array = PackedVector2Array()
	for i: int in range(sides):
		# Positive signed_area_xz ring: angle increases from 0 -> TAU
		var a0: float = yaw_offset + TAU * float(i) / float(sides)
		var a1: float = yaw_offset + TAU * float(i + 1) / float(sides)
		var u0: Vector2 = Vector2(cos(a0), sin(a0))
		var u1: Vector2 = Vector2(cos(a1), sin(a1))
		var p00: Vector2 = center_xz + u0 * r_bot
		var p10: Vector2 = center_xz + u1 * r_bot
		var p11: Vector2 = center_xz + u1 * r_top
		var p01: Vector2 = center_xz + u0 * r_top
		top_ring.append(p01)
		var umid: Vector2 = 0.5 * (u0 + u1)
		var exp_n: Vector3 = Vector3(umid.x, 0.15, umid.y).normalized()
		_emit_quad_safe(
			buf,
			Vector3(p00.x, y_bot, p00.y), Vector2(0.0, 0.0), c_bot,
			Vector3(p10.x, y_bot, p10.y), Vector2(1.0, 0.0), c_bot,
			Vector3(p11.x, y_top, p11.y), Vector2(1.0, 1.0), c_top,
			Vector3(p01.x, y_top, p01.y), Vector2(0.0, 1.0), c_top,
			exp_n
		)
	if cap_top and r_top > 0.02:
		var empty_h: Array[PackedVector2Array] = []
		_emit_polygon_cap(buf, top_ring, empty_h, y_top, true, c_top, 0.50)


static func _emit_vertical_disc(
	buf: _SurfBuf,
	center: Vector3,
	right: Vector3,
	up: Vector3,
	normal_out: Vector3,
	radius: float,
	segs: int,
	col: Color
) -> void:
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0: Vector3 = center + right * (cos(a0) * radius) + up * (sin(a0) * radius)
		var p1: Vector3 = center + right * (cos(a1) * radius) + up * (sin(a1) * radius)
		_emit_tri_safe(
			buf,
			center, Vector2(0.5, 0.5), col,
			p0, Vector2(0.5 + 0.5 * cos(a0), 0.5 + 0.5 * sin(a0)), col,
			p1, Vector2(0.5 + 0.5 * cos(a1), 0.5 + 0.5 * sin(a1)), col,
			normal_out
		)


static func _emit_vertical_annulus(
	buf: _SurfBuf,
	center: Vector3,
	right: Vector3,
	up: Vector3,
	normal_out: Vector3,
	r_in: float,
	r_out: float,
	segs: int,
	col: Color
) -> void:
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var d0: Vector3 = right * cos(a0) + up * sin(a0)
		var d1: Vector3 = right * cos(a1) + up * sin(a1)
		_emit_quad_safe(
			buf,
			center + d0 * r_in, Vector2(0.0, 0.0), col,
			center + d1 * r_in, Vector2(1.0, 0.0), col,
			center + d1 * r_out, Vector2(1.0, 1.0), col,
			center + d0 * r_out, Vector2(0.0, 1.0), col,
			normal_out
		)


# ==============================================================================
# 8. Chunk ArrayOccluder3D, Rooftop HVAC Scatter & Safe Typed Extractors
# ==============================================================================

static func _emit_building_occluder(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	material_hint: String,
	short_code: String,
	height_m: float,
	eave_y: float,
	min_height_m: float,
	is_flagship: bool,
	is_garage: bool,
	occ_verts: PackedVector3Array,
	occ_indices: PackedInt32Array
) -> void:
	if material_hint == "brick_glass_curtain" or short_code == "BELL" or height_m < 4.5 or is_garage:
		return

	var y0: float = 3.60 if is_flagship else maxf(0.10, min_height_m + 0.10)
	var y1: float = eave_y - 0.35
	if y1 - y0 < 0.60:
		return

	var occ_islands: Array[Dictionary] = _deflate_polygon_with_holes(outer_ring, hole_rings, 0.45, 1.20)
	for isl: Dictionary in occ_islands:
		var o_out: PackedVector2Array = isl["outer"] as PackedVector2Array
		var o_holes: Array[PackedVector2Array] = isl["holes"] as Array[PackedVector2Array]
		var rings: Array[PackedVector2Array] = [o_out]
		for oh: PackedVector2Array in o_holes:
			rings.append(oh)

		for r: PackedVector2Array in rings:
			var nv: int = r.size()
			for i: int in range(nv):
				var a: Vector2 = r[i]
				var b: Vector2 = r[(i + 1) % nv]
				var ab: Vector2 = b - a
				var el: float = ab.length()
				if el <= 0.05:
					continue
				var dir: Vector2 = ab / el
				var n_out: Vector3 = Vector3(dir.y, 0.0, -dir.x)
				var v00: Vector3 = Vector3(a.x, y0, a.y)
				var v10: Vector3 = Vector3(b.x, y0, b.y)
				var v11: Vector3 = Vector3(b.x, y1, b.y)
				var v01: Vector3 = Vector3(a.x, y1, a.y)
				_emit_occ_tri(occ_verts, occ_indices, v00, v10, v11, n_out)
				_emit_occ_tri(occ_verts, occ_indices, v00, v11, v01, n_out)

		# Top cap (+Y normal)
		var bridged: PackedVector2Array = OsmCampusLoaderScript.bridge_holes_for_triangulation(o_out, o_holes)
		var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(bridged)
		var tc: int = tri_idx.size()
		for t: int in range(0, tc - 2, 3):
			var p0: Vector2 = bridged[tri_idx[t]]
			var p1: Vector2 = bridged[tri_idx[t + 1]]
			var p2: Vector2 = bridged[tri_idx[t + 2]]
			_emit_occ_tri(
				occ_verts,
				occ_indices,
				Vector3(p0.x, y1, p0.y),
				Vector3(p1.x, y1, p1.y),
				Vector3(p2.x, y1, p2.y),
				Vector3.UP
			)


static func _scatter_rooftop_hvac(
	outer_ring: PackedVector2Array,
	hole_rings: Array[PackedVector2Array],
	aabb_xz: Rect2,
	center_xz: Vector2,
	area_m2: float,
	y_roof: float,
	b_idx: int,
	hvac_xforms: Array[Transform3D]
) -> void:
	var target_count: int = clampi(int(floorf(area_m2 / 900.0)) + 1, 1, 4)
	var axes: Dictionary = _compute_principal_axes(outer_ring)
	var dir_long: Vector2 = axes["dir_long"] as Vector2
	var base_yaw: float = atan2(dir_long.x, dir_long.y)

	var placed: Array[Vector2] = []
	for cand_i: int in range(16):
		if placed.size() >= target_count:
			break
		var cand_pt: Vector2
		if cand_i == 0:
			cand_pt = center_xz
		else:
			var h1: int = ((b_idx * 73 + cand_i * 37 + 11) & 0x7FFFFFFF) % 1000
			var h2: int = ((b_idx * 131 + cand_i * 59 + 23) & 0x7FFFFFFF) % 1000
			var fx: float = 0.16 + 0.68 * (float(h1) / 1000.0)
			var fz: float = 0.16 + 0.68 * (float(h2) / 1000.0)
			cand_pt = Vector2(
				aabb_xz.position.x + aabb_xz.size.x * fx,
				aabb_xz.position.y + aabb_xz.size.y * fz
			)

		if not OsmCampusLoaderScript.is_point_inside_polygon_xz(cand_pt, outer_ring, hole_rings):
			continue
		if _min_distance_to_rings(cand_pt, outer_ring, hole_rings) < 4.0:
			continue

		var too_close: bool = false
		for prev: Vector2 in placed:
			if prev.distance_squared_to(cand_pt) < 81.0:
				too_close = true
				break
		if too_close:
			continue

		placed.append(cand_pt)
		var yaw: float = base_yaw + (PI * 0.5 if ((b_idx + cand_i) % 2) == 1 else 0.0)
		var rot: Basis = Basis(Vector3.UP, yaw)
		hvac_xforms.append(Transform3D(rot, Vector3(cand_pt.x, y_roof + 0.02, cand_pt.y)))


static func _normalize_building_spec(raw: Dictionary, local_origin_xz: Vector2) -> Dictionary:
	var raw_outer_var: Variant = raw.get("outer_ring", null)
	if raw_outer_var == null:
		raw_outer_var = raw.get("footprint_xz", [])
	var outer_world: PackedVector2Array = _clean_ring_2d(_to_packed_vec2(raw_outer_var), 0.015)
	if outer_world.size() < 3:
		return {}
	if OsmCampusLoaderScript.signed_area_xz(outer_world) < 0.0:
		outer_world.reverse()

	var outer_local: PackedVector2Array = PackedVector2Array()
	outer_local.resize(outer_world.size())
	var min_x: float = INF
	var max_x: float = -INF
	var min_z: float = INF
	var max_z: float = -INF
	for i: int in range(outer_world.size()):
		var lp: Vector2 = outer_world[i] - local_origin_xz
		outer_local[i] = lp
		min_x = minf(min_x, lp.x)
		max_x = maxf(max_x, lp.x)
		min_z = minf(min_z, lp.y)
		max_z = maxf(max_z, lp.y)

	var aabb_local: Rect2 = Rect2(Vector2(min_x, min_z), Vector2(maxf(0.1, max_x - min_x), maxf(0.1, max_z - min_z)))

	var hole_rings_local: Array[PackedVector2Array] = []
	var holes_area_sum: float = 0.0
	var raw_holes_var: Variant = raw.get("hole_rings", null)
	if raw_holes_var == null:
		raw_holes_var = raw.get("holes_xz", [])
	if typeof(raw_holes_var) == TYPE_ARRAY:
		var h_arr: Array = raw_holes_var as Array
		for h_item: Variant in h_arr:
			var h_world: PackedVector2Array = _clean_ring_2d(_to_packed_vec2(h_item), 0.015)
			if h_world.size() < 3:
				continue
			var ha: float = OsmCampusLoaderScript.signed_area_xz(h_world)
			if absf(ha) <= 1e-4:
				continue
			if ha > 0.0:
				h_world.reverse()
			holes_area_sum += absf(ha)
			var h_loc: PackedVector2Array = PackedVector2Array()
			h_loc.resize(h_world.size())
			for hi: int in range(h_world.size()):
				h_loc[hi] = h_world[hi] - local_origin_xz
			hole_rings_local.append(h_loc)

	var center_world: Vector2 = _get_building_center_xz(raw)
	if not raw.has("center_vec2") and not raw.has("centroid_xz") and not raw.has("center_xz"):
		center_world = aabb_local.get_center() + local_origin_xz
	var center_local: Vector2 = center_world - local_origin_xz

	var calc_area: float = maxf(1.0, absf(OsmCampusLoaderScript.signed_area_xz(outer_local)) - holes_area_sum)
	var area_m2: float = _to_float(raw.get("area_m2", calc_area), calc_area)
	if area_m2 <= 0.1:
		area_m2 = calc_area

	var levels: int = maxi(1, _to_int(raw.get("levels", 0), 0))
	var default_h: float = maxf(4.0, float(levels) * 3.8)
	var height_m: float = maxf(2.4, _to_float(raw.get("height_m", default_h), default_h))
	if not raw.has("levels") or _to_int(raw.get("levels", 0), 0) <= 0:
		levels = maxi(1, int(roundf(height_m / 3.8)))
	var min_height_m: float = maxf(0.0, _to_float(raw.get("min_height_m", 0.0), 0.0))
	if min_height_m >= height_m - 1.5:
		min_height_m = 0.0

	var short_code: String = _to_str(raw.get("short_code", ""), "").strip_edges().to_upper()
	var roof_shape: String = _to_str(raw.get("roof_shape", "flat_parapet"), "flat_parapet").strip_edges().to_lower()
	var material_hint: String = _to_str(raw.get("material_hint", "red_brick_limestone"), "red_brick_limestone").strip_edges().to_lower()
	var category: String = _to_str(raw.get("category", "academic"), "academic").strip_edges().to_lower()

	var portals_local: Array[Dictionary] = []
	var raw_portals_var: Variant = raw.get("portals", [])
	if typeof(raw_portals_var) == TYPE_ARRAY:
		var p_arr: Array = raw_portals_var as Array
		for p_var: Variant in p_arr:
			if typeof(p_var) != TYPE_DICTIONARY:
				continue
			var p_raw: Dictionary = p_var as Dictionary
			var p_loc: Dictionary = p_raw.duplicate(false)
			var ea: Vector2 = _to_vec2(p_raw.get("edge_a", Vector2.ZERO), Vector2.ZERO) - local_origin_xz
			var eb: Vector2 = _to_vec2(p_raw.get("edge_b", Vector2.ZERO), Vector2.ZERO) - local_origin_xz
			var wp: Vector3 = _to_vec3(p_raw.get("world_pos", Vector3.ZERO), Vector3.ZERO) - Vector3(local_origin_xz.x, 0.0, local_origin_xz.y)
			var onorm: Vector3 = _to_vec3(p_raw.get("outward_normal", Vector3.BACK), Vector3.BACK)
			p_loc["edge_a"] = ea
			p_loc["edge_b"] = eb
			p_loc["world_pos"] = wp
			p_loc["outward_normal"] = onorm
			portals_local.append(p_loc)

	var is_flagship: bool = _to_bool(raw.get("is_flagship_walkable", false), false) or (not portals_local.is_empty())

	return {
		"id": _to_str(raw.get("id", ""), ""),
		"name": _to_str(raw.get("name", ""), ""),
		"short_code": short_code,
		"category": category,
		"levels": levels,
		"height_m": height_m,
		"min_height_m": min_height_m,
		"roof_shape": roof_shape,
		"material_hint": material_hint,
		"area_m2": area_m2,
		"center_xz": center_local,
		"aabb_xz": aabb_local,
		"outer_ring": outer_local,
		"hole_rings": hole_rings_local,
		"is_flagship_walkable": is_flagship,
		"portals": portals_local,
	}


static func _compare_portal_s_center(a: Dictionary, b: Dictionary) -> bool:
	var sa: float = _to_float(a.get("s_center", 0.0), 0.0)
	var sb: float = _to_float(b.get("s_center", 0.0), 0.0)
	return sa < sb


static func _get_building_unique_key(bldg: Dictionary, fallback_idx: int) -> String:
	var bid: String = _to_str(bldg.get("id", ""), "").strip_edges()
	if not bid.is_empty():
		return bid
	var sc: String = _to_str(bldg.get("short_code", ""), "").strip_edges()
	if not sc.is_empty():
		return "code:" + sc
	return "idx:%d" % fallback_idx


static func _get_building_center_xz(bldg: Dictionary) -> Vector2:
	if bldg.has("center_vec2"):
		return _to_vec2(bldg.get("center_vec2", Vector2.ZERO), Vector2.ZERO)
	if bldg.has("centroid_xz"):
		return _to_vec2(bldg.get("centroid_xz", Vector2.ZERO), Vector2.ZERO)
	if bldg.has("center_xz"):
		return _to_vec2(bldg.get("center_xz", Vector2.ZERO), Vector2.ZERO)
	if bldg.has("aabb_xz"):
		var r_var: Variant = bldg.get("aabb_xz", Rect2())
		if typeof(r_var) == TYPE_RECT2:
			return (r_var as Rect2).get_center()
	var ring: PackedVector2Array = _to_packed_vec2(bldg.get("outer_ring", bldg.get("footprint_xz", [])))
	if not ring.is_empty():
		var sum_v: Vector2 = Vector2.ZERO
		for p: Vector2 in ring:
			sum_v += p
		return sum_v / float(ring.size())
	return Vector2.ZERO


static func _extract_dict_array(raw_var: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw_var) == TYPE_ARRAY:
		var arr: Array = raw_var as Array
		for item: Variant in arr:
			if typeof(item) == TYPE_DICTIONARY:
				out.append(item as Dictionary)
	return out


static func _to_packed_vec2(raw_var: Variant) -> PackedVector2Array:
	if typeof(raw_var) == TYPE_PACKED_VECTOR2_ARRAY:
		return (raw_var as PackedVector2Array).duplicate()
	var out: PackedVector2Array = PackedVector2Array()
	if typeof(raw_var) == TYPE_ARRAY:
		var arr: Array = raw_var as Array
		for item: Variant in arr:
			if typeof(item) == TYPE_VECTOR2:
				out.append(item as Vector2)
			elif typeof(item) == TYPE_ARRAY:
				var pair: Array = item as Array
				if pair.size() >= 2:
					out.append(Vector2(_to_float(pair[0], 0.0), _to_float(pair[1], 0.0)))
	return out


static func _to_vec2(val: Variant, fallback: Vector2) -> Vector2:
	if typeof(val) == TYPE_VECTOR2:
		var v: Vector2 = val as Vector2
		return v if v.is_finite() else fallback
	if typeof(val) == TYPE_VECTOR3:
		var v3: Vector3 = val as Vector3
		var c2: Vector2 = Vector2(v3.x, v3.z)
		return c2 if c2.is_finite() else fallback
	if typeof(val) == TYPE_ARRAY:
		var arr: Array = val as Array
		if arr.size() >= 2:
			return Vector2(_to_float(arr[0], fallback.x), _to_float(arr[1], fallback.y))
	return fallback


static func _to_vec3(val: Variant, fallback: Vector3) -> Vector3:
	if typeof(val) == TYPE_VECTOR3:
		var v: Vector3 = val as Vector3
		return v if v.is_finite() else fallback
	if typeof(val) == TYPE_ARRAY:
		var arr: Array = val as Array
		if arr.size() >= 3:
			return Vector3(_to_float(arr[0], fallback.x), _to_float(arr[1], fallback.y), _to_float(arr[2], fallback.z))
	return fallback


static func _to_float(val: Variant, fallback: float) -> float:
	var t: int = typeof(val)
	if t == TYPE_FLOAT:
		var f: float = val as float
		return f if is_finite(f) else fallback
	if t == TYPE_INT:
		return float(val as int)
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var s: String = String(val).strip_edges()
		if s.is_valid_float():
			var sf: float = s.to_float()
			return sf if is_finite(sf) else fallback
	return fallback


static func _to_int(val: Variant, fallback: int) -> int:
	var t: int = typeof(val)
	if t == TYPE_INT:
		return val as int
	if t == TYPE_FLOAT:
		var f: float = val as float
		return int(roundf(f)) if is_finite(f) else fallback
	if t == TYPE_STRING or t == TYPE_STRING_NAME:
		var s: String = String(val).strip_edges()
		if s.is_valid_int():
			return s.to_int()
	return fallback


static func _to_bool(val: Variant, fallback: bool) -> bool:
	var t: int = typeof(val)
	if t == TYPE_BOOL:
		return val as bool
	if t == TYPE_INT:
		return (val as int) != 0
	return fallback


static func _to_str(val: Variant, fallback: String) -> String:
	if val == null:
		return fallback
	var t: int = typeof(val)
	if t == TYPE_STRING:
		return val as String
	if t == TYPE_STRING_NAME:
		return String(val as StringName)
	return str(val)


# ==============================================================================
# 9. Styled Building Kit (MAP buildings worker)
#    Terrain snapping (foundation skirt from ground_min_y - 0.4, floor at base_y), per-style procedural
#    facades & roofs (academic brick, collegiate gothic, mid-century, modern glass, dorm towers, houses,
#    apartments, open-deck garages, athletic, industrial, hangar, greenhouse, church, commercial, utility, shed),
#    deterministic per-building variation (seed = OSM id), procedural rooftop HVAC and the landmark registry hook.
#    All styled geometry lands in surface slots 8..14 (materials/BuildingMaterials.gd, shaders/building_*).
# ==============================================================================

const _GOTHIC_DORM_DETAIL: String = "dorm_quad_gothic"


static func _sc(idx: int, tint: float) -> float:
	var q: int = clampi(idx, 0, 7) * 32 + clampi(int(roundf(clampf(tint, 0.0, 1.0) * 31.0)), 0, 31)
	return float(q) / 255.0


static func _h01(seed: int, salt: int) -> float:
	var h: int = (seed & 0x7FFFFFFF) * 73856093 + (salt & 0xFFFFFF) * 19349663 + 83492791
	h = (h ^ (h >> 13)) & 0xFFFFFFFF
	h = (h * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777215.0


static func _pick_w(seed: int, salt: int, weights: Array) -> int:
	var total: float = 0.0
	for w: Variant in weights:
		total += float(w)
	var r: float = _h01(seed, salt) * total
	for k: int in range(weights.size()):
		r -= float(weights[k])
		if r <= 0.0:
			return k
	return weights.size() - 1


static func _bseed(raw: Dictionary) -> int:
	var bid: String = _to_str(raw.get("id", ""), "")
	if bid.is_empty():
		var c: Vector2 = _get_building_center_xz(raw)
		bid = "%d_%d" % [int(c.x * 10.0), int(c.y * 10.0)]
	return bid.hash() & 0x7FFFFFFF


static func _raw_tags(raw: Dictionary) -> Dictionary:
	var t: Variant = raw.get("tags_min", null)
	if typeof(t) == TYPE_DICTIONARY:
		return t as Dictionary
	t = raw.get("tags", null)
	if typeof(t) == TYPE_DICTIONARY:
		return t as Dictionary
	return {}


## Per-OSM-id accuracy overrides (core-campus pass vs .tools/purdue_ref + landmarks.md). "style" replaces the
## resolved style; every other key overwrites the generated profile value (after OSM tag overrides).
## wall_slot values are the SURF_S_* consts declared at the top of this file.
const ID_OVERRIDES := {
	# glass + metal (newer buildings)
	"way/117146492": {"style": "modern_glass", "curtain_frac": 0.85, "curtain_idx": 4},                 # Hall of Data Science and AI
	"way/860822250": {"style": "modern_glass", "curtain_frac": 0.72, "curtain_idx": 4},                 # Dudley & Lambertus
	"way/301932787": {"style": "modern_glass", "curtain_frac": 0.8, "curtain_idx": 2},                  # Wang Hall
	"way/693624339": {"style": "modern_glass", "curtain_frac": 0.88, "curtain_idx": 0},
	# France A. Cordova Recreational Sports Center (CoRec; ref corec_1.jpg): light Indiana limestone piers, big clear
	# curtain-wall bays between them, thin flat roof edge
	"way/128488703": {"style": "modern_glass", "wall_slot": SURF_S_STONE, "wall_idx": 0, "wall_a": 0.0, "trim_idx": 0, "plinth_idx": 0, "curtain_frac": 0.55, "curtain_idx": 4, "parapet_h": 0.6, "ribbon": false},                 # Flex Lab
	# red/brown brick + limestone trim (OSM-derived style said glass/precast)
	"way/866802210": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.22, "trim_idx": 0},   # Chaney-Hale Hall of Science
	"way/117396614": {"style": "midcentury", "wall_slot": SURF_S_BRICK, "wall_idx": 0, "trim_idx": 0},              # Lilly Hall
	"way/159752222": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.0, "ribbon": false, "trim_idx": 0},    # Lawson CS
	"way/117146480": {"style": "academic_brick", "wall_idx": 0},                                        # Brown Lab of Chemistry
	"way/158307858": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.15},                  # MSEE
	"way/117147167": {"style": "academic_brick", "wall_idx": 3},                                        # Schleman Hall
	"way/117396593": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.35},                  # Rawls Hall
	"way/158307860": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.3},                   # Brown Family Hall of ECE
	"way/117396626": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.3},                   # Dauch Alumni Center
	"way/117396622": {"style": "academic_brick", "wall_idx": 2, "curtain_frac": 0.3},                   # Jischke Hall of BME
	"way/520127811": {"style": "academic_brick", "wall_idx": 0, "curtain_frac": 0.35},                  # Drug Discovery Facility
	"way/886348186": {"style": "academic_brick", "wall_idx": 2, "curtain_frac": 0.3},                   # Lyles-Porter Hall
	"way/117146484": {"style": "midcentury", "wall_slot": SURF_S_BRICK, "wall_idx": 0, "trim_idx": 0},              # Stewart Center
	# University Hall (1877, oldest on campus; .tools/purdue_ref/images/university_hall_1.jpg): orange-red brick, limestone base + segmental lintels + bracketed cornice, tall Victorian storeys, slate hip roof, centred wood entrance
	"way/158307901": {"style": "academic_brick", "wall_slot": SURF_S_BRICK, "wall_idx": 0, "wall_a": 0.0, "lintels": true, "sills": true, "belt": true, "cornice": true, "trim_idx": 0, "plinth_idx": 0, "plinth_h": 1.6, "story_h": 4.6, "gf_h": 4.8, "win_wf": 0.4, "win_pat": 1, "roof_kind": "hip", "pitch": 0.55, "overhang": 0.45, "roof_idx": 0, "roof_tint": 0.15, "door": "wood", "hvac": 0.0, "curtain_frac": 0.0, "front_tower": true, "front_n": Vector2(-1.0, 0.0)},
	"way/117146487": {"wall_slot": SURF_S_BRICK, "wall_idx": 3},                                                   # Knoy Hall
	"way/117147170": {"wall_slot": SURF_S_BRICK, "wall_idx": 0},                                                   # Potter
	"way/74340895": {"wall_slot": SURF_S_BRICK, "wall_idx": 0},                                                    # Physics
	"way/117146497": {"wall_slot": SURF_S_BRICK, "wall_idx": 0},                                                   # Forney
	"way/117146495": {"wall_slot": SURF_S_BRICK, "wall_idx": 3},                                                   # Hampton Hall
	"way/117146489": {"wall_slot": SURF_S_BRICK, "wall_idx": 0, "trim_idx": 0},                                    # Wetherill
	"way/117396581": {"wall_slot": SURF_S_BRICK, "wall_idx": 3},                                                   # Young Hall
	# Hawkins Hall (14-storey brick slab on a two-wing footprint): limestone base storey, stone belt/lintels, tighter bays
	"way/117396585": {"trim_idx": 0, "lintels": true, "belt": true, "plinth_idx": 0, "plinth_h": 3.4, "bay_w": 2.3, "win_wf": 0.56, "win_h": 1.6, "parapet_h": 1.2, "coping_idx": 0, "penthouse": true},
	# Cary Quadrangle: every wing has the red-brown clay tile roof (ref cary_quad_1/2.jpg), not a mix of slate and tile
	# Windsor Halls (ref windsor_1.jpg): red brick, grey slate, stone-coped Tudor wall gables + stone window surrounds
	"way/128488698": {"trim_idx": 0, "tudor": true, "win_surround": true},
	"way/75498142": {"roof_idx": 1, "roof_tint": 0.55, "trim_idx": 0, "tudor": true, "win_surround": true},   # Cary Quadrangle CQNE
	"way/75498144": {"roof_idx": 1, "roof_tint": 0.55, "trim_idx": 0, "tudor": true, "win_surround": true, "h_cap": 17.0, "lv_cap": 4, "roof_hw": 6.2, "gatehouse": {"c": Vector2(-330.2, -523.62), "ref": Vector2(-415.84, -538.67), "n": Vector2(-0.027, 1.0)}},   # Cary Quadrangle CQS (twin-tower gatehouse, cary_quad_1.jpg)
	"way/75498145": {"roof_idx": 1, "roof_tint": 0.55, "trim_idx": 0, "tudor": true, "win_surround": true},   # Cary Quadrangle CQE
	"way/75498147": {"roof_idx": 1, "roof_tint": 0.55, "trim_idx": 0, "tudor": true, "win_surround": true},   # Cary Quadrangle CQW
	"way/75498148": {"roof_idx": 1, "roof_tint": 0.55, "trim_idx": 0, "tudor": true, "win_surround": true},   # Cary Quadrangle CQNW
	# concrete / limestone-panel tower with narrow vertical strip windows
	"way/117396623": {"style": "midcentury", "wall_slot": SURF_S_STONE, "wall_idx": 0, "ribbon": false, "win_wf": 0.16,
		"story_h": 3.9, "gf_h": 4.4, "win_h": 3.62, "sill_h": 0.14, "lintels": false, "sills": false, "bay_w": 4.0, "win_pat": 0, "plinth_idx": 7, "plinth_h": 3.6, "trim_idx": 0, "coping_idx": 0},   # Krannert
}


## Resolves the architectural style (campus_osm.json `style`, else derived from category / tags / hints).
static func _resolve_style(raw: Dictionary) -> String:
	var ov: Variant = ID_OVERRIDES.get(_to_str(raw.get("id", ""), ""))
	if ov is Dictionary and (ov as Dictionary).has("style"):
		return str((ov as Dictionary)["style"])
	var st: String = _to_str(raw.get("style", ""), "").strip_edges().to_lower()
	var cat: String = _to_str(raw.get("category", ""), "").strip_edges().to_lower()
	var mh: String = _to_str(raw.get("material_hint", ""), "").strip_edges().to_lower()
	var rs: String = _to_str(raw.get("roof_shape", ""), "").strip_edges().to_lower()
	var tags: Dictionary = _raw_tags(raw)
	var bt: String = _to_str(raw.get("osm_building", tags.get("building", "")), "").strip_edges().to_lower()
	var is_res: bool = _to_bool(raw.get("is_residence_hall", false), false) or cat == "residence_hall"
	var lv: int = _to_int(raw.get("levels", 0), 0)
	if lv <= 0:
		lv = maxi(1, int(roundf(_to_float(raw.get("height_m", 4.0), 4.0) / 3.4)))
	var area: float = _to_float(raw.get("area_m2", 0.0), 0.0)
	if st.is_empty():
		if cat == "parking_garage" or mh == "concrete_open_deck" or bt == "parking":
			st = "garage"
		elif is_res:
			st = "dorm_tower" if lv >= 5 else "dorm_lowrise"
		elif bt in ["house", "detached", "semidetached_house", "terrace", "bungalow"]:
			st = "house"
		elif bt in ["apartments", "dormitory"]:
			st = "apartment"
		elif cat == "residential" or bt == "residential":
			st = "house" if area < 380.0 else "apartment"
		elif cat == "religious" or bt in ["church", "chapel", "cathedral", "religious"]:
			st = "church"
		elif bt == "greenhouse":
			st = "greenhouse"
		elif bt == "hangar":
			st = "hangar"
		elif bt in ["industrial", "warehouse", "manufacture", "barn", "farm_auxiliary"]:
			st = "industrial"
		elif bt in ["shed", "garage", "garages", "roof", "hut", "kiosk", "carport"]:
			st = "shed"
		elif cat in ["arena", "recreation"] or bt in ["sports_hall", "stadium", "sports_centre"]:
			st = "athletic"
		elif cat in ["commercial", "union_hospitality"] or bt in ["retail", "commercial", "hotel", "office"]:
			st = "commercial"
		elif cat == "utility":
			st = "utility"
		elif mh == "brick_glass_curtain":
			st = "modern_glass"
		elif mh == "precast" or mh == "precast_concrete":
			st = "midcentury"
		elif rs == "gabled_slate":
			st = "collegiate_gothic"
		else:
			st = "academic_brick"
	if is_res and not (st in ["dorm_tower", "dorm_lowrise", "collegiate_gothic", "modern_glass"]):
		st = "dorm_tower" if lv >= 5 else "dorm_lowrise"
	return st


static func _nearest_palette(col: Color, pal: Array) -> int:
	var best: int = 0
	var best_d: float = INF
	for k: int in range(pal.size()):
		var p: Color = pal[k]
		var d: float = (p.r - col.r) * (p.r - col.r) + (p.g - col.g) * (p.g - col.g) + (p.b - col.b) * (p.b - col.b)
		if d < best_d:
			best_d = d
			best = k
	return best


static func _roof_kind_from_shape(rs: String, fallback: String) -> String:
	match rs:
		"flat_parapet", "flat":
			return "flat"
		"gabled", "gabled_slate", "saltbox", "gambrel":
			return "gable"
		"hipped", "hip", "half-hipped", "pyramidal":
			return "hip"
		"mansard":
			return "mansard"
		"barrel", "round", "dome":
			return "barrel"
		"skillion":
			return "lowgable"
		"spired_tower":
			return "hip"
	return fallback


## Deterministic per-building style profile (seed = OSM id hash). Pure function of the raw building dict.
static func _make_profile(raw: Dictionary) -> Dictionary:
	var seed: int = _bseed(raw)
	var style: String = _resolve_style(raw)
	var tags: Dictionary = _raw_tags(raw)
	var rs: String = _to_str(raw.get("roof_shape", "flat_parapet"), "flat_parapet").strip_edges().to_lower()
	var tag_rs: String = _to_str(tags.get("roof:shape", ""), "").strip_edges().to_lower()
	var lv: int = _to_int(raw.get("levels", 0), 0)
	var h_m: float = _to_float(raw.get("height_m", 0.0), 0.0)
	if lv <= 0:
		lv = maxi(1, int(roundf(maxf(3.0, h_m) / 3.5)))
	var area: float = _to_float(raw.get("area_m2", 0.0), 0.0)
	var is_res: bool = _to_bool(raw.get("is_residence_hall", false), false) or _to_str(raw.get("category", ""), "") == "residence_hall"
	var r0: float = _h01(seed, 1)
	var r1: float = _h01(seed, 2)
	var r2: float = _h01(seed, 3)
	var r3: float = _h01(seed, 4)
	var r4: float = _h01(seed, 5)
	var P: Dictionary = {
		"style": style, "seed": seed, "is_dorm": is_res,
		"wall_slot": SURF_S_BRICK, "wall_idx": 0, "wall_tint": r1, "wall_a": 0.0,
		"trim_slot": SURF_S_STONE, "trim_idx": 0, "trim_tint": r2,
		"plinth_idx": 0, "plinth_h": 0.9,
		"gf_h": 4.3, "story_h": 3.9, "bay_w": 3.2, "win_wf": 0.55, "win_h": 2.2, "sill_h": 0.9,
		"win_kind": 0, "win_pat": 1, "lit": 0.35, "ribbon": false,
		"sills": true, "lintels": false, "belt": false, "cornice": false,
		"roof_kind": "flat", "pitch": 0.6, "overhang": 0.25, "roof_idx": 3, "roof_tint": 0.3,
		"parapet_h": 0.9, "coping_slot": SURF_S_STONE, "coping_idx": 0,
		"hvac": 1.0, "curtain_frac": 0.0, "curtain_idx": 0, "curtain_lit": 0.35,
		"porch": false, "chimney": false, "steeple": false, "penthouse": false, "storefront": false,
		"rollup": false, "soffit_idx": 3, "door": "glass",
	}
	match style:
		"academic_brick":
			P["wall_idx"] = [0, 1, 2, 3, 5][_pick_w(seed, 10, [55, 20, 10, 10, 5])]
			P["wall_a"] = 1.0 if r0 > 0.72 else 0.0
			P["story_h"] = 3.8 + r2 * 0.5
			P["gf_h"] = float(P["story_h"]) + 0.4
			P["bay_w"] = 2.7 + r3 * 1.0
			P["win_wf"] = 0.48 + r4 * 0.14
			P["win_h"] = float(P["story_h"]) * (0.54 + r0 * 0.1)
			P["win_pat"] = [1, 2, 0, 3][_pick_w(seed, 11, [45, 30, 15, 10])]
			P["lit"] = 0.22 + r1 * 0.22
			P["lintels"] = r2 > 0.4
			P["belt"] = r3 > 0.3
			P["cornice"] = true
			P["plinth_h"] = 0.9 + r4 * 0.5
			P["roof_kind"] = _roof_kind_from_shape(rs, "flat")
			if P["roof_kind"] == "flat" and lv <= 3 and r0 < 0.18 and area < 3500.0:
				P["roof_kind"] = "hip"
			P["roof_idx"] = 0 if P["roof_kind"] != "flat" else (3 if r1 < 0.6 else 4)
			P["roof_tint"] = r2 * 0.7
		"collegiate_gothic":
			P["wall_idx"] = [0, 1, 3, 2][_pick_w(seed, 12, [45, 30, 15, 10])]
			P["wall_a"] = 1.0 if r0 > 0.3 else 0.0
			P["story_h"] = 3.7 + r2 * 0.4
			P["gf_h"] = float(P["story_h"]) + 0.3
			P["bay_w"] = 2.4 + r3 * 0.6
			P["win_wf"] = 0.46
			P["win_h"] = float(P["story_h"]) * 0.64
			P["win_kind"] = 5
			P["win_pat"] = 7
			P["lit"] = 0.3 + r1 * 0.15
			P["lintels"] = true
			P["belt"] = true
			P["cornice"] = true
			P["plinth_h"] = 1.2 + r4 * 0.5
			P["roof_kind"] = _roof_kind_from_shape(rs, "gable")
			if P["roof_kind"] == "flat" and area < 6000.0:
				P["roof_kind"] = "gable"
			P["pitch"] = 0.95 + r2 * 0.35
			P["overhang"] = 0.15
			P["roof_idx"] = 0 if r3 < 0.8 else 1
			P["roof_tint"] = r4 * 0.6
			P["door"] = "wood"
			if is_res or _to_str(raw.get("style_detail", ""), "") == _GOTHIC_DORM_DETAIL:
				P["win_kind"] = 2
				P["win_pat"] = [1, 3][_pick_w(seed, 13, [60, 40])]
				P["win_h"] = 1.6
				P["story_h"] = 3.1
				P["gf_h"] = 3.4
				P["bay_w"] = 2.3
				P["lit"] = 0.5
		"midcentury":
			var mc_prec: bool = r0 < 0.15
			if mc_prec:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 4
			else:
				P["wall_idx"] = [0, 3, 1, 4, 5][_pick_w(seed, 14, [35, 25, 15, 15, 10])]
			P["story_h"] = 3.6 + r2 * 0.4
			P["gf_h"] = float(P["story_h"]) + 0.3
			P["ribbon"] = true
			P["win_h"] = 1.5 + r3 * 0.5
			P["win_pat"] = 5
			P["lit"] = 0.28
			P["trim_idx"] = 4 if r1 < 0.6 else 1
			P["plinth_idx"] = 1
			P["plinth_h"] = 0.6
			P["sills"] = false
			P["parapet_h"] = 0.5
			P["coping_idx"] = 4
			P["roof_idx"] = 4
			P["roof_kind"] = "flat"
			P["hvac"] = 1.2
		"modern_glass":
			var wsel: int = _pick_w(seed, 15, [35, 20, 15, 15, 15])
			if wsel <= 2:
				P["wall_idx"] = [0, 2, 1][wsel]
			elif wsel == 3:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 4
			else:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 0
			P["story_h"] = 4.1 + r2 * 0.4
			P["gf_h"] = float(P["story_h"]) + 0.6
			P["bay_w"] = 1.6 + r3 * 0.8
			P["win_wf"] = 0.78
			P["win_h"] = float(P["story_h"]) * 0.7
			P["win_kind"] = 7
			P["win_pat"] = 0
			P["lit"] = 0.35
			P["curtain_frac"] = 0.55 + r4 * 0.25
			P["curtain_idx"] = [0, 1, 4, 3][_pick_w(seed, 16, [35, 30, 25, 10])]
			P["trim_slot"] = SURF_S_METAL
			P["trim_idx"] = 0 if r1 < 0.6 else 1
			P["coping_slot"] = SURF_S_METAL
			P["coping_idx"] = int(P["trim_idx"])
			P["plinth_idx"] = 5 if r0 < 0.5 else 1
			P["plinth_h"] = 0.5
			P["sills"] = false
			P["roof_idx"] = 3
			P["roof_tint"] = 0.2
			P["parapet_h"] = 1.0
			P["hvac"] = 1.3
			if is_res:
				P["win_kind"] = 2
				P["lit"] = 0.5
				P["story_h"] = 3.1
				P["gf_h"] = 4.2
				P["curtain_frac"] = 0.3
		"dorm_tower", "dorm_lowrise":
			P["wall_idx"] = [0, 1, 3, 5, 2][_pick_w(seed, 17, [40, 20, 20, 10, 10])]
			P["story_h"] = 2.9 + r2 * 0.15
			P["gf_h"] = 3.6
			P["bay_w"] = 2.0 + r3 * 0.5
			P["win_wf"] = 0.5
			P["win_h"] = 1.45
			P["sill_h"] = 0.85
			P["win_kind"] = 2
			P["win_pat"] = [1, 4, 0][_pick_w(seed, 18, [50, 35, 15])]
			P["lit"] = 0.45 + r1 * 0.15
			P["trim_idx"] = 1 if r0 < 0.5 else 0
			P["plinth_h"] = 1.0
			P["belt"] = true
			P["parapet_h"] = 1.0
			P["roof_idx"] = 3
			P["penthouse"] = style == "dorm_tower"
			P["hvac"] = 0.6
			if style == "dorm_lowrise":
				P["roof_kind"] = _roof_kind_from_shape(rs, "flat")
				# no random hip on modern halls (Winifred Parker, 3rd & West, Honors, Meredith South, ...): they are flat
				var modern_hall: bool = _to_str(raw.get("style_detail", ""), "") == "dorm_modern"
				if P["roof_kind"] == "flat" and r4 < 0.35 and not modern_hall:
					P["roof_kind"] = "hip"
				if P["roof_kind"] != "flat":
					P["roof_idx"] = 2 if r2 < 0.6 else 0
					P["pitch"] = 0.5
		"house":
			var brick_house: bool = r0 < 0.28
			if brick_house:
				P["wall_idx"] = [0, 1, 2, 3, 5][_pick_w(seed, 19, [30, 20, 15, 20, 15])]
			else:
				P["wall_slot"] = SURF_S_SIDING
				P["wall_idx"] = [0, 1, 2, 3][_pick_w(seed, 20, [30, 45, 10, 15])]
				P["wall_tint"] = (float(_pick_w(seed, 21, [16, 12, 9, 12, 9, 7, 7, 7, 4, 5, 6, 6])) + 0.5) / 12.0
			P["trim_idx"] = 3
			P["plinth_idx"] = 1
			P["plinth_h"] = 0.45
			P["story_h"] = 2.75
			P["gf_h"] = 2.9
			P["bay_w"] = 2.6 + r3 * 0.8
			P["win_wf"] = 0.36
			P["win_h"] = 1.45
			P["sill_h"] = 0.8
			P["win_kind"] = 4
			P["win_pat"] = [3, 1, 4][_pick_w(seed, 22, [40, 40, 20])]
			P["lit"] = 0.38
			P["lintels"] = true
			var tag_flat: bool = tag_rs == "flat"
			if tag_flat:
				P["roof_kind"] = "flat"
				P["parapet_h"] = 0.3
				P["roof_idx"] = 3
			else:
				P["roof_kind"] = _roof_kind_from_shape(tag_rs, "gable" if r1 < 0.6 else "hip")
				if P["roof_kind"] == "flat":
					P["roof_kind"] = "gable"
			P["pitch"] = 0.55 + r2 * 0.3
			P["overhang"] = 0.35
			P["roof_idx"] = 2 if not tag_flat else 3
			P["roof_tint"] = r4
			P["porch"] = r3 < 0.55
			P["chimney"] = r4 < 0.5
			P["hvac"] = 0.0
			P["door"] = "wood"
			P["soffit_idx"] = 3
		"apartment":
			if r0 < 0.5:
				P["wall_idx"] = [0, 3, 5, 2, 7][_pick_w(seed, 23, [30, 25, 20, 15, 10])]
			else:
				P["wall_slot"] = SURF_S_SIDING
				P["wall_idx"] = [1, 0, 2][_pick_w(seed, 24, [60, 25, 15])]
				P["wall_tint"] = (float(_pick_w(seed, 25, [14, 14, 8, 14, 10, 8, 10, 6, 3, 4, 5, 4])) + 0.5) / 12.0
			P["trim_idx"] = 3 if r1 < 0.6 else 1
			P["plinth_idx"] = 1
			P["plinth_h"] = 0.5
			P["story_h"] = 2.9
			P["gf_h"] = 3.1
			P["bay_w"] = 2.6 + r3 * 0.6
			P["win_wf"] = 0.48
			P["win_h"] = 1.5
			P["sill_h"] = 0.8
			P["win_kind"] = 1
			P["win_pat"] = [1, 4, 0][_pick_w(seed, 26, [50, 30, 20])]
			P["lit"] = 0.45
			P["roof_kind"] = _roof_kind_from_shape(tag_rs if not tag_rs.is_empty() else rs, "flat")
			if P["roof_kind"] == "flat" and lv <= 3 and r2 < 0.45:
				P["roof_kind"] = "gable" if r4 < 0.5 else "hip"
			P["roof_idx"] = 2 if P["roof_kind"] != "flat" else 3
			P["pitch"] = 0.45
			P["parapet_h"] = 0.6
			P["roof_tint"] = r4
			P["hvac"] = 0.25
		"commercial":
			var cs: int = _pick_w(seed, 27, [40, 25, 20, 15])
			if cs == 0:
				P["wall_idx"] = [0, 1, 3, 5][_pick_w(seed, 28, [40, 20, 25, 15])]
			elif cs == 1:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 3
			elif cs == 2:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 4
			else:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 0
			P["storefront"] = true
			P["story_h"] = 3.5
			P["gf_h"] = 4.4
			P["bay_w"] = 2.8
			P["win_wf"] = 0.5
			P["win_h"] = 1.8
			P["lit"] = 0.35
			P["trim_idx"] = 3 if cs != 1 else 1
			P["plinth_idx"] = 5 if r0 < 0.3 else 1
			P["plinth_h"] = 0.35
			P["parapet_h"] = 0.9
			P["cornice"] = r2 < 0.5
			P["roof_idx"] = 3
			P["roof_kind"] = "flat"
			P["hvac"] = 0.9
		"athletic":
			var as_sel: int = _pick_w(seed, 29, [40, 30, 30])
			if as_sel == 0:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 4
			elif as_sel == 1:
				P["wall_idx"] = [3, 0, 7][_pick_w(seed, 30, [40, 40, 20])]
			else:
				P["wall_slot"] = SURF_S_METAL
				P["wall_idx"] = 4
				P["wall_tint"] = [0.0, 0.3, 0.45, 0.55][_pick_w(seed, 31, [40, 20, 20, 20])]
			P["story_h"] = 6.0
			P["gf_h"] = 4.5
			P["ribbon"] = true
			P["win_pat"] = 5
			P["win_kind"] = 7
			P["win_h"] = 1.6
			P["sill_h"] = 3.2
			P["lit"] = 0.5
			P["sills"] = false
			P["trim_idx"] = 1
			P["trim_slot"] = SURF_S_STONE
			P["coping_slot"] = SURF_S_METAL
			P["coping_idx"] = 1
			P["roof_kind"] = _roof_kind_from_shape(rs, "flat")
			P["roof_idx"] = 5 if P["roof_kind"] == "barrel" else 3
			P["roof_tint"] = r3 * 0.4
			P["parapet_h"] = 0.7
			P["hvac"] = 0.8
		"industrial", "utility", "hangar", "shed":
			var metal_clad: bool = (style == "hangar") or (style == "shed" and r0 < 0.5) or (style == "industrial" and r0 < 0.6)
			if metal_clad:
				P["wall_slot"] = SURF_S_METAL
				P["wall_idx"] = 2 if r1 < 0.5 else 4
				P["wall_tint"] = r2
			elif style == "shed":
				P["wall_slot"] = SURF_S_SIDING
				P["wall_idx"] = [1, 2][_pick_w(seed, 32, [60, 40])]
				P["wall_tint"] = (float(_pick_w(seed, 33, [10, 6, 4, 10, 4, 6, 8, 3, 8, 4, 6, 4])) + 0.5) / 12.0
			elif style == "utility" and r1 < 0.4:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 1
			else:
				P["wall_idx"] = [3, 7, 0][_pick_w(seed, 34, [45, 30, 25])]
			P["story_h"] = 4.5
			P["gf_h"] = 4.5
			P["bay_w"] = 5.0
			P["win_wf"] = 0.45
			P["win_h"] = 1.8
			P["sill_h"] = 1.6
			P["win_kind"] = 6
			P["win_pat"] = 6
			P["lit"] = 0.2
			P["sills"] = not metal_clad
			P["trim_idx"] = 1
			P["plinth_idx"] = 1
			P["plinth_h"] = 0.6 if not metal_clad else 0.9
			P["parapet_h"] = 0.5 if not metal_clad else 0.25
			P["coping_slot"] = SURF_S_METAL
			P["coping_idx"] = 1
			P["rollup"] = style != "shed"
			P["door"] = "metal"
			P["hvac"] = 0.6 if style != "shed" else 0.0
			if style == "hangar":
				P["roof_kind"] = "barrel" if (rs == "barrel" or r3 < 0.5) else "lowgable"
				P["roof_idx"] = 5
				P["roof_tint"] = r4
				P["ribbon"] = true
				P["win_pat"] = 6
				P["sill_h"] = 5.0
				P["hvac"] = 0.0
			elif style == "shed":
				P["roof_kind"] = _roof_kind_from_shape(tag_rs, "gable" if r3 < 0.7 else "lowgable")
				P["roof_idx"] = 2 if r4 < 0.6 else 5
				P["roof_tint"] = r2
				P["pitch"] = 0.4
				P["overhang"] = 0.2
				P["bay_w"] = 9.0
			else:
				P["roof_kind"] = _roof_kind_from_shape(rs, "flat")
				if P["roof_kind"] == "flat" and metal_clad and r3 < 0.6:
					P["roof_kind"] = "lowgable"
				P["roof_idx"] = 5 if P["roof_kind"] != "flat" else (3 if r4 < 0.6 else 4)
				P["roof_tint"] = r4
				P["pitch"] = 0.18
				P["overhang"] = 0.3
		"greenhouse":
			P["wall_slot"] = SURF_S_CURTAIN
			P["curtain_idx"] = 2
			P["curtain_lit"] = 0.15
			P["plinth_idx"] = 1
			P["plinth_h"] = 0.75
			P["roof_kind"] = "glassgable"
			P["pitch"] = 0.55
			P["overhang"] = 0.05
			P["hvac"] = 0.0
			P["coping_slot"] = SURF_S_METAL
			P["coping_idx"] = 6
		"church":
			var stone_church: bool = r0 < 0.3
			if stone_church:
				P["wall_slot"] = SURF_S_STONE
				P["wall_idx"] = 0
			else:
				P["wall_idx"] = [0, 1, 3, 5][_pick_w(seed, 35, [35, 25, 25, 15])]
				P["wall_a"] = 1.0
			P["story_h"] = 6.5
			P["gf_h"] = 6.5
			P["bay_w"] = 3.6
			P["win_wf"] = 0.36
			P["win_h"] = 4.2
			P["sill_h"] = 1.4
			P["win_kind"] = 5
			P["win_pat"] = 7
			P["lit"] = 0.4
			P["lintels"] = true
			P["plinth_h"] = 0.9
			P["roof_kind"] = "gable"
			P["pitch"] = 1.15
			P["overhang"] = 0.2
			P["roof_idx"] = 0
			P["steeple"] = true
			P["hvac"] = 0.0
			P["door"] = "wood"
		"garage":
			P["wall_slot"] = SURF_S_STONE
			P["wall_idx"] = 6
			P["trim_idx"] = 4 if r0 < 0.6 else 6
			P["hvac"] = 0.0
			P["roof_kind"] = "flat"
	# OSM building:colour / building:material overrides (nearest palette entry keeps the shaders consistent)
	var tag_mat: String = _to_str(tags.get("building:material", ""), "").strip_edges().to_lower()
	if not tag_mat.is_empty() and style != "garage" and style != "greenhouse":
		if tag_mat == "brick" and int(P["wall_slot"]) != SURF_S_BRICK:
			P["wall_slot"] = SURF_S_BRICK
			P["wall_idx"] = 0
		elif (tag_mat == "stone" or tag_mat == "limestone" or tag_mat == "sandstone"):
			P["wall_slot"] = SURF_S_STONE
			P["wall_idx"] = 0
		elif tag_mat == "concrete":
			P["wall_slot"] = SURF_S_STONE
			P["wall_idx"] = 1
		elif tag_mat in ["wood", "vinyl", "timber_framing", "plaster"] and int(P["wall_slot"]) == SURF_S_BRICK and style in ["house", "apartment", "shed"]:
			P["wall_slot"] = SURF_S_SIDING
			P["wall_idx"] = 1
		elif tag_mat == "metal" and style in ["industrial", "utility", "shed", "athletic"]:
			P["wall_slot"] = SURF_S_METAL
			P["wall_idx"] = 4
		elif tag_mat == "glass":
			P["curtain_frac"] = maxf(float(P["curtain_frac"]), 0.85)
	var tag_col: String = _to_str(tags.get("building:colour", ""), "").strip_edges().to_lower()
	if not tag_col.is_empty():
		var c_val: Color = Color.from_string(tag_col, Color(-1.0, -1.0, -1.0))
		if c_val.r >= 0.0:
			match int(P["wall_slot"]):
				SURF_S_SIDING:
					var ci: int = _nearest_palette(c_val, BuildingMaterialsScript.HOUSE_SRGB)
					P["wall_tint"] = (float(ci) + 0.5) / 12.0
				SURF_S_BRICK:
					P["wall_idx"] = _nearest_palette(c_val, BuildingMaterialsScript.BRICK_SRGB)
				SURF_S_METAL:
					if int(P["wall_idx"]) == 2 or int(P["wall_idx"]) == 4:
						P["wall_tint"] = (float(_nearest_palette(c_val, BuildingMaterialsScript.METAL_SIDING_SRGB)) + 0.5) / 8.0
	var id_ov: Variant = ID_OVERRIDES.get(_to_str(raw.get("id", ""), ""))
	if id_ov is Dictionary:
		for ok: String in (id_ov as Dictionary).keys():
			if ok != "style":
				P[ok] = (id_ov as Dictionary)[ok]
	P["wall_srgb"] = _profile_wall_srgb(P)
	return P


static func _profile_wall_srgb(P: Dictionary) -> Color:
	var idx: int = int(P["wall_idx"])
	var tint: float = float(P["wall_tint"])
	match int(P["wall_slot"]):
		SURF_S_BRICK:
			var bc: Color = BuildingMaterialsScript.BRICK_SRGB[clampi(idx, 0, 7)]
			var bk: float = 0.92 + 0.16 * tint
			return Color(clampf(bc.r * bk, 0.0, 1.0), clampf(bc.g * bk, 0.0, 1.0), clampf(bc.b * bk, 0.0, 1.0), 1.0)
		SURF_S_STONE:
			return BuildingMaterialsScript.STONE_SRGB[clampi(idx, 0, 7)]
		SURF_S_SIDING:
			return BuildingMaterialsScript.HOUSE_SRGB[clampi(int(floorf(tint * 11.99)), 0, 11)]
		SURF_S_METAL:
			if idx == 2 or idx == 4:
				return BuildingMaterialsScript.METAL_SIDING_SRGB[clampi(int(floorf(tint * 7.99)), 0, 7)]
			return Color(0.6, 0.62, 0.63)
		SURF_S_CURTAIN:
			return BuildingMaterialsScript.CURTAIN_SRGB[clampi(int(P["curtain_idx"]), 0, 5)]
	return Color(0.56, 0.26, 0.19)


## Far-LOD colour hint (sRGB albedo of the dominant facade material) — used by CampusFarLodBuilder.
static func get_building_color_hint(bldg: Dictionary) -> Color:
	if bldg.is_empty():
		return Color(0.56, 0.26, 0.19)
	var P: Dictionary = _make_profile(bldg)
	var c: Color = P["wall_srgb"] as Color
	if float(P["curtain_frac"]) > 0.0:
		var cc: Color = BuildingMaterialsScript.CURTAIN_SRGB[clampi(int(P["curtain_idx"]), 0, 5)]
		c = c.lerp(cc, clampf(float(P["curtain_frac"]), 0.0, 1.0) * 0.7)
	return c


## Roof colour hint (sRGB) for far LOD.
static func get_building_roof_color_hint(bldg: Dictionary) -> Color:
	var P: Dictionary = _make_profile(bldg)
	match int(P["roof_idx"]):
		0:
			return Color(0.27, 0.29, 0.31)
		1:
			return Color(0.55, 0.27, 0.18)
		2:
			return Color(0.30, 0.29, 0.28)
		3:
			return Color(0.60, 0.60, 0.59) if float(P["roof_tint"]) < 0.75 else Color(0.16, 0.16, 0.17)
		4:
			return Color(0.55, 0.53, 0.50)
		5:
			return Color(0.50, 0.52, 0.53)
		6:
			return Color(0.36, 0.56, 0.48)
	return Color(0.55, 0.55, 0.53)


static func get_building_style(bldg: Dictionary) -> String:
	return _resolve_style(bldg)


static func _terrain() -> Script:
	if not _terrain_checked:
		_terrain_checked = true
		if ResourceLoader.exists(_TERRAIN_DATA_PATH):
			var s: Variant = load(_TERRAIN_DATA_PATH)
			if s is Script:
				_terrain_script = s as Script
				_terrain_script.call("ensure_loaded")
	return _terrain_script


## Returns Vector3(ground_min_y, ground_max_y, base_y) for a raw building dict (world space).
static func _resolve_ground(raw: Dictionary) -> Vector3:
	if raw.has("ground_min_y"):
		var gmin: float = _to_float(raw.get("ground_min_y", 0.0), 0.0)
		var gmax: float = maxf(gmin, _to_float(raw.get("ground_max_y", gmin), gmin))
		var by: float = _to_float(raw.get("base_y", gmin + clampf(gmax - gmin, 0.0, 0.6)), gmin + clampf(gmax - gmin, 0.0, 0.6))
		return Vector3(gmin, gmax, by)
	var td: Script = _terrain()
	if td != null:
		var ring: PackedVector2Array = _to_packed_vec2(raw.get("outer_ring", raw.get("footprint_xz", [])))
		if ring.size() >= 3:
			var mm: Variant = td.call("min_max_under_polygon", ring)
			if typeof(mm) == TYPE_VECTOR2:
				var v: Vector2 = mm as Vector2
				return Vector3(v.x, maxf(v.x, v.y), v.x + clampf(v.y - v.x, 0.0, 0.6))
	return Vector3.ZERO


## Steep sites (ground range > 2 m under the footprint, e.g. Hawkins Hall): base_y = low point + 0.6 buries the
## uphill/street facades (door, plinth, ground-floor windows) by metres. Seat on the lower quartile of the
## perimeter ground instead; the downhill side gets a taller stone foundation skirt (it already reaches ground_min - 0.4).
## Only samples terrain once TerrainData is already loaded (read-only from worker threads); otherwise keeps base_y.
static func _seat_on_slope(raw: Dictionary, g: Vector3) -> float:
	var gy: float = g.z
	if g.y - g.x <= 2.0 or _terrain_script == null:
		return gy
	var ring: PackedVector2Array = _to_packed_vec2(raw.get("outer_ring", raw.get("footprint_xz", [])))
	var n: int = ring.size()
	if n < 3:
		return gy
	var hs: PackedFloat32Array = PackedFloat32Array()
	for i: int in range(n):
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % n]
		hs.append(_terrain_height(a.x, a.y, gy))
		if a.distance_to(b) > 6.0:
			var m: Vector2 = (a + b) * 0.5
			hs.append(_terrain_height(m.x, m.y, gy))
	hs.sort()
	var q: float = hs[int(float(hs.size()) * 0.25)]
	return clampf(q, gy, g.y)


## PUBLIC, thread-safe (far-LOD parity, CampusFarLodBuilder): the Y the styled extruder seats this building on.
## Garages, registered landmarks, suppressed ids and legacy flagships keep base_y (same rules as _build_one_building).
## Terrain is sampled only if TerrainData was warmed on the main thread (prepare_threaded_build()); else base_y.
static func styled_seat_y(raw: Dictionary, gmin: float, gmax: float, base_y: float) -> float:
	if gmax - gmin <= 2.0 or _terrain_script == null:
		return base_y
	var osm_id: String = _to_str(raw.get("id", ""), "")
	if not osm_id.is_empty() and (CampusLandmarkRegistryScript.is_registered(osm_id) or CampusLandmarkRegistryScript.is_suppressed(osm_id)):
		return base_y
	if _resolve_style(raw) == "garage":
		return base_y
	var spec: Dictionary = _normalize_building_spec(raw, Vector2.ZERO)
	if spec.is_empty():
		return base_y
	var rs: String = spec["roof_shape"] as String
	if bool(spec["is_flagship_walkable"]) or rs == "spired_tower" or rs == "dome" or spec["short_code"] == "BELL":
		return base_y
	return _seat_on_slope(raw, Vector3(gmin, maxf(gmin, gmax), base_y))


static func _terrain_height(x: float, z: float, fallback: float) -> float:
	var td: Script = _terrain()
	if td == null:
		return fallback
	var h: Variant = td.call("height_at", x, z)
	if typeof(h) == TYPE_FLOAT or typeof(h) == TYPE_INT:
		return float(h)
	return fallback


# ------------------------------------------------------------------------------
# 9.1 Fast emitters (slots 8..14). Winding: Godot front faces are clockwise; for a wall edge a->b of a CCW ring
#     the quad (a,y0) (b,y0) (b,y1) (a,y1) faces n_out = (d.y, 0, -d.x).
# ------------------------------------------------------------------------------

static func _s_wall(buf: _SurfBuf, a: Vector2, b: Vector2, y0: float, y1: float, n: Vector3, cb: Color, ct: Color, u0: float, gy: float) -> void:
	if y1 - y0 < 0.004:
		return
	var L: float = a.distance_to(b)
	if L < 0.004:
		return
	var base: int = buf.v.size()
	buf.v.append(Vector3(a.x, y0, a.y))
	buf.v.append(Vector3(b.x, y0, b.y))
	buf.v.append(Vector3(b.x, y1, b.y))
	buf.v.append(Vector3(a.x, y1, a.y))
	buf.n.append(n)
	buf.n.append(n)
	buf.n.append(n)
	buf.n.append(n)
	buf.uv.append(Vector2(u0, y0 - gy))
	buf.uv.append(Vector2(u0 + L, y0 - gy))
	buf.uv.append(Vector2(u0 + L, y1 - gy))
	buf.uv.append(Vector2(u0, y1 - gy))
	buf.c.append(cb)
	buf.c.append(cb)
	buf.c.append(ct)
	buf.c.append(ct)
	buf.i.append(base)
	buf.i.append(base + 1)
	buf.i.append(base + 2)
	buf.i.append(base)
	buf.i.append(base + 2)
	buf.i.append(base + 3)


## Window decal quad (flush with the wall, `off` metres proud). UV.x runs along -d (= cross(UP, n_out)), UV2 = (w, h).
static func _s_window(buf: _SurfBuf, a: Vector2, d: Vector2, n2: Vector2, s0: float, w: float, y0: float, h: float, off: float, col: Color) -> void:
	if w < 0.15 or h < 0.15:
		return
	var p0: Vector2 = a + d * s0 + n2 * off
	var p1: Vector2 = p0 + d * w
	var n: Vector3 = Vector3(n2.x, 0.0, n2.y)
	var base: int = buf.v.size()
	if buf.uv2.size() < base:
		buf.uv2.resize(base)
	buf.v.append(Vector3(p0.x, y0, p0.y))
	buf.v.append(Vector3(p1.x, y0, p1.y))
	buf.v.append(Vector3(p1.x, y0 + h, p1.y))
	buf.v.append(Vector3(p0.x, y0 + h, p0.y))
	buf.n.append(n)
	buf.n.append(n)
	buf.n.append(n)
	buf.n.append(n)
	buf.uv.append(Vector2(w, 0.0))
	buf.uv.append(Vector2(0.0, 0.0))
	buf.uv.append(Vector2(0.0, h))
	buf.uv.append(Vector2(w, h))
	var sz: Vector2 = Vector2(w, h)
	buf.uv2.append(sz)
	buf.uv2.append(sz)
	buf.uv2.append(sz)
	buf.uv2.append(sz)
	buf.c.append(col)
	buf.c.append(col)
	buf.c.append(col)
	buf.c.append(col)
	buf.i.append(base)
	buf.i.append(base + 1)
	buf.i.append(base + 2)
	buf.i.append(base)
	buf.i.append(base + 2)
	buf.i.append(base + 3)


## Generic auto-oriented quad (slower; for roofs / trims). UVs: metric along the face.
static func _s_quad(buf: _SurfBuf, p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3, n_hint: Vector3, col: Color) -> void:
	var t: Vector3 = Vector3(-n_hint.z, 0.0, n_hint.x)
	if t.length_squared() < 0.01:
		t = Vector3.RIGHT
	else:
		t = t.normalized()
	_emit_quad_safe(
		buf,
		p00, Vector2(p00.dot(t), p00.y), col,
		p10, Vector2(p10.dot(t), p10.y), col,
		p11, Vector2(p11.dot(t), p11.y), col,
		p01, Vector2(p01.dot(t), p01.y), col,
		n_hint
	)


static func _s_tri(buf: _SurfBuf, p0: Vector3, p1: Vector3, p2: Vector3, n_hint: Vector3, col: Color) -> void:
	var t: Vector3 = Vector3(-n_hint.z, 0.0, n_hint.x)
	if t.length_squared() < 0.01:
		t = Vector3.RIGHT
	else:
		t = t.normalized()
	_emit_tri_safe(buf, p0, Vector2(p0.dot(t), p0.y), col, p1, Vector2(p1.dot(t), p1.y), col, p2, Vector2(p2.dot(t), p2.y), col, n_hint)


## Projecting horizontal band (string course / sill / lintel / cornice) along the wall segment p0->p1.
static func _s_band(buf: _SurfBuf, p0: Vector2, p1: Vector2, d: Vector2, n2: Vector2, y0: float, y1: float, proj: float, col: Color, gy: float, u0: float, ends: bool) -> void:
	var a_in: Vector2 = p0 - d * proj
	var b_in: Vector2 = p1 + d * proj
	var a: Vector2 = a_in + n2 * proj
	var b: Vector2 = b_in + n2 * proj
	var n: Vector3 = Vector3(n2.x, 0.0, n2.y)
	_s_wall(buf, a, b, y0, y1, n, col, col, u0, gy)
	_s_quad(buf, Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(b_in.x, y1, b_in.y), Vector3(a_in.x, y1, a_in.y), Vector3.UP, col)
	_s_quad(buf, Vector3(a_in.x, y0, a_in.y), Vector3(b_in.x, y0, b_in.y), Vector3(b.x, y0, b.y), Vector3(a.x, y0, a.y), Vector3.DOWN, col)
	if ends:
		var d3: Vector3 = Vector3(d.x, 0.0, d.y)
		_s_quad(buf, Vector3(a_in.x, y0, a_in.y), Vector3(a.x, y0, a.y), Vector3(a.x, y1, a.y), Vector3(a_in.x, y1, a_in.y), -d3, col)
		_s_quad(buf, Vector3(b.x, y0, b.y), Vector3(b_in.x, y0, b_in.y), Vector3(b_in.x, y1, b_in.y), Vector3(b.x, y1, b.y), d3, col)


static func _s_box(buf: _SurfBuf, center: Vector3, d2: Vector2, sx: float, sy: float, sz: float, col_b: Color, col_t: Color, mask: int) -> void:
	var right: Vector3 = Vector3(d2.x, 0.0, d2.y)
	var fwd: Vector3 = Vector3(d2.y, 0.0, -d2.x)
	_emit_oriented_box(buf, center, right, Vector3.UP, fwd, sx, sy, sz, col_b, col_t, mask)


## Cheap shallow ledge (window sill / lintel): front face + top face only, emitted directly (no auto-orient).
## Ends and soffit of a <= 5 cm projection are sub-pixel beyond a few metres, so they are skipped.
static func _s_ledge(buf: _SurfBuf, p0: Vector2, p1: Vector2, d: Vector2, n2: Vector2, y0: float, y1: float, proj: float, col: Color, gy: float, u0: float) -> void:
	var a_in: Vector2 = p0 - d * proj
	var b_in: Vector2 = p1 + d * proj
	var a: Vector2 = a_in + n2 * proj
	var b: Vector2 = b_in + n2 * proj
	_s_wall(buf, a, b, y0, y1, Vector3(n2.x, 0.0, n2.y), col, col, u0, gy)
	var base: int = buf.v.size()
	buf.v.append(Vector3(a.x, y1, a.y))
	buf.v.append(Vector3(b.x, y1, b.y))
	buf.v.append(Vector3(b_in.x, y1, b_in.y))
	buf.v.append(Vector3(a_in.x, y1, a_in.y))
	var L: float = a.distance_to(b)
	for q: int in range(4):
		buf.n.append(Vector3.UP)
		buf.c.append(col)
	buf.uv.append(Vector2(u0, 0.0))
	buf.uv.append(Vector2(u0 + L, 0.0))
	buf.uv.append(Vector2(u0 + L, proj))
	buf.uv.append(Vector2(u0, proj))
	buf.i.append(base)
	buf.i.append(base + 1)
	buf.i.append(base + 2)
	buf.i.append(base)
	buf.i.append(base + 2)
	buf.i.append(base + 3)


static func _s_col_box(col_faces: PackedVector3Array, center: Vector3, d2: Vector2, sx: float, sy: float, sz: float) -> void:
	var r: Vector3 = Vector3(d2.x, 0.0, d2.y) * (0.5 * sx)
	var f: Vector3 = Vector3(d2.y, 0.0, -d2.x) * (0.5 * sz)
	var u: Vector3 = Vector3(0.0, 0.5 * sy, 0.0)
	var c: Vector3 = center
	_emit_col_quad(col_faces, c - r - u + f, c + r - u + f, c + r + u + f, c - r + u + f, f)
	_emit_col_quad(col_faces, c + r - u - f, c - r - u - f, c - r + u - f, c + r + u - f, -f)
	_emit_col_quad(col_faces, c + r - u + f, c + r - u - f, c + r + u - f, c + r + u + f, r)
	_emit_col_quad(col_faces, c - r - u - f, c - r - u + f, c - r + u + f, c - r + u - f, -r)
	_emit_col_quad(col_faces, c - r + u + f, c + r + u + f, c + r + u - f, c - r + u - f, Vector3.UP)


static func _commit_s_buf(buf: _SurfBuf, material: Material, target_mesh: ArrayMesh) -> ArrayMesh:
	if buf == null or buf.v.is_empty() or buf.i.is_empty():
		return target_mesh
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buf.v
	arrays[Mesh.ARRAY_NORMAL] = buf.n
	arrays[Mesh.ARRAY_TEX_UV] = buf.uv
	arrays[Mesh.ARRAY_COLOR] = buf.c
	if not buf.uv2.is_empty():
		if buf.uv2.size() < buf.v.size():
			buf.uv2.resize(buf.v.size())
		arrays[Mesh.ARRAY_TEX_UV2] = buf.uv2
	arrays[Mesh.ARRAY_INDEX] = buf.i
	target_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		target_mesh.surface_set_material(target_mesh.get_surface_count() - 1, material)
	return target_mesh


static func _shift_new_geometry(
	bufs: Array[_SurfBuf], pre_sizes: PackedInt32Array, col_faces: PackedVector3Array, pre_col: int,
	occ_verts: PackedVector3Array, pre_occ: int, root: Node3D, pre_children: int, dy: float
) -> void:
	if absf(dy) < 1e-5:
		return
	var off: Vector3 = Vector3(0.0, dy, 0.0)
	for s: int in range(bufs.size()):
		var b: _SurfBuf = bufs[s]
		for k: int in range(pre_sizes[s], b.v.size()):
			b.v[k] = b.v[k] + off
	for k2: int in range(pre_col, col_faces.size()):
		col_faces[k2] = col_faces[k2] + off
	for k3: int in range(pre_occ, occ_verts.size()):
		occ_verts[k3] = occ_verts[k3] + off
	if root != null:
		for c_i: int in range(pre_children, root.get_child_count()):
			var ch: Node = root.get_child(c_i)
			if ch is Node3D:
				(ch as Node3D).position += off


# ------------------------------------------------------------------------------
# 9.2 Per-building dispatch (terrain snap + registry + style)
# ------------------------------------------------------------------------------

static func _build_one_building(
	raw: Dictionary,
	b_idx: int,
	local_origin_xz: Vector2,
	bufs: Array[_SurfBuf],
	col_faces: PackedVector3Array,
	occ_verts: PackedVector3Array,
	occ_indices: PackedInt32Array,
	hvac_lists: Array,
	root: Node3D,
	include_colliders: bool,
	include_occluders: bool,
	include_hvac: bool,
	defer: bool = false,
	deferred: Array = []
) -> int:
	# Returns BUILD_* code. With defer=true (worker-thread payload generation) nothing touches nodes or
	# shared caches: landmark builders and legacy flagship builders are queued in `deferred` for the main thread.
	var g: Vector3 = _resolve_ground(raw)
	var gmin: float = g.x
	var gy: float = g.z
	var osm_id: String = _to_str(raw.get("id", ""), "")
	if not osm_id.is_empty() and CampusLandmarkRegistryScript.is_suppressed(osm_id):
		return BUILD_SKIPPED

	# Hand-built landmark (CampusLandmarkRegistry) — falls back to extrusion when missing / failing.
	if not osm_id.is_empty() and CampusLandmarkRegistryScript.is_registered(osm_id):
		if defer:
			deferred.append(raw)
			return BUILD_DEFERRED
		var d: Dictionary = raw.duplicate(false)
		d["ground_min_y"] = gmin
		d["ground_max_y"] = g.y
		d["base_y"] = gy
		var lm: Node3D = CampusLandmarkRegistryScript.try_build(d)
		if lm != null:
			lm.position = Vector3(-local_origin_xz.x, 0.0, -local_origin_xz.y)
			root.add_child(lm)
			return BUILD_LANDMARK

	var spec: Dictionary = _normalize_building_spec(raw, local_origin_xz)
	if spec.is_empty():
		return BUILD_SKIPPED
	var roof_shape: String = spec["roof_shape"] as String
	var short_code: String = spec["short_code"] as String
	var legacy: bool = bool(spec["is_flagship_walkable"]) or roof_shape == "spired_tower" or short_code == "BELL" or roof_shape == "dome"
	if legacy and defer:
		deferred.append(raw)
		return BUILD_DEFERRED
	if legacy:
		# Hollow walkable flagships / bell tower / dome keep their dedicated builders; shift them onto base_y.
		var pre: PackedInt32Array = PackedInt32Array()
		pre.resize(bufs.size())
		for s: int in range(bufs.size()):
			pre[s] = bufs[s].v.size()
		var pre_col: int = col_faces.size()
		var pre_occ: int = occ_verts.size()
		var pre_ch: int = root.get_child_count()
		var old_hvac: Array[Transform3D] = []
		_FOUNDATION_Y = minf(-0.40, (gmin - 0.40) - gy)
		_extrude_single_building(raw, b_idx, local_origin_xz, bufs, col_faces, occ_verts, occ_indices, old_hvac, root, include_colliders, include_occluders, include_hvac)
		_FOUNDATION_Y = -0.40
		_shift_new_geometry(bufs, pre, col_faces, pre_col, occ_verts, pre_occ, root, pre_ch, gy)
		if include_hvac:
			var lst: Array = hvac_lists[0]
			for xf: Transform3D in old_hvac:
				lst.append(Transform3D(xf.basis, xf.origin + Vector3(0.0, gy, 0.0)))
		return BUILD_LEGACY

	var P: Dictionary = _make_profile(raw)
	if str(P["style"]) == "garage":
		_s_build_garage(spec, P, gy, gmin - 0.40, bufs, col_faces, include_colliders)
	else:
		gy = _seat_on_slope(raw, g)
		_s_build_styled(spec, P, gy, gmin - 0.40, bufs, col_faces, occ_verts, occ_indices, hvac_lists, include_colliders, include_occluders, include_hvac)
	return BUILD_STYLED


# ------------------------------------------------------------------------------
# 9.3 Styled facade + roof builder
# ------------------------------------------------------------------------------

static func _s_build_styled(
	spec: Dictionary, P: Dictionary, gy: float, yf: float,
	bufs: Array[_SurfBuf], col_faces: PackedVector3Array,
	occ_verts: PackedVector3Array, occ_indices: PackedInt32Array, hvac_lists: Array,
	include_colliders: bool, include_occluders: bool, include_hvac: bool
) -> void:
	var outer: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var holes: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var H: float = float(spec["height_m"])
	var min_h: float = float(spec["min_height_m"])
	var levels: int = int(spec["levels"])
	if P.has("h_cap"):
		H = minf(H, float(P["h_cap"]))
	if P.has("lv_cap"):
		levels = mini(levels, int(P["lv_cap"]))
	var area: float = float(spec["area_m2"])
	var seed: int = int(P["seed"])
	var style: String = str(P["style"])
	var elevated: bool = min_h > 0.05

	var axes: Dictionary = _compute_principal_axes(outer)
	var half_L: float = float(axes["half_L"])
	var half_W: float = float(axes["half_W"])
	var poly_area: float = absf(OsmCampusLoaderScript.signed_area_xz(outer))
	var rectangularity: float = poly_area / maxf(0.01, 4.0 * half_L * half_W)

	# ---- roof kind & eave height ----
	var roof_kind: String = str(P["roof_kind"])
	if roof_kind != "flat" and half_W < 1.2:
		roof_kind = "flat"
	var obb_ok: bool = holes.is_empty() and rectangularity > 0.82
	if (roof_kind == "barrel" or roof_kind == "mansard" or roof_kind == "glassgable") and not obb_ok:
		roof_kind = "flat" if roof_kind != "glassgable" else "gable"
	var rise: float = 0.0
	match roof_kind:
		"gable", "hip", "glassgable":
			rise = clampf(half_W * float(P["pitch"]), 0.9, 9.0)
		"lowgable":
			rise = clampf(half_W * float(P["pitch"]), 0.4, 3.5)
		"mansard":
			rise = clampf(half_W * 0.3, 0.8, 2.8) * 2.2
		"barrel":
			rise = clampf(half_W * 0.32, 1.2, 9.0)
	var min_wall: float = min_h + (2.4 if style in ["house", "shed", "greenhouse"] else 3.0)
	var eave_rel: float = H
	if roof_kind != "flat":
		eave_rel = clampf(H - rise, minf(min_wall, H), H)
		# Multi-storey halls (Tarkington, Wiley, Windsor, ...: levels=4, height 14 m): every tagged storey stays
		# wall (eave >= levels x 3.2 m) with a modest roof on top (rise <= ~25% of the total height), instead of a
		# wide-footprint rise eating the walls down to ~1 storey.
		if levels >= 2 and style not in ["house", "shed", "greenhouse"]:
			var need_wall: float = min_h + float(levels) * 3.2
			if eave_rel < need_wall:
				eave_rel = need_wall
				if roof_kind != "mansard" and roof_kind != "barrel":
					rise = minf(rise, maxf(1.2, need_wall * 0.33))
	var eave_abs: float = gy + eave_rel
	var flat: bool = roof_kind == "flat"
	var parapet_h: float = float(P["parapet_h"]) if flat else 0.0
	if flat and H < 5.0:
		parapet_h = minf(parapet_h, 0.35)

	# ---- storeys ----
	var floor0: float = gy + min_h
	var usable: float = eave_abs - floor0 - (parapet_h if flat else 0.25)
	var max_st: int = maxi(1, int(floorf(usable / 2.4)))
	var n_st: int = clampi(levels, 1, max_st)
	var gf: float = usable
	var sh: float = usable
	if n_st > 1:
		gf = minf(float(P["gf_h"]), usable * 0.45)
		sh = (usable - gf) / float(n_st - 1)
		if sh < 2.4 or sh > float(P["story_h"]) * 1.6:
			gf = usable / float(n_st)
			sh = gf
	elif style in ["house", "shed", "apartment"] or levels <= 1:
		gf = usable
		sh = usable

	var wall_slot: int = int(P["wall_slot"])
	var wall_buf: _SurfBuf = bufs[wall_slot]
	var trim_buf: _SurfBuf = bufs[int(P["trim_slot"])]
	var stone_buf: _SurfBuf = bufs[SURF_S_STONE]
	var win_buf: _SurfBuf = bufs[SURF_S_WINDOW]
	var cur_buf: _SurfBuf = bufs[SURF_S_CURTAIN]
	var wall_code: float = _sc(int(P["wall_idx"]), float(P["wall_tint"]))
	if wall_slot == SURF_S_CURTAIN:
		wall_code = _sc(int(P["curtain_idx"]), float(P["curtain_lit"]))
	var wall_a: float = float(P["wall_a"])
	var c_wb: Color = Color(0.80, 0.45, wall_code, wall_a)
	var c_wt: Color = Color(1.0, 0.15, wall_code, wall_a)
	var trim_code: float = _sc(int(P["trim_idx"]), float(P["trim_tint"]))
	var c_trim: Color = Color(0.95, 0.25, trim_code, 0.0)
	var c_plinth: Color = Color(0.75, 0.55, _sc(int(P["plinth_idx"]), float(P["trim_tint"])), 0.0)
	var c_plinth_t: Color = Color(0.95, 0.30, c_plinth.b, 0.0)
	var cur_g: float = clampf((maxf(sh, 2.8) - 2.6) / 3.0, 0.0, 1.0)
	var cur_ms: float = 1.2 + _h01(seed, 41) * 0.6
	var c_cur: Color = Color(1.0, cur_g, _sc(int(P["curtain_idx"]), float(P["curtain_lit"])), clampf((cur_ms - 0.9) / 1.8, 0.0, 1.0))
	var win_code: float = _sc(int(P["win_kind"]), float(P["lit"]))
	var win_a: float = float(P["win_pat"]) / 7.0
	var plinth_top: float = gy + float(P["plinth_h"])
	if elevated:
		plinth_top = floor0
	var tudor: bool = bool(P.get("tudor", false)) and not elevated
	var win_sur: bool = bool(P.get("win_surround", false))
	var g_edges: Array = []

	# front (entrance) edge = longest outer edge
	var front_ei: int = 0
	var best_len: float = -1.0
	for ei0: int in range(outer.size()):
		var el0: float = outer[ei0].distance_to(outer[(ei0 + 1) % outer.size()])
		if el0 > best_len:
			best_len = el0
			front_ei = ei0
	# optional facing override (outward normal): the longest edge facing that way becomes the front
	if P.has("front_n"):
		var fdir: Vector2 = (P["front_n"] as Vector2).normalized()
		var best_f: float = -1.0
		for ei1: int in range(outer.size()):
			var fa1: Vector2 = outer[ei1]
			var fb1: Vector2 = outer[(ei1 + 1) % outer.size()]
			var fl1: float = fa1.distance_to(fb1)
			if fl1 < 0.05:
				continue
			var fd1: Vector2 = (fb1 - fa1) / fl1
			if Vector2(fd1.y, -fd1.x).dot(fdir) > 0.9 and fl1 > best_f:
				best_f = fl1
				front_ei = ei1

	var rings: Array[PackedVector2Array] = [outer]
	for hr: PackedVector2Array in holes:
		rings.append(hr)

	var bay_w: float = float(P["bay_w"])
	var ribbon: bool = bool(P["ribbon"])
	var win_budget: int = 1600
	var win_count: int = 0
	var u_acc: float = 0.0
	var door_done: bool = false
	var door_pos: Vector2 = Vector2.ZERO
	var door_n2: Vector2 = Vector2.ZERO
	var door_d: Vector2 = Vector2.ZERO
	var col_y0: float = yf if not elevated else floor0

	if elevated:
		_emit_polygon_cap(stone_buf, outer, holes, floor0, false, c_plinth, 0.3)
		if include_colliders:
			_emit_col_polygon_cap(col_faces, outer, holes, floor0, false)

	for ri: int in range(rings.size()):
		var ring: PackedVector2Array = rings[ri]
		var nv: int = ring.size()
		for ei: int in range(nv):
			var a: Vector2 = ring[ei]
			var b: Vector2 = ring[(ei + 1) % nv]
			var L: float = a.distance_to(b)
			if L < 0.05:
				continue
			var d: Vector2 = (b - a) / L
			var n2: Vector2 = Vector2(d.y, -d.x)
			var n: Vector3 = Vector3(n2.x, 0.0, n2.y)

			# foundation skirt / plinth (projects 5 cm, ends extended so convex corners close)
			if not elevated:
				var pa: Vector2 = a - d * 0.05 + n2 * 0.05
				var pb: Vector2 = b + d * 0.05 + n2 * 0.05
				_s_wall(stone_buf, pa, pb, yf, plinth_top, n, c_plinth, c_plinth_t, u_acc - 0.05, gy)
				_s_quad(stone_buf, Vector3(pa.x, plinth_top, pa.y), Vector3(pb.x, plinth_top, pb.y), Vector3(b.x, plinth_top, b.y), Vector3(a.x, plinth_top, a.y), Vector3.UP, c_plinth_t)

			var curtain_edge: bool = wall_slot == SURF_S_CURTAIN
			if not curtain_edge and float(P["curtain_frac"]) > 0.0 and L >= 8.0:
				curtain_edge = _h01(seed, 300 + ri * 131 + ei) < float(P["curtain_frac"])
			var body_y0: float = plinth_top
			if curtain_edge:
				var cur_top: float = eave_abs - (parapet_h if flat and wall_slot != SURF_S_CURTAIN else 0.0)
				_s_wall(cur_buf, a, b, body_y0, cur_top, n, c_cur, c_cur, u_acc, gy)
				if cur_top < eave_abs - 0.01:
					_s_wall(wall_buf if wall_slot != SURF_S_CURTAIN else trim_buf, a, b, cur_top, eave_abs, n, c_wb, c_wt, u_acc, gy)
				if wall_slot != SURF_S_CURTAIN:
					# metal floor-edge fins every storey give the curtain wall depth
					var fin_buf: _SurfBuf = bufs[SURF_S_METAL]
					var c_fin: Color = Color(0.9, 0.2, _sc(int(P["trim_idx"]) if int(P["trim_slot"]) == SURF_S_METAL else 0, 0.5), 0.0)
					var yk: float = floor0 + gf
					var guard: int = 0
					while yk < cur_top - 0.5 and guard < 60:
						_s_band(fin_buf, a, b, d, n2, yk - 0.06, yk + 0.06, 0.06, c_fin, gy, u_acc, false)
						yk += sh
						guard += 1
			else:
				_s_wall(wall_buf, a, b, body_y0, eave_abs, n, c_wb, c_wt, u_acc, gy)
			if include_colliders:
				_emit_col_wall_quad(col_faces, a, b, col_y0, eave_abs, n)

			# trims
			if bool(P["belt"]) and n_st > 1 and not curtain_edge:
				var by: float = floor0 + gf
				_s_band(trim_buf, a, b, d, n2, by - 0.14, by + 0.10, 0.05, c_trim, gy, u_acc, false)
			if bool(P["cornice"]) and flat and eave_rel > 6.0:
				_s_band(trim_buf, a, b, d, n2, eave_abs - parapet_h - 0.38, eave_abs - parapet_h - 0.08, 0.13, c_trim, gy, u_acc, false)
			elif not flat and wall_slot != SURF_S_CURTAIN and style != "house" and style != "shed":
				_s_band(trim_buf, a, b, d, n2, eave_abs - 0.32, eave_abs - 0.04, 0.08, c_trim, gy, u_acc, false)

			# windows
			if not curtain_edge and L >= 1.3 and win_count < win_budget and wall_slot != SURF_S_CURTAIN:
				var end_pier: float = maxf(0.55, bay_w * 0.35)
				var avail: float = L - 2.0 * end_pier
				var is_front: bool = ri == 0 and ei == front_ei
				var storefront_edge: bool = bool(P["storefront"]) and ri == 0 and (is_front or L > 9.0)
				for k: int in range(n_st):
					if win_count >= win_budget:
						break
					var ys: float = floor0 + (0.0 if k == 0 else gf + float(k - 1) * sh)
					var s_h: float = gf if k == 0 else sh
					if k == 0 and storefront_edge and not elevated:
						var sf_h: float = clampf(s_h - 1.1, 2.0, 3.6)
						var sx: float = 0.6
						while sx < L - 0.9:
							var sw: float = minf(9.0, L - 0.6 - sx)
							if sw < 1.2:
								break
							_s_window(win_buf, a, d, n2, sx, sw, gy + 0.35, sf_h, 0.07, Color(0.9, _h01(seed, 900 + ei * 7 + int(sx)), _sc(3, 0.75), 5.0 / 7.0))
							win_count += 1
							sx += sw + 0.45
						var sign_c: Color = Color(0.9, 0.3, _sc(3, 0.5), 0.0)
						_s_band(bufs[SURF_S_METAL], a + d * 0.3, b - d * 0.3, d, n2, gy + sf_h + 0.5, gy + sf_h + 1.0, 0.10, sign_c, gy, u_acc, true)
						if is_front and not door_done:
							door_done = true
							door_pos = (a + b) * 0.5
							door_n2 = n2
							door_d = d
						continue
					var sill_off: float = minf(float(P["sill_h"]), s_h * 0.45)
					var wy0: float = ys + sill_off
					if k == 0 and not elevated:
						wy0 = maxf(wy0, plinth_top + 0.12)
					var wh: float = minf(float(P["win_h"]), ys + s_h - 0.30 - wy0)
					if wh < 0.7:
						continue
					if ribbon:
						var rx: float = end_pier
						while rx < L - end_pier - 0.8:
							var rw: float = minf(12.0, L - end_pier - rx)
							if rw < 0.8:
								break
							_s_window(win_buf, a, d, n2, rx, rw, wy0, wh, 0.012, Color(0.9, _h01(seed, 1000 + win_count), win_code, 5.0 / 7.0 if int(P["win_pat"]) != 6 else 6.0 / 7.0))
							win_count += 1
							if bool(P["sills"]):
								_s_ledge(trim_buf, a + d * rx, a + d * (rx + rw), d, n2, wy0 - 0.12, wy0, 0.04, c_trim, gy, u_acc)
							rx += rw + 0.6
						continue
					var nb: int = int(floorf(avail / bay_w))
					var ww: float = bay_w * float(P["win_wf"])
					if nb < 1:
						if avail + 2.0 * end_pier >= ww + 0.6:
							nb = 1
						else:
							continue
					var bay: float = maxf(avail, ww) / float(nb)
					ww = minf(ww, bay - 0.3)
					if ww < 0.35:
						continue
					var start: float = (L - bay * float(nb)) * 0.5
					var door_j: int = nb / 2 if (k == 0 and is_front and not door_done and not elevated) else -1
					for j: int in range(nb):
						var sc: float = start + (float(j) + 0.5) * bay
						if j == door_j:
							door_done = true
							door_pos = a + d * sc
							door_n2 = n2
							door_d = d
							continue
						var s0: float = sc - ww * 0.5
						if win_sur:
							_s_wall(trim_buf, a + d * (s0 - 0.15) + n2 * 0.004, a + d * (s0 + ww + 0.15) + n2 * 0.004, wy0 - 0.05, wy0 + wh + 0.13, n, c_trim, c_trim, u_acc, gy)
						_s_window(win_buf, a, d, n2, s0, ww, wy0, wh, 0.012, Color(0.9, _h01(seed, 1000 + win_count), win_code, win_a))
						win_count += 1
						if bool(P["sills"]):
							_s_ledge(trim_buf, a + d * (s0 - 0.05), a + d * (s0 + ww + 0.05), d, n2, wy0 - 0.10, wy0 - 0.01, 0.05, c_trim, gy, u_acc)
						if bool(P["lintels"]):
							_s_ledge(trim_buf, a + d * (s0 - 0.08), a + d * (s0 + ww + 0.08), d, n2, wy0 + wh, wy0 + wh + 0.24, 0.025, c_trim, gy, u_acc)
			if tudor and ri == 0 and not curtain_edge and not flat and L >= 8.0:
				g_edges.append([a, d, n2, L])
			u_acc += L

	# ---- centred front tower (University Hall): straddles the entrance bay, door moves onto its face ----
	var front_tower: bool = bool(P.get("front_tower", false)) and not elevated and door_done
	var tower_proj: float = 1.4
	if front_tower:
		door_pos = (outer[front_ei] + outer[(front_ei + 1) % outer.size()]) * 0.5
		_s_front_tower(P, door_pos, door_d, door_n2, tower_proj, gy, col_y0, eave_abs, rise, floor0, gf, sh, n_st, bufs, col_faces, include_colliders)

	# ---- twin-tower gatehouse (Cary Quad CQS courtyard face): anchor given in world xz relative to the ring's AABB min ----
	if P.has("gatehouse") and not elevated and not flat:
		var ghd: Dictionary = P["gatehouse"] as Dictionary
		var mn: Vector2 = Vector2(INF, INF)
		for vq: Vector2 in outer:
			mn = Vector2(minf(mn.x, vq.x), minf(mn.y, vq.y))
		var gh_c: Vector2 = mn + (ghd["c"] as Vector2) - (ghd["ref"] as Vector2)
		var gh_n: Vector2 = (ghd["n"] as Vector2).normalized()
		var gh_d: Vector2 = Vector2(-gh_n.y, gh_n.x)
		var gh_half: float = 13.0
		# keep wall gables off the gatehouse span (split the eave edge, keep pieces >= 8 m)
		var kept: Array = []
		for ge: Array in g_edges:
			var ga: Vector2 = ge[0]
			var gd: Vector2 = ge[1]
			var gl: float = float(ge[3])
			if absf(gd.dot(gh_d)) < 0.9 or absf((ga - gh_c).dot(gh_n)) > 3.0:
				kept.append(ge)
				continue
			var t_c: float = (gh_c - ga).dot(gd)
			var t0: float = t_c - gh_half
			var t1: float = t_c + gh_half
			if t1 <= 0.0 or t0 >= gl:
				kept.append(ge)
				continue
			if t0 >= 8.0:
				kept.append([ga, gd, ge[2], t0])
			if gl - t1 >= 8.0:
				kept.append([ga + gd * t1, gd, ge[2], gl - t1])
		g_edges = kept
		_s_gatehouse(P, gh_c, gh_d, gh_n, gy, yf, col_y0, eave_abs, rise, floor0, gf, sh, bufs, col_faces, include_colliders)

	# ---- Tudor / Collegiate-Gothic character (Cary Quad, Windsor): wall gables, dormers, stone quoins ----
	var door_push: float = 0.0
	if tudor:
		if not flat and not g_edges.is_empty():
			door_push = _s_tudor_gables(P, g_edges, roof_kind, obb_ok, axes, rise, gy, yf, plinth_top, eave_abs, floor0, gf, sh, n_st, door_done and not front_tower, door_pos, bufs, col_faces, include_colliders)
		if wall_slot == SURF_S_BRICK:
			_s_quoins(trim_buf, outer, plinth_top, eave_abs - 0.36, c_trim, gy, 40)

	# ---- entrance ----
	if door_done:
		var door_at: Vector2 = door_pos + door_n2 * (tower_proj if front_tower else door_push)
		_s_entrance(P, gy, yf, door_at, door_d, door_n2, gf, bufs, col_faces, include_colliders)

	# ---- roof ----
	var deck_y: float = NAN
	if flat:
		deck_y = _s_flat_roof(outer, holes, P, gy, eave_abs, parapet_h, axes, bufs, col_faces, include_colliders, H)
	else:
		_s_pitched_roof(roof_kind, obb_ok, spec, P, gy, eave_abs, rise, axes, bufs, col_faces, include_colliders)

	# ---- occluder (opaque masonry only) ----
	if include_occluders and wall_slot != SURF_S_CURTAIN and float(P["curtain_frac"]) < 0.5 and H >= 4.5:
		var pre_occ: int = occ_verts.size()
		_emit_building_occluder(outer, holes, "", "", eave_rel, eave_rel, min_h, false, false, occ_verts, occ_indices)
		for k_o: int in range(pre_occ, occ_verts.size()):
			occ_verts[k_o] = occ_verts[k_o] + Vector3(0.0, gy, 0.0)

	# ---- rooftop HVAC ----
	if include_hvac and flat and is_finite(deck_y) and float(P["hvac"]) > 0.0 and area >= 120.0 and H >= 4.0:
		_s_scatter_hvac(outer, holes, axes, P, deck_y, area, hvac_lists)


## Limestone quoins on the convex outer corners: alternating long / short blocks (0.56 m courses) proud of both faces.
## Corners need >= 2.2 m on both edges (skips the 1-2 m OSM jogs). ~4 tris per course.
static func _s_quoins(buf: _SurfBuf, ring: PackedVector2Array, y0: float, y1: float, c: Color, gy: float, max_corners: int) -> void:
	var n: int = ring.size()
	var done: int = 0
	if y1 - y0 < 1.0:
		return
	for i: int in range(n):
		if done >= max_corners:
			return
		var p: Vector2 = ring[(i + n - 1) % n]
		var cp: Vector2 = ring[i]
		var q: Vector2 = ring[(i + 1) % n]
		var l_in: float = p.distance_to(cp)
		var l_out: float = cp.distance_to(q)
		if l_in < 2.2 or l_out < 2.2:
			continue
		var d_in: Vector2 = (cp - p) / l_in
		var d_out: Vector2 = (q - cp) / l_out
		if d_in.x * d_out.y - d_in.y * d_out.x < 0.35:
			continue
		var n_in: Vector2 = Vector2(d_in.y, -d_in.x)
		var n_out: Vector2 = Vector2(d_out.y, -d_out.x)
		var n3_in: Vector3 = Vector3(n_in.x, 0.0, n_in.y)
		var n3_out: Vector3 = Vector3(n_out.x, 0.0, n_out.y)
		var pr: float = 0.035
		var y: float = y0
		var k: int = 0
		while y + 0.3 < y1 and k < 40:
			var yt: float = minf(y + 0.56, y1)
			var w_in: float = 0.95 if k % 2 == 0 else 0.5
			var w_out: float = 0.5 if k % 2 == 0 else 0.95
			_s_wall(buf, cp - d_in * w_in + n_in * pr, cp + d_in * pr + n_in * pr, y, yt, n3_in, c, c, 0.0, gy)
			_s_wall(buf, cp - d_out * pr + n_out * pr, cp + d_out * w_out + n_out * pr, y, yt, n3_out, c, c, 0.0, gy)
			y = yt + 0.06
			k += 1
		done += 1


## Tudor / Collegiate-Gothic residence character (profile key "tudor": Cary Quad, Windsor; refs cary_quad_1/2.jpg,
## windsor_1.jpg): along every eave wall, projecting full-height brick bays crowned by parapeted, limestone-coped wall
## gables (finial + kneelers, stone corner strips, paired stone-mullioned windows) alternate with flush wall dormers that
## break the eave line. ~110 tris per bay, ~40 per dormer. Returns the outward push for the entrance when the door
## falls inside a full bay (the door then sits on the bay face).
static func _s_tudor_gables(P: Dictionary, edges: Array, roof_kind: String, obb_ok: bool, axes: Dictionary, rise: float, gy: float, yf: float, plinth_top: float, eave_abs: float, floor0: float, gf: float, sh: float, n_st: int, door_done: bool, door_pos: Vector2, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool) -> float:
	var push: float = 0.0
	if rise < 1.6:
		return push
	var dl: Vector2 = axes["dir_long"] as Vector2
	var W: float = float(axes["half_W"])
	var slope_main: float = rise / maxf(1.0, W if obb_ok else clampf(W, 4.0, 7.5))
	var gw_full: float = clampf((rise - 0.5) / 0.62, 3.4, 7.0)
	var count: int = 0
	for e: Array in edges:
		var a: Vector2 = e[0]
		var d: Vector2 = e[1]
		var n2: Vector2 = e[2]
		var L: float = e[3]
		if obb_ok and roof_kind != "hip" and absf(d.dot(dl)) < 0.85:
			continue  # gable-end wall: the main roof does not slope up from it
		var ng: int = clampi(int(L / 13.0), 1, 5)
		for j: int in range(ng):
			if count >= 30:
				return push
			var full: bool = j % 2 == 0 and L >= 12.0
			var gw: float = gw_full if full else 2.7
			var t: float = L * (float(j) + 0.5) / float(ng)
			if t - gw * 0.5 < 1.0 or t + gw * 0.5 > L - 1.0:
				continue
			var pos: Vector2 = a + d * t
			var on_door: bool = door_done and pos.distance_to(door_pos) < gw * 0.5 + 0.3
			if on_door and not full:
				continue
			var proj: float = 0.45 if full else maxf(0.25, float(P["overhang"]) + 0.08)
			if on_door:
				push = proj
			var dd: float = clampf(minf(gw * (0.62 if full else 0.55), rise - 0.5) / slope_main + 0.6, 1.2, 7.0)
			_s_gable_bay(P, full, on_door, pos, d, n2, gw, proj, dd, rise, gy, yf, plinth_top, eave_abs, floor0, gf, sh, n_st, bufs, col_faces, include_colliders)
			count += 1
	return push


static func _s_gable_bay(P: Dictionary, full: bool, on_door: bool, pos: Vector2, d: Vector2, n2: Vector2, gw: float, proj: float, dd: float, rise: float, gy: float, yf: float, plinth_top: float, eave_abs: float, floor0: float, gf: float, sh: float, n_st: int, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool) -> void:
	var seed: int = int(P["seed"])
	var wall_buf: _SurfBuf = bufs[int(P["wall_slot"])]
	var stone: _SurfBuf = bufs[SURF_S_STONE]
	var roof_buf: _SurfBuf = bufs[SURF_S_ROOF]
	var win_buf: _SurfBuf = bufs[SURF_S_WINDOW]
	var wall_code: float = _sc(int(P["wall_idx"]), float(P["wall_tint"]))
	var wa: float = float(P["wall_a"])
	var c_wb: Color = Color(0.80, 0.45, wall_code, wa)
	var c_wt: Color = Color(1.0, 0.15, wall_code, wa)
	var c_g: Color = Color(0.95, 0.15, wall_code, wa)
	var c_st: Color = Color(0.95, 0.25, _sc(int(P["trim_idx"]), float(P["trim_tint"])), 0.0)
	var c_roof: Color = Color(0.9, 0.3, _sc(int(P["roof_idx"]), float(P["roof_tint"])), 0.0)
	var c_sof: Color = Color(0.7, 0.2, _sc(int(P["soffit_idx"]), 0.5), 0.0)
	var win_code: float = _sc(int(P["win_kind"]), float(P["lit"]))
	var win_a: float = float(P["win_pat"]) / 7.0
	var n3: Vector3 = Vector3(n2.x, 0.0, n2.y)
	var d3: Vector3 = Vector3(d.x, 0.0, d.y)
	var up: Vector3 = Vector3.UP
	var hw: float = gw * 0.5
	var gh: float = minf(gw * (0.62 if full else 0.55), rise - 0.5)
	var f: Vector2 = pos + n2 * proj
	var fa: Vector2 = f - d * hw
	var yb: float = eave_abs
	var slope_g: float = gh / maxf(0.1, hw)
	if full:
		# projecting full-height bay: brick box (front, sides, top), stone plinth and stone corner strips
		var bc: Vector2 = pos + n2 * (proj * 0.5)
		_s_box(wall_buf, Vector3(bc.x, 0.5 * (yf + eave_abs), bc.y), d, gw, eave_abs - yf, proj, c_wb, c_wt, 1 | 4 | 8 | 16)
		var pc: Vector2 = pos + n2 * ((proj + 0.08) * 0.5)
		_s_box(stone, Vector3(pc.x, 0.5 * (yf + plinth_top), pc.y), d, gw + 0.12, plinth_top - yf, proj + 0.08, c_st, c_st, 1 | 4 | 8 | 16)
		for sg: float in [-1.0, 1.0]:
			var qc: Vector2 = pos + d * (sg * (hw - 0.17)) + n2 * (proj * 0.5 + 0.02)
			_s_box(stone, Vector3(qc.x, 0.5 * (plinth_top + eave_abs), qc.y), d, 0.38, eave_abs - plinth_top, proj + 0.04, c_st, c_st, 1 | (4 if sg > 0.0 else 8))
		# paired, stone-mullioned windows per storey on the bay face
		var ww: float = minf(gw - 1.4, 2.5)
		if ww > 0.9:
			for k: int in range(n_st):
				if k == 0 and on_door:
					continue
				var ys: float = floor0 + (0.0 if k == 0 else gf + float(k - 1) * sh)
				var s_h: float = gf if k == 0 else sh
				var wy0: float = ys + minf(float(P["sill_h"]), s_h * 0.45)
				if k == 0:
					wy0 = maxf(wy0, plinth_top + 0.12)
				var wh: float = minf(float(P["win_h"]) + 0.2, ys + s_h - 0.30 - wy0)
				if wh < 0.7:
					continue
				var s0: float = hw - ww * 0.5
				var w1: float = (ww - 0.18) * 0.5
				_s_wall(stone, fa + d * (s0 - 0.17) + n2 * 0.004, fa + d * (s0 + ww + 0.17) + n2 * 0.004, wy0 - 0.06, wy0 + wh + 0.16, n3, c_st, c_st, 0.0, gy)
				_s_window(win_buf, fa, d, n2, s0, w1, wy0, wh, 0.012, Color(0.9, _h01(seed, 2100 + k * 3), win_code, win_a))
				_s_window(win_buf, fa, d, n2, s0 + w1 + 0.18, w1, wy0, wh, 0.012, Color(0.9, _h01(seed, 2101 + k * 3), win_code, win_a))
				_s_ledge(stone, fa + d * (s0 - 0.2), fa + d * (s0 + ww + 0.2), d, n2, wy0 - 0.16, wy0 - 0.04, 0.06, c_st, gy, 0.0)
		if include_colliders:
			_s_col_box(col_faces, Vector3(bc.x, 0.5 * (yf + eave_abs), bc.y), d, gw, eave_abs - yf, proj)
	else:
		# wall dormer breaking the eave line: face drops below the eave, short brick cheeks back to the wall plane
		var yd0: float = eave_abs - 0.55
		_s_wall(wall_buf, fa, f + d * hw, yd0, yb, n3, c_wb, c_wt, 0.0, gy)
		for sg2: float in [-1.0, 1.0]:
			var e0: Vector2 = pos + d * (sg2 * hw)
			var e1: Vector2 = f + d * (sg2 * hw)
			_s_quad(wall_buf, Vector3(e0.x, yd0, e0.y), Vector3(e1.x, yd0, e1.y), Vector3(e1.x, yb, e1.y), Vector3(e0.x, yb, e0.y), d3 * sg2, c_wb)
		var fb: Vector2 = f + d * hw
		var pa: Vector2 = pos - d * hw
		var pb: Vector2 = pos + d * hw
		_s_quad(stone, Vector3(pa.x, yd0, pa.y), Vector3(pb.x, yd0, pb.y), Vector3(fb.x, yd0, fb.y), Vector3(fa.x, yd0, fa.y), -up, c_st)
	# gable face (parapeted: no roof overhang in front)
	var L0: Vector3 = Vector3(fa.x, yb, fa.y)
	var R0: Vector3 = Vector3(f.x + d.x * hw, yb, f.y + d.y * hw)
	var A0: Vector3 = Vector3(f.x, yb + gh, f.y)
	_s_tri(wall_buf, L0, R0, A0, n3, c_g)
	# attic / dormer window with stone surround
	var aw: float = 1.3 if full else minf(gw - 0.9, 1.6)
	var ay0: float = (yb + 0.25) if full else (eave_abs - 0.4)
	var ah: float = (gh * 0.42) if full else (0.4 + gh * 0.45)
	if ah > 0.5:
		_s_wall(stone, fa + d * (hw - aw * 0.5 - 0.14) + n2 * 0.004, fa + d * (hw + aw * 0.5 + 0.14) + n2 * 0.004, ay0 - 0.08, ay0 + ah + 0.12, n3, c_st, c_st, 0.0, gy)
		_s_window(win_buf, fa, d, n2, hw - aw * 0.5, aw, ay0, ah, 0.012, Color(0.9, _h01(seed, 2200), win_code, win_a))
	# gable roof back into the main roof
	var bk: Vector2 = pos - n2 * dd
	var bl: Vector3 = Vector3(bk.x - d.x * hw, yb, bk.y - d.y * hw)
	var br: Vector3 = Vector3(bk.x + d.x * hw, yb, bk.y + d.y * hw)
	var ba: Vector3 = Vector3(bk.x, yb + gh, bk.y)
	_s_quad(roof_buf, L0, bl, ba, A0, up - d3 * slope_g, c_roof)
	_s_quad(roof_buf, br, R0, A0, ba, up + d3 * slope_g, c_roof)
	_s_tri(wall_buf, br, bl, ba, -n3, c_g)
	if proj > 0.05:
		var wl: Vector3 = Vector3(pos.x - d.x * hw, yb, pos.y - d.y * hw)
		var wr: Vector3 = Vector3(pos.x + d.x * hw, yb, pos.y + d.y * hw)
		_s_quad(stone, wl, L0, R0, wr, -up, c_sof)
	# limestone coping along both rakes, finial at the apex, kneelers at the feet (full bays)
	var cu: Vector3 = Vector3(0.0, 0.3, 0.0)
	var nf: Vector3 = n3 * 0.06
	var nb: Vector3 = n3 * -0.5
	for sg3: float in [-1.0, 1.0]:
		var F: Vector3 = (R0 if sg3 > 0.0 else L0) + nf + d3 * (sg3 * 0.08)
		var A: Vector3 = A0 + nf
		_s_quad(stone, F, A, A + cu, F + cu, n3, c_st)
		_s_quad(stone, F + cu, A + cu, A + cu + nb, F + cu + nb, up + d3 * (sg3 * slope_g), c_st)
	var fin: Vector2 = f - n2 * 0.17
	_s_box(stone, Vector3(fin.x, yb + gh + 0.75, fin.y), d, 0.34, 1.0, 0.34, c_st, c_st, 31)
	if full:
		for sg4: float in [-1.0, 1.0]:
			var kn: Vector2 = f + d * (sg4 * (hw - 0.1)) - n2 * 0.25
			_s_box(stone, Vector3(kn.x, yb + 0.25, kn.y), d, 0.55, 0.5, 0.62, c_st, c_st, 31)


## Crenellated limestone cap: coping slab + merlons round a w x dep rectangle (sides mask: 1 front, 2 back, 4 +d, 8 -d).
static func _s_crenel_cap(buf: _SurfBuf, c2: Vector2, d: Vector2, n2: Vector2, w: float, dep: float, y: float, col: Color, sides: int) -> void:
	_s_box(buf, Vector3(c2.x, y + 0.15, c2.y), d, w + 0.3, 0.3, dep + 0.3, col, col, 63)
	var my: float = y + 0.3 + 0.33
	var fr: Array = [[n2, d, w, dep, 1], [-n2, d, w, dep, 2], [d, n2, dep, w, 4], [-d, n2, dep, w, 8]]
	for f: Array in fr:
		if (sides & int(f[4])) == 0:
			continue
		var fn: Vector2 = f[0]
		var fa: Vector2 = f[1]
		var len_f: float = float(f[2]) + 0.3
		var off: float = (float(f[3]) + 0.3) * 0.5 - 0.17
		var m: int = maxi(2, int(roundf(len_f / 1.2)))
		for i: int in range(m):
			var t: float = -len_f * 0.5 + 0.3 + (len_f - 0.6) * float(i) / float(m - 1)
			var p: Vector2 = c2 + fn * off + fa * t
			_s_box(buf, Vector3(p.x, my, p.y), fa, 0.6, 0.66, 0.34, col, col, 31)


## Paired (mullioned) window with a limestone surround and sill on a face that starts at fa and runs along fd.
static func _s_gh_window(bufs: Array[_SurfBuf], fa: Vector2, fd: Vector2, fn: Vector2, s_mid: float, lights: int, lw: float, y0: float, h: float, c_tr: Color, c_win: Color, gy: float) -> void:
	var gap: float = 0.14
	var tot: float = float(lights) * lw + float(lights - 1) * gap
	var s0: float = s_mid - tot * 0.5
	var n3: Vector3 = Vector3(fn.x, 0.0, fn.y)
	_s_wall(bufs[SURF_S_STONE], fa + fd * (s0 - 0.18) + fn * 0.004, fa + fd * (s0 + tot + 0.18) + fn * 0.004, y0 - 0.08, y0 + h + 0.16, n3, c_tr, c_tr, 0.0, gy)
	for i: int in range(lights):
		_s_window(bufs[SURF_S_WINDOW], fa, fd, fn, s0 + float(i) * (lw + gap), lw, y0, h, 0.012, c_win)
	_s_ledge(bufs[SURF_S_STONE], fa + fd * (s0 - 0.12), fa + fd * (s0 + tot + 0.12), fd, fn, y0 - 0.14, y0 - 0.02, 0.06, c_tr, gy, 0.0)


## Collegiate-Gothic twin-tower gatehouse (Cary Quad, cary_quad_1.jpg): two square brick towers rising well over the
## wing roofs with crenellated limestone caps, a recessed centre bay with a stacked limestone oriel and a stepped stone
## crest panel, and lower crenellated flanking bays each with an arched limestone portal. Stone corner strips and string
## courses throughout. c = face centre on the wall line, d along the face, n2 outward. ~2k tris.
static func _s_gatehouse(P: Dictionary, c: Vector2, d: Vector2, n2: Vector2, gy: float, yf: float, col_y0: float, eave_abs: float, rise: float, floor0: float, gf: float, sh: float, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool) -> void:
	var seed: int = int(P["seed"])
	var wb: _SurfBuf = bufs[int(P["wall_slot"])]
	var st: _SurfBuf = bufs[SURF_S_STONE]
	var c_w: Color = Color(0.9, 0.3, _sc(int(P["wall_idx"]), float(P["wall_tint"])), float(P["wall_a"]))
	var c_tr: Color = Color(0.95, 0.25, _sc(int(P["trim_idx"]), float(P["trim_tint"])), 0.0)
	var win_code: float = _sc(int(P["win_kind"]), float(P["lit"]))
	var win_a: float = float(P["win_pat"]) / 7.0
	var sh2: float = clampf(sh, 2.9, 3.6)
	var r_eff: float = maxf(rise, 3.0)
	var t_top: float = eave_abs + r_eff + 2.4 * sh2
	var c_top: float = t_top - 2.4
	var f_top: float = eave_abs + 0.9
	var tw: float = 4.6
	var t_off: float = 4.9
	var t_proj: float = 1.36
	var fw: float = 5.0
	var f_off: float = t_off + tw * 0.5 + fw * 0.5
	var f_proj: float = 0.45
	var f_dep: float = 3.4
	var plin: float = gy + 0.9
	var wh_max: float = float(P["win_h"])
	var storeys: Array[float] = []
	var yk: float = floor0
	var k: int = 0
	while yk < t_top - 1.6 and k < 14:
		storeys.append(yk)
		yk = floor0 + gf + float(k) * sh2
		k += 1

	# ---- towers ----
	for sgi: int in [-1, 1]:
		var sg: float = float(sgi)
		var bc: Vector2 = c + d * (sg * t_off) + n2 * (t_proj - tw * 0.5)
		_s_box(wb, Vector3(bc.x, 0.5 * (yf + t_top), bc.y), d, tw, t_top - yf, tw, c_w, c_w, 31)
		_s_box(st, Vector3(bc.x, 0.5 * (yf + plin), bc.y), d, tw + 0.12, plin - yf, tw + 0.12, c_tr, c_tr, 15 | 16)
		for cx: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				var q: Vector2 = bc + d * (cx * (tw * 0.5 - 0.17)) + n2 * (cz * (tw * 0.5 - 0.17))
				_s_box(st, Vector3(q.x, 0.5 * (plin + t_top), q.y), d, 0.42, t_top - plin, 0.42, c_tr, c_tr, 15)
		for sy: float in [floor0 + gf - 0.12, f_top - 0.3, t_top - sh2 * 0.95]:
			_s_box(st, Vector3(bc.x, sy, bc.y), d, tw + 0.14, 0.24, tw + 0.14, c_tr, c_tr, 15 | 16)
		_s_crenel_cap(st, bc, d, n2, tw, tw, t_top, c_tr, 15)
		var fa: Vector2 = bc + n2 * (tw * 0.5) - d * (tw * 0.5)
		for si: int in range(storeys.size()):
			var ys: float = storeys[si]
			var s_h: float = (gf if si == 0 else sh2)
			var wy0: float = maxf(ys + minf(float(P["sill_h"]), s_h * 0.4), plin + 0.15)
			var wh: float = minf(wh_max, ys + s_h - 0.45 - wy0)
			if wh < 0.8 or wy0 + wh > t_top - sh2 * 0.95 - 0.25:
				continue
			var cwin: Color = Color(0.9, _h01(seed, 2100 + si * 2 + sgi), win_code, win_a)
			_s_gh_window(bufs, fa, d, n2, tw * 0.5, 2, 0.62, wy0, wh, c_tr, cwin, gy)
			# side windows where the tower stands clear of the wing roof
			if wy0 > eave_abs + r_eff * 0.6:
				var fn2: Vector2 = d * sg
				var fd2: Vector2 = Vector2(-fn2.y, fn2.x)
				var fa2: Vector2 = bc + fn2 * (tw * 0.5) - fd2 * (tw * 0.5)
				_s_gh_window(bufs, fa2, fd2, fn2, tw * 0.5, 1, 0.8, wy0, wh, c_tr, cwin, gy)
		if include_colliders:
			_s_col_box(col_faces, Vector3(bc.x, 0.5 * (col_y0 + t_top), bc.y), d, tw, t_top - col_y0, tw)

	# ---- recessed centre bay: stacked limestone oriel + stepped crest panel ----
	var cw: float = 2.0 * (t_off - tw * 0.5) + 0.1
	var cdep: float = 3.0
	var cc: Vector2 = c + n2 * (0.08 - cdep * 0.5)
	_s_box(wb, Vector3(cc.x, 0.5 * (yf + c_top), cc.y), d, cw, c_top - yf, cdep, c_w, c_w, 31)
	_s_box(st, Vector3(cc.x, 0.5 * (yf + plin), cc.y), d, cw, plin - yf, cdep + 0.1, c_tr, c_tr, 1 | 16)
	_s_box(st, Vector3(cc.x, c_top + 0.15, cc.y), d, cw + 0.1, 0.3, cdep + 0.3, c_tr, c_tr, 63)
	var pc: Vector2 = c + n2 * 0.14
	_s_box(st, Vector3(pc.x, c_top - 0.7, pc.y), d, cw - 0.8, 1.8, 0.16, c_tr, c_tr, 1 | 4 | 8 | 16 | 32)
	_s_box(st, Vector3(pc.x, c_top + 0.3 + 0.6, pc.y), d, 2.6, 1.2, 0.5, c_tr, c_tr, 31)
	_s_box(st, Vector3(pc.x, c_top + 0.3 + 1.2 + 0.45, pc.y), d, 1.3, 0.9, 0.5, c_tr, c_tr, 31)
	var crest: Vector2 = c + n2 * 0.3
	var c_crest: Color = Color(0.8, 0.45, _sc(int(P["trim_idx"]), 0.25), 0.0)
	_s_box(st, Vector3(crest.x, c_top - 0.75, crest.y), d, 0.85, 1.1, 0.2, c_crest, c_crest, 1 | 4 | 8 | 16 | 32)
	var o_y0: float = floor0 + gf - 0.25
	var o_y1: float = c_top - 1.75
	var o_w: float = 2.9
	var o_p: float = 0.38
	var oc: Vector2 = c + n2 * (0.08 + o_p * 0.5)
	_s_box(st, Vector3(oc.x, 0.5 * (o_y0 + o_y1), oc.y), d, o_w, o_y1 - o_y0, o_p, c_tr, c_tr, 1 | 4 | 8 | 16 | 32)
	var ofa: Vector2 = c + n2 * (0.08 + o_p) - d * (o_w * 0.5)
	var cfa: Vector2 = c + n2 * 0.08 - d * (cw * 0.5)
	for si2: int in range(storeys.size()):
		var ys2: float = storeys[si2]
		var s_h2: float = (gf if si2 == 0 else sh2)
		var wy2: float = maxf(ys2 + minf(float(P["sill_h"]), s_h2 * 0.4), plin + 0.15)
		var wh2: float = minf(wh_max, ys2 + s_h2 - 0.45 - wy2)
		if wh2 < 0.8:
			continue
		var cw2: Color = Color(0.9, _h01(seed, 2200 + si2), win_code, win_a)
		if si2 == 0:
			_s_gh_window(bufs, cfa, d, n2, cw * 0.5, 3, 0.62, wy2, wh2, c_tr, cw2, gy)
		elif wy2 + wh2 < o_y1 - 0.2:
			for li: int in range(3):
				_s_window(bufs[SURF_S_WINDOW], ofa, d, n2, 0.28 + float(li) * 0.82, 0.68, wy2, wh2, 0.012, cw2)
			_s_ledge(st, ofa + d * 0.1, ofa + d * (o_w - 0.1), d, n2, wy2 - 0.16, wy2 - 0.02, 0.06, c_tr, gy, 0.0)
	if include_colliders:
		_s_col_box(col_faces, Vector3(cc.x, 0.5 * (col_y0 + c_top), cc.y), d, cw, c_top - col_y0, cdep)

	# ---- flanking crenellated bays with arched limestone portals ----
	var c_dark: Color = Color(0.9, 0.5, _sc(5, 0.12), 5.0 / 7.0)
	for sgj: int in [-1, 1]:
		var sgf: float = float(sgj)
		var fc: Vector2 = c + d * (sgf * f_off) + n2 * (f_proj - f_dep * 0.5)
		_s_box(wb, Vector3(fc.x, 0.5 * (yf + f_top), fc.y), d, fw, f_top - yf, f_dep, c_w, c_w, 31)
		_s_box(st, Vector3(fc.x, 0.5 * (yf + plin), fc.y), d, fw + 0.1, plin - yf, f_dep + 0.1, c_tr, c_tr, 15 | 16)
		for cx2: float in [-1.0, 1.0]:
			var q2: Vector2 = fc + d * (cx2 * (fw * 0.5 - 0.15)) + n2 * (f_dep * 0.5 - 0.15)
			_s_box(st, Vector3(q2.x, 0.5 * (plin + f_top), q2.y), d, 0.36, f_top - plin, 0.36, c_tr, c_tr, 15)
		_s_box(st, Vector3(fc.x, floor0 + gf - 0.12, fc.y), d, fw + 0.12, 0.24, f_dep + 0.12, c_tr, c_tr, 15 | 16)
		_s_crenel_cap(st, fc, d, n2, fw, f_dep, f_top, c_tr, 1 | 4 | 8)
		var ffa: Vector2 = fc + n2 * (f_dep * 0.5) - d * (fw * 0.5)
		var n3f: Vector3 = Vector3(n2.x, 0.0, n2.y)
		# portal: deep dark opening, limestone surround, shouldered (Tudor) arch head and a hood mould
		var pw: float = 2.2
		var ph: float = minf(3.3, gf + 0.4)
		var ps0: float = fw * 0.5 - pw * 0.5
		_s_wall(st, ffa + d * (ps0 - 0.55) + n2 * 0.004, ffa + d * (ps0 + pw + 0.55) + n2 * 0.004, plin, gy + ph + 0.75, n3f, c_tr, c_tr, 0.0, gy)
		_s_window(bufs[SURF_S_WINDOW], ffa, d, n2, ps0, pw, gy + 0.02, ph, 0.4, c_dark)
		for sh_i: float in [0.0, 1.0]:
			var shc: Vector2 = ffa + d * (ps0 + 0.3 + sh_i * (pw - 0.6)) + n2 * 0.03
			_s_box(st, Vector3(shc.x, gy + ph - 0.3, shc.y), d, 0.6, 0.6, 0.06, c_tr, c_tr, 1 | 4 | 8 | 32)
		_s_ledge(st, ffa + d * (ps0 - 0.7), ffa + d * (ps0 + pw + 0.7), d, n2, gy + ph + 0.75, gy + ph + 0.95, 0.1, c_tr, gy, 0.0)
		for si3: int in range(1, storeys.size()):
			var ys3: float = storeys[si3]
			var wy3: float = ys3 + minf(float(P["sill_h"]), sh2 * 0.4)
			var wh3: float = minf(wh_max, ys3 + sh2 - 0.45 - wy3)
			if wh3 < 0.8 or wy3 + wh3 > f_top - 0.55:
				continue
			_s_gh_window(bufs, ffa, d, n2, fw * 0.5, 2, 0.66, wy3, wh3, c_tr, Color(0.9, _h01(seed, 2300 + si3 * 2 + sgj), win_code, win_a), gy)
		if include_colliders:
			_s_col_box(col_faces, Vector3(fc.x, 0.5 * (col_y0 + f_top), fc.y), d, fw, f_top - col_y0, f_dep)


## Square brick tower centred on the entrance bay (projects `proj` m out of the front wall), rising above the ridge,
## with stone quoin-less cornice bands, one window per upper storey on its face, belfry openings and a slate spire.
static func _s_front_tower(P: Dictionary, pos: Vector2, d: Vector2, n2: Vector2, proj: float, gy: float, col_y0: float, eave_abs: float, rise: float, floor0: float, gf: float, sh: float, n_st: int, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool) -> void:
	var seed: int = int(P["seed"])
	var tw: float = 5.2
	var t_top: float = eave_abs + rise + 3.6
	var tc2: Vector2 = pos + n2 * (proj - tw * 0.5)
	var wall_slot: int = int(P["wall_slot"])
	var c_tw: Color = Color(0.9, 0.3, _sc(int(P["wall_idx"]), float(P["wall_tint"])), float(P["wall_a"]))
	var c_tr: Color = Color(0.95, 0.25, _sc(int(P["trim_idx"]), float(P["trim_tint"])), 0.0)
	var c_roof: Color = Color(0.9, 0.3, _sc(int(P["roof_idx"]), float(P["roof_tint"])), 0.0)
	var trim_buf: _SurfBuf = bufs[SURF_S_STONE]
	_s_box(bufs[wall_slot], Vector3(tc2.x, 0.5 * (gy + t_top), tc2.y), d, tw, t_top - gy, tw, c_tw, c_tw, 15)
	# limestone base course, belt at the eave line and a projecting cornice at the top
	_s_box(trim_buf, Vector3(tc2.x, gy + 0.8, tc2.y), d, tw + 0.08, 1.6, tw + 0.08, c_tr, c_tr, 15 | 16)
	_s_box(trim_buf, Vector3(tc2.x, eave_abs - 0.2, tc2.y), d, tw + 0.14, 0.36, tw + 0.14, c_tr, c_tr, 15 | 16 | 32)
	_s_box(trim_buf, Vector3(tc2.x, t_top - 0.25, tc2.y), d, tw + 0.5, 0.5, tw + 0.5, c_tr, c_tr, 63)
	# one tall window per upper storey, centred on the tower face
	var face_a: Vector2 = tc2 + n2 * (tw * 0.5) - d * (tw * 0.5)
	var win_code: float = _sc(int(P["win_kind"]), float(P["lit"]))
	for k: int in range(1, n_st):
		var ys: float = floor0 + gf + float(k - 1) * sh
		var wh: float = minf(float(P["win_h"]) + 0.4, sh - 1.0)
		if wh < 0.8:
			continue
		var wy0: float = ys + minf(float(P["sill_h"]), sh * 0.4)
		_s_window(bufs[SURF_S_WINDOW], face_a, d, n2, tw * 0.5 - 0.65, 1.3, wy0, wh, 0.012, Color(0.9, _h01(seed, 1700 + k), win_code, float(P["win_pat"]) / 7.0))
		_s_ledge(trim_buf, face_a + d * (tw * 0.5 - 0.75), face_a + d * (tw * 0.5 + 0.75), d, n2, wy0 + wh, wy0 + wh + 0.28, 0.03, c_tr, gy, 0.0)
	# belfry openings on all four faces above the main roof
	var c_belfry: Color = Color(0.9, 0.5, _sc(5, 0.2), 5.0 / 7.0)
	var bel_h: float = 2.0
	var bel_y: float = t_top - 0.6 - bel_h
	var dirs: Array[Vector2] = [n2, -n2, d, -d]
	for fn: Vector2 in dirs:
		var fd: Vector2 = Vector2(-fn.y, fn.x)
		var fa: Vector2 = tc2 + fn * (tw * 0.5) - fd * (tw * 0.5)
		_s_window(bufs[SURF_S_WINDOW], fa, fd, fn, tw * 0.5 - 0.7, 1.4, bel_y, bel_h, 0.015, c_belfry)
	# slate pyramidal spire
	var yaw: float = atan2(d.x, d.y) + PI * 0.25
	_emit_tapered_prism_y(bufs[SURF_S_ROOF], tc2, tw * 0.74, 0.06, t_top, t_top + tw * 1.5, 4, yaw, c_roof, c_roof, false)
	if include_colliders:
		_s_col_box(col_faces, Vector3(tc2.x, 0.5 * (col_y0 + t_top), tc2.y), d, tw, t_top - col_y0, tw)


static func _s_entrance(P: Dictionary, gy: float, yf: float, pos: Vector2, d: Vector2, n2: Vector2, gf: float, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool) -> void:
	var style: String = str(P["style"])
	var door_kind: String = str(P["door"])
	var dw: float = 1.0 if style in ["house", "apartment", "shed"] else clampf(float(P["bay_w"]) * 0.75, 1.8, 3.2)
	var dh: float = minf(2.15 if style in ["house", "apartment"] else 2.7, gf - 0.3)
	var stone_buf: _SurfBuf = bufs[SURF_S_STONE]
	var n3: Vector3 = Vector3(n2.x, 0.0, n2.y)
	var a: Vector2 = pos - d * (dw * 0.5)
	if door_kind == "glass":
		_s_window(bufs[SURF_S_WINDOW], a, d, n2, 0.0, dw, gy + 0.02, dh, 0.075, Color(0.9, 0.5, _sc(3, 0.8), 4.0 / 7.0))
	elif door_kind == "metal":
		var rw: float = 3.6 if bool(P["rollup"]) else 1.0
		var rh: float = minf(4.2 if bool(P["rollup"]) else 2.2, gf - 0.2)
		var ra: Vector2 = pos - d * (rw * 0.5) + n2 * 0.06
		_s_wall(bufs[SURF_S_METAL], ra, ra + d * rw, gy + 0.02, gy + rh, n3, Color(0.85, 0.3, _sc(4, 0.75), 0.0), Color(1.0, 0.1, _sc(4, 0.75), 0.0), 0.0, gy)
		dw = rw
		dh = rh
	else:
		var wa: Vector2 = a + n2 * 0.06
		_s_wall(stone_buf, wa, wa + d * dw, gy + 0.02, gy + dh, n3, Color(0.7, 0.4, _sc(7, 0.3), 0.0), Color(0.9, 0.2, _sc(7, 0.3), 0.0), 0.0, gy)
	var c_tr: Color = Color(0.95, 0.25, _sc(int(P["trim_idx"]), 0.5), 0.0)
	var trim_buf: _SurfBuf = bufs[SURF_S_STONE]
	if style in ["academic_brick", "collegiate_gothic", "church", "dorm_tower", "dorm_lowrise"]:
		# limestone surround: jambs + entablature
		var jw: float = 0.38
		var proj: float = 0.14
		var jc0: Vector2 = pos - d * (dw * 0.5 + jw * 0.5) + n2 * (proj * 0.5)
		var jc1: Vector2 = pos + d * (dw * 0.5 + jw * 0.5) + n2 * (proj * 0.5)
		_s_box(trim_buf, Vector3(jc0.x, gy + dh * 0.5 + 0.1, jc0.y), d, jw, dh + 0.2, proj, c_tr, c_tr, 1 | 4 | 8 | 16)
		_s_box(trim_buf, Vector3(jc1.x, gy + dh * 0.5 + 0.1, jc1.y), d, jw, dh + 0.2, proj, c_tr, c_tr, 1 | 4 | 8 | 16)
		var lc: Vector2 = pos + n2 * (proj * 0.6)
		_s_box(trim_buf, Vector3(lc.x, gy + dh + 0.42, lc.y), d, dw + 2.0 * jw + 0.3, 0.55, proj * 1.2, c_tr, c_tr, 1 | 4 | 8 | 16 | 32)
	elif style in ["modern_glass", "commercial", "apartment", "midcentury"]:
		var cc: Vector2 = pos + n2 * 0.9
		var c_can: Color = Color(0.9, 0.2, _sc(0 if style == "modern_glass" else 3, 0.5), 0.0)
		_s_box(bufs[SURF_S_METAL], Vector3(cc.x, gy + dh + 0.35, cc.y), d, dw + 1.6, 0.22, 1.8, c_can, c_can, 63)
	elif style == "house" and bool(P["porch"]):
		var pw: float = 4.2 + _h01(int(P["seed"]), 61) * 2.5
		var pd: float = 2.2
		var pc: Vector2 = pos + n2 * (pd * 0.5 + 0.02)
		var deck_top: float = gy - 0.05
		var c_deck: Color = Color(0.85, 0.35, _sc(7 if _h01(int(P["seed"]), 62) < 0.6 else 1, 0.4), 0.0)
		_s_box(stone_buf, Vector3(pc.x, 0.5 * (yf + deck_top), pc.y), d, pw, maxf(0.1, deck_top - yf), pd, c_deck, c_deck, 31)
		var c_post: Color = Color(1.0, 0.1, _sc(3, 0.5), 0.0)
		for pk: int in range(3):
			var pt: Vector2 = pos + d * ((float(pk) - 1.0) * (pw * 0.5 - 0.15)) + n2 * (pd - 0.15)
			_s_box(stone_buf, Vector3(pt.x, deck_top + 1.3, pt.y), d, 0.16, 2.6, 0.16, c_post, c_post, 15)
		var c_proof: Color = Color(0.9, 0.3, _sc(int(P["roof_idx"]), float(P["roof_tint"])), 0.0)
		_s_box(bufs[SURF_S_ROOF], Vector3(pc.x, deck_top + 2.72, pc.y), d, pw + 0.4, 0.24, pd + 0.3, c_proof, c_proof, 63)
		if include_colliders:
			_s_col_box(col_faces, Vector3(pc.x, 0.5 * (yf + deck_top), pc.y), d, pw, maxf(0.1, deck_top - yf), pd)
		return
	# steps / stoop from the foundation up to the floor
	if gy - yf > 0.15:
		var sw: float = dw + 0.9
		var sd: float = 0.9 + clampf((gy - yf) * 0.8, 0.0, 1.5)
		var stc: Vector2 = pos + n2 * (sd * 0.5 + 0.05)
		var c_st: Color = Color(0.85, 0.4, _sc(1, 0.4), 0.0)
		_s_box(stone_buf, Vector3(stc.x, 0.5 * (yf + gy), stc.y), d, sw, gy - yf, sd, c_st, c_st, 31)
		if include_colliders:
			_s_col_box(col_faces, Vector3(stc.x, 0.5 * (yf + gy), stc.y), d, sw, gy - yf, sd)


## Flat roof: parapet inner faces, coping, deck, optional penthouse. Returns the deck height (HVAC sits on it).
static func _s_flat_roof(
	outer: PackedVector2Array, holes: Array[PackedVector2Array], P: Dictionary, gy: float, top_abs: float, parapet_h: float,
	axes: Dictionary, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool, H: float
) -> float:
	var deck_y: float = top_abs - parapet_h
	var roof_buf: _SurfBuf = bufs[SURF_S_ROOF]
	var wall_slot: int = int(P["wall_slot"])
	var wall_buf: _SurfBuf = bufs[wall_slot if wall_slot != SURF_S_CURTAIN else SURF_S_METAL]
	var wall_code: float = _sc(int(P["wall_idx"]), float(P["wall_tint"]))
	var c_in: Color = Color(0.7, 0.4, wall_code, float(P["wall_a"]))
	var c_roof: Color = Color(0.9, 0.35, _sc(int(P["roof_idx"]), float(P["roof_tint"])), 0.0)
	var cop_buf: _SurfBuf = bufs[int(P["coping_slot"])]
	var c_cop: Color = Color(1.0, 0.2, _sc(int(P["coping_idx"]), float(P["trim_tint"])), 0.0)
	var thick: float = 0.30 if parapet_h > 0.2 else 0.0
	var islands: Array[Dictionary] = []
	if thick > 0.0:
		islands = _deflate_polygon_with_holes(outer, holes, thick, 0.5)
	if islands.is_empty():
		_emit_polygon_cap(roof_buf, outer, holes, deck_y, true, c_roof, 0.25)
	else:
		for isl: Dictionary in islands:
			var io: PackedVector2Array = isl["outer"] as PackedVector2Array
			var ih: Array[PackedVector2Array] = isl["holes"] as Array[PackedVector2Array]
			_emit_polygon_cap(roof_buf, io, ih, deck_y, true, c_roof, 0.25)
			var irings: Array[PackedVector2Array] = [io]
			for hh: PackedVector2Array in ih:
				irings.append(hh)
			for ir: PackedVector2Array in irings:
				var nv: int = ir.size()
				for e: int in range(nv):
					var a: Vector2 = ir[e]
					var b: Vector2 = ir[(e + 1) % nv]
					var L: float = a.distance_to(b)
					if L < 0.02:
						continue
					var d: Vector2 = (a - b) / L
					_s_wall(wall_buf, b, a, deck_y, top_abs, Vector3(d.y, 0.0, -d.x), c_in, c_in, 0.0, gy)
	if include_colliders:
		_emit_col_polygon_cap(col_faces, outer, holes, deck_y, true)
	# coping: lip + cap on every ring edge
	var rings: Array[PackedVector2Array] = [outer]
	for hr: PackedVector2Array in holes:
		rings.append(hr)
	var cw: float = maxf(thick, 0.18) + 0.05
	for ring: PackedVector2Array in rings:
		var nv2: int = ring.size()
		for e2: int in range(nv2):
			var a2: Vector2 = ring[e2]
			var b2: Vector2 = ring[(e2 + 1) % nv2]
			var L2: float = a2.distance_to(b2)
			if L2 < 0.05:
				continue
			var d2: Vector2 = (b2 - a2) / L2
			var n2: Vector2 = Vector2(d2.y, -d2.x)
			var oa: Vector2 = a2 - d2 * 0.04 + n2 * 0.04
			var ob: Vector2 = b2 + d2 * 0.04 + n2 * 0.04
			var ia: Vector2 = a2 - n2 * (cw - 0.04)
			var ib: Vector2 = b2 - n2 * (cw - 0.04)
			_s_wall(cop_buf, oa, ob, top_abs - 0.12, top_abs + 0.05, Vector3(n2.x, 0.0, n2.y), c_cop, c_cop, 0.0, gy)
			_s_quad(cop_buf, Vector3(oa.x, top_abs + 0.05, oa.y), Vector3(ob.x, top_abs + 0.05, ob.y), Vector3(ib.x, top_abs + 0.05, ib.y), Vector3(ia.x, top_abs + 0.05, ia.y), Vector3.UP, c_cop)
	# mechanical penthouse
	if bool(P["penthouse"]) and H > 14.0:
		var dl: Vector2 = axes["dir_long"] as Vector2
		var mid: Vector2 = axes["mid_2d"] as Vector2
		var ds: Vector2 = Vector2(-dl.y, dl.x)
		var pl: float = minf(float(axes["half_L"]) * 0.6, 14.0)
		var pw: float = minf(float(axes["half_W"]) * 0.9, 9.0)
		var ok: bool = pl > 2.0 and pw > 2.0
		if ok:
			for cu: float in [-0.5, 0.5]:
				for cv: float in [-0.5, 0.5]:
					var cpt: Vector2 = mid + dl * (cu * pl) + ds * (cv * pw)
					if not OsmCampusLoaderScript.is_point_inside_polygon_xz(cpt, outer, holes):
						ok = false
		if ok:
			var ph: float = 3.4
			var c_pw: Color = Color(0.85, 0.3, wall_code, float(P["wall_a"]))
			var pen_buf: _SurfBuf = bufs[wall_slot if wall_slot != SURF_S_CURTAIN else SURF_S_METAL]
			_s_box(pen_buf, Vector3(mid.x, deck_y + ph * 0.5, mid.y), dl, pl, ph, pw, c_pw, c_pw, 15)
			var hx: Vector2 = dl * (pl * 0.5)
			var hz: Vector2 = ds * (pw * 0.5)
			var yt: float = deck_y + ph
			var q0: Vector2 = mid - hx - hz
			var q1: Vector2 = mid + hx - hz
			var q2: Vector2 = mid + hx + hz
			var q3: Vector2 = mid - hx + hz
			_s_quad(roof_buf, Vector3(q0.x, yt, q0.y), Vector3(q1.x, yt, q1.y), Vector3(q2.x, yt, q2.y), Vector3(q3.x, yt, q3.y), Vector3.UP, c_roof)
			if include_colliders:
				_s_col_box(col_faces, Vector3(mid.x, deck_y + ph * 0.5, mid.y), dl, pl, ph, pw)
	return deck_y


static func _obb_p(mid: Vector2, dl: Vector2, ds: Vector2, u: float, v: float, y: float) -> Vector3:
	var p: Vector2 = mid + dl * u + ds * v
	return Vector3(p.x, y, p.y)


static func _s_pitched_roof(
	roof_kind: String, obb_ok: bool, spec: Dictionary, P: Dictionary, gy: float, eave_abs: float, rise: float,
	axes: Dictionary, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool
) -> void:
	var outer: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var holes: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var seed: int = int(P["seed"])
	var roof_buf: _SurfBuf = bufs[SURF_S_ROOF]
	var glass: bool = roof_kind == "glassgable"
	if glass:
		roof_buf = bufs[SURF_S_CURTAIN]
	var roof_code: float = _sc(int(P["roof_idx"]), float(P["roof_tint"]))
	var c_roof: Color = Color(0.9, 0.3, roof_code, 0.0)
	if glass:
		c_roof = Color(1.0, 0.2, _sc(2, 0.15), 0.25)
	var wall_slot: int = int(P["wall_slot"])
	var gable_buf: _SurfBuf = bufs[wall_slot]
	var c_gable: Color = Color(0.95, 0.15, _sc(int(P["wall_idx"]), float(P["wall_tint"])), float(P["wall_a"]))
	if wall_slot == SURF_S_CURTAIN:
		c_gable = Color(1.0, 0.2, _sc(int(P["curtain_idx"]), float(P["curtain_lit"])), 0.25)
	if str(P["style"]) == "house" and wall_slot == SURF_S_BRICK and _h01(seed, 71) < 0.6:
		# brick houses often have sided gables
		gable_buf = bufs[SURF_S_SIDING]
		c_gable = Color(0.95, 0.15, _sc(1, (float(_pick_w(seed, 72, [5, 4, 3, 3, 2, 2, 2, 1, 1, 1, 1, 2])) + 0.5) / 12.0), 0.0)
	var soffit_buf: _SurfBuf = bufs[SURF_S_STONE]
	var c_soffit: Color = Color(0.7, 0.2, _sc(int(P["soffit_idx"]), 0.5), 0.0)

	if not obb_ok:
		# Non-rectangular / courtyard footprints: medial-axis multi-wing hip (legacy algorithm) re-coloured.
		var scratch: _SurfBuf = _SurfBuf.new()
		var sub: Array[_SurfBuf] = []
		sub.resize(SURF_COUNT)
		for si: int in range(SURF_COUNT):
			sub[si] = scratch
		sub[SURF_SLATE_METAL] = roof_buf
		sub[SURF_LIMESTONE] = soffit_buf
		var pre_r: int = roof_buf.v.size()
		var pre_s: int = soffit_buf.v.size()
		var center_xz: Vector2 = spec["center_xz"] as Vector2
		var aabb_xz: Rect2 = spec["aabb_xz"] as Rect2
		_build_multi_wing_gabled_roof(true, "", outer, holes, center_xz, aabb_xz, float(spec["area_m2"]), eave_abs, eave_abs + rise - 0.6, sub, col_faces, null, include_colliders, float(P.get("roof_hw", 0.0)))
		for k: int in range(pre_r, roof_buf.c.size()):
			var c0: Color = roof_buf.c[k]
			roof_buf.c[k] = Color(c0.r, c0.g, c_roof.b, c_roof.a)
		var c_eave: Color = Color(0.9, 0.2, _sc(int(P["trim_idx"]), float(P["trim_tint"])), 0.0)
		for k2: int in range(pre_s, soffit_buf.c.size()):
			var c1: Color = soffit_buf.c[k2]
			soffit_buf.c[k2] = Color(c1.r, c1.g, c_eave.b, 0.0)
		return

	var dl: Vector2 = axes["dir_long"] as Vector2
	var mid: Vector2 = axes["mid_2d"] as Vector2
	var ds: Vector2 = Vector2(-dl.y, dl.x)
	var L: float = float(axes["half_L"])
	var W: float = float(axes["half_W"])
	var o: float = float(P["overhang"])
	var slope: float = rise / maxf(0.5, W)
	var ye: float = eave_abs - o * slope
	var yr: float = eave_abs + rise
	var dl3: Vector3 = Vector3(dl.x, 0.0, dl.y)
	var ds3: Vector3 = Vector3(ds.x, 0.0, ds.y)
	var up: Vector3 = Vector3.UP

	match roof_kind:
		"gable", "lowgable", "glassgable":
			var oe: float = o * 0.7
			var A: Vector3 = _obb_p(mid, dl, ds, -L - oe, W + o, ye)
			var B: Vector3 = _obb_p(mid, dl, ds, L + oe, W + o, ye)
			var C: Vector3 = _obb_p(mid, dl, ds, L + oe, 0.0, yr)
			var D: Vector3 = _obb_p(mid, dl, ds, -L - oe, 0.0, yr)
			var E: Vector3 = _obb_p(mid, dl, ds, -L - oe, -W - o, ye)
			var F: Vector3 = _obb_p(mid, dl, ds, L + oe, -W - o, ye)
			_s_quad(roof_buf, A, B, C, D, up + ds3 * slope, c_roof)
			_s_quad(roof_buf, F, E, D, C, up - ds3 * slope, c_roof)
			if not glass:
				_s_quad(soffit_buf, A, B, C, D, -up, c_soffit)
				_s_quad(soffit_buf, F, E, D, C, -up, c_soffit)
				# fascia boards
				var fa: Color = Color(0.95, 0.2, _sc(3 if str(P["style"]) in ["house", "apartment", "shed"] else int(P["trim_idx"]), 0.5), 0.0)
				_s_quad(soffit_buf, A - Vector3(0, 0.2, 0), B - Vector3(0, 0.2, 0), B, A, ds3, fa)
				_s_quad(soffit_buf, F - Vector3(0, 0.2, 0), E - Vector3(0, 0.2, 0), E, F, -ds3, fa)
			# gable end walls
			for sgn: float in [-1.0, 1.0]:
				var g0: Vector3 = _obb_p(mid, dl, ds, sgn * L, -W, eave_abs)
				var g1: Vector3 = _obb_p(mid, dl, ds, sgn * L, W, eave_abs)
				var g2: Vector3 = _obb_p(mid, dl, ds, sgn * L, 0.0, yr)
				_s_tri(gable_buf, g0, g1, g2, dl3 * sgn, c_gable)
				if include_colliders:
					_emit_col_tri(col_faces, g0, g1, g2, dl3 * sgn)
			if include_colliders:
				_emit_col_quad(col_faces, A, B, C, D, up)
				_emit_col_quad(col_faces, F, E, D, C, up)
		"hip":
			var rl: float = maxf(0.0, L - W)
			var u0: float = -L - o
			var u1: float = L + o
			var v0: float = -W - o
			var v1: float = W + o
			var C2: Vector3 = _obb_p(mid, dl, ds, rl, 0.0, yr)
			var D2: Vector3 = _obb_p(mid, dl, ds, -rl, 0.0, yr)
			var p00: Vector3 = _obb_p(mid, dl, ds, u0, v0, ye)
			var p10: Vector3 = _obb_p(mid, dl, ds, u1, v0, ye)
			var p11: Vector3 = _obb_p(mid, dl, ds, u1, v1, ye)
			var p01: Vector3 = _obb_p(mid, dl, ds, u0, v1, ye)
			_s_quad(roof_buf, p01, p11, C2, D2, up + ds3 * slope, c_roof)
			_s_quad(roof_buf, p10, p00, D2, C2, up - ds3 * slope, c_roof)
			_s_tri(roof_buf, p10, p11, C2, up + dl3 * slope, c_roof)
			_s_tri(roof_buf, p01, p00, D2, up - dl3 * slope, c_roof)
			_s_quad(soffit_buf, p00, p10, p11, p01, -up, c_soffit)
			var fa2: Color = Color(0.95, 0.2, _sc(3 if str(P["style"]) in ["house", "apartment", "shed"] else int(P["trim_idx"]), 0.5), 0.0)
			var dn: Vector3 = Vector3(0.0, 0.2, 0.0)
			_s_quad(soffit_buf, p01 - dn, p11 - dn, p11, p01, ds3, fa2)
			_s_quad(soffit_buf, p10 - dn, p00 - dn, p00, p10, -ds3, fa2)
			_s_quad(soffit_buf, p11 - dn, p10 - dn, p10, p11, dl3, fa2)
			_s_quad(soffit_buf, p00 - dn, p01 - dn, p01, p00, -dl3, fa2)
			if include_colliders:
				_emit_col_quad(col_faces, p01, p11, C2, D2, up)
				_emit_col_quad(col_faces, p10, p00, D2, C2, up)
				_emit_col_tri(col_faces, p10, p11, C2, up)
				_emit_col_tri(col_faces, p01, p00, D2, up)
		"mansard":
			var inset: float = clampf(W * 0.3, 0.8, 2.8)
			var ym: float = eave_abs + rise
			var o2: float = 0.15
			var q00: Vector3 = _obb_p(mid, dl, ds, -L - o2, -W - o2, eave_abs - 0.05)
			var q10: Vector3 = _obb_p(mid, dl, ds, L + o2, -W - o2, eave_abs - 0.05)
			var q11: Vector3 = _obb_p(mid, dl, ds, L + o2, W + o2, eave_abs - 0.05)
			var q01: Vector3 = _obb_p(mid, dl, ds, -L - o2, W + o2, eave_abs - 0.05)
			var t00: Vector3 = _obb_p(mid, dl, ds, -L + inset, -W + inset, ym)
			var t10: Vector3 = _obb_p(mid, dl, ds, L - inset, -W + inset, ym)
			var t11: Vector3 = _obb_p(mid, dl, ds, L - inset, W - inset, ym)
			var t01: Vector3 = _obb_p(mid, dl, ds, -L + inset, W - inset, ym)
			_s_quad(roof_buf, q01, q11, t11, t01, up + ds3, c_roof)
			_s_quad(roof_buf, q10, q00, t00, t10, up - ds3, c_roof)
			_s_quad(roof_buf, q11, q10, t10, t11, up + dl3, c_roof)
			_s_quad(roof_buf, q00, q01, t01, t00, up - dl3, c_roof)
			var c_top: Color = Color(0.9, 0.3, _sc(3, 0.3), 0.0)
			_s_quad(roof_buf, t00, t10, t11, t01, up, c_top)
			_s_quad(soffit_buf, q00, q10, q11, q01, -up, c_soffit)
			if include_colliders:
				_emit_col_polygon_cap(col_faces, outer, holes, eave_abs, true)
		"barrel":
			var segs: int = 12
			var ob: float = o
			var prev_v: float = -W - ob
			var prev_y: float = eave_abs + rise * (1.0 - pow((W + ob) / W, 2.0))
			for k3: int in range(1, segs + 1):
				var vv: float = -W - ob + (2.0 * (W + ob)) * float(k3) / float(segs)
				var yy: float = eave_abs + rise * (1.0 - pow(vv / W, 2.0))
				var b0: Vector3 = _obb_p(mid, dl, ds, -L - ob, prev_v, prev_y)
				var b1: Vector3 = _obb_p(mid, dl, ds, L + ob, prev_v, prev_y)
				var b2: Vector3 = _obb_p(mid, dl, ds, L + ob, vv, yy)
				var b3: Vector3 = _obb_p(mid, dl, ds, -L - ob, vv, yy)
				var nh: Vector3 = up - ds3 * (2.0 * rise * (0.5 * (prev_v + vv)) / (W * W)) * 0.5
				_s_quad(roof_buf, b0, b1, b2, b3, nh, c_roof)
				_s_quad(soffit_buf, b0, b1, b2, b3, -nh, c_soffit)
				if include_colliders:
					_emit_col_quad(col_faces, b0, b1, b2, b3, nh)
				prev_v = vv
				prev_y = yy
			# arched end walls
			for sgn2: float in [-1.0, 1.0]:
				var pv: float = -W
				var py: float = eave_abs
				for k4: int in range(1, segs + 1):
					var v2: float = -W + 2.0 * W * float(k4) / float(segs)
					var y2: float = eave_abs + rise * (1.0 - pow(v2 / W, 2.0))
					var e0: Vector3 = _obb_p(mid, dl, ds, sgn2 * L, pv, eave_abs)
					var e1: Vector3 = _obb_p(mid, dl, ds, sgn2 * L, v2, eave_abs)
					var e2: Vector3 = _obb_p(mid, dl, ds, sgn2 * L, v2, y2)
					var e3: Vector3 = _obb_p(mid, dl, ds, sgn2 * L, pv, py)
					_s_quad(gable_buf, e0, e1, e2, e3, dl3 * sgn2, c_gable)
					if include_colliders:
						_emit_col_quad(col_faces, e0, e1, e2, e3, dl3 * sgn2)
					pv = v2
					py = y2

	# chimney (houses)
	if bool(P["chimney"]) and (roof_kind == "gable" or roof_kind == "hip"):
		var cu: float = (L * 0.55) * (1.0 if _h01(seed, 81) < 0.5 else -1.0)
		var cv: float = W * 0.25
		var cpt: Vector3 = _obb_p(mid, dl, ds, cu, cv, 0.0)
		var ch_top: float = yr + 0.9
		var ch_bot: float = eave_abs - 0.5
		var c_ch: Color = Color(0.85, 0.35, _sc([0, 1, 3][_pick_w(seed, 82, [50, 25, 25])], _h01(seed, 83)), 0.0)
		_s_box(bufs[SURF_S_BRICK], Vector3(cpt.x, 0.5 * (ch_top + ch_bot), cpt.z), dl, 0.75, ch_top - ch_bot, 0.75, c_ch, c_ch, 31)
	# steeple (churches)
	if bool(P["steeple"]):
		var tw: float = clampf(W * 0.7, 3.0, 6.5)
		var tu: float = -L + tw * 0.5
		var tp: Vector3 = _obb_p(mid, dl, ds, tu, 0.0, 0.0)
		var t_top: float = yr + tw * 0.9
		var c_tw: Color = Color(0.9, 0.3, _sc(int(P["wall_idx"]), float(P["wall_tint"])), float(P["wall_a"]))
		_s_box(bufs[wall_slot], Vector3(tp.x, 0.5 * (gy + t_top), tp.z), dl, tw, t_top - gy, tw, c_tw, c_tw, 15)
		var c_belfry: Color = Color(0.9, 0.5, _sc(5, 0.2), 5.0 / 7.0)
		for sg: float in [-1.0, 1.0]:
			var fa3: Vector2 = Vector2(tp.x, tp.z) + dl * (sg * tw * 0.5) - ds * (sg * 0.6)
			_s_window(bufs[SURF_S_WINDOW], fa3, ds * sg, Vector2(dl.x, dl.y) * sg, 0.0, 1.2, t_top - 3.2, 2.2, 0.015, c_belfry)
		var yaw: float = atan2(dl.x, dl.y) + PI * 0.25
		_emit_tapered_prism_y(bufs[SURF_S_ROOF], Vector2(tp.x, tp.z), tw * 0.72, 0.06, t_top, t_top + tw * 2.4, 4, yaw, c_roof, c_roof, false)
		if include_colliders:
			_s_col_box(col_faces, Vector3(tp.x, 0.5 * (gy + t_top), tp.z), dl, tw, t_top - gy, tw)


# ------------------------------------------------------------------------------
# 9.4 Open-deck parking garages
# ------------------------------------------------------------------------------

static func _s_build_garage(spec: Dictionary, P: Dictionary, gy: float, yf: float, bufs: Array[_SurfBuf], col_faces: PackedVector3Array, include_colliders: bool) -> void:
	var outer: PackedVector2Array = spec["outer_ring"] as PackedVector2Array
	var holes: Array[PackedVector2Array] = spec["hole_rings"] as Array[PackedVector2Array]
	var H: float = float(spec["height_m"])
	var seed: int = int(P["seed"])
	var stone: _SurfBuf = bufs[SURF_S_STONE]
	var roof: _SurfBuf = bufs[SURF_S_ROOF]
	var top_rel: float = maxf(3.05, H - 1.1)
	var n_decks: int = maxi(1, int(roundf(top_rel / 3.05)))
	var fh: float = top_rel / float(n_decks)
	var c_slab: Color = Color(0.8, 0.5, _sc(6, _h01(seed, 91)), 0.0)
	var c_deck: Color = Color(0.9, 0.4, _sc(7, _h01(seed, 92)), 0.0)
	var c_bar: Color = Color(0.85, 0.35, _sc(int(P["trim_idx"]), _h01(seed, 93)), 0.0)
	var brick_spandrel: bool = _h01(seed, 94) < 0.35
	var bar_buf: _SurfBuf = bufs[SURF_S_BRICK] if brick_spandrel else stone
	if brick_spandrel:
		c_bar = Color(0.85, 0.35, _sc([0, 3, 5][_pick_w(seed, 95, [50, 30, 20])], _h01(seed, 96)), 0.0)
	var inner_islands: Array[Dictionary] = _deflate_polygon_with_holes(outer, holes, 0.22, 0.5)
	var rings: Array[PackedVector2Array] = [outer]
	for hr: PackedVector2Array in holes:
		rings.append(hr)
	# ground slab + foundation skirt
	_emit_polygon_cap(roof, outer, holes, gy, true, c_deck, 0.25)
	for k: int in range(0, n_decks + 1):
		var y_k: float = gy + float(k) * fh
		if k > 0:
			_emit_polygon_cap(roof, outer, holes, y_k, true, c_deck, 0.25)
			_emit_polygon_cap(stone, outer, holes, y_k - 0.32, false, c_slab, 0.25)
			if include_colliders:
				_emit_col_polygon_cap(col_faces, outer, holes, y_k, true)
		var bar_y0: float = y_k - 0.32 if k > 0 else yf
		var bar_y1: float = y_k + 1.05
		# perimeter: slab edge + spandrel barrier (outer face), cap and inner face
		var u_acc: float = 0.0
		for ring: PackedVector2Array in rings:
			var nv: int = ring.size()
			for e: int in range(nv):
				var a: Vector2 = ring[e]
				var b: Vector2 = ring[(e + 1) % nv]
				var L: float = a.distance_to(b)
				if L < 0.05:
					continue
				var d: Vector2 = (b - a) / L
				var n2: Vector2 = Vector2(d.y, -d.x)
				var n: Vector3 = Vector3(n2.x, 0.0, n2.y)
				if k > 0:
					_s_wall(stone, a, b, y_k - 0.32, y_k, n, c_slab, c_slab, u_acc, gy)
				_s_wall(bar_buf, a, b, maxf(bar_y0, y_k - (0.32 if k > 0 else gy - yf + 0.0)) if k > 0 else yf, bar_y1, n, c_bar, c_bar, u_acc, gy)
				var ia: Vector2 = a - n2 * 0.22
				var ib: Vector2 = b - n2 * 0.22
				_s_quad(bar_buf, Vector3(a.x, bar_y1, a.y), Vector3(b.x, bar_y1, b.y), Vector3(ib.x, bar_y1, ib.y), Vector3(ia.x, bar_y1, ia.y), Vector3.UP, c_bar)
				if include_colliders:
					_emit_col_wall_quad(col_faces, a, b, bar_y0, bar_y1, n)
				u_acc += L
		for isl: Dictionary in inner_islands:
			var io: PackedVector2Array = isl["outer"] as PackedVector2Array
			var irs: Array[PackedVector2Array] = [io]
			for ih: PackedVector2Array in (isl["holes"] as Array[PackedVector2Array]):
				irs.append(ih)
			for ir: PackedVector2Array in irs:
				var nvi: int = ir.size()
				for ei: int in range(nvi):
					var ia2: Vector2 = ir[ei]
					var ib2: Vector2 = ir[(ei + 1) % nvi]
					var L2: float = ia2.distance_to(ib2)
					if L2 < 0.05:
						continue
					var d2: Vector2 = (ia2 - ib2) / L2
					_s_wall(bar_buf, ib2, ia2, y_k, bar_y1, Vector3(d2.y, 0.0, -d2.x), c_bar, c_bar, 0.0, gy)
	var top_y: float = gy + float(n_decks) * fh
	# columns: perimeter (every ~8.5 m) + interior grid
	var c_colm: Color = Color(0.8, 0.45, _sc(6, _h01(seed, 97)), 0.0)
	for ring2: PackedVector2Array in rings:
		var nv2: int = ring2.size()
		for e2: int in range(nv2):
			var a2: Vector2 = ring2[e2]
			var b2: Vector2 = ring2[(e2 + 1) % nv2]
			var L3: float = a2.distance_to(b2)
			if L3 < 1.0:
				continue
			var d3: Vector2 = (b2 - a2) / L3
			var n3: Vector2 = Vector2(d3.y, -d3.x)
			var nc: int = maxi(1, int(roundf(L3 / 8.5)))
			for ci: int in range(nc):
				var pt: Vector2 = a2 + d3 * (L3 * float(ci) / float(nc)) - n3 * 0.45
				_s_box(stone, Vector3(pt.x, 0.5 * (gy + top_y), pt.y), d3, 0.5, top_y - gy, 0.5, c_colm, c_colm, 15)
	var axes: Dictionary = _compute_principal_axes(outer)
	var dl: Vector2 = axes["dir_long"] as Vector2
	var ds: Vector2 = Vector2(-dl.y, dl.x)
	var mid: Vector2 = axes["mid_2d"] as Vector2
	var hL: float = float(axes["half_L"])
	var hW: float = float(axes["half_W"])
	var nu: int = int(floorf(hL * 2.0 / 8.5))
	var nvv: int = int(floorf(hW * 2.0 / 16.0))
	for iu: int in range(1, nu):
		for iv: int in range(1, nvv + 1):
			var uu: float = -hL + float(iu) * (2.0 * hL / float(nu))
			var vv: float = -hW + float(iv) * (2.0 * hW / float(nvv + 1))
			var gp: Vector2 = mid + dl * uu + ds * vv
			if OsmCampusLoaderScript.is_point_inside_polygon_xz(gp, outer, holes) and _min_distance_to_rings(gp, outer, holes) > 2.0:
				_s_box(stone, Vector3(gp.x, 0.5 * (gy + top_y), gp.y), dl, 0.55, top_y - gy, 0.55, c_colm, c_colm, 15)
				if include_colliders:
					_s_col_box(col_faces, Vector3(gp.x, 0.5 * (gy + top_y), gp.y), dl, 0.55, top_y - gy, 0.55)
	# internal ramp (visible through the open bands): sloped slab between ground and first deck along the long axis
	if hL > 12.0 and hW > 8.0:
		var rv: float = hW * 0.15
		var rw: float = 6.0
		var ru0: float = -hL * 0.55
		var ru1: float = hL * 0.55
		var r0: Vector3 = _obb_p(mid, dl, ds, ru0, rv - rw * 0.5, gy)
		var r1: Vector3 = _obb_p(mid, dl, ds, ru1, rv - rw * 0.5, gy + fh)
		var r2: Vector3 = _obb_p(mid, dl, ds, ru1, rv + rw * 0.5, gy + fh)
		var r3: Vector3 = _obb_p(mid, dl, ds, ru0, rv + rw * 0.5, gy)
		_s_quad(roof, r0, r1, r2, r3, Vector3.UP, c_deck)
		if include_colliders:
			_emit_col_quad(col_faces, r0, r1, r2, r3, Vector3.UP)
	# stair / elevator core (brick + glass strip), rising above the top deck
	if hL > 6.0 and hW > 4.0:
		var cs_u: float = hL - 3.2
		var cs_v: float = hW - 2.6
		var core_c: Vector3 = _obb_p(mid, dl, ds, cs_u, cs_v, 0.0)
		if OsmCampusLoaderScript.is_point_inside_polygon_xz(Vector2(core_c.x, core_c.z), outer, holes):
			var core_top: float = top_y + 3.4
			var c_core: Color = Color(0.85, 0.35, _sc([0, 3, 5][_pick_w(seed, 98, [50, 30, 20])], _h01(seed, 99)), 0.0)
			_s_box(bufs[SURF_S_BRICK], Vector3(core_c.x, 0.5 * (yf + core_top), core_c.z), dl, 5.0, core_top - yf, 4.2, c_core, c_core, 15)
			var c_ct: Color = Color(0.9, 0.3, _sc(3, 0.3), 0.0)
			var hx: Vector2 = dl * 2.5
			var hz: Vector2 = ds * 2.1
			var cc2: Vector2 = Vector2(core_c.x, core_c.z)
			var k0: Vector2 = cc2 - hx - hz
			var k1: Vector2 = cc2 + hx - hz
			var k2: Vector2 = cc2 + hx + hz
			var k3: Vector2 = cc2 - hx + hz
			_s_quad(roof, Vector3(k0.x, core_top, k0.y), Vector3(k1.x, core_top, k1.y), Vector3(k2.x, core_top, k2.y), Vector3(k3.x, core_top, k3.y), Vector3.UP, c_ct)
			# glass strip on the +ds face
			var g_c: Color = Color(1.0, 0.2, _sc(0, 0.6), 0.3)
			var ga: Vector2 = cc2 + hz + ds * 0.02 + dl * 1.0
			var gb: Vector2 = cc2 + hz + ds * 0.02 - dl * 1.0
			var gn: Vector2 = (gb - ga).normalized()
			_s_wall(bufs[SURF_S_CURTAIN], ga, gb, gy + 0.3, core_top - 0.5, Vector3(gn.y, 0.0, -gn.x), g_c, g_c, 0.0, gy)
			if include_colliders:
				_s_col_box(col_faces, Vector3(core_c.x, 0.5 * (yf + core_top), core_c.z), dl, 5.0, core_top - yf, 4.2)
	# light poles on the roof deck
	var c_pole: Color = Color(0.9, 0.3, _sc(1, 0.5), 0.0)
	var np: int = clampi(int(hL * hW / 220.0), 0, 10)
	for pi_i: int in range(np):
		var pu: float = -hL + 3.0 + (2.0 * hL - 6.0) * _h01(seed, 200 + pi_i)
		var pv: float = -hW + 3.0 + (2.0 * hW - 6.0) * _h01(seed, 300 + pi_i)
		var pp: Vector3 = _obb_p(mid, dl, ds, pu, pv, 0.0)
		if OsmCampusLoaderScript.is_point_inside_polygon_xz(Vector2(pp.x, pp.z), outer, holes):
			_s_box(bufs[SURF_S_METAL], Vector3(pp.x, top_y + 3.5, pp.z), dl, 0.14, 7.0, 0.14, c_pole, c_pole, 15)
			_s_box(bufs[SURF_S_METAL], Vector3(pp.x, top_y + 7.0, pp.z), dl, 0.9, 0.15, 0.35, c_pole, c_pole, 63)


# ------------------------------------------------------------------------------
# 9.5 Procedural rooftop HVAC (3 unit types, MultiMesh, fades out at ~700 m)
# ------------------------------------------------------------------------------

static var _hvac_meshes: Array = []


static func _get_hvac_meshes() -> Array:
	if _hvac_meshes.size() == 3:
		return _hvac_meshes
	_hvac_meshes.clear()
	var mat: Material = BuildingMaterialsScript.get_material(BuildingMaterialsScript.KIND_METAL)
	var galv_b: Color = Color(0.75, 0.4, _sc(5, 0.5), 0.0)
	var galv_t: Color = Color(1.0, 0.1, _sc(5, 0.5), 0.0)
	var black: Color = Color(0.8, 0.2, _sc(3, 0.5), 0.0)
	var white_b: Color = Color(0.8, 0.4, _sc(6, 0.5), 0.0)
	var white_t: Color = Color(1.0, 0.1, _sc(6, 0.5), 0.0)
	var fwd2: Vector2 = Vector2(1.0, 0.0)
	# 0: packaged rooftop unit
	var b0: _SurfBuf = _SurfBuf.new()
	_s_box(b0, Vector3(0.0, 0.62, 0.0), fwd2, 2.6, 1.24, 1.5, galv_b, galv_t, 63)
	_s_box(b0, Vector3(-0.9, 1.30, 0.0), fwd2, 0.7, 0.12, 1.3, galv_b, galv_t, 63)
	_emit_tapered_prism_y(b0, Vector2(0.55, 0.0), 0.48, 0.48, 1.24, 1.42, 12, 0.0, black, black, true)
	_s_box(b0, Vector3(0.0, 0.05, 0.0), fwd2, 2.8, 0.1, 1.7, black, black, 31)
	# 1: exhaust fan / curb
	var b1: _SurfBuf = _SurfBuf.new()
	_s_box(b1, Vector3(0.0, 0.2, 0.0), fwd2, 0.95, 0.4, 0.95, galv_b, galv_t, 31)
	_emit_tapered_prism_y(b1, Vector2.ZERO, 0.38, 0.30, 0.4, 0.95, 12, 0.0, galv_b, galv_t, false)
	_emit_tapered_prism_y(b1, Vector2.ZERO, 0.52, 0.10, 0.95, 1.18, 12, 0.0, galv_t, galv_t, true)
	# 2: air-cooled chiller with fan deck
	var b2: _SurfBuf = _SurfBuf.new()
	_s_box(b2, Vector3(0.0, 1.0, 0.0), fwd2, 5.0, 2.0, 2.2, white_b, white_t, 63)
	for fi: int in range(3):
		_emit_tapered_prism_y(b2, Vector2(-1.6 + 1.6 * float(fi), 0.0), 0.62, 0.62, 2.0, 2.35, 12, 0.0, black, black, true)
	_s_box(b2, Vector3(0.0, 0.08, 0.0), fwd2, 5.3, 0.16, 2.4, black, black, 31)
	for bb: _SurfBuf in [b0, b1, b2]:
		var m: ArrayMesh = _commit_s_buf(bb, mat, ArrayMesh.new())
		_hvac_meshes.append(m)
	return _hvac_meshes


static func _s_scatter_hvac(outer: PackedVector2Array, holes: Array[PackedVector2Array], axes: Dictionary, P: Dictionary, deck_y: float, area: float, hvac_lists: Array) -> void:
	var seed: int = int(P["seed"])
	var target: int = clampi(int(roundf(area / 250.0 * float(P["hvac"]))), 1, 14)
	var dl: Vector2 = axes["dir_long"] as Vector2
	var ds: Vector2 = Vector2(-dl.y, dl.x)
	var mid: Vector2 = axes["mid_2d"] as Vector2
	var hL: float = float(axes["half_L"])
	var hW: float = float(axes["half_W"])
	var base_yaw: float = atan2(dl.y, dl.x)
	var placed: Array[Vector2] = []
	var tries: int = target * 5
	for t: int in range(tries):
		if placed.size() >= target:
			break
		var u: float = (-0.85 + 1.7 * _h01(seed, 500 + t * 2)) * hL
		var v: float = (-0.80 + 1.6 * _h01(seed, 501 + t * 2)) * hW
		var p: Vector2 = mid + dl * u + ds * v
		var kind: int = _pick_w(seed, 700 + t, [55, 30, 15 if area > 1500.0 else 0])
		var clear_r: float = [1.9, 1.0, 3.0][kind]
		if not OsmCampusLoaderScript.is_point_inside_polygon_xz(p, outer, holes):
			continue
		if _min_distance_to_rings(p, outer, holes) < clear_r + 0.9:
			continue
		var close: bool = false
		for q: Vector2 in placed:
			if q.distance_squared_to(p) < (clear_r + 2.2) * (clear_r + 2.2):
				close = true
				break
		if close:
			continue
		placed.append(p)
		var s: float = 0.85 + 0.4 * _h01(seed, 800 + t)
		var yaw: float = base_yaw + (PI * 0.5 if _h01(seed, 900 + t) < 0.5 else 0.0)
		# Basis rotates mesh +X onto the long axis; Godot yaw is about +Y with x' = cos, z' = -sin.
		var basis: Basis = Basis(Vector3.UP, -yaw).scaled(Vector3(s, s, s))
		var lst: Array = hvac_lists[kind]
		lst.append(Transform3D(basis, Vector3(p.x, deck_y + 0.01, p.y)))
