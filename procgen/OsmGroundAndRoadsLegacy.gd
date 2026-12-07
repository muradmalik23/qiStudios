## LEGACY flat-ground builder (pre-PvE). Kept only as a fallback used by OsmGroundAndRoadsBuilder
## while the new terrain/road/walkway parts are missing. Do not extend.
extends RefCounted
## 1:1 OpenStreetMap Purdue University Campus Ground, Roads, Walkways, Plazas,
## Street Signage, and Hero Fountains/Pond Builder (Godot 4.6.3 Forward+, Jolt 3D).

const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

# ==============================================================================
# 1. Canonical 1:1 OSM Campus Bounds, Sector Grid & Elevation Stratification
# ==============================================================================

const APRON_MIN_X: float = -1030.0
const APRON_MAX_X: float = 470.0
const APRON_MIN_Z: float = -860.0
const APRON_MAX_Z: float = 690.0
const APRON_SIZE_X: float = 1500.0
const APRON_SIZE_Z: float = 1550.0
const APRON_CENTER_X: float = -280.0
const APRON_CENTER_Z: float = -85.0
const APRON_THICKNESS_Y: float = 4.0

const SECTOR_COLS: int = 4
const SECTOR_ROWS: int = 4
const SECTOR_COUNT: int = 16
const SECTOR_WIDTH_X: float = 375.0
const SECTOR_DEPTH_Z: float = 387.5

# Strictly non-coplanar elevation layers (0.0000 m^2 Z-fighting)
const Y_APRON: float = 0.0000
const Y_TURF_GRASS: float = 0.0080
const Y_TURF_PARK_MALL: float = 0.0092
const Y_TURF_PITCH: float = 0.0102
const Y_TURF_GARDEN: float = 0.0110
const Y_TURF_PLANTING_BED: float = 0.0119
const Y_PLAZA_CONCRETE: float = 0.0160
const Y_PLAZA_LIMESTONE: float = 0.0168
const Y_FOUNTAIN_PAD: float = 0.0172
const Y_WALKWAY_STD: float = 0.0240
const Y_WALKWAY_BORDER: float = 0.0248
const Y_WALKWAY_PROMINENT: float = 0.0254
const Y_ROAD_JUNCTION_CAP: float = 0.0319
const Y_ROAD_ASPHALT: float = 0.0320
const Y_CURB_CROWN: float = 0.1050
const Y_CURB_OUTER_BASE: float = 0.0150
const Y_MARKING_DASH: float = 0.0380
const Y_MARKING_CROSSWALK: float = 0.0386

# Hero 1:1 Purdue Water & Cryo Landmark Positions
const ENGINEERING_FOUNTAIN_POS: Vector3 = Vector3(23.40, 0.0, -151.36)
const LOEB_FOUNTAIN_POS: Vector3 = Vector3(-150.16, 0.0, 252.41)
const JOHN_PURDUE_FOUNTAIN_POS: Vector3 = Vector3(-53.60, 0.0, 222.67)
const DE_BEDOUT_FOUNTAIN_POS: Vector3 = Vector3(264.34, 0.0, 85.76)
const SINNINGER_POND_POS: Vector3 = Vector3(-7.79, 0.0, 23.08)

const CRYO_FOG_RADIUS_M: float = 55.0
const CRYO_FOG_MIN_Y: float = -2.0
const CRYO_FOG_MAX_Y: float = 12.0

const ROAD_GRID_CELL_M: float = 24.0
const STREET_SIGN_MIN_SPACING_M: float = 32.0
const STREET_SIGN_MIN_ROAD_CLEARANCE_M: float = 1.45

# Deterministic material surface slot indices per sector ArrayMesh
const MAT_SLOT_CONCRETE: int = 0
const MAT_SLOT_GRASS: int = 1
const MAT_SLOT_LIMESTONE_DEFAULT: int = 2
const MAT_SLOT_LIMESTONE_TRIM: int = 3
const MAT_SLOT_ASPHALT: int = 4
const MAT_SLOT_MARKINGS: int = 5
const MAT_SLOT_COUNT: int = 6

# Static caches hold strictly RefCounted Resources and pure data (NEVER Nodes).
static var _cached_sector_meshes: Array[ArrayMesh] = []
static var _cached_sign_meshes: Dictionary = {}
static var _cached_fountain_meshes: Dictionary = {}
static var _cached_materials: Dictionary = {}
static var _cached_road_network: Dictionary = {}


# ==============================================================================
# 2. Custom Scene Nodes (Cryo-Fog Spatial Predicates & Lifecycle Safety)
# ==============================================================================

