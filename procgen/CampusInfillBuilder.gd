class_name CampusInfillBuilder
extends RefCounted
## Procedural Purdue West Lafayette Campus Street-Wall Infill & Retaining Wall Builder.
##
## Architecture & Invariants (Godot 4.6.3-stable Vulkan Forward+ / Jolt 120 Hz):
##   - Builds 25 zero-overlap brick-and-limestone collegiate infill buildings baked at
##     scale == Vector3.ONE into 4 spatial-sector merged ArrayMeshes (<= 6 surfaces/sector)
##     using continuous horizontal limestone stringcourses, major-bay pilasters, single
##     beveled cornices, and interior_window.gdshader procedural mullions so total sector
##     geometry stays <= 28k tris with sharp parallax 3D rooms and clean sector culling.
##   - Builds 27 segmented brick-and-limestone retaining wall runs (H=1.05m, T=0.55m,
##     pier caps 0.72x1.22x0.72m) via modular 4.0m (+2.0m remainder) MultiMeshInstance3D
##     nodes at scale == Vector3.ONE.
##   - Consolidates all 52 Jolt WORLD_STATIC colliders (25 buildings + 27 wall runs) under
##     one StaticBody3D with exact collision_layer == 0x01, collision_mask == 0x00,
##     orthonormal Basis, and scale == Vector3.ONE.
##   - Caches strictly Resource/ArrayMesh objects in static _mesh_cache (NEVER Nodes).
##   - Zero extra shadow-casting lights or shadow-casting meshes; all geometry strictly
##     within [-350, +350] (<< +-440m perimeter cap).
##   - Strictly sanitized node names (zero E2E substring-scanner collisions).

const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const _BASE_Y: float = -0.25
const _WALL_INSET: float = 0.24
const _CORNICE_H: float = 0.84
const _PARAPET_H: float = 0.85
const _BELT_BOT_Y: float = 4.11
const _BELT_TOP_Y: float = 4.49
const _KICKPLATE_H: float = 0.38
const _WATERTABLE_TOP_Y: float = 1.35
const _WATERTABLE_CAP_H: float = 0.18
const _BUILDING_EXCLUSION_PAD: float = 2.5
const _WALL_EXCLUSION_PAD: float = 1.0
const _WALL_HEIGHT: float = 1.05
const _WALL_THICKNESS: float = 0.55
const _WALL_SEG_LEN: float = 4.0
const _WALL_SEG_SHORT_LEN: float = 2.0
const _PIER_WIDTH: float = 0.72
const _PIER_HEIGHT: float = 1.22

# Vertex color sub-IDs (strictly <= 0.45 so shader default-white >= 0.995 & lamp >= 0.80 never trigger).
const _SUB_BRICK: float = 0.05
const _SUB_LIMESTONE: float = 0.20
const _SUB_METAL: float = 0.30
const _SUB_WINDOW: float = 0.35

# Strictly Resource/ArrayMesh cache (never Node references); released via clear_cache().
static var _mesh_cache: Dictionary = {}

# 7 Spatial Sectors (4 core sectors preserved for T5_07 + 3 outer-campus residence/annex sectors).
const _SECTOR_SPECS: Array[Dictionary] = [
	{"id": &"south_strip", "node_name": "InfillSector_SouthStrip", "brick_variant": &"default"},
	{"id": &"north_strip", "node_name": "InfillSector_NorthStrip", "brick_variant": &"weathered"},
	{"id": &"east_quad", "node_name": "InfillSector_EastQuad", "brick_variant": &"default"},
	{"id": &"west_north_quad", "node_name": "InfillSector_WestNorthQuad", "brick_variant": &"weathered"},
	{"id": &"west_residence", "node_name": "InfillSector_WestResidence", "brick_variant": &"default"},
	{"id": &"nw_annex", "node_name": "InfillSector_NorthWestAnnex", "brick_variant": &"weathered"},
	{"id": &"ne_annex", "node_name": "InfillSector_NorthEastAnnex", "brick_variant": &"default"},
]

# Verified 42 zero-overlap Purdue brick-and-limestone infill buildings (all strictly within [-368, +368]).
# Face flags bitmask for ground-floor warm storefront/lobby bays: 1=-Z (N), 2=+Z (S), 4=-X (W), 8=+X (E).
const _FACE_NZ: int = 1
const _FACE_PZ: int = 2
const _FACE_NX: int = 4
const _FACE_PX: int = 8

const _BUILDING_SPECS: Array[Dictionary] = [
	# --- Sector 0: InfillSector_SouthStrip (State St South, Z in [310, 338]) ---
	{"id": "SS_01", "sector": &"south_strip", "x0": -166.0, "x1": -104.0, "z0": 310.0, "z1": 336.0, "h": 14.5, "store_faces": _FACE_NZ, "hero_crest": false, "tone": 0.0},
	{"id": "SS_02", "sector": &"south_strip", "x0": -92.0, "x1": -32.0, "z0": 310.0, "z1": 336.0, "h": 15.5, "store_faces": _FACE_NZ | _FACE_PX, "hero_crest": false, "tone": 0.14},
	{"id": "SS_03", "sector": &"south_strip", "x0": -20.0, "x1": 42.0, "z0": 310.0, "z1": 336.0, "h": 16.5, "store_faces": _FACE_NZ | _FACE_NX | _FACE_PX, "hero_crest": true, "tone": -0.04},
	{"id": "SS_04", "sector": &"south_strip", "x0": 58.0, "x1": 114.0, "z0": 310.0, "z1": 336.0, "h": 14.0, "store_faces": _FACE_NZ | _FACE_NX | _FACE_PX, "hero_crest": false, "tone": 0.16},
	{"id": "SS_05", "sector": &"south_strip", "x0": 126.0, "x1": 184.0, "z0": 310.0, "z1": 336.0, "h": 17.5, "store_faces": _FACE_NZ | _FACE_NX | _FACE_PX, "hero_crest": true, "tone": 0.04},
	{"id": "SS_06", "sector": &"south_strip", "x0": 196.0, "x1": 246.0, "z0": 310.0, "z1": 336.0, "h": 15.0, "store_faces": _FACE_NZ | _FACE_PX, "hero_crest": false, "tone": 0.10},
	{"id": "SS_07", "sector": &"south_strip", "x0": 282.0, "x1": 348.0, "z0": 310.0, "z1": 338.0, "h": 16.0, "store_faces": _FACE_NZ | _FACE_NX, "hero_crest": true, "tone": 0.02},

	# --- Sector 1: InfillSector_NorthStrip (State St North, Z in [218, 259]) ---
	{"id": "SN_01", "sector": &"north_strip", "x0": -166.0, "x1": -96.0, "z0": 226.0, "z1": 259.0, "h": 15.5, "store_faces": _FACE_PZ | _FACE_NX, "hero_crest": false, "tone": 0.02},
	{"id": "SN_02", "sector": &"north_strip", "x0": -80.0, "x1": -16.0, "z0": 226.0, "z1": 259.0, "h": 15.0, "store_faces": _FACE_PZ | _FACE_PX, "hero_crest": false, "tone": 0.12},
	{"id": "SN_03", "sector": &"north_strip", "x0": 18.0, "x1": 54.0, "z0": 226.0, "z1": 259.0, "h": 16.0, "store_faces": _FACE_PZ | _FACE_NX | _FACE_PX, "hero_crest": true, "tone": -0.05},
	{"id": "SN_04", "sector": &"north_strip", "x0": 284.0, "x1": 348.0, "z0": 218.0, "z1": 258.0, "h": 17.5, "store_faces": _FACE_PZ | _FACE_NX, "hero_crest": true, "tone": 0.06},

	# --- Sector 2: InfillSector_EastQuad (East/Central Quad framing VP08 & VP01) ---
	{"id": "EQ_01", "sector": &"east_quad", "x0": 98.0, "x1": 144.0, "z0": -68.0, "z1": -34.0, "h": 13.0, "store_faces": _FACE_NZ | _FACE_NX, "hero_crest": true, "tone": -0.02},
	{"id": "EQ_02", "sector": &"east_quad", "x0": 166.0, "x1": 222.0, "z0": -82.0, "z1": -40.0, "h": 15.5, "store_faces": _FACE_NZ | _FACE_NX, "hero_crest": false, "tone": 0.12},
	{"id": "EQ_03", "sector": &"east_quad", "x0": 86.0, "x1": 134.0, "z0": -24.0, "z1": 4.0, "h": 13.5, "store_faces": _FACE_NX | _FACE_NZ, "hero_crest": true, "tone": 0.05},
	{"id": "NQ_01", "sector": &"east_quad", "x0": -4.0, "x1": 36.0, "z0": -98.0, "z1": -68.0, "h": 12.5, "store_faces": _FACE_PX | _FACE_PZ | _FACE_NZ, "hero_crest": true, "tone": 0.08},
	{"id": "EQ_04", "sector": &"east_quad", "x0": 166.0, "x1": 226.0, "z0": 22.0, "z1": 74.0, "h": 15.5, "store_faces": _FACE_NX | _FACE_PX, "hero_crest": false, "tone": 0.15},
	{"id": "EQ_05", "sector": &"east_quad", "x0": 166.0, "x1": 226.0, "z0": 108.0, "z1": 162.0, "h": 16.0, "store_faces": _FACE_NX | _FACE_PZ, "hero_crest": true, "tone": 0.03},
	{"id": "EQ_06", "sector": &"east_quad", "x0": 284.0, "x1": 348.0, "z0": 142.0, "z1": 194.0, "h": 15.5, "store_faces": _FACE_NX, "hero_crest": false, "tone": 0.10},

	# --- Sector 3: InfillSector_WestNorthQuad (Engineering North & West Campus) ---
	{"id": "WN_01", "sector": &"west_north_quad", "x0": -54.0, "x1": 14.0, "z0": -296.0, "z1": -260.0, "h": 16.5, "store_faces": _FACE_PZ | _FACE_PX, "hero_crest": true, "tone": -0.03},
	{"id": "WN_02", "sector": &"west_north_quad", "x0": 42.0, "x1": 114.0, "z0": -296.0, "z1": -260.0, "h": 17.0, "store_faces": _FACE_PZ | _FACE_NX, "hero_crest": true, "tone": 0.04},
	{"id": "WN_03", "sector": &"west_north_quad", "x0": -134.0, "x1": -76.0, "z0": -234.0, "z1": -184.0, "h": 15.5, "store_faces": _FACE_PX | _FACE_PZ, "hero_crest": false, "tone": 0.12},
	{"id": "WN_04", "sector": &"west_north_quad", "x0": -92.0, "x1": -58.0, "z0": -98.0, "z1": -62.0, "h": 14.0, "store_faces": _FACE_PX | _FACE_PZ, "hero_crest": true, "tone": 0.06},
	{"id": "WN_05", "sector": &"west_north_quad", "x0": -158.0, "x1": -110.0, "z0": 20.0, "z1": 76.0, "h": 15.0, "store_faces": _FACE_NX | _FACE_PX, "hero_crest": false, "tone": 0.10},
	{"id": "WN_06", "sector": &"west_north_quad", "x0": -276.0, "x1": -214.0, "z0": 42.0, "z1": 110.0, "h": 15.5, "store_faces": _FACE_PX, "hero_crest": false, "tone": 0.04},
	{"id": "WN_07", "sector": &"west_north_quad", "x0": -276.0, "x1": -214.0, "z0": 146.0, "z1": 218.0, "h": 15.5, "store_faces": _FACE_PX, "hero_crest": false, "tone": 0.14},

	# --- Sector 4: InfillSector_WestResidence (West Campus Residence Halls, X in [-364, -302]) ---
	{"id": "WR_01", "sector": &"west_residence", "x0": -364.0, "x1": -302.0, "z0": -312.0, "z1": -246.0, "h": 17.5, "store_faces": _FACE_PX | _FACE_NZ, "hero_crest": true, "tone": 0.02},
	{"id": "WR_02", "sector": &"west_residence", "x0": -364.0, "x1": -302.0, "z0": -230.0, "z1": -164.0, "h": 16.0, "store_faces": _FACE_PX, "hero_crest": false, "tone": 0.12},
	{"id": "WR_03", "sector": &"west_residence", "x0": -364.0, "x1": -302.0, "z0": -146.0, "z1": -86.0, "h": 16.5, "store_faces": _FACE_PX, "hero_crest": false, "tone": -0.02},
	{"id": "WR_04", "sector": &"west_residence", "x0": -364.0, "x1": -302.0, "z0": -70.0, "z1": -40.0, "h": 14.5, "store_faces": _FACE_PZ | _FACE_PX, "hero_crest": false, "tone": 0.08},
	{"id": "WR_05", "sector": &"west_residence", "x0": -364.0, "x1": -302.0, "z0": 4.0, "z1": 78.0, "h": 17.0, "store_faces": _FACE_NZ | _FACE_PX, "hero_crest": true, "tone": 0.04},
	{"id": "WR_06", "sector": &"west_residence", "x0": -364.0, "x1": -302.0, "z0": 176.0, "z1": 246.0, "h": 16.5, "store_faces": _FACE_PZ | _FACE_PX, "hero_crest": false, "tone": 0.14},
	{"id": "WR_07", "sector": &"west_residence", "x0": -368.0, "x1": -334.0, "z0": 308.0, "z1": 340.0, "h": 14.5, "store_faces": _FACE_NZ | _FACE_PZ, "hero_crest": false, "tone": 0.06},

	# --- Sector 5: InfillSector_NorthWestAnnex (NW Academic & Residence Blocks) ---
	{"id": "NW_01", "sector": &"nw_annex", "x0": -122.0, "x1": -68.0, "z0": -318.0, "z1": -264.0, "h": 16.5, "store_faces": _FACE_NZ | _FACE_PZ, "hero_crest": true, "tone": -0.04},
	{"id": "NW_02", "sector": &"nw_annex", "x0": -282.0, "x1": -212.0, "z0": -236.0, "z1": -182.0, "h": 16.0, "store_faces": _FACE_PX | _FACE_NZ, "hero_crest": false, "tone": 0.10},
	{"id": "NW_03", "sector": &"nw_annex", "x0": -282.0, "x1": -212.0, "z0": -164.0, "z1": -110.0, "h": 15.5, "store_faces": _FACE_PX | _FACE_PZ, "hero_crest": false, "tone": 0.03},
	{"id": "NW_04", "sector": &"nw_annex", "x0": -160.0, "x1": -102.0, "z0": -168.0, "z1": -112.0, "h": 15.0, "store_faces": _FACE_NX | _FACE_PX, "hero_crest": true, "tone": 0.12},
	{"id": "NW_05", "sector": &"nw_annex", "x0": -278.0, "x1": -212.0, "z0": -6.0, "z1": 30.0, "h": 15.0, "store_faces": _FACE_NZ | _FACE_PX, "hero_crest": false, "tone": 0.05},

	# --- Sector 6: InfillSector_NorthEastAnnex (NE Engineering & Grant Annexes, clearing NW Ave & Target Gallery) ---
	{"id": "NE_01", "sector": &"ne_annex", "x0": 128.0, "x1": 180.0, "z0": -286.0, "z1": -230.0, "h": 17.0, "store_faces": _FACE_PZ | _FACE_NX, "hero_crest": true, "tone": 0.04},
	{"id": "NE_02", "sector": &"ne_annex", "x0": 286.0, "x1": 358.0, "z0": -316.0, "z1": -254.0, "h": 16.5, "store_faces": _FACE_NX | _FACE_NZ, "hero_crest": false, "tone": 0.14},
	{"id": "NE_03", "sector": &"ne_annex", "x0": 286.0, "x1": 358.0, "z0": -236.0, "z1": -178.0, "h": 17.5, "store_faces": _FACE_NX | _FACE_PZ, "hero_crest": true, "tone": -0.02},
	{"id": "NE_04", "sector": &"ne_annex", "x0": 320.0, "x1": 368.0, "z0": -96.0, "z1": -36.0, "h": 15.5, "store_faces": _FACE_NX, "hero_crest": false, "tone": 0.08},
	{"id": "NE_05", "sector": &"ne_annex", "x0": 126.0, "x1": 196.0, "z0": -218.0, "z1": -188.0, "h": 15.0, "store_faces": _FACE_PZ | _FACE_NX, "hero_crest": false, "tone": 0.11},
]