class OsmGroundAndRoadsRootNode extends Node3D:
	var cryo_fog_radius: float = 55.0
	var local_origin_offset: Vector3 = Vector3.ZERO

	func is_in_cryo_fog(world_pos: Vector3) -> bool:
		if not world_pos.is_finite():
			return false
		if not is_finite(cryo_fog_radius) or cryo_fog_radius <= 0.0:
			return false
		var root_pos: Vector3 = global_position if is_inside_tree() else position
		var center: Vector3 = root_pos + Vector3(23.40, 0.0, -151.36) - local_origin_offset
		if world_pos.y < center.y - 2.0 or world_pos.y > center.y + 12.0:
			return false
		var dx: float = world_pos.x - center.x
		var dz: float = world_pos.z - center.z
		return (dx * dx + dz * dz) <= (cryo_fog_radius * cryo_fog_radius)

	func is_position_in_cryo_fog(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func get_cryo_fog_radius() -> float:
		return cryo_fog_radius


class OsmEngineeringFountainNode extends Node3D:
	var cryo_fog_radius: float = 55.0

	func is_in_cryo_fog(world_pos: Vector3) -> bool:
		if not world_pos.is_finite():
			return false
		if not is_finite(cryo_fog_radius) or cryo_fog_radius <= 0.0:
			return false
		var center: Vector3 = global_position if is_inside_tree() else position
		if world_pos.y < center.y - 2.0 or world_pos.y > center.y + 12.0:
			return false
		var dx: float = world_pos.x - center.x
		var dz: float = world_pos.z - center.z
		return (dx * dx + dz * dz) <= (cryo_fog_radius * cryo_fog_radius)

	func is_position_in_cryo_fog(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func is_in_cryo_fog_at(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func contains_cryo_fog_point(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func get_cryo_fog_radius() -> float:
		return cryo_fog_radius


# ==============================================================================
# 3. Fast Indexed ArrayMesh Surface Buffer (+Y CW Winding Enforced)
# ==============================================================================

class _SurfaceBuf extends RefCounted:
	var verts: PackedVector3Array = PackedVector3Array()
	var norms: PackedVector3Array = PackedVector3Array()
	var tangents: PackedFloat32Array = PackedFloat32Array()
	var colors: PackedColorArray = PackedColorArray()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var material: Material = null
	var is_flat_up: bool = false

	func is_empty() -> bool:
		return indices.is_empty() or verts.is_empty()

	func commit_to_mesh(mesh: ArrayMesh) -> void:
		if is_empty():
			return
		var v_count: int = verts.size()
		if is_flat_up:
			norms.resize(v_count)
			norms.fill(Vector3.UP)
			var needed: int = v_count * 4
			var tan_buf: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0, 1.0])
			while tan_buf.size() < needed:
				tan_buf.append_array(tan_buf)
			tangents = tan_buf.slice(0, needed)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var surf_idx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if material != null:
			mesh.surface_set_material(surf_idx, material)


# ==============================================================================
# 4. Public Static API
# ==============================================================================

static func clear_cache() -> void:
	_cached_sector_meshes.clear()
	_cached_sign_meshes.clear()
	_cached_fountain_meshes.clear()
	_cached_materials.clear()
	_cached_road_network.clear()


static func is_in_cryo_fog(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if world_pos.y < CRYO_FOG_MIN_Y or world_pos.y > CRYO_FOG_MAX_Y:
		return false
	var dx: float = world_pos.x - ENGINEERING_FOUNTAIN_POS.x
	var dz: float = world_pos.z - ENGINEERING_FOUNTAIN_POS.z
	return (dx * dx + dz * dz) <= (CRYO_FOG_RADIUS_M * CRYO_FOG_RADIUS_M)


static func build_campus_ground_and_roads(options: Dictionary = {}) -> Node3D:
	OsmCampusLoaderScript.ensure_loaded()

	var root: OsmGroundAndRoadsRootNode = OsmGroundAndRoadsRootNode.new()
	root.name = "OsmGroundAndRoadsRoot"
	root.position = Vector3.ZERO
	root.scale = Vector3.ONE
	root.local_origin_offset = Vector3.ZERO

	# 1. Continuous 1,500m x 1,550m Jolt StaticBody3D Apron (top face at Y = 0.000m)
	var apron_body: StaticBody3D = StaticBody3D.new()
	apron_body.name = "CampusApronStaticBody"
	PhysicsLayersScript.configure_static(apron_body)
	apron_body.position = Vector3(APRON_CENTER_X, -0.5 * APRON_THICKNESS_Y, APRON_CENTER_Z)
	var apron_shape: BoxShape3D = BoxShape3D.new()
	apron_shape.size = Vector3(APRON_SIZE_X, APRON_THICKNESS_Y, APRON_SIZE_Z)
	var apron_col: CollisionShape3D = CollisionShape3D.new()
	apron_col.name = "ApronCollisionShape"
	apron_col.shape = apron_shape
	apron_body.add_child(apron_col)
	root.add_child(apron_body)

	# 2. 4x4 Spatial Sector Mesh Batching (16 MeshInstance3D nodes)
	var include_plazas: bool = _opt_bool(options, "include_plazas", true)
	var include_walkways: bool = _opt_bool(options, "include_walkways", true)
	var include_curbs: bool = _opt_bool(options, "include_curbs", true)
	var include_markings: bool = _opt_bool(options, "include_markings", true)
	var include_street_signs: bool = _opt_bool(options, "include_street_signs", true)
	var include_fountains: bool = _opt_bool(options, "include_fountains", true)
	var use_cache: bool = _opt_bool(options, "use_cache", true)

	var is_default_geom: bool = (
		include_plazas
		and include_walkways
		and include_curbs
		and include_markings
	)

	var sector_meshes: Array[ArrayMesh] = []
	if use_cache and is_default_geom and _cached_sector_meshes.size() == SECTOR_COUNT:
		sector_meshes = _cached_sector_meshes
	else:
		sector_meshes = _compile_all_campus_sector_meshes(
			include_plazas,
			include_walkways,
			include_curbs,
			include_markings
		)
		if use_cache and is_default_geom:
			_cached_sector_meshes = sector_meshes

	var sectors_root: Node3D = Node3D.new()
	sectors_root.name = "GroundSectors"
	for sz: int in range(SECTOR_ROWS):
		for sx: int in range(SECTOR_COLS):
			var s_idx: int = sz * SECTOR_COLS + sx
			var s_mi: MeshInstance3D = MeshInstance3D.new()
			s_mi.name = "Sector_%d_%d" % [sx, sz]
			s_mi.mesh = sector_meshes[s_idx]
			s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			sectors_root.add_child(s_mi)
	root.add_child(sectors_root)

	# 3. Real OSM Street Nameplate Posts along all 8 Major Purdue Corridors
	if include_street_signs:
		var campus_rect: Rect2 = Rect2(
			Vector2(APRON_MIN_X, APRON_MIN_Z),
			Vector2(APRON_SIZE_X, APRON_SIZE_Z)
		)
		var signs_root: Node3D = _build_street_signs_hierarchy(campus_rect, Vector2.ZERO, false)
		root.add_child(signs_root)

	# 4. Hero 1:1 Purdue Fountains & Sinninger Pond
	if include_fountains:
		var full_rect: Rect2 = Rect2(
			Vector2(APRON_MIN_X, APRON_MIN_Z),
			Vector2(APRON_SIZE_X, APRON_SIZE_Z)
		)
		var fountains_root: Node3D = _build_fountains_hierarchy(full_rect, Vector2.ZERO, false)
		root.add_child(fountains_root)

	return root


static func build_sector_ground(
	rect_xz: Rect2,
	local_origin_xz: Vector2 = Vector2.ZERO,
	options: Dictionary = {}
) -> Node3D:
	OsmCampusLoaderScript.ensure_loaded()

	var safe_origin: Vector2 = local_origin_xz if local_origin_xz.is_finite() else Vector2.ZERO
	var safe_rect: Rect2 = rect_xz
	if not safe_rect.position.is_finite() or not safe_rect.size.is_finite():
		safe_rect = Rect2(Vector2(-80.0, -80.0), Vector2(160.0, 160.0))
	if safe_rect.size.x <= 0.0 or safe_rect.size.y <= 0.0:
		safe_rect = safe_rect.abs()
	if safe_rect.size.x < 1.0:
		safe_rect.size.x = 1.0
	if safe_rect.size.y < 1.0:
		safe_rect.size.y = 1.0

	var root: OsmGroundAndRoadsRootNode = OsmGroundAndRoadsRootNode.new()
	root.name = "OsmSectorGroundRoot"
	root.position = Vector3.ZERO
	root.scale = Vector3.ONE
	root.local_origin_offset = Vector3(safe_origin.x, 0.0, safe_origin.y)

	# 1. Cropped Jolt StaticBody3D Apron (top face at Y = 0.000m)
	var rect_center: Vector2 = safe_rect.get_center()
	var apron_body: StaticBody3D = StaticBody3D.new()
	apron_body.name = "SectorApronStaticBody"
	PhysicsLayersScript.configure_static(apron_body)
	apron_body.position = Vector3(
		rect_center.x - safe_origin.x,
		-0.5 * APRON_THICKNESS_Y,
		rect_center.y - safe_origin.y
	)
	var apron_shape: BoxShape3D = BoxShape3D.new()
	apron_shape.size = Vector3(safe_rect.size.x, APRON_THICKNESS_Y, safe_rect.size.y)
	var apron_col: CollisionShape3D = CollisionShape3D.new()
	apron_col.name = "ApronCollisionShape"
	apron_col.shape = apron_shape
	apron_body.add_child(apron_col)
	root.add_child(apron_body)

	# 2. Cropped Multi-Surface Ground Mesh
	var include_plazas: bool = _opt_bool(options, "include_plazas", true)
	var include_walkways: bool = _opt_bool(options, "include_walkways", true)
	var include_curbs: bool = _opt_bool(options, "include_curbs", true)
	var include_markings: bool = _opt_bool(options, "include_markings", true)
	var include_street_signs: bool = _opt_bool(options, "include_street_signs", true)
	var include_fountains: bool = _opt_bool(options, "include_fountains", true)

	var sector_mesh: ArrayMesh = _compile_cropped_sector_mesh(
		safe_rect,
		safe_origin,
		include_plazas,
		include_walkways,
		include_curbs,
		include_markings
	)
	var sector_mi: MeshInstance3D = MeshInstance3D.new()
	sector_mi.name = "SectorGroundMesh"
	sector_mi.mesh = sector_mesh
	sector_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sector_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	root.add_child(sector_mi)

	# 3. Cropped Street Signs
	if include_street_signs:
		var signs_root: Node3D = _build_street_signs_hierarchy(safe_rect, safe_origin, true)
		root.add_child(signs_root)

	# 4. Cropped Hero Fountains & Sinninger Pond
	if include_fountains:
		var fountains_root: Node3D = _build_fountains_hierarchy(safe_rect, safe_origin, true)
		root.add_child(fountains_root)

	return root


static func get_drivable_road_splines(min_length_m: float = 35.0) -> Array[PackedVector3Array]:
	OsmCampusLoaderScript.ensure_loaded()
	var safe_min_len: float = maxf(0.0, min_length_m if is_finite(min_length_m) else 35.0)
	var roads: Array[Dictionary] = OsmCampusLoaderScript.get_all_roads()
	var splines: Array[PackedVector3Array] = []

	for road: Dictionary in roads:
		var length_m: float = _dict_float(road, "length_m", 0.0)
		if length_m < safe_min_len:
			continue
		var service_str: String = _dict_str(road, "service", "")
		if service_str == "parking_aisle" or service_str == "driveway":
			continue
		var pts_2d: PackedVector2Array = _dict_vec2_array(road, "points")
		if pts_2d.size() < 2:
			continue

		var poly_3d: PackedVector3Array = PackedVector3Array()
		poly_3d.resize(pts_2d.size())
		for i: int in range(pts_2d.size()):
			var p: Vector2 = pts_2d[i]
			poly_3d[i] = Vector3(p.x, 0.05, p.y)
		splines.append(poly_3d)

	return splines


static func get_road_splines() -> Dictionary:
	OsmCampusLoaderScript.ensure_loaded()
	var roads: Array[Dictionary] = OsmCampusLoaderScript.get_all_roads()
	var out: Dictionary = {}

	for road: Dictionary in roads:
		var service_str: String = _dict_str(road, "service", "")
		if service_str == "parking_aisle" or service_str == "driveway":
			continue
		var length_m: float = _dict_float(road, "length_m", 0.0)
		if length_m < 20.0:
			continue
		var pts_2d: PackedVector2Array = _dict_vec2_array(road, "points")
		if pts_2d.size() < 2:
			continue

		var road_id: String = _dict_str(road, "id", "")
		if road_id.is_empty():
			continue
		var key_sn: StringName = StringName(road_id.replace("/", "_"))
		var poly_3d: PackedVector3Array = PackedVector3Array()
		poly_3d.resize(pts_2d.size())
		for i: int in range(pts_2d.size()):
			var p: Vector2 = pts_2d[i]
			poly_3d[i] = Vector3(p.x, 0.05, p.y)

		var disp_name: String = _dict_str(road, "name", "")
		if disp_name.is_empty():
			disp_name = road_id
		out[key_sn] = {
			"id": key_sn,
			"display_name": disp_name,
			"points": poly_3d,
			"start": poly_3d[0],
			"end": poly_3d[poly_3d.size() - 1],
			"width": _dict_float(road, "width_m", 6.0),
			"lanes": _dict_int(road, "lanes", 2),
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": Y_ROAD_ASPHALT,
			"length_m": length_m,
		}

	return out


# ==============================================================================
# 5. Material Slot Resolution & Cached Custom Materials
# ==============================================================================

static func _get_slot_materials() -> Array[Material]:
	var mats: Array[Material] = []
	mats.resize(MAT_SLOT_COUNT)
	mats[MAT_SLOT_CONCRETE] = MaterialLibraryScript.get_sidewalk_concrete()
	mats[MAT_SLOT_GRASS] = MaterialLibraryScript.get_grass_turf()
	mats[MAT_SLOT_LIMESTONE_DEFAULT] = MaterialLibraryScript.get_indiana_limestone(&"default")
	mats[MAT_SLOT_LIMESTONE_TRIM] = MaterialLibraryScript.get_indiana_limestone(&"trim")
	mats[MAT_SLOT_ASPHALT] = MaterialLibraryScript.get_wet_asphalt(false, 2.0, 0.58)
	mats[MAT_SLOT_MARKINGS] = _get_road_markings_material()
	return mats


static func _get_road_markings_material() -> Material:
	var decal_mat: ShaderMaterial = MaterialLibraryScript.get_road_markings_decal()
	if decal_mat != null:
		return decal_mat
	if _cached_materials.has(&"fallback_markings"):
		return _cached_materials[&"fallback_markings"] as Material
	var fallback: StandardMaterial3D = StandardMaterial3D.new()
	fallback.albedo_color = Color(0.84, 0.85, 0.86, 1.0)
	fallback.roughness = 0.42
	fallback.metallic = 0.0
	fallback.vertex_color_use_as_albedo = false
	_cached_materials[&"fallback_markings"] = fallback
	return fallback


static func _get_pond_water_material() -> StandardMaterial3D:
	if _cached_materials.has(&"pond_mirror_water"):
		return _cached_materials[&"pond_mirror_water"] as StandardMaterial3D
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.032, 0.062, 0.082, 1.0)
	mat.metallic = 0.10
	mat.roughness = 0.03
	mat.metallic_specular = 0.86
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.85
	mat.clearcoat_roughness = 0.04
	mat.vertex_color_use_as_albedo = false
	_cached_materials[&"pond_mirror_water"] = mat
	return mat


# ==============================================================================
# 6. Sector & Cropped Mesh Compilation Pipeline
# ==============================================================================

static func _sector_index_xz(x: float, z: float) -> int:
	var sx: int = clampi(floori((x - APRON_MIN_X) / SECTOR_WIDTH_X), 0, SECTOR_COLS - 1)
	var sz: int = clampi(floori((z - APRON_MIN_Z) / SECTOR_DEPTH_Z), 0, SECTOR_ROWS - 1)
	return sz * SECTOR_COLS + sx


static func _compile_all_campus_sector_meshes(
	include_plazas: bool,
	include_walkways: bool,
	include_curbs: bool,
	include_markings: bool
) -> Array[ArrayMesh]:
	var slot_mats: Array[Material] = _get_slot_materials()
	var sector_bufs: Array = []
	sector_bufs.resize(SECTOR_COUNT)
	for s_idx: int in range(SECTOR_COUNT):
		var slots: Array[_SurfaceBuf] = []
		slots.resize(MAT_SLOT_COUNT)
		for m_idx: int in range(MAT_SLOT_COUNT):
			var buf: _SurfaceBuf = _SurfaceBuf.new()
			buf.material = slot_mats[m_idx]
			buf.is_flat_up = (m_idx != MAT_SLOT_LIMESTONE_TRIM)
			slots[m_idx] = buf
		sector_bufs[s_idx] = slots

	# Base visual concrete apron across all 16 sectors at Y = 0.000m
	var vc_apron: Color = Color(0.94, 0.14, 0.0, 0.0)
	for sz: int in range(SECTOR_ROWS):
		var z_min: float = APRON_MIN_Z + float(sz) * SECTOR_DEPTH_Z
		for sx: int in range(SECTOR_COLS):
			var x_min: float = APRON_MIN_X + float(sx) * SECTOR_WIDTH_X
			var s_idx: int = sz * SECTOR_COLS + sx
			var s_slots: Array[_SurfaceBuf] = sector_bufs[s_idx] as Array[_SurfaceBuf]
			_emit_subdivided_apron_rect(
				s_slots[MAT_SLOT_CONCRETE],
				x_min,
				z_min,
				SECTOR_WIDTH_X,
				SECTOR_DEPTH_Z,
				4,
				4,
				Y_APRON,
				vc_apron
			)

	var campus_rect: Rect2 = Rect2(
		Vector2(APRON_MIN_X, APRON_MIN_Z),
		Vector2(APRON_SIZE_X, APRON_SIZE_Z)
	)
	_emit_osm_ground_layers(
		sector_bufs,
		true,
		campus_rect,
		Vector2.ZERO,
		include_plazas,
		include_walkways,
		include_curbs,
		include_markings
	)

	var meshes: Array[ArrayMesh] = []
	meshes.resize(SECTOR_COUNT)
	for s_idx: int in range(SECTOR_COUNT):
		var mesh: ArrayMesh = ArrayMesh.new()
		var s_slots: Array[_SurfaceBuf] = sector_bufs[s_idx] as Array[_SurfaceBuf]
		for m_idx: int in range(MAT_SLOT_COUNT):
			s_slots[m_idx].commit_to_mesh(mesh)
		meshes[s_idx] = mesh

	return meshes


static func _compile_cropped_sector_mesh(
	rect_xz: Rect2,
	origin_xz: Vector2,
	include_plazas: bool,
	include_walkways: bool,
	include_curbs: bool,
	include_markings: bool
) -> ArrayMesh:
	var slot_mats: Array[Material] = _get_slot_materials()
	var single_slots: Array[_SurfaceBuf] = []
	single_slots.resize(MAT_SLOT_COUNT)
	for m_idx: int in range(MAT_SLOT_COUNT):
		var buf: _SurfaceBuf = _SurfaceBuf.new()
		buf.material = slot_mats[m_idx]
		buf.is_flat_up = (m_idx != MAT_SLOT_LIMESTONE_TRIM)
		single_slots[m_idx] = buf

	var sector_bufs: Array = [single_slots]

	# Base visual concrete apron covering rect_xz (shifted by -origin_xz) at Y = 0.000m
	var vc_apron: Color = Color(0.94, 0.14, 0.0, 0.0)
	_emit_subdivided_apron_rect(
		single_slots[MAT_SLOT_CONCRETE],
		rect_xz.position.x - origin_xz.x,
		rect_xz.position.y - origin_xz.y,
		rect_xz.size.x,
		rect_xz.size.y,
		2,
		2,
		Y_APRON,
		vc_apron
	)

	_emit_osm_ground_layers(
		sector_bufs,
		false,
		rect_xz,
		origin_xz,
		include_plazas,
		include_walkways,
		include_curbs,
		include_markings
	)

	var mesh: ArrayMesh = ArrayMesh.new()
	for m_idx: int in range(MAT_SLOT_COUNT):
		single_slots[m_idx].commit_to_mesh(mesh)
	return mesh


static func _pick_buf(
	sector_bufs: Array,
	use_sector_grid: bool,
	world_x: float,
	world_z: float,
	mat_slot: int
) -> _SurfaceBuf:
	var s_idx: int = _sector_index_xz(world_x, world_z) if use_sector_grid else 0
	var slots: Array[_SurfaceBuf] = sector_bufs[s_idx] as Array[_SurfaceBuf]
	return slots[mat_slot]


static func _emit_osm_ground_layers(
	sector_bufs: Array,
	use_sector_grid: bool,
	filter_rect: Rect2,
	origin_xz: Vector2,
	include_plazas: bool,
	include_walkways: bool,
	include_curbs: bool,
	include_markings: bool
) -> void:
	var clip_rect: Rect2 = filter_rect.grow(3.0)
	var mall_rects: Array[Rect2] = _collect_prominent_mall_rects()

	if include_plazas:
		_emit_plazas_and_lawns(sector_bufs, use_sector_grid, filter_rect, clip_rect, origin_xz)
		_emit_fountain_limestone_pads(sector_bufs, use_sector_grid, clip_rect, origin_xz)

	if include_walkways:
		_emit_walkways(sector_bufs, use_sector_grid, filter_rect, clip_rect, origin_xz, mall_rects)

	var net: Dictionary = _get_or_build_road_network()
	_emit_roads_and_curbs(
		sector_bufs,
		use_sector_grid,
		filter_rect,
		clip_rect,
		origin_xz,
		net,
		include_curbs
	)

	if include_markings:
		_emit_road_markings(
			sector_bufs,
			use_sector_grid,
			filter_rect,
			clip_rect,
			origin_xz,
			net
		)


# ==============================================================================
# 7. Plazas, Lawns, Gardens & Fountain Pads (Y = 0.0080m .. 0.0172m)
# ==============================================================================

static func _collect_prominent_mall_rects() -> Array[Rect2]:
	var plazas: Array[Dictionary] = OsmCampusLoaderScript.get_all_plazas_and_lawns()
	var rects: Array[Rect2] = []
	for p: Dictionary in plazas:
		var kind: String = _dict_str(p, "kind", "")
		if kind != "park_mall":
			continue
		var p_name: String = _dict_str(p, "name", "").to_lower()
		if p_name.is_empty():
			continue
		if (
			p_name.contains("mall")
			or p_name.contains("bell tower")
			or p_name.contains("founders")
			or p_name.contains("academy")
			or p_name.contains("plaza")
		):
			var aabb: Rect2 = _dict_rect2(p, "aabb_xz")
			if aabb.size.x > 0.0 and aabb.size.y > 0.0:
				rects.append(aabb.grow(14.0))
	return rects


static func _emit_plazas_and_lawns(
	sector_bufs: Array,
	use_sector_grid: bool,
	filter_rect: Rect2,
	clip_rect: Rect2,
	origin_xz: Vector2
) -> void:
	var plazas: Array[Dictionary] = OsmCampusLoaderScript.get_all_plazas_and_lawns()
	var count: int = plazas.size()

	for idx: int in range(count):
		var plaza: Dictionary = plazas[idx]
		var aabb: Rect2 = _dict_rect2(plaza, "aabb_xz")
		if not use_sector_grid and not aabb.intersects(filter_rect, true):
			continue

		var kind: String = _dict_str(plaza, "kind", "plaza")
		var surface: String = _dict_str(plaza, "surface", "concrete")
		var name_str: String = _dict_str(plaza, "name", "")

		# CRITICAL: Always branch on kind == "water" and kind == "fountain" FIRST!
		if kind == "water":
			continue

		var micro: float = float(idx % 29) * 0.00003
		var y_val: float = Y_PLAZA_CONCRETE + micro
		var mat_slot: int = MAT_SLOT_CONCRETE
		var vcol: Color = Color(0.94, 0.15, 0.0, 0.0)

		if kind == "fountain":
			y_val = Y_PLAZA_LIMESTONE + micro
			mat_slot = MAT_SLOT_LIMESTONE_DEFAULT
			vcol = Color(0.96, 0.10, 0.0, 0.50)
		elif kind == "grass":
			y_val = Y_TURF_GRASS + micro
			mat_slot = MAT_SLOT_GRASS
			vcol = Color(0.96, 0.12, 0.0, 0.20)
		elif kind == "park_mall":
			if surface != "paved":
				y_val = Y_TURF_PARK_MALL + micro
				mat_slot = MAT_SLOT_GRASS
				vcol = Color(0.98, 0.08, 0.0, 0.20)
			else:
				y_val = Y_PLAZA_LIMESTONE + micro
				mat_slot = MAT_SLOT_LIMESTONE_DEFAULT
				vcol = Color(0.96, 0.10, 0.0, 0.50)
		elif kind == "pitch":
			if surface == "grass":
				y_val = Y_TURF_PITCH + micro
				mat_slot = MAT_SLOT_GRASS
				vcol = Color(1.00, 0.05, 0.0, 0.20)
			else:
				y_val = Y_PLAZA_CONCRETE + micro
				mat_slot = MAT_SLOT_CONCRETE
				vcol = Color(0.92, 0.18, 0.0, 0.0)
		elif kind == "garden":
			y_val = Y_TURF_GARDEN + micro
			mat_slot = MAT_SLOT_GRASS
			vcol = Color(0.76, 0.42, 0.0, 0.20)
		elif kind == "planting_bed":
			y_val = Y_TURF_PLANTING_BED + micro
			mat_slot = MAT_SLOT_GRASS
			vcol = Color(0.62, 0.65, 0.0, 0.20)
		else:
			if not name_str.is_empty():
				y_val = Y_PLAZA_LIMESTONE + micro
				mat_slot = MAT_SLOT_LIMESTONE_DEFAULT
				vcol = Color(0.96, 0.10, 0.0, 0.50)
			else:
				y_val = Y_PLAZA_CONCRETE + micro
				mat_slot = MAT_SLOT_CONCRETE
				vcol = Color(0.94, 0.15, 0.0, 0.0)

		var outer_ring: PackedVector2Array = _dict_vec2_array(plaza, "outer_ring")
		if outer_ring.size() < 3:
			continue
		var holes_var: Variant = plaza.get("hole_rings", [])
		var holes_arr: Array = holes_var as Array if typeof(holes_var) == TYPE_ARRAY else []

		var tri_ring: PackedVector2Array = outer_ring
		if not holes_arr.is_empty():
			tri_ring = OsmCampusLoaderScript.bridge_holes_for_triangulation(outer_ring, holes_arr)
		var tri_indices: PackedInt32Array = Geometry2D.triangulate_polygon(tri_ring)
		if tri_indices.is_empty() and not holes_arr.is_empty():
			tri_ring = outer_ring
			tri_indices = Geometry2D.triangulate_polygon(outer_ring)

		var tri_count: int = tri_indices.size() / 3
		for t: int in range(tri_count):
			var p0: Vector2 = tri_ring[tri_indices[t * 3]]
			var p1: Vector2 = tri_ring[tri_indices[t * 3 + 1]]
			var p2: Vector2 = tri_ring[tri_indices[t * 3 + 2]]
			var cx: float = (p0.x + p1.x + p2.x) * (1.0 / 3.0)
			var cz: float = (p0.y + p1.y + p2.y) * (1.0 / 3.0)
			if not use_sector_grid and not clip_rect.has_point(Vector2(cx, cz)):
				continue

			var buf: _SurfaceBuf = _pick_buf(sector_bufs, use_sector_grid, cx, cz, mat_slot)
			var v0: Vector3 = Vector3(p0.x - origin_xz.x, y_val, p0.y - origin_xz.y)
			var v1: Vector3 = Vector3(p1.x - origin_xz.x, y_val, p1.y - origin_xz.y)
			var v2: Vector3 = Vector3(p2.x - origin_xz.x, y_val, p2.y - origin_xz.y)
			_add_flat_tri_up(buf, v0, v1, v2, p0 * 0.25, p1 * 0.25, p2 * 0.25, vcol)


static func _emit_fountain_limestone_pads(
	sector_bufs: Array,
	use_sector_grid: bool,
	clip_rect: Rect2,
	origin_xz: Vector2
) -> void:
	var pads: Array[Dictionary] = [
		{"pos": Vector2(ENGINEERING_FOUNTAIN_POS.x, ENGINEERING_FOUNTAIN_POS.z), "r": 14.2, "segs": 32},
		{"pos": Vector2(LOEB_FOUNTAIN_POS.x, LOEB_FOUNTAIN_POS.z), "r": 10.4, "segs": 28},
		{"pos": Vector2(JOHN_PURDUE_FOUNTAIN_POS.x, JOHN_PURDUE_FOUNTAIN_POS.z), "r": 5.2, "segs": 24},
		{"pos": Vector2(DE_BEDOUT_FOUNTAIN_POS.x, DE_BEDOUT_FOUNTAIN_POS.z), "r": 6.2, "segs": 24},
	]
	var vc_pad: Color = Color(0.96, 0.10, 0.0, 0.50)

	for pad: Dictionary in pads:
		var center: Vector2 = pad["pos"] as Vector2
		var radius: float = float(pad["r"])
		var segs: int = int(pad["segs"])
		var pad_rect: Rect2 = Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0))
		if not use_sector_grid and not pad_rect.intersects(clip_rect, true):
			continue

		var buf: _SurfaceBuf = _pick_buf(
			sector_bufs,
			use_sector_grid,
			center.x,
			center.y,
			MAT_SLOT_LIMESTONE_DEFAULT
		)
		var c3: Vector3 = Vector3(center.x - origin_xz.x, Y_FOUNTAIN_PAD, center.y - origin_xz.y)
		for i: int in range(segs):
			var a0: float = TAU * float(i) / float(segs)
			var a1: float = TAU * float(i + 1) / float(segs)
			var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * radius
			var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * radius
			var v0: Vector3 = Vector3(p0.x - origin_xz.x, Y_FOUNTAIN_PAD, p0.y - origin_xz.y)
			var v1: Vector3 = Vector3(p1.x - origin_xz.x, Y_FOUNTAIN_PAD, p1.y - origin_xz.y)
			_add_flat_tri_up(buf, c3, v0, v1, center * 0.25, p0 * 0.25, p1 * 0.25, vc_pad)


# ==============================================================================
# 8. Walkways & Prominent Mall Promenades (Y = 0.0240m .. 0.0257m)
# ==============================================================================