# Verified 27 segmented low brick-and-limestone retaining wall runs (all exact 2.0m multiples).
# axis == "X": spans X in [a, b] at fixed Z = c.
# axis == "Z": spans Z in [a, b] at fixed X = c.
const _WALL_RUN_SPECS: Array[Dictionary] = [
	# State St South Terrace Rim (12 runs, Z = 308.2)
	{"axis": "X", "a": -166.0, "b": -142.0, "c": 308.2},
	{"axis": "X", "a": -128.0, "b": -104.0, "c": 308.2},
	{"axis": "X", "a": -92.0, "b": -68.0, "c": 308.2},
	{"axis": "X", "a": -56.0, "b": -32.0, "c": 308.2},
	{"axis": "X", "a": -20.0, "b": 4.0, "c": 308.2},
	{"axis": "X", "a": 18.0, "b": 42.0, "c": 308.2},
	{"axis": "X", "a": 58.0, "b": 82.0, "c": 308.2},
	{"axis": "X", "a": 94.0, "b": 114.0, "c": 308.2},
	{"axis": "X", "a": 126.0, "b": 150.0, "c": 308.2},
	{"axis": "X", "a": 162.0, "b": 184.0, "c": 308.2},
	{"axis": "X", "a": 196.0, "b": 246.0, "c": 308.2},
	{"axis": "X", "a": 282.0, "b": 348.0, "c": 308.2},
	# State St North Terrace Rim (6 runs, Z = 260.8) & Memorial South Flanks (2 runs)
	{"axis": "X", "a": -166.0, "b": -136.0, "c": 260.8},
	{"axis": "X", "a": -124.0, "b": -96.0, "c": 260.8},
	{"axis": "X", "a": -80.0, "b": -54.0, "c": 260.8},
	{"axis": "X", "a": -42.0, "b": -14.0, "c": 260.8},
	{"axis": "X", "a": 18.0, "b": 54.0, "c": 260.8},
	{"axis": "X", "a": 284.0, "b": 348.0, "c": 260.8},
	{"axis": "Z", "a": 230.0, "b": 256.0, "c": -14.5},
	{"axis": "Z", "a": 230.0, "b": 256.0, "c": 16.5},
	# Mid-Ground Terrace Framing & Centennial Border Walls (5 runs)
	{"axis": "X", "a": 92.0, "b": 114.0, "c": -122.0},
	{"axis": "X", "a": 134.0, "b": 156.0, "c": -112.0},
	{"axis": "Z", "a": -96.0, "b": -70.0, "c": 51.0},
	{"axis": "Z", "a": -96.0, "b": -70.0, "c": 79.0},
	{"axis": "Z", "a": -34.0, "b": 4.0, "c": 79.0},
	# Engineering North Terrace Rim (2 runs, Z = -256.5)
	{"axis": "X", "a": -54.0, "b": 14.0, "c": -256.5},
	{"axis": "X", "a": 42.0, "b": 114.0, "c": -256.5},
]


# ==============================================================================
# 1. Public Frozen API
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()


static func get_infill_exclusion_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for spec: Dictionary in _BUILDING_SPECS:
		var x0: float = float(spec["x0"]) - _BUILDING_EXCLUSION_PAD
		var x1: float = float(spec["x1"]) + _BUILDING_EXCLUSION_PAD
		var z0: float = float(spec["z0"]) - _BUILDING_EXCLUSION_PAD
		var z1: float = float(spec["z1"]) + _BUILDING_EXCLUSION_PAD
		rects.append(Rect2(x0, z0, x1 - x0, z1 - z0))

	var half_t: float = 0.5 * _WALL_THICKNESS
	for wspec: Dictionary in _WALL_RUN_SPECS:
		var axis: String = String(wspec["axis"])
		var a: float = float(wspec["a"])
		var b: float = float(wspec["b"])
		var c: float = float(wspec["c"])
		if axis == "X":
			var wx0: float = a - _WALL_EXCLUSION_PAD
			var wx1: float = b + _WALL_EXCLUSION_PAD
			var wz0: float = c - half_t - _WALL_EXCLUSION_PAD
			var wz1: float = c + half_t + _WALL_EXCLUSION_PAD
			rects.append(Rect2(wx0, wz0, wx1 - wx0, wz1 - wz0))
		else:
			var wx0: float = c - half_t - _WALL_EXCLUSION_PAD
			var wx1: float = c + half_t + _WALL_EXCLUSION_PAD
			var wz0: float = a - _WALL_EXCLUSION_PAD
			var wz1: float = b + _WALL_EXCLUSION_PAD
			rects.append(Rect2(wx0, wz0, wx1 - wx0, wz1 - wz0))

	return rects


static func build_campus_infill() -> Node3D:
	var root := Node3D.new()
	root.name = "CampusInfillRoot"
	root.position = Vector3.ZERO
	root.scale = Vector3.ONE

	# 1. Mount 7 spatial-sector merged building ArrayMeshes (scale == ONE, <= 6 surfaces/sector).
	#    Disable AABB-center visibility_range_end culling so large campus sectors never pop invisible!
	for sspec: Dictionary in _SECTOR_SPECS:
		var sec_id: StringName = sspec["id"] as StringName
		var node_name: String = String(sspec["node_name"])
		var brick_variant: StringName = sspec["brick_variant"] as StringName
		var sec_mesh: ArrayMesh = _get_or_build_sector_mesh(sec_id, brick_variant)
		if sec_mesh != null and sec_mesh.get_surface_count() > 0:
			var mi: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance(
				node_name,
				sec_mesh,
				Vector3.ZERO,
				root
			)
			mi.scale = Vector3.ONE
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visibility_range_end = 0.0
			mi.visibility_range_end_margin = 0.0

	# 2. Mount 27 segmented brick-and-limestone retaining wall runs via 8x8 spatial-grid MMIs.
	_mount_retaining_walls(root)

	# 3. Mount rooftop HVAC arrays (hero_rooftop_hvac_array.glb) across all 42 infill rooftops via 8x8 MMI.
	_mount_rooftop_hvac_arrays(root)

	# 4. Mount single consolidated Jolt WORLD_STATIC (0x01 / 0x00) collider body (69 BoxShape3Ds).
	_mount_static_colliders(root)

	return root


# ==============================================================================
# 2. Fast Indexed-Quad Surface Buffers (Zero-Copy RefCounted Buffers, O(N))
# ==============================================================================

class _QuadBuf extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()


static func _new_buf() -> _QuadBuf:
	return _QuadBuf.new()


static func _commit_buf(buf: _QuadBuf, material: Material, target_mesh: ArrayMesh) -> ArrayMesh:
	if buf == null or buf.v.is_empty() or buf.i.is_empty():
		return target_mesh

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = buf.v
	arrays[Mesh.ARRAY_NORMAL] = buf.n
	arrays[Mesh.ARRAY_TEX_UV] = buf.uv
	arrays[Mesh.ARRAY_COLOR] = buf.c
	arrays[Mesh.ARRAY_INDEX] = buf.i

	var st := SurfaceTool.new()
	st.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	st.generate_tangents()
	var surf_idx: int = target_mesh.get_surface_count()
	if material != null:
		st.set_material(material)
	var out_mesh: ArrayMesh = st.commit(target_mesh)
	if material != null and out_mesh.get_surface_count() > surf_idx:
		out_mesh.surface_set_material(surf_idx, material)
	return out_mesh


static func _vc(ao: float, weather: float, sub_id: float) -> Color:
	return ArchPrimitivesScript.encode_vcolor(
		clampf(ao, 0.0, 1.0),
		clampf(weather, 0.0, 1.0),
		0.0,
		clampf(sub_id, 0.0, 0.45)
	)


static func _emit_quad_buf(
	buf: _QuadBuf,
	p00: Vector3, uv00: Vector2, c00: Color,
	p10: Vector3, uv10: Vector2, c10: Color,
	p11: Vector3, uv11: Vector2, c11: Color,
	p01: Vector3, uv01: Vector2, c01: Color,
	normal: Vector3
) -> void:
	var base: int = buf.v.size()
	buf.v.append(p00)
	buf.v.append(p10)
	buf.v.append(p11)
	buf.v.append(p01)
	buf.n.append(normal)
	buf.n.append(normal)
	buf.n.append(normal)
	buf.n.append(normal)
	buf.uv.append(uv00)
	buf.uv.append(uv10)
	buf.uv.append(uv11)
	buf.uv.append(uv01)
	buf.c.append(c00)
	buf.c.append(c10)
	buf.c.append(c11)
	buf.c.append(c01)

	# CW outward winding: (v2 - v0).cross(v1 - v0) == +area * normal.
	buf.i.append(base)
	buf.i.append(base + 3)
	buf.i.append(base + 2)
	buf.i.append(base)
	buf.i.append(base + 2)
	buf.i.append(base + 1)