static func _is_prominent_walkway(
	walkway: Dictionary,
	mall_rects: Array[Rect2]
) -> bool:
	var w_name: String = _dict_str(walkway, "name", "")
	if not w_name.is_empty():
		return true
	var highway: String = _dict_str(walkway, "highway", "")
	if highway == "pedestrian":
		return true
	var surface: String = _dict_str(walkway, "surface", "")
	if surface == "paving_stones":
		return true
	var mid: Vector2 = _dict_vec2(walkway, "midpoint_vec2")
	for m_rect: Rect2 in mall_rects:
		if m_rect.has_point(mid):
			return true
	return false


static func _emit_walkways(
	sector_bufs: Array,
	use_sector_grid: bool,
	filter_rect: Rect2,
	clip_rect: Rect2,
	origin_xz: Vector2,
	mall_rects: Array[Rect2]
) -> void:
	var walkways: Array[Dictionary] = OsmCampusLoaderScript.get_all_walkways()
	var count: int = walkways.size()
	var vc_walk: Color = Color(0.95, 0.14, 0.0, 0.0)
	var vc_trim: Color = Color(0.96, 0.12, 0.0, 0.50)

	for w_idx: int in range(count):
		var walkway: Dictionary = walkways[w_idx]
		var aabb: Rect2 = _dict_rect2(walkway, "aabb_xz").grow(3.0)
		if not use_sector_grid and not aabb.intersects(filter_rect, true):
			continue

		var raw_pts: PackedVector2Array = _dict_vec2_array(walkway, "points")
		var pts: PackedVector2Array = _clean_polyline_points(raw_pts, 0.04)
		var n: int = pts.size()
		if n < 2:
			continue

		var width_m: float = clampf(_dict_float(walkway, "width_m", 2.2), 1.2, 12.0)
		var half_w: float = 0.5 * width_m
		var prominent: bool = _is_prominent_walkway(walkway, mall_rects)
		var micro: float = float(w_idx % 17) * 0.00002
		var y_walk: float = (Y_WALKWAY_PROMINENT if prominent else Y_WALKWAY_STD) + micro
		var y_border: float = Y_WALKWAY_BORDER + micro

		var miters: PackedVector2Array = _compute_polyline_miters(pts)
		var cum_len: float = 0.0

		for i: int in range(n - 1):
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			var seg_len: float = p0.distance_to(p1)
			if seg_len <= 1e-4:
				continue
			var mid: Vector2 = 0.5 * (p0 + p1)
			var next_len: float = cum_len + seg_len

			if use_sector_grid or clip_rect.has_point(mid):
				var m0: Vector2 = miters[i]
				var m1: Vector2 = miters[i + 1]

				var l0: Vector2 = p0 + m0 * half_w - origin_xz
				var r0: Vector2 = p0 - m0 * half_w - origin_xz
				var l1: Vector2 = p1 + m1 * half_w - origin_xz
				var r1: Vector2 = p1 - m1 * half_w - origin_xz

				var buf_conc: _SurfaceBuf = _pick_buf(
					sector_bufs,
					use_sector_grid,
					mid.x,
					mid.y,
					MAT_SLOT_CONCRETE
				)
				_add_flat_quad_up(
					buf_conc,
					Vector3(l0.x, y_walk, l0.y),
					Vector3(r0.x, y_walk, r0.y),
					Vector3(r1.x, y_walk, r1.y),
					Vector3(l1.x, y_walk, l1.y),
					Vector2(0.0, cum_len),
					Vector2(1.0, cum_len),
					Vector2(1.0, next_len),
					Vector2(0.0, next_len),
					vc_walk
				)

				if prominent:
					var buf_trim: _SurfaceBuf = _pick_buf(
						sector_bufs,
						use_sector_grid,
						mid.x,
						mid.y,
						MAT_SLOT_LIMESTONE_TRIM
					)
					var in_off: float = maxf(0.0, half_w - 0.02)
					var out_off: float = half_w + 0.20

					# Left 0.20m Indiana limestone border strip
					var ll_out0: Vector2 = p0 + m0 * out_off - origin_xz
					var ll_in0: Vector2 = p0 + m0 * in_off - origin_xz
					var ll_in1: Vector2 = p1 + m1 * in_off - origin_xz
					var ll_out1: Vector2 = p1 + m1 * out_off - origin_xz
					_add_flat_quad_up(
						buf_trim,
						Vector3(ll_out0.x, y_border, ll_out0.y),
						Vector3(ll_in0.x, y_border, ll_in0.y),
						Vector3(ll_in1.x, y_border, ll_in1.y),
						Vector3(ll_out1.x, y_border, ll_out1.y),
						Vector2(0.0, cum_len),
						Vector2(0.22, cum_len),
						Vector2(0.22, next_len),
						Vector2(0.0, next_len),
						vc_trim
					)

					# Right 0.20m Indiana limestone border strip
					var rr_in0: Vector2 = p0 - m0 * in_off - origin_xz
					var rr_out0: Vector2 = p0 - m0 * out_off - origin_xz
					var rr_out1: Vector2 = p1 - m1 * out_off - origin_xz
					var rr_in1: Vector2 = p1 - m1 * in_off - origin_xz
					_add_flat_quad_up(
						buf_trim,
						Vector3(rr_in0.x, y_border, rr_in0.y),
						Vector3(rr_out0.x, y_border, rr_out0.y),
						Vector3(rr_out1.x, y_border, rr_out1.y),
						Vector3(rr_in1.x, y_border, rr_in1.y),
						Vector2(0.0, cum_len),
						Vector2(0.22, cum_len),
						Vector2(0.22, next_len),
						Vector2(0.0, next_len),
						vc_trim
					)

			cum_len = next_len


# ==============================================================================
# 9. Road Network Spatial Index, Asphalt Ribbons & Beveled Limestone Curbs
# ==============================================================================

static func _road_grid_key(cx: int, cz: int) -> int:
	return (cx + 32768) * 65536 + (cz + 32768)


static func _highway_priority_rank(highway: String) -> int:
	match highway:
		"primary":
			return 6
		"primary_link":
			return 5
		"tertiary":
			return 4
		"tertiary_link":
			return 3
		"residential":
			return 2
		"unclassified":
			return 1
		_:
			return 0


static func _get_or_build_road_network() -> Dictionary:
	if not _cached_road_network.is_empty():
		return _cached_road_network

	var raw_roads: Array[Dictionary] = OsmCampusLoaderScript.get_all_roads()
	var clean_roads: Array[Dictionary] = []
	var seg_ax: PackedFloat32Array = PackedFloat32Array()
	var seg_az: PackedFloat32Array = PackedFloat32Array()
	var seg_bx: PackedFloat32Array = PackedFloat32Array()
	var seg_bz: PackedFloat32Array = PackedFloat32Array()
	var seg_hw: PackedFloat32Array = PackedFloat32Array()
	var seg_ridx: PackedInt32Array = PackedInt32Array()
	var seg_sidx: PackedInt32Array = PackedInt32Array()
	var cell_map: Dictionary = {}
	var vertex_buckets: Dictionary = {}

	for r_i: int in range(raw_roads.size()):
		var road: Dictionary = raw_roads[r_i]
		var pts: PackedVector2Array = _clean_polyline_points(_dict_vec2_array(road, "points"), 0.05)
		if pts.size() < 2:
			continue

		var clean_idx: int = clean_roads.size()
		var width_m: float = clampf(_dict_float(road, "width_m", 6.0), 3.0, 24.0)
		var half_w: float = 0.5 * width_m
		var highway: String = _dict_str(road, "highway", "service")
		var service_str: String = _dict_str(road, "service", "")
		var name_str: String = _dict_str(road, "name", "")
		var alt_name_str: String = _dict_str(road, "alt_name", "")

		var entry: Dictionary = {
			"road_idx": clean_idx,
			"id": _dict_str(road, "id", ""),
			"highway": highway,
			"service": service_str,
			"name": name_str,
			"alt_name": alt_name_str,
			"lanes": _dict_int(road, "lanes", 2),
			"oneway": _dict_bool(road, "oneway", false),
			"width_m": width_m,
			"half_w": half_w,
			"length_m": _dict_float(road, "length_m", 0.0),
			"aabb_xz": _dict_rect2(road, "aabb_xz"),
			"points": pts,
			"rank": _highway_priority_rank(highway),
		}
		clean_roads.append(entry)

		# Index vertices for fast road-junction detection (2.0m quantized cells)
		for p_idx: int in range(pts.size()):
			var vp: Vector2 = pts[p_idx]
			var vkey: int = _road_grid_key(roundi(vp.x * 0.5), roundi(vp.y * 0.5))
			if not vertex_buckets.has(vkey):
				var new_list: Array[Dictionary] = []
				vertex_buckets[vkey] = new_list
			var vlist: Array[Dictionary] = vertex_buckets[vkey] as Array[Dictionary]
			vlist.append({
				"pos": vp,
				"road_idx": clean_idx,
				"half_w": half_w,
				"is_endpoint": (p_idx == 0 or p_idx == pts.size() - 1),
			})

		# Index segments into 24.0m spatial hash cells expanded by (half_w + 0.65m)
		var pad: float = half_w + 0.65
		for s_i: int in range(pts.size() - 1):
			var a: Vector2 = pts[s_i]
			var b: Vector2 = pts[s_i + 1]
			if a.distance_squared_to(b) <= 1e-5:
				continue
			var g_seg_id: int = seg_ax.size()
			seg_ax.append(a.x)
			seg_az.append(a.y)
			seg_bx.append(b.x)
			seg_bz.append(b.y)
			seg_hw.append(half_w)
			seg_ridx.append(clean_idx)
			seg_sidx.append(s_i)

			var min_cx: int = floori((minf(a.x, b.x) - pad) / ROAD_GRID_CELL_M)
			var max_cx: int = floori((maxf(a.x, b.x) + pad) / ROAD_GRID_CELL_M)
			var min_cz: int = floori((minf(a.y, b.y) - pad) / ROAD_GRID_CELL_M)
			var max_cz: int = floori((maxf(a.y, b.y) + pad) / ROAD_GRID_CELL_M)

			for cz: int in range(min_cz, max_cz + 1):
				for cx: int in range(min_cx, max_cx + 1):
					var ckey: int = _road_grid_key(cx, cz)
					if not cell_map.has(ckey):
						cell_map[ckey] = PackedInt32Array()
					var arr: PackedInt32Array = cell_map[ckey] as PackedInt32Array
					arr.append(g_seg_id)
					cell_map[ckey] = arr

	# Extract deduplicated road-to-road junctions (2+ distinct roads meeting)
	var junctions: Array[Dictionary] = []
	var junc_cell_map: Dictionary = {}
	for vkey_var: Variant in vertex_buckets.keys():
		var vlist: Array[Dictionary] = vertex_buckets[vkey_var] as Array[Dictionary]
		if vlist.size() < 2:
			continue
		var first_road: int = int((vlist[0] as Dictionary)["road_idx"])
		var multi_road: bool = false
		var max_hw: float = 0.0
		var sum_pos: Vector2 = Vector2.ZERO
		var road_ids_at_junc: PackedInt32Array = PackedInt32Array()

		for item: Dictionary in vlist:
			var r_id: int = int(item["road_idx"])
			if r_id != first_road:
				multi_road = true
			if not road_ids_at_junc.has(r_id):
				road_ids_at_junc.append(r_id)
			var hw_i: float = float(item["half_w"])
			if hw_i > max_hw:
				max_hw = hw_i
			sum_pos += item["pos"] as Vector2

		if not multi_road:
			continue

		var j_pos: Vector2 = sum_pos / float(vlist.size())
		var j_idx: int = junctions.size()
		junctions.append({
			"pos": j_pos,
			"max_half_w": max_hw,
			"road_indices": road_ids_at_junc,
		})

		var j_pad: float = max_hw + 8.0
		var j_min_cx: int = floori((j_pos.x - j_pad) / ROAD_GRID_CELL_M)
		var j_max_cx: int = floori((j_pos.x + j_pad) / ROAD_GRID_CELL_M)
		var j_min_cz: int = floori((j_pos.y - j_pad) / ROAD_GRID_CELL_M)
		var j_max_cz: int = floori((j_pos.y + j_pad) / ROAD_GRID_CELL_M)
		for cz: int in range(j_min_cz, j_max_cz + 1):
			for cx: int in range(j_min_cx, j_max_cx + 1):
				var jckey: int = _road_grid_key(cx, cz)
				if not junc_cell_map.has(jckey):
					junc_cell_map[jckey] = PackedInt32Array()
				var jarr: PackedInt32Array = junc_cell_map[jckey] as PackedInt32Array
				jarr.append(j_idx)
				junc_cell_map[jckey] = jarr

	_cached_road_network = {
		"roads": clean_roads,
		"seg_ax": seg_ax,
		"seg_az": seg_az,
		"seg_bx": seg_bx,
		"seg_bz": seg_bz,
		"seg_hw": seg_hw,
		"seg_ridx": seg_ridx,
		"seg_sidx": seg_sidx,
		"cell_map": cell_map,
		"junctions": junctions,
		"junc_cell_map": junc_cell_map,
	}
	return _cached_road_network


static func _is_point_in_other_road_fast(
	px: float,
	pz: float,
	ignore_road_idx: int,
	ignore_seg_idx: int,
	extra_margin: float,
	cell_map: Dictionary,
	seg_ax: PackedFloat32Array,
	seg_az: PackedFloat32Array,
	seg_bx: PackedFloat32Array,
	seg_bz: PackedFloat32Array,
	seg_hw: PackedFloat32Array,
	seg_ridx: PackedInt32Array,
	seg_sidx: PackedInt32Array
) -> bool:
	var cx: int = floori(px / ROAD_GRID_CELL_M)
	var cz: int = floori(pz / ROAD_GRID_CELL_M)
	var ckey: int = _road_grid_key(cx, cz)
	if not cell_map.has(ckey):
		return false

	var bucket: PackedInt32Array = cell_map[ckey] as PackedInt32Array
	var b_len: int = bucket.size()
	for i: int in range(b_len):
		var gid: int = bucket[i]
		var r_idx: int = seg_ridx[gid]
		if r_idx == ignore_road_idx:
			if ignore_seg_idx < 0 or absi(seg_sidx[gid] - ignore_seg_idx) <= 1:
				continue

		var ax: float = seg_ax[gid]
		var az: float = seg_az[gid]
		var abx: float = seg_bx[gid] - ax
		var abz: float = seg_bz[gid] - az
		var len_sq: float = abx * abx + abz * abz
		var t: float = 0.0
		if len_sq > 1e-8:
			t = clampf(((px - ax) * abx + (pz - az) * abz) / len_sq, 0.0, 1.0)
		var dx: float = px - (ax + abx * t)
		var dz: float = pz - (az + abz * t)
		var thresh: float = seg_hw[gid] + extra_margin
		if (dx * dx + dz * dz) <= (thresh * thresh):
			return true
	return false


static func _is_near_road_junction_fast(
	px: float,
	pz: float,
	own_road_idx: int,
	inset_m: float,
	junc_cell_map: Dictionary,
	junctions: Array[Dictionary]
) -> bool:
	var cx: int = floori(px / ROAD_GRID_CELL_M)
	var cz: int = floori(pz / ROAD_GRID_CELL_M)
	var ckey: int = _road_grid_key(cx, cz)
	if not junc_cell_map.has(ckey):
		return false
	var bucket: PackedInt32Array = junc_cell_map[ckey] as PackedInt32Array
	for i: int in range(bucket.size()):
		var j_dict: Dictionary = junctions[bucket[i]]
		var j_pos: Vector2 = j_dict["pos"] as Vector2
		var r_thresh: float = float(j_dict["max_half_w"]) + inset_m
		var dx: float = px - j_pos.x
		var dz: float = pz - j_pos.y
		if (dx * dx + dz * dz) <= (r_thresh * r_thresh):
			var r_ids: PackedInt32Array = j_dict["road_indices"] as PackedInt32Array
			if own_road_idx < 0 or r_ids.has(own_road_idx):
				return true
	return false


static func _emit_roads_and_curbs(
	sector_bufs: Array,
	use_sector_grid: bool,
	filter_rect: Rect2,
	clip_rect: Rect2,
	origin_xz: Vector2,
	net: Dictionary,
	include_curbs: bool
) -> void:
	var roads: Array[Dictionary] = net["roads"] as Array[Dictionary]
	var cell_map: Dictionary = net["cell_map"] as Dictionary
	var seg_ax: PackedFloat32Array = net["seg_ax"] as PackedFloat32Array
	var seg_az: PackedFloat32Array = net["seg_az"] as PackedFloat32Array
	var seg_bx: PackedFloat32Array = net["seg_bx"] as PackedFloat32Array
	var seg_bz: PackedFloat32Array = net["seg_bz"] as PackedFloat32Array
	var seg_hw: PackedFloat32Array = net["seg_hw"] as PackedFloat32Array
	var seg_ridx: PackedInt32Array = net["seg_ridx"] as PackedInt32Array
	var seg_sidx: PackedInt32Array = net["seg_sidx"] as PackedInt32Array
	var junctions: Array[Dictionary] = net["junctions"] as Array[Dictionary]

	var vc_road: Color = Color(0.95, 0.16, 0.0, 0.0)
	var vc_curb_lo: Color = Color(0.84, 0.22, 0.0, 0.50)
	var vc_curb_hi: Color = Color(0.97, 0.08, 0.0, 0.50)

	# 1. Octagonal junction asphalt pads so multi-way intersections have zero wedge gaps
	for j_dict: Dictionary in junctions:
		var j_pos: Vector2 = j_dict["pos"] as Vector2
		if not use_sector_grid and not clip_rect.has_point(j_pos):
			continue
		var j_rad: float = float(j_dict["max_half_w"])
		var j_buf: _SurfaceBuf = _pick_buf(
			sector_bufs,
			use_sector_grid,
			j_pos.x,
			j_pos.y,
			MAT_SLOT_ASPHALT
		)
		var jc: Vector3 = Vector3(j_pos.x - origin_xz.x, Y_ROAD_JUNCTION_CAP, j_pos.y - origin_xz.y)
		var cap_segs: int = 10
		for k: int in range(cap_segs):
			var a0: float = TAU * float(k) / float(cap_segs)
			var a1: float = TAU * float(k + 1) / float(cap_segs)
			var q0: Vector2 = j_pos + Vector2(cos(a0), sin(a0)) * j_rad
			var q1: Vector2 = j_pos + Vector2(cos(a1), sin(a1)) * j_rad
			_add_flat_tri_up(
				j_buf,
				jc,
				Vector3(q0.x - origin_xz.x, Y_ROAD_JUNCTION_CAP, q0.y - origin_xz.y),
				Vector3(q1.x - origin_xz.x, Y_ROAD_JUNCTION_CAP, q1.y - origin_xz.y),
				Vector2(0.5, 0.5),
				Vector2(0.5 + 0.45 * cos(a0), 0.5 + 0.45 * sin(a0)),
				Vector2(0.5 + 0.45 * cos(a1), 0.5 + 0.45 * sin(a1)),
				vc_road
			)

	# 2. All 483 Mitered Road Asphalt Ribbons + Beveled Indiana Limestone Curbs
	for road: Dictionary in roads:
		var aabb: Rect2 = (road["aabb_xz"] as Rect2).grow(14.0)
		if not use_sector_grid and not aabb.intersects(filter_rect, true):
			continue

		var r_idx: int = int(road["road_idx"])
		var pts: PackedVector2Array = road["points"] as PackedVector2Array
		var n: int = pts.size()
		var half_w: float = float(road["half_w"])
		var rank: int = int(road["rank"])
		var y_road: float = Y_ROAD_ASPHALT + float(rank) * 0.00007 + float(r_idx % 19) * 0.000003

		var miters: PackedVector2Array = _compute_polyline_miters(pts)
		var cum_len: float = 0.0

		# Endpoint round semicircular asphalt caps on dead-ends / bends
		for end_idx: int in [0, n - 1]:
			var ep: Vector2 = pts[end_idx]
			if use_sector_grid or clip_rect.has_point(ep):
				var ep_buf: _SurfaceBuf = _pick_buf(
					sector_bufs,
					use_sector_grid,
					ep.x,
					ep.y,
					MAT_SLOT_ASPHALT
				)
				var ec: Vector3 = Vector3(ep.x - origin_xz.x, Y_ROAD_JUNCTION_CAP, ep.y - origin_xz.y)
				for k: int in range(8):
					var a0: float = TAU * float(k) / 8.0
					var a1: float = TAU * float(k + 1) / 8.0
					var q0: Vector2 = ep + Vector2(cos(a0), sin(a0)) * half_w
					var q1: Vector2 = ep + Vector2(cos(a1), sin(a1)) * half_w
					_add_flat_tri_up(
						ep_buf,
						ec,
						Vector3(q0.x - origin_xz.x, Y_ROAD_JUNCTION_CAP, q0.y - origin_xz.y),
						Vector3(q1.x - origin_xz.x, Y_ROAD_JUNCTION_CAP, q1.y - origin_xz.y),
						Vector2(0.5, cum_len),
						Vector2(0.5, cum_len),
						Vector2(0.5, cum_len),
						vc_road
					)

		for i: int in range(n - 1):
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			var seg_vec: Vector2 = p1 - p0
			var seg_len: float = seg_vec.length()
			if seg_len <= 1e-4:
				continue

			var mid: Vector2 = 0.5 * (p0 + p1)
			var next_len: float = cum_len + seg_len
			var m0: Vector2 = miters[i]
			var m1: Vector2 = miters[i + 1]

			if use_sector_grid or clip_rect.has_point(mid):
				var l0: Vector2 = p0 + m0 * half_w - origin_xz
				var r0: Vector2 = p0 - m0 * half_w - origin_xz
				var l1: Vector2 = p1 + m1 * half_w - origin_xz
				var r1: Vector2 = p1 - m1 * half_w - origin_xz

				var buf_asph: _SurfaceBuf = _pick_buf(
					sector_bufs,
					use_sector_grid,
					mid.x,
					mid.y,
					MAT_SLOT_ASPHALT
				)
				_add_flat_quad_up(
					buf_asph,
					Vector3(l0.x, y_road, l0.y),
					Vector3(r0.x, y_road, r0.y),
					Vector3(r1.x, y_road, r1.y),
					Vector3(l1.x, y_road, l1.y),
					Vector2(0.0, cum_len),
					Vector2(1.0, cum_len),
					Vector2(1.0, next_len),
					Vector2(0.0, next_len),
					vc_road
				)

			# Smooth 0.22m-wide 3-face beveled Indiana limestone curbs (run-length merged & suppressed inside junctions!)
			if include_curbs and String(road["service"]) != "parking_aisle":
				var seg_dir: Vector2 = seg_vec / seg_len
				var left_n2: Vector2 = Vector2(seg_dir.y, -seg_dir.x)
				var sub_count: int = clampi(ceili(seg_len / 4.0), 1, 64)
				var inv_sub: float = 1.0 / float(sub_count)

				for side_sign: float in [1.0, -1.0]:
					var out_n2: Vector2 = left_n2 * side_sign
					var run_start: int = -1
					var run_sector: int = -1

					for sub_i: int in range(sub_count):
						var t_mid: float = (float(sub_i) + 0.5) * inv_sub
						var smid: Vector2 = p0.lerp(p1, t_mid)
						var check_pt: Vector2 = smid + out_n2 * (half_w + 0.06)
						var is_open: bool = use_sector_grid or clip_rect.has_point(smid)
						if is_open:
							is_open = not _is_point_in_other_road_fast(
								check_pt.x,
								check_pt.y,
								r_idx,
								i,
								0.25,
								cell_map,
								seg_ax,
								seg_az,
								seg_bx,
								seg_bz,
								seg_hw,
								seg_ridx,
								seg_sidx
							)
						var cur_sec: int = _sector_index_xz(check_pt.x, check_pt.y) if use_sector_grid else 0

						if is_open:
							if run_start < 0:
								run_start = sub_i
								run_sector = cur_sec
							elif cur_sec != run_sector:
								var tr0: float = float(run_start) * inv_sub
								var tr1: float = float(sub_i) * inv_sub
								var slots_prev: Array[_SurfaceBuf] = sector_bufs[run_sector] as Array[_SurfaceBuf]
								_emit_beveled_curb_span(
									slots_prev[MAT_SLOT_LIMESTONE_TRIM],
									p0.lerp(p1, tr0) - origin_xz,
									p0.lerp(p1, tr1) - origin_xz,
									m0.lerp(m1, tr0) * side_sign,
									m0.lerp(m1, tr1) * side_sign,
									out_n2,
									half_w,
									y_road,
									lerpf(cum_len, next_len, tr0),
									lerpf(cum_len, next_len, tr1),
									vc_curb_lo,
									vc_curb_hi
								)
								run_start = sub_i
								run_sector = cur_sec
						elif run_start >= 0:
							var tr0_b: float = float(run_start) * inv_sub
							var tr1_b: float = float(sub_i) * inv_sub
							var slots_b: Array[_SurfaceBuf] = sector_bufs[run_sector] as Array[_SurfaceBuf]
							_emit_beveled_curb_span(
								slots_b[MAT_SLOT_LIMESTONE_TRIM],
								p0.lerp(p1, tr0_b) - origin_xz,
								p0.lerp(p1, tr1_b) - origin_xz,
								m0.lerp(m1, tr0_b) * side_sign,
								m0.lerp(m1, tr1_b) * side_sign,
								out_n2,
								half_w,
								y_road,
								lerpf(cum_len, next_len, tr0_b),
								lerpf(cum_len, next_len, tr1_b),
								vc_curb_lo,
								vc_curb_hi
							)
							run_start = -1

					if run_start >= 0:
						var tr0_f: float = float(run_start) * inv_sub
						var slots_f: Array[_SurfaceBuf] = sector_bufs[run_sector] as Array[_SurfaceBuf]
						_emit_beveled_curb_span(
							slots_f[MAT_SLOT_LIMESTONE_TRIM],
							p0.lerp(p1, tr0_f) - origin_xz,
							p1 - origin_xz,
							m0.lerp(m1, tr0_f) * side_sign,
							m1 * side_sign,
							out_n2,
							half_w,
							y_road,
							lerpf(cum_len, next_len, tr0_f),
							next_len,
							vc_curb_lo,
							vc_curb_hi
						)

			cum_len = next_len


static func _emit_beveled_curb_span(
	buf: _SurfaceBuf,
	sp0: Vector2,
	sp1: Vector2,
	off_a: Vector2,
	off_b: Vector2,
	out_n2: Vector2,
	half_w: float,
	y_gutter: float,
	u0: float,
	u1: float,
	vc_lo: Color,
	vc_hi: Color
) -> void:
	# Cross-section distances from road centerline:
	# d0 = half_w (y_gutter = ~0.032m)
	# d1 = half_w + 0.10m (Y_CURB_CROWN = 0.105m)
	# d2 = half_w + 0.18m (Y_CURB_CROWN = 0.105m)
	# d3 = half_w + 0.22m (Y_CURB_OUTER_BASE = 0.015m)
	var d0: float = half_w
	var d1: float = half_w + 0.10
	var d2: float = half_w + 0.18
	var d3: float = half_w + 0.22

	var a0: Vector2 = sp0 + off_a * d0
	var a1: Vector2 = sp0 + off_a * d1
	var a2: Vector2 = sp0 + off_a * d2
	var a3: Vector2 = sp0 + off_a * d3

	var b0: Vector2 = sp1 + off_b * d0
	var b1: Vector2 = sp1 + off_b * d1
	var b2: Vector2 = sp1 + off_b * d2
	var b3: Vector2 = sp1 + off_b * d3

	var out3: Vector3 = Vector3(out_n2.x, 0.0, out_n2.y)
	var n_inner: Vector3 = (Vector3.UP * 0.10 - out3 * (Y_CURB_CROWN - y_gutter)).normalized()
	var n_outer: Vector3 = (Vector3.UP * 0.04 + out3 * (Y_CURB_CROWN - Y_CURB_OUTER_BASE)).normalized()

	# 1. Inner sloped gutter bevel (desired_n.y > 0 -> +Y CW upward!)
	_add_quad_oriented(
		buf,
		Vector3(a0.x, y_gutter, a0.y),
		Vector3(a1.x, Y_CURB_CROWN, a1.y),
		Vector3(b1.x, Y_CURB_CROWN, b1.y),
		Vector3(b0.x, y_gutter, b0.y),
		Vector2(0.0, u0),
		Vector2(0.12, u0),
		Vector2(0.12, u1),
		Vector2(0.0, u1),
		vc_lo,
		vc_hi,
		vc_hi,
		vc_lo,
		n_inner
	)

	# 2. 0.08m-wide flat crown top at Y = 0.105m (+Y CW upward!)
	_add_quad_oriented(
		buf,
		Vector3(a1.x, Y_CURB_CROWN, a1.y),
		Vector3(a2.x, Y_CURB_CROWN, a2.y),
		Vector3(b2.x, Y_CURB_CROWN, b2.y),
		Vector3(b1.x, Y_CURB_CROWN, b1.y),
		Vector2(0.12, u0),
		Vector2(0.20, u0),
		Vector2(0.20, u1),
		Vector2(0.12, u1),
		vc_hi,
		vc_hi,
		vc_hi,
		vc_hi,
		Vector3.UP
	)

	# 3. Outer sloped bevel down to Y = 0.015m (desired_n.y > 0 -> +Y CW upward!)
	_add_quad_oriented(
		buf,
		Vector3(a2.x, Y_CURB_CROWN, a2.y),
		Vector3(a3.x, Y_CURB_OUTER_BASE, a3.y),
		Vector3(b3.x, Y_CURB_OUTER_BASE, b3.y),
		Vector3(b2.x, Y_CURB_CROWN, b2.y),
		Vector2(0.20, u0),
		Vector2(0.30, u0),
		Vector2(0.30, u1),
		Vector2(0.20, u1),
		vc_hi,
		vc_lo,
		vc_lo,
		vc_hi,
		n_outer
	)


# ==============================================================================
# 10. Thermoplastic Centerline Dashes & Crosswalk Zebra Bars (Y = 0.0380..0.0386m)
# ==============================================================================

static func _emit_road_markings(
	sector_bufs: Array,
	use_sector_grid: bool,
	filter_rect: Rect2,
	clip_rect: Rect2,
	origin_xz: Vector2,
	net: Dictionary
) -> void:
	var roads: Array[Dictionary] = net["roads"] as Array[Dictionary]
	var cell_map: Dictionary = net["cell_map"] as Dictionary
	var seg_ax: PackedFloat32Array = net["seg_ax"] as PackedFloat32Array
	var seg_az: PackedFloat32Array = net["seg_az"] as PackedFloat32Array
	var seg_bx: PackedFloat32Array = net["seg_bx"] as PackedFloat32Array
	var seg_bz: PackedFloat32Array = net["seg_bz"] as PackedFloat32Array
	var seg_hw: PackedFloat32Array = net["seg_hw"] as PackedFloat32Array
	var seg_ridx: PackedInt32Array = net["seg_ridx"] as PackedInt32Array
	var seg_sidx: PackedInt32Array = net["seg_sidx"] as PackedInt32Array
	var junctions: Array[Dictionary] = net["junctions"] as Array[Dictionary]
	var junc_cell_map: Dictionary = net["junc_cell_map"] as Dictionary

	# CRITICAL SHADER CONTRACT: UV (0,0)..(1,1) per individual bar + COLOR.r >= 0.94!
	var vc_dash: Color = Color(0.95, 0.18, 0.0, 1.0)
	var vc_zebra: Color = Color(0.94, 0.20, 0.0, 1.0)

	# 1. Centerline Dashes (2.8m dash every 8.0m cycle, 0.16m wide, inset 4.5m from junctions)
	var dash_len: float = 2.8
	var dash_cycle: float = 8.0
	var dash_half_w: float = 0.08

	for road: Dictionary in roads:
		var service_str: String = String(road["service"])
		if not service_str.is_empty():
			continue
		var width_m: float = float(road["width_m"])
		var lanes: int = int(road["lanes"])
		var oneway: bool = bool(road["oneway"])
		if width_m < 5.2:
			continue
		if oneway and lanes < 2:
			continue

		var aabb: Rect2 = (road["aabb_xz"] as Rect2).grow(4.0)
		if not use_sector_grid and not aabb.intersects(filter_rect, true):
			continue

		var r_idx: int = int(road["road_idx"])
		var pts: PackedVector2Array = road["points"] as PackedVector2Array
		var cum_d: float = 0.0

		for s_i: int in range(pts.size() - 1):
			var p0: Vector2 = pts[s_i]
			var p1: Vector2 = pts[s_i + 1]
			var seg_v: Vector2 = p1 - p0
			var seg_len: float = seg_v.length()
			if seg_len <= 0.25:
				cum_d += seg_len
				continue

			var dir: Vector2 = seg_v / seg_len
			var perp: Vector2 = Vector2(dir.y, -dir.x)
			var seg_end_d: float = cum_d + seg_len
			var cycle_idx: int = floori(cum_d / dash_cycle)

			while float(cycle_idx) * dash_cycle < seg_end_d:
				var d_start: float = maxf(cum_d, float(cycle_idx) * dash_cycle + 1.0)
				var d_end: float = minf(seg_end_d, float(cycle_idx) * dash_cycle + 1.0 + dash_len)
				if d_end - d_start >= 0.85:
					var local_s0: float = d_start - cum_d
					var local_s1: float = d_end - cum_d
					var d_mid: Vector2 = p0 + dir * (0.5 * (local_s0 + local_s1))
					if use_sector_grid or clip_rect.has_point(d_mid):
						var in_junc: bool = _is_near_road_junction_fast(
							d_mid.x,
							d_mid.y,
							r_idx,
							4.5,
							junc_cell_map,
							junctions
						)
						if not in_junc and not _is_point_in_other_road_fast(
							d_mid.x,
							d_mid.y,
							r_idx,
							s_i,
							0.35,
							cell_map,
							seg_ax,
							seg_az,
							seg_bx,
							seg_bz,
							seg_hw,
							seg_ridx,
							seg_sidx
						):
							var q_a: Vector2 = p0 + dir * local_s0 - origin_xz
							var q_b: Vector2 = p0 + dir * local_s1 - origin_xz
							var off_w: Vector2 = perp * dash_half_w
							var buf_m: _SurfaceBuf = _pick_buf(
								sector_bufs,
								use_sector_grid,
								d_mid.x,
								d_mid.y,
								MAT_SLOT_MARKINGS
							)
							_add_marking_bar_quad(
								buf_m,
								q_a + off_w,
								q_a - off_w,
								q_b - off_w,
								q_b + off_w,
								Y_MARKING_DASH,
								vc_dash
							)
				cycle_idx += 1

			cum_d = seg_end_d

	# 2. Real OSM Pedestrian Crosswalk Zebra Bars (footway_type == "crossing")
	var walkways: Array[Dictionary] = OsmCampusLoaderScript.get_all_walkways()
	var placed_crossings: PackedVector2Array = PackedVector2Array()

	for walkway: Dictionary in walkways:
		if _dict_str(walkway, "footway_type", "") != "crossing":
			continue
		var w_aabb: Rect2 = _dict_rect2(walkway, "aabb_xz").grow(4.0)
		if not use_sector_grid and not w_aabb.intersects(filter_rect, true):
			continue
		var w_pts: PackedVector2Array = _clean_polyline_points(_dict_vec2_array(walkway, "points"), 0.05)
		if w_pts.size() < 2:
			continue
		var w_mid: Vector2 = _dict_vec2(walkway, "midpoint_vec2")
		if _is_near_existing_pt(w_mid, placed_crossings, 4.5):
			continue
		placed_crossings.append(w_mid)

		for s_i: int in range(w_pts.size() - 1):
			var a: Vector2 = w_pts[s_i]
			var b: Vector2 = w_pts[s_i + 1]
			var sv: Vector2 = b - a
			var slen: float = sv.length()
			if slen < 1.2:
				continue
			var cross_dir: Vector2 = sv / slen
			var bar_long_dir: Vector2 = Vector2(cross_dir.y, -cross_dir.x)
			var step_m: float = 0.95
			var s_pos: float = 0.5 * fmod(slen, step_m) + 0.35
			while s_pos <= slen - 0.35:
				var bp: Vector2 = a + cross_dir * s_pos
				if (use_sector_grid or clip_rect.has_point(bp)) and _is_point_in_other_road_fast(
					bp.x,
					bp.y,
					-1,
					-1,
					-0.35,
					cell_map,
					seg_ax,
					seg_az,
					seg_bx,
					seg_bz,
					seg_hw,
					seg_ridx,
					seg_sidx
				):
					var buf_z: _SurfaceBuf = _pick_buf(
						sector_bufs,
						use_sector_grid,
						bp.x,
						bp.y,
						MAT_SLOT_MARKINGS
					)
					_emit_zebra_bar_at(buf_z, bp - origin_xz, cross_dir, bar_long_dir, vc_zebra)
				s_pos += step_m

	# 3. Supplemental Major Intersection Crosswalks (where no OSM crossing way exists nearby)
	for j_dict: Dictionary in junctions:
		var j_pos: Vector2 = j_dict["pos"] as Vector2
		if not use_sector_grid and not clip_rect.grow(12.0).has_point(j_pos):
			continue
		if _is_near_existing_pt(j_pos, placed_crossings, 15.0):
			continue

		var r_ids: PackedInt32Array = j_dict["road_indices"] as PackedInt32Array
		var has_major: bool = false
		for k: int in range(r_ids.size()):
			var rd: Dictionary = roads[r_ids[k]]
			if int(rd["rank"]) >= 2 and not String(rd["name"]).is_empty():
				has_major = true
				break
		if not has_major:
			continue

		placed_crossings.append(j_pos)
		for k: int in range(mini(r_ids.size(), 2)):
			var rd: Dictionary = roads[r_ids[k]]
			var r_pts: PackedVector2Array = rd["points"] as PackedVector2Array
			var r_hw: float = float(rd["half_w"])
			if r_hw < 2.6 or r_pts.size() < 2:
				continue
			var leg_dir: Vector2 = _find_departure_dir_from_junction(r_pts, j_pos)
			if leg_dir.length_squared() < 0.5:
				continue
			var cw_center: Vector2 = j_pos + leg_dir * (float(j_dict["max_half_w"]) + 2.8)
			if not use_sector_grid and not clip_rect.has_point(cw_center):
				continue
			var across_dir: Vector2 = Vector2(leg_dir.y, -leg_dir.x)
			var span: float = r_hw - 0.55
			var off: float = -span
			while off <= span + 1e-3:
				var bp2: Vector2 = cw_center + across_dir * off
				var buf_z2: _SurfaceBuf = _pick_buf(
					sector_bufs,
					use_sector_grid,
					bp2.x,
					bp2.y,
					MAT_SLOT_MARKINGS
				)
				_emit_zebra_bar_at(buf_z2, bp2 - origin_xz, across_dir, leg_dir, vc_zebra)
				off += 0.95