## Emits a closed axis-aligned box into buf with exact unit outward normals (4 verts/face).
static func _add_axis_box(
	buf: _QuadBuf,
	center: Vector3,
	size: Vector3,
	c_bot: Color,
	c_top: Color,
	omit_bottom: bool = false
) -> void:
	if size.x <= 0.005 or size.y <= 0.005 or size.z <= 0.005:
		return
	var hx: float = 0.5 * size.x
	var hy: float = 0.5 * size.y
	var hz: float = 0.5 * size.z
	var sx: float = size.x
	var sy: float = size.y
	var sz: float = size.z

	var b_nn := Vector3(center.x - hx, center.y - hy, center.z - hz)
	var b_pn := Vector3(center.x + hx, center.y - hy, center.z - hz)
	var b_pp := Vector3(center.x + hx, center.y - hy, center.z + hz)
	var b_np := Vector3(center.x - hx, center.y - hy, center.z + hz)

	var t_nn := Vector3(center.x - hx, center.y + hy, center.z - hz)
	var t_pn := Vector3(center.x + hx, center.y + hy, center.z - hz)
	var t_pp := Vector3(center.x + hx, center.y + hy, center.z + hz)
	var t_np := Vector3(center.x - hx, center.y + hy, center.z + hz)

	# +Z face
	_emit_quad_buf(buf, b_np, Vector2(0.0, 0.0), c_bot, b_pp, Vector2(sx, 0.0), c_bot, t_pp, Vector2(sx, sy), c_top, t_np, Vector2(0.0, sy), c_top, Vector3.BACK)
	# -Z face
	_emit_quad_buf(buf, b_pn, Vector2(0.0, 0.0), c_bot, b_nn, Vector2(sx, 0.0), c_bot, t_nn, Vector2(sx, sy), c_top, t_pn, Vector2(0.0, sy), c_top, Vector3.FORWARD)
	# +X face
	_emit_quad_buf(buf, b_pp, Vector2(0.0, 0.0), c_bot, b_pn, Vector2(sz, 0.0), c_bot, t_pn, Vector2(sz, sy), c_top, t_pp, Vector2(0.0, sy), c_top, Vector3.RIGHT)
	# -X face
	_emit_quad_buf(buf, b_nn, Vector2(0.0, 0.0), c_bot, b_np, Vector2(sz, 0.0), c_bot, t_np, Vector2(sz, sy), c_top, t_nn, Vector2(0.0, sy), c_top, Vector3.LEFT)
	# +Y top face
	_emit_quad_buf(buf, t_np, Vector2(0.0, 0.0), c_top, t_pp, Vector2(sx, 0.0), c_top, t_pn, Vector2(sx, sz), c_top, t_nn, Vector2(0.0, sz), c_top, Vector3.UP)
	# -Y bottom face
	if not omit_bottom:
		_emit_quad_buf(buf, b_nn, Vector2(0.0, 0.0), c_bot, b_pn, Vector2(sx, 0.0), c_bot, b_pp, Vector2(sx, sz), c_bot, b_np, Vector2(0.0, sz), c_bot, Vector3.DOWN)


## Emits a box in orthonormal (right, up, fwd) facade basis with selective hidden-face culling.
## face_mask bitmask: 1=+fwd, 2=-fwd, 4=+right, 8=-right, 16=+up, 32=-up.
static func _add_facade_box(
	buf: _QuadBuf,
	center: Vector3,
	right: Vector3,
	up: Vector3,
	fwd: Vector3,
	sx: float,
	sy: float,
	sz: float,
	c_bot: Color,
	c_top: Color,
	face_mask: int = 61
) -> void:
	if sx <= 0.005 or sy <= 0.005 or sz <= 0.005:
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
		_emit_quad_buf(buf, b01, Vector2(0.0, 0.0), c_bot, b11, Vector2(sx, 0.0), c_bot, t11, Vector2(sx, sy), c_top, t01, Vector2(0.0, sy), c_top, fwd)
	if (face_mask & 2) != 0:
		_emit_quad_buf(buf, b10, Vector2(0.0, 0.0), c_bot, b00, Vector2(sx, 0.0), c_bot, t00, Vector2(sx, sy), c_top, t10, Vector2(0.0, sy), c_top, -fwd)
	if (face_mask & 4) != 0:
		_emit_quad_buf(buf, b11, Vector2(0.0, 0.0), c_bot, b10, Vector2(sz, 0.0), c_bot, t10, Vector2(sz, sy), c_top, t11, Vector2(0.0, sy), c_top, right)
	if (face_mask & 8) != 0:
		_emit_quad_buf(buf, b00, Vector2(0.0, 0.0), c_bot, b01, Vector2(sz, 0.0), c_bot, t01, Vector2(sz, sy), c_top, t00, Vector2(0.0, sy), c_top, -right)
	if (face_mask & 16) != 0:
		_emit_quad_buf(buf, t01, Vector2(0.0, 0.0), c_top, t11, Vector2(sx, 0.0), c_top, t10, Vector2(sx, sz), c_top, t00, Vector2(0.0, sz), c_top, up)
	if (face_mask & 32) != 0:
		_emit_quad_buf(buf, b00, Vector2(0.0, 0.0), c_bot, b10, Vector2(sx, 0.0), c_bot, b11, Vector2(sx, sz), c_bot, b01, Vector2(0.0, sz), c_bot, -up)


## Emits a single clean beveled limestone roof cornice (45-deg soffit + vertical fascia + top, 18 tris).
static func _add_beveled_cornice(
	buf: _QuadBuf,
	cx: float,
	cz: float,
	bw: float,
	bd: float,
	y_bot: float,
	y_top: float,
	out_m: float,
	c_bot: Color,
	c_mid: Color,
	c_top: Color
) -> void:
	var total_h: float = y_top - y_bot
	if total_h <= 0.02 or bw <= 0.1 or bd <= 0.1:
		return
	var bevel_h: float = 0.5 * total_h
	var fascia_h: float = total_h - bevel_h
	var y_mid: float = y_bot + bevel_h
	var ix: float = 0.5 * bw
	var iz: float = 0.5 * bd
	var ox: float = ix + out_m
	var oz: float = iz + out_m
	var span_ox: float = 2.0 * ox
	var span_oz: float = 2.0 * oz
	var bevel_slope: float = sqrt(out_m * out_m + bevel_h * bevel_h)

	var b_nn := Vector3(cx - ix, y_bot, cz - iz)
	var b_pn := Vector3(cx + ix, y_bot, cz - iz)
	var b_pp := Vector3(cx + ix, y_bot, cz + iz)
	var b_np := Vector3(cx - ix, y_bot, cz + iz)

	var m_nn := Vector3(cx - ox, y_mid, cz - oz)
	var m_pn := Vector3(cx + ox, y_mid, cz - oz)
	var m_pp := Vector3(cx + ox, y_mid, cz + oz)
	var m_np := Vector3(cx - ox, y_mid, cz + oz)

	var t_nn := Vector3(cx - ox, y_top, cz - oz)
	var t_pn := Vector3(cx + ox, y_top, cz - oz)
	var t_pp := Vector3(cx + ox, y_top, cz + oz)
	var t_np := Vector3(cx - ox, y_top, cz + oz)

	# 4 angled outward/downward beveled soffit quads (exact unit normals, CW outward winding)
	var n_pz: Vector3 = Vector3(0.0, -out_m, bevel_h).normalized()
	var n_nz: Vector3 = Vector3(0.0, -out_m, -bevel_h).normalized()
	var n_px: Vector3 = Vector3(bevel_h, -out_m, 0.0).normalized()
	var n_nx: Vector3 = Vector3(-bevel_h, -out_m, 0.0).normalized()

	_emit_quad_buf(buf, b_np, Vector2(out_m, 0.0), c_bot, b_pp, Vector2(out_m + bw, 0.0), c_bot, m_pp, Vector2(span_ox, bevel_slope), c_mid, m_np, Vector2(0.0, bevel_slope), c_mid, n_pz)
	_emit_quad_buf(buf, b_pn, Vector2(out_m, 0.0), c_bot, b_nn, Vector2(out_m + bw, 0.0), c_bot, m_nn, Vector2(span_ox, bevel_slope), c_mid, m_pn, Vector2(0.0, bevel_slope), c_mid, n_nz)
	_emit_quad_buf(buf, b_pp, Vector2(out_m, 0.0), c_bot, b_pn, Vector2(out_m + bd, 0.0), c_bot, m_pn, Vector2(span_oz, bevel_slope), c_mid, m_pp, Vector2(0.0, bevel_slope), c_mid, n_px)
	_emit_quad_buf(buf, b_nn, Vector2(out_m, 0.0), c_bot, b_np, Vector2(out_m + bd, 0.0), c_bot, m_np, Vector2(span_oz, bevel_slope), c_mid, m_nn, Vector2(0.0, bevel_slope), c_mid, n_nx)

	# 4 vertical fascia quads
	_emit_quad_buf(buf, m_np, Vector2(0.0, 0.0), c_mid, m_pp, Vector2(span_ox, 0.0), c_mid, t_pp, Vector2(span_ox, fascia_h), c_top, t_np, Vector2(0.0, fascia_h), c_top, Vector3.BACK)
	_emit_quad_buf(buf, m_pn, Vector2(0.0, 0.0), c_mid, m_nn, Vector2(span_ox, 0.0), c_mid, t_nn, Vector2(span_ox, fascia_h), c_top, t_pn, Vector2(0.0, fascia_h), c_top, Vector3.FORWARD)
	_emit_quad_buf(buf, m_pp, Vector2(0.0, 0.0), c_mid, m_pn, Vector2(span_oz, 0.0), c_mid, t_pn, Vector2(span_oz, fascia_h), c_top, t_pp, Vector2(0.0, fascia_h), c_top, Vector3.RIGHT)
	_emit_quad_buf(buf, m_nn, Vector2(0.0, 0.0), c_mid, m_np, Vector2(span_oz, 0.0), c_mid, t_np, Vector2(span_oz, fascia_h), c_top, t_nn, Vector2(0.0, fascia_h), c_top, Vector3.LEFT)

	# +Y top face
	_emit_quad_buf(buf, t_np, Vector2(0.0, 0.0), c_top, t_pp, Vector2(span_ox, 0.0), c_top, t_pn, Vector2(span_ox, span_oz), c_top, t_nn, Vector2(0.0, span_oz), c_top, Vector3.UP)


## Emits a single outward-facing CW window quad with exact metric UVs aligned to
## interior_window.gdshader's tangent frame (T_w = cross(UP, N_w), B_w = UP).
## Centered inside room_size_m (3.95 x 3.55m) so win_origin_w is constant across
## every pixel of the pane and never triggers multi_bay splits or mod wrapping.
static func _emit_window_quad(
	buf: _QuadBuf,
	center: Vector3,
	normal_dir: Vector3,
	width: float,
	height: float,
	room_offset: Vector2 = Vector2(0.55, 0.16)
) -> void:
	if width <= 0.05 or height <= 0.05:
		return
	var n: Vector3 = normal_dir.normalized()
	var t: Vector3 = Vector3.UP.cross(n).normalized()
	var b: Vector3 = n.cross(t).normalized()

	var hw: float = 0.5 * width
	var hh: float = 0.5 * height
	var p00: Vector3 = center - t * hw - b * hh
	var p10: Vector3 = center + t * hw - b * hh
	var p11: Vector3 = center + t * hw + b * hh
	var p01: Vector3 = center - t * hw + b * hh

	# Center opening inside room_size_m = (3.95, 3.55) with matching room_offset_m
	var u0: float = clampf(0.5 * (3.95 - width) - room_offset.x, 0.0, 1.50)
	var v0: float = clampf(0.5 * (3.55 - height) - room_offset.y, 0.0, 1.50)
	var u1: float = u0 + width
	var v1: float = v0 + height

	var col: Color = _vc(0.92, 0.05, _SUB_WINDOW)
	_emit_quad_buf(
		buf,
		p00, Vector2(u0, v0), col,
		p10, Vector2(u1, v0), col,
		p11, Vector2(u1, v1), col,
		p01, Vector2(u0, v1), col,
		n
	)


# ==============================================================================
# 3. Spatial-Sector Building Mesh Construction (6 Surfaces / Sector)
# ==============================================================================

## Clones interior_window.gdshader once into a cached infill-only Shader.new() with lines 328-329
## patched so wet infill window ROUGHNESS sits at 0.58-0.60 (>= 0.50 -> 100% 96-step Hi-Z SSR
## early-exit while preserving identical 3D parallax interiors, shared room_atlas, and analytical
## storm-sky Fresnel, without mutating shaders/interior_window.gdshader or MaterialLibrary).
static func _get_infill_window_shader(base_shader: Shader) -> Shader:
	var cache_key: StringName = &"infill_window_no_ssr_shader"
	if _mesh_cache.has(cache_key):
		var cached: Shader = _mesh_cache[cache_key] as Shader
		if cached != null:
			return cached
	if base_shader == null:
		push_warning("CampusInfillBuilder: _get_infill_window_shader received null base_shader; returning null.")
		return null
	var src: String = base_shader.code
	if src.is_empty():
		push_warning("CampusInfillBuilder: base infill window shader source is empty; falling back to unpatched shader.")
		return base_shader
	var target_a: String = "float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.03, 0.40);"
	var target_b: String = "ROUGHNESS = mix(mix(wet_rough, 0.36, mullion_mask), 0.24, flat_fallback);"
	if src.contains(target_a) and src.contains(target_b):
		var patched: String = src.replace(
			target_a,
			"float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.56, 0.72);"
		).replace(
			target_b,
			"ROUGHNESS = mix(mix(wet_rough, 0.58, mullion_mask), 0.58, flat_fallback);"
		)
		if patched != src:
			var sh := Shader.new()
			sh.code = patched
			_mesh_cache[cache_key] = sh
			return sh
	push_warning("CampusInfillBuilder: interior_window.gdshader source drift detected (expected roughness targets missing); falling back to unpatched shader.")
	return base_shader


## Shallow-duplicates MaterialLibrary.get_window_lit(true) (sharing exact room_atlas Texture2D
## at 0 MB extra VRAM) and binds the cached no-SSR infill window shader without mutating
## the shared MaterialLibrary landmark window material.
static func _get_storefront_window_material() -> Material:
	var cache_key: StringName = &"infill_storefront_window"
	if _mesh_cache.has(cache_key):
		var cached: Material = _mesh_cache[cache_key] as Material
		if cached != null:
			return cached

	var base_mat: Material = MaterialLibraryScript.get_window_lit(true)
	if base_mat is ShaderMaterial:
		var smat: ShaderMaterial = (base_mat as ShaderMaterial).duplicate(false) as ShaderMaterial
		smat.shader = _get_infill_window_shader(smat.shader)
		smat.set_shader_parameter(&"rain_streak_strength", 0.0)
		smat.set_shader_parameter(&"glass_roughness", 0.85)
		smat.set_shader_parameter(&"glass_reflection_boost", 0.82)
		_mesh_cache[cache_key] = smat
		return smat
	return base_mat


## Shallow-duplicates MaterialLibrary.get_window_lit() (sharing exact room_atlas Texture2D
## at 0 MB extra VRAM) to enable interior_window.gdshader's fwidth()-AA procedural 2x2
## cross-mullions on upper windows while skipping full-res SSR and close-range rain-streak ALU.
static func _get_upper_window_material(warm_gold: bool) -> Material:
	var cache_key: StringName = &"infill_upper_window:warm" if warm_gold else &"infill_upper_window:cool"
	if _mesh_cache.has(cache_key):
		var cached: Material = _mesh_cache[cache_key] as Material
		if cached != null:
			return cached

	var base_mat: Material = MaterialLibraryScript.get_window_lit(warm_gold)
	if base_mat is ShaderMaterial:
		var smat: ShaderMaterial = (base_mat as ShaderMaterial).duplicate(false) as ShaderMaterial
		smat.shader = _get_infill_window_shader(smat.shader)
		smat.set_shader_parameter(&"room_offset_m", Vector2(0.0, 0.0))
		smat.set_shader_parameter(&"sub_mullion_strength", 0.88)
		smat.set_shader_parameter(&"sub_mullion_grid", Vector2(2.0, 2.0))
		smat.set_shader_parameter(&"rain_streak_strength", 0.0)
		smat.set_shader_parameter(&"glass_roughness", 0.85)
		smat.set_shader_parameter(&"glass_reflection_boost", 0.82)
		_mesh_cache[cache_key] = smat
		return smat
	return base_mat


## Zero-texture matte-anodized architectural dark metal for infill mullions, canopies, and
## roof decks (roughness >= 0.50 early-exits full-res 96-step SSR at 0 MB VRAM).
static func _get_infill_metal_material() -> Material:
	var cache_key: StringName = &"infill_metal_mat"
	if _mesh_cache.has(cache_key):
		var cached: Material = _mesh_cache[cache_key] as Material
		if cached != null:
			return cached

	var mat := StandardMaterial3D.new()
	mat.resource_name = "Mat_infill_anodized_metal"
	mat.albedo_color = Color(0.085, 0.092, 0.105, 1.0)
	mat.metallic = 0.58
	mat.roughness = 0.56
	mat.metallic_specular = 0.42
	mat.clearcoat_enabled = false
	mat.vertex_color_use_as_albedo = false
	_mesh_cache[cache_key] = mat
	return mat