static func _emit_zebra_bar_at(
	buf: _SurfaceBuf,
	center_local: Vector2,
	width_dir: Vector2,
	length_dir: Vector2,
	vc: Color
) -> void:
	# 0.45m wide x 2.40m long zebra bar, local UV (0,0)..(1,1)
	var hw: Vector2 = width_dir * 0.225
	var hl: Vector2 = length_dir * 1.20
	var c0: Vector2 = center_local - hl + hw
	var c1: Vector2 = center_local - hl - hw
	var c2: Vector2 = center_local + hl - hw
	var c3: Vector2 = center_local + hl + hw
	_add_marking_bar_quad(buf, c0, c1, c2, c3, Y_MARKING_CROSSWALK, vc)


static func _add_marking_bar_quad(
	buf: _SurfaceBuf,
	c0: Vector2,
	c1: Vector2,
	c2: Vector2,
	c3: Vector2,
	y_val: float,
	vc: Color
) -> void:
	_add_flat_quad_up(
		buf,
		Vector3(c0.x, y_val, c0.y),
		Vector3(c1.x, y_val, c1.y),
		Vector3(c2.x, y_val, c2.y),
		Vector3(c3.x, y_val, c3.y),
		Vector2(0.0, 0.0),
		Vector2(1.0, 0.0),
		Vector2(1.0, 1.0),
		Vector2(0.0, 1.0),
		vc
	)


static func _find_departure_dir_from_junction(pts: PackedVector2Array, j_pos: Vector2) -> Vector2:
	var n: int = pts.size()
	var best_i: int = 0
	var best_d2: float = INF
	for i: int in range(n):
		var d2: float = pts[i].distance_squared_to(j_pos)
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
	if best_i < n - 1:
		var d_fwd: Vector2 = pts[best_i + 1] - pts[best_i]
		if d_fwd.length_squared() > 0.25:
			return d_fwd.normalized()
	if best_i > 0:
		var d_bwd: Vector2 = pts[best_i - 1] - pts[best_i]
		if d_bwd.length_squared() > 0.25:
			return d_bwd.normalized()
	return Vector2.ZERO


static func _is_near_existing_pt(pt: Vector2, existing: PackedVector2Array, min_dist: float) -> bool:
	var r2: float = min_dist * min_dist
	for i: int in range(existing.size()):
		if pt.distance_squared_to(existing[i]) < r2:
			return true
	return false


# ==============================================================================
# 11. Real OSM Purdue Street Nameplate Posts (All 8 Major Streets, Zero "//")
# ==============================================================================

static func _classify_street_info(name_str: String, alt_name_str: String) -> Dictionary:
	var combined: String = (name_str + " " + alt_name_str).to_lower()
	if combined.contains("mitch daniels") or combined.contains("west state") or combined.contains("state street"):
		return {"major_id": 0, "label": "Mitch Daniels Blvd Â· W State St"}
	if combined.contains("northwestern"):
		return {"major_id": 1, "label": "Northwestern Ave"}
	if combined.contains("grant street") or combined.contains("north grant") or combined.contains("south grant"):
		return {"major_id": 2, "label": "N Grant St"}
	if combined.contains("university street") or combined.contains("north university") or combined.contains("south university"):
		return {"major_id": 3, "label": "N University St"}
	if combined.contains("stadium"):
		return {"major_id": 4, "label": "W Stadium Ave"}
	if combined.contains("oval drive"):
		return {"major_id": 5, "label": "Oval Dr"}
	if combined.contains("jischke"):
		return {"major_id": 6, "label": "N Martin Jischke Dr"}
	if combined.contains("memorial mall"):
		return {"major_id": 7, "label": "Memorial Mall Dr"}

	var clean: String = name_str.strip_edges()
	if clean.is_empty():
		return {"major_id": -1, "label": ""}
	clean = clean.replace("//", " Â· ")
	clean = clean.replace("Boulevard", "Blvd")
	clean = clean.replace("Avenue", "Ave")
	clean = clean.replace("Street", "St")
	clean = clean.replace("Drive", "Dr")
	var words: PackedStringArray = clean.split(" ", false)
	if words.size() >= 3:
		var first_word: String = words[0]
		if first_word == "North":
			words[0] = "N"
		elif first_word == "South":
			words[0] = "S"
		elif first_word == "East":
			words[0] = "E"
		elif first_word == "West":
			words[0] = "W"
		clean = " ".join(words)
	return {"major_id": -1, "label": clean}


static func _get_or_build_street_sign_descriptors() -> Array[Dictionary]:
	if _cached_sign_meshes.has(&"sign_descriptors"):
		return _cached_sign_meshes[&"sign_descriptors"] as Array[Dictionary]

	var net: Dictionary = _get_or_build_road_network()
	var roads: Array[Dictionary] = net["roads"] as Array[Dictionary]
	var junctions: Array[Dictionary] = net["junctions"] as Array[Dictionary]

	var major_major_cands: Array[Dictionary] = []
	var major_minor_cands: Array[Dictionary] = []

	for j_dict: Dictionary in junctions:
		var j_pos: Vector2 = j_dict["pos"] as Vector2
		var r_ids: PackedInt32Array = j_dict["road_indices"] as PackedInt32Array
		var labels: Array[String] = []
		var major_ids: PackedInt32Array = PackedInt32Array()

		for k: int in range(r_ids.size()):
			var rd: Dictionary = roads[r_ids[k]]
			var info: Dictionary = _classify_street_info(String(rd["name"]), String(rd["alt_name"]))
			var lbl: String = String(info["label"])
			var mid: int = int(info["major_id"])
			if lbl.is_empty():
				continue
			if not labels.has(lbl):
				labels.append(lbl)
			if mid >= 0 and not major_ids.has(mid):
				major_ids.append(mid)

		if major_ids.is_empty() or labels.is_empty():
			continue

		var primary_lbl: String = labels[0]
		var cross_lbl: String = labels[1] if labels.size() >= 2 else ""
		var cand: Dictionary = {
			"anchor_xz": j_pos,
			"primary_label": primary_lbl,
			"cross_label": cross_lbl,
			"major_ids": major_ids,
		}
		if major_ids.size() >= 2:
			major_major_cands.append(cand)
		elif not cross_lbl.is_empty():
			major_minor_cands.append(cand)

	# Corridor anchors for all 8 major streets so every major corridor is guaranteed coverage
	var corridor_anchors: Array[Dictionary] = []
	for target_mid: int in range(8):
		var best_road: Dictionary = {}
		var best_len: float = -1.0
		for rd: Dictionary in roads:
			var info: Dictionary = _classify_street_info(String(rd["name"]), String(rd["alt_name"]))
			if int(info["major_id"]) == target_mid:
				var rlen: float = float(rd["length_m"])
				if rlen > best_len:
					best_len = rlen
					best_road = rd
		if not best_road.is_empty():
			var pts: PackedVector2Array = best_road["points"] as PackedVector2Array
			var mid_pt: Vector2 = pts[pts.size() / 2]
			var info2: Dictionary = _classify_street_info(
				String(best_road["name"]),
				String(best_road["alt_name"])
			)
			var mids: PackedInt32Array = PackedInt32Array([target_mid])
			corridor_anchors.append({
				"anchor_xz": mid_pt,
				"primary_label": String(info2["label"]),
				"cross_label": "",
				"major_ids": mids,
			})

	var all_cands: Array[Dictionary] = []
	all_cands.append_array(major_major_cands)
	all_cands.append_array(major_minor_cands)
	all_cands.append_array(corridor_anchors)

	var placed: Array[Dictionary] = []
	var placed_pts: PackedVector2Array = PackedVector2Array()
	var major_counts: PackedInt32Array = PackedInt32Array()
	major_counts.resize(8)
	major_counts.fill(0)

	var campus_inner: Rect2 = Rect2(
		Vector2(APRON_MIN_X + 20.0, APRON_MIN_Z + 20.0),
		Vector2(APRON_SIZE_X - 40.0, APRON_SIZE_Z - 40.0)
	)

	for cand: Dictionary in all_cands:
		var anchor: Vector2 = cand["anchor_xz"] as Vector2
		if not campus_inner.has_point(anchor):
			continue
		var mids: PackedInt32Array = cand["major_ids"] as PackedInt32Array
		var needs_coverage: bool = false
		for m_i: int in range(mids.size()):
			if major_counts[mids[m_i]] < 2:
				needs_coverage = true
				break

		if placed.size() >= 44 and not needs_coverage:
			continue

		var post_xz: Vector2 = _find_safe_signpost_spot(anchor, placed_pts, campus_inner)
		if not post_xz.is_finite():
			continue

		placed_pts.append(post_xz)
		for m_i: int in range(mids.size()):
			var mid_val: int = mids[m_i]
			if mid_val >= 0 and mid_val < 8:
				major_counts[mid_val] = major_counts[mid_val] + 1

		placed.append({
			"pos_xz": post_xz,
			"primary_label": String(cand["primary_label"]).replace("//", " Â· "),
			"cross_label": String(cand["cross_label"]).replace("//", " Â· "),
		})

	_cached_sign_meshes[&"sign_descriptors"] = placed
	return placed


static func _find_safe_signpost_spot(
	anchor_xz: Vector2,
	existing_pts: PackedVector2Array,
	bounds_rect: Rect2
) -> Vector2:
	var net: Dictionary = _get_or_build_road_network()
	var cell_map: Dictionary = net["cell_map"] as Dictionary
	var seg_ax: PackedFloat32Array = net["seg_ax"] as PackedFloat32Array
	var seg_az: PackedFloat32Array = net["seg_az"] as PackedFloat32Array
	var seg_bx: PackedFloat32Array = net["seg_bx"] as PackedFloat32Array
	var seg_bz: PackedFloat32Array = net["seg_bz"] as PackedFloat32Array
	var seg_hw: PackedFloat32Array = net["seg_hw"] as PackedFloat32Array
	var seg_ridx: PackedInt32Array = net["seg_ridx"] as PackedInt32Array
	var seg_sidx: PackedInt32Array = net["seg_sidx"] as PackedInt32Array

	var radii: Array[float] = [8.8, 11.2, 14.5, 18.0, 22.0, 6.5]
	var angles_deg: Array[float] = [
		45.0, 135.0, 225.0, 315.0,
		20.0, 70.0, 110.0, 160.0, 200.0, 250.0, 290.0, 340.0,
		0.0, 90.0, 180.0, 270.0,
	]
	for r: float in radii:
		for ang_d: float in angles_deg:
			var rad: float = deg_to_rad(ang_d)
			var cand: Vector2 = anchor_xz + Vector2(cos(rad), sin(rad)) * r
			if not bounds_rect.has_point(cand):
				continue
			if _is_near_existing_pt(cand, existing_pts, STREET_SIGN_MIN_SPACING_M):
				continue
			if _is_point_in_other_road_fast(
				cand.x,
				cand.y,
				-1,
				-1,
				0.60,
				cell_map,
				seg_ax,
				seg_az,
				seg_bx,
				seg_bz,
				seg_hw,
				seg_ridx,
				seg_sidx
			):
				continue
			var road_clear: float = OsmCampusLoaderScript.distance_to_nearest_road_edge(cand, 28.0)
			if road_clear < STREET_SIGN_MIN_ROAD_CLEARANCE_M:
				continue
			if OsmCampusLoaderScript.is_point_inside_any_building(cand, 1.2):
				continue
			return cand
	return Vector2(NAN, NAN)


static func _get_shared_signpost_meshes() -> Dictionary:
	if _cached_sign_meshes.has(&"pole_mesh"):
		return _cached_sign_meshes

	var dark_metal: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var gold_metal: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()

	var pole_mesh: CylinderMesh = CylinderMesh.new()
	pole_mesh.top_radius = 0.044
	pole_mesh.bottom_radius = 0.052
	pole_mesh.height = 3.18
	pole_mesh.radial_segments = 10
	pole_mesh.rings = 1
	pole_mesh.material = dark_metal

	var collar_mesh: CylinderMesh = CylinderMesh.new()
	collar_mesh.top_radius = 0.075
	collar_mesh.bottom_radius = 0.095
	collar_mesh.height = 0.28
	collar_mesh.radial_segments = 10
	collar_mesh.rings = 1
	collar_mesh.material = gold_metal

	var finial_mesh: CylinderMesh = CylinderMesh.new()
	finial_mesh.top_radius = 0.020
	finial_mesh.bottom_radius = 0.068
	finial_mesh.height = 0.12
	finial_mesh.radial_segments = 10
	finial_mesh.rings = 1
	finial_mesh.material = gold_metal

	var blade_std: BoxMesh = BoxMesh.new()
	blade_std.size = Vector3(1.42, 0.23, 0.026)
	blade_std.material = dark_metal

	var blade_wide: BoxMesh = BoxMesh.new()
	blade_wide.size = Vector3(2.10, 0.23, 0.026)
	blade_wide.material = dark_metal

	_cached_sign_meshes[&"pole_mesh"] = pole_mesh
	_cached_sign_meshes[&"collar_mesh"] = collar_mesh
	_cached_sign_meshes[&"finial_mesh"] = finial_mesh
	_cached_sign_meshes[&"blade_std"] = blade_std
	_cached_sign_meshes[&"blade_wide"] = blade_wide
	return _cached_sign_meshes