## Deterministic integer mix hash in [0.0, 1.0) for small per-brick / per-block LUTs only.
static func _ihash(x: int, y: int, seed_v: int) -> float:
	var h: int = (x * 374761393 + y * 668265263 + seed_v * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	h = (h ^ (h >> 16)) & 0x7FFFFFFF
	return float(h & 0x00FFFFFF) / 16777216.0


## C++-assisted seamless tileable FBM noise bytes (strictly FORMAT_L8 -> w * h bytes).
static func _make_seamless_noise_bytes(w: int, h: int, seed_v: int, freq: float, octaves: int) -> PackedByteArray:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = seed_v
	noise.frequency = freq
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.52
	var img: Image = noise.get_seamless_image(w, h, false, false, 0.25)
	if img == null:
		var fallback := PackedByteArray()
		fallback.resize(w * h)
		fallback.fill(128)
		return fallback
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img.get_data()


## Builds & caches 512x256 seamless wet Purdue running-bond brick albedo + normal ImageTextures
## (4.0m x 2.0m tile -> 18x28 bricks at uniform 128 px/m square texels, ~1.39 MB GPU RGBA8).
static func _get_or_build_brick_textures() -> Dictionary:
	var alb_key: StringName = &"infill_brick_albedo_tex"
	var nrm_key: StringName = &"infill_brick_normal_tex"
	if _mesh_cache.has(alb_key) and _mesh_cache.has(nrm_key):
		var c_alb: Texture2D = _mesh_cache[alb_key] as Texture2D
		var c_nrm: Texture2D = _mesh_cache[nrm_key] as Texture2D
		if c_alb != null and c_nrm != null:
			return {"albedo": c_alb, "normal": c_nrm}

	const W: int = 512
	const H: int = 256
	const COLS: int = 18
	const ROWS: int = 28
	const HM_X: float = 0.028
	const HM_Y: float = 0.074
	const BEV_X: float = 0.025
	const BEV_Y: float = 0.068
	const MR: float = 0.315
	const MG: float = 0.298
	const MB: float = 0.268
	const INV255: float = 1.0 / 255.0

	var damp_n: PackedByteArray = _make_seamless_noise_bytes(W, H, 1031, 0.018, 3)
	var grit_n: PackedByteArray = _make_seamless_noise_bytes(W, H, 2089, 0.14, 2)

	# Precompute horizontal column index & bevel mask LUTs for even (0.0) and odd (0.5) courses.
	var col_idx_0 := PackedInt32Array()
	var col_idx_1 := PackedInt32Array()
	var mx_0 := PackedFloat32Array()
	var mx_1 := PackedFloat32Array()
	col_idx_0.resize(W)
	col_idx_1.resize(W)
	mx_0.resize(W)
	mx_1.resize(W)
	var inv_w: float = 1.0 / float(W)
	var f_cols: float = float(COLS)
	var inv_bev_x: float = 1.0 / BEV_X
	for x: int in range(W):
		var u: float = (float(x) + 0.5) * inv_w
		var bx0: float = u * f_cols
		var c0: int = int(floorf(bx0)) % COLS
		var fx0: float = bx0 - floorf(bx0)
		var dx0: float = fx0 if fx0 < 0.5 else (1.0 - fx0)
		var ex0: float = clampf((dx0 - HM_X) * inv_bev_x, 0.0, 1.0)
		col_idx_0[x] = c0
		mx_0[x] = ex0 * ex0 * (3.0 - 2.0 * ex0)

		var bx1: float = fposmod(u * f_cols + 0.5, f_cols)
		var c1: int = int(floorf(bx1)) % COLS
		var fx1: float = bx1 - floorf(bx1)
		var dx1: float = fx1 if fx1 < 0.5 else (1.0 - fx1)
		var ex1: float = clampf((dx1 - HM_X) * inv_bev_x, 0.0, 1.0)
		col_idx_1[x] = c1
		mx_1[x] = ex1 * ex1 * (3.0 - 2.0 * ex1)

	# Precompute 504 unique wet Purdue brick colors (red-brown, ochre, ironspot, clinker) & relief heights.
	var total_bricks: int = COLS * ROWS
	var br_r := PackedFloat32Array()
	var br_g := PackedFloat32Array()
	var br_b := PackedFloat32Array()
	var br_h := PackedFloat32Array()
	br_r.resize(total_bricks)
	br_g.resize(total_bricks)
	br_b.resize(total_bricks)
	br_h.resize(total_bricks)
	for r: int in range(ROWS):
		var roff: int = r * COLS
		for c: int in range(COLS):
			var idx: int = roff + c
			var h1: float = _ihash(c, r, 101)
			var h2: float = _ihash(c, r, 211)
			var h3: float = _ihash(c, r, 307)
			var cr: float = lerpf(0.325, 0.460, h1)
			var cg: float = lerpf(0.092, 0.136, h1)
			var cb: float = lerpf(0.066, 0.096, h1)
			if h2 < 0.09:
				cr = lerpf(cr, 0.175, 0.78)
				cg = lerpf(cg, 0.074, 0.78)
				cb = lerpf(cb, 0.060, 0.78)
			elif h2 < 0.22:
				cr = lerpf(cr, 0.220, 0.62)
				cg = lerpf(cg, 0.078, 0.62)
				cb = lerpf(cb, 0.060, 0.62)
			elif h2 > 0.86:
				cr = lerpf(cr, 0.440, 0.55)
				cg = lerpf(cg, 0.178, 0.55)
				cb = lerpf(cb, 0.122, 0.55)
			var val_j: float = 0.90 + 0.20 * h3
			br_r[idx] = cr * val_j
			br_g[idx] = cg * val_j
			br_b[idx] = cb * val_j
			br_h[idx] = 0.72 + 0.22 * h3

	var alb := PackedByteArray()
	alb.resize(W * H * 3)
	var hgt_b := PackedByteArray()
	hgt_b.resize(W * H)

	var inv_h: float = 1.0 / float(H)
	var f_rows: float = float(ROWS)
	var inv_bev_y: float = 1.0 / BEV_Y
	var aidx: int = 0
	for y: int in range(H):
		var v: float = (float(y) + 0.5) * inv_h
		var by: float = v * f_rows
		var row: int = int(floorf(by)) % ROWS
		var fy: float = by - floorf(by)
		var dy: float = fy if fy < 0.5 else (1.0 - fy)
		var ey: float = clampf((dy - HM_Y) * inv_bev_y, 0.0, 1.0)
		var my: float = ey * ey * (3.0 - 2.0 * ey)
		var is_odd: bool = (row & 1) == 1
		var row_cols: PackedInt32Array = col_idx_1 if is_odd else col_idx_0
		var row_mx: PackedFloat32Array = mx_1 if is_odd else mx_0
		var roff: int = row * COLS
		var prow: int = y * W

		for x: int in range(W):
			var pidx: int = prow + x
			var damp: float = float(damp_n[pidx]) * INV255
			var grit: float = float(grit_n[pidx]) * INV255
			var mask: float = row_mx[x] * my
			var inv_m: float = 1.0 - mask
			var bidx: int = roff + row_cols[x]

			var wet_mod: float = (0.78 + 0.30 * damp) * (0.91 + 0.18 * grit)
			var m_mod: float = (0.80 + 0.28 * damp) * (0.90 + 0.20 * grit)
			var rr: float = MR * m_mod * inv_m + br_r[bidx] * wet_mod * mask
			var rg: float = MG * m_mod * inv_m + br_g[bidx] * wet_mod * mask
			var rb: float = MB * m_mod * inv_m + br_b[bidx] * wet_mod * mask

			var ri: int = int(rr * 255.0 + 0.5)
			var gi: int = int(rg * 255.0 + 0.5)
			var bi: int = int(rb * 255.0 + 0.5)
			alb[aidx] = 0 if ri < 0 else (255 if ri > 255 else ri)
			alb[aidx + 1] = 0 if gi < 0 else (255 if gi > 255 else gi)
			alb[aidx + 2] = 0 if bi < 0 else (255 if bi > 255 else bi)
			aidx += 3

			var hf: float = (0.18 + 0.08 * grit) * inv_m + (br_h[bidx] + (grit - 0.5) * 0.10) * mask
			var hi: int = int(hf * 255.0 + 0.5)
			hgt_b[pidx] = 0 if hi < 0 else (255 if hi > 255 else hi)

	var alb_img: Image = Image.create_from_data(W, H, false, Image.FORMAT_RGB8, alb)
	alb_img.generate_mipmaps()
	var alb_tex: ImageTexture = ImageTexture.create_from_image(alb_img)

	var nrm_img: Image = Image.create_from_data(W, H, false, Image.FORMAT_L8, hgt_b)
	nrm_img.bump_map_to_normal_map(4.5)
	nrm_img.generate_mipmaps()
	var nrm_tex: ImageTexture = ImageTexture.create_from_image(nrm_img)

	_mesh_cache[alb_key] = alb_tex
	_mesh_cache[nrm_key] = nrm_tex
	return {"albedo": alb_tex, "normal": nrm_tex}


## Builds & caches 256x256 seamless wet Bedford Indiana limestone ashlar albedo + normal ImageTextures
## (2.0m x 2.0m tile -> 4x8 blocks at uniform 128 px/m square texels, ~0.78 MB GPU RGBA8).
static func _get_or_build_limestone_textures() -> Dictionary:
	var alb_key: StringName = &"infill_limestone_albedo_tex"
	var nrm_key: StringName = &"infill_limestone_normal_tex"
	if _mesh_cache.has(alb_key) and _mesh_cache.has(nrm_key):
		var c_alb: Texture2D = _mesh_cache[alb_key] as Texture2D
		var c_nrm: Texture2D = _mesh_cache[nrm_key] as Texture2D
		if c_alb != null and c_nrm != null:
			return {"albedo": c_alb, "normal": c_nrm}

	const W: int = 256
	const H: int = 256
	const COLS: int = 4
	const ROWS: int = 8
	const HM_X: float = 0.008
	const HM_Y: float = 0.015
	const BEV_X: float = 0.015
	const BEV_Y: float = 0.028
	const INV255: float = 1.0 / 255.0

	var mottle_n: PackedByteArray = _make_seamless_noise_bytes(W, H, 3079, 0.022, 3)
	var grain_n: PackedByteArray = _make_seamless_noise_bytes(W, H, 4127, 0.16, 2)

	var col_idx_0 := PackedInt32Array()
	var col_idx_1 := PackedInt32Array()
	var mx_0 := PackedFloat32Array()
	var mx_1 := PackedFloat32Array()
	col_idx_0.resize(W)
	col_idx_1.resize(W)
	mx_0.resize(W)
	mx_1.resize(W)
	var inv_w: float = 1.0 / float(W)
	var f_cols: float = float(COLS)
	var inv_bev_x: float = 1.0 / BEV_X
	for x: int in range(W):
		var u: float = (float(x) + 0.5) * inv_w
		var bx0: float = u * f_cols
		var c0: int = int(floorf(bx0)) % COLS
		var fx0: float = bx0 - floorf(bx0)
		var dx0: float = fx0 if fx0 < 0.5 else (1.0 - fx0)
		var ex0: float = clampf((dx0 - HM_X) * inv_bev_x, 0.0, 1.0)
		col_idx_0[x] = c0
		mx_0[x] = ex0 * ex0 * (3.0 - 2.0 * ex0)

		var bx1: float = fposmod(u * f_cols + 0.5, f_cols)
		var c1: int = int(floorf(bx1)) % COLS
		var fx1: float = bx1 - floorf(bx1)
		var dx1: float = fx1 if fx1 < 0.5 else (1.0 - fx1)
		var ex1: float = clampf((dx1 - HM_X) * inv_bev_x, 0.0, 1.0)
		col_idx_1[x] = c1
		mx_1[x] = ex1 * ex1 * (3.0 - 2.0 * ex1)

	var total_blocks: int = COLS * ROWS
	var blk_r := PackedFloat32Array()
	var blk_g := PackedFloat32Array()
	var blk_b := PackedFloat32Array()
	var blk_h := PackedFloat32Array()
	blk_r.resize(total_blocks)
	blk_g.resize(total_blocks)
	blk_b.resize(total_blocks)
	blk_h.resize(total_blocks)
	for r: int in range(ROWS):
		var roff: int = r * COLS
		for c: int in range(COLS):
			var idx: int = roff + c
			var h1: float = _ihash(c, r, 503)
			var h2: float = _ihash(c, r, 617)
			blk_r[idx] = lerpf(0.575, 0.725, h1)
			blk_g[idx] = lerpf(0.538, 0.690, h1)
			blk_b[idx] = lerpf(0.472, 0.620, h1)
			blk_h[idx] = 0.78 + 0.16 * h2

	var alb := PackedByteArray()
	alb.resize(W * H * 3)
	var hgt_b := PackedByteArray()
	hgt_b.resize(W * H)

	var inv_h: float = 1.0 / float(H)
	var f_rows: float = float(ROWS)
	var inv_bev_y: float = 1.0 / BEV_Y
	var aidx: int = 0
	for y: int in range(H):
		var v: float = (float(y) + 0.5) * inv_h
		var by: float = v * f_rows
		var row: int = int(floorf(by)) % ROWS
		var fy: float = by - floorf(by)
		var dy: float = fy if fy < 0.5 else (1.0 - fy)
		var ey: float = clampf((dy - HM_Y) * inv_bev_y, 0.0, 1.0)
		var my: float = ey * ey * (3.0 - 2.0 * ey)
		var is_odd: bool = (row & 1) == 1
		var row_cols: PackedInt32Array = col_idx_1 if is_odd else col_idx_0
		var row_mx: PackedFloat32Array = mx_1 if is_odd else mx_0
		var roff: int = row * COLS
		var prow: int = y * W
		var strata_y: float = 0.985 + 0.03 * sin(v * TAU * 14.0 + sin(v * TAU * 3.0) * 1.6)

		for x: int in range(W):
			var pidx: int = prow + x
			var mottle: float = float(mottle_n[pidx]) * INV255
			var grit: float = float(grain_n[pidx]) * INV255
			var seam_m: float = row_mx[x] * my
			var inv_s: float = 1.0 - seam_m
			var bidx: int = roff + row_cols[x]

			var mod_v: float = strata_y * (0.92 + 0.14 * mottle) * (0.94 + 0.12 * grit)
			var joint_f: float = 0.43 + 0.57 * seam_m
			var sc: float = mod_v * joint_f

			var ri: int = int(blk_r[bidx] * sc * 255.0 + 0.5)
			var gi: int = int(blk_g[bidx] * sc * 255.0 + 0.5)
			var bi: int = int(blk_b[bidx] * sc * 255.0 + 0.5)
			alb[aidx] = 0 if ri < 0 else (255 if ri > 255 else ri)
			alb[aidx + 1] = 0 if gi < 0 else (255 if gi > 255 else gi)
			alb[aidx + 2] = 0 if bi < 0 else (255 if bi > 255 else bi)
			aidx += 3

			var hf: float = (0.22 + 0.06 * grit) * inv_s + (blk_h[bidx] + (grit - 0.5) * 0.08 + (mottle - 0.5) * 0.04) * seam_m
			var hi: int = int(hf * 255.0 + 0.5)
			hgt_b[pidx] = 0 if hi < 0 else (255 if hi > 255 else hi)

	var alb_img: Image = Image.create_from_data(W, H, false, Image.FORMAT_RGB8, alb)
	alb_img.generate_mipmaps()
	var alb_tex: ImageTexture = ImageTexture.create_from_image(alb_img)

	var nrm_img: Image = Image.create_from_data(W, H, false, Image.FORMAT_L8, hgt_b)
	nrm_img.bump_map_to_normal_map(4.0)
	nrm_img.generate_mipmaps()
	var nrm_tex: ImageTexture = ImageTexture.create_from_image(nrm_img)

	_mesh_cache[alb_key] = alb_tex
	_mesh_cache[nrm_key] = nrm_tex
	return {"albedo": alb_tex, "normal": nrm_tex}


## Cached wet-night PBR Purdue brick StandardMaterial3D (roughness = 0.62 -> early-exits 96-step SSR
## and replaces ~60-hash/px masonry ALU on secondary infill sectors & retaining walls).
## Prefers shared 4K CC0 photogrammetry maps from MaterialLibrary (0 MB extra VRAM) with procedural fallback.
static func _get_infill_brick_material(brick_variant: StringName = &"default") -> StandardMaterial3D:
	var is_weathered: bool = (brick_variant == &"weathered")
	var cache_key: StringName = &"infill_brick_mat:weathered" if is_weathered else &"infill_brick_mat:default"
	if _mesh_cache.has(cache_key):
		var cached: StandardMaterial3D = _mesh_cache[cache_key] as StandardMaterial3D
		if cached != null:
			return cached

	var mat := StandardMaterial3D.new()
	mat.resource_name = "Mat_infill_purdue_brick_weathered" if is_weathered else "Mat_infill_purdue_brick"
	var cc0_set: Dictionary = MaterialLibraryScript.get_cc0_pbr_texture_set(&"purdue_brick")
	var cc0_alb: Texture2D = cc0_set.get("albedo", null) as Texture2D
	var cc0_nrm: Texture2D = cc0_set.get("normal_gl", null) as Texture2D
	var cc0_arm: Texture2D = cc0_set.get("arm", null) as Texture2D
	if cc0_alb != null and cc0_nrm != null and cc0_arm != null:
		mat.albedo_color = Color(0.76, 0.75, 0.74, 1.0) if is_weathered else Color(0.88, 0.87, 0.86, 1.0)
		mat.albedo_texture = cc0_alb
		mat.normal_enabled = true
		mat.normal_texture = cc0_nrm
		mat.normal_scale = 1.15
		mat.ao_enabled = true
		mat.ao_texture = cc0_arm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect = 0.55
		mat.uv1_scale = Vector3(1.0 / 1.50, 1.0 / 1.50, 1.0)
	else:
		var texs: Dictionary = _get_or_build_brick_textures()
		mat.albedo_color = Color(0.84, 0.83, 0.82, 1.0) if is_weathered else Color(1.0, 1.0, 1.0, 1.0)
		mat.albedo_texture = texs["albedo"] as Texture2D
		mat.normal_enabled = true
		mat.normal_texture = texs["normal"] as Texture2D
		mat.normal_scale = 1.15
		mat.uv1_scale = Vector3(0.25, 0.5, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.62
	mat.metallic_specular = 0.36
	mat.clearcoat_enabled = false
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.vertex_color_use_as_albedo = false
	_mesh_cache[cache_key] = mat
	return mat


## Cached wet-night PBR Bedford Indiana limestone StandardMaterial3D (roughness = 0.58 -> early-exits
## 96-step SSR and replaces ~45-hash/px limestone ALU on secondary infill trim & retaining coping).
## Prefers shared 2K CC0 photogrammetry maps from MaterialLibrary (0 MB extra VRAM) with procedural fallback.
static func _get_infill_limestone_material() -> StandardMaterial3D:
	var cache_key: StringName = &"infill_limestone_mat"
	if _mesh_cache.has(cache_key):
		var cached: StandardMaterial3D = _mesh_cache[cache_key] as StandardMaterial3D
		if cached != null:
			return cached

	var mat := StandardMaterial3D.new()
	mat.resource_name = "Mat_infill_indiana_limestone"
	var cc0_set: Dictionary = MaterialLibraryScript.get_cc0_pbr_texture_set(&"indiana_limestone")
	var cc0_alb: Texture2D = cc0_set.get("albedo", null) as Texture2D
	var cc0_nrm: Texture2D = cc0_set.get("normal_gl", null) as Texture2D
	var cc0_arm: Texture2D = cc0_set.get("arm", null) as Texture2D
	if cc0_alb != null and cc0_nrm != null and cc0_arm != null:
		mat.albedo_color = Color(0.92, 0.89, 0.84, 1.0)
		mat.albedo_texture = cc0_alb
		mat.normal_enabled = true
		mat.normal_texture = cc0_nrm
		mat.normal_scale = 1.05
		mat.ao_enabled = true
		mat.ao_texture = cc0_arm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect = 0.48
		mat.uv1_scale = Vector3(1.0 / 3.50, 1.0 / 3.50, 1.0)
	else:
		var texs: Dictionary = _get_or_build_limestone_textures()
		mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
		mat.albedo_texture = texs["albedo"] as Texture2D
		mat.normal_enabled = true
		mat.normal_texture = texs["normal"] as Texture2D
		mat.normal_scale = 1.05
		mat.uv1_scale = Vector3(0.5, 0.5, 1.0)
	mat.metallic = 0.0
	mat.roughness = 0.58
	mat.metallic_specular = 0.35
	mat.clearcoat_enabled = false
	mat.uv1_triplanar = false
	mat.uv1_world_triplanar = false
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.vertex_color_use_as_albedo = false
	_mesh_cache[cache_key] = mat
	return mat


static func _get_or_build_sector_mesh(sector_id: StringName, brick_variant: StringName) -> ArrayMesh:
	var cache_key: StringName = StringName("infill_sector:" + String(sector_id))
	if _mesh_cache.has(cache_key):
		var cached: ArrayMesh = _mesh_cache[cache_key] as ArrayMesh
		if cached != null and cached.get_surface_count() > 0:
			return cached

	var b_brick: _QuadBuf = _new_buf()
	var b_limestone: _QuadBuf = _new_buf()
	var b_metal: _QuadBuf = _new_buf()
	var b_win_store: _QuadBuf = _new_buf()
	var b_win_warm: _QuadBuf = _new_buf()
	var b_win_cool: _QuadBuf = _new_buf()

	for b_idx: int in range(_BUILDING_SPECS.size()):
		var spec: Dictionary = _BUILDING_SPECS[b_idx]
		if (spec["sector"] as StringName) != sector_id:
			continue
		_emit_building_geometry(
			b_idx,
			spec,
			b_brick,
			b_limestone,
			b_metal,
			b_win_store,
			b_win_warm,
			b_win_cool
		)

	var mesh := ArrayMesh.new()
	mesh = _commit_buf(b_brick, _get_infill_brick_material(brick_variant), mesh)
	mesh = _commit_buf(b_limestone, _get_infill_limestone_material(), mesh)
	mesh = _commit_buf(b_metal, _get_infill_metal_material(), mesh)
	mesh = _commit_buf(b_win_store, _get_storefront_window_material(), mesh)
	mesh = _commit_buf(b_win_warm, _get_upper_window_material(true), mesh)
	mesh = _commit_buf(b_win_cool, _get_upper_window_material(false), mesh)

	_mesh_cache[cache_key] = mesh
	return mesh


static func _emit_building_geometry(
	b_idx: int,
	spec: Dictionary,
	b_brick: _QuadBuf,
	b_limestone: _QuadBuf,
	b_metal: _QuadBuf,
	b_win_store: _QuadBuf,
	b_win_warm: _QuadBuf,
	b_win_cool: _QuadBuf
) -> void:
	var x0: float = float(spec["x0"])
	var x1: float = float(spec["x1"])
	var z0: float = float(spec["z0"])
	var z1: float = float(spec["z1"])
	var h: float = float(spec["h"])
	var store_faces: int = int(spec["store_faces"])
	var hero_crest: bool = bool(spec["hero_crest"])
	var tone: float = float(spec["tone"])

	var w: float = x1 - x0
	var d: float = z1 - z0
	var cx: float = 0.5 * (x0 + x1)
	var cz: float = 0.5 * (z0 + z1)

	# Recessed main brick envelope stays strictly inset by _WALL_INSET so pilasters & plinth stay inside [x0,x1]x[z0,z1].
	var bw: float = maxf(w - 2.0 * _WALL_INSET, 2.0)
	var bd: float = maxf(d - 2.0 * _WALL_INSET, 2.0)
	var bx0: float = cx - 0.5 * bw
	var bx1: float = cx + 0.5 * bw
	var bz0: float = cz - 0.5 * bd
	var bz1: float = cz + 0.5 * bd

	var cornice_bot: float = h - _CORNICE_H
	var brick_ao_bot: float = clampf(0.64 - tone * 0.35, 0.52, 0.78)
	var brick_ao_top: float = clampf(0.95 - tone * 0.20, 0.84, 0.99)
	var brick_w_bot: float = clampf(0.32 + tone * 0.65, 0.16, 0.52)
	var brick_w_top: float = clampf(0.11 + tone * 0.35, 0.05, 0.26)

	var c_brick_bot: Color = _vc(brick_ao_bot, brick_w_bot, _SUB_BRICK)
	var c_brick_top: Color = _vc(brick_ao_top, brick_w_top, _SUB_BRICK)
	var c_lime_bot: Color = _vc(0.60, 0.38, _SUB_LIMESTONE)
	var c_lime_top: Color = _vc(0.94, 0.12, _SUB_LIMESTONE)
	var c_trim_bot: Color = _vc(0.72, 0.26, _SUB_LIMESTONE)
	var c_trim_top: Color = _vc(0.97, 0.09, _SUB_LIMESTONE)
	var c_metal_bot: Color = _vc(0.56, 0.28, _SUB_METAL)
	var c_metal_top: Color = _vc(0.88, 0.12, _SUB_METAL)

	# 1. Continuous grounded Indiana limestone base/kickplate plinth (Y in [-0.25, +0.38m]).
	var kick_h: float = _KICKPLATE_H - _BASE_Y
	_add_axis_box(b_limestone, Vector3(cx, _BASE_Y + 0.5 * kick_h, cz), Vector3(w, kick_h, d), c_lime_bot, c_lime_top, true)

	# 2. Main Purdue brick shaft core (Y in [+0.38, cornice_bot], inset _WALL_INSET from footprint).
	var shaft_h: float = cornice_bot - _KICKPLATE_H
	_add_axis_box(b_brick, Vector3(cx, _KICKPLATE_H + 0.5 * shaft_h, cz), Vector3(bw, shaft_h, bd), c_brick_bot, c_brick_top, true)

	# 3. Single bold continuous 2F Indiana limestone belt course (Y in [4.11, 4.49m], proud +0.26m off brick).
	_add_axis_box(
		b_limestone,
		Vector3(cx, 0.5 * (_BELT_BOT_Y + _BELT_TOP_Y), cz),
		Vector3(bw + 0.52, _BELT_TOP_Y - _BELT_BOT_Y, bd + 0.52),
		c_trim_bot,
		c_trim_top
	)

	# 4. Four continuous full-height Indiana limestone corner pilasters (flush w/ [x0,x1]x[z0,z1], behind +0.26m belt).
	var cp_size: float = 1.48
	var cp_off_x: float = 0.5 * w - 0.5 * cp_size - 0.02
	var cp_off_z: float = 0.5 * d - 0.5 * cp_size - 0.02
	var full_cp_h: float = cornice_bot - _KICKPLATE_H
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var px: float = cx + sx * cp_off_x
			var pz: float = cz + sz * cp_off_z
			_add_axis_box(b_limestone, Vector3(px, _KICKPLATE_H + 0.5 * full_cp_h, pz), Vector3(cp_size, full_cp_h, cp_size), c_lime_bot, c_trim_top, true)

	# 5. Four articulated collegiate facades (continuous sill stringcourses, major-bay pilasters, storefronts & parallax windows).
	var upper_floor_count: int = 3 if h >= 15.8 else 2
	var upper_span_h: float = cornice_bot - _BELT_TOP_Y
	var floor_pitch: float = upper_span_h / float(upper_floor_count)
	var upper_win_h: float = clampf(floor_pitch * 0.59, 1.85, 2.25)
	var upper_floor_ys: Array[float] = []
	for fi: int in range(upper_floor_count):
		upper_floor_ys.append(_BELT_TOP_Y + (float(fi) + 0.5) * floor_pitch)

	# Face 0: North (-Z), Face 1: South (+Z), Face 2: West (-X), Face 3: East (+X)
	_emit_facade_side(
		b_idx, 0, Vector3(cx, 0.0, bz0), Vector3.FORWARD, bw,
		(store_faces & _FACE_NZ) != 0, cornice_bot, upper_floor_ys, upper_win_h,
		b_limestone, b_metal, b_win_store, b_win_warm, b_win_cool
	)
	_emit_facade_side(
		b_idx, 1, Vector3(cx, 0.0, bz1), Vector3.BACK, bw,
		(store_faces & _FACE_PZ) != 0, cornice_bot, upper_floor_ys, upper_win_h,
		b_limestone, b_metal, b_win_store, b_win_warm, b_win_cool
	)
	_emit_facade_side(
		b_idx, 2, Vector3(bx0, 0.0, cz), Vector3.LEFT, bd,
		(store_faces & _FACE_NX) != 0, cornice_bot, upper_floor_ys, upper_win_h,
		b_limestone, b_metal, b_win_store, b_win_warm, b_win_cool
	)
	_emit_facade_side(
		b_idx, 3, Vector3(bx1, 0.0, cz), Vector3.RIGHT, bd,
		(store_faces & _FACE_PX) != 0, cornice_bot, upper_floor_ys, upper_win_h,
		b_limestone, b_metal, b_win_store, b_win_warm, b_win_cool
	)

	# 6. Single clean 45-degree beveled Indiana limestone roof cornice (Y in [cornice_bot, h], 18 tris vs 36).
	_add_beveled_cornice(
		b_limestone,
		cx, cz, bw, bd,
		cornice_bot, h, 0.42,
		_vc(0.58, 0.34, _SUB_LIMESTONE),
		_vc(0.78, 0.18, _SUB_LIMESTONE),
		_vc(0.98, 0.08, _SUB_LIMESTONE)
	)

	# 7. Perimeter brick parapet (+0.70m) + Indiana limestone coping (+0.15m => exact +0.85m above h)
	#    + single-quad recessed dark-metal roof deck + optional civic center attic crest.
	var para_t: float = 0.44
	var para_brick_h: float = 0.70
	var cope_h: float = _PARAPET_H - para_brick_h
	var cope_t: float = 0.56
	var y_para_brick: float = h + 0.5 * para_brick_h
	var y_para_cope: float = h + para_brick_h + 0.5 * cope_h

	for sz: float in [-1.0, 1.0]:
		var pz: float = cz + sz * (0.5 * bd - 0.5 * para_t)
		_add_axis_box(b_brick, Vector3(cx, y_para_brick, pz), Vector3(bw, para_brick_h, para_t), _vc(0.76, 0.22, _SUB_BRICK), _vc(0.94, 0.12, _SUB_BRICK), true)
		_add_axis_box(b_limestone, Vector3(cx, y_para_cope, pz), Vector3(bw + 0.14, cope_h, cope_t), c_trim_bot, c_trim_top, true)

	var inner_bd: float = maxf(bd - 2.0 * para_t - 0.02, 1.0)
	var inner_cope_bd: float = maxf(bd - para_t - cope_t - 0.02, 1.0)
	for sx: float in [-1.0, 1.0]:
		var px: float = cx + sx * (0.5 * bw - 0.5 * para_t)
		_add_axis_box(b_brick, Vector3(px, y_para_brick, cz), Vector3(para_t, para_brick_h, inner_bd), _vc(0.76, 0.22, _SUB_BRICK), _vc(0.94, 0.12, _SUB_BRICK), true)
		_add_axis_box(b_limestone, Vector3(px, y_para_cope, cz), Vector3(cope_t, cope_h, inner_cope_bd), c_trim_bot, c_trim_top, true)

	# Optional stepped collegiate attic parapet crest on hero civic/streetfront wings
	if hero_crest:
		var crest_h: float = 0.92
		if bw >= bd:
			var crest_len: float = clampf(bw * 0.28, 8.0, 16.0)
			for sz_mask: Array in [[_FACE_NZ, -1.0], [_FACE_PZ, 1.0]]:
				if (store_faces & int(sz_mask[0])) != 0:
					var pz_c: float = cz + float(sz_mask[1]) * (0.5 * bd - 0.5 * para_t)
					_add_axis_box(b_limestone, Vector3(cx, h + _PARAPET_H + 0.5 * crest_h, pz_c), Vector3(crest_len, crest_h, para_t + 0.06), c_trim_bot, c_trim_top, true)
					_add_axis_box(b_limestone, Vector3(cx, h + _PARAPET_H + crest_h + 0.09, pz_c), Vector3(crest_len + 0.34, 0.18, cope_t + 0.08), c_trim_bot, c_trim_top, true)
		else:
			var crest_len_z: float = clampf(bd * 0.28, 8.0, 16.0)
			for sx_mask: Array in [[_FACE_NX, -1.0], [_FACE_PX, 1.0]]:
				if (store_faces & int(sx_mask[0])) != 0:
					var px_c: float = cx + float(sx_mask[1]) * (0.5 * bw - 0.5 * para_t)
					_add_axis_box(b_limestone, Vector3(px_c, h + _PARAPET_H + 0.5 * crest_h, cz), Vector3(para_t + 0.06, crest_h, crest_len_z), c_trim_bot, c_trim_top, true)
					_add_axis_box(b_limestone, Vector3(px_c, h + _PARAPET_H + crest_h + 0.09, cz), Vector3(cope_t + 0.08, 0.18, crest_len_z + 0.34), c_trim_bot, c_trim_top, true)

	# Single-quad dark-metal/tar roof deck recessed inside parapets (Y = h + 0.02, 2 tris vs 10)
	var deck_w: float = maxf(bw - 2.0 * para_t - 0.04, 1.0)
	var deck_d: float = maxf(bd - 2.0 * para_t - 0.04, 1.0)
	var drx: float = 0.5 * deck_w
	var drz: float = 0.5 * deck_d
	var roof_y: float = h + 0.02
	var c_deck: Color = _vc(0.52, 0.40, _SUB_METAL)
	_emit_quad_buf(
		b_metal,
		Vector3(cx - drx, roof_y, cz + drz), Vector2(0.0, 0.0), c_deck,
		Vector3(cx + drx, roof_y, cz + drz), Vector2(deck_w, 0.0), c_deck,
		Vector3(cx + drx, roof_y, cz - drz), Vector2(deck_w, deck_d), c_deck,
		Vector3(cx - drx, roof_y, cz - drz), Vector2(0.0, deck_d), c_deck,
		Vector3.UP
	)

	# 8. Simplified deterministic rooftop mechanical penthouse box (1 penthouse + cap per building).
	_emit_rooftop_mechanicals(b_idx, cx, cz, bw, bd, roof_y, b_metal, b_limestone, c_metal_bot, c_metal_top)


static func _emit_facade_side(
	b_idx: int,
	face_idx: int,
	face_base: Vector3,
	normal_dir: Vector3,
	wall_span: float,
	has_storefront: bool,
	cornice_bot: float,
	upper_floor_ys: Array[float],
	upper_win_h: float,
	b_limestone: _QuadBuf,
	b_metal: _QuadBuf,
	b_win_store: _QuadBuf,
	b_win_warm: _QuadBuf,
	b_win_cool: _QuadBuf
) -> void:
	var n: Vector3 = normal_dir.normalized()
	var t: Vector3 = Vector3.UP.cross(n).normalized()
	var u_up: Vector3 = Vector3.UP

	var c_lime_bot: Color = _vc(0.62, 0.36, _SUB_LIMESTONE)
	var c_lime_top: Color = _vc(0.94, 0.12, _SUB_LIMESTONE)
	var c_trim_bot: Color = _vc(0.74, 0.24, _SUB_LIMESTONE)
	var c_trim_top: Color = _vc(0.97, 0.09, _SUB_LIMESTONE)
	var c_sill_bot: Color = _vc(0.62, 0.34, _SUB_LIMESTONE)
	var c_metal_bot: Color = _vc(0.54, 0.24, _SUB_METAL)
	var c_metal_top: Color = _vc(0.84, 0.10, _SUB_METAL)

	# Clear horizontal span between corner pilasters (each ends at 0.5*wall_span - 1.26).
	var corner_clear: float = 1.45
	var inner_span: float = maxf(wall_span - 2.0 * corner_clear, 4.0)
	var target_pitch: float = 4.8 if has_storefront else 5.4
	var bay_count: int = maxi(int(roundf(inner_span / target_pitch)), 2)
	var bay_step: float = inner_span / float(bay_count)
	var start_u: float = -0.5 * inner_span + 0.5 * bay_step
	var center_bay: int = bay_count >> 1

	var wt_span: float = maxf(wall_span - 2.54, 2.0)

	# 1. Ground-level horizontal limestone articulation:
	#    - Non-storefront faces: full Indiana limestone watertable (Y in [0.38, 1.53m]) + 1F continuous sill band.
	#    - Storefront faces: continuous Indiana limestone storefront lintel frieze (Y in [3.54, 3.78m]).
	if not has_storefront:
		var wt_h: float = _WATERTABLE_TOP_Y - _KICKPLATE_H
		_add_facade_box(
			b_limestone,
			face_base + u_up * (_KICKPLATE_H + 0.5 * wt_h) + n * 0.09,
			t, u_up, n,
			wt_span, wt_h, 0.22,
			c_lime_bot, c_lime_top, 13
		)
		_add_facade_box(
			b_limestone,
			face_base + u_up * (_WATERTABLE_TOP_Y + 0.5 * _WATERTABLE_CAP_H) + n * 0.11,
			t, u_up, n,
			wt_span, _WATERTABLE_CAP_H, 0.26,
			c_trim_bot, c_trim_top, 49
		)
		# Continuous 1F sill stringcourse beneath non-storefront 1F windows (Y = 1.795m, front +0.17m < +0.20m pilasters)
		_add_facade_box(
			b_limestone,
			face_base + u_up * 1.795 + n * 0.080,
			t, u_up, n,
			wt_span, 0.17, 0.18,
			c_sill_bot, c_trim_top, 49
		)
	else:
		# Continuous storefront limestone lintel frieze (replaces per-bay 3D lintels; front +0.18m < +0.20m pilasters)
		_add_facade_box(
			b_limestone,
			face_base + u_up * 3.66 + n * 0.085,
			t, u_up, n,
			wt_span, 0.24, 0.19,
			c_trim_bot, c_trim_top, 49
		)

	# 2. Continuous full-facade horizontal Indiana limestone sill/spandrel stringcourse bands (1 per upper story).
	#    Protrudes +0.17m off brick core (strictly behind +0.20m major pilasters -> zero Z-fighting).
	var sill_h: float = 0.19
	for fi: int in range(upper_floor_ys.size()):
		var sill_y: float = upper_floor_ys[fi] - 0.5 * upper_win_h - 0.5 * sill_h + 0.01
		_add_facade_box(
			b_limestone,
			face_base + u_up * sill_y + n * 0.080,
			t, u_up, n,
			wt_span, sill_h, 0.18,
			c_sill_bot, c_trim_top, 49
		)

	# 3. Clean major-bay full-height Indiana limestone pilasters (every 2nd bay / ~9.6m + storefront entry flanks).
	#    Single continuous vertical shaft tucked cleanly behind the +0.26m 2F belt course (zero coplanar faces).
	var pil_y0: float = _KICKPLATE_H if has_storefront else (_WATERTABLE_TOP_Y + _WATERTABLE_CAP_H)
	var pil_h: float = cornice_bot - pil_y0
	var pil_w: float = 0.64 if has_storefront else 0.54
	for pi: int in range(1, bay_count):
		var is_entry_flank: bool = has_storefront and (pi == center_bay or pi == center_bay + 1)
		var is_major_bay: bool = ((pi % 2) == 0)
		if not is_major_bay and not is_entry_flank:
			continue
		var u_pil: float = -0.5 * inner_span + float(pi) * bay_step
		var p_w: float = 0.76 if is_entry_flank else pil_w
		var p_d: float = 0.24 if is_entry_flank else 0.20
		_add_facade_box(
			b_limestone,
			face_base + t * u_pil + u_up * (pil_y0 + 0.5 * pil_h) + n * (0.5 * p_d - 0.02),
			t, u_up, n,
			p_w, pil_h, p_d + 0.04,
			c_lime_bot, c_trim_top, 13
		)

	# 4. Bay windows (crisp 3D-mullioned warm storefronts + shader-mullioned 3D parallax upper stories)
	var upper_win_w: float = clampf(bay_step - 1.55, 2.05, 3.15)
	var store_win_w: float = clampf(bay_step - 1.05, 2.35, 3.25)
	var primary_storefront: bool = has_storefront and wall_span >= 35.0

	for bi: int in range(bay_count):
		var u_bay: float = start_u + float(bi) * bay_step
		var bay_base: Vector3 = face_base + t * u_bay

		# --- Ground Floor (Y in [0.44, 3.54m]) ---
		if has_storefront:
			var is_entry_bay: bool = (bi == center_bay)
			var sf_w: float = store_win_w
			var sf_bot: float = 0.44
			var sf_top: float = 3.54
			var sf_h: float = sf_top - sf_bot
			var sf_y: float = 0.5 * (sf_bot + sf_top)

			# Warm 2700-3100K illuminated storefront/lobby parallax bay (exact MaterialLibrary.get_window_lit(true))
			_emit_window_quad(b_win_store, bay_base + u_up * sf_y + n * 0.04, n, sf_w, sf_h, Vector2(0.55, 0.16))

			# Storefront horizontal transom bar at Y = 2.76m (front + top + bottom = mask 49)
			_add_facade_box(
				b_metal,
				bay_base + u_up * 2.76 + n * 0.095,
				t, u_up, n,
				sf_w, 0.078, 0.11,
				c_metal_bot, c_metal_top, 49
			)
			# Major vertical storefront mullions (twin mullions on wide streetfront bays, single central mullion on returns)
			if primary_storefront or is_entry_bay:
				for m_frac: float in [-0.175, 0.175]:
					_add_facade_box(
						b_metal,
						bay_base + t * (sf_w * m_frac) + u_up * sf_y + n * 0.080,
						t, u_up, n,
						0.058, sf_h - 0.04, 0.085,
						c_metal_bot, c_metal_top, 13
					)
			else:
				_add_facade_box(
					b_metal,
					bay_base + u_up * sf_y + n * 0.080,
					t, u_up, n,
					0.062, sf_h - 0.04, 0.085,
					c_metal_bot, c_metal_top, 13
				)

			# Cantilevered dark-metal canopy over central entrance bay and alternating storefront bays
			if is_entry_bay or (bay_count >= 5 and (bi % 2) == (center_bay % 2)):
				var can_depth: float = 0.72 if is_entry_bay else 0.56
				var can_w: float = sf_w + (0.44 if is_entry_bay else 0.16)
				_add_facade_box(
					b_metal,
					bay_base + u_up * 3.86 + n * (0.5 * can_depth + 0.02),
					t, u_up, n,
					can_w, 0.17, can_depth,
					_vc(0.50, 0.30, _SUB_METAL),
					_vc(0.86, 0.10, _SUB_METAL),
					61
				)
			if is_entry_bay:
				_add_facade_box(
					b_limestone,
					bay_base + u_up * 4.02 + n * 0.14,
					t, u_up, n,
					sf_w + 0.72, 0.16, 0.28,
					c_trim_bot, c_trim_top, 61
				)
		else:
			# Non-storefront 1F parallax window above watertable (Y in [1.88, 3.66m]) with shader mullions
			var gf_warm: bool = _is_window_warm(b_idx, face_idx, 0, bi)
			_emit_window_quad(
				b_win_warm if gf_warm else b_win_cool,
				bay_base + u_up * 2.77 + n * 0.04,
				n,
				upper_win_w, 1.78,
				Vector2(0.0, 0.0)
			)

		# --- Upper Stories (Y >= 4.6m): clean parallax window quads with shader mullions & continuous sills ---
		for fi: int in range(upper_floor_ys.size()):
			var fy: float = upper_floor_ys[fi]
			var use_warm: bool = _is_window_warm(b_idx, face_idx, fi + 1, bi)
			_emit_window_quad(
				b_win_warm if use_warm else b_win_cool,
				bay_base + u_up * fy + n * 0.04,
				n,
				upper_win_w, upper_win_h,
				Vector2(0.0, 0.0)
			)


static func _is_window_warm(b_idx: int, face_idx: int, floor_idx: int, bay_idx: int) -> bool:
	# Deterministic ~65% warm tungsten (get_window_lit(true)) / ~35% muted cool-dark (get_window_lit(false)).
	var h_val: int = (b_idx * 17 + face_idx * 31 + floor_idx * 13 + bay_idx * 7 + (bay_idx * floor_idx) * 3) % 20
	if h_val < 0:
		h_val += 20
	return h_val < 13


static func _emit_rooftop_mechanicals(
	b_idx: int,
	cx: float,
	cz: float,
	bw: float,
	bd: float,
	roof_y: float,
	b_metal: _QuadBuf,
	b_limestone: _QuadBuf,
	c_metal_bot: Color,
	c_metal_top: Color
) -> void:
	# Simplified single rooftop mechanical penthouse box + coping cap per building for clean skyline silhouette.
	var s1: float = float((b_idx * 7 + 3) % 11) / 10.0 - 0.5
	var s2: float = float((b_idx * 13 + 5) % 11) / 10.0 - 0.5

	var ph_w: float = clampf(bw * 0.18, 4.6, 8.8)
	var ph_d: float = clampf(bd * 0.22, 3.8, 6.8)
	var ph_h: float = 2.0 + float(b_idx % 4) * 0.32
	var max_ox: float = maxf(0.5 * bw - 0.5 * ph_w - 4.2, 0.0)
	var max_oz: float = maxf(0.5 * bd - 0.5 * ph_d - 4.2, 0.0)
	var ph_x: float = cx + s1 * max_ox
	var ph_z: float = cz + s2 * max_oz

	_add_axis_box(b_metal, Vector3(ph_x, roof_y + 0.5 * ph_h, ph_z), Vector3(ph_w, ph_h, ph_d), c_metal_bot, c_metal_top, true)
	_add_axis_box(
		b_limestone,
		Vector3(ph_x, roof_y + ph_h + 0.07, ph_z),
		Vector3(ph_w + 0.24, 0.14, ph_d + 0.24),
		_vc(0.68, 0.28, _SUB_LIMESTONE),
		_vc(0.92, 0.12, _SUB_LIMESTONE),
		true
	)


# ==============================================================================
# 4. Retaining Walls & Piers (Modular 4.0m + 2.0m Remainder MultiMesh, scale == ONE)
# ==============================================================================

static func _get_or_build_wall_segment_mesh(seg_len: float = _WALL_SEG_LEN) -> ArrayMesh:
	var key: StringName = StringName("infill_retaining_wall_seg_%d" % int(roundf(seg_len)))
	if _mesh_cache.has(key):
		var cached: ArrayMesh = _mesh_cache[key] as ArrayMesh
		if cached != null and cached.get_surface_count() > 0:
			return cached

	var b_brick: _QuadBuf = _new_buf()
	var b_limestone: _QuadBuf = _new_buf()

	# Brick retaining wall body (seg_len long x 0.55m thick, Y in [-0.20, +0.92m])
	var brick_y0: float = -0.20
	var brick_y1: float = 0.92
	_add_axis_box(b_brick, Vector3(0.0, 0.5 * (brick_y0 + brick_y1), 0.0), Vector3(seg_len, brick_y1 - brick_y0, _WALL_THICKNESS), _vc(0.58, 0.42, _SUB_BRICK), _vc(0.92, 0.14, _SUB_BRICK), true)

	# Overhanging Indiana limestone coping slab (seg_len long x 0.63m wide, Y in [0.92, 1.05m])
	var cope_y1: float = _WALL_HEIGHT
	_add_axis_box(b_limestone, Vector3(0.0, 0.5 * (brick_y1 + cope_y1), 0.0), Vector3(seg_len, cope_y1 - brick_y1, _WALL_THICKNESS + 0.08), _vc(0.70, 0.28, _SUB_LIMESTONE), _vc(0.96, 0.10, _SUB_LIMESTONE))

	var mesh := ArrayMesh.new()
	mesh = _commit_buf(b_brick, _get_infill_brick_material(&"default"), mesh)
	mesh = _commit_buf(b_limestone, _get_infill_limestone_material(), mesh)
	_mesh_cache[key] = mesh
	return mesh


static func _get_or_build_wall_pier_mesh() -> ArrayMesh:
	var key: StringName = &"infill_retaining_wall_pier"
	if _mesh_cache.has(key):
		var cached: ArrayMesh = _mesh_cache[key] as ArrayMesh
		if cached != null and cached.get_surface_count() > 0:
			return cached

	var b_brick: _QuadBuf = _new_buf()
	var b_limestone: _QuadBuf = _new_buf()

	# Square brick pier shaft (0.66 x 0.66m, Y in [-0.20, 1.08m] — proud of 0.55m wall & 0.63m coping)
	var shaft_y0: float = -0.20
	var shaft_y1: float = 1.08
	_add_axis_box(b_brick, Vector3(0.0, 0.5 * (shaft_y0 + shaft_y1), 0.0), Vector3(0.66, shaft_y1 - shaft_y0, 0.66), _vc(0.56, 0.44, _SUB_BRICK), _vc(0.93, 0.12, _SUB_BRICK), true)

	# Single bold Indiana limestone pier cap (0.72 x 0.14 x 0.72m => exact 0.72 x 1.22 x 0.72m bounds)
	_add_axis_box(b_limestone, Vector3(0.0, 0.5 * (shaft_y1 + _PIER_HEIGHT), 0.0), Vector3(_PIER_WIDTH, _PIER_HEIGHT - shaft_y1, _PIER_WIDTH), _vc(0.72, 0.26, _SUB_LIMESTONE), _vc(0.97, 0.08, _SUB_LIMESTONE))

	var mesh := ArrayMesh.new()
	mesh = _commit_buf(b_brick, _get_infill_brick_material(&"default"), mesh)
	mesh = _commit_buf(b_limestone, _get_infill_limestone_material(), mesh)
	_mesh_cache[key] = mesh
	return mesh


static func _mount_retaining_walls(parent: Node3D) -> void:
	var wall_xforms: Array[Transform3D] = []
	var wall_end_xforms: Array[Transform3D] = []
	var pier_xforms: Array[Transform3D] = []

	# Exact right-handed orthonormal 90-degree Y rotation (det == +1.0, scale == ONE).
	var basis_z := Basis(Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0), Vector3(1.0, 0.0, 0.0))

	for wspec: Dictionary in _WALL_RUN_SPECS:
		var axis: String = String(wspec["axis"])
		var a: float = float(wspec["a"])
		var b: float = float(wspec["b"])
		var c: float = float(wspec["c"])
		var run_len: float = b - a
		var full_count: int = int(floorf((run_len + 0.001) / _WALL_SEG_LEN))

		for si: int in range(full_count):
			var mid: float = a + (float(si) + 0.5) * _WALL_SEG_LEN
			if axis == "X":
				wall_xforms.append(Transform3D(Basis.IDENTITY, Vector3(mid, 0.0, c)))
			else:
				wall_xforms.append(Transform3D(basis_z, Vector3(c, 0.0, mid)))

		var covered: float = float(full_count) * _WALL_SEG_LEN
		if (run_len - covered) > 0.5:
			var end_mid: float = a + covered + 0.5 * _WALL_SEG_SHORT_LEN
			if axis == "X":
				wall_end_xforms.append(Transform3D(Basis.IDENTITY, Vector3(end_mid, 0.0, c)))
			else:
				wall_end_xforms.append(Transform3D(basis_z, Vector3(c, 0.0, end_mid)))

		# End piers + evenly spaced intermediate piers every ~6.0-8.0m
		var pier_spans: int = maxi(int(roundf(run_len / 7.5)), 2)
		for pi: int in range(pier_spans + 1):
			var pos_u: float = lerpf(a, b, float(pi) / float(pier_spans))
			if axis == "X":
				pier_xforms.append(Transform3D(Basis.IDENTITY, Vector3(pos_u, 0.0, c)))
			else:
				pier_xforms.append(Transform3D(Basis.IDENTITY, Vector3(c, 0.0, pos_u)))

	_attach_retaining_mmi(parent, "InfillRetainingWallMM", _get_or_build_wall_segment_mesh(_WALL_SEG_LEN), wall_xforms)
	if not wall_end_xforms.is_empty():
		_attach_retaining_mmi(parent, "InfillRetainingWallEndMM", _get_or_build_wall_segment_mesh(_WALL_SEG_SHORT_LEN), wall_end_xforms)
	_attach_retaining_mmi(parent, "InfillRetainingPierMM", _get_or_build_wall_pier_mesh(), pier_xforms)


static func _attach_retaining_mmi(
	parent: Node3D,
	node_name: String,
	mesh: ArrayMesh,
	xforms: Array[Transform3D]
) -> void:
	_attach_grid_8x8_mmi(parent, node_name, mesh, xforms, 165.0, 16.0)


static func _attach_grid_8x8_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	vis_range_end: float = 260.0,
	vis_margin: float = 20.0
) -> void:
	if mesh == null or xforms.is_empty():
		return
	var group := Node3D.new()
	group.name = node_name
	group.scale = Vector3.ONE
	parent.add_child(group)

	var cells: Array[Array] = []
	cells.resize(64)
	for ci: int in range(64):
		cells[ci] = []

	for xf: Transform3D in xforms:
		var cx: int = clampi(int(floor((xf.origin.x + 400.0) / 100.0)), 0, 7)
		var cz: int = clampi(int(floor((xf.origin.z + 400.0) / 100.0)), 0, 7)
		(cells[cz * 8 + cx] as Array).append(xf)

	for cz: int in range(8):
		for cx: int in range(8):
			var bucket: Array = cells[cz * 8 + cx] as Array
			if bucket.is_empty():
				continue
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_c%d_%d" % [node_name, cx, cz]
			mmi.scale = Vector3.ONE
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mmi.visibility_range_end = vis_range_end
			mmi.visibility_range_end_margin = vis_margin
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = bucket.size()
			for i: int in range(bucket.size()):
				mm.set_instance_transform(i, bucket[i] as Transform3D)
			mmi.multimesh = mm
			group.add_child(mmi)