static func _build_street_signs_hierarchy(
	filter_rect: Rect2,
	origin_xz: Vector2,
	use_rect_filter: bool
) -> Node3D:
	var signs_root: Node3D = Node3D.new()
	signs_root.name = "StreetSignsRoot"

	var descriptors: Array[Dictionary] = _get_or_build_street_sign_descriptors()
	var shared: Dictionary = _get_shared_signpost_meshes()
	var pole_mesh: CylinderMesh = shared[&"pole_mesh"] as CylinderMesh
	var collar_mesh: CylinderMesh = shared[&"collar_mesh"] as CylinderMesh
	var finial_mesh: CylinderMesh = shared[&"finial_mesh"] as CylinderMesh
	var blade_std: BoxMesh = shared[&"blade_std"] as BoxMesh
	var blade_wide: BoxMesh = shared[&"blade_wide"] as BoxMesh

	var post_idx: int = 0
	for desc: Dictionary in descriptors:
		var pos_xz: Vector2 = desc["pos_xz"] as Vector2
		if use_rect_filter and not filter_rect.has_point(pos_xz):
			continue

		var primary_lbl: String = String(desc["primary_label"]).replace("//", " Â· ")
		var cross_lbl: String = String(desc["cross_label"]).replace("//", " Â· ")

		var post: Node3D = Node3D.new()
		post.name = "StreetSignPost_%d" % post_idx
		post.position = Vector3(pos_xz.x - origin_xz.x, 0.0, pos_xz.y - origin_xz.y)

		var pole_mi: MeshInstance3D = MeshInstance3D.new()
		pole_mi.name = "SignPoleMesh"
		pole_mi.mesh = pole_mesh
		pole_mi.position = Vector3(0.0, 1.59, 0.0)
		pole_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pole_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		pole_mi.visibility_range_end = 140.0
		post.add_child(pole_mi)

		var collar_mi: MeshInstance3D = MeshInstance3D.new()
		collar_mi.name = "SignBaseCollarMesh"
		collar_mi.mesh = collar_mesh
		collar_mi.position = Vector3(0.0, 0.14, 0.0)
		collar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		collar_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		collar_mi.visibility_range_end = 140.0
		post.add_child(collar_mi)

		var finial_mi: MeshInstance3D = MeshInstance3D.new()
		finial_mi.name = "SignFinialMesh"
		finial_mi.mesh = finial_mesh
		finial_mi.position = Vector3(0.0, 3.24, 0.0)
		finial_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		finial_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		finial_mi.visibility_range_end = 140.0
		post.add_child(finial_mi)

		_attach_sign_blade(
			post,
			"PrimaryBlade",
			primary_lbl,
			2.84,
			0.0,
			blade_wide if primary_lbl.length() > 18 else blade_std
		)
		if not cross_lbl.is_empty():
			_attach_sign_blade(
				post,
				"CrossBlade",
				cross_lbl,
				3.09,
				90.0,
				blade_wide if cross_lbl.length() > 18 else blade_std
			)

		signs_root.add_child(post)
		post_idx += 1

	return signs_root


static func _attach_sign_blade(
	parent_post: Node3D,
	blade_name: String,
	label_text: String,
	y_pos: float,
	yaw_deg: float,
	blade_mesh: BoxMesh
) -> void:
	var safe_text: String = label_text.replace("//", " Â· ")
	var holder: Node3D = Node3D.new()
	holder.name = blade_name
	holder.position = Vector3(0.0, y_pos, 0.0)
	holder.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)

	var blade_mi: MeshInstance3D = MeshInstance3D.new()
	blade_mi.name = "PlateMesh"
	blade_mi.mesh = blade_mesh
	blade_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	blade_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	blade_mi.visibility_range_end = 140.0
	holder.add_child(blade_mi)

	for side_i: int in range(2):
		var lbl: Label3D = Label3D.new()
		lbl.name = "LabelFront" if side_i == 0 else "LabelBack"
		lbl.text = safe_text
		lbl.font_size = 42
		lbl.pixel_size = 0.0045
		lbl.modulate = Color(0.96, 0.88, 0.68, 1.0)
		lbl.outline_modulate = Color(0.06, 0.07, 0.09, 1.0)
		lbl.outline_size = 10
		lbl.visibility_range_end = 140.0
		lbl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if side_i == 0:
			lbl.position = Vector3(0.0, 0.0, 0.016)
		else:
			lbl.position = Vector3(0.0, 0.0, -0.016)
			lbl.rotation_degrees = Vector3(0.0, 180.0, 0.0)
		holder.add_child(lbl)

	parent_post.add_child(holder)


# ==============================================================================
# 12. Hero 1:1 Purdue Fountains & Sinninger Pond (Jolt + Raycast Compliant)
# ==============================================================================

static func _build_fountains_hierarchy(
	filter_rect: Rect2,
	origin_xz: Vector2,
	use_rect_filter: bool
) -> Node3D:
	var fountains_root: Node3D = Node3D.new()
	fountains_root.name = "FountainsRoot"

	var origin_3d: Vector3 = Vector3(origin_xz.x, 0.0, origin_xz.y)

	# 1. Engineering Fountain at (23.40, 0.0, -151.36)
	var eng_rect: Rect2 = Rect2(
		Vector2(ENGINEERING_FOUNTAIN_POS.x - 12.0, ENGINEERING_FOUNTAIN_POS.z - 12.0),
		Vector2(24.0, 24.0)
	)
	if not use_rect_filter or filter_rect.intersects(eng_rect, true):
		fountains_root.add_child(_build_engineering_fountain_node(ENGINEERING_FOUNTAIN_POS - origin_3d))

	# 2. Loeb Fountain at (-150.16, 0.0, 252.41)
	var loeb_rect: Rect2 = Rect2(
		Vector2(LOEB_FOUNTAIN_POS.x - 9.0, LOEB_FOUNTAIN_POS.z - 9.0),
		Vector2(18.0, 18.0)
	)
	if not use_rect_filter or filter_rect.intersects(loeb_rect, true):
		fountains_root.add_child(_build_loeb_fountain_node(LOEB_FOUNTAIN_POS - origin_3d))

	# 3. John Purdue Memorial Fountain at (-53.60, 0.0, 222.67)
	var jp_rect: Rect2 = Rect2(
		Vector2(JOHN_PURDUE_FOUNTAIN_POS.x - 5.0, JOHN_PURDUE_FOUNTAIN_POS.z - 5.0),
		Vector2(10.0, 10.0)
	)
	if not use_rect_filter or filter_rect.intersects(jp_rect, true):
		fountains_root.add_child(_build_john_purdue_fountain_node(JOHN_PURDUE_FOUNTAIN_POS - origin_3d))

	# 4. De Bedout Fountain at (264.34, 0.0, 85.76)
	var db_rect: Rect2 = Rect2(
		Vector2(DE_BEDOUT_FOUNTAIN_POS.x - 6.0, DE_BEDOUT_FOUNTAIN_POS.z - 6.0),
		Vector2(12.0, 12.0)
	)
	if not use_rect_filter or filter_rect.intersects(db_rect, true):
		fountains_root.add_child(_build_de_bedout_fountain_node(DE_BEDOUT_FOUNTAIN_POS - origin_3d))

	# 5. Sinninger Pond at (-7.79, 0.0, 23.08)
	var pond_rect: Rect2 = Rect2(
		Vector2(SINNINGER_POND_POS.x - 10.0, SINNINGER_POND_POS.z - 10.0),
		Vector2(20.0, 20.0)
	)
	if not use_rect_filter or filter_rect.intersects(pond_rect, true):
		fountains_root.add_child(_build_sinninger_pond_node(SINNINGER_POND_POS - origin_3d))

	return fountains_root


static func _build_engineering_fountain_node(local_pos: Vector3) -> Node3D:
	var fnt: OsmEngineeringFountainNode = OsmEngineeringFountainNode.new()
	fnt.name = "EngineeringFountain"
	fnt.position = local_pos
	fnt.cryo_fog_radius = CRYO_FOG_RADIUS_M
	fnt.add_to_group(&"engineering_fountain")
	fnt.add_to_group(&"cryo_fog_zones")

	# 1. Terraced circular Indiana limestone basin + cryo-ice sheet at Y = 0.20m
	var basin_mesh: ArrayMesh = _get_or_build_ring_fountain_mesh(
		&"eng_basin",
		10.2,
		8.6,
		0.62,
		0.20,
		28,
		true
	)
	var basin_mi: MeshInstance3D = MeshInstance3D.new()
	basin_mi.name = "BasinAndCryoIceMesh"
	basin_mi.mesh = basin_mesh
	basin_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	basin_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	fnt.add_child(basin_mi)

	# 2. Optional hero_engineering_fountain.glb override or procedural 4-arch cantilevered sculpture
	var hero_glb: Node3D = _try_instantiate_engineering_fountain_glb()
	if hero_glb != null:
		hero_glb.name = "HeroEngineeringSculpture"
		hero_glb.position = Vector3.ZERO
		hero_glb.scale = Vector3.ONE
		fnt.add_child(hero_glb)
	else:
		var arch_mesh: ArrayMesh = _get_or_build_engineering_arches_mesh()
		var arch_mi: MeshInstance3D = MeshInstance3D.new()
		arch_mi.name = "ProceduralFourArchSculpture"
		arch_mi.mesh = arch_mesh
		arch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arch_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		fnt.add_child(arch_mi)

	# 3. Animated GPUParticles3D Cryo-Mist Vertical Jets
	fnt.add_child(_create_cryo_jets_particles("CryoMistJets", 96, 3.2, 6.4, 180.0))

	# 4. Real 55.0m radius CryoFogVolume (110.0 x 6.4 x 110.0m cylinder)
	var fog_vol: FogVolume = FogVolume.new()
	fog_vol.name = "CryoFogVolume"
	fog_vol.shape = RenderingServer.FOG_VOLUME_SHAPE_CYLINDER
	fog_vol.size = Vector3(110.0, 6.4, 110.0)
	fog_vol.position = Vector3(0.0, 3.2, 0.0)
	var fog_mat: FogMaterial = FogMaterial.new()
	fog_mat.density = 0.065
	fog_mat.albedo = Color(0.76, 0.93, 1.00, 1.0)
	fog_mat.emission = Color(0.10, 0.32, 0.42, 1.0)
	fog_mat.height_falloff = 0.35
	fog_mat.edge_fade = 0.35
	fog_vol.material = fog_mat
	fnt.add_child(fog_vol)

	# 5. Zero-Shadow Distance-Faded Cyan Uplight
	fnt.add_child(_create_safe_omni_light(
		"CryoBasinUplight",
		Vector3(0.0, 2.6, 0.0),
		Color(0.18, 0.86, 1.00, 1.0),
		3.6,
		24.0
	))

	# 6. Jolt StaticBody3D Colliders:
	#    - Walkable inner cryo-ice floor top at Y = +0.20m (raycast at center hits +0.20m!)
	#    - 12 perimeter parapet segments (top Y = +0.62m)
	#    - 4 diagonal arch pillars at 45/135/225/315 deg, r = 4.2m, h = 7.5m (open hollow center!)
	var col_body: StaticBody3D = _create_ring_fountain_static_body(
		"EngineeringFountainStaticBody",
		8.6,
		10.2,
		0.20,
		0.62,
		12
	)
	for arch_i: int in range(4):
		var ang: float = deg_to_rad(45.0 + float(arch_i) * 90.0)
		var r_pillar: float = 4.2
		var p_shape: BoxShape3D = BoxShape3D.new()
		p_shape.size = Vector3(1.55, 7.50, 1.35)
		var p_col: CollisionShape3D = CollisionShape3D.new()
		p_col.name = "ArchPillarCol_%d" % arch_i
		p_col.shape = p_shape
		p_col.position = Vector3(cos(ang) * r_pillar, 3.75, sin(ang) * r_pillar)
		p_col.rotation = Vector3(0.0, -ang, 0.0)
		col_body.add_child(p_col)
	fnt.add_child(col_body)

	return fnt


static func _build_loeb_fountain_node(local_pos: Vector3) -> Node3D:
	var fnt: Node3D = Node3D.new()
	fnt.name = "LoebFountain"
	fnt.position = local_pos

	var mesh: ArrayMesh = _get_or_build_ring_fountain_mesh(
		&"loeb_basin",
		7.6,
		6.4,
		0.50,
		0.16,
		24,
		true
	)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "LoebBasinMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	fnt.add_child(mi)

	fnt.add_child(_create_cryo_jets_particles("LoebWaterJets", 64, 2.8, 4.8, 160.0))
	fnt.add_child(_create_safe_omni_light(
		"LoebFountainUplight",
		Vector3(0.0, 2.0, 0.0),
		Color(0.68, 0.88, 1.00, 1.0),
		2.4,
		18.0
	))
	fnt.add_child(_create_ring_fountain_static_body(
		"LoebFountainStaticBody",
		6.4,
		7.6,
		0.16,
		0.50,
		12
	))
	return fnt


static func _build_john_purdue_fountain_node(local_pos: Vector3) -> Node3D:
	var fnt: Node3D = Node3D.new()
	fnt.name = "JohnPurdueMemorialFountain"
	fnt.position = local_pos

	var mesh: ArrayMesh = _get_or_build_ring_fountain_mesh(
		&"jp_basin",
		3.3,
		2.55,
		0.52,
		0.18,
		20,
		false
	)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "JohnPurdueBasinMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	fnt.add_child(mi)

	fnt.add_child(_create_cryo_jets_particles("MemorialWaterJets", 36, 0.9, 3.4, 150.0))
	fnt.add_child(_create_ring_fountain_static_body(
		"JohnPurdueFountainStaticBody",
		2.55,
		3.3,
		0.18,
		0.52,
		8
	))
	return fnt


static func _build_de_bedout_fountain_node(local_pos: Vector3) -> Node3D:
	var fnt: Node3D = Node3D.new()
	fnt.name = "DeBedoutFountain"
	fnt.position = local_pos

	# Dodecagonal (12-sided, r = 4.2m) Indiana limestone basin matching real OSM node/6208938237
	var mesh: ArrayMesh = _get_or_build_ring_fountain_mesh(
		&"de_bedout_basin",
		4.2,
		3.35,
		0.52,
		0.18,
		12,
		false
	)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "DeBedoutBasinMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	fnt.add_child(mi)

	fnt.add_child(_create_cryo_jets_particles("DeBedoutWaterJets", 42, 1.2, 3.8, 150.0))
	fnt.add_child(_create_ring_fountain_static_body(
		"DeBedoutFountainStaticBody",
		3.35,
		4.2,
		0.18,
		0.52,
		12
	))
	return fnt


static func _build_sinninger_pond_node(local_pos: Vector3) -> Node3D:
	var pond: Node3D = Node3D.new()
	pond.name = "SinningerPond"
	pond.position = local_pos

	var pond_mesh: ArrayMesh = _get_or_build_sinninger_pond_mesh()
	var pond_mi: MeshInstance3D = MeshInstance3D.new()
	pond_mi.name = "SinningerPondMesh"
	pond_mi.mesh = pond_mesh
	pond_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pond_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	pond.add_child(pond_mi)

	# Shallow walkable pond bed collider with top surface at Y = +0.03m (inside [-0.05, +0.25]!)
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "SinningerPondStaticBody"
	PhysicsLayersScript.configure_static(body)
	var m_aabb: AABB = pond_mesh.get_aabb()
	var aabb: Rect2 = Rect2(
		Vector2(m_aabb.position.x, m_aabb.position.z),
		Vector2(m_aabb.size.x, m_aabb.size.z)
	)
	var bed_shape: BoxShape3D = BoxShape3D.new()
	bed_shape.size = Vector3(maxf(4.0, aabb.size.x), 0.26, maxf(4.0, aabb.size.y))
	var bed_col: CollisionShape3D = CollisionShape3D.new()
	bed_col.name = "PondBedCol"
	bed_col.shape = bed_shape
	var c_xz: Vector2 = aabb.get_center()
	bed_col.position = Vector3(c_xz.x, -0.10, c_xz.y)
	body.add_child(bed_col)
	pond.add_child(body)

	return pond


static func _create_safe_omni_light(
	light_name: String,
	pos: Vector3,
	col: Color,
	energy: float,
	range_m: float
) -> OmniLight3D:
	var light: OmniLight3D = OmniLight3D.new()
	light.name = light_name
	light.position = pos
	light.light_color = col
	light.light_energy = energy
	light.omni_range = range_m
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 50.0
	light.distance_fade_length = 20.0
	return light


static func _create_cryo_jets_particles(
	node_name: String,
	amount_count: int,
	ring_radius: float,
	vel_max: float,
	vis_end: float
) -> GPUParticles3D:
	var particles: GPUParticles3D = GPUParticles3D.new()
	particles.name = node_name
	particles.position = Vector3(0.0, 0.26, 0.0)
	particles.amount = amount_count
	particles.lifetime = 2.2
	particles.preprocess = 0.6
	particles.explosiveness = 0.0
	particles.randomness = 0.35
	particles.visibility_range_end = vis_end
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	particles.visibility_aabb = AABB(Vector3(-12.0, -1.0, -12.0), Vector3(24.0, 16.0, 24.0))

	var proc_key: StringName = StringName("jet_proc:%.2f:%.2f" % [ring_radius, vel_max])
	var proc_mat: ParticleProcessMaterial = null
	if _cached_materials.has(proc_key):
		proc_mat = _cached_materials[proc_key] as ParticleProcessMaterial
	else:
		proc_mat = ParticleProcessMaterial.new()
		proc_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		proc_mat.emission_ring_axis = Vector3.UP
		proc_mat.emission_ring_radius = ring_radius
		proc_mat.emission_ring_inner_radius = 0.15
		proc_mat.emission_ring_height = 0.15
		proc_mat.direction = Vector3.UP
		proc_mat.spread = 11.5
		proc_mat.initial_velocity_min = maxf(2.2, vel_max * 0.62)
		proc_mat.initial_velocity_max = vel_max
		proc_mat.gravity = Vector3(0.0, -1.8, 0.0)
		proc_mat.damping_min = 0.7
		proc_mat.damping_max = 1.5
		proc_mat.scale_min = 0.65
		proc_mat.scale_max = 1.45
		_cached_materials[proc_key] = proc_mat
	particles.process_material = proc_mat

	var quad_mesh: QuadMesh = null
	if _cached_fountain_meshes.has(&"cryo_jet_quad"):
		quad_mesh = _cached_fountain_meshes[&"cryo_jet_quad"] as QuadMesh
	else:
		quad_mesh = QuadMesh.new()
		quad_mesh.size = Vector2(1.25, 1.75)
		quad_mesh.material = MaterialLibraryScript.get_atmosphere_particle_material(&"cryo")
		_cached_fountain_meshes[&"cryo_jet_quad"] = quad_mesh
	particles.draw_pass_1 = quad_mesh

	return particles


static func _create_ring_fountain_static_body(
	body_name: String,
	r_inner: float,
	r_outer: float,
	y_floor_top: float,
	y_parapet_top: float,
	wall_segs: int
) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = body_name
	PhysicsLayersScript.configure_static(body)

	# Walkable inner floor cylinder with exact top at y_floor_top (in [-0.05, +0.25]!)
	var floor_h: float = 0.36
	var floor_cyl: CylinderShape3D = CylinderShape3D.new()
	floor_cyl.radius = r_inner
	floor_cyl.height = floor_h
	var floor_col: CollisionShape3D = CollisionShape3D.new()
	floor_col.name = "BasinFloorCol"
	floor_col.shape = floor_cyl
	floor_col.position = Vector3(0.0, y_floor_top - 0.5 * floor_h, 0.0)
	body.add_child(floor_col)

	# Raised perimeter parapet BoxShape3D segments around r_mid
	var r_mid: float = 0.5 * (r_inner + r_outer)
	var radial_thick: float = maxf(0.45, r_outer - r_inner)
	var chord_len: float = 2.0 * r_mid * sin(PI / float(wall_segs)) * 1.06
	var wall_h: float = y_parapet_top + 0.06

	for i: int in range(wall_segs):
		var ang: float = TAU * (float(i) + 0.5) / float(wall_segs)
		var w_box: BoxShape3D = BoxShape3D.new()
		w_box.size = Vector3(radial_thick, wall_h, chord_len)
		var w_col: CollisionShape3D = CollisionShape3D.new()
		w_col.name = "ParapetWallCol_%d" % i
		w_col.shape = w_box
		w_col.position = Vector3(cos(ang) * r_mid, y_parapet_top - 0.5 * wall_h, sin(ang) * r_mid)
		w_col.rotation = Vector3(0.0, -ang, 0.0)
		body.add_child(w_col)

	return body


static func _get_or_build_ring_fountain_mesh(
	cache_key: StringName,
	r_outer: float,
	r_inner: float,
	y_top: float,
	y_water: float,
	segs: int,
	with_bronze_nozzles: bool
) -> ArrayMesh:
	if _cached_fountain_meshes.has(cache_key):
		return _cached_fountain_meshes[cache_key] as ArrayMesh

	var buf_fnt: _SurfaceBuf = _SurfaceBuf.new()
	buf_fnt.material = MaterialLibraryScript.get_indiana_limestone(&"fountain")
	var buf_trim: _SurfaceBuf = _SurfaceBuf.new()
	buf_trim.material = MaterialLibraryScript.get_indiana_limestone(&"trim")
	var buf_ice: _SurfaceBuf = _SurfaceBuf.new()
	buf_ice.material = MaterialLibraryScript.get_cryo_ice()
	var buf_bronze: _SurfaceBuf = _SurfaceBuf.new()
	buf_bronze.material = MaterialLibraryScript.get_bronze_gold_metal()

	var vc_lo: Color = Color(0.76, 0.28, 0.0, 0.50)
	var vc_hi: Color = Color(0.97, 0.10, 0.0, 0.50)
	var vc_ice: Color = Color(0.96, 0.08, 0.30, 0.20)
	var vc_metal: Color = Color(0.92, 0.12, 0.0, 0.0)

	var r_step: float = r_outer + 0.55
	var y_step: float = 0.22
	var y_base: float = 0.012
	var bevel_in: float = 0.09
	var y_crown: float = y_top

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var mid_a: float = 0.5 * (a0 + a1)
		var rad_out: Vector3 = Vector3(cos(mid_a), 0.0, sin(mid_a))
		var u0: float = float(i) / float(segs) * TAU * r_outer
		var u1: float = float(i + 1) / float(segs) * TAU * r_outer

		# Outer terraced step bevel + tread (+Y / sloped-upward CW)
		var s_b0: Vector3 = Vector3(r_step * c0, y_base, r_step * s0)
		var s_b1: Vector3 = Vector3(r_step * c1, y_base, r_step * s1)
		var s_t0: Vector3 = Vector3((r_step - 0.08) * c0, y_step, (r_step - 0.08) * s0)
		var s_t1: Vector3 = Vector3((r_step - 0.08) * c1, y_step, (r_step - 0.08) * s1)
		var s_in0: Vector3 = Vector3(r_outer * c0, y_step, r_outer * s0)
		var s_in1: Vector3 = Vector3(r_outer * c1, y_step, r_outer * s1)
		var n_step_out: Vector3 = (Vector3.UP * 0.08 + rad_out * (y_step - y_base)).normalized()
		_add_quad_oriented(buf_fnt, s_b0, s_t0, s_t1, s_b1, Vector2(u0, 0.0), Vector2(u0, 0.22), Vector2(u1, 0.22), Vector2(u1, 0.0), vc_lo, vc_hi, vc_hi, vc_lo, n_step_out)
		_add_quad_oriented(buf_fnt, s_t0, s_in0, s_in1, s_t1, Vector2(u0, 0.0), Vector2(u0, 0.5), Vector2(u1, 0.5), Vector2(u1, 0.0), vc_hi, vc_hi, vc_hi, vc_hi, Vector3.UP)

		# Parapet outer sloped face + beveled coping crown + inner sloped wall
		var p_ob0: Vector3 = Vector3(r_outer * c0, y_step, r_outer * s0)
		var p_ob1: Vector3 = Vector3(r_outer * c1, y_step, r_outer * s1)
		var p_ot0: Vector3 = Vector3((r_outer - bevel_in) * c0, y_crown, (r_outer - bevel_in) * s0)
		var p_ot1: Vector3 = Vector3((r_outer - bevel_in) * c1, y_crown, (r_outer - bevel_in) * s1)
		var p_it0: Vector3 = Vector3((r_inner + bevel_in) * c0, y_crown, (r_inner + bevel_in) * s0)
		var p_it1: Vector3 = Vector3((r_inner + bevel_in) * c1, y_crown, (r_inner + bevel_in) * s1)
		var p_ib0: Vector3 = Vector3(r_inner * c0, y_water - 0.02, r_inner * s0)
		var p_ib1: Vector3 = Vector3(r_inner * c1, y_water - 0.02, r_inner * s1)

		var n_para_out: Vector3 = (Vector3.UP * bevel_in + rad_out * (y_crown - y_step)).normalized()
		var n_para_in: Vector3 = (Vector3.UP * bevel_in - rad_out * (y_crown - (y_water - 0.02))).normalized()
		_add_quad_oriented(buf_fnt, p_ob0, p_ot0, p_ot1, p_ob1, Vector2(u0, 0.0), Vector2(u0, 0.45), Vector2(u1, 0.45), Vector2(u1, 0.0), vc_lo, vc_hi, vc_hi, vc_lo, n_para_out)
		_add_quad_oriented(buf_trim, p_ot0, p_it0, p_it1, p_ot1, Vector2(u0, 0.0), Vector2(u0, r_outer - r_inner), Vector2(u1, r_outer - r_inner), Vector2(u1, 0.0), vc_hi, vc_hi, vc_hi, vc_hi, Vector3.UP)
		_add_quad_oriented(buf_fnt, p_it0, p_ib0, p_ib1, p_it1, Vector2(u0, 0.45), Vector2(u0, 0.0), Vector2(u1, 0.0), Vector2(u1, 0.45), vc_hi, vc_lo, vc_lo, vc_hi, n_para_in)

		# Inner cryo-ice / reflective water disc at y_water (+Y CW)
		var w_c: Vector3 = Vector3(0.0, y_water, 0.0)
		var w0: Vector3 = Vector3(r_inner * c0, y_water, r_inner * s0)
		var w1: Vector3 = Vector3(r_inner * c1, y_water, r_inner * s1)
		_add_flat_tri_up(buf_ice, w_c, w0, w1, Vector2.ZERO, Vector2(w0.x, w0.z) * 0.25, Vector2(w1.x, w1.z) * 0.25, vc_ice)

		if with_bronze_nozzles:
			var r_noz0: float = r_inner * 0.40
			var r_noz1: float = r_noz0 + 0.18
			var y_noz: float = y_water + 0.025
			var nb0: Vector3 = Vector3(r_noz0 * c0, y_noz, r_noz0 * s0)
			var nb1: Vector3 = Vector3(r_noz1 * c0, y_noz, r_noz1 * s0)
			var nb2: Vector3 = Vector3(r_noz1 * c1, y_noz, r_noz1 * s1)
			var nb3: Vector3 = Vector3(r_noz0 * c1, y_noz, r_noz0 * s1)
			_add_flat_quad_up(buf_bronze, nb0, nb1, nb2, nb3, Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), vc_metal)

	var mesh: ArrayMesh = ArrayMesh.new()
	buf_fnt.commit_to_mesh(mesh)
	buf_trim.commit_to_mesh(mesh)
	buf_ice.commit_to_mesh(mesh)
	buf_bronze.commit_to_mesh(mesh)
	_cached_fountain_meshes[cache_key] = mesh
	return mesh


static func _get_or_build_engineering_arches_mesh() -> ArrayMesh:
	if _cached_fountain_meshes.has(&"eng_four_arches"):
		return _cached_fountain_meshes[&"eng_four_arches"] as ArrayMesh

	var buf_stone: _SurfaceBuf = _SurfaceBuf.new()
	buf_stone.material = MaterialLibraryScript.get_indiana_limestone(&"fountain")
	var buf_trim: _SurfaceBuf = _SurfaceBuf.new()
	buf_trim.material = MaterialLibraryScript.get_indiana_limestone(&"trim")
	var buf_cyan: _SurfaceBuf = _SurfaceBuf.new()
	buf_cyan.material = MaterialLibraryScript.get_emissive_accent(Color(0.14, 0.88, 1.0, 1.0), 4.0)
	var buf_holo: _SurfaceBuf = _SurfaceBuf.new()
	buf_holo.material = MaterialLibraryScript.get_hologram_cyan()

	var vc_stone: Color = Color(0.92, 0.14, 0.0, 0.50)
	var vc_cyan: Color = Color(1.0, 0.0, 0.85, 1.0)

	# 4 cantilevered diagonal brutalist arches (45, 135, 225, 315 deg) curving from r = 5.4m to open ring r = 1.9m at Y = 12.2m
	var steps: int = 10
	for arch_i: int in range(4):
		var ang: float = deg_to_rad(45.0 + float(arch_i) * 90.0)
		var er: Vector3 = Vector3(cos(ang), 0.0, sin(ang))
		var et: Vector3 = Vector3(-sin(ang), 0.0, cos(ang))

		for s: int in range(steps):
			var t0: float = float(s) / float(steps)
			var t1: float = float(s + 1) / float(steps)
			var ry0: Vector2 = _eval_eng_arch_curve(t0)
			var ry1: Vector2 = _eval_eng_arch_curve(t1)
			var hw0: float = lerpf(0.62, 0.42, t0)
			var hw1: float = lerpf(0.62, 0.42, t1)
			var hd0: float = lerpf(0.72, 0.46, t0)
			var hd1: float = lerpf(0.72, 0.46, t1)

			var c_bot: Vector3 = er * ry0.x + Vector3(0.0, ry0.y, 0.0)
			var c_top: Vector3 = er * ry1.x + Vector3(0.0, ry1.y, 0.0)
			_emit_tapered_pillar_segment(buf_stone, c_bot, c_top, er, et, hd0, hw0, hd1, hw1, vc_stone)

			# Glowing cyan cryo-conduit spine along outer arch back
			var rib_b0: Vector3 = c_bot + er * (hd0 + 0.03) - et * 0.09
			var rib_b1: Vector3 = c_bot + er * (hd0 + 0.03) + et * 0.09
			var rib_t1: Vector3 = c_top + er * (hd1 + 0.03) + et * 0.09
			var rib_t0: Vector3 = c_top + er * (hd1 + 0.03) - et * 0.09
			_add_quad_oriented(buf_cyan, rib_b0, rib_t0, rib_t1, rib_b1, Vector2(0.0, t0), Vector2(0.0, t1), Vector2(1.0, t1), Vector2(1.0, t0), vc_cyan, vc_cyan, vc_cyan, vc_cyan, (er + Vector3.UP * 0.35).normalized())

	# Open hollow overhead crown ring at Y = 11.35..12.30m (r_in = 1.65m, r_out = 2.55m -> center (0,y,0) 100% OPEN!)
	var crown_segs: int = 20
	for k: int in range(crown_segs):
		var a0: float = TAU * float(k) / float(crown_segs)
		var a1: float = TAU * float(k + 1) / float(crown_segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var mid_r: Vector3 = Vector3(cos(0.5 * (a0 + a1)), 0.0, sin(0.5 * (a0 + a1)))
		var r_in: float = 1.65
		var r_out: float = 2.55
		var yb: float = 11.35
		var yt: float = 12.30

		_add_quad_oriented(buf_trim, Vector3(r_out * c0, yb, r_out * s0), Vector3(r_out * c0, yt, r_out * s0), Vector3(r_out * c1, yt, r_out * s1), Vector3(r_out * c1, yb, r_out * s1), Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc_stone, vc_stone, vc_stone, vc_stone, mid_r)
		_add_quad_oriented(buf_trim, Vector3(r_in * c1, yb, r_in * s1), Vector3(r_in * c1, yt, r_in * s1), Vector3(r_in * c0, yt, r_in * s0), Vector3(r_in * c0, yb, r_in * s0), Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc_stone, vc_stone, vc_stone, vc_stone, -mid_r)
		_add_quad_oriented(buf_trim, Vector3(r_in * c0, yt, r_in * s0), Vector3(r_out * c0, yt, r_out * s0), Vector3(r_out * c1, yt, r_out * s1), Vector3(r_in * c1, yt, r_in * s1), Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0), vc_stone, vc_stone, vc_stone, vc_stone, Vector3.UP)
		_add_quad_oriented(buf_holo, Vector3(2.75 * c0, 0.32, 2.75 * s0), Vector3(2.75 * c0, 0.56, 2.75 * s0), Vector3(2.75 * c1, 0.56, 2.75 * s1), Vector3(2.75 * c1, 0.32, 2.75 * s1), Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc_cyan, vc_cyan, vc_cyan, vc_cyan, mid_r)

	var mesh: ArrayMesh = ArrayMesh.new()
	buf_stone.commit_to_mesh(mesh)
	buf_trim.commit_to_mesh(mesh)
	buf_cyan.commit_to_mesh(mesh)
	buf_holo.commit_to_mesh(mesh)
	_cached_fountain_meshes[&"eng_four_arches"] = mesh
	return mesh


static func _eval_eng_arch_curve(t: float) -> Vector2:
	var u: float = 1.0 - t
	var u2: float = u * u
	var t2: float = t * t
	var p0: Vector2 = Vector2(5.35, 0.20)
	var p1: Vector2 = Vector2(5.55, 5.40)
	var p2: Vector2 = Vector2(3.85, 10.60)
	var p3: Vector2 = Vector2(2.05, 11.65)
	return p0 * (u2 * u) + p1 * (3.0 * u2 * t) + p2 * (3.0 * u * t2) + p3 * (t2 * t)


static func _emit_tapered_pillar_segment(
	buf: _SurfaceBuf,
	c0: Vector3,
	c1: Vector3,
	er: Vector3,
	et: Vector3,
	hd0: float,
	hw0: float,
	hd1: float,
	hw1: float,
	vc: Color
) -> void:
	var b00: Vector3 = c0 + er * hd0 - et * hw0
	var b01: Vector3 = c0 + er * hd0 + et * hw0
	var b11: Vector3 = c0 - er * hd0 + et * hw0
	var b10: Vector3 = c0 - er * hd0 - et * hw0

	var t00: Vector3 = c1 + er * hd1 - et * hw1
	var t01: Vector3 = c1 + er * hd1 + et * hw1
	var t11: Vector3 = c1 - er * hd1 + et * hw1
	var t10: Vector3 = c1 - er * hd1 - et * hw1

	var axis: Vector3 = (c1 - c0).normalized()
	var n_out: Vector3 = (er - axis * er.dot(axis)).normalized()
	var n_in: Vector3 = -n_out
	_add_quad_oriented(buf, b00, t00, t01, b01, Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc, vc, vc, vc, n_out)
	_add_quad_oriented(buf, b11, t11, t10, b10, Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc, vc, vc, vc, n_in)
	_add_quad_oriented(buf, b01, t01, t11, b11, Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc, vc, vc, vc, et)
	_add_quad_oriented(buf, b10, t10, t00, b00, Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), vc, vc, vc, vc, -et)