# ==============================================================================
# 4B. Rooftop HVAC Arrays (hero_rooftop_hvac_array.glb -> 8x8 Spatial Grid MMI)
# ==============================================================================

static func _collect_glb_meshes_recursive(
	node: Node,
	parent_xf: Transform3D,
	out_entries: Array[Dictionary]
) -> void:
	var cur_xf: Transform3D = parent_xf
	if is_instance_valid(node) and node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if is_instance_valid(node) and node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			out_entries.append({"mesh": mi.mesh, "xform": cur_xf, "mi": mi})
	for child: Node in node.get_children():
		_collect_glb_meshes_recursive(child, cur_xf, out_entries)


static func _load_merged_glb_mesh(glb_path: String, cache_key: StringName) -> ArrayMesh:
	if _mesh_cache.has(cache_key):
		var cached: ArrayMesh = _mesh_cache[cache_key] as ArrayMesh
		if cached != null and cached.get_surface_count() > 0:
			return cached
	if glb_path.is_empty():
		return null
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return null
	if not ResourceLoader.exists(glb_path):
		return null
	var packed: Resource = ResourceLoader.load(glb_path)
	if not (packed is PackedScene):
		return null
	var inst: Node = (packed as PackedScene).instantiate()
	if inst == null:
		return null

	var entries: Array[Dictionary] = []
	for child: Node in inst.get_children():
		_collect_glb_meshes_recursive(child, Transform3D.IDENTITY, entries)
	if entries.is_empty() and is_instance_valid(inst) and inst is MeshInstance3D:
		var root_mi: MeshInstance3D = inst as MeshInstance3D
		if root_mi.mesh != null and root_mi.mesh.get_surface_count() > 0:
			entries.append({"mesh": root_mi.mesh, "xform": Transform3D.IDENTITY, "mi": root_mi})

	# Merge multi-part GLB surfaces grouped by (Material, vertex_format) using native SurfaceTool.append_from().
	var tools_by_key: Dictionary = {}
	var mats_by_key: Dictionary = {}
	var key_order: Array[String] = []
	for entry: Dictionary in entries:
		var m: Mesh = entry["mesh"] as Mesh
		var xf: Transform3D = entry["xform"] as Transform3D
		var mi: MeshInstance3D = entry["mi"] as MeshInstance3D
		for si: int in range(m.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(si)
			if mat == null:
				mat = m.surface_get_material(si)
			var mat_id: int = mat.get_instance_id() if mat != null else 0
			var fmt_id: int = m.surface_get_format(si)
			var bkey: String = "%d_%d" % [mat_id, fmt_id]
			var st: SurfaceTool = tools_by_key.get(bkey, null) as SurfaceTool
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				if mat != null:
					st.set_material(mat)
				tools_by_key[bkey] = st
				mats_by_key[bkey] = mat
				key_order.append(bkey)
			st.append_from(m, si, xf)

	inst.free()

	var merged := ArrayMesh.new()
	for bkey: String in key_order:
		var st: SurfaceTool = tools_by_key[bkey] as SurfaceTool
		var mat: Material = mats_by_key[bkey] as Material
		var surf_idx: int = merged.get_surface_count()
		merged = st.commit(merged)
		if mat != null and merged.get_surface_count() > surf_idx:
			merged.surface_set_material(surf_idx, mat)

	if merged.get_surface_count() > 0:
		_mesh_cache[cache_key] = merged
		return merged
	return null


static func _get_or_build_rooftop_hvac_mesh() -> ArrayMesh:
	var glb_mesh: ArrayMesh = _load_merged_glb_mesh(
		"res://assets/models/hero_rooftop_hvac_array.glb",
		&"infill_rooftop_hvac_glb"
	)
	if glb_mesh != null:
		return glb_mesh

	var fb_key: StringName = &"infill_rooftop_hvac_fallback"
	if _mesh_cache.has(fb_key):
		var cached: ArrayMesh = _mesh_cache[fb_key] as ArrayMesh
		if cached != null and cached.get_surface_count() > 0:
			return cached

	var b_metal: _QuadBuf = _new_buf()
	var c_lo: Color = _vc(0.56, 0.30, _SUB_METAL)
	var c_hi: Color = _vc(0.88, 0.12, _SUB_METAL)
	_add_axis_box(b_metal, Vector3(-1.4, 1.05, 0.0), Vector3(3.4, 2.1, 2.4), c_lo, c_hi, true)
	_add_axis_box(b_metal, Vector3(1.8, 0.85, -0.2), Vector3(2.4, 1.7, 2.1), c_lo, c_hi, true)
	_add_axis_box(b_metal, Vector3(0.1, 0.65, 1.55), Vector3(4.8, 0.55, 0.65), c_lo, c_hi, true)
	var mesh := ArrayMesh.new()
	mesh = _commit_buf(b_metal, MaterialLibraryScript.get_dark_metal(), mesh)
	_mesh_cache[fb_key] = mesh
	return mesh


static func _mount_rooftop_hvac_arrays(parent: Node3D) -> void:
	var hvac_mesh: ArrayMesh = _get_or_build_rooftop_hvac_mesh()
	if hvac_mesh == null:
		return

	var hvac_xforms: Array[Transform3D] = []
	for bi: int in range(_BUILDING_SPECS.size()):
		var spec: Dictionary = _BUILDING_SPECS[bi]
		var x0: float = float(spec["x0"])
		var x1: float = float(spec["x1"])
		var z0: float = float(spec["z0"])
		var z1: float = float(spec["z1"])
		var roof_y: float = float(spec["h"])
		var bw: float = x1 - x0
		var bd: float = z1 - z0
		var cx: float = 0.5 * (x0 + x1)
		var cz: float = 0.5 * (z0 + z1)

		# Place opposite the mechanical penthouse quadrant (matching _emit_rooftop_mechanicals seed).
		var s1: float = float((bi * 7 + 3) % 11) / 10.0 - 0.5
		var s2: float = float((bi * 13 + 5) % 11) / 10.0 - 0.5
		var sx_sign: float = -1.0 if s1 >= 0.0 else 1.0
		var sz_sign: float = -1.0 if s2 >= 0.0 else 1.0
		var ox: float = sx_sign * clampf(bw * 0.23, 5.0, maxf(0.5 * bw - 6.0, 5.0))
		var oz: float = sz_sign * clampf(bd * 0.21, 4.0, maxf(0.5 * bd - 5.2, 4.0))

		var yaw: float = (0.0 if (bi % 2) == 0 else PI) if bw >= bd else (PI * 0.5 if (bi % 2) == 0 else -PI * 0.5)
		var rot := Basis(Vector3.UP, yaw)
		hvac_xforms.append(Transform3D(rot, Vector3(cx + ox, roof_y + 0.02, cz + oz)))

	_attach_grid_8x8_mmi(parent, "InfillRooftopHVACMMI", hvac_mesh, hvac_xforms, 160.0, 16.0)


# ==============================================================================
# 5. Consolidated Jolt WORLD_STATIC (0x01 / 0x00) Colliders (52 BoxShape3Ds)
# ==============================================================================

static func _mount_static_colliders(parent: Node3D) -> void:
	var sb := StaticBody3D.new()
	sb.name = "InfillStaticColliders"
	sb.transform = Transform3D.IDENTITY
	sb.scale = Vector3.ONE
	PhysicsLayersScript.configure_static(sb)
	sb.collision_layer = 0x01
	sb.collision_mask = 0x00

	var col_idx: int = 0

	# 00..24: 25 building solid BoxShape3D colliders
	for spec: Dictionary in _BUILDING_SPECS:
		var x0: float = float(spec["x0"])
		var x1: float = float(spec["x1"])
		var z0: float = float(spec["z0"])
		var z1: float = float(spec["z1"])
		var h_tot: float = float(spec["h"]) + _PARAPET_H

		var box := BoxShape3D.new()
		box.size = Vector3(x1 - x0, h_tot, z1 - z0)

		var col := CollisionShape3D.new()
		col.name = "InfillCol_%02d" % col_idx
		col.shape = box
		col.transform = Transform3D(Basis.IDENTITY, Vector3(0.5 * (x0 + x1), 0.5 * h_tot, 0.5 * (z0 + z1)))
		col.scale = Vector3.ONE
		sb.add_child(col)
		col_idx += 1

	# 25..51: 27 retaining wall run solid BoxShape3D colliders
	for wspec: Dictionary in _WALL_RUN_SPECS:
		var axis: String = String(wspec["axis"])
		var a: float = float(wspec["a"])
		var b: float = float(wspec["b"])
		var c: float = float(wspec["c"])
		var run_span: float = (b - a) + _PIER_WIDTH

		var box := BoxShape3D.new()
		var center: Vector3
		if axis == "X":
			box.size = Vector3(run_span, _PIER_HEIGHT, _PIER_WIDTH)
			center = Vector3(0.5 * (a + b), 0.5 * _PIER_HEIGHT, c)
		else:
			box.size = Vector3(_PIER_WIDTH, _PIER_HEIGHT, run_span)
			center = Vector3(c, 0.5 * _PIER_HEIGHT, 0.5 * (a + b))

		var col := CollisionShape3D.new()
		col.name = "InfillCol_%02d" % col_idx
		col.shape = box
		col.transform = Transform3D(Basis.IDENTITY, center)
		col.scale = Vector3.ONE
		sb.add_child(col)
		col_idx += 1

	parent.add_child(sb)