static func _try_instantiate_engineering_fountain_glb() -> Node3D:
	var glb_path: String = "res://assets/models/hero_engineering_fountain.glb"
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return null
	if not ResourceLoader.exists(glb_path):
		return null

	var res: Resource = ResourceLoader.load(glb_path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (is_instance_valid(inst) and inst is Node3D):
		if is_instance_valid(inst):
			inst.free()
		return null

	var inst_3d: Node3D = inst as Node3D
	_sanitize_glb_subtree(inst_3d)
	if not _subtree_has_valid_mesh(inst_3d):
		inst_3d.free()
		return null
	return inst_3d


static func _sanitize_glb_subtree(root_node: Node3D) -> void:
	var stack: Array[Node] = []
	for ch: Node in root_node.get_children():
		stack.append(ch)

	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is CollisionObject3D or cur is CollisionShape3D:
			var par: Node = cur.get_parent()
			if par != null:
				par.remove_child(cur)
			cur.free()
			continue

		if cur is GeometryInstance3D:
			var gi: GeometryInstance3D = cur as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

		if cur is Light3D:
			var l3d: Light3D = cur as Light3D
			l3d.shadow_enabled = false
			l3d.distance_fade_enabled = true
			l3d.distance_fade_begin = 50.0
			l3d.distance_fade_length = 20.0

		for ch2: Node in cur.get_children():
			stack.append(ch2)


static func _subtree_has_valid_mesh(root_node: Node) -> bool:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if is_instance_valid(cur) and cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		if is_instance_valid(cur):
			for ch: Node in cur.get_children():
				stack.append(ch)
	return false


static func _get_or_build_sinninger_pond_mesh() -> ArrayMesh:
	if _cached_fountain_meshes.has(&"sinninger_pond"):
		return _cached_fountain_meshes[&"sinninger_pond"] as ArrayMesh

	var center_2d: Vector2 = Vector2(SINNINGER_POND_POS.x, SINNINGER_POND_POS.z)
	var pond_dict: Dictionary = OsmCampusLoaderScript.get_plaza_by_name("Sinninger Pond")
	var ring_local: PackedVector2Array = PackedVector2Array()

	if not pond_dict.is_empty():
		var raw_ring: PackedVector2Array = _dict_vec2_array(pond_dict, "outer_ring")
		if raw_ring.size() >= 3:
			ring_local.resize(raw_ring.size())
			for i: int in range(raw_ring.size()):
				ring_local[i] = raw_ring[i] - center_2d

	if ring_local.size() < 3:
		ring_local.resize(20)
		for i: int in range(20):
			var th: float = TAU * float(i) / 20.0
			var rx: float = 4.4 + 0.65 * sin(th * 2.0)
			var rz: float = 3.4 + 0.55 * cos(th * 3.0)
			ring_local[i] = Vector2(cos(th) * rx, sin(th) * rz)

	if OsmCampusLoaderScript.signed_area_xz(ring_local) < 0.0:
		ring_local.reverse()

	var buf_water: _SurfaceBuf = _SurfaceBuf.new()
	buf_water.material = _get_pond_water_material()
	var buf_coping: _SurfaceBuf = _SurfaceBuf.new()
	buf_coping.material = MaterialLibraryScript.get_indiana_limestone(&"trim")

	# 1. Dark mirror water polygon at Y = 0.04m (+Y CW)
	var vc_water: Color = Color(1.0, 0.0, 0.0, 1.0)
	var tri_idx: PackedInt32Array = Geometry2D.triangulate_polygon(ring_local)
	var tri_n: int = tri_idx.size() / 3
	for t: int in range(tri_n):
		var p0: Vector2 = ring_local[tri_idx[t * 3]]
		var p1: Vector2 = ring_local[tri_idx[t * 3 + 1]]
		var p2: Vector2 = ring_local[tri_idx[t * 3 + 2]]
		_add_flat_tri_up(
			buf_water,
			Vector3(p0.x, 0.040, p0.y),
			Vector3(p1.x, 0.040, p1.y),
			Vector3(p2.x, 0.040, p2.y),
			p0 * 0.25,
			p1 * 0.25,
			p2 * 0.25,
			vc_water
		)

	# 2. Closed 0.34m-wide x 0.24m-tall beveled Indiana limestone coping rim (+Y CW upward normals!)
	var vc_lo: Color = Color(0.78, 0.26, 0.0, 0.50)
	var vc_hi: Color = Color(0.97, 0.10, 0.0, 0.50)
	var n_pts: int = ring_local.size()
	# For signed_area_xz > 0 (CW in screen XZ, CCW in math XY), outward normal of edge (p_next - p_cur) is (-dy, dx)
	var out_miters: PackedVector2Array = PackedVector2Array()
	out_miters.resize(n_pts)
	for i: int in range(n_pts):
		var prev_p: Vector2 = ring_local[(i - 1 + n_pts) % n_pts]
		var cur_p: Vector2 = ring_local[i]
		var next_p: Vector2 = ring_local[(i + 1) % n_pts]
		var e_prev: Vector2 = (cur_p - prev_p).normalized()
		var e_next: Vector2 = (next_p - cur_p).normalized()
		var n_prev: Vector2 = Vector2(-e_prev.y, e_prev.x)
		var n_next: Vector2 = Vector2(-e_next.y, e_next.x)
		var m_sum: Vector2 = n_prev + n_next
		if m_sum.length_squared() < 1e-6:
			out_miters[i] = n_next
		else:
			var m_unit: Vector2 = m_sum.normalized()
			var scale_m: float = clampf(1.0 / maxf(absf(m_unit.dot(n_next)), 0.35), 0.5, 1.8)
			out_miters[i] = m_unit * scale_m

	for i: int in range(n_pts):
		var j: int = (i + 1) % n_pts
		var p_a: Vector2 = ring_local[i]
		var p_b: Vector2 = ring_local[j]
		var m_a: Vector2 = out_miters[i]
		var m_b: Vector2 = out_miters[j]
		var edge_d: Vector2 = (p_b - p_a).normalized()
		var out_n2: Vector2 = Vector2(-edge_d.y, edge_d.x)
		var out3: Vector3 = Vector3(out_n2.x, 0.0, out_n2.y)

		var ia0: Vector2 = p_a - m_a * 0.03
		var ia1: Vector2 = p_a + m_a * 0.06
		var ia2: Vector2 = p_a + m_a * 0.25
		var ia3: Vector2 = p_a + m_a * 0.31

		var ib0: Vector2 = p_b - m_b * 0.03
		var ib1: Vector2 = p_b + m_b * 0.06
		var ib2: Vector2 = p_b + m_b * 0.25
		var ib3: Vector2 = p_b + m_b * 0.31

		var n_in_rim: Vector3 = (Vector3.UP * 0.09 - out3 * 0.205).normalized()
		var n_out_rim: Vector3 = (Vector3.UP * 0.06 + out3 * 0.228).normalized()

		_add_quad_oriented(buf_coping, Vector3(ia0.x, 0.035, ia0.y), Vector3(ia1.x, 0.240, ia1.y), Vector3(ib1.x, 0.240, ib1.y), Vector3(ib0.x, 0.035, ib0.y), Vector2(0.0, 0.0), Vector2(0.15, 0.0), Vector2(0.15, 1.0), Vector2(0.0, 1.0), vc_lo, vc_hi, vc_hi, vc_lo, n_in_rim)
		_add_quad_oriented(buf_coping, Vector3(ia1.x, 0.240, ia1.y), Vector3(ia2.x, 0.240, ia2.y), Vector3(ib2.x, 0.240, ib2.y), Vector3(ib1.x, 0.240, ib1.y), Vector2(0.15, 0.0), Vector2(0.35, 0.0), Vector2(0.35, 1.0), Vector2(0.15, 1.0), vc_hi, vc_hi, vc_hi, vc_hi, Vector3.UP)
		_add_quad_oriented(buf_coping, Vector3(ia2.x, 0.240, ia2.y), Vector3(ia3.x, 0.012, ia3.y), Vector3(ib3.x, 0.012, ib3.y), Vector3(ib2.x, 0.240, ib2.y), Vector2(0.35, 0.0), Vector2(0.55, 0.0), Vector2(0.55, 1.0), Vector2(0.35, 1.0), vc_hi, vc_lo, vc_lo, vc_hi, n_out_rim)

	var mesh: ArrayMesh = ArrayMesh.new()
	buf_water.commit_to_mesh(mesh)
	buf_coping.commit_to_mesh(mesh)
	_cached_fountain_meshes[&"sinninger_pond"] = mesh
	return mesh


# ==============================================================================
# 13. Low-Level +Y CW Geometry & Polyline Miter Helpers
# ==============================================================================

static func _emit_subdivided_apron_rect(
	buf: _SurfaceBuf,
	x_min: float,
	z_min: float,
	size_x: float,
	size_z: float,
	cols: int,
	rows: int,
	y_val: float,
	vc: Color
) -> void:
	var dx: float = size_x / float(cols)
	var dz: float = size_z / float(rows)
	for rz: int in range(rows):
		var z0: float = z_min + float(rz) * dz
		var z1: float = z0 + dz
		for cx: int in range(cols):
			var x0: float = x_min + float(cx) * dx
			var x1: float = x0 + dx
			_add_flat_quad_up(
				buf,
				Vector3(x0, y_val, z0),
				Vector3(x1, y_val, z0),
				Vector3(x1, y_val, z1),
				Vector3(x0, y_val, z1),
				Vector2(x0, z0) * 0.25,
				Vector2(x1, z0) * 0.25,
				Vector2(x1, z1) * 0.25,
				Vector2(x0, z1) * 0.25,
				vc
			)


static func _add_flat_tri_up(
	buf: _SurfaceBuf,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	vc: Color
) -> void:
	# Enforce Godot 4 CW front-face upward normal: (v2 - v0).cross(v1 - v0).y > 0.0
	var geo_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if absf(geo_n.y) <= 1e-10:
		return

	var base: int = buf.verts.size()
	buf.verts.append(p0)
	buf.verts.append(p1)
	buf.verts.append(p2)

	if not buf.is_flat_up:
		buf.norms.append(Vector3.UP)
		buf.norms.append(Vector3.UP)
		buf.norms.append(Vector3.UP)
		for _k: int in range(3):
			buf.tangents.append(1.0)
			buf.tangents.append(0.0)
			buf.tangents.append(0.0)
			buf.tangents.append(1.0)

	buf.colors.append(vc)
	buf.colors.append(vc)
	buf.colors.append(vc)

	buf.uvs.append(uv0)
	buf.uvs.append(uv1)
	buf.uvs.append(uv2)

	if geo_n.y > 0.0:
		buf.indices.append(base)
		buf.indices.append(base + 1)
		buf.indices.append(base + 2)
	else:
		buf.indices.append(base)
		buf.indices.append(base + 2)
		buf.indices.append(base + 1)


static func _add_flat_quad_up(
	buf: _SurfaceBuf,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	vc: Color
) -> void:
	# Check each triangle individually so even sharp mitered bends maintain strict +Y CW winding
	var g1: Vector3 = (p2 - p0).cross(p1 - p0)
	var g2: Vector3 = (p3 - p0).cross(p2 - p0)
	var valid1: bool = absf(g1.y) > 1e-10
	var valid2: bool = absf(g2.y) > 1e-10
	if not valid1 and not valid2:
		return

	var base: int = buf.verts.size()
	buf.verts.append(p0)
	buf.verts.append(p1)
	buf.verts.append(p2)
	buf.verts.append(p3)

	if not buf.is_flat_up:
		for _k: int in range(4):
			buf.norms.append(Vector3.UP)
			buf.tangents.append(1.0)
			buf.tangents.append(0.0)
			buf.tangents.append(0.0)
			buf.tangents.append(1.0)

	buf.colors.append(vc)
	buf.colors.append(vc)
	buf.colors.append(vc)
	buf.colors.append(vc)

	buf.uvs.append(uv0)
	buf.uvs.append(uv1)
	buf.uvs.append(uv2)
	buf.uvs.append(uv3)

	if valid1:
		if g1.y > 0.0:
			buf.indices.append(base)
			buf.indices.append(base + 1)
			buf.indices.append(base + 2)
		else:
			buf.indices.append(base)
			buf.indices.append(base + 2)
			buf.indices.append(base + 1)

	if valid2:
		if g2.y > 0.0:
			buf.indices.append(base)
			buf.indices.append(base + 2)
			buf.indices.append(base + 3)
		else:
			buf.indices.append(base)
			buf.indices.append(base + 3)
			buf.indices.append(base + 2)


static func _add_quad_oriented(
	buf: _SurfaceBuf,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2,
	c0: Color,
	c1: Color,
	c2: Color,
	c3: Color,
	desired_n: Vector3
) -> void:
	var n_unit: Vector3 = desired_n.normalized() if desired_n.length_squared() > 1e-8 else Vector3.UP
	var tan_v: Vector3 = Vector3(1.0, 0.0, 0.0)
	if absf(n_unit.y) < 0.99:
		tan_v = Vector3.UP.cross(n_unit).normalized()

	var g1: Vector3 = (p2 - p0).cross(p1 - p0)
	var g2: Vector3 = (p3 - p0).cross(p2 - p0)
	var valid1: bool = g1.length_squared() > 1e-12
	var valid2: bool = g2.length_squared() > 1e-12
	if n_unit.y > 0.05:
		if valid1 and absf(g1.y) <= 1e-10:
			valid1 = false
		if valid2 and absf(g2.y) <= 1e-10:
			valid2 = false
	if not valid1 and not valid2:
		return

	var base: int = buf.verts.size()
	buf.verts.append(p0)
	buf.verts.append(p1)
	buf.verts.append(p2)
	buf.verts.append(p3)

	for _k: int in range(4):
		buf.norms.append(n_unit)
		buf.tangents.append(tan_v.x)
		buf.tangents.append(tan_v.y)
		buf.tangents.append(tan_v.z)
		buf.tangents.append(1.0)

	buf.colors.append(c0)
	buf.colors.append(c1)
	buf.colors.append(c2)
	buf.colors.append(c3)

	buf.uvs.append(uv0)
	buf.uvs.append(uv1)
	buf.uvs.append(uv2)
	buf.uvs.append(uv3)

	if valid1:
		var flip1: bool = g1.dot(n_unit) < 0.0
		if n_unit.y > 0.05:
			flip1 = g1.y < 0.0
		if not flip1:
			buf.indices.append(base)
			buf.indices.append(base + 1)
			buf.indices.append(base + 2)
		else:
			buf.indices.append(base)
			buf.indices.append(base + 2)
			buf.indices.append(base + 1)

	if valid2:
		var flip2: bool = g2.dot(n_unit) < 0.0
		if n_unit.y > 0.05:
			flip2 = g2.y < 0.0
		if not flip2:
			buf.indices.append(base)
			buf.indices.append(base + 2)
			buf.indices.append(base + 3)
		else:
			buf.indices.append(base)
			buf.indices.append(base + 3)
			buf.indices.append(base + 2)


static func _clean_polyline_points(pts: PackedVector2Array, min_step: float) -> PackedVector2Array:
	var n: int = pts.size()
	if n < 2:
		return pts
	var min_d2: float = min_step * min_step
	var out: PackedVector2Array = PackedVector2Array()
	out.append(pts[0])
	for i: int in range(1, n):
		var cur: Vector2 = pts[i]
		if not cur.is_finite():
			continue
		if cur.distance_squared_to(out[out.size() - 1]) >= min_d2:
			out.append(cur)
	if out.size() == 1 and n >= 2 and pts[n - 1].is_finite() and pts[n - 1] != out[0]:
		out.append(pts[n - 1])
	return out


static func _compute_polyline_miters(pts: PackedVector2Array) -> PackedVector2Array:
	var n: int = pts.size()
	var miters: PackedVector2Array = PackedVector2Array()
	miters.resize(n)
	if n < 2:
		return miters

	for i: int in range(n):
		if i == 0:
			var t0: Vector2 = (pts[1] - pts[0]).normalized()
			miters[0] = Vector2(t0.y, -t0.x)
		elif i == n - 1:
			var tn: Vector2 = (pts[n - 1] - pts[n - 2]).normalized()
			miters[n - 1] = Vector2(tn.y, -tn.x)
		else:
			var t_prev: Vector2 = (pts[i] - pts[i - 1]).normalized()
			var t_next: Vector2 = (pts[i + 1] - pts[i]).normalized()
			var n_prev: Vector2 = Vector2(t_prev.y, -t_prev.x)
			var n_next: Vector2 = Vector2(t_next.y, -t_next.x)
			var m_sum: Vector2 = n_prev + n_next
			if m_sum.length_squared() <= 1e-6:
				miters[i] = n_next
			else:
				var m_unit: Vector2 = m_sum.normalized()
				var denom: float = m_unit.dot(n_next)
				var m_scale: float = clampf(1.0 / maxf(absf(denom), 0.25), 0.5, 2.0)
				miters[i] = m_unit * m_scale
	return miters


# ==============================================================================
# 14. Strict Static-Typed Dictionary Accessors
# ==============================================================================

static func _opt_bool(options: Dictionary, key: String, fallback: bool) -> bool:
	if not options.has(key):
		return fallback
	var v: Variant = options[key]
	if typeof(v) == TYPE_BOOL:
		return v as bool
	return fallback


static func _dict_str(d: Dictionary, key: String, fallback: String) -> String:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if typeof(v) == TYPE_STRING:
		return v as String
	if typeof(v) == TYPE_STRING_NAME:
		return String(v as StringName)
	return fallback


static func _dict_float(d: Dictionary, key: String, fallback: float) -> float:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if typeof(v) == TYPE_FLOAT:
		var fv: float = v as float
		return fv if is_finite(fv) else fallback
	if typeof(v) == TYPE_INT:
		return float(v as int)
	return fallback


static func _dict_int(d: Dictionary, key: String, fallback: int) -> int:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if typeof(v) == TYPE_INT:
		return v as int
	if typeof(v) == TYPE_FLOAT:
		return int(v as float)
	return fallback


static func _dict_bool(d: Dictionary, key: String, fallback: bool) -> bool:
	if not d.has(key):
		return fallback
	var v: Variant = d[key]
	if typeof(v) == TYPE_BOOL:
		return v as bool
	return fallback


static func _dict_vec2(d: Dictionary, key: String) -> Vector2:
	if not d.has(key):
		return Vector2.ZERO
	var v: Variant = d[key]
	if typeof(v) == TYPE_VECTOR2:
		return v as Vector2
	return Vector2.ZERO


static func _dict_rect2(d: Dictionary, key: String) -> Rect2:
	if not d.has(key):
		return Rect2()
	var v: Variant = d[key]
	if typeof(v) == TYPE_RECT2:
		return v as Rect2
	return Rect2()


static func _dict_vec2_array(d: Dictionary, key: String) -> PackedVector2Array:
	if not d.has(key):
		return PackedVector2Array()
	var v: Variant = d[key]
	if typeof(v) == TYPE_PACKED_VECTOR2_ARRAY:
		return v as PackedVector2Array
	return PackedVector2Array()
